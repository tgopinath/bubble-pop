extends TestBase
## Phase 7: save/load and offline. Versioned, checksummed, crash-safe saves;
## recovery from corrupt, truncated, tampered and half-written files;
## migration of the v1 format; sanitising bad values; daily rewards offline.
## Run:  godot --headless --path . res://tests/phase7_test.tscn


func _ready() -> void:
	await detach_from_scene()
	_fresh_and_format()
	_round_trip()
	_atomic_files()
	_corruption()
	_crash_mid_save()
	_migration()
	_sanitize()
	_daily_offline()
	await _settings_persist()
	clear_test_save()
	finish()


func _write(path: String, text: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)
	f.close()


func _fresh() -> void:
	clear_test_save()
	GameData.load_game()


func _fresh_and_format() -> void:
	_fresh()
	ok(GameData.load_status == "new" and GameData.coins() == 300 and GameData.unlocked() == 1, "no save file: fresh defaults")
	ok(GameData.save_game(), "save_game reports success")
	var text := FileAccess.get_file_as_string(GameData.save_path)
	var header := text.substr(0, text.find("\n")).split(" ")
	ok(header.size() == 3 and header[0] == GameData.HEADER_TAG and header[1] == str(GameData.SAVE_VERSION),
			"save starts with a versioned header (%s)" % " ".join(header.slice(0, 2)))
	ok(header[2] == text.substr(text.find("\n") + 1).md5_text(), "header carries the body checksum")
	var body: Variant = JSON.parse_string(text.substr(text.find("\n") + 1))
	ok(body is Dictionary and int(body["version"]) == GameData.SAVE_VERSION, "body records the save version")


func _round_trip() -> void:
	_fresh()
	GameData.complete_level(1, 3, 1234)
	GameData.complete_level(2, 2, 800)
	GameData.add_coins(77)
	GameData.add_booster("lightning", 3)
	GameData.set_setting("music", false)
	GameData.set_setting("sfx_vol", 0.35)
	GameData.set_setting("shake", false)
	GameData.claim_daily(1, "2026-03-10")
	GameData.add_stat("bubbles_popped", 600) # stats are batched: not saved yet
	GameData.flush()
	var coins := GameData.coins()
	GameData.data = {} # forget everything in memory
	GameData.load_game()
	ok(GameData.load_status == "ok", "reload reads the main file")
	ok(GameData.unlocked() == 3 and GameData.stars_for(1) == 3 and GameData.stars_for(2) == 2, "progress and stars survive a reload")
	ok(GameData.best(1) == 1234, "best scores survive a reload")
	ok(GameData.coins() == coins, "coins survive a reload")
	ok(GameData.booster_count("lightning") == 4 and GameData.booster_count("bomb") == 2, "boosters survive a reload")
	ok(not bool(GameData.setting("music")) and is_equal_approx(float(GameData.setting("sfx_vol")), 0.35)
			and not bool(GameData.setting("shake")), "settings survive a reload")
	ok(str(GameData.data["daily"]["last"]) == "2026-03-10" and int(GameData.data["daily"]["streak"]) == 1, "daily streak survives a reload")
	ok(GameData.ach_state(GameData.ACHIEVEMENTS[5]) == "ready", "unlocked achievements survive a reload")
	ok(GameData.stat("bubbles_popped") == 600, "batched stats are written by flush() and survive a reload")
	var before := GameData.saves_written
	GameData.flush()
	ok(GameData.saves_written == before, "flush() with nothing changed doesn't write")
	GameData.set_setting("music", true)
	GameData.set_setting("shake", true)


func _atomic_files() -> void:
	_fresh()
	GameData.save_game()
	GameData.save_game()
	ok(not FileAccess.file_exists(GameData.save_path + GameData.TMP_EXT), "no temp file is left after a save")
	ok(FileAccess.file_exists(GameData.save_path + GameData.BAK_EXT), "previous save is kept as a backup")
	var seq_main := int(GameData.read_save_file(GameData.save_path)["seq"])
	var seq_bak := int(GameData.read_save_file(GameData.save_path + GameData.BAK_EXT)["seq"])
	ok(seq_main == seq_bak + 1, "every save bumps the sequence number (%d after %d)" % [seq_main, seq_bak])


