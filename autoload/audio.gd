extends Node
## Audio manager: Music + SFX buses, pooled players, procedurally
## synthesised (original) sound effects and two looping music tracks.
## Any file at res://assets/audio/<name>.ogg or .wav overrides a synthesised
## sound; res://assets/audio/music_<track>.ogg overrides a music track.
## Music is rendered on a worker thread at first launch and cached in user://.

const SR := 22050

var sfx: Dictionary = {}
var ready_done := false
var _players: Array[AudioStreamPlayer] = []
var _next := 0
var _last_play: Dictionary = {}

const MUSIC_VERSION := 1
const TRACKS := ["menu", "game"]
var music: Dictionary = {} # track -> AudioStream
var current_track := ""
var _want_track := ""
var _music_a: AudioStreamPlayer
var _music_b: AudioStreamPlayer
var _music_tw: Tween
var _thread: Thread
var _music_mutex := Mutex.new()
var _music_pending: Dictionary = {} # filled by the worker thread


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_setup_buses()
	for i in 10:
		var p := AudioStreamPlayer.new()
		p.bus = "SFX"
		add_child(p)
		_players.append(p)
	_music_a = _make_music_player()
	_music_b = _make_music_player()
	apply_settings()
	_generate()
	ready_done = true
	_start_music_render()


func _make_music_player() -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.bus = "Music"
	p.volume_db = -80.0
	add_child(p)
	return p


func _setup_buses() -> void:
	for bus_name in ["Music", "SFX"]:
		if AudioServer.get_bus_index(bus_name) == -1:
			AudioServer.add_bus()
			var idx := AudioServer.bus_count - 1
			AudioServer.set_bus_name(idx, bus_name)
			AudioServer.set_bus_send(idx, "Master")
	# stacked pops + explosions + music must never clip on phone speakers
	var master := AudioServer.get_bus_index("Master")
	var has_limiter := false
	for i in AudioServer.get_bus_effect_count(master):
		if AudioServer.get_bus_effect(master, i) is AudioEffectHardLimiter:
			has_limiter = true
	if not has_limiter:
		var lim := AudioEffectHardLimiter.new()
		lim.ceiling_db = -0.5
		lim.pre_gain_db = -2.0
		AudioServer.add_bus_effect(master, lim)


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
	# Phase 6: the rest of the set
	sfx["combo"] = _to_wav(_seq([[1319.0, 0.06], [1760.0, 0.22]], 0.32, 3, 2.2, rng))
	sfx["drop"] = _to_wav(_synth(0.42, 900.0, 260.0, 0.32, 1, 0.7, 1.5, 0.02, rng))
	sfx["swap"] = _to_wav(_seq([[660.0, 0.04], [990.0, 0.07]], 0.25, 1, 2.0, rng))
	sfx["power"] = _to_wav(_mix(_synth(0.38, 380.0, 1700.0, 0.32, 1, 0.0, 1.2, 0.01, rng),
			_synth(0.38, 2600.0, 3400.0, 0.08, 0, 0.5, 2.0, 0.15, rng)))
	sfx["ceiling"] = _to_wav(_mix(_synth(0.35, 95.0, 48.0, 0.7, 0, 0.0, 2.2, 0.003, rng),
			_synth(0.2, 300.0, 120.0, 0.25, 0, 0.8, 2.5, 0.002, rng)))
	var win := _seq([[523.25, 0.1], [659.25, 0.1], [783.99, 0.1], [1046.5, 0.12]], 0.4, 3, 1.8, rng)
	win.append_array(_mix(_mix(_synth(0.9, 1046.5, 1046.5, 0.22, 3, 0.0, 1.6, 0.004, rng),
			_synth(0.9, 1318.5, 1318.5, 0.18, 3, 0.0, 1.6, 0.004, rng)),
			_synth(0.9, 1568.0, 1568.0, 0.16, 3, 0.0, 1.6, 0.004, rng)))
	sfx["win"] = _to_wav(win)
	sfx["lose"] = _to_wav(_seq([[392.0, 0.22], [329.63, 0.22], [261.63, 0.6]], 0.38, 1, 1.6, rng))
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


## Notes played back to back: [[freq, seconds], ...].
func _seq(notes: Array, vol: float, wave: int, decay: float, rng: RandomNumberGenerator) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for n in notes:
		out.append_array(_synth(float(n[1]), float(n[0]), float(n[0]), vol, wave, 0.0, decay, 0.003, rng))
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


# ---------------------------------------------------------------- music

