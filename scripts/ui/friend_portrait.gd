class_name FriendPortrait
extends Control
## A chapter's animal friend in a round season-coloured frame, drawn in code.
## caged = still trapped in its bubble cage; otherwise it bobs happily.

var animal := 0
var caged := false
var sky := Color(0.55, 0.7, 0.95)
var _t := 0.0


static func make(ch: int, is_caged: bool, d: float = 150.0) -> FriendPortrait:
	var p := FriendPortrait.new()
	p.animal = int(Story.friend(ch)["animal"])
	p.caged = is_caged
	p.sky = Story.season_of(ch)["sky"]
	p.custom_minimum_size = Vector2(d, d)
	p.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p


func _ready() -> void:
	set_process(not caged)


func _process(delta: float) -> void:
	_t += delta
	queue_redraw()


func _draw() -> void:
	var r := minf(size.x, size.y) * 0.5
	var c := size * 0.5
	draw_circle(c, r, Color(sky, 0.9))
	draw_circle(c + Vector2(0, r * 0.55), r * 0.62, Color(0.36, 0.62, 0.36, 0.9))
	var bob := 0.0 if caged else sin(_t * 3.0) * r * 0.04
	if caged:
		BubbleArt.draw_bubble(self, c, r * 0.8, -1, GC.Sp.CAGE)
		# draw_bubble paints the level's animal; repaint with this chapter's
		Story.draw_friend(self, c, r * 0.62, animal)
		Story.draw_cage(self, c, r * 0.8)
	else:
		Story.draw_friend(self, c + Vector2(0, bob), r * 0.66, animal)
