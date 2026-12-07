class_name SettingsScreen
extends Control

## Day 23 (design 15.3, 19.1, 20, 21): Settings & Accessibility screen.
## Works both as a standalone routed scene (modal_mode = false, scenes/settings.tscn)
## and as a live modal overlay inside MainMenu and GameScreen (modal_mode = true).
## Controls audio sliders, haptics, Night Theme / Warm Night / Bedtime Reminder,
## Accessibility (Large Text +20%, High Contrast Grid, Reduce Motion, Left-Handed,
## Dyslexia Font, Screen Reader), Puzzle Assists (Show Mistakes, Sure Glow), and
## instant Turkish / English language switching.

const SafeAreaContainerScript = preload("res://scripts/ui/safe_area_container.gd")
const TouchScrollScript = preload("res://scripts/ui/touch_scroll.gd")
const AppSettingsScript = preload("res://scripts/core/app_settings.gd")
const HapticsScript = preload("res://scripts/core/haptics.gd")
const ArtAssetsScript = preload("res://scripts/core/art_assets.gd")
const THEME_PATH: String = "res://ui/theme/main_theme.tres"

signal closed

const CORNER_RADIUS: int = 24
const PILL_RADIUS: int = 20
const CORNER_DETAIL: int = 10
const TOP_BUTTON_HEIGHT: float = 84.0
const TOP_BUTTON_WIDTH: float = 148.0
const TOGGLE_WIDTH: float = 114.0
const TOGGLE_HEIGHT: float = 58.0

## When true, starts hidden and acts as an in-scene modal (open() / close()).
var modal_mode: bool = false

var safe_area_container: SafeAreaContainerScript
var back_button: Button
var title_label: Label
var scroll: ScrollContainer

# Language controls
var lang_tr_button: Button
var lang_en_button: Button

# Audio & Haptics controls
var music_slider: HSlider
var music_value_label: Label
var sfx_slider: HSlider
var sfx_value_label: Label
var ambient_slider: HSlider
var ambient_value_label: Label
var haptics_toggle: Button

# Theme & Sleep controls
var night_buttons: Array[Button] = []   # [Auto, On, Off]
var warm_night_toggle: Button
var bedtime_toggle: Button
var bedtime_hour_row: HBoxContainer
var bedtime_minus_button: Button
var bedtime_hour_label: Label
var bedtime_plus_button: Button
var bedtime_preview_label: Label

# Accessibility controls
var large_text_toggle: Button
var high_contrast_toggle: Button
var reduce_motion_toggle: Button
var left_handed_toggle: Button
var dyslexia_toggle: Button
var screen_reader_toggle: Button

# Controls (Day 24: Magnifier — default Off)
var magnifier_buttons: Array[Button] = []   # [Auto, Always, Off]

# Puzzle Assist controls (GDD §15.3)
var assist_note_label: Label
var show_mistakes_toggle: Button
var sure_glow_toggle: Button

# Footer controls
var reset_button: Button
var version_label: Label

var _background: ColorRect
var _section_panels: Array[PanelContainer] = []
var _section_titles: Array[Label] = []
var _row_titles: Array[Label] = []
var _row_subs: Array[Label] = []
var _toggle_buttons: Dictionary = {}   # setting_key -> Button
var _toggle_art: Dictionary = {}       # setting_key -> TextureRect (hand-drawn paw switch)
var _section_title_keys: Dictionary = {}   # Label -> key
var _row_title_keys: Dictionary = {}       # Label -> key
var _row_sub_keys: Dictionary = {}         # Label -> key

var _open: bool = false
var _syncing_ui: bool = false
var _fade_tween: Tween = null


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if theme == null and ResourceLoader.exists(THEME_PATH):
		theme = load(THEME_PATH) as Theme

	_build_ui()
	_connect_signals()

	if modal_mode:
		_open = false
		visible = false
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	else:
		_open = true
		visible = true
		mouse_filter = Control.MOUSE_FILTER_STOP
		refresh()


func _exit_tree() -> void:
	_kill_fade()
	_disconnect_signals()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_refresh_texts()
		AppSettingsScript.apply_accessibility_to_tree(self)
	elif what == NOTIFICATION_WM_GO_BACK_REQUEST and is_node_ready():
		if modal_mode:
			if _open:
				close()
		else:
			_on_back_pressed()


func is_open() -> bool:
	return _open


func open() -> void:
	_open = true
	visible = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	if scroll != null:
		scroll.scroll_vertical = 0
	refresh()
	_kill_fade()
	if AppSettingsScript.is_reduce_motion() or not is_inside_tree():
		modulate.a = 1.0
	else:
		modulate.a = 0.0
		_fade_tween = create_tween()
		_fade_tween.tween_property(self, "modulate:a", 1.0, 0.16).set_trans(Tween.TRANS_SINE)


func close() -> void:
	if not _open:
		return
	_open = false
	_kill_fade()
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sm: Node = _get_autoload("SaveManager")
	if sm != null and sm.has_method("flush"):
		sm.call("flush")
	closed.emit()


func refresh() -> void:
	if back_button == null:
		return
	_syncing_ui = true
	_sync_values()
	_refresh_texts()
	_apply_palette()
	AppSettingsScript.apply_accessibility_to_tree(self)
	_syncing_ui = false


# --- UI construction -----------------------------------------------------------------------------

