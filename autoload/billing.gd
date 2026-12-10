extends Node
## In-app purchases (no ads). Coin packs and power-bubble bundles are sold
## through Google Play Billing.
##
## Backends:
## * PLAY: on Android, when the official plugin (godot-google-play-billing 3.x,
##   class BillingClient) is installed under res://addons/GodotGooglePlayBilling.
##   It is loaded dynamically, so the project runs and tests without it.
## * TEST: debug builds without the plugin (desktop, editor, test APKs). A
##   simulated store that goes through exactly the same grant path, clearly
##   labelled "test store, no real money".
## * NONE: a release build without the plugin. The shop hides real-money items
##   entirely, so there is never a button that does nothing.
##
## Safety: a purchase is granted once per purchase token (the token is saved
## together with the items, before the purchase is consumed). Unfinished
## purchases (app killed mid-flow, pending payments) are picked up again by
## querying purchases at startup and whenever the app returns to the front.

signal products_changed
## result: "ok", "pending", "cancelled", "failed" or "owned".
signal purchase_finished(product_id: String, result: String, message: String)

enum Mode { NONE, PLAY, TEST }

const ADDON_DIR := "res://addons/GodotGooglePlayBilling"
const ORDER := ["starter_pack", "coins_small", "coins_medium", "coins_large", "power_box"]
const PRODUCTS := {
	"starter_pack": {
		"title": "Starter Pack", "desc": "3,000 coins + 3 of every power bubble. One per player.",
		"icon": "gift", "coins": 3000, "boosters": {"bomb": 3, "rainbow": 3, "lightning": 3, "fire": 3},
		"one_time": true, "list_price": "$1.99", "tag": "One time",
	},
	"coins_small": {
		"title": "Pile of Coins", "desc": "1,500 coins", "icon": "coin", "coins": 1500,
		"one_time": false, "list_price": "$0.99", "tag": "",
	},
	"coins_medium": {
		"title": "Bag of Coins", "desc": "4,500 coins", "icon": "coin", "coins": 4500,
		"one_time": false, "list_price": "$2.99", "tag": "Popular",
	},
	"coins_large": {
		"title": "Chest of Coins", "desc": "12,000 coins", "icon": "coin", "coins": 12000,
		"one_time": false, "list_price": "$6.99", "tag": "Best value",
	},
	"power_box": {
		"title": "Power Box", "desc": "5 of every power bubble", "icon": "bomb",
		"boosters": {"bomb": 5, "rainbow": 5, "lightning": 5, "fire": 5},
		"one_time": false, "list_price": "$1.99", "tag": "",
	},
}

# Play Billing response codes (BillingClient.BillingResponseCode)
const RC_OK := 0
const RC_USER_CANCELED := 1
const RC_SERVICE_UNAVAILABLE := 2
const RC_BILLING_UNAVAILABLE := 3
const RC_ITEM_UNAVAILABLE := 4
const RC_ITEM_ALREADY_OWNED := 7
const RC_NETWORK_ERROR := 12
const RC_SERVICE_DISCONNECTED := -1

var mode: int = Mode.NONE
var connected := false
var prices := {} # product id -> localised price text from the store
var busy_id := "" # product whose purchase flow is open

## TEST backend only: what the next simulated purchase does
## ("ok", "pending", "cancelled", "failed", "offline").
var test_next_outcome := "ok"
var _test_pending: Array = [] # simulated pending purchases (completed on resume)
var _test_seq := 0

var _client: Object
var _inapp := 0 # BillingClient.ProductType.INAPP
var _st_purchased := 1 # BillingClient.PurchaseState.PURCHASED
var _st_pending := 2 # BillingClient.PurchaseState.PENDING


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if OS.get_name() == "Android" and _load_play():
		mode = Mode.PLAY
	elif OS.is_debug_build():
		mode = Mode.TEST
		connected = true
		for id in ORDER:
			prices[id] = PRODUCTS[id]["list_price"]
	else:
		mode = Mode.NONE


## True when real-money items can be shown (the store may still be offline).
func available() -> bool:
	return mode != Mode.NONE


func is_test() -> bool:
	return mode == Mode.TEST


## Products to show in the shop (one-time items disappear once owned).
func shop_products() -> Array:
	var out: Array = []
	for id in ORDER:
		if bool(PRODUCTS[id]["one_time"]) and GameData.iap_owns(id):
			continue
		out.append(id)
	return out


func price_text(id: String) -> String:
	return str(prices.get(id, "…"))


