class_name Story
extends RefCounted
## The story: a bubble storm has trapped the animal friends of Thenkoodu, a
## small Tamil village, and Kayal sets out to free them through the six Tamil
## seasons. Every chapter (one world of 30 levels) frees one friend: its last
## level holds the friend in a caged bubble that must be dropped (or blasted).
## Story cards open each chapter and close it. All text is original, and the
## friends are drawn in code (draw_friend), so there are no image assets.

const LEVELS_PER_CHAPTER := 30

## Six Tamil seasons, two months each.
const SEASONS := [
	{"name": "Ilavenil", "en": "early summer", "sky": Color(0.98, 0.72, 0.42),
		"line": "Neem blossoms drift over the lanes and the mango trees are heavy with fruit."},
	{"name": "Muthuvenil", "en": "high summer", "sky": Color(1.0, 0.56, 0.30),
		"line": "The sun bakes the red earth, and the village rests in the shade of the banyan."},
	{"name": "Kaar", "en": "monsoon", "sky": Color(0.36, 0.48, 0.70),
		"line": "Dark clouds roll in from the hills and the first rain fills the temple tank."},
	{"name": "Kuthir", "en": "autumn", "sky": Color(0.55, 0.70, 0.62),
		"line": "Paddy stands tall and green, and frogs sing in every field."},
	{"name": "Munpani", "en": "early dew", "sky": Color(0.62, 0.70, 0.88),
		"line": "Morning mist hangs over the pond, and kolams bloom on every doorstep."},
	{"name": "Pinpani", "en": "late dew", "sky": Color(0.80, 0.78, 0.92),
		"line": "Cool mornings, sugarcane in the carts, and harvest pots ready for Pongal."},
]

## Animal friends. "kind" picks the drawing; colours are the fur/feather tones.
const ANIMALS := [
	{"kind": "calf", "word": "calf", "body": Color(0.93, 0.86, 0.76), "accent": Color(0.55, 0.38, 0.25)},
	{"kind": "parrot", "word": "parrot", "body": Color(0.30, 0.80, 0.35), "accent": Color(0.95, 0.30, 0.25)},
	{"kind": "peacock", "word": "peacock", "body": Color(0.15, 0.45, 0.85), "accent": Color(0.20, 0.75, 0.55)},
	{"kind": "goat", "word": "goat kid", "body": Color(0.98, 0.97, 0.95), "accent": Color(0.40, 0.33, 0.30)},
	{"kind": "squirrel", "word": "squirrel", "body": Color(0.70, 0.52, 0.36), "accent": Color(0.95, 0.88, 0.75)},
	{"kind": "kitten", "word": "kitten", "body": Color(1.0, 0.70, 0.35), "accent": Color(1.0, 0.92, 0.80)},
	{"kind": "puppy", "word": "puppy", "body": Color(0.80, 0.62, 0.42), "accent": Color(0.45, 0.30, 0.20)},
	{"kind": "elephant", "word": "baby elephant", "body": Color(0.62, 0.64, 0.72), "accent": Color(0.95, 0.70, 0.75)},
	{"kind": "hen", "word": "hen", "body": Color(0.95, 0.60, 0.30), "accent": Color(0.95, 0.20, 0.20)},
	{"kind": "rabbit", "word": "rabbit", "body": Color(0.96, 0.96, 0.98), "accent": Color(1.0, 0.65, 0.75)},
	{"kind": "tortoise", "word": "tortoise", "body": Color(0.45, 0.65, 0.35), "accent": Color(0.55, 0.42, 0.25)},
	{"kind": "myna", "word": "myna bird", "body": Color(0.30, 0.22, 0.20), "accent": Color(1.0, 0.82, 0.15)},
	{"kind": "monkey", "word": "little monkey", "body": Color(0.60, 0.45, 0.32), "accent": Color(0.95, 0.80, 0.65)},
	{"kind": "duck", "word": "duckling", "body": Color(1.0, 0.88, 0.30), "accent": Color(1.0, 0.55, 0.15)},
]

