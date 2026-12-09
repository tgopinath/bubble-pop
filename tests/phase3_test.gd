extends TestBase
## Phase 3: special bubbles, chain reactions, stones, moving barriers,
## ceiling drop, boosters (inventory, buying) and level-generator rules.
## Run:  godot --path . res://tests/phase3_test.tscn

var g: Node


func _ready() -> void:
	await detach_from_scene()
	_generator_rules()
	_blocker_unit()
	await _open_game()
	await _bomb_shot()
	await _lightning_shot()
	await _rainbow_shot()
	await _fire_shot()
	_chain_reaction()
	_stone_rules()
	await _blocker_deflects()
	await _ceiling_drop()
	await _boosters()
	await _bot_levels()
	finish()


func _generator_rules() -> void:
	var has := func(def: Dictionary, sp: int) -> bool:
		for e in def["cells"]:
			if int(e[3]) == sp:
				return true
		return false
	ok(not has.call(LevelGen.generate(14), GC.Sp.BOMB) and has.call(LevelGen.generate(15), GC.Sp.BOMB), "embedded bombs start at level 15")
	ok(has.call(LevelGen.generate(25), GC.Sp.STONE), "stone bubbles start at level 25")
	ok(has.call(LevelGen.generate(35), GC.Sp.LIGHTNING), "embedded lightning starts at level 35")
	ok(LevelGen.generate(39)["blockers"].is_empty() and LevelGen.generate(40)["blockers"].size() == 1, "moving barrier starts at level 40")
	ok(int(LevelGen.generate(60)["drop_every"]) > 0, "ceiling drop starts at level 60")
	var stone_row0 := false
	for n in range(25, 301):
		for e in LevelGen.generate(n)["cells"]:
			if int(e[3]) == GC.Sp.STONE and int(e[1]) == 0:
				stone_row0 = true
	ok(not stone_row0, "stones are never placed in the ceiling row (always droppable)")
	var a: Dictionary = LevelGen.generate(77)
	var b: Dictionary = LevelGen.generate(77)
	ok(str(a["cells"]) == str(b["cells"]), "level generation is deterministic")


func _blocker_unit() -> void:
	var bl := Blocker.new()
	add_child(bl)
	bl.setup(200.0, 600.0, 8.0, 712.0, 0.0, 0.0)
	ok(bl.collide(bl.position + Vector2(0, 30), 32.0) != Vector2.ZERO, "barrier detects an overlapping shot")
	ok(bl.collide(bl.position + Vector2(0, 80), 32.0) == Vector2.ZERO, "barrier ignores distant shots")
	ok(bl.collide(bl.position + Vector2(0, 30), 32.0).y > 0.9, "barrier normal points away from the bar")
	bl.queue_free()


func _open_game() -> void:
	GameData.current_level = 2
	g = await goto("game")
	Router.handle_back()
	await secs(0.4)


## Fills rows with a non-matching pattern (no three alike touch).
func _fill(rows: int) -> void:
	g.board.clear_all()
	for r in rows:
		for c in GC.row_cols(r):
			g.board.add_bubble(Vector2i(c, r), (c + 2 * r) % 3)


func _shoot_up_at(cell: Vector2i, shot: Dictionary) -> void:
	g.queue[0] = shot
	g._sync_shooter()
	var target: Vector2 = g.board.cell_pos(cell)
	g.fire_at_angle((Vector2(target.x, target.y) - g.launcher).angle())
	var t0 := Time.get_ticks_msec()
	while g.state != g.St.AIM and g.state != g.St.DONE and Time.get_ticks_msec() - t0 < 6000:
		await frames(1)
	await secs(0.3)


func _reset() -> void:
	g.state = g.St.AIM
	g.moves = 30
	g.drop_every = 0


func _bomb_shot() -> void:
	_reset()
	_fill(4)
	var before: int = g.board.grid.size()
	await _shoot_up_at(Vector2i(5, 4), {"c": -1, "sp": GC.Sp.BOMB})
	var gone: int = before - g.board.grid.size()
	ok(gone >= 6, "loaded bomb blasts the bubbles around its impact (%d removed)" % gone)
	_fill(6)
	var interior: Array[Vector2i] = g.board.cells_in_radius(Vector2i(5, 3), g.BOMB_RADIUS)
	ok(interior.size() == 19, "bomb radius covers exactly two full hex rings (%d cells)" % interior.size())
	ok(g.board.grid.has(Vector2i(0, 0)) and g.board.grid.has(Vector2i(10, 0)), "bomb leaves distant bubbles")


