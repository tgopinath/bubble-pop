class_name BubbleArt
extends RefCounted
## Procedural, original bubble artwork: glossy spheres rendered into cached
## textures once, plus vector overlays for special bubbles.
## Drop a PNG at res://assets/bubbles/bubble_<0-5>.png to override a colour.

const TEX := 96
static var _cache: Dictionary = {}
## Hot-path caches indexed by int: drawing a bubble must not build strings.
static var _color_tex: Array[Texture2D] = []
static var _special_tex: Array[Texture2D] = []
## Unit-size outlines (radius 1), scaled with draw_set_transform when drawn,
## so drawing specials never allocates point arrays.
static var _unit: Dictionary = {}
## Which animal friend sits in caged bubbles this level (Story.ANIMALS index).
static var cage_animal := 0


static func color_texture(idx: int) -> Texture2D:
	if idx >= 0 and idx < _color_tex.size() and _color_tex[idx] != null:
		return _color_tex[idx]
	var key := "c%d" % idx
	if not _cache.has(key):
		var override_path := "res://assets/bubbles/bubble_%d.png" % idx
		if ResourceLoader.exists(override_path):
			_cache[key] = load(override_path)
		else:
			_cache[key] = _sphere(GC.color_of(idx), 1.0, false)
	if idx >= 0 and idx < 64:
		if _color_tex.size() <= idx:
			_color_tex.resize(idx + 1)
		_color_tex[idx] = _cache[key]
	return _cache[key]


static func special_texture(sp: int) -> Texture2D:
	if sp >= 0 and sp < _special_tex.size() and _special_tex[sp] != null:
		return _special_tex[sp]
	var key := "s%d" % sp
	if not _cache.has(key):
		var tex: Texture2D
		match sp:
			GC.Sp.BOMB:
				tex = _sphere(Color(0.24, 0.25, 0.33), 0.8, false)
			GC.Sp.RAINBOW:
				tex = _sphere(Color.WHITE, 1.0, true)
			GC.Sp.LIGHTNING:
				tex = _sphere(Color(0.30, 0.48, 1.0), 1.0, false)
			GC.Sp.FIRE:
				tex = _sphere(Color(1.0, 0.36, 0.12), 1.0, false)
			GC.Sp.CAGE:
				tex = _sphere(Color(0.98, 0.86, 0.62), 0.9, false)
			_:
				tex = _sphere(Color(0.50, 0.52, 0.58), 0.25, false)
		_cache[key] = tex
	if sp >= 0 and sp < 64:
		if _special_tex.size() <= sp:
			_special_tex.resize(sp + 1)
		_special_tex[sp] = _cache[key]
	return _cache[key]


static func texture_for(color_idx: int, sp: int) -> Texture2D:
	if color_idx >= 0:
		return color_texture(color_idx)
	return special_texture(sp)


static func warm_up() -> void:
	for i in GC.COLORS.size():
		color_texture(i)
	for sp in [GC.Sp.BOMB, GC.Sp.RAINBOW, GC.Sp.LIGHTNING, GC.Sp.FIRE, GC.Sp.STONE, GC.Sp.CAGE]:
		special_texture(sp)
	glow()


## Soft radial sprite used for particles and glows.
static func glow() -> Texture2D:
	if not _cache.has("glow"):
		var px := 64
		var img := Image.create(px, px, false, Image.FORMAT_RGBA8)
		for y in px:
			for x in px:
				var d := Vector2(x + 0.5 - 32.0, y + 0.5 - 32.0).length() / 32.0
				var a := clampf(1.0 - d, 0.0, 1.0)
				img.set_pixel(x, y, Color(1, 1, 1, a * a))
		_cache["glow"] = ImageTexture.create_from_image(img)
	return _cache["glow"]


static func knob() -> Texture2D:
	if not _cache.has("knob"):
		_cache["knob"] = _sphere(Color(0.96, 0.97, 1.0), 1.0, false, 44)
	return _cache["knob"]


