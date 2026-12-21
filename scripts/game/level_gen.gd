class_name LevelGen
extends RefCounted
## Deterministic generator for every level: the same number always yields
## the same board. Each level gets a formation, colour clustering, obstacles,
## an objective and a moves budget along a world-by-world difficulty curve.
## Balance constants below were tuned with tests/balance_sim.gd.
##
## Levels 1-300 are the hand-tuned campaign (calibrated per level, see
## data/level_needs.json). Levels 301-MAX_LEVEL are generated from the same
## formations at late-game difficulty, each chapter ramping up to its rescue
## finale. Each generated level was validated clearable by a headless bot
## (tests/calibrate_generated.gd): data/gen_levels.json holds its measured
## need and a recorded winning run (colour seed + aim angles) that
## tests/levels_test.gd replays.

const HAND_LEVELS := 300
const MAX_LEVEL := 2100
const PER_WORLD := 30
const GEN_PATH := "res://data/gen_levels.json"
const GEN_SLACK := 1.25 # generated budget = measured need x slack + spare
const GEN_SPARE := 2
static var _gen: Dictionary = {}
static var _gen_loaded := false
const PATTERN_COUNT := 12

# ---- balance (measured with tests/balance_sim.gd, "measure" mode) ----
## Shots a decent casual player needs per coloured bubble (75th percentile),
## by colour count and objective.
const NEED := {
	3: {"clear": 0.30, "score": 0.20, "collect": 0.25, "rescue": 0.25, "friend": 0.3},
	4: {"clear": 0.40, "score": 0.20, "collect": 0.28, "rescue": 0.25, "friend": 0.3},
	5: {"clear": 0.67, "score": 0.18, "collect": 0.30, "rescue": 0.36, "friend": 0.4},
	6: {"clear": 1.15, "score": 0.45, "collect": 0.42, "rescue": 0.82, "friend": 0.6},
}
const SLACK_EASY := 1.15 # formula fallback: budget multiplier at level 1
const SLACK_HARD := 0.62 # ...and at level 300
## Per-level calibration (tests/calibrate_levels.gd): budget = measured need x slack.
const NEEDS_PATH := "res://data/level_needs.json"
const CAL_SLACK_EASY := 2.0
const CAL_SLACK_HARD := 1.0
static var _needs: Dictionary = {}
static var _needs_loaded := false
const SPARE_EASY := 4.0 # free moves on top, level 1
const SPARE_HARD := 1.0 # ...and level 300
const STAR2_PER_BUBBLE := 24.0 # score per coloured bubble for 2 stars (~most wins)
const STAR3_PER_BUBBLE := 40.0 # ...and for 3 stars (~top 40% of the bot's wins)
const SCORE_TARGET_PER_BUBBLE := 20.0 # "score" objective target

## First-time tips, shown on the intro card of the level that introduces something.
const HINTS := {
	1: "Drag to aim, release to shoot. Match 3 or more!",
	2: "Bounce shots off the side walls to reach tricky spots.",
	3: "Tap the small bubble beside the launcher to swap your shot.",
	5: "Stuck? Tap a power bubble at the bottom to load a booster.",
	6: "New goal: reach the target score. Combos and big drops score the most!",
	8: "New goal: pop the colour shown at the top. Dropped bubbles count too.",
	10: "Boss level! Fewer spare moves, so plan every shot.",
	15: "Bubbles with a bomb inside explode when popped. Set off chain reactions!",
	16: "New goal: free every star bubble by popping or dropping it.",
	25: "Stone bubbles can't be matched. Drop them by clearing what holds them up.",
	35: "Lightning bubbles clear their whole row when popped.",
	40: "The moving barrier deflects shots. Time your shot!",
	60: "The ceiling drops every few shots. Clear fast!",
	130: "Two barriers now! Watch both before you shoot.",
}


static func world_of(level: int) -> int:
	return clampi((level - 1) / PER_WORLD, 0, MAX_LEVEL / PER_WORLD - 1)


static func is_generated(n: int) -> bool:
	return n > HAND_LEVELS


## Difficulty level a generated level borrows its parameters from: each
## chapter ramps from mid-game (~120) to late-game (~300), so no two
## neighbouring chapters feel the same and every chapter ends on a peak.
static func effective_level(n: int) -> int:
	if n <= HAND_LEVELS:
		return n
	var ch := (n - 1) / PER_WORLD
	var p := (n - 1) % PER_WORLD
	return mini(HAND_LEVELS, 120 + p * 5 + (ch % 4) * 10)


static func is_boss(n: int) -> bool:
	return n % 10 == 0


static func clear_needs_cache() -> void:
	_needs = {}
	_needs_loaded = false
	_gen = {}
	_gen_loaded = false


