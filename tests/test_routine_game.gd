extends SceneTree
## Day 19: the Bedtime Routine. SleepRoutine core (availability by hour, night key, deterministic boards,
## save state) and routine mode in the game screen (loads tonight's board index, saves / resumes under
## routine.board, journey board_in_progress and the daily save untouched, solve advances the index, result
## card for boards 1-2, the good-night scene after board 3, Audio soft mode on in routine and off after,
## GameState flags cleared, NightSky present in every mode).
## Uses a temporary save path; never touches the player's save. Router scene changes are blocked.
## Restores Palette.hour_override.
## Run: godot --headless --path . --script res://tests/test_routine_game.gd

const GAME_SCREEN_PATH: String = "res://scripts/ui/game_screen.gd"
const TEST_SAVE: String = "user://test_routine_game_save.json"
const SCREEN_SIZE: Vector2 = Vector2(720.0, 1280.0)
const JOURNEY_LEVEL: int = 25
const NIGHT_A: String = "2026-12-07"
const NIGHT_B: String = "2026-12-08"
const DAILY_DATE: String = "2026-12-07"   # a Monday: 7x7 T3 (fast to build)


class _FakeAudio extends Node:
	var soft: bool = false
	var soft_calls: int = 0

	func play_sfx(_id: StringName, _pitch_step: int = -1) -> void:
		pass

	func start_music(_room_index: int = 0, _night: bool = false) -> void:
		pass

	func stop_music(_fade: float = 1.0) -> void:
		pass

	func start_ambience(_kind: StringName) -> void:
		pass

	func set_music_enabled(_on: bool) -> void:
		pass

	func apply_settings() -> void:
		pass

	func set_soft_mode(on: bool) -> void:
		soft = on
		soft_calls += 1

	func is_soft_mode() -> bool:
		return soft


var _passed: int = 0
var _failed: int = 0
var _sm: Node = null
var _gs: Node = null
var _router: Node = null
var _palette: Node = null
var _old_path: String = ""
var _old_persist: bool = true
var _old_fish: int = 100
var _old_hints: int = 3
var _old_level: int = 1
var _old_locale: String = "en"
var _old_transitioning: bool = false
var _old_hour: int = -1
var _real_audio: Node = null
var _real_audio_index: int = -1
var _fake_audio: _FakeAudio = null
var _daily_cache_existed: bool = false
var _host: Control = null
var _game_script: GDScript = null
var _sentinel: Dictionary = {}
var _daily_sentinel: Dictionary = {}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_old_locale = TranslationServer.get_locale()
	TranslationServer.set_locale("en")
	_sm = root.get_node_or_null(^"SaveManager")
	_gs = root.get_node_or_null(^"GameState")
	_router = root.get_node_or_null(^"Router")
	_palette = root.get_node_or_null(^"Palette")
	_check(_sm != null and _gs != null and _router != null and _palette != null,
			"SaveManager, GameState, Router and Palette autoloads present")
	if _sm == null or _gs == null or _router == null or _palette == null:
		_finish()
		return
	_check("routine_active" in _gs, "GameState has routine_active")
	_check("hour_override" in _palette and _palette.has_method("current_hour"), "Palette has hour_override / current_hour")
	_old_path = str(_sm.get("save_path"))
	_old_persist = bool(_sm.get("persist"))
	_old_fish = int(_gs.get("fish"))
	_old_hints = int(_gs.get("hints"))
	_old_level = int(_gs.get("current_level"))
	_old_transitioning = bool(_router.get("_transitioning"))
	_old_hour = int(_palette.get("hour_override")) if "hour_override" in _palette else -1
	_router.set("_transitioning", true)   # Router.go_to returns at once: no scene change in this test
	_install_fake_audio()
	_daily_cache_existed = FileAccess.file_exists(DailyPuzzle.cache_path(DAILY_DATE))
	_reset_temp_save()

	_test_availability()
	_test_night_key()
	_test_boards()
	_test_save_state()

	_reset_temp_save()
	_palette.set("hour_override", 22)   # tonight = today's date
	_game_script = load(GAME_SCREEN_PATH) as GDScript
	_check(_game_script != null, "game_screen.gd loads at run time")
	if _game_script != null:
		_host = Control.new()
		_host.name = "RoutineGameHost"
		_host.size = SCREEN_SIZE
		root.add_child(_host)
		await _test_first_board_and_save()
		await _test_resume_and_solve_first()
		await _test_second_board()
		await _test_last_board_good_night()
		await _test_journey_and_daily_after()
		_host.queue_free()
		await process_frame

	_restore()
	_finish()


