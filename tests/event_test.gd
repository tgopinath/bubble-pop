extends TestBase
## Weekly event: week numbers, the five levels, seasons, winning, the chest
## (once per week), a new week resetting, the save round trip and the screen.
## Run:  godot --headless --path . res://tests/event_test.tscn


func _ready() -> void:
	await detach_from_scene()
	clear_test_save()
	GameData.load_game()
	_dates()
	_levels()
	_win_and_claim()
	await _screen()
	clear_test_save()
	finish()


func _dates() -> void:
	ok(GameData.week_of("2026-12-14") == GameData.week_of("2026-12-20"), "Monday and Sunday share a week")
	ok(GameData.week_of("2026-12-21") == GameData.week_of("2026-12-20") + 1, "next Monday starts a new week")
	ok(GameData.event_days_left("2026-12-14") == 7 and GameData.event_days_left("2026-12-20") == 1, "days left counts today, 7 on Monday, 1 on Sunday")
	ok(GameData.season_of("2027-01-14") == "Pongal Harvest" and GameData.season_of("2026-10-20") == "Festival of Lights", "seasonal names by month")


func _levels() -> void:
	var a := GameData.event_levels_for(3000, 1)
	ok(a.size() == 5, "five event levels even for a new player")
	var ok_range := true
	for lv in a:
		ok_range = ok_range and int(lv) >= 1 and int(lv) <= 5
	ok(ok_range, "a new player's event uses levels 1-5")
	ok(GameData.event_levels_for(3000, 120) == GameData.event_levels_for(3000, 120), "same week gives the same levels")
	ok(GameData.event_levels_for(3000, 120) != GameData.event_levels_for(3001, 120), "a new week gives new levels")
	var b := GameData.event_levels_for(3000, 120)
	var uniq := {}
	for lv in b:
		uniq[lv] = true
	ok(uniq.size() == 5 and int(b.max()) <= 120, "levels are distinct and already opened")


func _win_and_claim() -> void:
	var day := "2026-12-15"
	var st := GameData.event_status(day)
	ok((st["done"] as Array).is_empty() and not st["complete"], "fresh event: nothing won")
	ok(GameData.claim_event(day).is_empty(), "chest stays shut until all five are won")
	for lv in st["levels"]:
		GameData.event_level_won(int(lv), day)
	st = GameData.event_status(day)
	ok(st["complete"], "winning all five completes the event")
	var coins := GameData.coins()
	var bombs := GameData.booster_count("bomb")
	ok(not GameData.claim_event(day).is_empty(), "the chest opens")
	ok(GameData.coins() == coins + 600 and GameData.booster_count("bomb") == bombs + 1, "the chest grants coins and power bubbles")
	ok(GameData.claim_event(day).is_empty(), "the chest opens only once a week")
	GameData.save_game()
	GameData.data = {}
	GameData.load_game()
	st = GameData.event_status(day)
	ok(st["complete"] and st["claimed"], "event progress survives a reload")
	st = GameData.event_status("2026-12-22")
	ok((st["done"] as Array).is_empty() and not st["claimed"], "a new week starts fresh")
	# a normal level win (today) counts toward this week's event
	var now := GameData.event_status()
	var first := int(now["levels"][0])
	GameData.data["event"]["done"] = []
	GameData.complete_level(first, 1, 100)
	ok((GameData.event_status()["done"] as Array).has(first), "winning an event level in the game counts")


func _screen() -> void:
	var s: Node = await goto("event")
	ok(s != null and s.name == "WeeklyEvent", "event screen opens")
	var m: Node = await goto("menu")
	ok(m != null, "back to the menu")
