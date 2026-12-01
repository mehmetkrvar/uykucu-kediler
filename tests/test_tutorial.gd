extends SceneTree

## Headless tests for the Day 9 tutorial (TutorialDirector + GhostHand + TutorialCaption) on the
## handmade levels 1-5. Builds its own board rig (never the GameScreen scene), so the save is untouched.
## Run: godot --headless --path . --script res://tests/test_tutorial.gd

const RIG_SIZE: Vector2 = Vector2(700.0, 900.0)
const FAST: float = 0.1   # director time_scale for the idle tests: idle demo after 0.6 s

var _passed: int = 0
var _failed: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_test_has_tutorial()
	await _test_level1_intro_touch_idle_solve()
	await _test_level2_caption()
	await _test_level3_one_cat_tap()
	await _test_level4_lift_tap()
	await _test_level5_logic_order_and_solve()
	await _test_exit_tree_mid_demo()

	print("Tutorial tests finished: %d passed, %d failed" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


# ---------------------------------------------------------------------------
# Rig
# ---------------------------------------------------------------------------

func _build_rig(number: int, scale: float) -> Dictionary:
	var level: LevelData = LevelRepository.load_level(number)
	var host: Control = Control.new()
	host.name = "TutorialHost%d" % number
	host.size = RIG_SIZE
	root.add_child(host)

	var view: BoardView = BoardView.new()
	view.name = "BoardView"
	view.position = Vector2(0.0, 128.0)
	view.size = RIG_SIZE - Vector2(0.0, 128.0)
	host.add_child(view)

	var input: BoardInput = BoardInput.new()
	input.name = "BoardInput"
	input.position = view.position
	input.size = view.size
	host.add_child(input)

	var caption: TutorialCaption = TutorialCaption.new()
	caption.name = "TutorialCaption"
	caption.position = Vector2.ZERO
	caption.size = Vector2(RIG_SIZE.x, 128.0)
	host.add_child(caption)

	var hand: GhostHand = GhostHand.new()
	hand.name = "GhostHand"
	hand.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hand.mouse_filter = Control.MOUSE_FILTER_IGNORE
	host.add_child(hand)

	var state: BoardState = BoardState.new(level)
	view.set_board(state)
	input.setup(view)

	var director: TutorialDirector = TutorialDirector.new()
	director.name = "TutorialDirector"
	director.time_scale = scale
	host.add_child(director)
	director.setup(number, view, input, state, hand, caption)

	await process_frame
	await process_frame
	return {"host": host, "level": level, "view": view, "input": input, "state": state,
		"hand": hand, "caption": caption, "director": director}


func _free_rig(rig: Dictionary) -> void:
	var host: Node = rig.get("host") as Node
	if host != null and is_instance_valid(host):
		host.queue_free()
	await process_frame
	await process_frame


# ---------------------------------------------------------------------------
# Tests
# ---------------------------------------------------------------------------

func _test_has_tutorial() -> void:
	var ok: bool = true
	for n: int in range(1, 6):
		ok = ok and TutorialDirector.has_tutorial(n)
	_check(ok, "has_tutorial(1..5) is true")
	_check(not TutorialDirector.has_tutorial(6), "has_tutorial(6) is false")
	_check(not TutorialDirector.has_tutorial(0), "has_tutorial(0) is false")


func _test_level1_intro_touch_idle_solve() -> void:
	var rig: Dictionary = await _build_rig(1, 1.0)
	var level: LevelData = rig["level"]
	var state: BoardState = rig["state"]
	var hand: GhostHand = rig["hand"]
	var caption: TutorialCaption = rig["caption"]
	var director: TutorialDirector = rig["director"]
	var view: BoardView = rig["view"]
	var input: BoardInput = rig["input"]
	var first: Rect2i = level.solution[0]

	_check(caption.visible and director._caption_key == "TUTORIAL_1", "L1: caption TUTORIAL_1 shows at start")
	await create_timer(0.4).timeout
	_check(state.blankets.is_empty() and not hand.is_busy(), "L1: nothing happens before 0.7 s")
	await create_timer(0.5).timeout
	_check(hand.is_busy() and director._mode == TutorialDirector.Mode.INTRO, "L1: hand starts drawing after 0.7 s")
	var t0: int = Time.get_ticks_msec()
	await _wait_until(func() -> bool: return state.blankets.size() == 1, 4000)
	var placed: Blanket = state.blanket_at(first.position)
	_check(placed != null and placed.rect == first and state.blankets.size() == 1,
			"L1: director placed the first solution blanket %s" % first)
	_check(Time.get_ticks_msec() - t0 < 3000, "L1: placement within the drag time")
	_check(view.preview_rect == Rect2i(), "L1: demo preview cleared after the intro")
	_check(director._mode == TutorialDirector.Mode.POINT and hand.is_busy(), "L1: hand points at the next cat")
	var next_cat: Vector2i = state.cats_in(level.solution[1])[0].pos
	_check(director._demo_rect.position == next_cat, "L1: pointing at the next cat %s" % next_cat)

	# Any touch stops the hand at once; faster timings from here on.
	director.time_scale = FAST
	var empty_cell: Vector2i = Vector2i(1, 1)
	_touch(input, _cell_pos(input, empty_cell), true)
	_check(director._mode == TutorialDirector.Mode.NONE and not hand.is_busy(), "L1: touch stops the hand at once")
	_touch(input, _cell_pos(input, empty_cell), false)
	_check(state.blankets.size() == 1, "L1: the tap on an empty cell changed nothing")

	# Idle demo: not before IDLE_DEMO_SEC, shows the next missing rect, never changes the board.
	var before: Array[Rect2i] = _rects(state)
	await create_timer(TutorialDirector.IDLE_DEMO_SEC * FAST * 0.5).timeout
	_check(director._mode == TutorialDirector.Mode.NONE, "L1: no idle demo before IDLE_DEMO_SEC")
	await _wait_until(func() -> bool: return director._mode == TutorialDirector.Mode.DEMO, 3000)
	_check(director._mode == TutorialDirector.Mode.DEMO and hand.is_busy(), "L1: idle demo starts after IDLE_DEMO_SEC")
	_check(director._demo_rect == level.solution[1], "L1: idle demo shows the next missing rect")
	await _wait_until(func() -> bool: return view.preview_rect.size.x > 1, 2000)
	_check(view.preview_rect.size.x > 1, "L1: the board preview follows the hand")
	await _wait_until(func() -> bool: return director._mode != TutorialDirector.Mode.DEMO, 4000)
	_check(_rects(state) == before, "L1: idle demo did not change the board")
	_check(view.preview_rect == Rect2i(), "L1: idle demo cleared its preview")
	_check(not director._idle_timer.is_stopped(), "L1: waits again after the demo")

	# A touch during the demo stops it.
	await _wait_until(func() -> bool: return director._mode == TutorialDirector.Mode.DEMO, 3000)
	_touch(input, _cell_pos(input, level.solution[1].position), true)
	_check(director._mode == TutorialDirector.Mode.NONE and not hand.is_busy(), "L1: touch during the demo stops it")
	_check(view.preview_rect == Rect2i(level.solution[1].position, Vector2i.ONE), "L1: the finger keeps its own preview")
	_touch(input, _cell_pos(input, level.solution[1].position), false)

	# Solve with real drags: everything stops and hides.
	for i: int in range(1, level.solution.size()):
		_drag(input, level.solution[i])
	_check(RuleChecker.is_solved(state), "L1: solved by the player")
	_check(director._done and director._mode == TutorialDirector.Mode.NONE, "L1: director finished")
	_check(not hand.is_busy() and director._caption_key == "", "L1: hand stopped and caption hidden on solve")
	_check(_all_timers_stopped(director), "L1: no director timer left running")
	await create_timer(0.8).timeout
	_check(not hand.visible or hand.modulate.a <= 0.01 or not hand.is_busy(), "L1: hand gone after solve")
	_check(state.blankets.size() == level.solution.size(), "L1: nothing placed after solve")
	await _free_rig(rig)


func _test_level2_caption() -> void:
	var rig: Dictionary = await _build_rig(2, FAST)
	var level: LevelData = rig["level"]
	var director: TutorialDirector = rig["director"]
	var input: BoardInput = rig["input"]
	_check(director._caption_key == "TUTORIAL_1", "L2: caption TUTORIAL_1 at start")
	_drag(input, level.solution[0])
	_check(director._caption_key == "", "L2: caption hides on the first blanket")
	await _free_rig(rig)

	rig = await _build_rig(2, FAST)
	director = rig["director"]
	await create_timer(TutorialDirector.CAPTION_SEC * FAST + 0.3).timeout
	_check(director._caption_key == "", "L2: caption hides after CAPTION_SEC")
	await _free_rig(rig)


func _test_level3_one_cat_tap() -> void:
	var rig: Dictionary = await _build_rig(3, FAST)
	var level: LevelData = rig["level"]
	var state: BoardState = rig["state"]
	var hand: GhostHand = rig["hand"]
	var director: TutorialDirector = rig["director"]
	var input: BoardInput = rig["input"]
	var one: Vector2i = Vector2i(2, 2)
	_check(level.cat_at(one) != null and level.cat_at(one).number == 1, "L3: level has the 1-cat at (2,2)")
	_check(director._caption_key == "TUTORIAL_3", "L3: caption TUTORIAL_3 at start")
	await _wait_until(func() -> bool: return director._mode != TutorialDirector.Mode.NONE, 3000)
	_check(director._mode == TutorialDirector.Mode.TAP and hand.is_busy(), "L3: idle plays a tap")
	_check(director._demo_rect == Rect2i(one, Vector2i.ONE), "L3: idle tap is on the 1-cat")
	_check(state.blankets.is_empty(), "L3: idle tap did not place anything")
	# The player taps the 1-cat: blanket placed, caption hides, next idle is a drag demo.
	_touch(input, _cell_pos(input, one), true)
	_touch(input, _cell_pos(input, one), false)
	_check(state.blanket_at(one) != null, "L3: tapping the 1-cat places its blanket")
	_check(director._caption_key == "", "L3: caption hides once the 1-cat sleeps")
	await _wait_until(func() -> bool: return director._mode != TutorialDirector.Mode.NONE, 3000)
	_check(director._mode == TutorialDirector.Mode.DEMO and director._demo_rect == level.solution[0],
			"L3: afterwards idle shows the next missing rect")
	await _free_rig(rig)


func _test_level4_lift_tap() -> void:
	var rig: Dictionary = await _build_rig(4, 1.0)
	var state: BoardState = rig["state"]
	var hand: GhostHand = rig["hand"]
	var caption: TutorialCaption = rig["caption"]
	var director: TutorialDirector = rig["director"]
	var input: BoardInput = rig["input"]
	_check(director._caption_key == "", "L4: no caption at start")
	# Cat (3,0) needs 3 cells; give it 2 -> WRONG_AREA.
	var wrong: Rect2i = Rect2i(3, 0, 2, 1)
	_drag(input, wrong)
	var b: Blanket = state.blanket_at(Vector2i(3, 0))
	_check(b != null and b.rect == wrong and RuleChecker.blanket_verdict(state, b) != RuleChecker.Verdict.OK,
			"L4: wrong blanket placed")
	await create_timer(0.5).timeout
	_check(director._mode == TutorialDirector.Mode.NONE, "L4: no lift tap before 1.0 s")
	await _wait_until(func() -> bool: return director._mode == TutorialDirector.Mode.TAP, 2000)
	_check(director._mode == TutorialDirector.Mode.TAP and hand.is_busy(), "L4: lift tap plays after 1.0 s")
	_check(director._demo_rect == wrong, "L4: lift tap is on the wrong blanket")
	_check(director._caption_key == "TUTORIAL_5" and caption.visible, "L4: caption TUTORIAL_5 shows")
	# Tap the blanket to lift it: hand stops, caption hides.
	_touch(input, _cell_pos(input, Vector2i(3, 0)), true)
	_check(not hand.is_busy(), "L4: touch stops the lift tap")
	_touch(input, _cell_pos(input, Vector2i(3, 0)), false)
	_check(state.blanket_at(Vector2i(3, 0)) == null, "L4: blanket lifted")
	_check(director._caption_key == "", "L4: caption hides when no wrong blanket is left")
	# A right blanket never triggers the lift tap.
	_drag(input, Rect2i(2, 0, 3, 1))
	await create_timer(1.4).timeout
	_check(director._mode == TutorialDirector.Mode.NONE, "L4: no lift tap for a right blanket")
	await _free_rig(rig)


func _test_level5_logic_order_and_solve() -> void:
	var rig: Dictionary = await _build_rig(5, FAST)
	var level: LevelData = rig["level"]
	var state: BoardState = rig["state"]
	var hand: GhostHand = rig["hand"]
	var director: TutorialDirector = rig["director"]
	var input: BoardInput = rig["input"]
	var logic: LogicResult = LogicSolver.solve(level)
	_check(logic.solved and logic.placements.size() == level.solution.size(), "L5: logic solver solves level 5")
	_check(director._caption_key == "TUTORIAL_LOGIC", "L5: caption TUTORIAL_LOGIC at start")
	await _wait_until(func() -> bool: return director._mode == TutorialDirector.Mode.DEMO, 3000)
	_check(director._demo_rect == logic.placements[0], "L5: first demo is the first logic step %s" % logic.placements[0])
	await _wait_until(func() -> bool: return director._caption_key == "", 2000)
	_check(director._caption_key == "", "L5: caption hides after CAPTION_SEC")
	# Place the first logic rect; the next demo follows the logic order.
	_drag(input, logic.placements[0])
	_check(not hand.is_busy() and director._mode == TutorialDirector.Mode.NONE, "L5: board change stops the demo")
	await _wait_until(func() -> bool: return director._mode == TutorialDirector.Mode.DEMO \
			or director._mode == TutorialDirector.Mode.TAP, 3000)
	_check(director._demo_rect == logic.placements[1], "L5: next demo is the second logic step %s" % logic.placements[1])
	# Solve the rest during a demo: everything stops.
	for i: int in range(1, logic.placements.size()):
		_drag(input, logic.placements[i])
	_check(RuleChecker.is_solved(state), "L5: solved")
	_check(director._done and not hand.is_busy() and director._caption_key == "", "L5: solved hides hand and caption")
	_check(_all_timers_stopped(director), "L5: no director timer left running")
	_check(rig["view"].preview_rect == Rect2i(), "L5: no preview left on the board")
	await _free_rig(rig)


func _test_exit_tree_mid_demo() -> void:
	var rig: Dictionary = await _build_rig(2, FAST)
	var director: TutorialDirector = rig["director"]
	var hand: GhostHand = rig["hand"]
	await _wait_until(func() -> bool: return director._mode == TutorialDirector.Mode.DEMO, 3000)
	_check(hand.is_busy(), "exit: demo running before removal")
	var host: Node = rig["host"]
	host.remove_child(director)
	_check(director._done and _all_timers_stopped(director) and not hand.is_busy(), "exit: leaving the tree stops everything")
	director.free()
	await _free_rig(rig)


# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------

func _wait_until(cond: Callable, timeout_ms: int) -> void:
	var t0: int = Time.get_ticks_msec()
	while not bool(cond.call()) and Time.get_ticks_msec() - t0 < timeout_ms:
		await process_frame


func _rects(state: BoardState) -> Array[Rect2i]:
	var out: Array[Rect2i] = []
	for b: Blanket in state.blankets:
		out.append(b.rect)
	return out


func _all_timers_stopped(director: TutorialDirector) -> bool:
	for c: Node in director.get_children():
		if c is Timer and not (c as Timer).is_stopped():
			return false
	return true


func _drag(input: BoardInput, r: Rect2i) -> void:
	var a: Vector2 = _cell_pos(input, r.position)
	var b: Vector2 = _cell_pos(input, r.end - Vector2i.ONE)
	_touch(input, a, true)
	if r.size != Vector2i.ONE:
		var drag: InputEventScreenDrag = InputEventScreenDrag.new()
		drag.position = b
		input._gui_input(drag)
	_touch(input, b, false)


func _cell_pos(input: BoardInput, c: Vector2i) -> Vector2:
	var g: Vector2 = input.view.get_global_transform() * input.view.cell_center_local(c)
	return input.get_global_transform().affine_inverse() * g


func _touch(input: BoardInput, pos: Vector2, pressed: bool) -> void:
	var ev: InputEventScreenTouch = InputEventScreenTouch.new()
	ev.position = pos
	ev.pressed = pressed
	input._gui_input(ev)


func _check(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
		print("PASS: " + label)
	else:
		_failed += 1
		print("FAIL: " + label)
