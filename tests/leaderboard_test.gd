extends TestBase
## On-device leaderboards for pass-the-phone families: players (add, clean
## names, refuse duplicates, switch, remove), per-level best tables, weekly
## tables (sum of each player's best per level this week, new week fresh,
## old weeks pruned), saving and sanitising, the leaderboard screen and the
## rank line on the level-complete card. No server involved.
## Run:  godot --headless --path . res://tests/leaderboard_test.tscn


func _ready() -> void:
	await detach_from_scene()
	clear_test_save()
	GameData.load_game()
	_players()
	_level_tables()
	_weekly()
	_saving()
	await _screen()
	await _complete_card()
	clear_test_save()
	finish()


func _players() -> void:
	ok(GameData.lb_players() == ["Player 1"] and GameData.lb_current() == "Player 1", "a new phone starts with Player 1")
	ok(GameData.lb_add_player("  Amma  ") == "" and GameData.lb_current() == "Amma", "adding a player switches to them (names trimmed)")
	ok(GameData.lb_add_player("amma") != "", "names are unique (ignoring case)")
	ok(GameData.lb_add_player("   ") != "", "an empty name is refused")
	GameData.lb_add_player("Appa\n\"the great\" champion of pops")
	var long := str(GameData.lb_players().back())
	ok(long.length() <= GameData.MAX_NAME and not long.contains("\"") and not long.contains("\n"), "names are cleaned and capped (%s)" % long)
	ok(GameData.lb_remove_player(long) and not GameData.lb_players().has(long), "a player can be removed")
	for i in 10:
		GameData.lb_add_player("Kid %d" % i)
	ok(GameData.lb_players().size() == GameData.MAX_PLAYERS and GameData.lb_add_player("One more") != "", "up to %d players per phone" % GameData.MAX_PLAYERS)
	for p in GameData.lb_players():
		if str(p).begins_with("Kid"):
			GameData.lb_remove_player(str(p))
	ok(GameData.lb_players() == ["Player 1", "Amma"], "removing leaves the others")
	ok(GameData.lb_set_current("Player 1") and not GameData.lb_set_current("Nobody"), "switch to a known player only")


func _level_tables() -> void:
	var day := "2026-12-15"
	GameData.lb_record(5, 1200, day, "Player 1")
	GameData.lb_record(5, 1800, day, "Amma")
	GameData.lb_record(5, 900, day, "Player 1")
	var t := GameData.lb_level_table(5)
	ok(t.size() == 2 and t[0]["name"] == "Amma" and t[0]["score"] == 1800 and t[1]["score"] == 1200, "level table: best first, one best row per player")
	GameData.lb_record(5, 2500, day, "Player 1")
	t = GameData.lb_level_table(5)
	ok(t[0]["name"] == "Player 1" and t[0]["score"] == 2500 and GameData.lb_rank(5, "Player 1") == 1 and GameData.lb_rank(5, "Amma") == 2, "a new best moves a player up")
	ok(GameData.lb_level_table(6).is_empty() and GameData.lb_rank(6) == 0, "unplayed levels have empty tables")
	GameData.lb_set_current("Amma")
	GameData.complete_level(1, 3, 777)
	ok(GameData.lb_level_table(1)[0]["name"] == "Amma" and GameData.lb_level_table(1)[0]["score"] == 777, "winning a level records it for whoever is playing")


func _weekly() -> void:
	# week of Mon 14 Dec 2026 to Sun 20 Dec
	GameData.lb_record(7, 1000, "2026-12-14", "Player 1")
	GameData.lb_record(8, 500, "2026-12-20", "Player 1")
	GameData.lb_record(7, 400, "2026-12-16", "Player 1") # lower: ignored
	GameData.lb_record(7, 3000, "2026-12-17", "Amma")
	var w := GameData.lb_week_table("2026-12-18")
	var p1 := {}
	for r in w:
		if r["name"] == "Player 1":
			p1 = r
	ok(not p1.is_empty() and int(p1["points"]) == 1000 + 500 + 2500 and int(p1["levels"]) == 3, "weekly points: each player's best per level, summed (%s)" % str(p1))
	ok(w[0]["name"] == "Amma" or int(w[0]["points"]) >= int(w[1]["points"]), "weekly table sorted by points")
	ok(GameData.lb_week_table("2026-12-28").is_empty(), "a new week starts with an empty table")
	for i in 12:
		var d := Time.get_date_string_from_unix_time(Time.get_unix_time_from_datetime_string("2027-01-04T00:00:00") + i * 7 * 86400)
		GameData.lb_record(9, 100 + i, d, "Amma")
	ok((GameData.data["lb"]["weeks"] as Dictionary).size() == GameData.LB_WEEKS, "only the last %d weeks are kept" % GameData.LB_WEEKS)


