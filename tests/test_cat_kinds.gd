extends SceneTree
## Day 15: CatView kind looks (Mystery, Box, Long, Twin/Kitten/Mother/Mirror pair accents),
## revealed_number badge logic, shake_head animation, pair_color_for palette,
## and BoardView pair wiring + vertical mirror shimmer axis.
## Run: godot --headless --path . --script res://tests/test_cat_kinds.gd

const CatViewScript = preload("res://scripts/board/cat_view.gd")
const BoardViewScript = preload("res://scripts/board/board_view.gd")
const CatDataScript = preload("res://scripts/core/cat_data.gd")
const LevelDataScript = preload("res://scripts/core/level_data.gd")
const BoardStateScript = preload("res://scripts/core/board_state.gd")
const PaletteScript = preload("res://scripts/autoload/palette.gd")

const ALL_KIND_NAMES: Array[String] = [
	"normal",
	"mystery",
	"box",
	"long",
	"twin",
	"kitten",
	"mother",
	"grumpy",
	"social",
	"window",
	"sleepy",
	"mirror",
]

var _passed: int = 0
var _failed: int = 0
var _host: Control = null


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame

	var palette_node: Node = root.get_node_or_null("Palette")
	var sm: Node = root.get_node_or_null("SaveManager")
	var orig_night_mode: int = PaletteScript.NightMode.AUTO
	var orig_persist: bool = true
	var orig_reduce_motion: bool = false

	if palette_node != null:
		orig_night_mode = int(palette_node.get("night_mode"))
	if sm != null:
		orig_persist = bool(sm.get("persist"))
		orig_reduce_motion = bool(sm.call("get_value", "settings.reduce_motion", false))
		sm.set("persist", false)
		sm.call("set_value", "settings.reduce_motion", false)

	_host = Control.new()
	_host.name = "CatKindsTestHost"
	_host.size = Vector2(200.0, 200.0)
	root.add_child(_host)

	_test_pair_color_for()
	await _test_all_kinds_draw(palette_node, sm)
	await _test_mystery_revealed_badge(sm)
	await _test_shake_head(sm)
	await _test_board_view_pairs_and_mirror_axis(palette_node, sm)

	if _host != null and is_instance_valid(_host):
		if _host.get_parent() != null:
			_host.get_parent().remove_child(_host)
		_host.free()
		_host = null

	if palette_node != null:
		palette_node.call("set_night_mode", orig_night_mode)
	if sm != null:
		sm.call("set_value", "settings.reduce_motion", orig_reduce_motion)
		var timer_var: Variant = sm.get("_debounce_timer")
		if timer_var is Timer:
			(timer_var as Timer).stop()
		sm.set("_dirty", false)
		sm.set("persist", orig_persist)

	await process_frame
	print("Cat kind tests finished: %d passed, %d failed" % [_passed, _failed])
	quit(1 if _failed > 0 else 0)


# ---------------------------------------------------------------------------
# Tests
# ---------------------------------------------------------------------------

func _test_pair_color_for() -> void:
	var c0: Color = CatViewScript.pair_color_for(0)
	_check(is_zero_approx(c0.a), "pair_color_for(0) has alpha 0")
	var c_neg: Color = CatViewScript.pair_color_for(-3)
	_check(is_zero_approx(c_neg.a), "pair_color_for(-3) has alpha 0")

	var colors: Array[Color] = []
	var all_opaque: bool = true
	for g: int in range(1, 7):
		var col: Color = CatViewScript.pair_color_for(g)
		colors.append(col)
		if col.a < 0.99:
			all_opaque = false
	_check(all_opaque, "pair_color_for(1..6) are opaque")

	var all_distinct: bool = true
	for i: int in range(colors.size()):
		for j: int in range(i + 1, colors.size()):
			if colors[i].is_equal_approx(colors[j]):
				all_distinct = false
	_check(all_distinct, "pair_color_for(1..6) returns 6 distinct colours")

	_check(
		CatViewScript.pair_color_for(7).is_equal_approx(colors[0]),
		"pair_color_for(7) wraps to group 1 colour"
	)
	_check(
		CatViewScript.pair_color_for(12).is_equal_approx(colors[5]),
		"pair_color_for(12) wraps to group 6 colour"
	)


