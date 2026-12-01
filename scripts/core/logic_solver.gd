class_name LogicSolver
extends RefCounted

## Human-style logical solver (Day 7). Works on the candidate rects of every cat
## (Solver.candidates) and only ever makes deductions a player could make:
## it never guesses, except for LOOKAHEAD ("one step ahead": assume one rect,
## propagate, drop it on a contradiction) when that is allowed.
##
## The cheapest technique that makes progress is applied once, then the search
## restarts from the cheapest one. Application order (cheapest first):
## SINGLE_CANDIDATE, SINGLE_OWNER, OVERLAP, PAIR_RULE, NEIGHBOUR_RULE, DEAD_CELL,
## LOOKAHEAD. The kind rules come before DEAD_CELL because reading a cat's own
## rule is easier for a player than dead-end reasoning; the enum values (used by
## max_tech and the difficulty weights) stay as in the contract.
##
## Deterministic: cats by index, cells row-major, no hashing, no randomness.
## All bookkeeping is on flat packed arrays with a trail for lookahead undo, so
## the hot loops allocate nothing.

enum Tech { SINGLE_CANDIDATE, SINGLE_OWNER, OVERLAP, DEAD_CELL, PAIR_RULE, NEIGHBOUR_RULE, LOOKAHEAD }

## Safety cap on lookahead trials per solve (keeps pathological boards bounded).
const MAX_LOOKAHEAD_TRIALS: int = 6000

const _OWNER_NONE: int = -1     # playable, not covered yet
const _OWNER_BLOCKED: int = -2  # obstacle / void


class _State:
	extends RefCounted

	var level: LevelData = null
	var w: int = 0
	var h: int = 0
	var cats: Array[CatData] = []
	var cat_count: int = 0
	var uncovered: int = 0
	var placed_count: int = 0
	var contradiction: bool = false

	# Candidates (flat, CSR cell lists use grid indices y * w + x)
	var cand_rect: Array[Rect2i] = []
	var cand_cat: PackedInt32Array = PackedInt32Array()
	var cand_area: PackedInt32Array = PackedInt32Array()
	var cand_cell_start: PackedInt32Array = PackedInt32Array()
	var cand_cell_end: PackedInt32Array = PackedInt32Array()
	var cand_cell_flat: PackedInt32Array = PackedInt32Array()
	var cand_alive: PackedByteArray = PackedByteArray()

	var cat_cand_start: PackedInt32Array = PackedInt32Array()
	var cat_cand_end: PackedInt32Array = PackedInt32Array()
	var cat_alive: PackedInt32Array = PackedInt32Array()
	var cat_placed: PackedInt32Array = PackedInt32Array()

	var cell_cand_start: PackedInt32Array = PackedInt32Array()
	var cell_cand_end: PackedInt32Array = PackedInt32Array()
	var cell_cand_flat: PackedInt32Array = PackedInt32Array()
	var cell_alive: PackedInt32Array = PackedInt32Array()
	var cell_owner: PackedInt32Array = PackedInt32Array()

	# Trail (lookahead undo)
	var kill_trail: PackedInt32Array = PackedInt32Array()
	var kill_top: int = 0
	var place_trail: PackedInt32Array = PackedInt32Array()
	var place_top: int = 0

	# Kind data
	var has_pairs: bool = false
	var has_kind_rules: bool = false
	var cat_partner: PackedInt32Array = PackedInt32Array()
	var pair_cats: PackedInt32Array = PackedInt32Array()
	var grumpy_cats: PackedInt32Array = PackedInt32Array()
	var social_cats: PackedInt32Array = PackedInt32Array()
	var mystery_cats: PackedInt32Array = PackedInt32Array()
	var mystery_area: int = 0

	# Scratch (stamp based, preallocated)
	var stamp: int = 0
	var cell_mark: PackedInt32Array = PackedInt32Array()
	var cell_dec_mark: PackedInt32Array = PackedInt32Array()
	var cell_dec: PackedInt32Array = PackedInt32Array()
	var cand_mark: PackedInt32Array = PackedInt32Array()
	var cat_mark: PackedInt32Array = PackedInt32Array()
	var cat_dec: PackedInt32Array = PackedInt32Array()
	var scratch: PackedInt32Array = PackedInt32Array()
	var owners: PackedInt32Array = PackedInt32Array()
	var perim: PackedInt32Array = PackedInt32Array()
	var last_perim: int = 0

	var dead_cursor: int = 0
	var recording: bool = true
	var trials: int = 0
	var result: LogicResult = null


static func solve(level: LevelData, allow_lookahead: bool = true) -> LogicResult:
	var empty: Array[Rect2i] = []
	return solve_from(level, empty, allow_lookahead)


