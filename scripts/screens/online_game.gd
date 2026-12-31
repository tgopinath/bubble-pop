extends Node2D
## Online match screen, for both modes:
##   Turn battle  one shared board, players take turns (20 s each); every
##                phone replays the same moves (TurnMatch / OnlineSim)
##   Race         everyone plays their own copy of the same seeded board at
##                once; the others' scores and bubbles left show live
## Fixed reactions along the bottom, no chat. The board sits in the 720x1280
## design frame (scaled down on short screens), so it is the same on every
## phone, whatever its size.

const REACT_COOLDOWN := 1.2

var room: Variant = null
var me := ""
var mode := "turn"
var tm := TurnMatch.new()
var sim: OnlineSim # tm.sim in a turn battle, this phone's own board in a race
var started := false
var finished := false
var animating := false
var sending := false
var aiming := false
var swap := false
var aim_angle := -PI / 2.0
var race_sent_done := false
var vw := 720.0
var vh := 1280.0

var world: Node2D
var board: Board
var shooter: Shooter
var fx: FX
var hud: Control
var _chips: HBoxContainer
var _chip_by_uid := {}
var _status: Label
var _timer_bar: ColorRect
var _timer_back: ColorRect
var _react_bar: HBoxContainer
var _react_cd := 0.0
var _swap_btn: Button


func _ready() -> void:
	me = Online.room.me()
	var vr := get_viewport_rect().size
	vw = vr.x
	vh = vr.y
	_build()
	Online.room.updated.connect(_on_room)
	Online.room.reacted.connect(_on_reacted)
	_on_room(Online.room.room)


func _build() -> void:
	var bg := CanvasLayer.new()
	bg.layer = -10
	add_child(bg)
	bg.add_child(NavyBackground.new())
	var st := UI.safe_top()
	# the 720 x ~1180 design frame (board + launcher), scaled to fit between the HUD and the reactions
	var s := minf(1.0, minf(vw / 720.0, (vh - st - 104.0) / 1180.0))
	world = Node2D.new()
	world.scale = Vector2(s, s)
	world.position = Vector2((vw - 720.0 * s) * 0.5, st + 2.0)
	add_child(world)
	board = OnlineSim.make_board(world)
	shooter = Shooter.new()
	shooter.position = OnlineSim.LAUNCHER
	shooter.glyph = bool(GameData.setting("colorblind"))
	world.add_child(shooter)
	fx = FX.new()
	world.add_child(fx)
	fx.setup(720.0, 1280.0, board.origin_x, board.origin_x + board.width)

	var layer := CanvasLayer.new()
	layer.layer = 5
	add_child(layer)
	hud = Control.new()
	hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(hud)
	var top := Panel.new()
	top.add_theme_stylebox_override("panel", UI.panel_style(Color(0.06, 0.09, 0.22, 0.92), 26, 0))
	top.position = Vector2(10, st + 6)
	top.size = Vector2(vw - 20, 160 * s)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(top)
	var back := UI.icon_button("back", UI.CARD_LIGHT, 72.0)
	back.position = Vector2(18, st + 14)
	back.pressed.connect(confirm_leave)
	hud.add_child(back)
	_chips = HBoxContainer.new()
	_chips.position = Vector2(100, st + 12)
	_chips.size = Vector2(vw - 116, 84)
	_chips.add_theme_constant_override("separation", 8)
	_chips.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(_chips)
	_status = UI.label("Connecting…", 28, UI.TEXT)
	_status.name = "Status"
	_status.position = Vector2(20, st + 6 + 160 * s - 64)
	_status.size = Vector2(vw - 40, 36)
	_status.clip_text = true
	hud.add_child(_status)
	_timer_back = ColorRect.new()
	_timer_back.color = Color(1, 1, 1, 0.1)
	_timer_back.position = Vector2(30, st + 6 + 160 * s - 20)
	_timer_back.size = Vector2(vw - 60, 8)
	_timer_back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(_timer_back)
	_timer_bar = ColorRect.new()
	_timer_bar.color = UI.GREEN
	_timer_bar.position = _timer_back.position
	_timer_bar.size = _timer_back.size
	_timer_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(_timer_bar)

	# tap the next bubble to swap (sent with the shot as "sw")
	_swap_btn = Button.new()
	_swap_btn.flat = true
	_swap_btn.focus_mode = Control.FOCUS_NONE
	var np := world.position + (OnlineSim.LAUNCHER + shooter.next_offset) * s
	_swap_btn.size = Vector2(100, 100) * s
	_swap_btn.position = np - _swap_btn.size * 0.5
	_swap_btn.pressed.connect(func() -> void:
		if _can_shoot():
			swap = not swap
			shooter.swapped()
			Audio.play("swap")
			_sync_shooter())
	hud.add_child(_swap_btn)

	_react_bar = HBoxContainer.new()
	_react_bar.name = "Reactions"
	_react_bar.add_theme_constant_override("separation", 10)
	var n := RoomLogic.REACTIONS.size()
	var bw := minf(84.0, (vw - 40.0 - 10.0 * (n - 1)) / n)
	_react_bar.size = Vector2(n * bw + (n - 1) * 10.0, bw)
	_react_bar.position = Vector2((vw - _react_bar.size.x) * 0.5, vh - bw - 14.0)
	for i in n:
		var b := UI.button("", Color(0.13, 0.19, 0.42), Vector2(bw, bw), 20)
		b.name = "React%d" % i
		var face := ReactionFace.make(i, bw * 0.62)
		face.position = Vector2(bw * 0.19, bw * 0.19)
		b.add_child(face)
		b.pressed.connect(func() -> void: send_reaction(i))
		_react_bar.add_child(b)
	hud.add_child(_react_bar)