func _build_ui() -> void:
	_background = ColorRect.new()
	_background.name = "Background"
	_background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_background.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_background)

	safe_area_container = SafeAreaContainerScript.new()
	safe_area_container.name = "SafeAreaContainer"
	add_child(safe_area_container)

	var root_box: VBoxContainer = VBoxContainer.new()
	root_box.name = "Content"
	root_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root_box.add_theme_constant_override("separation", 14)
	safe_area_container.add_child(root_box)

	# Top Bar
	var top_bar: HBoxContainer = HBoxContainer.new()
	top_bar.name = "TopBar"
	top_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_bar.alignment = BoxContainer.ALIGNMENT_CENTER
	top_bar.add_theme_constant_override("separation", 12)
	root_box.add_child(top_bar)

	back_button = Button.new()
	back_button.name = "BackButton"
	back_button.custom_minimum_size = Vector2(TOP_BUTTON_WIDTH, TOP_BUTTON_HEIGHT)
	back_button.add_theme_font_size_override("font_size", 26)
	ArtAssetsScript.apply_button_icon(
		back_button, ArtAssetsScript.icon("close_x" if modal_mode else "back"), 24 if modal_mode else 26, 8
	)
	back_button.pressed.connect(_on_back_pressed)
	top_bar.add_child(back_button)

	title_label = _make_label("TitleLabel", 38, HORIZONTAL_ALIGNMENT_CENTER)
	title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_bar.add_child(title_label)

	var right_spacer: Control = Control.new()
	right_spacer.custom_minimum_size = Vector2(TOP_BUTTON_WIDTH, 0.0)
	right_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_bar.add_child(right_spacer)

	# Scroll body
	scroll = TouchScrollScript.new()
	scroll.name = "SettingsScroll"
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root_box.add_child(scroll)

	var margin: MarginContainer = MarginContainer.new()
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.add_theme_constant_override("margin_right", 10)
	margin.add_theme_constant_override("margin_bottom", 14)
	scroll.add_child(margin)

	var body: VBoxContainer = VBoxContainer.new()
	body.name = "SettingsBody"
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 16)
	margin.add_child(body)

	# 1) Language section (instant live TR / EN switch)
	var lang_sec: VBoxContainer = _make_section(body, "LANGUAGE")
	var lang_row: HBoxContainer = HBoxContainer.new()
	lang_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lang_row.add_theme_constant_override("separation", 12)
	lang_sec.add_child(lang_row)

	lang_tr_button = Button.new()
	lang_tr_button.name = "LangTR"
	lang_tr_button.text = "Türkçe"
	lang_tr_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lang_tr_button.custom_minimum_size = Vector2(0.0, 64.0)
	lang_tr_button.add_theme_font_size_override("font_size", 24)
	lang_tr_button.pressed.connect(_on_language_pressed.bind("tr"))
	lang_row.add_child(lang_tr_button)

	lang_en_button = Button.new()
	lang_en_button.name = "LangEN"
	lang_en_button.text = "English"
	lang_en_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lang_en_button.custom_minimum_size = Vector2(0.0, 64.0)
	lang_en_button.add_theme_font_size_override("font_size", 24)
	lang_en_button.pressed.connect(_on_language_pressed.bind("en"))
	lang_row.add_child(lang_en_button)

	# 2) Sound & Haptics section
	var audio_sec: VBoxContainer = _make_section(body, "SETTINGS_SEC_AUDIO")
	var m_pair: Dictionary = _make_slider_row(audio_sec, "MUSIC", "MusicSlider", _on_music_changed)
	music_slider = m_pair["slider"] as HSlider
	music_value_label = m_pair["value"] as Label

	var s_pair: Dictionary = _make_slider_row(audio_sec, "SFX", "SfxSlider", _on_sfx_changed)
	sfx_slider = s_pair["slider"] as HSlider
	sfx_value_label = s_pair["value"] as Label
	sfx_slider.drag_ended.connect(_on_sfx_drag_ended)

	var a_pair: Dictionary = _make_slider_row(audio_sec, "AMBIENT", "AmbientSlider", _on_ambient_changed)
	ambient_slider = a_pair["slider"] as HSlider
	ambient_value_label = a_pair["value"] as Label

	haptics_toggle = _make_toggle_row(audio_sec, "HAPTICS", "SETTINGS_HAPTICS_DESC", "haptics", _on_haptics_toggled)

	# 3) Theme & Sleep section
	var theme_sec: VBoxContainer = _make_section(body, "SETTINGS_SEC_THEME")
	var night_lbl: Label = _make_label("NightModeLabel", 23, HORIZONTAL_ALIGNMENT_LEFT)
	_row_titles.append(night_lbl)
	_row_title_keys[night_lbl] = "NIGHT_THEME"
	theme_sec.add_child(night_lbl)

	var night_row: HBoxContainer = HBoxContainer.new()
	night_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	night_row.add_theme_constant_override("separation", 10)
	theme_sec.add_child(night_row)
	night_buttons.clear()
	for mode_idx: int in range(3):
		var nb: Button = Button.new()
		nb.name = "NightMode_%d" % mode_idx
		nb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		nb.custom_minimum_size = Vector2(0.0, 58.0)
		nb.add_theme_font_size_override("font_size", 21)
		nb.pressed.connect(_on_night_mode_pressed.bind(mode_idx))
		night_row.add_child(nb)
		night_buttons.append(nb)

	warm_night_toggle = _make_toggle_row(theme_sec, "SETTINGS_WARM_NIGHT", "SETTINGS_WARM_NIGHT_DESC", "warm_night", _on_warm_night_toggled)
	bedtime_toggle = _make_toggle_row(theme_sec, "SETTINGS_BEDTIME_REMINDER", "SETTINGS_BEDTIME_DESC", "bedtime_reminder", _on_bedtime_toggled)

	bedtime_hour_row = HBoxContainer.new()
	bedtime_hour_row.name = "BedtimeHourRow"
	bedtime_hour_row.alignment = BoxContainer.ALIGNMENT_CENTER
	bedtime_hour_row.add_theme_constant_override("separation", 14)
	theme_sec.add_child(bedtime_hour_row)

	bedtime_minus_button = Button.new()
	bedtime_minus_button.name = "BedtimeMinus"
	bedtime_minus_button.text = "−"
	bedtime_minus_button.custom_minimum_size = Vector2(60.0, 60.0)
	bedtime_minus_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bedtime_minus_button.add_theme_font_size_override("font_size", 28)
	bedtime_minus_button.pressed.connect(_on_bedtime_hour_step.bind(-1))
	bedtime_hour_row.add_child(bedtime_minus_button)

	bedtime_hour_label = _make_label("BedtimeHourLabel", 24, HORIZONTAL_ALIGNMENT_CENTER)
	bedtime_hour_label.custom_minimum_size = Vector2(120.0, 0.0)
	bedtime_hour_row.add_child(bedtime_hour_label)

	bedtime_plus_button = Button.new()
	bedtime_plus_button.name = "BedtimePlus"
	bedtime_plus_button.text = "+"
	bedtime_plus_button.custom_minimum_size = Vector2(60.0, 60.0)
	bedtime_plus_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bedtime_plus_button.add_theme_font_size_override("font_size", 28)
	bedtime_plus_button.pressed.connect(_on_bedtime_hour_step.bind(1))
	bedtime_hour_row.add_child(bedtime_plus_button)

	bedtime_preview_label = _make_label("BedtimePreview", 19, HORIZONTAL_ALIGNMENT_CENTER)
	bedtime_preview_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_row_subs.append(bedtime_preview_label)
	theme_sec.add_child(bedtime_preview_label)

	# 4) Accessibility section (GDD §20)
	var acc_sec: VBoxContainer = _make_section(body, "SETTINGS_SEC_ACCESSIBILITY")
	large_text_toggle = _make_toggle_row(acc_sec, "ACC_LARGE_TEXT", "ACC_LARGE_TEXT_DESC", "large_text", _on_large_text_toggled)
	high_contrast_toggle = _make_toggle_row(acc_sec, "ACC_HIGH_CONTRAST", "ACC_HIGH_CONTRAST_DESC", "high_contrast_grid", _on_high_contrast_toggled)
	reduce_motion_toggle = _make_toggle_row(acc_sec, "REDUCE_MOTION", "ACC_REDUCE_MOTION_DESC", "reduce_motion", _on_reduce_motion_toggled)
	left_handed_toggle = _make_toggle_row(acc_sec, "LEFT_HANDED", "ACC_LEFT_HANDED_DESC", "left_handed", _on_left_handed_toggled)
	dyslexia_toggle = _make_toggle_row(acc_sec, "ACC_DYSLEXIA_FONT", "ACC_DYSLEXIA_FONT_DESC", "dyslexia_font", _on_dyslexia_toggled)
	screen_reader_toggle = _make_toggle_row(acc_sec, "ACC_SCREEN_READER", "ACC_SCREEN_READER_DESC", "screen_reader", _on_screen_reader_toggled)

	# 4b) Controls section (Day 24: Magnifier)
	var ctrl_sec: VBoxContainer = _make_section(body, "SETTINGS_SEC_CONTROLS")

	var mag_lbl: Label = _make_label("MagnifierLabel", 22, HORIZONTAL_ALIGNMENT_LEFT)
	_row_titles.append(mag_lbl)
	_row_title_keys[mag_lbl] = "CTRL_MAGNIFIER"
	ctrl_sec.add_child(mag_lbl)

	var mag_desc: Label = _make_label("MagnifierDesc", 18, HORIZONTAL_ALIGNMENT_LEFT)
	mag_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_row_subs.append(mag_desc)
	_row_sub_keys[mag_desc] = "CTRL_MAGNIFIER_DESC"
	ctrl_sec.add_child(mag_desc)

	var mag_row: HBoxContainer = HBoxContainer.new()
	mag_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mag_row.add_theme_constant_override("separation", 10)
	ctrl_sec.add_child(mag_row)
	magnifier_buttons.clear()
	for m_idx: int in range(3):
		var mb: Button = Button.new()
		mb.name = "MagnifierMode_%d" % m_idx
		mb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mb.custom_minimum_size = Vector2(0.0, 56.0)
		mb.add_theme_font_size_override("font_size", 20)
		mb.pressed.connect(_on_magnifier_mode_pressed.bind(m_idx))
		mag_row.add_child(mb)
		magnifier_buttons.append(mb)

	# 5) Puzzle Assists section (GDD §15.3)
	var assist_sec: VBoxContainer = _make_section(body, "SETTINGS_SEC_ASSISTS")
	assist_note_label = _make_label("AssistNote", 19, HORIZONTAL_ALIGNMENT_LEFT)
	assist_note_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_row_subs.append(assist_note_label)
	_row_sub_keys[assist_note_label] = "SETTINGS_ASSISTS_NOTE"
	assist_sec.add_child(assist_note_label)

	show_mistakes_toggle = _make_toggle_row(assist_sec, "HELP_SHOW_MISTAKES", "HELP_SHOW_MISTAKES_DESC", "show_mistakes", _on_show_mistakes_toggled)
	sure_glow_toggle = _make_toggle_row(assist_sec, "HELP_SURE_GLOW", "HELP_SURE_GLOW_DESC", "sure_glow", _on_sure_glow_toggled)

	# Footer: Reset to defaults + Version line
	reset_button = Button.new()
	reset_button.name = "ResetDefaultsButton"
	reset_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	reset_button.custom_minimum_size = Vector2(0.0, 68.0)
	reset_button.add_theme_font_size_override("font_size", 22)
	reset_button.pressed.connect(_on_reset_pressed)
	body.add_child(reset_button)

	version_label = _make_label("VersionLabel", 18, HORIZONTAL_ALIGNMENT_CENTER)
	_row_subs.append(version_label)
	body.add_child(version_label)
	if scroll is TouchScrollScript:
		(scroll as TouchScrollScript).fix_child_filters()


