class_name Home
extends RefCounted
## Kayal's family home in Thenkoodu, knocked about by the bubble storm.
## Stars earned in levels pay for build steps: five areas of five steps each
## (25 in all), built in order within an area. Progress lives in the save
## (GameData "home"), so it works fully offline. draw() paints the whole
## scene in vector shapes, showing only what has been rebuilt.

const AREAS := [
	{"id": "house", "name": "Paati's House", "steps": [
		["Clear the fallen palm fronds", 6], ["Raise the mud-brick walls", 10], ["Lay the clay-tile roof", 16],
		["Hang the blue wooden door", 20], ["Build the thinnai porch", 24]]},
	{"id": "yard", "name": "Courtyard", "steps": [
		["Sweep and level the yard", 8], ["Draw a rice-flour kolam", 12], ["Set up the tulsi planter", 16],
		["Light the brass lamp", 20], ["Tie the swing to the beam", 24]]},
	{"id": "garden", "name": "Kitchen Garden", "steps": [
		["Dig the vegetable beds", 10], ["Plant banana saplings", 14], ["Train the jasmine creeper", 18],
		["Grow the drumstick tree", 22], ["Let the pumpkin vines run", 26]]},
	{"id": "well", "name": "Well and Pond", "steps": [
		["Rebuild the well wall", 12], ["Fit the pulley and pot", 16], ["Dig the lotus pond", 20],
		["Place the stepping stones", 24], ["Carve a stone bench", 28]]},
	{"id": "shed", "name": "Cattle Shed", "steps": [
		["Put up the bamboo frame", 12], ["Thatch the palm roof", 18], ["Stack fresh hay", 22],
		["Fill the water trough", 26], ["Hang bells and marigolds", 30]]},
]


static func step_count() -> int:
	var n := 0
	for a in AREAS:
		n += (a["steps"] as Array).size()
	return n


static func area(id: String) -> Dictionary:
	for a in AREAS:
		if str(a["id"]) == id:
			return a
	return {}


## Stars spent for `built` steps of an area.
static func cost_of(id: String, built: int) -> int:
	var a := area(id)
	var t := 0
	if a.is_empty():
		return 0
	var steps: Array = a["steps"]
	for i in mini(built, steps.size()):
		t += int(steps[i][1])
	return t


static func total_cost() -> int:
	var t := 0
	for a in AREAS:
		t += cost_of(str(a["id"]), 99)
	return t


# ---------------------------------------------------------------- drawing

## Paints the home inside rect. built: {area id: steps built}.
static func draw(ci: CanvasItem, rect: Rect2, built: Dictionary, t: float = 0.0) -> void:
	var o := rect.position
	var w := rect.size.x
	var h := rect.size.y
	var P := func(x: float, y: float) -> Vector2: return o + Vector2(x * w, y * h)
	var total := 0
	for k in built.keys():
		total += int(built[k])
	# sky brightens as the village heals
	var heal := clampf(total / float(step_count()), 0.0, 1.0)
	ci.draw_rect(Rect2(o, Vector2(w, h * 0.55)), Color(0.35, 0.45, 0.70).lerp(Color(0.55, 0.80, 0.98), heal))
	ci.draw_circle(P.call(0.84, 0.12), w * 0.06, Color(1.0, 0.88, 0.45, 0.4 + heal * 0.6))
	# distant hills and ground
	ci.draw_colored_polygon(PackedVector2Array([P.call(0, 0.55), P.call(0.2, 0.36), P.call(0.45, 0.55)]), Color(0.36, 0.55, 0.42))
	ci.draw_colored_polygon(PackedVector2Array([P.call(0.3, 0.55), P.call(0.62, 0.32), P.call(1.0, 0.55)]), Color(0.30, 0.50, 0.40))
	ci.draw_rect(Rect2(P.call(0, 0.55), Vector2(w, h * 0.45)), Color(0.62, 0.42, 0.28).lerp(Color(0.48, 0.66, 0.34), heal * 0.7))

	_house(ci, P, w, h, int(built.get("house", 0)))
	_yard(ci, P, w, h, int(built.get("yard", 0)), t)
	_garden(ci, P, w, h, int(built.get("garden", 0)))
	_well(ci, P, w, h, int(built.get("well", 0)))
	_shed(ci, P, w, h, int(built.get("shed", 0)))


