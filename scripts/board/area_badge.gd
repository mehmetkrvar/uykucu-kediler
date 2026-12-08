class_name AreaBadge
extends Control

## Floating pill-shaped area badge displayed above the player's finger while
## dragging a blanket. Shows current area (or "area/target"), switches to
## Palette positive green with white text and a small scale pop when correct,
## and clamps inside its parent rect (flipping left/right near the top edge).

const MIN_WIDTH: float = 64.0
const MIN_HEIGHT: float = 48.0
const FONT_SIZE: int = 30
const H_PADDING: float = 18.0
const V_PADDING: float = 10.0
const ABOVE_OFFSET: float = 80.0
const SIDE_GAP: float = 52.0
const EDGE_MARGIN: float = 8.0
const POP_SCALE: float = 1.18
const POP_UP_SEC: float = 0.09
const POP_DOWN_SEC: float = 0.14
## The badge picture's soft drop band below the disc (px).
const PICTURE_DROP: float = 4.0

const BoardDecorScript = preload("res://scripts/board/board_decor.gd")

var _text: String = ""
var _correct: bool = false
var _shown: bool = false
var _was_correct: bool = false
var _pop_tween: Tween = null


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var palette_node: Node = _get_palette()
	if palette_node != null and palette_node.has_signal("theme_changed"):
		if not palette_node.theme_changed.is_connected(_on_theme_changed):
			palette_node.theme_changed.connect(_on_theme_changed)


func _exit_tree() -> void:
	_kill_pop_tween()
	var palette_node: Node = _get_palette()
	if palette_node != null and palette_node.has_signal("theme_changed"):
		if palette_node.theme_changed.is_connected(_on_theme_changed):
			palette_node.theme_changed.disconnect(_on_theme_changed)


func show_at(finger_local: Vector2, text: String, correct: bool) -> void:
	var turned_correct: bool = correct and (not _was_correct or not _shown)
	_text = text
	_correct = correct

	var badge_size: Vector2 = _measure_badge_size(_text)
	size = badge_size
	pivot_offset = badge_size * 0.5
	position = _compute_position(finger_local, badge_size)
	visible = true

	if turned_correct:
		_trigger_correct_pop()
	elif not correct:
		_kill_pop_tween()
		scale = Vector2.ONE

	_shown = true
	_was_correct = correct
	queue_redraw()


func hide_badge() -> void:
	_kill_pop_tween()
	scale = Vector2.ONE
	visible = false
	_shown = false
	_was_correct = false


func _on_theme_changed(_is_night: bool) -> void:
	if visible:
		queue_redraw()


func _trigger_correct_pop() -> void:
	_kill_pop_tween()
	scale = Vector2.ONE
	if not is_inside_tree() or _should_reduce_motion():
		return
	_pop_tween = create_tween()
	_pop_tween.tween_property(self, "scale", Vector2(POP_SCALE, POP_SCALE), POP_UP_SEC) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_pop_tween.tween_property(self, "scale", Vector2.ONE, POP_DOWN_SEC) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


func _kill_pop_tween() -> void:
	if _pop_tween != null and _pop_tween.is_valid():
		_pop_tween.kill()
	_pop_tween = null


func _measure_badge_size(label: String) -> Vector2:
	var font: Font = _label_font()
	if font == null:
		return Vector2(MIN_WIDTH, MIN_HEIGHT)
	var text_size: Vector2 = font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1.0, FONT_SIZE)
	var w: float = maxf(MIN_WIDTH, ceilf(text_size.x + H_PADDING * 2.0))
	var h: float = maxf(MIN_HEIGHT, ceilf(text_size.y + V_PADDING * 2.0))
	return Vector2(w, h)


func _compute_position(finger_local: Vector2, badge_size: Vector2) -> Vector2:
	var pos: Vector2 = Vector2(
		finger_local.x - badge_size.x * 0.5,
		finger_local.y - ABOVE_OFFSET - badge_size.y * 0.5
	)
	var parent_ctrl: Control = get_parent() as Control
	if parent_ctrl == null or parent_ctrl.size.x <= 0.0 or parent_ctrl.size.y <= 0.0:
		return pos

	var parent_size: Vector2 = parent_ctrl.size
	var max_x: float = maxf(EDGE_MARGIN, parent_size.x - badge_size.x - EDGE_MARGIN)
	var max_y: float = maxf(EDGE_MARGIN, parent_size.y - badge_size.y - EDGE_MARGIN)

	if pos.y < EDGE_MARGIN:
		var space_right: float = parent_size.x - finger_local.x
		var space_left: float = finger_local.x
		if space_right >= space_left:
			pos.x = finger_local.x + SIDE_GAP
		else:
			pos.x = finger_local.x - SIDE_GAP - badge_size.x
		pos.y = finger_local.y - badge_size.y * 0.5

	pos.x = clampf(pos.x, EDGE_MARGIN, max_x)
	pos.y = clampf(pos.y, EDGE_MARGIN, max_y)
	return pos


