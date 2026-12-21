extends Control
## Home rebuilding: spend the stars earned in levels to restore Kayal's
## family home in Thenkoodu, step by step across five areas (Home.AREAS).
## Saved straight away, works offline.

var _view: HomeView
var _stars: Label
var _progress: Label
var _list: VBoxContainer


class HomeView extends Control:
	var built: Dictionary = {}
	var _t := 0.0

	func _process(delta: float) -> void:
		_t += delta
		queue_redraw()

	func _draw() -> void:
		Home.draw(self, Rect2(Vector2.ZERO, size), built, _t)


func _ready() -> void:
	var v := UI.screen(self)
	v.add_child(UI.top_bar("Kayal's Home", _back))
	_view = HomeView.new()
	_view.custom_minimum_size = Vector2(0, 380)
	_view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(_view)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 10)
	row.add_child(Icon.make("star", 44, UI.GOLD))
	_stars = UI.label("", 32, UI.GOLD)
	row.add_child(_stars)
	v.add_child(row)
	_progress = UI.label("", 24, UI.MUTED)
	v.add_child(_progress)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 12)
	scroll.add_child(_list)
	_refresh()


func _refresh() -> void:
	var built := {}
	for a in Home.AREAS:
		built[a["id"]] = GameData.home_built(str(a["id"]))
	_view.built = built
	_view.queue_redraw()
	_stars.text = "%d stars to spend" % GameData.home_stars()
	_progress.text = "%d of %d steps rebuilt  ·  win levels to earn stars" % [GameData.home_steps_built(), Home.step_count()]
	for ch in _list.get_children():
		ch.queue_free()
	for a in Home.AREAS:
		_list.add_child(_area_row(a))


func _area_row(a: Dictionary) -> PanelContainer:
	var id := str(a["id"])
	var steps: Array = a["steps"]
	var done := GameData.home_built(id)
	var nx := GameData.home_next(id)
	var card := UI.card(UI.CARD, 22, 14)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	card.add_child(h)
	var t := VBoxContainer.new()
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t.add_child(UI.label("%s  ·  %d/%d" % [a["name"], done, steps.size()], 28, UI.TEXT, HORIZONTAL_ALIGNMENT_LEFT))
	t.add_child(UI.label("Finished!" if nx.is_empty() else str(nx[0]), 22, UI.MUTED, HORIZONTAL_ALIGNMENT_LEFT))
	h.add_child(t)
	if nx.is_empty():
		h.add_child(Icon.make("check", 56, UI.GREEN))
	else:
		var cost := int(nx[1])
		var b := UI.button("%d" % cost, UI.GREEN if cost <= GameData.home_stars() else UI.GREY, Vector2(150, 76), 28, "star")
		b.name = "Build_" + id
		b.pressed.connect(func() -> void: _build(id))
		h.add_child(b)
	return card


func _build(id: String) -> void:
	var nx := GameData.home_next(id)
	if nx.is_empty():
		return
	if GameData.home_build(id):
		Audio.play("powerup")
		Router.toast("Rebuilt: %s" % str(nx[0]))
		if GameData.home_steps_built() == Home.step_count():
			Router.toast("Kayal's home is whole again!")
	else:
		Router.toast("Need %d more stars: win levels to earn them" % (int(nx[1]) - GameData.home_stars()))
	_refresh()


func _back() -> void:
	Router.back_from_secondary()


func on_back() -> void:
	_back()
