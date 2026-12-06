class_name PajamaParty
extends RefCounted

## Day 22 (design 12.3): weekly Pajama Party event — 7 themed puzzle recipes per Monday week.
## Every stage awards 20 fish and unlocks a pajama piece; finishing all 7 awards +120 fish,
## 1 Golden Shard (CatAlbum) and a collectible weekly blanket pattern. Same 7 boards for everyone
## in a given week, deterministically generated and cached under user://levels/pajama/.

const CatAlbumScript = preload("res://scripts/core/cat_album.gd")

const SAVE_KEY: String = "pajama_party"
const STAGE_COUNT: int = 7
const STAGE_FISH: int = 20
const GRAND_FISH: int = 120
const GRAND_SHARDS: int = 1
const MAX_ATTEMPTS: int = 16

static var cache_dir: String = "user://levels/pajama/"

## Day 24 fix: stages only use what the player has already met in the journey (obstacles from level 56,
## mystery 106, box 206, long 306). Bit set of allowed features; FULL_MASK = the stage as designed.
## A reduced mask gets its own seed, level id and cache file, so a board in progress never meets a
## different board after the player meets a new kind mid-week.
const FEATURE_OBSTACLES: int = 1
const FEATURE_MYSTERY: int = 2
const FEATURE_BOX: int = 4
const FEATURE_LONG: int = 8
const FULL_MASK: int = 15
const _KIND_BITS: Dictionary = {"mystery": FEATURE_MYSTERY, "box": FEATURE_BOX, "long": FEATURE_LONG}

const _STAGE_SPECS: Array[Dictionary] = [
	{"name_key": "PAJAMA_STAGE_1", "w": 6, "h": 6, "tier": 2, "obstacles": 1, "kinds": {}, "shape": ""},
	{"name_key": "PAJAMA_STAGE_2", "w": 6, "h": 7, "tier": 3, "obstacles": 0, "kinds": {"box": 1}, "shape": ""},
	{"name_key": "PAJAMA_STAGE_3", "w": 7, "h": 7, "tier": 3, "obstacles": 0, "kinds": {"long": 1}, "shape": ""},
	{"name_key": "PAJAMA_STAGE_4", "w": 7, "h": 7, "tier": 4, "obstacles": 1, "kinds": {"mystery": 1}, "shape": ""},
	{"name_key": "PAJAMA_STAGE_5", "w": 7, "h": 8, "tier": 4, "obstacles": 0, "kinds": {"box": 1, "long": 1}, "shape": ""},
	{"name_key": "PAJAMA_STAGE_6", "w": 8, "h": 8, "tier": 5, "obstacles": 0, "kinds": {}, "shape": "star"},
	{"name_key": "PAJAMA_STAGE_7", "w": 8, "h": 8, "tier": 5, "obstacles": 0, "kinds": {"mystery": 1}, "shape": "moon"},
]

const _WEEK_PATTERNS: Array[String] = [
	"pajama_stars",
	"pajama_stripes",
	"pajama_clouds",
	"pajama_moons",
]


static func current_week(today: String = "") -> String:
	var date: String = today if not today.is_empty() else DailyPuzzle.today()
	return DailyPuzzle.week_monday(date)


## Allowed features for a player whose current_level is `player_level` (< 0: everything).
static func feature_mask(player_level: int) -> int:
	if player_level < 0:
		return FULL_MASK
	var mask: int = 0
	if player_level >= LevelPlan.OBSTACLE_START:
		mask |= FEATURE_OBSTACLES
	for kind: String in _KIND_BITS.keys():
		var intro: int = LevelPlan.intro_level(kind)
		if intro > 0 and player_level >= intro:
			mask |= int(_KIND_BITS[kind])
	return mask


## Mask for the player behind PLAY now (GameState.current_level).
static func current_feature_mask() -> int:
	var gs: Node = null
	var loop: MainLoop = Engine.get_main_loop()
	if loop is SceneTree and (loop as SceneTree).root != null:
		gs = (loop as SceneTree).root.get_node_or_null(^"GameState")
	return feature_mask(int(gs.get("current_level")) if gs != null else -1)


