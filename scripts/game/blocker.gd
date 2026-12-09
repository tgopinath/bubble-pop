class_name Blocker
extends Node2D
## Moving obstacle: a bar that slides left/right across the field and
## deflects shots. Collision is circle-vs-rounded-rect.

var half := Vector2(85, 13)
var x_min := 0.0
var x_max := 720.0
var speed := 1.0
var _t := 0.0
var _sb := StyleBoxFlat.new()
var _glow := 0.0


func setup(width: float, y: float, xmin: float, xmax: float, spd: float, phase: float) -> void:
	half = Vector2(width * 0.5, 13.0)
	x_min = xmin + half.x
	x_max = xmax - half.x
	speed = spd
	_t = phase
	position = Vector2(lerpf(x_min, x_max, 0.5 + 0.5 * sin(_t)), y)
	_sb.bg_color = Color(0.95, 0.55, 0.2)
	_sb.set_corner_radius_all(13)
	_sb.border_width_bottom = 5
	_sb.border_color = Color(0.6, 0.28, 0.08)
	_sb.shadow_color = Color(0, 0, 0, 0.35)
	_sb.shadow_size = 6
	_sb.shadow_offset = Vector2(0, 4)


func _process(delta: float) -> void:
	_t += delta * speed
	position.x = lerpf(x_min, x_max, 0.5 + 0.5 * sin(_t))
	if _glow > 0.0:
		_glow = move_toward(_glow, 0.0, delta * 3.0)
		queue_redraw()


func flash() -> void:
	_glow = 1.0
	queue_redraw()


## Outward normal if a circle at p with radius r overlaps, else Vector2.ZERO.
func collide(p: Vector2, r: float) -> Vector2:
	var lp := p - position
	var q := Vector2(clampf(lp.x, -half.x, half.x), clampf(lp.y, -half.y, half.y))
	var dv := lp - q
	if dv.length_squared() >= r * r:
		return Vector2.ZERO
	if dv == Vector2.ZERO:
		return Vector2(0, 1) if lp.y >= 0.0 else Vector2(0, -1)
	return dv.normalized()


func _draw() -> void:
	var rect := Rect2(-half, half * 2.0)
	draw_style_box(_sb, rect)
	# hazard chevrons
	var x := -half.x + 14.0
	while x < half.x - 10.0:
		draw_line(Vector2(x, half.y - 5.0), Vector2(x + 8.0, -half.y + 5.0), Color(0.45, 0.18, 0.05, 0.55), 4.0)
		x += 20.0
	draw_rect(Rect2(-half.x + 8.0, -half.y + 3.0, half.x * 2.0 - 16.0, 4.0), Color(1, 1, 1, 0.35))
	if _glow > 0.0:
		draw_rect(rect.grow(4.0), Color(1, 0.9, 0.5, 0.5 * _glow), false, 4.0)