# ---------------------------------------------------------------- room updates

func _on_room(r: Variant) -> void:
	if r == null or not is_inside_tree():
		return
	room = r
	mode = RoomLogic.mode(room)
	if not started and RoomLogic.phase(room) in ["play", "done"] and not RoomLogic.order(room).is_empty():
		_begin()
	_refresh_chips()


func _begin() -> void:
	started = true
	if mode == "turn":
		tm.begin(board, room)
		tm.sim.animate = true
		sim = tm.sim
		tm.catch_up(room)
	else:
		sim = OnlineSim.new()
		sim.start(board, int(RoomLogic.meta(room).get("seed", 0)), 1, int(RoomLogic.meta(room).get("shots", 15)))
		sim.animate = true
		var mine: Dictionary = RoomLogic._d(room, "race").get(me, {}) if RoomLogic._d(room, "race").get(me) is Dictionary else {}
		if bool(mine.get("done", false)):
			race_sent_done = true # came back after finishing
	_sync_shooter()


func _process(delta: float) -> void:
	_react_cd = maxf(0.0, _react_cd - delta)
	if not started or finished or room == null:
		return
	var now := Online.room.server_now()
	if mode == "turn":
		_turn_tick(now)
	else:
		_race_tick(now)


func _turn_tick(now: float) -> void:
	if not animating and not sending:
		if tm.catch_up(room):
			_sync_shooter()
		var m := tm.next_move(room)
		if not m.is_empty():
			_play_remote(m)
			return
		if sim.over:
			_finish()
			return
		if sim.seq == RoomLogic.seq(room):
			var act := RoomLogic.timer_action(room, me, now)
			if act != "":
				_send_move({"skip": true})
				return
	var cur := RoomLogic.current_uid(room)
	var left := clampf((RoomLogic.turn_ends_at(room) - now) / RoomLogic.TURN_MS, 0.0, 1.0)
	_timer_bar.size.x = _timer_back.size.x * left
	_timer_bar.color = UI.GREEN if left > 0.35 else (UI.AMBER if left > 0.15 else UI.RED)
	if cur == me:
		_status.text = "Your turn!  %d s" % ceili(left * RoomLogic.TURN_MS / 1000.0)
		_status.add_theme_color_override("font_color", UI.GOLD)
	else:
		var p := RoomLogic.player(room, cur)
		_status.text = "%s's turn" % str(p.get("nick", "…")) + ("  (left)" if bool(p.get("left", false)) else "")
		_status.add_theme_color_override("font_color", UI.TEXT)


func _race_tick(now: float) -> void:
	var left := clampf((RoomLogic.race_ends_at(room) - now) / RoomLogic.RACE_MS, 0.0, 1.0)
	_timer_bar.size.x = _timer_back.size.x * left
	_timer_bar.color = UI.GREEN if left > 0.25 else UI.AMBER
	var secs := ceili(left * RoomLogic.RACE_MS / 1000.0)
	if not race_sent_done and not animating and (sim.over or left <= 0.0):
		race_sent_done = true
		Online.room.send_race(int(sim.scores[0]), int(sim.used[0]), board.count_colored(), true, sim.end_reason == "cleared")
	if race_sent_done:
		_status.text = "Done! Waiting for the others…  %d s" % secs
	else:
		_status.text = "Race!  %d shots left  ·  %d s" % [sim.shots - int(sim.used[0]), secs]
	_status.add_theme_color_override("font_color", UI.GOLD)
	if RoomLogic.race_over(room, now) and not animating:
		if RoomLogic.phase(room) != "done":
			Online.room.finish()
		_finish()


# ---------------------------------------------------------------- shooting

func _can_shoot() -> bool:
	if not started or finished or animating or sending or sim == null or sim.over:
		return false
	if mode == "race":
		return not race_sent_done and Online.room.server_now() < RoomLogic.race_ends_at(room)
	return RoomLogic.current_uid(room) == me and sim.seq == RoomLogic.seq(room)


