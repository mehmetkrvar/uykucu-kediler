extends SceneTree
## Day 16: RoomEffects (ambient room effects on the board). Uses a temporary save path; never touches the
## player's save.
## Run: godot --headless --path . --script res://tests/test_room_effects.gd

const RoomThemeScript = preload("res://scripts/core/room_theme.gd")
const RoomEffectsScript = preload("res://scripts/board/room_effects.gd")

const TEST_SAVE := "user://test_room_effects_save.json"
const SIM_STEP: float = 0.1
const SIM_STEPS: int = 320   # 32 s of simulated time: covers at least two gull passes

var _passed: int = 0
var _failed: int = 0
var _sm: Node
var _palette: Node
var _old_path: String = ""
var _old_night_mode: int = 0
var _host: Control


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_sm = root.get_node_or_null("SaveManager")
	_palette = root.get_node_or_null("Palette")
	if _sm != null:
		_old_path = str(_sm.get("save_path"))
		_sm.set("save_path", TEST_SAVE)
		_sm.call("load_data")
		_sm.call("set_value", "settings.reduce_motion", false)
	if _palette != null:
		_old_night_mode = int(_palette.get("night_mode"))

	_host = Control.new()
	_host.size = Vector2(600, 700)
	root.add_child(_host)
	await process_frame

	_test_contract_constants()
	await _test_animated_effects(Rect2(40, 60, 520, 580), 52.0, "medium")
	await _test_animated_effects(Rect2(50, 100, 500, 500), 100.0, "5x5")
	await _test_animated_effects(Rect2(90, 30, 420, 560), 35.0, "12x16")
	await _test_none_steam_unknown()
	await _test_gull_passes()
	_test_determinism()
	await _test_visibility()
	await _test_night_draw()
	await _test_reduce_motion()

	_host.queue_free()
	await process_frame
	_restore()
	print("Room effects tests finished: %d passed, %d failed" % [_passed, _failed])
	quit(1 if _failed > 0 else 0)


func _restore() -> void:
	if _palette != null:
		_palette.call("set_night_mode", _old_night_mode)
	if _sm != null:
		_sm.call("flush")   # writes only the temp file
		var timer_var: Variant = _sm.get("_debounce_timer")
		if timer_var is Timer:
			(timer_var as Timer).stop()
		_sm.set("save_path", _old_path)
		_sm.call("load_data")
	for p: String in [TEST_SAVE, TEST_SAVE + ".bak", TEST_SAVE + ".tmp"]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))


func _animated_effects() -> Array[StringName]:
	return [
		RoomThemeScript.EFFECT_DUST,
		RoomThemeScript.EFFECT_POLLEN,
		RoomThemeScript.EFFECT_LIGHT_BEAM,
		RoomThemeScript.EFFECT_SNOW,
		RoomThemeScript.EFFECT_WAVE_LIGHT,
		RoomThemeScript.EFFECT_GULL_SHADOW,
		RoomThemeScript.EFFECT_SAKURA,
	]


func _new_effects() -> RoomEffects:
	var fx: RoomEffects = RoomEffectsScript.new()
	_host.add_child(fx)   # full-rect anchors: sized like the host (the BoardView in the game)
	return fx


func _all_inside(points: PackedVector2Array, r: Rect2) -> bool:
	for pt: Vector2 in points:
		if pt.x < r.position.x or pt.y < r.position.y or pt.x > r.end.x or pt.y > r.end.y:
			return false
	return true


func _test_contract_constants() -> void:
	_check(RoomEffectsScript.MAX_ALPHA <= 0.35, "MAX_ALPHA is at most 0.35")
	_check(RoomEffectsScript.MAX_PARTICLES <= 14, "MAX_PARTICLES is at most 14")
	var fx: RoomEffects = RoomEffectsScript.new()
	_check(fx.mouse_filter == Control.MOUSE_FILTER_IGNORE, "RoomEffects never blocks input")
	_check(fx.current_effect() == RoomThemeScript.EFFECT_NONE, "a new RoomEffects has no effect")
	_check(not fx.is_running(), "a new RoomEffects is not running")
	fx.free()
	# Every themed room effect other than steam / none is handled by RoomEffects.
	for room: int in range(RoomThemeScript.themed_room_count()):
		var eff: StringName = RoomThemeScript.effect(room)
		if eff == RoomThemeScript.EFFECT_NONE or eff == RoomThemeScript.EFFECT_STEAM:
			continue
		_check(_animated_effects().has(eff), "room %d effect %s is supported" % [room, eff])


