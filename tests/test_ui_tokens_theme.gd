extends SceneTree
## Redesign Stage 1 tests: Palette semantic additions, AppSettings.dyslexia_variation Nunito base,
## UiTokens fonts/colors/settings helpers, and UiTheme stylebox caching, button sizing/idempotency,
## slider/scroll theming, press feel, and screen backdrop material.
## Uses a temporary save path; never touches the player's save.
## Run: godot --headless --path . --script res://tests/test_ui_tokens_theme.gd

const TEST_SAVE: String = "user://test_ui_tokens_theme_save.json"

var _passed: int = 0
var _failed: int = 0
var _sm: Node = null
var _pal: Node = null
var _old_path: String = ""
var _old_night: int = 0
var _old_hour: int = -1


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	_sm = root.get_node_or_null(^"SaveManager")
	_pal = root.get_node_or_null(^"Palette")
	_check(_sm != null and _pal != null, "SaveManager and Palette autoloads present")
	if _sm == null or _pal == null:
		_finish()
		return

	_old_path = str(_sm.get("save_path"))
	_old_night = int(_pal.get("night_mode"))
	_old_hour = int(_pal.get("hour_override"))

	_delete_test_files()
	_sm.set("save_path", TEST_SAVE)
	_sm.call("save_data", {})
	_sm.call("load_data")

	_pal.set("hour_override", 12)
	_pal.call("set_night_mode", 2)  # OFF (day)
	UiTheme.clear_cache()

	_test_palette_keys()
	_test_ui_tokens()
	_test_ui_theme_caching()
	_test_ui_theme_apply()
	_test_screen_backdrop()

	# Restore state cleanly.
	var timer: Timer = _sm.get("_debounce_timer") as Timer
	if timer != null:
		timer.stop()
	_pal.set("hour_override", _old_hour)
	_pal.call("set_night_mode", _old_night)
	_sm.set("save_path", _old_path)
	_sm.call("load_data")
	_delete_test_files()
	UiTheme.clear_cache()
	_check(str(_sm.get("save_path")) == _old_path, "save_path restored")
	_check(not FileAccess.file_exists(TEST_SAVE), "temp save removed")
	_finish()


func _test_palette_keys() -> void:
	var day: Dictionary = _pal.get("DAY") as Dictionary
	var night: Dictionary = _pal.get("NIGHT") as Dictionary
	var required_keys: Array[String] = [
		"bg",
		"bg_bottom",
		"surface",
		"surface_alt",
		"grid",
		"border",
		"border_strong",
		"highlight",
		"shadow",
		"text",
		"text_muted",
		"positive",
		"on_positive",
		"accent",
		"lamp",
		"warning",
		"info",
		"pajama",
		"backdrop",
		"primary",
		"on_primary",
		"ink",
		"drop",
	]

	_check(day.size() == night.size(), "DAY and NIGHT have the same key count (%d vs %d)" % [day.size(), night.size()])
	for k: String in required_keys:
		_check(day.has(k), "Palette.DAY has key '%s'" % k)
		_check(night.has(k), "Palette.NIGHT has key '%s'" % k)

	# Original hex values preserved exact.
	_check((day["bg"] as Color) == Color("#FFF6EC"), "DAY bg preserved exact")
	_check((day["text"] as Color) == Color("#4A3B32"), "DAY text preserved exact")
	_check((day["grid"] as Color) == Color("#F3E3CC"), "DAY grid preserved exact")
	_check((day["positive"] as Color) == Color("#7BC47F"), "DAY positive preserved exact")
	_check((day["warning"] as Color) == Color("#E57373"), "DAY warning preserved exact")
	_check((night["bg"] as Color) == Color("#2B2440"), "NIGHT bg preserved exact")
	_check((night["text"] as Color) == Color("#F1E4D3"), "NIGHT text preserved exact")
	_check((night["lamp"] as Color) == Color("#FFD98E"), "NIGHT lamp preserved exact")

	# New semantic hex values exact.
	_check((day["bg_bottom"] as Color) == Color("#F5E5D1"), "DAY bg_bottom exact")
	_check((night["bg_bottom"] as Color) == Color("#1E1830"), "NIGHT bg_bottom exact")
	_check((day["surface"] as Color) == Color("#FFFBF5"), "DAY surface exact")
	_check((night["surface"] as Color) == Color("#362E50"), "NIGHT surface exact")
	_check((day["lamp"] as Color) == Color("#FFD98E"), "DAY lamp added exact")
	_check((day["on_positive"] as Color) == Color("#233A25"), "DAY on_positive exact")
	_check((night["on_positive"] as Color) == Color("#19291B"), "NIGHT on_positive exact")
	_check((day["backdrop"] as Color) == Color("#3B2C227A"), "DAY backdrop exact")
	_check((night["backdrop"] as Color) == Color("#100B1FB8"), "NIGHT backdrop exact")

	# Live day/night resolution via Palette.color().
	_pal.call("set_night_mode", 2)
	_check((_pal.call("color", "surface") as Color) == (day["surface"] as Color), "Palette.color('surface') returns DAY")
	_pal.call("set_night_mode", 1)
	_check((_pal.call("color", "surface") as Color) == (night["surface"] as Color), "Palette.color('surface') returns NIGHT")
	_pal.call("set_night_mode", 2)

	# WCAG AA contrast checks for new text roles.
	_check(_contrast(day["text_muted"] as Color, day["bg"] as Color) >= 4.5, "DAY text_muted on bg >= 4.5 AA")
	_check(_contrast(night["text_muted"] as Color, night["surface"] as Color) >= 4.5, "NIGHT text_muted on surface >= 4.5 AA")
	_check(_contrast(day["on_positive"] as Color, day["positive"] as Color) >= 4.5, "DAY on_positive on positive >= 4.5 AA")
	_check(_contrast(night["on_positive"] as Color, night["positive"] as Color) >= 4.5, "NIGHT on_positive on positive >= 4.5 AA")


