extends SceneTree
## Day 24 screen & input integration tests: Smart Drag on BoardInput, Chain Draw hold
## and continuous drawing, BoardMagnifier (Auto/Always/Off across small & 12x16 boards),
## two-finger pinch zoom & double-tap empty reset, GameScreen Last-Cat Auto + Pamuk yawn
## + 1x Fit pill, and SettingsScreen Controls live sync. Uses a temp save path.
## Run: godot --headless --path . --script res://tests/test_day24_screens.gd

const BoardInputScript = preload("res://scripts/board/board_input.gd")
const BoardMagnifierScript = preload("res://scripts/board/board_magnifier.gd")
const SettingsScreenScript = preload("res://scripts/ui/settings_screen.gd")
const AppSettingsScript = preload("res://scripts/core/app_settings.gd")

const TEST_SAVE: String = "user://test_day24_screens_save.json"
const GAME_SCENE: String = "res://scenes/game.tscn"
const VIEW_SIZE: Vector2 = Vector2(720.0, 1280.0)

var _passed: int = 0
var _failed: int = 0
var _sm: Node
var _gs: Node
var _pal: Node
var _router: Node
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
	if _sm == null or _gs == null or _pal == null or _router == null:
		_finish()
		return

	_old_path = str(_sm.get("save_path"))
	_old_level = int(_gs.get("current_level"))
	_old_night = int(_pal.get("night_mode"))
	_old_hour = int(_pal.get("hour_override"))
	_old_locale = TranslationServer.get_locale()
	_old_transitioning = bool(_router.get("_transitioning"))

	_delete_test_files()
	_sm.set("save_path", TEST_SAVE)
	_router.set("_transitioning", true)
	_reset_save()

	await _test_board_input_smart_drag_and_chain_draw()
	await _test_magnifier_modes()
	await _test_pinch_zoom_and_double_tap_reset()
	await _test_game_screen_last_cat_auto_and_controls_settings()

	# Restore globals
	var timer: Timer = _sm.get("_debounce_timer") as Timer
	if timer != null:
		timer.stop()
	_router.set("_transitioning", _old_transitioning)
	_gs.set("current_level", _old_level)
	_gs.set("daily_date", "")
	_gs.set("routine_active", false)
	_gs.set("pajama_stage", -1)
	_gs.set("zen_config", {})
	_pal.set("hour_override", _old_hour)
	_pal.call("set_night_mode", _old_night)
	TranslationServer.set_locale(_old_locale)
	_sm.set("save_path", _old_path)
	_sm.call("load_data")
	_delete_test_files()
	_check(str(_sm.get("save_path")) == _old_path, "save_path restored")
	_check(not FileAccess.file_exists(TEST_SAVE), "temp save deleted")
	_finish()


func _reset_save() -> void:
	_sm.call("save_data", {})
	_sm.call("load_data")
	_gs.set("current_level", 6)
	_gs.set("daily_date", "")
	_gs.set("routine_active", false)
	_gs.set("pajama_stage", -1)
	_gs.set("zen_config", {})
	_pal.set("hour_override", 14)
	AppSettingsScript.reset_to_defaults()
	AppSettingsScript.set_language("tr")


func _make_rig(level: LevelData, sz: Vector2 = Vector2(680.0, 760.0)) -> Dictionary:
	var host: Control = Control.new()
	host.size = sz
	root.add_child(host)

	var view: BoardView = BoardView.new()
	view.size = sz
	host.add_child(view)

	var bi: BoardInputScript = BoardInputScript.new()
	bi.size = sz
	host.add_child(bi)

	var st: BoardState = BoardState.new(level)
	view.set_board(st)
	bi.setup(view)
	await process_frame
	await process_frame
	return {"host": host, "view": view, "input": bi, "state": st}


func _drop(host: Node) -> void:
	if host != null and is_instance_valid(host):
		root.remove_child(host)
		host.free()
	await process_frame


func _cell_pos(view: BoardView, bi: BoardInputScript, cell: Vector2i) -> Vector2:
	var vl: Vector2 = view.layout.cell_rect(cell).get_center()
	var gp: Vector2 = view.get_global_transform_with_canvas() * vl
	return bi.get_global_transform_with_canvas().affine_inverse() * gp


