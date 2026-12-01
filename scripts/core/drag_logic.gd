class_name DragLogic
extends RefCounted

## Pure-logic state machine for touch-dragging a blanket rectangle on a BoardState.
## Tracks anchor/current grid cells, tap vs. drag detection, status evaluation,
## and area badge formatting without touching any SceneTree nodes.

enum Status { NONE, OK, CORRECT, MULTI_CAT, BLOCKED, NO_CAT }

var state: BoardState = null
var anchor: Vector2i = Vector2i.ZERO
var current: Vector2i = Vector2i.ZERO
var active: bool = false
var moved: bool = false


func _init(s: BoardState = null) -> void:
	state = s


func begin(cell: Vector2i) -> bool:
	if state == null or state.level == null or not state.level.is_playable(cell):
		active = false
		moved = false
		return false
	anchor = cell
	current = cell
	active = true
	moved = false
	return true


func update(cell: Vector2i) -> bool:
	if not active or state == null or state.level == null:
		return false
	if state.level.width <= 0 or state.level.height <= 0:
		return false

	var prev_rect: Rect2i = rect()
	var clamped: Vector2i = Vector2i(
		clampi(cell.x, 0, state.level.width - 1),
		clampi(cell.y, 0, state.level.height - 1)
	)
	current = clamped
	if current != anchor:
		moved = true
	return rect() != prev_rect


func rect() -> Rect2i:
	if not active:
		return Rect2i()
	var min_x: int = mini(anchor.x, current.x)
	var min_y: int = mini(anchor.y, current.y)
	var max_x: int = maxi(anchor.x, current.x)
	var max_y: int = maxi(anchor.y, current.y)
	return Rect2i(min_x, min_y, max_x - min_x + 1, max_y - min_y + 1)


func area() -> int:
	var r: Rect2i = rect()
	if r.size.x <= 0 or r.size.y <= 0:
		return 0
	return r.size.x * r.size.y


func status() -> Status:
	if not active or state == null:
		return Status.NONE

	var r: Rect2i = rect()
	if not state.can_place(r):
		return Status.BLOCKED

	var cats: Array[CatData] = state.cats_in(r)
	if cats.size() >= 2:
		return Status.MULTI_CAT
	if cats.is_empty():
		return Status.NO_CAT

	var cat: CatData = cats[0]
	if cat.kind == CatData.Kind.MYSTERY or area() == cat.number:
		return Status.CORRECT
	return Status.OK


func target_number() -> int:
	if not active or state == null:
		return 0
	var cats: Array[CatData] = state.cats_in(rect())
	if cats.size() != 1:
		return 0
	var cat: CatData = cats[0]
	if cat.kind == CatData.Kind.MYSTERY:
		return 0
	return cat.number


func badge_text() -> String:
	var current_area: int = area()
	var target: int = target_number()
	if target > 0:
		return "%d/%d" % [current_area, target]
	return "%d" % current_area


func is_tap() -> bool:
	return active and not moved


func cancel() -> void:
	active = false
	moved = false
