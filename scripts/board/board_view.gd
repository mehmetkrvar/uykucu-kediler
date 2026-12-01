class_name BoardView
extends Control

## Visual renderer for a Shikaku cat puzzle board.
## Draws the rounded board floor, grid lines, potted-plant obstacles,
## patterned pastel blankets, and drag preview rect in _draw().
## CatView child Controls are positioned over their cells so cats draw on top.

const BoardLayoutScript = preload("res://scripts/board/board_layout.gd")
const CatViewScript = preload("res://scripts/board/cat_view.gd")
const BoardStateScript = preload("res://scripts/core/board_state.gd")
const LevelDataScript = preload("res://scripts/core/level_data.gd")
const CatDataScript = preload("res://scripts/core/cat_data.gd")
const BlanketScript = preload("res://scripts/core/blanket.gd")
const DragLogicScript = preload("res://scripts/core/drag_logic.gd")
const RuleCheckerScript = preload("res://scripts/core/rule_checker.gd")

signal layout_changed

const INNER_PADDING: float = 12.0
const BLANKET_INSET: float = 3.0
const FLOOR_CORNER_RADIUS: float = 18.0
const BLANKET_CORNER_RADIUS: float = 14.0
const PATTERN_COUNT: int = 6

var state: BoardStateScript = null
var layout: BoardLayoutScript = null
var high_contrast_grid: bool = false:
	set(value):
		if high_contrast_grid != value:
			high_contrast_grid = value
			queue_redraw()
var preview_rect: Rect2i = Rect2i():
	set(value):
		if preview_rect != value:
			preview_rect = value
			queue_redraw()
var _preview_status: int = DragLogicScript.Status.OK
var preview_status: int:
	get:
		return _preview_status
	set(value):
		if _preview_status != value:
			_preview_status = value
			queue_redraw()
var preview_valid: bool:
	get:
		return _preview_status != DragLogicScript.Status.BLOCKED
	set(value):
		var mapped: int = DragLogicScript.Status.OK if value else DragLogicScript.Status.BLOCKED
		if _preview_status != mapped:
			_preview_status = mapped
			queue_redraw()

var _cat_views: Dictionary[Vector2i, CatViewScript] = {}


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_PASS


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_PASS
	if not resized.is_connected(_on_resized):
		resized.connect(_on_resized)
	var palette_node: Node = _get_palette()
	if palette_node != null and palette_node.has_signal("theme_changed"):
		if not palette_node.theme_changed.is_connected(_on_theme_changed):
			palette_node.theme_changed.connect(_on_theme_changed)
	if state != null:
		_recompute_layout()


func _exit_tree() -> void:
	if state != null and state.changed.is_connected(_on_state_changed):
		state.changed.disconnect(_on_state_changed)
	var palette_node: Node = _get_palette()
	if palette_node != null and palette_node.has_signal("theme_changed"):
		if palette_node.theme_changed.is_connected(_on_theme_changed):
			palette_node.theme_changed.disconnect(_on_theme_changed)


func set_board(s: BoardStateScript) -> void:
	if state != null and state.changed.is_connected(_on_state_changed):
		state.changed.disconnect(_on_state_changed)

	for pos: Vector2i in _cat_views.keys():
		var old_view: CatViewScript = _cat_views[pos]
		if is_instance_valid(old_view):
			remove_child(old_view)
			old_view.queue_free()
	_cat_views.clear()

	state = s
	if state == null or state.level == null:
		layout = null
		queue_redraw()
		return

	if not state.changed.is_connected(_on_state_changed):
		state.changed.connect(_on_state_changed)

	for cat_data: CatDataScript in state.level.cats:
		var cv: CatViewScript = CatViewScript.new()
		cv.name = "Cat_%d_%d" % [cat_data.pos.x, cat_data.pos.y]
		cv.setup(cat_data)
		add_child(cv)
		_cat_views[cat_data.pos] = cv

	_recompute_layout()


func cat_view_at(p: Vector2i) -> CatViewScript:
	if _cat_views.has(p):
		return _cat_views[p]
	return null


func cell_center_local(c: Vector2i) -> Vector2:
	if layout == null:
		return Vector2.ZERO
	return layout.cell_rect(c).get_center()


func _on_resized() -> void:
	_recompute_layout()


func _on_state_changed() -> void:
	queue_redraw()


func _on_theme_changed(_is_night: bool) -> void:
	queue_redraw()


func _recompute_layout() -> void:
	if state == null or state.level == null:
		return
	var avail_size: Vector2 = Vector2(
		maxf(size.x - INNER_PADDING * 2.0, 0.0),
		maxf(size.y - INNER_PADDING * 2.0, 0.0)
	)
	var available: Rect2 = Rect2(Vector2(INNER_PADDING, INNER_PADDING), avail_size)
	layout = BoardLayoutScript.fit(Vector2i(state.level.width, state.level.height), available)
	_position_cat_views()
	layout_changed.emit()
	queue_redraw()


