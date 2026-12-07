class_name BoardMagnifier
extends Control

## Day 24 (design 4.5d, 4.6, 20): Cozy vector magnifying loupe for large boards
## (or any board when settings.magnifier_mode == ALWAYS). Floats comfortably above
## the finger with zero SubViewport GPU overhead, rendering razor-sharp grid lines,
## obstacles, blankets, drag preview, and enlarged cat number badges at >= 84 px/cell.

const DragLogicScript = preload("res://scripts/core/drag_logic.gd")
const CatDataScript = preload("res://scripts/core/cat_data.gd")
const LevelDataScript = preload("res://scripts/core/level_data.gd")
const RoomThemeScript = preload("res://scripts/core/room_theme.gd")
const AppSettingsScript = preload("res://scripts/core/app_settings.gd")
const CatViewScript = preload("res://scripts/board/cat_view.gd")

const LOUPE_SIZE: Vector2 = Vector2(196.0, 196.0)
const LOUPE_RADIUS: float = 28.0
const FINGER_CLEARANCE_Y: float = 112.0
const EDGE_MARGIN: float = 12.0
const MIN_MAG_CELL_PX: float = 84.0
const MAG_FACTOR: float = 1.85
const FADE_IN_SEC: float = 0.11

var _view: BoardView = null
var _board_local_focus: Vector2 = Vector2.ZERO
var _focus_cell: Vector2i = Vector2i(-1, -1)
var _finger_pos: Vector2 = Vector2.ZERO
var _showing: bool = false
var _fade_tween: Tween = null
var _lens_clip: Control = null
var _lens_canvas: _LensCanvas = null
var _frame_overlay: _FrameOverlay = null


class _LensCanvas:
	extends Control

	var owner_mag: BoardMagnifier = null

	func _draw() -> void:
		if owner_mag != null:
			owner_mag._draw_lens(self)


class _FrameOverlay:
	extends Control

	var owner_mag: BoardMagnifier = null

	func _draw() -> void:
		if owner_mag != null:
			owner_mag._draw_frame(self)


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	size = LOUPE_SIZE
	pivot_offset = LOUPE_SIZE * 0.5


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size = LOUPE_SIZE
	pivot_offset = LOUPE_SIZE * 0.5

	_lens_clip = Control.new()
	_lens_clip.name = "LensClip"
	_lens_clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lens_clip.clip_contents = true
	_lens_clip.position = Vector2(6.0, 6.0)
	_lens_clip.size = LOUPE_SIZE - Vector2(12.0, 12.0)
	add_child(_lens_clip)

	_lens_canvas = _LensCanvas.new()
	_lens_canvas.name = "LensCanvas"
	_lens_canvas.owner_mag = self
	_lens_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lens_canvas.position = Vector2.ZERO
	_lens_canvas.size = _lens_clip.size
	_lens_clip.add_child(_lens_canvas)

	_frame_overlay = _FrameOverlay.new()
	_frame_overlay.name = "FrameOverlay"
	_frame_overlay.owner_mag = self
	_frame_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_frame_overlay.position = Vector2.ZERO
	_frame_overlay.size = LOUPE_SIZE
	add_child(_frame_overlay)


func _exit_tree() -> void:
	_kill_tween()


func is_showing() -> bool:
	return _showing and visible


func focused_cell() -> Vector2i:
	return _focus_cell


func magnified_cell_size() -> float:
	if _view == null or _view.layout == null or _view.layout.cell_size <= 0.0:
		return MIN_MAG_CELL_PX
	return maxf(_view.layout.cell_size * MAG_FACTOR, MIN_MAG_CELL_PX)


func magnification() -> float:
	if _view == null or _view.layout == null or _view.layout.cell_size <= 0.0:
		return MAG_FACTOR
	return magnified_cell_size() / _view.layout.cell_size


func show_at(input_local_pos: Vector2, board_local_pos: Vector2, focus_cell: Vector2i, v: BoardView) -> void:
	if v == null or v.state == null or v.state.level == null or v.layout == null or v.layout.cell_size <= 0.0:
		hide_magnifier()
		return
	var was_hidden: bool = not _showing or not visible
	_view = v
	_finger_pos = input_local_pos
	_board_local_focus = board_local_pos
	_focus_cell = focus_cell
	_showing = true
	visible = true
	_place_above_finger(input_local_pos)
	if _lens_canvas != null:
		_lens_canvas.queue_redraw()
	if _frame_overlay != null:
		_frame_overlay.queue_redraw()
	queue_redraw()

	if was_hidden:
		_kill_tween()
		if AppSettingsScript.is_reduce_motion() or not is_inside_tree():
			modulate.a = 1.0
			scale = Vector2.ONE
		else:
			modulate.a = 0.0
			scale = Vector2(0.86, 0.86)
			_fade_tween = create_tween()
			_fade_tween.set_parallel(true)
			_fade_tween.tween_property(self, "modulate:a", 1.0, FADE_IN_SEC).set_trans(Tween.TRANS_SINE)
			_fade_tween.tween_property(self, "scale", Vector2.ONE, FADE_IN_SEC).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func hide_magnifier() -> void:
	_showing = false
	_focus_cell = Vector2i(-1, -1)
	_kill_tween()
	visible = false
	modulate.a = 1.0
	scale = Vector2.ONE


