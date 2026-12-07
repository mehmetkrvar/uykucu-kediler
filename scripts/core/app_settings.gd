class_name AppSettings
extends RefCounted

## Day 23 (design 15.3, 19.1, 20, 21): Central settings and accessibility controller.
## Persists values under SaveManager "settings.*", applies live changes to Audio, Palette,
## TranslationServer, and UI Control trees (Large Text +20%, Dyslexia-Friendly FontVariation,
## Screen Reader descriptions & cell narration), and emits GameState.settings_changed.

const CatDataScript = preload("res://scripts/core/cat_data.gd")
const LevelDataScript = preload("res://scripts/core/level_data.gd")
const BoardStateScript = preload("res://scripts/core/board_state.gd")
const RuleCheckerScript = preload("res://scripts/core/rule_checker.gd")

const DEFAULT_MUSIC: float = 0.8
const DEFAULT_SFX: float = 1.0
const DEFAULT_AMBIENT: float = 0.7
const DEFAULT_HAPTICS: bool = true
const DEFAULT_NIGHT_MODE: int = 0
const DEFAULT_WARM_NIGHT: bool = true
const DEFAULT_LEFT_HANDED: bool = false
const DEFAULT_REDUCE_MOTION: bool = false
const DEFAULT_LARGE_TEXT: bool = false
const DEFAULT_HIGH_CONTRAST_GRID: bool = false
const DEFAULT_DYSLEXIA_FONT: bool = false
const DEFAULT_SCREEN_READER: bool = false
const DEFAULT_SHOW_MISTAKES: bool = false
const DEFAULT_SURE_GLOW: bool = false
const DEFAULT_BEDTIME_REMINDER: bool = false
const DEFAULT_BEDTIME_HOUR: int = 22
const DEFAULT_SMART_DRAG: bool = false
const DEFAULT_CHAIN_DRAW: bool = false
const DEFAULT_LAST_CAT_AUTO: bool = false
const DEFAULT_MAGNIFIER_MODE: int = 2   # 0 = Auto (large boards), 1 = Always, 2 = Off (default)
const DEFAULT_LANGUAGE: String = ""

const LARGE_TEXT_SCALE: float = 1.20
const MIN_BEDTIME_HOUR: int = 20
const MAX_BEDTIME_HOUR: int = 23

const _META_BASE_FONT_SIZE: StringName = &"_a11y_base_font_size"
const _META_DYSLEXIA_APPLIED: StringName = &"_a11y_dyslexia_applied"
const _META_OWN_FONT: StringName = &"_a11y_had_own_font"
const _DYSLEXIA_BASE_FONT_PATH: String = "res://assets/fonts/Nunito-SemiBold.ttf"

static var _dyslexia_font_cache: FontVariation = null


# --- Readers -------------------------------------------------------------------------------------

static func defaults() -> Dictionary:
	return {
		"music": DEFAULT_MUSIC,
		"sfx": DEFAULT_SFX,
		"ambient": DEFAULT_AMBIENT,
		"haptics": DEFAULT_HAPTICS,
		"night_mode": DEFAULT_NIGHT_MODE,
		"warm_night": DEFAULT_WARM_NIGHT,
		"left_handed": DEFAULT_LEFT_HANDED,
		"reduce_motion": DEFAULT_REDUCE_MOTION,
		"large_text": DEFAULT_LARGE_TEXT,
		"high_contrast_grid": DEFAULT_HIGH_CONTRAST_GRID,
		"dyslexia_font": DEFAULT_DYSLEXIA_FONT,
		"screen_reader": DEFAULT_SCREEN_READER,
		"show_mistakes": DEFAULT_SHOW_MISTAKES,
		"sure_glow": DEFAULT_SURE_GLOW,
		"bedtime_reminder": DEFAULT_BEDTIME_REMINDER,
		"bedtime_hour": DEFAULT_BEDTIME_HOUR,
		"smart_drag": DEFAULT_SMART_DRAG,
		"chain_draw": DEFAULT_CHAIN_DRAW,
		"last_cat_auto": DEFAULT_LAST_CAT_AUTO,
		"magnifier_mode": DEFAULT_MAGNIFIER_MODE,
		"language": DEFAULT_LANGUAGE,
	}


static func music_volume() -> float:
	return clampf(_read_float("music", DEFAULT_MUSIC), 0.0, 1.0)


static func sfx_volume() -> float:
	return clampf(_read_float("sfx", DEFAULT_SFX), 0.0, 1.0)


