extends SceneTree

## Deterministic seeded generator for Day 5 cat-kind test levels.
## Usage:
##   godot --headless --path . --script res://scripts/tools/make_kind_levels.gd
## Generates res://levels/tests/kinds_<kind>.json for all 10 special kinds
## plus res://levels/tests/kinds_mixed.json (3 kinds), each 6x6 or 7x7, with a
## unique solution (Solver.count_solutions(level, 2) == 1), at most 2 one-cell
## blankets, and a kind rule that demonstrably matters.

const OUTPUT_DIR: String = "res://levels/tests"
const BASE_SEED: int = 20260505
const MAX_TILING_ATTEMPTS: int = 400
const CAT_RETRIES_PER_TILING: int = 2
const MAX_GUIDED_STEPS: int = 24
const MAX_ONE_CELL_BLANKETS: int = 2

const TARGET_KINDS: Array[String] = [
	"mystery",
	"box",
	"long",
	"twin",
	"kitten",
	"grumpy",
	"social",
	"window",
	"sleepy",
	"mirror",
	"mixed",
]

const PERSONALITIES: Array[String] = [
	"sleepy",
	"curious",
	"playful",
	"shy",
	"lazy",
	"princess",
	"greedy",
]

var _ran: bool = false


class _Draft:
	var width: int = 6
	var height: int = 6
	var rects: Array[Rect2i] = []
	var cat_pos: Array[Vector2i] = []
	var kinds: Array[CatData.Kind] = []
	var groups: Array[int] = []
	var fixed_flags: Array[bool] = []
	var locked_pos: Array[bool] = []
	var motif_count: int = 0


class _GenResult:
	var level: LevelData = null
	var attempts: int = 0
	var elapsed_ms: int = 0
	var relaxed_solutions: int = 0
	var special_count: int = 0
	var ones_count: int = 0
	var note: String = ""


class _CatMove:
	var cat_idx: int = 0
	var cells: Array[Vector2i] = []


func _process(_delta: float) -> bool:
	if _ran:
		return false
	_ran = true
	_run()
	return false


func _run() -> void:
	var total_t0: int = Time.get_ticks_msec()
	var abs_dir: String = ProjectSettings.globalize_path(OUTPUT_DIR)
	var mk_err: Error = DirAccess.make_dir_recursive_absolute(abs_dir)
	if mk_err != OK and mk_err != ERR_ALREADY_EXISTS:
		push_error("make_kind_levels: failed to create directory '%s' (err=%d)" % [OUTPUT_DIR, mk_err])
		quit(1)
		return

	var ok_count: int = 0
	var fail_count: int = 0

	for idx: int in range(TARGET_KINDS.size()):
		var kind_tag: String = TARGET_KINDS[idx]
		var rng: RandomNumberGenerator = RandomNumberGenerator.new()
		rng.seed = BASE_SEED + (idx + 1) * 7919

		var res: _GenResult = null
		if kind_tag == "mystery":
			res = _generate_mystery_level(rng)
		elif kind_tag == "mixed":
			res = _generate_mixed_level(rng)
		else:
			res = _generate_single_kind_level(kind_tag, rng)

		var out_path: String = "%s/kinds_%s.json" % [OUTPUT_DIR, kind_tag]
		if res.level == null:
			fail_count += 1
			print(
				"FAIL | kind=%-8s | attempts=%d | ms=%d | detail=failed to find valid unique level"
				% [kind_tag, res.attempts, res.elapsed_ms]
			)
			continue

		if not _write_level_json(out_path, res.level):
			fail_count += 1
			print("FAIL | kind=%-8s | detail=failed to write %s" % [kind_tag, out_path])
			continue

		ok_count += 1
		print(
			"OK   | kind=%-8s | size=%dx%d | cats=%2d | special=%d | ones=%d | relaxed=%d | attempts=%3d | ms=%4d | %s%s"
			% [
				kind_tag,
				res.level.width,
				res.level.height,
				res.level.cats.size(),
				res.special_count,
				res.ones_count,
				res.relaxed_solutions,
				res.attempts,
				res.elapsed_ms,
				out_path,
				(" | " + res.note) if not res.note.is_empty() else "",
			]
		)

	var total_ms: int = Time.get_ticks_msec() - total_t0
	print(
		"make_kind_levels: %d/%d generated (%d failed) in %d ms"
		% [ok_count, TARGET_KINDS.size(), fail_count, total_ms]
	)
	quit(0 if fail_count == 0 else 1)


