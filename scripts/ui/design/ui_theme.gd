class_name UiTheme
extends RefCounted

## Redesign Stage 1: Cached StyleBoxFlat builders, tactile pillow button styling, press-scale
## feedback, slider/scrollbar themes, and screen backdrop wiring.
## Repeated calls allocate zero new StyleBoxFlat or ImageTexture resources for the same state.

const _PaletteScript = preload("res://scripts/autoload/palette.gd")

const _CORNER_DETAIL: int = 12
const _SLIDER_KNOB_SIZE: int = 28
const _META_VARIANT: StringName = &"ui_variant"
const _META_PRESS_FEEL: StringName = &"_ui_press_feel"
const _META_PRESS_TWEEN: StringName = &"_ui_press_tween"

enum Variant {
	PRIMARY,
	ACCENT,
	SECONDARY,
	CHIP_IDLE,
	CHIP_ACTIVE,
	DANGER_GHOST,
}

static var _button_cache: Dictionary[String, StyleBoxFlat] = {}
static var _card_cache: Dictionary[String, StyleBoxFlat] = {}
static var _slider_knob_cache: Dictionary[int, ImageTexture] = {}
static var _slider_box_cache: Dictionary[String, StyleBoxFlat] = {}
static var _scroll_box_cache: Dictionary[String, StyleBoxFlat] = {}


## Returns a cached StyleBoxFlat for a button variant and state
## (&"normal", &"hover", &"pressed", &"disabled", &"focus").
static func button_box(variant: int, state: StringName) -> StyleBoxFlat:
	var norm_state: StringName = _normalize_button_state(state)
	var night: bool = UiTokens.is_night()
	var hc: bool = UiTokens.high_contrast()
	var cache_key: String = "%d|%s|%d|%d" % [variant, String(norm_state), 1 if night else 0, 1 if hc else 0]
	if _button_cache.has(cache_key):
		return _button_cache[cache_key]
	var box: StyleBoxFlat = _build_button_box(variant, norm_state, night, hc)
	_button_cache[cache_key] = box
	return box


## Applies cached pillow button styles, bold Nunito font, variant colours, minimum touch height,
## and press-scale feedback to a Button. Safe and idempotent to call again on theme changes.
static func apply_button(
	btn: Button,
	variant: int = Variant.SECONDARY,
	font_size: int = UiTokens.TYPE_H2
) -> void:
	if btn == null:
		return
	var pressed_box: StyleBoxFlat = button_box(variant, &"pressed")
	btn.add_theme_stylebox_override(&"normal", button_box(variant, &"normal"))
	btn.add_theme_stylebox_override(&"hover", button_box(variant, &"hover"))
	btn.add_theme_stylebox_override(&"pressed", pressed_box)
	btn.add_theme_stylebox_override(&"hover_pressed", pressed_box)
	btn.add_theme_stylebox_override(&"disabled", button_box(variant, &"disabled"))
	btn.add_theme_stylebox_override(&"focus", button_box(variant, &"focus"))

	btn.add_theme_font_override(&"font", UiTokens.font(&"bold"))
	btn.add_theme_font_size_override(&"font_size", font_size)

	var night: bool = UiTokens.is_night()
	var txt: Color = _variant_text_color(variant, night)
	var pressed_txt: Color = txt.darkened(0.08)
	var disabled_txt: Color = Color(txt.r, txt.g, txt.b, 0.50)

	btn.add_theme_color_override(&"font_color", txt)
	btn.add_theme_color_override(&"font_hover_color", txt)
	btn.add_theme_color_override(&"font_pressed_color", pressed_txt)
	btn.add_theme_color_override(&"font_hover_pressed_color", pressed_txt)
	btn.add_theme_color_override(&"font_focus_color", txt)
	btn.add_theme_color_override(&"font_disabled_color", disabled_txt)

	btn.add_theme_color_override(&"icon_normal_color", txt)
	btn.add_theme_color_override(&"icon_hover_color", txt)
	btn.add_theme_color_override(&"icon_pressed_color", pressed_txt)
	btn.add_theme_color_override(&"icon_hover_pressed_color", pressed_txt)
	btn.add_theme_color_override(&"icon_focus_color", txt)
	btn.add_theme_color_override(&"icon_disabled_color", disabled_txt)

	var target_h: float = float(UiTokens.BTN_H)
	if variant == Variant.PRIMARY:
		target_h = float(UiTokens.BTN_PRIMARY_H)
	elif variant == Variant.CHIP_IDLE or variant == Variant.CHIP_ACTIVE:
		target_h = float(UiTokens.CHIP_H)
	if btn.custom_minimum_size.y < target_h:
		btn.custom_minimum_size = Vector2(btn.custom_minimum_size.x, target_h)

	attach_press_feel(btn)
	btn.set_meta(_META_VARIANT, variant)


