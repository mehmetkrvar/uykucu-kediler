extends SceneTree
## Day 15: kind intro card strings (en/tr), rule reminder strings, and animated illustrations
## across all kinds, day/night themes, and reduce_motion on/off.
## Uses a temporary save path; never touches the player's save, and restores locale & Palette.
## Run: godot --headless --path . --script res://tests/test_intro_cards.gd

const PaletteScript = preload("res://scripts/autoload/palette.gd")
const TEST_SAVE: String = "user://test_intro_cards_save.json"

const KIND_KEYS: Array[String] = [
	"mystery",
	"box",
	"long",
	"twin",
	"kitten",
	"grumpy",
	"social",
	"window",
	"sleepy",
	"mirror",
]

const DRAW_KEYS: Array[String] = [
	"obstacle",
	"mystery",
	"box",
	"long",
	"twin",
	"kitten",
	"grumpy",
	"social",
	"window",
	"sleepy",
	"mirror",
	"unknown_fallback",
]

const ANIM_SAMPLE_TIMES: Array[float] = [0.45, 0.95, 1.48, 2.65]

var _passed: int = 0
var _failed: int = 0
var _sm: Node = null
var _pal: Node = null
var _old_path: String = ""
var _old_locale: String = ""
var _old_night_mode: int = PaletteScript.NightMode.AUTO


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_old_locale = TranslationServer.get_locale()
	_sm = root.get_node_or_null(^"SaveManager")
	_pal = root.get_node_or_null(^"Palette")

	_check(_sm != null, "SaveManager autoload present")
	_check(_pal != null, "Palette autoload present")

	if _pal != null:
		_old_night_mode = int(_pal.get("night_mode"))
	if _sm != null:
		_old_path = str(_sm.get("save_path"))
		_cleanup_temp_save_files()
		_sm.set("save_path", TEST_SAVE)
		_sm.call("load_data")
		_sm.call("set_value", IntroCard.SAVE_KEY, [])

	_test_kind_intros_match_keys()
	_test_strings_en_tr()
	await _test_cards_draw_all_modes()

	# Restore locale, Palette night mode, and SaveManager without touching the player's save.
	TranslationServer.set_locale(_old_locale)
	if _pal != null:
		_pal.call("set_night_mode", _old_night_mode)
	if _sm != null:
		var timer_var: Variant = _sm.get("_debounce_timer")
		if timer_var is Timer:
			(timer_var as Timer).stop()
		_sm.set("_dirty", false)
		_sm.set("save_path", _old_path)
		_sm.call("load_data")
	_cleanup_temp_save_files()

	_check(TranslationServer.get_locale() == _old_locale, "locale restored")
	_check(not FileAccess.file_exists(TEST_SAVE), "temp save file cleaned up")

	print("Intro card tests finished: %d passed, %d failed" % [_passed, _failed])
	quit(1 if _failed > 0 else 0)


func _cleanup_temp_save_files() -> void:
	var paths: Array[String] = [TEST_SAVE, TEST_SAVE + ".bak", TEST_SAVE + ".tmp"]
	for p: String in paths:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))


func _test_kind_intros_match_keys() -> void:
	var plan_keys: Array[String] = []
	for entry: Array in LevelPlan.KIND_INTROS:
		if entry.size() >= 2:
			plan_keys.append(str(entry[1]))
	_check(plan_keys.size() == KIND_KEYS.size(), "LevelPlan.KIND_INTROS count matches 10 special kinds")
	for k: String in KIND_KEYS:
		_check(plan_keys.has(k), "LevelPlan.KIND_INTROS includes '%s'" % k)