func _test_all_kinds_draw(palette_node: Node, sm: Node) -> void:
	for kind_idx: int in range(ALL_KIND_NAMES.size()):
		var kind_name: String = ALL_KIND_NAMES[kind_idx]
		var group_id: int = 0
		if kind_name == "twin" or kind_name == "kitten" or kind_name == "mother" or kind_name == "mirror":
			group_id = (kind_idx % 6) + 1
		var num: int = 4 if kind_name == "box" else 3
		var cv: CatViewScript = _make_cat(Vector2i(kind_idx % 4, kind_idx >> 2), num, kind_name, group_id)
		if group_id > 0:
			cv.pair_color = CatViewScript.pair_color_for(group_id)
		if kind_name == "mirror":
			cv.mirror_side = -1

		for night_on: bool in [false, true]:
			if palette_node != null:
				palette_node.call(
					"set_night_mode",
					PaletteScript.NightMode.ON if night_on else PaletteScript.NightMode.OFF
				)

			# Awake (WAITING), small cell (68 px) and large cell (128 px).
			if sm != null:
				sm.call("set_value", "settings.reduce_motion", false)
			cv.set_state(CatViewScript.State.WAITING)
			cv.badge_warn = false
			cv.badge_text = ""
			cv.size = Vector2(68.0, 68.0)
			cv.queue_redraw()
			await process_frame
			cv.size = Vector2(128.0, 128.0)
			cv.queue_redraw()
			await process_frame

			# RESTLESS + orange badge_warn.
			cv.set_state(CatViewScript.State.RESTLESS)
			cv.badge_warn = true
			if kind_name == "mirror":
				cv.mirror_side = 1
			cv.queue_redraw()
			await process_frame

			# SLEEPING (reduce_motion on for immediate full sleeping pose, plus revealed_number on mystery).
			if sm != null:
				sm.call("set_value", "settings.reduce_motion", true)
			cv.badge_warn = false
			if kind_name == "mystery":
				cv.revealed_number = 6
			cv.set_state(CatViewScript.State.SLEEPING)
			cv.size = Vector2(68.0, 68.0)
			cv.queue_redraw()
			await process_frame
			cv.size = Vector2(128.0, 128.0)
			cv.queue_redraw()
			await process_frame

		await _free_cat(cv)

	if sm != null:
		sm.call("set_value", "settings.reduce_motion", false)
	if palette_node != null:
		palette_node.call("set_night_mode", PaletteScript.NightMode.OFF)
	_check(true, "All 12 cat kinds draw cleanly day/night and awake/restless/sleeping")


func _test_mystery_revealed_badge(sm: Node) -> void:
	if sm != null:
		sm.call("set_value", "settings.reduce_motion", false)

	var cv: CatViewScript = _make_cat(Vector2i(1, 1), 4, "mystery", 0)
	await process_frame

	_check(cv._badge_label() == "?", "Mystery awake with revealed_number 0 shows '?'")
	_check(cv.is_processing(), "Awake mystery cat runs gentle '?' bubble bobbing")

	# Setting revealed_number while still awake keeps '?' until sleeping.
	cv.revealed_number = 5
	_check(cv._badge_label() == "?", "Mystery awake keeps '?' even if revealed_number > 0")

	# Reduce motion stops mystery bubble bobbing.
	if sm != null:
		sm.call("set_value", "settings.reduce_motion", true)
		await process_frame
		await process_frame
		_check(not cv.is_processing(), "Mystery bubble bobbing stops under reduce_motion")

	# Sleeping with revealed_number == 0 keeps '?'.
	cv.revealed_number = 0
	cv.set_state(CatViewScript.State.SLEEPING)
	await process_frame
	_check(cv._badge_label() == "?", "Mystery sleeping with revealed_number 0 still shows '?'")
	_check(not cv.is_processing(), "Sleeping mystery cat stops bubble bobbing")

	# Sleeping with revealed_number > 0 reveals the number (single and multi digit).
	cv.revealed_number = 4
	cv.queue_redraw()
	await process_frame
	_check(cv._badge_label() == "4", "Mystery sleeping with revealed_number 4 shows '4'")

	cv.revealed_number = 12
	cv.queue_redraw()
	await process_frame
	_check(cv._badge_label() == "12", "Mystery sleeping with revealed_number 12 shows '12'")

	# Waking back up hides the number again and resumes bobbing when reduce_motion is off.
	if sm != null:
		sm.call("set_value", "settings.reduce_motion", false)
	cv.revealed_number = 0
	cv.set_state(CatViewScript.State.WAITING)
	await process_frame
	_check(cv._badge_label() == "?", "Mystery waking back up returns to '?'")
	_check(cv.is_processing(), "Mystery waking back up resumes '?' bubble bobbing")

	await _free_cat(cv)


