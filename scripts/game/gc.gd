class_name GC
extends RefCounted
## Shared gameplay constants and hex-grid helpers.
## The board is an "offset" hex grid: odd rows are shifted right by one radius
## and hold one bubble fewer than even rows.

const R := 32.0
const D := 64.0
const COLS := 11
const ROW_H := 55.42563 # R * sqrt(3)
const HIT_DIST := 52.0 # a bit under D, so shots slip through narrow gaps
const SHOT_SPEED := 2000.0
const MOVE_BONUS := 20

enum Sp { NONE, BOMB, RAINBOW, LIGHTNING, FIRE, STONE, CAGE }

const COLORS := [
	Color(1.0, 0.30, 0.37), # ruby
	Color(1.0, 0.60, 0.12), # amber
	Color(1.0, 0.84, 0.22), # lemon
	Color(0.22, 0.84, 0.50), # mint
	Color(0.25, 0.63, 1.0), # sky
	Color(0.66, 0.42, 1.0), # violet
]
const COLOR_NAMES := ["Ruby", "Amber", "Lemon", "Mint", "Sky", "Violet"]

const EVEN_OFFS := [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(-1, -1), Vector2i(0, -1), Vector2i(-1, 1), Vector2i(0, 1)]
const ODD_OFFS := [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(1, -1), Vector2i(0, 1), Vector2i(1, 1)]


static func row_cols(r: int) -> int:
	return COLS - (r & 1)


static func valid_cell(c: Vector2i) -> bool:
	return c.y >= 0 and c.x >= 0 and c.x < row_cols(c.y)


static func neighbor_cells(c: Vector2i) -> Array[Vector2i]:
	var res: Array[Vector2i] = []
	var offs: Array = ODD_OFFS if (c.y & 1) == 1 else EVEN_OFFS
	for o in offs:
		var n: Vector2i = c + o
		if valid_cell(n):
			res.append(n)
	return res


static func color_of(idx: int) -> Color:
	if idx < 0 or idx >= COLORS.size():
		return Color(0.85, 0.87, 0.95)
	return COLORS[idx]


## Local position of a cell relative to the board's top-left corner.
static func cell_offset(c: Vector2i) -> Vector2:
	var shift := R if (c.y & 1) == 1 else 0.0
	return Vector2(R + c.x * D + shift, R + c.y * ROW_H)
