extends SceneTree

## Day 12 headless tests for PamukView and BoardView hint / help visuals
## (hint_rect, hint_cat, show_mistakes, sure_glow).
## Uses a SaveManager on a temporary save_path (never touches user://save.json).
## Run: godot --headless --path . --script res://tests/test_pamuk.gd

const PamukViewScript = preload("res://scripts/board/pamuk_view.gd")
const BoardViewScript = preload("res://scripts/board/board_view.gd")
const LevelDataScript = preload("res://scripts/core/level_data.gd")
const BoardStateScript = preload("res://scripts/core/board_state.gd")
const BlanketScript = preload("res://scripts/core/blanket.gd")
const SaveManagerScript = preload("res://scripts/autoload/save_manager.gd")

const TEST_SAVE_PATH: String = "user://test_pamuk_save.json"
const HOST_SIZE: Vector2 = Vector2(720.0, 1280.0)

var _passed: int = 0
var _failed: int = 0
var _host: Control = null
var _sm: Node = null


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_delete_test_files()
	_install_test_save_manager()

	_host = Control.new()
	_host.name = "PamukTestHost"
	_host.size = HOST_SIZE
	root.add_child(_host)

	# Let initial loading frames pass so frame deltas match wall-clock time.
	for i: int in range(3):
		await process_frame

	await _test_pamuk_walk_to_arrived()
	await _test_pamuk_say_and_hide()
	await _test_pamuk_reduce_motion()
	await _test_board_hint_rect_and_cat()
	await _test_board_show_mistakes()
	await _test_board_sure_glow()

	_finish()


# --- Setup & helpers -------------------------------------------------------------------------

func _install_test_save_manager() -> void:
	_remove_existing_node("GameState")
	_remove_existing_node("SaveManager")
	var sm: Node = SaveManagerScript.new() as Node
	sm.name = "SaveManager"
	sm.set("save_path", TEST_SAVE_PATH)
	root.add_child(sm)
	_sm = sm
	_check(str(_sm.get("save_path")) == TEST_SAVE_PATH, "Temp SaveManager uses isolated save_path")


func _set_reduce_motion(on: bool) -> void:
	if _sm != null:
		_sm.call("set_value", "settings.reduce_motion", on)


func _wait(sec: float) -> void:
	await create_timer(sec).timeout


func _wait_until(cond: Callable, timeout_ms: int) -> void:
	var t0: int = Time.get_ticks_msec()
	while not bool(cond.call()) and Time.get_ticks_msec() - t0 < timeout_ms:
		await process_frame


func _make_small_3x3_level() -> LevelDataScript:
	# Hand-built 3x3 level:
	# - (0,0) n=2: only (0,0,2,1) fits at start -> SURE!
	# - (0,1) n=2: (0,1,2,1) and (0,1,1,2) -> 2 candidates
	# - (2,0) n=2: (1,0,2,1) and (2,0,1,2) -> 2 candidates
	# - (1,2) n=3: (0,2,3,1) and (1,0,1,3) -> 2 candidates
	return LevelDataScript.from_dict({
		"id": "test_pamuk_3x3",
		"width": 3,
		"height": 3,
		"tier": 1,
		"rows": [
			"...",
			"...",
			"...",
		],
		"cats": [
			{"x": 0, "y": 0, "n": 2, "kind": "normal"},
			{"x": 0, "y": 1, "n": 2, "kind": "normal"},
			{"x": 2, "y": 0, "n": 2, "kind": "normal"},
			{"x": 1, "y": 2, "n": 3, "kind": "normal"},
		],
		"solution": [
			{"x": 0, "y": 0, "w": 2, "h": 1},
			{"x": 0, "y": 1, "w": 2, "h": 1},
			{"x": 2, "y": 0, "w": 1, "h": 2},
			{"x": 0, "y": 2, "w": 3, "h": 1},
		],
	})


func _make_4x3_with_fixed_level() -> LevelDataScript:
	# Valid 4x3 level with one fixed SLEEPY blanket (0,0,2,1) and three normal cats.
	return LevelDataScript.from_dict({
		"id": "test_pamuk_4x3_fixed",
		"width": 4,
		"height": 3,
		"tier": 1,
		"rows": [
			"....",
			"....",
			"....",
		],
		"cats": [
			{"x": 0, "y": 0, "n": 2, "kind": "sleepy"},
			{"x": 2, "y": 0, "n": 2, "kind": "normal"},
			{"x": 0, "y": 1, "n": 4, "kind": "normal"},
			{"x": 3, "y": 2, "n": 4, "kind": "normal"},
		],
		"fixed": [
			{"x": 0, "y": 0, "w": 2, "h": 1},
		],
		"solution": [
			{"x": 0, "y": 0, "w": 2, "h": 1},
			{"x": 2, "y": 0, "w": 2, "h": 1},
			{"x": 0, "y": 1, "w": 2, "h": 2},
			{"x": 2, "y": 1, "w": 2, "h": 2},
		],
	})