func _generate_single_kind_level(kind_tag: String, rng: RandomNumberGenerator) -> _GenResult:
	var res: _GenResult = _GenResult.new()
	var t0: int = Time.get_ticks_msec()
	var level_id: String = "kinds_" + kind_tag

	for attempt: int in range(1, MAX_TILING_ATTEMPTS + 1):
		res.attempts = attempt
		var draft: _Draft = _build_draft_for_kind(kind_tag, rng)
		if draft == null:
			continue

		var refined: LevelData = _refine_cats_for_uniqueness(draft, level_id, 2, rng)
		if refined == null:
			continue

		var relaxed: LevelData = _make_relaxed_level(draft, level_id + "_relaxed", 2, -1)
		var relaxed_count: int = Solver.count_solutions(relaxed, 2)
		if relaxed_count < 2:
			continue

		# Optionally promote one extra qualifying non-motif rect so levels can have 1-2 special cats.
		_try_promote_second_cat(draft, kind_tag, level_id, 2, rng)

		var final_level: LevelData = _build_level_from_draft(draft, level_id, 2)
		if not _verify_final_level(final_level, draft.rects):
			continue

		var final_relaxed: LevelData = _make_relaxed_level(draft, level_id + "_relaxed", 2, -1)
		var final_relaxed_count: int = Solver.count_solutions(final_relaxed, 2)
		if final_relaxed_count < 2:
			continue

		res.level = final_level
		res.elapsed_ms = Time.get_ticks_msec() - t0
		res.relaxed_solutions = final_relaxed_count
		res.special_count = _count_special_cats(final_level)
		res.ones_count = _count_ones(draft.rects)
		return res

	res.elapsed_ms = Time.get_ticks_msec() - t0
	return res


func _generate_mystery_level(rng: RandomNumberGenerator) -> _GenResult:
	var res: _GenResult = _GenResult.new()
	var t0: int = Time.get_ticks_msec()
	var level_id: String = "kinds_mystery"

	for attempt: int in range(1, MAX_TILING_ATTEMPTS + 1):
		res.attempts = attempt
		var draft: _Draft = _Draft.new()
		draft.width = 6
		draft.height = 6
		if not _fill_remaining_cells(draft, rng):
			continue
		if draft.rects.size() < 6:
			continue

		# First get a unique all-NORMAL board quickly (necessary condition for mystery uniqueness).
		var normal_lvl: LevelData = _refine_cats_for_uniqueness(draft, level_id + "_norm", 2, rng)
		if normal_lvl == null:
			continue

		var want_two: bool = attempt <= 250
		var eligible: Array[int] = []
		for i: int in range(draft.rects.size()):
			var r: Rect2i = draft.rects[i]
			var area: int = r.size.x * r.size.y
			if area >= (2 if want_two else 3):
				eligible.append(i)
		if eligible.size() < (2 if want_two else 1):
			continue

		if want_two:
			var pairs: Array[Vector2i] = []
			var touching_pairs: Array[Vector2i] = []
			for a: int in range(eligible.size()):
				for b: int in range(a + 1, eligible.size()):
					var i: int = eligible[a]
					var j: int = eligible[b]
					if _rects_touch_edge(draft.rects[i], draft.rects[j]):
						touching_pairs.append(Vector2i(i, j))
					else:
						pairs.append(Vector2i(i, j))
			_shuffle_vec2i_array(pairs, rng)
			_shuffle_vec2i_array(touching_pairs, rng)
			for tp: Vector2i in touching_pairs:
				pairs.append(tp)

			var max_pairs: int = mini(pairs.size(), 16)
			for p_idx: int in range(max_pairs):
				var pair: Vector2i = pairs[p_idx]
				var saved_pos: Array[Vector2i] = _copy_vec2i_array(draft.cat_pos)
				draft.kinds[pair.x] = CatData.Kind.MYSTERY
				draft.kinds[pair.y] = CatData.Kind.MYSTERY
				draft.locked_pos[pair.x] = true
				draft.locked_pos[pair.y] = true

				var cand_lvl: LevelData = _refine_existing_cats(draft, level_id, 2, rng, 10)
				if cand_lvl != null and _verify_final_level(cand_lvl, draft.rects):
					var m0_areas: int = _distinct_candidate_areas(cand_lvl, cand_lvl.cats[pair.x])
					var m1_areas: int = _distinct_candidate_areas(cand_lvl, cand_lvl.cats[pair.y])
					if m0_areas >= 2 and m1_areas >= 2:
						res.level = cand_lvl
						res.elapsed_ms = Time.get_ticks_msec() - t0
						res.relaxed_solutions = 1
						res.special_count = 2
						res.ones_count = _count_ones(draft.rects)
						res.note = "cand_areas=%d,%d" % [m0_areas, m1_areas]
						return res

				draft.kinds[pair.x] = CatData.Kind.NORMAL
				draft.kinds[pair.y] = CatData.Kind.NORMAL
				draft.locked_pos[pair.x] = false
				draft.locked_pos[pair.y] = false
				draft.cat_pos = saved_pos
		else:
			_shuffle_int_array(eligible, rng)
			for idx_val: int in eligible:
				var saved_pos: Array[Vector2i] = _copy_vec2i_array(draft.cat_pos)
				draft.kinds[idx_val] = CatData.Kind.MYSTERY
				draft.locked_pos[idx_val] = true

				var cand_lvl: LevelData = _refine_existing_cats(draft, level_id, 2, rng, 10)
				if cand_lvl != null and _verify_final_level(cand_lvl, draft.rects):
					var m_areas: int = _distinct_candidate_areas(cand_lvl, cand_lvl.cats[idx_val])
					if m_areas >= 2:
						res.level = cand_lvl
						res.elapsed_ms = Time.get_ticks_msec() - t0
						res.relaxed_solutions = 1
						res.special_count = 1
						res.ones_count = _count_ones(draft.rects)
						res.note = "cand_areas=%d" % m_areas
						return res

				draft.kinds[idx_val] = CatData.Kind.NORMAL
				draft.locked_pos[idx_val] = false
				draft.cat_pos = saved_pos

	res.elapsed_ms = Time.get_ticks_msec() - t0
	return res


