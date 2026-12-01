extends SceneTree

## Headless tests for Day 10 CatView animations:
## curl into SLEEPING (~0.4 s), play_sleep(delay), wake stretch out of SLEEPING (~0.35 s),
## rising "z" via spawn_zzz (~1.6 s) and automatic timer (2.5-4.0 s, max 2),
## no z while awake, _process stopping when idle, and reduce_motion via a temp SaveManager.
## Run: godot --headless --path . --script res://tests/test_cat_fx.gd

const CatViewScript = preload("res://scripts/board/cat_view.gd")
const CatDataScript = preload("res://scripts/core/cat_data.gd")
const SaveManagerScript = preload("res://scripts/autoload/save_manager.gd")

const TEST_SAVE_PATH: String = "user://test_cat_fx_save.json"

var _passed: int = 0
var _failed: int = 0
var _sm: Node = null
var _host: Control = null


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	# Wait one frame so project autoloads finish entering root before swapping SaveManager.
	await process_frame

	_delete_test_files()
	_remove_existing_node("GameState")
	_remove_existing_node("SaveManager")

	_sm = SaveManagerScript.new() as Node
	_sm.name = "SaveManager"
	_sm.set("save_path", TEST_SAVE_PATH)
	root.add_child(_sm)
	_sm.call("set_value", "settings.reduce_motion", false)

	_host = Control.new()
	_host.name = "CatFxTestHost"
	_host.size = Vector2(200.0, 200.0)
	root.add_child(_host)

	await _test_idle_initial_state()
	await _test_curl_transition_into_sleeping()
	await _test_play_sleep_respects_delay()
	await _test_wake_stretch_leaving_sleeping()
	await _test_spawn_zzz_lifetime()
	await _test_auto_zzz_interval_and_max_two()
	await _test_no_zzz_while_awake()
	await _test_reduce_motion_path()

	_finish()


# ---------------------------------------------------------------------------
# Tests
# ---------------------------------------------------------------------------

func _test_idle_initial_state() -> void:
	var cv: CatViewScript = _make_cat(Vector2i(0, 0), 4)
	await process_frame

	_check(cv.state == CatViewScript.State.WAITING, "Initial state is WAITING")
	_check(not cv.is_curling() and not cv.is_stretching(), "Initial cat is not curling or stretching")
	_check(cv.zzz_count() == 0, "Initial awake cat has 0 rising z")
	_check(not cv.is_processing(), "Processing is disabled while idle in WAITING")

	await _free_cat(cv)


func _test_curl_transition_into_sleeping() -> void:
	var cv: CatViewScript = _make_cat(Vector2i(1, 0), 4)
	await process_frame

	var t0: int = Time.get_ticks_msec()
	cv.set_state(CatViewScript.State.SLEEPING)

	_check(cv.state == CatViewScript.State.SLEEPING, "set_state(SLEEPING) sets state immediately")
	_check(cv.is_curling(), "set_state(SLEEPING) starts a curl transition")
	_check(cv.is_processing(), "Processing is enabled during curl transition")

	await create_timer(0.14).timeout
	_check(
		cv.is_curling() and cv._curl_progress > 0.05 and cv._curl_progress < 0.95,
		"Cat is mid-curl at ~0.14 s (progress=%.2f)" % cv._curl_progress
	)
	_check(cv._breath_tween == null, "Breathing loop waits until curl finishes")

	await _wait_until(func() -> bool: return not cv.is_curling(), 1200)
	var elapsed_ms: int = Time.get_ticks_msec() - t0

	_check(not cv.is_curling() and is_equal_approx(cv._curl_progress, 1.0), "Curl finishes cleanly at progress 1.0")
	_check(elapsed_ms >= 320 and elapsed_ms <= 850, "Curl ends after ~0.4 s (%d ms)" % elapsed_ms)
	_check(cv._breath_tween != null and cv._breath_tween.is_valid(), "Breathing loop starts after curl ends")
	_check(not cv.is_processing(), "Processing stops once curl finishes with no rising z")

	await _free_cat(cv)