## Calibration of a generated level: {v (variant), need, seed, proof}.
static func gen_cal(n: int) -> Dictionary:
	if not _gen_loaded:
		_gen_loaded = true
		if FileAccess.file_exists(GEN_PATH):
			var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(GEN_PATH))
			if parsed is Dictionary:
				_gen = parsed
	return _gen.get(str(n), {})


static func _cal(n: int) -> Dictionary:
	if not _needs_loaded:
		_needs_loaded = true
		if FileAccess.file_exists(NEEDS_PATH):
			var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(NEEDS_PATH))
			if parsed is Dictionary:
				_needs = parsed
	return _needs.get(str(n), {})


## Difficulty curve the calibrator aims for: shots a casual player needs.
static func target_need(n: int, objective: String) -> float:
	var prog := clampf((n - 1) / 299.0, 0.0, 1.0)
	var t := lerpf(14.0, 48.0, prog) if objective == "clear" else lerpf(8.0, 30.0, prog)
	if is_boss(n):
		t *= 1.25
	return t


## uncalibrated=true ignores level_needs.json (used by the calibrator, which
## also picks the seed variant whose measured difficulty best fits the curve).
static func generate(n: int, uncalibrated: bool = false, variant: int = -1) -> Dictionary:
	n = clampi(n, 1, MAX_LEVEL)
	var gen := is_generated(n)
	var cal: Dictionary = {} if uncalibrated or gen else _cal(n)
	var gcal: Dictionary = gen_cal(n) if gen and not uncalibrated else {}
	if variant < 0:
		variant = int(cal.get("variant", gcal.get("v", 0)))
	var rng := RandomNumberGenerator.new()
	rng.seed = n * 7919 + 104729 + variant * 15485863
	# e: difficulty level the parameters come from (= n for the hand levels)
	var e := effective_level(n)
	var prog := clampf((e - 1) / 299.0, 0.0, 1.0)
	var boss := is_boss(n)
	# sawtooth within each block of ten: ramps up to the boss, then a breather
	var wave := float((n - 1) % 10) / 9.0

	var colors := 3
	if e > 6:
		colors = 4
	if e > 30:
		colors = 5
	if e > 150:
		colors = 6

	var two_barriers := e >= 130 and n % 2 == 0
	var rows := clampi(4 + e / 14, 4, 9)
	if boss:
		rows = mini(rows + 1, 10)
	if two_barriers:
		rows = mini(rows, 7) # leave room for both lanes
	if colors == 6:
		# 6-colour boards stay compact; "clear the board" ones (not n%6 in 0,2,4) even more
		rows = mini(rows, 6 if boss else 8)
	# formations unlock gradually: full rows first, then more shapes
	var pattern := 0
	if n > 3:
		pattern = rng.randi_range(0, mini(PATTERN_COUNT - 1, 1 + e / 8))
	var cluster := lerpf(0.62, 0.30, prog) - (0.06 if boss else 0.0) + (0.06 if n % 10 == 1 else 0.0)
	if colors == 6:
		cluster = maxf(cluster, 0.42) # six colours already make groups rare

	# ---- shape
	var cells := {} # Vector2i -> colour (-1 = stone)
	for r in rows:
		for c in GC.row_cols(r):
			if _mask(pattern, c, r, rows, rng):
				cells[Vector2i(c, r)] = 0
	_ensure_anchor(cells)
	_prune(cells)
	if cells.size() < 14:
		cells.clear()
		for r in rows:
			for c in GC.row_cols(r):
				cells[Vector2i(c, r)] = 0
	var keys: Array[Vector2i] = []
	for k in cells.keys():
		keys.append(k)
	keys.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.y < b.y or (a.y == b.y and a.x < b.x))

	# ---- clustered colouring in reading order
	for k in keys:
		var prev: Array[int] = []
		for nb in GC.neighbor_cells(k):
			if cells.has(nb) and (nb.y < k.y or (nb.y == k.y and nb.x < k.x)):
				prev.append(int(cells[nb]))
		var col := rng.randi() % colors
		if not prev.is_empty() and rng.randf() < cluster:
			col = prev[rng.randi() % prev.size()]
		cells[k] = col

	# ---- specials and obstacles (never in the anchor row, so stones can drop)
	var sp := {}
	var inner: Array[Vector2i] = []
	for k in keys:
		if k.y >= 1:
			inner.append(k)
	_shuffle(inner, rng)
	var stones := mini(2 + (e - 25) / 18, 12) if e >= 25 else 0
	var bombs := mini(1 + (e - 15) / 50, 4) if e >= 15 else 0
	var bolts := mini(1 + (e - 35) / 70, 3) if e >= 35 else 0
	if gen:
		stones = mini(stones, 6) # generated boards keep stones moderate
	var idx := 0
	var budget := maxi(0, inner.size() - 8)
	for i in stones:
		if idx < budget:
			cells[inner[idx]] = -1
			sp[inner[idx]] = GC.Sp.STONE
			idx += 1
	for i in bombs:
		if idx < budget:
			sp[inner[idx]] = GC.Sp.BOMB
			idx += 1
	for i in bolts:
		if idx < budget:
			sp[inner[idx]] = GC.Sp.LIGHTNING
			idx += 1

	# ---- the chapter's trapped friend: a caged bubble held in the middle of
	# each chapter finale, well wrapped in bubbles. It can't be matched; clear
	# what holds it up to drop it (a blast frees it too).
	# A separate RNG so the hand levels' other choices stay exactly as tuned.
	var friend := {}
	if n % PER_WORLD == 0:
		var frng := RandomNumberGenerator.new()
		frng.seed = n * 31337 + 7
		var low: Array[Vector2i] = []
		var deepest := 0
		for k in keys:
			if k.y >= 1 and int(cells[k]) >= 0 and not sp.has(k):
				deepest = maxi(deepest, k.y)
		var lo := maxi(1, deepest / 2)
		var hi := maxi(lo, deepest - 1)
		var best_nb := -1
		for k in keys:
			if k.y < lo or k.y > hi or int(cells[k]) < 0 or sp.has(k):
				continue
			var nb := 0
			for x in GC.neighbor_cells(k):
				if cells.has(x):
					nb += 1
			if nb > best_nb:
				best_nb = nb
				low.clear()
			if nb == best_nb:
				low.append(k)
		if not low.is_empty():
			var at: Vector2i = low[frng.randi_range(0, low.size() - 1)]
			cells[at] = -1
			sp[at] = GC.Sp.CAGE
			var ch := (n - 1) / PER_WORLD
			friend = Story.friend(ch)
			friend["chapter"] = ch

	# ---- objective
	var obj := {"type": "clear"}
	if not friend.is_empty() and gen:
		obj = {"type": "friend", "target": 1}
	elif colors == 6 and not boss:
		# clearing a whole 6-colour board takes too long; rotate the other goals
		obj = {"type": ["score", "collect", "rescue"][n % 3]}
	elif n > 3 and not boss:
		match n % 6:
			0:
				obj = {"type": "score"}
			2:
				if n >= 8:
					obj = {"type": "collect"}
			4:
				if n >= 16:
					obj = {"type": "rescue"}
	var star := {}
	var colored := 0
	var per_color: Array[int] = [0, 0, 0, 0, 0, 0]
	for k in keys:
		var col: int = cells[k]
		if col >= 0:
			colored += 1
			per_color[col] += 1
	match str(obj["type"]):
		"collect":
			var best := 0
			for i in colors:
				if per_color[i] > per_color[best]:
					best = i
			obj["color"] = best
			obj["target"] = clampi(roundi(per_color[best] * 0.75), 4, per_color[best])
		"rescue":
			var cand: Array[Vector2i] = []
			for k in keys:
				if int(cells[k]) >= 0 and not sp.has(k) and k.y >= 1:
					cand.append(k)
			cand.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.y > b.y)
			var want := clampi(3 + e / 60, 3, 7)
			var pool := cand.slice(0, maxi(want * 3, 1))
			_shuffle(pool, rng)
			for k in pool:
				if star.size() >= want:
					break
				star[k] = true
			obj["target"] = star.size()
			if star.is_empty():
				obj = {"type": "clear"}
		"score":
			obj["target"] = maxi(300, roundi(colored * SCORE_TARGET_PER_BUBBLE / 50.0) * 50)

	# ---- obstacles that move
	var blockers: Array = []
	if e >= 40:
		blockers.append({"lane": 0, "width": clampf(210.0 - e * 0.25, 140.0, 210.0),
				"speed": 0.7 + prog * 1.0, "phase": rng.randf() * TAU})
	if two_barriers:
		blockers.append({"lane": 1, "width": 150.0, "speed": 0.9 + prog, "phase": rng.randf() * TAU})
	var drop_every := 0
	if e >= 60 and (n % 3 == 0 or boss):
		drop_every = clampi(9 - (e - 60) / 50, 5, 9)

	# ---- moves budget along the curve
	var need: float = (NEED[colors] as Dictionary)[str(obj["type"])]
	var slack := lerpf(SLACK_EASY, SLACK_HARD, prog) - wave * 0.08
	var spare := lerpf(SPARE_EASY, SPARE_HARD, prog)
	if boss:
		spare -= 1.0
	if n % 10 == 1 and n > 1:
		spare += 2.0 # breather after a boss
	var moves := ceili(colored * need * slack + spare)
	var measured := int(cal.get("need", -1))
	if measured > 0:
		var k := lerpf(CAL_SLACK_EASY, CAL_SLACK_HARD, prog) - wave * 0.05
		moves = ceili(measured * k + lerpf(6.0, 1.0, prog)) # flat breathing room for new players
	var gneed := int(gcal.get("need", -1))
	if gen and gneed > 0:
		moves = ceili(gneed * GEN_SLACK) + GEN_SPARE
	moves += stones / 3 + blockers.size() * 2 + (2 if drop_every > 0 else 0)
	moves = clampi(moves, 10, 75)

	var stars_t := [0, roundi(colored * STAR2_PER_BUBBLE), roundi(colored * STAR3_PER_BUBBLE)]
	if str(obj["type"]) == "score":
		var t := int(obj["target"])
		stars_t = [0, roundi(t * 1.25), roundi(t * 1.6)]

	var out_cells: Array = []
	for k in keys:
		out_cells.append([k.x, k.y, int(cells[k]), int(sp.get(k, GC.Sp.NONE)), star.has(k)])
	var out := {
		"level": n,
		"variant": variant,
		"world": world_of(n),
		"boss": boss,
		"pattern": pattern,
		"colors": colors,
		"moves": moves,
		"objective": obj,
		"cells": out_cells,
		"stars": stars_t,
		"blockers": blockers,
		"drop_every": drop_every,
		"hint": str(HINTS.get(n, "")),
		"generated": gen,
		"chapter": (n - 1) / PER_WORLD,
	}
	if not friend.is_empty():
		out["friend"] = friend
	return out