## Returns a cached StyleBoxFlat for a card kind
## (&"card", &"hero", &"inset", &"pill", &"popup", &"toast").
static func card_box(kind: StringName = &"card") -> StyleBoxFlat:
	var norm_kind: StringName = _normalize_card_kind(kind)
	var night: bool = UiTokens.is_night()
	var hc: bool = UiTokens.high_contrast()
	var cache_key: String = "%s|%d|%d" % [String(norm_kind), 1 if night else 0, 1 if hc else 0]
	if _card_cache.has(cache_key):
		return _card_cache[cache_key]
	var box: StyleBoxFlat = _build_card_box(norm_kind, hc)
	_card_cache[cache_key] = box
	return box


## Applies a cached card StyleBoxFlat to a Panel / PanelContainer Control.
static func apply_card(panel: Control, kind: StringName = &"card") -> void:
	if panel == null:
		return
	panel.add_theme_stylebox_override(&"panel", card_box(kind))


## Applies Nunito font weight, logical size, and semantic Palette colour to a Label.
static func apply_label(
	label: Label,
	size: int,
	weight: StringName = &"body",
	color_key: String = "text"
) -> void:
	if label == null:
		return
	label.add_theme_font_override(&"font", UiTokens.font(weight))
	label.add_theme_font_size_override(&"font_size", size)
	var col: Color = UiTokens.color(color_key)
	if color_key == "text_muted" and UiTokens.high_contrast():
		col = col.lerp(UiTokens.color("text"), 0.5)
	label.add_theme_color_override(&"font_color", col)


## Attaches tactile press-scale feedback (0.96 down / 1.0 TRANS_BACK up, centred pivot) once per
## button. No-op when reduce_motion is active or the button is disabled.
static func attach_press_feel(btn: BaseButton) -> void:
	if btn == null:
		return
	if btn.has_meta(_META_PRESS_FEEL):
		return
	btn.set_meta(_META_PRESS_FEEL, true)
	btn.button_down.connect(_on_press_down.bind(btn))
	btn.button_up.connect(_on_press_up.bind(btn))
	btn.mouse_exited.connect(_on_press_up.bind(btn))


## Applies a cached code-drawn 28x28 knob ImageTexture and 12 px rounded track to a Slider.
static func apply_slider(slider: Slider) -> void:
	if slider == null:
		return
	var night: bool = UiTokens.is_night()
	var hc: bool = UiTokens.high_contrast()
	var knob: ImageTexture = _slider_knob_texture(night, hc)
	slider.add_theme_icon_override(&"grabber", knob)
	slider.add_theme_icon_override(&"grabber_highlight", knob)
	slider.add_theme_icon_override(&"grabber_disabled", knob)
	slider.add_theme_stylebox_override(&"slider", _slider_stylebox(&"track", night, hc))
	slider.add_theme_stylebox_override(&"grabber_area", _slider_stylebox(&"fill", night, hc))
	slider.add_theme_stylebox_override(&"grabber_area_highlight", _slider_stylebox(&"fill_hi", night, hc))


## Applies a slim 6 px rounded pill grabber and transparent track to a ScrollContainer's scrollbars.
static func apply_scroll(scroll: ScrollContainer) -> void:
	if scroll == null:
		return
	var night: bool = UiTokens.is_night()
	var hc: bool = UiTokens.high_contrast()
	var track: StyleBoxFlat = _scroll_stylebox(&"track", night, hc)
	var grabber: StyleBoxFlat = _scroll_stylebox(&"grabber", night, hc)
	var grabber_hi: StyleBoxFlat = _scroll_stylebox(&"grabber_hi", night, hc)
	var grabber_pr: StyleBoxFlat = _scroll_stylebox(&"grabber_pr", night, hc)

	var vbar: VScrollBar = scroll.get_v_scroll_bar()
	if vbar != null:
		vbar.custom_minimum_size = Vector2(6.0, vbar.custom_minimum_size.y)
		vbar.add_theme_stylebox_override(&"scroll", track)
		vbar.add_theme_stylebox_override(&"scroll_focus", track)
		vbar.add_theme_stylebox_override(&"grabber", grabber)
		vbar.add_theme_stylebox_override(&"grabber_highlight", grabber_hi)
		vbar.add_theme_stylebox_override(&"grabber_pressed", grabber_pr)

	var hbar: HScrollBar = scroll.get_h_scroll_bar()
	if hbar != null:
		hbar.custom_minimum_size = Vector2(hbar.custom_minimum_size.x, 6.0)
		hbar.add_theme_stylebox_override(&"scroll", track)
		hbar.add_theme_stylebox_override(&"scroll_focus", track)
		hbar.add_theme_stylebox_override(&"grabber", grabber)
		hbar.add_theme_stylebox_override(&"grabber_highlight", grabber_hi)
		hbar.add_theme_stylebox_override(&"grabber_pressed", grabber_pr)