## stage_spec with obstacles and kinds the mask does not allow removed.
static func stage_spec_for(stage: int, mask: int) -> Dictionary:
	var spec: Dictionary = stage_spec(stage)
	if (mask & FEATURE_OBSTACLES) == 0:
		spec["obstacles"] = 0
	var kinds: Dictionary = {}
	for k: Variant in (spec["kinds"] as Dictionary).keys():
		var bit: int = int(_KIND_BITS.get(str(k), 0))
		if bit == 0 or (mask & bit) != 0:
			kinds[k] = (spec["kinds"] as Dictionary)[k]
	spec["kinds"] = kinds
	return spec


static func stage_spec(stage: int) -> Dictionary:
	var idx: int = clampi(stage, 0, STAGE_COUNT - 1)
	var src: Dictionary = _STAGE_SPECS[idx]
	return {
		"name_key": str(src["name_key"]),
		"w": int(src["w"]),
		"h": int(src["h"]),
		"tier": int(src["tier"]),
		"obstacles": int(src["obstacles"]),
		"kinds": (src["kinds"] as Dictionary).duplicate(),
		"shape": str(src["shape"]),
	}


static func stage_name_key(stage: int) -> String:
	return str(stage_spec(stage)["name_key"])


static func level_id(week: String, stage: int, mask: int = FULL_MASK) -> String:
	var base: String = "pajama_%s_%d" % [week, clampi(stage, 0, STAGE_COUNT - 1)]
	return base if mask == FULL_MASK else "%s_f%d" % [base, mask]


static func pattern_for_week(week: String) -> String:
	var h: int = LevelPlan.fnv1a_32("pajama_pattern|" + week)
	return _WEEK_PATTERNS[posmod(h, _WEEK_PATTERNS.size())]


static func params(week: String, stage: int, attempt: int = 0, mask: int = FULL_MASK) -> GenParams:
	var spec: Dictionary = stage_spec_for(stage, mask)
	var p: GenParams = GenParams.new()
	var seed_key: String = "pajama:%s:%d:%d" % [week, stage, attempt]
	if mask != FULL_MASK:
		seed_key += ":f%d" % mask
	p.seed = LevelPlan.fnv1a_32(seed_key)
	p.width = int(spec["w"])
	p.height = int(spec["h"])
	p.tier = int(spec["tier"])
	p.id = level_id(week, stage, mask)
	p.obstacles = int(spec["obstacles"])
	p.kinds = (spec["kinds"] as Dictionary).duplicate()
	p.min_area = LevelPlan.DEFAULT_MIN_AREA
	p.max_area = LevelPlan.DEFAULT_MAX_AREA
	var shape_name: String = str(spec["shape"])
	if not shape_name.is_empty():
		p.mask_rows = ShapeLibrary.mask(shape_name, p.width, p.height)
	return p


## Deterministically generates the weekly Pajama Party board for (week, stage).
static func build(week: String, stage: int, mask: int = FULL_MASK) -> LevelData:
	var idx: int = clampi(stage, 0, STAGE_COUNT - 1)
	var spec: Dictionary = stage_spec(idx)
	var target_score: float = Difficulty.score_for_tier_q(4 * int(spec["tier"]))
	var best: LevelData = null
	var best_dist: float = INF
	var spare: LevelData = null
	var spare_dist: float = INF

	for attempt: int in range(MAX_ATTEMPTS):
		var p: GenParams = params(week, idx, attempt, mask)
		if attempt >= MAX_ATTEMPTS - 4:
			p.require_kind_relevance = false
			p.max_attempts = 400
		if attempt >= MAX_ATTEMPTS - 2:
			p.obstacles = 0
			p.kinds = {}
		var lvl: LevelData = LevelGenerator.generate(p)
		if lvl == null:
			continue
		var m: Dictionary = Difficulty.measure(lvl)
		if not bool(m.get("solvable", false)):
			continue
		lvl.id = level_id(week, idx, mask)
		lvl.tier = clampi(int(m.get("tier", 1)), 1, 10)
		lvl.tag = "pajama"
		var score: float = float(m.get("score", 0.0))
		var dist: float = absf(score - target_score) / maxf(target_score, 1.0)
		var clean: bool = (not bool(m.get("lookahead", false))) and BoringFilter.reasons(lvl).is_empty()
		if clean:
			if dist < best_dist:
				best = lvl
				best_dist = dist
			if best_dist <= 0.12:
				break
		elif dist < spare_dist:
			spare = lvl
			spare_dist = dist
	return best if best != null else spare


