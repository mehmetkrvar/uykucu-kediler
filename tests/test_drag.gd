extends SceneTree

const DragLogicScript = preload("res://scripts/core/drag_logic.gd")
const HapticsScript = preload("res://scripts/core/haptics.gd")

var _passed: int = 0
var _failed: int = 0
var _ran: bool = false


class _FakeSaveManager:
	extends Node
	var haptics_value: bool = true

	func get_value(key: String, default_value: Variant = null) -> Variant:
		if key == "settings.haptics":
			return haptics_value
		return default_value


func _process(_delta: float) -> bool:
	if _ran:
		return false
	_ran = true
	_run_tests()
	return false


func _run_tests() -> void:
	_test_with_repository_levels()
	_test_begin_invalid_cells()
	_test_rect_four_directions_and_clamping()
	_test_moved_and_is_tap()
	_test_all_statuses_and_priority_order()
	_test_mystery_cat_and_badge_text()
	_test_cancel_and_restart()
	_test_haptics_headless()
	_finish()


func _make_hand_built_level() -> LevelData:
	# 6x5 board:
	# Row 0: ....._   (void at (5,0))
	# Row 1: ..#...   (obstacle at (2,1))
	# Row 2: ......
	# Row 3: ......
	# Row 4: _.....   (void at (0,4))
	return LevelData.from_dict({
		"id": "drag_test_handbuilt",
		"width": 6,
		"height": 5,
		"tier": 1,
		"rows": [
			"....._",
			"..#...",
			"......",
			"......",
			"_.....",
		],
		"cats": [
			{"x": 0, "y": 0, "n": 6, "kind": "normal"},
			{"x": 4, "y": 1, "n": 4, "kind": "mystery"},
			{"x": 1, "y": 3, "n": 2, "kind": "normal"},
			{"x": 4, "y": 3, "n": 3, "kind": "normal"},
		],
	})


func _test_with_repository_levels() -> void:
	var lvl1: LevelData = LevelRepository.load_level(1)
	_check(lvl1 != null, "LevelRepository.load_level(1) succeeds")
	if lvl1 != null:
		var state1: BoardState = BoardState.new(lvl1)
		var drag1: DragLogicScript = DragLogicScript.new(state1)
		_check(
			not drag1.active
			and not drag1.moved
			and drag1.rect() == Rect2i()
			and drag1.area() == 0
			and drag1.status() == DragLogicScript.Status.NONE
			and drag1.target_number() == 0
			and not drag1.is_tap(),
			"Fresh DragLogic starts inactive with Status.NONE and zero rect"
		)
		_check(not drag1.update(Vector2i(1, 1)), "update() returns false when inactive")

		# handmade_001: 3x3, cat at (0,0) with n=3
		_check(drag1.begin(Vector2i(0, 0)), "begin() on playable cell (0,0) in level 1 returns true")
		_check(
			drag1.status() == DragLogicScript.Status.OK and drag1.badge_text() == "1/3",
			"1x1 on n=3 cat in level 1 is OK with badge '1/3'"
		)
		_check(drag1.update(Vector2i(2, 0)), "update() to (2,0) in level 1 changes rect")
		_check(
			drag1.rect() == Rect2i(0, 0, 3, 1)
			and drag1.area() == 3
			and drag1.status() == DragLogicScript.Status.CORRECT
			and drag1.badge_text() == "3/3",
			"3x1 on n=3 cat in level 1 is CORRECT with badge '3/3'"
		)

	var lvl2: LevelData = LevelRepository.load_level(2)
	_check(lvl2 != null, "LevelRepository.load_level(2) succeeds")
	if lvl2 != null:
		# handmade_002: 4x4, cats at (1,0) n=6, (3,0) n=4, (0,2) n=4, (2,2) n=2
		var state2: BoardState = BoardState.new(lvl2)
		var drag2: DragLogicScript = DragLogicScript.new(state2)
		_check(drag2.begin(Vector2i(0, 0)), "begin() on (0,0) in level 2 returns true")
		_check(drag2.update(Vector2i(1, 1)), "update() to (1,1) in level 2 spans 2x2 over n=6 cat")
		_check(
			drag2.area() == 4
			and drag2.target_number() == 6
			and drag2.status() == DragLogicScript.Status.OK
			and drag2.badge_text() == "4/6",
			"Level 2 area 4 over single cat n=6 gives status OK and badge_text '4/6'"
		)
		_check(drag2.update(Vector2i(2, 1)), "update() to (2,1) in level 2 spans 3x2 over n=6 cat")
		_check(
			drag2.area() == 6
			and drag2.status() == DragLogicScript.Status.CORRECT
			and drag2.badge_text() == "6/6",
			"Level 2 area 6 over single cat n=6 gives status CORRECT and badge_text '6/6'"
		)
		_check(drag2.update(Vector2i(3, 0)), "update() to (3,0) in level 2 spans 4x1 over two cats")
		_check(
			drag2.area() == 4
			and drag2.target_number() == 0
			and drag2.status() == DragLogicScript.Status.MULTI_CAT
			and drag2.badge_text() == "4",
			"Level 2 area 4 over two cats gives status MULTI_CAT and badge_text '4'"
		)


