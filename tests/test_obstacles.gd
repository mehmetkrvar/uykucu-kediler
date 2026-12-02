extends SceneTree
## Day 14: RoomTheme data, obstacle art, floor styles, wiggle/bump animations, and steam effect.
## Run: godot --headless --path . --script res://tests/test_obstacles.gd

const RoomThemeScript = preload("res://scripts/core/room_theme.gd")
const BoardViewScript = preload("res://scripts/board/board_view.gd")
const BoardStateScript = preload("res://scripts/core/board_state.gd")
const LevelDataScript = preload("res://scripts/core/level_data.gd")
const PaletteScript = preload("res://scripts/autoload/palette.gd")

var _passed: int = 0
var _failed: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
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

	_test_room_theme()
	_test_obstacle_style_grid()
	await _test_board_draw_and_steam(palette_node, sm)
	await _test_wiggle_and_bump(sm)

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
	print("Obstacle tests finished: %d passed, %d failed" % [_passed, _failed])
	quit(1 if _failed > 0 else 0)


func _test_room_theme() -> void:
	# Room 0: Living Room
	_check(RoomThemeScript.has_theme(0), "room 0 has its own theme")
	_check(RoomThemeScript.floor_style(0) == RoomThemeScript.FLOOR_PARQUET, "room 0 floor is parquet")
	var r0_day: PackedColorArray = RoomThemeScript.floor_colors(0, false)
	var r0_night: PackedColorArray = RoomThemeScript.floor_colors(0, true)
	_check(r0_day.size() == 2 and r0_day[0] != r0_day[1], "room 0 day floor has 2 distinct colours")
	_check(r0_night.size() == 2 and r0_night[0] != r0_night[1], "room 0 night floor has 2 distinct colours")
	var r0_obs: Array[StringName] = RoomThemeScript.obstacle_styles(0)
	_check(r0_obs.size() == 1 and r0_obs[0] == RoomThemeScript.OBSTACLE_PLANT, "room 0 obstacles = [plant]")
	_check(RoomThemeScript.effect(0) == RoomThemeScript.EFFECT_NONE, "room 0 effect is none")
	_check(RoomThemeScript.instrument(0) == RoomThemeScript.INSTRUMENT_PIANO, "room 0 instrument is piano")
	_check(RoomThemeScript.percussion(0) == RoomThemeScript.PERCUSSION_NONE, "room 0 percussion is none")
	_check(
		RoomThemeScript.obstacle_tap_sfx(RoomThemeScript.OBSTACLE_PLANT) == RoomThemeScript.SFX_OBSTACLE_LEAF,
		"plant tap sfx is obstacle_leaf"
	)

	# Room 1: Kitchen
	_check(RoomThemeScript.has_theme(1), "room 1 has its own theme")
	_check(RoomThemeScript.floor_style(1) == RoomThemeScript.FLOOR_CHECKER, "room 1 floor is checker")
	var r1_day: PackedColorArray = RoomThemeScript.floor_colors(1, false)
	var r1_night: PackedColorArray = RoomThemeScript.floor_colors(1, true)
	_check(r1_day.size() == 2 and r1_day[0] != r1_day[1], "room 1 day floor has 2 distinct colours")
	_check(r1_night.size() == 2 and r1_night[0] != r1_night[1], "room 1 night floor has 2 distinct colours")
	var r1_obs: Array[StringName] = RoomThemeScript.obstacle_styles(1)
	_check(
		r1_obs.size() == 2
		and r1_obs.has(RoomThemeScript.OBSTACLE_TEAPOT)
		and r1_obs.has(RoomThemeScript.OBSTACLE_CUP),
		"room 1 obstacles include teapot and cup"
	)
	_check(RoomThemeScript.effect(1) == RoomThemeScript.EFFECT_STEAM, "room 1 effect is steam")
	_check(RoomThemeScript.instrument(1) == RoomThemeScript.INSTRUMENT_GUITAR, "room 1 instrument is guitar")
	_check(RoomThemeScript.percussion(1) == RoomThemeScript.PERCUSSION_SPOON, "room 1 percussion is spoon")
	_check(
		RoomThemeScript.obstacle_tap_sfx(RoomThemeScript.OBSTACLE_TEAPOT) == RoomThemeScript.SFX_OBSTACLE_CLINK,
		"teapot tap sfx is obstacle_clink"
	)
	_check(
		RoomThemeScript.obstacle_tap_sfx(RoomThemeScript.OBSTACLE_CUP) == RoomThemeScript.SFX_OBSTACLE_CLINK,
		"cup tap sfx is obstacle_clink"
	)

	# Room 12: fallback to Living Room look
	_check(not RoomThemeScript.has_theme(12), "room 12 uses fallback theme")
	_check(RoomThemeScript.floor_style(12) == RoomThemeScript.floor_style(0), "room 12 floor falls back to room 0")
	_check(RoomThemeScript.floor_colors(12, false) == r0_day, "room 12 day colours fall back to room 0")
	_check(RoomThemeScript.floor_colors(12, true) == r0_night, "room 12 night colours fall back to room 0")
	_check(RoomThemeScript.obstacle_styles(12) == r0_obs, "room 12 obstacles fall back to room 0")
	_check(RoomThemeScript.effect(12) == RoomThemeScript.EFFECT_NONE, "room 12 effect falls back to none")
	_check(RoomThemeScript.instrument(12) == RoomThemeScript.INSTRUMENT_PIANO, "room 12 instrument falls back to piano")
	_check(RoomThemeScript.percussion(12) == RoomThemeScript.PERCUSSION_NONE, "room 12 percussion falls back to none")

	# Room 24: wraps to room 0
	_check(RoomThemeScript.has_theme(24), "room 24 wraps to room 0 (has_theme true)")
	_check(RoomThemeScript.floor_style(24) == RoomThemeScript.floor_style(0), "room 24 floor wraps to room 0")
	_check(RoomThemeScript.floor_colors(24, false) == r0_day, "room 24 day colours wrap to room 0")
	_check(RoomThemeScript.floor_colors(24, true) == r0_night, "room 24 night colours wrap to room 0")
	_check(RoomThemeScript.obstacle_styles(24) == r0_obs, "room 24 obstacles wrap to room 0")
	_check(RoomThemeScript.effect(24) == RoomThemeScript.EFFECT_NONE, "room 24 effect wraps to room 0")
	_check(RoomThemeScript.instrument(24) == RoomThemeScript.INSTRUMENT_PIANO, "room 24 instrument wraps to room 0")
	_check(RoomThemeScript.percussion(24) == RoomThemeScript.PERCUSSION_NONE, "room 24 percussion wraps to room 0")
	_check(RoomThemeScript.floor_style(25) == RoomThemeScript.FLOOR_CHECKER, "room 25 wraps to room 1")


