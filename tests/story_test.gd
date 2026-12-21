extends TestBase
## Story and rescue theme: chapters, friends and seasons; a caged friend on
## every chapter finale that wins the level when dropped; story cards that
## open each chapter and close it once (and survive a reload); the story book
## screen; friends drawn in code; and the v2 -> v3 save migration.
## Run:  godot --headless --path . res://tests/story_test.tscn


func _ready() -> void:
	await detach_from_scene()
	_content()
	_cages_in_levels()
	await _drawing()
	await _intro_card()
	await _rescue_and_outro()
	await _story_book()
	_migration()
	GameData.story_cards = false
	clear_test_save()
	finish()


func _content() -> void:
	var total := Story.chapters(GameData.MAX_LEVEL)
	ok(total == 70 and Story.LEVELS_PER_CHAPTER == 30, "70 chapters of 30 levels")
	var who := {}
	var seasons := {}
	var animals := {}
	for ch in total:
		who[Story.friend_label(ch)] = true
		seasons[Story.season_of(ch)["name"]] = true
		animals[Story.friend(ch)["kind"]] = true
	ok(who.size() == total, "every chapter rescues a different friend (%d)" % who.size())
	ok(seasons.size() == 6 and animals.size() == Story.ANIMALS.size(), "the six Tamil seasons and all %d animals appear" % Story.ANIMALS.size())
	ok(Story.chapter_of(1) == 0 and Story.chapter_of(30) == 0 and Story.chapter_of(31) == 1 and Story.finale_level(69) == 2100, "chapter maths")
	var text := Story.prologue()
	for ch in total:
		text += Story.chapter_intro(ch) + Story.chapter_outro(ch, total) + Story.chapter_title(ch)
	var original := true
	for word in ["witch", "stella", "wilbur", "panda", "candy crush", "king.com"]:
		if text.to_lower().contains(word):
			original = false
	ok(original and text.contains("Thenkoodu") and text.contains("Kayal"), "the story is original (no rival characters)")
	ok(Story.chapter_outro(total - 1, total).contains("Every friend is home"), "the last chapter ends the tale")


func _cages_in_levels() -> void:
	var ok_all := true
	for ch in Story.chapters(GameData.MAX_LEVEL):
		var def := LevelGen.generate(Story.finale_level(ch))
		var cages := 0
		for e in def["cells"]:
			if int(e[3]) == GC.Sp.CAGE:
				cages += 1
		var want := "friend" if LevelGen.is_generated(Story.finale_level(ch)) else "clear"
		if cages != 1 or str(def["objective"]["type"]) != want or str(def["friend"]["name"]) != str(Story.friend(ch)["name"]):
			ok_all = false
		if not LevelGen.objective_text(def).contains(str(Story.friend(ch)["name"])):
			ok_all = false
	ok(ok_all, "every chapter finale cages that chapter's friend and names it in the goal")


func _drawing() -> void:
	var holder := Control.new()
	holder.size = Vector2(800, 200)
	get_tree().root.add_child(holder)
	for i in Story.ANIMALS.size():
		var p := FriendPortrait.make(i, i % 2 == 0, 80.0)
		p.position = Vector2(i * 50, 0)
		holder.add_child(p)
	await frames(3)
	ok(holder.get_child_count() == Story.ANIMALS.size(), "all animal friends draw in code, caged and free")
	holder.queue_free()
	await frames(1)


func _intro_card() -> void:
	GameData.story_cards = true
	clear_test_save()
	GameData.load_game()
	ok(GameData.story_intro_due(0), "a new player hasn't seen chapter 1's card")
	GameData.current_level = 1
	var g: Node = await goto("game")
	await secs(0.3)
	var top: Variant = Router.modal_stack.back() if not Router.modal_stack.is_empty() else null
	var title := ""
	if top:
		title = (top as Modal).box.get_child(0).text
	ok(title == "Chapter 1", "level 1 opens with the chapter 1 story card (%s)" % title)
	ok(g.find_children("*", "FriendPortrait", true, false).size() == 1, "the card shows the trapped friend")
	(top as Modal).close()
	await secs(0.4)
	top = Router.modal_stack.back() if not Router.modal_stack.is_empty() else null
	ok(top != null and (top as Modal).box.get_child(0).text == "Level 1", "then the level intro follows")
	ok(not GameData.story_intro_due(0), "chapter 1's card is marked seen")
	GameData.data = {}
	GameData.load_game()
	ok(not GameData.story_intro_due(0) and GameData.story_intro_due(1), "seen cards survive a reload")
	g = await goto("game")
	await secs(0.3)
	ok(Router.modal_stack.size() == 1 and (Router.modal_stack.back() as Modal).box.get_child(0).text == "Level 1", "a seen card doesn't show again")
	GameData.current_level = 2
	g = await goto("game")
	await secs(0.3)
	ok((Router.modal_stack.back() as Modal).box.get_child(0).text == "Level 2", "mid-chapter levels have no story card")


