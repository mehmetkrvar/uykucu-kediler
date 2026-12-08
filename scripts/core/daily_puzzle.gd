class_name DailyPuzzle
extends RefCounted

## Day 18: the Daily Puzzle (design 11.2, 12.1). One puzzle per calendar date, the same on every device
## (seeds are an FNV-1a hash of the date, never time or global random). Monday is easy, Sunday hard.
## Dates are "YYYY-MM-DD" strings. Day arithmetic treats a date as a UTC calendar day (midnight UTC unix
## time) so it never depends on DST; today() comes from the device's local date.
##
## Save key "daily" (SaveManager autoload, found via the tree root like Progress):
##   {"last": date or "", "streak": int, "best": int,
##    "history": {date: {"ms": int, "hints": int, "flow": String}} (newest HISTORY_MAX kept),
##    "freeze_week": monday date of the week whose free freeze was used (or ""),
##    "freezes": int (bought, unused), "freeze_days": [dates a freeze covered] (newest FREEZE_DAYS_MAX kept),
##    "board": in-progress daily board dict or null, "seen_unlock": bool}
## Journey keys (board_in_progress, rewarded_level, stats, recent, current_level) are never touched.

const SaveManagerScript = preload("res://scripts/autoload/save_manager.gd")

const UNLOCK_LEVEL := 21          # GameState.current_level needed (level 20 finished)
const EPOCH := "2026-01-01"       # puzzle #1
const HISTORY_MAX := 60
const FREEZE_DAYS_MAX := 14
const SAVE_KEY := "daily"
const SECONDS_PER_DAY := 86400
const FLOW_SLICES := 5

## Index 0 = Monday ... 6 = Sunday (design 12.1). width x height, height >= width.
const SPECS: Array[Dictionary] = [
	{"width": 7, "height": 7, "tier": 3},
	{"width": 7, "height": 8, "tier": 4},
	{"width": 8, "height": 8, "tier": 4},
	{"width": 8, "height": 9, "tier": 5},
	{"width": 9, "height": 9, "tier": 5},
	{"width": 9, "height": 10, "tier": 6},
	{"width": 10, "height": 10, "tier": 7},
]

const CACHE_DIR := "user://levels/daily/"
## Where cached daily levels live. Tests may point this at a temporary folder (restore it afterwards).
static var cache_dir: String = CACHE_DIR

## Info about the last build() call: date, target_score, tier, score, attempts, accepted_attempt, ms,
## rejects {code: count}, fallback (bool).
static var last_stats: Dictionary = {}

static var _prebuilding: Dictionary = {}
static var _task_ids: Array[int] = []
static var _state_mutex: Mutex = Mutex.new()

const _GREEN := 0x1F7E9   # green square
const _YELLOW := 0x1F7E8  # yellow square
const _WHITE := 0x2B1C    # white large square
const _MOON := 0x1F319    # crescent moon


# --- Dates ------------------------------------------------------------------------------------------

## The device's local calendar date.
static func today() -> String:
	var d: Dictionary = Time.get_date_dict_from_system()
	return _fmt(int(d.get("year", 1970)), int(d.get("month", 1)), int(d.get("day", 1)))


## UTC calendar date of a unix time.
static func date_from_unix(unix: int) -> String:
	var d: Dictionary = Time.get_date_dict_from_unix_time(unix)
	return _fmt(int(d.get("year", 1970)), int(d.get("month", 1)), int(d.get("day", 1)))


## Unix time of the date at 00:00 UTC (0 for an invalid date).
static func unix_from_date(date: String) -> int:
	if not is_valid_date(date):
		push_warning("DailyPuzzle: invalid date '%s'" % date)
		return 0
	return Time.get_unix_time_from_datetime_dict({
		"year": date.substr(0, 4).to_int(),
		"month": date.substr(5, 2).to_int(),
		"day": date.substr(8, 2).to_int(),
		"hour": 0,
		"minute": 0,
		"second": 0,
	})


