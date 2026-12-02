extends SceneTree
## Day 18: DailyPuzzle core (dates, levels, cache, streak, freezes, chest, flow, share, week strip).
## Uses a temporary save path and a temporary level cache; never touches the player's save or the
## journey level cache. Fixed dates only (2026-12-07 is a Monday).
## Run: godot --headless --path . --script res://tests/test_daily.gd

const TEST_SAVE: String = "user://test_daily_save.json"
const TEST_CACHE: String = "user://test_daily_levels/"
const MONDAY: String = "2026-12-07"

var _passed: int = 0
var _failed: int = 0
var _sm: Node = null
var _gs: Node = null
var _old_path: String = ""
var _old_persist: bool = true
var _old_fish: int = 100
var _old_level: int = 1
var _old_locale: String = "en"
var _old_cache: String = ""


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t0: int = Time.get_ticks_msec()
	_old_locale = TranslationServer.get_locale()
	_sm = root.get_node_or_null(^"SaveManager")
	_gs = root.get_node_or_null(^"GameState")
	_check(_sm != null and _gs != null, "SaveManager and GameState autoloads present")
	if _sm == null or _gs == null:
		print("Daily tests finished: %d passed, %d failed" % [_passed, _failed])
		quit(1)
		return
	_old_path = str(_sm.get("save_path"))
	_old_persist = bool(_sm.get("persist"))
	_old_fish = int(_gs.get("fish"))
	_old_level = int(_gs.get("current_level"))
	_old_cache = DailyPuzzle.cache_dir
	DailyPuzzle.cache_dir = TEST_CACHE
	_remove_test_cache()
	_reset_save()

	_test_date_math()
	_test_spec_and_params()
	_test_unlock_and_seen()
	_test_flow_squares()
	_test_share_text()
	_test_streak_rules()
	_test_owned_freeze()
	_test_chest_and_history()
	_test_buy_freeze()
	_test_streak_for()
	_test_week_status()
	_test_board()
	_test_reload_types()
	_test_levels_week()
	_test_determinism_and_cache()
	await _test_prebuild()

	_restore()
	print("Daily tests took %d ms" % (Time.get_ticks_msec() - t0))
	print("Daily tests finished: %d passed, %d failed" % [_passed, _failed])
	quit(1 if _failed > 0 else 0)


# ---------------------------------------------------------------------------
# Temp save / cache
# ---------------------------------------------------------------------------

func _stop_save_debounce() -> void:
	var timer_v: Variant = _sm.get("_debounce_timer")
	if timer_v is Timer:
		(timer_v as Timer).stop()


func _cleanup_temp_save_files() -> void:
	for p: String in [TEST_SAVE, TEST_SAVE + ".bak", TEST_SAVE + ".tmp"]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))


func _reset_save(fish: int = 100) -> void:
	_stop_save_debounce()
	_cleanup_temp_save_files()
	_sm.set("save_path", TEST_SAVE)
	_sm.set("persist", true)
	_sm.call("load_data")
	_gs.set("fish", fish)
	_sm.call("set_value", "fish", fish)
	_gs.set("current_level", 30)


func _remove_test_cache() -> void:
	var dir: DirAccess = DirAccess.open(TEST_CACHE)
	if dir == null:
		return
	for f: String in dir.get_files():
		DirAccess.remove_absolute(TEST_CACHE.path_join(f))
	DirAccess.remove_absolute(TEST_CACHE)


func _restore() -> void:
	_stop_save_debounce()
	_cleanup_temp_save_files()
	_sm.set("save_path", _old_path)
	_sm.set("persist", _old_persist)
	_sm.call("load_data")
	_gs.set("fish", _old_fish)
	_gs.set("current_level", _old_level)
	TranslationServer.set_locale(_old_locale)
	_remove_test_cache()
	DailyPuzzle.cache_dir = _old_cache
	_check(str(_sm.get("save_path")) == _old_path, "SaveManager.save_path restored")
	_check(not FileAccess.file_exists(TEST_SAVE), "temp save file cleaned up")
	_check(not DirAccess.dir_exists_absolute(TEST_CACHE), "temp level cache cleaned up")


# ---------------------------------------------------------------------------
# Dates
# ---------------------------------------------------------------------------

