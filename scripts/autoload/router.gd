extends Node

const SaveManagerScript = preload("res://scripts/autoload/save_manager.gd")

const SCENES: Dictionary = {
	"boot_intro": "res://scenes/boot_intro.tscn",
	"main_menu": "res://scenes/main_menu.tscn",
	"game": "res://scenes/game.tscn",
	"daily": "res://scenes/daily.tscn",
	"album": "res://scenes/album.tscn",
	"cat_house": "res://scenes/cat_house.tscn",
	"quests": "res://scenes/quests.tscn",
	"pajama": "res://scenes/pajama.tscn",
	"zen": "res://scenes/zen.tscn",
	"settings": "res://scenes/settings.tscn",
}
const FADE_DURATION: float = 0.25

var _layer: CanvasLayer
var _overlay: ColorRect
var _motif: _TransitionMotif
var _transitioning: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS

	_layer = CanvasLayer.new()
	_layer.layer = 100
	add_child(_layer)

	_overlay = ColorRect.new()
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bg: Color = _get_bg_color()
	_overlay.color = Color(bg.r, bg.g, bg.b, 0.0)
	_layer.add_child(_overlay)

	_motif = _TransitionMotif.new()
	_motif.name = "TransitionMotif"
	_motif.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_motif.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_motif.visible = false
	_motif.modulate.a = 0.0
	_layer.add_child(_motif)

	var palette: Node = _get_autoload("Palette")
	if palette != null and palette.has_signal("theme_changed"):
		palette.connect("theme_changed", _on_theme_changed)


func go_to(key: String) -> void:
	if _transitioning:
		return
	if not SCENES.has(key):
		push_error("Router: Unknown scene key '%s'." % key)
		return
	var scene_path: String = str(SCENES[key])
	if _is_reduce_motion():
		ArtAssets.trim_transient_caches()
		BoardDecor.clear_quilt_cache()
		var err: Error = get_tree().change_scene_to_file(scene_path)
		if err != OK:
			push_error("Router: Failed to change scene to '%s' (err %d)." % [scene_path, err])
		return
	_transition_to(scene_path)


func _transition_to(scene_path: String) -> void:
	_transitioning = true

	var bg: Color = _get_bg_color()
	_overlay.color = Color(bg.r, bg.g, bg.b, 0.0)
	_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	if _motif != null:
		_motif.visible = true
		_motif.modulate.a = 0.0
		_motif.queue_redraw()

	var fade_out: Tween = create_tween()
	fade_out.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	fade_out.set_parallel(true)
	fade_out.set_trans(Tween.TRANS_CUBIC)
	fade_out.set_ease(Tween.EASE_IN_OUT)
	fade_out.tween_property(_overlay, "color:a", 1.0, FADE_DURATION)
	if _motif != null:
		fade_out.tween_property(_motif, "modulate:a", 1.0, FADE_DURATION)
	await fade_out.finished

	if not is_inside_tree():
		_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if _motif != null:
			_motif.visible = false
		_transitioning = false
		return

	ArtAssets.trim_transient_caches()
	BoardDecor.clear_quilt_cache()
	var err: Error = get_tree().change_scene_to_file(scene_path)
	if err != OK:
		push_error("Router: Failed to change scene to '%s' (err %d)." % [scene_path, err])

	await get_tree().process_frame
	if not is_inside_tree():
		_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if _motif != null:
			_motif.visible = false
		_transitioning = false
		return

	var fade_in: Tween = create_tween()
	fade_in.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	fade_in.set_parallel(true)
	fade_in.set_trans(Tween.TRANS_CUBIC)
	fade_in.set_ease(Tween.EASE_IN_OUT)
	fade_in.tween_property(_overlay, "color:a", 0.0, FADE_DURATION)
	if _motif != null:
		fade_in.tween_property(_motif, "modulate:a", 0.0, FADE_DURATION)
	await fade_in.finished

	if _motif != null:
		_motif.visible = false
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_transitioning = false


func _is_reduce_motion() -> bool:
	var sm: SaveManagerScript = _get_autoload("SaveManager") as SaveManagerScript
	if sm == null:
		return false
	var settings_val: Variant = sm.get_value("settings", {})
	if settings_val is Dictionary:
		var settings: Dictionary = settings_val as Dictionary
		return bool(settings.get("reduce_motion", false))
	return false


func _get_bg_color() -> Color:
	var palette: Node = _get_autoload("Palette")
	if palette != null and palette.has_method("color"):
		var col: Variant = palette.call("color", "bg")
		if col is Color:
			return col as Color
	return Color(0.0, 0.0, 0.0, 0.0)


func _get_autoload(node_name: String) -> Node:
	if is_inside_tree():
		return get_node_or_null("/root/" + node_name)
	var parent_node: Node = get_parent()
	if parent_node != null:
		return parent_node.get_node_or_null(node_name)
	return null


func _on_theme_changed(_is_night: bool) -> void:
	var current_alpha: float = _overlay.color.a
	var bg: Color = _get_bg_color()
	_overlay.color = Color(bg.r, bg.g, bg.b, current_alpha)
	if _motif != null and _motif.visible:
		_motif.queue_redraw()


## Subtle centered crescent moon + paw emblem painted on the transition veil at peak opacity.
class _TransitionMotif extends Control:
	const MOTIF_ALPHA: float = 0.14

	func _draw() -> void:
		if size.x <= 4.0 or size.y <= 4.0:
			return
		var center: Vector2 = size * 0.5
		var is_night: bool = UiTokens.is_night()
		var base_col: Color = UiTokens.color("lamp") if is_night else UiTokens.color("text")
		var primary: Color = Color(base_col.r, base_col.g, base_col.b, MOTIF_ALPHA)
		var ink: Color = Color(base_col.r, base_col.g, base_col.b, MOTIF_ALPHA * 0.9)
		var moon_rect: Rect2 = Rect2(center + Vector2(-42.0, -34.0), Vector2(56.0, 56.0))
		var paw_rect: Rect2 = Rect2(center + Vector2(6.0, -14.0), Vector2(40.0, 40.0))
		UiIcons.draw(self, &"moon_star", moon_rect, primary, primary, ink)
		UiIcons.draw(self, &"paw", paw_rect, primary, primary, ink)
