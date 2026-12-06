extends SceneTree
## Day 23 core tests: AppSettings (persistence, clamping, live Audio/Palette/Locale,
## reset, idempotent Large Text +20% and Dyslexia FontVariation, screen-reader cell
## narration), Haptics soft-mode half intensity, LocaleUtil enhancements, and full
## EN/TR strings.csv integrity audit. Uses a temp save path.
## Run: godot --headless --path . --script res://tests/test_day23_core.gd

const AppSettingsScript = preload("res://scripts/core/app_settings.gd")
const HapticsScript = preload("res://scripts/core/haptics.gd")

const TEST_SAVE: String = "user://test_day23_core_save.json"

var _passed: int = 0
var _failed: int = 0
var _sm: Node
var _gs: Node
var _pal: Node
var _audio: Node
var _old_path: String = ""
var _old_night: int = 0
var _old_warm: bool = true
var _old_hour: int = -1
var _old_locale: String = "en"
var _old_soft: bool = false
var _signals_seen: Array[String] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_sm = root.get_node_or_null(^"SaveManager")
	_gs = root.get_node_or_null(^"GameState")
	_pal = root.get_node_or_null(^"Palette")
	_audio = root.get_node_or_null(^"Audio")
	_check(_sm != null and _gs != null and _pal != null and _audio != null, "autoloads present")
	if _sm == null or _gs == null or _pal == null or _audio == null:
		_finish()
		return

	_old_path = str(_sm.get("save_path"))
	_old_night = int(_pal.get("night_mode"))
	_old_warm = bool(_pal.get("warm_night"))
	_old_hour = int(_pal.get("hour_override"))
	_old_locale = TranslationServer.get_locale()
	_old_soft = bool(_audio.call("is_soft_mode"))

	_delete_test_files()
	_sm.set("save_path", TEST_SAVE)
	_sm.call("save_data", {})
	_sm.call("load_data")
	_gs.connect("settings_changed", _on_setting_signal)

	_test_defaults_and_clamping()
	_test_live_audio_palette_locale()
	_test_reset_to_defaults()
	_test_accessibility_tree_and_dyslexia()
	_test_haptics_soft_scale()
	_test_locale_util_rules()
	_test_screen_reader_narration()
	_test_strings_csv_audit()

	if _gs.is_connected("settings_changed", _on_setting_signal):
		_gs.disconnect("settings_changed", _on_setting_signal)

	# Restore everything cleanly.
	var timer: Timer = _sm.get("_debounce_timer") as Timer
	if timer != null:
		timer.stop()
	_audio.call("set_soft_mode", _old_soft)
	_pal.set("hour_override", _old_hour)
	_pal.set("warm_night", _old_warm)
	_pal.call("set_night_mode", _old_night)
	TranslationServer.set_locale(_old_locale)
	_sm.set("save_path", _old_path)
	_sm.call("load_data")
	_audio.call("apply_settings")
	_delete_test_files()
	_check(str(_sm.get("save_path")) == _old_path, "save_path restored")
	_check(not FileAccess.file_exists(TEST_SAVE), "temp save cleaned up")
	_finish()


func _on_setting_signal(key: String) -> void:
	_signals_seen.append(key)


