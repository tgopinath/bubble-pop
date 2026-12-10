class_name TestBase
extends Node
## Shared helpers for the phase integration tests.

var fails := 0
var passes := 0


func ok(cond: bool, what: String) -> void:
	print(("PASS  " if cond else "FAIL  ") + what)
	if cond:
		passes += 1
	else:
		fails += 1


func frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func secs(t: float) -> void:
	await get_tree().create_timer(t, true).timeout


## Keeps the runner alive across Router scene changes, and switches to a
## throwaway save file so tests never touch the player's real progress.
func detach_from_scene() -> void:
	GameData.save_path = "user://bp_tests_save.json"
	wipe_test_save()
	GameData.load_game()
	var dummy := Node.new()
	get_tree().root.add_child.call_deferred(dummy)
	await frames(2)
	get_tree().current_scene = dummy
	await frames(3)


## Removes the test save and every companion file (backup, temp, resume).
func wipe_test_save() -> void:
	var p := GameData.save_path
	for f in [p, p + ".bak", p + ".tmp", p + ".corrupt", GameData.resume_path(), GameData.resume_path() + ".tmp"]:
		if FileAccess.file_exists(f):
			DirAccess.remove_absolute(f)


## Navigates and waits until the fade transition has fully finished.
func goto(key: String) -> Node:
	Router.go(key)
	await frames(3)
	while Router.is_busy():
		await frames(1)
	await frames(3)
	return get_tree().current_scene


func finish() -> void:
	print("RESULT: %s (%d passed, %d failed)" % ["OK" if fails == 0 else "FAILED", passes, fails])
	get_tree().paused = false
	get_tree().quit(1 if fails > 0 else 0)
