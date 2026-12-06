extends SceneTree
## Day 27 balance: the free-player fish economy (EconomyModel: 3-4 hints a day, Cat House full in 8-10
## months), Cat House prices, v1.0 cat kinds only (Bonus Nights after 450 never bring unshipped kinds) with
## unchanged seeds, and the local per-level stats of design 24 (hint / leave rates, problem levels).
## Uses a temporary save path; never touches the player's save.
## Run: godot --headless --path . --script res://tests/test_day27_balance.gd

const GAME_SCREEN_PATH: String = "res://scripts/ui/game_screen.gd"
const TEST_SAVE: String = "user://test_day27_balance_save.json"

var _passed: int = 0
var _failed: int = 0
var _sm: Node = null
var _gs: Node = null
var _old_path: String = ""
var _old_fish: int = 100
var _old_level: int = 1


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_sm = root.get_node_or_null(^"SaveManager")
	_gs = root.get_node_or_null(^"GameState")
	if _gs != null:
		_old_fish = int(_gs.get("fish"))
		_old_level = int(_gs.get("current_level"))
	if _sm != null:
		_old_path = str(_sm.get("save_path"))
		_cleanup()
		_sm.set("save_path", TEST_SAVE)
		_sm.call("load_data")

	_test_economy()
	_test_house_prices()
	_test_release_kinds()
	_test_seed_stability()
	_test_level_stats_core()
	_test_problem_levels()
	await _test_game_screen_stats()

	await process_frame
	if _gs != null:
		_gs.set("fish", _old_fish)
		_gs.set("current_level", _old_level)
	if _sm != null:
		var t: Variant = _sm.get("_debounce_timer")
		if t is Timer:
			(t as Timer).stop()
		_sm.set("save_path", _old_path)
		_sm.call("load_data")
	_cleanup()
	print("Day 27 balance tests finished: %d passed, %d failed" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _test_economy() -> void:
	var typical: Dictionary = EconomyModel.simulate({"days": 120})["summary"]
	var hints: float = float(typical["hint_capacity_week2_month3"])
	_check(hints >= 3.0 and hints <= 4.2, "typical free player earns 3-4 hints a day in weeks 2-13 (%.2f)" % hints)
	_check(int(typical["level_day7"]) >= 60 and int(typical["level_day7"]) <= 110,
		"about 80 levels in the first week (%d)" % int(typical["level_day7"]))
	var light: Dictionary = EconomyModel.simulate({"days": 120, "levels_week1": 5, "levels_month1": 4,
		"levels_later": 3})["summary"]
	_check(float(light["hint_capacity_week2_month3"]) >= 2.5,
		"a light player still earns 2.5+ hints a day (%.2f)" % float(light["hint_capacity_week2_month3"]))
	var keen: Dictionary = EconomyModel.simulate({"days": 420, "house_share": 0.9})["summary"]
	var full: int = int(keen["house_full_day"])
	_check(full >= 240 and full <= 305, "a player saving for the house fills it in 8-10 months (day %d)" % full)
	var spender: Dictionary = EconomyModel.simulate({"days": 120, "hints_per_day": 2.0})["summary"]
	_check(int(spender["house_items_bought"]) > 0, "two paid hints a day still leave fish for the Cat House")
	_check(EconomyModel.quest_fish_per_day([0.0, 0.0, 0.0]) == 0.0, "no quests, no quest fish")


func _test_house_prices() -> void:
	var items: Array[Dictionary] = EconomyModel.house_items()
	_check(items.size() >= 70, "Cat House sells %d items" % items.size())
	var total: int = EconomyModel.house_total_price()
	_check(total >= 45000 and total <= 58000, "whole Cat House costs 45k-58k fish (%d)" % total)
	var ok: bool = true
	for it: Dictionary in items:
		var p: int = int(it.get("price", 0))
		if p < 150 or p > 2500:
			ok = false
	_check(ok, "every price stays within 150-2500 fish (design 14.3)")
	_check(int(items[0].get("price", 0)) < int(items[items.size() - 1].get("price", 0)), "house_items sorted by price")


func _test_release_kinds() -> void:
	_check(LevelPlan.limit_kinds_to_release, "the game ships with the v1.0 kind limit on")
	for kind: String in ["twin", "kitten", "mirror"]:
		_check(not LevelPlan.is_kind_released(kind), "%s is not in v1.0" % kind)
	var bad: Array[int] = []
	for n: int in range(451, 1201, 7):
		for kind: Variant in LevelPlan.kinds(n).keys():
			if not LevelPlan.is_kind_released(str(kind)):
				bad.append(n)
		if not LevelPlan.intro_key(n).is_empty() and not LevelPlan.is_kind_released(LevelPlan.intro_key(n)):
			bad.append(n)
	_check(bad.is_empty(), "Bonus Nights bring only v1.0 kinds %s" % str(bad.slice(0, 5)))
	var released_seen: Dictionary = {}
	for n: int in range(1, 451):
		for kind: Variant in LevelPlan.kinds(n).keys():
			released_seen[str(kind)] = true
	for kind: Variant in released_seen.keys():
		_check(LevelPlan.is_kind_released(str(kind)), "kind %s used before 450 is released" % str(kind))


func _test_seed_stability() -> void:
	_check(LevelPlan.SEED_VERSION == 2, "SEED_VERSION stays 2: levels 1-450 look the same after updates")
	_check(LevelPlan.VERSION > LevelPlan.SEED_VERSION, "VERSION (cache) moved on separately")
	_check(LevelPlan.seed_for(37, 1) == LevelPlan.fnv1a_32("sleepycats|2|37|1"), "seed formula unchanged")
	_check(LevelPlan.seed_for(37, 1, 2) == LevelPlan.fnv1a_32("sleepycats|2|37|1|h2"), "help seed formula unchanged")


func _test_level_stats_core() -> void:
	_reset()
	_check(LevelStats.counts(12) == [0, 0, 0, 0], "unplayed level has zero counts")
	LevelStats.record_start(12)
	var s: LevelSession = LevelSession.new(12, "x")
	LevelStats.record_hint(12, s)
	LevelStats.record_hint(12, s)
	LevelStats.record_left(12, s)
	LevelStats.record_left(12, s)
	_check(LevelStats.counts(12) == [1, 0, 1, 1], "hint and leave count once per attempt %s" % str(LevelStats.counts(12)))
	var back: LevelSession = LevelSession.from_dict(s.to_dict())
	LevelStats.record_hint(12, back)
	_check(back.stats_flags == (LevelStats.FLAG_HINT | LevelStats.FLAG_LEFT) and LevelStats.counts(12)[LevelStats.HINTED] == 1,
		"flags survive the board save")
	LevelStats.record_win(12)
	LevelStats.record_start(12)
	_check(LevelStats.counts(12) == [2, 1, 1, 1], "second attempt counted")
	_check(is_equal_approx(LevelStats.hint_rate(12), 0.5) and is_equal_approx(LevelStats.left_rate(12), 0.5), "rates")
	LevelStats.record_start(0)
	LevelStats.record_hint(5, null)
	_check(not (_sm.call("get_value", LevelStats.KEY, {}) as Dictionary).has("0"), "level 0 (debug files) is not counted")
	_check(LevelStats.counts(5) == [0, 0, 0, 0], "no session, no count")
	_check(LevelStats.counts(9, {"9": [4, "3", -1]}) == [4, 3, 0, 0], "odd rows are read safely")


func _test_problem_levels() -> void:
	var st: Dictionary = {}
	for n: int in range(20, 41):
		st[str(n)] = [10, 9, 1, 1]   # 10 % hints, 10 % left
	st["30"] = [10, 6, 5, 4]         # 50 % hints, 40 % left
	st["35"] = [10, 8, 2, 3]         # 30 % left = 3x neighbours
	st["38"] = [2, 0, 2, 2]          # too few attempts
	var found: Array[Dictionary] = LevelStats.problem_levels(st)
	var nums: Array[int] = []
	for f: Dictionary in found:
		nums.append(int(f["n"]))
	_check(nums == [30, 35], "problem levels 30 (hints + left) and 35 (left) %s" % str(nums))
	if found.size() == 2:
		_check(found[0]["reasons"] == ["hints", "left"] and found[1]["reasons"] == ["left"], "reasons listed")
		_check(is_equal_approx(float(found[1]["neighbour_left_rate"]), 1.2 / 9.0), "neighbours' leave rate ignores the level itself (%.3f)" % float(found[1]["neighbour_left_rate"]))
	_check(LevelStats.problem_levels({"7": [10, 10, 4, 0]}).is_empty(), "exactly 40 % hints is not over the limit")
	_check(LevelStats.problem_levels({"7": [10, 2, 0, 8]}).is_empty(), "no neighbours: leave rate cannot be compared")


func _test_game_screen_stats() -> void:
	_reset(100, 7)
	var game_script: GDScript = load(GAME_SCREEN_PATH) as GDScript
	var screen: Control = game_script.new() as Control
	root.add_child(screen)
	await process_frame
	_check(LevelStats.counts(7) == [1, 0, 0, 0], "opening level 7 counts one start %s" % str(LevelStats.counts(7)))
	screen.call("_on_hint_used", false)
	screen.call("_on_hint_used", true)
	_check(LevelStats.counts(7)[LevelStats.HINTED] == 1, "two hints, one hinted attempt")
	await _close(screen)
	_check(LevelStats.counts(7) == [1, 0, 1, 1], "leaving mid-level counts one leave %s" % str(LevelStats.counts(7)))
	screen = game_script.new() as Control
	root.add_child(screen)
	await process_frame
	_check(LevelStats.counts(7)[LevelStats.STARTS] == 1, "a resumed board is the same attempt")
	screen.call("_on_hint_used", false)
	await _close(screen)
	_check(LevelStats.counts(7) == [1, 0, 1, 1], "the resumed attempt is not counted twice %s" % str(LevelStats.counts(7)))
	screen = game_script.new() as Control
	root.add_child(screen)
	await process_frame
	screen.call("_on_level_solved")
	_check(LevelStats.counts(7)[LevelStats.WINS] == 1, "the win is counted")
	await _close(screen)
	_check(LevelStats.counts(7)[LevelStats.LEFT] == 1, "closing after the win is not a leave")
	_reset(100, 9)
	_gs.set("daily_date", "2026-12-07")
	screen = game_script.new() as Control
	root.add_child(screen)
	await process_frame
	screen.call("_on_hint_used", false)
	await _close(screen)
	_check((_sm.call("get_value", LevelStats.KEY, {}) as Dictionary).is_empty(), "the daily puzzle is not counted")


func _reset(fish: int = 100, level: int = 1) -> void:
	_cleanup()
	if _sm != null:
		_sm.call("load_data")
		_sm.call("set_value", "settings.reduce_motion", true)
	if _gs != null:
		_gs.set("fish", fish)
		_gs.set("current_level", level)
		_gs.set("daily_date", "")
		_gs.set("routine_active", false)
		_gs.set("pajama_stage", -1)
		_gs.set("zen_config", {})


func _cleanup() -> void:
	for p: String in [TEST_SAVE, TEST_SAVE + ".bak", TEST_SAVE + ".tmp"]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))


func _close(node: Node) -> void:
	var t0: int = Time.get_ticks_msec()
	while not LevelRepository._prebuilding.is_empty() and Time.get_ticks_msec() - t0 < 60000:
		await process_frame
	node.queue_free()
	await process_frame


func _check(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		print("FAIL: " + label)
