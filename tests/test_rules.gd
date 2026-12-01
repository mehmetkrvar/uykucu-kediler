extends SceneTree

const RuleCheckerScript = preload("res://scripts/core/rule_checker.gd")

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
	_test_blanket_verdicts_and_cat_moods()
	_test_mystery_cat()
	_test_sleeping_count()
	_test_is_solved_negative_and_rule_based()
	_test_handmade_and_sample_solutions()
	_test_obstacle_and_void_level()
	_finish()


func _test_blanket_verdicts_and_cat_moods() -> void:
	var lvl: LevelData = LevelData.from_dict({
		"id": "verdicts_test",
		"width": 6,
		"height": 4,
		"tier": 1,
		"rows": [
			"......",
			"......",
			"......",
			"......",
		],
		"cats": [
			{"x": 0, "y": 0, "n": 4, "kind": "normal"},
			{"x": 3, "y": 0, "n": 1, "kind": "normal"},
			{"x": 4, "y": 0, "n": 2, "kind": "normal"},
			{"x": 0, "y": 2, "n": 4, "kind": "box"},
			{"x": 4, "y": 2, "n": 4, "kind": "mystery"},
		],
	})
	var state: BoardState = BoardState.new(lvl)
	var cat_n4: CatData = lvl.cats[0]
	var cat_n1: CatData = lvl.cats[1]
	var cat_n2: CatData = lvl.cats[2]
	var cat_box: CatData = lvl.cats[3]
	var cat_mys: CatData = lvl.cats[4]

	# Enum completeness check (WRONG_SHAPE declared for Day 5)
	_check(
		RuleCheckerScript.Verdict.WRONG_SHAPE != RuleCheckerScript.Verdict.OK
		and RuleCheckerScript.Verdict.WRONG_SHAPE != RuleCheckerScript.Verdict.NO_CAT
		and RuleCheckerScript.Verdict.WRONG_SHAPE != RuleCheckerScript.Verdict.MULTI_CAT
		and RuleCheckerScript.Verdict.WRONG_SHAPE != RuleCheckerScript.Verdict.WRONG_AREA,
		"Verdict.WRONG_SHAPE exists as a distinct enum value"
	)

	# Null safety
	_check(
		RuleCheckerScript.blanket_verdict(null, Blanket.new(Rect2i(0, 0, 1, 1))) == RuleCheckerScript.Verdict.NO_CAT
		and RuleCheckerScript.blanket_verdict(state, null) == RuleCheckerScript.Verdict.NO_CAT,
		"blanket_verdict handles null state or blanket safely"
	)

	# Uncovered cats -> WAITING and empty badge text
	_check(
		RuleCheckerScript.cat_mood(state, cat_n4) == RuleCheckerScript.CatMood.WAITING
		and RuleCheckerScript.cat_badge_text(state, cat_n4) == "",
		"Uncovered cat has CatMood.WAITING and empty badge text"
	)

	# NO_CAT blanket
	state.place(Rect2i(1, 1, 2, 1))
	var b_no_cat: Blanket = state.blanket_at(Vector2i(1, 1))
	_check(
		b_no_cat != null
		and RuleCheckerScript.blanket_verdict(state, b_no_cat) == RuleCheckerScript.Verdict.NO_CAT,
		"Blanket with 0 cats gets Verdict.NO_CAT"
	)
	_check(
		RuleCheckerScript.cat_mood(state, cat_n4) == RuleCheckerScript.CatMood.WAITING,
		"NO_CAT blanket elsewhere leaves uncovered cats in WAITING mood"
	)

	# WRONG_AREA (too small: 3 vs 4 -> badge text "3/4")
	state.place(Rect2i(0, 0, 3, 1))
	var b_small: Blanket = state.blanket_at(Vector2i(0, 0))
	_check(
		b_small != null
		and RuleCheckerScript.blanket_verdict(state, b_small) == RuleCheckerScript.Verdict.WRONG_AREA,
		"Blanket area 3 on cat n=4 gets Verdict.WRONG_AREA"
	)
	_check(
		RuleCheckerScript.cat_mood(state, cat_n4) == RuleCheckerScript.CatMood.WRONG_AREA,
		"Cat under WRONG_AREA blanket has CatMood.WRONG_AREA"
	)
	_check(
		RuleCheckerScript.cat_badge_text(state, cat_n4) == "3/4",
		"cat_badge_text returns '3/4' for area 3 on cat n=4"
	)

	# WRONG_AREA (too large: 6 vs 4 -> badge text "6/4")
	state.place(Rect2i(0, 0, 3, 2))
	var b_large: Blanket = state.blanket_at(Vector2i(0, 0))
	_check(
		b_large != null
		and RuleCheckerScript.blanket_verdict(state, b_large) == RuleCheckerScript.Verdict.WRONG_AREA
		and RuleCheckerScript.cat_mood(state, cat_n4) == RuleCheckerScript.CatMood.WRONG_AREA
		and RuleCheckerScript.cat_badge_text(state, cat_n4) == "6/4",
		"Oversized blanket area 6 on cat n=4 gives WRONG_AREA and badge text '6/4'"
	)

	# OK (area 4 == 4 -> SLEEPING and empty badge text)
	state.place(Rect2i(0, 0, 2, 2))
	var b_ok4: Blanket = state.blanket_at(Vector2i(0, 0))
	_check(
		b_ok4 != null
		and RuleCheckerScript.blanket_verdict(state, b_ok4) == RuleCheckerScript.Verdict.OK
		and RuleCheckerScript.cat_mood(state, cat_n4) == RuleCheckerScript.CatMood.SLEEPING
		and RuleCheckerScript.cat_badge_text(state, cat_n4) == "",
		"Matching area 4 on cat n=4 gives Verdict.OK, CatMood.SLEEPING, and empty badge text"
	)

	# OK (1x1 on n=1)
	state.place(Rect2i(3, 0, 1, 1))
	var b_ok1: Blanket = state.blanket_at(Vector2i(3, 0))
	_check(
		b_ok1 != null
		and RuleCheckerScript.blanket_verdict(state, b_ok1) == RuleCheckerScript.Verdict.OK
		and RuleCheckerScript.cat_mood(state, cat_n1) == RuleCheckerScript.CatMood.SLEEPING,
		"1x1 blanket on cat n=1 gives Verdict.OK and CatMood.SLEEPING"
	)

	# MULTI_CAT covering cat_n1 (3,0) and cat_n2 (4,0), area 2 (matches cat_n2 but still MULTI_CAT)
	state.place(Rect2i(3, 0, 2, 1))
	var b_multi: Blanket = state.blanket_at(Vector2i(3, 0))
	_check(
		b_multi != null
		and RuleCheckerScript.blanket_verdict(state, b_multi) == RuleCheckerScript.Verdict.MULTI_CAT,
		"Blanket covering 2 cats gets Verdict.MULTI_CAT"
	)
	_check(
		RuleCheckerScript.cat_mood(state, cat_n1) == RuleCheckerScript.CatMood.RESTLESS
		and RuleCheckerScript.cat_mood(state, cat_n2) == RuleCheckerScript.CatMood.RESTLESS
		and RuleCheckerScript.cat_badge_text(state, cat_n1) == ""
		and RuleCheckerScript.cat_badge_text(state, cat_n2) == "",
		"Both cats under MULTI_CAT blanket have CatMood.RESTLESS and empty badge text"
	)

	# Non-MYSTERY special kind (BOX) is checked by area only on Day 4 (shape rules come on Day 5)
	state.place(Rect2i(0, 2, 2, 1))
	var b_box_wrong: Blanket = state.blanket_at(Vector2i(0, 2))
	_check(
		b_box_wrong != null
		and RuleCheckerScript.blanket_verdict(state, b_box_wrong) == RuleCheckerScript.Verdict.WRONG_AREA
		and RuleCheckerScript.cat_badge_text(state, cat_box) == "2/4",
		"Day 4 BOX cat with wrong area gets WRONG_AREA and '2/4' badge"
	)
	state.place(Rect2i(0, 2, 4, 1))
	var b_box_line: Blanket = state.blanket_at(Vector2i(0, 2))
	_check(
		b_box_line != null
		and RuleCheckerScript.blanket_verdict(state, b_box_line) == RuleCheckerScript.Verdict.WRONG_SHAPE
		and RuleCheckerScript.cat_mood(state, cat_box) == RuleCheckerScript.CatMood.WRONG_SHAPE,
		"Day 5 BOX cat with matching area but 4x1 shape gets WRONG_SHAPE"
	)
	state.place(Rect2i(0, 2, 2, 2))
	var b_box_ok: Blanket = state.blanket_at(Vector2i(0, 2))
	_check(
		b_box_ok != null
		and RuleCheckerScript.blanket_verdict(state, b_box_ok) == RuleCheckerScript.Verdict.OK
		and RuleCheckerScript.cat_mood(state, cat_box) == RuleCheckerScript.CatMood.SLEEPING,
		"Day 5 BOX cat with a 2x2 square gets Verdict.OK and SLEEPING"
	)

	# Uncovered MYSTERY cat is WAITING
	_check(
		RuleCheckerScript.cat_mood(state, cat_mys) == RuleCheckerScript.CatMood.WAITING
		and RuleCheckerScript.cat_badge_text(state, cat_mys) == "",
		"Uncovered MYSTERY cat has CatMood.WAITING and empty badge text"
	)


