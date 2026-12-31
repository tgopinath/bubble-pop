extends TestBase
## A headless friend for trying online play by hand (or from a browser tab):
## makes a Turn battle room (2 players, 10 shots), writes its code to
## <dir>/code.txt, waits for one player to join and for <dir>/go to appear,
## starts, plays its own turns with the aiming bot, sends a reaction, and
## exits when the match is over. Needs the emulators (see tests/e2e/).
##   godot --headless --path . res://tests/online_bot.tscn -- dir=/tmp/x online_db=... online_auth=... online_ns=...

var dir := "/tmp"
var tm := TurnMatch.new()
var rng := RandomNumberGenerator.new()


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("dir="):
			dir = a.substr(4)
	get_tree().create_timer(900.0, true).timeout.connect(func() -> void: get_tree().quit(2))
	await detach_from_scene()
	GameData.save_path = "user://bot_save.json"
	Online.auth.forget()
	rng.seed = 21
	var r: Dictionary = await Online.room.create("turn", 10, 2, {"a": 4, "b": 0}, 3) # Swift Otter
	ok(r.has("code"), "bot: room %s" % str(r))
	var f := FileAccess.open(dir.path_join("code.txt"), FileAccess.WRITE)
	f.store_string(str(r.get("code", "")))
	f.close()
	while RoomLogic.present(Online.room.room).size() < 2:
		await secs(0.3)
	print("bot: a player joined")
	while not FileAccess.file_exists(dir.path_join("go")):
		await secs(0.3)
	ok(await Online.room.start(), "bot: started")
	while RoomLogic.phase(Online.room.room) != "play":
		await secs(0.1)
	var me := Online.room.me()
	tm.begin(OnlineSim.make_board(self), Online.room.room)
	var reacted := false
	while not tm.sim.over:
		await secs(0.2)
		var room: Variant = Online.room.room
		var m := tm.next_move(room)
		while not m.is_empty():
			tm.apply_remote(room, m)
			m = tm.next_move(room)
		if tm.sim.over or tm.sim.seq != RoomLogic.seq(room):
			continue
		if RoomLogic.current_uid(room) == me:
			await secs(1.2)
			var mine := tm.apply_mine(room, me, tm.sim.make_move(tm.sim.bot_angle(rng)))
			if not await Online.room.send(mine["update"]):
				tm.rollback()
			elif not reacted:
				reacted = true
				await secs(0.4)
				Online.room.react(2)
		elif RoomLogic.timer_action(room, me, Online.room.server_now()) == "skip_other":
			var sk := tm.apply_mine(room, me, {"skip": true})
			if not await Online.room.send(sk["update"]):
				tm.rollback()
	print("bot: match over, hash %s, scores %s" % [tm.sim.state_hash(), str(tm.sim.scores)])
	await secs(2.0)
	finish()