func _test_animated_effects(board: Rect2, cell: float, label: String) -> void:
	for eff: StringName in _animated_effects():
		var fx: RoomEffects = _new_effects()
		fx.setup(eff, board, cell)
		_check(fx.current_effect() == eff, "%s %s: current_effect" % [label, eff])
		await process_frame
		await process_frame
		_check(fx.is_running(), "%s %s: is_running after setup" % [label, eff])
		_check(fx.is_processing(), "%s %s: processing while running" % [label, eff])
		var start: PackedVector2Array = fx.debug_particle_positions()
		_check(start.size() > 0, "%s %s: has particles" % [label, eff])
		_check(start.size() <= RoomEffectsScript.MAX_PARTICLES, "%s %s: at most 14 particles" % [label, eff])
		_check(_all_inside(start, board), "%s %s: particles start inside the board rect" % [label, eff])
		var inside: bool = true
		var max_count: int = start.size()
		for i: int in range(SIM_STEPS):
			fx._process(SIM_STEP)
			var pts: PackedVector2Array = fx.debug_particle_positions()
			max_count = maxi(max_count, pts.size())
			if not _all_inside(pts, board):
				inside = false
				break
		_check(inside, "%s %s: particles stay inside the board rect over %d s" % [label, eff, int(SIM_STEPS * SIM_STEP)])
		_check(max_count <= RoomEffectsScript.MAX_PARTICLES, "%s %s: never more than 14 particles" % [label, eff])
		var end: PackedVector2Array = fx.debug_particle_positions()
		var moved: bool = false
		for i: int in range(mini(start.size(), end.size())):
			if start[i].distance_to(end[i]) > 0.5:
				moved = true
				break
		_check(moved, "%s %s: particles move" % [label, eff])
		await process_frame   # one real draw with the advanced state
		fx.setup(RoomThemeScript.EFFECT_NONE, board, cell)
		_check(not fx.is_running(), "%s %s: setup(&\"\") stops" % [label, eff])
		_check(not fx.is_processing(), "%s %s: setup(&\"\") stops _process" % [label, eff])
		_check(fx.debug_particle_positions().is_empty(), "%s %s: setup(&\"\") clears particles" % [label, eff])
		fx.queue_free()
	await process_frame


func _test_none_steam_unknown() -> void:
	var board: Rect2 = Rect2(40, 60, 520, 580)
	for eff: StringName in [RoomThemeScript.EFFECT_NONE, RoomThemeScript.EFFECT_STEAM, &"fireworks"]:
		var fx: RoomEffects = _new_effects()
		fx.setup(eff, board, 52.0)
		await process_frame
		_check(fx.current_effect() == RoomThemeScript.EFFECT_NONE, "'%s' sets no effect" % eff)
		_check(not fx.is_running(), "'%s' does not run" % eff)
		_check(not fx.is_processing(), "'%s' does not process" % eff)
		_check(fx.debug_particle_positions().is_empty(), "'%s' has no particles" % eff)
		fx.queue_free()
	# A zero board rect draws nothing even for a real effect.
	var empty_fx: RoomEffects = _new_effects()
	empty_fx.setup(RoomThemeScript.EFFECT_SNOW, Rect2(), 40.0)
	await process_frame
	_check(not empty_fx.is_running(), "an empty board rect does not run")
	empty_fx.queue_free()
	await process_frame


func _test_gull_passes() -> void:
	var board: Rect2 = Rect2(40, 60, 520, 580)
	var fx: RoomEffects = _new_effects()
	fx.setup(RoomThemeScript.EFFECT_GULL_SHADOW, board, 52.0)
	await process_frame
	var base_count: int = 0
	var seen_gull: bool = false
	var seen_gap: bool = false
	var passes: int = 0
	var was_visible: bool = false
	for i: int in range(320):
		fx._process(SIM_STEP)
		var n: int = fx.debug_particle_positions().size()
		if i == 0:
			base_count = n
		var gull_now: bool = n > 4
		if gull_now:
			seen_gull = true
		else:
			seen_gap = true
		if gull_now and not was_visible:
			passes += 1
		was_visible = gull_now
	_check(base_count >= 4, "gull_shadow has its glints")
	_check(seen_gull, "the gull shadow appears")
	_check(seen_gap, "the gull shadow is gone between passes")
	_check(passes >= 2 and passes <= 4, "gull passes every 9-14 s (%d passes in 32 s)" % passes)
	fx.queue_free()
	await process_frame


