extends SceneTree
## Day 13: level rhythm (tags, sawtooth offsets, sizes), shapes, help-aware building and cache names.
## Run: godot --headless --path . --script res://tests/test_rhythm.gd

var _passed: int = 0
var _failed: int = 0


func _initialize() -> void:
	_test_tags()
	_test_offsets()
	_test_sizes()
	_test_shapes()
	_test_builds()
	_test_cache_names()
	print("Rhythm tests finished: %d passed, %d failed" % [_passed, _failed])
	quit(1 if _failed > 0 else 0)


func _test_tags() -> void:
	for n: int in range(1, 6):
		_check(LevelPlan.level_tag(n) == "", "tutorial level %d has no tag" % n)
	var expect: Dictionary = {9: "peak", 10: "big_bed", 15: "breath", 19: "peak", 20: "big_bed", 50: "finale",
		56: "intro", 57: "intro", 58: "intro", 59: "peak", 60: "big_bed", 100: "finale", 106: "intro",
		500: "finale", 501: "", 1000: "finale", 1056: ""}   # Day 27: v1.0 has no kind intros after 450
	for n: int in expect.keys():
		_check(LevelPlan.level_tag(n) == str(expect[n]), "level_tag(%d) == %s (got %s)" % [n, expect[n], LevelPlan.level_tag(n)])
	var counts: Dictionary = {}
	for n: int in range(101, 151):
		var t: String = LevelPlan.level_tag(n)
		counts[t] = int(counts.get(t, 0)) + 1
	_check(int(counts.get("big_bed", 0)) == 4 and int(counts.get("finale", 0)) == 1, "room 3 has 4 Big Beds and 1 finale")


func _test_offsets() -> void:
	_check(LevelPlan.tier_offset_quarters(15) == -4, "breath is one tier easier")
	_check(LevelPlan.tier_offset_quarters(19) == 6, "peak is 1.5 tiers harder")
	_check(LevelPlan.tier_offset_quarters(106) == -6, "intro is 1.5 tiers easier")
	_check(LevelPlan.tier_offset_quarters(107) == -2 and LevelPlan.tier_offset_quarters(108) == -2, "two levels after intro half a tier easier")
	_check(LevelPlan.tier_offset_quarters(100) == 4, "finale one tier harder")
	_check(LevelPlan.target_tier_q(6) == 4, "level 6 targets T1")
	_check(LevelPlan.target_tier_q(15) == 4, "never below T1")
	_check(LevelPlan.target_tier_q(400, -4) == LevelPlan.target_tier_q(400) - 4, "help -4 is one tier easier")
	_check(LevelPlan.target_tier_q(400, 9) == LevelPlan.target_tier_q(400) + 3, "help clamps at +3")
	_check(LevelPlan.target_tier_q(1999, 3) <= 36, "regular levels never above T9")
	_check(LevelPlan.target_tier_q(2000, 3) <= 40, "finals may reach T10")


func _test_sizes() -> void:
	_check(LevelPlan.board_size_for(20) == LevelPlan.board_size(20) + Vector2i(0, 2), "Big Bed is two rows taller")
	var b15: Vector2i = LevelPlan.board_size(15)
	var s15: Vector2i = LevelPlan.board_size_for(15)
	_check(s15.x * s15.y < b15.x * b15.y, "breath board is smaller")
	var f100: Vector2i = LevelPlan.board_size_for(100)
	var biggest: int = 0
	for k: int in range(51, 100):
		var s: Vector2i = LevelPlan.board_size(k)
		biggest = maxi(biggest, s.x * s.y)
	_check(f100.x * f100.y > biggest, "finale is bigger than every regular board of its room")
	_check(LevelPlan.shape_for(50) == "", "first room finale stays rectangular")
	_check(LevelPlan.shape_for(100) != "", "later finals are shaped")
	_check(LevelPlan.shape_for(99) == "" and LevelPlan.shape_for(449) == "", "no regular shaped boards before 501")
	var shaped: int = 0
	for n: int in range(501, 801):
		if LevelPlan.level_tag(n) == "" and LevelPlan.shape_for(n) != "":
			shaped += 1
	_check(shaped > 20 and shaped < 80, "from 501 about 1 in 6 regular levels is shaped (%d / ~220)" % shaped)


