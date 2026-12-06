extends SceneTree
## Day 7: LevelPlan mapping, LevelBuilder determinism/quality and the LevelRepository cache.
## Run: godot --headless --path . --script res://tests/test_plan.gd
## Never touches the player save (user://save.json): only user://levels/ is used.

const BUILD_TARGET_MS := 400 # average for n <= 300, headless
const DETERMINISM_LEVELS: Array[int] = [6, 25, 57, 107, 207, 457]
const INTRO_BUILDS: Array[int] = [106, 206, 306]

## Expected 6.1 sizes per range: [first, last, allowed sizes].
const SIZE_TABLE: Array[Array] = [
	[6, 20, [Vector2i(5, 5)]],
	[21, 50, [Vector2i(6, 6)]],
	[51, 100, [Vector2i(6, 7), Vector2i(7, 7)]],
	[101, 180, [Vector2i(7, 8), Vector2i(8, 8)]],
	[181, 300, [Vector2i(8, 9), Vector2i(9, 9)]],
	[301, 450, [Vector2i(9, 10), Vector2i(10, 10)]],
	[451, 700, [Vector2i(10, 11), Vector2i(10, 12)]],
	[701, 1000, [Vector2i(10, 12), Vector2i(10, 13), Vector2i(11, 14)]],
]

var _passed: int = 0
var _failed: int = 0
var _built: Dictionary = {} # n -> LevelData (from the determinism / spread runs)
var _build_ms: Dictionary = {} # n -> ms


func _initialize() -> void:
	_test_seed()
	_test_board_size()
	_test_target_tier()
	_test_obstacles()
	_test_kinds()
	_test_params()
	_test_builder_determinism()
	_test_builder_spread()
	_test_intro_builds()
	_test_repository_cache()
	print("Plan tests finished: %d passed, %d failed" % [_passed, _failed])
	quit(1 if _failed > 0 else 0)


func _test_seed() -> void:
	# Standard FNV-1a 32-bit test vectors.
	_check(LevelPlan.fnv1a_32("") == 2166136261, "fnv1a_32(\"\") == 0x811C9DC5")
	_check(LevelPlan.fnv1a_32("a") == 3826002220, "fnv1a_32(\"a\") == 0xE40C292C")
	_check(LevelPlan.fnv1a_32("foobar") == 3214735720, "fnv1a_32(\"foobar\") == 0xBF9CF968")
	# Values computed once with SEED_VERSION 2 (Day 13): a change here means every device gets other levels.
	var known: Array[Array] = [
		[1, 0, 616737859],
		[6, 0, 3869869298],
		[25, 0, 553212057],
		[57, 1, 474719483],
		[107, 1, 1660414253],
		[1000, 0, 1076673849],
		[2000, 1, 3307290469],
	]
	for k: Array in known:
		var got: int = LevelPlan.seed_for(k[0], k[1])
		_check(got == k[2], "seed_for(%d, %d) == %d (got %d)" % [k[0], k[1], k[2], got])
	var in_range: bool = true
	var seen: Dictionary = {}
	var collisions: int = 0
	for n: int in range(1, 1001):
		for attempt: int in range(3):
			var s: int = LevelPlan.seed_for(n, attempt)
			if s < 0 or s > 0xFFFFFFFF:
				in_range = false
			if seen.has(s):
				collisions += 1
			seen[s] = true
	_check(in_range, "seed_for values are 32-bit unsigned")
	_check(collisions == 0, "seed_for has no collisions over 1..1000 x 3 attempts (%d)" % collisions)