## Days since 1970-01-01.
static func day_index(date: String) -> int:
	return floori(float(unix_from_date(date)) / float(SECONDS_PER_DAY))


static func add_days(date: String, n: int) -> String:
	return date_from_unix(unix_from_date(date) + n * SECONDS_PER_DAY)


## 1 = Monday ... 7 = Sunday (1970-01-01 was a Thursday).
static func weekday(date: String) -> int:
	return posmod(day_index(date) + 3, 7) + 1


static func week_monday(date: String) -> String:
	return add_days(date, 1 - weekday(date))


## EPOCH is puzzle #1.
static func puzzle_number(date: String) -> int:
	return day_index(date) - day_index(EPOCH) + 1


## Strict "YYYY-MM-DD" with a real calendar day (leap years included), years 1970..9999.
static func is_valid_date(s: String) -> bool:
	if s.length() != 10 or s[4] != "-" or s[7] != "-":
		return false
	for i: int in [0, 1, 2, 3, 5, 6, 8, 9]:
		var c: int = s.unicode_at(i)
		if c < 48 or c > 57:
			return false
	var y: int = s.substr(0, 4).to_int()
	var m: int = s.substr(5, 2).to_int()
	var d: int = s.substr(8, 2).to_int()
	if y < 1970 or m < 1 or m > 12 or d < 1:
		return false
	return d <= _days_in_month(y, m)


# --- Level ------------------------------------------------------------------------------------------

## {width, height, tier} for the date's weekday.
static func spec(date: String) -> Dictionary:
	return (SPECS[weekday(date) - 1] as Dictionary).duplicate()


static func seed_for(date: String, attempt: int) -> int:
	return LevelPlan.fnv1a_32("daily:%s:%d" % [date, attempt])


static func params(date: String, attempt: int) -> GenParams:
	var s: Dictionary = spec(date)
	var p: GenParams = GenParams.new()
	p.seed = seed_for(date, attempt)
	p.width = int(s["width"])
	p.height = int(s["height"])
	p.tier = int(s["tier"])
	p.id = level_id(date)
	p.obstacles = 0
	p.mask_rows = PackedStringArray()
	p.kinds = {}
	p.require_kind_relevance = false
	p.min_area = LevelPlan.DEFAULT_MIN_AREA
	p.max_area = LevelPlan.DEFAULT_MAX_AREA
	return p


static func level_id(date: String) -> String:
	return "daily_%s" % date


## Like LevelBuilder.build: up to LevelBuilder.MAX_ATTEMPTS attempts (+ simplified fallback attempts),
## target Difficulty.score_for_tier_q(4 * tier), solvable, BoringFilter clean, lookahead only from T7;
## closest score wins with LevelBuilder's early-accept rules. Deterministic per date.
static func build(date: String) -> LevelData:
	var t0: int = Time.get_ticks_msec()
	var rejects: Dictionary = {}
	last_stats = {
		"date": date,
		"target": 0,
		"target_score": 0.0,
		"tier": 0,
		"score": 0.0,
		"attempts": 0,
		"accepted_attempt": -1,
		"ms": 0,
		"rejects": rejects,
		"fallback": false,
	}
	if not is_valid_date(date):
		push_error("DailyPuzzle.build: invalid date '%s'" % date)
		return null
	var target: int = int(spec(date)["tier"])
	var target_score: float = Difficulty.score_for_tier_q(4 * target)
	last_stats["target"] = target
	last_stats["target_score"] = target_score
	var allow_lookahead: bool = target >= LevelBuilder.LOOKAHEAD_MIN_TIER

	var best: LevelData = null
	var best_dist: float = INF
	var best_attempt: int = -1
	var best_score: float = 0.0
	var spare: LevelData = null
	var spare_key: float = INF
	var spare_attempt: int = -1
	var spare_score: float = 0.0

	var total: int = LevelBuilder.MAX_ATTEMPTS + LevelBuilder.FALLBACK_ATTEMPTS
	for attempt: int in range(total):
		if attempt >= LevelBuilder.MAX_ATTEMPTS and (best != null or spare != null):
			break
		last_stats["attempts"] = attempt + 1
		var p: GenParams = params(date, attempt)
		if attempt >= LevelBuilder.MAX_ATTEMPTS:
			last_stats["fallback"] = true
			if attempt - LevelBuilder.MAX_ATTEMPTS >= 2:
				p.min_area = 1
				p.max_area = maxi(p.max_area, 12)
		var level: LevelData = LevelGenerator.generate(p)
		if level == null:
			_inc(rejects, "generator")
			continue
		var m: Dictionary = Difficulty.measure(level)
		if not bool(m.get("solvable", false)):
			_inc(rejects, "unsolvable")
			continue
		var score: float = float(m.get("score", 0.0))
		var dist: float = absf(score - target_score) / maxf(target_score, 1.0)
		level.id = level_id(date)
		level.tier = clampi(int(m.get("tier", 1)), 1, 10)
		level.tag = "daily"

		var ok: bool = true
		var lookahead: bool = bool(m.get("lookahead", false))
		if lookahead and not allow_lookahead:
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
		push_warning("DailyPuzzle.build(%s): no acceptable candidate, using a fallback level" % date)
		result = spare
		used_attempt = spare_attempt
		used_score = spare_score
		last_stats["fallback"] = true
	if result == null:
		push_error("DailyPuzzle.build(%s): generator produced no level" % date)
	else:
		last_stats["tier"] = result.tier
		last_stats["score"] = used_score
	last_stats["accepted_attempt"] = used_attempt
	last_stats["ms"] = Time.get_ticks_msec() - t0
	return result