func _place_above_finger(finger: Vector2) -> void:
	var parent_ctrl: Control = get_parent() as Control
	var bounds: Vector2 = parent_ctrl.size if parent_ctrl != null and parent_ctrl.size.x > 10.0 else Vector2(720.0, 900.0)
	var target_x: float = finger.x - LOUPE_SIZE.x * 0.5
	var target_y: float = finger.y - LOUPE_SIZE.y - FINGER_CLEARANCE_Y

	# If near the top edge, slide gently beside the finger instead of covering it.
	if target_y < EDGE_MARGIN:
		target_y = clampf(finger.y - LOUPE_SIZE.y * 0.5, EDGE_MARGIN, maxf(EDGE_MARGIN, bounds.y - LOUPE_SIZE.y - EDGE_MARGIN))
		if finger.x < bounds.x * 0.5:
			target_x = finger.x + 66.0
		else:
			target_x = finger.x - LOUPE_SIZE.x - 66.0

	position = Vector2(
		clampf(target_x, EDGE_MARGIN, maxf(EDGE_MARGIN, bounds.x - LOUPE_SIZE.x - EDGE_MARGIN)),
		clampf(target_y, EDGE_MARGIN, maxf(EDGE_MARGIN, bounds.y - LOUPE_SIZE.y - EDGE_MARGIN))
	)


func _draw() -> void:
	if not visible:
		return
	var pal: Node = _get_palette()
	var is_night: bool = bool(pal.call("is_night")) if pal != null and pal.has_method("is_night") else false
	var shadow_col: Color = Color(0.0, 0.0, 0.0, 0.34 if is_night else 0.20)
	var bg_col: Color = pal.call("color", "bg") as Color if pal != null and pal.has_method("color") else Color("#FFF6EC")
	draw_rect(Rect2(Vector2(0.0, 5.0), LOUPE_SIZE), shadow_col, true)
	draw_rect(Rect2(Vector2.ZERO, LOUPE_SIZE), bg_col, true)


