class_name CatHouse
extends RefCounted

## Day 21 (design 10.1-10.5, 9.6): persistent Cat House state, furniture buying & equipping,
## room unlocking, album cat hosting (up to 6 per room), daily friendship growth & pair bonding,
## Comfort Score + style harmony, daily comfort bonuses, and saved Photo Mode memories.
## Stored on SaveManager under SAVE_KEY ("cat_house").

const CatalogScript = preload("res://scripts/core/cat_house_catalog.gd")
const CatAlbumScript = preload("res://scripts/core/cat_album.gd")

const SAVE_KEY: String = "cat_house"
const MAX_CATS_PER_ROOM: int = 6
const BOND_DAYS_TARGET: int = 2
const PHOTOS_DIR: String = "user://cat_house_photos/"
const PHOTOS_MAX: int = 24
const CAT_BASE_COMFORT: int = 4
const HARMONY_TIER1_COUNT: int = 4
const HARMONY_TIER1_BONUS: int = 10
const HARMONY_TIER2_COUNT: int = 7
const HARMONY_TIER2_BONUS: int = 25

## Comfort thresholds -> daily fish bonus (design 10.5). Comfort >= 250 also unlocks 1 free weekly hint.
const COMFORT_THRESHOLDS: Array[int] = [30, 80, 150, 250]
const COMFORT_DAILY_FISH: Array[int] = [5, 10, 15, 20]
const WEEKLY_HINT_COMFORT: int = 250


## Deep copy of the "cat_house" save dictionary with defaults and starter pieces ensured.
static func state() -> Dictionary:
	var out: Dictionary = _defaults()
	var sm: Node = _save_manager()
	if sm != null and sm.has_method("get_value"):
		var raw_v: Variant = sm.call("get_value", SAVE_KEY, {})
		if raw_v is Dictionary:
			var raw: Dictionary = raw_v as Dictionary
			var rooms_arr: Array = out["unlocked_rooms"] as Array
			if raw.get("unlocked_rooms", null) is Array:
				for r_v: Variant in raw["unlocked_rooms"] as Array:
					var rid: String = str(r_v)
					if CatalogScript.ROOM_ORDER.has(rid) and not rooms_arr.has(rid):
						rooms_arr.append(rid)

			var owned_arr: Array = out["owned"] as Array
			if raw.get("owned", null) is Array:
				for item_v: Variant in raw["owned"] as Array:
					var iid: String = str(item_v)
					if CatalogScript.has_item(iid) and not owned_arr.has(iid):
						owned_arr.append(iid)

			if raw.get("equipped", null) is Dictionary:
				var eq_raw: Dictionary = raw["equipped"] as Dictionary
				var eq_out: Dictionary = out["equipped"] as Dictionary
				for rid: String in CatalogScript.ROOM_ORDER:
					if not eq_raw.has(rid) or not (eq_raw[rid] is Dictionary):
						continue
					var room_eq: Dictionary = {}
					var src_room: Dictionary = eq_raw[rid] as Dictionary
					for slot_v: Variant in src_room.keys():
						var slot: String = str(slot_v)
						var iid: String = str(src_room[slot_v])
						if CatalogScript.SLOTS.has(slot) and owned_arr.has(iid):
							var item: Dictionary = CatalogScript.get_item(iid)
							if str(item.get("room_id", "")) == rid and str(item.get("slot", "")) == slot:
								room_eq[slot] = iid
					eq_out[rid] = room_eq

			if raw.get("cats", null) is Dictionary:
				var cats_raw: Dictionary = raw["cats"] as Dictionary
				var cats_out: Dictionary = out["cats"] as Dictionary
				var seen_cats: Dictionary = {}
				for rid: String in CatalogScript.ROOM_ORDER:
					var list: Array = []
					if cats_raw.has(rid) and cats_raw[rid] is Array:
						for cid_v: Variant in cats_raw[rid] as Array:
							var cid: String = str(cid_v)
							if list.size() >= MAX_CATS_PER_ROOM:
								break
							if CatAlbumScript.is_unlocked(cid) and not seen_cats.has(cid):
								list.append(cid)
								seen_cats[cid] = true
					cats_out[rid] = list

			out["last_visit_date"] = str(raw.get("last_visit_date", ""))
			out["last_bonus_date"] = str(raw.get("last_bonus_date", ""))
			out["last_hint_week"] = str(raw.get("last_hint_week", ""))

			if raw.get("pair_days", null) is Dictionary:
				var pd_out: Dictionary = {}
				var pd_raw: Dictionary = raw["pair_days"] as Dictionary
				for k: Variant in pd_raw.keys():
					var days: int = _as_int(pd_raw[k])
					if days > 0:
						pd_out[str(k)] = days
				out["pair_days"] = pd_out

			if raw.get("photos", null) is Array:
				var photos_out: Array = []
				for ph_v: Variant in raw["photos"] as Array:
					if ph_v is Dictionary:
						var ph: Dictionary = ph_v as Dictionary
						photos_out.append({
							"file": str(ph.get("file", "")),
							"room": str(ph.get("room", CatalogScript.ROOM_LIVING)),
							"filter": str(ph.get("filter", "normal")),
							"date": str(ph.get("date", "")),
						})
				while photos_out.size() > PHOTOS_MAX:
					photos_out.remove_at(0)
				out["photos"] = photos_out

	# Bedroom starter bed is auto-owned once Bedroom is unlocked.
	if (out["unlocked_rooms"] as Array).has(CatalogScript.ROOM_BEDROOM):
		var owned_list: Array = out["owned"] as Array
		if not owned_list.has("bedroom_sofa_0"):
			owned_list.append("bedroom_sofa_0")
		var bed_eq: Dictionary = (out["equipped"] as Dictionary)[CatalogScript.ROOM_BEDROOM] as Dictionary
		if not bed_eq.has("sofa"):
			bed_eq["sofa"] = "bedroom_sofa_0"
	return out


