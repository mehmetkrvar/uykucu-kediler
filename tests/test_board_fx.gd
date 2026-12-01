extends SceneTree

## Headless tests for Day 10 BoardView blanket animations, flash_invalid,
## BoardInput BLOCKED release hook, Haptics.invalid, idle _process gating,
## and SaveManager settings.reduce_motion path (via a temp save_path).
## Run: godot --headless --path . --script res://tests/test_board_fx.gd

const TEST_SAVE_PATH: String = "user://test_board_fx_save.json"
const TEST_VIEWPORT_SIZE: Vector2 = Vector2(700.0, 900.0)

const PLACE_MARGIN_SEC: float = 0.25
const REMOVE_MARGIN_SEC: float = 0.15
const REDUCE_WAIT_SEC: float = 0.22

var _passed: int = 0
var _failed: int = 0
var _temp_sm: Node = null


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_setup_temp_save_manager()
	if _temp_sm == null:
		_finish()
		return

	await _test_set_board_does_not_animate_and_idle_process_off()
	await _test_place_animation_starts_and_finishes()
	await _test_remove_keeps_ghost_with_puffs_then_clears()
	await _test_clear_four_blankets_animates_all_staggered()
	await _test_flash_invalid_direct_and_blocked_drag_release()
	await _test_undo_readding_blanket_animates()
	await _test_reduce_motion_path()

	_finish()


# ---------------------------------------------------------------------------
# Temp SaveManager isolation (never touches user://save.json)
# ---------------------------------------------------------------------------

func _setup_temp_save_manager() -> void:
	_delete_test_files()
	_remove_existing_node("GameState")
	_remove_existing_node("SaveManager")

	var sm_script: GDScript = load("res://scripts/autoload/save_manager.gd") as GDScript
	_check(sm_script != null, "Load save_manager.gd for isolated test SaveManager")
	if sm_script == null:
		return

	var sm: Node = sm_script.new() as Node
	sm.name = "SaveManager"
	sm.set("save_path", TEST_SAVE_PATH)
	root.add_child(sm)
	_temp_sm = sm
	_check(
		bool(sm.call("get_value", "settings.reduce_motion", true)) == false,
		"Temp SaveManager starts with settings.reduce_motion == false"
	)


func _remove_existing_node(node_name: String) -> void:
	var existing: Node = root.get_node_or_null(node_name)
	if existing != null:
		root.remove_child(existing)
		existing.free()


func _delete_test_files() -> void:
	if FileAccess.file_exists(TEST_SAVE_PATH):
		DirAccess.remove_absolute(TEST_SAVE_PATH)
	if FileAccess.file_exists(TEST_SAVE_PATH + ".tmp"):
		DirAccess.remove_absolute(TEST_SAVE_PATH + ".tmp")
	if FileAccess.file_exists(TEST_SAVE_PATH + ".bak"):
		DirAccess.remove_absolute(TEST_SAVE_PATH + ".bak")


# ---------------------------------------------------------------------------
# Board rig helpers
# ---------------------------------------------------------------------------

func _make_open_4x4_level() -> LevelData:
	return LevelData.from_dict({
		"id": "fx_open_4x4",
		"width": 4,
		"height": 4,
		"tier": 1,
		"rows": [
			"....",
			"....",
			"....",
			"....",
		],
		"cats": [
			{"x": 0, "y": 0, "n": 2},
			{"x": 2, "y": 0, "n": 2},
			{"x": 0, "y": 1, "n": 2},
			{"x": 2, "y": 1, "n": 2},
			{"x": 0, "y": 2, "n": 4},
			{"x": 2, "y": 2, "n": 4},
		],
	})


func _make_obstacle_3x3_level() -> LevelData:
	return LevelData.from_dict({
		"id": "fx_obstacle_3x3",
		"width": 3,
		"height": 3,
		"tier": 1,
		"rows": [
			".#.",
			"...",
			"...",
		],
		"cats": [
			{"x": 0, "y": 0, "n": 3},
			{"x": 2, "y": 0, "n": 5},
		],
	})


