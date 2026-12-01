class_name RuleChecker
extends RefCounted

## Static rule evaluation for blanket verdicts, cat moods, badge text,
## sleeping counts, and rule-based level completion checks.
## Built on KindRules so in-game rules and solver rules are identical.

const KindRulesScript = preload("res://scripts/core/kind_rules.gd")

enum Verdict { OK, NO_CAT, MULTI_CAT, WRONG_AREA, WRONG_SHAPE, RULE_BROKEN }
enum CatMood { WAITING, WRONG_AREA, RESTLESS, SLEEPING, WRONG_SHAPE, RULE_BROKEN }


static func blanket_verdict(state: BoardState, b: Blanket) -> Verdict:
	if state == null or state.level == null or b == null:
		return Verdict.NO_CAT

	var cats: Array[CatData] = state.cats_in(b.rect)
	if cats.is_empty():
		return Verdict.NO_CAT
	if cats.size() > 1:
		return Verdict.MULTI_CAT

	var cat: CatData = cats[0]
	if not KindRulesScript.area_ok(cat, b.rect):
		return Verdict.WRONG_AREA
	if not KindRulesScript.shape_ok(cat, b.rect):
		return Verdict.WRONG_SHAPE
	if not KindRulesScript.unary_ok(state.level, cat, b.rect):
		return Verdict.RULE_BROKEN

	var is_paired_kind: bool = (
		cat.kind == CatData.Kind.TWIN
		or cat.kind == CatData.Kind.MIRROR
		or cat.kind == CatData.Kind.KITTEN
	)
	if is_paired_kind:
		var partner_cat: CatData = KindRulesScript.partner(state.level, cat)
		if partner_cat == null:
			return Verdict.RULE_BROKEN
		var partner_b: Blanket = state.blanket_at(partner_cat.pos)
		if partner_b == null or state.cats_in(partner_b.rect).size() != 1:
			return Verdict.RULE_BROKEN
		if not KindRulesScript.pair_ok(state.level, cat, b.rect, partner_cat, partner_b.rect):
			return Verdict.RULE_BROKEN

	if cat.kind == CatData.Kind.GRUMPY or cat.kind == CatData.Kind.SOCIAL:
		var touching: int = _count_touching_blankets(state, b)
		if not KindRulesScript.neighbours_ok(cat, touching, true):
			return Verdict.RULE_BROKEN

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
			return CatMood.WRONG_SHAPE
		Verdict.RULE_BROKEN:
			return CatMood.RULE_BROKEN
	return CatMood.WAITING


static func cat_badge_text(state: BoardState, cat: CatData) -> String:
	if state == null or cat == null:
		return ""
	if cat.kind == CatData.Kind.MYSTERY or cat.kind == CatData.Kind.SLEEPY:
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


static func _count_touching_blankets(state: BoardState, b: Blanket) -> int:
	var count: int = 0
	for other: Blanket in state.blankets:
		if other == null or other == b:
			continue
		if b.touches_edge(other.rect):
			count += 1
	return count