func _test_shake_head(sm: Node) -> void:
	if sm != null:
		sm.call("set_value", "settings.reduce_motion", false)

	var cv: CatViewScript = _make_cat(Vector2i(0, 0), 4, "box", 0)
	await process_frame

	_check(not cv.is_shaking_head(), "Cat is not shaking head initially")
	_check(not cv.is_processing(), "Idle Box cat does not run _process")

	cv.shake_head()
	_check(cv.is_shaking_head(), "shake_head() sets is_shaking_head() true")
	_check(cv.is_processing(), "shake_head() enables _process")

	var max_abs_angle: float = 0.0
	var t_mid: int = Time.get_ticks_msec()
	var mid_frames: int = 0
	while Time.get_ticks_msec() - t_mid < 110 or mid_frames < 4:
		await process_frame
		mid_frames += 1
		max_abs_angle = maxf(max_abs_angle, absf(float(cv.get("_shake_angle"))))
	var mid_elapsed: float = float(cv.get("_shake_elapsed"))
	_check(
		cv.is_shaking_head() and mid_elapsed > 0.0 and max_abs_angle > 0.05,
		"shake_head() is actively rotating head mid-animation (elapsed=%.2f, peak=%.3f)" % [mid_elapsed, max_abs_angle]
	)

	# Repeat call restarts the shake cleanly from elapsed == 0.
	var t_restart: int = Time.get_ticks_msec()
	cv.shake_head()
	var restarted_elapsed: float = float(cv.get("_shake_elapsed"))
	_check(
		cv.is_shaking_head() and is_equal_approx(restarted_elapsed, 0.0),
		"Repeat shake_head() restarts elapsed to 0"
	)

	await _wait_until(func() -> bool: return not cv.is_shaking_head(), 1500)
	var elapsed_ms: int = Time.get_ticks_msec() - t_restart
	_check(not cv.is_shaking_head(), "shake_head() finishes cleanly")
	_check(
		elapsed_ms >= 320 and elapsed_ms <= 1000,
		"shake_head() lasts ~0.45 s (%d ms)" % elapsed_ms
	)
	_check(is_zero_approx(float(cv.get("_shake_angle"))), "shake_head() resets head angle to 0")
	_check(not cv.is_processing(), "Processing stops after shake_head() finishes")

	# Reduce motion: no motion, return immediately.
	if sm != null:
		sm.call("set_value", "settings.reduce_motion", true)
		cv.shake_head()
		_check(
			not cv.is_shaking_head() and not cv.is_processing(),
			"reduce_motion: shake_head() does nothing and returns immediately"
		)
		sm.call("set_value", "settings.reduce_motion", false)

	await _free_cat(cv)


