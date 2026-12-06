class_name ZenMode
extends RefCounted

## Day 22 (design 11.3): Zen Mode — unlocks after Level 30 (current_level >= 31).
## Player freely picks board size (5x5..12x16), difficulty tier (T1..T9), special cat kinds
## (up to 3), and board shape (rectangle or ShapeLibrary silhouette). Endless calm random boards:
## no timer, no ads, no fish inflation, no journey/daily/quest side effects.

const SAVE_KEY: String = "zen_mode"
const UNLOCK_LEVEL: int = 31
const MAX_KINDS: int = 3
const MIN_TIER: int = 1
const MAX_TIER: int = 9
const MAX_ATTEMPTS: int = 10

const SIZE_PRESETS: Array[Vector2i] = [
	Vector2i(5, 5),
	Vector2i(6, 6),
	Vector2i(7, 8),
	Vector2i(8, 9),
	Vector2i(9, 10),
	Vector2i(10, 12),
	Vector2i(11, 14),
	Vector2i(12, 16),
]

const ALLOWED_KINDS: Array[String] = [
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
]


static func is_unlocked(current_level: int) -> bool:
	return current_level >= UNLOCK_LEVEL


static func default_config() -> Dictionary:
	return {
		"width": 7,
		"height": 8,
		"tier": 3,
		"kinds": [],
		"shape": "",
	}


static func sanitize_config(cfg: Dictionary) -> Dictionary:
	var w: int = clampi(int(cfg.get("width", 7)), 5, 12)
	var h: int = clampi(int(cfg.get("height", 8)), 5, 16)
	var tier: int = clampi(int(cfg.get("tier", 3)), MIN_TIER, MAX_TIER)
	var kinds_out: Array[String] = []
	var raw_kinds: Variant = cfg.get("kinds", [])
	if raw_kinds is Array:
		for k_v: Variant in raw_kinds as Array:
			var ks: String = str(k_v)
			if ALLOWED_KINDS.has(ks) and not kinds_out.has(ks) and kinds_out.size() < MAX_KINDS:
				kinds_out.append(ks)
	var shape: String = str(cfg.get("shape", ""))
	if not shape.is_empty() and not ShapeLibrary.NAMES.has(shape):
		shape = ""
	# Shaped silhouettes need at least 6x6 to stay recognizable and well-connected.
	if not shape.is_empty() and (w < 6 or h < 6):
		w = maxi(w, 6)
		h = maxi(h, 6)
	return {
		"width": w,
		"height": h,
		"tier": tier,
		"kinds": kinds_out,
		"shape": shape,
	}


static func saved_config() -> Dictionary:
	var sm: Node = _save_manager()
	if sm != null and sm.has_method("get_value"):
		var raw_v: Variant = sm.call("get_value", SAVE_KEY, {})
		if raw_v is Dictionary and (raw_v as Dictionary).get("config", null) is Dictionary:
			return sanitize_config((raw_v as Dictionary)["config"] as Dictionary)
	return default_config()


static func save_config(cfg: Dictionary) -> Dictionary:
	var clean: Dictionary = sanitize_config(cfg)
	var st: Dictionary = _raw_state()
	st["config"] = clean
	_write(st)
	return clean


static func solved_count() -> int:
	return maxi(0, int(_raw_state().get("solved", 0)))


static func record_solved() -> int:
	var st: Dictionary = _raw_state()
	var next_n: int = maxi(0, int(st.get("solved", 0))) + 1
	st["solved"] = next_n
	_write(st)
	return next_n


static func next_seed() -> int:
	var st: Dictionary = _raw_state()
	var counter: int = maxi(0, int(st.get("counter", 0))) + 1
	st["counter"] = counter
	_write(st)
	return LevelPlan.fnv1a_32("zen_run|%d|%d" % [counter, int(Time.get_unix_time_from_system())])


## Builds a unique, solvable Zen Mode level from cfg + seed_num.
## Shares LevelRepository._build_mutex so it never collides with background prebuilds.
static func build(cfg: Dictionary, seed_num: int) -> LevelData:
	var clean: Dictionary = sanitize_config(cfg)
	var w: int = int(clean["width"])
	var h: int = int(clean["height"])
	var tier: int = int(clean["tier"])
	var shape: String = str(clean["shape"])
	var kinds_list: Array = clean["kinds"] as Array
	var kinds_dict: Dictionary = {}
	for k_v: Variant in kinds_list:
		kinds_dict[str(k_v)] = 1

	var target_score: float = Difficulty.score_for_tier_q(4 * tier)
	var allow_lookahead: bool = tier >= 7
	var best: LevelData = null
	var best_dist: float = INF
	var spare: LevelData = null
	var spare_dist: float = INF

	LevelRepository._build_mutex.lock()
	for attempt: int in range(MAX_ATTEMPTS):
		var p: GenParams = GenParams.new()
		p.seed = LevelPlan.fnv1a_32("zen|%d|%dx%d|%d|%s|%d" % [seed_num, w, h, tier, shape, attempt])
		p.width = w
		p.height = h
		p.tier = tier
		p.id = "zen_%d" % seed_num
		p.obstacles = 0
		p.kinds = kinds_dict.duplicate()
		p.min_area = LevelPlan.DEFAULT_MIN_AREA
		p.max_area = maxi(LevelPlan.DEFAULT_MAX_AREA, 12 if w * h >= 96 else 9)
		p.require_kind_relevance = (attempt < MAX_ATTEMPTS - 4)
		p.max_attempts = 260
		if not shape.is_empty():
			p.mask_rows = ShapeLibrary.mask(shape, w, h)
		if attempt >= MAX_ATTEMPTS - 2:
			# Final fallback: drop special kinds so Zen never fails to produce a playable board.
			p.kinds = {}
			p.min_area = 1
			p.max_attempts = 320
		var lvl: LevelData = LevelGenerator.generate(p)
		if lvl == null:
			continue
		var m: Dictionary = Difficulty.measure(lvl)
		if not bool(m.get("solvable", false)):
			continue
		lvl.id = "zen_%d" % seed_num
		lvl.tier = clampi(int(m.get("tier", tier)), 1, 10)
		lvl.tag = "zen"
		var score: float = float(m.get("score", 0.0))
		var dist: float = absf(score - target_score) / maxf(target_score, 1.0)
		var lookahead: bool = bool(m.get("lookahead", false))
		if (not lookahead or allow_lookahead) and BoringFilter.reasons(lvl).is_empty():
			if dist < best_dist:
				best = lvl
				best_dist = dist
			if best_dist <= 0.16:
				break
		elif dist < spare_dist:
			spare = lvl
			spare_dist = dist
	LevelRepository._build_mutex.unlock()
	return best if best != null else spare


static func _raw_state() -> Dictionary:
	var out: Dictionary = {"config": default_config(), "solved": 0, "counter": 0}
	var sm: Node = _save_manager()
	if sm == null or not sm.has_method("get_value"):
		return out
	var raw_v: Variant = sm.call("get_value", SAVE_KEY, {})
	if raw_v is Dictionary:
		var raw: Dictionary = raw_v as Dictionary
		if raw.get("config", null) is Dictionary:
			out["config"] = sanitize_config(raw["config"] as Dictionary)
		out["solved"] = maxi(0, _as_int(raw.get("solved", 0)))
		out["counter"] = maxi(0, _as_int(raw.get("counter", 0)))
	return out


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
