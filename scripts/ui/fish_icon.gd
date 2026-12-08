class_name FishIcon
extends Control

## Small fish used wherever fish (the soft currency) is shown: menu counter, result card,
## out-of-hints popup, flying fish. Shows the art pack's golden fish picture (assets/art/vfx fish_sm /
## fish_md / fish_lg, picked by size and downscaled once) and falls back to the code-drawn vector fish
## when the picture is missing or a `tint` is set. Night aware, never contains text.
## Size comes from custom_minimum_size / layout; the fish fits the rect keeping its shape.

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

## Night: the warm picture is dimmed a touch so it sits on the indigo cards without glaring.
const NIGHT_MODULATE: Color = Color(0.95, 0.92, 0.98, 1.0)

var _picture: Texture2D = null
var _picture_px: int = -1


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if custom_minimum_size == Vector2.ZERO:
		custom_minimum_size = Vector2(32, 24)


func _ready() -> void:
	var pal: Node = _palette_node()
	if pal != null and pal.has_signal(&"theme_changed"):
		if not pal.is_connected(&"theme_changed", _on_theme_changed):
			pal.connect(&"theme_changed", _on_theme_changed)
	if not resized.is_connected(_on_resized):
		resized.connect(_on_resized)
	_prefetch()


func _exit_tree() -> void:
	var pal: Node = _palette_node()
	if pal != null and pal.has_signal(&"theme_changed"):
		if pal.is_connected(&"theme_changed", _on_theme_changed):
			pal.disconnect(&"theme_changed", _on_theme_changed)


func _on_theme_changed(_night: bool) -> void:
	queue_redraw()


func _on_resized() -> void:
	_prefetch()
	queue_redraw()


func _draw() -> void:
	var rect: Rect2 = Rect2(Vector2.ZERO, size)
	if tint.a <= 0.0 and _picture != null:
		var mod: Color = NIGHT_MODULATE if UiTokens.is_night() else Color.WHITE
		# The pack fish faces left; the vector fish (and `flip` == false) faces right.
		ArtAssets.draw_contain(self, _picture, rect, mod, not flip)
		return
	draw_fish(self, rect, body_color(), ink_color(), flip)


## Returns the pack fish picture that suits a rect of `logical_px` (largest side), downscaled and
## cached; null when the picture is missing. Also used by other screens for flying fish.
static func fish_picture(logical_px: float) -> Texture2D:
	var want: int = int(ceilf(maxf(logical_px, 8.0) * 1.5))
	var base_name: String = "fish_sm"
	if want > 112:
		base_name = "fish_md" if want <= 144 else "fish_lg"
	var raw: Texture2D = ArtAssets.vfx(base_name)
	if raw == null:
		raw = ArtAssets.vfx("fish_md")
	if raw == null:
		return null
	var full: int = int(maxf(raw.get_width(), raw.get_height()))
	if want >= full:
		return raw
	var bucket: int = 24
	while bucket < want:
		bucket += 16
	return ArtAssets.sized_texture(raw, mini(bucket, full))


func _prefetch() -> void:
	var px: float = maxf(size.x, size.y)
	if px <= 1.0:
		px = maxf(custom_minimum_size.x, custom_minimum_size.y)
	var key: int = int(ceilf(px))
	if key == _picture_px and _picture != null:
		return
	_picture_px = key
	_picture = fish_picture(px)


func body_color() -> Color:
	if tint.a > 0.0:
		return tint
	var pal: Node = _palette_node()
	if pal != null and pal.has_method("blanket_color"):
		return pal.call("blanket_color", BODY_BLANKET_INDEX) as Color
	return Color("#FFE29A")


func ink_color() -> Color:
	return UiTokens.color("text")


