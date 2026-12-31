class_name ReactionFace
extends Control
## One of the fixed online reactions (RoomLogic.REACTIONS), drawn in code:
## smile, wow, laugh, oops, heart, star. There is no chat: these are the only
## things players can send each other.

var kind := 0


static func make(k: int, sz: float = 64.0) -> ReactionFace:
	var f := ReactionFace.new()
	f.kind = k
	f.custom_minimum_size = Vector2(sz, sz)
	f.size = Vector2(sz, sz)
	f.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return f


func _draw() -> void:
	var s := minf(size.x, size.y)
	var c := size * 0.5
	var ink := Color(0.16, 0.1, 0.05)
	var name_ := str(RoomLogic.REACTIONS[clampi(kind, 0, RoomLogic.REACTIONS.size() - 1)])
	match name_:
		"heart":
			var pts := PackedVector2Array()
			for k in 48:
				var t := TAU * k / 48.0
				var x := 16.0 * pow(sin(t), 3)
				var y := -(13.0 * cos(t) - 5.0 * cos(2.0 * t) - 2.0 * cos(3.0 * t) - cos(4.0 * t))
				pts.append(c + Vector2(x, y + 1.5) * s / 36.0)
			draw_colored_polygon(pts, Color(1.0, 0.33, 0.5))
			draw_circle(c + Vector2(-0.18, -0.14) * s, s * 0.06, Color(1, 1, 1, 0.55))
		"star":
			BubbleArt.unit_poly(self, "star", c, s * 0.46, UI.GOLD)
		_:
			draw_circle(c, s * 0.46, Color(1.0, 0.8, 0.25))
			draw_circle(c + Vector2(-0.12, -0.14) * s, s * 0.16, Color(1, 1, 1, 0.25))
			var ey := c.y - s * 0.1
			match name_:
				"smile":
					draw_circle(Vector2(c.x - s * 0.15, ey), s * 0.055, ink)
					draw_circle(Vector2(c.x + s * 0.15, ey), s * 0.055, ink)
					draw_arc(c + Vector2(0, s * 0.02), s * 0.24, 0.35, PI - 0.35, 16, ink, s * 0.06, true)
				"wow":
					draw_circle(Vector2(c.x - s * 0.15, ey), s * 0.07, ink)
					draw_circle(Vector2(c.x + s * 0.15, ey), s * 0.07, ink)
					draw_circle(c + Vector2(0, s * 0.2), s * 0.1, ink)
				"laugh":
					draw_arc(Vector2(c.x - s * 0.15, ey + s * 0.03), s * 0.08, PI + 0.3, TAU - 0.3, 8, ink, s * 0.05, true)
					draw_arc(Vector2(c.x + s * 0.15, ey + s * 0.03), s * 0.08, PI + 0.3, TAU - 0.3, 8, ink, s * 0.05, true)
					var m := PackedVector2Array()
					for k in 13:
						var t := PI * k / 12.0
						m.append(c + Vector2(cos(t) * 0.25, 0.06 + sin(t) * 0.22) * s)
					draw_colored_polygon(m, ink)
				"oops":
					draw_circle(Vector2(c.x - s * 0.15, ey), s * 0.055, ink)
					draw_circle(Vector2(c.x + s * 0.15, ey), s * 0.055, ink)
					var w := PackedVector2Array()
					for k in 9:
						w.append(c + Vector2(-0.2 + 0.05 * k, 0.22 + (0.04 if k % 2 == 0 else -0.02)) * s)
					draw_polyline(w, ink, s * 0.05, true)
