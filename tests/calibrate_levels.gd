extends "res://tests/balance_sim.gd"
## Per-level calibration (generate-and-test): for each level the balance bot
## plays up to VARIANTS seed variants RUNS times each with unlimited moves.
## The variant whose 70th-percentile shot count is closest to
## LevelGen.target_need() is kept, and {variant, need} is written to
## res://data/level_needs.json. LevelGen builds each moves budget from it.
## Re-run after changing the generator:
##   godot --headless --path . res://tests/calibrate_levels.tscn -- runs=4

const OUT := "res://data/level_needs.json"
const VARIANTS := 8


func _ready() -> void:
	var runs := 4
	var from := 1
	for a in OS.get_cmdline_user_args():
		if a.begins_with("runs="):
			runs = int(a.substr(5))
		if a.begins_with("from="):
			from = int(a.substr(5))
	rng.seed = 2024
	board = Board.new()
	add_child(board)
	board.setup(8.0, 176.0, 970.0, 1130.0)
	var out := {}
	if from > 1 and FileAccess.file_exists(OUT):
		out = JSON.parse_string(FileAccess.get_file_as_string(OUT))
	var t0 := Time.get_ticks_msec()
	for n in range(from, 301):
		var best := {}
		var best_err := INF
		var target := 0.0
		for v in VARIANTS:
			var def := LevelGen.generate(n, true, v)
			target = LevelGen.target_need(n, str(def["objective"]["type"]))
			var shots: Array[int] = []
			for r in runs:
				var res := _play(def, 150)
				shots.append(int(res["shots"]) if res["won"] else 150)
			shots.sort()
			var need := shots[clampi(ceili(shots.size() * 0.7) - 1, 0, shots.size() - 1)]
			var err := absf(need - target) / target
			if err < best_err:
				best_err = err
				best = {"variant": v, "need": need}
			if err <= 0.2:
				break
		out[str(n)] = best
		if n % 10 == 0:
			_save(out)
			print("level %d  variant %d  need %d (target %.0f)  (%.0fs)" % [n, int(best["variant"]), int(best["need"]), target, (Time.get_ticks_msec() - t0) / 1000.0])
	_save(out)
	print("CALIBRATION DONE")
	get_tree().quit()


func _save(out: Dictionary) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://data"))
	var f := FileAccess.open(OUT, FileAccess.WRITE)
	f.store_string(JSON.stringify(out, "\t"))
	f.close()