func _rescue_and_outro() -> void:
	GameData.data["unlocked"] = 30
	GameData.data["story"]["intro"] = 0
	GameData.current_level = 30
	var g: Node = await goto("game")
	Router.handle_back()
	await secs(0.4)
	ok(g.board.count_cages() == 1 and g.hud.obj_lbl.text.contains(str(Story.friend(0)["name"])), "level 30 holds %s in a cage" % Story.friend_label(0))
	ok(not GameData.friend_freed(0) and GameData.friends_freed() == 0, "no friend freed yet")
	# clear the board: the cage falls with it, which frees the friend
	var all: Array = g.board.grid.keys()
	g.board.drop(all)
	g.state = g.St.RESOLVE
	g._finish_turn()
	await secs(1.8)
	ok(g.state == g.St.DONE and GameData.friend_freed(0) and GameData.friends_freed() == 1, "winning the finale frees the friend")
	var titles: Array = []
	for m in Router.modal_stack:
		titles.append((m as Modal).box.get_child(0).text)
	ok(titles.has("%s is free!" % Story.friend(0)["name"]) and titles.has("Level Complete!"), "the closing story card follows the win %s" % str(titles))
	ok(not GameData.story_outro_due(0), "the closing card shows once")
	# a generated finale: the "friend" goal is met by dropping just the cage
	GameData.data["unlocked"] = 330
	GameData.data["story"]["intro"] = 10
	GameData.current_level = 330
	g = await goto("game")
	Router.handle_back()
	await secs(0.4)
	ok(str(g.objective["type"]) == "friend", "generated finales have the 'free your friend' goal")
	for c in g.board.grid.keys():
		if (g.board.grid[c] as Bubble).sp == GC.Sp.CAGE:
			g.board.drop([c])
	g.state = g.St.RESOLVE
	g._finish_turn()
	await secs(1.8)
	ok(g.state == g.St.DONE and GameData.friend_freed(10), "dropping the cage frees %s and wins" % Story.friend_label(10))
	ok(g.board.count_colored() >= 0 and g.cages_left == 0, "the game tracked the cage falling")


func _story_book() -> void:
	var s: Node = await goto("story")
	ok(s != null and s.name == "StoryBook", "story book screen opens")
	var reached := Story.chapter_of(GameData.unlocked()) + 1
	ok(s.find_children("Read_*", "AnimButton", true, false).size() == reached, "one entry per chapter reached (%d)" % reached)
	var read: AnimButton = s.find_child("Read_0", true, false)
	read.pressed.emit()
	await secs(0.3)
	ok(Router.modal_stack.size() == 1 and (Router.modal_stack.back() as Modal).box.get_child(0).text == "Chapter 1", "Read replays the chapter's card")
	(Router.modal_stack.back() as Modal).close()
	await secs(0.4)
	ok(Router.modal_stack.size() == 1 and (Router.modal_stack.back() as Modal).box.get_child(0).text.ends_with("is free!"), "a freed friend's closing card follows")
	await goto("menu")


func _migration() -> void:
	var stars: Array = []
	stars.resize(301)
	stars.fill(0)
	for i in range(1, 75):
		stars[i] = 2
	var v2 := {"version": 2, "seq": 5, "unlocked": 75, "stars": stars, "coins": 999}
	var body := JSON.stringify(v2)
	var f := FileAccess.open(GameData.save_path, FileAccess.WRITE)
	f.store_string("%s 2 %s\n%s" % [GameData.HEADER_TAG, body.md5_text(), body])
	f.close()
	for ext in [GameData.BAK_EXT, GameData.TMP_EXT]:
		DirAccess.remove_absolute(GameData.save_path + ext)
	GameData.load_game()
	ok(GameData.unlocked() == 75 and GameData.coins() == 999 and (GameData.data["stars"] as Array).size() == GameData.MAX_LEVEL + 1, "a v1.2.0 (v2) save loads into 2,100 levels")
	ok(GameData.friends_freed() == 2 and not GameData.story_intro_due(2) and not GameData.story_outro_due(1), "an existing player's past story cards are marked seen")
	ok(GameData.story_intro_due(3) and GameData.home_steps_built() == 0 and GameData.lb_current() == "Player 1", "home and leaderboards start fresh after the upgrade")
