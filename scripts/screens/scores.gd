extends Control
## On-device leaderboards for pass-the-phone families: pick who's playing,
## then compare this week's points or the best scores on any level.
## Everything is stored in the local save; there is no server.

var mode := "week" # or "level", or "friends" (Play with Friends match wins)
var level := 1
var _who: Label
var _table: VBoxContainer
var _title: Label
var _week_btn: AnimButton
var _level_btn: AnimButton
var _friends_btn: AnimButton
var _nav: HBoxContainer


func _ready() -> void:
	level = clampi(GameData.current_level, 1, GameData.MAX_LEVEL)
	var v := UI.screen(self)
	v.add_child(UI.top_bar("Leaderboards", _back))

	var who := UI.card(UI.CARD, 22, 14)
	var wh := HBoxContainer.new()
	wh.add_theme_constant_override("separation", 12)
	who.add_child(wh)
	wh.add_child(Icon.make("play", 44, UI.GREEN))
	_who = UI.label("", 30, UI.TEXT, HORIZONTAL_ALIGNMENT_LEFT)
	_who.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	wh.add_child(_who)
	var sw := UI.button("Switch", UI.BLUE, Vector2(150, 72), 26)
	sw.name = "Switch"
	sw.pressed.connect(open_players)
	wh.add_child(sw)
	v.add_child(who)

	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 12)
	_week_btn = UI.button("This Week", UI.GREEN, Vector2(0, 76), 28)
	_week_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_week_btn.pressed.connect(func() -> void: show_mode("week"))
	tabs.add_child(_week_btn)
	_level_btn = UI.button("By Level", UI.GREY, Vector2(0, 76), 28)
	_level_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_level_btn.pressed.connect(func() -> void: show_mode("level"))
	tabs.add_child(_level_btn)
	_friends_btn = UI.button("Friends", UI.GREY, Vector2(0, 76), 28)
	_friends_btn.name = "FriendsTab"
	_friends_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_friends_btn.pressed.connect(func() -> void: show_mode("friends"))
	tabs.add_child(_friends_btn)
	v.add_child(tabs)

	_nav = HBoxContainer.new()
	_nav.alignment = BoxContainer.ALIGNMENT_CENTER
	_nav.add_theme_constant_override("separation", 16)
	var prev := UI.icon_button("back", UI.CARD_LIGHT, 72.0)
	prev.pressed.connect(func() -> void: step_level(-1))
	_nav.add_child(prev)
	_title = UI.label("", 30, UI.GOLD)
	_title.custom_minimum_size.x = 300
	_nav.add_child(_title)
	var nxt := UI.icon_button("next", UI.CARD_LIGHT, 72.0)
	nxt.pressed.connect(func() -> void: step_level(1))
	_nav.add_child(nxt)
	v.add_child(_nav)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)
	_table = VBoxContainer.new()
	_table.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_table.add_theme_constant_override("separation", 8)
	scroll.add_child(_table)
	v.add_child(UI.label("Saved on this phone only  ·  pass it round the family", 22, UI.MUTED))
	show_mode("week")


func show_mode(m: String) -> void:
	mode = m
	UI._style_button(_week_btn, UI.GREEN if mode == "week" else UI.GREY, 30)
	UI._style_button(_level_btn, UI.GREEN if mode == "level" else UI.GREY, 30)
	UI._style_button(_friends_btn, UI.GREEN if mode == "friends" else UI.GREY, 30)
	_refresh()


func step_level(d: int) -> void:
	level = clampi(level + d, 1, GameData.unlocked())
	_refresh()


