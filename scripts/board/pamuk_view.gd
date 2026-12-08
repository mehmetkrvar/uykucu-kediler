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

## Painted Pamuk poses (assets/art/cats/pamuk, never recoloured); the procedural Pamuk is the fallback.
const POSE_FADE_SEC: float = 0.15
## Picture box relative to cat_size, bottom slightly below the ground line (the picture has its own soft shadow).
const POSE_BOX_W: float = 1.12
const POSE_BOX_H: float = 1.08
const POSE_GROUND_DROP: float = 0.05
const POSE_NIGHT_TINT: Color = Color(0.95, 0.92, 0.86, 1.0)

## Shows the sad pose while idle (no speech, not walking).
var sad: bool = false:
	set(value):
		if sad != value:
			sad = value
			queue_redraw()

var _pose: String = ""
var _prev_pose: String = ""
var _pose_fade: float = 1.0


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

	if _sync_pose(true):
		dirty = true
	if _pose_fade < 1.0:
		_pose_fade = minf(1.0, _pose_fade + dt / POSE_FADE_SEC)
		if _pose_fade >= 1.0:
			_prev_pose = ""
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
	if _pose_fade < 1.0:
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
	if f == null:
		f = ThemeDB.fallback_font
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
	var fur: Color = _fur_color(is_night)
	var lamp: Color = _lamp_color()
	var s: float = cat_size
	var a: float = _alpha

	_draw_pamuk(s, fur, outline, lamp, is_night, a)

	if _bubble_shown and not _speech_text.is_empty() and _bubble_alpha > 0.002:
		_draw_speech_bubble(s, is_night, a * _bubble_alpha)