## Sets the screen backdrop ColorRect colour to Palette "bg" (preserving layout/color tests)
## and attaches the cached storybook vertical-gradient + warm glow ShaderMaterial from UiDraw.
static func apply_screen_backdrop(rect: ColorRect) -> void:
	if rect == null:
		return
	rect.color = UiTokens.color("bg")
	rect.material = UiDraw.backdrop_material(UiTokens.is_night())


## Clears all cached StyleBoxFlat and ImageTexture instances.
static func clear_cache() -> void:
	_button_cache.clear()
	_card_cache.clear()
	_slider_knob_cache.clear()
	_slider_box_cache.clear()
	_scroll_box_cache.clear()


# --- Internal Helpers ----------------------------------------------------------------------------

static func _normalize_button_state(state: StringName) -> StringName:
	if state == &"hover_pressed":
		return &"pressed"
	if state == &"normal" or state == &"hover" or state == &"pressed" or state == &"disabled" or state == &"focus":
		return state
	return &"normal"


static func _normalize_card_kind(kind: StringName) -> StringName:
	if (
		kind == &"card"
		or kind == &"hero"
		or kind == &"inset"
		or kind == &"pill"
		or kind == &"popup"
		or kind == &"toast"
	):
		return kind
	return &"card"


static func _variant_fill(variant: int, night: bool) -> Color:
	match variant:
		Variant.PRIMARY:
			return UiTokens.color("positive")
		Variant.ACCENT:
			return UiTokens.color("accent")
		Variant.SECONDARY, Variant.DANGER_GHOST:
			return UiTokens.color("surface")
		Variant.CHIP_IDLE:
			return UiTokens.color("surface_alt")
		Variant.CHIP_ACTIVE:
			var surface: Color = UiTokens.color("surface")
			if night:
				# Night: a warm honey tint (mint looked grey on the indigo cards); the lamp border marks it too.
				return surface.lerp(UiTokens.color("accent"), 0.34)
			return surface.lerp(_blanket_color(1), 0.45)
		_:
			return UiTokens.color("surface")


static func _variant_text_color(variant: int, night: bool) -> Color:
	match variant:
		Variant.PRIMARY:
			return UiTokens.color("on_positive")
		Variant.ACCENT:
			if night:
				var day_colors: Dictionary[String, Color] = _PaletteScript.DAY
				return day_colors["text"]
			return UiTokens.color("text")
		Variant.DANGER_GHOST:
			return UiTokens.color("warning")
		_:
			return UiTokens.color("text")


