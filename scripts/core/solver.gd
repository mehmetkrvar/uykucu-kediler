class_name Solver
extends RefCounted

## Full Day 5 exact-cover Shikaku solver supporting all 12 cat kinds,
## obstacles, void cells, and fixed SLEEPY blankets via KindRules.
## Uses Knuth's Algorithm X style MRV exact cover on flat PackedInt32Array /
## PackedByteArray structures with trail-based undo, unit propagation,
## pair arc-consistency / forward pruning, GRUMPY/SOCIAL neighbour pruning,
## and MYSTERY area-sum propagation (without ever reading MYSTERY cat.number).

static var last_node_count: int = 0


class _SearchState:
	extends RefCounted

	var level: LevelData = null
	var width: int = 0
	var height: int = 0
	var cats: Array[CatData] = []
	var cat_count: int = 0
	var playable_count: int = 0
	var covered_count: int = 0
	var cell_to_idx: PackedInt32Array = PackedInt32Array()
	var covered: PackedByteArray = PackedByteArray()
	var cell_options: PackedInt32Array = PackedInt32Array()

	var cell_cand_start: PackedInt32Array = PackedInt32Array()
	var cell_cand_end: PackedInt32Array = PackedInt32Array()
	var cell_cand_flat: PackedInt32Array = PackedInt32Array()

	var cand_rects: Array[Rect2i] = []
	var cand_cat: PackedInt32Array = PackedInt32Array()
	var cand_cell_start: PackedInt32Array = PackedInt32Array()
	var cand_cell_end: PackedInt32Array = PackedInt32Array()
	var cand_cell_flat: PackedInt32Array = PackedInt32Array()
	var cand_alive: PackedByteArray = PackedByteArray()

	var cat_cand_start: PackedInt32Array = PackedInt32Array()
	var cat_cand_end: PackedInt32Array = PackedInt32Array()
	var cat_placed_cand: PackedInt32Array = PackedInt32Array()

	var has_pairs: bool = false
	var cat_partner: PackedInt32Array = PackedInt32Array()
	var pair_adj_start: PackedInt32Array = PackedInt32Array()
	var pair_adj_end: PackedInt32Array = PackedInt32Array()
	var pair_adj_flat: PackedInt32Array = PackedInt32Array()

	var has_grumpy: bool = false
	var cat_is_grumpy: PackedByteArray = PackedByteArray()
	var grumpy_cats: PackedInt32Array = PackedInt32Array()
	var cat_touch_count: PackedInt32Array = PackedInt32Array()
	var grumpy_trail: PackedInt32Array = PackedInt32Array()
	var grumpy_trail_top: int = 0

	var has_social: bool = false
	var social_cats: PackedInt32Array = PackedInt32Array()

	var has_mystery: bool = false
	var cat_is_mystery: PackedByteArray = PackedByteArray()
	var mystery_cats: PackedInt32Array = PackedInt32Array()
	var mystery_min_tmp: PackedInt32Array = PackedInt32Array()
	var mystery_max_tmp: PackedInt32Array = PackedInt32Array()
	var rem_mystery_count: int = 0
	var rem_mystery_area: int = 0

	var trail_cands: PackedInt32Array = PackedInt32Array()
	var trail_top: int = 0
	var placed_cands: PackedInt32Array = PackedInt32Array()
	var placed_top: int = 0
	var forced_cells: PackedInt32Array = PackedInt32Array()
	var forced_top: int = 0

	var first_solution: Array[Rect2i] = []
	var solutions: Array = []
	var solutions_found: int = 0
	var limit: int = 2
	var collect_solutions: bool = false
	var node_count: int = 0


