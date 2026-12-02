extends SceneTree
## Day 17: result card with fish reward, Perfect badge, custom headlines, top-right
## fish counter pill, flying fish animation, skip_animation, instant NEXT/MENU,
## reduce_motion, day/night themes, narrow-phone layout, and en/tr localization.
## Uses a temporary save path; never touches the player's save.
## Run: godot --headless --path . --script res://tests/test_result_card.gd

const OVERLAY_PATH: String = "res://scripts/ui/level_complete_overlay.gd"
const TEST_SAVE: String = "user://test_result_card_save.json"
const PORTRAIT_SIZE: Vector2 = Vector2(720.0, 1280.0)
const NARROW_SIZE: Vector2 = Vector2(360.0, 640.0)
const NIGHT_MODE_ON: int = 1
const NIGHT_MODE_OFF: int = 2

var _passed: int = 0
var _failed: int = 0
var _sm: Node = null
var _palette: Node = null
var _old_save_path: String = ""
var _old_locale: String = ""
var _old_night_mode: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_old_locale = TranslationServer.get_locale()
	_sm = root.get_node_or_null(^"SaveManager")
	_palette = root.get_node_or_null(^"Palette")
	if _palette != null:
		_old_night_mode = int(_palette.get("night_mode"))
		_palette.call("set_night_mode", NIGHT_MODE_OFF)
	if _sm != null:
		_old_save_path = str(_sm.get("save_path"))
		_cleanup_temp_save_files()
		_sm.set("save_path", TEST_SAVE)
		_sm.call("load_data")
		_sm.call("set_value", "settings.reduce_motion", false)

	var overlay_script: GDScript = load(OVERLAY_PATH) as GDScript
	_check(overlay_script != null, "loaded level_complete_overlay.gd at run time")
	if overlay_script == null:
		_teardown_and_quit()
		return

	var host: Control = Control.new()
	host.name = "ResultCardTestHost"
	host.size = PORTRAIT_SIZE
	root.add_child(host)

	# Never set size on full-rect controls before add_child.
	var overlay: Control = overlay_script.new() as Control
	overlay.name = "LevelCompleteOverlay"
	host.add_child(overlay)
	await process_frame
	await process_frame

	_check(
		overlay.size.is_equal_approx(PORTRAIT_SIZE),
		"full-rect overlay adopted host size %s (got %s)" % [str(PORTRAIT_SIZE), str(overlay.size)]
	)

	_test_strings()
	await _test_without_reward(overlay)
	await _test_granted_false(overlay)
	await _test_perfect_on_off(overlay)
	await _test_headlines_en_tr(overlay)
	await _test_animation_completion(overlay)
	await _test_skip_animation_and_tap(overlay)
	await _test_next_and_menu_during_animation(overlay)
	await _test_reduce_motion(overlay)
	await _test_day_night_and_narrow_layout(host, overlay)
	_test_outside_tree_safety(overlay_script)

	host.queue_free()
	await process_frame

	_teardown_and_quit()


func _teardown_and_quit() -> void:
	TranslationServer.set_locale(_old_locale)
	if _palette != null:
		_palette.call("set_night_mode", _old_night_mode)
	if _sm != null:
		var timer_var: Variant = _sm.get("_debounce_timer")
		if timer_var is Timer:
			(timer_var as Timer).stop()
		_sm.set("save_path", _old_save_path)
		_sm.call("load_data")
	_cleanup_temp_save_files()
	_check(not FileAccess.file_exists(TEST_SAVE), "temp save file cleaned up")

	print("Result card tests finished: %d passed, %d failed" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _cleanup_temp_save_files() -> void:
	for p: String in [TEST_SAVE, TEST_SAVE + ".bak", TEST_SAVE + ".tmp"]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))


func _set_reduce_motion(on: bool) -> void:
	if _sm != null:
		_sm.call("set_value", "settings.reduce_motion", on)


# ---------------------------------------------------------------------------
# Tests
# ---------------------------------------------------------------------------

