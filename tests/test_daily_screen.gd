extends SceneTree
## Day 18: Daily Puzzle screen and the main menu daily button.
## Uses a temporary save path and a temporary daily level cache; never touches the player's save.
## Fixed dates only for the screen (2026-12-07 is a Monday). Router scene changes are blocked.
## Run: godot --headless --path . --script res://tests/test_daily_screen.gd

const TEST_SAVE: String = "user://test_daily_screen_save.json"
const TEST_CACHE: String = "user://test_daily_screen_levels/"
const DAILY_SCENE: String = "res://scenes/daily.tscn"
const MENU_SCENE: String = "res://scenes/main_menu.tscn"
const MON: String = "2026-12-07"
const TUE: String = "2026-12-08"
const WED: String = "2026-12-09"
const THU: String = "2026-12-10"

var _passed: int = 0
var _failed: int = 0
var _sm: Node
var _gs: Node
var _pal: Node
var _router: Node
var _old_path: String = ""
var _old_level: int = 1
var _old_fish: int = 100
var _old_night: int = 0
var _old_locale: String = "en"
var _old_cache: String = ""
var _old_transitioning: bool = false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_sm = root.get_node_or_null(^"SaveManager")
	_gs = root.get_node_or_null(^"GameState")
	_pal = root.get_node_or_null(^"Palette")
	_router = root.get_node_or_null(^"Router")
	_check(_sm != null and _gs != null and _pal != null and _router != null, "autoloads present")
	if _sm == null or _gs == null or _pal == null or _router == null:
		_finish()
		return

	_old_path = str(_sm.get("save_path"))
	_old_level = int(_gs.get("current_level"))
	_old_fish = int(_gs.get("fish"))
	_old_night = int(_pal.get("night_mode"))
	_old_locale = TranslationServer.get_locale()
	_old_cache = DailyPuzzle.cache_dir
	_old_transitioning = bool(_router.get("_transitioning"))

	_delete_test_files()
	_sm.set("save_path", TEST_SAVE)
	_sm.call("load_data")
	DailyPuzzle.cache_dir = TEST_CACHE
	_router.set("_transitioning", true)   # blocks every Router.go_to: no scene changes in this test
	TranslationServer.set_locale("en")
	_pal.call("set_night_mode", 2)        # OFF (day)

	_test_router()
	await _test_unlocked_not_solved()
	await _test_with_board()
	await _test_freezes()
	await _test_solved()
	await _test_night_locale_and_day_change()
	await _test_main_menu()

	# Restore everything; the player's save is never written.
	_router.set("_transitioning", _old_transitioning)
	_gs.set("daily_date", "")
	_gs.set("current_level", _old_level)
	_gs.set("fish", _old_fish)
	_pal.call("set_night_mode", _old_night)
	TranslationServer.set_locale(_old_locale)
	DailyPuzzle.cache_dir = _old_cache
	_sm.set("save_path", _old_path)
	_sm.call("load_data")
	_delete_test_files()
	_check(str(_sm.get("save_path")) == _old_path, "save path restored")
	_check(not FileAccess.file_exists(TEST_SAVE), "temp save removed")
	_finish()


# ---------------------------------------------------------------------------

func _reset_save(level: int, fish: int, daily: Dictionary) -> void:
	_sm.call("save_data", {})
	_sm.call("load_data")
	_sm.call("set_value", "settings.reduce_motion", true)
	_sm.call("set_value", "daily", daily.duplicate(true))
	_sm.call("set_value", "fish", fish)
	_sm.call("set_value", "current_level", level)
	_gs.set("current_level", level)
	_gs.set("fish", fish)
	_gs.set("daily_date", "")


func _open_screen(date: String) -> Control:
	var packed: PackedScene = load(DAILY_SCENE) as PackedScene
	_check(packed != null, "daily.tscn loads")
	if packed == null:
		return null
	var screen: Control = packed.instantiate() as Control
	screen.set("date_override", date)
	screen.set("prebuild_on_ready", false)
	root.add_child(screen)
	await process_frame
	await process_frame
	return screen


func _close(screen: Control) -> void:
	if screen != null:
		root.remove_child(screen)
		screen.free()
	await process_frame


func _label(screen: Control, prop: String) -> String:
	var l: Label = screen.get(prop) as Label
	return l.text if l != null else "<null>"


func _states(screen: Control) -> Array[String]:
	var out: Array[String] = []
	for c: Variant in screen.get("week_circles") as Array:
		out.append(str((c as Control).get("state")))
	return out


