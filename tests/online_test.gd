extends TestBase
## Online "Play with friends", without a network: the deterministic engine
## (same seed + same moves = same board, on any phone, after a snapshot too),
## the room state machine and turn order (RoomLogic), keeping phones in step
## (TurnMatch: replay, hash repair, catching up, rollback), race standings,
## nicknames, friends and online wins on Scores · Friends, and the online
## screens laid out on a 360 px phone and a tablet.
## The Firebase side is covered by firebase/test/rules.test.mjs (emulator)
## and tests/online_e2e (two Godot processes playing against the emulator).
## Run:  godot --headless --path . res://tests/online_test.tscn

const T0 := 1798700000000.0


func _ready() -> void:
	await detach_from_scene()
	Online.room.db.enabled = false # never touches the network
	Online.auth.enabled = false
	Online.state_path = "user://test_online.json"
	DirAccess.remove_absolute(Online.state_path)
	Online.load_state()
	_determinism()
	_snapshots()
	_engine_rules()
	_codes_and_nicks()
	_room_machine()
	_turn_order_and_timer()
	_move_payload()
	_turn_match()
	_race()
	_friends_and_wins()
	await _screens()
	DirAccess.remove_absolute(Online.state_path)
	clear_test_save()
	finish()


func _board() -> Board:
	return OnlineSim.make_board(self)


## Plays `n` bot moves on a fresh engine; returns [moves, hashes after each].
func _play(seed_: int, seats: int, shots: int, n: int, bot_seed: int = 1) -> Array:
	var s := OnlineSim.new()
	s.start(_board(), seed_, seats, shots)
	var brng := RandomNumberGenerator.new()
	brng.seed = bot_seed
	var moves: Array = []
	var hashes: Array = []
	for i in n:
		if s.over:
			break
		var m: Dictionary
		if i % 7 == 5:
			m = {"skip": true}
		else:
			m = s.make_move(s.bot_angle(brng), i % 5 == 3)
		s.apply(m)
		moves.append(m)
		hashes.append(s.state_hash())
	s.board.queue_free()
	return [moves, hashes, s]


func _determinism() -> void:
	var a := OnlineSim.new()
	var b := OnlineSim.new()
	a.start(_board(), 4242, 2, 15)
	b.start(_board(), 4242, 2, 15)
	ok(a.board_key() == b.board_key() and a.queue == b.queue and a.state_hash() == b.state_hash(), "same seed: same board, same first shots (level %d)" % a.level)
	var c := OnlineSim.new()
	c.start(_board(), 777, 2, 15)
	ok(c.board_key() != a.board_key() or c.queue != a.queue, "another seed gives another board or other shots")
	var run := _play(4242, 2, 15, 30)
	var moves: Array = run[0]
	var hashes: Array = run[1]
	var same := true
	var r := OnlineSim.new()
	r.start(_board(), 4242, 2, 15)
	for i in moves.size():
		r.apply(moves[i])
		if r.state_hash() != hashes[i]:
			same = false
	ok(same and moves.size() >= 20, "replaying the same %d moves gives the same board after every move" % moves.size())
	var run2 := _play(4242, 2, 15, 30)
	ok(run2[1] == hashes, "a second phone playing the same moves agrees on every hash")
	# a thousand-odd shots across seeds and player counts, replayed
	var bad := 0
	var total := 0
	for sd in [1, 99, 2024, 31337, 500000]:
		for seats in [2, 3, 4]:
			var rr := _play(sd, seats, 10, 40, sd + seats)
			var e := OnlineSim.new()
			e.start(_board(), sd, seats, 10)
			for i in (rr[0] as Array).size():
				e.apply(rr[0][i])
				total += 1
				if e.state_hash() != rr[1][i]:
					bad += 1
	ok(bad == 0 and total > 200, "15 matches (2-4 players) replay bit for bit (%d moves, %d different)" % [total, bad])
	var d := OnlineSim.new()
	d.start(_board(), 4242, 2, 15)
	var keys_before := d.board_key()
	var res := d.apply({"skip": true})
	ok(res["skip"] and d.board_key() == keys_before and d.seq == 1 and d.turn == 1 and int(d.used[0]) == 1 and int(d.scores[0]) == 0, "a skipped turn uses the shot, leaves the board and passes the turn")
	var q: Array = d.queue.duplicate()
	var m := d.make_move(1800, true)
	ok(int(m["c"]) == int(q[1]) and bool(m["sw"]), "a swapped shot fires the next colour")
	d.apply(m)
	ok(int(d.queue[0]) == int(q[0]) or not d.board.colors_present().has(int(q[0])), "after a swap the old current colour is up next")