func _test_begin_invalid_cells() -> void:
	var lvl: LevelData = _make_hand_built_level()
	var state: BoardState = BoardState.new(lvl)
	var drag: DragLogicScript = DragLogicScript.new(state)

	# Obstacle cell (2, 1)
	_check(
		not drag.begin(Vector2i(2, 1)) and not drag.active and drag.status() == DragLogicScript.Status.NONE,
		"begin() on obstacle returns false and stays inactive"
	)

	# Void cells (5, 0) and (0, 4)
	_check(
		not drag.begin(Vector2i(5, 0)) and not drag.active and drag.rect() == Rect2i(),
		"begin() on top-right void cell returns false and stays inactive"
	)
	_check(
		not drag.begin(Vector2i(0, 4)) and not drag.active and drag.status() == DragLogicScript.Status.NONE,
		"begin() on bottom-left void cell returns false and stays inactive"
	)

	# Out-of-bounds cells on all four sides
	var oob_cells: Array[Vector2i] = [
		Vector2i(-1, 0),
		Vector2i(0, -1),
		Vector2i(6, 2),
		Vector2i(2, 5),
		Vector2i(-100, -100),
		Vector2i(100, 100),
	]
	var all_oob_rejected: bool = true
	for cell: Vector2i in oob_cells:
		if drag.begin(cell) or drag.active or drag.status() != DragLogicScript.Status.NONE:
			all_oob_rejected = false
	_check(all_oob_rejected, "begin() on out-of-bounds cells returns false and stays inactive")


func _test_rect_four_directions_and_clamping() -> void:
	var lvl: LevelData = _make_hand_built_level()
	var state: BoardState = BoardState.new(lvl)
	var drag: DragLogicScript = DragLogicScript.new(state)

	# Anchor at center (2, 2)
	_check(drag.begin(Vector2i(2, 2)), "begin() at (2,2) succeeds")
	_check(drag.rect() == Rect2i(2, 2, 1, 1) and drag.area() == 1, "Initial rect() at anchor is 1x1")

	# 1) Down-right: (2,2) -> (4,3) => pos=(2,2), size=(3,2)
	_check(drag.update(Vector2i(4, 3)), "update() down-right returns true")
	_check(drag.rect() == Rect2i(2, 2, 3, 2) and drag.area() == 6, "rect() down-right is Rect2i(2, 2, 3, 2)")

	# 2) Down-left: (2,2) -> (0,3) => pos=(0,2), size=(3,2)
	_check(drag.update(Vector2i(0, 3)), "update() down-left returns true")
	_check(drag.rect() == Rect2i(0, 2, 3, 2) and drag.area() == 6, "rect() down-left is Rect2i(0, 2, 3, 2)")

	# 3) Up-right: (2,2) -> (4,0) => pos=(2,0), size=(3,3)
	_check(drag.update(Vector2i(4, 0)), "update() up-right returns true")
	_check(drag.rect() == Rect2i(2, 0, 3, 3) and drag.area() == 9, "rect() up-right is Rect2i(2, 0, 3, 3)")

	# 4) Up-left: (2,2) -> (0,0) => pos=(0,0), size=(3,3)
	_check(drag.update(Vector2i(0, 0)), "update() up-left returns true")
	_check(drag.rect() == Rect2i(0, 0, 3, 3) and drag.area() == 9, "rect() up-left is Rect2i(0, 0, 3, 3)")

	# Repeating identical cell returns false
	_check(not drag.update(Vector2i(0, 0)), "update() with unchanged cell returns false")

	# Clamping far outside on all corners (grid is 6x5 -> valid x in 0..5, y in 0..4)
	_check(drag.update(Vector2i(999, 999)), "update() far bottom-right changes rect and clamps")
	_check(
		drag.current == Vector2i(5, 4) and drag.rect() == Rect2i(2, 2, 4, 3),
		"update(999, 999) clamps current to (5,4) and rect to Rect2i(2, 2, 4, 3)"
	)
	_check(not drag.update(Vector2i(50, 77)), "Another far bottom-right update clamps to same (5,4) and returns false")

	_check(drag.update(Vector2i(-999, -999)), "update() far top-left clamps to (0,0)")
	_check(
		drag.current == Vector2i(0, 0) and drag.rect() == Rect2i(0, 0, 3, 3),
		"update(-999, -999) clamps current to (0,0) and rect to Rect2i(0, 0, 3, 3)"
	)

	_check(drag.update(Vector2i(250, -40)), "update() far top-right clamps to (5,0)")
	_check(
		drag.current == Vector2i(5, 0) and drag.rect() == Rect2i(2, 0, 4, 3),
		"update(250, -40) clamps current to (5,0) and rect to Rect2i(2, 0, 4, 3)"
	)

	_check(drag.update(Vector2i(-40, 250)), "update() far bottom-left clamps to (0,4)")
	_check(
		drag.current == Vector2i(0, 4) and drag.rect() == Rect2i(0, 2, 3, 3),
		"update(-40, 250) clamps current to (0,4) and rect to Rect2i(0, 2, 3, 3)"
	)


