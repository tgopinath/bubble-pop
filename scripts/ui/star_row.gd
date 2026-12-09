class_name StarRow
extends Control
## Three stars that pop in one after another (level-complete screen).

var target := 0
var _shown: Array[float] = [0.0, 0.0, 0.0]
var _t := 0.0


func _init() -> void:
	custom_minimum_size = Vector2(380, 130)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(delta: float) -> void:
	_t += delta
	for i in 3:
		if i < target and _t >= 0.35 + i * 0.32:
			if _shown[i] == 0.0:
				Audio.play("star", 1.0 + i * 0.12)
			_shown[i] = minf(1.0, _shown[i] + delta * 5.0)
	queue_redraw()


func _draw() -> void:
	for i in 3:
		var big := i == 1
		var c := Vector2(size.x * 0.5 + (i - 1) * 118.0, 70.0 - (14.0 if big else 0.0))
		var r := 52.0 if big else 42.0
		BubbleArt.fill_poly(self, BubbleArt.star_points(r, r * 0.45), c + Vector2(0, 4), Color(0, 0, 0, 0.35))
		BubbleArt.fill_poly(self, BubbleArt.star_points(r, r * 0.45), c, Color(1, 1, 1, 0.12))
		var k := _shown[i]
		if k > 0.0:
			var sc := k * (1.0 + 0.35 * sin(k * PI))
			BubbleArt.fill_poly(self, BubbleArt.star_points(r * sc, r * 0.45 * sc), c, UI.GOLD)
			BubbleArt.fill_poly(self, BubbleArt.star_points(r * sc * 0.45, r * 0.2 * sc), c - Vector2(r * 0.18, r * 0.2) * sc, Color(1, 1, 0.85, 0.6))