func _touch(bi: BoardInputScript, pos: Vector2, pressed: bool, idx: int = 0) -> void:
	var ev: InputEventScreenTouch = InputEventScreenTouch.new()
	ev.index = idx
	ev.pressed = pressed
	ev.position = pos
	bi._gui_input(ev)


func _drag(bi: BoardInputScript, pos: Vector2, idx: int = 0) -> void:
	var ev: InputEventScreenDrag = InputEventScreenDrag.new()
	ev.index = idx
	ev.position = pos
	bi._gui_input(ev)


func _test_board_input_smart_drag_and_chain_draw() -> void:
	var lvl: LevelData = LevelData.from_dict({
		"id": "day24_smart_chain",
		"width": 4,
		"height": 4,
		"tier": 2,
		"rows": ["....", "....", "....", "...."],
		"cats": [
			{"x": 0, "y": 0, "n": 4, "kind": "box"},
			{"x": 2, "y": 0, "n": 4, "kind": "box"},
			{"x": 0, "y": 2, "n": 4, "kind": "long"},
			{"x": 0, "y": 3, "n": 4, "kind": "long"},
		],
	})
	var rig: Dictionary = await _make_rig(lvl)
	var view: BoardView = rig["view"] as BoardView
	var bi: BoardInputScript = rig["input"] as BoardInputScript
	var st: BoardState = rig["state"] as BoardState

	# Smart Drag on Box cat (0,0) n=4: drag 1 cell right -> snaps to (0,0,2,2) and places 2x2
	bi.smart_drag = true
	bi.chain_draw = true
	var p_0_0: Vector2 = _cell_pos(view, bi, Vector2i(0, 0))
	var p_1_0: Vector2 = _cell_pos(view, bi, Vector2i(1, 0))
	_touch(bi, p_0_0, true)
	_drag(bi, p_1_0)
	_check(view.preview_rect == Rect2i(0, 0, 2, 2), "BoardInput smart drag snaps Box cat to 2x2 (%s)" % str(view.preview_rect))

	# Chain Draw: hold for CHAIN_HOLD_SEC -> places (0,0,2,2) WITHOUT lifting finger!
	bi.call("_advance_chain_draw", BoardInputScript.CHAIN_HOLD_SEC + 0.05)
	_check(st.blankets.size() == 1 and st.blanket_at(Vector2i(0, 0)).rect == Rect2i(0, 0, 2, 2),
		"Chain Draw places blanket on hold without lifting finger")

	# Slide finger into (2,0) then (3,0) -> snaps second Box cat (2,0,2,2), release places 2nd blanket!
	var p_2_0: Vector2 = _cell_pos(view, bi, Vector2i(2, 0))
	var p_3_0: Vector2 = _cell_pos(view, bi, Vector2i(3, 0))
	_drag(bi, p_2_0)
	_drag(bi, p_3_0)
	_check(view.preview_rect == Rect2i(2, 0, 2, 2), "Chain Draw starts fresh drag on next cell (%s)" % str(view.preview_rect))
	_touch(bi, p_3_0, false)
	_check(st.blankets.size() == 2 and st.blanket_at(Vector2i(2, 0)).rect == Rect2i(2, 0, 2, 2),
		"Chain Draw places second blanket smoothly in one continuous stroke")

	# Chain Draw lift right after hold does NOT remove the just-placed blanket!
	var p_0_2: Vector2 = _cell_pos(view, bi, Vector2i(0, 2))
	var p_2_2: Vector2 = _cell_pos(view, bi, Vector2i(2, 2))
	_touch(bi, p_0_2, true)
	_drag(bi, p_2_2)
	bi.call("_advance_chain_draw", BoardInputScript.CHAIN_HOLD_SEC + 0.05)
	_touch(bi, p_2_2, false)
	_check(st.blankets.size() == 3 and st.blanket_at(Vector2i(0, 2)) != null,
		"Lifting immediately after Chain Draw keeps the newly placed blanket")

	await _drop(rig["host"] as Node)