func _make_section(parent: VBoxContainer, title_key: String) -> VBoxContainer:
	var panel: PanelContainer = PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(panel)
	_section_panels.append(panel)

	var box: VBoxContainer = VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 12)
	panel.add_child(box)

	var hdr: HBoxContainer = HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 10)
	box.add_child(hdr)

	var icon_name: String = _section_icon_name(title_key)
	var itex: Texture2D = ArtAssetsScript.icon(icon_name)
	if itex != null:
		var irect: TextureRect = ArtAssetsScript.make_icon_rect(itex, Vector2(30.0, 30.0))
		irect.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		hdr.add_child(irect)

	var lbl: Label = _make_label("Sec_" + title_key, 25, HORIZONTAL_ALIGNMENT_LEFT)
	hdr.add_child(lbl)
	_section_titles.append(lbl)
	_section_title_keys[lbl] = title_key
	return box


func _section_icon_name(title_key: String) -> String:
	match title_key:
		"LANGUAGE":
			return "sec_language"
		"SETTINGS_SEC_AUDIO":
			return "sec_audio"
		"SETTINGS_SEC_THEME":
			return "sec_theme"
		"SETTINGS_SEC_ACCESSIBILITY":
			return "sec_accessibility"
		"SETTINGS_SEC_CONTROLS":
			return "sec_controls"
		"SETTINGS_SEC_ASSISTS":
			return "sec_assists"
		_:
			return "settings"


