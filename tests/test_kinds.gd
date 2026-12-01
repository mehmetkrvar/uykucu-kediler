extends SceneTree

const KindRulesScript = preload("res://scripts/core/kind_rules.gd")
const RuleCheckerScript = preload("res://scripts/core/rule_checker.gd")

var _passed: int = 0
var _failed: int = 0
var _ran: bool = false


func _process(_delta: float) -> bool:
	if _ran:
		return false
	_ran = true
	_run_tests()
	return false


func _run_tests() -> void:
	_test_kind_rules_area_and_shape()
	_test_kind_rules_window()
	_test_kind_rules_mirror_and_pairs()
	_test_kind_rules_neighbours()
	_test_level_data_fixed_and_validate()
	_test_board_state_fixed_blankets()
	_test_rule_checker_verdicts_and_moods()
	_test_mixed_board_is_solved()
	_finish()


func _make_cat(x: int, y: int, n: int, kind_str: String = "normal", grp: int = 0) -> CatData:
	return CatData.from_dict({
		"x": x,
		"y": y,
		"n": n,
		"kind": kind_str,
		"group": grp,
	})


func _test_kind_rules_area_and_shape() -> void:
	# Null safety
	_check(
		not KindRulesScript.area_ok(null, Rect2i(0, 0, 1, 1))
		and not KindRulesScript.shape_ok(null, Rect2i(0, 0, 1, 1))
		and not KindRulesScript.unary_ok(null, null, Rect2i(0, 0, 1, 1)),
		"KindRules area_ok/shape_ok/unary_ok handle null safely"
	)

	# NORMAL
	var c_norm: CatData = _make_cat(0, 0, 4, "normal")
	_check(
		KindRulesScript.area_ok(c_norm, Rect2i(0, 0, 2, 2))
		and KindRulesScript.area_ok(c_norm, Rect2i(0, 0, 4, 1))
		and not KindRulesScript.area_ok(c_norm, Rect2i(0, 0, 3, 1))
		and not KindRulesScript.area_ok(c_norm, Rect2i(0, 0, 0, 4))
		and not KindRulesScript.area_ok(c_norm, Rect2i(0, 0, -2, -2)),
		"KindRules.area_ok for NORMAL matches exact area and rejects non-positive sizes"
	)
	_check(
		KindRulesScript.shape_ok(c_norm, Rect2i(0, 0, 4, 1))
		and KindRulesScript.shape_ok(c_norm, Rect2i(0, 0, 2, 2)),
		"KindRules.shape_ok for NORMAL accepts any rectangle"
	)

	# MYSTERY (any area >= 1, ignores stored n)
	var c_mys: CatData = _make_cat(0, 0, 4, "mystery")
	_check(
		KindRulesScript.area_ok(c_mys, Rect2i(0, 0, 1, 1))
		and KindRulesScript.area_ok(c_mys, Rect2i(0, 0, 2, 3))
		and KindRulesScript.area_ok(c_mys, Rect2i(0, 0, 2, 2))
		and not KindRulesScript.area_ok(c_mys, Rect2i(0, 0, 0, 2))
		and not KindRulesScript.area_ok(c_mys, Rect2i(0, 0, -1, -1)),
		"KindRules.area_ok for MYSTERY accepts any area >= 1 and rejects empty/negative rects"
	)
	_check(
		KindRulesScript.shape_ok(c_mys, Rect2i(0, 0, 3, 2))
		and KindRulesScript.unary_ok(null, c_mys, Rect2i(0, 0, 3, 2)),
		"KindRules.shape_ok and unary_ok for MYSTERY accept arbitrary positive rects"
	)

	# BOX (square and area == n)
	var c_box4: CatData = _make_cat(0, 0, 4, "box")
	var c_box1: CatData = _make_cat(0, 0, 1, "box")
	var c_box9: CatData = _make_cat(0, 0, 9, "box")
	_check(
		KindRulesScript.shape_ok(c_box4, Rect2i(0, 0, 2, 2))
		and KindRulesScript.shape_ok(c_box1, Rect2i(0, 0, 1, 1))
		and KindRulesScript.shape_ok(c_box9, Rect2i(0, 0, 3, 3))
		and not KindRulesScript.shape_ok(c_box4, Rect2i(0, 0, 4, 1))
		and not KindRulesScript.shape_ok(c_box4, Rect2i(0, 0, 1, 4))
		and not KindRulesScript.shape_ok(c_box4, Rect2i(0, 0, 2, 3))
		and not KindRulesScript.shape_ok(c_box4, Rect2i(0, 0, 0, 0)),
		"KindRules.shape_ok for BOX accepts squares only"
	)
	_check(
		KindRulesScript.unary_ok(null, c_box4, Rect2i(0, 0, 2, 2))
		and not KindRulesScript.unary_ok(null, c_box4, Rect2i(0, 0, 4, 1))
		and not KindRulesScript.unary_ok(null, c_box4, Rect2i(0, 0, 1, 1)),
		"KindRules.unary_ok for BOX requires both square shape and area == n"
	)

	# LONG (width == 1 or height == 1, and area == n)
	var c_long4: CatData = _make_cat(0, 0, 4, "long")
	_check(
		KindRulesScript.shape_ok(c_long4, Rect2i(0, 0, 4, 1))
		and KindRulesScript.shape_ok(c_long4, Rect2i(0, 0, 1, 4))
		and KindRulesScript.shape_ok(c_long4, Rect2i(0, 0, 1, 2))
		and not KindRulesScript.shape_ok(c_long4, Rect2i(0, 0, 2, 2))
		and not KindRulesScript.shape_ok(c_long4, Rect2i(0, 0, 2, 3))
		and not KindRulesScript.shape_ok(c_long4, Rect2i(0, 0, 1, 0)),
		"KindRules.shape_ok for LONG accepts 1-cell-thick lines only"
	)
	_check(
		KindRulesScript.unary_ok(null, c_long4, Rect2i(0, 0, 4, 1))
		and KindRulesScript.unary_ok(null, c_long4, Rect2i(0, 0, 1, 4))
		and not KindRulesScript.unary_ok(null, c_long4, Rect2i(0, 0, 2, 2))
		and not KindRulesScript.unary_ok(null, c_long4, Rect2i(0, 0, 3, 1)),
		"KindRules.unary_ok for LONG requires both line shape and area == n"
	)

	# SLEEPY (always satisfied)
	var c_sleepy: CatData = _make_cat(0, 0, 2, "sleepy")
	_check(
		KindRulesScript.area_ok(c_sleepy, Rect2i(0, 0, 2, 1))
		and KindRulesScript.area_ok(c_sleepy, Rect2i(0, 0, 3, 2))
		and KindRulesScript.shape_ok(c_sleepy, Rect2i(0, 0, 3, 2))
		and KindRulesScript.unary_ok(null, c_sleepy, Rect2i(0, 0, 3, 2)),
		"KindRules area_ok/shape_ok/unary_ok for SLEEPY always return true"
	)

	# Remaining kinds: area == n, shape_ok == true
	var other_kinds: Array[String] = ["twin", "kitten", "mother", "grumpy", "social", "window", "mirror"]
	var others_ok: bool = true
	for k_name: String in other_kinds:
		var c: CatData = _make_cat(0, 0, 6, k_name, 1)
		if not KindRulesScript.area_ok(c, Rect2i(0, 0, 2, 3)):
			others_ok = false
		if KindRulesScript.area_ok(c, Rect2i(0, 0, 2, 2)):
			others_ok = false
		if not KindRulesScript.shape_ok(c, Rect2i(0, 0, 2, 3)):
			others_ok = false
	_check(others_ok, "KindRules.area_ok/shape_ok behave correctly for TWIN/KITTEN/MOTHER/GRUMPY/SOCIAL/WINDOW/MIRROR")