func _test_defaults_and_clamping() -> void:
	_check(is_equal_approx(AppSettingsScript.music_volume(), 0.8), "default music = 0.8")
	_check(is_equal_approx(AppSettingsScript.sfx_volume(), 1.0), "default sfx = 1.0")
	_check(is_equal_approx(AppSettingsScript.ambient_volume(), 0.7), "default ambient = 0.7")
	_check(AppSettingsScript.is_haptics(), "default haptics = true")
	_check(AppSettingsScript.night_mode() == 0, "default night_mode = AUTO (0)")
	_check(AppSettingsScript.is_warm_night(), "default warm_night = true")
	_check(not AppSettingsScript.is_left_handed(), "default left_handed = false")
	_check(not AppSettingsScript.is_reduce_motion(), "default reduce_motion = false")
	_check(not AppSettingsScript.is_large_text(), "default large_text = false")
	_check(not AppSettingsScript.is_high_contrast_grid(), "default high_contrast_grid = false")
	_check(not AppSettingsScript.is_dyslexia_font(), "default dyslexia_font = false")
	_check(not AppSettingsScript.is_screen_reader(), "default screen_reader = false")
	_check(not AppSettingsScript.is_show_mistakes(), "default show_mistakes = false")
	_check(not AppSettingsScript.is_sure_glow(), "default sure_glow = false")
	_check(not AppSettingsScript.is_bedtime_reminder(), "default bedtime_reminder = false")
	_check(AppSettingsScript.bedtime_hour() == 22, "default bedtime_hour = 22")
	_check(is_equal_approx(AppSettingsScript.font_scale(), 1.0), "default font_scale = 1.0")

	_signals_seen.clear()
	AppSettingsScript.set_music(1.7)
	AppSettingsScript.set_sfx(-0.5)
	AppSettingsScript.set_ambient(0.35)
	AppSettingsScript.set_night_mode(9)
	AppSettingsScript.set_bedtime_hour(15)
	_check(is_equal_approx(AppSettingsScript.music_volume(), 1.0), "music clamped to 1.0")
	_check(is_equal_approx(AppSettingsScript.sfx_volume(), 0.0), "sfx clamped to 0.0")
	_check(is_equal_approx(AppSettingsScript.ambient_volume(), 0.35), "ambient stored 0.35")
	_check(AppSettingsScript.night_mode() == 2, "night_mode clamped to 2")
	_check(AppSettingsScript.bedtime_hour() == 20, "bedtime_hour clamped to 20")
	AppSettingsScript.set_bedtime_hour(29)
	_check(AppSettingsScript.bedtime_hour() == 23, "bedtime_hour clamped to 23")
	_check(_signals_seen.has("music") and _signals_seen.has("sfx") and _signals_seen.has("bedtime_hour"),
		"GameState.settings_changed emitted for each changed key")


func _test_live_audio_palette_locale() -> void:
	# Audio live bus mute/unmute
	AppSettingsScript.set_music(0.0)
	var m_idx: int = AudioServer.get_bus_index(&"Music")
	_check(m_idx != -1 and AudioServer.is_bus_mute(m_idx), "set_music(0.0) mutes Music bus")
	AppSettingsScript.set_music(0.75)
	_check(not AudioServer.is_bus_mute(m_idx), "set_music(0.75) unmutes Music bus")

	# Palette live night_mode & warm_night
	_pal.set("hour_override", 14)
	AppSettingsScript.set_night_mode(1)
	_check(bool(_pal.call("is_night")), "set_night_mode(1) flips Palette to night live")
	AppSettingsScript.set_warm_night(false)
	_check(not bool(_pal.get("warm_night")), "set_warm_night(false) updates Palette.warm_night live")
	AppSettingsScript.set_night_mode(2)
	_check(not bool(_pal.call("is_night")), "set_night_mode(2) flips Palette to day live")

	# Language live switch & normalization
	AppSettingsScript.set_language("tr_TR")
	_check(AppSettingsScript.saved_language() == "tr" and AppSettingsScript.active_language() == "tr",
		"set_language('tr_TR') normalizes and switches locale to tr")
	AppSettingsScript.set_language("en_US")
	_check(AppSettingsScript.saved_language() == "en" and AppSettingsScript.active_language() == "en",
		"set_language('en_US') normalizes and switches locale to en")
	AppSettingsScript.set_language("fr")
	_check(AppSettingsScript.saved_language() == "", "unknown language falls back to device default ('')")


func _test_reset_to_defaults() -> void:
	AppSettingsScript.set_large_text(true)
	AppSettingsScript.set_high_contrast_grid(true)
	AppSettingsScript.set_dyslexia_font(true)
	AppSettingsScript.set_screen_reader(true)
	AppSettingsScript.set_show_mistakes(true)
	AppSettingsScript.set_sure_glow(true)
	AppSettingsScript.set_left_handed(true)
	AppSettingsScript.set_reduce_motion(true)
	AppSettingsScript.set_bedtime_reminder(true)
	_check(is_equal_approx(AppSettingsScript.font_scale(), 1.20), "large_text font_scale = 1.20")

	_signals_seen.clear()
	AppSettingsScript.reset_to_defaults()
	_check(_signals_seen.has("*"), "reset_to_defaults emits '*'")
	_check(not AppSettingsScript.is_large_text(), "reset clears large_text")
	_check(not AppSettingsScript.is_high_contrast_grid(), "reset clears high_contrast_grid")
	_check(not AppSettingsScript.is_dyslexia_font(), "reset clears dyslexia_font")
	_check(not AppSettingsScript.is_screen_reader(), "reset clears screen_reader")
	_check(not AppSettingsScript.is_show_mistakes(), "reset clears show_mistakes")
	_check(not AppSettingsScript.is_sure_glow(), "reset clears sure_glow")
	_check(not AppSettingsScript.is_left_handed(), "reset clears left_handed")
	_check(not AppSettingsScript.is_reduce_motion(), "reset clears reduce_motion")
	_check(not AppSettingsScript.is_bedtime_reminder(), "reset clears bedtime_reminder")
	_check(AppSettingsScript.bedtime_hour() == 22, "reset restores bedtime_hour = 22")
	_check(is_equal_approx(AppSettingsScript.music_volume(), 0.8), "reset restores music = 0.8")


