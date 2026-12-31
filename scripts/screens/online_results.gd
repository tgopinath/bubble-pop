extends Control
## End of an online match: standings, the winner, the win added to Scores ·
## Friends (online games count there too), everyone added to your friends,
## and Rematch: the first player to tap it makes a new room and the others
## see "Join the rematch".

var res: Dictionary
var _again: AnimButton
var _note: Label
var _busy := false


func _ready() -> void:
	res = Online.last_result
	var v := UI.screen(self)
	v.add_child(UI.top_bar("Results", _back))
	if res.is_empty():
		v.add_child(UI.wrap_label("No match to show.", 30, UI.MUTED, 560.0))
		return
	if not bool(res.get("recorded", false)):
		res["recorded"] = true
		Online.record_match(res["ranking"], res["players"], str(res["me"]))
	var r: Array = res["ranking"]
	var win := RoomLogic.winners(r)
	var me := str(res["me"])

	var top := UI.card(UI.CARD, 28, 22)
	var tv := VBoxContainer.new()
	tv.add_theme_constant_override("separation", 8)
	top.add_child(tv)
	var ic := Icon.make("trophy", 104, UI.GOLD)
	ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	tv.add_child(ic)
	var head := UI.label("", 48, UI.GOLD, HORIZONTAL_ALIGNMENT_CENTER, 10)
	head.name = "Winner"
	head.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	head.custom_minimum_size.x = 520
	if win.size() == 1:
		head.text = "You win!" if win[0] == me else "%s wins!" % _nick(r, win[0])
		head.add_theme_color_override("font_color", Party.COLORS[int(r[0]["col"])].lightened(0.2))
	else:
		head.text = "It's a tie!"
	tv.add_child(head)
	var why := {"cleared": "The board was cleared", "overflow": "The bubbles reached the line", "shots": "All shots used"}
	if str(res.get("mode", "")) == "race":
		tv.add_child(UI.label("Race", 24, UI.MUTED))
	elif why.has(str(res.get("reason", ""))):
		tv.add_child(UI.label(str(why[str(res["reason"])]), 24, UI.MUTED))
	v.add_child(top)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)
	var list := VBoxContainer.new()
	list.name = "Standings"
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 10)
	scroll.add_child(list)
	var medal := [UI.GOLD, Color(0.8, 0.84, 0.92), Color(0.86, 0.55, 0.3)]
	for row in r:
		var rank := int(row["rank"])
		var card := UI.card(Color(0.16, 0.30, 0.55, 0.95) if row["uid"] == me else UI.CARD, 20, 14)
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 14)
		card.add_child(h)
		h.add_child(UI.label("#%d" % rank, 34, medal[rank - 1] if rank <= 3 else UI.MUTED))
		var dot := Panel.new()
		dot.custom_minimum_size = Vector2(34, 34)
		dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		dot.add_theme_stylebox_override("panel", UI.panel_style(Party.COLORS[int(row["col"])], 17, 0))
		h.add_child(dot)
		var nm := UI.label(str(row["nick"]) + ("  (you)" if row["uid"] == me else ""), 30, UI.TEXT, HORIZONTAL_ALIGNMENT_LEFT)
		nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		nm.clip_text = true
		h.add_child(nm)
		var sc := "%d" % int(row["score"])
		if bool(row.get("clear", false)):
			sc = "cleared · " + sc
		h.add_child(UI.label(sc, 32, UI.GOLD))
		list.add_child(card)
	v.add_child(UI.label("Added to Scores  ·  Friends", 22, UI.MUTED))
	_note = UI.label("", 24, UI.AMBER)
	_note.name = "Note"
	v.add_child(_note)
	_again = UI.button("Rematch", UI.GREEN, Vector2(0, 100), 36, "retry")
	_again.name = "Rematch"
	_again.pressed.connect(rematch)
	v.add_child(_again)
	var row2 := HBoxContainer.new()
	row2.add_theme_constant_override("separation", 14)
	var np := UI.button("Online", UI.BLUE, Vector2(0, 88), 28, "globe")
	np.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	np.pressed.connect(func() -> void:
		Online.room.leave()
		Router.go("online"))
	row2.add_child(np)
	var menu := UI.button("Menu", UI.GREY, Vector2(0, 88), 28, "home")
	menu.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	menu.pressed.connect(_back)
	row2.add_child(menu)
	v.add_child(row2)
	Online.room.updated.connect(_on_room)
	_on_room(Online.room.room)
	if win.has(me):
		Audio.play("win")


static func _nick(r: Array, uid: String) -> String:
	for row in r:
		if row["uid"] == uid:
			return str(row["nick"])
	return "Friend"


func _on_room(room: Variant) -> void:
	if not is_inside_tree() or room == null or _busy:
		return
	var nxt := str(room.get("next", "")) if room is Dictionary else ""
	if nxt != "":
		_note.text = "Rematch room %s is ready" % nxt
		_again.text = "Join the rematch"


## Joins the rematch room if there is one, else makes it (same mode, shots, size).
func rematch() -> void:
	if _busy:
		return
	_busy = true
	_again.disabled = true
	var room: Variant = Online.room.room
	var old := Online.room.code
	var nxt := str(room.get("next", "")) if room is Dictionary else ""
	if nxt == "" and room is Dictionary:
		var m := RoomLogic.meta(room)
		var made: Dictionary = await Online.room.create(str(m.get("mode", "turn")), int(m.get("shots", 10)), int(m.get("max", 2)), Online.nick(), Online.color())
		if made.has("code"):
			# point the old room at it; if someone beat us to it, go to theirs instead
			var mine := str(made["code"])
			var r := await Online.room.db.request("PUT", "bp_rooms/%s/next" % old, mine)
			if r["code"] == 200:
				_busy = false
				Router.go("online_lobby")
				return
			Online.room.leave()
			nxt = ""
			var o := await Online.room.db.request("GET", "bp_rooms/%s/next" % old)
			if o["body"] is String:
				nxt = str(o["body"])
	if nxt != "":
		var j: Dictionary = await Online.room.join(nxt, Online.nick(), Online.color())
		if j.has("code"):
			_busy = false
			Router.go("online_lobby")
			return
	_busy = false
	if is_inside_tree():
		_again.disabled = false
		_note.text = "Couldn't start a rematch, try again"


func _back() -> void:
	Online.room.leave()
	Router.go("menu")


func on_back() -> void:
	_back()
