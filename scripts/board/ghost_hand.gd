class_name GhostHand
extends Control

## The invisible "Sleep Keeper": a soft, translucent, glowing cream paw-glove that demonstrates gestures
## in the tutorial (Day 9). Drawn only with draw_* calls. The hot spot (the position passed to the play_*
## functions) is the pink toe bean on the tip of the pointing finger; the rest of the paw trails away
## down-right (mirrored near the right edge) so it hides as little of the target cell as possible.
## reduce_motion: no bobbing or gliding; play_drag shows the paw statically at the start for half the
## duration and at the end for the other half.

signal finished

const PaletteScript = preload("res://scripts/autoload/palette.gd")

const DEFAULT_DRAG_SEC: float = 1.1
const TAP_TOTAL_SEC: float = 1.0
const STOP_FADE_SEC: float = 0.15
const SHOW_FADE_SEC: float = 0.25
const BOB_HALF_SEC: float = 0.65

## Paw tilt: the finger points up-left, the paw body sits down-right of the hot spot.
const TILT_RAD: float = -0.42
const LIFT_DISTANCE: float = 20.0
const LIFT_GROW: float = 0.08
const SQUASH_X: float = 0.07
const SQUASH_Y: float = 0.11
const OUTLINE_WIDTH: float = 3.6
const FILL_ALPHA: float = 0.9
const OUTLINE_ALPHA: float = 0.7
const RING_MAX_RADIUS: float = 30.0
## Rough extent of the paw from the hot spot (local units), used to mirror it near the right edge.
const PAW_REACH_X: float = 95.0
## Painted glove pictures: picture px per paw unit (times hand_scale), and the toe bean (hot spot) on each.
const PICTURE_SCALE: float = 0.72
const PICTURE_HOT_SPOTS: Dictionary[String, Vector2] = {
	"ghost_tap": Vector2(58.0, 61.0),
	"ghost_press": Vector2(62.0, 63.0),
	"ghost_drag": Vector2(31.5, 61.0),
}

enum _Mode { NONE, DRAG, TAP, POINT }

## Optional: called with the current hot spot position (Vector2) every frame of play_drag's glide.
var on_drag_progress: Callable = Callable()
## Overall size multiplier of the paw (1.0 ~ 130 px from fingertip to cuff).
var hand_scale: float = 1.2:
	set(value):
		hand_scale = maxf(0.2, value)
		queue_redraw()

var _mode: _Mode = _Mode.NONE
var _busy: bool = false
var _tween: Tween = null
var _loop_tween: Tween = null
var _fade_tween: Tween = null
var _from: Vector2 = Vector2.ZERO
var _to: Vector2 = Vector2.ZERO
var _flip: bool = false

var _pos: Vector2 = Vector2.ZERO:
	set(value):
		_pos = value
		queue_redraw()
var _alpha: float = 0.0:
	set(value):
		_alpha = clampf(value, 0.0, 1.0)
		queue_redraw()
## 1 = hovering above the screen (offset, slightly bigger), 0 = touching.
var _lift: float = 1.0:
	set(value):
		_lift = value
		queue_redraw()
## 0 = relaxed, 1 = pressed flat against the glass.
var _squash: float = 0.0:
	set(value):
		_squash = value
		queue_redraw()
## Touch ripple progress; drawn while 0 < t < 1.
var _ring_t: float = 0.0:
	set(value):
		_ring_t = value
		queue_redraw()
var _ring_pos: Vector2 = Vector2.ZERO

var _geo_built: bool = false
var _paw_outline: PackedVector2Array = PackedVector2Array()
var _glow_layers: Array[PackedVector2Array] = []
var _cuff: PackedVector2Array = PackedVector2Array()
var _knuckles: Array[Vector2] = []


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var palette_node: Node = _get_palette()
	if palette_node != null and palette_node.has_signal("theme_changed"):
		if not palette_node.theme_changed.is_connected(_on_theme_changed):
			palette_node.theme_changed.connect(_on_theme_changed)


