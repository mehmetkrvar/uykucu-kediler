extends SceneTree
## Day 24 core tests: Smart Drag magnet (DragLogic), LastCatAuto detector,
## BoardZoom pinch/pan/clamp math, and Day 24 AppSettings defaults & clamping.
## Uses a temp save path and restores globals on exit.
## Run: godot --headless --path . --script res://tests/test_day24_core.gd

const DragLogicScript = preload("res://scripts/core/drag_logic.gd")
const LastCatAutoScript = preload("res://scripts/core/last_cat_auto.gd")
const BoardZoomScript = preload("res://scripts/core/board_zoom.gd")
const AppSettingsScript = preload("res://scripts/core/app_settings.gd")

const TEST_SAVE: String = "user://test_day24_core_save.json"

var _passed: int = 0
var _failed: int = 0
var _sm: Node
var _old_path: String = ""


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_sm = root.get_node_or_null(^"SaveManager")
	if _sm != null:
		_old_path = str(_sm.get("save_path"))
		_delete_test_files()
		_sm.set("save_path", TEST_SAVE)
		_sm.call("save_data", {})
		_sm.call("load_data")

	_test_smart_drag()
	_test_last_cat_auto()
	_test_board_zoom()
	_test_day24_settings()

	if _sm != null:
		var timer: Timer = _sm.get("_debounce_timer") as Timer
		if timer != null:
			timer.stop()
		_sm.set("save_path", _old_path)
		_sm.call("load_data")
		_delete_test_files()

	_finish()


func _test_smart_drag() -> void:
	# 6x5 board with NO stored solution (proves Smart Drag never reads level.solution!)
	var lvl: LevelData = LevelData.from_dict({
		"id": "smart_test",
		"width": 6,
		"height": 5,
		"tier": 3,
		"rows": ["......", "......", "......", "......", "......"],
		"cats": [
			{"x": 0, "y": 0, "n": 4, "kind": "long"},
			{"x": 0, "y": 2, "n": 4, "kind": "box"},
			{"x": 3, "y": 2, "n": 6, "kind": "normal"},
			{"x": 5, "y": 4, "n": 3, "kind": "mystery"},
		],
	})
	var bs: BoardState = BoardState.new(lvl)
	var drag: DragLogicScript = DragLogicScript.new(bs)
	_check(not drag.smart_drag, "DragLogic.smart_drag defaults to false for standalone raw contract")

	# 1) Long cat (0,0) n=4: dragging right to (2,0) snaps to 4x1 (0,0,4,1)
	drag.smart_drag = true
	_check(drag.begin(Vector2i(0, 0)), "smart drag begins on long cat")
	drag.update(Vector2i(2, 0))
	_check(drag.snapped and drag.rect() == Rect2i(0, 0, 4, 1) and drag.status() == DragLogicScript.Status.CORRECT,
		"long cat n=4 snaps to 4x1 (%s)" % str(drag.rect()))

	# 2) Box cat (0,2) n=4: dragging right to (1,2) snaps ONLY to 2x2 square, never 4x1
	drag.begin(Vector2i(0, 2))
	drag.update(Vector2i(1, 2))
	var box_r: Rect2i = drag.rect()
	_check(drag.snapped and box_r.size.x == 2 and box_r.size.y == 2 and box_r.has_point(Vector2i(0, 2)),
		"box cat n=4 snaps to 2x2 square (%s)" % str(box_r))

	# 3) Normal cat (3,2) n=6: dragging down-right to (4,3) snaps to an area-6 single-cat rect
	drag.begin(Vector2i(3, 2))
	drag.update_with_bias(Vector2i(4, 3), Vector2(0.4, 0.0))
	var norm_r: Rect2i = drag.rect()
	_check(drag.snapped and norm_r.size.x * norm_r.size.y == 6 and drag.status() == DragLogicScript.Status.CORRECT,
		"normal cat n=6 snaps to area 6 (%s)" % str(norm_r))
	_check(bs.cats_in(norm_r).size() == 1 and bs.cats_in(norm_r)[0].pos == Vector2i(3, 2),
		"snapped rect contains only the anchor cat")

	# 4) Mystery cat never snaps
	drag.begin(Vector2i(5, 4))
	drag.update(Vector2i(4, 4))
	_check(not drag.snapped and drag.rect() == Rect2i(4, 4, 2, 1), "mystery cat never snaps")

	# 5) Empty cell never snaps
	drag.begin(Vector2i(5, 0))
	drag.update(Vector2i(4, 0))
	_check(not drag.snapped and drag.rect() == Rect2i(4, 0, 2, 1), "empty cell drag never snaps")

	# 6) Dragging far away releases the magnet gracefully to raw_rect
	drag.begin(Vector2i(0, 2))
	drag.update(Vector2i(5, 4))
	_check(not drag.snapped and drag.rect() == Rect2i(0, 2, 6, 3),
		"dragging far away falls back to raw_rect (%s)" % str(drag.rect()))

	# 7) Turning smart_drag off gives pure raw rect on the same box cat
	drag.smart_drag = false
	drag.begin(Vector2i(0, 2))
	drag.update(Vector2i(1, 2))
	_check(not drag.snapped and drag.rect() == Rect2i(0, 2, 2, 1), "smart_drag=false stays raw 2x1")