func _build_rig(level: LevelData, pre_place: Array[Rect2i] = []) -> Dictionary:
	var host: Control = Control.new()
	host.name = "FxTestHost"
	host.position = Vector2.ZERO
	host.size = TEST_VIEWPORT_SIZE
	root.add_child(host)

	var view: BoardView = BoardView.new()
	view.name = "BoardView"
	view.position = Vector2.ZERO
	view.size = TEST_VIEWPORT_SIZE
	host.add_child(view)

	var board_input: BoardInput = BoardInput.new()
	board_input.name = "BoardInput"
	board_input.position = Vector2.ZERO
	board_input.size = TEST_VIEWPORT_SIZE
	host.add_child(board_input)

	var state: BoardState = BoardState.new(level)
	for r: Rect2i in pre_place:
		state.place(r)

	view.set_board(state)
	board_input.setup(view)

	await process_frame
	await process_frame

	return {
		"host": host,
		"view": view,
		"input": board_input,
		"state": state,
	}


func _cleanup_rig(rig: Dictionary) -> void:
	var host: Node = rig.get("host") as Node
	if host != null and is_instance_valid(host):
		host.queue_free()
	await process_frame
	await process_frame


func _cell_to_input_local(view: BoardView, board_input: BoardInput, cell: Vector2i) -> Vector2:
	var view_local: Vector2 = view.layout.cell_rect(cell).get_center()
	var global_pos: Vector2 = view.get_global_transform_with_canvas() * view_local
	return board_input.get_global_transform_with_canvas().affine_inverse() * global_pos


func _send_touch(board_input: BoardInput, pos: Vector2, pressed: bool) -> void:
	var ev: InputEventScreenTouch = InputEventScreenTouch.new()
	ev.index = 0
	ev.pressed = pressed
	ev.position = pos
	board_input._gui_input(ev)


func _send_drag(board_input: BoardInput, pos: Vector2) -> void:
	var ev: InputEventScreenDrag = InputEventScreenDrag.new()
	ev.index = 0
	ev.position = pos
	board_input._gui_input(ev)


# ---------------------------------------------------------------------------
# Tests
# ---------------------------------------------------------------------------

func _test_set_board_does_not_animate_and_idle_process_off() -> void:
	var level: LevelData = _make_open_4x4_level()
	var pre: Array[Rect2i] = [
		Rect2i(0, 0, 2, 1),
		Rect2i(2, 0, 2, 1),
	]
	var rig: Dictionary = await _build_rig(level, pre)
	var view: BoardView = rig["view"] as BoardView
	var state: BoardState = rig["state"] as BoardState

	_check(
		not view.is_animating(),
		"set_board with pre-placed blankets does not start animations"
	)
	_check(
		not view.is_processing(),
		"BoardView _process is off when idle after set_board"
	)
	_check(
		view._place_anims.is_empty() and view._remove_ghosts.is_empty(),
		"set_board leaves place anims and remove ghosts empty"
	)

	# Trigger an animation, then verify set_board resets and stops processing cleanly.
	state.place(Rect2i(0, 1, 2, 1))
	_check(view.is_animating() and view.is_processing(), "Placing enables animation and processing before reset")
	view.set_board(state)
	await process_frame
	_check(
		not view.is_animating() and not view.is_processing(),
		"Calling set_board clears active animations and turns off processing"
	)

	await _cleanup_rig(rig)


