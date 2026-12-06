extends SceneTree
## Day 14: Main menu room vignette tests (Living Room and Kitchen stages, day and night).
## Run: godot --headless --path . --script res://tests/test_menu_rooms.gd
## Uses a temporary save path and restores GameState/Palette so the player's save is never touched.

const PaletteScript = preload("res://scripts/autoload/palette.gd")
const TEST_SAVE_PATH: String = "user://test_menu_rooms_save.json"
const MENU_SCENE: String = "res://scenes/main_menu.tscn"

var _passed: int = 0
var _failed: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var sm: Node = root.get_node_or_null("SaveManager")
	var gs: Node = root.get_node_or_null("GameState")
	var pal: Node = root.get_node_or_null("Palette")
	_check(sm != null and gs != null and pal != null, "SaveManager, GameState, and Palette autoloads present")
	if sm == null or gs == null or pal == null:
		_finish()
		return

	var original_path: String = str(sm.get("save_path"))
	var original_level: int = int(gs.get("current_level"))
	var original_night_mode: int = int(pal.get("night_mode"))

	_delete_test_files()
	sm.set("save_path", TEST_SAVE_PATH)
	sm.call("load_data")

	# Start on handmade level 1 so MainMenu._ready() does not spawn a background level prebuild thread.
	gs.set("current_level", 1)

	var packed: PackedScene = load(MENU_SCENE) as PackedScene
	_check(packed != null, "main menu scene loads")
	if packed != null:
		var menu: Control = packed.instantiate() as Control
		root.add_child(menu)
		await process_frame
		await process_frame

		var room_art: Control = menu.find_child("RoomArt", true, false) as Control
		_check(room_art != null, "RoomArt node found in main menu")
		if room_art != null:
			_check(
				room_art.size.x >= 10.0 and room_art.size.y >= 10.0,
				"RoomArt has drawable size (%.0fx%.0f)" % [room_art.size.x, room_art.size.y]
			)
			_check(int(room_art.get("room_index")) == 0, "initial level 1 sets room_index 0")
			_check(int(room_art.get("level_in_room")) == 1, "initial level 1 sets level_in_room 1")

			# Confirm _refresh_room updates room_index and level_in_room for Kitchen level 75 -> room 1.
			gs.set("current_level", 75)
			menu.call("_refresh_room")
			_check(int(room_art.get("room_index")) == 1, "_refresh_room sets room_index 1 for level 75")
			_check(int(room_art.get("level_in_room")) == 25, "_refresh_room sets level_in_room 25 for level 75")

			# Day 24 fix: levels after the shipped rooms are Kyoto Bonus Nights (level 1251 -> room 8, full).
			gs.set("current_level", 1251)
			menu.call("_refresh_room")
			_check(int(room_art.get("room_index")) == Rooms.RELEASED_ROOMS - 1, "_refresh_room shows Kyoto for Bonus Night level 1251")
			gs.set("current_level", 101)
			menu.call("_refresh_room")
			_check(int(room_art.get("room_index")) == 2, "_refresh_room sets room_index 2 for level 101")

			# Exercise drawing for room_index 0 (Living Room) and 1 (Kitchen) at all fill stages, day and night.
			var stages: Array[int] = [1, 10, 20, 30, 40, 50]
			var room_indices: Array[int] = [0, 1]
			var modes: Array[int] = [PaletteScript.NightMode.OFF, PaletteScript.NightMode.ON]
			for mode: int in modes:
				var mode_label: String = "night" if mode == PaletteScript.NightMode.ON else "day"
				pal.call("set_night_mode", mode)
				for ri: int in room_indices:
					for stage: int in stages:
						room_art.set("room_index", ri)
						room_art.set("level_in_room", stage)
						room_art.queue_redraw()
						await process_frame
						await process_frame
						_check(
							int(room_art.get("room_index")) == ri and int(room_art.get("level_in_room")) == stage,
							"RoomArt drew room %d stage %d (%s)" % [ri, stage, mode_label]
						)

			# Verify posmod 24 wrapping (25 -> Kitchen) and fallback room (2 -> Living Room) draw cleanly.
			var extra_rooms: Array[int] = [2, 25]
			for ri: int in extra_rooms:
				room_art.set("room_index", ri)
				room_art.set("level_in_room", 50)
				room_art.queue_redraw()
				await process_frame
				await process_frame
				_check(int(room_art.get("room_index")) == ri, "RoomArt drew wrapped/fallback room %d stage 50" % ri)

		root.remove_child(menu)
		menu.free()

	# Restore Palette, GameState, and SaveManager without touching the real save.
	pal.call("set_night_mode", original_night_mode)
	gs.set("current_level", original_level)
	sm.set("save_path", original_path)
	sm.call("load_data")
	_delete_test_files()

	_check(int(gs.get("current_level")) == original_level, "GameState.current_level restored")
	_check(str(sm.get("save_path")) == original_path, "SaveManager.save_path restored")
	_check(not FileAccess.file_exists(TEST_SAVE_PATH), "temp save file cleaned up")

	_finish()


func _delete_test_files() -> void:
	var suffixes: Array[String] = ["", ".tmp", ".bak"]
	for suffix: String in suffixes:
		var p: String = TEST_SAVE_PATH + suffix
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))


func _check(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		print("FAIL: " + label)


func _finish() -> void:
	print("Menu room tests finished: %d passed, %d failed" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)
