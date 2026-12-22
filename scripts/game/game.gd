extends Node2D
## Gameplay controller: input, shot queue, projectile flight, landing,
## match resolution, dropping, scoring/combos, moves and win/lose flow.

enum St { INTRO, AIM, FLY, RESOLVE, DONE }

const AIM_MIN := deg_to_rad(-172.0)
const AIM_MAX := deg_to_rad(-8.0)
const BOOSTER_SP := {"bomb": GC.Sp.BOMB, "rainbow": GC.Sp.RAINBOW, "lightning": GC.Sp.LIGHTNING, "fire": GC.Sp.FIRE}
const BOMB_RADIUS := GC.D * 2.15 # loaded bomb: two rings
const EMBEDDED_BOMB_RADIUS := GC.D * 1.15 # bomb inside the formation: one ring

var level := 1
var def: Dictionary
var state := St.INTRO
var vw := 720.0
var vh := 1280.0
var safe_top := 0.0

var world: Node2D
var board: Board
var shooter: Shooter
var hud: GameHUD
var overlay: CanvasLayer
var fx: FX
var resumed := false # this run was restored from a saved snapshot
var party: Party = null # "Play with friends": the match this turn belongs to
var _snap: Dictionary = {} # state at the start of the current turn

var queue: Array[Dictionary] = []
var moves := 0
var score := 0
var combo := 0
var shots := 0
var objective: Dictionary
var star_thresholds: Array = [0, 1, 2]
var blockers: Array[Blocker] = []
var drop_every := 0
var drop_counter := 0
var last_chain := 0
var collected := 0 # bubbles of the objective colour removed (collect goal)
var cages_left := 0 # caged friends still on the board (chapter finales)

var proj: Bubble = null
var proj_dir := Vector2.UP
var proj_bounced := false
var aim_dir := Vector2.UP
var aiming := false
var shake := 0.0
const SHAKE_MAX := 26.0
var _slow_time := 0.0 # seconds spent below the frame budget (adaptive effects)
var rng := RandomNumberGenerator.new()
var launcher := Vector2.ZERO
var danger_y := 0.0
var left_wall := 0.0
var right_wall := 0.0


func _ready() -> void:
	rng.randomize()
	level = GameData.current_level
	if Party.current != null and not Party.current.is_over():
		party = Party.current
		level = party.level
		def = party.board_def()
		rng.seed = party.board_seed # every player gets the same opening shots
	else:
		def = LevelGen.generate(level)
	var vr := get_viewport_rect().size
	vw = vr.x
	vh = vr.y
	safe_top = UI.safe_top()
	_build()
	_start_level()


func _build() -> void:
	var bg_layer := CanvasLayer.new()
	bg_layer.layer = -10
	add_child(bg_layer)
	bg_layer.add_child(NavyBackground.new())

	world = Node2D.new()
	add_child(world)
	launcher = Vector2(vw * 0.5, vh - 210.0)
	danger_y = launcher.y - 100.0
	board = Board.new()
	world.add_child(board)
	board.setup((vw - GC.COLS * GC.D) * 0.5, safe_top + 176.0, danger_y, vh - 150.0)
	board.fell_out.connect(_on_fell_out)
	left_wall = board.origin_x + GC.R
	right_wall = board.origin_x + board.width - GC.R
	shooter = Shooter.new()
	shooter.position = launcher
	shooter.glyph = bool(GameData.setting("colorblind"))
	world.add_child(shooter)
	fx = FX.new()
	world.add_child(fx)
	fx.setup(vw, vh, board.origin_x, board.origin_x + board.width)

	var hud_layer := CanvasLayer.new()
	hud_layer.layer = 5
	add_child(hud_layer)
	hud = GameHUD.new()
	hud_layer.add_child(hud)
	hud.build(level, safe_top, vw, launcher, shooter.next_offset)
	hud.pause_pressed.connect(_pause)
	hud.swap_pressed.connect(swap)
	hud.booster_pressed.connect(use_booster)
	if party:
		# a fair contest: no power bubbles, the player's name in their colour
		hud.hide_boosters()
		hud.set_title(party.player_name(party.current_index()).to_upper(), party.player_color(party.current_index()))

	overlay = CanvasLayer.new()
	overlay.layer = 10
	overlay.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(overlay)


func _start_level() -> void:
	board.load_level(def)
	moves = int(def["moves"])
	objective = def["objective"]
	star_thresholds = def["stars"]
	drop_every = int(def.get("drop_every", 0))
	drop_counter = drop_every
	cages_left = board.count_cages()
	for info in def.get("blockers", []):
		_spawn_blocker(info)
	queue.clear()
	_refill_queue()
	if party:
		_sync_shooter()
		_update_hud()
		_show_party_handoff()
		return
	var snap := GameData.load_resume()
	if int(snap.get("level", 0)) == level:
		resumed = _restore(snap)
	elif not snap.is_empty():
		GameData.clear_resume() # a different level was started: that run is abandoned
	_sync_shooter()
	_update_hud()
	if resumed:
		_show_resume_intro()
	else:
		_show_intro()


