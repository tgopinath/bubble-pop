class_name OnlineSim
extends RefCounted
## The deterministic rules engine behind online play. Every phone in a room
## runs one of these on the same seed and feeds it the same moves, so every
## board stays identical without sending the board around:
##
##   move = {a: aim angle index (LevelCheck.Q steps per degree), c: colour fired,
##           sw: swapped first, skip: turn timed out / player left}
##
## Why the live game (game.gd) can't be replayed as is: its projectile flies
## frame by frame (so where it lands depends on the frame rate), the board's
## position depends on the screen size, and the colour RNG is shared with the
## screen shake. Here a shot is resolved with Board.simulate on a board laid
## out at fixed coordinates (the 720x1280 design frame, like LevelCheck), the
## angle is quantised, the colour RNG is used for nothing else, and colour
## picks walk the board in sorted cell order (not dictionary order), so a board
## restored from a snapshot continues exactly like a replayed one.
##
## Float maths (sin/cos in the angle) could in theory differ by one bit between
## CPUs or browsers, so each move also carries the board hash after it and the
## mover writes a full snapshot: a phone whose hash disagrees adopts the
## snapshot instead of drifting (see OnlineRoom).
##
## Scoring follows game.gd: popped x10 and dropped x20 times the combo (max x8),
## +100 per chain step, +15 per dropped bubble on drops of 6+, +50 for a bank
## shot that pops something, and CLEAR_BONUS for the shot that clears the board.

const LAUNCHER := Vector2(360, 1070)
const Q := LevelCheck.Q
const ANGLE_MIN := 160 # -172 degrees
const ANGLE_MAX := 3440 # -8 degrees
const CLEAR_BONUS := 500
## Board laid out like LevelCheck.make_board (danger line at 970).
const ORIGIN := Vector2(8.0, 176.0)
const DANGER_Y := 970.0
const KILL_Y := 1130.0
const B64 := "0123456789abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ-_"

var board: Board
var rng := RandomNumberGenerator.new()
var seed_value := 0
var players := 2 # turn battle: seats taking turns; race: 1
var shots := 15 # shots per player
var queue: Array = [0, 0] # [current, next] colour
var scores: Array = []
var combos: Array = []
var used: Array = [] # shots used per seat
var seq := 0 # moves applied
var turn := 0 # seat whose turn it is
var over := false
var end_reason := "" # cleared | overflow | shots
var cleared_by := -1
var level := 0
var animate := false # true in the game scene: floating bubbles fall instead of vanishing


## The level layout for a seed: a hand level (12-150, never a cage finale),
## shared with "Play with friends" so every board is a proven one.
static func board_def(s: int) -> Dictionary:
	var lv := Party.board_for_seed(s)
	var d := LevelGen.generate(lv)
	d["level"] = lv
	d["objective"] = {"type": "party"}
	d["blockers"] = []
	d["drop_every"] = 0
	d["hint"] = ""
	d.erase("friend")
	return d


## A Board at the fixed design coordinates, under `parent`.
static func make_board(parent: Node) -> Board:
	var b := Board.new()
	parent.add_child(b)
	b.setup(ORIGIN.x, ORIGIN.y, DANGER_Y, KILL_Y)
	return b


## Starts a match on `b` (already set up, e.g. by make_board).
func start(b: Board, s: int, seats: int, shot_count: int) -> void:
	board = b
	seed_value = s
	players = maxi(1, seats)
	shots = shot_count
	var d := board_def(s)
	level = int(d["level"])
	board.load_level(d)
	rng.seed = s * 7919 + 13
	scores.clear()
	combos.clear()
	used.clear()
	for i in players:
		scores.append(0)
		combos.append(0)
		used.append(0)
	seq = 0
	turn = 0
	over = false
	end_reason = ""
	cleared_by = -1
	queue = [_pick(), 0]
	queue[1] = _pick()


func total_shots() -> int:
	return players * shots


## Angle index for an aim in radians (clamped like the game's aim).
static func angle_index(rad: float) -> int:
	return clampi(roundi((rad_to_deg(rad) + 180.0) * Q), ANGLE_MIN, ANGLE_MAX)


static func angle_dir(ai: int) -> Vector2:
	return Vector2.from_angle(deg_to_rad(ai / Q - 180.0))


## Where a shot at angle index `ai` goes from the current board: {points, cell, bounced}.
func preview(ai: int) -> Dictionary:
	var sim := board.simulate(LAUNCHER, angle_dir(clampi(ai, ANGLE_MIN, ANGLE_MAX)))
	sim["bounced"] = (sim["points"] as PackedVector2Array).size() > 2
	return sim


## The move this phone would send for a shot (swap first if `swap`).
func make_move(ai: int, swap: bool = false) -> Dictionary:
	return {"a": clampi(ai, ANGLE_MIN, ANGLE_MAX), "c": int(queue[1] if swap else queue[0]), "sw": swap}


