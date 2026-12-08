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
const BoardDecorScript = preload("res://scripts/board/board_decor.gd")
const CatSpriteScript = preload("res://scripts/board/cat_sprite.gd")
const RuleCheckerScript = preload("res://scripts/core/rule_checker.gd")

const LOUPE_SIZE: Vector2 = Vector2(196.0, 196.0)
const LOUPE_RADIUS: float = 28.0
const FINGER_CLEARANCE_Y: float = 112.0
const EDGE_MARGIN: float = 12.0
const MIN_MAG_CELL_PX: float = 84.0
const MAG_FACTOR: float = 1.85
const FADE_IN_SEC: float = 0.11
## Art pack loupe (board/loupe.png, 245x240): glass centre and radii in picture px, drawn at LOUPE_ART_SCALE
## with the glass centred in LOUPE_SIZE (the handle reaches down-right, out of the box, toward the finger).
const LOUPE_ART_CENTER: Vector2 = Vector2(101.5, 101.0)
const LOUPE_ART_GLASS_R: float = 71.5
const LOUPE_ART_RING_R: float = 99.0
const LOUPE_ART_SCALE: float = 1.1

var _view: BoardView = null
var _board_local_focus: Vector2 = Vector2.ZERO
var _focus_cell: Vector2i = Vector2i(-1, -1)
var _finger_pos: Vector2 = Vector2.ZERO
var _showing: bool = false
var _fade_tween: Tween = null
var _lens_clip: Control = null
var _lens_canvas: _LensCanvas = null
var _frame_overlay: _FrameOverlay = null
## Painted cats in the glass: CatSpriteView copies of the board cats' pictures (same coat, state, pose),
## between the lens canvas (floor, blankets) and the marks canvas (number badges, reticle).
var _cat_layer: Control = null
var _lens_sprites: Array[CatSpriteScript] = []
var _lens_marks: _LensMarks = null


class _LensCanvas:
	extends Control

	var owner_mag: BoardMagnifier = null

	func _draw() -> void:
		if owner_mag != null:
			owner_mag._draw_lens(self)


class _LensMarks:
	extends Control

	var owner_mag: BoardMagnifier = null

	func _draw() -> void:
		if owner_mag != null:
			owner_mag._draw_lens_marks(self)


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
	if _has_loupe_art():
		# Round glass: the clip draws a disc and clips the lens canvas to it.
		var glass_r: float = LOUPE_ART_GLASS_R * LOUPE_ART_SCALE + 1.0
		_lens_clip.clip_children = CanvasItem.CLIP_CHILDREN_ONLY
		_lens_clip.position = LOUPE_SIZE * 0.5 - Vector2(glass_r, glass_r)
		_lens_clip.size = Vector2(glass_r, glass_r) * 2.0
		_lens_clip.draw.connect(_draw_lens_mask)
	else:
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

	_cat_layer = Control.new()
	_cat_layer.name = "LensCats"
	_cat_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cat_layer.position = Vector2.ZERO
	_cat_layer.size = _lens_clip.size
	_lens_clip.add_child(_cat_layer)

	_lens_marks = _LensMarks.new()
	_lens_marks.name = "LensMarks"
	_lens_marks.owner_mag = self
	_lens_marks.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lens_marks.position = Vector2.ZERO
	_lens_marks.size = _lens_clip.size
	_lens_clip.add_child(_lens_marks)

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
	_sync_lens_cats()
	if _lens_marks != null:
		_lens_marks.queue_redraw()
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
	if _has_loupe_art():
		# Soft round shadow under the painted loupe ring.
		draw_circle(LOUPE_SIZE * 0.5 + Vector2(0.0, 6.0), LOUPE_ART_RING_R * LOUPE_ART_SCALE * 0.98, shadow_col)
		return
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
	var mag_origin: Vector2 = _mag_origin(lens_sz)

	var floor_cols: PackedColorArray = RoomThemeScript.floor_colors(_view.room_index, is_night)
	var f_base: Color = floor_cols[0] if floor_cols.size() >= 1 else Color("#F3E3CC")
	var f_alt: Color = floor_cols[1] if floor_cols.size() >= 2 else f_base

	var floor_tex: Texture2D = BoardDecorScript.floor_picture(_view.room_index)
	var floor_spec: Vector3 = BoardDecorScript.floor_tile_spec(_view.room_index)
	var floor_tint: Color = BoardDecorScript.floor_night_tint(_view.room_index) if is_night else Color.WHITE
	var quilt_tint: Color = BoardDecorScript.quilt_night_tint() if is_night else Color.WHITE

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
			if floor_tex != null:
				BoardDecorScript.draw_floor_picture_cell(canvas, floor_tex, r, p, floor_spec, Vector4.ZERO, floor_tint)
			else:
				canvas.draw_rect(r, f_alt if (x + y) % 2 == 1 else f_base, true)
			if ctype == LevelDataScript.CELL_OBSTACLE:
				var style: StringName = RoomThemeScript.obstacle_style_at(_view.room_index, p)
				var variant: int = BoardDecorScript.obstacle_variant(p)
				if BoardDecorScript.draw_obstacle_picture(canvas, style, r, is_night, variant,
						BoardDecorScript.obstacle_flip(style, variant)):
					continue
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
		var no_cat: bool = RuleCheckerScript.blanket_verdict(_view.state, b) == RuleCheckerScript.Verdict.NO_CAT
		var qkey: String = "mystery" if no_cat else BoardDecorScript.blanket_key(b.color_index)
		if BoardDecorScript.draw_quilt(canvas, qkey, br, mag_cell / BoardDecorScript.QUILT_REF_CELL, quilt_tint):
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

	# 5) Cats without a painted picture: the simple code head (painted cats are LensCats sprites, the
	# number badges and the reticle are drawn above them by LensMarks).
	for cat: CatData in lvl.cats:
		if cat == null:
			continue
		if cat.pos.x < min_cx or cat.pos.x > max_cx or cat.pos.y < min_cy or cat.pos.y > max_cy:
			continue
		if _board_sprite_for(cat) != null:
			continue
		var r: Rect2 = Rect2(mag_origin + Vector2(float(cat.pos.x), float(cat.pos.y)) * mag_cell, Vector2(mag_cell, mag_cell))
		_draw_mini_head(canvas, r, cat, outline)