func _snapshots() -> void:
	var run := _play(2024, 3, 15, 24)
	var moves: Array = run[0]
	var full := OnlineSim.new()
	full.start(_board(), 2024, 3, 15)
	for i in 10:
		full.apply(moves[i])
	var snap := full.snapshot()
	var late := OnlineSim.new()
	late.start(_board(), 2024, 3, 15)
	ok(late.restore(snap) and late.state_hash() == full.state_hash(), "a snapshot restores the exact state (board, scores, queue, colour dice)")
	for i in range(10, moves.size()):
		full.apply(moves[i])
		late.apply(moves[i])
	ok(late.state_hash() == full.state_hash() and late.state_hash() == run[1][moves.size() - 1], "after a snapshot the match carries on exactly like a full replay")
	ok(str(snap["b"]).length() <= 2400 and str(snap["s"]).length() <= 400, "a snapshot fits the room's size limits (%d + %d chars)" % [str(snap["b"]).length(), str(snap["s"]).length()])
	var junk := OnlineSim.new()
	junk.start(_board(), 2024, 3, 15)
	var h0 := junk.state_hash()
	ok(not junk.restore({"b": "abc", "s": "1|2"}) and not junk.restore({"b": "aaaa", "s": "0,0|0,0|0,0|1,2|1|5|0,,-1"}), "damaged or wrong-size snapshots are refused")
	ok(junk.state_hash() == h0, "a refused snapshot changes nothing")
	# colour picks depend on what's on the board, not the order bubbles were added
	var x := OnlineSim.new()
	x.start(_board(), 31337, 2, 15)
	var y := OnlineSim.new()
	y.start(_board(), 31337, 2, 15)
	var cells: Array = y.board.grid.keys()
	var saved: Array = []
	for c in cells:
		var bb: Bubble = y.board.grid[c]
		saved.append([c, bb.color_idx, bb.sp, bb.star])
	y.board.clear_all()
	saved.reverse()
	for e in saved:
		y.board.add_bubble(e[0], e[1], e[2], e[3])
	var px: Array = []
	var py: Array = []
	for i in 20:
		px.append(x._pick())
		py.append(y._pick())
	ok(px == py, "colour picks ignore the order bubbles were added in")


func _engine_rules() -> void:
	var s := OnlineSim.new()
	s.start(_board(), 99, 2, 10)
	var guard := 0
	while not s.over and guard < 100:
		s.apply({"skip": true})
		guard += 1
	ok(s.over and s.end_reason == "shots" and s.seq == 20 and s.used == [10, 10], "a match ends after players x shots moves")
	ok(s.apply({"skip": true})["ok"] == false, "no moves after the end")
	ok(OnlineSim.angle_index(deg_to_rad(-90.0)) == 1800 and OnlineSim.angle_index(deg_to_rad(10.0)) == OnlineSim.ANGLE_MAX
			and OnlineSim.angle_index(deg_to_rad(-179.0)) == OnlineSim.ANGLE_MIN, "aim angles are quantised and clamped like the game's aim")
	var t := OnlineSim.new()
	t.start(_board(), 5, 3, 10)
	t.scores = [300, 500, 300]
	var rk := t.ranking()
	ok(int(rk[0]["seat"]) == 1 and int(rk[0]["rank"]) == 1 and int(rk[1]["rank"]) == 2 and int(rk[2]["rank"]) == 2, "ranking: best score first, equal scores share a place")
	var c := OnlineSim.new()
	c.start(_board(), 1, 2, 20)
	var brng := RandomNumberGenerator.new()
	brng.seed = 3
	var scored := false
	var g := 0
	while not c.over and g < 40:
		var r := c.apply(c.make_move(c.bot_angle(brng)))
		if int(r["gained"]) > 0 and not (r["popped"] as Array).is_empty():
			scored = true
		g += 1
	ok(scored, "shots that complete a group of 3 pop it and score")