func _test_determinism() -> void:
	var board: Rect2 = Rect2(40, 60, 520, 580)
	for eff: StringName in _animated_effects():
		var a: RoomEffects = _new_effects()
		var b: RoomEffects = _new_effects()
		a.setup(eff, board, 52.0)
		b.setup(eff, board, 52.0)
		for i: int in range(25):
			a._process(SIM_STEP)
			b._process(SIM_STEP)
		_check(a.debug_particle_positions() == b.debug_particle_positions(), "%s is deterministic" % eff)
		# setup restarts: the same frame again after a fresh setup.
		var first: PackedVector2Array = a.debug_particle_positions()
		a.setup(eff, board, 52.0)
		for i: int in range(25):
			a._process(SIM_STEP)
		_check(a.debug_particle_positions() == first, "%s setup restarts the same way" % eff)
		a.free()
		b.free()


func _test_visibility() -> void:
	var fx: RoomEffects = _new_effects()
	fx.setup(RoomThemeScript.EFFECT_SAKURA, Rect2(40, 60, 520, 580), 52.0)
	await process_frame
	_check(fx.is_running(), "sakura runs while visible")
	fx.visible = false
	await process_frame
	_check(not fx.is_running(), "hidden effect does not run")
	_check(not fx.is_processing(), "hidden effect does not process")
	fx.visible = true
	await process_frame
	_check(fx.is_running(), "shown again: runs")
	_host.remove_child(fx)
	_check(not fx.is_processing(), "out of the tree: no processing")
	_host.add_child(fx)
	await process_frame
	_check(fx.is_running(), "back in the tree: runs")
	fx.queue_free()
	await process_frame


func _test_night_draw() -> void:
	if _palette == null:
		_check(false, "Palette autoload present")
		return
	var board: Rect2 = Rect2(40, 60, 520, 580)
	for mode: int in [1, 2]:   # Palette.NightMode.ON, OFF
		_palette.call("set_night_mode", mode)
		var night: bool = bool(_palette.call("is_night"))
		_check(night == (mode == 1), "night mode %d applied" % mode)
		for eff: StringName in _animated_effects():
			var fx: RoomEffects = _new_effects()
			fx.setup(eff, board, 52.0)
			for i: int in range(40):
				fx._process(SIM_STEP)
			fx.queue_redraw()
			await process_frame
			_check(fx.is_running(), "%s draws and runs (night=%s)" % [eff, night])
			fx.queue_free()
	_palette.call("set_night_mode", _old_night_mode)
	await process_frame


func _test_reduce_motion() -> void:
	if _sm == null:
		_check(false, "SaveManager autoload present")
		return
	var board: Rect2 = Rect2(40, 60, 520, 580)
	_sm.call("set_value", "settings.reduce_motion", true)
	for eff: StringName in _animated_effects():
		var fx: RoomEffects = _new_effects()
		fx.setup(eff, board, 52.0)
		await process_frame
		await process_frame
		_check(fx.current_effect() == eff, "reduce_motion %s: effect still set (static frame)" % eff)
		_check(not fx.is_running(), "reduce_motion %s: not running" % eff)
		_check(not fx.is_processing(), "reduce_motion %s: no processing" % eff)
		var pts: PackedVector2Array = fx.debug_particle_positions()
		_check(pts.size() > 0 and _all_inside(pts, board), "reduce_motion %s: static frame inside the board" % eff)
		fx.queue_free()

	# Turned on while running: the effect stops on its next frame.
	_sm.call("set_value", "settings.reduce_motion", false)
	var live: RoomEffects = _new_effects()
	live.setup(RoomThemeScript.EFFECT_DUST, board, 52.0)
	await process_frame
	_check(live.is_running(), "dust runs with reduce_motion off")
	_sm.call("set_value", "settings.reduce_motion", true)
	await process_frame
	await process_frame
	_check(not live.is_running(), "dust stops when reduce_motion turns on")
	_check(not live.is_processing(), "dust stops processing when reduce_motion turns on")
	_sm.call("set_value", "settings.reduce_motion", false)
	live.setup(RoomThemeScript.EFFECT_DUST, board, 52.0)
	await process_frame
	_check(live.is_running(), "setup after reduce_motion off runs again")
	live.queue_free()
	await process_frame


func _check(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		print("FAIL: ", label)