## Lens layer above the painted cats: enlarged number badges and the target cell reticle.
func _draw_lens_marks(canvas: Control) -> void:
	if _view == null or _view.state == null or _view.state.level == null or _view.layout == null:
		return
	if _view.layout.cell_size <= 0.0:
		return
	var lvl: LevelData = _view.state.level
	var pal: Node = _get_palette()
	var text_col: Color = pal.call("color", "text") as Color if pal != null and pal.has_method("color") else Color("#4A3B32")
	var outline: Color = Color("#4A3B32")
	var mag_cell: float = magnified_cell_size()
	var mag_origin: Vector2 = _mag_origin(canvas.size)
	var lens_rect: Rect2 = Rect2(Vector2.ZERO, canvas.size)
	var font: Font = AppSettingsScript.dyslexia_variation() if AppSettingsScript.is_dyslexia_font() else ThemeDB.fallback_font
	for cat: CatData in lvl.cats:
		if cat == null:
			continue
		var r: Rect2 = Rect2(mag_origin + Vector2(float(cat.pos.x), float(cat.pos.y)) * mag_cell, Vector2(mag_cell, mag_cell))
		if not r.intersects(lens_rect):
			continue
		_draw_mini_badge(canvas, r, cat, outline, font)

	if lvl.in_bounds(_focus_cell):
		var fr: Rect2 = Rect2(
			mag_origin + Vector2(float(_focus_cell.x), float(_focus_cell.y)) * mag_cell,
			Vector2(mag_cell, mag_cell)
		).grow(-2.0)
		canvas.draw_rect(fr, Color(text_col.r, text_col.g, text_col.b, 0.68), false, 2.6, true)


## Lens position of the board's grid origin, so the focus point sits in the middle of the glass.
func _mag_origin(lens_sz: Vector2) -> Vector2:
	if _view == null or _view.layout == null or _view.layout.cell_size <= 0.0:
		return lens_sz * 0.5
	var focal_grid: Vector2 = (_board_local_focus - _view.layout.origin) / _view.layout.cell_size
	return lens_sz * 0.5 - focal_grid * magnified_cell_size()


## The board CatView's painted body for a cat, or null when that cat draws procedurally.
func _board_sprite_for(cat: CatData) -> CatSpriteScript:
	if _view == null or cat == null:
		return null
	var cv: CatViewScript = _view.cat_view_at(cat.pos)
	if cv == null or not cv.uses_sprite():
		return null
	var spr: CatSpriteScript = cv.sprite_view()
	if spr == null or not spr.visible:
		return null
	return spr


