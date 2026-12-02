class_name BoardInput
extends Control

## Touch-only input overlay placed as a full-rect sibling on top of BoardView.
## Translates InputEventScreenTouch / InputEventScreenDrag into DragLogic state
## updates, live preview visuals, AreaBadge updates, cat reactions, haptics,
## and blanket placement / removal on BoardState.

const DragLogicScript = preload("res://scripts/core/drag_logic.gd")
const HapticsScript = preload("res://scripts/core/haptics.gd")
const AreaBadgeScript = preload("res://scripts/board/area_badge.gd")

const LONG_PRESS_SEC: float = 0.45

signal blanket_placed(blanket: Blanket, removed: Array)
signal blanket_removed(blanket: Blanket)
signal drag_started(cell: Vector2i)
signal drag_cancelled
signal cat_long_pressed(cell: Vector2i)
signal long_press_ended

var view: BoardView = null
var enabled: bool = true:
	set(value):
		if enabled == value:
			return
		enabled = value
		if not enabled:
			cancel_drag()

var _drag: DragLogicScript = null
var _badge: AreaBadgeScript = null
var _last_status: int = DragLogicScript.Status.NONE
var _last_area: int = 0
var _yawned_cats: Dictionary[Vector2i, bool] = {}
var _obstacle_tap_active: bool = false
var _obstacle_tap_cell: Vector2i = Vector2i(-1, -1)
var _long_press_tracking: bool = false
var _long_press_fired: bool = false
var _suppress_tap: bool = false
var _long_press_cell: Vector2i = Vector2i(-1, -1)
var _long_press_elapsed: float = 0.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_process(false)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_process(_long_press_tracking)


func _exit_tree() -> void:
	set_process(false)


func _process(delta: float) -> void:
	_advance_long_press(delta)


func _advance_long_press(delta: float) -> void:
	if not _long_press_tracking:
		set_process(false)
		return
	if not enabled or view == null or view.state == null or view.state.level == null:
		_stop_long_press_tracking()
		return
	if _drag == null or not _drag.active or _drag.moved:
		_stop_long_press_tracking()
		return
	_long_press_elapsed += maxf(delta, 0.0)
	if _long_press_elapsed >= LONG_PRESS_SEC:
		var cell: Vector2i = _long_press_cell
		_long_press_tracking = false
		_long_press_fired = true
		_suppress_tap = true
		set_process(false)
		if view != null:
			view.preview_rect = Rect2i()
			view.preview_status = DragLogicScript.Status.NONE
		if _badge != null and is_instance_valid(_badge):
			_badge.hide_badge()
		cat_long_pressed.emit(cell)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_WINDOW_FOCUS_OUT \
			or what == NOTIFICATION_APPLICATION_FOCUS_OUT \
			or what == NOTIFICATION_APPLICATION_PAUSED:
		cancel_drag()


func setup(v: BoardView) -> void:
	cancel_drag()
	view = v
	if view != null and view.state != null:
		_drag = DragLogicScript.new(view.state)
	else:
		_drag = null

	if _badge == null or not is_instance_valid(_badge):
		_badge = AreaBadgeScript.new()
		_badge.name = "AreaBadge"
		add_child(_badge)
	_badge.hide_badge()


func cancel_drag() -> void:
	var was_active: bool = _drag != null and _drag.active
	var was_long_press: bool = _long_press_fired
	_reset_drag_state()
	if was_long_press:
		long_press_ended.emit()
	if was_active:
		drag_cancelled.emit()


func _gui_input(event: InputEvent) -> void:
	if not enabled:
		return
	if view == null or view.state == null or view.layout == null:
		return
	if view.layout.cell_size <= 0.0:
		return

	if event is InputEventScreenTouch:
		_handle_screen_touch(event as InputEventScreenTouch)
	elif event is InputEventScreenDrag:
		_handle_screen_drag(event as InputEventScreenDrag)