func _position_cat_views() -> void:
	if layout == null:
		return
	for pos: Vector2i in _cat_views.keys():
		var cv: CatViewScript = _cat_views[pos]
		if is_instance_valid(cv):
			var r: Rect2 = layout.cell_rect(pos)
			cv.position = r.position
			cv.size = r.size
			cv.queue_redraw()


func _get_palette() -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null("/root/Palette")


func _palette_color(key: String, fallback: Color) -> Color:
	var palette_node: Node = _get_palette()
	if palette_node != null and palette_node.has_method("color"):
		return palette_node.call("color", key) as Color
	return fallback


func _palette_blanket_color(index: int) -> Color:
	var palette_node: Node = _get_palette()
	if palette_node != null and palette_node.has_method("blanket_color"):
		return palette_node.call("blanket_color", index) as Color
	return Color("#FFB49A")


func _is_night_mode() -> bool:
	var palette_node: Node = _get_palette()
	if palette_node != null and palette_node.has_method("is_night"):
		return bool(palette_node.call("is_night"))
	return false


func _outline_color() -> Color:
	var palette_node: Node = _get_palette()
	if palette_node != null:
		var day_dict: Variant = palette_node.get("DAY")
		if day_dict is Dictionary and (day_dict as Dictionary).has("text"):
			return (day_dict as Dictionary)["text"] as Color
	return Color("#4A3B32")


func _draw() -> void:
	if state == null or state.level == null or layout == null or layout.cell_size <= 0.0:
		return

	var level: LevelDataScript = state.level
	var is_night: bool = _is_night_mode()
	var grid_col: Color = _palette_color("grid", Color("#F3E3CC"))
	var text_col: Color = _palette_color("text", Color("#4A3B32"))
	var outline: Color = _outline_color()

	_draw_floor(level, grid_col, outline, is_night)
	_draw_grid_lines(level, text_col, is_night)
	_draw_obstacles(level, outline, is_night)
	_draw_blankets(outline, text_col, is_night)
	_draw_preview(is_night)


func _has_void_cells(level: LevelDataScript) -> bool:
	for y: int in range(level.height):
		for x: int in range(level.width):
			if level.cell(Vector2i(x, y)) == LevelDataScript.CELL_VOID:
				return true
	return false


func _draw_floor(level: LevelDataScript, grid_col: Color, outline: Color, is_night: bool) -> void:
	var border_col: Color = grid_col.lightened(0.14) if is_night else grid_col.darkened(0.12)
	var shadow_col: Color = Color(outline.r, outline.g, outline.b, 0.16 if is_night else 0.10)
	var radius: float = minf(FLOOR_CORNER_RADIUS, layout.cell_size * 0.25)

	if not _has_void_cells(level):
		var br: Rect2 = layout.board_rect()
		var shadow_pts: PackedVector2Array = _rounded_rect_points(
			Rect2(br.position + Vector2(0.0, 4.0), br.size),
			radius,
			radius,
			radius,
			radius
		)
		draw_colored_polygon(shadow_pts, shadow_col)
		var floor_pts: PackedVector2Array = _rounded_rect_points(br, radius, radius, radius, radius)
		draw_colored_polygon(floor_pts, grid_col)
		draw_polyline(_close_polyline(floor_pts), border_col, 2.0, true)
		return

	# Shaped board with void cells: draw only non-void cells with rounded outer corners.
	for y: int in range(level.height):
		for x: int in range(level.width):
			var p: Vector2i = Vector2i(x, y)
			if level.cell(p) == LevelDataScript.CELL_VOID:
				continue
			var r: Rect2 = layout.cell_rect(p)
			var up_void: bool = level.cell(p + Vector2i(0, -1)) == LevelDataScript.CELL_VOID
			var dn_void: bool = level.cell(p + Vector2i(0, 1)) == LevelDataScript.CELL_VOID
			var lf_void: bool = level.cell(p + Vector2i(-1, 0)) == LevelDataScript.CELL_VOID
			var rt_void: bool = level.cell(p + Vector2i(1, 0)) == LevelDataScript.CELL_VOID
			var r_tl: float = radius if (up_void and lf_void) else 0.0
			var r_tr: float = radius if (up_void and rt_void) else 0.0
			var r_br: float = radius if (dn_void and rt_void) else 0.0
			var r_bl: float = radius if (dn_void and lf_void) else 0.0
			var shadow_pts: PackedVector2Array = _rounded_rect_points(
				Rect2(r.position + Vector2(0.0, 3.0), r.size),
				r_tl,
				r_tr,
				r_br,
				r_bl
			)
			draw_colored_polygon(shadow_pts, shadow_col)

	for y: int in range(level.height):
		for x: int in range(level.width):
			var p: Vector2i = Vector2i(x, y)
			if level.cell(p) == LevelDataScript.CELL_VOID:
				continue
			var r: Rect2 = layout.cell_rect(p)
			var up_void: bool = level.cell(p + Vector2i(0, -1)) == LevelDataScript.CELL_VOID
			var dn_void: bool = level.cell(p + Vector2i(0, 1)) == LevelDataScript.CELL_VOID
			var lf_void: bool = level.cell(p + Vector2i(-1, 0)) == LevelDataScript.CELL_VOID
			var rt_void: bool = level.cell(p + Vector2i(1, 0)) == LevelDataScript.CELL_VOID
			var r_tl: float = radius if (up_void and lf_void) else 0.0
			var r_tr: float = radius if (up_void and rt_void) else 0.0
			var r_br: float = radius if (dn_void and rt_void) else 0.0
			var r_bl: float = radius if (dn_void and lf_void) else 0.0
			var tile_pts: PackedVector2Array = _rounded_rect_points(r, r_tl, r_tr, r_br, r_bl)
			draw_colored_polygon(tile_pts, grid_col)


