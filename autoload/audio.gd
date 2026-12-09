extends Node
## Audio manager: Music + SFX buses, pooled players, procedurally synthesised
## (original) sound effects and background music.
## Any file at res://assets/audio/<name>.ogg or .wav overrides a synthesised
## sound; res://assets/audio/music_<track>.ogg overrides a music track.
## Settings: "sfx"/"music" toggles mute the buses and stop the music player
## (no mixing work while off); the volume sliders set the bus volumes.

const SR := 22050
const SFX_VOICES := 12
const MUSIC_CACHE_DIR := "user://audio_cache"
const FADE_TIME := 0.8

var sfx: Dictionary = {}
var ready_done := false
var music: Dictionary = {} # track name -> AudioStream (filled as renders finish)
var play_counts: Dictionary = {} # sound -> times played (diagnostics and tests)
var last_sound := ""
var _players: Array[AudioStreamPlayer] = []
var _next := 0
var _last_play: Dictionary = {}
var _music_a: AudioStreamPlayer
var _music_b: AudioStreamPlayer
var _want_track := ""
var _cur_track := ""
var _tasks: Array[int] = []
var _duck_tw: Tween
var _fade_tw: Tween


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_setup_buses()
	for i in SFX_VOICES:
		var p := AudioStreamPlayer.new()
		p.bus = "SFX"
		add_child(p)
		_players.append(p)
	_music_a = _new_music_player()
	_music_b = _new_music_player()
	apply_settings()
	_generate()
	ready_done = true
	_start_music_renders()


func _new_music_player() -> AudioStreamPlayer:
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


func apply_settings() -> void:
	var mi := AudioServer.get_bus_index("Music")
	var si := AudioServer.get_bus_index("SFX")
	AudioServer.set_bus_mute(mi, not bool(GameData.setting("music")))
	AudioServer.set_bus_volume_db(mi, linear_to_db(maxf(0.001, float(GameData.setting("music_vol")))))
	AudioServer.set_bus_mute(si, not bool(GameData.setting("sfx")))
	AudioServer.set_bus_volume_db(si, linear_to_db(maxf(0.001, float(GameData.setting("sfx_vol")))))
	if not bool(GameData.setting("sfx")):
		for p in _players:
			p.stop()
	_update_music()


## Plays a sound effect. Returns false when it was skipped (sound off,
## unknown name, or the same sound fired within the last 28 ms).
func play(sound: String, pitch: float = 1.0, vol_db: float = 0.0) -> bool:
	if not ready_done or not sfx.has(sound) or not bool(GameData.setting("sfx")):
		return false
	var now := Time.get_ticks_msec()
	if now - int(_last_play.get(sound, -1000)) < 28:
		return false
	_last_play[sound] = now
	play_counts[sound] = int(play_counts.get(sound, 0)) + 1
	last_sound = sound
	var p := _players[_next]
	_next = (_next + 1) % _players.size()
	p.stream = sfx[sound]
	p.pitch_scale = pitch
	p.volume_db = vol_db
	p.play()
	return true


func played(sound: String) -> int:
	return int(play_counts.get(sound, 0))


# ---------------------------------------------------------------- music

## Chooses the background track ("menu", "game", or "" for silence). It
## starts as soon as its render is ready and the Music setting is on.
func play_music(track: String) -> void:
	_want_track = track
	_update_music()


func current_track() -> String:
	return _cur_track


func music_playing() -> bool:
	return _cur_track != "" and (_music_a.playing or _music_b.playing)


func music_ready(track: String) -> bool:
	return music.has(track)


func _update_music() -> void:
	if _music_a == null:
		return
	var on := bool(GameData.setting("music"))
	if not on or _want_track == "":
		if _fade_tw:
			_fade_tw.kill()
		_music_a.stop()
		_music_b.stop()
		_cur_track = ""
		return
	if _cur_track == _want_track and (_music_a.playing or _music_b.playing):
		return
	if not music.has(_want_track):
		return # starts from _music_rendered()
	# crossfade: the idle player takes the new track, the active one fades out
	var incoming := _music_b if _music_a.playing else _music_a
	var outgoing := _music_a if incoming == _music_b else _music_b
	incoming.stream = music[_want_track]
	incoming.volume_db = -40.0
	incoming.play()
	_cur_track = _want_track
	if _fade_tw:
		_fade_tw.kill()
	_fade_tw = create_tween().set_parallel(true)
	_fade_tw.tween_property(incoming, "volume_db", 0.0, FADE_TIME)
	if outgoing.playing:
		_fade_tw.tween_property(outgoing, "volume_db", -40.0, FADE_TIME)
		_fade_tw.chain().tween_callback(outgoing.stop)


