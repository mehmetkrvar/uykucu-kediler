class_name LevelPlan
extends RefCounted

## Day 7: maps a level number to generator parameters, identically on every device.
## Everything here is integer math over the level number plus an own FNV-1a hash
## (never String.hash(), never global random, never time), so the same number gives the
## same GenParams everywhere. Bump VERSION only when the mapping changes on purpose
## (cached levels live under user://levels/v<VERSION>/).
##
## Extension points for later days (rhythm, Big Bed, room finale, shaped boards):
## board_size / target_tier / obstacles / kinds are separate small functions; params()
## only assembles them.

const VERSION := 3   # Day 27: v1.0 kinds only (cache folder + board-in-progress check)
## Seeds keep the Day 13 formula: levels whose plan did not change (1-450) stay the very same boards.
const SEED_VERSION := 2

const FNV_OFFSET_BASIS: int = 2166136261
const FNV_PRIME: int = 16777619
const MASK_32: int = 0xFFFFFFFF

const ROOM_LENGTH: int = 50

## Board sizes ordered by area (x = columns, y = rows, portrait so x <= y). Every
## neighbour pair differs by at most +1 column and +2 rows.
const SIZE_LADDER: Array[Vector2i] = [
	Vector2i(3, 3), # 0
	Vector2i(4, 4), # 1
	Vector2i(5, 5), # 2
	Vector2i(6, 6), # 3
	Vector2i(6, 7), # 4
	Vector2i(7, 7), # 5
	Vector2i(7, 8), # 6
	Vector2i(8, 8), # 7
	Vector2i(8, 9), # 8
	Vector2i(9, 9), # 9
	Vector2i(9, 10), # 10
	Vector2i(10, 10), # 11
	Vector2i(10, 11), # 12
	Vector2i(10, 12), # 13
	Vector2i(10, 13), # 14
	Vector2i(11, 14), # 15
	Vector2i(12, 15), # 16
	Vector2i(12, 16), # 17
]

## Tutorial levels 1-5 (handmade, sizes match the handmade files).
const TUTORIAL_SIZES: Array[int] = [0, 1, 1, 2, 2]

## Design doc 6.1: [first level, last level, lowest ladder index, highest ladder index].
const SIZE_RANGES: Array[Array] = [
	[6, 20, 2, 2], # 5x5
	[21, 50, 3, 3], # 6x6
	[51, 100, 4, 5], # 6x7, 7x7
	[101, 180, 6, 7], # 7x8, 8x8
	[181, 300, 8, 9], # 8x9, 9x9
	[301, 450, 10, 11], # 9x10, 10x10
	[451, 700, 12, 13], # 10x11, 10x12
	[701, 1000, 13, 15], # 10x12 ... 11x14
]
## 1001+: 10x12 ... 12x16 pool, a slow triangle wave (one ladder step at most per level).
const POOL_FIRST_LEVEL: int = 1001
const MAX_LADDER_T8: int = 14   # 10x13
const MAX_LADDER_T9: int = 15   # 11x14
const POOL_LO: int = 13
const POOL_HI: int = 17
const POOL_PERIOD: int = 100
const POOL_PHASE: int = 25 # level 1001 starts at the middle of the wave (11x14, continuing level 1000)

## Design doc 7.4 base curve: [level, tier]; piecewise linear, rounded; flat after the last point.
const TIER_CURVE: Array[Vector2i] = [
	Vector2i(1, 1),
	Vector2i(20, 1),
	Vector2i(50, 2),
	Vector2i(100, 3),
	Vector2i(300, 6),
	Vector2i(700, 8),
	Vector2i(2000, 9),
]
const MAX_PLAN_TIER: int = 9 # T10 only for finals / Master room (later days)

const OBSTACLE_START: int = 56
const OBSTACLE_INTRO_COUNT: int = 2
const OBSTACLE_CELLS_PER: int = 14
const OBSTACLE_CAP: int = 6

## Design doc 5.x: [intro level, kind]. Every kind is introduced alone.
const KIND_INTROS: Array[Array] = [
	[106, "mystery"],
	[206, "box"],
	[306, "long"],
	[456, "twin"],
	[556, "kitten"],
	[656, "grumpy"],
	[756, "social"],
	[856, "window"],
	[956, "sleepy"],
	[1056, "mirror"],
]
const KIND_ALONE_AFTER_INTRO: int = 2 # intro + the next two levels: only the new kind
## Day 27 (design 23): a version only uses the kinds of its shipped rooms. v1.0 ships rooms 1-9 (levels
## 1-450): normal, obstacle, mystery, box and long. Twin, kitten, ... arrive with the rooms of later updates,
## so Bonus Nights (451+) keep the v1.0 kinds. Tests may set this to false to check the full table.
static var limit_kinds_to_release: bool = true
const MAX_SPECIAL_KINDS: int = 3
const GRUMPY_SOCIAL_FROM: int = 900
const NEW_KIND_WINDOW: int = 100 # levels after an intro where the newest kind is favoured
const DOUBLE_COUNT_FROM: int = 400
const DOUBLE_COUNT_KINDS: Array[String] = ["mystery", "box", "long", "window"]