## The date's level: cached file if valid, otherwise built and cached. Shares LevelRepository's build lock
## (the generator keeps static stats), so a journey prebuild and a daily build never run at once.
static func load_level(date: String) -> LevelData:
	if not is_valid_date(date):
		push_error("DailyPuzzle.load_level: invalid date '%s'" % date)
		return null
	LevelRepository._build_mutex.lock()
	var cached: LevelData = load_cached(date)
	if cached != null:
		LevelRepository._build_mutex.unlock()
		return cached
	var built: LevelData = build(date)
	if built == null:
		LevelRepository._build_mutex.unlock()
		push_error("DailyPuzzle.load_level: could not build the daily level for %s" % date)
		return null
	_write_cache(date, built)
	LevelRepository._build_mutex.unlock()
	return built


## Builds and caches the date's level on a worker thread if it is not cached yet. Safe to call often.
static func prebuild(date: String) -> void:
	_reap_tasks()
	if not is_valid_date(date) or FileAccess.file_exists(cache_path(date)):
		return
	_state_mutex.lock()
	var busy: bool = _prebuilding.has(date)
	_prebuilding[date] = true
	_state_mutex.unlock()
	if busy:
		return
	# Low priority so background generation never steals CPU frames from active mobile gameplay.
	var tid: int = WorkerThreadPool.add_task(_prebuild_task.bind(date), false, "prebuild daily %s" % date)
	_state_mutex.lock()
	_task_ids.append(tid)
	_state_mutex.unlock()


static func _reap_tasks() -> void:
	_state_mutex.lock()
	var completed: Array[int] = []
	var still_running: Array[int] = []
	for tid: int in _task_ids:
		if WorkerThreadPool.is_task_completed(tid):
			completed.append(tid)
		else:
			still_running.append(tid)
	_task_ids = still_running
	_state_mutex.unlock()
	for tid: int in completed:
		WorkerThreadPool.wait_for_task_completion(tid)


## True while a prebuild task for the date is queued or running.
static func is_prebuilding(date: String) -> bool:
	_state_mutex.lock()
	var busy: bool = _prebuilding.has(date)
	_state_mutex.unlock()
	return busy


static func _prebuild_task(date: String) -> void:
	load_level(date)
	_state_mutex.lock()
	_prebuilding.erase(date)
	_state_mutex.unlock()


static func cache_path(date: String) -> String:
	return cache_dir.path_join("%s.json" % date)