func _inside_viewport(c: Control) -> bool:
	var vp: Rect2 = root.get_visible_rect()
	var r: Rect2 = c.get_global_rect()
	return r.position.x >= -1.0 and r.position.y >= -1.0 and r.end.x <= vp.size.x + 1.0 and r.end.y <= vp.size.y + 1.0


# ---------------------------------------------------------------------------

func _test_router() -> void:
	var consts: Dictionary = (_router.get_script() as GDScript).get_script_constant_map()
	var scenes: Dictionary = consts.get("SCENES", {}) as Dictionary
	_check(str(scenes.get("daily", "")) == DAILY_SCENE, "Router.SCENES has daily -> daily.tscn")
	_check(scenes.has("main_menu") and scenes.has("game"), "Router keeps main_menu and game")
	_check(ResourceLoader.exists(DAILY_SCENE), "daily.tscn exists")


func _test_unlocked_not_solved() -> void:
	_reset_save(25, 100, {})
	var screen: Control = await _open_screen(WED)
	if screen == null:
		return
	_check(screen.get_script() != null and str(screen.get("date")) == WED, "screen shows the fixed date")
	var n: int = DailyPuzzle.puzzle_number(WED)
	_check(_label(screen, "title_label") == "Daily Puzzle #%d" % n, "title '%s'" % _label(screen, "title_label"))
	_check(_label(screen, "weekday_label") == "Wednesday", "weekday Wednesday (%s)" % _label(screen, "weekday_label"))
	_check(_label(screen, "size_label") == "8 × 8", "board size 8 × 8 (%s)" % _label(screen, "size_label"))
	_check(_label(screen, "tier_label") == TranslationServer.translate("TIER_4"), "tier TIER_4 text")
	var paws: Control = screen.get("paws") as Control
	_check(paws != null and int(paws.get("filled")) == 2, "2 of 5 paws filled for T4")
	_check(_label(screen, "streak_label") == "Streak: 0 days", "streak 0 (%s)" % _label(screen, "streak_label"))
	_check(_label(screen, "best_label") == "Best: 0", "best 0")
	var states: Array[String] = _states(screen)
	_check(states == ["missed", "missed", "today", "future", "future", "future", "future"],
		"week strip states %s" % str(states))
	var circles: Array = screen.get("week_circles") as Array
	_check(circles.size() == 7 and bool((circles[2] as Control).get("is_today"))
		and not bool((circles[0] as Control).get("is_today")), "today ring on Wednesday only")
	var labels: Array = screen.get("week_labels") as Array
	var shorts: Array[String] = []
	for l: Variant in labels:
		shorts.append((l as Label).text)
	_check(shorts == ["M", "T", "W", "T", "F", "S", "S"], "week labels %s" % str(shorts))

	var play: Button = screen.get("play_button") as Button
	var solved_box: Control = screen.get("solved_box") as Control
	_check(play != null and play.visible and play.text == "Play", "Play button shown with 'Play'")
	_check(play != null and play.size.y >= 112.0, "Play button >= 112 px (%.0f)" % (play.size.y if play else 0.0))
	_check(solved_box != null and not solved_box.visible, "solved box hidden")
	_check(not bool(screen.get("is_continue")), "is_continue false")
	var back: Button = screen.get("back_button") as Button
	_check(back != null and back.text == "Back" and back.size.y >= 96.0, "Back button 'Back' >= 96 px")
	_check(_label(screen, "fish_label") == "100", "fish counter 100")
	_check(_label(screen, "freeze_label") == TranslationServer.translate("DAILY_FREEZE_FREE"), "free freeze ready text")
	var owned: Label = screen.get("freeze_owned_label") as Label
	_check(owned != null and not owned.visible, "owned freezes hidden at 0")
	var buy: Button = screen.get("freeze_buy_button") as Button
	_check(buy != null and buy.disabled, "buy freeze disabled with 100 fish")
	_check(buy != null and buy.size.y >= 96.0, "buy freeze button >= 96 px")
	_check(_label(screen, "freeze_price_label") == "200", "freeze price 200")
	_check(_label(screen, "freeze_buy_label") == "Buy freeze", "buy label text")
	_check(play != null and _inside_viewport(play), "Play button inside the 720x1280 viewport")
	var card: Control = screen.get("info_card") as Control
	_check(card != null and _inside_viewport(card), "info card inside the viewport")
	var freeze_card: Control = screen.get("freeze_card") as Control
	_check(freeze_card != null and play != null and freeze_card.get_global_rect().end.y <= play.get_global_rect().position.y,
		"freeze card above the Play button (no overlap)")

	# Play sets GameState.daily_date (Router change is blocked in this test).
	if play != null:
		play.pressed.emit()
	_check(str(_gs.get("daily_date")) == WED, "Play sets GameState.daily_date")
	_gs.set("daily_date", "")
	await _close(screen)


