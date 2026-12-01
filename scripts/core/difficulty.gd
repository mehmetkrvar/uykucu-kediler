class_name Difficulty
extends RefCounted

## Day 7 difficulty measurement: runs LogicSolver and turns its deduction trace
## into a score and a tier (T1..T10).
##
## score = playable cells + cats + sum(TECH_WEIGHTS[tech] * count) (+ LOOKAHEAD_BONUS
## once when the level needs lookahead). Placements (SINGLE_CANDIDATE) are already
## counted by the cat term. Tier = first TIER_BOUNDS entry the score is below;
## a level that needs lookahead is at least T7.
##
## Calibration (Day 7): LevelGenerator levels at the 7.1 typical sizes, obstacles 0
## for T1-T2 and min(6, w*h/14) from T3, 24 seeds per size without kinds plus
## 12 seeds per size with one special kind (box, long, twin, kitten, grumpy,
## social, window, mystery, mirror in turn): 36 levels per size.
## Boundaries: for a size shared by two tiers (6x6, 6x7, 7x8, 10x13) the median of
## that size, otherwise the midpoint between the neighbouring tiers' size medians,
## so each typical size lands in its tier(s) for 35-95 % of seeds (93 % within
## one tier) and LevelBuilder can pick a match among its attempts.
##
##   size   7.1    cells  score p10 / median / p90   measured tiers (36 levels)
##    5x5   T1      25   30.0  33.8  44.5   T1:34 T2:1 T3:1
##    6x6   T1/T2   36   46.0  50.5  72.5   T1:17 T2:8 T3:10 T4:1
##    6x7   T2/T3   42   52.0  60.0  72.0   T2:16 T3:19 T4:1
##    7x7   T3      46   58.0  69.5  84.5   T2:4 T3:24 T4:6 T5:1 T6:1
##    7x8   T3/T4   52   71.0  79.2 104.0   T3:17 T4:15 T5:4
##    8x8   T4      60   81.0  91.2 115.0   T3:1 T4:24 T5:7 T6:4
##    8x9   T5      67   88.0 105.8 123.5   T4:12 T5:13 T6:10 T7:1
##    8x10  T5      75   98.5 112.8 136.5   T4:3 T5:17 T6:10 T7:6
##    9x9   T6      76   98.0 113.8 141.0   T4:3 T5:16 T6:13 T7:4
##    9x10  T6      84  113.0 125.8 154.0   T5:7 T6:15 T7:13 T10:1
##   10x10  T7      94  123.5 144.0 178.0   T6:11 T7:20 T8:3 T9:2
##   10x11  T7     104  139.5 158.5 197.0   T6:2 T7:21 T8:7 T9:3 T10:3
##   10x12  T8     114  155.0 176.5 212.5   T7:15 T8:13 T9:5 T10:3
##   10x13  T8/T9  124  173.5 192.8 226.5   T7:2 T8:16 T9:14 T10:4
##   10x14  T9     134  188.0 215.5 252.5   T8:6 T9:18 T10:12
##   11x14  T10    148  211.0 232.8 265.0   T8:1 T9:12 T10:23
##   12x15  T10    174  248.5 285.8 349.5   T10:36
##   12x16  T10    186  257.5 306.5 408.5   T10:36
## (cells = average playable cells; 3 of 792 levels needed lookahead.)
## Handmade levels 1-5 score 12-48.5 (all T1, solved without lookahead).

## Weight per LogicSolver.Tech: SINGLE_CANDIDATE, SINGLE_OWNER, OVERLAP, DEAD_CELL,
## PAIR_RULE, NEIGHBOUR_RULE, LOOKAHEAD.
const TECH_WEIGHTS: Array[float] = [0.0, 2.5, 10.0, 20.0, 10.0, 10.0, 40.0]
const CELL_WEIGHT: float = 1.0
const CAT_WEIGHT: float = 1.0
const LOOKAHEAD_BONUS: float = 80.0
## Upper score bound (exclusive) of T1..T9; anything above is T10.
const TIER_BOUNDS: Array[float] = [50.0, 59.0, 79.0, 98.0, 115.0, 135.0, 167.0, 193.0, 224.0]
const LOOKAHEAD_MIN_TIER: int = 7
const MAX_TIER: int = 10
## The corner share is only meaningful with a few non-trivial steps; below this
## count it is 0.0.
const CORNER_MIN_STEPS: int = 4


