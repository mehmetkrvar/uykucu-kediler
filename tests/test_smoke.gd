extends SceneTree
## Smoke test: main menu -> PLAY -> game screen -> debug complete -> main menu.
## Run: godot --headless --path . --script res://tests/test_smoke.gd

const STEP_WAIT := 0.8  # longer than Router fade out + fade in (0.5 s)

var _failed: bool = false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	change_scene_to_file("res://scenes/main_menu.tscn")
	await create_timer(STEP_WAIT).timeout
	_check(current_scene != null and current_scene.name == "MainMenu", "main menu loaded")
	var gs: Node = root.get_node_or_null("GameState")
	var sm: Node = root.get_node_or_null("SaveManager")
	_check(gs != null and sm != null, "autoloads present")
	var start_level: int = int(gs.current_level)
	var play: Button = current_scene.get("play_button") as Button
	_check(play != null and not play.text.is_empty(), "play button text: %s" % (play.text if play else ""))
	# Start from an empty board; the real in-progress board is restored at the end.
	var saved_board: Variant = sm.get_value("board_in_progress", null)
	var saved_stats: Variant = _copy(sm.get_value("stats", null))
	var saved_recent: Variant = _copy(sm.get_value("recent", null))
	var completed_before: int = Progress.levels_completed()
	sm.set_value("board_in_progress", null)
	play.pressed.emit()

	await create_timer(STEP_WAIT).timeout
	_check(_scene_name() == "GameScreen", "game screen after PLAY (scene=%s)" % _scene_name())
	await _check_drawing(current_scene)
	await _check_undo_restart(current_scene)
	await _check_solve(current_scene)
	_check(int(gs.current_level) == start_level + 1, "level advanced on solve")
	_check(Progress.levels_completed() == completed_before + 1, "Progress.levels_completed increased")
	var last: Array = Progress.recent(1)
	_check(last.size() == 1 and int((last[0] as Dictionary).get("n", 0)) == start_level, "recent result recorded for the level")
	var sess: LevelSession = current_scene.get("session") as LevelSession
	_check(sess != null and not sess.running, "session stopped on win")
	_check(sm.get_value("board_in_progress", null) == null, "board_in_progress cleared on win")
	var overlay: Control = current_scene.get("complete_overlay") as Control
	var solved_level: LevelData = current_scene.get("level") as LevelData
	var cat_count: int = solved_level.cats.size() if solved_level != null else 10
	await create_timer(float(cat_count) * 0.08 + 2.4).timeout
	_check(overlay != null and overlay.visible, "level complete overlay shown")
	var time_label: Label = overlay.get("time_label") as Label if overlay != null else null
	_check(time_label != null and time_label.visible and time_label.text.contains(":"), 			"overlay shows the time (%s)" % (time_label.text if time_label else ""))
	overlay.emit_signal("next_pressed")

	await create_timer(STEP_WAIT).timeout
	_check(_scene_name() == "GameScreen", "next level game screen (scene=%s)" % _scene_name())
	_check(int(current_scene.get("_played_level")) == start_level + 1, "next level loaded")
	await _check_resume(sm)
	var dbg: Button = current_scene.get("debug_complete_button") as Button
	dbg.pressed.emit()

	await create_timer(STEP_WAIT).timeout
	_check(_scene_name() == "MainMenu", "main menu after complete (scene=%s)" % _scene_name())
	_check(int(gs.current_level) == start_level + 2, "level advanced again")

	# Restore so the smoke test does not change the real save.
	gs.current_level = start_level
	sm.set_value("current_level", start_level)
	sm.set_value("board_in_progress", saved_board)
	sm.set_value("stats", saved_stats)
	sm.set_value("recent", saved_recent)
	sm.flush()
	print("SMOKE %s" % ("FAILED" if _failed else "PASSED"))
	quit(1 if _failed else 0)


## Drag a solution blanket on the real game screen, check the cat sleeps, then tap to remove it.
func _check_drawing(screen: Node) -> void:
	var input: BoardInput = screen.get("board_input") as BoardInput
	var state: BoardState = screen.get("board_state") as BoardState
	var level: LevelData = screen.get("level") as LevelData
	_check(input != null and state != null and level != null, "board input wired")
	if input == null or state == null or level == null or level.solution.is_empty():
		return
	state.clear()
	await process_frame
	var r: Rect2i = level.solution[0]
	var cat: CatData = state.cats_in(r)[0]
	var a: Vector2 = _cell_pos(input, r.position)
	var b: Vector2 = _cell_pos(input, r.end - Vector2i.ONE)
	_touch(input, a, true)
	var drag: InputEventScreenDrag = InputEventScreenDrag.new()
	drag.position = b
	input._gui_input(drag)
	_touch(input, b, false)
	var placed: Blanket = state.blanket_at(cat.pos)
	_check(placed != null and placed.rect == r, "drag placed solution blanket %s" % r)
	var cv: CatView = input.view.cat_view_at(cat.pos)
	_check(cv != null and cv.state == CatView.State.SLEEPING, "cat sleeps under right blanket")
	_check(int(screen.call("_waiting_cat_count")) == level.cats.size() - 1, "waiting count drops")
	_touch(input, a, true)
	_touch(input, a, false)
	_check(state.blanket_at(cat.pos) == null, "tap removes blanket")
	_check(cv != null and cv.state == CatView.State.WAITING, "cat wakes after removal")


