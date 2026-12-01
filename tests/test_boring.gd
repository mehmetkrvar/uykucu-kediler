extends SceneTree

const GenParamsScript = preload("res://scripts/core/gen_params.gd")
const BoringFilterScript = preload("res://scripts/core/boring_filter.gd")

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
	_test_gen_params()
	_test_constants_and_null_safety()
	_test_clean_level()
	_test_each_code_alone()
	_test_tier_rules()
	_test_thin_strips_long_cat_exception()
	_test_small_board_one_cell_and_dominant_rules()
	_test_signature_and_duplicate()
	_report_handmade_and_sample_levels()
	print("Boring filter tests finished: %d passed, %d failed" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


# ---------------------------------------------------------------------------
# GenParams tests
# ---------------------------------------------------------------------------

func _test_gen_params() -> void:
	var defaults: GenParamsScript = GenParamsScript.new()
	_check(
		defaults.seed == 0
		and defaults.width == 6
		and defaults.height == 6
		and defaults.tier == 1
		and defaults.id == ""
		and defaults.obstacles == 0
		and defaults.mask_rows.is_empty()
		and defaults.kinds.is_empty()
		and defaults.min_area == 1
		and defaults.max_area == 9
		and defaults.require_kind_relevance == true
		and defaults.max_attempts == 300,
		"GenParams default field values match Day 6 contract"
	)

	var from_empty: GenParamsScript = GenParamsScript.from_dict({})
	_check(
		from_empty.seed == 0
		and from_empty.width == 6
		and from_empty.height == 6
		and from_empty.tier == 1
		and from_empty.id == ""
		and from_empty.obstacles == 0
		and from_empty.mask_rows.is_empty()
		and from_empty.kinds.is_empty()
		and from_empty.min_area == 1
		and from_empty.max_area == 9
		and from_empty.require_kind_relevance == true
		and from_empty.max_attempts == 300,
		"GenParams.from_dict({}) populates default values"
	)

	var src: GenParamsScript = GenParamsScript.new()
	src.seed = 12345
	src.width = 8
	src.height = 9
	src.tier = 4
	src.id = "gen_custom_12345"
	src.obstacles = 3
	src.mask_rows = PackedStringArray([
		"_......_",
		"........",
		"........",
		"........",
		"........",
		"........",
		"........",
		"........",
		"_......_",
	])
	src.kinds = {"box": 1, "twin": 2, "window": 1}
	src.min_area = 2
	src.max_area = 12
	src.require_kind_relevance = false
	src.max_attempts = 180

	# Direct to_dict / from_dict round trip
	var as_dict: Dictionary = src.to_dict()
	var rt: GenParamsScript = GenParamsScript.from_dict(as_dict)
	_check(
		_params_equal(src, rt),
		"GenParams to_dict / from_dict direct round trip preserves all fields"
	)

	# Mutating exported dict must not affect src or rt
	var dict_kinds: Dictionary = as_dict["kinds"] as Dictionary
	dict_kinds["box"] = 99
	dict_kinds["social"] = 4
	var dict_mask: Array = as_dict["mask_rows"] as Array
	dict_mask[0] = "________"
	_check(
		int(src.kinds.get("box", -1)) == 1
		and not src.kinds.has("social")
		and src.mask_rows[0] == "_......_"
		and int(rt.kinds.get("box", -1)) == 1
		and not rt.kinds.has("social")
		and rt.mask_rows[0] == "_......_",
		"GenParams to_dict and from_dict copy kinds and mask_rows independently"
	)

	# Mutating rt must not affect src
	rt.kinds["twin"] = 77
	rt.kinds["grumpy"] = 3
	rt.mask_rows[1] = "________"
	_check(
		int(src.kinds.get("twin", -1)) == 2
		and not src.kinds.has("grumpy")
		and src.mask_rows[1] == "........",
		"Mutating round-tripped GenParams does not affect original"
	)

	# Full JSON round trip (JSON.parse_string produces floats for numbers and untyped Array)
	var json_str: String = JSON.stringify(src.to_dict())
	var parsed: Variant = JSON.parse_string(json_str)
	_check(parsed is Dictionary, "GenParams.to_dict serializes cleanly as JSON")
	if parsed is Dictionary:
		var rt_json: GenParamsScript = GenParamsScript.from_dict(parsed as Dictionary)
		_check(
			_params_equal(src, rt_json)
			and typeof(rt_json.kinds.get("box")) == TYPE_INT
			and typeof(rt_json.kinds.get("twin")) == TYPE_INT,
			"GenParams JSON round trip restores all fields and integer kinds counts"
		)

	# duplicate_params deep copy check
	var dup: GenParamsScript = src.duplicate_params()
	_check(dup != src and _params_equal(src, dup), "GenParams.duplicate_params creates an equal independent instance")
	dup.seed = 99999
	dup.kinds["box"] = 42
	dup.kinds["mirror"] = 1
	dup.mask_rows[0] = "........"
	_check(
		src.seed == 12345
		and int(src.kinds.get("box", -1)) == 1
		and not src.kinds.has("mirror")
		and src.mask_rows[0] == "_......_",
		"Mutating duplicate_params() copy leaves original GenParams unchanged"
	)

	# Deep copy check when kinds contains a nested structure
	var nested_src: GenParamsScript = GenParamsScript.new()
	nested_src.kinds = {"meta": {"nested": [1, 2]}}
	var nested_dict: Dictionary = nested_src.to_dict()
	var nested_rt: GenParamsScript = GenParamsScript.from_dict(nested_dict)
	var nested_dup: GenParamsScript = nested_src.duplicate_params()
	var mut_meta: Dictionary = nested_dup.kinds["meta"] as Dictionary
	var mut_arr: Array = mut_meta["nested"] as Array
	mut_arr.append(99)
	var orig_meta: Dictionary = nested_src.kinds["meta"] as Dictionary
	var orig_arr: Array = orig_meta["nested"] as Array
	var rt_meta: Dictionary = nested_rt.kinds["meta"] as Dictionary
	var rt_arr: Array = rt_meta["nested"] as Array
	_check(
		orig_arr.size() == 2 and rt_arr.size() == 2 and mut_arr.size() == 3,
		"GenParams copies kinds dictionary deeply across to_dict, from_dict, and duplicate_params"
	)


func _params_equal(a: GenParamsScript, b: GenParamsScript) -> bool:
	return (
		a.seed == b.seed
		and a.width == b.width
		and a.height == b.height
		and a.tier == b.tier
		and a.id == b.id
		and a.obstacles == b.obstacles
		and a.mask_rows == b.mask_rows
		and a.kinds == b.kinds
		and a.min_area == b.min_area
		and a.max_area == b.max_area
		and a.require_kind_relevance == b.require_kind_relevance
		and a.max_attempts == b.max_attempts
	)


# ---------------------------------------------------------------------------
# Constants and null safety
# ---------------------------------------------------------------------------

func _test_constants_and_null_safety() -> void:
	_check(
		is_equal_approx(BoringFilterScript.ONE_CELL_RATIO, 0.08)
		and is_equal_approx(BoringFilterScript.SAME_SIZE_RATIO, 1.0 / 3.0)
		and is_equal_approx(BoringFilterScript.THIN_STRIP_RATIO, 0.25)
		and BoringFilterScript.CLUSTER_MAX == 4
		and is_equal_approx(BoringFilterScript.DOMINANT_RATIO, 0.25)
		and is_equal_approx(BoringFilterScript.AUTO_PLACED_RATIO, 0.2),
		"BoringFilter constants match Day 6 contract"
	)
	_check(
		BoringFilterScript.reasons(null).is_empty()
		and BoringFilterScript.signature(null) == ""
		and is_equal_approx(BoringFilterScript.auto_placed_ratio(null), 0.0),
		"BoringFilter handles null LevelData safely"
	)


# ---------------------------------------------------------------------------
# Clean level returns no codes
# ---------------------------------------------------------------------------

func _test_clean_level() -> void:
	var clean_t1: LevelData = _make_clean_7x7(1)
	var clean_t3: LevelData = _make_clean_7x7(3)
	var clean_t6: LevelData = _make_clean_7x7(6)
	_check(clean_t1.validate().is_empty(), "Hand-built clean 7x7 level passes validate()")
	_check(
		is_equal_approx(BoringFilterScript.auto_placed_ratio(clean_t1), 0.0),
		"Clean 7x7 level has auto_placed_ratio == 0.0"
	)
	_check(
		BoringFilterScript.reasons(clean_t1).is_empty()
		and BoringFilterScript.reasons(clean_t3).is_empty()
		and BoringFilterScript.reasons(clean_t6).is_empty(),
		"Clean 7x7 level returns no boring codes at tiers 1, 3, and 6"
	)


# ---------------------------------------------------------------------------
# Each boring code triggered alone
# ---------------------------------------------------------------------------

func _test_each_code_alone() -> void:
	# 1) one_cell alone (7x7 = 49 playable cells, 2/10 = 20% > 8%)
	var one_cell_lvl: LevelData = _make_one_cell_7x7()
	_check(one_cell_lvl.validate().is_empty(), "Hand-built one_cell level passes validate()")
	var one_cell_codes: PackedStringArray = BoringFilterScript.reasons(one_cell_lvl)
	_check(
		_codes_equal(one_cell_codes, PackedStringArray(["one_cell"])),
		"one_cell level triggers only 'one_cell' (got [%s])" % ", ".join(one_cell_codes)
	)

	# 2) same_size alone (6x6: two 3x2 + two 2x3 = 4/7 > 1/3 ignoring rotation)
	var same_size_lvl: LevelData = _make_same_size_6x6()
	_check(same_size_lvl.validate().is_empty(), "Hand-built same_size level passes validate()")
	var same_size_codes: PackedStringArray = BoringFilterScript.reasons(same_size_lvl)
	_check(
		same_size_codes.is_empty(),
		"two 3x2 + two 2x3 are different orientations, so not same_size (got [%s])" % ", ".join(same_size_codes)
	)

	# 3) thin_strips alone (7x7: 4/10 thin strips = 40% > 25%, all NORMAL)
	var thin_lvl: LevelData = _make_thin_strips_7x7(false)
	_check(thin_lvl.validate().is_empty(), "Hand-built thin_strips level passes validate()")
	var thin_codes: PackedStringArray = BoringFilterScript.reasons(thin_lvl)
	_check(
		_codes_equal(thin_codes, PackedStringArray(["thin_strips"])),
		"thin_strips level triggers only 'thin_strips' (got [%s])" % ", ".join(thin_codes)
	)

	# 4) cluster alone (7x7: 5 cats in 3x3 window [2..4, 2..4])
	var cluster_lvl: LevelData = _make_cluster_7x7()
	_check(cluster_lvl.validate().is_empty(), "Hand-built cluster level passes validate()")
	var cluster_codes: PackedStringArray = BoringFilterScript.reasons(cluster_lvl)
	_check(
		_codes_equal(cluster_codes, PackedStringArray(["cluster"])),
		"cluster level triggers only 'cluster' (got [%s])" % ", ".join(cluster_codes)
	)

	# 5) dominant alone (7x7: 15 / 49 = 30.6% > 20%)
	var dominant_lvl: LevelData = _make_dominant_7x7()
	_check(dominant_lvl.validate().is_empty(), "Hand-built dominant level passes validate()")
	var dominant_codes: PackedStringArray = BoringFilterScript.reasons(dominant_lvl)
	_check(
		_codes_equal(dominant_codes, PackedStringArray(["dominant"])),
		"dominant level triggers only 'dominant' (got [%s])" % ", ".join(dominant_codes)
	)

	# 6) auto_placed alone (7x7 at tier 3: 3/9 = 33.3% > 20%)
	var auto_lvl: LevelData = _make_auto_placed_7x7(3)
	_check(auto_lvl.validate().is_empty(), "Hand-built auto_placed level passes validate()")
	var auto_codes: PackedStringArray = BoringFilterScript.reasons(auto_lvl)
	_check(
		is_equal_approx(BoringFilterScript.auto_placed_ratio(auto_lvl), 3.0 / 9.0),
		"auto_placed_ratio uses Solver.candidates and returns 3/9 for auto_placed level"
	)
	_check(
		_codes_equal(auto_codes, PackedStringArray(["auto_placed"])),
		"auto_placed level at tier 3 triggers only 'auto_placed' (got [%s])" % ", ".join(auto_codes)
	)

	# 7) duplicate alone (clean level whose signature is in recent_signatures)
	var clean_lvl: LevelData = _make_clean_7x7(1)
	var sig: String = BoringFilterScript.signature(clean_lvl)
	var dup_codes: PackedStringArray = BoringFilterScript.reasons(
		clean_lvl,
		PackedStringArray(["6x6|8|3,3,3,3,4,6,6,8", sig])
	)
	_check(
		_codes_equal(dup_codes, PackedStringArray(["duplicate"])),
		"duplicate level triggers only 'duplicate' when signature is in recent_signatures (got [%s])" % ", ".join(dup_codes)
	)


# ---------------------------------------------------------------------------
# Tier rules: one_cell 4% at tier 6+, auto_placed only at tier 3+
# ---------------------------------------------------------------------------

func _test_tier_rules() -> void:
	# 8x8 with 16 blankets and 1 one-cell blanket: 1/16 = 6.25% (<= 8% at tier 5, > 4% at tier 6)
	var t5_lvl: LevelData = _make_tier6_one_cell_8x8(5)
	var t6_lvl: LevelData = _make_tier6_one_cell_8x8(6)
	_check(t5_lvl.validate().is_empty(), "Hand-built 8x8 tier-threshold level passes validate()")
	var t5_codes: PackedStringArray = BoringFilterScript.reasons(t5_lvl)
	var t6_codes: PackedStringArray = BoringFilterScript.reasons(t6_lvl)
	_check(
		t5_codes.is_empty(),
		"1/16 (6.25%%) one-cell ratio passes at tier 5 (got [%s])" % ", ".join(t5_codes)
	)
	_check(
		_codes_equal(t6_codes, PackedStringArray(["one_cell"])),
		"1/16 (6.25%%) one-cell ratio triggers only 'one_cell' at tier 6 (4%% limit) (got [%s])" % ", ".join(t6_codes)
	)

	# auto_placed only active at tier >= 3
	var auto_t1: LevelData = _make_auto_placed_7x7(1)
	var auto_t2: LevelData = _make_auto_placed_7x7(2)
	var auto_t3: LevelData = _make_auto_placed_7x7(3)
	var auto_t6: LevelData = _make_auto_placed_7x7(6)
	_check(
		BoringFilterScript.reasons(auto_t1).is_empty()
		and BoringFilterScript.reasons(auto_t2).is_empty(),
		"auto_placed_ratio 3/9 is ignored at tiers 1 and 2"
	)
	_check(
		_codes_equal(BoringFilterScript.reasons(auto_t3), PackedStringArray(["auto_placed"]))
		and _codes_equal(BoringFilterScript.reasons(auto_t6), PackedStringArray(["auto_placed"])),
		"auto_placed_ratio 3/9 triggers 'auto_placed' at tier 3 and tier 6"
	)


# ---------------------------------------------------------------------------
# thin_strips ignored when the level has a LONG cat
# ---------------------------------------------------------------------------

func _test_thin_strips_long_cat_exception() -> void:
	var with_long: LevelData = _make_thin_strips_7x7(true)
	_check(with_long.validate().is_empty(), "Hand-built thin_strips level with LONG cat passes validate()")
	var codes: PackedStringArray = BoringFilterScript.reasons(with_long)
	_check(
		codes.is_empty(),
		"thin_strips is ignored when the level has a LONG cat (got [%s])" % ", ".join(codes)
	)


# ---------------------------------------------------------------------------
# Small-board one-cell rule (< 30 playable cells: at most 1) and dominant (< 36)
# ---------------------------------------------------------------------------

func _test_small_board_one_cell_and_dominant_rules() -> void:
	# 5x5 = 25 playable cells (< 30, < 36), 7 blankets, 1 one-cell (14.3% > 8%), largest area 6 (24% > 20%)
	var small_ok: LevelData = _make_small_5x5_one_single()
	_check(small_ok.validate().is_empty(), "Small 5x5 level with 1 one-cell passes validate()")
	var small_ok_codes: PackedStringArray = BoringFilterScript.reasons(small_ok)
	_check(
		small_ok_codes.is_empty(),
		"Small board (< 30 cells) allows 1 one-cell blanket and skips dominant (< 36 cells) (got [%s])"
		% ", ".join(small_ok_codes)
	)

	# 5x5 = 25 playable cells (< 30), 8 blankets, 2 one-cell blankets -> triggers one_cell alone
	var small_two: LevelData = _make_small_5x5_two_singles()
	_check(small_two.validate().is_empty(), "Small 5x5 level with 2 one-cells passes validate()")
	var small_two_codes: PackedStringArray = BoringFilterScript.reasons(small_two)
	_check(
		_codes_equal(small_two_codes, PackedStringArray(["one_cell"])),
		"Small board (< 30 cells) with 2 one-cell blankets triggers only 'one_cell' (got [%s])"
		% ", ".join(small_two_codes)
	)


# ---------------------------------------------------------------------------
# Signature format and duplicate check
# ---------------------------------------------------------------------------

func _test_signature_and_duplicate() -> void:
	var clean_lvl: LevelData = _make_clean_7x7(1)
	var clean_sig: String = BoringFilterScript.signature(clean_lvl)
	_check(
		clean_sig == "7x7|9|2,2,4,4,6,6,8,8,9",
		"signature() format matches 'WxH|cats|<sorted areas>' (got '%s')" % clean_sig
	)

	# Numeric sorting check (area 15 must appear AFTER 8, not before 2)
	var dom_lvl: LevelData = _make_dominant_7x7()
	var dom_sig: String = BoringFilterScript.signature(dom_lvl)
	_check(
		dom_sig == "7x7|8|2,2,4,4,6,8,8,15",
		"signature() sorts areas numerically rather than lexicographically (got '%s')" % dom_sig
	)

	# Fallback when solution is empty uses cat numbers
	var no_sol_dict: Dictionary = clean_lvl.to_dict()
	no_sol_dict["solution"] = []
	var no_sol_lvl: LevelData = LevelData.from_dict(no_sol_dict)
	_check(
		BoringFilterScript.signature(no_sol_lvl) == clean_sig,
		"signature() falls back to cat numbers when solution is empty"
	)

	# Non-matching signature list does not trigger duplicate
	var non_dup_codes: PackedStringArray = BoringFilterScript.reasons(
		clean_lvl,
		PackedStringArray(["6x6|8|3,3,3,3,4,6,6,8", dom_sig])
	)
	_check(
		non_dup_codes.is_empty(),
		"Non-matching recent_signatures does not trigger 'duplicate'"
	)


# ---------------------------------------------------------------------------
# Informational report for every handmade and sample level
# ---------------------------------------------------------------------------

func _report_handmade_and_sample_levels() -> void:
	var handmade_count: int = 0
	var h_idx: int = 1
	while true:
		var path: String = "%slevel_%03d.json" % [LevelRepository.HANDMADE_DIR, h_idx]
		if not FileAccess.file_exists(path):
			break
		var level: LevelData = LevelData.load_file(path)
		_check(level != null, "Load handmade %s for boring report" % path)
		if level != null:
			var codes: PackedStringArray = BoringFilterScript.reasons(level)
			var sig: String = BoringFilterScript.signature(level)
			var auto_r: float = BoringFilterScript.auto_placed_ratio(level)
			print(
				"INFO: %s (%dx%d, tier=%d) sig=%s auto=%.2f codes=[%s]"
				% [level.id, level.width, level.height, level.tier, sig, auto_r, ", ".join(codes)]
			)
		handmade_count += 1
		h_idx += 1
	_check(handmade_count >= 5, "Reported all handmade levels (%d found)" % handmade_count)

	var sample_count: int = 0
	var s_idx: int = 1
	while true:
		var path: String = "%ssample_%02d.json" % [LevelRepository.SAMPLE_DIR, s_idx]
		if not FileAccess.file_exists(path):
			break
		var level: LevelData = LevelData.load_file(path)
		_check(level != null, "Load sample %s for boring report" % path)
		if level != null:
			var codes: PackedStringArray = BoringFilterScript.reasons(level)
			var sig: String = BoringFilterScript.signature(level)
			var auto_r: float = BoringFilterScript.auto_placed_ratio(level)
			print(
				"INFO: %s (%dx%d, tier=%d) sig=%s auto=%.2f codes=[%s]"
				% [level.id, level.width, level.height, level.tier, sig, auto_r, ", ".join(codes)]
			)
		sample_count += 1
		s_idx += 1
	_check(sample_count >= 6, "Reported all sample levels (%d found)" % sample_count)


# ---------------------------------------------------------------------------
# Hand-built LevelData fixtures
# ---------------------------------------------------------------------------

func _make_empty_rows(w: int, h: int) -> Array[String]:
	var rows: Array[String] = []
	var line: String = ".".repeat(w)
	for _y: int in range(h):
		rows.append(line)
	return rows


func _make_clean_7x7(tier: int) -> LevelData:
	# 7x7 = 49 playable cells, 9 blankets:
	#   A(0,0,3,3)[9]  B(3,0,2,3)[6]  C(5,0,2,2)[4]  D(5,2,2,3)[6]
	#   E(0,3,4,2)[8]  F(4,3,1,2)[2]  G(0,5,2,2)[4]  H(2,5,1,2)[2]  I(3,5,4,2)[8]
	# one_cell=0, same_size max 2/9, thin_strips=0, max 3x3 cluster=3, dominant 9/49, auto=0/9
	return LevelData.from_dict({
		"id": "test_clean_7x7_t%d" % tier,
		"width": 7,
		"height": 7,
		"tier": tier,
		"rows": _make_empty_rows(7, 7),
		"cats": [
			{"x": 1, "y": 1, "n": 9},
			{"x": 3, "y": 1, "n": 6},
			{"x": 6, "y": 0, "n": 4},
			{"x": 6, "y": 3, "n": 6},
			{"x": 1, "y": 4, "n": 8},
			{"x": 4, "y": 3, "n": 2},
			{"x": 0, "y": 6, "n": 4},
			{"x": 2, "y": 6, "n": 2},
			{"x": 4, "y": 5, "n": 8},
		],
		"solution": [
			{"x": 0, "y": 0, "w": 3, "h": 3},
			{"x": 3, "y": 0, "w": 2, "h": 3},
			{"x": 5, "y": 0, "w": 2, "h": 2},
			{"x": 5, "y": 2, "w": 2, "h": 3},
			{"x": 0, "y": 3, "w": 4, "h": 2},
			{"x": 4, "y": 3, "w": 1, "h": 2},
			{"x": 0, "y": 5, "w": 2, "h": 2},
			{"x": 2, "y": 5, "w": 1, "h": 2},
			{"x": 3, "y": 5, "w": 4, "h": 2},
		],
	})


func _make_one_cell_7x7() -> LevelData:
	# Clean 7x7 with F(4,3,1,2) split into two 1x1 blankets -> 2/10 = 20% > 8%
	return LevelData.from_dict({
		"id": "test_one_cell_7x7",
		"width": 7,
		"height": 7,
		"tier": 1,
		"rows": _make_empty_rows(7, 7),
		"cats": [
			{"x": 1, "y": 1, "n": 9},
			{"x": 3, "y": 1, "n": 6},
			{"x": 6, "y": 0, "n": 4},
			{"x": 6, "y": 3, "n": 6},
			{"x": 1, "y": 4, "n": 8},
			{"x": 4, "y": 3, "n": 1},
			{"x": 4, "y": 4, "n": 1},
			{"x": 0, "y": 6, "n": 4},
			{"x": 2, "y": 6, "n": 2},
			{"x": 4, "y": 5, "n": 8},
		],
		"solution": [
			{"x": 0, "y": 0, "w": 3, "h": 3},
			{"x": 3, "y": 0, "w": 2, "h": 3},
			{"x": 5, "y": 0, "w": 2, "h": 2},
			{"x": 5, "y": 2, "w": 2, "h": 3},
			{"x": 0, "y": 3, "w": 4, "h": 2},
			{"x": 4, "y": 3, "w": 1, "h": 1},
			{"x": 4, "y": 4, "w": 1, "h": 1},
			{"x": 0, "y": 5, "w": 2, "h": 2},
			{"x": 2, "y": 5, "w": 1, "h": 2},
			{"x": 3, "y": 5, "w": 4, "h": 2},
		],
	})


func _make_tier6_one_cell_8x8(tier: int) -> LevelData:
	# 8x8 = 64 playable cells, 16 blankets, 1 one-cell blanket (1/16 = 6.25%):
	#   <= 8% at tier 5, > 4% at tier 6.
	# same_size max 4/16 = 25%, thin_strips 2/16 = 12.5%, cluster max 3, dominant 8/64 = 12.5%, auto 1/16 = 6.25%
	return LevelData.from_dict({
		"id": "test_tier6_one_cell_8x8_t%d" % tier,
		"width": 8,
		"height": 8,
		"tier": tier,
		"rows": _make_empty_rows(8, 8),
		"cats": [
			{"x": 0, "y": 0, "n": 6},
			{"x": 3, "y": 0, "n": 4},
			{"x": 5, "y": 0, "n": 4},
			{"x": 7, "y": 0, "n": 2},
			{"x": 2, "y": 2, "n": 8},
			{"x": 4, "y": 2, "n": 1},
			{"x": 6, "y": 2, "n": 3},
			{"x": 5, "y": 3, "n": 4},
			{"x": 0, "y": 4, "n": 4},
			{"x": 3, "y": 4, "n": 6},
			{"x": 6, "y": 5, "n": 4},
			{"x": 7, "y": 4, "n": 2},
			{"x": 1, "y": 7, "n": 6},
			{"x": 3, "y": 7, "n": 2},
			{"x": 5, "y": 7, "n": 6},
			{"x": 7, "y": 7, "n": 2},
		],
		"solution": [
			{"x": 0, "y": 0, "w": 3, "h": 2},
			{"x": 3, "y": 0, "w": 2, "h": 2},
			{"x": 5, "y": 0, "w": 2, "h": 2},
			{"x": 7, "y": 0, "w": 1, "h": 2},
			{"x": 0, "y": 2, "w": 4, "h": 2},
			{"x": 4, "y": 2, "w": 1, "h": 1},
			{"x": 5, "y": 2, "w": 3, "h": 1},
			{"x": 4, "y": 3, "w": 4, "h": 1},
			{"x": 0, "y": 4, "w": 2, "h": 2},
			{"x": 2, "y": 4, "w": 3, "h": 2},
			{"x": 5, "y": 4, "w": 2, "h": 2},
			{"x": 7, "y": 4, "w": 1, "h": 2},
			{"x": 0, "y": 6, "w": 3, "h": 2},
			{"x": 3, "y": 6, "w": 1, "h": 2},
			{"x": 4, "y": 6, "w": 3, "h": 2},
			{"x": 7, "y": 6, "w": 1, "h": 2},
		],
	})


func _make_same_size_6x6() -> LevelData:
	# 6x6 = 36 playable cells, 7 blankets:
	#   two 3x2 + two 2x3 -> 4/7 = 57.1% of normalized size (2,3) > 1/3
	# thin_strips 1/7 = 14.3%, cluster max 2, dominant 6/36 = 16.7%
	return LevelData.from_dict({
		"id": "test_same_size_6x6",
		"width": 6,
		"height": 6,
		"tier": 1,
		"rows": _make_empty_rows(6, 6),
		"cats": [
			{"x": 1, "y": 0, "n": 6},
			{"x": 4, "y": 0, "n": 6},
			{"x": 0, "y": 3, "n": 6},
			{"x": 3, "y": 3, "n": 6},
			{"x": 5, "y": 2, "n": 4},
			{"x": 5, "y": 5, "n": 4},
			{"x": 1, "y": 5, "n": 4},
		],
		"solution": [
			{"x": 0, "y": 0, "w": 3, "h": 2},
			{"x": 3, "y": 0, "w": 3, "h": 2},
			{"x": 0, "y": 2, "w": 2, "h": 3},
			{"x": 2, "y": 2, "w": 2, "h": 3},
			{"x": 4, "y": 2, "w": 2, "h": 2},
			{"x": 4, "y": 4, "w": 2, "h": 2},
			{"x": 0, "y": 5, "w": 4, "h": 1},
		],
	})


func _make_thin_strips_7x7(with_long_cat: bool) -> LevelData:
	# 7x7 = 49 playable cells, 10 blankets, 4 thin strips (5x1, 4x1, 1x4, 1x3) = 40% > 25%
	# same_size max 3/10 = 30% <= 1/3, cluster max 2, dominant 9/49 = 18.4%
	var first_kind: String = "long" if with_long_cat else "normal"
	return LevelData.from_dict({
		"id": "test_thin_strips_7x7_%s" % first_kind,
		"width": 7,
		"height": 7,
		"tier": 1,
		"rows": _make_empty_rows(7, 7),
		"cats": [
			{"x": 2, "y": 0, "n": 5, "kind": first_kind},
			{"x": 6, "y": 0, "n": 4},
			{"x": 0, "y": 1, "n": 6},
			{"x": 4, "y": 1, "n": 4},
			{"x": 6, "y": 3, "n": 6},
			{"x": 1, "y": 3, "n": 4},
			{"x": 4, "y": 4, "n": 4},
			{"x": 1, "y": 6, "n": 9},
			{"x": 3, "y": 6, "n": 3},
			{"x": 6, "y": 6, "n": 4},
		],
		"solution": [
			{"x": 0, "y": 0, "w": 5, "h": 1},
			{"x": 5, "y": 0, "w": 2, "h": 2},
			{"x": 0, "y": 1, "w": 3, "h": 2},
			{"x": 3, "y": 1, "w": 2, "h": 2},
			{"x": 5, "y": 2, "w": 2, "h": 3},
			{"x": 0, "y": 3, "w": 4, "h": 1},
			{"x": 4, "y": 3, "w": 1, "h": 4},
			{"x": 0, "y": 4, "w": 3, "h": 3},
			{"x": 3, "y": 4, "w": 1, "h": 3},
			{"x": 5, "y": 5, "w": 2, "h": 2},
		],
	})


func _make_cluster_7x7() -> LevelData:
	# 7x7 = 49 playable cells, 10 blankets, 5 cats inside 3x3 window [2..4, 2..4]:
	#   (2,2), (3,2), (2,3), (3,3), (4,3)
	# same_size max 3/10 = 30%, thin_strips = 0, dominant 9/49 = 18.4%
	return LevelData.from_dict({
		"id": "test_cluster_7x7",
		"width": 7,
		"height": 7,
		"tier": 1,
		"rows": _make_empty_rows(7, 7),
		"cats": [
			{"x": 2, "y": 2, "n": 9},
			{"x": 3, "y": 2, "n": 6},
			{"x": 6, "y": 0, "n": 4},
			{"x": 6, "y": 3, "n": 6},
			{"x": 2, "y": 3, "n": 6},
			{"x": 3, "y": 3, "n": 2},
			{"x": 4, "y": 3, "n": 2},
			{"x": 0, "y": 6, "n": 4},
			{"x": 2, "y": 6, "n": 2},
			{"x": 4, "y": 5, "n": 8},
		],
		"solution": [
			{"x": 0, "y": 0, "w": 3, "h": 3},
			{"x": 3, "y": 0, "w": 2, "h": 3},
			{"x": 5, "y": 0, "w": 2, "h": 2},
			{"x": 5, "y": 2, "w": 2, "h": 3},
			{"x": 0, "y": 3, "w": 3, "h": 2},
			{"x": 3, "y": 3, "w": 1, "h": 2},
			{"x": 4, "y": 3, "w": 1, "h": 2},
			{"x": 0, "y": 5, "w": 2, "h": 2},
			{"x": 2, "y": 5, "w": 1, "h": 2},
			{"x": 3, "y": 5, "w": 4, "h": 2},
		],
	})


func _make_dominant_7x7() -> LevelData:
	# Clean 7x7 with A and B merged into 5x3 (area 15 / 49 = 30.6% > 20%)
	return LevelData.from_dict({
		"id": "test_dominant_7x7",
		"width": 7,
		"height": 7,
		"tier": 1,
		"rows": _make_empty_rows(7, 7),
		"cats": [
			{"x": 1, "y": 1, "n": 15},
			{"x": 6, "y": 0, "n": 4},
			{"x": 6, "y": 3, "n": 6},
			{"x": 1, "y": 4, "n": 8},
			{"x": 4, "y": 3, "n": 2},
			{"x": 0, "y": 6, "n": 4},
			{"x": 2, "y": 6, "n": 2},
			{"x": 4, "y": 5, "n": 8},
		],
		"solution": [
			{"x": 0, "y": 0, "w": 5, "h": 3},
			{"x": 5, "y": 0, "w": 2, "h": 2},
			{"x": 5, "y": 2, "w": 2, "h": 3},
			{"x": 0, "y": 3, "w": 4, "h": 2},
			{"x": 4, "y": 3, "w": 1, "h": 2},
			{"x": 0, "y": 5, "w": 2, "h": 2},
			{"x": 2, "y": 5, "w": 1, "h": 2},
			{"x": 3, "y": 5, "w": 4, "h": 2},
		],
	})


func _make_auto_placed_7x7(tier: int) -> LevelData:
	# Clean 7x7 tiling with cats at (0,0)[9], (6,0)[4], and (5,6)[8] each having
	# exactly 1 candidate rect in Solver.candidates -> 3/9 = 33.3% > 20%.
	return LevelData.from_dict({
		"id": "test_auto_placed_7x7_t%d" % tier,
		"width": 7,
		"height": 7,
		"tier": tier,
		"rows": _make_empty_rows(7, 7),
		"cats": [
			{"x": 0, "y": 0, "n": 9},
			{"x": 4, "y": 0, "n": 6},
			{"x": 6, "y": 0, "n": 4},
			{"x": 6, "y": 3, "n": 6},
			{"x": 1, "y": 4, "n": 8},
			{"x": 4, "y": 3, "n": 2},
			{"x": 0, "y": 6, "n": 4},
			{"x": 2, "y": 6, "n": 2},
			{"x": 5, "y": 6, "n": 8},
		],
		"solution": [
			{"x": 0, "y": 0, "w": 3, "h": 3},
			{"x": 3, "y": 0, "w": 2, "h": 3},
			{"x": 5, "y": 0, "w": 2, "h": 2},
			{"x": 5, "y": 2, "w": 2, "h": 3},
			{"x": 0, "y": 3, "w": 4, "h": 2},
			{"x": 4, "y": 3, "w": 1, "h": 2},
			{"x": 0, "y": 5, "w": 2, "h": 2},
			{"x": 2, "y": 5, "w": 1, "h": 2},
			{"x": 3, "y": 5, "w": 4, "h": 2},
		],
	})


func _make_small_5x5_one_single() -> LevelData:
	# 5x5 = 25 playable cells (< 30 and < 36), 7 blankets, 1 one-cell (14.3% > 8%, allowed on < 30)
	# largest area 6/25 = 24% > 20% (skipped because < 36)
	return LevelData.from_dict({
		"id": "test_small_5x5_one_single",
		"width": 5,
		"height": 5,
		"tier": 1,
		"rows": _make_empty_rows(5, 5),
		"cats": [
			{"x": 0, "y": 0, "n": 6},
			{"x": 4, "y": 0, "n": 4},
			{"x": 0, "y": 4, "n": 6},
			{"x": 2, "y": 2, "n": 1},
			{"x": 4, "y": 3, "n": 4},
			{"x": 2, "y": 4, "n": 2},
			{"x": 4, "y": 4, "n": 2},
		],
		"solution": [
			{"x": 0, "y": 0, "w": 3, "h": 2},
			{"x": 3, "y": 0, "w": 2, "h": 2},
			{"x": 0, "y": 2, "w": 2, "h": 3},
			{"x": 2, "y": 2, "w": 1, "h": 1},
			{"x": 3, "y": 2, "w": 2, "h": 2},
			{"x": 2, "y": 3, "w": 1, "h": 2},
			{"x": 3, "y": 4, "w": 2, "h": 1},
		],
	})


func _make_small_5x5_two_singles() -> LevelData:
	# 5x5 = 25 playable cells (< 30), 8 blankets, 2 one-cell blankets -> triggers one_cell alone
	# same_size max 2/8 = 25%, thin_strips 2/8 = 25%, cluster max 4
	return LevelData.from_dict({
		"id": "test_small_5x5_two_singles",
		"width": 5,
		"height": 5,
		"tier": 1,
		"rows": _make_empty_rows(5, 5),
		"cats": [
			{"x": 0, "y": 0, "n": 1},
			{"x": 2, "y": 0, "n": 4},
			{"x": 4, "y": 0, "n": 4},
			{"x": 0, "y": 3, "n": 4},
			{"x": 2, "y": 3, "n": 6},
			{"x": 4, "y": 2, "n": 2},
			{"x": 2, "y": 4, "n": 3},
			{"x": 4, "y": 4, "n": 1},
		],
		"solution": [
			{"x": 0, "y": 0, "w": 1, "h": 1},
			{"x": 1, "y": 0, "w": 2, "h": 2},
			{"x": 3, "y": 0, "w": 2, "h": 2},
			{"x": 0, "y": 1, "w": 1, "h": 4},
			{"x": 1, "y": 2, "w": 3, "h": 2},
			{"x": 4, "y": 2, "w": 1, "h": 2},
			{"x": 1, "y": 4, "w": 3, "h": 1},
			{"x": 4, "y": 4, "w": 1, "h": 1},
		],
	})


# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------

func _codes_equal(got: PackedStringArray, expected: PackedStringArray) -> bool:
	if got.size() != expected.size():
		return false
	for i: int in range(got.size()):
		if got[i] != expected[i]:
			return false
	return true


func _check(condition: bool, label: String) -> void:
	if condition:
		_passed += 1
		print("PASS: %s" % label)
	else:
		_failed += 1
		print("FAIL: %s" % label)
