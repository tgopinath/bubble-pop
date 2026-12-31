class_name OnlineRoom
extends Node
## One phone's connection to one online room (bp_rooms/{CODE}): creating,
## joining, starting, sending moves / race progress / reactions, leaving,
## a heartbeat, and a live copy of the room (stream, or polling as a fallback).
## The game logic lives in RoomLogic (rules of the room) and OnlineSim (board).

signal updated(room: Variant)
signal reacted(uid: String, e: int)

const HEARTBEAT_S := 10.0

var auth: GuestAuth
var db: Rtdb
var code := ""
var room: Variant = null
var server_offset_ms := 0.0 # server clock minus this phone's clock
var _hb := 0.0
var _seen_react := {}
var rng := RandomNumberGenerator.new()


func setup(a: GuestAuth) -> void:
	auth = a
	db = Rtdb.new()
	db.name = "Rtdb"
	db.auth = a
	add_child(db)
	db.changed.connect(_on_changed)
	rng.randomize()


func me() -> String:
	return auth.uid() if auth else ""


func server_now() -> float:
	return Time.get_unix_time_from_system() * 1000.0 + server_offset_ms


func is_open() -> bool:
	return code != ""


func path(sub: String = "") -> String:
	return "bp_rooms/" + code + ("" if sub == "" else "/" + sub)


## Creates a room and opens it. Returns {code} or {error}.
func create(mode: String, shots: int, max_players: int, nk: Dictionary, col: int) -> Dictionary:
	if not await auth.ensure():
		return {"error": "You're offline"}
	for attempt in 6:
		var c := RoomLogic.new_code(rng)
		var cur := await db.request("GET", "bp_rooms/%s/meta" % c)
		if cur["code"] == 0:
			return {"error": "You're offline"}
		if cur["body"] is Dictionary and not RoomLogic.expired({"meta": cur["body"]}, server_now()):
			continue # taken: try another code
		var body := {
			"meta": {"host": me(), "mode": mode if RoomLogic.MODES.has(mode) else "turn", "seed": rng.randi() % 1000000,
					"shots": shots if RoomLogic.SHOT_OPTIONS.has(shots) else 15,
					"max": clampi(max_players, RoomLogic.MIN_PLAYERS, RoomLogic.MAX_PLAYERS),
					"created": Rtdb.now_value(), "expires": int(server_now()) + RoomLogic.ROOM_MS},
			"slots": {"0": me()},
			"players": {me(): {"slot": 0, "nk": nk, "col": col, "seen": Rtdb.now_value()}},
			"state": {"phase": "lobby", "seq": 0, "turn": 0},
		}
		var r := await db.request("PUT", "bp_rooms/" + c, body)
		if r["code"] == 200:
			open(c)
			return {"code": c}
		if r["code"] == 0:
			return {"error": "You're offline"}
	return {"error": "Couldn't make a room, try again"}


## Joins a room by code (or comes back to one this phone is already in).
func join(c: String, nk: Dictionary, col: int) -> Dictionary:
	c = RoomLogic.clean_code(c)
	if c == "":
		return {"error": "Codes have 6 letters"}
	if not await auth.ensure():
		return {"error": "You're offline"}
	for attempt in 4:
		var peek := {}
		for part in ["meta", "slots", "state"]:
			var r := await db.request("GET", "bp_rooms/%s/%s" % [c, part])
			if r["code"] == 0:
				return {"error": "You're offline"}
			if r["body"] is Dictionary:
				peek[part] = r["body"]
		var mine := await db.request("GET", "bp_rooms/%s/players/%s" % [c, me()])
		if mine["code"] == 200 and mine["body"] is Dictionary:
			peek["players"] = {me(): mine["body"]}
		var err := RoomLogic.join_error(peek, me(), server_now())
		if err != "":
			return {"error": err}
		if RoomLogic.is_member(peek, me()):
			open(c)
			return {"code": c}
		var slot := RoomLogic.free_slot(peek)
		var upd := {"slots/%d" % slot: me(), "players/" + me(): {"slot": slot, "nk": nk, "col": col, "seen": Rtdb.now_value()}}
		var w := await db.request("PATCH", "bp_rooms/" + c, upd)
		if w["code"] == 200:
			open(c)
			return {"code": c}
		if w["code"] == 0:
			return {"error": "You're offline"}
		# someone took that seat a moment ago: look again
	return {"error": "That room is full"}


