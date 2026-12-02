extends SceneTree
## Day 19: GoodNightScene timeline / Skip / Android back / reduce_motion, and the main menu Bedtime Routine card.
## Uses a temporary save path (never the player's save), blocks Router scene changes and restores
## Palette.hour_override / night_mode, GameState and the locale at the end.
## Run: godot --headless --path . --script res://tests/test_good_night.gd

const TEST_SAVE: String = "user://test_good_night_save.json"
const SCENE_SCRIPT: String = "res://scripts/ui/good_night_scene.gd"
const ROUTINE_SCRIPT: String = "res://scripts/core/sleep_routine.gd"
const MENU_SCENE: String = "res://scenes/main_menu.tscn"

var _passed: int = 0
var _failed: int = 0
var _sm: Node
var _gs: Node
var _pal: Node
var _router: Node
var _routine: GDScript
var _old_path: String = ""
var _old_level: int = 1
var _old_night: int = 0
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
	_check(_sm != null and _gs != null and _pal != null and _router != null, "autoloads present")
	_routine = load(ROUTINE_SCRIPT) as GDScript
	_check(_routine != null, "SleepRoutine script loads")
	if _sm == null or _gs == null or _pal == null or _router == null or _routine == null:
		_finish()
		return
	_check("hour_override" in _pal and _pal.has_method("current_hour"), "Palette has hour_override / current_hour()")
	_check("routine_active" in _gs, "GameState has routine_active")

	_old_path = str(_sm.get("save_path"))
	_old_level = int(_gs.get("current_level"))
	_old_night = int(_pal.get("night_mode"))
	_old_hour = int(_pal.get("hour_override"))
	_old_locale = TranslationServer.get_locale()
	_old_transitioning = bool(_router.get("_transitioning"))

	_delete_test_files()
	_sm.set("save_path", TEST_SAVE)
	_sm.call("load_data")
	_router.set("_transitioning", true)   # blocks every Router.go_to: no scene changes in this test
	TranslationServer.set_locale("en")
	_pal.call("set_night_mode", 1)        # ON
	_pal.set("hour_override", 22)

	await _test_timeline()
	await _test_skip_and_back()
	await _test_reduce_motion()
	await _test_process_and_locale()
	await _test_menu_card()

	# Restore everything; the player's save is never written.
	_router.set("_transitioning", _old_transitioning)
	_gs.set("routine_active", false)
	_gs.set("current_level", _old_level)
	_pal.set("hour_override", _old_hour)
	_pal.call("set_night_mode", _old_night)
	TranslationServer.set_locale(_old_locale)
	_sm.set("save_path", _old_path)
	_sm.call("load_data")
	_delete_test_files()
	_check(int(_pal.get("hour_override")) == _old_hour, "Palette.hour_override restored")
	_check(str(_sm.get("save_path")) == _old_path, "save path restored")
	_check(not FileAccess.file_exists(TEST_SAVE), "temp save removed")
	_finish()


# --- GoodNightScene --------------------------------------------------------------------------

func _reset_save(reduce_motion: bool) -> void:
	_sm.call("save_data", {})
	_sm.call("load_data")
	_sm.call("set_value", "settings.reduce_motion", reduce_motion)
	_sm.call("set_value", "current_level", 3)
	_gs.set("current_level", 3)
	_gs.set("routine_active", false)


func _make_holder(sz: Vector2) -> Control:
	var holder: Control = Control.new()
	holder.name = "Holder"
	holder.size = sz
	root.add_child(holder)
	return holder


func _drop(holder: Control) -> void:
	if holder != null:
		root.remove_child(holder)
		holder.free()
	await process_frame


func _open_scene(holder: Control) -> Control:
	var script: GDScript = load(SCENE_SCRIPT) as GDScript
	_check(script != null, "good_night_scene.gd loads")
	if script == null:
		return null
	var scene: Control = script.new() as Control
	holder.add_child(scene)
	await process_frame
	return scene


func _counter(scene: Control) -> Array[int]:
	var count: Array[int] = [0]
	scene.connect("finished", func() -> void: count[0] += 1)
	return count


func _phase(scene: Control) -> String:
	return str(scene.call("phase_name"))


func _f(scene: Control, method: String) -> float:
	return float(scene.call(method))


