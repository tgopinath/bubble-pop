extends Node
## Persistent player data (local JSON save, works fully offline).
## Progress, stars, coins, boosters, stats, achievements, daily streak and
## settings, saved crash-safely (see save_game) in a versioned, checksummed format.

signal coins_changed(value: int)
signal boosters_changed
signal achievement_unlocked(title: String)

const SAVE_PATH := "user://bubblepop_save.json"
## v1: plain JSON. v2: "#BUBBLEPOP <version> <md5>" header line + JSON body,
## save sequence numbers, backup file, screen-shake setting.
const SAVE_VERSION := 2
const HEADER_TAG := "#BUBBLEPOP"
const TMP_EXT := ".tmp"
const BAK_EXT := ".bak"
const CORRUPT_EXT := ".corrupt"
const MAX_COINS := 99999999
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
## "new" (no save yet), "ok", "recovered" (from backup/temp) or "reset" (all copies damaged)
var load_status := "new"
var saves_written := 0
## Set by changes that don't save immediately (stats during play); see flush().
var _dirty := false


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
		"seq": 0,
		"created": Time.get_date_string_from_system(),
		"unlocked": 1,
		"stars": stars,
		"best": {},
		"coins": 300,
		"boosters": {"bomb": 2, "rainbow": 2, "lightning": 1, "fire": 1},
		"stats": {},
		"ach": {},
		"daily": {"last": "", "streak": 0},
		# weekly event: week number (days since epoch of its Monday / 7) and levels won that week
		"event": {"week": -1, "done": [], "claimed": false},
		# in-app purchases: tokens already granted (so a purchase is never
		# granted twice) and one-time products the player owns
		"iap": {"granted": [], "owned": []},
		"settings": {
			"music": true, "sfx": true, "music_vol": 0.6, "sfx_vol": 0.9,
			"vibration": true, "colorblind": false, "aim_guide": true, "shake": true,
		},
	}


## Load order: the main file, its backup and a leftover temp file (from a crash
## mid-save) are all read and verified; the valid one with the highest save
## sequence number wins. A damaged main file is kept as <save>.corrupt.
func load_game() -> void:
	data = _defaults()
	load_status = "new"
	var best_data: Variant = null
	var best_seq := -1
	var best_src := ""
	var main_bad := false
	for path in [save_path, save_path + BAK_EXT, save_path + TMP_EXT]:
		if not FileAccess.file_exists(path):
			continue
		var parsed: Variant = read_save_file(path)
		if parsed == null:
			if path == save_path:
				main_bad = true
			continue
		var seq := int((parsed as Dictionary).get("seq", 0))
		if seq > best_seq:
			best_seq = seq
			best_data = parsed
			best_src = path
	if main_bad:
		DirAccess.remove_absolute(save_path + CORRUPT_EXT)
		DirAccess.copy_absolute(save_path, save_path + CORRUPT_EXT)
	if best_data != null:
		var loaded: Dictionary = best_data
		_migrate(loaded)
		_merge(data, loaded)
		load_status = "ok" if best_src == save_path else "recovered"
	elif main_bad:
		load_status = "reset"
	_sanitize()
	if load_status == "recovered" or load_status == "reset":
		push_warning("Save file missing or damaged; %s" % ("restored from " + best_src.get_file() if best_src != "" else "starting fresh"))
		save_game() # rewrite a clean main file straight away


## Reads and verifies one save file. Returns the data Dictionary, or null when
## the file is missing, truncated, fails its checksum or isn't a save at all.
## Accepts the v1 format (plain JSON, no header) for migration.
static func read_save_file(path: String) -> Variant:
	var text := FileAccess.get_file_as_string(path)
	if text.is_empty():
		return null
	var body := text
	if text.begins_with(HEADER_TAG):
		var nl := text.find("\n")
		if nl < 0:
			return null
		var header := text.substr(0, nl).split(" ", false)
		body = text.substr(nl + 1)
		if header.size() < 3 or header[2] != body.md5_text():
			return null
	elif not text.begins_with("{"):
		return null
	var json := JSON.new() # instance parse: reports failure without logging an engine error
	if json.parse(body) != OK:
		return null
	return json.data if json.data is Dictionary else null


## Upgrades older save layouts in place. Each step bumps "version" by one.
func _migrate(d: Dictionary) -> void:
	var v := int(d.get("version", 1))
	if v > SAVE_VERSION:
		push_warning("Save is from a newer version (%d); loading what we understand" % v)
		return
	if v < 2:
		# v1 -> v2: checksummed envelope, save sequence numbers, creation date,
		# screen-shake setting. Old keys keep their meaning.
		d["seq"] = int(d.get("seq", 0))
		if not d.has("created"):
			d["created"] = Time.get_date_string_from_system()
		v = 2
	d["version"] = v


