class_name FX
extends Node2D
## All gameplay juice in one node: sparks, confetti, shockwave rings, the
## lightning beam, a screen flash, floating score numbers and the combo banner.
##
## Built for budget phones: every effect lives in fixed-size, preallocated
## arrays (no nodes, tweens or arrays created per particle or per frame),
## everything is drawn by this single CanvasItem with one shared texture so
## it batches, and the node stops processing entirely when nothing is alive.

const CAP := 360 ## particle pool size
const RING_CAP := 8
const BEAM_CAP := 4
const TEXT_CAP := 8
const SHAPE_GLOW := 0
const SHAPE_CONFETTI := 1

## 1.0 normal; lowered automatically on slow devices (fewer particles).
var quality := 1.0
var vw := 720.0
var vh := 1280.0

# particles (structure of arrays)
var _n := 0
var _pos := PackedVector2Array()
var _vel := PackedVector2Array()
var _life := PackedFloat32Array()
var _max := PackedFloat32Array()
var _size := PackedFloat32Array()
var _rot := PackedFloat32Array()
var _spin := PackedFloat32Array()
var _grav := PackedFloat32Array()
var _col := PackedColorArray()
var _shape := PackedByteArray()

# rings
var _ring_pos := PackedVector2Array()
var _ring_life := PackedFloat32Array()
var _ring_max := PackedFloat32Array()
var _ring_rad := PackedFloat32Array()
var _ring_col := PackedColorArray()

# lightning beams (horizontal, full width)
var _beam_y := PackedFloat32Array()
var _beam_life := PackedFloat32Array()
var _beam_x0 := 0.0
var _beam_x1 := 720.0

var _flash_life := 0.0
var _flash_col := Color.WHITE

# floating texts: pooled labels
var _texts: Array[Label] = []
var _text_life := PackedFloat32Array()
var _text_vel := PackedFloat32Array()
var _text_next := 0

var _banner: Label
var _banner_life := 0.0
var _glow: Texture2D
var spawned_total := 0 ## diagnostics: particles ever spawned


func _ready() -> void:
	z_index = 20
	_glow = BubbleArt.glow()
	# packed arrays are value types: resize each member directly
	_pos.resize(CAP)
	_vel.resize(CAP)
	_life.resize(CAP)
	_max.resize(CAP)
	_size.resize(CAP)
	_rot.resize(CAP)
	_spin.resize(CAP)
	_grav.resize(CAP)
	_col.resize(CAP)
	_shape.resize(CAP)
	_ring_pos.resize(RING_CAP)
	_ring_life.resize(RING_CAP)
	_ring_max.resize(RING_CAP)
	_ring_rad.resize(RING_CAP)
	_ring_col.resize(RING_CAP)
	_beam_y.resize(BEAM_CAP)
	_beam_life.resize(BEAM_CAP)
	_text_life.resize(TEXT_CAP)
	_text_vel.resize(TEXT_CAP)
	for i in TEXT_CAP:
		var l := UI.label("", 34, Color.WHITE)
		l.add_theme_color_override("font_outline_color", Color(0.03, 0.05, 0.16, 0.9))
		l.add_theme_constant_override("outline_size", 10)
		l.visible = false
		l.z_index = 1
		add_child(l)
		_texts.append(l)
	_banner = UI.label("", 64, UI.GOLD)
	_banner.add_theme_color_override("font_outline_color", Color(0.25, 0.08, 0.3, 0.95))
	_banner.add_theme_constant_override("outline_size", 16)
	_banner.visible = false
	_banner.z_index = 2
	add_child(_banner)
	set_process(false)


func setup(view_w: float, view_h: float, field_x0: float, field_x1: float) -> void:
	vw = view_w
	vh = view_h
	_beam_x0 = field_x0
	_beam_x1 = field_x1


func active_count() -> int:
	return _n


func is_idle() -> bool:
	return not is_processing()


# ---------------------------------------------------------------- spawning

func _spawn(p: Vector2, v: Vector2, life: float, sz: float, col: Color, grav: float,
		shape: int = SHAPE_GLOW, spin: float = 0.0) -> void:
	if _n >= CAP:
		return # pool full: drop the extra spark rather than allocate
	var i := _n
	_n += 1
	_pos[i] = p
	_vel[i] = v
	_life[i] = life
	_max[i] = life
	_size[i] = sz
	_col[i] = col
	_grav[i] = grav
	_shape[i] = shape
	_rot[i] = randf() * TAU
	_spin[i] = spin
	spawned_total += 1
	set_process(true)


func _count(n: int) -> int:
	return maxi(1, int(round(n * quality)))


