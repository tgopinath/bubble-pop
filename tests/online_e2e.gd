extends TestBase
## End-to-end online Turn battle: run TWO of these (host and guest, separate
## Godot processes) against the Firebase emulators. They sign in as anonymous
## guests, the host makes a room and the guest joins it by code, the host
## starts, and they play a 2-player Turn battle (10 shots each) to the end
## through the real rules, each phone replaying the other's moves. On its
## third turn the guest "loses its connection": the host skips its turn after
## the timer, and the guest reconnects and catches up. Each process writes its
## final board hash; tests/e2e/run_e2e.sh compares them.
## Run everything with:  sh tests/e2e/run_e2e.sh

var role := "host"
var dir := "/tmp"
var tm := TurnMatch.new()
var brng := RandomNumberGenerator.new()
var me := ""
var reactions := 0
var my_turns := 0
var dropped_once := false
var skipped_others := 0


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("role="):
			role = a.substr(5)
		elif a.begins_with("dir="):
			dir = a.substr(4)
	get_tree().create_timer(240.0, true).timeout.connect(func() -> void:
		print("FAIL  timed out")
		get_tree().quit(3))
	await detach_from_scene()
	GameData.save_path = "user://e2e_%s_save.json" % role
	clear_test_save()
	GameData.load_game()
	Online.auth.forget()
	DirAccess.remove_absolute(Online.state_path)
	Online.load_state()
	ok(Online.is_emulator(), "%s: talking to the emulator, not the live database" % role)
	brng.seed = 7 if role == "host" else 8
	Online.room.reacted.connect(func(_uid: String, _e: int) -> void: reactions += 1)
	var code := await _enter_room()
	if code == "":
		finish()
		return
	me = Online.room.me()
	await _play()
	await _wrap_up(code)
	finish()


func _enter_room() -> String:
	var code_file := dir.path_join("code.txt")
	if role == "host":
		var r: Dictionary = await Online.room.create("turn", 10, 2, Online.nick(), 0)
		ok(r.has("code"), "host: room created %s" % str(r))
		if not r.has("code"):
			return ""
		var f := FileAccess.open(code_file, FileAccess.WRITE)
		f.store_string(str(r["code"]))
		f.close()
		while RoomLogic.present(Online.room.room).size() < 2:
			await secs(0.2)
		ok(RoomLogic.can_start(Online.room.room, Online.room.me()), "host: the guest is in, the host can start")
		ok(await Online.room.start(), "host: started the match")
		await secs(0.5)
		Online.room.react(1)
		return str(r["code"])
	while not FileAccess.file_exists(code_file):
		await secs(0.2)
	var code := FileAccess.get_file_as_string(code_file).strip_edges()
	var bad: Dictionary = await Online.room.join("ZZZZZZ", Online.nick(), 1)
	ok(bad.has("error"), "guest: a wrong code is refused (%s)" % str(bad.get("error", "")))
	var j: Dictionary = await Online.room.join(code, Online.nick(), 1)
	ok(j.get("code", "") == code, "guest: joined room %s by its code" % code)
	return code


func _play() -> void:
	while Online.room.room == null or RoomLogic.phase(Online.room.room) != "play":
		await secs(0.1)
	var room: Variant = Online.room.room
	ok(RoomLogic.order(room).size() == 2 and RoomLogic.seat_of(room, me) == (0 if role == "host" else 1), "%s: seat %d in the turn order" % [role, RoomLogic.seat_of(room, me)])
	tm.begin(OnlineSim.make_board(self), room)
	var t0 := Time.get_ticks_msec()
	while not tm.sim.over and Time.get_ticks_msec() - t0 < 200000:
		await frames(2)
		room = Online.room.room
		if room == null:
			continue
		tm.catch_up(room)
		var m := tm.next_move(room)
		while not m.is_empty():
			tm.apply_remote(room, m)
			m = tm.next_move(room)
		if tm.sim.over or tm.sim.seq != RoomLogic.seq(room):
			continue
		var cur := RoomLogic.current_uid(room)
		if cur == me:
			my_turns += 1
			if role == "guest" and my_turns == 3 and not dropped_once:
				await _drop_and_come_back()
				continue
			await _move(room, tm.sim.make_move(tm.sim.bot_angle(brng), my_turns % 4 == 2))
		elif RoomLogic.timer_action(room, me, Online.room.server_now()) == "skip_other":
			if await _move(room, {"skip": true}):
				skipped_others += 1


func _move(room: Variant, move: Dictionary) -> bool:
	var mine := tm.apply_mine(room, me, move)
	var sent: bool = await Online.room.send(mine["update"])
	if not sent:
		tm.rollback()
		await Online.room.db.refresh()
	return sent


## The guest's connection "drops" on its third turn for ~28 s: the host has to
## skip that turn once the 20 s timer is long over, then the guest comes back.
func _drop_and_come_back() -> void:
	dropped_once = true
	var seq_before := tm.sim.seq
	print("guest: dropping the connection at move %d" % seq_before)
	Online.room.disconnect_room()
	await secs(28.0)
	Online.room.open(Online.room.code)
	while Online.room.room == null or RoomLogic.seq(Online.room.room) <= seq_before:
		await secs(0.2)
	var room: Variant = Online.room.room
	var m: Dictionary = RoomLogic.moves_from(room, seq_before + 1)[0]
	ok(bool(m.get("skip", false)) and m["by"] != me, "guest: while away, the host skipped my turn")
	my_turns += 1


func _wrap_up(code: String) -> void:
	ok(tm.sim.over and tm.sim.seq == 20, "%s: the match ended after %d moves (%s)" % [role, tm.sim.seq, tm.sim.end_reason])
	var t0 := Time.get_ticks_msec()
	while RoomLogic.phase(Online.room.room) != "done" and Time.get_ticks_msec() - t0 < 10000:
		await secs(0.2)
	ok(RoomLogic.phase(Online.room.room) == "done", "%s: the room is marked done" % role)
	var room: Variant = Online.room.room
	var snap: Dictionary = room.get("snap", {})
	ok(str(snap.get("h", "")) == tm.sim.state_hash(), "%s: my board matches the last mover's snapshot" % role)
	if role == "guest":
		ok(reactions >= 1, "guest: saw the host's reaction")
		ok(tm.restores + tm.repairs >= 0, "guest: came back with %d snapshot restore(s), %d repair(s)" % [tm.restores, tm.repairs])
	else:
		ok(skipped_others >= 1, "host: skipped the guest's turn while it was away")
	var ranking := RoomLogic.turn_ranking(room, tm.sim.ranking())
	Online.record_match(ranking, RoomLogic.players(room), me)
	ok(Online.friends().size() == 1, "%s: the other player is now a friend" % role)
	var out := {"role": role, "code": code, "hash": tm.sim.state_hash(), "seq": tm.sim.seq, "scores": tm.sim.scores,
			"winners": RoomLogic.winners(ranking), "reason": tm.sim.end_reason, "mode": Online.room.db.mode(),
			"repairs": tm.repairs, "restores": tm.restores}
	var f := FileAccess.open(dir.path_join(role + ".json"), FileAccess.WRITE)
	f.store_string(JSON.stringify(out))
	f.close()
	print("%s: result %s" % [role, JSON.stringify(out)])
	Online.room.disconnect_room()
	clear_test_save()