func _corruption() -> void:
	# garbage main file: restored from the backup
	_fresh()
	GameData.add_coins(100) # 400, saved; the backup holds 300
	GameData.add_coins(50) # 450 main, 400 backup
	_write(GameData.save_path, "\u0000\u0007 not a save at all")
	GameData.load_game()
	ok(GameData.load_status == "recovered" and GameData.coins() == 400, "garbage save: restored from the backup")
	ok(FileAccess.file_exists(GameData.save_path + GameData.CORRUPT_EXT), "the damaged file is kept as .corrupt")
	ok(GameData.read_save_file(GameData.save_path) != null, "a clean main file is rewritten after recovery")

	# truncated main file (power cut mid-write on a filesystem without atomic rename)
	_fresh()
	GameData.add_coins(10)
	GameData.add_coins(20)
	var text := FileAccess.get_file_as_string(GameData.save_path)
	_write(GameData.save_path, text.substr(0, text.length() / 2))
	ok(GameData.read_save_file(GameData.save_path) == null, "a truncated save fails verification")
	GameData.load_game()
	ok(GameData.load_status == "recovered" and GameData.coins() == 310, "truncated save: restored from the backup")

	# edited body with a stale checksum
	_fresh()
	GameData.add_coins(1)
	GameData.add_coins(1)
	text = FileAccess.get_file_as_string(GameData.save_path)
	_write(GameData.save_path, text.replace("\"coins\":302", "\"coins\":999999"))
	GameData.load_game()
	ok(GameData.coins() == 301, "a save edited without its checksum is rejected")

	# every copy damaged: fresh start, no crash, and saving works again
	_fresh()
	GameData.add_coins(5)
	GameData.add_coins(5)
	_write(GameData.save_path, "{\"coins\": 1")
	_write(GameData.save_path + GameData.BAK_EXT, "#BUBBLEPOP 2 0000\n{}")
	GameData.load_game()
	ok(GameData.load_status == "reset" and GameData.coins() == 300, "all copies damaged: starts fresh instead of crashing")
	GameData.add_coins(1)
	GameData.load_game()
	ok(GameData.load_status == "ok" and GameData.coins() == 301, "saving works again after a reset")

	# empty file
	_fresh()
	_write(GameData.save_path, "")
	GameData.load_game()
	ok(GameData.coins() == 300, "an empty save file is handled")


func _crash_mid_save() -> void:
	# crash after the new temp file was written, before it was renamed
	_fresh()
	GameData.add_coins(40) # main = 340
	var text := FileAccess.get_file_as_string(GameData.save_path)
	GameData.data["coins"] = 999
	GameData.save_game() # main = 999 (newer seq)
	var newer := FileAccess.get_file_as_string(GameData.save_path)
	_write(GameData.save_path, text) # roll main back to the older copy
	_write(GameData.save_path + GameData.TMP_EXT, newer) # the newer copy only exists as .tmp
	GameData.load_game()
	ok(GameData.coins() == 999, "crash before rename: the complete newer temp file wins")

	# crash between "main -> .bak" and ".tmp -> main": no main file at all
	_fresh()
	GameData.add_coins(60)
	var newest := FileAccess.get_file_as_string(GameData.save_path)
	DirAccess.rename_absolute(GameData.save_path, GameData.save_path + GameData.TMP_EXT)
	GameData.load_game()
	ok(GameData.coins() == 360, "crash between renames: progress recovered from the temp file")
	ok(FileAccess.get_file_as_string(GameData.save_path) != "" and newest != "", "main file restored after the crash")

	# a half-written temp file never beats a good main file
	_fresh()
	GameData.add_coins(15)
	_write(GameData.save_path + GameData.TMP_EXT, "#BUBBLEPOP 2 abc\n{\"coins\":")
	GameData.load_game()
	ok(GameData.coins() == 315, "a half-written temp file is ignored")


func _migration() -> void:
	_fresh()
	var stars := []
	stars.resize(301)
	stars.fill(0)
	stars[1] = 3
	stars[2] = 1
	var v1 := {
		"version": 1, "unlocked": 3, "stars": stars, "best": {"1": 900}, "coins": 1234,
		"boosters": {"bomb": 5, "rainbow": 0, "lightning": 2, "fire": 1}, "stats": {"levels_won": 2},
		"ach": {"first_win": "claimed"}, "daily": {"last": "2026-01-05", "streak": 3},
		"settings": {"music": false, "sfx": true, "music_vol": 0.4, "sfx_vol": 0.8,
				"vibration": false, "colorblind": true, "aim_guide": true},
	}
	_write(GameData.save_path, JSON.stringify(v1)) # v1: plain JSON, no header
	GameData.load_game()
	ok(GameData.load_status == "ok" and GameData.coins() == 1234 and GameData.unlocked() == 3, "v1 save loads: coins and progress kept")
	ok(GameData.stars_for(1) == 3 and GameData.best(1) == 900 and GameData.booster_count("bomb") == 5, "v1 save loads: stars, best, boosters kept")
	ok(not bool(GameData.setting("music")) and bool(GameData.setting("colorblind")), "v1 save loads: settings kept")
	ok(bool(GameData.setting("shake")), "v1 migration adds the new screen-shake setting (on)")
	ok(GameData.ach_state(GameData.ACHIEVEMENTS[0]) == "claimed" and int(GameData.data["daily"]["streak"]) == 3, "v1 save loads: achievements and daily streak kept")
	GameData.save_game()
	ok(FileAccess.get_file_as_string(GameData.save_path).begins_with("%s %d " % [GameData.HEADER_TAG, GameData.SAVE_VERSION]), "v1 save is rewritten in the current format")

	# a save from a future version still loads what it understands
	_fresh()
	GameData.add_coins(12)
	var d: Dictionary = GameData.data.duplicate(true)
	d["version"] = 99
	d["new_feature"] = {"x": 1}
	var body := JSON.stringify(d)
	_write(GameData.save_path, "%s 99 %s\n%s" % [GameData.HEADER_TAG, body.md5_text(), body])
	GameData.load_game()
	ok(GameData.coins() == 312, "a newer-version save loads without crashing")


