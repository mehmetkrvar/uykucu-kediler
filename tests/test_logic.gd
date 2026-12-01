extends SceneTree

## Day 7: LogicSolver, LogicResult, Difficulty and the BoringFilter "corner" code.
## godot --headless --path . --script res://tests/test_logic.gd

const KIND_FILES: Array[String] = [
	"box", "long", "twin", "kitten", "grumpy", "social", "window", "sleepy", "mystery", "mirror", "mixed",
]

const T := LogicSolver.Tech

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
	_test_result_shape()
	_test_techniques()
	_test_stored_levels()
	_test_handmade_difficulty()
	_test_ambiguous_board()
	_test_lookahead_board()
	_test_determinism()
	_test_tier_for_score()
	_test_corner()
	_test_tiers_grow_with_size()
	_test_timing()
	print("Logic tests finished: %d passed, %d failed" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


# ---------------------------------------------------------------------------
# Small hand-built boards, one per technique
# ---------------------------------------------------------------------------

## Builds a level from rows, cats [x, y, n, kind, group] and solution [x, y, w, h].
func _board(rows: Array, cats: Array, solution: Array) -> LevelData:
	var cat_dicts: Array = []
	for c: Array in cats:
		cat_dicts.append({"x": c[0], "y": c[1], "n": c[2], "kind": c[3] if c.size() > 3 else "normal",
			"group": c[4] if c.size() > 4 else 0})
	var sol: Array = []
	for r: Array in solution:
		sol.append({"x": r[0], "y": r[1], "w": r[2], "h": r[3]})
	var d: Dictionary = {"id": "test", "width": (rows[0] as String).length(), "height": rows.size(),
		"rows": rows, "cats": cat_dicts, "solution": sol}
	return LevelData.from_dict(d)


func _technique_boards() -> Array:
	# [name, tech, allow_lookahead, level]
	return [
		["single candidate", T.SINGLE_CANDIDATE, false, _board(
			["..."], [[0, 0, 1], [2, 0, 2]], [[0, 0, 1, 1], [1, 0, 2, 1]])],
		["single owner", T.SINGLE_OWNER, false, _board(
			["....", "....", "....", "...."], [[2, 3, 8], [0, 2, 8]],
			[[2, 0, 2, 4], [0, 0, 2, 4]])],
		["overlap", T.OVERLAP, false, _board(
			["....", "....", "....", "...."],
			[[3, 2, 4], [1, 3, 3], [0, 1, 4], [3, 1, 2], [2, 0, 3]],
			[[2, 2, 2, 2], [1, 1, 1, 3], [0, 0, 1, 4], [2, 1, 2, 1], [1, 0, 3, 1]])],
		["dead cell", T.DEAD_CELL, false, _board(
			[".....", ".....", ".....", ".....", "....."],
			[[1, 4, 3], [4, 4, 4], [1, 3, 6], [2, 1, 4], [3, 0, 3], [4, 2, 3], [1, 0, 2]],
			[[0, 4, 3, 1], [3, 3, 2, 2], [0, 1, 2, 3], [2, 0, 1, 4], [3, 0, 1, 3], [4, 0, 1, 3], [0, 0, 2, 1]])],
		["pair rule (twin)", T.PAIR_RULE, false, _board(
			["...", "...", "..."],
			[[2, 1, 3], [0, 0, 2, "twin", 1], [0, 1, 2, "twin", 1], [1, 2, 2]],
			[[2, 0, 1, 3], [0, 0, 2, 1], [0, 1, 2, 1], [0, 2, 2, 1]])],
		["pair rule (kitten)", T.PAIR_RULE, false, _board(
			["....", "....", "...."],
			[[3, 0, 3, "kitten", 1], [1, 1, 6, "mother", 1], [2, 0, 3]],
			[[3, 0, 1, 3], [0, 1, 3, 2], [0, 0, 3, 1]])],
		["pair rule (mirror)", T.PAIR_RULE, false, _board(
			["....", "....", "...."],
			[[0, 1, 4, "mirror", 1], [2, 2, 4, "mirror", 1], [0, 0, 4]],
			[[0, 1, 2, 2], [2, 1, 2, 2], [0, 0, 4, 1]])],
		["neighbour rule (grumpy)", T.NEIGHBOUR_RULE, false, _board(
			["...", "...", "..."],
			[[0, 0, 2], [2, 1, 2], [1, 1, 2], [2, 2, 3, "grumpy"]],
			[[0, 0, 2, 1], [2, 0, 1, 2], [0, 1, 2, 1], [0, 2, 3, 1]])],
		["neighbour rule (social)", T.NEIGHBOUR_RULE, false, _board(
			["....", "....", "...."],
			[[1, 2, 6, "social"], [3, 2, 2], [3, 1, 2], [2, 0, 2]],
			[[0, 0, 2, 3], [2, 2, 2, 1], [2, 1, 2, 1], [2, 0, 2, 1]])],
		["neighbour rule (mystery area)", T.NEIGHBOUR_RULE, false, _board(
			["...", "...", "...", "..."],
			[[2, 0, 4, "mystery"], [0, 2, 3], [2, 2, 2], [1, 3, 3, "mystery"]],
			[[1, 0, 2, 2], [0, 0, 1, 3], [1, 2, 2, 1], [0, 3, 3, 1]])],
		["lookahead", T.LOOKAHEAD, true, _lookahead_board()],
	]


func _lookahead_board() -> LevelData:
	return _board(
		["......", "......", "......", "......", "......"],
		[[0, 0, 2], [2, 1, 4], [3, 2, 3], [5, 3, 8], [0, 2, 4], [2, 3, 3], [3, 3, 2], [1, 4, 2], [5, 4, 2]],
		[[0, 0, 1, 2], [1, 0, 2, 2], [3, 0, 1, 3], [4, 0, 2, 4], [0, 2, 2, 2], [2, 2, 1, 3], [3, 3, 1, 2],
			[0, 4, 2, 1], [4, 4, 2, 1]])


func _test_result_shape() -> void:
	var r: LogicResult = LogicResult.new()
	_check(r.solved == false and r.placements.is_empty() and r.steps.is_empty() and r.max_tech == -1
		and r.lookahead_count == 0 and r.tech_counts.size() == LogicSolver.Tech.size(),
		"LogicResult defaults (tech_counts size = Tech size)")
	_check(LogicSolver.Tech.size() == 7 and T.SINGLE_CANDIDATE == 0 and T.LOOKAHEAD == 6,
		"Tech enum matches contract order")
	var none: LogicResult = LogicSolver.solve(null)
	_check(none != null and not none.solved, "solve(null) returns an unsolved result")
	_check(not bool(Difficulty.measure(null)["solvable"]), "Difficulty.measure(null) is not solvable")


func _test_techniques() -> void:
	for entry: Array in _technique_boards():
		var name: String = entry[0]
		var tech: int = entry[1]
		var allow: bool = entry[2]
		var level: LevelData = entry[3]
		_check(level.validate().is_empty(), "%s: board is valid %s" % [name, str(level.validate())])
		_check(Solver.count_solutions(level, 2) == 1, "%s: board has exactly one solution" % name)
		var r: LogicResult = LogicSolver.solve(level, allow)
		_check(r.solved, "%s: solved by logic" % name)
		_check(r.tech_counts[tech] > 0, "%s: technique %d triggers (counts %s)" % [name, tech, str(r.tech_counts)])
		_check(r.max_tech >= tech, "%s: max_tech %d >= %d" % [name, r.max_tech, tech])
		_check(_same_rects(r.placements, level.solution), "%s: placements equal the stored solution" % name)
		_check(_steps_well_formed(r), "%s: steps are {tech, rect, cat} and match tech_counts" % name)
		if tech != T.LOOKAHEAD:
			_check(r.lookahead_count == 0 and r.tech_counts[T.LOOKAHEAD] == 0, "%s: no lookahead used" % name)


func _steps_well_formed(r: LogicResult) -> bool:
	var counts: PackedInt32Array = PackedInt32Array()
	counts.resize(LogicSolver.Tech.size())
	counts.fill(0)
	var placements: int = 0
	for step: Dictionary in r.steps:
		if not (step.has("tech") and step.has("rect") and step.has("cat")):
			return false
		if not (step["tech"] is int and step["rect"] is Rect2i and step["cat"] is Vector2i):
			return false
		var t: int = step["tech"]
		if t < 0 or t >= counts.size():
			return false
		counts[t] += 1
		if t == T.SINGLE_CANDIDATE:
			placements += 1
	if counts != r.tech_counts:
		return false
	return counts[T.LOOKAHEAD] == r.lookahead_count


# ---------------------------------------------------------------------------
# Stored levels: logic solution == Solver.solve
# ---------------------------------------------------------------------------

func _stored_paths() -> Array[String]:
	var paths: Array[String] = []
	var i: int = 1
	while FileAccess.file_exists("res://levels/handmade/level_%03d.json" % i):
		paths.append("res://levels/handmade/level_%03d.json" % i)
		i += 1
	for s: int in range(1, 7):
		paths.append("res://levels/samples/sample_%02d.json" % s)
	for k: String in KIND_FILES:
		paths.append("res://levels/tests/kinds_%s.json" % k)
	return paths


func _test_stored_levels() -> void:
	for path: String in _stored_paths():
		var level: LevelData = LevelData.load_file(path)
		_check(level != null, "load %s" % path)
		if level == null:
			continue
		var expected: Array[Rect2i] = Solver.solve(level)
		if expected.is_empty():
			print("SKIP: %s has no solution" % path)
			continue
		var r: LogicResult = LogicSolver.solve(level, true)
		_check(r.solved, "%s solved by logic (counts %s, %d ms)" % [path.get_file(), str(r.tech_counts), r.ms])
		_check(_same_rects(r.placements, expected), "%s logic solution equals Solver.solve" % path.get_file())
		var fixed_first: bool = true
		for fi: int in range(level.fixed.size()):
			if fi >= r.placements.size() or not level.fixed.has(r.placements[fi]):
				fixed_first = false
		_check(fixed_first, "%s fixed rects are placed first" % path.get_file())
		var d: Dictionary = Difficulty.measure(level)
		_check(bool(d["solvable"]) and int(d["tier"]) >= 1 and int(d["tier"]) <= 10,
			"%s measure: tier %d score %.1f" % [path.get_file(), int(d["tier"]), float(d["score"])])


func _test_handmade_difficulty() -> void:
	var i: int = 1
	while FileAccess.file_exists("res://levels/handmade/level_%03d.json" % i):
		var level: LevelData = LevelData.load_file("res://levels/handmade/level_%03d.json" % i)
		var r: LogicResult = LogicSolver.solve(level, false)
		_check(r.solved, "handmade %d solvable without lookahead" % i)
		var d: Dictionary = Difficulty.measure(level)
		_check(int(d["tier"]) == 1 and not bool(d["lookahead"]),
			"handmade %d measures T1 (score %.1f)" % [i, float(d["score"])])
		i += 1


func _test_ambiguous_board() -> void:
	# Two solutions: logic must never guess.
	var level: LevelData = _board(["..", ".."], [[0, 0, 2], [1, 1, 2]], [])
	_check(Solver.count_solutions(level, 2) == 2, "ambiguous board has two solutions")
	_check(not LogicSolver.solve(level, false).solved, "ambiguous board unsolved without lookahead")
	_check(not LogicSolver.solve(level, true).solved, "ambiguous board unsolved with lookahead")
	_check(not bool(Difficulty.measure(level)["solvable"]), "ambiguous board measures solvable=false")


func _test_lookahead_board() -> void:
	var level: LevelData = _lookahead_board()
	var r0: LogicResult = LogicSolver.solve(level, false)
	var r1: LogicResult = LogicSolver.solve(level, true)
	_check(not r0.solved and r0.lookahead_count == 0, "lookahead board unsolved with allow_lookahead=false")
	_check(r1.solved and r1.lookahead_count > 0 and r1.max_tech == T.LOOKAHEAD,
		"lookahead board solved with allow_lookahead=true (%d lookahead steps)" % r1.lookahead_count)
	var d: Dictionary = Difficulty.measure(level)
	_check(bool(d["solvable"]) and bool(d["lookahead"]) and int(d["tier"]) >= 7,
		"lookahead board measures lookahead=true and tier %d >= 7" % int(d["tier"]))


# ---------------------------------------------------------------------------
# Determinism
# ---------------------------------------------------------------------------

func _test_determinism() -> void:
	var levels: Array[LevelData] = [_lookahead_board(), LevelData.load_file("res://levels/tests/kinds_mixed.json")]
	var gen: LevelData = _generate(10, 10, 4242, 7, 6)
	if gen != null:
		levels.append(gen)
	for level: LevelData in levels:
		var a: LogicResult = LogicSolver.solve(level, true)
		var copy: LevelData = LevelData.from_dict(level.to_dict())
		var b: LogicResult = LogicSolver.solve(copy, true)
		var same: bool = a.solved == b.solved and a.placements == b.placements \
			and a.tech_counts == b.tech_counts and a.steps.size() == b.steps.size() \
			and a.max_tech == b.max_tech and a.lookahead_count == b.lookahead_count
		if same:
			for i: int in range(a.steps.size()):
				if a.steps[i]["tech"] != b.steps[i]["tech"] or a.steps[i]["rect"] != b.steps[i]["rect"] \
						or a.steps[i]["cat"] != b.steps[i]["cat"]:
					same = false
					break
		_check(same, "deterministic trace for %dx%d level" % [level.width, level.height])
		var da: Dictionary = Difficulty.measure(level)
		var db: Dictionary = Difficulty.measure(copy)
		_check(is_equal_approx(float(da["score"]), float(db["score"])) and da["tier"] == db["tier"]
			and is_equal_approx(float(da["corner"]), float(db["corner"])),
			"deterministic difficulty for %dx%d level" % [level.width, level.height])


# ---------------------------------------------------------------------------
# Difficulty
# ---------------------------------------------------------------------------

func _test_tier_for_score() -> void:
	_check(Difficulty.tier_for_score(0.0) == 1, "tier_for_score(0) == 1")
	_check(Difficulty.tier_for_score(1e9) == 10, "tier_for_score(huge) == 10")
	var prev: int = 1
	var monotonic: bool = true
	var seen: Dictionary = {}
	for i: int in range(0, 600):
		var t: int = Difficulty.tier_for_score(float(i))
		if t < prev:
			monotonic = false
		prev = t
		seen[t] = true
	_check(monotonic and seen.size() == 10, "tier_for_score is monotonic and reaches all 10 tiers")
	var keys: Array[String] = ["solvable", "lookahead", "score", "tier", "steps", "max_tech", "corner", "ms"]
	var d: Dictionary = Difficulty.measure(LevelData.load_file("res://levels/handmade/level_001.json"))
	var has_all: bool = true
	for k: String in keys:
		if not d.has(k):
			has_all = false
	_check(has_all, "measure returns every contract key")


func _test_corner() -> void:
	# Hand-built: a 4x7 board that needs 3 OVERLAP + 1 DEAD_CELL steps in the
	# top-left quadrant of an 8x14 board; every other cell is a one-cell cat.
	var region_cats: Array = [[0, 0, 6], [3, 0, 2], [1, 2, 4], [2, 2, 2], [3, 3, 4], [1, 5, 6], [0, 6, 4]]
	var region_sol: Array = [[0, 0, 3, 2], [3, 0, 1, 2], [0, 2, 2, 2], [2, 2, 1, 2], [3, 2, 1, 4], [0, 4, 3, 2],
		[0, 6, 4, 1]]
	var rows: Array = []
	for y: int in range(14):
		rows.append("........")
	var cats: Array = region_cats.duplicate(true)
	var sol: Array = region_sol.duplicate(true)
	for y: int in range(14):
		for x: int in range(8):
			if x < 4 and y < 7:
				continue
			cats.append([x, y, 1])
			sol.append([x, y, 1, 1])
	var level: LevelData = _board(rows, cats, sol)
	_check(level.validate().is_empty(), "corner board is valid")
	var r: LogicResult = LogicSolver.solve(level, false)
	_check(r.solved and _same_rects(r.placements, level.solution), "corner board solved by logic")
	var corner: float = Difficulty.corner_share(level)
	_check(is_equal_approx(corner, 1.0), "corner share is 1.0 (got %.2f)" % corner)
	_check(is_equal_approx(float(Difficulty.measure(level)["corner"]), corner), "measure reports the same corner")
	level.tier = 3
	_check(BoringFilter.reasons(level).has("corner"), "BoringFilter: tier 3 + corner 1.0 -> \"corner\"")
	level.tier = 2
	_check(not BoringFilter.reasons(level).has("corner"), "BoringFilter: tier 2 never reports \"corner\"")

	# Spread out / too few non-trivial steps -> no corner.
	var spread: LogicResult = LogicResult.new()
	var probe: LevelData = _board(["........", "........", "........", "........"], [[0, 0, 32]], [])
	for p: Vector2i in [Vector2i(0, 0), Vector2i(7, 0), Vector2i(0, 3), Vector2i(7, 3), Vector2i(1, 1)]:
		spread.steps.append({"tech": T.OVERLAP, "rect": Rect2i(p, Vector2i.ONE), "cat": p})
	_check(is_equal_approx(Difficulty.corner_of(probe, spread), 0.4), "corner_of spread steps = 0.4")
	var few: LogicResult = LogicResult.new()
	for i: int in range(3):
		few.steps.append({"tech": T.DEAD_CELL, "rect": Rect2i(0, 0, 1, 1), "cat": Vector2i(0, 0)})
	few.steps.append({"tech": T.SINGLE_OWNER, "rect": Rect2i(0, 0, 1, 1), "cat": Vector2i(0, 0)})
	_check(is_equal_approx(Difficulty.corner_of(probe, few), 0.0),
		"corner_of ignores trivial steps and needs %d non-trivial ones" % Difficulty.CORNER_MIN_STEPS)
	var mixed_codes: PackedStringArray = BoringFilter.reasons(LevelData.load_file("res://levels/tests/kinds_mixed.json"))
	_check(not mixed_codes.has("corner"), "kinds_mixed (tier 3) has no corner code (codes %s)" % str(mixed_codes))


func _test_tiers_grow_with_size() -> void:
	# size -> generator tier param (affects only the boring filter), obstacles
	var sizes: Array[Vector4i] = [
		Vector4i(5, 5, 1, 0), Vector4i(7, 8, 3, 4), Vector4i(9, 10, 6, 6), Vector4i(10, 12, 8, 6),
		Vector4i(12, 16, 10, 6),
	]
	var prev_avg: float = 0.0
	var growing: bool = true
	var summary: PackedStringArray = PackedStringArray()
	for sz: Vector4i in sizes:
		var total: int = 0
		var count: int = 0
		for sd: int in range(1, 6):
			var level: LevelData = _generate(sz.x, sz.y, sd * 101 + sz.x * 7 + sz.y, sz.z, sz.w)
			if level == null:
				continue
			var d: Dictionary = Difficulty.measure(level)
			_check(bool(d["solvable"]), "generated %dx%d seed %d is logic-solvable" % [sz.x, sz.y, sd])
			if sz.z >= 3:
				_check(float(d["corner"]) <= BoringFilter.CORNER_RATIO + 1e-6,
					"generated %dx%d seed %d (tier %d) passed the corner rule" % [sz.x, sz.y, sd, sz.z])
			total += int(d["tier"])
			count += 1
		_check(count >= 3, "generated enough %dx%d levels (%d)" % [sz.x, sz.y, count])
		var avg: float = float(total) / float(maxi(count, 1))
		summary.append("%dx%d: %.1f" % [sz.x, sz.y, avg])
		if avg <= prev_avg:
			growing = false
		prev_avg = avg
	_check(growing, "average tier grows with board size (%s)" % ", ".join(summary))


# ---------------------------------------------------------------------------
# Timing (targets: 10x10 < 100 ms, 12x16 < 500 ms; fail only above 3x)
# ---------------------------------------------------------------------------

func _test_timing() -> void:
	var cases: Array[Vector3i] = [Vector3i(10, 10, 100), Vector3i(12, 16, 500)]
	for c: Vector3i in cases:
		var worst: int = 0
		var solved_all: bool = true
		for sd: int in range(1, 4):
			var level: LevelData = _generate(c.x, c.y, 9000 + sd * 13 + c.x, 7, 6)
			if level == null:
				continue
			var t0: int = Time.get_ticks_usec()
			var r: LogicResult = LogicSolver.solve(level, true)
			var ms: int = int((Time.get_ticks_usec() - t0) / 1000.0)
			solved_all = solved_all and r.solved
			worst = maxi(worst, ms)
		print("INFO: LogicSolver %dx%d worst %d ms (target %d ms)" % [c.x, c.y, worst, c.z])
		_check(solved_all, "timing levels %dx%d solved" % [c.x, c.y])
		_check(worst <= c.z * 3, "LogicSolver %dx%d worst %d ms <= %d ms (3x target)" % [c.x, c.y, worst, c.z * 3])


# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------

func _generate(w: int, h: int, seed_value: int, tier: int, obstacles: int) -> LevelData:
	var p: GenParams = GenParams.new()
	p.seed = seed_value
	p.width = w
	p.height = h
	p.tier = tier
	p.obstacles = obstacles
	return LevelGenerator.generate(p)


func _same_rects(a: Array[Rect2i], b: Array[Rect2i]) -> bool:
	if a.size() != b.size():
		return false
	for r: Rect2i in a:
		if not b.has(r):
			return false
	return true


func _check(condition: bool, label: String) -> void:
	if condition:
		_passed += 1
		print("PASS: %s" % label)
	else:
		_failed += 1
		print("FAIL: %s" % label)
