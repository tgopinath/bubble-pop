extends TestBase
## Phase 4: every screen, navigation, level map, settings, shop, daily
## rewards (date logic), achievements, results and pause extras.
## Run:  godot --path . res://tests/phase4_test.tscn


func _ready() -> void:
	await detach_from_scene()
	ok(UI.font() is FontVariation, "bundled Fredoka font is in use")
	await _navigation()
	await _level_map()
	await _settings()
	await _shop()
	_daily_logic()
	await _daily_screen()
	await _achievements()
	await _results_and_pause()
	finish()


func _find_button(root: Node, prefix: String) -> AnimButton:
	for n in root.find_children("*", "AnimButton", true, false):
		if (n as AnimButton).text.begins_with(prefix):
			return n
	return null


func _press(node: Control, at: Vector2 = Vector2(10, 10), move_to: Vector2 = Vector2.INF) -> void:
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.pressed = true
	down.global_position = node.global_position + at
	node._gui_input(down)
	var end := at if move_to == Vector2.INF else move_to
	if move_to != Vector2.INF:
		var mv := InputEventMouseMotion.new()
		mv.global_position = node.global_position + move_to
		node._gui_input(mv)
	var up := InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_LEFT
	up.pressed = false
	up.global_position = node.global_position + end
	node._gui_input(up)


func _navigation() -> void:
	var menu: Node = await goto("menu")
	ok(menu != null and menu.name == "MainMenu" and menu.find_children("*", "BadgeDot", true, false).size() == 8, "main menu builds with its eight hub buttons")
	await secs(0.9) # the daily prompt may open
	for m in Router.modal_stack.duplicate():
		m.close()
	await secs(0.3)
	var expect := {"event": "WeeklyEvent", "daily": "DailyRewards", "shop": "Shop", "achievements": "Achievements", "settings": "Settings", "levels": "LevelSelect",
			"village": "Village", "story": "StoryBook", "scores": "Leaderboard"}
	for key in expect.keys():
		var s: Node = await goto(key)
		ok(s.name == expect[key], "%s screen opens" % key)
		Router.handle_back()
		await secs(0.1)
		while Router.is_busy():
			await frames(1)
		await frames(3)
		ok(get_tree().current_scene.name == "MainMenu", "back from %s returns to the menu" % key)
	# secondary screens return to the hub that opened them
	await goto("levels")
	await goto("shop")
	Router.back_from_secondary()
	await secs(0.1)
	while Router.is_busy():
		await frames(1)
	ok(get_tree().current_scene.name == "LevelSelect", "shop opened from the map returns to the map")


func _level_map() -> void:
	GameData.data["unlocked"] = 12
	var s: Node = await goto("levels")
	var nodes := s.find_children("*", "LevelNode", true, false)
	ok(nodes.size() == 300, "map shows all 300 levels (%d)" % nodes.size())
	var locked := 0
	for n in nodes:
		if (n as LevelNode).locked:
			locked += 1
	ok(locked == 288, "levels after the unlocked one are locked (%d)" % locked)
	ok(s._current != null and s._current.level == 12, "map highlights the current level")
	ok(s._scroll.scroll_vertical > 0 or s._current.global_position.y < 1280, "map scrolls the current level into view")
	var picks := []
	var l13: LevelNode = nodes[12]
	l13.chosen.connect(func(n: int) -> void: picks.append(n))
	_press(l13, Vector2(60, 56))
	ok(picks.is_empty(), "tapping a locked level does nothing")
	var l5: LevelNode = nodes[4]
	l5.chosen.connect(func(n: int) -> void: picks.append(n))
	_press(l5, Vector2(60, 56), Vector2(60, 140))
	ok(picks.is_empty(), "dragging across a level scrolls instead of opening it")
	_press(l5, Vector2(60, 56))
	ok(picks == [5], "tapping an unlocked level opens it")
	await secs(0.4)
	ok(Router.modal_stack.size() == 1, "level preview card shown")
	var play := _find_button(Router.modal_stack.back(), "Play")
	play.pressed.emit()
	await secs(0.1)
	while Router.is_busy():
		await frames(1)
	ok(get_tree().current_scene.name == "Game" and GameData.current_level == 5, "Play starts the chosen level")


func _settings() -> void:
	var s: Node = await goto("settings")
	var toggles := s.find_children("*", "ToggleSwitch", true, false)
	ok(toggles.size() == 6, "six settings toggles (%d)" % toggles.size())
	var music: ToggleSwitch = toggles[0]
	var was := bool(GameData.setting("music"))
	_press(music)
	ok(bool(GameData.setting("music")) == not was, "music toggle changes the setting")
	ok(AudioServer.is_bus_mute(AudioServer.get_bus_index("Music")) == was, "music toggle mutes/unmutes the Music bus")
	_press(music)
	var sliders := s.find_children("*", "HSlider", true, false)
	(sliders[1] as HSlider).value = 0.25
	ok(is_equal_approx(float(GameData.setting("sfx_vol")), 0.25), "sound volume slider updates the setting")
	(sliders[1] as HSlider).value = 0.9
	# reset progress keeps settings
	GameData.add_coins(500)
	GameData.set_setting("colorblind", true)
	GameData.reset_progress()
	ok(GameData.coins() == 300 and GameData.unlocked() == 1, "reset progress clears coins and levels")
	ok(bool(GameData.setting("colorblind")), "reset progress keeps settings")
	GameData.set_setting("colorblind", false)


