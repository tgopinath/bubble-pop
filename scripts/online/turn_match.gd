class_name TurnMatch
extends RefCounted
## Keeps one phone's OnlineSim in step with a turn-battle room: applies the
## room's moves in order, checks each against the mover's board hash, repairs
## from the mover's snapshot if a phone ever disagrees, catches up quickly
## after a reconnect (snapshot when far behind, replay otherwise), and makes
## this phone's own moves (applied at once, rolled back if the room refuses).
## Used by the online game screen and the end-to-end test.

const SNAPSHOT_AFTER := 4 # this many moves behind: restore the snapshot instead of replaying

var sim := OnlineSim.new()
var started := false
var repairs := 0 # times a hash disagreed and the snapshot was adopted
var restores := 0 # times a reconnect restored the snapshot
var _undo: Dictionary = {}


func begin(board: Board, room: Variant) -> void:
	var m := RoomLogic.meta(room)
	sim.start(board, int(m.get("seed", 0)), maxi(1, RoomLogic.order(room).size()), int(m.get("shots", 15)))
	started = true


## Jumps to the room's latest snapshot when this phone is far behind (a
## reconnect or a late load). True if it did.
func catch_up(room: Variant) -> bool:
	var snap := _snap(room)
	if snap.is_empty() or int(snap["n"]) < sim.seq + SNAPSHOT_AFTER:
		return false
	if RoomLogic.moves_from(room, int(snap["n"])).is_empty():
		return false # the snapshot's own move isn't visible yet
	if sim.restore(snap):
		restores += 1
		return true
	return false


## The next move to apply from the room, or {}.
func next_move(room: Variant) -> Dictionary:
	var mv := RoomLogic.moves_from(room, sim.seq + 1)
	return mv[0] if not mv.is_empty() else {}


## Applies a move read from the room and checks the result against its hash.
func apply_remote(room: Variant, move: Dictionary) -> Dictionary:
	var res := sim.apply(move)
	res["repaired"] = false
	var h := str(move.get("h", ""))
	if h != "" and h != sim.state_hash():
		var snap := _snap(room)
		if not snap.is_empty() and int(snap["n"]) == sim.seq and sim.restore(snap):
			repairs += 1
			res["repaired"] = true
	return res


## Applies this phone's move straight away. Returns {res, update} where
## update is the multi-path write for OnlineRoom.send(); call rollback() if
## the room refuses it.
func apply_mine(room: Variant, me: String, move: Dictionary) -> Dictionary:
	_undo = sim.snapshot()
	var res := sim.apply(move)
	var snap := sim.snapshot()
	return {"res": res, "update": RoomLogic.move_update(room, me, move, snap, sim.over)}


func rollback() -> void:
	if not _undo.is_empty():
		sim.restore(_undo)
		_undo = {}


static func _snap(room: Variant) -> Dictionary:
	if room is Dictionary and room.get("snap") is Dictionary:
		var s: Dictionary = room["snap"]
		if s.has("n") and s.has("b") and s.has("s"):
			return s
	return {}