func _same_cell_set(actual: Array[Vector2i], expected: Array[Vector2i]) -> bool:
	if actual.size() != expected.size():
		return false
	for p: Vector2i in expected:
		if not actual.has(p):
			return false
	return true


# --- PamukView tests -------------------------------------------------------------------------

func _test_pamuk_walk_to_arrived() -> void:
	_set_reduce_motion(false)
	var pamuk: PamukViewScript = PamukViewScript.new()
	pamuk.name = "PamukWalkTest"
	_host.add_child(pamuk)
	await process_frame

	_check(not pamuk.is_shown(), "Pamuk: initially is_shown() is false")
	_check(not pamuk.visible, "Pamuk: initially hidden")
	_check(pamuk.mouse_filter == Control.MOUSE_FILTER_IGNORE, "Pamuk: mouse_filter is IGNORE")
	_check(not pamuk.is_processing(), "Pamuk: _process off when hidden")

	var arrived_count: Array[int] = [0]
	pamuk.arrived.connect(func() -> void: arrived_count[0] += 1)

	var target: Vector2 = Vector2(240.0, 260.0)
	var look_at: Vector2 = Vector2(420.0, 420.0)
	pamuk.walk_to(target, look_at)

	_check(pamuk.is_shown(), "Pamuk walk_to: is_shown() true immediately")
	_check(pamuk.visible, "Pamuk walk_to: visible immediately")
	_check(pamuk.is_walking(), "Pamuk walk_to: starts hopping along path")
	_check(pamuk.is_processing(), "Pamuk walk_to: _process runs while walking")
	_check(arrived_count[0] == 0, "Pamuk walk_to: arrived not emitted before finishing walk")

	await _wait_until(func() -> bool: return arrived_count[0] > 0, 2500)
	_check(arrived_count[0] == 1, "Pamuk walk_to: emits arrived signal once")
	_check(not pamuk.is_walking(), "Pamuk walk_to: not walking after arrival")
	_check(pamuk.current_position().distance_to(target) < 1.0, "Pamuk walk_to: landed at target position")
	var gaze: Vector2 = pamuk.look_direction()
	_check(gaze.x > 0.0 and gaze.y > 0.0, "Pamuk walk_to: looks toward look_at_local")

	await _wait(0.2)
	_check(arrived_count[0] == 1, "Pamuk walk_to: arrived does not fire twice")

	pamuk.queue_free()
	await process_frame


func _test_pamuk_say_and_hide() -> void:
	_set_reduce_motion(false)
	var pamuk: PamukViewScript = PamukViewScript.new()
	pamuk.name = "PamukSayHideTest"
	_host.add_child(pamuk)
	await process_frame

	_check(not pamuk.is_shown(), "Pamuk say/hide: starts hidden")
	pamuk.say("These squares surely belong to this cat.")
	_check(pamuk.is_shown(), "Pamuk say: toggles is_shown() to true")
	_check(pamuk.visible, "Pamuk say: becomes visible")
	_check(pamuk.speech_text() == "These squares surely belong to this cat.", "Pamuk say: stores bubble text")

	pamuk.hide_pamuk()
	_check(not pamuk.is_shown(), "Pamuk hide_pamuk: toggles is_shown() to false immediately")
	_check(pamuk.speech_text().is_empty(), "Pamuk hide_pamuk: clears speech text")
	await _wait(0.4)
	_check(not pamuk.visible, "Pamuk hide_pamuk: hidden after fade out")
	_check(not pamuk.is_processing(), "Pamuk hide_pamuk: _process stops after hiding")

	# Cancelling mid-walk must suppress arrived.
	var cancelled_arrivals: Array[int] = [0]
	pamuk.arrived.connect(func() -> void: cancelled_arrivals[0] += 1)
	pamuk.walk_to(Vector2(300.0, 320.0), Vector2(460.0, 420.0))
	await _wait(0.1)
	pamuk.hide_pamuk()
	_check(not pamuk.is_shown() and not pamuk.is_walking(), "Pamuk hide_pamuk mid-walk: stops walking immediately")
	await _wait(0.9)
	_check(cancelled_arrivals[0] == 0, "Pamuk hide_pamuk mid-walk: arrived is not emitted")
	_check(not pamuk.visible and not pamuk.is_processing(), "Pamuk hide_pamuk mid-walk: hidden and idle")

	pamuk.queue_free()
	await process_frame


