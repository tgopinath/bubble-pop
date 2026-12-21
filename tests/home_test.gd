extends TestBase
## Home rebuilding: 25 build steps over five areas paid for with stars from
## levels, built in order, saved offline (and sanitised on load), reset with
## progress; the Home screen builds a step and the menu badge shows when a
## step is affordable.
## Run:  godot --headless --path . res://tests/home_test.tscn


func _ready() -> void:
	await detach_from_scene()
	_definitions()
	_building()
	_saving()
	await _screen()
	clear_test_save()
	finish()


func _give_stars(n: int) -> void:
	var s: Array = GameData.data["stars"]
	s.fill(0)
	var lv := 1
	while n > 0:
		s[lv] = mini(3, n)
		n -= mini(3, n)
		lv += 1


func _definitions() -> void:
	ok(Home.step_count() >= 20 and Home.AREAS.size() >= 4, "%d build steps across %d areas" % [Home.step_count(), Home.AREAS.size()])
	var rising := true
	for a in Home.AREAS:
		var prev := 0
		for st in a["steps"]:
			if int(st[1]) <= prev or str(st[0]) == "":
				rising = false
			prev = int(st[1])
	ok(rising, "every step has a name and costs rise within an area")
	ok(Home.total_cost() > 300 and Home.total_cost() < GameData.MAX_LEVEL * 3, "the whole home costs %d stars: a long goal, but reachable" % Home.total_cost())


func _building() -> void:
	clear_test_save()
	GameData.load_game()
	ok(GameData.home_stars() == 0 and not GameData.home_can_build_any() and not GameData.home_build("house"), "a new player has no stars to build with")
	_give_stars(10)
	ok(GameData.home_stars() == 10 and GameData.home_can_build_any(), "stars from levels can be spent")
	ok(GameData.home_build("house") and GameData.home_built("house") == 1 and GameData.home_stars() == 4, "building a step spends its stars (6)")
	ok(not GameData.home_build("house"), "the next step waits until there are enough stars")
	ok(not GameData.home_build("nowhere"), "unknown areas are refused")
	_give_stars(2000)
	var n := 0
	while GameData.home_can_build_any() and n < 100:
		for a in Home.AREAS:
			GameData.home_build(str(a["id"]))
		n += 1
	ok(GameData.home_steps_built() == Home.step_count() and GameData.home_stars() == 2000 - Home.total_cost(), "all %d steps can be built, in order" % Home.step_count())
	ok(GameData.home_next("shed").is_empty() and not GameData.home_build("shed"), "a finished area can't be built further")
	ok(GameData.stat("home_steps") == Home.step_count(), "build steps are counted in the stats")


func _saving() -> void:
	clear_test_save()
	GameData.load_game()
	_give_stars(60)
	GameData.home_build("house")
	GameData.home_build("yard")
	GameData.home_build("house")
	GameData.data = {}
	GameData.load_game()
	ok(GameData.home_built("house") == 2 and GameData.home_built("yard") == 1 and GameData.home_stars() == 60 - 16 - 8, "the home is saved on the device and reloads")
	GameData.data["home"] = {"house": 99, "yard": -4, "bogus": 3, "well": "2"}
	GameData.save_game()
	GameData.load_game()
	ok(GameData.home_built("house") == 5 and GameData.home_built("yard") == 0 and GameData.home_built("well") == 2 and not (GameData.data["home"] as Dictionary).has("bogus"), "hand-edited home data is cleaned on load")
	GameData.reset_progress()
	ok(GameData.home_steps_built() == 0, "Reset Progress resets the home too")


func _screen() -> void:
	clear_test_save()
	GameData.load_game()
	_give_stars(30)
	var m: Node = await goto("menu")
	await secs(0.9)
	for md in Router.modal_stack.duplicate():
		md.close()
	ok(m._home_dot.count == 1, "the menu's Home button shows a dot when a step is affordable")
	var s: Node = await goto("village")
	ok(s != null and s.name == "Village", "home screen opens")
	var b: AnimButton = s.find_child("Build_house", true, false)
	ok(b != null and b.text == "6", "the next house step shows its price")
	b.pressed.emit()
	await frames(3)
	ok(GameData.home_built("house") == 1 and int(s._view.built["house"]) == 1, "pressing Build rebuilds the step and redraws the home")
	ok(s._stars.text.begins_with("24"), "remaining stars update (%s)" % s._stars.text)
	await frames(2)
	await goto("menu")