## Cached level of the date, or null when missing / broken / invalid.
static func load_cached(date: String) -> LevelData:
	var path: String = cache_path(date)
	if not FileAccess.file_exists(path):
		return null
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		return null
	var text: String = file.get_as_text()
	file.close()
	var json: JSON = JSON.new()
	if json.parse(text) != OK:
		return null
	if not json.data is Dictionary:
		return null
	var level: LevelData = LevelData.from_dict(json.data as Dictionary)
	if level == null or level.id != level_id(date) or not level.validate().is_empty():
		return null
	return level


## Removes every cached daily level except keep_date's.
static func prune_cache(keep_date: String) -> void:
	var dir: DirAccess = DirAccess.open(cache_dir)
	if dir == null:
		return
	var keep: String = "%s.json" % keep_date
	for f: String in dir.get_files():
		if f == keep:
			continue
		DirAccess.remove_absolute(cache_dir.path_join(f))


static func _write_cache(date: String, level: LevelData) -> void:
	var err: Error = DirAccess.make_dir_recursive_absolute(cache_dir)
	if err != OK and not DirAccess.dir_exists_absolute(cache_dir):
		push_warning("DailyPuzzle: cannot create cache dir %s (err=%d)" % [cache_dir, err])
		return
	var path: String = cache_path(date)
	var tmp_path: String = path + ".tmp"
	var file: FileAccess = FileAccess.open(tmp_path, FileAccess.WRITE)
	if file == null:
		push_warning("DailyPuzzle: cannot write %s (err=%d)" % [tmp_path, FileAccess.get_open_error()])
		return
	file.store_string(JSON.stringify(level.to_dict()))
	file.close()
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)
	err = DirAccess.rename_absolute(tmp_path, path)
	if err != OK:
		push_warning("DailyPuzzle: cannot move %s to %s (err=%d)" % [tmp_path, path, err])
		DirAccess.remove_absolute(tmp_path)


static func is_unlocked(current_level: int) -> bool:
	return current_level >= UNLOCK_LEVEL


# --- Save state -------------------------------------------------------------------------------------

## Deep copy of the "daily" save entry with defaults filled in and JSON numbers turned back into ints.
static func state() -> Dictionary:
	var out: Dictionary = _defaults()
	var sm: SaveManagerScript = _save_manager()
	if sm == null:
		return out
	var raw_v: Variant = sm.get_value(SAVE_KEY, {})
	if not raw_v is Dictionary:
		return out
	var raw: Dictionary = raw_v as Dictionary
	var last: String = str(raw.get("last", ""))
	out["last"] = last if is_valid_date(last) else ""
	out["streak"] = maxi(0, _as_int(raw.get("streak", 0)))
	out["best"] = maxi(0, _as_int(raw.get("best", 0)))
	var history: Dictionary = {}
	var hist_v: Variant = raw.get("history", {})
	if hist_v is Dictionary:
		for key: Variant in (hist_v as Dictionary).keys():
			var date: String = str(key)
			var entry_v: Variant = (hist_v as Dictionary)[key]
			if not is_valid_date(date) or not entry_v is Dictionary:
				continue
			var entry: Dictionary = entry_v as Dictionary
			history[date] = {
				"ms": _as_int(entry.get("ms", 0)),
				"hints": _as_int(entry.get("hints", 0)),
				"flow": str(entry.get("flow", "")),
			}
	out["history"] = history
	var fw: String = str(raw.get("freeze_week", ""))
	out["freeze_week"] = fw if is_valid_date(fw) else ""
	out["freezes"] = maxi(0, _as_int(raw.get("freezes", 0)))
	var days: Array = []
	var days_v: Variant = raw.get("freeze_days", [])
	if days_v is Array:
		for item: Variant in days_v as Array:
			var d: String = str(item)
			if is_valid_date(d) and not days.has(d):
				days.append(d)
	out["freeze_days"] = days
	var board_v: Variant = raw.get("board", null)
	out["board"] = (board_v as Dictionary).duplicate(true) if board_v is Dictionary else null
	out["seen_unlock"] = bool(raw.get("seen_unlock", false))
	return out