func _generate_mixed_level(rng: RandomNumberGenerator) -> _GenResult:
	var res: _GenResult = _GenResult.new()
	var t0: int = Time.get_ticks_msec()
	var level_id: String = "kinds_mixed"

	for attempt: int in range(1, MAX_TILING_ATTEMPTS + 1):
		res.attempts = attempt
		var draft: _Draft = _build_mixed_draft(rng)
		if draft == null:
			continue

		var refined: LevelData = _refine_cats_for_uniqueness(draft, level_id, 3, rng)
		if refined == null:
			continue
		if not _verify_final_level(refined, draft.rects):
			continue

		# Verify that EACH of the 3 kinds individually matters when relaxed alone.
		var relax_box: LevelData = _make_relaxed_level(draft, level_id + "_rbox", 3, int(CatData.Kind.BOX))
		var relax_long: LevelData = _make_relaxed_level(draft, level_id + "_rlong", 3, int(CatData.Kind.LONG))
		var relax_win: LevelData = _make_relaxed_level(draft, level_id + "_rwin", 3, int(CatData.Kind.WINDOW))

		var c_box: int = Solver.count_solutions(relax_box, 2)
		var c_long: int = Solver.count_solutions(relax_long, 2)
		var c_win: int = Solver.count_solutions(relax_win, 2)
		if c_box < 2 or c_long < 2 or c_win < 2:
			continue

		res.level = refined
		res.elapsed_ms = Time.get_ticks_msec() - t0
		res.relaxed_solutions = mini(c_box, mini(c_long, c_win))
		res.special_count = _count_special_cats(refined)
		res.ones_count = _count_ones(draft.rects)
		res.note = "kinds=box+long+window relax=(%d,%d,%d)" % [c_box, c_long, c_win]
		return res

	res.elapsed_ms = Time.get_ticks_msec() - t0
	return res