func _draw_grid_lines(level: LevelDataScript, text_col: Color, is_night: bool) -> void:
	var line_alpha: float = 0.56 if high_contrast_grid else (0.18 if is_night else 0.16)
	var line_w: float = 2.4 if high_contrast_grid else 1.5
	var line_col: Color = Color(text_col.r, text_col.g, text_col.b, line_alpha)

	# Draw interior cell boundaries between pairs of non-void cells.
	for y: int in range(level.height):
		for x: int in range(level.width):
			var p: Vector2i = Vector2i(x, y)
			if level.cell(p) == LevelDataScript.CELL_VOID:
				continue
			var r: Rect2 = layout.cell_rect(p)
			if x + 1 < level.width and level.cell(Vector2i(x + 1, y)) != LevelDataScript.CELL_VOID:
				var vx: float = r.end.x
				draw_line(Vector2(vx, r.position.y), Vector2(vx, r.end.y), line_col, line_w, true)
			if y + 1 < level.height and level.cell(Vector2i(x, y + 1)) != LevelDataScript.CELL_VOID:
				var hy: float = r.end.y
				draw_line(Vector2(r.position.x, hy), Vector2(r.end.x, hy), line_col, line_w, true)


func _draw_obstacles(level: LevelDataScript, outline: Color, is_night: bool) -> void:
	for y: int in range(level.height):
		for x: int in range(level.width):
			var p: Vector2i = Vector2i(x, y)
			if level.cell(p) == LevelDataScript.CELL_OBSTACLE:
				_draw_potted_plant(layout.cell_rect(p), outline, is_night)


