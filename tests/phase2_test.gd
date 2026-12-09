extends TestBase
## Phase 2: grid maths, matching, dropping, snapping, trajectory, and a bot
## that plays real levels through the public game API.
## Run:  godot --path . res://tests/phase2_test.tscn


func _ready() -> void:
	await detach_from_scene()
	_unit_tests()
	await _bot_plays_level()
	await _forced_win()
	await _forced_fail()
	finish()


func _make_board() -> Board:
	var b := Board.new()
	add_child(b)
	b.setup(8.0, 170.0, 1000.0, 1200.0)
	return b


func _unit_tests() -> void:
	# neighbour symmetry + round-trip of cell <-> position for every cell
	var sym := true
	var round_trip := true
	var b := _make_board()
	for r in 14:
		for c in GC.row_cols(r):
			var k := Vector2i(c, r)
			for n in GC.neighbor_cells(k):
				if not GC.neighbor_cells(n).has(k):
					sym = false
			if b.pos_cell(b.cell_pos(k)) != k:
				round_trip = false
	ok(sym, "hex neighbours are symmetric for every cell")
	ok(round_trip, "pos_cell(cell_pos(c)) == c for every cell")

	# matching: a chain of 3 reds; a blue beside it is not included
	b.add_bubble(Vector2i(3, 0), 0)
	b.add_bubble(Vector2i(4, 0), 0)
	b.add_bubble(Vector2i(3, 1), 0)
	b.add_bubble(Vector2i(5, 0), 4)
	ok(b.group_of(Vector2i(3, 0), 0).size() == 3, "group_of finds the connected same-colour group")
	ok(b.group_of(Vector2i(5, 0), 4).size() == 1, "group_of excludes other colours")

	# floating: a bubble hanging only from (3,1) falls when (3,1) is removed
	b.add_bubble(Vector2i(3, 2), 2)
	ok(b.find_floating().is_empty(), "nothing floats while attached")
	b.release(b.remove(Vector2i(3, 1)))
	var fl := b.find_floating()
	ok(fl.size() == 1 and fl[0] == Vector2i(3, 2), "orphaned bubble detected as floating")

	# hit test + snap
	ok(b.hit_test(Vector2(400, 150)) == Board.CEIL_HIT, "hit_test reports the ceiling")
	var below := b.cell_pos(Vector2i(4, 0)) + Vector2(0, 50)
	ok(b.hit_test(below) == Vector2i(4, 0), "hit_test finds the bubble a shot touches")
	var snapped := b.snap_cell(below)
	ok(not b.grid.has(snapped) and snapped.y == 1, "snap_cell picks a free attached cell under the hit")

	# trajectory: straight up an empty column reaches row 0; angled shot bounces
	var start := Vector2(8.0 + 704.0 * 0.5, 1100.0)
	var up := b.simulate(Vector2(b.cell_pos(Vector2i(9, 0)).x, 1100.0), Vector2.UP)
	ok(Vector2i(up["cell"]).y == 0, "straight shot lands in the top row")
	var bank := b.simulate(start, Vector2.from_angle(deg_to_rad(-160.0)))
	ok(PackedVector2Array(bank["points"]).size() >= 3, "angled shot bounces off a wall")
	b.queue_free()


## Picks the angle whose landing cell completes the biggest same-colour group.
func _best_angle(g: Node) -> float:
	var board: Board = g.board
	var col := int(g.queue[0]["c"])
	var best_a := -PI / 2.0
	var best_score := -1
	var a := deg_to_rad(-170.0)
	while a <= deg_to_rad(-10.0):
		var sim := board.simulate(g.launcher, Vector2.from_angle(a))
		var cell: Vector2i = sim["cell"]
		if cell != Board.NO_HIT:
			var s := 0
			for n in board.neighbors(cell):
				if board.grid.has(n) and (board.grid[n] as Bubble).color_idx == col:
					s += 1 + board.group_of(n, col).size()
			if s > best_score:
				best_score = s
				best_a = a
		a += deg_to_rad(2.0)
	return best_a


