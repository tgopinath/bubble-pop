extends Control
## Level map: 10 themed worlds x 30 levels, scrolls to the current level.

const WORLDS := ["Candy Shore", "Lagoon Lights", "Coral Caves", "Mint Meadows", "Sunset Peaks",
		"Frost Hollow", "Lava Lane", "Starfall Sky", "Neon Reef", "Cosmic Crown"]
const PER_WORLD := 30

var _scroll: ScrollContainer
var _current: LevelNode


func _ready() -> void:
	var v := UI.screen(self)
	var bar := UI.top_bar("Levels", _back)
	bar.add_child(CoinPill.new())
	v.add_child(bar)
	v.add_child(UI.label("%d / %d stars collected" % [GameData.total_stars(), GameData.MAX_LEVEL * 3], 26, UI.MUTED))

	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(_scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 22)
	_scroll.add_child(list)

	var unlocked := GameData.unlocked()
	for w in WORLDS.size():
		var first := w * PER_WORLD + 1
		var last := first + PER_WORLD - 1
		list.add_child(_world_header(w, first, last, unlocked))
		var grid := GridContainer.new()
		grid.columns = 5
		grid.add_theme_constant_override("h_separation", 10)
		grid.add_theme_constant_override("v_separation", 8)
		grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		list.add_child(grid)
		for n in range(first, last + 1):
			var node := LevelNode.new()
			node.level = n
			node.stars = GameData.stars_for(n)
			node.locked = n > unlocked
			node.current = n == unlocked
			node.color_idx = w % GC.COLORS.size()
			node.chosen.connect(_choose)
			grid.add_child(node)
			if node.current:
				_current = node
	await get_tree().process_frame
	await get_tree().process_frame
	if _current and is_instance_valid(_current):
		_scroll.scroll_vertical = int(_current.global_position.y - _scroll.global_position.y - _scroll.size.y * 0.4)


func _world_header(w: int, first: int, last: int, unlocked: int) -> PanelContainer:
	var col := GC.color_of(w % GC.COLORS.size())
	var card := UI.card(Color(col.r * 0.35, col.g * 0.35, col.b * 0.55, 0.9), 24, 18)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 14)
	card.add_child(h)
	var ic := Icon.make("lock" if first > unlocked else "star", 46, Color(1, 1, 1, 0.7))
	h.add_child(ic)
	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_child(UI.label("World %d  ·  %s" % [w + 1, WORLDS[w]], 30, UI.TEXT, HORIZONTAL_ALIGNMENT_LEFT))
	vb.add_child(UI.label("Levels %d - %d" % [first, last], 22, UI.MUTED, HORIZONTAL_ALIGNMENT_LEFT))
	h.add_child(vb)
	var got := 0
	for n in range(first, last + 1):
		got += GameData.stars_for(n)
	h.add_child(UI.label("%d / %d" % [got, PER_WORLD * 3], 26, UI.GOLD))
	return card


func _choose(n: int) -> void:
	var def := LevelGen.generate(n)
	var m := Modal.open(self, "Level %d" % n)
	var sr := StarRow.new()
	sr.target = GameData.stars_for(n)
	m.box.add_child(sr)
	m.add_text(LevelGen.objective_text(def), 32, UI.TEXT)
	m.add_text("%d moves" % int(def["moves"]), 26, UI.MUTED)
	if GameData.best(n) > 0:
		m.add_text("Best score  %d" % GameData.best(n), 26, UI.GOLD)
	m.add_button("Play", UI.GREEN, func() -> void:
		GameData.current_level = n
		Router.go("game"), "play")


func _back() -> void:
	Router.go("menu")


func on_back() -> void:
	_back()
