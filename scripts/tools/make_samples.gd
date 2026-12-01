extends SceneTree

## Generates res://levels/samples/sample_01.json .. sample_06.json.
## Tiles each board into mixed-shape rectangles (areas 2..9), places one cat per
## rectangle, and searches cat positions until Solver.count_solutions == 1.

const OUTPUT_DIR := "res://levels/samples/"
const MIN_AREA := 2
const MAX_AREA := 9
const MAX_TILING_ATTEMPTS := 400
const MAX_SEARCH_NODES := 4000
const MAX_CAT_RESTARTS := 25
const MAX_HILL_STEPS := 60


func _initialize() -> void:
	var specs: Array[Dictionary] = [
		{"id": "sample_01", "width": 5, "height": 5, "obstacles": 0, "tier": 1, "seed": 1001},
		{"id": "sample_02", "width": 6, "height": 6, "obstacles": 0, "tier": 2, "seed": 2002},
		{"id": "sample_03", "width": 6, "height": 6, "obstacles": 0, "tier": 2, "seed": 3003},
		{"id": "sample_04", "width": 6, "height": 7, "obstacles": 3, "tier": 2, "seed": 4004},
		{"id": "sample_05", "width": 7, "height": 7, "obstacles": 0, "tier": 3, "seed": 5005},
		{"id": "sample_06", "width": 7, "height": 7, "obstacles": 4, "tier": 3, "seed": 6006},
	]

	var abs_dir: String = ProjectSettings.globalize_path(OUTPUT_DIR)
	var mk_err: Error = DirAccess.make_dir_recursive_absolute(abs_dir)
	if mk_err != OK and mk_err != ERR_ALREADY_EXISTS:
		push_error("make_samples: failed to create output dir '%s' (err=%d)" % [OUTPUT_DIR, mk_err])
		quit(1)
		return

	var ok_all: bool = true
	for spec: Dictionary in specs:
		var t0: int = Time.get_ticks_msec()
		var level: LevelData = _generate_level(spec)
		var elapsed_ms: int = Time.get_ticks_msec() - t0
		if level == null:
			print("FAIL: could not generate %s" % str(spec["id"]))
			ok_all = false
			continue

		var out_path: String = "%s%s.json" % [OUTPUT_DIR, str(spec["id"])]
		if not _write_level_json(out_path, level):
			print("FAIL: could not write %s" % out_path)
			ok_all = false
			continue

		var t_solve: int = Time.get_ticks_msec()
		var sols: int = Solver.count_solutions(level, 2)
		var solve_ms: int = Time.get_ticks_msec() - t_solve
		var errs: PackedStringArray = level.validate()
		print(
			"GENERATED %s (%dx%d, obs=%d, cats=%d, sols=%d, errs=%d, gen=%dms, solve=%dms)"
			% [
				level.id,
				level.width,
				level.height,
				int(spec["obstacles"]),
				level.cats.size(),
				sols,
				errs.size(),
				elapsed_ms,
				solve_ms,
			]
		)
		if sols != 1 or not errs.is_empty():
			ok_all = false

	quit(0 if ok_all else 1)


func _generate_level(spec: Dictionary) -> LevelData:
	var id_str: String = str(spec["id"])
	var w: int = int(spec["width"])
	var h: int = int(spec["height"])
	var obs_count: int = int(spec["obstacles"])
	var tier: int = int(spec["tier"])

	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = int(spec["seed"])

	for _attempt: int in range(MAX_TILING_ATTEMPTS):
		var cells: PackedByteArray = _make_cells(w, h, obs_count, rng)
		if cells.is_empty():
			continue

		var rects: Array[Rect2i] = _tile_board(w, h, cells, rng)
		if rects.is_empty():
			continue
		if not _tiling_is_varied(rects, w, h):
			continue

		var level: LevelData = _find_unique_cats(id_str, w, h, tier, cells, rects, rng)
		if level != null:
			return level

	return null


func _make_cells(w: int, h: int, obs_count: int, rng: RandomNumberGenerator) -> PackedByteArray:
	var cells: PackedByteArray = PackedByteArray()
	cells.resize(w * h)
	cells.fill(LevelData.CELL_EMPTY)
	if obs_count <= 0:
		return cells

	var candidates: Array[Vector2i] = []
	for y: int in range(h):
		for x: int in range(w):
			candidates.append(Vector2i(x, y))

	for _try: int in range(60):
		cells.fill(LevelData.CELL_EMPTY)
		_shuffle_vec2i(candidates, rng)
		var placed: int = 0
		for p: Vector2i in candidates:
			if placed >= obs_count:
				break
			# Avoid adjacent obstacles for a cleaner, more open puzzle feel.
			var touches_obs: bool = false
			for dir: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var np: Vector2i = p + dir
				if np.x >= 0 and np.y >= 0 and np.x < w and np.y < h:
					if cells[np.y * w + np.x] == LevelData.CELL_OBSTACLE:
						touches_obs = true
						break
			if touches_obs:
				continue
			cells[p.y * w + p.x] = LevelData.CELL_OBSTACLE
			placed += 1

		if placed == obs_count and not _has_isolated_playable(w, h, cells):
			return cells

	return PackedByteArray()