func _test_date_math() -> void:
	var adds: Array[Array] = [
		["2026-12-31", 1, "2027-01-01"],
		["2027-01-01", -1, "2026-12-31"],
		["2026-01-31", 1, "2026-02-01"],
		["2026-03-01", -1, "2026-02-28"],
		["2027-02-28", 1, "2027-03-01"],
		["2028-02-28", 1, "2028-02-29"],
		["2028-02-29", 1, "2028-03-01"],
		["2028-03-01", -1, "2028-02-29"],
		["2026-04-30", 1, "2026-05-01"],
		["2026-12-07", 7, "2026-12-14"],
		["2026-12-07", 365, "2027-12-07"],
		["2026-12-07", 0, "2026-12-07"],
	]
	for a: Array in adds:
		var got: String = DailyPuzzle.add_days(str(a[0]), int(a[1]))
		_check(got == str(a[2]), "add_days(%s, %d) == %s (got %s)" % [a[0], a[1], a[2], got])

	_check(DailyPuzzle.day_index("1970-01-01") == 0, "day_index 1970-01-01 == 0")
	_check(DailyPuzzle.day_index("1970-01-02") == 1, "day_index 1970-01-02 == 1")
	_check(DailyPuzzle.day_index("2027-01-01") - DailyPuzzle.day_index("2026-01-01") == 365, "2026 has 365 days")
	_check(DailyPuzzle.day_index("2029-01-01") - DailyPuzzle.day_index("2028-01-01") == 366, "2028 has 366 days")
	_check(DailyPuzzle.unix_from_date("1970-01-02") == 86400, "unix_from_date is midnight UTC")
	for d: String in ["2026-01-01", "2026-12-31", "2028-02-29", "2027-03-01", "2030-07-15"]:
		_check(DailyPuzzle.date_from_unix(DailyPuzzle.unix_from_date(d)) == d, "unix round trip %s" % d)
	_check(DailyPuzzle.date_from_unix(DailyPuzzle.unix_from_date("2026-12-07") + 86399) == "2026-12-07",
		"date_from_unix: last second of the day is the same date")

	var valid: Dictionary = {
		"2026-12-07": true, "2028-02-29": true, "2000-02-29": true, "2026-12-31": true,
		"2026-02-29": false, "2100-02-29": false, "2026-13-01": false, "2026-00-10": false,
		"2026-04-31": false, "2026-12-00": false, "2026-1-01": false, "2026/12/07": false,
		"abcd-ef-gh": false, "": false, "2026-12-07x": false, " 2026-12-07": false,
	}
	for key: Variant in valid.keys():
		_check(DailyPuzzle.is_valid_date(str(key)) == bool(valid[key]), "is_valid_date('%s') == %s" % [key, valid[key]])

	var weekdays: Dictionary = {
		"2026-12-07": 1, "2026-12-08": 2, "2026-12-09": 3, "2026-12-10": 4, "2026-12-11": 5,
		"2026-12-12": 6, "2026-12-13": 7, "1970-01-01": 4, "2026-01-01": 4, "2024-02-29": 4,
		"2027-01-01": 5, "2028-02-29": 2,
	}
	for key: Variant in weekdays.keys():
		var got_wd: int = DailyPuzzle.weekday(str(key))
		_check(got_wd == int(weekdays[key]), "weekday(%s) == %d (got %d)" % [key, weekdays[key], got_wd])

	_check(DailyPuzzle.week_monday("2026-12-13") == MONDAY, "week_monday of Sunday")
	_check(DailyPuzzle.week_monday(MONDAY) == MONDAY, "week_monday of Monday is itself")
	_check(DailyPuzzle.week_monday("2027-01-01") == "2026-12-28", "week_monday across the year end")
	_check(DailyPuzzle.week_monday("2028-03-01") == "2028-02-28", "week_monday across the leap day")
	_check(DailyPuzzle.puzzle_number(DailyPuzzle.EPOCH) == 1, "EPOCH is puzzle #1")
	_check(DailyPuzzle.puzzle_number("2026-01-02") == 2, "the day after EPOCH is #2")
	_check(DailyPuzzle.puzzle_number(MONDAY) == 341, "2026-12-07 is puzzle #341")
	_check(DailyPuzzle.puzzle_number("2027-01-01") == 366, "2027-01-01 is puzzle #366")
	_check(DailyPuzzle.is_valid_date(DailyPuzzle.today()), "today() is a valid YYYY-MM-DD date")


