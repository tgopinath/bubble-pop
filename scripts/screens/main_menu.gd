extends Control
## Main menu: logo, Play, and the hub of secondary screens.

static var _daily_prompted := false
static var _resume_prompted := false

var _daily_dot: BadgeDot
var _ach_dot: BadgeDot
var _event_dot: BadgeDot
var _story_dot: BadgeDot
var _home_dot: BadgeDot
var _interacted := false


func _ready() -> void:
	var v := UI.screen(self)
	var top := HBoxContainer.new()
	top.add_child(UI.expand())
	top.add_child(CoinPill.new())
	v.add_child(top)
	var logo := BubbleLogo.new()
	logo.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(logo)
	v.add_child(UI.expand())

	var play := UI.button("PLAY", UI.GREEN, Vector2(440, 124), 54, "play")
	play.pulse = true
	play.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	play.pressed.connect(func() -> void: Router.go("levels"))
	v.add_child(play)
	v.add_child(UI.label("Level %d  ·  %d stars" % [GameData.unlocked(), GameData.total_stars()], 28, UI.MUTED))
	var freed := GameData.friends_freed()
	v.add_child(UI.label("Playing: %s  ·  %d friend%s rescued" % [GameData.lb_current(), freed, "" if freed == 1 else "s"], 24, UI.MUTED))
	# with friends: on this phone, or online (different phones)
	var fr := HBoxContainer.new()
	fr.alignment = BoxContainer.ALIGNMENT_CENTER
	fr.add_theme_constant_override("separation", 14)
	var friends := UI.button("WITH FRIENDS", UI.BLUE, Vector2(320, 92), 26, "friends")
	friends.name = "PlayWithFriends"
	friends.tooltip_text = "Pass one phone round: 2-4 players"
	friends.pressed.connect(func() -> void: Router.go("party"))
	fr.add_child(friends)
	var online := UI.button("ONLINE", UI.PURPLE, Vector2(240, 92), 26, "globe")
	online.name = "PlayOnline"
	online.tooltip_text = "Friends on their own phones"
	online.pressed.connect(func() -> void: Router.go("online"))
	fr.add_child(online)
	v.add_child(fr)
	v.add_child(UI.vspace(26))

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 14)
	v.add_child(row)
	_daily_dot = _item(row, "gift", "Daily", UI.PINK, "daily")
	_item(row, "cart", "Shop", UI.AMBER, "shop")
	_ach_dot = _item(row, "trophy", "Awards", UI.PURPLE, "achievements")
	_event_dot = _item(row, "star", "Event", UI.GREEN, "event")
	_item(row, "gear", "Settings", UI.BLUE, "settings")
	v.add_child(UI.vspace(10))
	var row2 := HBoxContainer.new()
	row2.alignment = BoxContainer.ALIGNMENT_CENTER
	row2.add_theme_constant_override("separation", 14)
	v.add_child(row2)
	_story_dot = _item(row2, "book", "Story", UI.PURPLE, "story")
	_home_dot = _item(row2, "village", "Home", UI.AMBER, "village")
	_item(row2, "podium", "Scores", UI.BLUE, "scores")
	v.add_child(UI.expand())
	v.add_child(UI.label("v%s  ·  plays offline, online with friends" % ProjectSettings.get_setting("application/config/version"), 22, UI.MUTED))
	_refresh_badges()
	# tell the player once if their save had to be repaired at startup
	if GameData.load_status == "recovered" or GameData.load_status == "reset":
		Router.toast("Save restored from backup" if GameData.load_status == "recovered" else "Save was damaged, starting fresh")
		GameData.load_status = "ok"
	var snap := GameData.load_resume()
	if not snap.is_empty() and not _resume_prompted:
		_resume_prompted = true
		await UI.wait(self, 0.5)
		if not _interacted and Router.modal_stack.is_empty() and not Router.is_busy():
			_resume_prompt(int(snap["level"]), int(snap.get("moves", 0)))
		return
	if Online.pending_code != "":
		# opened from a shared room link (web version): straight to joining it
		await UI.wait(self, 0.3)
		Router.go("online")
		return
	if bool(GameData.daily_status()["can_claim"]) and not _daily_prompted:
		_daily_prompted = true
		await UI.wait(self, 0.7)
		if not _interacted and Router.modal_stack.is_empty() and not Router.is_busy():
			_daily_prompt()


func _item(row: HBoxContainer, icon: String, title: String, col: Color, key: String) -> BadgeDot:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	var b := UI.icon_button(icon, col, 104.0)
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	b.pressed.connect(func() -> void: Router.go(key))
	v.add_child(b)
	v.add_child(UI.label(title, 24, UI.TEXT))
	var dot := BadgeDot.new()
	dot.position = Vector2(74, -4)
	b.add_child(dot)
	row.add_child(v)
	return dot


func _refresh_badges() -> void:
	_daily_dot.count = 1 if bool(GameData.daily_status()["can_claim"]) else 0
	_ach_dot.count = GameData.claimable_achievements()
	var ev := GameData.event_status()
	_event_dot.count = 1 if bool(ev["complete"]) and not bool(ev["claimed"]) else 0
	_home_dot.count = 1 if GameData.home_can_build_any() else 0
	_story_dot.count = 0


## Offered once per launch when the app was closed in the middle of a level.
func _resume_prompt(lv: int, moves_left: int) -> void:
	var m := Modal.open(self, "Unfinished Level")
	var ic := Icon.make("play", 110)
	ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	m.box.add_child(ic)
	m.add_text("Level %d is waiting with %d moves left." % [lv, moves_left], 28, UI.MUTED)
	m.add_button("Continue Level %d" % lv, UI.GREEN, func() -> void:
		GameData.current_level = lv
		Router.go("game"), "play")
	m.add_button("Later", UI.GREY, m.close)


func _daily_prompt() -> void:
	var m := Modal.open(self, "Daily Reward Ready!")
	var ic := Icon.make("gift", 120)
	ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	m.box.add_child(ic)
	var day := int(GameData.daily_status()["index"]) + 1
	m.add_text("Day %d of your streak is waiting." % day, 28, UI.MUTED)
	m.add_button("Collect", UI.PINK, func() -> void: Router.go("daily"), "gift")
	m.add_button("Later", UI.GREY, m.close)


func on_back() -> void:
	_interacted = true
	var m := Modal.open(self, "Leave Bubble Pop?")
	m.add_text("Your progress is saved on this device.", 28, UI.MUTED)
	var row := m.add_row()
	m.add_row_button(row, "Stay", UI.GREEN, m.close)
	m.add_row_button(row, "Quit", UI.RED, func() -> void: get_tree().quit())
