class_name LevelGenerator
extends RefCounted

## Deterministic Shikaku level generator with uniqueness repair, special-kind
## placement/relevance checking, and boring-level filtering.

const KIND_ORDER: Array[String] = [
	"mirror",
	"sleepy",
	"long",
	"box",
	"twin",
	"kitten",
	"window",
	"social",
	"grumpy",
	"mystery",
]

const TILING_REJECT_CODES: Array[String] = [
	"one_cell",
	"same_size",
	"thin_strips",
	"dominant",
	"duplicate",
]

const PERSONALITIES: Array[StringName] = [
	&"sleepy",
	&"curious",
	&"playful",
	&"shy",
	&"lazy",
	&"princess",
	&"greedy",
]

const GADGET_START_ATTEMPT: int = 6

static var last_stats: Dictionary = {
	"attempts": 0,
	"tilings": 0,
	"placements": 0,
	"solver_calls": 0,
	"ms": 0,
	"rejects": {},
}


class _PrePlan:
	extends RefCounted

	var pre_rects: Array[Rect2i] = []
	var mirror_pairs: Array[Vector2i] = []
	var sleepy_indices: Array[int] = []
	var forced_kind_by_rect: Dictionary[Rect2i, String] = {}
	var forced_twin_pairs: Array = []
	var forced_km_pairs: Array = []
	var helper_rects: Dictionary[Rect2i, bool] = {}
	var protected_cells: Dictionary = {}


static func generate(p: GenParams, recent_signatures: PackedStringArray = []) -> LevelData:
	var t0: int = Time.get_ticks_msec()
	var rejects: Dictionary = {}
	last_stats = {
		"attempts": 0,
		"tilings": 0,
		"placements": 0,
		"solver_calls": 0,
		"ms": 0,
		"rejects": rejects,
	}

	if p == null or p.width <= 0 or p.height <= 0 or p.max_attempts <= 0:
		_inc_reject(rejects, "invalid_params")
		last_stats["ms"] = Time.get_ticks_msec() - t0
		return null

	var kind_counts: Dictionary[String, int] = _normalize_kinds(p.kinds)
	var total_special_cats: int = _count_requested_cats(kind_counts)
	var has_constraining_kinds: bool = _has_constraining_kinds(kind_counts)
	var has_mystery_only: bool = not has_constraining_kinds and int(kind_counts.get("mystery", 0)) > 0
	var level_id: String = p.id if not p.id.is_empty() else "gen_%d" % p.seed
	var min_area: int = maxi(1, p.min_area)
	var max_area: int = maxi(min_area, p.max_area)

	var master_rng: RandomNumberGenerator = RandomNumberGenerator.new()
	master_rng.seed = p.seed

	var kind_fail_streak: int = 0
	var placements_per_tiling: int = 3 if total_special_cats > 0 else 2

	for attempt_idx: int in range(p.max_attempts):
		last_stats["attempts"] = attempt_idx + 1

		var mask_rng: RandomNumberGenerator = _derive_rng(master_rng)
		var pre_rng: RandomNumberGenerator = _derive_rng(master_rng)
		var tile_rng: RandomNumberGenerator = _derive_rng(master_rng)
		var assign_rng: RandomNumberGenerator = _derive_rng(master_rng)
		var place_rng: RandomNumberGenerator = _derive_rng(master_rng)

		var cells: PackedByteArray = BoardMask.make_cells(
			p.width,
			p.height,
			p.mask_rows,
			p.obstacles,
			mask_rng
		)
		if cells.is_empty() or cells.size() != p.width * p.height:
			_inc_reject(rejects, "mask")
			continue

		var playable_count: int = _count_playable(cells)
		if playable_count <= 0 or playable_count < total_special_cats:
			_inc_reject(rejects, "mask")
			continue

		var use_gadget: bool = false
		if has_constraining_kinds and p.require_kind_relevance:
			var long_req: int = int(kind_counts.get("long", 0))
			if long_req > 0 and max_area >= 4:
				use_gadget = attempt_idx >= 1 or kind_fail_streak >= 1
			elif attempt_idx >= GADGET_START_ATTEMPT or kind_fail_streak >= 3:
				use_gadget = (attempt_idx % 4) != 3

		var plan: _PrePlan = _build_pre_plan(
			p.width,
			p.height,
			cells,
			playable_count,
			kind_counts,
			min_area,
			max_area,
			p.require_kind_relevance,
			use_gadget,
			attempt_idx,
			pre_rng
		)
		if plan == null:
			_inc_reject(rejects, "pre_place")
			continue

		var rects: Array[Rect2i] = Tiling.partition(
			p.width,
			p.height,
			cells,
			tile_rng,
			min_area,
			max_area,
			_copy_rects(plan.pre_rects)
		)
		if rects.is_empty():
			_inc_reject(rejects, "tiling")
			continue
		last_stats["tilings"] = int(last_stats["tilings"]) + 1

		if rects.size() < total_special_cats:
			_inc_reject(rejects, "kind_assign")
			kind_fail_streak += 1
			continue

		var assignment: Dictionary = _assign_kinds(
			p.width,
			p.height,
			cells,
			rects,
			kind_counts,
			plan,
			p.require_kind_relevance,
			assign_rng
		)
		if assignment.is_empty():
			_inc_reject(rejects, "kind_assign")
			kind_fail_streak += 1
			continue

		var rect_kinds: Array[CatData.Kind] = assignment["kinds"] as Array[CatData.Kind]
		var rect_groups: PackedInt32Array = assignment["groups"] as PackedInt32Array
		var fixed_rects: Array[Rect2i] = assignment["fixed"] as Array[Rect2i]

		var tiling_rejected: bool = false
		for p_try: int in range(placements_per_tiling):
			last_stats["placements"] = int(last_stats["placements"]) + 1

			var cats: Array[CatData] = _place_cats(
				p.width,
				p.height,
				cells,
				rects,
				rect_kinds,
				rect_groups,
				plan,
				p.require_kind_relevance,
				p.tier,
				place_rng
			)

			var level: LevelData = LevelData.new()
			level.id = level_id
			level.width = p.width
			level.height = p.height
			level.tier = p.tier
			level.cells = cells.duplicate()
			level.cats = cats
			level.fixed = _copy_rects(fixed_rects)
			level.solution = _copy_rects(rects)

			# Fast tiling-invariant boring check before paying Solver cost
			if p_try == 0:
				var early_reasons: PackedStringArray = BoringFilter.reasons(level, recent_signatures)
				var tiling_codes: PackedStringArray = _extract_tiling_rejects(early_reasons)
				if not tiling_codes.is_empty():
					for code: String in tiling_codes:
						_inc_reject(rejects, code)
					tiling_rejected = true
					break

			var repaired: bool = _repair_uniqueness(
				level,
				rects,
				plan,
				p.require_kind_relevance,
				place_rng
			)
			if not repaired:
				_inc_reject(rejects, "non_unique")
				continue

			# Kind relevance check
			if p.require_kind_relevance:
				if has_constraining_kinds:
					var normal_lvl: LevelData = _as_normal_level(level)
					last_stats["solver_calls"] = int(last_stats["solver_calls"]) + 1
					var normal_count: int = Solver.count_solutions(normal_lvl, 2)
					if normal_count <= 1:
						_inc_reject(rejects, "kind_irrelevant")
						kind_fail_streak += 1
						continue
				elif has_mystery_only:
					if not _mystery_is_nontrivial(level):
						_inc_reject(rejects, "kind_irrelevant")
						kind_fail_streak += 1
						continue

			# Full boring filter check on repaired cat positions
			var boring_reasons: PackedStringArray = BoringFilter.reasons(level, recent_signatures)
			if not boring_reasons.is_empty():
				var hit_tiling_code: bool = false
				for code: String in boring_reasons:
					_inc_reject(rejects, code)
					if TILING_REJECT_CODES.has(code):
						hit_tiling_code = true
				if hit_tiling_code:
					tiling_rejected = true
					break
				continue

			var val_errors: PackedStringArray = level.validate()
			if not val_errors.is_empty():
				_inc_reject(rejects, "validate")
				continue

			last_stats["ms"] = Time.get_ticks_msec() - t0
			return level

		if tiling_rejected:
			continue

	last_stats["ms"] = Time.get_ticks_msec() - t0
	return null


static func _derive_rng(parent: RandomNumberGenerator) -> RandomNumberGenerator:
	var child: RandomNumberGenerator = RandomNumberGenerator.new()
	var hi: int = parent.randi()
	var lo: int = parent.randi()
	child.seed = (hi << 31) ^ lo
	return child


static func _inc_reject(rejects: Dictionary, code: String) -> void:
	rejects[code] = int(rejects.get(code, 0)) + 1


static func _normalize_kinds(raw_kinds: Dictionary) -> Dictionary[String, int]:
	var out: Dictionary[String, int] = {}
	if raw_kinds == null:
		return out
	for raw_k: Variant in raw_kinds.keys():
		var key: String = str(raw_k).strip_edges().to_lower()
		var cnt: int = int(raw_kinds[raw_k])
		if cnt > 0 and KIND_ORDER.has(key):
			out[key] = int(out.get(key, 0)) + cnt
	return out


static func _count_requested_cats(kind_counts: Dictionary[String, int]) -> int:
	var total: int = 0
	for key: String in KIND_ORDER:
		var cnt: int = int(kind_counts.get(key, 0))
		if cnt <= 0:
			continue
		if key == "mirror" or key == "twin" or key == "kitten":
			total += cnt * 2
		else:
			total += cnt
	return total


static func _has_constraining_kinds(kind_counts: Dictionary[String, int]) -> bool:
	for key: String in KIND_ORDER:
		if key == "mystery":
			continue
		if int(kind_counts.get(key, 0)) > 0:
			return true
	return false


static func _count_playable(cells: PackedByteArray) -> int:
	var count: int = 0
	for i: int in range(cells.size()):
		if cells[i] == LevelData.CELL_EMPTY:
			count += 1
	return count