static func _sphere(base: Color, gloss: float, rainbow: bool, px: int = TEX) -> ImageTexture:
	var img := Image.create(px, px, false, Image.FORMAT_RGBA8)
	var half := px * 0.5
	var rad := half - 1.0
	var light := Vector3(-0.45, -0.62, 0.64).normalized()
	var deep := base.darkened(0.55)
	var bright := base.lightened(0.35)
	for y in px:
		for x in px:
			var dx := (x + 0.5 - half) / rad
			var dy := (y + 0.5 - half) / rad
			var d2 := dx * dx + dy * dy
			if d2 > 1.0:
				img.set_pixel(x, y, Color(0, 0, 0, 0))
				continue
			var d := sqrt(d2)
			var col := base
			if rainbow:
				col = Color.from_hsv(fposmod(atan2(dy, dx) / TAU + d * 0.35, 1.0), 0.72, 1.0)
				deep = col.darkened(0.5)
				bright = col.lightened(0.4)
			var nz := sqrt(maxf(0.0, 1.0 - d2))
			var ndl := clampf(dx * light.x + dy * light.y + nz * light.z, 0.0, 1.0)
			var shade := 0.42 + 0.68 * ndl
			col = Color(col.r * shade, col.g * shade, col.b * shade)
			# rim darkening for a spherical read
			col = col.lerp(deep, smoothstep(0.72, 1.0, d) * 0.65)
			# reflected light at the bottom
			var gl := clampf(1.0 - Vector2(dx, dy - 0.62).length() / 0.5, 0.0, 1.0)
			col = col.lerp(bright, gl * 0.4)
			# broad specular + sharp highlight dot
			var h1 := clampf(1.0 - Vector2(dx + 0.34, dy + 0.40).length() / 0.36, 0.0, 1.0)
			col = col.lerp(Color.WHITE, h1 * h1 * 0.85 * gloss)
			var h2 := clampf(1.0 - Vector2(dx + 0.40, dy + 0.48).length() / 0.11, 0.0, 1.0)
			col = col.lerp(Color.WHITE, h2 * gloss)
			var a := clampf((1.0 - d) * rad, 0.0, 1.0)
			img.set_pixel(x, y, Color(col.r, col.g, col.b, a))
	return ImageTexture.create_from_image(img)


# ---------------------------------------------------------------- drawing

## Draws a complete bubble (sphere + special overlay + markers) on any CanvasItem.
static func draw_bubble(ci: CanvasItem, pos: Vector2, radius: float, color_idx: int, sp: int,
		star: bool = false, glyph: bool = false, alpha: float = 1.0, t: float = 0.0) -> void:
	var tex := texture_for(color_idx, sp)
	var ext := Vector2(radius, radius)
	ci.draw_texture_rect(tex, Rect2(pos - ext, ext * 2.0), false, Color(1, 1, 1, alpha))
	var s := radius / GC.R
	match sp:
		GC.Sp.BOMB:
			if color_idx >= 0:
				ci.draw_circle(pos + Vector2(0, 3) * s, 12.0 * s, Color(0.08, 0.08, 0.12, 0.9 * alpha))
				ci.draw_line(pos + Vector2(5, -7) * s, pos + Vector2(10, -15) * s, Color(1, 0.85, 0.5, alpha), 2.5 * s)
				ci.draw_circle(pos + Vector2(10, -16) * s, 3.0 * s, Color(1, 0.7, 0.2, alpha))
				ci.draw_circle(pos + Vector2(-4, -1) * s, 3.0 * s, Color(1, 1, 1, 0.45 * alpha))
			else:
				ci.draw_line(pos + Vector2(10, -22) * s, pos + Vector2(16, -33) * s, Color(0.95, 0.8, 0.55, alpha), 4.0 * s)
				var fl := 0.75 + 0.25 * sin(t * 30.0)
				ci.draw_circle(pos + Vector2(17, -35) * s, 6.5 * s * fl, Color(1, 0.55, 0.1, alpha))
				ci.draw_circle(pos + Vector2(17, -35) * s, 3.2 * s * fl, Color(1, 1, 0.75, alpha))
		GC.Sp.LIGHTNING:
			var bs := radius * (0.52 if color_idx >= 0 else 0.72)
			unit_poly(ci, "bolt", pos + Vector2(1.5, 2) * s, bs, Color(0, 0, 0, 0.3 * alpha))
			unit_poly(ci, "bolt", pos, bs, Color(1, 0.97, 0.6, alpha))
		GC.Sp.FIRE:
			unit_poly(ci, "flame", pos + Vector2(0, 2) * s, radius * 0.74, Color(1, 0.82, 0.2, alpha))
			unit_poly(ci, "flame", pos + Vector2(0, 9) * s, radius * 0.40, Color(1, 1, 0.85, alpha))
		GC.Sp.RAINBOW:
			if color_idx < 0:
				unit_poly(ci, "star", pos, radius * 0.38, Color(1, 1, 1, 0.9 * alpha))
		GC.Sp.STONE:
			var cc := Color(0.2, 0.21, 0.26, 0.8 * alpha)
			ci.draw_polyline(PackedVector2Array([pos + Vector2(-14, -16) * s, pos + Vector2(-4, -4) * s,
					pos + Vector2(-8, 8) * s, pos + Vector2(2, 18) * s]), cc, 2.5 * s)
			ci.draw_polyline(PackedVector2Array([pos + Vector2(-4, -4) * s, pos + Vector2(10, -2) * s,
					pos + Vector2(16, 8) * s]), cc, 2.0 * s)
		GC.Sp.CAGE:
			Story.draw_friend(ci, pos, radius * 0.78, cage_animal, alpha)
			Story.draw_cage(ci, pos, radius, alpha)
	if star:
		unit_poly(ci, "star", pos + Vector2(0, 2) * s, radius * 0.50, Color(0.4, 0.25, 0.0, 0.55 * alpha))
		unit_poly(ci, "star", pos, radius * 0.45, Color(1, 0.86, 0.25, alpha))
	if glyph and color_idx >= 0 and sp == GC.Sp.NONE and not star:
		_glyph(ci, color_idx, pos, radius * 0.30, Color(1, 1, 1, 0.85 * alpha))


