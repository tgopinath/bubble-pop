class_name Rtdb
extends Node
## Firebase Realtime Database over its REST API, for Android and the web
## export alike (no plugin, no JavaScript bridge):
##   request()  GET / PUT / PATCH / DELETE with the guest's ID token
##   listen()   a live mirror of one path: a REST event stream (Server-Sent
##              Events, read with HTTPClient), falling back to polling once a
##              second if the stream can't be opened or goes quiet
## Data lives in the shared project gopinath-apps under bp_rooms / bp_inbox only.

signal changed(path: String, data: Variant)

const LIVE_URL := "https://gopinath-apps-default-rtdb.asia-southeast1.firebasedatabase.app"
const TIMEOUT := 10.0
const POLL_SECONDS := 1.0

var db_url := LIVE_URL
var ns := "" # emulator namespace (?ns=...), empty for the live database
var auth: GuestAuth
## Streams are tried first; tests can force polling.
var allow_stream := true
## Off in the offline tests: every request answers "offline" without trying.
var enabled := true

var _listen_path := ""
var _mirror: Variant = null
var _mode := "" # "" (closed) | stream | poll
var _hc: HTTPClient
var _stream_host := ""
var _stream_stage := 0 # 0 connecting, 1 requested, 2 reading
var _stream_started := 0.0
var _buf := ""
var _fails := 0
var _poll_t := 0.0
var _polling := false
var _last_json := ""


## Points at the Realtime Database emulator (host like "127.0.0.1:9000").
func use_emulator(host: String, ns_name: String) -> void:
	db_url = "http://" + host
	ns = ns_name


func _url(path: String, query: String = "") -> String:
	var q := PackedStringArray()
	if ns != "":
		q.append("ns=" + ns)
	if auth and auth.token() != "":
		q.append("auth=" + auth.token())
	if query != "":
		q.append(query)
	return "%s/%s.json?%s" % [db_url, path.trim_prefix("/"), "&".join(q)]


## {code, body}. code 0 = offline. Retries once with a fresh token on 401.
func request(method: String, path: String, body: Variant = null) -> Dictionary:
	if not enabled:
		return {"code": 0, "body": null}
	for attempt in 2:
		if auth and not await auth.ensure():
			return {"code": 0, "body": null}
		var req := HTTPRequest.new()
		req.timeout = TIMEOUT
		add_child(req)
		var m := {"GET": HTTPClient.METHOD_GET, "PUT": HTTPClient.METHOD_PUT, "PATCH": HTTPClient.METHOD_PATCH,
				"DELETE": HTTPClient.METHOD_DELETE, "POST": HTTPClient.METHOD_POST}.get(method, HTTPClient.METHOD_GET) as int
		var data := "" if body == null else JSON.stringify(body)
		if req.request(_url(path), PackedStringArray(["Content-Type: application/json"]), m, data) != OK:
			req.queue_free()
			return {"code": 0, "body": null}
		var res: Array = await req.request_completed
		req.queue_free()
		if res[0] != HTTPRequest.RESULT_SUCCESS:
			return {"code": 0, "body": null}
		var code := int(res[1])
		var text := (res[3] as PackedByteArray).get_string_from_utf8()
		# 401 is also "Permission denied": only a stale token is worth a retry
		if code == 401 and attempt == 0 and auth and (text.containsn("expired") or text.containsn("token")):
			auth.invalidate()
			continue
		var parsed: Variant = JSON.parse_string(text)
		return {"code": code, "body": normalize(parsed)}
	return {"code": 401, "body": null}


## Firebase sends objects with keys 0,1,2... as JSON arrays; turn every array
## back into a {"0": ..} dictionary (nulls dropped) so paths work the same.
static func normalize(v: Variant) -> Variant:
	if v is Array:
		var d := {}
		for i in (v as Array).size():
			if v[i] != null:
				d[str(i)] = normalize(v[i])
		return d
	if v is Dictionary:
		var d := {}
		for k in (v as Dictionary).keys():
			d[str(k)] = normalize(v[k])
		return d
	return v


## Server timestamp placeholder.
static func now_value() -> Dictionary:
	return {".sv": "timestamp"}


# ---------------------------------------------------------------- live mirror

func mode() -> String:
	return _mode


func mirror() -> Variant:
	return _mirror


## Keeps a live copy of `path`; emits `changed` whenever it changes.
func listen(path: String) -> void:
	close()
	if not enabled:
		_listen_path = path
		return
	_listen_path = path
	_mirror = null
	_last_json = ""
	_fails = 0
	if allow_stream:
		_open_stream(db_url)
	else:
		_start_poll()


func close() -> void:
	_mode = ""
	_listen_path = ""
	if _hc:
		_hc.close()
		_hc = null
	_buf = ""


## Fetches the path once now (after a reconnect or to catch up quickly).
func refresh() -> void:
	if _listen_path == "" or _polling:
		return
	_polling = true
	var path := _listen_path
	var r := await request("GET", path)
	_polling = false
	if path != _listen_path:
		return
	if r["code"] == 200:
		_set_mirror(r["body"])


func _start_poll() -> void:
	if _hc:
		_hc.close()
		_hc = null
	_mode = "poll"
	_poll_t = 0.0