func _exit_tree() -> void:
	_kill_all_tweens()
	var palette_node: Node = _get_palette()
	if palette_node != null and palette_node.has_signal("theme_changed"):
		if palette_node.theme_changed.is_connected(_on_theme_changed):
			palette_node.theme_changed.disconnect(_on_theme_changed)


# --- Public API -------------------------------------------------------------------------------

## Fade in at from, press (slight squash), glide to to, release, fade out. Emits finished at the end.
func play_drag(from_local: Vector2, to_local: Vector2, duration: float = DEFAULT_DRAG_SEC) -> void:
	_begin(_Mode.DRAG, from_local, maxf(from_local.x, to_local.x))
	_from = from_local
	_to = to_local
	var total: float = maxf(duration, 0.2)

	if not is_inside_tree():
		_emit_progress(from_local)
		_emit_progress(to_local)
		_finish_deferred()
		return

	if _should_reduce_motion():
		_alpha = 1.0
		_lift = 0.0
		_squash = 0.6
		_emit_progress(from_local)
		_tween = create_tween()
		_tween.tween_interval(total * 0.5)
		_tween.tween_callback(_jump_to_end)
		_tween.tween_interval(total * 0.5)
		_tween.tween_callback(_finish_play)
		return

	var t_in: float = total * 0.2
	var t_press: float = total * 0.08
	var t_glide: float = total * 0.5
	var t_release: float = total * 0.08
	var t_out: float = total * 0.14

	_tween = create_tween()
	# Float in from slightly above the glass.
	_tween.tween_property(self, "_alpha", 1.0, t_in).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_tween.parallel().tween_property(self, "_lift", 0.4, t_in).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	# Press down with a little squash.
	_tween.tween_property(self, "_lift", 0.0, t_press).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_tween.parallel().tween_property(self, "_squash", 1.0, t_press).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_tween.tween_callback(_on_pressed_at.bind(from_local))
	# Glide (ease in/out) while the ripple spreads at the start point.
	_tween.tween_method(_glide_step, 0.0, 1.0, t_glide).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_tween.parallel().tween_property(self, "_ring_t", 1.0, minf(t_glide, 0.5)).from(0.0) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	# Release: the paw springs back up.
	_tween.tween_property(self, "_squash", 0.0, t_release).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_tween.parallel().tween_property(self, "_lift", 0.45, t_release).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	# Drift away and fade.
	_tween.tween_property(self, "_alpha", 0.0, t_out).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	_tween.parallel().tween_property(self, "_lift", 1.0, t_out).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	_tween.tween_callback(_finish_play)


## Fade in, two soft taps, fade out (~1.0 s). Emits finished at the end.
func play_tap(at_local: Vector2) -> void:
	_begin(_Mode.TAP, at_local, at_local.x)

	if not is_inside_tree():
		_finish_deferred()
		return

	if _should_reduce_motion():
		_alpha = 1.0
		_lift = 0.25
		_tween = create_tween()
		_tween.tween_interval(TAP_TOTAL_SEC)
		_tween.tween_callback(_finish_play)
		return

	_tween = create_tween()
	_tween.tween_property(self, "_alpha", 1.0, 0.2).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_tween.parallel().tween_property(self, "_lift", 0.5, 0.2).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	for i: int in range(2):
		_append_tap(_tween, at_local)
	_tween.tween_property(self, "_alpha", 0.0, 0.2).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	_tween.parallel().tween_property(self, "_lift", 1.0, 0.2).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	_tween.tween_callback(_finish_play)


## Stays (gently bobbing, with a soft tap ripple) pointing at a spot until stop(). Never emits finished.
func show_at(at_local: Vector2) -> void:
	_begin(_Mode.POINT, at_local, at_local.x)
	if not is_inside_tree() or _should_reduce_motion():
		_alpha = 1.0
		_lift = 0.25
		return

	_tween = create_tween()
	_tween.tween_property(self, "_alpha", 1.0, SHOW_FADE_SEC).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_tween.parallel().tween_property(self, "_lift", 0.55, SHOW_FADE_SEC).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_tween.tween_callback(_start_bobbing)