func _test_spec_and_params() -> void:
	var want: Array[Vector3i] = [
		Vector3i(7, 7, 3), Vector3i(7, 8, 4), Vector3i(8, 8, 4), Vector3i(8, 9, 5),
		Vector3i(9, 9, 5), Vector3i(9, 10, 6), Vector3i(10, 10, 7),
	]
	for i: int in range(7):
		var date: String = DailyPuzzle.add_days(MONDAY, i)
		var s: Dictionary = DailyPuzzle.spec(date)
		var got: Vector3i = Vector3i(int(s.get("width", 0)), int(s.get("height", 0)), int(s.get("tier", 0)))
		_check(got == want[i], "spec(%s) == %s (got %s)" % [date, str(want[i]), str(got)])
		_check(got.y >= got.x, "spec(%s) is portrait" % date)
		_check(DailyPuzzle.spec(DailyPuzzle.add_days(date, 7)) == s, "spec repeats every week (%s)" % date)

	_check(DailyPuzzle.seed_for(MONDAY, 0) == LevelPlan.fnv1a_32("daily:2026-12-07:0"), "seed_for is FNV-1a of daily:<date>:<attempt>")
	_check(DailyPuzzle.seed_for(MONDAY, 0) != DailyPuzzle.seed_for(MONDAY, 1), "seed differs per attempt")
	_check(DailyPuzzle.seed_for(MONDAY, 0) != DailyPuzzle.seed_for("2026-12-14", 0), "seed differs per date")

	var p: GenParams = DailyPuzzle.params("2026-12-13", 3)
	_check(p.width == 10 and p.height == 10 and p.tier == 7, "params size/tier from spec")
	_check(p.seed == DailyPuzzle.seed_for("2026-12-13", 3), "params seed")
	_check(p.obstacles == 0 and p.kinds.is_empty() and p.mask_rows.is_empty(), "params: no obstacles, kinds or mask")
	_check(p.min_area == LevelPlan.DEFAULT_MIN_AREA and p.max_area == LevelPlan.DEFAULT_MAX_AREA, "params area range")
	_check(p.id == "daily_2026-12-13", "params id")


func _test_unlock_and_seen() -> void:
	_reset_save()
	_check(DailyPuzzle.UNLOCK_LEVEL == 21, "UNLOCK_LEVEL == 21")
	_check(not DailyPuzzle.is_unlocked(5) and not DailyPuzzle.is_unlocked(20), "locked before level 21")
	_check(DailyPuzzle.is_unlocked(21) and DailyPuzzle.is_unlocked(500), "unlocked from level 21")
	_check(not DailyPuzzle.seen_unlock(), "seen_unlock false on a fresh save")
	DailyPuzzle.mark_seen_unlock()
	_check(DailyPuzzle.seen_unlock(), "mark_seen_unlock sets it")
	var st: Dictionary = DailyPuzzle.state()
	_check(str(st.get("last", "x")) == "" and int(st.get("streak", -1)) == 0 and int(st.get("best", -1)) == 0
		and (st.get("history", null) as Dictionary).is_empty() and str(st.get("freeze_week", "x")) == ""
		and int(st.get("freezes", -1)) == 0 and (st.get("freeze_days", null) as Array).is_empty()
		and st.get("board", 1) == null, "state() defaults %s" % str(st))
	(st["history"] as Dictionary)["2026-01-01"] = {"ms": 1, "hints": 0, "flow": "G"}
	_check(not DailyPuzzle.is_solved("2026-01-01"), "state() is a deep copy")


# ---------------------------------------------------------------------------
# Flow and share
# ---------------------------------------------------------------------------