static func ambient_volume() -> float:
	return clampf(_read_float("ambient", DEFAULT_AMBIENT), 0.0, 1.0)


static func is_haptics() -> bool:
	return _read_bool("haptics", DEFAULT_HAPTICS)


static func night_mode() -> int:
	return clampi(_read_int("night_mode", DEFAULT_NIGHT_MODE), 0, 2)


static func is_warm_night() -> bool:
	return _read_bool("warm_night", DEFAULT_WARM_NIGHT)


static func is_left_handed() -> bool:
	return _read_bool("left_handed", DEFAULT_LEFT_HANDED)


static func is_reduce_motion() -> bool:
	return _read_bool("reduce_motion", DEFAULT_REDUCE_MOTION)


static func is_large_text() -> bool:
	return _read_bool("large_text", DEFAULT_LARGE_TEXT)


static func is_high_contrast_grid() -> bool:
	return _read_bool("high_contrast_grid", DEFAULT_HIGH_CONTRAST_GRID)


static func is_dyslexia_font() -> bool:
	return _read_bool("dyslexia_font", DEFAULT_DYSLEXIA_FONT)


static func is_screen_reader() -> bool:
	return _read_bool("screen_reader", DEFAULT_SCREEN_READER)


static func is_show_mistakes() -> bool:
	return _read_bool("show_mistakes", DEFAULT_SHOW_MISTAKES)


static func is_sure_glow() -> bool:
	return _read_bool("sure_glow", DEFAULT_SURE_GLOW)


static func is_bedtime_reminder() -> bool:
	return _read_bool("bedtime_reminder", DEFAULT_BEDTIME_REMINDER)


static func bedtime_hour() -> int:
	return clampi(_read_int("bedtime_hour", DEFAULT_BEDTIME_HOUR), MIN_BEDTIME_HOUR, MAX_BEDTIME_HOUR)


static func is_smart_drag() -> bool:
	return false


static func is_chain_draw() -> bool:
	return false


static func is_last_cat_auto() -> bool:
	return false


static func magnifier_mode() -> int:
	return clampi(_read_int("magnifier_mode", DEFAULT_MAGNIFIER_MODE), 0, 2)


static func saved_language() -> String:
	var raw: String = str(_read_raw("language", DEFAULT_LANGUAGE)).to_lower().strip_edges()
	if raw == "tr" or raw.begins_with("tr_") or raw.begins_with("tr-"):
		return "tr"
	if raw == "en" or raw.begins_with("en_") or raw.begins_with("en-"):
		return "en"
	return ""


## Returns the currently active language ("tr" or "en").
static func active_language() -> String:
	var loc: String = TranslationServer.get_locale().to_lower()
	if loc == "tr" or loc.begins_with("tr_") or loc.begins_with("tr-"):
		return "tr"
	return "en"


static func font_scale() -> float:
	return LARGE_TEXT_SCALE if is_large_text() else 1.0


# --- Writers (persist + apply live + notify) -----------------------------------------------------

static func set_music(v: float) -> void:
	var c: float = clampf(v, 0.0, 1.0)
	_write("music", c)
	_apply_audio()
	_notify("music")


static func set_sfx(v: float) -> void:
	var c: float = clampf(v, 0.0, 1.0)
	_write("sfx", c)
	_apply_audio()
	_notify("sfx")


static func set_ambient(v: float) -> void:
	var c: float = clampf(v, 0.0, 1.0)
	_write("ambient", c)
	_apply_audio()
	_notify("ambient")


static func set_haptics(on: bool) -> void:
	_write("haptics", on)
	_notify("haptics")


static func set_night_mode(mode: int) -> void:
	var m: int = clampi(mode, 0, 2)
	_write("night_mode", m)
	_apply_palette()
	_notify("night_mode")


static func set_warm_night(on: bool) -> void:
	_write("warm_night", on)
	_apply_palette()
	_notify("warm_night")


static func set_left_handed(on: bool) -> void:
	_write("left_handed", on)
	_notify("left_handed")


static func set_reduce_motion(on: bool) -> void:
	_write("reduce_motion", on)
	_notify("reduce_motion")


static func set_large_text(on: bool) -> void:
	_write("large_text", on)
	_notify("large_text")


static func set_high_contrast_grid(on: bool) -> void:
	_write("high_contrast_grid", on)
	_notify("high_contrast_grid")


static func set_dyslexia_font(on: bool) -> void:
	_write("dyslexia_font", on)
	_notify("dyslexia_font")


static func set_screen_reader(on: bool) -> void:
	_write("screen_reader", on)
	_notify("screen_reader")


