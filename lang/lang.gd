extends Node
## Language choice (13 languages). Autoload "Lang".
##
## res://lang/<code>.json holds {"English": "translated"}. The dictionary becomes
## the TranslationServer's translation (lang_dict.gd), so every Label / Button text
## and every tr() call is translated by the engine when it is drawn, also text built
## from values. Node.text stays English in code. A Label whose text must stay as it
## is (a player's name) sets auto_translate_mode = AUTO_TRANSLATE_MODE_DISABLED.
##
## First run follows the device language; the pick is kept in user://language.cfg.
## Web: ?lang=xx in the page address wins and is remembered.

signal changed(code: String)

const LANGS := [["en", "English"], ["zh", "中文"], ["ja", "日本語"], ["es", "Español"], ["fr", "Français"],
	["de", "Deutsch"], ["pt", "Português"], ["ru", "Русский"], ["ar", "العربية"], ["hi", "हिन्दी"],
	["ta", "தமிழ்"], ["id", "Bahasa Indonesia"], ["ko", "한국어"]]
const FILE := "user://language.cfg"
## Subset Noto fonts with the letters our translations use (Google Fonts, OFL).
const FONT_DIR := "res://lang/fonts/"
const FONTS := {"zh": "NotoSansSC", "ja": "NotoSansJP", "ko": "NotoSansKR", "ar": "NotoSansArabic",
	"hi": "NotoSansDevanagari", "ta": "NotoSansTamil", "ru": "NotoSans"}

var code := "en"
var _translation: Translation
var _hooked: Array = []        # [font, embolden]


func _init() -> void:
	var c := _first()
	if c != "en":
		_load(c)
	code = c
	TranslationServer.set_locale(c)


func _ready() -> void:
	# Arabic text is shaped right to left, but the layout keeps its sides.
	get_tree().root.set_layout_direction(Window.LAYOUT_DIRECTION_LTR)


## The dictionary is a script object: let go of it before the engine shuts scripts down.
func _exit_tree() -> void:
	if _translation:
		TranslationServer.remove_translation(_translation)
		_translation = null


static func has(c: String) -> bool:
	return LANGS.any(func(l): return l[0] == c)


static func name_of(c: String) -> String:
	for l in LANGS:
		if l[0] == c:
			return l[1]
	return c


func current_name() -> String:
	return name_of(code)


func pick(c: String) -> void:
	if not has(c):
		return
	_save(c)
	if c == code:
		return
	if _translation:
		TranslationServer.remove_translation(_translation)
		_translation = null
	if c != "en":
		_load(c)
	code = c
	for h in _hooked:
		_set_fallbacks(h[0], h[1])
	TranslationServer.set_locale(c)
	changed.emit(c)


## Gives a font the letters of every language, the current one's font first
## (Chinese and Japanese draw some characters differently).
func hook(font: Font, embolden := 0.0) -> void:
	_hooked.append([font, embolden])
	_set_fallbacks(font, embolden)


func _set_fallbacks(font: Font, embolden: float) -> void:
	var order := FONTS.keys()
	if FONTS.has(code):
		order.erase(code)
		order.push_front(code)
	var list: Array[Font] = []
	for k in order:
		var path := "%s%s.ttf" % [FONT_DIR, FONTS[k]]
		if not ResourceLoader.exists(path):
			continue
		var f: Font = load(path)
		if embolden != 0.0:
			var v := FontVariation.new()
			v.base_font = f
			v.variation_embolden = embolden
			f = v
		list.append(f)
	font.fallbacks = list


func _first() -> String:
	if OS.has_feature("web"):
		var q = JavaScriptBridge.eval("(new URLSearchParams(location.search).get('lang')||'').slice(0,2).toLowerCase()", true)
		if q is String and has(q):
			_save(q)
			return q
	var env := OS.get_environment("GAME_LANG")   # tests and screenshots
	if has(env):
		return env
	var cfg := ConfigFile.new()
	if cfg.load(FILE) == OK:
		var s := String(cfg.get_value("language", "code", ""))
		if has(s):
			return s
	var d := OS.get_locale_language().to_lower().left(2)
	if d == "in":   # old Android code for Indonesian
		d = "id"
	return d if has(d) else "en"


func _save(c: String) -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("language", "code", c)
	cfg.save(FILE)


func _load(c: String) -> void:
	var raw := FileAccess.get_file_as_string("res://lang/%s.json" % c)
	var d = JSON.parse_string(raw)
	if not (d is Dictionary):
		return
	_translation = preload("res://lang/lang_dict.gd").new()
	_translation.locale = c
	_translation.setup(d)
	TranslationServer.add_translation(_translation)