const DEFAULT_MIN_AREA: int = 1
const DEFAULT_MAX_AREA: int = 9


## FNV-1a 32-bit over the UTF-8 bytes of "sleepycats|VERSION|n|attempt" (+ "|h<help>" when help != 0).
static func seed_for(n: int, attempt: int, help: int = 0) -> int:
	if help != 0:
		return fnv1a_32("sleepycats|%d|%d|%d|h%d" % [SEED_VERSION, n, attempt, help])
	return fnv1a_32("sleepycats|%d|%d|%d" % [SEED_VERSION, n, attempt])


static func fnv1a_32(text: String) -> int:
	var h: int = FNV_OFFSET_BASIS
	var bytes: PackedByteArray = text.to_utf8_buffer()
	for b: int in bytes:
		h = h ^ b
		h = (h * FNV_PRIME) & MASK_32
	return h


## Design 6.1 sizes, capped by the 7.1 tier table (resolved conflict): normal levels up to T8 use at most
## 10x13, T9 at most 11x14; 12x15/12x16 are T10 boards kept for finals (Day 13).
static func board_size(n: int) -> Vector2i:
	var raw: Vector2i = _board_size_raw(n)
	var cap: int = MAX_LADDER_T8 if target_tier(n) <= 8 else MAX_LADDER_T9
	var idx: int = SIZE_LADDER.find(raw)
	if idx > cap:
		return SIZE_LADDER[cap]
	return raw


static func _board_size_raw(n: int) -> Vector2i:
	var level: int = maxi(1, n)
	if level <= TUTORIAL_SIZES.size():
		return SIZE_LADDER[TUTORIAL_SIZES[level - 1]]
	if level >= POOL_FIRST_LEVEL:
		var p: int = (level - POOL_FIRST_LEVEL + POOL_PHASE) % POOL_PERIOD
		var half: int = POOL_PERIOD / 2
		var a: int = absi(p - half) # 0..half
		var steps: int = POOL_HI - POOL_LO
		# round(steps * a / half) with integers
		var off: int = (2 * steps * a + half) / (2 * half)
		return SIZE_LADDER[POOL_LO + off]
	for range_def: Array in SIZE_RANGES:
		var first: int = range_def[0]
		var last: int = range_def[1]
		if level < first or level > last:
			continue
		var lo: int = range_def[2]
		var hi: int = range_def[3]
		var k: int = hi - lo + 1
		if k <= 1 or last <= first:
			return SIZE_LADDER[lo]
		# t = (progress through the range + position inside the room) / 2, in [0, 1];
		# rooms start a little smaller and end a little bigger (design 6.1).
		var span: int = last - first
		var room_pos: int = (level - 1) % ROOM_LENGTH
		var room_span: int = ROOM_LENGTH - 1
		var num: int = (level - first) * room_span + room_pos * span
		var den: int = 2 * span * room_span
		var off2: int = mini(k - 1, (k * num) / den)
		return SIZE_LADDER[lo + off2]
	return SIZE_LADDER[POOL_LO]


static func target_tier(n: int) -> int:
	var level: int = maxi(1, n)
	var first: Vector2i = TIER_CURVE[0]
	if level <= first.x:
		return first.y
	for i: int in range(1, TIER_CURVE.size()):
		var a: Vector2i = TIER_CURVE[i - 1]
		var b: Vector2i = TIER_CURVE[i]
		if level <= b.x:
			# round(a.y + (b.y - a.y) * (level - a.x) / (b.x - a.x)) with integers (half up)
			var span: int = b.x - a.x
			var num: int = a.y * span + (b.y - a.y) * (level - a.x)
			var tier: int = (2 * num + span) / (2 * span)
			return clampi(tier, 1, MAX_PLAN_TIER)
	return clampi(TIER_CURVE[TIER_CURVE.size() - 1].y, 1, MAX_PLAN_TIER)


static func obstacles(n: int) -> int:
	if n < OBSTACLE_START:
		return 0
	if n == OBSTACLE_START:
		return OBSTACLE_INTRO_COUNT
	var size: Vector2i = board_size(n)
	var base: int = (size.x * size.y + OBSTACLE_CELLS_PER / 2) / OBSTACLE_CELLS_PER
	var wiggle: int = (_mix("obstacles", n) % 3) - 1 # -1, 0, +1
	var count: int = base + wiggle
	if n <= OBSTACLE_START + KIND_ALONE_AFTER_INTRO:
		count = mini(count, OBSTACLE_INTRO_COUNT + 1) # the two levels after the intro stay gentle
	return clampi(count, 1, OBSTACLE_CAP)


