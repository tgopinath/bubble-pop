extends TestBase
## Visual check of the World tab (global boards) with a fake server, saved as PNGs.
## Run windowed:  godot --path . --resolution 360x780 res://tests/world_tour.tscn -- out=/tmp/shots
## Never touches the network.

var online := true
var out_dir := "user://"


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("out="):
			out_dir = a.substr(4)
	get_tree().create_timer(60.0, true).timeout.connect(func() -> void: get_tree().quit(2)) # never hang
	await detach_from_scene()
	GlobalBoards.state_path = "user://test_global_boards.json"
	GlobalBoards.reset_state()
	GlobalBoards.fake_http = _fake
	for i in 12:
		GameData.complete_level(i + 1, 3 if i % 3 else 2, 1800 + i * 90)
	var s: Node = await goto("scores")
	s.show_mode("world")
	await secs(1.0)
	await _snap("bubble-world-week.png")
	(s.find_child("Board_bubble-stars", true, false) as AnimButton).pressed.emit()
	await secs(1.0)
	await _snap("bubble-world-stars.png")
	online = false
	s.load_world()
	await secs(1.0)
	await _snap("bubble-world-offline.png")
	GlobalBoards.reset_state()
	GlobalBoards.fake_http = Callable()
	clear_test_save()
	finish()


func _snap(name: String) -> void:
	await frames(4)
	var img := get_viewport().get_texture().get_image()
	img.save_png(out_dir.path_join(name))
	print("saved ", out_dir.path_join(name), " ", img.get_size())


func _fake(method: String, url: String, body: String, _headers: PackedStringArray) -> Dictionary:
	if not online:
		return {"code": 0, "body": null}
	if url.contains("accounts:signUp"):
		return {"code": 200, "body": {"idToken": "t", "refreshToken": "r", "localId": "guestX9AB", "expiresIn": "3600"}}
	if method == "GET":
		return {"code": 404, "body": {}}
	if url.ends_with(":commit"):
		return {"code": 200, "body": {}}
	if url.ends_with(":runQuery"):
		var board := url.get_file().trim_suffix(":runQuery")
		var key: String = JSON.parse_string(body)["structuredQuery"]["from"][0]["collectionId"]
		var base := 52000 if board == "bubble-weekly" else (5400 if board == "bubble-stars" else 1900)
		var ids := ["k3vaRAVI", "m9QK7QK2", "pp01ARJN", "zz88MEEN", "guestX9AB", "aa11DIVY", "bb22KART"]
		var rows: Array = []
		for i in ids.size():
			var v := int(base * (1.0 - i * 0.11)) if ids[i] != "guestX9AB" else (24390 if board == "bubble-weekly" else (35 if board == "bubble-stars" else 12))
			rows.append({"document": {"name": "%s/bt_scores/%s/%s/%s" % [GlobalBoards.DOCS, board, key, ids[i]], "fields": {"v": {"integerValue": str(v)}, "at": {"timestampValue": "2026-12-30T10:00:0%dZ" % i}}}})
		return {"code": 200, "body": rows}
	return {"code": 404, "body": {}}
