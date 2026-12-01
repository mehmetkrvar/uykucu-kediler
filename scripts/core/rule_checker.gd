class_name RuleChecker
extends RefCounted

## Static rule evaluation for Day 4 blanket verdicts, cat moods, badge text,
## sleeping counts, and rule-based level completion checks.
## Special cat shape rules arrive on Day 5; until then every kind except MYSTERY
## requires blanket area == cat.number, while MYSTERY accepts any area >= 1.

enum Verdict { OK, NO_CAT, MULTI_CAT, WRONG_AREA, WRONG_SHAPE }
enum CatMood { WAITING, WRONG_AREA, RESTLESS, SLEEPING }


static func blanket_verdict(state: BoardState, b: Blanket) -> Verdict:
	if state == null or state.level == null or b == null:
		return Verdict.NO_CAT

	var cats: Array[CatData] = state.cats_in(b.rect)
	if cats.is_empty():
		return Verdict.NO_CAT
	if cats.size() > 1:
		return Verdict.MULTI_CAT

	var cat: CatData = cats[0]
	var area: int = b.area()
	if cat.kind == CatData.Kind.MYSTERY:
		if area >= 1:
			return Verdict.OK
		return Verdict.WRONG_AREA

	if area != cat.number:
		return Verdict.WRONG_AREA
	return Verdict.OK


static func cat_mood(state: BoardState, cat: CatData) -> CatMood:
	if state == null or cat == null:
		return CatMood.WAITING

	var b: Blanket = state.blanket_at(cat.pos)
	if b == null:
		return CatMood.WAITING

	var verdict: Verdict = blanket_verdict(state, b)
	match verdict:
		Verdict.OK:
			return CatMood.SLEEPING
		Verdict.MULTI_CAT:
			return CatMood.RESTLESS
		Verdict.WRONG_AREA:
			return CatMood.WRONG_AREA
		Verdict.WRONG_SHAPE:
			return CatMood.RESTLESS
	return CatMood.WAITING


static func cat_badge_text(state: BoardState, cat: CatData) -> String:
	if state == null or cat == null:
		return ""
	if cat.kind == CatData.Kind.MYSTERY:
		return ""
	if cat_mood(state, cat) != CatMood.WRONG_AREA:
		return ""
	var b: Blanket = state.blanket_at(cat.pos)
	if b == null:
		return ""
	return "%d/%d" % [b.area(), cat.number]


static func sleeping_count(state: BoardState) -> int:
	if state == null or state.level == null:
		return 0
	var count: int = 0
	for cat: CatData in state.level.cats:
		if cat != null and cat_mood(state, cat) == CatMood.SLEEPING:
			count += 1
	return count


static func is_solved(state: BoardState) -> bool:
	if state == null or state.level == null:
		return false

	var playable: int = state.level.playable_cell_count()
	if playable <= 0 or state.blankets.is_empty():
		return false

	var covered: Dictionary[Vector2i, bool] = {}
	for b: Blanket in state.blankets:
		if b == null or blanket_verdict(state, b) != Verdict.OK:
			return false
		for cell_pos: Vector2i in b.cells():
			if not state.level.is_playable(cell_pos):
				return false
			if covered.has(cell_pos):
				return false
			covered[cell_pos] = true

	return covered.size() == playable
