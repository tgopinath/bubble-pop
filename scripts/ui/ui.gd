class_name UI
extends RefCounted
## Reusable UI kit: palette, typography, styles and widget factories.
## Every screen builds its layout from these helpers so the look stays consistent.

const BG_TOP := Color(0.043, 0.082, 0.188)
const BG_BOT := Color(0.106, 0.169, 0.388)
const CARD := Color(0.10, 0.15, 0.33, 0.94)
const CARD_SOLID := Color(0.11, 0.16, 0.36, 1.0)
const CARD_LIGHT := Color(0.17, 0.24, 0.50, 1.0)
const GREEN := Color(0.22, 0.78, 0.46)
const AMBER := Color(1.0, 0.64, 0.12)
const PINK := Color(1.0, 0.33, 0.56)
const BLUE := Color(0.25, 0.58, 1.0)
const PURPLE := Color(0.58, 0.40, 1.0)
const RED := Color(0.94, 0.30, 0.36)
const GREY := Color(0.34, 0.39, 0.56)
const TEXT := Color(0.953, 0.965, 1.0)
const MUTED := Color(0.64, 0.71, 0.90)
const GOLD := Color(1.0, 0.824, 0.247)

static var _font: Font = null


static func font() -> Font:
	if _font == null:
		var custom := "res://assets/fonts/main.ttf"
		if ResourceLoader.exists(custom):
			# Fredoka is a variable font: pin the weight axis to SemiBold
			var fv := FontVariation.new()
			fv.base_font = load(custom)
			fv.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): 600}
			_font = fv
		else:
			var f := SystemFont.new()
			f.font_names = PackedStringArray(["Nunito", "Fredoka", "Baloo 2", "Varela Round", "Roboto", "Helvetica Neue", "Arial"])
			f.font_weight = 800
			_font = f
		Lang.hook(_font, 0.2)
	return _font


## Applies the kit's font and styles to Godot's default theme so every Control
## (including ones under CanvasLayers) picks them up.
static func apply_global_theme() -> void:
	var t := ThemeDB.get_default_theme()
	var f := font()
	t.default_font = f
	t.default_font_size = 30
	for type in ["Label", "Button", "LineEdit", "RichTextLabel"]:
		t.set_font("font", type, f)
		t.set_font_size("font_size", type, 30)
	t.set_color("font_color", "Label", TEXT)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(1, 1, 1, 0.18)
	sb.set_corner_radius_all(4)
	sb.content_margin_left = 6
	t.set_stylebox("scroll", "VScrollBar", StyleBoxEmpty.new())
	t.set_stylebox("grabber", "VScrollBar", sb)
	t.set_stylebox("grabber_highlight", "VScrollBar", sb)
	t.set_stylebox("grabber_pressed", "VScrollBar", sb)


## Height of the device notch / status bar in viewport units (0 on desktop).
static func safe_top() -> float:
	if not OS.has_feature("mobile"):
		return 0.0
	var tree := Engine.get_main_loop() as SceneTree
	var vh := tree.root.get_visible_rect().size.y
	var ws := DisplayServer.window_get_size()
	if ws.y <= 0:
		return 0.0
	var sa := DisplayServer.get_display_safe_area()
	return maxf(0.0, float(sa.position.y) * vh / float(ws.y))


## Awaitable delay bound to a node: it never fires after the node is freed.
static func wait(owner: Node, seconds: float) -> Signal:
	var tm := Timer.new()
	tm.one_shot = true
	tm.wait_time = maxf(seconds, 0.01)
	tm.autostart = true
	tm.timeout.connect(tm.queue_free)
	owner.add_child(tm)
	return tm.timeout


# ---------------------------------------------------------------- styles

static func btn_style(col: Color, radius: int, pressed: bool) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = col
	s.set_corner_radius_all(radius)
	s.border_width_bottom = 2 if pressed else 8
	s.border_color = col.darkened(0.38)
	s.content_margin_left = 26
	s.content_margin_right = 26
	s.content_margin_top = 16 if pressed else 10
	s.content_margin_bottom = 10 if pressed else 16
	s.shadow_color = Color(0, 0, 0, 0.28)
	s.shadow_size = 6
	s.shadow_offset = Vector2(0, 4)
	s.anti_aliasing = true
	return s


static func panel_style(col: Color, radius: int = 28, pad: int = 24) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = col
	sb.set_corner_radius_all(radius)
	sb.set_content_margin_all(pad)
	sb.border_width_top = 2
	sb.border_color = Color(1, 1, 1, 0.08)
	sb.shadow_color = Color(0, 0, 0, 0.3)
	sb.shadow_size = 10
	sb.shadow_offset = Vector2(0, 6)
	return sb