func _build_draft_for_kind(kind_tag: String, rng: RandomNumberGenerator) -> _Draft:
	var draft: _Draft = _Draft.new()
	draft.width = 6
	draft.height = 6

	var allow_transpose: bool = true

	match kind_tag:
		"box":
			var bx: int = rng.randi_range(0, 2)
			var by: int = rng.randi_range(0, 4)
			_add_motif_piece(draft, Rect2i(bx, by, 2, 2), Vector2i(bx, by), CatData.Kind.BOX, 0, false, true)
			_add_motif_piece(draft, Rect2i(bx + 2, by, 2, 2), Vector2i(bx + 3, by + 1), CatData.Kind.NORMAL, 0, false, true)

		"long":
			var lx: int = rng.randi_range(0, 2)
			var ly: int = rng.randi_range(0, 4)
			var off0: int = rng.randi_range(0, 1)
			var off1: int = rng.randi_range(2, 3)
			_add_motif_piece(draft, Rect2i(lx, ly, 4, 1), Vector2i(lx + off0, ly), CatData.Kind.LONG, 0, false, true)
			_add_motif_piece(draft, Rect2i(lx, ly + 1, 4, 1), Vector2i(lx + off1, ly + 1), CatData.Kind.NORMAL, 0, false, true)

		"twin":
			var ax: int = rng.randi_range(0, 4)
			var ay: int = rng.randi_range(0, 4)
			var block_a: Rect2i = Rect2i(ax, ay, 2, 2)
			var b_candidates: Array[Vector2i] = []
			for by: int in range(0, draft.height):
				for bx: int in range(0, draft.width - 1):
					var rb: Rect2i = Rect2i(bx, by, 2, 1)
					if not _rects_overlap(rb, block_a):
						b_candidates.append(Vector2i(bx, by))
			if b_candidates.is_empty():
				return null
			var b_pos: Vector2i = b_candidates[rng.randi_range(0, b_candidates.size() - 1)]
			_add_motif_piece(draft, Rect2i(ax, ay, 2, 1), Vector2i(ax, ay), CatData.Kind.TWIN, 1, false, true)
			_add_motif_piece(draft, Rect2i(ax, ay + 1, 2, 1), Vector2i(ax + 1, ay + 1), CatData.Kind.NORMAL, 0, false, true)
			_add_motif_piece(
				draft,
				Rect2i(b_pos.x, b_pos.y, 2, 1),
				Vector2i(b_pos.x + rng.randi_range(0, 1), b_pos.y),
				CatData.Kind.TWIN,
				1,
				false,
				false
			)

		"kitten":
			var kx: int = rng.randi_range(0, 2)
			var ky: int = rng.randi_range(0, 4)
			_add_motif_piece(draft, Rect2i(kx, ky, 2, 1), Vector2i(kx, ky), CatData.Kind.MOTHER, 1, false, false)
			_add_motif_piece(draft, Rect2i(kx + 2, ky, 1, 2), Vector2i(kx + 2, ky + 1), CatData.Kind.KITTEN, 1, false, true)
			_add_motif_piece(draft, Rect2i(kx + 3, ky, 1, 2), Vector2i(kx + 3, ky), CatData.Kind.NORMAL, 0, false, true)

		"grumpy":
			_add_motif_piece(draft, Rect2i(0, 0, 2, 2), Vector2i(0, 0), CatData.Kind.GRUMPY, 0, false, true)
			_add_motif_piece(draft, Rect2i(0, 2, 2, 1), Vector2i(0, 2), CatData.Kind.NORMAL, 0, false, true)
			_add_motif_piece(draft, Rect2i(2, 0, 1, 2), Vector2i(2, 0), CatData.Kind.NORMAL, 0, false, true)
			_add_motif_piece(draft, Rect2i(3, 0, 1, 2), Vector2i(3, 1), CatData.Kind.NORMAL, 0, false, true)

		"social":
			_add_motif_piece(draft, Rect2i(0, 0, 2, 2), Vector2i(0, 0), CatData.Kind.SOCIAL, 0, false, true)
			_add_motif_piece(draft, Rect2i(0, 2, 2, 1), Vector2i(0, 2), CatData.Kind.NORMAL, 0, false, true)
			_add_motif_piece(draft, Rect2i(2, 0, 2, 1), Vector2i(2, 0), CatData.Kind.NORMAL, 0, false, true)
			_add_motif_piece(draft, Rect2i(2, 1, 2, 1), Vector2i(3, 1), CatData.Kind.NORMAL, 0, false, true)

		"window":
			# Interior cell (2, 1) is distance 1 from top border only -> unique n=2 window rect (2, 0, 1, 2).
			_add_motif_piece(draft, Rect2i(2, 0, 1, 2), Vector2i(2, 1), CatData.Kind.WINDOW, 0, false, true)
			_add_motif_piece(draft, Rect2i(3, 0, 1, 2), Vector2i(3, 0), CatData.Kind.NORMAL, 0, false, true)

		"sleepy":
			if rng.randi_range(0, 1) == 0:
				var sx: int = rng.randi_range(0, 2)
				var sy: int = rng.randi_range(0, 4)
				_add_motif_piece(draft, Rect2i(sx, sy, 2, 2), Vector2i(sx, sy), CatData.Kind.SLEEPY, 0, true, true)
				_add_motif_piece(draft, Rect2i(sx + 2, sy, 2, 2), Vector2i(sx + 3, sy + 1), CatData.Kind.NORMAL, 0, false, true)
			else:
				var sx: int = rng.randi_range(0, 4)
				var sy: int = rng.randi_range(0, 4)
				_add_motif_piece(draft, Rect2i(sx, sy, 2, 1), Vector2i(sx, sy), CatData.Kind.SLEEPY, 0, true, true)
				_add_motif_piece(draft, Rect2i(sx, sy + 1, 2, 1), Vector2i(sx + 1, sy + 1), CatData.Kind.NORMAL, 0, false, true)

		"mirror":
			allow_transpose = false
			var ry: int = rng.randi_range(0, 4)
			if rng.randi_range(0, 1) == 0:
				# Horizontal 2x1 mirror pair with mirrored cells (0, ry) and (5, ry).
				_add_motif_piece(draft, Rect2i(0, ry, 2, 1), Vector2i(0, ry), CatData.Kind.MIRROR, 1, false, true)
				_add_motif_piece(draft, Rect2i(0, ry + 1, 2, 1), Vector2i(1, ry + 1), CatData.Kind.NORMAL, 0, false, true)
				_add_motif_piece(draft, Rect2i(4, ry, 2, 1), Vector2i(5, ry), CatData.Kind.MIRROR, 1, false, true)
			else:
				# Vertical 1x2 mirror pair with mirrored cells (0, ry) and (5, ry).
				_add_motif_piece(draft, Rect2i(0, ry, 1, 2), Vector2i(0, ry), CatData.Kind.MIRROR, 1, false, true)
				_add_motif_piece(draft, Rect2i(1, ry, 1, 2), Vector2i(1, ry + 1), CatData.Kind.NORMAL, 0, false, true)
				_add_motif_piece(draft, Rect2i(5, ry, 1, 2), Vector2i(5, ry), CatData.Kind.MIRROR, 1, false, true)

		_:
			return null

	draft.motif_count = draft.rects.size()
	var flip_x: bool = rng.randi_range(0, 1) == 1
	var flip_y: bool = rng.randi_range(0, 1) == 1
	var do_transpose: bool = allow_transpose and (rng.randi_range(0, 1) == 1)
	_apply_transform(draft, flip_x, flip_y, do_transpose)

	if not _fill_remaining_cells(draft, rng):
		return null
	return draft


