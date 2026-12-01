class_name LevelBuilder
extends RefCounted

## Day 7/13: builds the level for (level number, help level). Deterministic: LevelPlan.params(n, attempt, help) for
## attempt 0..MAX_ATTEMPTS-1, LevelGenerator.generate (no recent-signature history), then
## Difficulty.measure. A candidate must be logic-solvable (lookahead only when the target tier
## is >= LOOKAHEAD_MIN_TIER) and not boring at its measured tier. The first candidate whose tier
## equals the target wins; otherwise the closest one (ties: lower attempt) is returned.
## The result never depends on time: Difficulty "ms" is reported but never used for decisions.

const MAX_ATTEMPTS := 24
const EARLY_ACCEPT_AFTER := 8   # after this many attempts accept the best within FAR_ENOUGH
## Day 13: candidates are compared by score distance to Difficulty.score_for_tier_q(target), relative.
const CLOSE_ENOUGH: float = 0.03
const NEAR_AFTER: int = 4
const NEAR_ENOUGH: float = 0.06
const FAR_ENOUGH: float = 0.18
const LOOKAHEAD_MIN_TIER: int = 7
## Extra deterministic attempts (after MAX_ATTEMPTS) with simpler params, used only when no
## acceptable candidate was found at all, so build() practically never returns null.
const FALLBACK_ATTEMPTS: int = 6

## Info about the last build() call: n, target, tier, attempts, accepted_attempt, ms,
## generator_failures, rejects {code: count}, fallback (bool), difficulty (Dictionary).
static var last_stats: Dictionary = {}


static func build(n: int, help: int = 0) -> LevelData:
	var t0: int = Time.get_ticks_msec()
	var target_q: int = LevelPlan.target_tier_q(n, help)
	var target_score: float = Difficulty.score_for_tier_q(target_q)
	var target: int = clampi((target_q + 2) / 4, 1, 10)
	var tag: String = LevelPlan.level_tag(n)
	var rejects: Dictionary = {}
	last_stats = {
		"n": n,
		"help": help,
		"target": target,
		"target_q": target_q,
		"target_score": target_score,
		"tier": 0,
		"score": 0.0,
		"attempts": 0,
		"accepted_attempt": -1,
		"ms": 0,
		"generator_failures": 0,
		"rejects": rejects,
		"fallback": false,
		"difficulty": {},
	}
	if n < 1:
		push_error("LevelBuilder.build: level number must be >= 1, got %d" % n)
		return null

	var allow_lookahead: bool = target >= LOOKAHEAD_MIN_TIER
	var best: LevelData = null
	var best_dist: float = INF
	var best_attempt: int = -1
	var best_measure: Dictionary = {}
	# Second choice: generated and solvable, but breaking the lookahead/boring conditions.
	var spare: LevelData = null
	var spare_key: float = INF
	var spare_attempt: int = -1
	var spare_measure: Dictionary = {}

	var total: int = MAX_ATTEMPTS + FALLBACK_ATTEMPTS
	for attempt: int in range(total):
		if attempt >= MAX_ATTEMPTS and (best != null or spare != null):
			break
		last_stats["attempts"] = attempt + 1
		var p: GenParams = LevelPlan.params(n, attempt, help)
		if attempt >= MAX_ATTEMPTS:
			_simplify(p, attempt - MAX_ATTEMPTS)
			last_stats["fallback"] = true
		var level: LevelData = LevelGenerator.generate(p)
		if level == null:
			last_stats["generator_failures"] = int(last_stats["generator_failures"]) + 1
			_inc(rejects, "generator")
			continue

		var m: Dictionary = Difficulty.measure(level)
		if not bool(m.get("solvable", false)):
			_inc(rejects, "unsolvable")
			continue
		var score: float = float(m.get("score", 0.0))
		var dist: float = absf(score - target_score) / maxf(target_score, 1.0)
		level.id = "lvl_%d" % n
		level.tier = clampi(int(m.get("tier", 1)), 1, 10)
		level.tag = tag

		var ok: bool = true
		if bool(m.get("lookahead", false)) and not allow_lookahead:
			_inc(rejects, "lookahead")
			ok = false
		else:
			var codes: PackedStringArray = BoringFilter.reasons(level)
			if not codes.is_empty():
				for code: String in codes:
					_inc(rejects, "boring_" + code)
				ok = false

		if not ok:
			# lookahead-needed levels rank behind boring ones of the same distance
			var key: float = dist + (1.0 if bool(m.get("lookahead", false)) else 0.0)
			if key < spare_key:
				spare = level
				spare_key = key
				spare_attempt = attempt
				spare_measure = m
			continue

		if dist < best_dist:
			best = level
			best_dist = dist
			best_attempt = attempt
			best_measure = m
		if best_dist <= CLOSE_ENOUGH:
			break
		_inc(rejects, "score_miss")
		# Keep the first build of a big board short: after a few tries "near" is good enough.
		if attempt + 1 >= NEAR_AFTER and best_dist <= NEAR_ENOUGH:
			break
		if attempt + 1 >= EARLY_ACCEPT_AFTER and best_dist <= FAR_ENOUGH:
			break

	var result: LevelData = best
	var used_attempt: int = best_attempt
	var used_measure: Dictionary = best_measure
	if result == null and spare != null:
		push_warning("LevelBuilder.build(%d): no acceptable candidate, using a fallback level" % n)
		result = spare
		used_attempt = spare_attempt
		used_measure = spare_measure
		last_stats["fallback"] = true
	if result == null:
		push_error("LevelBuilder.build(%d): generator produced no level" % n)
	else:
		last_stats["tier"] = result.tier
		last_stats["score"] = float(used_measure.get("score", 0.0))
	last_stats["accepted_attempt"] = used_attempt
	last_stats["difficulty"] = used_measure
	last_stats["ms"] = Time.get_ticks_msec() - t0
	return result


## Fallback params: drop special kinds, then obstacles, then widen the area range.
static func _simplify(p: GenParams, step: int) -> void:
	p.kinds = {}
	p.require_kind_relevance = false
	if step >= 2:
		p.obstacles = 0
	if step >= 4:
		p.min_area = 1
		p.max_area = maxi(p.max_area, 12)


static func _inc(d: Dictionary, code: String) -> void:
	d[code] = int(d.get(code, 0)) + 1
