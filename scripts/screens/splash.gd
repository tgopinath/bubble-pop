extends Control
## Splash: animated logo while bubble textures and audio are prepared.

const MIN_TIME_MS := 1700


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(NavyBackground.new())
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 30)
	center.add_child(v)
	var logo := BubbleLogo.new()
	v.add_child(logo)
	var tag := UI.label("Aim. Match. Pop!", 32, UI.MUTED)
	v.add_child(tag)
	logo.modulate.a = 0.0
	tag.modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(logo, "modulate:a", 1.0, 0.5)
	tw.tween_property(tag, "modulate:a", 1.0, 0.4)
	var t0 := Time.get_ticks_msec()
	Audio.play_music("menu")
	await get_tree().process_frame
	BubbleArt.warm_up()
	while (not Audio.ready_done or Time.get_ticks_msec() - t0 < MIN_TIME_MS) and Time.get_ticks_msec() - t0 < 8000:
		await get_tree().process_frame
	Router.go("menu")


func on_back() -> void:
	pass
