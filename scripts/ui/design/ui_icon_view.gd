class_name UiIconView
extends Control

## Control node that draws a UiIcons icon: the art pack picture when the id has one, else the vector
## glyph in UiTokens semantic Palette colours. Redraws on Palette.theme_changed and resize; ignores
## pointer input. The downscaled picture is prepared outside _draw() (on resize / id change).

## Icon identifier from UiIcons.IDS.
@export var icon_id: StringName = &"":
	set(value):
		icon_id = value
		_prefetch()
		queue_redraw()

## false = always draw the vector glyph. Setting the three colour keys to the same key also asks for
## the one-colour vector glyph (tinted marks), like UiIcons.draw.
@export var use_picture: bool = true:
	set(value):
		use_picture = value
		queue_redraw()

## Palette key for the icon's primary fill colour.
@export var primary_key: String = "accent":
	set(value):
		primary_key = value
		queue_redraw()

## Palette key for the icon's secondary detail colour.
@export var secondary_key: String = "surface":
	set(value):
		secondary_key = value
		queue_redraw()

## Palette key for the icon's outline and stroke ink colour.
@export var ink_key: String = "text":
	set(value):
		ink_key = value
		queue_redraw()


var _picture: Texture2D = null


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if custom_minimum_size == Vector2.ZERO:
		custom_minimum_size = Vector2(40.0, 40.0)


func _ready() -> void:
	var pal: Node = _palette_node()
	if pal != null and pal.has_signal(&"theme_changed"):
		if not pal.is_connected(&"theme_changed", _on_theme_changed):
			pal.connect(&"theme_changed", _on_theme_changed)
	if not resized.is_connected(_on_resized):
		resized.connect(_on_resized)
	_prefetch()
	queue_redraw()


func _exit_tree() -> void:
	var pal: Node = _palette_node()
	if pal != null and pal.has_signal(&"theme_changed"):
		if pal.is_connected(&"theme_changed", _on_theme_changed):
			pal.disconnect(&"theme_changed", _on_theme_changed)


func _on_theme_changed(_is_night: bool) -> void:
	queue_redraw()


func _on_resized() -> void:
	_prefetch()
	queue_redraw()


func _draw() -> void:
	if icon_id == &"" or not UiIcons.has(icon_id):
		return
	var rect: Rect2 = Rect2(Vector2.ZERO, size)
	var one_colour: bool = primary_key == secondary_key and primary_key == ink_key
	if use_picture and not one_colour and _picture != null:
		ArtAssets.draw_contain(self, _picture, rect)
		return
	var primary: Color = UiTokens.color(primary_key)
	var secondary: Color = UiTokens.color(secondary_key)
	var ink: Color = UiTokens.color(ink_key)
	UiIcons.draw_vector(self, icon_id, rect, primary, secondary, ink)


## Caches the picture sized for the current rect (ArtAssets keeps the downscaled copy).
func _prefetch() -> void:
	_picture = null
	if icon_id == &"" or not UiIcons.has(icon_id):
		return
	var px: float = minf(size.x, size.y)
	if px <= 1.0:
		px = minf(custom_minimum_size.x, custom_minimum_size.y)
	_picture = UiIcons.picture_for_size(icon_id, maxf(px, 8.0))


func _palette_node() -> Node:
	var loop: MainLoop = Engine.get_main_loop()
	if loop is SceneTree:
		var tree: SceneTree = loop as SceneTree
		if tree.root != null:
			return tree.root.get_node_or_null(^"Palette")
	return null
