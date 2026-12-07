class_name SleepProgress
extends Control

## Cozy sleeping-cat progress indicator for Uykucu Kediler (Sleepy Cats).
## Displays a small sleeping-cat glyph, an animated rounded pill bar
## (Palette "grid" track, Palette "positive" fill), and localized sleeping
## count text (e.g. "3 / 7 asleep"). Adapts to day/night Palette updates,
## locale changes, reduce_motion, and device safe areas.

const PaletteScript = preload("res://scripts/autoload/palette.gd")
const ArtAssetsScript = preload("res://scripts/core/art_assets.gd")
const SafeAreaContainerScript = preload("res://scripts/ui/safe_area_container.gd")
const THEME_PATH: String = "res://ui/theme/main_theme.tres"

const MIN_HEIGHT: float = 44.0
const BAR_HEIGHT: float = 22.0
const GLYPH_SIZE: Vector2 = Vector2(40.0, 34.0)
const LABEL_FONT_SIZE: int = 24
const TWEEN_DURATION: float = 0.25
const STANDALONE_H_PADDING: int = 16
const BAR_MIN_WIDTH: float = 96.0

var sleeping_count: int = 0
var total_count: int = 0
var progress_ratio: float = 0.0
var progress_label: Label = null

var _ui_built: bool = false
var _safe_margin: MarginContainer = null
var _row: HBoxContainer = null
var _cat_glyph: _SleepingCatGlyph = null
var _bar: _RoundedProgressBar = null
var _fill_tween: Tween = null
var _display_ratio: float = 0.0:
	set(value):
		var clamped: float = clampf(value, 0.0, 1.0)
		if not is_equal_approx(_display_ratio, clamped):
			_display_ratio = clamped
			if _bar != null:
				_bar.set_ratio(_display_ratio)


func _init() -> void:
	custom_minimum_size = Vector2(0.0, MIN_HEIGHT)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ready() -> void:
	custom_minimum_size = Vector2(0.0, maxf(custom_minimum_size.y, MIN_HEIGHT))
	if theme == null and ResourceLoader.exists(THEME_PATH):
		theme = load(THEME_PATH) as Theme

	_ensure_ui()
	_connect_signals()
	_apply_safe_area_margins()
	_apply_palette()
	_refresh_texts()
	if _bar != null:
		_bar.set_ratio(_display_ratio)
	if _cat_glyph != null:
		_cat_glyph.all_asleep = total_count > 0 and sleeping_count >= total_count
		_cat_glyph.queue_redraw()


func _exit_tree() -> void:
	_kill_fill_tween()
	_disconnect_signals()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_refresh_texts()
	elif what == NOTIFICATION_APPLICATION_RESUMED and is_inside_tree():
		_apply_safe_area_margins()


func set_progress(sleeping: int, total: int) -> void:
	_ensure_ui()
	total_count = maxi(0, total)
	sleeping_count = clampi(sleeping, 0, total_count)
	progress_ratio = float(sleeping_count) / float(total_count) if total_count > 0 else 0.0

	_refresh_texts()
	if _cat_glyph != null:
		_cat_glyph.all_asleep = total_count > 0 and sleeping_count >= total_count
		_cat_glyph.queue_redraw()

	_animate_fill(progress_ratio)


func _ensure_ui() -> void:
	if _ui_built:
		return
	_ui_built = true

	_safe_margin = MarginContainer.new()
	_safe_margin.name = "SafeMargin"
	_safe_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_safe_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_safe_margin)

	_row = HBoxContainer.new()
	_row.name = "ProgressRow"
	_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_row.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_row.add_theme_constant_override("separation", 12)
	_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_safe_margin.add_child(_row)

	_cat_glyph = _SleepingCatGlyph.new()
	_cat_glyph.name = "SleepingCatGlyph"
	_cat_glyph.custom_minimum_size = GLYPH_SIZE
	_cat_glyph.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_cat_glyph.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_row.add_child(_cat_glyph)

	_bar = _RoundedProgressBar.new()
	_bar.name = "ProgressBar"
	_bar.custom_minimum_size = Vector2(BAR_MIN_WIDTH, BAR_HEIGHT)
	_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_row.add_child(_bar)

	progress_label = Label.new()
	progress_label.name = "ProgressLabel"
	progress_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	progress_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	progress_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	progress_label.add_theme_font_size_override("font_size", LABEL_FONT_SIZE)
	progress_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_row.add_child(progress_label)