## Mirrors every painted board cat that shows in the glass onto a pooled CatSpriteView, scaled by the
## magnification (same picture, coat, state, flip and current pose).
func _sync_lens_cats() -> void:
	if _cat_layer == null:
		return
	var used: int = 0
	if _view != null and _view.state != null and _view.state.level != null and _view.layout != null \
			and _view.layout.cell_size > 0.0:
		var mag_cell: float = magnified_cell_size()
		var origin: Vector2 = _mag_origin(_cat_layer.size)
		var f: float = mag_cell / _view.layout.cell_size
		var lens_rect: Rect2 = Rect2(Vector2.ZERO, _cat_layer.size)
		for cat: CatData in _view.state.level.cats:
			var src: CatSpriteScript = _board_sprite_for(cat)
			if src == null:
				continue
			var cell_r: Rect2 = Rect2(origin + Vector2(float(cat.pos.x), float(cat.pos.y)) * mag_cell, Vector2(mag_cell, mag_cell))
			if not cell_r.grow(mag_cell * 0.5).intersects(lens_rect):
				continue
			if used >= _lens_sprites.size():
				var fresh: CatSpriteScript = CatSpriteScript.new()
				fresh.name = "LensCat%d" % used
				fresh.mouse_filter = Control.MOUSE_FILTER_IGNORE
				_cat_layer.add_child(fresh)
				_lens_sprites.append(fresh)
			var dst: CatSpriteScript = _lens_sprites[used]
			used += 1
			dst.kind = src.kind
			dst.long_vertical = src.long_vertical
			dst.coat = src.coat
			dst.silhouette = src.silhouette
			dst.flip_h = src.flip_h
			dst.breathing = src.breathing
			dst.state = src.state
			dst.self_modulate = src.self_modulate
			dst.pose_scale = src.pose_scale
			dst.pose_rotation = src.pose_rotation
			dst.pose_offset = src.pose_offset * f
			dst.position = cell_r.position + src.position * f
			dst.size = src.size * f
			dst.visible = true
	for i: int in range(used, _lens_sprites.size()):
		_lens_sprites[i].visible = false


func _draw_mini_head(canvas: Control, r: Rect2, cat: CatData, outline: Color) -> void:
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


## Crisp large number badge at the top of the cat's cell.
func _draw_mini_badge(canvas: Control, r: Rect2, cat: CatData, outline: Color, font: Font) -> void:
	var c: Vector2 = r.get_center()
	var s: float = r.size.x
	var badge_r: float = clampf(s * 0.20, 14.0, 22.0)
	var badge_c: Vector2 = Vector2(c.x, r.position.y + badge_r + 4.0)
	var is_mystery: bool = cat.kind == CatDataScript.Kind.MYSTERY
	var label: String = "?" if is_mystery else str(cat.number)
	# Art pack badge disc (cream, or the mystery disc with its painted "?"), the number as real text.
	var badge_kind: String = BoardDecorScript.BADGE_MYSTERY if is_mystery else BoardDecorScript.BADGE_CREAM
	if BoardDecorScript.draw_badge_disc(canvas, badge_kind, badge_c, badge_r):
		if not is_mystery:
			BoardDecorScript.draw_badge_text(canvas, font, label, badge_c, clampi(int(roundf(badge_r * 1.32)), 14, 26), outline)
		return
	var badge_fill: Color = Color("#DDD0F7") if is_mystery else Color("#FFFDF8")
	canvas.draw_circle(badge_c, badge_r, badge_fill)
	canvas.draw_arc(badge_c, badge_r, 0.0, TAU, 24, outline, 2.0, true)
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
	var loupe: Texture2D = ArtAssets.board_tex("loupe")
	if loupe != null:
		# Painted loupe ring and handle over the round glass.
		var k: float = LOUPE_ART_SCALE
		var tint: Color = Color(0.86, 0.84, 0.96) if is_night else Color.WHITE
		overlay.draw_texture_rect(loupe, Rect2(LOUPE_SIZE * 0.5 - LOUPE_ART_CENTER * k, loupe.get_size() * k), false, tint)
		return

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


func _has_loupe_art() -> bool:
	return ArtAssets.board_tex("loupe") != null


## Mask for the round glass (LensClip uses CLIP_CHILDREN_ONLY: only this disc's shape is kept).
func _draw_lens_mask() -> void:
	if _lens_clip == null:
		return
	var c: Vector2 = _lens_clip.size * 0.5
	_lens_clip.draw_circle(c, minf(c.x, c.y), Color.WHITE)


func _kill_tween() -> void:
	if _fade_tween != null and _fade_tween.is_valid():
		_fade_tween.kill()
	_fade_tween = null


func _get_palette() -> Node:
	if is_inside_tree():
		return get_node_or_null("/root/Palette")
	return null