## Opens the store's purchase flow. The result arrives via purchase_finished.
func buy(id: String) -> void:
	if not PRODUCTS.has(id) or not available():
		return
	if bool(PRODUCTS[id]["one_time"]) and GameData.iap_owns(id):
		purchase_finished.emit(id, "owned", "You already own the %s." % PRODUCTS[id]["title"])
		return
	if busy_id != "":
		return
	if mode == Mode.TEST:
		busy_id = id
		_test_purchase.call_deferred(id)
		return
	if not connected:
		_client.call("start_connection")
		purchase_finished.emit(id, "failed", "The store isn't reachable. Check your connection and try again.")
		return
	if not prices.has(id):
		purchase_finished.emit(id, "failed", "This item isn't available right now. Please try again later.")
		_query_products()
		return
	busy_id = id
	var launch: Variant = _client.call("purchase", id)
	if launch is Dictionary and int((launch as Dictionary).get("response_code", RC_OK)) != RC_OK:
		var code := int(launch["response_code"])
		busy_id = ""
		purchase_finished.emit(id, "failed", _message(code))


## Re-checks the store for purchases that were paid but not yet delivered
## (pending payments, app killed mid-purchase, one-time items after reinstall).
func restore() -> void:
	if mode == Mode.PLAY:
		if connected:
			_client.call("query_purchases", _inapp)
		else:
			_client.call("start_connection")
	elif mode == Mode.TEST:
		var done := _test_pending.duplicate()
		_test_pending.clear()
		for p in done:
			p["purchase_state"] = _st_purchased
			_handle_purchase(p, true)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_RESUMED and mode != Mode.NONE:
		restore()


# ---------------------------------------------------------------- granting

## Shared by both backends. Grants a purchased product exactly once, then
## consumes it (or acknowledges a one-time product) so the store finishes it.
func _handle_purchase(p: Dictionary, from_query: bool) -> void:
	var token := str(p.get("purchase_token", ""))
	var ids: Array = []
	var raw: Variant = p.get("product_ids", p.get("products", []))
	if raw is PackedStringArray or raw is Array:
		for x in raw:
			ids.append(str(x))
	var state := int(p.get("purchase_state", _st_purchased))
	if token.is_empty() or ids.is_empty():
		return
	var id: String = ids[0]
	if not PRODUCTS.has(id):
		return
	if state == _st_pending:
		if not from_query:
			busy_id = ""
			purchase_finished.emit(id, "pending",
					"Your payment is pending. The %s will arrive as soon as it's confirmed." % PRODUCTS[id]["title"])
		return
	if state != _st_purchased:
		return
	var one_time := bool(PRODUCTS[id]["one_time"])
	if not GameData.iap_granted(token):
		if one_time and bool(p.get("is_acknowledged", false)) and from_query:
			# already delivered on an earlier install: restore ownership only
			GameData.iap_record(token, id, true)
		else:
			_grant(id)
			GameData.iap_record(token, id, one_time) # saves items + token together
			busy_id = ""
			purchase_finished.emit(id, "ok", _thanks(id))
	elif id == busy_id:
		busy_id = ""
	_finalize(token, one_time, bool(p.get("is_acknowledged", false)))


func _grant(id: String) -> void:
	var prod: Dictionary = PRODUCTS[id]
	if prod.has("coins"):
		GameData.add_coins(int(prod["coins"]))
	if prod.has("boosters"):
		for k in (prod["boosters"] as Dictionary).keys():
			GameData.add_booster(k, int(prod["boosters"][k]))


func _finalize(token: String, one_time: bool, acknowledged: bool) -> void:
	if mode != Mode.PLAY:
		return
	if one_time:
		if not acknowledged:
			_client.call("acknowledge_purchase", token)
	else:
		_client.call("consume_purchase", token)


func _thanks(id: String) -> String:
	var prod: Dictionary = PRODUCTS[id]
	var parts: Array = []
	if prod.has("coins"):
		parts.append("%s coins" % _num(int(prod["coins"])))
	if prod.has("boosters"):
		parts.append("%d of every power bubble" % int((prod["boosters"] as Dictionary).values()[0]))
	return "Added %s. Thank you!" % " and ".join(parts)


static func _num(n: int) -> String:
	var t := str(n)
	var out := ""
	while t.length() > 3:
		out = "," + t.substr(t.length() - 3) + out
		t = t.substr(0, t.length() - 3)
	return t + out


func _message(code: int) -> String:
	match code:
		RC_USER_CANCELED:
			return "Purchase cancelled."
		RC_NETWORK_ERROR, RC_SERVICE_UNAVAILABLE, RC_SERVICE_DISCONNECTED:
			return "The store isn't reachable. Check your connection and try again."
		RC_BILLING_UNAVAILABLE:
			return "Purchases aren't available on this device or account."
		RC_ITEM_UNAVAILABLE:
			return "This item isn't available right now."
		RC_ITEM_ALREADY_OWNED:
			return "You already own this. Restoring it now."
	return "The purchase didn't go through. You haven't been charged."


# ---------------------------------------------------------------- TEST backend