static func cache_path(week: String, stage: int, mask: int = FULL_MASK) -> String:
	var suffix: String = "" if mask == FULL_MASK else "_f%d" % mask
	return cache_dir.path_join("%s_%d%s.json" % [week, clampi(stage, 0, STAGE_COUNT - 1), suffix])


## The week's stage for the current player (features they have met; mask < 0 = current_feature_mask()).
static func load_level(week: String, stage: int, mask: int = -1) -> LevelData:
	var w: String = week if not week.is_empty() else current_week()
	var idx: int = clampi(stage, 0, STAGE_COUNT - 1)
	var m: int = mask if mask >= 0 else current_feature_mask()
	LevelRepository._build_mutex.lock()
	var cached: LevelData = _load_cached(w, idx, m)
	if cached != null:
		LevelRepository._build_mutex.unlock()
		return cached
	var built: LevelData = build(w, idx, m)
	if built != null:
		_write_cache(w, idx, built, m)
	LevelRepository._build_mutex.unlock()
	return built


# --- Persistent state -------------------------------------------------------------------------------

static func state(week: String = "") -> Dictionary:
	var w: String = week if not week.is_empty() else current_week()
	var out: Dictionary = _defaults(w)
	var sm: Node = _save_manager()
	if sm == null or not sm.has_method("get_value"):
		return out
	var raw_v: Variant = sm.call("get_value", SAVE_KEY, {})
	if not (raw_v is Dictionary):
		return out
	var raw: Dictionary = raw_v as Dictionary
	var pats: Array = []
	if raw.get("patterns", null) is Array:
		for p_v: Variant in raw["patterns"] as Array:
			var ps: String = str(p_v)
			if not ps.is_empty() and not pats.has(ps):
				pats.append(ps)
	out["patterns"] = pats

	if str(raw.get("week", "")) == w:
		var comp: Array = []
		if raw.get("completed", null) is Array:
			for c_v: Variant in raw["completed"] as Array:
				var s_i: int = _as_int(c_v)
				if s_i >= 0 and s_i < STAGE_COUNT and not comp.has(s_i):
					comp.append(s_i)
		comp.sort()
		out["completed"] = comp
		out["grand_claimed"] = bool(raw.get("grand_claimed", false))
		var b_v: Variant = raw.get("board", null)
		out["board"] = (b_v as Dictionary).duplicate(true) if b_v is Dictionary else null
	return out


static func is_stage_completed(stage: int, week: String = "") -> bool:
	return (state(week)["completed"] as Array).has(stage)


static func completed_count(week: String = "") -> int:
	return (state(week)["completed"] as Array).size()


## Next uncompleted stage 0..6, or -1 if all 7 stages are finished this week.
static func next_stage(week: String = "") -> int:
	var comp: Array = state(week)["completed"] as Array
	for i: int in range(STAGE_COUNT):
		if not comp.has(i):
			return i
	return -1


static func unlocked_patterns() -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	for p_v: Variant in state()["patterns"] as Array:
		out.append(str(p_v))
	return out


## Records solving stage 0..6 once per week and pays rewards (20 fish; 7/7 also pays +120 fish,
## 1 Golden Shard, and unlocks this week's event blanket pattern).
static func on_stage_solved(stage: int, week: String = "") -> Dictionary:
	var w: String = week if not week.is_empty() else current_week()
	var idx: int = clampi(stage, 0, STAGE_COUNT - 1)
	var gs: Node = _game_state()
	var fish_before: int = int(gs.get("fish")) if gs != null else 0
	var st: Dictionary = state(w)
	var comp: Array = st["completed"] as Array
	var res: Dictionary = {
		"granted": false,
		"fish": 0,
		"grand_fish": 0,
		"total": 0,
		"grand_won": false,
		"pattern": "",
		"shards": 0,
		"completed": comp.size(),
		"fish_before": fish_before,
	}
	if comp.has(idx):
		st["board"] = null
		_write(st)
		return res

	comp.append(idx)
	comp.sort()
	st["board"] = null
	var fish: int = STAGE_FISH
	var grand_fish: int = 0
	var grand_won: bool = false
	var pat: String = ""
	if comp.size() >= STAGE_COUNT and not bool(st["grand_claimed"]):
		st["grand_claimed"] = true
		grand_fish = GRAND_FISH
		grand_won = true
		pat = pattern_for_week(w)
		var pats: Array = st["patterns"] as Array
		if not pats.has(pat):
			pats.append(pat)
	_write(st)

	var total: int = fish + grand_fish
	if gs != null and gs.has_method("add_fish"):
		gs.call("add_fish", total)
	if grand_won:
		CatAlbumScript.add_golden_shards(GRAND_SHARDS)

	res["granted"] = true
	res["fish"] = fish
	res["grand_fish"] = grand_fish
	res["total"] = total
	res["grand_won"] = grand_won
	res["pattern"] = pat
	res["shards"] = GRAND_SHARDS if grand_won else 0
	res["completed"] = comp.size()
	return res


