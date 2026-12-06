extends SceneTree
## Day 23 screen integration tests: SettingsScreen (standalone + live modal overlay),
## live TR <-> EN switching, Night Theme & Warm Night, Bedtime Reminder, Accessibility
## toggles (Large Text, High Contrast Grid, Reduce Motion, Left-Handed, Dyslexia Font,
## Screen Reader), Puzzle Assists, and live wiring into MainMenu & GameScreen.
## Uses a temp save path and restores all globals on exit.
## Run: godot --headless --path . --script res://tests/test_day23_screens.gd

const SettingsScreenScript = preload("res://scripts/ui/settings_screen.gd")
const AppSettingsScript = preload("res://scripts/core/app_settings.gd")

const TEST_SAVE: String = "user://test_day23_screens_save.json"
const MENU_SCENE: String = "res://scenes/main_menu.tscn"
const GAME_SCENE: String = "res://scenes/game.tscn"
const SETTINGS_SCENE: String = "res://scenes/settings.tscn"
const VIEW_SIZE: Vector2 = Vector2(720.0, 1280.0)

var _passed: int = 0
var _failed: int = 0
var _sm: Node
var _gs: Node
var _pal: Node
var _router: Node
var _audio: Node
var _old_path: String = ""
var _old_level: int = 1
var _old_fish: int = 100
var _old_night: int = 0
var _old_warm: bool = true
var _old_hour: int = -1
var _old_locale: String = "en"
var _old_transitioning: bool = false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_sm = root.get_node_or_null(^"SaveManager")
	_gs = root.get_node_or_null(^"GameState")
	_pal = root.get_node_or_null(^"Palette")
	_router = root.get_node_or_null(^"Router")
	_audio = root.get_node_or_null(^"Audio")
	_check(_sm != null and _gs != null and _pal != null and _router != null, "autoloads present")
	if _sm == null or _gs == null or _pal == null or _router == null:
		_finish()
		return

	_old_path = str(_sm.get("save_path"))
	_old_level = int(_gs.get("current_level"))
	_old_fish = int(_gs.get("fish"))
	_old_night = int(_pal.get("night_mode"))
	_old_warm = bool(_pal.get("warm_night"))
	_old_hour = int(_pal.get("hour_override"))
	_old_locale = TranslationServer.get_locale()
	_old_transitioning = bool(_router.get("_transitioning"))

	_delete_test_files()
	_sm.set("save_path", TEST_SAVE)
	_router.set("_transitioning", true)
	_reset_save()

	await _test_settings_standalone()
	await _test_main_menu_live_settings()
	await _test_game_screen_live_settings()

	# Restore globals cleanly.
	var timer: Timer = _sm.get("_debounce_timer") as Timer
	if timer != null:
		timer.stop()
	_router.set("_transitioning", _old_transitioning)
	_gs.set("current_level", _old_level)
	_gs.set("fish", _old_fish)
	_gs.set("daily_date", "")
	_gs.set("routine_active", false)
	_gs.set("pajama_stage", -1)
	_gs.set("zen_config", {})
	_pal.set("hour_override", _old_hour)
	_pal.set("warm_night", _old_warm)
	_pal.call("set_night_mode", _old_night)
	TranslationServer.set_locale(_old_locale)
	_sm.set("save_path", _old_path)
	_sm.call("load_data")
	if _audio != null and _audio.has_method("apply_settings"):
		_audio.call("apply_settings")
	_delete_test_files()
	_check(str(_sm.get("save_path")) == _old_path, "save_path restored")
	_check(not FileAccess.file_exists(TEST_SAVE), "temp save deleted")
	_finish()


func _reset_save() -> void:
	_sm.call("save_data", {})
	_sm.call("load_data")
	_gs.set("current_level", 4)
	_gs.set("fish", 1240)
	_gs.set("daily_date", "")
	_gs.set("routine_active", false)
	_gs.set("pajama_stage", -1)
	_gs.set("zen_config", {})
	_pal.set("hour_override", 14)
	AppSettingsScript.reset_to_defaults()
	AppSettingsScript.set_language("en")


func _make_holder() -> Control:
	var h: Control = Control.new()
	h.size = VIEW_SIZE
	root.add_child(h)
	return h


func _drop(h: Control) -> void:
	if h != null:
		root.remove_child(h)
		h.free()
	await process_frame


