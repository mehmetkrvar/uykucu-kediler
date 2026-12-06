class_name DailyQuests
extends RefCounted

## Day 22 (design 12.2, EK D): 3 gentle daily quests per local calendar day.
## 1 Easy (15 fish) + 1 Medium (25 fish) + 1 Hard (40 fish); completing all 3 awards +50 fish.
## Never picks two quests of the same category on the same day, never exceeds 5 levels, and
## filters quests by the player's unlocked features. Stored on SaveManager under "daily_quests".

const SAVE_KEY: String = "daily_quests"
const QUEST_COUNT: int = 3
const EASY_FISH: int = 15
const MEDIUM_FISH: int = 25
const HARD_FISH: int = 40
const ALL_BONUS_FISH: int = 50
const FAST_LEVEL_MS: int = 180000   # 3 minutes
## Day 24 fix: the Bedtime Routine quest is only offered when the day's quests are made in the evening
## or at night (18:00-06:00): the routine opens at 21:00, a daytime player could never finish it.
const ROUTINE_QUEST_FROM_HOUR: int = 18

enum Tier { EASY, MEDIUM, HARD }

const _POOL: Array[Dictionary] = [
	# Easy (15 fish)
	{"id": "solve_2", "tier": Tier.EASY, "cat": "levels", "target": 2, "reward": EASY_FISH, "min_level": 1},
	{"id": "drag_5", "tier": Tier.EASY, "cat": "blankets", "target": 5, "reward": EASY_FISH, "min_level": 1},
	{"id": "daily_1", "tier": Tier.EASY, "cat": "daily", "target": 1, "reward": EASY_FISH, "min_level": 21},
	{"id": "big_bed_1", "tier": Tier.EASY, "cat": "big_bed", "target": 1, "reward": EASY_FISH, "min_level": 6},
	{"id": "pet_cat", "tier": Tier.EASY, "cat": "house", "target": 1, "reward": EASY_FISH, "min_level": FeatureUnlocks.CAT_HOUSE, "need_hosted_cat": true},

	# Medium (25 fish)
	{"id": "solve_3", "tier": Tier.MEDIUM, "cat": "levels", "target": 3, "reward": MEDIUM_FISH, "min_level": 1},
	{"id": "hintless_1", "tier": Tier.MEDIUM, "cat": "perfect", "target": 1, "reward": MEDIUM_FISH, "min_level": 1},
	{"id": "fast_level", "tier": Tier.MEDIUM, "cat": "speed", "target": 1, "reward": MEDIUM_FISH, "min_level": 1},
	{"id": "buy_item", "tier": Tier.MEDIUM, "cat": "house", "target": 1, "reward": MEDIUM_FISH, "min_level": FeatureUnlocks.CAT_HOUSE},
	{"id": "routine_1", "tier": Tier.MEDIUM, "cat": "routine", "target": 1, "reward": MEDIUM_FISH, "min_level": 1, "need_evening": true},
	{"id": "mystery_1", "tier": Tier.MEDIUM, "cat": "kind", "target": 1, "reward": MEDIUM_FISH, "min_level": 106},
	{"id": "box_long_1", "tier": Tier.MEDIUM, "cat": "kind", "target": 1, "reward": MEDIUM_FISH, "min_level": 206},

	# Hard (40 fish)
	{"id": "solve_5", "tier": Tier.HARD, "cat": "levels", "target": 5, "reward": HARD_FISH, "min_level": 1},
	{"id": "hintless_streak_2", "tier": Tier.HARD, "cat": "perfect", "target": 2, "reward": HARD_FISH, "min_level": 1},
	{"id": "peak_hintless", "tier": Tier.HARD, "cat": "peak", "target": 1, "reward": HARD_FISH, "min_level": 6},
	{"id": "pajama_2", "tier": Tier.HARD, "cat": "pajama", "target": 2, "reward": HARD_FISH, "min_level": FeatureUnlocks.PAJAMA},
]


static func title_key(quest_id: String) -> String:
	return "QUEST_%s" % quest_id.to_upper()


static func tier_key(tier: int) -> String:
	match tier:
		Tier.MEDIUM:
			return "QUEST_TIER_MEDIUM"
		Tier.HARD:
			return "QUEST_TIER_HARD"
		_:
			return "QUEST_TIER_EASY"


## Returns today's quest state dictionary, generating 3 fresh quests deterministically if the date rolled over.
static func state(date: String = "") -> Dictionary:
	var today: String = date if not date.is_empty() else DailyPuzzle.today()
	var sm: Node = _save_manager()
	if sm != null and sm.has_method("get_value"):
		var raw_v: Variant = sm.call("get_value", SAVE_KEY, {})
		if raw_v is Dictionary:
			var raw: Dictionary = raw_v as Dictionary
			if str(raw.get("date", "")) == today and raw.get("quests", null) is Array \
					and (raw["quests"] as Array).size() == QUEST_COUNT:
				return _normalize(raw)
	var fresh: Dictionary = _generate_for_date(today)
	_write(fresh)
	return fresh