func _test_purchase(id: String) -> void:
	var outcome := test_next_outcome
	test_next_outcome = "ok"
	match outcome:
		"cancelled":
			busy_id = ""
			purchase_finished.emit(id, "cancelled", _message(RC_USER_CANCELED))
			return
		"failed":
			busy_id = ""
			purchase_finished.emit(id, "failed", _message(-99))
			return
		"offline":
			busy_id = ""
			purchase_finished.emit(id, "failed", _message(RC_NETWORK_ERROR))
			return
	_test_seq += 1
	var p := {
		"purchase_token": "test-%s-%d-%d" % [id, Time.get_ticks_msec(), _test_seq],
		"product_ids": PackedStringArray([id]),
		"purchase_state": _st_pending if outcome == "pending" else _st_purchased,
		"is_acknowledged": false,
	}
	if outcome == "pending":
		_test_pending.append(p)
	_handle_purchase(p, false)


## TEST backend: delivers a purchase as if it came back from a store query
## (used by tests to check that the same token is never granted twice).
func test_redeliver(p: Dictionary) -> void:
	_handle_purchase(p, true)


# ---------------------------------------------------------------- PLAY backend

func _load_play() -> bool:
	var path := _find_client_script()
	if path.is_empty():
		push_warning("Play Billing plugin not installed; real-money items are hidden")
		return false
	var scr: Script = load(path)
	if scr == null or not scr.can_instantiate():
		return false
	_client = scr.new()
	if _client is Node:
		add_child(_client as Node)
	var consts := scr.get_script_constant_map()
	if consts.get("ProductType") is Dictionary:
		_inapp = int(consts["ProductType"].get("INAPP", _inapp))
	if consts.get("PurchaseState") is Dictionary:
		_st_purchased = int(consts["PurchaseState"].get("PURCHASED", _st_purchased))
		_st_pending = int(consts["PurchaseState"].get("PENDING", _st_pending))
	var handlers := {
		"connected": _on_connected,
		"disconnected": _on_disconnected,
		"connect_error": _on_connect_error,
		"query_product_details_response": _on_product_details,
		"on_purchase_updated": _on_purchase_updated,
		"query_purchases_response": _on_query_purchases,
	}
	for sig in handlers.keys():
		if _client.has_signal(sig):
			_client.connect(sig, handlers[sig])
	_client.call("start_connection")
	return true


## Finds the plugin's BillingClient script without referencing the class by
## name (so this file compiles when the addon is absent).
func _find_client_script() -> String:
	if not DirAccess.dir_exists_absolute(ADDON_DIR):
		return ""
	for f in DirAccess.get_files_at(ADDON_DIR):
		if f.ends_with(".gd"):
			var p := ADDON_DIR + "/" + f
			if FileAccess.get_file_as_string(p).contains("class_name BillingClient"):
				return p
	return ""


func _query_products() -> void:
	if connected:
		_client.call("query_product_details", PackedStringArray(ORDER), _inapp)


func _on_connected() -> void:
	connected = true
	_query_products()
	_client.call("query_purchases", _inapp)


func _on_disconnected() -> void:
	connected = false


func _on_connect_error(_code: int, _msg: String) -> void:
	connected = false


func _on_product_details(resp: Dictionary) -> void:
	if int(resp.get("response_code", -1)) != RC_OK:
		return
	for pd in resp.get("product_details", []):
		if not pd is Dictionary:
			continue
		var id := str(pd.get("product_id", pd.get("id", "")))
		var price := _find_price(pd)
		if PRODUCTS.has(id) and price != "":
			prices[id] = price
	products_changed.emit()


## The plugin nests the localised price inside the one-time offer details;
## search for it rather than relying on one exact layout.
func _find_price(d: Variant) -> String:
	if d is Dictionary:
		if (d as Dictionary).has("formatted_price"):
			return str(d["formatted_price"])
		for v in (d as Dictionary).values():
			var r := _find_price(v)
			if r != "":
				return r
	elif d is Array:
		for v in d:
			var r := _find_price(v)
			if r != "":
				return r
	return ""


func _on_purchase_updated(resp: Dictionary) -> void:
	var code := int(resp.get("response_code", -1))
	var id := busy_id
	if code == RC_OK:
		for p in resp.get("purchases", []):
			if p is Dictionary:
				_handle_purchase(p, false)
		return
	busy_id = ""
	if code == RC_ITEM_ALREADY_OWNED:
		restore()
	if id != "":
		purchase_finished.emit(id, "cancelled" if code == RC_USER_CANCELED else "failed", _message(code))


func _on_query_purchases(resp: Dictionary) -> void:
	if int(resp.get("response_code", -1)) != RC_OK:
		return
	for p in resp.get("purchases", []):
		if p is Dictionary:
			_handle_purchase(p, true)
