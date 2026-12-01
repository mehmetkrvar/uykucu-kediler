extends SceneTree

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
	_test_handmade_levels()
	_test_sample_levels()
	_test_level_repository()
	_test_solver_unit_cases()
	print("Level tests finished: %d passed, %d failed" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _test_handmade_levels() -> void:
	var specs: Array[Dictionary] = [
		{"index": 1, "id": "handmade_001", "w": 3, "h": 3},
		{"index": 2, "id": "handmade_002", "w": 4, "h": 4},
		{"index": 3, "id": "handmade_003", "w": 4, "h": 4},
		{"index": 4, "id": "handmade_004", "w": 5, "h": 5},
		{"index": 5, "id": "handmade_005", "w": 5, "h": 5},
	]

	for spec: Dictionary in specs:
		var idx: int = int(spec["index"])
		var expected_id: String = str(spec["id"])
		var path: String = "res://levels/handmade/level_%03d.json" % idx
		var level: LevelData = LevelData.load_file(path)
		_check(level != null, "Load handmade %s" % path)
		if level == null:
			continue

		_check(
			level.id == expected_id and level.width == int(spec["w"]) and level.height == int(spec["h"]) and level.tier == 1,
			"Handmade %s metadata (%dx%d, tier 1)" % [expected_id, level.width, level.height]
		)

		var errs: PackedStringArray = level.validate()
		_check(errs.is_empty(), "Handmade %s validate() has no errors (%s)" % [expected_id, "; ".join(errs)])
		_check(not level.solution.is_empty(), "Handmade %s includes stored solution" % expected_id)

		var sol_count: int = Solver.count_solutions(level, 2)
		_check(sol_count == 1, "Handmade %s has unique solution (count=%d)" % [expected_id, sol_count])

		var solved: Array[Rect2i] = Solver.solve(level)
		_check(_rect_sets_equal(solved, level.solution), "Handmade %s solve() equals stored solution as a set" % expected_id)

		if idx == 1:
			var all_three: bool = level.cats.size() == 3
			for cat: CatData in level.cats:
				if cat.number != 3:
					all_three = false
			_check(all_three, "Handmade level 1 has 3 cats of area 3")
		elif idx == 2:
			var nums: Dictionary[int, bool] = {}
			for cat: CatData in level.cats:
				nums[cat.number] = true
			_check(nums.size() >= 3, "Handmade level 2 has varied cat numbers")
		elif idx == 3:
			var has_one: bool = false
			for cat: CatData in level.cats:
				if cat.number == 1:
					has_one = true
			_check(has_one, "Handmade level 3 includes a cat with number 1")


func _test_sample_levels() -> void:
	var specs: Array[Dictionary] = [
		{"index": 1, "id": "sample_01", "w": 5, "h": 5, "obs": 0},
		{"index": 2, "id": "sample_02", "w": 6, "h": 6, "obs": 0},
		{"index": 3, "id": "sample_03", "w": 6, "h": 6, "obs": 0},
		{"index": 4, "id": "sample_04", "w": 6, "h": 7, "obs": 3},
		{"index": 5, "id": "sample_05", "w": 7, "h": 7, "obs": 0},
		{"index": 6, "id": "sample_06", "w": 7, "h": 7, "obs": 4},
	]

	for spec: Dictionary in specs:
		var idx: int = int(spec["index"])
		var expected_id: String = str(spec["id"])
		var path: String = "res://levels/samples/sample_%02d.json" % idx
		var level: LevelData = LevelData.load_file(path)
		_check(level != null, "Load sample %s" % path)
		if level == null:
			continue

		var obs_count: int = _count_obstacles(level)
		_check(
			level.id == expected_id
			and level.width == int(spec["w"])
			and level.height == int(spec["h"])
			and obs_count == int(spec["obs"]),
			"Sample %s metadata (%dx%d, obstacles=%d)" % [expected_id, level.width, level.height, obs_count]
		)

		var errs: PackedStringArray = level.validate()
		_check(errs.is_empty(), "Sample %s validate() has no errors (%s)" % [expected_id, "; ".join(errs)])
		_check(not level.solution.is_empty(), "Sample %s includes stored solution" % expected_id)

		var areas_ok: bool = true
		for r: Rect2i in level.solution:
			var area: int = r.size.x * r.size.y
			if area < 2 or area > 9:
				areas_ok = false
		_check(areas_ok, "Sample %s solution areas all within 2..9" % expected_id)

		var t0: int = Time.get_ticks_msec()
		var sol_count: int = Solver.count_solutions(level, 2)
		var elapsed_ms: int = Time.get_ticks_msec() - t0
		_check(sol_count == 1, "Sample %s has unique solution (count=%d, %dms)" % [expected_id, sol_count, elapsed_ms])
		_check(elapsed_ms < 500, "Sample %s solves well under a second (%dms)" % [expected_id, elapsed_ms])

		var solved: Array[Rect2i] = Solver.solve(level)
		_check(_rect_sets_equal(solved, level.solution), "Sample %s solve() equals stored solution as a set" % expected_id)


func _test_level_repository() -> void:
	_check(LevelRepository.handmade_count() == 5, "LevelRepository.handmade_count() == 5")

	var expected_ids: Array[String] = [
		"handmade_001",
		"handmade_002",
		"handmade_003",
		"handmade_004",
		"handmade_005",
		"sample_01",
		"sample_02",
		"sample_03",
		"sample_04",
		"sample_05",
		"sample_06",
		"sample_01",
	]

	for i: int in range(expected_ids.size()):
		var level_num: int = i + 1
		var expected_id: String = expected_ids[i]
		var level: LevelData = LevelRepository.load_level(level_num)
		_check(
			level != null and level.id == expected_id,
			"LevelRepository.load_level(%d) returns %s (got %s)"
			% [level_num, expected_id, level.id if level != null else "null"]
		)


func _test_solver_unit_cases() -> void:
	# 1) Ambiguous 3x3 board with diagonal cats (2 solutions: all rows or all cols)
	var ambiguous: LevelData = LevelData.from_dict({
		"id": "test_ambiguous",
		"width": 3,
		"height": 3,
		"rows": ["...", "...", "..."],
		"cats": [
			{"x": 0, "y": 0, "n": 3},
			{"x": 1, "y": 1, "n": 3},
			{"x": 2, "y": 2, "n": 3},
		],
	})
	_check(Solver.count_solutions(ambiguous, 2) == 2, "Solver.count_solutions detects multiple solutions (2)")

	# 2) Unsolvable board (cats sum matches playable cells but geometry cannot tile)
	var unsolvable: LevelData = LevelData.from_dict({
		"id": "test_unsolvable",
		"width": 3,
		"height": 3,
		"rows": ["...", ".#.", "..."],
		"cats": [
			{"x": 0, "y": 0, "n": 4},
			{"x": 2, "y": 2, "n": 4},
		],
	})
	_check(Solver.count_solutions(unsolvable, 2) == 0, "Solver.count_solutions returns 0 for unsolvable board")
	_check(Solver.solve(unsolvable).is_empty(), "Solver.solve returns empty array for unsolvable board")

	# 3) Candidates with void, obstacle, and another cat
	var shaped: LevelData = LevelData.from_dict({
		"id": "test_shaped",
		"width": 4,
		"height": 3,
		"rows": [
			"_...",
			"..#.",
			"....",
		],
		"cats": [
			{"x": 1, "y": 1, "n": 2},
			{"x": 1, "y": 2, "n": 3},
			{"x": 2, "y": 0, "n": 2},
			{"x": 3, "y": 0, "n": 3},
		],
	})
	var cands0: Array[Rect2i] = Solver.candidates(shaped, shaped.cats[0])
	var expected_cands0: Array[Rect2i] = [
		Rect2i(0, 1, 2, 1),
		Rect2i(1, 0, 1, 2),
	]
	_check(_rect_sets_equal(cands0, expected_cands0), "Solver.candidates respects void, obstacle, and other cats")
	_check(Solver.count_solutions(shaped, 2) == 1, "Solver handles shaped board with void and obstacle")


func _count_obstacles(level: LevelData) -> int:
	var count: int = 0
	for y: int in range(level.height):
		for x: int in range(level.width):
			if level.cell(Vector2i(x, y)) == LevelData.CELL_OBSTACLE:
				count += 1
	return count


func _rect_sets_equal(a: Array[Rect2i], b: Array[Rect2i]) -> bool:
	if a.size() != b.size():
		return false
	var seen_a: Dictionary[Rect2i, bool] = {}
	for r: Rect2i in a:
		if seen_a.has(r):
			return false
		seen_a[r] = true
	for r: Rect2i in b:
		if not seen_a.has(r):
			return false
	return true


func _check(condition: bool, label: String) -> void:
	if condition:
		_passed += 1
		print("PASS: %s" % label)
	else:
		_failed += 1
		print("FAIL: %s" % label)
