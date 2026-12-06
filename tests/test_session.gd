extends SceneTree
## Day 8: LevelSession timing / serialisation, Progress statistics, SaveManager v1 -> v2 migration and
## .bak recovery. Works only on a temporary save path; the player's save is never written.
## Run: godot --headless --path . --script res://tests/test_session.gd

const SaveManagerScript = preload("res://scripts/autoload/save_manager.gd")
const TEST_SAVE_PATH := "user://test_session_save.json"

var _passed: int = 0
var _failed: int = 0
var _sm: SaveManagerScript = null
var _orig_path: String = ""


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await _test_session_timing()
	_test_session_cap()
	_test_session_dict()

	_sm = root.get_node_or_null("SaveManager") as SaveManagerScript
	_check(_sm != null, "SaveManager autoload present")
	if _sm != null:
		_orig_path = _sm.save_path
		_sm.save_path = TEST_SAVE_PATH
		_delete_test_files()
		_sm.load_data()
		_test_defaults()
		_test_progress()
		_test_migration()
		_test_backup_recovery()
		# Restore the real save in memory (nothing dirty, so nothing is written).
		_delete_test_files()
		_sm.save_path = _orig_path
		_sm.load_data()
		_check(_sm.save_path == _orig_path and not FileAccess.file_exists(TEST_SAVE_PATH) \
				and not FileAccess.file_exists(TEST_SAVE_PATH + ".bak"), "temp save files cleaned up, path restored")
	_finish()


# --- LevelSession ---------------------------------------------------------------------------------

func _test_session_timing() -> void:
	var s: LevelSession = LevelSession.new(5, "lvl_5")
	_check(s.level_number == 5 and s.level_id == "lvl_5" and s.elapsed_ms == 0 and not s.running \
			and s.current_ms() == 0, "new session is stopped at 0 ms")
	s.start()
	_check(s.running, "start() runs")
	await _wait_ms(150)
	var live: int = s.current_ms()
	_check(live >= 100 and s.elapsed_ms == 0, "current_ms counts the running span (%d ms)" % live)
	s.start()   # second start must not reset the span
	_check(s.current_ms() >= live, "start() while running keeps the span")
	s.pause()
	var first: int = s.elapsed_ms
	_check(not s.running and first >= 100, "pause() adds the span to elapsed_ms (%d)" % first)
	await _wait_ms(120)
	_check(s.elapsed_ms == first and s.current_ms() == first, "paused time does not count")
	s.pause()
	_check(s.elapsed_ms == first, "pause() twice adds nothing")
	s.start()
	await _wait_ms(100)
	s.pause()
	_check(s.elapsed_ms >= first + 70, "resume adds to the earlier time (%d -> %d)" % [first, s.elapsed_ms])


func _test_session_cap() -> void:
	var now: Array[int] = [1000]
	var s: LevelSession = LevelSession.new(1, "x")
	s.clock = func() -> int: return now[0]
	s.start()
	now[0] += 4000
	_check(s.current_ms() == 4000, "injected clock: 4 s span")
	now[0] += 60 * 60 * 1000
	_check(s.current_ms() == LevelSession.MAX_SPAN_MS, "one running span is capped at 10 minutes")
	s.pause()
	_check(s.elapsed_ms == LevelSession.MAX_SPAN_MS, "capped span stored on pause")
	s.start()
	now[0] += 2500
	s.pause()
	_check(s.elapsed_ms == LevelSession.MAX_SPAN_MS + 2500, "cap is per span, later spans still count")
	s.start()
	now[0] -= 50000   # clock went backwards
	_check(s.current_ms() == s.elapsed_ms, "backwards clock adds nothing")
	s.pause()
	_check(LevelSession.capped_span(0, 700000) == LevelSession.MAX_SPAN_MS and LevelSession.capped_span(10, 5) == 0 \
			and LevelSession.capped_span(100, 350) == 250, "capped_span helper")


