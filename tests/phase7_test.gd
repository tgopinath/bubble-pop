extends TestBase
## Phase 7: save format and integrity, backup recovery, damaged and
## hand-edited files, version-1 migration, coalesced writes, the clock-
## rollback guard, offline-only code, and resuming an interrupted level.
## Run:  godot --path . res://tests/phase7_test.tscn

var g: Node


func _ready() -> void:
	await detach_from_scene()
	_format_and_round_trip()
	await _coalesced_writes()
	_backup_recovery()
	_both_damaged()
	_legacy_migration()
	_sanitizing()
	_never_saves_empty()
	_clock_rollback()
	_offline_only()
	await _resume_level()
	await _resume_edge_cases()
	await _resume_menu_prompt()
	finish()


func _text(p: String) -> String:
	return FileAccess.get_file_as_string(p)


func _write(p: String, t: String) -> void:
	var f := FileAccess.open(p, FileAccess.WRITE)
	f.store_string(t)
	f.close()


func _format_and_round_trip() -> void:
	GameData.add_coins(11)
	(GameData.data["stars"] as Array)[3] = 2
	GameData.set_setting("colorblind", true)
	GameData.save_game()
	var t := _text(GameData.save_path)
	var nl := t.find("\n")
	var head := t.substr(0, nl).split(" ")
	ok(head[0] == "#BUBBLEPOP" and int(head[1]) == GameData.SAVE_VERSION, "save starts with the versioned header")
	ok(t.substr(nl + 1).md5_text() == head[2], "header checksum matches the body")
	var coins := GameData.coins()
	GameData.load_game()
	ok(GameData.coins() == coins and GameData.stars_for(3) == 2 and bool(GameData.setting("colorblind")),
			"coins, stars and settings survive a reload")
	ok(GameData.load_source == "main", "a healthy save loads from the main file")
	GameData.set_setting("colorblind", false)
	GameData.save_game()
	ok(not FileAccess.file_exists(GameData.save_path + ".tmp"), "no temp file is left behind")
	ok(GameData._read_save(GameData.backup_path()) != null, "the previous good save is kept as a backup")


func _coalesced_writes() -> void:
	GameData.save_game()
	var before := _text(GameData.save_path)
	GameData.add_coins(1)
	GameData.add_booster("bomb", 1)
	GameData.add_coins(1)
	ok(_text(GameData.save_path) == before, "several changes in one frame are not written one by one")
	await frames(2)
	GameData.load_game()
	ok(_text(GameData.save_path) != before, "they are written together at the end of the frame")
	GameData.add_coins(-2)
	GameData.add_booster("bomb", -1)
	GameData.save_game()


func _backup_recovery() -> void:
	GameData.data["coins"] = 1234
	GameData.save_game()
	GameData.data["coins"] = 5678
	GameData.save_game()
	var t := _text(GameData.save_path)
	_write(GameData.save_path, t.substr(0, t.length() / 2)) # power cut mid-write
	GameData.load_game()
	ok(GameData.load_source == "backup" and GameData.coins() == 1234, "a truncated save is recovered from the backup")
	ok(GameData._read_save(GameData.save_path) != null, "the recovered save is rewritten immediately")
	# a flipped byte (checksum mismatch) is caught too, even though the JSON parses
	GameData.data["coins"] = 900
	GameData.save_game()
	GameData.data["coins"] = 901
	GameData.save_game()
	_write(GameData.save_path, _text(GameData.save_path).replace("901", "999"))
	GameData.load_game()
	ok(GameData.coins() == 900, "a tampered save fails its checksum and the backup is used")
	_write(GameData.save_path, "")
	GameData.load_game()
	ok(GameData.load_source == "backup", "an empty save file falls back to the backup")


func _both_damaged() -> void:
	_write(GameData.save_path, "#BUBBLEPOP 2 nope\n{bad")
	_write(GameData.backup_path(), "garbage")
	GameData.load_game()
	ok(GameData.load_source == "new" and GameData.coins() == 300, "with both files unreadable the game starts fresh instead of crashing")
	ok(FileAccess.file_exists(GameData.save_path + ".corrupt"), "the unreadable save is kept aside as .corrupt")
	GameData.save_game()


func _legacy_migration() -> void:
	wipe_test_save()
	_write(GameData.save_path, JSON.stringify({"version": 1, "unlocked": 12, "coins": 777,
			"stars": [0, 3, 3, 2], "settings": {"music": false}}))
	GameData.load_game()
	ok(GameData.load_source == "legacy" and GameData.coins() == 777 and GameData.unlocked() == 12
			and GameData.stars_for(2) == 3 and not bool(GameData.setting("music")), "a version-1 save is migrated with nothing lost")
	ok(_text(GameData.save_path).begins_with("#BUBBLEPOP 2 "), "and rewritten in the new format")
	GameData.set_setting("music", true)


