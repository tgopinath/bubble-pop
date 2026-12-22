extends Control
## "Play with friends" setup: 2-4 players, each with a name and a colour, and
## how many shots everyone gets. Then the phone is passed round, one turn each,
## all on the same board (see Party).

## Remembered for the next match this session, so nobody types names twice.
static var last_names: Array = []
static var last_colors: Array = []
static var last_shots := Party.DEFAULT_SHOTS

var count := 2
var shots := Party.DEFAULT_SHOTS
var names: Array = [] # one entry per possible player (MAX_PLAYERS), kept when the count changes
var colors: Array = []
var _rows: VBoxContainer
var _count_lbl: Label
var _shot_btns := {}
var _edits: Array = []


func _ready() -> void:
	_prefill()
	var v := UI.screen(self)
	v.add_child(UI.top_bar("Play with Friends", _back))
	var intro := UI.card(UI.CARD, 22, 18)
	intro.add_child(UI.wrap_label("Pass the phone! Everyone plays the same board with the same number of shots. Highest score wins.", 26, UI.MUTED, 560.0))
	v.add_child(intro)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)
	var body := VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 16)
	scroll.add_child(body)

	var cnt := HBoxContainer.new()
	cnt.add_theme_constant_override("separation", 16)
	var cl := UI.label("Players", 32, UI.TEXT, HORIZONTAL_ALIGNMENT_LEFT)
	cl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cnt.add_child(cl)
	var minus := UI.button("-", UI.CARD_LIGHT, Vector2(80, 80), 40)
	minus.name = "Fewer"
	minus.pressed.connect(func() -> void: set_count(count - 1))
	cnt.add_child(minus)
	_count_lbl = UI.label("", 40, UI.GOLD)
	_count_lbl.custom_minimum_size.x = 60
	cnt.add_child(_count_lbl)
	var plus := UI.button("+", UI.CARD_LIGHT, Vector2(80, 80), 40)
	plus.name = "More"
	plus.pressed.connect(func() -> void: set_count(count + 1))
	cnt.add_child(plus)
	body.add_child(cnt)

	_rows = VBoxContainer.new()
	_rows.add_theme_constant_override("separation", 12)
	body.add_child(_rows)

	body.add_child(UI.label("Shots each", 32, UI.TEXT, HORIZONTAL_ALIGNMENT_LEFT))
	var sh := HBoxContainer.new()
	sh.add_theme_constant_override("separation", 12)
	for n in Party.SHOT_OPTIONS:
		var b := UI.button("%d" % n, UI.GREY, Vector2(0, 80), 32)
		b.name = "Shots%d" % n
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(func() -> void: set_shots(n))
		sh.add_child(b)
		_shot_btns[n] = b
	body.add_child(sh)
	body.add_child(UI.label("About 1 minute per player at 15 shots", 22, UI.MUTED))

	var start := UI.button("START", UI.GREEN, Vector2(440, 112), 46, "play")
	start.name = "Start"
	start.pulse = true
	start.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	start.pressed.connect(start_match)
	v.add_child(start)
	set_shots(shots)
	set_count(count)


## Names from last time, else the family's leaderboard players, else "Player N".
func _prefill() -> void:
	var family := GameData.lb_players()
	for i in Party.MAX_PLAYERS:
		var n := ""
		if i < last_names.size():
			n = str(last_names[i])
		elif i < family.size():
			n = str(family[i])
		else:
			n = "Player %d" % (i + 1)
		names.append(n)
		colors.append(int(last_colors[i]) if i < last_colors.size() else i)
	count = clampi(last_names.size() if last_names.size() >= Party.MIN_PLAYERS else 2, Party.MIN_PLAYERS, Party.MAX_PLAYERS)
	shots = last_shots


func set_count(n: int) -> void:
	_read_edits()
	count = clampi(n, Party.MIN_PLAYERS, Party.MAX_PLAYERS)
	_count_lbl.text = str(count)
	# a player who joins can't share a colour with someone already in
	for i in count:
		for j in i:
			if int(colors[j]) == int(colors[i]):
				colors[i] = _free_color(i, int(colors[i]))
	_build_rows()


func set_shots(n: int) -> void:
	shots = n if Party.SHOT_OPTIONS.has(n) else Party.DEFAULT_SHOTS
	for k in _shot_btns.keys():
		UI._style_button(_shot_btns[k], UI.GREEN if k == shots else UI.GREY, 30)


func _build_rows() -> void:
	for ch in _rows.get_children():
		ch.queue_free()
	_edits.clear()
	for i in count:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		var sw := UI.button("", Party.COLORS[int(colors[i])], Vector2(84, 84), 24)
		sw.name = "Color%d" % i
		_style_swatch(sw, int(colors[i]))
		sw.pressed.connect(func() -> void: cycle_color(i))
		row.add_child(sw)
		var edit := LineEdit.new()
		edit.name = "Name%d" % i
		edit.text = str(names[i])
		edit.placeholder_text = "Player %d's name" % (i + 1)
		edit.max_length = GameData.MAX_NAME
		edit.select_all_on_focus = true
		edit.custom_minimum_size = Vector2(0, 84)
		edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		edit.add_theme_font_override("font", UI.font())
		edit.add_theme_font_size_override("font_size", 32)
		edit.add_theme_color_override("font_color", Party.COLORS[int(colors[i])].lightened(0.35))
		edit.text_changed.connect(func(t: String) -> void: names[i] = t)
		row.add_child(edit)
		_rows.add_child(row)
		_edits.append(edit)


func _style_swatch(b: AnimButton, c: int) -> void:
	UI._style_button(b, Party.COLORS[c], 42)
	b.tooltip_text = Party.COLOR_NAMES[c]


## Next colour nobody else in the lineup has.
func cycle_color(i: int) -> void:
	_read_edits()
	colors[i] = _free_color(i, int(colors[i]) + 1)
	_build_rows()


func _free_color(i: int, from: int) -> int:
	for k in Party.COLORS.size():
		var c := posmod(from + k, Party.COLORS.size())
		var taken := false
		for j in count:
			if j != i and int(colors[j]) == c:
				taken = true
		if not taken:
			return c
	return posmod(from, Party.COLORS.size())


func _read_edits() -> void:
	for i in _edits.size():
		if is_instance_valid(_edits[i]):
			names[i] = (_edits[i] as LineEdit).text


func lineup() -> Array:
	_read_edits()
	var n: Array = []
	for i in count:
		n.append(GameData.clean_name(str(names[i])))
	return n


func start_match() -> void:
	var n := lineup()
	var c := colors.slice(0, count)
	var err := Party.validate(n, c)
	if err != "":
		Router.toast(err)
		return
	last_names = n.duplicate()
	last_colors = c.duplicate()
	last_shots = shots
	Party.current = Party.create(n, c, shots)
	Router.go("game")


func _back() -> void:
	Party.current = null
	Router.go("menu")


func on_back() -> void:
	_back()
