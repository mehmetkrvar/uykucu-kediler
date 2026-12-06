class_name TouchScroll
extends ScrollContainer

## Mobile-friendly ScrollContainer that never gets stuck on cards, buttons, or sliders.
## Handles single-finger touch dragging with axis intent detection, cleanly cancels child
## button presses / accidental slider bumps once scrolling begins (without stranding
## Viewport mouse focus), applies smooth native-feel deceleration momentum, respects
## higher modal overlays, and forces MOUSE_FILTER_PASS on nested content controls so
## taps, slider drags, mouse wheel, and touch scrolling all work effortlessly.

const DRAG_THRESHOLD_PX: float = 14.0
const SLIDER_AXIS_RATIO: float = 1.25
const MOMENTUM_FRICTION: float = 6.5
const MIN_COAST_SPEED: float = 18.0
const MAX_COAST_SPEED: float = 2800.0
const VELOCITY_SMOOTHING: float = 0.45

var _touch_down: bool = false
var _dragging: bool = false
var _start_pos: Vector2 = Vector2.ZERO
var _last_pos: Vector2 = Vector2.ZERO
var _last_time_us: int = 0
var _scroll_accum: Vector2 = Vector2.ZERO
var _velocity: Vector2 = Vector2.ZERO
var _coasting: bool = false

var _pressed_button: BaseButton = null
var _pressed_slider: Slider = null
var _slider_start_value: float = 0.0


func _init() -> void:
	follow_focus = false
	scroll_deadzone = 10000   # TouchScroll handles touch dragging itself (avoids 2x scroll with C++ ScrollContainer)
	mouse_filter = Control.MOUSE_FILTER_PASS


func _ready() -> void:
	follow_focus = false
	scroll_deadzone = 10000
	if not child_entered_tree.is_connected(_on_child_entered):
		child_entered_tree.connect(_on_child_entered)
	fix_child_filters()
	set_process(false)


func _exit_tree() -> void:
	_stop_all()


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED:
		if not is_visible_in_tree():
			_stop_all()
	elif what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		_stop_all()


func is_dragging() -> bool:
	return _dragging


func is_coasting() -> bool:
	return _coasting


## Ensures child cards, panels, buttons, and sliders pass pointer events instead of blocking scrolling.
func fix_child_filters() -> void:
	for child: Node in get_children():
		if child == get_h_scroll_bar() or child == get_v_scroll_bar():
			continue
		_fix_node_recursive(child)


func _fix_node_recursive(node: Node) -> void:
	if node is Control:
		var ctrl: Control = node as Control
		if ctrl.mouse_filter == Control.MOUSE_FILTER_STOP:
			ctrl.mouse_filter = Control.MOUSE_FILTER_PASS
	for child: Node in node.get_children():
		_fix_node_recursive(child)


func _on_child_entered(node: Node) -> void:
	if node == get_h_scroll_bar() or node == get_v_scroll_bar():
		return
	_fix_node_recursive(node)


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		if _touch_down or _coasting:
			_stop_all()
		return

	if event is InputEventScreenTouch:
		_handle_screen_touch(event as InputEventScreenTouch)
	elif event is InputEventScreenDrag:
		_handle_screen_drag(event as InputEventScreenDrag)
	elif event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		# Consume emulated mouse-down only when catching a fast-coasting scroll;
		# let mouse-up reach Viewport so gui.mouse_focus_mask always clears cleanly
		# (the pressed child button/slider was already disarmed by _cancel_child_press).
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed and _dragging:
			_consume_input()
	elif event is InputEventMouseMotion:
		if _dragging:
			_consume_input()


func _process(delta: float) -> void:
	if not _coasting or _touch_down or not is_visible_in_tree():
		_coasting = false
		set_process(false)
		return

	var dt: float = minf(maxf(delta, 0.0), 0.05)
	var before_h: int = scroll_horizontal
	var before_v: int = scroll_vertical
	_apply_scroll_delta(-_velocity * dt)

	# Stop coasting along an axis if we hit the top/bottom/side limit.
	if _can_scroll_h() and scroll_horizontal == before_h and absf(_velocity.x) > 40.0:
		_velocity.x = 0.0
	if _can_scroll_v() and scroll_vertical == before_v and absf(_velocity.y) > 40.0:
		_velocity.y = 0.0

	var decay: float = exp(-MOMENTUM_FRICTION * dt)
	_velocity *= decay
	if _velocity.length() < MIN_COAST_SPEED:
		_velocity = Vector2.ZERO
		_coasting = false
		set_process(false)


