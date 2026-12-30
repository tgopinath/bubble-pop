extends Node
## Global leaderboards on the shared Baniantree boards (games.baniantreee.com,
## boards defined in that site's src/data/boards.json, data in the Firebase
## project gopinath-apps at Firestore bt_scores/{board}/{period}/{uid}):
##   bubble-stars   stars won across all 2,100 levels (all time, max 6,300)
##   bubble-levels  levels won (all time, max 2,100)
##   bubble-weekly  this week's points: the best score on each level won this
##                  week, added up (best player on this phone; max 5 million)
## This is a GDScript copy of the Baniantree web SDK's standalone path: the
## phone signs in as an anonymous guest (Firebase Auth REST), then reads and
## writes its own entries over the Firestore REST API. The Firestore rules check
## the board, the period (this week +/- 1), the cap, the server timestamp and
## that a new value beats the old one. Entries show as "Player" + four letters;
## family names never leave the phone.
## Offline nothing breaks: values are posted again on the next launch or win.
## Party ("Play with friends") matches never post; only real level wins count.

signal posted(board: String)

const API_KEY := "AIzaSyAAfa2HyBS5G2Jduael4xCK-Dx2QNncWms" # public web key, same as the SDK
const PROJECT := "gopinath-apps"
const DOCS := "projects/%s/databases/(default)/documents" % PROJECT
const FS := "https://firestore.googleapis.com/v1/" + DOCS
const STATE_PATH := "user://global_boards.json"
const TIMEOUT := 10.0

## Same ids, caps and periods as boards.json on the games site.
const BOARDS := {
	"bubble-stars": {"title": "Stars", "sub": "Stars won across all 2,100 levels", "unit": "stars", "min": 1, "max": 6300, "periods": ["all"]},
	"bubble-levels": {"title": "Levels", "sub": "Levels won", "unit": "levels", "min": 1, "max": 2100, "periods": ["all"]},
	"bubble-weekly": {"title": "Weekly", "sub": "This week: best score on each level won, added up", "unit": "pts", "min": 1, "max": 5000000, "periods": ["week"]},
}
const ORDER := ["bubble-weekly", "bubble-stars", "bubble-levels"]

## Posts automatically on launch and after each win. Off in headless runs (the
## tests), so they never touch the network unless they install a fake.
var auto := DisplayServer.get_name() != "headless"
## Tests: Callable(method: String, url: String, body: String, headers: PackedStringArray) -> {code, body}
var fake_http: Callable
var state := {}
var state_path := STATE_PATH
var _busy := false
var _again := false


func _ready() -> void:
	load_state()
	if auto:
		get_tree().create_timer(3.0).timeout.connect(func() -> void: post_progress())


# ------------------------------------------------------------------ pure helpers

## Days since 1970-01-01 of a calendar date "YYYY-MM-DD" (same as the SDK's dayIndex).
static func day_index(date: String) -> int:
	return int(floor(Time.get_unix_time_from_datetime_string(date + "T00:00:00") / 86400.0))


## Monday-based week number (same as the SDK and GameData.week_of).
static func week_index(day: int) -> int:
	return int(floor((day + 3) / 7.0))


## Firestore collection under bt_scores/{board}: all, d<day> or w<week>.
static func period_key(period: String, date: String) -> String:
	if period == "all":
		return "all"
	var d := day_index(date)
	return "d%d" % d if period == "day" else "w%d" % week_index(d)


static func clean_value(board: String, v: Variant) -> int:
	var b: Dictionary = BOARDS.get(board, {})
	if b.is_empty() or not (v is int or v is float):
		return -1
	var n := int(round(float(v)))
	return n if n >= int(b["min"]) and n <= int(b["max"]) else -1


static func guest_name(uid: String) -> String:
	return "Player " + uid.right(4).to_upper()


