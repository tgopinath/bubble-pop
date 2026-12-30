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
## v3: 2,100 levels, story progress, home rebuilding, on-device leaderboards.
const SAVE_VERSION := 3
const HEADER_TAG := "#BUBBLEPOP"
const TMP_EXT := ".tmp"
const BAK_EXT := ".bak"
const CORRUPT_EXT := ".corrupt"
const MAX_COINS := 99999999
const MAX_BOOSTERS := 999
const MAX_LEVEL := LevelGen.MAX_LEVEL
## Leaderboards: players on this device (pass-the-phone), rows per table, weeks kept.
const MAX_PLAYERS := 8
const MAX_NAME := 14
const LB_ROWS := 10
const LB_WEEKS := 8
const LB_WIN_NAMES := 24 # friends-match tally keeps this many names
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
## Story cards pop up in levels (tests that drive levels switch this off).
var story_cards := true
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
		# story: highest chapter whose opening / closing card has been shown
		"story": {"intro": -1, "outro": -1},
		# home rebuilding: steps built per area (Home.AREAS), paid for with stars
		"home": {},
		# on-device leaderboards: players, who's playing, per-level and weekly bests
		# ... and "Play with friends" match wins and matches played, by name
		"lb": {"players": ["Player 1"], "cur": "Player 1", "levels": {}, "weeks": {}, "wins": {}},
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
	if v < 3:
		# v2 -> v3: the level count grows to MAX_LEVEL (the stars array is
		# padded by _sanitize); story, home and leaderboards start fresh, but a
		# player already past chapter finales has those story cards marked seen
		# (they'd otherwise all pop up at once).
		var st: Variant = d.get("stars")
		var seen := -1
		if st is Array:
			for ch in Story.chapters(300):
				var fin := Story.finale_level(ch)
				if fin < (st as Array).size() and _as_int(st[fin], 0) > 0:
					seen = ch
		d["story"] = {"intro": seen + 1 if seen >= 0 else -1, "outro": seen}
		v = 3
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
	var story := {"intro": -1, "outro": -1}
	var src_st: Variant = data.get("story")
	if src_st is Dictionary:
		var top := Story.chapters(MAX_LEVEL) - 1
		for key in ["intro", "outro"]:
			story[key] = clampi(_as_int((src_st as Dictionary).get(key), -1), -1, top)
	data["story"] = story
	var home := {}
	var src_h: Variant = data.get("home")
	if src_h is Dictionary:
		for a in Home.AREAS:
			var id := str(a["id"])
			var n := clampi(_as_int((src_h as Dictionary).get(id), 0), 0, (a["steps"] as Array).size())
			if n > 0:
				home[id] = n
	data["home"] = home
	data["lb"] = _sanitize_lb(data.get("lb"))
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
	lb_record(level, score)
	add_coins(reward) # also saves
	GlobalBoards.level_won() # global boards: stars, levels won, this week's points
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


# ---------------------------------------------------------------- story

## Chapter cards: the opening card shows once per chapter, the closing card
## once when its friend is freed.
func story_intro_due(ch: int) -> bool:
	return story_cards and int(data["story"]["intro"]) < ch


func mark_story_intro(ch: int) -> void:
	if int(data["story"]["intro"]) < ch:
		data["story"]["intro"] = ch
		save_game()


func story_outro_due(ch: int) -> bool:
	return story_cards and int(data["story"]["outro"]) < ch and friend_freed(ch)


func mark_story_outro(ch: int) -> void:
	if int(data["story"]["outro"]) < ch:
		data["story"]["outro"] = ch
		save_game()


## A chapter's friend is free once its finale level has been won.
func friend_freed(ch: int) -> bool:
	return stars_for(Story.finale_level(ch)) > 0


func friends_freed() -> int:
	var n := 0
	for ch in Story.chapters(MAX_LEVEL):
		if friend_freed(ch):
			n += 1
	return n


# ---------------------------------------------------------------- home rebuilding

func home_built(area_id: String) -> int:
	return int((data["home"] as Dictionary).get(area_id, 0))


func home_steps_built() -> int:
	var n := 0
	for a in Home.AREAS:
		n += home_built(str(a["id"]))
	return n


func home_stars_spent() -> int:
	var t := 0
	for a in Home.AREAS:
		t += Home.cost_of(str(a["id"]), home_built(str(a["id"])))
	return t


## Stars earned in levels and not yet spent on the home.
func home_stars() -> int:
	return maxi(0, total_stars() - home_stars_spent())


## The next step of an area as [title, cost], or [] when the area is finished.
func home_next(area_id: String) -> Array:
	var a := Home.area(area_id)
	if a.is_empty():
		return []
	var steps: Array = a["steps"]
	var b := home_built(area_id)
	return steps[b] if b < steps.size() else []


func home_can_build_any() -> bool:
	for a in Home.AREAS:
		var nx := home_next(str(a["id"]))
		if not nx.is_empty() and int(nx[1]) <= home_stars():
			return true
	return false