func _finish() -> void:
	print("Routine game tests finished: %d passed, %d failed" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


# ---------------------------------------------------------------------------
# Setup / teardown
# ---------------------------------------------------------------------------

func _stop_save_debounce() -> void:
	var timer_v: Variant = _sm.get("_debounce_timer")
	if timer_v is Timer:
		(timer_v as Timer).stop()


func _cleanup_temp_save_files() -> void:
	for p: String in [TEST_SAVE, TEST_SAVE + ".bak", TEST_SAVE + ".tmp"]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))


func _reset_temp_save() -> void:
	_stop_save_debounce()
	_cleanup_temp_save_files()
	_sm.set("save_path", TEST_SAVE)
	_sm.set("persist", true)
	_sm.call("load_data")
	_gs.set("fish", 100)
	_gs.set("hints", 3)
	_gs.set("current_level", JOURNEY_LEVEL)
	_gs.set("routine_active", false)
	_gs.set("daily_date", "")
	_sm.call("set_value", "current_level", JOURNEY_LEVEL)
	_sm.call("set_value", "settings.reduce_motion", true)
	_sentinel = {
		"blankets": [{"x": 0, "y": 0, "w": 1, "h": 2, "c": 1}],
		"level_id": "lvl_%d" % JOURNEY_LEVEL,
		"level_number": JOURNEY_LEVEL,
		"help": 0,
		"plan": LevelPlan.VERSION,
		"session": {"n": JOURNEY_LEVEL, "id": "lvl_%d" % JOURNEY_LEVEL, "ms": 4321, "moves": 3},
	}
	_sm.call("set_value", "board_in_progress", _sentinel.duplicate(true))
	_daily_sentinel = {
		"last": "2026-12-01", "streak": 2, "best": 4, "history": {}, "freeze_week": "", "freezes": 1,
		"freeze_days": [], "board": {"blankets": [], "level_id": "daily_2026-12-02", "_daily_date": "2026-12-02"},
		"seen_unlock": true,
	}
	_sm.call("set_value", "daily", _daily_sentinel.duplicate(true))
	_sm.call("set_value", "routine", {})


func _restore() -> void:
	_router.set("_transitioning", _old_transitioning)
	_restore_real_audio()
	_stop_save_debounce()
	_cleanup_temp_save_files()
	_sm.set("save_path", _old_path)
	_sm.set("persist", _old_persist)
	_sm.call("load_data")
	_gs.set("fish", _old_fish)
	_gs.set("hints", _old_hints)
	_gs.set("current_level", _old_level)
	_gs.set("daily_date", "")
	_gs.set("routine_active", false)
	if "hour_override" in _palette:
		_palette.set("hour_override", _old_hour)
	if not _daily_cache_existed:
		var cp: String = DailyPuzzle.cache_path(DAILY_DATE)
		if FileAccess.file_exists(cp):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(cp))
	TranslationServer.set_locale(_old_locale)
	_check(str(_sm.get("save_path")) == _old_path, "SaveManager.save_path restored")
	_check(not FileAccess.file_exists(TEST_SAVE), "temp save file cleaned up")
	_check(int(_palette.get("hour_override")) == _old_hour, "Palette.hour_override restored")


func _install_fake_audio() -> void:
	var existing: Node = root.get_node_or_null(^"Audio")
	if existing != null:
		_real_audio = existing
		_real_audio_index = existing.get_index()
		root.remove_child(existing)
	_fake_audio = _FakeAudio.new()
	_fake_audio.name = "Audio"
	root.add_child(_fake_audio)