func _test_session_dict() -> void:
	var now: Array[int] = [0]
	var s: LevelSession = LevelSession.new(42, "lvl_42")
	s.clock = func() -> int: return now[0]
	s.moves = 7
	s.undos = 2
	s.restarts = 1
	s.hints_used = 3
	s.start()
	now[0] = 83000
	var d: Dictionary = s.to_dict()
	_check(d.get("n") == 42 and d.get("id") == "lvl_42" and d.get("ms") == 83000 and d.get("moves") == 7 \
			and d.get("undos") == 2 and d.get("restarts") == 1 and d.get("hints") == 3, "to_dict keys and values (running span included)")
	_check(d.keys().size() == 8, "to_dict has exactly n,id,ms,moves,undos,restarts,hints,flags")
	# Through JSON, as in the save file (numbers come back as floats).
	var parsed: Variant = JSON.parse_string(JSON.stringify(d))
	var r: LevelSession = LevelSession.from_dict(parsed as Dictionary)
	_check(r.level_number == 42 and r.level_id == "lvl_42" and r.elapsed_ms == 83000 and r.moves == 7 \
			and r.undos == 2 and r.restarts == 1 and r.hints_used == 3, "from_dict round trip through JSON")
	_check(not r.running and r.current_ms() == 83000, "restored session is paused")
	var e: LevelSession = LevelSession.from_dict({})
	_check(e.level_number == 0 and e.level_id == "" and e.elapsed_ms == 0 and e.moves == 0, "from_dict({}) defaults")
	var neg: LevelSession = LevelSession.from_dict({"n": 3, "ms": -500})
	_check(neg.elapsed_ms == 0, "negative ms clamped to 0")


# --- Progress -------------------------------------------------------------------------------------

func _test_defaults() -> void:
	_check(int(_sm.get_value("version", 0)) == 2 and SaveManagerScript.SAVE_VERSION == 2, "SAVE_VERSION is 2")
	var stats: Variant = _sm.get_value("stats", null)
	_check(stats is Dictionary and int((stats as Dictionary).get("levels_completed", -1)) == 0 \
			and int((stats as Dictionary).get("play_ms", -1)) == 0 and (stats as Dictionary).get("best") is Dictionary, "default stats")
	var rec: Variant = _sm.get_value("recent", null)
	_check(rec is Array and (rec as Array).is_empty(), "default recent is empty")
	_check(Progress.levels_completed() == 0 and Progress.recent(5).is_empty() and Progress.best_for(3).is_empty(), "Progress on fresh save")


func _session(n: int, ms: int, moves: int, hints: int) -> LevelSession:
	var s: LevelSession = LevelSession.new(n, "lvl_%d" % n)
	s.elapsed_ms = ms
	s.moves = moves
	s.hints_used = hints
	s.undos = n % 3
	s.restarts = n % 2
	return s


func _level(tier: int) -> LevelData:
	var l: LevelData = LevelData.new()
	l.tier = tier
	return l