## What this phone's progress posts: [{board, value}].
static func progress_posts(today: String = "") -> Array:
	if today == "":
		today = Time.get_date_string_from_system()
	var out: Array = []
	var stars := clean_value("bubble-stars", GameData.total_stars())
	if stars > 0:
		out.append({"board": "bubble-stars", "value": stars})
	var won := 0
	for s in GameData.data["stars"]:
		if int(s) > 0:
			won += 1
	var levels := clean_value("bubble-levels", won)
	if levels > 0:
		out.append({"board": "bubble-levels", "value": levels})
	var week := 0
	for r in GameData.lb_week_table(today):
		week = maxi(week, int(r["points"]))
	var pts := clean_value("bubble-weekly", week)
	if pts > 0:
		out.append({"board": "bubble-weekly", "value": pts})
	return out


static func format_value(board: String, v: int) -> String:
	var s := str(v)
	var out := ""
	while s.length() > 3:
		out = "," + s.right(3) + out
		s = s.left(s.length() - 3)
	return s + out + " " + str(BOARDS.get(board, {}).get("unit", ""))


# ------------------------------------------------------------------ local state

func load_state() -> void:
	state = {"uid": "", "refresh": "", "token": "", "expires": 0, "posted": {}}
	if not FileAccess.file_exists(state_path):
		return
	var f := FileAccess.open(state_path, FileAccess.READ)
	if f == null:
		return
	var d: Variant = JSON.parse_string(f.get_as_text())
	if d is Dictionary:
		for k in ["uid", "refresh", "token"]:
			if d.get(k) is String:
				state[k] = d[k]
		if d.get("expires") is float or d.get("expires") is int:
			state["expires"] = int(d["expires"])
		if d.get("posted") is Dictionary:
			state["posted"] = d["posted"]


func save_state() -> void:
	var f := FileAccess.open(state_path, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(state))


## Forget the guest (tests; a reinstall does the same).
func reset_state() -> void:
	DirAccess.remove_absolute(state_path)
	load_state()


# ------------------------------------------------------------------ HTTP

func _http(method: String, url: String, body: String = "", headers: PackedStringArray = PackedStringArray()) -> Dictionary:
	if fake_http.is_valid():
		return fake_http.call(method, url, body, headers)
	var req := HTTPRequest.new()
	req.timeout = TIMEOUT
	add_child(req)
	var m := HTTPClient.METHOD_POST if method == "POST" else HTTPClient.METHOD_GET
	var err := req.request(url, headers, m, body)
	if err != OK:
		req.queue_free()
		return {"code": 0, "body": null}
	var res: Array = await req.request_completed
	req.queue_free()
	var parsed: Variant = JSON.parse_string((res[3] as PackedByteArray).get_string_from_utf8()) if res[0] == HTTPRequest.RESULT_SUCCESS else null
	return {"code": int(res[1]) if res[0] == HTTPRequest.RESULT_SUCCESS else 0, "body": parsed}


func _json_headers(auth: bool) -> PackedStringArray:
	var h := PackedStringArray(["Content-Type: application/json"])
	if auth and str(state["token"]) != "":
		h.append("Authorization: Bearer " + str(state["token"]))
	return h


