class_name LevelData
extends RefCounted

const CELL_EMPTY: int = 0
const CELL_OBSTACLE: int = 1
const CELL_VOID: int = 2

var id: String = ""
var width: int = 0
var height: int = 0
var tier: int = 1
var cells: PackedByteArray = PackedByteArray()
var cats: Array[CatData] = []
var solution: Array[Rect2i] = []

var _parse_errors: PackedStringArray = PackedStringArray()


static func from_dict(d: Dictionary) -> LevelData:
	var level: LevelData = new()
	level.id = str(d.get("id", ""))
	level.width = int(d.get("width", 0))
	level.height = int(d.get("height", 0))
	level.tier = int(d.get("tier", 1))

	if d.has("rows") and d["rows"] is Array:
		var raw_rows: Array = d["rows"] as Array
		if raw_rows.size() != level.height:
			level._parse_errors.append(
				"Row count (%d) does not match height (%d)" % [raw_rows.size(), level.height]
			)
		var parsed_cells: PackedByteArray = PackedByteArray()
		for row_idx: int in range(raw_rows.size()):
			var row_str: String = str(raw_rows[row_idx])
			if row_str.length() != level.width:
				level._parse_errors.append(
					"Row %d length (%d) does not match width (%d)" % [row_idx, row_str.length(), level.width]
				)
			for col_idx: int in range(row_str.length()):
				var ch: String = row_str.substr(col_idx, 1)
				match ch:
					".":
						parsed_cells.append(CELL_EMPTY)
					"#":
						parsed_cells.append(CELL_OBSTACLE)
					"_":
						parsed_cells.append(CELL_VOID)
					_:
						level._parse_errors.append(
							"Unknown cell character '%s' at (%d, %d)" % [ch, col_idx, row_idx]
						)
						parsed_cells.append(CELL_VOID)
		level.cells = parsed_cells
	elif d.has("cells") and d["cells"] is PackedByteArray:
		level.cells = (d["cells"] as PackedByteArray).duplicate()
	elif d.has("cells") and d["cells"] is Array:
		var raw_cells: Array = d["cells"] as Array
		var parsed_cells: PackedByteArray = PackedByteArray()
		parsed_cells.resize(raw_cells.size())
		for i: int in range(raw_cells.size()):
			parsed_cells[i] = int(raw_cells[i])
		level.cells = parsed_cells

	if d.has("cats") and d["cats"] is Array:
		var raw_cats: Array = d["cats"] as Array
		for item: Variant in raw_cats:
			if item is Dictionary:
				level.cats.append(CatData.from_dict(item as Dictionary))

	if d.has("solution") and d["solution"] is Array:
		var raw_solution: Array = d["solution"] as Array
		for item: Variant in raw_solution:
			if item is Dictionary:
				var sd: Dictionary = item as Dictionary
				var rect: Rect2i = Rect2i(
					int(sd.get("x", 0)),
					int(sd.get("y", 0)),
					int(sd.get("w", 0)),
					int(sd.get("h", 0))
				)
				level.solution.append(rect)

	return level


static func from_json_string(s: String) -> LevelData:
	var json: JSON = JSON.new()
	var err: Error = json.parse(s)
	if err != OK:
		push_error(
			"LevelData.from_json_string: JSON parse error at line %d: %s"
			% [json.get_error_line(), json.get_error_message()]
		)
		return null
	if not (json.data is Dictionary):
		push_error("LevelData.from_json_string: expected top-level JSON object")
		return null
	return from_dict(json.data as Dictionary)


static func load_file(path: String) -> LevelData:
	if not FileAccess.file_exists(path):
		push_error("LevelData.load_file: file does not exist: %s" % path)
		return null
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		push_error(
			"LevelData.load_file: failed to open '%s' (err=%d)"
			% [path, FileAccess.get_open_error()]
		)
		return null
	var content: String = file.get_as_text()
	file.close()
	return from_json_string(content)


func to_dict() -> Dictionary:
	var rows: Array[String] = []
	for y: int in range(height):
		var chars: PackedStringArray = PackedStringArray()
		for x: int in range(width):
			match cell(Vector2i(x, y)):
				CELL_EMPTY:
					chars.append(".")
				CELL_OBSTACLE:
					chars.append("#")
				_:
					chars.append("_")
		rows.append("".join(chars))

	var cats_arr: Array[Dictionary] = []
	for cat: CatData in cats:
		cats_arr.append(cat.to_dict())

	var sol_arr: Array[Dictionary] = []
	for rect: Rect2i in solution:
		sol_arr.append({
			"x": rect.position.x,
			"y": rect.position.y,
			"w": rect.size.x,
			"h": rect.size.y,
		})

	return {
		"id": id,
		"width": width,
		"height": height,
		"tier": tier,
		"rows": rows,
		"cats": cats_arr,
		"solution": sol_arr,
	}


