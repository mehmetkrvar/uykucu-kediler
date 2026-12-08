extends SceneTree

## Headless Theme generator for res://ui/theme/main_theme.tres.
## Uses Palette.DAY directly so output is deterministic regardless of local clock time.
## Art pack UI kit look (same as UiTheme): flat pack-colour pills and cards, 3 px ink outline and a
## hard pale drop band underneath; the primary button is the kit's peach capsule.
## Run: godot --headless --path . --script res://scripts/tools/build_theme.gd

const PALETTE_SCRIPT = preload("res://scripts/autoload/palette.gd")
const UI_TOKENS_SCRIPT = preload("res://scripts/ui/design/ui_tokens.gd")

const OUTPUT_PATH: String = "res://ui/theme/main_theme.tres"
const BUTTON_MIN_MARGIN_Y: float = 16.0
const CORNER_DETAIL: int = 12
const OUTLINE_W: int = 3
const DROP_Y: float = 6.0
const DROP_Y_PRESSED: float = 2.0


func _initialize() -> void:
	var theme: Theme = _build_theme()

	var dir_path: String = OUTPUT_PATH.get_base_dir()
	var abs_dir: String = ProjectSettings.globalize_path(dir_path)
	var mk_err: Error = DirAccess.make_dir_recursive_absolute(abs_dir)
	if mk_err != OK and mk_err != ERR_ALREADY_EXISTS:
		push_error("build_theme: failed to create directory '%s' (err=%d)" % [dir_path, mk_err])
		quit(1)
		return

	var save_err: Error = ResourceSaver.save(theme, OUTPUT_PATH)
	if save_err != OK:
		push_error("build_theme: failed to save theme to '%s' (err=%d)" % [OUTPUT_PATH, save_err])
		quit(1)
		return

	print("build_theme: saved %s" % OUTPUT_PATH)
	quit(0)


func _build_theme() -> Theme:
	var day: Dictionary[String, Color] = PALETTE_SCRIPT.DAY
	var body_font: Font = _load_font(UI_TOKENS_SCRIPT.FONT_BODY)
	var bold_font: Font = _load_font(UI_TOKENS_SCRIPT.FONT_BOLD)
	var display_font: Font = _load_font(UI_TOKENS_SCRIPT.FONT_DISPLAY)

	var theme: Theme = Theme.new()
	if body_font != null:
		theme.default_font = body_font
	theme.default_font_size = UI_TOKENS_SCRIPT.TYPE_BODY

	var btn_font: Font = bold_font if bold_font != null else body_font
	var primary_font: Font = display_font if display_font != null else btn_font

	_configure_button_type(
		theme,
		&"Button",
		day["surface"],
		day["text"],
		day,
		btn_font,
		UI_TOKENS_SCRIPT.TYPE_H2,
		float(UI_TOKENS_SCRIPT.BTN_H),
		UI_TOKENS_SCRIPT.R_LG
	)

	theme.set_type_variation(&"PrimaryButton", &"Button")
	_configure_button_type(
		theme,
		&"PrimaryButton",
		day["primary"],
		day["on_primary"],
		day,
		primary_font,
		UI_TOKENS_SCRIPT.TYPE_H1,
		float(UI_TOKENS_SCRIPT.BTN_PRIMARY_H),
		UI_TOKENS_SCRIPT.R_PILL
	)

	theme.set_type_variation(&"AccentButton", &"Button")
	_configure_button_type(
		theme,
		&"AccentButton",
		day["accent"],
		day["text"],
		day,
		btn_font,
		UI_TOKENS_SCRIPT.TYPE_H2,
		float(UI_TOKENS_SCRIPT.BTN_H),
		UI_TOKENS_SCRIPT.R_PILL
	)

	_configure_label(theme, day, body_font)
	_configure_panels(theme, day)
	_configure_slider(theme, day)
	_configure_scrollbars(theme, day)

	return theme


func _load_font(path: String) -> Font:
	if ResourceLoader.exists(path):
		return load(path) as Font
	push_warning("build_theme: font not found at '%s'" % path)
	return null


func _compute_button_vertical_margin(btn_font: Font, font_size: int, min_height: float) -> float:
	var f: Font = btn_font if btn_font != null else ThemeDB.fallback_font
	var line_height: float = 0.0
	if f != null:
		line_height = f.get_height(font_size)
	if line_height <= 0.0:
		line_height = float(font_size) * 1.35
	return maxf(BUTTON_MIN_MARGIN_Y, ceilf((min_height - line_height) * 0.5))


