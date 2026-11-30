class_name SafeAreaContainer
extends MarginContainer

## Applies device safe-area insets (notches, camera cutouts, home indicators)
## converted from physical screen pixels into viewport coordinates, plus a
## consistent base padding. Works with canvas_items/expand stretch on mobile
## and cleanly falls back on desktop windows and headless runs.

const DEFAULT_BASE_PADDING: int = 24

@export var base_padding: int = DEFAULT_BASE_PADDING:
	set(value):
		base_padding = maxi(0, value)
		if is_inside_tree():
			apply_safe_area()


func _init() -> void:
	anchor_left = 0.0
	anchor_top = 0.0
	anchor_right = 1.0
	anchor_bottom = 1.0
	offset_left = 0.0
	offset_top = 0.0
	offset_right = 0.0
	offset_bottom = 0.0
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	grow_vertical = Control.GROW_DIRECTION_BOTH


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var viewport: Viewport = get_viewport()
	if viewport != null and not viewport.size_changed.is_connected(_on_viewport_size_changed):
		viewport.size_changed.connect(_on_viewport_size_changed)
	apply_safe_area()


func _exit_tree() -> void:
	var viewport: Viewport = get_viewport()
	if viewport != null and viewport.size_changed.is_connected(_on_viewport_size_changed):
		viewport.size_changed.disconnect(_on_viewport_size_changed)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_RESUMED and is_inside_tree():
		apply_safe_area()


func apply_safe_area() -> void:
	var left_margin: int = base_padding
	var top_margin: int = base_padding
	var right_margin: int = base_padding
	var bottom_margin: int = base_padding

	var viewport: Viewport = get_viewport()
	if viewport == null:
		_set_margins(left_margin, top_margin, right_margin, bottom_margin)
		return

	var viewport_size: Vector2 = viewport.get_visible_rect().size
	if viewport_size.x <= 0.0 or viewport_size.y <= 0.0:
		_set_margins(left_margin, top_margin, right_margin, bottom_margin)
		return

	var safe_area: Rect2i = DisplayServer.get_display_safe_area()
	var screen_size: Vector2i = DisplayServer.screen_get_size()

	if safe_area.has_area() and screen_size.x > 0 and screen_size.y > 0:
		var is_mobile: bool = OS.has_feature("ios") or OS.has_feature("android") or OS.has_feature("mobile")
		if is_mobile:
			var scale_x: float = viewport_size.x / float(screen_size.x)
			var scale_y: float = viewport_size.y / float(screen_size.y)
			var inset_left: int = maxi(0, safe_area.position.x)
			var inset_top: int = maxi(0, safe_area.position.y)
			var inset_right: int = maxi(0, screen_size.x - safe_area.end.x)
			var inset_bottom: int = maxi(0, screen_size.y - safe_area.end.y)
			left_margin += ceili(float(inset_left) * scale_x)
			top_margin += ceili(float(inset_top) * scale_y)
			right_margin += ceili(float(inset_right) * scale_x)
			bottom_margin += ceili(float(inset_bottom) * scale_y)
		else:
			var window_rect: Rect2i = Rect2i(
				DisplayServer.window_get_position(),
				DisplayServer.window_get_size()
			)
			if window_rect.has_area():
				var clipped: Rect2i = safe_area.intersection(window_rect)
				if clipped.has_area():
					var scale_x: float = viewport_size.x / float(window_rect.size.x)
					var scale_y: float = viewport_size.y / float(window_rect.size.y)
					var inset_left: int = maxi(0, clipped.position.x - window_rect.position.x)
					var inset_top: int = maxi(0, clipped.position.y - window_rect.position.y)
					var inset_right: int = maxi(0, window_rect.end.x - clipped.end.x)
					var inset_bottom: int = maxi(0, window_rect.end.y - clipped.end.y)
					left_margin += ceili(float(inset_left) * scale_x)
					top_margin += ceili(float(inset_top) * scale_y)
					right_margin += ceili(float(inset_right) * scale_x)
					bottom_margin += ceili(float(inset_bottom) * scale_y)

	_set_margins(left_margin, top_margin, right_margin, bottom_margin)


func _on_viewport_size_changed() -> void:
	apply_safe_area()


func _set_margins(left: int, top: int, right: int, bottom: int) -> void:
	add_theme_constant_override("margin_left", left)
	add_theme_constant_override("margin_top", top)
	add_theme_constant_override("margin_right", right)
	add_theme_constant_override("margin_bottom", bottom)