func _test_magnifier_modes() -> void:
	# Large 12x16 board -> BoardLayout.needs_magnifier == true on 680x760!
	var rows_big: Array[String] = []
	for _y: int in range(16):
		rows_big.append("............")
	var lvl_big: LevelData = LevelData.from_dict({
		"id": "big_12x16",
		"width": 12,
		"height": 16,
		"tier": 5,
		"rows": rows_big,
		"cats": [{"x": 5, "y": 7, "n": 6}, {"x": 2, "y": 2, "n": 4}],
	})
	var rig_big: Dictionary = await _make_rig(lvl_big)
	var v_big: BoardView = rig_big["view"] as BoardView
	var bi_big: BoardInputScript = rig_big["input"] as BoardInputScript
	var mag_big: BoardMagnifierScript = bi_big.magnifier()

	_check(v_big.layout.needs_magnifier, "12x16 board sets layout.needs_magnifier = true (cell=%.1f)" % v_big.layout.cell_size)
	_check(mag_big != null and not mag_big.is_showing(), "magnifier starts hidden")

	# Auto mode (0) shows magnifier on touch & enlarges to >= 84 px/cell
	bi_big.magnifier_mode = 0
	var p_cat: Vector2 = _cell_pos(v_big, bi_big, Vector2i(5, 7))
	_touch(bi_big, p_cat, true)
	_check(mag_big.is_showing() and mag_big.magnified_cell_size() >= 84.0,
		"AUTO magnifier shows on 12x16 board at %.1f px/cell" % mag_big.magnified_cell_size())
	_touch(bi_big, p_cat, false)
	_check(not mag_big.is_showing(), "magnifier hides on touch release")

	# Off mode (2) keeps magnifier hidden even on 12x16
	bi_big.magnifier_mode = 2
	_touch(bi_big, p_cat, true)
	_check(not mag_big.is_showing(), "OFF magnifier stays hidden on 12x16 board")
	_touch(bi_big, p_cat, false)
	await _drop(rig_big["host"] as Node)

	# Small 4x4 board: Auto stays hidden, ALWAYS (1) shows magnifier!
	var lvl_sm: LevelData = LevelRepository.load_level(2)
	var rig_sm: Dictionary = await _make_rig(lvl_sm)
	var v_sm: BoardView = rig_sm["view"] as BoardView
	var bi_sm: BoardInputScript = rig_sm["input"] as BoardInputScript
	var mag_sm: BoardMagnifierScript = bi_sm.magnifier()
	var p_0_0: Vector2 = _cell_pos(v_sm, bi_sm, Vector2i(0, 0))

	bi_sm.magnifier_mode = 0
	_touch(bi_sm, p_0_0, true)
	_check(not mag_sm.is_showing(), "AUTO magnifier stays hidden on small 4x4 board")
	_touch(bi_sm, p_0_0, false)

	bi_sm.magnifier_mode = 1
	_touch(bi_sm, p_0_0, true)
	_check(mag_sm.is_showing(), "ALWAYS magnifier shows even on small 4x4 board")
	_touch(bi_sm, p_0_0, false)
	await _drop(rig_sm["host"] as Node)


func _test_pinch_zoom_and_double_tap_reset() -> void:
	var lvl: LevelData = LevelRepository.load_level(4)
	var rig: Dictionary = await _make_rig(lvl)
	var view: BoardView = rig["view"] as BoardView
	var bi: BoardInputScript = rig["input"] as BoardInputScript
	var zooms: Array[float] = []
	bi.zoom_changed.connect(func(z: float) -> void: zooms.append(z))

	# Two-finger pinch apart -> zooms in
	_touch(bi, Vector2(280.0, 380.0), true, 0)
	_touch(bi, Vector2(400.0, 380.0), true, 1)
	_drag(bi, Vector2(220.0, 380.0), 0)
	_drag(bi, Vector2(460.0, 380.0), 1)
	_touch(bi, Vector2(220.0, 380.0), false, 0)
	_touch(bi, Vector2(460.0, 380.0), false, 1)
	_check(bi.is_zoomed() and bi.current_zoom() > 1.3 and view.scale.x > 1.3,
		"two-finger pinch zooms BoardView cleanly (%.2fx)" % bi.current_zoom())
	_check(not zooms.is_empty(), "zoom_changed signal fired")

	# Double-tap empty cell (0,0) -> resets zoom back to 1.0!
	var empty_pos: Vector2 = _cell_pos(view, bi, Vector2i(0, 0))
	_touch(bi, empty_pos, true, 0)
	_touch(bi, empty_pos, false, 0)
	_touch(bi, empty_pos, true, 0)
	_touch(bi, empty_pos, false, 0)
	_check(not bi.is_zoomed() and is_equal_approx(bi.current_zoom(), 1.0),
		"double-tap empty cell resets zoom to 1.0")

	await _drop(rig["host"] as Node)