func _configure_button_type(
	theme: Theme,
	type_name: StringName,
	fill: Color,
	text_color: Color,
	day: Dictionary[String, Color],
	btn_font: Font,
	font_size: int,
	min_height: float,
	btn_radius: int
) -> void:
	var ink: Color = day["ink"]
	var drop: Color = day["drop"]
	var accent: Color = day["accent"]
	var surface_alt: Color = day["surface_alt"]

	var margin_x: float = float(UI_TOKENS_SCRIPT.SP_LG)
	var margin_y: float = _compute_button_vertical_margin(btn_font, font_size, min_height)
	var top_y: float = maxf(14.0, margin_y - 1.0)
	var bottom_y: float = margin_y + 1.0

	var normal_style: StyleBoxFlat = _make_rounded_box(
		fill, btn_radius, ink, OUTLINE_W, OUTLINE_W, drop, 1, Vector2(0.0, DROP_Y)
	)
	_set_content_margins(normal_style, margin_x, top_y, margin_x, bottom_y)

	var hover_style: StyleBoxFlat = _make_rounded_box(
		fill.lightened(0.05), btn_radius, ink, OUTLINE_W, OUTLINE_W, drop, 1, Vector2(0.0, DROP_Y + 1.0)
	)
	_set_content_margins(hover_style, margin_x, top_y, margin_x, bottom_y)

	var pressed_style: StyleBoxFlat = _make_rounded_box(
		fill.darkened(0.07), btn_radius, ink, OUTLINE_W, OUTLINE_W, drop, 1, Vector2(0.0, DROP_Y_PRESSED)
	)
	_set_content_margins(pressed_style, margin_x, top_y + 3.0, margin_x, maxf(2.0, bottom_y - 3.0))

	var dis_fill: Color = fill.lerp(surface_alt, 0.55)
	dis_fill.a = 0.62
	var faded: Color = ink.lerp(day["border"], 0.6)
	var disabled_style: StyleBoxFlat = _make_rounded_box(
		dis_fill,
		btn_radius,
		Color(faded.r, faded.g, faded.b, 0.70),
		OUTLINE_W,
		OUTLINE_W,
		Color(drop.r, drop.g, drop.b, 0.0),
		0,
		Vector2.ZERO
	)
	_set_content_margins(disabled_style, margin_x, top_y, margin_x, bottom_y)

	var focus_style: StyleBoxFlat = StyleBoxFlat.new()
	focus_style.draw_center = false
	_set_corner_radius(focus_style, btn_radius)
	focus_style.corner_detail = CORNER_DETAIL
	focus_style.anti_aliasing = true
	focus_style.anti_aliasing_size = 1.0
	_set_border_widths(focus_style, 3, 3, 3, 3)
	focus_style.border_color = accent
	_set_expand_margins(focus_style, 3.0)

	theme.set_stylebox(&"normal", type_name, normal_style)
	theme.set_stylebox(&"hover", type_name, hover_style)
	theme.set_stylebox(&"pressed", type_name, pressed_style)
	theme.set_stylebox(&"hover_pressed", type_name, pressed_style)
	theme.set_stylebox(&"disabled", type_name, disabled_style)
	theme.set_stylebox(&"focus", type_name, focus_style)

	var pressed_text: Color = text_color.darkened(0.08)
	var disabled_text: Color = Color(text_color.r, text_color.g, text_color.b, 0.50)

	theme.set_color(&"font_color", type_name, text_color)
	theme.set_color(&"font_hover_color", type_name, text_color)
	theme.set_color(&"font_pressed_color", type_name, pressed_text)
	theme.set_color(&"font_hover_pressed_color", type_name, pressed_text)
	theme.set_color(&"font_focus_color", type_name, text_color)
	theme.set_color(&"font_disabled_color", type_name, disabled_text)
	theme.set_color(&"font_outline_color", type_name, fill)

	# Button icons are full-colour pack pictures: never tint them.
	theme.set_color(&"icon_normal_color", type_name, Color.WHITE)
	theme.set_color(&"icon_hover_color", type_name, Color.WHITE)
	theme.set_color(&"icon_pressed_color", type_name, Color(0.94, 0.94, 0.94, 1.0))
	theme.set_color(&"icon_hover_pressed_color", type_name, Color(0.94, 0.94, 0.94, 1.0))
	theme.set_color(&"icon_focus_color", type_name, Color.WHITE)
	theme.set_color(&"icon_disabled_color", type_name, Color(1.0, 1.0, 1.0, 0.45))

	theme.set_constant(&"h_separation", type_name, 12)
	theme.set_constant(&"align_to_largest_stylebox", type_name, 1)
	if btn_font != null:
		theme.set_font(&"font", type_name, btn_font)
	theme.set_font_size(&"font_size", type_name, font_size)