func _test_strings() -> void:
	var expected_en: Dictionary = {
		"RESULT_PERFECT": "Perfect! Solved without hints.",
		"RESULT_PERFECT_BONUS": "+%d perfect",
		"RESULT_ROOM_ASLEEP": "%s is asleep!",
		"RESULT_FISH": "+%d",
	}
	var expected_tr: Dictionary = {
		"RESULT_PERFECT": "Mükemmel! İpucusuz çözdün.",
		"RESULT_PERFECT_BONUS": "+%d mükemmel",
		"RESULT_ROOM_ASLEEP": "%s uyudu!",
		"RESULT_FISH": "+%d",
	}
	for loc: String in ["en", "tr"]:
		TranslationServer.set_locale(loc)
		var table: Dictionary = expected_en if loc == "en" else expected_tr
		for k_var: Variant in table.keys():
			var key: String = str(k_var)
			var want: String = str(table[key])
			var got: String = tr(key)
			_check(got == want, "tr('%s') in %s == '%s' (got '%s')" % [key, loc, want, got])
	TranslationServer.set_locale("en")


func _test_without_reward(overlay: Control) -> void:
	TranslationServer.set_locale("en")
	_set_reduce_motion(false)
	overlay.call("set_headline", "")
	overlay.call("set_extra", PackedStringArray())
	overlay.call("set_reward", {})
	overlay.call("open", 3, "Level 3", 83000)
	await process_frame

	var r_row: Control = overlay.get("reward_row") as Control
	var p_label: Label = overlay.get("perfect_label") as Label
	var c_label: Label = overlay.get("fish_counter_label") as Label
	var h_label: Label = overlay.get("headline_label") as Label
	var t_label: Label = overlay.get("time_label") as Label
	var next_btn: Button = overlay.get("next_button") as Button
	var menu_btn: Button = overlay.get("menu_button") as Button

	_check(overlay.visible, "no reward: overlay opens visibly")
	_check(r_row == null, "no reward: reward_row is null")
	_check(p_label != null and not p_label.visible, "no reward: perfect_label is hidden")
	_check(c_label != null and not c_label.visible, "no reward: fish_counter_label is hidden")
	_check(int(overlay.call("flying_count")) == 0, "no reward: flying_count is 0")
	_check(h_label != null and h_label.text == tr("RESULT_ALL_ASLEEP"), "no reward: default headline shown")
	_check(t_label != null and t_label.visible and t_label.text.contains("1:23"), "no reward: time formatted as 1:23")
	_check(next_btn != null and next_btn.custom_minimum_size.y >= 112.0, "NEXT button height >= 112 px")
	_check(menu_btn != null and menu_btn.custom_minimum_size.y >= 96.0, "MENU button height >= 96 px")

	overlay.call("close")
	_check(not overlay.visible and not bool(overlay.call("is_animating")), "close() hides overlay and stops animations")


func _test_granted_false(overlay: Control) -> void:
	TranslationServer.set_locale("en")
	_set_reduce_motion(false)
	overlay.call("set_headline", "")
	overlay.call("set_reward", {
		"base": 10,
		"perfect": false,
		"bonus": 0,
		"total": 10,
		"tag": "",
		"granted": false,
		"fish_before": 140,
	})
	overlay.call("open", 4, "Level 4", 12000)
	await process_frame

	var r_row: Control = overlay.get("reward_row") as Control
	var p_label: Label = overlay.get("perfect_label") as Label
	var c_label: Label = overlay.get("fish_counter_label") as Label

	_check(r_row == null, "granted=false: reward_row is null")
	_check(p_label != null and not p_label.visible, "granted=false (non-perfect): perfect_label hidden")
	_check(c_label != null and c_label.visible and c_label.text == "140", "granted=false: counter shows current fish (140)")

	await create_timer(0.55).timeout
	_check(int(overlay.call("flying_count")) == 0, "granted=false: no fish fly")
	_check(c_label != null and c_label.text == "140", "granted=false: counter stays at 140 without counting")
	_check(not bool(overlay.call("is_animating")), "granted=false: animation idle after fade-in")

	overlay.call("close")