func _open_stream(base: String) -> void:
	_mode = "stream"
	_hc = HTTPClient.new()
	_buf = ""
	_stream_stage = 0
	_stream_started = Time.get_ticks_msec() / 1000.0
	var hp := base.split("://")
	var tls := hp[0] == "https"
	var host_port := hp[1].split("/")[0]
	var host := host_port.split(":")[0]
	var port := int(host_port.split(":")[1]) if host_port.contains(":") else (443 if tls else 80)
	_stream_host = base
	var err := _hc.connect_to_host(host, port, TLSOptions.client() if tls else null)
	if err != OK:
		_stream_failed()


func _stream_failed() -> void:
	_fails += 1
	if _hc:
		_hc.close()
		_hc = null
	if _listen_path == "":
		return
	if _fails >= 3:
		_start_poll() # streams don't work here (proxy, browser): poll instead
	else:
		_mode = "stream_wait"
		get_tree().create_timer(0.5 * _fails).timeout.connect(func() -> void:
			if _mode == "stream_wait" and _listen_path != "":
				_open_stream(db_url))


func _process(delta: float) -> void:
	if _mode == "poll":
		_poll_t -= delta
		if _poll_t <= 0.0 and not _polling:
			_poll_t = POLL_SECONDS
			refresh()
	elif _mode == "stream" and _hc:
		_pump_stream()


func _pump_stream() -> void:
	_hc.poll()
	var st := _hc.get_status()
	var age := Time.get_ticks_msec() / 1000.0 - _stream_started
	match _stream_stage:
		0:
			if st == HTTPClient.STATUS_CONNECTED:
				if auth and auth.token() == "":
					auth.ensure()
					return
				var u := _url(_listen_path)
				var path := u.substr(u.find("/", u.find("://") + 3))
				if _hc.request(HTTPClient.METHOD_GET, path, PackedStringArray(["Accept: text/event-stream"])) != OK:
					_stream_failed()
					return
				_stream_stage = 1
			elif st in [HTTPClient.STATUS_CANT_CONNECT, HTTPClient.STATUS_CANT_RESOLVE, HTTPClient.STATUS_CONNECTION_ERROR, HTTPClient.STATUS_TLS_HANDSHAKE_ERROR] or age > TIMEOUT:
				_stream_failed()
		1:
			if st == HTTPClient.STATUS_BODY or (st == HTTPClient.STATUS_CONNECTED and _hc.has_response()):
				var code := _hc.get_response_code()
				if code == 307:
					var loc := str(_hc.get_response_headers_as_dictionary().get("Location", ""))
					_hc.close()
					if loc == "":
						_stream_failed()
					else:
						_open_stream(loc.substr(0, loc.find("/", loc.find("://") + 3)))
					return
				if code != 200:
					if code == 401:
						if auth:
							auth.invalidate()
					_stream_failed()
					return
				_stream_stage = 2
			elif st != HTTPClient.STATUS_REQUESTING or age > TIMEOUT:
				_stream_failed()
		2:
			if st != HTTPClient.STATUS_BODY:
				_stream_failed() # dropped: reconnect (and refetch the whole path)
				return
			var chunk := _hc.read_response_body_chunk()
			if chunk.size() > 0:
				_buf += chunk.get_string_from_utf8()
				_parse_events()
			elif _mirror == null and age > TIMEOUT:
				_stream_failed() # connected but nothing arrives (buffering proxy)


func _parse_events() -> void:
	_buf = _buf.replace("\r\n", "\n")
	var i := _buf.find("\n\n")
	while i >= 0:
		var block := _buf.substr(0, i)
		_buf = _buf.substr(i + 2)
		var ev := ""
		var data := ""
		for line in block.split("\n"):
			if line.begins_with("event:"):
				ev = line.substr(6).strip_edges()
			elif line.begins_with("data:"):
				data += line.substr(5).strip_edges()
		_on_event(ev, data)
		i = _buf.find("\n\n")


func _on_event(ev: String, data: String) -> void:
	match ev:
		"put", "patch":
			var d: Variant = JSON.parse_string(data)
			if not (d is Dictionary):
				return
			_fails = 0
			var path := str(d.get("path", "/"))
			var val: Variant = normalize(d.get("data"))
			var m: Variant = _mirror.duplicate(true) if _mirror is Dictionary else _mirror
			if ev == "put":
				m = _put(m, path, val)
			elif val is Dictionary:
				for k in (val as Dictionary).keys():
					m = _put(m, path.trim_suffix("/") + "/" + str(k), val[k])
			_set_mirror(m)
		"auth_revoked", "cancel":
			if auth:
				auth.invalidate()
			if _hc:
				_hc.close()
				_hc = null
			_fails = 0
			_open_stream(db_url)


static func _put(root: Variant, path: String, val: Variant) -> Variant:
	var keys := path.split("/", false)
	if keys.is_empty():
		return val
	var top: Dictionary = root if root is Dictionary else {}
	var node: Dictionary = top
	for j in keys.size() - 1:
		var k := keys[j]
		if not (node.get(k) is Dictionary):
			node[k] = {}
		node = node[k]
	if val == null:
		node.erase(keys[-1])
	else:
		node[keys[-1]] = val
	return top


func _set_mirror(m: Variant) -> void:
	var js := JSON.stringify(m, "", true)
	_mirror = m
	if js == _last_json:
		return
	_last_json = js
	changed.emit(_listen_path, m)
