class_name GuestAuth
extends Node
## Anonymous Firebase sign-in over REST (Identity Toolkit + Secure Token), the
## same way autoload/global_boards.gd signs in, but with its own saved guest
## and configurable endpoints so the tests can point it at the Auth emulator
## and run two players in one process. Works the same on Android and the web
## export (plain HTTPRequest, no plugin, no JavaScript bridge).

const API_KEY := GlobalBoards.API_KEY
const TIMEOUT := 10.0

var identity_url := "https://identitytoolkit.googleapis.com"
var token_url := "https://securetoken.googleapis.com"
var state_path := "user://online_guest.json"
var state := {"uid": "", "refresh": "", "token": "", "expires": 0}
var _busy := false
## Off in the offline tests: never signs in.
var enabled := true


## Points sign-in at the Auth emulator (host like "127.0.0.1:9099").
func use_emulator(host: String) -> void:
	identity_url = "http://%s/identitytoolkit.googleapis.com" % host
	token_url = "http://%s/securetoken.googleapis.com" % host


func uid() -> String:
	return str(state["uid"])


func token() -> String:
	return str(state["token"])


func load_state() -> void:
	state = {"uid": "", "refresh": "", "token": "", "expires": 0}
	if not FileAccess.file_exists(state_path):
		return
	var f := FileAccess.open(state_path, FileAccess.READ)
	var d: Variant = JSON.parse_string(f.get_as_text()) if f else null
	if d is Dictionary:
		for k in ["uid", "refresh", "token"]:
			if d.get(k) is String:
				state[k] = d[k]
		if d.get("expires") is float or d.get("expires") is int:
			state["expires"] = int(d["expires"])


func save_state() -> void:
	var f := FileAccess.open(state_path, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(state))


func forget() -> void:
	DirAccess.remove_absolute(state_path)
	load_state()


## Next request must fetch a fresh token (after a 401 or "auth_revoked").
func invalidate() -> void:
	state["token"] = ""
	state["expires"] = 0


## Signs in (or refreshes). True when a token is ready.
func ensure() -> bool:
	if not enabled:
		return false
	while _busy:
		await get_tree().process_frame
	var now := int(Time.get_unix_time_from_system())
	if token() != "" and now < int(state["expires"]) - 120:
		return true
	_busy = true
	var ok := await _sign_in(now)
	_busy = false
	return ok


func _sign_in(now: int) -> bool:
	if str(state["refresh"]) != "":
		var r := await _post(token_url + "/v1/token?key=" + API_KEY,
				"grant_type=refresh_token&refresh_token=" + str(state["refresh"]).uri_encode(),
				"application/x-www-form-urlencoded")
		if r["code"] == 200 and r["body"] is Dictionary:
			var b: Dictionary = r["body"]
			state["token"] = str(b.get("id_token", ""))
			state["refresh"] = str(b.get("refresh_token", state["refresh"]))
			state["uid"] = str(b.get("user_id", state["uid"]))
			state["expires"] = now + int(str(b.get("expires_in", "3600")))
			save_state()
			return token() != ""
		if r["code"] == 0:
			return false # offline: keep the guest for later
		state["refresh"] = "" # the guest was removed: make a new one
	var s := await _post(identity_url + "/v1/accounts:signUp?key=" + API_KEY, JSON.stringify({"returnSecureToken": true}), "application/json")
	if s["code"] != 200 or not (s["body"] is Dictionary):
		return false
	var d: Dictionary = s["body"]
	state["token"] = str(d.get("idToken", ""))
	state["refresh"] = str(d.get("refreshToken", ""))
	state["uid"] = str(d.get("localId", ""))
	state["expires"] = now + int(str(d.get("expiresIn", "3600")))
	save_state()
	return token() != "" and uid() != ""


func _post(url: String, body: String, ctype: String) -> Dictionary:
	var req := HTTPRequest.new()
	req.timeout = TIMEOUT
	add_child(req)
	if req.request(url, PackedStringArray(["Content-Type: " + ctype]), HTTPClient.METHOD_POST, body) != OK:
		req.queue_free()
		return {"code": 0, "body": null}
	var res: Array = await req.request_completed
	req.queue_free()
	if res[0] != HTTPRequest.RESULT_SUCCESS:
		return {"code": 0, "body": null}
	return {"code": int(res[1]), "body": JSON.parse_string((res[3] as PackedByteArray).get_string_from_utf8())}
