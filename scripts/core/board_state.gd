class_name BoardState
extends RefCounted

signal changed

const COLOR_COUNT: int = 6

var level: LevelData = null
var blankets: Array[Blanket] = []


func _init(lvl: LevelData = null) -> void:
	level = lvl
	blankets = []
	_add_level_fixed_blankets()


func can_place(r: Rect2i) -> bool:
	if level == null:
		return false
	if r.size.x <= 0 or r.size.y <= 0:
		return false
	for y: int in range(r.position.y, r.position.y + r.size.y):
		for x: int in range(r.position.x, r.position.x + r.size.x):
			if not level.is_playable(Vector2i(x, y)):
				return false
	for b: Blanket in blankets:
		if b.fixed and b.overlaps(r):
			return false
	return true


func place(r: Rect2i) -> Array[Blanket]:
	var removed: Array[Blanket] = []
	if not can_place(r):
		return removed

	var kept: Array[Blanket] = []
	for b: Blanket in blankets:
		if b.overlaps(r):
			removed.append(b)
		else:
			kept.append(b)
	blankets = kept

	var color_idx: int = _choose_color(r, removed)
	blankets.append(Blanket.new(r, color_idx, false))
	changed.emit()
	return removed


func remove(b: Blanket) -> void:
	if b == null or b.fixed:
		return
	var idx: int = blankets.find(b)
	if idx == -1:
		return
	blankets.remove_at(idx)
	changed.emit()


func blanket_at(p: Vector2i) -> Blanket:
	for b: Blanket in blankets:
		if b.contains(p):
			return b
	return null


func cats_in(r: Rect2i) -> Array[CatData]:
	var result: Array[CatData] = []
	if level == null or r.size.x <= 0 or r.size.y <= 0:
		return result
	for cat: CatData in level.cats:
		if cat != null and r.has_point(cat.pos):
			result.append(cat)
	return result


func covered_count() -> int:
	var covered: Dictionary[Vector2i, bool] = {}
	for b: Blanket in blankets:
		for c: Vector2i in b.cells():
			covered[c] = true
	return covered.size()


func clear() -> void:
	var kept: Array[Blanket] = []
	for b: Blanket in blankets:
		if b.fixed:
			kept.append(b)
	blankets = kept
	_add_level_fixed_blankets()
	changed.emit()


func add_blankets(list: Array[Blanket]) -> void:
	if list.is_empty():
		return
	var added: bool = false
	for b: Blanket in list:
		if b != null and not blankets.has(b):
			blankets.append(b)
			added = true
	if added:
		changed.emit()


func remove_blankets(list: Array[Blanket]) -> void:
	if list.is_empty():
		return
	var removed_any: bool = false
	for b: Blanket in list:
		if b == null:
			continue
		var idx: int = blankets.find(b)
		if idx != -1:
			blankets.remove_at(idx)
			removed_any = true
	if removed_any:
		changed.emit()


func to_dict() -> Dictionary:
	var list: Array[Dictionary] = []
	for b: Blanket in blankets:
		var entry: Dictionary = {
			"x": b.rect.position.x,
			"y": b.rect.position.y,
			"w": b.rect.size.x,
			"h": b.rect.size.y,
			"c": b.color_index,
		}
		if b.fixed:
			entry["f"] = true
		list.append(entry)
	return {"blankets": list}


func load_dict(d: Dictionary) -> void:
	var kept_fixed: Array[Blanket] = []
	if level != null and not level.fixed.is_empty():
		for b: Blanket in blankets:
			if b != null and b.fixed and level.fixed.has(b.rect):
				kept_fixed.append(b)
	blankets = kept_fixed
	_add_level_fixed_blankets()
	if d.has("blankets") and d["blankets"] is Array:
		var raw_list: Array = d["blankets"] as Array
		for item: Variant in raw_list:
			if not (item is Dictionary):
				continue
			var entry: Dictionary = item as Dictionary
			var rect: Rect2i = Rect2i(
				int(entry.get("x", 0)),
				int(entry.get("y", 0)),
				int(entry.get("w", 0)),
				int(entry.get("h", 0))
			)
			if rect.size.x <= 0 or rect.size.y <= 0:
				continue
			if level != null and not _rect_all_playable(rect):
				continue
			var overlaps_existing: bool = false
			for existing: Blanket in blankets:
				if existing.overlaps(rect):
					overlaps_existing = true
					break
			if overlaps_existing:
				continue
			var color_idx: int = posmod(int(entry.get("c", 0)), COLOR_COUNT)
			var is_fixed: bool = bool(entry.get("f", false))
			blankets.append(Blanket.new(rect, color_idx, is_fixed))
	changed.emit()


func _add_level_fixed_blankets() -> void:
	if level == null or level.fixed.is_empty():
		return
	var empty_removed: Array[Blanket] = []
	for r: Rect2i in level.fixed:
		if r.size.x <= 0 or r.size.y <= 0:
			continue
		if not _rect_all_playable(r):
			continue
		var overlaps_existing: bool = false
		for existing: Blanket in blankets:
			if existing.overlaps(r):
				overlaps_existing = true
				break
		if overlaps_existing:
			continue
		var color_idx: int = _choose_color(r, empty_removed)
		blankets.append(Blanket.new(r, color_idx, true))


func _rect_all_playable(r: Rect2i) -> bool:
	for y: int in range(r.position.y, r.position.y + r.size.y):
		for x: int in range(r.position.x, r.position.x + r.size.x):
			if not level.is_playable(Vector2i(x, y)):
				return false
	return true


func _choose_color(r: Rect2i, removed: Array[Blanket]) -> int:
	var neighbor_counts: Array[int] = []
	neighbor_counts.resize(COLOR_COUNT)
	neighbor_counts.fill(0)

	var probe: Blanket = Blanket.new(r)
	for b: Blanket in blankets:
		if probe.touches_edge(b.rect):
			var c: int = posmod(b.color_index, COLOR_COUNT)
			neighbor_counts[c] += 1

	var avoid_colors: Dictionary[int, bool] = {}
	if removed.size() == 1:
		avoid_colors[posmod(removed[0].color_index, COLOR_COUNT)] = true
	else:
		for b: Blanket in removed:
			if b.rect == r:
				avoid_colors[posmod(b.color_index, COLOR_COUNT)] = true

	for c: int in range(COLOR_COUNT):
		if neighbor_counts[c] == 0 and not avoid_colors.has(c):
			return c

	for c: int in range(COLOR_COUNT):
		if neighbor_counts[c] == 0:
			return c

	var best_color: int = 0
	var best_count: int = neighbor_counts[0]
	for c: int in range(1, COLOR_COUNT):
		if neighbor_counts[c] < best_count:
			best_count = neighbor_counts[c]
			best_color = c
	return best_color
