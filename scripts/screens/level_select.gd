extends Control
## Level map: worlds of 30 levels (one story chapter each), shown a page of
## ten worlds (300 levels) at a time so 2,100 levels stay light. Opens on the
## page with the current level and scrolls to it.

const WORLDS := ["Candy Shore", "Lagoon Lights", "Coral Caves", "Mint Meadows", "Sunset Peaks",
		"Frost Hollow", "Lava Lane", "Starfall Sky", "Neon Reef", "Cosmic Crown"]
const PER_WORLD := 30
const PAGE_WORLDS := 10
static var page := -1 # remembered while the app runs; -1 = the current level's page

var _scroll: ScrollContainer
var _current: LevelNode
var _page_lbl: Label
var _turning := false


static func pages() -> int:
	return ceili(GameData.MAX_LEVEL / float(PER_WORLD * PAGE_WORLDS))


static func world_name(w: int) -> String:
	if w < WORLDS.size():
		return WORLDS[w]
	return "%s Village" % Story.season_of(w)["name"]


func _ready() -> void:
	var v := UI.screen(self)
	var bar := UI.top_bar("Levels", _back)
	bar.add_child(CoinPill.new())
	v.add_child(bar)
	v.add_child(UI.label("%d / %d stars collected" % [GameData.total_stars(), GameData.MAX_LEVEL * 3], 26, UI.MUTED))
	var unlocked := GameData.unlocked()
	if page < 0:
		page = LevelGen.world_of(unlocked) / PAGE_WORLDS
	page = clampi(page, 0, pages() - 1)
	var nav := HBoxContainer.new()
	nav.alignment = BoxContainer.ALIGNMENT_CENTER
	nav.add_theme_constant_override("separation", 16)
	var prev := UI.icon_button("back", UI.CARD_LIGHT, 72.0)
	prev.name = "PrevPage"
	prev.disabled = page == 0
	prev.pressed.connect(func() -> void: turn_page(-1))
	nav.add_child(prev)
	var first_lv := page * PAGE_WORLDS * PER_WORLD + 1
	_page_lbl = UI.label("Levels %d - %d" % [first_lv, mini(first_lv + PAGE_WORLDS * PER_WORLD - 1, GameData.MAX_LEVEL)], 28, UI.TEXT)
	_page_lbl.custom_minimum_size.x = 320
	nav.add_child(_page_lbl)
	var nxt := UI.icon_button("next", UI.CARD_LIGHT, 72.0)
	nxt.name = "NextPage"
	nxt.disabled = page >= pages() - 1
	nxt.pressed.connect(func() -> void: turn_page(1))
	nav.add_child(nxt)
	v.add_child(nav)

	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(_scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 22)
	_scroll.add_child(list)

	var w_end := mini((page + 1) * PAGE_WORLDS, LevelGen.world_of(GameData.MAX_LEVEL) + 1)
	for w in range(page * PAGE_WORLDS, w_end):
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
	vb.add_child(UI.label("World %d  ·  %s" % [w + 1, world_name(w)], 30, UI.TEXT, HORIZONTAL_ALIGNMENT_LEFT))
	var f := Story.friend_label(w)
	vb.add_child(UI.label("Levels %d - %d  ·  %s" % [first, last, ("%s is free" % Story.friend(w)["name"]) if GameData.friend_freed(w) else "free " + f],
			22, UI.MUTED, HORIZONTAL_ALIGNMENT_LEFT))
	h.add_child(vb)
	var got := 0
	for n in range(first, last + 1):
		got += GameData.stars_for(n)
	h.add_child(UI.label("%d / %d" % [got, PER_WORLD * 3], 26, UI.GOLD))
	return card


func current_page() -> int:
	return page


func turn_page(d: int) -> void:
	var np := clampi(page + d, 0, pages() - 1)
	if np == page:
		return
	page = np
	_turning = true
	Router.reload_current()


## Leaving the map (to play, the menu, the shop...) forgets a manually turned
## page, so the map always reopens on the current level.
func _exit_tree() -> void:
	if not _turning:
		page = -1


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
