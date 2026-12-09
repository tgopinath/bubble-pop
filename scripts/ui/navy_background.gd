class_name NavyBackground
extends Control
## Full-screen dark navy gradient with slow floating translucent bubbles.

class Floater:
	var p := Vector2.ZERO
	var r := 20.0
	var v := 20.0
	var c := 0
	var w := 0.0

var _tex: GradientTexture2D
var _floaters: Array[Floater] = []


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var g := Gradient.new()
	g.set_color(0, UI.BG_TOP)
	g.set_color(1, UI.BG_BOT)
	_tex = GradientTexture2D.new()
	_tex.gradient = g
	_tex.fill_from = Vector2(0, 0)
	_tex.fill_to = Vector2(0, 1)
	_tex.width = 4
	_tex.height = 256
	var vr := get_viewport_rect().size
	for i in 14:
		var f := Floater.new()
		f.p = Vector2(randf() * vr.x, randf() * vr.y)
		f.r = randf_range(10.0, 46.0)
		f.v = randf_range(12.0, 36.0)
		f.c = randi() % GC.COLORS.size()
		f.w = randf() * TAU
		_floaters.append(f)


func _process(delta: float) -> void:
	for f in _floaters:
		f.p.y -= f.v * delta
		f.w += delta * 0.8
		if f.p.y < -60.0:
			f.p = Vector2(randf() * size.x, size.y + 60.0)
	queue_redraw()


func _draw() -> void:
	draw_texture_rect(_tex, Rect2(Vector2.ZERO, size), false)
	for f in _floaters:
		var pos := Vector2(f.p.x + sin(f.w) * 14.0, f.p.y)
		var tex := BubbleArt.color_texture(f.c)
		var ext := Vector2(f.r, f.r)
		draw_texture_rect(tex, Rect2(pos - ext, ext * 2.0), false, Color(1, 1, 1, 0.10))