func _test_shapes() -> void:
	for size: Vector2i in [Vector2i(8, 10), Vector2i(10, 12), Vector2i(12, 16)]:
		for name: String in ShapeLibrary.NAMES:
			var rows: PackedStringArray = ShapeLibrary.mask(name, size.x, size.y)
			var label: String = "%s %dx%d" % [name, size.x, size.y]
			_check(rows.size() == size.y and rows[0].length() == size.x, "%s mask size" % label)
			var fill: float = ShapeLibrary.fill_ratio(rows)
			_check(fill >= ShapeLibrary.MIN_FILL - 0.001 and fill < 1.0, "%s fill %.2f in [%.2f, 1)" % [label, fill, ShapeLibrary.MIN_FILL])
			_check(_min_neighbours(rows) >= 2, "%s every playable cell has 2+ playable neighbours" % label)
			_check(_connected(rows), "%s is one 4-connected piece" % label)
			_check(ShapeLibrary.mask(name, size.x, size.y) == rows, "%s deterministic" % label)
	for room: int in 24:
		_check(not ShapeLibrary.room_shapes(room).is_empty(), "room %d has shapes" % room)


func _test_builds() -> void:
	for n: int in [10, 15, 19, 50, 100, 106]:
		var lvl: LevelData = LevelBuilder.build(n)
		var label: String = "build(%d)" % n
		if not _valid(lvl, label):
			continue
		_check(lvl.tag == LevelPlan.level_tag(n), "%s tag %s" % [label, lvl.tag])
		var size: Vector2i = LevelPlan.board_size_for(n)
		_check(lvl.width == size.x and lvl.height == size.y, "%s size" % label)
		if LevelPlan.shape_for(n) != "":
			var voids: int = 0
			for c: int in lvl.cells:
				if c == LevelData.CELL_VOID:
					voids += 1
			_check(voids > 0, "%s shaped board has void cells" % label)
	var a: LevelData = LevelBuilder.build(120, 0)
	var b: LevelData = LevelBuilder.build(120, 0)
	_check(a != null and b != null and JSON.stringify(a.to_dict()) == JSON.stringify(b.to_dict()), "same n + help gives the same level")
	var scores: Array[float] = []
	for h: int in [-4, 0, 3]:
		var lvl: LevelData = LevelBuilder.build(260, h)
		if _valid(lvl, "build(260, %d)" % h):
			scores.append(float(Difficulty.measure(lvl)["score"]))
	if scores.size() == 3:
		_check(scores[0] < scores[2], "help -4 scores lower than help +3 (%.1f < %.1f)" % [scores[0], scores[2]])
		print("INFO: level 260 scores for help -4/0/+3: %s" % str(scores))


func _test_cache_names() -> void:
	_check(LevelRepository.cache_path(42).ends_with("/42_h0.json"), "cache name for help 0")
	_check(LevelRepository.cache_path(42, -3).ends_with("/42_h-3.json"), "cache name includes help")
	_check(LevelRepository.cache_dir().ends_with("v%d/" % LevelPlan.VERSION), "cache dir by mapping version")


func _valid(lvl: LevelData, label: String) -> bool:
	if lvl == null:
		_check(false, "%s built" % label)
		return false
	var errors: PackedStringArray = lvl.validate()
	_check(errors.is_empty(), "%s valid %s" % [label, str(errors)])
	_check(Solver.count_solutions(lvl, 2) == 1, "%s unique" % label)
	_check(bool(Difficulty.measure(lvl)["solvable"]), "%s logic-solvable" % label)
	return errors.is_empty()


func _min_neighbours(rows: PackedStringArray) -> int:
	var h: int = rows.size()
	var w: int = rows[0].length()
	var best: int = 4
	for y: int in h:
		for x: int in w:
			if rows[y][x] != ".":
				continue
			var n: int = 0
			for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var p: Vector2i = Vector2i(x, y) + d
				if p.x >= 0 and p.y >= 0 and p.x < w and p.y < h and rows[p.y][p.x] == ".":
					n += 1
			best = mini(best, n)
	return best


func _connected(rows: PackedStringArray) -> bool:
	var cells: PackedByteArray = PackedByteArray()
	for r: String in rows:
		for ch: String in r:
			cells.append(LevelData.CELL_EMPTY if ch == "." else LevelData.CELL_VOID)
	return BoardMask.playable_connected(rows[0].length(), rows.size(), cells)


func _check(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		print("FAIL: " + label)