static func candidates(level: LevelData, cat: CatData) -> Array[Rect2i]:
	var result: Array[Rect2i] = []
	if level == null or cat == null:
		return result
	var w: int = level.width
	var h: int = level.height
	if w <= 0 or h <= 0:
		return result
	if not level.is_playable(cat.pos):
		return result

	if cat.kind == CatData.Kind.SLEEPY:
		var matched_idx: int = -1
		var fixed_count: int = level.fixed.size()
		for fi: int in range(fixed_count):
			var fr: Rect2i = level.fixed[fi]
			if fr.size.x > 0 and fr.size.y > 0 and fr.has_point(cat.pos):
				if matched_idx != -1:
					return result
				matched_idx = fi
		if matched_idx == -1:
			return result
		var fixed_rect: Rect2i = level.fixed[matched_idx]
		for fy: int in range(fixed_rect.position.y, fixed_rect.position.y + fixed_rect.size.y):
			for fx: int in range(fixed_rect.position.x, fixed_rect.position.x + fixed_rect.size.x):
				if not level.is_playable(Vector2i(fx, fy)):
					return result
		for fi: int in range(fixed_count):
			if fi != matched_idx and _rects_overlap(fixed_rect, level.fixed[fi]):
				return result
		for other: CatData in level.cats:
			if other != null and other != cat and fixed_rect.has_point(other.pos):
				return result
		if KindRules.unary_ok(level, cat, fixed_rect):
			result.append(fixed_rect)
		return result

	var blocked: PackedByteArray = PackedByteArray()
	blocked.resize(w * h)
	blocked.fill(0)
	for y: int in range(h):
		var row_offset: int = y * w
		for x: int in range(w):
			if not level.is_playable(Vector2i(x, y)):
				blocked[row_offset + x] = 1

	for other: CatData in level.cats:
		if other == null or other == cat:
			continue
		if level.in_bounds(other.pos):
			blocked[other.pos.y * w + other.pos.x] = 1

	for fr: Rect2i in level.fixed:
		if fr.size.x <= 0 or fr.size.y <= 0:
			continue
		var fx1: int = maxi(0, fr.position.x)
		var fy1: int = maxi(0, fr.position.y)
		var fx2: int = mini(w, fr.position.x + fr.size.x)
		var fy2: int = mini(h, fr.position.y + fr.size.y)
		for fy: int in range(fy1, fy2):
			var f_row: int = fy * w
			for fx: int in range(fx1, fx2):
				blocked[f_row + fx] = 1

	var cx: int = cat.pos.x
	var cy: int = cat.pos.y
	if blocked[cy * w + cx] != 0:
		return result

	var stride: int = w + 1
	var prefix: PackedInt32Array = PackedInt32Array()
	prefix.resize(stride * (h + 1))
	prefix.fill(0)
	for y: int in range(h):
		var row_sum: int = 0
		var b_row: int = y * w
		var p_prev: int = y * stride
		var p_curr: int = (y + 1) * stride
		for x: int in range(w):
			row_sum += int(blocked[b_row + x])
			prefix[p_curr + x + 1] = prefix[p_prev + x + 1] + row_sum

	if cat.kind == CatData.Kind.MYSTERY:
		var top_y: int = cy
		while top_y > 0 and blocked[(top_y - 1) * w + cx] == 0:
			top_y -= 1
		var bot_y: int = cy
		while bot_y + 1 < h and blocked[(bot_y + 1) * w + cx] == 0:
			bot_y += 1

		for ry: int in range(top_y, cy + 1):
			var p_top: int = ry * stride
			for ry_end: int in range(cy + 1, bot_y + 2):
				var p_bot: int = ry_end * stride
				var rh: int = ry_end - ry
				var x_lo: int = cx
				while x_lo > 0:
					var nx_l: int = x_lo - 1
					var col_sum_l: int = (
						prefix[p_bot + nx_l + 1]
						- prefix[p_top + nx_l + 1]
						- prefix[p_bot + nx_l]
						+ prefix[p_top + nx_l]
					)
					if col_sum_l != 0:
						break
					x_lo = nx_l
				var x_hi: int = cx
				while x_hi + 1 < w:
					var nx_r: int = x_hi + 1
					var col_sum_r: int = (
						prefix[p_bot + nx_r + 1]
						- prefix[p_top + nx_r + 1]
						- prefix[p_bot + nx_r]
						+ prefix[p_top + nx_r]
					)
					if col_sum_r != 0:
						break
					x_hi = nx_r
				for rx: int in range(x_lo, cx + 1):
					for rx_end: int in range(cx + 1, x_hi + 2):
						var rect: Rect2i = Rect2i(rx, ry, rx_end - rx, rh)
						if KindRules.unary_ok(level, cat, rect):
							result.append(rect)
		return result

	var n: int = cat.number
	if n <= 0:
		return result

	var max_rw: int = mini(n, w)
	for rw: int in range(1, max_rw + 1):
		if n % rw != 0:
			continue
		@warning_ignore("integer_division")
		var rh: int = n / rw
		if rh > h:
			continue
		if cat.kind == CatData.Kind.BOX and rw != rh:
			continue
		if cat.kind == CatData.Kind.LONG and rw != 1 and rh != 1:
			continue
		var min_x: int = maxi(0, cx - rw + 1)
		var max_x: int = mini(cx, w - rw)
		var min_y: int = maxi(0, cy - rh + 1)
		var max_y: int = mini(cy, h - rh)
		for ry: int in range(min_y, max_y + 1):
			var p_top: int = ry * stride
			var p_bot: int = (ry + rh) * stride
			for rx: int in range(min_x, max_x + 1):
				var rx_end: int = rx + rw
				var blocked_sum: int = (
					prefix[p_bot + rx_end]
					- prefix[p_top + rx_end]
					- prefix[p_bot + rx]
					+ prefix[p_top + rx]
				)
				if blocked_sum == 0:
					var rect: Rect2i = Rect2i(rx, ry, rw, rh)
					if KindRules.unary_ok(level, cat, rect):
						result.append(rect)

	return result


static func count_solutions(level: LevelData, limit: int = 2) -> int:
	last_node_count = 0
	var state: _SearchState = _build_state(level, limit, false)
	if state == null:
		return 0
	_search(state)
	last_node_count = state.node_count
	return state.solutions_found


static func solve(level: LevelData) -> Array[Rect2i]:
	last_node_count = 0
	var state: _SearchState = _build_state(level, 1, true)
	if state == null:
		return []
	_search(state)
	last_node_count = state.node_count
	return state.first_solution


static func solve_all(level: LevelData, limit: int = 2) -> Array:
	last_node_count = 0
	var state: _SearchState = _build_state(level, limit, true)
	if state == null:
		return []
	_search(state)
	last_node_count = state.node_count
	return state.solutions


