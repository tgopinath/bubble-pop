extends Node
## Persistent player data (local JSON save, works fully offline).
## Phase 1: settings, progress pointer and coins. Later phases extend it.

signal coins_changed(value: int)
signal boosters_changed
signal achievement_unlocked(title: String)

const SAVE_PATH := "user://bubblepop_save.json"
const SAVE_VERSION := 1
const MAX_LEVEL := 300
const BOOSTER_PRICES := {"bomb": 120, "rainbow": 150, "lightning": 180, "fire": 180}
const BOOSTER_NAMES := {"bomb": "Bombs", "rainbow": "Rainbows", "lightning": "Lightning", "fire": "Fireballs"}
const BOOSTER_DESC := {
	"bomb": "Blasts every bubble within two rings of where it lands.",
	"rainbow": "Matches any colour it touches.",
	"lightning": "Clears the entire row it lands in.",
	"fire": "Burns through the whole group it hits, any size.",
}

var data: Dictionary = {}
## 7-day streak calendar. "icon"/"label" are display-only; other keys are granted.
const DAILY_REWARDS := [
	{"coins": 100, "icon": "coin", "label": "+100"},
	{"bomb": 1, "icon": "bomb", "label": "Bomb"},
	{"coins": 150, "icon": "coin", "label": "+150"},
	{"rainbow": 1, "icon": "rainbow", "label": "Rainbow"},
	{"coins": 250, "icon": "coin", "label": "+250"},
	{"lightning": 1, "fire": 1, "icon": "lightning", "label": "Bolt + Fire"},
	{"coins": 500, "bomb": 2, "icon": "gift", "label": "Mega Box"},
]

const ACHIEVEMENTS := [
	{"id": "first_win", "title": "First Victory", "desc": "Complete your first level", "stat": "levels_won", "goal": 1, "reward": 50},
	{"id": "win_10", "title": "Rising Star", "desc": "Complete 10 levels", "stat": "levels_won", "goal": 10, "reward": 100},
	{"id": "win_50", "title": "Bubble Veteran", "desc": "Complete 50 levels", "stat": "levels_won", "goal": 50, "reward": 250},
	{"id": "win_150", "title": "Bubble Master", "desc": "Complete 150 levels", "stat": "levels_won", "goal": 150, "reward": 500},
	{"id": "win_300", "title": "Legend of Pop", "desc": "Reach level 300 and beat it", "stat": "levels_won", "goal": 300, "reward": 1000},
	{"id": "pop_500", "title": "Pop Collector", "desc": "Pop 500 bubbles", "stat": "bubbles_popped", "goal": 500, "reward": 100},
	{"id": "pop_5000", "title": "Pop Machine", "desc": "Pop 5,000 bubbles", "stat": "bubbles_popped", "goal": 5000, "reward": 400},
	{"id": "drop_300", "title": "Gravity Fan", "desc": "Drop 300 bubbles", "stat": "bubbles_dropped", "goal": 300, "reward": 150},
	{"id": "combo_5", "title": "Combo Artist", "desc": "Reach a x5 combo", "stat": "max_combo", "goal": 5, "reward": 150},
	{"id": "avalanche", "title": "Avalanche", "desc": "Drop 15 bubbles with one shot", "stat": "max_drop", "goal": 15, "reward": 200},
	{"id": "chain_3", "title": "Chain Reactor", "desc": "Set off a 3-step chain reaction", "stat": "max_chain", "goal": 3, "reward": 200},
	{"id": "power_10", "title": "Power Player", "desc": "Use 10 power bubbles", "stat": "specials_used", "goal": 10, "reward": 100},
	{"id": "bank_50", "title": "Bank Shot Pro", "desc": "Pop bubbles with 50 wall bounces", "stat": "bank_shots", "goal": 50, "reward": 150},
	{"id": "stars_25", "title": "Perfectionist", "desc": "Earn 3 stars on 25 levels", "stat": "three_stars", "goal": 25, "reward": 300},
	{"id": "daily_7", "title": "Loyal Popper", "desc": "Claim 7 daily rewards", "stat": "daily_claims", "goal": 7, "reward": 200},
]

