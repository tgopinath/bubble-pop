extends Control
## Achievements: progress for each goal; claim coin rewards when complete.

var _list: VBoxContainer


func _ready() -> void:
	var v := UI.screen(self)
	var bar := UI.top_bar("Achievements", _back)
	bar.add_child(CoinPill.new())
	v.add_child(bar)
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
	for ch in _list.get_children():
		ch.queue_free()
	var done := 0
	for a in GameData.ACHIEVEMENTS:
		if GameData.ach_state(a) == "claimed":
			done += 1
	_list.add_child(UI.label("%d of %d complete" % [done, GameData.ACHIEVEMENTS.size()], 26, UI.MUTED))
	# ready-to-claim first, then in progress, then claimed
	var order := {"ready": 0, "locked": 1, "claimed": 2}
	var items: Array = GameData.ACHIEVEMENTS.duplicate()
	items.sort_custom(func(x: Dictionary, y: Dictionary) -> bool:
		return order[GameData.ach_state(x)] < order[GameData.ach_state(y)])
	for a in items:
		_list.add_child(_row(a))


func _row(a: Dictionary) -> PanelContainer:
	var state := GameData.ach_state(a)
	var card := UI.card(Color(0.2, 0.17, 0.45, 0.95) if state == "ready" else UI.CARD, 24, 18)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 16)
	card.add_child(h)
	h.add_child(Icon.make("trophy", 64, UI.GOLD if state != "locked" else Color(1, 1, 1, 0.35)))
	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 4)
	h.add_child(vb)
	vb.add_child(UI.label(str(a["title"]), 28, UI.TEXT, HORIZONTAL_ALIGNMENT_LEFT))
	vb.add_child(UI.label(str(a["desc"]), 20, UI.MUTED, HORIZONTAL_ALIGNMENT_LEFT))
	var goal := int(a["goal"])
	var prog := mini(GameData.stat(str(a["stat"])), goal)
	var pb := ProgressBar.new()
	pb.max_value = goal
	pb.value = prog
	pb.show_percentage = false
	pb.custom_minimum_size = Vector2(0, 16)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0, 0, 0, 0.35)
	bg.set_corner_radius_all(8)
	var fg := StyleBoxFlat.new()
	fg.bg_color = UI.GREEN if state != "locked" else UI.BLUE
	fg.set_corner_radius_all(8)
	pb.add_theme_stylebox_override("background", bg)
	pb.add_theme_stylebox_override("fill", fg)
	vb.add_child(pb)
	vb.add_child(UI.label("%d / %d" % [prog, goal], 18, UI.MUTED, HORIZONTAL_ALIGNMENT_LEFT))
	match state:
		"ready":
			var b := UI.button("  +%d" % int(a["reward"]), UI.GREEN, Vector2(180, 80), 28, "coin")
			b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			b.pressed.connect(func() -> void:
				var got := GameData.claim_achievement(str(a["id"]))
				if got > 0:
					Audio.play("coin")
					Router.toast("+%d coins" % got)
					_refresh())
			h.add_child(b)
		"claimed":
			h.add_child(Icon.make("check", 56, UI.GREEN))
		_:
			h.add_child(UI.label("+%d" % int(a["reward"]), 24, UI.GOLD))
	return card


func _back() -> void:
	Router.back_from_secondary()


func on_back() -> void:
	_back()