func _test_accessibility_tree_and_dyslexia() -> void:
	var host: Control = Control.new()
	var lbl: Label = Label.new()
	lbl.text = "Sleepy Cats"
	lbl.add_theme_font_size_override("font_size", 20)
	var btn: Button = Button.new()
	btn.text = "Play"
	btn.add_theme_font_size_override("font_size", 30)
	host.add_child(lbl)
	host.add_child(btn)

	# Baseline (large_text = false, dyslexia_font = false)
	AppSettingsScript.apply_accessibility_to_tree(host)
	_check(lbl.get_theme_font_size("font_size") == 20, "baseline label font = 20")
	_check(btn.get_theme_font_size("font_size") == 30, "baseline button font = 30")
	_check(not lbl.has_theme_font_override("font"), "no dyslexia font override when off")

	# Turn on Large Text (+20%) and call TWICE to prove idempotency
	AppSettingsScript.set_large_text(true)
	AppSettingsScript.apply_accessibility_to_tree(host)
	AppSettingsScript.apply_accessibility_to_tree(host)
	_check(lbl.get_theme_font_size("font_size") == 24, "large_text scales 20 -> 24 without compounding")
	_check(btn.get_theme_font_size("font_size") == 36, "large_text scales 30 -> 36 without compounding")

	# Turn on Dyslexia FontVariation
	AppSettingsScript.set_dyslexia_font(true)
	AppSettingsScript.apply_accessibility_to_tree(host)
	var dys: FontVariation = AppSettingsScript.dyslexia_variation()
	_check(dys != null and dys.spacing_glyph >= 2 and dys.spacing_space >= 4 and dys.variation_embolden > 0.0,
		"dyslexia FontVariation has wider letter/word spacing and embolden")
	_check(lbl.get_theme_font("font") == dys, "label uses dyslexia FontVariation")
	_check(btn.get_theme_font("font") == dys, "button uses dyslexia FontVariation")

	# Turn both OFF -> exact original sizes & cleared font override
	AppSettingsScript.set_large_text(false)
	AppSettingsScript.set_dyslexia_font(false)
	AppSettingsScript.apply_accessibility_to_tree(host)
	_check(lbl.get_theme_font_size("font_size") == 20, "label font reverts cleanly to 20")
	_check(btn.get_theme_font_size("font_size") == 30, "button font reverts cleanly to 30")
	_check(not lbl.has_theme_font_override("font"), "label dyslexia override removed cleanly")
	_check(not btn.has_theme_font_override("font"), "button dyslexia override removed cleanly")

	# Accessible metadata helper
	AppSettingsScript.set_accessible_label(btn, "Play Game", "Starts current puzzle")
	_check(btn.tooltip_text == "Starts current puzzle", "set_accessible_label sets tooltip_text")
	host.free()


func _test_haptics_soft_scale() -> void:
	_audio.call("set_soft_mode", false)
	_check(is_equal_approx(HapticsScript.amplitude_scale(), 1.0), "Haptics.amplitude_scale() = 1.0 outside soft mode")
	_audio.call("set_soft_mode", true)
	_check(is_equal_approx(HapticsScript.amplitude_scale(), 0.5), "Haptics.amplitude_scale() = 0.5 in Bedtime Routine soft mode")
	_audio.call("set_soft_mode", false)