## Formation shapes. x is the horizontal position in bubble widths (odd rows
## sit half a bubble right), so shapes stay symmetric on the offset grid.
static func _mask(p: int, c: int, r: int, rows: int, rng: RandomNumberGenerator) -> bool:
	var x := c + (0.5 if (r & 1) == 1 else 0.0)
	var mid := (GC.COLS - 1) * 0.5
	var dx := absf(x - mid)
	var rr := float(r)
	var h := float(rows)
	match p:
		0: # full block
			return true
		1: # funnel
			return dx <= mid + 0.6 - rr * 0.55
		2: # diamond
			return r == 0 or dx <= maxf(1.2, mid + 0.6 - absf(rr - h * 0.45) * 1.25)
		3: # columns
			return r < 2 or c % 3 != 1
		4: # sieve
			return r == 0 or (c + r) % 4 != 0
		5: # snake channel
			return r < 2 or absf(x - (mid + 3.5 * sin(rr * 0.9))) > 1.3
		6: # twin towers
			return r < 2 or absf(x - 2.5) < 2.1 or absf(x - 7.5) < 2.1
		7: # ring
			var d := Vector2(x - mid, (rr - h * 0.5) * 0.9).length()
			return r == 0 or (d < h * 0.62 and d > h * 0.22)
		8: # arch
			return r < 2 or dx > 2.6
		9: # scattered
			return r == 0 or rng.randf() < 0.78
		10: # hourglass
			return dx <= 1.6 + absf(rr - h * 0.5) * 1.1
		11: # staircase
			return r < 1 or x <= GC.COLS - 1.0 - rr * 0.75
	return true