func _restore_real_audio() -> void:
	if _fake_audio != null and is_instance_valid(_fake_audio):
		root.remove_child(_fake_audio)
		_fake_audio.free()
		_fake_audio = null
	if _real_audio != null and is_instance_valid(_real_audio):
		root.add_child(_real_audio)
		if _real_audio_index >= 0:
			root.move_child(_real_audio, mini(_real_audio_index, root.get_child_count() - 1))
		_real_audio = null


# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------

func _open_screen(routine: bool, daily_date: String = "") -> Control:
	_gs.set("routine_active", routine)
	_gs.set("daily_date", daily_date)
	var screen: Control = _game_script.new() as Control
	screen.name = "RoutineGameScreen"
	_host.add_child(screen)
	await process_frame
	return screen


func _close_screen(screen: Control) -> void:
	if screen == null or not is_instance_valid(screen):
		return
	_host.remove_child(screen)   # _exit_tree saves the board synchronously
	screen.queue_free()
	await process_frame


func _untouched(label: String) -> void:
	var bip: Variant = _sm.call("get_value", "board_in_progress", null)
	_check(bip is Dictionary and JSON.stringify(bip, "", true) == JSON.stringify(_sentinel, "", true),
			"%s: board_in_progress untouched" % label)
	var daily: Variant = _sm.call("get_value", "daily", null)
	_check(daily is Dictionary and JSON.stringify(daily, "", true) == JSON.stringify(_daily_sentinel, "", true),
			"%s: daily save untouched" % label)
	_check(int(_gs.get("current_level")) == JOURNEY_LEVEL, "%s: GameState.current_level unchanged" % label)
	_check(int(_sm.call("get_value", "current_level", -1)) == JOURNEY_LEVEL, "%s: saved current_level unchanged" % label)
	_check(int(_sm.call("get_value", "rewarded_level", 0)) == 0, "%s: rewarded_level unchanged" % label)
	_check(int(_gs.get("fish")) == 100, "%s: fish unchanged" % label)


func _free_blanket_count(d: Dictionary) -> int:
	var n: int = 0
	var list_v: Variant = d.get("blankets", [])
	if list_v is Array:
		for e: Variant in list_v as Array:
			if e is Dictionary and not bool((e as Dictionary).get("f", false)):
				n += 1
	return n


## Places the blanket like the touch layer does: BoardState.place, then BoardInput.blanket_placed.
func _place(screen: Control, r: Rect2i) -> void:
	var bs: BoardState = screen.get("board_state") as BoardState
	var bi: Object = screen.get("board_input") as Object
	var removed: Array[Blanket] = bs.place(r)
	var b: Blanket = bs.blanket_at(r.position)
	if b != null and not bool(screen.get("won")):
		bi.emit_signal("blanket_placed", b, removed)


func _solve(screen: Control) -> void:
	var lvl: LevelData = screen.get("level") as LevelData
	var bs: BoardState = screen.get("board_state") as BoardState
	if lvl == null or bs == null:
		return
	for r: Rect2i in lvl.solution:
		if bs.blanket_at(r.position) == null:
			_place(screen, r)


func _wait_for(cond: Callable, max_ms: int = 10000) -> bool:
	var t0: int = Time.get_ticks_msec()
	while not bool(cond.call()) and Time.get_ticks_msec() - t0 < max_ms:
		await process_frame
	return bool(cond.call())


func _check_sky(screen: Control, label: String) -> void:
	var sky: Control = screen.get("night_sky") as Control
	var ok: bool = sky != null and sky.get_parent() == screen and sky.get_script() != null \
			and (sky.get_script() as Script).get_global_name() == &"NightSky"
	_check(ok, "%s: NightSky present" % label)
	if not ok:
		return
	var sac: Node = screen.get("safe_area_container") as Node
	_check(sac != null and sky.get_index() < sac.get_index(), "%s: NightSky behind the board" % label)
	_check(sky.mouse_filter == Control.MOUSE_FILTER_IGNORE, "%s: NightSky ignores the mouse" % label)
	var lvl: LevelData = screen.get("level") as LevelData
	_check(lvl != null and int(sky.get("seed")) == LevelPlan.fnv1a_32(lvl.id), "%s: NightSky seed from the level id" % label)


func _tonight() -> String:
	return DailyPuzzle.today()   # hour_override 22


