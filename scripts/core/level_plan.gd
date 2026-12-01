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

const VERSION := 1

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
const MAX_SPECIAL_KINDS: int = 3
const GRUMPY_SOCIAL_FROM: int = 900
const NEW_KIND_WINDOW: int = 100 # levels after an intro where the newest kind is favoured
const DOUBLE_COUNT_FROM: int = 400
const DOUBLE_COUNT_KINDS: Array[String] = ["mystery", "box", "long", "window"]

const DEFAULT_MIN_AREA: int = 1
const DEFAULT_MAX_AREA: int = 9


## FNV-1a 32-bit over the UTF-8 bytes of "sleepycats|VERSION|n|attempt".
static func seed_for(n: int, attempt: int) -> int:
	return fnv1a_32("sleepycats|%d|%d|%d" % [VERSION, n, attempt])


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
		if n >= level:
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


static func params(n: int, attempt: int = 0) -> GenParams:
	var p: GenParams = GenParams.new()
	var size: Vector2i = board_size(n)
	p.seed = seed_for(n, attempt)
	p.width = size.x
	p.height = size.y
	p.tier = target_tier(n)
	p.id = "lvl_%d" % n
	p.obstacles = obstacles(n)
	p.kinds = kinds(n)
	p.min_area = DEFAULT_MIN_AREA
	p.max_area = DEFAULT_MAX_AREA
	return p


## Index of a kind's intro level, 0 when unknown (handy for tests and later days).
static func intro_level(kind: String) -> int:
	for intro: Array in KIND_INTROS:
		if intro[1] == kind:
			return intro[0]
	return 0


static func _mix(tag: String, n: int) -> int:
	return fnv1a_32("sleepycats|%d|%s|%d" % [VERSION, tag, n])