func _test_mystery_cat() -> void:
	var lvl: LevelData = LevelData.from_dict({
		"id": "mystery_test",
		"width": 4,
		"height": 3,
		"tier": 2,
		"rows": [
			"....",
			"....",
			"....",
		],
		"cats": [
			{"x": 1, "y": 1, "n": 4, "kind": "mystery"},
			{"x": 3, "y": 0, "n": 2, "kind": "normal"},
		],
	})
	var state: BoardState = BoardState.new(lvl)
	var mys: CatData = lvl.cats[0]
	var norm: CatData = lvl.cats[1]

	var test_rects: Array[Rect2i] = [
		Rect2i(1, 1, 1, 1), # area 1
		Rect2i(1, 1, 2, 1), # area 2
		Rect2i(0, 1, 2, 2), # area 4 (equals hidden number)
		Rect2i(0, 0, 3, 2), # area 6
		Rect2i(0, 0, 3, 3), # area 9
	]
	var all_areas_ok: bool = true
	for r: Rect2i in test_rects:
		state.clear()
		state.place(r)
		var b: Blanket = state.blanket_at(mys.pos)
		if b == null:
			all_areas_ok = false
			continue
		if RuleCheckerScript.blanket_verdict(state, b) != RuleCheckerScript.Verdict.OK:
			all_areas_ok = false
		if RuleCheckerScript.cat_mood(state, mys) != RuleCheckerScript.CatMood.SLEEPING:
			all_areas_ok = false
		if RuleCheckerScript.cat_badge_text(state, mys) != "":
			all_areas_ok = false
	_check(all_areas_ok, "MYSTERY cat accepts any single-cat area (1, 2, 4, 6, 9) as OK / SLEEPING with empty badge")

	# MYSTERY + NORMAL in same blanket -> MULTI_CAT / RESTLESS
	state.clear()
	state.place(Rect2i(1, 0, 3, 2))
	var b_both: Blanket = state.blanket_at(mys.pos)
	_check(
		b_both != null
		and RuleCheckerScript.blanket_verdict(state, b_both) == RuleCheckerScript.Verdict.MULTI_CAT
		and RuleCheckerScript.cat_mood(state, mys) == RuleCheckerScript.CatMood.RESTLESS
		and RuleCheckerScript.cat_mood(state, norm) == RuleCheckerScript.CatMood.RESTLESS,
		"MYSTERY cat sharing blanket with another cat gets MULTI_CAT and RESTLESS"
	)

	# Full board solve with MYSTERY cat taking an area different from its hidden number
	var mys_solve_lvl: LevelData = LevelData.from_dict({
		"id": "mystery_solve",
		"width": 4,
		"height": 1,
		"tier": 2,
		"rows": ["...."],
		"cats": [
			{"x": 0, "y": 0, "n": 1, "kind": "normal"},
			{"x": 2, "y": 0, "n": 2, "kind": "mystery"},
		],
	})
	var mys_state: BoardState = BoardState.new(mys_solve_lvl)
	mys_state.place(Rect2i(0, 0, 1, 1))
	mys_state.place(Rect2i(1, 0, 2, 1)) # leaves cell (3,0) uncovered even though both cats sleep
	_check(
		RuleCheckerScript.sleeping_count(mys_state) == 2
		and not RuleCheckerScript.is_solved(mys_state),
		"is_solved is false when a cell is uncovered even if every cat (including MYSTERY) is sleeping"
	)

	mys_state.place(Rect2i(1, 0, 3, 1)) # area 3 on MYSTERY (hidden n=2), all 4 cells covered
	_check(
		RuleCheckerScript.sleeping_count(mys_state) == 2
		and RuleCheckerScript.is_solved(mys_state),
		"is_solved is true when MYSTERY cat covers remaining cells with area != hidden number"
	)


