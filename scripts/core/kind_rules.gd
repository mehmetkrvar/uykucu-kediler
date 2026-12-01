class_name KindRules
extends RefCounted

## Shared static rules for all 12 cat kinds.
## Used by both RuleChecker (in-game verdicts/moods) and Solver (exact-cover
## candidate filtering and pruning) so player rules and puzzle rules match.


static func area_ok(cat: CatData, r: Rect2i) -> bool:
	if cat == null:
		return false
	if cat.kind == CatData.Kind.SLEEPY:
		return true
	if r.size.x <= 0 or r.size.y <= 0:
		return false
	var area: int = r.size.x * r.size.y
	if cat.kind == CatData.Kind.MYSTERY:
		return area >= 1
	return area == cat.number


static func shape_ok(cat: CatData, r: Rect2i) -> bool:
	if cat == null:
		return false
	if cat.kind == CatData.Kind.BOX:
		return r.size.x > 0 and r.size.y > 0 and r.size.x == r.size.y
	if cat.kind == CatData.Kind.LONG:
		return r.size.x > 0 and r.size.y > 0 and (r.size.x == 1 or r.size.y == 1)
	return true


static func unary_ok(level: LevelData, cat: CatData, r: Rect2i) -> bool:
	if cat == null:
		return false
	if not area_ok(cat, r):
		return false
	if not shape_ok(cat, r):
		return false
	if cat.kind == CatData.Kind.WINDOW:
		return touches_window(level, r)
	return true


static func touches_window(level: LevelData, r: Rect2i) -> bool:
	if level == null or level.width <= 0 or level.height <= 0:
		return false
	if r.size.x <= 0 or r.size.y <= 0:
		return false
	var x1: int = r.position.x
	var y1: int = r.position.y
	var x2: int = x1 + r.size.x
	var y2: int = y1 + r.size.y
	if x1 < 0 or y1 < 0 or x2 > level.width or y2 > level.height:
		return false
	if x1 == 0 or y1 == 0 or x2 == level.width or y2 == level.height:
		return true
	for x: int in range(x1, x2):
		if level.cell(Vector2i(x, y1 - 1)) == LevelData.CELL_VOID:
			return true
		if level.cell(Vector2i(x, y2)) == LevelData.CELL_VOID:
			return true
	for y: int in range(y1, y2):
		if level.cell(Vector2i(x1 - 1, y)) == LevelData.CELL_VOID:
			return true
		if level.cell(Vector2i(x2, y)) == LevelData.CELL_VOID:
			return true
	return false


static func mirror_rect(level: LevelData, r: Rect2i) -> Rect2i:
	if level == null:
		return Rect2i()
	return Rect2i(level.width - r.position.x - r.size.x, r.position.y, r.size.x, r.size.y)


static func partner(level: LevelData, cat: CatData) -> CatData:
	if level == null or cat == null or cat.group <= 0:
		return null
	var target_kind: CatData.Kind = CatData.Kind.NORMAL
	match cat.kind:
		CatData.Kind.TWIN:
			target_kind = CatData.Kind.TWIN
		CatData.Kind.MIRROR:
			target_kind = CatData.Kind.MIRROR
		CatData.Kind.KITTEN:
			target_kind = CatData.Kind.MOTHER
		CatData.Kind.MOTHER:
			target_kind = CatData.Kind.KITTEN
		_:
			return null
	for other: CatData in level.cats:
		if other == null or other == cat:
			continue
		if other.kind == target_kind and other.group == cat.group:
			return other
	return null


static func pair_ok(level: LevelData, cat: CatData, r: Rect2i, other: CatData, other_r: Rect2i) -> bool:
	if cat == null:
		return false
	match cat.kind:
		CatData.Kind.TWIN:
			if other == null or r.size.x <= 0 or r.size.y <= 0 or other_r.size.x <= 0 or other_r.size.y <= 0:
				return false
			return r.size == other_r.size
		CatData.Kind.MIRROR:
			if level == null or other == null or r.size.x <= 0 or r.size.y <= 0 or other_r.size.x <= 0 or other_r.size.y <= 0:
				return false
			return other_r == mirror_rect(level, r)
		CatData.Kind.KITTEN, CatData.Kind.MOTHER:
			if other == null:
				return false
			return _rects_touch_edge(r, other_r)
		_:
			return true


static func neighbours_ok(cat: CatData, touching: int, complete: bool) -> bool:
	if cat == null:
		return false
	if cat.kind == CatData.Kind.GRUMPY:
		return touching <= 2
	if cat.kind == CatData.Kind.SOCIAL:
		if not complete:
			return true
		return touching >= 3
	return true


static func _rects_touch_edge(a: Rect2i, b: Rect2i) -> bool:
	if a.size.x <= 0 or a.size.y <= 0 or b.size.x <= 0 or b.size.y <= 0:
		return false
	var ax1: int = a.position.x
	var ay1: int = a.position.y
	var ax2: int = ax1 + a.size.x
	var ay2: int = ay1 + a.size.y
	var bx1: int = b.position.x
	var by1: int = b.position.y
	var bx2: int = bx1 + b.size.x
	var by2: int = by1 + b.size.y
	var shares_vertical_edge: bool = (ax2 == bx1 or bx2 == ax1) and (ay1 < by2 and by1 < ay2)
	var shares_horizontal_edge: bool = (ay2 == by1 or by2 == ay1) and (ax1 < bx2 and bx1 < ax2)
	return shares_vertical_edge or shares_horizontal_edge