func _test_with_board() -> void:
	_reset_save(25, 100, {})
	DailyPuzzle.save_board(WED, {"level_id": "daily_" + WED, "blankets": [{"x": 0, "y": 0, "w": 1, "h": 2, "c": 0}]})
	var screen: Control = await _open_screen(WED)
	if screen == null:
		return
	var play: Button = screen.get("play_button") as Button
	_check(bool(screen.get("is_continue")) and play != null and play.text == "Continue", "saved board -> 'Continue'")
	await _close(screen)
	# A board of another date does not count.
	var screen2: Control = await _open_screen(THU)
	if screen2 != null:
		var play2: Button = screen2.get("play_button") as Button
		_check(play2 != null and play2.text == "Play", "board of another date -> 'Play'")
		await _close(screen2)


func _test_freezes() -> void:
	_reset_save(25, 250, {"freezes": 2, "freeze_week": DailyPuzzle.week_monday(WED)})
	var screen: Control = await _open_screen(WED)
	if screen == null:
		return
	_check(_label(screen, "freeze_label") == TranslationServer.translate("DAILY_FREEZE_USED"), "free freeze used text")
	var owned: Label = screen.get("freeze_owned_label") as Label
	_check(owned != null and owned.visible and owned.text == "Extra freezes: 2", "owned freezes 2 shown")
	var buy: Button = screen.get("freeze_buy_button") as Button
	_check(buy != null and not buy.disabled, "buy freeze enabled with 250 fish")
	if buy != null:
		buy.pressed.emit()
	var confirm: ConfirmPopup = screen.get("freeze_confirm") as ConfirmPopup
	_check(confirm != null and confirm.visible and int(_gs.get("fish")) == 250,
		"buying a freeze asks first (nothing spent yet)")
	if confirm != null:
		confirm.cancelled.emit()
		confirm.close()
	_check(int(_gs.get("fish")) == 250 and DailyPuzzle.freezes_owned() == 2, "cancel keeps fish and freezes")
	if buy != null:
		buy.pressed.emit()
	if confirm != null:
		confirm.confirmed.emit()
		confirm.close()
	_check(int(_gs.get("fish")) == 50, "buying a freeze costs 200 fish (%d)" % int(_gs.get("fish")))
	_check(DailyPuzzle.freezes_owned() == 3, "freezes owned 3 after buying")
	_check(owned != null and owned.text == "Extra freezes: 3", "owned label refreshed (%s)" % (owned.text if owned else ""))
	_check(buy != null and buy.disabled, "buy disabled again with 50 fish")
	_check(_label(screen, "fish_label") == "50", "fish counter follows (50)")
	if buy != null:
		buy.pressed.emit()   # disabled in the UI; pressing anyway must not buy
	_check(int(_gs.get("fish")) == 50 and DailyPuzzle.freezes_owned() == 3, "no purchase without enough fish")
	_gs.call("add_fish", 200)
	_check(buy != null and not buy.disabled, "buy enabled again when fish arrive (250)")
	await _close(screen)