static func _copy_rects(src: Array[Rect2i]) -> Array[Rect2i]:
	var out: Array[Rect2i] = []
	out.resize(src.size())
	for i: int in range(src.size()):
		out[i] = src[i]
	return out


static func _extract_tiling_rejects(reasons: PackedStringArray) -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	for code: String in reasons:
		if TILING_REJECT_CODES.has(code):
			out.append(code)
	return out


static func _build_pre_plan(
	w: int,
	h: int,
	cells: PackedByteArray,
	playable_count: int,
	kind_counts: Dictionary[String, int],
	min_area: int,
	max_area: int,
	require_relevance: bool,
	use_gadget: bool,
	attempt_idx: int,
	rng: RandomNumberGenerator
) -> _PrePlan:
	var plan: _PrePlan = _PrePlan.new()

	var mirror_need: int = int(kind_counts.get("mirror", 0))
	var sleepy_need: int = int(kind_counts.get("sleepy", 0))
	var long_need: int = int(kind_counts.get("long", 0))

	# 1. Always pre-place mirror pairs via Tiling.carve_mirror_pair
	var mirror_gadget_done: bool = false
	for _m: int in range(mirror_need):
		var pair: Array[Rect2i] = _carve_one_mirror_pair(
			w,
			h,
			cells,
			min_area,
			max_area,
			use_gadget and not mirror_gadget_done,
			plan.pre_rects,
			rng
		)
		if pair.size() != 2:
			return null
		var idx_a: int = plan.pre_rects.size()
		plan.pre_rects.append(pair[0])
		var idx_b: int = plan.pre_rects.size()
		plan.pre_rects.append(pair[1])
		plan.mirror_pairs.append(Vector2i(idx_a, idx_b))

		# If using gadget for mirror, try adding an adjacent flippable rect beside pair[0]
		if use_gadget and not mirror_gadget_done:
			mirror_gadget_done = _try_attach_mirror_flip(w, h, cells, pair[0], plan, rng)

	# 2. Optional relevance gadget for one constraining kind
	var gadget_done: bool = mirror_gadget_done
	if use_gadget and not gadget_done:
		var gadget_candidates: PackedStringArray = _pick_gadget_order(kind_counts, attempt_idx)
		for g_kind: String in gadget_candidates:
			if g_kind == "long" and long_need > 0:
				if _try_place_box_or_long_gadget(w, h, cells, playable_count, min_area, max_area, true, plan, rng):
					long_need -= 1
					gadget_done = true
					break
			elif g_kind == "box":
				if _try_place_box_or_long_gadget(w, h, cells, playable_count, min_area, max_area, false, plan, rng):
					gadget_done = true
					break
			elif g_kind == "sleepy" and sleepy_need > 0:
				if _try_place_sleepy_gadget(w, h, cells, min_area, max_area, plan, rng):
					sleepy_need -= 1
					gadget_done = true
					break
			elif g_kind == "window":
				if _try_place_window_gadget(w, h, cells, min_area, max_area, plan, rng):
					gadget_done = true
					break
			elif g_kind == "social":
				if _try_place_corner_degree_gadget(w, h, cells, min_area, max_area, true, plan, rng):
					gadget_done = true
					break
			elif g_kind == "grumpy":
				if _try_place_corner_degree_gadget(w, h, cells, min_area, max_area, false, plan, rng):
					gadget_done = true
					break
			elif g_kind == "kitten":
				if _try_place_kitten_gadget(w, h, cells, min_area, max_area, plan, rng):
					gadget_done = true
					break
			elif g_kind == "twin":
				if _try_place_twin_gadget(w, h, cells, playable_count, min_area, max_area, plan, rng):
					gadget_done = true
					break

	# 3. Pre-place remaining sleepy fixed rects
	for _s: int in range(sleepy_need):
		var s_rect: Rect2i = _carve_sleepy_rect(w, h, cells, min_area, max_area, plan.pre_rects, rng)
		if s_rect.size.x <= 0:
			return null
		var s_idx: int = plan.pre_rects.size()
		plan.pre_rects.append(s_rect)
		plan.sleepy_indices.append(s_idx)

	# 4. Pre-place remaining long rects (since Tiling.partition avoids thin strips >= 4)
	for _l: int in range(long_need):
		var l_rect: Rect2i = _carve_long_rect(
			w,
			h,
			cells,
			min_area,
			max_area,
			require_relevance,
			plan.pre_rects,
			rng
		)
		if l_rect.size.x <= 0:
			return null
		plan.pre_rects.append(l_rect)
		plan.forced_kind_by_rect[l_rect] = "long"

	return plan


static func _pick_gadget_order(kind_counts: Dictionary[String, int], attempt_idx: int) -> PackedStringArray:
	var present: PackedStringArray = PackedStringArray()
	var priority: PackedStringArray = PackedStringArray([
		"long",
		"box",
		"window",
		"social",
		"grumpy",
		"kitten",
		"twin",
		"sleepy",
	])
	for k: String in priority:
		if int(kind_counts.get(k, 0)) > 0:
			present.append(k)
	if present.size() <= 1:
		return present
	# Keep "long" first if present (partition avoids strips), rotate others across attempts
	if present[0] == "long":
		return present
	var shift: int = attempt_idx % present.size()
	var rotated: PackedStringArray = PackedStringArray()
	for i: int in range(present.size()):
		rotated.append(present[(i + shift) % present.size()])
	return rotated


static func _carve_one_mirror_pair(
	w: int,
	h: int,
	cells: PackedByteArray,
	min_area: int,
	max_area: int,
	prefer_two: bool,
	taken: Array[Rect2i],
	rng: RandomNumberGenerator
) -> Array[Rect2i]:
	var lo: int = maxi(2, min_area)
	var hi: int = mini(6, max_area)
	var areas: Array[int] = []
	if hi >= lo:
		for a: int in range(lo, hi + 1):
			areas.append(a)
		_shuffle_ints(areas, rng)
		if prefer_two and areas.has(2):
			areas.erase(2)
			areas.insert(0, 2)
	elif min_area <= 1 and max_area >= 1:
		areas.append(1)

	for area: int in areas:
		for _retry: int in range(3):
			var pair: Array[Rect2i] = Tiling.carve_mirror_pair(
				w,
				h,
				cells,
				rng,
				area,
				_copy_rects(taken)
			)
			if pair.size() == 2:
				var r0: Rect2i = pair[0]
				var r1: Rect2i = pair[1]
				if (
					not _rects_overlap(r0, r1)
					and _rect_all_playable(w, h, cells, r0)
					and _rect_all_playable(w, h, cells, r1)
					and not _overlaps_any(r0, taken)
					and not _overlaps_any(r1, taken)
				):
					return pair
	return []


static func _try_attach_mirror_flip(
	w: int,
	h: int,
	cells: PackedByteArray,
	r_left: Rect2i,
	plan: _PrePlan,
	rng: RandomNumberGenerator
) -> bool:
	var candidates: Array[Rect2i] = []
	if r_left.size == Vector2i(2, 1):
		candidates.append(Rect2i(r_left.position.x, r_left.position.y - 1, 2, 1))
		candidates.append(Rect2i(r_left.position.x, r_left.position.y + 1, 2, 1))
	elif r_left.size == Vector2i(1, 2):
		candidates.append(Rect2i(r_left.position.x - 1, r_left.position.y, 1, 2))
		candidates.append(Rect2i(r_left.position.x + 1, r_left.position.y, 1, 2))
	elif r_left.size == Vector2i(2, 2):
		candidates.append(Rect2i(r_left.position.x - 2, r_left.position.y, 2, 2))
		candidates.append(Rect2i(r_left.position.x + 2, r_left.position.y, 2, 2))
		candidates.append(Rect2i(r_left.position.x, r_left.position.y - 2, 2, 2))
		candidates.append(Rect2i(r_left.position.x, r_left.position.y + 2, 2, 2))
	else:
		return false

	_shuffle_rects(candidates, rng)
	for adj: Rect2i in candidates:
		if not _rect_all_playable(w, h, cells, adj):
			continue
		if _overlaps_any(adj, plan.pre_rects):
			continue
		plan.pre_rects.append(adj)
		plan.helper_rects[adj] = true
		if r_left.size == Vector2i(2, 1):
			plan.protected_cells[r_left] = [Vector2i(r_left.position.x, r_left.position.y)]
			plan.protected_cells[adj] = [Vector2i(adj.position.x + 1, adj.position.y)]
		elif r_left.size == Vector2i(1, 2):
			plan.protected_cells[r_left] = [Vector2i(r_left.position.x, r_left.position.y)]
			plan.protected_cells[adj] = [Vector2i(adj.position.x, adj.position.y + 1)]
		else:
			if adj.position.y == r_left.position.y:
				plan.protected_cells[r_left] = [
					Vector2i(r_left.position.x, r_left.position.y),
					Vector2i(r_left.position.x + 1, r_left.position.y),
				]
				plan.protected_cells[adj] = [
					Vector2i(adj.position.x, adj.position.y + 1),
					Vector2i(adj.position.x + 1, adj.position.y + 1),
				]
			else:
				plan.protected_cells[r_left] = [
					Vector2i(r_left.position.x, r_left.position.y),
					Vector2i(r_left.position.x, r_left.position.y + 1),
				]
				plan.protected_cells[adj] = [
					Vector2i(adj.position.x + 1, adj.position.y),
					Vector2i(adj.position.x + 1, adj.position.y + 1),
				]
		return true
	return false


static func _try_place_box_or_long_gadget(
	w: int,
	h: int,
	cells: PackedByteArray,
	playable_count: int,
	min_area: int,
	max_area: int,
	is_long: bool,
	plan: _PrePlan,
	rng: RandomNumberGenerator
) -> bool:
	if max_area < 4:
		return false

	var can_use_4x3: bool = (
		min_area <= 2
		and max_area >= 6
		and (playable_count < 36 or 6.0 / float(playable_count) <= BoringFilter.DOMINANT_RATIO)
	)
	var try_4x3_first: bool = can_use_4x3 and rng.randf() < 0.7

	if try_4x3_first:
		if _place_4x3_block(w, h, cells, is_long, "long" if is_long else "box", plan, rng):
			return true
	if _place_4x2_block(w, h, cells, is_long, "long" if is_long else "box", plan, rng):
		return true
	if can_use_4x3 and not try_4x3_first:
		if _place_4x3_block(w, h, cells, is_long, "long" if is_long else "box", plan, rng):
			return true
	return false