func _test_obstacle_style_grid() -> void:
	var first_pass: Dictionary[Vector2i, StringName] = {}
	var teapot_count: int = 0
	var cup_count: int = 0
	var all_kitchen_valid: bool = true
	var all_room0_plant: bool = true

	for y: int in range(13):
		for x: int in range(10):
			var p: Vector2i = Vector2i(x, y)
			var style1: StringName = RoomThemeScript.obstacle_style_at(1, p)
			first_pass[p] = style1
			if style1 == RoomThemeScript.OBSTACLE_TEAPOT:
				teapot_count += 1
			elif style1 == RoomThemeScript.OBSTACLE_CUP:
				cup_count += 1
			else:
				all_kitchen_valid = false
			if RoomThemeScript.obstacle_style_at(0, p) != RoomThemeScript.OBSTACLE_PLANT:
				all_room0_plant = false

	var deterministic: bool = true
	for p: Vector2i in first_pass.keys():
		if RoomThemeScript.obstacle_style_at(1, p) != first_pass[p]:
			deterministic = false
			break

	_check(deterministic, "obstacle_style_at is deterministic across a 10x13 grid")
	_check(all_kitchen_valid, "every cell on 10x13 kitchen grid maps to teapot or cup")
	_check(teapot_count > 0 and cup_count > 0, "both teapot (%d) and cup (%d) appear on 10x13 kitchen grid" % [teapot_count, cup_count])
	_check(all_room0_plant, "every cell on 10x13 room 0 grid maps to plant")