func _build_mixed_draft(rng: RandomNumberGenerator) -> _Draft:
	var draft: _Draft = _Draft.new()
	draft.width = 7
	draft.height = 7

	# 3 disjoint motifs on 7x7: BOX (top-left), LONG (bottom-left), WINDOW (middle-right).
	_add_motif_piece(draft, Rect2i(0, 0, 2, 2), Vector2i(0, 0), CatData.Kind.BOX, 0, false, true)
	_add_motif_piece(draft, Rect2i(2, 0, 2, 2), Vector2i(3, 1), CatData.Kind.NORMAL, 0, false, true)

	_add_motif_piece(draft, Rect2i(0, 5, 4, 1), Vector2i(0, 5), CatData.Kind.LONG, 0, false, true)
	_add_motif_piece(draft, Rect2i(0, 6, 4, 1), Vector2i(3, 6), CatData.Kind.NORMAL, 0, false, true)

	# Interior cell (5, 2) on 7x7 is distance 1 from right border only -> unique n=2 window rect.
	_add_motif_piece(draft, Rect2i(5, 2, 2, 1), Vector2i(5, 2), CatData.Kind.WINDOW, 0, false, true)
	_add_motif_piece(draft, Rect2i(5, 3, 2, 1), Vector2i(6, 3), CatData.Kind.NORMAL, 0, false, true)

	draft.motif_count = draft.rects.size()
	var flip_x: bool = rng.randi_range(0, 1) == 1
	var flip_y: bool = rng.randi_range(0, 1) == 1
	var do_transpose: bool = rng.randi_range(0, 1) == 1
	_apply_transform(draft, flip_x, flip_y, do_transpose)

	if not _fill_remaining_cells(draft, rng):
		return null
	return draft


func _add_motif_piece(
	draft: _Draft,
	rect: Rect2i,
	pos: Vector2i,
	kind: CatData.Kind,
	group_id: int,
	is_fixed: bool,
	is_locked: bool
) -> void:
	draft.rects.append(rect)
	draft.cat_pos.append(pos)
	draft.kinds.append(kind)
	draft.groups.append(group_id)
	draft.fixed_flags.append(is_fixed)
	draft.locked_pos.append(is_locked)


func _apply_transform(draft: _Draft, flip_x: bool, flip_y: bool, do_transpose: bool) -> void:
	var w: int = draft.width
	var h: int = draft.height
	var transpose_ok: bool = do_transpose and w == h
	for i: int in range(draft.rects.size()):
		draft.rects[i] = _transform_rect(draft.rects[i], w, h, flip_x, flip_y, transpose_ok)
		draft.cat_pos[i] = _transform_cell(draft.cat_pos[i], w, h, flip_x, flip_y, transpose_ok)


func _transform_rect(
	r: Rect2i,
	w: int,
	h: int,
	flip_x: bool,
	flip_y: bool,
	do_transpose: bool
) -> Rect2i:
	var x: int = r.position.x
	var y: int = r.position.y
	var rw: int = r.size.x
	var rh: int = r.size.y
	if flip_x:
		x = w - x - rw
	if flip_y:
		y = h - y - rh
	if do_transpose:
		var tmp_pos: int = x
		x = y
		y = tmp_pos
		var tmp_sz: int = rw
		rw = rh
		rh = tmp_sz
	return Rect2i(x, y, rw, rh)


func _transform_cell(
	p: Vector2i,
	w: int,
	h: int,
	flip_x: bool,
	flip_y: bool,
	do_transpose: bool
) -> Vector2i:
	var x: int = p.x
	var y: int = p.y
	if flip_x:
		x = w - 1 - x
	if flip_y:
		y = h - 1 - y
	if do_transpose:
		var tmp: int = x
		x = y
		y = tmp
	return Vector2i(x, y)


func _fill_remaining_cells(draft: _Draft, rng: RandomNumberGenerator) -> bool:
	var w: int = draft.width
	var h: int = draft.height
	var occ: PackedByteArray = PackedByteArray()
	occ.resize(w * h)
	occ.fill(0)

	for r: Rect2i in draft.rects:
		for y: int in range(r.position.y, r.position.y + r.size.y):
			for x: int in range(r.position.x, r.position.x + r.size.x):
				var idx: int = y * w + x
				if occ[idx] != 0:
					return false
				occ[idx] = 1

	var ones_count: int = _count_ones(draft.rects)

	while true:
		var start_x: int = -1
		var start_y: int = -1
		for y: int in range(h):
			var row_off: int = y * w
			for x: int in range(w):
				if occ[row_off + x] == 0:
					start_x = x
					start_y = y
					break
			if start_x != -1:
				break
		if start_x == -1:
			break

		var max_w: int = 0
		while start_x + max_w < w and max_w < 6 and occ[start_y * w + start_x + max_w] == 0:
			max_w += 1

		var cands: Array[Rect2i] = []
		var weights: Array[int] = []
		var cur_max_w: int = max_w
		var max_h: int = mini(6, h - start_y)

		for rh: int in range(1, max_h + 1):
			var check_y: int = start_y + rh - 1
			var row_w: int = 0
			while row_w < cur_max_w and occ[check_y * w + start_x + row_w] == 0:
				row_w += 1
			cur_max_w = row_w
			if cur_max_w <= 0:
				break

			for rw: int in range(1, cur_max_w + 1):
				var area: int = rw * rh
				if area == 1 or area > 9:
					continue
				var cand: Rect2i = Rect2i(start_x, start_y, rw, rh)
				var weight: int = _area_weight(area)
				# Discourage leaving an immediately trapped 1x1 cell to the right.
				var rx_after: int = start_x + rw
				if _is_free(occ, w, h, rx_after, start_y):
					var right_blocked: bool = not _is_free(occ, w, h, rx_after + 1, start_y)
					var down_blocked: bool = not _is_free(occ, w, h, rx_after, start_y + 1)
					if right_blocked and down_blocked:
						@warning_ignore("integer_division")
						weight = maxi(1, weight / 6)
				cands.append(cand)
				weights.append(weight)

		var chosen: Rect2i = Rect2i()
		if cands.is_empty():
			chosen = Rect2i(start_x, start_y, 1, 1)
			ones_count += 1
			if ones_count > MAX_ONE_CELL_BLANKETS:
				return false
		else:
			chosen = _weighted_pick(cands, weights, rng)

		for y: int in range(chosen.position.y, chosen.position.y + chosen.size.y):
			var row_off: int = y * w
			for x: int in range(chosen.position.x, chosen.position.x + chosen.size.x):
				occ[row_off + x] = 1

		var pos: Vector2i = _random_cell_in_rect(chosen, rng)
		draft.rects.append(chosen)
		draft.cat_pos.append(pos)
		draft.kinds.append(CatData.Kind.NORMAL)
		draft.groups.append(0)
		draft.fixed_flags.append(false)
		draft.locked_pos.append(false)

	return _count_ones(draft.rects) <= MAX_ONE_CELL_BLANKETS


