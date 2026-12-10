extends TestBase
## Phase 6: sound set, procedural music (render, cache, looping, crossfade),
## the pooled effects layer, and effects firing from real gameplay events.
## Run:  godot --path . res://tests/phase6_test.tscn

var g: Node


func _ready() -> void:
	await detach_from_scene()
	_sound_set()
	await _music()
	await _fx_pool()
	await _open_game()
	await _pop_effects()
	await _special_effects()
	await _combo_banner()
	await _win_effects()
	finish()


func _sound_set() -> void:
	var missing: Array = []
	for k in ["click", "shoot", "hit", "pop", "bump", "bomb", "zap", "fire", "coin", "star",
			"combo", "drop", "swap", "power", "ceiling", "win", "lose"]:
		var st: AudioStreamWAV = Audio.sfx.get(k)
		if st == null or st.data.size() < 400:
			missing.append(k)
	ok(missing.is_empty(), "all 17 sound effects are synthesised %s" % ("" if missing.is_empty() else str(missing)))
	var code := FileAccess.get_file_as_string("res://scripts/game/game.gd") \
			+ FileAccess.get_file_as_string("res://scripts/ui/star_row.gd")
	var unused: Array = []
	for k in Audio.sfx.keys():
		if code.find('"%s"' % k) == -1 and not ["click", "coin"].has(k):
			unused.append(k)
	ok(unused.is_empty(), "every gameplay sound is used by the game %s" % ("" if unused.is_empty() else str(unused)))


func _music() -> void:
	var t0 := Time.get_ticks_msec()
	while not (Audio.music_ready("menu") and Audio.music_ready("game")) and Time.get_ticks_msec() - t0 < 90000:
		await frames(5)
	print("      music ready after %.1f s (rendered on a worker thread)" % ((Time.get_ticks_msec() - t0) / 1000.0))
	ok(Audio.music_ready("menu") and Audio.music_ready("game"), "both music tracks render")
	var ok_loop := true
	for tr in ["menu", "game"]:
		var w: AudioStreamWAV = Audio.music[tr]
		var secs_len := w.data.size() / 2.0 / Audio.SR
		ok_loop = ok_loop and w.loop_mode == AudioStreamWAV.LOOP_FORWARD and secs_len > 12.0 and secs_len < 40.0
		ok(FileAccess.file_exists(Audio._cache_path(tr)), "%s track cached to user:// for fast later launches" % tr)
	ok(ok_loop, "tracks loop seamlessly and are 12–40 s long")
	var w2: AudioStreamWAV = Audio.music["game"]
	var peak := 0
	for i in range(0, w2.data.size() - 1, 202):
		peak = maxi(peak, absi(w2.data.decode_s16(i)))
	ok(peak > 6000 and peak < 32760, "game track level is healthy (peak %d)" % peak)
	Audio.play_music("menu")
	ok(Audio.current_track == "menu", "menu music plays")
	Audio.play_music("game")
	await secs(1.0)
	ok(Audio.current_track == "game" and (Audio._music_a.playing != Audio._music_b.playing), "crossfade leaves exactly one track playing")


func _fx_pool() -> void:
	var fx := Fx.new()
	add_child(fx)
	await frames(1)
	for i in 400:
		fx.burst(Vector2(300, 300), Color.RED, 1.0)
	fx.explosion(Vector2(300, 300), 120.0)
	fx.beam(Vector2(0, 400), Vector2(700, 400))
	fx.confetti(200)
	for i in 40:
		fx.float_text(Vector2(100, 100), "+10")
	await frames(2)
	var cap := Fx.MAX_PARTS + Fx.MAX_RINGS + Fx.MAX_BEAMS + Fx.MAX_TEXTS + 1
	ok(fx.active_count() > 0 and fx.active_count() <= cap, "effects stay within the fixed pool (%d live, cap %d)" % [fx.active_count(), cap])
	await secs(4.2)
	ok(fx.active_count() == 0 and not fx.is_processing(), "pool drains and the layer stops processing when idle")
	fx.queue_free()