static func _build_button_box(variant: int, state: StringName, night: bool, hc: bool) -> StyleBoxFlat:
	var is_chip: bool = variant == Variant.CHIP_IDLE or variant == Variant.CHIP_ACTIVE
	var radius: int = UiTokens.R_SM if is_chip else UiTokens.R_LG

	if state == &"focus":
		var focus_box: StyleBoxFlat = StyleBoxFlat.new()
		focus_box.draw_center = false
		_set_radius(focus_box, radius)
		focus_box.corner_detail = _CORNER_DETAIL
		focus_box.anti_aliasing = true
		focus_box.anti_aliasing_size = 1.0
		_set_borders(focus_box, 3, 3, 3, 3)
		focus_box.border_color = UiTokens.color("lamp") if night else UiTokens.color("accent")
		focus_box.expand_margin_left = 3.0
		focus_box.expand_margin_top = 3.0
		focus_box.expand_margin_right = 3.0
		focus_box.expand_margin_bottom = 3.0
		return focus_box

	var fill: Color = _variant_fill(variant, night)
	var side_w: int = 3 if hc else 2
	var lip_dark: float = 0.26 if night else 0.18
	var border_col: Color
	if variant == Variant.DANGER_GHOST:
		border_col = UiTokens.color("warning")
	elif variant == Variant.CHIP_ACTIVE and night:
		border_col = UiTokens.color("lamp")
	elif hc or variant == Variant.CHIP_ACTIVE:
		border_col = UiTokens.color("border_strong")
	else:
		border_col = fill.darkened(lip_dark)

	var shadow_col: Color = UiTokens.color("shadow")
	var margin_x: float = 12.0 if is_chip else 24.0
	var margin_top: float = 8.0 if is_chip else 14.0
	var margin_bottom: float = 12.0 if is_chip else 18.0

	var box: StyleBoxFlat = StyleBoxFlat.new()
	_set_radius(box, radius)
	box.corner_detail = _CORNER_DETAIL
	box.anti_aliasing = true
	box.anti_aliasing_size = 1.0

	match state:
		&"hover":
			box.bg_color = fill.lightened(0.04)
			_set_borders(box, side_w, side_w, side_w, 6)
			box.border_color = border_col
			box.shadow_color = shadow_col
			box.shadow_size = 12
			box.shadow_offset = Vector2(0.0, 6.0)
			_set_margins(box, margin_x, margin_top, margin_x, margin_bottom)
		&"pressed":
			box.bg_color = fill.darkened(0.08)
			_set_borders(box, side_w, side_w, side_w, side_w)
			box.border_color = border_col
			box.shadow_color = shadow_col
			box.shadow_size = 2
			box.shadow_offset = Vector2(0.0, 1.0)
			_set_margins(box, margin_x, margin_top + 3.0, margin_x, maxf(2.0, margin_bottom - 3.0))
		&"disabled":
			var dis_fill: Color = fill.lerp(UiTokens.color("surface_alt"), 0.45)
			dis_fill.a = 0.62
			box.bg_color = dis_fill
			_set_borders(box, side_w, side_w, side_w, side_w)
			box.border_color = Color(border_col.r, border_col.g, border_col.b, 0.55)
			box.shadow_color = Color(shadow_col.r, shadow_col.g, shadow_col.b, 0.0)
			box.shadow_size = 0
			box.shadow_offset = Vector2.ZERO
			_set_margins(box, margin_x, margin_top, margin_x, margin_bottom)
		_:
			box.bg_color = fill
			_set_borders(box, side_w, side_w, side_w, 6)
			box.border_color = border_col
			box.shadow_color = shadow_col
			box.shadow_size = 10
			box.shadow_offset = Vector2(0.0, 5.0)
			_set_margins(box, margin_x, margin_top, margin_x, margin_bottom)
	return box


static func _build_card_box(kind: StringName, hc: bool) -> StyleBoxFlat:
	var box: StyleBoxFlat = StyleBoxFlat.new()
	box.corner_detail = _CORNER_DETAIL
	box.anti_aliasing = true
	box.anti_aliasing_size = 1.0

	var side_w: int = 3 if hc else 2
	var border_col: Color = UiTokens.color("border_strong") if hc else UiTokens.color("border")
	var shadow_col: Color = UiTokens.color("shadow")

	match kind:
		&"hero":
			box.bg_color = UiTokens.color("surface")
			_set_radius(box, UiTokens.R_XL)
			_set_borders(box, side_w, side_w, side_w, 4)
			box.border_color = border_col
			box.shadow_color = shadow_col
			box.shadow_size = 14
			box.shadow_offset = Vector2(0.0, 6.0)
			_set_margins(box, 24.0, 22.0, 24.0, 22.0)
		&"inset":
			box.bg_color = UiTokens.color("surface_alt")
			_set_radius(box, UiTokens.R_MD)
			_set_borders(box, side_w, side_w, side_w, side_w)
			box.border_color = border_col
			box.shadow_color = Color(shadow_col.r, shadow_col.g, shadow_col.b, 0.0)
			box.shadow_size = 0
			box.shadow_offset = Vector2.ZERO
			_set_margins(box, 16.0, 14.0, 16.0, 14.0)
		&"pill":
			box.bg_color = UiTokens.color("surface")
			_set_radius(box, UiTokens.R_PILL)
			_set_borders(box, side_w, side_w, side_w, 3)
			box.border_color = border_col
			box.shadow_color = shadow_col
			box.shadow_size = 6
			box.shadow_offset = Vector2(0.0, 3.0)
			_set_margins(box, 18.0, 8.0, 18.0, 8.0)
		&"popup":
			box.bg_color = UiTokens.color("surface")
			_set_radius(box, UiTokens.R_XL)
			_set_borders(box, side_w, side_w, side_w, 4)
			box.border_color = UiTokens.color("border_strong")
			box.shadow_color = shadow_col
			box.shadow_size = 22
			box.shadow_offset = Vector2(0.0, 10.0)
			_set_margins(box, 28.0, 26.0, 28.0, 26.0)
		&"toast":
			box.bg_color = UiTokens.color("surface")
			_set_radius(box, UiTokens.R_PILL)
			_set_borders(box, side_w, side_w, side_w, 3)
			box.border_color = UiTokens.color("border_strong")
			box.shadow_color = shadow_col
			box.shadow_size = 12
			box.shadow_offset = Vector2(0.0, 5.0)
			_set_margins(box, 24.0, 12.0, 24.0, 12.0)
		_:
			box.bg_color = UiTokens.color("surface")
			_set_radius(box, UiTokens.R_LG)
			_set_borders(box, side_w, side_w, side_w, 3)
			box.border_color = border_col
			box.shadow_color = shadow_col
			box.shadow_size = 10
			box.shadow_offset = Vector2(0.0, 4.0)
			_set_margins(box, 20.0, 18.0, 20.0, 18.0)
	return box