func open(c: String) -> void:
	code = c
	room = null
	_seen_react.clear()
	_hb = 0.0
	db.listen(path())
	Online.remember_room(c)


## Host only: everyone in the lobby now plays, in seat order.
func start() -> bool:
	var o := RoomLogic.start_order(room)
	if not RoomLogic.can_start(room, me()) or o.size() < RoomLogic.MIN_PLAYERS:
		return false
	var od := {}
	for i in o.size():
		od[str(i)] = o[i]
	var st := {"phase": "play", "n": o.size(), "order": od, "seq": 0, "turn": 0, "turnAt": Rtdb.now_value(), "startAt": Rtdb.now_value()}
	var r := await db.request("PUT", path("state"), st)
	if r["code"] == 200:
		db.refresh()
	return r["code"] == 200


## Writes a multi-path update (a move); true if the room accepted it.
func send(update: Dictionary) -> bool:
	var r := await db.request("PATCH", path(), update)
	if r["code"] == 200:
		db.refresh()
	return r["code"] == 200


func send_race(score: int, shots: int, left: int, done: bool, clear: bool) -> bool:
	var r := await db.request("PUT", path("race/" + me()), {"score": score, "shots": shots, "left": left, "done": done, "clear": clear, "at": Rtdb.now_value()})
	return r["code"] == 200


func finish() -> bool:
	var r := await db.request("PUT", path("state/phase"), "done")
	return r["code"] == 200


func react(e: int) -> bool:
	var r := await db.request("PUT", path("react/" + me()), {"e": clampi(e, 0, RoomLogic.REACTIONS.size() - 1), "at": Rtdb.now_value()})
	return r["code"] == 200


## Points everyone at a rematch room. False if someone else set one first.
func set_next(next_code: String) -> bool:
	var r := await db.request("PUT", path("next"), next_code)
	return r["code"] == 200


## Leaves for good: the others skip this player's turns straight away.
func leave() -> void:
	if code == "":
		return
	var c := code
	code = ""
	db.close()
	room = null
	Online.remember_room("")
	await db.request("PUT", "bp_rooms/%s/players/%s/left" % [c, me()], true)


## Stops listening without leaving (the app went to the background, a test
## "losing" the connection). open() again to come back.
func disconnect_room() -> void:
	db.close()


func heartbeat() -> void:
	if code == "":
		return
	var t0 := Time.get_unix_time_from_system() * 1000.0
	var r := await db.request("PUT", path("players/%s/seen" % me()), Rtdb.now_value())
	if r["code"] == 200 and (r["body"] is float or r["body"] is int):
		var t1 := Time.get_unix_time_from_system() * 1000.0
		server_offset_ms = float(r["body"]) - (t0 + t1) * 0.5


func _process(delta: float) -> void:
	if code == "":
		return
	_hb -= delta
	if _hb <= 0.0:
		_hb = HEARTBEAT_S
		heartbeat()


func _on_changed(p: String, data: Variant) -> void:
	if p != path():
		return
	var had_room := room != null
	room = data
	# reactions: show the ones that arrive while we're here, not old ones on (re)joining
	var rc: Dictionary = data.get("react", {}) if data is Dictionary and data.get("react") is Dictionary else {}
	for uid in rc.keys():
		var at := float(rc[uid].get("at", 0)) if rc[uid] is Dictionary else 0.0
		if had_room and float(_seen_react.get(uid, -1.0)) != at and uid != me():
			reacted.emit(str(uid), int(rc[uid].get("e", 0)))
		_seen_react[uid] = at
	updated.emit(room)
