class_name SleepProgress
extends Control

## Cozy sleeping-cat progress indicator for Uykucu Kediler (Sleepy Cats).
## Uses the painted sleep_track / sleep_fill pill textures with sleep_cat riding
## the end of the animated fill (falling back to procedural vector art when
## ArtAssets returns null), plus localized sleeping count text (e.g. "3 / 7 asleep").
## Adapts to day/night Palette updates, locale changes, reduce_motion, and safe areas.

const PaletteScript = preload("res://scripts/autoload/palette.gd")
const SafeAreaContainerScript = preload("res://scripts/ui/safe_area_container.gd")
const THEME_PATH: String = "res://ui/theme/main_theme.tres"

const MIN_HEIGHT: float = 48.0
const BAR_HEIGHT: float = 44.0
const BAR_TRACK_HEIGHT: float = 26.0
const CAT_HEIGHT: float = 40.0
const GLYPH_SIZE: Vector2 = Vector2(40.0, 34.0)
const LABEL_FONT_SIZE: int = 22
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
		_bar.set_all_asleep(total_count > 0 and sleeping_count >= total_count)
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
	var prev_sleeping: int = sleeping_count
	total_count = maxi(0, total)
	sleeping_count = clampi(sleeping, 0, total_count)
	progress_ratio = float(sleeping_count) / float(total_count) if total_count > 0 else 0.0

	var all_done: bool = total_count > 0 and sleeping_count >= total_count
	_refresh_texts()
	if _bar != null:
		_bar.set_all_asleep(all_done)
		if sleeping_count > prev_sleeping and is_inside_tree() and not _should_reduce_motion():
			_bar.play_cat_hop()
	if _cat_glyph != null:
		_cat_glyph.all_asleep = all_done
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
	_bar.custom_minimum_size = Vector2(BAR_MIN_WIDTH, BAR_HEIGHT if _bar.has_cat_art() else BAR_TRACK_HEIGHT)
	_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_row.add_child(_bar)

	# Hide the procedural left glyph when the painted sleep_cat rides the progress bar.
	_cat_glyph.visible = not _bar.has_cat_art()

	progress_label = Label.new()
	progress_label.name = "ProgressLabel"
	progress_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	progress_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	progress_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	progress_label.add_theme_font_override(&"font", UiTokens.font(&"bold"))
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
		progress_label.add_theme_font_override(&"font", UiTokens.font(&"bold"))
		progress_label.add_theme_color_override("font_color", text_col)

	if _bar != null:
		var z_col_bar: Color = _palette_color("lamp") if is_night else positive_col
		_bar.apply_colors(grid_col, positive_col, border_col, sheen_col, is_night, z_col_bar)

	if _cat_glyph != null:
		_cat_glyph.visible = not (_bar != null and _bar.has_cat_art())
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

	const _REF_TRACK_PX: int = 26

	var _ratio: float = 0.0
	var _all_asleep: bool = false
	var _track_box: StyleBoxFlat = StyleBoxFlat.new()
	var _fill_box: StyleBoxFlat = StyleBoxFlat.new()
	var _sheen_color: Color = Color(1.0, 1.0, 1.0, 0.25)
	var _z_color: Color = Color("#7BC47F")

	var _track_raw: Texture2D = null
	var _fill_raw: Texture2D = null
	var _cat_raw: Texture2D = null
	var _track_style: StyleBoxTexture = null
	var _fill_style: StyleBoxTexture = null
	var _cat_tex: Texture2D = null
	var _cat_modulate: Color = Color.WHITE
	var _hop_tween: Tween = null
	var _cat_hop: float = 0.0:
		set(value):
			if not is_equal_approx(_cat_hop, value):
				_cat_hop = value
				queue_redraw()
	var _cat_scale: float = 1.0:
		set(value):
			if not is_equal_approx(_cat_scale, value):
				_cat_scale = value
				queue_redraw()

	func _init() -> void:
		_configure_box(_track_box, Color.TRANSPARENT, Color.TRANSPARENT, 2)
		_configure_box(_fill_box, Color.TRANSPARENT, Color.TRANSPARENT, 0)
		_load_pack_textures()

	func _exit_tree() -> void:
		_kill_hop_tween()

	func has_cat_art() -> bool:
		return _cat_raw != null

	func set_ratio(new_ratio: float) -> void:
		_ratio = clampf(new_ratio, 0.0, 1.0)
		queue_redraw()

	func set_all_asleep(done: bool) -> void:
		if _all_asleep != done:
			_all_asleep = done
			queue_redraw()

	func play_cat_hop() -> void:
		if _cat_tex == null or not is_inside_tree():
			return
		_kill_hop_tween()
		_hop_tween = create_tween()
		_hop_tween.set_parallel(true)
		_hop_tween.tween_property(self, "_cat_hop", 5.0, 0.11).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		_hop_tween.tween_property(self, "_cat_scale", 1.12, 0.11).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		_hop_tween.set_parallel(false)
		_hop_tween.set_parallel(true)
		_hop_tween.tween_property(self, "_cat_hop", 0.0, 0.15).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		_hop_tween.tween_property(self, "_cat_scale", 1.0, 0.17).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	func apply_colors(
		track: Color,
		fill: Color,
		border: Color,
		sheen: Color,
		is_night: bool = false,
		z_color: Color = Color("#7BC47F")
	) -> void:
		_configure_box(_track_box, track, border, 2)
		_configure_box(_fill_box, fill, Color(fill.r, fill.g, fill.b, 0.0), 0)
		_sheen_color = sheen
		_z_color = z_color
		_rebuild_pack_styles(is_night)
		queue_redraw()

	func _load_pack_textures() -> void:
		_track_raw = ArtAssets.board_tex("sleep_track")
		_fill_raw = ArtAssets.board_tex("sleep_fill")
		_cat_raw = ArtAssets.board_tex("sleep_cat")
		if _cat_raw != null:
			_cat_tex = ArtAssets.sized_texture(_cat_raw, int(roundf(CAT_HEIGHT * 1.5)), true)

	func _rebuild_pack_styles(is_night: bool) -> void:
		var track_mod: Color = Color(0.56, 0.51, 0.72, 0.94) if is_night else Color.WHITE
		var fill_mod: Color = Color(0.84, 0.92, 0.86, 1.0) if is_night else Color.WHITE
		_cat_modulate = Color(0.92, 0.90, 0.96, 1.0) if is_night else Color.WHITE
		_track_style = _build_pill_style(_track_raw, track_mod)
		_fill_style = _build_pill_style(_fill_raw, fill_mod)

	func _build_pill_style(raw: Texture2D, mod: Color) -> StyleBoxTexture:
		if raw == null:
			return null
		var fitted: Texture2D = ArtAssets.sized_texture(raw, _REF_TRACK_PX, true)
		if fitted == null:
			return null
		var fsz: Vector2 = fitted.get_size()
		if fsz.x <= 1.0 or fsz.y <= 1.0:
			return null
		var mx: float = minf(roundf(fsz.y * 0.46), fsz.x * 0.42)
		var my: float = minf(roundf(fsz.y * 0.24), fsz.y * 0.42)
		return ArtAssets.nine_patch_style(fitted, mx, my, mx, my, false, mod)

	func _kill_hop_tween() -> void:
		if _hop_tween != null and _hop_tween.is_valid():
			_hop_tween.kill()
		_hop_tween = null
		_cat_hop = 0.0
		_cat_scale = 1.0

	func _draw() -> void:
		if size.x < 4.0 or size.y < 4.0:
			return
		if _track_style != null and _fill_style != null:
			_draw_pack_bar()
			return
		_draw_procedural_bar()

	func _draw_pack_bar() -> void:
		var bar_h: float = minf(BAR_TRACK_HEIGHT, size.y)
		var has_cat: bool = _cat_tex != null
		var y_shift: float = 3.0 if (has_cat and size.y > bar_h + 6.0) else 0.0
		var track_y: float = (size.y - bar_h) * 0.5 + y_shift
		var track_rect: Rect2 = Rect2(Vector2(0.0, track_y), Vector2(size.x, bar_h))
		draw_style_box(_track_style, track_rect)

		if _ratio > 0.001:
			var fill_w: float = track_rect.size.x * _ratio
			if fill_w >= bar_h * 0.92:
				draw_style_box(_fill_style, Rect2(track_rect.position, Vector2(fill_w, bar_h)))
			elif fill_w >= 2.0:
				var inset: float = 3.0
				var inner_h: float = maxf(2.0, bar_h - inset * 2.0)
				var cap_d: float = clampf(fill_w, 4.0, inner_h)
				var cap_y: float = track_rect.position.y + (bar_h - cap_d) * 0.5
				var cap_rect: Rect2 = Rect2(Vector2(track_rect.position.x + inset, cap_y), Vector2(cap_d, cap_d))
				_set_radius(_fill_box, maxi(2, int(roundf(cap_d * 0.5))))
				draw_style_box(_fill_box, cap_rect)

		if has_cat:
			var tsz: Vector2 = _cat_tex.get_size()
			var cat_h: float = minf(CAT_HEIGHT, size.y * 0.96) * _cat_scale
			var cat_w: float = cat_h * (tsz.x / maxf(tsz.y, 1.0))
			var fill_end_x: float = track_rect.position.x + track_rect.size.x * _ratio
			var min_cx: float = track_rect.position.x + cat_w * 0.44
			var max_cx: float = maxf(min_cx, track_rect.end.x - cat_w * 0.44)
			var cx: float = clampf(fill_end_x, min_cx, max_cx)
			var cy: float = track_rect.position.y + bar_h * 0.40 - _cat_hop
			var cat_rect: Rect2 = Rect2(Vector2(cx - cat_w * 0.5, cy - cat_h * 0.5), Vector2(cat_w, cat_h))
			ArtAssets.draw_contain(self, _cat_tex, cat_rect, _cat_modulate)
			if _all_asleep:
				var z_center: Vector2 = Vector2(minf(size.x - 6.0, cat_rect.end.x + 2.0), maxf(8.0, cat_rect.position.y + 6.0))
				UiDraw.draw_z(self, z_center, 10.0, _z_color, 1.8)

	func _draw_procedural_bar() -> void:
		var bar_h: float = minf(BAR_TRACK_HEIGHT, size.y)
		var track_y: float = (size.y - bar_h) * 0.5
		var track_rect: Rect2 = Rect2(Vector2(0.0, track_y), Vector2(size.x, bar_h))
		var radius: int = maxi(4, int(round(bar_h * 0.5)))
		_set_radius(_track_box, radius)
		draw_style_box(_track_box, track_rect)

		var inset: float = 2.0
		var inner: Rect2 = Rect2(
			Vector2(track_rect.position.x + inset, track_rect.position.y + inset),
			Vector2(maxf(0.0, track_rect.size.x - inset * 2.0), maxf(0.0, track_rect.size.y - inset * 2.0))
		)
		var fill_w: float = inner.size.x * _ratio
		if fill_w < 2.0 or inner.size.y < 2.0:
			return

		var fill_rect: Rect2
		if fill_w < inner.size.y:
			# Keep tiny fill cleanly nested inside the rounded left cap of the track.
			var cap_d: float = fill_w
			var cap_y: float = inner.position.y + (inner.size.y - cap_d) * 0.5
			fill_rect = Rect2(Vector2(inner.position.x, cap_y), Vector2(cap_d, cap_d))
		else:
			fill_rect = Rect2(inner.position, Vector2(fill_w, inner.size.y))

		var fill_r: int = maxi(2, int(round(minf(fill_rect.size.x, fill_rect.size.y) * 0.5)))
		_set_radius(_fill_box, fill_r)
		draw_style_box(_fill_box, fill_rect)

		if fill_rect.size.x >= inner.size.y + 6.0:
			var sheen_y: float = fill_rect.position.y + fill_rect.size.y * 0.28
			var pad_x: float = fill_rect.size.y * 0.45
			draw_line(
				Vector2(fill_rect.position.x + pad_x, sheen_y),
				Vector2(fill_rect.end.x - pad_x, sheen_y),
				_sheen_color,
				2.0,
				true
			)

	func _configure_box(box: StyleBoxFlat, bg: Color, border: Color, border_w: int) -> void:
		box.bg_color = bg
		box.border_color = border
		box.border_width_left = border_w
		box.border_width_top = border_w
		box.border_width_right = border_w
		box.border_width_bottom = border_w
		box.corner_detail = 12
		box.anti_aliasing = true
		box.anti_aliasing_size = 1.0

	func _set_radius(box: StyleBoxFlat, radius: int) -> void:
		box.corner_radius_top_left = radius
		box.corner_radius_top_right = radius
		box.corner_radius_bottom_right = radius
		box.corner_radius_bottom_left = radius


