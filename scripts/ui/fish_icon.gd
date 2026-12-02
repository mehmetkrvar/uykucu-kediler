class_name FishIcon
extends Control

## Small vector fish used wherever fish (the soft currency) is shown: menu counter, result card,
## out-of-hints popup, flying fish. Drawn in code (no image), night aware, never contains text.
## Size comes from custom_minimum_size / layout; the fish fits the rect keeping a 1.6 : 1 shape.

## Palette blanket colour index used for the body (4 = warm honey in both themes).
const BODY_BLANKET_INDEX := 4

## Optional override colour; alpha 0 = use the palette.
var tint: Color = Color(0, 0, 0, 0):
	set(value):
		tint = value
		queue_redraw()

## Faces right by default; true faces left.
var flip: bool = false:
	set(value):
		flip = value
		queue_redraw()


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if custom_minimum_size == Vector2.ZERO:
		custom_minimum_size = Vector2(32, 24)


func _ready() -> void:
	var pal: Node = get_node_or_null("/root/Palette")
	if pal != null and pal.has_signal("theme_changed"):
		pal.connect("theme_changed", _on_theme_changed)
	resized.connect(queue_redraw)


func _on_theme_changed(_night: bool) -> void:
	queue_redraw()


func _draw() -> void:
	draw_fish(self, Rect2(Vector2.ZERO, size), body_color(), ink_color(), flip)


func body_color() -> Color:
	if tint.a > 0.0:
		return tint
	var pal: Node = get_node_or_null("/root/Palette")
	if pal != null and pal.has_method("blanket_color"):
		return pal.call("blanket_color", BODY_BLANKET_INDEX) as Color
	return Color(0.96, 0.74, 0.40)


func ink_color() -> Color:
	var pal: Node = get_node_or_null("/root/Palette")
	if pal != null and pal.has_method("color"):
		return pal.call("color", "text") as Color
	return Color(0.27, 0.22, 0.20)


## Draws one fish into `rect` on any CanvasItem (also used for the flying fish on the result card).
static func draw_fish(ci: CanvasItem, rect: Rect2, body: Color, ink: Color, face_left: bool = false) -> void:
	if rect.size.x <= 1.0 or rect.size.y <= 1.0:
		return
	var h: float = minf(rect.size.y, rect.size.x / 1.6)
	var w: float = h * 1.6
	var o: Vector2 = rect.position + (rect.size - Vector2(w, h)) * 0.5
	var dir: float = -1.0 if face_left else 1.0
	var cx: float = o.x + w * 0.5
	var cy: float = o.y + h * 0.5
	# Tail: a soft triangle behind the body.
	var tail: PackedVector2Array = PackedVector2Array([
		Vector2(_lx(0.30, cx, dir, w), cy),
		Vector2(_lx(0.02, cx, dir, w), cy - h * 0.42),
		Vector2(_lx(0.08, cx, dir, w), cy),
		Vector2(_lx(0.02, cx, dir, w), cy + h * 0.42),
	])
	ci.draw_colored_polygon(tail, body.darkened(0.12))
	# Body: an ellipse from x 0.22 to 1.0.
	var body_pts: PackedVector2Array = PackedVector2Array()
	var bcx: float = _lx(0.62, cx, dir, w)
	var rx: float = w * 0.38
	var ry: float = h * 0.40
	for i: int in range(20):
		var a: float = TAU * float(i) / 20.0
		body_pts.append(Vector2(bcx + cos(a) * rx, cy + sin(a) * ry))
	ci.draw_colored_polygon(body_pts, body)
	# Belly highlight and a gill curve.
	ci.draw_circle(Vector2(_lx(0.66, cx, dir, w), cy + ry * 0.35), ry * 0.32, body.lightened(0.28))
	var gill_x: float = _lx(0.74, cx, dir, w)
	ci.draw_arc(Vector2(gill_x - dir * w * 0.06, cy), ry * 0.55, (-0.9 if dir > 0.0 else PI - 0.9),
		(0.9 if dir > 0.0 else PI + 0.9), 8, Color(ink.r, ink.g, ink.b, 0.35), maxf(1.0, h * 0.05), true)
	# Eye.
	ci.draw_circle(Vector2(_lx(0.86, cx, dir, w), cy - ry * 0.18), maxf(1.0, h * 0.07), ink)


## Local x in 0..1 (0 = tail end, 1 = nose) to screen x, mirrored when facing left.
static func _lx(t: float, cx: float, dir: float, w: float) -> float:
	return cx + dir * (t - 0.5) * w
