extends SceneTree

const PALETTE_SCRIPT: GDScript = preload("res://scripts/autoload/palette.gd")
const FONT_SEMIBOLD_PATH: String = "res://assets/fonts/Nunito-SemiBold.ttf"
const FONT_BOLD_PATH: String = "res://assets/fonts/Nunito-Bold.ttf"

const OUTPUT_PATH: String = "res://ui/theme/main_theme.tres"
const DEFAULT_FONT_SIZE: int = 34
const BUTTON_CORNER_RADIUS: int = 28
const BUTTON_MIN_HEIGHT: float = 96.0
const BUTTON_MARGIN_X: float = 36.0
const BUTTON_MIN_MARGIN_Y: float = 26.0
const PANEL_CORNER_RADIUS: int = 32
const PANEL_CONTENT_MARGIN: float = 24.0
const CORNER_DETAIL: int = 12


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
	var day: Dictionary = PALETTE_SCRIPT.DAY
	var cream: Color = Color("#FFF9EE")
	var brown: Color = day["text"]
	var outline: Color = Color("#4A3B32")

	var theme: Theme = Theme.new()
	var semi_font: Font = ResourceLoader.load(FONT_SEMIBOLD_PATH) as Font if ResourceLoader.exists(FONT_SEMIBOLD_PATH) else null
	var bold_font: Font = ResourceLoader.load(FONT_BOLD_PATH) as Font if ResourceLoader.exists(FONT_BOLD_PATH) else semi_font
	if semi_font != null:
		theme.default_font = semi_font
	theme.default_font_size = DEFAULT_FONT_SIZE

	var vertical_margin: float = _compute_button_vertical_margin(bold_font)
	_configure_button(theme, cream, brown, outline, vertical_margin, bold_font)
	_configure_label(theme, cream, brown, semi_font)
	_configure_panels(theme, cream, brown, outline)

	return theme


func _compute_button_vertical_margin(font: Font) -> float:
	var fallback_font: Font = font if font != null else ThemeDB.fallback_font
	var line_height: float = 0.0
	if fallback_font != null:
		line_height = fallback_font.get_height(DEFAULT_FONT_SIZE)
	if line_height <= 0.0:
		line_height = float(DEFAULT_FONT_SIZE) * 1.35
	return maxf(BUTTON_MIN_MARGIN_Y, ceilf((BUTTON_MIN_HEIGHT - line_height) * 0.5))


