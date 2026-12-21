extends TestBase
## Visual check helper: seeds some progress, then visits every screen
## (2 s each) so a movie capture shows them all. Also: village, story, scores,
## and storycard (chapter 2's opening card).
## Extra args: scroll=1 scrolls the screen to the bottom; buy=<product> makes a
## test-store purchase on the shop (shows the thank-you dialog).

func _ready() -> void:
	await detach_from_scene()
	var stars: Array = GameData.data["stars"]
	for i in range(1, 37):
		stars[i] = [3, 2, 3, 1][i % 4]
	GameData.data["unlocked"] = 37
	GameData.data["stats"] = {"levels_won": 36, "bubbles_popped": 1830, "max_combo": 4, "bubbles_dropped": 410}
	GameData._check_achievements()
	GameData.data["daily"] = {"last": Time.get_date_string_from_system(), "streak": 3}
	GameData.add_coins(950)
	for id in ["house", "house", "house", "yard", "yard", "garden", "well"]:
		GameData.home_build(id)
	GameData.lb_add_player("Amma")
	GameData.lb_add_player("Thatha")
	var today := Time.get_date_string_from_system()
	for i in range(1, 12):
		GameData.lb_record(i, 1500 + i * 37, today, "Amma")
		GameData.lb_record(i, 1200 + i * 61, today, "Thatha")
		GameData.lb_record(i, 1400 + i * 45, today, "Player 1")
	GameData.lb_set_current("Player 1")
	var keys := ["menu", "levels", "shop", "daily", "achievements", "settings"]
	for a in OS.get_cmdline_user_args():
		if a.begins_with("screen="):
			keys = [a.substr(7)]
	for key in keys:
		if key == "preview":
			var lv: Node = await goto("levels")
			lv._choose(36)
		elif key == "storycard":
			var sb: Node = await goto("story")
			StoryCard.intro(sb, 1)
		else:
			await goto(key)
		for a in OS.get_cmdline_user_args():
			if a == "scroll=1":
				for sc in get_tree().current_scene.find_children("*", "ScrollContainer", true, false):
					(sc as ScrollContainer).scroll_vertical = 100000
			elif a.begins_with("buy="):
				await secs(0.6)
				Billing.buy(a.substr(4))
		await secs(1.5)
	finish()
