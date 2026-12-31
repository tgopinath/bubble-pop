extends CanvasLayer
## Scene navigation with fade transitions, Android back-button routing,
## a modal stack and toast messages. Also saves when the app is backgrounded.

const SCENES := {
	"splash": "res://scenes/splash.tscn",
	"menu": "res://scenes/main_menu.tscn",
	"game": "res://scenes/game.tscn",
	"levels": "res://scenes/level_select.tscn",
	"settings": "res://scenes/settings.tscn",
	"shop": "res://scenes/shop.tscn",
	"daily": "res://scenes/daily_rewards.tscn",
	"achievements": "res://scenes/achievements.tscn",
	"event": "res://scenes/event.tscn",
	"village": "res://scenes/village.tscn",
	"story": "res://scenes/story.tscn",
	"scores": "res://scenes/scores.tscn",
	"party": "res://scenes/party.tscn",
	"party_results": "res://scenes/party_results.tscn",
	"online": "res://scenes/online.tscn",
	"online_lobby": "res://scenes/online_lobby.tscn",
	"online_game": "res://scenes/online_game.tscn",
	"online_results": "res://scenes/online_results.tscn",
}
## Screens a secondary screen (shop, daily, achievements) can return to.
const HUBS := ["menu", "levels"]

var modal_stack: Array = []
var input_blocked := false
var _fade: ColorRect
var _busy := false
var current_key := "splash"
var _hub := "menu"
var _toast: PanelContainer
var _toast_lbl: Label
var _toast_tw: Tween


func _ready() -> void:
	layer = 100
	process_mode = Node.PROCESS_MODE_ALWAYS
	UI.apply_global_theme()
	_fade = ColorRect.new()
	_fade.color = Color(UI.BG_TOP, 0.0)
	_fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_fade)
	_toast = PanelContainer.new()
	_toast.add_theme_stylebox_override("panel", UI.panel_style(Color(0.05, 0.08, 0.2, 0.95), 30, 20))
	_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast.modulate.a = 0.0
	_toast_lbl = UI.label("", 28, UI.TEXT)
	_toast.add_child(_toast_lbl)
	add_child(_toast)


func go(key: String) -> void:
	if _busy or not SCENES.has(key):
		return
	_busy = true
	GameData.flush()
	if HUBS.has(current_key):
		_hub = current_key
	current_key = key
	modal_stack.clear()
	_fade.mouse_filter = Control.MOUSE_FILTER_STOP
	var tw := create_tween()
	tw.tween_property(_fade, "color:a", 1.0, 0.16)
	await tw.finished
	get_tree().paused = false
	get_tree().change_scene_to_file(SCENES[key])
	Audio.play_music(music_for(key))
	await get_tree().process_frame
	await get_tree().process_frame
	var tw2 := create_tween()
	tw2.tween_property(_fade, "color:a", 0.0, 0.22)
	await tw2.finished
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_busy = false


## Rebuilds the current screen in place (no fade), e.g. turning a map page.
func reload_current() -> void:
	if _busy:
		return
	modal_stack.clear()
	get_tree().reload_current_scene()


## Background track for a screen: gameplay has its own, the splash is silent.
static func music_for(key: String) -> String:
	if key == "game" or key == "online_game":
		return "game"
	return "" if key == "splash" else "menu"


## Returns to whichever hub (menu or level map) opened this screen.
func back_from_secondary() -> void:
	go(_hub)


func is_busy() -> bool:
	return _busy


func handle_back() -> void:
	if _busy or input_blocked:
		return
	if not modal_stack.is_empty():
		var top: Variant = modal_stack.back()
		if is_instance_valid(top):
			top.handle_back()
			return
		modal_stack.pop_back()
	var s := get_tree().current_scene
	if s and s.has_method("on_back"):
		s.on_back()


func toast(msg: String) -> void:
	_toast_lbl.text = msg
	_toast.reset_size()
	var sz := _toast.get_combined_minimum_size()
	var vr := get_viewport().get_visible_rect().size
	_toast.size = sz
	_toast.position = Vector2((vr.x - sz.x) * 0.5, vr.y - 260.0)
	if _toast_tw:
		_toast_tw.kill()
	_toast_tw = create_tween()
	_toast_tw.tween_property(_toast, "modulate:a", 1.0, 0.15)
	_toast_tw.tween_interval(1.8)
	_toast_tw.tween_property(_toast, "modulate:a", 0.0, 0.3)


func _input(event: InputEvent) -> void:
	# Escape mirrors the Android back button for desktop testing.
	if event is InputEventKey:
		var k := event as InputEventKey
		if k.pressed and not k.echo and k.keycode == KEY_ESCAPE:
			get_viewport().set_input_as_handled()
			handle_back()


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_WM_GO_BACK_REQUEST:
			handle_back()
		NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT:
			# Android may kill a backgrounded app without warning: always write
			if what == NOTIFICATION_APPLICATION_PAUSED:
				GameData.save_game()
			else:
				GameData.flush()
			if not is_inside_tree():
				return
			var s := get_tree().current_scene
			if s and s.has_method("on_app_paused"):
				s.on_app_paused()
		NOTIFICATION_WM_CLOSE_REQUEST:
			GameData.flush()
			if is_inside_tree():
				var cs := get_tree().current_scene
				if cs and cs.has_method("save_snapshot"):
					cs.save_snapshot()