func _draw_potted_plant(cell_r: Rect2, outline: Color, is_night: bool) -> void:
	var s: float = minf(cell_r.size.x, cell_r.size.y)
	var cx: float = cell_r.get_center().x
	var top_y: float = cell_r.position.y + (cell_r.size.y - s) * 0.5
	var lw: float = clampf(s * 0.026, 1.4, 2.8)

	# Subtle recessed tile base so obstacle cells feel clearly non-playable.
	var inset_r: Rect2 = cell_r.grow(-4.0)
	var tile_rad: float = minf(10.0, s * 0.14)
	var tile_tint: Color = Color(outline.r, outline.g, outline.b, 0.14 if is_night else 0.065)
	draw_colored_polygon(_rounded_rect_points(inset_r, tile_rad, tile_rad, tile_rad, tile_rad), tile_tint)

	var pot_col: Color = Color("#D98C6C")
	var pot_rim_col: Color = Color("#E59F80")
	var soil_col: Color = Color("#7A5945")
	var leaf_dark: Color = Color("#6CAE75")
	var leaf_light: Color = Color("#8CC98A")
	var bud_col: Color = Color("#FFF0C9")

	if is_night:
		var lamp: Color = Color("#FFD98E")
		pot_col = pot_col.lerp(lamp, 0.08).darkened(0.14)
		pot_rim_col = pot_rim_col.lerp(lamp, 0.08).darkened(0.14)
		leaf_dark = leaf_dark.lerp(lamp, 0.06).darkened(0.16)
		leaf_light = leaf_light.lerp(lamp, 0.08).darkened(0.12)

	# Ground shadow under pot.
	var shadow_col: Color = Color(outline.r, outline.g, outline.b, 0.16)
	draw_colored_polygon(_ellipse_points(Vector2(cx, top_y + s * 0.855), s * 0.23, s * 0.052, 20), shadow_col)

	# Leaf cluster behind pot rim.
	var stem_base: Vector2 = Vector2(cx, top_y + s * 0.56)
	_draw_leaf(stem_base, Vector2(cx - s * 0.24, top_y + s * 0.34), s * 0.115, leaf_dark, outline, lw)
	_draw_leaf(stem_base, Vector2(cx + s * 0.24, top_y + s * 0.34), s * 0.115, leaf_dark, outline, lw)
	_draw_leaf(stem_base, Vector2(cx - s * 0.15, top_y + s * 0.21), s * 0.105, leaf_light, outline, lw)
	_draw_leaf(stem_base, Vector2(cx + s * 0.15, top_y + s * 0.21), s * 0.105, leaf_light, outline, lw)
	_draw_leaf(stem_base, Vector2(cx, top_y + s * 0.15), s * 0.11, leaf_light.lightened(0.08), outline, lw)

	# Tiny warm coral-cream blossom tucked on the right leaf.
	var flower_c: Vector2 = Vector2(cx + s * 0.085, top_y + s * 0.255)
	var petal_r: float = maxf(s * 0.032, 2.0)
	var petal_col: Color = Color("#F8C5CC")
	if is_night:
		petal_col = petal_col.darkened(0.08)
	for i: int in range(5):
		var ang: float = float(i) * (TAU / 5.0) - PI * 0.5
		var pc: Vector2 = flower_c + Vector2(cos(ang), sin(ang)) * (petal_r * 0.85)
		draw_circle(pc, petal_r, petal_col)
		draw_arc(pc, petal_r, 0.0, TAU, 12, outline, maxf(lw * 0.5, 0.9), true)
	draw_circle(flower_c, petal_r * 0.65, bud_col)

	# Soil peek inside top of pot.
	draw_colored_polygon(
		_ellipse_points(Vector2(cx, top_y + s * 0.57), s * 0.18, s * 0.04, 16),
		soil_col
	)

	# Terracotta pot body (tapered trapezoid).
	var pot_top_y: float = top_y + s * 0.61
	var pot_bot_y: float = top_y + s * 0.84
	var pot_pts: PackedVector2Array = PackedVector2Array([
		Vector2(cx - s * 0.19, pot_top_y),
		Vector2(cx + s * 0.19, pot_top_y),
		Vector2(cx + s * 0.14, pot_bot_y),
		Vector2(cx - s * 0.14, pot_bot_y),
	])
	draw_colored_polygon(pot_pts, pot_col)
	# Subtle highlight stripe on left side of pot.
	draw_line(
		Vector2(cx - s * 0.11, pot_top_y + s * 0.04),
		Vector2(cx - s * 0.085, pot_bot_y - s * 0.04),
		pot_rim_col.lightened(0.22),
		maxf(s * 0.032, 2.0),
		true
	)
	draw_polyline(_close_polyline(pot_pts), outline, lw, true)

	# Pot rim lip.
	var rim_r: Rect2 = Rect2(
		Vector2(cx - s * 0.225, top_y + s * 0.545),
		Vector2(s * 0.45, s * 0.082)
	)
	var rim_rad: float = minf(rim_r.size.y * 0.42, 5.0)
	var rim_pts: PackedVector2Array = _rounded_rect_points(rim_r, rim_rad, rim_rad, rim_rad, rim_rad)
	draw_colored_polygon(rim_pts, pot_rim_col)
	draw_polyline(_close_polyline(rim_pts), outline, lw, true)


func _draw_leaf(
	base: Vector2,
	tip: Vector2,
	half_width: float,
	fill: Color,
	outline: Color,
	lw: float
) -> void:
	var dir: Vector2 = tip - base
	var len_val: float = dir.length()
	if len_val < 1.0:
		return
	var u: Vector2 = dir / len_val
	var n: Vector2 = Vector2(-u.y, u.x)

	var pts: PackedVector2Array = PackedVector2Array()
	var segs: int = 8
	for i: int in range(segs + 1):
		var t: float = float(i) / float(segs)
		var bulge: float = sin(t * PI) * half_width
		pts.append(base.lerp(tip, t) + n * bulge)
	for i: int in range(segs - 1, 0, -1):
		var t: float = float(i) / float(segs)
		var bulge: float = sin(t * PI) * half_width
		pts.append(base.lerp(tip, t) - n * bulge)

	draw_colored_polygon(pts, fill)
	draw_line(base.lerp(tip, 0.16), base.lerp(tip, 0.78), fill.darkened(0.20), maxf(lw * 0.65, 1.0), true)
	draw_polyline(_close_polyline(pts), outline, lw, true)


