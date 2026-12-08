extends SceneTree
## Headless integration tests for Redesign Stage 2: BootIntro and Router updates.
## Covers day/night rendering & wake-up rules, tap-to-skip (with 0.25 s guard) & Android back,
## natural 3.2 s completion emitting finished once, fast reduce_motion settled hold,
## auto_route = false never calling Router, auto_route = true routing to main_menu via Router,
## and null /root/Audio defensive safety. Uses a temporary save file; never touches real saves.
## Run: godot --headless --path . --script res://tests/test_boot_intro.gd

const RouterScript = preload("res://scripts/autoload/router.gd")

const BOOT_SCENE_PATH: String = "res://scenes/boot_intro.tscn"
const TEST_SAVE: String = "user://test_boot_intro_save.json"
const NIGHT_MODE_ON: int = 1
const NIGHT_MODE_OFF: int = 2
const ROUTER_WAIT_SEC: float = 0.85


class _FakeAudio extends Node:
	var sfx_calls: Array[StringName] = []

	func play_sfx(id: StringName, _pitch_step: int = -1) -> void:
		sfx_calls.append(id)

	func start_music(_room_index: int = 0, _night: bool = false) -> void:
		pass

	func stop_music(_fade: float = 1.0) -> void:
		pass

	func start_ambience(_kind: StringName) -> void:
		pass

	func set_music_enabled(_on: bool) -> void:
		pass

	func apply_settings() -> void:
		pass

	func clear() -> void:
		sfx_calls.clear()

	func count_sfx(id: StringName) -> int:
		var n: int = 0
		for entry: StringName in sfx_calls:
			if entry == id:
				n += 1
		return n


var _passed: int = 0
var _failed: int = 0
var _finished_count: int = 0

