class_name CatAlbum
extends RefCounted

## Day 20 (design 9.1, 9.4, 9.6): persistent album collection, unlock sources, unseen badges,
## Golden Guest cats & shards, Golden Fur crafting, and secret/legendary milestones.
## Stored on SaveManager under SAVE_KEY ("album"). Always stays in sync with Day 16 SignatureCats.

const CatCatalogScript = preload("res://scripts/core/cat_catalog.gd")
const SignatureCatsScript = preload("res://scripts/core/signature_cats.gd")

const SAVE_KEY: String = "album"
const SHARDS_PER_CRAFT: int = 3
const GOLDEN_GUEST_INTERVAL: int = 15
const MAX_FRIENDSHIP: int = 5
const SECRET_LEVELS_TARGET: int = 1000
const SECRET_STREAK_TARGET: int = 30
const LEGEND_ROUTINES_TARGET: int = 7
const LEGEND_CATS_TARGET: int = 15


## Deep copy of the "album" save entry with defaults filled and SignatureCats rooms 0..8 merged in.
static func state() -> Dictionary:
	var out: Dictionary = _defaults()
	var sm: Node = _save_manager()
	if sm != null and sm.has_method("get_value"):
		var raw_v: Variant = sm.call("get_value", SAVE_KEY, {})
		if raw_v is Dictionary:
			var raw: Dictionary = raw_v as Dictionary
			var unlocked_raw: Variant = raw.get("unlocked", {})
			if unlocked_raw is Dictionary:
				var unlocked_out: Dictionary = out["unlocked"] as Dictionary
				for k: Variant in (unlocked_raw as Dictionary).keys():
					var cid: String = str(k)
					if not CatCatalogScript.has_cat(cid):
						continue
					var item_v: Variant = (unlocked_raw as Dictionary)[k]
					if item_v is Dictionary:
						var item: Dictionary = item_v as Dictionary
						unlocked_out[cid] = {
							"at": maxi(0, _as_int(item.get("at", 0))),
							"friendship": clampi(_as_int(item.get("friendship", 1)), 1, MAX_FRIENDSHIP),
							"golden": bool(item.get("golden", false)),
						}
					else:
						unlocked_out[cid] = {"at": 0, "friendship": 1, "golden": false}
			out["unseen"] = _clean_id_list(raw.get("unseen", []), out["unlocked"] as Dictionary)
			out["golden_shards"] = maxi(0, _as_int(raw.get("golden_shards", 0)))
			out["golden_levels"] = _clean_int_list(raw.get("golden_levels", []))
			out["big_bed_levels"] = _clean_int_list(raw.get("big_bed_levels", []))
			out["chest_streaks"] = _clean_int_list(raw.get("chest_streaks", []))

	# Backwards-compatible merge with Day 16 SignatureCats (rooms 0..8 -> rare_01..rare_09).
	var unlocked_map: Dictionary = out["unlocked"] as Dictionary
	for room_idx: int in SignatureCatsScript.won_rooms():
		var rid: String = CatCatalogScript.rare_id_for_room(room_idx)
		if not rid.is_empty() and not unlocked_map.has(rid):
			unlocked_map[rid] = {"at": 0, "friendship": 1, "golden": false}
	return out


static func is_unlocked(cat_id: String) -> bool:
	if not CatCatalogScript.has_cat(cat_id):
		return false
	var unlocked_map: Dictionary = state()["unlocked"] as Dictionary
	return unlocked_map.has(cat_id)


## Saved entry {"at", "friendship", "golden"} for an unlocked cat, or {} when locked.
static func entry(cat_id: String) -> Dictionary:
	var unlocked_map: Dictionary = state()["unlocked"] as Dictionary
	if not unlocked_map.has(cat_id):
		return {}
	return (unlocked_map[cat_id] as Dictionary).duplicate(true)


static func unlocked_ids() -> PackedStringArray:
	var unlocked_map: Dictionary = state()["unlocked"] as Dictionary
	var out: PackedStringArray = PackedStringArray()
	for cid: String in CatCatalogScript.ids():
		if unlocked_map.has(cid):
			out.append(cid)
	return out


static func unlocked_count() -> int:
	return (state()["unlocked"] as Dictionary).size()


static func unlocked_count_by_rarity(rarity: int) -> int:
	var unlocked_map: Dictionary = state()["unlocked"] as Dictionary
	var total: int = 0
	for cat: Dictionary in CatCatalogScript.by_rarity(rarity):
		if unlocked_map.has(str(cat["id"])):
			total += 1
	return total


