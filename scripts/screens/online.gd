extends Control
## Play Online: your generated nickname and colour, make a room (Turn battle
## or Race, 2-4 players, 10/15/20 shots) or join one with a 6-letter code or
## a share link, invites from friends, and the friends you've played with.

static var last_mode := "turn"
static var last_shots := 10
static var last_max := 2

var mode := "turn"
var shots := 10
var max_players := 2
var busy := false
var _nick_lbl: Label
var _swatch: AnimButton
var _mode_btns := {}
var _mode_lbl: Label
var _max_btns := {}
var _shot_btns := {}
var _code: LineEdit
var _status: Label
var _invites: VBoxContainer
var _friends: VBoxContainer


func _ready() -> void:
	mode = last_mode
	shots = last_shots
	max_players = last_max
	var v := UI.screen(self)
	v.add_child(UI.top_bar("Play Online", _back))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)
	var body := VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 16)
	scroll.add_child(body)

	# who you are online: a generated name (no typing) and a colour
	var me := UI.card(UI.CARD, 22, 16)
	var mh := HBoxContainer.new()
	mh.add_theme_constant_override("separation", 14)
	me.add_child(mh)
	_swatch = UI.button("", Party.COLORS[Online.color()], Vector2(80, 80), 24)
	_swatch.name = "Colour"
	_swatch.pressed.connect(func() -> void:
		Online.cycle_color()
		_refresh_me())
	mh.add_child(_swatch)
	var nv := VBoxContainer.new()
	nv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nv.add_theme_constant_override("separation", 0)
	nv.add_child(UI.label("You play as", 22, UI.MUTED, HORIZONTAL_ALIGNMENT_LEFT))
	_nick_lbl = UI.label("", 34, UI.TEXT, HORIZONTAL_ALIGNMENT_LEFT)
	_nick_lbl.name = "Nick"
	nv.add_child(_nick_lbl)
	mh.add_child(nv)
	var rr := UI.button("New name", UI.CARD_LIGHT, Vector2(170, 72), 24)
	rr.name = "NewName"
	rr.pressed.connect(func() -> void:
		Online.reroll_nick()
		_refresh_me())
	mh.add_child(rr)
	body.add_child(me)

	_invites = VBoxContainer.new()
	_invites.add_theme_constant_override("separation", 10)
	body.add_child(_invites)

	var rj := Online.rejoin_code()
	if rj != "":
		var b := UI.button("Back to game %s" % rj, UI.AMBER, Vector2(0, 84), 28, "retry")
		b.name = "Rejoin"
		b.pressed.connect(func() -> void: join(rj))
		body.add_child(b)

	# make a room
	var mk := UI.card(UI.CARD, 22, 18)
	var mv := VBoxContainer.new()
	mv.add_theme_constant_override("separation", 12)
	mk.add_child(mv)
	mv.add_child(UI.label("Make a room", 32, UI.GOLD, HORIZONTAL_ALIGNMENT_LEFT))
	var modes := HBoxContainer.new()
	modes.add_theme_constant_override("separation", 12)
	for m in [["turn", "Turn battle"], ["race", "Race"]]:
		var b := UI.button(m[1], UI.GREY, Vector2(0, 76), 28)
		b.name = "Mode_" + m[0]
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(func() -> void: set_mode(m[0]))
		modes.add_child(b)
		_mode_btns[m[0]] = b
	mv.add_child(modes)
	_mode_lbl = UI.wrap_label("", 22, UI.MUTED, 520.0)
	mv.add_child(_mode_lbl)
	mv.add_child(_choice_row("Players", [2, 3, 4], _max_btns, func(n: int) -> void: set_max(n)))
	mv.add_child(_choice_row("Shots each", RoomLogic.SHOT_OPTIONS, _shot_btns, func(n: int) -> void: set_shots(n)))
	var create := UI.button("CREATE ROOM", UI.GREEN, Vector2(0, 96), 36, "plus")
	create.name = "Create"
	create.pulse = true
	create.pressed.connect(create_room)
	mv.add_child(create)
	body.add_child(mk)

	# join a room
	var jc := UI.card(UI.CARD, 22, 18)
	var jv := VBoxContainer.new()
	jv.add_theme_constant_override("separation", 12)
	jc.add_child(jv)
	jv.add_child(UI.label("Join a room", 32, UI.GOLD, HORIZONTAL_ALIGNMENT_LEFT))
	var jh := HBoxContainer.new()
	jh.add_theme_constant_override("separation", 12)
	_code = LineEdit.new()
	_code.name = "Code"
	_code.placeholder_text = "6-letter code"
	_code.max_length = 80 # a pasted link is cut down to its code
	_code.custom_minimum_size = Vector2(0, 84)
	_code.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_code.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_code.add_theme_font_override("font", UI.font())
	_code.add_theme_font_size_override("font_size", 38)
	_code.text_changed.connect(func(t: String) -> void:
		var c := RoomLogic.code_from_link(t)
		if c != "" and c != t:
			_code.text = c
			_code.caret_column = c.length())
	_code.text_submitted.connect(func(_t: String) -> void: join(_code.text))
	jh.add_child(_code)
	var jb := UI.button("JOIN", UI.BLUE, Vector2(170, 84), 32)
	jb.name = "Join"
	jb.pressed.connect(func() -> void: join(_code.text))
	jh.add_child(jb)
	jv.add_child(jh)
	jv.add_child(UI.wrap_label("Or open the link a friend shared.", 22, UI.MUTED, 520.0))
	body.add_child(jc)

	_status = UI.wrap_label("", 24, UI.AMBER, 520.0)
	_status.name = "Status"
	body.add_child(_status)

	body.add_child(UI.label("Friends you played with", 30, UI.TEXT, HORIZONTAL_ALIGNMENT_LEFT))
	_friends = VBoxContainer.new()
	_friends.add_theme_constant_override("separation", 10)
	body.add_child(_friends)
	body.add_child(UI.wrap_label("No chat, no typing: names are made up for you and reactions are fixed faces.", 20, UI.MUTED, 520.0))

	_refresh_me()
	set_mode(mode)
	set_max(max_players)
	set_shots(shots)
	_refresh_friends()
	if Online.pending_code != "":
		var c := Online.pending_code
		Online.pending_code = ""
		_code.text = c
		join(c)
	elif not Engine.is_editor_hint() and DisplayServer.get_name() != "headless":
		load_invites()