var current_level := 1
var save_path := SAVE_PATH


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	load_game()
	current_level = unlocked()


func _defaults() -> Dictionary:
	var stars: Array = []
	stars.resize(MAX_LEVEL + 1)
	stars.fill(0)
	return {
		"version": SAVE_VERSION,
		"unlocked": 1,
		"stars": stars,
		"best": {},
		"coins": 300,
		"boosters": {"bomb": 2, "rainbow": 2, "lightning": 1, "fire": 1},
		"stats": {},
		"ach": {},
		"daily": {"last": "", "streak": 0},
		"settings": {
			"music": true, "sfx": true, "music_vol": 0.6, "sfx_vol": 0.9,
			"vibration": true, "colorblind": false, "aim_guide": true,
		},
	}


func load_game() -> void:
	data = _defaults()
	if FileAccess.file_exists(save_path):
		var f := FileAccess.open(save_path, FileAccess.READ)
		if f:
			var parsed: Variant = JSON.parse_string(f.get_as_text())
			if parsed is Dictionary:
				_merge(data, parsed)
	var st: Array = data["stars"]
	while st.size() < MAX_LEVEL + 1:
		st.append(0)
	for i in st.size():
		st[i] = int(st[i])


func _merge(dst: Dictionary, src: Dictionary) -> void:
	for k in src.keys():
		if dst.has(k) and dst[k] is Dictionary and src[k] is Dictionary:
			_merge(dst[k], src[k])
		else:
			dst[k] = src[k]


func save_game() -> void:
	var tmp := save_path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		push_warning("Could not write save file")
		return
	f.store_string(JSON.stringify(data))
	f.close()
	DirAccess.rename_absolute(tmp, save_path)


# ---------------------------------------------------------------- settings

func setting(key: String) -> Variant:
	return (data["settings"] as Dictionary).get(key)


func set_setting(key: String, value: Variant) -> void:
	(data["settings"] as Dictionary)[key] = value
	save_game()


func vibrate(ms: int) -> void:
	if bool(setting("vibration")) and OS.has_feature("mobile"):
		Input.vibrate_handheld(ms)


# ---------------------------------------------------------------- progress & coins

func unlocked() -> int:
	return clampi(int(data["unlocked"]), 1, MAX_LEVEL)


func stars_for(level: int) -> int:
	var s: Array = data["stars"]
	return int(s[level]) if level >= 0 and level < s.size() else 0


func total_stars() -> int:
	var t := 0
	for v in data["stars"]:
		t += int(v)
	return t


func best(level: int) -> int:
	return int((data["best"] as Dictionary).get(str(level), 0))


## Records a win; returns the coins awarded.
func complete_level(level: int, stars: int, score: int) -> int:
	var prev := stars_for(level)
	var reward := 5
	if prev == 0:
		reward = 25 + stars * 10
	elif stars > prev:
		reward = 5 + (stars - prev) * 10
	var s: Array = data["stars"]
	s[level] = maxi(prev, stars)
	if score > best(level):
		(data["best"] as Dictionary)[str(level)] = score
	if level >= unlocked() and level < MAX_LEVEL:
		data["unlocked"] = level + 1
	add_stat("levels_won", 1)
	add_coins(reward) # also saves
	return reward


func booster_count(kind: String) -> int:
	return int((data["boosters"] as Dictionary).get(kind, 0))


func add_booster(kind: String, n: int) -> void:
	(data["boosters"] as Dictionary)[kind] = maxi(0, booster_count(kind) + n)
	boosters_changed.emit()
	save_game()


func use_booster(kind: String) -> bool:
	if booster_count(kind) <= 0:
		return false
	add_booster(kind, -1)
	return true