func _test_play_sleep_respects_delay() -> void:
	var cv: CatViewScript = _make_cat(Vector2i(2, 0), 3)
	await process_frame

	var delay_sec: float = 0.35
	var t0: int = Time.get_ticks_msec()
	cv.play_sleep(delay_sec)

	_check(
		cv.state == CatViewScript.State.WAITING and not cv.is_curling() and not cv.is_processing(),
		"play_sleep(0.35) does not enter SLEEPING immediately"
	)

	await create_timer(0.16).timeout
	_check(
		cv.state == CatViewScript.State.WAITING and not cv.is_curling(),
		"play_sleep(0.35) respects delay before sleeping"
	)

	await _wait_until(func() -> bool: return cv.state == CatViewScript.State.SLEEPING, 1200)
	var delay_ms: int = Time.get_ticks_msec() - t0
	_check(
		cv.state == CatViewScript.State.SLEEPING and delay_ms >= 280,
		"play_sleep(0.35) transitions to SLEEPING after delay (%d ms)" % delay_ms
	)
	_check(cv.is_curling() and cv.is_processing(), "play_sleep(0.35) starts curl after delay")

	await _wait_until(func() -> bool: return not cv.is_curling(), 1200)
	var total_ms: int = Time.get_ticks_msec() - t0
	_check(
		not cv.is_curling() and is_equal_approx(cv._curl_progress, 1.0) and total_ms >= 640,
		"play_sleep(0.35) finishes curl after delay + ~0.4 s (%d ms)" % total_ms
	)
	_check(not cv.is_processing(), "Processing stops after play_sleep curl finishes")

	await _free_cat(cv)


func _test_wake_stretch_leaving_sleeping() -> void:
	var cv: CatViewScript = _make_cat(Vector2i(0, 1), 4)
	await process_frame

	cv.set_state(CatViewScript.State.SLEEPING)
	await _wait_until(func() -> bool: return not cv.is_curling(), 1200)
	_check(not cv.is_curling() and not cv.is_processing(), "Cat is curled and idle before wake test")

	var t0: int = Time.get_ticks_msec()
	cv.set_state(CatViewScript.State.WAITING)

	_check(cv.state == CatViewScript.State.WAITING, "Leaving SLEEPING updates state to WAITING immediately")
	_check(cv.is_stretching() and cv.is_processing(), "Leaving SLEEPING starts wake stretch and enables processing")

	await create_timer(0.12).timeout
	_check(
		cv.is_stretching() and cv._stretch_progress > 0.05 and cv._stretch_progress < 0.95,
		"Wake stretch is active mid-animation (progress=%.2f)" % cv._stretch_progress
	)

	await _wait_until(func() -> bool: return not cv.is_stretching(), 1200)
	var elapsed_ms: int = Time.get_ticks_msec() - t0
	_check(not cv.is_stretching(), "Wake stretch finishes cleanly")
	_check(elapsed_ms >= 260 and elapsed_ms <= 800, "Wake stretch ends after ~0.35 s (%d ms)" % elapsed_ms)
	_check(not cv.is_processing(), "Processing stops once wake stretch finishes")

	# Leaving SLEEPING into RESTLESS also plays wake stretch.
	cv.set_state(CatViewScript.State.SLEEPING)
	await _wait_until(func() -> bool: return not cv.is_curling(), 1200)
	cv.set_state(CatViewScript.State.RESTLESS)
	_check(cv.is_stretching() and cv.is_processing(), "Leaving SLEEPING into RESTLESS plays wake stretch")
	await _wait_until(func() -> bool: return not cv.is_stretching(), 1200)
	_check(not cv.is_stretching() and not cv.is_processing(), "Processing stops after SLEEPING->RESTLESS stretch")

	# WAITING -> RESTLESS does not trigger wake stretch.
	var cv2: CatViewScript = _make_cat(Vector2i(1, 1), 2)
	await process_frame
	cv2.set_state(CatViewScript.State.RESTLESS)
	_check(
		not cv2.is_stretching() and not cv2.is_processing(),
		"WAITING->RESTLESS does not play wake stretch or enable processing"
	)

	await _free_cat(cv)
	await _free_cat(cv2)