func _test_pamuk_reduce_motion() -> void:
	_set_reduce_motion(true)
	_check(bool(_sm.call("get_value", "settings.reduce_motion", false)), "reduce_motion enabled via temp SaveManager")

	var pamuk: PamukViewScript = PamukViewScript.new()
	pamuk.name = "PamukReduceMotionTest"
	_host.add_child(pamuk)
	await process_frame

	var arrived_count: Array[int] = [0]
	pamuk.arrived.connect(func() -> void: arrived_count[0] += 1)

	var target: Vector2 = Vector2(280.0, 260.0)
	var look_at: Vector2 = Vector2(180.0, 380.0)
	pamuk.walk_to(target, look_at)

	_check(pamuk.is_shown() and pamuk.visible, "Pamuk reduce_motion: shown immediately on walk_to")
	_check(not pamuk.is_walking(), "Pamuk reduce_motion: no hop walk")
	_check(pamuk.current_position().distance_to(target) < 1.0, "Pamuk reduce_motion: placed directly at target")
	_check(is_zero_approx(float(pamuk.get("_hop_y"))), "Pamuk reduce_motion: zero hop offset")

	await _wait_until(func() -> bool: return arrived_count[0] > 0, 1200)
	_check(arrived_count[0] == 1, "Pamuk reduce_motion: emits arrived after quick fade")
	_check(not pamuk.is_processing(), "Pamuk reduce_motion: _process off once appeared (no idle tail swish)")

	pamuk.say("This cat has only one spot left.")
	_check(pamuk.is_shown() and pamuk.visible, "Pamuk reduce_motion: say keeps Pamuk visible")
	_check(not pamuk.is_processing(), "Pamuk reduce_motion: say does not start idle _process")

	pamuk.hide_pamuk()
	_check(not pamuk.is_shown() and not pamuk.visible and not pamuk.is_processing(), "Pamuk reduce_motion: hide_pamuk hides instantly")

	pamuk.queue_free()
	await process_frame
	_set_reduce_motion(false)


# --- BoardView tests -------------------------------------------------------------------------

func _test_board_hint_rect_and_cat() -> void:
	_set_reduce_motion(false)
	var level: LevelDataScript = _make_small_3x3_level()
	var state: BoardStateScript = BoardStateScript.new(level)

	var view: BoardViewScript = BoardViewScript.new()
	view.name = "BoardHintTest"
	view.size = Vector2(600.0, 600.0)
	_host.add_child(view)
	view.set_board(state)
	await process_frame

	_check(view.hint_rect == Rect2i(), "BoardView hint: hint_rect starts empty")
	_check(view.hint_cat == Vector2i(-1, -1), "BoardView hint: hint_cat starts (-1, -1)")
	_check(not view.is_processing(), "BoardView hint: _process off when idle")

	var reqs_before: int = int(view.get("_redraw_requests"))
	view.hint_rect = Rect2i(0, 0, 2, 1)
	_check(view.hint_rect == Rect2i(0, 0, 2, 1), "BoardView hint: hint_rect updated")
	_check(int(view.get("_redraw_requests")) > reqs_before, "BoardView hint: setting hint_rect queues redraw")
	_check(view.is_processing(), "BoardView hint: _process runs for gentle hint_rect pulse")

	await _wait(0.1)
	_check(float(view.get("_hint_pulse_time")) > 0.0, "BoardView hint: pulse advances while hint_rect is active")

	var reqs_cat: int = int(view.get("_redraw_requests"))
	view.hint_cat = Vector2i(0, 0)
	_check(view.hint_cat == Vector2i(0, 0), "BoardView hint: hint_cat updated")
	_check(int(view.get("_redraw_requests")) > reqs_cat, "BoardView hint: setting hint_cat queues redraw")

	var reqs_clear: int = int(view.get("_redraw_requests"))
	view.hint_rect = Rect2i()
	view.hint_cat = Vector2i(-1, -1)
	_check(view.hint_rect == Rect2i() and view.hint_cat == Vector2i(-1, -1), "BoardView hint: hint_rect and hint_cat cleared")
	_check(int(view.get("_redraw_requests")) > reqs_clear, "BoardView hint: clearing hints queues redraw")
	_check(not view.is_processing(), "BoardView hint: _process stops when hints are cleared")

	# With reduce_motion enabled, hint_rect / hint_cat still queue redraw without starting _process.
	_set_reduce_motion(true)
	var reqs_rm: int = int(view.get("_redraw_requests"))
	view.hint_rect = Rect2i(0, 0, 2, 1)
	view.hint_cat = Vector2i(0, 0)
	_check(int(view.get("_redraw_requests")) > reqs_rm, "BoardView hint (reduce_motion): queues redraw")
	_check(not view.is_processing(), "BoardView hint (reduce_motion): stays static with _process off")
	view.hint_rect = Rect2i()
	view.hint_cat = Vector2i(-1, -1)
	_set_reduce_motion(false)

	view.queue_free()
	await process_frame