## Draws one fish into `rect` on any CanvasItem (also used for the flying fish on the result card).
static func draw_fish(ci: CanvasItem, rect: Rect2, body: Color, ink: Color, face_left: bool = false) -> void:
	if ci == null or rect.size.x <= 1.0 or rect.size.y <= 1.0:
		return
	var h: float = minf(rect.size.y, rect.size.x / 1.6)
	var w: float = h * 1.6
	var o: Vector2 = rect.position + (rect.size - Vector2(w, h)) * 0.5
	var dir: float = -1.0 if face_left else 1.0
	var cx: float = o.x + w * 0.5
	var cy: float = o.y + h * 0.5
	var outline_col: Color = Color(ink.r, ink.g, ink.b, ink.a * 0.45)
	var outline_w: float = clampf(h * 0.058, 1.2, 2.2)
	var fin_col: Color = body.darkened(0.14)

	# 1. Dorsal fin (rounded crest on the upper back, behind the body).
	var dorsal: PackedVector2Array = PackedVector2Array([
		Vector2(_lx(0.42, cx, dir, w), cy - h * 0.24),
		Vector2(_lx(0.48, cx, dir, w), cy - h * 0.44),
		Vector2(_lx(0.57, cx, dir, w), cy - h * 0.49),
		Vector2(_lx(0.66, cx, dir, w), cy - h * 0.44),
		Vector2(_lx(0.72, cx, dir, w), cy - h * 0.25),
	])
	_draw_poly_with_outline(ci, dorsal, fin_col, outline_col, outline_w)

	# 2. Curved forked tail (behind the body).
	var tail: PackedVector2Array = PackedVector2Array([
		Vector2(_lx(0.32, cx, dir, w), cy - h * 0.09),
		Vector2(_lx(0.17, cx, dir, w), cy - h * 0.27),
		Vector2(_lx(0.05, cx, dir, w), cy - h * 0.39),
		Vector2(_lx(0.03, cx, dir, w), cy - h * 0.30),
		Vector2(_lx(0.10, cx, dir, w), cy - h * 0.11),
		Vector2(_lx(0.13, cx, dir, w), cy),
		Vector2(_lx(0.10, cx, dir, w), cy + h * 0.11),
		Vector2(_lx(0.03, cx, dir, w), cy + h * 0.30),
		Vector2(_lx(0.05, cx, dir, w), cy + h * 0.39),
		Vector2(_lx(0.17, cx, dir, w), cy + h * 0.27),
		Vector2(_lx(0.32, cx, dir, w), cy + h * 0.09),
	])
	_draw_poly_with_outline(ci, tail, fin_col, outline_col, outline_w)

	# 3. Plump body ellipse.
	var bcx: float = _lx(0.61, cx, dir, w)
	var rx: float = w * 0.365
	var ry: float = h * 0.365
	var body_pts: PackedVector2Array = PackedVector2Array()
	var body_segs: int = 24
	for i: int in body_segs:
		var a: float = TAU * float(i) / float(body_segs)
		body_pts.append(Vector2(bcx + cos(a) * rx, cy + sin(a) * ry))
	ci.draw_colored_polygon(body_pts, body)

	# 4. Upper-back warm shade crescent.
	var back_pts: PackedVector2Array = PackedVector2Array()
	var back_steps: int = 10
	for i: int in range(back_steps + 1):
		var a: float = lerpf(PI * 1.12, PI * 1.88, float(i) / float(back_steps))
		back_pts.append(Vector2(bcx + cos(a) * rx * 0.96, cy + sin(a) * ry * 0.96))
	for i: int in range(back_steps, -1, -1):
		var a: float = lerpf(PI * 1.12, PI * 1.88, float(i) / float(back_steps))
		back_pts.append(Vector2(bcx + cos(a) * rx * 0.90, cy + sin(a) * ry * 0.44 - ry * 0.12))
	var back_shade: Color = body.darkened(0.12)
	ci.draw_colored_polygon(back_pts, Color(back_shade.r, back_shade.g, back_shade.b, 0.52))

	# 5. Pearly belly crescent.
	var belly_pts: PackedVector2Array = PackedVector2Array()
	var belly_steps: int = 10
	for i: int in range(belly_steps + 1):
		var a: float = lerpf(PI * 0.16, PI * 0.84, float(i) / float(belly_steps))
		belly_pts.append(Vector2(bcx + cos(a) * rx * 0.84, cy + sin(a) * ry * 0.88))
	for i: int in range(belly_steps, -1, -1):
		var a: float = lerpf(PI * 0.16, PI * 0.84, float(i) / float(belly_steps))
		belly_pts.append(Vector2(bcx + cos(a) * rx * 0.72, cy + sin(a) * ry * 0.46 + ry * 0.10))
	var belly_col: Color = body.lightened(0.32)
	ci.draw_colored_polygon(belly_pts, Color(belly_col.r, belly_col.g, belly_col.b, 0.86))

	# 6. Soft rounded body outline.
	var body_closed: PackedVector2Array = PackedVector2Array(body_pts)
	body_closed.append(body_pts[0])
	ci.draw_polyline(body_closed, outline_col, outline_w, true)

	# 7. Pectoral side fin overlapping the lower middle body.
	var pec: PackedVector2Array = PackedVector2Array([
		Vector2(_lx(0.64, cx, dir, w), cy + ry * 0.12),
		Vector2(_lx(0.56, cx, dir, w), cy + ry * 0.44),
		Vector2(_lx(0.46, cx, dir, w), cy + ry * 0.52),
		Vector2(_lx(0.48, cx, dir, w), cy + ry * 0.26),
		Vector2(_lx(0.55, cx, dir, w), cy + ry * 0.08),
	])
	_draw_poly_with_outline(ci, pec, fin_col.lightened(0.06), outline_col, maxf(1.0, outline_w * 0.82))

	# 8. Curved gill line.
	var gill_x: float = _lx(0.73, cx, dir, w)
	var gill_a0: float = -0.82 if dir > 0.0 else PI - 0.82
	var gill_a1: float = 0.82 if dir > 0.0 else PI + 0.82
	ci.draw_arc(Vector2(gill_x - dir * w * 0.07, cy), ry * 0.52, gill_a0, gill_a1, 10,
		Color(ink.r, ink.g, ink.b, ink.a * 0.38), maxf(1.0, h * 0.048), true)

	# 9. Eye + bright white catchlight dot.
	var eye_c: Vector2 = Vector2(_lx(0.84, cx, dir, w), cy - ry * 0.14)
	var eye_r: float = maxf(1.3, h * 0.082)
	ci.draw_circle(eye_c, eye_r, ink)
	ci.draw_circle(eye_c + Vector2(dir * eye_r * 0.28, -eye_r * 0.28), maxf(0.6, eye_r * 0.38), Color(1.0, 1.0, 1.0, 0.92))


## Local x in 0..1 (0 = tail end, 1 = nose) to screen x, mirrored when facing left.
static func _lx(t: float, cx: float, dir: float, w: float) -> float:
	return cx + dir * (t - 0.5) * w


static func _draw_poly_with_outline(ci: CanvasItem, pts: PackedVector2Array, fill: Color, outline: Color, width: float) -> void:
	if pts.size() < 3:
		return
	ci.draw_colored_polygon(pts, fill)
	if outline.a > 0.0 and width > 0.0:
		var closed: PackedVector2Array = PackedVector2Array(pts)
		closed.append(pts[0])
		ci.draw_polyline(closed, outline, width, true)


func _palette_node() -> Node:
	var loop: MainLoop = Engine.get_main_loop()
	if loop is SceneTree:
		var tree: SceneTree = loop as SceneTree
		if tree.root != null:
			return tree.root.get_node_or_null(^"Palette")
	return null
