class_name PamukView
extends Control

## Pamuk: the cozy white, chubby, sleepy guide cat who walks up beside the board
## to offer hints (Day 12). Drawn purely with CanvasItem draw_* calls, full rect,
## mouse_filter IGNORE. Clearly larger and plumper than the board cats, with a
## cream-white coat, dark-brown outline, sleepy half-closed eyes, rosy cheeks,
## soft guide scarf + bell, gentle tail swish, hop walk along a path, gaze toward
## look_at_local, and its own rounded speech bubble (max 2 lines).
## Respects SaveManager settings.reduce_motion: appears directly at target with a
## short fade and no hopping or idle tail swish.

signal arrived

const PaletteScript = preload("res://scripts/autoload/palette.gd")
const ArtAssetsScript = preload("res://scripts/core/art_assets.gd")

const DEFAULT_CAT_SIZE: float = 96.0
const MIN_CAT_SIZE: float = 56.0
const MAX_CAT_SIZE: float = 96.0

const HOP_PEAK_PX: float = 20.0
const WALK_MIN_SEC: float = 0.35
const WALK_MAX_SEC: float = 0.72
const WALK_SPEED_PX_PER_SEC: float = 380.0
const ENTER_FADE_SEC: float = 0.16
const REDUCE_FADE_SEC: float = 0.12
const HIDE_FADE_SEC: float = 0.22
const HIDE_SLIDE_PX: float = 34.0
const BUBBLE_FADE_SEC: float = 0.20
const TAIL_SWISH_SPEED: float = 2.6

const BUBBLE_FONT_SIZE: int = 26
const BUBBLE_MAX_LINES: int = 2
const BUBBLE_H_PADDING: float = 22.0
const BUBBLE_V_PADDING: float = 13.0
const BUBBLE_SIDE_MARGIN: float = 12.0
const BUBBLE_TOP_MARGIN: float = 8.0
const BUBBLE_MAX_WIDTH: float = 480.0
const BUBBLE_CORNER_RADIUS: float = 22.0
const BUBBLE_TAIL_HEIGHT: float = 12.0
const BUBBLE_TAIL_HALF_WIDTH: float = 12.0
const BUBBLE_SHADOW_OFFSET: float = 4.0
const BUBBLE_GAP_PX: float = 6.0

var cat_size: float = DEFAULT_CAT_SIZE:
	set(value):
		var clamped: float = clampf(value, MIN_CAT_SIZE, MAX_CAT_SIZE)
		if not is_equal_approx(cat_size, clamped):
			cat_size = clamped
			queue_redraw()

var _shown: bool = false
var _walking: bool = false
var _entering_reduce: bool = false
var _hiding: bool = false
var _has_pos: bool = false

var _pos: Vector2 = Vector2.ZERO
var _start_pos: Vector2 = Vector2.ZERO
var _target_pos: Vector2 = Vector2.ZERO
var _look_at_pos: Vector2 = Vector2.ZERO
var _look_dir: Vector2 = Vector2(0.95, 0.31).normalized()
var _facing_x: float = 1.0

var _walk_elapsed: float = 0.0
var _walk_duration: float = 0.45
var _hop_count: int = 3
var _hop_y: float = 0.0
var _squash: Vector2 = Vector2.ONE
var _lean_rad: float = 0.0

var _alpha: float = 0.0
var _reduce_fade_elapsed: float = 0.0
var _hide_elapsed: float = 0.0
var _hide_start_pos: Vector2 = Vector2.ZERO
var _hide_end_pos: Vector2 = Vector2.ZERO
var _swish_time: float = 0.0

var _speech_text: String = ""
var _bubble_shown: bool = false
var _bubble_alpha: float = 0.0
var _paragraph: TextParagraph = TextParagraph.new()
var _layout_width: float = -1.0
## Day 24 (design 4.5c): cozy yawn animation when last-cat auto-tucks the final cat.
var _yawning: bool = false
var _yawn_elapsed: float = 0.0
var _yawn_amount: float = 0.0
const YAWN_DURATION_SEC: float = 0.95


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false
	set_process(false)
	_paragraph.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_paragraph.break_flags = TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE
	_paragraph.max_lines_visible = BUBBLE_MAX_LINES
	_paragraph.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if not resized.is_connected(_on_resized):
		resized.connect(_on_resized)
	var palette_node: Node = _get_palette()
	if palette_node != null and palette_node.has_signal("theme_changed"):
		if not palette_node.theme_changed.is_connected(_on_theme_changed):
			palette_node.theme_changed.connect(_on_theme_changed)
	_relayout_bubble()
	_sync_processing()


