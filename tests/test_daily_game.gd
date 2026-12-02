extends SceneTree
## Day 18: daily puzzle mode in the game screen. Loads the date's level, keeps the journey save
## (board_in_progress, current_level, rewards) untouched, saves / resumes the board under daily.board,
## pays 25 fish once, shows the daily headline / streak line / Done button, hides the debug button and
## clears GameState.daily_date. Also the LevelCompleteOverlay Day 18 additions.
## Uses a temporary save path; never touches the player's save. Router scene changes are blocked.
## Run: godot --headless --path . --script res://tests/test_daily_game.gd

const GAME_SCREEN_PATH: String = "res://scripts/ui/game_screen.gd"
const OVERLAY_PATH: String = "res://scripts/ui/level_complete_overlay.gd"
const TEST_SAVE: String = "user://test_daily_game_save.json"
const DATE: String = "2026-12-07"   # a Monday: 7x7 T3 (fast to build)
const SCREEN_SIZE: Vector2 = Vector2(720.0, 1280.0)
const JOURNEY_LEVEL: int = 25


class _FakeAudio extends Node:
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


var _passed: int = 0
var _failed: int = 0
var _sm: Node = null
var _gs: Node = null
var _router: Node = null
var _old_path: String = ""
var _old_persist: bool = true
var _old_fish: int = 100
var _old_hints: int = 3
var _old_level: int = 1
var _old_locale: String = "en"
var _old_transitioning: bool = false
var _real_audio: Node = null
var _real_audio_index: int = -1
var _fake_audio: _FakeAudio = null
var _cache_existed: bool = false
var _host: Control = null
var _game_script: GDScript = null
var _sentinel: Dictionary = {}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_old_locale = TranslationServer.get_locale()
	TranslationServer.set_locale("en")
	_sm = root.get_node_or_null(^"SaveManager")
	_gs = root.get_node_or_null(^"GameState")
	_router = root.get_node_or_null(^"Router")
	_check(_sm != null and _gs != null and _router != null, "SaveManager, GameState and Router autoloads present")
	if _sm == null or _gs == null or _router == null:
		_finish()
		return
	_check("daily_date" in _gs, "GameState has daily_date")
	_old_path = str(_sm.get("save_path"))
	_old_persist = bool(_sm.get("persist"))
	_old_fish = int(_gs.get("fish"))
	_old_hints = int(_gs.get("hints"))
	_old_level = int(_gs.get("current_level"))
	_old_transitioning = bool(_router.get("_transitioning"))
	_router.set("_transitioning", true)   # Router.go_to returns at once: no scene change in this test
	_install_fake_audio()
	_cache_existed = FileAccess.file_exists(DailyPuzzle.cache_path(DATE))
	_reset_temp_save()

	_game_script = load(GAME_SCREEN_PATH) as GDScript
	_check(_game_script != null, "game_screen.gd loads at run time")
	if _game_script != null:
		_host = Control.new()
		_host.name = "DailyGameHost"
		_host.size = SCREEN_SIZE
		root.add_child(_host)
		await _test_load_and_save()
		await _test_resume_and_solve()
		await _test_solve_twice_pays_once()
		await _test_chest_and_freeze_lines()
		await _test_journey_after_daily()
		_host.queue_free()
		await process_frame
	await _test_overlay_additions()

	_restore()
	_finish()


func _finish() -> void:
	print("Daily game tests finished: %d passed, %d failed" % [_passed, _failed])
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
	if not _cache_existed:
		var cp: String = DailyPuzzle.cache_path(DATE)
		if FileAccess.file_exists(cp):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(cp))
	TranslationServer.set_locale(_old_locale)
	_check(str(_sm.get("save_path")) == _old_path, "SaveManager.save_path restored")
	_check(not FileAccess.file_exists(TEST_SAVE), "temp save file cleaned up")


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

func _open_screen(date: String) -> Control:
	_gs.set("daily_date", date)
	var screen: Control = _game_script.new() as Control
	screen.name = "DailyGameScreen"
	_host.add_child(screen)
	await process_frame
	return screen