## Same as solve(), except the given rects (assumed correct) are placed first
## without recording deduction steps.
static func solve_from(
	level: LevelData,
	placed: Array[Rect2i],
	allow_lookahead: bool = true
) -> LogicResult:
	var t0: int = Time.get_ticks_usec()
	var result: LogicResult = LogicResult.new()
	var s: _State = _build(level, result)
	if s != null and not s.contradiction:
		if not placed.is_empty():
			_apply_placed(s, placed)
		if not s.contradiction:
			_propagate(s, allow_lookahead)
			result.solved = (
				not s.contradiction
				and s.placed_count == s.cat_count
				and s.uncovered == 0
				and _final_ok(s)
			)
	result.ms = int((Time.get_ticks_usec() - t0) / 1000.0)
	return result


# ---------------------------------------------------------------------------
# Setup
# ---------------------------------------------------------------------------

static func _build(level: LevelData, result: LogicResult) -> _State:
	if level == null or level.width <= 0 or level.height <= 0 or level.cats.is_empty():
		return null
	if level.cells.size() != level.width * level.height:
		return null
	var s: _State = _State.new()
	s.level = level
	s.result = result
	s.w = level.width
	s.h = level.height
	s.cats = level.cats
	s.cat_count = level.cats.size()
	var w: int = s.w
	var cell_count: int = s.w * s.h

	s.cell_owner.resize(cell_count)
	for i: int in range(cell_count):
		if level.cells[i] == LevelData.CELL_EMPTY:
			s.cell_owner[i] = _OWNER_NONE
			s.uncovered += 1
		else:
			s.cell_owner[i] = _OWNER_BLOCKED

	var n: int = s.cat_count
	s.cat_cand_start.resize(n)
	s.cat_cand_end.resize(n)
	s.cat_alive.resize(n)
	s.cat_placed.resize(n)
	s.cat_placed.fill(-1)
	s.cell_alive.resize(cell_count)
	s.cell_alive.fill(0)

	var known_area: int = 0
	for k: int in range(n):
		var cat: CatData = level.cats[k]
		if cat == null or not level.is_playable(cat.pos):
			return null
		s.cat_cand_start[k] = s.cand_rect.size()
		var rects: Array[Rect2i] = Solver.candidates(level, cat)
		for r: Rect2i in rects:
			s.cand_rect.append(r)
			s.cand_cat.append(k)
			s.cand_area.append(r.size.x * r.size.y)
			s.cand_cell_start.append(s.cand_cell_flat.size())
			for yy: int in range(r.position.y, r.position.y + r.size.y):
				for xx: int in range(r.position.x, r.position.x + r.size.x):
					var idx: int = yy * w + xx
					s.cand_cell_flat.append(idx)
					s.cell_alive[idx] += 1
			s.cand_cell_end.append(s.cand_cell_flat.size())
		s.cat_cand_end[k] = s.cand_rect.size()
		s.cat_alive[k] = rects.size()
		if rects.is_empty():
			s.contradiction = true

		match cat.kind:
			CatData.Kind.MYSTERY:
				s.mystery_cats.append(k)
			CatData.Kind.SLEEPY:
				if not rects.is_empty():
					known_area += rects[0].size.x * rects[0].size.y
			_:
				known_area += cat.number
				if cat.kind == CatData.Kind.GRUMPY:
					s.grumpy_cats.append(k)
				elif cat.kind == CatData.Kind.SOCIAL:
					s.social_cats.append(k)

	var cand_count: int = s.cand_rect.size()
	s.cand_alive.resize(cand_count)
	s.cand_alive.fill(1)

	# Cell -> candidate CSR
	s.cell_cand_start.resize(cell_count)
	s.cell_cand_end.resize(cell_count)
	var cursor: PackedInt32Array = PackedInt32Array()
	cursor.resize(cell_count)
	var offset: int = 0
	for i: int in range(cell_count):
		s.cell_cand_start[i] = offset
		cursor[i] = offset
		offset += s.cell_alive[i]
		s.cell_cand_end[i] = offset
	s.cell_cand_flat.resize(offset)
	for c: int in range(cand_count):
		for j: int in range(s.cand_cell_start[c], s.cand_cell_end[c]):
			var idx: int = s.cand_cell_flat[j]
			s.cell_cand_flat[cursor[idx]] = c
			cursor[idx] += 1

	for i: int in range(cell_count):
		if s.cell_owner[i] == _OWNER_NONE and s.cell_alive[i] == 0:
			s.contradiction = true

	# Partners
	s.cat_partner.resize(n)
	s.cat_partner.fill(-1)
	for k: int in range(n):
		var cat: CatData = level.cats[k]
		if cat.kind == CatData.Kind.TWIN or cat.kind == CatData.Kind.MIRROR \
				or cat.kind == CatData.Kind.KITTEN or cat.kind == CatData.Kind.MOTHER:
			var other: CatData = KindRules.partner(level, cat)
			var p: int = level.cats.find(other) if other != null else -1
			if p == -1 or p == k:
				if cat.kind != CatData.Kind.MOTHER:
					s.contradiction = true
				continue
			s.cat_partner[k] = p
			s.pair_cats.append(k)
	s.has_pairs = not s.pair_cats.is_empty()
	s.mystery_area = s.uncovered - known_area
	s.has_kind_rules = not (s.grumpy_cats.is_empty() and s.social_cats.is_empty() and s.mystery_cats.is_empty())
	if s.mystery_cats.is_empty() and s.mystery_area != 0:
		s.contradiction = true

	# Trail and scratch
	s.kill_trail.resize(cand_count)
	s.place_trail.resize(n)
	s.cell_mark.resize(cell_count)
	s.cell_mark.fill(0)
	s.cell_dec_mark.resize(cell_count)
	s.cell_dec_mark.fill(0)
	s.cell_dec.resize(cell_count)
	s.cand_mark.resize(cand_count)
	s.cand_mark.fill(0)
	s.cat_mark.resize(n)
	s.cat_mark.fill(0)
	s.cat_dec.resize(n)
	s.scratch.resize(maxi(cand_count, 1))
	s.owners.resize(n)
	s.perim.resize(2 * (s.w + s.h) + 8)

	# Fixed (SLEEPY) blankets are given, not deduced: placed first, no step.
	if not s.contradiction:
		for k: int in range(n):
			if level.cats[k].kind == CatData.Kind.SLEEPY and s.cat_alive[k] == 1:
				_place(s, s.cat_cand_start[k])
				if s.contradiction:
					break
	return s