## Signs in (or refreshes the token of) this phone's anonymous guest. True when ready.
func ensure_auth() -> bool:
	var now := int(Time.get_unix_time_from_system())
	if str(state["token"]) != "" and now < int(state["expires"]) - 60:
		return true
	var r: Dictionary
	if str(state["refresh"]) != "":
		r = await _http("POST", "https://securetoken.googleapis.com/v1/token?key=" + API_KEY,
			"grant_type=refresh_token&refresh_token=" + str(state["refresh"]).uri_encode(),
			PackedStringArray(["Content-Type: application/x-www-form-urlencoded"]))
		if r["code"] == 200 and r["body"] is Dictionary:
			var b: Dictionary = r["body"]
			state["token"] = str(b.get("id_token", ""))
			state["refresh"] = str(b.get("refresh_token", state["refresh"]))
			state["uid"] = str(b.get("user_id", state["uid"]))
			state["expires"] = now + int(str(b.get("expires_in", "3600")))
			save_state()
			return state["token"] != ""
		if r["code"] == 0:
			return false # offline: keep the guest for next time
		state["refresh"] = "" # refused (deleted guest): sign up again below
	r = await _http("POST", "https://identitytoolkit.googleapis.com/v1/accounts:signUp?key=" + API_KEY,
		JSON.stringify({"returnSecureToken": true}), _json_headers(false))
	if r["code"] != 200 or not (r["body"] is Dictionary):
		return false
	var s: Dictionary = r["body"]
	state["token"] = str(s.get("idToken", ""))
	state["refresh"] = str(s.get("refreshToken", ""))
	state["uid"] = str(s.get("localId", ""))
	state["expires"] = now + int(str(s.get("expiresIn", "3600")))
	save_state()
	return state["token"] != "" and state["uid"] != ""


# ------------------------------------------------------------------ writing

## Posts a value to every period of a board; only counts if it beats this guest's
## best there. Returns {ok, online, best, reason}.
func submit(board: String, value: Variant, today: String = "") -> Dictionary:
	var v := clean_value(board, value)
	if v < 0:
		return {"ok": false, "online": false, "best": false, "reason": "out-of-range" if BOARDS.has(board) else "unknown-board"}
	if today == "":
		today = Time.get_date_string_from_system()
	if not await ensure_auth():
		return {"ok": false, "online": false, "best": false, "reason": "offline"}
	var uid := str(state["uid"])
	var any_ok := false
	var improved := false
	for p in BOARDS[board]["periods"]:
		var key := period_key(str(p), today)
		var path := "bt_scores/%s/%s/%s" % [board, key, uid]
		var cur := await _http("GET", FS + "/" + path, "", _json_headers(true))
		if cur["code"] == 0:
			continue
		if cur["code"] == 200 and cur["body"] is Dictionary:
			var old := _int_field(cur["body"], "v")
			if old >= v:
				any_ok = true
				_mark(board, key, v)
				continue
		var write := {"writes": [{
			"update": {"name": DOCS + "/" + path, "fields": {"v": {"integerValue": str(v)}, "name": {"nullValue": null}, "photo": {"nullValue": null}}},
			"updateTransforms": [{"fieldPath": "at", "setToServerValue": "REQUEST_TIME"}],
		}]}
		var res := await _http("POST", FS + ":commit", JSON.stringify(write), _json_headers(true))
		if res["code"] == 200:
			any_ok = true
			improved = true
			_mark(board, key, v)
		elif res["code"] == 401 or res["code"] == 403:
			state["token"] = "" # expired or refused: next call signs in again
	save_state()
	if any_ok:
		posted.emit(board)
	return {"ok": any_ok, "online": any_ok, "best": improved, "reason": "" if any_ok else "offline"}


func _mark(board: String, key: String, v: int) -> void:
	state["posted"]["%s:%s" % [board, key]] = v


## True when this value is already on the board for this period (no need to post).
func already_posted(board: String, v: int, today: String = "") -> bool:
	if today == "":
		today = Time.get_date_string_from_system()
	for p in BOARDS[board]["periods"]:
		if int(state["posted"].get("%s:%s" % [board, period_key(str(p), today)], -1)) < v:
			return false
	return true


## Posts whatever changed since last time (stars, levels, this week's points).
## Safe to call often; one run at a time, and a call during a run queues one more.
func post_progress(today: String = "") -> void:
	if _busy:
		_again = true
		return
	_busy = true
	for p in progress_posts(today):
		if not already_posted(str(p["board"]), int(p["value"]), today):
			var r: Dictionary = await submit(str(p["board"]), p["value"], today)
			if not r["ok"]:
				break # offline: try again next launch or win
	_busy = false
	if _again:
		_again = false
		post_progress(today)