func _test_solved() -> void:
	_reset_save(25, 100, {})
	DailyPuzzle.on_solved(MON, 60000, 0, "GGGGG")
	var r: Dictionary = DailyPuzzle.on_solved(WED, 95000, 1, "GGYGW")   # Tuesday missed: free freeze
	_check(bool(r.get("freeze_used", false)) and int(r.get("streak", 0)) == 2, "setup: freeze covered Tuesday")
	var screen: Control = await _open_screen(WED)
	if screen == null:
		return
	var states: Array[String] = _states(screen)
	_check(states == ["solved", "freeze", "solved", "future", "future", "future", "future"],
		"solved week strip %s" % str(states))
	_check(_label(screen, "streak_label") == "Streak: 2 days", "streak 2 (%s)" % _label(screen, "streak_label"))
	_check(_label(screen, "best_label") == "Best: 2", "best 2")
	var play: Button = screen.get("play_button") as Button
	var solved_box: Control = screen.get("solved_box") as Control
	_check(play != null and not play.visible, "Play hidden when solved")
	_check(solved_box != null and solved_box.visible, "solved box shown")
	_check(_label(screen, "solved_label") == TranslationServer.translate("DAILY_SOLVED_TODAY"), "solved text")
	_check(_label(screen, "time_label") == "Today: 1:35 · Hints 1", "time line (%s)" % _label(screen, "time_label"))
	_check(_label(screen, "freeze_label") == TranslationServer.translate("DAILY_FREEZE_USED"), "freeze used this week")
	var share: Button = screen.get("share_button") as Button
	_check(share != null and share.text == "Share" and share.size.y >= 96.0, "Share button >= 96 px")
	_check(share != null and _inside_viewport(share), "Share button inside the viewport")
	if play != null:
		play.pressed.emit()
	_check(str(_gs.get("daily_date")) == "", "Play does nothing when today is solved")

	var t0: int = Time.get_ticks_msec()
	if share != null:
		share.pressed.emit()   # builds the level into the temp cache to count the cats
	var text: String = str(screen.get("last_share_text"))
	var lines: PackedStringArray = text.split("\n")
	_check(lines.size() == 3, "share text has 3 lines")
	if lines.size() == 3:
		_check(lines[0].begins_with("Sleepy Cats #%d" % DailyPuzzle.puzzle_number(WED)), "share line 1 '%s'" % lines[0])
		_check(lines[1].contains("1:35") and lines[1].contains("Hints 1") and lines[1].contains("Streak 2"),
			"share line 2 '%s'" % lines[1])
		_check(lines[2].length() == 5, "share line 3 has 5 squares")
		var level: LevelData = DailyPuzzle.load_cached(WED)
		if level != null:
			var cats: int = level.cats.size()
			_check(lines[1].begins_with("%d/%d" % [cats, cats]), "share counts %d cats" % cats)
	var toast: Control = screen.get("toast_pill") as Control
	_check(toast != null and toast.visible and _label(screen, "toast_label") == "Copied!", "Copied! toast shown")
	print("  (share built the daily level in %d ms)" % (Time.get_ticks_msec() - t0))
	await _close(screen)


func _test_night_locale_and_day_change() -> void:
	_reset_save(25, 100, {})
	var screen: Control = await _open_screen(WED)
	if screen == null:
		return
	var bg: ColorRect = screen.find_child("Background", true, false) as ColorRect
	_check(bg != null and bg.color == _pal_color("DAY", "bg"), "day background")
	_pal.call("set_night_mode", 1)   # ON
	await process_frame
	_check(bg != null and bg.color == _pal_color("NIGHT", "bg"), "night background after theme_changed")
	var circle: Control = (screen.get("week_circles") as Array)[2] as Control
	_check(circle != null and circle.get("ring_color") == _pal_color("NIGHT", "lamp"), "today ring uses the lamp colour at night")
	_pal.call("set_night_mode", 2)
	await process_frame
	_check(bg != null and bg.color == _pal_color("DAY", "bg"), "back to day")

	TranslationServer.set_locale("tr")
	await process_frame
	_check(_label(screen, "weekday_label") == "Çarşamba", "tr weekday (%s)" % _label(screen, "weekday_label"))
	_check(_label(screen, "title_label") == "Günün Bulmacası #%d" % DailyPuzzle.puzzle_number(WED), "tr title")
	_check((screen.get("back_button") as Button).text == "Geri", "tr Back")
	TranslationServer.set_locale("en")
	await process_frame
	_check(_label(screen, "weekday_label") == "Wednesday", "en again")

	# Midnight: the shown date follows the day.
	screen.set("date_override", THU)
	screen.call("_check_day", false)
	_check(_label(screen, "weekday_label") == "Thursday", "day change shows Thursday")
	_check(_label(screen, "title_label") == "Daily Puzzle #%d" % DailyPuzzle.puzzle_number(THU), "day change title")
	_check(_label(screen, "size_label") == "8 × 9", "Thursday 8 × 9")
	var states: Array[String] = _states(screen)
	_check(states[3] == "today" and states[2] == "missed", "week strip moved to Thursday %s" % str(states))
	await _close(screen)


