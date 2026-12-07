class_name FishIcon
extends Control

## Illustrated fish currency icon used wherever fish is shown: menu counter,
## result card, out-of-hints popup, flying fish. Picks sm / md / lg art by size.

const ArtAssetsScript = preload("res://scripts/core/art_assets.gd")

const BODY_BLANKET_INDEX := 4

## Optional override tint; alpha 0 = natural art colour.
var tint: Color = Color(0, 0, 0, 0):
	set(value):
		tint = value
		queue_redraw()

## Faces left by default in source art; set flip to mirror direction.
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
	var mod: Color = tint if tint.a > 0.0 else Color.WHITE
	draw_fish(self, Rect2(Vector2.ZERO, size), mod, Color.WHITE, flip)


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


## Draws one illustrated fish into `rect` on any CanvasItem (also used for flying fish).
static func draw_fish(ci: CanvasItem, rect: Rect2, body: Color = Color.WHITE, _ink: Color = Color.WHITE, face_left: bool = false) -> void:
	if ci == null or rect.size.x <= 1.0 or rect.size.y <= 1.0:
		return
	var max_side: float = maxf(rect.size.x, rect.size.y)
	var key: String = "fish_sm" if max_side <= 36.0 else ("fish_md" if max_side <= 68.0 else "fish_lg")
	var texture: Texture2D = ArtAssetsScript.vfx(key)
	if texture == null:
		return
	# Source fish art faces left; mirror when caller wants right-facing (face_left == false).
	var mod: Color = Color(1.0, 1.0, 1.0, clampf(body.a, 0.0, 1.0)) if body.a > 0.0 else Color.WHITE
	ArtAssetsScript.draw_contain(ci, texture, rect, mod, not face_left)