func _make_slider_row(parent: VBoxContainer, title_key: String, slider_name: String, cb: Callable) -> Dictionary:
	var wrap: VBoxContainer = VBoxContainer.new()
	wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	wrap.add_theme_constant_override("separation", 6)
	parent.add_child(wrap)

	var hdr: HBoxContainer = HBoxContainer.new()
	hdr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	wrap.add_child(hdr)

	var title: Label = _make_label(slider_name + "Label", 22, HORIZONTAL_ALIGNMENT_LEFT)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_row_titles.append(title)
	_row_title_keys[title] = title_key
	hdr.add_child(title)

	var val: Label = _make_label(slider_name + "Val", 21, HORIZONTAL_ALIGNMENT_RIGHT)
	val.custom_minimum_size = Vector2(72.0, 0.0)
	_row_subs.append(val)
	hdr.add_child(val)

	var slider: HSlider = HSlider.new()
	slider.name = slider_name
	slider.min_value = 0.0
	slider.max_value = 1.0
	slider.step = 0.05
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.custom_minimum_size = Vector2(0.0, 42.0)
	var grab_tex: Texture2D = ArtAssetsScript.kit("slider_grabber_paw" if slider_name == "SfxSlider" else "slider_grabber_fish")
	if grab_tex != null:
		var scaled_grab: ImageTexture = _scaled_grabber(grab_tex, 32)
		if scaled_grab != null:
			slider.add_theme_icon_override("grabber", scaled_grab)
			slider.add_theme_icon_override("grabber_highlight", scaled_grab)
			slider.add_theme_icon_override("grabber_disabled", scaled_grab)
	slider.value_changed.connect(cb)
	wrap.add_child(slider)
	return {"slider": slider, "value": val}


static func _scaled_grabber(tex: Texture2D, target_px: int) -> ImageTexture:
	if tex == null:
		return null
	var img: Image = tex.get_image()
	if img == null or img.is_empty():
		return null
	var w: int = img.get_width()
	var h: int = img.get_height()
	if w <= 0 or h <= 0:
		return null
	var sc: float = float(target_px) / float(maxi(w, h))
	img.resize(maxi(1, roundi(float(w) * sc)), maxi(1, roundi(float(h) * sc)), Image.INTERPOLATE_LANCZOS)
	return ImageTexture.create_from_image(img)