func _test_moved_and_is_tap() -> void:
	var lvl: LevelData = _make_hand_built_level()
	var state: BoardState = BoardState.new(lvl)
	var drag: DragLogicScript = DragLogicScript.new(state)

	_check(drag.begin(Vector2i(1, 2)), "begin() at (1,2) succeeds")
	_check(not drag.moved and drag.is_tap(), "Right after begin(), moved is false and is_tap() is true")

	# Updating to same cell keeps moved == false and is_tap() == true
	_check(not drag.update(Vector2i(1, 2)), "update() to same anchor cell returns false")
	_check(not drag.moved and drag.is_tap(), "After same-cell update(), moved is still false and is_tap() is true")

	# Move away from anchor
	_check(drag.update(Vector2i(2, 2)), "update() away from anchor returns true")
	_check(drag.moved and not drag.is_tap(), "After moving away, moved is true and is_tap() is false")

	# Move back to anchor -> NOT a tap
	_check(drag.update(Vector2i(1, 2)), "update() back to anchor returns true (rect shrunk)")
	_check(
		drag.rect() == Rect2i(1, 2, 1, 1) and drag.moved and not drag.is_tap(),
		"Moving away and back to anchor keeps moved == true and is_tap() == false"
	)

	# Edge anchor clamped outside onto itself stays a tap
	drag.cancel()
	_check(drag.begin(Vector2i(0, 0)), "begin() at edge (0,0) succeeds")
	_check(not drag.update(Vector2i(-5, -5)), "update(-5,-5) from edge (0,0) clamps to (0,0) with no rect change")
	_check(not drag.moved and drag.is_tap(), "Clamping onto anchor itself does not mark moved")


