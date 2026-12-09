class_name MusicSynth
extends RefCounted
## Original background music, composed and rendered in code (no samples).
## Each track is a seamless loop: note tails that run past the end wrap
## around to the start, so the loop point is inaudible.
## Pure functions over PackedFloat32Array, safe to run on a worker thread.

const SR := 22050
## Bump when the arrangement changes, so cached renders are regenerated.
const VERSION := 2

## Chords are [root MIDI note, third interval]; every chord has a fifth.
const TRACKS := {
	"menu": {
		"bpm": 92.0, "seed": 11, "drums": 0.45, "melody": 0.55,
		"chords": [[48, 4], [45, 3], [41, 4], [43, 4], [48, 4], [45, 3], [41, 4], [43, 4]],
	},
	"game": {
		"bpm": 112.0, "seed": 29, "drums": 1.0, "melody": 0.7,
		"chords": [[45, 3], [41, 4], [48, 4], [43, 4], [45, 3], [41, 4], [43, 4], [40, 4]],
	},
}


static func track_names() -> Array:
	return TRACKS.keys()


static func bar_seconds(track: String) -> float:
	return 4.0 * 60.0 / float(TRACKS[track]["bpm"])


static func sample_count(track: String) -> int:
	return int(round(bar_seconds(track) * (TRACKS[track]["chords"] as Array).size() * SR))


static func midi_hz(m: float) -> float:
	return 440.0 * pow(2.0, (m - 69.0) / 12.0)


## Renders a whole loop. Deterministic: the same track always sounds the same.
## Fast enough for budget phones: every distinct note (and every distinct
## chord bar) is synthesised once and cached, then mixed in by addition, and
## the oscillators use a sine recurrence instead of calling sin() per sample.
static func render(track: String) -> PackedFloat32Array:
	var t: Dictionary = TRACKS[track]
	var n := sample_count(track)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(t["seed"])
	var bar := bar_seconds(track)
	var beat := bar / 4.0
	var chords: Array = t["chords"]
	var drums := float(t["drums"])
	var notes := {} # note cache: key -> PackedFloat32Array
	var bars := {} # chord-bar cache (pad + bass + arpeggio)
	var kick := _kick_note(0.3 * drums)
	var hat := _hat_note(0.035, rng)
	for bi in chords.size():
		var ch: Array = chords[bi]
		var root := int(ch[0])
		var tones := [root, root + int(ch[1]), root + 7]
		var t0 := bi * bar
		var bkey := "%d:%d" % [root, int(ch[1])]
		if not bars.has(bkey):
			bars[bkey] = _chord_bar(tones, bar, beat, notes)
		_add(buf, bars[bkey], int(t0 * SR))
		# sparse bell melody from the chord (and a passing step)
		for k in 4:
			if rng.randf() < float(t["melody"]):
				var choices := [tones[0] + 24, tones[1] + 24, tones[2] + 24, tones[0] + 26]
				var mn := int(choices[rng.randi() % choices.size()])
				var at := t0 + k * beat + (beat * 0.5 if rng.randf() < 0.25 else 0.0)
				var key := "bell%d" % mn
				if not notes.has(key):
					notes[key] = _bell_note(midi_hz(mn), 0.9, 0.05)
				_add(buf, notes[key], int(at * SR))
		# soft drums
		if drums > 0.0:
			for k in 4:
				if k == 0 or (k == 2 and drums >= 1.0):
					_add(buf, kick, int((t0 + k * beat) * SR))
				_add(buf, hat, int((t0 + k * beat + beat * 0.5) * SR), drums)
			if drums >= 1.0:
				_add(buf, hat, int((t0 + 3.75 * beat) * SR), 0.6)
	_master(buf)
	return buf


## One bar of accompaniment for a chord, with its release tail.
static func _chord_bar(tones: Array, bar: float, beat: float, notes: Dictionary) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(int((bar + 0.6) * SR) + 1)
	var root := int(tones[0])
	# warm pad: chord tones an octave up, two slightly detuned sines
	for tone in tones:
		var key := "pad%d" % tone
		if not notes.has(key):
			notes[key] = _pad_note(midi_hz(tone + 12), bar + 0.6, 0.045)
		_add_into(out, notes[key], 0)
	# bass: root on every beat, the fifth on the last one for movement
	for k in 4:
		var bn := root - 12 + (7 if k == 3 else 0)
		var key := "bass%d" % bn
		if not notes.has(key):
			notes[key] = _pluck_note(midi_hz(bn), beat * 0.95, 0.2, 5.0, 0.18)
		_add_into(out, notes[key], int(k * beat * SR))
	# marimba arpeggio in eighths
	var pattern := [0, 1, 2, 1, 0, 2, 1, 2]
	for k in 8:
		var an := int(tones[pattern[k]]) + 24
		var key := "arp%d" % an
		if not notes.has(key):
			notes[key] = _pluck_note(midi_hz(an), 0.45, 1.0, 9.0, 0.25)
		_add_into(out, notes[key], int(k * beat * 0.5 * SR), 0.075 if k % 2 == 0 else 0.055)
	return out


## Adds src into the loop buffer at `start`, wrapping past the end.
static func _add(buf: PackedFloat32Array, src: PackedFloat32Array, start: int, gain: float = 1.0) -> void:
	var n := buf.size()
	var s0 := posmod(start, n)
	var m := mini(src.size(), n)
	var first := mini(m, n - s0)
	for i in first:
		buf[s0 + i] += src[i] * gain
	for i in range(first, m):
		buf[i - first] += src[i] * gain