func _unhandled_input(event: InputEvent) -> void:
	if not _can_shoot():
		aiming = false
		shooter.show_path = false
		return
	if event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		var mb := event as InputEventMouseButton
		var p := world.to_local(mb.position)
		if mb.pressed:
			if p.y < board.top_y - 10.0 or p.y > OnlineSim.LAUNCHER.y + 70.0:
				return
			aiming = true
			_aim_at(p)
		elif aiming:
			aiming = false
			_aim_at(p)
			fire(aim_angle)
	elif event is InputEventMouseMotion and aiming:
		_aim_at(world.to_local((event as InputEventMouseMotion).position))


func _aim_at(p: Vector2) -> void:
	var d := p - OnlineSim.LAUNCHER
	var a := atan2(d.y, d.x)
	if a > 0.0:
		a = deg_to_rad(-8.0) if d.x >= 0.0 else deg_to_rad(-172.0)
	aim_angle = clampf(a, deg_to_rad(-172.0), deg_to_rad(-8.0))
	shooter.angle = aim_angle
	var pv := sim.preview(OnlineSim.angle_index(aim_angle))
	shooter.path = pv["points"]
	shooter.show_path = true
	var cell: Vector2i = pv["cell"]
	shooter.ghost = board.cell_pos(cell) if cell != Board.NO_HIT else Vector2.INF


## Fires at an angle in radians (also used by the tests and the tour).
func fire(rad: float) -> bool:
	if not _can_shoot():
		return false
	shooter.show_path = false
	var move := sim.make_move(OnlineSim.angle_index(rad), swap)
	swap = false
	if mode == "race":
		_play_race_shot(move)
	else:
		_send_move(move)
	return true


func _send_move(move: Dictionary) -> void:
	sending = true
	animating = not bool(move.get("skip", false))
	if animating:
		await _fly(move)
	var mine := tm.apply_mine(room, me, move)
	_show_result(mine["res"])
	_sync_shooter()
	animating = false
	var ok: bool = await Online.room.send(mine["update"])
	if not ok:
		# someone else got there first (a skip) or we're offline: undo and resync
		tm.rollback()
		_sync_shooter()
		if is_inside_tree():
			Router.toast("Turn missed: catching up")
		Online.room.db.refresh()
	sending = false


func _play_remote(m: Dictionary) -> void:
	animating = true
	if not bool(m.get("skip", false)):
		await _fly(m)
	var res := tm.apply_remote(room, m)
	if bool(res["skip"]):
		var p := RoomLogic.player(room, str(RoomLogic.order(room)[int(res["seat"]) % RoomLogic.order(room).size()]))
		fx.float_text(Vector2(360, 600), "%s skipped" % str(p.get("nick", "Turn")), UI.MUTED, 30)
	_show_result(res)
	_sync_shooter()
	animating = false


func _play_race_shot(move: Dictionary) -> void:
	animating = true
	await _fly(move)
	var res := sim.apply(move)
	_show_result(res)
	_sync_shooter()
	animating = false
	var over := sim.over
	if over:
		race_sent_done = true
	await Online.room.send_race(int(sim.scores[0]), int(sim.used[0]), board.count_colored(), over, sim.end_reason == "cleared")


## The shot's flight along Board.simulate's path (visual only).
func _fly(move: Dictionary) -> void:
	var col := int(move.get("c", 0))
	var pv := sim.preview(int(move.get("a", 1800)))
	var pts: PackedVector2Array = pv["points"]
	var proj := board.acquire()
	proj.setup(col)
	proj.position = OnlineSim.LAUNCHER
	proj.z_index = 3
	shooter.fired()
	Audio.play("shoot")
	var tw := create_tween()
	for i in range(1, pts.size()):
		tw.tween_property(proj, "position", pts[i], pts[i - 1].distance_to(pts[i]) / GC.SHOT_SPEED)
	await tw.finished
	board.release(proj)


func _show_result(res: Dictionary) -> void:
	if not bool(res.get("ok", false)) or bool(res.get("skip", false)):
		_refresh_chips()
		return
	var cell: Vector2i = res["cell"]
	if cell != Board.NO_HIT:
		Audio.play("hit")
	var i := 0
	for e in res["popped"]:
		fx.burst(board.cell_pos(e[0]), GC.color_of(int(e[1])), 6 if i < 12 else 3)
		i += 1
	if not (res["popped"] as Array).is_empty():
		Audio.play("pop")
	var gained := int(res["gained"])
	if gained > 0 and cell != Board.NO_HIT:
		fx.float_text(board.cell_pos(cell) + Vector2(0, -20), "+%d" % gained, UI.GOLD, 34)
	if (res["dropped"] as Array).size() >= 10:
		fx.banner("Avalanche!", Color(0.55, 0.9, 1.0))
	if sim.over and sim.end_reason == "cleared":
		fx.banner("Board cleared!")
		fx.confetti(40)
	_refresh_chips()