func _test_sleeping_count() -> void:
	var lvl: LevelData = LevelData.from_dict({
		"id": "sleeping_count_test",
		"width": 4,
		"height": 2,
		"tier": 1,
		"rows": [
			"....",
			"....",
		],
		"cats": [
			{"x": 0, "y": 0, "n": 2},
			{"x": 2, "y": 0, "n": 2},
			{"x": 0, "y": 1, "n": 2},
			{"x": 2, "y": 1, "n": 2},
		],
	})
	var state: BoardState = BoardState.new(lvl)

	_check(RuleCheckerScript.sleeping_count(state) == 0, "sleeping_count is 0 on empty board")

	state.place(Rect2i(1, 0, 1, 2)) # NO_CAT
	_check(RuleCheckerScript.sleeping_count(state) == 0, "sleeping_count stays 0 after NO_CAT blanket")

	state.place(Rect2i(0, 0, 1, 1)) # WRONG_AREA on cat 0
	_check(RuleCheckerScript.sleeping_count(state) == 0, "sleeping_count stays 0 after WRONG_AREA blanket")

	state.place(Rect2i(0, 1, 3, 1)) # MULTI_CAT on cats 2 and 3
	_check(RuleCheckerScript.sleeping_count(state) == 0, "sleeping_count stays 0 after MULTI_CAT blanket")

	state.place(Rect2i(0, 0, 2, 1)) # OK on cat 0
	_check(RuleCheckerScript.sleeping_count(state) == 1, "sleeping_count increments to 1 when first cat sleeps")

	state.place(Rect2i(2, 0, 2, 1)) # OK on cat 1
	_check(RuleCheckerScript.sleeping_count(state) == 2, "sleeping_count increments to 2 when second cat sleeps")

	state.place(Rect2i(0, 1, 2, 1)) # replaces MULTI_CAT, OK on cat 2
	_check(RuleCheckerScript.sleeping_count(state) == 3, "sleeping_count increments to 3 when third cat sleeps")

	state.place(Rect2i(2, 1, 2, 1)) # OK on cat 3
	_check(
		RuleCheckerScript.sleeping_count(state) == 4 and RuleCheckerScript.is_solved(state),
		"sleeping_count reaches 4 and board is solved when all 4 cats sleep"
	)

	var b_cat1: Blanket = state.blanket_at(Vector2i(2, 0))
	state.remove(b_cat1)
	_check(
		RuleCheckerScript.sleeping_count(state) == 3 and not RuleCheckerScript.is_solved(state),
		"Removing a blanket drops sleeping_count to 3 and is_solved to false"
	)


