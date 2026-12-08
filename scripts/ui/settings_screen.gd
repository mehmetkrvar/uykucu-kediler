class_name SettingsScreen
extends Control

## Day 23 / Stage 1 Redesign (design 15.3, 19.1, 20, 21): Settings & Accessibility screen.
## Works both as a standalone routed scene (modal_mode = false, scenes/settings.tscn)
## and as a live modal overlay inside MainMenu and GameScreen (modal_mode = true).
## Built on UiTokens, UiTheme, UiIconView, and CozySwitch with code-drawn HSlider knobs,
## section header icons, press feel, and DANGER_GHOST reset styling.

const SafeAreaContainerScript = preload("res://scripts/ui/safe_area_container.gd")
const TouchScrollScript = preload("res://scripts/ui/touch_scroll.gd")
const AppSettingsScript = preload("res://scripts/core/app_settings.gd")
const HapticsScript = preload("res://scripts/core/haptics.gd")
const THEME_PATH: String = "res://ui/theme/main_theme.tres"

signal closed

const TOP_BUTTON_WIDTH: float = 148.0
const TOGGLE_WIDTH: float = 172.0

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
var _section_icons: Array[_SectionIcon] = []
var _row_titles: Array[Label] = []
var _row_subs: Array[Label] = []
var _toggle_buttons: Dictionary = {}       # setting_key -> CozySwitch (Button)
var _section_title_keys: Dictionary = {}   # Label -> key
var _row_title_keys: Dictionary = {}       # Label -> key
var _row_sub_keys: Dictionary = {}         # Label -> key

var _open: bool = false
var _syncing_ui: bool = false
var _fade_tween: Tween = null
var _stagger_tweens: Array[Tween] = []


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
		_stagger_sections()


func _exit_tree() -> void:
	_kill_fade()
	_kill_stagger()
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


## Returns true while the settings screen (standalone or modal) is open.
func is_open() -> bool:
	return _open


## Opens the settings modal overlay with a soft fade and section card stagger.
func open() -> void:
	_open = true
	visible = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	if scroll != null:
		scroll.scroll_vertical = 0
	refresh()
	_kill_fade()
	if not UiTokens.motion_enabled() or not is_inside_tree():
		modulate.a = 1.0
	else:
		modulate.a = 0.0
		_fade_tween = create_tween()
		_fade_tween.tween_property(self, "modulate:a", 1.0, UiTokens.DUR_FADE).set_trans(Tween.TRANS_SINE)
	_stagger_sections()


## Closes the settings modal synchronously, flushes settings, and emits closed.
func close() -> void:
	if not _open:
		return
	_open = false
	_kill_fade()
	_kill_stagger()
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sm: Node = _get_autoload("SaveManager")
	if sm != null and sm.has_method("flush"):
		sm.call("flush")
	closed.emit()