static func _house(ci: CanvasItem, P: Callable, w: float, h: float, n: int) -> void:
	if n < 1:
		for i in 4: # storm debris
			ci.draw_line(P.call(0.3 + i * 0.05, 0.6), P.call(0.36 + i * 0.05, 0.53), Color(0.45, 0.55, 0.25), h * 0.012)
		return
	if n >= 2:
		ci.draw_rect(Rect2(P.call(0.28, 0.42), Vector2(w * 0.3, h * 0.18)), Color(0.86, 0.62, 0.42))
		ci.draw_rect(Rect2(P.call(0.28, 0.42), Vector2(w * 0.3, h * 0.02)), Color(0.75, 0.5, 0.32))
	if n >= 3:
		ci.draw_colored_polygon(PackedVector2Array([P.call(0.25, 0.43), P.call(0.43, 0.3), P.call(0.61, 0.43)]), Color(0.78, 0.30, 0.20))
		for i in 4:
			ci.draw_line(P.call(0.29 + i * 0.07, 0.42), P.call(0.33 + i * 0.05, 0.35), Color(0.6, 0.22, 0.15), h * 0.004)
	if n >= 4:
		ci.draw_rect(Rect2(P.call(0.405, 0.49), Vector2(w * 0.05, h * 0.11)), Color(0.20, 0.45, 0.85))
		ci.draw_circle(P.call(0.445, 0.55), h * 0.005, Color(1, 0.85, 0.3))
	if n >= 5:
		ci.draw_rect(Rect2(P.call(0.26, 0.585), Vector2(w * 0.34, h * 0.03)), Color(0.93, 0.90, 0.82))
		ci.draw_rect(Rect2(P.call(0.29, 0.55), Vector2(w * 0.015, h * 0.04)), Color(0.55, 0.35, 0.2))
		ci.draw_rect(Rect2(P.call(0.555, 0.55), Vector2(w * 0.015, h * 0.04)), Color(0.55, 0.35, 0.2))


static func _yard(ci: CanvasItem, P: Callable, w: float, h: float, n: int, t: float) -> void:
	if n >= 1:
		ci.draw_rect(Rect2(P.call(0.22, 0.63), Vector2(w * 0.42, h * 0.14)), Color(0.80, 0.66, 0.48))
	if n >= 2:
		var c: Vector2 = P.call(0.43, 0.7)
		for i in 8:
			var a := i * TAU / 8.0
			ci.draw_circle(c + Vector2.from_angle(a) * h * 0.035, h * 0.008, Color(1, 1, 1, 0.95))
		ci.draw_arc(c, h * 0.022, 0.0, TAU, 16, Color(1, 1, 1, 0.95), h * 0.004)
		ci.draw_circle(c, h * 0.006, Color(1.0, 0.3, 0.4))
	if n >= 3:
		ci.draw_rect(Rect2(P.call(0.255, 0.66), Vector2(w * 0.04, h * 0.05)), Color(0.85, 0.40, 0.25))
		ci.draw_circle(P.call(0.275, 0.65), h * 0.022, Color(0.25, 0.62, 0.3))
	if n >= 4:
		ci.draw_rect(Rect2(P.call(0.595, 0.66), Vector2(w * 0.012, h * 0.05)), Color(0.85, 0.68, 0.25))
		var fl := 1.0 + sin(t * 6.0) * 0.15
		ci.draw_circle(P.call(0.601, 0.652), h * 0.01 * fl, Color(1.0, 0.65, 0.15))
	if n >= 5:
		ci.draw_line(P.call(0.5, 0.42), P.call(0.5, 0.5), Color(0.5, 0.35, 0.2), h * 0.003)
		ci.draw_line(P.call(0.54, 0.42), P.call(0.54, 0.5), Color(0.5, 0.35, 0.2), h * 0.003)
		ci.draw_rect(Rect2(P.call(0.495, 0.5), Vector2(w * 0.05, h * 0.008)), Color(0.6, 0.4, 0.2))