func _handle_screen_touch(ev: InputEventScreenTouch) -> void:
	if ev.index != 0:
		if _touch_down:
			_cancel_active_drag()
		return

	if ev.pressed:
		if not _point_inside_control(self, ev.position):
			return
		if _point_on_scrollbar(ev.position) or _is_point_occluded(ev.position):
			return

		var was_coasting_fast: bool = _coasting and _velocity.length() > 140.0
		_coasting = false
		_velocity = Vector2.ZERO
		set_process(false)

		var local_pos: Vector2 = _to_local_pos(ev.position)
		_touch_down = true
		_dragging = false
		_start_pos = local_pos
		_last_pos = local_pos
		_last_time_us = Time.get_ticks_usec()
		_scroll_accum = Vector2(float(scroll_horizontal), float(scroll_vertical))
		_pressed_slider = _find_slider_at(ev.position)
		_slider_start_value = _pressed_slider.value if _pressed_slider != null else 0.0
		_pressed_button = _find_button_at(ev.position) if _pressed_slider == null else null

		# Catching a fast-coasting list stops motion without accidentally clicking a card.
		if was_coasting_fast:
			_cancel_child_press()
			_dragging = true
			_consume_input()
	else:
		if not _touch_down:
			return
		var was_dragging: bool = _dragging
		_touch_down = false
		_dragging = false
		_pressed_button = null
		_pressed_slider = null
		if was_dragging:
			_consume_input()
			var speed: float = _velocity.length()
			if speed >= MIN_COAST_SPEED:
				if speed > MAX_COAST_SPEED:
					_velocity = _velocity.normalized() * MAX_COAST_SPEED
				_coasting = true
				set_process(true)
			else:
				_velocity = Vector2.ZERO


func _handle_screen_drag(ev: InputEventScreenDrag) -> void:
	if ev.index != 0 or not _touch_down:
		return

	var local_pos: Vector2 = _to_local_pos(ev.position)
	var total: Vector2 = local_pos - _start_pos
	var step: Vector2 = local_pos - _last_pos
	var now_us: int = Time.get_ticks_usec()
	var dt: float = maxf(float(now_us - _last_time_us) / 1000000.0, 0.004)
	_last_time_us = now_us
	_last_pos = local_pos

	var can_h: bool = _can_scroll_h()
	var can_v: bool = _can_scroll_v()

	if not _dragging:
		# If the user intentionally drags horizontally on a Slider inside a vertical scroll,
		# hand off the gesture to the Slider so subsequent vertical drift won't revert it.
		if _pressed_slider != null and can_v and not can_h:
			if absf(total.x) >= DRAG_THRESHOLD_PX and absf(total.x) > absf(total.y):
				_reset_touch()
				return

		# If dragging strongly perpendicular to a single-axis scroll, release early.
		if can_h and not can_v:
			if absf(total.y) >= DRAG_THRESHOLD_PX and absf(total.y) > absf(total.x) * SLIDER_AXIS_RATIO:
				_reset_touch()
				return

		var trigger: bool = false
		if can_v and not can_h:
			if absf(total.y) >= DRAG_THRESHOLD_PX:
				if _pressed_slider != null:
					trigger = absf(total.y) >= absf(total.x) * SLIDER_AXIS_RATIO
				else:
					trigger = absf(total.y) >= absf(total.x) * 0.75
		elif can_h and not can_v:
			if absf(total.x) >= DRAG_THRESHOLD_PX and absf(total.x) >= absf(total.y) * 0.75:
				trigger = true
		elif can_h and can_v:
			trigger = total.length() >= DRAG_THRESHOLD_PX

		if not trigger:
			return

		_dragging = true
		_cancel_child_press()
		# Apply the initial drag motion smoothly so scroll follows the finger with zero jump.
		_scroll_accum = Vector2(float(scroll_horizontal), float(scroll_vertical))
		_apply_scroll_delta(-total)
		_velocity = _mask_velocity(total / maxf(dt, 0.016))
		_consume_input()
		return

	_apply_scroll_delta(-step)
	var inst_vel: Vector2 = _mask_velocity(step / dt)
	_velocity = _velocity.lerp(inst_vel, VELOCITY_SMOOTHING)
	_consume_input()


func _apply_scroll_delta(delta: Vector2) -> void:
	if _can_scroll_h():
		var max_h: float = _max_scroll_h()
		_scroll_accum.x = clampf(_scroll_accum.x + delta.x, 0.0, max_h)
		scroll_horizontal = int(roundf(_scroll_accum.x))
	if _can_scroll_v():
		var max_v: float = _max_scroll_v()
		_scroll_accum.y = clampf(_scroll_accum.y + delta.y, 0.0, max_v)
		scroll_vertical = int(roundf(_scroll_accum.y))


func _mask_velocity(v: Vector2) -> Vector2:
	return Vector2(v.x if _can_scroll_h() else 0.0, v.y if _can_scroll_v() else 0.0)


func _can_scroll_h() -> bool:
	return horizontal_scroll_mode != SCROLL_MODE_DISABLED and _max_scroll_h() > 0.5


func _can_scroll_v() -> bool:
	return vertical_scroll_mode != SCROLL_MODE_DISABLED and _max_scroll_v() > 0.5