func _draw_lens(canvas: Control) -> void:
	if _view == null or _view.state == null or _view.state.level == null or _view.layout == null:
		return
	var lvl: LevelData = _view.state.level
	var layout: BoardLayout = _view.layout
	if layout.cell_size <= 0.0:
		return

	var pal: Node = _get_palette()
	var is_night: bool = bool(pal.call("is_night")) if pal != null and pal.has_method("is_night") else false
	var bg_col: Color = pal.call("color", "bg") as Color if pal != null and pal.has_method("color") else Color("#FFF6EC")
	var text_col: Color = pal.call("color", "text") as Color if pal != null and pal.has_method("color") else Color("#4A3B32")
	var pos_col: Color = pal.call("color", "positive") as Color if pal != null and pal.has_method("color") else Color("#7BC47F")
	var warn_col: Color = pal.call("color", "warning") as Color if pal != null and pal.has_method("color") else Color("#E57373")
	var outline: Color = Color("#4A3B32")

	var lens_sz: Vector2 = canvas.size
	var lens_center: Vector2 = lens_sz * 0.5
	canvas.draw_rect(Rect2(Vector2.ZERO, lens_sz), bg_col, true)

	var mag_cell: float = magnified_cell_size()
	var focal_grid: Vector2 = (_board_local_focus - layout.origin) / layout.cell_size
	var mag_origin: Vector2 = lens_center - focal_grid * mag_cell

	var floor_cols: PackedColorArray = RoomThemeScript.floor_colors(_view.room_index, is_night)
	var f_base: Color = floor_cols[0] if floor_cols.size() >= 1 else Color("#F3E3CC")
	var f_alt: Color = floor_cols[1] if floor_cols.size() >= 2 else f_base

	var min_cx: int = maxi(0, int(floorf(focal_grid.x - 2.0)))
	var max_cx: int = mini(lvl.width - 1, int(ceilf(focal_grid.x + 2.0)))
	var min_cy: int = maxi(0, int(floorf(focal_grid.y - 2.0)))
	var max_cy: int = mini(lvl.height - 1, int(ceilf(focal_grid.y + 2.0)))

	# 1) Floor tiles + obstacles
	for y: int in range(min_cy, max_cy + 1):
		for x: int in range(min_cx, max_cx + 1):
			var p: Vector2i = Vector2i(x, y)
			var ctype: int = lvl.cell(p)
			if ctype == LevelDataScript.CELL_VOID:
				continue
			var r: Rect2 = Rect2(mag_origin + Vector2(float(x), float(y)) * mag_cell, Vector2(mag_cell, mag_cell))
			canvas.draw_rect(r, f_alt if (x + y) % 2 == 1 else f_base, true)
			if ctype == LevelDataScript.CELL_OBSTACLE:
				var obs_r: Rect2 = r.grow(-mag_cell * 0.14)
				canvas.draw_rect(obs_r, outline.lerp(f_base, 0.45), true)
				canvas.draw_rect(obs_r, outline, false, 2.0, true)

	# 2) Grid lines
	var grid_alpha: float = 0.56 if _view.high_contrast_grid else 0.24
	var grid_w: float = 2.4 if _view.high_contrast_grid else 1.5
	var grid_col: Color = Color(text_col.r, text_col.g, text_col.b, grid_alpha)
	for y: int in range(min_cy, max_cy + 1):
		for x: int in range(min_cx, max_cx + 1):
			var p: Vector2i = Vector2i(x, y)
			if lvl.cell(p) == LevelDataScript.CELL_VOID:
				continue
			var r: Rect2 = Rect2(mag_origin + Vector2(float(x), float(y)) * mag_cell, Vector2(mag_cell, mag_cell))
			canvas.draw_rect(r, grid_col, false, grid_w, true)

	# 3) Placed blankets
	for b: Blanket in _view.state.blankets:
		if b == null:
			continue
		var br: Rect2 = Rect2(
			mag_origin + Vector2(float(b.rect.position.x), float(b.rect.position.y)) * mag_cell,
			Vector2(float(b.rect.size.x), float(b.rect.size.y)) * mag_cell
		).grow(-3.0)
		if not br.intersects(Rect2(Vector2.ZERO, lens_sz)):
			continue
		var bcol: Color = pal.call("blanket_color", b.color_index) as Color if pal != null and pal.has_method("blanket_color") else Color("#A8E6CF")
		canvas.draw_rect(br, bcol, true)
		canvas.draw_rect(br, Color(outline.r, outline.g, outline.b, 0.65), false, 2.2, true)

	# 4) Active drag preview rect
	var pr: Rect2i = _view.preview_rect
	if pr.size.x > 0 and pr.size.y > 0:
		var prect: Rect2 = Rect2(
			mag_origin + Vector2(float(pr.position.x), float(pr.position.y)) * mag_cell,
			Vector2(float(pr.size.x), float(pr.size.y)) * mag_cell
		).grow(-2.5)
		var st: int = _view.preview_status
		var pfill: Color = Color(1.0, 1.0, 1.0, 0.34)
		var pedge: Color = Color(1.0, 1.0, 1.0, 0.92)
		if st == DragLogicScript.Status.CORRECT:
			pfill = Color(pos_col.r, pos_col.g, pos_col.b, 0.32)
			pedge = pos_col.darkened(0.15)
		elif st == DragLogicScript.Status.BLOCKED or st == DragLogicScript.Status.MULTI_CAT:
			pfill = Color(warn_col.r, warn_col.g, warn_col.b, 0.28)
			pedge = warn_col
		canvas.draw_rect(prect, pfill, true)
		canvas.draw_rect(prect, pedge, false, 3.0, true)

	# 5) Cats + enlarged crisp number badges
	var font: Font = AppSettingsScript.dyslexia_variation() if AppSettingsScript.is_dyslexia_font() else ThemeDB.fallback_font
	for cat: CatData in lvl.cats:
		if cat == null:
			continue
		if cat.pos.x < min_cx or cat.pos.x > max_cx or cat.pos.y < min_cy or cat.pos.y > max_cy:
			continue
		var r: Rect2 = Rect2(mag_origin + Vector2(float(cat.pos.x), float(cat.pos.y)) * mag_cell, Vector2(mag_cell, mag_cell))
		_draw_mini_cat(canvas, r, cat, outline, font)

	# 6) Target cell reticle under finger
	if lvl.in_bounds(_focus_cell):
		var fr: Rect2 = Rect2(
			mag_origin + Vector2(float(_focus_cell.x), float(_focus_cell.y)) * mag_cell,
			Vector2(mag_cell, mag_cell)
		).grow(-2.0)
		canvas.draw_rect(fr, Color(text_col.r, text_col.g, text_col.b, 0.68), false, 2.6, true)


