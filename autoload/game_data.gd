extends Node
## Persistent player data: a local save that works fully offline.
##
## Save file format (v2): a header line "#BUBBLEPOP <version> <md5 of body>",
## then the JSON body. Every write goes to a temp file first, the previous
## good save is kept as a .bak, and a load that finds a damaged or truncated
## file falls back to the backup instead of wiping progress. Every value is
## type- and range-checked on load, so a hand-edited or half-written file
## can never crash the game. Version-1 saves (plain JSON) are migrated.

signal coins_changed(value: int)
signal boosters_changed
signal achievement_unlocked(title: String)

const SAVE_PATH := "user://bubblepop_save.json"
const SAVE_VERSION := 2
const HEADER := "#BUBBLEPOP" # same tag as earlier builds, so saves stay compatible
const MAX_COINS := 9_999_999
const MAX_BOOSTERS := 999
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
## Where the last load came from: "main", "backup", "new" or "legacy".
var load_source := "new"
var _loaded := false
var _save_queued := false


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
	if _save_queued and _loaded:
		save_game() # don't lose a change that was waiting for end of frame
	_save_queued = false
	data = _defaults()
	load_source = "new"
	var got: Variant = _read_save(save_path)
	if got is Dictionary:
		load_source = "legacy" if int((got as Dictionary).get("version", 1)) < 2 else "main"
	else:
		got = _read_save(backup_path())
		if got is Dictionary:
			load_source = "backup"
			push_warning("Save file was damaged; restored the backup")
		elif FileAccess.file_exists(save_path):
			# unreadable and no usable backup: keep a copy for diagnosis, start fresh
			DirAccess.copy_absolute(save_path, save_path + ".corrupt")
	if got is Dictionary:
		data = _sanitize(got)
	_loaded = true
	if load_source == "backup" or load_source == "legacy":
		save_game() # rewrite in the current format straight away


func backup_path() -> String:
	return save_path + ".bak"