func _test_locale_util_rules() -> void:
	TranslationServer.set_locale("tr")
	_check(LocaleUtil.is_turkish(), "LocaleUtil.is_turkish() true for tr")
	_check(LocaleUtil.upper("ipucu") == "İPUCU", "TR upper('ipucu') == 'İPUCU'")
	_check(LocaleUtil.lower("İSTANBUL IĞDIR") == "istanbul ığdır", "TR lower preserves dotted/dotless i/ı")
	_check(LocaleUtil.format_number(1240) == "1.240", "TR number format 1.240")
	_check(LocaleUtil.format_count(1, "CATS_WAITING_ONE", "CATS_WAITING") == "1 kedi uyumayı bekliyor",
		"TR singular count: 1 kedi")
	_check(LocaleUtil.format_count(3, "CATS_WAITING_ONE", "CATS_WAITING") == "3 kedi uyumayı bekliyor",
		"TR plural count without plural suffix: 3 kedi")
	_check(LocaleUtil.format_count(1, "ZEN_SOLVED_PILL_ONE", "ZEN_SOLVED_PILL") == "1 sakin bulmaca",
		"TR Zen count singular")
	_check(LocaleUtil.format_count(4, "ZEN_SOLVED_PILL_ONE", "ZEN_SOLVED_PILL") == "4 sakin bulmaca",
		"TR Zen count plural")

	TranslationServer.set_locale("en")
	_check(not LocaleUtil.is_turkish(), "LocaleUtil.is_turkish() false for en")
	_check(LocaleUtil.lower("ISTANBUL") == "istanbul", "EN lower('ISTANBUL') == 'istanbul'")
	_check(LocaleUtil.format_number(1240) == "1,240", "EN number format 1,240")
	_check(LocaleUtil.format_count(1, "CATS_WAITING_ONE", "CATS_WAITING") == "1 cat is waiting to nap",
		"EN singular count: 1 cat is")
	_check(LocaleUtil.format_count(3, "CATS_WAITING_ONE", "CATS_WAITING") == "3 cats are waiting to nap",
		"EN plural count: 3 cats are")
	_check(LocaleUtil.format_count(1, "ZEN_SOLVED_PILL_ONE", "ZEN_SOLVED_PILL") == "1 peaceful board",
		"EN Zen count singular")
	_check(LocaleUtil.format_count(4, "ZEN_SOLVED_PILL_ONE", "ZEN_SOLVED_PILL") == "4 peaceful boards",
		"EN Zen count plural")

	# Button font shrinker for long Turkish text
	var b: Button = Button.new()
	b.clip_text = true
	b.text = "Yatma Saati Hatırlatıcısı Açık"
	b.size = Vector2(140.0, 64.0)
	LocaleUtil.fit_button_font(b, 30, 14)
	var fitted: int = b.get_theme_font_size("font_size")
	_check(fitted >= 14 and fitted < 30, "fit_button_font shrinks long text inside 140px button (%d)" % fitted)
	b.free()


func _test_screen_reader_narration() -> void:
	var lvl: LevelData = LevelData.from_dict({
		"id": "reader_test",
		"width": 4,
		"height": 3,
		"tier": 2,
		"rows": [".#..", "....", "...."],
		"cats": [
			{"x": 0, "y": 0, "n": 2},
			{"x": 2, "y": 1, "n": 6, "kind": "mystery"},
			{"x": 3, "y": 2, "n": 3, "kind": "box"},
		],
	})
	var bs: BoardState = BoardState.new(lvl)

	# Turkish cell descriptions (before placing blanket)
	TranslationServer.set_locale("tr")
	var tr_cat: String = AppSettingsScript.describe_cell(lvl, bs, Vector2i(0, 0))
	var tr_obs: String = AppSettingsScript.describe_cell(lvl, bs, Vector2i(1, 0))
	var tr_emp: String = AppSettingsScript.describe_cell(lvl, bs, Vector2i(3, 0))
	var tr_mys: String = AppSettingsScript.describe_cell(lvl, bs, Vector2i(2, 1))
	_check(tr_cat.contains("Satır 1, sütun 1") and tr_cat.contains("sayı 2 kedi") and tr_cat.contains("uyanık"),
		"TR cat narration (%s)" % tr_cat)
	_check(tr_obs.contains("Satır 1, sütun 2") and tr_obs.contains("engel"),
		"TR obstacle narration (%s)" % tr_obs)
	_check(tr_emp.contains("boş kare"), "TR empty cell narration (%s)" % tr_emp)
	_check(tr_mys.contains("gizemli kedi"), "TR mystery cat narration (%s)" % tr_mys)

	# Place blanket over cat (0,0) -> sleeping!
	bs.place(Rect2i(0, 0, 1, 2))
	var tr_sleep: String = AppSettingsScript.describe_cell(lvl, bs, Vector2i(0, 0))
	var tr_cov: String = AppSettingsScript.describe_cell(lvl, bs, Vector2i(0, 1))
	var tr_sum: String = AppSettingsScript.describe_board_summary(lvl, bs)
	_check(tr_sleep.contains("uyuyor"), "TR covered cat reports uyuyor (%s)" % tr_sleep)
	_check(tr_cov.contains("2 karelik battaniye"), "TR covered empty cell reports blanket area (%s)" % tr_cov)
	_check(tr_sum.contains("4 × 3") and tr_sum.contains("1 / 3"), "TR board summary (%s)" % tr_sum)

	# English cell descriptions
	TranslationServer.set_locale("en")
	var en_sleep: String = AppSettingsScript.describe_cell(lvl, bs, Vector2i(0, 0))
	var en_obs: String = AppSettingsScript.describe_cell(lvl, bs, Vector2i(1, 0))
	var en_box: String = AppSettingsScript.describe_cell(lvl, bs, Vector2i(3, 2))
	var en_sum: String = AppSettingsScript.describe_board_summary(lvl, bs)
	_check(en_sleep.contains("Row 1, column 1") and en_sleep.contains("number 2 cat") and en_sleep.contains("asleep"),
		"EN cat narration (%s)" % en_sleep)
	_check(en_obs.contains("Row 1, column 2") and en_obs.contains("obstacle"), "EN obstacle narration (%s)" % en_obs)
	_check(en_box.contains("number 3") and en_box.contains("Box Cat") and en_box.contains("awake"),
		"EN special kind narration (%s)" % en_box)
	_check(en_sum.contains("4 by 3") and en_sum.contains("1 / 3") and en_sum.contains("2 cats are"),
		"EN board summary (%s)" % en_sum)