## The rows currently shown, as [rank, name, value] (used by the test too).
func rows() -> Array:
	var out: Array = []
	if mode == "week":
		var t := GameData.lb_week_table()
		for i in t.size():
			out.append([i + 1, t[i]["name"], "%d pts  ·  %d lv" % [t[i]["points"], t[i]["levels"]]])
	elif mode == "friends":
		var t := GameData.lb_wins_table()
		for i in t.size():
			var w := int(t[i]["wins"])
			out.append([i + 1, t[i]["name"], "%d win%s  ·  %d played" % [w, "" if w == 1 else "s", t[i]["played"]]])
	else:
		var t := GameData.lb_level_table(level)
		for i in t.size():
			out.append([i + 1, t[i]["name"], "%d" % t[i]["score"]])
	return out


func _refresh() -> void:
	_who.text = "Playing: %s" % GameData.lb_current()
	_nav.visible = mode == "level"
	_title.text = "Level %d" % level
	for ch in _table.get_children():
		ch.queue_free()
	var r := rows()
	if r.is_empty():
		var empty := {"level": "No scores yet. Win a level to get on the board!",
				"week": "No wins this week yet. Every level won this week adds its best score.",
				"friends": "No friends matches yet. Tap Play with Friends on the menu: 2 to 4 players, one phone."}
		_table.add_child(UI.wrap_label(str(empty[mode]), 26, UI.MUTED, 560.0))
		return
	for row in r:
		var me := str(row[1]) == GameData.lb_current()
		var card := UI.card(Color(0.16, 0.30, 0.55, 0.95) if me else UI.CARD, 18, 12)
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 12)
		card.add_child(h)
		var medal := [UI.GOLD, Color(0.8, 0.84, 0.92), Color(0.86, 0.55, 0.3)]
		h.add_child(UI.label("#%d" % int(row[0]), 30, medal[int(row[0]) - 1] if int(row[0]) <= 3 else UI.MUTED))
		var n := UI.label(str(row[1]), 28, UI.TEXT, HORIZONTAL_ALIGNMENT_LEFT)
		n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(n)
		h.add_child(UI.label(str(row[2]), 26, UI.GOLD))
		_table.add_child(card)


## Who's playing: tap a name to switch, add a new player, or remove one.
func open_players() -> Modal:
	var m := Modal.open(self, "Who's playing?")
	for p in GameData.lb_players():
		var row := m.add_row()
		var pick := UI.button(str(p), UI.GREEN if str(p) == GameData.lb_current() else UI.BLUE, Vector2(0, 80), 28)
		pick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pick.pressed.connect(func() -> void:
			GameData.lb_set_current(str(p))
			m.close()
			_refresh())
		row.add_child(pick)
		if GameData.lb_players().size() > 1:
			var del := UI.icon_button("close", UI.RED, 80.0)
			del.pressed.connect(func() -> void:
				_confirm_remove(str(p), m))
			row.add_child(del)
	if GameData.lb_players().size() < GameData.MAX_PLAYERS:
		var edit := LineEdit.new()
		edit.name = "NameEdit"
		edit.placeholder_text = "New player's name"
		edit.max_length = GameData.MAX_NAME
		edit.custom_minimum_size = Vector2(0, 80)
		edit.add_theme_font_override("font", UI.font())
		edit.add_theme_font_size_override("font_size", 30)
		m.box.add_child(edit)
		var add := m.add_button("Add Player", UI.AMBER, func() -> void: pass, "plus")
		add.name = "AddPlayer"
		add.pressed.connect(func() -> void:
			var err := GameData.lb_add_player(edit.text)
			if err != "":
				Router.toast(err)
				return
			m.close()
			_refresh())
	return m


func _confirm_remove(p: String, parent: Modal) -> void:
	var c := Modal.open(self, "Remove %s?" % p)
	c.add_text("Their scores on this phone are deleted too.", 26, UI.MUTED)
	var row := c.add_row()
	c.add_row_button(row, "Keep", UI.GREEN, c.close)
	c.add_row_button(row, "Remove", UI.RED, func() -> void:
		GameData.lb_remove_player(p)
		c.close()
		parent.close()
		_refresh())


func _back() -> void:
	Router.back_from_secondary()


func on_back() -> void:
	_back()