func _test_game_screen_last_cat_auto_and_controls_settings() -> void:
	_reset_save()
	var packed: PackedScene = load(GAME_SCENE) as PackedScene
	var holder: Control = Control.new()
	holder.size = VIEW_SIZE
	root.add_child(holder)
	var game: Control = packed.instantiate() as Control
	holder.add_child(game)
	await process_frame
	await process_frame

	var bi: BoardInputScript = game.get("board_input") as BoardInputScript
	var bs: BoardState = game.get("board_state") as BoardState
	var lvl: LevelData = game.get("level") as LevelData
	var pamuk: PamukView = game.get("pamuk_view") as PamukView
	var zoom_btn: Button = game.get("zoom_reset_button") as Button
	var overlay: SettingsScreenScript = game.get("settings_overlay") as SettingsScreenScript

	_check(bi.smart_drag and bi.chain_draw and bi.magnifier_mode == 2,
		"GameScreen wires Smart Drag, Chain Draw, and Magnifier Off (default) from AppSettings")
	_check(zoom_btn != null and not zoom_btn.visible, "ZoomResetButton starts hidden at 1x")

	# Zoom in -> 1x Fit pill appears; tap pill -> resets back to 1x & hides!
	bi.set_zoom(1.8)
	_check(zoom_btn.visible and zoom_btn.text == "1× Sığdır", "1× Fit pill visible when zoomed (%s)" % zoom_btn.text)
	zoom_btn.pressed.emit()
	_check(not bi.is_zoomed() and not zoom_btn.visible, "1× Fit pill resets zoom and hides")

	# SettingsScreen Controls card live-syncs to BoardInput
	(game.get("settings_button") as Button).pressed.emit()
	await process_frame
	overlay.smart_drag_toggle.pressed.emit()
	overlay.chain_draw_toggle.pressed.emit()
	overlay.magnifier_buttons[1].pressed.emit()
	await process_frame
	_check(not bi.smart_drag and not bi.chain_draw and bi.magnifier_mode == 1,
		"SettingsScreen Controls toggles live-sync to GameScreen.board_input")
	overlay.smart_drag_toggle.pressed.emit()
	overlay.chain_draw_toggle.pressed.emit()
	overlay.magnifier_buttons[0].pressed.emit()
	overlay.back_button.pressed.emit()
	await process_frame

	# Last-Cat Auto on Level 6 (non-tutorial): place all solution blankets except the last!
	var sol: Array[Rect2i] = lvl.solution if not lvl.solution.is_empty() else Solver.solve(lvl)
	_check(sol.size() >= 2, "Level 6 has >= 2 solution rectangles (%d)" % sol.size())
	if sol.size() >= 2:
		# First test with last_cat_auto OFF -> does NOT schedule
		AppSettingsScript.set_last_cat_auto(false)
		for i: int in range(sol.size() - 1):
			bs.place(sol[i])
		_check(not bool(game.call("has_pending_last_cat_auto")), "last_cat_auto=false does not schedule auto-tuck")

		# Now turn last_cat_auto ON, undo & re-place second-to-last -> schedules + Pamuk yawns!
		AppSettingsScript.set_last_cat_auto(true)
		var last_placed: Blanket = bs.blanket_at(sol[sol.size() - 2].position)
		if last_placed != null:
			bs.remove(last_placed)
		bs.place(sol[sol.size() - 2])
		_check(bool(game.call("has_pending_last_cat_auto")), "last_cat_auto schedules auto-tuck on final cat")
		_check(pamuk != null and pamuk.is_yawning(), "Pamuk yawns toward the final awake cat")

		# Fire timer -> final blanket placed & level solved!
		game.call("_on_last_cat_auto_timeout")
		_check(bool(game.get("won")) and RuleChecker.is_solved(bs),
			"Last-Cat Auto tucks in final cat and solves the level")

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
	print("Day 24 screen tests finished: %d passed, %d failed" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)
