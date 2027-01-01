extends Control
## Shop: buy power bubbles with coins, and coin packs / bundles with real
## money through Google Play (see autoload/billing.gd). No ads anywhere.

const KINDS := ["bomb", "rainbow", "lightning", "fire"]
const BUNDLE_PRICE := 520 # 1 of each, saves 110

var _owned := {}
var _iap_box: VBoxContainer
var _price_btns := {}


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
	if Billing.available():
		_iap_box = VBoxContainer.new()
		_iap_box.add_theme_constant_override("separation", 14)
		list.add_child(_iap_box)
		_build_iap()
		Billing.products_changed.connect(_refresh_prices)
		Billing.purchase_finished.connect(_on_purchase)
	GameData.boosters_changed.connect(_refresh)
	_refresh()


# ---------------------------------------------------------------- real-money items

func _build_iap() -> void:
	for c in _iap_box.get_children():
		c.queue_free()
	_price_btns.clear()
	_iap_box.add_child(UI.vspace(6))
	_iap_box.add_child(UI.label("COINS & PACKS", 22, UI.MUTED, HORIZONTAL_ALIGNMENT_LEFT))
	if Billing.is_test():
		var note := UI.card(Color(0.45, 0.3, 0.05, 0.6), 20, 14)
		note.add_child(UI.wrap_label("Test store: purchases here are simulated and no real money is charged. Real prices come from Google Play in the store build.", 20, UI.GOLD, 560.0))
		_iap_box.add_child(note)
	for id in Billing.shop_products():
		_iap_box.add_child(_iap_row(id))
	var restore := Button.new()
	restore.flat = true
	restore.focus_mode = Control.FOCUS_NONE
	restore.text = "Restore purchases"
	restore.add_theme_font_size_override("font_size", 22)
	restore.add_theme_color_override("font_color", UI.MUTED)
	restore.pressed.connect(func() -> void:
		Billing.restore()
		Router.toast("Checking the store for your purchases…"))
	_iap_box.add_child(restore)


func _iap_row(id: String) -> PanelContainer:
	var prod: Dictionary = Billing.PRODUCTS[id]
	var card := UI.card(UI.CARD, 26, 18)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 16)
	card.add_child(h)
	h.add_child(Icon.make(str(prod["icon"]), 80))
	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 2)
	var title_row := HFlowContainer.new()   # a long translated title sends the tag to the next line
	title_row.add_theme_constant_override("h_separation", 10)
	title_row.add_child(UI.label(str(prod["title"]), 30, UI.TEXT, HORIZONTAL_ALIGNMENT_LEFT))
	if str(prod["tag"]) != "":
		var tag := PanelContainer.new()
		tag.add_theme_stylebox_override("panel", UI.pill_style(UI.PINK))
		tag.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		tag.add_child(UI.label(str(prod["tag"]), 18, Color.WHITE))
		title_row.add_child(tag)
	vb.add_child(title_row)
	var d := UI.label(str(prod["desc"]), 20, UI.MUTED, HORIZONTAL_ALIGNMENT_LEFT)
	d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	d.custom_minimum_size.x = 250
	vb.add_child(d)
	h.add_child(vb)
	var b := UI.button(Billing.price_text(id), UI.GREEN, Vector2(168, 80), 28)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.pressed.connect(func() -> void: Billing.buy(id))
	h.add_child(b)
	_price_btns[id] = b
	return card


func _refresh_prices() -> void:
	for id in _price_btns.keys():
		(_price_btns[id] as Button).text = Billing.price_text(id)


func _on_purchase(id: String, result: String, message: String) -> void:
	var title := str(Billing.PRODUCTS[id]["title"]) if Billing.PRODUCTS.has(id) else "Purchase"
	match result:
		"ok":
			Audio.play("coin")
			var m := Modal.open(self, "Thank You!")
			var ic := Icon.make(str(Billing.PRODUCTS[id]["icon"]), 110)
			ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			m.box.add_child(ic)
			m.add_text(message, 28, UI.TEXT)
			m.add_button("Great!", UI.GREEN, m.close, "check")
			if bool(Billing.PRODUCTS[id]["one_time"]):
				_build_iap() # one-time packs leave the list once owned
		"pending":
			var m2 := Modal.open(self, "Payment Pending")
			m2.add_text(message, 26, UI.MUTED)
			m2.add_button("OK", UI.GREY, m2.close)
		_:
			Router.toast(message if message != "" else "%s: purchase not completed" % title)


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