## Pre-places already-known correct rects (from solve_from) without recording
## steps. Already-placed matching rects (such as fixed SLEEPY blankets or
## duplicates) are skipped cleanly; invalid or conflicting rects set contradiction.
static func _apply_placed(s: _State, placed: Array[Rect2i]) -> void:
	for r: Rect2i in placed:
		if r.size.x <= 0 or r.size.y <= 0:
			s.contradiction = true
			return
		var owner_k: int = -1
		for k: int in range(s.cat_count):
			if r.has_point(s.cats[k].pos):
				if owner_k != -1:
					s.contradiction = true
					return
				owner_k = k
		if owner_k == -1:
			s.contradiction = true
			return
		if s.cat_placed[owner_k] != -1:
			if s.cand_rect[s.cat_placed[owner_k]] == r:
				continue
			s.contradiction = true
			return
		var cid: int = -1
		for c: int in range(s.cat_cand_start[owner_k], s.cat_cand_end[owner_k]):
			if s.cand_rect[c] == r:
				cid = c
				break
		if cid == -1 or s.cand_alive[cid] == 0:
			s.contradiction = true
			return
		var p: int = s.cat_partner[owner_k]
		if p != -1 and s.cat_placed[p] != -1:
			var rp: Rect2i = s.cand_rect[s.cat_placed[p]]
			if not KindRules.pair_ok(s.level, s.cats[owner_k], r, s.cats[p], rp) \
					or not KindRules.pair_ok(s.level, s.cats[p], rp, s.cats[owner_k], r):
				s.contradiction = true
				return
		_place(s, cid)
		if s.contradiction:
			return


# ---------------------------------------------------------------------------
# Core state changes
# ---------------------------------------------------------------------------

static func _kill(s: _State, c: int) -> void:
	if s.cand_alive[c] == 0:
		return
	s.cand_alive[c] = 0
	var k: int = s.cand_cat[c]
	s.cat_alive[k] -= 1
	if s.cat_alive[k] == 0:
		s.contradiction = true
	for j: int in range(s.cand_cell_start[c], s.cand_cell_end[c]):
		var idx: int = s.cand_cell_flat[j]
		s.cell_alive[idx] -= 1
		if s.cell_alive[idx] == 0 and s.cell_owner[idx] == _OWNER_NONE:
			s.contradiction = true
	s.kill_trail[s.kill_top] = c
	s.kill_top += 1


