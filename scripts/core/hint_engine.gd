class_name HintEngine
extends RefCounted

## Day 12 hint engine: inspects the current BoardState and picks either the
## first wrong non-fixed blanket (row-major) or the next easiest logical step
## via LogicSolver.solve_from().

enum Kind { NONE, WRONG_BLANKET, STEP }


static func next_hint(state: BoardState) -> Dictionary:
	if state == null or state.level == null:
		return _none()
	if RuleChecker.is_solved(state):
		return _none()

	var level: LevelData = state.level
	var solution: Array[Rect2i] = _get_solution(level)
	if solution.is_empty():
		return _none()

	var solution_set: Dictionary[Rect2i, bool] = {}
	for r: Rect2i in solution:
		solution_set[r] = true

	# (1) Any non-fixed blanket that is not exactly a solution rect -> WRONG_BLANKET
	# (first by row-major position). Fixed (SLEEPY) blankets are never wrong.
	var wrong_blanket: Blanket = null
	for b: Blanket in state.blankets:
		if b == null or b.fixed:
			continue
		if not solution_set.has(b.rect):
			if wrong_blanket == null or _rect_less_row_major(b.rect, wrong_blanket.rect):
				wrong_blanket = b
	if wrong_blanket != null:
		return {
			"kind": Kind.WRONG_BLANKET,
			"rect": wrong_blanket.rect,
			"cat": _cat_for_wrong_blanket(state, wrong_blanket.rect),
			"tech": -1,
			"text_key": "HINT_WRONG",
		}

	# (2) All placed blankets are correct (or fixed). Continue from them with LogicSolver.
	var correct_rects: Array[Rect2i] = []
	for b: Blanket in state.blankets:
		if b != null and solution_set.has(b.rect):
			correct_rects.append(b.rect)

	# Try without lookahead first: before lookahead is needed, the prefix up to the
	# first placement step is identical to allow_lookahead=true, and much faster if
	# lookahead would only be required later in the board.
	var logic: LogicResult = LogicSolver.solve_from(level, correct_rects, false)
	var first_idx: int = _first_placement_step_index(logic, state)
	if first_idx == -1:
		logic = LogicSolver.solve_from(level, correct_rects, true)
		first_idx = _first_placement_step_index(logic, state)

	if first_idx != -1:
		var place_step: Dictionary = logic.steps[first_idx]
		var target_cat: Vector2i = place_step["cat"] as Vector2i
		var target_rect: Rect2i = place_step["rect"] as Rect2i
		var sol_rect: Rect2i = _solution_rect_for_cat(solution, target_cat)
		if sol_rect.size.x > 0 and sol_rect.size.y > 0:
			target_rect = sol_rect
		var tech: int = _hardest_tech_for_cat(logic.steps, first_idx, target_cat)
		return {
			"kind": Kind.STEP,
			"rect": target_rect,
			"cat": target_cat,
			"tech": tech,
			"text_key": text_key_for(tech),
		}

	# Fallback when LogicSolver cannot place anything: first cat (row-major)
	# without a blanket, tech LOOKAHEAD.
	var fallback_cat: CatData = _first_uncovered_cat_row_major(state)
	if fallback_cat == null:
		return _none()
	var fallback_rect: Rect2i = _solution_rect_for_cat(solution, fallback_cat.pos)
	if fallback_rect.size.x <= 0 or fallback_rect.size.y <= 0:
		return _none()
	var lookahead_tech: int = LogicSolver.Tech.LOOKAHEAD
	return {
		"kind": Kind.STEP,
		"rect": fallback_rect,
		"cat": fallback_cat.pos,
		"tech": lookahead_tech,
		"text_key": text_key_for(lookahead_tech),
	}


static func text_key_for(tech: int) -> String:
	match tech:
		LogicSolver.Tech.SINGLE_CANDIDATE:
			return "HINT_SINGLE"
		LogicSolver.Tech.SINGLE_OWNER:
			return "HINT_OWNER"
		LogicSolver.Tech.OVERLAP:
			return "HINT_OVERLAP"
		LogicSolver.Tech.DEAD_CELL:
			return "HINT_DEAD_END"
		LogicSolver.Tech.PAIR_RULE, LogicSolver.Tech.NEIGHBOUR_RULE:
			return "HINT_RULE"
		LogicSolver.Tech.LOOKAHEAD:
			return "HINT_LOOKAHEAD"
		_:
			return "HINT_SINGLE"


static func _none() -> Dictionary:
	return {
		"kind": Kind.NONE,
		"rect": Rect2i(),
		"cat": Vector2i(-1, -1),
		"tech": -1,
		"text_key": "",
	}


static func _get_solution(level: LevelData) -> Array[Rect2i]:
	if not level.solution.is_empty():
		return level.solution
	return Solver.solve(level)


static func _first_placement_step_index(logic: LogicResult, state: BoardState) -> int:
	if logic == null:
		return -1
	for i: int in range(logic.steps.size()):
		var step: Dictionary = logic.steps[i]
		if int(step.get("tech", -1)) != LogicSolver.Tech.SINGLE_CANDIDATE:
			continue
		var cat_pos: Vector2i = step["cat"] as Vector2i
		var rect: Rect2i = step["rect"] as Rect2i
		if state.level.fixed.has(rect):
			continue
		if state.blanket_at(cat_pos) != null:
			continue
		return i
	return -1


static func _hardest_tech_for_cat(
	steps: Array[Dictionary],
	last_idx: int,
	target_cat: Vector2i
) -> int:
	var best: int = LogicSolver.Tech.SINGLE_CANDIDATE
	for i: int in range(last_idx + 1):
		var step: Dictionary = steps[i]
		var step_cat: Vector2i = step["cat"] as Vector2i
		var step_rect: Rect2i = step["rect"] as Rect2i
		if step_cat == target_cat or step_rect.has_point(target_cat):
			var t: int = int(step["tech"])
			if t > best:
				best = t
	return best


static func _cat_for_wrong_blanket(state: BoardState, r: Rect2i) -> Vector2i:
	var cats: Array[CatData] = state.cats_in(r)
	if cats.is_empty():
		return r.position
	var best: Vector2i = cats[0].pos
	for i: int in range(1, cats.size()):
		if _pos_less_row_major(cats[i].pos, best):
			best = cats[i].pos
	return best


static func _first_uncovered_cat_row_major(state: BoardState) -> CatData:
	var best: CatData = null
	for cat: CatData in state.level.cats:
		if cat == null:
			continue
		if state.blanket_at(cat.pos) != null:
			continue
		if best == null or _pos_less_row_major(cat.pos, best.pos):
			best = cat
	return best


static func _solution_rect_for_cat(solution: Array[Rect2i], cat_pos: Vector2i) -> Rect2i:
	for r: Rect2i in solution:
		if r.size.x > 0 and r.size.y > 0 and r.has_point(cat_pos):
			return r
	return Rect2i()


static func _pos_less_row_major(a: Vector2i, b: Vector2i) -> bool:
	if a.y != b.y:
		return a.y < b.y
	return a.x < b.x


static func _rect_less_row_major(a: Rect2i, b: Rect2i) -> bool:
	if a.position.y != b.position.y:
		return a.position.y < b.position.y
	if a.position.x != b.position.x:
		return a.position.x < b.position.x
	if a.size.y != b.size.y:
		return a.size.y < b.size.y
	return a.size.x < b.size.x
