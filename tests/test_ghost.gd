extends SceneTree

## Day 9: GhostHand, TutorialCaption and Haptics.purr() (headless).
## Uses a SaveManager on a temporary save_path, so the real player save is never read for writing.

const GhostHandScript = preload("res://scripts/board/ghost_hand.gd")
const TutorialCaptionScript = preload("res://scripts/ui/tutorial_caption.gd")
const HapticsScript = preload("res://scripts/core/haptics.gd")
const TEST_SAVE_PATH := "user://test_ghost_save.json"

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
	_host.name = "GhostHost"
	_host.size = Vector2(720.0, 1280.0)
	root.add_child(_host)
	# Let the first (long, loading) frames pass so tween deltas match wall-clock time.
	for i: int in range(3):
		await process_frame

	await _test_play_drag()
	await _test_play_tap()
	await _test_show_at_and_stop()
	await _test_stop_cancels_drag()
	await _test_restart_while_busy()
	await _test_reduce_motion()
	await _test_caption()
	_test_purr()
	_finish()


# --- helpers ---------------------------------------------------------------------------------

func _install_test_save_manager() -> void:
	_remove_existing_node("GameState")
	_remove_existing_node("SaveManager")
	var sm_script: GDScript = load("res://scripts/autoload/save_manager.gd") as GDScript
	_sm = sm_script.new() as Node
	_sm.name = "SaveManager"
	_sm.set("save_path", TEST_SAVE_PATH)
	root.add_child(_sm)
	_check(str(_sm.get("save_path")) == TEST_SAVE_PATH, "SaveManager uses the temporary test save path")


func _set_reduce_motion(on: bool) -> void:
	_sm.call("set_value", "settings.reduce_motion", on)


func _new_hand() -> GhostHandScript:
	var hand: GhostHandScript = GhostHandScript.new()
	_host.add_child(hand)
	return hand


func _wait(sec: float) -> void:
	await create_timer(sec).timeout


func _now() -> float:
	return float(Time.get_ticks_msec()) / 1000.0


# --- GhostHand -------------------------------------------------------------------------------

func _test_play_drag() -> void:
	var hand: GhostHandScript = _new_hand()
	var from_p: Vector2 = Vector2(200.0, 300.0)
	var to_p: Vector2 = Vector2(420.0, 520.0)
	var positions: Array[Vector2] = []
	var finished: Array[int] = [0]
	var finished_at: Array[float] = [-1.0]
	hand.on_drag_progress = func(p: Vector2) -> void: positions.append(p)
	hand.finished.connect(func() -> void:
		finished[0] += 1
		finished_at[0] = _now())

	_check(not hand.is_busy(), "GhostHand is idle before playing")
	_check(hand.mouse_filter == Control.MOUSE_FILTER_IGNORE, "GhostHand mouse_filter is IGNORE")
	_check(hand.size.is_equal_approx(_host.size), "GhostHand is full-rect in its parent")
	var start: float = _now()
	hand.play_drag(from_p, to_p, 0.8)
	_check(hand.is_busy(), "play_drag: is_busy() true right after start")
	_check(hand.visible, "play_drag: hand visible while playing")
	await _wait(0.4)
	_check(hand.is_busy(), "play_drag: still busy mid-way")
	_check(finished[0] == 0, "play_drag: finished not emitted mid-way")
	await _wait(0.8)
	_check(finished[0] == 1, "play_drag: finished emitted exactly once")
	var took: float = finished_at[0] - start
	_check(took >= 0.65 and took <= 1.1, "play_drag: finished after about the duration (%.2f s for 0.8 s)" % took)
	_check(not hand.is_busy(), "play_drag: is_busy() false after finishing")
	_check(not hand.visible, "play_drag: hand hidden after finishing")

	_check(positions.size() >= 3, "on_drag_progress called several times (%d)" % positions.size())
	if positions.size() >= 2:
		_check(positions[0].is_equal_approx(from_p), "on_drag_progress starts at from")
		_check(positions[positions.size() - 1].distance_to(to_p) < 0.5, "on_drag_progress ends at to")
		var monotonic: bool = true
		var on_line: bool = true
		var last_d: float = -1.0
		for p: Vector2 in positions:
			var d: float = p.distance_to(from_p)
			if d + 0.01 < last_d:
				monotonic = false
			last_d = d
			var t: float = clampf((p - from_p).dot(to_p - from_p) / (to_p - from_p).length_squared(), 0.0, 1.0)
			if p.distance_to(from_p.lerp(to_p, t)) > 0.5:
				on_line = false
		_check(monotonic, "on_drag_progress positions move steadily from -> to")
		_check(on_line, "on_drag_progress positions stay on the from -> to line")
	hand.queue_free()


