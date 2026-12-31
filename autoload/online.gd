extends Node
## Online "Play with friends": friends on different phones (or the web
## version) play together through Firebase Realtime Database rooms in the
## shared project gopinath-apps (bp_rooms / bp_inbox only).
##
## Holds this phone's online identity (an anonymous guest, a generated
## nickname, a colour), the friends it has played with, online match wins,
## invites, and the one OnlineRoom that is open. Nothing here is typed by a
## player: nicknames are picked from fixed word lists, reactions from fixed
## faces, and there is no chat.
##
## Tests point it at the Firebase emulators with user args:
##   -- online_db=127.0.0.1:9000 online_auth=127.0.0.1:9099 online_ns=demo-bubble-pop-default-rtdb
##      online_guest=user://guest_a.json online_state=user://online_a.json

signal friends_changed

const SHARE_BASE := "https://bubble-pop-web-ten.vercel.app/"
const STATE_PATH := "user://online.json"
const MAX_FRIENDS := 30
const INVITE_MAX_AGE_MS := 600000.0 # invites older than 10 minutes are ignored

var auth: GuestAuth
var room: OnlineRoom
var state := {}
var state_path := STATE_PATH
## A room code to join from a share link (web build: ?room=CODE).
var pending_code := ""
## The match just finished, for the results screen:
## {mode, ranking: [{uid, nick, col, score, rank}], players, me, code, reason, recorded}
var last_result := {}
var rng := RandomNumberGenerator.new()


func _ready() -> void:
	rng.randomize()
	auth = GuestAuth.new()
	auth.name = "GuestAuth"
	add_child(auth)
	room = OnlineRoom.new()
	room.name = "Room"
	add_child(room)
	room.setup(auth)
	configure(OS.get_cmdline_user_args())
	if OS.has_feature("web"):
		var q: Variant = JavaScriptBridge.eval("new URLSearchParams(window.location.search).get('room') || ''", true)
		pending_code = RoomLogic.clean_code(str(q)) if q != null else ""
		# local testing of the web build against the emulators: http://localhost:PORT/?emu=1
		var host: Variant = JavaScriptBridge.eval("(location.hostname === 'localhost' || location.hostname === '127.0.0.1') && new URLSearchParams(location.search).has('emu') ? location.hostname : ''", true)
		if host != null and str(host) != "":
			configure(PackedStringArray(["online_db=%s:9000" % host, "online_auth=%s:9099" % host, "online_ns=demo-bubble-pop-default-rtdb",
					"online_guest=user://emu_guest.json", "online_state=user://emu_online.json"]))


## Applies emulator / file settings from user args (see the header).
func configure(args: PackedStringArray) -> void:
	var db := ""
	var au := ""
	var ns_name := ""
	for a in args:
		var kv := a.split("=", true, 1)
		if kv.size() != 2:
			continue
		match kv[0]:
			"online_db":
				db = kv[1]
			"online_auth":
				au = kv[1]
			"online_ns":
				ns_name = kv[1]
			"online_guest":
				auth.state_path = kv[1]
			"online_state":
				state_path = kv[1]
	if db != "":
		room.db.use_emulator(db, ns_name if ns_name != "" else "demo-bubble-pop-default-rtdb")
	if au != "":
		auth.use_emulator(au)
	auth.load_state()
	load_state()


func is_emulator() -> bool:
	return room.db.db_url != Rtdb.LIVE_URL


# ---------------------------------------------------------------- saved state

func load_state() -> void:
	state = {"nk": {}, "col": 1, "friends": {}, "wins": {}, "room": "", "room_at": 0, "played": 0}
	if FileAccess.file_exists(state_path):
		var f := FileAccess.open(state_path, FileAccess.READ)
		var d: Variant = JSON.parse_string(f.get_as_text()) if f else null
		if d is Dictionary:
			state = sanitize(d)
	if not (state["nk"] as Dictionary).has("a"):
		state["nk"] = RoomLogic.random_nick(rng)
		save_state()