## 35 names; with 14 animals that gives 70 different friends (lcm 70).
const NAMES := ["Kutti", "Pachai", "Neela", "Malli", "Anbu", "Thangam", "Selvi", "Mani", "Chinnu",
	"Ponni", "Valli", "Muthu", "Kani", "Sevvanthi", "Arivu", "Thenmozhi", "Kili", "Poongodi",
	"Velan", "Mullai", "Kurinji", "Ilango", "Senthil", "Nila", "Thamarai", "Vaanmathi", "Ezhil",
	"Maran", "Kaviya", "Sudar", "Iniya", "Oviya", "Paari", "Yazhini", "Magizh"]

## Places around the village where the storm left a friend, one per chapter (cycled).
const PLACES := ["the banyan tree", "the paddy fields", "the temple tank", "the coconut grove",
	"the old well", "the weekly market", "the sugarcane rows", "the river ghat", "the mango orchard",
	"the potter's lane", "the jasmine garden", "the school yard", "the lotus pond", "the hill path"]


static func chapters(max_level: int) -> int:
	return ceili(max_level / float(LEVELS_PER_CHAPTER))


## 0-based chapter of a level.
static func chapter_of(level: int) -> int:
	return maxi(0, (level - 1) / LEVELS_PER_CHAPTER)


static func first_level(ch: int) -> int:
	return ch * LEVELS_PER_CHAPTER + 1


static func finale_level(ch: int) -> int:
	return (ch + 1) * LEVELS_PER_CHAPTER


static func is_finale(level: int) -> bool:
	return level % LEVELS_PER_CHAPTER == 0


static func is_chapter_start(level: int) -> bool:
	return (level - 1) % LEVELS_PER_CHAPTER == 0


static func season_of(ch: int) -> Dictionary:
	return SEASONS[ch % SEASONS.size()]


## {name, kind, word, body, accent, place, index}
static func friend(ch: int) -> Dictionary:
	var a: Dictionary = ANIMALS[ch % ANIMALS.size()]
	return {"name": NAMES[ch % NAMES.size()], "kind": a["kind"], "word": a["word"],
		"body": a["body"], "accent": a["accent"], "place": PLACES[(ch * 5 + 3) % PLACES.size()],
		"animal": ch % ANIMALS.size(), "index": ch}


static func friend_label(ch: int) -> String:
	var f := friend(ch)
	return "%s the %s" % [f["name"], f["word"]]


## Chapter title for the level map and the story book.
static func chapter_title(ch: int) -> String:
	var s := season_of(ch)
	return "%s: %s" % [str(s["name"]), friend_label(ch)]


static func prologue() -> String:
	return ("Thenkoodu is a little village of kolams, coconut palms and a temple tank. "
		+ "One evening a wild bubble storm swept over the hills, and when it passed, the village animals "
		+ "were floating away inside giant bubbles! Kayal grabbed her grandfather's old bubble launcher. "
		+ "\"I'll bring every one of them home,\" she said.")


## Card shown when a chapter starts: the season and the friend to rescue.
static func chapter_intro(ch: int) -> String:
	var s := season_of(ch)
	var f := friend(ch)
	var cycle := ch / SEASONS.size()
	# two sentences on one line: each is translated on its own
	var lead := TranslationServer.translate("%s (%s) comes to Thenkoodu." % [s["name"], s["en"]] if cycle == 0 \
		else "%s returns for year %d of the rescue." % [s["name"], cycle + 1])
	return "%s %s\n\nVillagers have spotted %s, trapped in a bubble cage near %s. Pop a path through %d levels and drop the cage to set %s free!" % [
		lead, TranslationServer.translate(s["line"]), friend_label(ch), f["place"], LEVELS_PER_CHAPTER, f["name"]]


## Card shown after the chapter's last level: the friend is home.
static func chapter_outro(ch: int, total: int) -> String:
	var f := friend(ch)
	var lines := [
		"%s tumbles out of the cage and runs straight to Kayal.",
		"With a happy squeak, %s is free and safe in the village again.",
		"The cage cracks open and %s scampers home to the courtyard.",
		"%s is free! The whole street claps and Paati makes sweet pongal.",
	]
	var t: String = (lines[ch % lines.size()] as String) % str(f["name"])
	if ch + 1 >= total:
		return t + "\n\nEvery friend is home. Thenkoodu is whole again, and the bubble storm is just a story told on the thinnai at night."
	return t + "\n\nBut the wind is shifting... someone else still needs help. %s friends rescued so far." % str(ch + 1)