static func _build_state(level: LevelData, limit: int, collect_solutions: bool) -> _SearchState:
	if level == null or limit <= 0:
		return null
	var w: int = level.width
	var h: int = level.height
	var cat_count: int = level.cats.size()
	if w <= 0 or h <= 0 or cat_count == 0:
		return null

	var cell_to_idx: PackedInt32Array = PackedInt32Array()
	cell_to_idx.resize(w * h)
	cell_to_idx.fill(-1)

	var playable_count: int = 0
	for y: int in range(h):
		var row_offset: int = y * w
		for x: int in range(w):
			if level.is_playable(Vector2i(x, y)):
				cell_to_idx[row_offset + x] = playable_count
				playable_count += 1

	if playable_count == 0:
		return null

	var cat_at_playable: PackedInt32Array = PackedInt32Array()
	cat_at_playable.resize(playable_count)
	cat_at_playable.fill(-1)

	for c_idx: int in range(cat_count):
		var cat: CatData = level.cats[c_idx]
		if cat == null or not level.is_playable(cat.pos):
			return null
		var p_idx: int = cell_to_idx[cat.pos.y * w + cat.pos.x]
		if cat_at_playable[p_idx] != -1:
			return null
		cat_at_playable[p_idx] = c_idx

	# Validate fixed rects and SLEEPY cat bijection
	var fixed_covered: PackedByteArray = PackedByteArray()
	fixed_covered.resize(playable_count)
	fixed_covered.fill(0)
	var sleepy_has_fixed: PackedByteArray = PackedByteArray()
	sleepy_has_fixed.resize(cat_count)
	sleepy_has_fixed.fill(0)
	var sleepy_area: PackedInt32Array = PackedInt32Array()
	sleepy_area.resize(cat_count)
	sleepy_area.fill(0)

	for fr: Rect2i in level.fixed:
		if fr.size.x <= 0 or fr.size.y <= 0:
			return null
		var found_cat_idx: int = -1
		for fy: int in range(fr.position.y, fr.position.y + fr.size.y):
			for fx: int in range(fr.position.x, fr.position.x + fr.size.x):
				if not level.is_playable(Vector2i(fx, fy)):
					return null
				var fp_idx: int = cell_to_idx[fy * w + fx]
				if fixed_covered[fp_idx] != 0:
					return null
				fixed_covered[fp_idx] = 1
				var ci: int = cat_at_playable[fp_idx]
				if ci != -1:
					if found_cat_idx != -1:
						return null
					found_cat_idx = ci
		if found_cat_idx == -1:
			return null
		if level.cats[found_cat_idx].kind != CatData.Kind.SLEEPY:
			return null
		sleepy_has_fixed[found_cat_idx] = 1
		sleepy_area[found_cat_idx] = fr.size.x * fr.size.y

	for c_idx: int in range(cat_count):
		if level.cats[c_idx].kind == CatData.Kind.SLEEPY and sleepy_has_fixed[c_idx] == 0:
			return null

	# Area sum and special kind index lists (never read MYSTERY cat.number)
	var known_area_sum: int = 0
	var mystery_cats: PackedInt32Array = PackedInt32Array()
	var grumpy_cats: PackedInt32Array = PackedInt32Array()
	var social_cats: PackedInt32Array = PackedInt32Array()

	for c_idx: int in range(cat_count):
		var cat: CatData = level.cats[c_idx]
		if cat.kind == CatData.Kind.MYSTERY:
			mystery_cats.append(c_idx)
		elif cat.kind == CatData.Kind.SLEEPY:
			known_area_sum += sleepy_area[c_idx]
		else:
			if cat.number <= 0:
				return null
			known_area_sum += cat.number
			if cat.kind == CatData.Kind.GRUMPY:
				grumpy_cats.append(c_idx)
			elif cat.kind == CatData.Kind.SOCIAL:
				social_cats.append(c_idx)

	var rem_mystery_area: int = playable_count - known_area_sum
	var mystery_count: int = mystery_cats.size()
	if mystery_count == 0:
		if rem_mystery_area != 0:
			return null
	else:
		if rem_mystery_area < mystery_count:
			return null

	# Resolve partners via KindRules.partner
	var cat_partner: PackedInt32Array = PackedInt32Array()
	cat_partner.resize(cat_count)
	cat_partner.fill(-1)
	var has_pairs: bool = false

	for c_idx: int in range(cat_count):
		var cat: CatData = level.cats[c_idx]
		var partner_cat: CatData = KindRules.partner(level, cat)
		if partner_cat != null:
			var partner_idx: int = level.cats.find(partner_cat)
			if partner_idx == -1 or partner_idx == c_idx:
				return null
			cat_partner[c_idx] = partner_idx
			has_pairs = true
		elif (
			cat.kind == CatData.Kind.TWIN
			or cat.kind == CatData.Kind.MIRROR
			or cat.kind == CatData.Kind.KITTEN
		):
			return null

	var pair_adj_start: PackedInt32Array = PackedInt32Array()
	var pair_adj_end: PackedInt32Array = PackedInt32Array()
	var pair_adj_flat: PackedInt32Array = PackedInt32Array()
	if has_pairs:
		pair_adj_start.resize(cat_count)
		pair_adj_end.resize(cat_count)
		for c_idx: int in range(cat_count):
			pair_adj_start[c_idx] = pair_adj_flat.size()
			var p_idx: int = cat_partner[c_idx]
			if p_idx != -1:
				pair_adj_flat.append(p_idx)
			for other_idx: int in range(cat_count):
				if other_idx != c_idx and other_idx != p_idx and cat_partner[other_idx] == c_idx:
					pair_adj_flat.append(other_idx)
			pair_adj_end[c_idx] = pair_adj_flat.size()

	# Generate raw candidates per cat with sound global/perimeter pre-filters
	var raw_rects: Array[Rect2i] = []
	var raw_start: PackedInt32Array = PackedInt32Array()
	raw_start.resize(cat_count)
	var raw_end: PackedInt32Array = PackedInt32Array()
	raw_end.resize(cat_count)
	var mystery_max_single: int = rem_mystery_area - maxi(0, mystery_count - 1)

	for c_idx: int in range(cat_count):
		var cat: CatData = level.cats[c_idx]
		var cands: Array[Rect2i] = candidates(level, cat)
		raw_start[c_idx] = raw_rects.size()
		for r: Rect2i in cands:
			if cat.kind == CatData.Kind.MYSTERY:
				var a: int = r.size.x * r.size.y
				if mystery_count == 1 and a != rem_mystery_area:
					continue
				if a > mystery_max_single:
					continue
			elif cat.kind == CatData.Kind.SOCIAL:
				var max_perim: int = _count_playable_perimeter_cells(cell_to_idx, w, h, r)
				if not KindRules.neighbours_ok(cat, max_perim, true):
					continue
			raw_rects.append(r)
		raw_end[c_idx] = raw_rects.size()
		if raw_end[c_idx] == raw_start[c_idx]:
			return null

	var raw_keep: PackedByteArray = PackedByteArray()
	raw_keep.resize(raw_rects.size())
	raw_keep.fill(1)

	# Arc consistency fixpoint on paired cats (TWIN, MIRROR, KITTEN, MOTHER)
	if has_pairs:
		var ac_changed: bool = true
		while ac_changed:
			ac_changed = false
			for c_idx: int in range(cat_count):
				var pa_s: int = pair_adj_start[c_idx]
				var pa_e: int = pair_adj_end[c_idx]
				if pa_s == pa_e:
					continue
				var cat_a: CatData = level.cats[c_idx]
				for pa_i: int in range(pa_s, pa_e):
					var other_idx: int = pair_adj_flat[pa_i]
					var cat_b: CatData = level.cats[other_idx]
					var check_fwd: bool = cat_partner[c_idx] == other_idx
					var check_rev: bool = cat_partner[other_idx] == c_idx
					var os: int = raw_start[other_idx]
					var oe: int = raw_end[other_idx]
					var alive_a: int = 0
					for ri: int in range(raw_start[c_idx], raw_end[c_idx]):
						if raw_keep[ri] == 0:
							continue
						var ra: Rect2i = raw_rects[ri]
						var supported: bool = false
						for rj: int in range(os, oe):
							if raw_keep[rj] == 0:
								continue
							var rb: Rect2i = raw_rects[rj]
							if _rects_overlap(ra, rb):
								continue
							if check_fwd and not KindRules.pair_ok(level, cat_a, ra, cat_b, rb):
								continue
							if check_rev and not KindRules.pair_ok(level, cat_b, rb, cat_a, ra):
								continue
							supported = true
							break
						if not supported:
							raw_keep[ri] = 0
							ac_changed = true
						else:
							alive_a += 1
					if alive_a == 0:
						return null

	# Compact surviving candidates into flat exact-cover CSR arrays
	var state: _SearchState = _SearchState.new()
	state.level = level
	state.width = w
	state.height = h
	state.cats = level.cats
	state.cat_count = cat_count
	state.playable_count = playable_count
	state.cell_to_idx = cell_to_idx
	state.limit = limit
	state.collect_solutions = collect_solutions

	state.covered.resize(playable_count)
	state.covered.fill(0)
	state.cell_options.resize(playable_count)
	state.cell_options.fill(0)

	state.cat_cand_start.resize(cat_count)
	state.cat_cand_end.resize(cat_count)
	state.cat_placed_cand.resize(cat_count)
	state.cat_placed_cand.fill(-1)

	for c_idx: int in range(cat_count):
		state.cat_cand_start[c_idx] = state.cand_rects.size()
		for ri: int in range(raw_start[c_idx], raw_end[c_idx]):
			if raw_keep[ri] == 0:
				continue
			var r: Rect2i = raw_rects[ri]
			var start_idx: int = state.cand_cell_flat.size()
			state.cand_rects.append(r)
			state.cand_cat.append(c_idx)
			for ry: int in range(r.position.y, r.position.y + r.size.y):
				var row_off: int = ry * w
				for rx: int in range(r.position.x, r.position.x + r.size.x):
					var p_idx: int = cell_to_idx[row_off + rx]
					state.cand_cell_flat.append(p_idx)
					state.cell_options[p_idx] += 1
			state.cand_cell_start.append(start_idx)
			state.cand_cell_end.append(state.cand_cell_flat.size())
		state.cat_cand_end[c_idx] = state.cand_rects.size()
		if state.cat_cand_end[c_idx] == state.cat_cand_start[c_idx]:
			return null

	for p: int in range(playable_count):
		if state.cell_options[p] == 0:
			return null

	state.cell_cand_start.resize(playable_count)
	state.cell_cand_end.resize(playable_count)
	var write_cursor: PackedInt32Array = PackedInt32Array()
	write_cursor.resize(playable_count)
	var offset: int = 0
	for p: int in range(playable_count):
		state.cell_cand_start[p] = offset
		write_cursor[p] = offset
		offset += state.cell_options[p]
		state.cell_cand_end[p] = offset

	state.cell_cand_flat.resize(offset)
	var num_cands: int = state.cand_rects.size()
	for cand_id: int in range(num_cands):
		var c_start: int = state.cand_cell_start[cand_id]
		var c_end: int = state.cand_cell_end[cand_id]
		for ci: int in range(c_start, c_end):
			var p_idx: int = state.cand_cell_flat[ci]
			var write_pos: int = write_cursor[p_idx]
			state.cell_cand_flat[write_pos] = cand_id
			write_cursor[p_idx] = write_pos + 1

	state.cand_alive.resize(num_cands)
	state.cand_alive.fill(1)

	state.has_pairs = has_pairs
	state.cat_partner = cat_partner
	state.pair_adj_start = pair_adj_start
	state.pair_adj_end = pair_adj_end
	state.pair_adj_flat = pair_adj_flat

	state.has_grumpy = not grumpy_cats.is_empty()
	state.grumpy_cats = grumpy_cats
	state.cat_is_grumpy.resize(cat_count)
	state.cat_is_grumpy.fill(0)
	for gi: int in range(grumpy_cats.size()):
		state.cat_is_grumpy[grumpy_cats[gi]] = 1
	state.cat_touch_count.resize(cat_count)
	state.cat_touch_count.fill(0)
	if state.has_grumpy:
		state.grumpy_trail.resize(cat_count * grumpy_cats.size())

	state.has_social = not social_cats.is_empty()
	state.social_cats = social_cats

	state.has_mystery = mystery_count > 0
	state.mystery_cats = mystery_cats
	state.cat_is_mystery.resize(cat_count)
	state.cat_is_mystery.fill(0)
	for mi: int in range(mystery_count):
		state.cat_is_mystery[mystery_cats[mi]] = 1
	state.mystery_min_tmp.resize(mystery_count)
	state.mystery_max_tmp.resize(mystery_count)
	state.rem_mystery_count = mystery_count
	state.rem_mystery_area = rem_mystery_area

	state.trail_cands.resize(num_cands)
	state.placed_cands.resize(cat_count)
	state.forced_cells.resize(playable_count)

	# Pre-place fixed SLEEPY blankets
	for c_idx: int in range(cat_count):
		if level.cats[c_idx].kind == CatData.Kind.SLEEPY:
			if not _place_candidate(state, state.cat_cand_start[c_idx]):
				return null

	# Initial mystery bounds tightening
	if state.has_mystery and state.rem_mystery_count > 0:
		if not _prune_mystery_areas(state):
			return null

	# Seed initial forced cells cleanly
	state.forced_top = 0
	for p: int in range(playable_count):
		if state.covered[p] == 0:
			var opts: int = state.cell_options[p]
			if opts == 0:
				return null
			if opts == 1:
				state.forced_cells[state.forced_top] = p
				state.forced_top += 1

	return state