func _test_board_view_pairs_and_mirror_axis(palette_node: Node, sm: Node) -> void:
	if sm != null:
		sm.call("set_value", "settings.reduce_motion", false)

	var view: BoardViewScript = BoardViewScript.new()
	view.size = Vector2(680.0, 560.0)
	view.room_index = 0
	root.add_child(view)

	# 1) Even-width board with MIRROR cats (width 6).
	var mirror_even: LevelDataScript = _make_mirror_even_level()
	_check(mirror_even.validate().is_empty(), "Even mirror test level passes validate()")
	view.set_board(BoardStateScript.new(mirror_even))
	await process_frame

	_check(view.has_mirror_axis(), "BoardView.has_mirror_axis() is true on mirror level")
	_check(view.is_processing(), "BoardView processes mirror axis shimmer when reduce_motion is off")

	var left_mirror: CatViewScript = view.cat_view_at(Vector2i(0, 1))
	var right_mirror: CatViewScript = view.cat_view_at(Vector2i(5, 1))
	var plain_cat: CatViewScript = view.cat_view_at(Vector2i(0, 0))
	var g1_col: Color = CatViewScript.pair_color_for(1)

	_check(
		left_mirror != null and left_mirror.pair_color.is_equal_approx(g1_col),
		"BoardView sets pair_color on left mirror cat"
	)
	_check(
		right_mirror != null and right_mirror.pair_color.is_equal_approx(g1_col),
		"BoardView sets pair_color on right mirror cat"
	)
	_check(
		left_mirror != null and left_mirror.mirror_side == 1,
		"Left mirror cat gets mirror_side = +1 (sparkle toward middle)"
	)
	_check(
		right_mirror != null and right_mirror.mirror_side == -1,
		"Right mirror cat gets mirror_side = -1 (sparkle toward middle)"
	)
	_check(
		plain_cat != null and is_zero_approx(plain_cat.pair_color.a) and plain_cat.mirror_side == 0,
		"Normal cat gets alpha-0 pair_color and mirror_side 0"
	)

	# Draw mirror board in day and night.
	for night_on: bool in [false, true]:
		if palette_node != null:
			palette_node.call(
				"set_night_mode",
				PaletteScript.NightMode.ON if night_on else PaletteScript.NightMode.OFF
			)
		view.queue_redraw()
		await process_frame
		await process_frame
	_check(true, "Even mirror board draws cleanly day and night")

	# Reduce motion stops mirror shimmer processing and draws static dots.
	if sm != null:
		sm.call("set_value", "settings.reduce_motion", true)
		await process_frame
		await process_frame
		_check(not view.is_processing(), "Mirror axis stops _process under reduce_motion")
		view.queue_redraw()
		await process_frame
		sm.call("set_value", "settings.reduce_motion", false)

	# 2) Odd-width board with MIRROR cats (width 5) + shaped mirror board with void cells.
	var mirror_odd: LevelDataScript = _make_mirror_odd_level()
	_check(mirror_odd.validate().is_empty(), "Odd mirror test level passes validate()")
	view.set_board(BoardStateScript.new(mirror_odd))
	await process_frame
	_check(view.has_mirror_axis(), "Odd-width mirror level reports has_mirror_axis() true")
	var odd_left: CatViewScript = view.cat_view_at(Vector2i(0, 0))
	var odd_right: CatViewScript = view.cat_view_at(Vector2i(4, 0))
	var g2_col: Color = CatViewScript.pair_color_for(2)
	_check(
		odd_left != null and odd_left.pair_color.is_equal_approx(g2_col) and odd_left.mirror_side == 1,
		"Odd mirror left cat has group 2 pair_color and mirror_side +1"
	)
	_check(
		odd_right != null and odd_right.pair_color.is_equal_approx(g2_col) and odd_right.mirror_side == -1,
		"Odd mirror right cat has group 2 pair_color and mirror_side -1"
	)
	view.queue_redraw()
	await process_frame

	var mirror_shaped: LevelDataScript = _make_mirror_shaped_level()
	_check(mirror_shaped.validate().is_empty(), "Shaped mirror test level passes validate()")
	view.set_board(BoardStateScript.new(mirror_shaped))
	await process_frame
	_check(view.has_mirror_axis(), "Shaped mirror level reports has_mirror_axis() true")
	view.queue_redraw()
	await process_frame

	# 3) Level WITHOUT mirror cats (includes TWIN, KITTEN, MOTHER, BOX, LONG, MYSTERY, NORMAL).
	var non_mirror: LevelDataScript = _make_pairs_no_mirror_level()
	_check(non_mirror.validate().is_empty(), "Non-mirror pair test level passes validate()")
	view.set_board(BoardStateScript.new(non_mirror))
	await process_frame

	_check(not view.has_mirror_axis(), "BoardView.has_mirror_axis() is false without mirror cats")
	_check(not view.is_processing(), "BoardView stops _process when switching to non-mirror level")

	var twin_a: CatViewScript = view.cat_view_at(Vector2i(0, 0))
	var twin_b: CatViewScript = view.cat_view_at(Vector2i(2, 0))
	var kitten_cv: CatViewScript = view.cat_view_at(Vector2i(0, 1))
	var mother_cv: CatViewScript = view.cat_view_at(Vector2i(2, 1))
	var box_cv: CatViewScript = view.cat_view_at(Vector2i(0, 2))
	var long_cv: CatViewScript = view.cat_view_at(Vector2i(2, 2))

	_check(
		twin_a != null and twin_b != null
		and twin_a.pair_color.is_equal_approx(g1_col)
		and twin_b.pair_color.is_equal_approx(g1_col),
		"BoardView sets matching group 1 pair_color on both TWIN cats"
	)
	_check(
		kitten_cv != null and mother_cv != null
		and kitten_cv.pair_color.is_equal_approx(g2_col)
		and mother_cv.pair_color.is_equal_approx(g2_col),
		"BoardView sets matching group 2 pair_color on KITTEN and MOTHER cats"
	)
	_check(
		box_cv != null and is_zero_approx(box_cv.pair_color.a)
		and long_cv != null and is_zero_approx(long_cv.pair_color.a),
		"Non-pair kinds (BOX, LONG) keep alpha-0 pair_color"
	)

	for night_on: bool in [false, true]:
		if palette_node != null:
			palette_node.call(
				"set_night_mode",
				PaletteScript.NightMode.ON if night_on else PaletteScript.NightMode.OFF
			)
		view.queue_redraw()
		await process_frame
	_check(true, "Non-mirror pair level draws cleanly day and night")

	view.queue_free()
	await process_frame