static func _place_4x3_block(
	w: int,
	h: int,
	cells: PackedByteArray,
	mode_a_long: bool,
	special_kind: String,
	plan: _PrePlan,
	rng: RandomNumberGenerator
) -> bool:
	var orients: Array[int] = [0, 1, 2, 3, 4, 5, 6, 7]
	_shuffle_ints(orients, rng)

	var local_rects: Array[Rect2i] = []
	var local_prot: Array = []
	if mode_a_long:
		local_rects = [Rect2i(0, 0, 4, 1), Rect2i(1, 1, 3, 2), Rect2i(0, 1, 1, 2)]
		local_prot = [
			[Vector2i(0, 0), Vector2i(1, 0)],
			[Vector2i(2, 1), Vector2i(3, 1), Vector2i(2, 2), Vector2i(3, 2)],
			[Vector2i(0, 2)],
		]
	else:
		local_rects = [Rect2i(0, 0, 2, 2), Rect2i(2, 0, 2, 3), Rect2i(0, 2, 2, 1)]
		local_prot = [
			[Vector2i(0, 0), Vector2i(1, 0)],
			[Vector2i(2, 1), Vector2i(3, 1), Vector2i(2, 2), Vector2i(3, 2)],
			[Vector2i(0, 2)],
		]

	for orient: int in orients:
		var swap_xy: bool = (orient & 4) != 0
		var box_w: int = 3 if swap_xy else 4
		var box_h: int = 4 if swap_xy else 3
		if w < box_w or h < box_h:
			continue
		var positions: Array[Vector2i] = []
		for oy: int in range(h - box_h + 1):
			for ox: int in range(w - box_w + 1):
				positions.append(Vector2i(ox, oy))
		_shuffle_vec2i(positions, rng)
		for origin: Vector2i in positions:
			var bound: Rect2i = Rect2i(origin.x, origin.y, box_w, box_h)
			if not _rect_all_playable(w, h, cells, bound):
				continue
			if _overlaps_any(bound, plan.pre_rects):
				continue
			var placed: Array[Rect2i] = []
			for i: int in range(3):
				var gr: Rect2i = _xform_rect(local_rects[i], 4, 3, orient, origin)
				placed.append(gr)
				plan.pre_rects.append(gr)
				var prot_list: Array[Vector2i] = []
				var raw_prot: Array = local_prot[i] as Array
				for pt_var: Variant in raw_prot:
					prot_list.append(_xform_pt(pt_var as Vector2i, 4, 3, orient, origin))
				plan.protected_cells[gr] = prot_list
			plan.forced_kind_by_rect[placed[0]] = special_kind
			plan.helper_rects[placed[1]] = true
			plan.helper_rects[placed[2]] = true
			return true
	return false


static func _place_4x2_block(
	w: int,
	h: int,
	cells: PackedByteArray,
	mode_a_long: bool,
	special_kind: String,
	plan: _PrePlan,
	rng: RandomNumberGenerator
) -> bool:
	var orients: Array[int] = [0, 1, 2, 3, 4, 5, 6, 7]
	_shuffle_ints(orients, rng)

	var local_rects: Array[Rect2i] = []
	var local_prot: Array = []
	if mode_a_long:
		local_rects = [Rect2i(0, 0, 4, 1), Rect2i(0, 1, 4, 1)]
		local_prot = [
			[Vector2i(0, 0), Vector2i(1, 0)],
			[Vector2i(2, 1), Vector2i(3, 1)],
		]
	else:
		local_rects = [Rect2i(0, 0, 2, 2), Rect2i(2, 0, 2, 2)]
		local_prot = [
			[Vector2i(0, 0), Vector2i(1, 0)],
			[Vector2i(2, 1), Vector2i(3, 1)],
		]

	for orient: int in orients:
		var swap_xy: bool = (orient & 4) != 0
		var box_w: int = 2 if swap_xy else 4
		var box_h: int = 4 if swap_xy else 2
		if w < box_w or h < box_h:
			continue
		var positions: Array[Vector2i] = []
		for oy: int in range(h - box_h + 1):
			for ox: int in range(w - box_w + 1):
				positions.append(Vector2i(ox, oy))
		_shuffle_vec2i(positions, rng)
		for origin: Vector2i in positions:
			var bound: Rect2i = Rect2i(origin.x, origin.y, box_w, box_h)
			if not _rect_all_playable(w, h, cells, bound):
				continue
			if _overlaps_any(bound, plan.pre_rects):
				continue
			var placed: Array[Rect2i] = []
			for i: int in range(2):
				var gr: Rect2i = _xform_rect(local_rects[i], 4, 2, orient, origin)
				placed.append(gr)
				plan.pre_rects.append(gr)
				var prot_list: Array[Vector2i] = []
				var raw_prot: Array = local_prot[i] as Array
				for pt_var: Variant in raw_prot:
					prot_list.append(_xform_pt(pt_var as Vector2i, 4, 2, orient, origin))
				plan.protected_cells[gr] = prot_list
			plan.forced_kind_by_rect[placed[0]] = special_kind
			plan.helper_rects[placed[1]] = true
			return true
	return false


static func _try_place_sleepy_gadget(
	w: int,
	h: int,
	cells: PackedByteArray,
	min_area: int,
	max_area: int,
	plan: _PrePlan,
	rng: RandomNumberGenerator
) -> bool:
	if min_area > 2 or max_area < 2 or w < 2 or h < 2:
		return false
	var orients: Array[int] = [0, 1, 2, 3, 4, 5, 6, 7]
	_shuffle_ints(orients, rng)
	var positions: Array[Vector2i] = []
	for oy: int in range(h - 1):
		for ox: int in range(w - 1):
			positions.append(Vector2i(ox, oy))
	_shuffle_vec2i(positions, rng)

	for origin: Vector2i in positions:
		var bound: Rect2i = Rect2i(origin.x, origin.y, 2, 2)
		if not _rect_all_playable(w, h, cells, bound):
			continue
		if _overlaps_any(bound, plan.pre_rects):
			continue
		var orient: int = orients[0]
		var r0: Rect2i = _xform_rect(Rect2i(0, 0, 2, 1), 2, 2, orient, origin)
		var r1: Rect2i = _xform_rect(Rect2i(0, 1, 2, 1), 2, 2, orient, origin)
		var p0: Vector2i = _xform_pt(Vector2i(0, 0), 2, 2, orient, origin)
		var p1: Vector2i = _xform_pt(Vector2i(1, 1), 2, 2, orient, origin)
		var s_idx: int = plan.pre_rects.size()
		plan.pre_rects.append(r0)
		plan.pre_rects.append(r1)
		plan.sleepy_indices.append(s_idx)
		plan.helper_rects[r1] = true
		plan.protected_cells[r0] = [p0]
		plan.protected_cells[r1] = [p1]
		return true
	return false


static func _try_place_window_gadget(
	w: int,
	h: int,
	cells: PackedByteArray,
	min_area: int,
	max_area: int,
	plan: _PrePlan,
	rng: RandomNumberGenerator
) -> bool:
	if min_area > 2 or max_area < 2 or w < 3 or h < 3:
		return false
	var orients: Array[int] = [0, 1, 2, 3, 4, 5, 6, 7]
	_shuffle_ints(orients, rng)
	var positions: Array[Vector2i] = []
	for oy: int in range(h - 1):
		for ox: int in range(w - 1):
			positions.append(Vector2i(ox, oy))
	_shuffle_vec2i(positions, rng)

	for origin: Vector2i in positions:
		var bound: Rect2i = Rect2i(origin.x, origin.y, 2, 2)
		if not _rect_all_playable(w, h, cells, bound):
			continue
		if _overlaps_any(bound, plan.pre_rects):
			continue
		for orient: int in orients:
			var r_win: Rect2i = _xform_rect(Rect2i(0, 0, 2, 1), 2, 2, orient, origin)
			var r_adj: Rect2i = _xform_rect(Rect2i(0, 1, 2, 1), 2, 2, orient, origin)
			var alt_win: Rect2i = _xform_rect(Rect2i(0, 0, 1, 2), 2, 2, orient, origin)
			var p_win: Vector2i = _xform_pt(Vector2i(0, 0), 2, 2, orient, origin)
			var p_adj: Vector2i = _xform_pt(Vector2i(1, 1), 2, 2, orient, origin)
			if not Tiling.touches_window(w, h, cells, r_win):
				continue
			if not _is_interior_cell(w, h, cells, p_win):
				continue
			if Tiling.touches_window(w, h, cells, alt_win):
				continue
			plan.pre_rects.append(r_win)
			plan.pre_rects.append(r_adj)
			plan.forced_kind_by_rect[r_win] = "window"
			plan.helper_rects[r_adj] = true
			plan.protected_cells[r_win] = [p_win]
			plan.protected_cells[r_adj] = [p_adj]
			return true
	return false