## Returns the parsed save body, or null if missing, damaged or truncated.
func _read_save(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		return null
	var text := FileAccess.get_file_as_string(path)
	if text.is_empty():
		return null
	var body := text
	if text.begins_with(HEADER):
		var nl := text.find("\n")
		if nl < 0:
			return null
		var head := text.substr(0, nl).split(" ")
		body = text.substr(nl + 1)
		if head.size() < 3 or body.md5_text() != head[2]:
			return null
	var json := JSON.new() # instance parse: reports failure quietly
	if json.parse(body) != OK:
		print_verbose("Unreadable save: %s (%s)" % [path, json.get_error_message()])
		return null
	var parsed: Variant = json.data
	if not parsed is Dictionary or (parsed as Dictionary).is_empty():
		return null
	return parsed


## Builds a clean save from untrusted input: unknown keys are dropped, wrong
## types fall back to defaults and numbers are clamped to sane ranges.
func _sanitize(src: Dictionary) -> Dictionary:
	var d := _defaults()
	d["unlocked"] = clampi(_int(src.get("unlocked"), 1), 1, MAX_LEVEL)
	var stars: Array = d["stars"]
	var in_stars: Variant = src.get("stars")
	if in_stars is Array:
		for i in mini((in_stars as Array).size(), stars.size()):
			stars[i] = clampi(_int(in_stars[i], 0), 0, 3)
	stars[0] = 0
	# a level with stars is beaten, so the next one must be open
	for i in range(1, MAX_LEVEL + 1):
		if int(stars[i]) > 0:
			d["unlocked"] = maxi(int(d["unlocked"]), mini(i + 1, MAX_LEVEL))
	var best_in: Variant = src.get("best")
	if best_in is Dictionary:
		for k in (best_in as Dictionary).keys():
			var lv := str(k).to_int()
			if lv >= 1 and lv <= MAX_LEVEL:
				d["best"][str(lv)] = maxi(0, _int(best_in[k], 0))
	d["coins"] = clampi(_int(src.get("coins"), int(d["coins"])), 0, MAX_COINS)
	var bo: Variant = src.get("boosters")
	if bo is Dictionary:
		for k in BOOSTER_PRICES.keys():
			if (bo as Dictionary).has(k):
				d["boosters"][k] = clampi(_int(bo[k], 0), 0, MAX_BOOSTERS)
	var stats_in: Variant = src.get("stats")
	if stats_in is Dictionary:
		for k in (stats_in as Dictionary).keys():
			d["stats"][str(k)] = maxi(0, _int(stats_in[k], 0))
	var ach_in: Variant = src.get("ach")
	if ach_in is Dictionary:
		for a in ACHIEVEMENTS:
			var v := str((ach_in as Dictionary).get(a["id"], ""))
			if v == "ready" or v == "claimed":
				d["ach"][a["id"]] = v
	var daily_in: Variant = src.get("daily")
	if daily_in is Dictionary:
		var last := str((daily_in as Dictionary).get("last", ""))
		if _valid_date(last):
			d["daily"]["last"] = last
			d["daily"]["streak"] = maxi(0, _int(daily_in.get("streak"), 0))
	var set_in: Variant = src.get("settings")
	if set_in is Dictionary:
		var st: Dictionary = d["settings"]
		for k in st.keys():
			if not (set_in as Dictionary).has(k):
				continue
			var v: Variant = set_in[k]
			if st[k] is bool and v is bool:
				st[k] = v
			elif st[k] is float and (v is float or v is int):
				st[k] = clampf(float(v), 0.0, 1.0)
	return d


static func _int(v: Variant, fallback: int) -> int:
	if v is int:
		return v
	if v is float and is_finite(v):
		return int(v)
	return fallback


static func _valid_date(s: String) -> bool:
	if s.length() != 10 or s[4] != "-" or s[7] != "-":
		return false
	var m := s.substr(5, 2).to_int()
	var day := s.substr(8, 2).to_int()
	return s.substr(0, 4).to_int() >= 2000 and m >= 1 and m <= 12 and day >= 1 and day <= 31


## Writes the save now: temp file → keep the old save as .bak → swap in.
func save_game() -> void:
	_save_queued = false
	if not _loaded or not data.has("settings"):
		return # never let an unloaded/empty state overwrite real progress
	data["version"] = SAVE_VERSION
	var body := JSON.stringify(data)
	var tmp := save_path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		push_warning("Could not write save file (%s)" % error_string(FileAccess.get_open_error()))
		return
	f.store_string("%s %d %s\n%s" % [HEADER, SAVE_VERSION, body.md5_text(), body])
	f.close()
	if _read_save(tmp) == null:
		push_warning("Save verification failed; keeping the previous save")
		return
	if _read_save(save_path) != null:
		DirAccess.remove_absolute(backup_path())
		DirAccess.rename_absolute(save_path, backup_path())
	DirAccess.rename_absolute(tmp, save_path)


## Coalesces several changes in one frame (e.g. a reward that grants coins
## and boosters) into a single write.
func queue_save() -> void:
	if _save_queued:
		return
	_save_queued = true
	save_game.call_deferred()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_APPLICATION_PAUSED \
			or what == NOTIFICATION_PREDELETE:
		if _save_queued:
			save_game()


# ---------------------------------------------------------------- in-level resume

## Snapshot of an unfinished level, so a phone killing the app in the
## background never costs the player their run.
func resume_path() -> String:
	return save_path.get_basename() + "_resume.json"


func save_resume(snap: Dictionary) -> void:
	var body := JSON.stringify(snap)
	var f := FileAccess.open(resume_path() + ".tmp", FileAccess.WRITE)
	if f == null:
		return
	f.store_string("%s %d %s\n%s" % [HEADER, SAVE_VERSION, body.md5_text(), body])
	f.close()
	DirAccess.rename_absolute(resume_path() + ".tmp", resume_path())


## The saved snapshot, or {} if there is none (or it is damaged/stale).
func load_resume() -> Dictionary:
	var got: Variant = _read_save(resume_path())
	if not got is Dictionary:
		return {}
	var lv := _int((got as Dictionary).get("level"), 0)
	if lv < 1 or lv > unlocked() or not (got as Dictionary).has("cells"):
		return {}
	return got


func clear_resume() -> void:
	if FileAccess.file_exists(resume_path()):
		DirAccess.remove_absolute(resume_path())


# ---------------------------------------------------------------- settings

func setting(key: String) -> Variant:
	return (data["settings"] as Dictionary).get(key)


func set_setting(key: String, value: Variant) -> void:
	(data["settings"] as Dictionary)[key] = value
	queue_save()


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
	queue_save()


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
	queue_save()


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
	if last != "" and _day_number(today) < _day_number(last):
		# the device clock went backwards: no new claim until it catches up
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
	queue_save()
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
	clear_resume()
	save_game()
	coins_changed.emit(coins())
	boosters_changed.emit()
