class_name SleepRoutine
extends RefCounted

## Day 19: the Bedtime Routine (design 11.6). After 21:00 the main menu offers 3 gentle boards (breath-level
## difficulty), then a good-night scene. No fish, no streak, no journey effect.
## A "night" is the evening's date: from 21:00 to 05:59 the night key is the date the evening started on
## (before 06:00 it is the previous calendar date). Boards are deterministic per (night, index): the seeds
## are an FNV-1a hash of "routine:<night>:<index>:<attempt>", never time or global random.
##
## Save key "routine" (SaveManager autoload, found via the tree root like DailyPuzzle):
##   {"night": night key or "", "index": next board 0..BOARDS, "board": in-progress board dict or null,
##    "completed": total routines finished}
## Journey and daily keys are never touched.

const SaveManagerScript = preload("res://scripts/autoload/save_manager.gd")

const BOARDS := 3
const START_HOUR := 21
const END_HOUR := 6
const SAVE_KEY := "routine"
const MAX_ATTEMPTS := 12

## Board index -> {width, height, tier} (width x height, height >= width).
const SPECS: Array[Dictionary] = [
	{"width": 6, "height": 6, "tier": 2},
	{"width": 6, "height": 7, "tier": 2},
	{"width": 7, "height": 7, "tier": 3},
]

const _BOARD_NIGHT_KEY := "_routine_night"
const _BOARD_INDEX_KEY := "_routine_index"

## Info about the last build() call: night, index, target_score, tier, score, attempts, accepted_attempt, ms,
## rejects {code: count}, fallback (bool).
static var last_stats: Dictionary = {}

## In-memory cache of built boards (level id -> LevelData dict), so "next board" and resumes never rebuild.
static var _built: Dictionary = {}
static var _cache_mutex: Mutex = Mutex.new()


# --- Time -------------------------------------------------------------------------------------------

## The hour used for the routine: Palette.current_hour() (honours Palette.hour_override), else the local hour.
static func current_hour() -> int:
	var palette: Node = _autoload("Palette")
	if palette != null and palette.has_method("current_hour"):
		return int(palette.call("current_hour"))
	return int(Time.get_time_dict_from_system().get("hour", 12))


## True from START_HOUR (21:00) until END_HOUR (06:00), whatever the theme setting is.
static func is_available() -> bool:
	return is_night_hour(current_hour())


static func is_night_hour(hour: int) -> bool:
	return hour >= START_HOUR or hour < END_HOUR


## Tonight's key: the evening's date (before 06:00 the previous calendar date).
static func night_key() -> String:
	return night_key_for(DailyPuzzle.today(), current_hour())


## Pure helper: the night key of a calendar date at an hour.
static func night_key_for(date: String, hour: int) -> String:
	if hour < END_HOUR:
		return DailyPuzzle.add_days(date, -1)
	return date


# --- Boards -----------------------------------------------------------------------------------------

static func spec(index: int) -> Dictionary:
	return (SPECS[clampi(index, 0, BOARDS - 1)] as Dictionary).duplicate()


static func level_id(night: String, index: int) -> String:
	return "routine_%s_%d" % [night, index]


static func seed_for(night: String, index: int, attempt: int) -> int:
	return LevelPlan.fnv1a_32("routine:%s:%d:%d" % [night, index, attempt])


static func params(night: String, index: int, attempt: int) -> GenParams:
	var s: Dictionary = spec(index)
	var p: GenParams = GenParams.new()
	p.seed = seed_for(night, index, attempt)
	p.width = int(s["width"])
	p.height = int(s["height"])
	p.tier = int(s["tier"])
	p.id = level_id(night, index)
	p.obstacles = 0
	p.mask_rows = PackedStringArray()
	p.kinds = {}
	p.require_kind_relevance = false
	p.min_area = LevelPlan.DEFAULT_MIN_AREA
	p.max_area = LevelPlan.DEFAULT_MAX_AREA
	return p