static func set_show_mistakes(on: bool) -> void:
	_write("show_mistakes", on)
	_notify("show_mistakes")


static func set_sure_glow(on: bool) -> void:
	_write("sure_glow", on)
	_notify("sure_glow")


static func set_bedtime_reminder(on: bool) -> void:
	_write("bedtime_reminder", on)
	_notify("bedtime_reminder")


static func set_bedtime_hour(hour: int) -> void:
	var h: int = clampi(hour, MIN_BEDTIME_HOUR, MAX_BEDTIME_HOUR)
	_write("bedtime_hour", h)
	_notify("bedtime_hour")


static func set_smart_drag(on: bool) -> void:
	_write("smart_drag", on)
	_notify("smart_drag")


static func set_chain_draw(on: bool) -> void:
	_write("chain_draw", on)
	_notify("chain_draw")


static func set_last_cat_auto(on: bool) -> void:
	_write("last_cat_auto", on)
	_notify("last_cat_auto")


static func set_magnifier_mode(mode: int) -> void:
	var m: int = clampi(mode, 0, 2)
	_write("magnifier_mode", m)
	_notify("magnifier_mode")


## Sets language to "tr", "en", or "" (device default) and switches TranslationServer immediately.
static func set_language(lang: String) -> void:
	var clean: String = lang.to_lower().strip_edges()
	if clean.begins_with("tr"):
		clean = "tr"
	elif clean.begins_with("en"):
		clean = "en"
	else:
		clean = ""
	_write("language", clean)
	var target: String = clean if not clean.is_empty() else LocaleUtil.pick_initial_locale()
	TranslationServer.set_locale(target)
	_notify("language")


## Resets every setting in SaveManager["settings"] back to factory defaults and applies live.
static func reset_to_defaults() -> void:
	var sm: Node = _autoload("SaveManager")
	if sm != null and sm.has_method("set_value"):
		sm.call("set_value", "settings", defaults())
	_apply_audio()
	_apply_palette()
	TranslationServer.set_locale(LocaleUtil.pick_initial_locale())
	_notify("*")


# --- Accessibility UI Helpers --------------------------------------------------------------------

## Cached dyslexia-friendly FontVariation: wider letter & word spacing + gentle stroke weight
## to make visually similar glyphs (b/d/p/q, I/l/1) clearer without external downloads.
static func dyslexia_variation() -> FontVariation:
	if _dyslexia_font_cache != null:
		return _dyslexia_font_cache
	var v: FontVariation = FontVariation.new()
	var base: Font = null
	if ResourceLoader.exists(_DYSLEXIA_BASE_FONT_PATH):
		base = load(_DYSLEXIA_BASE_FONT_PATH) as Font
	v.base_font = base if base != null else ThemeDB.fallback_font
	v.variation_embolden = 0.18
	v.spacing_glyph = 2
	v.spacing_space = 4
	v.spacing_top = 1
	v.spacing_bottom = 2
	_dyslexia_font_cache = v
	return _dyslexia_font_cache


## Applies Large Text (+20%) and Dyslexia-Friendly Font idempotently to a Control subtree.
## Safe to call repeatedly: original font sizes are cached once in metadata so scaling never compounds.
static func apply_accessibility_to_tree(root_node: Node) -> void:
	if root_node == null:
		return
	var scale: float = font_scale()
	var use_dyslexia: bool = is_dyslexia_font()
	var dys_font: Font = dyslexia_variation() if use_dyslexia else null
	_apply_node_recursive(root_node, scale, use_dyslexia, dys_font)


static func _apply_node_recursive(node: Node, scale: float, use_dyslexia: bool, dys_font: Font) -> void:
	if node is Control:
		var ctrl: Control = node as Control
		if ctrl is Label or ctrl is Button or ctrl is RichTextLabel:
			var size_key: StringName = &"normal_font_size" if ctrl is RichTextLabel else &"font_size"
			var font_key: StringName = &"normal_font" if ctrl is RichTextLabel else &"font"
			var base_sz: int
			if ctrl.has_meta(_META_BASE_FONT_SIZE):
				base_sz = int(ctrl.get_meta(_META_BASE_FONT_SIZE))
			else:
				base_sz = ctrl.get_theme_font_size(size_key)
				if base_sz <= 0:
					base_sz = 24
				ctrl.set_meta(_META_BASE_FONT_SIZE, base_sz)
			var target_sz: int = int(roundf(float(base_sz) * scale))
			if ctrl is Button and scale > 1.01 and ctrl.size.x >= 96.0:
				LocaleUtil.fit_button_font(ctrl as Button, target_sz, mini(base_sz, 16))
			else:
				ctrl.add_theme_font_size_override(size_key, target_sz)

			if use_dyslexia and dys_font != null:
				if not ctrl.has_meta(_META_DYSLEXIA_APPLIED):
					ctrl.set_meta(_META_OWN_FONT, ctrl.has_theme_font_override(font_key))
				ctrl.add_theme_font_override(font_key, dys_font)
				ctrl.set_meta(_META_DYSLEXIA_APPLIED, true)
			elif ctrl.has_meta(_META_DYSLEXIA_APPLIED):
				if not bool(ctrl.get_meta(_META_OWN_FONT, false)):
					ctrl.remove_theme_font_override(font_key)
				ctrl.remove_meta(_META_DYSLEXIA_APPLIED)
				ctrl.remove_meta(_META_OWN_FONT)

	for child: Node in node.get_children():
		_apply_node_recursive(child, scale, use_dyslexia, dys_font)