## Applies one move for the seat whose turn it is. Returns what happened:
## {ok, seat, skip, gained, popped: [[cell, colour, sp]], dropped: [...], cell, points, bounced, colour_ok}.
## `colour_ok` is false if the move's colour isn't what this engine expected
## (the move's colour is used anyway: the mover's phone is the authority).
func apply(move: Dictionary) -> Dictionary:
	var seat := turn
	var res := {"ok": false, "seat": seat, "skip": false, "gained": 0, "popped": [], "dropped": [],
			"cell": Board.NO_HIT, "points": PackedVector2Array(), "bounced": false, "colour_ok": true}
	if over:
		return res
	res["ok"] = true
	if bool(move.get("skip", false)):
		res["skip"] = true
		combos[seat] = 0
	else:
		if bool(move.get("sw", false)):
			queue = [queue[1], queue[0]]
		var col := int(move.get("c", queue[0]))
		res["colour_ok"] = col == int(queue[0])
		queue.pop_front()
		queue.append(_pick())
		var sim := preview(int(move.get("a", 1800)))
		res["points"] = sim["points"]
		res["bounced"] = sim["bounced"]
		var cell: Vector2i = sim["cell"]
		res["cell"] = cell
		if cell == Board.NO_HIT or board.grid.has(cell) or col < 0:
			combos[seat] = 0
		else:
			board.add_bubble(cell, col)
			_resolve(seat, cell, col, bool(sim["bounced"]), res)
		_validate_queue()
	used[seat] = int(used[seat]) + 1
	seq += 1
	if board.count_colored() == 0:
		over = true
		end_reason = "cleared"
		cleared_by = seat
		if not res["skip"]:
			scores[seat] = int(scores[seat]) + CLEAR_BONUS
			res["gained"] = int(res["gained"]) + CLEAR_BONUS
	elif board.lowest_bottom() > board.danger_y:
		over = true
		end_reason = "overflow"
	elif seq >= total_shots():
		over = true
		end_reason = "shots"
	turn = seq % players
	return res


func _resolve(seat: int, cell: Vector2i, col: int, bounced: bool, res: Dictionary) -> void:
	var g := board.group_of(cell, col)
	if g.size() < 3:
		combos[seat] = 0
		return
	combos[seat] = int(combos[seat]) + 1
	var destroy := {}
	for c in g:
		destroy[c] = true
	var chain := LevelCheck._chain(board, destroy)
	var cells: Array = destroy.keys()
	cells.sort()
	var popped := 0
	for c in cells:
		var b := board.remove(c)
		if b == null:
			continue
		(res["popped"] as Array).append([c, b.color_idx, b.sp])
		board.release(b)
		popped += 1
	var fl := board.find_floating()
	fl.sort()
	for c in fl:
		var b: Bubble = board.grid[c]
		(res["dropped"] as Array).append([c, b.color_idx, b.sp])
	if animate:
		board.drop(fl)
	else:
		for c in fl:
			board.release(board.remove(c))
	var mult := mini(int(combos[seat]), 8)
	var gained := popped * 10 * mult + fl.size() * 20 * mult + chain * 100
	if fl.size() >= 6:
		gained += fl.size() * 15
	if bounced:
		gained += 50
	scores[seat] = int(scores[seat]) + gained
	res["gained"] = gained


## Weighted colour pick like Board.pick_shot_color, but walking the cells in
## sorted order so the result depends only on what is on the board.
func _pick() -> int:
	var keys: Array = board.grid.keys()
	keys.sort()
	var w := {}
	var order: Array = []
	for c in keys:
		var b: Bubble = board.grid[c]
		if b.color_idx < 0:
			continue
		var exposed := false
		for n in board.neighbors(c):
			if not board.grid.has(n):
				exposed = true
				break
		if not w.has(b.color_idx):
			order.append(b.color_idx)
			w[b.color_idx] = 0.0
		w[b.color_idx] = float(w[b.color_idx]) + (1.0 if exposed else 0.15)
	if order.is_empty():
		return 0 # board cleared: the colour no longer matters
	order.sort()
	var total := 0.0
	for k in order:
		total += float(w[k])
	var r := rng.randf() * total
	for k in order:
		r -= float(w[k])
		if r <= 0.0:
			return int(k)
	return int(order.back())


## Queued colours that are gone from the board are replaced (as in game.gd).
func _validate_queue() -> void:
	var present := board.colors_present()
	if present.is_empty():
		return
	for i in queue.size():
		if not present.has(int(queue[i])):
			queue[i] = _pick()


# ---------------------------------------------------------------- hashing & snapshots

