class_name TutorialCaption
extends Control

## Soft rounded speech-bubble card used by the tutorial (Day 9). The owner places it (top of the board
## area) and gives it a width; the bubble hugs the text (max 2 lines, ~30 px, centred), sits at the top
## of this control and has a small tail pointing down toward the board. Sets its own minimum height.
## Fades in over 0.25 s (instant with reduce_motion). Palette colours, day and night. mouse_filter IGNORE.

const PaletteScript = preload("res://scripts/autoload/palette.gd")

const FONT_SIZE: int = 30
const MAX_LINES: int = 2
const H_PADDING: float = 26.0
const V_PADDING: float = 16.0
const SIDE_MARGIN: float = 8.0
const MAX_BUBBLE_WIDTH: float = 620.0
const CORNER_RADIUS: float = 26.0
const TAIL_HEIGHT: float = 14.0
const TAIL_HALF_WIDTH: float = 14.0
const SHADOW_OFFSET: float = 4.0
const FADE_IN_SEC: float = 0.25
const FADE_OUT_SEC: float = 0.15

var text: String = ""

var _showing: bool = false
var _paragraph: TextParagraph = TextParagraph.new()
var _layout_width: float = -1.0
var _fade_tween: Tween = null


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	_paragraph.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_paragraph.break_flags = TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE
	_paragraph.max_lines_visible = MAX_LINES
	_paragraph.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(_on_resized)
	var palette_node: Node = _get_palette()
	if palette_node != null and palette_node.has_signal("theme_changed"):
		if not palette_node.theme_changed.is_connected(_on_theme_changed):
			palette_node.theme_changed.connect(_on_theme_changed)
	_relayout()


func _exit_tree() -> void:
	_kill_fade()
	var palette_node: Node = _get_palette()
	if palette_node != null and palette_node.has_signal("theme_changed"):
		if palette_node.theme_changed.is_connected(_on_theme_changed):
			palette_node.theme_changed.disconnect(_on_theme_changed)


## Shows the bubble with the given (already translated) text, fading in over 0.25 s.
func show_text(new_text: String) -> void:
	var was_showing: bool = _showing and visible
	text = new_text
	_showing = true
	_layout_width = -1.0
	_relayout()
	_kill_fade()
	visible = true
	if was_showing or not is_inside_tree() or _should_reduce_motion():
		modulate.a = 1.0
		return
	modulate.a = 0.0
	_fade_tween = create_tween()
	_fade_tween.tween_property(self, "modulate:a", 1.0, FADE_IN_SEC).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


## Hides the bubble (short 0.15 s fade; instant with reduce_motion or outside the tree).
func hide_caption() -> void:
	_showing = false
	_kill_fade()
	if not visible or not is_inside_tree() or _should_reduce_motion():
		visible = false
		modulate.a = 1.0
		return
	_fade_tween = create_tween()
	_fade_tween.tween_property(self, "modulate:a", 0.0, FADE_OUT_SEC).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	_fade_tween.tween_callback(_on_fade_out_done)


## True between show_text() and hide_caption() (even while the fade-out runs it is already false).
func is_showing() -> bool:
	return _showing


func _on_fade_out_done() -> void:
	_fade_tween = null
	if not _showing:
		visible = false
		modulate.a = 1.0


func _kill_fade() -> void:
	if _fade_tween != null and _fade_tween.is_valid():
		_fade_tween.kill()
	_fade_tween = null


func _on_resized() -> void:
	_relayout()


func _on_theme_changed(_is_night: bool) -> void:
	queue_redraw()


func _font() -> Font:
	var f: Font = get_theme_default_font() if is_inside_tree() else null
	if f == null or f == ThemeDB.fallback_font:
		f = ArtAssets.ui_font("semibold")
	return f


func _max_text_width() -> float:
	var avail: float = size.x if size.x > 0.0 else MAX_BUBBLE_WIDTH
	return maxf(80.0, minf(avail - SIDE_MARGIN * 2.0, MAX_BUBBLE_WIDTH) - H_PADDING * 2.0)


