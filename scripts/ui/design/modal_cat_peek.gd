class_name ModalCatPeek
extends Control

## Decorative sleeping cat (ears, closed sleepy eyes, rosy blush, and resting paws)
## peeking over the top edge of a popup card. Added as a child of the card PanelContainer
## with mouse_filter IGNORE and zero minimum size so it never alters card layout.

const HEAD_RX: float = 46.0
const HEAD_RY: float = 28.0
const EAR_HEIGHT: float = 22.0


func _init() -> void:
	name = "ModalCatPeek"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2.ZERO


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_connect_palette()
	if not resized.is_connected(queue_redraw):
		resized.connect(queue_redraw)
	queue_redraw()


func _exit_tree() -> void:
	_disconnect_palette()
	if resized.is_connected(queue_redraw):
		resized.disconnect(queue_redraw)


func _draw() -> void:
	var parent_ctrl: Control = get_parent() as Control
	var ref_width: float = size.x
	var cx: float = size.x * 0.5
	var top_y: float = -position.y
	if parent_ctrl != null and parent_ctrl.size.x > 1.0:
		ref_width = parent_ctrl.size.x
		cx = parent_ctrl.size.x * 0.5 - position.x
	if ref_width <= 1.0:
		return

	var surface_col: Color = UiTokens.color("surface")
	var accent_col: Color = UiTokens.color("accent")
	var warning_col: Color = UiTokens.color("warning")
	var ink_col: Color = UiTokens.color("text")
	# Same ink line as the kit popup card it sits on (light rim in night high contrast).
	var outline_col: Color = UiTokens.color("ink")
	if UiTokens.is_night() and UiTokens.high_contrast():
		outline_col = UiTokens.color("border_strong")
	var fur_col: Color = accent_col.lerp(surface_col, 0.42)
	var paw_col: Color = fur_col.lightened(0.08)
	var inner_ear_col: Color = warning_col.lerp(surface_col, 0.52)
	var blush_base: Color = warning_col.lerp(accent_col, 0.20)
	var blush_col: Color = Color(blush_base.r, blush_base.g, blush_base.b, 0.36)

	var head_center: Vector2 = Vector2(cx, top_y + 4.0)

	# Soft drop shadow behind peeking head.
	var shadow_col: Color = UiTokens.color("shadow")
	var shadow_rect: Rect2 = Rect2(
		Vector2(cx - HEAD_RX, top_y - HEAD_RY + 2.0),
		Vector2(HEAD_RX * 2.0, HEAD_RY + 10.0)
	)
	UiDraw.draw_soft_shadow(self, shadow_rect, HEAD_RY * 0.85, shadow_col, Vector2(0.0, 2.0))

	# Outer and inner ears.
	for side: int in [-1, 1]:
		var s: float = float(side)
		var ear_pts: PackedVector2Array = PackedVector2Array([
			Vector2(cx + s * 38.0, top_y - 4.0),
			Vector2(cx + s * 31.0, top_y - HEAD_RY - EAR_HEIGHT + 6.0),
			Vector2(cx + s * 12.0, top_y - HEAD_RY + 5.0),
		])
		draw_colored_polygon(ear_pts, fur_col)
		draw_polyline(PackedVector2Array([ear_pts[0], ear_pts[1], ear_pts[2]]), outline_col, 3.0, true)

		var inner_pts: PackedVector2Array = PackedVector2Array([
			Vector2(cx + s * 33.0, top_y - 8.0),
			Vector2(cx + s * 29.0, top_y - HEAD_RY - EAR_HEIGHT + 13.0),
			Vector2(cx + s * 17.0, top_y - HEAD_RY + 9.0),
		])
		draw_colored_polygon(inner_pts, inner_ear_col)

	# Rounded cat head dome peeking over the card top border.
	var head_pts: PackedVector2Array = PackedVector2Array()
	var top_rim_pts: PackedVector2Array = PackedVector2Array()
	var segs: int = 20
	for i: int in range(segs + 1):
		var a: float = PI + PI * float(i) / float(segs)
		var pt: Vector2 = Vector2(head_center.x + cos(a) * HEAD_RX, head_center.y + sin(a) * HEAD_RY)
		head_pts.append(pt)
		top_rim_pts.append(pt)
	head_pts.append(Vector2(cx + HEAD_RX, top_y + 10.0))
	head_pts.append(Vector2(cx - HEAD_RX, top_y + 10.0))
	draw_colored_polygon(head_pts, fur_col)
	draw_polyline(top_rim_pts, outline_col, 3.0, true)

	# Warm forehead stripes.
	var stripe_col: Color = Color(outline_col.r, outline_col.g, outline_col.b, 0.35)
	for offset_x: float in [-7.0, 0.0, 7.0]:
		var len_y: float = 9.0 if is_zero_approx(offset_x) else 7.0
		draw_line(
			Vector2(cx + offset_x, top_y - HEAD_RY + 5.0),
			Vector2(cx + offset_x, top_y - HEAD_RY + 5.0 + len_y),
			stripe_col,
			2.0,
			true
		)

	# Closed sleeping eyes (gentle downward arcs).
	for side_eye: int in [-1, 1]:
		var eye_center: Vector2 = Vector2(cx + float(side_eye) * 16.0, top_y - 8.0)
		draw_arc(eye_center, 6.0, 0.25, PI - 0.25, 10, ink_col, 2.2, true)

	# Rosy blush cheeks.
	draw_circle(Vector2(cx - 25.0, top_y - 2.0), 6.5, blush_col)
	draw_circle(Vector2(cx + 25.0, top_y - 2.0), 6.5, blush_col)

	# Tiny nose dot.
	draw_circle(Vector2(cx, top_y - 3.0), 2.4, inner_ear_col.darkened(0.18))

	# Resting paws over the top edge of the card.
	for side_paw: int in [-1, 1]:
		var px: float = cx + float(side_paw) * 38.0
		var paw_rect: Rect2 = Rect2(Vector2(px - 11.0, top_y - 3.0), Vector2(22.0, 13.0))
		UiDraw.draw_rounded_rect(self, paw_rect, 6.5, paw_col)
		var paw_pts: PackedVector2Array = UiDraw.rounded_rect_points(paw_rect, 6.5, 5)
		if paw_pts.size() >= 2:
			var closed_pts: PackedVector2Array = PackedVector2Array(paw_pts)
			closed_pts.append(paw_pts[0])
			draw_polyline(closed_pts, outline_col, 1.8, true)

	# Subtle floating sleep "z" beside the right ear.
	var z_col: Color = Color(ink_col.r, ink_col.g, ink_col.b, 0.50)
	UiDraw.draw_z(self, Vector2(cx + 50.0, top_y - 32.0), 10.0, z_col, 1.8)


func _on_theme_changed(_is_night: bool) -> void:
	queue_redraw()


func _connect_palette() -> void:
	var pal: Node = _autoload(^"Palette")
	if pal != null and pal.has_signal("theme_changed"):
		if not pal.is_connected("theme_changed", _on_theme_changed):
			pal.connect("theme_changed", _on_theme_changed)


func _disconnect_palette() -> void:
	var pal: Node = _autoload(^"Palette")
	if pal != null and pal.has_signal("theme_changed"):
		if pal.is_connected("theme_changed", _on_theme_changed):
			pal.disconnect("theme_changed", _on_theme_changed)


static func _autoload(node_path: NodePath) -> Node:
	var loop: MainLoop = Engine.get_main_loop()
	if loop is SceneTree:
		var tree: SceneTree = loop as SceneTree
		if tree.root != null:
			return tree.root.get_node_or_null(node_path)
	return null
