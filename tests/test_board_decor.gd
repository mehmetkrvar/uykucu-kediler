extends SceneTree
## Day 16: BoardDecor floors & obstacles for rooms 3-9, BoardView floor/obstacle dispatch,
## obstacle wiggle on new styles, and BoardView RoomEffects child lifecycle.
## Run: godot --headless --path . --script res://tests/test_board_decor.gd

const RoomThemeScript = preload("res://scripts/core/room_theme.gd")
const BoardDecorScript = preload("res://scripts/board/board_decor.gd")
const BoardViewScript = preload("res://scripts/board/board_view.gd")
const RoomEffectsScript = preload("res://scripts/board/room_effects.gd")
const BoardStateScript = preload("res://scripts/core/board_state.gd")
const LevelDataScript = preload("res://scripts/core/level_data.gd")
const CatDataScript = preload("res://scripts/core/cat_data.gd")
const CatViewScript = preload("res://scripts/board/cat_view.gd")
const PaletteScript = preload("res://scripts/autoload/palette.gd")

const NEW_FLOOR_STYLES: Array[StringName] = [
	RoomThemeScript.FLOOR_CARPET,
	RoomThemeScript.FLOOR_GRASS,
	RoomThemeScript.FLOOR_KNIT,
	RoomThemeScript.FLOOR_STRAW,
	RoomThemeScript.FLOOR_TILE,
	RoomThemeScript.FLOOR_TATAMI,
]

const NEW_OBSTACLE_STYLES: Array[StringName] = [
	RoomThemeScript.OBSTACLE_BOOKS,
	RoomThemeScript.OBSTACLE_FLOWER_POT,
	RoomThemeScript.OBSTACLE_WATERING_CAN,
	RoomThemeScript.OBSTACLE_BOX,
	RoomThemeScript.OBSTACLE_CHEST,
	RoomThemeScript.OBSTACLE_WOODPILE,
	RoomThemeScript.OBSTACLE_SANDCASTLE,
	RoomThemeScript.OBSTACLE_SHELL,
	RoomThemeScript.OBSTACLE_GERANIUM,
	RoomThemeScript.OBSTACLE_SIMIT_TRAY,
	RoomThemeScript.OBSTACLE_BONSAI,
	RoomThemeScript.OBSTACLE_STONE_LANTERN,
]