static func _place(s: _State, c: int) -> void:
	var k: int = s.cand_cat[c]
	s.cat_placed[k] = c
	s.placed_count += 1
	s.place_trail[s.place_top] = k
	s.place_top += 1
	var cs: int = s.cand_cell_start[c]
	var ce: int = s.cand_cell_end[c]
	for j: int in range(cs, ce):
		var idx: int = s.cand_cell_flat[j]
		if s.cell_owner[idx] != _OWNER_NONE:
			s.contradiction = true
		s.cell_owner[idx] = k
		s.uncovered -= 1
	for o: int in range(s.cat_cand_start[k], s.cat_cand_end[k]):
		if o != c and s.cand_alive[o] != 0:
			_kill(s, o)
	for j: int in range(cs, ce):
		var idx: int = s.cand_cell_flat[j]
		for q: int in range(s.cell_cand_start[idx], s.cell_cand_end[idx]):
			var o: int = s.cell_cand_flat[q]
			if o != c and s.cand_alive[o] != 0:
				_kill(s, o)
	if s.recording:
		s.result.placements.append(s.cand_rect[c])


static func _undo(s: _State, kill_top: int, place_top: int) -> void:
	while s.place_top > place_top:
		s.place_top -= 1
		var k: int = s.place_trail[s.place_top]
		var c: int = s.cat_placed[k]
		for j: int in range(s.cand_cell_start[c], s.cand_cell_end[c]):
			s.cell_owner[s.cand_cell_flat[j]] = _OWNER_NONE
			s.uncovered += 1
		s.cat_placed[k] = -1
		s.placed_count -= 1
	while s.kill_top > kill_top:
		s.kill_top -= 1
		var c: int = s.kill_trail[s.kill_top]
		s.cand_alive[c] = 1
		s.cat_alive[s.cand_cat[c]] += 1
		for j: int in range(s.cand_cell_start[c], s.cand_cell_end[c]):
			s.cell_alive[s.cand_cell_flat[j]] += 1
	s.contradiction = false


static func _record(s: _State, tech: int, rect: Rect2i, k: int) -> void:
	if not s.recording:
		return
	s.result.steps.append({"tech": tech, "rect": rect, "cat": s.cats[k].pos})
	s.result.tech_counts[tech] += 1
	if tech > s.result.max_tech:
		s.result.max_tech = tech


static func _kill_scratch(s: _State, count: int) -> void:
	for i: int in range(count):
		_kill(s, s.scratch[i])


static func _propagate(s: _State, allow_lookahead: bool) -> void:
	while not s.contradiction and s.placed_count < s.cat_count:
		if _t_single_candidate(s):
			continue
		if _t_single_owner(s):
			continue
		if _t_overlap(s):
			continue
		if s.has_pairs and _t_pair(s):
			continue
		if s.has_kind_rules and _t_neighbour(s):
			continue
		if _t_dead_cell(s):
			continue
		if allow_lookahead and _t_lookahead(s):
			continue
		break


# ---------------------------------------------------------------------------
# Techniques
# ---------------------------------------------------------------------------

## A cat with exactly one candidate left: place it.
static func _t_single_candidate(s: _State) -> bool:
	var progress: bool = false
	for k: int in range(s.cat_count):
		if s.cat_placed[k] != -1 or s.cat_alive[k] != 1:
			continue
		var cid: int = -1
		for c: int in range(s.cat_cand_start[k], s.cat_cand_end[k]):
			if s.cand_alive[c] != 0:
				cid = c
				break
		if cid == -1:
			s.contradiction = true
			return true
		_place(s, cid)
		_record(s, Tech.SINGLE_CANDIDATE, s.cand_rect[cid], k)
		progress = true
		if s.contradiction:
			return true
	return progress


## An uncovered cell that only one cat can still reach: that cat must take it.
static func _t_single_owner(s: _State) -> bool:
	var w: int = s.w
	var cell_count: int = s.w * s.h
	var flat: PackedInt32Array = s.cell_cand_flat
	var cand_cat: PackedInt32Array = s.cand_cat
	for i: int in range(cell_count):
		if s.cell_owner[i] != _OWNER_NONE:
			continue
		var owner: int = -1
		var unique: bool = true
		for q: int in range(s.cell_cand_start[i], s.cell_cand_end[i]):
			var c: int = flat[q]
			if s.cand_alive[c] == 0:
				continue
			var kk: int = cand_cat[c]
			if owner == -1:
				owner = kk
			elif kk != owner:
				unique = false
				break
		if not unique or owner == -1:
			continue
		if s.cell_alive[i] >= s.cat_alive[owner]:
			continue
		@warning_ignore("integer_division")
		var p: Vector2i = Vector2i(i % w, i / w)
		var count: int = 0
		for c: int in range(s.cat_cand_start[owner], s.cat_cand_end[owner]):
			if s.cand_alive[c] != 0 and not s.cand_rect[c].has_point(p):
				s.scratch[count] = c
				count += 1
		_kill_scratch(s, count)
		_record(s, Tech.SINGLE_OWNER, Rect2i(p, Vector2i.ONE), owner)
		return true
	return false


