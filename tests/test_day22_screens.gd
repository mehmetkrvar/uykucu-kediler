extends SceneTree
## Day 22: UI & flow tests for QuestsScreen, PajamaScreen, ZenScreen, MainMenu activity strip,
## and GameScreen Pajama Party + Zen Mode runs (verifying Zen Mode leaves journey/fish/quests untouched).
## Uses a temporary save path; never touches the player's save.
## Run: godot --headless --path . --script res://tests/test_day22_screens.gd

const DailyQuestsScript = preload("res://scripts/core/daily_quests.gd")
const PajamaPartyScript = preload("res://scripts/core/pajama_party.gd")
const ZenModeScript = preload("res://scripts/core/zen_mode.gd")
const QuestsScreenScript = preload("res://scripts/ui/quests_screen.gd")
const PajamaScreenScript = preload("res://scripts/ui/pajama_screen.gd")
const ZenScreenScript = preload("res://scripts/ui/zen_screen.gd")

const MAIN_MENU_PATH: String = "res://scripts/ui/main_menu.gd"
const GAME_SCREEN_PATH: String = "res://scripts/ui/game_screen.gd"
const TEST_SAVE: String = "user://test_day22_screens_save.json"
const TEST_CACHE: String = "user://test_day22_screens_pajama/"