func _test_settings_standalone() -> void:
	_reset_save()
	var packed: PackedScene = load(SETTINGS_SCENE) as PackedScene
	_check(packed != null, "scenes/settings.tscn loads")
	var holder: Control = _make_holder()
	var scr: SettingsScreenScript = packed.instantiate() as SettingsScreenScript
	holder.add_child(scr)
	await process_frame
	await process_frame

	_check(scr.visible and scr.is_open(), "standalone SettingsScreen starts open")
	_check(scr.title_label.text == "Settings" and scr.back_button.text == "Back",
		"EN title and Back (%s / %s)" % [scr.title_label.text, scr.back_button.text])

	# Instant language switch EN -> TR -> EN
	scr.lang_tr_button.pressed.emit()
	await process_frame
	_check(scr.title_label.text == "Ayarlar" and scr.back_button.text == "Geri",
		"TR live switch updates title/Back (%s / %s)" % [scr.title_label.text, scr.back_button.text])
	_check(scr.haptics_toggle.text == "Açık", "TR toggle reads Açık (%s)" % scr.haptics_toggle.text)

	# Audio sliders
	scr.music_slider.value = 0.25
	scr.sfx_slider.value = 0.50
	scr.ambient_slider.value = 0.0
	_check(is_equal_approx(AppSettingsScript.music_volume(), 0.25) and scr.music_value_label.text == "25%",
		"music slider updates setting & readout")
	_check(is_equal_approx(AppSettingsScript.sfx_volume(), 0.50) and scr.sfx_value_label.text == "50%",
		"sfx slider updates setting & readout")
	_check(is_equal_approx(AppSettingsScript.ambient_volume(), 0.0) and scr.ambient_value_label.text == "0%",
		"ambient slider updates setting & readout")

	# Night theme 3-way
	scr.night_buttons[1].pressed.emit()
	_check(AppSettingsScript.night_mode() == 1 and bool(_pal.call("is_night")), "Night On button flips Palette live")
	scr.night_buttons[2].pressed.emit()
	_check(AppSettingsScript.night_mode() == 2 and not bool(_pal.call("is_night")), "Night Off button flips Palette live")

	# Bedtime reminder toggle & hour stepper
	_check(not scr.bedtime_hour_row.visible, "bedtime hour stepper hidden while reminder off")
	scr.bedtime_toggle.pressed.emit()
	_check(AppSettingsScript.is_bedtime_reminder() and scr.bedtime_hour_row.visible,
		"bedtime toggle reveals hour stepper")
	scr.bedtime_plus_button.pressed.emit()
	_check(AppSettingsScript.bedtime_hour() == 23 and scr.bedtime_hour_label.text == "23:00",
		"bedtime + button advances to 23:00")

	# Accessibility toggles
	scr.large_text_toggle.pressed.emit()
	scr.high_contrast_toggle.pressed.emit()
	scr.dyslexia_toggle.pressed.emit()
	scr.screen_reader_toggle.pressed.emit()
	scr.show_mistakes_toggle.pressed.emit()
	scr.sure_glow_toggle.pressed.emit()
	_check(AppSettingsScript.is_large_text() and AppSettingsScript.is_high_contrast_grid() \
			and AppSettingsScript.is_dyslexia_font() and AppSettingsScript.is_screen_reader() \
			and AppSettingsScript.is_show_mistakes() and AppSettingsScript.is_sure_glow(),
		"all accessibility & assist toggles persist live")

	# Reset to defaults button
	scr.reset_button.pressed.emit()
	await process_frame
	_check(not AppSettingsScript.is_large_text() and not AppSettingsScript.is_high_contrast_grid() \
			and not AppSettingsScript.is_bedtime_reminder() and is_equal_approx(AppSettingsScript.music_volume(), 0.8),
		"Reset button restores factory defaults")

	# Switch back to EN cleanly
	scr.lang_en_button.pressed.emit()
	await process_frame
	_check(scr.title_label.text == "Settings", "switching back to EN updates title live")
	await _drop(holder)


func _test_main_menu_live_settings() -> void:
	_reset_save()
	var packed: PackedScene = load(MENU_SCENE) as PackedScene
	var holder: Control = _make_holder()
	var menu: Control = packed.instantiate() as Control
	holder.add_child(menu)
	await process_frame
	await process_frame

	var fish_lbl: Label = menu.get("fish_label") as Label
	_check(fish_lbl != null and fish_lbl.text == "1,240", "MainMenu EN fish formatted with comma (%s)" % fish_lbl.text)

	var overlay: SettingsScreenScript = menu.get("settings_overlay") as SettingsScreenScript
	_check(overlay != null and overlay.modal_mode and not overlay.is_open(), "MainMenu has hidden modal settings_overlay")

	var settings_btn: Button = menu.get("settings_button") as Button
	settings_btn.pressed.emit()
	await process_frame
	_check(overlay.is_open() and overlay.visible and menu.is_inside_tree(),
		"pressing Settings opens modal overlay without leaving MainMenu")
	_check(overlay.back_button.text == "Close", "modal overlay shows Close button")

	# Switch language to TR live while overlay is open
	overlay.lang_tr_button.pressed.emit()
	await process_frame
	var title_lbl: Label = menu.get("title_label") as Label
	_check(title_lbl.text == "Uykucu Kediler", "MainMenu title updates live to Turkish (%s)" % title_lbl.text)
	_check(fish_lbl.text == "1.240", "MainMenu TR fish formatted with dot (%s)" % fish_lbl.text)

	# Flip Left-Handed live
	var daily_col: Control = menu.get("daily_column") as Control
	var idx_before: int = daily_col.get_index()
	overlay.left_handed_toggle.pressed.emit()
	await process_frame
	_check(daily_col.get_index() != idx_before, "MainMenu mirrors bottom row live on left_handed toggle")

	# Flip Large Text live -> font grows, then reverts cleanly
	var base_title_fs: int = title_lbl.get_theme_font_size("font_size")
	overlay.large_text_toggle.pressed.emit()
	await process_frame
	_check(title_lbl.get_theme_font_size("font_size") > base_title_fs,
		"MainMenu Large Text grows title font (%d -> %d)" % [base_title_fs, title_lbl.get_theme_font_size("font_size")])
	overlay.large_text_toggle.pressed.emit()
	await process_frame
	_check(title_lbl.get_theme_font_size("font_size") == base_title_fs,
		"MainMenu Large Text off restores exact base font (%d)" % title_lbl.get_theme_font_size("font_size"))

	# Android back closes settings modal
	menu.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await process_frame
	_check(not overlay.is_open() and not overlay.visible, "Android back closes MainMenu settings overlay")

	await _drop(holder)


