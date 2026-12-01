class_name Tiling
extends RefCounted

## Board rectangle partitioning, mirror carving, adjacency, and window helpers
## for Day 6 deterministic level generation.

const _SHAPE_BUCKET_SIDE: int = 32
const _SHAPE_BUCKET_SIZE: int = _SHAPE_BUCKET_SIDE * _SHAPE_BUCKET_SIDE


class _PartitionState:
	extends RefCounted

	var width: int = 0
	var height: int = 0
	var total_cells: int = 0
	var occ: PackedByteArray = PackedByteArray()
	var min_area: int = 1
	var max_area: int = 9
	var max_ones: int = 0
	var ones_used: int = 0
	var total_playable: int = 0
	var playable_rem: int = 0
	var soft_shape_cap: int = 2
	var shape_counts: PackedInt32Array = PackedInt32Array()
	var rng: RandomNumberGenerator = null
	var rects: Array[Rect2i] = []
	var nodes: int = 0
	var node_limit: int = 400
	var hit_limit: bool = false


static func partition(
	width: int,
	height: int,
	cells: PackedByteArray,
	rng: RandomNumberGenerator,
	min_area: int,
	max_area: int,
	pre: Array[Rect2i] = []
) -> Array[Rect2i]:
	var empty_result: Array[Rect2i] = []
	if width <= 0 or height <= 0 or rng == null:
		return empty_result
	var total: int = width * height
	if cells.size() != total:
		return empty_result
	if min_area < 1 or max_area < min_area:
		return empty_result

	var base_occ: PackedByteArray = PackedByteArray()
	base_occ.resize(total)
	var total_playable: int = 0
	for i: int in range(total):
		if cells[i] == LevelData.CELL_EMPTY:
			base_occ[i] = 0
			total_playable += 1
		else:
			base_occ[i] = 1

	if total_playable == 0:
		return empty_result

	var base_shape_counts: PackedInt32Array = PackedInt32Array()
	base_shape_counts.resize(_SHAPE_BUCKET_SIZE)
	base_shape_counts.fill(0)

	var pre_covered: int = 0
	for pr: Rect2i in pre:
		if pr.size.x <= 0 or pr.size.y <= 0:
			return empty_result
		var px1: int = pr.position.x
		var py1: int = pr.position.y
		var px2: int = px1 + pr.size.x
		var py2: int = py1 + pr.size.y
		if px1 < 0 or py1 < 0 or px2 > width or py2 > height:
			return empty_result
		for y: int in range(py1, py2):
			var row_off: int = y * width
			for x: int in range(px1, px2):
				var ci: int = row_off + x
				if base_occ[ci] != 0:
					return empty_result
				base_occ[ci] = 1
				pre_covered += 1
		var p_min_s: int = mini(pr.size.x, pr.size.y)
		var p_max_s: int = maxi(pr.size.x, pr.size.y)
		if p_min_s < _SHAPE_BUCKET_SIDE and p_max_s < _SHAPE_BUCKET_SIDE:
			base_shape_counts[p_min_s * _SHAPE_BUCKET_SIDE + p_max_s] += 1

	var playable_rem: int = total_playable - pre_covered
	if playable_rem == 0:
		var only_pre: Array[Rect2i] = []
		for pr: Rect2i in pre:
			only_pre.append(pr)
		return only_pre

	if playable_rem < min_area:
		return empty_result
	if min_area == max_area and (playable_rem % min_area) != 0:
		return empty_result

	var pre_isolated: int = _count_isolated_uncovered(base_occ, width, height)
	if min_area >= 2 and pre_isolated > 0:
		return empty_result

	var added: Array[Rect2i] = []
	if min_area == 1 and max_area == 1:
		added = _run_partition_pass(
			width,
			height,
			base_occ,
			base_shape_counts,
			total_playable,
			playable_rem,
			1,
			1,
			playable_rem,
			1,
			playable_rem + 16,
			rng
		)
	elif min_area == 1:
		var extra_ones: int = 0
		if playable_rem >= 40:
			@warning_ignore("integer_division")
			extra_ones = maxi(1, playable_rem / 50)
		elif playable_rem >= 12:
			extra_ones = 1
		var strict_limit: int = maxi(300, playable_rem * 3)
		added = _run_partition_pass(
			width,
			height,
			base_occ,
			base_shape_counts,
			total_playable,
			playable_rem,
			min_area,
			max_area,
			pre_isolated + extra_ones,
			6,
			strict_limit,
			rng
		)
		if added.is_empty():
			var fallback_limit: int = maxi(600, playable_rem * 5)
			added = _run_partition_pass(
				width,
				height,
				base_occ,
				base_shape_counts,
				total_playable,
				playable_rem,
				min_area,
				max_area,
				playable_rem,
				4,
				fallback_limit,
				rng
			)
	else:
		var normal_limit: int = maxi(400, playable_rem * 4)
		added = _run_partition_pass(
			width,
			height,
			base_occ,
			base_shape_counts,
			total_playable,
			playable_rem,
			min_area,
			max_area,
			0,
			12,
			normal_limit,
			rng
		)
		if added.is_empty():
			var deep_limit: int = maxi(1200, playable_rem * 10)
			added = _run_partition_pass(
				width,
				height,
				base_occ,
				base_shape_counts,
				total_playable,
				playable_rem,
				min_area,
				max_area,
				0,
				4,
				deep_limit,
				rng
			)

	if added.is_empty():
		return empty_result

	var out: Array[Rect2i] = []
	for pr: Rect2i in pre:
		out.append(pr)
	for r: Rect2i in added:
		out.append(r)
	return out