static func _search(state: _SearchState) -> void:
	state.node_count += 1
	if state.solutions_found >= state.limit:
		return

	var saved_placed_top: int = state.placed_top
	var saved_trail_top: int = state.trail_top
	var saved_grumpy_top: int = state.grumpy_trail_top

	var best_cell: int = -1
	var best_count: int = 0
	var dead: bool = false

	while true:
		if state.covered_count == state.playable_count:
			if _verify_complete(state):
				state.solutions_found += 1
				if state.collect_solutions:
					var sol: Array[Rect2i] = _build_solution_rects(state)
					if state.first_solution.is_empty():
						state.first_solution = sol
					state.solutions.append(sol)
			dead = true
			break

		var propagated: bool = false
		while state.forced_top > 0:
			state.forced_top -= 1
			var fp: int = state.forced_cells[state.forced_top]
			if state.covered[fp] != 0:
				continue
			var fopts: int = state.cell_options[fp]
			if fopts == 0:
				dead = true
				break
			if fopts == 1:
				var f_cand: int = _find_single_alive_cand(state, fp)
				if f_cand == -1 or not _place_candidate(state, f_cand):
					dead = true
					break
				propagated = true
				if state.covered_count == state.playable_count:
					break
		if dead:
			break
		if propagated:
			continue

		best_cell = -1
		best_count = 1 << 30
		for p: int in range(state.playable_count):
			if state.covered[p] == 0:
				var opts: int = state.cell_options[p]
				if opts == 0:
					dead = true
					break
				if opts < best_count:
					best_count = opts
					best_cell = p
					if best_count == 1:
						break
		if dead or best_cell == -1:
			dead = true
			break
		if best_count == 1:
			var single_cand: int = _find_single_alive_cand(state, best_cell)
			if single_cand == -1 or not _place_candidate(state, single_cand):
				dead = true
				break
			continue
		break

	if not dead and state.solutions_found < state.limit:
		var c_start: int = state.cell_cand_start[best_cell]
		var c_end: int = state.cell_cand_end[best_cell]
		for idx: int in range(c_start, c_end):
			var cand_id: int = state.cell_cand_flat[idx]
			if state.cand_alive[cand_id] == 0:
				continue
			var b_placed_top: int = state.placed_top
			var b_trail_top: int = state.trail_top
			var b_grumpy_top: int = state.grumpy_trail_top
			state.forced_top = 0
			if _place_candidate(state, cand_id):
				_search(state)
			_undo_to(state, b_placed_top, b_trail_top, b_grumpy_top)
			if state.solutions_found >= state.limit:
				break

	_undo_to(state, saved_placed_top, saved_trail_top, saved_grumpy_top)


