extends SceneTree

var _passed: int = 0
var _failed: int = 0
var _ran: bool = false


class _BruteContext:
	extends RefCounted

	var level: LevelData = null
	var width: int = 0
	var height: int = 0
	var cat_count: int = 0
	var playable_count: int = 0
	var order: PackedInt32Array = PackedInt32Array()
	var cand_rects: Array[Rect2i] = []
	var cand_start: PackedInt32Array = PackedInt32Array()
	var cand_end: PackedInt32Array = PackedInt32Array()
	var used_cells: PackedByteArray = PackedByteArray()
	var assigned: Array[Rect2i] = []
	var count: int = 0
	var limit: int = 1000


func _process(_delta: float) -> bool:
	if _ran:
		return false
	_ran = true
	_run_tests()
	return false


func _run_tests() -> void:
	_test_handmade_and_sample_levels()
	_test_random_small_boards_vs_brute_force()
	_test_hand_built_kind_uniqueness()
	_test_timing_targets()
	print("Solver tests finished: %d passed, %d failed" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


# ---------------------------------------------------------------------------
# (a) Every handmade and sample level still has exactly one solution equal to
#     the stored solution.
# ---------------------------------------------------------------------------

func _test_handmade_and_sample_levels() -> void:
	var handmade_checked: int = 0
	var h_idx: int = 1
	while true:
		var path: String = "res://levels/handmade/level_%03d.json" % h_idx
		if not FileAccess.file_exists(path):
			break
		_verify_stored_level(path)
		handmade_checked += 1
		h_idx += 1
	_check(handmade_checked >= 5, "Checked all handmade levels (%d found)" % handmade_checked)

	var sample_checked: int = 0
	var s_idx: int = 1
	while true:
		var path: String = "res://levels/samples/sample_%02d.json" % s_idx
		if not FileAccess.file_exists(path):
			break
		_verify_stored_level(path)
		sample_checked += 1
		s_idx += 1
	_check(sample_checked >= 6, "Checked all sample levels (%d found)" % sample_checked)


func _verify_stored_level(path: String) -> void:
	var level: LevelData = LevelData.load_file(path)
	_check(level != null, "Load %s" % path)
	if level == null:
		return

	var count: int = Solver.count_solutions(level, 2)
	var nodes_count: int = Solver.last_node_count
	_check(
		count == 1 and nodes_count >= 1,
		"%s has unique solution (count=%d, nodes=%d)" % [level.id, count, nodes_count]
	)

	var sol: Array[Rect2i] = Solver.solve(level)
	_check(
		_rect_sets_equal(sol, level.solution),
		"%s solve() equals stored solution" % level.id
	)

	var all_sols: Array = Solver.solve_all(level, 2)
	var first_from_all: Array[Rect2i] = []
	if all_sols.size() >= 1:
		first_from_all = _to_rect_array(all_sols[0])
	_check(
		all_sols.size() == 1 and _rect_sets_equal(first_from_all, level.solution),
		"%s solve_all(2) returns exactly the stored solution" % level.id
	)


# ---------------------------------------------------------------------------
# (b) Correctness cross-check: naive brute force vs Solver.count_solutions(1000)
#     on 240 seeded random small boards (up to 4x5) mixing all 12 kinds, plus
#     unsolvable edge cases.
# ---------------------------------------------------------------------------

func _test_random_small_boards_vs_brute_force() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 20260505

	var board_count: int = 240
	var kind_counts: PackedInt32Array = PackedInt32Array()
	kind_counts.resize(CatData.Kind.size())
	kind_counts.fill(0)

	var all_counts_match: bool = true
	var all_cands_match: bool = true
	var all_solvable_valid: bool = true
	var all_solve_all_match: bool = true
	var mismatch_details: String = ""
	var total_solutions_checked: int = 0

	for b_idx: int in range(board_count):
		var level: LevelData = _generate_random_small_board(rng, b_idx, kind_counts)

		# Cross-check Solver.candidates() against independent naive candidate generator
		for cat: CatData in level.cats:
			var solver_cands: Array[Rect2i] = Solver.candidates(level, cat)
			var naive_cands: Array[Rect2i] = _naive_candidates(level, cat)
			if not _rect_sets_equal(solver_cands, naive_cands):
				all_cands_match = false
				if mismatch_details.is_empty():
					mismatch_details = (
						"cand mismatch on board %d cat (%d,%d) kind=%s: solver=%d naive=%d"
						% [b_idx, cat.pos.x, cat.pos.y, cat.kind_name(), solver_cands.size(), naive_cands.size()]
					)

		var brute_count: int = _naive_count_solutions(level, 1000)
		var solver_count: int = Solver.count_solutions(level, 1000)
		total_solutions_checked += solver_count

		if brute_count < 1 or solver_count != brute_count:
			all_counts_match = false
			if mismatch_details.is_empty():
				mismatch_details = (
					"count mismatch on board %d (%dx%d, cats=%d): solver=%d brute=%d"
					% [b_idx, level.width, level.height, level.cats.size(), solver_count, brute_count]
				)

		var first_sol: Array[Rect2i] = Solver.solve(level)
		if first_sol.size() != level.cats.size() or not _verify_solution_full(level, first_sol):
			all_solvable_valid = false
			if mismatch_details.is_empty():
				mismatch_details = "invalid solve() output on board %d" % b_idx

		if solver_count <= 25:
			var sols: Array = Solver.solve_all(level, 1000)
			if sols.size() != solver_count or not _all_solutions_distinct_and_valid(level, sols):
				all_solve_all_match = false
				if mismatch_details.is_empty():
					mismatch_details = (
						"solve_all mismatch on board %d: got %d expected %d"
						% [b_idx, sols.size(), solver_count]
					)

	_check(
		all_cands_match,
		"Solver.candidates matches independent naive generator on all %d random boards%s"
		% [board_count, "" if mismatch_details.is_empty() else " (" + mismatch_details + ")"]
	)
	_check(
		all_counts_match,
		"Solver.count_solutions(1000) matches naive brute force on all %d random boards (total sols=%d)%s"
		% [board_count, total_solutions_checked, "" if mismatch_details.is_empty() else " (" + mismatch_details + ")"]
	)
	_check(
		all_solvable_valid,
		"Solver.solve() produces a fully valid solution on all %d random boards" % board_count
	)
	_check(
		all_solve_all_match,
		"Solver.solve_all() returns exact distinct valid solutions on all small-count boards"
	)

	var all_kinds_covered: bool = true
	var min_kind_seen: int = 1 << 30
	for k: int in range(CatData.Kind.size()):
		if kind_counts[k] < min_kind_seen:
			min_kind_seen = kind_counts[k]
		if kind_counts[k] < 5:
			all_kinds_covered = false
	_check(
		all_kinds_covered,
		"All 12 cat kinds appeared >= 5 times across %d random boards (min=%d)"
		% [board_count, min_kind_seen]
	)

	# Cross-check unsolvable mutations (20 boards) -> both brute force and Solver return 0
	var unsolvable_ok: bool = true
	for u_idx: int in range(20):
		var bad_level: LevelData = _generate_unsolvable_small_board(rng, u_idx)
		var bc: int = _naive_count_solutions(bad_level, 1000)
		var sc: int = Solver.count_solutions(bad_level, 1000)
		var ss: Array[Rect2i] = Solver.solve(bad_level)
		if bc != sc or (sc == 0 and not ss.is_empty()) or (sc > 0 and not _verify_solution_full(bad_level, ss)):
			unsolvable_ok = false
	_check(unsolvable_ok, "Solver matches naive brute force on 20 mutated/unsolvable small boards")


func _generate_random_small_board(
	rng: RandomNumberGenerator,
	board_idx: int,
	kind_counts: PackedInt32Array
) -> LevelData:
	var w: int = 4
	var h: int = 4
	var tiles: Array[Rect2i] = []

	if board_idx % 4 == 0:
		# Even-width board with left-right symmetric tiling so MIRROR pairs exist often
		w = 4
		h = rng.randi_range(2, 5)
		var left_tiles: Array[Rect2i] = _split_rect_randomly(rng, Rect2i(0, 0, 2, h), 4, 2)
		for r: Rect2i in left_tiles:
			tiles.append(r)
			tiles.append(Rect2i(w - r.position.x - r.size.x, r.position.y, r.size.x, r.size.y))
	elif board_idx % 8 == 1:
		# Odd-width board (w=3) with symmetric outer columns for odd-width MIRROR pairs
		w = 3
		h = rng.randi_range(3, 5)
		var left_col: Array[Rect2i] = _split_rect_randomly(rng, Rect2i(0, 0, 1, h), 3, 2)
		var mid_col: Array[Rect2i] = _split_rect_randomly(rng, Rect2i(1, 0, 1, h), 3, 2)
		for r: Rect2i in left_col:
			tiles.append(r)
			tiles.append(Rect2i(w - r.position.x - r.size.x, r.position.y, r.size.x, r.size.y))
		for r: Rect2i in mid_col:
			tiles.append(r)
	elif board_idx % 5 == 0:
		# 4x4 or 4x5 board with >= 6 tiles so tiles with >= 3 neighbours (SOCIAL) appear reliably
		w = 4
		h = rng.randi_range(4, 5)
		tiles = _split_rect_randomly(rng, Rect2i(0, 0, w, h), 4, 6)
	else:
		w = rng.randi_range(2, 4)
		h = rng.randi_range(2, 5)
		if w * h < 6:
			h = 3
		var max_area: int = 4 if (w * h <= 12) else 6
		var min_tiles: int = 3 if (w * h <= 10) else 4
		tiles = _split_rect_randomly(rng, Rect2i(0, 0, w, h), max_area, min_tiles)

	var level: LevelData = LevelData.new()
	level.id = "rand_small_%03d" % board_idx
	level.width = w
	level.height = h
	level.cells.resize(w * h)
	level.cells.fill(LevelData.CELL_EMPTY)

	# Optionally convert a 1x1 tile into an obstacle (#) or void (_) on some boards
	if board_idx % 3 == 2 and tiles.size() >= 4:
		var one_idx: int = -1
		for ti: int in range(tiles.size()):
			if tiles[ti].size.x == 1 and tiles[ti].size.y == 1:
				one_idx = ti
				break
		if one_idx != -1:
			var removed: Rect2i = tiles[one_idx]
			tiles.remove_at(one_idx)
			var cell_val: int = LevelData.CELL_VOID if (board_idx % 6 == 2) else LevelData.CELL_OBSTACLE
			level.cells[removed.position.y * w + removed.position.x] = cell_val

	var tile_count: int = tiles.size()
	for r: Rect2i in tiles:
		var cat: CatData = CatData.new()
		cat.pos = Vector2i(
			rng.randi_range(r.position.x, r.position.x + r.size.x - 1),
			rng.randi_range(r.position.y, r.position.y + r.size.y - 1)
		)
		cat.number = r.size.x * r.size.y
		cat.kind = CatData.Kind.NORMAL
		cat.group = 0
		level.cats.append(cat)
		level.solution.append(r)

	var used: PackedByteArray = PackedByteArray()
	used.resize(tile_count)
	used.fill(0)
	var next_group: int = 1
	var unassigned_left: int = tile_count

	# 0) On every 5th board, reserve a SOCIAL cat first if any tile has >= 3 neighbours
	if board_idx % 5 == 0:
		for i: int in range(tile_count):
			var s_touches: int = 0
			for j: int in range(tile_count):
				if j != i and _rects_touch_edge(tiles[i], tiles[j]):
					s_touches += 1
			if s_touches >= 3:
				level.cats[i].kind = CatData.Kind.SOCIAL
				used[i] = 1
				unassigned_left -= 1
				break

	# 1) MIRROR pair if available (keep >= 2 tiles for unary/neighbour/mystery kinds when possible)
	if unassigned_left >= 2 and (board_idx % 4 == 0 or board_idx % 8 == 1 or rng.randf() < 0.45):
		var m_a: int = -1
		var m_b: int = -1
		for i: int in range(tile_count):
			if used[i] != 0:
				continue
			var mr: Rect2i = KindRules.mirror_rect(level, tiles[i])
			for j: int in range(i + 1, tile_count):
				if used[j] == 0 and tiles[j] == mr:
					m_a = i
					m_b = j
					break
			if m_a != -1:
				break
		if m_a != -1:
			level.cats[m_a].kind = CatData.Kind.MIRROR
			level.cats[m_a].group = next_group
			level.cats[m_b].kind = CatData.Kind.MIRROR
			level.cats[m_b].group = next_group
			used[m_a] = 1
			used[m_b] = 1
			unassigned_left -= 2
			next_group += 1

	# 2) TWIN pair if available
	if unassigned_left >= 4 and rng.randf() < 0.5:
		var t_a: int = -1
		var t_b: int = -1
		for i: int in range(tile_count):
			if used[i] != 0:
				continue
			for j: int in range(i + 1, tile_count):
				if used[j] == 0 and tiles[i].size == tiles[j].size:
					t_a = i
					t_b = j
					break
			if t_a != -1:
				break
		if t_a != -1:
			level.cats[t_a].kind = CatData.Kind.TWIN
			level.cats[t_a].group = next_group
			level.cats[t_b].kind = CatData.Kind.TWIN
			level.cats[t_b].group = next_group
			used[t_a] = 1
			used[t_b] = 1
			unassigned_left -= 2
			next_group += 1

	# 3) KITTEN + MOTHER pair if available
	if unassigned_left >= 3 and rng.randf() < 0.55:
		var k_a: int = -1
		var k_b: int = -1
		for i: int in range(tile_count):
			if used[i] != 0:
				continue
			for j: int in range(i + 1, tile_count):
				if used[j] == 0 and _rects_touch_edge(tiles[i], tiles[j]):
					k_a = i
					k_b = j
					break
			if k_a != -1:
				break
		if k_a != -1:
			level.cats[k_a].kind = CatData.Kind.KITTEN
			level.cats[k_a].group = next_group
			level.cats[k_b].kind = CatData.Kind.MOTHER
			level.cats[k_b].group = next_group
			used[k_a] = 1
			used[k_b] = 1
			unassigned_left -= 2
			next_group += 1

	# 4) Unary / neighbour / fixed / mystery kinds on remaining unassigned tiles
	var sleepy_used: int = 0
	var mystery_used: int = 0
	var max_mystery: int = 2 if (w * h <= 12) else 1

	for i: int in range(tile_count):
		if used[i] != 0:
			continue
		var r: Rect2i = tiles[i]
		var area: int = r.size.x * r.size.y
		var touches: int = 0
		for j: int in range(tile_count):
			if j != i and _rects_touch_edge(r, tiles[j]):
				touches += 1

		var opts: Array[CatData.Kind] = []
		if r.size.x == r.size.y and (area == 1 or area == 4 or area == 9 or area == 16):
			opts.append(CatData.Kind.BOX)
		if (r.size.x == 1 or r.size.y == 1) and area >= 2:
			opts.append(CatData.Kind.LONG)
		if KindRules.touches_window(level, r):
			opts.append(CatData.Kind.WINDOW)
		if touches <= 2:
			opts.append(CatData.Kind.GRUMPY)
		if touches >= 3:
			opts.append(CatData.Kind.SOCIAL)
			# Ensure SOCIAL gets picked often whenever eligible
			if kind_counts[CatData.Kind.SOCIAL] < 25:
				opts.append(CatData.Kind.SOCIAL)
				opts.append(CatData.Kind.SOCIAL)
		if sleepy_used < 1:
			opts.append(CatData.Kind.SLEEPY)
		if mystery_used < max_mystery:
			opts.append(CatData.Kind.MYSTERY)

		var chosen_kind: CatData.Kind = CatData.Kind.NORMAL
		if not opts.is_empty() and rng.randf() < 0.78:
			chosen_kind = opts[rng.randi_range(0, opts.size() - 1)]

		level.cats[i].kind = chosen_kind
		if chosen_kind == CatData.Kind.SLEEPY:
			level.fixed.append(r)
			sleepy_used += 1
		elif chosen_kind == CatData.Kind.MYSTERY:
			mystery_used += 1
			# Deliberately scramble stored cat.number on half of MYSTERY cats
			if rng.randf() < 0.5:
				level.cats[i].number = rng.randi_range(1, 25)

	for cat: CatData in level.cats:
		kind_counts[cat.kind] += 1

	return level


func _generate_unsolvable_small_board(rng: RandomNumberGenerator, idx: int) -> LevelData:
	var dummy_counts: PackedInt32Array = PackedInt32Array()
	dummy_counts.resize(CatData.Kind.size())
	var level: LevelData = _generate_random_small_board(rng, 1000 + idx, dummy_counts)
	# Introduce a deliberate violation depending on idx
	match idx % 4:
		0:
			# Change a non-mystery, non-sleepy cat's number so total sum mismatches
			for cat: CatData in level.cats:
				if cat.kind != CatData.Kind.MYSTERY and cat.kind != CatData.Kind.SLEEPY:
					cat.number += 1
					break
		1:
			# Force an interior-only or impossible BOX with prime area 3
			level.cats[0].kind = CatData.Kind.BOX
			level.cats[0].number = 3
			level.fixed.clear()
		2:
			# Give a single cat kind TWIN with unique unused group -> unpaired
			level.cats[0].kind = CatData.Kind.TWIN
			level.cats[0].group = 999
			level.fixed.clear()
		_:
			# Force a cat to SOCIAL on a corner 1x1 (max 2 neighbours)
			var tiny: LevelData = LevelData.from_dict({
				"id": "unsolvable_social_%d" % idx,
				"width": 2,
				"height": 2,
				"rows": ["..", ".."],
				"cats": [
					{"x": 0, "y": 0, "n": 1, "kind": "social"},
					{"x": 1, "y": 0, "n": 1},
					{"x": 0, "y": 1, "n": 1},
					{"x": 1, "y": 1, "n": 1},
				],
			})
			return tiny
	return level


func _naive_candidates(level: LevelData, cat: CatData) -> Array[Rect2i]:
	var result: Array[Rect2i] = []
	if level == null or cat == null:
		return result
	var w: int = level.width
	var h: int = level.height
	if w <= 0 or h <= 0 or not level.is_playable(cat.pos):
		return result

	if cat.kind == CatData.Kind.SLEEPY:
		var found: int = -1
		for fi: int in range(level.fixed.size()):
			var fr: Rect2i = level.fixed[fi]
			if fr.size.x > 0 and fr.size.y > 0 and fr.has_point(cat.pos):
				if found != -1:
					return result
				found = fi
		if found == -1:
			return result
		var frect: Rect2i = level.fixed[found]
		for fy: int in range(frect.position.y, frect.position.y + frect.size.y):
			for fx: int in range(frect.position.x, frect.position.x + frect.size.x):
				if not level.is_playable(Vector2i(fx, fy)):
					return result
		for fi: int in range(level.fixed.size()):
			if fi != found and _rects_overlap(frect, level.fixed[fi]):
				return result
		for other: CatData in level.cats:
			if other != null and other != cat and frect.has_point(other.pos):
				return result
		if KindRules.unary_ok(level, cat, frect):
			result.append(frect)
		return result

	for ry: int in range(h):
		for rx: int in range(w):
			for rh: int in range(1, h - ry + 1):
				for rw: int in range(1, w - rx + 1):
					var r: Rect2i = Rect2i(rx, ry, rw, rh)
					if not r.has_point(cat.pos):
						continue
					if not KindRules.unary_ok(level, cat, r):
						continue
					var ok: bool = true
					for y: int in range(ry, ry + rh):
						for x: int in range(rx, rx + rw):
							if not level.is_playable(Vector2i(x, y)):
								ok = false
								break
						if not ok:
							break
					if not ok:
						continue
					for other: CatData in level.cats:
						if other != null and other != cat and r.has_point(other.pos):
							ok = false
							break
					if not ok:
						continue
					for fr: Rect2i in level.fixed:
						if _rects_overlap(r, fr):
							ok = false
							break
					if ok:
						result.append(r)
	return result


func _naive_count_solutions(level: LevelData, limit: int) -> int:
	if level == null or limit <= 0 or level.cats.is_empty():
		return 0
	var w: int = level.width
	var h: int = level.height
	var cat_count: int = level.cats.size()
	var playable_count: int = level.playable_cell_count()
	if w <= 0 or h <= 0 or playable_count <= 0:
		return 0

	# Validate fixed rects: every fixed rect must be playable, disjoint, and hold 1 SLEEPY cat
	var fixed_seen: PackedByteArray = PackedByteArray()
	fixed_seen.resize(w * h)
	fixed_seen.fill(0)
	var sleepy_matched: PackedByteArray = PackedByteArray()
	sleepy_matched.resize(cat_count)
	sleepy_matched.fill(0)
	for fr: Rect2i in level.fixed:
		if fr.size.x <= 0 or fr.size.y <= 0:
			return 0
		for fy: int in range(fr.position.y, fr.position.y + fr.size.y):
			for fx: int in range(fr.position.x, fr.position.x + fr.size.x):
				if not level.is_playable(Vector2i(fx, fy)):
					return 0
				var fidx: int = fy * w + fx
				if fixed_seen[fidx] != 0:
					return 0
				fixed_seen[fidx] = 1
		var fcat: int = -1
		for ci: int in range(cat_count):
			if level.cats[ci] != null and fr.has_point(level.cats[ci].pos):
				if fcat != -1:
					return 0
				fcat = ci
		if fcat == -1 or level.cats[fcat].kind != CatData.Kind.SLEEPY:
			return 0
		sleepy_matched[fcat] = 1
	for ci: int in range(cat_count):
		var c: CatData = level.cats[ci]
		if c == null or not level.is_playable(c.pos):
			return 0
		if c.kind == CatData.Kind.SLEEPY and sleepy_matched[ci] == 0:
			return 0
		if (
			c.kind == CatData.Kind.TWIN
			or c.kind == CatData.Kind.MIRROR
			or c.kind == CatData.Kind.KITTEN
		):
			if KindRules.partner(level, c) == null:
				return 0

	var ctx: _BruteContext = _BruteContext.new()
	ctx.level = level
	ctx.width = w
	ctx.height = h
	ctx.cat_count = cat_count
	ctx.playable_count = playable_count
	ctx.limit = limit
	ctx.cand_start.resize(cat_count)
	ctx.cand_end.resize(cat_count)
	ctx.used_cells.resize(w * h)
	ctx.used_cells.fill(0)
	ctx.assigned.resize(cat_count)

	for ci: int in range(cat_count):
		var cands: Array[Rect2i] = _naive_candidates(level, level.cats[ci])
		if cands.is_empty():
			return 0
		ctx.cand_start[ci] = ctx.cand_rects.size()
		for r: Rect2i in cands:
			ctx.cand_rects.append(r)
		ctx.cand_end[ci] = ctx.cand_rects.size()

	# Simple selection sort of cat indices by candidate count (preserves exact solution set)
	ctx.order.resize(cat_count)
	for ci: int in range(cat_count):
		ctx.order[ci] = ci
	for i: int in range(cat_count):
		var best_i: int = i
		var best_len: int = ctx.cand_end[ctx.order[i]] - ctx.cand_start[ctx.order[i]]
		for j: int in range(i + 1, cat_count):
			var len_j: int = ctx.cand_end[ctx.order[j]] - ctx.cand_start[ctx.order[j]]
			if len_j < best_len:
				best_len = len_j
				best_i = j
		if best_i != i:
			var tmp: int = ctx.order[i]
			ctx.order[i] = ctx.order[best_i]
			ctx.order[best_i] = tmp

	_brute_recurse(ctx, 0, 0)
	return ctx.count


func _brute_recurse(ctx: _BruteContext, depth: int, covered: int) -> void:
	if ctx.count >= ctx.limit:
		return
	if depth == ctx.cat_count:
		if covered != ctx.playable_count:
			return
		if _brute_check_global_rules(ctx.level, ctx.assigned):
			ctx.count += 1
		return

	var ci: int = ctx.order[depth]
	var cs: int = ctx.cand_start[ci]
	var ce: int = ctx.cand_end[ci]
	var w: int = ctx.width

	for ri: int in range(cs, ce):
		var r: Rect2i = ctx.cand_rects[ri]
		var overlap: bool = false
		for y: int in range(r.position.y, r.position.y + r.size.y):
			var row_off: int = y * w
			for x: int in range(r.position.x, r.position.x + r.size.x):
				if ctx.used_cells[row_off + x] != 0:
					overlap = true
					break
			if overlap:
				break
		if overlap:
			continue

		for y: int in range(r.position.y, r.position.y + r.size.y):
			var row_off: int = y * w
			for x: int in range(r.position.x, r.position.x + r.size.x):
				ctx.used_cells[row_off + x] = 1
		ctx.assigned[ci] = r

		_brute_recurse(ctx, depth + 1, covered + r.size.x * r.size.y)

		for y: int in range(r.position.y, r.position.y + r.size.y):
			var row_off: int = y * w
			for x: int in range(r.position.x, r.position.x + r.size.x):
				ctx.used_cells[row_off + x] = 0

		if ctx.count >= ctx.limit:
			return


func _brute_check_global_rules(level: LevelData, rects_by_cat: Array[Rect2i]) -> bool:
	var n_cats: int = level.cats.size()
	for i: int in range(n_cats):
		var cat: CatData = level.cats[i]
		var r: Rect2i = rects_by_cat[i]
		var partner_cat: CatData = KindRules.partner(level, cat)
		if partner_cat != null:
			var p_idx: int = level.cats.find(partner_cat)
			if p_idx == -1:
				return false
			if not KindRules.pair_ok(level, cat, r, partner_cat, rects_by_cat[p_idx]):
				return false
		elif (
			cat.kind == CatData.Kind.TWIN
			or cat.kind == CatData.Kind.MIRROR
			or cat.kind == CatData.Kind.KITTEN
		):
			return false

		if cat.kind == CatData.Kind.GRUMPY or cat.kind == CatData.Kind.SOCIAL:
			var touches: int = 0
			for j: int in range(n_cats):
				if j != i and _rects_touch_edge(r, rects_by_cat[j]):
					touches += 1
			if not KindRules.neighbours_ok(cat, touches, true):
				return false
	return true


# ---------------------------------------------------------------------------
# (c) Hand-built cases where each kind rule is what makes the solution unique
#     (BOX, LONG, TWIN, KITTEN, GRUMPY, SOCIAL, WINDOW, MIRROR, SLEEPY, MYSTERY)
# ---------------------------------------------------------------------------

func _test_hand_built_kind_uniqueness() -> void:
	# 1) BOX: 4x2 with (0,0)=4 and (3,1)=4 has 2 NORMAL solutions (two 4x1 or two 2x2).
	#    Making (0,0) BOX forces the 2x2 solution uniquely.
	var box_normal: LevelData = LevelData.from_dict({
		"id": "hb_box_normal",
		"width": 4,
		"height": 2,
		"rows": ["....", "...."],
		"cats": [
			{"x": 0, "y": 0, "n": 4, "kind": "normal"},
			{"x": 3, "y": 1, "n": 4, "kind": "normal"},
		],
	})
	var box_lvl: LevelData = LevelData.from_dict({
		"id": "hb_box",
		"width": 4,
		"height": 2,
		"rows": ["....", "...."],
		"cats": [
			{"x": 0, "y": 0, "n": 4, "kind": "box"},
			{"x": 3, "y": 1, "n": 4, "kind": "normal"},
		],
	})
	var box_expected: Array[Rect2i] = [Rect2i(0, 0, 2, 2), Rect2i(2, 0, 2, 2)]
	_check(
		Solver.count_solutions(box_normal, 10) == 2
		and Solver.count_solutions(box_lvl, 10) == 1
		and _rect_sets_equal(Solver.solve(box_lvl), box_expected),
		"BOX rule makes 4x2 solution unique (2x2 squares only)"
	)

	# 2) LONG: same 4x2 board with (0,0) LONG forces the two 4x1 strips uniquely.
	var long_lvl: LevelData = LevelData.from_dict({
		"id": "hb_long",
		"width": 4,
		"height": 2,
		"rows": ["....", "...."],
		"cats": [
			{"x": 0, "y": 0, "n": 4, "kind": "long"},
			{"x": 3, "y": 1, "n": 4, "kind": "normal"},
		],
	})
	var long_expected: Array[Rect2i] = [Rect2i(0, 0, 4, 1), Rect2i(0, 1, 4, 1)]
	_check(
		Solver.count_solutions(long_lvl, 10) == 1
		and _rect_sets_equal(Solver.solve(long_lvl), long_expected),
		"LONG rule makes 4x2 solution unique (4x1 lines only)"
	)

	# 3) TWIN: 3x2 with A=(0,0) n=2, B=(2,0) n=2, C=(1,1) n=2 has 3 NORMAL solutions:
	#    (2x1, 1x2, 2x1), (1x2, 2x1, 2x1), and (1x2, 1x2, 1x2).
	#    Making A & B TWIN (group 1) rejects rotated pairs (2x1 vs 1x2) -> 1 unique solution!
	var twin_normal: LevelData = LevelData.from_dict({
		"id": "hb_twin_normal",
		"width": 3,
		"height": 2,
		"rows": ["...", "..."],
		"cats": [
			{"x": 0, "y": 0, "n": 2},
			{"x": 2, "y": 0, "n": 2},
			{"x": 1, "y": 1, "n": 2},
		],
	})
	var twin_lvl: LevelData = LevelData.from_dict({
		"id": "hb_twin",
		"width": 3,
		"height": 2,
		"rows": ["...", "..."],
		"cats": [
			{"x": 0, "y": 0, "n": 2, "kind": "twin", "group": 1},
			{"x": 2, "y": 0, "n": 2, "kind": "twin", "group": 1},
			{"x": 1, "y": 1, "n": 2, "kind": "normal"},
		],
	})
	var twin_expected: Array[Rect2i] = [Rect2i(0, 0, 1, 2), Rect2i(2, 0, 1, 2), Rect2i(1, 0, 1, 2)]
	_check(
		Solver.count_solutions(twin_normal, 10) == 3
		and Solver.count_solutions(twin_lvl, 10) == 1
		and _rect_sets_equal(Solver.solve(twin_lvl), twin_expected),
		"TWIN rule makes 3x2 solution unique and forbids rotated sizes (1x2 vs 2x1)"
	)

	# 4) KITTEN + MOTHER: 3x2 with A=(0,0) n=2, C=(1,1) n=2, B=(2,1) n=2.
	#    B is forced to (2,0,1,2); remaining 2x2 splits horizontally (A touches B) or vertically (A separated).
	var kitten_normal: LevelData = LevelData.from_dict({
		"id": "hb_kitten_normal",
		"width": 3,
		"height": 2,
		"rows": ["...", "..."],
		"cats": [
			{"x": 0, "y": 0, "n": 2},
			{"x": 1, "y": 1, "n": 2},
			{"x": 2, "y": 1, "n": 2},
		],
	})
	var kitten_lvl: LevelData = LevelData.from_dict({
		"id": "hb_kitten",
		"width": 3,
		"height": 2,
		"rows": ["...", "..."],
		"cats": [
			{"x": 0, "y": 0, "n": 2, "kind": "kitten", "group": 1},
			{"x": 1, "y": 1, "n": 2, "kind": "normal"},
			{"x": 2, "y": 1, "n": 2, "kind": "mother", "group": 1},
		],
	})
	var kitten_expected: Array[Rect2i] = [Rect2i(0, 0, 2, 1), Rect2i(0, 1, 2, 1), Rect2i(2, 0, 1, 2)]
	_check(
		Solver.count_solutions(kitten_normal, 10) == 2
		and Solver.count_solutions(kitten_lvl, 10) == 1
		and _rect_sets_equal(Solver.solve(kitten_lvl), kitten_expected),
		"KITTEN/MOTHER edge-touch rule makes 3x2 solution unique"
	)

	# Extra check: KITTEN/MOTHER corner-only contact must NOT be accepted
	var kitten_corner: LevelData = LevelData.from_dict({
		"id": "hb_kitten_corner",
		"width": 2,
		"height": 2,
		"rows": ["..", ".."],
		"cats": [
			{"x": 0, "y": 0, "n": 1, "kind": "kitten", "group": 1},
			{"x": 1, "y": 1, "n": 1, "kind": "mother", "group": 1},
			{"x": 1, "y": 0, "n": 1},
			{"x": 0, "y": 1, "n": 1},
		],
	})
	_check(
		Solver.count_solutions(kitten_corner, 10) == 0,
		"KITTEN/MOTHER rejects corner-only contact (0 solutions)"
	)

	# 5) GRUMPY & 6) SOCIAL on identical 2x3 board:
	#    Top row has two 1x1 cats; bottom 2x2 has G=(0,1) n=2 and X=(1,2) n=2.
	#    Horizontal split -> G=(0,1,2,1) touches 3 blankets (B, C, X).
	#    Vertical split   -> G=(0,1,1,2) touches 2 blankets (B, X; C is corner-only).
	var gs_normal: LevelData = LevelData.from_dict({
		"id": "hb_gs_normal",
		"width": 2,
		"height": 3,
		"rows": ["..", "..", ".."],
		"cats": [
			{"x": 0, "y": 0, "n": 1},
			{"x": 1, "y": 0, "n": 1},
			{"x": 0, "y": 1, "n": 2},
			{"x": 1, "y": 2, "n": 2},
		],
	})
	var grumpy_lvl: LevelData = LevelData.from_dict({
		"id": "hb_grumpy",
		"width": 2,
		"height": 3,
		"rows": ["..", "..", ".."],
		"cats": [
			{"x": 0, "y": 0, "n": 1},
			{"x": 1, "y": 0, "n": 1},
			{"x": 0, "y": 1, "n": 2, "kind": "grumpy"},
			{"x": 1, "y": 2, "n": 2},
		],
	})
	var grumpy_expected: Array[Rect2i] = [
		Rect2i(0, 0, 1, 1), Rect2i(1, 0, 1, 1), Rect2i(0, 1, 1, 2), Rect2i(1, 1, 1, 2),
	]
	_check(
		Solver.count_solutions(gs_normal, 10) == 2
		and Solver.count_solutions(grumpy_lvl, 10) == 1
		and _rect_sets_equal(Solver.solve(grumpy_lvl), grumpy_expected),
		"GRUMPY rule (<= 2 edge-touching neighbours) makes 2x3 solution unique"
	)

	var social_lvl: LevelData = LevelData.from_dict({
		"id": "hb_social",
		"width": 2,
		"height": 3,
		"rows": ["..", "..", ".."],
		"cats": [
			{"x": 0, "y": 0, "n": 1},
			{"x": 1, "y": 0, "n": 1},
			{"x": 0, "y": 1, "n": 2, "kind": "social"},
			{"x": 1, "y": 2, "n": 2},
		],
	})
	var social_expected: Array[Rect2i] = [
		Rect2i(0, 0, 1, 1), Rect2i(1, 0, 1, 1), Rect2i(0, 1, 2, 1), Rect2i(0, 2, 2, 1),
	]
	_check(
		Solver.count_solutions(social_lvl, 10) == 1
		and _rect_sets_equal(Solver.solve(social_lvl), social_expected),
		"SOCIAL rule (>= 3 edge-touching neighbours) makes 2x3 solution unique"
	)

	# 7) WINDOW: 4x4 board where T=(0,0) n=3, B=(0,3) n=3, R=(3,0) n=4, X=(2,1) n=2 are forced,
	#    leaving interior-border 2x2 {x=0..1, y=1..2} for W=(1,1) n=2 and L=(0,2) n=2.
	#    Horizontal W=(0,1,2,1) touches left border x=0 (valid); vertical W=(1,1,1,2) is strictly interior.
	var win_normal: LevelData = LevelData.from_dict({
		"id": "hb_win_normal",
		"width": 4,
		"height": 4,
		"rows": ["....", "....", "....", "...."],
		"cats": [
			{"x": 0, "y": 0, "n": 3},
			{"x": 3, "y": 0, "n": 4},
			{"x": 1, "y": 1, "n": 2},
			{"x": 2, "y": 1, "n": 2},
			{"x": 0, "y": 2, "n": 2},
			{"x": 0, "y": 3, "n": 3},
		],
	})
	var win_lvl: LevelData = LevelData.from_dict({
		"id": "hb_win",
		"width": 4,
		"height": 4,
		"rows": ["....", "....", "....", "...."],
		"cats": [
			{"x": 0, "y": 0, "n": 3},
			{"x": 3, "y": 0, "n": 4},
			{"x": 1, "y": 1, "n": 2, "kind": "window"},
			{"x": 2, "y": 1, "n": 2},
			{"x": 0, "y": 2, "n": 2},
			{"x": 0, "y": 3, "n": 3},
		],
	})
	var win_expected: Array[Rect2i] = [
		Rect2i(0, 0, 3, 1), Rect2i(3, 0, 1, 4), Rect2i(0, 1, 2, 1),
		Rect2i(2, 1, 1, 2), Rect2i(0, 2, 2, 1), Rect2i(0, 3, 3, 1),
	]
	_check(
		Solver.count_solutions(win_normal, 10) == 2
		and Solver.count_solutions(win_lvl, 10) == 1
		and _rect_sets_equal(Solver.solve(win_lvl), win_expected),
		"WINDOW rule (border contact) makes 4x4 solution unique"
	)

	# Extra check: WINDOW adjacent to VOID ('_') succeeds, while adjacent only to OBSTACLE ('#') fails
	var win_void: LevelData = LevelData.from_dict({
		"id": "hb_win_void",
		"width": 4,
		"height": 3,
		"rows": ["....", ".._.", "...."],
		"cats": [
			{"x": 1, "y": 0, "n": 4},
			{"x": 0, "y": 1, "n": 1},
			{"x": 1, "y": 1, "n": 1, "kind": "window"},
			{"x": 3, "y": 1, "n": 1},
			{"x": 1, "y": 2, "n": 4},
		],
	})
	var win_obs: LevelData = LevelData.from_dict({
		"id": "hb_win_obs",
		"width": 4,
		"height": 3,
		"rows": ["....", "..#.", "...."],
		"cats": [
			{"x": 1, "y": 0, "n": 4},
			{"x": 0, "y": 1, "n": 1},
			{"x": 1, "y": 1, "n": 1, "kind": "window"},
			{"x": 3, "y": 1, "n": 1},
			{"x": 1, "y": 2, "n": 4},
		],
	})
	_check(
		Solver.count_solutions(win_void, 10) == 1 and Solver.count_solutions(win_obs, 10) == 0,
		"WINDOW accepts 4-neighbour VOID ('_') and rejects interior OBSTACLE ('#')"
	)

	# 8) MIRROR: 4x2 with A=(0,0) n=2 and C=(0,1) n=2 forced horizontally,
	#    right 2x2 has B=(3,0) n=2 and D=(2,1) n=2 with 2 splits; MIRROR forces B=(2,0,2,1).
	var mir_normal: LevelData = LevelData.from_dict({
		"id": "hb_mir_normal",
		"width": 4,
		"height": 2,
		"rows": ["....", "...."],
		"cats": [
			{"x": 0, "y": 0, "n": 2},
			{"x": 0, "y": 1, "n": 2},
			{"x": 3, "y": 0, "n": 2},
			{"x": 2, "y": 1, "n": 2},
		],
	})
	var mir_lvl: LevelData = LevelData.from_dict({
		"id": "hb_mir",
		"width": 4,
		"height": 2,
		"rows": ["....", "...."],
		"cats": [
			{"x": 0, "y": 0, "n": 2, "kind": "mirror", "group": 1},
			{"x": 0, "y": 1, "n": 2},
			{"x": 3, "y": 0, "n": 2, "kind": "mirror", "group": 1},
			{"x": 2, "y": 1, "n": 2},
		],
	})
	var mir_expected: Array[Rect2i] = [
		Rect2i(0, 0, 2, 1), Rect2i(0, 1, 2, 1), Rect2i(2, 0, 2, 1), Rect2i(2, 1, 2, 1),
	]
	_check(
		Solver.count_solutions(mir_normal, 10) == 2
		and Solver.count_solutions(mir_lvl, 10) == 1
		and _rect_sets_equal(Solver.solve(mir_lvl), mir_expected),
		"MIRROR rule makes 4x2 solution unique across vertical centre line"
	)

	# 9) SLEEPY (fixed): 4x2 with S=(0,0) n=4 SLEEPY fixed=(0,0,2,2) and X=(3,1) n=4 NORMAL.
	var sleepy_lvl: LevelData = LevelData.from_dict({
		"id": "hb_sleepy",
		"width": 4,
		"height": 2,
		"rows": ["....", "...."],
		"cats": [
			{"x": 0, "y": 0, "n": 4, "kind": "sleepy"},
			{"x": 3, "y": 1, "n": 4, "kind": "normal"},
		],
		"fixed": [
			{"x": 0, "y": 0, "w": 2, "h": 2},
		],
	})
	var sleepy_expected: Array[Rect2i] = [Rect2i(0, 0, 2, 2), Rect2i(2, 0, 2, 2)]
	var sleepy_cands_s: Array[Rect2i] = Solver.candidates(sleepy_lvl, sleepy_lvl.cats[0])
	var sleepy_cands_x: Array[Rect2i] = Solver.candidates(sleepy_lvl, sleepy_lvl.cats[1])
	_check(
		sleepy_lvl.fixed.size() == 1
		and sleepy_cands_s.size() == 1
		and sleepy_cands_s[0] == Rect2i(0, 0, 2, 2)
		and sleepy_cands_x.size() == 1
		and sleepy_cands_x[0] == Rect2i(2, 0, 2, 2)
		and Solver.count_solutions(sleepy_lvl, 10) == 1
		and _rect_sets_equal(Solver.solve(sleepy_lvl), sleepy_expected),
		"SLEEPY fixed rect makes 4x2 solution unique, blocks overlap, and is included in solve()"
	)

	# 10) MYSTERY:
	#     (a) 3x3 board with A=(0,0) n=3, B=(2,1) n=2, M=(1,1) MYSTERY with bogus n=99 (and n=0).
	#         Geometry uniquely forces A=(0,0,3,1), B=(2,1,1,2), M=(0,1,2,2) (area 4)!
	var mys_bogus99: LevelData = LevelData.from_dict({
		"id": "hb_mystery_99",
		"width": 3,
		"height": 3,
		"rows": ["...", "...", "..."],
		"cats": [
			{"x": 0, "y": 0, "n": 3},
			{"x": 1, "y": 1, "n": 99, "kind": "mystery"},
			{"x": 2, "y": 1, "n": 2},
		],
	})
	var mys_bogus0: LevelData = LevelData.from_dict({
		"id": "hb_mystery_0",
		"width": 3,
		"height": 3,
		"rows": ["...", "...", "..."],
		"cats": [
			{"x": 0, "y": 0, "n": 3},
			{"x": 1, "y": 1, "n": 0, "kind": "mystery"},
			{"x": 2, "y": 1, "n": 2},
		],
	})
	var mys_as_normal: LevelData = LevelData.from_dict({
		"id": "hb_mystery_normal99",
		"width": 3,
		"height": 3,
		"rows": ["...", "...", "..."],
		"cats": [
			{"x": 0, "y": 0, "n": 3},
			{"x": 1, "y": 1, "n": 99, "kind": "normal"},
			{"x": 2, "y": 1, "n": 2},
		],
	})
	var mys_expected: Array[Rect2i] = [Rect2i(0, 0, 3, 1), Rect2i(0, 1, 2, 2), Rect2i(2, 1, 1, 2)]
	_check(
		Solver.count_solutions(mys_as_normal, 10) == 0
		and Solver.count_solutions(mys_bogus99, 10) == 1
		and _rect_sets_equal(Solver.solve(mys_bogus99), mys_expected)
		and Solver.count_solutions(mys_bogus0, 10) == 1
		and _rect_sets_equal(Solver.solve(mys_bogus0), mys_expected),
		"MYSTERY ignores cat.number (finds unique area-4 solution even when n=99 or n=0)"
	)

	#     (b) 3x1 with two MYSTERY cats has 2 solutions (areas 1+2 and 2+1), vs 1 when NORMAL.
	var mys_multi: LevelData = LevelData.from_dict({
		"id": "hb_mystery_multi",
		"width": 3,
		"height": 1,
		"rows": ["..."],
		"cats": [
			{"x": 0, "y": 0, "n": 1, "kind": "mystery"},
			{"x": 2, "y": 0, "n": 2, "kind": "mystery"},
		],
	})
	var mys_multi_normal: LevelData = LevelData.from_dict({
		"id": "hb_mystery_multi_normal",
		"width": 3,
		"height": 1,
		"rows": ["..."],
		"cats": [
			{"x": 0, "y": 0, "n": 1},
			{"x": 2, "y": 0, "n": 2},
		],
	})
	_check(
		Solver.count_solutions(mys_multi_normal, 10) == 1
		and Solver.count_solutions(mys_multi, 10) == 2
		and Solver.solve_all(mys_multi, 10).size() == 2,
		"MYSTERY explores all valid areas (2 solutions on 3x1 vs 1 when NORMAL)"
	)


# ---------------------------------------------------------------------------
# (d) Timing tests against contract performance targets (fail only if > 3x
#     over target): 7x7 < 50ms, 10x10 < 1000ms, 12x16 < 5000ms,
#     8x8 with 3 MYSTERY cats < 2000ms.
# ---------------------------------------------------------------------------

func _test_timing_targets() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 20261201

	# 7x7 target: 50 ms (fail > 150 ms)
	var sample6: LevelData = LevelData.load_file("res://levels/samples/sample_06.json")
	if sample6 != null:
		var t0_s6: int = Time.get_ticks_msec()
		var c_s6: int = Solver.count_solutions(sample6, 2)
		var ms_s6: int = Time.get_ticks_msec() - t0_s6
		print("TIMING 7x7 sample_06: %d ms (target < 50 ms, count=%d, nodes=%d)" % [ms_s6, c_s6, Solver.last_node_count])
		_check(c_s6 == 1 and ms_s6 <= 150, "Timing 7x7 sample_06 within 3x target (%d ms <= 150 ms)" % ms_s6)

	var max_7x7_ms: int = 0
	var ok_7x7: bool = true
	for i: int in range(3):
		var lvl7: LevelData = _generate_random_normal_tiling_level(rng, "time_7x7_%d" % i, 7, 7, 9)
		var t0: int = Time.get_ticks_msec()
		var cnt: int = Solver.count_solutions(lvl7, 2)
		var ms: int = Time.get_ticks_msec() - t0
		if ms > max_7x7_ms:
			max_7x7_ms = ms
		print("TIMING 7x7 #%d: %d ms (target < 50 ms, cats=%d, count=%d, nodes=%d)" % [i, ms, lvl7.cats.size(), cnt, Solver.last_node_count])
		if cnt < 1 or ms > 150:
			ok_7x7 = false
	_check(ok_7x7, "Timing 7x7 random tilings within 3x target (max %d ms <= 150 ms)" % max_7x7_ms)

	# 10x10 normal target: 1000 ms (fail > 3000 ms)
	var max_10x10_ms: int = 0
	var ok_10x10: bool = true
	for i: int in range(3):
		var lvl10: LevelData = _generate_random_normal_tiling_level(rng, "time_10x10_%d" % i, 10, 10, 9)
		var t0: int = Time.get_ticks_msec()
		var cnt: int = Solver.count_solutions(lvl10, 2)
		var ms: int = Time.get_ticks_msec() - t0
		if ms > max_10x10_ms:
			max_10x10_ms = ms
		print("TIMING 10x10 #%d: %d ms (target < 1000 ms, cats=%d, count=%d, nodes=%d)" % [i, ms, lvl10.cats.size(), cnt, Solver.last_node_count])
		if cnt < 1 or ms > 3000:
			ok_10x10 = false
	_check(ok_10x10, "Timing 10x10 normal random tilings within 3x target (max %d ms <= 3000 ms)" % max_10x10_ms)

	# 12x16 normal target: 5000 ms (fail > 15000 ms)
	var max_12x16_ms: int = 0
	var ok_12x16: bool = true
	for i: int in range(3):
		var lvl12: LevelData = _generate_random_normal_tiling_level(rng, "time_12x16_%d" % i, 12, 16, 9)
		var t0: int = Time.get_ticks_msec()
		var cnt: int = Solver.count_solutions(lvl12, 2)
		var ms: int = Time.get_ticks_msec() - t0
		if ms > max_12x16_ms:
			max_12x16_ms = ms
		print("TIMING 12x16 #%d: %d ms (target < 5000 ms, cats=%d, count=%d, nodes=%d)" % [i, ms, lvl12.cats.size(), cnt, Solver.last_node_count])
		if cnt < 1 or ms > 15000:
			ok_12x16 = false
	_check(ok_12x16, "Timing 12x16 normal random tilings within 3x target (max %d ms <= 15000 ms)" % max_12x16_ms)

	# 8x8 with 3 MYSTERY cats target: 2000 ms (fail > 6000 ms)
	var max_8x8m_ms: int = 0
	var ok_8x8m: bool = true
	for i: int in range(3):
		var lvl8: LevelData = _generate_random_normal_tiling_level(rng, "time_8x8_mys_%d" % i, 8, 8, 8)
		var picked: int = 0
		@warning_ignore("integer_division")
		var step: int = maxi(1, lvl8.cats.size() / 3)
		for ci: int in range(0, lvl8.cats.size(), step):
			if picked >= 3:
				break
			lvl8.cats[ci].kind = CatData.Kind.MYSTERY
			lvl8.cats[ci].number = 99
			picked += 1
		var t0: int = Time.get_ticks_msec()
		var cnt: int = Solver.count_solutions(lvl8, 2)
		var ms: int = Time.get_ticks_msec() - t0
		if ms > max_8x8m_ms:
			max_8x8m_ms = ms
		print("TIMING 8x8+3MYSTERY #%d: %d ms (target < 2000 ms, cats=%d, count=%d, nodes=%d)" % [i, ms, lvl8.cats.size(), cnt, Solver.last_node_count])
		if picked != 3 or cnt < 1 or ms > 6000:
			ok_8x8m = false
	_check(ok_8x8m, "Timing 8x8 with 3 MYSTERY cats within 3x target (max %d ms <= 6000 ms)" % max_8x8m_ms)


func _generate_random_normal_tiling_level(
	rng: RandomNumberGenerator,
	lvl_id: String,
	w: int,
	h: int,
	max_area: int
) -> LevelData:
	var tiles: Array[Rect2i] = _split_rect_randomly(rng, Rect2i(0, 0, w, h), max_area, 4)
	var level: LevelData = LevelData.new()
	level.id = lvl_id
	level.width = w
	level.height = h
	level.cells.resize(w * h)
	level.cells.fill(LevelData.CELL_EMPTY)
	for r: Rect2i in tiles:
		var cat: CatData = CatData.new()
		cat.pos = Vector2i(
			rng.randi_range(r.position.x, r.position.x + r.size.x - 1),
			rng.randi_range(r.position.y, r.position.y + r.size.y - 1)
		)
		cat.number = r.size.x * r.size.y
		cat.kind = CatData.Kind.NORMAL
		level.cats.append(cat)
		level.solution.append(r)
	return level


# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------

func _split_rect_randomly(
	rng: RandomNumberGenerator,
	bounds: Rect2i,
	max_area: int,
	min_tiles: int
) -> Array[Rect2i]:
	var tiles: Array[Rect2i] = [bounds]
	var guard: int = 0
	while guard < 500:
		guard += 1
		var split_idx: int = -1
		for i: int in range(tiles.size()):
			var r: Rect2i = tiles[i]
			var area: int = r.size.x * r.size.y
			if area > max_area or r.size.x > 5 or r.size.y > 5:
				split_idx = i
				break

		if split_idx == -1:
			var splittable: PackedInt32Array = PackedInt32Array()
			for i: int in range(tiles.size()):
				var r: Rect2i = tiles[i]
				if r.size.x * r.size.y >= 2:
					splittable.append(i)
			if splittable.is_empty():
				break
			if tiles.size() < min_tiles or (tiles.size() < min_tiles + 2 and rng.randf() < 0.45):
				split_idx = splittable[rng.randi_range(0, splittable.size() - 1)]
			else:
				break

		var target: Rect2i = tiles[split_idx]
		var split_vertical: bool = false
		if target.size.x > 1 and target.size.y > 1:
			if target.size.x > target.size.y:
				split_vertical = rng.randf() < 0.75
			elif target.size.y > target.size.x:
				split_vertical = rng.randf() < 0.25
			else:
				split_vertical = rng.randf() < 0.5
		elif target.size.x > 1:
			split_vertical = true
		else:
			split_vertical = false

		tiles.remove_at(split_idx)
		if split_vertical:
			var lo_cut: int = 2 if target.size.x >= 5 else 1
			var hi_cut: int = target.size.x - lo_cut
			var cut: int = rng.randi_range(lo_cut, hi_cut)
			tiles.append(Rect2i(target.position.x, target.position.y, cut, target.size.y))
			tiles.append(Rect2i(target.position.x + cut, target.position.y, target.size.x - cut, target.size.y))
		else:
			var lo_cut: int = 2 if target.size.y >= 5 else 1
			var hi_cut: int = target.size.y - lo_cut
			var cut: int = rng.randi_range(lo_cut, hi_cut)
			tiles.append(Rect2i(target.position.x, target.position.y, target.size.x, cut))
			tiles.append(Rect2i(target.position.x, target.position.y + cut, target.size.x, target.size.y - cut))

	return tiles


func _verify_solution_full(level: LevelData, rects: Array[Rect2i]) -> bool:
	var n_cats: int = level.cats.size()
	if rects.size() != n_cats:
		return false
	var w: int = level.width
	var h: int = level.height
	var seen: PackedByteArray = PackedByteArray()
	seen.resize(w * h)
	seen.fill(0)
	var by_cat: Array[Rect2i] = []
	by_cat.resize(n_cats)
	var cat_seen: PackedByteArray = PackedByteArray()
	cat_seen.resize(n_cats)
	cat_seen.fill(0)

	for r: Rect2i in rects:
		if r.size.x <= 0 or r.size.y <= 0:
			return false
		for y: int in range(r.position.y, r.position.y + r.size.y):
			for x: int in range(r.position.x, r.position.x + r.size.x):
				if not level.is_playable(Vector2i(x, y)):
					return false
				var idx: int = y * w + x
				if seen[idx] != 0:
					return false
				seen[idx] = 1
		var matched_cat: int = -1
		for ci: int in range(n_cats):
			if r.has_point(level.cats[ci].pos):
				if matched_cat != -1:
					return false
				matched_cat = ci
		if matched_cat == -1 or cat_seen[matched_cat] != 0:
			return false
		cat_seen[matched_cat] = 1
		by_cat[matched_cat] = r
		if not KindRules.unary_ok(level, level.cats[matched_cat], r):
			return false

	for y: int in range(h):
		for x: int in range(w):
			if level.is_playable(Vector2i(x, y)) and seen[y * w + x] == 0:
				return false

	for fr: Rect2i in level.fixed:
		if not rects.has(fr):
			return false

	return _brute_check_global_rules(level, by_cat)


func _all_solutions_distinct_and_valid(level: LevelData, sols: Array) -> bool:
	var decoded: Array = []
	for item: Variant in sols:
		var rects: Array[Rect2i] = _to_rect_array(item)
		if not _verify_solution_full(level, rects):
			return false
		for prev_item: Variant in decoded:
			var prev_rects: Array[Rect2i] = _to_rect_array(prev_item)
			if _rect_sets_equal(rects, prev_rects):
				return false
		decoded.append(rects)
	return true


func _to_rect_array(raw: Variant) -> Array[Rect2i]:
	var out: Array[Rect2i] = []
	if raw is Array:
		var arr: Array = raw as Array
		for item: Variant in arr:
			if item is Rect2i:
				out.append(item as Rect2i)
	return out


func _rect_sets_equal(a: Array[Rect2i], b: Array[Rect2i]) -> bool:
	if a.size() != b.size():
		return false
	var seen_a: Dictionary[Rect2i, bool] = {}
	for r: Rect2i in a:
		if seen_a.has(r):
			return false
		seen_a[r] = true
	for r: Rect2i in b:
		if not seen_a.has(r):
			return false
	return true


func _rects_overlap(a: Rect2i, b: Rect2i) -> bool:
	if a.size.x <= 0 or a.size.y <= 0 or b.size.x <= 0 or b.size.y <= 0:
		return false
	return (
		a.position.x < b.position.x + b.size.x
		and b.position.x < a.position.x + a.size.x
		and a.position.y < b.position.y + b.size.y
		and b.position.y < a.position.y + a.size.y
	)


func _rects_touch_edge(a: Rect2i, b: Rect2i) -> bool:
	if a.size.x <= 0 or a.size.y <= 0 or b.size.x <= 0 or b.size.y <= 0:
		return false
	var ax1: int = a.position.x
	var ay1: int = a.position.y
	var ax2: int = ax1 + a.size.x
	var ay2: int = ay1 + a.size.y
	var bx1: int = b.position.x
	var by1: int = b.position.y
	var bx2: int = bx1 + b.size.x
	var by2: int = by1 + b.size.y
	var share_v: bool = (ax2 == bx1 or bx2 == ax1) and (ay1 < by2 and by1 < ay2)
	var share_h: bool = (ay2 == by1 or by2 == ay1) and (ax1 < bx2 and bx1 < ax2)
	return share_v or share_h


func _check(condition: bool, label: String) -> void:
	if condition:
		_passed += 1
		print("PASS: %s" % label)
	else:
		_failed += 1
		print("FAIL: %s" % label)