func _test_flow_squares() -> void:
	var none: Array[Vector2i] = []
	_check(DailyPuzzle.flow_squares(none, 0) == "GGGGG", "total_ms 0 -> GGGGG")
	_check(DailyPuzzle.flow_squares(none, -5) == "GGGGG", "total_ms < 0 -> GGGGG")
	_check(DailyPuzzle.flow_squares(none, 1000) == "WWWWW", "no events -> WWWWW")
	var smooth: Array[Vector2i] = [Vector2i(100, 1), Vector2i(300, 1), Vector2i(500, 1), Vector2i(700, 1), Vector2i(900, 1)]
	_check(DailyPuzzle.flow_squares(smooth, 1000) == "GGGGG", "a placement in every slice -> GGGGG")
	var bumpy: Array[Vector2i] = [Vector2i(100, 1), Vector2i(250, -1)]
	_check(DailyPuzzle.flow_squares(bumpy, 1000) == "GYWWW", "removal marks its slice yellow (%s)" % DailyPuzzle.flow_squares(bumpy, 1000))
	var mixed: Array[Vector2i] = [Vector2i(410, 1), Vector2i(420, -1), Vector2i(430, 1)]
	_check(DailyPuzzle.flow_squares(mixed, 1000) == "WWYWW", "placement + removal in one slice -> Y")
	var edges: Array[Vector2i] = [Vector2i(-20, 1), Vector2i(1000, 1), Vector2i(5000, -1)]
	_check(DailyPuzzle.flow_squares(edges, 1000) == "GWWWY", "out-of-range ms clamp to the first/last slice (%s)" % DailyPuzzle.flow_squares(edges, 1000))
	var boundary: Array[Vector2i] = [Vector2i(199, 1), Vector2i(200, -1)]
	_check(DailyPuzzle.flow_squares(boundary, 1000) == "GYWWW", "slice boundaries")


func _test_share_text() -> void:
	var green: String = String.chr(0x1F7E9)
	var yellow: String = String.chr(0x1F7E8)
	var white: String = String.chr(0x2B1C)
	var moon: String = String.chr(0x1F319)
	TranslationServer.set_locale("en")
	var text: String = DailyPuzzle.share_text(MONDAY, 9, 192000, 0, 12, "GGYGW")
	var lines: PackedStringArray = text.split("\n")
	_check(lines.size() == 3, "share_text has three lines (%d)" % lines.size())
	if lines.size() == 3:
		_check(lines[0] == "Sleepy Cats #341  " + moon, "share line 1 (%s)" % lines[0])
		_check(lines[1] == "9/9 cats asleep | 3:12 | Hints 0 | Streak 12", "share line 2 (%s)" % lines[1])
		_check(lines[2] == green + green + yellow + green + white, "share line 3 squares")
	TranslationServer.set_locale("tr")
	var tr_text: String = DailyPuzzle.share_text(MONDAY, 14, 65000, 2, 3, "GGGGG")
	var tr_lines: PackedStringArray = tr_text.split("\n")
	_check(tr_lines.size() == 3 and tr_lines[0].begins_with("Uykucu Kediler #341"), "share text in Turkish (%s)" % tr_text)
	_check(tr_lines.size() == 3 and tr_lines[1].contains("14/14") and tr_lines[1].contains("1:05")
		and tr_lines[1].contains("2") and tr_lines[1].contains("3"), "Turkish share line 2 (%s)" % tr_text)
	TranslationServer.set_locale("en")
	_check(DailyPuzzle.format_time(0) == "0:00" and DailyPuzzle.format_time(59999) == "0:59"
		and DailyPuzzle.format_time(192000) == "3:12" and DailyPuzzle.format_time(3600000) == "60:00",
		"format_time m:ss")


# ---------------------------------------------------------------------------
# Streak, freezes, chest
# ---------------------------------------------------------------------------

func _d(offset: int) -> String:
	return DailyPuzzle.add_days(MONDAY, offset)


func _solve(offset: int, ms: int = 60000, hints: int = 0) -> Dictionary:
	return DailyPuzzle.on_solved(_d(offset), ms, hints, "GGGGG")