static func is_solved(date: String) -> bool:
	var st: Dictionary = state()
	return (st["history"] as Dictionary).has(date) or (not date.is_empty() and str(st["last"]) == date)


## {} or {"ms", "hints", "flow"} of the date's solve.
static func result_for(date: String) -> Dictionary:
	var history: Dictionary = state()["history"] as Dictionary
	if not history.has(date):
		return {}
	return (history[date] as Dictionary).duplicate()


## The free freeze of date's week is still unused.
static func free_freeze_available(date: String) -> bool:
	return str(state()["freeze_week"]) != week_monday(date)


static func freezes_owned() -> int:
	return int(state()["freezes"])


## Buys one streak freeze for Rewards.FREEZE_PRICE fish. False (nothing changes) when fish are short.
static func buy_freeze() -> bool:
	var gs: Node = _game_state()
	if gs == null or not gs.has_method("spend_fish"):
		return false
	if not bool(gs.call("spend_fish", Rewards.FREEZE_PRICE)):
		return false
	var st: Dictionary = state()
	st["freezes"] = int(st["freezes"]) + 1
	_write(st)
	_flush()
	return true


## The live streak on `today`: alive when the last solve was today or yesterday, or the day before
## yesterday with a freeze (free for yesterday's week, or an owned one) able to cover yesterday.
static func streak_for(today_date: String) -> int:
	var st: Dictionary = state()
	var last: String = str(st["last"])
	if last.is_empty() or not is_valid_date(today_date):
		return 0
	var streak: int = int(st["streak"])
	var gap: int = day_index(today_date) - day_index(last)
	if gap <= 1:
		return streak   # gap < 0 only when the device clock went back: the streak is not broken
	if gap == 2:
		var missed: String = add_days(today_date, -1)
		if str(st["freeze_week"]) != week_monday(missed) or int(st["freezes"]) > 0:
			return streak
	return 0


static func best_streak() -> int:
	return int(state()["best"])


## Records a solved daily puzzle once per date and pays it. Returns {granted, fish, chest, total, streak,
## best, freeze_used, fish_before}; a date already solved returns granted false and changes nothing.
static func on_solved(date: String, ms: int, hints: int, flow: String) -> Dictionary:
	var gs: Node = _game_state()
	var fish_before: int = int(gs.get("fish")) if gs != null else 0
	var st: Dictionary = state()
	var r: Dictionary = {
		"granted": false,
		"fish": 0,
		"chest": 0,
		"total": 0,
		"streak": int(st["streak"]),
		"best": int(st["best"]),
		"freeze_used": false,
		"fish_before": fish_before,
		"new_cat": "",
	}
	var history: Dictionary = st["history"] as Dictionary
	var last: String = str(st["last"])
	if not is_valid_date(date) or history.has(date) or last == date:
		return r

	var streak: int = int(st["streak"])
	var freeze_used: bool = false
	if last.is_empty():
		streak = 1
	else:
		var gap: int = day_index(date) - day_index(last)
		if gap == 1:
			streak += 1
		elif gap == 2:
			var missed: String = add_days(date, -1)
			var missed_week: String = week_monday(missed)
			if str(st["freeze_week"]) != missed_week:
				st["freeze_week"] = missed_week
				freeze_used = true
			elif int(st["freezes"]) > 0:
				st["freezes"] = int(st["freezes"]) - 1
				freeze_used = true
			if freeze_used:
				streak += 1
				var days: Array = st["freeze_days"] as Array
				if not days.has(missed):
					days.append(missed)
				days.sort()
				while days.size() > FREEZE_DAYS_MAX:
					days.remove_at(0)
			else:
				streak = 1
		elif gap > 2:
			streak = 1
		# gap < 0: an older date (device clock went back): paid, but streak and "last" stay as they are.
	var newer: bool = last.is_empty() or day_index(date) > day_index(last)
	if newer:
		st["last"] = date
		st["streak"] = streak
		st["best"] = maxi(int(st["best"]), streak)
		st["board"] = null
	history[date] = {"ms": maxi(0, ms), "hints": maxi(0, hints), "flow": flow}
	_prune_history(history)

	var fish: int = Rewards.DAILY_FISH
	var chest: int = Rewards.WEEKLY_CHEST_FISH if newer and streak > 0 and streak % 7 == 0 else 0
	var total: int = fish + chest
	_write(st)
	if gs != null and gs.has_method("add_fish"):
		gs.call("add_fish", total)
	# Day 20: weekly chest unlocks a Common album cat; also check streak milestones (e.g. 30-day secret).
	var new_cat: String = ""
	if chest > 0:
		new_cat = CatAlbum.unlock_for_weekly_chest(int(st["streak"]))
	var milestones: PackedStringArray = CatAlbum.check_milestones()
	if new_cat.is_empty() and not milestones.is_empty():
		new_cat = milestones[0]
	_flush()

	r["granted"] = true
	r["fish"] = fish
	r["chest"] = chest
	r["total"] = total
	r["streak"] = int(st["streak"])
	r["best"] = int(st["best"])
	r["freeze_used"] = freeze_used
	r["new_cat"] = new_cat
	return r