func _test_is_solved_negative_and_rule_based() -> void:
	# 1) Uncovered cell vs wrong area blankets on 3x2 board
	var lvl_3x2: LevelData = LevelData.from_dict({
		"id": "neg_3x2",
		"width": 3,
		"height": 2,
		"tier": 1,
		"rows": [
			"...",
			"...",
		],
		"cats": [
			{"x": 0, "y": 0, "n": 3},
			{"x": 2, "y": 1, "n": 3},
		],
	})
	var state_3x2: BoardState = BoardState.new(lvl_3x2)
	_check(not RuleCheckerScript.is_solved(state_3x2), "is_solved is false on empty board")

	# One cell uncovered: (0,0,3,1) OK + (1,1,2,1) leaves (0,1) uncovered
	state_3x2.place(Rect2i(0, 0, 3, 1))
	state_3x2.place(Rect2i(1, 1, 2, 1))
	_check(not RuleCheckerScript.is_solved(state_3x2), "is_solved is false when a cell is uncovered")

	# All 6 playable cells covered, but wrong areas (4 and 2 instead of 3 and 3)
	state_3x2.clear()
	state_3x2.place(Rect2i(0, 0, 2, 2)) # area 4 != 3
	state_3x2.place(Rect2i(2, 0, 1, 2)) # area 2 != 3
	_check(
		state_3x2.covered_count() == 6 and not RuleCheckerScript.is_solved(state_3x2),
		"is_solved is false when all cells are covered but blankets have WRONG_AREA"
	)

	# 2) All cells covered with MULTI_CAT + NO_CAT -> false
	var lvl_2x2: LevelData = LevelData.from_dict({
		"id": "neg_2x2",
		"width": 2,
		"height": 2,
		"tier": 1,
		"rows": ["..", ".."],
		"cats": [
			{"x": 0, "y": 0, "n": 2},
			{"x": 1, "y": 0, "n": 2},
		],
	})
	var state_2x2: BoardState = BoardState.new(lvl_2x2)
	state_2x2.place(Rect2i(0, 0, 2, 1)) # MULTI_CAT
	state_2x2.place(Rect2i(0, 1, 2, 1)) # NO_CAT
	_check(
		state_2x2.covered_count() == 4 and not RuleCheckerScript.is_solved(state_2x2),
		"is_solved is false when all cells are covered with MULTI_CAT and NO_CAT blankets"
	)

	state_2x2.clear()
	state_2x2.place(Rect2i(0, 0, 1, 2))
	state_2x2.place(Rect2i(1, 0, 1, 2))
	_check(RuleCheckerScript.is_solved(state_2x2), "is_solved is true once valid blankets cover 2x2 board")

	# 3) Rule-based (does NOT compare against level.solution): alternate valid tiling succeeds
	var lvl_alt: LevelData = LevelData.from_dict({
		"id": "alt_solution",
		"width": 3,
		"height": 3,
		"tier": 1,
		"rows": ["...", "...", "..."],
		"cats": [
			{"x": 0, "y": 0, "n": 3},
			{"x": 1, "y": 1, "n": 3},
			{"x": 2, "y": 2, "n": 3},
		],
		"solution": [
			{"x": 0, "y": 0, "w": 3, "h": 1},
			{"x": 0, "y": 1, "w": 3, "h": 1},
			{"x": 0, "y": 2, "w": 3, "h": 1},
		],
	})
	var state_alt: BoardState = BoardState.new(lvl_alt)
	state_alt.place(Rect2i(0, 0, 1, 3))
	state_alt.place(Rect2i(1, 0, 1, 3))
	state_alt.place(Rect2i(2, 0, 1, 3))
	_check(
		RuleCheckerScript.is_solved(state_alt),
		"is_solved is rule-based and accepts valid tiling different from level.solution"
	)