func _make_toggle_row(
	parent: VBoxContainer,
	title_key: String,
	desc_key: String,
	setting_key: String,
	cb: Callable
) -> Button:
	var row: HBoxContainer = HBoxContainer.new()
	row.name = "Row_" + setting_key
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 12)
	parent.add_child(row)

	var txt_col: VBoxContainer = VBoxContainer.new()
	txt_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	txt_col.add_theme_constant_override("separation", 2)
	row.add_child(txt_col)

	var title: Label = _make_label("Lbl_" + setting_key, 22, HORIZONTAL_ALIGNMENT_LEFT)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_row_titles.append(title)
	_row_title_keys[title] = title_key
	txt_col.add_child(title)

	if not desc_key.is_empty():
		var desc: Label = _make_label("Desc_" + setting_key, 18, HORIZONTAL_ALIGNMENT_LEFT)
		desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_row_subs.append(desc)
		_row_sub_keys[desc] = desc_key
		txt_col.add_child(desc)

	var btn: Button = Button.new()
	btn.name = "Toggle_" + setting_key
	btn.custom_minimum_size = Vector2(TOGGLE_WIDTH, TOGGLE_HEIGHT)
	btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	btn.add_theme_font_size_override("font_size", 21)
	btn.pressed.connect(cb)
	var sw_art: TextureRect = TextureRect.new()
	sw_art.name = "PawSwitchArt"
	sw_art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	sw_art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	sw_art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	sw_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(sw_art)
	row.add_child(btn)
	_toggle_buttons[setting_key] = btn
	_toggle_art[setting_key] = sw_art
	return btn


func _make_label(node_name: String, font_size: int, align: HorizontalAlignment) -> Label:
	var lbl: Label = Label.new()
	lbl.name = node_name
	lbl.horizontal_alignment = align
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", font_size)
	return lbl


# --- Sync & Text Refresh -------------------------------------------------------------------------

func _sync_values() -> void:
	music_slider.value = AppSettingsScript.music_volume()
	sfx_slider.value = AppSettingsScript.sfx_volume()
	ambient_slider.value = AppSettingsScript.ambient_volume()
	music_value_label.text = "%d%%" % int(roundf(music_slider.value * 100.0))
	sfx_value_label.text = "%d%%" % int(roundf(sfx_slider.value * 100.0))
	ambient_value_label.text = "%d%%" % int(roundf(ambient_slider.value * 100.0))

	var rem_on: bool = AppSettingsScript.is_bedtime_reminder()
	bedtime_hour_row.visible = rem_on
	bedtime_preview_label.visible = rem_on
	var hr: int = AppSettingsScript.bedtime_hour()
	bedtime_hour_label.text = "%02d:00" % hr
	bedtime_minus_button.disabled = hr <= AppSettingsScript.MIN_BEDTIME_HOUR
	bedtime_plus_button.disabled = hr >= AppSettingsScript.MAX_BEDTIME_HOUR


func _refresh_texts() -> void:
	back_button.text = tr("CLOSE") if modal_mode else tr("BACK")
	title_label.text = tr("SETTINGS")
	for lbl_v: Variant in _section_title_keys.keys():
		var lbl: Label = lbl_v as Label
		if lbl != null:
			lbl.text = tr(str(_section_title_keys[lbl]))
	for lbl_v: Variant in _row_title_keys.keys():
		var lbl: Label = lbl_v as Label
		if lbl != null:
			lbl.text = tr(str(_row_title_keys[lbl]))
	for lbl_v: Variant in _row_sub_keys.keys():
		var lbl: Label = lbl_v as Label
		if lbl != null:
			lbl.text = tr(str(_row_sub_keys[lbl]))

	var night_keys: Array[String] = ["NIGHT_AUTO", "NIGHT_ON", "NIGHT_OFF"]
	for i: int in range(mini(night_buttons.size(), night_keys.size())):
		night_buttons[i].text = tr(night_keys[i])
		AppSettingsScript.set_accessible_label(night_buttons[i], tr("NIGHT_THEME") + ": " + night_buttons[i].text)

	var mag_keys: Array[String] = ["NIGHT_AUTO", "CTRL_MAGNIFIER_ALWAYS", "NIGHT_OFF"]
	for i: int in range(mini(magnifier_buttons.size(), mag_keys.size())):
		magnifier_buttons[i].text = tr(mag_keys[i])
		AppSettingsScript.set_accessible_label(magnifier_buttons[i], tr("CTRL_MAGNIFIER") + ": " + magnifier_buttons[i].text)

	bedtime_preview_label.text = tr("SETTINGS_BEDTIME_QUOTE")
	reset_button.text = tr("SETTINGS_RESET")
	version_label.text = "%s · v1.0" % tr("TITLE")

	_refresh_toggle_labels()
	AppSettingsScript.set_accessible_label(back_button, back_button.text)
	AppSettingsScript.set_accessible_label(lang_tr_button, "Türkçe")
	AppSettingsScript.set_accessible_label(lang_en_button, "English")
	AppSettingsScript.set_accessible_label(music_slider, tr("MUSIC"))
	AppSettingsScript.set_accessible_label(sfx_slider, tr("SFX"))
	AppSettingsScript.set_accessible_label(ambient_slider, tr("AMBIENT"))
	AppSettingsScript.set_accessible_label(reset_button, reset_button.text)