func _sanitizing() -> void:
	var d := GameData._sanitize({
		"unlocked": "abc", "coins": -50, "stars": [9, 5, "x", 2.0, -1],
		"best": {"7": 900, "zzz": 4, "999": 5}, "boosters": {"bomb": 1e12, "fake": 3},
		"stats": {"levels_won": -3}, "ach": {"first_win": "hacked", "win_10": "claimed"},
		"daily": {"last": "not a date", "streak": 99},
		"settings": {"music": "yes", "music_vol": 7, "sfx_vol": -2, "vibration": false},
		"extra": "ignored",
	})
	ok(d["coins"] == 0 and d["boosters"]["bomb"] == GameData.MAX_BOOSTERS and not d["boosters"].has("fake"),
			"coins and boosters are clamped, unknown boosters dropped")
	ok(d["stars"][0] == 0 and d["stars"][1] == 3 and d["stars"][2] == 0 and d["stars"][3] == 2 and d["stars"][4] == 0,
			"stars are forced to 0–3 integers")
	ok(int(d["unlocked"]) == 4, "a level with stars always unlocks the next one (bad 'unlocked' repaired)")
	ok(d["best"].size() == 1 and d["best"]["7"] == 900, "best scores keep only real levels")
	ok(d["stats"]["levels_won"] == 0 and not d["ach"].has("first_win") and d["ach"]["win_10"] == "claimed",
			"stats can't go negative and achievement states are validated")
	ok(d["daily"]["last"] == "" and d["daily"]["streak"] == 0, "a broken daily date resets the streak safely")
	ok(d["settings"]["music"] == true and d["settings"]["music_vol"] == 1.0 and d["settings"]["sfx_vol"] == 0.0
			and d["settings"]["vibration"] == false, "settings keep their types and 0–1 volume range")
	ok(not d.has("extra"), "unknown keys are dropped")


func _never_saves_empty() -> void:
	GameData.save_game()
	var before := _text(GameData.save_path)
	var keep: Dictionary = GameData.data
	GameData.data = {}
	GameData.save_game()
	ok(_text(GameData.save_path) == before, "an empty in-memory state never overwrites the save")
	GameData.data = keep


func _clock_rollback() -> void:
	GameData.data["daily"] = {"last": "2026-12-10", "streak": 4}
	var st := GameData.daily_status("2026-12-08")
	ok(not st["can_claim"] and int(st["streak"]) == 4, "turning the clock back gives no extra daily reward and keeps the streak")
	ok(bool(GameData.daily_status("2026-12-11")["can_claim"]), "the next real day can still be claimed")
	GameData.data["daily"] = {"last": "", "streak": 0}


func _offline_only() -> void:
	var bad := ["HTTPRequest", "HTTPClient", "WebSocketPeer", "StreamPeerTCP", "PacketPeerUDP",
			"ENetMultiplayerPeer", "shell_open"]
	var hits: Array = []
	for dir in ["res://autoload", "res://scripts/game", "res://scripts/ui", "res://scripts/screens"]:
		for f in DirAccess.get_files_at(dir):
			if not f.ends_with(".gd"):
				continue
			var code := FileAccess.get_file_as_string(dir + "/" + f)
			for w in bad:
				if code.contains(w):
					hits.append("%s:%s" % [f, w])
	ok(hits.is_empty(), "game code uses no network APIs, so it plays fully offline %s" % ("" if hits.is_empty() else str(hits)))


# ---------------------------------------------------------------- resume

func _open(level: int) -> Node:
	GameData.current_level = level
	var scene: Node = await goto("game")
	await secs(0.2)
	return scene


func _wait_turn() -> void:
	var t0 := Time.get_ticks_msec()
	while g.state != g.St.AIM and g.state != g.St.DONE and Time.get_ticks_msec() - t0 < 6000:
		await frames(1)
	await secs(0.2)