## Briefly lowers the music (e.g. under the win jingle).
func duck(seconds: float, db: float = -12.0) -> void:
	if _duck_tw:
		_duck_tw.kill()
	var mi := AudioServer.get_bus_index("Music")
	var base := linear_to_db(maxf(0.001, float(GameData.setting("music_vol"))))
	AudioServer.set_bus_volume_db(mi, base + db)
	_duck_tw = create_tween()
	_duck_tw.tween_interval(seconds)
	_duck_tw.tween_method(func(v: float) -> void:
		AudioServer.set_bus_volume_db(mi, linear_to_db(maxf(0.001, float(GameData.setting("music_vol")))) + v), db, 0.0, 0.8)


## Music is rendered on worker threads (a few seconds on budget phones) and
## cached as raw PCM in user://, so later launches start it instantly.
func _start_music_renders() -> void:
	for track in MusicSynth.track_names():
		var override_path := "res://assets/audio/music_%s.ogg" % track
		if ResourceLoader.exists(override_path):
			music[track] = load(override_path)
			continue
		var cached := _load_cached(track)
		if not cached.is_empty():
			music[track] = MusicSynth.make_loop(cached)
			continue
		_tasks.append(WorkerThreadPool.add_task(_render_task.bind(track), false, "music " + track))
	_update_music()


func _cache_path(track: String) -> String:
	return "%s/%s_v%d.pcm" % [MUSIC_CACHE_DIR, track, MusicSynth.VERSION]


func _load_cached(track: String) -> PackedByteArray:
	var path := _cache_path(track)
	if not FileAccess.file_exists(path):
		return PackedByteArray()
	var bytes := FileAccess.get_file_as_bytes(path)
	if bytes.size() != MusicSynth.sample_count(track) * 2:
		return PackedByteArray() # truncated or from another arrangement
	return bytes


## Worker thread: pure computation, then hands the result to the main thread.
func _render_task(track: String) -> void:
	var pcm := MusicSynth.to_pcm16(MusicSynth.render(track))
	_music_rendered.call_deferred(track, pcm)


func _music_rendered(track: String, pcm: PackedByteArray) -> void:
	music[track] = MusicSynth.make_loop(pcm)
	DirAccess.make_dir_recursive_absolute(MUSIC_CACHE_DIR)
	var tmp := _cache_path(track) + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f:
		f.store_buffer(pcm)
		f.close()
		DirAccess.rename_absolute(tmp, _cache_path(track))
	_update_music()


## Blocks until background renders finish (tests, and a clean shutdown).
func wait_for_music() -> void:
	for id in _tasks:
		WorkerThreadPool.wait_for_task_completion(id)
	_tasks.clear()


## Stops every sound and the music (used before quitting).
func stop_all() -> void:
	_want_track = ""
	_update_music()
	for p in _players:
		p.stop()


func _exit_tree() -> void:
	wait_for_music()
	# release playing streams before the audio server shuts down (avoids
	# "leaked instance" warnings for streams still mid-playback at quit)
	for p in _players + [_music_a, _music_b]:
		p.stop()
		p.stream = null
	music.clear()
	sfx.clear()


