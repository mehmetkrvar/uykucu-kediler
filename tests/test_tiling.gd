extends SceneTree

const BoardMaskScript = preload("res://scripts/core/board_mask.gd")
const TilingScript = preload("res://scripts/core/tiling.gd")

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
	_test_board_mask_connectivity()
	_test_board_mask_make_cells()
	_test_partition_200_boards()
	_test_partition_area_bounds_and_invalid()
	_test_partition_pre_rects()
	_test_partition_determinism()
	_test_carve_mirror_pair()
	_test_neighbours_and_window()
	_test_timing_12x16()
	print("Tiling tests finished: %d passed, %d failed" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


# ---------------------------------------------------------------------------
# 1) BoardMask.is_connected unit tests
# ---------------------------------------------------------------------------

func _test_board_mask_connectivity() -> void:
	var open_4x4: PackedByteArray = _cells_from_rows(PackedStringArray([
		"....",
		"....",
		"....",
		"....",
	]))
	_check(BoardMaskScript.playable_connected(4, 4, open_4x4), "is_connected true on open 4x4")

	var connected_obs: PackedByteArray = _cells_from_rows(PackedStringArray([
		"....",
		".#..",
		"..#.",
		"....",
	]))
	_check(BoardMaskScript.playable_connected(4, 4, connected_obs), "is_connected true with diagonal obstacles keeping path")

	var split_board: PackedByteArray = _cells_from_rows(PackedStringArray([
		"..#.",
		"..#.",
		"..#.",
		"..#.",
	]))
	_check(not BoardMaskScript.playable_connected(4, 4, split_board), "is_connected false when board is split in two")

	var isolated_corner: PackedByteArray = _cells_from_rows(PackedStringArray([
		".#..",
		"#...",
		"....",
		"....",
	]))
	_check(not BoardMaskScript.playable_connected(4, 4, isolated_corner), "is_connected false when corner cell is isolated")

	var single_cell: PackedByteArray = _cells_from_rows(PackedStringArray([
		"___",
		"_._",
		"___",
	]))
	_check(BoardMaskScript.playable_connected(3, 3, single_cell), "is_connected true for single playable cell")

	var all_void: PackedByteArray = _cells_from_rows(PackedStringArray([
		"___",
		"___",
		"___",
	]))
	_check(not BoardMaskScript.playable_connected(3, 3, all_void), "is_connected false when zero playable cells")
	_check(not BoardMaskScript.playable_connected(0, 3, PackedByteArray()), "is_connected false for zero width")
	_check(not BoardMaskScript.playable_connected(4, 4, PackedByteArray([0, 0, 0])), "is_connected false for mismatched cells size")


# ---------------------------------------------------------------------------
# 2) BoardMask.make_cells obstacle rules and determinism
# ---------------------------------------------------------------------------

func _test_board_mask_make_cells() -> void:
	var configs: Array[Dictionary] = [
		{"w": 3, "h": 3, "obs": 1, "mask": -1},
		{"w": 4, "h": 4, "obs": 1, "mask": -1},
		{"w": 4, "h": 4, "obs": 2, "mask": -1},
		{"w": 4, "h": 4, "obs": 1, "mask": 0},
		{"w": 5, "h": 5, "obs": 3, "mask": -1},
		{"w": 5, "h": 5, "obs": 5, "mask": -1},
		{"w": 5, "h": 5, "obs": 2, "mask": 0},
		{"w": 5, "h": 5, "obs": 2, "mask": 1},
		{"w": 5, "h": 5, "obs": 2, "mask": 2},
		{"w": 6, "h": 6, "obs": 4, "mask": -1},
		{"w": 6, "h": 6, "obs": 3, "mask": 3},
		{"w": 6, "h": 7, "obs": 4, "mask": -1},
		{"w": 7, "h": 7, "obs": 5, "mask": -1},
		{"w": 7, "h": 7, "obs": 4, "mask": 0},
		{"w": 8, "h": 8, "obs": 6, "mask": -1},
		{"w": 8, "h": 10, "obs": 7, "mask": 1},
		{"w": 9, "h": 12, "obs": 8, "mask": 2},
		{"w": 10, "h": 10, "obs": 9, "mask": 3},
		{"w": 12, "h": 16, "obs": 12, "mask": -1},
		{"w": 12, "h": 16, "obs": 10, "mask": 0},
	]

	var all_generated: bool = true
	var all_counts_exact: bool = true
	var no_adjacent_obs: bool = true
	var small_border_clean: bool = true
	var no_isolated_cells: bool = true
	var all_connected: bool = true
	var void_masks_respected: bool = true
	var large_saw_border_obs: bool = false
	var first_error: String = ""

	for ci: int in range(configs.size()):
		var cfg: Dictionary = configs[ci]
		var w: int = int(cfg["w"])
		var h: int = int(cfg["h"])
		var obs: int = int(cfg["obs"])
		var mask_style: int = int(cfg["mask"])
		var mask_rows: PackedStringArray = _make_void_mask(w, h, mask_style) if mask_style >= 0 else PackedStringArray()

		for rep: int in range(3):
			var rng: RandomNumberGenerator = RandomNumberGenerator.new()
			rng.seed = 10000 + ci * 97 + rep * 31
			var cells: PackedByteArray = BoardMaskScript.make_cells(w, h, mask_rows, obs, rng)
			if cells.size() != w * h:
				all_generated = false
				if first_error.is_empty():
					first_error = "make_cells returned empty on %dx%d obs=%d mask=%d" % [w, h, obs, mask_style]
				continue

			var found_obs: int = 0
			var is_small: bool = (w < 7 or h < 7)
			for y: int in range(h):
				for x: int in range(w):
					var idx: int = y * w + x
					var v: int = cells[idx]
					if not mask_rows.is_empty():
						var expected_ch: String = mask_rows[y].substr(x, 1)
						if expected_ch == "_" and v != LevelData.CELL_VOID:
							void_masks_respected = false
						if expected_ch == "." and v == LevelData.CELL_VOID:
							void_masks_respected = false
					elif v == LevelData.CELL_VOID:
						void_masks_respected = false

					if v == LevelData.CELL_OBSTACLE:
						found_obs += 1
						var on_border: bool = (x == 0 or x == w - 1 or y == 0 or y == h - 1)
						if is_small and on_border:
							small_border_clean = false
						if not is_small and on_border:
							large_saw_border_obs = true
						if x + 1 < w and cells[idx + 1] == LevelData.CELL_OBSTACLE:
							no_adjacent_obs = false
						if y + 1 < h and cells[idx + w] == LevelData.CELL_OBSTACLE:
							no_adjacent_obs = false
					elif v == LevelData.CELL_EMPTY:
						var nb: int = 0
						if x > 0 and cells[idx - 1] == LevelData.CELL_EMPTY:
							nb += 1
						if x + 1 < w and cells[idx + 1] == LevelData.CELL_EMPTY:
							nb += 1
						if y > 0 and cells[idx - w] == LevelData.CELL_EMPTY:
							nb += 1
						if y + 1 < h and cells[idx + w] == LevelData.CELL_EMPTY:
							nb += 1
						if nb == 0:
							no_isolated_cells = false

			if found_obs != obs:
				all_counts_exact = false
			if not BoardMaskScript.playable_connected(w, h, cells):
				all_connected = false

	_check(all_generated, "make_cells succeeded on all 60 obstacle/mask test boards%s" % ("" if first_error.is_empty() else " (" + first_error + ")"))
	_check(all_counts_exact, "make_cells places exact requested obstacle count")
	_check(no_adjacent_obs, "make_cells never places 4-adjacent obstacles")
	_check(small_border_clean, "make_cells never places obstacles on outer border of small boards (< 7x7)")
	_check(large_saw_border_obs, "make_cells allows border obstacles on boards >= 7x7")
	_check(no_isolated_cells, "make_cells never leaves any playable cell with 0 playable neighbours")
	_check(all_connected, "make_cells keeps playable cells 4-connected")
	_check(void_masks_respected, "make_cells respects void mask verbatim and never puts obstacles on void")

	# Failure / invalid input cases
	var fail_rng: RandomNumberGenerator = RandomNumberGenerator.new()
	fail_rng.seed = 42
	_check(BoardMaskScript.make_cells(0, 5, PackedStringArray(), 0, fail_rng).is_empty(), "make_cells rejects zero width")
	_check(BoardMaskScript.make_cells(5, 5, PackedStringArray(), -1, fail_rng).is_empty(), "make_cells rejects negative obstacles")
	_check(BoardMaskScript.make_cells(2, 2, PackedStringArray(), 1, fail_rng).is_empty(), "make_cells rejects 1 obstacle on 2x2 (no interior)")
	_check(BoardMaskScript.make_cells(3, 3, PackedStringArray(), 2, fail_rng).is_empty(), "make_cells rejects 2 obstacles on 3x3 (only 1 interior cell)")
	_check(BoardMaskScript.make_cells(4, 4, PackedStringArray(), 3, fail_rng).is_empty(), "make_cells rejects 3 obstacles on 4x4 (max 2 non-adjacent interior)")
	var bad_mask: PackedStringArray = PackedStringArray([".._.", ".._.", ".._.", ".._."])
	_check(BoardMaskScript.make_cells(4, 4, bad_mask, 0, fail_rng).is_empty(), "make_cells rejects disconnected void mask")
	var ragged_mask: PackedStringArray = PackedStringArray(["...", "..", "..."])
	_check(BoardMaskScript.make_cells(3, 3, ragged_mask, 0, fail_rng).is_empty(), "make_cells rejects ragged void mask")
	var unknown_char_mask: PackedStringArray = PackedStringArray(["...", ".?.", "..."])
	_check(BoardMaskScript.make_cells(3, 3, unknown_char_mask, 0, fail_rng).is_empty(), "make_cells rejects unknown character in void mask")

	# Determinism
	var mask_det: PackedStringArray = _make_void_mask(8, 8, 0)
	var rng_a: RandomNumberGenerator = RandomNumberGenerator.new()
	rng_a.seed = 987654
	var cells_a: PackedByteArray = BoardMaskScript.make_cells(8, 8, mask_det, 6, rng_a)
	var rng_b: RandomNumberGenerator = RandomNumberGenerator.new()
	rng_b.seed = 987654
	var cells_b: PackedByteArray = BoardMaskScript.make_cells(8, 8, mask_det, 6, rng_b)
	var rng_c: RandomNumberGenerator = RandomNumberGenerator.new()
	rng_c.seed = 987655
	var cells_c: PackedByteArray = BoardMaskScript.make_cells(8, 8, mask_det, 6, rng_c)
	_check(not cells_a.is_empty() and cells_a == cells_b, "make_cells is deterministic for the same seed")
	_check(not cells_c.is_empty() and cells_a != cells_c, "make_cells varies across different seeds")


# ---------------------------------------------------------------------------
# 3) Tiling.partition on 200 seeded boards (3x3..12x16), histogram & 1-cell share
# ---------------------------------------------------------------------------

func _test_partition_200_boards() -> void:
	var sizes: Array[Vector2i] = [
		Vector2i(3, 3),
		Vector2i(4, 4),
		Vector2i(4, 5),
		Vector2i(5, 5),
		Vector2i(5, 6),
		Vector2i(6, 6),
		Vector2i(6, 7),
		Vector2i(6, 8),
		Vector2i(7, 7),
		Vector2i(7, 9),
		Vector2i(8, 8),
		Vector2i(8, 10),
		Vector2i(9, 9),
		Vector2i(9, 12),
		Vector2i(10, 10),
		Vector2i(10, 12),
		Vector2i(11, 14),
		Vector2i(12, 12),
		Vector2i(12, 16),
	]

	var board_count: int = 200
	var all_masks_ok: bool = true
	var all_exact_cover: bool = true
	var all_area_bounds_ok: bool = true
	var first_fail: String = ""

	var hist: PackedInt32Array = PackedInt32Array()
	hist.resize(13)
	hist.fill(0)
	var total_rects: int = 0
	var area_ge4_total: int = 0
	var area_ge4_chunky: int = 0
	var thin_strip_count: int = 0

	for bi: int in range(board_count):
		var sz: Vector2i = sizes[bi % sizes.size()]
		var w: int = sz.x
		var h: int = sz.y
		var mode: int = bi % 4
		# mode 0: open, mode 1: obstacles only, mode 2: void mask only, mode 3: void mask + obstacles
		var use_obs: bool = (mode == 1 or mode == 3)
		var use_mask: bool = (mode == 2 or mode == 3) and w >= 5 and h >= 5

		var mask_rows: PackedStringArray = PackedStringArray()
		if use_mask:
			@warning_ignore("integer_division")
			var style_idx: int = bi / 4
			var style: int = style_idx % (4 if (w >= 6 and h >= 6) else 3)
			mask_rows = _make_void_mask(w, h, style)

		var obs: int = 0
		if use_obs:
			if w <= 3 or h <= 3:
				obs = 1
			elif w <= 4 or h <= 4:
				obs = 1
			elif w <= 5 or h <= 5:
				obs = 1 + (bi % 2)
			elif w <= 6 or h <= 6:
				obs = 1 + (bi % 3)
			else:
				@warning_ignore("integer_division")
				var max_o: int = mini(8, (w * h) / 18)
				obs = 2 + (bi % maxi(1, max_o - 1))

		var rng: RandomNumberGenerator = RandomNumberGenerator.new()
		rng.seed = 20260601 + bi * 131
		var cells: PackedByteArray = BoardMaskScript.make_cells(w, h, mask_rows, obs, rng)
		if cells.size() != w * h:
			all_masks_ok = false
			if first_fail.is_empty():
				first_fail = "board %d (%dx%d obs=%d mask=%s) make_cells failed" % [bi, w, h, obs, str(use_mask)]
			continue

		var min_a: int = 1
		var max_a: int = 9
		var rects: Array[Rect2i] = TilingScript.partition(w, h, cells, rng, min_a, max_a)
		var err: String = _verify_exact_cover(w, h, cells, rects)
		if not err.is_empty():
			all_exact_cover = false
			if first_fail.is_empty():
				first_fail = "board %d (%dx%d obs=%d mask=%s): %s" % [bi, w, h, obs, str(use_mask), err]
			continue

		for r: Rect2i in rects:
			var area: int = r.size.x * r.size.y
			if area < min_a or area > max_a:
				all_area_bounds_ok = false
			total_rects += 1
			if area < hist.size():
				hist[area] += 1
			var min_s: int = mini(r.size.x, r.size.y)
			if area >= 4:
				area_ge4_total += 1
				if min_s >= 2:
					area_ge4_chunky += 1
			if min_s == 1 and area >= 3:
				thin_strip_count += 1

	_check(all_masks_ok, "Generated all %d test boards (3x3..12x16 with/without obstacles & void masks)" % board_count)
	_check(
		all_exact_cover,
		"partition covers every playable cell exactly once on all %d seeded boards%s"
		% [board_count, "" if first_fail.is_empty() else " (" + first_fail + ")"]
	)
	_check(all_area_bounds_ok, "partition respects min_area=1..max_area=9 across all %d boards" % board_count)

	# Print area histogram
	var parts: PackedStringArray = PackedStringArray()
	var distinct_areas: int = 0
	var count_2_to_6: int = 0
	var count_7_to_9: int = 0
	for a: int in range(1, 10):
		var c: int = hist[a]
		if c > 0:
			distinct_areas += 1
		if a >= 2 and a <= 6:
			count_2_to_6 += c
		elif a >= 7 and a <= 9:
			count_7_to_9 += c
		var pct: float = (100.0 * float(c) / float(maxi(1, total_rects)))
		parts.append("%d:%d(%.1f%%)" % [a, c, pct])
	print("INFO: Area histogram (%d boards, %d rects): %s" % [board_count, total_rects, " ".join(parts)])

	var share_1: float = float(hist[1]) / float(maxi(1, total_rects))
	var share_2_6: float = float(count_2_to_6) / float(maxi(1, total_rects))
	var share_7_9: float = float(count_7_to_9) / float(maxi(1, total_rects))
	var chunky_ge4_share: float = float(area_ge4_chunky) / float(maxi(1, area_ge4_total))
	var thin_share: float = float(thin_strip_count) / float(maxi(1, total_rects))
	print(
		"INFO: Mix stats: 1-cell=%.2f%%, 2..6=%.1f%%, 7..9=%.1f%%, chunky(area>=4)=%.1f%%, thin(min=1,area>=3)=%.1f%%"
		% [share_1 * 100.0, share_2_6 * 100.0, share_7_9 * 100.0, chunky_ge4_share * 100.0, thin_share * 100.0]
	)

	_check(distinct_areas >= 6, "Healthy mix: at least 6 distinct areas present (got %d)" % distinct_areas)
	_check(share_2_6 >= 0.55, "Healthy mix: areas 2..6 are common (%.1f%% >= 55%%)" % (share_2_6 * 100.0))
	_check(share_7_9 >= 0.05, "Healthy mix: larger areas 7..9 appear occasionally (%.1f%% >= 5%%)" % (share_7_9 * 100.0))
	_check(share_1 <= 0.06, "1-cell share is low (%.2f%% <= 6%%)" % (share_1 * 100.0))
	_check(chunky_ge4_share >= 0.70, "Avoids long thin strips: area>=4 prefers min side >= 2 (%.1f%% >= 70%%)" % (chunky_ge4_share * 100.0))


# ---------------------------------------------------------------------------
# 4) Strict min_area / max_area enforcement and impossible/invalid cases
# ---------------------------------------------------------------------------

func _test_partition_area_bounds_and_invalid() -> void:
	# min_area = 2, max_area = 6 across 20 varied boards
	var all_2_6_ok: bool = true
	var detail_2_6: String = ""
	var sizes_2_6: Array[Vector2i] = [
		Vector2i(4, 4), Vector2i(5, 5), Vector2i(6, 6), Vector2i(7, 7),
		Vector2i(8, 8), Vector2i(8, 10), Vector2i(10, 10), Vector2i(10, 12),
	]
	for i: int in range(20):
		var sz: Vector2i = sizes_2_6[i % sizes_2_6.size()]
		var rng: RandomNumberGenerator = RandomNumberGenerator.new()
		rng.seed = 30000 + i * 73
		var mask_rows: PackedStringArray = _make_void_mask(sz.x, sz.y, 0) if (i % 3 == 1 and sz.x >= 5) else PackedStringArray()
		var obs: int = 2 if (i % 3 == 2 and sz.x >= 6) else 0
		var cells: PackedByteArray = BoardMaskScript.make_cells(sz.x, sz.y, mask_rows, obs, rng)
		var rects: Array[Rect2i] = TilingScript.partition(sz.x, sz.y, cells, rng, 2, 6)
		var err: String = _verify_exact_cover(sz.x, sz.y, cells, rects)
		if not err.is_empty():
			all_2_6_ok = false
			if detail_2_6.is_empty():
				detail_2_6 = "idx=%d %dx%d: %s" % [i, sz.x, sz.y, err]
			continue
		for r: Rect2i in rects:
			var a: int = r.size.x * r.size.y
			if a < 2 or a > 6:
				all_2_6_ok = false
				if detail_2_6.is_empty():
					detail_2_6 = "idx=%d area %d outside 2..6" % [i, a]
	_check(all_2_6_ok, "partition respects min_area=2, max_area=6 on 20 boards%s" % ("" if detail_2_6.is_empty() else " (" + detail_2_6 + ")"))

	# min_area = 3, max_area = 9 on boards whose cell counts are multiples of 3
	var all_3_9_ok: bool = true
	var sizes_3_9: Array[Vector2i] = [Vector2i(6, 6), Vector2i(6, 9), Vector2i(9, 9), Vector2i(9, 12)]
	for i: int in range(8):
		var sz: Vector2i = sizes_3_9[i % sizes_3_9.size()]
		var rng: RandomNumberGenerator = RandomNumberGenerator.new()
		rng.seed = 35000 + i * 41
		var cells: PackedByteArray = BoardMaskScript.make_cells(sz.x, sz.y, PackedStringArray(), 0, rng)
		var rects: Array[Rect2i] = TilingScript.partition(sz.x, sz.y, cells, rng, 3, 9)
		if not _verify_exact_cover(sz.x, sz.y, cells, rects).is_empty():
			all_3_9_ok = false
			continue
		for r: Rect2i in rects:
			var a: int = r.size.x * r.size.y
			if a < 3 or a > 9:
				all_3_9_ok = false
	_check(all_3_9_ok, "partition respects min_area=3, max_area=9 on 8 boards")

	# min_area = 4, max_area = 12
	var all_4_12_ok: bool = true
	var sizes_4_12: Array[Vector2i] = [Vector2i(8, 8), Vector2i(8, 12), Vector2i(12, 12)]
	for i: int in range(6):
		var sz: Vector2i = sizes_4_12[i % sizes_4_12.size()]
		var rng: RandomNumberGenerator = RandomNumberGenerator.new()
		rng.seed = 36000 + i * 53
		var cells: PackedByteArray = BoardMaskScript.make_cells(sz.x, sz.y, PackedStringArray(), 0, rng)
		var rects: Array[Rect2i] = TilingScript.partition(sz.x, sz.y, cells, rng, 4, 12)
		if not _verify_exact_cover(sz.x, sz.y, cells, rects).is_empty():
			all_4_12_ok = false
			continue
		for r: Rect2i in rects:
			var a: int = r.size.x * r.size.y
			if a < 4 or a > 12:
				all_4_12_ok = false
	_check(all_4_12_ok, "partition respects min_area=4, max_area=12 on 6 boards")

	# Exact 1..1 and 2..2 cases
	var rng_eq: RandomNumberGenerator = RandomNumberGenerator.new()
	rng_eq.seed = 37001
	var cells_4x4_obs: PackedByteArray = BoardMaskScript.make_cells(4, 4, PackedStringArray(), 1, rng_eq)
	var ones_rects: Array[Rect2i] = TilingScript.partition(4, 4, cells_4x4_obs, rng_eq, 1, 1)
	_check(
		ones_rects.size() == 15 and _verify_exact_cover(4, 4, cells_4x4_obs, ones_rects).is_empty(),
		"partition with min_area=1, max_area=1 produces 15 unit rects on 4x4 with 1 obstacle"
	)

	var cells_4x4: PackedByteArray = BoardMaskScript.make_cells(4, 4, PackedStringArray(), 0, rng_eq)
	var dom_rects: Array[Rect2i] = TilingScript.partition(4, 4, cells_4x4, rng_eq, 2, 2)
	var dom_all_two: bool = dom_rects.size() == 8 and _verify_exact_cover(4, 4, cells_4x4, dom_rects).is_empty()
	for r: Rect2i in dom_rects:
		if r.size.x * r.size.y != 2:
			dom_all_two = false
	_check(dom_all_two, "partition with min_area=2, max_area=2 produces exact domino tiling on 4x4")

	# Impossible tilings and invalid inputs return empty
	var cells_3x3: PackedByteArray = BoardMaskScript.make_cells(3, 3, PackedStringArray(), 0, rng_eq)
	_check(TilingScript.partition(3, 3, cells_3x3, rng_eq, 2, 2).is_empty(), "partition returns empty for impossible 3x3 domino tiling (odd cells)")

	var plus_cells: PackedByteArray = _cells_from_rows(PackedStringArray([
		"_._",
		"...",
		"_._",
	]))
	_check(TilingScript.partition(3, 3, plus_cells, rng_eq, 2, 9).is_empty(), "partition returns empty for impossible 5-cell plus shape with min_area=2")
	_check(
		_verify_exact_cover(3, 3, plus_cells, TilingScript.partition(3, 3, plus_cells, rng_eq, 1, 9)).is_empty(),
		"partition succeeds on 5-cell plus shape when min_area=1"
	)
	_check(TilingScript.partition(4, 4, cells_4x4, rng_eq, 0, 4).is_empty(), "partition rejects min_area < 1")
	_check(TilingScript.partition(4, 4, cells_4x4, rng_eq, 5, 3).is_empty(), "partition rejects min_area > max_area")
	_check(TilingScript.partition(4, 4, PackedByteArray(), rng_eq, 1, 4).is_empty(), "partition rejects mismatched cells size")


# ---------------------------------------------------------------------------
# 5) Pre-placed rects kept verbatim
# ---------------------------------------------------------------------------

func _test_partition_pre_rects() -> void:
	var all_pre_ok: bool = true
	var pre_err: String = ""

	# Test 1: Mirror pair + sleepy rect pre-placed on 10 boards (even and odd widths, with obstacles/voids)
	var dims: Array[Vector2i] = [
		Vector2i(6, 6), Vector2i(7, 7), Vector2i(8, 8), Vector2i(9, 9), Vector2i(10, 12),
	]
	for i: int in range(10):
		var sz: Vector2i = dims[i % dims.size()]
		var rng: RandomNumberGenerator = RandomNumberGenerator.new()
		rng.seed = 40000 + i * 113
		var mask_rows: PackedStringArray = _make_void_mask(sz.x, sz.y, 0) if (i % 2 == 1) else PackedStringArray()
		var obs: int = 2 if sz.x >= 7 else 1
		var cells: PackedByteArray = BoardMaskScript.make_cells(sz.x, sz.y, mask_rows, obs, rng)
		var empty_taken: Array[Rect2i] = []
		var pair: Array[Rect2i] = TilingScript.carve_mirror_pair(sz.x, sz.y, cells, rng, 4, empty_taken)
		if pair.size() != 2:
			pair = TilingScript.carve_mirror_pair(sz.x, sz.y, cells, rng, 2, empty_taken)
		if pair.size() != 2:
			all_pre_ok = false
			if pre_err.is_empty():
				pre_err = "failed to carve mirror pair on test %d (%dx%d)" % [i, sz.x, sz.y]
			continue

		var pre: Array[Rect2i] = [pair[0], pair[1]]
		var rects: Array[Rect2i] = TilingScript.partition(sz.x, sz.y, cells, rng, 1, 9, pre)
		var err: String = _verify_exact_cover(sz.x, sz.y, cells, rects)
		if not err.is_empty():
			all_pre_ok = false
			if pre_err.is_empty():
				pre_err = "test %d exact cover failed: %s" % [i, err]
			continue
		for pr: Rect2i in pre:
			if not rects.has(pr):
				all_pre_ok = false
				if pre_err.is_empty():
					pre_err = "test %d missing pre rect %s" % [i, str(pr)]

	_check(all_pre_ok, "partition preserves all pre rects verbatim across 10 even/odd boards%s" % ("" if pre_err.is_empty() else " (" + pre_err + ")"))

	# Test 2: pre covers entire board -> returns exact pre rects
	var rng_full: RandomNumberGenerator = RandomNumberGenerator.new()
	rng_full.seed = 41000
	var cells_4x4: PackedByteArray = BoardMaskScript.make_cells(4, 4, PackedStringArray(), 0, rng_full)
	var full_pre: Array[Rect2i] = [
		Rect2i(0, 0, 2, 2),
		Rect2i(2, 0, 2, 2),
		Rect2i(0, 2, 2, 2),
		Rect2i(2, 2, 2, 2),
	]
	var full_res: Array[Rect2i] = TilingScript.partition(4, 4, cells_4x4, rng_full, 1, 9, full_pre)
	_check(full_res == full_pre, "partition returns pre rects as-is when pre already covers entire board")

	# Test 3: invalid pre rects rejected cleanly
	var cells_obs: PackedByteArray = _cells_from_rows(PackedStringArray([
		"....",
		".#..",
		"....",
		"..._",
	]))
	var overlap_pre: Array[Rect2i] = [Rect2i(0, 0, 2, 2), Rect2i(1, 1, 2, 2)]
	var obs_pre: Array[Rect2i] = [Rect2i(0, 0, 2, 2)]
	var void_pre: Array[Rect2i] = [Rect2i(2, 3, 2, 1)]
	var oob_pre: Array[Rect2i] = [Rect2i(3, 0, 2, 1)]
	var zero_pre: Array[Rect2i] = [Rect2i(0, 0, 0, 2)]
	_check(TilingScript.partition(4, 4, cells_4x4, rng_full, 1, 9, overlap_pre).is_empty(), "partition rejects overlapping pre rects")
	_check(TilingScript.partition(4, 4, cells_obs, rng_full, 1, 9, obs_pre).is_empty(), "partition rejects pre rect covering obstacle")
	_check(TilingScript.partition(4, 4, cells_obs, rng_full, 1, 9, void_pre).is_empty(), "partition rejects pre rect covering void")
	_check(TilingScript.partition(4, 4, cells_4x4, rng_full, 1, 9, oob_pre).is_empty(), "partition rejects out-of-bounds pre rect")
	_check(TilingScript.partition(4, 4, cells_4x4, rng_full, 1, 9, zero_pre).is_empty(), "partition rejects zero-size pre rect")


# ---------------------------------------------------------------------------
# 6) Partition determinism
# ---------------------------------------------------------------------------

func _test_partition_determinism() -> void:
	var all_det: bool = true
	var any_diff: bool = false
	var mask_8x8: PackedStringArray = _make_void_mask(8, 8, 0)
	var empty_taken: Array[Rect2i] = []

	for s_idx: int in range(5):
		var seed_val: int = 50000 + s_idx * 997
		var rng1: RandomNumberGenerator = RandomNumberGenerator.new()
		rng1.seed = seed_val
		var cells1: PackedByteArray = BoardMaskScript.make_cells(8, 8, mask_8x8, 2, rng1)
		var pre1: Array[Rect2i] = TilingScript.carve_mirror_pair(8, 8, cells1, rng1, 4, empty_taken)
		var r1: Array[Rect2i] = TilingScript.partition(8, 8, cells1, rng1, 1, 9, pre1)

		var rng2: RandomNumberGenerator = RandomNumberGenerator.new()
		rng2.seed = seed_val
		var cells2: PackedByteArray = BoardMaskScript.make_cells(8, 8, mask_8x8, 2, rng2)
		var pre2: Array[Rect2i] = TilingScript.carve_mirror_pair(8, 8, cells2, rng2, 4, empty_taken)
		var r2: Array[Rect2i] = TilingScript.partition(8, 8, cells2, rng2, 1, 9, pre2)

		if cells1 != cells2 or pre1.size() != 2 or pre1 != pre2 or r1.is_empty() or r1 != r2:
			all_det = false

		var rng3: RandomNumberGenerator = RandomNumberGenerator.new()
		rng3.seed = seed_val + 1
		var r3: Array[Rect2i] = TilingScript.partition(8, 8, cells1, rng3, 1, 9, pre1)
		if not r3.is_empty() and r1 != r3:
			any_diff = true

	_check(all_det, "partition is 100% deterministic for the same seed (with mask, obstacles, and pre rects)")
	_check(any_diff, "partition produces different tilings for different seeds")


# ---------------------------------------------------------------------------
# 7) Tiling.carve_mirror_pair on even and odd widths
# ---------------------------------------------------------------------------

func _test_carve_mirror_pair() -> void:
	var even_specs: Array[Dictionary] = [
		{"w": 4, "h": 4, "areas": [1, 2, 3, 4]},
		{"w": 6, "h": 6, "areas": [1, 2, 3, 4, 6, 9]},
		{"w": 8, "h": 8, "areas": [1, 2, 3, 4, 6, 8, 9]},
		{"w": 10, "h": 12, "areas": [2, 4, 6, 8, 9]},
		{"w": 12, "h": 14, "areas": [2, 3, 4, 6, 8, 9]},
	]
	var odd_specs: Array[Dictionary] = [
		{"w": 3, "h": 5, "areas": [1, 2, 3, 4]},
		{"w": 5, "h": 6, "areas": [1, 2, 3, 4, 6]},
		{"w": 7, "h": 7, "areas": [1, 2, 3, 4, 6, 9]},
		{"w": 9, "h": 9, "areas": [2, 3, 4, 6, 8, 9]},
		{"w": 11, "h": 11, "areas": [2, 4, 6, 8, 9]},
	]

	var even_ok: bool = _check_mirror_specs(even_specs, false, 60000)
	var odd_ok: bool = _check_mirror_specs(odd_specs, true, 65000)
	_check(even_ok, "carve_mirror_pair satisfies all invariants on even widths (4..12) with obstacles, voids, and taken")
	_check(odd_ok, "carve_mirror_pair satisfies all invariants on odd widths (3..11) and never touches centre column")

	# Two sequential mirror pairs on same board (passing first pair in taken)
	var rng_seq: RandomNumberGenerator = RandomNumberGenerator.new()
	rng_seq.seed = 68001
	var cells_7x7: PackedByteArray = BoardMaskScript.make_cells(7, 7, PackedStringArray(), 1, rng_seq)
	var empty_taken: Array[Rect2i] = []
	var pair1: Array[Rect2i] = TilingScript.carve_mirror_pair(7, 7, cells_7x7, rng_seq, 4, empty_taken)
	var pair2: Array[Rect2i] = TilingScript.carve_mirror_pair(7, 7, cells_7x7, rng_seq, 3, pair1)
	var seq_ok: bool = pair1.size() == 2 and pair2.size() == 2
	if seq_ok:
		for a: Rect2i in pair1:
			for b: Rect2i in pair2:
				if Blanket.new(a).overlaps(b):
					seq_ok = false
	_check(seq_ok, "carve_mirror_pair can carve two non-overlapping mirror pairs sequentially using taken")

	# Impossible mirror pair cases
	var rng_imp: RandomNumberGenerator = RandomNumberGenerator.new()
	rng_imp.seed = 69001
	var cells_1x5: PackedByteArray = BoardMaskScript.make_cells(1, 5, PackedStringArray(), 0, rng_imp)
	_check(TilingScript.carve_mirror_pair(1, 5, cells_1x5, rng_imp, 1, empty_taken).is_empty(), "carve_mirror_pair returns empty for width=1")

	var cells_5x1: PackedByteArray = BoardMaskScript.make_cells(5, 1, PackedStringArray(), 0, rng_imp)
	_check(TilingScript.carve_mirror_pair(5, 1, cells_5x1, rng_imp, 3, empty_taken).is_empty(), "carve_mirror_pair returns empty when area cannot fit strictly left of centre on odd width")

	var cells_6x4: PackedByteArray = BoardMaskScript.make_cells(6, 4, PackedStringArray(), 0, rng_imp)
	var right_blocked: Array[Rect2i] = [Rect2i(3, 0, 3, 4)]
	_check(TilingScript.carve_mirror_pair(6, 4, cells_6x4, rng_imp, 2, right_blocked).is_empty(), "carve_mirror_pair returns empty when mirrored side is fully taken")

	# Determinism
	var rng_m1: RandomNumberGenerator = RandomNumberGenerator.new()
	rng_m1.seed = 69500
	var m1: Array[Rect2i] = TilingScript.carve_mirror_pair(8, 8, BoardMaskScript.make_cells(8, 8, PackedStringArray(), 0, rng_m1), rng_m1, 6, empty_taken)
	var rng_m2: RandomNumberGenerator = RandomNumberGenerator.new()
	rng_m2.seed = 69500
	var m2: Array[Rect2i] = TilingScript.carve_mirror_pair(8, 8, BoardMaskScript.make_cells(8, 8, PackedStringArray(), 0, rng_m2), rng_m2, 6, empty_taken)
	_check(m1.size() == 2 and m1 == m2, "carve_mirror_pair is deterministic for the same seed")


func _check_mirror_specs(specs: Array[Dictionary], is_odd: bool, base_seed: int) -> bool:
	for si: int in range(specs.size()):
		var spec: Dictionary = specs[si]
		var w: int = int(spec["w"])
		var h: int = int(spec["h"])
		@warning_ignore("integer_division")
		var half_w: int = w / 2
		var raw_areas: Array = spec["areas"] as Array

		var lvl: LevelData = LevelData.new()
		lvl.width = w
		lvl.height = h

		for ai: int in range(raw_areas.size()):
			var area: int = int(raw_areas[ai])
			var rng: RandomNumberGenerator = RandomNumberGenerator.new()
			rng.seed = base_seed + si * 211 + ai * 37
			var mask_rows: PackedStringArray = _make_void_mask(w, h, 0) if (w >= 6 and h >= 6 and ai % 2 == 1) else PackedStringArray()
			var obs: int = 1 if (w >= 5 and h >= 5 and ai % 2 == 0) else 0
			var cells: PackedByteArray = BoardMaskScript.make_cells(w, h, mask_rows, obs, rng)
			var taken: Array[Rect2i] = []
			if w >= 6 and h >= 6 and ai % 3 == 0:
				# Block a single cell on row 0 col 1 so taken avoidance is exercised
				taken.append(Rect2i(1, 0, 1, 1))

			var pair: Array[Rect2i] = TilingScript.carve_mirror_pair(w, h, cells, rng, area, taken)
			if pair.size() != 2:
				return false
			var r: Rect2i = pair[0]
			var m: Rect2i = pair[1]
			if r.size.x * r.size.y != area or m.size.x * m.size.y != area:
				return false
			if r.position.x < 0 or r.position.x + r.size.x > half_w:
				return false
			if is_odd and m.position.x < half_w + 1:
				return false
			if m != KindRules.mirror_rect(lvl, r):
				return false
			if Blanket.new(r).overlaps(m):
				return false
			for tr: Rect2i in taken:
				if Blanket.new(r).overlaps(tr) or Blanket.new(m).overlaps(tr):
					return false
			for rect_part: Rect2i in pair:
				for y: int in range(rect_part.position.y, rect_part.position.y + rect_part.size.y):
					for x: int in range(rect_part.position.x, rect_part.position.x + rect_part.size.x):
						if cells[y * w + x] != LevelData.CELL_EMPTY:
							return false
	return true


# ---------------------------------------------------------------------------
# 8) Tiling.neighbours matches Blanket.touches_edge & touches_window matches KindRules
# ---------------------------------------------------------------------------

func _test_neighbours_and_window() -> void:
	var all_nb_match: bool = true
	var sizes: Array[Vector2i] = [
		Vector2i(3, 3), Vector2i(5, 5), Vector2i(6, 7),
		Vector2i(8, 8), Vector2i(10, 10), Vector2i(12, 16),
	]
	for i: int in range(15):
		var sz: Vector2i = sizes[i % sizes.size()]
		var rng: RandomNumberGenerator = RandomNumberGenerator.new()
		rng.seed = 70000 + i * 89
		var mask_rows: PackedStringArray = _make_void_mask(sz.x, sz.y, 0) if (sz.x >= 5 and i % 2 == 1) else PackedStringArray()
		var obs: int = 2 if sz.x >= 6 else 0
		var cells: PackedByteArray = BoardMaskScript.make_cells(sz.x, sz.y, mask_rows, obs, rng)
		var rects: Array[Rect2i] = TilingScript.partition(sz.x, sz.y, cells, rng, 1, 9)
		if not _verify_neighbours_against_blanket(rects):
			all_nb_match = false

	# Edge-case synthetic list: corner-only contact, overlapping, disjoint, partial edge, zero-size
	var synthetic: Array[Rect2i] = [
		Rect2i(2, 2, 2, 2),
		Rect2i(4, 2, 1, 2), # right full edge
		Rect2i(4, 4, 2, 2), # bottom-right corner only
		Rect2i(3, 3, 2, 2), # overlaps [0]
		Rect2i(1, 3, 1, 2), # left partial edge with [0]
		Rect2i(0, 0, 0, 2), # zero width
		Rect2i(7, 7, 2, 2), # disjoint
	]
	var synth_ok: bool = _verify_neighbours_against_blanket(synthetic)
	var empty_rects: Array[Rect2i] = []
	var empty_nb: Array[PackedInt32Array] = TilingScript.neighbours(empty_rects)

	_check(all_nb_match, "Tiling.neighbours matches Blanket.touches_edge on 15 partitioned boards")
	_check(synth_ok and empty_nb.is_empty(), "Tiling.neighbours matches Blanket.touches_edge on corner, overlap, disjoint, zero-size, and empty cases")

	# Tiling.touches_window matches KindRules.touches_window
	var shaped_rows: PackedStringArray = PackedStringArray([
		"......",
		".._...",
		"......",
		"...#..",
		"......",
		"......",
	])
	var shaped_cells: PackedByteArray = _cells_from_rows(shaped_rows)
	var lvl: LevelData = LevelData.new()
	lvl.width = 6
	lvl.height = 6
	lvl.cells = shaped_cells

	var test_rects: Array[Rect2i] = [
		Rect2i(0, 0, 2, 1),   # top-left border -> true
		Rect2i(5, 2, 1, 2),   # right border -> true
		Rect2i(1, 1, 1, 2),   # interior touching void (2,1) -> true
		Rect2i(2, 2, 2, 1),   # interior touching void (2,1) from below -> true
		Rect2i(2, 3, 1, 2),   # interior touching obstacle (3,3) only -> false
		Rect2i(4, 3, 1, 2),   # interior touching obstacle (3,3) only -> false
		Rect2i(1, 4, 2, 1),   # pure interior -> false
		Rect2i(-1, 0, 2, 1),  # out of bounds -> false
		Rect2i(1, 1, 0, 2),   # zero size -> false
	]
	var window_ok: bool = true
	for r: Rect2i in test_rects:
		var got: bool = TilingScript.touches_window(6, 6, shaped_cells, r)
		var expected: bool = KindRules.touches_window(lvl, r)
		if got != expected:
			window_ok = false
	_check(window_ok, "Tiling.touches_window matches KindRules.touches_window on border, void, obstacle, interior, and invalid rects")


func _verify_neighbours_against_blanket(rects: Array[Rect2i]) -> bool:
	var adj: Array[PackedInt32Array] = TilingScript.neighbours(rects)
	if adj.size() != rects.size():
		return false
	for i: int in range(rects.size()):
		var bi: Blanket = Blanket.new(rects[i])
		var row: PackedInt32Array = adj[i]
		if row.has(i):
			return false
		for j: int in range(rects.size()):
			if i == j:
				continue
			var expected: bool = bi.touches_edge(rects[j])
			var actual: bool = row.has(j)
			if actual != expected:
				return false
	return true


# ---------------------------------------------------------------------------
# 9) Timing benchmark: 12x16 partition < 20 ms average (fail only if > 60 ms)
# ---------------------------------------------------------------------------

func _test_timing_12x16() -> void:
	var runs: int = 30
	var total_usec: int = 0
	var max_usec: int = 0
	var all_ok: bool = true

	for i: int in range(runs):
		var rng: RandomNumberGenerator = RandomNumberGenerator.new()
		rng.seed = 80000 + i * 257
		var mode: int = i % 3
		var mask_rows: PackedStringArray = _make_void_mask(12, 16, i % 4) if mode == 2 else PackedStringArray()
		var obs: int = 0 if mode == 0 else (6 + (i % 5))
		var cells: PackedByteArray = BoardMaskScript.make_cells(12, 16, mask_rows, obs, rng)
		if cells.size() != 12 * 16:
			all_ok = false
			continue

		var t0: int = Time.get_ticks_usec()
		var rects: Array[Rect2i] = TilingScript.partition(12, 16, cells, rng, 1, 9)
		var dt: int = Time.get_ticks_usec() - t0
		total_usec += dt
		if dt > max_usec:
			max_usec = dt

		if not _verify_exact_cover(12, 16, cells, rects).is_empty():
			all_ok = false

	var avg_ms: float = float(total_usec) / 1000.0 / float(runs)
	var max_ms: float = float(max_usec) / 1000.0
	print("INFO: 12x16 partition timing (%d runs): avg=%.2f ms, max=%.2f ms (target < 20 ms, fail > 60 ms)" % [runs, avg_ms, max_ms])
	_check(all_ok, "All %d timed 12x16 partitions produced valid exact covers" % runs)
	_check(avg_ms <= 60.0, "12x16 partition average time %.2f ms <= 60 ms (target < 20 ms)" % avg_ms)


# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------

func _verify_exact_cover(w: int, h: int, cells: PackedByteArray, rects: Array[Rect2i]) -> String:
	if rects.is_empty():
		return "returned empty tiling"
	var total: int = w * h
	var covered: PackedByteArray = PackedByteArray()
	covered.resize(total)
	covered.fill(0)

	for ri: int in range(rects.size()):
		var r: Rect2i = rects[ri]
		if r.size.x <= 0 or r.size.y <= 0:
			return "rect %d has non-positive size %s" % [ri, str(r)]
		if r.position.x < 0 or r.position.y < 0 or r.position.x + r.size.x > w or r.position.y + r.size.y > h:
			return "rect %d out of bounds %s" % [ri, str(r)]
		for y: int in range(r.position.y, r.position.y + r.size.y):
			var row_off: int = y * w
			for x: int in range(r.position.x, r.position.x + r.size.x):
				var idx: int = row_off + x
				if cells[idx] != LevelData.CELL_EMPTY:
					return "rect %d covers non-playable cell (%d,%d)" % [ri, x, y]
				if covered[idx] != 0:
					return "rect %d overlaps another rect at (%d,%d)" % [ri, x, y]
				covered[idx] = 1

	for i: int in range(total):
		if cells[i] == LevelData.CELL_EMPTY and covered[i] == 0:
			var ux: int = i % w
			@warning_ignore("integer_division")
			var uy: int = i / w
			return "playable cell (%d,%d) not covered" % [ux, uy]

	return ""


func _cells_from_rows(rows: PackedStringArray) -> PackedByteArray:
	var h: int = rows.size()
	if h == 0:
		return PackedByteArray()
	var w: int = rows[0].length()
	var out: PackedByteArray = PackedByteArray()
	out.resize(w * h)
	for y: int in range(h):
		var row_str: String = rows[y]
		var row_off: int = y * w
		for x: int in range(w):
			var ch: String = row_str.substr(x, 1)
			if ch == ".":
				out[row_off + x] = LevelData.CELL_EMPTY
			elif ch == "#":
				out[row_off + x] = LevelData.CELL_OBSTACLE
			else:
				out[row_off + x] = LevelData.CELL_VOID
	return out


func _make_void_mask(w: int, h: int, style: int) -> PackedStringArray:
	var rows: PackedStringArray = PackedStringArray()
	@warning_ignore("integer_division")
	var mid_y: int = h / 2
	for y: int in range(h):
		var chars: PackedStringArray = PackedStringArray()
		for x: int in range(w):
			var is_void: bool = false
			if style == 0:
				is_void = (x == 0 or x == w - 1) and (y == 0 or y == h - 1)
			elif style == 1:
				is_void = (x >= w - 2 and y < 2)
			elif style == 2:
				is_void = (y == mid_y and (x == 0 or x == w - 1))
			elif style == 3:
				is_void = (x < 2 and y < 2) or (x >= w - 2 and y >= h - 2)
			chars.append("_" if is_void else ".")
		rows.append("".join(chars))
	return rows


func _check(condition: bool, label: String) -> void:
	if condition:
		_passed += 1
		print("PASS: %s" % label)
	else:
		_failed += 1
		print("FAIL: %s" % label)
