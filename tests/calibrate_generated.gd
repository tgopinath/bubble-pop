extends Node
## Calibrates and validates the generated levels (301-MAX_LEVEL).
## For each level it tries seed variants; the bot (30% mistakes, aim jitter,
## LevelCheck) must win a variant twice within MAX_NEED shots, and the
## variant whose need is closest to target_need() (a ramp inside each
## chapter) is kept. The worse of the two
## runs is the level's measured need (its moves budget is need x 1.25 + 2,
## plus the usual extras for stones, barriers and the dropping ceiling), and
## the first run is stored as the proof: colour seed + every aim angle.
## tests/levels_test.gd replays every proof to show each level is clearable.
## Writes res://data/gen_levels.json. Re-run after changing the generator:
##   godot --headless --path . res://tests/calibrate_generated.tscn
##   (optional: -- from=301 to=2100 to redo a range)

var OUT := "res://data/gen_levels.json"
var verbose := false
const VARIANTS := 12
const MIN_NEED := 10
const MAX_NEED := 58
const RUNS := 2

var board: Board


func _ready() -> void:
	var from := LevelGen.HAND_LEVELS + 1
	var to := LevelGen.MAX_LEVEL
	for a in OS.get_cmdline_user_args():
		if a.begins_with("from="):
			from = int(a.substr(5))
		if a.begins_with("to="):
			to = int(a.substr(3))
		if a.begins_with("out="):
			OUT = a.substr(4) # parallel workers write their own file (see merge=)
		if a == "verbose":
			verbose = true
	board = LevelCheck.make_board(self)
	var out := {}
	if FileAccess.file_exists(OUT):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(OUT))
		if parsed is Dictionary:
			out = parsed
	var t0 := Time.get_ticks_msec()
	var failed: Array = []
	for n in range(from, to + 1):
		var best := {}
		var best_err := INF
		var target := target_need(n)
		for v in VARIANTS:
			var def := LevelGen.generate(n, true, v)
			var aim := RandomNumberGenerator.new()
			aim.seed = n * 977 + v
			var need := 0
			var proof := {}
			var good := true
			for r in RUNS:
				var seed := n * 1000 + v * 10 + r + 1
				var res := LevelCheck.play(board, def, seed, MAX_NEED + 1, aim)
				if not res["won"]:
					good = false
					break
				need = maxi(need, int(res["shots"]))
				if r == 0:
					proof = {"seed": seed, "proof": LevelCheck.encode(res["angles"])}
			if good and need >= MIN_NEED and need <= MAX_NEED:
				var err := absf(need - target) / target
				if err < best_err:
					best_err = err
					best = {"v": v, "need": need, "seed": proof["seed"], "proof": proof["proof"]}
				if err <= 0.25:
					break
		if verbose:
			print("level %d  %s  (%.1fs)" % [n, str(best.get("v", "FAILED")), (Time.get_ticks_msec() - t0) / 1000.0])
		if best.is_empty():
			failed.append(n)
		else:
			out[str(n)] = best
		if n % 50 == 0:
			_save(out)
			print("level %d  (%.0fs)" % [n, (Time.get_ticks_msec() - t0) / 1000.0])
	_save(out)
	print("CALIBRATION DONE, failed: ", failed)
	get_tree().quit(0 if failed.is_empty() else 1)


## Shots the bot should need: each chapter ramps from ~16 to ~40, its
## finale (the rescue) a bit above the chapter's peak.
static func target_need(n: int) -> float:
	var p := (n - 1) % LevelGen.PER_WORLD
	var t := lerpf(16.0, 40.0, p / 29.0)
	if n % 10 == 0:
		t *= 1.15
	return t


func _save(out: Dictionary) -> void:
	var keys: Array = out.keys()
	keys.sort_custom(func(a: String, b: String) -> bool: return int(a) < int(b))
	# one compact line per level keeps the file small and diffs readable
	var lines: Array = []
	for k in keys:
		lines.append("\"%s\":%s" % [k, JSON.stringify(out[k])])
	var f := FileAccess.open(OUT, FileAccess.WRITE)
	f.store_string("{\n" + ",\n".join(lines) + "\n}\n")
	f.close()