func _configure_button(theme: Theme, cream: Color, brown: Color, outline: Color, margin_y: float, bold_font: Font) -> void:
	var normal_style: StyleBoxFlat = _make_rounded_box(
		cream,
		BUTTON_CORNER_RADIUS,
		outline,
		3,
		Color(brown.r, brown.g, brown.b, 0.22),
		6,
		Vector2(0.0, 4.0)
	)
	_set_content_margins(normal_style, BUTTON_MARGIN_X, margin_y, BUTTON_MARGIN_X, margin_y)

	var hover_style: StyleBoxFlat = _make_rounded_box(
		cream.lightened(0.03),
		BUTTON_CORNER_RADIUS,
		outline,
		3,
		Color(brown.r, brown.g, brown.b, 0.25),
		7,
		Vector2(0.0, 5.0)
	)
	_set_content_margins(hover_style, BUTTON_MARGIN_X, margin_y, BUTTON_MARGIN_X, margin_y)

	var pressed_style: StyleBoxFlat = _make_rounded_box(
		cream.lerp(brown, 0.08),
		BUTTON_CORNER_RADIUS,
		outline,
		3,
		Color(brown.r, brown.g, brown.b, 0.14),
		2,
		Vector2(0.0, 1.0)
	)
	_set_content_margins(pressed_style, BUTTON_MARGIN_X, margin_y, BUTTON_MARGIN_X, margin_y)

	var disabled_style: StyleBoxFlat = _make_rounded_box(
		Color(cream.r, cream.g, cream.b, 0.62),
		BUTTON_CORNER_RADIUS,
		Color(outline.r, outline.g, outline.b, 0.45),
		3,
		Color(brown.r, brown.g, brown.b, 0.0),
		0,
		Vector2.ZERO
	)
	_set_content_margins(disabled_style, BUTTON_MARGIN_X, margin_y, BUTTON_MARGIN_X, margin_y)

	var focus_style: StyleBoxFlat = StyleBoxFlat.new()
	focus_style.draw_center = false
	_set_corner_radius(focus_style, BUTTON_CORNER_RADIUS)
	focus_style.corner_detail = CORNER_DETAIL
	focus_style.anti_aliasing = true
	focus_style.anti_aliasing_size = 1.0
	_set_border_width(focus_style, 3)
	focus_style.border_color = Color(brown.r, brown.g, brown.b, 0.45)
	_set_expand_margins(focus_style, 3.0)

	theme.set_stylebox("normal", "Button", normal_style)
	theme.set_stylebox("hover", "Button", hover_style)
	theme.set_stylebox("pressed", "Button", pressed_style)
	theme.set_stylebox("hover_pressed", "Button", pressed_style.duplicate() as StyleBoxFlat)
	theme.set_stylebox("disabled", "Button", disabled_style)
	theme.set_stylebox("focus", "Button", focus_style)

	var pressed_text: Color = brown.darkened(0.12)
	var disabled_text: Color = Color(brown.r, brown.g, brown.b, 0.45)

	theme.set_color("font_color", "Button", brown)
	theme.set_color("font_hover_color", "Button", brown)
	theme.set_color("font_pressed_color", "Button", pressed_text)
	theme.set_color("font_hover_pressed_color", "Button", pressed_text)
	theme.set_color("font_focus_color", "Button", brown)
	theme.set_color("font_disabled_color", "Button", disabled_text)
	theme.set_color("font_outline_color", "Button", cream)

	theme.set_color("icon_normal_color", "Button", Color.WHITE)
	theme.set_color("icon_hover_color", "Button", Color.WHITE)
	theme.set_color("icon_pressed_color", "Button", Color(0.95, 0.95, 0.95, 1.0))
	theme.set_color("icon_hover_pressed_color", "Button", Color(0.95, 0.95, 0.95, 1.0))
	theme.set_color("icon_focus_color", "Button", Color.WHITE)
	theme.set_color("icon_disabled_color", "Button", Color(1.0, 1.0, 1.0, 0.45))

	theme.set_constant("h_separation", "Button", 12)
	theme.set_constant("align_to_largest_stylebox", "Button", 1)
	theme.set_font_size("font_size", "Button", DEFAULT_FONT_SIZE)
	if bold_font != null:
		theme.set_font("font", "Button", bold_font)


func _configure_label(theme: Theme, cream: Color, brown: Color, semi_font: Font) -> void:
	theme.set_color("font_color", "Label", brown)
	theme.set_color("font_shadow_color", "Label", Color(brown.r, brown.g, brown.b, 0.0))
	theme.set_color("font_outline_color", "Label", cream)
	theme.set_font_size("font_size", "Label", DEFAULT_FONT_SIZE)
	if semi_font != null:
		theme.set_font("font", "Label", semi_font)


func _configure_panels(theme: Theme, cream: Color, brown: Color, outline: Color) -> void:
	var panel_container_style: StyleBoxFlat = _make_rounded_box(
		cream,
		PANEL_CORNER_RADIUS,
		outline,
		3,
		Color(brown.r, brown.g, brown.b, 0.18),
		8,
		Vector2(0.0, 5.0)
	)
	_set_content_margins(
		panel_container_style,
		PANEL_CONTENT_MARGIN,
		PANEL_CONTENT_MARGIN,
		PANEL_CONTENT_MARGIN,
		PANEL_CONTENT_MARGIN
	)

	var panel_style: StyleBoxFlat = _make_rounded_box(
		cream,
		PANEL_CORNER_RADIUS,
		outline,
		3,
		Color(brown.r, brown.g, brown.b, 0.18),
		8,
		Vector2(0.0, 5.0)
	)

	theme.set_stylebox("panel", "PanelContainer", panel_container_style)
	theme.set_stylebox("panel", "Panel", panel_style)


func _make_rounded_box(
	bg_color: Color,
	radius: int,
	border_color: Color,
	border_width: int,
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
	_set_border_width(box, border_width)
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


func _set_border_width(box: StyleBoxFlat, width: int) -> void:
	box.border_width_left = width
	box.border_width_top = width
	box.border_width_right = width
	box.border_width_bottom = width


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