func _spawn_blocker(info: Dictionary) -> void:
	var y_lo := board.lowest_bottom() + 70.0
	var y_hi := danger_y - 70.0
	var lane := int(info.get("lane", 0))
	# lanes stack upward from just above the danger line, 110 px apart;
	# a second lane is skipped when a tall formation leaves no room for it
	var y := y_hi - lane * 110.0
	if lane > 0 and y < y_lo:
		return
	var bl := Blocker.new()
	bl.setup(float(info["width"]), y, board.origin_x, board.origin_x + board.width,
			float(info["speed"]), float(info["phase"]))
	world.add_child(bl)
	world.move_child(bl, shooter.get_index())
	blockers.append(bl)


# ---------------------------------------------------------------- shot queue

func _random_shot() -> Dictionary:
	var c := board.pick_shot_color(rng)
	if c < 0:
		c = rng.randi() % int(def["colors"])
	return {"c": c, "sp": GC.Sp.NONE}


func _refill_queue() -> void:
	while queue.size() < 2:
		queue.append(_random_shot())


## Replace queued colours that no longer exist on the board.
func _validate_queue() -> void:
	var cols := board.colors_present()
	if cols.is_empty():
		return
	for i in queue.size():
		var q: Dictionary = queue[i]
		if int(q["sp"]) == GC.Sp.NONE and not cols.has(int(q["c"])):
			queue[i] = _random_shot()


func _sync_shooter() -> void:
	shooter.cur = queue[0]
	shooter.nxt = queue[1]


func swap() -> void:
	if state != St.AIM or queue.size() < 2:
		return
	var t: Dictionary = queue[0]
	queue[0] = queue[1]
	queue[1] = t
	_sync_shooter()
	shooter.swapped()
	Audio.play("swap")
	_take_snapshot()


# ---------------------------------------------------------------- input & aiming

func _unhandled_input(event: InputEvent) -> void:
	if state != St.AIM:
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index != MOUSE_BUTTON_LEFT:
			return
		if mb.pressed:
			if mb.position.y < safe_top + 165.0 or mb.position.y > launcher.y + 70.0:
				return
			aiming = true
			_update_aim(mb.position)
		elif aiming:
			aiming = false
			_update_aim(mb.position)
			_fire()
	elif event is InputEventMouseMotion and aiming:
		_update_aim((event as InputEventMouseMotion).position)


func _update_aim(p: Vector2) -> void:
	var d := p - launcher
	var a := atan2(d.y, d.x)
	if a > 0.0:
		a = AIM_MAX if d.x >= 0.0 else AIM_MIN
	set_aim_angle(a)


func set_aim_angle(a: float) -> void:
	a = clampf(a, AIM_MIN, AIM_MAX)
	aim_dir = Vector2.from_angle(a)
	shooter.angle = a
	var sim := board.simulate(launcher, aim_dir, blockers)
	var pts: PackedVector2Array = sim["points"]
	var guide := bool(GameData.setting("aim_guide"))
	if not guide:
		pts = _truncate(pts, 260.0)
	shooter.path = pts
	shooter.show_path = true
	var cell: Vector2i = sim["cell"]
	shooter.ghost = board.cell_pos(cell) if guide and cell != Board.NO_HIT else Vector2.INF


func _truncate(pts: PackedVector2Array, max_len: float) -> PackedVector2Array:
	var out := PackedVector2Array([pts[0]])
	var left := max_len
	for i in range(1, pts.size()):
		var seg := pts[i - 1].distance_to(pts[i])
		if seg >= left:
			out.append(pts[i - 1].lerp(pts[i], left / maxf(seg, 0.001)))
			return out
		out.append(pts[i])
		left -= seg
	return out


## Public so tests (and later, tutorials) can fire programmatically.
func fire_at_angle(a: float) -> bool:
	if state != St.AIM:
		return false
	set_aim_angle(a)
	_fire()
	return true


func _fire() -> void:
	if moves <= 0 or state != St.AIM:
		return
	var shot: Dictionary = queue.pop_front()
	_refill_queue()
	moves -= 1
	shots += 1
	proj = board.acquire()
	proj.setup(int(shot["c"]), int(shot["sp"]))
	proj.position = launcher
	proj.z_index = 3
	proj_dir = aim_dir
	proj_bounced = false
	state = St.FLY
	shooter.show_path = false
	shooter.fired()
	_sync_shooter()
	Audio.play("shoot")
	_update_hud()


# ---------------------------------------------------------------- flight

func _process(delta: float) -> void:
	if state == St.FLY and proj:
		_step_projectile(delta)
		if proj and proj.sp == GC.Sp.FIRE:
			fx.ember(proj.position, Color(1.0, 0.55, 0.15))
	_update_shake(delta)
	_adapt_quality(delta)


