class_name Solver
extends RefCounted

## Simple Day 2 Shikaku solver supporting NORMAL cats, obstacles, and void cells.
## Uses exact-cover backtracking with Minimum Remaining Values (MRV) cell selection
## and incremental option tracking.


class _SearchState:
	var playable_count: int = 0
	var covered_count: int = 0
	var covered: PackedByteArray = PackedByteArray()
	var cell_options: PackedInt32Array = PackedInt32Array()
	var cell_cand_start: PackedInt32Array = PackedInt32Array()
	var cell_cand_end: PackedInt32Array = PackedInt32Array()
	var cell_cand_flat: PackedInt32Array = PackedInt32Array()
	var cand_rects: Array[Rect2i] = []
	var cand_cell_start: PackedInt32Array = PackedInt32Array()
	var cand_cell_end: PackedInt32Array = PackedInt32Array()
	var cand_cell_flat: PackedInt32Array = PackedInt32Array()
	var cand_blocked: PackedInt32Array = PackedInt32Array()
	var chosen: Array[Rect2i] = []
	var first_solution: Array[Rect2i] = []
	var solutions_found: int = 0
	var limit: int = 2
	var collect_first: bool = false


static func candidates(level: LevelData, cat: CatData) -> Array[Rect2i]:
	var result: Array[Rect2i] = []
	if level == null or cat == null:
		return result
	var w: int = level.width
	var h: int = level.height
	var n: int = cat.number
	if w <= 0 or h <= 0 or n <= 0:
		return result
	if not level.is_playable(cat.pos):
		return result

	var blocked: PackedByteArray = PackedByteArray()
	blocked.resize(w * h)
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

	if blocked[cat.pos.y * w + cat.pos.x] != 0:
		return result

	var stride: int = w + 1
	var prefix: PackedInt32Array = PackedInt32Array()
	prefix.resize(stride * (h + 1))
	for y: int in range(h):
		var row_sum: int = 0
		var b_row: int = y * w
		var p_prev: int = y * stride
		var p_curr: int = (y + 1) * stride
		for x: int in range(w):
			row_sum += int(blocked[b_row + x])
			prefix[p_curr + x + 1] = prefix[p_prev + x + 1] + row_sum

	var cx: int = cat.pos.x
	var cy: int = cat.pos.y
	var max_rw: int = mini(n, w)
	for rw: int in range(1, max_rw + 1):
		if n % rw != 0:
			continue
		@warning_ignore("integer_division")
		var rh: int = n / rw
		if rh > h:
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
					result.append(Rect2i(rx, ry, rw, rh))

	return result


static func count_solutions(level: LevelData, limit: int = 2) -> int:
	var state: _SearchState = _build_state(level, limit, false)
	if state == null:
		return 0
	_search(state)
	return state.solutions_found


static func solve(level: LevelData) -> Array[Rect2i]:
	var state: _SearchState = _build_state(level, 1, true)
	if state == null:
		return []
	_search(state)
	return state.first_solution


static func _build_state(level: LevelData, limit: int, collect_first: bool) -> _SearchState:
	if level == null or limit <= 0:
		return null
	var w: int = level.width
	var h: int = level.height
	if w <= 0 or h <= 0 or level.cats.is_empty():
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

	var seen_cats: PackedByteArray = PackedByteArray()
	seen_cats.resize(playable_count)
	var area_sum: int = 0
	for cat: CatData in level.cats:
		if cat == null or cat.number <= 0:
			return null
		if not level.is_playable(cat.pos):
			return null
		var p_idx: int = cell_to_idx[cat.pos.y * w + cat.pos.x]
		if seen_cats[p_idx] != 0:
			return null
		seen_cats[p_idx] = 1
		area_sum += cat.number

	if area_sum != playable_count:
		return null

	var state: _SearchState = _SearchState.new()
	state.playable_count = playable_count
	state.limit = limit
	state.collect_first = collect_first
	state.covered.resize(playable_count)
	state.cell_options.resize(playable_count)

	for cat: CatData in level.cats:
		var cands: Array[Rect2i] = candidates(level, cat)
		if cands.is_empty():
			return null
		for r: Rect2i in cands:
			var start_idx: int = state.cand_cell_flat.size()
			state.cand_rects.append(r)
			for ry: int in range(r.position.y, r.position.y + r.size.y):
				var row_offset: int = ry * w
				for rx: int in range(r.position.x, r.position.x + r.size.x):
					var p_idx: int = cell_to_idx[row_offset + rx]
					state.cand_cell_flat.append(p_idx)
					state.cell_options[p_idx] += 1
			var end_idx: int = state.cand_cell_flat.size()
			state.cand_cell_start.append(start_idx)
			state.cand_cell_end.append(end_idx)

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

	state.cand_blocked.resize(num_cands)
	return state