func _test_timeline() -> void:
	_reset_save(false)
	var holder: Control = _make_holder(Vector2(720.0, 1280.0))
	var scene: Control = await _open_scene(holder)
	if scene == null:
		await _drop(holder)
		return
	_check(not scene.visible and not bool(scene.call("is_open")) and _phase(scene) == "closed", "closed before open()")
	var count: Array[int] = _counter(scene)
	scene.set_process(false)   # the test drives the clock with advance()
	scene.call("open", 2)
	scene.set_process(false)
	await process_frame
	_check(scene.visible and bool(scene.call("is_open")), "open() shows the scene")
	_check(scene.mouse_filter == Control.MOUSE_FILTER_STOP, "overlay stops input")
	_check(scene.size.is_equal_approx(Vector2(720.0, 1280.0)), "full rect (%s)" % str(scene.size))
	_check(_phase(scene) == "dim", "starts with the dim (%s)" % _phase(scene))
	_check(_f(scene, "dim_alpha") < 0.05, "dim starts transparent (no flash)")
	var skip: Button = scene.get("skip_button") as Button
	_check(skip != null and skip.visible and not skip.disabled and skip.text == "Skip", "Skip button visible from the start")
	_check(skip != null and skip.size.y >= 96.0, "Skip button >= 96 px (%.0f)" % (skip.size.y if skip else 0.0))
	_check(skip != null and Rect2(Vector2.ZERO, holder.size).encloses(skip.get_rect()), "Skip button inside 720x1280")
	_check(abs(_f(scene, "total_sec") - (6.2 + 30.0 + 3.0)) < 0.01, "total length 39.2 s")

	scene.call("advance", 1.2)
	_check(_phase(scene) == "lamp_off", "lamp goes out at 1.2 s (%s)" % _phase(scene))
	var lamp_mid: float = _f(scene, "lamp_alpha")
	_check(lamp_mid > 0.0 and lamp_mid < 1.0, "lamp dimming (%.2f)" % lamp_mid)
	scene.call("advance", 1.0)
	_check(_phase(scene) == "stars", "stars at 2.2 s (%s)" % _phase(scene))
	await process_frame
	scene.call("advance", 0.8)
	_check(_phase(scene) == "pamuk", "Pamuk yawns at 3.0 s (%s)" % _phase(scene))
	_check(_f(scene, "lamp_alpha") == 0.0, "lamp is out after 2.6 s")
	_check(_f(scene, "dim_alpha") > 0.9, "deep night dim reached")
	await process_frame
	scene.call("advance", 2.0)   # 5.0 s: curling up
	await process_frame
	scene.call("advance", 1.3)   # 6.3 s
	var label: Label = scene.get("breathe_label") as Label
	_check(_phase(scene) == "breathe_in" and int(scene.call("breath_cycle")) == 0, "breathing starts at 6.2 s (%s)" % _phase(scene))
	_check(label != null and label.visible and label.text == "Breathe in", "Breathe in text")
	_check(_f(scene, "circle_alpha") > 0.0, "breathing circle shows")
	var k1: float = _f(scene, "breath_amount")
	scene.call("advance", 2.0)
	var k2: float = _f(scene, "breath_amount")
	scene.call("advance", 1.8)   # 10.1 s: near the top
	var k3: float = _f(scene, "breath_amount")
	_check(k1 < k2 and k2 < k3 and k3 > 0.95, "circle grows for 4 s (%.2f < %.2f < %.2f)" % [k1, k2, k3])
	await process_frame
	scene.call("advance", 1.0)   # 11.1 s
	_check(_phase(scene) == "breathe_out" and label.text == "Breathe out", "Breathe out after 4 s (%s)" % _phase(scene))
	var k4: float = _f(scene, "breath_amount")
	scene.call("advance", 3.0)
	var k5: float = _f(scene, "breath_amount")
	_check(k4 > k5 and k5 > 0.0, "circle shrinks for 6 s (%.2f > %.2f)" % [k4, k5])
	scene.call("advance", 2.5)   # 16.6 s
	_check(_phase(scene) == "breathe_in" and int(scene.call("breath_cycle")) == 1, "second breath (%s)" % _phase(scene))
	scene.call("advance", 10.0)  # 26.6 s
	_check(int(scene.call("breath_cycle")) == 2, "third breath")
	_check(skip.visible and not skip.disabled, "Skip still visible while breathing")
	scene.call("advance", 9.8)   # 36.4 s
	var gn: Label = scene.get("good_night_label") as Label
	_check(_phase(scene) == "good_night", "good-night line after 3 breaths (%s)" % _phase(scene))
	_check(gn != null and gn.visible and gn.text == "Good night. See you tomorrow.", "good-night text")
	_check(not label.visible, "breathing text hidden on the good-night line")
	_check(skip.disabled, "Skip disabled on the good-night line")
	_check(count[0] == 0, "not finished yet")
	await process_frame
	scene.call("advance", 2.7)   # 39.1 s
	_check(count[0] == 0 and _phase(scene) == "good_night", "good-night line stays 3 s")
	scene.call("advance", 0.2)
	_check(count[0] == 1 and _phase(scene) == "done" and bool(scene.call("is_finished")), "finished emitted at 39.2 s")
	scene.call("advance", 5.0)
	scene.call("skip")
	_check(count[0] == 1, "finished emitted once")
	_check(not skip.visible, "Skip faded out")
	await process_frame

	scene.call("close")
	_check(not scene.visible and not bool(scene.call("is_open")) and _phase(scene) == "closed", "close() hides the scene")
	await _drop(holder)


