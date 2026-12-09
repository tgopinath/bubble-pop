extends TestBase
## Visual check helper: opens a level, aims, loads a bomb and fires it.
## Run with movie capture:  godot --path . res://tests/visual_tour.tscn --write-movie out.png -- level=136

func _ready() -> void:
	await detach_from_scene()
	var level := 136
	for a in OS.get_cmdline_user_args():
		if a.begins_with("level="):
			level = int(a.substr(6))
	GameData.current_level = level
	var g: Node = await goto("game")
	await secs(1.0)
	Router.handle_back()
	await secs(0.5)
	g.set_aim_angle(deg_to_rad(-60.0))
	await secs(1.2)
	g.use_booster("bomb")
	g.set_aim_angle(deg_to_rad(-100.0))
	await secs(1.0)
	g._fire()
	await secs(2.0)
	finish()