static func _try_place_corner_degree_gadget(
	w: int,
	h: int,
	cells: PackedByteArray,
	min_area: int,
	max_area: int,
	is_social: bool,
	plan: _PrePlan,
	rng: RandomNumberGenerator
) -> bool:
	if min_area > 2 or max_area < 2 or w < 3 or h < 3:
		return false
	var configs: Array[int] = [0, 1, 2, 3, 4, 5, 6, 7]
	_shuffle_ints(configs, rng)

	for cfg: int in configs:
		var flip_x: bool = (cfg & 1) != 0
		var flip_y: bool = (cfg & 2) != 0
		var swap_xy: bool = (cfg & 4) != 0

		var c00: Vector2i = _map_corner_pt(0, 0, w, h, flip_x, flip_y, swap_xy)
		var c10: Vector2i = _map_corner_pt(1, 0, w, h, flip_x, flip_y, swap_xy)
		var c01: Vector2i = _map_corner_pt(0, 1, w, h, flip_x, flip_y, swap_xy)
		var c11: Vector2i = _map_corner_pt(1, 1, w, h, flip_x, flip_y, swap_xy)
		var out_a: Vector2i = _map_corner_pt(2, 1, w, h, flip_x, flip_y, swap_xy)
		var out_b: Vector2i = _map_corner_pt(0, 2, w, h, flip_x, flip_y, swap_xy)

		if (
			not _is_playable_cell(w, h, cells, c00)
			or not _is_playable_cell(w, h, cells, c10)
			or not _is_playable_cell(w, h, cells, c01)
			or not _is_playable_cell(w, h, cells, c11)
			or not _is_playable_cell(w, h, cells, out_a)
			or not _is_playable_cell(w, h, cells, out_b)
		):
			continue

		var bound: Rect2i = _rect_from_two_pts(c00, c11)
		if _overlaps_any(bound, plan.pre_rects):
			continue

		var r_special: Rect2i
		var r_other: Rect2i
		if is_social:
			r_special = _rect_from_two_pts(c01, c11)
			r_other = _rect_from_two_pts(c00, c10)
		else:
			r_special = _rect_from_two_pts(c00, c01)
			r_other = _rect_from_two_pts(c10, c11)

		plan.pre_rects.append(r_special)
		plan.pre_rects.append(r_other)
		plan.forced_kind_by_rect[r_special] = "social" if is_social else "grumpy"
		plan.helper_rects[r_other] = true
		plan.protected_cells[r_special] = [c01]
		plan.protected_cells[r_other] = [c10]
		return true
	return false


static func _try_place_kitten_gadget(
	w: int,
	h: int,
	cells: PackedByteArray,
	min_area: int,
	max_area: int,
	plan: _PrePlan,
	rng: RandomNumberGenerator
) -> bool:
	if min_area > 2 or max_area < 2:
		return false
	var orients: Array[int] = [0, 1, 2, 3, 4, 5, 6, 7]
	_shuffle_ints(orients, rng)

	# Prefer 4x2 (2x1 kitten, 2x1 sep, 2x2 mother) to keep rect sizes varied; fallback to 3x2
	var use_4x2: bool = max_area >= 4
	var bw: int = 4 if use_4x2 else 3
	var bh: int = 2
	var local_kit: Rect2i = Rect2i(0, 0, 2, 1)
	var local_sep: Rect2i = Rect2i(0, 1, 2, 1)
	var local_mom: Rect2i = Rect2i(2, 0, 2, 2) if use_4x2 else Rect2i(2, 0, 1, 2)

	for orient: int in orients:
		var swap_xy: bool = (orient & 4) != 0
		var box_w: int = bh if swap_xy else bw
		var box_h: int = bw if swap_xy else bh
		if w < box_w or h < box_h:
			continue
		var positions: Array[Vector2i] = []
		for oy: int in range(h - box_h + 1):
			for ox: int in range(w - box_w + 1):
				positions.append(Vector2i(ox, oy))
		_shuffle_vec2i(positions, rng)
		for origin: Vector2i in positions:
			var bound: Rect2i = Rect2i(origin.x, origin.y, box_w, box_h)
			if not _rect_all_playable(w, h, cells, bound):
				continue
			if _overlaps_any(bound, plan.pre_rects):
				continue
			var r_kit: Rect2i = _xform_rect(local_kit, bw, bh, orient, origin)
			var r_sep: Rect2i = _xform_rect(local_sep, bw, bh, orient, origin)
			var r_mom: Rect2i = _xform_rect(local_mom, bw, bh, orient, origin)
			var p_kit: Vector2i = _xform_pt(Vector2i(0, 0), bw, bh, orient, origin)
			var p_sep: Vector2i = _xform_pt(Vector2i(1, 1), bw, bh, orient, origin)
			plan.pre_rects.append(r_kit)
			plan.pre_rects.append(r_sep)
			plan.pre_rects.append(r_mom)
			plan.forced_km_pairs.append([r_kit, r_mom])
			plan.helper_rects[r_sep] = true
			plan.protected_cells[r_kit] = [p_kit]
			plan.protected_cells[r_sep] = [p_sep]
			return true
	return false


static func _try_place_twin_gadget(
	w: int,
	h: int,
	cells: PackedByteArray,
	playable_count: int,
	min_area: int,
	max_area: int,
	plan: _PrePlan,
	rng: RandomNumberGenerator
) -> bool:
	# Place 4x3 block (2x2, 2x3, 2x1) plus a disjoint twin of the 2x1 rect elsewhere
	var can_4x3: bool = (
		min_area <= 2
		and max_area >= 6
		and (playable_count < 36 or 6.0 / float(playable_count) <= BoringFilter.DOMINANT_RATIO)
	)
	if can_4x3:
		var orients: Array[int] = [0, 1, 2, 3, 4, 5, 6, 7]
		_shuffle_ints(orients, rng)
		var local_rects: Array[Rect2i] = [Rect2i(0, 0, 2, 2), Rect2i(2, 0, 2, 3), Rect2i(0, 2, 2, 1)]
		var local_prot: Array = [
			[Vector2i(0, 0), Vector2i(1, 0)],
			[Vector2i(2, 1), Vector2i(3, 1), Vector2i(2, 2), Vector2i(3, 2)],
			[Vector2i(0, 2)],
		]
		for orient: int in orients:
			var swap_xy: bool = (orient & 4) != 0
			var box_w: int = 3 if swap_xy else 4
			var box_h: int = 4 if swap_xy else 3
			if w < box_w or h < box_h:
				continue
			var positions: Array[Vector2i] = []
			for oy: int in range(h - box_h + 1):
				for ox: int in range(w - box_w + 1):
					positions.append(Vector2i(ox, oy))
			_shuffle_vec2i(positions, rng)
			for origin: Vector2i in positions:
				var bound: Rect2i = Rect2i(origin.x, origin.y, box_w, box_h)
				if not _rect_all_playable(w, h, cells, bound):
					continue
				if _overlaps_any(bound, plan.pre_rects):
					continue
				var r0: Rect2i = _xform_rect(local_rects[0], 4, 3, orient, origin)
				var r1: Rect2i = _xform_rect(local_rects[1], 4, 3, orient, origin)
				var r2: Rect2i = _xform_rect(local_rects[2], 4, 3, orient, origin)
				var temp_taken: Array[Rect2i] = _copy_rects(plan.pre_rects)
				temp_taken.append(r0)
				temp_taken.append(r1)
				temp_taken.append(r2)
				var partner: Rect2i = _find_random_rect_of_size(w, h, cells, r2.size, temp_taken, rng)
				if partner.size.x <= 0:
					continue
				plan.pre_rects.append(r0)
				plan.pre_rects.append(r1)
				plan.pre_rects.append(r2)
				plan.pre_rects.append(partner)
				plan.forced_twin_pairs.append([r2, partner])
				plan.helper_rects[r0] = true
				plan.helper_rects[r1] = true
				var all_g: Array[Rect2i] = [r0, r1, r2]
				for i: int in range(3):
					var prot_list: Array[Vector2i] = []
					var raw_prot: Array = local_prot[i] as Array
					for pt_var: Variant in raw_prot:
						prot_list.append(_xform_pt(pt_var as Vector2i, 4, 3, orient, origin))
					plan.protected_cells[all_g[i]] = prot_list
				return true

	# Fallback: 2x2 flippable pair + disjoint same-size partner
	if min_area <= 2 and max_area >= 2 and w >= 3 and h >= 2:
		var orients2: Array[int] = [0, 4]
		_shuffle_ints(orients2, rng)
		var positions2: Array[Vector2i] = []
		for oy: int in range(h - 1):
			for ox: int in range(w - 1):
				positions2.append(Vector2i(ox, oy))
		_shuffle_vec2i(positions2, rng)
		for origin: Vector2i in positions2:
			var bound: Rect2i = Rect2i(origin.x, origin.y, 2, 2)
			if not _rect_all_playable(w, h, cells, bound):
				continue
			if _overlaps_any(bound, plan.pre_rects):
				continue
			for orient: int in orients2:
				var r0: Rect2i = _xform_rect(Rect2i(0, 0, 2, 1), 2, 2, orient, origin)
				var r1: Rect2i = _xform_rect(Rect2i(0, 1, 2, 1), 2, 2, orient, origin)
				var temp_taken: Array[Rect2i] = _copy_rects(plan.pre_rects)
				temp_taken.append(r0)
				temp_taken.append(r1)
				var partner: Rect2i = _find_random_rect_of_size(w, h, cells, r0.size, temp_taken, rng)
				if partner.size.x <= 0:
					continue
				plan.pre_rects.append(r0)
				plan.pre_rects.append(r1)
				plan.pre_rects.append(partner)
				plan.forced_twin_pairs.append([r0, partner])
				plan.helper_rects[r1] = true
				plan.protected_cells[r0] = [_xform_pt(Vector2i(0, 0), 2, 2, orient, origin)]
				plan.protected_cells[r1] = [_xform_pt(Vector2i(1, 1), 2, 2, orient, origin)]
				return true
	return false


static func _carve_sleepy_rect(
	w: int,
	h: int,
	cells: PackedByteArray,
	min_area: int,
	max_area: int,
	taken: Array[Rect2i],
	rng: RandomNumberGenerator
) -> Rect2i:
	var sizes: Array[Vector2i] = []
	var lo: int = maxi(2, min_area)
	var hi: int = mini(6, max_area)
	for rw: int in range(1, mini(w, hi) + 1):
		for rh: int in range(1, mini(h, hi) + 1):
			var area: int = rw * rh
			if area >= lo and area <= hi:
				sizes.append(Vector2i(rw, rh))
	if sizes.is_empty() and min_area <= 1 and max_area >= 1:
		sizes.append(Vector2i(1, 1))
	_shuffle_vec2i(sizes, rng)
	for sz: Vector2i in sizes:
		var r: Rect2i = _find_random_rect_of_size(w, h, cells, sz, taken, rng)
		if r.size.x > 0:
			return r
	return Rect2i()