# ---------------------------------------------------------------------------
# Core tests
# ---------------------------------------------------------------------------

func _test_availability() -> void:
	var cases: Dictionary = {0: true, 3: true, 5: true, 6: false, 10: false, 14: false, 20: false, 21: true, 23: true}
	for h: int in cases.keys():
		_palette.set("hour_override", h)
		_check(SleepRoutine.current_hour() == h, "current_hour follows Palette.hour_override (%d)" % h)
		_check(SleepRoutine.is_available() == bool(cases[h]), "is_available at %02d:00 == %s" % [h, str(cases[h])])
		_check(SleepRoutine.is_night_hour(h) == bool(cases[h]), "is_night_hour(%d)" % h)
	# Any theme: the night theme switched off does not hide the routine.
	var old_mode: int = int(_palette.get("night_mode"))
	_palette.set("night_mode", 2)
	_palette.set("hour_override", 22)
	_check(SleepRoutine.is_available(), "available at 22:00 with the night theme off")
	_palette.set("night_mode", 1)
	_palette.set("hour_override", 14)
	_check(not SleepRoutine.is_available(), "not available at 14:00 with the night theme on")
	_palette.set("night_mode", old_mode)


func _test_night_key() -> void:
	_check(SleepRoutine.night_key_for("2026-12-07", 21) == "2026-12-07", "night key 21:00 = same date")
	_check(SleepRoutine.night_key_for("2026-12-07", 23) == "2026-12-07", "night key 23:00 = same date")
	_check(SleepRoutine.night_key_for("2026-12-08", 0) == "2026-12-07", "night key 00:00 = previous date")
	_check(SleepRoutine.night_key_for("2026-12-08", 5) == "2026-12-07", "night key 05:00 = previous date")
	_check(SleepRoutine.night_key_for("2026-12-08", 6) == "2026-12-08", "night key 06:00 = same date")
	_check(SleepRoutine.night_key_for("2027-01-01", 2) == "2026-12-31", "night key across the year end")
	_check(SleepRoutine.night_key_for("2028-03-01", 1) == "2028-02-29", "night key across a leap day")
	var today: String = DailyPuzzle.today()
	_palette.set("hour_override", 23)
	_check(SleepRoutine.night_key() == today, "night_key() before midnight = today")
	_palette.set("hour_override", 2)
	_check(SleepRoutine.night_key() == DailyPuzzle.add_days(today, -1), "night_key() after midnight = yesterday")