func _test_play_tap() -> void:
	var hand: GhostHandScript = _new_hand()
	var finished: Array[int] = [0]
	var called: Array[int] = [0]
	hand.on_drag_progress = func(_p: Vector2) -> void: called[0] += 1
	hand.finished.connect(func() -> void: finished[0] += 1)
	var start: float = _now()
	hand.play_tap(Vector2(300.0, 400.0))
	_check(hand.is_busy(), "play_tap: busy after start")
	while finished[0] == 0 and _now() - start < 3.0:
		await process_frame
	var took: float = _now() - start
	_check(finished[0] == 1, "play_tap: finished emitted")
	_check(took >= 0.8 and took <= 1.4, "play_tap: lasts about 1 s (%.2f s)" % took)
	_check(not hand.is_busy(), "play_tap: not busy after finishing")
	_check(called[0] == 0, "play_tap: on_drag_progress not used by taps")
	await _wait(0.2)
	_check(finished[0] == 1, "play_tap: finished not emitted twice")
	hand.queue_free()


func _test_show_at_and_stop() -> void:
	var hand: GhostHandScript = _new_hand()
	var finished: Array[int] = [0]
	hand.finished.connect(func() -> void: finished[0] += 1)
	hand.show_at(Vector2(360.0, 600.0))
	_check(hand.is_busy(), "show_at: busy right away")
	await _wait(1.6)
	_check(hand.is_busy(), "show_at: still busy after 1.6 s (stays until stop)")
	_check(hand.visible, "show_at: still visible after 1.6 s")
	_check(finished[0] == 0, "show_at: never emits finished")
	hand.stop()
	_check(not hand.is_busy(), "stop: show_at no longer busy")
	await _wait(0.3)
	_check(not hand.visible, "stop: hand hidden after the 0.15 s fade")
	_check(finished[0] == 0, "stop: show_at did not emit finished")
	hand.queue_free()


func _test_stop_cancels_drag() -> void:
	var hand: GhostHandScript = _new_hand()
	var finished: Array[int] = [0]
	var calls: Array[int] = [0]
	hand.on_drag_progress = func(_p: Vector2) -> void: calls[0] += 1
	hand.finished.connect(func() -> void: finished[0] += 1)
	hand.play_drag(Vector2(100.0, 100.0), Vector2(300.0, 100.0), 0.8)
	await _wait(0.35)
	hand.stop()
	_check(not hand.is_busy(), "stop during play_drag: not busy at once")
	var calls_at_stop: int = calls[0]
	await _wait(0.9)
	_check(finished[0] == 0, "stop during play_drag: finished not emitted")
	_check(calls[0] == calls_at_stop, "stop during play_drag: no more on_drag_progress calls")
	_check(not hand.visible, "stop during play_drag: hand hidden")
	hand.stop()
	_check(not hand.is_busy(), "stop twice is harmless")

	hand.play_drag(Vector2(100.0, 100.0), Vector2(300.0, 100.0), 0.5)
	await _wait(1.0)
	_check(finished[0] == 1, "play_drag after a stop finishes exactly once")
	hand.queue_free()


func _test_restart_while_busy() -> void:
	var hand: GhostHandScript = _new_hand()
	var finished: Array[int] = [0]
	hand.finished.connect(func() -> void: finished[0] += 1)
	hand.play_drag(Vector2(100.0, 100.0), Vector2(300.0, 300.0), 0.6)
	await _wait(0.2)
	hand.play_tap(Vector2(200.0, 200.0))
	_check(hand.is_busy(), "play_tap while dragging: busy with the new animation")
	await _wait(1.5)
	_check(finished[0] == 1, "replacing a running animation emits finished only once (for the last one)")
	hand.queue_free()