## Screen shake: every impact adds to `shake`, which decays quickly and is
## capped so stacked explosions never throw the board around. Off when the
## Screen shake setting is off.
func _update_shake(delta: float) -> void:
	if shake > 0.0 and not bool(GameData.setting("shake")):
		shake = 0.0
	shake = minf(shake, SHAKE_MAX)
	if shake > 0.0:
		shake = move_toward(shake, 0.0, delta * 45.0)
		world.position = Vector2(rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0)) * shake
	elif world.position != Vector2.ZERO:
		world.position = Vector2.ZERO


## Budget devices: if frames take noticeably longer than 1/60 s for a couple
## of seconds, halve the particle counts (the gameplay itself is unaffected).
func _adapt_quality(delta: float) -> void:
	if fx.quality < 1.0 or fx.is_idle():
		return
	if delta > 1.0 / 48.0:
		_slow_time += delta
		if _slow_time > 2.0:
			fx.quality = 0.5
	else:
		_slow_time = maxf(0.0, _slow_time - delta * 0.5)


func _step_projectile(delta: float) -> void:
	var dist := GC.SHOT_SPEED * delta
	var steps := maxi(1, ceili(dist / 8.0))
	var step := dist / steps
	for i in steps:
		var p := proj.position + proj_dir * step
		if p.x < left_wall:
			p.x = left_wall + (left_wall - p.x)
			proj_dir.x = absf(proj_dir.x)
			_wall_bounce(Vector2(left_wall - GC.R, p.y))
		elif p.x > right_wall:
			p.x = right_wall - (p.x - right_wall)
			proj_dir.x = -absf(proj_dir.x)
			_wall_bounce(Vector2(right_wall + GC.R, p.y))
		for bl in blockers:
			var n := bl.collide(p, GC.R * 0.85)
			if n != Vector2.ZERO and proj_dir.dot(n) < 0.0:
				proj_dir = proj_dir.bounce(n).normalized()
				p += n * 4.0
				bl.flash()
				fx.burst(p - n * GC.R * 0.8, Color(0.8, 0.85, 1.0), 4, 160.0)
				Audio.play("bump", 0.8)
		proj.position = p
		if p.y > launcher.y + 90.0:
			_projectile_lost()
			return
		var h := board.hit_test(p)
		if h != Board.NO_HIT:
			_land(h)
			return


func _wall_bounce(at: Vector2) -> void:
	proj_bounced = true
	fx.burst(at, Color(0.75, 0.85, 1.0), 4, 150.0)
	Audio.play("bounce", rng.randf_range(0.95, 1.1), -3.0)


func _projectile_lost() -> void:
	board.release(proj)
	proj = null
	combo = 0
	state = St.RESOLVE
	_finish_turn()


func _land(hit: Vector2i) -> void:
	state = St.RESOLVE
	var p := proj.position
	var c := proj.color_idx
	var sp := proj.sp
	board.release(proj)
	proj = null
	if sp == GC.Sp.FIRE:
		_resolve_fire(hit, p)
		return
	var cell := board.snap_cell(p)
	if cell == Board.NO_HIT:
		combo = 0
		_finish_turn()
		return
	var b := board.add_bubble(cell, c, sp, false)
	b.position = p
	b.new_tween().tween_property(b, "position", board.cell_pos(cell), 0.07)
	fx.ring(board.cell_pos(cell), GC.D * 0.95, Color(1, 1, 1, 0.45), 0.25)
	Audio.play("hit")
	_nudge_neighbors(cell)
	_resolve(cell, b)