func _codes_and_nicks() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var good := true
	for i in 200:
		var c := RoomLogic.new_code(rng)
		if c.length() != 6 or c.contains("I") or c.contains("O") or RoomLogic.clean_code(c) != c:
			good = false
	ok(good, "room codes: 6 letters, no I or O")
	ok(RoomLogic.clean_code(" abc-def ") == "ABCDEF" and RoomLogic.clean_code("ABCDE") == "" and RoomLogic.clean_code("ABCDEFG") == "", "typed codes are cleaned (case, spaces) and must have 6 letters")
	ok(RoomLogic.code_from_link(RoomLogic.share_link("KMNPQR")) == "KMNPQR" and RoomLogic.code_from_link("https://x.app/?room=abcdef&x=1") == "ABCDEF", "a share link carries the code")
	var longest := 0
	for a in RoomLogic.NICK_A:
		for b in RoomLogic.NICK_B:
			longest = maxi(longest, ("%s %s" % [a, b]).length())
	ok(longest <= GameData.MAX_NAME and RoomLogic.NICK_A.size() == 30 and RoomLogic.NICK_B.size() == 30, "every generated nickname fits a name (%d chars max, 900 names)" % longest)
	ok(RoomLogic.nick_text({"a": 0, "b": 0}) == "Brave Otter" and RoomLogic.nick_text({"a": 99, "b": -4}) == "Witty Otter" and RoomLogic.nick_text("Bob") == "Friend", "nicknames only ever come from the word lists")
	var before := Online.nick_text()
	Online.reroll_nick()
	ok(Online.nick_text() != before, "New name picks a different nickname")


func _room(phase: String = "lobby", max_p: int = 3) -> Dictionary:
	return {
		"meta": {"host": "uA", "mode": "turn", "seed": 4242, "shots": 10, "max": max_p, "created": T0, "expires": T0 + RoomLogic.ROOM_MS},
		"slots": {"0": "uA", "1": "uB"},
		"players": {"uA": {"slot": 0, "nk": {"a": 1, "b": 2}, "col": 0, "seen": T0}, "uB": {"slot": 1, "nk": {"a": 3, "b": 4}, "col": 1, "seen": T0}},
		"state": {"phase": phase, "seq": 0, "turn": 0},
	}


func _room_machine() -> void:
	var r := _room()
	ok(RoomLogic.join_error(null, "uC", T0) != "" and RoomLogic.join_error({}, "uC", T0) != "", "joining a code with no room is refused")
	ok(RoomLogic.join_error(r, "uC", T0) == "" and RoomLogic.free_slot(r) == 2, "a newcomer can join the lobby, at the next free seat")
	ok(RoomLogic.join_error(r, "uC", T0 + RoomLogic.ROOM_MS + 1) != "", "an expired room can't be joined")
	var full := _room("lobby", 2)
	ok(RoomLogic.join_error(full, "uC", T0) == "That room is full" and RoomLogic.free_slot(full) == -1, "a full room is refused")
	var started := _room("play")
	ok(RoomLogic.join_error(started, "uC", T0) != "" and RoomLogic.join_error(started, "uB", T0) == "", "nobody new joins a started game, but a player can come back")
	ok(RoomLogic.can_start(r, "uA") and not RoomLogic.can_start(r, "uB"), "only the host can start")
	var alone := _room()
	alone["players"].erase("uB")
	ok(not RoomLogic.can_start(alone, "uA"), "a room needs two players to start")
	r["players"]["uB"]["left"] = true
	ok(not RoomLogic.can_start(r, "uA") and RoomLogic.start_order(r) == ["uA"], "a player who left doesn't count or play")
	var ps := RoomLogic.players(_room())
	ok(ps.size() == 2 and ps[0]["uid"] == "uA" and ps[1]["nick"] == "Lucky Koala", "players are listed by seat with their nicknames")
	ok(RoomLogic.phase(null) == "" and RoomLogic.players(null).is_empty() and RoomLogic.order({}).is_empty(), "an empty or missing room reads as nothing")