func _refresh_toggle_labels() -> void:
	var on_text: String = tr("NIGHT_ON")
	var off_text: String = tr("NIGHT_OFF")
	var states: Dictionary = _toggle_states()
	for key_v: Variant in _toggle_buttons.keys():
		var key: String = str(key_v)
		var btn: Button = _toggle_buttons[key] as Button
		if btn == null:
			continue
		var is_on: bool = bool(states.get(key, false))
		btn.text = on_text if is_on else off_text
		if _toggle_art.has(key):
			var art: TextureRect = _toggle_art[key] as TextureRect
			if art != null:
				art.texture = ArtAssetsScript.kit("toggle_on" if is_on else "toggle_off")
		AppSettingsScript.set_accessible_label(btn, key + ": " + btn.text)


func _toggle_states() -> Dictionary:
	return {
		"haptics": AppSettingsScript.is_haptics(),
		"warm_night": AppSettingsScript.is_warm_night(),
		"bedtime_reminder": AppSettingsScript.is_bedtime_reminder(),
		"large_text": AppSettingsScript.is_large_text(),
		"high_contrast_grid": AppSettingsScript.is_high_contrast_grid(),
		"reduce_motion": AppSettingsScript.is_reduce_motion(),
		"left_handed": AppSettingsScript.is_left_handed(),
		"dyslexia_font": AppSettingsScript.is_dyslexia_font(),
		"screen_reader": AppSettingsScript.is_screen_reader(),
		"show_mistakes": AppSettingsScript.is_show_mistakes(),
		"sure_glow": AppSettingsScript.is_sure_glow(),
	}


# --- Palette styling -----------------------------------------------------------------------------

func _apply_palette() -> void:
	var pal: Node = _get_autoload("Palette")
	var is_night: bool = bool(pal.call("is_night")) if pal != null and pal.has_method("is_night") else false
	var bg: Color = pal.call("color", "bg") as Color if pal != null and pal.has_method("color") else Color("#FFF6EC")
	var text_col: Color = pal.call("color", "text") as Color if pal != null and pal.has_method("color") else Color("#4A3B32")
	var pos: Color = pal.call("color", "positive") as Color if pal != null and pal.has_method("color") else Color("#7BC47F")
	var sky: Color = pal.call("blanket_color", 3) as Color if pal != null and pal.has_method("blanket_color") else Color("#A0D2EB")
	var lav: Color = pal.call("blanket_color", 2) as Color if pal != null and pal.has_method("blanket_color") else Color("#CDB4F6")

	var sub_col: Color = Color(text_col.r, text_col.g, text_col.b, 0.72)
	var card_fill: Color = Color("#3C335C") if is_night else Color("#FFF9EE")
	var card_border: Color = ArtAssetsScript.outline_color(is_night, false)
	var idle_fill: Color = Color("#463C6A") if is_night else Color("#FFF3E0")
	var shadow: Color = Color(0.06, 0.04, 0.14, 0.34) if is_night else Color(0.29, 0.23, 0.20, 0.18)
	var active_text: Color = Color("#2C241E")

	_background.color = bg
	title_label.add_theme_color_override("font_color", text_col)
	bedtime_hour_label.add_theme_color_override("font_color", text_col)

	for lbl: Label in _section_titles:
		lbl.add_theme_color_override("font_color", text_col)
	for lbl: Label in _row_titles:
		lbl.add_theme_color_override("font_color", text_col)
	for lbl: Label in _row_subs:
		lbl.add_theme_color_override("font_color", sub_col)

	for panel: PanelContainer in _section_panels:
		ArtAssetsScript.style_card_panel(panel, is_night, card_fill, 20.0, 16.0, CORNER_RADIUS)

	ArtAssetsScript.style_secondary_button(back_button, is_night, Color(0, 0, 0, 0), 18.0, 14.0, PILL_RADIUS)
	ArtAssetsScript.style_circle_button(bedtime_minus_button, is_night)
	ArtAssetsScript.style_circle_button(bedtime_plus_button, is_night)
	ArtAssetsScript.style_secondary_button(reset_button, is_night, Color(0, 0, 0, 0), 18.0, 14.0, PILL_RADIUS)

	# Language buttons
	var active_lang: String = AppSettingsScript.active_language()
	var sel_peach: Color = Color("#D68E6F") if is_night else Color("#F5A582")
	_style_button(
		lang_tr_button,
		sel_peach if active_lang == "tr" else idle_fill,
		card_border,
		active_text if active_lang == "tr" else text_col,
		shadow,
		PILL_RADIUS
	)
	_style_button(
		lang_en_button,
		sel_peach if active_lang == "en" else idle_fill,
		card_border,
		active_text if active_lang == "en" else text_col,
		shadow,
		PILL_RADIUS
	)

	# Night Mode 3-way buttons
	var cur_nm: int = AppSettingsScript.night_mode()
	for i: int in range(night_buttons.size()):
		var sel: bool = i == cur_nm
		_style_button(
			night_buttons[i],
			lav if sel else idle_fill,
			card_border,
			active_text if sel else text_col,
			shadow,
			18
		)

	# Magnifier Mode 3-way buttons
	var cur_mag: int = AppSettingsScript.magnifier_mode()
	for i: int in range(magnifier_buttons.size()):
		var sel: bool = i == cur_mag
		_style_button(
			magnifier_buttons[i],
			sky if sel else idle_fill,
			card_border,
			active_text if sel else text_col,
			shadow,
			18
		)

	# Boolean paw-print toggle switches (keep btn.text intact for tests/a11y, render hand-drawn art)
	var states: Dictionary = _toggle_states()
	for key_v: Variant in _toggle_buttons.keys():
		var key: String = str(key_v)
		var btn: Button = _toggle_buttons[key] as Button
		if btn == null:
			continue
		var is_on: bool = bool(states.get(key, false))
		var art: TextureRect = _toggle_art.get(key, null) as TextureRect
		var sw_tex: Texture2D = ArtAssetsScript.kit("toggle_on" if is_on else "toggle_off")
		if art != null and sw_tex != null:
			art.texture = sw_tex
			art.modulate = Color(0.92, 0.90, 0.98, 1.0) if is_night else Color.WHITE
			var empty: StyleBoxEmpty = StyleBoxEmpty.new()
			btn.add_theme_stylebox_override("normal", empty)
			btn.add_theme_stylebox_override("hover", empty)
			btn.add_theme_stylebox_override("pressed", empty)
			btn.add_theme_stylebox_override("hover_pressed", empty)
			btn.add_theme_stylebox_override("disabled", empty)
			btn.add_theme_stylebox_override("focus", empty)
			var clear_col: Color = Color(0.0, 0.0, 0.0, 0.0)
			btn.add_theme_color_override("font_color", clear_col)
			btn.add_theme_color_override("font_hover_color", clear_col)
			btn.add_theme_color_override("font_pressed_color", clear_col)
			btn.add_theme_color_override("font_hover_pressed_color", clear_col)
			btn.add_theme_color_override("font_focus_color", clear_col)
			btn.add_theme_color_override("font_disabled_color", clear_col)
		else:
			_style_button(
				btn,
				pos if is_on else idle_fill,
				card_border,
				active_text if is_on else text_col,
				shadow,
				18
			)

	# Sliders
	for s: HSlider in [music_slider, sfx_slider, ambient_slider]:
		_style_slider(s, Color("#31294E") if is_night else Color("#FFF3E0"), pos, card_border)