func _test_place_animation_starts_and_finishes() -> void:
	var rig: Dictionary = await _build_rig(_make_open_4x4_level())
	var view: BoardView = rig["view"] as BoardView
	var state: BoardState = rig["state"] as BoardState

	_check(not view.is_animating() and not view.is_processing(), "Empty board starts idle with process off")

	state.place(Rect2i(0, 0, 2, 1))
	_check(
		view.is_animating() and view.is_processing() and view._place_anims.size() == 1,
		"Placing a blanket starts place animation and enables processing"
	)

	await create_timer(0.08).timeout
	_check(
		view.is_animating() and view.is_processing(),
		"Place animation is still running mid-duration"
	)

	await create_timer(BoardView.PLACE_ANIM_SEC + PLACE_MARGIN_SEC).timeout
	_check(
		not view.is_animating() and view._place_anims.is_empty(),
		"Place animation finishes after PLACE_ANIM_SEC plus margin"
	)
	_check(
		not view.is_processing(),
		"Processing turns off once place animation finishes"
	)

	await _cleanup_rig(rig)


func _test_remove_keeps_ghost_with_puffs_then_clears() -> void:
	var rig: Dictionary = await _build_rig(_make_open_4x4_level(), [Rect2i(0, 0, 2, 2)])
	var view: BoardView = rig["view"] as BoardView
	var state: BoardState = rig["state"] as BoardState

	var b: Blanket = state.blanket_at(Vector2i(0, 0))
	_check(b != null and not view.is_animating(), "Pre-placed blanket ready for remove test")
	if b == null:
		await _cleanup_rig(rig)
		return

	state.remove(b)
	_check(
		state.blankets.is_empty() and view.is_animating() and view.is_processing(),
		"Removing a blanket starts animation and enables processing"
	)
	_check(view._remove_ghosts.size() == 1, "Removing a blanket keeps one remove ghost")
	if view._remove_ghosts.size() == 1:
		var ghost: RefCounted = view._remove_ghosts[0]
		var g_rect: Rect2i = ghost.get("rect") as Rect2i
		var g_color: int = int(ghost.get("color_index"))
		var puff_count: int = (ghost.get("puff_origins") as PackedVector2Array).size()
		_check(
			g_rect == b.rect and g_color == b.color_index and puff_count >= 6 and puff_count <= 8,
			"Remove ghost preserves rect/color and spawns 6-8 puff circles (%d)" % puff_count
		)

	await create_timer(0.08).timeout
	_check(
		view.is_animating() and view._remove_ghosts.size() == 1,
		"Remove ghost remains active mid-animation"
	)

	await create_timer(BoardView.REMOVE_ANIM_SEC + REMOVE_MARGIN_SEC).timeout
	_check(
		not view.is_animating() and view._remove_ghosts.is_empty() and not view.is_processing(),
		"Remove ghost clears after REMOVE_ANIM_SEC plus margin and turns off processing"
	)

	await _cleanup_rig(rig)


func _test_clear_four_blankets_animates_all_staggered() -> void:
	var initial_rects: Array[Rect2i] = [
		Rect2i(0, 0, 2, 1),
		Rect2i(2, 0, 2, 1),
		Rect2i(0, 1, 2, 1),
		Rect2i(2, 1, 2, 1),
	]
	var rig: Dictionary = await _build_rig(_make_open_4x4_level(), initial_rects)
	var view: BoardView = rig["view"] as BoardView
	var state: BoardState = rig["state"] as BoardState

	_check(state.blankets.size() == 4 and not view.is_animating(), "4 pre-placed blankets start idle")

	state.clear()
	_check(
		state.blankets.is_empty() and view.is_animating() and view.is_processing(),
		"clear() of 4 blankets starts animating and enables processing"
	)
	_check(view._remove_ghosts.size() == 4, "clear() of 4 blankets spawns 4 remove ghosts")

	var stagger_ok: bool = view._remove_ghosts.size() == 4
	if stagger_ok:
		for i: int in range(4):
			var g: RefCounted = view._remove_ghosts[i]
			var expected_elapsed: float = -float(i) * 0.03
			if not is_equal_approx(float(g.get("elapsed")), expected_elapsed):
				stagger_ok = false
	_check(stagger_ok, "clear() staggers the 4 ghosts by 0.03 s each")

	await create_timer(BoardView.REMOVE_ANIM_SEC + 4.0 * 0.03 + 0.20).timeout
	_check(
		not view.is_animating() and view._remove_ghosts.is_empty() and not view.is_processing(),
		"All 4 staggered clear ghosts finish cleanly and turn off processing"
	)

	await _cleanup_rig(rig)