static func save_board(stage: int, d: Dictionary, week: String = "") -> void:
	var w: String = week if not week.is_empty() else current_week()
	var st: Dictionary = state(w)
	var copy: Dictionary = d.duplicate(true)
	copy["_pajama_stage"] = stage
	copy["_pajama_week"] = w
	st["board"] = copy
	_write(st)


static func load_board(stage: int, week: String = "") -> Dictionary:
	var w: String = week if not week.is_empty() else current_week()
	var board_v: Variant = state(w)["board"]
	if not (board_v is Dictionary):
		return {}
	var board: Dictionary = board_v as Dictionary
	if str(board.get("_pajama_week", "")) != w or _as_int(board.get("_pajama_stage", -1)) != stage:
		return {}
	var out: Dictionary = board.duplicate(true)
	out.erase("_pajama_stage")
	out.erase("_pajama_week")
	return out


static func clear_board(week: String = "") -> void:
	var w: String = week if not week.is_empty() else current_week()
	var st: Dictionary = state(w)
	if st["board"] == null:
		return
	st["board"] = null
	_write(st)


# --- Cache & internals ------------------------------------------------------------------------------

static func _load_cached(week: String, stage: int, mask: int = FULL_MASK) -> LevelData:
	var path: String = cache_path(week, stage, mask)
	if not FileAccess.file_exists(path):
		return null
	var f: FileAccess = FileAccess.open(path, FileAccess.READ)
	if f == null:
		return null
	var text: String = f.get_as_text()
	f.close()
	var json: JSON = JSON.new()
	if json.parse(text) != OK or not (json.data is Dictionary):
		return null
	var lvl: LevelData = LevelData.from_dict(json.data as Dictionary)
	if lvl == null or lvl.id != level_id(week, stage, mask) or not lvl.validate().is_empty():
		return null
	return lvl


static func _write_cache(week: String, stage: int, level: LevelData, mask: int = FULL_MASK) -> void:
	DirAccess.make_dir_recursive_absolute(cache_dir)
	var path: String = cache_path(week, stage, mask)
	var tmp: String = path + ".tmp"
	var f: FileAccess = FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify(level.to_dict()))
	f.close()
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)
	DirAccess.rename_absolute(tmp, path)


static func _defaults(week: String) -> Dictionary:
	return {
		"week": week,
		"completed": [],
		"grand_claimed": false,
		"board": null,
		"patterns": [],
	}


static func _as_int(v: Variant) -> int:
	if v is int:
		return v as int
	if v is float:
		return int(v as float)
	return 0


static func _write(st: Dictionary) -> void:
	var sm: Node = _save_manager()
	if sm == null or not sm.has_method("set_value"):
		return
	sm.call("set_value", SAVE_KEY, st)
	if sm.has_method("flush"):
		sm.call("flush")


static func _save_manager() -> Node:
	var loop: MainLoop = Engine.get_main_loop()
	if loop is SceneTree:
		var tree: SceneTree = loop as SceneTree
		if tree.root != null:
			return tree.root.get_node_or_null(^"SaveManager")
	return null


static func _game_state() -> Node:
	var loop: MainLoop = Engine.get_main_loop()
	if loop is SceneTree:
		var tree: SceneTree = loop as SceneTree
		if tree.root != null:
			return tree.root.get_node_or_null(^"GameState")
	return null
