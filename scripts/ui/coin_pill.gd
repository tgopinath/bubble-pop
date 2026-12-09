class_name CoinPill
extends PanelContainer
## Live coin balance. Signal connections are to a method, so they are
## dropped automatically when the pill is freed.

var _lbl: Label


func _ready() -> void:
	add_theme_stylebox_override("panel", UI.pill_style(Color(0, 0, 0, 0.32)))
	size_flags_horizontal = Control.SIZE_SHRINK_END
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	add_child(h)
	h.add_child(Icon.make("coin", 40))
	_lbl = UI.label(str(GameData.coins()), 30, UI.GOLD)
	h.add_child(_lbl)
	GameData.coins_changed.connect(_on_coins)


func _on_coins(v: int) -> void:
	_lbl.text = str(v)
	pivot_offset = size * 0.5
	var tw := create_tween()
	tw.tween_property(self, "scale", Vector2(1.12, 1.12), 0.08)
	tw.tween_property(self, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