func _test_kind_rules_window() -> void:
	# 5x5 shaped board: VOID at (2,1), OBSTACLE at (2,3)
	var lvl: LevelData = LevelData.from_dict({
		"id": "window_shaped",
		"width": 5,
		"height": 5,
		"rows": [
			".....",
			".._..",
			".....",
			"..#..",
			".....",
		],
		"cats": [
			{"x": 1, "y": 1, "n": 2, "kind": "window"},
			{"x": 0, "y": 0, "n": 21, "kind": "normal"},
		],
	})
	var win_cat: CatData = lvl.cats[0]

	# All 4 outer borders satisfy touches_window
	_check(
		KindRulesScript.touches_window(lvl, Rect2i(1, 0, 2, 1))
		and KindRulesScript.touches_window(lvl, Rect2i(1, 4, 2, 1))
		and KindRulesScript.touches_window(lvl, Rect2i(0, 2, 1, 2))
		and KindRulesScript.touches_window(lvl, Rect2i(4, 2, 1, 2)),
		"KindRules.touches_window is true on top, bottom, left, and right grid borders"
	)

	# Interior rect adjacent to VOID (2,1) via 4-neighbour (left and below) without touching outer border
	_check(
		KindRulesScript.touches_window(lvl, Rect2i(1, 1, 1, 2))
		and KindRulesScript.touches_window(lvl, Rect2i(2, 2, 2, 1)),
		"KindRules.touches_window is true for interior rects 4-adjacent to a VOID cell"
	)

	# Interior rect (1,2)-(1,3): diagonal to VOID (2,1), 4-adjacent to OBSTACLE (2,3), not on border -> false
	_check(
		not KindRulesScript.touches_window(lvl, Rect2i(1, 2, 1, 2)),
		"KindRules.touches_window is false for interior rect only diagonal to VOID or 4-adjacent to OBSTACLE"
	)

	# Interior rect (3,2)-(3,3) on the other side: same check -> false
	_check(
		not KindRulesScript.touches_window(lvl, Rect2i(3, 2, 1, 2)),
		"KindRules.touches_window is false on right interior away from VOID and border"
	)

	# unary_ok combines area + window
	_check(
		KindRulesScript.unary_ok(lvl, win_cat, Rect2i(1, 1, 1, 2))
		and not KindRulesScript.unary_ok(lvl, win_cat, Rect2i(1, 2, 1, 2))
		and not KindRulesScript.unary_ok(lvl, win_cat, Rect2i(0, 0, 3, 1)),
		"KindRules.unary_ok for WINDOW checks both area and touches_window"
	)

	# Null / out-of-bounds / empty rect -> false
	_check(
		not KindRulesScript.touches_window(null, Rect2i(0, 0, 1, 1))
		and not KindRulesScript.touches_window(lvl, Rect2i(0, 0, 0, 1))
		and not KindRulesScript.touches_window(lvl, Rect2i(-1, 0, 2, 1)),
		"KindRules.touches_window rejects null level, zero size, and out-of-bounds rects"
	)


func _test_kind_rules_mirror_and_pairs() -> void:
	# Even width = 6
	var lvl_even: LevelData = LevelData.from_dict({
		"id": "mirror_even",
		"width": 6,
		"height": 4,
		"rows": ["......", "......", "......", "......"],
		"cats": [
			{"x": 0, "y": 0, "n": 2, "kind": "mirror", "group": 1},
			{"x": 5, "y": 0, "n": 2, "kind": "mirror", "group": 1},
			{"x": 0, "y": 1, "n": 2, "kind": "twin", "group": 2},
			{"x": 3, "y": 2, "n": 2, "kind": "twin", "group": 2},
			{"x": 1, "y": 3, "n": 2, "kind": "kitten", "group": 3},
			{"x": 3, "y": 3, "n": 2, "kind": "mother", "group": 3},
			{"x": 5, "y": 3, "n": 12, "kind": "normal", "group": 0},
		],
	})

	_check(
		KindRulesScript.mirror_rect(lvl_even, Rect2i(0, 0, 2, 1)) == Rect2i(4, 0, 2, 1)
		and KindRulesScript.mirror_rect(lvl_even, Rect2i(4, 0, 2, 1)) == Rect2i(0, 0, 2, 1)
		and KindRulesScript.mirror_rect(lvl_even, Rect2i(2, 1, 1, 2)) == Rect2i(3, 1, 1, 2)
		and KindRulesScript.mirror_rect(lvl_even, Rect2i(1, 2, 4, 1)) == Rect2i(1, 2, 4, 1),
		"KindRules.mirror_rect reflects accurately on even width (6)"
	)

	# Odd width = 5
	var lvl_odd: LevelData = LevelData.from_dict({
		"id": "mirror_odd",
		"width": 5,
		"height": 4,
		"rows": [".....", ".....", ".....", "....."],
		"cats": [
			{"x": 0, "y": 0, "n": 2, "kind": "mirror", "group": 1},
			{"x": 4, "y": 0, "n": 2, "kind": "mirror", "group": 1},
			{"x": 2, "y": 2, "n": 16, "kind": "normal"},
		],
	})

	_check(
		KindRulesScript.mirror_rect(lvl_odd, Rect2i(0, 0, 2, 1)) == Rect2i(3, 0, 2, 1)
		and KindRulesScript.mirror_rect(lvl_odd, Rect2i(3, 0, 2, 1)) == Rect2i(0, 0, 2, 1)
		and KindRulesScript.mirror_rect(lvl_odd, Rect2i(1, 1, 1, 2)) == Rect2i(3, 1, 1, 2)
		and KindRulesScript.mirror_rect(lvl_odd, Rect2i(2, 0, 1, 3)) == Rect2i(2, 0, 1, 3)
		and KindRulesScript.mirror_rect(lvl_odd, Rect2i(0, 2, 3, 1)) == Rect2i(2, 2, 3, 1),
		"KindRules.mirror_rect reflects accurately on odd width (5), including center column"
	)

	# partner() lookup
	var mir_a: CatData = lvl_even.cats[0]
	var mir_b: CatData = lvl_even.cats[1]
	var twin_a: CatData = lvl_even.cats[2]
	var twin_b: CatData = lvl_even.cats[3]
	var kitten: CatData = lvl_even.cats[4]
	var mother: CatData = lvl_even.cats[5]
	var normal: CatData = lvl_even.cats[6]

	_check(
		KindRulesScript.partner(lvl_even, mir_a) == mir_b
		and KindRulesScript.partner(lvl_even, mir_b) == mir_a
		and KindRulesScript.partner(lvl_even, twin_a) == twin_b
		and KindRulesScript.partner(lvl_even, twin_b) == twin_a
		and KindRulesScript.partner(lvl_even, kitten) == mother
		and KindRulesScript.partner(lvl_even, mother) == kitten
		and KindRulesScript.partner(lvl_even, normal) == null,
		"KindRules.partner finds exact partner for TWIN, MIRROR, KITTEN, MOTHER and null for NORMAL"
	)

	# pair_ok for TWIN (exact w and h, no rotation)
	_check(
		KindRulesScript.pair_ok(lvl_even, twin_a, Rect2i(0, 1, 2, 1), twin_b, Rect2i(3, 2, 2, 1))
		and not KindRulesScript.pair_ok(lvl_even, twin_a, Rect2i(0, 1, 2, 1), twin_b, Rect2i(3, 2, 1, 2))
		and not KindRulesScript.pair_ok(lvl_even, twin_a, Rect2i(0, 1, 2, 2), twin_b, Rect2i(2, 1, 4, 1)),
		"KindRules.pair_ok for TWIN requires identical (w, h) with no rotation"
	)

	# pair_ok for MIRROR on even and odd widths
	var odd_m1: CatData = lvl_odd.cats[0]
	var odd_m2: CatData = lvl_odd.cats[1]
	_check(
		KindRulesScript.pair_ok(lvl_even, mir_a, Rect2i(0, 0, 2, 1), mir_b, Rect2i(4, 0, 2, 1))
		and not KindRulesScript.pair_ok(lvl_even, mir_a, Rect2i(0, 0, 2, 1), mir_b, Rect2i(4, 1, 2, 1))
		and not KindRulesScript.pair_ok(lvl_even, mir_a, Rect2i(0, 0, 2, 1), mir_b, Rect2i(3, 0, 2, 1))
		and KindRulesScript.pair_ok(lvl_odd, odd_m1, Rect2i(0, 0, 2, 1), odd_m2, Rect2i(3, 0, 2, 1))
		and not KindRulesScript.pair_ok(lvl_odd, odd_m1, Rect2i(0, 0, 2, 1), odd_m2, Rect2i(2, 0, 2, 1)),
		"KindRules.pair_ok for MIRROR checks exact horizontal reflection on even and odd widths"
	)

	# pair_ok for KITTEN / MOTHER (edge-touching only; corner-only, apart, overlap -> false)
	_check(
		KindRulesScript.pair_ok(lvl_even, kitten, Rect2i(0, 3, 2, 1), mother, Rect2i(2, 3, 2, 1))
		and KindRulesScript.pair_ok(lvl_even, mother, Rect2i(2, 3, 2, 1), kitten, Rect2i(0, 3, 2, 1))
		and not KindRulesScript.pair_ok(lvl_even, kitten, Rect2i(0, 2, 2, 1), mother, Rect2i(2, 3, 2, 1))
		and not KindRulesScript.pair_ok(lvl_even, mother, Rect2i(2, 3, 2, 1), kitten, Rect2i(0, 2, 2, 1))
		and not KindRulesScript.pair_ok(lvl_even, kitten, Rect2i(0, 3, 2, 1), mother, Rect2i(3, 3, 2, 1))
		and not KindRulesScript.pair_ok(lvl_even, kitten, Rect2i(0, 3, 2, 1), mother, Rect2i(1, 3, 2, 1)),
		"KindRules.pair_ok for KITTEN and MOTHER requires edge contact (rejects corner, apart, overlap)"
	)

	# pair_ok for non-paired kind returns true
	_check(
		KindRulesScript.pair_ok(lvl_even, normal, Rect2i(0, 0, 1, 1), null, Rect2i()),
		"KindRules.pair_ok returns true for non-paired kinds"
	)