## Coloured sparks bursting outward (bubble pops).
func burst(p: Vector2, col: Color, n: int = 7, speed: float = 260.0) -> void:
	for k in _count(n):
		var a := randf() * TAU
		var v := Vector2(cos(a), sin(a)) * speed * randf_range(0.35, 1.0)
		_spawn(p, v, randf_range(0.3, 0.55), randf_range(9.0, 17.0), col.lightened(0.25), 520.0)
	_spawn(p, Vector2.ZERO, 0.18, 46.0, Color(col, 0.7), 0.0)


## Small upward splash (falling bubbles leaving the board).
func splash(p: Vector2, col: Color) -> void:
	for k in _count(5):
		var v := Vector2(randf_range(-160.0, 160.0), randf_range(-420.0, -180.0))
		_spawn(p, v, randf_range(0.35, 0.6), randf_range(8.0, 13.0), col, 1300.0)


## Fireball trail / generic ember. Cheap enough to call every frame.
func ember(p: Vector2, col: Color) -> void:
	if randf() > quality:
		return
	var v := Vector2(randf_range(-40.0, 40.0), randf_range(-30.0, 60.0))
	_spawn(p + Vector2(randf_range(-8.0, 8.0), randf_range(-8.0, 8.0)), v, randf_range(0.2, 0.4),
			randf_range(14.0, 24.0), col, -120.0)


## Expanding shockwave ring (bombs, big drops, landing dust).
func ring(p: Vector2, radius: float, col: Color, life: float = 0.45) -> void:
	var slot := 0
	for i in RING_CAP:
		if _ring_life[i] <= 0.0:
			slot = i
			break
		if _ring_life[i] < _ring_life[slot]:
			slot = i
	_ring_pos[slot] = p
	_ring_rad[slot] = radius
	_ring_life[slot] = life
	_ring_max[slot] = life
	_ring_col[slot] = col
	set_process(true)


func explosion(p: Vector2, power: float) -> void:
	ring(p, GC.D * 2.4 * power, Color(1.0, 0.75, 0.35), 0.5)
	ring(p, GC.D * 1.4 * power, Color(1.0, 1.0, 0.85), 0.3)
	for k in _count(int(18 * power)):
		var a := randf() * TAU
		var v := Vector2(cos(a), sin(a)) * randf_range(200.0, 620.0) * power
		var c := Color(1.0, randf_range(0.45, 0.85), 0.2)
		_spawn(p, v, randf_range(0.35, 0.7), randf_range(12.0, 24.0), c, 300.0)
	flash(Color(1.0, 0.8, 0.5), 0.12 * power)


func beam(y: float) -> void:
	var slot := 0
	for i in BEAM_CAP:
		if _beam_life[i] <= 0.0:
			slot = i
			break
	_beam_y[slot] = y
	_beam_life[slot] = 0.35
	for k in _count(10):
		var x := randf_range(_beam_x0, _beam_x1)
		_spawn(Vector2(x, y), Vector2(randf_range(-60.0, 60.0), randf_range(-220.0, 220.0)),
				randf_range(0.2, 0.4), randf_range(8.0, 14.0), Color(0.7, 0.85, 1.0), 0.0)
	flash(Color(0.6, 0.75, 1.0), 0.1)
	set_process(true)


func flash(col: Color, strength: float) -> void:
	_flash_col = col
	_flash_life = maxf(_flash_life, strength)
	set_process(true)


func confetti(n: int = 80) -> void:
	for k in _count(n):
		var c: Color = GC.COLORS[randi() % GC.COLORS.size()]
		var p := Vector2(randf_range(0.0, vw), randf_range(-60.0, -10.0))
		var v := Vector2(randf_range(-90.0, 90.0), randf_range(80.0, 420.0))
		_spawn(p, v, randf_range(1.6, 2.6), randf_range(10.0, 16.0), c, 220.0, SHAPE_CONFETTI, randf_range(-9.0, 9.0))


## Floating "+120" style number that rises and fades.
func float_text(p: Vector2, text: String, col: Color = Color.WHITE, font_size: int = 34) -> void:
	var i := _text_next
	_text_next = (_text_next + 1) % TEXT_CAP
	var l := _texts[i]
	l.text = text
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", col)
	l.reset_size()
	# keep the number fully on screen, even for matches at the board's edge
	l.position = Vector2(clampf(p.x - l.size.x * 0.5, 12.0, vw - l.size.x - 12.0),
			maxf(p.y - l.size.y * 0.5, 150.0))
	l.modulate.a = 1.0
	l.visible = true
	_text_life[i] = 0.9
	_text_vel[i] = -120.0
	set_process(true)


## Big centre-screen callout ("Combo x3!", "Avalanche!").
func banner(text: String, col: Color = UI.GOLD) -> void:
	_banner.text = text
	_banner.add_theme_color_override("font_color", col)
	_banner.reset_size()
	_banner.pivot_offset = _banner.size * 0.5
	_banner.position = Vector2(vw * 0.5, vh * 0.42) - _banner.size * 0.5
	_banner.visible = true
	_banner_life = 1.0
	set_process(true)


