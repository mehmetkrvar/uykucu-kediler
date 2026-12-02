extends SceneTree
## Day 15: RuleTip speech bubble, BoardInput long-press timing & cancellation,
## and GameScreen wiring (RuleTip, mystery revealed_number, shake_head).
## Uses a temporary save path; never touches the player's save.
## Run: godot --headless --path . --script res://tests/test_rule_tip.gd

const RuleTipScript = preload("res://scripts/ui/rule_tip.gd")
const BoardInputScript = preload("res://scripts/board/board_input.gd")
const GAME_SCREEN_PATH := "res://scripts/ui/game_screen.gd"   # loaded at run time: autoload names are unknown at compile time
const PaletteScript = preload("res://scripts/autoload/palette.gd")

const TEST_SAVE: String = "user://test_rule_tip_save.json"
const TEST_SCREEN_SIZE: Vector2 = Vector2(720.0, 1280.0)
const BOARD_HOST_SIZE: Vector2 = Vector2(600.0, 600.0)

var _passed: int = 0
var _failed: int = 0
var _sm: Node = null
var _gs: Node = null
var _palette: Node = null
var _old_path: String = ""
var _old_locale: String = ""
var _old_level: int = 1
var _old_night_mode: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_old_locale = TranslationServer.get_locale()
	_sm = root.get_node_or_null(^"SaveManager")
	_gs = root.get_node_or_null(^"GameState")
	_palette = root.get_node_or_null(^"Palette")

	if _palette != null:
		_old_night_mode = int(_palette.get("night_mode"))
	if _gs != null:
		_old_level = int(_gs.get("current_level"))
	if _sm != null:
		_old_path = str(_sm.get("save_path"))
		_cleanup_temp_save_files()
		_sm.set("save_path", TEST_SAVE)
		_sm.call("load_data")
		_sm.call("set_value", "board_in_progress", null)
		_sm.call("set_value", "settings.reduce_motion", false)
	if _gs != null:
		_gs.set("current_level", 1)

	_test_rule_keys()
	await _test_rule_tip_display_and_bounds()
	await _test_board_input_long_press()
	await _test_game_screen_wiring()

	await process_frame
	TranslationServer.set_locale(_old_locale)
	if _palette != null:
		_palette.call("set_night_mode", _old_night_mode)
	if _gs != null:
		_gs.set("current_level", _old_level)
	if _sm != null:
		_sm.set("save_path", _old_path)
		_sm.call("load_data")
	_cleanup_temp_save_files()

	print("Rule tip tests finished: %d passed, %d failed" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _cleanup_temp_save_files() -> void:
	var paths: Array[String] = [TEST_SAVE, TEST_SAVE + ".bak", TEST_SAVE + ".tmp"]
	for p: String in paths:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))


func _test_rule_keys() -> void:
	var expected: Dictionary[CatData.Kind, String] = {
		CatData.Kind.NORMAL: "RULE_NORMAL",
		CatData.Kind.MYSTERY: "RULE_MYSTERY",
		CatData.Kind.BOX: "RULE_BOX",
		CatData.Kind.LONG: "RULE_LONG",
		CatData.Kind.TWIN: "RULE_TWIN",
		CatData.Kind.KITTEN: "RULE_KITTEN",
		CatData.Kind.MOTHER: "RULE_MOTHER",
		CatData.Kind.GRUMPY: "RULE_GRUMPY",
		CatData.Kind.SOCIAL: "RULE_SOCIAL",
		CatData.Kind.WINDOW: "RULE_WINDOW",
		CatData.Kind.SLEEPY: "RULE_SLEEPY",
		CatData.Kind.MIRROR: "RULE_MIRROR",
	}
	_check(expected.size() == CatData.Kind.size(), "rule_key test covers every CatData.Kind")
	for kind: CatData.Kind in expected.keys():
		var cat: CatData = CatData.new()
		cat.kind = kind
		var got: String = RuleTipScript.rule_key(cat)
		var want: String = expected[kind]
		_check(got == want, "rule_key(%s) == %s (got %s)" % [cat.kind_name(), want, got])

	for name_key: String in CatData.KIND_NAMES.keys():
		var cat: CatData = CatData.new()
		cat.kind = CatData.KIND_NAMES[name_key]
		var want: String = "RULE_" + name_key.to_upper()
		_check(RuleTipScript.rule_key(cat) == want, "rule_key matches KIND_NAMES key '%s'" % name_key)

	_check(RuleTipScript.rule_key(null) == "RULE_NORMAL", "rule_key(null) falls back to RULE_NORMAL")


