class_name Party
extends RefCounted
## "Play with friends": 2-4 players pass one phone. Everyone plays the SAME
## board (same layout, same first shots, from one seed) with the same number of
## shots, one after another; the highest score wins. No server, no boosters,
## no coins: a pure skill contest that is fair to whoever goes first or last.
##
## Pure logic (no nodes) so it is easy to test. The match being played lives in
## the static `Party.current` while the game scene reloads between turns.

const MIN_PLAYERS := 2
const MAX_PLAYERS := 4
const SHOT_OPTIONS := [10, 15, 20]
const DEFAULT_SHOTS := 15
## Player colours (picked so they are distinct from each other on the navy UI).
const COLORS := [
	Color(1.0, 0.33, 0.56), # pink
	Color(0.25, 0.63, 1.0), # sky
	Color(1.0, 0.72, 0.15), # amber
	Color(0.22, 0.84, 0.50), # mint
	Color(0.66, 0.42, 1.0), # violet
	Color(0.2, 0.86, 0.9), # teal
]
const COLOR_NAMES := ["Pink", "Sky", "Amber", "Mint", "Violet", "Teal"]
## Boards come from the hand-made levels: big enough to be interesting, before
## the moving barriers / dropping ceiling, and never a chapter finale (cage).
const POOL_FIRST := 12
const POOL_LAST := 150

static var current: Party = null

var players: Array = [] # [{name: String, color: int}]
var shots := DEFAULT_SHOTS
var board_seed := 0
var level := POOL_FIRST # which level's layout everybody plays
var start := 0 # index of the player who goes first this match
var turn := 0 # how many turns have been played (0 .. players.size())
var results: Array = [] # [{player: int, score: int, shots_used: int, cleared: bool}] in play order
var recorded := false # winner already written to the leaderboards


## Starts a match. `names` and `colors` are parallel arrays.
static func create(names: Array, colors: Array, shot_count: int = DEFAULT_SHOTS, match_seed: int = -1, first: int = 0) -> Party:
	var p := Party.new()
	for i in names.size():
		p.players.append({"name": str(names[i]), "color": int(colors[i]) if i < colors.size() else i})
	p.shots = shot_count if SHOT_OPTIONS.has(shot_count) else DEFAULT_SHOTS
	if match_seed < 0:
		match_seed = randi() % 1000000
	p.board_seed = match_seed
	p.level = board_for_seed(match_seed)
	p.start = posmod(first, maxi(1, names.size()))
	return p


## Checks a lineup before starting. Returns "" or the reason it can't start.
static func validate(names: Array, colors: Array) -> String:
	if names.size() < MIN_PLAYERS or names.size() > MAX_PLAYERS:
		return "Pick %d to %d players" % [MIN_PLAYERS, MAX_PLAYERS]
	var seen := {}
	var seen_col := {}
	for i in names.size():
		var n := GameData.clean_name(str(names[i]))
		if n.is_empty():
			return "Every player needs a name"
		if seen.has(n.to_lower()):
			return "Two players are called %s" % n
		seen[n.to_lower()] = true
		var c := int(colors[i]) if i < colors.size() else -1
		if c < 0 or c >= COLORS.size() or seen_col.has(c):
			return "Give everyone their own colour"
		seen_col[c] = true
	return ""


## Deterministic board choice: the same seed always gives the same level.
static func board_for_seed(s: int) -> int:
	var rng := RandomNumberGenerator.new()
	rng.seed = s * 2654435761 + 97
	for i in 50:
		var n := rng.randi_range(POOL_FIRST, POOL_LAST)
		if not Story.is_finale(n):
			return n
	return POOL_FIRST


## The level definition every player gets: the chosen layout with the shot
## budget as moves, a "score" goal, and the hazards that make turns unequal
## (moving barriers, dropping ceiling) taken out.
func board_def() -> Dictionary:
	var d := LevelGen.generate(level)
	d["moves"] = shots
	d["objective"] = {"type": "party"}
	d["blockers"] = []
	d["drop_every"] = 0
	d["hint"] = ""
	d.erase("friend")
	return d


## Index into `players` of whoever plays turn `t` (rotates from `start`).
func player_for_turn(t: int) -> int:
	return (start + t) % players.size()


func is_over() -> bool:
	return turn >= players.size()


## The player whose turn it is now, or -1 when the match is over.
func current_index() -> int:
	return -1 if is_over() else player_for_turn(turn)


func current_player() -> Dictionary:
	var i := current_index()
	return {} if i < 0 else players[i]


func player_name(i: int) -> String:
	return str(players[i]["name"])


func player_color(i: int) -> Color:
	return COLORS[int(players[i]["color"]) % COLORS.size()]


## The player who goes after the current one, or -1 if the current one is last.
func next_index() -> int:
	return -1 if turn + 1 >= players.size() else player_for_turn(turn + 1)


## Ends the current player's turn with their final score.
func record_turn(score: int, shots_used: int, cleared: bool) -> void:
	if is_over():
		return
	results.append({"player": current_index(), "score": maxi(0, score),
			"shots_used": clampi(shots_used, 0, shots), "cleared": cleared})
	turn += 1


## Best score so far this match (0 before anyone has played).
func leader_score() -> int:
	var best := 0
	for r in results:
		best = maxi(best, int(r["score"]))
	return best


## Final standings, best first: [{rank, player, name, color, score, shots_used, cleared}].
## Higher score wins; on equal scores, clearing the board with fewer shots
## ranks higher; a full tie shares the place (1, 1, 3, ...).
func ranking() -> Array:
	var rows: Array = []
	for r in results:
		var i := int(r["player"])
		rows.append({"player": i, "name": player_name(i), "color": int(players[i]["color"]),
				"score": int(r["score"]), "shots_used": int(r["shots_used"]), "cleared": bool(r["cleared"])})
	rows.sort_custom(_better)
	for k in rows.size():
		if k > 0 and not _better(rows[k - 1], rows[k]):
			rows[k]["rank"] = rows[k - 1]["rank"]
		else:
			rows[k]["rank"] = k + 1
	return rows


static func _better(a: Dictionary, b: Dictionary) -> bool:
	if int(a["score"]) != int(b["score"]):
		return int(a["score"]) > int(b["score"])
	if bool(a["cleared"]) != bool(b["cleared"]):
		return bool(a["cleared"])
	if bool(a["cleared"]) and int(a["shots_used"]) != int(b["shots_used"]):
		return int(a["shots_used"]) < int(b["shots_used"])
	return false


## Names of everyone in first place (more than one on a full tie).
func winners() -> Array:
	var out: Array = []
	if not is_over():
		return out
	for r in ranking():
		if int(r["rank"]) == 1:
			out.append(str(r["name"]))
	return out


## Same players and shots on a fresh board; the next player in line goes first.
func rematch(match_seed: int = -1) -> Party:
	var names: Array = []
	var cols: Array = []
	for p in players:
		names.append(p["name"])
		cols.append(p["color"])
	return Party.create(names, cols, shots, match_seed, start + 1)