func _max_scroll_h() -> float:
	var hbar: HScrollBar = get_h_scroll_bar()
	if hbar != null and hbar.max_value > hbar.page:
		return maxf(0.0, float(hbar.max_value - hbar.page))
	var content_w: float = 0.0
	for child: Node in get_children():
		if child is Control and child != get_h_scroll_bar() and child != get_v_scroll_bar():
			var c: Control = child as Control
			if c.visible:
				content_w = maxf(content_w, maxf(c.size.x, c.get_combined_minimum_size().x))
	return maxf(0.0, content_w - size.x)


func _max_scroll_v() -> float:
	var vbar: VScrollBar = get_v_scroll_bar()
	if vbar != null and vbar.max_value > vbar.page:
		return maxf(0.0, float(vbar.max_value - vbar.page))
	var content_h: float = 0.0
	for child: Node in get_children():
		if child is Control and child != get_h_scroll_bar() and child != get_v_scroll_bar():
			var c: Control = child as Control
			if c.visible:
				content_h = maxf(content_h, maxf(c.size.y, c.get_combined_minimum_size().y))
	return maxf(0.0, content_h - size.y)


func _cancel_child_press() -> void:
	if _pressed_button != null and is_instance_valid(_pressed_button):
		if not _pressed_button.disabled:
			_pressed_button.disabled = true
			_pressed_button.disabled = false
		_pressed_button.release_focus()
	_pressed_button = null

	if _pressed_slider != null and is_instance_valid(_pressed_slider):
		if _pressed_slider.editable:
			_pressed_slider.editable = false
			_pressed_slider.editable = true
		_pressed_slider.value = _slider_start_value
		_pressed_slider.release_focus()
	_pressed_slider = null


func _cancel_active_drag() -> void:
	_cancel_child_press()
	_reset_touch()


func _reset_touch() -> void:
	_touch_down = false
	_dragging = false
	_pressed_button = null
	_pressed_slider = null


func _stop_all() -> void:
	_reset_touch()
	_coasting = false
	_velocity = Vector2.ZERO
	set_process(false)


func _to_local_pos(vp_pos: Vector2) -> Vector2:
	return get_global_transform_with_canvas().affine_inverse() * vp_pos


func _point_inside_control(ctrl: Control, vp_pos: Vector2) -> bool:
	var local: Vector2 = ctrl.get_global_transform_with_canvas().affine_inverse() * vp_pos
	return Rect2(Vector2.ZERO, ctrl.size).has_point(local)


func _point_on_scrollbar(vp_pos: Vector2) -> bool:
	var vbar: VScrollBar = get_v_scroll_bar()
	if vbar != null and vbar.visible and _point_inside_control(vbar, vp_pos):
		return true
	var hbar: HScrollBar = get_h_scroll_bar()
	if hbar != null and hbar.visible and _point_inside_control(hbar, vp_pos):
		return true
	return false


## True when a visible MOUSE_FILTER_STOP overlay drawn on top of this TouchScroll covers vp_pos.
func _is_point_occluded(vp_pos: Vector2) -> bool:
	var cur: Node = self
	var parent: Node = get_parent()
	while parent != null:
		var idx: int = cur.get_index()
		var siblings: Array[Node] = parent.get_children()
		for i: int in range(idx + 1, siblings.size()):
			var sib: Node = siblings[i]
			if _subtree_blocks_point(sib, vp_pos):
				return true
		cur = parent
		parent = cur.get_parent()
	return false


func _subtree_blocks_point(node: Node, vp_pos: Vector2) -> bool:
	if node is CanvasItem and not (node as CanvasItem).visible:
		return false
	if node is Control:
		var ctrl: Control = node as Control
		if ctrl.mouse_filter == Control.MOUSE_FILTER_STOP and _point_inside_control(ctrl, vp_pos):
			return true
	for child: Node in node.get_children():
		if _subtree_blocks_point(child, vp_pos):
			return true
	return false


func _find_button_at(vp_pos: Vector2) -> BaseButton:
	return _find_typed_at(self, vp_pos, true) as BaseButton


func _find_slider_at(vp_pos: Vector2) -> Slider:
	return _find_typed_at(self, vp_pos, false) as Slider


func _find_typed_at(node: Node, vp_pos: Vector2, want_button: bool) -> Control:
	var children: Array[Node] = node.get_children()
	for i: int in range(children.size() - 1, -1, -1):
		var child: Node = children[i]
		if child == get_h_scroll_bar() or child == get_v_scroll_bar():
			continue
		if child is CanvasItem and not (child as CanvasItem).visible:
			continue
		var found: Control = _find_typed_at(child, vp_pos, want_button)
		if found != null:
			return found
		if child is Control:
			var ctrl: Control = child as Control
			if _point_inside_control(ctrl, vp_pos):
				if want_button and ctrl is BaseButton and not (ctrl as BaseButton).disabled:
					return ctrl
				if not want_button and ctrl is Slider and (ctrl as Slider).editable:
					return ctrl
	return null


func _consume_input() -> void:
	var vp: Viewport = get_viewport()
	if vp != null:
		vp.set_input_as_handled()
