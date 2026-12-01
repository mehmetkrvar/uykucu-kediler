extends SceneTree

## Headless integration tests for Day 3 BoardInput, AreaBadge, BoardView preview,
## DragLogic, and touch-only input rules.
## Run: godot --headless --path . --script res://tests/test_input.gd

const BoardInputScript = preload("res://scripts/board/board_input.gd")
const AreaBadgeScript = preload("res://scripts/board/area_badge.gd")
const DragLogicScript = preload("res://scripts/core/drag_logic.gd")

const TEST_VIEWPORT_SIZE: Vector2 = Vector2(700.0, 900.0)

var _passed: int = 0
var _failed: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await _test_level4_drag_preview_badge_tap_overlap_clamp_cancel_disable()
	await _test_tap_one_cat_and_mystery_one_cat()
	await _test_obstacles_void_and_blocked_drag()
	await _test_offset_transform_and_focus_out_and_mouse_ignored()
	await _test_input_sandbox_scene_instantiation()

	print("Input tests finished: %d passed, %d failed" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _build_rig(level: LevelData) -> Dictionary:
	var host: Control = Control.new()
	host.name = "TestBoardHost"
	host.position = Vector2.ZERO
	host.size = TEST_VIEWPORT_SIZE
	root.add_child(host)

	var view: BoardView = BoardView.new()
	view.name = "BoardView"
	view.position = Vector2.ZERO
	view.size = TEST_VIEWPORT_SIZE
	host.add_child(view)

	var board_input: BoardInputScript = BoardInputScript.new()
	board_input.name = "BoardInput"
	board_input.position = Vector2.ZERO
	board_input.size = TEST_VIEWPORT_SIZE
	host.add_child(board_input)

	var state: BoardState = BoardState.new(level)
	view.set_board(state)
	board_input.setup(view)

	await process_frame
	await process_frame

	var badge: AreaBadgeScript = _find_area_badge(board_input)
	return {
		"host": host,
		"view": view,
		"input": board_input,
		"state": state,
		"badge": badge,
	}


func _cleanup_rig(rig: Dictionary) -> void:
	var host: Node = rig.get("host") as Node
	if host != null and is_instance_valid(host):
		host.queue_free()
	await process_frame


func _find_area_badge(board_input: BoardInputScript) -> AreaBadgeScript:
	for child: Node in board_input.get_children():
		if child is AreaBadgeScript:
			return child as AreaBadgeScript
	return null


func _cell_to_input_local(view: BoardView, board_input: BoardInputScript, cell: Vector2i) -> Vector2:
	var view_local: Vector2 = view.layout.cell_rect(cell).get_center()
	var global_pos: Vector2 = view.get_global_transform_with_canvas() * view_local
	return board_input.get_global_transform_with_canvas().affine_inverse() * global_pos


func _send_touch_down(board_input: BoardInputScript, pos: Vector2, index: int = 0) -> void:
	var ev: InputEventScreenTouch = InputEventScreenTouch.new()
	ev.index = index
	ev.pressed = true
	ev.position = pos
	board_input._gui_input(ev)


func _send_touch_up(board_input: BoardInputScript, pos: Vector2, index: int = 0) -> void:
	var ev: InputEventScreenTouch = InputEventScreenTouch.new()
	ev.index = index
	ev.pressed = false
	ev.position = pos
	board_input._gui_input(ev)


func _send_drag(board_input: BoardInputScript, pos: Vector2, index: int = 0) -> void:
	var ev: InputEventScreenDrag = InputEventScreenDrag.new()
	ev.index = index
	ev.position = pos
	board_input._gui_input(ev)


func _test_level4_drag_preview_badge_tap_overlap_clamp_cancel_disable() -> void:
	# Level 4 is a 5x5 board:
	# Cats: (1,1)=6, (3,0)=3, (2,2)=4, (4,2)=3, (2,3)=4, (0,4)=5
	var level: LevelData = LevelRepository.load_level(4)
	_check(level != null, "Level 4 loads for integration tests")
	if level == null:
		return

	var rig: Dictionary = await _build_rig(level)
	var view: BoardView = rig["view"] as BoardView
	var board_input: BoardInputScript = rig["input"] as BoardInputScript
	var state: BoardState = rig["state"] as BoardState
	var badge: AreaBadgeScript = rig["badge"] as AreaBadgeScript

	_check(view.layout != null and view.layout.cell_size > 0.0, "BoardView layout computed after process frames")
	_check(badge != null, "BoardInput creates AreaBadge child on setup")
	_check(badge != null and not badge.visible, "AreaBadge starts hidden after setup")
	_check(board_input.mouse_filter == Control.MOUSE_FILTER_STOP, "BoardInput uses MOUSE_FILTER_STOP")

	var placed_events: Array[Dictionary] = []
	var removed_events: Array[Blanket] = []
	var started_cells: Array[Vector2i] = []
	var cancel_count: Array[int] = [0]

	board_input.blanket_placed.connect(func(b: Blanket, rem: Array) -> void:
		placed_events.append({"blanket": b, "removed": rem.duplicate()})
	)
	board_input.blanket_removed.connect(func(b: Blanket) -> void:
		removed_events.append(b)
	)
	board_input.drag_started.connect(func(c: Vector2i) -> void:
		started_cells.append(c)
	)
	board_input.drag_cancelled.connect(func() -> void:
		cancel_count[0] += 1
	)

	# 1) Drag places a blanket with the right rect, blanket_placed fires,
	#    preview_rect & preview_status update during drag and clear after release,
	#    AreaBadge visible during drag and hidden after.
	var p_0_0: Vector2 = _cell_to_input_local(view, board_input, Vector2i(0, 0))
	var p_1_1: Vector2 = _cell_to_input_local(view, board_input, Vector2i(1, 1))
	var p_1_2: Vector2 = _cell_to_input_local(view, board_input, Vector2i(1, 2))

	_send_touch_down(board_input, p_0_0)
	_check(
		started_cells.size() == 1 and started_cells[0] == Vector2i(0, 0),
		"drag_started fires with anchor cell on touch down"
	)
	_check(
		view.preview_rect == Rect2i(0, 0, 1, 1) and view.preview_status == DragLogicScript.Status.NO_CAT,
		"Touch down sets 1x1 preview_rect and NO_CAT preview_status on empty cell"
	)

	_send_drag(board_input, p_1_1)
	_check(
		view.preview_rect == Rect2i(0, 0, 2, 2) and view.preview_status == DragLogicScript.Status.OK,
		"Dragging over cat (1,1)=6 with area 4 sets preview_rect (0,0,2,2) and status OK"
	)
	_check(badge != null and badge.visible, "AreaBadge is visible during drag")

	_send_drag(board_input, p_1_2)
	_check(
		view.preview_rect == Rect2i(0, 0, 2, 3) and view.preview_status == DragLogicScript.Status.CORRECT,
		"Dragging to area 6 over cat (1,1)=6 sets preview_rect (0,0,2,3) and status CORRECT"
	)
	_check(badge != null and badge.visible, "AreaBadge stays visible when drag becomes CORRECT")

	_send_touch_up(board_input, p_1_2)
	_check(
		placed_events.size() == 1
		and (placed_events[0]["blanket"] as Blanket).rect == Rect2i(0, 0, 2, 3)
		and (placed_events[0]["removed"] as Array).is_empty(),
		"Drag release places blanket with exact rect (0,0,2,3) and emits blanket_placed"
	)
	var first_blanket: Blanket = state.blanket_at(Vector2i(1, 1))
	_check(
		first_blanket != null and first_blanket.rect == Rect2i(0, 0, 2, 3),
		"BoardState contains the placed blanket after drag release"
	)
	_check(
		view.preview_rect == Rect2i() and view.preview_status == DragLogicScript.Status.NONE,
		"preview_rect and preview_status are cleared after release"
	)
	_check(badge != null and not badge.visible, "AreaBadge is hidden after release")

	# 2) Tap on a blanket removes it and emits blanket_removed.
	_send_touch_down(board_input, p_1_1)
	_send_touch_up(board_input, p_1_1)
	_check(
		removed_events.size() == 1 and removed_events[0] == first_blanket,
		"Tap on an existing blanket emits blanket_removed with that blanket"
	)
	_check(
		state.blanket_at(Vector2i(1, 1)) == null and state.blankets.is_empty(),
		"Tap on an existing blanket removes it from BoardState"
	)
	_check(
		view.preview_rect == Rect2i() and view.preview_status == DragLogicScript.Status.NONE and badge != null and not badge.visible,
		"Preview and badge remain cleared after tap removal"
	)

	# 3) Tap on an empty cell does nothing (and tap on a non-1 cat does nothing).
	var placed_before_tap: int = placed_events.size()
	var removed_before_tap: int = removed_events.size()
	_send_touch_down(board_input, p_0_0)
	_send_touch_up(board_input, p_0_0)
	_check(
		state.blankets.is_empty()
		and placed_events.size() == placed_before_tap
		and removed_events.size() == removed_before_tap,
		"Tap on an empty cell places and removes nothing"
	)

	_send_touch_down(board_input, p_1_1) # cat with n=6
	_send_touch_up(board_input, p_1_1)
	_check(
		state.blankets.is_empty()
		and placed_events.size() == placed_before_tap
		and removed_events.size() == removed_before_tap,
		"Tap on a cat with number > 1 places nothing"
	)

	# 4) Overlap replace returns all replaced blankets in the blanket_placed signal.
	var p_1_0: Vector2 = _cell_to_input_local(view, board_input, Vector2i(1, 0))
	var p_0_1: Vector2 = _cell_to_input_local(view, board_input, Vector2i(0, 1))
	_send_touch_down(board_input, p_0_0)
	_send_drag(board_input, p_1_0)
	_send_touch_up(board_input, p_1_0)
	var b_top: Blanket = state.blanket_at(Vector2i(0, 0))

	_send_touch_down(board_input, p_0_1)
	_send_drag(board_input, p_1_1)
	_send_touch_up(board_input, p_1_1)
	var b_mid: Blanket = state.blanket_at(Vector2i(0, 1))

	placed_events.clear()
	_send_touch_down(board_input, p_0_0)
	_send_drag(board_input, p_1_2)
	_send_touch_up(board_input, p_1_2)
	var overlap_ok: bool = false
	if placed_events.size() == 1:
		var ev_placed: Blanket = placed_events[0]["blanket"] as Blanket
		var ev_removed: Array = placed_events[0]["removed"] as Array
		overlap_ok = (
			ev_placed.rect == Rect2i(0, 0, 2, 3)
			and ev_removed.size() == 2
			and ev_removed.has(b_top)
			and ev_removed.has(b_mid)
		)
	_check(
		overlap_ok and state.blankets.size() == 1,
		"Overlap replace returns both removed blankets in blanket_placed signal"
	)

	# 5) Multi-cat drag shows MULTI_CAT preview status and still places on release.
	state.clear()
	placed_events.clear()
	var p_2_2: Vector2 = _cell_to_input_local(view, board_input, Vector2i(2, 2))
	_send_touch_down(board_input, p_1_1) # cat (1,1)
	_send_drag(board_input, p_2_2) # also covers cat (2,2)
	_check(
		view.preview_status == DragLogicScript.Status.MULTI_CAT,
		"Dragging across two cats sets preview_status to MULTI_CAT"
	)
	_send_touch_up(board_input, p_2_2)
	_check(
		placed_events.size() == 1 and state.blankets.size() == 1 and state.blankets[0].rect == Rect2i(1, 1, 2, 2),
		"Multi-cat drag still places blanket on release"
	)

	# 6) Dragging far outside the board clamps to the grid edge.
	state.clear()
	placed_events.clear()
	_send_touch_down(board_input, p_2_2)
	_send_drag(board_input, Vector2(9999.0, 9999.0))
	_check(
		view.preview_rect == Rect2i(2, 2, 3, 3),
		"Dragging far past bottom-right clamps preview_rect to grid edge (4,4)"
	)
	_send_drag(board_input, Vector2(-9999.0, -9999.0))
	_check(
		view.preview_rect == Rect2i(0, 0, 3, 3),
		"Dragging far past top-left clamps preview_rect to grid edge (0,0)"
	)
	_send_touch_up(board_input, Vector2(-9999.0, -9999.0))
	_check(
		placed_events.size() == 1 and (placed_events[0]["blanket"] as Blanket).rect == Rect2i(0, 0, 3, 3),
		"Release after out-of-bounds drag places clamped rectangle"
	)

	# 7) Touch down outside the grid is ignored.
	state.clear()
	placed_events.clear()
	started_cells.clear()
	var outside_pos: Vector2 = view.layout.origin - Vector2(40.0, 40.0)
	_send_touch_down(board_input, outside_pos)
	_send_drag(board_input, p_1_1)
	_send_touch_up(board_input, p_1_1)
	_check(
		started_cells.is_empty()
		and placed_events.is_empty()
		and state.blankets.is_empty()
		and view.preview_rect == Rect2i()
		and badge != null
		and not badge.visible,
		"Touch down outside the grid is completely ignored"
	)

	# 8) Second finger (index 1) cancels active drag without placing.
	state.clear()
	placed_events.clear()
	cancel_count[0] = 0
	var p_3_3: Vector2 = _cell_to_input_local(view, board_input, Vector2i(3, 3))
	_send_touch_down(board_input, p_0_0, 0)
	_send_drag(board_input, p_1_1, 0)
	_check(view.preview_rect == Rect2i(0, 0, 2, 2) and badge != null and badge.visible, "First finger drag active before second finger arrives")
	_send_touch_down(board_input, p_3_3, 1)
	_check(
		cancel_count[0] == 1
		and view.preview_rect == Rect2i()
		and view.preview_status == DragLogicScript.Status.NONE
		and badge != null
		and not badge.visible,
		"Second finger (index 1) cancels drag, emits drag_cancelled, and clears preview/badge"
	)
	_send_drag(board_input, p_1_2, 0)
	_send_touch_up(board_input, p_1_2, 0)
	_check(
		placed_events.is_empty() and state.blankets.is_empty(),
		"Releasing finger 0 after index-1 cancel places nothing"
	)

	# 9) enabled = false ignores new input and cancels any active drag.
	state.clear()
	placed_events.clear()
	started_cells.clear()
	board_input.enabled = false
	_send_touch_down(board_input, p_0_0, 0)
	_send_drag(board_input, p_1_1, 0)
	_send_touch_up(board_input, p_1_1, 0)
	_check(
		started_cells.is_empty()
		and placed_events.is_empty()
		and state.blankets.is_empty()
		and view.preview_rect == Rect2i()
		and badge != null
		and not badge.visible,
		"enabled=false ignores touch down, drag, and release"
	)

	board_input.enabled = true
	cancel_count[0] = 0
	_send_touch_down(board_input, p_0_0, 0)
	_send_drag(board_input, p_1_1, 0)
	board_input.enabled = false
	_send_touch_up(board_input, p_1_1, 0)
	_check(
		cancel_count[0] == 1
		and placed_events.is_empty()
		and state.blankets.is_empty()
		and view.preview_rect == Rect2i()
		and badge != null
		and not badge.visible,
		"Setting enabled=false mid-drag cancels active drag without placing"
	)

	await _cleanup_rig(rig)


func _test_tap_one_cat_and_mystery_one_cat() -> void:
	var level: LevelData = LevelData.from_dict({
		"id": "test_one_cat",
		"width": 3,
		"height": 3,
		"tier": 1,
		"rows": [
			"...",
			"...",
			"...",
		],
		"cats": [
			{"x": 0, "y": 0, "n": 1},
			{"x": 2, "y": 2, "n": 1, "kind": "mystery"},
			{"x": 1, "y": 1, "n": 7},
		],
	})

	var rig: Dictionary = await _build_rig(level)
	var view: BoardView = rig["view"] as BoardView
	var board_input: BoardInputScript = rig["input"] as BoardInputScript
	var state: BoardState = rig["state"] as BoardState

	var placed_events: Array[Blanket] = []
	var removed_events: Array[Blanket] = []
	board_input.blanket_placed.connect(func(b: Blanket, _rem: Array) -> void:
		placed_events.append(b)
	)
	board_input.blanket_removed.connect(func(b: Blanket) -> void:
		removed_events.append(b)
	)

	# Tap normal number-1 cat -> places 1x1 blanket.
	var p_one: Vector2 = _cell_to_input_local(view, board_input, Vector2i(0, 0))
	_send_touch_down(board_input, p_one)
	_send_touch_up(board_input, p_one)
	_check(
		placed_events.size() == 1
		and placed_events[0].rect == Rect2i(0, 0, 1, 1)
		and state.blanket_at(Vector2i(0, 0)) != null
		and state.blanket_at(Vector2i(0, 0)).rect == Rect2i(0, 0, 1, 1),
		"Tap on a number-1 cat places a 1x1 blanket and emits blanket_placed"
	)

	# Tapping that same 1-cat again removes its blanket rather than re-placing.
	_send_touch_down(board_input, p_one)
	_send_touch_up(board_input, p_one)
	_check(
		removed_events.size() == 1
		and state.blanket_at(Vector2i(0, 0)) == null
		and placed_events.size() == 1,
		"Second tap on covered number-1 cat removes the blanket"
	)

	# Tap MYSTERY number-1 cat -> does NOT auto-place 1x1.
	var p_mystery: Vector2 = _cell_to_input_local(view, board_input, Vector2i(2, 2))
	_send_touch_down(board_input, p_mystery)
	_send_touch_up(board_input, p_mystery)
	_check(
		state.blanket_at(Vector2i(2, 2)) == null and placed_events.size() == 1,
		"Tap on a MYSTERY cat with number 1 does not place a 1x1 blanket"
	)

	await _cleanup_rig(rig)


func _test_obstacles_void_and_blocked_drag() -> void:
	var level: LevelData = LevelData.from_dict({
		"id": "test_obstacle_void",
		"width": 3,
		"height": 3,
		"tier": 1,
		"rows": [
			".#.",
			"...",
			".._",
		],
		"cats": [
			{"x": 0, "y": 0, "n": 3},
			{"x": 2, "y": 0, "n": 4},
		],
	})

	var rig: Dictionary = await _build_rig(level)
	var view: BoardView = rig["view"] as BoardView
	var board_input: BoardInputScript = rig["input"] as BoardInputScript
	var state: BoardState = rig["state"] as BoardState
	var badge: AreaBadgeScript = rig["badge"] as AreaBadgeScript

	var placed_count: Array[int] = [0]
	var started_count: Array[int] = [0]
	board_input.blanket_placed.connect(func(_b: Blanket, _rem: Array) -> void:
		placed_count[0] += 1
	)
	board_input.drag_started.connect(func(_c: Vector2i) -> void:
		started_count[0] += 1
	)

	# Touch down on obstacle (1,0) and void (2,2) are ignored.
	var p_obs: Vector2 = _cell_to_input_local(view, board_input, Vector2i(1, 0))
	_send_touch_down(board_input, p_obs)
	_send_drag(board_input, _cell_to_input_local(view, board_input, Vector2i(0, 0)))
	_send_touch_up(board_input, _cell_to_input_local(view, board_input, Vector2i(0, 0)))
	_check(started_count[0] == 0 and state.blankets.is_empty(), "Touch down on obstacle cell is ignored")

	var p_void: Vector2 = _cell_to_input_local(view, board_input, Vector2i(2, 2))
	_send_touch_down(board_input, p_void)
	_send_touch_up(board_input, p_void)
	_check(started_count[0] == 0 and state.blankets.is_empty(), "Touch down on void cell is ignored")

	# Dragging over obstacle (1,0) from (0,0) to (2,0) shows BLOCKED and places nothing.
	var p_0_0: Vector2 = _cell_to_input_local(view, board_input, Vector2i(0, 0))
	var p_2_0: Vector2 = _cell_to_input_local(view, board_input, Vector2i(2, 0))
	_send_touch_down(board_input, p_0_0)
	_send_drag(board_input, p_2_0)
	_check(
		view.preview_rect == Rect2i(0, 0, 3, 1) and view.preview_status == DragLogicScript.Status.BLOCKED,
		"Dragging over an obstacle sets preview_status to BLOCKED"
	)
	_check(badge != null and badge.visible, "AreaBadge is visible while dragging over obstacle")
	_send_touch_up(board_input, p_2_0)
	_check(
		placed_count[0] == 0
		and state.blankets.is_empty()
		and view.preview_rect == Rect2i()
		and view.preview_status == DragLogicScript.Status.NONE
		and badge != null
		and not badge.visible,
		"Releasing a drag over an obstacle places nothing and clears preview/badge"
	)

	await _cleanup_rig(rig)


func _test_offset_transform_and_focus_out_and_mouse_ignored() -> void:
	var level: LevelData = LevelData.from_dict({
		"id": "test_misc",
		"width": 3,
		"height": 3,
		"tier": 1,
		"rows": ["...", "...", "..."],
		"cats": [
			{"x": 0, "y": 0, "n": 3},
			{"x": 1, "y": 1, "n": 3},
			{"x": 2, "y": 2, "n": 3},
		],
	})

	var rig: Dictionary = await _build_rig(level)
	var view: BoardView = rig["view"] as BoardView
	var board_input: BoardInputScript = rig["input"] as BoardInputScript
	var state: BoardState = rig["state"] as BoardState

	var started_count: Array[int] = [0]
	var cancel_count: Array[int] = [0]
	var placed_count: Array[int] = [0]
	board_input.drag_started.connect(func(_c: Vector2i) -> void: started_count[0] += 1)
	board_input.drag_cancelled.connect(func() -> void: cancel_count[0] += 1)
	board_input.blanket_placed.connect(func(_b: Blanket, _rem: Array) -> void: placed_count[0] += 1)

	# Mouse events must be ignored (touch-only contract).
	var p_0_0: Vector2 = _cell_to_input_local(view, board_input, Vector2i(0, 0))
	var mouse_ev: InputEventMouseButton = InputEventMouseButton.new()
	mouse_ev.button_index = MOUSE_BUTTON_LEFT
	mouse_ev.pressed = true
	mouse_ev.position = p_0_0
	board_input._gui_input(mouse_ev)
	_check(started_count[0] == 0 and view.preview_rect == Rect2i(), "InputEventMouseButton is ignored by BoardInput")

	# Window focus out cancels an active drag without placing.
	var p_2_0: Vector2 = _cell_to_input_local(view, board_input, Vector2i(2, 0))
	_send_touch_down(board_input, p_0_0)
	_send_drag(board_input, p_2_0)
	board_input.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	_send_touch_up(board_input, p_2_0)
	_check(
		cancel_count[0] == 1 and placed_count[0] == 0 and state.blankets.is_empty() and view.preview_rect == Rect2i(),
		"NOTIFICATION_WM_WINDOW_FOCUS_OUT cancels active drag without placing"
	)

	# Coordinate conversion works via global transforms even if BoardView is offset from BoardInput.
	view.position = Vector2(32.0, 48.0)
	view.size = Vector2(600.0, 760.0)
	await process_frame
	await process_frame
	var off_0_0: Vector2 = _cell_to_input_local(view, board_input, Vector2i(0, 0))
	var off_2_0: Vector2 = _cell_to_input_local(view, board_input, Vector2i(2, 0))
	_send_touch_down(board_input, off_0_0)
	_send_drag(board_input, off_2_0)
	_send_touch_up(board_input, off_2_0)
	_check(
		placed_count[0] == 1 and state.blankets.size() == 1 and state.blankets[0].rect == Rect2i(0, 0, 3, 1),
		"BoardInput converts coordinates via global transforms when BoardView is offset"
	)

	await _cleanup_rig(rig)


func _test_input_sandbox_scene_instantiation() -> void:
	var packed: PackedScene = load("res://scenes/input_sandbox.tscn") as PackedScene
	_check(packed != null, "input_sandbox.tscn loads as PackedScene")
	if packed == null:
		return
	var inst: Control = packed.instantiate() as Control
	_check(inst != null, "input_sandbox.tscn instantiates as Control")
	if inst == null:
		return
	var sandbox_host: Control = Control.new()
	sandbox_host.name = "SandboxTestHost"
	sandbox_host.position = Vector2.ZERO
	sandbox_host.size = TEST_VIEWPORT_SIZE
	root.add_child(sandbox_host)
	sandbox_host.add_child(inst)
	await process_frame
	await process_frame
	var bv: BoardView = inst.get("board_view") as BoardView
	var bi: BoardInputScript = inst.get("board_input") as BoardInputScript
	_check(
		bv != null and bi != null and bv.state != null and bv.state.level != null and bv.state.level.id == "handmade_004",
		"input_sandbox loads handmade_004 into BoardView and hooks up BoardInput"
	)
	_check(
		bv != null and bi != null and bv.get_parent() == bi.get_parent() and bi.get_index() > bv.get_index(),
		"input_sandbox places BoardInput as a sibling on top of BoardView"
	)
	_check(
		bv != null and bi != null and bv.size.is_equal_approx(bi.size) and bv.position.is_equal_approx(bi.position),
		"input_sandbox gives BoardView and BoardInput matching rects inside the margin"
	)
	sandbox_host.queue_free()
	await process_frame


func _check(condition: bool, label: String) -> void:
	if condition:
		_passed += 1
		print("PASS: %s" % label)
	else:
		_failed += 1
		print("FAIL: %s" % label)