func _relayout() -> void:
	var width: float = _max_text_width()
	if is_equal_approx(width, _layout_width) and _paragraph.get_line_count() > 0:
		return
	_layout_width = width
	_paragraph.clear()
	var font: Font = _font()
	if font != null and not text.is_empty():
		_paragraph.add_string(text, font, FONT_SIZE)
	_paragraph.width = width
	var h: float = _bubble_size().y + TAIL_HEIGHT + SHADOW_OFFSET
	if not is_equal_approx(custom_minimum_size.y, h):
		custom_minimum_size = Vector2(custom_minimum_size.x, h)
	queue_redraw()


func _text_block_size() -> Vector2:
	var lines: int = mini(_paragraph.get_line_count(), MAX_LINES)
	var w: float = 0.0
	var h: float = 0.0
	for i: int in range(lines):
		w = maxf(w, _paragraph.get_line_width(i))
		h += _paragraph.get_line_size(i).y
	if lines == 0:
		var font: Font = _font()
		h = font.get_height(FONT_SIZE) if font != null else float(FONT_SIZE)
	return Vector2(w, h)


func _bubble_size() -> Vector2:
	var block: Vector2 = _text_block_size()
	return Vector2(maxf(block.x + H_PADDING * 2.0, 120.0), block.y + V_PADDING * 2.0)


func _draw() -> void:
	if text.is_empty() or size.x < 8.0:
		return
	var is_night: bool = _is_night_mode()
	var text_col: Color = _palette_color("text")
	var fill: Color
	var border: Color
	if is_night:
		fill = _palette_color("grid").lerp(PaletteScript.NIGHT["lamp"], 0.08)
		border = Color(PaletteScript.NIGHT["lamp"], 0.55)
	else:
		fill = PaletteScript.DAY["bg"].lightened(0.55)
		border = Color(PaletteScript.DAY["text"], 0.55)
	var shadow: Color = Color(PaletteScript.DAY["text"], 0.30 if is_night else 0.12)

	var bsize: Vector2 = _bubble_size()
	var rect: Rect2 = Rect2(Vector2((size.x - bsize.x) * 0.5, 0.0), bsize)
	var outline: PackedVector2Array = _bubble_points(rect)

	var shadow_pts: PackedVector2Array = outline.duplicate()
	for i: int in range(shadow_pts.size()):
		shadow_pts[i] += Vector2(0.0, SHADOW_OFFSET)
	draw_colored_polygon(shadow_pts, shadow)
	draw_colored_polygon(outline, fill)
	var closed: PackedVector2Array = outline.duplicate()
	closed.append(outline[0])
	draw_polyline(closed, border, 2.5, true)

	# Text block, centred in the bubble.
	var block: Vector2 = _text_block_size()
	var text_pos: Vector2 = Vector2(rect.position.x + (rect.size.x - _paragraph.width) * 0.5,
		rect.position.y + (rect.size.y - block.y) * 0.5)
	_paragraph.draw(get_canvas_item(), text_pos, text_col)


## Rounded rectangle with a small rounded tail at the bottom centre, as one polygon.
func _bubble_points(r: Rect2) -> PackedVector2Array:
	var pts: PackedVector2Array = PackedVector2Array()
	var rad: float = minf(CORNER_RADIUS, minf(r.size.x, r.size.y) * 0.5)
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
		if c == 1:
			# Bottom edge runs right -> left: add the tail between the two bottom corners.
			var cx: float = r.position.x + r.size.x * 0.5
			var by: float = r.end.y
			pts.append(Vector2(cx + TAIL_HALF_WIDTH, by))
			pts.append(Vector2(cx + 3.0, by + TAIL_HEIGHT - 2.0))
			pts.append(Vector2(cx, by + TAIL_HEIGHT))
			pts.append(Vector2(cx - 3.0, by + TAIL_HEIGHT - 2.0))
			pts.append(Vector2(cx - TAIL_HALF_WIDTH, by))
	return pts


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
	return Color.WHITE