func _has_isolated_playable(w: int, h: int, cells: PackedByteArray) -> bool:
	for y: int in range(h):
		for x: int in range(w):
			if cells[y * w + x] != LevelData.CELL_EMPTY:
				continue
			var neighbors: int = 0
			for dir: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var nx: int = x + dir.x
				var ny: int = y + dir.y
				if nx >= 0 and ny >= 0 and nx < w and ny < h:
					if cells[ny * w + nx] == LevelData.CELL_EMPTY:
						neighbors += 1
			if neighbors == 0:
				return true
	return false


func _tile_board(w: int, h: int, cells: PackedByteArray, rng: RandomNumberGenerator) -> Array[Rect2i]:
	var used: PackedByteArray = PackedByteArray()
	used.resize(w * h)
	for i: int in range(w * h):
		used[i] = 0 if cells[i] == LevelData.CELL_EMPTY else 1

	var rects: Array[Rect2i] = []
	var nodes_left: Array[int] = [MAX_SEARCH_NODES]
	if _tile_recurse(w, h, used, rects, rng, nodes_left):
		return rects
	return []


func _tile_recurse(
	w: int,
	h: int,
	used: PackedByteArray,
	rects: Array[Rect2i],
	rng: RandomNumberGenerator,
	nodes_left: Array[int]
) -> bool:
	if nodes_left[0] <= 0:
		return false
	nodes_left[0] -= 1

	var first_idx: int = -1
	for i: int in range(w * h):
		if used[i] == 0:
			first_idx = i
			break
	if first_idx == -1:
		return true

	@warning_ignore("integer_division")
	var sy: int = first_idx / w
	var sx: int = first_idx % w

	var options: Array[Rect2i] = []
	var max_rw: int = w - sx
	var max_rh: int = h - sy
	for rh: int in range(1, max_rh + 1):
		for rw: int in range(1, max_rw + 1):
			var area: int = rw * rh
			if area < MIN_AREA or area > MAX_AREA:
				continue
			if _rect_free(w, used, sx, sy, rw, rh):
				options.append(Rect2i(sx, sy, rw, rh))

	if options.is_empty():
		return false

	var scores: Dictionary[Rect2i, float] = {}
	for opt: Rect2i in options:
		scores[opt] = _rect_preference(opt, rng)
	options.sort_custom(func(a: Rect2i, b: Rect2i) -> bool:
		return scores[a] > scores[b]
	)

	for r: Rect2i in options:
		_mark_rect(w, used, r, 1)
		rects.append(r)
		if _tile_recurse(w, h, used, rects, rng, nodes_left):
			return true
		rects.pop_back()
		_mark_rect(w, used, r, 0)

	return false


func _rect_preference(r: Rect2i, rng: RandomNumberGenerator) -> float:
	var area: int = r.size.x * r.size.y
	var base: float = 0.0
	if area >= 3 and area <= 6:
		base += 1.0
	elif area >= 7 and area <= 9:
		base += 0.6
	if r.size.x >= 2 and r.size.y >= 2:
		base += 0.5
	return base + rng.randf() * 2.2


func _rect_free(w: int, used: PackedByteArray, sx: int, sy: int, rw: int, rh: int) -> bool:
	for y: int in range(sy, sy + rh):
		var row_offset: int = y * w
		for x: int in range(sx, sx + rw):
			if used[row_offset + x] != 0:
				return false
	return true


func _mark_rect(w: int, used: PackedByteArray, r: Rect2i, val: int) -> void:
	for y: int in range(r.position.y, r.position.y + r.size.y):
		var row_offset: int = y * w
		for x: int in range(r.position.x, r.position.x + r.size.x):
			used[row_offset + x] = val


func _tiling_is_varied(rects: Array[Rect2i], w: int, h: int) -> bool:
	var area_counts: Dictionary[int, int] = {}
	var distinct_shapes: Dictionary[Vector2i, bool] = {}
	var box_count: int = 0
	var strip_count: int = 0
	var max_area_seen: int = 0

	for r: Rect2i in rects:
		var area: int = r.size.x * r.size.y
		if area < MIN_AREA or area > MAX_AREA:
			return false
		area_counts[area] = int(area_counts.get(area, 0)) + 1
		if area > max_area_seen:
			max_area_seen = area
		distinct_shapes[r.size] = true
		if r.size.x >= 2 and r.size.y >= 2:
			box_count += 1
		else:
			strip_count += 1

	var board_cells: int = w * h
	var max_area2: int = 2 if board_cells <= 36 else 3
	if int(area_counts.get(2, 0)) > max_area2:
		return false
	for count: int in area_counts.values():
		if count > 4:
			return false
	var min_distinct_areas: int = 3 if board_cells <= 25 else 4
	var min_boxes: int = 2 if board_cells <= 25 else 3
	var need_big: bool = board_cells >= 42
	if need_big and max_area_seen < 7:
		return false
	return (
		area_counts.size() >= min_distinct_areas
		and distinct_shapes.size() >= 5
		and box_count >= min_boxes
		and strip_count >= 2
	)