# --- In-progress board ------------------------------------------------------------------------------

const _BOARD_DATE_KEY := "_daily_date"


## Stores the in-progress daily board of `date` (replaces any other date's board).
static func save_board(date: String, d: Dictionary) -> void:
	var st: Dictionary = state()
	var copy: Dictionary = d.duplicate(true)
	copy[_BOARD_DATE_KEY] = date
	st["board"] = copy
	_write(st)


## The saved board of `date`, or {} when there is none or it belongs to another date.
static func load_board(date: String) -> Dictionary:
	var board_v: Variant = state()["board"]
	if not board_v is Dictionary:
		return {}
	var board: Dictionary = board_v as Dictionary
	var board_date: String = str(board.get(_BOARD_DATE_KEY, ""))
	if board_date.is_empty():
		board_date = str(board.get("level_id", "")).trim_prefix("daily_")
	if board_date != date or date.is_empty():
		return {}
	var out: Dictionary = board.duplicate(true)
	out.erase(_BOARD_DATE_KEY)
	return out


static func clear_board() -> void:
	var st: Dictionary = state()
	if st["board"] == null:
		return
	st["board"] = null
	_write(st)


# --- Share ------------------------------------------------------------------------------------------

## events: Vector2i(ms, delta), delta +1 = blanket placed, -1 = removed / undone. FLOW_SLICES equal time
## slices: "G" only placements, "Y" any removal, "W" nothing happened. total_ms <= 0 -> all "G".
static func flow_squares(events: Array[Vector2i], total_ms: int) -> String:
	if total_ms <= 0:
		return "G".repeat(FLOW_SLICES)
	var placed: Array[bool] = []
	var removed: Array[bool] = []
	placed.resize(FLOW_SLICES)
	removed.resize(FLOW_SLICES)
	placed.fill(false)
	removed.fill(false)
	for e: Vector2i in events:
		var slice: int = clampi(int(float(e.x) * float(FLOW_SLICES) / float(total_ms)), 0, FLOW_SLICES - 1)
		if e.y < 0:
			removed[slice] = true
		elif e.y > 0:
			placed[slice] = true
	var out: String = ""
	for i: int in range(FLOW_SLICES):
		if removed[i]:
			out += "Y"
		elif placed[i]:
			out += "G"
		else:
			out += "W"
	return out