func _connect_signals() -> void:
	var palette_node: Node = _get_palette()
	if palette_node != null and palette_node.has_signal("theme_changed"):
		if not palette_node.is_connected("theme_changed", _on_theme_changed):
			palette_node.connect("theme_changed", _on_theme_changed)

	var vp: Viewport = get_viewport()
	if vp != null and not vp.size_changed.is_connected(_on_viewport_size_changed):
		vp.size_changed.connect(_on_viewport_size_changed)


func _disconnect_signals() -> void:
	var palette_node: Node = _get_palette()
	if palette_node != null and palette_node.has_signal("theme_changed"):
		if palette_node.is_connected("theme_changed", _on_theme_changed):
			palette_node.disconnect("theme_changed", _on_theme_changed)

	var vp: Viewport = get_viewport()
	if vp != null and vp.size_changed.is_connected(_on_viewport_size_changed):
		vp.size_changed.disconnect(_on_viewport_size_changed)


func _animate_fill(target_ratio: float) -> void:
	_kill_fill_tween()
	if not is_inside_tree() or _should_reduce_motion():
		_display_ratio = target_ratio
		if _bar != null:
			_bar.set_ratio(_display_ratio)
		return

	_fill_tween = create_tween()
	_fill_tween.tween_property(self, "_display_ratio", target_ratio, TWEEN_DURATION) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func _kill_fill_tween() -> void:
	if _fill_tween != null and _fill_tween.is_valid():
		_fill_tween.kill()
	_fill_tween = null


func _refresh_texts() -> void:
	if progress_label == null:
		return
	progress_label.text = _format_progress_text(sleeping_count, total_count)


func _format_progress_text(sleeping: int, total: int) -> String:
	var pattern: String = tr("SLEEPING_PROGRESS")
	if pattern.count("%d") >= 2 or pattern.count("%s") >= 2:
		return pattern % [sleeping, total]
	return "%d / %d" % [sleeping, total]


func _apply_palette() -> void:
	var is_night: bool = _is_night_mode()
	var bg_col: Color = _palette_color("bg")
	var text_col: Color = _palette_color("text")
	var grid_col: Color = _palette_color("grid")
	var positive_col: Color = _palette_color("positive")
	var border_col: Color = grid_col.lightened(0.16) if is_night else grid_col.darkened(0.10)
	var sheen_col: Color = Color(1.0, 1.0, 1.0, 0.18 if is_night else 0.28)

	if progress_label != null:
		progress_label.add_theme_color_override("font_color", text_col)

	if _bar != null:
		_bar.apply_colors(grid_col, positive_col, border_col, sheen_col)

	if _cat_glyph != null:
		var fur_col: Color = _palette_blanket_color(4)
		var cheek_col: Color = _palette_blanket_color(5)
		var face_ink: Color = bg_col if is_night else text_col
		var z_col: Color = _palette_color("lamp") if is_night else text_col
		_cat_glyph.apply_colors(fur_col, face_ink, cheek_col, z_col, positive_col)