func _test_kind_rules_neighbours() -> void:
	var grumpy: CatData = _make_cat(0, 0, 3, "grumpy")
	var social: CatData = _make_cat(0, 0, 3, "social")
	var normal: CatData = _make_cat(0, 0, 3, "normal")

	# GRUMPY prunes early (complete=false) AND when complete (complete=true)
	_check(
		KindRulesScript.neighbours_ok(grumpy, 0, false)
		and KindRulesScript.neighbours_ok(grumpy, 2, false)
		and not KindRulesScript.neighbours_ok(grumpy, 3, false)
		and not KindRulesScript.neighbours_ok(grumpy, 4, false),
		"KindRules.neighbours_ok for GRUMPY prunes early when complete=false (<= 2 ok, >= 3 false)"
	)
	_check(
		KindRulesScript.neighbours_ok(grumpy, 0, true)
		and KindRulesScript.neighbours_ok(grumpy, 2, true)
		and not KindRulesScript.neighbours_ok(grumpy, 3, true),
		"KindRules.neighbours_ok for GRUMPY enforces <= 2 when complete=true"
	)

	# SOCIAL never prunes when incomplete (complete=false), enforces >= 3 when complete=true
	_check(
		KindRulesScript.neighbours_ok(social, 0, false)
		and KindRulesScript.neighbours_ok(social, 1, false)
		and KindRulesScript.neighbours_ok(social, 2, false)
		and KindRulesScript.neighbours_ok(social, 3, false),
		"KindRules.neighbours_ok for SOCIAL returns true while incomplete (complete=false)"
	)
	_check(
		not KindRulesScript.neighbours_ok(social, 0, true)
		and not KindRulesScript.neighbours_ok(social, 2, true)
		and KindRulesScript.neighbours_ok(social, 3, true)
		and KindRulesScript.neighbours_ok(social, 5, true),
		"KindRules.neighbours_ok for SOCIAL requires >= 3 when complete=true"
	)

	# Other kinds always return true
	_check(
		KindRulesScript.neighbours_ok(normal, 0, true)
		and KindRulesScript.neighbours_ok(normal, 6, false)
		and KindRulesScript.neighbours_ok(normal, 6, true),
		"KindRules.neighbours_ok returns true for non-neighbour kinds"
	)


