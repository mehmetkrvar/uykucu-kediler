extends SceneTree
## Day 8 rooms + main menu PLAY / CONTINUE tests.
## Run: godot --headless --path . --script res://tests/test_rooms.gd
## Never touches the real save: SaveManager.save_path points at a temp file while the menu runs.

const TEST_SAVE_PATH := "user://test_rooms_save.json"
const MENU_SCENE := "res://scenes/main_menu.tscn"

var _passed: int = 0
var _failed: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var original_locale: String = TranslationServer.get_locale()
	_test_room_index()
	_test_level_in_room()
	_test_name_keys()
	_test_translations()
	TranslationServer.set_locale(original_locale)
	await _test_main_menu()
	TranslationServer.set_locale(original_locale)
	print("Rooms tests finished: %d passed, %d failed" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _test_room_index() -> void:
	var cases: Dictionary[int, int] = {
		1: 0, 50: 0, 51: 1, 100: 1, 101: 2, 1150: 22, 1151: 23, 1200: 23,
		1201: 0, 1250: 0, 1251: 1, 2400: 23, 2401: 0,
	}
	for n: int in cases:
		var got: int = Rooms.room_index(n)
		_check(got == cases[n], "room_index(%d) == %d (got %d)" % [n, cases[n], got])
	_check(Rooms.room_index(0) == 0 and Rooms.room_index(-5) == 0, "room_index clamps numbers below 1 to room 0")
	_check(Rooms.room_count() == 24, "room_count() == 24")
	_check(Rooms.ROOM_LENGTH == 50, "ROOM_LENGTH == 50")


func _test_level_in_room() -> void:
	var cases: Dictionary[int, int] = {1: 1, 12: 12, 50: 50, 51: 1, 99: 49, 100: 50, 1200: 50, 1201: 1, 1212: 12}
	for n: int in cases:
		var got: int = Rooms.level_in_room(n)
		_check(got == cases[n], "level_in_room(%d) == %d (got %d)" % [n, cases[n], got])
	var ok: bool = true
	for n: int in range(1, 2500):
		var r: int = Rooms.level_in_room(n)
		if r < 1 or r > Rooms.ROOM_LENGTH:
			ok = false
	_check(ok, "level_in_room always in 1..50 for 1..2499")


func _test_name_keys() -> void:
	_check(Rooms.room_name_key(0) == "ROOM_1", "room_name_key(0) == ROOM_1")
	_check(Rooms.room_name_key(7) == "ROOM_8", "room_name_key(7) == ROOM_8")
	_check(Rooms.room_name_key(23) == "ROOM_24", "room_name_key(23) == ROOM_24")
	_check(Rooms.room_name_key(Rooms.room_index(1201)) == "ROOM_1", "level 1201 is back in ROOM_1")


func _test_translations() -> void:
	var expected_tr: Dictionary[String, String] = {
		"ROOM_1": "Oturma Odası", "ROOM_8": "İstanbul Balkonu", "ROOM_12": "İskandinav Orman Evi",
		"ROOM_18": "Kuzey Işıkları İglosu", "ROOM_24": "Rüya Sarayı",
		"CONTINUE": "Devam et - Bölüm %d", "ROOM_PROGRESS": "%d / %d", "TIME_LABEL": "Süre",
	}
	var expected_en: Dictionary[String, String] = {
		"ROOM_1": "Living Room", "ROOM_8": "Istanbul Balcony", "ROOM_10": "Paris Rooftop Studio",
		"ROOM_24": "Dream Palace", "CONTINUE": "Continue - Level %d", "ROOM_PROGRESS": "%d / %d",
		"TIME_LABEL": "Time",
	}
	TranslationServer.set_locale("tr")
	for key: String in expected_tr:
		var got: String = String(TranslationServer.translate(key))
		_check(got == expected_tr[key], "tr %s == '%s' (got '%s')" % [key, expected_tr[key], got])
	var all_tr: bool = true
	for i: int in Rooms.room_count():
		var key: String = Rooms.room_name_key(i)
		var got: String = String(TranslationServer.translate(key))
		if got.is_empty() or got == key:
			all_tr = false
			print("  missing tr: %s" % key)
	_check(all_tr, "every ROOM_1..ROOM_24 translates in tr")

	TranslationServer.set_locale("en")
	for key: String in expected_en:
		var got: String = String(TranslationServer.translate(key))
		_check(got == expected_en[key], "en %s == '%s' (got '%s')" % [key, expected_en[key], got])
	var all_en: bool = true
	var names: Dictionary[String, bool] = {}
	for i: int in Rooms.room_count():
		var key: String = Rooms.room_name_key(i)
		var got: String = String(TranslationServer.translate(key))
		names[got] = true
		if got.is_empty() or got == key:
			all_en = false
			print("  missing en: %s" % key)
	_check(all_en, "every ROOM_1..ROOM_24 translates in en")
	_check(names.size() == 24, "24 distinct en room names")


func _test_main_menu() -> void:
	var sm: Node = root.get_node_or_null("SaveManager")
	var gs: Node = root.get_node_or_null("GameState")
	_check(sm != null and gs != null, "SaveManager and GameState autoloads present")
	if sm == null or gs == null:
		return
	var original_path: String = str(sm.get("save_path"))
	var original_level: int = int(gs.get("current_level"))
	_delete_test_files()
	sm.set("save_path", TEST_SAVE_PATH)
	sm.call("load_data")   # temp file is missing -> defaults; the real save is never written
	TranslationServer.set_locale("en")

	# Handmade levels only: the menu's prebuild returns at once for them (no worker thread).
	var level_number: int = 3
	gs.set("current_level", level_number)

	sm.call("set_value", "board_in_progress", {
		"level_id": "handmade_003", "level_number": level_number,
		"blankets": [{"x": 0, "y": 0, "w": 1, "h": 2, "c": 0}],
	})
	var menu: Control = await _open_menu()
	var play: Button = menu.get("play_button") as Button if menu != null else null
	_check(play != null, "main menu has play_button")
	if play != null:
		var want: String = TranslationServer.translate("CONTINUE") % level_number
		_check(play.text == want, "CONTINUE shown for a matching board_in_progress ('%s')" % play.text)
		_check(bool(menu.get("is_continue")), "is_continue true")
		_check(play.size.y >= 96.0, "PLAY button >= 96 px high (%.0f)" % play.size.y)
		var room_label: Label = menu.get("room_name_label") as Label
		_check(room_label != null and room_label.text == "Living Room", "room card shows the room name")
		var progress_label: Label = menu.get("room_progress_label") as Label
		_check(progress_label != null and progress_label.text == "3 / 50", "room progress '3 / 50'")
		var tier_label: Label = menu.get("tier_label") as Label
		_check(int(menu.get("shown_tier")) > 0 and tier_label != null and tier_label.text.length() > 0
			and not tier_label.text.begins_with("TIER_"), "tier chip shows the handmade level's tier")
		var card: Control = menu.get("room_card") as Control
		_check(card != null and card.get_global_rect().end.y <= play.get_global_rect().position.y,
			"room card sits above PLAY")
	_close_menu(menu)

	# Board of another level -> PLAY.
	sm.call("set_value", "board_in_progress", {
		"level_id": "handmade_002", "level_number": 2,
		"blankets": [{"x": 0, "y": 0, "w": 1, "h": 2, "c": 0}],
	})
	await _expect_play(level_number, "PLAY for a board of another level")

	# Only pre-placed (fixed) blankets -> PLAY.
	sm.call("set_value", "board_in_progress", {
		"level_id": "handmade_003", "level_number": level_number,
		"blankets": [{"x": 0, "y": 0, "w": 1, "h": 1, "c": 0, "f": true}],
	})
	await _expect_play(level_number, "PLAY when only fixed blankets are saved")

	# Empty blanket list and no board at all -> PLAY.
	sm.call("set_value", "board_in_progress", {"level_id": "handmade_003", "level_number": level_number, "blankets": []})
	await _expect_play(level_number, "PLAY for an empty saved board")
	sm.call("set_value", "board_in_progress", null)
	await _expect_play(level_number, "PLAY without board_in_progress")

	# Turkish texts on the menu.
	TranslationServer.set_locale("tr")
	sm.call("set_value", "board_in_progress", {
		"level_id": "handmade_003", "level_number": level_number,
		"blankets": [{"x": 0, "y": 0, "w": 1, "h": 2, "c": 0}],
	})
	menu = await _open_menu()
	play = menu.get("play_button") as Button if menu != null else null
	_check(play != null and play.text == "Devam et - Bölüm 3", "tr CONTINUE text ('%s')" % (play.text if play else ""))
	var tr_room: Label = menu.get("room_name_label") as Label if menu != null else null
	_check(tr_room != null and tr_room.text == "Oturma Odası", "tr room name on the card")
	_close_menu(menu)

	# Restore the real save state in memory; nothing was written to save.json.
	gs.set("current_level", original_level)
	sm.set("save_path", original_path)
	sm.call("load_data")
	_delete_test_files()
	_check(not FileAccess.file_exists(TEST_SAVE_PATH), "temp save removed")
	_check(str(sm.get("save_path")) == original_path, "save_path restored")


func _expect_play(level_number: int, label: String) -> void:
	var menu: Control = await _open_menu()
	var play: Button = menu.get("play_button") as Button if menu != null else null
	var want: String = TranslationServer.translate("PLAY_LEVEL") % level_number
	_check(play != null and play.text == want and not bool(menu.get("is_continue")),
		"%s ('%s')" % [label, play.text if play else ""])
	_close_menu(menu)


func _open_menu() -> Control:
	var packed: PackedScene = load(MENU_SCENE) as PackedScene
	if packed == null:
		_check(false, "main menu scene loads")
		return null
	var menu: Control = packed.instantiate() as Control
	root.add_child(menu)
	await process_frame
	await process_frame
	return menu


func _close_menu(menu: Control) -> void:
	if menu == null:
		return
	root.remove_child(menu)
	menu.free()


func _delete_test_files() -> void:
	for suffix: String in ["", ".tmp", ".bak"]:
		var p: String = TEST_SAVE_PATH + suffix
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)


func _check(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
		print("PASS: %s" % label)
	else:
		_failed += 1
		print("FAIL: %s" % label)