static func _find_single_alive_cand(state: _SearchState, cell_idx: int) -> int:
	var cs: int = state.cell_cand_start[cell_idx]
	var ce: int = state.cell_cand_end[cell_idx]
	for i: int in range(cs, ce):
		var cid: int = state.cell_cand_flat[i]
		if state.cand_alive[cid] != 0:
			return cid
	return -1


static func _kill_candidate(state: _SearchState, cid: int) -> bool:
	state.cand_alive[cid] = 0
	var t: int = state.trail_top
	state.trail_cands[t] = cid
	state.trail_top = t + 1
	var ok: bool = true
	var cs: int = state.cand_cell_start[cid]
	var ce: int = state.cand_cell_end[cid]
	for k: int in range(cs, ce):
		var p: int = state.cand_cell_flat[k]
		var next_opts: int = state.cell_options[p] - 1
		state.cell_options[p] = next_opts
		if state.covered[p] == 0:
			if next_opts == 0:
				ok = false
			elif next_opts == 1 and state.forced_top < state.playable_count:
				state.forced_cells[state.forced_top] = p
				state.forced_top += 1
	return ok


static func _place_candidate(state: _SearchState, cand_id: int) -> bool:
	var cat_idx: int = state.cand_cat[cand_id]
	var cs: int = state.cand_cell_start[cand_id]
	var ce: int = state.cand_cell_end[cand_id]
	var cand_area: int = ce - cs

	state.covered_count += cand_area
	for i: int in range(cs, ce):
		state.covered[state.cand_cell_flat[i]] = 1

	state.placed_cands[state.placed_top] = cand_id
	state.placed_top += 1
	state.cat_placed_cand[cat_idx] = cand_id

	var is_mystery: bool = state.has_mystery and state.cat_is_mystery[cat_idx] != 0
	if is_mystery:
		state.rem_mystery_count -= 1
		state.rem_mystery_area -= cand_area

	var mystery_touched: bool = is_mystery
	for i: int in range(cs, ce):
		var cell_idx: int = state.cand_cell_flat[i]
		var cc_start: int = state.cell_cand_start[cell_idx]
		var cc_end: int = state.cell_cand_end[cell_idx]
		for j: int in range(cc_start, cc_end):
			var other_id: int = state.cell_cand_flat[j]
			if state.cand_alive[other_id] != 0:
				if state.has_mystery and not mystery_touched:
					if state.cat_is_mystery[state.cand_cat[other_id]] != 0:
						mystery_touched = true
				if not _kill_candidate(state, other_id):
					return false

	if state.has_pairs:
		var pa_start: int = state.pair_adj_start[cat_idx]
		var pa_end: int = state.pair_adj_end[cat_idx]
		if pa_start < pa_end:
			var r_new: Rect2i = state.cand_rects[cand_id]
			var cat_new: CatData = state.cats[cat_idx]
			for pi: int in range(pa_start, pa_end):
				var other_cat_idx: int = state.pair_adj_flat[pi]
				var other_cat: CatData = state.cats[other_cat_idx]
				var check_fwd: bool = state.cat_partner[cat_idx] == other_cat_idx
				var check_rev: bool = state.cat_partner[other_cat_idx] == cat_idx
				var other_placed: int = state.cat_placed_cand[other_cat_idx]
				if other_placed != -1:
					var other_r: Rect2i = state.cand_rects[other_placed]
					if check_fwd and not KindRules.pair_ok(state.level, cat_new, r_new, other_cat, other_r):
						return false
					if check_rev and not KindRules.pair_ok(state.level, other_cat, other_r, cat_new, r_new):
						return false
				else:
					var ocs: int = state.cat_cand_start[other_cat_idx]
					var oce: int = state.cat_cand_end[other_cat_idx]
					for oc: int in range(ocs, oce):
						if state.cand_alive[oc] == 0:
							continue
						var oc_r: Rect2i = state.cand_rects[oc]
						var pair_valid: bool = true
						if check_fwd and not KindRules.pair_ok(state.level, cat_new, r_new, other_cat, oc_r):
							pair_valid = false
						if pair_valid and check_rev and not KindRules.pair_ok(state.level, other_cat, oc_r, cat_new, r_new):
							pair_valid = false
						if not pair_valid:
							if not _kill_candidate(state, oc):
								return false

	if state.has_grumpy:
		var r_grump: Rect2i = state.cand_rects[cand_id]
		if state.cat_is_grumpy[cat_idx] != 0:
			var my_touches: int = 0
			for pi: int in range(state.placed_top - 1):
				var prev_cand: int = state.placed_cands[pi]
				if _rects_touch_edge(r_grump, state.cand_rects[prev_cand]):
					my_touches += 1
			state.cat_touch_count[cat_idx] = my_touches
			if not KindRules.neighbours_ok(state.cats[cat_idx], my_touches, false):
				return false
			if not KindRules.neighbours_ok(state.cats[cat_idx], my_touches + 1, false):
				if _has_uncovered_perimeter_cell(state, r_grump):
					return false

		for gi: int in range(state.grumpy_cats.size()):
			var g_idx: int = state.grumpy_cats[gi]
			if g_idx == cat_idx:
				continue
			var g_cand: int = state.cat_placed_cand[g_idx]
			if g_cand == -1:
				continue
			var g_rect: Rect2i = state.cand_rects[g_cand]
			if _rects_touch_edge(r_grump, g_rect):
				var next_t: int = state.cat_touch_count[g_idx] + 1
				state.cat_touch_count[g_idx] = next_t
				state.grumpy_trail[state.grumpy_trail_top] = g_idx
				state.grumpy_trail_top += 1
				if not KindRules.neighbours_ok(state.cats[g_idx], next_t, false):
					return false
				if not KindRules.neighbours_ok(state.cats[g_idx], next_t + 1, false):
					if _has_uncovered_perimeter_cell(state, g_rect):
						return false

	if mystery_touched:
		if not _prune_mystery_areas(state):
			return false

	if state.has_social:
		for si: int in range(state.social_cats.size()):
			var s_idx: int = state.social_cats[si]
			var s_cand: int = state.cat_placed_cand[s_idx]
			if s_cand == -1:
				continue
			var s_rect: Rect2i = state.cand_rects[s_cand]
			var s_touches: int = 0
			for pi: int in range(state.placed_top):
				var pc: int = state.placed_cands[pi]
				if pc != s_cand and _rects_touch_edge(s_rect, state.cand_rects[pc]):
					s_touches += 1
			if KindRules.neighbours_ok(state.cats[s_idx], s_touches, true):
				continue
			var uncov_perim: int = _count_uncovered_perimeter_cells(state, s_rect)
			if not KindRules.neighbours_ok(state.cats[s_idx], s_touches + uncov_perim, true):
				return false

	return true