static func _carve_long_rect(
	w: int,
	h: int,
	cells: PackedByteArray,
	min_area: int,
	max_area: int,
	require_relevance: bool,
	taken: Array[Rect2i],
	rng: RandomNumberGenerator
) -> Rect2i:
	var lengths: Array[int] = []
	var preferred: Array[int] = [4, 6, 8, 9]
	for n: int in preferred:
		if n >= min_area and n <= max_area and (n <= w or n <= h):
			lengths.append(n)
	_shuffle_ints(lengths, rng)
	if not require_relevance or lengths.is_empty():
		var extra: Array[int] = []
		for n: int in range(maxi(3, min_area), mini(max_area, maxi(w, h)) + 1):
			if not lengths.has(n):
				extra.append(n)
		_shuffle_ints(extra, rng)
		for n: int in extra:
			lengths.append(n)

	for n: int in lengths:
		var sizes: Array[Vector2i] = []
		if n <= w:
			sizes.append(Vector2i(n, 1))
		if n <= h:
			sizes.append(Vector2i(1, n))
		_shuffle_vec2i(sizes, rng)
		for sz: Vector2i in sizes:
			var r: Rect2i = _find_random_rect_of_size(w, h, cells, sz, taken, rng)
			if r.size.x > 0:
				return r
	return Rect2i()


static func _find_random_rect_of_size(
	w: int,
	h: int,
	cells: PackedByteArray,
	sz: Vector2i,
	taken: Array[Rect2i],
	rng: RandomNumberGenerator
) -> Rect2i:
	if sz.x <= 0 or sz.y <= 0 or sz.x > w or sz.y > h:
		return Rect2i()
	var cands: Array[Rect2i] = []
	for y: int in range(h - sz.y + 1):
		for x: int in range(w - sz.x + 1):
			var r: Rect2i = Rect2i(x, y, sz.x, sz.y)
			if _rect_all_playable(w, h, cells, r) and not _overlaps_any(r, taken):
				cands.append(r)
	if cands.is_empty():
		return Rect2i()
	return cands[rng.randi_range(0, cands.size() - 1)]


static func _assign_kinds(
	w: int,
	h: int,
	cells: PackedByteArray,
	rects: Array[Rect2i],
	kind_counts: Dictionary[String, int],
	plan: _PrePlan,
	require_relevance: bool,
	rng: RandomNumberGenerator
) -> Dictionary:
	var n_rects: int = rects.size()
	var rect_kinds: Array[CatData.Kind] = []
	rect_kinds.resize(n_rects)
	for i: int in range(n_rects):
		rect_kinds[i] = CatData.Kind.NORMAL

	var rect_groups: PackedInt32Array = PackedInt32Array()
	rect_groups.resize(n_rects)
	rect_groups.fill(0)

	var used: PackedByteArray = PackedByteArray()
	used.resize(n_rects)
	used.fill(0)

	var rect_to_idx: Dictionary[Rect2i, int] = {}
	for i: int in range(n_rects):
		rect_to_idx[rects[i]] = i

	var adj: Array[PackedInt32Array] = Tiling.neighbours(rects)
	var fixed_rects: Array[Rect2i] = []
	var next_group: int = 1

	var rem: Dictionary[String, int] = {}
	for k: String in KIND_ORDER:
		rem[k] = int(kind_counts.get(k, 0))

	# 1. Pre-placed mirror pairs
	for mp: Vector2i in plan.mirror_pairs:
		var ra: Rect2i = plan.pre_rects[mp.x]
		var rb: Rect2i = plan.pre_rects[mp.y]
		if not rect_to_idx.has(ra) or not rect_to_idx.has(rb):
			return {}
		var ia: int = rect_to_idx[ra]
		var ib: int = rect_to_idx[rb]
		if used[ia] != 0 or used[ib] != 0 or ia == ib:
			return {}
		used[ia] = 1
		used[ib] = 1
		rect_kinds[ia] = CatData.Kind.MIRROR
		rect_kinds[ib] = CatData.Kind.MIRROR
		rect_groups[ia] = next_group
		rect_groups[ib] = next_group
		next_group += 1
		rem["mirror"] = maxi(0, int(rem["mirror"]) - 1)

	# 2. Pre-placed sleepy rects
	for s_pre_idx: int in plan.sleepy_indices:
		var sr: Rect2i = plan.pre_rects[s_pre_idx]
		if not rect_to_idx.has(sr):
			return {}
		var idx: int = rect_to_idx[sr]
		if used[idx] != 0:
			return {}
		used[idx] = 1
		rect_kinds[idx] = CatData.Kind.SLEEPY
		fixed_rects.append(sr)
		rem["sleepy"] = maxi(0, int(rem["sleepy"]) - 1)

	# 3. Forced twin pairs from gadget
	for pair_var: Variant in plan.forced_twin_pairs:
		var pair_arr: Array = pair_var as Array
		var ra: Rect2i = pair_arr[0] as Rect2i
		var rb: Rect2i = pair_arr[1] as Rect2i
		if not rect_to_idx.has(ra) or not rect_to_idx.has(rb):
			return {}
		var ia: int = rect_to_idx[ra]
		var ib: int = rect_to_idx[rb]
		if used[ia] != 0 or used[ib] != 0 or ia == ib or ra.size != rb.size:
			return {}
		used[ia] = 1
		used[ib] = 1
		rect_kinds[ia] = CatData.Kind.TWIN
		rect_kinds[ib] = CatData.Kind.TWIN
		rect_groups[ia] = next_group
		rect_groups[ib] = next_group
		next_group += 1
		rem["twin"] = maxi(0, int(rem["twin"]) - 1)

	# 4. Forced kitten/mother pairs from gadget
	for pair_var: Variant in plan.forced_km_pairs:
		var pair_arr: Array = pair_var as Array
		var rk: Rect2i = pair_arr[0] as Rect2i
		var rm: Rect2i = pair_arr[1] as Rect2i
		if not rect_to_idx.has(rk) or not rect_to_idx.has(rm):
			return {}
		var ik: int = rect_to_idx[rk]
		var im: int = rect_to_idx[rm]
		if used[ik] != 0 or used[im] != 0 or ik == im or not _rects_touch_edge(rk, rm):
			return {}
		used[ik] = 1
		used[im] = 1
		rect_kinds[ik] = CatData.Kind.KITTEN
		rect_kinds[im] = CatData.Kind.MOTHER
		rect_groups[ik] = next_group
		rect_groups[im] = next_group
		next_group += 1
		rem["kitten"] = maxi(0, int(rem["kitten"]) - 1)

	# 5. Forced single-rect kinds (iterated in deterministic plan.pre_rects order)
	for pr: Rect2i in plan.pre_rects:
		if not plan.forced_kind_by_rect.has(pr):
			continue
		var fk_name: String = plan.forced_kind_by_rect[pr]
		if int(rem.get(fk_name, 0)) <= 0:
			continue
		if not rect_to_idx.has(pr):
			return {}
		var idx: int = rect_to_idx[pr]
		if used[idx] != 0:
			return {}
		if not _rect_satisfies_single_kind(w, h, cells, rects[idx], adj[idx].size(), fk_name):
			return {}
		used[idx] = 1
		rect_kinds[idx] = _kind_from_name(fk_name)
		rem[fk_name] = int(rem[fk_name]) - 1

	# Any remaining mirror or sleepy could not be pre-placed
	if int(rem.get("mirror", 0)) > 0 or int(rem.get("sleepy", 0)) > 0:
		return {}

	var other_constraining: bool = false
	for k: String in KIND_ORDER:
		if k != "mystery" and int(kind_counts.get(k, 0)) > 0:
			if int(kind_counts.get(k, 0)) != _count_requested_cats(kind_counts):
				other_constraining = true

	# 6. Assign remaining BOX
	for _i: int in range(int(rem.get("box", 0))):
		var pick: int = _pick_box_rect(w, h, cells, rects, adj, used, plan.helper_rects, rng)
		if pick == -1:
			return {}
		used[pick] = 1
		rect_kinds[pick] = CatData.Kind.BOX

	# 7. Assign remaining LONG
	var long_strict_composite: bool = require_relevance and not other_constraining
	for _i: int in range(int(rem.get("long", 0))):
		var pick: int = _pick_long_rect(rects, used, plan.helper_rects, long_strict_composite, rng)
		if pick == -1:
			return {}
		used[pick] = 1
		rect_kinds[pick] = CatData.Kind.LONG

	# 8. Assign remaining TWIN pairs
	for _i: int in range(int(rem.get("twin", 0))):
		var pair: Vector2i = _pick_twin_pair(rects, used, plan.helper_rects, require_relevance, rng)
		if pair.x == -1:
			return {}
		used[pair.x] = 1
		used[pair.y] = 1
		rect_kinds[pair.x] = CatData.Kind.TWIN
		rect_kinds[pair.y] = CatData.Kind.TWIN
		rect_groups[pair.x] = next_group
		rect_groups[pair.y] = next_group
		next_group += 1

	# 9. Assign remaining SOCIAL
	for _i: int in range(int(rem.get("social", 0))):
		var pick: int = _pick_degree_rect(rects, adj, used, plan.helper_rects, true, rng)
		if pick == -1:
			return {}
		used[pick] = 1
		rect_kinds[pick] = CatData.Kind.SOCIAL

	# 10. Assign remaining GRUMPY
	for _i: int in range(int(rem.get("grumpy", 0))):
		var pick: int = _pick_degree_rect(rects, adj, used, plan.helper_rects, false, rng)
		if pick == -1:
			return {}
		used[pick] = 1
		rect_kinds[pick] = CatData.Kind.GRUMPY

	# 11. Assign remaining WINDOW
	var window_strict_interior: bool = require_relevance and not other_constraining
	for _i: int in range(int(rem.get("window", 0))):
		var pick: int = _pick_window_rect(
			w,
			h,
			cells,
			rects,
			used,
			plan.helper_rects,
			window_strict_interior,
			rng
		)
		if pick == -1:
			return {}
		used[pick] = 1
		rect_kinds[pick] = CatData.Kind.WINDOW

	# 12. Assign remaining KITTEN + MOTHER pairs
	for _i: int in range(int(rem.get("kitten", 0))):
		var pair: Vector2i = _pick_kitten_pair(rects, adj, used, plan.helper_rects, require_relevance, rng)
		if pair.x == -1:
			return {}
		used[pair.x] = 1
		used[pair.y] = 1
		rect_kinds[pair.x] = CatData.Kind.KITTEN
		rect_kinds[pair.y] = CatData.Kind.MOTHER
		rect_groups[pair.x] = next_group
		rect_groups[pair.y] = next_group
		next_group += 1

	# 13. Assign remaining MYSTERY
	for _i: int in range(int(rem.get("mystery", 0))):
		var pick: int = _pick_mystery_rect(rects, used, plan.helper_rects, rng)
		if pick == -1:
			return {}
		used[pick] = 1
		rect_kinds[pick] = CatData.Kind.MYSTERY

	return {
		"kinds": rect_kinds,
		"groups": rect_groups,
		"fixed": fixed_rects,
	}