static func carve_mirror_pair(
	width: int,
	height: int,
	cells: PackedByteArray,
	rng: RandomNumberGenerator,
	area: int,
	taken: Array[Rect2i]
) -> Array[Rect2i]:
	var empty_result: Array[Rect2i] = []
	if width < 2 or height <= 0 or area <= 0 or rng == null:
		return empty_result
	var total: int = width * height
	if cells.size() != total:
		return empty_result

	@warning_ignore("integer_division")
	var half_w: int = width / 2
	if half_w <= 0:
		return empty_result

	var blocked: PackedByteArray = PackedByteArray()
	blocked.resize(total)
	for i: int in range(total):
		blocked[i] = 0 if cells[i] == LevelData.CELL_EMPTY else 1

	for tr: Rect2i in taken:
		if tr.size.x <= 0 or tr.size.y <= 0:
			continue
		var tx1: int = maxi(0, tr.position.x)
		var ty1: int = maxi(0, tr.position.y)
		var tx2: int = mini(width, tr.position.x + tr.size.x)
		var ty2: int = mini(height, tr.position.y + tr.size.y)
		for y: int in range(ty1, ty2):
			var row_off: int = y * width
			for x: int in range(tx1, tx2):
				blocked[row_off + x] = 1

	var stride: int = width + 1
	var prefix: PackedInt32Array = PackedInt32Array()
	prefix.resize(stride * (height + 1))
	prefix.fill(0)
	for y: int in range(height):
		var row_sum: int = 0
		var b_row: int = y * width
		var p_prev: int = y * stride
		var p_curr: int = (y + 1) * stride
		for x: int in range(width):
			row_sum += int(blocked[b_row + x])
			prefix[p_curr + x + 1] = prefix[p_prev + x + 1] + row_sum

	var cands_left: Array[Rect2i] = []
	var cands_right: Array[Rect2i] = []
	var weights: PackedInt32Array = PackedInt32Array()

	var max_rw: int = mini(area, half_w)
	for rw: int in range(1, max_rw + 1):
		if area % rw != 0:
			continue
		@warning_ignore("integer_division")
		var rh: int = area / rw
		if rh > height:
			continue
		var base_w: int = _shape_base_weight(rw, rh)
		var max_rx: int = half_w - rw
		var max_ry: int = height - rh
		for ry: int in range(0, max_ry + 1):
			var p_top: int = ry * stride
			var p_bot: int = (ry + rh) * stride
			for rx: int in range(0, max_rx + 1):
				var rx_end: int = rx + rw
				var sum_l: int = (
					prefix[p_bot + rx_end]
					- prefix[p_top + rx_end]
					- prefix[p_bot + rx]
					+ prefix[p_top + rx]
				)
				if sum_l != 0:
					continue
				var mx: int = width - rx - rw
				var mx_end: int = mx + rw
				var sum_r: int = (
					prefix[p_bot + mx_end]
					- prefix[p_top + mx_end]
					- prefix[p_bot + mx]
					+ prefix[p_top + mx]
				)
				if sum_r != 0:
					continue
				cands_left.append(Rect2i(rx, ry, rw, rh))
				cands_right.append(Rect2i(mx, ry, rw, rh))
				weights.append(base_w)

	if cands_left.is_empty():
		return empty_result

	var total_w: int = 0
	for i: int in range(weights.size()):
		total_w += weights[i]
	var roll: int = rng.randi_range(1, total_w)
	var acc: int = 0
	var picked: int = cands_left.size() - 1
	for i: int in range(weights.size()):
		acc += weights[i]
		if roll <= acc:
			picked = i
			break

	var out: Array[Rect2i] = [cands_left[picked], cands_right[picked]]
	return out