## Three lines that never give the solution away:
## "<TITLE> #<n>  <moon>", DAILY_SHARE_LINE (cats, cats, m:ss, hints, streak), the flow as coloured squares.
static func share_text(date: String, cats: int, ms: int, hints: int, streak: int, flow: String) -> String:
	var line1: String = "%s #%d  %s" % [_tr("TITLE"), puzzle_number(date), String.chr(_MOON)]
	var pattern: String = _tr("DAILY_SHARE_LINE")
	var time_text: String = format_time(ms)
	var line2: String = ""
	if pattern.count("%d") == 4 and pattern.count("%s") == 1:
		line2 = pattern % [cats, cats, time_text, hints, streak]
	else:
		line2 = "%d/%d | %s | %d | %d" % [cats, cats, time_text, hints, streak]
	var line3: String = ""
	for i: int in range(flow.length()):
		match flow[i]:
			"G":
				line3 += String.chr(_GREEN)
			"Y":
				line3 += String.chr(_YELLOW)
			"W":
				line3 += String.chr(_WHITE)
	return "%s\n%s\n%s" % [line1, line2, line3]


## "m:ss" like LevelCompleteOverlay.format_time.
static func format_time(ms: int) -> String:
	var total_s: int = floori(float(maxi(0, ms)) / 1000.0)
	return "%d:%02d" % [floori(float(total_s) / 60.0), total_s % 60]


## Monday..Sunday of date's week: "solved", "freeze", "missed", "today" (not solved yet), "future".
static func week_status(date: String) -> Array[String]:
	var out: Array[String] = []
	if not is_valid_date(date):
		return out
	var st: Dictionary = state()
	var history: Dictionary = st["history"] as Dictionary
	var last: String = str(st["last"])
	var days: Array = st["freeze_days"] as Array
	var today_index: int = day_index(date)
	var monday: String = week_monday(date)
	for i: int in range(7):
		var d: String = add_days(monday, i)
		if history.has(d) or d == last:
			out.append("solved")
		elif days.has(d):
			out.append("freeze")
		elif d == date:
			out.append("today")
		elif day_index(d) > today_index:
			out.append("future")
		else:
			out.append("missed")
	return out


static func seen_unlock() -> bool:
	return bool(state()["seen_unlock"])


static func mark_seen_unlock() -> void:
	var st: Dictionary = state()
	if bool(st["seen_unlock"]):
		return
	st["seen_unlock"] = true
	_write(st)


# --- Helpers ----------------------------------------------------------------------------------------

static func _defaults() -> Dictionary:
	return {
		"last": "",
		"streak": 0,
		"best": 0,
		"history": {},
		"freeze_week": "",
		"freezes": 0,
		"freeze_days": [],
		"board": null,
		"seen_unlock": false,
	}


static func _write(st: Dictionary) -> void:
	var sm: SaveManagerScript = _save_manager()
	if sm == null:
		return
	sm.set_value(SAVE_KEY, st.duplicate(true))


static func _flush() -> void:
	var sm: SaveManagerScript = _save_manager()
	if sm != null:
		sm.flush()


## Keeps the newest HISTORY_MAX dates.
static func _prune_history(history: Dictionary) -> void:
	if history.size() <= HISTORY_MAX:
		return
	var keys: Array = history.keys()
	keys.sort()
	for i: int in range(keys.size() - HISTORY_MAX):
		history.erase(keys[i])


static func _as_int(v: Variant) -> int:
	if v is int or v is float:
		return int(v)
	return 0


static func _fmt(y: int, m: int, d: int) -> String:
	return "%04d-%02d-%02d" % [y, m, d]


static func _days_in_month(y: int, m: int) -> int:
	if m == 2:
		var leap: bool = (y % 4 == 0 and y % 100 != 0) or y % 400 == 0
		return 29 if leap else 28
	if m == 4 or m == 6 or m == 9 or m == 11:
		return 30
	return 31


static func _tr(key: String) -> String:
	return str(TranslationServer.translate(key))


static func _inc(d: Dictionary, code: String) -> void:
	d[code] = int(d.get(code, 0)) + 1


static func _save_manager() -> SaveManagerScript:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		return null
	return tree.root.get_node_or_null("SaveManager") as SaveManagerScript


static func _game_state() -> Node:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		return null
	return tree.root.get_node_or_null("GameState")