## Syncs control values, localized texts, design-system palette, and accessibility settings.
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
	back_button.custom_minimum_size = Vector2(TOP_BUTTON_WIDTH, float(UiTokens.BTN_H))
	back_button.pressed.connect(_on_back_pressed)
	top_bar.add_child(back_button)

	var right_spacer: Control = Control.new()
	right_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_bar.add_child(right_spacer)

	# Title on its own row under the top bar, like the other screens.
	title_label = _new_label("TitleLabel", HORIZONTAL_ALIGNMENT_CENTER)
	title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root_box.add_child(title_label)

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
	body.add_theme_constant_override("separation", UiTokens.SP_MD)
	margin.add_child(body)

	# 1) Language section (instant live TR / EN switch)
	var lang_sec: VBoxContainer = _make_section(body, "LANGUAGE", "sec_language", &"globe", "info")
	var lang_row: HBoxContainer = HBoxContainer.new()
	lang_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lang_row.add_theme_constant_override("separation", 12)
	lang_sec.add_child(lang_row)

	lang_tr_button = Button.new()
	lang_tr_button.name = "LangTR"
	lang_tr_button.text = "Türkçe"
	lang_tr_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lang_tr_button.custom_minimum_size = Vector2(0.0, float(UiTokens.CHIP_H))
	lang_tr_button.pressed.connect(_on_language_pressed.bind("tr"))
	lang_row.add_child(lang_tr_button)

	lang_en_button = Button.new()
	lang_en_button.name = "LangEN"
	lang_en_button.text = "English"
	lang_en_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lang_en_button.custom_minimum_size = Vector2(0.0, float(UiTokens.CHIP_H))
	lang_en_button.pressed.connect(_on_language_pressed.bind("en"))
	lang_row.add_child(lang_en_button)

	# 2) Sound & Haptics section
	var audio_sec: VBoxContainer = _make_section(body, "SETTINGS_SEC_AUDIO", "sec_audio", &"speaker", "accent")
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
	var theme_sec: VBoxContainer = _make_section(body, "SETTINGS_SEC_THEME", "sec_theme", &"moon_star", "pajama")
	var night_lbl: Label = _new_label("NightModeLabel", HORIZONTAL_ALIGNMENT_LEFT)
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
		nb.custom_minimum_size = Vector2(0.0, float(UiTokens.CHIP_H))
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
	bedtime_minus_button.custom_minimum_size = Vector2(76.0, float(UiTokens.CHIP_H))
	bedtime_minus_button.pressed.connect(_on_bedtime_hour_step.bind(-1))
	bedtime_hour_row.add_child(bedtime_minus_button)

	bedtime_hour_label = _new_label("BedtimeHourLabel", HORIZONTAL_ALIGNMENT_CENTER)
	bedtime_hour_label.custom_minimum_size = Vector2(120.0, 0.0)
	bedtime_hour_row.add_child(bedtime_hour_label)

	bedtime_plus_button = Button.new()
	bedtime_plus_button.name = "BedtimePlus"
	bedtime_plus_button.text = "+"
	bedtime_plus_button.custom_minimum_size = Vector2(76.0, float(UiTokens.CHIP_H))
	bedtime_plus_button.pressed.connect(_on_bedtime_hour_step.bind(1))
	bedtime_hour_row.add_child(bedtime_plus_button)

	bedtime_preview_label = _new_label("BedtimePreview", HORIZONTAL_ALIGNMENT_CENTER)
	bedtime_preview_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_row_subs.append(bedtime_preview_label)
	theme_sec.add_child(bedtime_preview_label)

	# 4) Accessibility section (GDD §20)
	var acc_sec: VBoxContainer = _make_section(body, "SETTINGS_SEC_ACCESSIBILITY", "sec_accessibility", &"eye", "positive")
	large_text_toggle = _make_toggle_row(acc_sec, "ACC_LARGE_TEXT", "ACC_LARGE_TEXT_DESC", "large_text", _on_large_text_toggled)
	high_contrast_toggle = _make_toggle_row(acc_sec, "ACC_HIGH_CONTRAST", "ACC_HIGH_CONTRAST_DESC", "high_contrast_grid", _on_high_contrast_toggled)
	reduce_motion_toggle = _make_toggle_row(acc_sec, "REDUCE_MOTION", "ACC_REDUCE_MOTION_DESC", "reduce_motion", _on_reduce_motion_toggled)
	left_handed_toggle = _make_toggle_row(acc_sec, "LEFT_HANDED", "ACC_LEFT_HANDED_DESC", "left_handed", _on_left_handed_toggled)
	dyslexia_toggle = _make_toggle_row(acc_sec, "ACC_DYSLEXIA_FONT", "ACC_DYSLEXIA_FONT_DESC", "dyslexia_font", _on_dyslexia_toggled)
	screen_reader_toggle = _make_toggle_row(acc_sec, "ACC_SCREEN_READER", "ACC_SCREEN_READER_DESC", "screen_reader", _on_screen_reader_toggled)

	# 4b) Controls section (Day 24: Magnifier only)
	var ctrl_sec: VBoxContainer = _make_section(body, "SETTINGS_SEC_CONTROLS", "sec_controls", &"loupe", "info")

	var mag_lbl: Label = _new_label("MagnifierLabel", HORIZONTAL_ALIGNMENT_LEFT)
	_row_titles.append(mag_lbl)
	_row_title_keys[mag_lbl] = "CTRL_MAGNIFIER"
	ctrl_sec.add_child(mag_lbl)

	var mag_desc: Label = _new_label("MagnifierDesc", HORIZONTAL_ALIGNMENT_LEFT)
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
		mb.custom_minimum_size = Vector2(0.0, float(UiTokens.CHIP_H))
		mb.pressed.connect(_on_magnifier_mode_pressed.bind(m_idx))
		mag_row.add_child(mb)
		magnifier_buttons.append(mb)

	# 5) Puzzle Assists section (GDD §15.3)
	var assist_sec: VBoxContainer = _make_section(body, "SETTINGS_SEC_ASSISTS", "sec_assists", &"bulb", "accent")
	assist_note_label = _new_label("AssistNote", HORIZONTAL_ALIGNMENT_LEFT)
	assist_note_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_row_subs.append(assist_note_label)
	_row_sub_keys[assist_note_label] = "SETTINGS_ASSISTS_NOTE"
	assist_sec.add_child(assist_note_label)

	show_mistakes_toggle = _make_toggle_row(assist_sec, "HELP_SHOW_MISTAKES", "HELP_SHOW_MISTAKES_DESC", "show_mistakes", _on_show_mistakes_toggled)
	sure_glow_toggle = _make_toggle_row(assist_sec, "HELP_SURE_GLOW", "HELP_SURE_GLOW_DESC", "sure_glow", _on_sure_glow_toggled)

	# Footer: Reset to defaults (immediate reset) + Version line
	reset_button = Button.new()
	reset_button.name = "ResetDefaultsButton"
	reset_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	reset_button.custom_minimum_size = Vector2(0.0, float(UiTokens.BTN_H))
	reset_button.pressed.connect(_on_reset_pressed)
	body.add_child(reset_button)

	version_label = _new_label("VersionLabel", HORIZONTAL_ALIGNMENT_CENTER)
	_row_subs.append(version_label)
	body.add_child(version_label)

	if scroll is TouchScrollScript:
		(scroll as TouchScrollScript).fix_child_filters()