# --- Room unlocking ---------------------------------------------------------------------------------

static func is_room_unlocked(room_id: String) -> bool:
	if room_id == CatalogScript.ROOM_LIVING:
		return true
	if room_id != CatalogScript.ROOM_BEDROOM:
		return false
	var st: Dictionary = state()
	if (st["unlocked_rooms"] as Array).has(CatalogScript.ROOM_BEDROOM):
		return true
	if _room_comfort_in(st, CatalogScript.ROOM_LIVING) >= CatalogScript.BEDROOM_UNLOCK_COMFORT:
		return true
	if _current_level() >= CatalogScript.BEDROOM_UNLOCK_LEVEL:
		return true
	return false


## Ensures Bedroom's unlocked flag and starter bed are written if unlocked organically by comfort/level.
static func sync_room_unlocks() -> void:
	var st: Dictionary = state()
	var rooms_arr: Array = st["unlocked_rooms"] as Array
	if rooms_arr.has(CatalogScript.ROOM_BEDROOM):
		return
	if is_room_unlocked(CatalogScript.ROOM_BEDROOM):
		_grant_bedroom(st)
		_write(st)


static func can_buy_bedroom() -> bool:
	if is_room_unlocked(CatalogScript.ROOM_BEDROOM):
		return false
	return _current_fish() >= CatalogScript.BEDROOM_UNLOCK_PRICE


static func buy_bedroom() -> bool:
	if is_room_unlocked(CatalogScript.ROOM_BEDROOM):
		return false
	var gs: Node = _game_state()
	if gs == null or not gs.has_method("spend_fish"):
		return false
	if not bool(gs.call("spend_fish", CatalogScript.BEDROOM_UNLOCK_PRICE)):
		return false
	var st: Dictionary = state()
	_grant_bedroom(st)
	_write(st)
	return true


static func _grant_bedroom(st: Dictionary) -> void:
	var rooms_arr: Array = st["unlocked_rooms"] as Array
	if not rooms_arr.has(CatalogScript.ROOM_BEDROOM):
		rooms_arr.append(CatalogScript.ROOM_BEDROOM)
	var owned_arr: Array = st["owned"] as Array
	if not owned_arr.has("bedroom_sofa_0"):
		owned_arr.append("bedroom_sofa_0")
	var bed_eq: Dictionary = (st["equipped"] as Dictionary)[CatalogScript.ROOM_BEDROOM] as Dictionary
	if not bed_eq.has("sofa"):
		bed_eq["sofa"] = "bedroom_sofa_0"


# --- Furniture ownership & equipping ----------------------------------------------------------------

static func is_owned(item_id: String) -> bool:
	var st: Dictionary = state()
	if item_id == "bedroom_sofa_0" and is_room_unlocked(CatalogScript.ROOM_BEDROOM):
		return true
	return (st["owned"] as Array).has(item_id)