func _test_progress() -> void:
	var total_ms: int = 0
	for n: int in range(1, 26):
		Progress.record_completion(_level(1 + n % 10), n, _session(n, n * 1000, n + 4, n % 2))
		total_ms += n * 1000
	_check(Progress.levels_completed() == 25, "levels_completed counts every completion")
	var stats: Dictionary = _sm.get_value("stats", {}) as Dictionary
	_check(int(stats.get("play_ms", 0)) == total_ms, "play_ms sums the session times")
	var all: Array = Progress.recent(100)
	_check(all.size() == Progress.RECENT_MAX and Progress.RECENT_MAX == 20, "recent keeps at most 20")
	_check(int((all[0] as Dictionary).get("n")) == 6 and int((all[19] as Dictionary).get("n")) == 25, "recent drops the oldest, newest last")
	var last3: Array = Progress.recent(3)
	_check(last3.size() == 3 and int((last3[0] as Dictionary).get("n")) == 23 and int((last3[2] as Dictionary).get("n")) == 25, "recent(3) = newest three")
	var e: Dictionary = last3[2] as Dictionary
	_check(e.get("tier") == 1 + 25 % 10 and e.get("ms") == 25000 and e.get("hints") == 1 and e.get("undos") == 25 % 3 \
			and e.get("restarts") == 1 and e.keys().size() == 6, "recent entry fields")
	_check(Progress.recent(0).is_empty(), "recent(0) is empty")

	var b3: Dictionary = Progress.best_for(3)
	_check(b3 == {"ms": 3000, "moves": 7, "hints": 1}, "best_for(3) %s" % b3)
	_check(Progress.best_for(99).is_empty(), "best_for unknown level is {}")
	Progress.record_completion(_level(2), 3, _session(3, 9000, 50, 0))
	_check(Progress.best_for(3).get("ms") == 3000, "slower run does not replace best")
	Progress.record_completion(_level(2), 3, _session(3, 1500, 9, 2))
	_check(Progress.best_for(3) == {"ms": 1500, "moves": 9, "hints": 2}, "faster run replaces best")
	_check(Progress.levels_completed() == 27, "replays also count")

	Progress.record_completion(_level(1), 0, _session(0, 100, 1, 0))
	_check(Progress.levels_completed() == 27, "level number 0 (debug) is not recorded")
	Progress.record_completion(null, 30, null)
	_check(Progress.levels_completed() == 28 and int((Progress.recent(1)[0] as Dictionary).get("ms")) == 0, "null level/session still records")

	# Survives a save + reload (JSON floats come back as ints).
	_sm.flush()
	_sm.load_data()
	_check(Progress.levels_completed() == 28 and Progress.recent(100).size() == 20 \
			and Progress.best_for(3) == {"ms": 1500, "moves": 9, "hints": 2}, "progress survives save and reload")


# --- SaveManager migration / backup ---------------------------------------------------------------

func _test_migration() -> void:
	_delete_test_files()
	var v1: Dictionary = {
		"version": 1,
		"current_level": 7,
		"fish": 55,
		"hints": 2,
		"settings": {"music": 0.5, "sfx": 1.0, "ambient": 0.7, "haptics": false, "night_mode": 1,
				"left_handed": false, "reduce_motion": true, "language": "tr"},
		"board_in_progress": {"level_id": "lvl_7", "level_number": 7,
				"blankets": [{"x": 0, "y": 0, "w": 2, "h": 1, "c": 0}]},
	}
	_write_raw_file(TEST_SAVE_PATH, JSON.stringify(v1, "\t"))
	var d: Dictionary = _sm.load_data()
	_check(int(d.get("version", 0)) == 2, "v1 save migrated to version 2")
	_check(int(d.get("current_level", 0)) == 7 and int(d.get("fish", 0)) == 55 and int(d.get("hints", 0)) == 2, "v1 values kept")
	var settings: Dictionary = d.get("settings", {}) as Dictionary
	_check(settings.get("haptics") == false and settings.get("reduce_motion") == true and settings.get("language") == "tr", "v1 settings kept")
	var stats: Variant = d.get("stats", null)
	_check(stats is Dictionary and int((stats as Dictionary).get("levels_completed", -1)) == 0, "migration adds stats")
	_check(d.get("recent", null) is Array and (d.get("recent") as Array).is_empty(), "migration adds recent")
	var board: Variant = d.get("board_in_progress", null)
	_check(board is Dictionary and ((board as Dictionary).get("blankets") as Array).size() == 1, "old board kept")
	var sess: Variant = (board as Dictionary).get("session", null) if board is Dictionary else null
	_check(sess is Dictionary and int((sess as Dictionary).get("n", 0)) == 7 and str((sess as Dictionary).get("id", "")) == "lvl_7" \
			and int((sess as Dictionary).get("ms", -1)) == 0, "old board gets a fresh session")

	# _migrate directly: v2 data untouched, null board stays null, missing version = v1.
	var m2: Dictionary = _sm._migrate({"version": 2, "board_in_progress": null, "recent": [{"n": 1}]})
	_check(m2.get("version") == 2 and m2.get("board_in_progress") == null and (m2.get("recent") as Array).size() == 1, "_migrate leaves v2 data alone")
	var m0: Dictionary = _sm._migrate({"fish": 3})
	_check(m0.get("version") == 2 and m0.get("stats") is Dictionary and m0.get("recent") is Array, "_migrate treats a missing version as v1")
	var src: Dictionary = {"version": 1, "board_in_progress": {"level_id": "a", "level_number": 2, "blankets": []}}
	_sm._migrate(src)
	_check(not (src["board_in_progress"] as Dictionary).has("session") and src["version"] == 1, "_migrate does not modify its input")