func _merge(dst: Dictionary, src: Dictionary) -> void:
	for k in src.keys():
		if dst.has(k) and dst[k] is Dictionary and src[k] is Dictionary:
			_merge(dst[k], src[k])
		else:
			dst[k] = src[k]


## Coerces every field to its expected type and range, so a hand-edited or
## partly damaged (but checksum-valid, e.g. v1) save can never break the game.
func _sanitize() -> void:
	var df := _defaults()
	data["version"] = SAVE_VERSION
	data["seq"] = maxi(0, _as_int(data.get("seq"), 0))
	data["created"] = str(data.get("created", df["created"]))
	data["unlocked"] = clampi(_as_int(data.get("unlocked"), 1), 1, MAX_LEVEL)
	data["coins"] = clampi(_as_int(data.get("coins"), 0), 0, MAX_COINS)
	var stars: Array = df["stars"]
	var src_stars: Variant = data.get("stars")
	if src_stars is Array:
		for i in mini((src_stars as Array).size(), stars.size()):
			stars[i] = clampi(_as_int(src_stars[i], 0), 0, 3)
	data["stars"] = stars
	# a level with stars is beaten, so the one after it must be open
	for i in range(MAX_LEVEL, 0, -1):
		if int(stars[i]) > 0:
			data["unlocked"] = maxi(int(data["unlocked"]), mini(i + 1, MAX_LEVEL))
			break
	data["best"] = _int_dict(data.get("best"), 0, 100000000)
	var boosters := {}
	var src_b: Variant = data.get("boosters")
	for k in BOOSTER_PRICES.keys():
		var n: Variant = src_b.get(k) if src_b is Dictionary else null
		boosters[k] = clampi(_as_int(n, 0), 0, MAX_BOOSTERS)
	data["boosters"] = boosters
	data["stats"] = _int_dict(data.get("stats"), 0, 2000000000)
	var ach := {}
	var src_a: Variant = data.get("ach")
	if src_a is Dictionary:
		for k in (src_a as Dictionary).keys():
			var st := str(src_a[k])
			if st == "ready" or st == "claimed":
				ach[str(k)] = st
	data["ach"] = ach
	var daily := {"last": "", "streak": 0}
	var src_d: Variant = data.get("daily")
	if src_d is Dictionary:
		var last := str((src_d as Dictionary).get("last", ""))
		daily["last"] = last if _valid_date(last) else ""
		daily["streak"] = clampi(_as_int(src_d.get("streak"), 0), 0, 100000)
	data["daily"] = daily
	var ev := {"week": -1, "done": [], "claimed": false}
	var src_e: Variant = data.get("event")
	if src_e is Dictionary:
		ev["week"] = clampi(_as_int((src_e as Dictionary).get("week"), -1), -1, 1000000)
		var dn: Variant = (src_e as Dictionary).get("done")
		if dn is Array:
			for x in dn:
				var lv := _as_int(x, 0)
				if lv >= 1 and lv <= MAX_LEVEL and not (ev["done"] as Array).has(lv):
					(ev["done"] as Array).append(lv)
		ev["claimed"] = bool((src_e as Dictionary).get("claimed", false)) == true
		if (src_e as Dictionary).has("open"):
			ev["open"] = clampi(_as_int((src_e as Dictionary).get("open"), 1), 1, MAX_LEVEL)
	data["event"] = ev
	var iap := {"granted": [], "owned": []}
	var src_i: Variant = data.get("iap")
	if src_i is Dictionary:
		for key in ["granted", "owned"]:
			var arr: Variant = (src_i as Dictionary).get(key)
			if arr is Array:
				for t in arr:
					if t is String and not (t as String).is_empty() and (t as String).length() < 512:
						iap[key].append(t)
		# keep only the most recent tokens; Play never redelivers old consumed ones
		iap["granted"] = iap["granted"].slice(-200)
	data["iap"] = iap
	var settings: Dictionary = df["settings"]
	var src_s: Variant = data.get("settings")
	if src_s is Dictionary:
		for k in settings.keys():
			if not (src_s as Dictionary).has(k):
				continue
			var v: Variant = src_s[k]
			if settings[k] is bool:
				if v is bool:
					settings[k] = v
				elif v is float or v is int:
					settings[k] = v != 0
			elif v is float or v is int:
				settings[k] = clampf(float(v), 0.0, 1.0)
	data["settings"] = settings