static func _ensure_anchor(cells: Dictionary) -> void:
	for k in cells.keys():
		if k.y == 0:
			return
	for c in GC.row_cols(0):
		cells[Vector2i(c, 0)] = 0


## Removes cells not connected to the ceiling (they would just fall at start).
static func _prune(cells: Dictionary) -> void:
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
	for k in cells.keys():
		if not seen.has(k):
			cells.erase(k)


static func _shuffle(arr: Array, rng: RandomNumberGenerator) -> void:
	for i in range(arr.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var t: Variant = arr[i]
		arr[i] = arr[j]
		arr[j] = t


static func objective_text(def: Dictionary) -> String:
	var o: Dictionary = def["objective"]
	match str(o["type"]):
		"clear":
			if def.has("friend"):
				return "Clear the board to free %s" % str(def["friend"]["name"])
			return "Clear all the bubbles"
		"score":
			return "Score %d points" % int(o["target"])
		"collect":
			return "Pop %d %s bubbles" % [int(o["target"]), GC.COLOR_NAMES[int(o["color"])]]
		"rescue":
			return "Free all %d stars" % int(o["target"])
		"friend":
			var f: Dictionary = def.get("friend", {})
			return "Drop the cage to free %s" % str(f.get("name", "your friend"))
	return ""
