class_name GameHUD
extends Control
## In-game heads-up display: pause, level, objective, score bar with star
## thresholds, moves counter and the swap hotspot.

signal pause_pressed
signal swap_pressed
signal booster_pressed(kind: String)

const KINDS := ["bomb", "rainbow", "lightning", "fire"]

var level_lbl: Label
var obj_lbl: Label
var moves_badge: MovesBadge
var bar: StarBar
var ceil_lbl: Label
var _count_lbls := {}
var _booster_btns: Array = []


class MovesBadge extends Control:
	var moves := 0
	var _t := 0.0
	var _pop := 0.0

	func set_moves(m: int) -> void:
		if m != moves:
			_pop = 1.0
		moves = m

	func _process(delta: float) -> void:
		_t += delta
		# redraw only while animating (pop after a move, or the low-moves pulse)
		if _pop > 0.0 or moves <= 5:
			_pop = move_toward(_pop, 0.0, delta * 4.0)
			queue_redraw()

	func _draw() -> void:
		var low := moves <= 5
		var c := size * 0.5
		var r := minf(size.x, size.y) * 0.5 - 4.0
		var col := UI.RED if low else UI.BLUE
		var rr := r * (1.0 + _pop * 0.12 + (0.04 * sin(_t * 8.0) if low else 0.0))
		draw_circle(c + Vector2(0, 5), rr, Color(0, 0, 0, 0.3))
		draw_circle(c, rr, col.darkened(0.3))
		draw_circle(c - Vector2(0, 3), rr - 5.0, col)
		draw_arc(c - Vector2(0, 3), rr - 14.0, PI * 1.1, PI * 1.6, 12, Color(1, 1, 1, 0.35), 5.0)
		var f := UI.font()
		var txt := str(moves)
		f.draw_string_outline(get_canvas_item(), Vector2(0, c.y + 12.0), txt, HORIZONTAL_ALIGNMENT_CENTER, size.x, 46, 8, Color(0, 0, 0, 0.35))
		f.draw_string(get_canvas_item(), Vector2(0, c.y + 12.0), txt, HORIZONTAL_ALIGNMENT_CENTER, size.x, 46, Color.WHITE)
		f.draw_string(get_canvas_item(), Vector2(0, c.y + 36.0), tr("MOVES"), HORIZONTAL_ALIGNMENT_CENTER, size.x, 16, Color(1, 1, 1, 0.85))


class StarBar extends Control:
	var score := 0
	var t2 := 1
	var t3 := 2
	var _track := StyleBoxFlat.new()
	var _fill := StyleBoxFlat.new()

	func _init() -> void:
		_track.bg_color = Color(0, 0, 0, 0.35)
		_track.set_corner_radius_all(14)
		_fill.bg_color = UI.GOLD
		_fill.set_corner_radius_all(14)

	func set_vals(s: int, a: int, b: int) -> void:
		score = s
		t2 = maxi(1, a)
		t3 = maxi(t2 + 1, b)
		queue_redraw()

	func _draw() -> void:
		var maxv := float(t3) * 1.08
		var k := clampf(score / maxv, 0.0, 1.0)
		draw_style_box(_track, Rect2(Vector2.ZERO, size))
		var fw := size.x * k
		if fw >= size.y:
			draw_style_box(_fill, Rect2(Vector2.ZERO, Vector2(fw, size.y)))
		for t in [t2, t3]:
			var x := size.x * float(t) / maxv
			var lit := score >= int(t)
			var col := UI.GOLD if lit else Color(1, 1, 1, 0.35)
			BubbleArt.unit_poly(self, "star", Vector2(x, size.y * 0.5 + 1.0), 15.0, Color(0, 0, 0, 0.4))
			BubbleArt.unit_poly(self, "star", Vector2(x, size.y * 0.5), 14.0, col)
		var f := UI.font()
		var txt := str(score)
		var tp := Vector2(14.0, size.y * 0.5 + 8.0)
		f.draw_string_outline(get_canvas_item(), tp, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, 6, Color(0, 0, 0, 0.6))
		f.draw_string(get_canvas_item(), tp, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color.WHITE)


