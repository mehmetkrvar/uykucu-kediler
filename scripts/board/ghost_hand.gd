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
const ArtAssetsScript = preload("res://scripts/core/art_assets.gd")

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

	var is_night: bool = _is_night_mode()
	var ink: Color = _ink_color()
	var glow: Color = _lamp_color()
	var a: float = _alpha
	var s: float = hand_scale

	# Touch ripple at the pressed spot (under the paw).
	if _ring_t > 0.0 and _ring_t < 1.0:
		var rt: float = _ring_t
		var ring_r: float = (8.0 + RING_MAX_RADIUS * rt) * s
		var ring_col: Color = (glow if is_night else ink)
		draw_circle(_ring_pos, ring_r, Color(glow.r, glow.g, glow.b, 0.22 * (1.0 - rt) * a))
		draw_arc(_ring_pos, ring_r, 0.0, TAU, 36, Color(ring_col.r, ring_col.g, ring_col.b, 0.45 * (1.0 - rt) * a),
			maxf(1.0, 3.0 * (1.0 - rt) * s), true)

	# Pick matching illustrated Ghost Paw pose (tap / press / drag).
	var tex_name: String = "ghost_press"
	if _mode == _Mode.DRAG:
		tex_name = "ghost_drag" if _squash > 0.25 else "ghost_press"
	elif _mode == _Mode.TAP:
		tex_name = "ghost_tap"
	var paw_tex: Texture2D = ArtAssetsScript.board_tex(tex_name)
	if paw_tex == null:
		return

	# Align the pink toe-bean fingertip hotspot directly onto `_pos`.
	var mirror: float = -1.0 if _flip else 1.0
	var lift_scale: float = 1.0 + LIFT_GROW * _lift
	var back_dir: Vector2 = Vector2(0.35 * mirror, 1.0).normalized()
	var origin: Vector2 = _pos + back_dir * (LIFT_DISTANCE * _lift * s)
	var sc: Vector2 = Vector2(
		s * lift_scale * (1.0 + SQUASH_X * _squash) * mirror,
		s * lift_scale * (1.0 - SQUASH_Y * _squash)
	)
	draw_set_transform(origin, 0.0, sc)

	var draw_sz: Vector2 = Vector2(124.0, 130.0)
	# Fingertip bean sits near (0.27, 0.26) in ghost_tap/press/drag sprites.
	var hotspot_uv: Vector2 = Vector2(0.24, 0.29) if tex_name == "ghost_drag" else Vector2(0.28, 0.26)
	var dst: Rect2 = Rect2(-draw_sz * hotspot_uv, draw_sz)
	var tint: Color = Color(1.0, 0.97, 0.90, 0.92 * a) if is_night else Color(1.0, 1.0, 1.0, 0.94 * a)
	draw_texture_rect(paw_tex, dst, false, tint)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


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