func _play_room(n: int) -> Dictionary:
	var r := _room("play", 4)
	var od := {}
	for i in n:
		var uid := "u%s" % "ABCD"[i]
		od[str(i)] = uid
		r["slots"][str(i)] = uid
		r["players"][uid] = {"slot": i, "nk": {"a": i, "b": i}, "col": i, "seen": T0}
	r["state"] = {"phase": "play", "n": n, "order": od, "seq": 0, "turn": 0, "turnAt": T0, "startAt": T0}
	return r


func _turn_order_and_timer() -> void:
	var r := _play_room(3)
	var seen: Array = []
	for k in 7:
		r["state"]["seq"] = k
		r["state"]["turn"] = k % 3
		seen.append(RoomLogic.current_uid(r))
	ok(seen == ["uA", "uB", "uC", "uA", "uB", "uC", "uA"], "turns go round in seat order: %s" % str(seen))
	r["state"]["turn"] = 0
	ok(RoomLogic.timer_action(r, "uA", T0 + 5000) == "" and RoomLogic.timer_action(r, "uA", T0 + RoomLogic.TURN_MS) == "skip_mine", "my turn times out after 20 s (I skip it myself)")
	ok(RoomLogic.timer_action(r, "uB", T0 + RoomLogic.TURN_MS + 500) == "" and RoomLogic.timer_action(r, "uB", T0 + RoomLogic.SKIP_MS + 1500) == "skip_other", "others skip a silent player only after 24 s (+1 s margin), like the rules")
	r["players"]["uA"]["left"] = true
	ok(RoomLogic.timer_action(r, "uB", T0 + 10) == "skip_other", "a player who left is skipped at once")
	var lobby := _room()
	ok(RoomLogic.current_uid(lobby) == "" and RoomLogic.timer_action(lobby, "uA", T0 + 99999) == "", "no turns before the start")
	var race := _play_room(2)
	race["meta"]["mode"] = "race"
	ok(RoomLogic.current_uid(race) == "" and RoomLogic.timer_action(race, "uA", T0 + 99999) == "", "a race has no turns")
	ok(RoomLogic.seat_of(r, "uC") == 2 and RoomLogic.seat_of(r, "zz") == -1, "seats come from the start order")


func _move_payload() -> void:
	var r := _play_room(2)
	r["state"]["seq"] = 4
	r["state"]["turn"] = 0
	var u := RoomLogic.move_update(r, "uA", {"a": 1700, "c": 3, "sw": true}, {"b": "x", "s": "y", "h": "abc"}, false)
	ok(u.has("moves/5") and int(u["state/seq"]) == 5 and int(u["state/turn"]) == 1 and u["snap"]["n"] == 5 and not u.has("state/phase"), "a move writes moves/seq+1, the new seq and turn, and the snapshot")
	ok(u["moves/5"]["by"] == "uA" and int(u["moves/5"]["a"]) == 1700 and u["moves/5"]["sw"] == true and u["moves/5"]["h"] == "abc" and u["moves/5"]["at"] == {".sv": "timestamp"}, "the move holds who, angle, colour, swap, hash and the server time")
	var sk := RoomLogic.move_update(r, "uB", {"skip": true}, {"h": "q"}, true)
	ok(sk["moves/5"]["skip"] == true and not sk["moves/5"].has("a") and sk["state/phase"] == "done", "a skip carries no shot; the last move ends the match")
	var mv := {"1": {"by": "uA", "a": 1}, "2": {"by": "uB", "a": 2}, "4": {"by": "uB", "a": 4}}
	var rm := _play_room(2)
	rm["moves"] = mv
	var ms := RoomLogic.moves_from(rm, 1)
	ok(ms.size() == 2 and int(ms[1]["n"]) == 2, "moves are read in order and stop at a gap")


