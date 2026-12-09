class_name ToggleSwitch
extends Control
## Animated on/off switch.

signal toggled_on(on: bool)

var on := false
var _k := 0.0
var _sb := StyleBoxFlat.new()


func _init() -> void:
	custom_minimum_size = Vector2(104, 56)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_sb.set_corner_radius_all(28)


func set_on(v: bool) -> void:
	on = v
	_k = 1.0 if v else 0.0
	queue_redraw()


func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton:
		var mb := e as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			on = not on
			Audio.play("click")
			toggled_on.emit(on)
			accept_event()


func _process(delta: float) -> void:
	var target := 1.0 if on else 0.0
	if absf(_k - target) > 0.001:
		_k = move_toward(_k, target, delta * 7.0)
		queue_redraw()


func _draw() -> void:
	var h := size.y
	_sb.bg_color = UI.GREY.lerp(UI.GREEN, _k)
	draw_style_box(_sb, Rect2(Vector2.ZERO, size))
	var kx := lerpf(h * 0.5, size.x - h * 0.5, _k)
	draw_circle(Vector2(kx, h * 0.5 + 2.0), h * 0.5 - 6.0, Color(0, 0, 0, 0.25))
	draw_circle(Vector2(kx, h * 0.5), h * 0.5 - 6.0, Color.WHITE)