## Builds the next step of an area if the player has the stars. Saved at once.
func home_build(area_id: String) -> bool:
	var nx := home_next(area_id)
	if nx.is_empty() or int(nx[1]) > home_stars():
		return false
	(data["home"] as Dictionary)[area_id] = home_built(area_id) + 1
	add_stat("home_steps", 1)
	save_game()
	return true


# ---------------------------------------------------------------- leaderboards
## On-device only (no server): family members pass the phone and pick who's
## playing. Each level keeps everyone's best score; each week keeps everyone's
## best score per level, and the weekly table ranks the sum.

static func clean_name(raw: String) -> String:
	var out := ""
	for ch in raw.strip_edges():
		if ch.unicode_at(0) >= 32 and ch != "\"" and ch != "\\":
			out += ch
	while out.contains("  "):
		out = out.replace("  ", " ")
	return out.substr(0, MAX_NAME).strip_edges()


func lb_players() -> Array:
	return (data["lb"]["players"] as Array).duplicate()


func lb_current() -> String:
	return str(data["lb"]["cur"])


## Adds a player. Returns "" on success or the reason it was refused.
func lb_add_player(raw: String) -> String:
	var name := clean_name(raw)
	if name.is_empty():
		return "Type a name first"
	var players: Array = data["lb"]["players"]
	for p in players:
		if str(p).to_lower() == name.to_lower():
			return "%s is already playing" % name
	if players.size() >= MAX_PLAYERS:
		return "Up to %d players" % MAX_PLAYERS
	players.append(name)
	data["lb"]["cur"] = name
	save_game()
	return ""


func lb_set_current(name: String) -> bool:
	if not (data["lb"]["players"] as Array).has(name):
		return false
	data["lb"]["cur"] = name
	save_game()
	return true


## Removes a player and their scores (at least one player always stays).
func lb_remove_player(name: String) -> bool:
	var players: Array = data["lb"]["players"]
	if not players.has(name) or players.size() <= 1:
		return false
	players.erase(name)
	for lv in (data["lb"]["levels"] as Dictionary).keys():
		var rows: Array = data["lb"]["levels"][lv]
		for i in range(rows.size() - 1, -1, -1):
			if str(rows[i][0]) == name:
				rows.remove_at(i)
	for wk in (data["lb"]["weeks"] as Dictionary).keys():
		(data["lb"]["weeks"][wk] as Dictionary).erase(name)
	(data["lb"]["wins"] as Dictionary).erase(name)
	if lb_current() == name:
		data["lb"]["cur"] = players[0]
	save_game()
	return true


## Records a winning score for the current player (or `who`). Not saved here:
## complete_level() saves straight after.
func lb_record(level: int, score: int, today: String = "", who: String = "") -> void:
	if today == "":
		today = Time.get_date_string_from_system()
	var name := who if who != "" else lb_current()
	var levels: Dictionary = data["lb"]["levels"]
	var key := str(level)
	var rows: Array = levels.get(key, [])
	var found := false
	for r in rows:
		if str(r[0]) == name:
			found = true
			if score > int(r[1]):
				r[1] = score
				r[2] = today
	if not found:
		rows.append([name, score, today])
	rows.sort_custom(func(a: Array, b: Array) -> bool: return int(a[1]) > int(b[1]))
	levels[key] = rows.slice(0, LB_ROWS)
	var weeks: Dictionary = data["lb"]["weeks"]
	var wk := str(week_of(today))
	if not weeks.has(wk):
		weeks[wk] = {}
	var mine: Dictionary = (weeks[wk] as Dictionary).get(name, {})
	mine[key] = maxi(int(mine.get(key, 0)), score)
	weeks[wk][name] = mine
	# keep the most recent weeks only
	var wks: Array = weeks.keys()
	wks.sort_custom(func(a: String, b: String) -> bool: return int(a) > int(b))
	for old in wks.slice(LB_WEEKS):
		weeks.erase(old)


## [{name, score, date}] best first.
func lb_level_table(level: int) -> Array:
	var out: Array = []
	for r in (data["lb"]["levels"] as Dictionary).get(str(level), []):
		out.append({"name": str(r[0]), "score": int(r[1]), "date": str(r[2])})
	return out


## [{name, points, levels}] for the week of `today`: points = the sum of each
## player's best score on every level they won that week.
func lb_week_table(today: String = "") -> Array:
	if today == "":
		today = Time.get_date_string_from_system()
	var wk: Dictionary = (data["lb"]["weeks"] as Dictionary).get(str(week_of(today)), {})
	var out: Array = []
	for name in wk.keys():
		var pts := 0
		for lv in (wk[name] as Dictionary).keys():
			pts += int(wk[name][lv])
		out.append({"name": str(name), "points": pts, "levels": (wk[name] as Dictionary).size()})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a["points"]) > int(b["points"]) or (int(a["points"]) == int(b["points"]) and str(a["name"]) < str(b["name"])))
	return out


## 1-based place of a player in a level's table, or 0.
func lb_rank(level: int, name: String = "") -> int:
	if name == "":
		name = lb_current()
	var t := lb_level_table(level)
	for i in t.size():
		if str(t[i]["name"]) == name:
			return i + 1
	return 0