func _exit_tree() -> void:
	set_process(false)
	var palette_node: Node = _get_palette()
	if palette_node != null and palette_node.has_signal("theme_changed"):
		if palette_node.theme_changed.is_connected(_on_theme_changed):
			palette_node.theme_changed.disconnect(_on_theme_changed)


# --- Public API -------------------------------------------------------------------------------

## Sizes Pamuk relative to the board cell size: ~1.2 cell or 96 px, whichever is smaller.
func set_cell_size(cell_px: float) -> void:
	if cell_px <= 0.0:
		cat_size = DEFAULT_CAT_SIZE
		return
	cat_size = clampf(minf(cell_px * 1.2, MAX_CAT_SIZE), MIN_CAT_SIZE, MAX_CAT_SIZE)


## Hops along a path to target_local and looks toward look_at_local. Emits arrived when done.
## With reduce_motion, appears directly at target_local with a quick fade and no hopping.
func walk_to(target_local: Vector2, look_at_local: Vector2) -> void:
	var dest: Vector2 = _clamp_target(target_local)
	var was_visible_and_shown: bool = _shown and visible and _has_pos and _alpha > 0.05

	_hiding = false
	_walking = false
	_entering_reduce = false
	_shown = true
	_target_pos = dest
	_look_at_pos = look_at_local
	_has_pos = true
	visible = true

	if not is_inside_tree():
		_pos = dest
		_hop_y = 0.0
		_squash = Vector2.ONE
		_lean_rad = 0.0
		_alpha = 1.0
		_update_gaze_toward(_look_at_pos)
		queue_redraw()
		arrived.emit.call_deferred()
		return

	if _should_reduce_motion():
		_pos = dest
		_start_pos = dest
		_hop_y = 0.0
		_squash = Vector2.ONE
		_lean_rad = 0.0
		_update_gaze_toward(_look_at_pos)
		_entering_reduce = true
		_reduce_fade_elapsed = 0.0
		_alpha = 0.0
		_sync_processing()
		queue_redraw()
		return

	if was_visible_and_shown:
		_start_pos = _pos
	else:
		_start_pos = _entrance_start_for(dest)
		_pos = _start_pos
		_alpha = 0.0

	var dist: float = _start_pos.distance_to(_target_pos)
	_walk_duration = clampf(dist / WALK_SPEED_PX_PER_SEC, WALK_MIN_SEC, WALK_MAX_SEC)
	_hop_count = clampi(int(ceilf(dist / 64.0)), 2, 5) if dist >= 16.0 else 1
	_walk_elapsed = 0.0
	_hop_y = 0.0
	_squash = Vector2.ONE
	_lean_rad = 0.0
	_walking = true

	var walk_delta: Vector2 = _target_pos - _start_pos
	if walk_delta.length_squared() > 4.0:
		_update_gaze_toward(_target_pos)
	else:
		_update_gaze_toward(_look_at_pos)

	_sync_processing()
	queue_redraw()


## Shows a rounded speech bubble above Pamuk (2 lines max) until hide_pamuk().
func say(text: String) -> void:
	_hiding = false
	_shown = true
	visible = true

	if not _has_pos:
		_pos = _default_position()
		_target_pos = _pos
		_has_pos = true
		_look_at_pos = _pos + Vector2(80.0, 40.0)
		_update_gaze_toward(_look_at_pos)

	_speech_text = text
	_bubble_shown = not text.is_empty()
	_layout_width = -1.0
	_relayout_bubble()

	if not is_inside_tree() or _should_reduce_motion():
		if not _entering_reduce:
			_alpha = 1.0
		_bubble_alpha = 1.0 if _bubble_shown else 0.0
	else:
		if not _walking and _alpha < 0.01:
			_alpha = 0.01
		if _bubble_shown:
			if _bubble_alpha <= 0.0:
				_bubble_alpha = 0.01
		else:
			_bubble_alpha = 0.0

	_sync_processing()
	queue_redraw()


