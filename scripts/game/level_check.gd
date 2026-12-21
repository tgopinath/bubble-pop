class_name LevelCheck
extends RefCounted
## Headless level solver/checker, shared by the generated-level calibrator
## (tests/calibrate_generated.gd) and the level test (tests/levels_test.gd).
##
## play() runs a level on a real Board with the game's matching, chain,
## dropping and ceiling-drop rules (moving barriers aren't modelled; their
## lanes are paid for with extra moves, as for the hand levels). Shot colours
## come from a seeded RNG through Board.pick_shot_color, exactly like the
## game, so a run is reproducible from (colour seed, aim angles).
##
## Bot: scores every aim angle by the group it would complete and picks the
## best, except with `mistake` chance it takes a random playable angle; it
## aims with a little jitter. Angles are quantised so a recorded run replays
## bit-for-bit (see encode/decode).

const LAUNCHER := Vector2(360, 1070)
const Q := 20.0 # angle steps per degree in a recorded run
const ALPHABET := "0123456789abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ-_"


## Board laid out like the game on a 720x1280 screen (danger line at 970).
static func make_board(parent: Node) -> Board:
	var b := Board.new()
	parent.add_child(b)
	b.setup(8.0, 176.0, 970.0, 1130.0)
	return b


## Plays def. With replay = null the bot chooses angles (aim_rng drives its
## mistakes and jitter); otherwise the recorded angle indices are replayed.
## Returns {won, why, shots, score, angles (PackedInt32Array)}.
static func play(board: Board, def: Dictionary, color_seed: int, max_shots: int,
		aim_rng: RandomNumberGenerator = null, mistake: float = 0.3, replay: Variant = null) -> Dictionary:
	board.load_level(def)
	var crng := RandomNumberGenerator.new()
	crng.seed = color_seed
	var obj: Dictionary = def["objective"]
	var drop_every := int(def.get("drop_every", 0))
	var drop_counter := drop_every
	var score := 0
	var combo := 0
	var collected := 0
	var shots := 0
	var angles := PackedInt32Array()
	var rep: PackedInt32Array = replay if replay is PackedInt32Array else PackedInt32Array()
	while shots < max_shots:
		if replay != null and shots >= rep.size():
			break
		var col := board.pick_shot_color(crng)
		if col < 0:
			break
		var ai: int
		if replay != null:
			ai = rep[shots]
		else:
			ai = _choose(board, col, aim_rng, mistake)
		angles.append(ai)
		shots += 1
		var sim := board.simulate(LAUNCHER, Vector2.from_angle(deg_to_rad(ai / Q - 180.0)))
		var cell: Vector2i = sim["cell"]
		if cell == Board.NO_HIT or board.grid.has(cell):
			combo = 0
		else:
			board.add_bubble(cell, col)
			var g := board.group_of(cell, col)
			if g.size() < 3:
				combo = 0
			else:
				combo += 1
				var destroy := {}
				for c in g:
					destroy[c] = true
				var chain := _chain(board, destroy)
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
		if drop_every > 0 and board.count_colored() > 0:
			drop_counter -= 1
			if drop_counter <= 0:
				drop_counter = drop_every
				board.top_y += GC.ROW_H # same as Board.lower(), without the animation
		if met(board, obj, score, collected):
			return {"won": true, "why": "", "shots": shots, "score": score, "angles": angles}
		if board.lowest_bottom() > board.danger_y:
			return {"won": false, "why": "danger", "shots": shots, "score": score, "angles": angles}
	return {"won": met(board, obj, score, collected), "why": "moves", "shots": shots, "score": score, "angles": angles}


## The game's win rule for each goal (game.gd _objective_met).
static func met(board: Board, obj: Dictionary, score: int, collected: int) -> bool:
	match str(obj["type"]):
		"clear":
			return board.count_colored() == 0
		"score":
			return score >= int(obj["target"]) or board.count_colored() == 0
		"collect":
			return collected >= int(obj["target"]) or board.count_colored() == 0
		"rescue":
			return board.count_stars() == 0
		"friend":
			return board.count_cages() == 0 or board.count_colored() == 0
	return false


static func _choose(board: Board, col: int, rng: RandomNumberGenerator, mistake: float) -> int:
	var scored: Array = []
	var a := -170.0
	var centers := {}
	for c in board.grid.keys():
		centers[c] = board.cell_pos(c)
	while a <= -10.0:
		var cell := fast_cell(board, centers, LAUNCHER, Vector2.from_angle(deg_to_rad(a)))
		if cell != Board.NO_HIT:
			var sc := 0
			for nb in board.neighbors(cell):
				if board.grid.has(nb) and (board.grid[nb] as Bubble).color_idx == col:
					sc += 1 + board.group_of(nb, col).size()
			# a bot that knows the goal: aim near the cage on rescue levels
			for nb in board.neighbors(cell):
				if board.grid.has(nb) and (board.grid[nb] as Bubble).sp == GC.Sp.CAGE:
					sc += 1
			scored.append([sc, a])
		a += 4.0
	if scored.is_empty():
		return roundi((90.0) * Q)
	var pick: Array = scored[rng.randi() % scored.size()]
	if rng.randf() >= mistake:
		for s in scored:
			if int(s[0]) > int(pick[0]):
				pick = s
	var deg := clampf(float(pick[1]) + rng.randf_range(-2.5, 2.5), -172.0, -8.0)
	return roundi((deg + 180.0) * Q)


## Where a shot would land, traced analytically (ray against wall bounces,
## the ceiling and a HIT_DIST circle round each bubble) instead of in 10 px
## steps: about 50x faster, for the bot's angle search only. The shot itself
## always uses Board.simulate, so recorded runs follow the game's physics.
static func fast_cell(board: Board, centers: Dictionary, start: Vector2, dir: Vector2) -> Vector2i:
	var p := start
	var d := dir.normalized()
	var left := board.origin_x + GC.R
	var right := board.origin_x + board.width - GC.R
	var ceil_y := board.top_y + GC.R
	var r2 := GC.HIT_DIST * GC.HIT_DIST
	for bounce in 9:
		var tw := INF
		if d.x < -0.0001:
			tw = (left - p.x) / d.x
		elif d.x > 0.0001:
			tw = (right - p.x) / d.x
		var t := INF
		if d.y < 0.0:
			t = (ceil_y - p.y) / d.y
		for c in centers.keys():
			var f: Vector2 = p - (centers[c] as Vector2)
			var b := f.dot(d)
			if b > 0.0:
				continue
			var cc := f.dot(f) - r2
			var disc := b * b - cc
			if disc < 0.0:
				continue
			var hit := maxf(0.0, -b - sqrt(disc))
			if hit < t:
				t = hit
		if t <= tw:
			return board.snap_cell(p + d * t)
		p += d * tw
		d.x = -d.x
	return Board.NO_HIT


static func _chain(board: Board, destroy: Dictionary) -> int:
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


## Two characters per angle (0-4095).
static func encode(angles: PackedInt32Array) -> String:
	var s := ""
	for v in angles:
		var x := clampi(v, 0, 4095)
		s += ALPHABET[x / 64] + ALPHABET[x % 64]
	return s


static func decode(s: String) -> PackedInt32Array:
	var out := PackedInt32Array()
	for i in range(0, s.length() - 1, 2):
		out.append(ALPHABET.find(s[i]) * 64 + ALPHABET.find(s[i + 1]))
	return out