static func _garden(ci: CanvasItem, P: Callable, w: float, h: float, n: int) -> void:
	if n >= 1:
		for i in 3:
			ci.draw_rect(Rect2(P.call(0.04 + i * 0.065, 0.82), Vector2(w * 0.05, h * 0.1)), Color(0.42, 0.28, 0.18))
	if n >= 2:
		for i in 2:
			var b: Vector2 = P.call(0.07 + i * 0.1, 0.6)
			ci.draw_line(b, b + Vector2(0, -h * 0.1), Color(0.45, 0.6, 0.25), h * 0.008)
			ci.draw_colored_polygon(PackedVector2Array([b + Vector2(0, -h * 0.1), b + Vector2(-w * 0.05, -h * 0.06), b + Vector2(0, -h * 0.07)]), Color(0.3, 0.7, 0.3))
			ci.draw_colored_polygon(PackedVector2Array([b + Vector2(0, -h * 0.1), b + Vector2(w * 0.05, -h * 0.07), b + Vector2(0, -h * 0.07)]), Color(0.25, 0.62, 0.28))
	if n >= 3:
		for i in 6:
			ci.draw_circle(P.call(0.05 + i * 0.035, 0.81), h * 0.007, Color(1, 1, 1))
	if n >= 4:
		ci.draw_line(P.call(0.02, 0.62), P.call(0.02, 0.46), Color(0.5, 0.38, 0.25), h * 0.01)
		ci.draw_circle(P.call(0.02, 0.45), h * 0.045, Color(0.35, 0.65, 0.35))
	if n >= 5:
		for i in 3:
			ci.draw_circle(P.call(0.07 + i * 0.07, 0.95), h * 0.02, Color(1.0, 0.6, 0.15))


static func _well(ci: CanvasItem, P: Callable, w: float, h: float, n: int) -> void:
	if n >= 1:
		ci.draw_rect(Rect2(P.call(0.70, 0.62), Vector2(w * 0.1, h * 0.06)), Color(0.65, 0.65, 0.68))
		ci.draw_rect(Rect2(P.call(0.70, 0.62), Vector2(w * 0.1, h * 0.012)), Color(0.8, 0.8, 0.82))
	if n >= 2:
		ci.draw_line(P.call(0.71, 0.62), P.call(0.71, 0.55), Color(0.45, 0.3, 0.2), h * 0.006)
		ci.draw_line(P.call(0.79, 0.62), P.call(0.79, 0.55), Color(0.45, 0.3, 0.2), h * 0.006)
		ci.draw_line(P.call(0.705, 0.55), P.call(0.795, 0.55), Color(0.45, 0.3, 0.2), h * 0.006)
		ci.draw_circle(P.call(0.75, 0.59), h * 0.012, Color(0.85, 0.5, 0.25))
	if n >= 3:
		var c: Vector2 = P.call(0.78, 0.84)
		ci.draw_circle(c, h * 0.07, Color(0.30, 0.55, 0.85))
		ci.draw_circle(c + Vector2(-w * 0.03, 0), h * 0.012, Color(1.0, 0.6, 0.75))
		ci.draw_circle(c + Vector2(w * 0.03, h * 0.02), h * 0.012, Color(1.0, 0.6, 0.75))
	if n >= 4:
		for i in 4:
			ci.draw_circle(P.call(0.62 + i * 0.03, 0.78 + i * 0.03), h * 0.01, Color(0.7, 0.7, 0.72))
	if n >= 5:
		ci.draw_rect(Rect2(P.call(0.88, 0.75), Vector2(w * 0.09, h * 0.015)), Color(0.6, 0.6, 0.63))
		ci.draw_rect(Rect2(P.call(0.89, 0.765), Vector2(w * 0.01, h * 0.02)), Color(0.5, 0.5, 0.53))
		ci.draw_rect(Rect2(P.call(0.95, 0.765), Vector2(w * 0.01, h * 0.02)), Color(0.5, 0.5, 0.53))


static func _shed(ci: CanvasItem, P: Callable, w: float, h: float, n: int) -> void:
	if n >= 1:
		for x in [0.82, 0.97]:
			ci.draw_line(P.call(x, 0.6), P.call(x, 0.44), Color(0.75, 0.68, 0.35), h * 0.007)
		ci.draw_line(P.call(0.81, 0.45), P.call(0.98, 0.45), Color(0.75, 0.68, 0.35), h * 0.007)
	if n >= 2:
		ci.draw_colored_polygon(PackedVector2Array([P.call(0.79, 0.46), P.call(0.895, 0.38), P.call(1.0, 0.46)]), Color(0.80, 0.68, 0.38))
	if n >= 3:
		ci.draw_circle(P.call(0.86, 0.58), h * 0.03, Color(0.95, 0.82, 0.38))
	if n >= 4:
		ci.draw_rect(Rect2(P.call(0.9, 0.575), Vector2(w * 0.06, h * 0.025)), Color(0.55, 0.55, 0.6))
		ci.draw_rect(Rect2(P.call(0.905, 0.578), Vector2(w * 0.05, h * 0.008)), Color(0.4, 0.65, 0.95))
	if n >= 5:
		for i in 5:
			ci.draw_circle(P.call(0.83 + i * 0.03, 0.465), h * 0.008, Color(1.0, 0.6, 0.1))
		ci.draw_circle(P.call(0.895, 0.5), h * 0.01, Color(0.95, 0.8, 0.3))