func coins() -> int:
	return int(data["coins"])


func add_coins(n: int) -> void:
	data["coins"] = maxi(0, coins() + n)
	coins_changed.emit(coins())
	save_game()


func spend_coins(n: int) -> bool:
	if coins() < n:
		return false
	add_coins(-n)
	return true


# ---------------------------------------------------------------- stats & achievements

func stat(key: String) -> int:
	if key == "three_stars":
		var n := 0
		for v in data["stars"]:
			if int(v) >= 3:
				n += 1
		return n
	return int((data["stats"] as Dictionary).get(key, 0))


func add_stat(key: String, n: int = 1) -> void:
	if n == 0:
		return
	(data["stats"] as Dictionary)[key] = stat(key) + n
	_check_achievements()


func max_stat(key: String, v: int) -> void:
	if v > stat(key):
		(data["stats"] as Dictionary)[key] = v
		_check_achievements()


func ach_state(a: Dictionary) -> String:
	var st := str((data["ach"] as Dictionary).get(a["id"], ""))
	if st == "claimed":
		return "claimed"
	return "ready" if stat(str(a["stat"])) >= int(a["goal"]) else "locked"


func _check_achievements() -> void:
	var ach: Dictionary = data["ach"]
	for a in ACHIEVEMENTS:
		var id := str(a["id"])
		if not ach.has(id) and stat(str(a["stat"])) >= int(a["goal"]):
			ach[id] = "ready"
			achievement_unlocked.emit(str(a["title"]))


func claimable_achievements() -> int:
	var n := 0
	for a in ACHIEVEMENTS:
		if ach_state(a) == "ready":
			n += 1
	return n


func claim_achievement(id: String) -> int:
	for a in ACHIEVEMENTS:
		if str(a["id"]) == id and ach_state(a) == "ready":
			(data["ach"] as Dictionary)[id] = "claimed"
			add_coins(int(a["reward"]))
			return int(a["reward"])
	return 0


# ---------------------------------------------------------------- daily rewards

static func _day_number(date: String) -> int:
	return int(Time.get_unix_time_from_datetime_string(date + "T00:00:00") / 86400.0)


## {can_claim, index (0-6 day in the streak), streak, reset}
func daily_status(today: String = "") -> Dictionary:
	if today == "":
		today = Time.get_date_string_from_system()
	var d: Dictionary = data["daily"]
	var last := str(d["last"])
	var streak := int(d["streak"])
	if last == today:
		return {"can_claim": false, "index": posmod(streak - 1, 7), "streak": streak, "reset": false}
	if last != "" and _day_number(today) - _day_number(last) == 1:
		return {"can_claim": true, "index": posmod(streak, 7), "streak": streak, "reset": false}
	return {"can_claim": true, "index": 0, "streak": 0, "reset": last != ""}


## Grants today's reward (times mult) and advances the streak. Returns the reward.
func claim_daily(mult: int = 1, today: String = "") -> Dictionary:
	if today == "":
		today = Time.get_date_string_from_system()
	var st := daily_status(today)
	if not st["can_claim"]:
		return {}
	var reward: Dictionary = DAILY_REWARDS[int(st["index"])]
	grant(reward, mult)
	var d: Dictionary = data["daily"]
	d["streak"] = int(st["streak"]) + 1
	d["last"] = today
	add_stat("daily_claims", 1)
	save_game()
	return reward


func grant(reward: Dictionary, mult: int = 1) -> void:
	for k in reward.keys():
		if k == "icon" or k == "label":
			continue
		if k == "coins":
			add_coins(int(reward[k]) * mult)
		else:
			add_booster(str(k), int(reward[k]) * mult)


func reset_progress() -> void:
	var keep: Dictionary = (data["settings"] as Dictionary).duplicate()
	data = _defaults()
	data["settings"] = keep
	current_level = 1
	save_game()
	coins_changed.emit(coins())
	boosters_changed.emit()