func _test_flash_invalid_direct_and_blocked_drag_release() -> void:
	var rig: Dictionary = await _build_rig(_make_obstacle_3x3_level())
	var view: BoardView = rig["view"] as BoardView
	var board_input: BoardInput = rig["input"] as BoardInput
	var state: BoardState = rig["state"] as BoardState

	# Direct flash_invalid call
	view.flash_invalid(Rect2i(0, 0, 3, 1))
	_check(
		view.is_animating() and view.is_processing() and view._invalid_flashes.size() == 1,
		"flash_invalid starts animation and enables processing"
	)
	await create_timer(0.08).timeout
	_check(view.is_animating(), "flash_invalid remains active mid-fade")

	await create_timer(0.45).timeout
	_check(
		not view.is_animating() and view._invalid_flashes.is_empty() and not view.is_processing(),
		"flash_invalid finishes after 0.35 s plus margin and turns off processing"
	)

	# BoardInput release with status BLOCKED triggers view.flash_invalid + Haptics.invalid
	Haptics.invalid()
	var p_0_0: Vector2 = _cell_to_input_local(view, board_input, Vector2i(0, 0))
	var p_2_0: Vector2 = _cell_to_input_local(view, board_input, Vector2i(2, 0))
	_send_touch(board_input, p_0_0, true)
	_send_drag(board_input, p_2_0)
	_check(
		view.preview_status == DragLogic.Status.BLOCKED,
		"Drag across obstacle reaches BLOCKED status before release"
	)
	_send_touch(board_input, p_2_0, false)
	_check(
		state.blankets.is_empty() and view.is_animating() and view.is_processing() and view._invalid_flashes.size() == 1,
		"Releasing BLOCKED drag triggers flash_invalid on BoardView without placing"
	)

	await create_timer(0.50).timeout
	_check(
		not view.is_animating() and not view.is_processing(),
		"BLOCKED drag flash_invalid finishes and turns off processing"
	)

	await _cleanup_rig(rig)


func _test_undo_readding_blanket_animates() -> void:
	var rig: Dictionary = await _build_rig(_make_open_4x4_level())
	var view: BoardView = rig["view"] as BoardView
	var state: BoardState = rig["state"] as BoardState
	var undo_stack: UndoStack = UndoStack.new(state)

	var replaced: Array[Blanket] = state.place(Rect2i(0, 0, 2, 1))
	var b: Blanket = state.blanket_at(Vector2i(0, 0))
	_check(b != null, "Placed blanket for undo test")
	if b == null:
		await _cleanup_rig(rig)
		return
	undo_stack.record_place(b, replaced)
	await create_timer(BoardView.PLACE_ANIM_SEC + PLACE_MARGIN_SEC).timeout
	_check(not view.is_animating(), "Initial placement finished before removal")

	state.remove(b)
	undo_stack.record_remove(b)
	await create_timer(BoardView.REMOVE_ANIM_SEC + REMOVE_MARGIN_SEC).timeout
	_check(
		state.blankets.is_empty() and not view.is_animating() and not view.is_processing(),
		"Removal finished and idle before undo"
	)

	var undone: bool = undo_stack.undo()
	_check(
		undone and state.blanket_at(Vector2i(0, 0)) == b,
		"Undo restores the exact removed Blanket object"
	)
	_check(
		view.is_animating() and view.is_processing() and view._place_anims.size() == 1,
		"Undo re-adding a blanket triggers place animation and enables processing"
	)

	await create_timer(BoardView.PLACE_ANIM_SEC + PLACE_MARGIN_SEC).timeout
	_check(
		not view.is_animating() and not view.is_processing(),
		"Undo re-add animation finishes cleanly and turns off processing"
	)

	await _cleanup_rig(rig)