func _choice_row(title: String, opts: Array, store: Dictionary, cb: Callable) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	var l := UI.label(title, 26, UI.TEXT, HORIZONTAL_ALIGNMENT_LEFT)
	l.custom_minimum_size.x = 190
	h.add_child(l)
	for n in opts:
		var b := UI.button(str(n), UI.GREY, Vector2(0, 72), 28)
		b.name = "%s%d" % [title.replace(" ", ""), n]
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(func() -> void: cb.call(n))
		h.add_child(b)
		store[n] = b
	return h


func _refresh_me() -> void:
	_nick_lbl.text = Online.nick_text()
	UI._style_button(_swatch, Party.COLORS[Online.color()], 40)


func set_mode(m: String) -> void:
	mode = m if RoomLogic.MODES.has(m) else "turn"
	for k in _mode_btns:
		UI._style_button(_mode_btns[k], UI.GREEN if k == mode else UI.GREY, 30)
	_mode_lbl.text = "Take turns on one shared board. 20 seconds a turn, best score wins." if mode == "turn" \
			else "Everyone plays the same board at once. First to clear it wins, or the best score when time runs out."


func set_max(n: int) -> void:
	max_players = clampi(n, RoomLogic.MIN_PLAYERS, RoomLogic.MAX_PLAYERS)
	for k in _max_btns:
		UI._style_button(_max_btns[k], UI.GREEN if k == max_players else UI.GREY, 30)


func set_shots(n: int) -> void:
	shots = n if RoomLogic.SHOT_OPTIONS.has(n) else 10
	for k in _shot_btns:
		UI._style_button(_shot_btns[k], UI.GREEN if k == shots else UI.GREY, 30)


func _say(t: String) -> void:
	_status.text = t


func create_room() -> void:
	if busy:
		return
	busy = true
	last_mode = mode
	last_shots = shots
	last_max = max_players
	_say("Making a room…")
	var r: Dictionary = await Online.room.create(mode, shots, max_players, Online.nick(), Online.color())
	busy = false
	if not is_inside_tree():
		return
	if r.has("error"):
		_say(str(r["error"]))
		return
	Router.go("online_lobby")


func join(raw: String) -> void:
	if busy:
		return
	var c := RoomLogic.code_from_link(raw)
	if c == "":
		_say("Room codes have 6 letters")
		return
	busy = true
	_say("Joining %s…" % c)
	var r: Dictionary = await Online.room.join(c, Online.nick(), Online.color())
	busy = false
	if not is_inside_tree():
		return
	if r.has("error"):
		_say(str(r["error"]))
		if c == Online.rejoin_code():
			Online.remember_room("")
		return
	var ph := RoomLogic.phase(Online.room.room) if Online.room.room != null else ""
	Router.go("online_game" if ph == "play" else "online_lobby")


func load_invites() -> void:
	var list: Array = await Online.invites()
	if not is_inside_tree():
		return
	show_invites(list)


func show_invites(list: Array) -> void:
	for ch in _invites.get_children():
		ch.queue_free()
	for inv in list:
		var card := UI.card(Color(0.16, 0.30, 0.55, 0.95), 20, 14)
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 10)
		card.add_child(h)
		var l := UI.wrap_label("%s invites you to play!" % inv["nick"], 26, UI.TEXT, 260.0)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		h.add_child(l)
		var yes := UI.button("Join", UI.GREEN, Vector2(120, 72), 26)
		yes.pressed.connect(func() -> void:
			Online.clear_invite(str(inv["from"]))
			join(str(inv["code"])))
		h.add_child(yes)
		var no := UI.button("No", UI.GREY, Vector2(96, 72), 26)
		no.pressed.connect(func() -> void:
			Online.clear_invite(str(inv["from"]))
			card.queue_free())
		h.add_child(no)
		_invites.add_child(card)


func _refresh_friends() -> void:
	for ch in _friends.get_children():
		ch.queue_free()
	var fr := Online.friends()
	if fr.is_empty():
		_friends.add_child(UI.wrap_label("Nobody yet. Everyone you play online shows up here, so you can invite them again.", 22, UI.MUTED, 520.0))
		return
	for f in fr:
		var card := UI.card(UI.CARD, 18, 12)
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 12)
		card.add_child(h)
		h.add_child(Icon.make("friends", 40, UI.BLUE))
		var n := UI.label(str(f["nick"]), 28, UI.TEXT, HORIZONTAL_ALIGNMENT_LEFT)
		n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(n)
		h.add_child(UI.label("%d-%d  ·  %d played" % [int(f["won"]), int(f["lost"]), int(f["played"])], 22, UI.MUTED))
		_friends.add_child(card)


func _back() -> void:
	Router.go("menu")


func on_back() -> void:
	_back()
