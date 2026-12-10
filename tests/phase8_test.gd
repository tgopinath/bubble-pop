extends TestBase
## Phase 8: in-app purchases (no ads). Test-store purchases of every kind,
## grant-once by purchase token, one-time packs, pending payments and their
## later delivery, cancel/fail/offline, restore after reinstall, persistence,
## the shop UI, a release build without the plugin, and the real Google Play
## code paths driven through a fake BillingClient.
## Run:  godot --headless --path . res://tests/phase8_test.tscn

var results: Array = []


func _ready() -> void:
	await detach_from_scene()
	Billing.purchase_finished.connect(func(id: String, r: String, m: String) -> void: results.append([id, r, m]))
	_catalogue()
	await _consumables()
	await _one_time_pack()
	await _no_double_grant()
	await _cancel_fail_offline()
	await _pending()
	_restore_after_reinstall()
	_save_rules()
	await _shop_ui()
	await _release_without_plugin()
	await _play_backend()
	finish()


func _last() -> Array:
	return results.back() if not results.is_empty() else ["", "", ""]


func _buy(id: String) -> void:
	Billing.buy(id)
	await frames(3)


func _catalogue() -> void:
	ok(Billing.mode == Billing.Mode.TEST and Billing.available(), "debug builds without the plugin use the labelled test store")
	ok(Billing.shop_products().size() == 5 and Billing.price_text("coins_small") == "$0.99", "5 products listed with prices")
	var no_ads := true
	for id in Billing.PRODUCTS.keys():
		if str(id).contains("ad"):
			no_ads = false
	ok(no_ads, "no Remove Ads product (the game has no ads)")


func _consumables() -> void:
	var c := GameData.coins()
	await _buy("coins_small")
	ok(GameData.coins() == c + 1500 and _last()[1] == "ok", "Pile of Coins adds 1,500 coins")
	ok(str(_last()[2]).contains("1,500"), "the thank-you message names what was added")
	await _buy("coins_medium")
	await _buy("coins_large")
	ok(GameData.coins() == c + 1500 + 4500 + 12000, "Bag and Chest add 4,500 and 12,000")
	var b := GameData.booster_count("lightning")
	await _buy("power_box")
	ok(GameData.booster_count("lightning") == b + 5, "Power Box adds 5 of every power bubble")
	ok((GameData.data["iap"]["granted"] as Array).size() == 4, "each purchase token is recorded")
	var coins := GameData.coins()
	GameData.load_game()
	ok(GameData.coins() == coins and (GameData.data["iap"]["granted"] as Array).size() == 4,
			"purchases are saved to disk straight away")


func _one_time_pack() -> void:
	var c := GameData.coins()
	await _buy("starter_pack")
	ok(GameData.coins() == c + 3000 and GameData.iap_owns("starter_pack"), "Starter Pack grants 3,000 coins and is owned")
	ok(not Billing.shop_products().has("starter_pack"), "an owned one-time pack leaves the shop")
	await _buy("starter_pack")
	ok(_last()[1] == "owned" and GameData.coins() == c + 3000, "buying it again is refused, nothing granted")


func _no_double_grant() -> void:
	var token: String = GameData.data["iap"]["granted"][0]
	var c := GameData.coins()
	Billing.test_redeliver({"purchase_token": token, "product_ids": PackedStringArray(["coins_small"]), "purchase_state": 1})
	await frames(2)
	ok(GameData.coins() == c, "a purchase delivered again (same token) is never granted twice")
	# two taps before the store answers: only one flow opens
	var n := results.size()
	Billing.buy("coins_small")
	Billing.buy("coins_small")
	await frames(3)
	ok(results.size() == n + 1 and GameData.coins() == c + 1500, "a double tap opens only one purchase")


func _cancel_fail_offline() -> void:
	var c := GameData.coins()
	for outcome in ["cancelled", "failed", "offline"]:
		Billing.test_next_outcome = outcome
		await _buy("coins_large")
	ok(GameData.coins() == c, "cancelled, failed and offline purchases grant nothing")
	ok(results[-3][1] == "cancelled" and results[-2][1] == "failed" and str(results[-1][2]).contains("connection"),
			"each gets a clear message (offline mentions the connection)")
	ok(Billing.busy_id == "", "the shop is usable again afterwards")


func _pending() -> void:
	var c := GameData.coins()
	Billing.test_next_outcome = "pending"
	await _buy("coins_medium")
	ok(_last()[1] == "pending" and GameData.coins() == c, "a pending payment grants nothing yet and says so")
	Billing.restore() # app comes back to the front after the payment clears
	await frames(2)
	ok(GameData.coins() == c + 4500, "once the payment clears, the coins arrive on the next store check")
	Billing.restore()
	await frames(2)
	ok(GameData.coins() == c + 4500, "and only once")


func _restore_after_reinstall() -> void:
	# fresh install: no local record, but the store still has the acknowledged pack
	var keep: Dictionary = GameData.data["iap"].duplicate(true)
	GameData.data["iap"] = {"granted": [], "owned": []}
	var c := GameData.coins()
	Billing.test_redeliver({"purchase_token": "tok-old-install", "product_ids": PackedStringArray(["starter_pack"]),
			"purchase_state": 1, "is_acknowledged": true})
	ok(GameData.iap_owns("starter_pack") and GameData.coins() == c,
			"restoring an old one-time purchase marks it owned without granting it again")
	GameData.data["iap"] = keep


