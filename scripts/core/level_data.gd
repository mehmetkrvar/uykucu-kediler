class_name LevelData
extends RefCounted

const CELL_EMPTY: int = 0
const CELL_OBSTACLE: int = 1
const CELL_VOID: int = 2
const KIND_RULES_PATH: String = "res://scripts/core/kind_rules.gd"
const BOX_VALID_NUMBERS: Array[int] = [1, 4, 9, 16, 25]

var id: String = ""
var width: int = 0
var height: int = 0
var tier: int = 1
var cells: PackedByteArray = PackedByteArray()
var cats: Array[CatData] = []
var solution: Array[Rect2i] = []
var fixed: Array[Rect2i] = []
## Day 13 rhythm tag: "", "intro", "breath", "peak", "big_bed", "finale".
var tag: String = ""

var _parse_errors: PackedStringArray = PackedStringArray()


static func from_dict(d: Dictionary) -> LevelData:
	var level: LevelData = new()
	level.id = str(d.get("id", ""))
	level.width = int(d.get("width", 0))
	level.height = int(d.get("height", 0))
	level.tier = int(d.get("tier", 1))
	level.tag = str(d.get("tag", ""))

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

	if d.has("fixed") and d["fixed"] is Array:
		var raw_fixed: Array = d["fixed"] as Array
		for item: Variant in raw_fixed:
			if item is Dictionary:
				var fd: Dictionary = item as Dictionary
				var rect: Rect2i = Rect2i(
					int(fd.get("x", 0)),
					int(fd.get("y", 0)),
					int(fd.get("w", 0)),
					int(fd.get("h", 0))
				)
				level.fixed.append(rect)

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

	var out: Dictionary = {
		"id": id,
		"width": width,
		"height": height,
		"tier": tier,
		"rows": rows,
		"cats": cats_arr,
		"solution": sol_arr,
	}
	if not fixed.is_empty():
		var fixed_arr: Array[Dictionary] = []
		for rect: Rect2i in fixed:
			fixed_arr.append({
				"x": rect.position.x,
				"y": rect.position.y,
				"w": rect.size.x,
				"h": rect.size.y,
			})
		out["fixed"] = fixed_arr
	if not tag.is_empty():
		out["tag"] = tag
	return out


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
	var twin_groups: Dictionary[int, int] = {}
	var mirror_groups: Dictionary[int, int] = {}
	var kitten_groups: Dictionary[int, int] = {}
	var mother_groups: Dictionary[int, int] = {}
	var km_group_ids: Dictionary[int, bool] = {}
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
		if cat.kind == CatData.Kind.BOX and not BOX_VALID_NUMBERS.has(cat.number):
			errors.append(
				"BOX cat %d at (%d, %d) has invalid number %d (must be in {1, 4, 9, 16, 25})"
				% [i, cat.pos.x, cat.pos.y, cat.number]
			)
		elif cat.kind == CatData.Kind.LONG and cat.number < 2:
			errors.append(
				"LONG cat %d at (%d, %d) has invalid number %d (must be >= 2)"
				% [i, cat.pos.x, cat.pos.y, cat.number]
			)
		elif cat.kind == CatData.Kind.TWIN:
			if cat.group <= 0:
				errors.append(
					"TWIN cat %d at (%d, %d) has invalid group %d (must be > 0)"
					% [i, cat.pos.x, cat.pos.y, cat.group]
				)
			else:
				twin_groups[cat.group] = int(twin_groups.get(cat.group, 0)) + 1
		elif cat.kind == CatData.Kind.MIRROR:
			if cat.group <= 0:
				errors.append(
					"MIRROR cat %d at (%d, %d) has invalid group %d (must be > 0)"
					% [i, cat.pos.x, cat.pos.y, cat.group]
				)
			else:
				mirror_groups[cat.group] = int(mirror_groups.get(cat.group, 0)) + 1
		elif cat.kind == CatData.Kind.KITTEN:
			if cat.group <= 0:
				errors.append(
					"KITTEN cat %d at (%d, %d) has invalid group %d (must be > 0)"
					% [i, cat.pos.x, cat.pos.y, cat.group]
				)
			else:
				kitten_groups[cat.group] = int(kitten_groups.get(cat.group, 0)) + 1
				km_group_ids[cat.group] = true
		elif cat.kind == CatData.Kind.MOTHER:
			if cat.group <= 0:
				errors.append(
					"MOTHER cat %d at (%d, %d) has invalid group %d (must be > 0)"
					% [i, cat.pos.x, cat.pos.y, cat.group]
				)
			else:
				mother_groups[cat.group] = int(mother_groups.get(cat.group, 0)) + 1
				km_group_ids[cat.group] = true
		number_sum += cat.number

	for gid: int in twin_groups.keys():
		if twin_groups[gid] != 2:
			errors.append("TWIN group %d has %d cats (expected 2)" % [gid, twin_groups[gid]])

	for gid: int in mirror_groups.keys():
		if mirror_groups[gid] != 2:
			errors.append("MIRROR group %d has %d cats (expected 2)" % [gid, mirror_groups[gid]])

	for gid: int in km_group_ids.keys():
		var kc: int = int(kitten_groups.get(gid, 0))
		var mc: int = int(mother_groups.get(gid, 0))
		if kc != 1 or mc != 1:
			errors.append(
				"KITTEN/MOTHER group %d has %d kitten(s) and %d mother(s) (expected 1 each)"
				% [gid, kc, mc]
			)

	var fixed_covered: Dictionary[Vector2i, int] = {}
	var sleepy_fixed_count: Dictionary[int, int] = {}
	for f_idx: int in range(fixed.size()):
		var f_rect: Rect2i = fixed[f_idx]
		if f_rect.size.x <= 0 or f_rect.size.y <= 0:
			errors.append(
				"Fixed rect %d has non-positive size (%dx%d)"
				% [f_idx, f_rect.size.x, f_rect.size.y]
			)
			continue
		for y: int in range(f_rect.position.y, f_rect.position.y + f_rect.size.y):
			for x: int in range(f_rect.position.x, f_rect.position.x + f_rect.size.x):
				var p: Vector2i = Vector2i(x, y)
				if not is_playable(p):
					errors.append(
						"Fixed rect %d covers non-playable cell (%d, %d)"
						% [f_idx, p.x, p.y]
					)
				else:
					if fixed_covered.has(p):
						errors.append(
							"Fixed rect %d overlaps another fixed rect at (%d, %d)"
							% [f_idx, p.x, p.y]
						)
					else:
						fixed_covered[p] = f_idx

		var f_cat_indices: Array[int] = []
		for c_idx: int in range(cats.size()):
			var cat: CatData = cats[c_idx]
			if cat != null and f_rect.has_point(cat.pos):
				f_cat_indices.append(c_idx)
				if cat.kind == CatData.Kind.SLEEPY:
					sleepy_fixed_count[c_idx] = int(sleepy_fixed_count.get(c_idx, 0)) + 1

		if f_cat_indices.size() != 1:
			errors.append(
				"Fixed rect %d contains %d cats (expected 1 SLEEPY cat)"
				% [f_idx, f_cat_indices.size()]
			)
		else:
			var f_cat: CatData = cats[f_cat_indices[0]]
			if f_cat.kind != CatData.Kind.SLEEPY:
				errors.append(
					"Fixed rect %d contains non-SLEEPY cat (%s) at (%d, %d)"
					% [f_idx, f_cat.kind_name(), f_cat.pos.x, f_cat.pos.y]
				)

	for c_idx: int in range(cats.size()):
		var cat: CatData = cats[c_idx]
		if cat != null and cat.kind == CatData.Kind.SLEEPY:
			var cnt: int = int(sleepy_fixed_count.get(c_idx, 0))
			if cnt != 1:
				errors.append(
					"SLEEPY cat %d at (%d, %d) is inside %d fixed rects (expected 1)"
					% [c_idx, cat.pos.x, cat.pos.y, cnt]
				)

	var playable: int = playable_cell_count()
	if number_sum != playable:
		errors.append(
			"Sum of cat numbers (%d) does not equal playable cell count (%d)"
			% [number_sum, playable]
		)

	if not solution.is_empty():
		var kind_rules: GDScript = load(KIND_RULES_PATH) as GDScript
		for f_idx: int in range(fixed.size()):
			var f_rect: Rect2i = fixed[f_idx]
			if not solution.has(f_rect):
				errors.append(
					"Solution does not contain fixed rect %d (%s)"
					% [f_idx, str(f_rect)]
				)

		var covered: Dictionary[Vector2i, int] = {}
		var cat_to_sol_rect: Dictionary[int, Rect2i] = {}
		var sol_idx_to_cat_idx: Dictionary[int, int] = {}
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

			var rect_cat_indices: Array[int] = []
			for c_idx: int in range(cats.size()):
				var cat: CatData = cats[c_idx]
				if cat != null and rect.has_point(cat.pos):
					rect_cat_indices.append(c_idx)

			if rect_cat_indices.size() != 1:
				errors.append(
					"Solution rect %d contains %d cats (expected 1)" % [r_idx, rect_cat_indices.size()]
				)
			else:
				var target_idx: int = rect_cat_indices[0]
				var target_cat: CatData = cats[target_idx]
				cat_to_sol_rect[target_idx] = rect
				sol_idx_to_cat_idx[r_idx] = target_idx
				if kind_rules != null:
					if not bool(kind_rules.call("area_ok", target_cat, rect)):
						var rect_area: int = rect.size.x * rect.size.y
						errors.append(
							"Solution rect %d area (%d) does not match cat number (%d)"
							% [r_idx, rect_area, target_cat.number]
						)
					elif not bool(kind_rules.call("shape_ok", target_cat, rect)):
						errors.append(
							"Solution rect %d (%dx%d) breaks %s shape rule"
							% [r_idx, rect.size.x, rect.size.y, target_cat.kind_name()]
						)
					elif not bool(kind_rules.call("unary_ok", self, target_cat, rect)):
						errors.append(
							"Solution rect %d breaks %s unary rule"
							% [r_idx, target_cat.kind_name()]
						)

		if kind_rules != null:
			for cat_idx: int in cat_to_sol_rect.keys():
				var cat: CatData = cats[cat_idx]
				var rect: Rect2i = cat_to_sol_rect[cat_idx]
				var raw_partner: Variant = kind_rules.call("partner", self, cat)
				var partner_cat: CatData = raw_partner as CatData if raw_partner is CatData else null
				if partner_cat != null:
					var partner_idx: int = cats.find(partner_cat)
					if cat_to_sol_rect.has(partner_idx):
						var partner_rect: Rect2i = cat_to_sol_rect[partner_idx]
						if not bool(kind_rules.call("pair_ok", self, cat, rect, partner_cat, partner_rect)):
							errors.append(
								"Solution rect for %s cat at (%d, %d) fails pair rule with partner at (%d, %d)"
								% [cat.kind_name(), cat.pos.x, cat.pos.y, partner_cat.pos.x, partner_cat.pos.y]
							)

			for r_idx: int in sol_idx_to_cat_idx.keys():
				var cat: CatData = cats[sol_idx_to_cat_idx[r_idx]]
				var rect: Rect2i = solution[r_idx]
				var touching: int = 0
				for other_idx: int in range(solution.size()):
					if other_idx == r_idx:
						continue
					if _rects_touch_edge(rect, solution[other_idx]):
						touching += 1
				if not bool(kind_rules.call("neighbours_ok", cat, touching, true)):
					errors.append(
						"Solution rect %d for %s cat at (%d, %d) touches %d neighbours (rule broken)"
						% [r_idx, cat.kind_name(), cat.pos.x, cat.pos.y, touching]
					)

		for y: int in range(height):
			for x: int in range(width):
				var p: Vector2i = Vector2i(x, y)
				if is_playable(p) and not covered.has(p):
					errors.append("Playable cell (%d, %d) is not covered by solution" % [p.x, p.y])

	return errors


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