func _test_last_cat_auto() -> void:
	# 3x3 board with 3 horizontal cats (3 each)
	var lvl: LevelData = LevelRepository.load_level(1)
	var bs: BoardState = BoardState.new(lvl)
	_check(LastCatAutoScript.find_auto_rect(bs).is_empty(), "empty board -> no last-cat auto")

	bs.place(Rect2i(0, 0, 3, 1))
	_check(LastCatAutoScript.find_auto_rect(bs).is_empty(), "2 awake cats left -> no last-cat auto")

	# Place second cat wrongly (2x1 instead of 3x1) -> invalid blanket blocks auto
	bs.place(Rect2i(0, 1, 2, 1))
	_check(LastCatAutoScript.find_auto_rect(bs).is_empty(), "invalid placed blanket -> no last-cat auto")

	# Place second cat correctly -> only row 2 left (3x1), exact match for 3rd cat!
	bs.place(Rect2i(0, 1, 3, 1))
	var res: Dictionary = LastCatAutoScript.find_auto_rect(bs)
	_check(not res.is_empty() and (res["rect"] as Rect2i) == Rect2i(0, 2, 3, 1),
		"1 awake cat with exact remaining rect returns (0,2,3,1)")

	# Non-rectangular remaining area (L-shape) -> never triggers
	var lvl_l: LevelData = LevelData.from_dict({
		"id": "l_remain",
		"width": 3,
		"height": 3,
		"tier": 1,
		"rows": ["...", "...", "..."],
		"cats": [
			{"x": 0, "y": 0, "n": 4},
			{"x": 2, "y": 2, "n": 5},
		],
	})
	var bs_l: BoardState = BoardState.new(lvl_l)
	bs_l.place(Rect2i(0, 0, 2, 2))   # leaves an L-shape of 5 cells!
	_check(LastCatAutoScript.find_auto_rect(bs_l).is_empty(), "L-shaped remaining cells -> no auto")

	# Box cat whose remaining 4 cells are 4x1 (wrong shape!) -> never triggers
	var lvl_box_bad: LevelData = LevelData.from_dict({
		"id": "box_bad",
		"width": 4,
		"height": 2,
		"tier": 2,
		"rows": ["....", "...."],
		"cats": [
			{"x": 0, "y": 0, "n": 4, "kind": "normal"},
			{"x": 0, "y": 1, "n": 4, "kind": "box"},
		],
	})
	var bs_bb: BoardState = BoardState.new(lvl_box_bad)
	bs_bb.place(Rect2i(0, 0, 4, 1))
	_check(LastCatAutoScript.find_auto_rect(bs_bb).is_empty(), "Box cat with 4x1 remaining rect -> rejected")

	# Box cat whose remaining 4 cells are 2x2 (valid square!) -> triggers!
	var lvl_box_ok: LevelData = LevelData.from_dict({
		"id": "box_ok",
		"width": 4,
		"height": 2,
		"tier": 2,
		"rows": ["....", "...."],
		"cats": [
			{"x": 0, "y": 0, "n": 4, "kind": "normal"},
			{"x": 2, "y": 0, "n": 4, "kind": "box"},
		],
	})
	var bs_bo: BoardState = BoardState.new(lvl_box_ok)
	bs_bo.place(Rect2i(0, 0, 2, 2))
	var res_bo: Dictionary = LastCatAutoScript.find_auto_rect(bs_bo)
	_check(not res_bo.is_empty() and (res_bo["rect"] as Rect2i) == Rect2i(2, 0, 2, 2),
		"Box cat with 2x2 remaining square triggers auto")

	# Trivial 1-cat board -> never triggers
	var lvl_1: LevelData = LevelData.from_dict({
		"id": "one_cat",
		"width": 2,
		"height": 2,
		"tier": 1,
		"rows": ["..", ".."],
		"cats": [{"x": 0, "y": 0, "n": 4}],
	})
	_check(LastCatAutoScript.find_auto_rect(BoardState.new(lvl_1)).is_empty(), "1-cat board never auto-solves")