func _lightning_shot() -> void:
	_reset()
	_fill(3)
	for c in [0, 1, 2, 3, 7, 8, 9]:
		g.board.add_bubble(Vector2i(c, 3), (c + 6) % 3)
	await _shoot_up_at(Vector2i(5, 3), {"c": -1, "sp": GC.Sp.LIGHTNING})
	ok(g.board.cells_in_row(3).is_empty(), "lightning clears the whole row it lands in")
	ok(g.board.cells_in_row(2).size() == GC.row_cols(2), "lightning leaves other rows")


func _rainbow_shot() -> void:
	_reset()
	g.board.clear_all()
	g.board.add_bubble(Vector2i(0, 0), 2) # keeps the board non-empty
	g.board.add_bubble(Vector2i(5, 0), 0)
	g.board.add_bubble(Vector2i(4, 1), 0)
	g.board.add_bubble(Vector2i(6, 0), 4)
	g.board.add_bubble(Vector2i(6, 1), 4)
	g.board.add_bubble(Vector2i(7, 0), 4)
	await _shoot_up_at(Vector2i(5, 1), {"c": -1, "sp": GC.Sp.RAINBOW})
	var left := 0
	for k in [Vector2i(5, 0), Vector2i(4, 1), Vector2i(6, 0), Vector2i(6, 1), Vector2i(7, 0)]:
		if g.board.grid.has(k):
			left += 1
	ok(left == 0, "rainbow completes every colour group it touches (%d left)" % left)
	ok(g.board.grid.has(Vector2i(0, 0)), "rainbow leaves unrelated bubbles")


func _fire_shot() -> void:
	_reset()
	g.board.clear_all()
	g.board.add_bubble(Vector2i(2, 0), 3)
	g.board.add_bubble(Vector2i(3, 0), 3)
	g.board.add_bubble(Vector2i(9, 0), 1)
	await _shoot_up_at(Vector2i(2, 0), {"c": -1, "sp": GC.Sp.FIRE})
	ok(not g.board.grid.has(Vector2i(2, 0)) and not g.board.grid.has(Vector2i(3, 0)), "fireball burns a group even smaller than 3")
	ok(g.board.grid.has(Vector2i(9, 0)), "fireball spares other groups")


func _chain_reaction() -> void:
	_fill(4)
	var b1: Bubble = g.board.grid[Vector2i(3, 2)]
	b1.sp = GC.Sp.BOMB
	var b2: Bubble = g.board.grid[Vector2i(4, 2)]
	b2.sp = GC.Sp.BOMB
	var bolt: Bubble = g.board.grid[Vector2i(4, 3)]
	bolt.sp = GC.Sp.LIGHTNING
	var d := {Vector2i(3, 2): true}
	var depth: int = g._expand_chain(d)
	ok(depth == 3, "bomb → bomb → lightning chain reaction (depth %d)" % depth)
	var row3_all := true
	for k in g.board.cells_in_row(3):
		if not d.has(k):
			row3_all = false
	ok(row3_all and d.size() > 14, "chain covers both blasts and the full lightning row (%d cells)" % d.size())


func _stone_rules() -> void:
	g.board.clear_all()
	g.board.add_bubble(Vector2i(5, 0), 0)
	g.board.add_bubble(Vector2i(4, 1), 0)
	g.board.add_bubble(Vector2i(5, 1), -1, GC.Sp.STONE)
	g.board.add_bubble(Vector2i(6, 2), 0) # hangs from the stone only
	ok(g.board.group_of(Vector2i(5, 0), 0).size() == 2, "stones never join a colour group")
	ok(g.board.count_colored() == 3, "stones don't count towards 'clear the board'")
	g.board.release(g.board.remove(Vector2i(5, 0)))
	g.board.release(g.board.remove(Vector2i(4, 1)))
	var fl: Array[Vector2i] = g.board.find_floating()
	ok(fl.has(Vector2i(5, 1)) and fl.has(Vector2i(6, 2)), "a stone (and what hangs on it) drops once its support is gone")


func _blocker_deflects() -> void:
	_reset()
	_fill(3)
	var bl := Blocker.new()
	g.world.add_child(bl)
	bl.setup(220.0, 700.0, g.board.origin_x, g.board.origin_x + g.board.width, 0.0, 0.0)
	bl.position.x = g.launcher.x
	g.blockers.append(bl)
	var sim: Dictionary = g.board.simulate(g.launcher, Vector2.UP, g.blockers)
	ok(sim.get("blocked", false), "trajectory guide stops at the barrier")
	var before: int = g.board.grid.size()
	var moves_before: int = g.moves
	g.fire_at_angle(-PI / 2.0)
	var t0 := Time.get_ticks_msec()
	while g.state != g.St.AIM and Time.get_ticks_msec() - t0 < 6000:
		await frames(1)
	ok(g.board.grid.size() == before and g.moves == moves_before - 1, "straight shot into the barrier bounces back and is lost")
	g.blockers.erase(bl)
	bl.queue_free()


