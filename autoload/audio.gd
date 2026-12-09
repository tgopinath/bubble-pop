extends Node
## Audio manager: Music + SFX buses, pooled players and procedurally
## synthesised (original) sound effects. Phase 1 ships the bus setup and UI
## click; Phase 6 adds the full effect set and background music.
## Any file at res://assets/audio/<name>.ogg or .wav overrides a synthesised sound.

const SR := 22050

var sfx: Dictionary = {}
var ready_done := false
var _players: Array[AudioStreamPlayer] = []
var _next := 0
var _last_play: Dictionary = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_setup_buses()
	for i in 10:
		var p := AudioStreamPlayer.new()
		p.bus = "SFX"
		add_child(p)
		_players.append(p)
	apply_settings()
	_generate()
	ready_done = true


func _setup_buses() -> void:
	for bus_name in ["Music", "SFX"]:
		if AudioServer.get_bus_index(bus_name) == -1:
			AudioServer.add_bus()
			var idx := AudioServer.bus_count - 1
			AudioServer.set_bus_name(idx, bus_name)
			AudioServer.set_bus_send(idx, "Master")


func apply_settings() -> void:
	var mi := AudioServer.get_bus_index("Music")
	var si := AudioServer.get_bus_index("SFX")
	AudioServer.set_bus_mute(mi, not bool(GameData.setting("music")))
	AudioServer.set_bus_volume_db(mi, linear_to_db(maxf(0.001, float(GameData.setting("music_vol")))))
	AudioServer.set_bus_mute(si, not bool(GameData.setting("sfx")))
	AudioServer.set_bus_volume_db(si, linear_to_db(maxf(0.001, float(GameData.setting("sfx_vol")))))


func play(sound: String, pitch: float = 1.0, vol_db: float = 0.0) -> void:
	if not ready_done or not sfx.has(sound) or not bool(GameData.setting("sfx")):
		return
	var now := Time.get_ticks_msec()
	if now - int(_last_play.get(sound, 0)) < 28:
		return
	_last_play[sound] = now
	var p := _players[_next]
	_next = (_next + 1) % _players.size()
	p.stream = sfx[sound]
	p.pitch_scale = pitch
	p.volume_db = vol_db
	p.play()


func _generate() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	sfx["click"] = _to_wav(_synth(0.05, 950.0, 650.0, 0.35, 0, 0.0, 2.5, 0.002, rng))
	# core gameplay feedback (Phase 2); the full set arrives in Phase 6
	sfx["shoot"] = _to_wav(_mix(_synth(0.16, 300.0, 900.0, 0.45, 0, 0.0, 2.5, 0.004, rng),
			_synth(0.08, 2000.0, 1200.0, 0.12, 0, 0.6, 2.0, 0.002, rng)))
	sfx["hit"] = _to_wav(_synth(0.1, 240.0, 140.0, 0.5, 0, 0.25, 3.0, 0.002, rng))
	sfx["pop"] = _to_wav(_mix(_synth(0.09, 650.0, 1500.0, 0.5, 0, 0.0, 2.2, 0.002, rng),
			_synth(0.03, 3000.0, 2000.0, 0.15, 0, 0.8, 2.0, 0.001, rng)))
	sfx["bump"] = _to_wav(_synth(0.07, 420.0, 300.0, 0.35, 1, 0.1, 3.0, 0.002, rng))
	# Phase 3 specials
	sfx["bomb"] = _to_wav(_mix(_synth(0.6, 110.0, 35.0, 0.75, 0, 0.0, 2.0, 0.003, rng),
			_synth(0.55, 400.0, 100.0, 0.6, 0, 0.9, 2.4, 0.002, rng)))
	sfx["zap"] = _to_wav(_mix(_synth(0.32, 1600.0, 220.0, 0.35, 2, 0.0, 1.8, 0.002, rng),
			_synth(0.3, 900.0, 900.0, 0.3, 0, 0.85, 2.0, 0.002, rng)))
	sfx["fire"] = _to_wav(_synth(0.45, 300.0, 120.0, 0.5, 0, 0.92, 1.6, 0.01, rng))
	# Phase 4 UI rewards
	var coin := _synth(0.07, 988.0, 988.0, 0.35, 0, 0.0, 2.0, 0.002, rng)
	coin.append_array(_synth(0.16, 1319.0, 1319.0, 0.35, 0, 0.0, 2.5, 0.002, rng))
	sfx["coin"] = _to_wav(coin)
	sfx["star"] = _to_wav(_synth(0.25, 1047.0, 1568.0, 0.4, 1, 0.0, 2.0, 0.003, rng))
	_load_overrides()


func _load_overrides() -> void:
	for sound in sfx.keys():
		for ext in ["ogg", "wav"]:
			var path := "res://assets/audio/%s.%s" % [sound, ext]
			if ResourceLoader.exists(path):
				sfx[sound] = load(path)
				break


# ---------------------------------------------------------------- synthesis

## wave: 0 sine, 1 triangle, 2 soft square, 3 plucked (sine + harmonics)
func _synth(dur: float, f0: float, f1: float, vol: float, wave: int, noise: float,
		decay: float, attack: float, rng: RandomNumberGenerator) -> PackedFloat32Array:
	var n := int(dur * SR)
	var out := PackedFloat32Array()
	out.resize(n)
	var phase := 0.0
	var lp := 0.0
	for i in n:
		var t := float(i) / SR
		var k := t / dur
		var f := f0 * pow(f1 / f0, k)
		phase += TAU * f / SR
		var v := 0.0
		match wave:
			0:
				v = sin(phase)
			1:
				v = asin(sin(phase)) * 0.6366
			2:
				v = clampf(sin(phase) * 3.0, -1.0, 1.0) * 0.6
			_:
				v = sin(phase) + 0.35 * sin(phase * 2.0) + 0.15 * sin(phase * 3.0)
		if noise > 0.0:
			lp += (rng.randf_range(-1.0, 1.0) - lp) * 0.35
			v = v * (1.0 - noise) + lp * noise * 1.6
		var env := minf(1.0, t / attack) * pow(1.0 - k, decay)
		out[i] = v * env * vol
	return out


func _mix(a: PackedFloat32Array, b: PackedFloat32Array) -> PackedFloat32Array:
	var out := a.duplicate() if a.size() >= b.size() else b.duplicate()
	var other := b if a.size() >= b.size() else a
	for i in other.size():
		out[i] += other[i]
	return out


func _to_wav(s: PackedFloat32Array) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(s.size() * 2)
	for i in s.size():
		bytes.encode_s16(i * 2, int(clampf(s[i], -1.0, 1.0) * 32767.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = SR
	w.stereo = false
	w.data = bytes
	return w