func _test_rule_tip_display_and_bounds() -> void:
	var host: Control = Control.new()
	host.name = "RuleTipHost"
	host.position = Vector2.ZERO
	host.size = TEST_SCREEN_SIZE
	root.add_child(host)

	var tip: RuleTipScript = RuleTipScript.new()
	tip.name = "RuleTip"
	host.add_child(tip)   # full-rect anchors: takes the host's 720x1280 (setting size first doubled it)
	await process_frame

	_check(tip.mouse_filter == Control.MOUSE_FILTER_IGNORE, "RuleTip uses MOUSE_FILTER_IGNORE")
	_check(not tip.is_showing() and not tip.visible, "RuleTip starts hidden")

	var box_cat: CatData = CatData.from_dict({"x": 2, "y": 2, "n": 4, "kind": "box"})
	var mirror_cat: CatData = CatData.from_dict({"x": 0, "y": 0, "n": 3, "kind": "mirror", "group": 1})

	var locales: Array[String] = ["en", "tr"]
	for loc: String in locales:
		TranslationServer.set_locale(loc)
		var key: String = RuleTipScript.rule_key(mirror_cat)
		var anchor_mid: Rect2 = Rect2(Vector2(320.0, 560.0), Vector2(80.0, 80.0))
		tip.show_for(mirror_cat, anchor_mid)
		await process_frame

		var shown_text: String = tip.current_text()
		_check(tip.is_showing() and tip.visible, "RuleTip shows in locale %s" % loc)
		_check(
			shown_text == tr(key) and not shown_text.is_empty() and shown_text != key,
			"RuleTip translates %s in %s (got '%s')" % [key, loc, shown_text]
		)
		var b_rect: Rect2 = tip.bubble_rect()
		var b_bounds: Rect2 = tip.bubble_bounds()
		_check(tip.is_above() and b_rect.end.y <= anchor_mid.position.y, "RuleTip appears above cat when room exists (%s)" % loc)
		_check(b_rect.size.x <= TEST_SCREEN_SIZE.x * 0.80 + 0.5, "RuleTip width <= 80%% of screen (%s)" % loc)
		_check(
			b_bounds.position.x >= 16.0 - 0.5
			and b_bounds.end.x <= TEST_SCREEN_SIZE.x - 16.0 + 0.5
			and b_bounds.position.y >= 16.0 - 0.5
			and b_bounds.end.y <= TEST_SCREEN_SIZE.y - 16.0 + 0.5,
			"RuleTip stays inside 16 px margin in center (%s): %s" % [loc, str(b_bounds)]
		)

	TranslationServer.set_locale("en")

	# Near top edge: no room above -> flips below the cat and stays inside 16 px margin.
	var anchor_top: Rect2 = Rect2(Vector2(320.0, 18.0), Vector2(80.0, 80.0))
	tip.show_for(box_cat, anchor_top)
	await process_frame
	var top_rect: Rect2 = tip.bubble_rect()
	var top_bounds: Rect2 = tip.bubble_bounds()
	_check(not tip.is_above() and top_rect.position.y >= anchor_top.end.y, "RuleTip flips below when no room above")
	_check(
		top_bounds.position.x >= 16.0 - 0.5
		and top_bounds.end.x <= TEST_SCREEN_SIZE.x - 16.0 + 0.5
		and top_bounds.position.y >= 16.0 - 0.5
		and top_bounds.end.y <= TEST_SCREEN_SIZE.y - 16.0 + 0.5,
		"RuleTip stays inside 16 px margin near top edge: %s" % str(top_bounds)
	)

	# Near left edge and right edge: clamped within 16 px margin.
	for edge_name: String in ["left", "right", "bottom"]:
		var anchor_edge: Rect2 = Rect2(Vector2(0.0, 560.0), Vector2(64.0, 64.0))
		if edge_name == "right":
			anchor_edge = Rect2(Vector2(TEST_SCREEN_SIZE.x - 64.0, 560.0), Vector2(64.0, 64.0))
		elif edge_name == "bottom":
			anchor_edge = Rect2(Vector2(320.0, TEST_SCREEN_SIZE.y - 96.0), Vector2(80.0, 80.0))
		tip.show_for(mirror_cat, anchor_edge)
		await process_frame
		var eb: Rect2 = tip.bubble_bounds()
		_check(
			eb.position.x >= 16.0 - 0.5
			and eb.end.x <= TEST_SCREEN_SIZE.x - 16.0 + 0.5
			and eb.position.y >= 16.0 - 0.5
			and eb.end.y <= TEST_SCREEN_SIZE.y - 16.0 + 0.5,
			"RuleTip stays inside 16 px margin near %s edge: %s" % [edge_name, str(eb)]
		)

	# Reduce motion -> instant fade-in (modulate.a == 1.0 immediately).
	if _sm != null:
		_sm.call("set_value", "settings.reduce_motion", true)
	tip.hide_tip()
	tip.show_for(box_cat, Rect2(Vector2(320.0, 560.0), Vector2(80.0, 80.0)))
	_check(is_equal_approx(tip.modulate.a, 1.0), "RuleTip appears instantly when reduce_motion is enabled")
	if _sm != null:
		_sm.call("set_value", "settings.reduce_motion", false)

	# Day and night rendering check (no draw errors).
	if _palette != null:
		_palette.call("set_night_mode", PaletteScript.NightMode.OFF)
		tip.queue_redraw()
		await process_frame
		_palette.call("set_night_mode", PaletteScript.NightMode.ON)
		tip.queue_redraw()
		await process_frame
		_palette.call("set_night_mode", PaletteScript.NightMode.OFF)

	tip.hide_tip()
	_check(not tip.is_showing() and not tip.visible, "RuleTip hides cleanly via hide_tip()")

	host.queue_free()
	await process_frame