func _nudge_neighbors(cell: Vector2i) -> void:
	var center := board.cell_pos(cell)
	for n in board.neighbors(cell):
		if not board.grid.has(n):
			continue
		var nb: Bubble = board.grid[n]
		var home := board.cell_pos(n)
		var tw := nb.new_tween()
		tw.tween_property(nb, "position", home + (home - center).normalized() * 6.0, 0.06)
		tw.tween_property(nb, "position", home, 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


# ---------------------------------------------------------------- resolution

func _resolve(cell: Vector2i, placed: Bubble) -> void:
	var destroy := {}
	var origin := board.cell_pos(cell)
	if placed.color_idx < 0 and placed.sp == GC.Sp.BOMB:
		for c in board.cells_in_radius(cell, BOMB_RADIUS):
			destroy[c] = true
		_bomb_fx(origin, 2.0)
	elif placed.color_idx < 0 and placed.sp == GC.Sp.LIGHTNING:
		for c in board.cells_in_row(cell.y):
			destroy[c] = true
		_lightning_fx(cell.y)
	elif placed.color_idx < 0 and placed.sp == GC.Sp.RAINBOW:
		# wildcard: completes every neighbouring colour group it touches
		var ks := {}
		for n in board.neighbors(cell):
			var nb: Bubble = board.grid.get(n)
			if nb and nb.color_idx >= 0:
				ks[nb.color_idx] = true
		for k in ks.keys():
			var g := board.group_of(cell, int(k))
			if g.size() >= 3:
				for c in g:
					destroy[c] = true
	elif placed.color_idx >= 0:
		var g := board.group_of(cell, placed.color_idx)
		if g.size() >= 3:
			for c in g:
				destroy[c] = true
	_apply_destruction(destroy, origin)


## Fireball: burns through the whole connected group it hits, whatever its size.
func _resolve_fire(hit: Vector2i, p: Vector2) -> void:
	var destroy := {}
	if hit != Board.CEIL_HIT and board.grid.has(hit):
		var hb: Bubble = board.grid[hit]
		if hb.color_idx >= 0:
			for c in board.group_of(hit, hb.color_idx):
				destroy[c] = true
		else:
			destroy[hit] = true
	shake += 5.0
	fx.explosion(p, 0.6)
	Audio.play("fire")
	_apply_destruction(destroy, p)


## Embedded bombs/lightning caught in a blast set off their own effect,
## which can catch more specials: a chain reaction. Returns the chain depth.
func _expand_chain(destroy: Dictionary) -> int:
	var todo: Array = destroy.keys()
	var seen := {}
	var depth := 0
	while not todo.is_empty():
		var c: Vector2i = todo.pop_back()
		if seen.has(c):
			continue
		seen[c] = true
		var b: Bubble = board.grid.get(c)
		if b == null or b.color_idx < 0:
			continue
		var extra: Array[Vector2i] = []
		if b.sp == GC.Sp.BOMB:
			extra = board.cells_in_radius(c, EMBEDDED_BOMB_RADIUS)
			_bomb_fx(board.cell_pos(c), 1.0)
		elif b.sp == GC.Sp.LIGHTNING:
			extra = board.cells_in_row(c.y)
			_lightning_fx(c.y)
		else:
			continue
		depth += 1
		for e in extra:
			if not destroy.has(e):
				destroy[e] = true
				todo.append(e)
	return depth


func _bomb_fx(p: Vector2, power: float) -> void:
	shake += 9.0 * power
	fx.explosion(p, power)
	Audio.play("bomb")
	GameData.vibrate(60)


func _lightning_fx(row: int) -> void:
	shake += 6.0
	fx.beam(board.cell_pos(Vector2i(0, row)).y)
	Audio.play("zap")
	GameData.vibrate(40)


func _apply_destruction(destroy: Dictionary, origin: Vector2) -> void:
	if destroy.is_empty():
		combo = 0
		_finish_turn()
		return
	combo += 1
	last_chain = _expand_chain(destroy)
	var cells: Array = destroy.keys()
	cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return board.cell_pos(a).distance_squared_to(origin) < board.cell_pos(b).distance_squared_to(origin))
	var popped := 0
	for i in cells.size():
		var b := board.remove(cells[i])
		if b == null:
			continue
		_count_removed(b)
		popped += 1
		_animate_pop(b, minf(i * 0.028, 0.5), i)
	var floating := board.find_floating()
	var dropped := floating.size()
	for c in floating:
		_count_removed(board.grid[c])
	board.drop(floating)
	var mult := mini(combo, 8)
	var gained := popped * 10 * mult + dropped * 20 * mult + last_chain * 100
	if dropped >= 6:
		gained += dropped * 15
	if proj_bounced:
		gained += 50
	score += gained
	GameData.add_stat("bubbles_popped", popped)
	GameData.add_stat("bubbles_dropped", dropped)
	GameData.max_stat("max_combo", combo)
	GameData.max_stat("max_drop", dropped)
	GameData.max_stat("max_chain", last_chain)
	if proj_bounced:
		GameData.add_stat("bank_shots", 1)
	if dropped >= 6:
		shake += 6.0
	_celebrate(origin, gained, mult, dropped)
	GameData.vibrate(20 if popped < 8 else 45)
	_update_hud()
	await UI.wait(self, 0.32 + minf(cells.size() * 0.02, 0.35))
	_finish_turn()


## Score popup, combo callout and other feedback for one resolved shot.
func _celebrate(origin: Vector2, gained: int, mult: int, dropped: int) -> void:
	fx.float_text(origin + Vector2(0, -20), "+%d" % gained, UI.GOLD if mult > 1 else Color.WHITE, 30 + mini(mult, 5) * 4)
	if dropped >= 10:
		fx.banner("Avalanche!", Color(0.55, 0.9, 1.0))
		fx.ring(origin, GC.D * 3.0, Color(0.55, 0.9, 1.0), 0.5)
		Audio.play("combo", 0.8)
	elif combo >= 2:
		fx.banner("Combo x%d!" % mult)
		Audio.play("combo", 1.0 + mini(combo - 2, 6) * 0.07)
		GameData.vibrate(25)
	if proj_bounced:
		fx.float_text(origin + Vector2(0, 30), "Bank shot +50", Color(0.6, 0.85, 1.0), 26)


func _fx_color(b: Bubble) -> Color:
	if b.color_idx >= 0:
		return GC.color_of(b.color_idx)
	match b.sp:
		GC.Sp.BOMB:
			return Color(1.0, 0.6, 0.25)
		GC.Sp.LIGHTNING:
			return Color(0.6, 0.8, 1.0)
		GC.Sp.FIRE:
			return Color(1.0, 0.5, 0.15)
		GC.Sp.STONE:
			return Color(0.6, 0.62, 0.68)
		GC.Sp.CAGE:
			return Color(0.85, 0.62, 0.35)
	return Color.WHITE