static func quests_for(date: String = "") -> Array[Dictionary]:
	var st: Dictionary = state(date)
	var out: Array[Dictionary] = []
	for q: Variant in st["quests"] as Array:
		if q is Dictionary:
			out.append((q as Dictionary).duplicate())
	return out


## Records a solved board (mode: "journey", "daily", "pajama", "routine"). Zen mode is never passed here.
static func record_level_solved(
	level: LevelData,
	elapsed_ms: int,
	hints_used: int,
	mode: String = "journey",
	date: String = ""
) -> void:
	if mode == "zen":
		return
	var st: Dictionary = state(date)
	var changed: bool = false
	var hintless: bool = (hints_used <= 0)
	if hintless:
		st["hintless_streak"] = int(st.get("hintless_streak", 0)) + 1
	else:
		st["hintless_streak"] = 0
	var streak: int = int(st["hintless_streak"])
	var has_mystery: bool = _level_has_kind(level, CatData.Kind.MYSTERY)
	var has_box_or_long: bool = _level_has_kind(level, CatData.Kind.BOX) or _level_has_kind(level, CatData.Kind.LONG)
	var tag: String = level.tag if level != null else ""

	for q_v: Variant in st["quests"] as Array:
		var q: Dictionary = q_v as Dictionary
		var qid: String = str(q["id"])
		var prev: int = int(q["progress"])
		var target: int = int(q["target"])
		if prev >= target:
			continue
		var next_p: int = prev
		match qid:
			"solve_2", "solve_3", "solve_5":
				next_p = prev + 1
			"daily_1":
				if mode == "daily":
					next_p = prev + 1
			"big_bed_1":
				if mode == "journey" and tag == "big_bed":
					next_p = prev + 1
			"hintless_1":
				if hintless:
					next_p = prev + 1
			"fast_level":
				if elapsed_ms >= 0 and elapsed_ms <= FAST_LEVEL_MS:
					next_p = prev + 1
			"mystery_1":
				if has_mystery:
					next_p = prev + 1
			"box_long_1":
				if has_box_or_long:
					next_p = prev + 1
			"hintless_streak_2":
				if hintless:
					next_p = maxi(prev, streak)
			"peak_hintless":
				if mode == "journey" and tag == "peak" and hintless:
					next_p = prev + 1
			"pajama_2":
				if mode == "pajama":
					next_p = prev + 1
		next_p = mini(next_p, target)
		if next_p != prev:
			q["progress"] = next_p
			changed = true
	if changed or true:
		_write(st)


## Records a dragged blanket (1x1 taps do not count per EK D).
static func record_blanket_placed(area: int, date: String = "") -> void:
	if area < 2:
		return
	_increment_id("drag_5", 1, date)


static func record_cat_petted(date: String = "") -> void:
	_increment_id("pet_cat", 1, date)


static func record_house_item_bought(date: String = "") -> void:
	_increment_id("buy_item", 1, date)


static func record_routine_completed(date: String = "") -> void:
	_increment_id("routine_1", 1, date)


static func _increment_id(quest_id: String, delta: int, date: String = "") -> void:
	if delta <= 0:
		return
	var st: Dictionary = state(date)
	var changed: bool = false
	for q_v: Variant in st["quests"] as Array:
		var q: Dictionary = q_v as Dictionary
		if str(q["id"]) == quest_id:
			var target: int = int(q["target"])
			var prev: int = int(q["progress"])
			if prev < target:
				q["progress"] = mini(target, prev + delta)
				changed = true
	if changed:
		_write(st)


## Claims a completed quest's fish reward (once). Returns fish paid, or 0 if not ready/already claimed.
static func claim(quest_id: String, date: String = "") -> int:
	var st: Dictionary = state(date)
	for q_v: Variant in st["quests"] as Array:
		var q: Dictionary = q_v as Dictionary
		if str(q["id"]) != quest_id:
			continue
		if bool(q["claimed"]) or int(q["progress"]) < int(q["target"]):
			return 0
		var reward: int = int(q["reward"])
		q["claimed"] = true
		_write(st)
		var gs: Node = _game_state()
		if gs != null and gs.has_method("add_fish"):
			gs.call("add_fish", reward)
		return reward
	return 0


static func completed_count(date: String = "") -> int:
	var st: Dictionary = state(date)
	var n: int = 0
	for q_v: Variant in st["quests"] as Array:
		var q: Dictionary = q_v as Dictionary
		if int(q["progress"]) >= int(q["target"]):
			n += 1
	return n