func _make_section(
	parent: VBoxContainer,
	title_key: String,
	art_icon_name: String,
	fallback_icon_id: StringName,
	icon_color_key: String
) -> VBoxContainer:
	var panel: PanelContainer = PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(panel)
	_section_panels.append(panel)

	var box: VBoxContainer = VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 12)
	panel.add_child(box)

	var hdr: HBoxContainer = HBoxContainer.new()
	hdr.alignment = BoxContainer.ALIGNMENT_CENTER
	hdr.add_theme_constant_override("separation", 10)
	hdr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(hdr)

	var ic: _SectionIcon = _SectionIcon.new()
	ic.name = "SecIcon_" + title_key
	ic.setup(art_icon_name, fallback_icon_id, icon_color_key)
	ic.custom_minimum_size = Vector2(34.0, 34.0)
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hdr.add_child(ic)
	_section_icons.append(ic)

	var lbl: Label = _new_label("Sec_" + title_key, HORIZONTAL_ALIGNMENT_LEFT)
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(lbl)
	_section_titles.append(lbl)
	_section_title_keys[lbl] = title_key
	return box


func _make_slider_row(parent: VBoxContainer, title_key: String, slider_name: String, cb: Callable) -> Dictionary:
	var wrap: VBoxContainer = VBoxContainer.new()
	wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	wrap.add_theme_constant_override("separation", 6)
	parent.add_child(wrap)

	var hdr: HBoxContainer = HBoxContainer.new()
	hdr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	wrap.add_child(hdr)

	var title: Label = _new_label(slider_name + "Label", HORIZONTAL_ALIGNMENT_LEFT)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_row_titles.append(title)
	_row_title_keys[title] = title_key
	hdr.add_child(title)

	var val: Label = _new_label(slider_name + "Val", HORIZONTAL_ALIGNMENT_RIGHT)
	val.custom_minimum_size = Vector2(72.0, 0.0)
	_row_subs.append(val)
	hdr.add_child(val)

	var slider: HSlider = HSlider.new()
	slider.name = slider_name
	slider.min_value = 0.0
	slider.max_value = 1.0
	slider.step = 0.05
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.custom_minimum_size = Vector2(0.0, 44.0)
	slider.value_changed.connect(cb)
	wrap.add_child(slider)
	return {"slider": slider, "value": val}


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

	var title: Label = _new_label("Lbl_" + setting_key, HORIZONTAL_ALIGNMENT_LEFT)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_row_titles.append(title)
	_row_title_keys[title] = title_key
	txt_col.add_child(title)

	if not desc_key.is_empty():
		var desc: Label = _new_label("Desc_" + setting_key, HORIZONTAL_ALIGNMENT_LEFT)
		desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_row_subs.append(desc)
		_row_sub_keys[desc] = desc_key
		txt_col.add_child(desc)

	var sw: CozySwitch = CozySwitch.new()
	sw.name = "Toggle_" + setting_key
	sw.custom_minimum_size = Vector2(TOGGLE_WIDTH, float(UiTokens.CHIP_H))
	sw.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sw.add_theme_font_size_override("font_size", UiTokens.TYPE_CAPTION)
	sw.pressed.connect(cb)
	UiTheme.attach_press_feel(sw)
	row.add_child(sw)
	_toggle_buttons[setting_key] = sw
	return sw