func _test_ui_tokens() -> void:
	# Constants match contract.
	_check(UiTokens.SP_XS == 4 and UiTokens.SP_SM == 8 and UiTokens.SP_MD == 16 and UiTokens.SP_LG == 24 and UiTokens.SP_XL == 32, "spacing tokens match")
	_check(UiTokens.R_SM == 14 and UiTokens.R_MD == 20 and UiTokens.R_LG == 26 and UiTokens.R_XL == 32 and UiTokens.R_PILL == 999, "radius tokens match")
	_check(UiTokens.TYPE_HERO == 52 and UiTokens.TYPE_TITLE == 42 and UiTokens.TYPE_H1 == 34 and UiTokens.TYPE_H2 == 28 and UiTokens.TYPE_BODY == 24 and UiTokens.TYPE_CAPTION == 20 and UiTokens.TYPE_MICRO == 17, "type scale tokens match")
	_check(UiTokens.BTN_PRIMARY_H == 112 and UiTokens.BTN_H == 96 and UiTokens.CHIP_H == 64, "button height tokens match")

	# Nunito fonts load and cache.
	AppSettings.set_dyslexia_font(false)
	var f_body: Font = UiTokens.font(&"body")
	var f_bold: Font = UiTokens.font(&"bold")
	var f_display: Font = UiTokens.font(&"display")
	_check(f_body != null and f_body is FontFile and f_body != ThemeDB.fallback_font, "UiTokens.font(&'body') loads Nunito-SemiBold")
	_check(f_bold != null and f_bold is FontFile and f_bold != ThemeDB.fallback_font, "UiTokens.font(&'bold') loads Nunito-Bold")
	_check(f_display != null and f_display is FontFile and f_display != ThemeDB.fallback_font, "UiTokens.font(&'display') loads Nunito-ExtraBold")
	_check(f_body != f_bold and f_bold != f_display, "body, bold, display are distinct FontFile assets")
	_check(UiTokens.font(&"body") == f_body and UiTokens.font(&"bold") == f_bold and UiTokens.font(&"display") == f_display, "UiTokens.font caches loaded fonts")
	_check(UiTokens.font(&"unknown_weight") == f_body, "unknown font weight falls back to body")

	# AppSettings.dyslexia_variation uses Nunito-SemiBold as base_font.
	var dys: FontVariation = AppSettings.dyslexia_variation()
	_check(dys != null and dys.base_font == f_body, "AppSettings.dyslexia_variation base_font is Nunito-SemiBold")
	_check(dys.spacing_glyph >= 2 and dys.spacing_space >= 4 and dys.variation_embolden > 0.0, "dyslexia_variation keeps spacing and embolden")

	AppSettings.set_dyslexia_font(true)
	_check(UiTokens.font(&"body") == dys, "UiTokens.font(&'body') returns dyslexia_variation when enabled")
	_check(UiTokens.font(&"bold") == dys, "UiTokens.font(&'bold') returns dyslexia_variation when enabled")
	AppSettings.set_dyslexia_font(false)

	# Color / night / motion / high contrast / font scale helpers.
	_pal.call("set_night_mode", 2)
	_check(not UiTokens.is_night(), "UiTokens.is_night() false in day")
	_check(UiTokens.color("surface") == Color("#FFFBF5"), "UiTokens.color('surface') DAY")
	_pal.call("set_night_mode", 1)
	_check(UiTokens.is_night(), "UiTokens.is_night() true in night")
	_check(UiTokens.color("surface") == Color("#362E50"), "UiTokens.color('surface') NIGHT")
	_pal.call("set_night_mode", 2)

	AppSettings.set_reduce_motion(false)
	_check(UiTokens.motion_enabled(), "UiTokens.motion_enabled() true when reduce_motion is false")
	AppSettings.set_reduce_motion(true)
	_check(not UiTokens.motion_enabled(), "UiTokens.motion_enabled() false when reduce_motion is true")
	AppSettings.set_reduce_motion(false)

	AppSettings.set_high_contrast_grid(false)
	_check(not UiTokens.high_contrast(), "UiTokens.high_contrast() false by default")
	AppSettings.set_high_contrast_grid(true)
	_check(UiTokens.high_contrast(), "UiTokens.high_contrast() true when enabled")
	AppSettings.set_high_contrast_grid(false)

	AppSettings.set_large_text(false)
	_check(UiTokens.scaled_font_size(20) == 20, "scaled_font_size(20) == 20 normally")
	AppSettings.set_large_text(true)
	_check(UiTokens.scaled_font_size(20) == 24, "scaled_font_size(20) == 24 with large_text")
	AppSettings.set_large_text(false)