func _ceiling_drop() -> void:
	_reset()
	_fill(3)
	g.drop_every = 2
	g.drop_counter = 1
	var top_before: float = g.board.top_y
	await _shoot_up_at(Vector2i(0, 3), {"c": 2, "sp": GC.Sp.NONE})
	ok(is_equal_approx(g.board.top_y, top_before + GC.ROW_H), "ceiling drops one row when its counter runs out")
	ok(g.drop_counter == 2, "ceiling counter resets")
	g.drop_every = 0


func _boosters() -> void:
	_reset()
	_fill(3)
	GameData.add_booster("bomb", 2 - GameData.booster_count("bomb"))
	ok(g.use_booster("bomb"), "booster loads when owned")
	ok(int(g.queue[0]["sp"]) == GC.Sp.BOMB and GameData.booster_count("bomb") == 1, "booster replaces the current shot and is spent")
	ok(not g.use_booster("rainbow"), "only one power bubble can be loaded at a time")
	g.swap()
	ok(int(g.queue[1]["sp"]) == GC.Sp.BOMB, "a loaded booster can be swapped to 'next'")
	g.swap()
	g.queue[0] = {"c": 0, "sp": GC.Sp.NONE}
	# empty inventory → offer to buy
	GameData.add_booster("fire", -GameData.booster_count("fire"))
	GameData.add_coins(1000)
	var coins_before := GameData.coins()
	ok(not g.use_booster("fire") and Router.modal_stack.size() == 1, "empty booster opens the buy offer")
	await secs(0.4)
	var modal: Modal = Router.modal_stack.back()
	var buy: AnimButton = null
	for ch in modal.box.get_children():
		if ch is AnimButton and (ch as AnimButton).text.begins_with("Buy"):
			buy = ch
	buy.pressed.emit()
	await secs(0.4)
	ok(GameData.coins() == coins_before - GameData.BOOSTER_PRICES["fire"], "buying a booster spends coins")
	ok(int(g.queue[0]["sp"]) == GC.Sp.FIRE and Router.modal_stack.is_empty(), "bought booster loads immediately")
	var hud_txt: String = (g.hud._count_lbls["bomb"] as Label).text
	ok(hud_txt == "1", "HUD booster count stays in sync (%s)" % hud_txt)


## Bot plays the levels that introduce each obstacle, start to finish.
func _bot_levels() -> void:
	for n in [25, 45, 60, 136]:
		GameData.current_level = n
		g = await goto("game")
		Router.handle_back()
		await secs(0.4)
		var specials := 0
		for b in g.board.grid.values():
			if (b as Bubble).sp != GC.Sp.NONE:
				specials += 1
		var turns := 0
		var max_drop_top: float = g.board.top_y
		while g.state != g.St.DONE and turns < 90:
			var a := _best_angle()
			if not g.fire_at_angle(a):
				break
			var t0 := Time.get_ticks_msec()
			while g.state != g.St.AIM and g.state != g.St.DONE and Time.get_ticks_msec() - t0 < 8000:
				await frames(1)
			max_drop_top = maxf(max_drop_top, g.board.top_y)
			turns += 1
		var outcome := "won" if g.board.count_colored() == 0 else "lost"
		ok(g.state == g.St.DONE, "level %d plays to the end (%s after %d shots, %d specials, %d barriers%s)" % [
				n, outcome, turns, specials, g.blockers.size(),
				", ceiling dropped" if max_drop_top > g.board.start_top else ""])
		await secs(1.3)


func _best_angle() -> float:
	var board: Board = g.board
	var col := int(g.queue[0]["c"])
	var best_a := -PI / 2.0
	var best_score := -1
	var a := deg_to_rad(-170.0)
	while a <= deg_to_rad(-10.0):
		var sim := board.simulate(g.launcher, Vector2.from_angle(a), g.blockers)
		var cell: Vector2i = sim["cell"]
		if cell != Board.NO_HIT:
			var sc := 0
			for nb in board.neighbors(cell):
				if board.grid.has(nb) and (board.grid[nb] as Bubble).color_idx == col:
					sc += 1 + board.group_of(nb, col).size()
			if sc > best_score:
				best_score = sc
				best_a = a
		a += deg_to_rad(2.0)
	return best_a