func _generate() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	sfx["click"] = _to_wav(_synth(0.05, 950.0, 650.0, 0.35, 0, 0.0, 2.5, 0.002, rng))
	# core gameplay
	sfx["shoot"] = _to_wav(_mix(_synth(0.16, 300.0, 900.0, 0.45, 0, 0.0, 2.5, 0.004, rng),
			_synth(0.08, 2000.0, 1200.0, 0.12, 0, 0.6, 2.0, 0.002, rng)))
	sfx["hit"] = _to_wav(_synth(0.1, 240.0, 140.0, 0.5, 0, 0.25, 3.0, 0.002, rng))
	sfx["pop"] = _to_wav(_mix(_synth(0.09, 650.0, 1500.0, 0.5, 0, 0.0, 2.2, 0.002, rng),
			_synth(0.03, 3000.0, 2000.0, 0.15, 0, 0.8, 2.0, 0.001, rng)))
	sfx["bump"] = _to_wav(_synth(0.07, 420.0, 300.0, 0.35, 1, 0.1, 3.0, 0.002, rng))
	# wall bounce: short bright tick
	sfx["bounce"] = _to_wav(_mix(_synth(0.06, 1500.0, 1100.0, 0.3, 1, 0.0, 3.0, 0.001, rng),
			_synth(0.025, 4000.0, 3000.0, 0.08, 0, 0.9, 2.0, 0.001, rng)))
	# detached bubble dropping away: falling "bloop"
	sfx["drop"] = _to_wav(_synth(0.2, 560.0, 170.0, 0.4, 0, 0.0, 1.6, 0.004, rng))
	# specials
	sfx["bomb"] = _to_wav(_mix(_synth(0.6, 110.0, 35.0, 0.75, 0, 0.0, 2.0, 0.003, rng),
			_synth(0.55, 400.0, 100.0, 0.6, 0, 0.9, 2.4, 0.002, rng)))
	sfx["zap"] = _to_wav(_mix(_synth(0.32, 1600.0, 220.0, 0.35, 2, 0.0, 1.8, 0.002, rng),
			_synth(0.3, 900.0, 900.0, 0.3, 0, 0.85, 2.0, 0.002, rng)))
	sfx["fire"] = _to_wav(_synth(0.45, 300.0, 120.0, 0.5, 0, 0.92, 1.6, 0.01, rng))
	sfx["swap"] = _to_wav(_synth(0.13, 500.0, 1100.0, 0.28, 0, 0.8, 1.4, 0.03, rng))
	sfx["powerup"] = _to_wav(_mix(_synth(0.32, 380.0, 1500.0, 0.35, 1, 0.0, 1.2, 0.01, rng),
			_synth(0.3, 2400.0, 3200.0, 0.08, 0, 0.7, 1.5, 0.05, rng)))
	sfx["rumble"] = _to_wav(_synth(0.4, 90.0, 45.0, 0.6, 0, 0.45, 1.8, 0.01, rng))
	# combo: quick rising arpeggio (pitched up further per combo step in game)
	sfx["combo"] = _to_wav(_notes([[76, 0.06], [79, 0.06], [83, 0.06], [88, 0.2]], 0.32, 3, rng))
	# win jingle: arpeggio up to a ringing major chord with sparkle
	var win := _notes([[72, 0.1], [76, 0.1], [79, 0.1], [84, 0.12]], 0.36, 3, rng)
	var chord := _mix(_mix(_synth(0.8, _hz(84), _hz(84), 0.25, 3, 0.0, 1.4, 0.005, rng),
			_synth(0.8, _hz(88), _hz(88), 0.2, 3, 0.0, 1.4, 0.005, rng)),
			_mix(_synth(0.8, _hz(91), _hz(91), 0.2, 3, 0.0, 1.4, 0.005, rng),
			_synth(0.5, 5000.0, 7000.0, 0.05, 0, 0.9, 2.0, 0.08, rng)))
	win.append_array(chord)
	sfx["win"] = _to_wav(win)
	# lose: slow descending minor phrase with a sagging last note
	var lose := _notes([[67, 0.2], [63, 0.2], [60, 0.18]], 0.3, 1, rng)
	lose.append_array(_synth(0.6, _hz(55), _hz(53), 0.3, 1, 0.0, 1.5, 0.01, rng))
	sfx["lose"] = _to_wav(lose)
	# UI rewards
	var coin := _synth(0.07, 988.0, 988.0, 0.35, 0, 0.0, 2.0, 0.002, rng)
	coin.append_array(_synth(0.16, 1319.0, 1319.0, 0.35, 0, 0.0, 2.5, 0.002, rng))
	sfx["coin"] = _to_wav(coin)
	sfx["star"] = _to_wav(_synth(0.25, 1047.0, 1568.0, 0.4, 1, 0.0, 2.0, 0.003, rng))
	_load_overrides()


static func _hz(m: float) -> float:
	return 440.0 * pow(2.0, (m - 69.0) / 12.0)


## A melodic phrase: [[midi, seconds], ...] played back to back.
func _notes(seq: Array, vol: float, wave: int, rng: RandomNumberGenerator) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for nt in seq:
		var f := _hz(float(nt[0]))
		out.append_array(_synth(float(nt[1]), f, f, vol, wave, 0.0, 1.2, 0.003, rng))
	return out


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
