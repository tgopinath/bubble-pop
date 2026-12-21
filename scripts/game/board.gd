class_name Board
extends Node2D
## The bubble field: grid storage, geometry, collision queries, snapping,
## match/group detection, floating detection and falling animation.
## Bubbles are pooled: nodes are created once and recycled.

signal fell_out(pos: Vector2, color_idx: int)

const NO_HIT := Vector2i(-1, -1)
const CEIL_HIT := Vector2i(-2, -2)

var grid: Dictionary = {} # Vector2i -> Bubble
var origin_x := 0.0
var top_y := 0.0
var start_top := 0.0
var danger_y := 1000.0
var kill_y := 1300.0
var width := GC.COLS * GC.D
var layer: Node2D
var falling: Array[Bubble] = []
var _free: Array[Bubble] = []
var _glyph := false


func setup(ox: float, ty: float, danger: float, kill: float) -> void:
	origin_x = ox
	top_y = ty
	start_top = ty
	danger_y = danger
	kill_y = kill
	layer = Node2D.new()
	add_child(layer)
	_glyph = bool(GameData.setting("colorblind"))
	set_process(false)


# ---------------------------------------------------------------- pool

func acquire() -> Bubble:
	var b: Bubble
	if _free.is_empty():
		b = Bubble.new()
		layer.add_child(b)
	else:
		b = _free.pop_back()
	b.visible = true
	b.glyph = _glyph
	return b


func release(b: Bubble) -> void:
	if b == null or not b.visible:
		return
	b.visible = false
	b.set_process(false)
	b.cell = NO_HIT
	b.position = Vector2(-500, -500)
	_free.append(b)


func pooled_count() -> int:
	return layer.get_child_count()


# ---------------------------------------------------------------- geometry

func cell_pos(c: Vector2i) -> Vector2:
	return Vector2(origin_x, top_y) + GC.cell_offset(c)


func pos_cell(p: Vector2) -> Vector2i:
	var r := maxi(0, roundi((p.y - top_y - GC.R) / GC.ROW_H))
	var shift := GC.R if (r & 1) == 1 else 0.0
	var c := clampi(roundi((p.x - origin_x - GC.R - shift) / GC.D), 0, GC.row_cols(r) - 1)
	return Vector2i(c, r)


func neighbors(c: Vector2i) -> Array[Vector2i]:
	return GC.neighbor_cells(c)


func _has_neighbor(c: Vector2i) -> bool:
	for n in neighbors(c):
		if grid.has(n):
			return true
	return false


# ---------------------------------------------------------------- grid ops

func add_bubble(c: Vector2i, color: int, sp: int = GC.Sp.NONE, star: bool = false) -> Bubble:
	var b := acquire()
	b.setup(color, sp, star)
	b.cell = c
	b.position = cell_pos(c)
	grid[c] = b
	return b


func remove(c: Vector2i) -> Bubble:
	if not grid.has(c):
		return null
	var b: Bubble = grid[c]
	grid.erase(c)
	return b


func clear_all() -> void:
	for b in grid.values():
		release(b)
	grid.clear()
	for b in falling:
		release(b)
	falling.clear()


func load_level(def: Dictionary) -> void:
	clear_all()
	top_y = start_top
	if def.has("friend"):
		BubbleArt.cage_animal = int(def["friend"]["animal"])
	for e in def["cells"]:
		var a: Array = e
		add_bubble(Vector2i(int(a[0]), int(a[1])), int(a[2]), int(a[3]), bool(a[4]))
	queue_redraw()


# ---------------------------------------------------------------- queries

## Returns the cell of the bubble the point overlaps, CEIL_HIT, or NO_HIT.
## Only scans the 5x5 neighbourhood around the point, not the whole board.
func hit_test(p: Vector2) -> Vector2i:
	if p.y - GC.R <= top_y:
		return CEIL_HIT
	var cc := pos_cell(p)
	var best := NO_HIT
	var best_d := GC.HIT_DIST * GC.HIT_DIST
	for dr in range(-2, 3):
		var r := cc.y + dr
		if r < 0:
			continue
		for dc in range(-2, 3):
			var k := Vector2i(cc.x + dc, r)
			if grid.has(k):
				var d2 := (cell_pos(k) - p).length_squared()
				if d2 < best_d:
					best_d = d2
					best = k
	return best


