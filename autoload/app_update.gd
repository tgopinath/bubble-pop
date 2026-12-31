extends Node
## Offers a newer version to people who installed the APK from our site or GitHub.
## The list of current versions is public (apps.baniantreee.com/updates.json). The APK downloads in
## the browser and Android asks before installing it. Does nothing on other platforms, or when the
## game came from Google Play, which updates it by itself.
## Same rules as android-wrappers/shared/update/AutoUpdate.java; this game is exported without Gradle.

const FEED := "https://apps.baniantreee.com/updates.json"
const TRUSTED := ["https://github.com/tgopinath/", "https://games.baniantreee.com/", "https://apps.baniantreee.com/"]
const LATER_FILE := "user://update_later"
const DAY := 86400

func _ready() -> void:
	if OS.get_name() != "Android" or OS.has_feature("editor") or not Engine.has_singleton("AndroidRuntime"):
		return
	if Time.get_unix_time_from_system() < _later():
		return
	await get_tree().create_timer(3.0).timeout # let the game open first
	_check()

func _check() -> void:
	var context = Engine.get_singleton("AndroidRuntime").getApplicationContext()
	if context == null:
		return
	var pkg: String = context.getPackageName()
	var pm = context.getPackageManager()
	if str(pm.getInstallerPackageName(pkg)) == "com.android.vending":
		return
	var info = pm.getPackageInfo(pkg, 0)
	if info == null:
		return
	var http := HTTPRequest.new()
	http.timeout = 8.0
	http.body_size_limit = 512 * 1024
	add_child(http)
	if http.request(FEED) == OK:
		var res: Array = await http.request_completed
		if res[0] == HTTPRequest.RESULT_SUCCESS and res[1] == 200:
			var update := newer(res[3].get_string_from_utf8(), pkg, int(info.versionCode))
			if not update.is_empty():
				_offer(update)
	http.queue_free()

## The newer version in the list for this app, or {} when there is none (or the list is not usable).
static func newer(text: String, pkg: String, have: int) -> Dictionary:
	var json := JSON.new()
	if json.parse(text) != OK or not json.data is Dictionary:
		return {}
	var apps = json.data.get("apps")
	if not apps is Dictionary or not apps.get(pkg) is Dictionary:
		return {}
	var app: Dictionary = apps[pkg]
	var url := str(app.get("url", ""))
	if int(app.get("versionCode", 0)) <= have or not TRUSTED.any(func(t): return url.begins_with(t)):
		return {}
	return {"url": url, "version": str(app.get("versionName", ""))}

func _offer(update: Dictionary) -> void:
	var d := ConfirmationDialog.new()
	d.title = "Update available"
	d.dialog_text = "A newer version (%s) is ready.\nIt downloads in your browser; open the file to install it.\nYour progress stays." % update.version
	d.ok_button_text = "Update"
	d.cancel_button_text = "Later"
	d.confirmed.connect(func(): OS.shell_open(update.url))
	d.canceled.connect(_save_later)
	d.visibility_changed.connect(func(): if not d.visible: d.queue_free())
	get_tree().root.add_child(d)
	d.popup_centered()

func _later() -> float:
	var f := FileAccess.open(LATER_FILE, FileAccess.READ)
	return f.get_as_text().to_float() if f else 0.0

func _save_later() -> void:
	var f := FileAccess.open(LATER_FILE, FileAccess.WRITE)
	if f:
		f.store_string(str(Time.get_unix_time_from_system() + DAY))