## Crossfades to a track ("menu" or "game"). Safe to call before the track
## has finished rendering: it starts as soon as it is ready.
func play_music(track: String) -> void:
	_want_track = track
	if track == current_track or not music.has(track):
		return
	current_track = track
	var old := _music_a if _music_a.playing else null
	var nu := _music_b if old == _music_a else _music_a
	nu.stream = music[track]
	nu.volume_db = -40.0
	nu.play()
	if _music_tw:
		_music_tw.kill()
	_music_tw = create_tween().set_parallel(true)
	_music_tw.tween_property(nu, "volume_db", 0.0, 0.8)
	if old:
		_music_tw.tween_property(old, "volume_db", -60.0, 0.8)
		_music_tw.chain().tween_callback(old.stop)


func stop_music() -> void:
	_want_track = ""
	current_track = ""
	_music_a.stop()
	_music_b.stop()


func music_ready(track: String) -> bool:
	return music.has(track)


func _process(_delta: float) -> void:
	if _music_pending.is_empty():
		return
	_music_mutex.lock()
	var done := _music_pending.duplicate()
	_music_pending.clear()
	_music_mutex.unlock()
	for track in done.keys():
		music[track] = _music_stream(done[track])
	if _want_track != "" and _want_track != current_track:
		play_music(_want_track)
	if music.size() == TRACKS.size() and _thread:
		_thread.wait_to_finish()
		_thread = null


func _start_music_render() -> void:
	var todo: Array = []
	for track in TRACKS:
		var path := "res://assets/audio/music_%s.ogg" % track
		if ResourceLoader.exists(path):
			var st: AudioStream = load(path)
			if st is AudioStreamOggVorbis:
				(st as AudioStreamOggVorbis).loop = true
			music[track] = st
			continue
		var cached := _cache_path(track)
		if FileAccess.file_exists(cached):
			music[track] = _music_stream(FileAccess.get_file_as_bytes(cached))
		else:
			todo.append(track)
	if todo.is_empty():
		return
	_thread = Thread.new()
	_thread.start(_render_worker.bind(todo), Thread.PRIORITY_LOW)


func _cache_path(track: String) -> String:
	return "user://music_%s_v%d.pcm" % [track, MUSIC_VERSION]


func _render_worker(todo: Array) -> void:
	for track in todo:
		var bytes := _pcm(_render_track(track))
		var f := FileAccess.open(_cache_path(track), FileAccess.WRITE)
		if f:
			f.store_buffer(bytes)
			f.close()
		_music_mutex.lock()
		_music_pending[track] = bytes
		_music_mutex.unlock()


func _music_stream(bytes: PackedByteArray) -> AudioStreamWAV:
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = SR
	w.stereo = false
	w.data = bytes
	w.loop_mode = AudioStreamWAV.LOOP_FORWARD
	w.loop_begin = 0
	w.loop_end = bytes.size() / 2
	return w


func _pcm(s: PackedFloat32Array) -> PackedByteArray:
	var bytes := PackedByteArray()
	bytes.resize(s.size() * 2)
	for i in s.size():
		var v := s[i]
		v = v / (1.0 + absf(v) * 0.35) # gentle soft clip
		bytes.encode_s16(i * 2, int(clampf(v, -1.0, 1.0) * 32767.0))
	return bytes


static func _hz(midi: int) -> float:
	return 440.0 * pow(2.0, (midi - 69) / 12.0)


