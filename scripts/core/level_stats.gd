class_name LevelStats
extends RefCounted

## Day 27 (design 24): per-level counts on this device, to find levels that need a quiet fix — a level whose
## hint rate is over 40 % or whose leave rate is more than twice its neighbours'. Nothing leaves the phone
## (no internet permission); a playtester's save, or several merged, can be read with problem_levels().
## Journey levels only (daily, routine, Pajama, Zen and debug files are not counted).
##
## Save key "level_stats": {"<n>": [starts, wins, hinted, left]}
##   starts  fresh attempts (a resumed board is the same attempt)
##   wins    finished attempts
##   hinted  attempts in which at least one hint was used
##   left    attempts the player walked away from (back to the menu) at least once before finishing
## Each attempt adds at most 1 to hinted and to left (LevelSession.stats_flags remembers it).

const SaveManagerScript = preload("res://scripts/autoload/save_manager.gd")

const KEY := "level_stats"
const STARTS := 0
const WINS := 1
const HINTED := 2
const LEFT := 3

const FLAG_HINT := 1
const FLAG_LEFT := 2

const HINT_RATE_LIMIT := 0.4        # design 24: hint rate over 40 %
const LEFT_NEIGHBOUR_FACTOR := 2.0   # design 24: leave rate over twice the neighbours'
const NEIGHBOUR_SPAN := 5            # levels on each side that count as neighbours
const MIN_STARTS := 3                # fewer attempts than this say nothing yet


static func record_start(number: int) -> void:
	_add(number, STARTS)


static func record_win(number: int) -> void:
	_add(number, WINS)


## Counts the attempt as hinted once.
static func record_hint(number: int, session: LevelSession) -> void:
	if session == null or session.stats_flags & FLAG_HINT:
		return
	session.stats_flags |= FLAG_HINT
	_add(number, HINTED)


## Counts the attempt as left once (called when the game screen closes before the win).
static func record_left(number: int, session: LevelSession) -> void:
	if session == null or session.stats_flags & FLAG_LEFT:
		return
	session.stats_flags |= FLAG_LEFT
	_add(number, LEFT)


## [starts, wins, hinted, left] for that level (zeros if never played).
static func counts(number: int, stats: Variant = null) -> Array[int]:
	var all: Dictionary = _all() if stats == null else (stats as Dictionary)
	return _row(all.get(str(number), null))


static func hint_rate(number: int, stats: Variant = null) -> float:
	var c: Array[int] = counts(number, stats)
	return float(c[HINTED]) / float(c[STARTS]) if c[STARTS] > 0 else 0.0


static func left_rate(number: int, stats: Variant = null) -> float:
	var c: Array[int] = counts(number, stats)
	return float(c[LEFT]) / float(c[STARTS]) if c[STARTS] > 0 else 0.0


## Levels to fix by design 24, lowest number first: [{"n", "starts", "hint_rate", "left_rate",
## "neighbour_left_rate", "reasons": ["hints" and / or "left"]}]. `stats` = a "level_stats" dictionary
## (this device's when null). Levels with fewer than min_starts attempts are skipped, and so are neighbours.
static func problem_levels(stats: Variant = null, min_starts: int = MIN_STARTS) -> Array[Dictionary]:
	var all: Dictionary = _all() if stats == null else (stats as Dictionary)
	var numbers: Array[int] = []
	for k: Variant in all.keys():
		var n: int = int(str(k))
		if n > 0 and _row(all[k])[STARTS] >= min_starts:
			numbers.append(n)
	numbers.sort()
	var out: Array[Dictionary] = []
	for n: int in numbers:
		var h: float = hint_rate(n, all)
		var l: float = left_rate(n, all)
		var near_total: float = 0.0
		var near_count: int = 0
		for m: int in range(n - NEIGHBOUR_SPAN, n + NEIGHBOUR_SPAN + 1):
			if m == n or m <= 0 or counts(m, all)[STARTS] < min_starts:
				continue
			near_total += left_rate(m, all)
			near_count += 1
		var near: float = near_total / float(near_count) if near_count > 0 else -1.0
		var reasons: Array[String] = []
		if h > HINT_RATE_LIMIT:
			reasons.append("hints")
		if near >= 0.0 and l > 0.0 and l > near * LEFT_NEIGHBOUR_FACTOR:
			reasons.append("left")
		if not reasons.is_empty():
			out.append({"n": n, "starts": counts(n, all)[STARTS], "hint_rate": h, "left_rate": l,
				"neighbour_left_rate": near, "reasons": reasons})
	return out


static func _add(number: int, index: int) -> void:
	var sm: SaveManagerScript = _save_manager()
	if sm == null or number <= 0:
		return
	var all: Dictionary = _all()
	var key: String = str(number)
	var row: Array[int] = _row(all.get(key, null))
	row[index] += 1
	all[key] = row
	sm.set_value(KEY, all)


static func _row(v: Variant) -> Array[int]:
	var row: Array[int] = [0, 0, 0, 0]
	if v is Array:
		var a: Array = v as Array
		for i: int in range(mini(4, a.size())):
			row[i] = maxi(0, int(a[i]))
	return row


static func _all() -> Dictionary:
	var sm: SaveManagerScript = _save_manager()
	if sm == null:
		return {}
	var v: Variant = sm.get_value(KEY, {})
	return (v as Dictionary).duplicate(true) if v is Dictionary else {}


static func _save_manager() -> SaveManagerScript:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		return null
	return tree.root.get_node_or_null("SaveManager") as SaveManagerScript