func _test_handmade_and_sample_solutions() -> void:
	for idx: int in range(1, 6):
		var path: String = "res://levels/handmade/level_%03d.json" % idx
		_verify_level_solution(path, "handmade_%03d" % idx)

	for idx: int in range(1, 7):
		var path: String = "res://levels/samples/sample_%02d.json" % idx
		_verify_level_solution(path, "sample_%02d" % idx)


func _verify_level_solution(path: String, label: String) -> void:
	var level: LevelData = LevelData.load_file(path)
	_check(level != null and not level.solution.is_empty(), "%s loads with non-empty stored solution" % label)
	if level == null or level.solution.is_empty():
		return

	var state: BoardState = BoardState.new(level)
	_check(
		not RuleCheckerScript.is_solved(state) and RuleCheckerScript.sleeping_count(state) == 0,
		"%s starts unsolved with 0 sleeping cats" % label
	)

	var all_partial_unsolved: bool = true
	for i: int in range(level.solution.size()):
		var rect: Rect2i = level.solution[i]
		state.place(rect)
		if i < level.solution.size() - 1 and RuleCheckerScript.is_solved(state):
			all_partial_unsolved = false
	_check(all_partial_unsolved, "%s stays unsolved before final solution blanket is placed" % label)

	var all_verdicts_ok: bool = state.blankets.size() == level.solution.size()
	for b: Blanket in state.blankets:
		if RuleCheckerScript.blanket_verdict(state, b) != RuleCheckerScript.Verdict.OK:
			all_verdicts_ok = false
	_check(all_verdicts_ok, "%s has every placed solution blanket with Verdict.OK" % label)
	_check(
		RuleCheckerScript.sleeping_count(state) == level.cats.size(),
		"%s sleeping_count equals total cats (%d)" % [label, level.cats.size()]
	)
	_check(
		RuleCheckerScript.is_solved(state),
		"%s is_solved is true after placing stored solution via state.place()" % label
	)