## Unlocks cat_id in SaveManager. Returns true only when newly unlocked (idempotent).
static func unlock(cat_id: String, mark_unseen: bool = true) -> bool:
	if not CatCatalogScript.has_cat(cat_id):
		return false
	var st: Dictionary = state()
	var unlocked_map: Dictionary = st["unlocked"] as Dictionary
	if unlocked_map.has(cat_id):
		return false
	var now: int = int(Time.get_unix_time_from_system())
	unlocked_map[cat_id] = {"at": maxi(0, now), "friendship": 1, "golden": false}
	if mark_unseen:
		var unseen: Array = st["unseen"] as Array
		if not unseen.has(cat_id):
			unseen.append(cat_id)
	_write(st)
	return true


## Unlocks the room's Rare signature cat (0..8) in the album and returns its id if newly unlocked, else "".
static func unlock_for_room(room_index: int) -> String:
	var rid: String = CatCatalogScript.rare_id_for_room(room_index)
	if rid.is_empty():
		return ""
	return rid if unlock(rid, true) else ""


static func unseen_ids() -> PackedStringArray:
	var unseen: Array = state()["unseen"] as Array
	var out: PackedStringArray = PackedStringArray()
	for item: Variant in unseen:
		out.append(str(item))
	return out


static func has_unseen() -> bool:
	return not (state()["unseen"] as Array).is_empty()


static func mark_seen(cat_id: String) -> void:
	var st: Dictionary = state()
	var unseen: Array = st["unseen"] as Array
	if not unseen.has(cat_id):
		return
	unseen.erase(cat_id)
	_write(st)


static func mark_all_seen() -> void:
	var st: Dictionary = state()
	var unseen: Array = st["unseen"] as Array
	if unseen.is_empty():
		return
	unseen.clear()
	_write(st)


## Next locked Common cat in catalog order, or "" when all 27 Common cats are collected.
static func next_locked_common() -> String:
	var unlocked_map: Dictionary = state()["unlocked"] as Dictionary
	for cat: Dictionary in CatCatalogScript.by_rarity(CatCatalogScript.Rarity.COMMON):
		var cid: String = str(cat["id"])
		if not unlocked_map.has(cid):
			return cid
	return ""


## Unlocks one Common cat for a completed Big Bed level (at most once per level_number).
## Returns the newly unlocked cat id, or "" if already granted for this level or none left.
static func unlock_for_big_bed(level_number: int) -> String:
	if level_number <= 0:
		return ""
	var st: Dictionary = state()
	var levels: Array = st["big_bed_levels"] as Array
	if levels.has(level_number):
		return ""
	var cid: String = _first_locked_common_in(st["unlocked"] as Dictionary)
	if cid.is_empty():
		return ""
	levels.append(level_number)
	levels.sort()
	var unlocked_map: Dictionary = st["unlocked"] as Dictionary
	unlocked_map[cid] = {"at": maxi(0, int(Time.get_unix_time_from_system())), "friendship": 1, "golden": false}
	var unseen: Array = st["unseen"] as Array
	if not unseen.has(cid):
		unseen.append(cid)
	_write(st)
	return cid


## Unlocks one Common cat for a Daily Puzzle weekly chest milestone (streak 7, 14, 21...).
## Returns the newly unlocked cat id, or "" if already granted for this streak or none left.
static func unlock_for_weekly_chest(streak: int) -> String:
	if streak <= 0 or streak % 7 != 0:
		return ""
	var st: Dictionary = state()
	var streaks: Array = st["chest_streaks"] as Array
	if streaks.has(streak):
		return ""
	var cid: String = _first_locked_common_in(st["unlocked"] as Dictionary)
	if cid.is_empty():
		return ""
	streaks.append(streak)
	streaks.sort()
	var unlocked_map: Dictionary = st["unlocked"] as Dictionary
	unlocked_map[cid] = {"at": maxi(0, int(Time.get_unix_time_from_system())), "friendship": 1, "golden": false}
	var unseen: Array = st["unseen"] as Array
	if not unseen.has(cid):
		unseen.append(cid)
	_write(st)
	return cid


# --- Golden Guest & Golden Fur (design 9.4) ---------------------------------------------------------

static func golden_shards() -> int:
	return int(state()["golden_shards"])