func _refine_cats_for_uniqueness(
	draft: _Draft,
	level_id: String,
	tier: int,
	rng: RandomNumberGenerator
) -> LevelData:
	for retry: int in range(CAT_RETRIES_PER_TILING):
		if retry > 0:
			for i: int in range(draft.rects.size()):
				if not draft.locked_pos[i]:
					draft.cat_pos[i] = _random_cell_in_rect(draft.rects[i], rng)
		var found: LevelData = _refine_existing_cats(draft, level_id, tier, rng, MAX_GUIDED_STEPS)
		if found != null:
			return found
	return null


func _refine_existing_cats(
	draft: _Draft,
	level_id: String,
	tier: int,
	rng: RandomNumberGenerator,
	max_steps: int
) -> LevelData:
	var stall_steps: int = 0
	for _step: int in range(max_steps):
		var lvl: LevelData = _build_level_from_draft(draft, level_id, tier)
		var sols: Array = Solver.solve_all(lvl, 2)
		if sols.is_empty():
			return null
		if sols.size() == 1:
			var s0: Array[Rect2i] = _as_rect_array(sols[0])
			if _rect_sets_equal(s0, draft.rects):
				return lvl
			return null

		var s_first: Array[Rect2i] = _as_rect_array(sols[0])
		var s_second: Array[Rect2i] = _as_rect_array(sols[1])
		var alt: Array[Rect2i] = s_second if _rect_sets_equal(s_first, draft.rects) else s_first

		var moves: Array[_CatMove] = []
		for i: int in range(draft.rects.size()):
			if draft.locked_pos[i]:
				continue
			var target_r: Rect2i = draft.rects[i]
			var alt_r: Rect2i = _rect_containing(alt, draft.cat_pos[i])
			if alt_r == target_r:
				continue
			var opts: Array[Vector2i] = []
			for y: int in range(target_r.position.y, target_r.position.y + target_r.size.y):
				for x: int in range(target_r.position.x, target_r.position.x + target_r.size.x):
					var p: Vector2i = Vector2i(x, y)
					if alt_r.size.x > 0 and alt_r.has_point(p):
						continue
					if draft.kinds[i] == CatData.Kind.WINDOW and not _is_interior_cell(p, draft.width, draft.height):
						continue
					opts.append(p)
			if not opts.is_empty():
				var mv: _CatMove = _CatMove.new()
				mv.cat_idx = i
				mv.cells = opts
				moves.append(mv)

		if not moves.is_empty():
			stall_steps = 0
			var mv: _CatMove = moves[rng.randi_range(0, moves.size() - 1)]
			var chosen_cell: Vector2i = mv.cells[rng.randi_range(0, mv.cells.size() - 1)]
			draft.cat_pos[mv.cat_idx] = chosen_cell
		else:
			stall_steps += 1
			if stall_steps >= 3:
				return null
			var unlocked: Array[int] = []
			for i: int in range(draft.rects.size()):
				if not draft.locked_pos[i] and draft.rects[i].size.x * draft.rects[i].size.y >= 2:
					unlocked.append(i)
			if unlocked.is_empty():
				return null
			var rand_idx: int = unlocked[rng.randi_range(0, unlocked.size() - 1)]
			draft.cat_pos[rand_idx] = _random_cell_in_rect(draft.rects[rand_idx], rng)

	return null