var _sm: Node = null
var _gs: Node = null
var _pal: Node = null
var _router: Node = null
var _old_save_path: String = ""
var _old_night_mode: int = 0
var _old_level: int = 1
var _real_audio: Node = null
var _real_audio_index: int = -1
var _fake_audio: _FakeAudio = null


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_sm = root.get_node_or_null(^"SaveManager")
	_gs = root.get_node_or_null(^"GameState")
	_pal = root.get_node_or_null(^"Palette")
	_router = root.get_node_or_null(^"Router")

	if _pal != null:
		_old_night_mode = int(_pal.get("night_mode"))
	if _gs != null:
		_old_level = int(_gs.get("current_level"))
	if _sm != null:
		_old_save_path = str(_sm.get("save_path"))
		_cleanup_save()
		_sm.set("save_path", TEST_SAVE)
		_sm.call("load_data")

	_install_fake_audio()

	_test_router_registration()
	await _test_scene_instantiation()
	await _test_reduce_motion_day_and_night()
	await _test_skip_and_input_guard()
	await _test_natural_finish_day()
	await _test_natural_finish_night()
	await _test_null_audio_safety()
	await _test_auto_route_to_main_menu()

	await _wait_prebuild()
	await process_frame

	_restore_real_audio()
	if _pal != null:
		_pal.call("set_night_mode", _old_night_mode)
	if _gs != null:
		_gs.set("current_level", _old_level)
	if _sm != null:
		var t: Variant = _sm.get("_debounce_timer")
		if t is Timer:
			(t as Timer).stop()
		_sm.set("save_path", _old_save_path)
		_sm.call("load_data")
	_cleanup_save()

	print("BootIntro tests finished: %d passed, %d failed" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _test_router_registration() -> void:
	_check(_router != null, "Router autoload is present")
	var scenes: Dictionary = RouterScript.SCENES
	_check(
		scenes.has("boot_intro") and str(scenes["boot_intro"]) == BOOT_SCENE_PATH,
		"Router.SCENES registers 'boot_intro' -> %s" % BOOT_SCENE_PATH
	)
	var expected_keys: Array[String] = [
		"main_menu", "game", "daily", "album", "cat_house", "quests", "pajama", "zen", "settings"
	]
	var all_kept: bool = true
	for key: String in expected_keys:
		if not scenes.has(key):
			all_kept = false
	_check(all_kept, "Router.SCENES preserves all existing scene keys")


func _test_scene_instantiation() -> void:
	_set_reduce_motion(true)
	_set_night_mode(NIGHT_MODE_OFF)

	var packed: PackedScene = load(BOOT_SCENE_PATH) as PackedScene
	_check(packed != null, "scenes/boot_intro.tscn loads as PackedScene")
	if packed == null:
		return

	var intro: BootIntro = packed.instantiate() as BootIntro
	_check(intro != null, "scenes/boot_intro.tscn root is BootIntro")
	if intro == null:
		return

	_check(is_equal_approx(BootIntro.DURATION, 3.2), "BootIntro.DURATION is 3.2 s")
	_check(intro.auto_route, "BootIntro.auto_route defaults to true")

	intro.auto_route = false
	root.add_child(intro)
	await process_frame
	await process_frame

	_check(intro.logo != null, "BootIntro exposes LogoView in logo")
	_check(intro.cats.size() == 3, "BootIntro exposes 3 CatPuppets in cats ([left, pamuk, right])")
	if intro.cats.size() == 3:
		var pamuk_fur: Color = CatPainter.pamuk_look().get("fur", Color.WHITE) as Color
		var center_fur: Color = intro.cats[1].look.get("fur", Color.BLACK) as Color
		_check(center_fur.is_equal_approx(pamuk_fur), "Center cat (cats[1]) uses Pamuk look")
		_check(
			(intro.cats[0].look.get("pattern", &"") as StringName) == SignatureCats.PATTERN_TABBY,
			"Left cat (cats[0]) is a ginger tabby"
		)
		_check(
			(intro.cats[2].look.get("pattern", &"") as StringName) == CatCatalog.PATTERN_TUXEDO,
			"Right cat (cats[2]) is a grey tuxedo"
		)

	# Art pack: the painted loading screen is the whole background, code-drawn pieces stay as hidden fallback.
	var has_art: bool = ArtAssets.loading_bg(TranslationServer.get_locale()) != null
	var picture: Control = intro.get_node_or_null(^"LoadingPicture") as Control
	if has_art:
		_check(picture != null, "Picture mode: LoadingPicture layer exists")
		if picture != null:
			_check(picture.size.is_equal_approx(intro.size), "Picture mode: LoadingPicture fills the screen")
			_check(
				picture.get_node_or_null(^"Art") != null and picture.get_node_or_null(^"LiveFx") != null,
				"Picture mode: art and live fx canvases exist"
			)
			var bed: CanvasItem = picture.get_node_or_null(^"BedMoonlit") as CanvasItem
			var art: CanvasItem = picture.get_node_or_null(^"Art") as CanvasItem
			_check(bed != null and not bed.visible and art != null and art.material == null,
					"Picture mode (day): no night grade")
		_check(not intro.logo.visible, "Picture mode: code-drawn logo stays hidden (the title is painted)")
	else:
		_check(picture == null and intro.logo.visible, "Fallback mode: code-drawn opening without the picture")

	_free_node(intro)
	await process_frame

	if has_art:
		_set_night_mode(NIGHT_MODE_ON)
		var night_intro: BootIntro = packed.instantiate() as BootIntro
		night_intro.auto_route = false
		root.add_child(night_intro)
		await process_frame
		var night_pic: Control = night_intro.get_node_or_null(^"LoadingPicture") as Control
		var night_art: CanvasItem = null
		var night_bed: CanvasItem = null
		if night_pic != null:
			night_art = night_pic.get_node_or_null(^"Art") as CanvasItem
			night_bed = night_pic.get_node_or_null(^"BedMoonlit") as CanvasItem
		_check(
			night_art != null and night_art.material is ShaderMaterial and night_bed != null and night_bed.visible,
			"Picture mode (night): night grade + moonlit bed"
		)
		_free_node(night_intro)
		_set_night_mode(NIGHT_MODE_OFF)
		await process_frame


func _test_reduce_motion_day_and_night() -> void:
	_set_reduce_motion(true)

	# Day settled frame.
	_set_night_mode(NIGHT_MODE_OFF)
	var intro_day: BootIntro = _spawn_intro(false)
	var t0: int = Time.get_ticks_msec()
	await process_frame
	await process_frame

	_check(intro_day.logo.is_revealed(), "Reduce motion (day): logo is settled immediately")
	_check(
		intro_day.cats[0].is_awake() and intro_day.cats[1].is_awake() and intro_day.cats[2].is_awake(),
		"Reduce motion (day): all three cats start awake in settled frame"
	)
	_check(not intro_day.is_done(), "Reduce motion (day): holds briefly before finishing")

	await _wait_until_done(intro_day, 1.8)
	var elapsed_day_ms: int = Time.get_ticks_msec() - t0
	_check(intro_day.is_done(), "Reduce motion (day): completes automatically")
	_check(_finished_count == 1, "Reduce motion (day): emits finished once (got %d)" % _finished_count)
	_check(
		elapsed_day_ms < 1400,
		"Reduce motion (day): finishes fast (%d ms < 1400 ms)" % elapsed_day_ms
	)
	_check(_router_idle_and_no_scene(), "Reduce motion (day): auto_route=false never calls Router")
	_free_node(intro_day)
	await process_frame

	# Night settled frame.
	_set_night_mode(NIGHT_MODE_ON)
	var intro_night: BootIntro = _spawn_intro(false)
	var t1: int = Time.get_ticks_msec()
	await process_frame
	await process_frame

	_check(intro_night.logo.is_revealed(), "Reduce motion (night): logo is settled immediately")
	_check(
		not intro_night.cats[0].is_awake() and intro_night.cats[1].is_awake() and not intro_night.cats[2].is_awake(),
		"Reduce motion (night): only Pamuk is awake while side cats stay asleep"
	)

	await _wait_until_done(intro_night, 1.8)
	var elapsed_night_ms: int = Time.get_ticks_msec() - t1
	_check(intro_night.is_done() and _finished_count == 1, "Reduce motion (night): completes once")
	_check(
		elapsed_night_ms < 1400,
		"Reduce motion (night): finishes fast (%d ms < 1400 ms)" % elapsed_night_ms
	)
	_free_node(intro_night)
	await process_frame


func _test_skip_and_input_guard() -> void:
	_set_reduce_motion(false)
	_set_night_mode(NIGHT_MODE_OFF)

	# Direct skip() is immediate and idempotent.
	var intro: BootIntro = _spawn_intro(false)
	await process_frame
	_check(not intro.is_done(), "Before skip(): is_done() is false")
	intro.skip()
	_check(intro.is_done(), "Direct skip(): sets is_done() immediately")
	_check(_finished_count == 1, "Direct skip(): emits finished once")
	intro.skip()
	_check(_finished_count == 1, "Second skip(): does not emit finished again")
	_check(_router_idle_and_no_scene(), "Direct skip() with auto_route=false never calls Router")
	_free_node(intro)
	await process_frame

	# Tap input respects 0.25 s guard, then skips on tap after 0.25 s.
	var intro_tap: BootIntro = _spawn_intro(false)
	await process_frame
	var early_touch: InputEventScreenTouch = InputEventScreenTouch.new()
	early_touch.pressed = true
	early_touch.position = Vector2(360.0, 640.0)
	intro_tap._gui_input(early_touch)
	_check(not intro_tap.is_done(), "Early tap before 0.25 s guard does not skip")

	await create_timer(0.32).timeout
	var late_touch: InputEventScreenTouch = InputEventScreenTouch.new()
	late_touch.pressed = true
	late_touch.position = Vector2(360.0, 640.0)
	intro_tap._gui_input(late_touch)
	_check(intro_tap.is_done() and _finished_count == 1, "Tap after 0.25 s skips and emits finished once")
	_free_node(intro_tap)
	await process_frame

	# Android back skips after 0.25 s guard.
	var intro_back: BootIntro = _spawn_intro(false)
	await create_timer(0.32).timeout
	intro_back.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	_check(intro_back.is_done() and _finished_count == 1, "Android back after 0.25 s skips and emits finished once")
	_free_node(intro_back)
	await process_frame


func _test_natural_finish_day() -> void:
	_set_reduce_motion(false)
	_set_night_mode(NIGHT_MODE_OFF)
	if _fake_audio != null:
		_fake_audio.clear()

	var intro: BootIntro = _spawn_intro(false)
	var t0: int = Time.get_ticks_msec()
	await process_frame

	_check(
		not intro.cats[0].is_awake() and not intro.cats[1].is_awake() and not intro.cats[2].is_awake(),
		"Natural day start: all three cats begin asleep on the cushion"
	)

	await _wait_until_done(intro, 4.5)
	var elapsed_ms: int = Time.get_ticks_msec() - t0

	_check(intro.is_done(), "Natural day finish: is_done() becomes true")
	_check(_finished_count == 1, "Natural day finish: finished emitted once (got %d)" % _finished_count)
	_check(elapsed_ms >= 2900, "Natural day finish: ran full ~3.2 s timeline (%d ms)" % elapsed_ms)
	_check(intro.logo.is_revealed(), "Natural day finish: logo is revealed")
	_check(
		intro.cats[0].is_awake() and intro.cats[1].is_awake() and intro.cats[2].is_awake(),
		"Natural day finish: all three cats woke up and sat up"
	)
	_check(
		_fake_audio != null and _fake_audio.count_sfx(&"mrr") == 1,
		"Natural day finish: Audio.play_sfx(&'mrr') fired once (got %d)" % (
			_fake_audio.count_sfx(&"mrr") if _fake_audio != null else -1
		)
	)
	_check(not intro.is_processing(), "Natural day finish: stops _process after completion")

	await create_timer(0.20).timeout
	_check(_finished_count == 1, "Natural day finish: still only one finished signal after extra wait")
	_check(_router_idle_and_no_scene(), "Natural day finish: auto_route=false never calls Router")
	_free_node(intro)
	await process_frame


func _test_natural_finish_night() -> void:
	_set_reduce_motion(false)
	_set_night_mode(NIGHT_MODE_ON)
	if _fake_audio != null:
		_fake_audio.clear()

	var intro: BootIntro = _spawn_intro(false)
	await _wait_until_done(intro, 4.5)

	_check(intro.is_done() and _finished_count == 1, "Natural night finish: completes and emits finished once")
	_check(intro.logo.is_revealed(), "Natural night finish: logo is revealed")
	_check(
		not intro.cats[0].is_awake() and intro.cats[1].is_awake() and not intro.cats[2].is_awake(),
		"Natural night finish: Pamuk woke up while side cats stayed asleep"
	)
	_check(
		_fake_audio != null and _fake_audio.count_sfx(&"mrr") == 1,
		"Natural night finish: Audio.play_sfx(&'mrr') fired once (got %d)" % (
			_fake_audio.count_sfx(&"mrr") if _fake_audio != null else -1
		)
	)
	_free_node(intro)
	await process_frame


func _test_null_audio_safety() -> void:
	_detach_fake_audio()
	_check(root.get_node_or_null(^"Audio") == null, "Null audio test: /root/Audio is absent")

	_set_reduce_motion(false)
	_set_night_mode(NIGHT_MODE_ON)
	var intro: BootIntro = _spawn_intro(false)
	await create_timer(1.25).timeout
	intro.skip()
	_check(intro.is_done() and _finished_count == 1, "Null audio safety: Pamuk wake and skip succeed without /root/Audio")
	_free_node(intro)
	await process_frame

	_install_fake_audio()


func _test_auto_route_to_main_menu() -> void:
	_set_reduce_motion(false)
	_set_night_mode(NIGHT_MODE_OFF)
	if _gs != null:
		_gs.set("current_level", 1)

	var err: Error = change_scene_to_file(BOOT_SCENE_PATH)
	_check(err == OK, "change_scene_to_file('boot_intro.tscn') succeeds")
	await process_frame
	await process_frame

	var boot: BootIntro = current_scene as BootIntro
	_check(boot != null and boot.auto_route, "Loaded boot_intro scene is BootIntro with auto_route=true")
	if boot == null:
		return

	_finished_count = 0
	boot.finished.connect(_on_intro_finished)
	boot.skip()
	_check(_finished_count == 1, "auto_route=true skip emits finished once")

	await create_timer(ROUTER_WAIT_SEC).timeout
	_check(
		current_scene != null and current_scene.name == "MainMenu",
		"auto_route=true transitions to MainMenu via Router (got %s)" % (
			str(current_scene.name) if current_scene != null else "null"
		)
	)
	_check(
		_router == null or not bool(_router.get("_transitioning")),
		"Router finishes fade transition cleanly within %.2f s" % ROUTER_WAIT_SEC
	)


func _spawn_intro(route: bool) -> BootIntro:
	_finished_count = 0
	var packed: PackedScene = load(BOOT_SCENE_PATH) as PackedScene
	var intro: BootIntro = packed.instantiate() as BootIntro
	intro.auto_route = route
	intro.finished.connect(_on_intro_finished)
	root.add_child(intro)
	return intro


func _on_intro_finished() -> void:
	_finished_count += 1


func _wait_until_done(intro: BootIntro, timeout_sec: float) -> void:
	var limit_ms: int = int(timeout_sec * 1000.0)
	var t0: int = Time.get_ticks_msec()
	while is_instance_valid(intro) and not intro.is_done() and Time.get_ticks_msec() - t0 < limit_ms:
		await process_frame


func _router_idle_and_no_scene() -> bool:
	var transitioning: bool = _router != null and bool(_router.get("_transitioning"))
	return (not transitioning) and current_scene == null


func _set_reduce_motion(on: bool) -> void:
	if _sm != null:
		_sm.call("set_value", "settings.reduce_motion", on)


func _set_night_mode(mode: int) -> void:
	if _pal != null:
		_pal.call("set_night_mode", mode)


func _install_fake_audio() -> void:
	var existing: Node = root.get_node_or_null(^"Audio")
	if existing != null and existing != _fake_audio:
		_real_audio = existing
		_real_audio_index = existing.get_index()
		root.remove_child(existing)
	if _fake_audio == null or not is_instance_valid(_fake_audio):
		_fake_audio = _FakeAudio.new()
		_fake_audio.name = "Audio"
	if not _fake_audio.is_inside_tree():
		root.add_child(_fake_audio)
	_fake_audio.clear()


func _detach_fake_audio() -> void:
	if _fake_audio != null and is_instance_valid(_fake_audio) and _fake_audio.is_inside_tree():
		root.remove_child(_fake_audio)


func _restore_real_audio() -> void:
	if _fake_audio != null and is_instance_valid(_fake_audio):
		if _fake_audio.is_inside_tree():
			root.remove_child(_fake_audio)
		_fake_audio.free()
		_fake_audio = null
	if _real_audio != null and is_instance_valid(_real_audio) and not _real_audio.is_inside_tree():
		root.add_child(_real_audio)
		if _real_audio_index >= 0 and _real_audio_index < root.get_child_count():
			root.move_child(_real_audio, _real_audio_index)


func _free_node(node: Node) -> void:
	if node != null and is_instance_valid(node):
		if node.is_inside_tree():
			node.get_parent().remove_child(node)
		node.free()


func _wait_prebuild() -> void:
	var t0: int = Time.get_ticks_msec()
	while not LevelRepository._prebuilding.is_empty() and Time.get_ticks_msec() - t0 < 60000:
		await process_frame


func _cleanup_save() -> void:
	for p: String in [TEST_SAVE, TEST_SAVE + ".bak", TEST_SAVE + ".tmp"]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))


func _check(condition: bool, label: String) -> void:
	if condition:
		_passed += 1
		print("PASS: %s" % label)
	else:
		_failed += 1
		print("FAIL: %s" % label)
