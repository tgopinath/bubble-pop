extends TestBase
## "Play with friends" (pass-and-play, 2-4 players on one phone): lineup
## checks, the seeded identical board, turn order (and rotation on a rematch),
## scoring, the results ranking (ties included), wins on the family
## leaderboard, and the full flow through the real screens: menu → setup →
## a turn each (handoff, no boosters) → results → Scores · Friends.
## Run:  godot --headless --path . res://tests/party_test.tscn


func _ready() -> void:
	await detach_from_scene()
	_lineup()
	_board()
	_turn_order()
	_ranking()
	_leaderboard()
	await _setup_screen()
	await _match_flow()
	await _layout()
	Party.current = null
	clear_test_save()
	finish()


func _lineup() -> void:
	ok(Party.validate(["Asha"], [0]) != "", "one player is not a match")
	ok(Party.validate(["A", "B", "C", "D", "E"], [0, 1, 2, 3, 4]) != "", "five players is too many")
	ok(Party.validate(["Asha", "  "], [0, 1]) != "", "every player needs a name")
	ok(Party.validate(["Asha", "asha"], [0, 1]) != "", "two players can't share a name (ignoring case)")
	ok(Party.validate(["Asha", "Ravi"], [2, 2]) != "", "two players can't share a colour")
	ok(Party.validate(["Asha", "Ravi"], [0, 9]) != "", "colours must be real ones")
	ok(Party.validate(["Asha", "Ravi", "Meena", "Kavin"], [0, 1, 2, 3]) == "", "four named players with their own colours can start")


func _board() -> void:
	var a := Party.create(["Asha", "Ravi"], [0, 1], 15, 4242)
	var b := Party.create(["X", "Y", "Z"], [3, 4, 5], 15, 4242)
	ok(a.level == b.level and a.board_def()["cells"] == b.board_def()["cells"], "the same seed gives the same board (level %d)" % a.level)
	var levels := {}
	var bad := 0
	for s in 200:
		var n := Party.board_for_seed(s)
		levels[n] = true
		if n < Party.POOL_FIRST or n > Party.POOL_LAST or Story.is_finale(n):
			bad += 1
	ok(bad == 0 and levels.size() > 40, "boards come from the hand levels, never a cage finale (%d different in 200 seeds)" % levels.size())
	var d := a.board_def()
	ok(int(d["moves"]) == 15 and str(d["objective"]["type"]) == "party" and (d["blockers"] as Array).is_empty()
			and int(d["drop_every"]) == 0 and not d.has("friend"), "the board gives everyone the shot budget, no barriers or dropping ceiling")
	ok(Party.create(["A", "B"], [0, 1], 99).shots == Party.DEFAULT_SHOTS and Party.create(["A", "B"], [0, 1], 10).shots == 10, "shot count is one of %s" % str(Party.SHOT_OPTIONS))


func _turn_order() -> void:
	var p := Party.create(["Asha", "Ravi", "Meena"], [0, 1, 2], 10, 7)
	var order: Array = []
	ok(p.current_index() == 0 and p.next_index() == 1 and not p.is_over(), "the first player listed starts")
	for i in 3:
		order.append(p.current_index())
		p.record_turn(100 * (i + 1), 10, false)
	ok(order == [0, 1, 2] and p.is_over() and p.current_index() == -1, "everyone plays once, in order %s" % str(order))
	p.record_turn(9999, 10, false)
	ok(p.results.size() == 3, "no turns are recorded after the match ends")
	var q := Party.create(["Asha", "Ravi", "Meena"], [0, 1, 2], 10, 7, 1)
	order = []
	while not q.is_over():
		order.append(q.current_index())
		if q.current_index() == 2:
			ok(q.next_index() == 0, "after the last listed player it wraps round")
		q.record_turn(50, 10, false)
	ok(order == [1, 2, 0], "a match can start from any player %s" % str(order))
	var r := p.rematch(8)
	ok(r.start == 1 and r.players == p.players and r.shots == 10 and r.turn == 0 and r.results.is_empty(), "a rematch keeps the players and passes first go to the next one")
	ok(r.rematch().rematch().start == 0, "first go keeps rotating and wraps round")


