class_name Shooter
extends Node2D
## Bubble launcher: barrel, loaded bubble, next-bubble preview and the
## animated dotted trajectory with a ghost of the landing cell.

var angle := -PI / 2.0
var cur := {"c": 0, "sp": GC.Sp.NONE}
var nxt := {"c": 0, "sp": GC.Sp.NONE}
var path := PackedVector2Array()
var ghost := Vector2.INF
var show_path := false
var next_offset := Vector2(-124, 46)
var glyph := false
var _t := 0.0
var _recoil := 0.0
var _load := 1.0
var _swap := 1.0
## Reused every frame instead of allocating new polygon arrays.
var _quad := PackedVector2Array([Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])
var _strip := PackedVector2Array([Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])


func _process(delta: float) -> void:
	_t += delta
	_recoil = move_toward(_recoil, 0.0, delta * 60.0)
	_load = move_toward(_load, 1.0, delta * 5.0)
	_swap = move_toward(_swap, 1.0, delta * 6.0)
	queue_redraw()


func fired() -> void:
	_recoil = 14.0
	_load = 0.0


func swapped() -> void:
	_swap = 0.0
	_load = 0.4


func _shot_color(q: Dictionary) -> Color:
	var c := int(q["c"])
	if c >= 0:
		return GC.color_of(c)
	match int(q["sp"]):
		GC.Sp.BOMB:
			return Color(1.0, 0.55, 0.2)
		GC.Sp.LIGHTNING:
			return Color(0.55, 0.75, 1.0)
		GC.Sp.FIRE:
			return Color(1.0, 0.45, 0.15)
	return Color.WHITE


func _draw() -> void:
	if show_path and path.size() >= 2:
		_draw_path()
	# pedestal
	draw_circle(Vector2(0, 40), 82.0, Color(0.04, 0.07, 0.19, 0.92))
	draw_arc(Vector2(0, 40), 82.0, PI, TAU, 40, Color(0.35, 0.5, 0.95, 0.55), 4.0)
	# barrel
	var dir := Vector2.from_angle(angle)
	var nrm := Vector2(-dir.y, dir.x)
	var back := -dir * _recoil
	var length := 98.0
	var base_w := 27.0
	var tip_w := 20.0
	_quad[0] = back + nrm * base_w
	_quad[1] = back - nrm * base_w
	_quad[2] = back + dir * length - nrm * tip_w
	_quad[3] = back + dir * length + nrm * tip_w
	draw_colored_polygon(_quad, Color(0.62, 0.72, 1.0))
	_strip[0] = back + nrm * base_w * 0.55
	_strip[1] = back + nrm * base_w * 0.15
	_strip[2] = back + dir * length + nrm * tip_w * 0.15
	_strip[3] = back + dir * length + nrm * tip_w * 0.55
	draw_colored_polygon(_strip, Color(0.9, 0.94, 1.0, 0.7))
	var tip := back + dir * length
	draw_line(tip - nrm * (tip_w + 5.0), tip + nrm * (tip_w + 5.0), Color(0.36, 0.5, 1.0), 12.0)
	# hub + loaded bubble
	var col := _shot_color(cur)
	draw_circle(Vector2.ZERO, 47.0, Color(0.18, 0.26, 0.58))
	draw_arc(Vector2.ZERO, 47.0, 0.0, TAU, 48, col, 5.0)
	var r := GC.R * (0.35 + 0.65 * _load)
	BubbleArt.draw_bubble(self, Vector2.ZERO, r, int(cur["c"]), int(cur["sp"]), false, glyph, 1.0, _t)
	# next bubble + swap hint
	draw_circle(next_offset, 34.0, Color(0.04, 0.07, 0.19, 0.92))
	BubbleArt.draw_bubble(self, next_offset, 24.0 * (0.5 + 0.5 * _swap), int(nxt["c"]), int(nxt["sp"]), false, glyph, 1.0, _t)
	draw_arc(next_offset, 34.0, PI * 1.15, PI * 1.85, 10, Color(1, 1, 1, 0.5), 3.0)
	draw_arc(next_offset, 34.0, PI * 0.15, PI * 0.85, 10, Color(1, 1, 1, 0.5), 3.0)


func _draw_path() -> void:
	var spacing := 26.0
	var col := _shot_color(cur)
	var total := 0.0
	var next_d := fmod(_t * 70.0, spacing) + 56.0
	for i in range(path.size() - 1):
		var a := path[i] - position
		var b := path[i + 1] - position
		var seg := a.distance_to(b)
		if seg <= 0.001:
			continue
		while next_d <= total + seg:
			var p := a.lerp(b, (next_d - total) / seg)
			var fade := clampf(1.0 - next_d / 1700.0, 0.3, 1.0)
			draw_circle(p, 6.5, Color(0, 0, 0, 0.25 * fade))
			draw_circle(p, 5.5, Color(col.r, col.g, col.b, 0.9 * fade))
			next_d += spacing
		total += seg
	if ghost != Vector2.INF:
		var g := ghost - position
		draw_circle(g, GC.R - 4.0, Color(col.r, col.g, col.b, 0.16))
		draw_arc(g, GC.R - 2.0, 0.0, TAU, 32, Color(col, 0.65), 3.0)