func _test_all_statuses_and_priority_order() -> void:
	var lvl: LevelData = _make_hand_built_level()
	var state: BoardState = BoardState.new(lvl)

	# Add a fixed blanket at (3,4)-(4,4) and a non-fixed blanket at (0,2)-(1,2)
	var fixed_b: Blanket = Blanket.new(Rect2i(3, 4, 2, 1), 2, true)
	state.blankets.append(fixed_b)
	state.place(Rect2i(0, 2, 2, 1))

	var drag: DragLogicScript = DragLogicScript.new(state)

	# NONE when inactive
	_check(drag.status() == DragLogicScript.Status.NONE, "Status is NONE when inactive")

	# OK: single normal cat (0,0) n=6 with area 4
	drag.begin(Vector2i(0, 0))
	drag.update(Vector2i(1, 1))
	_check(drag.status() == DragLogicScript.Status.OK, "Status is OK for 1 normal cat with wrong area (4 != 6)")

	# CORRECT: single normal cat (0,0) n=6 with area 6, also overlapping a NON-fixed blanket at (0,2)-(1,2)
	drag.update(Vector2i(1, 2))
	_check(
		drag.rect() == Rect2i(0, 0, 2, 3) and drag.status() == DragLogicScript.Status.CORRECT,
		"Status is CORRECT for area == cat.number even when overlapping a non-fixed blanket"
	)

	# NO_CAT: playable rect (2,2,2,2) with 0 cats
	drag.begin(Vector2i(2, 2))
	drag.update(Vector2i(3, 3))
	_check(
		drag.area() == 4 and drag.status() == DragLogicScript.Status.NO_CAT,
		"Status is NO_CAT when playable rect contains 0 cats"
	)

	# MULTI_CAT: playable rect (1,3,4,1) containing cats (1,3) and (4,3)
	drag.begin(Vector2i(1, 3))
	drag.update(Vector2i(4, 3))
	_check(
		drag.area() == 4 and drag.status() == DragLogicScript.Status.MULTI_CAT,
		"Status is MULTI_CAT when playable rect contains 2 cats"
	)

	# BLOCKED with obstacle at (2,1)
	drag.begin(Vector2i(1, 1))
	drag.update(Vector2i(3, 1))
	_check(drag.status() == DragLogicScript.Status.BLOCKED, "Status is BLOCKED when rect includes an obstacle")

	# BLOCKED with void at (5,0)
	drag.begin(Vector2i(4, 0))
	drag.update(Vector2i(5, 0))
	_check(drag.status() == DragLogicScript.Status.BLOCKED, "Status is BLOCKED when rect includes a void cell")

	# BLOCKED with fixed blanket at (3,4)-(4,4) (dragging into it)
	drag.begin(Vector2i(3, 3))
	drag.update(Vector2i(4, 4))
	_check(drag.status() == DragLogicScript.Status.BLOCKED, "Status is BLOCKED when rect overlaps a fixed blanket")

	# BLOCKED when beginning directly on a playable cell covered by a fixed blanket
	_check(drag.begin(Vector2i(3, 4)), "begin() on playable cell under fixed blanket returns true")
	_check(drag.status() == DragLogicScript.Status.BLOCKED, "Status is BLOCKED for 1x1 rect on fixed blanket")

	# Priority order checks:
	# 1) BLOCKED beats MULTI_CAT: (0,0)-(4,1) has obstacle (2,1) AND 2 cats ((0,0) and (4,1))
	drag.begin(Vector2i(0, 0))
	drag.update(Vector2i(4, 1))
	_check(
		drag.status() == DragLogicScript.Status.BLOCKED,
		"Status priority: BLOCKED takes precedence over MULTI_CAT"
	)

	# 2) BLOCKED beats NO_CAT: (2,0)-(2,1) has obstacle (2,1) AND 0 cats
	drag.begin(Vector2i(2, 0))
	drag.update(Vector2i(2, 1))
	_check(
		drag.status() == DragLogicScript.Status.BLOCKED,
		"Status priority: BLOCKED takes precedence over NO_CAT"
	)

	# 3) BLOCKED beats CORRECT (even for MYSTERY cat): (2,1)-(4,1) has obstacle (2,1) AND MYSTERY cat (4,1)
	drag.begin(Vector2i(4, 1))
	drag.update(Vector2i(2, 1))
	_check(
		drag.status() == DragLogicScript.Status.BLOCKED,
		"Status priority: BLOCKED takes precedence over MYSTERY CORRECT"
	)

	# 4) MULTI_CAT beats MYSTERY CORRECT: (4,1)-(4,3) has MYSTERY cat (4,1) AND normal cat (4,3)
	drag.begin(Vector2i(4, 1))
	drag.update(Vector2i(4, 3))
	_check(
		drag.status() == DragLogicScript.Status.MULTI_CAT,
		"Status priority: MULTI_CAT takes precedence over MYSTERY CORRECT"
	)


func _test_mystery_cat_and_badge_text() -> void:
	var lvl: LevelData = _make_hand_built_level()
	var state: BoardState = BoardState.new(lvl)
	var drag: DragLogicScript = DragLogicScript.new(state)

	# MYSTERY cat at (4,1) with hidden number=4 -> ANY valid single-cat area is CORRECT,
	# target_number() == 0, and badge_text() shows only area (never "area/4").
	_check(drag.begin(Vector2i(4, 1)), "begin() on MYSTERY cat cell (4,1) succeeds")
	_check(
		drag.area() == 1
		and drag.status() == DragLogicScript.Status.CORRECT
		and drag.target_number() == 0
		and drag.badge_text() == "1",
		"MYSTERY cat with area 1 is CORRECT, target_number == 0, badge_text == '1'"
	)

	drag.update(Vector2i(5, 1)) # 2x1, area 2
	_check(
		drag.area() == 2
		and drag.status() == DragLogicScript.Status.CORRECT
		and drag.target_number() == 0
		and drag.badge_text() == "2",
		"MYSTERY cat with area 2 is CORRECT, badge_text == '2'"
	)

	drag.update(Vector2i(5, 2)) # 2x2, area 4 (equals hidden number)
	_check(
		drag.area() == 4
		and drag.status() == DragLogicScript.Status.CORRECT
		and drag.target_number() == 0
		and drag.badge_text() == "4",
		"MYSTERY cat with area 4 is CORRECT, badge_text == '4' (not '4/4')"
	)

	drag.begin(Vector2i(5, 1))
	drag.update(Vector2i(3, 2)) # 3x2, area 6, contains only MYSTERY cat (4,1)
	_check(
		drag.area() == 6
		and drag.status() == DragLogicScript.Status.CORRECT
		and drag.target_number() == 0
		and drag.badge_text() == "6",
		"MYSTERY cat with area 6 is CORRECT, badge_text == '6'"
	)

	# Explicit badge_text comparison: "4/6" (single normal cat n=6) vs "4" (NO_CAT / MULTI_CAT / MYSTERY)
	drag.begin(Vector2i(0, 0))
	drag.update(Vector2i(1, 1)) # area 4 over normal cat n=6
	_check(drag.badge_text() == "4/6", "badge_text() is '4/6' when area is 4 and single cat number is 6")

	drag.begin(Vector2i(2, 2))
	drag.update(Vector2i(3, 3)) # area 4 over NO_CAT
	_check(drag.badge_text() == "4", "badge_text() is '4' when area is 4 and no cat inside")

	drag.begin(Vector2i(1, 3))
	drag.update(Vector2i(4, 3)) # area 4 over MULTI_CAT
	_check(drag.badge_text() == "4", "badge_text() is '4' when area is 4 and multiple cats inside")