func _test_backup_recovery() -> void:
	_delete_test_files()
	_sm.load_data()
	_sm.set_value("fish", 111)
	_sm.flush()
	_check(not FileAccess.file_exists(TEST_SAVE_PATH + ".bak"), "no backup after the first save")
	_sm.set_value("fish", 222)
	_sm.flush()
	_check(FileAccess.file_exists(TEST_SAVE_PATH + ".bak"), "backup written before replacing the save")
	var bak: Variant = JSON.parse_string(_read_raw_file(TEST_SAVE_PATH + ".bak"))
	_check(bak is Dictionary and int((bak as Dictionary).get("fish", 0)) == 111, "backup holds the previous good save")

	_write_raw_file(TEST_SAVE_PATH, "{\"fish\": 3, broken")
	var d: Dictionary = _sm.load_data()
	_check(int(d.get("fish", 0)) == 111 and int(d.get("version", 0)) == 2, "corrupt save -> previous good save from .bak")

	# The corrupt file must never be copied over the good backup.
	_sm.set_value("fish", 333)
	_sm.flush()
	var bak2: Variant = JSON.parse_string(_read_raw_file(TEST_SAVE_PATH + ".bak"))
	var main: Variant = JSON.parse_string(_read_raw_file(TEST_SAVE_PATH))
	_check(bak2 is Dictionary and int((bak2 as Dictionary).get("fish", 0)) == 111, "corrupt save not copied over the backup")
	_check(main is Dictionary and int((main as Dictionary).get("fish", 0)) == 333, "save rewritten after recovery")

	# Both broken -> defaults.
	_write_raw_file(TEST_SAVE_PATH, "nope")
	_write_raw_file(TEST_SAVE_PATH + ".bak", "[1, 2]")
	var f: Dictionary = _sm.load_data()
	_check(int(f.get("fish", 0)) == 100 and int(f.get("current_level", 0)) == 1 and int(f.get("version", 0)) == 2, "corrupt save and backup -> defaults")

	# Corrupt save, no backup -> defaults.
	DirAccess.remove_absolute(TEST_SAVE_PATH + ".bak")
	_write_raw_file(TEST_SAVE_PATH, "{")
	var g: Dictionary = _sm.load_data()
	_check(int(g.get("fish", 0)) == 100, "corrupt save without backup -> defaults")

	# A v1 backup is migrated too.
	_write_raw_file(TEST_SAVE_PATH + ".bak", JSON.stringify({"version": 1, "current_level": 9}))
	var h: Dictionary = _sm.load_data()
	_check(int(h.get("current_level", 0)) == 9 and int(h.get("version", 0)) == 2 and h.get("stats") is Dictionary, "v1 backup recovered and migrated")


# --- helpers --------------------------------------------------------------------------------------

## Lets frames pass until at least `ms` real milliseconds went by (timer deltas can be skewed at startup).
func _wait_ms(ms: int) -> void:
	var t0: int = Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < ms:
		await process_frame

func _write_raw_file(path: String, content: String) -> void:
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if file != null:
		file.store_string(content)
		file.close()


func _read_raw_file(path: String) -> String:
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		return ""
	var t: String = file.get_as_text()
	file.close()
	return t


func _delete_test_files() -> void:
	for suffix: String in ["", ".tmp", ".bak"]:
		if FileAccess.file_exists(TEST_SAVE_PATH + suffix):
			DirAccess.remove_absolute(TEST_SAVE_PATH + suffix)


func _check(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
		print("PASS: " + label)
	else:
		_failed += 1
		print("FAIL: " + label)


func _finish() -> void:
	print("Session tests finished: %d passed, %d failed" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)
