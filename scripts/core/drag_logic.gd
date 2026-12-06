class_name DragLogic
extends RefCounted

## Pure-logic state machine for touch-dragging a blanket rectangle on a BoardState.
## Tracks anchor/current grid cells, tap vs. drag detection, status evaluation,
## and area badge formatting without touching any SceneTree nodes.

const KindRulesScript = preload("res://scripts/core/kind_rules.gd")

enum Status { NONE, OK, CORRECT, MULTI_CAT, BLOCKED, NO_CAT }

var state: BoardState = null
var anchor: Vector2i = Vector2i.ZERO
var current: Vector2i = Vector2i.ZERO
var active: bool = false
var moved: bool = false
## Day 24 (design 4.5a): When true and a drag starts on a numbered cat, snaps the preview
## magnetically to the closest legal rectangle matching that cat's number & shape rule.
## Off by default on standalone DragLogic so existing raw-drag contracts stay unchanged.
var smart_drag: bool = false
## True while rect() is currently snapped by Smart Drag.
var snapped: bool = false

var _smart_cat: CatData = null
var _smart_candidates: Array[Rect2i] = []
var _snapped_rect: Rect2i = Rect2i()
var _last_pointer_bias: Vector2 = Vector2.ZERO


func _init(s: BoardState = null) -> void:
	state = s


func begin(cell: Vector2i) -> bool:
	if state == null or state.level == null or not state.level.is_playable(cell):
		active = false
		moved = false
		_clear_smart()
		return false
	anchor = cell
	current = cell
	active = true
	moved = false
	_clear_smart()
	if smart_drag:
		_prepare_smart_candidates(cell)
	return true


func update(cell: Vector2i) -> bool:
	return update_with_bias(cell, Vector2.ZERO)


## Updates current cell with optional sub-cell drag direction bias (used by Smart Drag to break ties).
func update_with_bias(cell: Vector2i, pointer_bias: Vector2) -> bool:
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
	_last_pointer_bias = pointer_bias
	if current != anchor:
		moved = true
	_recompute_smart_snap()
	return rect() != prev_rect


func raw_rect() -> Rect2i:
	if not active:
		return Rect2i()
	var min_x: int = mini(anchor.x, current.x)
	var min_y: int = mini(anchor.y, current.y)
	var max_x: int = maxi(anchor.x, current.x)
	var max_y: int = maxi(anchor.y, current.y)
	return Rect2i(min_x, min_y, max_x - min_x + 1, max_y - min_y + 1)


func rect() -> Rect2i:
	if not active:
		return Rect2i()
	if snapped and _snapped_rect.size.x > 0 and _snapped_rect.size.y > 0:
		return _snapped_rect
	return raw_rect()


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
	_clear_smart()


func _clear_smart() -> void:
	snapped = false
	_smart_cat = null
	_smart_candidates.clear()
	_snapped_rect = Rect2i()
	_last_pointer_bias = Vector2.ZERO


## Builds all valid area+shape candidates for the cat at anchor (never reads level.solution).
func _prepare_smart_candidates(cell: Vector2i) -> void:
	if state == null or state.level == null:
		return
	var cat: CatData = state.level.cat_at(cell)
	if cat == null or cat.kind == CatData.Kind.MYSTERY or cat.kind == CatData.Kind.SLEEPY or cat.number <= 1:
		return
	_smart_cat = cat
	var lvl: LevelData = state.level
	var n: int = cat.number
	for h: int in range(1, n + 1):
		if n % h != 0:
			continue
		var w: int = n / h
		if w > lvl.width or h > lvl.height:
			continue
		var min_x: int = maxi(0, cell.x - w + 1)
		var max_x: int = mini(cell.x, lvl.width - w)
		var min_y: int = maxi(0, cell.y - h + 1)
		var max_y: int = mini(cell.y, lvl.height - h)
		for y: int in range(min_y, max_y + 1):
			for x: int in range(min_x, max_x + 1):
				var r: Rect2i = Rect2i(x, y, w, h)
				if not KindRulesScript.shape_ok(cat, r):
					continue
				if not state.can_place(r):
					continue
				if state.cats_in(r).size() != 1:
					continue
				_smart_candidates.append(r)


func _recompute_smart_snap() -> void:
	snapped = false
	_snapped_rect = Rect2i()
	if not smart_drag or _smart_cat == null or _smart_candidates.is_empty() or not moved:
		return
	if current == anchor:
		return

	var raw: Rect2i = raw_rect()
	var drag_dx: int = current.x - anchor.x
	var drag_dy: int = current.y - anchor.y
	var best_score: float = INF
	var best_rect: Rect2i = Rect2i()

	for cand: Rect2i in _smart_candidates:
		var edge_dist: int = (
			absi(cand.position.x - raw.position.x)
			+ absi(cand.position.y - raw.position.y)
			+ absi(cand.end.x - raw.end.x)
			+ absi(cand.end.y - raw.end.y)
		)
		var covers_cur: bool = cand.has_point(current)
		if edge_dist > 3 and not covers_cur:
			continue
		# Prefer rectangles anchored cleanly in the direction the finger moved.
		var score: float = float(edge_dist)
		if not covers_cur:
			score += 1.25
		if drag_dx > 0 and cand.end.x <= anchor.x + 1:
			score += 2.0
		elif drag_dx < 0 and cand.position.x >= anchor.x:
			score += 2.0
		if drag_dy > 0 and cand.end.y <= anchor.y + 1:
			score += 2.0
		elif drag_dy < 0 and cand.position.y >= anchor.y:
			score += 2.0
		# Prefer rectangles whose center aligns closely with the finger's center-of-drag.
		var raw_center: Vector2 = Vector2(raw.position) + Vector2(raw.size) * 0.5 + _last_pointer_bias * 0.25
		var cand_center: Vector2 = Vector2(cand.position) + Vector2(cand.size) * 0.5
		score += cand_center.distance_to(raw_center) * 0.35
		# Slight bonus for starting directly on anchor's edge (natural corner-out drag feel).
		if (drag_dx >= 0 and cand.position.x == anchor.x) or (drag_dx < 0 and cand.end.x - 1 == anchor.x):
			score -= 0.12
		if (drag_dy >= 0 and cand.position.y == anchor.y) or (drag_dy < 0 and cand.end.y - 1 == anchor.y):
			score -= 0.12

		if score < best_score:
			best_score = score
			best_rect = cand

	if best_rect.size.x > 0 and best_score <= 4.25:
		snapped = true
		_snapped_rect = best_rect