static func kinds(n: int) -> Dictionary:
	var out: Dictionary = {}
	var unlocked: Array[String] = []
	var newest: String = ""
	var newest_intro: int = 0
	for intro: Array in KIND_INTROS:
		var level: int = intro[0]
		var kind: String = intro[1]
		if n >= level and is_kind_released(kind):
			unlocked.append(kind)
			newest = kind
			newest_intro = level
	if unlocked.is_empty():
		return out

	# Intro level and the next two: exactly one of the new kind (one cat / one pair), nothing else.
	if n - newest_intro <= KIND_ALONE_AFTER_INTRO:
		out[newest] = 1
		return out

	var h: int = _mix("kinds", n)
	if h % 100 < 50: # about half the levels have only normal cats
		return out

	var r_count: int = (h >> 8) % 100
	var wanted: int = 1
	if r_count >= 90:
		wanted = 3
	elif r_count >= 60:
		wanted = 2
	wanted = mini(wanted, mini(MAX_SPECIAL_KINDS, unlocked.size()))

	var picks: Array[String] = []
	if n - newest_intro < NEW_KIND_WINDOW and (h >> 16) % 100 < 40:
		picks.append(newest)
	var start: int = _mix("kind_pick", n) % unlocked.size()
	var stride: int = 7 if unlocked.size() % 7 != 0 else 3 # coprime with the list size: visits every kind
	var step: int = 0
	while picks.size() < wanted and step < unlocked.size():
		var cand: String = unlocked[(start + step * stride) % unlocked.size()]
		step += 1
		if picks.has(cand):
			continue
		if n < GRUMPY_SOCIAL_FROM and ((cand == "grumpy" and picks.has("social")) \
				or (cand == "social" and picks.has("grumpy"))):
			continue
		picks.append(cand)

	for kind: String in picks:
		var count: int = 1
		if picks.size() == 1 and n >= DOUBLE_COUNT_FROM and DOUBLE_COUNT_KINDS.has(kind) \
				and _mix("kind_count", n) % 100 < 25:
			count = 2
		out[kind] = count
	return out


static func params(n: int, attempt: int = 0, help: int = 0) -> GenParams:
	var p: GenParams = GenParams.new()
	var size: Vector2i = board_size_for(n)
	p.seed = seed_for(n, attempt, help)
	p.width = size.x
	p.height = size.y
	p.tier = clampi((target_tier_q(n, help) + 2) / 4, 1, 10)
	p.id = "lvl_%d" % n
	var shape: String = shape_for(n)
	if not shape.is_empty():
		p.mask_rows = ShapeLibrary.mask(shape, size.x, size.y)
	p.obstacles = obstacles(n)
	if not shape.is_empty():
		p.obstacles = mini(p.obstacles, 3)   # the silhouette already shapes the board
	p.kinds = kinds(n)
	if level_tag(n) == "finale":
		p.kinds = _finale_kinds(n)
	p.min_area = DEFAULT_MIN_AREA
	p.max_area = DEFAULT_MAX_AREA
	return p


# --- Day 13: rhythm (design 7.5, 6.2, 6.3, 7.6) -------------------------------------------------------

const RHYTHM_Q: Array[int] = [0, 0, 2, 2, -4, 0, 4, 2, 6, 2]   # quarter tiers by position 1..10 in the cycle
const INTRO_Q: int = -6
const AFTER_INTRO_Q: int = -2
const FINALE_Q: int = 4
const HELP_MIN_Q: int = -4
const HELP_MAX_Q: int = 3
const SHAPED_REGULAR_FROM: int = 501
const SHAPED_REGULAR_EVERY: int = 6


## "", "intro", "breath", "peak", "big_bed", "finale". Tutorial levels 1-5 have no tag.
static func level_tag(n: int) -> String:
	if n <= TUTORIAL_SIZES.size():
		return ""
	if n % ROOM_LENGTH == 0:
		return "finale"
	if n % 10 == 0:
		return "big_bed"
	if _intro_distance(n) >= 0:
		return "intro"
	var pos: int = (n - 1) % 10 + 1
	if pos == 5:
		return "breath"
	if pos == 9:
		return "peak"
	return ""


static func tier_offset_quarters(n: int) -> int:
	if n <= TUTORIAL_SIZES.size():
		return 0
	var tag: String = level_tag(n)
	if tag == "finale":
		return FINALE_Q
	if tag == "intro":
		return INTRO_Q if _intro_distance(n) == 0 else AFTER_INTRO_Q
	return RHYTHM_Q[(n - 1) % 10]