func _sanitize() -> void:
	_fresh()
	var bad := {
		"version": 1, "unlocked": 9999, "coins": -50, "stars": [0, 7, "x", -2],
		"boosters": {"bomb": "lots", "rainbow": 1e12, "ufo": 4}, "best": {"1": -10, "2": "500"},
		"stats": {"levels_won": "many"}, "ach": {"first_win": "hacked", "win_10": "ready"},
		"daily": {"last": "yesterday", "streak": -4},
		"settings": {"music": "yes", "sfx": 0, "music_vol": 7.0, "sfx_vol": -1.0, "vibration": null},
	}
	_write(GameData.save_path, JSON.stringify(bad))
	GameData.load_game()
	ok(GameData.coins() == 0 and GameData.unlocked() == GameData.MAX_LEVEL, "out-of-range coins and level are clamped")
	ok(GameData.stars_for(1) == 3 and GameData.stars_for(2) == 0 and GameData.stars_for(3) == 0 and (GameData.data["stars"] as Array).size() == GameData.MAX_LEVEL + 1, "star ratings are clamped to 0-3 and padded to every level")
	ok(GameData.booster_count("bomb") == 0 and GameData.booster_count("rainbow") == GameData.MAX_BOOSTERS
			and not (GameData.data["boosters"] as Dictionary).has("ufo"), "booster counts are sanitised and unknown kinds dropped")
	ok(GameData.best(1) == 0 and GameData.best(2) == 500 and GameData.stat("levels_won") == 0, "scores and stats are coerced to integers")
	ok(not (GameData.data["ach"] as Dictionary).has("first_win") and GameData.ach_state(GameData.ACHIEVEMENTS[1]) != "claimed", "invalid achievement states are dropped")
	ok(str(GameData.data["daily"]["last"]) == "" and int(GameData.data["daily"]["streak"]) == 0, "an invalid daily date is reset")
	ok(bool(GameData.setting("music")) == true and bool(GameData.setting("sfx")) == false and float(GameData.setting("music_vol")) == 1.0
			and float(GameData.setting("sfx_vol")) == 0.0 and bool(GameData.setting("vibration")), "settings are type-checked and volumes clamped")
	# stars imply unlocks
	_fresh()
	var st := []
	st.resize(301)
	st.fill(0)
	st[10] = 2
	_write(GameData.save_path, JSON.stringify({"version": 1, "unlocked": 2, "stars": st}))
	GameData.load_game()
	ok(GameData.unlocked() == 11, "a level with stars unlocks the next one")


func _daily_offline() -> void:
	_fresh()
	ok(not GameData.claim_daily(1, "2026-05-10").is_empty(), "daily reward claims with no network")
	GameData.load_game()
	ok(not bool(GameData.daily_status("2026-05-10")["can_claim"]), "claimed daily stays claimed after a restart")
	ok(not bool(GameData.daily_status("2026-05-08")["can_claim"]), "clock set back: no extra daily reward")
	ok(GameData.claim_daily(1, "2026-05-08").is_empty(), "clock set back: claim is refused")
	var st := GameData.daily_status("2026-05-11")
	ok(bool(st["can_claim"]) and int(st["index"]) == 1, "next day continues the streak after a restart")


func _settings_persist() -> void:
	_fresh()
	var s: Node = await goto("settings")
	var toggles := s.find_children("*", "ToggleSwitch", true, false)
	var shake: ToggleSwitch = toggles[3]
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = true
	shake._gui_input(ev)
	ev.pressed = false
	shake._gui_input(ev)
	await frames(2)
	GameData.load_game()
	ok(not bool(GameData.setting("shake")), "settings screen toggle is saved to disk")
	GameData.set_setting("shake", true)