## Objective bookkeeping for every bubble that leaves the board.
func _count_removed(b: Bubble) -> void:
	if str(objective["type"]) == "collect" and b.color_idx == int(objective["color"]):
		collected += 1


func _animate_pop(b: Bubble, delay: float, i: int) -> void:
	var tw := b.new_tween()
	if delay > 0.0:
		tw.tween_interval(delay)
	tw.tween_callback(func() -> void:
		fx.burst(b.position, _fx_color(b), 6 if i < 12 else 3)
		if i < 4 or i % 2 == 0:
			Audio.play("pop", 0.9 + minf(i * 0.04, 0.8)))
	tw.tween_property(b, "scale", Vector2(1.28, 1.28), 0.05)
	tw.tween_property(b, "scale", Vector2(0.1, 0.1), 0.08)
	tw.tween_callback(board.release.bind(b))


func _on_fell_out(pos: Vector2, color_idx: int) -> void:
	fx.splash(Vector2(pos.x, minf(pos.y, vh - 160.0)), GC.color_of(color_idx))
	Audio.play("drop", rng.randf_range(0.9, 1.15), -4.0)


func _finish_turn() -> void:
	if state == St.DONE:
		return
	if drop_every > 0 and board.count_colored() > 0:
		drop_counter -= 1
		if drop_counter <= 0:
			drop_counter = drop_every
			board.lower()
			shake += 5.0
			Audio.play("rumble")
			GameData.vibrate(30)
	_validate_queue()
	_refill_queue()
	_sync_shooter()
	_update_hud()
	_check_friend_freed()
	if _objective_met():
		_win()
		return
	if board.lowest_bottom() > danger_y:
		_fail("danger")
		return
	if moves <= 0:
		_fail("moves")
		return
	state = St.AIM
	_take_snapshot()


func _objective_met() -> bool:
	match str(objective["type"]):
		"clear":
			return board.count_colored() == 0
		"score":
			return score >= int(objective["target"]) or board.count_colored() == 0
		"collect":
			return collected >= int(objective["target"]) or board.count_colored() == 0
		"rescue":
			return board.count_stars() == 0
		"friend":
			return board.count_cages() == 0 or board.count_colored() == 0
		"party":
			return board.count_colored() == 0
	return false


## The chapter's friend drops out of its cage: a little celebration.
func _check_friend_freed() -> void:
	if cages_left > 0 and board.count_cages() < cages_left:
		cages_left = board.count_cages()
		if cages_left == 0 and def.has("friend"):
			fx.banner("%s is free!" % str(def["friend"]["name"]), Color(1.0, 0.85, 0.4))
			fx.confetti(40)
			Audio.play("powerup")


func _stars_for(s: int) -> int:
	if s >= int(star_thresholds[2]):
		return 3
	if s >= int(star_thresholds[1]):
		return 2
	return 1


func _objective_line() -> String:
	match str(objective["type"]):
		"clear":
			if def.has("friend") and board.count_cages() > 0:
				return "Free %s  ·  %d left" % [str(def["friend"]["name"]), board.count_colored()]
			return "Clear all  ·  %d left" % board.count_colored()
		"score":
			var t := int(objective["target"])
			return "Score %d  ·  %d%%" % [t, mini(100, score * 100 / maxi(t, 1))]
		"collect":
			var t := int(objective["target"])
			return "Pop %s  ·  %d / %d" % [GC.COLOR_NAMES[int(objective["color"])], mini(collected, t), t]
		"rescue":
			var t := int(objective["target"])
			return "Free stars  ·  %d / %d" % [t - board.count_stars(), t]
		"friend":
			var nm := str(def.get("friend", {}).get("name", "friend"))
			return "Free %s  ·  %s" % [nm, "free!" if board.count_cages() == 0 else "drop the cage"]
		"party":
			var lead := party.leader_score() if party else 0
			return "Score  %d" % score if lead == 0 else "Score  %d  ·  to beat %d" % [score, lead]
	return ""


func _update_hud() -> void:
	hud.set_moves(moves)
	hud.refresh_boosters()
	hud.set_ceiling(drop_counter if drop_every > 0 else -1)
	hud.set_score(score, int(star_thresholds[1]), int(star_thresholds[2]))
	hud.set_objective(_objective_line())


# ---------------------------------------------------------------- boosters

## Loads a power bubble in front of the queue (the current shot moves to "next").
func use_booster(kind: String) -> bool:
	if party or state != St.AIM or not BOOSTER_SP.has(kind):
		return false
	if int(queue[0]["sp"]) != GC.Sp.NONE:
		Router.toast("A power bubble is already loaded")
		return false
	if GameData.booster_count(kind) <= 0:
		_offer_booster(kind)
		return false
	GameData.use_booster(kind)
	GameData.add_stat("specials_used", 1)
	queue.insert(0, {"c": -1, "sp": BOOSTER_SP[kind]})
	_sync_shooter()
	shooter.swapped()
	fx.burst(launcher, Color(1.0, 0.9, 0.5), 8, 200.0)
	Audio.play("powerup")
	_update_hud()
	_take_snapshot() # the spent booster must survive an app kill
	if aiming:
		set_aim_angle(shooter.angle)
	return true