func _test_board_size() -> void:
	var prev: Vector2i = LevelPlan.board_size(1)
	var smooth: bool = true
	var portrait: bool = true
	var table_ok: bool = true
	var seen_per_range: Array[Dictionary] = []
	for i: int in SIZE_TABLE.size():
		seen_per_range.append({})
	for n: int in range(1, 2001):
		var s: Vector2i = LevelPlan.board_size(n)
		if s != LevelPlan.board_size(n):
			table_ok = false
			_check(false, "board_size(%d) deterministic" % n)
		if s.x > s.y or s.x < 3:
			portrait = false
			_check(false, "board_size(%d) = %dx%d is portrait (width <= height)" % [n, s.x, s.y])
		if n > 1:
			var dw: int = s.x - prev.x
			var dh: int = s.y - prev.y
			if dw > 1 or dh > 2 or dw < -1 or dh < -2:
				smooth = false
				_check(false, "board_size %d -> %d: %dx%d -> %dx%d is smooth" % [n - 1, n, prev.x, prev.y, s.x, s.y])
		prev = s
		var in_table: bool = false
		for i: int in SIZE_TABLE.size():
			var row: Array = SIZE_TABLE[i]
			if n >= int(row[0]) and n <= int(row[1]):
				in_table = true
				var allowed: Array = row[2]
				if not allowed.has(s):
					table_ok = false
					_check(false, "board_size(%d) = %dx%d is in the 6.1 range %d-%d" % [n, s.x, s.y, row[0], row[1]])
				seen_per_range[i][s] = true
		if not in_table and n > 1000:
			if s.x < 10 or s.x > 12 or s.y < 12 or s.y > 16:
				table_ok = false
				_check(false, "board_size(%d) = %dx%d is in the 1001+ pool 10x12..12x16" % [n, s.x, s.y])
		elif not in_table and n <= 5:
			if s.x > 5 or s.y > 5:
				table_ok = false
				_check(false, "board_size(%d) tutorial size <= 5x5" % n)
	_check(smooth, "board_size grows smoothly 1..2000 (at most +-1 column, +-2 rows per level)")
	_check(portrait, "board_size is portrait 1..2000")
	_check(table_ok, "board_size follows the 6.1 table 1..2000")
	for i: int in SIZE_TABLE.size():
		var allowed2: Array = SIZE_TABLE[i][2]
		# 701-1000 lists 11x14, but the tier cap (normal levels <= T8 use at most 10x13) removes it.
		var expected_sizes: int = allowed2.size() - (1 if int(SIZE_TABLE[i][0]) == 701 else 0)
		_check(seen_per_range[i].size() == expected_sizes,
				"range %d-%d uses %d of its sizes" % [SIZE_TABLE[i][0], SIZE_TABLE[i][1], expected_sizes])
	var too_big: bool = false
	var reaches_cap: bool = false
	for n: int in range(1001, 2001):
		var bs: Vector2i = LevelPlan.board_size(n)
		var cap: Vector2i = Vector2i(10, 13) if LevelPlan.target_tier(n) <= 8 else Vector2i(11, 14)
		if bs.x * bs.y > cap.x * cap.y:
			too_big = true
		if bs == Vector2i(11, 14):
			reaches_cap = true
	_check(not too_big, "1001+ boards respect the tier cap (T8 <= 10x13, T9 <= 11x14; 12x16 is for T10 finals)")
	_check(reaches_cap, "T9 levels reach 11x14")


func _test_target_tier() -> void:
	var points: Array[Vector2i] = [
		Vector2i(1, 1), Vector2i(6, 1), Vector2i(20, 1), Vector2i(50, 2), Vector2i(100, 3),
		Vector2i(200, 5), Vector2i(300, 6), Vector2i(500, 7), Vector2i(700, 8), Vector2i(2000, 9),
		Vector2i(10000, 9),
	]
	for pt: Vector2i in points:
		var t: int = LevelPlan.target_tier(pt.x)
		_check(t == pt.y, "target_tier(%d) == T%d (got T%d)" % [pt.x, pt.y, t])
	var mono: bool = true
	var max_t: int = 0
	var prev: int = LevelPlan.target_tier(1)
	for n: int in range(2, 5001):
		var t2: int = LevelPlan.target_tier(n)
		if t2 < prev or t2 > prev + 1:
			mono = false
		prev = t2
		max_t = maxi(max_t, t2)
	_check(mono, "target_tier never drops and rises one tier at a time 1..5000")
	_check(max_t == 9, "target_tier never reaches T10 (max T%d)" % max_t)


func _test_obstacles() -> void:
	var zero_before: bool = true
	for n: int in range(1, 56):
		if LevelPlan.obstacles(n) != 0:
			zero_before = false
	_check(zero_before, "obstacles == 0 for levels 1..55")
	var ok: bool = true
	var varies: Dictionary = {}
	for n: int in range(56, 2001):
		var o: int = LevelPlan.obstacles(n)
		var s: Vector2i = LevelPlan.board_size(n)
		var ideal: float = float(s.x * s.y) / 14.0
		if o < 1 or o > 6 or (o < 6 and absf(float(o) - ideal) > 1.6):
			ok = false
			_check(false, "obstacles(%d) = %d (board %dx%d, ~%.1f)" % [n, o, s.x, s.y, ideal])
		if n < 120:
			varies[o] = true
	_check(ok, "obstacles 56..2000 about playable/14, 1..6")
	_check(LevelPlan.obstacles(56) >= 1, "level 56 introduces obstacles")
	_check(varies.size() >= 2, "obstacle count varies by level")