func _ranking() -> void:
	var p := Party.create(["Asha", "Ravi", "Meena", "Kavin"], [0, 1, 2, 3], 15, 3)
	p.record_turn(1200, 15, false)
	ok(p.leader_score() == 1200, "score to beat follows the leader")
	p.record_turn(1800, 15, false)
	p.record_turn(-40, 99, false) # clamped
	p.record_turn(1500, 15, false)
	ok(int(p.results[2]["score"]) == 0 and int(p.results[2]["shots_used"]) == 15, "scores and shots are clamped")
	var names: Array = []
	for row in p.ranking():
		names.append([row["rank"], row["name"]])
	ok(names == [[1, "Ravi"], [2, "Kavin"], [3, "Asha"], [4, "Meena"]], "highest score ranks first %s" % str(names))
	ok(p.winners() == ["Ravi"], "one winner")

	var t := Party.create(["A", "B", "C", "D"], [0, 1, 2, 3], 15, 3)
	t.record_turn(900, 15, false)
	t.record_turn(1400, 12, true)
	t.record_turn(1400, 9, true)
	t.record_turn(900, 15, false)
	var rk := t.ranking()
	ok(rk[0]["name"] == "C" and rk[1]["name"] == "B" and rk[0]["rank"] == 1 and rk[1]["rank"] == 2, "equal scores: clearing the board in fewer shots ranks higher")
	ok(rk[2]["rank"] == 3 and rk[3]["rank"] == 3, "a full tie shares the place (%s, %s)" % [rk[2]["rank"], rk[3]["rank"]])
	var u := Party.create(["A", "B", "C"], [0, 1, 2], 15, 3)
	u.record_turn(700, 15, false)
	u.record_turn(700, 15, false)
	u.record_turn(300, 15, false)
	ok(u.winners() == ["A", "B"] and u.ranking()[2]["rank"] == 3, "a tie for first gives two winners and the next is 3rd")
	ok(Party.create(["A", "B"], [0, 1]).winners().is_empty(), "no winner before the match ends")


func _leaderboard() -> void:
	clear_test_save()
	GameData.load_game()
	ok(GameData.lb_wins_table().is_empty(), "a new phone has no friends matches")
	GameData.lb_record_match(["Asha", "Ravi", "Meena"], ["Ravi"])
	GameData.lb_record_match(["Asha", "Ravi"], ["Asha", "Ravi"]) # tie
	GameData.lb_record_match(["Asha", "Meena"], ["Meena"])
	var t := GameData.lb_wins_table()
	ok(t.size() == 3 and t[0]["name"] == "Ravi" and int(t[0]["wins"]) == 2 and int(t[0]["played"]) == 2, "wins table: most wins first, matches counted %s" % str(t))
	ok(t[1]["name"] == "Meena" and t[2]["name"] == "Asha" and int(t[2]["wins"]) == 1 and int(t[2]["played"]) == 3, "equal wins: fewer matches ranks higher")
	GameData.save_game()
	GameData.data = {}
	GameData.load_game()
	ok(GameData.lb_wins_table() == t, "match wins survive a reload")
	GameData.data["lb"]["wins"] = {"Zed": [5, 3], "": [1, 1], "Bad": "x", "None": [0, 0], "Ok\n\"": [1, 2]}
	GameData.save_game()
	GameData.load_game()
	var w: Dictionary = GameData.data["lb"]["wins"]
	ok(w.keys().size() == 2 and w["Zed"] == [3, 3] and w.has("Ok"), "junk wins are cleaned (wins never above matches) %s" % str(w))
	for i in 30:
		GameData.lb_record_match(["Kid %d" % i, "Zed"], ["Kid %d" % i])
	ok((GameData.data["lb"]["wins"] as Dictionary).size() == GameData.LB_WIN_NAMES, "the tally keeps the top %d names" % GameData.LB_WIN_NAMES)
	GameData.lb_add_player("Zed")
	GameData.lb_remove_player("Zed")
	ok(not (GameData.data["lb"]["wins"] as Dictionary).has("Zed"), "removing a family player removes their wins")
	GameData.reset_progress()
	ok(GameData.lb_wins_table().is_empty(), "Reset Progress clears match wins like other scores")