## Up to MAX_ATTEMPTS generated candidates: solvable without lookahead, BoringFilter clean, closest to
## Difficulty.score_for_tier_q(4 * tier) (LevelBuilder's early-accept rules). When none is acceptable the
## closest solvable one is used. Deterministic per (night, index). Does not take the build lock: use
## load_level() from game code.
static func build(night: String, index: int) -> LevelData:
	var t0: int = Time.get_ticks_msec()
	var rejects: Dictionary = {}
	var idx: int = clampi(index, 0, BOARDS - 1)
	var tier: int = int(spec(idx)["tier"])
	var target_score: float = Difficulty.score_for_tier_q(4 * tier)
	last_stats = {
		"night": night,
		"index": idx,
		"target": tier,
		"target_score": target_score,
		"tier": 0,
		"score": 0.0,
		"attempts": 0,
		"accepted_attempt": -1,
		"ms": 0,
		"rejects": rejects,
		"fallback": false,
	}
	if not DailyPuzzle.is_valid_date(night):
		push_error("SleepRoutine.build: invalid night '%s'" % night)
		return null

	var best: LevelData = null
	var best_dist: float = INF
	var best_attempt: int = -1
	var best_score: float = 0.0
	var spare: LevelData = null
	var spare_key: float = INF
	var spare_attempt: int = -1
	var spare_score: float = 0.0

	for attempt: int in range(MAX_ATTEMPTS):
		last_stats["attempts"] = attempt + 1
		var level: LevelData = LevelGenerator.generate(params(night, idx, attempt))
		if level == null:
			_inc(rejects, "generator")
			continue
		var m: Dictionary = Difficulty.measure(level)
		if not bool(m.get("solvable", false)):
			_inc(rejects, "unsolvable")
			continue
		var score: float = float(m.get("score", 0.0))
		var dist: float = absf(score - target_score) / maxf(target_score, 1.0)
		level.id = level_id(night, idx)
		level.tier = clampi(int(m.get("tier", 1)), 1, 10)
		level.tag = "routine"

		var ok: bool = true
		var lookahead: bool = bool(m.get("lookahead", false))
		if lookahead:
			_inc(rejects, "lookahead")
			ok = false
		else:
			var codes: PackedStringArray = BoringFilter.reasons(level)
			if not codes.is_empty():
				for code: String in codes:
					_inc(rejects, "boring_" + code)
				ok = false

		if not ok:
			var key: float = dist + (1.0 if lookahead else 0.0)
			if key < spare_key:
				spare = level
				spare_key = key
				spare_attempt = attempt
				spare_score = score
			continue

		if dist < best_dist:
			best = level
			best_dist = dist
			best_attempt = attempt
			best_score = score
		if best_dist <= LevelBuilder.CLOSE_ENOUGH:
			break
		_inc(rejects, "score_miss")
		if attempt + 1 >= LevelBuilder.NEAR_AFTER and best_dist <= LevelBuilder.NEAR_ENOUGH:
			break
		if attempt + 1 >= LevelBuilder.EARLY_ACCEPT_AFTER and best_dist <= LevelBuilder.FAR_ENOUGH:
			break

	var result: LevelData = best
	var used_attempt: int = best_attempt
	var used_score: float = best_score
	if result == null and spare != null:
		push_warning("SleepRoutine.build(%s, %d): no acceptable candidate, using a fallback level" % [night, idx])
		result = spare
		used_attempt = spare_attempt
		used_score = spare_score
		last_stats["fallback"] = true
	if result == null:
		push_error("SleepRoutine.build(%s, %d): generator produced no level" % [night, idx])
	else:
		last_stats["tier"] = result.tier
		last_stats["score"] = used_score
	last_stats["accepted_attempt"] = used_attempt
	last_stats["ms"] = Time.get_ticks_msec() - t0
	return result


## The (night, index) board for play: built once per run (in-memory cache), under LevelRepository's build
## lock so it never runs next to a journey or daily prebuild (the generator keeps static stats).
static func load_level(night: String, index: int) -> LevelData:
	var id: String = level_id(night, clampi(index, 0, BOARDS - 1))
	_cache_mutex.lock()
	var cached: Variant = _built.get(id, null)
	_cache_mutex.unlock()
	if cached is Dictionary:
		var copy: LevelData = LevelData.from_dict(cached as Dictionary)
		if copy != null:
			return copy
	LevelRepository._build_mutex.lock()
	var built: LevelData = build(night, index)
	LevelRepository._build_mutex.unlock()
	if built != null:
		_cache_mutex.lock()
		_built.clear()   # only tonight's boards matter
		_built[id] = built.to_dict()
		_cache_mutex.unlock()
	return built


# --- Save state -------------------------------------------------------------------------------------