static func neighbours(rects: Array[Rect2i]) -> Array[PackedInt32Array]:
	var n: int = rects.size()
	var result: Array[PackedInt32Array] = []
	for i: int in range(n):
		var adj: PackedInt32Array = PackedInt32Array()
		var a: Rect2i = rects[i]
		if a.size.x > 0 and a.size.y > 0:
			var ax1: int = a.position.x
			var ay1: int = a.position.y
			var ax2: int = ax1 + a.size.x
			var ay2: int = ay1 + a.size.y
			for j: int in range(n):
				if j == i:
					continue
				var b: Rect2i = rects[j]
				if b.size.x <= 0 or b.size.y <= 0:
					continue
				var bx1: int = b.position.x
				var by1: int = b.position.y
				var bx2: int = bx1 + b.size.x
				var by2: int = by1 + b.size.y
				var shares_v: bool = (ax2 == bx1 or bx2 == ax1) and (ay1 < by2 and by1 < ay2)
				var shares_h: bool = (ay2 == by1 or by2 == ay1) and (ax1 < bx2 and bx1 < ax2)
				if shares_v or shares_h:
					adj.append(j)
		result.append(adj)
	return result


static func touches_window(width: int, height: int, cells: PackedByteArray, r: Rect2i) -> bool:
	if width <= 0 or height <= 0 or cells.size() != width * height:
		return false
	if r.size.x <= 0 or r.size.y <= 0:
		return false
	var x1: int = r.position.x
	var y1: int = r.position.y
	var x2: int = x1 + r.size.x
	var y2: int = y1 + r.size.y
	if x1 < 0 or y1 < 0 or x2 > width or y2 > height:
		return false
	if x1 == 0 or y1 == 0 or x2 == width or y2 == height:
		return true
	var top_off: int = (y1 - 1) * width
	var bot_off: int = y2 * width
	for x: int in range(x1, x2):
		if cells[top_off + x] == LevelData.CELL_VOID:
			return true
		if cells[bot_off + x] == LevelData.CELL_VOID:
			return true
	var left_x: int = x1 - 1
	var right_x: int = x2
	for y: int in range(y1, y2):
		var row_off: int = y * width
		if cells[row_off + left_x] == LevelData.CELL_VOID:
			return true
		if cells[row_off + right_x] == LevelData.CELL_VOID:
			return true
	return false


static func _run_partition_pass(
	width: int,
	height: int,
	base_occ: PackedByteArray,
	base_shape_counts: PackedInt32Array,
	total_playable: int,
	playable_rem: int,
	min_area: int,
	max_area: int,
	max_ones: int,
	restarts: int,
	node_limit: int,
	rng: RandomNumberGenerator
) -> Array[Rect2i]:
	var empty_result: Array[Rect2i] = []
	@warning_ignore("integer_division")
	var est_rects: int = maxi(4, playable_rem / 4)
	@warning_ignore("integer_division")
	var soft_cap: int = maxi(2, est_rects / 5)

	for _attempt: int in range(restarts):
		var flip_x: bool = rng.randi_range(0, 1) == 1
		var flip_y: bool = rng.randi_range(0, 1) == 1

		var st: _PartitionState = _PartitionState.new()
		st.width = width
		st.height = height
		st.total_cells = width * height
		st.occ = _flip_grid(base_occ, width, height, flip_x, flip_y)
		st.min_area = min_area
		st.max_area = max_area
		st.max_ones = max_ones
		st.ones_used = 0
		st.total_playable = total_playable
		st.playable_rem = playable_rem
		st.soft_shape_cap = soft_cap
		st.shape_counts = base_shape_counts.duplicate()
		st.rng = rng
		st.rects = []
		st.nodes = 0
		st.node_limit = node_limit
		st.hit_limit = false

		if _dfs(st, 0):
			var out: Array[Rect2i] = []
			for r: Rect2i in st.rects:
				out.append(_unflip_rect(r, width, height, flip_x, flip_y))
			return out

		if not st.hit_limit:
			return empty_result

	return empty_result