## Cleans a loaded (possibly hand-edited) online save.
static func sanitize(d: Dictionary) -> Dictionary:
	var out := {"nk": {}, "col": 1, "friends": {}, "wins": {}, "room": "", "room_at": 0, "played": 0}
	if d.get("nk") is Dictionary and d["nk"].has("a") and d["nk"].has("b"):
		out["nk"] = {"a": clampi(int(d["nk"]["a"]), 0, RoomLogic.NICK_A.size() - 1), "b": clampi(int(d["nk"]["b"]), 0, RoomLogic.NICK_B.size() - 1)}
	if d.get("col") is float or d.get("col") is int:
		out["col"] = clampi(int(d["col"]), 0, Party.COLORS.size() - 1)
	if d.get("friends") is Dictionary:
		for uid in (d["friends"] as Dictionary).keys():
			var f: Variant = d["friends"][uid]
			if not (f is Dictionary) or str(uid).length() > 128:
				continue
			out["friends"][str(uid)] = {"a": clampi(int(f.get("a", 0)), 0, RoomLogic.NICK_A.size() - 1),
					"b": clampi(int(f.get("b", 0)), 0, RoomLogic.NICK_B.size() - 1),
					"played": maxi(0, int(f.get("played", 0))), "won": maxi(0, int(f.get("won", 0))),
					"lost": maxi(0, int(f.get("lost", 0))), "last": int(f.get("last", 0))}
	if d.get("wins") is Dictionary:
		for n in (d["wins"] as Dictionary).keys():
			var e: Variant = d["wins"][n]
			if e is Array and (e as Array).size() >= 2:
				var played := maxi(0, int(e[1]))
				if played > 0:
					out["wins"][GameData.clean_name(str(n))] = [clampi(int(e[0]), 0, played), played]
	out["room"] = RoomLogic.clean_code(str(d.get("room", "")))
	out["room_at"] = int(d.get("room_at", 0))
	out["played"] = maxi(0, int(d.get("played", 0)))
	return out


func save_state() -> void:
	var f := FileAccess.open(state_path, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(state))


func nick() -> Dictionary:
	return state["nk"]


func nick_text() -> String:
	return RoomLogic.nick_text(state["nk"])


func color() -> int:
	return int(state["col"])


## A new generated nickname (the only way to change it).
func reroll_nick() -> void:
	var old: Dictionary = state["nk"]
	var n := old
	while n.hash() == old.hash():
		n = RoomLogic.random_nick(rng)
	state["nk"] = n
	save_state()


func cycle_color() -> void:
	state["col"] = (color() + 1) % Party.COLORS.size()
	save_state()


## The room to offer "Rejoin" for (left mid-game, app closed), or "".
func rejoin_code() -> String:
	var age := Time.get_unix_time_from_system() * 1000.0 - float(state["room_at"])
	return str(state["room"]) if age < RoomLogic.ROOM_MS else ""


func remember_room(c: String) -> void:
	state["room"] = c
	state["room_at"] = int(Time.get_unix_time_from_system() * 1000.0) if c != "" else 0
	save_state()


# ---------------------------------------------------------------- friends & wins

## People this phone has played online with, most recent first:
## [{uid, nick, played, won, lost}] (won/lost = matches against them).
func friends() -> Array:
	var out: Array = []
	for uid in (state["friends"] as Dictionary).keys():
		var f: Dictionary = state["friends"][uid]
		out.append({"uid": uid, "nick": RoomLogic.nick_text(f), "nk": {"a": f["a"], "b": f["b"]},
				"played": int(f["played"]), "won": int(f["won"]), "lost": int(f["lost"]), "last": int(f["last"])})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a["last"]) > int(b["last"]) or (int(a["last"]) == int(b["last"]) and str(a["nick"]) < str(b["nick"])))
	return out


