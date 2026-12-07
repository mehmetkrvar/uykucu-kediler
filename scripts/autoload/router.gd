extends Node

const SaveManagerScript = preload("res://scripts/autoload/save_manager.gd")

const SCENES: Dictionary = {
	"splash": "res://scenes/splash_screen.tscn",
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
const FADE_DURATION := 0.25

var _layer: CanvasLayer
var _overlay: ColorRect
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

	var fade_out: Tween = create_tween()
	fade_out.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	fade_out.tween_property(_overlay, "color:a", 1.0, FADE_DURATION)
	await fade_out.finished

	if not is_inside_tree():
		_transitioning = false
		return

	var err: Error = get_tree().change_scene_to_file(scene_path)
	if err != OK:
		push_error("Router: Failed to change scene to '%s' (err %d)." % [scene_path, err])

	await get_tree().process_frame
	if not is_inside_tree():
		_transitioning = false
		return

	var fade_in: Tween = create_tween()
	fade_in.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	fade_in.tween_property(_overlay, "color:a", 0.0, FADE_DURATION)
	await fade_in.finished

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
