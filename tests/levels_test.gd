extends TestBase
## Thousands of levels: the 300 hand-tuned levels come first and are
## unchanged (apart from the caged friend on each chapter finale), levels
## 301-2100 are generated, deterministic and valid, and every generated level
## is proven clearable within its moves: its recorded winning run (colour
## seed + aim angles from tests/calibrate_generated.gd) is replayed headless
## through the real Board. Also the paged level map and a generated level in
## the real game.
## Run:  godot --headless --path . res://tests/levels_test.tscn   (~1-3 min)
##       add  -- step=10  to replay only every 10th proof (quick check)

const HAND_FIXTURE := "res://tests/hand_levels_v1.json"


func _ready() -> void:
	await detach_from_scene()
	var step := 1
	for a in OS.get_cmdline_user_args():
		if a.begins_with("step="):
			step = maxi(1, int(a.substr(5)))
	_counts()
	_hand_levels_kept()
	_all_valid()
	_generated_variety()
	_proofs(step)
	await _level_map()
	await _generated_in_game()
	finish()


func _counts() -> void:
	ok(LevelGen.MAX_LEVEL >= 2000 and GameData.MAX_LEVEL == LevelGen.MAX_LEVEL, "at least 2,000 levels (%d)" % LevelGen.MAX_LEVEL)
	ok(LevelGen.HAND_LEVELS == 300 and not LevelGen.is_generated(300) and LevelGen.is_generated(301), "levels 1-300 are the hand levels, generated ones follow")
	ok((GameData.data["stars"] as Array).size() == GameData.MAX_LEVEL + 1, "the save has a star slot for every level")
	var same := true
	for n in [301, 777, 1500, 2100]:
		if JSON.stringify(LevelGen.generate(n)) != JSON.stringify(LevelGen.generate(n)):
			same = false
	LevelGen.clear_needs_cache()
	ok(same and JSON.stringify(LevelGen.generate(1234)) == JSON.stringify(LevelGen.generate(1234)), "generated levels are deterministic")
	ok(LevelGen.generate(5000)["level"] == LevelGen.MAX_LEVEL, "level numbers past the end clamp to the last level")


## Compares levels 1-300 with digests of the v1.2.0 generator.
func _hand_levels_kept() -> void:
	var fx: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(HAND_FIXTURE))
	var changed: Array = []
	for n in range(1, 301):
		var d := LevelGen.generate(n)
		if n % 30 == 0:
			continue
		var key := JSON.stringify([d["cells"], d["moves"], d["objective"], d["stars"], d["blockers"], d["drop_every"], d["colors"], d["pattern"], d["variant"]])
		if key.md5_text() != str(fx["digests"][str(n)]):
			changed.append(n)
	ok(changed.is_empty(), "the 290 non-finale hand levels are exactly as in v1.2.0" + ("" if changed.is_empty() else " (changed: %s)" % str(changed)))
	var fin_ok := true
	for n in range(30, 301, 30):
		var d := LevelGen.generate(n)
		var orig: Dictionary = fx["finales"][str(n)]
		var a: Array = d["cells"]
		var b: Array = orig["cells"]
		var diff := 0
		var cage_ok := false
		for i in a.size():
			var same := true
			for j in 4:
				same = same and int(a[i][j]) == int(b[i][j])
			same = same and bool(a[i][4]) == bool(b[i][4])
			if not same:
				diff += 1
				cage_ok = int(a[i][0]) == int(b[i][0]) and int(a[i][1]) == int(b[i][1]) and int(a[i][3]) == GC.Sp.CAGE
		if a.size() != b.size() or diff != 1 or not cage_ok or int(d["moves"]) != int(orig["moves"]) or str(d["objective"]["type"]) != "clear":
			fin_ok = false
	ok(fin_ok, "each hand chapter finale only swaps one bubble for the friend's cage (same moves, still 'clear')")


func _all_valid() -> void:
	var bad := {}
	var note := func(k: String, n: int) -> void:
		if not bad.has(k):
			bad[k] = n
	for n in range(1, LevelGen.MAX_LEVEL + 1):
		var def := LevelGen.generate(n)
		var cells := {}
		var per_color: Array[int] = [0, 0, 0, 0, 0, 0]
		var stars := 0
		var colored := 0
		var cages := 0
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
			elif int(e[3]) == GC.Sp.CAGE:
				cages += 1
				if k.y == 0:
					note.call("cage in the ceiling row", n)
			elif int(e[3]) != GC.Sp.STONE:
				note.call("colourless bubble that isn't a stone or cage", n)
			if bool(e[4]):
				stars += 1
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
		if cages != (1 if n % 30 == 0 else 0):
			note.call("chapter finales need exactly one caged friend, others none", n)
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
			"friend":
				if cages != 1 or not def.has("friend"):
					note.call("friend goal without a cage", n)
			"clear":
				pass
			_:
				note.call("unknown objective", n)
		if LevelGen.objective_text(def) == "":
			note.call("missing objective text", n)
	ok(bad.is_empty(), "all %d levels are valid" % LevelGen.MAX_LEVEL + ("" if bad.is_empty() else ": " + str(bad)))