func _test_obstacle_and_void_level() -> void:
	# Hand-built shaped level with obstacles '#' and void '_'
	# Row 0: .#..  (obstacle at (1,0))
	# Row 1: ....
	# Row 2: ..#_  (obstacle at (2,2), void at (3,2))
	# Playable = 9 cells
	var shaped: LevelData = LevelData.from_dict({
		"id": "obstacle_void_test",
		"width": 4,
		"height": 3,
		"tier": 2,
		"rows": [
			".#..",
			"....",
			"..#_",
		],
		"cats": [
			{"x": 0, "y": 0, "n": 3},
			{"x": 1, "y": 2, "n": 2},
			{"x": 3, "y": 0, "n": 4},
		],
		"solution": [
			{"x": 0, "y": 0, "w": 1, "h": 3},
			{"x": 1, "y": 1, "w": 1, "h": 2},
			{"x": 2, "y": 0, "w": 2, "h": 2},
		],
	})
	_check(shaped.validate().is_empty(), "Hand-built obstacle+void level validates cleanly")

	var state: BoardState = BoardState.new(shaped)
	state.place(Rect2i(0, 0, 1, 3))
	state.place(Rect2i(1, 1, 1, 2))
	_check(
		RuleCheckerScript.sleeping_count(state) == 2 and not RuleCheckerScript.is_solved(state),
		"Obstacle+void level is unsolved while 4 playable cells remain uncovered"
	)

	# Wrong area on the last cat
	state.place(Rect2i(2, 0, 2, 1))
	_check(
		RuleCheckerScript.cat_mood(state, shaped.cats[2]) == RuleCheckerScript.CatMood.WRONG_AREA
		and RuleCheckerScript.cat_badge_text(state, shaped.cats[2]) == "2/4"
		and not RuleCheckerScript.is_solved(state),
		"Obstacle+void level with wrong blanket reports WRONG_AREA, '2/4', and is_solved == false"
	)

	# Complete the obstacle+void level cleanly
	state.place(Rect2i(2, 0, 2, 2))
	_check(
		RuleCheckerScript.sleeping_count(state) == 3 and RuleCheckerScript.is_solved(state),
		"Obstacle+void level is solved once all 9 playable cells are validly covered"
	)

	# Also verify removing a blanket from sample_04 (real obstacle level) toggles is_solved
	var sample_obs: LevelData = LevelData.load_file("res://levels/samples/sample_04.json")
	_check(sample_obs != null, "Load sample_04 obstacle level for toggle test")
	if sample_obs != null:
		var obs_state: BoardState = BoardState.new(sample_obs)
		for r: Rect2i in sample_obs.solution:
			obs_state.place(r)
		_check(RuleCheckerScript.is_solved(obs_state), "sample_04 obstacle level is solved with solution placed")
		var removed_blanket: Blanket = obs_state.blankets[0]
		obs_state.remove(removed_blanket)
		_check(
			not RuleCheckerScript.is_solved(obs_state),
			"sample_04 obstacle level becomes unsolved after removing one blanket"
		)
		obs_state.place(removed_blanket.rect)
		_check(
			RuleCheckerScript.is_solved(obs_state),
			"sample_04 obstacle level is solved again after re-placing removed blanket"
		)


func _check(condition: bool, label: String) -> void:
	if condition:
		_passed += 1
		print("PASS: %s" % label)
	else:
		_failed += 1
		print("FAIL: %s" % label)


func _finish() -> void:
	print("Rules tests finished: %d passed, %d failed" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)