static func _rect_satisfies_single_kind(
	w: int,
	h: int,
	cells: PackedByteArray,
	r: Rect2i,
	degree: int,
	k_name: String
) -> bool:
	var area: int = r.size.x * r.size.y
	match k_name:
		"box":
			return r.size.x == r.size.y and area >= 4 and LevelData.BOX_VALID_NUMBERS.has(area)
		"long":
			return (r.size.x == 1 or r.size.y == 1) and area >= 3
		"window":
			return Tiling.touches_window(w, h, cells, r)
		"social":
			return degree >= 3
		"grumpy":
			return degree <= 2
		"mystery":
			return area >= 1
	return false


static func _kind_from_name(k_name: String) -> CatData.Kind:
	return CatData.KIND_NAMES.get(k_name, CatData.Kind.NORMAL)


static func _pick_box_rect(
	w: int,
	h: int,
	cells: PackedByteArray,
	rects: Array[Rect2i],
	adj: Array[PackedInt32Array],
	used: PackedByteArray,
	helpers: Dictionary[Rect2i, bool],
	rng: RandomNumberGenerator
) -> int:
	var tier1: Array[int] = []
	var tier2: Array[int] = []
	var tier3: Array[int] = []
	for i: int in range(rects.size()):
		if used[i] != 0:
			continue
		var r: Rect2i = rects[i]
		var area: int = r.size.x * r.size.y
		if r.size.x != r.size.y or area < 4 or not LevelData.BOX_VALID_NUMBERS.has(area):
			continue
		var is_helper: bool = helpers.has(r)
		var has_aligned_neighbor: bool = false
		for nb: int in adj[i]:
			var nr: Rect2i = rects[nb]
			if (
				(nr.position.y == r.position.y and nr.size.y == r.size.y)
				or (nr.position.x == r.position.x and nr.size.x == r.size.x)
			):
				has_aligned_neighbor = true
				break
		if not is_helper and has_aligned_neighbor and _can_stretch_line(w, h, cells, r, area):
			tier1.append(i)
		elif not is_helper:
			tier2.append(i)
		else:
			tier3.append(i)
	if not tier1.is_empty():
		return tier1[rng.randi_range(0, tier1.size() - 1)]
	if not tier2.is_empty():
		return tier2[rng.randi_range(0, tier2.size() - 1)]
	if not tier3.is_empty():
		return tier3[rng.randi_range(0, tier3.size() - 1)]
	return -1


static func _can_stretch_line(w: int, h: int, cells: PackedByteArray, r: Rect2i, area: int) -> bool:
	for y: int in range(r.position.y, r.position.y + r.size.y):
		var run: int = 0
		for x: int in range(w):
			if cells[y * w + x] == LevelData.CELL_EMPTY:
				run += 1
				if run >= area and x >= r.position.x and x - area + 1 < r.position.x + r.size.x:
					return true
			else:
				run = 0
	for x: int in range(r.position.x, r.position.x + r.size.x):
		var run: int = 0
		for y: int in range(h):
			if cells[y * w + x] == LevelData.CELL_EMPTY:
				run += 1
				if run >= area and y >= r.position.y and y - area + 1 < r.position.y + r.size.y:
					return true
			else:
				run = 0
	return false


static func _pick_long_rect(
	rects: Array[Rect2i],
	used: PackedByteArray,
	helpers: Dictionary[Rect2i, bool],
	strict_composite: bool,
	rng: RandomNumberGenerator
) -> int:
	var comp_non_helper: Array[int] = []
	var comp_helper: Array[int] = []
	var any_line: Array[int] = []
	for i: int in range(rects.size()):
		if used[i] != 0:
			continue
		var r: Rect2i = rects[i]
		var area: int = r.size.x * r.size.y
		if (r.size.x != 1 and r.size.y != 1) or area < 3:
			continue
		if _is_composite(area):
			if helpers.has(r):
				comp_helper.append(i)
			else:
				comp_non_helper.append(i)
		elif not strict_composite:
			any_line.append(i)
	if not comp_non_helper.is_empty():
		return comp_non_helper[rng.randi_range(0, comp_non_helper.size() - 1)]
	if not comp_helper.is_empty():
		return comp_helper[rng.randi_range(0, comp_helper.size() - 1)]
	if not any_line.is_empty():
		return any_line[rng.randi_range(0, any_line.size() - 1)]
	return -1


static func _is_composite(n: int) -> bool:
	if n < 4:
		return false
	var d: int = 2
	while d * d <= n:
		if n % d == 0:
			return true
		d += 1
	return false


static func _pick_twin_pair(
	rects: Array[Rect2i],
	used: PackedByteArray,
	helpers: Dictionary[Rect2i, bool],
	require_relevance: bool,
	rng: RandomNumberGenerator
) -> Vector2i:
	var tier1: Array[Vector2i] = [] # non-square, area >= 2, non-helper
	var tier2: Array[Vector2i] = [] # square area >= 4 or helper non-square
	var tier3: Array[Vector2i] = [] # any identical size (area >= 1)
	var n: int = rects.size()
	for i: int in range(n):
		if used[i] != 0:
			continue
		var ri: Rect2i = rects[i]
		var area: int = ri.size.x * ri.size.y
		for j: int in range(i + 1, n):
			if used[j] != 0:
				continue
			var rj: Rect2i = rects[j]
			if ri.size != rj.size:
				continue
			var any_helper: bool = helpers.has(ri) or helpers.has(rj)
			if area >= 2 and ri.size.x != ri.size.y and not any_helper:
				tier1.append(Vector2i(i, j))
			elif area >= 2:
				tier2.append(Vector2i(i, j))
			elif not require_relevance:
				tier3.append(Vector2i(i, j))
	if not tier1.is_empty():
		return tier1[rng.randi_range(0, tier1.size() - 1)]
	if not tier2.is_empty():
		return tier2[rng.randi_range(0, tier2.size() - 1)]
	if not tier3.is_empty():
		return tier3[rng.randi_range(0, tier3.size() - 1)]
	return Vector2i(-1, -1)


static func _pick_degree_rect(
	rects: Array[Rect2i],
	adj: Array[PackedInt32Array],
	used: PackedByteArray,
	helpers: Dictionary[Rect2i, bool],
	is_social: bool,
	rng: RandomNumberGenerator
) -> int:
	var tier1: Array[int] = []
	var tier2: Array[int] = []
	var tier3: Array[int] = []
	for i: int in range(rects.size()):
		if used[i] != 0:
			continue
		var deg: int = adj[i].size()
		if is_social and deg < 3:
			continue
		if not is_social and deg > 2:
			continue
		var r: Rect2i = rects[i]
		var area: int = r.size.x * r.size.y
		var is_boundary_deg: bool = (deg == 3) if is_social else (deg == 2)
		if not helpers.has(r) and area >= 2 and is_boundary_deg:
			tier1.append(i)
		elif not helpers.has(r) and area >= 2:
			tier2.append(i)
		else:
			tier3.append(i)
	if not tier1.is_empty():
		return tier1[rng.randi_range(0, tier1.size() - 1)]
	if not tier2.is_empty():
		return tier2[rng.randi_range(0, tier2.size() - 1)]
	if not tier3.is_empty():
		return tier3[rng.randi_range(0, tier3.size() - 1)]
	return -1


static func _pick_window_rect(
	w: int,
	h: int,
	cells: PackedByteArray,
	rects: Array[Rect2i],
	used: PackedByteArray,
	helpers: Dictionary[Rect2i, bool],
	strict_interior: bool,
	rng: RandomNumberGenerator
) -> int:
	var tier1: Array[int] = []
	var tier2: Array[int] = []
	var tier3: Array[int] = []
	for i: int in range(rects.size()):
		if used[i] != 0:
			continue
		var r: Rect2i = rects[i]
		if not Tiling.touches_window(w, h, cells, r):
			continue
		var has_int: bool = _rect_has_interior_cell(w, h, cells, r)
		if has_int and not helpers.has(r):
			tier1.append(i)
		elif has_int:
			tier2.append(i)
		elif not strict_interior:
			tier3.append(i)
	if not tier1.is_empty():
		return tier1[rng.randi_range(0, tier1.size() - 1)]
	if not tier2.is_empty():
		return tier2[rng.randi_range(0, tier2.size() - 1)]
	if not tier3.is_empty():
		return tier3[rng.randi_range(0, tier3.size() - 1)]
	return -1