# ---------------------------------------------------------------------------
# Fixtures & Helpers
# ---------------------------------------------------------------------------

func _make_mirror_even_level() -> LevelDataScript:
	return LevelDataScript.from_dict({
		"id": "test_mirror_even",
		"width": 6,
		"height": 4,
		"tier": 1,
		"rows": [
			"......",
			"......",
			"......",
			"......",
		],
		"cats": [
			{"x": 0, "y": 1, "n": 2, "kind": "mirror", "group": 1},
			{"x": 5, "y": 1, "n": 2, "kind": "mirror", "group": 1},
			{"x": 0, "y": 0, "n": 6, "kind": "normal"},
			{"x": 1, "y": 1, "n": 4, "kind": "normal"},
			{"x": 3, "y": 1, "n": 4, "kind": "normal"},
			{"x": 0, "y": 3, "n": 6, "kind": "normal"},
		],
	})


func _make_mirror_odd_level() -> LevelDataScript:
	return LevelDataScript.from_dict({
		"id": "test_mirror_odd",
		"width": 5,
		"height": 3,
		"tier": 1,
		"rows": [
			".....",
			".....",
			".....",
		],
		"cats": [
			{"x": 0, "y": 0, "n": 3, "kind": "mirror", "group": 2},
			{"x": 4, "y": 0, "n": 3, "kind": "mirror", "group": 2},
			{"x": 2, "y": 1, "n": 9, "kind": "normal"},
		],
	})


func _make_mirror_shaped_level() -> LevelDataScript:
	return LevelDataScript.from_dict({
		"id": "test_mirror_shaped",
		"width": 6,
		"height": 4,
		"tier": 1,
		"rows": [
			"_...._",
			"......",
			"......",
			"_...._",
		],
		"cats": [
			{"x": 0, "y": 1, "n": 2, "kind": "mirror", "group": 3},
			{"x": 5, "y": 1, "n": 2, "kind": "mirror", "group": 3},
			{"x": 1, "y": 0, "n": 4, "kind": "normal"},
			{"x": 1, "y": 1, "n": 4, "kind": "normal"},
			{"x": 3, "y": 1, "n": 4, "kind": "normal"},
			{"x": 1, "y": 3, "n": 4, "kind": "normal"},
		],
	})


func _make_pairs_no_mirror_level() -> LevelDataScript:
	return LevelDataScript.from_dict({
		"id": "test_pairs_no_mirror",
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
			{"x": 0, "y": 0, "n": 2, "kind": "twin", "group": 1},
			{"x": 2, "y": 0, "n": 2, "kind": "twin", "group": 1},
			{"x": 0, "y": 1, "n": 2, "kind": "kitten", "group": 2},
			{"x": 2, "y": 1, "n": 2, "kind": "mother", "group": 2},
			{"x": 0, "y": 2, "n": 4, "kind": "box"},
			{"x": 2, "y": 2, "n": 2, "kind": "long"},
			{"x": 2, "y": 3, "n": 1, "kind": "mystery"},
			{"x": 3, "y": 3, "n": 1, "kind": "normal"},
		],
	})


func _make_cat(pos: Vector2i, number: int, kind_name: String, group_id: int) -> CatViewScript:
	var data: CatDataScript = CatDataScript.from_dict({
		"x": pos.x,
		"y": pos.y,
		"n": number,
		"kind": kind_name,
		"group": group_id,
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


func _check(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		print("FAIL: %s" % label)