func _test_kinds() -> void:
	# Day 27: v1.0 only uses the kinds of its shipped rooms (1-450); Bonus Nights keep them.
	var v10_ok: bool = true
	for n: int in range(451, 2001):
		for kind: Variant in LevelPlan.kinds(n).keys():
			if not (str(kind) in ["mystery", "box", "long"]):
				v10_ok = false
	_check(v10_ok, "v1.0: levels 451..2000 only use mystery, box and long")
	_check(LevelPlan.intro_key(456).is_empty() and LevelPlan.level_tag(456) != "intro", "v1.0: no twin intro at 456")
	_check(LevelPlan.is_kind_released("long") and not LevelPlan.is_kind_released("twin"), "is_kind_released")
	# The full table (later updates) is checked with the release limit switched off.
	LevelPlan.limit_kinds_to_release = false
	_test_kinds_full_table()
	LevelPlan.limit_kinds_to_release = true


func _test_kinds_full_table() -> void:
	var intros: Dictionary = {
		106: "mystery", 206: "box", 306: "long", 456: "twin", 556: "kitten",
		656: "grumpy", 756: "social", 856: "window", 956: "sleepy", 1056: "mirror",
	}
	for n: int in intros.keys():
		var k: Dictionary = LevelPlan.kinds(n)
		_check(k.size() == 1 and int(k.get(intros[n], 0)) == 1,
				"kinds(%d) == {%s: 1} (got %s)" % [n, intros[n], str(k)])
		_check(LevelPlan.intro_level(intros[n]) == n, "intro_level(%s) == %d" % [intros[n], n])
	var none_before: bool = true
	for n: int in range(1, 106):
		if not LevelPlan.kinds(n).is_empty():
			none_before = false
	_check(none_before, "no special kinds before level 106")

	var max_ok: bool = true
	var unlock_ok: bool = true
	var gs_ok: bool = true
	var gs_late: bool = false
	var none_count: int = 0
	var total: int = 0
	for n: int in range(106, 2001):
		var k2: Dictionary = LevelPlan.kinds(n)
		if k2 != LevelPlan.kinds(n):
			_check(false, "kinds(%d) deterministic" % n)
		if k2.size() > 3:
			max_ok = false
		for kind: Variant in k2.keys():
			var intro: int = LevelPlan.intro_level(str(kind))
			if intro == 0 or n < intro or int(k2[kind]) < 1:
				unlock_ok = false
				_check(false, "kinds(%d) uses %s only after its intro" % [n, str(kind)])
		if k2.has("grumpy") and k2.has("social"):
			if n < 900:
				gs_ok = false
			else:
				gs_late = true
		total += 1
		if k2.is_empty():
			none_count += 1
	_check(max_ok, "at most 3 special kinds per level")
	_check(unlock_ok, "kinds only after their intro level")
	_check(gs_ok, "grumpy and social together only at 900+")
	_check(gs_late, "grumpy and social do appear together after 900")
	var ratio: float = float(none_count) / float(total)
	_check(ratio > 0.4 and ratio < 0.6, "about half of levels 106..2000 have no special kind (%.2f)" % ratio)


func _test_params() -> void:
	var p: GenParams = LevelPlan.params(457, 3)
	var s: Vector2i = LevelPlan.board_size_for(457)
	_check(p.seed == LevelPlan.seed_for(457, 3), "params seed == seed_for")
	_check(p.width == s.x and p.height == s.y, "params size == board_size_for")
	_check(p.tier == clampi((LevelPlan.target_tier_q(457) + 2) / 4, 1, 10), "params tier == rounded target_tier_q")
	_check(p.obstacles == LevelPlan.obstacles(457), "params obstacles == obstacles()")
	_check(p.kinds == LevelPlan.kinds(457), "params kinds == kinds()")
	_check(p.id == "lvl_457", "params id lvl_457")
	_check(JSON.stringify(p.to_dict()) == JSON.stringify(LevelPlan.params(457, 3).to_dict()), "params deterministic")
	_check(LevelPlan.params(457, 0).seed != LevelPlan.params(457, 1).seed, "attempts give different seeds")