func _test_skip_and_back() -> void:
	_reset_save(false)
	var holder: Control = _make_holder(Vector2(720.0, 1280.0))
	var scene: Control = await _open_scene(holder)
	if scene == null:
		await _drop(holder)
		return
	var count: Array[int] = _counter(scene)
	scene.call("open", 0)
	scene.set_process(false)
	scene.call("advance", 9.0)
	var skip: Button = scene.get("skip_button") as Button
	_check(_phase(scene) == "breathe_in", "breathing before Skip")
	skip.pressed.emit()
	_check(_phase(scene) == "good_night" and bool(scene.call("is_skipped")), "Skip jumps to the good-night line")
	_check(_f(scene, "lamp_alpha") == 0.0 and _f(scene, "dim_alpha") > 0.9, "skip keeps the night look")
	scene.call("advance", 2.9)
	_check(count[0] == 0, "good-night line still showing after Skip")
	scene.call("advance", 0.2)
	_check(count[0] == 1 and _phase(scene) == "done", "finished 3 s after Skip")
	skip.pressed.emit()
	scene.call("advance", 4.0)
	_check(count[0] == 1, "finished once after Skip")

	# Skip during the intro (lamp still on) jumps straight to the calm end state.
	count = _counter(scene)
	scene.call("open", 1)
	scene.set_process(false)
	scene.call("advance", 0.5)
	scene.call("skip")
	_check(_phase(scene) == "good_night" and _f(scene, "lamp_alpha") == 0.0 and _f(scene, "circle_alpha") == 0.0,
		"Skip in the intro: lamp out, no circle")
	await process_frame

	# Android back = Skip.
	scene.call("open", 1)
	scene.set_process(false)
	scene.call("advance", 3.0)
	scene.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	_check(_phase(scene) == "good_night", "Android back skips to the good-night line (%s)" % _phase(scene))
	scene.call("advance", 3.1)
	_check(_phase(scene) == "done", "done after back + 3 s")
	scene.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	_check(_phase(scene) == "done", "back after the end changes nothing")
	await _drop(holder)


func _test_reduce_motion() -> void:
	_reset_save(true)
	var holder: Control = _make_holder(Vector2(720.0, 1280.0))
	var scene: Control = await _open_scene(holder)
	if scene == null:
		await _drop(holder)
		return
	var count: Array[int] = _counter(scene)
	scene.call("open", 4)
	scene.set_process(false)
	_check(bool(scene.call("is_reduced_motion")), "reduce_motion read from the save")
	_check(_f(scene, "lamp_alpha") == 0.0, "reduce_motion: no lamp animation")
	_check(abs(_f(scene, "total_sec") - (1.0 + 30.0 + 3.0)) < 0.01, "reduce_motion total 34 s")
	scene.call("advance", 1.1)
	var label: Label = scene.get("breathe_label") as Label
	_check(_phase(scene) == "breathe_in" and label.visible and label.text == "Breathe in", "reduce_motion: Breathe in text")
	_check(_f(scene, "circle_alpha") == 0.0, "reduce_motion: no growing circle")
	_check(is_equal_approx(label.modulate.a, 1.0), "reduce_motion: text without fades")
	await process_frame
	scene.call("advance", 4.0)
	_check(_phase(scene) == "breathe_out" and label.text == "Breathe out", "reduce_motion: text alternates")
	_check(_f(scene, "circle_alpha") == 0.0, "reduce_motion: still no circle")
	scene.call("advance", 26.0)   # 31.1 s
	_check(_phase(scene) == "good_night" and _f(scene, "good_night_alpha") == 1.0, "reduce_motion: good-night line at once")
	scene.call("advance", 3.0)
	_check(count[0] == 1 and _phase(scene) == "done", "reduce_motion: finished once")
	await _drop(holder)