func _close_screen(screen: Control) -> void:
	if screen == null or not is_instance_valid(screen):
		return
	_host.remove_child(screen)   # _exit_tree saves the board synchronously
	screen.queue_free()
	await process_frame


func _journey_untouched(label: String) -> void:
	var bip: Variant = _sm.call("get_value", "board_in_progress", null)
	_check(
		bip is Dictionary and JSON.stringify(bip, "", true) == JSON.stringify(_sentinel, "", true),
		"%s: board_in_progress untouched" % label
	)
	_check(int(_gs.get("current_level")) == JOURNEY_LEVEL, "%s: GameState.current_level unchanged" % label)
	_check(int(_sm.call("get_value", "current_level", -1)) == JOURNEY_LEVEL, "%s: saved current_level unchanged" % label)
	_check(int(_sm.call("get_value", "rewarded_level", 0)) == 0, "%s: rewarded_level unchanged" % label)


func _free_blanket_count(d: Dictionary) -> int:
	var n: int = 0
	var list_v: Variant = d.get("blankets", [])
	if list_v is Array:
		for e: Variant in list_v as Array:
			if e is Dictionary and not bool((e as Dictionary).get("f", false)):
				n += 1
	return n


func _expected_title() -> String:
	return (tr("DAILY_TITLE_N") % DailyPuzzle.puzzle_number(DATE)) + "  ·  " + tr("WEEKDAY_1")


## Places the blanket like the touch layer does: BoardState.place, then BoardInput.blanket_placed.
func _place(screen: Control, r: Rect2i) -> void:
	var bs: BoardState = screen.get("board_state") as BoardState
	var bi: Object = screen.get("board_input") as Object
	var removed: Array[Blanket] = bs.place(r)
	var b: Blanket = bs.blanket_at(r.position)
	if b != null and not bool(screen.get("won")):
		bi.emit_signal("blanket_placed", b, removed)


func _events(screen: Control) -> Array:
	var ev: Variant = screen.get("_daily_events")
	return ev as Array if ev is Array else []


# ---------------------------------------------------------------------------
# Tests
# ---------------------------------------------------------------------------

func _test_load_and_save() -> void:
	var screen: Control = await _open_screen(DATE)
	var lvl: LevelData = screen.get("level") as LevelData
	_check(str(_gs.get("daily_date")) == "", "GameState.daily_date cleared by GameScreen._ready")
	_check(str(screen.get("_daily_date")) == DATE, "GameScreen keeps the daily date")
	_check(bool(screen.call("is_daily")), "is_daily() true")
	_check(int(screen.get("_played_level")) == 0, "daily: _played_level == 0")
	_check(lvl != null and lvl.id == "daily_" + DATE, "daily: the date's level is loaded (%s)" % (lvl.id if lvl != null else "null"))
	_check(lvl != null and lvl.tag == "daily", "daily: level tag 'daily'")
	_check(lvl != null and lvl.width == 7 and lvl.height == 7, "daily: Monday board is 7x7")
	var dbg: Button = screen.get("debug_complete_button") as Button
	_check(dbg != null and not dbg.visible, "daily: debug complete button hidden")
	var title: Label = screen.get("level_label") as Label
	var top_want: String = tr("DAILY_TITLE_N") % DailyPuzzle.puzzle_number(DATE)
	_check(title != null and title.text == top_want, "daily: top title '%s' (got '%s')" % [top_want, title.text if title != null else ""])
	_check(screen.get("tutorial") == null and screen.get("ghost_hand") == null, "daily: no tutorial")
	var ic: Object = screen.get("intro_card") as Object
	_check(ic != null and not bool(ic.call("is_open")), "daily: no intro card")
	var bv: Object = screen.get("board_view") as Object
	_check(bv != null and int(bv.get("room_index")) == Rooms.room_index(JOURNEY_LEVEL), "daily: room look of the player's current room")
	var bs: BoardState = screen.get("board_state") as BoardState
	_check(bs != null and _free_blanket_count(bs.to_dict()) == 0, "daily: fresh board is empty")
	_journey_untouched("daily open")

	# Debug complete does nothing in daily mode.
	screen.call("_on_debug_complete_pressed")
	_check(not bool(screen.get("won")) and str(screen.get("_last_route")) == "", "daily: debug complete is ignored")
	_journey_untouched("debug press")

	# Place, remove, place again: board saved under daily.board, events recorded.
	var r0: Rect2i = lvl.solution[0]
	_place(screen, r0)
	var saved: Dictionary = DailyPuzzle.load_board(DATE)
	_check(not saved.is_empty() and str(saved.get("level_id", "")) == lvl.id, "daily: board saved under daily.board")
	_check(_free_blanket_count(saved) == 1, "daily: saved board has the placed blanket")
	var ev: Array = _events(screen)
	_check(ev.size() == 1 and (ev[0] as Vector2i).y == 1, "daily: placement recorded as +1 event")
	var b: Blanket = bs.blanket_at(r0.position)
	bs.remove(b)
	(screen.get("board_input") as Object).emit_signal("blanket_removed", b)
	ev = _events(screen)
	_check(ev.size() == 2 and (ev[1] as Vector2i).y == -1, "daily: removal recorded as -1 event")
	_check(_free_blanket_count(DailyPuzzle.load_board(DATE)) == 0, "daily: removal saved")
	_place(screen, r0)
	# Undo (removes the blanket) and redo by placing again.
	screen.call("_on_undo_pressed")
	ev = _events(screen)
	_check(ev.size() == 4 and (ev[3] as Vector2i).y == -1, "daily: undo recorded as -1 event")
	_place(screen, r0)
	_check(_events(screen).size() == 5, "daily: five events so far")
	_journey_untouched("daily play")

	await _close_screen(screen)
	saved = DailyPuzzle.load_board(DATE)
	_check(_free_blanket_count(saved) == 1, "daily: board saved when leaving the screen")
	_check(saved.get("events") is Array and (saved.get("events") as Array).size() == 5, "daily: events saved with the board")
	_check(saved.get("session") is Dictionary, "daily: session saved with the board")
	_journey_untouched("daily leave")


