extends SceneTree
## Day 13: invisible help. Uses a temporary save path; never touches the player's save.
## Run: godot --headless --path . --script res://tests/test_assist.gd

const TEST_SAVE := "user://test_assist_save.json"

var _passed: int = 0
var _failed: int = 0
var _sm: Node
var _old_path: String


func _initialize() -> void:
	_sm = root.get_node("SaveManager")
	_old_path = str(_sm.get("save_path"))
	_sm.set("save_path", TEST_SAVE)
	_sm.call("load_data")
	_sm.call("set_value", "recent", [])
	_sm.call("set_value", "help_level", 0)

	_test_pure_rules()
	_test_slow_steps_down()
	_test_fast_steps_up()
	_test_three_hint_level()
	_test_new_room_drifts_back()
	_test_tutorial_untouched()

	_sm.set("save_path", _old_path)
	_sm.call("load_data")
	for p: String in [TEST_SAVE, TEST_SAVE + ".bak", TEST_SAVE + ".tmp"]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
	print("Assist tests finished: %d passed, %d failed" % [_passed, _failed])
	quit(1 if _failed > 0 else 0)


func _entry(tier: int, sec: float, hints: int) -> Dictionary:
	return {"n": 0, "tier": tier, "ms": int(sec * 1000.0), "hints": hints, "undos": 0, "restarts": 0}


func _test_pure_rules() -> void:
	var s: LevelSession = LevelSession.new(30, "x")
	var normal: Array = [_entry(2, 75, 0), _entry(2, 70, 0), _entry(2, 80, 0)]
	_check(InvisibleHelp.decide_step(30, 2, s, normal) == 0, "normal pace: no change")
	var slow: Array = [_entry(2, 200, 0), _entry(2, 190, 0)]
	_check(InvisibleHelp.decide_step(30, 2, s, slow) == -1, "slow: one step easier")
	var hinty: Array = [_entry(2, 70, 1), _entry(2, 70, 1), _entry(2, 70, 1)]
	_check(InvisibleHelp.decide_step(30, 2, s, hinty) == -1, "3 hints in the window: easier")
	var fast: Array = []
	for i: int in 5:
		fast.append(_entry(3, 30, 0))
	_check(InvisibleHelp.decide_step(30, 3, s, fast) == 1, "5 fast hintless: one step harder")
	var four_fast: Array = fast.slice(0, 4)
	_check(InvisibleHelp.decide_step(30, 3, s, four_fast) == 0, "needs 5 results to step harder")


func _finish(n: int, tier: int, sec: float, hints: int) -> int:
	var lvl: LevelData = LevelData.new()
	lvl.id = "lvl_%d" % n
	lvl.tier = tier
	var s: LevelSession = LevelSession.new(n, lvl.id)
	s.elapsed_ms = int(sec * 1000.0)
	s.hints_used = hints
	Progress.record_completion(lvl, n, s)
	return InvisibleHelp.update_after(n, tier, s)


func _reset() -> void:
	_sm.call("set_value", "recent", [])
	_sm.call("set_value", "help_level", 0)


func _test_slow_steps_down() -> void:
	_reset()
	var seen: Array[int] = []
	for i: int in 8:
		seen.append(_finish(20 + i, 2, 400.0, 0))
	_check(seen.slice(0, 4) == [-1, -2, -3, -4], "slow player steps down one per level %s" % str(seen))
	_check(seen[7] == -4, "never below -4")


func _test_fast_steps_up() -> void:
	_reset()
	var seen: Array[int] = []
	for i: int in 10:
		seen.append(_finish(10 + i, 2, 20.0, 0))
	_check(seen[3] == 0 and seen[4] == 1, "steps up only after 5 fast results %s" % str(seen))
	_check(seen[9] == 3, "never above +3 %s" % str(seen))
	for i: int in range(1, seen.size()):
		_check(absi(seen[i] - seen[i - 1]) <= 1, "at most one step per level (%d)" % i)


func _test_three_hint_level() -> void:
	_reset()
	for i: int in 2:
		_finish(10 + i, 2, 70.0, 0)
	_check(_finish(12, 2, 70.0, 3) == -1, "a 3-hint level makes the next one easier at once")


func _test_new_room_drifts_back() -> void:
	_reset()
	_sm.call("set_value", "help_level", -3)
	_check(_finish(51, 2, 75.0, 0) == -2, "first level of a new room moves toward 0")
	_check(_finish(52, 2, 75.0, 0) == -1, "second level of a new room moves toward 0")
	_check(_finish(55, 2, 75.0, 0) == -1, "later in the room it stays")


func _test_tutorial_untouched() -> void:
	_reset()
	_check(_finish(3, 1, 900.0, 5) == 0, "tutorial levels never change help")


func _check(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		print("FAIL: " + label)