static func pill_style(col: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = col
	sb.set_corner_radius_all(30)
	sb.content_margin_left = 12
	sb.content_margin_right = 18
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	return sb


static func _style_button(b: Button, col: Color, radius: int) -> void:
	b.add_theme_stylebox_override("normal", btn_style(col, radius, false))
	b.add_theme_stylebox_override("hover", btn_style(col.lightened(0.06), radius, false))
	b.add_theme_stylebox_override("pressed", btn_style(col.darkened(0.06), radius, true))
	b.add_theme_stylebox_override("hover_pressed", btn_style(col.darkened(0.06), radius, true))
	b.add_theme_stylebox_override("disabled", btn_style(GREY.darkened(0.25), radius, false))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())


# ---------------------------------------------------------------- widgets

## Font size at which the translated text fits the room the English text had (not under 65 % or 18 px, unless the line is wider than the screen).
static func fit_size(text: String, size: int, room: float) -> int:
	if Lang.code == "en" or text == "" or text.contains("\n"):
		return size
	var f := font()
	var w := f.get_string_size(TranslationServer.translate(text), HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var most := maxf(room, f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x * 1.12)
	return size if w <= most else mini(maxi(mini(size, 18), int(size * maxf(0.65, most / w))), maxi(14, int(size * 640.0 / w)))


static func label(text: String, size: int = 30, col: Color = TEXT,
		align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_CENTER, outline: int = 0) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", font())
	l.add_theme_font_size_override("font_size", fit_size(text, size, 118.0))
	l.add_theme_color_override("font_color", col)
	l.horizontal_alignment = align
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	if outline > 0:
		l.add_theme_constant_override("outline_size", outline)
		l.add_theme_color_override("font_outline_color", Color(0.02, 0.04, 0.12, 0.6))
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


static func wrap_label(text: String, size: int = 28, col: Color = TEXT, min_width: float = 400.0) -> Label:
	var l := label(text, size, col)
	l.add_theme_font_size_override("font_size", size)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = min_width
	return l


static func button(text: String, col: Color = GREEN, min_size: Vector2 = Vector2(0, 92),
		font_size: int = 32, icon: String = "") -> AnimButton:
	var b := AnimButton.new()
	b.text = text
	b.custom_minimum_size = min_size
	_style_button(b, col, 30)
	b.add_theme_font_override("font", font())
	var room := font().get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x + 30.0 if min_size.x < 1.0 else min_size.x - (font_size * 3.6 if icon != "" else 40.0)
	b.add_theme_font_size_override("font_size", fit_size(text, font_size, room))
	for k in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(k, Color.WHITE)
	b.add_theme_color_override("font_disabled_color", Color(1, 1, 1, 0.5))
	b.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.25))
	b.add_theme_constant_override("outline_size", 6)
	if icon != "":
		b.set_icon_name(icon, font_size * 1.25)
	return b


static func icon_button(icon: String, col: Color = CARD_LIGHT, d: float = 96.0) -> AnimButton:
	var b := AnimButton.new()
	b.custom_minimum_size = Vector2(d, d)
	b.size = Vector2(d, d)
	_style_button(b, col, int(d / 2.0))
	b.set_icon_name(icon, d * 0.52)
	return b


static func card(col: Color = CARD, radius: int = 28, pad: int = 24) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", panel_style(col, radius, pad))
	return p


static func vspace(h: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, h)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


static func expand() -> Control:
	var c := Control.new()
	c.size_flags_vertical = Control.SIZE_EXPAND_FILL
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


## Standard screen scaffold: animated background + safe-area margins + column.
static func screen(root: Control, side: int = 24) -> VBoxContainer:
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(NavyBackground.new())
	var m := MarginContainer.new()
	m.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	m.add_theme_constant_override("margin_left", side)
	m.add_theme_constant_override("margin_right", side)
	m.add_theme_constant_override("margin_top", int(safe_top()) + 18)
	m.add_theme_constant_override("margin_bottom", 24)
	root.add_child(m)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 18)
	m.add_child(v)
	return v


## Back button + title row used by every secondary screen.
static func top_bar(title: String, on_back: Callable) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 16)
	var back := icon_button("back", CARD_LIGHT, 84.0)
	back.pressed.connect(on_back)
	h.add_child(back)
	var t := label(title, 44, TEXT, HORIZONTAL_ALIGNMENT_LEFT, 8)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(t)
	return h
