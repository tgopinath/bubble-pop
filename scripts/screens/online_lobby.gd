extends Control
## Room lobby: the 6-letter code and share link, who's in (2-4 seats), invite
## friends you've played with, and Start for the host. Moves on to the game
## by itself when the host starts.

var _code_lbl: Label
var _info: Label
var _seats: VBoxContainer
var _start: AnimButton
var _wait: Label
var _invite_box: VBoxContainer
var _invited := {}
var _left := false


func _ready() -> void:
	var v := UI.screen(self)
	v.add_child(UI.top_bar("Room", leave))
	var cc := UI.card(Color(0.16, 0.30, 0.55, 0.95), 26, 18)
	var cv := VBoxContainer.new()
	cv.add_theme_constant_override("separation", 6)
	cc.add_child(cv)
	cv.add_child(UI.label("ROOM CODE", 22, UI.MUTED))
	_code_lbl = UI.label(" ".join(PackedStringArray(Online.room.code.split(""))), 64, UI.GOLD, HORIZONTAL_ALIGNMENT_CENTER, 10)
	_code_lbl.name = "Code"
	cv.add_child(_code_lbl)
	var sh := HBoxContainer.new()
	sh.add_theme_constant_override("separation", 12)
	var copy := UI.button("Copy link", UI.BLUE, Vector2(0, 76), 26, "link")
	copy.name = "CopyLink"
	copy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	copy.pressed.connect(share)
	sh.add_child(copy)
	cv.add_child(sh)
	cv.add_child(UI.wrap_label("Friends type the code in Play Online, or open the link.", 22, UI.MUTED, 520.0))
	v.add_child(cc)
	_info = UI.label("", 24, UI.MUTED)
	v.add_child(_info)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)
	var body := VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 12)
	scroll.add_child(body)
	_seats = VBoxContainer.new()
	_seats.add_theme_constant_override("separation", 10)
	body.add_child(_seats)
	_invite_box = VBoxContainer.new()
	_invite_box.add_theme_constant_override("separation", 10)
	body.add_child(_invite_box)

	_wait = UI.label("", 24, UI.MUTED)
	v.add_child(_wait)
	_start = UI.button("START", UI.GREEN, Vector2(440, 104), 44, "play")
	_start.name = "Start"
	_start.pulse = true
	_start.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_start.pressed.connect(start)
	v.add_child(_start)
	Online.room.updated.connect(_on_room)
	_build_invites()
	_on_room(Online.room.room)


func _on_room(room: Variant) -> void:
	if not is_inside_tree() or _left:
		return
	if room == null:
		_info.text = "Connecting…"
		_start.visible = false
		return
	if RoomLogic.phase(room) == "play":
		Router.go("online_game")
		return
	var me := Online.room.me()
	var m := RoomLogic.meta(room)
	_info.text = "%s  ·  %d shots each  ·  up to %d players" % ["Turn battle" if RoomLogic.mode(room) == "turn" else "Race", int(m.get("shots", 10)), RoomLogic.max_players(room)]
	for ch in _seats.get_children():
		ch.queue_free()
	var ps := RoomLogic.players(room)
	var by_slot := {}
	for p in ps:
		by_slot[int(p["slot"])] = p
	for i in RoomLogic.max_players(room):
		var card := UI.card(UI.CARD, 18, 12)
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 12)
		card.add_child(h)
		if by_slot.has(i):
			var p: Dictionary = by_slot[i]
			var dot := Panel.new()
			dot.custom_minimum_size = Vector2(40, 40)
			dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			dot.add_theme_stylebox_override("panel", UI.panel_style(Party.COLORS[int(p["col"])], 20, 0))
			h.add_child(dot)
			var tag := ""
			if p["uid"] == RoomLogic.host(room):
				tag = "  · host"
			if p["uid"] == me:
				tag += "  · you"
			if bool(p["left"]):
				tag = "  · left"
			var n := UI.label(str(p["nick"]) + tag, 28, UI.MUTED if bool(p["left"]) else UI.TEXT, HORIZONTAL_ALIGNMENT_LEFT)
			n.name = "Seat%d" % i
			n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			h.add_child(n)
		else:
			h.add_child(Icon.make("plus", 40, UI.MUTED))
			var n := UI.label("Waiting for a friend…", 26, UI.MUTED, HORIZONTAL_ALIGNMENT_LEFT)
			n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			h.add_child(n)
		_seats.add_child(card)
	var host := RoomLogic.host(room) == me
	var can := RoomLogic.can_start(room, me)
	_start.visible = host
	_start.disabled = not can
	_wait.text = ("Waiting for at least one friend" if not can else "Everyone in? Start!") if host else "Waiting for the host to start…"


## Friends from earlier games: invite them into this lobby (they see it in Play Online).
func _build_invites() -> void:
	var fr := Online.friends()
	if fr.is_empty():
		return
	_invite_box.add_child(UI.label("Invite a friend", 28, UI.TEXT, HORIZONTAL_ALIGNMENT_LEFT))
	for f in fr.slice(0, 6):
		var card := UI.card(UI.CARD, 18, 10)
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 12)
		card.add_child(h)
		var n := UI.label(str(f["nick"]), 26, UI.TEXT, HORIZONTAL_ALIGNMENT_LEFT)
		n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(n)
		var b := UI.button("Invite", UI.BLUE, Vector2(140, 64), 24)
		b.pressed.connect(func() -> void:
			if _invited.has(f["uid"]):
				return
			_invited[f["uid"]] = true
			b.text = "Sent"
			b.disabled = true
			var ok: bool = await Online.invite(str(f["uid"]))
			if not ok and is_inside_tree():
				b.text = "Invite"
				b.disabled = false
				_invited.erase(f["uid"])
				Router.toast("Couldn't send the invite"))
		h.add_child(b)
		_invite_box.add_child(card)


## Copies the share link (and opens the system share sheet in the web version).
func share() -> void:
	var link := RoomLogic.share_link(Online.room.code)
	DisplayServer.clipboard_set(link)
	if OS.has_feature("web"):
		JavaScriptBridge.eval("if (navigator.share) { navigator.share({title: 'Bubble Pop', text: 'Play Bubble Pop with me! Room %s', url: '%s'}).catch(function(){}); }" % [Online.room.code, link], true)
	Router.toast("Link copied")


func start() -> void:
	_start.disabled = true
	var ok: bool = await Online.room.start()
	if not ok and is_inside_tree():
		_start.disabled = false
		Router.toast("Couldn't start, try again")


func leave() -> void:
	_left = true
	Online.room.leave()
	Router.go("online")


func on_back() -> void:
	leave()
