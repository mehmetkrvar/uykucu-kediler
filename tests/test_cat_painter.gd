extends SceneTree
## Headless unit tests for Stage 2 CatPainter and CatPuppet.
## Covers CatPainter.pamuk_look(), every CatCatalog & SignatureCats look across all 3 poses
## (day & night, normal & golden, facing & animation states), and CatPuppet wake_up / fall_asleep
## signals and _process gating with motion on and off.
## Uses a temporary save path; never touches the player's save.
## Run: godot --headless --path . --script res://tests/test_cat_painter.gd

const TEST_SAVE: String = "user://test_cat_painter_save.json"
const VIEWPORT_SIZE: Vector2 = Vector2(720.0, 1280.0)
const NIGHT_MODE_ON: int = 1
const NIGHT_MODE_OFF: int = 2

var _passed: int = 0
var _failed: int = 0
var _sm: Node = null
var _pal: Node = null
var _old_path: String = ""
var _old_night: int = 0
var _old_hour: int = -1


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	_sm = root.get_node_or_null(^"SaveManager")
	_pal = root.get_node_or_null(^"Palette")

	if _sm != null:
		_old_path = str(_sm.get("save_path"))
		_delete_test_files()
		_sm.set("save_path", TEST_SAVE)
		_sm.call("save_data", {})
		_sm.call("load_data")
	if _pal != null:
		_old_night = int(_pal.get("night_mode"))
		_old_hour = int(_pal.get("hour_override"))
		_pal.set("hour_override", 12)
		_pal.call("set_night_mode", NIGHT_MODE_OFF)

	AppSettings.set_reduce_motion(false)

	_test_pamuk_look()
	await _test_painter_all_looks_and_poses()
	await _test_puppet_motion_on()
	await _test_puppet_motion_off()

	# Restore autoload state cleanly.
	if _sm != null:
		var timer: Timer = _sm.get("_debounce_timer") as Timer
		if timer != null:
			timer.stop()
		_sm.set("save_path", _old_path)
		_sm.call("load_data")
		_delete_test_files()
	if _pal != null:
		_pal.set("hour_override", _old_hour)
		_pal.call("set_night_mode", _old_night)

	print("CatPainter & CatPuppet tests finished: %d passed, %d failed" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _test_pamuk_look() -> void:
	var a: Dictionary = CatPainter.pamuk_look()
	var b: Dictionary = CatPainter.pamuk_look()
	_check(a.has("fur") and a["fur"] is Color, "pamuk_look has Color fur")
	_check(a.has("pattern") and a["pattern"] is StringName, "pamuk_look has StringName pattern")
	_check(a.has("pattern_color") and a["pattern_color"] is Color, "pamuk_look has Color pattern_color")
	_check(a.has("eyes") and a["eyes"] is Array and (a["eyes"] as Array).size() == 2, "pamuk_look has 2 eye colours")
	_check((a["accessory"] as StringName) == &"scarf", "pamuk_look has &'scarf' accessory")
	_check(a.has("ears") and a.has("tail"), "pamuk_look has ears and tail")

	# Mutating one copy does not affect fresh calls.
	a["accessory"] = &""
	_check((b["accessory"] as StringName) == &"scarf", "pamuk_look returns a fresh Dictionary each call")

	# Degenerate null CanvasItem guard must not error.
	CatPainter.draw_cat(null, Vector2(100.0, 100.0), 80.0, b, {})
	_check(true, "CatPainter.draw_cat ignores null CanvasItem safely")


func _test_painter_all_looks_and_poses() -> void:
	var showcase: _CatShowcase = _CatShowcase.new()
	showcase.size = VIEWPORT_SIZE
	root.add_child(showcase)
	await process_frame
	await process_frame

	if _pal != null:
		_pal.call("set_night_mode", NIGHT_MODE_ON)
	showcase.night_mode = true
	showcase.queue_redraw()
	await process_frame
	await process_frame

	if _pal != null:
		_pal.call("set_night_mode", NIGHT_MODE_OFF)
	showcase.night_mode = false
	showcase.queue_redraw()
	await process_frame

	var expected_catalog_draws: int = CatCatalog.TOTAL_COUNT * 3 * 2
	_check(showcase.draw_count >= 2, "CatShowcase executed _draw() in day and night (count=%d)" % showcase.draw_count)
	_check(
		showcase.catalog_draws == expected_catalog_draws,
		"CatPainter drew all %d catalog looks (normal + golden) x 3 poses (%d / %d)" % [
			CatCatalog.TOTAL_COUNT,
			showcase.catalog_draws,
			expected_catalog_draws,
		]
	)
	_check(
		showcase.signature_draws == 24 * 3,
		"CatPainter drew all 24 SignatureCats looks x 3 poses (%d / 72)" % showcase.signature_draws
	)
	_check(showcase.edge_draws >= 10, "CatPainter drew animation & edge-case states (%d)" % showcase.edge_draws)

	root.remove_child(showcase)
	showcase.free()


func _test_puppet_motion_on() -> void:
	AppSettings.set_reduce_motion(false)

	var puppet: CatPuppet = CatPuppet.new()
	puppet.size = Vector2(260.0, 220.0)
	_check(puppet.pose == CatPainter.Pose.CURL, "CatPuppet defaults to Pose.CURL")
	_check(puppet.show_zzz, "CatPuppet defaults to show_zzz == true")
	_check(not puppet.is_awake(), "CatPuppet starts asleep (is_awake == false)")
	_check(puppet.mouse_filter == Control.MOUSE_FILTER_IGNORE, "CatPuppet ignores pointer input")

	root.add_child(puppet)
	await process_frame
	_check(puppet.is_processing(), "CatPuppet runs _process while visible and motion is on")

	# Visibility gating: hiding stops _process.
	puppet.visible = false
	await process_frame
	_check(not puppet.is_processing(), "CatPuppet stops _process when hidden")
	puppet.visible = true
	await process_frame
	_check(puppet.is_processing(), "CatPuppet resumes _process when shown again")

	# Immediate snap helper.
	puppet.set_awake_now(true)
	_check(puppet.is_awake() and puppet.pose == CatPainter.Pose.SIT, "set_awake_now(true) snaps to awake SIT")
	puppet.blink()
	puppet.yawn()
	await process_frame
	puppet.set_awake_now(false)
	_check(not puppet.is_awake() and puppet.pose == CatPainter.Pose.CURL, "set_awake_now(false) snaps to asleep CURL")

	# Animated wake_up emits woke_up after ~1.3 s.
	var woken: Array[int] = [0]
	puppet.woke_up.connect(func() -> void: woken[0] += 1)
	puppet.wake_up(0.0)
	var waited: float = 0.0
	while woken[0] == 0 and waited < 2.2:
		await create_timer(0.05).timeout
		waited += 0.05
	_check(woken[0] == 1, "CatPuppet.wake_up emits woke_up once with motion on (count=%d, t=%.2fs)" % [woken[0], waited])
	_check(puppet.is_awake() and puppet.pose == CatPainter.Pose.SIT, "CatPuppet ends wake_up awake in Pose.SIT")

	# Animated fall_asleep emits fell_asleep after ~1.1 s.
	var slept: Array[int] = [0]
	puppet.fell_asleep.connect(func() -> void: slept[0] += 1)
	puppet.fall_asleep(0.0)
	waited = 0.0
	while slept[0] == 0 and waited < 2.0:
		await create_timer(0.05).timeout
		waited += 0.05
	_check(slept[0] == 1, "CatPuppet.fall_asleep emits fell_asleep once with motion on (count=%d, t=%.2fs)" % [slept[0], waited])
	_check(not puppet.is_awake() and puppet.pose == CatPainter.Pose.CURL, "CatPuppet ends fall_asleep asleep in Pose.CURL")

	# Look switching and night redraw smoke check.
	puppet.look = CatCatalog.look("rare_08")
	if _pal != null:
		_pal.call("set_night_mode", NIGHT_MODE_ON)
	await process_frame
	if _pal != null:
		_pal.call("set_night_mode", NIGHT_MODE_OFF)
	await process_frame

	root.remove_child(puppet)
	puppet.free()


func _test_puppet_motion_off() -> void:
	AppSettings.set_reduce_motion(true)

	var puppet: CatPuppet = CatPuppet.new()
	puppet.size = Vector2(260.0, 220.0)
	puppet.look = CatPainter.pamuk_look()
	root.add_child(puppet)
	await process_frame

	_check(not puppet.is_processing(), "CatPuppet does not run _process when reduce_motion is on")

	# wake_up jumps immediately to awake SIT and emits woke_up deferred.
	var woken: Array[int] = [0]
	puppet.woke_up.connect(func() -> void: woken[0] += 1)
	puppet.wake_up(0.25)
	_check(puppet.is_awake() and puppet.pose == CatPainter.Pose.SIT, "motion off: wake_up jumps straight to awake SIT")
	_check(woken[0] == 0, "motion off: woke_up emission is deferred")
	await process_frame
	await process_frame
	_check(woken[0] == 1, "motion off: wake_up emits woke_up once deferred (count=%d)" % woken[0])

	# fall_asleep jumps immediately to asleep CURL and emits fell_asleep deferred.
	var slept: Array[int] = [0]
	puppet.fell_asleep.connect(func() -> void: slept[0] += 1)
	puppet.fall_asleep(0.25)
	_check(not puppet.is_awake() and puppet.pose == CatPainter.Pose.CURL, "motion off: fall_asleep jumps straight to asleep CURL")
	_check(slept[0] == 0, "motion off: fell_asleep emission is deferred")
	await process_frame
	await process_frame
	_check(slept[0] == 1, "motion off: fall_asleep emits fell_asleep once deferred (count=%d)" % slept[0])
	_check(not puppet.is_processing(), "CatPuppet keeps _process off after transitions with reduce_motion")

	# Static settled Zzz draw in day & night.
	if _pal != null:
		_pal.call("set_night_mode", NIGHT_MODE_ON)
	puppet.queue_redraw()
	await process_frame
	if _pal != null:
		_pal.call("set_night_mode", NIGHT_MODE_OFF)
	puppet.queue_redraw()
	await process_frame

	root.remove_child(puppet)
	puppet.free()
	AppSettings.set_reduce_motion(false)


func _delete_test_files() -> void:
	for suffix: String in ["", ".tmp", ".bak"]:
		var p: String = TEST_SAVE + suffix
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))