func _test_ui_theme_caching() -> void:
	_pal.call("set_night_mode", 2)
	AppSettings.set_high_contrast_grid(false)
	UiTheme.clear_cache()

	# Button box caching and state geometry.
	var p_norm_1: StyleBoxFlat = UiTheme.button_box(UiTheme.Variant.PRIMARY, &"normal")
	var p_norm_2: StyleBoxFlat = UiTheme.button_box(UiTheme.Variant.PRIMARY, &"normal")
	_check(p_norm_1 != null and p_norm_1 == p_norm_2, "UiTheme.button_box caches StyleBoxFlat by key")
	_check(p_norm_1.border_width_left == UiTheme.OUTLINE_W and p_norm_1.border_width_bottom == UiTheme.OUTLINE_W, "normal button has the kit's even ink outline")
	_check(p_norm_1.border_color == UiTokens.color("ink"), "normal button outline uses the ink token")
	_check(p_norm_1.bg_color == UiTokens.color("primary"), "PRIMARY fill is the pack peach")
	_check(p_norm_1.shadow_size == 1 and p_norm_1.shadow_offset == Vector2(0.0, UiTheme.DROP_Y) and p_norm_1.shadow_color == UiTokens.color("drop"), "normal button has the hard kit drop band")
	_check(p_norm_1.corner_radius_top_left == UiTokens.R_PILL and p_norm_1.corner_detail == 12 and p_norm_1.anti_aliasing, "PRIMARY is a kit capsule (radius/detail/AA)")
	_check(UiTheme.button_box(UiTheme.Variant.SECONDARY, &"normal").corner_radius_top_left == UiTokens.R_LG, "SECONDARY keeps the R_LG card-button radius")

	var p_press: StyleBoxFlat = UiTheme.button_box(UiTheme.Variant.PRIMARY, &"pressed")
	_check(p_press.shadow_offset.y < p_norm_1.shadow_offset.y and is_equal_approx(p_press.shadow_offset.y, UiTheme.DROP_Y_PRESSED), "pressed button sinks onto its drop band")
	_check(is_equal_approx(p_press.content_margin_top, p_norm_1.content_margin_top + 3.0), "pressed shifts top margin +3")
	_check(is_equal_approx(p_press.content_margin_bottom, p_norm_1.content_margin_bottom - 3.0), "pressed shifts bottom margin -3")

	var p_dis: StyleBoxFlat = UiTheme.button_box(UiTheme.Variant.PRIMARY, &"disabled")
	_check(p_dis.shadow_size == 0 and is_equal_approx(p_dis.bg_color.a, 0.62), "disabled button is flat with 0.62 alpha")

	var p_focus_day: StyleBoxFlat = UiTheme.button_box(UiTheme.Variant.PRIMARY, &"focus")
	_check(not p_focus_day.draw_center and p_focus_day.border_width_left == 3 and is_equal_approx(p_focus_day.expand_margin_left, 3.0), "focus box is 3 px expanded outline")
	_check(p_focus_day.border_color == UiTokens.color("accent"), "focus box uses accent in day")

	var chip_box: StyleBoxFlat = UiTheme.button_box(UiTheme.Variant.CHIP_IDLE, &"normal")
	_check(chip_box.corner_radius_top_left == UiTokens.R_PILL, "chip is a kit pill")
	var circle_box: StyleBoxFlat = UiTheme.button_box(UiTheme.Variant.CIRCLE, &"normal")
	_check(circle_box.corner_radius_top_left == UiTokens.R_PILL and circle_box.bg_color == UiTokens.color("surface"), "CIRCLE is a cream round kit button")
	var active_box: StyleBoxFlat = UiTheme.button_box(UiTheme.Variant.CHIP_ACTIVE, &"normal")
	_check(_contrast(UiTokens.color("on_primary"), active_box.bg_color) >= 4.5, "CHIP_ACTIVE peach keeps on_primary text >= 4.5 AA")

	# Night cache separation.
	_pal.call("set_night_mode", 1)
	var p_norm_night: StyleBoxFlat = UiTheme.button_box(UiTheme.Variant.PRIMARY, &"normal")
	var p_focus_night: StyleBoxFlat = UiTheme.button_box(UiTheme.Variant.PRIMARY, &"focus")
	_check(p_norm_night != p_norm_1, "night mode gets its own cached StyleBoxFlat")
	_check(p_focus_night.border_color == UiTokens.color("lamp"), "focus box uses lamp in night")

	_pal.call("set_night_mode", 2)
	_check(UiTheme.button_box(UiTheme.Variant.PRIMARY, &"normal") == p_norm_1, "returning to day reuses cached day StyleBoxFlat")

	# High contrast cache separation.
	AppSettings.set_high_contrast_grid(true)
	var p_hc: StyleBoxFlat = UiTheme.button_box(UiTheme.Variant.SECONDARY, &"normal")
	_check(p_hc.border_width_left == UiTheme.OUTLINE_W_HC and p_hc.border_color == UiTokens.color("ink"), "high contrast thickens the ink outline (day)")
	_pal.call("set_night_mode", 1)
	var p_hc_night: StyleBoxFlat = UiTheme.button_box(UiTheme.Variant.SECONDARY, &"normal")
	_check(p_hc_night.border_color == UiTokens.color("border_strong"), "high contrast night uses the light border_strong rim")
	_check(_contrast(UiTokens.color("on_primary"), UiTokens.color("primary")) >= 4.5, "NIGHT on_primary on primary >= 4.5 AA")
	_pal.call("set_night_mode", 2)
	_check(_contrast(UiTokens.color("on_primary"), UiTokens.color("primary")) >= 4.5, "DAY on_primary on primary >= 4.5 AA")
	AppSettings.set_high_contrast_grid(false)

	# Card caching across all 6 kinds.
	var expected_radii: Dictionary[StringName, int] = {
		&"card": UiTokens.R_LG,
		&"hero": UiTokens.R_XL,
		&"inset": UiTokens.R_MD,
		&"pill": UiTokens.R_PILL,
		&"popup": UiTokens.R_XL,
		&"toast": UiTokens.R_PILL,
	}
	for kind_key: StringName in expected_radii.keys():
		var c1: StyleBoxFlat = UiTheme.card_box(kind_key)
		var c2: StyleBoxFlat = UiTheme.card_box(kind_key)
		_check(c1 != null and c1 == c2, "card_box(&'%s') caches instance" % String(kind_key))
		_check(c1.corner_radius_top_left == expected_radii[kind_key], "card_box(&'%s') radius matches" % String(kind_key))

	# clear_cache invalidates cached objects.
	UiTheme.clear_cache()
	var p_after_clear: StyleBoxFlat = UiTheme.button_box(UiTheme.Variant.PRIMARY, &"normal")
	_check(p_after_clear != p_norm_1, "UiTheme.clear_cache() clears button cache")


