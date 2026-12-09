extends Control
## Daily rewards: 7-day streak calendar; missing a day restarts the streak.

var _grid: GridContainer
var _info: Label
var _claim: AnimButton
var _acc := 0.0


func _ready() -> void:
	var v := UI.screen(self)
	var bar := UI.top_bar("Daily Rewards", _back)
	bar.add_child(CoinPill.new())
	v.add_child(bar)
	v.add_child(UI.wrap_label("Come back every day to grow your streak. Miss a day and it starts again.", 26, UI.MUTED, 600.0))
	_grid = GridContainer.new()
	_grid.columns = 4
	_grid.add_theme_constant_override("h_separation", 12)
	_grid.add_theme_constant_override("v_separation", 12)
	_grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(_grid)
	v.add_child(UI.expand())
	_info = UI.label("", 28, UI.TEXT)
	v.add_child(_info)
	_claim = UI.button("Claim", UI.GREEN, Vector2(0, 104), 40, "gift")
	_claim.pulse = true
	_claim.pressed.connect(_on_claim)
	v.add_child(_claim)
	_refresh()


func _refresh() -> void:
	for ch in _grid.get_children():
		ch.queue_free()
	var st := GameData.daily_status()
	var idx := int(st["index"])
	var can := bool(st["can_claim"])
	for i in 7:
		var claimed := i < idx or (i == idx and not can)
		var today := i == idx and can
		_grid.add_child(_card(i, claimed, today))
	_claim.disabled = not can
	_claim.text = "Claim Day %d" % (idx + 1) if can else "Claimed today"
	_update_info()


func _card(i: int, claimed: bool, today: bool) -> PanelContainer:
	var reward: Dictionary = GameData.DAILY_REWARDS[i]
	var col := UI.CARD
	if today:
		col = Color(0.35, 0.25, 0.6, 1.0)
	elif claimed:
		col = Color(0.12, 0.32, 0.26, 0.95)
	var card := UI.card(col, 22, 12)
	if today:
		var sb: StyleBoxFlat = card.get_theme_stylebox("panel")
		sb.border_width_left = 4
		sb.border_width_right = 4
		sb.border_width_top = 4
		sb.border_width_bottom = 4
		sb.border_color = UI.GOLD
	card.custom_minimum_size = Vector2(150, 190)
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 6)
	card.add_child(v)
	v.add_child(UI.label("Day %d" % (i + 1), 24, UI.GOLD if today else UI.MUTED))
	var ic := Icon.make("check" if claimed else str(reward["icon"]), 70, UI.GREEN)
	ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(ic)
	v.add_child(UI.label(str(reward["label"]), 22, UI.TEXT))
	if not claimed and not today:
		card.modulate = Color(1, 1, 1, 0.65)
	return card


func _on_claim() -> void:
	var reward := GameData.claim_daily()
	if reward.is_empty():
		return
	Audio.play("coin")
	Router.toast("Collected: %s" % str(reward["label"]))
	_refresh()


func _process(delta: float) -> void:
	_acc += delta
	if _acc >= 1.0:
		_acc = 0.0
		_update_info()


func _update_info() -> void:
	var st := GameData.daily_status()
	if bool(st["can_claim"]):
		_info.text = "Streak: %d day%s" % [int(st["streak"]), "" if int(st["streak"]) == 1 else "s"]
	else:
		var now := Time.get_datetime_dict_from_system()
		var left := 86400 - (int(now["hour"]) * 3600 + int(now["minute"]) * 60 + int(now["second"]))
		_info.text = "Next reward in %02d:%02d:%02d" % [left / 3600, (left % 3600) / 60, left % 60]


func _back() -> void:
	Router.back_from_secondary()


func on_back() -> void:
	_back()