func _style_slider(slider: HSlider, track_col: Color, fill_col: Color, border_col: Color) -> void:
	var track: StyleBoxFlat = _make_box(track_col, 10, border_col, 2, Color(0, 0, 0, 0), 0, Vector2.ZERO)
	track.content_margin_top = 8.0
	track.content_margin_bottom = 8.0
	var fill: StyleBoxFlat = _make_box(fill_col, 10, border_col, 2, Color(0, 0, 0, 0), 0, Vector2.ZERO)
	fill.content_margin_top = 8.0
	fill.content_margin_bottom = 8.0
	slider.add_theme_stylebox_override("slider", track)
	slider.add_theme_stylebox_override("grabber_area", fill)
	slider.add_theme_stylebox_override("grabber_area_highlight", fill)


func _style_button(btn: Button, fill: Color, border: Color, label_col: Color, shadow: Color, radius: int) -> void:
	var n: StyleBoxFlat = _make_box(fill, radius, border, 3, shadow, 5, Vector2(0.0, 3.0))
	n.content_margin_left = 14.0
	n.content_margin_right = 14.0
	n.content_margin_top = 10.0
	n.content_margin_bottom = 10.0
	var h: StyleBoxFlat = n.duplicate() as StyleBoxFlat
	h.bg_color = fill.lightened(0.04)
	var p: StyleBoxFlat = n.duplicate() as StyleBoxFlat
	p.bg_color = fill.darkened(0.07)
	p.shadow_size = 2
	var d: StyleBoxFlat = n.duplicate() as StyleBoxFlat
	d.bg_color = Color(fill.r, fill.g, fill.b, 0.55)
	d.shadow_size = 0
	btn.add_theme_stylebox_override("normal", n)
	btn.add_theme_stylebox_override("hover", h)
	btn.add_theme_stylebox_override("pressed", p)
	btn.add_theme_stylebox_override("hover_pressed", p)
	btn.add_theme_stylebox_override("disabled", d)
	btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	btn.add_theme_color_override("font_color", label_col)
	btn.add_theme_color_override("font_hover_color", label_col)
	btn.add_theme_color_override("font_pressed_color", label_col.darkened(0.1))
	btn.add_theme_color_override("font_focus_color", label_col)
	btn.add_theme_color_override("font_disabled_color", Color(label_col.r, label_col.g, label_col.b, 0.45))


func _make_box(
	fill: Color,
	radius: int,
	border: Color,
	border_w: int,
	shadow: Color,
	shadow_sz: int,
	shadow_off: Vector2
) -> StyleBoxFlat:
	var b: StyleBoxFlat = StyleBoxFlat.new()
	b.bg_color = fill
	b.corner_radius_top_left = radius
	b.corner_radius_top_right = radius
	b.corner_radius_bottom_right = radius
	b.corner_radius_bottom_left = radius
	b.corner_detail = CORNER_DETAIL
	b.border_width_left = border_w
	b.border_width_top = border_w
	b.border_width_right = border_w
	b.border_width_bottom = border_w
	b.border_color = border
	b.shadow_color = shadow
	b.shadow_size = shadow_sz
	b.shadow_offset = shadow_off
	b.anti_aliasing = true
	return b


# --- Handlers ------------------------------------------------------------------------------------

func _on_back_pressed() -> void:
	_play_sfx(&"ui_tap")
	if modal_mode:
		close()
	else:
		var sm: Node = _get_autoload("SaveManager")
		if sm != null and sm.has_method("flush"):
			sm.call("flush")
		var router: Node = _get_autoload("Router")
		if router != null and router.has_method("go_to"):
			router.call("go_to", "main_menu")