func clear() -> void:
	_n = 0
	_flash_life = 0.0
	_banner_life = 0.0
	_banner.visible = false
	for i in RING_CAP:
		_ring_life[i] = 0.0
	for i in BEAM_CAP:
		_beam_life[i] = 0.0
	for i in TEXT_CAP:
		_text_life[i] = 0.0
		_texts[i].visible = false
	set_process(false)
	queue_redraw()


# ---------------------------------------------------------------- update

func _process(delta: float) -> void:
	step(delta)
	queue_redraw()


## Advances every effect. Public so the performance test can time it.
func step(delta: float) -> void:
	var i := 0
	while i < _n:
		var l := _life[i] - delta
		if l <= 0.0:
			# swap-remove: move the last live particle into this slot
			_n -= 1
			if i != _n:
				_pos[i] = _pos[_n]
				_vel[i] = _vel[_n]
				_life[i] = _life[_n]
				_max[i] = _max[_n]
				_size[i] = _size[_n]
				_rot[i] = _rot[_n]
				_spin[i] = _spin[_n]
				_grav[i] = _grav[_n]
				_col[i] = _col[_n]
				_shape[i] = _shape[_n]
			continue
		_life[i] = l
		var v := _vel[i]
		v.y += _grav[i] * delta
		v *= 1.0 - 1.8 * delta
		_vel[i] = v
		_pos[i] += v * delta
		_rot[i] += _spin[i] * delta
		i += 1
	var alive := _n > 0
	for r in RING_CAP:
		if _ring_life[r] > 0.0:
			_ring_life[r] -= delta
			alive = true
	for b in BEAM_CAP:
		if _beam_life[b] > 0.0:
			_beam_life[b] -= delta
			alive = true
	if _flash_life > 0.0:
		_flash_life = maxf(0.0, _flash_life - delta * 0.9)
		alive = true
	for t in TEXT_CAP:
		if _text_life[t] > 0.0:
			_text_life[t] -= delta
			var lbl := _texts[t]
			lbl.position.y += _text_vel[t] * delta
			_text_vel[t] *= 1.0 - 2.5 * delta
			lbl.modulate.a = clampf(_text_life[t] / 0.35, 0.0, 1.0)
			if _text_life[t] <= 0.0:
				lbl.visible = false
			alive = true
	if _banner_life > 0.0:
		_banner_life -= delta
		var age := 1.0 - _banner_life
		# punch in, hold, fade out
		var s := 0.4 + 0.75 * minf(1.0, age / 0.12) - 0.15 * clampf((age - 0.12) / 0.1, 0.0, 1.0)
		_banner.scale = Vector2(s, s)
		_banner.modulate.a = clampf(_banner_life / 0.3, 0.0, 1.0)
		if _banner_life <= 0.0:
			_banner.visible = false
		alive = true
	if not alive:
		set_process(false)
		queue_redraw()


func _draw() -> void:
	if _flash_life > 0.0:
		draw_rect(Rect2(0, 0, vw, vh), Color(_flash_col, _flash_life))
	for b in BEAM_CAP:
		var bl := _beam_life[b]
		if bl > 0.0:
			var k := bl / 0.35
			var y := _beam_y[b]
			draw_rect(Rect2(_beam_x0, y - 26.0 * k, _beam_x1 - _beam_x0, 52.0 * k), Color(0.5, 0.7, 1.0, 0.35 * k))
			draw_rect(Rect2(_beam_x0, y - 6.0 * k, _beam_x1 - _beam_x0, 12.0 * k), Color(1, 1, 1, 0.9 * k))
	for r in RING_CAP:
		var rl := _ring_life[r]
		if rl > 0.0:
			var k := 1.0 - rl / _ring_max[r]
			var rad := _ring_rad[r] * (0.25 + 0.75 * k)
			draw_arc(_ring_pos[r], rad, 0.0, TAU, 40, Color(_ring_col[r], 0.85 * (1.0 - k)), 10.0 * (1.0 - k) + 2.0)
	for i in _n:
		var k := _life[i] / _max[i]
		var c := _col[i]
		c.a *= minf(1.0, k * 2.0)
		var s := _size[i]
		if _shape[i] == SHAPE_CONFETTI:
			draw_set_transform(_pos[i], _rot[i], Vector2(1.0, absf(sin(_rot[i] * 1.7)) + 0.2))
			draw_rect(Rect2(-s * 0.5, -s * 0.3, s, s * 0.6), c)
			draw_set_transform(Vector2.ZERO)
		else:
			s *= 0.4 + 0.6 * k
			draw_texture_rect(_glow, Rect2(_pos[i].x - s, _pos[i].y - s, s * 2.0, s * 2.0), false, c)