static func _slider_knob_texture(night: bool, hc: bool) -> ImageTexture:
	var key: int = (1 if night else 0) * 2 + (1 if hc else 0)
	if _slider_knob_cache.has(key):
		return _slider_knob_cache[key]

	var fill_col: Color = UiTokens.color("text") if night else UiTokens.color("surface")
	var ring_col: Color
	if hc:
		ring_col = UiTokens.color("border_strong")
	elif night:
		ring_col = UiTokens.color("bg")
	else:
		ring_col = UiTokens.color("text").lerp(UiTokens.color("border_strong"), 0.35)
	var shadow_col: Color = UiTokens.color("shadow")

	var img: Image = Image.create_empty(_SLIDER_KNOB_SIZE, _SLIDER_KNOB_SIZE, false, Image.FORMAT_RGBA8)
	var center: Vector2 = Vector2(14.0, 13.0)
	var shadow_center: Vector2 = Vector2(14.0, 15.0)
	var highlight_center: Vector2 = Vector2(11.5, 10.2)
	var outer_r: float = 11.0
	var inner_r: float = 8.0 if hc else 8.8

	for y: int in _SLIDER_KNOB_SIZE:
		var py: float = float(y) + 0.5
		for x: int in _SLIDER_KNOB_SIZE:
			var px: float = float(x) + 0.5
			var pos: Vector2 = Vector2(px, py)
			var s_dist: float = pos.distance_to(shadow_center)
			var s_cov: float = clampf((12.2 - s_dist) / 2.6, 0.0, 1.0)
			var col: Color = Color(shadow_col.r, shadow_col.g, shadow_col.b, shadow_col.a * s_cov)

			var dist: float = pos.distance_to(center)
			var outer_cov: float = clampf(outer_r + 0.5 - dist, 0.0, 1.0)
			if outer_cov > 0.0:
				var inner_cov: float = clampf(inner_r + 0.5 - dist, 0.0, 1.0)
				var body: Color = ring_col.lerp(fill_col, inner_cov)
				if inner_cov > 0.0:
					var h_dist: float = pos.distance_to(highlight_center)
					var h_cov: float = clampf((3.4 - h_dist) / 2.2, 0.0, 1.0) * inner_cov * 0.45
					body = body.lerp(Color.WHITE, h_cov)
				var fg: Color = Color(body.r, body.g, body.b, outer_cov)
				col = col.blend(fg)
			img.set_pixel(x, y, col)

	var tex: ImageTexture = ImageTexture.create_from_image(img)
	_slider_knob_cache[key] = tex
	return tex


static func _slider_stylebox(part: StringName, night: bool, hc: bool) -> StyleBoxFlat:
	var key: String = "%s|%d|%d" % [String(part), 1 if night else 0, 1 if hc else 0]
	if _slider_box_cache.has(key):
		return _slider_box_cache[key]

	var box: StyleBoxFlat = StyleBoxFlat.new()
	_set_radius(box, 6)
	box.corner_detail = 8
	box.anti_aliasing = true
	box.anti_aliasing_size = 1.0
	_set_margins(box, 6.0, 6.0, 6.0, 6.0)

	match part:
		&"fill":
			box.bg_color = UiTokens.color("positive")
		&"fill_hi":
			box.bg_color = UiTokens.color("positive").lightened(0.08)
		_:
			box.bg_color = UiTokens.color("surface_alt")
			var bw: int = 2 if hc else 1
			_set_borders(box, bw, bw, bw, bw)
			box.border_color = UiTokens.color("border_strong") if hc else UiTokens.color("border")

	_slider_box_cache[key] = box
	return box


