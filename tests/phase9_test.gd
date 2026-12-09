extends TestBase
## Phase 9: performance on budget devices. Bubbles and effects are pooled,
## nothing leaks across levels, idle nodes stop processing, per-frame code
## creates no objects, effects scale down on slow devices.
## Run:  godot --headless --path . res://tests/phase9_test.tscn

var g: Node


func _ready() -> void:
	await detach_from_scene()
	_project_settings()
	GameData.current_level = 30
	g = await goto("game")
	Router.handle_back() # close the intro
	await secs(0.4)
	_bubble_pool()
	_fx_pool()
	await _idle_processing()
	await _no_per_frame_objects()
	_adaptive_quality()
	await _no_leaks_across_levels()
	await _level_map()
	finish()


func _project_settings() -> void:
	ok(str(ProjectSettings.get_setting("rendering/renderer/rendering_method")) == "gl_compatibility"
			and str(ProjectSettings.get_setting("rendering/renderer/rendering_method.mobile")) == "gl_compatibility",
			"renders with GL Compatibility on desktop and mobile")
	ok(bool(ProjectSettings.get_setting("rendering/textures/vram_compression/import_etc2_astc")), "ETC2/ASTC texture compression for Android")


func _bubble_pool() -> void:
	var b: Board = g.board
	var before := b.pooled_count()
	for i in 5:
		b.load_level(g.def)
	ok(b.pooled_count() == before, "reloading a level reuses pooled bubbles (%d nodes)" % b.pooled_count())
	var cells: Array = b.grid.keys().slice(0, 20)
	b.drop(cells)
	for i in 5:
		var x := b.acquire()
		b.release(x)
	ok(b.pooled_count() <= before + 1, "dropping and shooting reuse the pool (%d nodes)" % b.pooled_count())
	b.load_level(g.def)


func _fx_pool() -> void:
	var fx: FX = g.fx
	var children := fx.get_child_count()
	for i in 2000:
		fx.burst(Vector2(360, 600), Color.RED, 7)
	for i in 50:
		fx.float_text(Vector2(300, 500), "+10")
	fx.confetti(500)
	ok(fx.active_count() == FX.CAP, "particle pool is capped at %d however many effects fire" % FX.CAP)
	ok(fx.get_child_count() == children, "effects never add nodes (%d)" % children)
	var t0 := Time.get_ticks_usec()
	for i in 30:
		fx.step(1.0 / 600.0)
	var us := (Time.get_ticks_usec() - t0) / 30.0
	print("      (full particle pool update: %.2f ms per frame on this machine)" % (us / 1000.0))
	ok(us < 16667.0, "updating a full particle pool fits in a frame")
	fx.clear()
	ok(fx.active_count() == 0 and fx.is_idle(), "clearing effects empties the pool")


func _idle_processing() -> void:
	await secs(1.5)
	var busy := 0
	for c in g.board.layer.get_children():
		if (c as Node).is_processing():
			busy += 1
	ok(busy == 0, "board bubbles don't process every frame (%d do)" % busy)
	ok(not g.board.is_processing(), "the board only processes while bubbles are falling")
	ok(g.fx.is_idle(), "the effects layer sleeps when idle")


func _no_per_frame_objects() -> void:
	await frames(10)
	var before := int(Performance.get_monitor(Performance.OBJECT_COUNT))
	for i in 120:
		g.set_aim_angle(deg_to_rad(-30.0 - i))
		await get_tree().process_frame
	var after := int(Performance.get_monitor(Performance.OBJECT_COUNT))
	ok(after - before <= 0, "aiming for 120 frames creates no objects (%+d)" % (after - before))


func _adaptive_quality() -> void:
	var fx: FX = g.fx
	ok(is_equal_approx(fx.quality, 1.0), "effects start at full quality")
	fx.burst(Vector2(300, 300), Color.WHITE, 7) # something on screen
	for i in 100:
		g._adapt_quality(1.0 / 30.0)
	ok(is_equal_approx(fx.quality, 0.5), "sustained slow frames halve the particle counts")
	fx.clear()
	fx.burst(Vector2(300, 300), Color.WHITE, 8)
	ok(fx.active_count() == 4 + 1, "a reduced-quality burst spawns half the sparks (%d)" % fx.active_count())
	fx.clear()


func _no_leaks_across_levels() -> void:
	var counts: Array[int] = []
	for i in 3:
		g = await goto("game")
		Router.handle_back()
		await secs(0.5)
		counts.append(int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)))
	ok(absi(counts[2] - counts[1]) <= 2 and absi(counts[1] - counts[0]) <= 2, "node count is stable across level restarts %s" % [counts])


func _level_map() -> void:
	GameData.data["unlocked"] = 40
	var s: Node = await goto("levels")
	await frames(3)
	var nodes := s.find_children("*", "LevelNode", true, false)
	var busy := 0
	for n in nodes:
		if (n as Node).is_processing():
			busy += 1
	ok(nodes.size() == 300 and busy == 1, "level map: only the current level of 300 animates (%d)" % busy)