func _test_ui_theme_apply() -> void:
	_pal.call("set_night_mode", 2)
	AppSettings.set_high_contrast_grid(false)
	AppSettings.set_reduce_motion(false)

	# apply_button min heights per variant.
	var primary_btn: Button = Button.new()
	UiTheme.apply_button(primary_btn, UiTheme.Variant.PRIMARY, UiTokens.TYPE_H1)
	_check(is_equal_approx(primary_btn.custom_minimum_size.y, float(UiTokens.BTN_PRIMARY_H)), "PRIMARY min height == BTN_PRIMARY_H (112)")
	_check(int(primary_btn.get_meta(&"ui_variant", -1)) == UiTheme.Variant.PRIMARY, "apply_button stores ui_variant meta")
	_check(primary_btn.get_theme_stylebox(&"normal") == UiTheme.button_box(UiTheme.Variant.PRIMARY, &"normal"), "apply_button assigns cached normal stylebox")
	_check(primary_btn.get_theme_font(&"font") == UiTokens.font(&"bold"), "apply_button assigns bold Nunito font")
	_check(primary_btn.get_theme_font_size(&"font_size") == UiTokens.TYPE_H1, "apply_button assigns requested font_size")

	var sec_btn: Button = Button.new()
	sec_btn.custom_minimum_size = Vector2(180.0, 0.0)
	UiTheme.apply_button(sec_btn, UiTheme.Variant.SECONDARY)
	_check(is_equal_approx(sec_btn.custom_minimum_size.x, 180.0) and is_equal_approx(sec_btn.custom_minimum_size.y, float(UiTokens.BTN_H)), "SECONDARY min height == BTN_H (96) preserving width")

	var chip_btn: Button = Button.new()
	UiTheme.apply_button(chip_btn, UiTheme.Variant.CHIP_IDLE, UiTokens.TYPE_CAPTION)
	_check(is_equal_approx(chip_btn.custom_minimum_size.y, float(UiTokens.CHIP_H)), "CHIP_IDLE min height == CHIP_H (64)")

	# Larger existing custom_minimum_size.y is preserved.
	var tall_btn: Button = Button.new()
	tall_btn.custom_minimum_size = Vector2(200.0, 140.0)
	UiTheme.apply_button(tall_btn, UiTheme.Variant.PRIMARY)
	_check(is_equal_approx(tall_btn.custom_minimum_size.y, 140.0), "apply_button preserves larger custom_minimum_size.y")

	# Idempotency: re-applying on theme change does not stack connections or change size.
	var down_conns_before: int = primary_btn.button_down.get_connections().size()
	var up_conns_before: int = primary_btn.button_up.get_connections().size()
	UiTheme.apply_button(primary_btn, UiTheme.Variant.PRIMARY, UiTokens.TYPE_H1)
	UiTheme.apply_button(primary_btn, UiTheme.Variant.PRIMARY, UiTokens.TYPE_H1)
	_check(primary_btn.button_down.get_connections().size() == down_conns_before, "apply_button does not duplicate button_down connections")
	_check(primary_btn.button_up.get_connections().size() == up_conns_before, "apply_button does not duplicate button_up connections")
	_check(is_equal_approx(primary_btn.custom_minimum_size.y, float(UiTokens.BTN_PRIMARY_H)), "apply_button height stays stable on repeat")

	# Press feel no-op when disabled or reduce_motion.
	root.add_child(sec_btn)
	sec_btn.size = Vector2(180.0, 96.0)
	sec_btn.disabled = true
	sec_btn.button_down.emit()
	_check(sec_btn.scale.is_equal_approx(Vector2.ONE), "press feel does nothing when button is disabled")
	sec_btn.disabled = false
	AppSettings.set_reduce_motion(true)
	sec_btn.button_down.emit()
	_check(sec_btn.scale.is_equal_approx(Vector2.ONE), "press feel does nothing when reduce_motion is true")
	AppSettings.set_reduce_motion(false)
	root.remove_child(sec_btn)

	# apply_card & apply_label.
	var panel: PanelContainer = PanelContainer.new()
	UiTheme.apply_card(panel, &"hero")
	_check(panel.get_theme_stylebox(&"panel") == UiTheme.card_box(&"hero"), "apply_card assigns cached hero stylebox")

	var lbl: Label = Label.new()
	UiTheme.apply_label(lbl, UiTokens.TYPE_TITLE, &"display", "text")
	_check(lbl.get_theme_font(&"font") == UiTokens.font(&"display"), "apply_label assigns display font")
	_check(lbl.get_theme_font_size(&"font_size") == UiTokens.TYPE_TITLE, "apply_label assigns font size")
	_check(lbl.get_theme_color(&"font_color") == UiTokens.color("text"), "apply_label assigns palette colour")

	# apply_slider caches the paw grabber ImageTexture across sliders.
	var s1: HSlider = HSlider.new()
	var s2: HSlider = HSlider.new()
	UiTheme.apply_slider(s1)
	UiTheme.apply_slider(s2)
	var knob1: Texture2D = s1.get_theme_icon(&"grabber")
	var knob2: Texture2D = s2.get_theme_icon(&"grabber")
	_check(knob1 is ImageTexture and knob1.get_size() == Vector2(float(UiTheme.SLIDER_GRABBER_PX), float(UiTheme.SLIDER_GRABBER_PX)), "apply_slider uses the kit paw grabber ImageTexture")
	_check(knob1 == knob2, "apply_slider caches knob texture per theme")
	_check(s1.get_theme_stylebox(&"slider") is StyleBoxFlat and s1.get_theme_stylebox(&"grabber_area") is StyleBoxFlat, "apply_slider sets track and fill styleboxes")

	# apply_scroll sets slim 6 px scrollbar styles.
	var scroll: ScrollContainer = ScrollContainer.new()
	UiTheme.apply_scroll(scroll)
	var vbar: VScrollBar = scroll.get_v_scroll_bar()
	var v_track: StyleBoxFlat = vbar.get_theme_stylebox(&"scroll") as StyleBoxFlat
	var v_grabber: StyleBoxFlat = vbar.get_theme_stylebox(&"grabber") as StyleBoxFlat
	_check(is_equal_approx(vbar.custom_minimum_size.x, 6.0), "apply_scroll sets 6 px VScrollBar width")
	_check(v_track != null and not v_track.draw_center, "apply_scroll track is transparent")
	_check(v_grabber != null and v_grabber.corner_radius_top_left == UiTokens.R_PILL, "apply_scroll grabber is pill-rounded")

	primary_btn.free()
	sec_btn.free()
	chip_btn.free()
	tall_btn.free()
	panel.free()
	lbl.free()
	s1.free()
	s2.free()
	scroll.free()