## Nearest free, attached cell to where a shot came to rest.
func snap_cell(p: Vector2) -> Vector2i:
	var cc := pos_cell(p)
	var cands: Array[Vector2i] = [cc]
	cands.append_array(neighbors(cc))
	var best := NO_HIT
	var bd := INF
	for c in cands:
		if grid.has(c) or not GC.valid_cell(c):
			continue
		if c.y != 0 and not _has_neighbor(c):
			continue
		var d2 := (cell_pos(c) - p).length_squared()
		if d2 < bd:
			bd = d2
			best = c
	if best != NO_HIT:
		return best
	# fallback: widen the search a few rows around the impact
	for r in range(maxi(0, cc.y - 3), cc.y + 4):
		for col in GC.row_cols(r):
			var c := Vector2i(col, r)
			if grid.has(c) or (r != 0 and not _has_neighbor(c)):
				continue
			var d2 := (cell_pos(c) - p).length_squared()
			if d2 < bd:
				bd = d2
				best = c
	return best


## Connected bubbles matching colour k (rainbows count as any colour).
func group_of(start: Vector2i, k: int) -> Array[Vector2i]:
	var res: Array[Vector2i] = []
	var seen := {}
	seen[start] = true
	var stack: Array[Vector2i] = [start]
	while not stack.is_empty():
		var c: Vector2i = stack.pop_back()
		res.append(c)
		for n in neighbors(c):
			if seen.has(n) or not grid.has(n):
				continue
			var b: Bubble = grid[n]
			if b.is_matchable(k):
				seen[n] = true
				stack.append(n)
	return res


## Bubbles no longer connected to the ceiling (row 0).
func find_floating() -> Array[Vector2i]:
	var seen := {}
	var stack: Array[Vector2i] = []
	for c in grid.keys():
		if c.y == 0:
			seen[c] = true
			stack.append(c)
	while not stack.is_empty():
		var c: Vector2i = stack.pop_back()
		for n in neighbors(c):
			if grid.has(n) and not seen.has(n):
				seen[n] = true
				stack.append(n)
	var res: Array[Vector2i] = []
	for c in grid.keys():
		if not seen.has(c):
			res.append(c)
	return res


func colors_present() -> Array[int]:
	var s := {}
	for b in grid.values():
		if b.color_idx >= 0:
			s[b.color_idx] = true
	var res: Array[int] = []
	for k in s.keys():
		res.append(k)
	res.sort()
	return res


## Weights for picking the next shot colour: exposed bubbles (with a free
## neighbouring cell a shot could reach) count fully, buried ones a little.
func shot_color_weights() -> Dictionary:
	var w := {}
	for c in grid.keys():
		var b: Bubble = grid[c]
		if b.color_idx < 0:
			continue
		var exposed := false
		for n in neighbors(c):
			if not grid.has(n):
				exposed = true
				break
		w[b.color_idx] = float(w.get(b.color_idx, 0.0)) + (1.0 if exposed else 0.15)
	return w


func pick_shot_color(rng: RandomNumberGenerator) -> int:
	var w := shot_color_weights()
	if w.is_empty():
		return -1
	var total := 0.0
	for k in w.keys():
		total += float(w[k])
	var r := rng.randf() * total
	for k in w.keys():
		r -= float(w[k])
		if r <= 0.0:
			return int(k)
	return int(w.keys().back())


func count_colored() -> int:
	var n := 0
	for b in grid.values():
		if b.color_idx >= 0 or b.sp == GC.Sp.RAINBOW:
			n += 1
	return n


func count_stars() -> int:
	var n := 0
	for b in grid.values():
		if b.star:
			n += 1
	return n


## Caged friends still on the board (the "friend" goal is met at zero).
func count_cages() -> int:
	var n := 0
	for b in grid.values():
		if b.sp == GC.Sp.CAGE:
			n += 1
	return n


func lowest_bottom() -> float:
	var maxr := -1
	for c in grid.keys():
		if c.y > maxr:
			maxr = c.y
	if maxr < 0:
		return top_y
	return top_y + GC.R * 2.0 + maxr * GC.ROW_H


func cells_in_radius(center: Vector2i, rad: float) -> Array[Vector2i]:
	var res: Array[Vector2i] = []
	var cp := cell_pos(center)
	var rows := ceili(rad / GC.ROW_H) + 1
	for r in range(maxi(0, center.y - rows), center.y + rows + 1):
		for c in GC.row_cols(r):
			var k := Vector2i(c, r)
			if grid.has(k) and cell_pos(k).distance_to(cp) <= rad:
				res.append(k)
	return res


func cells_in_row(r: int) -> Array[Vector2i]:
	var res: Array[Vector2i] = []
	for c in GC.row_cols(r):
		var k := Vector2i(c, r)
		if grid.has(k):
			res.append(k)
	return res