func _generated_variety() -> void:
	var patterns := {}
	var objs := {}
	var colors := {}
	var bars := 0
	var ceil := 0
	var ramp_ok := 0
	var chapters := 0
	for ch in range(10, LevelGen.MAX_LEVEL / 30):
		var early := 0.0
		var late := 0.0
		for i in 30:
			var n := ch * 30 + i + 1
			var def := LevelGen.generate(n)
			patterns[int(def["pattern"])] = true
			objs[str(def["objective"]["type"])] = int(objs.get(str(def["objective"]["type"]), 0)) + 1
			colors[int(def["colors"])] = true
			if not (def["blockers"] as Array).is_empty():
				bars += 1
			if int(def["drop_every"]) > 0:
				ceil += 1
			var need := float(LevelGen.gen_cal(n).get("need", 0))
			if i < 10:
				early += need
			elif i >= 20:
				late += need
		chapters += 1
		if late > early:
			ramp_ok += 1
	ok(patterns.size() == LevelGen.PATTERN_COUNT, "generated levels use all %d formations" % LevelGen.PATTERN_COUNT)
	ok(objs.size() == 5 and int(objs.get("friend", 0)) == chapters, "generated levels use all five goals, one rescue per chapter %s" % str(objs))
	ok(colors.size() >= 2 and bars > 500 and ceil > 200, "colours, barriers and dropping ceilings vary (%d colour counts, %d barrier, %d ceiling levels)" % [colors.size(), bars, ceil])
	ok(ramp_ok >= chapters * 0.9, "difficulty ramps up inside each chapter (%d of %d chapters)" % [ramp_ok, chapters])


## Every generated level: a stored proof that replays to a win within its moves.
func _proofs(step: int) -> void:
	var board := LevelCheck.make_board(self)
	var missing: Array = []
	var lost: Array = []
	var short: Array = []
	var checked := 0
	var t0 := Time.get_ticks_msec()
	for n in range(LevelGen.HAND_LEVELS + 1, LevelGen.MAX_LEVEL + 1):
		var cal := LevelGen.gen_cal(n)
		if cal.is_empty() or not cal.has("proof"):
			missing.append(n)
			continue
		var def := LevelGen.generate(n)
		if int(cal["need"]) > int(def["moves"]):
			short.append(n)
		if (n - LevelGen.HAND_LEVELS - 1) % step != 0:
			continue
		var angles := LevelCheck.decode(str(cal["proof"]))
		var res := LevelCheck.play(board, def, int(cal["seed"]), int(def["moves"]), null, 0.0, angles)
		checked += 1
		if not res["won"] or int(res["shots"]) > int(def["moves"]):
			lost.append(n)
	board.queue_free()
	ok(missing.is_empty(), "every generated level has a recorded clearing run" + ("" if missing.is_empty() else " (missing %d, e.g. %s)" % [missing.size(), str(missing.slice(0, 5))]))
	ok(short.is_empty(), "every generated budget covers the bot's measured need" + ("" if short.is_empty() else " %s" % str(short.slice(0, 5))))
	ok(lost.is_empty() and checked > 0, "replayed %d recorded runs: every one clears its level within its moves (%.0fs)%s" % [checked, (Time.get_ticks_msec() - t0) / 1000.0, "" if lost.is_empty() else " FAILED: %s" % str(lost.slice(0, 10))])


func _level_map() -> void:
	GameData.data["unlocked"] = 450
	var s: Node = await goto("levels")
	var nodes := s.find_children("*", "LevelNode", true, false)
	ok(s.current_page() == 1 and nodes.size() == 300 and (nodes[0] as LevelNode).level == 301, "the map opens on the page with the current level (301-600)")
	ok(s._current != null and s._current.level == 450, "current level 450 is highlighted")
	s.turn_page(1)
	await frames(4)
	s = get_tree().current_scene
	nodes = s.find_children("*", "LevelNode", true, false)
	var all_locked := true
	for n in nodes:
		all_locked = all_locked and (n as LevelNode).locked
	ok(s.current_page() == 2 and nodes.size() == 300 and (nodes[0] as LevelNode).level == 601 and all_locked, "next page shows levels 601-900, locked")
	s.turn_page(5)
	await frames(4)
	s = get_tree().current_scene
	nodes = s.find_children("*", "LevelNode", true, false)
	ok(s.current_page() == 6 and (nodes.back() as LevelNode).level == LevelGen.MAX_LEVEL, "the last page ends at level %d" % LevelGen.MAX_LEVEL)
	await goto("menu")
	s = await goto("levels")
	ok(s.current_page() == 1, "leaving the map returns it to the current level's page")


func _generated_in_game() -> void:
	GameData.data["unlocked"] = 1000
	GameData.current_level = 777
	var g: Node = await goto("game")
	Router.handle_back()
	await secs(0.4)
	var def := LevelGen.generate(777)
	ok(g.level == 777 and g.board.grid.size() == (def["cells"] as Array).size() and g.moves == int(def["moves"]), "generated level 777 loads in the game with its moves")
	GameData.current_level = 2100
	g = await goto("game")
	Router.handle_back()
	await secs(0.4)
	ok(str(g.objective["type"]) == "friend" and g.board.count_cages() == 1, "level 2100 (last chapter finale) holds a caged friend")
	for c in g.board.grid.keys():
		if (g.board.grid[c] as Bubble).sp == GC.Sp.CAGE:
			g.board.drop([c])
	g.state = g.St.RESOLVE
	g._finish_turn()
	await secs(1.6)
	ok(g.state == g.St.DONE and GameData.stars_for(2100) >= 1, "dropping the cage wins the rescue level")