func in_bounds(p: Vector2i) -> bool:
	return p.x >= 0 and p.y >= 0 and p.x < width and p.y < height


func cell(p: Vector2i) -> int:
	if not in_bounds(p):
		return CELL_VOID
	var idx: int = p.y * width + p.x
	if idx < 0 or idx >= cells.size():
		return CELL_VOID
	return cells[idx]


func is_playable(p: Vector2i) -> bool:
	return in_bounds(p) and cell(p) == CELL_EMPTY


func playable_cell_count() -> int:
	if width <= 0 or height <= 0:
		return 0
	var count: int = 0
	for y: int in range(height):
		for x: int in range(width):
			if cell(Vector2i(x, y)) == CELL_EMPTY:
				count += 1
	return count


func cat_at(p: Vector2i) -> CatData:
	for cat: CatData in cats:
		if cat != null and cat.pos == p:
			return cat
	return null


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()

	for parse_err: String in _parse_errors:
		errors.append(parse_err)

	if width <= 0 or height <= 0:
		errors.append("Invalid dimensions: %dx%d (must be positive)" % [width, height])
	elif cells.size() != width * height:
		errors.append(
			"cells size (%d) does not match width*height (%d)" % [cells.size(), width * height]
		)

	for i: int in range(cells.size()):
		var value: int = cells[i]
		if value != CELL_EMPTY and value != CELL_OBSTACLE and value != CELL_VOID:
			errors.append("Invalid cell value %d at index %d" % [value, i])

	var seen_cat_positions: Dictionary[Vector2i, int] = {}
	var number_sum: int = 0
	for i: int in range(cats.size()):
		var cat: CatData = cats[i]
		if cat == null:
			errors.append("Cat at index %d is null" % i)
			continue
		if not is_playable(cat.pos):
			errors.append(
				"Cat %d at (%d, %d) is not on a playable cell" % [i, cat.pos.x, cat.pos.y]
			)
		if seen_cat_positions.has(cat.pos):
			errors.append("Multiple cats on cell (%d, %d)" % [cat.pos.x, cat.pos.y])
		else:
			seen_cat_positions[cat.pos] = i
		if cat.number < 1:
			errors.append(
				"Cat %d at (%d, %d) has invalid number %d (must be >= 1)"
				% [i, cat.pos.x, cat.pos.y, cat.number]
			)
		number_sum += cat.number

	var playable: int = playable_cell_count()
	if number_sum != playable:
		errors.append(
			"Sum of cat numbers (%d) does not equal playable cell count (%d)"
			% [number_sum, playable]
		)

	if not solution.is_empty():
		var covered: Dictionary[Vector2i, int] = {}
		for r_idx: int in range(solution.size()):
			var rect: Rect2i = solution[r_idx]
			if rect.size.x <= 0 or rect.size.y <= 0:
				errors.append(
					"Solution rect %d has non-positive size (%dx%d)"
					% [r_idx, rect.size.x, rect.size.y]
				)
				continue

			for y: int in range(rect.position.y, rect.position.y + rect.size.y):
				for x: int in range(rect.position.x, rect.position.x + rect.size.x):
					var p: Vector2i = Vector2i(x, y)
					if not is_playable(p):
						errors.append(
							"Solution rect %d covers non-playable cell (%d, %d)"
							% [r_idx, p.x, p.y]
						)
					else:
						if covered.has(p):
							errors.append(
								"Playable cell (%d, %d) is covered more than once by solution"
								% [p.x, p.y]
							)
						covered[p] = int(covered.get(p, 0)) + 1

			var rect_cats: Array[CatData] = []
			for cat: CatData in cats:
				if cat != null and rect.has_point(cat.pos):
					rect_cats.append(cat)

			if rect_cats.size() != 1:
				errors.append(
					"Solution rect %d contains %d cats (expected 1)" % [r_idx, rect_cats.size()]
				)
			else:
				var rect_area: int = rect.size.x * rect.size.y
				var target_cat: CatData = rect_cats[0]
				if rect_area != target_cat.number:
					errors.append(
						"Solution rect %d area (%d) does not match cat number (%d)"
						% [r_idx, rect_area, target_cat.number]
					)

		for y: int in range(height):
			for x: int in range(width):
				var p: Vector2i = Vector2i(x, y)
				if is_playable(p) and not covered.has(p):
					errors.append("Playable cell (%d, %d) is not covered by solution" % [p.x, p.y])

	return errors