func _test_resume_and_solve() -> void:
	var screen: Control = await _open_screen(DATE)
	var lvl: LevelData = screen.get("level") as LevelData
	var bs: BoardState = screen.get("board_state") as BoardState
	_check(_free_blanket_count(bs.to_dict()) == 1, "resume: the saved daily blanket is back")
	_check(_events(screen).size() == 5, "resume: events restored")
	var sess: LevelSession = screen.get("session") as LevelSession
	_check(sess != null and sess.level_id == lvl.id and sess.level_number == 0, "resume: session restored")
	_check(sess != null and sess.undos == 1, "resume: session counters restored (undos 1)")

	var fish_before: int = int(_gs.get("fish"))
	for r: Rect2i in lvl.solution:
		if bs.blanket_at(r.position) == null:
			_place(screen, r)
	_check(bool(screen.get("won")), "solve: the daily board is won")
	var rew: Dictionary = screen.get("_reward") as Dictionary
	_check(bool(rew.get("granted", false)) and int(rew.get("base", 0)) == 25 and int(rew.get("total", 0)) == 25,
			"solve: reward is 25 fish granted (%s)" % str(rew))
	_check(not bool(rew.get("perfect", true)) and int(rew.get("fish_before", -1)) == fish_before, "solve: reward not perfect, fish_before")
	_check(int(_gs.get("fish")) == fish_before + 25, "solve: GameState.fish +25")
	_check(DailyPuzzle.is_solved(DATE), "solve: DailyPuzzle.is_solved(date)")
	var res: Dictionary = DailyPuzzle.result_for(DATE)
	_check(str(res.get("flow", "")).length() == 5, "solve: history has a 5-square flow (%s)" % str(res.get("flow", "")))
	_check(DailyPuzzle.load_board(DATE).is_empty(), "solve: daily board cleared")
	_check(DailyPuzzle.streak_for(DATE) == 1, "solve: streak 1")
	_journey_untouched("daily solved")

	var overlay = screen.get("complete_overlay")
	var t0: int = Time.get_ticks_msec()
	while not overlay.visible and Time.get_ticks_msec() - t0 < 10000:
		await process_frame
	_check(overlay.visible, "solve: result card opens after the sleep wave and end scene")
	if not overlay.visible:
		screen.call("_show_complete_overlay")
	overlay.skip_animation()
	_check(overlay.headline_label.text == tr("DAILY_DONE"), "card: daily headline (%s)" % overlay.headline_label.text)
	_check(overlay.extra_label.visible and overlay.extra_label.text == tr("DAILY_STREAK") % 1,
			"card: streak line (%s)" % overlay.extra_label.text)
	_check(overlay.next_button.text == tr("DAILY_OK"), "card: Done button (%s)" % overlay.next_button.text)
	_check(overlay.menu_button.text == tr("MAIN_MENU"), "card: menu button")
	_check(overlay.level_title_label.text == _expected_title(), "card: daily title (%s)" % overlay.level_title_label.text)
	_check(overlay.reward_row != null, "card: reward row shown")
	var amt: Label = overlay.get("_reward_amount_label") as Label
	_check(amt != null and amt.text == "+25", "card: +25")
	var chip: Control = overlay.get("_perfect_bonus_chip") as Control
	_check(chip != null and not chip.visible, "card: no bonus chip without a chest")
	_check(overlay.perfect_label != null and not overlay.perfect_label.visible, "card: no Perfect line")
	_check(overlay.fish_counter_label.text == str(fish_before + 25), "card: counter shows fish after paying")

	overlay.next_button.pressed.emit()
	_check(str(screen.get("_last_route")) == "daily", "card: Done goes to the daily screen")
	overlay.menu_button.pressed.emit()
	_check(str(screen.get("_last_route")) == "main_menu", "card: Menu goes to the main menu")
	await _close_screen(screen)
	_check(DailyPuzzle.load_board(DATE).is_empty(), "solve: leaving after the win saves no board")
	_journey_untouched("daily solved leave")