func _handle_screen_touch(event: InputEventScreenTouch) -> void:
	if event.index != 0:
		if (_drag != null and _drag.active) or _obstacle_tap_active:
			cancel_drag()
			_accept_handled()
		return

	if event.pressed:
		if _drag == null or _drag.state != view.state:
			_drag = DragLogicScript.new(view.state)
		if _drag.active or _obstacle_tap_active:
			cancel_drag()

		var view_local: Vector2 = _to_view_local(event.position)
		var cell: Vector2i = view.layout.local_to_cell(view_local)
		if view.state.level != null and view.state.level.cell(cell) == LevelData.CELL_OBSTACLE:
			_obstacle_tap_active = true
			_obstacle_tap_cell = cell
			_accept_handled()
			return
		if not _drag.begin(cell):
			return

		_yawned_cats.clear()
		var start_status: int = _drag.status()
		_last_status = start_status
		_last_area = _drag.area()
		view.preview_rect = _drag.rect()
		view.preview_status = start_status

		var cat_view: CatView = view.cat_view_at(cell)
		if cat_view != null:
			_yawned_cats[cell] = true
			cat_view.look_up()

		var cat_at_cell: CatData = view.state.level.cat_at(cell) if view.state.level != null else null
		if cat_at_cell != null:
			_long_press_tracking = true
			_long_press_fired = false
			_suppress_tap = false
			_long_press_cell = cell
			_long_press_elapsed = 0.0
			set_process(true)
		else:
			_stop_long_press_tracking()

		drag_started.emit(cell)
		_accept_handled()
	else:
		if _obstacle_tap_active:
			var tap_cell: Vector2i = _obstacle_tap_cell
			_obstacle_tap_active = false
			_obstacle_tap_cell = Vector2i(-1, -1)
			var rel_local: Vector2 = _to_view_local(event.position)
			var rel_cell: Vector2i = view.layout.local_to_cell(rel_local)
			if rel_cell == tap_cell and view.state.level != null \
					and view.state.level.cell(tap_cell) == LevelData.CELL_OBSTACLE:
				_handle_obstacle_tap(tap_cell)
			_accept_handled()
			return

		if _drag == null or not _drag.active:
			return

		var was_tap: bool = _drag.is_tap()
		var was_long_press: bool = _long_press_fired
		var suppress_tap: bool = _suppress_tap
		var anchor_cell: Vector2i = _drag.anchor
		var final_rect: Rect2i = _drag.rect()
		var final_status: int = _drag.status()

		_reset_drag_state()

		if was_long_press:
			long_press_ended.emit()

		if was_tap:
			if not suppress_tap:
				_handle_tap(anchor_cell)
		else:
			_handle_drag_release(final_rect, final_status)

		_accept_handled()


func _handle_screen_drag(event: InputEventScreenDrag) -> void:
	if event.index != 0:
		if (_drag != null and _drag.active) or _obstacle_tap_active:
			cancel_drag()
			_accept_handled()
		return

	if _obstacle_tap_active:
		var obs_local: Vector2 = _to_view_local(event.position)
		var obs_cell: Vector2i = view.layout.local_to_cell(obs_local)
		if obs_cell != _obstacle_tap_cell:
			_obstacle_tap_active = false
			_obstacle_tap_cell = Vector2i(-1, -1)
		_accept_handled()
		return

	if _drag == null or not _drag.active:
		return

	var view_local: Vector2 = _to_view_local(event.position)
	var cell: Vector2i = view.layout.local_to_cell(view_local)

	if _long_press_fired:
		if cell == _long_press_cell:
			_accept_handled()
			return
		_long_press_fired = false
		long_press_ended.emit()
		if not enabled or _drag == null or not _drag.active:
			return
	elif _long_press_tracking and cell != _long_press_cell:
		_stop_long_press_tracking()

	var changed: bool = _drag.update(cell)
	var current_rect: Rect2i = _drag.rect()
	var current_area: int = _drag.area()
	var area_changed: bool = current_area != _last_area
	var st: int = _drag.status()

	view.preview_rect = current_rect
	view.preview_status = st

	if _badge != null and is_instance_valid(_badge):
		_badge.show_at(event.position, _drag.badge_text(), st == DragLogicScript.Status.CORRECT)

	var became_correct: bool = (
		st == DragLogicScript.Status.CORRECT
		and _last_status != DragLogicScript.Status.CORRECT
	)
	if became_correct:
		HapticsScript.soft()
	elif changed:
		HapticsScript.tick()

	if area_changed:
		_play_sfx(&"drag_tick", clampi(current_area - 1, 0, 9))
	if became_correct:
		_play_sfx(&"area_correct")

	_last_status = st
	_last_area = current_area

	if changed:
		_yawn_newly_covered_cats(current_rect)

	_accept_handled()