func _test_board_show_mistakes() -> void:
	_set_reduce_motion(false)
	var level: LevelDataScript = _make_4x3_with_fixed_level()
	_check(level.validate().is_empty(), "Mistakes test level passes validate()")
	var state: BoardStateScript = BoardStateScript.new(level)

	var view: BoardViewScript = BoardViewScript.new()
	view.name = "BoardMistakesTest"
	view.size = Vector2(600.0, 500.0)
	_host.add_child(view)
	view.set_board(state)
	view.show_mistakes = true
	await process_frame

	var fixed_b: BlanketScript = state.blanket_at(Vector2i(0, 0))
	_check(fixed_b != null and fixed_b.fixed, "show_mistakes: fixed SLEEPY blanket exists")
	_check(not view.is_mistake_marked(fixed_b), "show_mistakes: fixed blanket is never marked initially")

	# Place one correct blanket (in solution) and one wrong blanket (not in solution).
	state.place(Rect2i(2, 0, 2, 1))
	state.place(Rect2i(0, 1, 3, 1))
	var right_b: BlanketScript = state.blanket_at(Vector2i(2, 0))
	var wrong_b: BlanketScript = state.blanket_at(Vector2i(0, 1))
	_check(right_b != null and wrong_b != null, "show_mistakes: correct and wrong blankets placed")
	_check(not view.is_mistake_marked(wrong_b), "show_mistakes: wrong blanket not marked immediately")
	_check(not view.is_mistake_marked(right_b), "show_mistakes: correct blanket not marked immediately")

	# Before 1.5 s: still not marked, and _process is already idle after 0.4 s place animation.
	await _wait(0.6)
	_check(not view.is_mistake_marked(wrong_b), "show_mistakes: wrong blanket not marked before 1.5 s (at 0.6 s)")
	_check(not view.is_mistake_marked(right_b), "show_mistakes: correct blanket not marked at 0.6 s")
	_check(not view.is_mistake_marked(fixed_b), "show_mistakes: fixed blanket not marked at 0.6 s")
	_check(not view.is_processing(), "show_mistakes: _process is off while waiting on mistake timer")

	# Past 1.5 s: only the wrong blanket is marked.
	await _wait(1.1)
	_check(view.is_mistake_marked(wrong_b), "show_mistakes: wrong blanket marked after 1.5 s")
	_check(not view.is_mistake_marked(right_b), "show_mistakes: correct blanket stays unmarked after 1.5 s")
	_check(not view.is_mistake_marked(fixed_b), "show_mistakes: fixed blanket stays unmarked after 1.5 s")
	_check(not view.is_processing(), "show_mistakes: _process stays off after marking mistake")

	# Removing the wrong blanket clears its mistake state.
	state.remove(wrong_b)
	_check(not view.is_mistake_marked(wrong_b), "show_mistakes: removing wrong blanket clears mark")

	# With show_mistakes = false, wrong blankets are never marked until toggled back on.
	view.show_mistakes = false
	state.place(Rect2i(0, 1, 3, 1))
	var wrong_b2: BlanketScript = state.blanket_at(Vector2i(0, 1))
	await _wait(1.65)
	_check(not view.is_mistake_marked(wrong_b2), "show_mistakes=false: wrong blanket stays unmarked after 1.5 s")
	view.show_mistakes = true
	_check(view.is_mistake_marked(wrong_b2), "show_mistakes toggled true after 1.5 s: marks existing wrong blanket")

	view.queue_free()
	await process_frame