static func can_claim_all_bonus(date: String = "") -> bool:
	var st: Dictionary = state(date)
	if bool(st.get("bonus_claimed", false)):
		return false
	return completed_count(date) >= QUEST_COUNT


static func claim_all_bonus(date: String = "") -> int:
	if not can_claim_all_bonus(date):
		return 0
	var st: Dictionary = state(date)
	st["bonus_claimed"] = true
	_write(st)
	var gs: Node = _game_state()
	if gs != null and gs.has_method("add_fish"):
		gs.call("add_fish", ALL_BONUS_FISH)
	return ALL_BONUS_FISH


static func has_claimable(date: String = "") -> bool:
	var st: Dictionary = state(date)
	for q_v: Variant in st["quests"] as Array:
		var q: Dictionary = q_v as Dictionary
		if not bool(q["claimed"]) and int(q["progress"]) >= int(q["target"]):
			return true
	return can_claim_all_bonus(date)


# --- Generation & persistence -----------------------------------------------------------------------

static func _generate_for_date(today: String) -> Dictionary:
	var lvl: int = _current_level()
	var has_hosted: bool = _has_hosted_house_cat()
	var evening: bool = is_routine_quest_hour()
	var chosen: Array = []
	var used_cats: Dictionary = {}
	var tiers: Array[int] = [Tier.EASY, Tier.MEDIUM, Tier.HARD]
	for t_idx: int in range(tiers.size()):
		var tier: int = tiers[t_idx]
		var eligible: Array[Dictionary] = []
		var fallback: Array[Dictionary] = []
		for spec: Dictionary in _POOL:
			if int(spec["tier"]) != tier:
				continue
			if lvl < int(spec.get("min_level", 1)):
				continue
			if bool(spec.get("need_hosted_cat", false)) and not has_hosted:
				continue
			if bool(spec.get("need_evening", false)) and not evening:
				continue
			fallback.append(spec)
			if not used_cats.has(str(spec["cat"])):
				eligible.append(spec)
		var pool: Array[Dictionary] = eligible if not eligible.is_empty() else fallback
		var h: int = LevelPlan.fnv1a_32("daily_quests|%s|%d" % [today, tier])
		var pick: Dictionary = pool[posmod(h, pool.size())]
		used_cats[str(pick["cat"])] = true
		chosen.append({
			"id": str(pick["id"]),
			"tier": int(pick["tier"]),
			"cat": str(pick["cat"]),
			"target": int(pick["target"]),
			"progress": 0,
			"reward": int(pick["reward"]),
			"claimed": false,
		})
	return {
		"date": today,
		"quests": chosen,
		"bonus_claimed": false,
		"hintless_streak": 0,
	}


static func _normalize(raw: Dictionary) -> Dictionary:
	var out_q: Array = []
	for q_v: Variant in raw["quests"] as Array:
		var q: Dictionary = q_v as Dictionary
		out_q.append({
			"id": str(q.get("id", "solve_2")),
			"tier": _as_int(q.get("tier", 0)),
			"cat": str(q.get("cat", "levels")),
			"target": maxi(1, _as_int(q.get("target", 1))),
			"progress": maxi(0, _as_int(q.get("progress", 0))),
			"reward": maxi(0, _as_int(q.get("reward", EASY_FISH))),
			"claimed": bool(q.get("claimed", false)),
		})
	return {
		"date": str(raw.get("date", "")),
		"quests": out_q,
		"bonus_claimed": bool(raw.get("bonus_claimed", false)),
		"hintless_streak": maxi(0, _as_int(raw.get("hintless_streak", 0))),
	}


## True from 18:00 to 06:00 (SleepRoutine.current_hour(), honours Palette.hour_override).
static func is_routine_quest_hour() -> bool:
	var h: int = SleepRoutine.current_hour()
	return h >= ROUTINE_QUEST_FROM_HOUR or h < SleepRoutine.END_HOUR


static func _level_has_kind(level: LevelData, kind: int) -> bool:
	if level == null:
		return false
	for c: CatData in level.cats:
		if c != null and int(c.kind) == kind:
			return true
	return false


static func _has_hosted_house_cat() -> bool:
	var sm: Node = _save_manager()
	if sm == null or not sm.has_method("get_value"):
		return false
	var house_v: Variant = sm.call("get_value", "cat_house", {})
	if house_v is Dictionary:
		var cats_v: Variant = (house_v as Dictionary).get("cats", {})
		if cats_v is Dictionary:
			for k: Variant in (cats_v as Dictionary).keys():
				var arr: Variant = (cats_v as Dictionary)[k]
				if arr is Array and not (arr as Array).is_empty():
					return true
	return false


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


static func _current_level() -> int:
	var gs: Node = _game_state()
	return int(gs.get("current_level")) if gs != null else 1
