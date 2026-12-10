extends TestBase
## Visual check for Phase 6 effects: a match with a big drop, a lightning
## shot, a bomb, and the win celebration.
## Run:  godot --path . res://tests/fx_tour.tscn --always-on-top --write-movie /tmp/fx.png --fixed-fps 30

var g: Node


func _ready() -> void:
	await detach_from_scene()
	GameData.current_level = 2
	g = await goto("game")
	Router.handle_back()
	await secs(0.4)
	g.drop_every = 0
	g.moves = 30
	g.board.clear_all()
	for r in 4:
		for c in GC.row_cols(r):
			g.board.add_bubble(Vector2i(c, r), (c + 2 * r) % 3)
	for r in range(4, 7):
		for c in range(2, 8):
			if c < GC.row_cols(r):
				g.board.add_bubble(Vector2i(c, r), 3 + (c + r) % 3)
	await secs(0.5)
	g.combo = 2
	await _shoot(Vector2i(2, 7), {"c": 3 + (2 + 6) % 3, "sp": GC.Sp.NONE})
	await secs(0.6)
	await _shoot(Vector2i(5, 3), {"c": -1, "sp": GC.Sp.LIGHTNING})
	await secs(0.6)
	await _shoot(Vector2i(6, 2), {"c": -1, "sp": GC.Sp.BOMB})
	await secs(0.6)
	g.board.clear_all()
	g.board.add_bubble(Vector2i(4, 0), 1)
	g.board.add_bubble(Vector2i(5, 0), 1)
	g.objective = {"type": "clear"}
	await _shoot(Vector2i(6, 0), {"c": 1, "sp": GC.Sp.NONE})
	await secs(2.2)
	finish()


func _shoot(cell: Vector2i, shot: Dictionary) -> void:
	g.state = g.St.AIM
	g.queue[0] = shot
	g._sync_shooter()
	var a: float = (g.board.cell_pos(cell) - g.launcher).angle()
	g.set_aim_angle(a)
	await secs(0.5)
	g.fire_at_angle(a)
	var t0 := Time.get_ticks_msec()
	while g.state != g.St.AIM and g.state != g.St.DONE and Time.get_ticks_msec() - t0 < 6000:
		await frames(1)