func _apply_safe_area_margins() -> void:
	if _safe_margin == null:
		return
	if _has_safe_area_ancestor():
		_set_margins(0, 0, 0, 0)
		return

	var left_m: int = STANDALONE_H_PADDING
	var top_m: int = 0
	var right_m: int = STANDALONE_H_PADDING
	var bottom_m: int = 0

	var vp: Viewport = get_viewport()
	if vp != null:
		var vp_size: Vector2 = vp.get_visible_rect().size
		var safe_area: Rect2i = DisplayServer.get_display_safe_area()
		var screen_size: Vector2i = DisplayServer.screen_get_size()
		if vp_size.x > 0.0 and vp_size.y > 0.0 and safe_area.has_area() and screen_size.x > 0 and screen_size.y > 0:
			var is_mobile: bool = OS.has_feature("ios") or OS.has_feature("android") or OS.has_feature("mobile")
			if is_mobile:
				var sx: float = vp_size.x / float(screen_size.x)
				var sy: float = vp_size.y / float(screen_size.y)
				left_m += ceili(float(maxi(0, safe_area.position.x)) * sx)
				top_m += ceili(float(maxi(0, safe_area.position.y)) * sy)
				right_m += ceili(float(maxi(0, screen_size.x - safe_area.end.x)) * sx)
				bottom_m += ceili(float(maxi(0, screen_size.y - safe_area.end.y)) * sy)
			else:
				var win_rect: Rect2i = Rect2i(DisplayServer.window_get_position(), DisplayServer.window_get_size())
				if win_rect.has_area():
					var clipped: Rect2i = safe_area.intersection(win_rect)
					if clipped.has_area():
						var sx: float = vp_size.x / float(win_rect.size.x)
						var sy: float = vp_size.y / float(win_rect.size.y)
						left_m += ceili(float(maxi(0, clipped.position.x - win_rect.position.x)) * sx)
						top_m += ceili(float(maxi(0, clipped.position.y - win_rect.position.y)) * sy)
						right_m += ceili(float(maxi(0, win_rect.end.x - clipped.end.x)) * sx)
						bottom_m += ceili(float(maxi(0, win_rect.end.y - clipped.end.y)) * sy)

	_set_margins(left_m, top_m, right_m, bottom_m)


func _set_margins(left: int, top: int, right: int, bottom: int) -> void:
	_safe_margin.add_theme_constant_override("margin_left", left)
	_safe_margin.add_theme_constant_override("margin_top", top)
	_safe_margin.add_theme_constant_override("margin_right", right)
	_safe_margin.add_theme_constant_override("margin_bottom", bottom)


func _has_safe_area_ancestor() -> bool:
	var ancestor: Node = get_parent()
	while ancestor != null:
		if ancestor is SafeAreaContainerScript:
			return true
		ancestor = ancestor.get_parent()
	return false


func _on_theme_changed(_is_night: bool) -> void:
	_apply_palette()


func _on_viewport_size_changed() -> void:
	_apply_safe_area_margins()


func _should_reduce_motion() -> bool:
	if not is_inside_tree():
		return false
	var sm: Node = get_node_or_null("/root/SaveManager")
	if sm != null and sm.has_method("get_value"):
		return bool(sm.call("get_value", "settings.reduce_motion", false))
	return false


func _get_palette() -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null("/root/Palette")


func _is_night_mode() -> bool:
	var palette_node: Node = _get_palette()
	if palette_node != null and palette_node.has_method("is_night"):
		return bool(palette_node.call("is_night"))
	return false


func _palette_color(key: String) -> Color:
	var palette_node: Node = _get_palette()
	if palette_node != null and palette_node.has_method("color"):
		var col: Variant = palette_node.call("color", key)
		if col is Color:
			return col as Color
	var day_dict: Dictionary = PaletteScript.DAY
	if day_dict.has(key):
		var day_col: Variant = day_dict[key]
		if day_col is Color:
			return day_col as Color
	var night_dict: Dictionary = PaletteScript.NIGHT
	if night_dict.has(key):
		var night_col: Variant = night_dict[key]
		if night_col is Color:
			return night_col as Color
	return Color.WHITE


