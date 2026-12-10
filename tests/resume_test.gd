extends TestBase
## Resuming an interrupted level: snapshot on backgrounding, restore on
## reopen (moves, score, bubbles, a loaded booster), Restart/win clearing it,
## a different level abandoning it, damaged or junk snapshots, and the
## "Continue Level N" prompt on the main menu.
## Run:  godot --headless --path . res://tests/resume_test.tscn

var g: Node


func _ready() -> void:
	await detach_from_scene()
	await _resume_level()
	await _resume_edge_cases()
	await _resume_menu_prompt()
	finish()


func _write(p: String, t: String) -> void:
	var f := FileAccess.open(p, FileAccess.WRITE)
	f.store_string(t)
	f.close()


# ---------------------------------------------------------------- resume

func _open(level: int) -> Node:
	GameData.current_level = level
	var scene: Node = await goto("game")
	await secs(0.2)
	return scene


func _wait_turn() -> void:
	var t0 := Time.get_ticks_msec()
	while g.state != g.St.AIM and g.state != g.St.DONE and Time.get_ticks_msec() - t0 < 6000:
		await frames(1)
	await secs(0.2)


func _resume_level() -> void:
	GameData.data["unlocked"] = 10
	GameData.clear_resume()
	g = await _open(4)
	ok(not g.resumed, "a level with no snapshot starts fresh")
	Router.handle_back() # close the intro
	await secs(0.4)
	g.fire_at_angle(deg_to_rad(-80.0))
	await _wait_turn()
	g.fire_at_angle(deg_to_rad(-110.0))
	await _wait_turn()
	g.use_booster("rainbow")
	var bombs_before := GameData.booster_count("rainbow")
	var moves: int = g.moves
	var score: int = g.score
	var cells: int = g.board.grid.size()
	var q0: int = int(g.queue[0]["sp"])
	g.on_app_paused() # phone sends the app to the background
	ok(FileAccess.file_exists(GameData.resume_path()), "backgrounding mid-level writes a resume snapshot")
	ok(get_tree().paused, "and pauses the game")
	# the OS kills the app: the next launch opens the level fresh from disk
	g = await _open(4)
	ok(g.resumed, "reopening the level restores the snapshot")
	ok(g.moves == moves and g.score == score and g.board.grid.size() == cells,
			"moves, score and every bubble come back exactly (%d/%d bubbles)" % [g.board.grid.size(), cells])
	ok(int(g.queue[0]["sp"]) == q0 and q0 == GC.Sp.RAINBOW and GameData.booster_count("rainbow") == bombs_before,
			"a loaded booster is still loaded and wasn't charged twice")
	ok(Router.modal_stack.size() == 1, "a Welcome Back card offers Continue or Restart")
	Router.handle_back()
	await secs(0.4)
	ok(g.state == g.St.AIM, "Continue goes straight back to aiming")
	g._pause()
	await frames(2)
	var restart: Button = null
	for b in Router.modal_stack.back().find_children("*", "Button", true, false):
		if (b as Button).text.contains("Restart"):
			restart = b
	restart.pressed.emit()
	await frames(2)
	ok(not FileAccess.file_exists(GameData.resume_path()), "Restart discards the snapshot")
	while Router.is_busy():
		await frames(1)
	g = get_tree().current_scene
	await secs(0.2)
	ok(not g.resumed and g.moves == int(g.def["moves"]), "and the level starts over with full moves")


func _resume_edge_cases() -> void:
	# winning clears the snapshot
	Router.handle_back()
	await secs(0.4)
	g.save_snapshot()
	ok(FileAccess.file_exists(GameData.resume_path()), "snapshot written for the next checks")
	g.board.clear_all()
	g.board.add_bubble(Vector2i(4, 0), 1)
	g.board.add_bubble(Vector2i(5, 0), 1)
	g.objective = {"type": "clear"}
	g.queue[0] = {"c": 1, "sp": GC.Sp.NONE}
	g._sync_shooter()
	g.fire_at_angle((g.board.cell_pos(Vector2i(6, 0)) - g.launcher).angle())
	await _wait_turn()
	ok(g.state == g.St.DONE and not FileAccess.file_exists(GameData.resume_path()), "finishing the level clears the snapshot")
	# a snapshot for another level is dropped when a different level starts
	GameData.save_resume({"level": 3, "cells": [[0, 0, 1, 0, 0]], "moves": 9})
	g = await _open(5)
	ok(not g.resumed and GameData.load_resume().is_empty(), "starting a different level abandons the old snapshot")
	# damaged snapshot → fresh start, no crash
	_write(GameData.resume_path(), "#BUBBLEPOP 2 x\n{")
	g = await _open(5)
	ok(not g.resumed, "a damaged snapshot is ignored and the level starts fresh")
	# hand-edited snapshot with junk cells keeps only valid bubbles
	GameData.save_resume({"level": 5, "moves": 7, "score": 50, "queue": [{"c": 0, "sp": 0}, {"c": 1, "sp": 0}],
			"cells": [[0, 0, 1, 0, 0], [1, 0, 2, 0, 0], [99, 0, 1, 0, 0], [2, 0, 77, 0, 0], [3, 0, -1, 0, 0], "x"]})
	g = await _open(5)
	ok(g.resumed and g.board.grid.size() == 2 and g.moves == 7, "junk cells in a snapshot are skipped, valid ones restored")
	GameData.clear_resume()


func _resume_menu_prompt() -> void:
	GameData.save_resume({"level": 6, "cells": [[0, 0, 1, 0, 0], [1, 0, 2, 0, 0]], "moves": 12,
			"queue": [{"c": 0, "sp": 0}, {"c": 1, "sp": 0}]})
	var menu_script: GDScript = load("res://scripts/screens/main_menu.gd")
	menu_script.set("_resume_prompted", false)
	await goto("menu")
	await secs(0.9)
	var titles: Array = []
	for m in Router.modal_stack:
		titles.append(str((m as Node).find_children("*", "Label", true, false)[0].text))
	ok(titles.size() == 1 and titles[0].contains("Unfinished"), "launching with a saved run offers to continue it %s" % str(titles))
	var cont: Button = null
	for b in Router.modal_stack.back().find_children("*", "Button", true, false):
		if (b as Button).text.contains("Continue Level 6"):
			cont = b
	cont.pressed.emit()
	await frames(3)
	while Router.is_busy():
		await frames(1)
	g = get_tree().current_scene
	ok(g.name == "Game" and g.level == 6 and g.resumed, "Continue opens that level where it was left")
	GameData.clear_resume()