static func equipped_for_room(room_id: String) -> Dictionary:
	var st: Dictionary = state()
	var eq: Dictionary = st["equipped"] as Dictionary
	var out: Dictionary = (eq.get(room_id, {}) as Dictionary).duplicate()
	if room_id == CatalogScript.ROOM_BEDROOM and is_room_unlocked(CatalogScript.ROOM_BEDROOM) and not out.has("sofa"):
		out["sofa"] = "bedroom_sofa_0"
	return out


static func equipped_item(room_id: String, slot: String) -> String:
	return str(equipped_for_room(room_id).get(slot, ""))


## Buys an unowned furniture item with fish and equips it into its room slot immediately.
static func buy_item(item_id: String) -> bool:
	var item: Dictionary = CatalogScript.get_item(item_id)
	if item.is_empty():
		return false
	var rid: String = str(item["room_id"])
	if not is_room_unlocked(rid):
		return false
	if is_owned(item_id):
		return false
	var price: int = int(item["price"])
	if price > 0:
		var gs: Node = _game_state()
		if gs == null or not gs.has_method("spend_fish"):
			return false
		if not bool(gs.call("spend_fish", price)):
			return false
	var st: Dictionary = state()
	if rid == CatalogScript.ROOM_BEDROOM:
		_grant_bedroom(st)
	var owned_arr: Array = st["owned"] as Array
	if not owned_arr.has(item_id):
		owned_arr.append(item_id)
	var room_eq: Dictionary = (st["equipped"] as Dictionary)[rid] as Dictionary
	room_eq[str(item["slot"])] = item_id
	_write(st)
	DailyQuests.record_house_item_bought()
	return true


static func equip_item(item_id: String) -> bool:
	var item: Dictionary = CatalogScript.get_item(item_id)
	if item.is_empty():
		return false
	var rid: String = str(item["room_id"])
	if not is_room_unlocked(rid) or not is_owned(item_id):
		return false
	var st: Dictionary = state()
	if rid == CatalogScript.ROOM_BEDROOM:
		_grant_bedroom(st)
	var room_eq: Dictionary = (st["equipped"] as Dictionary)[rid] as Dictionary
	room_eq[str(item["slot"])] = item_id
	_write(st)
	return true


static func unequip_slot(room_id: String, slot: String) -> void:
	if not CatalogScript.ROOM_ORDER.has(room_id) or not CatalogScript.SLOTS.has(slot):
		return
	var st: Dictionary = state()
	var room_eq: Dictionary = (st["equipped"] as Dictionary)[room_id] as Dictionary
	if room_eq.has(slot):
		room_eq.erase(slot)
		_write(st)


# --- Hosted cats, friendship & pair bonding (design 9.6, 10.3) --------------------------------------

static func room_cats(room_id: String) -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	if not CatalogScript.ROOM_ORDER.has(room_id):
		return out
	var cats_map: Dictionary = state()["cats"] as Dictionary
	for cid: Variant in (cats_map.get(room_id, []) as Array):
		out.append(str(cid))
	return out


static func cat_room(cat_id: String) -> String:
	var cats_map: Dictionary = state()["cats"] as Dictionary
	for rid: String in CatalogScript.ROOM_ORDER:
		if (cats_map.get(rid, []) as Array).has(cat_id):
			return rid
	return ""


## Places an unlocked album cat into room_id (up to MAX_CATS_PER_ROOM). Moves it if hosted elsewhere.
static func place_cat(room_id: String, cat_id: String) -> bool:
	if not CatalogScript.ROOM_ORDER.has(room_id) or not is_room_unlocked(room_id):
		return false
	if not CatAlbumScript.is_unlocked(cat_id):
		return false
	var st: Dictionary = state()
	if room_id == CatalogScript.ROOM_BEDROOM:
		_grant_bedroom(st)
	var cats_map: Dictionary = st["cats"] as Dictionary
	var target: Array = cats_map[room_id] as Array
	if target.has(cat_id):
		return true
	if target.size() >= MAX_CATS_PER_ROOM:
		return false
	# Remove from any other room first so a cat never appears in two rooms at once.
	for other_rid: String in CatalogScript.ROOM_ORDER:
		if other_rid != room_id:
			var other_list: Array = cats_map[other_rid] as Array
			if other_list.has(cat_id):
				other_list.erase(cat_id)
	target.append(cat_id)
	_write(st)
	return true


