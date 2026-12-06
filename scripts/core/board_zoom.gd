class_name BoardZoom
extends RefCounted

## Day 24 (design 4.5e): Pure-math two-finger pinch-zoom and pan camera controller
## for BoardView inside BoardArea. Keeps zoom within [MIN_ZOOM, MAX_ZOOM] and clamps
## pan so the board never drifts off screen. zoom == 1.0 always resets pan to ZERO.

const MIN_ZOOM: float = 1.0
const MAX_ZOOM: float = 2.6
const ZOOM_EPS: float = 0.01

var zoom: float = MIN_ZOOM
var pan: Vector2 = Vector2.ZERO


func is_zoomed() -> bool:
	return zoom > MIN_ZOOM + ZOOM_EPS


func reset() -> void:
	zoom = MIN_ZOOM
	pan = Vector2.ZERO


## Applies a two-finger pinch + pan step in viewport-local coordinates,
## keeping the midpoint anchored cleanly while clamping zoom and pan bounds.
func apply_pinch(
	prev_p0: Vector2,
	prev_p1: Vector2,
	cur_p0: Vector2,
	cur_p1: Vector2,
	viewport_size: Vector2
) -> bool:
	var prev_dist: float = prev_p0.distance_to(prev_p1)
	var cur_dist: float = cur_p0.distance_to(cur_p1)
	var prev_mid: Vector2 = (prev_p0 + prev_p1) * 0.5
	var cur_mid: Vector2 = (cur_p0 + cur_p1) * 0.5

	var factor: float = 1.0
	if prev_dist > 8.0 and cur_dist > 8.0:
		factor = clampf(cur_dist / prev_dist, 0.5, 2.0)

	var old_zoom: float = zoom
	var old_pan: Vector2 = pan
	var new_zoom: float = clampf(old_zoom * factor, MIN_ZOOM, MAX_ZOOM)
	if new_zoom <= MIN_ZOOM + ZOOM_EPS:
		reset()
		return not is_equal_approx(old_zoom, zoom) or not old_pan.is_equal_approx(pan)

	# Keep the content point under prev_mid stationary under cur_mid.
	var content_pt: Vector2 = (prev_mid - old_pan) / old_zoom
	var new_pan: Vector2 = cur_mid - content_pt * new_zoom
	zoom = new_zoom
	pan = clamp_pan(new_pan, new_zoom, viewport_size)
	return not is_equal_approx(old_zoom, zoom) or not old_pan.is_equal_approx(pan)


## Adjusts zoom around a focal point (useful for tests & accessibility buttons).
func set_zoom_at(target_zoom: float, focal_point: Vector2, viewport_size: Vector2) -> void:
	var old_zoom: float = zoom
	var new_zoom: float = clampf(target_zoom, MIN_ZOOM, MAX_ZOOM)
	if new_zoom <= MIN_ZOOM + ZOOM_EPS:
		reset()
		return
	var content_pt: Vector2 = (focal_point - pan) / old_zoom
	zoom = new_zoom
	pan = clamp_pan(focal_point - content_pt * new_zoom, new_zoom, viewport_size)


func apply_pan_delta(delta: Vector2, viewport_size: Vector2) -> void:
	if not is_zoomed():
		pan = Vector2.ZERO
		return
	pan = clamp_pan(pan + delta, zoom, viewport_size)


static func clamp_pan(raw_pan: Vector2, z: float, viewport_size: Vector2) -> Vector2:
	if z <= MIN_ZOOM + ZOOM_EPS or viewport_size.x <= 0.0 or viewport_size.y <= 0.0:
		return Vector2.ZERO
	var max_pan: Vector2 = Vector2.ZERO
	var min_pan: Vector2 = viewport_size * (1.0 - z)
	return Vector2(
		clampf(raw_pan.x, min_pan.x, max_pan.x),
		clampf(raw_pan.y, min_pan.y, max_pan.y)
	)