func _draw() -> void:
	if size.x < 4.0 or size.y < 4.0:
		return

	var is_night: bool = _is_night_mode()
	var outline: Color = _outline_color()
	var rect: Rect2 = Rect2(Vector2.ZERO, size)
	var radius: float = size.y * 0.5

	var fill_col: Color
	var border_col: Color
	var text_col: Color
	var text_outline_col: Color

	if _correct:
		var pos_col: Color = _palette_color("positive", Color("#7BC47F"))
		fill_col = pos_col
		border_col = pos_col.darkened(0.30 if is_night else 0.28)
		text_col = Color("#FFFFFF")
		text_outline_col = pos_col.darkened(0.36)
	else:
		fill_col = _cream_fill_color(is_night)
		border_col = outline
		text_col = outline
		text_outline_col = outline

	# Art pack: the cream / green badge disc stretched into a pill, the area as real text on top.
	if _draw_picture_badge(is_night, outline):
		return

	# Soft floating shadow beneath pill.
	var shadow_rect: Rect2 = Rect2(Vector2(0.0, 3.0), size)
	var shadow_pts: PackedVector2Array = _pill_points(shadow_rect, radius)
	var shadow_col: Color = Color(outline.r, outline.g, outline.b, 0.28 if is_night else 0.20)
	draw_colored_polygon(shadow_pts, shadow_col)

	# Main pill body.
	var pill_pts: PackedVector2Array = _pill_points(rect, radius)
	draw_colored_polygon(pill_pts, fill_col)

	# Subtle top sheen inside the pill so it reads cozy and plush.
	var inner_rect: Rect2 = rect.grow(-2.5)
	if inner_rect.size.x > 4.0 and inner_rect.size.y > 4.0:
		var sheen_col: Color = Color(1.0, 1.0, 1.0, 0.16 if _correct else (0.14 if is_night else 0.30))
		var sheen_r: float = inner_rect.size.y * 0.5
		var sheen_pts: PackedVector2Array = _close_polyline(_pill_points(inner_rect, sheen_r))
		draw_polyline(sheen_pts, sheen_col, 1.4, true)

	# Crisp outer pill outline.
	draw_polyline(_close_polyline(pill_pts), border_col, 2.5, true)

	# Centered area label.
	var font: Font = _label_font()
	if font == null or _text.is_empty():
		return
	var text_size: Vector2 = font.get_string_size(_text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, FONT_SIZE)
	var ascent: float = font.get_ascent(FONT_SIZE)
	var descent: float = font.get_descent(FONT_SIZE)
	var text_pos: Vector2 = Vector2(
		(size.x - text_size.x) * 0.5,
		size.y * 0.5 + (ascent - descent) * 0.44
	)
	var stroke_size: int = 2 if _correct else 1
	draw_string_outline(font, text_pos, _text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, FONT_SIZE, stroke_size, text_outline_col)
	draw_string(font, text_pos, _text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, FONT_SIZE, text_col)


## Pill from board/badge_cream (counting) or badge_green (correct) with the label in dark ink (white on
## green). Returns false when the picture is missing (the code pill is drawn instead).
func _draw_picture_badge(is_night: bool, outline: Color) -> bool:
	var kind: String = BoardDecorScript.BADGE_GREEN if _correct else BoardDecorScript.BADGE_CREAM
	if ArtAssets.badge(kind) == null:
		return false
	var tint: Color = Color(0.92, 0.90, 1.0) if is_night else Color.WHITE
	var disc: Rect2 = Rect2(Vector2.ZERO, Vector2(size.x, size.y - PICTURE_DROP))
	BoardDecorScript.draw_badge_pill(self, kind, disc, tint)
	var font: Font = _label_font()
	if font == null or _text.is_empty():
		return true
	var ink: Color = Color("#FFFFFF") if _correct else outline
	var halo: Color = Color("#3E7A43") if _correct else Color(0, 0, 0, 0)
	BoardDecorScript.draw_badge_text(self, font, _text, disc.get_center(), FONT_SIZE, ink, halo)
	return true


func _label_font() -> Font:
	return UiTokens.font(&"bold")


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


func _palette_color(key: String, fallback: Color) -> Color:
	var palette_node: Node = _get_palette()
	if palette_node != null and palette_node.has_method("color"):
		return palette_node.call("color", key) as Color
	return fallback


func _outline_color() -> Color:
	var palette_node: Node = _get_palette()
	if palette_node != null:
		var day_dict: Variant = palette_node.get("DAY")
		if day_dict is Dictionary and (day_dict as Dictionary).has("text"):
			return (day_dict as Dictionary)["text"] as Color
	return Color("#4A3B32")


func _cream_fill_color(is_night: bool) -> Color:
	var palette_node: Node = _get_palette()
	var base: Color = Color("#FFF6EC")
	if palette_node != null:
		var day_dict: Variant = palette_node.get("DAY")
		if day_dict is Dictionary and (day_dict as Dictionary).has("bg"):
			base = (day_dict as Dictionary)["bg"] as Color
	if is_night:
		var lamp: Color = Color("#FFD98E")
		if palette_node != null:
			var night_dict: Variant = palette_node.get("NIGHT")
			if night_dict is Dictionary and (night_dict as Dictionary).has("lamp"):
				lamp = (night_dict as Dictionary)["lamp"] as Color
		return base.lerp(lamp, 0.14)
	return base.lightened(0.45)


func _pill_points(rect: Rect2, radius: float) -> PackedVector2Array:
	var r: float = minf(radius, minf(rect.size.x, rect.size.y) * 0.5)
	var pts: PackedVector2Array = PackedVector2Array()
	var segs: int = 12
	var right_c: Vector2 = Vector2(rect.end.x - r, rect.position.y + r)
	var left_c: Vector2 = Vector2(rect.position.x + r, rect.position.y + r)

	for i: int in range(segs + 1):
		var ang: float = lerpf(-PI * 0.5, PI * 0.5, float(i) / float(segs))
		pts.append(right_c + Vector2(cos(ang) * r, sin(ang) * r))
	for i: int in range(segs + 1):
		var ang: float = lerpf(PI * 0.5, PI * 1.5, float(i) / float(segs))
		pts.append(left_c + Vector2(cos(ang) * r, sin(ang) * r))
	return pts


func _close_polyline(pts: PackedVector2Array) -> PackedVector2Array:
	var closed: PackedVector2Array = pts.duplicate()
	if not closed.is_empty():
		closed.append(closed[0])
	return closed