static func _scroll_stylebox(part: StringName, night: bool, hc: bool) -> StyleBoxFlat:
	var key: String = "%s|%d|%d" % [String(part), 1 if night else 0, 1 if hc else 0]
	if _scroll_box_cache.has(key):
		return _scroll_box_cache[key]

	var box: StyleBoxFlat = StyleBoxFlat.new()
	_set_radius(box, UiTokens.R_PILL)
	box.corner_detail = 8
	box.anti_aliasing = true
	box.anti_aliasing_size = 1.0
	_set_margins(box, 3.0, 3.0, 3.0, 3.0)

	if part == &"track":
		box.draw_center = false
	else:
		var base: Color = UiTokens.color("border_strong")
		var alpha: float = 0.80 if hc else 0.55
		if part == &"grabber_hi":
			alpha = 0.90 if hc else 0.72
		elif part == &"grabber_pr":
			alpha = 0.96 if hc else 0.86
		box.bg_color = Color(base.r, base.g, base.b, alpha)

	_scroll_box_cache[key] = box
	return box


static func _on_press_down(btn: BaseButton) -> void:
	if not is_instance_valid(btn) or not btn.is_inside_tree():
		return
	if btn.disabled or not UiTokens.motion_enabled():
		return
	btn.pivot_offset = btn.size * 0.5
	_kill_press_tween(btn)
	var tw: Tween = btn.create_tween()
	tw.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(btn, "scale", Vector2(0.96, 0.96), UiTokens.DUR_PRESS_DOWN)
	btn.set_meta(_META_PRESS_TWEEN, tw)


static func _on_press_up(btn: BaseButton) -> void:
	if not is_instance_valid(btn) or not btn.is_inside_tree():
		return
	var active_tween: bool = false
	if btn.has_meta(_META_PRESS_TWEEN):
		var old_tw: Tween = btn.get_meta(_META_PRESS_TWEEN) as Tween
		active_tween = old_tw != null and old_tw.is_running()
	if btn.scale.is_equal_approx(Vector2.ONE) and not active_tween:
		return
	btn.pivot_offset = btn.size * 0.5
	_kill_press_tween(btn)
	if not UiTokens.motion_enabled():
		btn.scale = Vector2.ONE
		return
	var tw: Tween = btn.create_tween()
	tw.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(btn, "scale", Vector2.ONE, UiTokens.DUR_PRESS_UP)
	btn.set_meta(_META_PRESS_TWEEN, tw)


static func _kill_press_tween(btn: BaseButton) -> void:
	if not btn.has_meta(_META_PRESS_TWEEN):
		return
	var existing: Tween = btn.get_meta(_META_PRESS_TWEEN) as Tween
	if existing != null and existing.is_valid():
		existing.kill()
	btn.remove_meta(_META_PRESS_TWEEN)


static func _blanket_color(index: int) -> Color:
	var loop: MainLoop = Engine.get_main_loop()
	if loop is SceneTree:
		var tree: SceneTree = loop as SceneTree
		if tree.root != null:
			var pal: Node = tree.root.get_node_or_null(^"Palette")
			if pal != null and pal.has_method("blanket_color"):
				return pal.call("blanket_color", index) as Color
	var blankets: Array[Color] = _PaletteScript.BLANKETS
	if blankets.is_empty():
		return Color.WHITE
	return blankets[posmod(index, blankets.size())]


static func _set_radius(box: StyleBoxFlat, radius: int) -> void:
	box.corner_radius_top_left = radius
	box.corner_radius_top_right = radius
	box.corner_radius_bottom_right = radius
	box.corner_radius_bottom_left = radius


static func _set_borders(box: StyleBoxFlat, left: int, top: int, right: int, bottom: int) -> void:
	box.border_width_left = left
	box.border_width_top = top
	box.border_width_right = right
	box.border_width_bottom = bottom


static func _set_margins(box: StyleBoxFlat, left: float, top: float, right: float, bottom: float) -> void:
	box.content_margin_left = left
	box.content_margin_top = top
	box.content_margin_right = right
	box.content_margin_bottom = bottom