## Board contents only, sorted: "col.row.colour.sp.star;" (used by the hash and the tests).
func board_key() -> String:
	var keys: Array = board.grid.keys()
	keys.sort()
	var parts := PackedStringArray()
	for c in keys:
		var b: Bubble = board.grid[c]
		parts.append("%d.%d.%d.%d.%d" % [c.x, c.y, b.color_idx, b.sp, 1 if b.star else 0])
	return ";".join(parts)


## Short fingerprint of everything that decides the rest of the match.
func state_hash() -> String:
	var s := "%s|%s|%s|%s|%s|%d|%d|%s" % [board_key(), str(scores), str(combos), str(used), str(queue), seq, turn, str(rng.state)]
	return s.md5_text().substr(0, 12)


## Board as 4 characters per bubble (column, row, colour+1, special + 8 x star).
func encode_board() -> String:
	var keys: Array = board.grid.keys()
	keys.sort()
	var out := ""
	for c in keys:
		var b: Bubble = board.grid[c]
		out += B64[c.x] + B64[mini(c.y, 63)] + B64[b.color_idx + 1] + B64[b.sp + (8 if b.star else 0)]
	return out


## Full state, for the mover to write next to each move (reconnects and repair).
func snapshot() -> Dictionary:
	var s := PackedStringArray()
	for arr in [scores, combos, used, queue]:
		var parts := PackedStringArray()
		for x in arr:
			parts.append(str(x))
		s.append(",".join(parts))
	s.append(str(seq))
	s.append(str(rng.state))
	s.append("%d,%s,%d" % [1 if over else 0, end_reason, cleared_by])
	return {"n": seq, "b": encode_board(), "s": "|".join(s), "h": state_hash()}


## Puts this engine in the state of a snapshot. Returns false if it's damaged.
func restore(snap: Dictionary) -> bool:
	var parts := str(snap.get("s", "")).split("|")
	var b := str(snap.get("b", ""))
	if parts.size() != 7 or b.length() % 4 != 0:
		return false
	var arrs: Array = []
	for i in 4:
		var a: Array = []
		for x in parts[i].split(",", false):
			a.append(int(x))
		arrs.append(a)
	if (arrs[0] as Array).size() != players or (arrs[3] as Array).size() != 2:
		return false
	board.clear_all()
	for i in range(0, b.length(), 4):
		var col := B64.find(b[i])
		var row := B64.find(b[i + 1])
		var k := B64.find(b[i + 2]) - 1
		var spx := B64.find(b[i + 3])
		if col < 0 or row < 0 or k < -1 or spx < 0:
			return false
		board.add_bubble(Vector2i(col, row), k, spx % 8, spx >= 8)
	board.queue_redraw()
	scores = arrs[0]
	combos = arrs[1]
	used = arrs[2]
	queue = arrs[3]
	seq = int(parts[4])
	rng.state = int(parts[5])
	var e := parts[6].split(",")
	over = e.size() == 3 and e[0] == "1"
	end_reason = e[1] if e.size() == 3 else ""
	cleared_by = int(e[2]) if e.size() == 3 else -1
	turn = seq % players
	return true


# ---------------------------------------------------------------- results

## Seats ranked best first: [{seat, score, rank}]; equal scores share a rank.
func ranking() -> Array:
	var rows: Array = []
	for i in players:
		rows.append({"seat": i, "score": int(scores[i])})
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a["score"]) > int(b["score"]) or (int(a["score"]) == int(b["score"]) and int(a["seat"]) < int(b["seat"])))
	for k in rows.size():
		rows[k]["rank"] = rows[k - 1]["rank"] if k > 0 and int(rows[k - 1]["score"]) == int(rows[k]["score"]) else k + 1
	return rows


## A simple aiming bot (tests and the end-to-end run): best-looking angle for
## the current colour, using LevelCheck's fast tracer.
func bot_angle(rng_bot: RandomNumberGenerator = null) -> int:
	var centers := {}
	for c in board.grid.keys():
		centers[c] = board.cell_pos(c)
	var col := int(queue[0])
	var best := 1800
	var best_sc := -1
	var a := -170.0
	while a <= -10.0:
		var cell := LevelCheck.fast_cell(board, centers, LAUNCHER, Vector2.from_angle(deg_to_rad(a)))
		if cell != Board.NO_HIT:
			var sc := 0
			for nb in board.neighbors(cell):
				if board.grid.has(nb) and (board.grid[nb] as Bubble).color_idx == col:
					sc += 1 + board.group_of(nb, col).size()
			if rng_bot:
				sc = sc * 4 + rng_bot.randi() % 3
			if sc > best_sc:
				best_sc = sc
				best = roundi((a + 180.0) * Q)
		a += 3.0
	return clampi(best, ANGLE_MIN, ANGLE_MAX)
