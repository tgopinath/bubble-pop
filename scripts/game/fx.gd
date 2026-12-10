class_name Fx
extends Node2D
## Visual effects layer. Every effect lives in fixed-size, preallocated
## arrays (a ring buffer per kind) and is drawn in one _draw() call, so a big
## combo costs no node or memory allocations, which matters on budget phones.
## Kinds: sparks/shards (glow sprites), confetti, shock rings, lightning beams,
## floating text and full-screen flashes.

const MAX_PARTS := 480
const MAX_RINGS := 24
const MAX_BEAMS := 8
const MAX_TEXTS := 16

enum P { SPARK, SHARD, CONFETTI, EMBER }

## 0..1 scale for particle counts (Phase 9 lowers it on slow devices).
static var density := 1.0

var _tex: Texture2D
var _font: Font
var _rng := RandomNumberGenerator.new()
var view_size := Vector2(720, 1280)

# particles (structure-of-arrays)
var _p_pos := PackedVector2Array()
var _p_vel := PackedVector2Array()
var _p_life := PackedFloat32Array()
var _p_max := PackedFloat32Array()
var _p_size := PackedFloat32Array()
var _p_rot := PackedFloat32Array()
var _p_spin := PackedFloat32Array()
var _p_grav := PackedFloat32Array()
var _p_col := PackedColorArray()
var _p_kind := PackedInt32Array()
var _p_next := 0

# rings: pos, radius to, life, max life, colour, width
var _r_pos := PackedVector2Array()
var _r_rad := PackedFloat32Array()
var _r_life := PackedFloat32Array()
var _r_max := PackedFloat32Array()
var _r_w := PackedFloat32Array()
var _r_col := PackedColorArray()
var _r_next := 0

# lightning beams: endpoints, life, colour, cached jagged points
var _b_a := PackedVector2Array()
var _b_b := PackedVector2Array()
var _b_life := PackedFloat32Array()
var _b_max := PackedFloat32Array()
var _b_col := PackedColorArray()
var _b_pts: Array[PackedVector2Array] = []
var _b_next := 0

# floating text
var _t_pos := PackedVector2Array()
var _t_life := PackedFloat32Array()
var _t_max := PackedFloat32Array()
var _t_size := PackedInt32Array()
var _t_col := PackedColorArray()
var _t_str := PackedStringArray()
var _t_big := PackedByteArray() # 1 = centred banner that pops in
var _t_next := 0

var _flash := 0.0
## How many times each effect has fired (tests and debugging).
var stats := {}
var _flash_col := Color.WHITE
var _active := 0


func _ready() -> void:
	_tex = BubbleArt.glow()
	_font = UI.font()
	_rng.randomize()
	# packed arrays are value types: each must be resized on the member itself
	for arr in ["_p_pos", "_p_vel", "_p_life", "_p_max", "_p_size", "_p_rot", "_p_spin", "_p_grav", "_p_col", "_p_kind"]:
		_resize(arr, MAX_PARTS)
	for arr in ["_r_pos", "_r_rad", "_r_life", "_r_max", "_r_w", "_r_col"]:
		_resize(arr, MAX_RINGS)
	for arr in ["_b_a", "_b_b", "_b_life", "_b_max", "_b_col"]:
		_resize(arr, MAX_BEAMS)
	_b_pts.resize(MAX_BEAMS)
	for arr in ["_t_pos", "_t_life", "_t_max", "_t_size", "_t_col", "_t_str", "_t_big"]:
		_resize(arr, MAX_TEXTS)
	set_process(false)


func _resize(member: String, n: int) -> void:
	var v: Variant = get(member)
	v.resize(n)
	set(member, v)


func _wake() -> void:
	if not is_processing():
		set_process(true)


func _stat(k: String) -> void:
	stats[k] = int(stats.get(k, 0)) + 1


## Number of live effects of every kind (used by tests and the perf overlay).
func active_count() -> int:
	return _active


# ---------------------------------------------------------------- emitters

func _spawn(kind: int, pos: Vector2, vel: Vector2, life: float, sz: float, col: Color,
		grav: float, spin: float = 0.0) -> void:
	var i := _p_next
	_p_next = (_p_next + 1) % MAX_PARTS
	_p_kind[i] = kind
	_p_pos[i] = pos
	_p_vel[i] = vel
	_p_life[i] = life
	_p_max[i] = life
	_p_size[i] = sz
	_p_col[i] = col
	_p_grav[i] = grav
	_p_rot[i] = _rng.randf() * TAU
	_p_spin[i] = spin
	_wake()


