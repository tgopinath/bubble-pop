extends TestBase
## Screenshots of online play against the Firebase emulators: this window is
## one player, a second guest ("the bot", its own sign-in and room connection
## in the same process) is the friend. Saves PNGs of Play Online, the lobby
## after the friend joined, a Turn battle turn in progress (with a reaction),
## the results, and a Race in progress.
## Run (windowed, needs the emulators):  sh tests/e2e/run_tour.sh <out dir>

var out_dir := "user://"
var bot_auth: GuestAuth
var bot: OnlineRoom
var bot_tm: TurnMatch
var bot_rng := RandomNumberGenerator.new()
var bot_busy := false


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("out="):
			out_dir = a.substr(4)
	get_tree().create_timer(300.0, true).timeout.connect(func() -> void: get_tree().quit(2))
	await detach_from_scene()
	GameData.save_path = "user://tour_online_save.json"
	clear_test_save()
	GameData.load_game()
	Online.auth.forget()
	DirAccess.remove_absolute(Online.state_path)
	Online.load_state()
	Online.state["nk"] = {"a": 1, "b": 2} # Happy Parrot
	Online.state["col"] = 1
	_make_bot()
	bot_rng.seed = 3

	var hub: Node = await goto("online")
	await secs(0.6)
	await _snap("online-1-create-join.png")

	# a Turn battle with the bot
	hub.set_mode("turn")
	hub.set_shots(10)
	hub.set_max(2)
	hub.create_room()
	while Router.current_key != "online_lobby":
		await frames(2)
	await secs(0.5)
	var j: Dictionary = await bot.join(Online.room.code, {"a": 4, "b": 0}, 3) # Swift Otter
	ok(j.has("code"), "the friend joined %s" % Online.room.code)
	while RoomLogic.present(Online.room.room).size() < 2:
		await frames(2)
	await secs(0.8)
	await _snap("online-2-lobby.png")
	var lobby: Node = get_tree().current_scene
	lobby.start()
	while Router.current_key != "online_game" or Router.is_busy():
		await frames(2)
	await secs(0.6)
	var g: Node = get_tree().current_scene
	ok(g.started, "the game started on both phones")
	# my first shot, then the friend's, then aim the next one for the picture
	await _my_shot(g)
	await _bot_turns()
	while not g._can_shoot():
		await frames(2)
	await secs(0.5)
	bot.react(2)
	g._aim_at(Vector2(250, 600))
	await secs(0.5)
	await _snap("online-3-turn.png")
	# play it out
	var guard := 0
	while Router.current_key == "online_game" and guard < 4000:
		guard += 1
		await frames(2)
		await _bot_turns()
		if g._can_shoot():
			await secs(0.15)
			g.fire(deg_to_rad(g.sim.bot_angle(bot_rng) / OnlineSim.Q - 180.0))
	while Router.current_key != "online_results" or Router.is_busy():
		await frames(2)
	await secs(0.8)
	ok(get_tree().current_scene.name == "OnlineResults", "the match ended on the results screen")
	await _snap("online-4-results.png")

	# a Race
	Online.room.leave()
	bot.leave()
	hub = await goto("online")
	hub.set_mode("race")
	hub.set_shots(10)
	hub.create_room()
	while Router.current_key != "online_lobby":
		await frames(2)
	await bot.join(Online.room.code, {"a": 4, "b": 0}, 3)
	while RoomLogic.present(Online.room.room).size() < 2:
		await frames(2)
	await secs(0.3)
	get_tree().current_scene.start()
	while Router.current_key != "online_game" or Router.is_busy():
		await frames(2)
	await secs(0.5)
	g = get_tree().current_scene
	var race := OnlineSim.new()
	var rb := OnlineSim.make_board(self)
	rb.visible = false
	race.start(rb, int(RoomLogic.meta(bot.room).get("seed", 0)), 1, 10)
	for k in 4:
		await _race_bot_shot(race)
		while not g._can_shoot():
			await frames(2)
		g.fire(deg_to_rad(g.sim.bot_angle(bot_rng) / OnlineSim.Q - 180.0))
		await secs(0.9)
	await secs(0.6)
	await _snap("online-5-race.png")
	while not race.over:
		await _race_bot_shot(race)
	guard = 0
	while Router.current_key == "online_game" and guard < 3000:
		guard += 1
		await frames(2)
		if g._can_shoot():
			g.fire(deg_to_rad(g.sim.bot_angle(bot_rng) / OnlineSim.Q - 180.0))
			await secs(0.7)
	while Router.current_key != "online_results" or Router.is_busy():
		await frames(2)
	await secs(0.8)
	await _snap("online-6-race-results.png")
	Online.room.leave()
	bot.leave()
	clear_test_save()
	finish()


func _make_bot() -> void:
	bot_auth = GuestAuth.new()
	add_child(bot_auth)
	bot_auth.use_emulator(Online.auth.identity_url.split("//")[1].split("/")[0])
	bot_auth.state_path = "user://tour_bot_guest.json"
	bot_auth.forget()
	bot = OnlineRoom.new()
	add_child(bot)
	bot.setup(bot_auth)
	bot.db.use_emulator(Online.room.db.db_url.split("//")[1], Online.room.db.ns)


func _my_shot(g: Node) -> void:
	while not g._can_shoot():
		await frames(2)
	g.fire(deg_to_rad(-100.0))
	while g.sending or g.animating:
		await frames(2)


## Plays the bot's turns (it keeps its own copy of the board, like a phone).
func _bot_turns() -> void:
	if bot_busy or bot.room == null or RoomLogic.phase(bot.room) != "play":
		return
	bot_busy = true
	if bot_tm == null:
		bot_tm = TurnMatch.new()
		var b := OnlineSim.make_board(self)
		b.visible = false
		bot_tm.begin(b, bot.room)
	var room: Variant = bot.room
	var m := bot_tm.next_move(room)
	while not m.is_empty():
		bot_tm.apply_remote(room, m)
		m = bot_tm.next_move(room)
	if not bot_tm.sim.over and bot_tm.sim.seq == RoomLogic.seq(room) and RoomLogic.current_uid(room) == bot.me():
		await secs(0.4)
		var mine := bot_tm.apply_mine(room, bot.me(), bot_tm.sim.make_move(bot_tm.sim.bot_angle(bot_rng)))
		if not await bot.send(mine["update"]):
			bot_tm.rollback()
		await secs(0.3)
	bot_busy = false


func _race_bot_shot(race: OnlineSim) -> void:
	if race.over:
		return
	race.apply(race.make_move(race.bot_angle(bot_rng)))
	await bot.send_race(int(race.scores[0]), int(race.used[0]), race.board.count_colored(), race.over, race.end_reason == "cleared")


func _snap(name: String) -> void:
	await frames(4)
	# draw now even if the window is covered (the OS then skips drawing)
	RenderingServer.force_draw(false)
	RenderingServer.force_draw(false)
	var img := get_viewport().get_texture().get_image()
	img.save_png(out_dir.path_join(name))
	print("saved ", out_dir.path_join(name), " ", img.get_size(), " frames drawn ", Engine.get_frames_drawn(), " process frames ", Engine.get_process_frames(), " can draw ", DisplayServer.window_can_draw())