func _test_builder_determinism() -> void:
	for n: int in DETERMINISM_LEVELS:
		var a: LevelData = _build(n)
		var b: LevelData = LevelBuilder.build(n)
		_check(a != null and b != null, "build(%d) returns a level twice" % n)
		if a == null or b == null:
			continue
		_check(JSON.stringify(a.to_dict()) == JSON.stringify(b.to_dict()), "build(%d) twice gives identical to_dict" % n)


func _test_builder_spread() -> void:
	var levels: Array[int] = []
	for n: int in range(6, 61):
		levels.append(n)
	for n: int in range(100, 1101, 50):
		levels.append(n)
	var tier_hits: int = 0
	var count: int = 0
	var small_ms: int = 0
	var small_count: int = 0
	for n: int in levels:
		var lvl: LevelData = _build(n)
		if lvl == null:
			_check(false, "build(%d) returns a level" % n)
			continue
		count += 1
		var st: Dictionary = LevelBuilder.last_stats
		var target: int = clampi((LevelPlan.target_tier_q(n) + 2) / 4, 1, 10)
		var label: String = "lvl %d (%dx%d T%d target T%d)" % [n, lvl.width, lvl.height, lvl.tier, target]
		var ms: int = int(_build_ms.get(n, 0))
		print("INFO: %s built in %d ms, %d attempts%s" % [label, ms, int(st.get("attempts", 0)),
				" (fallback)" if bool(st.get("fallback", false)) else ""])
		if n <= 300:
			small_ms += ms
			small_count += 1
		_check(lvl.id == "lvl_%d" % n, "%s id" % label)
		var size: Vector2i = LevelPlan.board_size_for(n)
		_check(lvl.width == size.x and lvl.height == size.y, "%s size == board_size_for" % label)
		var errors: PackedStringArray = lvl.validate()
		_check(errors.is_empty(), "%s validate() %s" % [label, str(errors)])
		var sols: int = Solver.count_solutions(lvl, 2)
		_check(sols == 1, "%s unique (count=%d)" % [label, sols])
		var m: Dictionary = Difficulty.measure(lvl)
		_check(bool(m.get("solvable", false)), "%s logic-solvable" % label)
		if target < LevelBuilder.LOOKAHEAD_MIN_TIER:
			_check(not bool(m.get("lookahead", false)), "%s needs no lookahead (target < T7)" % label)
		_check(int(m.get("tier", 0)) == lvl.tier, "%s stored tier == measured tier" % label)
		var codes: PackedStringArray = BoringFilter.reasons(lvl)
		_check(codes.is_empty(), "%s not boring %s" % [label, str(codes)])
		# Tiny boards cannot reach the sawtooth's harder targets (a 5x5 peak) - allow 2 there.
		var tol: int = 2 if lvl.width * lvl.height <= 36 else 1
		_check(absi(lvl.tier - target) <= tol, "%s tier within +-%d of target" % [label, tol])
		if lvl.tier == target:
			tier_hits += 1
		if not bool(st.get("fallback", false)):
			var plan_p: GenParams = LevelPlan.params(n)
			_check(_count_obstacles(lvl) == plan_p.obstacles, "%s obstacles == plan (%d)" % [label, plan_p.obstacles])
			_check(_kinds_of(lvl) == _expected_cats(plan_p.kinds),
					"%s kinds %s == plan %s" % [label, str(_kinds_of(lvl)), str(plan_p.kinds)])
	if count > 0:
		print("INFO: spread tier match %d / %d (%.0f%%)" % [tier_hits, count, 100.0 * tier_hits / count])
	if small_count > 0:
		var avg: int = small_ms / small_count
		print("INFO: average build time for n <= 300: %d ms over %d builds (target %d ms)" % [avg, small_count, BUILD_TARGET_MS])
		_check(avg <= BUILD_TARGET_MS * 2, "average build time n <= 300 within 2x target (%d ms)" % avg)


func _test_intro_builds() -> void:
	for n: int in INTRO_BUILDS:
		var lvl: LevelData = _build(n)
		if lvl == null:
			_check(false, "intro build(%d) returns a level" % n)
			continue
		var expected: Dictionary = _expected_cats(LevelPlan.kinds(n))
		print("INFO: intro lvl %d built in %d ms, kinds %s" % [n, int(_build_ms.get(n, 0)), str(_kinds_of(lvl))])
		_check(_kinds_of(lvl) == expected, "intro level %d contains exactly %s (got %s)" % [n, str(expected), str(_kinds_of(lvl))])