## Day 24 (design 4.5c): Pamuk peeks beside the last awake cat and lets out a cozy yawn.
func yawn_at(target_local: Vector2, look_at_local: Vector2) -> void:
	_speech_text = ""
	_bubble_shown = false
	_bubble_alpha = 0.0
	_yawning = true
	_yawn_elapsed = 0.0
	_yawn_amount = 0.85 if _should_reduce_motion() else 0.01
	walk_to(target_local, look_at_local)
	_sync_processing()
	queue_redraw()


func is_yawning() -> bool:
	return _yawning


## Hides Pamuk and its speech bubble (walks/fades out; instant with reduce_motion).
## Cancels any active walk so arrived is not emitted afterwards.
func hide_pamuk() -> void:
	_yawning = false
	_yawn_amount = 0.0
	_shown = false
	_walking = false
	_entering_reduce = false
	_speech_text = ""
	_bubble_shown = false
	_bubble_alpha = 0.0
	_hop_y = 0.0
	_squash = Vector2.ONE
	_lean_rad = 0.0

	if not visible or _alpha <= 0.002 or not is_inside_tree() or _should_reduce_motion():
		_hiding = false
		_alpha = 0.0
		visible = false
		_sync_processing()
		queue_redraw()
		return

	_hiding = true
	_hide_elapsed = 0.0
	_hide_start_pos = _pos
	var exit_dir: float = -1.0 if (size.x > 0.0 and _pos.x < size.x * 0.5) else 1.0
	_hide_end_pos = _pos + Vector2(exit_dir * HIDE_SLIDE_PX, 0.0)
	_sync_processing()
	queue_redraw()


func is_shown() -> bool:
	return _shown


func is_walking() -> bool:
	return _walking


func current_position() -> Vector2:
	return _pos


func speech_text() -> String:
	return _speech_text


func look_direction() -> Vector2:
	return _look_dir


# --- Animation update -------------------------------------------------------------------------

func _process(delta: float) -> void:
	var dt: float = maxf(delta, 0.0)
	var dirty: bool = false
	var should_emit_arrived: bool = false

	if _entering_reduce:
		_reduce_fade_elapsed += dt
		var t: float = clampf(_reduce_fade_elapsed / REDUCE_FADE_SEC, 0.0, 1.0)
		_alpha = t
		if _bubble_shown:
			_bubble_alpha = 1.0
		dirty = true
		if _reduce_fade_elapsed >= REDUCE_FADE_SEC:
			_entering_reduce = false
			_alpha = 1.0
			should_emit_arrived = true

	elif _walking:
		_walk_elapsed += dt
		var u: float = clampf(_walk_elapsed / maxf(_walk_duration, 0.001), 0.0, 1.0)
		var path_t: float = _ease_in_out_quad(u)
		_pos = _start_pos.lerp(_target_pos, path_t)

		var hop_total: float = u * float(_hop_count)
		var hop_phase: float = fmod(hop_total, 1.0)
		if u >= 1.0:
			hop_phase = 0.0
		var hop_arc: float = sin(hop_phase * PI)
		_hop_y = hop_arc * HOP_PEAK_PX

		# Cute squash at touchdown and slight stretch at hop apex.
		var stretch_factor: float = hop_arc * 2.0 - 1.0
		if u >= 1.0:
			_squash = Vector2.ONE
			_lean_rad = 0.0
		else:
			var sx: float = 1.0 - 0.07 * stretch_factor
			var sy: float = 1.0 + 0.08 * stretch_factor
			_squash = Vector2(sx, sy)
			var move_dir: float = 1.0 if _target_pos.x >= _start_pos.x else -1.0
			_lean_rad = move_dir * 0.07 * hop_arc

		_alpha = minf(1.0, _alpha + dt / ENTER_FADE_SEC)

		# Blend gaze smoothly toward look_at_local on the final third of the walk.
		if u >= 0.65:
			_update_gaze_toward(_look_at_pos)

		_swish_time += dt * 1.6
		dirty = true

		if _walk_elapsed >= _walk_duration:
			_walking = false
			_pos = _target_pos
			_hop_y = 0.0
			_squash = Vector2.ONE
			_lean_rad = 0.0
			_alpha = 1.0
			_update_gaze_toward(_look_at_pos)
			should_emit_arrived = true

	elif _hiding:
		_hide_elapsed += dt
		var t: float = clampf(_hide_elapsed / HIDE_FADE_SEC, 0.0, 1.0)
		var ease_t: float = t * t
		_pos = _hide_start_pos.lerp(_hide_end_pos, ease_t)
		_hop_y = sin(t * PI) * (HOP_PEAK_PX * 0.35)
		_alpha = 1.0 - t
		dirty = true
		if _hide_elapsed >= HIDE_FADE_SEC:
			_hiding = false
			_alpha = 0.0
			_hop_y = 0.0
			visible = false

	elif _shown:
		if _alpha < 1.0:
			_alpha = minf(1.0, _alpha + dt / ENTER_FADE_SEC)
			dirty = true
		if not _should_reduce_motion():
			_swish_time += dt
			dirty = true

	if _shown and _bubble_shown and _bubble_alpha < 1.0:
		if _should_reduce_motion():
			_bubble_alpha = 1.0
		else:
			_bubble_alpha = minf(1.0, _bubble_alpha + dt / BUBBLE_FADE_SEC)
		dirty = true

	if _yawning:
		_yawn_elapsed += dt
		if _yawn_elapsed >= YAWN_DURATION_SEC:
			_yawning = false
			_yawn_amount = 0.0
		else:
			var yu: float = clampf(_yawn_elapsed / YAWN_DURATION_SEC, 0.0, 1.0)
			_yawn_amount = sin(yu * PI)
		dirty = true

	if dirty:
		queue_redraw()
	_sync_processing()

	if should_emit_arrived:
		arrived.emit()


