extends SceneTree

const TEST_LEVEL_PATH: String = "user://test_model_level.json"

var _passed: int = 0
var _failed: int = 0
var _ran: bool = false


func _process(_delta: float) -> bool:
	if _ran:
		return false
	_ran = true
	_run_tests()
	return false


func _run_tests() -> void:
	_test_cat_data()
	_test_level_json_and_round_trip()
	_test_level_validate_all_errors()
	_test_blanket_geometry()
	_test_board_state_can_place_and_overlap_removal()
	_test_board_state_color_rules()
	_test_board_state_random_placements_colors()
	_test_board_state_save_round_trip()
	_finish()


func _test_cat_data() -> void:
	var default_cat: CatData = CatData.new()
	_check(
		default_cat.pos == Vector2i.ZERO
		and default_cat.number == 0
		and default_cat.kind == CatData.Kind.NORMAL
		and default_cat.group == 0
		and default_cat.personality == &"sleepy",
		"CatData default field values match contract"
	)

	var minimal: CatData = CatData.from_dict({"x": 2, "y": 3, "n": 4})
	_check(
		minimal.pos == Vector2i(2, 3)
		and minimal.number == 4
		and minimal.kind == CatData.Kind.NORMAL
		and minimal.kind_name() == "normal"
		and minimal.group == 0
		and minimal.personality == &"sleepy",
		"CatData.from_dict parses minimal dict with defaults"
	)

	var all_kinds_ok: bool = true
	for name_key: String in CatData.KIND_NAMES.keys():
		var kind_val: CatData.Kind = CatData.KIND_NAMES[name_key]
		var c: CatData = CatData.from_dict({
			"x": 1,
			"y": 2,
			"n": 5,
			"kind": name_key,
			"group": 3,
			"personality": "curious",
		})
		var rt: CatData = CatData.from_dict(c.to_dict())
		if c.kind != kind_val or c.kind_name() != name_key:
			all_kinds_ok = false
		if rt.pos != c.pos or rt.number != c.number or rt.kind != c.kind or rt.group != 3 or rt.personality != &"curious":
			all_kinds_ok = false
	_check(all_kinds_ok, "CatData.from_dict/to_dict/kind_name round trip succeeds for all 12 kinds")