## Cells shared by every candidate of a cat belong to it: other cats lose them.
static func _t_overlap(s: _State) -> bool:
	var w: int = s.w
	var flat: PackedInt32Array = s.cell_cand_flat
	var cand_cat: PackedInt32Array = s.cand_cat
	for k: int in range(s.cat_count):
		if s.cat_placed[k] != -1 or s.cat_alive[k] < 2:
			continue
		var inter: Rect2i = Rect2i()
		var first: bool = true
		for c: int in range(s.cat_cand_start[k], s.cat_cand_end[k]):
			if s.cand_alive[c] == 0:
				continue
			if first:
				inter = s.cand_rect[c]
				first = false
			else:
				inter = inter.intersection(s.cand_rect[c])
		if inter.size.x * inter.size.y <= 1:
			continue
		var count: int = 0
		s.stamp += 1
		var st: int = s.stamp
		for yy: int in range(inter.position.y, inter.position.y + inter.size.y):
			for xx: int in range(inter.position.x, inter.position.x + inter.size.x):
				var idx: int = yy * w + xx
				for q: int in range(s.cell_cand_start[idx], s.cell_cand_end[idx]):
					var o: int = flat[q]
					if s.cand_alive[o] != 0 and cand_cat[o] != k and s.cand_mark[o] != st:
						s.cand_mark[o] = st
						s.scratch[count] = o
						count += 1
		if count > 0:
			_kill_scratch(s, count)
			_record(s, Tech.OVERLAP, inter, k)
			return true
	return false


## Drop a candidate whose placement would leave an uncovered cell (or another
## cat) without any option. Batch = all such candidates of one cat; the scan
## resumes round-robin after the last productive cat.
static func _t_dead_cell(s: _State) -> bool:
	var n: int = s.cat_count
	for off: int in range(n):
		var k: int = (s.dead_cursor + off) % n
		if s.cat_placed[k] != -1 or s.cat_alive[k] < 2:
			continue
		var count: int = 0
		for c: int in range(s.cat_cand_start[k], s.cat_cand_end[k]):
			if s.cand_alive[c] != 0 and _creates_dead(s, c):
				s.scratch[count] = c
				count += 1
		if count > 0:
			var first_rect: Rect2i = s.cand_rect[s.scratch[0]]
			_kill_scratch(s, count)
			_record(s, Tech.DEAD_CELL, first_rect, k)
			s.dead_cursor = (k + 1) % n
			return true
	return false


static func _creates_dead(s: _State, c: int) -> bool:
	s.stamp += 1
	var st: int = s.stamp
	var k: int = s.cand_cat[c]
	var cand_flat: PackedInt32Array = s.cand_cell_flat
	var cell_flat: PackedInt32Array = s.cell_cand_flat
	var cand_cat: PackedInt32Array = s.cand_cat
	var cs: int = s.cand_cell_start[c]
	var ce: int = s.cand_cell_end[c]
	for j: int in range(cs, ce):
		s.cell_mark[cand_flat[j]] = st
	for o: int in range(s.cat_cand_start[k], s.cat_cand_end[k]):
		if o == c or s.cand_alive[o] == 0:
			continue
		if _dc_apply(s, o, k, st):
			return true
	for j: int in range(cs, ce):
		var idx: int = cand_flat[j]
		for q: int in range(s.cell_cand_start[idx], s.cell_cand_end[idx]):
			var o: int = cell_flat[q]
			if s.cand_alive[o] == 0 or cand_cat[o] == k or s.cand_mark[o] == st:
				continue
			if _dc_apply(s, o, k, st):
				return true
	return false


## Account for candidate o being removed by the hypothetical placement; true when
## an uncovered cell outside the placed rect, or another cat, runs out of options.
static func _dc_apply(s: _State, o: int, k: int, st: int) -> bool:
	s.cand_mark[o] = st
	var cand_flat: PackedInt32Array = s.cand_cell_flat
	for j: int in range(s.cand_cell_start[o], s.cand_cell_end[o]):
		var y: int = cand_flat[j]
		if s.cell_mark[y] == st or s.cell_owner[y] != _OWNER_NONE:
			continue
		if s.cell_dec_mark[y] != st:
			s.cell_dec_mark[y] = st
			s.cell_dec[y] = 0
		s.cell_dec[y] += 1
		if s.cell_dec[y] >= s.cell_alive[y]:
			return true
	var kk: int = s.cand_cat[o]
	if kk != k:
		if s.cat_mark[kk] != st:
			s.cat_mark[kk] = st
			s.cat_dec[kk] = 0
		s.cat_dec[kk] += 1
		if s.cat_dec[kk] >= s.cat_alive[kk]:
			return true
	return false