func _setup_screen() -> void:
	clear_test_save()
	GameData.load_game()
	GameData.lb_add_player("Amma")
	var menu: Node = await goto("menu")
	var btn := menu.find_child("PlayWithFriends", true, false) as AnimButton
	ok(btn != null and btn.is_visible_in_tree(), "the main menu has Play with Friends")
	btn.pressed.emit()
	await frames(3)
	while Router.is_busy():
		await frames(1)
	await frames(3)
	var s: Node = get_tree().current_scene
	ok(s.name == "PlayWithFriends" and s.count == 2, "it opens the setup screen with 2 players")
	ok(s.lineup() == ["Player 1", "Amma"], "names are filled in from the family's players %s" % str(s.lineup()))
	s.set_count(4)
	await frames(2)
	ok(s._rows.get_child_count() == 4 and s.lineup() == ["Player 1", "Amma", "Player 3", "Player 4"], "4 players: 4 name rows")
	s.set_count(9)
	ok(s.count == 4, "no more than 4")
	var cols := {}
	for i in 4:
		cols[int(s.colors[i])] = true
	ok(cols.size() == 4, "everyone starts with their own colour")
	s.colors[0] = 4 # violet; players 1-3 have 1, 2, 3
	s.cycle_color(0)
	ok(int(s.colors[0]) == 5, "tapping a colour moves to the next one nobody has")
	s.cycle_color(0)
	ok(int(s.colors[0]) == 0, "...and skips the taken ones")
	s.set_count(3)
	await frames(2)
	(s._edits[0] as LineEdit).text = "Asha"
	(s._edits[1] as LineEdit).text = "asha"
	(s._edits[2] as LineEdit).text = "Meena"
	(s.find_child("Start", true, false) as AnimButton).pressed.emit()
	await frames(3)
	ok(get_tree().current_scene == s and Party.current == null, "a duplicate name is refused and the setup stays open")
	(s._edits[1] as LineEdit).text = "Ravi"
	s.set_shots(10)
	(s.find_child("Start", true, false) as AnimButton).pressed.emit()
	await frames(3)
	while Router.is_busy():
		await frames(1)
	await frames(3)
	ok(Party.current != null and Party.current.shots == 10 and Party.current.players.size() == 3
			and Party.current.player_name(1) == "Ravi", "Start begins a 3-player, 10-shot match")
	ok(get_tree().current_scene.name == "Game", "and opens the board")


func _handoff_modal() -> Modal:
	for m in Router.modal_stack:
		if is_instance_valid(m) and (m as Node).find_child("TurnName", true, false):
			return m
	return null


func _press(m: Node, button_name: String) -> void:
	(m.find_child(button_name, true, false) as AnimButton).pressed.emit()


## Waits for a Router.go() started by a button press to finish.
func _settle() -> Node:
	await frames(3)
	while Router.is_busy():
		await frames(1)
	await frames(3)
	return get_tree().current_scene