func _test_board_sure_glow() -> void:
	_set_reduce_motion(false)
	var level: LevelDataScript = _make_small_3x3_level()
	_check(level.validate().is_empty(), "Sure glow 3x3 test level passes validate()")
	var state: BoardStateScript = BoardStateScript.new(level)

	var view: BoardViewScript = BoardViewScript.new()
	view.name = "BoardSureGlowTest"
	view.size = Vector2(600.0, 600.0)
	_host.add_child(view)
	view.set_board(state)
	view.sure_glow = true
	await process_frame

	# Initial board: only (0,0) has 1 candidate ((0,0,2,1)).
	var initial_sure: Array[Vector2i] = view.sure_glow_cats()
	_check(
		_same_cell_set(initial_sure, [Vector2i(0, 0)]),
		"sure_glow: initial sure set is {(0,0)} (got %s)" % str(initial_sure)
	)
	_check(not view.is_processing(), "sure_glow: does not run _process when board is idle")

	# Caching check: redrawing frames does NOT recompute sure_glow.
	var recomputes_before: int = int(view.get("_sure_glow_recompute_count"))
	view.queue_redraw()
	await process_frame
	await process_frame
	_check(
		int(view.get("_sure_glow_recompute_count")) == recomputes_before,
		"sure_glow: cached across frames without recomputing"
	)

	# Place (0,0,2,1): (0,0) is now covered; (2,0) loses (1,0,2,1) and (1,2) loses (1,0,1,3).
	state.place(Rect2i(0, 0, 2, 1))
	_check(
		int(view.get("_sure_glow_recompute_count")) == recomputes_before + 1,
		"sure_glow: recomputes once on state.changed"
	)
	var after_place_1: Array[Vector2i] = view.sure_glow_cats()
	_check(
		_same_cell_set(after_place_1, [Vector2i(2, 0), Vector2i(1, 2)]),
		"sure_glow: after placing (0,0,2,1), sure set is {(2,0), (1,2)} (got %s)" % str(after_place_1)
	)

	# Place (0,2,3,1): (1,2) is covered; (0,1) loses (0,1,1,2) leaving only (0,1,2,1).
	state.place(Rect2i(0, 2, 3, 1))
	var after_place_2: Array[Vector2i] = view.sure_glow_cats()
	_check(
		_same_cell_set(after_place_2, [Vector2i(0, 1), Vector2i(2, 0)]),
		"sure_glow: after placing (0,2,3,1), sure set is {(0,1), (2,0)} (got %s)" % str(after_place_2)
	)

	# Finish placing the last two blankets -> sure set is empty.
	state.place(Rect2i(0, 1, 2, 1))
	state.place(Rect2i(2, 0, 1, 2))
	_check(view.sure_glow_cats().is_empty(), "sure_glow: empty when all cats are covered")

	# Removing (2,0,1,2) restores (2,0) as the sole sure cat.
	var last_b: BlanketScript = state.blanket_at(Vector2i(2, 0))
	state.remove(last_b)
	var after_remove: Array[Vector2i] = view.sure_glow_cats()
	_check(
		_same_cell_set(after_remove, [Vector2i(2, 0)]),
		"sure_glow: removing (2,0,1,2) updates sure set to {(2,0)} (got %s)" % str(after_remove)
	)

	# Disabling sure_glow clears the active set.
	view.sure_glow = false
	_check(view.sure_glow_cats().is_empty(), "sure_glow=false: clears cached glow set")

	view.queue_free()
	await process_frame


# --- Cleanup & reporting ---------------------------------------------------------------------

func _remove_existing_node(node_name: String) -> void:
	var existing: Node = root.get_node_or_null(node_name)
	if existing != null:
		root.remove_child(existing)
		existing.free()


func _delete_test_files() -> void:
	for suffix: String in ["", ".tmp", ".bak"]:
		if FileAccess.file_exists(TEST_SAVE_PATH + suffix):
			DirAccess.remove_absolute(TEST_SAVE_PATH + suffix)


func _check(condition: bool, label: String) -> void:
	if condition:
		_passed += 1
		print("PASS: %s" % label)
	else:
		_failed += 1
		print("FAIL: %s" % label)


func _finish() -> void:
	if is_instance_valid(_host):
		_host.queue_free()
	if _sm != null and is_instance_valid(_sm):
		_sm.set("_dirty", false)
		root.remove_child(_sm)
		_sm.free()
	_delete_test_files()
	_check(not FileAccess.file_exists(TEST_SAVE_PATH), "Cleanup temp test save file")
	print("Pamuk tests finished: %d passed, %d failed" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)