var _passed: int = 0
var _failed: int = 0
var _sm: Node = null
var _gs: Node = null
var _pal: Node = null
var _old_path: String = ""
var _old_cache: String = ""
var _old_locale: String = ""
var _old_fish: int = 100
var _old_level: int = 1
var _old_night_mode: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_old_locale = TranslationServer.get_locale()
	_old_cache = PajamaPartyScript.cache_dir
	PajamaPartyScript.cache_dir = TEST_CACHE
	_sm = root.get_node_or_null(^"SaveManager")
	_gs = root.get_node_or_null(^"GameState")
	_pal = root.get_node_or_null(^"Palette")
	if _pal != null:
		_old_night_mode = int(_pal.get("night_mode"))
	if _gs != null:
		_old_fish = int(_gs.get("fish"))
		_old_level = int(_gs.get("current_level"))
	if _sm != null:
		_old_path = str(_sm.get("save_path"))
		_cleanup()
		_sm.set("save_path", TEST_SAVE)
		_sm.call("load_data")
		_sm.call("set_value", "settings.reduce_motion", true)

	await _test_quests_screen()
	await _test_pajama_screen()
	await _test_zen_screen()
	await _test_main_menu_activity_strip()
	await _test_game_screen_pajama_and_zen()

	await process_frame
	TranslationServer.set_locale(_old_locale)
	PajamaPartyScript.cache_dir = _old_cache
	if _pal != null:
		_pal.call("set_night_mode", _old_night_mode)
	if _gs != null:
		_gs.set("fish", _old_fish)
		_gs.set("current_level", _old_level)
		_gs.set("pajama_stage", -1)
		_gs.set("zen_config", {})
	if _sm != null:
		var t: Variant = _sm.get("_debounce_timer")
		if t is Timer:
			(t as Timer).stop()
		_sm.set("save_path", _old_path)
		_sm.call("load_data")
	_cleanup()

	print("Day 22 screen tests finished: %d passed, %d failed" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _reset(fish: int = 100, level: int = 1) -> void:
	_cleanup()
	if _sm != null:
		_sm.call("load_data")
		_sm.call("set_value", "settings.reduce_motion", true)
	if _gs != null:
		_gs.set("fish", fish)
		_gs.set("current_level", level)
		_gs.set("daily_date", "")
		_gs.set("routine_active", false)
		_gs.set("pajama_stage", -1)
		_gs.set("zen_config", {})


func _cleanup() -> void:
	for p: String in [TEST_SAVE, TEST_SAVE + ".bak", TEST_SAVE + ".tmp"]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
	var dir: DirAccess = DirAccess.open(TEST_CACHE)
	if dir != null:
		for f: String in dir.get_files():
			DirAccess.remove_absolute(TEST_CACHE.path_join(f))


func _test_quests_screen() -> void:
	_reset(100, 10)
	TranslationServer.set_locale("tr")
	var d: String = "2026-12-06"
	_sm.call("set_value", DailyQuestsScript.SAVE_KEY, {
		"date": d,
		"quests": [
			{"id": "solve_2", "tier": 0, "cat": "levels", "target": 2, "progress": 2, "reward": 15, "claimed": false},
			{"id": "hintless_1", "tier": 1, "cat": "perfect", "target": 1, "progress": 1, "reward": 25, "claimed": false},
			{"id": "solve_5", "tier": 2, "cat": "pajama", "target": 5, "progress": 5, "reward": 40, "claimed": false},
		],
		"bonus_claimed": false,
		"hintless_streak": 0,
	})
	var screen: QuestsScreenScript = QuestsScreenScript.new()
	screen.date_override = d
	root.add_child(screen)
	await process_frame

	_check(screen.claim_buttons.size() == 3, "QuestsScreen builds 3 quest cards")
	var b1: Button = screen.claim_buttons["solve_2"] as Button
	_check(not b1.disabled and not screen.bonus_button.disabled, "Completed quest and All-3 bonus buttons enabled")
	b1.pressed.emit()
	await process_frame
	_check(int(_gs.get("fish")) == 115, "Claiming Easy quest adds 15 fish")
	screen.bonus_button.pressed.emit()
	await process_frame
	_check(int(_gs.get("fish")) == 165 and screen.bonus_button.disabled, "Claiming All-3 bonus adds 50 fish")

	root.remove_child(screen)
	screen.free()


func _test_pajama_screen() -> void:
	_reset(100, 10)
	var screen: PajamaScreenScript = PajamaScreenScript.new()
	screen.week_override = "2026-12-07"
	root.add_child(screen)
	await process_frame

	_check(screen.stage_buttons.size() == 7, "PajamaScreen displays all 7 stages")
	screen.select_stage(2)
	_check(screen.selected_stage == 2, "select_stage updates selected stage")
	root.remove_child(screen)
	screen.free()


func _test_zen_screen() -> void:
	_reset(100, 10)
	var screen: ZenScreenScript = ZenScreenScript.new()
	root.add_child(screen)
	await process_frame
	_check(screen.locked_card.visible and not screen.play_button.visible, "ZenScreen locked at level 10")

	_gs.set("current_level", 31)
	screen.refresh()
	await process_frame
	_check(not screen.locked_card.visible and screen.play_button.visible, "ZenScreen unlocked at level 31")
	screen.select_size(Vector2i(8, 9))
	screen.step_tier(2)
	screen.toggle_kind("box")
	screen.select_shape("star")
	_check(int(screen.config["width"]) == 8 and int(screen.config["height"]) == 9, "ZenScreen updates size")
	_check(int(screen.config["tier"]) == 5, "ZenScreen updates tier")
	_check((screen.config["kinds"] as Array).has("box") and str(screen.config["shape"]) == "star",
		"ZenScreen updates kinds and shape")

	root.remove_child(screen)
	screen.free()


func _test_main_menu_activity_strip() -> void:
	_reset(100, 1)
	var menu_script: GDScript = load(MAIN_MENU_PATH) as GDScript
	var menu: Control = menu_script.new() as Control
	root.add_child(menu)
	await process_frame

	var q_btn: Button = menu.get("quests_button") as Button
	var p_btn: Button = menu.get("pajama_button") as Button
	var z_btn: Button = menu.get("zen_button") as Button
	_check(q_btn != null and p_btn != null and z_btn != null, "MainMenu builds Quests, Pajama and Zen buttons")
	_check(p_btn.text.contains("0/7"), "Pajama button shows 0/7 progress (%s)" % p_btn.text)

	root.remove_child(menu)
	menu.free()
	await process_frame
	var t0: int = Time.get_ticks_msec()
	while not LevelRepository._prebuilding.is_empty() and Time.get_ticks_msec() - t0 < 30000:
		await process_frame


func _test_game_screen_pajama_and_zen() -> void:
	# 1) Pajama Party stage 0 on GameScreen.
	_reset(100, 5)
	_gs.set("pajama_stage", 0)
	var game_script: GDScript = load(GAME_SCREEN_PATH) as GDScript
	var screen: Control = game_script.new() as Control
	root.add_child(screen)
	await process_frame

	_check(bool(screen.call("is_pajama")), "GameScreen enters Pajama mode")
	_check(int(_gs.get("pajama_stage")) == -1, "GameState.pajama_stage cleared on entry")
	_check(not (screen.get("debug_complete_button") as Button).visible, "Debug button hidden in Pajama mode")

	screen.call("_on_level_solved")
	_check(int(_gs.get("fish")) == 120 and PajamaPartyScript.is_stage_completed(0),
		"Solving Pajama stage 0 pays 20 fish and marks stage done")
	_check(int(_gs.get("current_level")) == 5, "Pajama solve leaves journey current_level untouched")
	screen.queue_free()
	await process_frame

	# 2) Zen Mode on GameScreen: leaves fish, current_level, and board_in_progress untouched!
	_reset(100, 31)
	_gs.set("zen_config", {"width": 6, "height": 6, "tier": 2, "kinds": [], "shape": ""})
	var z_screen: Control = game_script.new() as Control
	root.add_child(z_screen)
	await process_frame

	_check(bool(z_screen.call("is_zen")), "GameScreen enters Zen mode")
	_check((_gs.get("zen_config") as Dictionary).is_empty(), "GameState.zen_config cleared on entry")
	z_screen.call("_on_level_solved")
	_check(int(_gs.get("fish")) == 100 and int(_gs.get("current_level")) == 31,
		"Zen solve does not alter fish or current_level")
	_check(ZenModeScript.solved_count() == 1, "Zen solve increments symbolic solved count")
	z_screen.call("_show_complete_overlay")
	var ov: Control = z_screen.get("complete_overlay") as Control
	_check(ov != null and ov.visible, "Zen completion overlay opens cleanly")

	z_screen.queue_free()
	await process_frame


func _check(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		print("FAIL: " + label)