static func _pick_kitten_pair(
	rects: Array[Rect2i],
	adj: Array[PackedInt32Array],
	used: PackedByteArray,
	helpers: Dictionary[Rect2i, bool],
	require_relevance: bool,
	rng: RandomNumberGenerator
) -> Vector2i:
	var tier1: Array[Vector2i] = []
	var tier2: Array[Vector2i] = []
	var tier3: Array[Vector2i] = []
	for i: int in range(rects.size()):
		if used[i] != 0:
			continue
		var ri: Rect2i = rects[i]
		var ai: int = ri.size.x * ri.size.y
		for j: int in adj[i]:
			if j <= i or used[j] != 0:
				continue
			var rj: Rect2i = rects[j]
			var aj: int = rj.size.x * rj.size.y
			var any_helper: bool = helpers.has(ri) or helpers.has(rj)
			var can_sep: bool = ai >= 2 or aj >= 2
			if ai >= 2 and aj >= 2 and not any_helper:
				tier1.append(Vector2i(i, j))
			elif can_sep:
				tier2.append(Vector2i(i, j))
			elif not require_relevance:
				tier3.append(Vector2i(i, j))

	var chosen: Vector2i = Vector2i(-1, -1)
	if not tier1.is_empty():
		chosen = tier1[rng.randi_range(0, tier1.size() - 1)]
	elif not tier2.is_empty():
		chosen = tier2[rng.randi_range(0, tier2.size() - 1)]
	elif not tier3.is_empty():
		chosen = tier3[rng.randi_range(0, tier3.size() - 1)]
	else:
		return chosen

	if rng.randi_range(0, 1) == 1:
		return Vector2i(chosen.y, chosen.x)
	return chosen


static func _pick_mystery_rect(
	rects: Array[Rect2i],
	used: PackedByteArray,
	helpers: Dictionary[Rect2i, bool],
	rng: RandomNumberGenerator
) -> int:
	var tier1: Array[int] = []
	var tier2: Array[int] = []
	var tier3: Array[int] = []
	for i: int in range(rects.size()):
		if used[i] != 0:
			continue
		var r: Rect2i = rects[i]
		var area: int = r.size.x * r.size.y
		if area >= 2 and area <= 6 and not helpers.has(r):
			tier1.append(i)
		elif area >= 2:
			tier2.append(i)
		else:
			tier3.append(i)
	if not tier1.is_empty():
		return tier1[rng.randi_range(0, tier1.size() - 1)]
	if not tier2.is_empty():
		return tier2[rng.randi_range(0, tier2.size() - 1)]
	if not tier3.is_empty():
		return tier3[rng.randi_range(0, tier3.size() - 1)]
	return -1


static func _place_cats(
	w: int,
	h: int,
	cells: PackedByteArray,
	rects: Array[Rect2i],
	rect_kinds: Array[CatData.Kind],
	rect_groups: PackedInt32Array,
	plan: _PrePlan,
	require_relevance: bool,
	tier: int,
	rng: RandomNumberGenerator
) -> Array[CatData]:
	var n: int = rects.size()
	var cats: Array[CatData] = []
	cats.resize(n)

	var placed_grid: PackedByteArray = PackedByteArray()
	placed_grid.resize(w * h)
	placed_grid.fill(0)

	# Place constrained rects first, then remaining rects
	var order: Array[int] = []
	for i: int in range(n):
		if plan.protected_cells.has(rects[i]) or rect_kinds[i] != CatData.Kind.NORMAL:
			order.append(i)
	for i: int in range(n):
		if not plan.protected_cells.has(rects[i]) and rect_kinds[i] == CatData.Kind.NORMAL:
			order.append(i)

	var group_pos: Dictionary[int, Vector2i] = {}

	for idx: int in order:
		var r: Rect2i = rects[idx]
		var k: CatData.Kind = rect_kinds[idx]
		var g: int = rect_groups[idx]

		var cell_pool: Array[Vector2i] = _candidate_cells_for_rect(w, h, cells, r, k, plan, require_relevance)
		var best_cell: Vector2i = cell_pool[0]
		var best_score: float = -1e18

		for pt: Vector2i in cell_pool:
			var sc: float = rng.randf() * 0.5
			var win_max: int = _max_window_cats_if_placed(w, h, placed_grid, pt)
			if win_max > BoringFilter.CLUSTER_MAX:
				sc -= 100.0 * float(win_max - BoringFilter.CLUSTER_MAX)
			elif tier >= 3:
				sc -= 2.5 * float(_count_ortho_cats(w, h, placed_grid, pt))

			if (
				require_relevance
				and (k == CatData.Kind.KITTEN or k == CatData.Kind.MOTHER)
				and g > 0
				and group_pos.has(g)
			):
				var partner_pt: Vector2i = group_pos[g]
				var dist: int = absi(pt.x - partner_pt.x) + absi(pt.y - partner_pt.y)
				if dist <= 1:
					sc -= 200.0
				elif dist >= 2:
					sc += 10.0

			if sc > best_score:
				best_score = sc
				best_cell = pt

		var cat: CatData = CatData.new()
		cat.pos = best_cell
		cat.number = r.size.x * r.size.y
		cat.kind = k
		cat.group = g
		cat.personality = PERSONALITIES[rng.randi_range(0, PERSONALITIES.size() - 1)]
		cats[idx] = cat
		placed_grid[best_cell.y * w + best_cell.x] = 1
		if g > 0 and (k == CatData.Kind.KITTEN or k == CatData.Kind.MOTHER):
			group_pos[g] = best_cell

	return cats


static func _candidate_cells_for_rect(
	w: int,
	h: int,
	cells: PackedByteArray,
	r: Rect2i,
	k: CatData.Kind,
	plan: _PrePlan,
	require_relevance: bool
) -> Array[Vector2i]:
	var pool: Array[Vector2i] = []
	if plan.protected_cells.has(r):
		var raw_prot: Array = plan.protected_cells[r] as Array
		for pt_var: Variant in raw_prot:
			var pt: Vector2i = pt_var as Vector2i
			if r.has_point(pt):
				pool.append(pt)
		if not pool.is_empty():
			return pool

	if k == CatData.Kind.WINDOW and require_relevance:
		for y: int in range(r.position.y, r.position.y + r.size.y):
			for x: int in range(r.position.x, r.position.x + r.size.x):
				var pt: Vector2i = Vector2i(x, y)
				if _is_interior_cell(w, h, cells, pt):
					pool.append(pt)
		if not pool.is_empty():
			return pool

	for y: int in range(r.position.y, r.position.y + r.size.y):
		for x: int in range(r.position.x, r.position.x + r.size.x):
			pool.append(Vector2i(x, y))
	return pool


static func _repair_uniqueness(
	level: LevelData,
	target_rects: Array[Rect2i],
	plan: _PrePlan,
	require_relevance: bool,
	rng: RandomNumberGenerator
) -> bool:
	var n: int = level.cats.size()
	var w: int = level.width
	var h: int = level.height
	var max_moves: int = clampi(n, 12, 18)

	var partner_idx: PackedInt32Array = PackedInt32Array()
	partner_idx.resize(n)
	partner_idx.fill(-1)
	for i: int in range(n):
		var p_cat: CatData = KindRules.partner(level, level.cats[i])
		if p_cat != null:
			partner_idx[i] = level.cats.find(p_cat)

	var cat_grid: PackedByteArray = PackedByteArray()
	cat_grid.resize(w * h)
	cat_grid.fill(0)
	for c: CatData in level.cats:
		cat_grid[c.pos.y * w + c.pos.x] = 1

	var seen_alts: Array = []

	for move_idx: int in range(max_moves + 1):
		last_stats["solver_calls"] = int(last_stats["solver_calls"]) + 1
		var sols: Array = Solver.solve_all(level, 2)
		if sols.size() == 1:
			return true
		if sols.size() == 0:
			return false
		if move_idx == max_moves:
			return false

		var alt: Array[Rect2i] = _extract_alternative_solution(sols, level.cats, target_rects)
		if alt.is_empty():
			return false
		seen_alts.append(alt)

		var best_cat: int = -1
		var best_pos: Vector2i = Vector2i.ZERO
		var best_score: float = -1e18

		for ci: int in range(n):
			if alt[ci] == target_rects[ci]:
				continue
			var cat: CatData = level.cats[ci]
			if cat.kind == CatData.Kind.SLEEPY:
				continue

			var tr: Rect2i = target_rects[ci]
			var ar: Rect2i = alt[ci]
			var old_pos: Vector2i = cat.pos
			var old_win_max: int = _max_window_cats_if_placed(w, h, cat_grid, old_pos) - 1
			cat_grid[old_pos.y * w + old_pos.x] = 0

			var has_prot: bool = plan.protected_cells.has(tr)
			var prot_arr: Array = plan.protected_cells[tr] as Array if has_prot else []

			for y: int in range(tr.position.y, tr.position.y + tr.size.y):
				for x: int in range(tr.position.x, tr.position.x + tr.size.x):
					var cand_pos: Vector2i = Vector2i(x, y)
					if ar.has_point(cand_pos):
						continue

					var score: float = rng.randf() * 0.5

					# Never resurrect any previously killed alternative solution
					var prev_count: int = seen_alts.size() - 1
					for ai: int in range(prev_count):
						var prev_alt: Array[Rect2i] = seen_alts[ai] as Array[Rect2i]
						if prev_alt[ci].has_point(cand_pos):
							if _alt_all_other_cats_inside(prev_alt, level.cats, ci):
								score -= 1000.0
						else:
							score += 1.5

					# Keep protected gadget cells intact
					if has_prot:
						if prot_arr.has(cand_pos):
							score += 12.0
						else:
							score -= 400.0

					# Preserve kind relevance constraints
					if require_relevance:
						if cat.kind == CatData.Kind.WINDOW:
							if not _is_interior_cell(w, h, level.cells, cand_pos):
								score -= 250.0
						elif cat.kind == CatData.Kind.KITTEN or cat.kind == CatData.Kind.MOTHER:
							var pi: int = partner_idx[ci]
							if pi != -1:
								var ppos: Vector2i = level.cats[pi].pos
								var dist: int = absi(cand_pos.x - ppos.x) + absi(cand_pos.y - ppos.y)
								if dist <= 1:
									score -= 250.0

					# Cluster & tier >= 3 auto_placed hygiene
					var new_win_max: int = _max_window_cats_if_placed(w, h, cat_grid, cand_pos)
					if new_win_max > BoringFilter.CLUSTER_MAX:
						score -= 60.0 * float(new_win_max - BoringFilter.CLUSTER_MAX)
					elif old_win_max > BoringFilter.CLUSTER_MAX:
						score += 20.0

					if level.tier >= 3:
						score -= 3.0 * float(_count_ortho_cats(w, h, cat_grid, cand_pos))

					if score > best_score:
						best_score = score
						best_cat = ci
						best_pos = cand_pos

			cat_grid[old_pos.y * w + old_pos.x] = 1

		if best_cat == -1:
			return false

		var prev_pos: Vector2i = level.cats[best_cat].pos
		cat_grid[prev_pos.y * w + prev_pos.x] = 0
		level.cats[best_cat].pos = best_pos
		cat_grid[best_pos.y * w + best_pos.x] = 1

	return false