func _test_perfect_on_off(overlay: Control) -> void:
	TranslationServer.set_locale("en")
	_set_reduce_motion(false)

	# Perfect OFF
	overlay.call("set_reward", {
		"base": 10,
		"perfect": false,
		"bonus": 0,
		"total": 10,
		"tag": "",
		"granted": true,
		"fish_before": 100,
	})
	overlay.call("open", 5, "Level 5", 20000)
	await process_frame
	var r_row_off: Control = overlay.get("reward_row") as Control
	var p_label: Label = overlay.get("perfect_label") as Label
	var c_label: Label = overlay.get("fish_counter_label") as Label
	var bonus_chip: Control = overlay.get("_perfect_bonus_chip") as Control
	_check(r_row_off != null and r_row_off.visible, "perfect=false: reward_row is shown")
	_check(p_label != null and not p_label.visible, "perfect=false: perfect_label is hidden")
	_check(bonus_chip != null and not bonus_chip.visible, "perfect=false: bonus chip is hidden")
	overlay.call("skip_animation")
	_check(c_label != null and c_label.text == "110", "perfect=false: final counter is 110")
	overlay.call("close")
	_check(overlay.get("reward_row") == null, "after close(): reward_row is null")

	# Perfect ON
	overlay.call("set_reward", {
		"base": 10,
		"perfect": true,
		"bonus": 5,
		"total": 15,
		"tag": "",
		"granted": true,
		"fish_before": 100,
	})
	overlay.call("open", 6, "Level 6", 18000)
	await process_frame
	var r_row_on: Control = overlay.get("reward_row") as Control
	var bonus_label: Label = overlay.get("_perfect_bonus_label") as Label
	_check(r_row_on != null and r_row_on.visible, "perfect=true: reward_row is shown")
	_check(p_label != null and p_label.visible and p_label.text == tr("RESULT_PERFECT"), "perfect=true: perfect_label visible with RESULT_PERFECT")
	_check(bonus_chip != null and bonus_chip.visible, "perfect=true: bonus chip is visible")
	_check(bonus_label != null and bonus_label.text == "+5 perfect", "perfect=true: bonus chip text is '+5 perfect' (got '%s')" % (bonus_label.text if bonus_label != null else ""))
	overlay.call("skip_animation")
	_check(c_label != null and c_label.text == "115", "perfect=true: final counter is 115")
	overlay.call("close")


func _test_headlines_en_tr(overlay: Control) -> void:
	_set_reduce_motion(true)
	overlay.call("set_reward", {})
	var h_label: Label = overlay.get("headline_label") as Label

	# Default headline (en + tr)
	TranslationServer.set_locale("en")
	overlay.call("set_headline", "")
	overlay.call("open", 1, "Level 1", -1)
	_check(h_label != null and h_label.text == "Everyone's fast asleep!", "headline default (en): '%s'" % (h_label.text if h_label != null else ""))
	TranslationServer.set_locale("tr")
	overlay.notification(Node.NOTIFICATION_TRANSLATION_CHANGED)
	_check(h_label != null and h_label.text == "Hepsi mışıl mışıl uyuyor!", "headline default re-translates (tr): '%s'" % (h_label.text if h_label != null else ""))
	overlay.call("close")

	# BIG_BED_DONE (en + tr)
	TranslationServer.set_locale("en")
	overlay.call("set_headline", "BIG_BED_DONE")
	overlay.call("open", 10, "Level 10", -1)
	_check(h_label != null and h_label.text == tr("BIG_BED_DONE"), "headline BIG_BED_DONE (en): '%s'" % (h_label.text if h_label != null else ""))
	TranslationServer.set_locale("tr")
	overlay.notification(Node.NOTIFICATION_TRANSLATION_CHANGED)
	_check(h_label != null and h_label.text == tr("BIG_BED_DONE"), "headline BIG_BED_DONE (tr): '%s'" % (h_label.text if h_label != null else ""))
	overlay.call("close")

	# RESULT_ROOM_ASLEEP with room name (en + tr)
	TranslationServer.set_locale("en")
	overlay.call("set_headline", "RESULT_ROOM_ASLEEP", tr("ROOM_8"))
	overlay.call("open", 400, "Level 400", -1)
	_check(h_label != null and h_label.text == "Istanbul Balcony is asleep!", "headline RESULT_ROOM_ASLEEP (en): '%s'" % (h_label.text if h_label != null else ""))
	overlay.call("close")

	TranslationServer.set_locale("tr")
	overlay.call("set_headline", "RESULT_ROOM_ASLEEP", tr("ROOM_8"))
	overlay.call("open", 400, "Level 400", -1)
	_check(h_label != null and h_label.text == "İstanbul Balkonu uyudu!", "headline RESULT_ROOM_ASLEEP (tr): '%s'" % (h_label.text if h_label != null else ""))
	overlay.call("close")

	# Re-translation when key passed as arg (ROOM_1)
	TranslationServer.set_locale("en")
	overlay.call("set_headline", "RESULT_ROOM_ASLEEP", "ROOM_1")
	overlay.call("open", 50, "Level 50", -1)
	_check(h_label != null and h_label.text == "Living Room is asleep!", "headline RESULT_ROOM_ASLEEP key arg (en): '%s'" % (h_label.text if h_label != null else ""))
	TranslationServer.set_locale("tr")
	overlay.notification(Node.NOTIFICATION_TRANSLATION_CHANGED)
	_check(h_label != null and h_label.text == "Oturma Odası uyudu!", "headline RESULT_ROOM_ASLEEP key arg re-translates (tr): '%s'" % (h_label.text if h_label != null else ""))
	overlay.call("close")

	overlay.call("set_headline", "")
	TranslationServer.set_locale("en")
	_set_reduce_motion(false)