static func add_golden_shards(n: int) -> int:
	if n <= 0:
		return golden_shards()
	var st: Dictionary = state()
	st["golden_shards"] = int(st["golden_shards"]) + n
	_write(st)
	return int(st["golden_shards"])


static func is_golden_fur(cat_id: String) -> bool:
	var e: Dictionary = entry(cat_id)
	return bool(e.get("golden", false))


static func can_craft_golden(cat_id: String) -> bool:
	if not is_unlocked(cat_id):
		return false
	if is_golden_fur(cat_id):
		return false
	return golden_shards() >= SHARDS_PER_CRAFT


## Spends SHARDS_PER_CRAFT golden shards to unlock the Golden Fur variant on an owned cat.
static func craft_golden_fur(cat_id: String) -> bool:
	var st: Dictionary = state()
	var unlocked_map: Dictionary = st["unlocked"] as Dictionary
	if not unlocked_map.has(cat_id):
		return false
	var e: Dictionary = unlocked_map[cat_id] as Dictionary
	if bool(e.get("golden", false)):
		return false
	var shards: int = int(st["golden_shards"])
	if shards < SHARDS_PER_CRAFT:
		return false
	st["golden_shards"] = shards - SHARDS_PER_CRAFT
	e["golden"] = true
	_write(st)
	return true


static func can_unlock_legendary(cat_id: String) -> bool:
	var cat: Dictionary = CatCatalogScript.get_cat(cat_id)
	if cat.is_empty() or int(cat["rarity"]) != CatCatalogScript.Rarity.LEGENDARY:
		return false
	if is_unlocked(cat_id):
		return false
	return golden_shards() >= SHARDS_PER_CRAFT


## Spends SHARDS_PER_CRAFT golden shards to unlock a locked Legendary cat (design 9.4).
static func unlock_legendary_with_shards(cat_id: String) -> bool:
	var cat: Dictionary = CatCatalogScript.get_cat(cat_id)
	if cat.is_empty() or int(cat["rarity"]) != CatCatalogScript.Rarity.LEGENDARY:
		return false
	var st: Dictionary = state()
	var unlocked_map: Dictionary = st["unlocked"] as Dictionary
	if unlocked_map.has(cat_id):
		return false
	var shards: int = int(st["golden_shards"])
	if shards < SHARDS_PER_CRAFT:
		return false
	st["golden_shards"] = shards - SHARDS_PER_CRAFT
	unlocked_map[cat_id] = {"at": maxi(0, int(Time.get_unix_time_from_system())), "friendship": 1, "golden": false}
	_write(st)
	return true


## True on every ~15th journey level (non-finale) where a shimmering Golden Guest cat appears.
static func is_golden_guest_level(level_number: int) -> bool:
	if level_number < GOLDEN_GUEST_INTERVAL:
		return false
	if level_number % GOLDEN_GUEST_INTERVAL != 0:
		return false
	if LevelPlan.level_tag(level_number) == "finale":
		return false
	return true


## Deterministic index into level.cats for the Golden Guest cat on golden levels, or -1.
## Picks a NORMAL cat distinct from exclude_index (e.g. the signature guest) whenever possible.
static func golden_guest_index(level: LevelData, level_number: int, exclude_index: int = -1) -> int:
	if level == null or not is_golden_guest_level(level_number):
		return -1
	if level.tag == "finale":
		return -1
	var preferred: Array[int] = []
	var fallback: Array[int] = []
	for i: int in range(level.cats.size()):
		var c: CatData = level.cats[i]
		if c == null or c.kind != CatData.Kind.NORMAL:
			continue
		fallback.append(i)
		if i != exclude_index:
			preferred.append(i)
	var pool: Array[int] = preferred if not preferred.is_empty() else fallback
	if pool.is_empty():
		return -1
	var h: int = LevelPlan.fnv1a_32("sleepycats|golden_guest|%d" % level_number)
	return pool[posmod(h, pool.size())]


## Collects +1 golden shard for solving a golden guest level (at most once per level_number).
static func collect_golden_shard(level_number: int) -> Dictionary:
	if not is_golden_guest_level(level_number):
		return {"granted": false, "shards": golden_shards()}
	var st: Dictionary = state()
	var levels: Array = st["golden_levels"] as Array
	if levels.has(level_number):
		return {"granted": false, "shards": int(st["golden_shards"])}
	levels.append(level_number)
	levels.sort()
	st["golden_shards"] = int(st["golden_shards"]) + 1
	_write(st)
	return {"granted": true, "shards": int(st["golden_shards"])}