func _test_repository_cache() -> void:
	LevelRepository.clear_cache()
	var n: int = LevelRepository.handmade_count() + 1
	var path: String = LevelRepository.cache_path(n)
	_check(not FileAccess.file_exists(path), "clear_cache removes cached level %d" % n)
	_check(LevelRepository.load_level(1) != null and LevelRepository.load_level(1).id == "handmade_001",
			"load_level(1) is handmade")
	_check(not FileAccess.file_exists(LevelRepository.cache_path(1)), "handmade levels are not cached")

	var t0: int = Time.get_ticks_msec()
	var first: LevelData = LevelRepository.load_level(n)
	var build_ms: int = Time.get_ticks_msec() - t0
	_check(first != null and first.id == "lvl_%d" % n, "load_level(%d) builds lvl_%d" % [n, n])
	_check(FileAccess.file_exists(path), "load_level(%d) writes %s" % [n, path])
	_check(path.begins_with("user://levels/v%d/" % LevelPlan.VERSION), "cache path is versioned (%s)" % path)
	var built: LevelData = LevelBuilder.build(n)
	if first != null and built != null:
		_check(JSON.stringify(first.to_dict()) == JSON.stringify(built.to_dict()), "cached level == LevelBuilder.build(%d)" % n)
	t0 = Time.get_ticks_msec()
	var second: LevelData = LevelRepository.load_level(n)
	var cache_ms: int = Time.get_ticks_msec() - t0
	print("INFO: level %d build+cache %d ms, cached load %d ms" % [n, build_ms, cache_ms])
	if first != null and second != null:
		_check(JSON.stringify(first.to_dict()) == JSON.stringify(second.to_dict()), "cached load round trip identical")
	var cached: LevelData = LevelRepository.load_cached(n)
	_check(cached != null, "load_cached(%d) finds the file" % n)

	# A broken cache file is ignored and rebuilt.
	var f: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if f != null:
		f.store_string("{ not json")
		f.close()
	_check(LevelRepository.load_cached(n) == null, "corrupt cache file is ignored")
	var rebuilt: LevelData = LevelRepository.load_level(n)
	if first != null and rebuilt != null:
		_check(JSON.stringify(first.to_dict()) == JSON.stringify(rebuilt.to_dict()), "corrupt cache rebuilt to the same level")
	_check(LevelRepository.load_cached(n) != null, "rebuilt level cached again")

	LevelRepository.clear_cache()
	_check(not FileAccess.file_exists(path), "clear_cache removes the cache file")
	_check(not FileAccess.file_exists(LevelRepository.cache_dir() + "%d.json.tmp" % n), "no temp file left")


func _build(n: int) -> LevelData:
	if _built.has(n):
		return _built[n]
	var t0: int = Time.get_ticks_msec()
	var lvl: LevelData = LevelBuilder.build(n)
	_build_ms[n] = Time.get_ticks_msec() - t0
	_built[n] = lvl
	return lvl


func _count_obstacles(lvl: LevelData) -> int:
	var count: int = 0
	for v: int in lvl.cells:
		if v == LevelData.CELL_OBSTACLE:
			count += 1
	return count


## Special-kind cat counts of a level: kind name -> cats.
func _kinds_of(lvl: LevelData) -> Dictionary:
	var out: Dictionary = {}
	for c: CatData in lvl.cats:
		if c.kind == CatData.Kind.NORMAL:
			continue
		var k: String = c.kind_name()
		if c.kind == CatData.Kind.MOTHER:
			k = "kitten" # a kitten pair = one kitten + one mother
		out[k] = int(out.get(k, 0)) + 1
	return out


## GenParams.kinds -> expected cat counts (twin/mirror/kitten are pairs).
func _expected_cats(kinds: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for k: Variant in kinds.keys():
		var key: String = str(k)
		var count: int = int(kinds[k])
		if key == "twin" or key == "mirror" or key == "kitten":
			count *= 2
		if count > 0:
			out[key] = count
	return out


func _check(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
		print("PASS: %s" % label)
	else:
		_failed += 1
		print("FAIL: %s" % label)
