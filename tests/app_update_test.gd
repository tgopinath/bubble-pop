extends SceneTree
## godot --headless --path . --script tests/app_update_test.gd

func _init() -> void:
	var U = load("res://autoload/app_update.gd")
	var feed := func(code, url): return JSON.stringify({"apps": {"a.b": {"versionCode": code, "versionName": "2.0", "url": url}}})
	var ok := "https://github.com/tgopinath/bubble-pop/releases/latest/download/bubble-pop.apk"
	var fails := 0
	for c in [
		["newer", U.newer(feed.call(4, ok), "a.b", 3).get("url", "") == ok],
		["same version", U.newer(feed.call(3, ok), "a.b", 3).is_empty()],
		["other app", U.newer(feed.call(4, ok), "x.y", 3).is_empty()],
		["untrusted link", U.newer(feed.call(4, "https://github.com/someone/x.apk"), "a.b", 3).is_empty()],
		["not json", U.newer("<html>", "a.b", 3).is_empty()],
		["wrong shape", U.newer("[1]", "a.b", 3).is_empty()],
	]:
		if not c[1]:
			fails += 1
			printerr("FAIL ", c[0])
	print("app_update_test: ", "ok" if fails == 0 else "%d failed" % fails)
	quit(fails)