func _draw_pamuk(
	s: float,
	fur: Color,
	outline: Color,
	lamp: Color,
	is_night: bool,
	a: float
) -> void:
	var lw: float = clampf(s * 0.032, 2.2, 3.4)
	var ground_y: float = _pos.y + s * 0.36
	var ground: Vector2 = Vector2(_pos.x, ground_y)

	# Ground contact shadow stays anchored on the floor while Pamuk hops.
	var hop_frac: float = clampf(_hop_y / maxf(HOP_PEAK_PX, 1.0), 0.0, 1.0)
	var shadow_scale: float = lerpf(1.0, 0.72, hop_frac)
	var shadow_alpha: float = (0.20 if is_night else 0.16) * lerpf(1.0, 0.55, hop_frac) * a
	draw_colored_polygon(
		_ellipse_points(ground, s * 0.40 * shadow_scale, s * 0.088 * shadow_scale, 28),
		Color(outline.r, outline.g, outline.b, shadow_alpha)
	)

	# Subtle warm guide aura behind Pamuk so the white guide cat reads distinctly on any backdrop.
	var aura_center: Vector2 = Vector2(_pos.x, _pos.y - _hop_y - s * 0.12)
	var aura_strength: float = 1.35 if is_night else 0.90
	draw_circle(aura_center, s * 0.62, Color(lamp.r, lamp.g, lamp.b, 0.10 * aura_strength * a))
	draw_circle(aura_center, s * 0.48, Color(lamp.r, lamp.g, lamp.b, 0.14 * aura_strength * a))

	# Transform around Pamuk's feet for cozy hop squash-and-stretch and forward lean.
	var pivot: Vector2 = Vector2(_pos.x, ground_y - _hop_y)

	# Painted poses: same hop, squash, lean, breathing and facing as the procedural Pamuk.
	_sync_pose(false)
	var pose_tex: Texture2D = ArtAssets.pamuk(_pose)
	if pose_tex != null:
		var pose_breath: float = 0.0 if _should_reduce_motion() else sin(_swish_time * 1.8) * 0.014
		draw_set_transform(pivot, _lean_rad, _squash * Vector2(1.0 + pose_breath * 0.5, 1.0 + pose_breath))
		var tint: Color = POSE_NIGHT_TINT if is_night else Color.WHITE
		if not _prev_pose.is_empty() and _pose_fade < 1.0:
			_draw_pose_picture(ArtAssets.pamuk(_prev_pose), _prev_pose, s, tint, a * (1.0 - _pose_fade))
			_draw_pose_picture(pose_tex, _pose, s, tint, a * clampf(_pose_fade * 1.6, 0.0, 1.0))
		else:
			_draw_pose_picture(pose_tex, _pose, s, tint, a)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		return

	draw_set_transform(pivot, _lean_rad, _squash)

	var out_col: Color = Color(outline.r, outline.g, outline.b, a)
	var fur_col: Color = Color(fur.r, fur.g, fur.b, a)
	var shade_base: Color = fur.darkened(0.065 if is_night else 0.055)
	var shade_col: Color = Color(shade_base.r, shade_base.g, shade_base.b, a)
	var f: float = _facing_x

	# 1) Fluffy swishing tail behind the body.
	var swish: float = 0.0 if _should_reduce_motion() else sin(_swish_time * TAIL_SWISH_SPEED)
	var t0: Vector2 = Vector2(-f * s * 0.27, -s * 0.24)
	var t1: Vector2 = Vector2(-f * s * (0.48 + 0.03 * swish), -s * (0.20 - 0.03 * swish))
	var t2: Vector2 = Vector2(-f * s * (0.56 - 0.04 * swish), -s * (0.44 + 0.05 * swish))
	var t3: Vector2 = Vector2(-f * s * (0.44 - 0.08 * swish), -s * (0.56 + 0.05 * swish))
	var tail_pts: PackedVector2Array = _sample_cubic_bezier(t0, t1, t2, t3, 16)
	var tail_w: float = clampf(s * 0.125, 7.5, 13.0)
	draw_polyline(tail_pts, out_col, tail_w + lw * 2.0, true)
	draw_circle(tail_pts[tail_pts.size() - 1], (tail_w + lw * 2.0) * 0.5, out_col)
	draw_polyline(tail_pts, shade_col, tail_w, true)
	draw_circle(tail_pts[tail_pts.size() - 1], tail_w * 0.5, shade_col)
	# Fluffy highlight along the upper curve of the tail tip.
	draw_circle(tail_pts[tail_pts.size() - 1] + Vector2(0.0, -tail_w * 0.12), tail_w * 0.34, fur_col)

	# 2) Round, extra-chubby marshmallow body.
	var breath: float = 0.0 if _should_reduce_motion() else sin(_swish_time * 1.8) * 0.014
	var body_rx: float = s * 0.42 * (1.0 + breath)
	var body_ry: float = s * 0.315 * (1.0 + breath)
	var body_c: Vector2 = Vector2(0.0, -s * 0.315)
	var body_pts: PackedVector2Array = _ellipse_points(body_c, body_rx, body_ry, 32)
	draw_colored_polygon(body_pts, fur_col)

	# Soft belly warmth shading on the lower flank.
	var belly_pts: PackedVector2Array = _ellipse_points(
		Vector2(f * s * 0.03, body_c.y + body_ry * 0.24),
		body_rx * 0.72,
		body_ry * 0.58,
		24
	)
	draw_colored_polygon(belly_pts, shade_col)
	draw_polyline(_close_polyline(body_pts), out_col, lw, true)

	# 3) Plump white front paws tucked neatly at the base.
	var paw_rx: float = s * 0.095
	var paw_ry: float = s * 0.062
	var paw_y: float = -s * 0.055 - hop_frac * s * 0.03
	var paw_dx: float = s * 0.165
	var bean_base: Color = Color("#F4A4B4")
	var bean_col: Color = Color(bean_base.r, bean_base.g, bean_base.b, 0.78 * a)
	for side: float in [-1.0, 1.0]:
		var pc: Vector2 = Vector2(side * paw_dx + f * s * 0.03, paw_y)
		var paw_pts: PackedVector2Array = _ellipse_points(pc, paw_rx, paw_ry, 18)
		draw_colored_polygon(paw_pts, fur_col)
		if hop_frac > 0.2:
			draw_circle(pc + Vector2(0.0, paw_ry * 0.18), paw_ry * 0.38, bean_col)
		draw_polyline(_close_polyline(paw_pts), out_col, lw * 0.88, true)

	# 4) Cozy pastel guide scarf + tiny golden bell at the neck.
	_draw_guide_scarf(s, f, out_col, lamp, is_night, lw, a)

	# 5) Big round chubby head, ears, forehead fluff tuft, sleepy eyes, rosy cheeks.
	_draw_pamuk_head(s, f, fur_col, shade_col, out_col, lw, a)

	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## Pose picture name: yawn, walk (walking / leaving), talk (speech bubble), sad, idle.
