extends TestBase
## Visual check for Phase 7: the "Unfinished Level" prompt on the main menu
## and the "Welcome Back" card when the level reopens.
## Run:  godot --path . res://tests/resume_tour.tscn --always-on-top --write-movie /tmp/resume.png --fixed-fps 30

func _ready() -> void:
	await detach_from_scene()
	GameData.data["unlocked"] = 10
	GameData.current_level = 7
	var g: Node = await goto("game")
	Router.handle_back()
	await secs(0.4)
	g.fire_at_angle(deg_to_rad(-75.0))
	await secs(1.2)
	g.on_app_paused()
	await goto("menu")
	await secs(1.6)
	for b in Router.modal_stack.back().find_children("*", "Button", true, false):
		if (b as Button).text.begins_with("Continue"):
			(b as Button).pressed.emit()
	await frames(3)
	while Router.is_busy():
		await frames(1)
	await secs(1.2)
	GameData.clear_resume()
	finish()