func _configure_label(theme: Theme, day: Dictionary[String, Color], body_font: Font) -> void:
	var text_col: Color = day["text"]
	var surface: Color = day["surface"]
	theme.set_color(&"font_color", &"Label", text_col)
	theme.set_color(&"font_shadow_color", &"Label", Color(text_col.r, text_col.g, text_col.b, 0.0))
	theme.set_color(&"font_outline_color", &"Label", surface)
	if body_font != null:
		theme.set_font(&"font", &"Label", body_font)
	theme.set_font_size(&"font_size", &"Label", UI_TOKENS_SCRIPT.TYPE_BODY)


func _configure_panels(theme: Theme, day: Dictionary[String, Color]) -> void:
	var surface: Color = day["surface"]
	var ink: Color = day["ink"]
	var drop: Color = day["drop"]
	var panel_radius: int = UI_TOKENS_SCRIPT.R_LG
	var hero_radius: int = UI_TOKENS_SCRIPT.R_XL
	var pill_radius: int = UI_TOKENS_SCRIPT.R_PILL

	var panel_container_style: StyleBoxFlat = _make_rounded_box(
		surface, panel_radius, ink, OUTLINE_W, OUTLINE_W, drop, 1, Vector2(0.0, DROP_Y)
	)
	_set_content_margins(panel_container_style, 20.0, 18.0, 20.0, 18.0)

	var panel_style: StyleBoxFlat = _make_rounded_box(
		surface, panel_radius, ink, OUTLINE_W, OUTLINE_W, drop, 1, Vector2(0.0, DROP_Y)
	)

	theme.set_stylebox(&"panel", &"PanelContainer", panel_container_style)
	theme.set_stylebox(&"panel", &"Panel", panel_style)

	theme.set_type_variation(&"HeroCard", &"PanelContainer")
	var hero_style: StyleBoxFlat = _make_rounded_box(
		surface, hero_radius, ink, OUTLINE_W, OUTLINE_W, drop, 1, Vector2(0.0, DROP_Y + 2.0)
	)
	_set_content_margins(hero_style, 24.0, 22.0, 24.0, 22.0)
	theme.set_stylebox(&"panel", &"HeroCard", hero_style)

	theme.set_type_variation(&"PillPanel", &"PanelContainer")
	var pill_style: StyleBoxFlat = _make_rounded_box(
		surface, pill_radius, ink, OUTLINE_W, OUTLINE_W, drop, 1, Vector2(0.0, DROP_Y - 2.0)
	)
	_set_content_margins(pill_style, 18.0, 8.0, 18.0, 8.0)
	theme.set_stylebox(&"panel", &"PillPanel", pill_style)


func _configure_slider(theme: Theme, day: Dictionary[String, Color]) -> void:
	var track: StyleBoxFlat = _make_slider_box(day["surface"], day["ink"])
	var fill: StyleBoxFlat = _make_slider_box(day["primary"], day["ink"])
	var fill_hi: StyleBoxFlat = _make_slider_box(day["primary"].lightened(0.08), day["ink"])

	theme.set_stylebox(&"slider", &"HSlider", track)
	theme.set_stylebox(&"grabber_area", &"HSlider", fill)
	theme.set_stylebox(&"grabber_area_highlight", &"HSlider", fill_hi)

	# Kit paw grabber picture (saved inside the theme as an ImageTexture).
	var paw_path: String = "res://assets/art/ui/kit/slider_grabber_paw.png"
	if ResourceLoader.exists(paw_path):
		var raw: Texture2D = load(paw_path) as Texture2D
		var img: Image = raw.get_image() if raw != null else null
		if img != null and not img.is_empty():
			img = img.duplicate() as Image
			if img.is_compressed():
				img.decompress()
			img.convert(Image.FORMAT_RGBA8)
			img.resize(44, 44, Image.INTERPOLATE_LANCZOS)
			var knob: ImageTexture = ImageTexture.create_from_image(img)
			theme.set_icon(&"grabber", &"HSlider", knob)
			theme.set_icon(&"grabber_highlight", &"HSlider", knob)
			theme.set_icon(&"grabber_disabled", &"HSlider", knob)