func _build_input_rig(level: LevelData) -> Dictionary:
	var host: Control = Control.new()
	host.name = "LongPressTestHost"
	host.position = Vector2.ZERO
	host.size = BOARD_HOST_SIZE
	root.add_child(host)

	var view: BoardView = BoardView.new()
	view.name = "BoardView"
	view.position = Vector2.ZERO
	view.size = BOARD_HOST_SIZE
	host.add_child(view)

	var input: BoardInputScript = BoardInputScript.new()
	input.name = "BoardInput"
	input.position = Vector2.ZERO
	input.size = BOARD_HOST_SIZE
	host.add_child(input)

	var state: BoardState = BoardState.new(level)
	view.set_board(state)
	input.setup(view)

	await process_frame
	await process_frame

	return {
		"host": host,
		"view": view,
		"input": input,
		"state": state,
	}


func _cell_to_input_local(view: BoardView, input: BoardInputScript, cell: Vector2i) -> Vector2:
	var view_local: Vector2 = view.layout.cell_rect(cell).get_center()
	var global_pos: Vector2 = view.get_global_transform_with_canvas() * view_local
	return input.get_global_transform_with_canvas().affine_inverse() * global_pos


func _send_touch(input: BoardInputScript, pos: Vector2, pressed: bool, index: int = 0) -> void:
	var ev: InputEventScreenTouch = InputEventScreenTouch.new()
	ev.index = index
	ev.pressed = pressed
	ev.position = pos
	input._gui_input(ev)


func _send_drag(input: BoardInputScript, pos: Vector2, index: int = 0) -> void:
	var ev: InputEventScreenDrag = InputEventScreenDrag.new()
	ev.index = index
	ev.position = pos
	input._gui_input(ev)