func _test_animation_completion(overlay: Control) -> void:
	TranslationServer.set_locale("en")
	_set_reduce_motion(false)
	overlay.call("set_headline", "BIG_BED_DONE")
	overlay.call("set_reward", {
		"base": 30,
		"perfect": true,
		"bonus": 5,
		"total": 35,
		"tag": "big_bed",
		"granted": true,
		"fish_before": 100,
	})
	overlay.call("open", 10, "Level 10", 62000)

	var c_label: Label = overlay.get("fish_counter_label") as Label
	var amt_label: Label = overlay.get("_reward_amount_label") as Label
	_check(bool(overlay.call("is_animating")), "animation: is_animating() true right after open")
	_check(c_label != null and c_label.text == "100", "animation: counter starts at fish_before (100)")
	_check(amt_label != null and amt_label.text == "+0", "animation: reward amount starts at +0")

	var max_flying: int = 0
	var saw_intermediate: bool = false
	var t0: int = Time.get_ticks_msec()
	while bool(overlay.call("is_animating")) and Time.get_ticks_msec() - t0 < 6000:
		await process_frame
		var fc: int = int(overlay.call("flying_count"))
		if fc > max_flying:
			max_flying = fc
		if c_label != null:
			var val: int = int(c_label.text)
			if val > 100 and val < 135:
				saw_intermediate = true

	_check(not bool(overlay.call("is_animating")), "animation: finishes cleanly within timeout")
	_check(max_flying >= 1 and max_flying <= 12, "animation: fish flew through the air (peak=%d)" % max_flying)
	_check(saw_intermediate, "animation: counter stepped through intermediate values before final")
	_check(int(overlay.call("flying_count")) == 0, "animation: 0 fish flying after completion")
	_check(amt_label != null and amt_label.text == "+30", "animation: reward amount ends at +30")
	_check(c_label != null and c_label.text == "135", "animation: counter ends at fish_before + total (135)")

	overlay.call("close")


func _test_skip_animation_and_tap(overlay: Control) -> void:
	TranslationServer.set_locale("en")
	_set_reduce_motion(false)
	var finale_reward: Dictionary = {
		"base": 150,
		"perfect": true,
		"bonus": 5,
		"total": 155,
		"tag": "finale",
		"granted": true,
		"fish_before": 200,
	}
	var c_label: Label = overlay.get("fish_counter_label") as Label
	var amt_label: Label = overlay.get("_reward_amount_label") as Label

	# 1) skip_animation() during fade-in / count phase
	overlay.call("set_reward", finale_reward)
	overlay.call("open", 50, "Level 50", 95000)
	await create_timer(0.15).timeout
	_check(bool(overlay.call("is_animating")), "skip early: animating before skip_animation()")
	overlay.call("skip_animation")
	_check(not bool(overlay.call("is_animating")), "skip early: is_animating() immediately false")
	_check(int(overlay.call("flying_count")) == 0, "skip early: flying_count() == 0")
	_check(is_equal_approx(overlay.modulate.a, 1.0), "skip early: modulate.a snapped to 1.0")
	_check(amt_label != null and amt_label.text == "+150", "skip early: amount snapped to +150")
	_check(c_label != null and c_label.text == "355", "skip early: counter snapped to 355")
	await create_timer(0.2).timeout
	_check(c_label != null and c_label.text == "355" and int(overlay.call("flying_count")) == 0, "skip early: no stray late callbacks")
	overlay.call("close")

	# 2) skip_animation() while fish are actively in flight (via backdrop tap)
	overlay.call("set_reward", finale_reward)
	overlay.call("open", 50, "Level 50", 95000)
	var t0: int = Time.get_ticks_msec()
	while int(overlay.call("flying_count")) == 0 and bool(overlay.call("is_animating")) and Time.get_ticks_msec() - t0 < 2500:
		await process_frame
	_check(int(overlay.call("flying_count")) > 0, "skip mid-flight: fish are airborne before tap")
	var backdrop: ColorRect = overlay.get("backdrop") as ColorRect
	var tap: InputEventScreenTouch = InputEventScreenTouch.new()
	tap.pressed = true
	tap.position = Vector2(20.0, 20.0)
	if backdrop != null:
		backdrop.gui_input.emit(tap)
	_check(not bool(overlay.call("is_animating")), "backdrop tap mid-flight: stops animation immediately")
	_check(int(overlay.call("flying_count")) == 0, "backdrop tap mid-flight: clears flying fish")
	_check(c_label != null and c_label.text == "355", "backdrop tap mid-flight: counter snapped to 355")
	overlay.call("close")

	# 3) card tap while animating also calls skip_animation()
	overlay.call("set_reward", finale_reward)
	overlay.call("open", 50, "Level 50", 95000)
	await create_timer(0.1).timeout
	_check(bool(overlay.call("is_animating")), "card tap: animating before tap")
	var card: PanelContainer = overlay.get("card") as PanelContainer
	if card != null:
		card.gui_input.emit(tap)
	_check(not bool(overlay.call("is_animating")), "card tap: stops animation immediately")
	_check(c_label != null and c_label.text == "355", "card tap: counter snapped to 355")
	overlay.call("close")