## Target difficulty in quarter tiers (4 = T1 ... 40 = T10). Only finals may go above T9.
static func target_tier_q(n: int, help: int = 0) -> int:
	var q: int = 4 * target_tier(n) + tier_offset_quarters(n) + clampi(help, HELP_MIN_Q, HELP_MAX_Q)
	var top: int = 40 if level_tag(n) == "finale" else 4 * MAX_PLAN_TIER
	return clampi(q, 4, top)


## Board for level n: the smooth base size, adjusted by the rhythm. Breath levels are one ladder step
## smaller, Big Beds two rows taller, finals two steps above the room's biggest base board.
static func board_size_for(n: int) -> Vector2i:
	var base: Vector2i = board_size(n)
	match level_tag(n):
		"breath":
			var bi: int = SIZE_LADDER.find(base)
			return SIZE_LADDER[maxi(bi - 1, 1)] if bi >= 0 else base
		"big_bed":
			return Vector2i(base.x, base.y + 2)
		"finale":
			var biggest: int = 0
			var first: int = n - ROOM_LENGTH + 1
			for k: int in range(maxi(first, 1), n + 1):
				biggest = maxi(biggest, SIZE_LADDER.find(board_size(k)))
			if shape_for(n).is_empty():
				return SIZE_LADDER[mini(biggest + 2, SIZE_LADDER.size() - 1)]
			# A silhouette leaves ~60% of the rectangle playable: pick the board whose playable part is
			# about 1.1x the room's biggest regular board, so the final still feels like the biggest.
			var want: Vector2i = SIZE_LADDER[biggest]
			return _shaped_size(int(ceil(float(want.x * want.y) * FINALE_AREA_FACTOR)))
	if not shape_for(n).is_empty():
		return _shaped_size(base.x * base.y)   # regular shaped levels keep their usual playable area
	return base


const SHAPE_FILL_ESTIMATE: float = 0.62
const FINALE_AREA_FACTOR: float = 1.1


static func _shaped_size(playable_wanted: int) -> Vector2i:
	for s: Vector2i in SIZE_LADDER:
		if float(s.x * s.y) * SHAPE_FILL_ESTIMATE >= float(playable_wanted):
			return s
	return SIZE_LADDER[SIZE_LADDER.size() - 1]


## Silhouette name for level n, or "". Finals are shaped from room 2 on (memory fix: before level 501 only
## finals); from 501 about one regular level in six is shaped too (Marrakesh room introduces it).
static func shape_for(n: int) -> String:
	if n <= TUTORIAL_SIZES.size():
		return ""
	var room: int = Rooms.room_index(n)
	var tag: String = level_tag(n)
	var shaped: bool = false
	if tag == "finale":
		shaped = n > ROOM_LENGTH
	elif n >= SHAPED_REGULAR_FROM and tag != "breath" and tag != "intro" and tag != "big_bed":
		shaped = _mix("shape_pick", n) % SHAPED_REGULAR_EVERY == 0
	if not shaped:
		return ""
	var list: Array[String] = ShapeLibrary.room_shapes(room)
	return list[_mix("shape_name", n) % list.size()]


## Finals: the room's kinds but at most two, never a brand-new combination (design 6.3: "a tier harder").
static func _finale_kinds(n: int) -> Dictionary:
	var out: Dictionary = kinds(n - 1)
	while out.size() > 2:
		out.erase(out.keys()[out.size() - 1])
	return out


## True when the kind's intro level is inside the shipped rooms (always true with limit_kinds_to_release off).
static func is_kind_released(kind: String) -> bool:
	if not limit_kinds_to_release:
		return true
	var intro: int = intro_level(kind)
	return intro > 0 and intro <= Rooms.released_levels()


## 0 for a kind intro level (and the obstacle intro), 1-2 for the two after it, -1 otherwise.
static func _intro_distance(n: int) -> int:
	var intros: Array[int] = [OBSTACLE_START]
	for intro: Array in KIND_INTROS:
		if is_kind_released(str(intro[1])):
			intros.append(int(intro[0]))
	for first: int in intros:
		var d: int = n - first
		if d >= 0 and d <= KIND_ALONE_AFTER_INTRO:
			return d
	return -1


## Day 14: what an intro level introduces: "obstacle" (56), a kind name ("mystery" at 106, ...) or "".
static func intro_key(n: int) -> String:
	if n == OBSTACLE_START:
		return "obstacle"
	for intro: Array in KIND_INTROS:
		if int(intro[0]) == n and is_kind_released(str(intro[1])):
			return str(intro[1])
	return ""


## Index of a kind's intro level, 0 when unknown (handy for tests and later days).
static func intro_level(kind: String) -> int:
	for intro: Array in KIND_INTROS:
		if intro[1] == kind:
			return intro[0]
	return 0


static func _mix(tag: String, n: int) -> int:
	return fnv1a_32("sleepycats|%d|%s|%d" % [SEED_VERSION, tag, n])