func _test_boards() -> void:
	var sizes: Array[Vector2i] = [Vector2i(6, 6), Vector2i(6, 7), Vector2i(7, 7)]
	var tiers: Array[int] = [2, 2, 3]
	_check(SleepRoutine.BOARDS == 3 and SleepRoutine.START_HOUR == 21 and SleepRoutine.END_HOUR == 6, "constants")
	for i: int in 3:
		var s: Dictionary = SleepRoutine.spec(i)
		_check(int(s["width"]) == sizes[i].x and int(s["height"]) == sizes[i].y and int(s["tier"]) == tiers[i],
				"spec(%d) = %dx%d T%d" % [i, sizes[i].x, sizes[i].y, tiers[i]])
		var p: GenParams = SleepRoutine.params(NIGHT_A, i, 0)
		_check(p.seed == LevelPlan.fnv1a_32("routine:%s:%d:0" % [NIGHT_A, i]), "params(%d) seed" % i)
		_check(p.width == sizes[i].x and p.height == sizes[i].y and p.obstacles == 0 and p.kinds.is_empty()
				and p.mask_rows.is_empty(), "params(%d): size, no obstacles, no kinds, no mask" % i)
		_check(SleepRoutine.params(NIGHT_A, i, 1).seed != p.seed, "params(%d): attempts differ" % i)

		var a: LevelData = SleepRoutine.build(NIGHT_A, i)
		var b: LevelData = SleepRoutine.build(NIGHT_A, i)
		_check(a != null and b != null, "build(%s, %d) gives a level" % [NIGHT_A, i])
		if a == null or b == null:
			continue
		_check(JSON.stringify(a.to_dict()) == JSON.stringify(b.to_dict()), "build(%d) deterministic" % i)
		_check(a.width == sizes[i].x and a.height == sizes[i].y, "build(%d) is %dx%d (got %dx%d)" % [i, sizes[i].x, sizes[i].y, a.width, a.height])
		_check(a.id == "routine_%s_%d" % [NIGHT_A, i] and a.tag == "routine", "build(%d) id and tag" % i)
		var all_normal: bool = true
		for c: CatData in a.cats:
			if c.kind != CatData.Kind.NORMAL:
				all_normal = false
		_check(all_normal, "build(%d): only normal cats" % i)
		_check(a.validate().is_empty(), "build(%d): level validates" % i)
		var m: Dictionary = Difficulty.measure(a)
		_check(bool(m.get("solvable", false)) and not bool(m.get("lookahead", true)), "build(%d): logic-solvable without lookahead" % i)
		_check(a.tier <= 4, "build(%d): gentle tier (T%d)" % [i, a.tier])
		var other: LevelData = SleepRoutine.build(NIGHT_B, i)
		_check(other != null and JSON.stringify(other.to_dict()) != JSON.stringify(a.to_dict()), "build(%d): another night differs" % i)
		var loaded: LevelData = SleepRoutine.load_level(NIGHT_A, i)
		_check(loaded != null and JSON.stringify(loaded.to_dict()) == JSON.stringify(a.to_dict()), "load_level(%d) = build" % i)
	var b0: LevelData = SleepRoutine.build(NIGHT_A, 0)
	var b1: LevelData = SleepRoutine.build(NIGHT_A, 1)
	_check(b0 != null and b1 != null and JSON.stringify(b0.to_dict()) != JSON.stringify(b1.to_dict()), "boards of one night differ")


func _test_save_state() -> void:
	_sm.call("set_value", "routine", {})
	var st: Dictionary = SleepRoutine.state()
	_check(str(st["night"]) == "" and int(st["index"]) == 0 and st["board"] == null and int(st["completed"]) == 0, "state defaults")
	_check(SleepRoutine.current_index(NIGHT_A) == 0 and SleepRoutine.completed_count() == 0, "fresh: index 0, completed 0")
	_check(SleepRoutine.load_board(NIGHT_A).is_empty(), "fresh: no board")

	SleepRoutine.save_board({"blankets": [], "level_id": "routine_%s_0" % NIGHT_A}, NIGHT_A)
	var lb: Dictionary = SleepRoutine.load_board(NIGHT_A)
	_check(str(lb.get("level_id", "")) == "routine_%s_0" % NIGHT_A and not lb.has("_routine_night"), "board round trip")
	_check(SleepRoutine.load_board(NIGHT_B).is_empty(), "board of another night is not loaded")
	_check(str(SleepRoutine.state()["night"]) == NIGHT_A, "saving a board starts the night")

	_check(SleepRoutine.on_board_solved(NIGHT_A) == 1, "solve 1 -> index 1")
	_check(SleepRoutine.load_board(NIGHT_A).is_empty(), "solve clears the board")
	SleepRoutine.save_board({"blankets": [], "level_id": "routine_%s_1" % NIGHT_A}, NIGHT_A)
	_check(not SleepRoutine.load_board(NIGHT_A).is_empty(), "board of index 1 saved")
	SleepRoutine.clear_board()
	_check(SleepRoutine.load_board(NIGHT_A).is_empty(), "clear_board")
	_check(SleepRoutine.current_index(NIGHT_A) == 1 and SleepRoutine.current_index(NIGHT_B) == 0, "current_index per night")
	_check(SleepRoutine.on_board_solved(NIGHT_A) == 2 and SleepRoutine.completed_count() == 0, "solve 2 -> index 2")
	_check(SleepRoutine.on_board_solved(NIGHT_A) == 3 and SleepRoutine.completed_count() == 1, "solve 3 -> index 3, completed 1")
	_check(SleepRoutine.on_board_solved(NIGHT_A) == 3 and SleepRoutine.completed_count() == 1, "extra solve: stays 3, completed once")
	_check(SleepRoutine.current_index(NIGHT_B) == 0, "the next night starts at 0")
	_check(SleepRoutine.on_board_solved(NIGHT_B) == 1 and SleepRoutine.completed_count() == 1, "next night: index 1, completed kept")

	# is_done_tonight / current_index() follow Palette's hour (tonight's key).
	_palette.set("hour_override", 22)
	var tonight: String = SleepRoutine.night_key()
	_sm.call("set_value", "routine", {"night": tonight, "index": 3, "board": null, "completed": 1})
	_check(SleepRoutine.is_done_tonight() and SleepRoutine.current_index() == 3, "done tonight at 22:00")
	_palette.set("hour_override", 3)   # 03:00 today belongs to yesterday's night, not the saved one
	_check(SleepRoutine.night_key() == DailyPuzzle.add_days(tonight, -1) and not SleepRoutine.is_done_tonight(),
			"03:00 belongs to the previous evening")
	_sm.call("set_value", "routine", {"night": SleepRoutine.night_key(), "index": 2, "board": null, "completed": 0})
	_check(SleepRoutine.current_index() == 2 and not SleepRoutine.is_done_tonight(), "after midnight: same night's index")
	_sm.call("set_value", "routine", "broken")
	_check(int(SleepRoutine.state()["index"]) == 0, "broken save -> defaults")
	_sm.call("set_value", "routine", {})