func _test_strings_en_tr() -> void:
	var all_keys: Array[String] = []
	for k: String in KIND_KEYS:
		var uk: String = k.to_upper()
		all_keys.append("INTRO_%s_TITLE" % uk)
		all_keys.append("INTRO_%s_TEXT" % uk)
		all_keys.append("RULE_%s" % uk)
	all_keys.append("RULE_NORMAL")
	all_keys.append("RULE_MOTHER")
	all_keys.append("INTRO_OBSTACLE_TITLE")
	all_keys.append("INTRO_OBSTACLE_TEXT")
	all_keys.append("GOT_IT")

	var en_vals: Dictionary[String, String] = {}
	var tr_vals: Dictionary[String, String] = {}

	var locales: Array[String] = ["en", "tr"]
	for loc: String in locales:
		TranslationServer.set_locale(loc)
		for key_id: String in all_keys:
			var translated: String = String(TranslationServer.translate(StringName(key_id)))
			_check(
				not translated.is_empty() and translated != key_id,
				"%s translated in %s (got '%s')" % [key_id, loc, translated]
			)
			if loc == "en":
				en_vals[key_id] = translated
			else:
				tr_vals[key_id] = translated

	for key_id: String in all_keys:
		var en_txt: String = en_vals[key_id] if en_vals.has(key_id) else ""
		var tr_txt: String = tr_vals[key_id] if tr_vals.has(key_id) else ""
		_check(
			not en_txt.is_empty() and not tr_txt.is_empty() and en_txt != tr_txt,
			"%s has distinct en and tr translations" % key_id
		)


func _test_cards_draw_all_modes() -> void:
	var card: IntroCard = IntroCard.new()
	card.size = Vector2(720.0, 1280.0)
	root.add_child(card)
	await process_frame

	var closed_count: Array[int] = [0]
	card.closed.connect(func() -> void: closed_count[0] += 1)
	var expected_closes: int = 0

	var locales_for_mode: Array[String] = ["en", "tr"]
	var night_modes: Array[bool] = [false, true]
	var reduce_modes: Array[bool] = [false, true]

	for night_on: bool in night_modes:
		if _pal != null:
			_pal.call(
				"set_night_mode",
				PaletteScript.NightMode.ON if night_on else PaletteScript.NightMode.OFF
			)
		TranslationServer.set_locale(locales_for_mode[1 if night_on else 0])

		for reduced: bool in reduce_modes:
			if _sm != null:
				_sm.call("set_value", "settings.reduce_motion", reduced)

			var mode_tag: String = "%s/reduce=%s" % ["night" if night_on else "day", "on" if reduced else "off"]
			for key: String in DRAW_KEYS:
				var room_idx: int = 1 if key == "obstacle" else 0
				card.open(key, room_idx)
				await process_frame

				_check(card.is_open() and card.visible, "open('%s') opens in %s" % [key, mode_tag])

				var illus: Control = card.get("_illustration") as Control
				_check(
					illus != null and illus.size.x >= 200.0 and illus.size.y >= 200.0,
					"illustration has drawable size for '%s' in %s" % [key, mode_tag]
				)

				if key != "unknown_fallback":
					var uk: String = key.to_upper()
					var title_txt: String = card.title_label.text if card.title_label != null else ""
					var body_txt: String = card.text_label.text if card.text_label != null else ""
					_check(
						not title_txt.is_empty() and title_txt != ("INTRO_%s_TITLE" % uk),
						"card title translated for '%s' in %s" % [key, mode_tag]
					)
					_check(
						not body_txt.is_empty() and body_txt != ("INTRO_%s_TEXT" % uk),
						"card text translated for '%s' in %s" % [key, mode_tag]
					)

				var should_process: bool = (not reduced) and (key != "unknown_fallback")
				if illus != null:
					_check(
						illus.is_processing() == should_process,
						"illustration processing=%s for '%s' in %s" % [str(should_process), key, mode_tag]
					)
					if should_process:
						for sample_t: float in ANIM_SAMPLE_TIMES:
							illus.set("_anim_time", sample_t)
							illus.queue_redraw()
							await process_frame
					else:
						illus.queue_redraw()
						await process_frame

				card.close()
				expected_closes += 1
				_check(
					not card.is_open() and not card.visible,
					"close() closes '%s' in %s" % [key, mode_tag]
				)
				if illus != null:
					_check(
						not illus.is_processing(),
						"illustration stops processing after close for '%s' in %s" % [key, mode_tag]
					)

	_check(closed_count[0] == expected_closes, "closed signal fired %d times" % expected_closes)

	for k: String in KIND_KEYS:
		_check(IntroCard.has_seen(k), "IntroCard.has_seen('%s') is true after opening" % k)

	card.queue_free()
	await process_frame


func _check(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		print("FAIL: " + label)
