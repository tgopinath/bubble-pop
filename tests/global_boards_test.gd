extends TestBase
## Global leaderboards (autoload/global_boards.gd) against a fake Firebase:
## period keys match the web SDK, what a phone posts (stars, levels won, this
## week's points) and within the caps, anonymous sign-in and token refresh, the
## Firestore REST writes (server timestamp, only-improve), offline behaviour,
## reading the top list and our rank, and the World tab on the leaderboard
## screen. Never touches the network.
## Run:  godot --headless --path . res://tests/global_boards_test.tscn

var calls: Array = []
var online := true
var docs := {} # "bt_scores/b/p/uid" -> {"v": int, "at": String}
var signups := 0
var refreshes := 0
var commits: Array = []
const UID := "guestuidabc7QK2"


func _ready() -> void:
	await detach_from_scene()
	GlobalBoards.state_path = "user://test_global_boards.json"
	GlobalBoards.reset_state()
	GlobalBoards.fake_http = _fake
	_keys()
	_values()
	await _posting()
	await _reading()
	await _screen()
	GlobalBoards.reset_state()
	GlobalBoards.fake_http = Callable()
	clear_test_save()
	finish()


# ------------------------------------------------------------------ fake Firebase

func _fake(method: String, url: String, body: String, headers: PackedStringArray) -> Dictionary:
	calls.append([method, url])
	if not online:
		return {"code": 0, "body": null}
	if url.contains("accounts:signUp"):
		signups += 1
		return {"code": 200, "body": {"idToken": "tok%d" % signups, "refreshToken": "ref", "localId": UID, "expiresIn": "3600"}}
	if url.contains("securetoken.googleapis.com"):
		refreshes += 1
		return {"code": 200, "body": {"id_token": "fresh", "refresh_token": "ref", "user_id": UID, "expires_in": "3600"}}
	var authed := false
	for h in headers:
		authed = authed or h.begins_with("Authorization: Bearer ")
	var base := GlobalBoards.FS + "/"
	if method == "GET":
		var path := url.trim_prefix(base)
		return {"code": 200, "body": {"name": path, "fields": {"v": {"integerValue": str(docs[path]["v"])}}}} if docs.has(path) else {"code": 404, "body": {}}
	if url.ends_with(":commit"):
		var w: Dictionary = JSON.parse_string(body)["writes"][0]
		commits.append(w)
		var path := str(w["update"]["name"]).trim_prefix(GlobalBoards.DOCS + "/")
		var v := int(str(w["update"]["fields"]["v"]["integerValue"]))
		var uid := path.get_file()
		var timed: bool = w.get("updateTransforms", [{}])[0].get("setToServerValue", "") == "REQUEST_TIME"
		# the rules: own entry, signed in, server time, only improve
		if not authed or uid != UID or not timed or (docs.has(path) and int(docs[path]["v"]) >= v):
			return {"code": 403, "body": {}}
		docs[path] = {"v": v, "at": "2026-12-30T10:00:%02dZ" % docs.size()}
		return {"code": 200, "body": {}}
	if url.ends_with(":runQuery"):
		var q: Dictionary = JSON.parse_string(body)["structuredQuery"]
		var board := url.trim_prefix(base + "bt_scores/").trim_suffix(":runQuery")
		var prefix := "bt_scores/%s/%s/" % [board, q["from"][0]["collectionId"]]
		var out: Array = []
		for p in docs:
			if str(p).begins_with(prefix):
				out.append({"document": {"name": GlobalBoards.DOCS + "/" + p, "fields": {"v": {"integerValue": str(docs[p]["v"])}, "name": {"nullValue": null}, "at": {"timestampValue": docs[p]["at"]}}}})
		out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["document"]["fields"]["v"]["integerValue"]) > int(b["document"]["fields"]["v"]["integerValue"]))
		return {"code": 200, "body": out.slice(0, int(q["limit"]))}
	if url.ends_with(":runAggregationQuery"):
		var sq: Dictionary = JSON.parse_string(body)["structuredAggregationQuery"]["structuredQuery"]
		var board := url.trim_prefix(base + "bt_scores/").trim_suffix(":runAggregationQuery")
		var prefix := "bt_scores/%s/%s/" % [board, sq["from"][0]["collectionId"]]
		var above := int(str(sq["where"]["fieldFilter"]["value"]["integerValue"]))
		var n := 0
		for p in docs:
			if str(p).begins_with(prefix) and int(docs[p]["v"]) > above:
				n += 1
		return {"code": 200, "body": [{"result": {"aggregateFields": {"n": {"integerValue": str(n)}}}}]}
	return {"code": 404, "body": {}}