func _test_reduce_motion_path() -> void:
	_temp_sm.call("set_value", "settings.reduce_motion", true)
	_check(
		bool(_temp_sm.call("get_value", "settings.reduce_motion", false)) == true,
		"Temp SaveManager sets settings.reduce_motion == true"
	)

	var rig: Dictionary = await _build_rig(_make_open_4x4_level())
	var view: BoardView = rig["view"] as BoardView
	var state: BoardState = rig["state"] as BoardState

	# Reduce motion place: quick 0.12 s fade in (finishes well before normal PLACE_ANIM_SEC 0.30 s)
	state.place(Rect2i(0, 0, 2, 1))
	var placed_b: Blanket = state.blanket_at(Vector2i(0, 0))
	var place_reduced_ok: bool = false
	if placed_b != null and view._place_anims.has(placed_b.get_instance_id()):
		var p_anim: RefCounted = view._place_anims[placed_b.get_instance_id()]
		place_reduced_ok = bool(p_anim.get("reduce_motion"))
	_check(
		view.is_animating() and view.is_processing() and place_reduced_ok,
		"reduce_motion place starts quick fade-in animation"
	)

	await create_timer(REDUCE_WAIT_SEC).timeout
	_check(
		not view.is_animating() and not view.is_processing(),
		"reduce_motion place finishes in ~0.12 s (before normal 0.3 s)"
	)

	# Reduce motion remove: quick 0.12 s fade out, no puff circles
	state.remove(placed_b)
	var remove_reduced_ok: bool = false
	if view._remove_ghosts.size() == 1:
		var ghost: RefCounted = view._remove_ghosts[0]
		var puffs: PackedVector2Array = ghost.get("puff_origins") as PackedVector2Array
		remove_reduced_ok = bool(ghost.get("reduce_motion")) and puffs.is_empty()
	_check(
		view.is_animating() and view.is_processing() and remove_reduced_ok,
		"reduce_motion remove starts quick fade-out with no puff cloud"
	)

	await create_timer(REDUCE_WAIT_SEC).timeout
	_check(
		not view.is_animating() and not view.is_processing(),
		"reduce_motion remove finishes in ~0.12 s and turns off processing"
	)

	# Reduce motion clear of 4 blankets: no puff, no stagger, finishes within ~0.12 s
	state.place(Rect2i(0, 0, 2, 1))
	state.place(Rect2i(2, 0, 2, 1))
	state.place(Rect2i(0, 1, 2, 1))
	state.place(Rect2i(2, 1, 2, 1))
	await create_timer(REDUCE_WAIT_SEC).timeout

	state.clear()
	var clear_reduced_ok: bool = view._remove_ghosts.size() == 4
	if clear_reduced_ok:
		for g: RefCounted in view._remove_ghosts:
			var puffs: PackedVector2Array = g.get("puff_origins") as PackedVector2Array
			if not bool(g.get("reduce_motion")) or not puffs.is_empty() or not is_equal_approx(float(g.get("elapsed")), 0.0):
				clear_reduced_ok = false
	_check(clear_reduced_ok, "reduce_motion clear of 4 blankets fades all without puffs or stagger")

	await create_timer(REDUCE_WAIT_SEC).timeout
	_check(
		not view.is_animating() and not view.is_processing(),
		"reduce_motion clear finishes cleanly and turns off processing"
	)

	await _cleanup_rig(rig)


# ---------------------------------------------------------------------------
# Reporting / cleanup
# ---------------------------------------------------------------------------

func _check(condition: bool, label: String) -> void:
	if condition:
		_passed += 1
		print("PASS: %s" % label)
	else:
		_failed += 1
		print("FAIL: %s" % label)


func _finish() -> void:
	_remove_existing_node("SaveManager")
	_temp_sm = null
	_delete_test_files()
	if FileAccess.file_exists(TEST_SAVE_PATH):
		_failed += 1
		print("FAIL: Cleanup temp test save file")
	else:
		_passed += 1
		print("PASS: Cleanup temp test save file")
	print("Board fx tests finished: %d passed, %d failed" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)
