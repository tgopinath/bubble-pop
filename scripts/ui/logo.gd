class_name BubbleLogo
extends Control
## Animated "BUBBLE POP" wordmark; the O in POP is a live glossy bubble.

const LINE1 := "BUBBLE"
var _t := 0.0


func _init() -> void:
	custom_minimum_size = Vector2(620, 330)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(delta: float) -> void:
	_t += delta
	queue_redraw()


func _draw() -> void:
	var f := UI.font()
	var outline := Color(0.02, 0.04, 0.13)
	# line 1: multicoloured bouncing letters
	var fs1 := 100
	var widths: Array[float] = []
	var total := 0.0
	for ch in LINE1:
		var w := f.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs1).x
		widths.append(w)
		total += w + 4.0
	var x := (size.x - total) * 0.5
	for i in LINE1.length():
		var y := 118.0 + sin(_t * 2.4 + i * 0.7) * 6.0
		var col := GC.color_of(i % GC.COLORS.size()).lightened(0.1)
		var p := Vector2(x, y)
		f.draw_string_outline(get_canvas_item(), p + Vector2(0, 6), LINE1[i], HORIZONTAL_ALIGNMENT_LEFT, -1, fs1, 22, outline)
		f.draw_string_outline(get_canvas_item(), p, LINE1[i], HORIZONTAL_ALIGNMENT_LEFT, -1, fs1, 18, outline)
		f.draw_string(get_canvas_item(), p, LINE1[i], HORIZONTAL_ALIGNMENT_LEFT, -1, fs1, col)
		x += widths[i] + 4.0
	# line 2: P (bubble) P
	var fs2 := 150
	var pw := f.get_string_size("P", HORIZONTAL_ALIGNMENT_LEFT, -1, fs2).x
	var br := 60.0 + sin(_t * 3.0) * 3.0
	var gap := 14.0
	var total2 := pw * 2.0 + br * 2.0 + gap * 2.0
	var x2 := (size.x - total2) * 0.5
	var base := 290.0
	for j in 2:
		var px := x2 if j == 0 else x2 + pw + gap * 2.0 + br * 2.0
		var py := base + sin(_t * 2.0 + j * 1.6) * 5.0
		f.draw_string_outline(get_canvas_item(), Vector2(px, py + 7), "P", HORIZONTAL_ALIGNMENT_LEFT, -1, fs2, 26, outline)
		f.draw_string_outline(get_canvas_item(), Vector2(px, py), "P", HORIZONTAL_ALIGNMENT_LEFT, -1, fs2, 20, outline)
		f.draw_string(get_canvas_item(), Vector2(px, py), "P", HORIZONTAL_ALIGNMENT_LEFT, -1, fs2, UI.GOLD)
	var bc := Vector2(x2 + pw + gap + br, base - fs2 * 0.34)
	draw_circle(bc + Vector2(0, 7), br + 7.0, outline)
	BubbleArt.draw_bubble(self, bc, br, 4, GC.Sp.NONE)