func _new_label(node_name: String, align: HorizontalAlignment) -> Label:
	var lbl: Label = Label.new()
	lbl.name = node_name
	lbl.horizontal_alignment = align
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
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
		var sw: CozySwitch = btn as CozySwitch
		if sw != null:
			sw.switch_on = is_on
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


# --- Design-system styling -----------------------------------------------------------------------

func _apply_palette() -> void:
	UiTheme.apply_screen_backdrop(_background)
	UiTheme.apply_scroll(scroll)

	UiTheme.apply_label(title_label, UiTokens.TYPE_TITLE, &"display", "text")
	UiTheme.apply_label(bedtime_hour_label, UiTokens.TYPE_H2, &"bold", "text")

	for lbl: Label in _section_titles:
		UiTheme.apply_label(lbl, UiTokens.TYPE_H2, &"bold", "text")
	for lbl: Label in _row_titles:
		UiTheme.apply_label(lbl, UiTokens.TYPE_BODY, &"bold", "text")
	for lbl: Label in _row_subs:
		UiTheme.apply_label(lbl, UiTokens.TYPE_CAPTION, &"body", "text_muted")
	UiTheme.apply_label(version_label, UiTokens.TYPE_MICRO, &"body", "text_muted")

	var is_night: bool = UiTokens.is_night()
	for panel: PanelContainer in _section_panels:
		UiTheme.apply_card(panel, &"card")
	for ic: _SectionIcon in _section_icons:
		ic.is_night = is_night
		ic.queue_redraw()

	UiTheme.apply_button(back_button, UiTheme.Variant.SECONDARY, UiTokens.TYPE_H2)
	UiTheme.apply_button(bedtime_minus_button, UiTheme.Variant.CHIP_IDLE, UiTokens.TYPE_H2)
	UiTheme.apply_button(bedtime_plus_button, UiTheme.Variant.CHIP_IDLE, UiTokens.TYPE_H2)
	UiTheme.apply_button(reset_button, UiTheme.Variant.DANGER_GHOST, UiTokens.TYPE_BODY)

	# Language chips
	var active_lang: String = AppSettingsScript.active_language()
	UiTheme.apply_button(
		lang_tr_button,
		UiTheme.Variant.CHIP_ACTIVE if active_lang == "tr" else UiTheme.Variant.CHIP_IDLE,
		UiTokens.TYPE_BODY
	)
	UiTheme.apply_button(
		lang_en_button,
		UiTheme.Variant.CHIP_ACTIVE if active_lang == "en" else UiTheme.Variant.CHIP_IDLE,
		UiTokens.TYPE_BODY
	)

	# Night Mode 3-way chips
	var cur_nm: int = AppSettingsScript.night_mode()
	for i: int in range(night_buttons.size()):
		UiTheme.apply_button(
			night_buttons[i],
			UiTheme.Variant.CHIP_ACTIVE if i == cur_nm else UiTheme.Variant.CHIP_IDLE,
			UiTokens.TYPE_CAPTION
		)

	# Magnifier Mode 3-way chips
	var cur_mag: int = AppSettingsScript.magnifier_mode()
	for i: int in range(magnifier_buttons.size()):
		UiTheme.apply_button(
			magnifier_buttons[i],
			UiTheme.Variant.CHIP_ACTIVE if i == cur_mag else UiTheme.Variant.CHIP_IDLE,
			UiTokens.TYPE_CAPTION
		)

	# CozySwitch boolean toggles
	var states: Dictionary = _toggle_states()
	var text_col: Color = UiTokens.color("text")
	var bold_font: Font = UiTokens.font(&"bold")
	for key_v: Variant in _toggle_buttons.keys():
		var key: String = str(key_v)
		var sw: CozySwitch = _toggle_buttons[key] as CozySwitch
		if sw == null:
			continue
		sw.switch_on = bool(states.get(key, false))
		sw.add_theme_font_override("font", bold_font)
		sw.add_theme_font_size_override("font_size", UiTokens.TYPE_CAPTION)
		sw.add_theme_color_override("font_color", text_col)
		sw.add_theme_color_override("font_hover_color", text_col)
		sw.add_theme_color_override("font_pressed_color", text_col)
		sw.add_theme_color_override("font_focus_color", text_col)
		sw.queue_redraw()

	# Sliders
	var sliders: Array[HSlider] = [music_slider, sfx_slider, ambient_slider]
	for s: HSlider in sliders:
		UiTheme.apply_slider(s)