## TWIN / MIRROR / KITTEN-MOTHER: drop rects no partner rect is compatible with.
static func _t_pair(s: _State) -> bool:
	var level: LevelData = s.level
	for pi: int in range(s.pair_cats.size()):
		var k: int = s.pair_cats[pi]
		if s.cat_placed[k] != -1:
			continue
		var p: int = s.cat_partner[k]
		var cat_k: CatData = s.cats[k]
		var cat_p: CatData = s.cats[p]
		var ps: int = s.cat_cand_start[p]
		var pe: int = s.cat_cand_end[p]
		var count: int = 0
		for a: int in range(s.cat_cand_start[k], s.cat_cand_end[k]):
			if s.cand_alive[a] == 0:
				continue
			var ra: Rect2i = s.cand_rect[a]
			var ok: bool = false
			for b: int in range(ps, pe):
				if s.cand_alive[b] == 0:
					continue
				var rb: Rect2i = s.cand_rect[b]
				if ra.intersects(rb):
					continue
				if not KindRules.pair_ok(level, cat_k, ra, cat_p, rb):
					continue
				if not KindRules.pair_ok(level, cat_p, rb, cat_k, ra):
					continue
				ok = true
				break
			if not ok:
				s.scratch[count] = a
				count += 1
		if count > 0:
			var first_rect: Rect2i = s.cand_rect[s.scratch[0]]
			_kill_scratch(s, count)
			_record(s, Tech.PAIR_RULE, first_rect, k)
			return true
	return false


## MYSTERY area sharing, GRUMPY (<= 2 neighbours), SOCIAL (>= 3 neighbours).
## (WINDOW is already part of the candidates via KindRules.unary_ok.)
static func _t_neighbour(s: _State) -> bool:
	if not s.mystery_cats.is_empty() and _t_mystery_area(s):
		return true
	for gi: int in range(s.grumpy_cats.size()):
		if _t_grumpy(s, s.grumpy_cats[gi]):
			return true
	for si: int in range(s.social_cats.size()):
		if _t_social(s, s.social_cats[si]):
			return true
	return false


static func _t_mystery_area(s: _State) -> bool:
	var m_count: int = s.mystery_cats.size()
	for mi: int in range(m_count):
		var m: int = s.mystery_cats[mi]
		if s.cat_placed[m] != -1:
			continue
		var others_min: int = 0
		var others_max: int = 0
		for mj: int in range(m_count):
			if mj == mi:
				continue
			var lo_hi: Vector2i = _alive_area_range(s, s.mystery_cats[mj])
			others_min += lo_hi.x
			others_max += lo_hi.y
		var lo: int = s.mystery_area - others_max
		var hi: int = s.mystery_area - others_min
		var count: int = 0
		for c: int in range(s.cat_cand_start[m], s.cat_cand_end[m]):
			if s.cand_alive[c] == 0:
				continue
			var a: int = s.cand_area[c]
			if a < lo or a > hi:
				s.scratch[count] = c
				count += 1
		if count > 0:
			var first_rect: Rect2i = s.cand_rect[s.scratch[0]]
			_kill_scratch(s, count)
			_record(s, Tech.NEIGHBOUR_RULE, first_rect, m)
			return true
	return false


static func _alive_area_range(s: _State, k: int) -> Vector2i:
	var lo: int = 1 << 30
	var hi: int = 0
	for c: int in range(s.cat_cand_start[k], s.cat_cand_end[k]):
		if s.cand_alive[c] == 0:
			continue
		var a: int = s.cand_area[c]
		lo = mini(lo, a)
		hi = maxi(hi, a)
	if hi == 0:
		lo = 0
	return Vector2i(lo, hi)


