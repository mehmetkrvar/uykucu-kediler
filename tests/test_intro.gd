extends SceneTree
## Day 14: intro keys, IntroCard lifecycle/seen persistence/translations, obstacle input bump & tap.
## Uses a temporary save path; never touches the player's save.
## Run: godot --headless --path . --script res://tests/test_intro.gd

const TEST_SAVE: String = "user://test_intro_save.json"

var _passed: int = 0
var _failed: int = 0
var _sm: Node = null
var _old_path: String = ""
var _old_locale: String = ""


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_old_locale = TranslationServer.get_locale()
	_sm = root.get_node_or_null(^"SaveManager")
	_check(_sm != null, "SaveManager autoload present")
	if _sm != null:
		_old_path = str(_sm.get("save_path"))
		_cleanup_temp_save_files()
		_sm.set("save_path", TEST_SAVE)
		_sm.call("load_data")
		_sm.call("set_value", IntroCard.SAVE_KEY, [])

	_test_intro_keys()
	await _test_intro_card_lifecycle()
	await _test_intro_card_translations()
	await _test_board_input_obstacle()

	TranslationServer.set_locale(_old_locale)
	if _sm != null:
		_sm.set("save_path", _old_path)
		_sm.call("load_data")
	_cleanup_temp_save_files()

	print("Intro tests finished: %d passed, %d failed" % [_passed, _failed])
	quit(1 if _failed > 0 else 0)


func _cleanup_temp_save_files() -> void:
	var paths: Array[String] = [TEST_SAVE, TEST_SAVE + ".bak", TEST_SAVE + ".tmp"]
	for p: String in paths:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))


func _test_intro_keys() -> void:
	_check(LevelPlan.intro_key(56) == "obstacle", "LevelPlan.intro_key(56) == 'obstacle'")
	_check(LevelPlan.intro_key(106) == "mystery", "LevelPlan.intro_key(106) == 'mystery'")
	_check(LevelPlan.intro_key(57) == "", "LevelPlan.intro_key(57) == ''")
	_check(LevelPlan.intro_key(1) == "", "LevelPlan.intro_key(1) == ''")


func _test_intro_card_lifecycle() -> void:
	_check(not IntroCard.has_seen("obstacle"), "has_seen('obstacle') is false initially")

	var card: IntroCard = IntroCard.new()
	card.size = Vector2(720.0, 1280.0)
	root.add_child(card)

	var closed_count: Array[int] = [0]
	card.closed.connect(func() -> void: closed_count[0] += 1)

	_check(not card.is_open(), "IntroCard starts closed")

	card.open("obstacle", 1)
	await process_frame

	_check(card.is_open() and card.visible, "open('obstacle', 1) opens and shows IntroCard")
	_check(IntroCard.has_seen("obstacle"), "open('obstacle', 1) marks 'obstacle' seen")

	IntroCard.mark_seen("obstacle")
	if _sm != null:
		var raw_seen: Variant = _sm.call("get_value", IntroCard.SAVE_KEY, [])
		_check(
			raw_seen is Array and (raw_seen as Array).size() == 1,
			"mark_seen('obstacle') is idempotent"
		)
	_check(not IntroCard.has_seen("mystery"), "unopened key 'mystery' is still unseen")

	card.close()
	_check(closed_count[0] == 1, "closed signal fires on close()")
	_check(not card.is_open() and not card.visible, "is_open is false after close()")

	card.close()
	_check(closed_count[0] == 1, "closing an already closed card does not fire closed again")

	# Unknown keys should also open cleanly with the sitting-cat fallback.
	card.open("mystery", 0)
	await process_frame
	_check(card.is_open() and IntroCard.has_seen("mystery"), "unknown key opens and marks seen")
	card.close()
	_check(not card.is_open(), "unknown key card closes cleanly")

	card.queue_free()