func _test_game_screen_live_settings() -> void:
	_reset_save()
	AppSettingsScript.set_language("tr")
	var packed: PackedScene = load(GAME_SCENE) as PackedScene
	var holder: Control = _make_holder()
	var game: Control = packed.instantiate() as Control
	holder.add_child(game)
	await process_frame
	await process_frame

	var s_btn: Button = game.get("settings_button") as Button
	var overlay: SettingsScreenScript = game.get("settings_overlay") as SettingsScreenScript
	var board_view: BoardView = game.get("board_view") as BoardView
	var undo_btn: Button = game.get("undo_button") as Button
	var hint_btn: Button = game.get("hint_button") as Button
	var reader_bar: Control = game.get("reader_bar") as Control
	var reader_lbl: Label = game.get("reader_label") as Label

	_check(s_btn != null and s_btn.visible and s_btn.text == "Ayarlar", "GameScreen TopBar has Settings button")
	_check(overlay != null and not overlay.is_open(), "GameScreen settings_overlay starts hidden")
	_check(not board_view.high_contrast_grid and not board_view.show_mistakes and not board_view.sure_glow,
		"GameScreen board starts with assists & high_contrast off")
	_check(undo_btn.get_index() == 0 and hint_btn.get_index() == 2, "GameScreen right-handed order [Undo, Restart, Hint]")
	_check(reader_bar != null and not reader_bar.visible, "ReaderBar hidden when screen_reader off")

	# Open settings mid-puzzle -> blocks input & pauses session clock
	s_btn.pressed.emit()
	await process_frame
	_check(overlay.is_open(), "GameScreen settings button opens live modal")
	_check(not bool(game.call("_session_should_run")), "session timer pauses while Settings is open")

	# Toggle High Contrast Grid, Show Mistakes, Sure Glow, Left-Handed, Screen Reader LIVE
	overlay.high_contrast_toggle.pressed.emit()
	overlay.show_mistakes_toggle.pressed.emit()
	overlay.sure_glow_toggle.pressed.emit()
	overlay.left_handed_toggle.pressed.emit()
	overlay.screen_reader_toggle.pressed.emit()
	await process_frame

	_check(board_view.high_contrast_grid, "BoardView.high_contrast_grid turns on live")
	_check(board_view.show_mistakes and board_view.sure_glow, "BoardView assists turn on live")
	_check(hint_btn.get_index() == 0 and undo_btn.get_index() == 2,
		"GameScreen left-handed mirrors bottom bar to [Hint, Restart, Undo]")
	_check(reader_bar.visible and not reader_lbl.text.is_empty() and board_view.focused_cell.x >= 0,
		"ReaderBar appears with focused cell narration (%s)" % reader_lbl.text)

	# Close modal -> session resumes, cursor traversal works
	overlay.back_button.pressed.emit()
	await process_frame
	_check(not overlay.is_open(), "Close button dismisses GameScreen settings overlay")
	_check(bool(game.call("_session_should_run")), "session timer resumes after closing Settings")

	var first_cell: Vector2i = board_view.focused_cell
	var moved_text: String = str(game.call("move_reader_focus", Vector2i(1, 0)))
	_check(board_view.focused_cell != first_cell or first_cell.x == (game.get("level") as LevelData).width - 1,
		"move_reader_focus advances cursor on board")
	_check(moved_text.contains("Satır") and moved_text.contains("sütun"),
		"move_reader_focus returns Turkish cell narration (%s)" % moved_text)

	await _drop(holder)


func _delete_test_files() -> void:
	for suffix: String in ["", ".tmp", ".bak"]:
		var p: String = TEST_SAVE + suffix
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))


func _check(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		print("FAIL: " + label)


func _finish() -> void:
	print("Day 23 screen tests finished: %d passed, %d failed" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)