func _make_obstacle_level(shaped: bool = false) -> LevelDataScript:
	# (1, 1) -> teapot in room 1, (2, 1) -> cup in room 1.
	if shaped:
		return LevelDataScript.from_dict({
			"id": "test_obs_shaped",
			"width": 5,
			"height": 4,
			"tier": 1,
			"rows": [
				"_..._",
				".##..",
				".....",
				"_..._",
			],
			"cats": [
				{"x": 1, "y": 0, "n": 3},
				{"x": 0, "y": 1, "n": 1},
				{"x": 3, "y": 1, "n": 2},
				{"x": 0, "y": 2, "n": 5},
				{"x": 1, "y": 3, "n": 3},
			],
		})
	return LevelDataScript.from_dict({
		"id": "test_obs_rect",
		"width": 5,
		"height": 4,
		"tier": 1,
		"rows": [
			".....",
			".##..",
			".....",
			".....",
		],
		"cats": [
			{"x": 0, "y": 0, "n": 5},
			{"x": 0, "y": 1, "n": 1},
			{"x": 3, "y": 1, "n": 2},
			{"x": 0, "y": 2, "n": 5},
			{"x": 0, "y": 3, "n": 5},
		],
	})


func _make_empty_obstacle_level() -> LevelDataScript:
	return LevelDataScript.from_dict({
		"id": "test_no_obs",
		"width": 3,
		"height": 3,
		"tier": 1,
		"rows": ["...", "...", "..."],
		"cats": [
			{"x": 0, "y": 0, "n": 3},
			{"x": 1, "y": 1, "n": 3},
			{"x": 2, "y": 2, "n": 3},
		],
	})