static func remove_cat(cat_id: String) -> bool:
	var st: Dictionary = state()
	var cats_map: Dictionary = st["cats"] as Dictionary
	var removed: bool = false
	for rid: String in CatalogScript.ROOM_ORDER:
		var list: Array = cats_map[rid] as Array
		if list.has(cat_id):
			list.erase(cat_id)
			removed = true
	if removed:
		_write(st)
	return removed


## Once per local calendar day: visiting the Cat House grows hosted cats' friendship (+1 up to 5)
## and increases pair_days for every pair of cats sharing a room.
static func on_daily_visit(today: String = "") -> Dictionary:
	var date: String = today if not today.is_empty() else DailyPuzzle.today()
	var st: Dictionary = state()
	var result: Dictionary = {"visited_today": false, "cats_grown": 0, "bonded_pairs": []}
	if date.is_empty() or str(st["last_visit_date"]) == date:
		return result
	var cats_map: Dictionary = st["cats"] as Dictionary
	var total_hosted: int = 0
	for rid: String in CatalogScript.ROOM_ORDER:
		total_hosted += (cats_map[rid] as Array).size()
	if total_hosted == 0:
		return result

	st["last_visit_date"] = date
	var grown: int = 0
	var pair_map: Dictionary = st["pair_days"] as Dictionary
	var bonded: Array = []
	for rid: String in CatalogScript.ROOM_ORDER:
		var list: Array = cats_map[rid] as Array
		for cid_v: Variant in list:
			var cid: String = str(cid_v)
			var before_f: int = CatAlbumScript.friendship_level(cid)
			var after_f: int = CatAlbumScript.add_friendship(cid, 1)
			if after_f > before_f:
				grown += 1
		for i: int in range(list.size()):
			for j: int in range(i + 1, list.size()):
				var pkey: String = _pair_key(str(list[i]), str(list[j]))
				var next_days: int = _as_int(pair_map.get(pkey, 0)) + 1
				pair_map[pkey] = next_days
				if next_days >= BOND_DAYS_TARGET:
					bonded.append(pkey)
	_write(st)
	result["visited_today"] = true
	result["cats_grown"] = grown
	result["bonded_pairs"] = bonded
	return result


static func pair_days(cat_a: String, cat_b: String) -> int:
	if cat_a == cat_b or cat_a.is_empty() or cat_b.is_empty():
		return 0
	var pair_map: Dictionary = state()["pair_days"] as Dictionary
	return _as_int(pair_map.get(_pair_key(cat_a, cat_b), 0))


static func are_bonded(cat_a: String, cat_b: String) -> bool:
	return pair_days(cat_a, cat_b) >= BOND_DAYS_TARGET


static func _pair_key(a: String, b: String) -> String:
	return "%s|%s" % [a, b] if a <= b else "%s|%s" % [b, a]


# --- Comfort Score & Daily Bonus (design 10.5) ------------------------------------------------------

static func room_harmony_bonus(room_id: String) -> int:
	return _room_harmony_in(state(), room_id)


static func room_comfort(room_id: String) -> int:
	return _room_comfort_in(state(), room_id)


static func comfort_score() -> int:
	var st: Dictionary = state()
	var total: int = _room_comfort_in(st, CatalogScript.ROOM_LIVING)
	if is_room_unlocked(CatalogScript.ROOM_BEDROOM):
		total += _room_comfort_in(st, CatalogScript.ROOM_BEDROOM)
	return total


static func _room_harmony_in(st: Dictionary, room_id: String) -> int:
	var eq: Dictionary = (st["equipped"] as Dictionary).get(room_id, {}) as Dictionary
	var style_counts: PackedInt32Array = PackedInt32Array([0, 0, 0, 0])
	for slot_v: Variant in eq.keys():
		var item: Dictionary = CatalogScript.get_item(str(eq[slot_v]))
		if not item.is_empty():
			var s_idx: int = clampi(int(item["style"]), 0, 3)
			style_counts[s_idx] += 1
	var max_same: int = 0
	for c: int in style_counts:
		max_same = maxi(max_same, c)
	if max_same >= HARMONY_TIER2_COUNT:
		return HARMONY_TIER2_BONUS
	if max_same >= HARMONY_TIER1_COUNT:
		return HARMONY_TIER1_BONUS
	return 0


