class_name RoomLogic
extends RefCounted
## Pure rules of an online room, on the room as Firebase holds it
## (bp_rooms/{CODE}, see firebase/bp.rules.jsonc and README "Online"):
##   meta    {host, mode: turn|race, seed, shots, max, created, expires}
##   slots   {"0": uid, ...}          seats taken, written once each (caps the room)
##   players {uid: {slot, nk: {a, b}, col, seen, left}}
##   state   {phase: lobby|play|done, n, order: {"0": uid..}, seq, turn, turnAt, startAt}
##   moves   {"1": {by, a, c, sw, skip, h, at}, ...}   turn battle only
##   snap    {n, b, s, h}            full state after the latest move
##   race    {uid: {score, shots, left, done, clear, at}}   race only
##   react   {uid: {e, at}}          fixed reactions, no chat
##   next    "CODE"                  the rematch room
## No nodes, no network: easy to test, used by the screens and OnlineRoom.

const CODE_CHARS := "ABCDEFGHJKLMNPQRSTUVWXYZ" # no I or O (look like 1 and 0)
const CODE_LEN := 6
const MODES := ["turn", "race"]
const SHOT_OPTIONS := [10, 15, 20]
const MIN_PLAYERS := 2
const MAX_PLAYERS := 4
const TURN_MS := 20000 # a turn's timer
const SKIP_MS := 24000 # after this anyone in the room may skip the turn (the rules check it too)
const RACE_MS := 150000 # a race lasts at most 2.5 minutes
const ROOM_MS := 7200000 # rooms expire after 2 hours
const SEEN_MS := 30000 # no heartbeat for this long = shown as away
const REACTIONS := ["smile", "wow", "laugh", "oops", "heart", "star"]

## Generated nicknames (adjective + animal, never typed): kid-safe by design.
## Stored as two indexes, so nothing but these words can ever be shown.
const NICK_A := ["Brave", "Happy", "Sunny", "Lucky", "Swift", "Jolly", "Calm", "Bold", "Clever", "Cosy",
		"Merry", "Zippy", "Gentle", "Bright", "Bouncy", "Kind", "Quick", "Silly", "Proud", "Fuzzy",
		"Tiny", "Mighty", "Cheery", "Dizzy", "Plucky", "Sparky", "Snug", "Breezy", "Peppy", "Witty"]
const NICK_B := ["Otter", "Parrot", "Panda", "Tiger", "Koala", "Dolphin", "Rabbit", "Turtle", "Kitten", "Puppy",
		"Peacock", "Bunny", "Puffin", "Wombat", "Monkey", "Owl", "Fox", "Penguin", "Gecko", "Hippo",
		"Lemur", "Zebra", "Llama", "Robin", "Badger", "Beaver", "Camel", "Goat", "Myna", "Sparrow"]


static func new_code(rng: RandomNumberGenerator) -> String:
	var s := ""
	for i in CODE_LEN:
		s += CODE_CHARS[rng.randi() % CODE_CHARS.length()]
	return s


## Upper-cases and keeps only code letters; "" if it can't be a room code.
static func clean_code(raw: String) -> String:
	var s := ""
	for ch in raw.strip_edges().to_upper():
		if CODE_CHARS.contains(ch):
			s += ch
	return s if s.length() == CODE_LEN else ""


## The code from a share link (".../?room=ABCDEF") or a typed code.
static func code_from_link(text: String) -> String:
	var i := text.find("room=")
	if i >= 0:
		return clean_code(text.substr(i + 5, CODE_LEN))
	return clean_code(text)


static func share_link(code: String) -> String:
	return "%s?room=%s" % [Online.SHARE_BASE, code]


static func random_nick(rng: RandomNumberGenerator) -> Dictionary:
	return {"a": rng.randi() % NICK_A.size(), "b": rng.randi() % NICK_B.size()}


static func nick_text(nk: Variant) -> String:
	if not (nk is Dictionary):
		return "Friend"
	var a := clampi(int(nk.get("a", 0)), 0, NICK_A.size() - 1)
	var b := clampi(int(nk.get("b", 0)), 0, NICK_B.size() - 1)
	return "%s %s" % [NICK_A[a], NICK_B[b]]


# ---------------------------------------------------------------- reading a room

static func _d(room: Variant, key: String) -> Dictionary:
	if room is Dictionary and room.get(key) is Dictionary:
		return room[key]
	return {}


static func meta(room: Variant) -> Dictionary:
	return _d(room, "meta")