## Populates accessibility metadata safely across Godot 4.x builds.
static func set_accessible_label(ctrl: Control, label: String, desc: String = "") -> void:
	if ctrl == null:
		return
	if not desc.is_empty():
		ctrl.tooltip_text = desc
	elif not label.is_empty():
		ctrl.tooltip_text = label
	if "accessibility_name" in ctrl:
		ctrl.set("accessibility_name", label)
	if "accessibility_description" in ctrl and not desc.is_empty():
		ctrl.set("accessibility_description", desc)


# --- Screen Reader Board Narration (GDD §20) -----------------------------------------------------

## Builds a localized screen-reader description for a board cell, e.g.:
## TR: "Satır 3, sütun 5, sayı 6 kedi, uyanık"
## EN: "Row 3, column 5, number 6 cat, awake"
static func describe_cell(level: LevelDataScript, state: BoardStateScript, cell: Vector2i) -> String:
	if level == null or not level.in_bounds(cell):
		return ""
	var row: int = cell.y + 1
	var col: int = cell.x + 1
	var coord: String = TranslationServer.translate("READER_CELL_COORD") % [row, col]
	var kind_cell: int = level.cell(cell)
	if kind_cell == LevelDataScript.CELL_VOID:
		return "%s, %s" % [coord, TranslationServer.translate("READER_VOID")]
	if kind_cell == LevelDataScript.CELL_OBSTACLE:
		return "%s, %s" % [coord, TranslationServer.translate("READER_OBSTACLE")]

	var cat: CatDataScript = level.cat_at(cell)
	if cat != null:
		var cat_desc: String = _describe_cat(cat, state)
		return "%s, %s" % [coord, cat_desc]

	if state != null:
		var b: Blanket = state.blanket_at(cell)
		if b != null:
			var area: int = b.area()
			return "%s, %s" % [coord, TranslationServer.translate("READER_BLANKET_SQUARE") % area]

	return "%s, %s" % [coord, TranslationServer.translate("READER_EMPTY")]


static func _describe_cat(cat: CatDataScript, state: BoardStateScript) -> String:
	var kind_prefix: String = ""
	if cat.kind != CatDataScript.Kind.NORMAL:
		var k_key: String = _kind_title_key(cat.kind)
		if not k_key.is_empty():
			kind_prefix = TranslationServer.translate(k_key)

	var base_str: String
	if cat.kind == CatDataScript.Kind.MYSTERY:
		base_str = TranslationServer.translate("READER_MYSTERY_CAT")
	elif not kind_prefix.is_empty():
		base_str = TranslationServer.translate("READER_KIND_CAT") % [cat.number, kind_prefix]
	else:
		base_str = TranslationServer.translate("READER_NUM_CAT") % cat.number

	if state != null:
		var mood: int = RuleCheckerScript.cat_mood(state, cat)
		var state_key: String = "READER_STATE_WAITING"
		if mood == RuleCheckerScript.CatMood.SLEEPING:
			state_key = "READER_STATE_SLEEPING"
		elif mood == RuleCheckerScript.CatMood.RESTLESS:
			state_key = "READER_STATE_RESTLESS"
		base_str = "%s, %s" % [base_str, TranslationServer.translate(state_key)]
	return base_str