static func _search(state: _SearchState) -> void:
	if state.solutions_found >= state.limit:
		return
	if state.covered_count == state.playable_count:
		state.solutions_found += 1
		if state.collect_first and state.first_solution.is_empty():
			state.first_solution = state.chosen.duplicate()
		return

	var best_cell: int = -1
	var best_count: int = 1 << 30
	for p: int in range(state.playable_count):
		if state.covered[p] == 0:
			var opts: int = state.cell_options[p]
			if opts == 0:
				return
			if opts < best_count:
				best_count = opts
				best_cell = p
				if best_count == 1:
					break

	if best_cell == -1:
		return

	var c_start: int = state.cell_cand_start[best_cell]
	var c_end: int = state.cell_cand_end[best_cell]
	for idx: int in range(c_start, c_end):
		var cand_id: int = state.cell_cand_flat[idx]
		if state.cand_blocked[cand_id] != 0:
			continue

		if _place_candidate(state, cand_id):
			_search(state)
		_unplace_candidate(state, cand_id)

		if state.solutions_found >= state.limit:
			return


static func _place_candidate(state: _SearchState, cand_id: int) -> bool:
	var dead_end: bool = false
	var start: int = state.cand_cell_start[cand_id]
	var end: int = state.cand_cell_end[cand_id]
	state.covered_count += end - start
	for i: int in range(start, end):
		var cell_idx: int = state.cand_cell_flat[i]
		state.covered[cell_idx] = 1

	for i: int in range(start, end):
		var cell_idx: int = state.cand_cell_flat[i]
		var cc_start: int = state.cell_cand_start[cell_idx]
		var cc_end: int = state.cell_cand_end[cell_idx]
		for j: int in range(cc_start, cc_end):
			var other_id: int = state.cell_cand_flat[j]
			var prev_blocked: int = state.cand_blocked[other_id]
			state.cand_blocked[other_id] = prev_blocked + 1
			if prev_blocked == 0:
				var o_start: int = state.cand_cell_start[other_id]
				var o_end: int = state.cand_cell_end[other_id]
				for k: int in range(o_start, o_end):
					var affected_cell: int = state.cand_cell_flat[k]
					var next_opts: int = state.cell_options[affected_cell] - 1
					state.cell_options[affected_cell] = next_opts
					if next_opts == 0 and state.covered[affected_cell] == 0:
						dead_end = true

	if state.collect_first:
		state.chosen.append(state.cand_rects[cand_id])

	return not dead_end


static func _unplace_candidate(state: _SearchState, cand_id: int) -> void:
	if state.collect_first:
		state.chosen.pop_back()

	var start: int = state.cand_cell_start[cand_id]
	var end: int = state.cand_cell_end[cand_id]
	for i: int in range(start, end):
		var cell_idx: int = state.cand_cell_flat[i]
		var cc_start: int = state.cell_cand_start[cell_idx]
		var cc_end: int = state.cell_cand_end[cell_idx]
		for j: int in range(cc_start, cc_end):
			var other_id: int = state.cell_cand_flat[j]
			var next_blocked: int = state.cand_blocked[other_id] - 1
			state.cand_blocked[other_id] = next_blocked
			if next_blocked == 0:
				var o_start: int = state.cand_cell_start[other_id]
				var o_end: int = state.cand_cell_end[other_id]
				for k: int in range(o_start, o_end):
					var affected_cell: int = state.cand_cell_flat[k]
					state.cell_options[affected_cell] += 1

	for i: int in range(start, end):
		var cell_idx: int = state.cand_cell_flat[i]
		state.covered[cell_idx] = 0
	state.covered_count -= end - start