func _match_flow() -> void:
	# fresh, known match so the flow is deterministic
	Party.current = Party.create(["Asha", "Ravi", "Meena"], [0, 1, 2], 10, 555)
	var p := Party.current
	var g: Node = await goto("game")
	var hm := _handoff_modal()
	ok(hm != null and (hm.find_child("TurnName", true, false) as Label).text == "Asha", "turn 1: the handoff card names Asha")
	ok(g.state == g.St.INTRO, "the board waits until the player taps start")
	ok(not g.hud._booster_btns[0].visible and not g.use_booster("bomb"), "no power bubbles in a friends match")
	ok(g.hud.level_lbl.text == "ASHA" and g.moves == 10 and g.level == p.level, "the HUD shows whose turn it is and the 10 shots")
	var first_shots: Array = [g.queue[0].duplicate(), g.queue[1].duplicate()]
	_press(hm, "StartTurn")
	await secs(0.3)
	ok(g.state == g.St.AIM, "tapping start hands over the board")
	# Asha clears the board without firing: full shot bonus
	g.board.drop(g.board.grid.keys())
	g.score = 1000
	g.state = g.St.RESOLVE
	g._finish_turn()
	await secs(1.2)
	ok(p.turn == 1 and int(p.results[0]["score"]) == 1000 + 10 * GC.MOVE_BONUS and bool(p.results[0]["cleared"]),
			"clearing the board scores the unused shots (%d)" % int(p.results[0]["score"]))
	var end_card: Modal = Router.modal_stack.back()
	var nt := end_card.find_child("NextTurn", true, false) as AnimButton
	ok(nt != null and nt.text == "Pass to Ravi", "the turn card passes to the next player")
	nt.pressed.emit()
	g = await _settle()
	hm = _handoff_modal()
	ok(hm != null and (hm.find_child("TurnName", true, false) as Label).text == "Ravi" and g.hud.level_lbl.text == "RAVI", "turn 2 is Ravi's")
	ok(g.queue[0] == first_shots[0] and g.queue[1] == first_shots[1] and g.board.grid.size() > 0, "Ravi gets the same fresh board and the same first shots")
	ok(g._objective_line().contains("to beat 1200"), "the HUD shows the score to beat (%s)" % g._objective_line())
	_press(hm, "StartTurn")
	await secs(0.3)
	ok(g.fire_at_angle(deg_to_rad(-90.0)) and g.moves == 9, "a shot uses one of the 10")
	while g.state != g.St.AIM and g.state != g.St.DONE:
		await frames(2)
	# Ravi runs out of shots
	g.score = 1500
	g.moves = 0
	g.state = g.St.RESOLVE
	g._finish_turn()
	await secs(1.2)
	ok(p.turn == 2 and int(p.results[1]["score"]) == 1500 and not bool(p.results[1]["cleared"]), "running out of shots ends the turn with the score kept")
	_press(Router.modal_stack.back(), "NextTurn")
	g = await _settle()
	hm = _handoff_modal()
	_press(hm, "StartTurn")
	await secs(0.3)
	g.score = 600
	g.moves = 0
	g.state = g.St.RESOLVE
	g._finish_turn()
	await secs(1.2)
	nt = Router.modal_stack.back().find_child("NextTurn", true, false)
	ok(p.is_over() and nt.text == "See Results", "after the last player: See Results")
	nt.pressed.emit()
	var res: Node = await _settle()
	ok(res.name == "PartyResults" and res.rows() == [[1, "Ravi", 1500], [2, "Asha", 1200], [3, "Meena", 600]], "results rank everyone %s" % str(res.rows()))
	ok((res.find_child("Winner", true, false) as Label).text == "Ravi wins!", "the winner is announced")
	var t := GameData.lb_wins_table()
	ok(t.size() == 3 and t[0]["name"] == "Ravi" and int(t[0]["wins"]) == 1 and int(t[1]["played"]) == 1, "the win goes on the family leaderboard")
	_press(res, "Rematch")
	g = await _settle()
	ok(Party.current != p and Party.current.start == 1 and Party.current.player_name(Party.current.current_index()) == "Ravi"
			and g.hud.level_lbl.text == "RAVI", "Rematch: a new board and Ravi goes first")
	# leaving mid-match from the pause menu
	hm = _handoff_modal()
	_press(hm, "StartTurn")
	await secs(0.3)
	g.on_back()
	await frames(3)
	ok(get_tree().paused and Router.modal_stack.size() == 1, "back pauses the turn")
	get_tree().paused = false
	Router.modal_stack.back().close()
	await secs(0.3)
	ok(GameData.load_resume().is_empty(), "a friends match never writes a level-resume snapshot")
	GameData.lb_record_match(["Asha"], [])
	var sc: Node = await goto("scores")
	sc.show_mode("friends")
	var r: Array = sc.rows()
	ok(r.size() == 3 and r[0][1] == "Ravi" and str(r[0][2]).begins_with("1 win"), "Scores · Friends tab lists match wins %s" % str(r))


## Fits the smallest phone (360x640 → the 720x1280 design size) and a tablet.
func _layout() -> void:
	var w := get_window()
	var orig := w.size
	for sz in [Vector2i(360, 640), Vector2i(768, 1024)]:
		w.size = sz
		await frames(4)
		Party.current = null
		var s: Node = await goto("party")
		s.set_count(4)
		await frames(4)
		var vr: Rect2 = s.get_viewport_rect()
		var start := (s.find_child("Start", true, false) as Control).get_global_rect()
		var last := (s._edits[3] as Control).get_global_rect()
		ok(vr.encloses(start) and vr.encloses(last) and last.end.y < start.position.y, "%dx%d: setup with 4 players fits (viewport %dx%d, start ends at %d)" % [sz.x, sz.y, int(vr.size.x), int(vr.size.y), int(start.end.y)])
		var p := Party.create(["Asha", "Ravi", "Meena", "Kavin"], [0, 1, 2, 3], 15, 9)
		for i in 4:
			p.record_turn(1000 + i * 10, 15, false)
		Party.current = p
		var res: Node = await goto("party_results")
		await frames(3)
		var menu := (res.find_child("Rematch", true, false) as Control).get_global_rect()
		ok(vr.encloses(menu) and res._list.get_child_count() == 4, "%dx%d: results with 4 players fit" % [sz.x, sz.y])
	w.size = orig
	await frames(3)