func _draw_blankets(outline: Color, text_col: Color, is_night: bool) -> void:
	for b: BlanketScript in state.blankets:
		if b == null or b.rect.size.x <= 0 or b.rect.size.y <= 0:
			continue
		var raw_r: Rect2 = layout.rect_to_local(b.rect)
		var br: Rect2 = raw_r.grow(-BLANKET_INSET)
		if br.size.x <= 4.0 or br.size.y <= 4.0:
			continue

		var rad: float = minf(BLANKET_CORNER_RADIUS, minf(br.size.x, br.size.y) * 0.24)
		var base_col: Color = _palette_blanket_color(b.color_index)
		var verdict: int = RuleCheckerScript.blanket_verdict(state, b)
		var is_no_cat: bool = verdict == RuleCheckerScript.Verdict.NO_CAT
		var is_multi_cat: bool = verdict == RuleCheckerScript.Verdict.MULTI_CAT
		var fill_col: Color = _desaturate_blanket_color(base_col, is_night) if is_no_cat else base_col

		# Plush soft shadow beneath blanket.
		var shadow_pts: PackedVector2Array = _rounded_rect_points(
			Rect2(br.position + Vector2(0.0, 2.5), br.size),
			rad,
			rad,
			rad,
			rad
		)
		draw_colored_polygon(shadow_pts, Color(outline.r, outline.g, outline.b, 0.16 if is_night else 0.12))

		# Main pastel blanket fill (soft desaturated grey when NO_CAT).
		var blanket_pts: PackedVector2Array = _rounded_rect_points(br, rad, rad, rad, rad)
		var closed_pts: PackedVector2Array = _close_polyline(blanket_pts)
		draw_colored_polygon(blanket_pts, fill_col)

		# Subtle per-color-index pattern clipped neatly inside the blanket.
		var pat_alpha: float = 0.55 if is_no_cat else 1.0
		_draw_blanket_pattern(br, rad, b.color_index, fill_col, is_night, pat_alpha)

		# Subtle quilted inner stitch line.
		var stitch_inset: float = minf(5.5, minf(br.size.x, br.size.y) * 0.12)
		var stitch_r: Rect2 = br.grow(-stitch_inset)
		var stitch_rad: float = maxf(rad - stitch_inset * 0.7, 2.0)
		var stitch_alpha: float = (0.14 if is_night else 0.24) if is_no_cat else (0.22 if is_night else 0.36)
		var stitch_col: Color = Color(1.0, 1.0, 1.0, stitch_alpha)
		_draw_dashed_rounded_rect(stitch_r, stitch_rad, stitch_col, 1.3, 6.0, 5.0)

		# Outer blanket border: 3 px Palette warning border for MULTI_CAT, warm border otherwise.
		if is_multi_cat:
			var warn_col: Color = _palette_color("warning", Color("#E57373"))
			var warn_halo: Color = Color(warn_col.r, warn_col.g, warn_col.b, 0.26 if is_night else 0.22)
			draw_polyline(closed_pts, warn_halo, 5.0, true)
			draw_polyline(closed_pts, warn_col, 3.0, true)
		else:
			var border_col: Color = fill_col.darkened(0.24 if is_night else 0.20)
			var border_w: float = 2.6 if b.fixed else 1.8
			draw_polyline(closed_pts, border_col, border_w, true)

		# Small "?" marker in the middle of a NO_CAT blanket.
		if is_no_cat:
			_draw_no_cat_marker(br, fill_col, outline, text_col, is_night)


func _desaturate_blanket_color(col: Color, is_night: bool) -> Color:
	var lum: float = col.get_luminance()
	if is_night:
		var grey_val: float = clampf(lum * 0.66, 0.36, 0.50)
		var night_grey: Color = Color(grey_val, grey_val * 0.98, grey_val * 1.05, col.a)
		return night_grey.lerp(col, 0.14)
	var day_grey_val: float = clampf(lum * 0.94, 0.72, 0.81)
	var day_grey: Color = Color(day_grey_val, day_grey_val * 0.99, day_grey_val * 0.97, col.a)
	return day_grey.lerp(col, 0.14)


func _draw_no_cat_marker(
	br: Rect2,
	fill_col: Color,
	outline: Color,
	text_col: Color,
	is_night: bool
) -> void:
	var font: Font = ThemeDB.fallback_font
	if font == null:
		return
	var unit: float = minf(layout.cell_size, minf(br.size.x, br.size.y))
	var font_size: int = clampi(int(round(unit * 0.28)), 14, 28)
	var center: Vector2 = br.get_center()

	# Subtle soft medallion behind "?" so blanket patterns never clutter the glyph.
	var disc_r: float = clampf(float(font_size) * 0.68, 10.0, unit * 0.32)
	var disc_col: Color
	var glyph_col: Color
	if is_night:
		disc_col = fill_col.darkened(0.24)
		disc_col.a = 0.72
		glyph_col = Color(text_col.r, text_col.g, text_col.b, 0.88)
	else:
		disc_col = fill_col.lightened(0.26)
		disc_col.a = 0.76
		glyph_col = Color(outline.r, outline.g, outline.b, 0.72)

	draw_circle(center, disc_r, disc_col)

	var label: String = "?"
	var text_size: Vector2 = font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size)
	var ascent: float = font.get_ascent(font_size)
	var descent: float = font.get_descent(font_size)
	var text_pos: Vector2 = Vector2(
		center.x - text_size.x * 0.5,
		center.y + (ascent - descent) * 0.44
	)
	draw_string_outline(font, text_pos, label, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size, 1, glyph_col)
	draw_string(font, text_pos, label, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size, glyph_col)