func _test_solve_twice_pays_once() -> void:
	var fish_before: int = int(_gs.get("fish"))
	var screen: Control = await _open_screen(DATE)
	var lvl: LevelData = screen.get("level") as LevelData
	var bs: BoardState = screen.get("board_state") as BoardState
	_check(_free_blanket_count(bs.to_dict()) == 0, "again: solved date opens with an empty board")
	for r: Rect2i in lvl.solution:
		if bs.blanket_at(r.position) == null:
			_place(screen, r)
	var rew: Dictionary = screen.get("_reward") as Dictionary
	_check(bool(screen.get("won")) and not bool(rew.get("granted", true)), "again: second solve is not paid")
	_check(int(_gs.get("fish")) == fish_before, "again: fish unchanged")
	screen.call("_show_complete_overlay")
	var overlay = screen.get("complete_overlay")
	_check(overlay.visible and overlay.reward_row == null, "again: no reward row on the card")
	_check(overlay.headline_label.text == tr("DAILY_DONE"), "again: daily headline")
	await _close_screen(screen)
	_journey_untouched("daily twice")


func _test_chest_and_freeze_lines() -> void:
	var screen: Control = await _open_screen("2026-12-08")
	_check(bool(screen.call("is_daily")), "chest: another date opens in daily mode")
	var title: Label = screen.get("level_label") as Label
	_check(title != null and title.text == tr("DAILY_TITLE_N") % DailyPuzzle.puzzle_number("2026-12-08"), "chest: short top title (%s)" % (title.text if title != null else ""))
	screen.set("_daily_result", {"granted": true, "fish": 25, "chest": 100, "total": 125, "streak": 7, "best": 7,
			"freeze_used": true, "fish_before": 200})
	screen.set("_reward", {"base": 25, "bonus": 100, "total": 125, "perfect": false, "fish_before": 200, "granted": true})
	screen.call("_show_complete_overlay")
	var overlay = screen.get("complete_overlay")
	overlay.skip_animation()
	var txt: String = overlay.extra_label.text
	_check(txt.contains(tr("DAILY_STREAK") % 7), "chest: streak 7 line (%s)" % txt)
	_check(txt.contains(tr("DAILY_CHEST") % 100), "chest: weekly chest line")
	_check(txt.contains(tr("DAILY_FREEZE_SAVED")), "chest: freeze saved line")
	var chip: Control = overlay.get("_perfect_bonus_chip") as Control
	var chip_label: Label = overlay.get("_perfect_bonus_label") as Label
	_check(chip != null and chip.visible, "chest: bonus chip shown without perfect")
	_check(chip_label != null and chip_label.text == "+100", "chest: chip shows +100 (%s)" % (chip_label.text if chip_label != null else ""))
	_check(overlay.fish_counter_label.text == "325", "chest: counter 200 + 125")
	# This screen never solved anything: the date stays unsolved and leaving saves its (empty) board only.
	await _close_screen(screen)
	_check(not DailyPuzzle.is_solved("2026-12-08"), "chest: date not solved by the fake result")
	_journey_untouched("chest")
	DailyPuzzle.clear_board()
	var cp: String = DailyPuzzle.cache_path("2026-12-08")
	if FileAccess.file_exists(cp):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(cp))


