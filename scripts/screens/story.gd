extends Control
## Story book: every chapter reached so far, its season and animal friend
## (freed or still caged). Tap a chapter to read its story cards again.

var _list: VBoxContainer


func _ready() -> void:
	var v := UI.screen(self)
	v.add_child(UI.top_bar("Story", _back))
	var total := Story.chapters(GameData.MAX_LEVEL)
	v.add_child(UI.label("%d of %d friends rescued" % [GameData.friends_freed(), total], 28, UI.GOLD))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 12)
	scroll.add_child(_list)
	var reached := mini(Story.chapter_of(GameData.unlocked()), total - 1)
	for ch in reached + 1:
		_list.add_child(_row(ch, total))
	if reached + 1 < total:
		_list.add_child(UI.label("%d more chapters ahead" % (total - reached - 1), 24, UI.MUTED))


func _row(ch: int, total: int) -> PanelContainer:
	var freed := GameData.friend_freed(ch)
	var card := UI.card(Color(0.12, 0.32, 0.26, 0.95) if freed else UI.CARD, 22, 14)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 14)
	card.add_child(h)
	h.add_child(FriendPortrait.make(ch, not freed, 96.0))
	var t := VBoxContainer.new()
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t.add_child(UI.label("Chapter %d  ·  %s" % [ch + 1, Story.season_of(ch)["name"]], 26, UI.TEXT, HORIZONTAL_ALIGNMENT_LEFT))
	t.add_child(UI.label(Story.friend_label(ch) + ("  ·  free" if freed else "  ·  level %d" % Story.finale_level(ch)), 22, UI.MUTED, HORIZONTAL_ALIGNMENT_LEFT))
	h.add_child(t)
	var b := UI.button("Read", UI.BLUE, Vector2(130, 72), 26)
	b.name = "Read_%d" % ch
	b.pressed.connect(func() -> void:
		var m := StoryCard.intro(self, ch)
		if freed:
			m.closed.connect(func() -> void: StoryCard.outro(self, ch, total)))
	h.add_child(b)
	return card


func _back() -> void:
	Router.back_from_secondary()


func on_back() -> void:
	_back()