func _draw_blanket_pattern(
	br: Rect2,
	radius: float,
	color_index: int,
	base_col: Color,
	is_night: bool,
	alpha_scale: float = 1.0
) -> void:
	var pad: float = maxf(radius * 0.45, 5.0)
	var inner: Rect2 = br.grow(-pad)
	if inner.size.x <= 4.0 or inner.size.y <= 4.0:
		return

	var pat_idx: int = posmod(color_index, PATTERN_COUNT)
	var pat_col: Color = base_col.darkened(0.32 if is_night else 0.26)
	pat_col.a = (0.24 if is_night else 0.20) * alpha_scale
	var pat_light: Color = Color(1.0, 1.0, 1.0, (0.18 if is_night else 0.26) * alpha_scale)

	match pat_idx:
		0:
			# Stripes (soft vertical stripes).
			var step: float = 16.0
			var stripe_w: float = 4.0
			var x: float = inner.position.x + step * 0.5
			while x < inner.end.x:
				draw_line(Vector2(x, inner.position.y), Vector2(x, inner.end.y), pat_col, stripe_w, true)
				x += step
		1:
			# Dots (staggered clean soft polka dots).
			var step: float = 18.0
			var dot_r: float = 3.0
			var dot_col: Color = pat_light
			dot_col.a = (0.28 if is_night else 0.38) * alpha_scale
			var row: int = 0
			var y: float = inner.position.y + step * 0.45
			while y < inner.end.y:
				var offset_x: float = (step * 0.5) if (row % 2 == 1) else 0.0
				var x: float = inner.position.x + step * 0.45 + offset_x
				while x < inner.end.x:
					draw_circle(Vector2(x, y), dot_r, dot_col)
					x += step
				y += step * 0.85
				row += 1
		2:
			# Small checks (subtle gingham squares).
			var step: float = 18.0
			var sq_size: float = 7.5
			var check_col: Color = pat_col
			check_col.a = (0.18 if is_night else 0.16) * alpha_scale
			var row: int = 0
			var y: float = inner.position.y + 3.0
			while y + sq_size <= inner.end.y:
				var col_idx: int = row % 2
				var x: float = inner.position.x + 3.0 + float(col_idx) * step * 0.5
				while x + sq_size <= inner.end.x:
					draw_rect(Rect2(Vector2(x, y), Vector2(sq_size, sq_size)), check_col, true)
					x += step
				y += step * 0.5
				row += 1
		3:
			# Diagonal lines (45-degree lines clipped cleanly to inner rect).
			var step: float = 15.0
			var diag_span: float = inner.size.x + inner.size.y
			var d: float = step * 0.5
			while d < diag_span:
				var p0: Vector2 = Vector2(inner.position.x + d, inner.position.y)
				var p1: Vector2 = Vector2(inner.position.x, inner.position.y + d)
				var clipped: PackedVector2Array = _clip_segment_to_rect(p0, p1, inner)
				if clipped.size() == 2:
					draw_line(clipped[0], clipped[1], pat_col, 2.2, true)
				d += step
		4:
			# Tiny hearts (staggered pattern).
			var step: float = 22.0
			var heart_r: float = 3.8
			var row: int = 0
			var y: float = inner.position.y + heart_r + 4.0
			while y + heart_r < inner.end.y:
				var offset_x: float = (step * 0.5) if (row % 2 == 1) else 0.0
				var x: float = inner.position.x + heart_r + 4.0 + offset_x
				while x + heart_r < inner.end.x:
					_draw_tiny_heart(Vector2(x, y), heart_r, pat_col)
					x += step
				y += step * 0.82
				row += 1
		5:
			# Waves (gentle horizontal sine ripples).
			var row_step: float = 17.0
			var wave_amp: float = 2.8
			var wave_len: float = 20.0
			var y: float = inner.position.y + wave_amp + 4.0
			while y + wave_amp < inner.end.y:
				var wave_pts: PackedVector2Array = PackedVector2Array()
				var x: float = inner.position.x
				while x <= inner.end.x:
					var phase: float = (x - inner.position.x) / wave_len * TAU
					wave_pts.append(Vector2(x, y + sin(phase) * wave_amp))
					x += 3.0
				if wave_pts.size() >= 2:
					draw_polyline(wave_pts, pat_col, 1.9, true)
				y += row_step


func _preview_color_index(r: Rect2i) -> int:
	if state == null:
		return 0
	var color_count: int = BoardStateScript.COLOR_COUNT
	var neighbor_counts: Array[int] = []
	neighbor_counts.resize(color_count)
	neighbor_counts.fill(0)

	var removed: Array[BlanketScript] = []
	var probe: BlanketScript = BlanketScript.new(r)
	for b: BlanketScript in state.blankets:
		if b == null:
			continue
		if b.overlaps(r):
			removed.append(b)
		elif probe.touches_edge(b.rect):
			var c: int = posmod(b.color_index, color_count)
			neighbor_counts[c] += 1

	var avoid_colors: Dictionary[int, bool] = {}
	if removed.size() == 1:
		avoid_colors[posmod(removed[0].color_index, color_count)] = true
	else:
		for b: BlanketScript in removed:
			if b.rect == r:
				avoid_colors[posmod(b.color_index, color_count)] = true

	for c: int in range(color_count):
		if neighbor_counts[c] == 0 and not avoid_colors.has(c):
			return c
	for c: int in range(color_count):
		if neighbor_counts[c] == 0:
			return c

	var best_color: int = 0
	var best_count: int = neighbor_counts[0]
	for c: int in range(1, color_count):
		if neighbor_counts[c] < best_count:
			best_count = neighbor_counts[c]
			best_color = c
	return best_color