## "Play with friends": records a finished match. Every player gets a match
## played; the winners (several on a full tie) get a win. Saved straight away.
func lb_record_match(names: Array, winners: Array) -> void:
	var wins: Dictionary = data["lb"]["wins"]
	for raw in names:
		var n := clean_name(str(raw))
		if n == "":
			continue
		var w: Array = wins.get(n, [0, 0])
		w[1] = int(w[1]) + 1
		if winners.has(raw) or winners.has(n):
			w[0] = int(w[0]) + 1
		wins[n] = w
	data["lb"]["wins"] = _trim_wins(wins)
	save_game()


## [{name, wins, played}] most wins first (then fewest matches, then name).
func lb_wins_table() -> Array:
	var out: Array = []
	var wins: Dictionary = data["lb"]["wins"]
	for n in wins.keys():
		out.append({"name": str(n), "wins": int(wins[n][0]), "played": int(wins[n][1])})
	out.sort_custom(_wins_before)
	return out


static func _wins_before(a: Dictionary, b: Dictionary) -> bool:
	if int(a["wins"]) != int(b["wins"]):
		return int(a["wins"]) > int(b["wins"])
	if int(a["played"]) != int(b["played"]):
		return int(a["played"]) < int(b["played"])
	return str(a["name"]) < str(b["name"])


## Keeps the LB_WIN_NAMES names with the most wins.
static func _trim_wins(wins: Dictionary) -> Dictionary:
	if wins.size() <= LB_WIN_NAMES:
		return wins
	var rows: Array = []
	for n in wins.keys():
		rows.append({"name": str(n), "wins": int(wins[n][0]), "played": int(wins[n][1])})
	rows.sort_custom(_wins_before)
	var out := {}
	for r in rows.slice(0, LB_WIN_NAMES):
		out[r["name"]] = [r["wins"], r["played"]]
	return out


func _sanitize_lb(src: Variant) -> Dictionary:
	var lb := {"players": [], "cur": "", "levels": {}, "weeks": {}, "wins": {}}
	if src is Dictionary:
		var s: Dictionary = src
		if s.get("players") is Array:
			for p in s["players"]:
				var n := clean_name(str(p)) if p is String else ""
				if n != "" and not (lb["players"] as Array).has(n) and (lb["players"] as Array).size() < MAX_PLAYERS:
					(lb["players"] as Array).append(n)
		if s.get("levels") is Dictionary:
			for k in (s["levels"] as Dictionary).keys():
				var lv := _as_int(k, 0)
				if lv < 1 or lv > MAX_LEVEL or not s["levels"][k] is Array:
					continue
				var rows: Array = []
				for r in s["levels"][k]:
					if r is Array and (r as Array).size() >= 3 and r[0] is String:
						var n := clean_name(str(r[0]))
						if n != "":
							rows.append([n, clampi(_as_int(r[1], 0), 0, 100000000), str(r[2]) if _valid_date(str(r[2])) else ""])
				rows.sort_custom(func(a: Array, b: Array) -> bool: return int(a[1]) > int(b[1]))
				if not rows.is_empty():
					lb["levels"][str(lv)] = rows.slice(0, LB_ROWS)
		if s.get("weeks") is Dictionary:
			for wk in (s["weeks"] as Dictionary).keys():
				if not str(wk).is_valid_int() or not s["weeks"][wk] is Dictionary:
					continue
				var wd := {}
				for n in (s["weeks"][wk] as Dictionary).keys():
					if not s["weeks"][wk][n] is Dictionary:
						continue
					var cn := clean_name(str(n))
					if cn != "":
						wd[cn] = _int_dict(s["weeks"][wk][n], 0, 100000000)
				lb["weeks"][str(int(wk))] = wd
		if s.get("wins") is Dictionary:
			var wins := {}
			for n in (s["wins"] as Dictionary).keys():
				var e: Variant = s["wins"][n]
				var cn := clean_name(str(n)) if n is String else ""
				if cn == "" or not e is Array or (e as Array).size() < 2:
					continue
				var played := clampi(_as_int(e[1], 0), 0, 1000000)
				if played > 0:
					wins[cn] = [clampi(_as_int(e[0], 0), 0, played), played]
			lb["wins"] = _trim_wins(wins)
	if (lb["players"] as Array).is_empty():
		lb["players"] = ["Player 1"]
	var cur := clean_name(str((src as Dictionary).get("cur", ""))) if src is Dictionary else ""
	lb["cur"] = cur if (lb["players"] as Array).has(cur) else lb["players"][0]
	return lb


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
	# the family's player names stay; their scores go with the progress
	var keep_players: Array = lb_players()
	var keep_cur := lb_current()
	data = _defaults()
	data["settings"] = keep
	data["iap"] = keep_iap
	data["lb"]["players"] = keep_players
	data["lb"]["cur"] = keep_cur
	current_level = 1
	clear_resume()
	save_game()
	coins_changed.emit(coins())
	boosters_changed.emit()