## A pretend server applying updates like Firebase would (paths, server time).
func _server_apply(room: Dictionary, upd: Dictionary) -> void:
	for k in upd.keys():
		var v: Variant = _sv(upd[k])
		var parts: PackedStringArray = str(k).split("/")
		var node: Dictionary = room
		for j in parts.size() - 1:
			if not (node.get(parts[j]) is Dictionary):
				node[parts[j]] = {}
			node = node[parts[j]]
		node[parts[-1]] = v


func _sv(v: Variant) -> Variant:
	if v is Dictionary:
		if v.has(".sv"):
			return T0 + 1000.0
		var d := {}
		for k in v:
			d[k] = _sv(v[k])
		return d
	return v


func _turn_match() -> void:
	var room := _play_room(2)
	var a := TurnMatch.new()
	var b := TurnMatch.new()
	a.begin(_board(), room)
	b.begin(_board(), room)
	var brng := RandomNumberGenerator.new()
	brng.seed = 5
	var agree := true
	var guard := 0
	while not a.sim.over and guard < 40:
		guard += 1
		var cur := RoomLogic.current_uid(room)
		var mover: TurnMatch = a if cur == "uA" else b
		var other: TurnMatch = b if cur == "uA" else a
		var mine := mover.apply_mine(room, cur, mover.sim.make_move(mover.sim.bot_angle(brng)))
		_server_apply(room, mine["update"])
		var m := other.next_move(room)
		other.apply_remote(room, m)
		if a.sim.state_hash() != b.sim.state_hash():
			agree = false
	ok(agree and a.sim.over and b.sim.over and a.sim.seq == b.sim.seq, "two phones taking turns through the room stay identical to the end (%d moves, %s)" % [a.sim.seq, a.sim.end_reason])
	ok(RoomLogic.phase(room) == "done", "the final move marks the room done")
	# a phone that disagrees adopts the mover's snapshot
	var r2 := _play_room(2)
	var p := TurnMatch.new()
	var q := TurnMatch.new()
	p.begin(_board(), r2)
	q.begin(_board(), r2)
	var mm := p.apply_mine(r2, "uA", p.sim.make_move(1500))
	_server_apply(r2, mm["update"])
	q.sim.scores[1] = 999 # pretend this phone drifted
	var res := q.apply_remote(r2, q.next_move(r2))
	ok(res["repaired"] and q.repairs == 1 and q.sim.state_hash() == p.sim.state_hash(), "a phone whose board hash disagrees takes the mover's snapshot")
	# reconnecting far behind: restore the snapshot instead of replaying
	var r3 := _play_room(2)
	var host := TurnMatch.new()
	host.begin(_board(), r3)
	for k in 8:
		var cur := RoomLogic.current_uid(r3)
		var u := host.apply_mine(r3, cur, host.sim.make_move(host.sim.bot_angle(brng)))
		_server_apply(r3, u["update"])
	var back := TurnMatch.new()
	back.begin(_board(), r3)
	ok(back.catch_up(r3) and back.restores == 1 and back.sim.seq == 8 and back.sim.state_hash() == host.sim.state_hash(), "a phone coming back 8 moves behind jumps to the snapshot")
	var near := TurnMatch.new()
	near.begin(_board(), r3)
	for k in 6:
		near.apply_remote(r3, near.next_move(r3))
	ok(not near.catch_up(r3) and near.sim.seq == 6, "a phone only a few moves behind replays them instead")
	near.apply_remote(r3, near.next_move(r3))
	near.apply_remote(r3, near.next_move(r3))
	ok(near.sim.state_hash() == host.sim.state_hash() and near.next_move(r3).is_empty(), "replaying catches up to the same board")
	# my move refused by the room (someone skipped me first): undo it
	var h0 := near.sim.state_hash()
	near.apply_mine(r3, "uA", near.sim.make_move(1600))
	near.rollback()
	ok(near.sim.state_hash() == h0, "a refused move is rolled back")


