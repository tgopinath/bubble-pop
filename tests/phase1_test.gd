extends TestBase
## Phase 1: navigation, pause, back-button routing, modals, save round-trip.
## Run:  godot --path . res://tests/phase1_test.tscn


func _ready() -> void:
	await detach_from_scene()
	var before := GameData.coins()
	GameData.add_coins(7)
	GameData.load_game()
	ok(GameData.coins() == before + 7, "save/load round-trip keeps coins")
	GameData.add_coins(-7)

	var game: Node = await goto("game")
	ok(game != null and game.name == "Game", "Router.go('game') loads gameplay scene")
	Router.handle_back() # close the level intro card
	await secs(0.4)
	ok(Router.modal_stack.is_empty(), "back closes the level intro")
	Router.handle_back()
	await secs(0.4)
	ok(get_tree().paused, "back button pauses gameplay")
	ok(Router.modal_stack.size() == 1, "pause modal registered on modal stack")
	Router.handle_back()
	await secs(0.4)
	ok(not get_tree().paused, "back on pause modal resumes")
	ok(Router.modal_stack.is_empty(), "modal stack cleared after resume")

	var menu: Node = await goto("menu")
	ok(menu.name == "MainMenu", "navigate to main menu")
	Router.handle_back()
	await secs(0.4)
	ok(Router.modal_stack.size() == 1, "back on menu opens quit confirmation")
	Router.handle_back()
	await secs(0.4)
	await secs(0.6) # past the daily-prompt delay: it must not pop up after Back
	ok(Router.modal_stack.is_empty(), "back closes quit confirmation")
	finish()