func _saving() -> void:
	GameData.save_game()
	GameData.data = {}
	GameData.load_game()
	ok(GameData.lb_current() == "Amma" and GameData.lb_level_table(5).size() == 2 and (GameData.data["lb"]["weeks"] as Dictionary).size() == GameData.LB_WEEKS
			and GameData.lb_week_table("2027-03-22").size() == 1,
			"players, level tables and weekly tables survive a reload")
	GameData.data["lb"] = {"players": ["", 5, "Zed", "Zed"], "cur": "Ghost", "levels": {"5": [["Zed", "12", "bad"], "junk"], "99999": [["X", 1, ""]], "x": 3}, "weeks": {"abc": {}, "2950": {"Zed": {"5": 50}, "Bad": 7}}}
	GameData.save_game()
	GameData.load_game()
	var lb: Dictionary = GameData.data["lb"]
	ok(GameData.lb_players() == ["Zed"] and GameData.lb_current() == "Zed", "junk players are dropped and the current player is valid")
	ok(GameData.lb_level_table(5) == [{"name": "Zed", "score": 12, "date": ""}] and (lb["levels"] as Dictionary).size() == 1, "junk table rows are dropped")
	ok((lb["weeks"] as Dictionary).keys() == ["2950"] and (lb["weeks"]["2950"] as Dictionary).keys() == ["Zed"], "junk weeks are dropped")
	GameData.lb_record(3, 300, "", "Zed")
	GameData.reset_progress()
	ok(GameData.lb_players() == ["Zed"] and GameData.lb_level_table(3).is_empty(), "Reset Progress keeps the family's names but clears scores")


func _screen() -> void:
	clear_test_save()
	GameData.load_game()
	GameData.lb_add_player("Amma")
	var today := Time.get_date_string_from_system()
	GameData.lb_record(1, 2000, today, "Amma")
	GameData.lb_record(1, 1500, today, "Player 1")
	GameData.current_level = 1
	var s: Node = await goto("scores")
	ok(s != null and s.name == "Leaderboard", "leaderboard screen opens")
	var r: Array = s.rows()
	ok(s.mode == "week" and r.size() == 2 and r[0][1] == "Amma", "This Week tab ranks the family %s" % str(r))
	s.show_mode("level")
	r = s.rows()
	ok(r.size() == 2 and r[0][1] == "Amma" and r[0][2] == "2000" and s._title.text == "Level 1", "By Level tab shows level 1's best scores")
	var m: Modal = s.open_players()
	await frames(3)
	var edit: LineEdit = m.find_child("NameEdit", true, false)
	edit.text = "Thatha"
	(m.find_child("AddPlayer", true, false) as AnimButton).pressed.emit()
	await secs(0.4)
	ok(GameData.lb_current() == "Thatha" and s._who.text.contains("Thatha"), "a new player is added from the screen")
	m = s.open_players()
	await frames(3)
	edit = m.find_child("NameEdit", true, false)
	edit.text = "thatha"
	(m.find_child("AddPlayer", true, false) as AnimButton).pressed.emit()
	await frames(2)
	ok(GameData.lb_players().size() == 3 and Router.modal_stack.size() == 1, "a duplicate name is refused and the picker stays open")
	m.close()
	await secs(0.3)


func _complete_card() -> void:
	GameData.lb_set_current("Thatha")
	GameData.current_level = 1
	var g: Node = await goto("game")
	Router.handle_back()
	await secs(0.4)
	g.board.drop(g.board.grid.keys())
	g.score = 99999
	g.state = g.St.RESOLVE
	g._finish_turn()
	await secs(1.6)
	var found := false
	for lbl in Router.modal_stack.back().find_children("*", "Label", true, false):
		if (lbl as Label).text == "Thatha  ·  #1 on this level":
			found = true
	ok(found and GameData.lb_rank(1, "Thatha") == 1, "the level-complete card shows the player's place on the level")