func _resume_level() -> void:
	GameData.data["unlocked"] = 10
	GameData.clear_resume()
	g = await _open(4)
	ok(not g.resumed, "a level with no snapshot starts fresh")
	Router.handle_back() # close the intro
	await secs(0.4)
	g.fire_at_angle(deg_to_rad(-80.0))
	await _wait_turn()
	g.fire_at_angle(deg_to_rad(-110.0))
	await _wait_turn()
	g.use_booster("rainbow")
	var bombs_before := GameData.booster_count("rainbow")
	var moves: int = g.moves
	var score: int = g.score
	var cells: int = g.board.grid.size()
	var q0: int = int(g.queue[0]["sp"])
	g.on_app_paused() # phone sends the app to the background
	ok(FileAccess.file_exists(GameData.resume_path()), "backgrounding mid-level writes a resume snapshot")
	ok(get_tree().paused, "and pauses the game")
	# the OS kills the app: the next launch opens the level fresh from disk
	g = await _open(4)
	ok(g.resumed, "reopening the level restores the snapshot")
	ok(g.moves == moves and g.score == score and g.board.grid.size() == cells,
			"moves, score and every bubble come back exactly (%d/%d bubbles)" % [g.board.grid.size(), cells])
	ok(int(g.queue[0]["sp"]) == q0 and q0 == GC.Sp.RAINBOW and GameData.booster_count("rainbow") == bombs_before,
			"a loaded booster is still loaded and wasn't charged twice")
	ok(Router.modal_stack.size() == 1, "a Welcome Back card offers Continue or Restart")
	Router.handle_back()
	await secs(0.4)
	ok(g.state == g.St.AIM, "Continue goes straight back to aiming")
	g._pause()
	await frames(2)
	var restart: Button = null
	for b in Router.modal_stack.back().find_children("*", "Button", true, false):
		if (b as Button).text.contains("Restart"):
			restart = b
	restart.pressed.emit()
	await frames(2)
	ok(not FileAccess.file_exists(GameData.resume_path()), "Restart discards the snapshot")
	while Router.is_busy():
		await frames(1)
	g = get_tree().current_scene
	await secs(0.2)
	ok(not g.resumed and g.moves == int(g.def["moves"]), "and the level starts over with full moves")


func _resume_edge_cases() -> void:
	# winning clears the snapshot
	Router.handle_back()
	await secs(0.4)
	g.save_snapshot()
	ok(FileAccess.file_exists(GameData.resume_path()), "snapshot written for the next checks")
	g.board.clear_all()
	g.board.add_bubble(Vector2i(4, 0), 1)
	g.board.add_bubble(Vector2i(5, 0), 1)
	g.objective = {"type": "clear"}
	g.queue[0] = {"c": 1, "sp": GC.Sp.NONE}
	g._sync_shooter()
	g.fire_at_angle((g.board.cell_pos(Vector2i(6, 0)) - g.launcher).angle())
	await _wait_turn()
	ok(g.state == g.St.DONE and not FileAccess.file_exists(GameData.resume_path()), "finishing the level clears the snapshot")
	# a snapshot for another level is dropped when a different level starts
	GameData.save_resume({"level": 3, "cells": [[0, 0, 1, 0, 0]], "moves": 9})
	g = await _open(5)
	ok(not g.resumed and GameData.load_resume().is_empty(), "starting a different level abandons the old snapshot")
	# damaged snapshot → fresh start, no crash
	_write(GameData.resume_path(), "#BUBBLEPOP 2 x\n{")
	g = await _open(5)
	ok(not g.resumed, "a damaged snapshot is ignored and the level starts fresh")
	# hand-edited snapshot with junk cells keeps only valid bubbles
	GameData.save_resume({"level": 5, "moves": 7, "score": 50, "queue": [{"c": 0, "sp": 0}, {"c": 1, "sp": 0}],
			"cells": [[0, 0, 1, 0, 0], [1, 0, 2, 0, 0], [99, 0, 1, 0, 0], [2, 0, 77, 0, 0], [3, 0, -1, 0, 0], "x"]})
	g = await _open(5)
	ok(g.resumed and g.board.grid.size() == 2 and g.moves == 7, "junk cells in a snapshot are skipped, valid ones restored")
	GameData.clear_resume()


func _resume_menu_prompt() -> void:
	GameData.save_resume({"level": 6, "cells": [[0, 0, 1, 0, 0], [1, 0, 2, 0, 0]], "moves": 12,
			"queue": [{"c": 0, "sp": 0}, {"c": 1, "sp": 0}]})
	var menu_script: GDScript = load("res://scripts/screens/main_menu.gd")
	menu_script.set("_resume_prompted", false)
	await goto("menu")
	await secs(0.9)
	var titles: Array = []
	for m in Router.modal_stack:
		titles.append(str((m as Node).find_children("*", "Label", true, false)[0].text))
	ok(titles.size() == 1 and titles[0].contains("Unfinished"), "launching with a saved run offers to continue it %s" % str(titles))
	var cont: Button = null
	for b in Router.modal_stack.back().find_children("*", "Button", true, false):
		if (b as Button).text.contains("Continue Level 6"):
			cont = b
	cont.pressed.emit()
	await frames(3)
	while Router.is_busy():
		await frames(1)
	g = get_tree().current_scene
	ok(g.name == "Game" and g.level == 6 and g.resumed, "Continue opens that level where it was left")
	GameData.clear_resume()
