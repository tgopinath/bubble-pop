extends Translation
## Looks a drawn text up in the dictionary: the whole text, then patterns with
## values ("{0} coins"), then the pieces between line breaks, tags, dots and numbers.

var _d: Dictionary
var _upper := {}               # "PLAY" also finds "Play"
var _pats: Array = []          # [letters, longest word, english, translated, RegEx or null, values after a letter]
var _cache := {}
var _split := RegEx.create_from_string("\\n|\\[/?[a-z_]+(?:=[^\\]]*)?\\]|\\s+[·•|]\\s+|^\\s*[·•|]\\s+|\\s+[·•|]\\s*$")
var _number := RegEx.create_from_string("\\s*[/:]\\s+|\\s+/\\s*|\\d[\\d.,:%×x/]*")
var _hole := RegEx.create_from_string("\\{(\\d+)\\}")
var _spec := RegEx.create_from_string("%[-+0]*\\d*(?:\\.\\d+)?[dsf]")
var _latin := RegEx.create_from_string("[A-Za-z]{2}")
var _digit := RegEx.create_from_string("\\d")
var _edges := RegEx.create_from_string("^([^A-Za-z{]*)(.*?)([^A-Za-z)}]*)$")
var _plural := RegEx.create_from_string("^(s|es|ies|y)?$")
var _log := OS.get_environment("LANG_MISS")   # tests: file that collects texts with no translation


func setup(d: Dictionary) -> void:
	_d = d
	for k: String in d:
		var up := k.to_upper()
		if not _upper.has(up):
			_upper[up] = d[k]
		if not k.contains("{"):
			continue
		var lits := _lits(k)
		var n := 0
		var word := ""
		for l in lits:
			for ch in l:
				n += int(ch.to_lower() != ch.to_upper())
			if l.strip_edges().length() > word.length():
				word = l.strip_edges()
		if n >= 2:
			_pats.append([n, word, k, d[k], null, []])
	_pats.sort_custom(func(a, b): return a[0] > b[0])


func _lits(k: String) -> PackedStringArray:
	return _hole.sub(k, "\u0001", true).split("\u0001")


func _get_message(src: StringName, _context: StringName) -> StringName:
	var s := String(src)
	if _cache.has(s):
		return _cache[s]
	var out := ""
	if s.length() < 1500 and _latin.search(s):
		out = _text(s)
		if out == "" and _log != "":
			_note(s)
	elif locale.begins_with("ar") and _digit.search(s):
		out = "\u200e" + s     # "16 / 150" alone would be drawn as "150 / 16"
	if _cache.size() > 4000:
		_cache.clear()
	_cache[s] = StringName(out)
	return _cache[s]


## The translation, or "" when nothing in the text is known.
func _text(s: String) -> String:
	var whole := _exact(s)
	if whole != "":
		return whole
	var out := ""
	var at := 0
	var any := false
	for m in _split.search_all(s):
		var t := _piece(s.substr(at, m.get_start() - at))
		any = any or t[1]
		out += t[0] + m.get_string()
		at = m.get_end()
	var last := _piece(s.substr(at))
	return out + last[0] if any or last[1] else ""


## [text, translated?] keeping the spaces around it.
func _piece(s: String) -> Array:
	var core := s.strip_edges()
	if core == "" or not _latin.search(core):
		return [s, false]
	var t := _find(core, 0)
	if t == "":
		return [s, false]
	var a := s.find(core)
	return [s.left(a) + t + s.substr(a + core.length()), true]


func _exact(s: String) -> String:
	if _d.has(s):
		return _d[s]
	var caps := s == s.to_upper()
	if caps and _upper.has(s):
		return String(_upper[s]).to_upper()
	var m := _edges.search(s)
	if m and m.get_string(2) != "" and m.get_string(2) != s \
			and not _digit.search(m.get_string(1) + m.get_string(3)):   # "Day 1" is for the pattern "Day {0}"
		var mid := m.get_string(2)
		if _d.has(mid):
			return m.get_string(1) + _d[mid] + m.get_string(3)
		if caps and _upper.has(mid):
			return m.get_string(1) + String(_upper[mid]).to_upper() + m.get_string(3)
	if s.contains("%"):
		return _format(s)
	return ""


## tr("%d coins") % n: finds "{0} coins" and puts the format specs back.
func _format(s: String) -> String:
	var specs := _spec.search_all(s)
	if specs.is_empty():
		return ""
	var key := ""
	var at := 0
	for i in specs.size():
		key += s.substr(at, specs[i].get_start() - at) + "{%d}" % i
		at = specs[i].get_end()
	key += s.substr(at)
	if not _d.has(key):
		return ""
	var t: String = _d[key]
	var last := -1
	for m in _hole.search_all(t):   # GDScript fills specs in order, so the order must be the same
		if int(m.get_string(1)) != last + 1:
			return ""
		last += 1
	if last + 1 != specs.size():
		return ""
	for i in specs.size():
		t = t.replace("{%d}" % i, specs[i].get_string())
	return t


func _find(s: String, depth: int) -> String:
	var r := _exact(s)
	if r != "":
		return r
	var caps := s == s.to_upper()
	for p in _pats:
		if not (s.contains(p[1]) or caps and s.containsn(p[1])):
			continue
		if p[4] == null:
			_compile(p)
		var m: RegExMatch = p[4].search(s)
		if m == null:
			continue
		var out: String = p[3]
		if caps and p[2] != String(p[2]).to_upper():
			out = out.to_upper()
		var vals := []
		for h in _hole.search_all(p[2]):
			var i := vals.size()
			var v := m.get_string(i + 1)
			if p[5][i] and _plural.search(v):
				v = ""
			elif depth < 2 and _latin.search(v):
				var t := _find(v, depth + 1)
				if t != "":
					v = t
			vals.append(v)
		var done := ""
		var at := 0
		for h in _hole.search_all(out):
			var i := int(h.get_string(1))
			done += out.substr(at, h.get_start() - at) + (vals[i] if i < vals.size() else "")
			at = h.get_end()
		return done + out.substr(at)
	# "Level 5": every word around the numbers must be known
	var out := ""
	var at := 0
	var hit := false
	var cuts := _number.search_all(s)
	if cuts.is_empty():
		return ""
	for k in cuts.size() + 1:
		var to: int = cuts[k].get_start() if k < cuts.size() else s.length()
		var part := s.substr(at, to - at)
		if _latin.search(part):
			var core := part.strip_edges()
			var t := _exact(core)
			if t == "":
				return ""
			part = part.replace(core, t)
			hit = true
		out += part
		if k < cuts.size():
			out += cuts[k].get_string()
			at = cuts[k].get_end()
	return out if hit else ""


func _compile(p: Array) -> void:
	var lits := _lits(p[2])
	var src := ""
	for i in lits.size():
		var l := lits[i]
		for ch in l:
			src += "\\" + ch if ch in ".*+?^${}()|[]\\/-" else ch
		if i < lits.size() - 1:
			src += "(.*?)"
			p[5].append(l != "" and l.right(1).to_lower() != l.right(1).to_upper())
	p[4] = RegEx.create_from_string("(?i)^" + src + "$" if p[2] != String(p[2]).to_upper() else "^" + src + "$")


func _note(s: String) -> void:
	var f := FileAccess.open(_log, FileAccess.READ_WRITE if FileAccess.file_exists(_log) else FileAccess.WRITE)
	if f:
		f.seek_end()
		f.store_line(JSON.stringify(s))