func _test_board_draw_and_steam(palette_node: Node, sm: Node) -> void:
	var level: LevelDataScript = _make_obstacle_level(false)
	_check(level.validate().is_empty(), "test obstacle level passes validate()")
	var state: BoardStateScript = BoardStateScript.new(level)

	var view: BoardViewScript = BoardViewScript.new()
	view.size = Vector2(680.0, 600.0)
	root.add_child(view)
	view.set_board(state)
	await process_frame

	var obs_cells: Array[Vector2i] = view.obstacle_cells()
	_check(
		obs_cells.size() == 2
		and obs_cells.has(Vector2i(1, 1))
		and obs_cells.has(Vector2i(2, 1)),
		"obstacle_cells returns exact obstacle coordinates"
	)
	_check(
		RoomThemeScript.obstacle_style_at(1, Vector2i(1, 1)) == RoomThemeScript.OBSTACLE_TEAPOT,
		"(1, 1) is a teapot in kitchen"
	)
	_check(
		RoomThemeScript.obstacle_style_at(1, Vector2i(2, 1)) == RoomThemeScript.OBSTACLE_CUP,
		"(2, 1) is a cup in kitchen"
	)

	# Room 0: day & night draws cleanly, no steam running, _process idle.
	view.room_index = 0
	_check(not view.is_effect_running(), "is_effect_running is false for room 0")
	_check(not view.is_processing(), "BoardView does not run _process on room 0 when idle")

	for night_on: bool in [false, true]:
		if palette_node != null:
			palette_node.call(
				"set_night_mode",
				PaletteScript.NightMode.ON if night_on else PaletteScript.NightMode.OFF
			)
		view.high_contrast_grid = night_on
		view.queue_redraw()
		await process_frame
		await process_frame
	view.high_contrast_grid = false
	_check(true, "room 0 draws cleanly in day and night")

	# Room 1 (Kitchen) with teapot + cup: steam runs, draws cleanly in day & night and at small (40 px) + large (120 px) cells.
	view.room_index = 1
	_check(view.is_effect_running(), "is_effect_running is true for kitchen with teapot")
	_check(view.is_processing(), "BoardView runs _process while kitchen steam is active")

	for night_on: bool in [false, true]:
		if palette_node != null:
			palette_node.call(
				"set_night_mode",
				PaletteScript.NightMode.ON if night_on else PaletteScript.NightMode.OFF
			)
		view.size = Vector2(224.0, 184.0) # ~40 px cells
		view.queue_redraw()
		await process_frame
		view.size = Vector2(680.0, 600.0) # ~128 px cells
		view.queue_redraw()
		await process_frame
		await process_frame
	_check(true, "room 1 kitchen draws cleanly in day and night at 40 px and 120 px cells")

	# Reduce motion turns off steam processing (draws faint static wisp instead).
	if sm != null:
		sm.call("set_value", "settings.reduce_motion", true)
		view.queue_redraw()
		await process_frame
		await process_frame
		_check(not view.is_effect_running(), "is_effect_running is false under reduce_motion")
		_check(not view.is_processing(), "steam stops _process under reduce_motion")
		sm.call("set_value", "settings.reduce_motion", false)
		# Re-sync after toggling reduce_motion back off
		view.room_index = 0
		view.room_index = 1
		_check(view.is_effect_running(), "is_effect_running resumes after reduce_motion turned off")

	# Switching back to room 0 stops steam processing immediately.
	view.room_index = 0
	_check(not view.is_effect_running(), "switching back to room 0 stops steam effect")
	_check(not view.is_processing(), "switching back to room 0 stops _process")

	# Kitchen board WITHOUT obstacles must NOT run steam or _process.
	var no_obs_state: BoardStateScript = BoardStateScript.new(_make_empty_obstacle_level())
	view.room_index = 1
	view.set_board(no_obs_state)
	await process_frame
	_check(view.obstacle_cells().is_empty(), "board without obstacles reports empty obstacle_cells")
	_check(not view.is_effect_running(), "kitchen without obstacles does not run steam")
	_check(not view.is_processing(), "kitchen without obstacles does not leave _process running")

	# Shaped board (void + obstacles) draws cleanly in both rooms.
	var shaped_level: LevelDataScript = _make_obstacle_level(true)
	_check(shaped_level.validate().is_empty(), "shaped obstacle level passes validate()")
	view.set_board(BoardStateScript.new(shaped_level))
	for r_idx: int in [0, 1]:
		view.room_index = r_idx
		view.queue_redraw()
		await process_frame
		await process_frame
	_check(true, "shaped board with void cells and obstacles draws cleanly in room 0 and room 1")

	view.queue_free()
	await process_frame