func _palette_blanket_color(index: int) -> Color:
	var palette_node: Node = _get_palette()
	if palette_node != null and palette_node.has_method("blanket_color"):
		var col: Variant = palette_node.call("blanket_color", index)
		if col is Color:
			return col as Color
	var blankets: Array = PaletteScript.BLANKETS
	var idx: int = posmod(index, blankets.size())
	var fallback_col: Variant = blankets[idx]
	if fallback_col is Color:
		return fallback_col as Color
	return Color.WHITE


class _RoundedProgressBar extends Control:

	var _ratio: float = 0.0
	var _track_tint: Color = Color.WHITE
	var _fill_tint: Color = Color.WHITE

	func set_ratio(new_ratio: float) -> void:
		_ratio = clampf(new_ratio, 0.0, 1.0)
		queue_redraw()

	func apply_colors(track: Color, fill: Color, _border: Color, _sheen: Color) -> void:
		# Keep natural cream/green art in Day, gently harmonize in Night.
		_track_tint = Color(0.74, 0.70, 0.86, 1.0) if track.get_luminance() < 0.45 else Color.WHITE
		_fill_tint = Color(0.95, 1.0, 0.96, 1.0) if fill.get_luminance() < 0.55 else Color.WHITE
		queue_redraw()

	func _draw() -> void:
		if size.x < 4.0 or size.y < 4.0:
			return
		var h_px: int = clampi(roundi(size.y), 14, 36)
		var track_raw: Texture2D = ArtAssetsScript.board_tex("sleep_track")
		var fill_raw: Texture2D = ArtAssetsScript.board_tex("sleep_fill")
		if track_raw != null:
			var track_tex: Texture2D = ArtAssetsScript.sized_texture(track_raw, h_px, true)
			var cap_x: float = minf(float(h_px) * 0.55, size.x * 0.45)
			var sb_t: StyleBoxTexture = ArtAssetsScript.nine_patch_style(track_tex, cap_x, 3.0, cap_x, 3.0, false, _track_tint)
			if sb_t != null:
				draw_style_box(sb_t, Rect2(Vector2.ZERO, size))
		var inset: float = 2.0
		var inner_w: float = maxf(0.0, size.x - inset * 2.0) * _ratio
		var inner_h: float = maxf(0.0, size.y - inset * 2.0)
		if fill_raw != null and inner_w >= 4.0 and inner_h >= 2.0:
			var fill_tex: Texture2D = ArtAssetsScript.sized_texture(fill_raw, maxi(10, roundi(inner_h)), true)
			var fw: float = minf(maxf(inner_w, inner_h), size.x - inset * 2.0)
			var fcap: float = minf(inner_h * 0.5, fw * 0.45)
			var sb_f: StyleBoxTexture = ArtAssetsScript.nine_patch_style(fill_tex, fcap, 2.0, fcap, 2.0, false, _fill_tint)
			if sb_f != null:
				draw_style_box(sb_f, Rect2(Vector2(inset, inset), Vector2(fw, inner_h)))


class _SleepingCatGlyph extends Control:

	var all_asleep: bool = false

	func apply_colors(_fur: Color, _ink: Color, _cheek: Color, _z_color: Color, _positive: Color) -> void:
		queue_redraw()

	func _draw() -> void:
		var s: float = minf(size.x, size.y)
		if s < 12.0:
			return
		var cat_tex: Texture2D = ArtAssetsScript.board_tex("sleep_cat")
		if cat_tex != null:
			ArtAssetsScript.draw_contain(self, cat_tex, Rect2(Vector2.ZERO, size))
		if all_asleep:
			var z_tex: Texture2D = ArtAssetsScript.vfx("zzz_1")
			if z_tex != null:
				var z_rect: Rect2 = Rect2(Vector2(size.x * 0.55, -size.y * 0.14), Vector2(size.x * 0.52, size.y * 0.52))
				ArtAssetsScript.draw_contain(self, z_tex, z_rect)