func _handle_tap(cell: Vector2i) -> void:
	if view == null or view.state == null or view.state.level == null:
		return

	var existing: Blanket = view.state.blanket_at(cell)
	if existing != null:
		if not existing.fixed:
			_play_sfx(&"blanket_remove")
			view.state.remove(existing)
			blanket_removed.emit(existing)
			HapticsScript.puff()
		return

	var cat: CatData = view.state.level.cat_at(cell)
	if cat != null and cat.number == 1 and cat.kind != CatData.Kind.MYSTERY:
		var single_rect: Rect2i = Rect2i(cell, Vector2i.ONE)
		if view.state.can_place(single_rect):
			_play_sfx(&"blanket_place")
			var removed: Array[Blanket] = view.state.place(single_rect)
			var placed: Blanket = view.state.blanket_at(cell)
			if placed != null:
				blanket_placed.emit(placed, removed)
			HapticsScript.thud()


func _handle_obstacle_tap(cell: Vector2i) -> void:
	if view == null or view.state == null or view.state.level == null:
		return
	if view.state.level.cell(cell) != LevelData.CELL_OBSTACLE:
		return
	view.wiggle_obstacle(cell)
	var style: StringName = RoomTheme.obstacle_style_at(view.room_index, cell)
	_play_sfx(RoomTheme.obstacle_tap_sfx(style))


func _handle_drag_release(rect: Rect2i, st: int) -> void:
	if view == null or view.state == null:
		return
	if st == DragLogicScript.Status.BLOCKED:
		view.flash_invalid(rect)
		if _rect_has_obstacle(rect):
			view.bump_obstacles(rect)
			HapticsScript.invalid()
			_play_sfx(&"mrr")
		else:
			HapticsScript.invalid()
			_play_sfx(&"invalid")
		return
	if st == DragLogicScript.Status.NONE:
		return
	if not view.state.can_place(rect):
		return

	_play_sfx(&"blanket_place")
	var removed: Array[Blanket] = view.state.place(rect)
	var placed: Blanket = view.state.blanket_at(rect.position)
	if placed != null:
		blanket_placed.emit(placed, removed)
	HapticsScript.thud()


func _rect_has_obstacle(rect: Rect2i) -> bool:
	if view == null or view.state == null or view.state.level == null:
		return false
	if rect.size.x <= 0 or rect.size.y <= 0:
		return false
	var lvl: LevelData = view.state.level
	for y: int in range(rect.position.y, rect.position.y + rect.size.y):
		for x: int in range(rect.position.x, rect.position.x + rect.size.x):
			if lvl.cell(Vector2i(x, y)) == LevelData.CELL_OBSTACLE:
				return true
	return false


func _yawn_newly_covered_cats(r: Rect2i) -> void:
	if view == null or view.state == null:
		return
	for cat: CatData in view.state.cats_in(r):
		if _yawned_cats.has(cat.pos):
			continue
		_yawned_cats[cat.pos] = true
		var cv: CatView = view.cat_view_at(cat.pos)
		if cv != null:
			cv.yawn()


func _stop_long_press_tracking() -> void:
	_long_press_tracking = false
	_long_press_elapsed = 0.0
	set_process(false)


func _reset_drag_state() -> void:
	if _drag != null:
		_drag.cancel()
	_obstacle_tap_active = false
	_obstacle_tap_cell = Vector2i(-1, -1)
	_long_press_tracking = false
	_long_press_fired = false
	_suppress_tap = false
	_long_press_cell = Vector2i(-1, -1)
	_long_press_elapsed = 0.0
	set_process(false)
	_yawned_cats.clear()
	_last_status = DragLogicScript.Status.NONE
	_last_area = 0
	if view != null:
		view.preview_rect = Rect2i()
		view.preview_status = DragLogicScript.Status.NONE
	if _badge != null and is_instance_valid(_badge):
		_badge.hide_badge()


func _get_audio() -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null(^"/root/Audio")


func _play_sfx(id: StringName, pitch_step: int = -1) -> void:
	var audio: Node = _get_audio()
	if audio != null and audio.has_method("play_sfx"):
		if pitch_step >= 0:
			audio.call("play_sfx", id, pitch_step)
		else:
			audio.call("play_sfx", id)


func _to_view_local(input_local: Vector2) -> Vector2:
	if view == null:
		return input_local
	if is_inside_tree() and view.is_inside_tree():
		var global_pos: Vector2 = get_global_transform_with_canvas() * input_local
		return view.get_global_transform_with_canvas().affine_inverse() * global_pos
	var fallback_global: Vector2 = get_global_transform() * input_local
	return view.get_global_transform().affine_inverse() * fallback_global


func _accept_handled() -> void:
	if is_inside_tree():
		accept_event()
