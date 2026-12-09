class_name LevelNode
extends Control
## One level on the map: glossy numbered bubble, star rating, lock.
## Uses MOUSE_FILTER_PASS and a tap threshold so drag-scrolling the map
## never starts a level by accident.

signal chosen(level: int)

var level := 1
var stars := 0
var locked := true
var current := false
var color_idx := 0
var _press := Vector2.ZERO
var _pressing := false
var _t := 0.0


func _init() -> void:
	custom_minimum_size = Vector2(120, 146)
	mouse_filter = Control.MOUSE_FILTER_PASS


func _ready() -> void:
	pivot_offset = custom_minimum_size * 0.5
	set_process(current)


func _gui_input(e: InputEvent) -> void:
	if locked:
		return
	if e is InputEventMouseButton:
		var mb := e as InputEventMouseButton
		if mb.button_index != MOUSE_BUTTON_LEFT:
			return
		if mb.pressed:
			_press = mb.global_position
			_pressing = true
			scale = Vector2(0.92, 0.92)
		else:
			if _pressing and mb.global_position.distance_to(_press) < 24.0:
				Audio.play("click")
				chosen.emit(level)
			_pressing = false
			scale = Vector2.ONE
	elif e is InputEventMouseMotion and _pressing:
		if (e as InputEventMouseMotion).global_position.distance_to(_press) > 24.0:
			_pressing = false
			scale = Vector2.ONE


func _process(delta: float) -> void:
	_t += delta
	queue_redraw()


func _draw() -> void:
	var c := Vector2(size.x * 0.5, 56.0)
	var r := 46.0
	if current:
		draw_arc(c, r + 8.0 + sin(_t * 4.0) * 3.0, 0.0, TAU, 40, Color(1, 0.85, 0.3, 0.85), 5.0)
	var f := UI.font()
	if locked:
		BubbleArt.draw_bubble(self, c, r, -1, GC.Sp.STONE, false, false, 0.5)
		draw_arc(c + Vector2(0, -8), 11.0, PI, TAU, 14, Color(1, 1, 1, 0.55), 5.0)
		draw_rect(Rect2(c + Vector2(-16, -8), Vector2(32, 24)), Color(1, 1, 1, 0.55))
	else:
		BubbleArt.draw_bubble(self, c, r, color_idx, GC.Sp.NONE)
		var p := Vector2(0, c.y + 13.0)
		f.draw_string_outline(get_canvas_item(), p, str(level), HORIZONTAL_ALIGNMENT_CENTER, size.x, 36, 9, Color(0, 0, 0, 0.5))
		f.draw_string(get_canvas_item(), p, str(level), HORIZONTAL_ALIGNMENT_CENTER, size.x, 36, Color.WHITE)
	for i in 3:
		var sp := Vector2(c.x + (i - 1) * 30.0, 124.0 - (5.0 if i == 1 else 0.0))
		var col := UI.GOLD if i < stars else Color(1, 1, 1, 0.14)
		BubbleArt.fill_poly(self, BubbleArt.star_points(13.0, 6.0), sp, col)