func _on_language_pressed(lang: String) -> void:
	_play_sfx(&"ui_tap")
	AppSettingsScript.set_language(lang)
	refresh()


func _on_music_changed(val: float) -> void:
	if _syncing_ui:
		return
	music_value_label.text = "%d%%" % int(roundf(val * 100.0))
	AppSettingsScript.set_music(val)


func _on_sfx_changed(val: float) -> void:
	if _syncing_ui:
		return
	sfx_value_label.text = "%d%%" % int(roundf(val * 100.0))
	AppSettingsScript.set_sfx(val)


func _on_sfx_drag_ended(_changed: bool) -> void:
	if not _syncing_ui:
		_play_sfx(&"ui_tap")


func _on_ambient_changed(val: float) -> void:
	if _syncing_ui:
		return
	ambient_value_label.text = "%d%%" % int(roundf(val * 100.0))
	AppSettingsScript.set_ambient(val)


func _on_haptics_toggled() -> void:
	_play_sfx(&"ui_tap")
	var next_on: bool = not AppSettingsScript.is_haptics()
	AppSettingsScript.set_haptics(next_on)
	if next_on:
		HapticsScript.tick()
	refresh()


func _on_night_mode_pressed(mode_idx: int) -> void:
	_play_sfx(&"ui_tap")
	AppSettingsScript.set_night_mode(mode_idx)
	refresh()


func _on_warm_night_toggled() -> void:
	_play_sfx(&"ui_tap")
	AppSettingsScript.set_warm_night(not AppSettingsScript.is_warm_night())
	refresh()


func _on_bedtime_toggled() -> void:
	_play_sfx(&"ui_tap")
	AppSettingsScript.set_bedtime_reminder(not AppSettingsScript.is_bedtime_reminder())
	refresh()


func _on_bedtime_hour_step(delta: int) -> void:
	_play_sfx(&"ui_tap")
	AppSettingsScript.set_bedtime_hour(AppSettingsScript.bedtime_hour() + delta)
	refresh()


func _on_large_text_toggled() -> void:
	_play_sfx(&"ui_tap")
	AppSettingsScript.set_large_text(not AppSettingsScript.is_large_text())
	refresh()


func _on_high_contrast_toggled() -> void:
	_play_sfx(&"ui_tap")
	AppSettingsScript.set_high_contrast_grid(not AppSettingsScript.is_high_contrast_grid())
	refresh()


func _on_reduce_motion_toggled() -> void:
	_play_sfx(&"ui_tap")
	AppSettingsScript.set_reduce_motion(not AppSettingsScript.is_reduce_motion())
	refresh()


func _on_left_handed_toggled() -> void:
	_play_sfx(&"ui_tap")
	AppSettingsScript.set_left_handed(not AppSettingsScript.is_left_handed())
	refresh()


func _on_dyslexia_toggled() -> void:
	_play_sfx(&"ui_tap")
	AppSettingsScript.set_dyslexia_font(not AppSettingsScript.is_dyslexia_font())
	refresh()


func _on_screen_reader_toggled() -> void:
	_play_sfx(&"ui_tap")
	var next_on: bool = not AppSettingsScript.is_screen_reader()
	AppSettingsScript.set_screen_reader(next_on)
	if next_on:
		AppSettingsScript.speak(tr("ACC_SCREEN_READER"))
	refresh()


func _on_show_mistakes_toggled() -> void:
	_play_sfx(&"ui_tap")
	AppSettingsScript.set_show_mistakes(not AppSettingsScript.is_show_mistakes())
	refresh()


func _on_magnifier_mode_pressed(mode_idx: int) -> void:
	_play_sfx(&"ui_tap")
	AppSettingsScript.set_magnifier_mode(mode_idx)
	refresh()


func _on_sure_glow_toggled() -> void:
	_play_sfx(&"ui_tap")
	AppSettingsScript.set_sure_glow(not AppSettingsScript.is_sure_glow())
	refresh()


func _on_reset_pressed() -> void:
	_play_sfx(&"ui_tap")
	AppSettingsScript.reset_to_defaults()
	refresh()


func _on_theme_changed(_is_night: bool) -> void:
	if is_node_ready():
		_apply_palette()


func _connect_signals() -> void:
	var pal: Node = _get_autoload("Palette")
	if pal != null and pal.has_signal("theme_changed"):
		if not pal.is_connected("theme_changed", _on_theme_changed):
			pal.connect("theme_changed", _on_theme_changed)


func _disconnect_signals() -> void:
	var pal: Node = _get_autoload("Palette")
	if pal != null and pal.has_signal("theme_changed"):
		if pal.is_connected("theme_changed", _on_theme_changed):
			pal.disconnect("theme_changed", _on_theme_changed)


func _kill_fade() -> void:
	if _fade_tween != null and _fade_tween.is_valid():
		_fade_tween.kill()
	_fade_tween = null


func _play_sfx(id: StringName) -> void:
	var audio: Node = _get_autoload("Audio")
	if audio != null and audio.has_method("play_sfx"):
		audio.call("play_sfx", id)


func _get_autoload(node_name: String) -> Node:
	if is_inside_tree():
		return get_node_or_null("/root/" + node_name)
	var parent_node: Node = get_parent()
	if parent_node != null:
		return parent_node.get_node_or_null(node_name)
	return null