func _test_level_data_fixed_and_validate() -> void:
	# 1) to_dict omits "fixed" when empty and writes "fixed" when non-empty
	var no_fixed: LevelData = LevelData.from_dict({
		"id": "no_fixed",
		"width": 2,
		"height": 2,
		"rows": ["..", ".."],
		"cats": [{"x": 0, "y": 0, "n": 4}],
	})
	_check(not no_fixed.to_dict().has("fixed"), "LevelData.to_dict omits 'fixed' key when fixed is empty")

	var with_fixed_dict: Dictionary = {
		"id": "with_fixed",
		"width": 2,
		"height": 2,
		"rows": ["..", ".."],
		"cats": [
			{"x": 0, "y": 0, "n": 2, "kind": "sleepy"},
			{"x": 1, "y": 1, "n": 2, "kind": "normal"},
		],
		"fixed": [{"x": 0, "y": 0, "w": 2, "h": 1}],
		"solution": [
			{"x": 0, "y": 0, "w": 2, "h": 1},
			{"x": 0, "y": 1, "w": 2, "h": 1},
		],
	}
	var with_fixed: LevelData = LevelData.from_dict(with_fixed_dict)
	var out_dict: Dictionary = with_fixed.to_dict()
	var rt_fixed: LevelData = LevelData.from_json_string(JSON.stringify(out_dict))
	_check(
		with_fixed.validate().is_empty()
		and out_dict.has("fixed")
		and rt_fixed != null
		and rt_fixed.fixed == [Rect2i(0, 0, 2, 1)]
		and rt_fixed.validate().is_empty(),
		"LevelData.fixed parses, validates, serializes only when non-empty, and round-trips through JSON"
	)

	# 2) Fixed rect validation errors
	# 2a) Fixed rect covers non-playable cell (obstacle)
	var bad_fix_obs: LevelData = LevelData.from_dict({
		"id": "fix_obs",
		"width": 3,
		"height": 2,
		"rows": [".#.", "..."],
		"cats": [
			{"x": 0, "y": 0, "n": 2, "kind": "sleepy"},
			{"x": 0, "y": 1, "n": 3, "kind": "normal"},
		],
		"fixed": [{"x": 0, "y": 0, "w": 2, "h": 1}],
	})
	_check(not bad_fix_obs.validate().is_empty(), "validate() catches fixed rect covering obstacle cell")

	# 2b) Fixed rect non-positive size
	var bad_fix_zero: LevelData = LevelData.from_dict({
		"id": "fix_zero",
		"width": 2,
		"height": 2,
		"rows": ["..", ".."],
		"cats": [
			{"x": 0, "y": 0, "n": 2, "kind": "sleepy"},
			{"x": 1, "y": 1, "n": 2, "kind": "normal"},
		],
		"fixed": [{"x": 0, "y": 0, "w": 0, "h": 1}],
	})
	_check(not bad_fix_zero.validate().is_empty(), "validate() catches fixed rect with non-positive size")

	# 2c) Overlapping fixed rects
	var bad_fix_overlap: LevelData = LevelData.from_dict({
		"id": "fix_overlap",
		"width": 3,
		"height": 2,
		"rows": ["...", "..."],
		"cats": [
			{"x": 0, "y": 0, "n": 2, "kind": "sleepy"},
			{"x": 2, "y": 0, "n": 2, "kind": "sleepy"},
			{"x": 0, "y": 1, "n": 2, "kind": "normal"},
		],
		"fixed": [
			{"x": 0, "y": 0, "w": 2, "h": 1},
			{"x": 1, "y": 0, "w": 2, "h": 1},
		],
	})
	_check(not bad_fix_overlap.validate().is_empty(), "validate() catches overlapping fixed rects")

	# 2d) Fixed rect containing 0 cats
	var bad_fix_empty: LevelData = LevelData.from_dict({
		"id": "fix_empty",
		"width": 2,
		"height": 2,
		"rows": ["..", ".."],
		"cats": [{"x": 0, "y": 1, "n": 4, "kind": "normal"}],
		"fixed": [{"x": 0, "y": 0, "w": 2, "h": 1}],
	})
	_check(not bad_fix_empty.validate().is_empty(), "validate() catches fixed rect containing 0 cats")

	# 2e) Fixed rect containing 2 cats
	var bad_fix_two: LevelData = LevelData.from_dict({
		"id": "fix_two",
		"width": 2,
		"height": 2,
		"rows": ["..", ".."],
		"cats": [
			{"x": 0, "y": 0, "n": 1, "kind": "sleepy"},
			{"x": 1, "y": 0, "n": 1, "kind": "sleepy"},
			{"x": 0, "y": 1, "n": 2, "kind": "normal"},
		],
		"fixed": [{"x": 0, "y": 0, "w": 2, "h": 1}],
	})
	_check(not bad_fix_two.validate().is_empty(), "validate() catches fixed rect containing 2 cats")

	# 2f) Fixed rect containing a non-SLEEPY cat
	var bad_fix_kind: LevelData = LevelData.from_dict({
		"id": "fix_kind",
		"width": 2,
		"height": 2,
		"rows": ["..", ".."],
		"cats": [
			{"x": 0, "y": 0, "n": 2, "kind": "normal"},
			{"x": 1, "y": 1, "n": 2, "kind": "normal"},
		],
		"fixed": [{"x": 0, "y": 0, "w": 2, "h": 1}],
	})
	_check(not bad_fix_kind.validate().is_empty(), "validate() catches fixed rect containing non-SLEEPY cat")

	# 2g) SLEEPY cat not inside any fixed rect
	var bad_sleepy_orphan: LevelData = LevelData.from_dict({
		"id": "sleepy_orphan",
		"width": 2,
		"height": 2,
		"rows": ["..", ".."],
		"cats": [
			{"x": 0, "y": 0, "n": 2, "kind": "sleepy"},
			{"x": 1, "y": 1, "n": 2, "kind": "normal"},
		],
	})
	_check(not bad_sleepy_orphan.validate().is_empty(), "validate() catches SLEEPY cat without a fixed rect")

	# 3) Group validation errors (TWIN, MIRROR, KITTEN/MOTHER)
	var bad_twin_one: LevelData = LevelData.from_dict({
		"id": "twin_one",
		"width": 2,
		"height": 2,
		"rows": ["..", ".."],
		"cats": [
			{"x": 0, "y": 0, "n": 2, "kind": "twin", "group": 1},
			{"x": 1, "y": 1, "n": 2, "kind": "normal"},
		],
	})
	_check(not bad_twin_one.validate().is_empty(), "validate() catches TWIN group with only 1 cat")

	var bad_twin_three: LevelData = LevelData.from_dict({
		"id": "twin_three",
		"width": 3,
		"height": 2,
		"rows": ["...", "..."],
		"cats": [
			{"x": 0, "y": 0, "n": 2, "kind": "twin", "group": 1},
			{"x": 1, "y": 0, "n": 2, "kind": "twin", "group": 1},
			{"x": 2, "y": 0, "n": 2, "kind": "twin", "group": 1},
		],
	})
	_check(not bad_twin_three.validate().is_empty(), "validate() catches TWIN group with 3 cats")

	var bad_twin_g0: LevelData = LevelData.from_dict({
		"id": "twin_g0",
		"width": 2,
		"height": 2,
		"rows": ["..", ".."],
		"cats": [
			{"x": 0, "y": 0, "n": 2, "kind": "twin", "group": 0},
			{"x": 1, "y": 1, "n": 2, "kind": "twin", "group": 0},
		],
	})
	_check(not bad_twin_g0.validate().is_empty(), "validate() catches TWIN cats with group == 0")

	var bad_mirror_one: LevelData = LevelData.from_dict({
		"id": "mirror_one",
		"width": 2,
		"height": 2,
		"rows": ["..", ".."],
		"cats": [
			{"x": 0, "y": 0, "n": 2, "kind": "mirror", "group": 1},
			{"x": 1, "y": 1, "n": 2, "kind": "normal"},
		],
	})
	_check(not bad_mirror_one.validate().is_empty(), "validate() catches MIRROR group with only 1 cat")

	var bad_mirror_three: LevelData = LevelData.from_dict({
		"id": "mirror_three",
		"width": 3,
		"height": 2,
		"rows": ["...", "..."],
		"cats": [
			{"x": 0, "y": 0, "n": 2, "kind": "mirror", "group": 1},
			{"x": 1, "y": 0, "n": 2, "kind": "mirror", "group": 1},
			{"x": 2, "y": 0, "n": 2, "kind": "mirror", "group": 1},
		],
	})
	_check(not bad_mirror_three.validate().is_empty(), "validate() catches MIRROR group with 3 cats")

	var bad_kitten_no_mom: LevelData = LevelData.from_dict({
		"id": "kitten_only",
		"width": 2,
		"height": 2,
		"rows": ["..", ".."],
		"cats": [
			{"x": 0, "y": 0, "n": 2, "kind": "kitten", "group": 1},
			{"x": 1, "y": 1, "n": 2, "kind": "normal"},
		],
	})
	_check(not bad_kitten_no_mom.validate().is_empty(), "validate() catches KITTEN group missing MOTHER")

	var bad_mom_no_kitten: LevelData = LevelData.from_dict({
		"id": "mom_only",
		"width": 2,
		"height": 2,
		"rows": ["..", ".."],
		"cats": [
			{"x": 0, "y": 0, "n": 2, "kind": "mother", "group": 1},
			{"x": 1, "y": 1, "n": 2, "kind": "normal"},
		],
	})
	_check(not bad_mom_no_kitten.validate().is_empty(), "validate() catches MOTHER group missing KITTEN")

	var bad_km_extra: LevelData = LevelData.from_dict({
		"id": "two_kittens",
		"width": 3,
		"height": 2,
		"rows": ["...", "..."],
		"cats": [
			{"x": 0, "y": 0, "n": 2, "kind": "kitten", "group": 1},
			{"x": 1, "y": 0, "n": 2, "kind": "kitten", "group": 1},
			{"x": 2, "y": 0, "n": 2, "kind": "mother", "group": 1},
		],
	})
	_check(not bad_km_extra.validate().is_empty(), "validate() catches KITTEN group with 2 kittens and 1 mother")

	# 4) BOX and LONG number validation
	var bad_box_n: LevelData = LevelData.from_dict({
		"id": "bad_box_n",
		"width": 3,
		"height": 2,
		"rows": ["...", "..."],
		"cats": [{"x": 0, "y": 0, "n": 6, "kind": "box"}],
	})
	_check(not bad_box_n.validate().is_empty(), "validate() catches BOX cat with n=6 not in {1,4,9,16,25}")

	var bad_box_36: LevelData = LevelData.from_dict({
		"id": "bad_box_36",
		"width": 6,
		"height": 6,
		"rows": ["......", "......", "......", "......", "......", "......"],
		"cats": [{"x": 0, "y": 0, "n": 36, "kind": "box"}],
	})
	_check(not bad_box_36.validate().is_empty(), "validate() catches BOX cat with n=36 outside {1,4,9,16,25}")

	var bad_long_n1: LevelData = LevelData.from_dict({
		"id": "bad_long_1",
		"width": 2,
		"height": 1,
		"rows": [".."],
		"cats": [
			{"x": 0, "y": 0, "n": 1, "kind": "long"},
			{"x": 1, "y": 0, "n": 1, "kind": "normal"},
		],
	})
	_check(not bad_long_n1.validate().is_empty(), "validate() catches LONG cat with n=1 (< 2)")

	# 5) Stored solution rule validation errors
	# 5a) Solution missing fixed rect
	var bad_sol_fixed: LevelData = LevelData.from_dict({
		"id": "sol_missing_fixed",
		"width": 2,
		"height": 2,
		"rows": ["..", ".."],
		"cats": [
			{"x": 0, "y": 0, "n": 2, "kind": "sleepy"},
			{"x": 1, "y": 1, "n": 2, "kind": "normal"},
		],
		"fixed": [{"x": 0, "y": 0, "w": 2, "h": 1}],
		"solution": [
			{"x": 0, "y": 0, "w": 1, "h": 2},
			{"x": 1, "y": 0, "w": 1, "h": 2},
		],
	})
	_check(not bad_sol_fixed.validate().is_empty(), "validate() catches stored solution missing a fixed rect")

	# 5b) Solution violates BOX shape (4x1)
	var bad_sol_box: LevelData = LevelData.from_dict({
		"id": "sol_box",
		"width": 4,
		"height": 1,
		"rows": ["...."],
		"cats": [{"x": 0, "y": 0, "n": 4, "kind": "box"}],
		"solution": [{"x": 0, "y": 0, "w": 4, "h": 1}],
	})
	_check(not bad_sol_box.validate().is_empty(), "validate() catches stored solution breaking BOX square rule")

	# 5c) Solution violates LONG shape (2x2)
	var bad_sol_long: LevelData = LevelData.from_dict({
		"id": "sol_long",
		"width": 2,
		"height": 2,
		"rows": ["..", ".."],
		"cats": [{"x": 0, "y": 0, "n": 4, "kind": "long"}],
		"solution": [{"x": 0, "y": 0, "w": 2, "h": 2}],
	})
	_check(not bad_sol_long.validate().is_empty(), "validate() catches stored solution breaking LONG line rule")

	# 5d) Solution violates WINDOW rule (interior rect)
	var bad_sol_win: LevelData = LevelData.from_dict({
		"id": "sol_window",
		"width": 3,
		"height": 3,
		"rows": ["...", "...", "..."],
		"cats": [
			{"x": 1, "y": 1, "n": 1, "kind": "window"},
			{"x": 0, "y": 0, "n": 3, "kind": "normal"},
			{"x": 0, "y": 1, "n": 1, "kind": "normal"},
			{"x": 2, "y": 1, "n": 1, "kind": "normal"},
			{"x": 0, "y": 2, "n": 3, "kind": "normal"},
		],
		"solution": [
			{"x": 1, "y": 1, "w": 1, "h": 1},
			{"x": 0, "y": 0, "w": 3, "h": 1},
			{"x": 0, "y": 1, "w": 1, "h": 1},
			{"x": 2, "y": 1, "w": 1, "h": 1},
			{"x": 0, "y": 2, "w": 3, "h": 1},
		],
	})
	_check(not bad_sol_win.validate().is_empty(), "validate() catches stored solution breaking WINDOW rule")

	# 5e) Solution violates TWIN rule (rotated 2x1 vs 1x2)
	var bad_sol_twin: LevelData = LevelData.from_dict({
		"id": "sol_twin",
		"width": 3,
		"height": 2,
		"rows": ["...", "..."],
		"cats": [
			{"x": 0, "y": 0, "n": 2, "kind": "twin", "group": 1},
			{"x": 2, "y": 0, "n": 2, "kind": "twin", "group": 1},
			{"x": 0, "y": 1, "n": 2, "kind": "normal"},
		],
		"solution": [
			{"x": 0, "y": 0, "w": 2, "h": 1},
			{"x": 2, "y": 0, "w": 1, "h": 2},
			{"x": 0, "y": 1, "w": 2, "h": 1},
		],
	})
	_check(not bad_sol_twin.validate().is_empty(), "validate() catches stored solution breaking TWIN size equality")

	# 5f) Solution violates MIRROR rule
	var bad_sol_mirror: LevelData = LevelData.from_dict({
		"id": "sol_mirror",
		"width": 4,
		"height": 2,
		"rows": ["....", "...."],
		"cats": [
			{"x": 0, "y": 0, "n": 2, "kind": "mirror", "group": 1},
			{"x": 2, "y": 1, "n": 2, "kind": "mirror", "group": 1},
			{"x": 2, "y": 0, "n": 2, "kind": "normal"},
			{"x": 0, "y": 1, "n": 2, "kind": "normal"},
		],
		"solution": [
			{"x": 0, "y": 0, "w": 2, "h": 1},
			{"x": 2, "y": 1, "w": 2, "h": 1},
			{"x": 2, "y": 0, "w": 2, "h": 1},
			{"x": 0, "y": 1, "w": 2, "h": 1},
		],
	})
	_check(not bad_sol_mirror.validate().is_empty(), "validate() catches stored solution breaking MIRROR reflection")

	# 5g) Solution violates KITTEN/MOTHER edge contact
	var bad_sol_km: LevelData = LevelData.from_dict({
		"id": "sol_km",
		"width": 3,
		"height": 2,
		"rows": ["...", "..."],
		"cats": [
			{"x": 0, "y": 0, "n": 2, "kind": "kitten", "group": 1},
			{"x": 1, "y": 0, "n": 2, "kind": "normal"},
			{"x": 2, "y": 0, "n": 2, "kind": "mother", "group": 1},
		],
		"solution": [
			{"x": 0, "y": 0, "w": 1, "h": 2},
			{"x": 1, "y": 0, "w": 1, "h": 2},
			{"x": 2, "y": 0, "w": 1, "h": 2},
		],
	})
	_check(not bad_sol_km.validate().is_empty(), "validate() catches stored solution breaking KITTEN/MOTHER edge contact")

	# 5h) Solution violates GRUMPY (3 neighbours > 2)
	var bad_sol_grumpy: LevelData = LevelData.from_dict({
		"id": "sol_grumpy",
		"width": 3,
		"height": 2,
		"rows": ["...", "..."],
		"cats": [
			{"x": 0, "y": 0, "n": 3, "kind": "grumpy"},
			{"x": 0, "y": 1, "n": 1, "kind": "normal"},
			{"x": 1, "y": 1, "n": 1, "kind": "normal"},
			{"x": 2, "y": 1, "n": 1, "kind": "normal"},
		],
		"solution": [
			{"x": 0, "y": 0, "w": 3, "h": 1},
			{"x": 0, "y": 1, "w": 1, "h": 1},
			{"x": 1, "y": 1, "w": 1, "h": 1},
			{"x": 2, "y": 1, "w": 1, "h": 1},
		],
	})
	_check(not bad_sol_grumpy.validate().is_empty(), "validate() catches stored solution breaking GRUMPY <= 2 neighbours")

	# 5i) Solution violates SOCIAL (2 neighbours < 3)
	var bad_sol_social: LevelData = LevelData.from_dict({
		"id": "sol_social",
		"width": 3,
		"height": 2,
		"rows": ["...", "..."],
		"cats": [
			{"x": 0, "y": 0, "n": 3, "kind": "social"},
			{"x": 0, "y": 1, "n": 2, "kind": "normal"},
			{"x": 2, "y": 1, "n": 1, "kind": "normal"},
		],
		"solution": [
			{"x": 0, "y": 0, "w": 3, "h": 1},
			{"x": 0, "y": 1, "w": 2, "h": 1},
			{"x": 2, "y": 1, "w": 1, "h": 1},
		],
	})
	_check(not bad_sol_social.validate().is_empty(), "validate() catches stored solution breaking SOCIAL >= 3 neighbours")