static func _t_grumpy(s: _State, k: int) -> bool:
	var count: int = 0
	if s.cat_placed[k] == -1:
		for c: int in range(s.cat_cand_start[k], s.cat_cand_end[k]):
			if s.cand_alive[c] != 0 and _known_owners(s, s.cand_rect[c], k) > 2:
				s.scratch[count] = c
				count += 1
		if count > 0:
			var first_rect: Rect2i = s.cand_rect[s.scratch[0]]
			_kill_scratch(s, count)
			_record(s, Tech.NEIGHBOUR_RULE, first_rect, k)
			return true
		return false

	# Placed grumpy with two known neighbours: nobody else may touch it.
	var r: Rect2i = s.cand_rect[s.cat_placed[k]]
	var known: int = _known_owners(s, r, k)
	if known > 2:
		s.contradiction = true
		return true
	if known < 2:
		return false
	var st: int = s.stamp   # cat_mark[o] == st marks the known owners
	var pn: int = _perimeter(s, r)
	for i: int in range(pn):
		var idx: int = s.perim[i]
		if s.cell_owner[idx] != _OWNER_NONE:
			continue
		for q: int in range(s.cell_cand_start[idx], s.cell_cand_end[idx]):
			var o: int = s.cell_cand_flat[q]
			if s.cand_alive[o] == 0 or s.cat_mark[s.cand_cat[o]] == st or s.cand_mark[o] == st:
				continue
			s.cand_mark[o] = st
			s.scratch[count] = o
			count += 1
	if count > 0:
		var first_rect: Rect2i = s.cand_rect[s.scratch[0]]
		_kill_scratch(s, count)
		_record(s, Tech.NEIGHBOUR_RULE, first_rect, k)
		return true
	return false


static func _t_social(s: _State, k: int) -> bool:
	var count: int = 0
	if s.cat_placed[k] == -1:
		for c: int in range(s.cat_cand_start[k], s.cat_cand_end[k]):
			if s.cand_alive[c] != 0 and mini(_possible_owners(s, s.cand_rect[c], k), s.last_perim) < 3:
				s.scratch[count] = c
				count += 1
		if count > 0:
			var first_rect: Rect2i = s.cand_rect[s.scratch[0]]
			_kill_scratch(s, count)
			_record(s, Tech.NEIGHBOUR_RULE, first_rect, k)
			return true
		return false

	# Placed social with exactly three possible neighbours: all three must touch it.
	var r: Rect2i = s.cand_rect[s.cat_placed[k]]
	var possible: int = _possible_owners(s, r, k)
	if mini(possible, s.last_perim) < 3:
		s.contradiction = true
		return true
	if possible > 3:
		return false
	for oi: int in range(possible):
		var j: int = s.owners[oi]
		if s.cat_placed[j] != -1:
			continue
		for c: int in range(s.cat_cand_start[j], s.cat_cand_end[j]):
			if s.cand_alive[c] != 0 and not _touch_edge(s.cand_rect[c], r):
				s.scratch[count] = c
				count += 1
	if count > 0:
		var first_rect: Rect2i = s.cand_rect[s.scratch[0]]
		_kill_scratch(s, count)
		_record(s, Tech.NEIGHBOUR_RULE, first_rect, k)
		return true
	return false


## Playable cells edge-adjacent to r (outside r) into s.perim; returns the count.
static func _perimeter(s: _State, r: Rect2i) -> int:
	var n: int = 0
	var x1: int = r.position.x
	var y1: int = r.position.y
	var x2: int = x1 + r.size.x
	var y2: int = y1 + r.size.y
	var w: int = s.w
	for x: int in range(x1, x2):
		if y1 > 0 and s.cell_owner[(y1 - 1) * w + x] != _OWNER_BLOCKED:
			s.perim[n] = (y1 - 1) * w + x
			n += 1
		if y2 < s.h and s.cell_owner[y2 * w + x] != _OWNER_BLOCKED:
			s.perim[n] = y2 * w + x
			n += 1
	for y: int in range(y1, y2):
		if x1 > 0 and s.cell_owner[y * w + x1 - 1] != _OWNER_BLOCKED:
			s.perim[n] = y * w + x1 - 1
			n += 1
		if x2 < w and s.cell_owner[y * w + x2] != _OWNER_BLOCKED:
			s.perim[n] = y * w + x2
			n += 1
	return n


## Distinct cats certain to touch r if cat k takes r (covered neighbours, or
## uncovered neighbour cells only one other cat can reach). Fills s.owners and
## marks them with cat_mark == s.stamp.
static func _known_owners(s: _State, r: Rect2i, k: int) -> int:
	s.stamp += 1
	var st: int = s.stamp
	var pn: int = _perimeter(s, r)
	var count: int = 0
	for i: int in range(pn):
		var idx: int = s.perim[i]
		var o: int = s.cell_owner[idx]
		if o == _OWNER_NONE:
			var multi: bool = false
			for q: int in range(s.cell_cand_start[idx], s.cell_cand_end[idx]):
				var c: int = s.cell_cand_flat[q]
				if s.cand_alive[c] == 0:
					continue
				var kk: int = s.cand_cat[c]
				if kk == k or s.cand_rect[c].intersects(r):
					continue
				if o == _OWNER_NONE:
					o = kk
				elif kk != o:
					multi = true
					break
			if multi or o == _OWNER_NONE:
				continue
		if o == k:
			continue
		if s.cat_mark[o] != st:
			s.cat_mark[o] = st
			s.owners[count] = o
			count += 1
	return count


