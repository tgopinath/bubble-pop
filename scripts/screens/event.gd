extends Control
## Weekly event: five levels picked for this week with a seasonal name.
## Win all five before Sunday ends to open the event chest. Works offline.

var _list: VBoxContainer
var _claim: AnimButton
var _info: Label


func _ready() -> void:
	var v := UI.screen(self)
	var st := GameData.event_status()
	var bar := UI.top_bar(str(st["season"]), _back)
	bar.add_child(CoinPill.new())
	v.add_child(bar)
	v.add_child(UI.wrap_label("This week's event: win these five levels before Sunday ends to open the event chest. New levels every Monday.", 26, UI.MUTED, 600.0))
	_info = UI.label("", 28, UI.GOLD)
	v.add_child(_info)
	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", 12)
	v.add_child(_list)
	v.add_child(UI.expand())
	v.add_child(UI.label("Chest: %s" % str(GameData.EVENT_REWARD["label"]), 26, UI.MUTED))
	_claim = UI.button("Open Chest", UI.GREEN, Vector2(0, 104), 40, "gift")
	_claim.pressed.connect(_on_claim)
	v.add_child(_claim)
	_refresh()


func _refresh() -> void:
	for ch in _list.get_children():
		ch.queue_free()
	var st := GameData.event_status()
	var done: Array = st["done"]
	var left := int(st["days_left"])
	_info.text = "%d of %d won  ·  %d day%s left" % [done.size(), (st["levels"] as Array).size(), left, "" if left == 1 else "s"]
	for lv in st["levels"]:
		_list.add_child(_row(int(lv), done.has(lv)))
	_claim.disabled = not bool(st["complete"]) or bool(st["claimed"])
	_claim.pulse = not _claim.disabled
	if bool(st["claimed"]):
		_claim.text = "Chest opened"
	elif bool(st["complete"]):
		_claim.text = "Open Chest"
	else:
		_claim.text = "Win all five"


func _row(lv: int, won: bool) -> PanelContainer:
	var card := UI.card(Color(0.12, 0.32, 0.26, 0.95) if won else UI.CARD, 22, 14)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 14)
	card.add_child(h)
	h.add_child(Icon.make("check" if won else "star", 56, UI.GREEN if won else UI.GOLD))
	var t := VBoxContainer.new()
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t.add_child(UI.label("Level %d" % lv, 30, UI.TEXT, HORIZONTAL_ALIGNMENT_LEFT))
	t.add_child(UI.label("Won this week" if won else LevelGen.objective_text(LevelGen.generate(lv)), 22, UI.MUTED, HORIZONTAL_ALIGNMENT_LEFT))
	h.add_child(t)
	var b := UI.button("Replay" if won else "Play", UI.BLUE if won else UI.GREEN, Vector2(150, 76), 28)
	b.pressed.connect(func() -> void:
		GameData.current_level = lv
		Router.go("game"))
	h.add_child(b)
	return card


func _on_claim() -> void:
	var reward := GameData.claim_event()
	if reward.is_empty():
		return
	Audio.play("coin")
	Router.toast("Event chest: %s" % str(reward["label"]))
	_refresh()


func _back() -> void:
	Router.back_from_secondary()


func on_back() -> void:
	_back()