func _should_process() -> bool:
	if not is_inside_tree():
		return false
	if _walking or _entering_reduce or _hiding or _yawning:
		return true
	if _shown:
		if _alpha < 0.999:
			return true
		if _bubble_shown and _bubble_alpha < 0.999:
			return true
		if not _should_reduce_motion():
			return true
	return false


func _sync_processing() -> void:
	set_process(_should_process())


func _clamp_target(raw: Vector2) -> Vector2:
	if size.x <= 0.0 or size.y <= 0.0:
		return raw
	var margin_x: float = cat_size * 0.46
	var margin_top: float = cat_size * 0.62
	var margin_bottom: float = cat_size * 0.44
	var x: float = raw.x
	var y: float = raw.y
	if size.x > margin_x * 2.0:
		x = clampf(x, margin_x, size.x - margin_x)
	if size.y > margin_top + margin_bottom:
		y = clampf(y, margin_top, size.y - margin_bottom)
	return Vector2(x, y)


func _entrance_start_for(dest: Vector2) -> Vector2:
	var step_out: float = cat_size * 1.55
	if size.x > 0.0:
		var dist_left: float = dest.x
		var dist_right: float = size.x - dest.x
		if dist_left <= dist_right:
			return Vector2(minf(dest.x - step_out, -cat_size * 0.35), dest.y)
		return Vector2(maxf(dest.x + step_out, size.x + cat_size * 0.35), dest.y)
	return dest + Vector2(-step_out, 0.0)


func _default_position() -> Vector2:
	if size.x > 0.0 and size.y > 0.0:
		return Vector2(size.x * 0.5, size.y * 0.5)
	return Vector2(180.0, 220.0)


func _update_gaze_toward(point: Vector2) -> void:
	var delta_v: Vector2 = point - _pos
	if delta_v.length_squared() < 1.0:
		if size.x > 0.0:
			_facing_x = 1.0 if _pos.x <= size.x * 0.5 else -1.0
		_look_dir = Vector2(_facing_x * 0.9, 0.35).normalized()
		return
	_look_dir = delta_v.normalized()
	if absf(delta_v.x) > 4.0:
		_facing_x = 1.0 if delta_v.x >= 0.0 else -1.0


func _on_resized() -> void:
	_layout_width = -1.0
	_relayout_bubble()


func _on_theme_changed(_is_night: bool) -> void:
	queue_redraw()