func _test_spawn_zzz_lifetime() -> void:
	var cv: CatViewScript = _make_cat(Vector2i(2, 1), 4)
	await process_frame

	cv.set_state(CatViewScript.State.SLEEPING)
	await _wait_until(func() -> bool: return not cv.is_curling(), 1200)
	_check(cv.zzz_count() == 0 and not cv.is_processing(), "No z active and idle before spawn_zzz")

	var t0: int = Time.get_ticks_msec()
	cv.spawn_zzz()
	_check(cv.zzz_count() == 1 and cv.is_processing(), "spawn_zzz adds a rising z and enables processing")

	await create_timer(0.6).timeout
	_check(cv.zzz_count() == 1 and cv.is_processing(), "Rising z remains alive around 0.6 s")

	await _wait_until(func() -> bool: return cv.zzz_count() == 0, 2600)
	var elapsed_ms: int = Time.get_ticks_msec() - t0
	_check(cv.zzz_count() == 0, "Rising z disappears after its lifetime")
	_check(elapsed_ms >= 1450 and elapsed_ms <= 2300, "Rising z disappears after ~1.6 s (%d ms)" % elapsed_ms)
	_check(not cv.is_processing(), "Processing stops once rising z disappears")

	await _free_cat(cv)


func _test_auto_zzz_interval_and_max_two() -> void:
	var cv: CatViewScript = _make_cat(Vector2i(0, 2), 4)
	await process_frame

	cv.set_state(CatViewScript.State.SLEEPING)
	await _wait_until(func() -> bool: return not cv.is_curling(), 1200)

	var z_timer: Timer = cv._zzz_timer
	_check(z_timer != null and not z_timer.is_stopped(), "Automatic z timer is active while sleeping")
	if z_timer != null:
		_check(
			z_timer.wait_time >= CatViewScript.ZZZ_MIN_INTERVAL_SEC - 0.001
			and z_timer.wait_time <= CatViewScript.ZZZ_MAX_INTERVAL_SEC + 0.001,
			"Automatic z interval is in 2.5-4.0 s (%.2f s)" % z_timer.wait_time
		)
		# Fast-forward the real Timer once to verify signal wiring and next-interval scheduling.
		z_timer.start(0.05)
		await _wait_until(func() -> bool: return cv.zzz_count() >= 1, 600)
		_check(cv.zzz_count() == 1 and cv.is_processing(), "Automatic z timer spawns a rising z on timeout")
		_check(
			z_timer.wait_time >= CatViewScript.ZZZ_MIN_INTERVAL_SEC - 0.001
			and z_timer.wait_time <= CatViewScript.ZZZ_MAX_INTERVAL_SEC + 0.001,
			"Automatic z reschedules in 2.5-4.0 s (%.2f s)" % z_timer.wait_time
		)

	# Trigger automatic spawn repeatedly: must cap at max 2 alive.
	for _i: int in range(5):
		cv._on_zzz_timeout()
	_check(cv.zzz_count() == 2, "Max 2 automatic z letters alive at once (got %d)" % cv.zzz_count())

	await _wait_until(func() -> bool: return cv.zzz_count() == 0, 2600)
	_check(cv.zzz_count() == 0 and not cv.is_processing(), "Processing stops once automatic z letters disappear")

	await _free_cat(cv)


func _test_no_zzz_while_awake() -> void:
	var cv: CatViewScript = _make_cat(Vector2i(1, 2), 4)
	await process_frame

	# WAITING
	cv.spawn_zzz()
	cv._on_zzz_timeout()
	_check(cv.zzz_count() == 0 and not cv.is_processing(), "No rising z allowed while WAITING")
	_check(cv._zzz_timer != null and cv._zzz_timer.is_stopped(), "Automatic z timer stopped while WAITING")

	# RESTLESS
	cv.set_state(CatViewScript.State.RESTLESS)
	cv.spawn_zzz()
	cv._on_zzz_timeout()
	_check(cv.zzz_count() == 0 and not cv.is_processing(), "No rising z allowed while RESTLESS")
	_check(cv._zzz_timer != null and cv._zzz_timer.is_stopped(), "Automatic z timer stopped while RESTLESS")

	# Leaving SLEEPING immediately clears any active rising z and stops timer.
	cv.set_state(CatViewScript.State.SLEEPING)
	await _wait_until(func() -> bool: return not cv.is_curling(), 1200)
	cv.spawn_zzz()
	_check(cv.zzz_count() == 1, "Sleeping cat has 1 rising z before waking")
	cv.set_state(CatViewScript.State.WAITING)
	_check(
		cv.zzz_count() == 0 and cv._zzz_timer != null and cv._zzz_timer.is_stopped(),
		"Waking clears rising z and stops automatic z timer"
	)
	await _wait_until(func() -> bool: return not cv.is_stretching(), 1200)
	_check(cv.zzz_count() == 0 and not cv.is_processing(), "Awake cat stays at 0 z and stops processing")

	await _free_cat(cv)