func _offer_booster(kind: String) -> void:
	var price: int = GameData.BOOSTER_PRICES[kind]
	var m := Modal.open(overlay, "Out of %s" % GameData.BOOSTER_NAMES[kind])
	var ic := Icon.make(kind, 110)
	ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	m.box.add_child(ic)
	m.add_text(GameData.BOOSTER_DESC[kind], 26, UI.MUTED)
	m.add_text("You have %d coins" % GameData.coins(), 26, UI.GOLD)
	m.add_button("Buy 1 for %d coins" % price, UI.AMBER, func() -> void:
		if GameData.spend_coins(price):
			GameData.add_booster(kind, 1)
			m.close()
			use_booster(kind)
		else:
			Router.toast("Not enough coins"), "coin")
	m.add_button("Not now", UI.GREY, m.close)


# ---------------------------------------------------------------- end of level

func _win() -> void:
	if party:
		_party_turn_over("cleared")
		return
	state = St.DONE
	GameData.clear_resume()
	var bonus := moves * GC.MOVE_BONUS
	# goal met with bubbles left over: they all drop as a little celebration
	var rest: Array = board.grid.keys()
	if not rest.is_empty():
		bonus += rest.size() * 5
		board.drop(rest)
		shake += 4.0
	score += bonus
	_update_hud()
	var stars := _stars_for(score)
	var new_best := score > GameData.best(level)
	var coins := GameData.complete_level(level, stars, score)
	Audio.play("win")
	Audio.duck(2.5)
	fx.confetti(90)
	GameData.vibrate(80)
	await UI.wait(self, 0.9)
	_show_complete(stars, coins, bonus, new_best)


func _fail(reason: String) -> void:
	if party:
		_party_turn_over(reason)
		return
	state = St.DONE
	GameData.clear_resume()
	GameData.flush() # keep this level's stats even though nothing was won
	Audio.play("lose")
	Audio.duck(2.0)
	fx.flash(Color(0.9, 0.15, 0.25), 0.22)
	shake += 6.0
	GameData.vibrate(120)
	await UI.wait(self, 0.6)
	_show_failed(reason)


func _show_complete(stars: int, coins: int, bonus: int, new_best: bool) -> void:
	var m := Modal.open(overlay, "Level Complete!", false)
	m.back_action = func() -> void: Router.go("levels")
	var sr := StarRow.new()
	sr.target = stars
	m.box.add_child(sr)
	m.add_text("Score  %d" % score, 40, UI.TEXT)
	if bonus > 0:
		m.add_text("includes %d moves bonus" % bonus, 24, UI.MUTED)
	var reward := HBoxContainer.new()
	reward.alignment = BoxContainer.ALIGNMENT_CENTER
	reward.add_theme_constant_override("separation", 10)
	reward.add_child(Icon.make("coin", 44))
	reward.add_child(UI.label("+%d" % coins, 36, UI.GOLD))
	m.box.add_child(reward)
	if new_best:
		m.add_text("New best score!", 26, UI.GREEN)
	var rank := GameData.lb_rank(level)
	if rank > 0:
		m.add_text("%s  ·  #%d on this level" % [GameData.lb_current(), rank], 24, UI.MUTED)
	if level < GameData.MAX_LEVEL:
		m.add_button("Next Level", UI.GREEN, _next_level, "next")
	var row := m.add_row()
	m.add_row_button(row, "Replay", UI.BLUE, func() -> void: Router.go("game"), "retry")
	m.add_row_button(row, "Levels", UI.GREY, func() -> void: Router.go("levels"), "home")
	# chapter finale won for the first time: the friend's closing story card
	var ch := Story.chapter_of(level)
	if Story.is_finale(level) and GameData.story_outro_due(ch):
		GameData.mark_story_outro(ch)
		StoryCard.outro(overlay, ch, Story.chapters(GameData.MAX_LEVEL))


func _next_level() -> void:
	GameData.current_level = mini(level + 1, GameData.MAX_LEVEL)
	Router.go("game")


func _show_failed(reason: String) -> void:
	var title := "Out of Moves" if reason == "moves" else "Too Close!"
	var m := Modal.open(overlay, title, false)
	m.back_action = func() -> void: Router.go("levels")
	if reason == "moves":
		m.add_text("%d bubbles were left on the board." % board.count_colored(), 28, UI.MUTED)
	else:
		m.add_text("The bubbles reached the danger line.", 28, UI.MUTED)
	m.add_button("Try Again", UI.GREEN, func() -> void: Router.go("game"), "retry")
	m.add_button("Levels", UI.GREY, func() -> void: Router.go("levels"), "home")


# ---------------------------------------------------------------- intro & pause