static func _extract_alternative_solution(
	sols: Array,
	cats: Array[CatData],
	target_rects: Array[Rect2i]
) -> Array[Rect2i]:
	var n: int = cats.size()
	for s_idx: int in range(sols.size()):
		var raw_sol: Array = sols[s_idx] as Array
		if raw_sol.size() != n:
			continue
		var aligned: Array[Rect2i] = []
		aligned.resize(n)
		var ok: bool = true
		for ci: int in range(n):
			var cpos: Vector2i = cats[ci].pos
			var direct: Rect2i = raw_sol[ci] as Rect2i
			if direct.has_point(cpos):
				aligned[ci] = direct
			else:
				var found: bool = false
				for item: Variant in raw_sol:
					var rr: Rect2i = item as Rect2i
					if rr.has_point(cpos):
						aligned[ci] = rr
						found = true
						break
				if not found:
					ok = false
					break
		if not ok:
			continue
		var differs: bool = false
		for ci: int in range(n):
			if aligned[ci] != target_rects[ci]:
				differs = true
				break
		if differs:
			return aligned
	return []


static func _alt_all_other_cats_inside(
	alt: Array[Rect2i],
	cats: Array[CatData],
	skip_idx: int
) -> bool:
	for i: int in range(cats.size()):
		if i == skip_idx:
			continue
		if not alt[i].has_point(cats[i].pos):
			return false
	return true


static func _as_normal_level(level: LevelData) -> LevelData:
	var copy: LevelData = LevelData.new()
	copy.id = level.id
	copy.width = level.width
	copy.height = level.height
	copy.tier = level.tier
	copy.cells = level.cells.duplicate()
	copy.solution = _copy_rects(level.solution)
	copy.fixed = []
	for cat: CatData in level.cats:
		var nc: CatData = CatData.new()
		nc.pos = cat.pos
		nc.number = cat.number
		nc.kind = CatData.Kind.NORMAL
		nc.group = 0
		nc.personality = cat.personality
		copy.cats.append(nc)
	return copy


static func _mystery_is_nontrivial(level: LevelData) -> bool:
	for cat: CatData in level.cats:
		if cat.kind == CatData.Kind.MYSTERY:
			var cands: Array[Rect2i] = Solver.candidates(level, cat)
			if cands.size() >= 2:
				return true
	return false


static func _max_window_cats_if_placed(
	w: int,
	h: int,
	cat_grid: PackedByteArray,
	pt: Vector2i
) -> int:
	var max_cnt: int = 0
	var wy_min: int = maxi(0, pt.y - 2)
	var wy_max: int = mini(h - 1, pt.y)
	var wx_min: int = maxi(0, pt.x - 2)
	var wx_max: int = mini(w - 1, pt.x)
	for wy: int in range(wy_min, wy_max + 1):
		var y_end: int = mini(h, wy + 3)
		for wx: int in range(wx_min, wx_max + 1):
			var x_end: int = mini(w, wx + 3)
			var cnt: int = 1
			for y: int in range(wy, y_end):
				var row_off: int = y * w
				for x: int in range(wx, x_end):
					if cat_grid[row_off + x] != 0:
						cnt += 1
			if cnt > max_cnt:
				max_cnt = cnt
	return max_cnt


static func _count_ortho_cats(w: int, h: int, cat_grid: PackedByteArray, pt: Vector2i) -> int:
	var cnt: int = 0
	if pt.x > 0 and cat_grid[pt.y * w + pt.x - 1] != 0:
		cnt += 1
	if pt.x + 1 < w and cat_grid[pt.y * w + pt.x + 1] != 0:
		cnt += 1
	if pt.y > 0 and cat_grid[(pt.y - 1) * w + pt.x] != 0:
		cnt += 1
	if pt.y + 1 < h and cat_grid[(pt.y + 1) * w + pt.x] != 0:
		cnt += 1
	return cnt


static func _is_playable_cell(w: int, h: int, cells: PackedByteArray, pt: Vector2i) -> bool:
	if pt.x < 0 or pt.y < 0 or pt.x >= w or pt.y >= h:
		return false
	return cells[pt.y * w + pt.x] == LevelData.CELL_EMPTY


static func _is_interior_cell(w: int, h: int, cells: PackedByteArray, pt: Vector2i) -> bool:
	if pt.x <= 0 or pt.y <= 0 or pt.x >= w - 1 or pt.y >= h - 1:
		return false
	if cells[pt.y * w + (pt.x - 1)] == LevelData.CELL_VOID:
		return false
	if cells[pt.y * w + (pt.x + 1)] == LevelData.CELL_VOID:
		return false
	if cells[(pt.y - 1) * w + pt.x] == LevelData.CELL_VOID:
		return false
	if cells[(pt.y + 1) * w + pt.x] == LevelData.CELL_VOID:
		return false
	return true


static func _rect_has_interior_cell(w: int, h: int, cells: PackedByteArray, r: Rect2i) -> bool:
	for y: int in range(r.position.y, r.position.y + r.size.y):
		for x: int in range(r.position.x, r.position.x + r.size.x):
			if _is_interior_cell(w, h, cells, Vector2i(x, y)):
				return true
	return false


static func _rect_all_playable(w: int, h: int, cells: PackedByteArray, r: Rect2i) -> bool:
	if r.size.x <= 0 or r.size.y <= 0:
		return false
	if r.position.x < 0 or r.position.y < 0:
		return false
	if r.position.x + r.size.x > w or r.position.y + r.size.y > h:
		return false
	for y: int in range(r.position.y, r.position.y + r.size.y):
		var row_off: int = y * w
		for x: int in range(r.position.x, r.position.x + r.size.x):
			if cells[row_off + x] != LevelData.CELL_EMPTY:
				return false
	return true


static func _rects_overlap(a: Rect2i, b: Rect2i) -> bool:
	if a.size.x <= 0 or a.size.y <= 0 or b.size.x <= 0 or b.size.y <= 0:
		return false
	return (
		a.position.x < b.position.x + b.size.x
		and b.position.x < a.position.x + a.size.x
		and a.position.y < b.position.y + b.size.y
		and b.position.y < a.position.y + a.size.y
	)


static func _overlaps_any(r: Rect2i, list: Array[Rect2i]) -> bool:
	for other: Rect2i in list:
		if _rects_overlap(r, other):
			return true
	return false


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


static func _xform_pt(
	pt: Vector2i,
	bw: int,
	bh: int,
	orient: int,
	origin: Vector2i
) -> Vector2i:
	var flip_x: bool = (orient & 1) != 0
	var flip_y: bool = (orient & 2) != 0
	var swap_xy: bool = (orient & 4) != 0
	var x1: int = (bw - 1 - pt.x) if flip_x else pt.x
	var y1: int = (bh - 1 - pt.y) if flip_y else pt.y
	if swap_xy:
		return Vector2i(origin.x + y1, origin.y + x1)
	return Vector2i(origin.x + x1, origin.y + y1)


static func _xform_rect(
	r: Rect2i,
	bw: int,
	bh: int,
	orient: int,
	origin: Vector2i
) -> Rect2i:
	var flip_x: bool = (orient & 1) != 0
	var flip_y: bool = (orient & 2) != 0
	var swap_xy: bool = (orient & 4) != 0
	var rx1: int = (bw - r.position.x - r.size.x) if flip_x else r.position.x
	var ry1: int = (bh - r.position.y - r.size.y) if flip_y else r.position.y
	if swap_xy:
		return Rect2i(origin.x + ry1, origin.y + rx1, r.size.y, r.size.x)
	return Rect2i(origin.x + rx1, origin.y + ry1, r.size.x, r.size.y)


static func _map_corner_pt(
	lx: int,
	ly: int,
	w: int,
	h: int,
	flip_x: bool,
	flip_y: bool,
	swap_xy: bool
) -> Vector2i:
	var tx: int = ly if swap_xy else lx
	var ty: int = lx if swap_xy else ly
	var gx: int = (w - 1 - tx) if flip_x else tx
	var gy: int = (h - 1 - ty) if flip_y else ty
	return Vector2i(gx, gy)


static func _rect_from_two_pts(a: Vector2i, b: Vector2i) -> Rect2i:
	var x1: int = mini(a.x, b.x)
	var y1: int = mini(a.y, b.y)
	var x2: int = maxi(a.x, b.x)
	var y2: int = maxi(a.y, b.y)
	return Rect2i(x1, y1, x2 - x1 + 1, y2 - y1 + 1)


static func _shuffle_ints(arr: Array[int], rng: RandomNumberGenerator) -> void:
	for i: int in range(arr.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var tmp: int = arr[i]
		arr[i] = arr[j]
		arr[j] = tmp


static func _shuffle_vec2i(arr: Array[Vector2i], rng: RandomNumberGenerator) -> void:
	for i: int in range(arr.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var tmp: Vector2i = arr[i]
		arr[i] = arr[j]
		arr[j] = tmp


static func _shuffle_rects(arr: Array[Rect2i], rng: RandomNumberGenerator) -> void:
	for i: int in range(arr.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var tmp: Rect2i = arr[i]
		arr[i] = arr[j]
		arr[j] = tmp
