class_name Icon
extends Control
## Resolution-independent vector icons drawn in code (no image assets needed).

var icon := "star"
var color := Color.WHITE


static func make(icon_name: String, sz: float = 48.0, col: Color = Color.WHITE) -> Icon:
	var i := Icon.new()
	i.icon = icon_name
	i.color = col
	i.custom_minimum_size = Vector2(sz, sz)
	i.size = Vector2(sz, sz)
	i.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return i


func set_icon(icon_name: String) -> void:
	icon = icon_name
	queue_redraw()


func _fill(c: Vector2, s: float, rel: Array, col: Color) -> void:
	var pts := PackedVector2Array()
	for v in rel:
		pts.append(c + v * s)
	draw_colored_polygon(pts, col)


func _line(c: Vector2, s: float, rel: Array, col: Color, w: float) -> void:
	var pts := PackedVector2Array()
	for v in rel:
		pts.append(c + v * s)
	draw_polyline(pts, col, w, true)


func _draw() -> void:
	var s := minf(size.x, size.y)
	var c := size * 0.5
	var col := color
	var w := maxf(2.0, s * 0.1)
	var dark := Color(0.06, 0.09, 0.22, 0.55)
	match icon:
		"pause":
			draw_rect(Rect2(c + Vector2(-0.24, -0.28) * s, Vector2(0.17, 0.56) * s), col)
			draw_rect(Rect2(c + Vector2(0.07, -0.28) * s, Vector2(0.17, 0.56) * s), col)
		"play":
			_fill(c, s, [Vector2(-0.2, -0.32), Vector2(0.34, 0.0), Vector2(-0.2, 0.32)], col)
		"next":
			_fill(c, s, [Vector2(-0.3, -0.3), Vector2(0.14, 0.0), Vector2(-0.3, 0.3)], col)
			draw_rect(Rect2(c + Vector2(0.16, -0.3) * s, Vector2(0.12, 0.6) * s), col)
		"home":
			_fill(c, s, [Vector2(-0.4, -0.02), Vector2(0.0, -0.38), Vector2(0.4, -0.02)], col)
			draw_rect(Rect2(c + Vector2(-0.27, -0.05) * s, Vector2(0.54, 0.4) * s), col)
			draw_rect(Rect2(c + Vector2(-0.08, 0.13) * s, Vector2(0.16, 0.22) * s), dark)
		"retry":
			draw_arc(c, s * 0.27, -PI * 0.2, PI * 1.5, 28, col, w)
			var tip := c + Vector2.from_angle(-PI * 0.2) * s * 0.27
			_fill(tip, s, [Vector2(-0.17, -0.02), Vector2(0.11, -0.08), Vector2(0.02, 0.18)], col)
		"back":
			_line(c, s, [Vector2(0.12, -0.28), Vector2(-0.16, 0.0), Vector2(0.12, 0.28)], col, w * 1.3)
		"close":
			draw_line(c + Vector2(-0.24, -0.24) * s, c + Vector2(0.24, 0.24) * s, col, w * 1.2, true)
			draw_line(c + Vector2(0.24, -0.24) * s, c + Vector2(-0.24, 0.24) * s, col, w * 1.2, true)
		"check":
			_line(c, s, [Vector2(-0.28, 0.02), Vector2(-0.08, 0.22), Vector2(0.3, -0.2)], col, w * 1.3)
		"plus":
			draw_rect(Rect2(c + Vector2(-0.3, -0.07) * s, Vector2(0.6, 0.14) * s), col)
			draw_rect(Rect2(c + Vector2(-0.07, -0.3) * s, Vector2(0.14, 0.6) * s), col)
		"gear":
			var pts := PackedVector2Array()
			for i in 32:
				var rr := 0.40 if (i / 2) % 2 == 0 else 0.30
				pts.append(c + Vector2.from_angle(i * TAU / 32.0) * rr * s)
			draw_colored_polygon(pts, col)
			draw_circle(c, s * 0.13, dark)
		"star":
			BubbleArt.fill_poly(self, BubbleArt.star_points(s * 0.46, s * 0.2), c, UI.GOLD)
		"star_dim":
			BubbleArt.fill_poly(self, BubbleArt.star_points(s * 0.46, s * 0.2), c, Color(1, 1, 1, 0.18))
		"coin":
			draw_circle(c + Vector2(0, s * 0.03), s * 0.42, Color(0.8, 0.5, 0.05))
			draw_circle(c, s * 0.40, UI.GOLD)
			draw_circle(c, s * 0.28, Color(1.0, 0.70, 0.14))
			BubbleArt.fill_poly(self, BubbleArt.star_points(s * 0.17, s * 0.08), c, Color(1, 0.95, 0.7))
		"lock":
			draw_arc(c + Vector2(0, -0.08) * s, s * 0.19, PI, TAU, 16, col, w * 1.1)
			draw_rect(Rect2(c + Vector2(-0.28, -0.08) * s, Vector2(0.56, 0.42) * s), col)
			draw_circle(c + Vector2(0, 0.1) * s, s * 0.07, dark)
		"gift":
			draw_rect(Rect2(c + Vector2(-0.32, -0.08) * s, Vector2(0.64, 0.42) * s), col)
			draw_rect(Rect2(c + Vector2(-0.38, -0.22) * s, Vector2(0.76, 0.16) * s), col.lightened(0.15))
			draw_rect(Rect2(c + Vector2(-0.07, -0.22) * s, Vector2(0.14, 0.56) * s), UI.GOLD)
			draw_circle(c + Vector2(-0.13, -0.3) * s, s * 0.1, UI.GOLD)
			draw_circle(c + Vector2(0.13, -0.3) * s, s * 0.1, UI.GOLD)
		"cart":
			_fill(c, s, [Vector2(-0.3, -0.2), Vector2(0.36, -0.2), Vector2(0.26, 0.12), Vector2(-0.22, 0.12)], col)
			_line(c, s, [Vector2(-0.42, -0.32), Vector2(-0.3, -0.32), Vector2(-0.2, 0.12)], col, w)
			draw_circle(c + Vector2(-0.14, 0.27) * s, s * 0.07, col)
			draw_circle(c + Vector2(0.2, 0.27) * s, s * 0.07, col)
		"trophy":
			_fill(c, s, [Vector2(-0.26, -0.34), Vector2(0.26, -0.34), Vector2(0.18, 0.02), Vector2(0.0, 0.1), Vector2(-0.18, 0.02)], col)
			draw_arc(c + Vector2(-0.26, -0.18) * s, s * 0.12, PI * 0.5, PI * 1.5, 12, col, w * 0.8)
			draw_arc(c + Vector2(0.26, -0.18) * s, s * 0.12, -PI * 0.5, PI * 0.5, 12, col, w * 0.8)
			draw_rect(Rect2(c + Vector2(-0.05, 0.08) * s, Vector2(0.1, 0.14) * s), col)
			draw_rect(Rect2(c + Vector2(-0.22, 0.22) * s, Vector2(0.44, 0.12) * s), col)
		"music":
			draw_circle(c + Vector2(-0.12, 0.2) * s, s * 0.13, col)
			draw_rect(Rect2(c + Vector2(-0.02, -0.32) * s, Vector2(0.08, 0.54) * s), col)
			_fill(c, s, [Vector2(0.04, -0.32), Vector2(0.3, -0.18), Vector2(0.3, -0.06), Vector2(0.04, -0.18)], col)
		"sound":
			_fill(c, s, [Vector2(-0.36, -0.12), Vector2(-0.18, -0.12), Vector2(0.02, -0.3), Vector2(0.02, 0.3), Vector2(-0.18, 0.12), Vector2(-0.36, 0.12)], col)
			draw_arc(c + Vector2(0.04, 0) * s, s * 0.16, -0.9, 0.9, 10, col, w * 0.8)
			draw_arc(c + Vector2(0.04, 0) * s, s * 0.3, -0.9, 0.9, 14, col, w * 0.8)
		"vibrate":
			draw_rect(Rect2(c + Vector2(-0.15, -0.3) * s, Vector2(0.3, 0.6) * s), col, false, w * 0.8)
			_line(c, s, [Vector2(-0.3, -0.18), Vector2(-0.38, -0.08), Vector2(-0.3, 0.02), Vector2(-0.38, 0.12)], col, w * 0.6)
			_line(c, s, [Vector2(0.3, -0.18), Vector2(0.38, -0.08), Vector2(0.3, 0.02), Vector2(0.38, 0.12)], col, w * 0.6)
		"eye":
			var pts := PackedVector2Array()
			for i in 33:
				var a := i * TAU / 32.0
				pts.append(c + Vector2(cos(a) * 0.4, sin(a) * 0.22) * s)
			draw_polyline(pts, col, w * 0.8, true)
			draw_circle(c, s * 0.12, col)
		"ad":
			draw_rect(Rect2(c + Vector2(-0.38, -0.26) * s, Vector2(0.76, 0.52) * s), col, false, w * 0.8)
			_fill(c, s, [Vector2(-0.1, -0.14), Vector2(0.16, 0.0), Vector2(-0.1, 0.14)], col)
		"bolt":
			BubbleArt.fill_poly(self, BubbleArt.bolt_points(s * 0.4), c, UI.GOLD)
		"swap":
			draw_arc(c, s * 0.28, PI * 1.1, PI * 1.9, 12, col, w)
			draw_arc(c, s * 0.28, PI * 0.1, PI * 0.9, 12, col, w)
			_fill(c, s, [Vector2(0.18, -0.34), Vector2(0.36, -0.2), Vector2(0.14, -0.12)], col)
			_fill(c, s, [Vector2(-0.18, 0.34), Vector2(-0.36, 0.2), Vector2(-0.14, 0.12)], col)
		"moves":
			draw_circle(c, s * 0.44, UI.GREEN)
			var f := UI.font()
			var fs := int(s * 0.46)
			draw_string(f, Vector2(0, c.y + fs * 0.36), "+5", HORIZONTAL_ALIGNMENT_CENTER, size.x, fs, Color.WHITE)
		"bomb":
			BubbleArt.draw_bubble(self, c, s * 0.46, -1, GC.Sp.BOMB)
		"rainbow":
			BubbleArt.draw_bubble(self, c, s * 0.46, -1, GC.Sp.RAINBOW)
		"lightning":
			BubbleArt.draw_bubble(self, c, s * 0.46, -1, GC.Sp.LIGHTNING)
		"fire":
			BubbleArt.draw_bubble(self, c, s * 0.46, -1, GC.Sp.FIRE)
		"book":
			_fill(c, s, [Vector2(-0.38, -0.26), Vector2(-0.03, -0.2), Vector2(-0.03, 0.32), Vector2(-0.38, 0.26)], col)
			_fill(c, s, [Vector2(0.38, -0.26), Vector2(0.03, -0.2), Vector2(0.03, 0.32), Vector2(0.38, 0.26)], col)
			for i in 3:
				_line(c, s, [Vector2(-0.3, -0.12 + i * 0.12), Vector2(-0.1, -0.09 + i * 0.12)], dark, w * 0.35)
				_line(c, s, [Vector2(0.1, -0.09 + i * 0.12), Vector2(0.3, -0.12 + i * 0.12)], dark, w * 0.35)
		"podium":
			draw_rect(Rect2(c + Vector2(-0.13, -0.12) * s, Vector2(0.26, 0.44) * s), col)
			draw_rect(Rect2(c + Vector2(-0.4, 0.04) * s, Vector2(0.25, 0.28) * s), col)
			draw_rect(Rect2(c + Vector2(0.15, 0.12) * s, Vector2(0.25, 0.2) * s), col)
			BubbleArt.unit_poly(self, "star", c + Vector2(0, -0.28) * s, s * 0.13, col)
		"village":
			_fill(c, s, [Vector2(-0.42, 0.02), Vector2(-0.18, -0.3), Vector2(0.06, 0.02)], col)
			draw_rect(Rect2(c + Vector2(-0.36, 0.0) * s, Vector2(0.36, 0.32) * s), col)
			draw_rect(Rect2(c + Vector2(-0.24, 0.12) * s, Vector2(0.12, 0.2) * s), dark)
			draw_line(c + Vector2(0.26, 0.32) * s, c + Vector2(0.26, -0.12) * s, col, w * 0.7)
			draw_circle(c + Vector2(0.26, -0.18) * s, s * 0.16, col)
		"friends":
			# two heads and shoulders, one behind the other
			draw_circle(c + Vector2(0.15, -0.17) * s, s * 0.13, Color(col, 0.75))
			_fill(c, s, [Vector2(-0.04, 0.3), Vector2(-0.02, 0.06), Vector2(0.15, 0.0), Vector2(0.32, 0.06), Vector2(0.36, 0.3)], Color(col, 0.75))
			draw_circle(c + Vector2(-0.12, -0.1) * s, s * 0.15, col)
			_fill(c, s, [Vector2(-0.38, 0.36), Vector2(-0.34, 0.12), Vector2(-0.12, 0.05), Vector2(0.1, 0.12), Vector2(0.14, 0.36)], col)
		"globe":
			# a ball with a meridian and two latitude lines: "online"
			draw_arc(c, s * 0.36, 0.0, TAU, 40, col, w * 0.8, true)
			draw_line(c + Vector2(-0.36, 0.0) * s, c + Vector2(0.36, 0.0) * s, col, w * 0.6, true)
			var pts := PackedVector2Array()
			for k in 25:
				var t := -PI * 0.5 + PI * k / 24.0
				pts.append(c + Vector2(cos(t) * 0.16, sin(t) * 0.36) * s)
			draw_polyline(pts, col, w * 0.6, true)
			draw_line(c + Vector2(-0.3, -0.19) * s, c + Vector2(0.3, -0.19) * s, Color(col, 0.7), w * 0.45, true)
			draw_line(c + Vector2(-0.3, 0.19) * s, c + Vector2(0.3, 0.19) * s, Color(col, 0.7), w * 0.45, true)
		"link":
			# two chain links
			for k in [-1.0, 1.0]:
				var o := c + Vector2(0.13 * k, -0.13 * k) * s
				var pts := PackedVector2Array()
				for j in 33:
					var t := TAU * j / 32.0
					var v := Vector2(cos(t) * 0.22, sin(t) * 0.11).rotated(-PI / 4.0)
					pts.append(o + v * s)
				draw_polyline(pts, col, w * 0.7, true)
		_:
			draw_circle(c, s * 0.3, col)