func _show_intro() -> void:
	state = St.INTRO
	# a new chapter opens with its story card, once
	var ch := Story.chapter_of(level)
	if GameData.story_intro_due(ch) and Story.is_chapter_start(level):
		GameData.mark_story_intro(ch)
		var card := StoryCard.intro(overlay, ch)
		await card.closed
		if not is_inside_tree():
			return
	var m := Modal.open(overlay, "Level %d" % level)
	m.add_text(LevelGen.objective_text(def), 34, UI.TEXT)
	m.add_text("%d moves" % moves, 28, UI.MUTED)
	var hint := str(def.get("hint", ""))
	if hint != "":
		var card := UI.card(Color(0.25, 0.35, 0.75, 0.5), 22, 18)
		var l := UI.wrap_label(hint, 26, UI.TEXT, 480.0)
		card.add_child(l)
		m.box.add_child(card)
	m.add_button("Let's Pop!", UI.GREEN, m.close, "play")
	m.closed.connect(func() -> void:
		if state == St.INTRO:
			state = St.AIM
			_take_snapshot())
	if hint == "":
		m.auto_close(2.4)


func _pause() -> void:
	if state == St.DONE or get_tree().paused:
		return
	if party:
		_party_pause()
		return
	get_tree().paused = true
	aiming = false
	shooter.show_path = false
	var m := Modal.open(overlay, "Paused", false)
	m.back_action = func() -> void: _resume(m)
	var row := m.add_row()
	row.add_theme_constant_override("separation", 24)
	for item in [["music", "music"], ["sound", "sfx"]]:
		var key: String = item[1]
		var b := UI.icon_button(item[0], UI.GREEN if bool(GameData.setting(key)) else UI.GREY, 96.0)
		b.pressed.connect(func() -> void:
			var on := not bool(GameData.setting(key))
			GameData.set_setting(key, on)
			Audio.apply_settings()
			UI._style_button(b, UI.GREEN if on else UI.GREY, 48))
		row.add_child(b)
	m.add_button("Resume", UI.GREEN, func() -> void: _resume(m), "play")
	m.add_button("Restart", UI.BLUE, func() -> void:
		GameData.clear_resume()
		Router.go("game"), "retry")
	m.add_button("Quit Level", UI.GREY, func() -> void:
		GameData.clear_resume()
		Router.go("levels"), "home")


func _resume(m: Modal) -> void:
	m.close()
	get_tree().paused = false


func on_back() -> void:
	if state != St.DONE:
		_pause()


func on_app_paused() -> void:
	save_snapshot()
	if state == St.AIM or state == St.FLY or state == St.RESOLVE:
		_pause()


# ---------------------------------------------------------------- resume after interruption

## Records the board between turns. It is only written to disk when the app
## goes to the background or closes, so normal play costs no extra writes.
func _take_snapshot() -> void:
	if party:
		return # a friends match is short and played together: nothing to resume
	var cells: Array = []
	for c in board.grid.keys():
		var b: Bubble = board.grid[c]
		cells.append([c.x, c.y, b.color_idx, b.sp, 1 if b.star else 0])
	var bls: Array = []
	for bl in blockers:
		bls.append(bl._t)
	_snap = {
		"level": level, "cells": cells, "moves": moves, "score": score, "combo": combo,
		"shots": shots, "collected": collected, "drop_counter": drop_counter,
		"lowered": roundi((board.top_y - board.start_top) / GC.ROW_H),
		"queue": queue.duplicate(true), "blockers": bls,
	}


## Called when the app is backgrounded or closed mid-level.
func save_snapshot() -> void:
	if state == St.DONE or _snap.is_empty():
		return
	GameData.save_resume(_snap)


## Rebuilds the level from a snapshot, skipping anything invalid in it.
func _restore(snap: Dictionary) -> bool:
	var cells: Variant = snap.get("cells")
	if not cells is Array or (cells as Array).is_empty():
		GameData.clear_resume()
		return false
	board.clear_all()
	board.top_y = board.start_top + clampi(int(snap.get("lowered", 0)), 0, 12) * GC.ROW_H
	for e in cells:
		if not e is Array or (e as Array).size() < 5:
			continue
		var k := Vector2i(int(e[0]), int(e[1]))
		var col := int(e[2])
		var sp := int(e[3])
		if not GC.valid_cell(k) or board.grid.has(k) or col < -1 or col >= GC.COLORS.size():
			continue
		if sp < GC.Sp.NONE or sp > GC.Sp.CAGE or (col < 0 and sp == GC.Sp.NONE):
			continue
		board.add_bubble(k, col, sp, int(e[4]) == 1)
	board.queue_redraw()
	if board.count_colored() == 0 and str(objective["type"]) != "rescue" and str(objective["type"]) != "friend":
		board.load_level(def)
		GameData.clear_resume()
		return false
	moves = clampi(int(snap.get("moves", moves)), 1, 99)
	score = maxi(0, int(snap.get("score", 0)))
	combo = maxi(0, int(snap.get("combo", 0)))
	shots = maxi(0, int(snap.get("shots", 0)))
	collected = maxi(0, int(snap.get("collected", 0)))
	cages_left = board.count_cages()
	if drop_every > 0:
		drop_counter = clampi(int(snap.get("drop_counter", drop_every)), 1, drop_every)
	var q: Variant = snap.get("queue")
	if q is Array and (q as Array).size() >= 2:
		queue.clear()
		for item in q:
			if item is Dictionary:
				queue.append({"c": clampi(int(item.get("c", 0)), -1, GC.COLORS.size() - 1),
						"sp": clampi(int(item.get("sp", 0)), GC.Sp.NONE, GC.Sp.FIRE)})
		_validate_queue()
		_refill_queue()
	var bls: Variant = snap.get("blockers")
	if bls is Array:
		for i in mini((bls as Array).size(), blockers.size()):
			blockers[i]._t = float(bls[i])
	return true