static func _prune_mystery_areas(state: _SearchState) -> bool:
	var rem_count: int = state.rem_mystery_count
	var rem_area: int = state.rem_mystery_area
	if rem_count == 0:
		return rem_area == 0
	if rem_area < rem_count:
		return false

	var m_total: int = state.mystery_cats.size()
	var changed: bool = true
	while changed:
		changed = false
		var min_sum: int = 0
		var max_sum: int = 0
		for mi: int in range(m_total):
			var c_idx: int = state.mystery_cats[mi]
			if state.cat_placed_cand[c_idx] != -1:
				state.mystery_min_tmp[mi] = 0
				state.mystery_max_tmp[mi] = 0
				continue
			var lo: int = 1 << 30
			var hi: int = 0
			var cs: int = state.cat_cand_start[c_idx]
			var ce: int = state.cat_cand_end[c_idx]
			for cid: int in range(cs, ce):
				if state.cand_alive[cid] != 0:
					var a: int = state.cand_cell_end[cid] - state.cand_cell_start[cid]
					if a < lo:
						lo = a
					if a > hi:
						hi = a
			if hi == 0:
				return false
			state.mystery_min_tmp[mi] = lo
			state.mystery_max_tmp[mi] = hi
			min_sum += lo
			max_sum += hi

		if min_sum > rem_area or max_sum < rem_area:
			return false

		for mi: int in range(m_total):
			var c_idx: int = state.mystery_cats[mi]
			if state.cat_placed_cand[c_idx] != -1:
				continue
			var lo: int = state.mystery_min_tmp[mi]
			var hi: int = state.mystery_max_tmp[mi]
			var min_needed: int = rem_area - (max_sum - hi)
			var max_allowed: int = rem_area - (min_sum - lo)
			if min_needed <= lo and max_allowed >= hi:
				continue
			var cs: int = state.cat_cand_start[c_idx]
			var ce: int = state.cat_cand_end[c_idx]
			for cid: int in range(cs, ce):
				if state.cand_alive[cid] != 0:
					var a: int = state.cand_cell_end[cid] - state.cand_cell_start[cid]
					if a < min_needed or a > max_allowed:
						changed = true
						if not _kill_candidate(state, cid):
							return false

	return true