## Deep copy of the "routine" save entry with defaults filled in.
static func state() -> Dictionary:
	var out: Dictionary = _defaults()
	var sm: SaveManagerScript = _save_manager()
	if sm == null:
		return out
	var raw_v: Variant = sm.get_value(SAVE_KEY, {})
	if not raw_v is Dictionary:
		return out
	var raw: Dictionary = raw_v as Dictionary
	var night: String = str(raw.get("night", ""))
	out["night"] = night if DailyPuzzle.is_valid_date(night) else ""
	out["index"] = clampi(_as_int(raw.get("index", 0)), 0, BOARDS)
	var board_v: Variant = raw.get("board", null)
	out["board"] = (board_v as Dictionary).duplicate(true) if board_v is Dictionary else null
	out["completed"] = maxi(0, _as_int(raw.get("completed", 0)))
	return out


## Next board of the night (0..BOARDS); 0 when the saved night is not `night` (default tonight).
static func current_index(night: String = "") -> int:
	var key: String = night if not night.is_empty() else night_key()
	var st: Dictionary = state()
	if str(st["night"]) != key:
		return 0
	return int(st["index"])


static func is_done_tonight() -> bool:
	return current_index() >= BOARDS


## Stores the in-progress board of the night's current board (default tonight).
static func save_board(d: Dictionary, night: String = "") -> void:
	var key: String = night if not night.is_empty() else night_key()
	var st: Dictionary = _state_for(key)
	var copy: Dictionary = d.duplicate(true)
	copy[_BOARD_NIGHT_KEY] = key
	copy[_BOARD_INDEX_KEY] = int(st["index"])
	st["board"] = copy
	_write(st)


## The saved board of the night's current board, or {} (none, another night or another board).
static func load_board(night: String = "") -> Dictionary:
	var key: String = night if not night.is_empty() else night_key()
	var st: Dictionary = state()
	if str(st["night"]) != key or not st["board"] is Dictionary:
		return {}
	var board: Dictionary = st["board"] as Dictionary
	if str(board.get(_BOARD_NIGHT_KEY, "")) != key or _as_int(board.get(_BOARD_INDEX_KEY, -1)) != int(st["index"]):
		return {}
	var out: Dictionary = board.duplicate(true)
	out.erase(_BOARD_NIGHT_KEY)
	out.erase(_BOARD_INDEX_KEY)
	return out


static func clear_board() -> void:
	var st: Dictionary = state()
	if st["board"] == null:
		return
	st["board"] = null
	_write(st)


## A board of the night (default tonight) was solved: index + 1 (at most BOARDS), board cleared,
## completed + 1 when the night's routine reaches BOARDS. Flushes. Returns the new index.
static func on_board_solved(night: String = "") -> int:
	var key: String = night if not night.is_empty() else night_key()
	var st: Dictionary = _state_for(key)
	var before: int = int(st["index"])
	var after: int = mini(before + 1, BOARDS)
	st["index"] = after
	st["board"] = null
	if before < BOARDS and after >= BOARDS:
		st["completed"] = int(st["completed"]) + 1
	_write(st)
	_flush()
	return after


static func completed_count() -> int:
	return int(state()["completed"])


# --- Helpers ----------------------------------------------------------------------------------------

static func _defaults() -> Dictionary:
	return {"night": "", "index": 0, "board": null, "completed": 0}


## State whose night is `key`: a stale night starts over at board 0 (completed is kept).
static func _state_for(key: String) -> Dictionary:
	var st: Dictionary = state()
	if str(st["night"]) != key:
		st["night"] = key
		st["index"] = 0
		st["board"] = null
	return st


static func _write(st: Dictionary) -> void:
	var sm: SaveManagerScript = _save_manager()
	if sm == null:
		return
	sm.set_value(SAVE_KEY, st.duplicate(true))


static func _flush() -> void:
	var sm: SaveManagerScript = _save_manager()
	if sm != null:
		sm.flush()


static func _as_int(v: Variant) -> int:
	if v is int or v is float:
		return int(v)
	return 0


static func _inc(d: Dictionary, code: String) -> void:
	d[code] = int(d.get(code, 0)) + 1


static func _autoload(node_name: String) -> Node:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		return null
	return tree.root.get_node_or_null(node_name)


static func _save_manager() -> SaveManagerScript:
	return _autoload("SaveManager") as SaveManagerScript