func _test_board_input_long_press() -> void:
	_check(is_equal_approx(BoardInputScript.LONG_PRESS_SEC, 0.45), "BoardInput.LONG_PRESS_SEC == 0.45")

	var level: LevelData = LevelData.from_dict({
		"id": "test_long_press_board",
		"width": 3,
		"height": 3,
		"tier": 1,
		"rows": [
			"...",
			".#.",
			"...",
		],
		"cats": [
			{"x": 0, "y": 0, "n": 1},
			{"x": 2, "y": 0, "n": 3},
			{"x": 0, "y": 2, "n": 4},
		],
	})
	var rig: Dictionary = await _build_input_rig(level)
	var host: Control = rig["host"] as Control
	var view: BoardView = rig["view"] as BoardView
	var input: BoardInputScript = rig["input"] as BoardInputScript
	var state: BoardState = rig["state"] as BoardState

	var long_cells: Array[Vector2i] = []
	var ended_count: Array[int] = [0]
	var placed_count: Array[int] = [0]
	var removed_count: Array[int] = [0]

	input.cat_long_pressed.connect(func(c: Vector2i) -> void: long_cells.append(c))
	input.long_press_ended.connect(func() -> void: ended_count[0] += 1)
	input.blanket_placed.connect(func(_b: Blanket, _rem: Array) -> void: placed_count[0] += 1)
	input.blanket_removed.connect(func(_b: Blanket) -> void: removed_count[0] += 1)

	_check(not input.is_processing(), "BoardInput does not process while idle")

	var p_0_0: Vector2 = _cell_to_input_local(view, input, Vector2i(0, 0))
	var p_1_0: Vector2 = _cell_to_input_local(view, input, Vector2i(1, 0))
	var p_2_0: Vector2 = _cell_to_input_local(view, input, Vector2i(2, 0))
	var p_2_1: Vector2 = _cell_to_input_local(view, input, Vector2i(2, 1))
	var p_2_2: Vector2 = _cell_to_input_local(view, input, Vector2i(2, 2))
	var p_obs: Vector2 = _cell_to_input_local(view, input, Vector2i(1, 1))

	# 1) Short press (0.2 s) on 1-cat: no long press, normal tap places 1x1 blanket.
	_send_touch(input, p_0_0, true)
	_check(input.is_processing(), "BoardInput processes while pressing a cat cell")
	input._advance_long_press(0.2)
	_check(long_cells.is_empty(), "0.2 s hold does not emit cat_long_pressed")
	_send_touch(input, p_0_0, false)
	_check(
		not input.is_processing()
		and long_cells.is_empty()
		and ended_count[0] == 0
		and placed_count[0] == 1
		and state.blanket_at(Vector2i(0, 0)) != null
		and state.blanket_at(Vector2i(0, 0)).rect == Rect2i(0, 0, 1, 1),
		"0.2 s tap on 1-cat keeps normal tap placement behaviour"
	)

	# 2) Long press (0.5 s) on a blanket covering a cat: emits signal and release does NOT remove blanket.
	_send_touch(input, p_0_0, true)
	input._advance_long_press(0.5)
	_check(
		long_cells.size() == 1 and long_cells[0] == Vector2i(0, 0) and not input.is_processing(),
		"0.5 s hold on blanket-covered cat emits cat_long_pressed(0,0)"
	)
	_send_touch(input, p_0_0, false)
	_check(
		ended_count[0] == 1
		and removed_count[0] == 0
		and state.blanket_at(Vector2i(0, 0)) != null,
		"Releasing after long press on covered cat emits long_press_ended and does not remove blanket"
	)

	# 3) Short tap (0.2 s) on the same blanket still removes it.
	_send_touch(input, p_0_0, true)
	input._advance_long_press(0.2)
	_send_touch(input, p_0_0, false)
	_check(
		removed_count[0] == 1 and state.blanket_at(Vector2i(0, 0)) == null,
		"0.2 s tap on blanket still removes it"
	)

	# 4) Long press (0.5 s) on uncovered 1-cat: release places NO 1x1 blanket.
	long_cells.clear()
	ended_count[0] = 0
	placed_count[0] = 0
	_send_touch(input, p_0_0, true)
	input._advance_long_press(0.5)
	_check(long_cells.size() == 1 and long_cells[0] == Vector2i(0, 0), "0.5 s hold on uncovered cat emits cat_long_pressed")
	# Small jitter inside same cell does not end long press.
	_send_drag(input, p_0_0 + Vector2(2.0, 2.0))
	_check(ended_count[0] == 0, "Small movement inside the same cell keeps long press active")
	_send_touch(input, p_0_0, false)
	_check(
		ended_count[0] == 1 and placed_count[0] == 0 and state.blanket_at(Vector2i(0, 0)) == null,
		"Release after long press on 1-cat places nothing"
	)

	# 5) Moving out of the cell AFTER long press starts normal drag and emits long_press_ended.
	long_cells.clear()
	ended_count[0] = 0
	placed_count[0] = 0
	_send_touch(input, p_0_0, true)
	input._advance_long_press(0.5)
	_check(long_cells.size() == 1, "Long press fires before drag-out test")
	_send_drag(input, p_1_0)
	_check(
		ended_count[0] == 1 and view.preview_rect == Rect2i(0, 0, 2, 1),
		"Moving out of cat cell after long press emits long_press_ended and starts normal drag"
	)
	_send_touch(input, p_1_0, false)
	_check(
		ended_count[0] == 1
		and placed_count[0] == 1
		and state.blanket_at(Vector2i(0, 0)) != null
		and state.blanket_at(Vector2i(0, 0)).rect == Rect2i(0, 0, 2, 1),
		"Releasing after drag-out from long press places the dragged blanket normally"
	)

	# 6) Moving out BEFORE LONG_PRESS_SEC cancels long press tracking and drags normally.
	state.clear()
	long_cells.clear()
	ended_count[0] = 0
	placed_count[0] = 0
	_send_touch(input, p_2_0, true)
	input._advance_long_press(0.2)
	_send_drag(input, p_2_1)
	_check(not input.is_processing(), "Moving out of cell before LONG_PRESS_SEC stops long-press processing")
	input._advance_long_press(0.6)
	_check(long_cells.is_empty(), "Long press does not fire after moving out of cell early")
	_send_touch(input, p_2_1, false)
	_check(
		placed_count[0] == 1
		and ended_count[0] == 0
		and state.blanket_at(Vector2i(2, 0)) != null
		and state.blanket_at(Vector2i(2, 0)).rect == Rect2i(2, 0, 1, 2),
		"Normal drag after early move places blanket with no long-press signals"
	)

	# 7) Holding on an empty (non-cat) cell never triggers long press or processing.
	state.clear()
	long_cells.clear()
	ended_count[0] = 0
	_send_touch(input, p_2_2, true)
	_check(not input.is_processing(), "Pressing an empty cell does not enable long-press processing")
	input._advance_long_press(0.6)
	_send_touch(input, p_2_2, false)
	_check(long_cells.is_empty() and ended_count[0] == 0, "Holding on an empty cell never emits cat_long_pressed")

	# 8) Day 14 obstacle tap keeps working.
	_send_touch(input, p_obs, true)
	_check(not input.is_processing() and view.preview_rect.size == Vector2i.ZERO, "Obstacle press keeps Day 14 behaviour")
	_send_touch(input, p_obs, false)
	_check(view.is_obstacle_animating() and long_cells.is_empty(), "Obstacle tap still wiggles obstacle")

	host.queue_free()
	await process_frame

	# 9) Long press on a SLEEPY cat (covered by a fixed blanket) also counts.
	var sleepy_level: LevelData = LevelData.from_dict({
		"id": "test_long_press_sleepy",
		"width": 2,
		"height": 2,
		"tier": 1,
		"rows": ["..", ".."],
		"cats": [
			{"x": 0, "y": 0, "n": 2, "kind": "sleepy"},
			{"x": 0, "y": 1, "n": 2},
		],
		"fixed": [{"x": 0, "y": 0, "w": 2, "h": 1}],
	})
	var srig: Dictionary = await _build_input_rig(sleepy_level)
	var shost: Control = srig["host"] as Control
	var sview: BoardView = srig["view"] as BoardView
	var sinput: BoardInputScript = srig["input"] as BoardInputScript
	var sstate: BoardState = srig["state"] as BoardState

	var sleepy_cells: Array[Vector2i] = []
	var sleepy_ended: Array[int] = [0]
	sinput.cat_long_pressed.connect(func(c: Vector2i) -> void: sleepy_cells.append(c))
	sinput.long_press_ended.connect(func() -> void: sleepy_ended[0] += 1)

	var p_sleepy: Vector2 = _cell_to_input_local(sview, sinput, Vector2i(0, 0))
	_send_touch(sinput, p_sleepy, true)
	sinput._advance_long_press(0.5)
	_send_touch(sinput, p_sleepy, false)
	_check(
		sleepy_cells.size() == 1
		and sleepy_cells[0] == Vector2i(0, 0)
		and sleepy_ended[0] == 1
		and sstate.blanket_at(Vector2i(0, 0)) != null
		and sstate.blanket_at(Vector2i(0, 0)).fixed,
		"Long press works on SLEEPY cat under a fixed blanket"
	)

	shost.queue_free()
	await process_frame