# ---------------------------------------------------------------------------
# Game screen tests (hour_override 22: tonight = today)
# ---------------------------------------------------------------------------

func _test_first_board_and_save() -> void:
	var calls0: int = _fake_audio.soft_calls
	var screen: Control = await _open_screen(true)
	var lvl: LevelData = screen.get("level") as LevelData
	_check(not bool(_gs.get("routine_active")), "GameState.routine_active cleared by GameScreen._ready")
	_check(str(_gs.get("daily_date")) == "", "GameState.daily_date stays empty")
	_check(bool(screen.call("is_routine")) and not bool(screen.call("is_daily")), "routine mode, not daily")
	_check(int(screen.get("_played_level")) == 0, "routine: _played_level == 0")
	_check(str(screen.get("_routine_night")) == _tonight() and int(screen.get("_routine_index")) == 0, "routine: tonight, board 0")
	_check(lvl != null and lvl.id == "routine_%s_0" % _tonight() and lvl.width == 6 and lvl.height == 6,
			"routine: board 0 is tonight's 6x6 (%s)" % (lvl.id if lvl != null else "null"))
	var title: Label = screen.get("level_label") as Label
	var want: String = tr("ROUTINE_TITLE_N") % 1
	_check(title != null and title.text == want, "routine: title '%s' (got '%s')" % [want, title.text if title != null else ""])
	var dbg: Button = screen.get("debug_complete_button") as Button
	_check(dbg != null and not dbg.visible, "routine: debug complete button hidden")
	_check(screen.get("tutorial") == null and screen.get("ghost_hand") == null, "routine: no tutorial")
	var ic: Object = screen.get("intro_card") as Object
	_check(ic != null and not bool(ic.call("is_open")), "routine: no intro card")
	var bv: Object = screen.get("board_view") as Object
	_check(bv != null and int(bv.get("room_index")) == Rooms.room_index(JOURNEY_LEVEL), "routine: room look of the current room")
	_check(_fake_audio.soft and _fake_audio.soft_calls == calls0 + 1, "routine: Audio soft mode on")
	_check(screen.get("good_night_scene") == null, "routine: no good-night scene yet")
	_check_sky(screen, "routine")
	_untouched("routine open")

	screen.call("_on_debug_complete_pressed")
	_check(not bool(screen.get("won")) and str(screen.get("_last_route")) == "", "routine: debug complete is ignored")

	var r0: Rect2i = lvl.solution[0]
	_place(screen, r0)
	var saved: Dictionary = SleepRoutine.load_board(_tonight())
	_check(not saved.is_empty() and str(saved.get("level_id", "")) == lvl.id, "routine: board saved under routine.board")
	_check(_free_blanket_count(saved) == 1, "routine: saved board has the placed blanket")
	_untouched("routine play")

	screen.call("_on_back_pressed")
	_check(str(screen.get("_last_route")) == "main_menu", "routine: Back goes to the main menu")
	await _close_screen(screen)
	_check(not _fake_audio.soft, "routine: soft mode off after leaving")
	saved = SleepRoutine.load_board(_tonight())
	_check(_free_blanket_count(saved) == 1 and saved.get("session") is Dictionary, "routine: board + session saved when leaving")
	_check(SleepRoutine.current_index() == 0, "routine: leaving does not advance the index")
	_untouched("routine leave")


