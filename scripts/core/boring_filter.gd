class_name BoringFilter
extends RefCounted

## Static filter that rejects repetitive, trivial, or unbalanced generated levels.
## Uses LevelData.solution and LevelData.tier; uses Solver.candidates for
## auto-placed cat detection and Difficulty (LogicSolver) for the corner rule.

const ONE_CELL_RATIO: float = 0.08 # tier >= 6: 0.04; boards with < 30 playable cells: at most 1 one-cell blanket
const SAME_SIZE_RATIO: float = 1.0 / 3.0 # same (w,h) in the same orientation; 2 of a size are always fine
const THIN_STRIP_RATIO: float = 0.25 # rects with min side 1 and area >= 3; 2 are always fine; ignored with LONG cats
const CLUSTER_MAX: int = 4 # cats in any 3x3 window
const DOMINANT_RATIO: float = 0.25 # largest blanket area / playable cells (boards with >= 36 playable cells)
const AUTO_PLACED_RATIO: float = 0.2 # tier >= 3: cats with exactly one candidate rect at the start
const CORNER_RATIO: float = 0.6 # tier >= 3: share of non-trivial logic steps in the busiest quadrant (Day 7)

const _ONE_CELL_RATIO_TIER6: float = 0.04
const _ONE_CELL_HIGH_TIER: int = 6
const _SMALL_BOARD_CELLS: int = 30
const _DOMINANT_MIN_CELLS: int = 36
const _AUTO_PLACED_MIN_TIER: int = 3
const _CORNER_MIN_TIER: int = 3
const _EPS: float = 1e-9
const _ALWAYS_OK_COUNT: int = 2   # small boards: two blankets of one size / two strips never count as boring


static func reasons(level: LevelData, recent_signatures: PackedStringArray = PackedStringArray()) -> PackedStringArray:
	var codes: PackedStringArray = PackedStringArray()
	if level == null:
		return codes

	var playable: int = level.playable_cell_count()
	var rect_count: int = level.solution.size()
	var max_area: int = 0

	if rect_count > 0:
		var one_cell_count: int = 0
		var thin_count: int = 0
		var size_counts: Dictionary[Vector2i, int] = {}
		var max_same_size: int = 0

		for r: Rect2i in level.solution:
			var rw: int = r.size.x
			var rh: int = r.size.y
			var area: int = rw * rh
			if area == 1:
				one_cell_count += 1
			var min_side: int = mini(rw, rh)
			var max_side: int = maxi(rw, rh)
			var size_key: Vector2i = Vector2i(rw, rh)
			var next_count: int = int(size_counts.get(size_key, 0)) + 1
			size_counts[size_key] = next_count
			if next_count > max_same_size:
				max_same_size = next_count
			if min_side == 1 and area >= 3:
				thin_count += 1
			if area > max_area:
				max_area = area

		if playable < _SMALL_BOARD_CELLS:
			if one_cell_count > 1:
				codes.append("one_cell")
		else:
			var one_limit: float = _ONE_CELL_RATIO_TIER6 if level.tier >= _ONE_CELL_HIGH_TIER else ONE_CELL_RATIO
			if float(one_cell_count) / float(rect_count) > one_limit + _EPS:
				codes.append("one_cell")

		if max_same_size > _ALWAYS_OK_COUNT and float(max_same_size) / float(rect_count) > SAME_SIZE_RATIO + _EPS:
			codes.append("same_size")

		if not _has_long_cat(level) and thin_count > _ALWAYS_OK_COUNT and float(thin_count) / float(rect_count) > THIN_STRIP_RATIO + _EPS:
			codes.append("thin_strips")

	if _has_cluster(level):
		codes.append("cluster")

	if rect_count > 0 and playable >= _DOMINANT_MIN_CELLS:
		if float(max_area) / float(playable) > DOMINANT_RATIO + _EPS:
			codes.append("dominant")

	if level.tier >= _AUTO_PLACED_MIN_TIER and auto_placed_ratio(level) > AUTO_PLACED_RATIO + _EPS:
		codes.append("auto_placed")

	if level.tier >= _CORNER_MIN_TIER and not level.cats.is_empty():
		if Difficulty.corner_share(level) > CORNER_RATIO + _EPS:
			codes.append("corner")

	if not recent_signatures.is_empty():
		var sig: String = signature(level)
		if not sig.is_empty() and recent_signatures.has(sig):
			codes.append("duplicate")

	return codes


static func signature(level: LevelData) -> String:
	if level == null:
		return ""

	var areas: Array[int] = []
	if not level.solution.is_empty():
		for r: Rect2i in level.solution:
			areas.append(r.size.x * r.size.y)
	else:
		for cat: CatData in level.cats:
			if cat != null:
				areas.append(cat.number)

	areas.sort()
	var area_parts: PackedStringArray = PackedStringArray()
	for a: int in areas:
		area_parts.append(str(a))

	return "%dx%d|%d|%s" % [level.width, level.height, level.cats.size(), ",".join(area_parts)]


static func auto_placed_ratio(level: LevelData) -> float:
	if level == null or level.cats.is_empty():
		return 0.0

	var total: int = 0
	var forced: int = 0
	for cat: CatData in level.cats:
		if cat == null:
			continue
		total += 1
		if Solver.candidates(level, cat).size() == 1:
			forced += 1

	if total == 0:
		return 0.0
	return float(forced) / float(total)


static func _has_long_cat(level: LevelData) -> bool:
	for cat: CatData in level.cats:
		if cat != null and cat.kind == CatData.Kind.LONG:
			return true
	return false


static func _has_cluster(level: LevelData) -> bool:
	var w: int = level.width
	var h: int = level.height
	if w <= 0 or h <= 0 or level.cats.size() <= CLUSTER_MAX:
		return false

	var grid: PackedInt32Array = PackedInt32Array()
	grid.resize(w * h)
	grid.fill(0)
	for cat: CatData in level.cats:
		if cat != null and level.in_bounds(cat.pos):
			grid[cat.pos.y * w + cat.pos.x] += 1

	var max_wx: int = maxi(1, w - 2)
	var max_wy: int = maxi(1, h - 2)
	for wy: int in range(max_wy):
		var y_end: int = mini(h, wy + 3)
		for wx: int in range(max_wx):
			var x_end: int = mini(w, wx + 3)
			var count: int = 0
			for y: int in range(wy, y_end):
				var row_off: int = y * w
				for x: int in range(wx, x_end):
					count += grid[row_off + x]
			if count > CLUSTER_MAX:
				return true

	return false