func _race() -> void:
	var r := _play_room(3)
	r["meta"]["mode"] = "race"
	r["race"] = {"uA": {"score": 900, "shots": 10, "left": 12, "done": true, "clear": false, "at": T0 + 50000},
			"uB": {"score": 400, "shots": 8, "left": 0, "done": true, "clear": true, "at": T0 + 70000},
			"uC": {"score": 1200, "shots": 6, "left": 20, "done": false, "clear": false, "at": T0 + 40000}}
	var rows := RoomLogic.race_rows(r)
	ok(rows[0]["uid"] == "uB" and rows[1]["uid"] == "uC" and rows[2]["uid"] == "uA", "race: clearing the board beats any score, then best score")
	ok(RoomLogic.race_over(r, T0 + 80000), "race ends as soon as someone clears the board")
	r["race"]["uB"]["clear"] = false
	ok(not RoomLogic.race_over(r, T0 + 80000) and RoomLogic.race_over(r, T0 + RoomLogic.RACE_MS), "otherwise it runs until everyone is done or time is up")
	r["race"]["uC"]["done"] = true
	ok(RoomLogic.race_over(r, T0 + 80000), "it ends when everyone still in is done")
	r["race"]["uC"]["done"] = false
	r["players"]["uC"]["left"] = true
	ok(RoomLogic.race_over(r, T0 + 80000), "a player who left isn't waited for")
	r["race"]["uA"]["clear"] = true
	r["race"]["uA"]["done"] = true
	r["race"]["uB"]["clear"] = true
	var rk := RoomLogic.race_ranking(r)
	ok(rk[0]["uid"] == "uA" and int(rk[0]["rank"]) == 1 and int(rk[1]["rank"]) == 2, "the earlier clear wins")
	r["race"]["uB"]["at"] = T0 + 50000
	r["race"]["uB"]["score"] = 900
	rk = RoomLogic.race_ranking(r)
	ok(int(rk[0]["rank"]) == 1 and int(rk[1]["rank"]) == 1 and RoomLogic.winners(rk).size() == 2, "a dead heat shares first place")


