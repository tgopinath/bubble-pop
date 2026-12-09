extends TestBase
## Phase 6: audio and visual effects. Every sound exists and is clean, the
## music renders, loops, caches and follows the screens; the Sound, Music,
## Vibration and Screen shake settings are honoured; pops, combos, bombs,
## lightning, drops, wins and losses produce their effects.
## Run:  godot --headless --path . res://tests/phase6_test.tscn

const SOUNDS := ["click", "shoot", "hit", "pop", "drop", "bounce", "bump", "combo", "win", "lose",
		"bomb", "zap", "fire", "swap", "powerup", "rumble", "coin", "star"]

var g: Node


func _ready() -> void:
	await detach_from_scene()
	_sound_set()
	await _music()
	await _settings_toggles()
	await _gameplay_fx()
	await _win_and_lose()
	finish()


func _sound_set() -> void:
	var missing: Array = []
	var clipped: Array = []
	for s in SOUNDS:
		var st: Variant = Audio.sfx.get(s)
		if not (st is AudioStream):
			missing.append(s)
			continue
		if st is AudioStreamWAV:
			var data: PackedByteArray = (st as AudioStreamWAV).data
			var hot := 0
			for i in range(0, data.size(), 2):
				if absi(data.decode_s16(i)) >= 32700:
					hot += 1
			if data.size() < 400 or hot > data.size() / 2 / 200:
				clipped.append(s)
	ok(missing.is_empty(), "all %d sound effects exist %s" % [SOUNDS.size(), missing])
	ok(clipped.is_empty(), "sound effects are non-empty and not clipped %s" % [clipped])
	var win: AudioStreamWAV = Audio.sfx["win"]
	var lose: AudioStreamWAV = Audio.sfx["lose"]
	ok(win.get_length() > 0.6 and lose.get_length() > 0.6, "win and lose are proper jingles (%.2fs, %.2fs)" % [win.get_length(), lose.get_length()])


func _music() -> void:
	Audio.wait_for_music()
	await frames(3) # deferred hand-over from the worker threads
	ok(Audio.music_ready("menu") and Audio.music_ready("game"), "both music tracks are rendered")
	var m: AudioStreamWAV = Audio.music["game"]
	ok(m.loop_mode == AudioStreamWAV.LOOP_FORWARD and m.loop_end == m.data.size() / 2, "music is a forward loop over the whole track")
	ok(m.get_length() > 12.0 and (Audio.music["menu"] as AudioStream).get_length() > 12.0, "music loops are long enough not to grate (%.1fs)" % m.get_length())
	var t0 := Time.get_ticks_msec()
	var pcm := MusicSynth.to_pcm16(MusicSynth.render("game"))
	var ms := Time.get_ticks_msec() - t0
	ok(pcm == m.data, "music render is deterministic and matches the playing/cached copy")
	ok(FileAccess.get_file_as_bytes(Audio._cache_path("game")) == pcm, "rendered music is cached in user:// for instant start-up")
	print("      (game track render took %d ms on this machine, on a worker thread)" % ms)
	var first := pcm.decode_s16(0) / 32768.0
	var last := pcm.decode_s16(pcm.size() - 2) / 32768.0
	ok(absf(first - last) < 0.15, "loop point is seamless (%.3f -> %.3f)" % [last, first])
	var peak := 0
	for i in range(0, pcm.size(), 2):
		peak = maxi(peak, absi(pcm.decode_s16(i)))
	ok(peak < 32000 and peak > 12000, "music is normalised with headroom (peak %d)" % peak)

	await goto("menu")
	ok(Audio.current_track() == "menu" and Audio.music_playing(), "menu screens play the menu track")
	await goto("levels")
	ok(Audio.current_track() == "menu", "the track carries on across menu screens")
	GameData.current_level = 1
	g = await goto("game")
	ok(Audio.current_track() == "game" and Audio.music_playing(), "gameplay switches to the game track")
	await secs(1.0)
	ok(not (Audio._music_a.playing and Audio._music_b.playing), "the crossfade finishes with one music player")


func _settings_toggles() -> void:
	GameData.set_setting("music", false)
	Audio.apply_settings()
	ok(not Audio.music_playing() and Audio.current_track() == "", "Music off stops the music player")
	ok(AudioServer.is_bus_mute(AudioServer.get_bus_index("Music")), "Music off mutes the Music bus")
	GameData.set_setting("music", true)
	Audio.apply_settings()
	ok(Audio.music_playing() and Audio.current_track() == "game", "Music on resumes the right track")

	GameData.set_setting("sfx", false)
	Audio.apply_settings()
	var n := Audio.played("pop")
	ok(not Audio.play("pop") and Audio.played("pop") == n, "Sound off: effects are not played")
	GameData.set_setting("sfx", true)
	Audio.apply_settings()
	await secs(0.05)
	ok(Audio.play("pop") and Audio.played("pop") == n + 1, "Sound on: effects play")

	GameData.set_setting("vibration", false)
	ok(not GameData.vibrate(30), "Vibration off: no haptics")
	GameData.set_setting("vibration", true)
	ok(GameData.vibrate(30), "Vibration on: haptics fire")