func _test_board_state_fixed_blankets() -> void:
	var lvl: LevelData = LevelData.from_dict({
		"id": "fixed_board_test",
		"width": 4,
		"height": 3,
		"rows": [
			"....",
			"....",
			"....",
		],
		"cats": [
			{"x": 0, "y": 0, "n": 2, "kind": "sleepy"},
			{"x": 2, "y": 0, "n": 2, "kind": "sleepy"},
			{"x": 0, "y": 1, "n": 4, "kind": "normal"},
			{"x": 2, "y": 1, "n": 4, "kind": "normal"},
		],
		"fixed": [
			{"x": 0, "y": 0, "w": 2, "h": 1},
			{"x": 2, "y": 0, "w": 2, "h": 1},
		],
	})
	_check(lvl.validate().is_empty(), "Fixed-blanket test level validates cleanly")

	var state: BoardState = BoardState.new(lvl)
	var emits: Array[int] = [0]
	state.changed.connect(func() -> void: emits[0] += 1)

	var fb0: Blanket = state.blanket_at(Vector2i(0, 0))
	var fb1: Blanket = state.blanket_at(Vector2i(2, 0))
	_check(
		state.blankets.size() == 2
		and fb0 != null and fb0.fixed and fb0.rect == Rect2i(0, 0, 2, 1)
		and fb1 != null and fb1.fixed and fb1.rect == Rect2i(2, 0, 2, 1),
		"BoardState._init creates fixed blankets from level.fixed"
	)
	_check(
		fb0 != null and fb1 != null
		and fb0.color_index >= 0 and fb0.color_index < BoardState.COLOR_COUNT
		and fb1.color_index >= 0 and fb1.color_index < BoardState.COLOR_COUNT
		and fb0.color_index != fb1.color_index,
		"Adjacent fixed blankets from level.fixed receive neighbour-distinct colors"
	)

	# Cannot overlap fixed blankets
	_check(
		not state.can_place(Rect2i(0, 0, 1, 1))
		and not state.can_place(Rect2i(1, 0, 2, 2))
		and not state.can_place(Rect2i(2, 0, 2, 1)),
		"BoardState.can_place rejects rects overlapping fixed blankets"
	)
	var overlap_rem: Array[Blanket] = state.place(Rect2i(1, 0, 2, 2))
	_check(
		overlap_rem.is_empty() and state.blankets.size() == 2 and emits[0] == 0,
		"BoardState.place on fixed overlap is a no-op without signal"
	)

	# Cannot remove fixed blankets
	state.remove(fb0)
	_check(
		state.blankets.size() == 2 and state.blanket_at(Vector2i(0, 0)) == fb0 and emits[0] == 0,
		"BoardState.remove does not remove fixed blankets"
	)

	# Placing adjacent non-fixed blankets picks neighbour-distinct colors
	state.place(Rect2i(0, 1, 2, 2))
	state.place(Rect2i(2, 1, 2, 2))
	var pb0: Blanket = state.blanket_at(Vector2i(0, 1))
	var pb1: Blanket = state.blanket_at(Vector2i(2, 1))
	_check(
		pb0 != null and pb1 != null
		and pb0.color_index != fb0.color_index
		and pb1.color_index != fb1.color_index
		and pb1.color_index != pb0.color_index,
		"Placed blankets adjacent to fixed blankets get neighbour-distinct colors"
	)

	# clear() removes non-fixed only and keeps fixed blankets
	state.clear()
	_check(
		state.blankets.size() == 2
		and state.blanket_at(Vector2i(0, 0)) == fb0
		and state.blanket_at(Vector2i(2, 0)) == fb1
		and state.blanket_at(Vector2i(0, 1)) == null,
		"BoardState.clear keeps fixed blankets and removes non-fixed blankets"
	)

	# load_dict preserves fixed blankets on empty dict, partial dict, round-trip, and overlapping save
	state.place(Rect2i(0, 1, 2, 2))
	var saved_json: String = JSON.stringify(state.to_dict())
	var parsed: Variant = JSON.parse_string(saved_json)
	var dst: BoardState = BoardState.new(lvl)
	dst.load_dict(parsed as Dictionary)
	_check(
		dst.blankets.size() == 3
		and dst.blanket_at(Vector2i(0, 0)) != null and dst.blanket_at(Vector2i(0, 0)).fixed
		and dst.blanket_at(Vector2i(2, 0)) != null and dst.blanket_at(Vector2i(2, 0)).fixed
		and dst.blanket_at(Vector2i(0, 1)) != null and not dst.blanket_at(Vector2i(0, 1)).fixed,
		"BoardState to_dict/load_dict round trip preserves fixed and non-fixed blankets without duplicates"
	)

	dst.load_dict({"blankets": []})
	_check(
		dst.blankets.size() == 2
		and dst.blanket_at(Vector2i(0, 0)) != null and dst.blanket_at(Vector2i(0, 0)).fixed
		and dst.blanket_at(Vector2i(2, 0)) != null and dst.blanket_at(Vector2i(2, 0)).fixed,
		"BoardState.load_dict with empty blankets array still keeps level.fixed blankets"
	)

	dst.load_dict({
		"blankets": [
			{"x": 0, "y": 0, "w": 3, "h": 2, "c": 4}, # overlaps fixed -> ignored
			{"x": 2, "y": 1, "w": 2, "h": 2, "c": 5}, # valid -> loaded
		],
	})
	_check(
		dst.blankets.size() == 3
		and dst.blanket_at(Vector2i(0, 0)) != null and dst.blanket_at(Vector2i(0, 0)).fixed
		and dst.blanket_at(Vector2i(2, 1)) != null and dst.blanket_at(Vector2i(2, 1)).rect == Rect2i(2, 1, 2, 2),
		"BoardState.load_dict ignores saved entries overlapping fixed blankets"
	)