func _test_streak_rules() -> void:
	_reset_save(100)
	# First solve.
	var r1: Dictionary = _solve(0, 90000, 1)
	_check(bool(r1.get("granted", false)) and int(r1.get("streak", 0)) == 1 and int(r1.get("best", 0)) == 1
		and int(r1.get("fish", 0)) == 25 and int(r1.get("chest", -1)) == 0 and int(r1.get("total", 0)) == 25
		and not bool(r1.get("freeze_used", true)) and int(r1.get("fish_before", -1)) == 100,
		"first solve: streak 1, 25 fish (%s)" % str(r1))
	_check(int(_gs.get("fish")) == 125 and int(_sm.call("get_value", "fish", -1)) == 125, "fish paid through GameState and saved")
	_check(DailyPuzzle.is_solved(_d(0)) and not DailyPuzzle.is_solved(_d(1)), "is_solved")
	_check(DailyPuzzle.result_for(_d(0)) == {"ms": 90000, "hints": 1, "flow": "GGGGG"}, "result_for (%s)" % str(DailyPuzzle.result_for(_d(0))))
	_check(DailyPuzzle.result_for(_d(1)).is_empty(), "result_for unsolved date is {}")
	_check(_sm.call("get_value", "board_in_progress", 1) == null and int(_sm.call("get_value", "current_level", 0)) == 1,
		"journey save untouched by a daily solve")

	# Same date twice.
	var again: Dictionary = _solve(0)
	_check(not bool(again.get("granted", true)) and int(again.get("total", -1)) == 0
		and int(again.get("streak", 0)) == 1 and int(again.get("fish_before", -1)) == 125 and int(_gs.get("fish")) == 125,
		"same date twice: granted false, nothing changes (%s)" % str(again))
	_check(DailyPuzzle.result_for(_d(0))["ms"] == 90000, "second solve does not overwrite history")

	# Consecutive day.
	var r2: Dictionary = _solve(1)
	_check(bool(r2.get("granted", false)) and int(r2.get("streak", 0)) == 2 and int(r2.get("best", 0)) == 2,
		"consecutive day: streak 2 (%s)" % str(r2))

	# One missed day (Wednesday), the week's free freeze covers it.
	_check(DailyPuzzle.free_freeze_available(_d(3)), "free freeze available before use")
	var r3: Dictionary = _solve(3)
	_check(bool(r3.get("granted", false)) and int(r3.get("streak", 0)) == 3 and bool(r3.get("freeze_used", false)),
		"one missed day with the free freeze: streak continues (%s)" % str(r3))
	var st: Dictionary = DailyPuzzle.state()
	_check(str(st["freeze_week"]) == MONDAY, "freeze_week is the missed day's monday")
	_check((st["freeze_days"] as Array).has(_d(2)), "missed day listed in freeze_days")
	_check(not DailyPuzzle.free_freeze_available(_d(3)) and DailyPuzzle.free_freeze_available(_d(7)),
		"free freeze used this week, available again next week")

	# Second miss in the same week without an owned freeze: streak restarts.
	var r4: Dictionary = _solve(5)
	_check(bool(r4.get("granted", false)) and int(r4.get("streak", 0)) == 1 and not bool(r4.get("freeze_used", true))
		and int(r4.get("best", 0)) == 3, "second miss in the week without a freeze: streak 1, best kept (%s)" % str(r4))
	_check(not (DailyPuzzle.state()["freeze_days"] as Array).has(_d(4)), "uncovered missed day not in freeze_days")

	# Missed Sunday is covered by the NEXT week's free freeze (Sunday belongs to the week of 12-07: used).
	# Missed Monday 12-14 belongs to the week of 12-14: free.
	var r5: Dictionary = _solve(6)    # Sunday 12-13, streak 2
	var r6: Dictionary = _solve(8)    # Tuesday 12-15, Monday 12-14 missed
	_check(int(r5.get("streak", 0)) == 2 and int(r6.get("streak", 0)) == 3 and bool(r6.get("freeze_used", false)),
		"missed Monday uses the new week's free freeze (%s)" % str(r6))
	_check(str(DailyPuzzle.state()["freeze_week"]) == _d(7), "freeze_week moved to the new week")

	# Two missed days: streak restarts.
	var r7: Dictionary = _solve(11)
	_check(bool(r7.get("granted", false)) and int(r7.get("streak", 0)) == 1 and not bool(r7.get("freeze_used", true)),
		"two missed days: streak 1 (%s)" % str(r7))
	_check(DailyPuzzle.best_streak() == 3, "best_streak keeps the best (%d)" % DailyPuzzle.best_streak())
	_check(int(_gs.get("fish")) == 100 + 25 * 7, "fish: 7 paid solves (%d)" % int(_gs.get("fish")))

	# An older date (device clock went back) pays once but keeps streak and last.
	var old: Dictionary = _solve(9)
	var st2: Dictionary = DailyPuzzle.state()
	_check(bool(old.get("granted", false)) and int(st2["streak"]) == 1 and str(st2["last"]) == _d(11),
		"older date: paid, streak/last unchanged (%s)" % str(old))
	_check(not bool(_solve(9).get("granted", true)), "older date solved twice: granted false")