func forget_friend(uid: String) -> void:
	(state["friends"] as Dictionary).erase(uid)
	save_state()
	friends_changed.emit()


## Records a finished online match once: everyone becomes a friend, wins go
## into the online tally and into the family Friends table (Scores · Friends),
## where this phone plays as whoever is picked on the Scores screen.
## `ranking` is [{uid, nick, rank}], `players` RoomLogic.players(room).
func record_match(ranking: Array, players: Array, me: String) -> void:
	var win_uids := RoomLogic.winners(ranking)
	var i_won := win_uids.has(me)
	var now := int(Time.get_unix_time_from_system())
	var names: Array = []
	var winners: Array = []
	var local := GameData.lb_current()
	for p in players:
		var uid := str(p["uid"])
		var nm := local if uid == me else GameData.clean_name(str(p["nick"]))
		if names.has(nm):
			nm = GameData.clean_name(nm.substr(0, GameData.MAX_NAME - 2) + " 2")
		names.append(nm)
		if win_uids.has(uid):
			winners.append(nm)
		if uid == me:
			continue
		var f: Dictionary = state["friends"].get(uid, {"a": 0, "b": 0, "played": 0, "won": 0, "lost": 0, "last": 0})
		var nk: Dictionary = p.get("nk", {}) if p.get("nk") is Dictionary else {}
		f["a"] = int(nk.get("a", f["a"]))
		f["b"] = int(nk.get("b", f["b"]))
		f["played"] = int(f["played"]) + 1
		if i_won and not win_uids.has(uid):
			f["won"] = int(f["won"]) + 1
		elif win_uids.has(uid) and not i_won:
			f["lost"] = int(f["lost"]) + 1
		f["last"] = now
		state["friends"][uid] = f
	_trim_friends()
	for k in names.size():
		var w: Array = state["wins"].get(names[k], [0, 0])
		w[1] = int(w[1]) + 1
		if winners.has(names[k]):
			w[0] = int(w[0]) + 1
		state["wins"][names[k]] = w
	state["played"] = int(state["played"]) + 1
	save_state()
	GameData.lb_record_match(names, winners)
	friends_changed.emit()


func _trim_friends() -> void:
	var fr := friends()
	for k in range(MAX_FRIENDS, fr.size()):
		(state["friends"] as Dictionary).erase(fr[k]["uid"])


## Online share of a name's Friends-table row: [wins, played] or [0, 0].
func online_wins(name: String) -> Array:
	return state["wins"].get(name, [0, 0])


# ---------------------------------------------------------------- invites

## Asks a friend to join the room this phone is in (lobby only).
func invite(friend_uid: String) -> bool:
	if not room.is_open():
		return false
	var r := await room.db.request("PUT", "bp_inbox/%s/%s" % [friend_uid, auth.uid()],
			{"code": room.code, "nk": nick(), "at": Rtdb.now_value()})
	return r["code"] == 200


## Invites waiting for this phone: [{from, nick, code}] (recent ones only).
func invites() -> Array:
	if not await auth.ensure():
		return []
	var r := await room.db.request("GET", "bp_inbox/" + auth.uid())
	var out: Array = []
	if r["code"] != 200 or not (r["body"] is Dictionary):
		return out
	var now := room.server_now()
	for from in (r["body"] as Dictionary).keys():
		var v: Variant = r["body"][from]
		if not (v is Dictionary):
			continue
		if now - float(v.get("at", 0)) > INVITE_MAX_AGE_MS:
			room.db.request("DELETE", "bp_inbox/%s/%s" % [auth.uid(), from])
			continue
		out.append({"from": str(from), "nick": RoomLogic.nick_text(v.get("nk")), "code": RoomLogic.clean_code(str(v.get("code", "")))})
	return out


func clear_invite(from: String) -> void:
	await room.db.request("DELETE", "bp_inbox/%s/%s" % [auth.uid(), from])