static func _dfs(st: _PartitionState, scan_from: int) -> bool:
	var idx: int = scan_from
	var total: int = st.total_cells
	while idx < total and st.occ[idx] != 0:
		idx += 1
	if idx == total:
		return true

	st.nodes += 1
	if st.nodes > st.node_limit:
		st.hit_limit = true
		return false

	var w: int = st.width
	var h: int = st.height
	var sx: int = idx % w
	@warning_ignore("integer_division")
	var sy: int = idx / w

	var max_w: int = 0
	var row0: int = sy * w
	var cap_w: int = mini(st.max_area, w - sx)
	while max_w < cap_w and st.occ[row0 + sx + max_w] == 0:
		max_w += 1

	var max_h: int = mini(st.max_area, h - sy)
	var cur_max_w: int = max_w

	var cands: Array[Rect2i] = []
	var weights: PackedInt32Array = PackedInt32Array()

	for rh: int in range(1, max_h + 1):
		if rh > 1:
			var check_row: int = (sy + rh - 1) * w
			var row_w: int = 0
			while row_w < cur_max_w and st.occ[check_row + sx + row_w] == 0:
				row_w += 1
			cur_max_w = row_w
			if cur_max_w <= 0:
				break

		@warning_ignore("integer_division")
		var rw_hi: int = mini(cur_max_w, st.max_area / rh)
		@warning_ignore("integer_division")
		var rw_lo: int = maxi(1, (st.min_area + rh - 1) / rh)
		if rw_lo > rw_hi:
			continue

		for rw: int in range(rw_lo, rw_hi + 1):
			var area: int = rw * rh
			if area == 1 and st.ones_used >= st.max_ones:
				continue

			var trap_result: int = _check_boundary_traps(st, sx, sy, rw, rh)
			if trap_result < 0:
				continue
			if st.min_area == 1:
				var extra_ones: int = trap_result + (1 if area == 1 else 0)
				if st.ones_used + extra_ones > st.max_ones:
					continue

			var w_val: int = _candidate_weight(st, rw, rh, trap_result)
			cands.append(Rect2i(sx, sy, rw, rh))
			weights.append(w_val)

	if cands.is_empty():
		return false

	var remaining: int = cands.size()
	var total_weight: int = 0
	for wi: int in range(remaining):
		total_weight += weights[wi]

	var rng: RandomNumberGenerator = st.rng
	while remaining > 0:
		if st.hit_limit or st.nodes > st.node_limit:
			st.hit_limit = true
			return false

		var pick_idx: int = 0
		if remaining > 1:
			var roll: int = rng.randi_range(1, total_weight)
			var acc: int = 0
			for ci: int in range(remaining):
				acc += weights[ci]
				if roll <= acc:
					pick_idx = ci
					break

		var chosen: Rect2i = cands[pick_idx]
		var chosen_w: int = weights[pick_idx]
		remaining -= 1
		total_weight -= chosen_w
		if pick_idx != remaining:
			cands[pick_idx] = cands[remaining]
			weights[pick_idx] = weights[remaining]

		var rw: int = chosen.size.x
		var rh: int = chosen.size.y
		var area: int = rw * rh
		var min_s: int = mini(rw, rh)
		var max_s: int = maxi(rw, rh)
		var track_shape: bool = (min_s < _SHAPE_BUCKET_SIDE and max_s < _SHAPE_BUCKET_SIDE)
		var shape_idx: int = min_s * _SHAPE_BUCKET_SIDE + max_s

		for ry: int in range(sy, sy + rh):
			var roff: int = ry * w
			for rx: int in range(sx, sx + rw):
				st.occ[roff + rx] = 1
		st.rects.append(chosen)
		if area == 1:
			st.ones_used += 1
		if track_shape:
			st.shape_counts[shape_idx] += 1

		if _dfs(st, idx + rw):
			return true

		for ry: int in range(sy, sy + rh):
			var roff: int = ry * w
			for rx: int in range(sx, sx + rw):
				st.occ[roff + rx] = 0
		st.rects.remove_at(st.rects.size() - 1)
		if area == 1:
			st.ones_used -= 1
		if track_shape:
			st.shape_counts[shape_idx] -= 1

		if st.hit_limit:
			return false

	return false