static func _as_int(v: Variant, fallback: int) -> int:
	if v is int or v is float:
		var f := float(v)
		if is_nan(f) or is_inf(f):
			return fallback
		return int(clampf(f, -2147483648.0, 2147483647.0))
	if v is String and (v as String).is_valid_int():
		return (v as String).to_int()
	return fallback


static func _int_dict(v: Variant, lo: int, hi: int) -> Dictionary:
	var out := {}
	if v is Dictionary:
		for k in (v as Dictionary).keys():
			out[str(k)] = clampi(_as_int(v[k], lo), lo, hi)
	return out


static func _valid_date(s: String) -> bool:
	if s.length() != 10 or s[4] != "-" or s[7] != "-":
		return false
	return s.substr(0, 4).is_valid_int() and s.substr(5, 2).is_valid_int() and s.substr(8, 2).is_valid_int()


## Crash-safe save: write a checksummed temp file, flush and verify it, move
## the current save to .bak, then rename the temp file into place. A crash at
## any point leaves at least one complete, verifiable copy for load_game().
func save_game() -> bool:
	data["version"] = SAVE_VERSION
	data["seq"] = int(data.get("seq", 0)) + 1
	var body := JSON.stringify(data)
	var text := "%s %d %s\n%s" % [HEADER_TAG, SAVE_VERSION, body.md5_text(), body]
	var tmp := save_path + TMP_EXT
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		push_warning("Could not write save file (%s)" % error_string(FileAccess.get_open_error()))
		return false
	f.store_string(text)
	f.flush()
	var err := f.get_error()
	f.close()
	if err != OK or FileAccess.get_file_as_string(tmp) != text:
		push_warning("Save write failed verification; keeping the previous save")
		DirAccess.remove_absolute(tmp)
		return false
	if FileAccess.file_exists(save_path):
		DirAccess.remove_absolute(save_path + BAK_EXT)
		DirAccess.rename_absolute(save_path, save_path + BAK_EXT)
	if DirAccess.rename_absolute(tmp, save_path) != OK:
		# some filesystems refuse rename; copying still leaves .bak as a fallback
		if DirAccess.copy_absolute(tmp, save_path) != OK:
			push_warning("Could not move the save into place")
			return false
		DirAccess.remove_absolute(tmp)
	saves_written += 1
	_dirty = false
	return true


## Saves only if something changed since the last save (scene changes,
## leaving a level, the app going to the background).
func flush() -> void:
	if _dirty:
		save_game()


# ---------------------------------------------------------------- in-level resume

## Snapshot of an unfinished level, so a phone killing the app in the
## background never costs the player their run. Same checksummed format as
## the main save; kept in its own file so a bad snapshot can't touch progress.
func resume_path() -> String:
	return save_path.get_basename() + "_resume.json"


func save_resume(snap: Dictionary) -> void:
	var body := JSON.stringify(snap)
	var tmp := resume_path() + TMP_EXT
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return
	f.store_string("%s %d %s\n%s" % [HEADER_TAG, SAVE_VERSION, body.md5_text(), body])
	f.flush()
	f.close()
	DirAccess.remove_absolute(resume_path())
	DirAccess.rename_absolute(tmp, resume_path())


## The saved snapshot, or {} if there is none, or it is damaged or stale.
func load_resume() -> Dictionary:
	if not FileAccess.file_exists(resume_path()):
		return {}
	var got: Variant = read_save_file(resume_path())
	if not got is Dictionary:
		return {}
	var lv := _as_int((got as Dictionary).get("level"), 0)
	if lv < 1 or lv > unlocked() or not (got as Dictionary).get("cells") is Array:
		return {}
	return got


func clear_resume() -> void:
	for p in [resume_path(), resume_path() + TMP_EXT]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)


# ---------------------------------------------------------------- settings

func setting(key: String) -> Variant:
	return (data["settings"] as Dictionary).get(key)


func set_setting(key: String, value: Variant) -> void:
	(data["settings"] as Dictionary)[key] = value
	save_game()


## Haptic pulse, honouring the Vibration setting. Returns whether it fired
## (on desktop it "fires" without a motor, so tests can check the setting).
func vibrate(ms: int) -> bool:
	if not bool(setting("vibration")):
		return false
	if OS.has_feature("mobile"):
		Input.vibrate_handheld(ms)
	return true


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
	event_level_won(level)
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
	_dirty = true
	_check_achievements()


func max_stat(key: String, v: int) -> void:
	if v > stat(key):
		(data["stats"] as Dictionary)[key] = v
		_dirty = true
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


