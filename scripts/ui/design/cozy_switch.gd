class_name CozySwitch
extends Button

## Cozy sliding toggle switch that acts as a drop-in replacement for On/Off Button controls.
## Screens continue to set `text` and connect `pressed`; setting `switch_on` animates
## a shadowed cream thumb across a 64x36 pill track on the right edge while reserving
## right content margin so left-aligned button text never overlaps the track.

const TRACK_WIDTH: float = 64.0
const TRACK_HEIGHT: float = 36.0
const TRACK_RIGHT_PAD: float = 12.0
const THUMB_PADDING: float = 4.0
const LEFT_TEXT_MARGIN: float = 16.0
const RIGHT_TEXT_MARGIN: float = 88.0
const DEFAULT_MIN_WIDTH: float = 152.0

## Current toggle state. Tweens the thumb over DUR_MICRO when motion is enabled.
var switch_on: bool = false:
	set(value):
		var changed: bool = switch_on != value
		switch_on = value
		_animate_thumb(1.0 if switch_on else 0.0, changed)
		queue_redraw()

var _thumb_t: float = 0.0
var _thumb_tween: Tween = null
var _applying_style: bool = false


func _init() -> void:
	alignment = HORIZONTAL_ALIGNMENT_LEFT
	if custom_minimum_size == Vector2.ZERO:
		custom_minimum_size = Vector2(DEFAULT_MIN_WIDTH, float(UiTokens.CHIP_H))


func _ready() -> void:
	alignment = HORIZONTAL_ALIGNMENT_LEFT
	_thumb_t = 1.0 if switch_on else 0.0
	refresh_style()
	_connect_palette()
	if not resized.is_connected(queue_redraw):
		resized.connect(queue_redraw)


func _exit_tree() -> void:
	_kill_thumb_tween()
	_disconnect_palette()
	if resized.is_connected(queue_redraw):
		resized.disconnect(queue_redraw)


func _notification(what: int) -> void:
	if what == NOTIFICATION_THEME_CHANGED and not _applying_style:
		_enforce_right_margin()
		queue_redraw()


## Applies design-system button visuals while reserving room for the right-edge switch track.
func refresh_style() -> void:
	_applying_style = true
	alignment = HORIZONTAL_ALIGNMENT_LEFT
	var states: Array[StringName] = [&"normal", &"hover", &"pressed", &"disabled", &"focus"]
	for state_name: StringName in states:
		var base_box: StyleBoxFlat = UiTheme.button_box(UiTheme.Variant.SECONDARY, state_name)
		var box: StyleBoxFlat = base_box.duplicate() as StyleBoxFlat
		if state_name != &"focus":
			box.content_margin_left = maxf(box.content_margin_left, LEFT_TEXT_MARGIN)
			box.content_margin_right = maxf(box.content_margin_right, RIGHT_TEXT_MARGIN)
		add_theme_stylebox_override(state_name, box)
		if state_name == &"pressed":
			add_theme_stylebox_override(&"hover_pressed", box)

	var text_col: Color = UiTokens.color("text")
	var pressed_col: Color = text_col.darkened(0.08)
	var disabled_col: Color = Color(text_col.r, text_col.g, text_col.b, 0.45)
	add_theme_font_override(&"font", UiTokens.font(&"bold"))
	add_theme_font_size_override(&"font_size", UiTokens.TYPE_BODY)
	add_theme_color_override(&"font_color", text_col)
	add_theme_color_override(&"font_hover_color", text_col)
	add_theme_color_override(&"font_pressed_color", pressed_col)
	add_theme_color_override(&"font_hover_pressed_color", pressed_col)
	add_theme_color_override(&"font_focus_color", text_col)
	add_theme_color_override(&"font_disabled_color", disabled_col)

	var min_h: float = maxf(custom_minimum_size.y, float(UiTokens.CHIP_H))
	var min_w: float = maxf(custom_minimum_size.x, DEFAULT_MIN_WIDTH)
	custom_minimum_size = Vector2(min_w, min_h)
	UiTheme.attach_press_feel(self)
	_applying_style = false
	queue_redraw()


