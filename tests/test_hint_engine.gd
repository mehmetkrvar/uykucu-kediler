extends SceneTree

## Day 12: LogicSolver.solve_from and HintEngine headless tests.
## Run: godot --headless --path . --script res://tests/test_hint_engine.gd

const HintEngineScript = preload("res://scripts/core/hint_engine.gd")

const KIND_FILES: Array[String] = [
	"box",
	"long",
	"twin",
	"kitten",
	"grumpy",
	"social",
	"window",
	"sleepy",
	"mystery",
	"mirror",
	"mixed",
]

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
	_test_text_key_for()
	_test_solve_from_empty_equals_solve()
	_test_solve_from_partial()
	_test_wrong_blanket_priority_and_row_major()
	_test_fixed_sleepy_never_wrong()
	_test_none_on_solved_and_null()
	_test_step_techniques_and_fallback()
	_test_solve_all_stored_levels_by_hints()
	_test_solve_generated_levels_by_hints()
	print("Hint engine tests finished: %d passed, %d failed" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


# ---------------------------------------------------------------------------
# text_key_for and enum checks
# ---------------------------------------------------------------------------

func _test_text_key_for() -> void:
	_check(
		HintEngineScript.Kind.NONE == 0
		and HintEngineScript.Kind.WRONG_BLANKET == 1
		and HintEngineScript.Kind.STEP == 2,
		"HintEngine.Kind enum matches contract order"
	)
	_check(LogicSolver.Tech.size() == 7, "LogicSolver.Tech has 7 techniques")
	_check(
		HintEngineScript.text_key_for(LogicSolver.Tech.SINGLE_CANDIDATE) == "HINT_SINGLE",
		"text_key_for(SINGLE_CANDIDATE) == HINT_SINGLE"
	)
	_check(
		HintEngineScript.text_key_for(LogicSolver.Tech.SINGLE_OWNER) == "HINT_OWNER",
		"text_key_for(SINGLE_OWNER) == HINT_OWNER"
	)
	_check(
		HintEngineScript.text_key_for(LogicSolver.Tech.OVERLAP) == "HINT_OVERLAP",
		"text_key_for(OVERLAP) == HINT_OVERLAP"
	)
	_check(
		HintEngineScript.text_key_for(LogicSolver.Tech.DEAD_CELL) == "HINT_DEAD_END",
		"text_key_for(DEAD_CELL) == HINT_DEAD_END"
	)
	_check(
		HintEngineScript.text_key_for(LogicSolver.Tech.PAIR_RULE) == "HINT_RULE",
		"text_key_for(PAIR_RULE) == HINT_RULE"
	)
	_check(
		HintEngineScript.text_key_for(LogicSolver.Tech.NEIGHBOUR_RULE) == "HINT_RULE",
		"text_key_for(NEIGHBOUR_RULE) == HINT_RULE"
	)
	_check(
		HintEngineScript.text_key_for(LogicSolver.Tech.LOOKAHEAD) == "HINT_LOOKAHEAD",
		"text_key_for(LOOKAHEAD) == HINT_LOOKAHEAD"
	)


# ---------------------------------------------------------------------------
# LogicSolver.solve_from
# ---------------------------------------------------------------------------

func _test_solve_from_empty_equals_solve() -> void:
	var empty: Array[Rect2i] = []
	var null_res: LogicResult = LogicSolver.solve_from(null, empty, true)
	_check(null_res != null and not null_res.solved, "solve_from(null, []) returns unsolved result")

	var levels: Array[LevelData] = []
	var labels: Array[String] = []
	var paths: Array[String] = [
		"res://levels/handmade/level_005.json",
		"res://levels/samples/sample_01.json",
		"res://levels/tests/kinds_sleepy.json",
		"res://levels/tests/kinds_mixed.json",
		"res://levels/tests/kinds_mystery.json",
	]
	for path: String in paths:
		var lvl: LevelData = LevelData.load_file(path)
		if lvl != null:
			levels.append(lvl)
			labels.append(path.get_file())
	levels.append(_lookahead_board())
	labels.append("lookahead_board")

	for i: int in range(levels.size()):
		var level: LevelData = levels[i]
		var a: LogicResult = LogicSolver.solve(level, true)
		var b: LogicResult = LogicSolver.solve_from(level, empty, true)
		_check(
			_results_equal(a, b),
			"solve_from(%s, []) equals solve()" % labels[i]
		)


func _test_solve_from_partial() -> void:
	var paths: Array[String] = [
		"res://levels/samples/sample_01.json",
		"res://levels/samples/sample_04.json",
		"res://levels/tests/kinds_sleepy.json",
		"res://levels/tests/kinds_mixed.json",
		"res://levels/tests/kinds_twin.json",
		"res://levels/tests/kinds_mystery.json",
	]
	for path: String in paths:
		var level: LevelData = LevelData.load_file(path)
		_check(level != null, "solve_from partial: load %s" % path.get_file())
		if level == null:
			continue
		var non_fixed: Array[Rect2i] = []
		for r: Rect2i in level.solution:
			if not level.fixed.has(r):
				non_fixed.append(r)

		var take_count: int = mini(3, maxi(1, non_fixed.size() - 1))
		var partial: Array[Rect2i] = []
		for i: int in range(take_count):
			partial.append(non_fixed[i])

		var res: LogicResult = LogicSolver.solve_from(level, partial, true)
		var union_rects: Array[Rect2i] = _union_rects(partial, res.placements)
		var no_partial_steps: bool = _no_placement_steps_in(res, partial, level.fixed)
		var expected_remaining: int = non_fixed.size() - take_count
		var actual_place_steps: int = _count_placement_steps(res)
		_check(
			res.solved
			and _same_rect_set(union_rects, level.solution)
			and no_partial_steps
			and actual_place_steps == expected_remaining,
			"solve_from(%s, %d rects) continues cleanly and union == solution" % [path.get_file(), take_count]
		)

		if non_fixed.size() >= 4:
			var tail: Array[Rect2i] = []
			for i: int in range(non_fixed.size() - 2, non_fixed.size()):
				tail.append(non_fixed[i])
			var tail_res: LogicResult = LogicSolver.solve_from(level, tail, true)
			var tail_union: Array[Rect2i] = _union_rects(tail, tail_res.placements)
			_check(
				tail_res.solved
				and _same_rect_set(tail_union, level.solution)
				and _no_placement_steps_in(tail_res, tail, level.fixed),
				"solve_from(%s, tail 2 rects) continues cleanly and union == solution" % path.get_file()
			)

	# Passing fixed rects explicitly inside placed (SLEEPY level) succeeds without duplicate steps.
	var sleepy_lvl: LevelData = LevelData.load_file("res://levels/tests/kinds_sleepy.json")
	if sleepy_lvl != null:
		var with_fixed: Array[Rect2i] = []
		for fr: Rect2i in sleepy_lvl.fixed:
			with_fixed.append(fr)
		for r: Rect2i in sleepy_lvl.solution:
			if not sleepy_lvl.fixed.has(r):
				with_fixed.append(r)
				break
		var sr: LogicResult = LogicSolver.solve_from(sleepy_lvl, with_fixed, true)
		var s_union: Array[Rect2i] = _union_rects(with_fixed, sr.placements)
		_check(
			sr.solved
			and _same_rect_set(s_union, sleepy_lvl.solution)
			and _no_placement_steps_in(sr, with_fixed, sleepy_lvl.fixed),
			"solve_from(kinds_sleepy, fixed + 1 rect) handles fixed rects cleanly"
		)

	# Passing the full solution produces solved=true with zero steps.
	var sample1: LevelData = LevelData.load_file("res://levels/samples/sample_01.json")
	if sample1 != null:
		var all_rects: Array[Rect2i] = []
		for r: Rect2i in sample1.solution:
			all_rects.append(r)
		var full_res: LogicResult = LogicSolver.solve_from(sample1, all_rects, true)
		var full_union: Array[Rect2i] = _union_rects(all_rects, full_res.placements)
		_check(
			full_res.solved
			and full_res.steps.is_empty()
			and full_res.max_tech == -1
			and _same_rect_set(full_union, sample1.solution),
			"solve_from with full solution returns solved with zero steps"
		)

		# Conflicting / wrong rect in placed returns solved=false.
		var bad_rects: Array[Rect2i] = [Rect2i(0, 0, 1, 1)]
		var bad_res: LogicResult = LogicSolver.solve_from(sample1, bad_rects, true)
		_check(not bad_res.solved, "solve_from with invalid rect returns solved=false")


# ---------------------------------------------------------------------------
# HintEngine: WRONG_BLANKET priority and row-major ordering
# ---------------------------------------------------------------------------

func _test_wrong_blanket_priority_and_row_major() -> void:
	var level: LevelData = LevelData.load_file("res://levels/samples/sample_01.json")
	_check(level != null, "wrong blanket test: load sample_01.json")
	if level == null:
		return

	var state: BoardState = BoardState.new(level)
	# Two correct blankets: (0,0,2,2) and (0,2,1,3).
	state.place(Rect2i(0, 0, 2, 2))
	state.place(Rect2i(0, 2, 1, 3))

	# Three disjoint wrong blankets placed in reverse row-major order:
	#   A: (3,4,1,1) -> row 4, col 3 (contains cat (3,4))
	#   B: (4,0,1,2) -> row 0, col 4 (contains cat (4,1))
	#   C: (2,0,2,1) -> row 0, col 2 (no cat inside -> cat falls back to rect.position)
	state.place(Rect2i(3, 4, 1, 1))
	state.place(Rect2i(4, 0, 1, 2))
	state.place(Rect2i(2, 0, 2, 1))

	var h1: Dictionary = HintEngineScript.next_hint(state)
	_check(
		int(h1["kind"]) == HintEngineScript.Kind.WRONG_BLANKET
		and (h1["rect"] as Rect2i) == Rect2i(2, 0, 2, 1)
		and (h1["cat"] as Vector2i) == Vector2i(2, 0)
		and int(h1["tech"]) == -1
		and str(h1["text_key"]) == "HINT_WRONG",
		"WRONG_BLANKET picks first row-major (2,0,2,1) even with correct blankets; no-cat uses rect.position"
	)

	state.remove(state.blanket_at(Vector2i(2, 0)))
	var h2: Dictionary = HintEngineScript.next_hint(state)
	_check(
		int(h2["kind"]) == HintEngineScript.Kind.WRONG_BLANKET
		and (h2["rect"] as Rect2i) == Rect2i(4, 0, 1, 2)
		and (h2["cat"] as Vector2i) == Vector2i(4, 1)
		and int(h2["tech"]) == -1
		and str(h2["text_key"]) == "HINT_WRONG",
		"WRONG_BLANKET picks next row-major (4,0,1,2) with cat (4,1)"
	)

	state.remove(state.blanket_at(Vector2i(4, 0)))
	var h3: Dictionary = HintEngineScript.next_hint(state)
	_check(
		int(h3["kind"]) == HintEngineScript.Kind.WRONG_BLANKET
		and (h3["rect"] as Rect2i) == Rect2i(3, 4, 1, 1)
		and (h3["cat"] as Vector2i) == Vector2i(3, 4)
		and int(h3["tech"]) == -1
		and str(h3["text_key"]) == "HINT_WRONG",
		"WRONG_BLANKET picks remaining wrong blanket (3,4,1,1) with cat (3,4)"
	)

	# Removing the last wrong blanket leaves only the 2 correct ones -> next hint is STEP.
	state.remove(state.blanket_at(Vector2i(3, 4)))
	var h4: Dictionary = HintEngineScript.next_hint(state)
	var h4_cat: Vector2i = h4["cat"] as Vector2i
	var h4_rect: Rect2i = h4["rect"] as Rect2i
	_check(
		int(h4["kind"]) == HintEngineScript.Kind.STEP
		and state.blanket_at(h4_cat) == null
		and h4_rect.has_point(h4_cat)
		and level.solution.has(h4_rect)
		and str(h4["text_key"]) == HintEngineScript.text_key_for(int(h4["tech"])),
		"After lifting wrong blankets, STEP targets an uncovered cat with its solution rect"
	)

	# Locally OK blanket (right area, 1 cat) that does not match the solution is still WRONG_BLANKET.
	var state_local_ok: BoardState = BoardState.new(level)
	state_local_ok.place(Rect2i(3, 2, 2, 1)) # cat (3,2) n=2, but solution is (3,2,1,2)
	var b_local: Blanket = state_local_ok.blanket_at(Vector2i(3, 2))
	var h_local: Dictionary = HintEngineScript.next_hint(state_local_ok)
	_check(
		b_local != null
		and RuleChecker.blanket_verdict(state_local_ok, b_local) == RuleChecker.Verdict.OK
		and int(h_local["kind"]) == HintEngineScript.Kind.WRONG_BLANKET
		and (h_local["rect"] as Rect2i) == Rect2i(3, 2, 2, 1)
		and (h_local["cat"] as Vector2i) == Vector2i(3, 2)
		and str(h_local["text_key"]) == "HINT_WRONG",
		"Locally valid blanket not matching solution is reported as WRONG_BLANKET"
	)

	# Multi-cat wrong blanket reports the first cat inside it (row-major).
	var state_multi: BoardState = BoardState.new(level)
	state_multi.place(Rect2i(0, 1, 3, 1)) # covers cats (0,1) and (2,1)
	var h_multi: Dictionary = HintEngineScript.next_hint(state_multi)
	_check(
		int(h_multi["kind"]) == HintEngineScript.Kind.WRONG_BLANKET
		and (h_multi["rect"] as Rect2i) == Rect2i(0, 1, 3, 1)
		and (h_multi["cat"] as Vector2i) == Vector2i(0, 1)
		and str(h_multi["text_key"]) == "HINT_WRONG",
		"Multi-cat WRONG_BLANKET reports its first contained cat (row-major)"
	)

	# Following hints from a messy board (lift on WRONG_BLANKET, place on STEP) solves it.
	var messy: BoardState = BoardState.new(level)
	messy.place(Rect2i(0, 0, 2, 2)) # correct
	messy.place(Rect2i(3, 2, 2, 1)) # wrong
	messy.place(Rect2i(3, 4, 1, 1)) # wrong
	var guard: int = 0
	var lifts: int = 0
	var places: int = 0
	while not RuleChecker.is_solved(messy) and guard < 20:
		guard += 1
		var hm: Dictionary = HintEngineScript.next_hint(messy)
		var k: int = int(hm["kind"])
		var r: Rect2i = hm["rect"] as Rect2i
		if k == HintEngineScript.Kind.WRONG_BLANKET:
			messy.remove(messy.blanket_at(r.position))
			lifts += 1
		elif k == HintEngineScript.Kind.STEP:
			messy.place(r)
			places += 1
		else:
			break
	_check(
		RuleChecker.is_solved(messy) and lifts == 2 and places == 6,
		"Following lift/place hints from a messy board solves it (lifts=%d, places=%d)" % [lifts, places]
	)


# ---------------------------------------------------------------------------
# Fixed (SLEEPY) blankets are never reported as wrong
# ---------------------------------------------------------------------------

func _test_fixed_sleepy_never_wrong() -> void:
	var sleepy_lvl: LevelData = LevelData.load_file("res://levels/tests/kinds_sleepy.json")
	_check(sleepy_lvl != null, "fixed sleepy test: load kinds_sleepy.json")
	if sleepy_lvl != null:
		var state: BoardState = BoardState.new(sleepy_lvl)
		var all_fixed: bool = state.blankets.size() == 2
		for b: Blanket in state.blankets:
			if not b.fixed:
				all_fixed = false
		_check(all_fixed, "kinds_sleepy starts with 2 fixed blankets")

		var h: Dictionary = HintEngineScript.next_hint(state)
		var h_cat: Vector2i = h["cat"] as Vector2i
		var h_rect: Rect2i = h["rect"] as Rect2i
		_check(
			int(h["kind"]) == HintEngineScript.Kind.STEP
			and not sleepy_lvl.fixed.has(h_rect)
			and state.blanket_at(h_cat) == null
			and sleepy_lvl.solution.has(h_rect),
			"kinds_sleepy first hint is STEP on non-sleepy cat, never WRONG_BLANKET"
		)

		# With a wrong non-fixed blanket added, only the non-fixed blanket is flagged.
		state.place(Rect2i(0, 0, 2, 1))
		var hw: Dictionary = HintEngineScript.next_hint(state)
		_check(
			int(hw["kind"]) == HintEngineScript.Kind.WRONG_BLANKET
			and (hw["rect"] as Rect2i) == Rect2i(0, 0, 2, 1),
			"kinds_sleepy flags only the non-fixed wrong blanket, not fixed ones"
		)

	# Even if a fixed blanket does not match level.solution, it must never be reported as wrong.
	var lvl1: LevelData = LevelData.load_file("res://levels/handmade/level_001.json")
	if lvl1 != null:
		var adv_state: BoardState = BoardState.new(lvl1)
		adv_state.blankets.append(Blanket.new(Rect2i(0, 0, 1, 1), 0, true))
		var ha: Dictionary = HintEngineScript.next_hint(adv_state)
		_check(
			int(ha["kind"]) == HintEngineScript.Kind.STEP
			and (ha["cat"] as Vector2i) == Vector2i(0, 1)
			and (ha["rect"] as Rect2i) == Rect2i(0, 1, 3, 1),
			"Fixed blanket not in solution is still never reported as WRONG_BLANKET"
		)


# ---------------------------------------------------------------------------
# NONE on solved board and null inputs
# ---------------------------------------------------------------------------

func _test_none_on_solved_and_null() -> void:
	var h_null: Dictionary = HintEngineScript.next_hint(null)
	_check(
		int(h_null["kind"]) == HintEngineScript.Kind.NONE
		and (h_null["rect"] as Rect2i) == Rect2i()
		and (h_null["cat"] as Vector2i) == Vector2i(-1, -1)
		and int(h_null["tech"]) == -1
		and str(h_null["text_key"]) == "",
		"next_hint(null) returns NONE"
	)

	var h_empty_state: Dictionary = HintEngineScript.next_hint(BoardState.new(null))
	_check(
		int(h_empty_state["kind"]) == HintEngineScript.Kind.NONE,
		"next_hint(BoardState(null)) returns NONE"
	)

	var solved_paths: Array[String] = [
		"res://levels/handmade/level_001.json",
		"res://levels/samples/sample_01.json",
		"res://levels/tests/kinds_sleepy.json",
		"res://levels/tests/kinds_mixed.json",
	]
	for path: String in solved_paths:
		var lvl: LevelData = LevelData.load_file(path)
		if lvl == null:
			continue
		var st: BoardState = BoardState.new(lvl)
		for r: Rect2i in lvl.solution:
			if not lvl.fixed.has(r):
				st.place(r)
		var hs: Dictionary = HintEngineScript.next_hint(st)
		_check(
			RuleChecker.is_solved(st)
			and int(hs["kind"]) == HintEngineScript.Kind.NONE
			and (hs["rect"] as Rect2i) == Rect2i()
			and (hs["cat"] as Vector2i) == Vector2i(-1, -1)
			and int(hs["tech"]) == -1
			and str(hs["text_key"]) == "",
			"next_hint on solved %s returns NONE" % path.get_file()
		)


# ---------------------------------------------------------------------------
# Specific techniques and fallback
# ---------------------------------------------------------------------------

func _test_step_techniques_and_fallback() -> void:
	# 1) SINGLE_CANDIDATE
	var lvl_single: LevelData = _board(
		["..."],
		[[0, 0, 1], [2, 0, 2]],
		[[0, 0, 1, 1], [1, 0, 2, 1]]
	)
	var h_single: Dictionary = HintEngineScript.next_hint(BoardState.new(lvl_single))
	_check(
		int(h_single["kind"]) == HintEngineScript.Kind.STEP
		and (h_single["cat"] as Vector2i) == Vector2i(0, 0)
		and (h_single["rect"] as Rect2i) == Rect2i(0, 0, 1, 1)
		and int(h_single["tech"]) == LogicSolver.Tech.SINGLE_CANDIDATE
		and str(h_single["text_key"]) == "HINT_SINGLE",
		"SINGLE_CANDIDATE board hints (0,0) with HINT_SINGLE"
	)

	# 2) SINGLE_OWNER
	var lvl_owner: LevelData = _board(
		["....", "....", "....", "...."],
		[[2, 3, 8], [0, 2, 8]],
		[[2, 0, 2, 4], [0, 0, 2, 4]]
	)
	var h_owner: Dictionary = HintEngineScript.next_hint(BoardState.new(lvl_owner))
	_check(
		int(h_owner["kind"]) == HintEngineScript.Kind.STEP
		and (h_owner["cat"] as Vector2i) == Vector2i(0, 2)
		and (h_owner["rect"] as Rect2i) == Rect2i(0, 0, 2, 4)
		and int(h_owner["tech"]) == LogicSolver.Tech.SINGLE_OWNER
		and str(h_owner["text_key"]) == "HINT_OWNER",
		"SINGLE_OWNER board hints (0,2) with HINT_OWNER"
	)

	# 3) PAIR_RULE (twin) after placing the first two forced rects
	var lvl_twin: LevelData = _board(
		["...", "...", "..."],
		[[2, 1, 3], [0, 0, 2, "twin", 1], [0, 1, 2, "twin", 1], [1, 2, 2]],
		[[2, 0, 1, 3], [0, 0, 2, 1], [0, 1, 2, 1], [0, 2, 2, 1]]
	)
	var st_twin: BoardState = BoardState.new(lvl_twin)
	st_twin.place(Rect2i(2, 0, 1, 3))
	st_twin.place(Rect2i(0, 0, 2, 1))
	var h_twin: Dictionary = HintEngineScript.next_hint(st_twin)
	_check(
		int(h_twin["kind"]) == HintEngineScript.Kind.STEP
		and (h_twin["cat"] as Vector2i) == Vector2i(0, 1)
		and (h_twin["rect"] as Rect2i) == Rect2i(0, 1, 2, 1)
		and int(h_twin["tech"]) == LogicSolver.Tech.PAIR_RULE
		and str(h_twin["text_key"]) == "HINT_RULE",
		"PAIR_RULE (twin) board hints (0,1) with HINT_RULE"
	)

	# 4) Lookahead board: after the 3 forced edge blankets, next hint requires LOOKAHEAD;
	# and following hints from an empty board solves the entire board.
	var lvl_la: LevelData = _lookahead_board()
	var st_la: BoardState = BoardState.new(lvl_la)
	st_la.place(Rect2i(4, 0, 2, 4))
	st_la.place(Rect2i(4, 4, 2, 1))
	st_la.place(Rect2i(3, 3, 1, 2))
	var h_la: Dictionary = HintEngineScript.next_hint(st_la)
	_check(
		int(h_la["kind"]) == HintEngineScript.Kind.STEP
		and (h_la["cat"] as Vector2i) == Vector2i(0, 0)
		and (h_la["rect"] as Rect2i) == Rect2i(0, 0, 1, 2)
		and int(h_la["tech"]) == LogicSolver.Tech.LOOKAHEAD
		and str(h_la["text_key"]) == "HINT_LOOKAHEAD",
		"Lookahead board hints (0,0) with LOOKAHEAD / HINT_LOOKAHEAD once forced blankets are placed"
	)
	_verify_solve_by_hints(lvl_la, "lookahead_board")

	# 5) Ambiguous board (LogicSolver cannot place anything): fallback picks
	# first uncovered cat in row-major order with tech LOOKAHEAD.
	var lvl_amb: LevelData = _board(
		["..", ".."],
		[[1, 1, 2], [0, 0, 2]],
		[[0, 0, 2, 1], [0, 1, 2, 1]]
	)
	var st_amb: BoardState = BoardState.new(lvl_amb)
	var h_amb: Dictionary = HintEngineScript.next_hint(st_amb)
	_check(
		int(h_amb["kind"]) == HintEngineScript.Kind.STEP
		and (h_amb["cat"] as Vector2i) == Vector2i(0, 0)
		and (h_amb["rect"] as Rect2i) == Rect2i(0, 0, 2, 1)
		and int(h_amb["tech"]) == LogicSolver.Tech.LOOKAHEAD
		and str(h_amb["text_key"]) == "HINT_LOOKAHEAD",
		"Ambiguous fallback picks first row-major uncovered cat (0,0) with LOOKAHEAD"
	)
	_verify_solve_by_hints(lvl_amb, "ambiguous_fallback_board")


# ---------------------------------------------------------------------------
# Solve every handmade, sample, and kinds_*.json level by following hints
# ---------------------------------------------------------------------------

func _test_solve_all_stored_levels_by_hints() -> void:
	var h_idx: int = 1
	while FileAccess.file_exists("res://levels/handmade/level_%03d.json" % h_idx):
		var path: String = "res://levels/handmade/level_%03d.json" % h_idx
		var level: LevelData = LevelData.load_file(path)
		_check(level != null, "load %s" % path.get_file())
		if level != null:
			_verify_solve_by_hints(level, path.get_file())
		h_idx += 1
	_check(h_idx > 1, "tested %d handmade levels" % (h_idx - 1))

	var s_idx: int = 1
	while FileAccess.file_exists("res://levels/samples/sample_%02d.json" % s_idx):
		var path: String = "res://levels/samples/sample_%02d.json" % s_idx
		var level: LevelData = LevelData.load_file(path)
		_check(level != null, "load %s" % path.get_file())
		if level != null:
			_verify_solve_by_hints(level, path.get_file())
		s_idx += 1
	_check(s_idx > 1, "tested %d sample levels" % (s_idx - 1))

	for kind_name: String in KIND_FILES:
		var path: String = "res://levels/tests/kinds_%s.json" % kind_name
		var level: LevelData = LevelData.load_file(path)
		_check(level != null, "load %s" % path.get_file())
		if level != null:
			_verify_solve_by_hints(level, path.get_file())


# ---------------------------------------------------------------------------
# Solve generated levels (6x6..10x10) by following hints
# ---------------------------------------------------------------------------

func _test_solve_generated_levels_by_hints() -> void:
	# Vector4i(width, height, tier, obstacles)
	var specs: Array[Vector4i] = [
		Vector4i(6, 6, 1, 0),
		Vector4i(7, 7, 3, 2),
		Vector4i(8, 8, 4, 3),
		Vector4i(9, 9, 6, 4),
		Vector4i(10, 10, 7, 5),
	]
	for spec: Vector4i in specs:
		for s: int in range(1, 3):
			var seed_base: int = spec.x * 1000 + spec.y * 17 + s * 37
			var level: LevelData = _generate_level(spec.x, spec.y, seed_base, spec.z, spec.w)
			var label: String = "gen %dx%d seed %d" % [spec.x, spec.y, seed_base]
			_check(level != null, "generate %s" % label)
			if level != null:
				_verify_solve_by_hints(level, label)


# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------

func _verify_solve_by_hints(level: LevelData, label: String) -> void:
	var state: BoardState = BoardState.new(level)
	var expected_steps: int = level.cats.size() - level.fixed.size()
	var steps_taken: int = 0
	var all_steps_valid: bool = true
	var detail: String = ""

	while not RuleChecker.is_solved(state) and steps_taken <= level.cats.size() + 2:
		var hint: Dictionary = HintEngineScript.next_hint(state)
		var kind: int = int(hint.get("kind", -1))
		if kind != HintEngineScript.Kind.STEP:
			all_steps_valid = false
			detail = "step %d expected STEP, got kind=%d" % [steps_taken, kind]
			break
		var cat_pos: Vector2i = hint["cat"] as Vector2i
		var rect: Rect2i = hint["rect"] as Rect2i
		var tech: int = int(hint["tech"])
		var key: String = str(hint["text_key"])

		if level.cat_at(cat_pos) == null:
			all_steps_valid = false
			detail = "step %d cat %s does not exist" % [steps_taken, str(cat_pos)]
			break
		if state.blanket_at(cat_pos) != null:
			all_steps_valid = false
			detail = "step %d cat %s already has a blanket" % [steps_taken, str(cat_pos)]
			break
		if not rect.has_point(cat_pos):
			all_steps_valid = false
			detail = "step %d rect %s does not contain cat %s" % [steps_taken, str(rect), str(cat_pos)]
			break
		if not level.solution.has(rect):
			all_steps_valid = false
			detail = "step %d rect %s is not in level.solution" % [steps_taken, str(rect)]
			break
		if key != HintEngineScript.text_key_for(tech) or key.is_empty():
			all_steps_valid = false
			detail = "step %d text_key '%s' mismatches tech %d" % [steps_taken, key, tech]
			break
		if not state.can_place(rect):
			all_steps_valid = false
			detail = "step %d cannot place rect %s" % [steps_taken, str(rect)]
			break

		var removed: Array[Blanket] = state.place(rect)
		if not removed.is_empty():
			all_steps_valid = false
			detail = "step %d placing %s overlapped existing blanket(s)" % [steps_taken, str(rect)]
			break
		steps_taken += 1

	var solved: bool = RuleChecker.is_solved(state)
	var after: Dictionary = HintEngineScript.next_hint(state)
	var none_after: bool = int(after.get("kind", -1)) == HintEngineScript.Kind.NONE
	_check(
		all_steps_valid and solved and steps_taken == expected_steps and none_after,
		"%s solved by hints (%d/%d steps%s)" % [
			label,
			steps_taken,
			expected_steps,
			"" if detail.is_empty() else ", " + detail,
		]
	)


func _board(rows: Array, cats: Array, solution: Array) -> LevelData:
	var cat_dicts: Array = []
	for item: Variant in cats:
		var c: Array = item as Array
		cat_dicts.append({
			"x": int(c[0]),
			"y": int(c[1]),
			"n": int(c[2]),
			"kind": str(c[3]) if c.size() > 3 else "normal",
			"group": int(c[4]) if c.size() > 4 else 0,
		})
	var sol: Array = []
	for item: Variant in solution:
		var r: Array = item as Array
		sol.append({
			"x": int(r[0]),
			"y": int(r[1]),
			"w": int(r[2]),
			"h": int(r[3]),
		})
	var first_row: String = str(rows[0])
	var d: Dictionary = {
		"id": "test_hint_board",
		"width": first_row.length(),
		"height": rows.size(),
		"rows": rows,
		"cats": cat_dicts,
		"solution": sol,
	}
	return LevelData.from_dict(d)


func _lookahead_board() -> LevelData:
	return _board(
		["......", "......", "......", "......", "......"],
		[[0, 0, 2], [2, 1, 4], [3, 2, 3], [5, 3, 8], [0, 2, 4], [2, 3, 3], [3, 3, 2], [1, 4, 2], [5, 4, 2]],
		[
			[0, 0, 1, 2],
			[1, 0, 2, 2],
			[3, 0, 1, 3],
			[4, 0, 2, 4],
			[0, 2, 2, 2],
			[2, 2, 1, 3],
			[3, 3, 1, 2],
			[0, 4, 2, 1],
			[4, 4, 2, 1],
		]
	)


func _generate_level(w: int, h: int, seed_value: int, tier: int, obstacles: int) -> LevelData:
	for offset: int in range(5):
		var p: GenParams = GenParams.new()
		p.seed = seed_value + offset
		p.width = w
		p.height = h
		p.tier = tier
		p.obstacles = obstacles
		var lvl: LevelData = LevelGenerator.generate(p)
		if lvl != null:
			return lvl
	return null


func _results_equal(a: LogicResult, b: LogicResult) -> bool:
	if a == null or b == null:
		return false
	if a.solved != b.solved or a.placements != b.placements \
			or a.tech_counts != b.tech_counts or a.steps.size() != b.steps.size() \
			or a.max_tech != b.max_tech or a.lookahead_count != b.lookahead_count:
		return false
	for i: int in range(a.steps.size()):
		var sa: Dictionary = a.steps[i]
		var sb: Dictionary = b.steps[i]
		if int(sa["tech"]) != int(sb["tech"]) \
				or (sa["rect"] as Rect2i) != (sb["rect"] as Rect2i) \
				or (sa["cat"] as Vector2i) != (sb["cat"] as Vector2i):
			return false
	return true


func _union_rects(a: Array[Rect2i], b: Array[Rect2i]) -> Array[Rect2i]:
	var out: Array[Rect2i] = []
	var seen: Dictionary[Rect2i, bool] = {}
	for r: Rect2i in a:
		if not seen.has(r):
			seen[r] = true
			out.append(r)
	for r: Rect2i in b:
		if not seen.has(r):
			seen[r] = true
			out.append(r)
	return out


func _same_rect_set(a: Array[Rect2i], b: Array[Rect2i]) -> bool:
	if a.size() != b.size():
		return false
	var seen: Dictionary[Rect2i, bool] = {}
	for r: Rect2i in a:
		if seen.has(r):
			return false
		seen[r] = true
	for r: Rect2i in b:
		if not seen.has(r):
			return false
	return true


func _no_placement_steps_in(res: LogicResult, placed: Array[Rect2i], fixed_rects: Array[Rect2i]) -> bool:
	for step: Dictionary in res.steps:
		if int(step["tech"]) != LogicSolver.Tech.SINGLE_CANDIDATE:
			continue
		var r: Rect2i = step["rect"] as Rect2i
		if placed.has(r) or fixed_rects.has(r):
			return false
	return true


func _count_placement_steps(res: LogicResult) -> int:
	var count: int = 0
	for step: Dictionary in res.steps:
		if int(step["tech"]) == LogicSolver.Tech.SINGLE_CANDIDATE:
			count += 1
	return count


func _check(condition: bool, label: String) -> void:
	if condition:
		_passed += 1
		print("PASS: %s" % label)
	else:
		_failed += 1
		print("FAIL: %s" % label)
