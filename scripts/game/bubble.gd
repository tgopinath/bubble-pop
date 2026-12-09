class_name Bubble
extends Node2D
## One bubble on the board, in flight, or falling. Pooled by Board.

var color_idx := 0
var sp: int = GC.Sp.NONE
var star := false
var cell := Vector2i(-1, -1)
var vel := Vector2.ZERO
var falling := false
var glyph := false
var radius := GC.R
var _t := 0.0
var _tw: Tween


func setup(c: int, special: int = GC.Sp.NONE, has_star: bool = false) -> void:
	if _tw and _tw.is_valid():
		_tw.kill()
	color_idx = c
	sp = special
	star = has_star
	scale = Vector2.ONE
	rotation = 0.0
	modulate = Color.WHITE
	falling = false
	vel = Vector2.ZERO
	z_index = 0
	# only the lit fuse of a loaded bomb animates; everything else is static
	set_process(sp == GC.Sp.BOMB and color_idx < 0)
	queue_redraw()


## Starts a tween owned by this bubble, cancelling any previous one.
func new_tween() -> Tween:
	if _tw and _tw.is_valid():
		_tw.kill()
	_tw = create_tween()
	return _tw


func is_matchable(k: int) -> bool:
	return color_idx == k or (color_idx < 0 and sp == GC.Sp.RAINBOW)


func _process(delta: float) -> void:
	_t += delta
	queue_redraw()


func _draw() -> void:
	BubbleArt.draw_bubble(self, Vector2.ZERO, radius, color_idx, sp, star, glyph, 1.0, _t)