func _test_process_and_locale() -> void:
	_reset_save(false)
	var holder: Control = _make_holder(Vector2(720.0, 1280.0))
	var scene: Control = await _open_scene(holder)
	if scene == null:
		await _drop(holder)
		return
	TranslationServer.set_locale("tr")
	var count: Array[int] = _counter(scene)
	scene.call("open", 3)
	await process_frame
	var skip: Button = scene.get("skip_button") as Button
	var gn: Label = scene.get("good_night_label") as Label
	_check(skip.text == "Geç" and gn.text == "İyi geceler. Yarın görüşürüz.", "tr texts (%s / %s)" % [skip.text, gn.text])
	_check(scene.is_processing(), "the scene runs on _process while open")
	# Day theme behind the scene still draws (the scene is always a night).
	_pal.call("set_night_mode", 2)
	scene.set("time_scale", 400.0)
	var t0: int = Time.get_ticks_msec()
	while count[0] == 0 and Time.get_ticks_msec() - t0 < 8000:
		await process_frame
	_check(count[0] == 1 and _phase(scene) == "done", "_process reaches the end (fast forward)")
	_check(not scene.is_processing(), "processing stops after finished")
	_pal.call("set_night_mode", 1)
	TranslationServer.set_locale("en")
	await process_frame
	_check(skip.text == "Skip", "texts follow the locale back to en")
	await _drop(holder)


# --- Main menu card ----------------------------------------------------------------------------

func _open_menu(sz: Vector2) -> Control:
	var packed: PackedScene = load(MENU_SCENE) as PackedScene
	if packed == null:
		_check(false, "main_menu.tscn loads")
		return null
	var holder: Control = _make_holder(sz)
	var menu: Control = packed.instantiate() as Control
	holder.add_child(menu)
	await process_frame
	await process_frame
	return menu


func _close_menu(menu: Control) -> void:
	if menu == null:
		return
	var holder: Control = menu.get_parent() as Control
	await _drop(holder)


func _refresh(menu: Control) -> void:
	menu.call("_refresh_routine")
	await process_frame
	await process_frame


func _set_routine(st: Variant) -> void:
	_sm.call("set_value", "routine", st)


func _no_overlap(menu: Control, sz: Vector2, label: String) -> void:
	var names: Array[String] = ["TopBar", "TitleLabel", "RoomCard", "PlayButton", "TierChip", "BottomRow", "RoutineCard"]
	var rects: Array[Rect2] = []
	var bounds: Rect2 = Rect2(Vector2.ZERO, sz).grow(1.0)
	var ok_inside: bool = true
	for n: String in names:
		var c: Control = menu.find_child(n, true, false) as Control
		if c == null or not c.is_visible_in_tree():
			continue
		var r: Rect2 = c.get_global_rect()
		rects.append(r)
		if not bounds.encloses(r):
			ok_inside = false
			print("  %s outside %s: %s" % [n, str(sz), str(r)])
	_check(ok_inside, "%s: every menu element inside %dx%d" % [label, int(sz.x), int(sz.y)])
	var ok_apart: bool = true
	for i: int in range(rects.size()):
		for j: int in range(i + 1, rects.size()):
			if rects[i].grow(-1.0).intersects(rects[j].grow(-1.0)):
				ok_apart = false
				print("  overlap %s / %s" % [str(rects[i]), str(rects[j])])
	_check(ok_apart, "%s: no overlapping menu elements" % label)