func _test_resume_and_solve_first() -> void:
	var screen: Control = await _open_screen(true)
	var lvl: LevelData = screen.get("level") as LevelData
	var bs: BoardState = screen.get("board_state") as BoardState
	_check(bs != null and _free_blanket_count(bs.to_dict()) == 1, "resume: the saved routine blanket is back")
	var sess: LevelSession = screen.get("session") as LevelSession
	_check(sess != null and sess.level_id == lvl.id and sess.level_number == 0 and sess.moves >= 1, "resume: session restored")

	_solve(screen)
	_check(bool(screen.get("won")), "solve 1: board won")
	_check(SleepRoutine.current_index() == 1, "solve 1: index advanced to 1")
	_check(SleepRoutine.load_board().is_empty(), "solve 1: routine board cleared")
	_check((screen.get("_reward") as Dictionary).is_empty(), "solve 1: no reward")
	_check(not bool(screen.call("is_routine_finished")), "solve 1: routine not finished")
	_untouched("solve 1")

	var overlay = screen.get("complete_overlay")
	var shown: bool = await _wait_for(func() -> bool: return overlay.visible)
	_check(shown, "solve 1: result card opens after the sleep wave and end scene")
	if not shown:
		screen.call("_show_complete_overlay")
	overlay.skip_animation()
	_check(overlay.headline_label.text == tr("RESULT_ALL_ASLEEP"), "card: all asleep headline (%s)" % overlay.headline_label.text)
	_check(overlay.next_button.text == tr("ROUTINE_NEXT"), "card: Next puzzle button (%s)" % overlay.next_button.text)
	_check(overlay.reward_row == null, "card: no reward row")
	_check(overlay.level_title_label.text == tr("ROUTINE_TITLE_N") % 1, "card: routine title (%s)" % overlay.level_title_label.text)
	_check(screen.get("good_night_scene") == null, "card: no good-night scene after board 1")

	overlay.next_button.pressed.emit()
	_check(str(screen.get("_last_route")) == "game" and bool(_gs.get("routine_active")), "card: Next -> game with routine_active")
	await _close_screen(screen)
	_check(_fake_audio.soft, "soft mode stays on for the next routine board")
	_check(SleepRoutine.load_board().is_empty(), "leaving after the win saves no board")
	_untouched("solve 1 leave")


func _test_second_board() -> void:
	# routine_active is still true from Next.
	var screen: Control = await _open_screen(bool(_gs.get("routine_active")))
	var lvl: LevelData = screen.get("level") as LevelData
	_check(bool(screen.call("is_routine")) and int(screen.get("_routine_index")) == 1, "board 2: routine index 1")
	_check(lvl != null and lvl.width == 6 and lvl.height == 7 and lvl.id == "routine_%s_1" % _tonight(), "board 2: 6x7")
	var title: Label = screen.get("level_label") as Label
	_check(title != null and title.text == tr("ROUTINE_TITLE_N") % 2, "board 2: title 2/3")
	_check(_fake_audio.soft, "board 2: soft mode on")
	_check(_free_blanket_count((screen.get("board_state") as BoardState).to_dict()) == 0, "board 2: fresh board")
	_solve(screen)
	_check(SleepRoutine.current_index() == 2, "solve 2: index 2")
	var overlay = screen.get("complete_overlay")
	await _wait_for(func() -> bool: return overlay.visible)
	if not overlay.visible:
		screen.call("_show_complete_overlay")
	_check(overlay.visible and overlay.next_button.text == tr("ROUTINE_NEXT"), "solve 2: result card with Next puzzle")
	overlay.menu_button.pressed.emit()
	_check(str(screen.get("_last_route")) == "main_menu" and not bool(_gs.get("routine_active")), "card: Menu -> main_menu")
	await _close_screen(screen)
	_check(not _fake_audio.soft, "menu: soft mode off")
	_untouched("solve 2")


