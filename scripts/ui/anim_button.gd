class_name AnimButton
extends Button
## Button with squash-on-press, springy release, optional idle pulse,
## a vector icon and a click sound.

var pulse := false
var sfx := "click"
var _icon: Icon = null
var _pulse_tw: Tween


func _ready() -> void:
	focus_mode = Control.FOCUS_NONE
	resized.connect(_on_resized)
	button_down.connect(_on_down)
	button_up.connect(_on_up)
	pressed.connect(_on_pressed)
	_on_resized()
	if pulse:
		_start_pulse()


func set_icon_name(icon_name: String, icon_size: float) -> void:
	if _icon:
		_icon.queue_free()
	_icon = Icon.make(icon_name, icon_size)
	add_child(_icon)
	_on_resized()


func _on_resized() -> void:
	pivot_offset = size * 0.5
	if _icon:
		if text == "":
			_icon.position = (size - _icon.size) * 0.5
		else:
			_icon.position = Vector2(22.0, (size.y - _icon.size.y) * 0.5 - 2.0)


func _on_down() -> void:
	if _pulse_tw:
		_pulse_tw.kill()
	var tw := create_tween()
	tw.tween_property(self, "scale", Vector2(0.92, 0.92), 0.07)


func _on_up() -> void:
	var tw := create_tween()
	tw.tween_property(self, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if pulse:
		tw.tween_callback(_start_pulse)


func _on_pressed() -> void:
	if sfx != "":
		Audio.play(sfx)


func _start_pulse() -> void:
	if _pulse_tw:
		_pulse_tw.kill()
	_pulse_tw = create_tween().set_loops()
	_pulse_tw.tween_property(self, "scale", Vector2(1.05, 1.05), 0.7).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_pulse_tw.tween_property(self, "scale", Vector2.ONE, 0.7).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
