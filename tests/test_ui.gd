extends SceneTree
## Headless UI tests for Day 4 controls: SleepProgress, ConfirmPopup,
## and LevelCompleteOverlay.
## Run: godot --headless --path . --script res://tests/test_ui.gd

const SleepProgressScript = preload("res://scripts/ui/sleep_progress.gd")
const ConfirmPopupScript = preload("res://scripts/ui/confirm_popup.gd")
const LevelCompleteOverlayScript = preload("res://scripts/ui/level_complete_overlay.gd")

const VIEWPORT_SIZE: Vector2 = Vector2(720.0, 1280.0)

var _passed: int = 0
var _failed: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await _test_sleep_progress()
	await _test_confirm_popup()
	await _test_level_complete_overlay()
	_test_strings_csv_keys()

	print("UI tests finished: %d passed, %d failed" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _test_sleep_progress() -> void:
	var sp: SleepProgressScript = SleepProgressScript.new()
	root.add_child(sp)
	sp.size = VIEWPORT_SIZE
	await process_frame

	_check(sp.is_inside_tree(), "SleepProgress added to root")
	_check(sp.size.is_equal_approx(VIEWPORT_SIZE), "SleepProgress accepts 720x1280 size")
	_check(sp.custom_minimum_size.y >= 36.0, "SleepProgress min height >= 36 px")
	_check(sp.progress_label != null, "SleepProgress creates progress_label")

	sp.set_progress(3, 7)
	_check(
		sp.sleeping_count == 3 and sp.total_count == 7,
		"set_progress(3, 7) stores sleeping=3, total=7"
	)
	_check(
		is_equal_approx(sp.progress_ratio, 3.0 / 7.0),
		"set_progress(3, 7) computes ratio 3/7"
	)
	_check(
		sp.progress_label != null and sp.progress_label.text.contains("3 / 7"),
		"set_progress(3, 7) shows '3 / 7' in label (got '%s')" % (sp.progress_label.text if sp.progress_label != null else "")
	)

	# Clamping above total.
	sp.set_progress(15, 7)
	_check(
		sp.sleeping_count == 7 and sp.total_count == 7 and is_equal_approx(sp.progress_ratio, 1.0),
		"set_progress(15, 7) clamps sleeping to total (7)"
	)
	_check(
		sp.progress_label != null and sp.progress_label.text.contains("7 / 7"),
		"set_progress(15, 7) shows clamped '7 / 7'"
	)

	# Clamping below zero.
	sp.set_progress(-4, 7)
	_check(
		sp.sleeping_count == 0 and sp.total_count == 7 and is_equal_approx(sp.progress_ratio, 0.0),
		"set_progress(-4, 7) clamps sleeping to 0"
	)
	_check(
		sp.progress_label != null and sp.progress_label.text.contains("0 / 7"),
		"set_progress(-4, 7) shows clamped '0 / 7'"
	)

	# Zero and negative total edge cases.
	sp.set_progress(5, 0)
	_check(
		sp.sleeping_count == 0 and sp.total_count == 0 and is_equal_approx(sp.progress_ratio, 0.0),
		"set_progress(5, 0) clamps safely without divide-by-zero"
	)
	_check(
		sp.progress_label != null and sp.progress_label.text.contains("0 / 0"),
		"set_progress(5, 0) shows '0 / 0'"
	)

	sp.set_progress(2, -3)
	_check(
		sp.sleeping_count == 0 and sp.total_count == 0 and is_equal_approx(sp.progress_ratio, 0.0),
		"set_progress(2, -3) clamps negative total to 0"
	)

	# Translation and day/night theme refresh safety.
	sp.set_progress(2, 5)
	sp.notification(Node.NOTIFICATION_TRANSLATION_CHANGED)
	_check(
		sp.progress_label != null and sp.progress_label.text.contains("2 / 5"),
		"SleepProgress preserves formatted text on NOTIFICATION_TRANSLATION_CHANGED"
	)
	_toggle_night_mode_smoke()

	root.remove_child(sp)
	sp.free()


func _test_confirm_popup() -> void:
	var popup: ConfirmPopupScript = ConfirmPopupScript.new()
	root.add_child(popup)
	popup.size = VIEWPORT_SIZE
	await process_frame

	_check(popup.is_inside_tree(), "ConfirmPopup added to root")
	_check(popup.size.is_equal_approx(VIEWPORT_SIZE), "ConfirmPopup accepts 720x1280 size")
	_check(not popup.visible, "ConfirmPopup starts hidden")
	_check(popup.yes_button != null and popup.no_button != null, "ConfirmPopup has yes/no Button nodes")

	var confirmed_count: Array[int] = [0]
	var cancelled_count: Array[int] = [0]
	popup.confirmed.connect(func() -> void: confirmed_count[0] += 1)
	popup.cancelled.connect(func() -> void: cancelled_count[0] += 1)

	# Open and close cleanly without emitting signals.
	popup.open("Remove all blankets?", "Yes", "No")
	await process_frame
	_check(popup.visible, "ConfirmPopup.open() makes popup visible")
	_check(popup.message_label.text == "Remove all blankets?", "ConfirmPopup displays message text")
	_check(popup.yes_button.text == "Yes" and popup.no_button.text == "No", "ConfirmPopup displays button texts")
	_check(
		popup.yes_button.size.y >= 96.0 and popup.no_button.size.y >= 96.0,
		"ConfirmPopup buttons are >= 96 px high (yes=%.1f, no=%.1f)" % [popup.yes_button.size.y, popup.no_button.size.y]
	)
	var card_mid_y: float = popup.card.global_position.y + popup.card.size.y * 0.5
	_check(
		popup.yes_button.global_position.y >= card_mid_y and popup.no_button.global_position.y >= card_mid_y,
		"ConfirmPopup buttons sit in the bottom half of the card"
	)

	popup.close()
	_check(not popup.visible, "ConfirmPopup.close() hides popup")
	_check(confirmed_count[0] == 0 and cancelled_count[0] == 0, "ConfirmPopup.close() does not emit signals")

	# Pressing Yes emits confirmed and closes.
	popup.open("RESTART_CONFIRM", "YES", "NO")
	await process_frame
	popup.yes_button.pressed.emit()
	_check(confirmed_count[0] == 1 and cancelled_count[0] == 0, "Yes button press emits confirmed")
	_check(not popup.visible, "ConfirmPopup closes after Yes press")

	# Pressing No emits cancelled and closes.
	popup.open("RESTART_CONFIRM", "YES", "NO")
	await process_frame
	popup.no_button.pressed.emit()
	_check(cancelled_count[0] == 1 and confirmed_count[0] == 1, "No button press emits cancelled")
	_check(not popup.visible, "ConfirmPopup closes after No press")

	# Tapping the dimmed backdrop emits cancelled and closes.
	popup.open("RESTART_CONFIRM", "YES", "NO")
	await process_frame
	var bg_touch: InputEventScreenTouch = InputEventScreenTouch.new()
	bg_touch.index = 0
	bg_touch.pressed = true
	bg_touch.position = Vector2(12.0, 12.0)
	popup.backdrop.gui_input.emit(bg_touch)
	_check(cancelled_count[0] == 2, "Tapping backdrop emits cancelled")
	_check(not popup.visible, "ConfirmPopup closes after backdrop tap")

	# Direct tap outside card on popup cancels; tap inside card does not.
	popup.open("RESTART_CONFIRM", "YES", "NO")
	await process_frame
	var inside_touch: InputEventScreenTouch = InputEventScreenTouch.new()
	inside_touch.index = 0
	inside_touch.pressed = true
	inside_touch.position = popup.card.get_global_rect().get_center()
	popup._gui_input(inside_touch)
	_check(cancelled_count[0] == 2 and popup.visible, "Tapping inside card does not cancel")

	var outside_touch: InputEventScreenTouch = InputEventScreenTouch.new()
	outside_touch.index = 0
	outside_touch.pressed = true
	outside_touch.position = Vector2(12.0, 12.0)
	popup._gui_input(outside_touch)
	_check(cancelled_count[0] == 3 and not popup.visible, "Tapping outside card on popup cancels")

	# Android back notification cancels and closes.
	popup.open("RESTART_CONFIRM", "YES", "NO")
	await process_frame
	_toggle_night_mode_smoke()
	popup.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	_check(cancelled_count[0] == 4 and not popup.visible, "Android back (NOTIFICATION_WM_GO_BACK_REQUEST) emits cancelled")

	root.remove_child(popup)
	popup.free()


func _test_level_complete_overlay() -> void:
	var overlay: LevelCompleteOverlayScript = LevelCompleteOverlayScript.new()
	root.add_child(overlay)
	overlay.size = VIEWPORT_SIZE
	await process_frame

	_check(overlay.is_inside_tree(), "LevelCompleteOverlay added to root")
	_check(overlay.size.is_equal_approx(VIEWPORT_SIZE), "LevelCompleteOverlay accepts 720x1280 size")
	_check(not overlay.visible, "LevelCompleteOverlay starts hidden")
	_check(overlay.next_button != null and overlay.menu_button != null, "LevelCompleteOverlay has next/menu Button nodes")

	var next_count: Array[int] = [0]
	var menu_count: Array[int] = [0]
	overlay.next_pressed.connect(func() -> void: next_count[0] += 1)
	overlay.menu_pressed.connect(func() -> void: menu_count[0] += 1)

	overlay.open(4, "Level 4  ·  Catnap")
	await process_frame
	_check(overlay.visible, "LevelCompleteOverlay.open() shows overlay")
	_check(
		overlay.headline_label != null and overlay.headline_label.text == tr("RESULT_ALL_ASLEEP"),
		"LevelCompleteOverlay headline uses tr('RESULT_ALL_ASLEEP')"
	)
	_check(
		overlay.level_title_label != null and overlay.level_title_label.text.contains("4"),
		"LevelCompleteOverlay displays level title line"
	)
	_check(
		overlay.next_button.text == tr("NEXT_LEVEL") and overlay.menu_button.text == tr("MAIN_MENU"),
		"LevelCompleteOverlay buttons use tr('NEXT_LEVEL') and tr('MAIN_MENU')"
	)
	_check(
		overlay.next_button.size.y >= 96.0 and overlay.menu_button.size.y >= 96.0,
		"LevelCompleteOverlay buttons are >= 96 px high (next=%.1f, menu=%.1f)" % [overlay.next_button.size.y, overlay.menu_button.size.y]
	)
	_check(
		overlay.next_button.size.y >= overlay.menu_button.size.y and overlay.next_button.size.x >= overlay.menu_button.size.x,
		"LevelCompleteOverlay NEXT button is bigger than MENU button"
	)

	overlay.next_button.pressed.emit()
	_check(next_count[0] == 1 and menu_count[0] == 0, "NEXT button press emits next_pressed")

	overlay.menu_button.pressed.emit()
	_check(menu_count[0] == 1 and next_count[0] == 1, "MENU button press emits menu_pressed")

	overlay.notification(Node.NOTIFICATION_TRANSLATION_CHANGED)
	_check(
		overlay.headline_label.text == tr("RESULT_ALL_ASLEEP"),
		"LevelCompleteOverlay re-translates on NOTIFICATION_TRANSLATION_CHANGED"
	)
	_toggle_night_mode_smoke()

	overlay.close()
	_check(not overlay.visible, "LevelCompleteOverlay.close() hides overlay")

	root.remove_child(overlay)
	overlay.free()


func _test_strings_csv_keys() -> void:
	var file: FileAccess = FileAccess.open("res://localization/strings.csv", FileAccess.READ)
	_check(file != null, "localization/strings.csv can be read")
	if file == null:
		return
	var text: String = file.get_as_text()
	file.close()

	var required_lines: Array[String] = [
		"NEXT_LEVEL,Next level,Sonraki bölüm",
		"MAIN_MENU,Menu,Menü",
		"YES,Yes,Evet",
		"NO,No,Hayır",
		"SLEEPING_PROGRESS,%d / %d asleep,%d / %d uyuyor",
	]
	for line: String in required_lines:
		_check(text.contains(line), "strings.csv contains '%s'" % line)


func _toggle_night_mode_smoke() -> void:
	var palette_node: Node = root.get_node_or_null("Palette")
	if palette_node == null or not palette_node.has_method("set_night_mode"):
		return
	var original_mode: Variant = palette_node.get("night_mode")
	palette_node.call("set_night_mode", 1)
	palette_node.call("set_night_mode", 2)
	if original_mode is int:
		palette_node.call("set_night_mode", int(original_mode))


func _check(condition: bool, label: String) -> void:
	if condition:
		_passed += 1
		print("PASS: %s" % label)
	else:
		_failed += 1
		print("FAIL: %s" % label)