func _test_next_and_menu_during_animation(overlay: Control) -> void:
	TranslationServer.set_locale("en")
	_set_reduce_motion(false)
	var next_hits: Array[int] = [0]
	var menu_hits: Array[int] = [0]
	var on_next: Callable = func() -> void: next_hits[0] += 1
	var on_menu: Callable = func() -> void: menu_hits[0] += 1
	overlay.connect("next_pressed", on_next)
	overlay.connect("menu_pressed", on_menu)

	var reward: Dictionary = {
		"base": 10,
		"perfect": false,
		"bonus": 0,
		"total": 10,
		"tag": "",
		"granted": true,
		"fish_before": 50,
	}
	var c_label: Label = overlay.get("fish_counter_label") as Label
	var next_btn: Button = overlay.get("next_button") as Button
	var menu_btn: Button = overlay.get("menu_button") as Button

	# NEXT during animation emits immediately without waiting
	overlay.call("set_reward", reward)
	overlay.call("open", 7, "Level 7", 30000)
	_check(bool(overlay.call("is_animating")), "NEXT mid-anim: animating before press")
	next_btn.pressed.emit()
	_check(next_hits[0] == 1, "NEXT mid-anim: next_pressed emitted immediately")
	_check(not bool(overlay.call("is_animating")), "NEXT mid-anim: animation skipped at once")
	_check(int(overlay.call("flying_count")) == 0, "NEXT mid-anim: no flying fish left")
	_check(c_label != null and c_label.text == "60", "NEXT mid-anim: final counter (60) shown")
	overlay.call("close")

	# MENU during animation emits immediately without waiting
	overlay.call("set_reward", reward)
	overlay.call("open", 7, "Level 7", 30000)
	_check(bool(overlay.call("is_animating")), "MENU mid-anim: animating before press")
	menu_btn.pressed.emit()
	_check(menu_hits[0] == 1, "MENU mid-anim: menu_pressed emitted immediately")
	_check(not bool(overlay.call("is_animating")), "MENU mid-anim: animation skipped at once")
	_check(c_label != null and c_label.text == "60", "MENU mid-anim: final counter (60) shown")
	overlay.call("close")

	overlay.disconnect("next_pressed", on_next)
	overlay.disconnect("menu_pressed", on_menu)


func _test_reduce_motion(overlay: Control) -> void:
	TranslationServer.set_locale("en")
	_set_reduce_motion(true)
	overlay.call("set_reward", {
		"base": 30,
		"perfect": true,
		"bonus": 5,
		"total": 35,
		"tag": "big_bed",
		"granted": true,
		"fish_before": 120,
	})
	overlay.call("open", 20, "Level 20", 44000)

	var c_label: Label = overlay.get("fish_counter_label") as Label
	var amt_label: Label = overlay.get("_reward_amount_label") as Label
	var p_label: Label = overlay.get("perfect_label") as Label
	var r_row: Control = overlay.get("reward_row") as Control

	_check(not bool(overlay.call("is_animating")), "reduce_motion: not animating on open")
	_check(int(overlay.call("flying_count")) == 0, "reduce_motion: no flying fish")
	_check(is_equal_approx(overlay.modulate.a, 1.0), "reduce_motion: full opacity at once")
	_check(r_row != null and r_row.visible, "reduce_motion: reward_row visible")
	_check(p_label != null and p_label.visible, "reduce_motion: perfect_label visible")
	_check(amt_label != null and amt_label.text == "+30", "reduce_motion: base reward shown immediately (+30)")
	_check(c_label != null and c_label.text == "155", "reduce_motion: final counter shown immediately (155)")

	await create_timer(0.25).timeout
	_check(int(overlay.call("flying_count")) == 0 and c_label != null and c_label.text == "155", "reduce_motion: stays static with final numbers")

	overlay.call("close")
	_set_reduce_motion(false)


