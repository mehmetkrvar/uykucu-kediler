extends SceneTree

## Headless verification suite for Day 5 kind test levels (res://levels/tests/kinds_*.json).
## Checks that every kind test level exists, loads, passes validate(), has a unique
## solution matching its stored solution, solves via BoardState + RuleChecker.is_solved,
## and becomes unsolved whenever any single blanket is removed.

const TESTS_DIR: String = "res://levels/tests/"
const KIND_TAGS: Array[String] = [
	"mystery",
	"box",
	"long",
	"twin",
	"kitten",
	"grumpy",
	"social",
	"window",
	"sleepy",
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
	for kind_tag: String in KIND_TAGS:
		_test_kind_level(kind_tag)
	print("Kind level tests finished: %d passed, %d failed" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _test_kind_level(kind_tag: String) -> void:
	var file_name: String = "kinds_%s.json" % kind_tag
	var path: String = TESTS_DIR + file_name

	var exists: bool = FileAccess.file_exists(path)
	_check(exists, "%s exists at %s" % [file_name, path])
	if not exists:
		return

	var level: LevelData = LevelData.load_file(path)
	_check(level != null, "%s loads cleanly via LevelData.load_file" % file_name)
	if level == null:
		return

	_check(
		level.width >= 6 and level.width <= 7 and level.height >= 6 and level.height <= 7,
		"%s board size is 6x6 or 7x7 (got %dx%d)" % [file_name, level.width, level.height]
	)

	var errs: PackedStringArray = level.validate()
	_check(
		errs.is_empty(),
		"%s validate() is empty (%s)" % [file_name, "; ".join(errs)]
	)

	_check(not level.solution.is_empty(), "%s includes stored solution" % file_name)
	if level.solution.is_empty():
		return

	var ones_count: int = 0
	for r: Rect2i in level.solution:
		if r.size.x * r.size.y == 1:
			ones_count += 1
	_check(
		ones_count <= 2,
		"%s has at most 2 one-cell blankets (got %d)" % [file_name, ones_count]
	)

	if kind_tag == "mixed":
		var special_kinds: Dictionary[int, bool] = {}
		for cat: CatData in level.cats:
			if cat != null and cat.kind != CatData.Kind.NORMAL:
				special_kinds[int(cat.kind)] = true
		_check(
			special_kinds.size() >= 3,
			"%s contains at least 3 distinct special kinds (got %d)" % [file_name, special_kinds.size()]
		)
	else:
		var expected_kind: CatData.Kind = (
			CatData.KIND_NAMES[kind_tag]
			if CatData.KIND_NAMES.has(kind_tag)
			else CatData.Kind.NORMAL
		)
		var kind_count: int = 0
		var mother_count: int = 0
		for cat: CatData in level.cats:
			if cat == null:
				continue
			if cat.kind == expected_kind:
				kind_count += 1
			if cat.kind == CatData.Kind.MOTHER:
				mother_count += 1
		_check(
			kind_count >= 1 and kind_count <= 3,
			"%s contains 1-3 cats of kind '%s' (got %d)" % [file_name, kind_tag, kind_count]
		)
		if kind_tag == "kitten":
			_check(
				mother_count == kind_count,
				"%s has matching MOTHER count (%d) for KITTEN count (%d)" % [file_name, mother_count, kind_count]
			)

	var sol_count: int = Solver.count_solutions(level, 2)
	_check(
		sol_count == 1,
		"%s Solver.count_solutions(level, 2) == 1 (got %d)" % [file_name, sol_count]
	)

	var solved: Array[Rect2i] = Solver.solve(level)
	_check(
		_rect_sets_equal(solved, level.solution),
		"%s Solver.solve(level) equals stored solution as a set" % file_name
	)

	var state: BoardState = BoardState.new(level)
	for r: Rect2i in level.solution:
		if state.can_place(r):
			state.place(r)

	var placed_rects: Array[Rect2i] = []
	for b: Blanket in state.blankets:
		placed_rects.append(b.rect)
	_check(
		_rect_sets_equal(placed_rects, level.solution),
		"%s BoardState holds exact stored solution blankets (%d)" % [file_name, placed_rects.size()]
	)
	_check(
		RuleChecker.is_solved(state),
		"%s placing stored solution makes RuleChecker.is_solved true" % file_name
	)

	var snapshot: Array[Blanket] = []
	for b: Blanket in state.blankets:
		snapshot.append(b)

	var all_removals_false: bool = not snapshot.is_empty()
	var all_restores_true: bool = not snapshot.is_empty()
	for b: Blanket in snapshot:
		if b.fixed:
			var rem_fixed: Array[Blanket] = [b]
			state.remove_blankets(rem_fixed)
		else:
			state.remove(b)
		if RuleChecker.is_solved(state):
			all_removals_false = false
		var restore_list: Array[Blanket] = [b]
		state.add_blankets(restore_list)
		if not RuleChecker.is_solved(state):
			all_restores_true = false

	_check(
		all_removals_false,
		"%s removing any one blanket makes RuleChecker.is_solved false" % file_name
	)
	_check(
		all_restores_true,
		"%s restoring each removed blanket makes RuleChecker.is_solved true again" % file_name
	)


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