func _test_last_board_good_night() -> void:
	var screen: Control = await _open_screen(true)
	var lvl: LevelData = screen.get("level") as LevelData
	_check(int(screen.get("_routine_index")) == 2 and lvl != null and lvl.width == 7 and lvl.height == 7, "board 3: 7x7")
	var title: Label = screen.get("level_label") as Label
	_check(title != null and title.text == tr("ROUTINE_TITLE_N") % 3, "board 3: title 3/3")
	_solve(screen)
	_check(bool(screen.get("won")) and SleepRoutine.current_index() == 3, "solve 3: index 3")
	_check(SleepRoutine.is_done_tonight() and SleepRoutine.completed_count() == 1, "solve 3: done tonight, completed 1")
	_check(bool(screen.call("is_routine_finished")), "solve 3: routine finished")
	var opened: bool = await _wait_for(func() -> bool:
		var g: Object = screen.get("good_night_scene") as Object
		return g != null and bool(g.call("is_open")))
	if not opened:
		screen.call("_show_complete_overlay")
	var gn: Control = screen.get("good_night_scene") as Control
	_check(gn != null and gn.get_script() != null and (gn.get_script() as Script).get_global_name() == &"GoodNightScene",
			"solve 3: good-night scene created")
	_check(opened, "solve 3: good-night scene opens after the end scene")
	_check(gn != null and gn.get_index() == screen.get_child_count() - 1, "good-night scene is the top child")
	var overlay = screen.get("complete_overlay")
	_check(not overlay.visible, "solve 3: no result card")
	_check(str(screen.get("_last_route")) == "", "solve 3: no route yet")
	if gn != null:
		gn.emit_signal("finished")
	_check(str(screen.get("_last_route")) == "main_menu", "good-night finished -> main_menu")
	_check(not bool(_gs.get("routine_active")), "no further routine board is proposed")
	await _close_screen(screen)
	_check(not _fake_audio.soft, "after the routine: soft mode off")
	_untouched("routine done")


func _test_journey_and_daily_after() -> void:
	# Journey: handmade level 1, not routine, soft mode untouched, NightSky present.
	var calls0: int = _fake_audio.soft_calls
	_gs.set("current_level", 1)
	var screen: Control = await _open_screen(false)
	_check(not bool(screen.call("is_routine")) and not bool(screen.call("is_daily")), "journey: not routine")
	_check(int(screen.get("_played_level")) == 1, "journey: plays GameState.current_level")
	var dbg: Button = screen.get("debug_complete_button") as Button
	_check(dbg != null and dbg.visible == OS.is_debug_build(), "journey: debug button as before")
	_check_sky(screen, "journey")
	screen.call("_on_next_pressed")
	_check(str(screen.get("_last_route")) == "game" and not bool(_gs.get("routine_active")), "journey: NEXT unchanged")
	await _close_screen(screen)
	_check(_fake_audio.soft_calls == calls0 and not _fake_audio.soft, "journey: soft mode never touched")
	_check(SleepRoutine.load_board().is_empty(), "journey: no routine board written")
	_gs.set("current_level", JOURNEY_LEVEL)
	_sm.call("set_value", "board_in_progress", _sentinel.duplicate(true))

	# Daily wins when both flags are set; both are cleared.
	screen = await _open_screen(true, DAILY_DATE)
	_check(bool(screen.call("is_daily")) and not bool(screen.call("is_routine")), "daily + routine flag: daily mode")
	_check(not bool(_gs.get("routine_active")) and str(_gs.get("daily_date")) == "", "daily: both GameState flags cleared")
	_check(_fake_audio.soft_calls == calls0, "daily: soft mode never touched")
	_check_sky(screen, "daily")
	await _close_screen(screen)
	_check(SleepRoutine.load_board().is_empty(), "daily: no routine board written")
	_check(SleepRoutine.completed_count() == 1 and SleepRoutine.current_index() == 3, "routine state unchanged by other modes")


func _check(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		print("FAIL: " + label)