func _friends_and_wins() -> void:
	DirAccess.remove_absolute(Online.state_path)
	Online.load_state()
	var players := [{"uid": "me1", "nick": Online.nick_text(), "nk": Online.nick()},
			{"uid": "f1", "nick": "Brave Otter", "nk": {"a": 0, "b": 0}},
			{"uid": "f2", "nick": "Happy Parrot", "nk": {"a": 1, "b": 1}}]
	var ranking := [{"uid": "me1", "nick": "x", "rank": 1, "score": 900}, {"uid": "f1", "nick": "Brave Otter", "rank": 2, "score": 500},
			{"uid": "f2", "nick": "Happy Parrot", "rank": 3, "score": 100}]
	Online.record_match(ranking, players, "me1")
	var fr := Online.friends()
	ok(fr.size() == 2 and int(fr[0]["played"]) == 1 and int(fr[0]["won"]) == 1, "everyone you played becomes a friend, with your record against them")
	var ranking2 := [{"uid": "f1", "nick": "Brave Otter", "rank": 1, "score": 900}, {"uid": "me1", "nick": "x", "rank": 2, "score": 500}]
	Online.record_match(ranking2, players.slice(0, 2), "me1")
	var otter := {}
	for f in Online.friends():
		if f["uid"] == "f1":
			otter = f
	ok(int(otter["played"]) == 2 and int(otter["won"]) == 1 and int(otter["lost"]) == 1 and Online.friends()[0]["uid"] == "f1", "a rematch adds up; most recent friend first")
	var t := GameData.lb_wins_table()
	var me_row := {}
	var otter_row := {}
	for row in t:
		if row["name"] == GameData.lb_current():
			me_row = row
		if row["name"] == "Brave Otter":
			otter_row = row
	ok(int(me_row.get("wins", 0)) == 1 and int(me_row.get("played", 0)) == 2 and int(otter_row.get("wins", 0)) == 1, "online games count on the family Friends table (you: 1 win of 2)")
	ok(Online.online_wins("Brave Otter") == [1, 2], "the Friends table knows which games were online")
	var saved := FileAccess.get_file_as_string(Online.state_path)
	Online.load_state()
	ok(Online.friends().size() == 2 and FileAccess.get_file_as_string(Online.state_path) == saved, "friends and wins survive a restart")
	var junk := Online.sanitize({"nk": {"a": 500, "b": "x"}, "col": 99, "friends": {"z": "bad", "y": {"a": -3, "played": "7"}}, "wins": {"A": [9, 3], "B": "no"}, "room": "hello!"})
	ok(int(junk["nk"]["a"]) == 29 and int(junk["col"]) == 5 and junk["friends"].size() == 1 and int(junk["friends"]["y"]["a"]) == 0
			and junk["wins"]["A"] == [3, 3] and not junk["wins"].has("B") and junk["room"] == "", "a damaged online save is cleaned")
	Online.remember_room("KMNPQR")
	ok(Online.rejoin_code() == "KMNPQR", "the room in progress is remembered for Rejoin")
	Online.remember_room("")
	for i in 40:
		Online.record_match([{"uid": "me1", "rank": 1}, {"uid": "x%d" % i, "rank": 2}], [{"uid": "me1", "nick": "me"}, {"uid": "x%d" % i, "nick": "Tiny Owl", "nk": {"a": 20, "b": 15}}], "me1")
	ok(Online.friends().size() == Online.MAX_FRIENDS, "the friends list keeps the %d most recent" % Online.MAX_FRIENDS)


## Fills the open room without a network (what the stream would deliver).
func _fake_room(room: Dictionary, code: String = "KMNPQR") -> void:
	Online.room.code = code
	Online.room._on_changed("bp_rooms/" + code, room)


func _fits(root: Node, label: String) -> void:
	var vr := get_viewport().get_visible_rect().size
	var worst := 0.0
	var what := ""
	for n in root.find_children("*", "Control", true, false):
		var c := n as Control
		if not c.is_visible_in_tree() or c is ScrollContainer or c.get_parent() is ScrollContainer or _in_scroll(c):
			continue
		var r := c.get_global_rect()
		var over := maxf(r.end.x - vr.x, maxf(-r.position.x, r.end.y - vr.y))
		if over > worst:
			worst = over
			what = str(c.get_path()).get_file()
	ok(worst <= 1.0, "%s fits the screen (worst overflow %.0f px %s)" % [label, worst, what])


func _in_scroll(c: Node) -> bool:
	var p := c.get_parent()
	while p:
		if p is ScrollContainer:
			return true
		p = p.get_parent()
	return false