func _try_promote_second_cat(
	draft: _Draft,
	kind_tag: String,
	level_id: String,
	tier: int,
	rng: RandomNumberGenerator
) -> void:
	if kind_tag == "twin" or kind_tag == "kitten" or kind_tag == "mirror":
		return

	var cands: Array[int] = []
	for i: int in range(draft.motif_count, draft.rects.size()):
		if draft.kinds[i] != CatData.Kind.NORMAL:
			continue
		var r: Rect2i = draft.rects[i]
		var area: int = r.size.x * r.size.y
		match kind_tag:
			"box":
				if r.size.x == r.size.y and area >= 4:
					cands.append(i)
			"long":
				if (r.size.x == 1 or r.size.y == 1) and area >= 3:
					cands.append(i)
			"window":
				if _is_interior_cell(draft.cat_pos[i], draft.width, draft.height) and _touches_border(r, draft.width, draft.height):
					cands.append(i)
			"grumpy":
				if _count_touching(draft.rects, i) <= 2:
					cands.append(i)
			"social":
				if _count_touching(draft.rects, i) >= 3:
					cands.append(i)
			"sleepy":
				if area >= 2:
					cands.append(i)

	if cands.is_empty():
		return

	_shuffle_int_array(cands, rng)
	var new_kind: CatData.Kind = CatData.KIND_NAMES[kind_tag] if CatData.KIND_NAMES.has(kind_tag) else CatData.Kind.NORMAL
	for idx: int in cands:
		draft.kinds[idx] = new_kind
		if kind_tag == "sleepy":
			draft.fixed_flags[idx] = true

		var test_lvl: LevelData = _build_level_from_draft(draft, level_id, tier)
		if _verify_final_level(test_lvl, draft.rects):
			return

		draft.kinds[idx] = CatData.Kind.NORMAL
		draft.fixed_flags[idx] = false


func _make_relaxed_level(
	draft: _Draft,
	level_id: String,
	tier: int,
	only_kind: int
) -> LevelData:
	var relax_all: bool = only_kind < 0
	var relaxed_kinds: Array[CatData.Kind] = []
	var relaxed_groups: Array[int] = []
	var relaxed_fixed: Array[bool] = []

	for i: int in range(draft.rects.size()):
		var k: CatData.Kind = draft.kinds[i]
		var should_relax: bool = relax_all or int(k) == only_kind
		if should_relax:
			relaxed_kinds.append(CatData.Kind.NORMAL)
			relaxed_groups.append(0)
			relaxed_fixed.append(false)
		else:
			relaxed_kinds.append(k)
			relaxed_groups.append(draft.groups[i])
			relaxed_fixed.append(draft.fixed_flags[i])

	return _build_level_raw(
		level_id,
		tier,
		draft.width,
		draft.height,
		draft.rects,
		draft.cat_pos,
		relaxed_kinds,
		relaxed_groups,
		relaxed_fixed
	)


func _build_level_from_draft(draft: _Draft, level_id: String, tier: int) -> LevelData:
	return _build_level_raw(
		level_id,
		tier,
		draft.width,
		draft.height,
		draft.rects,
		draft.cat_pos,
		draft.kinds,
		draft.groups,
		draft.fixed_flags
	)


func _build_level_raw(
	level_id: String,
	tier: int,
	w: int,
	h: int,
	rects: Array[Rect2i],
	cat_pos: Array[Vector2i],
	kinds: Array[CatData.Kind],
	groups: Array[int],
	fixed_flags: Array[bool]
) -> LevelData:
	var rows: Array[String] = []
	var row_str: String = ".".repeat(w)
	for _y: int in range(h):
		rows.append(row_str)

	var cats_arr: Array[Dictionary] = []
	var sol_arr: Array[Dictionary] = []
	var fixed_arr: Array[Dictionary] = []

	for i: int in range(rects.size()):
		var r: Rect2i = rects[i]
		var p: Vector2i = cat_pos[i]
		var area: int = r.size.x * r.size.y
		var pers: String = PERSONALITIES[posmod(p.x * 3 + p.y * 5 + i, PERSONALITIES.size())]
		var cat_dict: Dictionary = {
			"x": p.x,
			"y": p.y,
			"n": area,
			"kind": _kind_to_name(kinds[i]),
			"group": groups[i],
			"personality": pers,
		}
		cats_arr.append(cat_dict)

		var rect_dict: Dictionary = {
			"x": r.position.x,
			"y": r.position.y,
			"w": r.size.x,
			"h": r.size.y,
		}
		sol_arr.append(rect_dict)
		if fixed_flags[i]:
			fixed_arr.append(rect_dict.duplicate())

	var d: Dictionary = {
		"id": level_id,
		"width": w,
		"height": h,
		"tier": tier,
		"rows": rows,
		"cats": cats_arr,
		"solution": sol_arr,
	}
	if not fixed_arr.is_empty():
		d["fixed"] = fixed_arr

	return LevelData.from_dict(d)


func _verify_final_level(level: LevelData, expected_rects: Array[Rect2i]) -> bool:
	if level == null:
		return false
	if not level.validate().is_empty():
		return false
	if Solver.count_solutions(level, 2) != 1:
		return false
	var solved: Array[Rect2i] = Solver.solve(level)
	if not _rect_sets_equal(solved, expected_rects):
		return false
	return true