func _make_slider_box(fill: Color, ink: Color) -> StyleBoxFlat:
	var box: StyleBoxFlat = StyleBoxFlat.new()
	box.bg_color = fill
	_set_corner_radius(box, UI_TOKENS_SCRIPT.R_PILL)
	box.corner_detail = 8
	box.anti_aliasing = true
	box.anti_aliasing_size = 1.0
	_set_border_widths(box, 2, 2, 2, 2)
	box.border_color = ink
	_set_content_margins(box, 9.0, 9.0, 9.0, 9.0)
	return box


func _configure_scrollbars(theme: Theme, day: Dictionary[String, Color]) -> void:
	var track: StyleBoxFlat = StyleBoxFlat.new()
	track.draw_center = false
	_set_content_margins(track, 3.0, 3.0, 3.0, 3.0)

	var bs: Color = day["border_strong"]
	var grabber: StyleBoxFlat = _make_pill_grabber(Color(bs.r, bs.g, bs.b, 0.55))
	var grabber_hi: StyleBoxFlat = _make_pill_grabber(Color(bs.r, bs.g, bs.b, 0.72))
	var grabber_pr: StyleBoxFlat = _make_pill_grabber(Color(bs.r, bs.g, bs.b, 0.86))

	for bar_type: StringName in [&"VScrollBar", &"HScrollBar"]:
		theme.set_stylebox(&"scroll", bar_type, track)
		theme.set_stylebox(&"scroll_focus", bar_type, track)
		theme.set_stylebox(&"grabber", bar_type, grabber)
		theme.set_stylebox(&"grabber_highlight", bar_type, grabber_hi)
		theme.set_stylebox(&"grabber_pressed", bar_type, grabber_pr)


func _make_pill_grabber(col: Color) -> StyleBoxFlat:
	var box: StyleBoxFlat = StyleBoxFlat.new()
	box.bg_color = col
	_set_corner_radius(box, UI_TOKENS_SCRIPT.R_PILL)
	box.corner_detail = 8
	box.anti_aliasing = true
	box.anti_aliasing_size = 1.0
	_set_content_margins(box, 3.0, 3.0, 3.0, 3.0)
	return box


func _make_rounded_box(
	bg_color: Color,
	radius: int,
	border_color: Color,
	side_width: int,
	bottom_width: int,
	shadow_color: Color,
	shadow_size: int,
	shadow_offset: Vector2
) -> StyleBoxFlat:
	var box: StyleBoxFlat = StyleBoxFlat.new()
	box.bg_color = bg_color
	_set_corner_radius(box, radius)
	box.corner_detail = CORNER_DETAIL
	box.anti_aliasing = true
	box.anti_aliasing_size = 1.0
	_set_border_widths(box, side_width, side_width, side_width, bottom_width)
	box.border_color = border_color
	box.shadow_color = shadow_color
	box.shadow_size = shadow_size
	box.shadow_offset = shadow_offset
	return box


func _set_corner_radius(box: StyleBoxFlat, radius: int) -> void:
	box.corner_radius_top_left = radius
	box.corner_radius_top_right = radius
	box.corner_radius_bottom_right = radius
	box.corner_radius_bottom_left = radius


func _set_border_widths(box: StyleBoxFlat, left: int, top: int, right: int, bottom: int) -> void:
	box.border_width_left = left
	box.border_width_top = top
	box.border_width_right = right
	box.border_width_bottom = bottom


func _set_content_margins(box: StyleBoxFlat, left: float, top: float, right: float, bottom: float) -> void:
	box.content_margin_left = left
	box.content_margin_top = top
	box.content_margin_right = right
	box.content_margin_bottom = bottom


func _set_expand_margins(box: StyleBoxFlat, margin: float) -> void:
	box.expand_margin_left = margin
	box.expand_margin_top = margin
	box.expand_margin_right = margin
	box.expand_margin_bottom = margin