func _test_screen_backdrop() -> void:
	var rect: ColorRect = ColorRect.new()
	_pal.call("set_night_mode", 2)
	UiTheme.apply_screen_backdrop(rect)
	var day_mat: Material = rect.material
	_check(rect.color == (_pal.call("color", "bg") as Color), "apply_screen_backdrop keeps rect.color == Palette bg (DAY)")
	_check(day_mat is ShaderMaterial, "apply_screen_backdrop attaches ShaderMaterial (DAY)")

	_pal.call("set_night_mode", 1)
	UiTheme.apply_screen_backdrop(rect)
	var night_mat: Material = rect.material
	_check(rect.color == (_pal.call("color", "bg") as Color), "apply_screen_backdrop keeps rect.color == Palette bg (NIGHT)")
	_check(night_mat is ShaderMaterial, "apply_screen_backdrop attaches ShaderMaterial (NIGHT)")
	_check(night_mat != day_mat, "day and night backdrops use distinct cached ShaderMaterials")

	_pal.call("set_night_mode", 2)
	rect.free()


func _lum(c: Color) -> float:
	var lin: Color = c.srgb_to_linear()
	return 0.2126 * lin.r + 0.7152 * lin.g + 0.0722 * lin.b


func _contrast(a: Color, b: Color) -> float:
	var la: float = _lum(a)
	var lb: float = _lum(b)
	return (maxf(la, lb) + 0.05) / (minf(la, lb) + 0.05)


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
	print("UiTokens & UiTheme tests finished: %d passed, %d failed" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)
