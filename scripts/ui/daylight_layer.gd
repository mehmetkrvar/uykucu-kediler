class_name DaylightLayer
extends CanvasLayer
## Day 19: time-of-day room light. A full-screen multiply colour (Palette.light_tint()) on layer 90, below the
## Router fade (100), plus the theme cross-fade: a snapshot of the last frame on layer 95 fading 1 -> 0.
## Created by Palette in _ready as its child. Never refers to autoloads by name (tests load it at run time).

const LAYER_INDEX: int = 90
const CROSS_FADE_LAYER_INDEX: int = 95
const TINT_FADE_SEC: float = 3.0
const CROSS_FADE_SEC: float = 0.8

## Full-rect multiply rect; its colour is the current light tint.
var tint_rect: ColorRect = null

var _target: Color = Color.WHITE
var _tint_tween: Tween = null
var _fade_layer: CanvasLayer = null
var _fade_rect: TextureRect = null
var _fade_tween: Tween = null


func _init() -> void:
	layer = LAYER_INDEX
	process_mode = Node.PROCESS_MODE_ALWAYS
	tint_rect = ColorRect.new()
	tint_rect.name = "Tint"
	tint_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	tint_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tint_rect.color = Color.WHITE
	var mat: CanvasItemMaterial = CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_MUL
	tint_rect.material = mat
	add_child(tint_rect)


## The tint the layer is heading to (or showing).
func target_tint() -> Color:
	return _target


## Sets the tint at once (startup, screenshots, reduce_motion).
func snap_to(tint: Color) -> void:
	_kill_tint_tween()
	_target = tint
	tint_rect.color = tint


## Tweens the tint to `tint` over TINT_FADE_SEC (at once under reduce_motion or outside the tree).
func fade_to(tint: Color) -> void:
	if tint.is_equal_approx(_target) and (is_tinting() or tint_rect.color.is_equal_approx(tint)):
		return
	if _is_reduce_motion() or not is_inside_tree():
		snap_to(tint)
		return
	_kill_tint_tween()
	_target = tint
	_tint_tween = create_tween()
	_tint_tween.tween_property(tint_rect, "color", tint, TINT_FADE_SEC) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


## Skips any running tint tween to its target.
func snap() -> void:
	snap_to(_target)


func is_tinting() -> bool:
	return _tint_tween != null and _tint_tween.is_valid() and _tint_tween.is_running()


## True while the theme cross-fade snapshot is on screen.
func is_fading() -> bool:
	return _fade_rect != null and is_instance_valid(_fade_rect)


## Called by Palette just before theme_changed: freezes the current frame on top and fades it out, so the new
## theme appears softly under it. Skipped quietly headless, under reduce_motion, with no scene or no image.
func capture_before_flip() -> void:
	if not is_inside_tree() or DisplayServer.get_name() == "headless" or _is_reduce_motion():
		return
	if get_tree().current_scene == null:
		return
	var vp: Viewport = get_viewport()
	if vp == null:
		return
	var tex: ViewportTexture = vp.get_texture()
	if tex == null:
		return
	var img: Image = tex.get_image()
	if img == null or img.is_empty():
		return
	_clear_fade()
	_fade_layer = CanvasLayer.new()
	_fade_layer.name = "CrossFade"
	_fade_layer.layer = CROSS_FADE_LAYER_INDEX
	_fade_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_fade_layer)
	_fade_rect = TextureRect.new()
	_fade_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_fade_rect.stretch_mode = TextureRect.STRETCH_SCALE
	_fade_rect.texture = ImageTexture.create_from_image(img)
	_fade_layer.add_child(_fade_rect)
	_fade_tween = create_tween()
	_fade_tween.tween_property(_fade_rect, "modulate:a", 0.0, CROSS_FADE_SEC) \
			.from(1.0).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_fade_tween.finished.connect(_clear_fade)


func _clear_fade() -> void:
	if _fade_tween != null and _fade_tween.is_valid():
		_fade_tween.kill()
	_fade_tween = null
	if _fade_layer != null and is_instance_valid(_fade_layer):
		_fade_layer.queue_free()
	_fade_layer = null
	_fade_rect = null


func _kill_tint_tween() -> void:
	if _tint_tween != null and _tint_tween.is_valid():
		_tint_tween.kill()
	_tint_tween = null


func _is_reduce_motion() -> bool:
	if not is_inside_tree():
		return false
	var sm: Node = get_node_or_null("/root/SaveManager")
	if sm == null or not sm.has_method("get_value"):
		return false
	var settings_val: Variant = sm.call("get_value", "settings", {})
	if settings_val is Dictionary:
		return bool((settings_val as Dictionary).get("reduce_motion", false))
	return false