func _test_owned_freeze() -> void:
	_reset_save(100)
	_solve(0)
	_solve(1)
	_solve(3)                       # free freeze covers Wednesday
	_gs.set("fish", 200)
	_check(DailyPuzzle.buy_freeze() and DailyPuzzle.freezes_owned() == 1, "bought one freeze")
	var r: Dictionary = _solve(5)   # Friday missed: owned freeze covers it
	_check(bool(r.get("freeze_used", false)) and int(r.get("streak", 0)) == 4 and DailyPuzzle.freezes_owned() == 0,
		"second miss in the week with an owned freeze: streak continues, freeze spent (%s)" % str(r))
	var days: Array = DailyPuzzle.state()["freeze_days"] as Array
	_check(days.has(_d(2)) and days.has(_d(4)), "both covered days in freeze_days %s" % str(days))
	_check(str(DailyPuzzle.state()["freeze_week"]) == MONDAY, "owned freeze does not change freeze_week")


func _test_chest_and_history() -> void:
	_reset_save(0)
	var chests: Array[int] = []
	for i: int in range(14):
		var r: Dictionary = _solve(i)
		_check(int(r.get("streak", 0)) == i + 1, "streak day %d" % (i + 1))
		chests.append(int(r.get("chest", -1)))
		if (i + 1) % 7 == 0:
			_check(int(r.get("total", 0)) == 125, "day %d: 25 + 100 chest" % (i + 1))
	var want: Array[int] = []
	for i: int in range(14):
		want.append(100 if (i + 1) % 7 == 0 else 0)
	_check(chests == want, "chest only on streak day 7 and 14 %s" % str(chests))
	_check(int(_gs.get("fish")) == 14 * 25 + 200, "fish after 14 days (%d)" % int(_gs.get("fish")))

	for i: int in range(14, 70):
		_solve(i)
	var st: Dictionary = DailyPuzzle.state()
	var history: Dictionary = st["history"] as Dictionary
	_check(history.size() == DailyPuzzle.HISTORY_MAX, "history keeps the newest %d (%d)" % [DailyPuzzle.HISTORY_MAX, history.size()])
	_check(not history.has(_d(0)) and history.has(_d(69)) and history.has(_d(10)), "oldest history entries dropped")
	_check(int(st["streak"]) == 70 and int(st["best"]) == 70, "streak 70")
	_check(not bool(_solve(69).get("granted", true)), "last date still counts as solved")


func _test_buy_freeze() -> void:
	_reset_save(Rewards.FREEZE_PRICE - 1)
	_check(not DailyPuzzle.buy_freeze(), "buy_freeze fails with too few fish")
	_check(int(_gs.get("fish")) == Rewards.FREEZE_PRICE - 1 and DailyPuzzle.freezes_owned() == 0, "nothing changes when short")
	_gs.set("fish", Rewards.FREEZE_PRICE + 5)
	_check(DailyPuzzle.buy_freeze(), "buy_freeze succeeds with enough fish")
	_check(int(_gs.get("fish")) == 5 and int(_sm.call("get_value", "fish", -1)) == 5, "price paid and saved")
	_check(DailyPuzzle.freezes_owned() == 1, "one freeze owned")


func _test_streak_for() -> void:
	_reset_save()
	_check(DailyPuzzle.streak_for(MONDAY) == 0, "streak_for with no history is 0")
	_solve(0)
	_check(DailyPuzzle.streak_for(_d(0)) == 1, "streak_for on the solved day")
	_check(DailyPuzzle.streak_for(_d(1)) == 1, "streak_for the next day (not solved yet)")
	_check(DailyPuzzle.streak_for(_d(2)) == 1, "streak_for two days later: the free freeze can still cover")
	_check(DailyPuzzle.streak_for(_d(3)) == 0, "streak_for three days later: broken")
	_solve(1)
	_solve(3)   # free freeze used for Wednesday
	_check(DailyPuzzle.streak_for(_d(5)) == 0, "streak_for: free freeze used, none owned -> 0")
	_gs.set("fish", 500)
	DailyPuzzle.buy_freeze()
	_check(DailyPuzzle.streak_for(_d(5)) == 3, "streak_for: owned freeze keeps it alive")
	_solve(5)   # owned freeze spent, streak 4 (last = Saturday 12-12)
	_check(DailyPuzzle.streak_for(_d(7)) == 0, "streak_for Monday after a missed Sunday of a used week -> 0")
	_check(DailyPuzzle.streak_for(_d(6)) == 4, "streak_for the next day")