static func state(room: Variant) -> Dictionary:
	return _d(room, "state")


static func phase(room: Variant) -> String:
	return str(state(room).get("phase", "")) if room is Dictionary else ""


static func mode(room: Variant) -> String:
	return str(meta(room).get("mode", "turn"))


static func host(room: Variant) -> String:
	return str(meta(room).get("host", ""))


static func max_players(room: Variant) -> int:
	return clampi(int(meta(room).get("max", 2)), MIN_PLAYERS, MAX_PLAYERS)


static func is_member(room: Variant, uid: String) -> bool:
	return _d(room, "players").has(uid)


## Players in seat order: [{uid, slot, nick, col, left, seen}].
static func players(room: Variant) -> Array:
	var out: Array = []
	var ps := _d(room, "players")
	for uid in ps.keys():
		var p: Variant = ps[uid]
		if not (p is Dictionary):
			continue
		out.append({"uid": str(uid), "slot": int(p.get("slot", 0)), "nick": nick_text(p.get("nk")), "nk": p.get("nk", {}),
				"col": clampi(int(p.get("col", 0)), 0, Party.COLORS.size() - 1), "left": bool(p.get("left", false)),
				"seen": float(p.get("seen", 0))})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["slot"]) < int(b["slot"]))
	return out


static func player(room: Variant, uid: String) -> Dictionary:
	for p in players(room):
		if p["uid"] == uid:
			return p
	return {}


## Players still in the room (not left).
static func present(room: Variant) -> Array:
	return players(room).filter(func(p: Dictionary) -> bool: return not bool(p["left"]))


## First free seat below the room's size, or -1 when full.
static func free_slot(room: Variant) -> int:
	var sl := _d(room, "slots")
	for i in max_players(room):
		if not sl.has(str(i)):
			return i
	return -1


static func expired(room: Variant, now_ms: float) -> bool:
	return float(meta(room).get("expires", 0)) < now_ms


## Why this phone can't join (or "" if it can). A member coming back is fine.
static func join_error(room: Variant, uid: String, now_ms: float) -> String:
	if not (room is Dictionary) or meta(room).is_empty():
		return "No room with that code"
	if expired(room, now_ms):
		return "That room has closed"
	if is_member(room, uid):
		return ""
	if phase(room) != "lobby":
		return "That game has already started"
	if free_slot(room) < 0:
		return "That room is full"
	return ""


static func can_start(room: Variant, uid: String) -> bool:
	return phase(room) == "lobby" and host(room) == uid and present(room).size() >= MIN_PLAYERS


## Turn order for the match: the players still here, by seat.
static func start_order(room: Variant) -> Array:
	var o: Array = []
	for p in present(room):
		o.append(p["uid"])
	return o


static func order(room: Variant) -> Array:
	var od := _d(state(room), "order")
	var out: Array = []
	for i in od.size():
		if od.has(str(i)):
			out.append(str(od[str(i)]))
	return out


static func seat_of(room: Variant, uid: String) -> int:
	return order(room).find(uid)


static func seq(room: Variant) -> int:
	return int(state(room).get("seq", 0))


static func turn(room: Variant) -> int:
	return int(state(room).get("turn", 0))


## Whose turn it is ("" outside a turn battle in play).
static func current_uid(room: Variant) -> String:
	var o := order(room)
	if phase(room) != "play" or mode(room) != "turn" or o.is_empty():
		return ""
	return str(o[turn(room) % o.size()])


static func turn_ends_at(room: Variant) -> float:
	return float(state(room).get("turnAt", 0)) + TURN_MS


## Moves in order from `from_seq` (1-based) on: [{n, by, a, c, sw, skip, h}].
static func moves_from(room: Variant, from_seq: int) -> Array:
	var mv := _d(room, "moves")
	var out: Array = []
	var k := from_seq
	while mv.has(str(k)):
		var m: Dictionary = (mv[str(k)] as Dictionary).duplicate()
		m["n"] = k
		out.append(m)
		k += 1
	return out


## What this phone should do about the turn timer at server time `now_ms`:
## "skip_mine" (my time ran out), "skip_other" (their time ran out long ago or
## they left: anyone may skip them), or "" (nothing yet).
static func timer_action(room: Variant, me: String, now_ms: float) -> String:
	var cur := current_uid(room)
	if cur == "":
		return ""
	var turn_at := float(state(room).get("turnAt", 0))
	if cur == me:
		return "skip_mine" if now_ms >= turn_at + TURN_MS else ""
	if bool(player(room, cur).get("left", false)):
		return "skip_other"
	return "skip_other" if now_ms >= turn_at + SKIP_MS + 1000 else ""