func _shop() -> void:
	var s: Node = await goto("shop")
	GameData.add_coins(1000)
	var coins := GameData.coins()
	var bombs := GameData.booster_count("bomb")
	_find_button(s, "120").pressed.emit()
	ok(GameData.booster_count("bomb") == bombs + 1 and GameData.coins() == coins - 120, "buying a bomb spends 120 coins")
	var before := {}
	for k in ["bomb", "rainbow", "lightning", "fire"]:
		before[k] = GameData.booster_count(k)
	_find_button(s, "520").pressed.emit()
	var all_up := true
	for k in before.keys():
		if GameData.booster_count(k) != int(before[k]) + 1:
			all_up = false
	ok(all_up, "power pack adds one of each")
	ok((s._owned["bomb"] as Label).text == "You have %d" % GameData.booster_count("bomb"), "owned counts refresh live")
	GameData.add_coins(-GameData.coins())
	_find_button(s, "180").pressed.emit()
	await secs(0.4)
	ok(Router.modal_stack.size() == 1, "can't-afford dialog shown when coins run out")
	for m in Router.modal_stack.duplicate():
		m.close()


func _daily_logic() -> void:
	GameData.data["daily"] = {"last": "", "streak": 0}
	var st := GameData.daily_status("2026-03-01")
	ok(st["can_claim"] and int(st["index"]) == 0, "first ever visit offers day 1")
	var coins := GameData.coins()
	GameData.claim_daily(1, "2026-03-01")
	ok(GameData.coins() == coins + 100, "day 1 grants 100 coins")
	ok(not GameData.daily_status("2026-03-01")["can_claim"], "can't claim twice in one day")
	ok(GameData.claim_daily(1, "2026-03-01").is_empty(), "second claim the same day is refused")
	ok(int(GameData.daily_status("2026-03-02")["index"]) == 1, "next day continues the streak (day 2)")
	var bombs := GameData.booster_count("bomb")
	GameData.claim_daily(1, "2026-03-02")
	ok(GameData.booster_count("bomb") == bombs + 1, "day 2 grants a bomb")
	var st4 := GameData.daily_status("2026-03-04")
	ok(int(st4["index"]) == 0 and st4["reset"], "missing a day restarts the streak")
	GameData.data["daily"] = {"last": "", "streak": 0}
	var days := ["2026-02-26", "2026-02-27", "2026-02-28", "2026-03-01", "2026-03-02", "2026-03-03", "2026-03-04"]
	for d in days:
		GameData.claim_daily(1, d)
	ok(int(GameData.daily_status("2026-03-05")["index"]) == 0 and int(GameData.data["daily"]["streak"]) == 7,
			"after day 7 the calendar loops (month boundary handled)")
	GameData.data["daily"] = {"last": "", "streak": 0}


func _daily_screen() -> void:
	var s: Node = await goto("daily")
	var cards: int = s._grid.get_child_count()
	ok(cards == 7, "seven day cards")
	var coins := GameData.coins()
	s._claim.pressed.emit()
	await frames(2)
	ok(GameData.coins() > coins and s._claim.disabled, "claiming on the screen grants and locks the button")
	ok(s._info.text.begins_with("Next reward in"), "countdown to tomorrow shown (%s)" % s._info.text)


func _achievements() -> void:
	GameData.data["ach"] = {}
	GameData.data["stats"] = {}
	var got := []
	GameData.achievement_unlocked.connect(func(t: String) -> void: got.append(t))
	GameData.add_stat("levels_won", 1)
	ok(got.has("First Victory"), "completing a goal fires an unlock notification")
	var s: Node = await goto("achievements")
	var claim := _find_button(s, "  +50")
	ok(claim != null, "ready achievement shows its claim button")
	var coins := GameData.coins()
	claim.pressed.emit()
	await frames(3)
	ok(GameData.coins() == coins + 50, "claiming pays the reward")
	ok(GameData.claim_achievement("first_win") == 0, "a reward can only be claimed once")
	var stars: Array = GameData.data["stars"]
	stars[1] = 3
	stars[2] = 3
	ok(GameData.stat("three_stars") == 2, "3-star count is derived from saved stars")


func _results_and_pause() -> void:
	GameData.current_level = 1
	var g: Node = await goto("game")
	Router.handle_back()
	await secs(0.4)
	var won := GameData.stat("levels_won")
	g.board.clear_all()
	g.board.add_bubble(Vector2i(4, 0), 0)
	g.board.add_bubble(Vector2i(5, 0), 0)
	g.queue[0] = {"c": 0, "sp": GC.Sp.NONE}
	g.fire_at_angle((g.board.cell_pos(Vector2i(4, 1)) - g.launcher).angle())
	await secs(2.0)
	ok(GameData.stat("levels_won") == won + 1, "wins are counted for achievements")
	var m: Modal = Router.modal_stack.back() if not Router.modal_stack.is_empty() else null
	ok(m != null and m.find_children("*", "StarRow", true, false).size() == 1, "results show the animated star row")
	ok(m != null and _find_button(m, "Next") != null, "results offer the next level")
	GameData.current_level = 2
	g = await goto("game")
	Router.handle_back()
	await secs(0.4)
	Router.handle_back()
	await secs(0.4)
	var pm: Modal = Router.modal_stack.back()
	var icons := pm.find_children("*", "AnimButton", true, false).filter(func(b): return (b as AnimButton).text == "")
	var was := bool(GameData.setting("sfx"))
	(icons[1] as AnimButton).pressed.emit()
	ok(bool(GameData.setting("sfx")) == not was, "pause menu sound toggle works")
	(icons[1] as AnimButton).pressed.emit()
	Router.handle_back()
	await secs(0.4)