# --- Speech bubble layout ---------------------------------------------------------------------

func _font() -> Font:
	var f: Font = get_theme_default_font() if is_inside_tree() else null
	if f == null or f == ThemeDB.fallback_font:
		f = ArtAssetsScript.ui_font("semibold")
	return f


func _max_bubble_text_width() -> float:
	var avail: float = size.x if size.x > 0.0 else BUBBLE_MAX_WIDTH + BUBBLE_SIDE_MARGIN * 2.0
	var max_box: float = minf(avail - BUBBLE_SIDE_MARGIN * 2.0, BUBBLE_MAX_WIDTH)
	return maxf(96.0, max_box - BUBBLE_H_PADDING * 2.0)


func _relayout_bubble() -> void:
	var width: float = _max_bubble_text_width()
	if is_equal_approx(width, _layout_width) and (_speech_text.is_empty() or _paragraph.get_line_count() > 0):
		return
	_layout_width = width
	_paragraph.clear()
	var font: Font = _font()
	if font != null and not _speech_text.is_empty():
		_paragraph.add_string(_speech_text, font, BUBBLE_FONT_SIZE)
	_paragraph.width = width
	queue_redraw()


func _text_block_size() -> Vector2:
	var lines: int = mini(_paragraph.get_line_count(), BUBBLE_MAX_LINES)
	var w: float = 0.0
	var h: float = 0.0
	for i: int in range(lines):
		w = maxf(w, _paragraph.get_line_width(i))
		h += _paragraph.get_line_size(i).y
	if lines == 0:
		var font: Font = _font()
		h = font.get_height(BUBBLE_FONT_SIZE) if font != null else float(BUBBLE_FONT_SIZE)
	return Vector2(w, h)


func _bubble_size() -> Vector2:
	var block: Vector2 = _text_block_size()
	return Vector2(
		maxf(block.x + BUBBLE_H_PADDING * 2.0, 128.0),
		block.y + BUBBLE_V_PADDING * 2.0
	)


# --- Drawing ----------------------------------------------------------------------------------

func _draw() -> void:
	if not visible or _alpha <= 0.002 or not _has_pos:
		return

	var is_night: bool = _is_night_mode()
	var outline: Color = _outline_color()
	var lamp: Color = _lamp_color()
	var s: float = cat_size
	var a: float = _alpha

	_draw_pamuk(s, outline, lamp, is_night, a)

	if _bubble_shown and not _speech_text.is_empty() and _bubble_alpha > 0.002:
		_draw_speech_bubble(s, is_night, a * _bubble_alpha)