func _test_intro_card_translations() -> void:
	var card: IntroCard = IntroCard.new()
	card.size = Vector2(720.0, 1280.0)
	root.add_child(card)

	var locales: Array[String] = ["en", "tr"]
	for loc: String in locales:
		TranslationServer.set_locale(loc)
		card.open("obstacle", 1)
		await process_frame
		var title_txt: String = card.title_label.text if card.title_label != null else ""
		var body_txt: String = card.text_label.text if card.text_label != null else ""
		var btn_txt: String = card.ok_button.text if card.ok_button != null else ""
		_check(
			not title_txt.is_empty() and title_txt != "INTRO_OBSTACLE_TITLE",
			"INTRO_OBSTACLE_TITLE translated in %s (got '%s')" % [loc, title_txt]
		)
		_check(
			not body_txt.is_empty() and body_txt != "INTRO_OBSTACLE_TEXT",
			"INTRO_OBSTACLE_TEXT translated in %s (got '%s')" % [loc, body_txt]
		)
		_check(
			not btn_txt.is_empty() and btn_txt != "GOT_IT",
			"GOT_IT translated in %s (got '%s')" % [loc, btn_txt]
		)
		card.close()

	card.queue_free()


func _test_board_input_obstacle() -> void:
	var lvl: LevelData = LevelData.from_dict({
		"id": "intro_test_obstacle",
		"width": 3,
		"height": 2,
		"tier": 1,
		"rows": [
			".#.",
			"...",
		],
		"cats": [
			{"x": 0, "y": 0, "n": 2},
			{"x": 2, "y": 0, "n": 3},
		],
	})
	_check(lvl != null and lvl.validate().is_empty(), "small obstacle test level is valid")
	if lvl == null:
		return

	var state: BoardState = BoardState.new(lvl)
	var view: BoardView = BoardView.new()
	view.size = Vector2(540.0, 360.0)
	root.add_child(view)
	view.set_board(state)
	view.room_index = 1

	var input: BoardInput = BoardInput.new()
	input.size = Vector2(540.0, 360.0)
	root.add_child(input)
	input.setup(view)
	await process_frame

	_check(not view.is_obstacle_animating(), "obstacle not animating before blocked drop")
	input._handle_drag_release(Rect2i(0, 0, 2, 1), DragLogic.Status.BLOCKED)
	_check(state.blankets.is_empty(), "no blanket placed when BLOCKED drop covers an obstacle")
	_check(view.is_obstacle_animating(), "view.is_obstacle_animating() true after BLOCKED obstacle drop")

	input.queue_free()
	view.queue_free()

	# Also verify tapping an obstacle cell wiggles it and never starts a drag preview.
	var state2: BoardState = BoardState.new(lvl)
	var view2: BoardView = BoardView.new()
	view2.size = Vector2(540.0, 360.0)
	root.add_child(view2)
	view2.set_board(state2)
	view2.room_index = 1

	var input2: BoardInput = BoardInput.new()
	input2.size = Vector2(540.0, 360.0)
	root.add_child(input2)
	input2.setup(view2)
	await process_frame

	var obs_global: Vector2 = view2.get_global_transform() * view2.cell_center_local(Vector2i(1, 0))
	var obs_local: Vector2 = input2.get_global_transform().affine_inverse() * obs_global
	var down: InputEventScreenTouch = InputEventScreenTouch.new()
	down.index = 0
	down.position = obs_local
	down.pressed = true
	input2._gui_input(down)
	_check(view2.preview_rect.size == Vector2i.ZERO, "pressing obstacle cell does not start a drag preview")

	var up: InputEventScreenTouch = InputEventScreenTouch.new()
	up.index = 0
	up.position = obs_local
	up.pressed = false
	input2._gui_input(up)
	_check(state2.blankets.is_empty(), "tapping obstacle cell places no blanket")
	_check(view2.is_obstacle_animating(), "tapping obstacle cell triggers obstacle wiggle")

	input2.queue_free()
	view2.queue_free()


func _check(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		print("FAIL: " + label)