func _test_rule_checker_verdicts_and_moods() -> void:
	# Enum distinctness
	_check(
		RuleCheckerScript.Verdict.RULE_BROKEN != RuleCheckerScript.Verdict.WRONG_SHAPE
		and RuleCheckerScript.Verdict.RULE_BROKEN != RuleCheckerScript.Verdict.WRONG_AREA
		and RuleCheckerScript.CatMood.WRONG_SHAPE != RuleCheckerScript.CatMood.RULE_BROKEN
		and RuleCheckerScript.CatMood.WRONG_SHAPE != RuleCheckerScript.CatMood.RESTLESS
		and RuleCheckerScript.CatMood.RULE_BROKEN != RuleCheckerScript.CatMood.WAITING,
		"RuleChecker Day 5 Verdict.RULE_BROKEN and CatMood.WRONG_SHAPE/RULE_BROKEN are distinct"
	)

	# 1) BOX and LONG WRONG_SHAPE vs WRONG_AREA priority
	var shape_lvl: LevelData = LevelData.from_dict({
		"id": "rc_shapes",
		"width": 5,
		"height": 4,
		"rows": [".....", ".....", ".....", "....."],
		"cats": [
			{"x": 0, "y": 0, "n": 4, "kind": "box"},
			{"x": 0, "y": 2, "n": 4, "kind": "long"},
			{"x": 4, "y": 3, "n": 12, "kind": "normal"},
		],
	})
	var s_shape: BoardState = BoardState.new(shape_lvl)
	var cat_box: CatData = shape_lvl.cats[0]
	var cat_long: CatData = shape_lvl.cats[1]

	# BOX wrong area (2 != 4) -> WRONG_AREA + badge "2/4"
	s_shape.place(Rect2i(0, 0, 2, 1))
	_check(
		RuleCheckerScript.blanket_verdict(s_shape, s_shape.blanket_at(cat_box.pos)) == RuleCheckerScript.Verdict.WRONG_AREA
		and RuleCheckerScript.cat_mood(s_shape, cat_box) == RuleCheckerScript.CatMood.WRONG_AREA
		and RuleCheckerScript.cat_badge_text(s_shape, cat_box) == "2/4",
		"RuleChecker BOX wrong area returns WRONG_AREA and '2/4' badge"
	)

	# BOX area right (4), non-square (4x1) -> WRONG_SHAPE + empty badge
	s_shape.place(Rect2i(0, 0, 4, 1))
	_check(
		RuleCheckerScript.blanket_verdict(s_shape, s_shape.blanket_at(cat_box.pos)) == RuleCheckerScript.Verdict.WRONG_SHAPE
		and RuleCheckerScript.cat_mood(s_shape, cat_box) == RuleCheckerScript.CatMood.WRONG_SHAPE
		and RuleCheckerScript.cat_badge_text(s_shape, cat_box) == "",
		"RuleChecker BOX 4x1 returns WRONG_SHAPE, CatMood.WRONG_SHAPE, and empty badge"
	)

	# BOX 2x2 -> OK / SLEEPING
	s_shape.place(Rect2i(0, 0, 2, 2))
	_check(
		RuleCheckerScript.blanket_verdict(s_shape, s_shape.blanket_at(cat_box.pos)) == RuleCheckerScript.Verdict.OK
		and RuleCheckerScript.cat_mood(s_shape, cat_box) == RuleCheckerScript.CatMood.SLEEPING,
		"RuleChecker BOX 2x2 returns OK and SLEEPING"
	)

	# LONG 2x2 (area 4, not a line) -> WRONG_SHAPE + empty badge
	s_shape.place(Rect2i(0, 2, 2, 2))
	_check(
		RuleCheckerScript.blanket_verdict(s_shape, s_shape.blanket_at(cat_long.pos)) == RuleCheckerScript.Verdict.WRONG_SHAPE
		and RuleCheckerScript.cat_mood(s_shape, cat_long) == RuleCheckerScript.CatMood.WRONG_SHAPE
		and RuleCheckerScript.cat_badge_text(s_shape, cat_long) == "",
		"RuleChecker LONG 2x2 returns WRONG_SHAPE, CatMood.WRONG_SHAPE, and empty badge"
	)

	# LONG 4x1 -> OK / SLEEPING
	s_shape.place(Rect2i(0, 2, 4, 1))
	_check(
		RuleCheckerScript.blanket_verdict(s_shape, s_shape.blanket_at(cat_long.pos)) == RuleCheckerScript.Verdict.OK
		and RuleCheckerScript.cat_mood(s_shape, cat_long) == RuleCheckerScript.CatMood.SLEEPING,
		"RuleChecker LONG 4x1 returns OK and SLEEPING"
	)

	# 2) WINDOW RULE_BROKEN vs OK (border and void)
	var win_lvl: LevelData = LevelData.from_dict({
		"id": "rc_window",
		"width": 4,
		"height": 4,
		"rows": ["....", "....", "....", "...."],
		"cats": [
			{"x": 1, "y": 1, "n": 2, "kind": "window"},
			{"x": 3, "y": 3, "n": 14, "kind": "normal"},
		],
	})
	var s_win: BoardState = BoardState.new(win_lvl)
	var cat_win: CatData = win_lvl.cats[0]

	s_win.place(Rect2i(1, 1, 2, 1)) # strictly interior on 4x4
	_check(
		RuleCheckerScript.blanket_verdict(s_win, s_win.blanket_at(cat_win.pos)) == RuleCheckerScript.Verdict.RULE_BROKEN
		and RuleCheckerScript.cat_mood(s_win, cat_win) == RuleCheckerScript.CatMood.RULE_BROKEN
		and RuleCheckerScript.cat_badge_text(s_win, cat_win) == "",
		"RuleChecker interior WINDOW blanket returns RULE_BROKEN and empty badge"
	)
	s_win.place(Rect2i(0, 1, 2, 1)) # touches left border
	_check(
		RuleCheckerScript.blanket_verdict(s_win, s_win.blanket_at(cat_win.pos)) == RuleCheckerScript.Verdict.OK
		and RuleCheckerScript.cat_mood(s_win, cat_win) == RuleCheckerScript.CatMood.SLEEPING,
		"RuleChecker border-touching WINDOW blanket returns OK and SLEEPING"
	)

	# 3) TWIN RULE_BROKEN (partner absent, partner multi-cat, rotated size) vs OK
	var twin_lvl: LevelData = LevelData.from_dict({
		"id": "rc_twin",
		"width": 5,
		"height": 3,
		"rows": [".....", ".....", "....."],
		"cats": [
			{"x": 0, "y": 0, "n": 2, "kind": "twin", "group": 1},
			{"x": 3, "y": 0, "n": 2, "kind": "twin", "group": 1},
			{"x": 4, "y": 0, "n": 11, "kind": "normal"},
		],
	})
	var s_twin: BoardState = BoardState.new(twin_lvl)
	var t1: CatData = twin_lvl.cats[0]
	var t2: CatData = twin_lvl.cats[1]

	s_twin.place(Rect2i(0, 0, 2, 1))
	_check(
		RuleCheckerScript.blanket_verdict(s_twin, s_twin.blanket_at(t1.pos)) == RuleCheckerScript.Verdict.RULE_BROKEN
		and RuleCheckerScript.cat_mood(s_twin, t1) == RuleCheckerScript.CatMood.RULE_BROKEN,
		"RuleChecker TWIN with uncovered partner gets RULE_BROKEN (stays awake)"
	)

	s_twin.place(Rect2i(3, 0, 2, 1)) # covers t2 AND normal at (4,0) -> MULTI_CAT
	_check(
		RuleCheckerScript.blanket_verdict(s_twin, s_twin.blanket_at(t1.pos)) == RuleCheckerScript.Verdict.RULE_BROKEN
		and RuleCheckerScript.blanket_verdict(s_twin, s_twin.blanket_at(t2.pos)) == RuleCheckerScript.Verdict.MULTI_CAT,
		"RuleChecker TWIN with partner in MULTI_CAT blanket still gets RULE_BROKEN"
	)

	s_twin.place(Rect2i(3, 0, 1, 2)) # rotated 1x2 vs 2x1
	_check(
		RuleCheckerScript.blanket_verdict(s_twin, s_twin.blanket_at(t1.pos)) == RuleCheckerScript.Verdict.RULE_BROKEN
		and RuleCheckerScript.blanket_verdict(s_twin, s_twin.blanket_at(t2.pos)) == RuleCheckerScript.Verdict.RULE_BROKEN,
		"RuleChecker TWIN pair with rotated dimensions (2x1 vs 1x2) both get RULE_BROKEN"
	)

	s_twin.place(Rect2i(0, 0, 1, 2)) # now both 1x2
	_check(
		RuleCheckerScript.blanket_verdict(s_twin, s_twin.blanket_at(t1.pos)) == RuleCheckerScript.Verdict.OK
		and RuleCheckerScript.blanket_verdict(s_twin, s_twin.blanket_at(t2.pos)) == RuleCheckerScript.Verdict.OK
		and RuleCheckerScript.cat_mood(s_twin, t1) == RuleCheckerScript.CatMood.SLEEPING
		and RuleCheckerScript.cat_mood(s_twin, t2) == RuleCheckerScript.CatMood.SLEEPING,
		"RuleChecker TWIN pair with matching 1x2 dimensions both get OK and SLEEPING"
	)

	# 4) MIRROR on odd width (5): uncovered partner, wrong mirror pos, exact mirror pos
	var mir_lvl: LevelData = LevelData.from_dict({
		"id": "rc_mirror",
		"width": 5,
		"height": 2,
		"rows": [".....", "....."],
		"cats": [
			{"x": 0, "y": 0, "n": 2, "kind": "mirror", "group": 1},
			{"x": 4, "y": 0, "n": 2, "kind": "mirror", "group": 1},
			{"x": 2, "y": 1, "n": 6, "kind": "normal"},
		],
	})
	var s_mir: BoardState = BoardState.new(mir_lvl)
	var m1: CatData = mir_lvl.cats[0]
	var m2: CatData = mir_lvl.cats[1]

	s_mir.place(Rect2i(0, 0, 2, 1))
	_check(
		RuleCheckerScript.cat_mood(s_mir, m1) == RuleCheckerScript.CatMood.RULE_BROKEN,
		"RuleChecker MIRROR with uncovered partner gets RULE_BROKEN"
	)
	s_mir.place(Rect2i(4, 0, 1, 2)) # area 2, not mirror (3,0,2,1)
	_check(
		RuleCheckerScript.cat_mood(s_mir, m1) == RuleCheckerScript.CatMood.RULE_BROKEN
		and RuleCheckerScript.cat_mood(s_mir, m2) == RuleCheckerScript.CatMood.RULE_BROKEN,
		"RuleChecker MIRROR with non-mirrored partner gets RULE_BROKEN"
	)
	s_mir.place(Rect2i(3, 0, 2, 1)) # exact reflection on width 5
	_check(
		RuleCheckerScript.cat_mood(s_mir, m1) == RuleCheckerScript.CatMood.SLEEPING
		and RuleCheckerScript.cat_mood(s_mir, m2) == RuleCheckerScript.CatMood.SLEEPING,
		"RuleChecker MIRROR pair reflected on odd width both sleep"
	)

	# 5) KITTEN + MOTHER: partner absent, corner-only, edge-touching
	var km_lvl: LevelData = LevelData.from_dict({
		"id": "rc_km",
		"width": 4,
		"height": 2,
		"rows": ["....", "...."],
		"cats": [
			{"x": 0, "y": 0, "n": 2, "kind": "kitten", "group": 1},
			{"x": 2, "y": 1, "n": 2, "kind": "mother", "group": 1},
			{"x": 0, "y": 1, "n": 4, "kind": "normal"},
		],
	})
	var s_km: BoardState = BoardState.new(km_lvl)
	var kit: CatData = km_lvl.cats[0]
	var mom: CatData = km_lvl.cats[1]

	s_km.place(Rect2i(0, 0, 2, 1))
	_check(
		RuleCheckerScript.cat_mood(s_km, kit) == RuleCheckerScript.CatMood.RULE_BROKEN,
		"RuleChecker KITTEN with uncovered MOTHER gets RULE_BROKEN"
	)
	s_km.place(Rect2i(2, 1, 2, 1)) # corner-only contact at (2,1)
	_check(
		RuleCheckerScript.cat_mood(s_km, kit) == RuleCheckerScript.CatMood.RULE_BROKEN
		and RuleCheckerScript.cat_mood(s_km, mom) == RuleCheckerScript.CatMood.SLEEPING,
		"RuleChecker corner-only contact: KITTEN RULE_BROKEN, MOTHER sleeps (rule is on the kitten)"
	)
	s_km.place(Rect2i(2, 0, 1, 2)) # shares vertical edge x=2, y in [0,1)
	_check(
		RuleCheckerScript.cat_mood(s_km, kit) == RuleCheckerScript.CatMood.SLEEPING
		and RuleCheckerScript.cat_mood(s_km, mom) == RuleCheckerScript.CatMood.SLEEPING,
		"RuleChecker KITTEN and MOTHER sharing an edge both sleep"
	)

	# 6) GRUMPY (<= 2 ok, 3 -> RULE_BROKEN) and SOCIAL (< 3 -> RULE_BROKEN, >= 3 ok)
	var nb_lvl: LevelData = LevelData.from_dict({
		"id": "rc_neighbours",
		"width": 3,
		"height": 3,
		"rows": ["...", "...", "..."],
		"cats": [
			{"x": 0, "y": 0, "n": 3, "kind": "grumpy"},
			{"x": 0, "y": 1, "n": 1, "kind": "normal"},
			{"x": 1, "y": 1, "n": 1, "kind": "normal"},
			{"x": 2, "y": 1, "n": 1, "kind": "normal"},
			{"x": 0, "y": 2, "n": 3, "kind": "social"},
		],
	})
	var s_nb: BoardState = BoardState.new(nb_lvl)
	var cat_grumpy: CatData = nb_lvl.cats[0]
	var cat_social: CatData = nb_lvl.cats[4]

	s_nb.place(Rect2i(0, 0, 3, 1)) # GRUMPY: 0 neighbours -> OK
	s_nb.place(Rect2i(0, 2, 3, 1)) # SOCIAL: 0 neighbours -> RULE_BROKEN
	_check(
		RuleCheckerScript.cat_mood(s_nb, cat_grumpy) == RuleCheckerScript.CatMood.SLEEPING
		and RuleCheckerScript.cat_mood(s_nb, cat_social) == RuleCheckerScript.CatMood.RULE_BROKEN,
		"RuleChecker with 0 neighbours: GRUMPY sleeps and SOCIAL is RULE_BROKEN"
	)

	s_nb.place(Rect2i(0, 1, 1, 1))
	s_nb.place(Rect2i(1, 1, 1, 1)) # now both touch 2 neighbours
	_check(
		RuleCheckerScript.cat_mood(s_nb, cat_grumpy) == RuleCheckerScript.CatMood.SLEEPING
		and RuleCheckerScript.cat_mood(s_nb, cat_social) == RuleCheckerScript.CatMood.RULE_BROKEN,
		"RuleChecker with 2 neighbours: GRUMPY still sleeps and SOCIAL is still RULE_BROKEN"
	)

	s_nb.place(Rect2i(2, 1, 1, 1)) # now both touch 3 neighbours
	_check(
		RuleCheckerScript.cat_mood(s_nb, cat_grumpy) == RuleCheckerScript.CatMood.RULE_BROKEN
		and RuleCheckerScript.cat_mood(s_nb, cat_social) == RuleCheckerScript.CatMood.SLEEPING
		and not RuleCheckerScript.is_solved(s_nb),
		"RuleChecker with 3 neighbours: GRUMPY becomes RULE_BROKEN, SOCIAL sleeps, and is_solved is false"
	)