func _draw_pamuk(
	s: float,
	outline: Color,
	lamp: Color,
	is_night: bool,
	a: float
) -> void:
	var ground_y: float = _pos.y + s * 0.36
	var ground: Vector2 = Vector2(_pos.x, ground_y)

	# Ground contact shadow stays anchored on the floor while Pamuk hops.
	var hop_frac: float = clampf(_hop_y / maxf(HOP_PEAK_PX, 1.0), 0.0, 1.0)
	var shadow_scale: float = lerpf(1.0, 0.72, hop_frac)
	var shadow_alpha: float = (0.20 if is_night else 0.16) * lerpf(1.0, 0.55, hop_frac) * a
	draw_colored_polygon(
		_ellipse_points(ground, s * 0.40 * shadow_scale, s * 0.088 * shadow_scale, 24),
		Color(outline.r, outline.g, outline.b, shadow_alpha)
	)

	# Subtle warm guide aura behind Pamuk.
	var aura_center: Vector2 = Vector2(_pos.x, _pos.y - _hop_y - s * 0.12)
	var aura_strength: float = 1.35 if is_night else 0.85
	draw_circle(aura_center, s * 0.62, Color(lamp.r, lamp.g, lamp.b, 0.10 * aura_strength * a))
	draw_circle(aura_center, s * 0.48, Color(lamp.r, lamp.g, lamp.b, 0.14 * aura_strength * a))

	# Choose the matching illustrated Pamuk pose sprite.
	var pose: String = "idle"
	if _yawn_amount > 0.12:
		pose = "yawn"
	elif _walking or _hiding:
		pose = "walk"
	elif _bubble_shown and not _speech_text.is_empty():
		pose = "talk"
	var ptex: Texture2D = ArtAssetsScript.pamuk(pose)
	if ptex == null:
		return

	# Transform around Pamuk's feet for hop squash-and-stretch, breath, and lean.
	var breath: float = 0.0 if _should_reduce_motion() else sin(_swish_time * 1.8) * 0.018
	var pivot: Vector2 = Vector2(_pos.x, ground_y - _hop_y)
	var sc: Vector2 = Vector2(_squash.x * (1.0 + breath), _squash.y * (1.0 - breath * 0.5))
	draw_set_transform(pivot, _lean_rad, sc)

	var draw_w: float = s * 1.18
	var draw_h: float = s * 1.12
	var dst: Rect2 = Rect2(Vector2(-draw_w * 0.5, -draw_h + s * 0.06), Vector2(draw_w, draw_h))
	var mod: Color = Color(1.0, 0.97, 0.91, a) if is_night else Color(1.0, 1.0, 1.0, a)
	# Source idle/yawn/walk face right; talk faces slightly left.
	var flip_h: bool = (_facing_x < 0.0) if pose != "talk" else (_facing_x > 0.0)
	ArtAssetsScript.draw_contain(self, ptex, dst, mod, flip_h)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_speech_bubble(s: float, is_night: bool, alpha: float) -> void:
	var bsize: Vector2 = _bubble_size()
	var pamuk_top_y: float = _pos.y - _hop_y - s * 0.68
	var pamuk_bottom_y: float = _pos.y - _hop_y + s * 0.44

	var tail_on_bottom: bool = true
	var bx: float = _pos.x - bsize.x * 0.5
	if size.x > bsize.x + BUBBLE_SIDE_MARGIN * 2.0:
		bx = clampf(bx, BUBBLE_SIDE_MARGIN, size.x - BUBBLE_SIDE_MARGIN - bsize.x)

	var by: float = pamuk_top_y - BUBBLE_GAP_PX - BUBBLE_TAIL_HEIGHT - bsize.y
	if size.y > 0.0 and by < BUBBLE_TOP_MARGIN:
		var below_y: float = pamuk_bottom_y + BUBBLE_GAP_PX + BUBBLE_TAIL_HEIGHT
		if below_y + bsize.y + BUBBLE_SIDE_MARGIN <= size.y:
			tail_on_bottom = false
			by = below_y
		else:
			by = BUBBLE_TOP_MARGIN

	var rect: Rect2 = Rect2(Vector2(bx, by), bsize)
	var rad: float = minf(BUBBLE_CORNER_RADIUS, minf(rect.size.x, rect.size.y) * 0.5)
	var tail_min_x: float = rect.position.x + rad + BUBBLE_TAIL_HALF_WIDTH + 2.0
	var tail_max_x: float = rect.end.x - rad - BUBBLE_TAIL_HALF_WIDTH - 2.0
	var tail_cx: float = rect.position.x + rect.size.x * 0.5
	if tail_max_x > tail_min_x:
		tail_cx = clampf(_pos.x, tail_min_x, tail_max_x)

	var text_col_base: Color = _palette_color("text")
	var fill_base: Color
	var border_base: Color
	if is_night:
		fill_base = _palette_color("grid").lerp(PaletteScript.NIGHT["lamp"], 0.08)
		border_base = PaletteScript.NIGHT["lamp"]
	else:
		fill_base = PaletteScript.DAY["bg"].lightened(0.55)
		border_base = PaletteScript.DAY["text"]

	var fill_col: Color = Color(fill_base.r, fill_base.g, fill_base.b, alpha)
	var border_col: Color = Color(border_base.r, border_base.g, border_base.b, 0.58 * alpha)
	var shadow_base: Color = PaletteScript.DAY["text"]
	var shadow_col: Color = Color(shadow_base.r, shadow_base.g, shadow_base.b, (0.30 if is_night else 0.12) * alpha)
	var text_col: Color = Color(text_col_base.r, text_col_base.g, text_col_base.b, alpha)

	var outline_pts: PackedVector2Array = _bubble_points(rect, rad, tail_cx, tail_on_bottom)
	var shadow_pts: PackedVector2Array = outline_pts.duplicate()
	for i: int in range(shadow_pts.size()):
		shadow_pts[i] += Vector2(0.0, BUBBLE_SHADOW_OFFSET)

	draw_colored_polygon(shadow_pts, shadow_col)
	draw_colored_polygon(outline_pts, fill_col)
	draw_polyline(_close_polyline(outline_pts), border_col, 2.5, true)

	var block: Vector2 = _text_block_size()
	var text_pos: Vector2 = Vector2(
		rect.position.x + (rect.size.x - _paragraph.width) * 0.5,
		rect.position.y + (rect.size.y - block.y) * 0.5
	)
	_paragraph.draw(get_canvas_item(), text_pos, text_col)


