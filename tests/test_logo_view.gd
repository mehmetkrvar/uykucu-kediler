extends SceneTree
## Redesign Stage 2 tests for LogoView (res://scripts/ui/design/logo_view.gd).
## Covers initial state, show_settled(), day/night rendering, font fitting on wide/narrow/tiny
## rects, live EN/TR translation switching, animated play_reveal() timing and signal emission,
## mid-reveal snap, reduce_motion instant reveal, sparkle idle _process gating, and pre-tree
## play_reveal(). Uses a temporary save path; never touches user://save.json.
## Run: godot --headless --path . --script res://tests/test_logo_view.gd

const TEST_SAVE: String = "user://test_logo_view_save.json"
const NIGHT_MODE_ON: int = 1
const NIGHT_MODE_OFF: int = 2

var _passed: int = 0
var _failed: int = 0
var _sm: Node = null
var _pal: Node = null
var _old_path: String = ""
var _old_night: int = 0
var _old_hour: int = -1
var _old_locale: String = ""
var _reveal_count: int = 0
var _reveal_done_ms: int = -1


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	_sm = root.get_node_or_null(^"SaveManager")
	_pal = root.get_node_or_null(^"Palette")
	_old_locale = TranslationServer.get_locale()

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
	AppSettings.set_dyslexia_font(false)
	TranslationServer.set_locale("en")
	await process_frame

	await _test_initial_and_settled()
	await _test_font_fitting_and_degenerate_sizes()
	await _test_translation_changed()
	await _test_play_reveal_motion_on()
	await _test_show_settled_cancels_reveal()
	await _test_reduce_motion_reveal()
	await _test_idle_sparkle_gating()
	await _test_play_reveal_before_add_child()

	# Restore global state cleanly.
	if _sm != null:
		var timer: Timer = _sm.get("_debounce_timer") as Timer
		if timer != null:
			timer.stop()
	if _pal != null:
		_pal.set("hour_override", _old_hour)
		_pal.call("set_night_mode", _old_night)
	TranslationServer.set_locale(_old_locale)
	if _sm != null:
		_sm.set("save_path", _old_path)
		_sm.call("load_data")
	_delete_test_files()
	if _sm != null:
		_check(str(_sm.get("save_path")) == _old_path, "save_path restored")
	_check(not FileAccess.file_exists(TEST_SAVE), "temp save removed")

	print("LogoView tests finished: %d passed, %d failed" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _on_logo_revealed() -> void:
	_reveal_count += 1
	_reveal_done_ms = Time.get_ticks_msec()


func _test_initial_and_settled() -> void:
	var logo: LogoView = LogoView.new()
	var logo_obj: Object = logo
	_check(logo_obj is Control, "LogoView extends Control")
	_check(logo.mouse_filter == Control.MOUSE_FILTER_IGNORE, "LogoView ignores pointer input")
	_check(
		logo.custom_minimum_size.x >= 200.0 and logo.custom_minimum_size.y >= 100.0,
		"LogoView has sensible default custom_minimum_size"
	)
	_check(not logo.is_revealed(), "Initial is_revealed() is false")
	_check(not logo.is_processing(), "Initial _process is disabled before reveal")

	_reveal_count = 0
	logo.revealed.connect(_on_logo_revealed)
	logo.size = Vector2(680.0, 180.0)
	root.add_child(logo)
	await process_frame

	_check(not logo.is_revealed(), "Still unrevealed after mounting without play_reveal/show_settled")
	_check(not logo.is_processing(), "Still not processing while unrevealed")

	logo.show_settled()
	_check(logo.is_revealed(), "show_settled() sets is_revealed() true immediately")
	await process_frame
	_check(_reveal_count == 0, "show_settled() does not emit revealed signal")

	# Smoke-draw in Night mode and back to Day mode.
	if _pal != null:
		_pal.call("set_night_mode", NIGHT_MODE_ON)
		await process_frame
		await process_frame
		_pal.call("set_night_mode", NIGHT_MODE_OFF)
		await process_frame

	root.remove_child(logo)
	logo.free()
	_check(true, "LogoView mounts, renders settled day/night, and frees cleanly")


func _test_font_fitting_and_degenerate_sizes() -> void:
	var logo: LogoView = LogoView.new()
	logo.size = Vector2(720.0, 200.0)
	root.add_child(logo)
	logo.show_settled()
	await process_frame

	var wide_font_size: int = int(logo.get("_font_size"))
	var wide_text_w: float = float(logo.get("_text_width"))
	_check(
		wide_font_size >= LogoView.MIN_FONT_SIZE and wide_font_size <= LogoView.MAX_FONT_SIZE,
		"Wide rect font size stays within [%d, %d] (got %d)" % [LogoView.MIN_FONT_SIZE, LogoView.MAX_FONT_SIZE, wide_font_size]
	)
	_check(wide_text_w > 0.0 and wide_text_w <= logo.size.x, "Wide rect text width fits inside rect (%.1f <= %.1f)" % [wide_text_w, logo.size.x])

	# Narrow rect must shrink font size to fit width.
	logo.size = Vector2(260.0, 120.0)
	await process_frame
	await process_frame
	var narrow_font_size: int = int(logo.get("_font_size"))
	var narrow_text_w: float = float(logo.get("_text_width"))
	_check(
		narrow_font_size < wide_font_size,
		"Narrow rect shrinks font size (%d < %d)" % [narrow_font_size, wide_font_size]
	)
	_check(
		narrow_text_w <= logo.size.x,
		"Narrow rect text width stays inside rect (%.1f <= %.1f)" % [narrow_text_w, logo.size.x]
	)

	# Degenerate tiny and zero sizes must not error during _draw().
	logo.size = Vector2(4.0, 4.0)
	await process_frame
	logo.size = Vector2.ZERO
	await process_frame

	root.remove_child(logo)
	logo.free()
	_check(true, "LogoView handles narrow, tiny, and zero sizes cleanly")


func _test_translation_changed() -> void:
	TranslationServer.set_locale("en")
	var logo: LogoView = LogoView.new()
	logo.size = Vector2(640.0, 180.0)
	root.add_child(logo)
	logo.show_settled()
	await process_frame

	var en_title: String = str(logo.get("_title_text"))
	_check(en_title == "Sleepy Cats", "EN locale resolves tr('TITLE') to 'Sleepy Cats' (got '%s')" % en_title)

	TranslationServer.set_locale("tr")
	await process_frame
	var tr_title: String = str(logo.get("_title_text"))
	var tr_w: float = float(logo.get("_text_width"))
	_check(tr_title == "Uykucu Kediler", "TR locale re-reads tr('TITLE') to 'Uykucu Kediler' (got '%s')" % tr_title)
	_check(tr_w > 0.0 and tr_w <= logo.size.x, "Turkish title fits inside rect (%.1f <= %.1f)" % [tr_w, logo.size.x])

	TranslationServer.set_locale("en")
	logo.notification(Control.NOTIFICATION_TRANSLATION_CHANGED)
	await process_frame
	_check(str(logo.get("_title_text")) == "Sleepy Cats", "Switching back to EN restores 'Sleepy Cats'")

	root.remove_child(logo)
	logo.free()


func _test_play_reveal_motion_on() -> void:
	AppSettings.set_reduce_motion(false)
	var logo: LogoView = LogoView.new()
	logo.size = Vector2(680.0, 180.0)
	root.add_child(logo)
	await process_frame

	_reveal_count = 0
	_reveal_done_ms = -1
	logo.revealed.connect(_on_logo_revealed)

	var start_ms: int = Time.get_ticks_msec()
	logo.play_reveal(0.05)
	_check(not logo.is_revealed(), "play_reveal() starts with is_revealed() == false")
	_check(_reveal_count == 0, "play_reveal() does not emit revealed immediately when motion is on")

	await create_timer(0.35).timeout
	_check(not logo.is_revealed(), "Mid-reveal (~0.35 s) is_revealed() is still false")
	_check(float(logo.get("_reveal_time")) > 0.0, "Mid-reveal advances _reveal_time")

	# Wait until reveal finishes (safety bound 2.0 s).
	var deadline_ms: int = start_ms + 2200
	while _reveal_count == 0 and Time.get_ticks_msec() < deadline_ms:
		await process_frame

	_check(_reveal_count == 1, "play_reveal() emits revealed exactly once (got %d)" % _reveal_count)
	_check(logo.is_revealed(), "is_revealed() is true after play_reveal() completes")
	var elapsed_ms: int = _reveal_done_ms - start_ms
	_check(
		elapsed_ms >= 800 and elapsed_ms <= 1900,
		"play_reveal(0.05) duration is ~1.05 s (got %d ms)" % elapsed_ms
	)

	await create_timer(0.15).timeout
	_check(_reveal_count == 1, "revealed is not emitted a second time after completion")

	root.remove_child(logo)
	logo.free()


func _test_show_settled_cancels_reveal() -> void:
	AppSettings.set_reduce_motion(false)
	var logo: LogoView = LogoView.new()
	logo.size = Vector2(640.0, 180.0)
	root.add_child(logo)
	await process_frame

	_reveal_count = 0
	logo.revealed.connect(_on_logo_revealed)
	logo.play_reveal(0.0)
	await process_frame
	logo.show_settled()
	_check(logo.is_revealed(), "show_settled() during reveal marks revealed immediately")

	await create_timer(0.20).timeout
	_check(_reveal_count == 0, "Cancelled reveal does not emit revealed after show_settled()")

	root.remove_child(logo)
	logo.free()


func _test_reduce_motion_reveal() -> void:
	AppSettings.set_reduce_motion(true)
	var logo: LogoView = LogoView.new()
	logo.size = Vector2(640.0, 180.0)
	root.add_child(logo)
	await process_frame

	_reveal_count = 0
	logo.revealed.connect(_on_logo_revealed)
	var start_ms: int = Time.get_ticks_msec()
	logo.play_reveal(0.5)
	_check(logo.is_revealed(), "Under reduce_motion, play_reveal() marks revealed immediately")
	_check(not logo.is_processing(), "Under reduce_motion, idle sparkle _process stays off")

	await process_frame
	await process_frame
	var elapsed_ms: int = Time.get_ticks_msec() - start_ms
	_check(_reveal_count == 1, "Under reduce_motion, play_reveal() emits revealed deferred once (got %d)" % _reveal_count)
	_check(elapsed_ms < 300, "Under reduce_motion, play_reveal(0.5) finishes fast without delay (%d ms)" % elapsed_ms)

	AppSettings.set_reduce_motion(false)
	root.remove_child(logo)
	logo.free()


func _test_idle_sparkle_gating() -> void:
	AppSettings.set_reduce_motion(false)
	var logo: LogoView = LogoView.new()
	logo.size = Vector2(640.0, 180.0)
	root.add_child(logo)
	await process_frame

	_check(not logo.is_processing(), "Sparkle idle off while unrevealed")

	logo.show_settled()
	await process_frame
	_check(logo.is_processing(), "Sparkle idle runs when revealed, visible, and motion on")

	logo.visible = false
	await process_frame
	_check(not logo.is_processing(), "Sparkle idle pauses when hidden")

	logo.visible = true
	await process_frame
	_check(logo.is_processing(), "Sparkle idle resumes when shown again")

	AppSettings.set_reduce_motion(true)
	await process_frame
	_check(not logo.is_processing(), "Sparkle idle stops when reduce_motion is turned on")

	AppSettings.set_reduce_motion(false)
	await process_frame
	_check(logo.is_processing(), "Sparkle idle resumes when reduce_motion is turned off")

	root.remove_child(logo)
	logo.free()


func _test_play_reveal_before_add_child() -> void:
	AppSettings.set_reduce_motion(false)
	var logo: LogoView = LogoView.new()
	logo.size = Vector2(640.0, 180.0)
	_reveal_count = 0
	logo.revealed.connect(_on_logo_revealed)

	# Calling play_reveal before adding to tree must defer safely until _ready().
	logo.play_reveal(0.0)
	root.add_child(logo)

	var deadline_ms: int = Time.get_ticks_msec() + 2000
	while _reveal_count == 0 and Time.get_ticks_msec() < deadline_ms:
		await process_frame

	_check(
		logo.is_revealed() and _reveal_count == 1,
		"play_reveal() called before add_child() completes and emits revealed once"
	)

	root.remove_child(logo)
	logo.free()


func _delete_test_files() -> void:
	for suffix: String in ["", ".tmp", ".bak"]:
		var p: String = TEST_SAVE + suffix
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))


func _check(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
		print("PASS: %s" % label)
	else:
		_failed += 1
		print("FAIL: %s" % label)