func _pose_name() -> String:
	if _yawning:
		return "yawn"
	if _walking or _hiding:
		return "walk"
	if _bubble_shown and not _speech_text.is_empty():
		return "talk"
	if sad:
		return "sad"
	return "idle"


## Current painted pose ("" before the first draw).
func pose_name() -> String:
	return _pose


## Starts a cross-fade when the pose changes (instant with reduce motion). Returns true on change.
func _sync_pose(allow_fade: bool) -> bool:
	var want: String = _pose_name()
	if want == _pose:
		return false
	var can_fade: bool = (
		allow_fade
		and not _pose.is_empty()
		and is_inside_tree()
		and not _should_reduce_motion()
		and _alpha > 0.05
	)
	if can_fade:
		_prev_pose = _pose
		_pose_fade = 0.0
	else:
		_prev_pose = ""
		_pose_fade = 1.0
	_pose = want
	return true


## Draws one pose picture in Pamuk's local frame (origin = feet), bottom-centred, facing _facing_x.
## The painted poses face right, except "talk" which is painted facing left.
func _draw_pose_picture(tex: Texture2D, pose: String, s: float, tint: Color, alpha: float) -> void:
	if tex == null or alpha <= 0.002:
		return
	var ts: Vector2 = tex.get_size()
	if ts.x <= 0.0 or ts.y <= 0.0:
		return
	var k: float = minf(s * POSE_BOX_W / ts.x, s * POSE_BOX_H / ts.y)
	var d: Vector2 = ts * k
	var bottom: float = s * POSE_GROUND_DROP
	var r: Rect2 = Rect2(Vector2(-d.x * 0.5, bottom - d.y), d)
	var painted_facing: float = -1.0 if pose == "talk" else 1.0
	if _facing_x * painted_facing < 0.0:
		# A negative width flips the texture in place (the rect keeps its position).
		r = Rect2(r.position, Vector2(-d.x, d.y))
	draw_texture_rect(tex, r, false, Color(tint.r, tint.g, tint.b, alpha))


func _draw_guide_scarf(
	s: float,
	f: float,
	out_col: Color,
	lamp: Color,
	is_night: bool,
	lw: float,
	a: float
) -> void:
	var scarf_base: Color = _scarf_color(is_night)
	var scarf_col: Color = Color(scarf_base.r, scarf_base.g, scarf_base.b, a)
	var scarf_dark: Color = scarf_base.darkened(0.14)
	var scarf_dark_col: Color = Color(scarf_dark.r, scarf_dark.g, scarf_dark.b, a)

	# Small cozy fluttering scarf tail on the back side.
	var tail_pts: PackedVector2Array = PackedVector2Array([
		Vector2(-f * s * 0.22, -s * 0.51),
		Vector2(-f * s * 0.33, -s * 0.42),
		Vector2(-f * s * 0.25, -s * 0.34),
		Vector2(-f * s * 0.14, -s * 0.45),
	])
	draw_colored_polygon(tail_pts, scarf_dark_col)
	draw_polyline(_close_polyline(tail_pts), out_col, lw * 0.80, true)

	# Soft curved scarf collar band across the neck.
	var band_pts: PackedVector2Array = _ellipse_points(Vector2(f * s * 0.02, -s * 0.505), s * 0.295, s * 0.072, 22)
	draw_colored_polygon(band_pts, scarf_col)
	draw_polyline(_close_polyline(band_pts), out_col, lw * 0.85, true)

	# Tiny golden bell hanging cleanly at the center of the collar.
	var bell_c: Vector2 = Vector2(f * s * 0.07, -s * 0.445)
	var bell_r: float = clampf(s * 0.056, 3.8, 6.2)
	var bell_col: Color = Color(lamp.r, lamp.g, lamp.b, a)
	draw_circle(bell_c, bell_r, bell_col)
	draw_circle(bell_c + Vector2(-bell_r * 0.26, -bell_r * 0.26), bell_r * 0.28, Color(1.0, 1.0, 1.0, 0.72 * a))
	draw_arc(bell_c, bell_r, 0.0, TAU, 18, out_col, lw * 0.75, true)
	draw_line(
		bell_c + Vector2(-bell_r * 0.55, bell_r * 0.22),
		bell_c + Vector2(bell_r * 0.55, bell_r * 0.22),
		out_col,
		maxf(lw * 0.50, 1.0),
		true
	)