# ---------------------------------------------------------------- drawing

## Draws a friend's face in simple vector shapes, centred on pos, radius r.
static func draw_friend(ci: CanvasItem, pos: Vector2, r: float, animal: int, alpha: float = 1.0) -> void:
	var a: Dictionary = ANIMALS[posmod(animal, ANIMALS.size())]
	var body: Color = a["body"]
	var acc: Color = a["accent"]
	body.a = alpha
	acc.a = alpha
	var dark := Color(0.12, 0.10, 0.12, alpha)
	var white := Color(1, 1, 1, alpha)
	var bird := false
	match str(a["kind"]):
		"calf", "goat":
			ci.draw_colored_polygon(_tri(pos + Vector2(-0.62, -0.1) * r, r * 0.36, PI * 0.85), body)
			ci.draw_colored_polygon(_tri(pos + Vector2(0.62, -0.1) * r, r * 0.36, PI * 0.15), body)
			ci.draw_line(pos + Vector2(-0.3, -0.55) * r, pos + Vector2(-0.42, -0.85) * r, acc, r * 0.12)
			ci.draw_line(pos + Vector2(0.3, -0.55) * r, pos + Vector2(0.42, -0.85) * r, acc, r * 0.12)
		"kitten", "squirrel":
			ci.draw_colored_polygon(_tri(pos + Vector2(-0.42, -0.58) * r, r * 0.34, -PI * 0.62), body)
			ci.draw_colored_polygon(_tri(pos + Vector2(0.42, -0.58) * r, r * 0.34, -PI * 0.38), body)
		"puppy":
			ci.draw_circle(pos + Vector2(-0.6, 0.0) * r, r * 0.3, acc)
			ci.draw_circle(pos + Vector2(0.6, 0.0) * r, r * 0.3, acc)
		"rabbit":
			ci.draw_rect(Rect2(pos + Vector2(-0.38, -1.05) * r, Vector2(0.22, 0.6) * r), body)
			ci.draw_rect(Rect2(pos + Vector2(0.16, -1.05) * r, Vector2(0.22, 0.6) * r), body)
			ci.draw_rect(Rect2(pos + Vector2(-0.32, -0.98) * r, Vector2(0.1, 0.45) * r), acc)
			ci.draw_rect(Rect2(pos + Vector2(0.22, -0.98) * r, Vector2(0.1, 0.45) * r), acc)
		"elephant":
			ci.draw_circle(pos + Vector2(-0.68, -0.05) * r, r * 0.42, body.darkened(0.12))
			ci.draw_circle(pos + Vector2(0.68, -0.05) * r, r * 0.42, body.darkened(0.12))
		"monkey":
			ci.draw_circle(pos + Vector2(-0.7, -0.05) * r, r * 0.22, body)
			ci.draw_circle(pos + Vector2(0.7, -0.05) * r, r * 0.22, body)
		"peacock":
			for i in 5:
				var ang := -PI * 0.5 + (i - 2) * 0.35
				var tip := pos + Vector2(0, -0.45) * r + Vector2.from_angle(ang) * r * 0.55
				ci.draw_line(pos + Vector2(0, -0.45) * r, tip, acc, r * 0.05)
				ci.draw_circle(tip, r * 0.08, Color(0.1, 0.5, 0.9, alpha))
			bird = true
		"parrot", "myna", "hen", "duck":
			bird = true
		"tortoise":
			ci.draw_circle(pos + Vector2(0, 0.25) * r, r * 0.72, acc)
	ci.draw_circle(pos, r * 0.62, body)
	match str(a["kind"]):
		"monkey", "kitten", "squirrel":
			ci.draw_circle(pos + Vector2(0, 0.18) * r, r * 0.36, acc)
		"hen":
			ci.draw_circle(pos + Vector2(0, -0.62) * r, r * 0.14, acc)
			ci.draw_circle(pos + Vector2(-0.14, -0.58) * r, r * 0.12, acc)
		"tortoise":
			ci.draw_arc(pos + Vector2(0, 0.25) * r, r * 0.6, PI * 0.1, PI * 0.9, 12, dark, r * 0.05)
	# eyes
	var ey := -0.08 if bird else -0.1
	for sx in [-1.0, 1.0]:
		var e := pos + Vector2(sx * 0.24, ey) * r
		ci.draw_circle(e, r * 0.13, white)
		ci.draw_circle(e + Vector2(0, 0.02) * r, r * 0.08, dark)
		ci.draw_circle(e + Vector2(-0.03, -0.03) * r, r * 0.03, white)
	# nose / beak / trunk / mouth
	match str(a["kind"]):
		"parrot":
			ci.draw_colored_polygon(PackedVector2Array([pos + Vector2(-0.14, 0.08) * r, pos + Vector2(0.14, 0.08) * r,
					pos + Vector2(0.0, 0.42) * r]), acc)
		"myna", "hen", "peacock":
			ci.draw_colored_polygon(PackedVector2Array([pos + Vector2(-0.12, 0.1) * r, pos + Vector2(0.12, 0.1) * r,
					pos + Vector2(0.0, 0.34) * r]), Color(1.0, 0.78, 0.15, alpha))
		"duck":
			ci.draw_rect(Rect2(pos + Vector2(-0.22, 0.1) * r, Vector2(0.44, 0.16) * r), acc)
		"elephant":
			ci.draw_line(pos + Vector2(0, 0.1) * r, pos + Vector2(0, 0.62) * r, body.darkened(0.08), r * 0.2)
			ci.draw_circle(pos + Vector2(0.02, 0.66) * r, r * 0.1, body.darkened(0.08))
		"calf", "goat":
			ci.draw_circle(pos + Vector2(0, 0.28) * r, r * 0.26, acc.lightened(0.45))
			ci.draw_circle(pos + Vector2(-0.09, 0.28) * r, r * 0.04, dark)
			ci.draw_circle(pos + Vector2(0.09, 0.28) * r, r * 0.04, dark)
		_:
			ci.draw_circle(pos + Vector2(0, 0.16) * r, r * 0.07, dark)
			ci.draw_arc(pos + Vector2(-0.07, 0.2) * r, r * 0.08, 0.0, PI, 8, dark, r * 0.03)
			ci.draw_arc(pos + Vector2(0.07, 0.2) * r, r * 0.08, 0.0, PI, 8, dark, r * 0.03)
	# rosy cheeks
	ci.draw_circle(pos + Vector2(-0.4, 0.14) * r, r * 0.08, Color(1.0, 0.5, 0.55, 0.45 * alpha))
	ci.draw_circle(pos + Vector2(0.4, 0.14) * r, r * 0.08, Color(1.0, 0.5, 0.55, 0.45 * alpha))