func _count(n: int) -> int:
	return maxi(1, roundi(n * density))


## Bubble pop: glossy shards flung outward plus a soft glow puff.
func burst(pos: Vector2, col: Color, power: float = 1.0) -> void:
	_stat("burst")
	for i in _count(int(7 * power)):
		var a := _rng.randf() * TAU
		var sp := _rng.randf_range(160.0, 420.0) * power
		_spawn(P.SHARD, pos, Vector2.from_angle(a) * sp, _rng.randf_range(0.35, 0.6),
				_rng.randf_range(5.0, 9.0), col.lightened(0.15), 900.0, _rng.randf_range(-12.0, 12.0))
	for i in _count(3):
		_spawn(P.SPARK, pos + Vector2(_rng.randf_range(-8, 8), _rng.randf_range(-8, 8)),
				Vector2.ZERO, 0.22, _rng.randf_range(30.0, 44.0), Color(col.lightened(0.5), 0.75), 0.0)


## Explosion: fiery sparks, smoke-dark embers and two shock rings.
func explosion(pos: Vector2, radius: float) -> void:
	_stat("explosion")
	for i in _count(26):
		var a := _rng.randf() * TAU
		var sp := _rng.randf_range(250.0, 760.0)
		var c := Color(1.0, _rng.randf_range(0.45, 0.9), 0.2)
		_spawn(P.EMBER, pos, Vector2.from_angle(a) * sp, _rng.randf_range(0.4, 0.8),
				_rng.randf_range(10.0, 22.0), c, 500.0)
	_spawn(P.SPARK, pos, Vector2.ZERO, 0.3, radius * 1.3, Color(1, 0.85, 0.5, 0.9), 0.0)
	ring(pos, radius, Color(1.0, 0.75, 0.35), 0.45, 14.0)
	ring(pos, radius * 0.6, Color(1, 1, 1), 0.3, 8.0)
	flash(Color(1.0, 0.8, 0.5), 0.35)


## Fire impact: rising embers.
func fire_burst(pos: Vector2) -> void:
	_stat("fire_burst")
	for i in _count(22):
		var a := _rng.randf_range(-PI, 0.0)
		_spawn(P.EMBER, pos, Vector2.from_angle(a) * _rng.randf_range(120.0, 420.0), _rng.randf_range(0.5, 0.9),
				_rng.randf_range(10.0, 20.0), Color(1.0, _rng.randf_range(0.3, 0.7), 0.1), -260.0)
	ring(pos, 90.0, Color(1.0, 0.5, 0.15), 0.35, 10.0)


func ring(pos: Vector2, radius: float, col: Color, life: float = 0.4, width: float = 8.0) -> void:
	_stat("ring")
	var i := _r_next
	_r_next = (_r_next + 1) % MAX_RINGS
	_r_pos[i] = pos
	_r_rad[i] = radius
	_r_life[i] = life
	_r_max[i] = life
	_r_w[i] = width
	_r_col[i] = col
	_wake()


## A jagged electric arc between two points; it re-jitters every frame.
func beam(a: Vector2, b: Vector2, col: Color = Color(0.55, 0.75, 1.0), life: float = 0.45) -> void:
	_stat("beam")
	var i := _b_next
	_b_next = (_b_next + 1) % MAX_BEAMS
	_b_a[i] = a
	_b_b[i] = b
	_b_life[i] = life
	_b_max[i] = life
	_b_col[i] = col
	_b_pts[i] = _jag(a, b)
	for k in _count(10):
		var p := a.lerp(b, _rng.randf())
		_spawn(P.SPARK, p, Vector2(_rng.randf_range(-60, 60), _rng.randf_range(-160, 160)), 0.3,
				_rng.randf_range(14.0, 26.0), Color(col.lightened(0.4), 0.9), 0.0)
	flash(Color(0.6, 0.75, 1.0), 0.25)
	_wake()