func _save_rules() -> void:
	GameData.reset_progress()
	ok(GameData.iap_owns("starter_pack") and GameData.coins() == 300, "Reset Progress keeps purchases but resets coins")
	GameData.data["iap"] = {"granted": ["ok", 5, "", null], "owned": "junk"}
	GameData._sanitize()
	ok(GameData.data["iap"]["granted"] == ["ok"] and GameData.data["iap"]["owned"] == [], "purchase records are validated on load")
	GameData.data["iap"] = {"granted": [], "owned": []}
	GameData.save_game()


func _price_buttons(scene: Node) -> Array:
	var out: Array = []
	for b in scene.find_children("*", "Button", true, false):
		if (b as Button).text.begins_with("$"):
			out.append(b)
	return out


func _shop_ui() -> void:
	var shop: Node = await goto("shop")
	var btns := _price_buttons(shop)
	ok(btns.size() == 5, "the shop shows 5 real-money items")
	var labels := shop.find_children("*", "Label", true, false).map(func(l: Label) -> String: return l.text)
	ok(labels.any(func(t: String) -> bool: return t.contains("no real money")), "the test store is clearly labelled")
	var c := GameData.coins()
	(btns[0] as Button).pressed.emit() # Starter Pack
	await frames(4)
	ok(GameData.coins() == c + 3000 and Router.modal_stack.size() == 1, "tapping a price buys it and shows Thank You")
	Router.handle_back()
	await frames(6)
	ok(_price_buttons(shop).size() == 4, "the owned Starter Pack disappears from the list")


func _release_without_plugin() -> void:
	Billing.mode = Billing.Mode.NONE
	var shop: Node = await goto("shop")
	ok(_price_buttons(shop).is_empty(), "a release build without the store plugin hides real-money items (no dead buttons)")
	Billing.mode = Billing.Mode.TEST


func _play_backend() -> void:
	var src := GDScript.new()
	src.source_code = """extends RefCounted
var calls := []
func start_connection(): calls.append(["start"])
func query_product_details(l, t): calls.append(["details", t])
func query_purchases(t): calls.append(["query", t])
func purchase(id): calls.append(["purchase", id]); return {"response_code": 0}
func consume_purchase(t): calls.append(["consume", t])
func acknowledge_purchase(t): calls.append(["ack", t])
"""
	src.reload()
	var fake: Object = src.new()
	var keep_prices: Dictionary = Billing.prices.duplicate()
	Billing.mode = Billing.Mode.PLAY
	Billing._client = fake
	Billing.prices = {}
	Billing._on_connected()
	ok(fake.calls.has(["query", Billing._inapp]) and fake.calls.any(func(x: Array) -> bool: return x[0] == "details"),
			"on connect it loads prices and checks for undelivered purchases")
	Billing._on_product_details({"response_code": 0, "product_details": [
		{"product_id": "coins_small", "one_time_purchase_offer_details": {"formatted_price": "₹89.00"}},
		{"product_id": "power_box", "offers": [{"formatted_price": "₹179.00"}]},
	]})
	ok(Billing.price_text("coins_small") == "₹89.00" and Billing.price_text("power_box") == "₹179.00",
			"localised store prices replace the placeholders")
	var c := GameData.coins()
	Billing.buy("coins_small")
	ok(fake.calls.has(["purchase", "coins_small"]), "Buy opens the Google Play purchase sheet")
	Billing._on_purchase_updated({"response_code": 0, "purchases": [
		{"purchase_token": "gp-1", "product_ids": PackedStringArray(["coins_small"]), "purchase_state": Billing._st_purchased, "is_acknowledged": false}]})
	ok(GameData.coins() == c + 1500 and fake.calls.has(["consume", "gp-1"]), "a completed purchase is granted, then consumed")
	Billing.buy("coins_large")
	ok(Billing.prices.has("coins_large") == false and _last()[1] == "failed", "an item with no store price can't be bought")
	Billing.prices["starter_pack"] = "₹149.00"
	Billing.buy("starter_pack")
	Billing._on_purchase_updated({"response_code": 0, "purchases": [
		{"purchase_token": "gp-2", "product_ids": PackedStringArray(["starter_pack"]), "purchase_state": Billing._st_purchased, "is_acknowledged": false}]})
	ok(GameData.iap_owns("starter_pack") and fake.calls.has(["ack", "gp-2"]) and not fake.calls.has(["consume", "gp-2"]),
			"a one-time pack is acknowledged, not consumed")
	Billing.prices["coins_medium"] = "₹249.00"
	Billing.buy("coins_medium")
	Billing._on_purchase_updated({"response_code": 1, "purchases": []})
	ok(_last()[1] == "cancelled" and Billing.busy_id == "", "closing the Play sheet reports a cancel")
	var n: int = fake.calls.size()
	Billing.buy("coins_medium")
	Billing._on_purchase_updated({"response_code": 7, "purchases": []})
	ok(fake.calls.slice(n).has(["query", Billing._inapp]), "'already owned' triggers a restore")
	var c2 := GameData.coins()
	Billing._on_query_purchases({"response_code": 0, "purchases": [
		{"purchase_token": "gp-3", "product_ids": PackedStringArray(["coins_medium"]), "purchase_state": Billing._st_pending},
		{"purchase_token": "gp-1", "product_ids": PackedStringArray(["coins_small"]), "purchase_state": Billing._st_purchased}]})
	ok(GameData.coins() == c2 and fake.calls.filter(func(x: Array) -> bool: return x == ["consume", "gp-1"]).size() == 2,
			"a startup check skips pending payments and re-consumes, but never re-grants, a known token")
	Billing.connected = false
	Billing.buy("coins_medium")
	ok(str(_last()[2]).contains("connection") and fake.calls.back() == ["start"], "offline: a clear message and a reconnect attempt")
	Billing.mode = Billing.Mode.TEST
	Billing._client = null
	Billing.connected = true
	Billing.prices = keep_prices