## Pushes the whole formation down one row (the "ceiling drop" pressure).
func lower() -> void:
	top_y += GC.ROW_H
	for c in grid.keys():
		var b: Bubble = grid[c]
		var tw := b.new_tween()
		tw.tween_property(b, "position", cell_pos(c), 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	queue_redraw()


## Traces a shot's path (wall bounces included) until it hits something.
## Returns {points, cell, end, hit}.
func simulate(start: Vector2, dir: Vector2, blockers: Array = [], max_bounces: int = 8) -> Dictionary:
	var pts := PackedVector2Array([start])
	var p := start
	var d := dir.normalized()
	var left := origin_x + GC.R
	var right := origin_x + width - GC.R
	var step := 10.0
	var travelled := 0.0
	var bounces := 0
	while travelled < 4000.0 and bounces <= max_bounces:
		p += d * step
		travelled += step
		if p.x < left:
			p.x = left + (left - p.x)
			d.x = -d.x
			pts.append(Vector2(left, p.y))
			bounces += 1
		elif p.x > right:
			p.x = right - (p.x - right)
			d.x = -d.x
			pts.append(Vector2(right, p.y))
			bounces += 1
		for bl in blockers:
			if (bl as Blocker).collide(p, GC.R * 0.85) != Vector2.ZERO:
				pts.append(p)
				return {"points": pts, "cell": NO_HIT, "end": p, "hit": NO_HIT, "blocked": true}
		var h := hit_test(p)
		if h != NO_HIT:
			pts.append(p)
			return {"points": pts, "cell": snap_cell(p), "end": p, "hit": h}
	pts.append(p)
	return {"points": pts, "cell": NO_HIT, "end": p, "hit": NO_HIT}


# ---------------------------------------------------------------- animation

func drop(cells: Array) -> void:
	for c in cells:
		var b := remove(c)
		if b == null:
			continue
		b.falling = true
		b.vel = Vector2(randf_range(-140.0, 140.0), randf_range(-320.0, -120.0))
		b.z_index = 2
		falling.append(b)
	if not falling.is_empty():
		set_process(true)


func _process(delta: float) -> void:
	for i in range(falling.size() - 1, -1, -1):
		var b := falling[i]
		b.vel.y += 2400.0 * delta
		b.position += b.vel * delta
		b.rotation += delta * 4.0
		if b.position.y > kill_y:
			fell_out.emit(b.position, b.color_idx)
			b.falling = false
			b.rotation = 0.0
			release(b)
			falling.remove_at(i)
	if falling.is_empty():
		set_process(false)


func _draw() -> void:
	var field := Rect2(origin_x - 4.0, start_top - 6.0, width + 8.0, danger_y - start_top + 10.0)
	draw_rect(field, Color(1, 1, 1, 0.035))
	# the part of the field the ceiling has already pushed through
	if top_y > start_top + 1.0:
		draw_rect(Rect2(origin_x - 10.0, start_top - 16.0, width + 20.0, top_y - start_top), Color(0.09, 0.13, 0.33, 0.96))
		var y := start_top - 4.0
		while y < top_y - 16.0:
			draw_line(Vector2(origin_x - 10.0, y), Vector2(origin_x + width + 10.0, y), Color(1, 1, 1, 0.05), 2.0)
			y += 14.0
	# ceiling rail
	draw_rect(Rect2(origin_x - 10.0, top_y - 16.0, width + 20.0, 14.0), Color(0.33, 0.46, 0.95))
	draw_rect(Rect2(origin_x - 10.0, top_y - 16.0, width + 20.0, 4.0), Color(0.72, 0.82, 1.0, 0.8))
	for i in 12:
		draw_circle(Vector2(origin_x + i * width / 11.0, top_y - 9.0), 3.0, Color(0.15, 0.22, 0.5))
	# side walls
	var wall := Color(0.45, 0.6, 1.0, 0.25)
	draw_line(Vector2(origin_x - 2.0, top_y), Vector2(origin_x - 2.0, danger_y), wall, 3.0)
	draw_line(Vector2(origin_x + width + 2.0, top_y), Vector2(origin_x + width + 2.0, danger_y), wall, 3.0)
	# dashed danger line
	var x := origin_x
	while x < origin_x + width:
		draw_line(Vector2(x, danger_y), Vector2(minf(x + 14.0, origin_x + width), danger_y), Color(1, 0.35, 0.4, 0.55), 3.0)
		x += 26.0
