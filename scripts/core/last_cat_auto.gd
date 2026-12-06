class_name LastCatAuto
extends RefCounted

## Day 24 (design 4.5c): Last-cat auto-tuck detector.
## Pure logic: when every placed blanket is already valid, exactly one cat remains awake
## (uncovered), and all remaining uncovered playable cells form a single rectangle that
## satisfies every rule (solving the board), returns {"cat": CatData, "rect": Rect2i}.
## Never inspects level.solution — works purely from the live board rules.

const RuleCheckerScript = preload("res://scripts/core/rule_checker.gd")
const BoardStateScript = preload("res://scripts/core/board_state.gd")


## Returns {"cat": CatData, "rect": Rect2i} if the last awake cat has an unambiguous
## single-rectangle remaining area that solves the board; otherwise returns {}.
static func find_auto_rect(state: BoardStateScript) -> Dictionary:
	if state == null or state.level == null:
		return {}
	var lvl: LevelData = state.level
	if lvl.cats.size() < 2 or state.blankets.is_empty():
		return {}

	# Every placed blanket must currently be valid (never auto-finish on a broken board).
	for b: Blanket in state.blankets:
		if b == null or RuleCheckerScript.blanket_verdict(state, b) != RuleCheckerScript.Verdict.OK:
			return {}

	# Exactly one cat must remain uncovered.
	var awake_cat: CatData = null
	for c: CatData in lvl.cats:
		if c == null:
			continue
		if state.blanket_at(c.pos) == null:
			if awake_cat != null:
				return {}   # 2+ awake cats left
			awake_cat = c
	if awake_cat == null:
		return {}

	# Collect every uncovered playable cell and find its bounding box.
	var min_x: int = lvl.width
	var min_y: int = lvl.height
	var max_x: int = -1
	var max_y: int = -1
	var uncovered_count: int = 0
	for y: int in range(lvl.height):
		for x: int in range(lvl.width):
			var p: Vector2i = Vector2i(x, y)
			if not lvl.is_playable(p):
				continue
			if state.blanket_at(p) != null:
				continue
			uncovered_count += 1
			min_x = mini(min_x, x)
			min_y = mini(min_y, y)
			max_x = maxi(max_x, x)
			max_y = maxi(max_y, y)

	if uncovered_count <= 0 or max_x < min_x or max_y < min_y:
		return {}

	var rect: Rect2i = Rect2i(min_x, min_y, max_x - min_x + 1, max_y - min_y + 1)
	if rect.size.x * rect.size.y != uncovered_count:
		return {}   # Uncovered cells do not form a solid rectangle.

	if not state.can_place(rect):
		return {}

	var cats_inside: Array[CatData] = state.cats_in(rect)
	if cats_inside.size() != 1 or cats_inside[0] != awake_cat:
		return {}

	# Simulate placing rect on a lightweight copy and verify ALL rules (pair, neighbour, window, etc.).
	var sim: BoardStateScript = BoardStateScript.new(lvl)
	for b: Blanket in state.blankets:
		sim.blankets.append(Blanket.new(b.rect, b.color_index, b.fixed))
	sim.blankets.append(Blanket.new(rect, 0, false))
	if not RuleCheckerScript.is_solved(sim):
		return {}

	return {
		"cat": awake_cat,
		"rect": rect,
	}