func _bubble_points(r: Rect2, rad: float, tail_cx: float, tail_on_bottom: bool) -> PackedVector2Array:
	var pts: PackedVector2Array = PackedVector2Array()
	var segs: int = 8
	var corners: Array[Vector2] = [
		Vector2(r.end.x - rad, r.position.y + rad),
		Vector2(r.end.x - rad, r.end.y - rad),
		Vector2(r.position.x + rad, r.end.y - rad),
		Vector2(r.position.x + rad, r.position.y + rad),
	]
	var starts: Array[float] = [-PI * 0.5, 0.0, PI * 0.5, PI]
	for c: int in range(4):
		for i: int in range(segs + 1):
			var ang: float = starts[c] + PI * 0.5 * float(i) / float(segs)
			pts.append(corners[c] + Vector2(cos(ang), sin(ang)) * rad)
		if c == 1 and tail_on_bottom:
			var by: float = r.end.y
			pts.append(Vector2(tail_cx + BUBBLE_TAIL_HALF_WIDTH, by))
			pts.append(Vector2(tail_cx + 3.0, by + BUBBLE_TAIL_HEIGHT - 2.0))
			pts.append(Vector2(tail_cx, by + BUBBLE_TAIL_HEIGHT))
			pts.append(Vector2(tail_cx - 3.0, by + BUBBLE_TAIL_HEIGHT - 2.0))
			pts.append(Vector2(tail_cx - BUBBLE_TAIL_HALF_WIDTH, by))
		elif c == 3 and not tail_on_bottom:
			var ty: float = r.position.y
			pts.append(Vector2(tail_cx - BUBBLE_TAIL_HALF_WIDTH, ty))
			pts.append(Vector2(tail_cx - 3.0, ty - BUBBLE_TAIL_HEIGHT + 2.0))
			pts.append(Vector2(tail_cx, ty - BUBBLE_TAIL_HEIGHT))
			pts.append(Vector2(tail_cx + 3.0, ty - BUBBLE_TAIL_HEIGHT + 2.0))
			pts.append(Vector2(tail_cx + BUBBLE_TAIL_HALF_WIDTH, ty))
	return pts


# --- Geometry helpers -------------------------------------------------------------------------

func _ellipse_points(center: Vector2, rx: float, ry: float, segments: int) -> PackedVector2Array:
	var pts: PackedVector2Array = PackedVector2Array()
	pts.resize(segments)
	for i: int in range(segments):
		var t: float = float(i) / float(segments) * TAU
		pts[i] = center + Vector2(cos(t) * rx, sin(t) * ry)
	return pts


func _close_polyline(pts: PackedVector2Array) -> PackedVector2Array:
	var closed: PackedVector2Array = pts.duplicate()
	if not closed.is_empty():
		closed.append(closed[0])
	return closed


func _ease_in_out_quad(t: float) -> float:
	var x: float = clampf(t, 0.0, 1.0)
	if x < 0.5:
		return 2.0 * x * x
	return 1.0 - pow(-2.0 * x + 2.0, 2.0) * 0.5


# --- Palette & settings helpers ---------------------------------------------------------------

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
	if PaletteScript.DAY.has(key):
		return PaletteScript.DAY[key]
	if PaletteScript.NIGHT.has(key):
		return PaletteScript.NIGHT[key]
	return Color.WHITE


func _outline_color() -> Color:
	return PaletteScript.DAY["text"]


func _lamp_color() -> Color:
	return PaletteScript.NIGHT["lamp"]