func _test_reduce_motion() -> void:
	_set_reduce_motion(true)
	_check(bool(_sm.call("get_value", "settings.reduce_motion", false)), "reduce_motion enabled in memory (temp save)")
	var hand: GhostHandScript = _new_hand()
	var from_p: Vector2 = Vector2(150.0, 200.0)
	var to_p: Vector2 = Vector2(450.0, 260.0)
	var positions: Array[Vector2] = []
	var finished: Array[int] = [0]
	hand.on_drag_progress = func(p: Vector2) -> void: positions.append(p)
	hand.finished.connect(func() -> void: finished[0] += 1)
	var start: float = _now()
	hand.play_drag(from_p, to_p, 0.8)
	_check(hand.is_busy() and hand.visible, "reduce_motion play_drag: shown at once")
	await _wait(0.2)
	_check(positions.size() == 1 and positions[0] == from_p, "reduce_motion: static at from during the first half")
	await _wait(0.4)
	_check(positions.size() == 2 and positions[1] == to_p, "reduce_motion: jumps to to (no glide) for the second half")
	while finished[0] == 0 and _now() - start < 2.0:
		await process_frame
	var took: float = _now() - start
	_check(finished[0] == 1 and took >= 0.7 and took <= 1.1, "reduce_motion play_drag: finished after the duration (%.2f s)" % took)
	_check(positions.size() == 2, "reduce_motion: exactly two positions reported (from, to)")

	hand.show_at(Vector2(300.0, 300.0))
	_check(hand.is_busy() and hand.visible, "reduce_motion show_at: visible and busy")
	await _wait(0.5)
	_check(hand.is_busy(), "reduce_motion show_at: stays until stop")
	hand.stop()
	_check(not hand.visible and not hand.is_busy(), "reduce_motion stop: hidden immediately")

	var tap_done: Array[int] = [0]
	hand.finished.connect(func() -> void: tap_done[0] += 1)
	hand.play_tap(Vector2(300.0, 300.0))
	await _wait(1.3)
	_check(tap_done[0] == 1, "reduce_motion play_tap: finishes")
	hand.queue_free()
	_set_reduce_motion(false)


# --- TutorialCaption -------------------------------------------------------------------------

func _test_caption() -> void:
	var cap: TutorialCaptionScript = TutorialCaptionScript.new()
	_host.add_child(cap)
	cap.size = Vector2(660.0, 10.0)
	_check(not cap.visible, "caption hidden before show_text")
	_check(cap.mouse_filter == Control.MOUSE_FILTER_IGNORE, "caption mouse_filter is IGNORE")
	cap.show_text("Drag your finger!")
	_check(cap.visible and cap.is_showing(), "caption visible after show_text")
	_check(cap.modulate.a < 0.5, "caption starts its fade-in")
	await _wait(0.4)
	_check(is_equal_approx(cap.modulate.a, 1.0), "caption fully faded in after 0.25 s")
	_check(cap.custom_minimum_size.y >= 50.0, "caption sets a minimum height (%.0f)" % cap.custom_minimum_size.y)
	var one_line_h: float = cap.custom_minimum_size.y

	cap.show_text("A cat's number = squares in its blanket. Drag your finger across the cells, then let go! " +
		"This text is far too long and must be cut down to two lines only.")
	_check(cap.custom_minimum_size.y > one_line_h and cap.custom_minimum_size.y < one_line_h * 2.2,
		"long caption wraps to at most 2 lines")

	cap.hide_caption()
	_check(not cap.is_showing(), "caption is_showing false after hide_caption")
	await _wait(0.3)
	_check(not cap.visible, "caption hidden after hide_caption fade")

	_set_reduce_motion(true)
	cap.show_text("Tap a cat with 1")
	_check(cap.visible and is_equal_approx(cap.modulate.a, 1.0), "reduce_motion: caption appears instantly")
	cap.hide_caption()
	_check(not cap.visible, "reduce_motion: caption hides instantly")
	_set_reduce_motion(false)
	cap.queue_free()


# --- Haptics ---------------------------------------------------------------------------------

func _test_purr() -> void:
	_check(not HapticsScript.enabled(), "Haptics disabled headless")
	HapticsScript.purr()
	_check(true, "Haptics.purr() callable headless without errors")
	var pattern: Array[Vector2] = HapticsScript.purr_pattern()
	_check(pattern.size() == 12, "purr has 12 pulses")
	var ok_ms: bool = true
	var peak: float = 0.0
	for p: Vector2 in pattern:
		if p.x < 15.0 or p.x > 35.0:
			ok_ms = false
		peak = maxf(peak, p.y)
	_check(ok_ms, "purr pulses are 15-35 ms")
	_check(is_equal_approx(pattern[0].y, 0.15) and is_equal_approx(pattern[11].y, 0.15) and peak > 0.45,
		"purr amplitude swells 0.15 -> ~0.5 -> 0.15")


# --- bookkeeping -----------------------------------------------------------------------------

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
	if _sm != null:
		_sm.set("_dirty", false)
	_delete_test_files()
	_check(not FileAccess.file_exists(TEST_SAVE_PATH), "Cleanup temporary test save")
	print("Ghost tests finished: %d passed, %d failed" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)
