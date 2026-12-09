extends Node
## Balance simulator: plays generated levels instantly (logic only) with a
## bot that aims like a decent casual player, then reports per-world win
## rate, moves used and star rates. Used to tune LevelGen's constants.
## Run:  godot --headless --path . res://tests/balance_sim.tscn -- runs=3 step=3
##
## Bot model: scores every angle by the group it would complete; picks the
## best most of the time, but with MISTAKE chance takes a random playable
## angle instead, and always aims with a little jitter. No boosters, no
## barriers or ceiling drop (those are paid for with extra moves).

const MISTAKE := 0.30
const JITTER_DEG := 2.5

var board: Board
var rng := RandomNumberGenerator.new()
var launcher := Vector2(360, 1070)


func _ready() -> void:
	var runs := 3
	var step := 3
	var last := 300
	for a in OS.get_cmdline_user_args():
		if a.begins_with("runs="):
			runs = int(a.substr(5))
		if a.begins_with("step="):
			step = int(a.substr(5))
		if a.begins_with("to="):
			last = int(a.substr(3))
	rng.seed = 99
	board = Board.new()
	add_child(board)
	board.setup(8.0, 176.0, 970.0, 1130.0)
	if OS.get_cmdline_user_args().has("measure"):
		_measure(step, runs)
		return
	var bands := {}
	var reasons := {}
	var by_obj := {}
	var final_spc: Array[float] = []
	for n in range(1, last + 1, step):
		var def := LevelGen.generate(n)
		for r in runs:
			var res := _play(def)
			var w := LevelGen.world_of(n)
			if not bands.has(w):
				bands[w] = {"games": 0, "wins": 0, "used": 0.0, "s2": 0, "s3": 0, "spc": 0.0}
			var b: Dictionary = bands[w]
			b["games"] += 1
			var ot := str(def["objective"]["type"])
			if not by_obj.has(ot):
				by_obj[ot] = [0, 0]
			by_obj[ot][0] += 1
			if res["won"]:
				by_obj[ot][1] += 1
				final_spc.append(float(res["score"]) / maxf(1.0, float(res["colored"])))
			else:
				var key := "W%d %s" % [w + 1, res["why"]]
				reasons[key] = int(reasons.get(key, 0)) + 1
			if res["won"]:
				b["wins"] += 1
				b["used"] += float(res["shots"]) / float(def["moves"])
				if res["score"] >= int(def["stars"][1]):
					b["s2"] += 1
				if res["score"] >= int(def["stars"][2]):
					b["s3"] += 1
			b["spc"] += float(res["raw"]) / maxf(1.0, float(res["colored"]))
	print("world  win%  moves-used  2star%  3star%  score/bubble")
	var total_g := 0
	var total_w := 0
	for w in range(10):
		if not bands.has(w):
			continue
		var b: Dictionary = bands[w]
		var g := int(b["games"])
		var wins := int(b["wins"])
		total_g += g
		total_w += wins
		print("  %2d   %3d%%     %3d%%       %3d%%    %3d%%     %5.1f" % [w + 1, 100 * wins / g,
				roundi(100.0 * float(b["used"]) / maxf(1, wins)), 100 * int(b["s2"]) / g, 100 * int(b["s3"]) / g,
				float(b["spc"]) / g])
	print("ALL win %d%% over %d games" % [100 * total_w / maxi(1, total_g), total_g])
	for ot in by_obj.keys():
		print("  goal %-8s win %d%% of %d" % [ot, 100 * int(by_obj[ot][1]) / int(by_obj[ot][0]), int(by_obj[ot][0])])
	var rk: Array = reasons.keys()
	rk.sort()
	print("  losses: ", ", ".join(rk.map(func(k): return "%s=%d" % [k, reasons[k]])))
	final_spc.sort()
	if not final_spc.is_empty():
		var q := func(f: float) -> float: return final_spc[clampi(int(f * final_spc.size()), 0, final_spc.size() - 1)]
		print("  final score/bubble on wins: p25 %.1f  p50 %.1f  p75 %.1f  p90 %.1f" % [q.call(0.25), q.call(0.5), q.call(0.75), q.call(0.9)])
	get_tree().quit()


## Unlimited moves: how many shots does the bot need? Reports shots per
## coloured bubble, grouped by colour count and objective.
func _measure(step: int, runs: int) -> void:
	var acc := {}
	for n in range(1, 301, step):
		var def := LevelGen.generate(n)
		var key := "%d colours %-8s" % [int(def["colors"]), str(def["objective"]["type"])]
		for r in runs:
			var res := _play(def, 200)
			if not res["won"]:
				continue
			if not acc.has(key):
				acc[key] = []
			(acc[key] as Array).append(float(res["shots"]) / maxf(1.0, float(res["colored"])))
	var keys: Array = acc.keys()
	keys.sort()
	for k in keys:
		var v: Array = acc[k]
		v.sort()
		print("%s n=%3d  shots/bubble p50 %.2f  p75 %.2f  p90 %.2f" % [k, v.size(), v[v.size() / 2], v[int(v.size() * 0.75)], v[int(v.size() * 0.9)]])
	get_tree().quit()


