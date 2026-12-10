extends TestBase
## Visual check helper: seeds some progress, then visits every screen
## (2 s each) so a movie capture shows them all.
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
	var keys := ["menu", "levels", "shop", "daily", "achievements", "settings"]
	for a in OS.get_cmdline_user_args():
		if a.begins_with("screen="):
			keys = [a.substr(7)]
	for key in keys:
		if key == "preview":
			var lv: Node = await goto("levels")
			lv._choose(36)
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