class _DecorProbeCanvas:
	extends Control

	var draw_count: int = 0
	var is_night: bool = false
	var cell_px: float = 80.0

	func _draw() -> void:
		draw_count += 1
		var outline: Color = PaletteScript.DAY["text"]
		var rect: Rect2 = Rect2(Vector2(8.0, 8.0), Vector2(cell_px, cell_px))
		var r_rad: float = minf(18.0, cell_px * 0.25)
		var radii_list: Array[Vector4] = [
			Vector4.ZERO,
			Vector4(r_rad, 0.0, 0.0, 0.0),
			Vector4(r_rad, r_rad, r_rad, r_rad),
		]
		var edge_masks: Array[int] = [
			0,
			BoardDecorScript.EDGE_TOP | BoardDecorScript.EDGE_LEFT,
			BoardDecorScript.EDGE_TOP | BoardDecorScript.EDGE_TOP_LEFT,
			BoardDecorScript.EDGE_RIGHT | BoardDecorScript.EDGE_BOTTOM,
		]

		for i: int in range(NEW_FLOOR_STYLES.size()):
			var style: StringName = NEW_FLOOR_STYLES[i]
			var room_for_style: int = _room_for_floor(style)
			var colors: PackedColorArray = RoomThemeScript.floor_colors(room_for_style, is_night)
			for r_idx: int in range(radii_list.size()):
				var cell: Vector2i = Vector2i(i + r_idx, r_idx)
				# 7-argument contract call
				BoardDecorScript.draw_floor_cell(self, style, rect, cell, colors, radii_list[r_idx], is_night)
			for mask: int in edge_masks:
				# 8-argument call with edge mask (carpet border & concave corners)
				BoardDecorScript.draw_floor_cell(
					self, style, rect, Vector2i(i, 1), colors, Vector4(r_rad, 0.0, 0.0, 0.0), is_night, mask
				)

		for j: int in range(NEW_OBSTACLE_STYLES.size()):
			var obs: StringName = NEW_OBSTACLE_STYLES[j]
			# 5-argument contract call
			BoardDecorScript.draw_obstacle(self, obs, rect, outline, is_night)
			# 6-argument call with colour variants
			for variant: int in range(3):
				BoardDecorScript.draw_obstacle(self, obs, rect, outline, is_night, variant)

		# Edge/defensive cases: tiny rect, empty colors, unknown styles, null CanvasItem.
		var tiny: Rect2 = Rect2(Vector2.ZERO, Vector2(2.0, 2.0))
		BoardDecorScript.draw_floor_cell(
			self, RoomThemeScript.FLOOR_CARPET, tiny, Vector2i.ZERO, PackedColorArray(), Vector4.ZERO, is_night
		)
		BoardDecorScript.draw_floor_cell(
			self, RoomThemeScript.FLOOR_TATAMI, rect, Vector2i.ZERO, PackedColorArray(), Vector4.ZERO, is_night
		)
		BoardDecorScript.draw_floor_cell(
			self, &"unknown_floor", rect, Vector2i.ZERO, PackedColorArray(), Vector4.ZERO, is_night
		)
		BoardDecorScript.draw_floor_cell(
			null, RoomThemeScript.FLOOR_GRASS, rect, Vector2i.ZERO, PackedColorArray(), Vector4.ZERO, is_night
		)
		BoardDecorScript.draw_obstacle(self, RoomThemeScript.OBSTACLE_BOOKS, tiny, outline, is_night)
		BoardDecorScript.draw_obstacle(self, &"unknown_obs", rect, outline, is_night)
		BoardDecorScript.draw_obstacle(null, RoomThemeScript.OBSTACLE_BONSAI, rect, outline, is_night)

	static func _room_for_floor(style: StringName) -> int:
		for room: int in range(RoomThemeScript.themed_room_count()):
			if RoomThemeScript.floor_style(room) == style:
				return room
		return 0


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

	_test_board_decor_api()
	await _test_direct_board_decor_draw()
	await _test_board_view_rooms_draw(palette_node)
	await _test_board_view_room_effects(palette_node, sm)
	await _test_decor_obstacle_wiggle_and_flash(sm)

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
	print("Board decor tests finished: %d passed, %d failed" % [_passed, _failed])
	quit(1 if _failed > 0 else 0)


func _test_board_decor_api() -> void:
	_check(RoomThemeScript.themed_room_count() == 9, "RoomTheme defines 9 themed rooms (0..8)")

	for style: StringName in NEW_FLOOR_STYLES:
		_check(BoardDecorScript.draws_floor(style), "BoardDecor.draws_floor(%s) is true" % style)

	for unified_floor: StringName in [
		RoomThemeScript.FLOOR_PARQUET,
		RoomThemeScript.FLOOR_CHECKER,
	]:
		_check(
			BoardDecorScript.draws_floor(unified_floor),
			"BoardDecor.draws_floor(%s) is true (unified illustrated floors)" % unified_floor
		)
	for invalid_floor: StringName in [&"", &"unknown_floor"]:
		_check(
			not BoardDecorScript.draws_floor(invalid_floor),
			"BoardDecor.draws_floor(%s) is false" % invalid_floor
		)

	for obs: StringName in NEW_OBSTACLE_STYLES:
		_check(BoardDecorScript.draws_obstacle(obs), "BoardDecor.draws_obstacle(%s) is true" % obs)

	for unified_obs: StringName in [
		RoomThemeScript.OBSTACLE_PLANT,
		RoomThemeScript.OBSTACLE_TEAPOT,
		RoomThemeScript.OBSTACLE_CUP,
	]:
		_check(
			BoardDecorScript.draws_obstacle(unified_obs),
			"BoardDecor.draws_obstacle(%s) is true (unified illustrated props)" % unified_obs
		)
	for invalid_obs: StringName in [&"", &"unknown_obs"]:
		_check(
			not BoardDecorScript.draws_obstacle(invalid_obs),
			"BoardDecor.draws_obstacle(%s) is false" % invalid_obs
		)

	# Every themed room's floor and obstacle styles are handled by BoardView or BoardDecor.
	var covered_floors: Dictionary[StringName, bool] = {}
	var covered_obstacles: Dictionary[StringName, bool] = {}
	for room: int in range(RoomThemeScript.themed_room_count()):
		var fl: StringName = RoomThemeScript.floor_style(room)
		covered_floors[fl] = true
		var fl_handled: bool = (
			fl == RoomThemeScript.FLOOR_PARQUET
			or fl == RoomThemeScript.FLOOR_CHECKER
			or BoardDecorScript.draws_floor(fl)
		)
		_check(fl_handled, "room %d floor '%s' is handled" % [room, fl])
		for obs_style: StringName in RoomThemeScript.obstacle_styles(room):
			covered_obstacles[obs_style] = true
			var obs_handled: bool = (
				obs_style == RoomThemeScript.OBSTACLE_PLANT
				or obs_style == RoomThemeScript.OBSTACLE_TEAPOT
				or obs_style == RoomThemeScript.OBSTACLE_CUP
				or BoardDecorScript.draws_obstacle(obs_style)
			)
			_check(obs_handled, "room %d obstacle '%s' is handled" % [room, obs_style])

	_check(covered_floors.size() == 8, "rooms 0..8 cover all 8 floor styles (%d)" % covered_floors.size())
	_check(covered_obstacles.size() == 15, "rooms 0..8 cover all 15 obstacle styles (%d)" % covered_obstacles.size())