## Original chord-loop compositions. Every note wraps around the end of the
## buffer, so the loop point is seamless.
func _render_track(track: String) -> PackedFloat32Array:
	var calm := track == "menu"
	var bpm := 84.0 if calm else 108.0
	var beat := 60.0 / bpm
	var prog: Array
	var bars_per_chord := 2 if calm else 1
	if calm:
		prog = [[48, 60, 64, 67, 71], [45, 57, 60, 64, 67], [41, 53, 57, 60, 64], [43, 55, 59, 62, 69]]
	else:
		prog = [[41, 53, 57, 60, 65], [43, 55, 59, 62, 67], [40, 52, 55, 59, 64], [45, 57, 60, 64, 69],
				[41, 53, 57, 60, 65], [43, 55, 59, 62, 67], [36, 48, 52, 55, 60], [43, 55, 59, 62, 65]]
	var bars := prog.size() * bars_per_chord
	var n := int(bars * 4 * beat * SR)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 777 if calm else 991
	for ci in prog.size():
		var ch: Array = prog[ci]
		var t0 := ci * bars_per_chord * 4 * beat
		var span := bars_per_chord * 4 * beat
		# warm pad: the three upper chord tones, slow swell
		for k in range(1, 4):
			_voice(buf, t0, span + 0.3, _hz(int(ch[k])), 0.045 if calm else 0.035, 4, 0.6, 0.5)
		# bass
		var steps := bars_per_chord * (2 if calm else 8)
		var step_len := span / steps
		for s_i in steps:
			var m := int(ch[0]) + (12 if (not calm and s_i % 2 == 1) else 0)
			_voice(buf, t0 + s_i * step_len, step_len * 0.9, _hz(m), 0.16 if calm else 0.13, 1, 0.01, 2.0)
		# plucked arpeggio in eighths
		var pattern := [1, 2, 3, 4, 3, 2, 3, 4] if calm else [1, 3, 2, 4, 3, 4, 2, 3]
		var eighths := bars_per_chord * 8
		for e in eighths:
			var tone := int(ch[pattern[e % 8]]) + 12
			if calm and e % 2 == 1:
				continue
			_voice(buf, t0 + e * beat * 0.5, beat * 0.9, _hz(tone), 0.07 if calm else 0.06, 3, 0.004, 3.0)
		# light melody on the game track: chord tones an octave up
		if not calm:
			for b_i in [0, 2, 3]:
				var tone2 := int(ch[1 + rng.randi() % 4]) + 12
				_voice(buf, t0 + b_i * beat, beat * (1.4 if b_i == 0 else 0.7), _hz(tone2), 0.05, 1, 0.01, 1.6)
	# drums for the game track
	if not calm:
		var total_beats := bars * 4
		for b_i in total_beats:
			var tb := b_i * beat
			if b_i % 2 == 0:
				_kick(buf, tb)
			else:
				_snare(buf, tb, rng)
			_hat(buf, tb + beat * 0.5, rng)
	return buf


## Adds one note into the loop buffer (wrapping). wave 4 = detuned soft pad.
func _voice(buf: PackedFloat32Array, start: float, dur: float, f: float, vol: float,
		wave: int, attack: float, decay: float) -> void:
	var n := buf.size()
	var s0 := int(start * SR)
	var cnt := int(dur * SR)
	var ph := 0.0
	var ph2 := 0.0
	var inc := TAU * f / SR
	var inc2 := TAU * f * 1.004 / SR
	var att := maxf(attack * SR, 1.0)
	for i in cnt:
		ph += inc
		var v: float
		match wave:
			1:
				v = asin(sin(ph)) * 0.6366
			3:
				v = sin(ph) + 0.4 * sin(ph * 2.0) + 0.12 * sin(ph * 3.0)
			4:
				ph2 += inc2
				v = (sin(ph) + sin(ph2)) * 0.5
			_:
				v = sin(ph)
		var k := float(i) / cnt
		var env := minf(1.0, i / att)
		if wave == 4:
			env *= minf(1.0, (1.0 - k) * 4.0)
		else:
			env *= pow(1.0 - k, decay)
		var idx := (s0 + i) % n
		buf[idx] += v * env * vol


func _kick(buf: PackedFloat32Array, start: float) -> void:
	var n := buf.size()
	var s0 := int(start * SR)
	var cnt := int(0.18 * SR)
	var ph := 0.0
	for i in cnt:
		var k := float(i) / cnt
		ph += TAU * (110.0 * pow(0.4, k)) / SR
		buf[(s0 + i) % n] += sin(ph) * pow(1.0 - k, 2.5) * 0.22


func _snare(buf: PackedFloat32Array, start: float, rng: RandomNumberGenerator) -> void:
	var n := buf.size()
	var s0 := int(start * SR)
	var cnt := int(0.12 * SR)
	var lp := 0.0
	for i in cnt:
		var k := float(i) / cnt
		lp += (rng.randf_range(-1.0, 1.0) - lp) * 0.5
		buf[(s0 + i) % n] += lp * pow(1.0 - k, 3.0) * 0.07


func _hat(buf: PackedFloat32Array, start: float, rng: RandomNumberGenerator) -> void:
	var n := buf.size()
	var s0 := int(start * SR)
	var cnt := int(0.04 * SR)
	var prev := 0.0
	for i in cnt:
		var k := float(i) / cnt
		var w := rng.randf_range(-1.0, 1.0)
		buf[(s0 + i) % n] += (w - prev) * pow(1.0 - k, 4.0) * 0.025
		prev = w


func _exit_tree() -> void:
	if _thread:
		_thread.wait_to_finish()