# ---------------------------------------------------------------- weekly event
## Five levels a week, picked the same way on every device from the levels the
## player has already opened, with a seasonal name. Win all five for a chest.
const EVENT_SIZE := 5
const EVENT_REWARD := {"coins": 600, "bomb": 1, "rainbow": 1, "lightning": 1, "fire": 1, "icon": "gift", "label": "600 coins + 4 power bubbles"}
## Seasons by month (Pongal falls in January, Puthandu on 14 April, Deepavali in October or November).
const SEASONS := ["Pongal Harvest", "Spring Bloom", "Spring Bloom", "Puthandu Fest", "Summer Splash", "Monsoon Splash",
	"Monsoon Splash", "Monsoon Splash", "Monsoon Splash", "Festival of Lights", "Festival of Lights", "Margazhi Kolam"]


## Week number of the given date (weeks start on Monday).
static func week_of(date: String) -> int:
	# 1 Jan 1970 was a Thursday, so shift by 3 days to make weeks start on Monday
	return int(floor((_day_number(date) + 3) / 7.0))


static func season_of(date: String) -> String:
	var m := clampi(int(date.substr(5, 2)), 1, 12)
	return SEASONS[m - 1]


## Days left in the event week, counting today.
static func event_days_left(date: String) -> int:
	return (week_of(date) + 1) * 7 - 3 - _day_number(date)


## The five event levels for a week, given how far the player has got.
static func event_levels_for(week: int, open: int) -> Array:
	var pool := clampi(open, EVENT_SIZE, MAX_LEVEL)
	var rng := RandomNumberGenerator.new()
	rng.seed = week * 2654435761 + 97
	var out: Array = []
	var guard := 0
	while out.size() < EVENT_SIZE and guard < 500:
		guard += 1
		var lv := rng.randi_range(1, pool)
		if not out.has(lv):
			out.append(lv)
	out.sort()
	return out


## {week, season, levels, done, days_left, complete, claimed}
func event_status(today: String = "") -> Dictionary:
	if today == "":
		today = Time.get_date_string_from_system()
	var wk := week_of(today)
	var ev: Dictionary = data["event"]
	if int(ev["week"]) != wk:
		# a new week: pick levels from what is open now and keep them all week
		ev["week"] = wk
		ev["done"] = []
		ev["claimed"] = false
		ev["open"] = unlocked()
	var levels := event_levels_for(wk, int(ev.get("open", unlocked())))
	var done: Array = []
	for lv in levels:
		if (ev["done"] as Array).has(lv):
			done.append(lv)
	return {"week": wk, "season": season_of(today), "levels": levels, "done": done,
		"days_left": event_days_left(today), "complete": done.size() == levels.size(), "claimed": bool(ev["claimed"])}


func event_level_won(level: int, today: String = "") -> void:
	var st := event_status(today)
	if (st["levels"] as Array).has(level) and not (data["event"]["done"] as Array).has(level):
		(data["event"]["done"] as Array).append(level)


## Grants the chest once per week when all five are won. Returns the reward or {}.
func claim_event(today: String = "") -> Dictionary:
	var st := event_status(today)
	if not st["complete"] or st["claimed"]:
		return {}
	data["event"]["claimed"] = true
	grant(EVENT_REWARD)
	add_stat("events_won", 1)
	save_game()
	return EVENT_REWARD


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
	# device clock set back before the last claim (offline, no server time):
	# wait until the date catches up instead of handing out another reward
	if last != "" and _day_number(today) < _day_number(last):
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


# ---------------------------------------------------------------- purchases

func iap_granted(token: String) -> bool:
	return (data["iap"]["granted"] as Array).has(token)


func iap_owns(product_id: String) -> bool:
	return (data["iap"]["owned"] as Array).has(product_id)


## Records a purchase grant. Saved immediately: the grant must be on disk
## before the purchase is consumed, or a crash could lose it.
func iap_record(token: String, product_id: String, one_time: bool) -> void:
	var g: Array = data["iap"]["granted"]
	if not g.has(token):
		g.append(token)
		if g.size() > 200:
			g.pop_front()
	if one_time and not iap_owns(product_id):
		(data["iap"]["owned"] as Array).append(product_id)
	save_game()


func reset_progress() -> void:
	var keep: Dictionary = (data["settings"] as Dictionary).duplicate()
	# purchases are real money: a progress reset never takes them away
	var keep_iap: Dictionary = (data["iap"] as Dictionary).duplicate(true)
	data = _defaults()
	data["settings"] = keep
	data["iap"] = keep_iap
	current_level = 1
	clear_resume()
	save_game()
	coins_changed.emit(coins())
	boosters_changed.emit()