func _test_week_status() -> void:
	_reset_save()
	_solve(0)
	_solve(1)
	_solve(3)   # Wednesday covered by the free freeze
	var s: Array[String] = DailyPuzzle.week_status(_d(4))
	_check(s == ["solved", "solved", "freeze", "solved", "today", "future", "future"], "week_status Friday %s" % str(s))
	s = DailyPuzzle.week_status(_d(6))
	_check(s == ["solved", "solved", "freeze", "solved", "missed", "missed", "today"], "week_status Sunday %s" % str(s))
	s = DailyPuzzle.week_status(_d(3))
	_check(s == ["solved", "solved", "freeze", "solved", "future", "future", "future"], "week_status on a solved today %s" % str(s))
	s = DailyPuzzle.week_status(_d(7))
	_check(s == ["today", "future", "future", "future", "future", "future", "future"], "week_status next Monday %s" % str(s))


func _test_board() -> void:
	_reset_save()
	var journey: Dictionary = {"level_id": "lvl_30", "level_number": 30, "blankets": []}
	_sm.call("set_value", "board_in_progress", journey.duplicate(true))
	_check(DailyPuzzle.load_board(MONDAY).is_empty(), "no daily board yet")
	var board: Dictionary = {"level_id": "daily_2026-12-07", "blankets": [{"x": 1, "y": 2, "w": 2, "h": 1}],
		"session": {"ms": 1234}}
	DailyPuzzle.save_board(MONDAY, board)
	_check(DailyPuzzle.load_board(MONDAY) == board, "board round trip (%s)" % str(DailyPuzzle.load_board(MONDAY)))
	_check(DailyPuzzle.load_board(_d(1)).is_empty(), "another date's board is {}")
	_check(_sm.call("get_value", "board_in_progress", null) == journey, "journey board_in_progress untouched")
	DailyPuzzle.clear_board()
	_check(DailyPuzzle.load_board(MONDAY).is_empty(), "clear_board")
	DailyPuzzle.save_board(MONDAY, board)
	_solve(0)
	_check(DailyPuzzle.load_board(MONDAY).is_empty(), "on_solved clears the board")
	_check(_sm.call("get_value", "board_in_progress", null) == journey, "journey board_in_progress untouched after solve")


func _test_reload_types() -> void:
	_reset_save()
	_solve(0, 61000, 2)
	_solve(1)
	DailyPuzzle.mark_seen_unlock()
	_sm.call("flush")
	_sm.call("load_data")
	var st: Dictionary = DailyPuzzle.state()
	_check(typeof(st["streak"]) == TYPE_INT and int(st["streak"]) == 2, "streak is an int after reload")
	var e: Dictionary = DailyPuzzle.result_for(MONDAY)
	_check(typeof(e.get("ms")) == TYPE_INT and int(e["ms"]) == 61000 and int(e["hints"]) == 2, "history ints after reload %s" % str(e))
	_check(DailyPuzzle.seen_unlock() and DailyPuzzle.is_solved(_d(1)), "state persists across reload")


# ---------------------------------------------------------------------------
# Levels
# ---------------------------------------------------------------------------

func _test_levels_week() -> void:
	for i: int in range(7):
		var date: String = _d(i)
		var t: int = Time.get_ticks_msec()
		var level: LevelData = DailyPuzzle.load_level(date)
		var ms: int = Time.get_ticks_msec() - t
		_check(level != null, "daily level built for %s" % date)
		if level == null:
			continue
		var s: Dictionary = DailyPuzzle.spec(date)
		_check(level.width == int(s["width"]) and level.height == int(s["height"]),
			"%s size %dx%d" % [date, level.width, level.height])
		_check(level.id == "daily_" + date and level.tag == "daily", "%s id/tag" % date)
		_check(level.validate().is_empty(), "%s validates %s" % [date, str(level.validate())])
		_check(Solver.count_solutions(level, 2) == 1, "%s has exactly one solution" % date)
		var m: Dictionary = Difficulty.measure(level)
		_check(bool(m.get("solvable", false)), "%s is logic-solvable" % date)
		_check(int(s["tier"]) >= 7 or not bool(m.get("lookahead", true)), "%s needs no lookahead below T7" % date)
		_check(level.tier == int(m.get("tier", -1)), "%s tier is the measured tier" % date)
		var plain: bool = true
		for c: int in level.cells:
			if c != LevelData.CELL_EMPTY:
				plain = false
		for cat: CatData in level.cats:
			if cat.kind != CatData.Kind.NORMAL:
				plain = false
		_check(plain, "%s: no obstacles, voids or special cats" % date)
		_check(FileAccess.file_exists(DailyPuzzle.cache_path(date)), "%s cached" % date)
		print("  daily %s %dx%d target T%d -> T%d (score %.1f, %d cats, %d ms)" % [date, level.width, level.height,
			int(s["tier"]), level.tier, float(m.get("score", 0.0)), level.cats.size(), ms])
	_check(DailyPuzzle.cache_path(MONDAY).begins_with(TEST_CACHE), "cache lives in the test folder")