func _write_level_json(path: String, level: LevelData) -> bool:
	var dict: Dictionary = level.to_dict()
	var json_text: String = JSON.stringify(dict, "\t", false) + "\n"
	var round_trip: LevelData = LevelData.from_json_string(json_text)
	if round_trip == null or not round_trip.validate().is_empty():
		push_error("make_kind_levels: serialized JSON failed round-trip validation for %s" % path)
		return false

	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		push_error(
			"make_kind_levels: failed to open '%s' for write (err=%d)"
			% [path, FileAccess.get_open_error()]
		)
		return false
	file.store_string(json_text)
	file.flush()
	file.close()
	return true


func _distinct_candidate_areas(level: LevelData, cat: CatData) -> int:
	var cands: Array[Rect2i] = Solver.candidates(level, cat)
	var areas: Dictionary[int, bool] = {}
	for r: Rect2i in cands:
		areas[r.size.x * r.size.y] = true
	return areas.size()


func _count_special_cats(level: LevelData) -> int:
	var count: int = 0
	for cat: CatData in level.cats:
		if cat != null and cat.kind != CatData.Kind.NORMAL:
			count += 1
	return count


func _count_ones(rects: Array[Rect2i]) -> int:
	var count: int = 0
	for r: Rect2i in rects:
		if r.size.x * r.size.y == 1:
			count += 1
	return count


func _count_touching(rects: Array[Rect2i], idx: int) -> int:
	var target: Rect2i = rects[idx]
	var count: int = 0
	for j: int in range(rects.size()):
		if j != idx and _rects_touch_edge(target, rects[j]):
			count += 1
	return count


func _area_weight(area: int) -> int:
	match area:
		2:
			return 24
		3:
			return 28
		4:
			return 30
		5:
			return 12
		6:
			return 22
		8:
			return 8
		9:
			return 6
	return 4


func _weighted_pick(cands: Array[Rect2i], weights: Array[int], rng: RandomNumberGenerator) -> Rect2i:
	var total: int = 0
	for w_val: int in weights:
		total += w_val
	var roll: int = rng.randi_range(1, maxi(1, total))
	var acc: int = 0
	for i: int in range(cands.size()):
		acc += weights[i]
		if roll <= acc:
			return cands[i]
	return cands[cands.size() - 1]


func _is_free(occ: PackedByteArray, w: int, h: int, x: int, y: int) -> bool:
	if x < 0 or y < 0 or x >= w or y >= h:
		return false
	return occ[y * w + x] == 0


func _is_interior_cell(p: Vector2i, w: int, h: int) -> bool:
	return p.x >= 1 and p.y >= 1 and p.x <= w - 2 and p.y <= h - 2


func _touches_border(r: Rect2i, w: int, h: int) -> bool:
	return (
		r.position.x == 0
		or r.position.y == 0
		or r.position.x + r.size.x == w
		or r.position.y + r.size.y == h
	)


func _random_cell_in_rect(r: Rect2i, rng: RandomNumberGenerator) -> Vector2i:
	var rx: int = rng.randi_range(r.position.x, r.position.x + r.size.x - 1)
	var ry: int = rng.randi_range(r.position.y, r.position.y + r.size.y - 1)
	return Vector2i(rx, ry)


func _rect_containing(rects: Array[Rect2i], p: Vector2i) -> Rect2i:
	for r: Rect2i in rects:
		if r.has_point(p):
			return r
	return Rect2i()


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
	var shares_v: bool = (ax2 == bx1 or bx2 == ax1) and (ay1 < by2 and by1 < ay2)
	var shares_h: bool = (ay2 == by1 or by2 == ay1) and (ax1 < bx2 and bx1 < ax2)
	return shares_v or shares_h


func _as_rect_array(raw: Variant) -> Array[Rect2i]:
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


func _copy_vec2i_array(src: Array[Vector2i]) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for p: Vector2i in src:
		out.append(p)
	return out


func _shuffle_int_array(arr: Array[int], rng: RandomNumberGenerator) -> void:
	for i: int in range(arr.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var tmp: int = arr[i]
		arr[i] = arr[j]
		arr[j] = tmp


func _shuffle_vec2i_array(arr: Array[Vector2i], rng: RandomNumberGenerator) -> void:
	for i: int in range(arr.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var tmp: Vector2i = arr[i]
		arr[i] = arr[j]
		arr[j] = tmp


func _kind_to_name(kind: CatData.Kind) -> String:
	match kind:
		CatData.Kind.NORMAL:
			return "normal"
		CatData.Kind.MYSTERY:
			return "mystery"
		CatData.Kind.BOX:
			return "box"
		CatData.Kind.LONG:
			return "long"
		CatData.Kind.TWIN:
			return "twin"
		CatData.Kind.KITTEN:
			return "kitten"
		CatData.Kind.MOTHER:
			return "mother"
		CatData.Kind.GRUMPY:
			return "grumpy"
		CatData.Kind.SOCIAL:
			return "social"
		CatData.Kind.WINDOW:
			return "window"
		CatData.Kind.SLEEPY:
			return "sleepy"
		CatData.Kind.MIRROR:
			return "mirror"
	return "normal"