## Multi-path update that makes move `n` (turn battle). `snap` is OnlineSim.snapshot().
static func move_update(room: Variant, me: String, move: Dictionary, snap: Dictionary, over: bool) -> Dictionary:
	var n := seq(room) + 1
	var body := {"by": me, "at": Rtdb.now_value()}
	if bool(move.get("skip", false)):
		body["skip"] = true
	else:
		body["a"] = int(move["a"])
		body["c"] = int(move["c"])
		body["sw"] = bool(move.get("sw", false))
	body["h"] = str(snap.get("h", ""))
	var upd := {
		"moves/%d" % n: body,
		"state/seq": n,
		"state/turn": n % maxi(1, order(room).size()),
		"state/turnAt": Rtdb.now_value(),
		"snap": {"n": n, "b": str(snap.get("b", "")), "s": str(snap.get("s", "")), "h": str(snap.get("h", ""))},
	}
	if over:
		upd["state/phase"] = "done"
	return upd


# ---------------------------------------------------------------- race

static func race_ends_at(room: Variant) -> float:
	return float(state(room).get("startAt", 0)) + RACE_MS


## Live race table: [{uid, nick, col, score, shots, left, done, clear, at}], leader first.
static func race_rows(room: Variant) -> Array:
	var rc := _d(room, "race")
	var rows: Array = []
	for uid in order(room):
		var p := player(room, uid)
		var r: Dictionary = rc.get(uid, {}) if rc.get(uid) is Dictionary else {}
		rows.append({"uid": uid, "nick": str(p.get("nick", "Friend")), "col": int(p.get("col", 0)), "left": bool(p.get("left", false)),
				"score": int(r.get("score", 0)), "shots": int(r.get("shots", 0)), "bubbles": int(r.get("left", -1)),
				"done": bool(r.get("done", false)), "clear": bool(r.get("clear", false)), "at": float(r.get("at", 0))})
	rows.sort_custom(_race_better)
	return rows


## Clearing the board beats any score (the earlier clear first); then score.
static func _race_better(a: Dictionary, b: Dictionary) -> bool:
	if bool(a["clear"]) != bool(b["clear"]):
		return bool(a["clear"])
	if bool(a["clear"]) and float(a["at"]) != float(b["at"]):
		return float(a["at"]) < float(b["at"])
	if int(a["score"]) != int(b["score"]):
		return int(a["score"]) > int(b["score"])
	return str(a["uid"]) < str(b["uid"])


## A race is over when someone cleared the board, everyone still here is done, or time is up.
static func race_over(room: Variant, now_ms: float) -> bool:
	if phase(room) == "done":
		return true
	if phase(room) != "play":
		return false
	if now_ms >= race_ends_at(room):
		return true
	var all_done := true
	for r in race_rows(room):
		if bool(r["clear"]):
			return true
		if not bool(r["done"]) and not bool(r["left"]):
			all_done = false
	return all_done


## Final race standings with shared ranks: [{uid, nick, col, score, clear, rank}].
static func race_ranking(room: Variant) -> Array:
	var rows := race_rows(room)
	for k in rows.size():
		var same := k > 0 and bool(rows[k]["clear"]) == bool(rows[k - 1]["clear"]) and int(rows[k]["score"]) == int(rows[k - 1]["score"]) \
				and (not bool(rows[k]["clear"]) or float(rows[k]["at"]) == float(rows[k - 1]["at"]))
		rows[k]["rank"] = rows[k - 1]["rank"] if same else k + 1
	return rows


## Turn battle standings from the engine's seat ranking: adds uid / nick / colour.
static func turn_ranking(room: Variant, seat_rows: Array) -> Array:
	var o := order(room)
	var out: Array = []
	for r in seat_rows:
		var seat := int(r["seat"])
		var uid := str(o[seat]) if seat < o.size() else ""
		var p := player(room, uid)
		out.append({"uid": uid, "nick": str(p.get("nick", "Friend")), "col": int(p.get("col", 0)), "score": int(r["score"]), "rank": int(r["rank"])})
	return out


## The uids ranked first.
static func winners(ranking: Array) -> Array:
	var out: Array = []
	for r in ranking:
		if int(r["rank"]) == 1:
			out.append(str(r["uid"]))
	return out