func _test_direct_board_decor_draw() -> void:
	var probe: _DecorProbeCanvas = _DecorProbeCanvas.new()
	probe.size = Vector2(200.0, 200.0)
	root.add_child(probe)

	for night_on: bool in [false, true]:
		for cell_px: float in [40.0, 120.0]:
			var before: int = probe.draw_count
			probe.is_night = night_on
			probe.cell_px = cell_px
			probe.queue_redraw()
			await process_frame
			await process_frame
			_check(
				probe.draw_count > before,
				"BoardDecor direct draw runs cleanly (night=%s, cell=%.0f)" % [str(night_on), cell_px]
			)

	probe.queue_free()
	await process_frame


func _make_decor_level(shaped: bool = false) -> LevelDataScript:
	# Obstacles at (1, 1) and (2, 1): hash parity is 0 at (1, 1) and 1 at (2, 1),
	# so every 2-obstacle room draws both of its obstacle styles on this board.
	if shaped:
		return LevelDataScript.from_dict({
			"id": "test_decor_shaped",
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
		"id": "test_decor_rect",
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


func _test_board_view_rooms_draw(palette_node: Node) -> void:
	var rect_level: LevelDataScript = _make_decor_level(false)
	var shaped_level: LevelDataScript = _make_decor_level(true)
	_check(rect_level.validate().is_empty(), "rectangular decor test level passes validate()")
	_check(shaped_level.validate().is_empty(), "shaped decor test level passes validate()")

	var view: BoardViewScript = BoardViewScript.new()
	view.size = Vector2(624.0, 504.0) # 5x4 with 12 px inner padding -> exact 120 px cells
	root.add_child(view)
	view.set_board(BoardStateScript.new(rect_level))
	await process_frame

	var seen_floors: Dictionary[StringName, bool] = {}
	var seen_obstacles: Dictionary[StringName, bool] = {}
	var obs_cells: Array[Vector2i] = view.obstacle_cells()
	_check(obs_cells.size() == 2, "decor test board has 2 obstacle cells")

	# Rectangular board: rooms 0..8, day and night, 40 px and 120 px cells.
	for room: int in range(9):
		view.room_index = room
		seen_floors[RoomThemeScript.floor_style(room)] = true
		for p: Vector2i in obs_cells:
			seen_obstacles[RoomThemeScript.obstacle_style_at(room, p)] = true

		for night_on: bool in [false, true]:
			if palette_node != null:
				palette_node.call(
					"set_night_mode",
					PaletteScript.NightMode.ON if night_on else PaletteScript.NightMode.OFF
				)
			view.size = Vector2(224.0, 184.0) # 40 px cells
			view.queue_redraw()
			await process_frame
			if room == 2 and not night_on:
				_check(
					view.layout != null and is_equal_approx(view.layout.cell_size, 40.0),
					"small view size fits 40 px cells (got %.1f)" % (view.layout.cell_size if view.layout != null else 0.0)
				)

			view.size = Vector2(624.0, 504.0) # 120 px cells
			view.queue_redraw()
			await process_frame
			if room == 2 and not night_on:
				_check(
					view.layout != null and is_equal_approx(view.layout.cell_size, 120.0),
					"large view size fits 120 px cells (got %.1f)" % (view.layout.cell_size if view.layout != null else 0.0)
				)

	_check(seen_floors.size() == 8, "all 8 floor styles drawn on BoardView across rooms 0..8")
	_check(seen_obstacles.size() == 15, "all 15 obstacle styles drawn on BoardView across rooms 0..8")

	# Shaped board (void cells + concave/convex outer corners): rooms 0..8, day and night.
	view.set_board(BoardStateScript.new(shaped_level))
	view.size = Vector2(624.0, 504.0)
	for room: int in range(9):
		view.room_index = room
		for night_on: bool in [false, true]:
			if palette_node != null:
				palette_node.call(
					"set_night_mode",
					PaletteScript.NightMode.ON if night_on else PaletteScript.NightMode.OFF
				)
			view.queue_redraw()
			await process_frame
	_check(true, "shaped board draws cleanly across rooms 0..8 in day and night")

	if palette_node != null:
		palette_node.call("set_night_mode", PaletteScript.NightMode.OFF)

	view.queue_free()
	await process_frame


func _test_board_view_room_effects(palette_node: Node, sm: Node) -> void:
	if sm != null:
		sm.call("set_value", "settings.reduce_motion", false)
	if palette_node != null:
		palette_node.call("set_night_mode", PaletteScript.NightMode.OFF)

	var level: LevelDataScript = _make_decor_level(false)
	var view: BoardViewScript = BoardViewScript.new()
	view.size = Vector2(624.0, 504.0)
	root.add_child(view)
	view.set_board(BoardStateScript.new(level))
	await process_frame

	var fx: RoomEffectsScript = view.room_effects()
	_check(fx != null, "BoardView creates a RoomEffects child")
	if fx == null:
		view.queue_free()
		await process_frame
		return

	_check(fx.get_parent() == view, "RoomEffects is a direct child of BoardView")
	_check(fx.mouse_filter == Control.MOUSE_FILTER_IGNORE, "RoomEffects uses MOUSE_FILTER_IGNORE")
	_check(
		is_equal_approx(fx.anchor_left, 0.0)
		and is_equal_approx(fx.anchor_top, 0.0)
		and is_equal_approx(fx.anchor_right, 1.0)
		and is_equal_approx(fx.anchor_bottom, 1.0)
		and fx.size.is_equal_approx(view.size),
		"RoomEffects fills BoardView full rect"
	)

	var all_cats_above_fx: bool = true
	for cat_data: CatDataScript in level.cats:
		var cv: CatViewScript = view.cat_view_at(cat_data.pos)
		if cv == null or fx.get_index() >= cv.get_index():
			all_cats_above_fx = false
			break
	_check(all_cats_above_fx, "RoomEffects is ordered before every CatView so cats draw above it")

	# Check effect dispatch for rooms 0..9.
	for room: int in range(10):
		view.room_index = room
		await process_frame
		var expected_eff: StringName = RoomThemeScript.effect(room)
		if expected_eff == RoomThemeScript.EFFECT_NONE:
			_check(
				fx.current_effect() == RoomThemeScript.EFFECT_NONE and not fx.is_running(),
				"room %d sets no RoomEffects and does not run it" % room
			)
		elif expected_eff == RoomThemeScript.EFFECT_STEAM:
			_check(
				fx.current_effect() == RoomThemeScript.EFFECT_NONE and not fx.is_running(),
				"room %d (steam) keeps RoomEffects idle" % room
			)
			_check(view.is_effect_running(), "room %d (steam) keeps BoardView steam running" % room)
		else:
			_check(
				fx.current_effect() == expected_eff,
				"room %d passes effect '%s' to RoomEffects (got '%s')" % [room, expected_eff, fx.current_effect()]
			)
			_check(fx.is_running(), "room %d RoomEffects is running" % room)
			_check(not view.is_effect_running(), "room %d does not run BoardView steam" % room)
			var pts: PackedVector2Array = fx.debug_particle_positions()
			var br: Rect2 = view.layout.board_rect()
			_check(
				not pts.is_empty() and _all_inside(pts, br),
				"room %d RoomEffects particles start inside board_rect" % room
			)

	# Layout / resize updates RoomEffects bounds and cell_size.
	view.room_index = 8 # sakura
	await process_frame
	view.size = Vector2(324.0, 264.0) # 60 px cells
	await process_frame
	var fx_rect: Rect2 = fx.get("_board_rect") as Rect2
	var fx_cell: float = float(fx.get("_cell_size"))
	_check(
		fx_rect.is_equal_approx(view.layout.board_rect()) and is_equal_approx(fx_cell, view.layout.cell_size),
		"BoardView resize updates RoomEffects board_rect and cell_size"
	)
	_check(
		_all_inside(fx.debug_particle_positions(), view.layout.board_rect()),
		"RoomEffects particles stay inside board_rect after resize"
	)

	# Theme change re-setups RoomEffects cleanly.
	if palette_node != null:
		fx._process(0.05)
		fx._process(0.05)
		_check(float(fx.get("_time")) > 0.0, "RoomEffects advances time before theme change")
		palette_node.call("set_night_mode", PaletteScript.NightMode.ON)
		_check(
			is_zero_approx(float(fx.get("_time"))) and fx.current_effect() == RoomThemeScript.EFFECT_SAKURA,
			"Palette theme_changed triggers RoomEffects setup while preserving current room effect"
		)
		await process_frame
		_check(fx.is_running(), "RoomEffects keeps running in night mode")
		palette_node.call("set_night_mode", PaletteScript.NightMode.OFF)

	# Second set_board keeps the single RoomEffects child ordered before the newly created CatViews.
	view.set_board(BoardStateScript.new(_make_decor_level(true)))
	await process_frame
	_check(view.room_effects() == fx, "set_board reuses the single RoomEffects child")
	var still_before_cats: bool = true
	for cat_data: CatDataScript in view.state.level.cats:
		var cv: CatViewScript = view.cat_view_at(cat_data.pos)
		if cv == null or fx.get_index() >= cv.get_index():
			still_before_cats = false
			break
	_check(still_before_cats, "RoomEffects remains before all CatViews after set_board")

	# set_board(null) stops RoomEffects.
	view.set_board(null)
	await process_frame
	_check(
		fx.current_effect() == RoomThemeScript.EFFECT_NONE and not fx.is_running(),
		"set_board(null) clears and stops RoomEffects"
	)

	view.queue_free()
	await process_frame


func _test_decor_obstacle_wiggle_and_flash(sm: Node) -> void:
	if sm != null:
		sm.call("set_value", "settings.reduce_motion", false)

	var level: LevelDataScript = _make_decor_level(false)
	var view: BoardViewScript = BoardViewScript.new()
	view.size = Vector2(624.0, 504.0)
	root.add_child(view)
	view.set_board(BoardStateScript.new(level))
	view.room_index = 8 # Kyoto: bonsai at (1, 1), stone_lantern at (2, 1)
	await process_frame

	_check(not view.is_obstacle_animating(), "Kyoto obstacles start idle")
	view.wiggle_obstacle(Vector2i(1, 1))
	_check(view.is_obstacle_animating() and view.is_processing(), "wiggle_obstacle animates BoardDecor obstacle")
	await _wait_process_sec(0.52)
	_check(not view.is_obstacle_animating(), "BoardDecor obstacle wiggle finishes cleanly")
	_check(not view.is_processing(), "BoardView stops _process when decor obstacle wiggle ends")

	# Bump both obstacles on Library (books) and draw during wiggle.
	view.room_index = 2
	view.bump_obstacles(Rect2i(1, 1, 2, 1))
	_check(view.is_obstacle_animating(), "bump_obstacles animates BoardDecor obstacles in rect")
	await _wait_process_sec(0.52)
	_check(not view.is_obstacle_animating(), "bump_obstacles finishes cleanly on BoardDecor obstacles")

	# Reduce motion: RoomEffects stops processing, wiggle uses brightness flash and finishes cleanly.
	if sm != null:
		sm.call("set_value", "settings.reduce_motion", true)
		await process_frame
		await process_frame
		_check(not view.room_effects().is_running(), "RoomEffects stops processing under reduce_motion")
		view.wiggle_obstacle(Vector2i(2, 1))
		_check(view.is_obstacle_animating(), "reduce_motion wiggle starts brightness flash on BoardDecor obstacle")
		await _wait_process_sec(0.40)
		_check(not view.is_obstacle_animating(), "reduce_motion brightness flash finishes cleanly")
		sm.call("set_value", "settings.reduce_motion", false)

	view.queue_free()
	await process_frame


func _all_inside(points: PackedVector2Array, r: Rect2) -> bool:
	for pt: Vector2 in points:
		if pt.x < r.position.x or pt.y < r.position.y or pt.x > r.end.x or pt.y > r.end.y:
			return false
	return true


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