func _check(condition: bool, label: String) -> void:
	if condition:
		_passed += 1
		print("PASS: %s" % label)
	else:
		_failed += 1
		print("FAIL: %s" % label)


## Exercises CatPainter.draw_cat across every catalog look, signature look, pose, and state edge case.
class _CatShowcase extends Control:
	var night_mode: bool = false
	var draw_count: int = 0
	var catalog_draws: int = 0
	var signature_draws: int = 0
	var edge_draws: int = 0

	func _draw() -> void:
		draw_count += 1
		catalog_draws = 0
		signature_draws = 0
		edge_draws = 0

		var poses: Array[int] = [
			CatPainter.Pose.CURL,
			CatPainter.Pose.LOAF,
			CatPainter.Pose.SIT,
		]

		# Every CatCatalog look (normal and golden) in all 3 poses.
		var all_ids: PackedStringArray = CatCatalog.ids()
		var col: int = 0
		var row: int = 0
		for cat_id: String in all_ids:
			var normal_look: Dictionary = CatCatalog.look(cat_id, false)
			var golden_look: Dictionary = CatCatalog.look(cat_id, true)
			for p: int in poses:
				var c_n: Vector2 = Vector2(36.0 + float(col) * 44.0, 36.0 + float(row) * 40.0)
				CatPainter.draw_cat(self, c_n, 34.0, normal_look, {
					"pose": p,
					"night": night_mode,
					"facing": 1 if (col % 2 == 0) else -1,
				})
				catalog_draws += 1

				var c_g: Vector2 = c_n + Vector2(0.0, 360.0)
				CatPainter.draw_cat(self, c_g, 34.0, golden_look, {
					"pose": p,
					"night": night_mode,
				})
				catalog_draws += 1

				col += 1
				if col >= 15:
					col = 0
					row += 1

		# Every SignatureCats look (rooms 0..23) in all 3 poses.
		var s_col: int = 0
		var s_row: int = 0
		for r: int in 24:
			var s_look: Dictionary = SignatureCats.look(r)
			for p: int in poses:
				var pos: Vector2 = Vector2(54.0 + float(s_col) * 82.0, 760.0 + float(s_row) * 76.0)
				CatPainter.draw_cat(self, pos, 56.0, s_look, {
					"pose": p,
					"night": night_mode,
				})
				signature_draws += 1
			s_col += 1
			if s_col >= 8:
				s_col = 0
				s_row += 1

		# Pamuk hero + animation states + edge cases.
		var pamuk: Dictionary = CatPainter.pamuk_look()
		var edge_states: Array[Dictionary] = [
			{"pose": CatPainter.Pose.SIT, "eye_open": 1.0, "breath": 1.0, "tail": 1.0, "night": night_mode},
			{"pose": CatPainter.Pose.SIT, "eye_open": 0.5, "breath": -1.0, "tail": -1.0, "ear_twitch": 1.0, "night": night_mode},
			{"pose": CatPainter.Pose.SIT, "eye_open": 0.0, "ear_twitch": -1.0, "facing": -1, "night": night_mode},
			{"pose": CatPainter.Pose.SIT, "yawn": 0.6, "night": night_mode},
			{"pose": CatPainter.Pose.SIT, "yawn": 1.0, "night": night_mode},
			{"pose": CatPainter.Pose.LOAF, "eye_open": 0.4, "yawn": 0.8, "facing": -1, "night": night_mode},
			{"pose": CatPainter.Pose.CURL, "eye_open": 0.0, "tail": 0.8, "breath": 0.6, "night": night_mode},
			{"pose": CatPainter.Pose.CURL, "eye_open": 0.8, "yawn": 0.9, "alpha": 0.5, "night": night_mode},
			{"pose": CatPainter.Pose.SIT, "alpha": 0.0, "night": night_mode},
			{"pose": CatPainter.Pose.LOAF, "night": night_mode},
		]
		for i: int in edge_states.size():
			CatPainter.draw_cat(self, Vector2(64.0 + float(i) * 64.0, 1080.0), 72.0, pamuk, edge_states[i])
			edge_draws += 1

		# Empty look & degenerate sizes (must not crash or push errors).
		CatPainter.draw_cat(self, Vector2(360.0, 1180.0), 64.0, {}, {"night": night_mode})
		CatPainter.draw_cat(self, Vector2(360.0, 1180.0), 0.0, pamuk, {})
		CatPainter.draw_cat(self, Vector2(360.0, 1180.0), -12.0, pamuk, {})