func _test_level_json_and_round_trip() -> void:
	# 5x4 shaped board with obstacles (#) and voids (_):
	# Row 0: _..#_  (playable: (1,0), (2,0))
	# Row 1: .....  (playable: (0,1)..(4,1))
	# Row 2: ..#..  (playable: (0,2), (1,2), (3,2), (4,2))
	# Row 3: _..._  (playable: (1,3), (2,3), (3,3))
	# Total playable = 2 + 5 + 4 + 3 = 14
	# Solution tiling:
	#   (1,0, w=2, h=2) area 4 -> cat at (1,0) n=4
	#   (0,1, w=1, h=2) area 2 -> cat at (0,2) n=2
	#   (1,2, w=1, h=2) area 2 -> cat at (1,3) n=2
	#   (2,3, w=2, h=1) area 2 -> cat at (3,3) n=2
	#   (3,1, w=2, h=2) area 4 -> cat at (4,1) n=4
	var json_str: String = """
	{
		"id": "shaped_001",
		"width": 5,
		"height": 4,
		"tier": 2,
		"rows": [
			"_..#_",
			".....",
			"..#..",
			"_..._"
		],
		"cats": [
			{"x": 1, "y": 0, "n": 4, "kind": "box", "group": 0, "personality": "lazy"},
			{"x": 0, "y": 2, "n": 2, "kind": "twin", "group": 1, "personality": "playful"},
			{"x": 1, "y": 3, "n": 2, "kind": "twin", "group": 1, "personality": "shy"},
			{"x": 3, "y": 3, "n": 2, "kind": "mystery", "group": 0, "personality": "curious"},
			{"x": 4, "y": 1, "n": 4}
		],
		"solution": [
			{"x": 1, "y": 0, "w": 2, "h": 2},
			{"x": 0, "y": 1, "w": 1, "h": 2},
			{"x": 1, "y": 2, "w": 1, "h": 2},
			{"x": 2, "y": 3, "w": 2, "h": 1},
			{"x": 3, "y": 1, "w": 2, "h": 2}
		]
	}
	"""

	var lvl: LevelData = LevelData.from_json_string(json_str)
	_check(lvl != null, "LevelData.from_json_string parses shaped level with obstacles and void")
	if lvl == null:
		return

	_check(
		lvl.id == "shaped_001" and lvl.width == 5 and lvl.height == 4 and lvl.tier == 2,
		"LevelData metadata (id, width, height, tier) parsed accurately"
	)
	_check(lvl.cells.size() == 20, "LevelData.cells has width*height bytes")
	_check(lvl.cell(Vector2i(0, 0)) == LevelData.CELL_VOID, "Void cell '_' parsed as CELL_VOID")
	_check(lvl.cell(Vector2i(1, 0)) == LevelData.CELL_EMPTY, "Empty cell '.' parsed as CELL_EMPTY")
	_check(lvl.cell(Vector2i(3, 0)) == LevelData.CELL_OBSTACLE, "Obstacle cell '#' parsed as CELL_OBSTACLE")
	_check(lvl.cell(Vector2i(2, 2)) == LevelData.CELL_OBSTACLE, "Interior obstacle '#' parsed as CELL_OBSTACLE")
	_check(lvl.cell(Vector2i(-1, 0)) == LevelData.CELL_VOID and lvl.cell(Vector2i(5, 0)) == LevelData.CELL_VOID, "Out-of-bounds cell() returns CELL_VOID")
	_check(lvl.in_bounds(Vector2i(4, 3)) and not lvl.in_bounds(Vector2i(5, 3)) and not lvl.in_bounds(Vector2i(0, -1)), "in_bounds checks edges accurately")
	_check(
		lvl.is_playable(Vector2i(1, 0))
		and not lvl.is_playable(Vector2i(0, 0))
		and not lvl.is_playable(Vector2i(3, 0))
		and not lvl.is_playable(Vector2i(-1, 0)),
		"is_playable returns true only for in-bounds CELL_EMPTY"
	)
	_check(lvl.playable_cell_count() == 14, "playable_cell_count returns 14 for shaped level")
	_check(lvl.cat_at(Vector2i(1, 0)) != null and lvl.cat_at(Vector2i(1, 0)).kind == CatData.Kind.BOX, "cat_at finds existing cat with kind")
	_check(lvl.cat_at(Vector2i(2, 1)) == null, "cat_at returns null on empty cell without cat")
	_check(lvl.solution.size() == 5 and lvl.solution[0] == Rect2i(1, 0, 2, 2), "LevelData parses solution rects")

	var errors: PackedStringArray = lvl.validate()
	_check(errors.is_empty(), "Valid shaped level with solution passes validate() cleanly")

	# Round trip: to_dict -> JSON.stringify -> from_json_string
	var serialized: String = JSON.stringify(lvl.to_dict())
	var rt: LevelData = LevelData.from_json_string(serialized)
	_check(
		rt != null
		and rt.id == lvl.id
		and rt.width == lvl.width
		and rt.height == lvl.height
		and rt.tier == lvl.tier
		and rt.cells == lvl.cells
		and rt.cats.size() == lvl.cats.size()
		and rt.solution == lvl.solution
		and rt.validate().is_empty(),
		"LevelData to_dict/JSON/from_json_string round trip preserves full level"
	)
	if rt != null and rt.cats.size() == lvl.cats.size():
		var cats_equal: bool = true
		for i: int in range(lvl.cats.size()):
			var a: CatData = lvl.cats[i]
			var b: CatData = rt.cats[i]
			if a.pos != b.pos or a.number != b.number or a.kind != b.kind or a.group != b.group or a.personality != b.personality:
				cats_equal = false
		_check(cats_equal, "LevelData round trip preserves every CatData field")

	# LevelData.load_file test
	var f: FileAccess = FileAccess.open(TEST_LEVEL_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(serialized)
		f.close()
	var loaded: LevelData = LevelData.load_file(TEST_LEVEL_PATH)
	_check(loaded != null and loaded.id == "shaped_001" and loaded.validate().is_empty(), "LevelData.load_file loads JSON level from disk")
	if FileAccess.file_exists(TEST_LEVEL_PATH):
		DirAccess.remove_absolute(TEST_LEVEL_PATH)

	# Valid level without solution passes validate()
	var no_sol_dict: Dictionary = lvl.to_dict()
	no_sol_dict.erase("solution")
	var no_sol: LevelData = LevelData.from_dict(no_sol_dict)
	_check(no_sol.solution.is_empty() and no_sol.validate().is_empty(), "Valid level with empty solution passes validate()")

	# Bad JSON returns null
	_check(LevelData.from_json_string("{not valid json") == null, "from_json_string returns null on malformed JSON")
	_check(LevelData.from_json_string("[1, 2, 3]") == null, "from_json_string returns null on non-object JSON")


func _make_valid_base_dict() -> Dictionary:
	# 3x3 grid with 1 obstacle at (2, 0) and 1 void at (2, 2): 7 playable cells
	# Row 0: ..#
	# Row 1: ...
	# Row 2: .._
	# Solution:
	#   (0,0, w=2, h=1) area 2 -> cat at (0,0) n=2
	#   (0,1, w=3, h=1) area 3 -> cat at (2,1) n=3
	#   (0,2, w=2, h=1) area 2 -> cat at (1,2) n=2
	return {
		"id": "base_val",
		"width": 3,
		"height": 3,
		"tier": 1,
		"rows": ["..#", "...", ".._"],
		"cats": [
			{"x": 0, "y": 0, "n": 2},
			{"x": 2, "y": 1, "n": 3},
			{"x": 1, "y": 2, "n": 2},
		],
		"solution": [
			{"x": 0, "y": 0, "w": 2, "h": 1},
			{"x": 0, "y": 1, "w": 3, "h": 1},
			{"x": 0, "y": 2, "w": 2, "h": 1},
		],
	}


func _test_level_validate_all_errors() -> void:
	# Sanity: base level is valid
	var valid_lvl: LevelData = LevelData.from_dict(_make_valid_base_dict())
	_check(valid_lvl.validate().is_empty(), "Validate baseline level has 0 errors")

	# 1) cells size mismatch (direct mutation)
	var bad_cells: LevelData = LevelData.from_dict(_make_valid_base_dict())
	bad_cells.cells = PackedByteArray([0, 0, 0])
	_check(not bad_cells.validate().is_empty(), "validate() catches cells size mismatch")

	# 1b) malformed rows (ragged row length even with total chars == width*height)
	var ragged_dict: Dictionary = _make_valid_base_dict()
	ragged_dict["rows"] = ["..#.", "..", ".._"]
	var ragged_lvl: LevelData = LevelData.from_dict(ragged_dict)
	_check(not ragged_lvl.validate().is_empty(), "validate() catches ragged row length in rows")

	# 1c) unknown character in rows
	var bad_char_dict: Dictionary = _make_valid_base_dict()
	bad_char_dict["rows"] = ["..?", "...", ".._"]
	var bad_char_lvl: LevelData = LevelData.from_dict(bad_char_dict)
	_check(not bad_char_lvl.validate().is_empty(), "validate() catches unknown character in rows")

	# 2) Non-positive dimensions
	var zero_dim: LevelData = LevelData.new()
	zero_dim.width = 0
	zero_dim.height = 3
	_check(not zero_dim.validate().is_empty(), "validate() catches non-positive board dimensions")

	# 3) Cat on obstacle cell
	var cat_obs: Dictionary = _make_valid_base_dict()
	cat_obs["solution"] = []
	cat_obs["cats"] = [
		{"x": 2, "y": 0, "n": 2}, # obstacle
		{"x": 2, "y": 1, "n": 3},
		{"x": 1, "y": 2, "n": 2},
	]
	_check(not LevelData.from_dict(cat_obs).validate().is_empty(), "validate() catches cat on obstacle cell")

	# 4) Cat on void cell
	var cat_void: Dictionary = _make_valid_base_dict()
	cat_void["solution"] = []
	cat_void["cats"] = [
		{"x": 2, "y": 2, "n": 2}, # void
		{"x": 2, "y": 1, "n": 3},
		{"x": 1, "y": 2, "n": 2},
	]
	_check(not LevelData.from_dict(cat_void).validate().is_empty(), "validate() catches cat on void cell")

	# 5) Cat out of bounds
	var cat_oob: Dictionary = _make_valid_base_dict()
	cat_oob["solution"] = []
	cat_oob["cats"] = [
		{"x": -1, "y": 0, "n": 2}, # out of bounds
		{"x": 2, "y": 1, "n": 3},
		{"x": 1, "y": 2, "n": 2},
	]
	_check(not LevelData.from_dict(cat_oob).validate().is_empty(), "validate() catches cat out of bounds")

	# 6) Two cats on the same cell (sum still equals playable)
	var dup_cat: Dictionary = _make_valid_base_dict()
	dup_cat["solution"] = []
	dup_cat["cats"] = [
		{"x": 0, "y": 0, "n": 2},
		{"x": 0, "y": 0, "n": 3},
		{"x": 1, "y": 2, "n": 2},
	]
	_check(not LevelData.from_dict(dup_cat).validate().is_empty(), "validate() catches two cats on the same cell")

	# 7) Cat number < 1 (0 and negative)
	var zero_num: Dictionary = _make_valid_base_dict()
	zero_num["solution"] = []
	zero_num["cats"] = [
		{"x": 0, "y": 0, "n": 0},
		{"x": 2, "y": 1, "n": 5},
		{"x": 1, "y": 2, "n": 2},
	]
	_check(not LevelData.from_dict(zero_num).validate().is_empty(), "validate() catches cat number == 0")

	var neg_num: Dictionary = _make_valid_base_dict()
	neg_num["solution"] = []
	neg_num["cats"] = [
		{"x": 0, "y": 0, "n": -1},
		{"x": 2, "y": 1, "n": 6},
		{"x": 1, "y": 2, "n": 2},
	]
	_check(not LevelData.from_dict(neg_num).validate().is_empty(), "validate() catches negative cat number")

	# 8) Sum of numbers != playable cell count
	var bad_sum: Dictionary = _make_valid_base_dict()
	bad_sum["solution"] = []
	bad_sum["cats"] = [
		{"x": 0, "y": 0, "n": 2},
		{"x": 2, "y": 1, "n": 2},
		{"x": 1, "y": 2, "n": 2}, # sum 6 != 7
	]
	_check(not LevelData.from_dict(bad_sum).validate().is_empty(), "validate() catches sum of cat numbers != playable cells")

	# 9) Solution covers non-playable cell (obstacle)
	var sol_obs: Dictionary = _make_valid_base_dict()
	sol_obs["cats"] = [
		{"x": 0, "y": 0, "n": 3},
		{"x": 2, "y": 1, "n": 2},
		{"x": 1, "y": 2, "n": 2},
	]
	sol_obs["solution"] = [
		{"x": 0, "y": 0, "w": 3, "h": 1}, # includes obstacle (2,0)
		{"x": 1, "y": 1, "w": 2, "h": 1},
		{"x": 0, "y": 2, "w": 2, "h": 1},
	]
	_check(not LevelData.from_dict(sol_obs).validate().is_empty(), "validate() catches solution covering obstacle cell")

	# 10) Solution covers void / out of bounds
	var sol_void: Dictionary = _make_valid_base_dict()
	sol_void["solution"] = [
		{"x": 0, "y": 0, "w": 2, "h": 1},
		{"x": 0, "y": 1, "w": 3, "h": 1},
		{"x": 1, "y": 2, "w": 2, "h": 1}, # includes void (2,2)
	]
	_check(not LevelData.from_dict(sol_void).validate().is_empty(), "validate() catches solution covering void cell")

	# 11) Solution rectangles overlap
	var sol_overlap: Dictionary = _make_valid_base_dict()
	sol_overlap["solution"] = [
		{"x": 0, "y": 0, "w": 1, "h": 2}, # overlaps (0,1)
		{"x": 0, "y": 1, "w": 3, "h": 1},
		{"x": 0, "y": 2, "w": 2, "h": 1},
	]
	_check(not LevelData.from_dict(sol_overlap).validate().is_empty(), "validate() catches overlapping solution rects")

	# 12) Playable cell left uncovered by solution
	var sol_uncovered: Dictionary = _make_valid_base_dict()
	sol_uncovered["solution"] = [
		{"x": 0, "y": 0, "w": 2, "h": 1},
		{"x": 0, "y": 1, "w": 3, "h": 1},
		# missing row 2 playable cells
	]
	_check(not LevelData.from_dict(sol_uncovered).validate().is_empty(), "validate() catches playable cell uncovered by solution")

	# 13) Solution rect contains 0 cats and another contains 2 cats
	var sol_cat_count: Dictionary = {
		"id": "bad_sol_cats",
		"width": 2,
		"height": 2,
		"tier": 1,
		"rows": ["..", ".."],
		"cats": [
			{"x": 0, "y": 0, "n": 2},
			{"x": 1, "y": 0, "n": 2},
		],
		"solution": [
			{"x": 0, "y": 0, "w": 2, "h": 1}, # 2 cats
			{"x": 0, "y": 1, "w": 2, "h": 1}, # 0 cats
		],
	}
	var cat_count_errs: PackedStringArray = LevelData.from_dict(sol_cat_count).validate()
	_check(cat_count_errs.size() >= 2, "validate() catches solution rects with 0 cats and with 2 cats")

	# 14) Solution tiles every playable cell once with 1 cat each, but rect area != cat number
	var sol_area_mismatch: Dictionary = {
		"id": "bad_sol_area",
		"width": 3,
		"height": 2,
		"tier": 1,
		"rows": ["...", "..."],
		"cats": [
			{"x": 0, "y": 0, "n": 4},
			{"x": 2, "y": 0, "n": 2},
		],
		"solution": [
			{"x": 0, "y": 0, "w": 1, "h": 2}, # area 2 != cat number 4
			{"x": 1, "y": 0, "w": 2, "h": 2}, # area 4 != cat number 2
		],
	}
	_check(not LevelData.from_dict(sol_area_mismatch).validate().is_empty(), "validate() catches solution rect area != cat number")

	# 15) Solution rect with non-positive size
	var sol_zero: Dictionary = _make_valid_base_dict()
	sol_zero["solution"].append({"x": 0, "y": 0, "w": 0, "h": 1})
	_check(not LevelData.from_dict(sol_zero).validate().is_empty(), "validate() catches solution rect with non-positive size")


func _test_blanket_geometry() -> void:
	var a: Blanket = Blanket.new(Rect2i(2, 2, 2, 2), 1, false)
	_check(a.area() == 4, "Blanket.area returns width * height")
	_check(
		a.contains(Vector2i(2, 2))
		and a.contains(Vector2i(3, 3))
		and not a.contains(Vector2i(4, 2))
		and not a.contains(Vector2i(2, 1)),
		"Blanket.contains checks exact cell bounds"
	)
	_check(
		a.cells() == [Vector2i(2, 2), Vector2i(3, 2), Vector2i(2, 3), Vector2i(3, 3)],
		"Blanket.cells returns all covered cells in row-major order"
	)

	var empty_b: Blanket = Blanket.new(Rect2i(0, 0, 0, 2))
	_check(empty_b.area() == 0 and not empty_b.contains(Vector2i(0, 0)) and empty_b.cells().is_empty(), "Empty blanket handles area/contains/cells safely")

	# Edge-touching cases (all 4 sides + partial edge overlap)
	_check(a.touches_edge(Rect2i(4, 2, 1, 2)), "touches_edge true for full right edge contact")
	_check(a.touches_edge(Rect2i(1, 2, 1, 2)), "touches_edge true for full left edge contact")
	_check(a.touches_edge(Rect2i(2, 1, 2, 1)), "touches_edge true for full top edge contact")
	_check(a.touches_edge(Rect2i(2, 4, 2, 1)), "touches_edge true for full bottom edge contact")
	_check(a.touches_edge(Rect2i(4, 3, 2, 2)), "touches_edge true for partial vertical edge contact")
	_check(a.touches_edge(Rect2i(3, 4, 2, 1)), "touches_edge true for partial horizontal edge contact")

	# Corner-only contact (all 4 corners -> false)
	_check(not a.touches_edge(Rect2i(4, 4, 2, 2)), "touches_edge false for bottom-right corner-only contact")
	_check(not a.touches_edge(Rect2i(0, 0, 2, 2)), "touches_edge false for top-left corner-only contact")
	_check(not a.touches_edge(Rect2i(4, 0, 2, 2)), "touches_edge false for top-right corner-only contact")
	_check(not a.touches_edge(Rect2i(0, 4, 2, 2)), "touches_edge false for bottom-left corner-only contact")

	# Overlap cases -> touches_edge MUST be false, overlaps MUST be true
	_check(a.overlaps(Rect2i(3, 3, 2, 2)) and not a.touches_edge(Rect2i(3, 3, 2, 2)), "touches_edge false on partial overlap")
	_check(a.overlaps(Rect2i(2, 2, 2, 2)) and not a.touches_edge(Rect2i(2, 2, 2, 2)), "touches_edge false on identical rect overlap")
	_check(a.overlaps(Rect2i(2, 2, 1, 2)) and not a.touches_edge(Rect2i(2, 2, 1, 2)), "touches_edge false on nested rect sharing boundary")

	# Apart cases -> both overlaps and touches_edge false
	_check(not a.overlaps(Rect2i(5, 2, 2, 2)) and not a.touches_edge(Rect2i(5, 2, 2, 2)), "touches_edge false when apart horizontally")
	_check(not a.overlaps(Rect2i(2, 5, 2, 2)) and not a.touches_edge(Rect2i(2, 5, 2, 2)), "touches_edge false when apart vertically")
	_check(not a.overlaps(Rect2i(5, 5, 1, 1)) and not a.touches_edge(Rect2i(5, 5, 1, 1)), "touches_edge false when apart diagonally")
	_check(not a.touches_edge(Rect2i(4, 2, 0, 2)), "touches_edge false for zero-size rect")


func _test_board_state_can_place_and_overlap_removal() -> void:
	# 4x4 board with obstacle at (2, 1) and void at (3, 3)
	var lvl: LevelData = LevelData.from_dict({
		"id": "board_test",
		"width": 4,
		"height": 4,
		"tier": 1,
		"rows": [
			"....",
			"..#.",
			"....",
			"..._",
		],
		"cats": [
			{"x": 0, "y": 0, "n": 4},
			{"x": 3, "y": 0, "n": 4},
			{"x": 0, "y": 3, "n": 6},
		],
	})

	var state: BoardState = BoardState.new(lvl)
	var change_count: Array[int] = [0]
	state.changed.connect(func() -> void: change_count[0] += 1)

	# can_place rejections
	_check(not state.can_place(Rect2i(0, 0, 0, 2)), "can_place rejects zero width")
	_check(not state.can_place(Rect2i(0, 0, 2, 0)), "can_place rejects zero height")
	_check(not state.can_place(Rect2i(0, 0, -1, -1)), "can_place rejects negative dimensions")
	_check(not state.can_place(Rect2i(-1, 0, 2, 1)), "can_place rejects out-of-bounds negative x")
	_check(not state.can_place(Rect2i(0, -1, 1, 2)), "can_place rejects out-of-bounds negative y")
	_check(not state.can_place(Rect2i(3, 0, 2, 1)), "can_place rejects extending past right bound")
	_check(not state.can_place(Rect2i(0, 3, 1, 2)), "can_place rejects extending past bottom bound")
	_check(not state.can_place(Rect2i(1, 0, 2, 2)), "can_place rejects rect covering obstacle (2,1)")
	_check(not state.can_place(Rect2i(2, 2, 2, 2)), "can_place rejects rect covering void (3,3)")
	_check(state.can_place(Rect2i(0, 0, 2, 2)), "can_place accepts valid playable rect")

	# Invalid place does nothing and does not emit changed
	var invalid_removed: Array[Blanket] = state.place(Rect2i(1, 0, 2, 2))
	_check(invalid_removed.is_empty() and state.blankets.is_empty() and change_count[0] == 0, "place() on invalid rect is a no-op with no signal")

	# Fixed blanket cannot be overlapped or removed or cleared
	var fixed_b: Blanket = Blanket.new(Rect2i(0, 3, 2, 1), 4, true)
	state.blankets.append(fixed_b)
	_check(not state.can_place(Rect2i(1, 2, 2, 2)), "can_place rejects rect overlapping fixed blanket")
	_check(state.can_place(Rect2i(0, 2, 2, 1)), "can_place accepts rect edge-adjacent to fixed blanket")
	state.remove(fixed_b)
	_check(state.blankets.size() == 1 and change_count[0] == 0, "remove() does not remove fixed blanket")

	# Overlap removal: place two non-fixed blankets, then overlap both with a third
	var rem1: Array[Blanket] = state.place(Rect2i(0, 0, 2, 1))
	var rem2: Array[Blanket] = state.place(Rect2i(0, 1, 2, 1))
	var rem_aside: Array[Blanket] = state.place(Rect2i(3, 0, 1, 2))
	_check(
		rem1.is_empty() and rem2.is_empty() and rem_aside.is_empty() and change_count[0] == 3,
		"Non-overlapping placements return empty removed arrays and emit changed once each"
	)

	var b_top: Blanket = state.blanket_at(Vector2i(0, 0))
	var b_mid: Blanket = state.blanket_at(Vector2i(0, 1))
	var b_right: Blanket = state.blanket_at(Vector2i(3, 0))
	var removed: Array[Blanket] = state.place(Rect2i(0, 0, 2, 2))
	_check(
		removed.size() == 2 and removed.has(b_top) and removed.has(b_mid) and not removed.has(b_right),
		"place() removes and returns all overlapping non-fixed blankets only"
	)
	_check(change_count[0] == 4, "place() emits changed exactly once even when removing multiple blankets")
	_check(state.blanket_at(Vector2i(1, 1)) != null and state.blanket_at(Vector2i(1, 1)).rect == Rect2i(0, 0, 2, 2), "blanket_at returns newly placed blanket")
	_check(state.blanket_at(Vector2i(2, 2)) == null, "blanket_at returns null for uncovered cell")
	_check(state.covered_count() == 2 + 4 + 2, "covered_count equals total cells across fixed and non-fixed blankets")

	# cats_in
	var found_cats: Array[CatData] = state.cats_in(Rect2i(0, 0, 4, 1))
	_check(found_cats.size() == 2, "cats_in returns all cats inside given rect")

	# remove non-fixed
	var to_remove: Blanket = state.blanket_at(Vector2i(3, 0))
	state.remove(to_remove)
	_check(state.blanket_at(Vector2i(3, 0)) == null and change_count[0] == 5, "remove() removes non-fixed blanket and emits changed once")

	# clear keeps fixed blankets only
	state.clear()
	_check(state.blankets.size() == 1 and state.blankets[0] == fixed_b and change_count[0] == 6, "clear() removes all non-fixed blankets, preserves fixed, and emits changed")


func _test_board_state_color_rules() -> void:
	var lvl: LevelData = LevelData.from_dict({
		"id": "color_rules",
		"width": 6,
		"height": 5,
		"tier": 1,
		"rows": [
			"......",
			"......",
			"......",
			"......",
			"......",
		],
		"cats": [{"x": 0, "y": 0, "n": 30}],
	})

	var state: BoardState = BoardState.new(lvl)

	# Lowest index preference when neighbours use colors 0 and 2 -> must choose 1
	state.blankets.append(Blanket.new(Rect2i(0, 0, 1, 2), 0, false))
	state.blankets.append(Blanket.new(Rect2i(2, 0, 1, 2), 2, false))
	state.place(Rect2i(1, 0, 1, 2))
	_check(state.blanket_at(Vector2i(1, 0)).color_index == 1, "place() chooses lowest color_index (1) not used by neighbours {0, 2}")

	# Avoid reusing color of just-removed blanket at the same spot when possible
	state.clear()
	state.place(Rect2i(0, 0, 2, 2))
	var first_color: int = state.blanket_at(Vector2i(0, 0)).color_index
	_check(first_color == 0, "First blanket on empty board gets color_index 0")
	state.place(Rect2i(0, 0, 2, 2))
	var second_color: int = state.blanket_at(Vector2i(0, 0)).color_index
	_check(second_color != first_color and second_color == 1, "Re-placing at the same spot avoids just-removed color and picks lowest alternative (1)")

	# When 5 neighbours already take colors {1, 2, 3, 4, 5}, re-placing a color-0 blanket MUST keep color 0 to differ from all neighbours
	state.clear()
	state.blankets.append(Blanket.new(Rect2i(1, 0, 1, 1), 1, false))
	state.blankets.append(Blanket.new(Rect2i(2, 0, 1, 1), 2, false))
	state.blankets.append(Blanket.new(Rect2i(3, 0, 1, 1), 3, false))
	state.blankets.append(Blanket.new(Rect2i(0, 1, 1, 1), 4, false))
	state.blankets.append(Blanket.new(Rect2i(4, 1, 1, 1), 5, false))
	state.blankets.append(Blanket.new(Rect2i(1, 1, 3, 1), 0, false))
	state.place(Rect2i(1, 1, 3, 1))
	_check(
		state.blanket_at(Vector2i(2, 1)).color_index == 0,
		"Differing from all edge-touching neighbours takes priority over avoiding just-removed color"
	)


func _test_board_state_random_placements_colors() -> void:
	# Test on both an open 6x6 board and a shaped 8x8 board with obstacles/voids
	var board_configs: Array[Dictionary] = [
		{
			"id": "rand_6x6",
			"width": 6,
			"height": 6,
			"tier": 1,
			"rows": [
				"......",
				"......",
				"......",
				"......",
				"......",
				"......",
			],
			"cats": [{"x": 0, "y": 0, "n": 36}],
		},
		{
			"id": "rand_8x8_shaped",
			"width": 8,
			"height": 8,
			"tier": 2,
			"rows": [
				"_......_",
				"........",
				"..#.....",
				".....#..",
				"........",
				"...#....",
				"........",
				"_......_",
			],
			"cats": [{"x": 1, "y": 0, "n": 57}],
		},
	]

	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 20261201

	var total_placements: int = 0
	var all_colors_in_range: bool = true
	var no_overlaps: bool = true
	var all_neighbors_differ: bool = true
	var signal_exact_every_time: bool = true

	for cfg: Dictionary in board_configs:
		var lvl: LevelData = LevelData.from_dict(cfg)
		var state: BoardState = BoardState.new(lvl)
		var emits: Array[int] = [0]
		state.changed.connect(func() -> void: emits[0] += 1)

		var placed_here: int = 0
		var attempts: int = 0
		while placed_here < 250 and attempts < 2000:
			attempts += 1
			var rw: int = rng.randi_range(1, mini(3, lvl.width))
			var rh: int = rng.randi_range(1, mini(3, lvl.height))
			var rx: int = rng.randi_range(0, lvl.width - rw)
			var ry: int = rng.randi_range(0, lvl.height - rh)
			var rect: Rect2i = Rect2i(rx, ry, rw, rh)
			if not state.can_place(rect):
				continue

			var before_emits: int = emits[0]
			state.place(rect)
			if emits[0] != before_emits + 1:
				signal_exact_every_time = false

			placed_here += 1
			total_placements += 1

			for i: int in range(state.blankets.size()):
				var bi: Blanket = state.blankets[i]
				if bi.color_index < 0 or bi.color_index >= BoardState.COLOR_COUNT:
					all_colors_in_range = false
				for j: int in range(i + 1, state.blankets.size()):
					var bj: Blanket = state.blankets[j]
					if bi.overlaps(bj.rect):
						no_overlaps = false
					if bi.touches_edge(bj.rect) and bi.color_index == bj.color_index:
						all_neighbors_differ = false

	_check(total_placements == 500, "Completed 500 random placements across two boards")
	_check(all_colors_in_range, "All placed blankets have color_index in 0..5 across 500 random placements")
	_check(no_overlaps, "No overlapping blankets remain after any of 500 random placements")
	_check(all_neighbors_differ, "All edge-touching neighbour blankets have different colors after 500 random placements")
	_check(signal_exact_every_time, "place() emits changed exactly once on every one of 500 random placements")


func _test_board_state_save_round_trip() -> void:
	var lvl: LevelData = LevelData.from_dict({
		"id": "save_rt",
		"width": 5,
		"height": 4,
		"tier": 1,
		"rows": [
			".....",
			"..#..",
			".....",
			"...._",
		],
		"cats": [{"x": 0, "y": 0, "n": 18}],
	})

	var src: BoardState = BoardState.new(lvl)
	src.blankets.append(Blanket.new(Rect2i(0, 0, 2, 2), 3, true))
	src.place(Rect2i(2, 0, 3, 1))
	src.place(Rect2i(0, 2, 3, 2))
	src.place(Rect2i(3, 1, 2, 2))

	var saved_dict: Dictionary = src.to_dict()
	_check(saved_dict.has("blankets") and saved_dict["blankets"] is Array, "to_dict returns {'blankets': [...]}")

	# Verify exact keys for non-fixed entries
	var raw_list: Array = saved_dict["blankets"] as Array
	var non_fixed_keys_ok: bool = true
	for item: Variant in raw_list:
		var entry: Dictionary = item as Dictionary
		if not entry.has("x") or not entry.has("y") or not entry.has("w") or not entry.has("h") or not entry.has("c"):
			non_fixed_keys_ok = false
	_check(non_fixed_keys_ok, "to_dict blanket entries contain x, y, w, h, c keys")

	# Full JSON round trip (converts ints to floats like SaveManager does)
	var json_text: String = JSON.stringify(saved_dict)
	var parsed: Variant = JSON.parse_string(json_text)
	_check(parsed is Dictionary, "BoardState save dict serializes and parses cleanly as JSON")

	var dst: BoardState = BoardState.new(lvl)
	var load_emits: Array[int] = [0]
	dst.changed.connect(func() -> void: load_emits[0] += 1)
	dst.load_dict(parsed as Dictionary)

	_check(load_emits[0] == 1, "load_dict emits changed once")
	_check(dst.blankets.size() == src.blankets.size(), "load_dict restores exact blanket count")
	_check(dst.covered_count() == src.covered_count(), "load_dict restores exact covered_count")

	var exact_match: bool = dst.blankets.size() == src.blankets.size()
	if exact_match:
		for i: int in range(src.blankets.size()):
			var a: Blanket = src.blankets[i]
			var b: Blanket = dst.blankets[i]
			if a.rect != b.rect or a.color_index != b.color_index or a.fixed != b.fixed:
				exact_match = false
	_check(exact_match, "BoardState to_dict/JSON/load_dict round trip preserves rect, color_index, and fixed")

	# load_dict ignores invalid/non-playable/overlapping entries safely
	var dirty: BoardState = BoardState.new(lvl)
	dirty.load_dict({
		"blankets": [
			{"x": 0, "y": 0, "w": 2, "h": 1, "c": 2},
			{"x": 2, "y": 1, "w": 1, "h": 1, "c": 1}, # obstacle -> ignored
			{"x": 4, "y": 3, "w": 1, "h": 1, "c": 1}, # void -> ignored
			{"x": 1, "y": 0, "w": 2, "h": 1, "c": 4}, # overlaps first -> ignored
			{"x": 0, "y": 2, "w": 0, "h": 2, "c": 0}, # zero width -> ignored
		],
	})
	_check(
		dirty.blankets.size() == 1 and dirty.blankets[0].rect == Rect2i(0, 0, 2, 1) and dirty.blankets[0].color_index == 2,
		"load_dict safely ignores invalid, non-playable, and overlapping blanket entries"
	)


func _check(condition: bool, label: String) -> void:
	if condition:
		_passed += 1
		print("PASS: %s" % label)
	else:
		_failed += 1
		print("FAIL: %s" % label)


func _finish() -> void:
	print("Model tests finished: %d passed, %d failed" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)