func _jag(a: Vector2, b: Vector2) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var n := maxi(4, int(a.distance_to(b) / 34.0))
	var nrm := (b - a).normalized().orthogonal()
	for k in n + 1:
		var t := float(k) / n
		var off := 0.0 if k == 0 or k == n else _rng.randf_range(-16.0, 16.0)
		pts.append(a.lerp(b, t) + nrm * off)
	return pts


## Short glowing trail dot behind a flying bubble.
func trail(pos: Vector2, col: Color, fiery: bool) -> void:
	_stat("trail")
	if fiery:
		_spawn(P.EMBER, pos + Vector2(_rng.randf_range(-6, 6), _rng.randf_range(-6, 6)),
				Vector2(_rng.randf_range(-40, 40), _rng.randf_range(-40, 40)), 0.35, _rng.randf_range(14.0, 22.0),
				Color(1.0, _rng.randf_range(0.35, 0.7), 0.1), -120.0)
	else:
		_spawn(P.SPARK, pos, Vector2.ZERO, 0.22, 22.0, Color(col.lightened(0.3), 0.45), 0.0)


## Small splash where dropped bubbles leave the screen.
func splash(pos: Vector2, col: Color) -> void:
	_stat("splash")
	for i in _count(5):
		_spawn(P.SHARD, pos, Vector2(_rng.randf_range(-160, 160), _rng.randf_range(-520, -260)),
				0.5, _rng.randf_range(5.0, 8.0), col, 1400.0, _rng.randf_range(-10, 10))


## Celebration confetti falling from the top edge.
func confetti(n: int = 90) -> void:
	_stat("confetti")
	var palette := GC.COLORS
	for i in _count(n):
		var p := Vector2(_rng.randf_range(0.0, view_size.x), _rng.randf_range(-260.0, -10.0))
		var v := Vector2(_rng.randf_range(-90, 90), _rng.randf_range(160, 420))
		_spawn(P.CONFETTI, p, v, _rng.randf_range(2.4, 3.6), _rng.randf_range(9.0, 15.0),
				palette[_rng.randi() % palette.size()], 120.0, _rng.randf_range(-9.0, 9.0))


## Rising score number.
func float_text(pos: Vector2, txt: String, col: Color = Color.WHITE, size: int = 34) -> void:
	_stat("float_text")
	_text(pos, txt, col, size, 0.9, false)


## Big centred banner ("COMBO x3", "AMAZING!") that pops in then fades.
func banner(pos: Vector2, txt: String, col: Color, size: int = 64) -> void:
	_stat("banner")
	_text(pos, txt, col, size, 1.1, true)


func _text(pos: Vector2, txt: String, col: Color, size: int, life: float, big: bool) -> void:
	var i := _t_next
	_t_next = (_t_next + 1) % MAX_TEXTS
	_t_pos[i] = pos
	_t_str[i] = txt
	_t_col[i] = col
	_t_size[i] = size
	_t_life[i] = life
	_t_max[i] = life
	_t_big[i] = 1 if big else 0
	_wake()


func flash(col: Color, strength: float = 0.3) -> void:
	_stat("flash")
	_flash = maxf(_flash, strength)
	_flash_col = col
	_wake()


## Removes floating text and banners (e.g. so LEVEL CLEAR! stands alone).
func clear_texts() -> void:
	_t_life.fill(0.0)
	queue_redraw()


func clear() -> void:
	_p_life.fill(0.0)
	_r_life.fill(0.0)
	_b_life.fill(0.0)
	_t_life.fill(0.0)
	_flash = 0.0
	_active = 0
	queue_redraw()


# ---------------------------------------------------------------- update/draw

func _process(delta: float) -> void:
	var live := 0
	for i in MAX_PARTS:
		if _p_life[i] <= 0.0:
			continue
		_p_life[i] -= delta
		var v := _p_vel[i]
		v.y += _p_grav[i] * delta
		if _p_kind[i] == P.CONFETTI:
			v.x += sin(_p_life[i] * 5.0 + i) * 220.0 * delta
			v *= 1.0 - 0.6 * delta
		elif _p_kind[i] == P.EMBER:
			v *= 1.0 - 2.2 * delta
		_p_vel[i] = v
		_p_pos[i] += v * delta
		_p_rot[i] += _p_spin[i] * delta
		live += 1
	for i in MAX_RINGS:
		if _r_life[i] > 0.0:
			_r_life[i] -= delta
			live += 1
	for i in MAX_BEAMS:
		if _b_life[i] > 0.0:
			_b_life[i] -= delta
			_b_pts[i] = _jag(_b_a[i], _b_b[i])
			live += 1
	for i in MAX_TEXTS:
		if _t_life[i] > 0.0:
			_t_life[i] -= delta
			if _t_big[i] == 0:
				_t_pos[i] += Vector2(0, -70.0 * delta)
			live += 1
	_flash = move_toward(_flash, 0.0, delta * 1.6)
	if _flash > 0.0:
		live += 1
	_active = live
	queue_redraw()
	if live == 0:
		set_process(false)


