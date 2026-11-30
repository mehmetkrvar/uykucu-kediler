extends SceneTree
## Smoke test: main menu -> PLAY -> game screen -> debug complete -> main menu.
## Run: godot --headless --path . --script res://tests/test_smoke.gd

const STEP_WAIT := 0.8  # longer than Router fade out + fade in (0.5 s)

var _failed: bool = false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	change_scene_to_file("res://scenes/main_menu.tscn")
	await create_timer(STEP_WAIT).timeout
	_check(current_scene != null and current_scene.name == "MainMenu", "main menu loaded")
	var gs: Node = root.get_node_or_null("GameState")
	var sm: Node = root.get_node_or_null("SaveManager")
	_check(gs != null and sm != null, "autoloads present")
	var start_level: int = int(gs.current_level)
	var play: Button = current_scene.get("play_button") as Button
	_check(play != null and not play.text.is_empty(), "play button text: %s" % (play.text if play else ""))
	play.pressed.emit()

	await create_timer(STEP_WAIT).timeout
	_check(_scene_name() == "GameScreen", "game screen after PLAY (scene=%s)" % _scene_name())
	var dbg: Button = current_scene.get("debug_complete_button") as Button
	dbg.pressed.emit()

	await create_timer(STEP_WAIT).timeout
	_check(_scene_name() == "MainMenu", "main menu after complete (scene=%s)" % _scene_name())
	_check(int(gs.current_level) == start_level + 1, "level advanced")

	# Restore so the smoke test does not change the real save.
	gs.current_level = start_level
	sm.set_value("current_level", start_level)
	sm.flush()
	print("SMOKE %s" % ("FAILED" if _failed else "PASSED"))
	quit(1 if _failed else 0)


func _scene_name() -> String:
	return str(current_scene.name) if current_scene != null else "null"


func _check(cond: bool, label: String) -> void:
	print(("PASS: " if cond else "FAIL: ") + label)
	if not cond:
		_failed = true