## Draws a cached unit outline ("star", "bolt", "flame") scaled to `scale`.
static func unit_poly(ci: CanvasItem, shape: String, pos: Vector2, scale: float, col: Color) -> void:
	var pts: Variant = _unit.get(shape)
	if pts == null:
		match shape:
			"bolt":
				pts = bolt_points(1.0)
			"flame":
				pts = flame_points(1.0)
			_:
				pts = star_points(1.0, 0.44)
		_unit[shape] = pts
	ci.draw_set_transform(pos, 0.0, Vector2(scale, scale))
	ci.draw_colored_polygon(pts, col)
	ci.draw_set_transform(Vector2.ZERO)


static func fill_poly(ci: CanvasItem, pts: PackedVector2Array, offset: Vector2, col: Color) -> void:
	var out := PackedVector2Array()
	out.resize(pts.size())
	for i in pts.size():
		out[i] = pts[i] + offset
	ci.draw_colored_polygon(out, col)


static func star_points(r_out: float, r_in: float, n: int = 5) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in n * 2:
		var a := -PI / 2.0 + i * PI / n
		var r := r_out if i % 2 == 0 else r_in
		pts.append(Vector2(cos(a), sin(a)) * r)
	return pts


static func bolt_points(h: float) -> PackedVector2Array:
	var raw := [Vector2(0.18, -1.0), Vector2(-0.5, 0.12), Vector2(-0.04, 0.12), Vector2(-0.22, 1.0),
			Vector2(0.52, -0.18), Vector2(0.06, -0.18)]
	var pts := PackedVector2Array()
	for v in raw:
		pts.append(v * h)
	return pts


static func flame_points(h: float) -> PackedVector2Array:
	var raw := [Vector2(0.0, -1.0), Vector2(0.35, -0.45), Vector2(0.55, 0.05), Vector2(0.48, 0.45),
			Vector2(0.22, 0.72), Vector2(0.0, 0.78), Vector2(-0.22, 0.72), Vector2(-0.48, 0.45),
			Vector2(-0.55, 0.05), Vector2(-0.3, -0.2), Vector2(-0.12, -0.55)]
	var pts := PackedVector2Array()
	for v in raw:
		pts.append(v * h)
	return pts


## Colour-blind helper symbols, one per colour.
static func _glyph(ci: CanvasItem, idx: int, pos: Vector2, g: float, col: Color) -> void:
	match idx:
		0:
			ci.draw_arc(pos, g * 0.8, 0.0, TAU, 20, col, g * 0.35)
		1:
			fill_poly(ci, PackedVector2Array([Vector2(0, -g), Vector2(g, g * 0.75), Vector2(-g, g * 0.75)]), pos, col)
		2:
			ci.draw_rect(Rect2(pos - Vector2(g, g) * 0.75, Vector2(g, g) * 1.5), col)
		3:
			fill_poly(ci, PackedVector2Array([Vector2(0, -g), Vector2(g, 0), Vector2(0, g), Vector2(-g, 0)]), pos, col)
		4:
			ci.draw_rect(Rect2(pos - Vector2(g, g * 0.28), Vector2(g * 2.0, g * 0.56)), col)
			ci.draw_rect(Rect2(pos - Vector2(g * 0.28, g), Vector2(g * 0.56, g * 2.0)), col)
		_:
			fill_poly(ci, star_points(g, g * 0.45), pos, col)