func _test_mixed_board_is_solved() -> void:
	# 6x4 board (24 playable cells) mixing 10 cat kinds:
	# Row 0: [M1 M1][L  L ][M2 M2]
	# Row 1: [B  B ][S  S ][W  W ]
	# Row 2: [B  B ][K  K ][Mo Mo]
	# Row 3: [G  G ][My My][Sl Sl] (Sl is fixed)
	var lvl: LevelData = LevelData.from_dict({
		"id": "mixed_kinds_6x4",
		"width": 6,
		"height": 4,
		"tier": 5,
		"rows": [
			"......",
			"......",
			"......",
			"......",
		],
		"cats": [
			{"x": 0, "y": 0, "n": 2, "kind": "mirror", "group": 1},
			{"x": 2, "y": 0, "n": 2, "kind": "long"},
			{"x": 5, "y": 0, "n": 2, "kind": "mirror", "group": 1},
			{"x": 0, "y": 1, "n": 4, "kind": "box"},
			{"x": 2, "y": 1, "n": 2, "kind": "social"},
			{"x": 4, "y": 1, "n": 2, "kind": "window"},
			{"x": 2, "y": 2, "n": 2, "kind": "kitten", "group": 2},
			{"x": 4, "y": 2, "n": 2, "kind": "mother", "group": 2},
			{"x": 0, "y": 3, "n": 2, "kind": "grumpy"},
			{"x": 2, "y": 3, "n": 2, "kind": "mystery"},
			{"x": 5, "y": 3, "n": 2, "kind": "sleepy"},
		],
		"fixed": [
			{"x": 4, "y": 3, "w": 2, "h": 1},
		],
		"solution": [
			{"x": 0, "y": 0, "w": 2, "h": 1},
			{"x": 2, "y": 0, "w": 2, "h": 1},
			{"x": 4, "y": 0, "w": 2, "h": 1},
			{"x": 0, "y": 1, "w": 2, "h": 2},
			{"x": 2, "y": 1, "w": 2, "h": 1},
			{"x": 4, "y": 1, "w": 2, "h": 1},
			{"x": 2, "y": 2, "w": 2, "h": 1},
			{"x": 4, "y": 2, "w": 2, "h": 1},
			{"x": 0, "y": 3, "w": 2, "h": 1},
			{"x": 2, "y": 3, "w": 2, "h": 1},
			{"x": 4, "y": 3, "w": 2, "h": 1},
		],
	})

	var errs: PackedStringArray = lvl.validate()
	_check(errs.is_empty(), "Mixed 10-kind 6x4 level validates cleanly (%s)" % "; ".join(errs))

	var state: BoardState = BoardState.new(lvl)
	var cat_m1: CatData = lvl.cats[0]
	var cat_social: CatData = lvl.cats[4]
	var cat_sleepy: CatData = lvl.cats[10]

	# Starts with SLEEPY already sleeping on its fixed blanket
	_check(
		RuleCheckerScript.cat_mood(state, cat_sleepy) == RuleCheckerScript.CatMood.SLEEPING
		and RuleCheckerScript.sleeping_count(state) == 1
		and not RuleCheckerScript.is_solved(state),
		"Mixed board starts with SLEEPY cat sleeping on its fixed blanket and is_solved == false"
	)

	# Place every solution rect EXCEPT M2 (index 2) and SLEEPY (already fixed)
	for i: int in range(lvl.solution.size()):
		if i == 2 or i == 10:
			continue
		state.place(lvl.solution[i])

	_check(
		RuleCheckerScript.cat_mood(state, cat_m1) == RuleCheckerScript.CatMood.RULE_BROKEN
		and not RuleCheckerScript.is_solved(state),
		"Mixed board stays unsolved with M1 RULE_BROKEN before M2 is placed"
	)

	# Place M2 -> full valid solve
	state.place(lvl.solution[2])
	_check(
		RuleCheckerScript.sleeping_count(state) == 11
		and RuleCheckerScript.is_solved(state),
		"Mixed board reports all 11 cats sleeping and is_solved == true once completed"
	)

	# Removing L and W drops SOCIAL from 4 to 2 neighbours -> RULE_BROKEN
	state.remove(state.blanket_at(Vector2i(2, 0)))
	state.remove(state.blanket_at(Vector2i(4, 1)))
	_check(
		RuleCheckerScript.cat_mood(state, cat_social) == RuleCheckerScript.CatMood.RULE_BROKEN
		and not RuleCheckerScript.is_solved(state),
		"Removing L and W drops SOCIAL to 2 neighbours (RULE_BROKEN) and is_solved == false"
	)

	# Restoring L brings SOCIAL to 3 neighbours (sleeping), restoring W solves again
	state.place(lvl.solution[1])
	_check(
		RuleCheckerScript.cat_mood(state, cat_social) == RuleCheckerScript.CatMood.SLEEPING
		and not RuleCheckerScript.is_solved(state),
		"Restoring L gives SOCIAL 3 neighbours (SLEEPING) while W remains uncovered"
	)
	state.place(lvl.solution[5])
	_check(RuleCheckerScript.is_solved(state), "Restoring W re-solves the mixed 10-kind board")


func _check(condition: bool, label: String) -> void:
	if condition:
		_passed += 1
		print("PASS: %s" % label)
	else:
		_failed += 1
		print("FAIL: %s" % label)


func _finish() -> void:
	print("Kinds tests finished: %d passed, %d failed" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)
