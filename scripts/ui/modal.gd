class_name Modal
extends Control
## Reusable dialog: dimmed backdrop + animated card. Works while the tree is
## paused and registers with Router so the Android back button closes it.

signal closed

var panel: PanelContainer
var box: VBoxContainer
var dismissable := true
var back_action: Callable = Callable()
var _dim: ColorRect
var _closing := false


static func open(parent: Node, title: String = "", can_dismiss: bool = true, width: float = 620.0) -> Modal:
	var m := Modal.new()
	m.dismissable = can_dismiss
	parent.add_child(m)
	m._build(title, width)
	return m


func _build(title: String, width: float) -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_dim = ColorRect.new()
	_dim.color = Color(0.01, 0.02, 0.08, 0.0)
	_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dim.gui_input.connect(_on_dim_input)
	add_child(_dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	panel = UI.card(UI.CARD_SOLID, 36, 32)
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.custom_minimum_size.x = minf(width, get_viewport_rect().size.x - 32.0)
	center.add_child(panel)
	box = VBoxContainer.new()
	box.add_theme_constant_override("separation", 18)
	panel.add_child(box)
	if title != "":
		box.add_child(UI.label(title, 46, UI.GOLD, HORIZONTAL_ALIGNMENT_CENTER, 10))
	Router.modal_stack.append(self)
	panel.modulate.a = 0.0
	panel.scale = Vector2(0.85, 0.85)
	_animate_in.call_deferred()


func _animate_in() -> void:
	panel.pivot_offset = panel.size * 0.5
	var tw := create_tween().set_parallel(true)
	tw.tween_property(_dim, "color:a", 0.72, 0.2)
	tw.tween_property(panel, "modulate:a", 1.0, 0.18)
	tw.tween_property(panel, "scale", Vector2.ONE, 0.32).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func close() -> void:
	if _closing:
		return
	_closing = true
	Router.modal_stack.erase(self)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tw := create_tween().set_parallel(true)
	tw.tween_property(_dim, "color:a", 0.0, 0.15)
	tw.tween_property(panel, "modulate:a", 0.0, 0.15)
	tw.tween_property(panel, "scale", Vector2(0.9, 0.9), 0.15)
	tw.chain().tween_callback(queue_free)
	closed.emit()


func handle_back() -> void:
	if back_action.is_valid():
		back_action.call()
	elif dismissable:
		close()


func auto_close(seconds: float) -> void:
	var tm := Timer.new()
	tm.one_shot = true
	tm.wait_time = seconds
	tm.autostart = true
	tm.timeout.connect(close)
	add_child(tm)


func _on_dim_input(e: InputEvent) -> void:
	if dismissable and e is InputEventMouseButton and (e as InputEventMouseButton).pressed:
		close()


# ---------------------------------------------------------------- content helpers

func add_text(text: String, size: int = 30, col: Color = UI.TEXT) -> Label:
	var l := UI.wrap_label(text, size, col, panel.custom_minimum_size.x - 64.0)
	box.add_child(l)
	return l


func add_button(text: String, col: Color, cb: Callable = Callable(), icon: String = "") -> AnimButton:
	var b := UI.button(text, col, Vector2(0, 92), 32, icon)
	if cb.is_valid():
		b.pressed.connect(cb)
	box.add_child(b)
	return b


func add_row() -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 14)
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(h)
	return h


func add_row_button(row: HBoxContainer, text: String, col: Color, cb: Callable, icon: String = "") -> AnimButton:
	var b := UI.button(text, col, Vector2(0, 88), 28, icon)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.pressed.connect(cb)
	row.add_child(b)
	return b