func _test_menu_card() -> void:
	_reset_save(true)
	TranslationServer.set_locale("en")

	# 14:00 -> hidden.
	_pal.set("hour_override", 14)
	var menu: Control = await _open_menu(Vector2(720.0, 1280.0))
	if menu == null:
		return
	var card: Control = menu.get("routine_card") as Control
	_check(card != null, "menu has routine_card")
	if card == null:
		await _close_menu(menu)
		return
	_check(not card.visible and not bool(menu.get("routine_visible")), "routine card hidden at 14:00")
	var vignette: Control = menu.get("room_placeholder") as Control
	_check(vignette != null and vignette.custom_minimum_size.y == 220.0, "full vignette by day")
	_no_overlap(menu, Vector2(720.0, 1280.0), "14:00")

	# 22:00 -> shown with Start.
	_pal.set("hour_override", 22)
	await _refresh(menu)
	var title: Label = menu.get("routine_title_label") as Label
	var sub: Label = menu.get("routine_sub_label") as Label
	var btn: Button = menu.get("routine_button") as Button
	_check(card.visible and bool(menu.get("routine_visible")), "routine card shown at 22:00")
	_check(title.text == "Bedtime Routine" and sub.text == "3 gentle puzzles before sleep", "title and subtitle (%s / %s)" % [title.text, sub.text])
	_check(btn.visible and btn.text == "Start" and not btn.disabled, "Start button")
	_check(btn.size.y >= 96.0, "routine button >= 96 px (%.0f)" % btn.size.y)
	_check(vignette.custom_minimum_size.y < 220.0, "vignette shrinks a little in routine hours")
	var row: Control = menu.get("bottom_row") as Control
	var play: Control = menu.get("play_button") as Control
	_check(card.get_global_rect().position.y >= row.get_global_rect().end.y - 0.5, "card below the daily / album row")
	_check(card.get_global_rect().position.y > play.get_global_rect().end.y, "card below the play button")
	_no_overlap(menu, Vector2(720.0, 1280.0), "22:00")
	var moon: Control = menu.get("routine_moon") as Control
	_check(moon != null and moon.size.x >= 40.0, "drawn moon on the card")

	# Press -> GameState.routine_active (Router is blocked in this test).
	btn.pressed.emit()
	_check(bool(_gs.get("routine_active")), "pressing Start sets GameState.routine_active")
	_gs.set("routine_active", false)

	# A saved board of tonight's first puzzle -> Continue.
	_routine.call("save_board", {"level_id": "x", "blankets": []})
	await _refresh(menu)
	_check(btn.text == "Continue" and sub.text == "3 gentle puzzles before sleep", "saved first board -> Continue (%s)" % btn.text)

	# After 1 board -> Continue with 1 / 3.
	_set_routine(null)
	_routine.call("on_board_solved")
	await _refresh(menu)
	_check(int(_routine.call("current_index")) == 1, "setup: one board solved")
	_check(btn.visible and btn.text == "Continue" and sub.text == "1 / 3", "Continue + '1 / 3' after one board (%s / %s)" % [btn.text, sub.text])
	_no_overlap(menu, Vector2(720.0, 1280.0), "after 1 board")

	# Left-handed: the button moves to the thumb's side.
	var routine_row: Node = menu.get("routine_row") as Node
	_sm.call("set_value", "settings.left_handed", true)
	menu.call("_apply_left_handed_layout")
	_check(btn.get_index() == 0, "left-handed: routine button on the left")
	_sm.call("set_value", "settings.left_handed", false)
	menu.call("_apply_left_handed_layout")
	_check(btn.get_index() == routine_row.get_child_count() - 1, "right-handed: routine button on the right")

	# Done tonight -> Sleep well, no button, pressing does nothing.
	_routine.call("on_board_solved")
	_routine.call("on_board_solved")
	await _refresh(menu)
	_check(bool(_routine.call("is_done_tonight")), "setup: routine done tonight")
	_check(bool(menu.get("routine_done")) and card.visible, "card still shown when done")
	_check(not btn.visible and sub.text == "Sleep well. The cats are asleep too.", "Sleep well line instead of a button (%s)" % sub.text)
	btn.pressed.emit()
	_check(not bool(_gs.get("routine_active")), "no routine start when done tonight")
	_no_overlap(menu, Vector2(720.0, 1280.0), "done tonight")

	# Turkish texts.
	_set_routine(null)
	TranslationServer.set_locale("tr")
	await process_frame
	await _refresh(menu)
	_check(title.text == "Uyku Rutini" and btn.text == "Başla", "tr card texts (%s / %s)" % [title.text, btn.text])
	TranslationServer.set_locale("en")
	await process_frame

	# After midnight (03:00) still shown; 06:00 hidden again; full vignette back.
	_pal.set("hour_override", 3)
	await _refresh(menu)
	_check(card.visible, "routine card shown at 03:00")
	_pal.set("hour_override", 6)
	await _refresh(menu)
	_check(not card.visible and vignette.custom_minimum_size.y == 220.0, "routine card hidden at 06:00")

	# Day theme at 22:00 (night theme turned off) still shows the card, readable.
	_pal.call("set_night_mode", 2)
	_pal.set("hour_override", 22)
	await _refresh(menu)
	_check(card.visible, "card shown at 22:00 with the night theme off")
	_pal.call("set_night_mode", 1)
	await process_frame
	await _close_menu(menu)

	# Fits with the daily button unlocked + its caption on other phone shapes (level 3: locked caption shown).
	for sz: Vector2 in [Vector2(720.0, 1280.0), Vector2(720.0, 1560.0), Vector2(800.0, 1280.0)]:
		var m: Control = await _open_menu(sz)
		if m == null:
			continue
		_check((m.get("routine_card") as Control).visible, "card shown at %dx%d" % [int(sz.x), int(sz.y)])
		_no_overlap(m, sz, "%dx%d" % [int(sz.x), int(sz.y)])
		await _close_menu(m)


# --- Helpers ------------------------------------------------------------------------------------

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
	print("Good night tests finished: %d passed, %d failed" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)