static func _check_boundary_traps(
	st: _PartitionState,
	rx1: int,
	ry1: int,
	rw: int,
	rh: int
) -> int:
	var w: int = st.width
	var h: int = st.height
	var occ: PackedByteArray = st.occ
	var rx2: int = rx1 + rw
	var ry2: int = ry1 + rh
	var min_a: int = st.min_area
	var trapped_singles: int = 0

	# Left boundary outside neighbours: x = rx1 - 1, y in [ry1, ry2)
	if rx1 > 0:
		var lx: int = rx1 - 1
		for uy: int in range(ry1, ry2):
			var uidx: int = uy * w + lx
			if occ[uidx] != 0:
				continue
			var deg: int = 0
			var vx: int = -1
			var vy: int = -1
			if lx > 0 and occ[uidx - 1] == 0:
				deg += 1
				vx = lx - 1
				vy = uy
			if uy > 0 and occ[uidx - w] == 0:
				deg += 1
				vx = lx
				vy = uy - 1
			if uy + 1 < h and occ[uidx + w] == 0:
				deg += 1
				vx = lx
				vy = uy + 1
			if deg == 0:
				if min_a >= 2:
					return -1
				trapped_singles += 1
			elif min_a >= 3 and deg == 1:
				if _is_dead_pair_partner(occ, w, h, vx, vy, lx, uy, rx1, ry1, rx2, ry2):
					return -1

	# Right boundary outside neighbours: x = rx2, y in [ry1, ry2)
	if rx2 < w:
		var rx: int = rx2
		for uy: int in range(ry1, ry2):
			var uidx: int = uy * w + rx
			if occ[uidx] != 0:
				continue
			var deg: int = 0
			var vx: int = -1
			var vy: int = -1
			if rx + 1 < w and occ[uidx + 1] == 0:
				deg += 1
				vx = rx + 1
				vy = uy
			if uy > 0 and occ[uidx - w] == 0:
				deg += 1
				vx = rx
				vy = uy - 1
			if uy + 1 < h and occ[uidx + w] == 0:
				deg += 1
				vx = rx
				vy = uy + 1
			if deg == 0:
				if min_a >= 2:
					return -1
				trapped_singles += 1
			elif min_a >= 3 and deg == 1:
				if _is_dead_pair_partner(occ, w, h, vx, vy, rx, uy, rx1, ry1, rx2, ry2):
					return -1

	# Bottom boundary outside neighbours: y = ry2, x in [rx1, rx2)
	if ry2 < h:
		var by: int = ry2
		var row_off: int = by * w
		for ux: int in range(rx1, rx2):
			var uidx: int = row_off + ux
			if occ[uidx] != 0:
				continue
			var deg: int = 0
			var vx: int = -1
			var vy: int = -1
			if ux > 0 and occ[uidx - 1] == 0:
				deg += 1
				vx = ux - 1
				vy = by
			if ux + 1 < w and occ[uidx + 1] == 0:
				deg += 1
				vx = ux + 1
				vy = by
			if by + 1 < h and occ[uidx + w] == 0:
				deg += 1
				vx = ux
				vy = by + 1
			if deg == 0:
				if min_a >= 2:
					return -1
				trapped_singles += 1
			elif min_a >= 3 and deg == 1:
				if _is_dead_pair_partner(occ, w, h, vx, vy, ux, by, rx1, ry1, rx2, ry2):
					return -1

	return trapped_singles


static func _is_dead_pair_partner(
	occ: PackedByteArray,
	w: int,
	h: int,
	vx: int,
	vy: int,
	ux: int,
	uy: int,
	rx1: int,
	ry1: int,
	rx2: int,
	ry2: int
) -> bool:
	var vidx: int = vy * w + vx
	if vx > 0:
		var nx: int = vx - 1
		if not (nx == ux and vy == uy) and not (nx >= rx1 and nx < rx2 and vy >= ry1 and vy < ry2):
			if occ[vidx - 1] == 0:
				return false
	if vx + 1 < w:
		var nx: int = vx + 1
		if not (nx == ux and vy == uy) and not (nx >= rx1 and nx < rx2 and vy >= ry1 and vy < ry2):
			if occ[vidx + 1] == 0:
				return false
	if vy > 0:
		var ny: int = vy - 1
		if not (vx == ux and ny == uy) and not (vx >= rx1 and vx < rx2 and ny >= ry1 and ny < ry2):
			if occ[vidx - w] == 0:
				return false
	if vy + 1 < h:
		var ny: int = vy + 1
		if not (vx == ux and ny == uy) and not (vx >= rx1 and vx < rx2 and ny >= ry1 and ny < ry2):
			if occ[vidx + w] == 0:
				return false
	return true