func _test_game_screen_wiring() -> void:
	if _sm != null:
		_sm.call("set_value", "settings.reduce_motion", false)
	TranslationServer.set_locale("en")

	var screen: Variant = (load(GAME_SCREEN_PATH) as GDScript).new()
	screen.name = "TestGameScreen"
	screen.position = Vector2.ZERO
	screen.size = TEST_SCREEN_SIZE
	root.add_child(screen)
	await process_frame
	await process_frame

	_check(screen.rule_tip != null, "GameScreen creates one RuleTip")
	_check(
		screen.rule_tip != null
		and screen.rule_tip.mouse_filter == Control.MOUSE_FILTER_IGNORE
		and screen.rule_tip.get_index() > screen.safe_area_container.get_index()
		and screen.rule_tip.get_index() < screen.intro_card.get_index()
		and screen.rule_tip.get_index() < screen.confirm_popup.get_index()
		and screen.rule_tip.get_index() < screen.complete_overlay.get_index(),
		"RuleTip sits above the board and below popups and cards"
	)

	# Remove tutorial children if level 1 spawned them, and bind a custom 4x4 level with
	# MYSTERY, BOX, WINDOW, and NORMAL cats.
	if screen.tutorial != null and is_instance_valid(screen.tutorial):
		screen.tutorial.queue_free()
		screen.tutorial = null
	if screen.ghost_hand != null and is_instance_valid(screen.ghost_hand):
		screen.ghost_hand.queue_free()
		screen.ghost_hand = null
	if screen.tutorial_caption != null and is_instance_valid(screen.tutorial_caption):
		screen.tutorial_caption.queue_free()
		screen.tutorial_caption = null
	screen.board_view.offset_top = 0.0
	screen.board_input.offset_top = 0.0

	var custom_level: LevelData = LevelData.from_dict({
		"id": "test_day15_wiring",
		"width": 4,
		"height": 4,
		"tier": 2,
		"rows": [
			"....",
			"....",
			"....",
			"....",
		],
		"cats": [
			{"x": 0, "y": 0, "n": 4, "kind": "mystery"},
			{"x": 1, "y": 0, "n": 2},
			{"x": 1, "y": 2, "n": 2, "kind": "window"},
			{"x": 2, "y": 0, "n": 4, "kind": "box"},
			{"x": 3, "y": 3, "n": 4},
		],
		"solution": [
			{"x": 0, "y": 0, "w": 1, "h": 4},
			{"x": 1, "y": 0, "w": 1, "h": 2},
			{"x": 1, "y": 2, "w": 1, "h": 2},
			{"x": 2, "y": 0, "w": 2, "h": 2},
			{"x": 2, "y": 2, "w": 2, "h": 2},
		],
	})
	_check(custom_level != null and custom_level.validate().is_empty(), "Custom Day 15 wiring test level validates cleanly")

	if screen.board_state != null and screen.board_state.changed.is_connected(screen._on_board_changed):
		screen.board_state.changed.disconnect(screen._on_board_changed)

	screen._played_level = 0
	screen.won = false
	screen.level = custom_level
	var custom_state: BoardState = BoardState.new(custom_level)
	screen.board_state = custom_state
	screen.undo_stack = UndoStack.new(custom_state)
	screen.undo_stack.changed.connect(screen._refresh_buttons)
	screen.board_view.set_board(custom_state)
	screen.board_input.setup(screen.board_view)
	screen.hint_controller.setup(
		screen,
		screen.board_view,
		screen.board_input,
		custom_state,
		screen.pamuk_view,
		screen.hint_button,
		screen.session
	)

	await process_frame
	await process_frame

	var cv_mystery: CatView = screen.board_view.cat_view_at(Vector2i(0, 0))
	var cv_window: CatView = screen.board_view.cat_view_at(Vector2i(1, 2))
	var cv_box: CatView = screen.board_view.cat_view_at(Vector2i(2, 0))
	_check(cv_mystery != null and cv_window != null and cv_box != null, "Custom level CatViews created")

	# First refresh after loading must NEVER shake even if a cat already starts in WRONG_SHAPE.
	custom_state.place(Rect2i(2, 0, 1, 4)) # area 4, 1x4 -> WRONG_SHAPE on BOX cat
	screen._reset_cat_moods()
	screen._refresh_cat_states()
	_check(
		cv_box.badge_warn and not cv_box.is_shaking_head(),
		"First refresh after loading never calls shake_head()"
	)

	# Reset to empty board and connect live board_state.changed -> GameScreen._on_board_changed.
	custom_state.clear()
	custom_state.changed.connect(screen._on_board_changed)
	screen._reset_cat_moods()
	screen._refresh_cat_states()
	screen._refresh_buttons()

	_check(cv_mystery.revealed_number == 0, "MYSTERY revealed_number is 0 while WAITING")

	# 1) MYSTERY cat revealed_number tracks blanket area when SLEEPING, else 0.
	custom_state.place(Rect2i(0, 0, 1, 3)) # area 3 -> SLEEPING
	_check(
		cv_mystery.state == CatView.State.SLEEPING and cv_mystery.revealed_number == 3,
		"MYSTERY cat revealed_number becomes blanket area (3) when SLEEPING"
	)
	custom_state.place(Rect2i(0, 0, 1, 4)) # area 4 -> SLEEPING
	_check(cv_mystery.revealed_number == 4, "MYSTERY cat revealed_number updates to new area (4)")
	var m_blanket: Blanket = custom_state.blanket_at(Vector2i(0, 0))
	custom_state.remove(m_blanket)
	_check(cv_mystery.revealed_number == 0, "MYSTERY cat revealed_number resets to 0 when blanket removed")
	custom_state.place(Rect2i(0, 0, 2, 1)) # covers mystery (0,0) + normal (1,0) -> RESTLESS
	_check(cv_mystery.revealed_number == 0, "MYSTERY cat revealed_number is 0 when RESTLESS (MULTI_CAT)")
	custom_state.clear()

	# 2) shake_head() called when mood changes into WRONG_SHAPE or RULE_BROKEN from something else.
	custom_state.place(Rect2i(2, 0, 1, 4)) # WAITING -> WRONG_SHAPE on BOX cat
	_check(cv_box.badge_warn and cv_box.is_shaking_head(), "BOX cat shakes head when entering WRONG_SHAPE")

	custom_state.place(Rect2i(1, 1, 1, 2)) # interior area 2 -> WAITING -> RULE_BROKEN on WINDOW cat
	_check(cv_window.badge_warn and cv_window.is_shaking_head(), "WINDOW cat shakes head when entering RULE_BROKEN")

	# Wait until the ~0.45 s head shake finishes, then make an unrelated board change:
	# BOX cat stays in WRONG_SHAPE and must NOT shake again.
	await create_timer(0.65).timeout
	_check(not cv_box.is_shaking_head(), "BOX cat head shake finishes")
	custom_state.place(Rect2i(0, 0, 1, 4)) # unrelated MYSTERY blanket
	_check(
		cv_box.badge_warn and not cv_box.is_shaking_head(),
		"BOX cat does not re-shake when mood stays WRONG_SHAPE"
	)

	# 3) Long press -> RuleTip wired on GameScreen, and hidden on release, board change, undo, restart, hint, overlay, level end.
	var p_box: Vector2 = _cell_to_input_local(screen.board_view, screen.board_input, Vector2i(2, 0))
	var p_box_next: Vector2 = _cell_to_input_local(screen.board_view, screen.board_input, Vector2i(3, 0))

	_send_touch(screen.board_input, p_box, true)
	screen.board_input._advance_long_press(0.5)
	_check(
		screen.rule_tip.is_showing() and screen.rule_tip.current_text() == tr("RULE_BOX"),
		"GameScreen shows RuleTip with RULE_BOX on long press"
	)
	_send_touch(screen.board_input, p_box, false)
	_check(not screen.rule_tip.is_showing(), "GameScreen hides RuleTip on long_press_ended (release)")

	# Hide on drag-out after long press.
	_send_touch(screen.board_input, p_box, true)
	screen.board_input._advance_long_press(0.5)
	_check(screen.rule_tip.is_showing(), "RuleTip shown before drag-out")
	_send_drag(screen.board_input, p_box_next)
	_check(not screen.rule_tip.is_showing(), "GameScreen hides RuleTip when drag starts after long press")
	screen.board_input.cancel_drag()

	# Hide on board change.
	_send_touch(screen.board_input, p_box, true)
	screen.board_input._advance_long_press(0.5)
	_check(screen.rule_tip.is_showing(), "RuleTip shown before board change")
	custom_state.place(Rect2i(3, 2, 1, 2))
	_check(not screen.rule_tip.is_showing(), "GameScreen hides RuleTip on board change")
	screen.board_input.cancel_drag()

	# Hide on undo press.
	var b_for_undo: Blanket = custom_state.blanket_at(Vector2i(3, 2))
	if b_for_undo != null:
		screen.undo_stack.record_place(b_for_undo, [])
	_send_touch(screen.board_input, p_box, true)
	screen.board_input._advance_long_press(0.5)
	_check(screen.rule_tip.is_showing(), "RuleTip shown before undo")
	screen.undo_button.pressed.emit()
	_check(not screen.rule_tip.is_showing(), "GameScreen hides RuleTip on undo")

	# Hide on restart press / confirm popup overlay.
	_send_touch(screen.board_input, p_box, true)
	screen.board_input._advance_long_press(0.5)
	_check(screen.rule_tip.is_showing(), "RuleTip shown before restart")
	screen.restart_button.pressed.emit()
	_check(not screen.rule_tip.is_showing(), "GameScreen hides RuleTip on restart")
	if screen.confirm_popup.visible:
		screen.confirm_popup.close()

	# Hide on hint press.
	_send_touch(screen.board_input, p_box, true)
	screen.board_input._advance_long_press(0.5)
	_check(screen.rule_tip.is_showing(), "RuleTip shown before hint")
	screen.hint_button.pressed.emit()
	_check(not screen.rule_tip.is_showing(), "GameScreen hides RuleTip on hint")
	screen.hint_controller.cancel()

	# Hide on intro card overlay.
	_send_touch(screen.board_input, p_box, true)
	screen.board_input._advance_long_press(0.5)
	_check(screen.rule_tip.is_showing(), "RuleTip shown before overlay")
	screen.intro_card.open("box", 4)
	_check(not screen.rule_tip.is_showing(), "GameScreen hides RuleTip when overlay opens")
	screen.intro_card.close()
	screen.board_input.cancel_drag()

	# Hide on level end.
	_send_touch(screen.board_input, p_box, true)
	screen.board_input._advance_long_press(0.5)
	_check(screen.rule_tip.is_showing(), "RuleTip shown before level end")
	screen._on_level_solved()
	_check(not screen.rule_tip.is_showing(), "GameScreen hides RuleTip on level end")

	screen.queue_free()
	await process_frame


func _check(condition: bool, label: String) -> void:
	if condition:
		_passed += 1
	else:
		_failed += 1
		print("FAIL: " + label)