# --- Milestones & Friendship ------------------------------------------------------------------------

## Evaluates Secret and Legendary organic milestones from SaveManager ("stats", "daily", "routine").
## Reads saved values directly to avoid circular dependencies with DailyPuzzle / SleepRoutine / Progress.
## Returns any newly unlocked cat ids.
static func check_milestones() -> PackedStringArray:
	var newly: PackedStringArray = PackedStringArray()
	var levels_done: int = _saved_levels_completed()
	var best_streak: int = _saved_daily_best_streak()
	var routines_done: int = _saved_routine_completed()
	if not is_unlocked("secret_01") and levels_done >= SECRET_LEVELS_TARGET:
		if unlock("secret_01", true):
			newly.append("secret_01")
	if not is_unlocked("secret_02") and best_streak >= SECRET_STREAK_TARGET:
		if unlock("secret_02", true):
			newly.append("secret_02")
	if not is_unlocked("legend_01") and routines_done >= LEGEND_ROUTINES_TARGET:
		if unlock("legend_01", true):
			newly.append("legend_01")
	if not is_unlocked("legend_02") and unlocked_count() >= LEGEND_CATS_TARGET:
		if unlock("legend_02", true):
			newly.append("legend_02")
	return newly


static func _saved_levels_completed() -> int:
	var sm: Node = _save_manager()
	if sm == null or not sm.has_method("get_value"):
		return 0
	var stats: Variant = sm.call("get_value", "stats", {})
	if stats is Dictionary:
		return maxi(0, _as_int((stats as Dictionary).get("levels_completed", 0)))
	return 0


static func _saved_daily_best_streak() -> int:
	var sm: Node = _save_manager()
	if sm == null or not sm.has_method("get_value"):
		return 0
	var daily: Variant = sm.call("get_value", "daily", {})
	if daily is Dictionary:
		return maxi(0, _as_int((daily as Dictionary).get("best", 0)))
	return 0


static func _saved_routine_completed() -> int:
	var sm: Node = _save_manager()
	if sm == null or not sm.has_method("get_value"):
		return 0
	var routine: Variant = sm.call("get_value", "routine", {})
	if routine is Dictionary:
		return maxi(0, _as_int((routine as Dictionary).get("completed", 0)))
	return 0


static func friendship_level(cat_id: String) -> int:
	var e: Dictionary = entry(cat_id)
	if e.is_empty():
		return 0
	return clampi(int(e.get("friendship", 1)), 1, MAX_FRIENDSHIP)


## Increases an owned cat's friendship level (1..5, used by Day 21 Cat House).
static func add_friendship(cat_id: String, delta: int = 1) -> int:
	if delta <= 0:
		return friendship_level(cat_id)
	var st: Dictionary = state()
	var unlocked_map: Dictionary = st["unlocked"] as Dictionary
	if not unlocked_map.has(cat_id):
		return 0
	var e: Dictionary = unlocked_map[cat_id] as Dictionary
	var next_lvl: int = clampi(int(e.get("friendship", 1)) + delta, 1, MAX_FRIENDSHIP)
	e["friendship"] = next_lvl
	_write(st)
	return next_lvl


# --- Internals --------------------------------------------------------------------------------------

static func _first_locked_common_in(unlocked_map: Dictionary) -> String:
	for cat: Dictionary in CatCatalogScript.by_rarity(CatCatalogScript.Rarity.COMMON):
		var cid: String = str(cat["id"])
		if not unlocked_map.has(cid):
			return cid
	return ""


static func _defaults() -> Dictionary:
	return {
		"unlocked": {},
		"unseen": [],
		"golden_shards": 0,
		"golden_levels": [],
		"big_bed_levels": [],
		"chest_streaks": [],
	}


static func _clean_id_list(v: Variant, unlocked_map: Dictionary) -> Array:
	var out: Array = []
	if not (v is Array):
		return out
	for item: Variant in v as Array:
		var cid: String = str(item)
		if unlocked_map.has(cid) and not out.has(cid):
			out.append(cid)
	return out


static func _clean_int_list(v: Variant) -> Array:
	var out: Array = []
	if not (v is Array):
		return out
	for item: Variant in v as Array:
		var n: int = _as_int(item)
		if n > 0 and not out.has(n):
			out.append(n)
	out.sort()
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
