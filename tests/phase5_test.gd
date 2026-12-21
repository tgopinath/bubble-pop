extends TestBase
## Phase 5: validity of all 300 generated levels, variety, the difficulty
## curve, and each objective type working in the real game.
## Run:  godot --path . res://tests/phase5_test.tscn


func _ready() -> void:
	await detach_from_scene()
	_all_levels_valid()
	_variety_and_curve()
	await _objective_in_game(6, "score")
	await _objective_in_game(8, "collect")
	await _objective_in_game(16, "rescue")
	finish()


func _all_levels_valid() -> void:
	var bad := {}
	var note := func(k: String, n: int) -> void:
		if not bad.has(k):
			bad[k] = n
	for n in range(1, 301):
		var def := LevelGen.generate(n)
		var cells := {}
		var per_color: Array[int] = [0, 0, 0, 0, 0, 0]
		var stars := 0
		var colored := 0
		var max_row := 0
		for e in def["cells"]:
			var k := Vector2i(int(e[0]), int(e[1]))
			if not GC.valid_cell(k) or cells.has(k):
				note.call("cell outside the grid or duplicated", n)
			cells[k] = true
			max_row = maxi(max_row, k.y)
			var col := int(e[2])
			if col >= 0:
				colored += 1
				per_color[col] += 1
			elif int(e[3]) != GC.Sp.STONE and not (int(e[3]) == GC.Sp.CAGE and n % 30 == 0):
				note.call("colourless bubble that isn't a stone (or a chapter finale's caged friend)", n)
			if bool(e[4]):
				stars += 1
				if col < 0:
					note.call("star on a stone", n)
		# connectivity: every cell reaches row 0
		var seen := {}
		var stack: Array[Vector2i] = []
		for k in cells.keys():
			if k.y == 0:
				seen[k] = true
				stack.append(k)
		while not stack.is_empty():
			var c: Vector2i = stack.pop_back()
			for nb in GC.neighbor_cells(c):
				if cells.has(nb) and not seen.has(nb):
					seen[nb] = true
					stack.append(nb)
		if seen.size() != cells.size():
			note.call("bubbles hanging loose at the start", n)
		if colored < 12:
			note.call("fewer than 12 coloured bubbles", n)
		if max_row > 9:
			note.call("formation taller than 10 rows", n)
		var moves := int(def["moves"])
		if moves < 10 or moves > 75:
			note.call("moves outside 10-75", n)
		var st: Array = def["stars"]
		if not (int(st[1]) > 0 and int(st[2]) > int(st[1])):
			note.call("star thresholds not increasing", n)
		var o: Dictionary = def["objective"]
		match str(o["type"]):
			"collect":
				if int(o["target"]) > per_color[int(o["color"])] or int(o["target"]) < 4:
					note.call("collect target not reachable", n)
			"rescue":
				if stars != int(o["target"]) or stars < 3:
					note.call("rescue stars don't match the target", n)
			"score":
				if int(o["target"]) < 300 or int(o["target"]) >= int(st[1]):
					note.call("score target out of range", n)
			"clear":
				pass
			_:
				note.call("unknown objective", n)
		if str(o["type"]) != "rescue" and stars > 0:
			note.call("stars on a non-rescue level", n)
		# both barrier lanes fit (same geometry as game.gd on a 1280-high screen)
		if (def["blockers"] as Array).size() == 2:
			var bottom := 176.0 + GC.R * 2.0 + max_row * GC.ROW_H
			var lane1 := (1280.0 - 310.0 - 70.0) - 110.0
			if lane1 < bottom + 70.0:
				note.call("second barrier has no room", n)
		if LevelGen.objective_text(def) == "":
			note.call("missing objective text", n)
	ok(bad.is_empty(), "all 300 levels are valid" + ("" if bad.is_empty() else ": " + str(bad)))


func _variety_and_curve() -> void:
	var patterns := {}
	var objs := {}
	var two_bar := 0
	var ratio_by_world: Array[float] = []
	ratio_by_world.resize(10)
	ratio_by_world.fill(0.0)
	var bosses_ok := true
	var fair := true
	for n in range(1, 301):
		var def := LevelGen.generate(n)
		patterns[int(def["pattern"])] = true
		objs[str(def["objective"]["type"])] = int(objs.get(str(def["objective"]["type"]), 0)) + 1
		if (def["blockers"] as Array).size() == 2:
			two_bar += 1
		if bool(def["boss"]) != (n % 10 == 0):
			bosses_ok = false
		var colored := 0
		for e in def["cells"]:
			if int(e[2]) >= 0:
				colored += 1
		# difficulty = how much margin the budget leaves over the measured need
		var need := int(LevelGen._cal(n).get("need", 0))
		if need > 0:
			ratio_by_world[LevelGen.world_of(n)] += float(def["moves"]) / need / 30.0
		if need > 0 and int(def["moves"]) < need:
			fair = false
	ok(patterns.size() == LevelGen.PATTERN_COUNT, "all %d formations appear (%d used)" % [LevelGen.PATTERN_COUNT, patterns.size()])
	ok(objs.size() == 4, "all four objective types appear %s" % str(objs))
	ok(two_bar >= 50, "late levels use two barriers (%d levels)" % two_bar)
	ok(bosses_ok, "every 10th level is a boss level")
	ok(fair, "every level's budget covers its playtested need")
	var falling := true
	for w in range(1, 10):
		if ratio_by_world[w] > ratio_by_world[w - 1] + 0.08:
			falling = false
	ok(falling, "move margin over the playtested need tightens world by world %s" % str(ratio_by_world.map(func(x): return snappedf(x, 0.01))))
	ok(ratio_by_world[0] - ratio_by_world[9] >= 0.3, "early worlds are generous, late worlds tight (%.2fx -> %.2fx)" % [ratio_by_world[0], ratio_by_world[9]])


func _objective_in_game(level: int, kind: String) -> void:
	GameData.current_level = level
	var g: Node = await goto("game")
	Router.handle_back()
	await secs(0.4)
	ok(str(g.objective["type"]) == kind, "level %d plays a '%s' goal" % [level, kind])
	var line: String = g.hud.obj_lbl.text
	ok(line != "", "HUD shows the %s goal (%s)" % [kind, line])
	# satisfy the goal directly, then finish a turn
	match kind:
		"score":
			g.score = int(g.objective["target"])
		"collect":
			g.collected = int(g.objective["target"])
		"rescue":
			for c in g.board.grid.keys():
				if (g.board.grid[c] as Bubble).star:
					g.board.release(g.board.remove(c))
	g.state = g.St.RESOLVE
	g._finish_turn()
	await secs(1.6)
	ok(g.state == g.St.DONE and GameData.stars_for(level) >= 1, "meeting the %s goal wins the level" % kind)
