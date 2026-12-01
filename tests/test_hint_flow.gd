extends SceneTree

## Headless tests for the Day 12 hint flow (HintController + OutOfHintsPopup + PamukView + HintEngine).
## Builds its own board + input + PamukView + HintController rig (never the GameScreen scene) and uses
## a temporary SaveManager save_path so the real save file is never touched.
## Run: godot --headless --path . --script res://tests/test_hint_flow.gd

const SaveManagerScript = preload("res://scripts/autoload/save_manager.gd")
const GameStateScript = preload("res://scripts/autoload/game_state.gd")

const TEST_SAVE_PATH: String = "user://test_hint_flow_save.json"
const TEST_LEVEL_PATH: String = "res://levels/handmade/level_005.json"
const RIG_SIZE: Vector2 = Vector2(720.0, 1280.0)
const IDLE_FAST_SCALE: float = 0.004   # 90.0 * 0.004 = 0.36 s

var _passed: int = 0
var _failed: int = 0

var _sm: Node = null
var _gs: Node = null
var _created_sm: bool = false
var _created_gs: bool = false
var _orig_save_path: String = ""
var _orig_persist: bool = true
var _orig_hints: int = 3
var _orig_fish: int = 100
var _orig_level: int = 1


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_setup_isolated_save()
	var level: LevelData = LevelData.load_file(TEST_LEVEL_PATH)
	_check(level != null and not level.solution.is_empty(), "Loaded test level handmade_005")
	if level != null and not level.solution.is_empty():
		await _test_nudge_second_press_show_place(level)
		await _test_wrong_blanket_lift_free(level)
		await _test_out_of_hints_popup_and_fish_purchase(level)
		await _test_touch_and_board_change_cancel(level)
		await _test_idle_glow(level)

	_cleanup_isolated_save()
	print("Hint flow tests finished: %d passed, %d failed" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


# ---------------------------------------------------------------------------
# Isolated SaveManager / GameState setup
# ---------------------------------------------------------------------------

func _setup_isolated_save() -> void:
	_delete_test_files()
	_sm = root.get_node_or_null("SaveManager")
	if _sm == null:
		_sm = SaveManagerScript.new() as Node
		_sm.name = "SaveManager"
		_sm.set("save_path", TEST_SAVE_PATH)
		root.add_child(_sm)
		_created_sm = true
	else:
		_orig_save_path = str(_sm.get("save_path"))
		_orig_persist = bool(_sm.get("persist"))
		_sm.set("save_path", TEST_SAVE_PATH)
		_sm.set("persist", true)
		_sm.call("load_data")

	_gs = root.get_node_or_null("GameState")
	if _gs == null:
		_gs = GameStateScript.new() as Node
		_gs.name = "GameState"
		root.add_child(_gs)
		_created_gs = true
	else:
		_orig_hints = int(_gs.get("hints"))
		_orig_fish = int(_gs.get("fish"))
		_orig_level = int(_gs.get("current_level"))

	_sm.call("set_value", "settings.reduce_motion", false)


func _cleanup_isolated_save() -> void:
	if _created_gs and _gs != null and is_instance_valid(_gs):
		root.remove_child(_gs)
		_gs.free()
		_gs = null
	elif _gs != null and is_instance_valid(_gs):
		_gs.set("hints", _orig_hints)
		_gs.set("fish", _orig_fish)
		_gs.set("current_level", _orig_level)

	if _sm != null and is_instance_valid(_sm):
		_sm.call("flush")
	_delete_test_files()
	if _created_sm and _sm != null and is_instance_valid(_sm):
		root.remove_child(_sm)
		_sm.free()
		_sm = null
	elif _sm != null and is_instance_valid(_sm):
		_sm.set("save_path", _orig_save_path)
		_sm.set("persist", _orig_persist)
		_sm.call("load_data")

	_check(not FileAccess.file_exists(TEST_SAVE_PATH), "Temp save file cleaned up")


func _delete_test_files() -> void:
	if FileAccess.file_exists(TEST_SAVE_PATH):
		DirAccess.remove_absolute(TEST_SAVE_PATH)
	if FileAccess.file_exists(TEST_SAVE_PATH + ".tmp"):
		DirAccess.remove_absolute(TEST_SAVE_PATH + ".tmp")
	if FileAccess.file_exists(TEST_SAVE_PATH + ".bak"):
		DirAccess.remove_absolute(TEST_SAVE_PATH + ".bak")


# ---------------------------------------------------------------------------
# Rig builder
# ---------------------------------------------------------------------------

func _build_rig(level: LevelData, scale_factor: float = 1.0) -> Dictionary:
	var host: Control = Control.new()
	host.name = "HintFlowHost"
	host.size = RIG_SIZE
	root.add_child(host)

	var view: BoardView = BoardView.new()
	view.name = "BoardView"
	view.position = Vector2(20.0, 220.0)
	view.size = Vector2(680.0, 680.0)
	host.add_child(view)

	var input: BoardInput = BoardInput.new()
	input.name = "BoardInput"
	input.position = view.position
	input.size = view.size
	host.add_child(input)

	var hint_btn: Button = Button.new()
	hint_btn.name = "HintButton"
	hint_btn.position = Vector2(460.0, 1080.0)
	hint_btn.size = Vector2(220.0, 96.0)
	host.add_child(hint_btn)

	var pamuk: PamukView = PamukView.new()
	pamuk.name = "PamukView"
	pamuk.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	pamuk.size = RIG_SIZE
	pamuk.mouse_filter = Control.MOUSE_FILTER_IGNORE
	host.add_child(pamuk)

	var state: BoardState = BoardState.new(level)
	view.set_board(state)
	input.setup(view)

	var session: LevelSession = LevelSession.new(5, level.id)
	var controller: HintController = HintController.new()
	controller.name = "HintController"
	controller.time_scale = scale_factor
	host.add_child(controller)
	controller.setup(host, view, input, state, pamuk, hint_btn, session)

	await process_frame
	await process_frame
	return {
		"host": host,
		"level": level,
		"view": view,
		"input": input,
		"state": state,
		"pamuk": pamuk,
		"hint_btn": hint_btn,
		"session": session,
		"controller": controller,
	}


func _free_rig(rig: Dictionary) -> void:
	var host: Node = rig.get("host") as Node
	if host != null and is_instance_valid(host):
		host.queue_free()
	await process_frame
	await process_frame


# ---------------------------------------------------------------------------
# Tests
# ---------------------------------------------------------------------------

func _test_nudge_second_press_show_place(level: LevelData) -> void:
	_gs.set("hints", 3)
	_gs.set("fish", 100)

	var rig: Dictionary = await _build_rig(level)
	var view: BoardView = rig["view"] as BoardView
	var state: BoardState = rig["state"] as BoardState
	var pamuk: PamukView = rig["pamuk"] as PamukView
	var session: LevelSession = rig["session"] as LevelSession
	var controller: HintController = rig["controller"] as HintController

	var paid_events: Array[bool] = []
	var placed_events: Array[Blanket] = []
	controller.hint_used.connect(func(paid: bool) -> void: paid_events.append(paid))
	controller.blanket_placed.connect(func(b: Blanket, _removed: Array) -> void: placed_events.append(b))

	var expected: Dictionary = HintEngine.next_hint(state)
	var expected_kind: int = int(expected.get("kind", HintEngine.Kind.NONE))
	var expected_rect_v: Variant = expected.get("rect", Rect2i())
	var expected_rect: Rect2i = expected_rect_v as Rect2i if expected_rect_v is Rect2i else Rect2i()
	var expected_cat_v: Variant = expected.get("cat", Vector2i(-1, -1))
	var expected_cat: Vector2i = expected_cat_v as Vector2i if expected_cat_v is Vector2i else Vector2i(-1, -1)
	_check(expected_kind == HintEngine.Kind.STEP and level.solution.has(expected_rect),
			"HintEngine returns a STEP solution rect on empty board")

	# 1) First press: free nudge (hints unchanged, Pamuk shown, no hint_rect yet).
	controller.on_hint_pressed()
	_check(controller.is_active(), "First press activates controller")
	_check(int(_gs.get("hints")) == 3 and session.hints_used == 0, "First press is a free nudge (hints unchanged)")
	_check(pamuk.is_shown(), "First press shows Pamuk")
	_check(view.hint_cat == expected_cat and view.hint_rect == Rect2i(), "Nudge highlights hint_cat without hint_rect")
	_check(controller.action_card != null and controller.action_card.visible, "Action card visible during nudge")
	_check(controller.action_button != null and controller.action_button.custom_minimum_size.y >= 96.0,
			"Action card button height >= 96 px")
	_check(paid_events == [false], "hint_used(false) emitted for free nudge")

	controller.cancel()
	_check(not controller.is_active() and not pamuk.is_shown() and view.hint_cat == Vector2i(-1, -1),
			"cancel() hides Pamuk and clears hint highlights")

	# 2) Second press in the same level: costs 1 hint.
	controller.on_hint_pressed()
	_check(controller.is_active() and pamuk.is_shown(), "Second press shows Pamuk again")
	_check(int(_gs.get("hints")) == 2 and session.hints_used == 1, "Second press in same level costs 1 hint")
	_check(view.hint_rect == Rect2i(), "Second press is still nudge before Show")
	_check(paid_events == [false, true], "hint_used(true) emitted for second press")

	# 3) Show: uses 1 hint and sets view.hint_rect.
	controller.action_button.pressed.emit()
	_check(int(_gs.get("hints")) == 1 and session.hints_used == 2, "Show spends 1 hint and increments session.hints_used")
	_check(view.hint_rect == expected_rect, "Show sets view.hint_rect to the solution rect")
	_check(controller.is_active(), "Controller remains active after Show")
	_check(paid_events == [false, true, true], "hint_used(true) emitted for Show")

	# 4) Place: places the solution rect with no extra cost and clears.
	controller.action_button.pressed.emit()
	var placed: Blanket = state.blanket_at(expected_rect.position)
	_check(placed != null and placed.rect == expected_rect, "Place lays the solution rect on the board")
	_check(placed_events.size() == 1 and placed_events[0].rect == expected_rect,
			"Place emits blanket_placed for undo/session integration")
	_check(int(_gs.get("hints")) == 1 and session.hints_used == 2, "Place uses the same hint with no extra cost")
	_check(not controller.is_active() and not pamuk.is_shown() and view.hint_rect == Rect2i() \
			and view.hint_cat == Vector2i(-1, -1) and not controller.action_card.visible,
			"Place cancels and clears Pamuk, highlights, and action card")

	await _free_rig(rig)


func _test_wrong_blanket_lift_free(level: LevelData) -> void:
	_gs.set("hints", 2)
	_gs.set("fish", 100)

	var rig: Dictionary = await _build_rig(level)
	var state: BoardState = rig["state"] as BoardState
	var pamuk: PamukView = rig["pamuk"] as PamukView
	var session: LevelSession = rig["session"] as LevelSession
	var controller: HintController = rig["controller"] as HintController

	var removed_events: Array[Blanket] = []
	controller.blanket_removed.connect(func(b: Blanket) -> void: removed_events.append(b))

	# Rect2i(0, 0, 2, 1) is playable in handmade_005 but NOT a solution rect (solution is 3x1).
	var wrong_rect: Rect2i = Rect2i(0, 0, 2, 1)
	_check(not level.solution.has(wrong_rect), "Test wrong rect is not in solution")
	state.place(wrong_rect)
	_check(state.blanket_at(Vector2i(0, 0)) != null, "Wrong blanket placed on board")

	controller.on_hint_pressed()
	_check(controller.is_active() and pamuk.is_shown(), "WRONG_BLANKET hint shows Pamuk")
	_check(int(_gs.get("hints")) == 2 and session.hints_used == 0, "WRONG_BLANKET nudge is free")
	_check(controller.action_card.visible, "Action card shows Lift button for WRONG_BLANKET")

	# Click Lift: removes wrong blanket for free and clears hint.
	controller.action_button.pressed.emit()
	_check(state.blankets.is_empty(), "Lift removes the wrong blanket")
	_check(removed_events.size() == 1 and removed_events[0].rect == wrong_rect,
			"Lift emits blanket_removed for undo/session integration")
	_check(int(_gs.get("hints")) == 2 and session.hints_used == 0, "Lift is free (hints unchanged)")
	_check(not controller.is_active() and not pamuk.is_shown(), "Lift clears active hint")

	await _free_rig(rig)


func _test_out_of_hints_popup_and_fish_purchase(level: LevelData) -> void:
	_gs.set("hints", 0)
	_gs.set("fish", 40)   # not enough for 60 fish

	var rig: Dictionary = await _build_rig(level)
	var view: BoardView = rig["view"] as BoardView
	var pamuk: PamukView = rig["pamuk"] as PamukView
	var session: LevelSession = rig["session"] as LevelSession
	var controller: HintController = rig["controller"] as HintController

	# First nudge is still free with 0 hints.
	controller.on_hint_pressed()
	_check(controller.is_active() and pamuk.is_shown() and not controller.is_popup_open(),
			"Free first nudge works even at 0 hints")

	# Pressing Show with 0 hints opens OutOfHintsPopup.
	controller.action_button.pressed.emit()
	var popup: OutOfHintsPopup = controller.out_of_hints_popup
	_check(popup != null and popup.is_open() and popup.visible, "0 hints opens OutOfHintsPopup on Show")
	_check(popup.watch_button != null and popup.watch_button.disabled, "OutOfHintsPopup watch video button is disabled")
	_check(popup.watch_button.custom_minimum_size.y >= 96.0 and popup.buy_button.custom_minimum_size.y >= 96.0 \
			and popup.close_button.custom_minimum_size.y >= 96.0, "OutOfHintsPopup buttons are >= 96 px high")
	_check(popup.buy_button.disabled, "Buy button disabled when fish < 60")

	# Attempting to buy with 40 fish fails cleanly.
	popup.buy_button.pressed.emit()
	_check(int(_gs.get("fish")) == 40 and int(_gs.get("hints")) == 0, "Buying with 40 fish spends nothing")
	_check(popup.is_open() and view.hint_rect == Rect2i(), "Popup stays open and Show does not run with insufficient fish")

	# Close popup cleanly.
	popup.close_button.pressed.emit()
	_check(not popup.is_open() and not popup.visible, "Close button closes OutOfHintsPopup")

	# Give enough fish (100) and press Show again -> buy succeeds and continues Show!
	_gs.set("fish", 100)
	controller.action_button.pressed.emit()
	_check(popup.is_open() and not popup.buy_button.disabled, "Buy button enabled when fish >= 60")

	popup.buy_button.pressed.emit()
	_check(not popup.is_open(), "Popup closes after 60-fish purchase")
	_check(int(_gs.get("fish")) == 40, "60 fish deducted (100 -> 40)")
	_check(int(_gs.get("hints")) == 0 and session.hints_used == 1, "Purchased hint consumed immediately by Show")
	_check(view.hint_rect != Rect2i() and level.solution.has(view.hint_rect),
			"Purchase continues Show and sets view.hint_rect")

	# Second press in same level at 0 hints also opens OutOfHintsPopup and continues paid nudge on purchase.
	controller.cancel()
	_gs.set("hints", 0)
	_gs.set("fish", 60)
	controller.on_hint_pressed()
	_check(popup.is_open() and not popup.buy_button.disabled, "0 hints on second press opens OutOfHintsPopup")
	popup.buy_button.pressed.emit()
	_check(not popup.is_open() and int(_gs.get("fish")) == 0 and int(_gs.get("hints")) == 0,
			"Exact 60 fish buys hint for paid nudge")
	_check(controller.is_active() and pamuk.is_shown() and session.hints_used == 2,
			"Paid nudge continues after purchase")

	await _free_rig(rig)


func _test_touch_and_board_change_cancel(level: LevelData) -> void:
	_gs.set("hints", 3)
	_gs.set("fish", 100)

	var rig: Dictionary = await _build_rig(level)
	var view: BoardView = rig["view"] as BoardView
	var input: BoardInput = rig["input"] as BoardInput
	var state: BoardState = rig["state"] as BoardState
	var pamuk: PamukView = rig["pamuk"] as PamukView
	var controller: HintController = rig["controller"] as HintController

	# Activate Nudge -> Show (paid, hints 3 -> 2).
	controller.on_hint_pressed()
	controller.action_button.pressed.emit()
	_check(controller.is_active() and view.hint_rect != Rect2i() and int(_gs.get("hints")) == 2,
			"Show active before board touch")

	# Touch down on a playable cell -> cancels hint immediately, paid Show stays paid.
	var touch_pos: Vector2 = _cell_pos(input, Vector2i(0, 0))
	_touch(input, touch_pos, true)
	_check(not controller.is_active() and not pamuk.is_shown(), "Board touch cancels active hint and hides Pamuk")
	_check(view.hint_rect == Rect2i() and view.hint_cat == Vector2i(-1, -1) and not controller.action_card.visible,
			"Board touch clears hint_rect, hint_cat, and action card")
	_check(int(_gs.get("hints")) == 2, "Paid Show stays paid after touch cancel")
	_touch(input, touch_pos, false)

	# Activate paid nudge -> external board change cancels it.
	controller.on_hint_pressed()
	_check(controller.is_active() and pamuk.is_shown(), "Hint active before board change")
	state.place(level.solution[0])
	_check(not controller.is_active() and not pamuk.is_shown() and view.hint_cat == Vector2i(-1, -1),
			"External board change cancels active hint")

	await _free_rig(rig)


func _test_idle_glow(level: LevelData) -> void:
	_gs.set("hints", 3)
	_gs.set("fish", 100)

	var rig: Dictionary = await _build_rig(level, IDLE_FAST_SCALE)
	var state: BoardState = rig["state"] as BoardState
	var hint_btn: Button = rig["hint_btn"] as Button
	var controller: HintController = rig["controller"] as HintController

	_check(is_equal_approx(HintController.IDLE_GLOW_SEC, 90.0), "IDLE_GLOW_SEC is 90.0")
	_check(not controller.is_idle_glowing() and hint_btn.modulate == Color.WHITE, "No idle glow at start")

	await create_timer(HintController.IDLE_GLOW_SEC * IDLE_FAST_SCALE * 0.4).timeout
	_check(not controller.is_idle_glowing(), "No idle glow before IDLE_GLOW_SEC")

	await _wait_until(func() -> bool: return controller.is_idle_glowing(), 1500)
	_check(controller.is_idle_glowing(), "Idle glow triggers after IDLE_GLOW_SEC")

	await create_timer(0.18).timeout
	_check(hint_btn.modulate != Color.WHITE, "Idle glow pulses hint button modulate")

	# Pressing hint stops the glow and resets modulate.
	controller.on_hint_pressed()
	_check(not controller.is_idle_glowing() and hint_btn.modulate == Color.WHITE,
			"Pressing hint stops idle glow and resets modulate")
	controller.cancel()

	# Glow resumes after another idle period, then stops on board change.
	await _wait_until(func() -> bool: return controller.is_idle_glowing(), 1500)
	_check(controller.is_idle_glowing(), "Idle glow triggers again after cancel")
	state.place(level.solution[0])
	_check(not controller.is_idle_glowing() and hint_btn.modulate == Color.WHITE,
			"Board change stops idle glow and resets modulate")

	await _free_rig(rig)


# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------

func _wait_until(cond: Callable, timeout_ms: int) -> void:
	var t0: int = Time.get_ticks_msec()
	while not bool(cond.call()) and Time.get_ticks_msec() - t0 < timeout_ms:
		await process_frame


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
		print("PASS: %s" % label)
	else:
		_failed += 1
		print("FAIL: %s" % label)