## Wooden cage bars over a bubble (the trapped friend shows through).
static func draw_cage(ci: CanvasItem, pos: Vector2, r: float, alpha: float = 1.0) -> void:
	var wood := Color(0.55, 0.36, 0.18, alpha)
	var light := Color(0.85, 0.62, 0.35, alpha)
	for i in 5:
		var x := (i - 2) * r * 0.36
		var h := sqrt(maxf(0.0, r * r * 0.86 - x * x))
		ci.draw_line(pos + Vector2(x, -h), pos + Vector2(x, h), wood, r * 0.09)
		ci.draw_line(pos + Vector2(x - r * 0.02, -h), pos + Vector2(x - r * 0.02, h), light, r * 0.03)
	ci.draw_arc(pos, r * 0.93, 0.0, TAU, 28, wood, r * 0.1)
	ci.draw_rect(Rect2(pos + Vector2(-0.16, 0.48) * r, Vector2(0.32, 0.26) * r), Color(0.95, 0.75, 0.2, alpha))
	ci.draw_arc(pos + Vector2(0, 0.48) * r, r * 0.11, PI, TAU, 8, Color(0.95, 0.75, 0.2, alpha), r * 0.05)


static func _tri(c: Vector2, s: float, ang: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in 3:
		pts.append(c + Vector2.from_angle(ang + i * TAU / 3.0) * s)
	return pts
