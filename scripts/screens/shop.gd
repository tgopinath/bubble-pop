extends Control
## Shop: buy power bubbles with coins. (Real-money items arrive with the
## billing integration in Phase 8.)

const KINDS := ["bomb", "rainbow", "lightning", "fire"]
const BUNDLE_PRICE := 520 # 1 of each, saves 110

var _owned := {}


func _ready() -> void:
	var v := UI.screen(self)
	var bar := UI.top_bar("Shop", _back)
	bar.add_child(CoinPill.new())
	v.add_child(bar)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 14)
	scroll.add_child(list)

	list.add_child(UI.label("POWER BUBBLES", 22, UI.MUTED, HORIZONTAL_ALIGNMENT_LEFT))
	for kind in KINDS:
		var price: int = GameData.BOOSTER_PRICES[kind]
		list.add_child(_row(kind, GameData.BOOSTER_NAMES[kind], GameData.BOOSTER_DESC[kind], price, func() -> void: _buy(kind, price)))
	list.add_child(UI.label("BUNDLE", 22, UI.MUTED, HORIZONTAL_ALIGNMENT_LEFT))
	list.add_child(_row("gift", "Power Pack", "One of each power bubble. Save 110 coins.", BUNDLE_PRICE, _buy_bundle))
	list.add_child(UI.wrap_label("Earn coins by completing levels, claiming daily rewards and unlocking achievements.", 22, UI.MUTED, 600.0))
	GameData.boosters_changed.connect(_refresh)
	_refresh()


func _row(icon: String, title: String, desc: String, price: int, cb: Callable) -> PanelContainer:
	var card := UI.card(UI.CARD, 26, 18)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 16)
	card.add_child(h)
	h.add_child(Icon.make(icon, 80))
	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 2)
	vb.add_child(UI.label(title, 30, UI.TEXT, HORIZONTAL_ALIGNMENT_LEFT))
	var d := UI.label(desc, 20, UI.MUTED, HORIZONTAL_ALIGNMENT_LEFT)
	d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	d.custom_minimum_size.x = 250
	vb.add_child(d)
	if KINDS.has(icon):
		var owned := UI.label("", 22, UI.GOLD, HORIZONTAL_ALIGNMENT_LEFT)
		vb.add_child(owned)
		_owned[icon] = owned
	h.add_child(vb)
	var b := UI.button(str(price), UI.AMBER, Vector2(168, 80), 28, "coin")
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.pressed.connect(cb)
	h.add_child(b)
	return card


func _refresh() -> void:
	for kind in _owned.keys():
		(_owned[kind] as Label).text = "You have %d" % GameData.booster_count(kind)


func _buy(kind: String, price: int) -> void:
	if not GameData.spend_coins(price):
		_not_enough(price)
		return
	GameData.add_booster(kind, 1)
	Audio.play("coin")
	Router.toast("+1 %s" % GameData.BOOSTER_NAMES[kind].trim_suffix("s"))


func _buy_bundle() -> void:
	if not GameData.spend_coins(BUNDLE_PRICE):
		_not_enough(BUNDLE_PRICE)
		return
	for kind in KINDS:
		GameData.add_booster(kind, 1)
	Audio.play("coin")
	Router.toast("Power Pack added!")


func _not_enough(price: int) -> void:
	var m := Modal.open(self, "Not Enough Coins")
	m.add_text("You need %d more coins." % (price - GameData.coins()), 28, UI.MUTED)
	m.add_button("Get Daily Reward", UI.PINK, func() -> void: Router.go("daily"), "gift")
	m.add_button("OK", UI.GREY, m.close)


func _back() -> void:
	Router.back_from_secondary()


func on_back() -> void:
	_back()
