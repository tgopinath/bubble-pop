extends Control
## End of a "Play with friends" match: the ranking, the winner, and the win
## added to the family's Friends leaderboard (on the Scores screen).

var party: Party
var _list: VBoxContainer


func _ready() -> void:
	party = Party.current
	var v := UI.screen(self)
	v.add_child(UI.top_bar("Results", _back))
	if party == null or not party.is_over():
		v.add_child(UI.wrap_label("No match to show.", 30, UI.MUTED, 560.0))
		return
	if not party.recorded:
		party.recorded = true
		var all: Array = []
		for p in party.players:
			all.append(p["name"])
		GameData.lb_record_match(all, party.winners())

	var r := party.ranking()
	var win := party.winners()
	var top := UI.card(UI.CARD, 28, 22)
	var tv := VBoxContainer.new()
	tv.add_theme_constant_override("separation", 8)
	top.add_child(tv)
	var ic := Icon.make("trophy", 110, UI.GOLD)
	ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	tv.add_child(ic)
	var head := UI.label("", 50, Party.COLORS[int(r[0]["color"])], HORIZONTAL_ALIGNMENT_CENTER, 10)
	head.name = "Winner"
	head.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	head.custom_minimum_size.x = 560
	if win.size() == 1:
		head.text = "%s wins!" % win[0]
	else:
		head.text = "It's a tie!"
		head.add_theme_color_override("font_color", UI.GOLD)
		tv.add_child(head)
		tv.add_child(UI.wrap_label(" & ".join(PackedStringArray(win)), 32, UI.TEXT, 560.0))
	if win.size() == 1:
		tv.add_child(head)
	v.add_child(top)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 10)
	scroll.add_child(_list)
	var medal := [UI.GOLD, Color(0.8, 0.84, 0.92), Color(0.86, 0.55, 0.3)]
	for row in r:
		var rank := int(row["rank"])
		var col: Color = Party.COLORS[int(row["color"])]
		var card := UI.card(Color(0.16, 0.30, 0.55, 0.95) if rank == 1 else UI.CARD, 20, 14)
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 14)
		card.add_child(h)
		h.add_child(UI.label("#%d" % rank, 34, medal[rank - 1] if rank <= 3 else UI.MUTED))
		var dot := Panel.new()
		dot.custom_minimum_size = Vector2(34, 34)
		dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		dot.add_theme_stylebox_override("panel", UI.panel_style(col, 17, 0))
		h.add_child(dot)
		var nv := VBoxContainer.new()
		nv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		nv.add_theme_constant_override("separation", 0)
		nv.add_child(UI.label(str(row["name"]), 32, UI.TEXT, HORIZONTAL_ALIGNMENT_LEFT))
		var detail := "cleared in %d shots" % int(row["shots_used"]) if bool(row["cleared"]) else "%d shots" % int(row["shots_used"])
		nv.add_child(UI.label(detail, 22, UI.MUTED, HORIZONTAL_ALIGNMENT_LEFT))
		h.add_child(nv)
		h.add_child(UI.label("%d" % int(row["score"]), 34, UI.GOLD))
		_list.add_child(card)
	v.add_child(UI.label("Win added to Scores  ·  Friends", 22, UI.MUTED))

	var again := UI.button("Rematch", UI.GREEN, Vector2(0, 100), 36, "retry")
	again.name = "Rematch"
	again.pressed.connect(rematch)
	v.add_child(again)
	var row2 := HBoxContainer.new()
	row2.add_theme_constant_override("separation", 14)
	var np := UI.button("New Players", UI.BLUE, Vector2(0, 88), 28)
	np.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	np.pressed.connect(func() -> void:
		Party.current = null
		Router.go("party"))
	row2.add_child(np)
	var menu := UI.button("Menu", UI.GREY, Vector2(0, 88), 28, "home")
	menu.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	menu.pressed.connect(_back)
	row2.add_child(menu)
	v.add_child(row2)
	if win.size() >= 1:
		Audio.play("win")


## Rows as shown, [rank, name, score] (used by the tests).
func rows() -> Array:
	var out: Array = []
	if party == null or not party.is_over():
		return out
	for r in party.ranking():
		out.append([int(r["rank"]), str(r["name"]), int(r["score"])])
	return out


## Same players on a new board; the next player in line goes first.
func rematch() -> void:
	Party.current = party.rematch()
	Router.go("game")


func _back() -> void:
	Party.current = null
	Router.go("menu")


func on_back() -> void:
	_back()