func _test_determinism_and_cache() -> void:
	var cached: LevelData = DailyPuzzle.load_cached(MONDAY)
	_check(cached != null, "load_cached returns the cached Monday")
	var a: LevelData = DailyPuzzle.build(MONDAY)
	var b: LevelData = DailyPuzzle.build(MONDAY)
	var ja: String = JSON.stringify(a.to_dict()) if a != null else "a"
	var jb: String = JSON.stringify(b.to_dict()) if b != null else "b"
	_check(ja == jb, "two builds of one date are identical")
	_check(cached != null and JSON.stringify(cached.to_dict()) == ja, "cache round trip equals a fresh build")
	var other: LevelData = DailyPuzzle.build("2026-12-14")
	_check(other != null and JSON.stringify(other.to_dict()) != ja, "different dates give different levels")

	# Broken cache file is rebuilt.
	var f: FileAccess = FileAccess.open(DailyPuzzle.cache_path(MONDAY), FileAccess.WRITE)
	f.store_string("{ not json")
	f.close()
	_check(DailyPuzzle.load_cached(MONDAY) == null, "broken cache is ignored")
	var rebuilt: LevelData = DailyPuzzle.load_level(MONDAY)
	_check(rebuilt != null and JSON.stringify(rebuilt.to_dict()) == ja, "broken cache is rebuilt identically")
	_check(DailyPuzzle.load_cached(MONDAY) != null, "rebuilt level cached again")
	# A cache file holding another date's level is rejected.
	var wrong: FileAccess = FileAccess.open(DailyPuzzle.cache_path("2026-12-14"), FileAccess.WRITE)
	wrong.store_string(ja)
	wrong.close()
	_check(DailyPuzzle.load_cached("2026-12-14") == null, "cache with another date's id is rejected")

	DailyPuzzle.prune_cache(MONDAY)
	var dir: DirAccess = DirAccess.open(TEST_CACHE)
	var files: PackedStringArray = dir.get_files() if dir != null else PackedStringArray()
	_check(files.size() == 1 and files[0] == "2026-12-07.json", "prune_cache keeps only the given date %s" % str(files))


func _test_prebuild() -> void:
	var date: String = "2026-12-21"   # Monday (7x7)
	_check(not FileAccess.file_exists(DailyPuzzle.cache_path(date)), "prebuild date not cached yet")
	DailyPuzzle.prebuild(date)
	DailyPuzzle.prebuild(date)
	_check(DailyPuzzle.is_prebuilding(date) or FileAccess.file_exists(DailyPuzzle.cache_path(date)), "prebuild started")
	var waited: int = 0
	while DailyPuzzle.is_prebuilding(date) and waited < 120000:
		await create_timer(0.05).timeout
		waited += 50
	_check(not DailyPuzzle.is_prebuilding(date), "prebuild finished")
	_check(FileAccess.file_exists(DailyPuzzle.cache_path(date)), "prebuild wrote the cache")
	var cached: LevelData = DailyPuzzle.load_cached(date)
	var fresh: LevelData = DailyPuzzle.build(date)
	_check(cached != null and fresh != null and JSON.stringify(cached.to_dict()) == JSON.stringify(fresh.to_dict()),
		"prebuilt level equals a fresh build")
	DailyPuzzle.prebuild(date)
	_check(not DailyPuzzle.is_prebuilding(date), "prebuild of a cached date does nothing")


func _check(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		print("FAIL: " + label)