## Distinct cats that could touch r if cat k takes r (fills s.owners). The
## neighbour count is at most min(result, s.last_perim).
static func _possible_owners(s: _State, r: Rect2i, k: int) -> int:
	s.stamp += 1
	var st: int = s.stamp
	var pn: int = _perimeter(s, r)
	var count: int = 0
	for i: int in range(pn):
		var idx: int = s.perim[i]
		var o: int = s.cell_owner[idx]
		if o != _OWNER_NONE:
			if o != k and s.cat_mark[o] != st:
				s.cat_mark[o] = st
				s.owners[count] = o
				count += 1
			continue
		for q: int in range(s.cell_cand_start[idx], s.cell_cand_end[idx]):
			var c: int = s.cell_cand_flat[q]
			if s.cand_alive[c] == 0:
				continue
			var kk: int = s.cand_cat[c]
			if kk == k or s.cat_mark[kk] == st or s.cand_rect[c].intersects(r):
				continue
			s.cat_mark[kk] = st
			s.owners[count] = kk
			count += 1
	s.last_perim = pn
	return count


## One step ahead: assume a rect, propagate without lookahead, drop it on a
## contradiction. Cats with the fewest options are tried first (then by index).
static func _t_lookahead(s: _State) -> bool:
	var order: PackedInt32Array = PackedInt32Array()
	for k: int in range(s.cat_count):
		if s.cat_placed[k] == -1 and s.cat_alive[k] >= 2:
			order.append(k)
	# stable insertion sort by alive count
	for i: int in range(1, order.size()):
		var v: int = order[i]
		var j: int = i - 1
		while j >= 0 and s.cat_alive[order[j]] > s.cat_alive[v]:
			order[j + 1] = order[j]
			j -= 1
		order[j + 1] = v
	for oi: int in range(order.size()):
		var k: int = order[oi]
		for c: int in range(s.cat_cand_start[k], s.cat_cand_end[k]):
			if s.cand_alive[c] == 0:
				continue
			if s.trials >= MAX_LOOKAHEAD_TRIALS:
				return false
			s.trials += 1
			if _trial_fails(s, c):
				_kill(s, c)
				s.result.lookahead_count += 1
				_record(s, Tech.LOOKAHEAD, s.cand_rect[c], k)
				return true
	return false


static func _trial_fails(s: _State, c: int) -> bool:
	var kt: int = s.kill_top
	var pt: int = s.place_top
	var dc: int = s.dead_cursor
	var rec: bool = s.recording
	s.recording = false
	_place(s, c)
	if not s.contradiction:
		_propagate(s, false)
	var failed: bool = s.contradiction
	if not failed and s.placed_count == s.cat_count:
		failed = s.uncovered != 0 or not _final_ok(s)
	_undo(s, kt, pt)
	s.dead_cursor = dc
	s.recording = rec
	return failed


# ---------------------------------------------------------------------------
# Final validation
# ---------------------------------------------------------------------------

static func _final_ok(s: _State) -> bool:
	if s.placed_count != s.cat_count or s.uncovered != 0:
		return false
	for pi: int in range(s.pair_cats.size()):
		var k: int = s.pair_cats[pi]
		var p: int = s.cat_partner[k]
		if not KindRules.pair_ok(s.level, s.cats[k], s.cand_rect[s.cat_placed[k]],
				s.cats[p], s.cand_rect[s.cat_placed[p]]):
			return false
	for gi: int in range(s.grumpy_cats.size()):
		if not _neighbour_count_ok(s, s.grumpy_cats[gi]):
			return false
	for si: int in range(s.social_cats.size()):
		if not _neighbour_count_ok(s, s.social_cats[si]):
			return false
	return true


static func _neighbour_count_ok(s: _State, k: int) -> bool:
	var r: Rect2i = s.cand_rect[s.cat_placed[k]]
	var touching: int = 0
	for j: int in range(s.cat_count):
		if j != k and _touch_edge(r, s.cand_rect[s.cat_placed[j]]):
			touching += 1
	return KindRules.neighbours_ok(s.cats[k], touching, true)


static func _touch_edge(a: Rect2i, b: Rect2i) -> bool:
	var ax2: int = a.position.x + a.size.x
	var ay2: int = a.position.y + a.size.y
	var bx2: int = b.position.x + b.size.x
	var by2: int = b.position.y + b.size.y
	if (ax2 == b.position.x or bx2 == a.position.x) and a.position.y < by2 and b.position.y < ay2:
		return true
	return (ay2 == b.position.y or by2 == a.position.y) and a.position.x < bx2 and b.position.x < ax2