func _show_resume_intro() -> void:
	state = St.INTRO
	var m := Modal.open(overlay, "Welcome Back!")
	m.add_text("Level %d is just as you left it." % level, 30, UI.TEXT)
	m.add_text("%d moves left  ·  score %d" % [moves, score], 28, UI.MUTED)
	m.add_button("Continue", UI.GREEN, m.close, "play")
	m.add_button("Restart Level", UI.BLUE, func() -> void:
		GameData.clear_resume()
		Router.go("game"), "retry")
	m.closed.connect(func() -> void:
		if state == St.INTRO:
			state = St.AIM
			_take_snapshot())


# ---------------------------------------------------------------- play with friends

## Before each turn: hide the board behind a "pass the phone" card so the
## next player takes over deliberately (and the last one can't fire by accident).
func _show_party_handoff() -> void:
	state = St.INTRO
	var i := party.current_index()
	var m := Modal.open(overlay, "", false)
	m.back_action = _party_quit_confirm
	m.add_text("Turn %d of %d" % [party.turn + 1, party.players.size()], 26, UI.MUTED)
	var name_lbl := UI.label(party.player_name(i), 58, party.player_color(i), HORIZONTAL_ALIGNMENT_CENTER, 10)
	name_lbl.name = "TurnName"
	m.box.add_child(name_lbl)
	m.add_text("Pass the phone to %s" % party.player_name(i) if party.turn > 0 else "%s goes first" % party.player_name(i), 30, UI.TEXT)
	m.add_text("%d shots  ·  same board for everyone" % party.shots, 26, UI.MUTED)
	if party.leader_score() > 0:
		m.add_text("Score to beat: %d" % party.leader_score(), 30, UI.GOLD)
	var go := m.add_button("I'm %s, start!" % party.player_name(i), UI.GREEN, m.close, "play")
	go.name = "StartTurn"
	m.closed.connect(func() -> void:
		if state == St.INTRO:
			state = St.AIM)


## A turn ends when the board is cleared, the shots run out or the bubbles
## reach the line. Clearing early pays the unused shots as a bonus.
func _party_turn_over(reason: String) -> void:
	state = St.DONE
	var cleared := reason == "cleared"
	var bonus := 0
	if cleared:
		bonus = moves * GC.MOVE_BONUS
		score += bonus
		fx.confetti(60)
		Audio.play("win")
	else:
		Audio.play("lose" if reason == "danger" else "pop")
	_update_hud()
	var i := party.current_index()
	party.record_turn(score, shots, cleared)
	await UI.wait(self, 0.8)
	var m := Modal.open(overlay, "", false)
	m.back_action = _party_quit_confirm
	m.add_text(party.player_name(i), 46, party.player_color(i))
	var why := {"cleared": "Board cleared!", "moves": "Out of shots", "danger": "The bubbles reached the line"}
	m.add_text(str(why.get(reason, "")), 28, UI.MUTED)
	m.add_text("%d points" % score, 48, UI.GOLD)
	if bonus > 0:
		m.add_text("includes %d for unused shots" % bonus, 24, UI.MUTED)
	var nxt := party.current_index()
	if nxt >= 0:
		var b := m.add_button("Pass to %s" % party.player_name(nxt), UI.GREEN, func() -> void: Router.go("game"), "next")
		b.name = "NextTurn"
	else:
		var b := m.add_button("See Results", UI.GREEN, func() -> void: Router.go("party_results"), "trophy")
		b.name = "NextTurn"


func _party_pause() -> void:
	get_tree().paused = true
	aiming = false
	shooter.show_path = false
	var m := Modal.open(overlay, "Paused", false)
	m.back_action = func() -> void: _resume(m)
	m.add_text("%s's turn  ·  %d shots left" % [party.player_name(party.current_index()), moves], 28, UI.MUTED)
	m.add_button("Resume", UI.GREEN, func() -> void: _resume(m), "play")
	m.add_button("End Match", UI.GREY, _party_quit_confirm, "home")


func _party_quit_confirm() -> void:
	var c := Modal.open(overlay, "End the match?")
	c.add_text("Scores from this match won't be kept.", 28, UI.MUTED)
	var row := c.add_row()
	c.add_row_button(row, "Keep Playing", UI.GREEN, c.close)
	c.add_row_button(row, "End", UI.RED, func() -> void:
		Party.current = null
		Router.go("party"))