static func measure(level: LevelData) -> Dictionary:
	var t0: int = Time.get_ticks_msec()
	if level == null:
		return {"solvable": false, "lookahead": false, "score": 0.0, "tier": MAX_TIER, "steps": 0,
			"max_tech": -1, "corner": 0.0, "ms": 0}
	# With lookahead allowed the solver only looks ahead when every other
	# technique is stuck, so lookahead_count == 0 means "solvable without it".
	var r: LogicResult = LogicSolver.solve(level, true)
	var lookahead: bool = r.solved and r.lookahead_count > 0
	var score: float = score_of(level, r)
	var tier: int = tier_for_score(score)
	if lookahead:
		tier = maxi(tier, LOOKAHEAD_MIN_TIER)
	return {
		"solvable": r.solved,
		"lookahead": lookahead,
		"score": score,
		"tier": tier,
		"steps": r.steps.size(),
		"max_tech": r.max_tech,
		"corner": corner_of(level, r),
		"ms": Time.get_ticks_msec() - t0,
	}


## Day 13: target score for a quarter tier (q = 4 * tier, e.g. 13 = T3.25). Piecewise linear between the
## middles of the tier bands, so tier_for_score(score_for_tier_q(4 * t)) == t for whole tiers.
const LOWEST_SCORE: float = 30.0    # below T1 (tiny tutorial boards score 12-48)
const HIGHEST_SCORE: float = 300.0  # top of the T10 band in calibration
static func score_for_tier_q(q: int) -> float:
	var mids: Array[float] = []
	var lo: float = LOWEST_SCORE
	for b: float in TIER_BOUNDS:
		mids.append((lo + b) * 0.5)
		lo = b
	mids.append((lo + HIGHEST_SCORE) * 0.5)   # T10
	var t: float = clampf(float(q) / 4.0, 1.0, float(MAX_TIER))
	var i: int = clampi(int(floor(t)), 1, MAX_TIER)
	if i >= MAX_TIER:
		return mids[MAX_TIER - 1]
	return lerpf(mids[i - 1], mids[i], t - float(i))


static func tier_for_score(score: float) -> int:
	for i: int in range(TIER_BOUNDS.size()):
		if score < TIER_BOUNDS[i]:
			return i + 1
	return MAX_TIER


## Extra: score of an existing LogicResult (no new solve).
static func score_of(level: LevelData, r: LogicResult) -> float:
	if level == null or r == null:
		return 0.0
	var score: float = CELL_WEIGHT * float(level.playable_cell_count()) + CAT_WEIGHT * float(level.cats.size())
	for t: int in range(mini(r.tech_counts.size(), TECH_WEIGHTS.size())):
		score += TECH_WEIGHTS[t] * float(r.tech_counts[t])
	if r.lookahead_count > 0:
		score += LOOKAHEAD_BONUS
	return score


## Extra: corner share from a solve without lookahead (cheap; used by BoringFilter).
static func corner_share(level: LevelData) -> float:
	if level == null or level.cats.is_empty():
		return 0.0
	return corner_of(level, LogicSolver.solve(level, false))


## Share of non-trivial steps (tech >= OVERLAP) whose cat lies in the busiest board
## quadrant (split at the board's centre lines). 0.0 with fewer than CORNER_MIN_STEPS.
static func corner_of(level: LevelData, r: LogicResult) -> float:
	if level == null or r == null:
		return 0.0
	var q0: int = 0
	var q1: int = 0
	var q2: int = 0
	var q3: int = 0
	var total: int = 0
	for step: Dictionary in r.steps:
		if int(step["tech"]) < LogicSolver.Tech.OVERLAP:
			continue
		var p: Vector2i = step["cat"]
		var right: bool = p.x * 2 >= level.width
		var bottom: bool = p.y * 2 >= level.height
		if bottom:
			if right:
				q3 += 1
			else:
				q2 += 1
		elif right:
			q1 += 1
		else:
			q0 += 1
		total += 1
	if total < CORNER_MIN_STEPS:
		return 0.0
	var best: int = maxi(maxi(q0, q1), maxi(q2, q3))
	return float(best) / float(total)