func _draw() -> void:
	if _flash > 0.0:
		draw_rect(Rect2(Vector2(-40, -40), view_size + Vector2(80, 80)), Color(_flash_col, _flash * 0.5))
	for i in MAX_RINGS:
		if _r_life[i] <= 0.0:
			continue
		var k := 1.0 - _r_life[i] / _r_max[i]
		var e := 1.0 - pow(1.0 - k, 3.0)
		draw_arc(_r_pos[i], maxf(2.0, _r_rad[i] * e), 0.0, TAU, 40, Color(_r_col[i], 1.0 - k), _r_w[i] * (1.0 - k * 0.7))
	for i in MAX_PARTS:
		var life := _p_life[i]
		if life <= 0.0:
			continue
		var k := life / _p_max[i]
		var c := _p_col[i]
		var s := _p_size[i]
		match _p_kind[i]:
			P.SPARK:
				var sz := s * (1.6 - k * 0.6)
				draw_texture_rect(_tex, Rect2(_p_pos[i] - Vector2(sz, sz), Vector2(sz, sz) * 2.0), false, Color(c, c.a * k))
			P.EMBER:
				var sz := s * (0.4 + k * 0.6)
				draw_texture_rect(_tex, Rect2(_p_pos[i] - Vector2(sz, sz), Vector2(sz, sz) * 2.0), false, Color(c, k))
			P.SHARD:
				draw_set_transform(_p_pos[i], _p_rot[i], Vector2.ONE)
				var w := s * (0.5 + k * 0.5)
				draw_colored_polygon(PackedVector2Array([Vector2(-w, 0), Vector2(0, -w * 0.6), Vector2(w, 0), Vector2(0, w * 0.6)]),
						Color(c, minf(1.0, k * 1.6)))
				draw_set_transform(Vector2.ZERO)
			P.CONFETTI:
				draw_set_transform(_p_pos[i], _p_rot[i], Vector2(1.0, absf(sin(_p_rot[i] * 1.7)) * 0.8 + 0.2))
				draw_rect(Rect2(-s * 0.5, -s * 0.3, s, s * 0.6), Color(c, minf(1.0, k * 3.0)))
				draw_set_transform(Vector2.ZERO)
	for i in MAX_BEAMS:
		if _b_life[i] <= 0.0:
			continue
		var k := _b_life[i] / _b_max[i]
		var pts: PackedVector2Array = _b_pts[i]
		draw_polyline(pts, Color(_b_col[i], 0.35 * k), 22.0 * k + 4.0, true)
		draw_polyline(pts, Color(_b_col[i].lightened(0.3), 0.8 * k), 8.0, true)
		draw_polyline(pts, Color(1, 1, 1, k), 3.0, true)
	for i in MAX_TEXTS:
		if _t_life[i] <= 0.0:
			continue
		var k := _t_life[i] / _t_max[i]
		var a := minf(1.0, k * 3.0)
		var sz := _t_size[i]
		var sc := 1.0
		if _t_big[i] == 1:
			var age := 1.0 - k
			sc = 1.0 + 0.45 * maxf(0.0, 1.0 - age * 6.0) if age > 0.04 else 0.4 + age * 15.0
		var fs := maxi(8, int(sz * sc))
		var w := _font.get_string_size(_t_str[i], HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var p := _t_pos[i] - Vector2(w * 0.5, -fs * 0.35)
		_font.draw_string_outline(get_canvas_item(), p, _t_str[i], HORIZONTAL_ALIGNMENT_LEFT, -1, fs,
				maxi(4, fs / 6), Color(0.03, 0.05, 0.16, 0.8 * a))
		_font.draw_string(get_canvas_item(), p, _t_str[i], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(_t_col[i], a))