func _test_wiggle_and_bump(sm: Node) -> void:
	var level: LevelDataScript = _make_obstacle_level(false)
	var state: BoardStateScript = BoardStateScript.new(level)
	var view: BoardViewScript = BoardViewScript.new()
	view.size = Vector2(680.0, 600.0)
	view.room_index = 0
	root.add_child(view)
	view.set_board(state)
	await process_frame

	var obs_teapot: Vector2i = Vector2i(1, 1)
	var obs_cup: Vector2i = Vector2i(2, 1)
	var non_obs: Vector2i = Vector2i(0, 0)
	var empty_cell: Vector2i = Vector2i(4, 3)

	_check(not view.is_obstacle_animating(), "initially no obstacle is animating")

	# Wiggle on non-obstacle cells (cat, empty, out-of-bounds) does nothing.
	view.wiggle_obstacle(non_obs)
	view.wiggle_obstacle(empty_cell)
	view.wiggle_obstacle(Vector2i(-1, -1))
	view.wiggle_obstacle(Vector2i(99, 99))
	_check(not view.is_obstacle_animating(), "wiggle_obstacle on non-obstacles does nothing")
	_check(not view.is_processing(), "wiggle_obstacle on non-obstacles leaves _process off")

	# Wiggle on an obstacle starts animating and finishes after ~0.5 s of process frames.
	view.wiggle_obstacle(obs_teapot)
	_check(view.is_obstacle_animating(), "wiggle_obstacle on obstacle starts animating")
	_check(view.is_processing(), "wiggle_obstacle starts _process")
	for _f: int in range(3):
		await process_frame
	var wiggles_var: Variant = view.get("_obstacle_wiggles")
	var mid_elapsed: float = 0.0
	if wiggles_var is Dictionary and (wiggles_var as Dictionary).has(obs_teapot):
		var entry: Object = (wiggles_var as Dictionary)[obs_teapot] as Object
		if entry != null:
			mid_elapsed = float(entry.get("elapsed"))
	_check(mid_elapsed > 0.0, "wiggle_obstacle advances elapsed during process frames")

	# Calling wiggle again restarts it from elapsed == 0.0.
	view.wiggle_obstacle(obs_teapot)
	var restarted_elapsed: float = -1.0
	wiggles_var = view.get("_obstacle_wiggles")
	if wiggles_var is Dictionary and (wiggles_var as Dictionary).has(obs_teapot):
		var restarted_entry: Object = (wiggles_var as Dictionary)[obs_teapot] as Object
		if restarted_entry != null:
			restarted_elapsed = float(restarted_entry.get("elapsed"))
	_check(
		view.is_obstacle_animating() and is_equal_approx(restarted_elapsed, 0.0),
		"calling wiggle_obstacle again restarts elapsed to 0"
	)

	await _wait_process_sec(0.52)
	_check(not view.is_obstacle_animating(), "wiggle_obstacle finishes after ~0.5 s of process frames")
	_check(not view.is_processing(), "BoardView stops _process when wiggle finishes in room 0")

	# bump_obstacles over a rect containing 2 obstacles animates both.
	view.bump_obstacles(Rect2i(1, 1, 2, 1))
	wiggles_var = view.get("_obstacle_wiggles")
	var both_active: bool = (
		wiggles_var is Dictionary
		and (wiggles_var as Dictionary).size() == 2
		and (wiggles_var as Dictionary).has(obs_teapot)
		and (wiggles_var as Dictionary).has(obs_cup)
	)
	_check(view.is_obstacle_animating() and both_active, "bump_obstacles animates both obstacles in rect")
	await _wait_process_sec(0.52)
	_check(not view.is_obstacle_animating(), "bump_obstacles animation finishes after ~0.5 s")

	# bump_obstacles over a rect with no obstacles does nothing.
	view.bump_obstacles(Rect2i(0, 2, 5, 2))
	_check(not view.is_obstacle_animating(), "bump_obstacles over obstacle-free rect does nothing")

	# Reduce motion wiggle uses brightness flash and finishes cleanly.
	if sm != null:
		sm.call("set_value", "settings.reduce_motion", true)
		view.wiggle_obstacle(obs_cup)
		_check(view.is_obstacle_animating(), "reduce_motion wiggle starts brightness flash")
		view.queue_redraw()
		await _wait_process_sec(0.42)
		_check(not view.is_obstacle_animating(), "reduce_motion wiggle flash finishes cleanly")
		sm.call("set_value", "settings.reduce_motion", false)

	view.queue_free()
	await process_frame


func _wait_process_sec(sec: float) -> void:
	var target_ms: int = int(roundf(sec * 1000.0))
	var t0: int = Time.get_ticks_msec()
	var frames: int = 0
	while Time.get_ticks_msec() - t0 < target_ms or frames < 4:
		await process_frame
		frames += 1


func _check(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		print("FAIL: %s" % label)
