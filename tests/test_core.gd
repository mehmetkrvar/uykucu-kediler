extends SceneTree

const TEST_SAVE_PATH := "user://test_save.json"

var _passed: int = 0
var _failed: int = 0
var _ran: bool = false


func _process(_delta: float) -> bool:
	if _ran:
		return false
	_ran = true
	_run_tests()
	return false


func _run_tests() -> void:
	_delete_test_files()
	_remove_existing_node("GameState")
	_remove_existing_node("SaveManager")

	var sm_script: GDScript = load("res://scripts/autoload/save_manager.gd") as GDScript
	var gs_script: GDScript = load("res://scripts/autoload/game_state.gd") as GDScript

	_check(sm_script != null, "Load save_manager.gd")
	_check(gs_script != null, "Load game_state.gd")
	if sm_script == null or gs_script == null:
		_finish()
		return

	var sm: Node = sm_script.new() as Node
	sm.name = "SaveManager"
	sm.set("save_path", TEST_SAVE_PATH)
	root.add_child(sm)

	var gs: Node = gs_script.new() as Node
	gs.name = "GameState"
	root.add_child(gs)

	# 1) Missing file defaults loaded through _ready()
	_check(sm.is_inside_tree() and gs.is_inside_tree(), "SaveManager and GameState are inside active SceneTree")
	_check(int(gs.get("current_level")) == 1, "Default current_level is 1")
	_check(int(gs.get("fish")) == 100, "Default fish is 100")
	_check(int(gs.get("hints")) == 3, "Default hints is 3")
	_check(bool(sm.call("get_value", "settings.reduce_motion", true)) == false, "Default settings.reduce_motion is false")

	# 2) Save and reload round trip (including atomic overwrite & deep-merge)
	var saved_count: Array[int] = [0]
	sm.connect("saved", func() -> void: saved_count[0] += 1)

	sm.call("set_value", "fish", 275)
	sm.call("set_value", "current_level", 4)
	sm.call("set_value", "hints", 7)
	sm.call("set_value", "settings.reduce_motion", true)
	sm.call("set_value", "board_in_progress", {"level": 4, "rects": [1, 2]})
	sm.call("flush")

	_check(saved_count[0] == 1, "SaveManager emits saved signal on flush")
	_check(FileAccess.file_exists(TEST_SAVE_PATH), "Test save file exists after flush")
	_check(not FileAccess.file_exists(TEST_SAVE_PATH + ".tmp"), "Temp file removed after atomic rename")

	# Second save over existing file via NOTIFICATION_APPLICATION_PAUSED (atomic overwrite + mobile lifecycle)
	sm.call("set_value", "fish", 310)
	sm.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	_check(saved_count[0] == 2, "NOTIFICATION_APPLICATION_PAUSED flushes and atomically overwrites existing save")

	var reloaded: Dictionary = sm.call("load_data") as Dictionary
	_check(reloaded.get("fish") == 310 and typeof(reloaded.get("fish")) == TYPE_INT, "Reload round trip restores fish as int")
	_check(reloaded.get("current_level") == 4 and typeof(reloaded.get("current_level")) == TYPE_INT, "Reload round trip restores current_level as int")
	var reloaded_settings: Dictionary = reloaded.get("settings", {}) as Dictionary
	_check(reloaded_settings.get("reduce_motion") == true, "Reload round trip restores nested reduce_motion")
	_check(reloaded_settings.get("haptics") == true, "Reload round trip preserves untouched default settings")
	var reloaded_board: Variant = reloaded.get("board_in_progress")
	_check(reloaded_board is Dictionary and int((reloaded_board as Dictionary).get("level", 0)) == 4, "Reload round trip restores board_in_progress")

	# Verify fresh GameState._ready() reads non-default saved values from SaveManager
	root.remove_child(gs)
	gs.free()
	gs = gs_script.new() as Node
	gs.name = "GameState"
	root.add_child(gs)
	_check(int(gs.get("fish")) == 310 and int(gs.get("current_level")) == 4 and int(gs.get("hints")) == 7, "GameState _ready reads persisted values from SaveManager")

	# Deep-merge check for partial save missing newer keys
	_write_raw_file(TEST_SAVE_PATH, "{\"version\": 1, \"fish\": 77, \"settings\": {\"haptics\": false}}")
	var merged: Dictionary = sm.call("load_data") as Dictionary
	var merged_settings: Dictionary = merged.get("settings", {}) as Dictionary
	_check(merged.get("fish") == 77 and merged.get("hints") == 3 and merged.get("current_level") == 1, "Deep-merge keeps saved values and fills missing top-level defaults")
	_check(merged_settings.get("haptics") == false and merged_settings.get("reduce_motion") == false and is_equal_approx(float(merged_settings.get("music", 0.0)), 0.8), "Deep-merge fills missing nested settings keys")

	# 3) Corrupt file falls back to defaults (no .bak backup present; backup recovery is in test_session.gd)
	if FileAccess.file_exists(TEST_SAVE_PATH + ".bak"):
		DirAccess.remove_absolute(TEST_SAVE_PATH + ".bak")
	_write_raw_file(TEST_SAVE_PATH, "{corrupt json!!!")
	var fallback: Dictionary = sm.call("load_data") as Dictionary
	_check(fallback.get("version") == sm.get("SAVE_VERSION") and fallback.get("current_level") == 1 and fallback.get("fish") == 100 and fallback.get("hints") == 3, "Corrupt JSON falls back to defaults")

	_write_raw_file(TEST_SAVE_PATH, "[1, 2, 3]")
	var array_fallback: Dictionary = sm.call("load_data") as Dictionary
	_check(array_fallback.get("fish") == 100 and array_fallback.get("current_level") == 1, "Non-dictionary JSON falls back to defaults")

	# Reset cleanly to defaults for GameState tests
	_delete_test_files()
	sm.call("load_data")
	root.remove_child(gs)
	gs.free()
	gs = gs_script.new() as Node
	gs.name = "GameState"
	root.add_child(gs)

	var fish_events: Array[int] = []
	var hints_events: Array[int] = []
	var level_events: Array[int] = []
	gs.connect("fish_changed", func(amount: int) -> void: fish_events.append(amount))
	gs.connect("hints_changed", func(amount: int) -> void: hints_events.append(amount))
	gs.connect("level_changed", func(level: int) -> void: level_events.append(level))

	# 4) spend_fish returns false when insufficient, true when sufficient
	var insufficient_ok: bool = bool(gs.call("spend_fish", 150))
	_check(not insufficient_ok and int(gs.get("fish")) == 100 and fish_events.is_empty(), "spend_fish returns false when insufficient without modifying fish")

	var sufficient_ok: bool = bool(gs.call("spend_fish", 40))
	_check(sufficient_ok and int(gs.get("fish")) == 60 and fish_events == [60] and int(sm.call("get_value", "fish", -1)) == 60, "spend_fish deducts fish, persists, and emits fish_changed")

	gs.call("add_fish", 25)
	_check(int(gs.get("fish")) == 85 and fish_events == [60, 85] and int(sm.call("get_value", "fish", -1)) == 85, "add_fish increments fish, persists, and emits fish_changed")

	# Hints checks
	var hint1: bool = bool(gs.call("use_hint"))
	var hint2: bool = bool(gs.call("use_hint"))
	var hint3: bool = bool(gs.call("use_hint"))
	var hint4: bool = bool(gs.call("use_hint"))
	_check(hint1 and hint2 and hint3 and not hint4 and int(gs.get("hints")) == 0, "use_hint decrements to 0 then returns false")
	gs.call("add_hints", 2)
	_check(int(gs.get("hints")) == 2 and hints_events == [2, 1, 0, 2], "add_hints increments hints and emits hints_changed")

	# 5) complete_level increments and saves
	gs.call("complete_level")
	_check(int(gs.get("current_level")) == 2 and level_events == [2], "complete_level increments current_level and emits level_changed")
	var persisted_after_complete: Dictionary = sm.call("load_data") as Dictionary
	_check(persisted_after_complete.get("current_level") == 2 and persisted_after_complete.get("fish") == 85, "complete_level persists state to disk")

	_finish()