func _sync_shooter() -> void:
	if sim == null:
		return
	var q: Array = sim.queue
	shooter.cur = {"c": int(q[1] if swap else q[0]), "sp": GC.Sp.NONE}
	shooter.nxt = {"c": int(q[0] if swap else q[1]), "sp": GC.Sp.NONE}


# ---------------------------------------------------------------- HUD

func _refresh_chips() -> void:
	if room == null:
		return
	var uids: Array = RoomLogic.order(room)
	if uids.is_empty():
		for p in RoomLogic.players(room):
			uids.append(p["uid"])
	var now := Online.room.server_now()
	var race := {}
	if mode == "race":
		for r in RoomLogic.race_rows(room):
			race[r["uid"]] = r
	var cur := RoomLogic.current_uid(room)
	if _chip_by_uid.size() != uids.size():
		for ch in _chips.get_children():
			ch.queue_free()
		_chip_by_uid.clear()
		for uid in uids:
			var c := PanelContainer.new()
			c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			c.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var v := VBoxContainer.new()
			v.add_theme_constant_override("separation", -4)
			c.add_child(v)
			var n := UI.label("", 20, UI.TEXT)
			n.clip_text = true
			n.custom_minimum_size.x = 60
			v.add_child(n)
			var s := UI.label("", 28, UI.GOLD)
			v.add_child(s)
			_chips.add_child(c)
			_chip_by_uid[uid] = c
	for k in uids.size():
		var uid: String = uids[k]
		var c: PanelContainer = _chip_by_uid[uid]
		var p := RoomLogic.player(room, uid)
		var col: Color = Party.COLORS[int(p.get("col", 0))]
		var active := (mode == "turn" and uid == cur)
		c.add_theme_stylebox_override("panel", UI.panel_style(Color(col, 0.42) if active else Color(col, 0.16), 18, 6))
		var n: Label = c.get_child(0).get_child(0)
		var s: Label = c.get_child(0).get_child(1)
		var nm := str(p.get("nick", "Friend"))
		if uid == me:
			nm = "You"
		elif bool(p.get("left", false)):
			nm += " (left)"
		elif now - float(p.get("seen", now)) > RoomLogic.SEEN_MS:
			nm += " (away)"
		n.text = nm
		if mode == "turn":
			var seat := RoomLogic.seat_of(room, uid)
			s.text = str(int(sim.scores[seat])) if sim != null and seat >= 0 and seat < sim.scores.size() else "0"
		else:
			var r: Dictionary = race.get(uid, {})
			var score := int(sim.scores[0]) if uid == me and sim != null else int(r.get("score", 0))
			s.text = str(score) + ("  done" if bool(r.get("done", false)) else "")


## A reaction from someone in the room: pops up over their chip.
func _on_reacted(uid: String, e: int) -> void:
	if not is_inside_tree() or not _chip_by_uid.has(uid):
		return
	var c: Control = _chip_by_uid[uid]
	var f := ReactionFace.make(e, 72.0)
	hud.add_child(f)
	f.position = c.global_position + Vector2(c.size.x * 0.5 - 36.0, c.size.y - 10.0)
	var tw := f.create_tween()
	tw.tween_property(f, "position:y", f.position.y + 70.0, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_interval(1.4)
	tw.tween_property(f, "modulate:a", 0.0, 0.3)
	tw.tween_callback(f.queue_free)
	Audio.play("click")


func send_reaction(e: int) -> void:
	if _react_cd > 0.0 or room == null:
		return
	_react_cd = REACT_COOLDOWN
	_on_reacted(me, e)
	Online.room.react(e)


# ---------------------------------------------------------------- end & leaving

func _finish() -> void:
	if finished:
		return
	finished = true
	var ranking: Array
	if mode == "turn":
		ranking = RoomLogic.turn_ranking(room, sim.ranking())
	else:
		ranking = RoomLogic.race_ranking(room)
	Online.last_result = {"mode": mode, "ranking": ranking, "players": RoomLogic.players(room), "me": me,
			"code": Online.room.code, "reason": sim.end_reason if sim else "", "recorded": false}
	await UI.wait(self, 1.4)
	if is_inside_tree():
		Router.go("online_results")


func confirm_leave() -> void:
	var m := Modal.open(self, "Leave the game?")
	m.add_text("Your turns will be skipped and the others play on.", 28, UI.MUTED)
	var row := m.add_row()
	m.add_row_button(row, "Stay", UI.GREEN, m.close)
	m.add_row_button(row, "Leave", UI.RED, func() -> void:
		finished = true
		Online.room.leave()
		Router.go("menu"))


func on_back() -> void:
	confirm_leave()