func _test_main_menu() -> void:
	var packed: PackedScene = load(MENU_SCENE) as PackedScene
	_check(packed != null, "main_menu.tscn loads")
	if packed == null:
		return

	# Locked at level 5.
	_reset_save(5, 100, {})
	var menu: Control = packed.instantiate() as Control
	root.add_child(menu)
	await process_frame
	await process_frame
	var btn: Button = menu.get("daily_puzzle_button") as Button
	var lock: Label = menu.get("daily_lock_label") as Label
	var badge: Control = menu.get("daily_new_badge") as Control
	var dot: Control = menu.get("daily_dot") as Control
	_check(btn != null and btn.disabled, "daily button disabled at level 5")
	_check(btn != null and btn.text == "Daily Puzzle" and btn.size.y >= 96.0, "daily button text and height")
	_check(lock != null and lock.visible and lock.text == "Opens after level 20", "locked caption shown")
	_check(badge != null and not badge.visible and dot != null and not dot.visible, "no badge / dot while locked")
	_check(btn != null and _inside_viewport(btn) and lock != null and _inside_viewport(lock), "daily button and caption on screen")
	root.remove_child(menu)
	menu.free()
	await process_frame

	# Unlocked at 21 with the New badge; cleared after the first press.
	_reset_save(21, 100, {})
	menu = packed.instantiate() as Control
	root.add_child(menu)
	await process_frame
	await process_frame
	btn = menu.get("daily_puzzle_button") as Button
	lock = menu.get("daily_lock_label") as Label
	badge = menu.get("daily_new_badge") as Control
	dot = menu.get("daily_dot") as Control
	_check(btn != null and not btn.disabled, "daily button enabled at level 21")
	_check(lock != null and not lock.visible, "locked caption hidden when unlocked")
	_check(badge != null and badge.visible, "New badge shown before the first press")
	var new_label: Label = menu.get("daily_new_label") as Label
	_check(new_label != null and new_label.text == "New!", "badge text New!")
	_check(dot != null and not dot.visible, "dot waits behind the New badge")
	_check(btn != null and _inside_viewport(btn), "unlocked daily button on screen")
	if btn != null:
		btn.pressed.emit()
	_check(DailyPuzzle.seen_unlock(), "press marks the unlock as seen")
	_check(badge != null and not badge.visible, "New badge cleared after press")
	_check(dot != null and dot.visible, "dot shown while today is not solved")

	# Today solved -> no dot (the real date only shapes the state here).
	var st: Dictionary = DailyPuzzle.state()
	st["last"] = DailyPuzzle.today()
	_sm.call("set_value", "daily", st)
	menu.call("_refresh_daily")
	_check(dot != null and not dot.visible, "no dot when today is solved")

	# Left-handed layout keeps the daily column and album in the bottom row.
	_sm.call("set_value", "settings.left_handed", true)
	menu.call("_apply_left_handed_layout")
	var row: Node = menu.get("bottom_row") as Node
	var column: Node = menu.get("daily_column") as Node
	_check(row != null and column != null and column.get_parent() == row and column.get_index() == 1,
		"left-handed: daily column moves to the right")
	_sm.call("set_value", "settings.left_handed", false)
	menu.call("_apply_left_handed_layout")
	_check(column != null and column.get_index() == 0, "right-handed: daily column on the left")

	root.remove_child(menu)
	menu.free()
	await process_frame
	# The menu started background builds (journey level 21, today's daily); let them finish before quitting.
	var t0: int = Time.get_ticks_msec()
	while (DailyPuzzle.is_prebuilding(DailyPuzzle.today()) or not LevelRepository._prebuilding.is_empty()) \
			and Time.get_ticks_msec() - t0 < 180000:
		await process_frame
	_check(not DailyPuzzle.is_prebuilding(DailyPuzzle.today()), "menu daily prebuild finished")


# ---------------------------------------------------------------------------

func _pal_color(table: String, key: String) -> Color:
	var consts: Dictionary = (_pal.get_script() as GDScript).get_script_constant_map()
	return (consts.get(table, {}) as Dictionary).get(key, Color.MAGENTA) as Color


func _delete_test_files() -> void:
	for suffix: String in ["", ".tmp", ".bak"]:
		var p: String = TEST_SAVE + suffix
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
	var dir: DirAccess = DirAccess.open(TEST_CACHE)
	if dir != null:
		for f: String in dir.get_files():
			DirAccess.remove_absolute(TEST_CACHE.path_join(f))
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_CACHE))


func _check(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		print("FAIL: " + label)


func _finish() -> void:
	print("Daily screen tests finished: %d passed, %d failed" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)