func _wait_aim(g: Node, max_secs: float = 6.0) -> void:
	var t0 := Time.get_ticks_msec()
	while g.state != g.St.AIM and g.state != g.St.DONE and Time.get_ticks_msec() - t0 < max_secs * 1000.0:
		await frames(1)


func _bot_plays_level() -> void:
	GameData.current_level = 1
	var g: Node = await goto("game")
	ok(g.name == "Game" and g.board.grid.size() > 20, "level 1 loads a full board (%d bubbles)" % g.board.grid.size())
	ok(g.state == g.St.INTRO, "level opens with the intro card")
	Router.handle_back() # dismiss intro (the hint card waits for the player)
	await secs(0.4)
	ok(g.state == g.St.AIM, "closing the intro hands control to the player")
	g.set_aim_angle(deg_to_rad(-128.0)) # show the dotted guide + ghost for a moment
	await secs(0.8)
	ok(g.shooter.show_path and g.shooter.path.size() >= 2, "aiming shows the trajectory guide")
	ok(g.shooter.ghost != Vector2.INF, "aiming shows the landing ghost")
	var start_count: int = g.board.count_colored()
	var start_moves: int = g.moves
	var pool_before: int = g.board.pooled_count()
	var popped_any := false
	var turns := 0
	while g.state != g.St.DONE and turns < 80:
		var before: int = g.board.count_colored()
		if not g.fire_at_angle(_best_angle(g)):
			break
		await _wait_aim(g)
		if g.board.count_colored() < before:
			popped_any = true
		turns += 1
	ok(g.moves < start_moves, "each shot spends a move (%d -> %d)" % [start_moves, g.moves])
	ok(popped_any, "shots pop matching groups")
	ok(g.score > 0, "score increases (%d)" % g.score)
	ok(g.board.count_colored() < start_count, "board shrinks (%d -> %d)" % [start_count, g.board.count_colored()])
	ok(g.state == g.St.DONE, "level reaches an end state")
	await secs(1.3)
	ok(Router.modal_stack.size() == 1, "a result screen is shown")
	ok(g.board.pooled_count() <= pool_before + 4, "bubble nodes are recycled (%d pooled)" % g.board.pooled_count())


func _forced_win() -> void:
	var unlocked_before := GameData.unlocked()
	GameData.current_level = 1
	var g: Node = await goto("game")
	Router.handle_back()
	await secs(0.4)
	# tiny board: two reds in the top row, then shoot a red right beside them
	g.board.clear_all()
	g.board.add_bubble(Vector2i(4, 0), 0)
	g.board.add_bubble(Vector2i(5, 0), 0)
	g.queue[0] = {"c": 0, "sp": GC.Sp.NONE}
	var target: Vector2 = g.board.cell_pos(Vector2i(4, 1))
	g.fire_at_angle((target - g.launcher).angle())
	await _wait_aim(g)
	await secs(1.3)
	ok(g.board.count_colored() == 0, "clearing the last group empties the board")
	ok(g.state == g.St.DONE, "empty board wins the level")
	ok(GameData.unlocked() >= maxi(unlocked_before, 2), "win unlocks the next level")
	ok(GameData.stars_for(1) >= 1, "win records stars")
	ok(Router.modal_stack.size() == 1, "level-complete screen shown")


func _forced_fail() -> void:
	GameData.current_level = 2
	var g: Node = await goto("game")
	Router.handle_back()
	await secs(0.4)
	g.moves = 1
	g.fire_at_angle(deg_to_rad(-170.0))
	await _wait_aim(g)
	await secs(1.3)
	ok(g.state == g.St.DONE and g.moves == 0, "running out of moves ends the level")
	ok(Router.modal_stack.size() == 1, "out-of-moves screen shown")
