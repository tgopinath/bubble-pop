class_name BadgeDot
extends Control
## Pulsing red notification dot with an optional count.

var count := 0
var _t := 0.0


func _init() -> void:
	size = Vector2(34, 34)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(delta: float) -> void:
	_t += delta
	visible = count > 0
	queue_redraw()


func _draw() -> void:
	var c := size * 0.5
	var r := 15.0 + sin(_t * 5.0) * 1.5
	draw_circle(c, r + 3.0, Color(0.04, 0.07, 0.2))
	draw_circle(c, r, UI.RED)
	UI.font().draw_string(get_canvas_item(), Vector2(0, c.y + 7.0), str(count), HORIZONTAL_ALIGNMENT_CENTER, size.x, 20, Color.WHITE)