## Immediate fade out (0.15 s); cancels every running animation. Does not emit finished.
func stop() -> void:
	_kill_all_tweens()
	_busy = false
	_mode = _Mode.NONE
	_ring_t = 0.0
	if _alpha <= 0.0 or not visible or not is_inside_tree() or _should_reduce_motion():
		_alpha = 0.0
		visible = false
		return
	_fade_tween = create_tween()
	_fade_tween.tween_property(self, "_alpha", 0.0, STOP_FADE_SEC).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	_fade_tween.tween_callback(_hide_after_fade)


func is_busy() -> bool:
	return _busy


# --- Animation internals ---------------------------------------------------------------------

func _begin(mode: _Mode, start: Vector2, max_x: float) -> void:
	_kill_all_tweens()
	_mode = mode
	_busy = true
	_pos = start
	_ring_pos = start
	_ring_t = 0.0
	_squash = 0.0
	_lift = 1.0
	_alpha = 0.0
	_flip = size.x > 0.0 and max_x > size.x - PAW_REACH_X * hand_scale
	visible = true


func _append_tap(tw: Tween, at_local: Vector2) -> void:
	tw.tween_property(self, "_lift", 0.0, 0.09).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.parallel().tween_property(self, "_squash", 1.0, 0.09).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_callback(_on_pressed_at.bind(at_local))
	tw.tween_property(self, "_lift", 0.5, 0.16).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(self, "_squash", 0.0, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(self, "_ring_t", 1.0, 0.32).from(0.0).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


func _start_bobbing() -> void:
	if _mode != _Mode.POINT or not is_inside_tree():
		return
	_loop_tween = create_tween().set_loops()
	_loop_tween.tween_property(self, "_lift", 0.15, BOB_HALF_SEC).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_loop_tween.parallel().tween_property(self, "_squash", 0.35, BOB_HALF_SEC).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_loop_tween.tween_callback(_on_pressed_at.bind(_pos))
	_loop_tween.tween_property(self, "_lift", 0.6, BOB_HALF_SEC).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_loop_tween.parallel().tween_property(self, "_squash", 0.0, BOB_HALF_SEC).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_loop_tween.parallel().tween_property(self, "_ring_t", 1.0, BOB_HALF_SEC * 1.2).from(0.0) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


func _on_pressed_at(at_local: Vector2) -> void:
	_ring_pos = at_local
	_ring_t = 0.001
	if _mode == _Mode.DRAG:
		_emit_progress(at_local)


func _glide_step(t: float) -> void:
	_pos = _from.lerp(_to, t)
	_emit_progress(_pos)


func _jump_to_end() -> void:
	_pos = _to
	_emit_progress(_to)


func _emit_progress(at_local: Vector2) -> void:
	if on_drag_progress.is_valid():
		on_drag_progress.call(at_local)


func _finish_play() -> void:
	# Called as the last step of _tween: just drop the reference (it ends by itself).
	_tween = null
	_busy = false
	_mode = _Mode.NONE
	_alpha = 0.0
	_ring_t = 0.0
	visible = false
	finished.emit()


func _finish_deferred() -> void:
	_busy = false
	_mode = _Mode.NONE
	visible = false
	finished.emit.call_deferred()


func _hide_after_fade() -> void:
	_fade_tween = null
	if not _busy:
		visible = false


func _kill_all_tweens() -> void:
	for tw: Tween in [_tween, _loop_tween, _fade_tween]:
		if tw != null and tw.is_valid():
			tw.kill()
	_tween = null
	_loop_tween = null
	_fade_tween = null


func _on_theme_changed(_is_night: bool) -> void:
	queue_redraw()


# --- Drawing ---------------------------------------------------------------------------------

func _draw() -> void:
	if _alpha <= 0.002:
		return
	_ensure_geometry()

	var is_night: bool = _is_night_mode()
	var ink: Color = _ink_color()
	var cream: Color = _cream_color(is_night)
	var glow: Color = _lamp_color()
	var bean: Color = _bean_color()
	var a: float = _alpha
	var s: float = hand_scale

	# Touch ripple at the pressed spot (under the paw).
	if _ring_t > 0.0 and _ring_t < 1.0:
		var rt: float = _ring_t
		var ring_r: float = (8.0 + RING_MAX_RADIUS * rt) * s
		var ring_col: Color = (glow if is_night else ink)
		draw_circle(_ring_pos, ring_r, Color(glow.r, glow.g, glow.b, 0.22 * (1.0 - rt) * a))
		draw_arc(_ring_pos, ring_r, 0.0, TAU, 40, Color(ring_col.r, ring_col.g, ring_col.b, 0.45 * (1.0 - rt) * a),
			maxf(1.0, 3.0 * (1.0 - rt) * s), true)

	# Soft contact shadow / glow spot under the fingertip: tighter and stronger as the paw touches.
	var near: float = 1.0 - clampf(_lift, 0.0, 1.0)
	var spot_col: Color = glow if is_night else ink
	draw_circle(_pos, (9.0 + 9.0 * _lift) * s, Color(spot_col.r, spot_col.g, spot_col.b, (0.08 + 0.12 * near) * a))

	# Paw transform: hot spot at the origin, tilted, lifted away from the glass, squashed when pressed.
	var mirror: float = -1.0 if _flip else 1.0
	var angle: float = TILT_RAD * mirror
	var back_dir: Vector2 = Vector2(0.0, 1.0).rotated(angle)
	var lift_scale: float = 1.0 + LIFT_GROW * _lift
	var origin: Vector2 = _pos + back_dir * (LIFT_DISTANCE * _lift * s)
	var sc: Vector2 = Vector2(
		s * lift_scale * (1.0 + SQUASH_X * _squash) * mirror,
		s * lift_scale * (1.0 - SQUASH_Y * _squash)
	)

	# Art pack: the painted glove (board/ghost_tap / ghost_press / ghost_drag), already tilted, with the
	# same lift, squash and mirror; the code paw below stays as the fallback.
	if _draw_picture_paw(origin, sc, is_night, a):
		return

	draw_set_transform(origin, angle, sc)

	# Warm glow halo.
	var glow_strength: float = 1.6 if is_night else 1.0
	var glow_alphas: Array[float] = [0.16, 0.09, 0.045]
	for i: int in range(_glow_layers.size()):
		draw_colored_polygon(_glow_layers[i], Color(glow.r, glow.g, glow.b, glow_alphas[i] * glow_strength * a))

	# Paw body.
	draw_colored_polygon(_paw_outline, Color(cream.r, cream.g, cream.b, FILL_ALPHA * a))

	# Gentle shading on the curled fingers so the knuckles read.
	var crease: Color = Color(ink.r, ink.g, ink.b, 0.28 * a)
	draw_arc(Vector2(31.0, 38.0), 13.0, deg_to_rad(105.0), deg_to_rad(190.0), 10, crease, 2.0, true)
	draw_arc(Vector2(46.0, 49.0), 12.0, deg_to_rad(110.0), deg_to_rad(190.0), 10, crease, 2.0, true)

	# Toe beans: the hot-spot bean on the fingertip, little beans on the knuckles, the big palm pad.
	var bean_col: Color = Color(bean.r, bean.g, bean.b, 0.9 * a)
	var bean_soft: Color = Color(bean.r, bean.g, bean.b, 0.7 * a)
	_draw_ellipse(Vector2(0.0, 1.0), 7.5, 8.5, bean_col)
	for k: Vector2 in _knuckles:
		draw_circle(k, 3.6, bean_soft)
	_draw_ellipse(Vector2(19.0, 70.0), 13.5, 10.5, bean_soft)

	# Sheen on the pointing finger.
	draw_polyline(PackedVector2Array([Vector2(-8.5, 8.0), Vector2(-9.0, 20.0), Vector2(-8.0, 32.0)]),
		Color(1.0, 1.0, 1.0, 0.55 * a), 2.4, true)

	# Cuff (cozy knitted band) over the wrist.
	var cuff_fill: Color = _cuff_color(is_night)
	draw_colored_polygon(_cuff, Color(cuff_fill.r, cuff_fill.g, cuff_fill.b, 0.92 * a))
	draw_polyline(_closed(_cuff), Color(ink.r, ink.g, ink.b, OUTLINE_ALPHA * a), OUTLINE_WIDTH * 0.85, true)
	var rib: Color = Color(ink.r, ink.g, ink.b, 0.25 * a)
	for rx: float in [10.0, 18.0, 26.0, 34.0]:
		draw_line(Vector2(rx, 99.0), Vector2(rx, 108.0), rib, 1.6, true)

	# Crisp but soft outline of the paw.
	draw_polyline(_closed(_paw_outline), Color(ink.r, ink.g, ink.b, OUTLINE_ALPHA * a), OUTLINE_WIDTH, true)

	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## Which painted glove to show: pressed -> ghost_press (glow under the fingertip); a drag on its way ->
## ghost_drag (dotted motion arc); otherwise ghost_tap (tap rings).
func _picture_name() -> String:
	var pressed: bool = _squash > 0.5
	if _mode == _Mode.DRAG:
		if pressed and _pos.distance_squared_to(_from) < 1.0:
			return "ghost_press"
		return "ghost_drag"
	return "ghost_press" if pressed else "ghost_tap"


## Draws the painted glove with its toe bean on origin. sc carries hand_scale, lift growth, squash and the
## mirror sign. Returns false when the picture is missing.
func _draw_picture_paw(origin: Vector2, sc: Vector2, is_night: bool, a: float) -> bool:
	var pic: String = _picture_name()
	var tex: Texture2D = ArtAssets.board_tex(pic)
	if tex == null:
		return false
	var hot: Vector2 = PICTURE_HOT_SPOTS.get(pic, Vector2(58.0, 61.0)) as Vector2
	draw_set_transform(origin, 0.0, sc * PICTURE_SCALE)
	var tint: Color = Color(0.94, 0.92, 1.0) if is_night else Color.WHITE
	if is_night:
		# A soft lamp halo behind the glove so it reads on the dark floor.
		var glow: Color = _lamp_color()
		draw_circle(Vector2(40.0, 40.0), 70.0, Color(glow.r, glow.g, glow.b, 0.12 * a))
	draw_texture_rect(tex, Rect2(-hot, tex.get_size()), false, Color(tint.r, tint.g, tint.b, FILL_ALPHA * a))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	return true


func _ensure_geometry() -> void:
	if _geo_built:
		return
	_geo_built = true

	var finger: PackedVector2Array = _capsule(Vector2(0.0, 0.0), Vector2(0.0, 36.0), 15.0)
	var shapes: Array[PackedVector2Array] = [
		_ellipse_points(Vector2(18.0, 64.0), 33.0, 29.0, 36),          # palm
		_ellipse_points(Vector2(31.0, 38.0), 13.5, 13.5, 24),          # curled finger 1
		_ellipse_points(Vector2(46.0, 49.0), 12.5, 12.5, 24),          # curled finger 2
		_ellipse_points(Vector2(52.0, 65.0), 11.0, 11.0, 20),          # curled finger 3
		_ellipse_points(Vector2(-13.0, 64.0), 11.0, 13.5, 20),         # thumb
		PackedVector2Array([Vector2(4.0, 76.0), Vector2(40.0, 76.0), Vector2(40.0, 102.0), Vector2(4.0, 102.0)]),  # wrist
	]
	var merged: PackedVector2Array = finger
	for shape: PackedVector2Array in shapes:
		merged = _union(merged, shape)
	_paw_outline = merged

	_glow_layers.clear()
	for d: float in [4.0, 9.0, 15.0]:
		var grown: Array[PackedVector2Array] = Geometry2D.offset_polygon(_paw_outline, d, Geometry2D.JOIN_ROUND)
		_glow_layers.append(_largest(grown) if not grown.is_empty() else _paw_outline)

	_cuff = _rounded_rect(Rect2(Vector2(0.0, 95.0), Vector2(44.0, 17.0)), 7.5)
	_knuckles = [Vector2(27.0, 43.0), Vector2(42.0, 54.0), Vector2(47.0, 68.0)]


func _union(a: PackedVector2Array, b: PackedVector2Array) -> PackedVector2Array:
	var result: Array[PackedVector2Array] = Geometry2D.merge_polygons(a, b)
	if result.is_empty():
		return a
	return _largest(result)


func _largest(polys: Array[PackedVector2Array]) -> PackedVector2Array:
	var best: PackedVector2Array = polys[0]
	var best_area: float = -1.0
	for poly: PackedVector2Array in polys:
		var area: float = absf(_signed_area(poly))
		if area > best_area:
			best_area = area
			best = poly
	return best


func _signed_area(poly: PackedVector2Array) -> float:
	var sum: float = 0.0
	var n: int = poly.size()
	for i: int in range(n):
		var p: Vector2 = poly[i]
		var q: Vector2 = poly[(i + 1) % n]
		sum += p.x * q.y - q.x * p.y
	return sum * 0.5


func _capsule(a: Vector2, b: Vector2, r: float) -> PackedVector2Array:
	var pts: PackedVector2Array = PackedVector2Array()
	var segs: int = 14
	# Top cap around a (finger tip, pointing -y), then bottom cap around b.
	for i: int in range(segs + 1):
		var ang: float = lerpf(PI, TAU, float(i) / float(segs))
		pts.append(a + Vector2(cos(ang), sin(ang)) * r)
	for i: int in range(segs + 1):
		var ang: float = lerpf(0.0, PI, float(i) / float(segs))
		pts.append(b + Vector2(cos(ang), sin(ang)) * r)
	return pts


func _ellipse_points(center: Vector2, rx: float, ry: float, segments: int) -> PackedVector2Array:
	var pts: PackedVector2Array = PackedVector2Array()
	pts.resize(segments)
	for i: int in range(segments):
		var ang: float = float(i) / float(segments) * TAU
		pts[i] = center + Vector2(cos(ang) * rx, sin(ang) * ry)
	return pts


func _rounded_rect(r: Rect2, radius: float) -> PackedVector2Array:
	var pts: PackedVector2Array = PackedVector2Array()
	var rad: float = minf(radius, minf(r.size.x, r.size.y) * 0.5)
	var centers: Array[Vector2] = [
		Vector2(r.end.x - rad, r.position.y + rad),
		Vector2(r.end.x - rad, r.end.y - rad),
		Vector2(r.position.x + rad, r.end.y - rad),
		Vector2(r.position.x + rad, r.position.y + rad),
	]
	var start_angles: Array[float] = [-PI * 0.5, 0.0, PI * 0.5, PI]
	for c: int in range(4):
		for i: int in range(7):
			var ang: float = start_angles[c] + PI * 0.5 * float(i) / 6.0
			pts.append(centers[c] + Vector2(cos(ang), sin(ang)) * rad)
	return pts


func _draw_ellipse(center: Vector2, rx: float, ry: float, col: Color) -> void:
	draw_colored_polygon(_ellipse_points(center, rx, ry, 20), col)


func _closed(pts: PackedVector2Array) -> PackedVector2Array:
	var closed: PackedVector2Array = pts.duplicate()
	if not closed.is_empty():
		closed.append(closed[0])
	return closed


# --- Settings / palette ----------------------------------------------------------------------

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


func _ink_color() -> Color:
	return PaletteScript.DAY["text"]


func _lamp_color() -> Color:
	return PaletteScript.NIGHT["lamp"]


func _cream_color(is_night: bool) -> Color:
	var base: Color = PaletteScript.DAY["bg"]
	if is_night:
		return base.lerp(_lamp_color(), 0.10)
	return base.lightened(0.5)


func _bean_color() -> Color:
	var palette_node: Node = _get_palette()
	if palette_node != null and palette_node.has_method("blanket_color"):
		var col: Variant = palette_node.call("blanket_color", 5)
		if col is Color:
			return col as Color
	return PaletteScript.BLANKETS[5]


func _cuff_color(is_night: bool) -> Color:
	var palette_node: Node = _get_palette()
	var col: Color = PaletteScript.BLANKETS[2]
	if palette_node != null and palette_node.has_method("blanket_color"):
		var v: Variant = palette_node.call("blanket_color", 2)
		if v is Color:
			col = v as Color
	return col.lerp(Color.WHITE, 0.1 if is_night else 0.25)