## Called by GameData after a level is won.
func level_won() -> void:
	if auto:
		post_progress()


# ------------------------------------------------------------------ reading

static func _int_field(doc: Dictionary, f: String) -> int:
	var fields: Dictionary = doc.get("fields", {})
	var x: Dictionary = fields.get(f, {})
	if x.has("integerValue"):
		return int(str(x["integerValue"]))
	if x.has("doubleValue"):
		return int(x["doubleValue"])
	return -1


## Top entries for a board: {online, entries: [{rank, uid, name, value, mine}], me: {rank, value} or {}}.
func top(board: String, limit: int = 25, today: String = "") -> Dictionary:
	var offline := {"online": false, "entries": [], "me": {}}
	if not BOARDS.has(board):
		return offline
	if today == "":
		today = Time.get_date_string_from_system()
	var key := period_key(str(BOARDS[board]["periods"][0]), today)
	await ensure_auth() # reading is open to all; signing in just tells us which row is ours
	var q := {"structuredQuery": {"from": [{"collectionId": key}], "orderBy": [{"field": {"fieldPath": "v"}, "direction": "DESCENDING"}], "limit": clampi(limit, 1, 100)}}
	var r := await _http("POST", FS + "/bt_scores/" + board + ":runQuery", JSON.stringify(q), _json_headers(true))
	if r["code"] != 200 or not (r["body"] is Array):
		return offline
	var uid := str(state["uid"])
	var rows: Array = []
	for item in r["body"]:
		if not (item is Dictionary) or not item.has("document"):
			continue
		var doc: Dictionary = item["document"]
		var id := str(doc.get("name", "")).get_file()
		var fields: Dictionary = doc.get("fields", {})
		var nm: Dictionary = fields.get("name", {})
		var at: Dictionary = fields.get("at", {})
		rows.append({"uid": id, "name": str(nm["stringValue"]) if nm.has("stringValue") else guest_name(id),
			"value": _int_field(doc, "v"), "at": str(at.get("timestampValue", "")), "mine": id == uid and uid != ""})
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a["value"]) > int(b["value"]) or (int(a["value"]) == int(b["value"]) and str(a["at"]) < str(b["at"])))
	var rank := 0
	for i in rows.size():
		if i == 0 or int(rows[i]["value"]) != int(rows[i - 1]["value"]):
			rank = i + 1
		rows[i]["rank"] = rank
		rows[i].erase("at")
	var me := {}
	for e in rows:
		if e["mine"]:
			me = {"rank": e["rank"], "value": e["value"]}
	if me.is_empty() and uid != "":
		me = await _my_rank(board, key, uid)
	return {"online": true, "entries": rows, "me": me}


func _my_rank(board: String, key: String, uid: String) -> Dictionary:
	var own := await _http("GET", FS + "/bt_scores/%s/%s/%s" % [board, key, uid], "", _json_headers(true))
	if own["code"] != 200 or not (own["body"] is Dictionary):
		return {}
	var v := _int_field(own["body"], "v")
	var q := {"structuredAggregationQuery": {
		"structuredQuery": {"from": [{"collectionId": key}], "where": {"fieldFilter": {"field": {"fieldPath": "v"}, "op": "GREATER_THAN", "value": {"integerValue": str(v)}}}},
		"aggregations": [{"alias": "n", "count": {}}],
	}}
	var r := await _http("POST", FS + "/bt_scores/" + board + ":runAggregationQuery", JSON.stringify(q), _json_headers(true))
	if r["code"] != 200 or not (r["body"] is Array) or (r["body"] as Array).is_empty():
		return {}
	var agg: Dictionary = (r["body"][0] as Dictionary).get("result", {}).get("aggregateFields", {}).get("n", {})
	return {"rank": int(str(agg.get("integerValue", "0"))) + 1, "value": v}