## Adds src into dst at `start` (no wrap; clipped to dst).
static func _add_into(dst: PackedFloat32Array, src: PackedFloat32Array, start: int, gain: float = 1.0) -> void:
	var m := mini(src.size(), dst.size() - start)
	for i in m:
		dst[start + i] += src[i] * gain


## Sine oscillators below use the recurrence y[n+1] = 2cos(w)·y[n] − y[n−1].
static func _pad_note(f: float, dur: float, vol: float) -> PackedFloat32Array:
	var ln := int(dur * SR)
	var out := PackedFloat32Array()
	out.resize(ln)
	var w1 := TAU * f / SR
	var w2 := TAU * f * 1.006 / SR
	var k1 := 2.0 * cos(w1)
	var k2 := 2.0 * cos(w2)
	var a0 := 0.0
	var a1 := sin(w1)
	var b0 := 0.0
	var b1 := sin(w2)
	var att := int(0.35 * SR)
	var rel := int(0.6 * SR)
	for i in ln:
		var env := vol
		if i < att:
			env *= float(i) / att
		elif i > ln - rel:
			env *= float(ln - i) / rel
		out[i] = (a0 + b0 * 0.7) * env
		var an := k1 * a1 - a0
		a0 = a1
		a1 = an
		var bn := k2 * b1 - b0
		b0 = b1
		b1 = bn
	return out


static func _pluck_note(f: float, dur: float, vol: float, decay: float, harm: float) -> PackedFloat32Array:
	var ln := int(dur * SR)
	var out := PackedFloat32Array()
	out.resize(ln)
	var w := TAU * f / SR
	var k1 := 2.0 * cos(w)
	var k4 := 2.0 * cos(w * 4.0)
	var a0 := 0.0
	var a1 := sin(w)
	var h0 := 0.0
	var h1 := sin(w * 4.0)
	var dk := exp(-decay / SR)
	var env := 1.0
	for i in ln:
		var v := (a0 + harm * h0 * env) * env * vol
		if i < 40:
			v *= i / 40.0
		out[i] = v
		env *= dk
		var an := k1 * a1 - a0
		a0 = a1
		a1 = an
		var hn := k4 * h1 - h0
		h0 = h1
		h1 = hn
	return out


static func _bell_note(f: float, dur: float, vol: float) -> PackedFloat32Array:
	var ln := int(dur * SR)
	var out := PackedFloat32Array()
	out.resize(ln)
	var ws := [TAU * f / SR, TAU * f * 2.76 / SR, TAU * f * 5.4 / SR]
	var k := [2.0 * cos(ws[0]), 2.0 * cos(ws[1]), 2.0 * cos(ws[2])]
	var p0 := [0.0, 0.0, 0.0]
	var p1 := [sin(ws[0]), sin(ws[1]), sin(ws[2])]
	var x0 := 0.0
	var x1 := float(p1[0])
	var y0 := 0.0
	var y1 := float(p1[1])
	var z0 := 0.0
	var z1 := float(p1[2])
	var kx := float(k[0])
	var ky := float(k[1])
	var kz := float(k[2])
	var dk := exp(-4.0 / SR)
	var env := 1.0
	for i in ln:
		var v := (x0 + 0.4 * y0 * env + 0.2 * z0 * env * env) * env * vol
		if i < 60:
			v *= i / 60.0
		out[i] = v
		env *= dk
		var xn := kx * x1 - x0
		x0 = x1
		x1 = xn
		var yn := ky * y1 - y0
		y0 = y1
		y1 = yn
		var zn := kz * z1 - z0
		z0 = z1
		z1 = zn
	return out


static func _kick_note(vol: float) -> PackedFloat32Array:
	var ln := int(0.22 * SR)
	var out := PackedFloat32Array()
	out.resize(ln)
	var ph := 0.0
	for i in ln:
		var k := float(i) / ln
		var f := 120.0 * pow(40.0 / 120.0, k)
		ph += TAU * f / SR
		out[i] = sin(ph) * (1.0 - k) * (1.0 - k) * vol
	return out


static func _hat_note(vol: float, rng: RandomNumberGenerator) -> PackedFloat32Array:
	var ln := int(0.05 * SR)
	var out := PackedFloat32Array()
	out.resize(ln)
	var lp := 0.0
	for i in ln:
		var x := rng.randf_range(-1.0, 1.0)
		lp += (x - lp) * 0.3
		var e := 1.0 - float(i) / ln
		out[i] = (x - lp) * e * e * e * vol
	return out


## Gentle saturation, then normalise to leave headroom under the SFX.
static func _master(buf: PackedFloat32Array) -> void:
	var peak := 0.0001
	for i in buf.size():
		var v := buf[i]
		var a := v if v >= 0.0 else -v
		v = v / (1.0 + a * 0.6)
		buf[i] = v
		a = v if v >= 0.0 else -v
		if a > peak:
			peak = a
	var g := 0.7 / peak
	for i in buf.size():
		buf[i] *= g


static func to_pcm16(s: PackedFloat32Array) -> PackedByteArray:
	var bytes := PackedByteArray()
	bytes.resize(s.size() * 2)
	for i in s.size():
		bytes.encode_s16(i * 2, int(clampf(s[i], -1.0, 1.0) * 32767.0))
	return bytes


static func make_loop(pcm: PackedByteArray) -> AudioStreamWAV:
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = SR
	w.stereo = false
	w.data = pcm
	w.loop_mode = AudioStreamWAV.LOOP_FORWARD
	w.loop_begin = 0
	w.loop_end = pcm.size() / 2
	return w