static func _room_comfort_in(st: Dictionary, room_id: String) -> int:
	var total: int = 0
	var eq: Dictionary = (st["equipped"] as Dictionary).get(room_id, {}) as Dictionary
	for slot_v: Variant in eq.keys():
		var item: Dictionary = CatalogScript.get_item(str(eq[slot_v]))
		if not item.is_empty():
			total += int(item["comfort"])
	total += _room_harmony_in(st, room_id)
	var cats_list: Array = (st["cats"] as Dictionary).get(room_id, []) as Array
	for cid_v: Variant in cats_list:
		var cid: String = str(cid_v)
		total += CAT_BASE_COMFORT + maxi(0, CatAlbumScript.friendship_level(cid) - 1)
	return total


static func daily_bonus_fish(comfort: int = -1) -> int:
	var c: int = comfort if comfort >= 0 else comfort_score()
	var bonus: int = 0
	for i: int in range(COMFORT_THRESHOLDS.size()):
		if c >= COMFORT_THRESHOLDS[i]:
			bonus = COMFORT_DAILY_FISH[i]
	return bonus


static func weekly_bonus_hint_eligible(comfort: int = -1) -> bool:
	var c: int = comfort if comfort >= 0 else comfort_score()
	return c >= WEEKLY_HINT_COMFORT


static func can_claim_daily_bonus(today: String = "") -> bool:
	var date: String = today if not today.is_empty() else DailyPuzzle.today()
	if date.is_empty():
		return false
	if daily_bonus_fish() <= 0:
		return false
	return str(state()["last_bonus_date"]) != date


## Claims the personal daily Comfort Bonus once per day (+5..+20 fish, plus 1 weekly hint at 250+).
static func claim_daily_bonus(today: String = "") -> Dictionary:
	var date: String = today if not today.is_empty() else DailyPuzzle.today()
	var out: Dictionary = {"claimed": false, "fish": 0, "hint": false}
	if not can_claim_daily_bonus(date):
		return out
	var c: int = comfort_score()
	var fish_bonus: int = daily_bonus_fish(c)
	var st: Dictionary = state()
	st["last_bonus_date"] = date
	var grant_hint: bool = false
	if weekly_bonus_hint_eligible(c):
		var week_key: String = DailyPuzzle.week_monday(date)
		if not week_key.is_empty() and str(st["last_hint_week"]) != week_key:
			st["last_hint_week"] = week_key
			grant_hint = true
	_write(st)

	var gs: Node = _game_state()
	if gs != null:
		if fish_bonus > 0 and gs.has_method("add_fish"):
			gs.call("add_fish", fish_bonus)
		if grant_hint and gs.has_method("add_hints"):
			gs.call("add_hints", 1)
	out["claimed"] = true
	out["fish"] = fish_bonus
	out["hint"] = grant_hint
	return out


# --- Photo Mode memories (design 10.4) --------------------------------------------------------------

static func record_photo(filename: String, room_id: String, filter_name: String, date: String = "") -> void:
	var st: Dictionary = state()
	var photos: Array = st["photos"] as Array
	photos.append({
		"file": filename,
		"room": room_id,
		"filter": filter_name,
		"date": date if not date.is_empty() else DailyPuzzle.today(),
	})
	while photos.size() > PHOTOS_MAX:
		photos.remove_at(0)
	_write(st)


static func saved_photos() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for ph: Variant in state()["photos"] as Array:
		if ph is Dictionary:
			out.append((ph as Dictionary).duplicate())
	return out


# --- Internals --------------------------------------------------------------------------------------

static func _defaults() -> Dictionary:
	var owned: Array = []
	for iid: String in CatalogScript.starter_owned():
		owned.append(iid)
	return {
		"unlocked_rooms": [CatalogScript.ROOM_LIVING],
		"owned": owned,
		"equipped": {
			CatalogScript.ROOM_LIVING: CatalogScript.starter_equipped(CatalogScript.ROOM_LIVING),
			CatalogScript.ROOM_BEDROOM: {},
		},
		"cats": {
			CatalogScript.ROOM_LIVING: [],
			CatalogScript.ROOM_BEDROOM: [],
		},
		"last_visit_date": "",
		"pair_days": {},
		"last_bonus_date": "",
		"last_hint_week": "",
		"photos": [],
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


static func _current_level() -> int:
	var gs: Node = _game_state()
	if gs != null:
		return int(gs.get("current_level"))
	return 1


static func _current_fish() -> int:
	var gs: Node = _game_state()
	if gs != null:
		return int(gs.get("fish"))
	return 0