func _draw_mini_cat(canvas: Control, r: Rect2, cat: CatData, outline: Color, font: Font) -> void:
	var c: Vector2 = r.get_center()
	var s: float = r.size.x
	var fur_idx: int = posmod(cat.pos.x * 7 + cat.pos.y * 13 + cat.number * 3, CatViewScript.FUR_PALETTE.size())
	var fur: Color = CatViewScript.FUR_PALETTE[fur_idx]

	# Simple cozy cat head below the number badge
	var head_c: Vector2 = Vector2(c.x, c.y + s * 0.16)
	var hr: float = s * 0.24
	# Ears
	for side: float in [-1.0, 1.0]:
		var ear: PackedVector2Array = PackedVector2Array([
			head_c + Vector2(side * hr * 0.85, -hr * 0.25),
			head_c + Vector2(side * hr * 0.55, -hr * 1.15),
			head_c + Vector2(side * hr * 0.10, -hr * 0.72),
		])
		canvas.draw_colored_polygon(ear, fur)
		canvas.draw_polyline(ear, outline, 1.8, true)
	canvas.draw_circle(head_c, hr, fur)
	canvas.draw_arc(head_c, hr, 0.0, TAU, 24, outline, 2.0, true)
	# Cute eyes
	for side: float in [-1.0, 1.0]:
		canvas.draw_circle(head_c + Vector2(side * hr * 0.35, -hr * 0.05), maxf(2.0, hr * 0.12), outline)

	# Crisp large number badge above head
	var badge_r: float = clampf(s * 0.20, 14.0, 22.0)
	var badge_c: Vector2 = Vector2(c.x, r.position.y + badge_r + 4.0)
	var badge_fill: Color = Color("#DDD0F7") if cat.kind == CatDataScript.Kind.MYSTERY else Color("#FFFDF8")
	canvas.draw_circle(badge_c, badge_r, badge_fill)
	canvas.draw_arc(badge_c, badge_r, 0.0, TAU, 24, outline, 2.0, true)
	var label: String = "?" if cat.kind == CatDataScript.Kind.MYSTERY else str(cat.number)
	if font != null:
		var fs: int = clampi(int(roundf(badge_r * 1.32)), 14, 26)
		var ts: Vector2 = font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1.0, fs)
		var asc: float = font.get_ascent(fs)
		var desc: float = font.get_descent(fs)
		var tp: Vector2 = Vector2(badge_c.x - ts.x * 0.5, badge_c.y + (asc - desc) * 0.44)
		canvas.draw_string_outline(font, tp, label, HORIZONTAL_ALIGNMENT_LEFT, -1.0, fs, 1, outline)
		canvas.draw_string(font, tp, label, HORIZONTAL_ALIGNMENT_LEFT, -1.0, fs, outline)


func _draw_frame(overlay: Control) -> void:
	if not visible:
		return
	var pal: Node = _get_palette()
	var is_night: bool = bool(pal.call("is_night")) if pal != null and pal.has_method("is_night") else false
	var text_col: Color = pal.call("color", "text") as Color if pal != null and pal.has_method("color") else Color("#4A3B32")
	var bg_col: Color = pal.call("color", "bg") as Color if pal != null and pal.has_method("color") else Color("#FFF6EC")
	var rim: Color = Color(text_col.r, text_col.g, text_col.b, 0.85 if is_night else 0.72)

	# Cozy double border frame + soft glass highlight
	overlay.draw_rect(Rect2(Vector2(3.0, 3.0), LOUPE_SIZE - Vector2(6.0, 6.0)), bg_col, false, 6.0, true)
	overlay.draw_rect(Rect2(Vector2(1.5, 1.5), LOUPE_SIZE - Vector2(3.0, 3.0)), rim, false, 3.0, true)
	overlay.draw_line(
		Vector2(14.0, 12.0),
		Vector2(62.0, 12.0),
		Color(1.0, 1.0, 1.0, 0.25 if is_night else 0.55),
		3.0,
		true
	)


func _kill_tween() -> void:
	if _fade_tween != null and _fade_tween.is_valid():
		_fade_tween.kill()
	_fade_tween = null


func _get_palette() -> Node:
	if is_inside_tree():
		return get_node_or_null("/root/Palette")
	return null