func _test_journey_after_daily() -> void:
	# GameState.daily_date is "" now: the next GameScreen is a journey level again (handmade level 1).
	_gs.set("current_level", 1)
	var screen: Control = await _open_screen("")
	_check(not bool(screen.call("is_daily")), "journey: next screen is not daily")
	_check(int(screen.get("_played_level")) == 1, "journey: plays GameState.current_level")
	var dbg: Button = screen.get("debug_complete_button") as Button
	_check(dbg != null and dbg.visible == OS.is_debug_build(), "journey: debug button as before")
	screen.call("_on_next_pressed")
	_check(str(screen.get("_last_route")) == "game", "journey: NEXT still goes to the game")
	await _close_screen(screen)
	_check(DailyPuzzle.load_board(DATE).is_empty(), "journey: no daily board written by a journey level")
	_gs.set("current_level", JOURNEY_LEVEL)


func _test_overlay_additions() -> void:
	var script: GDScript = load(OVERLAY_PATH) as GDScript
	var host: Control = Control.new()
	host.size = SCREEN_SIZE
	root.add_child(host)
	var overlay = script.new()
	host.add_child(overlay)
	await process_frame
	_check(overlay.next_button.text == tr("NEXT_LEVEL"), "overlay: default NEXT text")
	overlay.set_next_key("DAILY_OK")
	overlay.set_extra(PackedStringArray(["DAILY_STREAK", "PEAK_DONE", "DAILY_CHEST"]))
	overlay.set_extra_args({"DAILY_STREAK": 3})
	overlay.set_reward({})
	overlay.open(0, "Daily", -1)
	_check(overlay.next_button.text == tr("DAILY_OK"), "overlay: set_next_key changes NEXT text")
	var want: String = "  ·  ".join(PackedStringArray([tr("DAILY_STREAK") % 3, tr("PEAK_DONE"), tr("DAILY_CHEST")]))
	_check(overlay.extra_label.text == want, "overlay: %d formatted only with an arg (%s)" % [0, overlay.extra_label.text])
	TranslationServer.set_locale("tr")
	overlay.notification(Node.NOTIFICATION_TRANSLATION_CHANGED)
	_check(overlay.next_button.text == "Tamam" and overlay.extra_label.text.begins_with("Seri: 3 gün"),
			"overlay: re-translates (%s / %s)" % [overlay.next_button.text, overlay.extra_label.text])
	TranslationServer.set_locale("en")
	overlay.close()
	_check(overlay.next_button.text == tr("NEXT_LEVEL"), "overlay: close() resets the NEXT key")
	# Perfect bonus chip unchanged for journey rewards.
	overlay.set_extra(PackedStringArray())
	overlay.set_reward({"base": 10, "perfect": true, "bonus": 5, "total": 15, "granted": true, "fish_before": 0})
	overlay.open(3, "Level 3", -1)
	overlay.skip_animation()
	var chip_label: Label = overlay.get("_perfect_bonus_label") as Label
	_check(chip_label != null and chip_label.text == tr("RESULT_PERFECT_BONUS") % 5, "overlay: perfect chip text unchanged")
	overlay.close()
	host.queue_free()
	await process_frame


func _check(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		print("FAIL: " + label)