func _open_game() -> void:
	GameData.current_level = 2
	g = await goto("game")
	Router.handle_back()
	await secs(0.4)
	ok(Audio.current_track == "game", "gameplay switches to the game track")


func _fill(rows: int) -> void:
	g.board.clear_all()
	for r in rows:
		for c in GC.row_cols(r):
			g.board.add_bubble(Vector2i(c, r), (c + 2 * r) % 3)


func _reset() -> void:
	g.state = g.St.AIM
	g.moves = 30
	g.drop_every = 0
	g.combo = 0
	g.fx.stats.clear()
	g.top_fx.stats.clear()


func _shoot(cell: Vector2i, shot: Dictionary) -> void:
	g.queue[0] = shot
	g._sync_shooter()
	var target: Vector2 = g.board.cell_pos(cell)
	g.fire_at_angle((target - g.launcher).angle())
	var t0 := Time.get_ticks_msec()
	while g.state != g.St.AIM and g.state != g.St.DONE and Time.get_ticks_msec() - t0 < 6000:
		await frames(1)
	await secs(0.2)


func _st(layer: Fx, k: String) -> int:
	return int(layer.stats.get(k, 0))


## A 3-match: trail while flying, landing ring, one burst per popped bubble,
## a floating score.
func _pop_effects() -> void:
	_reset()
	_fill(3)
	var k := 0
	g.board.add_bubble(Vector2i(4, 3), k)
	g.board.add_bubble(Vector2i(5, 3), k)
	await frames(2)
	await _shoot(Vector2i(4, 4), {"c": k, "sp": GC.Sp.NONE})
	ok(_st(g.fx, "trail") > 3, "flying shot leaves a trail")
	ok(_st(g.fx, "ring") >= 1, "landing makes an impact ring")
	ok(_st(g.fx, "burst") >= 3, "each popped bubble bursts into particles (%d)" % _st(g.fx, "burst"))
	ok(_st(g.fx, "float_text") >= 1, "a floating score appears")


func _special_effects() -> void:
	_reset()
	_fill(5)
	await frames(2)
	await _shoot(Vector2i(5, 5), {"c": -1, "sp": GC.Sp.BOMB})
	ok(_st(g.fx, "explosion") >= 1, "bomb makes an explosion with shock rings")
	_reset()
	_fill(5)
	await frames(2)
	await _shoot(Vector2i(5, 5), {"c": -1, "sp": GC.Sp.LIGHTNING})
	ok(_st(g.fx, "beam") >= 1, "lightning draws an electric beam across the row")
	_reset()
	_fill(5)
	await frames(2)
	await _shoot(Vector2i(5, 4), {"c": -1, "sp": GC.Sp.FIRE})
	ok(_st(g.fx, "fire_burst") >= 1, "fireball impact throws embers")
	_reset()
	_fill(3)
	g.use_booster("bomb")
	ok(_st(g.fx, "ring") >= 1 and _st(g.fx, "burst") >= 1, "loading a booster flashes the launcher")


func _combo_banner() -> void:
	_reset()
	_fill(3)
	g.combo = 2
	g.board.add_bubble(Vector2i(4, 3), 0)
	g.board.add_bubble(Vector2i(5, 3), 0)
	await frames(2)
	await _shoot(Vector2i(4, 4), {"c": 0, "sp": GC.Sp.NONE})
	ok(_st(g.top_fx, "banner") >= 1, "a scoring streak shows a COMBO banner")


func _win_effects() -> void:
	_reset()
	g.board.clear_all()
	g.board.add_bubble(Vector2i(4, 0), 1)
	g.board.add_bubble(Vector2i(5, 0), 1)
	g.objective = {"type": "clear"}
	await frames(2)
	await _shoot(Vector2i(6, 0), {"c": 1, "sp": GC.Sp.NONE})
	ok(g.state == g.St.DONE, "clearing the board wins the level")
	ok(_st(g.top_fx, "confetti") == 1 and _st(g.top_fx, "banner") >= 1, "win shows confetti and a LEVEL CLEAR banner")
	await secs(1.4)
	ok(g.top_fx.active_count() > 0, "confetti is still falling over the results dialog")