class _SleepingCatGlyph extends Control:

	var all_asleep: bool = false
	var _fur: Color = Color.TRANSPARENT
	var _ink: Color = Color.TRANSPARENT
	var _cheek: Color = Color.TRANSPARENT
	var _z_col: Color = Color.TRANSPARENT
	var _positive: Color = Color.TRANSPARENT

	func apply_colors(fur: Color, ink: Color, cheek: Color, z_color: Color, positive: Color) -> void:
		_fur = fur
		_ink = ink
		_cheek = cheek
		_z_col = z_color
		_positive = positive
		queue_redraw()

	func _draw() -> void:
		var s: float = minf(size.x, size.y)
		if s < 12.0:
			return

		var cx: float = size.x * 0.42
		var cy: float = size.y * 0.58
		var rx: float = s * 0.34
		var ry: float = s * 0.28
		var lw: float = clampf(s * 0.055, 1.4, 2.2)

		var head_center: Vector2 = Vector2(cx, cy)

		# Small soft triangle ears behind the head oval.
		var left_ear: PackedVector2Array = PackedVector2Array([
			head_center + Vector2(-rx * 0.85, -ry * 0.20),
			head_center + Vector2(-rx * 0.72, -ry * 1.35),
			head_center + Vector2(-rx * 0.12, -ry * 0.78),
		])
		var right_ear: PackedVector2Array = PackedVector2Array([
			head_center + Vector2(rx * 0.12, -ry * 0.78),
			head_center + Vector2(rx * 0.72, -ry * 1.35),
			head_center + Vector2(rx * 0.85, -ry * 0.20),
		])
		draw_colored_polygon(left_ear, _fur)
		draw_colored_polygon(right_ear, _fur)
		draw_polyline(_close_poly(left_ear), _ink, lw, true)
		draw_polyline(_close_poly(right_ear), _ink, lw, true)

		# Round cozy cat head.
		var head_pts: PackedVector2Array = _ellipse_points(head_center, rx, ry, 24)
		draw_colored_polygon(head_pts, _fur)
		draw_polyline(_close_poly(head_pts), _ink, lw, true)

		# Rosy sleepy cheeks.
		var blush: Color = Color(_cheek.r, _cheek.g, _cheek.b, 0.55)
		draw_circle(head_center + Vector2(-rx * 0.54, ry * 0.22), rx * 0.17, blush)
		draw_circle(head_center + Vector2(rx * 0.54, ry * 0.22), rx * 0.17, blush)

		# Closed peaceful curved sleeping eyes.
		var eye_rx: float = rx * 0.22
		var eye_ry: float = ry * 0.18
		for side: float in [-1.0, 1.0]:
			var ec: Vector2 = head_center + Vector2(side * rx * 0.36, -ry * 0.04)
			var arc_pts: PackedVector2Array = PackedVector2Array()
			for i: int in range(9):
				var ang: float = lerpf(0.22, PI - 0.22, float(i) / 8.0)
				arc_pts.append(ec + Vector2(cos(ang) * eye_rx, sin(ang) * eye_ry))
			draw_polyline(arc_pts, _ink, lw * 0.9, true)

		# Tiny pink nose dot.
		draw_circle(head_center + Vector2(0.0, ry * 0.24), maxf(s * 0.04, 1.2), _cheek)

		# Tiny floating "z" beside the head.
		var font: Font = ThemeDB.fallback_font
		if font != null:
			var z_size: int = maxi(11, int(round(s * 0.40)))
			var z_pos: Vector2 = Vector2(cx + rx * 0.85, cy - ry * 0.60)
			var z_draw_col: Color = _positive if all_asleep else _z_col
			draw_string(font, z_pos, "z", HORIZONTAL_ALIGNMENT_LEFT, -1.0, z_size, z_draw_col)

	func _ellipse_points(center: Vector2, rx: float, ry: float, segments: int) -> PackedVector2Array:
		var pts: PackedVector2Array = PackedVector2Array()
		pts.resize(segments)
		for i: int in range(segments):
			var ang: float = float(i) / float(segments) * TAU
			pts[i] = center + Vector2(cos(ang) * rx, sin(ang) * ry)
		return pts

	func _close_poly(pts: PackedVector2Array) -> PackedVector2Array:
		var closed: PackedVector2Array = pts.duplicate()
		if not closed.is_empty():
			closed.append(closed[0])
		return closed