## Fills rows with a non-matching pattern (no three alike touch).
func _fill(rows: int) -> void:
	g.board.clear_all()
	for r in rows:
		for c in GC.row_cols(r):
			g.board.add_bubble(Vector2i(c, r), (c + 2 * r) % 3)


func _gameplay_fx() -> void:
	Router.handle_back() # close the intro
	await secs(0.4)
	var fx: FX = g.fx
	ok(fx != null and fx.is_idle(), "effects layer exists and sleeps when nothing is happening")
	_fill(4)
	g.objective = {"type": "clear"}
	# a resolved match on the second shot in a row: pops, combo, score popup
	g.state = g.St.RESOLVE
	g.combo = 1
	var pops := Audio.played("pop")
	var combos := Audio.played("combo")
	var origin: Vector2 = g.board.cell_pos(Vector2i(1, 3))
	g._apply_destruction({Vector2i(0, 3): true, Vector2i(1, 3): true, Vector2i(2, 3): true}, origin)
	await secs(0.15)
	ok(fx.active_count() > 0, "popping bubbles bursts sparks (%d)" % fx.active_count())
	ok(Audio.played("pop") > pops, "pops play the pop sound")
	ok(Audio.played("combo") > combos and fx._banner.visible and fx._banner.text == "Combo x2!", "a second match in a row shows the combo callout")
	var shown := 0
	for l in fx._texts:
		if l.visible:
			shown += 1
	ok(shown >= 1, "the score gained floats up from the match")
	await secs(1.4)
	ok(fx.is_idle() and fx.active_count() == 0 and not fx._banner.visible, "effects finish and the layer goes back to sleep")
	ok(g.state == g.St.AIM, "play continues after the effects")

	# bomb: explosion rings, flash, shake that settles
	var bombs := Audio.played("bomb")
	g._bomb_fx(g.board.cell_pos(Vector2i(5, 1)), 2.0)
	await frames(2)
	ok(Audio.played("bomb") > bombs and fx.active_count() > 10, "bomb explodes with sound and debris")
	ok(g.shake > 0.0 and g.world.position != Vector2.ZERO, "bomb shakes the screen")
	g.shake = 999.0
	await frames(1)
	ok(g.shake <= g.SHAKE_MAX, "stacked shakes are capped")
	await secs(1.2)
	ok(g.shake == 0.0 and g.world.position == Vector2.ZERO, "screen shake settles back to rest")
	GameData.set_setting("shake", false)
	g._bomb_fx(g.board.cell_pos(Vector2i(5, 1)), 2.0)
	await frames(2)
	ok(g.world.position == Vector2.ZERO, "Screen shake off: the board stays still")
	GameData.set_setting("shake", true)

	# lightning beam, wall bounce, falling bubbles
	g._lightning_fx(2)
	ok(fx._beam_life[0] > 0.0 or fx._beam_life[1] > 0.0, "lightning draws a beam across its row")
	var bounces := Audio.played("bounce")
	g._wall_bounce(Vector2(g.left_wall - GC.R, 700.0))
	ok(Audio.played("bounce") > bounces, "wall bounces play the bounce sound")
	var drops := Audio.played("drop")
	g.board.drop([Vector2i(4, 3), Vector2i(6, 3)])
	await secs(1.2)
	ok(Audio.played("drop") > drops, "dropped bubbles play the drop sound when they fall away")
	g.proj_bounced = false


func _win_and_lose() -> void:
	var wins := Audio.played("win")
	g.board.clear_all()
	g.objective = {"type": "clear"}
	g.state = g.St.RESOLVE
	g._finish_turn()
	await frames(2)
	ok(Audio.played("win") > wins, "winning plays the win jingle")
	ok(g.fx.active_count() > 40, "winning rains confetti (%d pieces)" % g.fx.active_count())
	await secs(1.3)

	GameData.current_level = 1
	g = await goto("game")
	Router.handle_back()
	await secs(0.4)
	var loses := Audio.played("lose")
	g.moves = 0
	g.state = g.St.RESOLVE
	g._finish_turn()
	await frames(2)
	ok(Audio.played("lose") > loses, "losing plays the lose sound")
	ok(g.fx._flash_life > 0.0, "losing flashes the screen red")
	await secs(1.0)