func _draw_pamuk_head(
	s: float,
	f: float,
	fur_col: Color,
	shade_col: Color,
	out_col: Color,
	lw: float,
	a: float
) -> void:
	var hc: Vector2 = Vector2(f * s * 0.03, -s * 0.695)
	var rx: float = s * 0.355
	var ry: float = s * 0.282

	var t_l_outer: float = -2.62
	var t_l_inner: float = -1.94
	var t_r_inner: float = -1.20
	var t_r_outer: float = -0.52

	# Gently relaxed cozy guide-cat ears.
	var left_tip: Vector2 = hc + Vector2(-rx * 0.80, -ry * 1.32)
	var right_tip: Vector2 = hc + Vector2(rx * 0.80, -ry * 1.32)

	var silhouette: PackedVector2Array = PackedVector2Array()
	_append_ellipse_arc(silhouette, hc, rx, ry, t_l_inner, t_r_inner, 10)
	_append_rounded_tip(
		silhouette,
		_ellipse_pt(hc, rx, ry, t_r_inner),
		right_tip,
		_ellipse_pt(hc, rx, ry, t_r_outer)
	)
	_append_ellipse_arc(silhouette, hc, rx, ry, t_r_outer, t_l_outer + TAU, 26)
	_append_rounded_tip(
		silhouette,
		_ellipse_pt(hc, rx, ry, t_l_outer),
		left_tip,
		_ellipse_pt(hc, rx, ry, t_l_inner)
	)

	draw_colored_polygon(silhouette, fur_col)

	# Soft pink inner ear triangles.
	var ear_pink: Color = Color(0.96, 0.72, 0.77, 0.88 * a)
	_draw_inner_ear(
		_ellipse_pt(hc, rx, ry, t_l_outer),
		left_tip,
		_ellipse_pt(hc, rx, ry, t_l_inner),
		ear_pink
	)
	_draw_inner_ear(
		_ellipse_pt(hc, rx, ry, t_r_inner),
		right_tip,
		_ellipse_pt(hc, rx, ry, t_r_outer),
		ear_pink
	)

	# Seamless head + ears outline.
	draw_polyline(_close_polyline(silhouette), out_col, lw, true)

	# Cute little fluffy white forehead tuft between the ears (signature Pamuk curl!).
	var tuft_base: Vector2 = Vector2(hc.x, hc.y - ry * 0.94)
	var tuft_pts: PackedVector2Array = PackedVector2Array([
		tuft_base + Vector2(-s * 0.055, s * 0.025),
		tuft_base + Vector2(-s * 0.030, -s * 0.058),
		tuft_base + Vector2(s * 0.010, -s * 0.020),
		tuft_base + Vector2(s * 0.048, -s * 0.048),
		tuft_base + Vector2(s * 0.055, s * 0.028),
	])
	draw_colored_polygon(tuft_pts, fur_col)
	draw_polyline(
		PackedVector2Array([tuft_pts[0], tuft_pts[1], tuft_pts[2], tuft_pts[3], tuft_pts[4]]),
		out_col,
		lw * 0.78,
		true
	)

	# Shift facial features gently in the direction of look_at_local.
	var gaze_shift: Vector2 = Vector2(_look_dir.x * s * 0.055, _look_dir.y * s * 0.024)
	var fc: Vector2 = hc + gaze_shift

	# Soft rosy pink cheeks.
	var blush_col: Color = Color(0.96, 0.60, 0.67, 0.50 * a)
	for side: float in [-1.0, 1.0]:
		var cheek_c: Vector2 = fc + Vector2(side * rx * 0.54, ry * 0.24)
		draw_colored_polygon(_ellipse_points(cheek_c, rx * 0.19, ry * 0.135, 14), blush_col)

	# Delicate whiskers on both cheeks.
	var whisker_col: Color = Color(out_col.r, out_col.g, out_col.b, 0.58 * a)
	var whisker_w: float = maxf(lw * 0.52, 1.1)
	for side: float in [-1.0, 1.0]:
		draw_line(
			hc + Vector2(side * rx * 0.72, ry * 0.10),
			hc + Vector2(side * rx * 1.10, ry * 0.01),
			whisker_col,
			whisker_w,
			true
		)
		draw_line(
			hc + Vector2(side * rx * 0.72, ry * 0.25),
			hc + Vector2(side * rx * 1.10, ry * 0.29),
			whisker_col,
			whisker_w,
			true
		)

	# Signature sleepy half-closed eyes looking toward look_at_local.
	var eye_dx: float = rx * 0.37
	var eye_y: float = fc.y - ry * 0.02
	var eye_r: float = clampf(s * 0.060, 3.6, 6.4)
	var pupil_shift: Vector2 = Vector2(_look_dir.x * eye_r * 0.28, _look_dir.y * eye_r * 0.18)

	for side: float in [-1.0, 1.0]:
		var ec: Vector2 = Vector2(fc.x + side * eye_dx, eye_y)
		var pupil_c: Vector2 = ec + pupil_shift
		# Dark warm pupil.
		draw_circle(pupil_c, eye_r * 0.90, out_col)
		# Soft lower eye sparkle so Pamuk looks gentle and alive.
		draw_circle(
			pupil_c + Vector2(-eye_r * 0.22, eye_r * 0.26),
			maxf(eye_r * 0.26, 1.0),
			Color(1.0, 0.99, 0.96, 0.92 * a)
		)
		# Dreamy cream-white upper eyelid covering the upper ~52% of the eye.
		var lid_y: float = ec.y + eye_r * 0.02
		var lid_arc_c: Vector2 = Vector2(ec.x, lid_y - eye_r * 0.14)
		var lid_poly: PackedVector2Array = PackedVector2Array()
		_append_ellipse_arc(lid_poly, lid_arc_c, eye_r * 1.30, eye_r * 1.15, PI, TAU, 12)
		lid_poly.append(Vector2(ec.x, lid_y + eye_r * 0.16))
		draw_colored_polygon(lid_poly, fur_col)
		# Subtle warm eyelid shadow crease right above the lid line.
		var crease_pts: PackedVector2Array = PackedVector2Array()
		_append_ellipse_arc(crease_pts, Vector2(ec.x, lid_y - eye_r * 0.35), eye_r * 0.95, eye_r * 0.35, PI + 0.35, TAU - 0.35, 8)
		draw_polyline(crease_pts, shade_col, maxf(lw * 0.55, 1.0), true)
		# Crisp curved sleepy upper eyelid line + tiny outer sleepy lash flick.
		var lid_line: PackedVector2Array = PackedVector2Array([
			Vector2(ec.x - eye_r * 1.18, lid_y - eye_r * 0.14),
			Vector2(ec.x, lid_y + eye_r * 0.16),
			Vector2(ec.x + eye_r * 1.18, lid_y - eye_r * 0.14),
		])
		draw_polyline(lid_line, out_col, lw * 0.95, true)
		var lash_start: Vector2 = Vector2(ec.x + side * eye_r * 1.08, lid_y - eye_r * 0.10)
		var lash_end: Vector2 = lash_start + Vector2(side * eye_r * 0.35, -eye_r * 0.18)
		draw_line(lash_start, lash_end, out_col, lw * 0.72, true)

	# Tiny pink triangle nose.
	var nose_y: float = fc.y + ry * 0.21
	var nose_w: float = maxf(rx * 0.13, 2.6)
	var nose_h: float = maxf(ry * 0.11, 2.0)
	var nose_pts: PackedVector2Array = PackedVector2Array([
		Vector2(fc.x - nose_w, nose_y - nose_h * 0.45),
		Vector2(fc.x + nose_w, nose_y - nose_h * 0.45),
		Vector2(fc.x, nose_y + nose_h * 0.65),
	])
	draw_colored_polygon(nose_pts, Color(0.92, 0.56, 0.63, a))

	# Cozy gentle :3 kitty mouth (or sleepy pink oval yawn during last-cat auto).
	var mouth_r: float = nose_w * 0.96
	var mouth_y: float = nose_y + nose_h * 0.64
	var mouth_w: float = maxf(lw * 0.70, 1.4)
	if _yawn_amount > 0.08:
		var y_rx: float = maxf(nose_w * 0.95 * _yawn_amount, 2.2)
		var y_ry: float = maxf(ry * 0.22 * _yawn_amount, 2.8)
		var y_c: Vector2 = Vector2(fc.x, mouth_y + y_ry * 0.55)
		var yawn_pts: PackedVector2Array = _ellipse_points(y_c, y_rx, y_ry, 16)
		draw_colored_polygon(yawn_pts, Color(0.86, 0.45, 0.53, a))
		draw_polyline(_close_polyline(yawn_pts), out_col, mouth_w, true)
	else:
		var left_m: PackedVector2Array = PackedVector2Array()
		_append_ellipse_arc(left_m, Vector2(fc.x - mouth_r, mouth_y), mouth_r, mouth_r * 0.78, 0.15, PI - 0.2, 8)
		var right_m: PackedVector2Array = PackedVector2Array()
		_append_ellipse_arc(right_m, Vector2(fc.x + mouth_r, mouth_y), mouth_r, mouth_r * 0.78, 0.2, PI - 0.15, 8)
		draw_polyline(left_m, out_col, mouth_w, true)
		draw_polyline(right_m, out_col, mouth_w, true)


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