static func _undo_to(
	state: _SearchState,
	saved_placed_top: int,
	saved_trail_top: int,
	saved_grumpy_top: int
) -> void:
	state.forced_top = 0

	while state.grumpy_trail_top > saved_grumpy_top:
		state.grumpy_trail_top -= 1
		var g_idx: int = state.grumpy_trail[state.grumpy_trail_top]
		state.cat_touch_count[g_idx] -= 1

	while state.trail_top > saved_trail_top:
		state.trail_top -= 1
		var cid: int = state.trail_cands[state.trail_top]
		state.cand_alive[cid] = 1
		var cs: int = state.cand_cell_start[cid]
		var ce: int = state.cand_cell_end[cid]
		for k: int in range(cs, ce):
			state.cell_options[state.cand_cell_flat[k]] += 1

	while state.placed_top > saved_placed_top:
		state.placed_top -= 1
		var cand_id: int = state.placed_cands[state.placed_top]
		var cat_idx: int = state.cand_cat[cand_id]
		state.cat_placed_cand[cat_idx] = -1
		if state.has_grumpy:
			state.cat_touch_count[cat_idx] = 0
		var cs: int = state.cand_cell_start[cand_id]
		var ce: int = state.cand_cell_end[cand_id]
		var area: int = ce - cs
		if state.has_mystery and state.cat_is_mystery[cat_idx] != 0:
			state.rem_mystery_count += 1
			state.rem_mystery_area += area
		for i: int in range(cs, ce):
			state.covered[state.cand_cell_flat[i]] = 0
		state.covered_count -= area