func _write_raw_file(path: String, content: String) -> void:
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if file != null:
		file.store_string(content)
		file.flush()
		file.close()


func _remove_existing_node(node_name: String) -> void:
	var existing: Node = root.get_node_or_null(node_name)
	if existing != null:
		root.remove_child(existing)
		existing.free()


func _delete_test_files() -> void:
	if FileAccess.file_exists(TEST_SAVE_PATH):
		DirAccess.remove_absolute(TEST_SAVE_PATH)
	if FileAccess.file_exists(TEST_SAVE_PATH + ".tmp"):
		DirAccess.remove_absolute(TEST_SAVE_PATH + ".tmp")
	if FileAccess.file_exists(TEST_SAVE_PATH + ".bak"):
		DirAccess.remove_absolute(TEST_SAVE_PATH + ".bak")


func _check(condition: bool, label: String) -> void:
	if condition:
		_passed += 1
		print("PASS: %s" % label)
	else:
		_failed += 1
		print("FAIL: %s" % label)


func _finish() -> void:
	_delete_test_files()
	if FileAccess.file_exists(TEST_SAVE_PATH):
		_failed += 1
		print("FAIL: Cleanup test save file")
	else:
		_passed += 1
		print("PASS: Cleanup test save file")
	print("Core tests finished: %d passed, %d failed" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)
