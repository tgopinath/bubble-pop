extends Control
## Settings: audio, vibration, accessibility, aim guide, progress reset, about.


func _ready() -> void:
	var v := UI.screen(self)
	v.add_child(UI.top_bar("Settings", _back))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 16)
	scroll.add_child(list)

	var audio := _section(list, "Sound")
	_toggle_row(audio, "music", "Music", "music")
	_slider_row(audio, "music_vol")
	_toggle_row(audio, "sound", "Sound effects", "sfx")
	_slider_row(audio, "sfx_vol")

	var play := _section(list, "Gameplay")
	_toggle_row(play, "vibrate", "Vibration", "vibration")
	_toggle_row(play, "bomb", "Screen shake", "shake")
	_toggle_row(play, "bolt", "Full aim guide", "aim_guide")
	_toggle_row(play, "eye", "Colour-blind symbols", "colorblind")

	var lang := UI.button(Lang.current_name(), UI.CARD_LIGHT, Vector2(0, 86), 28, "globe")
	lang.name = "Language"
	lang.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	lang.pressed.connect(_pick_language)
	_section(list, "Language").add_child(lang)

	var data := _section(list, "Progress")
	var reset := UI.button("Reset Progress", UI.RED, Vector2(0, 86), 28, "retry")
	reset.pressed.connect(_confirm_reset)
	data.add_child(reset)
	var about := UI.button("About & Credits", UI.CARD_LIGHT, Vector2(0, 86), 28, "star")
	about.pressed.connect(_about)
	data.add_child(about)
	list.add_child(UI.label("Bubble Pop v%s" % ProjectSettings.get_setting("application/config/version"), 22, UI.MUTED))


func _section(parent: Control, title: String) -> VBoxContainer:
	parent.add_child(UI.label(title.to_upper(), 22, UI.MUTED, HORIZONTAL_ALIGNMENT_LEFT))
	var card := UI.card(UI.CARD, 26, 20)
	parent.add_child(card)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	card.add_child(v)
	return v


func _toggle_row(parent: Control, icon: String, title: String, key: String) -> void:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 16)
	h.add_child(Icon.make(icon, 48))
	var l := UI.label(title, 30, UI.TEXT, HORIZONTAL_ALIGNMENT_LEFT)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(l)
	var t := ToggleSwitch.new()
	t.set_on(bool(GameData.setting(key)))
	t.toggled_on.connect(func(on: bool) -> void:
		GameData.set_setting(key, on)
		Audio.apply_settings()
		if key == "vibration" and on:
			GameData.vibrate(40)) # a short buzz confirms it works
	h.add_child(t)
	parent.add_child(h)


func _slider_row(parent: Control, key: String) -> void:
	var s := HSlider.new()
	s.min_value = 0.0
	s.max_value = 1.0
	s.step = 0.05
	s.value = float(GameData.setting(key))
	s.custom_minimum_size = Vector2(0, 48)
	var track := StyleBoxFlat.new()
	track.bg_color = Color(0, 0, 0, 0.35)
	track.set_corner_radius_all(8)
	track.content_margin_top = 6
	track.content_margin_bottom = 6
	var fill := StyleBoxFlat.new()
	fill.bg_color = UI.BLUE
	fill.set_corner_radius_all(8)
	s.add_theme_stylebox_override("slider", track)
	s.add_theme_stylebox_override("grabber_area", fill)
	s.add_theme_stylebox_override("grabber_area_highlight", fill)
	s.add_theme_icon_override("grabber", BubbleArt.knob())
	s.add_theme_icon_override("grabber_highlight", BubbleArt.knob())
	s.focus_mode = Control.FOCUS_NONE
	s.value_changed.connect(func(val: float) -> void:
		(GameData.data["settings"] as Dictionary)[key] = val
		Audio.apply_settings())
	s.drag_ended.connect(func(_changed: bool) -> void:
		GameData.save_game()
		Audio.play("click"))
	parent.add_child(s)


## Every language in its own script; picking one redraws the screen in it.
func _pick_language() -> void:
	var m := Modal.open(self, "Language")
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 12)
	for l in Lang.LANGS:
		var code: String = l[0]
		var b := UI.button(l[1], UI.GREEN if code == Lang.code else UI.CARD_LIGHT, Vector2(0, 80), 26)
		b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(func() -> void:
			m.close()
			Lang.pick(code)
			Router.go("settings"))
		grid.add_child(b)
	m.box.add_child(grid)


func _confirm_reset() -> void:
	var m := Modal.open(self, "Reset Progress?")
	m.add_text("This clears your levels, stars, coins, boosters and achievements on this device. It can't be undone.", 26, UI.MUTED)
	var row := m.add_row()
	m.add_row_button(row, "Cancel", UI.GREY, m.close)
	m.add_row_button(row, "Reset", UI.RED, func() -> void:
		GameData.reset_progress()
		m.close()
		Router.toast("Progress reset"))


func _about() -> void:
	var m := Modal.open(self, "Bubble Pop")
	m.add_text("Aim, match and pop your way through 2,100 levels and free the animal friends of Thenkoodu.", 28, UI.TEXT)
	m.add_text("All bubble art, icons, sound effects and music are original and generated in code.", 24, UI.MUTED)
	m.add_text("Font: Fredoka by The Fredoka Project Authors, SIL Open Font License 1.1.", 24, UI.MUTED)
	m.add_text("Made with Godot Engine (MIT licence).", 24, UI.MUTED)
	m.add_button("Close", UI.GREEN, m.close)


func _back() -> void:
	Router.go("menu")


func on_back() -> void:
	_back()