func _test_reduce_motion_path() -> void:
	_sm.call("set_value", "settings.reduce_motion", true)
	_check(
		bool(_sm.call("get_value", "settings.reduce_motion", false)) == true,
		"Temp SaveManager enables settings.reduce_motion"
	)

	var cv: CatViewScript = _make_cat(Vector2i(2, 2), 4)
	await process_frame

	cv.set_state(CatViewScript.State.SLEEPING)
	_check(cv.state == CatViewScript.State.SLEEPING, "reduce_motion: set_state(SLEEPING) sets state")
	_check(
		not cv.is_curling() and is_equal_approx(cv._curl_progress, 1.0),
		"reduce_motion: curl is instant (no curl animation)"
	)
	_check(cv._breath_tween == null, "reduce_motion: breathing tween is skipped")
	_check(cv._zzz_timer != null and cv._zzz_timer.is_stopped(), "reduce_motion: automatic z timer stays stopped")
	_check(not cv.is_processing(), "reduce_motion: processing stays off on SLEEPING")

	cv.spawn_zzz()
	cv._on_zzz_timeout()
	_check(
		cv.zzz_count() == 0 and not cv.is_processing(),
		"reduce_motion: no rising z created by spawn_zzz or timer"
	)

	# Trigger a redraw frame at 68 px cell size to exercise static "z" draw path.
	cv.queue_redraw()
	await process_frame

	cv.set_state(CatViewScript.State.WAITING)
	_check(
		cv.state == CatViewScript.State.WAITING
		and not cv.is_stretching()
		and is_equal_approx(cv._curl_progress, 0.0)
		and not cv.is_processing(),
		"reduce_motion: leaving SLEEPING is instant with no wake stretch"
	)

	cv.play_sleep(0.18)
	await create_timer(0.06).timeout
	_check(cv.state == CatViewScript.State.WAITING, "reduce_motion: play_sleep still respects delay")
	await _wait_until(func() -> bool: return cv.state == CatViewScript.State.SLEEPING, 800)
	_check(
		cv.state == CatViewScript.State.SLEEPING
		and not cv.is_curling()
		and is_equal_approx(cv._curl_progress, 1.0)
		and not cv.is_processing(),
		"reduce_motion: play_sleep enters instant sleeping pose after delay"
	)

	await _free_cat(cv)
	_sm.call("set_value", "settings.reduce_motion", false)


# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------

func _make_cat(pos: Vector2i, number: int, kind_name: String = "normal") -> CatViewScript:
	var data: CatDataScript = CatDataScript.from_dict({
		"x": pos.x,
		"y": pos.y,
		"n": number,
		"kind": kind_name,
	})
	var cv: CatViewScript = CatViewScript.new()
	cv.size = Vector2(68.0, 68.0)
	cv.setup(data)
	_host.add_child(cv)
	return cv


func _free_cat(cv: CatViewScript) -> void:
	if cv != null and is_instance_valid(cv):
		if cv.get_parent() != null:
			cv.get_parent().remove_child(cv)
		cv.free()
	await process_frame


func _wait_until(cond: Callable, timeout_ms: int) -> void:
	var t0: int = Time.get_ticks_msec()
	while not bool(cond.call()) and Time.get_ticks_msec() - t0 < timeout_ms:
		await process_frame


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


func _check(condition: bool, label: String) -> void:
	if condition:
		_passed += 1
		print("PASS: %s" % label)
	else:
		_failed += 1
		print("FAIL: %s" % label)


func _finish() -> void:
	if _host != null and is_instance_valid(_host):
		if _host.get_parent() != null:
			_host.get_parent().remove_child(_host)
		_host.free()
		_host = null

	if _sm != null and is_instance_valid(_sm):
		if _sm.get_parent() != null:
			_sm.get_parent().remove_child(_sm)
		_sm.free()
		_sm = null

	_delete_test_files()
	_check(not FileAccess.file_exists(TEST_SAVE_PATH), "Cleanup temp save file")
	print("Cat fx tests finished: %d passed, %d failed" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)