## Leave the game screen mid-level with a blanket and some play time, come back: same board, same time.
func _check_resume(sm: Node) -> void:
	var screen: Node = current_scene
	var input: BoardInput = screen.get("board_input") as BoardInput
	var level: LevelData = screen.get("level") as LevelData
	var sess: LevelSession = screen.get("session") as LevelSession
	_check(sess != null and sess.running, "session runs on the new level")
	if input == null or level == null or sess == null or level.solution.is_empty():
		return
	_drag(input, level.solution[0])
	await _wait_ms(300)
	var before: int = sess.current_ms()
	_check(before >= 250 and sess.moves == 1, "session counts time and moves (%d ms, %d moves)" % [before, sess.moves])
	(screen.get("back_button") as Button).pressed.emit()
	await create_timer(STEP_WAIT).timeout
	_check(_scene_name() == "MainMenu", "back to main menu mid-level (scene=%s)" % _scene_name())
	var board: Variant = sm.get_value("board_in_progress", null)
	var saved_ms: int = -1
	if board is Dictionary and (board as Dictionary).get("session") is Dictionary:
		saved_ms = int(((board as Dictionary).get("session") as Dictionary).get("ms", -1))
	_check(saved_ms >= before, "board_in_progress keeps the session time (%d >= %d)" % [saved_ms, before])
	var play: Button = current_scene.get("play_button") as Button
	play.pressed.emit()
	await create_timer(STEP_WAIT).timeout
	_check(_scene_name() == "GameScreen", "game screen again (scene=%s)" % _scene_name())
	var again: LevelSession = current_scene.get("session") as LevelSession
	var state: BoardState = current_scene.get("board_state") as BoardState
	_check(again != null and again.elapsed_ms == saved_ms and again.current_ms() >= before and again.moves == 1, 			"resumed session keeps its time (%d ms)" % (again.current_ms() if again else -1))
	_check(again != null and again.running, "resumed session runs again")
	_check(state != null and state.blanket_at(level.solution[0].position) != null, "resumed board keeps the blanket")


func _wait_ms(ms: int) -> void:
	var t0: int = Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < ms:
		await process_frame


func _copy(v: Variant) -> Variant:
	if v is Dictionary:
		return (v as Dictionary).duplicate(true)
	if v is Array:
		return (v as Array).duplicate(true)
	return v


func _check_undo_restart(screen: Node) -> void:
	var input: BoardInput = screen.get("board_input") as BoardInput
	var state: BoardState = screen.get("board_state") as BoardState
	var level: LevelData = screen.get("level") as LevelData
	var undo: UndoStack = screen.get("undo_stack") as UndoStack
	# After the tap-remove in _check_drawing, undo brings the blanket back.
	var r: Rect2i = level.solution[0]
	_check(undo != null and undo.can_undo(), "undo available")
	(screen.get("undo_button") as Button).pressed.emit()
	_check(state.blanket_at(r.position) != null, "undo restores removed blanket")
	_drag(input, level.solution[1])
	_check(state.blankets.size() == 2, "two blankets before restart")
	(screen.get("restart_button") as Button).pressed.emit()
	var popup: ConfirmPopup = screen.get("confirm_popup") as ConfirmPopup
	_check(popup.visible, "restart asks for confirmation")
	popup.confirmed.emit()
	_check(state.blankets.is_empty(), "restart clears board")
	(screen.get("undo_button") as Button).pressed.emit()
	_check(state.blankets.size() == 2, "undo restart restores blankets")
	state.clear()
	await process_frame


func _check_solve(screen: Node) -> void:
	var input: BoardInput = screen.get("board_input") as BoardInput
	var level: LevelData = screen.get("level") as LevelData
	for r: Rect2i in level.solution:
		_check(not bool(screen.get("won")), "not won before last blanket")
		_drag(input, r)
	_check(bool(screen.get("won")), "won after placing whole solution")
	_check(not input.enabled, "input disabled after win")


func _drag(input: BoardInput, r: Rect2i) -> void:
	var a: Vector2 = _cell_pos(input, r.position)
	var b: Vector2 = _cell_pos(input, r.end - Vector2i.ONE)
	_touch(input, a, true)
	if r.size != Vector2i.ONE:
		var drag: InputEventScreenDrag = InputEventScreenDrag.new()
		drag.position = b
		input._gui_input(drag)
	elif input.view.state.level.cat_at(r.position) == null:
		push_warning("1x1 solution rect without a cat")
	_touch(input, b, false)


func _cell_pos(input: BoardInput, c: Vector2i) -> Vector2:
	var g: Vector2 = input.view.get_global_transform() * input.view.cell_center_local(c)
	return input.get_global_transform().affine_inverse() * g


func _touch(input: BoardInput, pos: Vector2, pressed: bool) -> void:
	var ev: InputEventScreenTouch = InputEventScreenTouch.new()
	ev.position = pos
	ev.pressed = pressed
	input._gui_input(ev)


func _scene_name() -> String:
	return str(current_scene.name) if current_scene != null else "null"


func _check(cond: bool, label: String) -> void:
	print(("PASS: " if cond else "FAIL: ") + label)
	if not cond:
		_failed = true