func _sorted(a: Array) -> Array:
	var b := a.duplicate()
	b.sort()
	return b


func _seed(board: String, key: String, uid: String, v: int) -> void:
	docs["bt_scores/%s/%s/%s" % [board, key, uid]] = {"v": v, "at": "2026-12-29T09:00:00Z"}


# ------------------------------------------------------------------ checks

func _keys() -> void:
	ok(GlobalBoards.day_index("1970-01-01") == 0 and GlobalBoards.day_index("2026-12-30") == 20817, "day index matches the web SDK (2026-12-30 = 20817)")
	var mon := GlobalBoards.week_index(GlobalBoards.day_index("2026-12-28"))
	ok(GlobalBoards.week_index(GlobalBoards.day_index("2027-01-03")) == mon and GlobalBoards.week_index(GlobalBoards.day_index("2026-12-27")) == mon - 1, "weeks run Monday to Sunday")
	ok(mon == GameData.week_of("2026-12-30"), "same week number as the family weekly board")
	ok(GlobalBoards.period_key("all", "2026-12-30") == "all" and GlobalBoards.period_key("week", "2026-12-30") == "w%d" % mon and GlobalBoards.period_key("day", "2026-12-30") == "d20817", "period keys: all, w<week>, d<day>")


func _values() -> void:
	ok(GlobalBoards.clean_value("bubble-stars", 6300) == 6300 and GlobalBoards.clean_value("bubble-stars", 6301) == -1 and GlobalBoards.clean_value("bubble-stars", 0) == -1, "stars capped at 6,300 (2,100 levels x 3)")
	ok(GlobalBoards.clean_value("bubble-levels", 2100) == 2100 and GlobalBoards.clean_value("bubble-levels", 2101) == -1, "levels capped at 2,100")
	ok(GlobalBoards.clean_value("bubble-weekly", 5000000) == 5000000 and GlobalBoards.clean_value("bubble-weekly", 5000001) == -1, "weekly points capped at 5 million")
	ok(GlobalBoards.clean_value("bubble-made-up", 5) == -1 and GlobalBoards.clean_value("bubble-stars", "12") == -1, "unknown boards and non-numbers refused")
	ok(GlobalBoards.guest_name(UID) == "Player 7QK2", "guests show as Player + last four letters")
	ok(GlobalBoards.format_value("bubble-weekly", 1234567) == "1,234,567 pts", "values formatted")