func _find_unique_cats(
	id_str: String,
	w: int,
	h: int,
	tier: int,
	cells: PackedByteArray,
	rects: Array[Rect2i],
	rng: RandomNumberGenerator
) -> LevelData:
	var level: LevelData = LevelData.new()
	level.id = id_str
	level.width = w
	level.height = h
	level.tier = tier
	level.cells = cells.duplicate()
	level.solution = rects.duplicate()

	for r: Rect2i in rects:
		var cat: CatData = CatData.new()
		cat.number = r.size.x * r.size.y
		cat.pos = r.position
		level.cats.append(cat)

	for _restart: int in range(MAX_CAT_RESTARTS):
		for i: int in range(rects.size()):
			var r: Rect2i = rects[i]
			level.cats[i].pos = Vector2i(
				r.position.x + rng.randi_range(0, r.size.x - 1),
				r.position.y + rng.randi_range(0, r.size.y - 1)
			)

		var current_sols: int = Solver.count_solutions(level, 16)
		if current_sols == 1:
			return level

		for _step: int in range(MAX_HILL_STEPS):
			var improved: bool = false
			var order: Array[int] = []
			for i: int in range(rects.size()):
				order.append(i)
			_shuffle_ints(order, rng)

			var best_cat_idx: int = -1
			var best_pos: Vector2i = Vector2i.ZERO
			var best_sols: int = current_sols

			for cat_idx: int in order:
				var r: Rect2i = rects[cat_idx]
				var orig_pos: Vector2i = level.cats[cat_idx].pos
				for ry: int in range(r.position.y, r.position.y + r.size.y):
					for rx: int in range(r.position.x, r.position.x + r.size.x):
						var candidate_pos: Vector2i = Vector2i(rx, ry)
						if candidate_pos == orig_pos:
							continue
						level.cats[cat_idx].pos = candidate_pos
						var sols: int = Solver.count_solutions(level, best_sols)
						if sols == 1:
							return level
						if sols > 1 and sols < best_sols:
							best_sols = sols
							best_cat_idx = cat_idx
							best_pos = candidate_pos
							improved = true
				level.cats[cat_idx].pos = orig_pos

			if improved and best_cat_idx >= 0:
				level.cats[best_cat_idx].pos = best_pos
				current_sols = best_sols
			else:
				# Random kick on 2 cats to escape a plateau.
				for _kick: int in range(2):
					var k_idx: int = rng.randi_range(0, rects.size() - 1)
					var kr: Rect2i = rects[k_idx]
					level.cats[k_idx].pos = Vector2i(
						kr.position.x + rng.randi_range(0, kr.size.x - 1),
						kr.position.y + rng.randi_range(0, kr.size.y - 1)
					)
				current_sols = Solver.count_solutions(level, 16)
				if current_sols == 1:
					return level

	return null


func _write_level_json(path: String, level: LevelData) -> bool:
	var rows_lines: PackedStringArray = PackedStringArray()
	for y: int in range(level.height):
		var chars: PackedStringArray = PackedStringArray()
		for x: int in range(level.width):
			match level.cell(Vector2i(x, y)):
				LevelData.CELL_EMPTY:
					chars.append(".")
				LevelData.CELL_OBSTACLE:
					chars.append("#")
				_:
					chars.append("_")
		rows_lines.append("\t\t\"%s\"" % "".join(chars))

	var cat_lines: PackedStringArray = PackedStringArray()
	for cat: CatData in level.cats:
		cat_lines.append("\t\t{\"x\": %d, \"y\": %d, \"n\": %d}" % [cat.pos.x, cat.pos.y, cat.number])

	var sol_lines: PackedStringArray = PackedStringArray()
	for r: Rect2i in level.solution:
		sol_lines.append(
			"\t\t{\"x\": %d, \"y\": %d, \"w\": %d, \"h\": %d}"
			% [r.position.x, r.position.y, r.size.x, r.size.y]
		)

	var content: String = (
		"{\n"
		+ "\t\"id\": \"%s\",\n" % level.id
		+ "\t\"width\": %d,\n" % level.width
		+ "\t\"height\": %d,\n" % level.height
		+ "\t\"tier\": %d,\n" % level.tier
		+ "\t\"rows\": [\n"
		+ ",\n".join(rows_lines)
		+ "\n\t],\n"
		+ "\t\"cats\": [\n"
		+ ",\n".join(cat_lines)
		+ "\n\t],\n"
		+ "\t\"solution\": [\n"
		+ ",\n".join(sol_lines)
		+ "\n\t]\n"
		+ "}\n"
	)

	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		push_error("make_samples: cannot open '%s' for writing" % path)
		return false
	file.store_string(content)
	file.close()
	return true


func _shuffle_vec2i(arr: Array[Vector2i], rng: RandomNumberGenerator) -> void:
	for i: int in range(arr.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var tmp: Vector2i = arr[i]
		arr[i] = arr[j]
		arr[j] = tmp


func _shuffle_ints(arr: Array[int], rng: RandomNumberGenerator) -> void:
	for i: int in range(arr.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var tmp: int = arr[i]
		arr[i] = arr[j]
		arr[j] = tmp