func _screens() -> void:
	Online.room.me() # guest not signed in: uid "" in tests
	Online.room.auth.state["uid"] = "uA"
	for size in [Vector2i(720, 1280), Vector2i(768 * 2, 1024 * 2)]:
		get_window().content_scale_size = Vector2i(720, 1280)
		get_viewport().size = size
		get_window().size = size
		await frames(2)
		var tag := "360 px phone" if size.x == 720 else "tablet"
		var s: Node = await goto("online")
		ok(s.find_child("Create", true, false) != null and s.find_child("Code", true, false) != null, "Play Online: make a room or join by code (%s)" % tag)
		_fits(s, "Play Online (%s)" % tag)
		(s.find_child("Code", true, false) as LineEdit).text = "https://bubble-pop-web-ten.vercel.app/?room=kmnpqr"
		(s.find_child("Code", true, false) as LineEdit).text_changed.emit((s.find_child("Code", true, false) as LineEdit).text)
		ok((s.find_child("Code", true, false) as LineEdit).text == "KMNPQR", "pasting a share link leaves just the code")
		var lobby_room := _room("lobby", 3)
		_fake_room(lobby_room)
		var l: Node = await goto("online_lobby")
		ok((l.find_child("Code", true, false) as Label).text == "K M N P Q R" and (l.find_child("Start", true, false) as Control).visible, "lobby: big code, Start for the host (%s)" % tag)
		ok(not (l.find_child("Start", true, false) as Button).disabled and (l.find_child("Seat1", true, false) as Label).text.begins_with("Lucky Koala"), "lobby lists who's in; two players can start")
		_fits(l, "lobby (%s)" % tag)
		var pr := _play_room(3)
		pr["meta"]["host"] = "uA"
		pr["state"]["turnAt"] = Time.get_unix_time_from_system() * 1000.0
		_fake_room(pr)
		await frames(4)
		var g: Node = get_tree().current_scene
		if g.name != "OnlineGame":
			g = await goto("online_game")
		await frames(4)
		ok(g.name == "OnlineGame" and g.started and g._chips.get_child_count() == 3, "the lobby moves on to the game when the host starts; 3 player chips (%s)" % tag)
		ok(g._can_shoot() and str(g._status.text).begins_with("Your turn"), "my turn first: I can shoot")
		_fits(g.hud, "game HUD and reactions (%s)" % tag)
		var top_px: float = g.world.to_global(Vector2(0, g.board.top_y)).y
		var react_y: float = g._react_bar.position.y
		var launcher_y: float = g.world.to_global(OnlineSim.LAUNCHER + Vector2(0, 80)).y
		ok(top_px > g._status.position.y + 30.0 and launcher_y <= react_y + 1.0, "board under the HUD, launcher above the reactions")
		g.queue_free()
		Online.last_result = {"mode": "turn", "players": RoomLogic.players(pr), "me": "uA", "code": "KMNPQR", "reason": "shots", "recorded": true,
				"ranking": [{"uid": "uB", "nick": "Clever Parrot", "col": 1, "score": 900, "rank": 1}, {"uid": "uA", "nick": "Happy Panda", "col": 0, "score": 700, "rank": 2},
					{"uid": "uC", "nick": "Lucky Dolphin", "col": 2, "score": 100, "rank": 3}]}
		var rs: Node = await goto("online_results")
		ok((rs.find_child("Winner", true, false) as Label).text == "Clever Parrot wins!" and rs.find_child("Rematch", true, false) != null, "results: the winner and Rematch (%s)" % tag)
		_fits(rs, "results (%s)" % tag)
		Online.room.code = ""
		Online.room.room = null
	get_viewport().size = Vector2i(720, 1280)
	get_window().size = Vector2i(720, 1280)
	var menu: Node = await goto("menu")
	ok(menu.find_child("PlayOnline", true, false) != null and menu.find_child("PlayWithFriends", true, false) != null, "the menu has Play Online next to Play with Friends")
	_fits(menu, "main menu")
	var sc: Node = await goto("scores")
	sc.show_mode("friends")
	var rows: Array = sc.rows()
	var has_online := false
	for r in rows:
		if str(r[2]).contains("online"):
			has_online = true
	ok(has_online, "Scores · Friends shows how many games were online")