func build(level: int, st: float, vw: float, launcher: Vector2, next_offset: Vector2) -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var top := Panel.new()
	top.add_theme_stylebox_override("panel", UI.panel_style(Color(0.06, 0.09, 0.22, 0.92), 30, 0))
	top.position = Vector2(12, st + 8)
	top.size = Vector2(vw - 24, 150)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(top)

	var pause := UI.icon_button("pause", UI.CARD_LIGHT, 84.0)
	pause.position = Vector2(28, st + 40)
	pause.pressed.connect(func() -> void: pause_pressed.emit())
	add_child(pause)

	level_lbl = UI.label("LEVEL %d" % level, 24, UI.MUTED)
	level_lbl.position = Vector2(124, st + 16)
	level_lbl.size = Vector2(vw - 280, 34)
	add_child(level_lbl)
	obj_lbl = UI.label("", 28, UI.TEXT)
	obj_lbl.position = Vector2(124, st + 50)
	obj_lbl.size = Vector2(vw - 280, 40)
	obj_lbl.clip_text = true
	add_child(obj_lbl)
	bar = StarBar.new()
	bar.position = Vector2(138, st + 104)
	bar.size = Vector2(vw - 308, 30)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bar)
	moves_badge = MovesBadge.new()
	moves_badge.position = Vector2(vw - 142, st + 22)
	moves_badge.size = Vector2(118, 118)
	moves_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(moves_badge)

	# Tap target over the next-bubble preview; GUI consumes it so it never aims.
	var swap := Button.new()
	swap.flat = true
	swap.focus_mode = Control.FOCUS_NONE
	swap.size = Vector2(104, 104)
	swap.position = launcher + next_offset - Vector2(52, 52)
	swap.pressed.connect(func() -> void: swap_pressed.emit())
	add_child(swap)
	var swap_lbl := UI.label("SWAP", 18, UI.MUTED)
	swap_lbl.position = launcher + next_offset + Vector2(-50, 36)
	swap_lbl.size = Vector2(100, 24)
	add_child(swap_lbl)

	ceil_lbl = UI.label("", 20, UI.AMBER)
	ceil_lbl.position = Vector2(14, st + 126)
	ceil_lbl.size = Vector2(124, 26)
	add_child(ceil_lbl)

	# booster bar: two power bubbles each side of the launcher
	var by := launcher.y + 102.0
	var xs := [24.0, 128.0, vw - 220.0, vw - 116.0]
	for i in KINDS.size():
		var kind: String = KINDS[i]
		var b := UI.icon_button(kind, Color(0.13, 0.19, 0.42), 92.0)
		b.position = Vector2(xs[i], by)
		b.pressed.connect(func() -> void: booster_pressed.emit(kind))
		add_child(b)
		var badge := PanelContainer.new()
		badge.add_theme_stylebox_override("panel", UI.pill_style(UI.PINK))
		badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		badge.position = Vector2(60, -8)
		var cl := UI.label("0", 20, Color.WHITE)
		badge.add_child(cl)
		b.add_child(badge)
		_count_lbls[kind] = cl
		_booster_btns.append(b)
	refresh_boosters()


## Friends matches: no power bubbles.
func hide_boosters() -> void:
	for b in _booster_btns:
		(b as Control).visible = false


## Replaces "LEVEL n" with e.g. the name of the player whose turn it is.
func set_title(text: String, col: Color) -> void:
	level_lbl.text = text
	level_lbl.add_theme_color_override("font_color", col)
	level_lbl.add_theme_font_size_override("font_size", 28)


func set_moves(m: int) -> void:
	moves_badge.set_moves(m)


func set_score(s: int, t2: int, t3: int) -> void:
	bar.set_vals(s, t2, t3)


func set_objective(text: String) -> void:
	obj_lbl.text = text


func refresh_boosters() -> void:
	for kind in _count_lbls.keys():
		var n := GameData.booster_count(kind)
		(_count_lbls[kind] as Label).text = str(n) if n > 0 else "+"


## n < 0 hides the ceiling countdown.
func set_ceiling(n: int) -> void:
	ceil_lbl.text = "" if n < 0 else "DROP IN %d" % n