static func _kind_title_key(kind: int) -> String:
	match kind:
		CatDataScript.Kind.MYSTERY:
			return "INTRO_MYSTERY_TITLE"
		CatDataScript.Kind.BOX:
			return "INTRO_BOX_TITLE"
		CatDataScript.Kind.LONG:
			return "INTRO_LONG_TITLE"
		CatDataScript.Kind.TWIN:
			return "INTRO_TWIN_TITLE"
		CatDataScript.Kind.KITTEN:
			return "INTRO_KITTEN_TITLE"
		CatDataScript.Kind.GRUMPY:
			return "INTRO_GRUMPY_TITLE"
		CatDataScript.Kind.SOCIAL:
			return "INTRO_SOCIAL_TITLE"
		CatDataScript.Kind.WINDOW:
			return "INTRO_WINDOW_TITLE"
		CatDataScript.Kind.SLEEPY:
			return "INTRO_SLEEPY_TITLE"
		CatDataScript.Kind.MIRROR:
			return "INTRO_MIRROR_TITLE"
		_:
			return ""


## Builds a localized board summary for screen-reader users.
static func describe_board_summary(level: LevelDataScript, state: BoardStateScript) -> String:
	if level == null:
		return ""
	var total: int = level.cats.size()
	var sleeping: int = 0
	if state != null:
		for cat: CatDataScript in level.cats:
			if RuleCheckerScript.cat_mood(state, cat) == RuleCheckerScript.CatMood.SLEEPING:
				sleeping += 1
	var waiting: int = maxi(0, total - sleeping)
	var grid_part: String = TranslationServer.translate("READER_BOARD_SIZE") % [level.width, level.height]
	var progress_part: String = TranslationServer.translate("SLEEPING_PROGRESS") % [sleeping, total]
	if waiting == 0 and total > 0:
		return "%s · %s · %s" % [grid_part, progress_part, TranslationServer.translate("RESULT_ALL_ASLEEP")]
	var wait_part: String = LocaleUtil.format_count(waiting, "CATS_WAITING_ONE", "CATS_WAITING")
	return "%s · %s · %s" % [grid_part, progress_part, wait_part]


## Speaks text via OS TTS only when screen_reader is enabled and platform TTS is available.
static func speak(text: String) -> void:
	if text.is_empty() or not is_screen_reader():
		return
	if DisplayServer.get_name() == "headless":
		return
	if not DisplayServer.has_feature(DisplayServer.FEATURE_TEXT_TO_SPEECH):
		return
	var lang_prefix: String = active_language()
	var voices: PackedStringArray = DisplayServer.tts_get_voices_for_language(lang_prefix)
	var voice_id: String = voices[0] if not voices.is_empty() else ""
	if voice_id.is_empty():
		var all_voices: Array[Dictionary] = DisplayServer.tts_get_voices()
		if all_voices.is_empty():
			return
		voice_id = str(all_voices[0].get("id", ""))
	if voice_id.is_empty():
		return
	DisplayServer.tts_stop()
	DisplayServer.tts_speak(text, voice_id)


# --- Internals -----------------------------------------------------------------------------------

static func _read_raw(key: String, default_value: Variant) -> Variant:
	var sm: Node = _autoload("SaveManager")
	if sm == null or not sm.has_method("get_value"):
		return default_value
	var val: Variant = sm.call("get_value", "settings." + key, default_value)
	return default_value if val == null else val


static func _read_bool(key: String, default_value: bool) -> bool:
	return bool(_read_raw(key, default_value))


static func _read_int(key: String, default_value: int) -> int:
	var v: Variant = _read_raw(key, default_value)
	if v is int or v is float:
		return int(v)
	return default_value


static func _read_float(key: String, default_value: float) -> float:
	var v: Variant = _read_raw(key, default_value)
	if v is float or v is int:
		return float(v)
	return default_value


static func _write(key: String, value: Variant) -> void:
	var sm: Node = _autoload("SaveManager")
	if sm != null and sm.has_method("set_value"):
		sm.call("set_value", "settings." + key, value)


static func _apply_audio() -> void:
	var audio: Node = _autoload("Audio")
	if audio != null and audio.has_method("apply_settings"):
		audio.call("apply_settings")


static func _apply_palette() -> void:
	var pal: Node = _autoload("Palette")
	if pal != null and pal.has_method("apply_saved_settings"):
		pal.call("apply_saved_settings")


static func _notify(key: String) -> void:
	var gs: Node = _autoload("GameState")
	if gs != null and gs.has_method("notify_setting_changed"):
		gs.call("notify_setting_changed", key)


static func _autoload(node_name: String) -> Node:
	var loop: MainLoop = Engine.get_main_loop()
	if not (loop is SceneTree):
		return null
	var tree: SceneTree = loop as SceneTree
	if tree.root == null:
		return null
	return tree.root.get_node_or_null(node_name)
