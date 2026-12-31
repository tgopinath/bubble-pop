extends Control
## On-device leaderboards for pass-the-phone families: pick who's playing,
## then compare this week's points or the best scores on any level. Those are
## stored in the local save only. The World tab shows the global boards
## (autoload/global_boards.gd): this week's points, stars and levels won by
## everyone, with this phone shown as a guest ("Player" + four letters).

var mode := "week" # or "level", "friends" (Play with Friends match wins), "world" (global boards)
var world_board := "bubble-weekly"
var world_state := "idle" # loading | ready | offline
var world_res := {}
var _world_seq := 0
var _world_btn: AnimButton
var _boards_row: HBoxContainer
var _board_btns := {}
var _who_card: Control
var _footer: Label
var _board_sub: Label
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
	_who_card = who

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
	_world_btn = UI.button("World", UI.GREY, Vector2(0, 76), 28)
	_world_btn.name = "WorldTab"
	_world_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_world_btn.pressed.connect(func() -> void: show_mode("world"))
	tabs.add_child(_world_btn)
	v.add_child(tabs)

	_boards_row = HBoxContainer.new()
	_boards_row.add_theme_constant_override("separation", 10)
	for id in GlobalBoards.ORDER:
		var bb := UI.button(str(GlobalBoards.BOARDS[id]["title"]), UI.CARD_LIGHT, Vector2(0, 64), 24)
		bb.name = "Board_" + str(id)
		bb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bb.pressed.connect(func() -> void: show_board(str(id)))
		_boards_row.add_child(bb)
		_board_btns[id] = bb
	v.add_child(_boards_row)
	_board_sub = UI.label("", 22, UI.MUTED)
	v.add_child(_board_sub)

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
	_footer = UI.label("Saved on this phone only  ·  pass it round the family", 22, UI.MUTED)
	v.add_child(_footer)
	show_mode("week")


func show_mode(m: String) -> void:
	mode = m
	UI._style_button(_week_btn, UI.GREEN if mode == "week" else UI.GREY, 30)
	UI._style_button(_level_btn, UI.GREEN if mode == "level" else UI.GREY, 30)
	UI._style_button(_friends_btn, UI.GREEN if mode == "friends" else UI.GREY, 30)
	UI._style_button(_world_btn, UI.GREEN if mode == "world" else UI.GREY, 30)
	if mode == "world":
		load_world()
	else:
		_refresh()


func show_board(id: String) -> void:
	world_board = id
	load_world()


## Loads the selected global board (posting this phone's latest numbers first).
func load_world() -> void:
	_world_seq += 1
	var my := _world_seq
	world_state = "loading"
	_refresh()
	await GlobalBoards.post_progress()
	var r: Dictionary = await GlobalBoards.top(world_board, 25)
	if my != _world_seq or not is_inside_tree():
		return
	world_res = r
	world_state = "ready" if r.get("online", false) else "offline"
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
	elif mode == "world":
		if world_state != "ready":
			return out
		var mine := false
		for e in world_res.get("entries", []):
			out.append([int(e["rank"]), str(e["name"]) + (" (you)" if e["mine"] else ""), GlobalBoards.format_value(world_board, int(e["value"])), bool(e["mine"])])
			mine = mine or bool(e["mine"])
		var me: Dictionary = world_res.get("me", {})
		if not mine and not me.is_empty():
			out.append([int(me["rank"]), "This phone (you)", GlobalBoards.format_value(world_board, int(me["value"])), true])
	elif mode == "friends":
		var t := GameData.lb_wins_table()
		for i in t.size():
			var w := int(t[i]["wins"])
			var line := "%d win%s  ·  %d played" % [w, "" if w == 1 else "s", t[i]["played"]]
			var on: Array = Online.online_wins(str(t[i]["name"]))
			if int(on[1]) > 0:
				line += "  ·  %d online" % int(on[1])
			out.append([i + 1, t[i]["name"], line])
	else:
		var t := GameData.lb_level_table(level)
		for i in t.size():
			out.append([i + 1, t[i]["name"], "%d" % t[i]["score"]])
	return out


func _refresh() -> void:
	_who.text = "Playing: %s" % GameData.lb_current()
	_nav.visible = mode == "level"
	_title.text = "Level %d" % level
	_who_card.visible = mode != "world"
	_boards_row.visible = mode == "world"
	_board_sub.visible = mode == "world"
	_board_sub.text = str(GlobalBoards.BOARDS[world_board]["sub"])
	for id in _board_btns:
		UI._style_button(_board_btns[id], UI.BLUE if id == world_board else UI.CARD_LIGHT, 24)
	_footer.text = "Everyone's scores  ·  this phone plays as a guest" if mode == "world" else "Saved on this phone only  ·  pass it round the family"
	for ch in _table.get_children():
		ch.queue_free()
	var r := rows()
	if mode == "world" and world_state == "loading":
		_table.add_child(UI.wrap_label("Loading…", 26, UI.MUTED, 560.0))
		return
	if mode == "world" and world_state == "offline":
		_world_offline()
		return
	if r.is_empty() and mode == "world":
		_table.add_child(UI.wrap_label("No scores yet. Win a level to be the first!", 26, UI.MUTED, 560.0))
		return
	if r.is_empty():
		var empty := {"level": "No scores yet. Win a level to get on the board!",
				"week": "No wins this week yet. Every level won this week adds its best score.",
				"friends": "No friends matches yet. Tap Play with Friends (one phone) or Play Online (different phones) on the menu."}
		_table.add_child(UI.wrap_label(str(empty[mode]), 26, UI.MUTED, 560.0))
		return
	for row in r:
		var me: bool = bool(row[3]) if row.size() > 3 else str(row[1]) == GameData.lb_current()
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


## Offline (or the server can't be reached): this phone's number and a retry.
func _world_offline() -> void:
	var local := 0
	for p in GlobalBoards.progress_posts():
		if p["board"] == world_board:
			local = int(p["value"])
	var c := UI.card(UI.CARD, 22, 18)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	c.add_child(box)
	box.add_child(UI.label("You're offline", 30, UI.TEXT))
	var line := "This phone: %s. " % GlobalBoards.format_value(world_board, local) if local > 0 else ""
	box.add_child(UI.wrap_label(line + "Your wins are kept here and post to the world board when you're back online.", 24, UI.MUTED, 520.0))
	var retry := UI.button("Try Again", UI.BLUE, Vector2(0, 72), 26)
	retry.name = "Retry"
	retry.pressed.connect(load_world)
	box.add_child(retry)
	_table.add_child(c)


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