static func _candidate_weight(
	st: _PartitionState,
	rw: int,
	rh: int,
	trapped_singles: int
) -> int:
	if trapped_singles > 0:
		return 1

	var area: int = rw * rh
	if area == st.playable_rem and st.playable_rem >= 6 and st.min_area < st.playable_rem:
		return 1

	var w_val: int = _shape_base_weight(rw, rh)
	if area == 1:
		return w_val

	# Gently discourage rects exceeding 20% of larger boards.
	if st.total_playable >= 36 and area * 5 > st.total_playable:
		@warning_ignore("integer_division")
		w_val = maxi(1, w_val / 3)

	# Gently dampen repeated canonical shapes (ignoring rotation) for visual variety.
	var min_s: int = mini(rw, rh)
	var max_s: int = maxi(rw, rh)
	if min_s < _SHAPE_BUCKET_SIDE and max_s < _SHAPE_BUCKET_SIDE:
		var count: int = st.shape_counts[min_s * _SHAPE_BUCKET_SIDE + max_s]
		if count >= st.soft_shape_cap:
			var excess: int = count - st.soft_shape_cap + 1
			@warning_ignore("integer_division")
			w_val = maxi(1, w_val / (excess + 1))

	return w_val


static func _shape_base_weight(rw: int, rh: int) -> int:
	var area: int = rw * rh
	if area == 1:
		return 4
	var min_s: int = mini(rw, rh)
	var max_s: int = maxi(rw, rh)
	if min_s == 1:
		match area:
			2:
				return 90
			3:
				return 80
			4:
				return 20
			5:
				return 30
			6:
				return 10
			7:
				return 10
			8:
				return 8
			9:
				return 8
			_:
				return 4

	match area:
		4:
			return 440
		6:
			return 250
		8:
			return 140
		9:
			return 220
		10:
			return 75
		12:
			if min_s == 3:
				return 80
			return 35
		14:
			return 35
		15:
			return 45
		16:
			if min_s == 4:
				return 70
			return 20
		_:
			if max_s <= min_s * 2:
				return 24
			return 10


static func _count_isolated_uncovered(occ: PackedByteArray, width: int, height: int) -> int:
	var count: int = 0
	for y: int in range(height):
		var row_off: int = y * width
		for x: int in range(width):
			var idx: int = row_off + x
			if occ[idx] != 0:
				continue
			var has_free: bool = false
			if x > 0 and occ[idx - 1] == 0:
				has_free = true
			elif x + 1 < width and occ[idx + 1] == 0:
				has_free = true
			elif y > 0 and occ[idx - width] == 0:
				has_free = true
			elif y + 1 < height and occ[idx + width] == 0:
				has_free = true
			if not has_free:
				count += 1
	return count


static func _flip_grid(
	src: PackedByteArray,
	width: int,
	height: int,
	flip_x: bool,
	flip_y: bool
) -> PackedByteArray:
	if not flip_x and not flip_y:
		return src.duplicate()
	var out: PackedByteArray = PackedByteArray()
	out.resize(width * height)
	for y: int in range(height):
		var src_y: int = (height - 1 - y) if flip_y else y
		var dst_row: int = y * width
		var src_row: int = src_y * width
		for x: int in range(width):
			var src_x: int = (width - 1 - x) if flip_x else x
			out[dst_row + x] = src[src_row + src_x]
	return out


static func _unflip_rect(
	r: Rect2i,
	width: int,
	height: int,
	flip_x: bool,
	flip_y: bool
) -> Rect2i:
	var rx: int = (width - r.position.x - r.size.x) if flip_x else r.position.x
	var ry: int = (height - r.position.y - r.size.y) if flip_y else r.position.y
	return Rect2i(rx, ry, r.size.x, r.size.y)