func _posting() -> void:
	clear_test_save()
	GameData.load_game()
	ok(GlobalBoards.progress_posts().is_empty(), "a new phone posts nothing")
	GameData.complete_level(1, 3, 1200)
	GameData.complete_level(2, 2, 900)
	GameData.lb_record_match(["Amma", "Appa"], ["Amma"]) # party matches never count
	ok(calls.is_empty(), "a win posts nothing while posting is off (tests, headless)")
	var posts := GlobalBoards.progress_posts()
	ok(posts == [{"board": "bubble-stars", "value": 5}, {"board": "bubble-levels", "value": 2}, {"board": "bubble-weekly", "value": 2100}], "posts: stars, levels won and this week's points %s" % str(posts))

	online = false
	await GlobalBoards.post_progress()
	ok(calls.size() == 1 and str(GlobalBoards.state["uid"]) == "" and (GlobalBoards.state["posted"] as Dictionary).is_empty(), "offline: one try, nothing marked as posted")
	var r: Dictionary = await GlobalBoards.submit("bubble-stars", 5)
	ok(not r["ok"] and r["reason"] == "offline", "offline submit says so")

	online = true
	calls.clear()
	await GlobalBoards.post_progress()
	var today := Time.get_date_string_from_system()
	var wk := GlobalBoards.period_key("week", today)
	ok(signups == 1 and str(GlobalBoards.state["uid"]) == UID, "back online: signs in once as an anonymous guest")
	ok(commits.size() == 3 and docs.get("bt_scores/bubble-stars/all/" + UID, {}).get("v") == 5 and docs.get("bt_scores/bubble-levels/all/" + UID, {}).get("v") == 2
			and docs.get("bt_scores/bubble-weekly/%s/%s" % [wk, UID], {}).get("v") == 2100, "all three boards written to the right periods")
	var w: Dictionary = commits[0]
	ok(w["update"]["fields"]["v"].has("integerValue") and _sorted((w["update"]["fields"] as Dictionary).keys()) == ["name", "photo", "v"] and w["update"]["fields"]["name"]["nullValue"] == null,
			"writes v as an integer with no name (family names stay on the phone)")
	ok(w["updateTransforms"] == [{"fieldPath": "at", "setToServerValue": "REQUEST_TIME"}], "the timestamp is the server's")
	calls.clear()
	await GlobalBoards.post_progress()
	ok(calls.is_empty(), "nothing changed: nothing sent")

	GameData.complete_level(3, 3, 1500)
	commits.clear()
	await GlobalBoards.post_progress()
	ok(commits.size() == 3 and docs["bt_scores/bubble-stars/all/" + UID]["v"] == 8 and docs["bt_scores/bubble-weekly/%s/%s" % [wk, UID]]["v"] == 3600, "a new win posts the new totals")
	GameData.complete_level(1, 1, 100) # replaying a level with fewer stars changes nothing
	commits.clear()
	await GlobalBoards.post_progress()
	ok(commits.is_empty(), "no improvement, no writes")

	_seed("bubble-levels", "all", UID, 50) # a better value already online (another install)
	commits.clear()
	r = await GlobalBoards.submit("bubble-levels", 4)
	ok(commits.is_empty() and r["ok"] and not r["best"], "an older best online is never lowered")
	calls.clear()
	r = await GlobalBoards.submit("bubble-stars", 9000)
	ok(not r["ok"] and r["reason"] == "out-of-range" and calls.is_empty(), "over the cap: refused before any request")
	r = await GlobalBoards.submit("bubble-coins", 10)
	ok(r["reason"] == "unknown-board", "unknown board refused")

	GlobalBoards.state["expires"] = 0
	calls.clear()
	await GlobalBoards.ensure_auth()
	ok(refreshes == 1 and signups == 1 and str(GlobalBoards.state["token"]) == "fresh", "an expired token is refreshed, the guest is kept")
	GlobalBoards.save_state()
	GlobalBoards.load_state()
	ok(str(GlobalBoards.state["uid"]) == UID and (GlobalBoards.state["posted"] as Dictionary).size() >= 3, "guest and posted values survive a restart")


func _reading() -> void:
	_seed("bubble-stars", "all", "aaaaWXYZ", 300)
	_seed("bubble-stars", "all", "bbbbKLMN", 120)
	_seed("bubble-stars", "all", "ccccPQRS", 120)
	var t: Dictionary = await GlobalBoards.top("bubble-stars", 25)
	var e: Array = t["entries"]
	ok(t["online"] and e.size() == 4 and e[0]["name"] == "Player WXYZ" and e[0]["rank"] == 1 and e[1]["rank"] == 2 and e[2]["rank"] == 2 and e[3]["rank"] == 4, "top list: best first, ties share a rank")
	ok(e[3]["mine"] and e[3]["value"] == 8 and t["me"] == {"rank": 4, "value": 8}, "our row is marked")
	t = await GlobalBoards.top("bubble-stars", 2)
	ok((t["entries"] as Array).size() == 2 and t["me"] == {"rank": 4, "value": 8}, "outside the top: our rank is counted on the server")
	online = false
	t = await GlobalBoards.top("bubble-stars", 25)
	ok(not t["online"] and (t["entries"] as Array).is_empty(), "offline top says so")
	online = true


func _screen() -> void:
	var s: Node = await goto("scores")
	s.show_mode("world")
	await secs(0.3)
	var r: Array = s.rows()
	ok(s.world_state == "ready" and s.world_board == "bubble-weekly" and r.size() == 1 and str(r[0][1]) == "Player 7QK2 (you)" and str(r[0][2]) == "3,600 pts" and r[0][3] == true,
			"World tab opens on this week's points, this phone marked %s" % str(r))
	ok(s._boards_row.visible and not s._who_card.visible, "World tab shows the board picker, not the family picker")
	(s.find_child("Board_bubble-stars", true, false) as AnimButton).pressed.emit()
	await secs(0.3)
	r = s.rows()
	ok(s.world_board == "bubble-stars" and r.size() == 4 and str(r[0][1]) == "Player WXYZ" and str(r[3][1]).ends_with("(you)") and r[3][3] == true, "Stars board lists everyone, ties share a rank %s" % str(r))
	online = false
	s.load_world()
	await secs(0.3)
	ok(s.world_state == "offline" and s.find_child("Retry", true, false) != null, "offline: a friendly note and Try Again")
	online = true
	s.show_mode("week")
	ok(s._who_card.visible and not s._boards_row.visible and s.rows().size() >= 1, "family tabs still work")