static func _verify_complete(state: _SearchState) -> bool:
	if state.placed_top != state.cat_count:
		return false

	if state.has_pairs:
		for c_idx: int in range(state.cat_count):
			var p_idx: int = state.cat_partner[c_idx]
			if p_idx != -1:
				var rc: Rect2i = state.cand_rects[state.cat_placed_cand[c_idx]]
				var rp: Rect2i = state.cand_rects[state.cat_placed_cand[p_idx]]
				if not KindRules.pair_ok(state.level, state.cats[c_idx], rc, state.cats[p_idx], rp):
					return false

	if state.has_grumpy:
		for gi: int in range(state.grumpy_cats.size()):
			var g_idx: int = state.grumpy_cats[gi]
			var rg: Rect2i = state.cand_rects[state.cat_placed_cand[g_idx]]
			var touches: int = 0
			for j: int in range(state.cat_count):
				if j != g_idx and _rects_touch_edge(rg, state.cand_rects[state.cat_placed_cand[j]]):
					touches += 1
			if not KindRules.neighbours_ok(state.cats[g_idx], touches, true):
				return false

	if state.has_social:
		for si: int in range(state.social_cats.size()):
			var s_idx: int = state.social_cats[si]
			var rs: Rect2i = state.cand_rects[state.cat_placed_cand[s_idx]]
			var touches: int = 0
			for j: int in range(state.cat_count):
				if j != s_idx and _rects_touch_edge(rs, state.cand_rects[state.cat_placed_cand[j]]):
					touches += 1
			if not KindRules.neighbours_ok(state.cats[s_idx], touches, true):
				return false

	return true


static func _build_solution_rects(state: _SearchState) -> Array[Rect2i]:
	var result: Array[Rect2i] = []
	result.resize(state.cat_count)
	for c_idx: int in range(state.cat_count):
		result[c_idx] = state.cand_rects[state.cat_placed_cand[c_idx]]
	return result


static func _rects_overlap(a: Rect2i, b: Rect2i) -> bool:
	if a.size.x <= 0 or a.size.y <= 0 or b.size.x <= 0 or b.size.y <= 0:
		return false
	return (
		a.position.x < b.position.x + b.size.x
		and b.position.x < a.position.x + a.size.x
		and a.position.y < b.position.y + b.size.y
		and b.position.y < a.position.y + a.size.y
	)


static func _rects_touch_edge(a: Rect2i, b: Rect2i) -> bool:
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


static func _count_playable_perimeter_cells(
	cell_to_idx: PackedInt32Array,
	w: int,
	h: int,
	r: Rect2i
) -> int:
	var count: int = 0
	var x1: int = r.position.x
	var y1: int = r.position.y
	var x2: int = x1 + r.size.x
	var y2: int = y1 + r.size.y
	if y1 > 0:
		var top_off: int = (y1 - 1) * w
		for x: int in range(x1, x2):
			if cell_to_idx[top_off + x] != -1:
				count += 1
	if y2 < h:
		var bot_off: int = y2 * w
		for x: int in range(x1, x2):
			if cell_to_idx[bot_off + x] != -1:
				count += 1
	if x1 > 0:
		var lx: int = x1 - 1
		for y: int in range(y1, y2):
			if cell_to_idx[y * w + lx] != -1:
				count += 1
	if x2 < w:
		for y: int in range(y1, y2):
			if cell_to_idx[y * w + x2] != -1:
				count += 1
	return count


static func _has_uncovered_perimeter_cell(state: _SearchState, r: Rect2i) -> bool:
	var w: int = state.width
	var h: int = state.height
	var x1: int = r.position.x
	var y1: int = r.position.y
	var x2: int = x1 + r.size.x
	var y2: int = y1 + r.size.y
	if y1 > 0:
		var top_off: int = (y1 - 1) * w
		for x: int in range(x1, x2):
			var p: int = state.cell_to_idx[top_off + x]
			if p != -1 and state.covered[p] == 0:
				return true
	if y2 < h:
		var bot_off: int = y2 * w
		for x: int in range(x1, x2):
			var p: int = state.cell_to_idx[bot_off + x]
			if p != -1 and state.covered[p] == 0:
				return true
	if x1 > 0:
		var lx: int = x1 - 1
		for y: int in range(y1, y2):
			var p: int = state.cell_to_idx[y * w + lx]
			if p != -1 and state.covered[p] == 0:
				return true
	if x2 < w:
		for y: int in range(y1, y2):
			var p: int = state.cell_to_idx[y * w + x2]
			if p != -1 and state.covered[p] == 0:
				return true
	return false


static func _count_uncovered_perimeter_cells(state: _SearchState, r: Rect2i) -> int:
	var count: int = 0
	var w: int = state.width
	var h: int = state.height
	var x1: int = r.position.x
	var y1: int = r.position.y
	var x2: int = x1 + r.size.x
	var y2: int = y1 + r.size.y
	if y1 > 0:
		var top_off: int = (y1 - 1) * w
		for x: int in range(x1, x2):
			var p: int = state.cell_to_idx[top_off + x]
			if p != -1 and state.covered[p] == 0:
				count += 1
	if y2 < h:
		var bot_off: int = y2 * w
		for x: int in range(x1, x2):
			var p: int = state.cell_to_idx[bot_off + x]
			if p != -1 and state.covered[p] == 0:
				count += 1
	if x1 > 0:
		var lx: int = x1 - 1
		for y: int in range(y1, y2):
			var p: int = state.cell_to_idx[y * w + lx]
			if p != -1 and state.covered[p] == 0:
				count += 1
	if x2 < w:
		for y: int in range(y1, y2):
			var p: int = state.cell_to_idx[y * w + x2]
			if p != -1 and state.covered[p] == 0:
				count += 1
	return count