func _stagger_sections() -> void:
	_kill_stagger()
	if not UiTokens.motion_enabled() or not is_inside_tree():
		for p: PanelContainer in _section_panels:
			p.modulate.a = 1.0
			p.scale = Vector2.ONE
		return
	for i: int in range(_section_panels.size()):
		var p: PanelContainer = _section_panels[i]
		p.modulate.a = 0.0
		p.pivot_offset = p.size * 0.5
		p.scale = Vector2(0.97, 0.97)
		var tw: Tween = create_tween()
		tw.set_parallel(true)
		var delay: float = float(i) * UiTokens.DUR_CARD_STAGGER
		tw.tween_property(p, "modulate:a", 1.0, 0.22).set_delay(delay).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		tw.tween_property(p, "scale", Vector2.ONE, 0.22).set_delay(delay).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_stagger_tweens.append(tw)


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
		AppSettingsScript.apply_accessibility_to_tree(self)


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


func _kill_stagger() -> void:
	for tw: Tween in _stagger_tweens:
		if tw != null and tw.is_valid():
			tw.kill()
	_stagger_tweens.clear()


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


## Settings section header icon loaded via ArtAssets.icon("sec_*") with vector fallback.
class _SectionIcon extends Control:
	var is_night: bool = false
	var _fallback_id: StringName = &"settings"
	var _color_key: String = "accent"
	var _tex: Texture2D = null

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func setup(art_name: String, fallback_id: StringName, color_key: String) -> void:
		_fallback_id = fallback_id
		_color_key = color_key
		var raw: Texture2D = ArtAssets.icon(art_name)
		_tex = ArtAssets.sized_texture(raw, 64) if raw != null else null
		queue_redraw()

	func _draw() -> void:
		if size.x <= 2.0 or size.y <= 2.0:
			return
		var rect: Rect2 = Rect2(Vector2.ZERO, size)
		if _tex != null:
			if is_night:
				var c: Vector2 = rect.get_center()
				var r: float = minf(rect.size.x, rect.size.y) * 0.50
				draw_circle(c, r, Color(1.0, 0.95, 0.86, 0.11))
			var tint: Color = Color(0.97, 0.96, 1.0, 1.0) if is_night else Color.WHITE
			ArtAssets.draw_contain(self, _tex, rect, tint)
			return
		UiIcons.draw_vector(
			self,
			_fallback_id,
			rect,
			UiTokens.color(_color_key),
			UiTokens.color("surface"),
			UiTokens.color("text")
		)