func _draw_preview(is_night: bool) -> void:
	if preview_rect.size.x <= 0 or preview_rect.size.y <= 0:
		return
	if _preview_status == DragLogicScript.Status.NONE:
		return

	var pr: Rect2 = layout.rect_to_local(preview_rect).grow(-BLANKET_INSET)
	if pr.size.x <= 4.0 or pr.size.y <= 4.0:
		return

	var rad: float = minf(BLANKET_CORNER_RADIUS, minf(pr.size.x, pr.size.y) * 0.24)
	var pts: PackedVector2Array = _rounded_rect_points(pr, rad, rad, rad, rad)
	var closed_pts: PackedVector2Array = _close_polyline(pts)
	var outline: Color = _outline_color()

	var color_idx: int = _preview_color_index(preview_rect)
	var fabric_base: Color = _palette_blanket_color(color_idx)

	if _preview_status == DragLogicScript.Status.BLOCKED:
		var warn_col: Color = _palette_color("warning", Color("#E57373"))
		var blocked_fabric: Color = Color(fabric_base.r, fabric_base.g, fabric_base.b, 0.24 if is_night else 0.26)
		draw_colored_polygon(pts, blocked_fabric)
		_draw_blanket_pattern(pr, rad, color_idx, fabric_base, is_night, 0.35)
		var warn_tint: Color = Color(warn_col.r, warn_col.g, warn_col.b, 0.26 if is_night else 0.22)
		draw_colored_polygon(pts, warn_tint)
		draw_polyline(closed_pts, warn_col, 3.6, true)
		return

	# Semi-transparent fabric preview: predicted blanket color (~0.45 alpha) + faint pattern.
	var fabric_alpha: float = 0.46 if is_night else 0.45
	var fabric_fill: Color = Color(fabric_base.r, fabric_base.g, fabric_base.b, fabric_alpha)
	draw_colored_polygon(pts, fabric_fill)
	_draw_blanket_pattern(pr, rad, color_idx, fabric_base, is_night, 0.55)

	match _preview_status:
		DragLogicScript.Status.CORRECT:
			var pos_col: Color = _palette_color("positive", Color("#7BC47F"))
			var pos_glow: Color = Color(pos_col.r, pos_col.g, pos_col.b, 0.24 if is_night else 0.22)
			var pos_edge: Color = pos_col.darkened(0.28)
			pos_edge.a = 0.35 if is_night else 0.40
			draw_polyline(closed_pts, pos_glow, 7.2, true)
			draw_polyline(closed_pts, pos_edge, 5.2, true)
			draw_polyline(closed_pts, pos_col, 4.0, true)
		DragLogicScript.Status.MULTI_CAT:
			var warn_col: Color = _palette_color("warning", Color("#E57373"))
			var warn_back: Color = Color(outline.r, outline.g, outline.b, 0.16 if is_night else 0.12)
			_draw_dashed_rounded_rect(pr, rad, warn_back, 4.8, 11.0, 7.0)
			_draw_dashed_rounded_rect(pr, rad, warn_col, 3.4, 11.0, 7.0)
		_:
			# OK and NO_CAT: warm white solid border with subtle contrast halo for day/night clarity.
			var warm_white: Color
			if is_night:
				warm_white = _palette_color("text", Color("#F1E4D3")).lightened(0.22)
				warm_white.a = 0.92
			else:
				warm_white = _palette_color("bg", Color("#FFF6EC")).lightened(0.55)
				warm_white.a = 0.96
			var backing: Color = Color(outline.r, outline.g, outline.b, 0.26 if is_night else 0.22)
			draw_polyline(closed_pts, backing, 4.6, true)
			draw_polyline(closed_pts, warm_white, 3.0, true)


func _draw_tiny_heart(center: Vector2, r: float, col: Color) -> void:
	var pts: PackedVector2Array = PackedVector2Array()
	var steps: int = 14
	for i: int in range(steps):
		var t: float = float(i) / float(steps) * TAU
		var hx: float = 16.0 * pow(sin(t), 3.0)
		var hy: float = -(13.0 * cos(t) - 5.0 * cos(2.0 * t) - 2.0 * cos(3.0 * t) - cos(4.0 * t))
		pts.append(center + Vector2(hx, hy) * (r / 16.0))
	draw_colored_polygon(pts, col)