func _draw_inner_ear(base_a: Vector2, tip: Vector2, base_b: Vector2, col: Color) -> void:
	var mid_base: Vector2 = (base_a + base_b) * 0.5
	var p_a: Vector2 = mid_base.lerp(base_a, 0.56).lerp(tip, 0.14)
	var p_b: Vector2 = mid_base.lerp(base_b, 0.56).lerp(tip, 0.14)
	var p_tip: Vector2 = mid_base.lerp(tip, 0.72)
	draw_colored_polygon(PackedVector2Array([p_a, p_tip, p_b]), col)


func _append_rounded_tip(
	target: PackedVector2Array,
	base_a: Vector2,
	tip: Vector2,
	base_b: Vector2
) -> void:
	target.append(base_a.lerp(tip, 0.80))
	target.append(tip.lerp((base_a + base_b) * 0.5, 0.10))
	target.append(base_b.lerp(tip, 0.80))


func _ellipse_pt(center: Vector2, rx: float, ry: float, angle: float) -> Vector2:
	return center + Vector2(cos(angle) * rx, sin(angle) * ry)


func _ellipse_points(center: Vector2, rx: float, ry: float, segments: int) -> PackedVector2Array:
	var pts: PackedVector2Array = PackedVector2Array()
	pts.resize(segments)
	for i: int in range(segments):
		var t: float = float(i) / float(segments) * TAU
		pts[i] = _ellipse_pt(center, rx, ry, t)
	return pts