func _play(def: Dictionary, force_moves: int = -1) -> Dictionary:
	board.load_level(def)
	var moves := int(def["moves"]) if force_moves < 0 else force_moves
	var obj: Dictionary = def["objective"]
	var colored := board.count_colored()
	var score := 0
	var combo := 0
	var collected := 0
	var shots := 0
	while moves > 0:
		var col := board.pick_shot_color(rng)
		if col < 0:
			break
		var a := _choose_angle(col)
		var sim := board.simulate(launcher, Vector2.from_angle(a))
		moves -= 1
		shots += 1
		var cell: Vector2i = sim["cell"]
		if cell == Board.NO_HIT:
			combo = 0
			continue
		board.add_bubble(cell, col)
		var g := board.group_of(cell, col)
		if g.size() < 3:
			combo = 0
		else:
			combo += 1
			var destroy := {}
			for c in g:
				destroy[c] = true
			var chain := _chain(destroy)
			var popped := 0
			for c in destroy.keys():
				var b := board.remove(c)
				if b:
					if str(obj["type"]) == "collect" and b.color_idx == int(obj.get("color", -1)):
						collected += 1
					board.release(b)
					popped += 1
			var fl := board.find_floating()
			for c in fl:
				var b := board.remove(c)
				if str(obj["type"]) == "collect" and b.color_idx == int(obj.get("color", -1)):
					collected += 1
				board.release(b)
			var mult := mini(combo, 8)
			score += popped * 10 * mult + fl.size() * 20 * mult + chain * 100 + (fl.size() * 15 if fl.size() >= 6 else 0)
		if board.lowest_bottom() > board.danger_y:
			return {"won": false, "why": "danger", "shots": shots, "score": score, "raw": score, "colored": colored}
		if _met(obj, score, collected):
			var raw := score
			score += moves * GC.MOVE_BONUS
			return {"won": true, "shots": shots, "score": score, "raw": raw, "colored": colored}
	return {"won": _met(obj, score, collected), "why": "moves", "shots": shots, "score": score, "raw": score, "colored": colored}


func _met(obj: Dictionary, score: int, collected: int) -> bool:
	match str(obj["type"]):
		"clear":
			return board.count_colored() == 0
		"score":
			return score >= int(obj["target"]) or board.count_colored() == 0
		"collect":
			return collected >= int(obj["target"]) or board.count_colored() == 0
		"rescue":
			return board.count_stars() == 0
	return false


func _choose_angle(col: int) -> float:
	var scored: Array = []
	var a := deg_to_rad(-170.0)
	while a <= deg_to_rad(-10.0):
		var sim := board.simulate(launcher, Vector2.from_angle(a))
		var cell: Vector2i = sim["cell"]
		if cell != Board.NO_HIT:
			var sc := 0
			for nb in board.neighbors(cell):
				if board.grid.has(nb) and (board.grid[nb] as Bubble).color_idx == col:
					sc += 1 + board.group_of(nb, col).size()
			scored.append([sc, a])
		a += deg_to_rad(4.0)
	if scored.is_empty():
		return -PI / 2.0
	var pick: Array = scored[rng.randi() % scored.size()]
	if rng.randf() >= MISTAKE:
		for s in scored:
			if int(s[0]) > int(pick[0]):
				pick = s
	return float(pick[1]) + deg_to_rad(rng.randf_range(-JITTER_DEG, JITTER_DEG))


func _chain(destroy: Dictionary) -> int:
	var todo: Array = destroy.keys()
	var seen := {}
	var depth := 0
	while not todo.is_empty():
		var c: Vector2i = todo.pop_back()
		if seen.has(c):
			continue
		seen[c] = true
		var b: Bubble = board.grid.get(c)
		if b == null or b.color_idx < 0:
			continue
		var extra: Array[Vector2i] = []
		if b.sp == GC.Sp.BOMB:
			extra = board.cells_in_radius(c, GC.D * 1.15)
		elif b.sp == GC.Sp.LIGHTNING:
			extra = board.cells_in_row(c.y)
		else:
			continue
		depth += 1
		for e in extra:
			if not destroy.has(e):
				destroy[e] = true
				todo.append(e)
	return depth