func _test_cancel_and_restart() -> void:
	var lvl: LevelData = _make_hand_built_level()
	var state: BoardState = BoardState.new(lvl)
	var drag: DragLogicScript = DragLogicScript.new(state)

	drag.begin(Vector2i(0, 0))
	drag.update(Vector2i(1, 1))
	_check(drag.active and drag.moved and drag.area() == 4, "Pre-cancel state is active, moved, area 4")

	drag.cancel()
	_check(
		not drag.active
		and not drag.moved
		and not drag.is_tap()
		and drag.rect() == Rect2i()
		and drag.area() == 0
		and drag.status() == DragLogicScript.Status.NONE
		and drag.target_number() == 0,
		"cancel() resets active, moved, is_tap, rect, area, status, target_number"
	)
	_check(not drag.update(Vector2i(2, 2)) and not drag.active, "update() after cancel() returns false and stays inactive")

	# Restarting drag after cancel works cleanly
	_check(drag.begin(Vector2i(1, 3)), "begin() after cancel() succeeds")
	_check(drag.active and not drag.moved and drag.is_tap() and drag.rect() == Rect2i(1, 3, 1, 1), "Restarted drag after cancel() is clean")


func _test_haptics_headless() -> void:
	# 1) With default autoloads (if present)
	_check(not HapticsScript.enabled(), "Haptics.enabled() returns false in headless/desktop run")
	HapticsScript.tick()
	HapticsScript.soft()
	HapticsScript.thud()
	HapticsScript.puff()
	_check(true, "Haptics tick/soft/thud/puff callable headless with autoloads without errors")

	# 2) With SaveManager completely absent from root
	var existing_sm: Node = root.get_node_or_null("SaveManager")
	if existing_sm != null:
		root.remove_child(existing_sm)

	_check(root.get_node_or_null("SaveManager") == null, "SaveManager temporarily removed from root")
	_check(not HapticsScript.enabled(), "Haptics.enabled() safely returns false when SaveManager is missing")
	HapticsScript.tick()
	HapticsScript.soft()
	HapticsScript.thud()
	HapticsScript.puff()
	_check(true, "Haptics tick/soft/thud/puff callable without errors when SaveManager is missing")

	# 3) With SaveManager present and settings.haptics == false (and true)
	var fake_sm: _FakeSaveManager = _FakeSaveManager.new()
	fake_sm.name = "SaveManager"
	fake_sm.haptics_value = false
	root.add_child(fake_sm)
	_check(not HapticsScript.enabled(), "Haptics.enabled() returns false when settings.haptics is false")
	HapticsScript.tick()
	HapticsScript.soft()
	HapticsScript.thud()
	HapticsScript.puff()
	fake_sm.haptics_value = true
	_check(not HapticsScript.enabled(), "Haptics.enabled() still returns false headless even when settings.haptics is true")
	root.remove_child(fake_sm)
	fake_sm.free()

	# Restore original SaveManager if one was present
	if existing_sm != null:
		root.add_child(existing_sm)


func _check(condition: bool, label: String) -> void:
	if condition:
		_passed += 1
		print("PASS: %s" % label)
	else:
		_failed += 1
		print("FAIL: %s" % label)


func _finish() -> void:
	print("Drag tests finished: %d passed, %d failed" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)