func _draw_dashed_rounded_rect(
	rect: Rect2,
	radius: float,
	color: Color,
	width: float,
	dash_len: float,
	gap_len: float
) -> void:
	var pts: PackedVector2Array = _close_polyline(
		_rounded_rect_points(rect, radius, radius, radius, radius)
	)
	if pts.size() < 2:
		return

	var drawing_dash: bool = true
	var remaining: float = dash_len
	var current_seg: PackedVector2Array = PackedVector2Array()

	for i: int in range(pts.size() - 1):
		var a: Vector2 = pts[i]
		var b: Vector2 = pts[i + 1]
		var seg_len: float = a.distance_to(b)
		if seg_len < 0.001:
			continue
		var dir: Vector2 = (b - a) / seg_len
		var pos: float = 0.0

		while pos < seg_len:
			var step: float = minf(remaining, seg_len - pos)
			var p_start: Vector2 = a + dir * pos
			var p_end: Vector2 = a + dir * (pos + step)
			if drawing_dash:
				if current_seg.is_empty():
					current_seg.append(p_start)
				current_seg.append(p_end)
			pos += step
			remaining -= step
			if remaining <= 0.001:
				if drawing_dash and current_seg.size() >= 2:
					draw_polyline(current_seg, color, width, true)
				current_seg = PackedVector2Array()
				drawing_dash = not drawing_dash
				remaining = dash_len if drawing_dash else gap_len

	if drawing_dash and current_seg.size() >= 2:
		draw_polyline(current_seg, color, width, true)


func _clip_segment_to_rect(p0: Vector2, p1: Vector2, r: Rect2) -> PackedVector2Array:
	# Liang-Barsky exact line-segment clipping against an axis-aligned Rect2.
	var dx: float = p1.x - p0.x
	var dy: float = p1.y - p0.y
	var t0: float = 0.0
	var t1: float = 1.0

	var p_vals: Array[float] = [-dx, dx, -dy, dy]
	var q_vals: Array[float] = [
		p0.x - r.position.x,
		r.end.x - p0.x,
		p0.y - r.position.y,
		r.end.y - p0.y,
	]

	for i: int in range(4):
		var pv: float = p_vals[i]
		var qv: float = q_vals[i]
		if absf(pv) < 0.00001:
			if qv < 0.0:
				return PackedVector2Array()
		else:
			var t: float = qv / pv
			if pv < 0.0:
				if t > t1:
					return PackedVector2Array()
				if t > t0:
					t0 = t
			else:
				if t < t0:
					return PackedVector2Array()
				if t < t1:
					t1 = t

	return PackedVector2Array([
		Vector2(p0.x + t0 * dx, p0.y + t0 * dy),
		Vector2(p0.x + t1 * dx, p0.y + t1 * dy),
	])


func _rounded_rect_points(
	rect: Rect2,
	r_tl: float,
	r_tr: float,
	r_br: float,
	r_bl: float
) -> PackedVector2Array:
	var max_r: float = minf(rect.size.x, rect.size.y) * 0.5
	var tl: float = clampf(r_tl, 0.0, max_r)
	var tr: float = clampf(r_tr, 0.0, max_r)
	var br: float = clampf(r_br, 0.0, max_r)
	var bl: float = clampf(r_bl, 0.0, max_r)

	var pts: PackedVector2Array = PackedVector2Array()
	_append_corner(pts, Vector2(rect.position.x + tl, rect.position.y + tl), tl, PI, PI * 1.5)
	_append_corner(pts, Vector2(rect.end.x - tr, rect.position.y + tr), tr, PI * 1.5, TAU)
	_append_corner(pts, Vector2(rect.end.x - br, rect.end.y - br), br, 0.0, PI * 0.5)
	_append_corner(pts, Vector2(rect.position.x + bl, rect.end.y - bl), bl, PI * 0.5, PI)
	return pts


func _append_corner(
	target: PackedVector2Array,
	center: Vector2,
	radius: float,
	start_angle: float,
	end_angle: float
) -> void:
	if radius <= 0.5:
		target.append(center)
		return
	var segs: int = 6
	for i: int in range(segs + 1):
		var ang: float = lerpf(start_angle, end_angle, float(i) / float(segs))
		target.append(center + Vector2(cos(ang) * radius, sin(ang) * radius))


func _ellipse_points(center: Vector2, rx: float, ry: float, segments: int) -> PackedVector2Array:
	var pts: PackedVector2Array = PackedVector2Array()
	pts.resize(segments)
	for i: int in range(segments):
		var ang: float = float(i) / float(segments) * TAU
		pts[i] = center + Vector2(cos(ang) * rx, sin(ang) * ry)
	return pts


func _close_polyline(pts: PackedVector2Array) -> PackedVector2Array:
	var closed: PackedVector2Array = pts.duplicate()
	if not closed.is_empty():
		closed.append(closed[0])
	return closed