func _test_strings_csv_audit() -> void:
	var f: FileAccess = FileAccess.open("res://localization/strings.csv", FileAccess.READ)
	_check(f != null, "strings.csv opens for audit")
	if f == null:
		return
	var header: PackedStringArray = f.get_csv_line()
	_check(header.size() >= 3 and header[0] == "keys" and header[1] == "en" and header[2] == "tr",
		"strings.csv header is keys,en,tr")
	var seen: Dictionary = {}
	var dupes: int = 0
	var empty_en: int = 0
	var empty_tr: int = 0
	var bad_cols: int = 0
	var untranslated_en: int = 0
	var untranslated_tr: int = 0
	var total_keys: int = 0

	while not f.eof_reached():
		var row: PackedStringArray = f.get_csv_line()
		if row.is_empty():
			continue
		var key: String = row[0].strip_edges()
		if key.is_empty():
			continue
		total_keys += 1
		if row.size() != 3:
			bad_cols += 1
		if seen.has(key):
			dupes += 1
		seen[key] = true
		var en_val: String = row[1].strip_edges() if row.size() >= 2 else ""
		var tr_val: String = row[2].strip_edges() if row.size() >= 3 else ""
		if en_val.is_empty():
			empty_en += 1
		if tr_val.is_empty():
			empty_tr += 1
		TranslationServer.set_locale("en")
		if str(TranslationServer.translate(key)) == key:
			untranslated_en += 1
		TranslationServer.set_locale("tr")
		if str(TranslationServer.translate(key)) == key:
			untranslated_tr += 1
	f.close()

	_check(total_keys >= 500, "strings.csv has >= 500 keys (%d)" % total_keys)
	_check(dupes == 0, "strings.csv has zero duplicate keys (%d)" % dupes)
	_check(bad_cols == 0, "strings.csv has exactly 3 columns on every row (%d bad)" % bad_cols)
	_check(empty_en == 0, "strings.csv has zero empty EN values (%d)" % empty_en)
	_check(empty_tr == 0, "strings.csv has zero empty TR values (%d)" % empty_tr)
	_check(untranslated_en == 0, "every key resolves in strings.en.translation (%d missing)" % untranslated_en)
	_check(untranslated_tr == 0, "every key resolves in strings.tr.translation (%d missing)" % untranslated_tr)


func _delete_test_files() -> void:
	for suffix: String in ["", ".tmp", ".bak"]:
		var p: String = TEST_SAVE + suffix
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))


func _check(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		print("FAIL: " + label)


func _finish() -> void:
	print("Day 23 core tests finished: %d passed, %d failed" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)