func _test_day_night_and_narrow_layout(host: Control, overlay: Control) -> void:
	_set_reduce_motion(true)
	var backdrop: ColorRect = overlay.get("backdrop") as ColorRect
	var card: PanelContainer = overlay.get("card") as PanelContainer
	var fly_layer: Control = overlay.get("_fly_layer") as Control

	_check(
		fly_layer != null and fly_layer.mouse_filter == Control.MOUSE_FILTER_IGNORE,
		"flying fish layer exists with mouse_filter IGNORE"
	)

	var day_backdrop: Color = Color.TRANSPARENT
	var night_backdrop: Color = Color.TRANSPARENT

	for night_on: bool in [false, true]:
		if _palette != null:
			_palette.call("set_night_mode", NIGHT_MODE_ON if night_on else NIGHT_MODE_OFF)
		for loc: String in ["en", "tr"]:
			TranslationServer.set_locale(loc)
			for sz: Vector2 in [PORTRAIT_SIZE, NARROW_SIZE]:
				host.size = sz
				overlay.call("set_headline", "RESULT_ROOM_ASLEEP", tr("ROOM_8"))
				overlay.call("set_extra", PackedStringArray(["REWARD_X3"]))
				overlay.call("set_reward", {
					"base": 150,
					"perfect": true,
					"bonus": 5,
					"total": 155,
					"tag": "finale",
					"granted": true,
					"fish_before": 980,
				})
				overlay.call("open", 400, "Level 400", 125000)
				await process_frame
				await process_frame
				if not night_on and loc == "en" and sz == PORTRAIT_SIZE and backdrop != null:
					day_backdrop = backdrop.color
				elif night_on and loc == "en" and sz == PORTRAIT_SIZE and backdrop != null:
					night_backdrop = backdrop.color
				var expected_w: float = clampf(sz.x - 64.0, 280.0, 600.0)
				_check(
					card != null and is_equal_approx(card.custom_minimum_size.x, expected_w) and card.size.x <= sz.x + 1.0,
					"layout %s/%s/%dx%d keeps card width rule (%.0f <= %.0f)" % [
						"night" if night_on else "day",
						loc,
						int(sz.x),
						int(sz.y),
						card.size.x if card != null else -1.0,
						sz.x,
					]
				)
				overlay.call("close")

	if _palette != null:
		_check(not day_backdrop.is_equal_approx(night_backdrop), "day and night apply distinct palette colors")
		_palette.call("set_night_mode", NIGHT_MODE_OFF)

	host.size = PORTRAIT_SIZE
	TranslationServer.set_locale("en")
	overlay.call("set_headline", "")
	overlay.call("set_extra", PackedStringArray())
	_set_reduce_motion(false)


func _test_outside_tree_safety(overlay_script: GDScript) -> void:
	var loose: Control = overlay_script.new() as Control
	loose.call("set_headline", "BIG_BED_DONE")
	loose.call("set_reward", {
		"base": 30,
		"perfect": true,
		"bonus": 5,
		"total": 35,
		"tag": "big_bed",
		"granted": true,
		"fish_before": 100,
	})
	loose.call("open", 10, "Level 10", 10000)
	var c_label: Label = loose.get("fish_counter_label") as Label
	_check(not bool(loose.call("is_animating")), "outside tree: no tweens started")
	_check(int(loose.call("flying_count")) == 0, "outside tree: flying_count == 0")
	_check(c_label != null and c_label.text == "135", "outside tree: final counter shown (135)")
	loose.call("skip_animation")
	loose.call("close")
	_check(loose.get("reward_row") == null, "outside tree: reward_row null after close")
	loose.free()


func _check(condition: bool, label: String) -> void:
	if condition:
		_passed += 1
	else:
		_failed += 1
		print("FAIL: " + label)
