extends SceneTree

## Headless tests for Day 10 LevelEndScene (res://scripts/ui/level_end_scene.gd).
## Uses an isolated SaveManager with a temporary save_path (never touches user://save.json).
## Run: godot --headless --path . --script res://tests/test_end_scene.gd

const LevelEndSceneScript = preload("res://scripts/ui/level_end_scene.gd")
const SaveManagerScript = preload("res://scripts/autoload/save_manager.gd")
const PaletteScript = preload("res://scripts/autoload/palette.gd")

const TEST_SAVE_PATH: String = "user://test_end_scene_save.json"
const HOST_SIZE: Vector2 = Vector2(720.0, 1280.0)

var _passed: int = 0
var _failed: int = 0
var _scene: LevelEndSceneScript = null
var _finish_count: int = 0
var _play_start_ms: int = 0
var _finish_elapsed_ms: int = -1
var _playing_at_finish: bool = true
var _processing_at_finish: bool = true


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var sm: SaveManagerScript = _setup_temp_save_manager()
	var palette_node: Node = root.get_node_or_null("Palette")
	var has_palette: bool = palette_node != null and palette_node.has_method("set_night_mode")
	var orig_night_mode: int = 0
	if has_palette:
		orig_night_mode = int(palette_node.get("night_mode"))
		palette_node.call("set_night_mode", PaletteScript.NightMode.OFF)

	var host: Control = Control.new()
	host.name = "EndSceneTestHost"
	host.size = HOST_SIZE
	root.add_child(host)

	_scene = LevelEndSceneScript.new()
	_scene.name = "LevelEndScene"
	_scene.size = HOST_SIZE
	_scene.finished.connect(_on_scene_finished)
	host.add_child(_scene)
	await process_frame

	_test_initial_state()
	await _test_normal_timeline(sm)
	await _test_clear_resets(sm)
	await _test_z_particles_bounded_and_night(sm, palette_node, has_palette)
	await _test_reduce_motion(sm)
	await _test_empty_inputs_edge_case(sm)

	# Cleanup: restore Palette, free test nodes and temp SaveManager, remove temp save files.
	if has_palette:
		palette_node.call("set_night_mode", orig_night_mode)
	host.queue_free()
	await process_frame
	if is_instance_valid(sm):
		root.remove_child(sm)
		sm.free()
	_delete_test_files()
	_check(not FileAccess.file_exists(TEST_SAVE_PATH), "Temp save file cleaned up")

	print("End scene tests finished: %d passed, %d failed" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _on_scene_finished() -> void:
	_finish_count += 1
	_finish_elapsed_ms = Time.get_ticks_msec() - _play_start_ms
	_playing_at_finish = _scene.is_playing() if _scene != null else false
	_processing_at_finish = _scene.is_processing() if _scene != null else false


func _reset_finish_tracker() -> void:
	_finish_count = 0
	_finish_elapsed_ms = -1
	_playing_at_finish = true
	_processing_at_finish = true
	_play_start_ms = Time.get_ticks_msec()


func _setup_temp_save_manager() -> SaveManagerScript:
	_delete_test_files()
	var existing: Node = root.get_node_or_null("SaveManager")
	if existing != null:
		root.remove_child(existing)
		existing.free()
	var sm: SaveManagerScript = SaveManagerScript.new()
	sm.name = "SaveManager"
	sm.save_path = TEST_SAVE_PATH
	root.add_child(sm)
	return sm


func _delete_test_files() -> void:
	if FileAccess.file_exists(TEST_SAVE_PATH):
		DirAccess.remove_absolute(TEST_SAVE_PATH)
	if FileAccess.file_exists(TEST_SAVE_PATH + ".tmp"):
		DirAccess.remove_absolute(TEST_SAVE_PATH + ".tmp")
	if FileAccess.file_exists(TEST_SAVE_PATH + ".bak"):
		DirAccess.remove_absolute(TEST_SAVE_PATH + ".bak")


# --- Tests -----------------------------------------------------------------------------------

func _test_initial_state() -> void:
	_check(not _scene.is_playing(), "Initial: is_playing() is false")
	_check(not _scene.is_processing(), "Initial: _process is disabled when idle")
	_check(not _scene.visible, "Initial: hidden before play()")
	_check(_scene.mouse_filter == Control.MOUSE_FILTER_IGNORE, "Initial: mouse_filter is IGNORE")


func _test_normal_timeline(sm: SaveManagerScript) -> void:
	sm.set_value("settings.reduce_motion", false)
	var sky: Rect2 = Rect2(Vector2.ZERO, Vector2(720.0, 260.0))
	var cats: Array[Vector2] = [
		Vector2(180.0, 480.0),
		Vector2(360.0, 620.0),
		Vector2(540.0, 760.0),
	]

	_reset_finish_tracker()
	_scene.play(sky, cats)

	_check(_scene.is_playing(), "Normal: is_playing() toggles true on play()")
	_check(_scene.is_processing(), "Normal: _process enabled while playing")
	_check(_scene.visible, "Normal: visible during playback")
	var star_count: int = _scene._stars.size()
	_check(star_count >= 12 and star_count <= 18, "Normal: 12-18 stars created (%d)" % star_count)

	var all_stars_in_sky: bool = true
	for star_obj: RefCounted in _scene._stars:
		var sp: Vector2 = star_obj.get("pos") as Vector2
		if not sky.has_point(sp):
			all_stars_in_sky = false
			break
	_check(all_stars_in_sky, "Normal: every star lies inside sky_rect")

	var saw_dim: bool = false
	var saw_lamp_on: bool = false
	var saw_lamp_off: bool = false
	var saw_z: bool = false
	var saw_mid_playing: bool = false
	var max_z: int = 0

	var t0: int = Time.get_ticks_msec()
	while _finish_count == 0 and Time.get_ticks_msec() - t0 < 3500:
		await process_frame
		if _scene._elapsed >= 0.4 and _scene._elapsed < 1.2 and _scene.is_playing():
			saw_mid_playing = true
		if _scene._dim_alpha >= 0.30:
			saw_dim = true
		if _scene._lamp_alpha > 0.25:
			saw_lamp_on = true
		if _scene._elapsed >= 0.95 and _scene._lamp_alpha <= 0.001:
			saw_lamp_off = true
		var cur_z: int = _scene._z_particles.size()
		if cur_z > 0:
			saw_z = true
		if cur_z > max_z:
			max_z = cur_z

	_check(_finish_count == 1, "Normal: finished emitted exactly once")
	_check(saw_mid_playing, "Normal: still playing mid-timeline before finished")
	_check(
		_finish_elapsed_ms >= 1550 and _finish_elapsed_ms <= 2350,
		"Normal: finished after ~1.8 s (%d ms)" % _finish_elapsed_ms
	)
	_check(not _playing_at_finish, "Normal: is_playing() already false when finished emits")
	_check(not _processing_at_finish, "Normal: processing stopped when finished emits")
	_check(not _scene.is_playing(), "Normal: is_playing() is false after finished")
	_check(not _scene.is_processing(), "Normal: _process stops after finished")
	_check(saw_dim, "Normal: dim layer reached ~35%")
	_check(saw_lamp_on and saw_lamp_off, "Normal: warm lamp glow appeared and went out by 0.9 s")
	_check(
		saw_z and max_z <= LevelEndSceneScript.MAX_Z_PARTICLES,
		"Normal: z particles rose and stayed bounded (max=%d)" % max_z
	)
	_check(_scene._z_particles.is_empty(), "Normal: all z particles finished by 1.8 s")
	_check(
		_scene.visible and _scene._dim_alpha >= 0.30 and not _scene._stars.is_empty(),
		"Normal: dim and stars remain visible after finished until clear()"
	)


func _test_clear_resets(sm: SaveManagerScript) -> void:
	# 1) Clear after finished resets retained dim and stars.
	_scene.clear()
	_check(not _scene.is_playing(), "Clear (post-finish): is_playing() is false")
	_check(not _scene.is_processing(), "Clear (post-finish): _process is false")
	_check(not _scene.visible, "Clear (post-finish): scene hidden")
	_check(
		is_zero_approx(_scene._dim_alpha) and is_zero_approx(_scene._lamp_alpha),
		"Clear (post-finish): dim and lamp alphas reset to 0"
	)
	_check(
		_scene._stars.is_empty() and _scene._z_particles.is_empty(),
		"Clear (post-finish): stars and z particles cleared"
	)

	# 2) Clear mid-playback stops immediately and suppresses finished past the expected duration.
	sm.set_value("settings.reduce_motion", true)
	var mid_cats: Array[Vector2] = [Vector2(300.0, 500.0)]
	_reset_finish_tracker()
	_scene.play(Rect2(Vector2.ZERO, Vector2(720.0, 220.0)), mid_cats)
	await create_timer(0.12).timeout
	_check(_scene.is_playing(), "Clear (mid-play): playing before clear()")
	_scene.clear()
	_check(not _scene.is_playing(), "Clear (mid-play): is_playing() immediately false")
	_check(not _scene.is_processing(), "Clear (mid-play): _process stopped immediately")
	_check(not _scene.visible and _scene._stars.is_empty(), "Clear (mid-play): hidden and stars cleared")
	await create_timer(0.45).timeout
	_check(_finish_count == 0, "Clear (mid-play): cancelled play does not emit finished")
	sm.set_value("settings.reduce_motion", false)


func _test_z_particles_bounded_and_night(
	sm: SaveManagerScript,
	palette_node: Node,
	has_palette: bool
) -> void:
	sm.set_value("settings.reduce_motion", false)
	if has_palette:
		palette_node.call("set_night_mode", PaletteScript.NightMode.ON)

	var many_cats: Array[Vector2] = []
	for i: int in range(60):
		var col: int = i % 10
		var row: int = floori(float(i) / 10.0)
		many_cats.append(Vector2(60.0 + float(col) * 64.0, 320.0 + float(row) * 76.0))

	_reset_finish_tracker()
	_scene.play(Rect2(Vector2.ZERO, Vector2(720.0, 180.0)), many_cats)

	var max_alive: int = 0
	var exceeded_cap: bool = false
	var t0: int = Time.get_ticks_msec()
	while _finish_count == 0 and Time.get_ticks_msec() - t0 < 3500:
		await process_frame
		var alive: int = _scene._z_particles.size()
		if alive > max_alive:
			max_alive = alive
		if alive > LevelEndSceneScript.MAX_Z_PARTICLES:
			exceeded_cap = true

	_check(_finish_count == 1, "Stress/Night (60 cats): completed and emitted finished")
	_check(
		max_alive > 0 and not exceeded_cap and max_alive <= LevelEndSceneScript.MAX_Z_PARTICLES,
		"Stress/Night (60 cats): z particles stayed bounded <= %d (peak=%d)" % [
			LevelEndSceneScript.MAX_Z_PARTICLES,
			max_alive,
		]
	)
	_check(not _scene.is_playing() and not _scene.is_processing(), "Stress/Night: idle and stopped after finished")
	_scene.clear()

	if has_palette:
		palette_node.call("set_night_mode", PaletteScript.NightMode.OFF)


func _test_reduce_motion(sm: SaveManagerScript) -> void:
	sm.set_value("settings.reduce_motion", true)
	var sky: Rect2 = Rect2(Vector2.ZERO, Vector2(720.0, 260.0))
	var cats: Array[Vector2] = [Vector2(200.0, 500.0), Vector2(460.0, 640.0)]

	_reset_finish_tracker()
	_scene.play(sky, cats)

	_check(_scene.is_playing() and _scene.is_processing(), "Reduce motion: starts playing and processing")
	_check(
		_scene._dim_alpha >= 0.30 and _scene._stars.size() >= 12 and _scene._stars.size() <= 18,
		"Reduce motion: dim and static stars shown immediately"
	)
	_check(
		is_zero_approx(_scene._lamp_alpha) and _scene._z_particles.is_empty(),
		"Reduce motion: no lamp sweep or rising z particles"
	)

	var saw_any_z: bool = false
	var saw_any_lamp: bool = false
	var t0: int = Time.get_ticks_msec()
	while _finish_count == 0 and Time.get_ticks_msec() - t0 < 1800:
		await process_frame
		if not _scene._z_particles.is_empty():
			saw_any_z = true
		if _scene._lamp_alpha > 0.001:
			saw_any_lamp = true

	_check(_finish_count == 1, "Reduce motion: emits finished once")
	_check(
		_finish_elapsed_ms >= 280 and _finish_elapsed_ms <= 750,
		"Reduce motion: finishes after ~0.4 s (%d ms)" % _finish_elapsed_ms
	)
	_check(not saw_any_z and not saw_any_lamp, "Reduce motion: stays static (no z or lamp animation)")
	_check(not _scene.is_playing() and not _scene.is_processing(), "Reduce motion: stops playing and processing after finished")
	_check(
		_scene.visible and _scene._dim_alpha >= 0.30 and not _scene._stars.is_empty(),
		"Reduce motion: dim and static stars remain until clear()"
	)
	_scene.clear()


func _test_empty_inputs_edge_case(sm: SaveManagerScript) -> void:
	sm.set_value("settings.reduce_motion", true)
	var empty_cats: Array[Vector2] = []
	_reset_finish_tracker()
	_scene.play(Rect2(), empty_cats)

	var t0: int = Time.get_ticks_msec()
	while _finish_count == 0 and Time.get_ticks_msec() - t0 < 1800:
		await process_frame

	_check(_finish_count == 1, "Empty inputs: fallback sky_rect and empty cat_points still finish cleanly")
	_check(_scene._stars.size() >= 12 and _scene._stars.size() <= 18, "Empty inputs: fallback sky builds 12-18 stars")
	_check(not _scene.is_playing() and not _scene.is_processing(), "Empty inputs: stopped after finished")
	_scene.clear()


func _check(condition: bool, label: String) -> void:
	if condition:
		_passed += 1
		print("PASS: %s" % label)
	else:
		_failed += 1
		print("FAIL: %s" % label)