func _draw() -> void:
	if size.x < TRACK_WIDTH + TRACK_RIGHT_PAD or size.y < TRACK_HEIGHT * 0.5:
		return

	var track_x: float = size.x - TRACK_RIGHT_PAD - TRACK_WIDTH
	var track_y: float = (size.y - TRACK_HEIGHT) * 0.5
	var track_rect: Rect2 = Rect2(Vector2(track_x, track_y), Vector2(TRACK_WIDTH, TRACK_HEIGHT))
	var track_r: float = TRACK_HEIGHT * 0.5

	var off_fill: Color = UiTokens.color("surface_alt")
	var on_fill: Color = UiTokens.color("positive")
	var track_fill: Color = off_fill.lerp(on_fill, _thumb_t)
	var hc: bool = UiTokens.high_contrast()
	var border_w: float = 3.0 if hc else 2.0
	var off_border: Color = UiTokens.color("border_strong") if hc else UiTokens.color("border")
	var on_border: Color = UiTokens.color("border_strong") if hc else on_fill.darkened(0.20)
	var track_border: Color = off_border.lerp(on_border, _thumb_t)
	if disabled:
		track_fill = track_fill.lerp(off_fill, 0.45)
		track_fill.a = 0.62
		track_border.a = 0.55

	UiDraw.draw_rounded_rect(self, track_rect, track_r, track_border)
	var inner_rect: Rect2 = track_rect.grow(-border_w)
	var inner_r: float = maxf(track_r - border_w, 2.0)
	UiDraw.draw_rounded_rect(self, inner_rect, inner_r, track_fill)
	if _thumb_t > 0.05 and not disabled:
		var rim_col: Color = UiTokens.color("highlight")
		rim_col.a *= _thumb_t
		UiDraw.draw_inner_rim(self, inner_rect, inner_r, rim_col, 1.2)

	if hc and _thumb_t > 0.5:
		var check_col: Color = UiTokens.color("on_positive")
		var check_rect: Rect2 = Rect2(
			Vector2(track_rect.position.x + 8.0, track_rect.position.y + 9.0),
			Vector2(16.0, 18.0)
		)
		UiIcons.draw(self, &"check", check_rect, check_col, check_col, check_col)

	var thumb_d: float = TRACK_HEIGHT - THUMB_PADDING * 2.0
	var thumb_r: float = thumb_d * 0.5
	var left_cx: float = track_rect.position.x + THUMB_PADDING + thumb_r
	var right_cx: float = track_rect.end.x - THUMB_PADDING - thumb_r
	var thumb_cx: float = lerpf(left_cx, right_cx, _thumb_t)
	var thumb_cy: float = track_rect.position.y + TRACK_HEIGHT * 0.5
	var thumb_center: Vector2 = Vector2(thumb_cx, thumb_cy)
	var thumb_rect: Rect2 = Rect2(Vector2(thumb_cx - thumb_r, thumb_cy - thumb_r), Vector2(thumb_d, thumb_d))

	if not disabled:
		UiDraw.draw_soft_shadow(self, thumb_rect, thumb_r, UiTokens.color("shadow"), Vector2(0.0, 2.0))

	var thumb_fill: Color = Color("#F5EBD8") if UiTokens.is_night() else Color("#FFFDF9")
	if disabled:
		thumb_fill.a = 0.78
	UiDraw.draw_rounded_rect(self, thumb_rect, thumb_r, thumb_fill)

	var thumb_outline: Color = UiTokens.color("border_strong") if hc else UiTokens.color("border")
	draw_arc(thumb_center, thumb_r - 0.5, 0.0, TAU, 24, thumb_outline, 1.5, true)
	draw_circle(
		Vector2(thumb_cx - thumb_r * 0.28, thumb_cy - thumb_r * 0.28),
		maxf(2.0, thumb_r * 0.20),
		Color(1.0, 1.0, 1.0, 0.55)
	)


func _enforce_right_margin() -> void:
	var normal_sb: StyleBox = get_theme_stylebox(&"normal")
	if normal_sb == null or normal_sb.content_margin_right >= RIGHT_TEXT_MARGIN - 0.5:
		return
	_applying_style = true
	alignment = HORIZONTAL_ALIGNMENT_LEFT
	var states: Array[StringName] = [&"normal", &"hover", &"pressed", &"hover_pressed", &"disabled"]
	for state_name: StringName in states:
		if has_theme_stylebox_override(state_name):
			var sb: StyleBox = get_theme_stylebox(state_name)
			if sb != null:
				var dup: StyleBox = sb.duplicate() as StyleBox
				dup.content_margin_left = maxf(dup.content_margin_left, LEFT_TEXT_MARGIN)
				dup.content_margin_right = maxf(dup.content_margin_right, RIGHT_TEXT_MARGIN)
				add_theme_stylebox_override(state_name, dup)
	_applying_style = false


func _animate_thumb(target: float, allow_tween: bool) -> void:
	_kill_thumb_tween()
	if not allow_tween or not is_inside_tree() or not UiTokens.motion_enabled():
		_thumb_t = target
		queue_redraw()
		return
	_thumb_tween = create_tween()
	_thumb_tween.tween_method(_set_thumb_t, _thumb_t, target, UiTokens.DUR_MICRO) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func _set_thumb_t(val: float) -> void:
	_thumb_t = val
	queue_redraw()


func _kill_thumb_tween() -> void:
	if _thumb_tween != null and _thumb_tween.is_valid():
		_thumb_tween.kill()
	_thumb_tween = null


func _on_theme_changed(_is_night: bool) -> void:
	refresh_style()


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