func _append_ellipse_arc(
	target: PackedVector2Array,
	center: Vector2,
	rx: float,
	ry: float,
	start_angle: float,
	end_angle: float,
	segments: int
) -> void:
	for i: int in range(segments + 1):
		var frac: float = float(i) / float(segments)
		var ang: float = lerpf(start_angle, end_angle, frac)
		target.append(_ellipse_pt(center, rx, ry, ang))


func _sample_cubic_bezier(
	p0: Vector2,
	p1: Vector2,
	p2: Vector2,
	p3: Vector2,
	segments: int
) -> PackedVector2Array:
	var pts: PackedVector2Array = PackedVector2Array()
	pts.resize(segments + 1)
	for i: int in range(segments + 1):
		var t: float = float(i) / float(segments)
		var u: float = 1.0 - t
		pts[i] = (u * u * u) * p0 \
			+ (3.0 * u * u * t) * p1 \
			+ (3.0 * u * t * t) * p2 \
			+ (t * t * t) * p3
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


func _fur_color(is_night: bool) -> Color:
	# Pure warm cream-white fur so Pamuk reads distinctly from the pastel board cats.
	var white_cream: Color = PaletteScript.DAY["bg"].lightened(0.76)
	if is_night:
		return white_cream.lerp(_lamp_color(), 0.14)
	return white_cream


func _scarf_color(is_night: bool) -> Color:
	var palette_node: Node = _get_palette()
	var col: Color = PaletteScript.BLANKETS[0]
	if palette_node != null and palette_node.has_method("blanket_color"):
		var v: Variant = palette_node.call("blanket_color", 0)
		if v is Color:
			col = v as Color
	return col.darkened(0.06) if is_night else col