func _test_board_zoom() -> void:
	var z: BoardZoomScript = BoardZoomScript.new()
	var vp: Vector2 = Vector2(680.0, 760.0)
	_check(is_equal_approx(z.zoom, 1.0) and z.pan == Vector2.ZERO and not z.is_zoomed(),
		"BoardZoom starts at 1.0, pan ZERO")

	# Pinch fingers apart (100px -> 200px) -> zoom ~2.0
	var changed: bool = z.apply_pinch(
		Vector2(290.0, 380.0), Vector2(390.0, 380.0),
		Vector2(240.0, 380.0), Vector2(440.0, 380.0),
		vp
	)
	_check(changed and z.is_zoomed() and is_equal_approx(z.zoom, 2.0), "pinch 2x zooms to 2.0 (%.2f)" % z.zoom)
	_check(z.pan.x <= 0.0 and z.pan.x >= -vp.x and z.pan.y <= 0.0 and z.pan.y >= -vp.y,
		"pan stays strictly clamped inside bounds (%s)" % str(z.pan))

	# Zoom capped at MAX_ZOOM
	z.set_zoom_at(9.0, vp * 0.5, vp)
	_check(is_equal_approx(z.zoom, BoardZoomScript.MAX_ZOOM), "zoom clamps at MAX_ZOOM (%.2f)" % z.zoom)

	# Extreme pan deltas stay clamped
	z.apply_pan_delta(Vector2(9999.0, 9999.0), vp)
	_check(z.pan == Vector2.ZERO, "positive over-pan clamps to ZERO")
	z.apply_pan_delta(Vector2(-9999.0, -9999.0), vp)
	var min_pan: Vector2 = vp * (1.0 - z.zoom)
	_check(z.pan.is_equal_approx(min_pan), "negative over-pan clamps to viewport*(1-zoom)")

	# Pinch back below 1.0 resets cleanly to 1.0 & ZERO pan
	z.set_zoom_at(1.0, vp * 0.5, vp)
	_check(not z.is_zoomed() and is_equal_approx(z.zoom, 1.0) and z.pan == Vector2.ZERO,
		"zooming to 1.0 resets pan to ZERO")


func _test_day24_settings() -> void:
	_check(not AppSettingsScript.is_smart_drag(), "smart_drag stays disabled (false)")
	_check(not AppSettingsScript.is_chain_draw(), "chain_draw stays disabled (false)")
	_check(not AppSettingsScript.is_last_cat_auto(), "last_cat_auto stays disabled (false)")
	_check(AppSettingsScript.magnifier_mode() == 2, "default magnifier_mode = OFF (2)")

	AppSettingsScript.set_smart_drag(true)
	AppSettingsScript.set_chain_draw(true)
	AppSettingsScript.set_last_cat_auto(true)
	AppSettingsScript.set_magnifier_mode(-5)
	_check(not AppSettingsScript.is_smart_drag(), "smart_drag remains off even if toggled in save")
	_check(not AppSettingsScript.is_chain_draw(), "chain_draw remains off even if toggled in save")
	_check(not AppSettingsScript.is_last_cat_auto(), "last_cat_auto remains off even if toggled in save")
	_check(AppSettingsScript.magnifier_mode() == 0, "magnifier_mode clamps lower bound to 0")
	AppSettingsScript.set_magnifier_mode(99)
	_check(AppSettingsScript.magnifier_mode() == 2, "magnifier_mode clamps upper bound to 2")

	AppSettingsScript.reset_to_defaults()
	_check(not AppSettingsScript.is_smart_drag() and not AppSettingsScript.is_chain_draw() \
			and not AppSettingsScript.is_last_cat_auto() and AppSettingsScript.magnifier_mode() == 2,
		"reset_to_defaults keeps all 3 helpers off and magnifier_mode=OFF")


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
	print("Day 24 core tests finished: %d passed, %d failed" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)
