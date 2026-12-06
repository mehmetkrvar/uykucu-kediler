extends SceneTree
## Day 21: CatHouseCatalog & CatHouse core tests.
## Verifies all 80 items (2 rooms x 10 slots x 4 styles), EN/TR localization, fish purchases,
## equipping/unequipping, Bedroom unlocking (comfort, level, fish), hosting up to 6 album cats,
## moving between rooms, daily friendship growth & pair bonding, Comfort Score + style harmony,
## daily comfort bonus + weekly hint, and photo memory persistence.
## Uses a temporary save path; never touches the player's save.
## Run: godot --headless --path . --script res://tests/test_cat_house.gd

const CatalogScript = preload("res://scripts/core/cat_house_catalog.gd")
const CatHouseScript = preload("res://scripts/core/cat_house.gd")
const CatAlbumScript = preload("res://scripts/core/cat_album.gd")

const TEST_SAVE: String = "user://test_cat_house_save.json"

var _passed: int = 0
var _failed: int = 0
var _sm: Node = null
var _gs: Node = null
var _old_path: String = ""
var _old_locale: String = ""
var _old_fish: int = 100
var _old_hints: int = 3
var _old_level: int = 1


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_old_locale = TranslationServer.get_locale()
	_sm = root.get_node_or_null(^"SaveManager")
	_gs = root.get_node_or_null(^"GameState")
	if _gs != null:
		_old_fish = int(_gs.get("fish"))
		_old_hints = int(_gs.get("hints"))
		_old_level = int(_gs.get("current_level"))
	if _sm != null:
		_old_path = str(_sm.get("save_path"))
		_cleanup_temp_save()
		_sm.set("save_path", TEST_SAVE)
		_sm.call("load_data")

	_test_catalog_and_localization()
	_test_furniture_buy_and_equip()
	_test_bedroom_unlock_paths()
	_test_cat_hosting_friendship_and_bonding()
	_test_comfort_harmony_and_daily_bonus()
	_test_photo_memories()

	TranslationServer.set_locale(_old_locale)
	if _gs != null:
		_gs.set("fish", _old_fish)
		_gs.set("hints", _old_hints)
		_gs.set("current_level", _old_level)
	if _sm != null:
		var t: Variant = _sm.get("_debounce_timer")
		if t is Timer:
			(t as Timer).stop()
		_sm.set("save_path", _old_path)
		_sm.call("load_data")
	_cleanup_temp_save()

	print("Cat House core tests finished: %d passed, %d failed" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _reset_save(fish: int = 500, level: int = 1, hints: int = 3) -> void:
	_cleanup_temp_save()
	if _sm != null:
		_sm.call("load_data")
	if _gs != null:
		_gs.set("fish", fish)
		_gs.set("current_level", level)
		_gs.set("hints", hints)


func _cleanup_temp_save() -> void:
	for p: String in [TEST_SAVE, TEST_SAVE + ".bak", TEST_SAVE + ".tmp"]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))


func _test_catalog_and_localization() -> void:
	_check(CatalogScript.rooms().size() == 2, "Catalog has 2 rooms (Living Room & Bedroom)")
	_check(CatalogScript.SLOTS.size() == 10, "Each room has 10 furniture slots")
	_check(CatalogScript.total_item_count() == 80, "Catalog has 80 total items (2x10x4)")
	_check(CatalogScript.items_for_room(CatalogScript.ROOM_LIVING).size() == 40, "Living Room has 40 items")
	_check(CatalogScript.items_for_room(CatalogScript.ROOM_BEDROOM).size() == 40, "Bedroom has 40 items")

	var price_ok: bool = true
	for rid: String in CatalogScript.rooms():
		for item: Dictionary in CatalogScript.items_for_room(rid):
			var price: int = int(item["price"])
			var starter: bool = bool(item["starter"])
			if starter and price != 0:
				price_ok = false
			if not starter and (price < 150 or price > 2500):
				price_ok = false
			if int(item["comfort"]) <= 0:
				price_ok = false
	_check(price_ok, "All non-starter items cost 150-2500 fish and provide positive comfort")

	var keys: Array[String] = [
		"CAT_HOUSE", "HOUSE_ROOM_LIVING", "HOUSE_ROOM_BEDROOM",
		"HOUSE_SLOT_SOFA", "HOUSE_SLOT_BED", "HOUSE_SLOT_RUG", "HOUSE_SLOT_LAMP",
		"HOUSE_SLOT_CURTAIN", "HOUSE_SLOT_PLANT", "HOUSE_SLOT_CAT_BED",
		"HOUSE_SLOT_SCRATCHER", "HOUSE_SLOT_SHELF", "HOUSE_SLOT_PAINTING", "HOUSE_SLOT_TOY",
		"HOUSE_STYLE_0", "HOUSE_STYLE_1", "HOUSE_STYLE_2", "HOUSE_STYLE_3",
		"HOUSE_COMFORT_PILL", "HOUSE_COMFORT_TITLE", "HOUSE_HARMONY", "HOUSE_ITEM_COMFORT",
		"HOUSE_BONUS_TIER", "HOUSE_BONUS_WEEKLY_HINT", "HOUSE_CLAIM_BONUS",
		"HOUSE_NEED_COMFORT", "HOUSE_CLAIMED_TODAY", "HOUSE_PHOTO", "HOUSE_SNAP",
		"HOUSE_PHOTO_SAVED", "HOUSE_FILTER_NORMAL", "HOUSE_FILTER_WARM",
		"HOUSE_FILTER_POLAROID", "HOUSE_FILTER_BW", "HOUSE_FILTER_NIGHT",
		"HOUSE_LOCKED_SHORT", "HOUSE_BEDROOM_LOCK_TEXT", "HOUSE_UNLOCK_NOW",
		"HOUSE_TAB_FURNITURE", "HOUSE_TAB_CATS", "HOUSE_EQUIPPED", "HOUSE_EQUIP",
		"HOUSE_NO_CATS", "HOUSE_OPEN_ALBUM", "HOUSE_CAT_HERE", "HOUSE_CAT_FRIEND", "HOUSE_ROOM_FULL",
	]
	for loc: String in ["en", "tr"]:
		TranslationServer.set_locale(loc)
		var missing: Array[String] = []
		for k: String in keys:
			if tr(k) == k:
				missing.append(k)
		_check(missing.is_empty(), "All Cat House strings translated in '%s' (missing: %s)" % [loc, str(missing)])


func _test_furniture_buy_and_equip() -> void:
	_reset_save(500, 1)
	_check(CatHouseScript.is_room_unlocked(CatalogScript.ROOM_LIVING), "Living Room unlocked by default")
	_check(CatHouseScript.is_owned("living_room_sofa_0") and CatHouseScript.equipped_item("living_room", "sofa") == "living_room_sofa_0",
		"Starter Living Room sofa is owned and equipped")
	_check(CatHouseScript.comfort_score() == 20, "Starter Living Room comfort starts at 20 (got %d)" % CatHouseScript.comfort_score())

	# Buy plant_0 (150 fish).
	_check(CatHouseScript.buy_item("living_room_plant_0"), "Buying living_room_plant_0 succeeds")
	_check(int(_gs.get("fish")) == 350, "Fish reduced from 500 to 350")
	_check(CatHouseScript.is_owned("living_room_plant_0") and CatHouseScript.equipped_item("living_room", "plant") == "living_room_plant_0",
		"Purchased item is owned and auto-equipped")
	_check(not CatHouseScript.buy_item("living_room_plant_0"), "Cannot buy the same item twice")

	# Not enough fish -> fails safely.
	_check(not CatHouseScript.buy_item("living_room_sofa_3"), "Cannot buy the top sofa (1950 fish) with 350 fish")
	_check(int(_gs.get("fish")) == 350, "Failed purchase leaves fish unchanged")

	# Buy style 1 plant (300 fish) and swap back to style 0.
	_check(CatHouseScript.buy_item("living_room_plant_1"), "Buying style 1 plant succeeds")
	_check(CatHouseScript.equipped_item("living_room", "plant") == "living_room_plant_1", "Style 1 auto-equipped")
	_check(CatHouseScript.equip_item("living_room_plant_0"), "Can swap back to owned style 0")
	_check(CatHouseScript.equipped_item("living_room", "plant") == "living_room_plant_0", "Style 0 re-equipped")

	# Persistence across save reload.
	_sm.call("load_data")
	_check(CatHouseScript.is_owned("living_room_plant_1") and CatHouseScript.equipped_item("living_room", "plant") == "living_room_plant_0",
		"Owned and equipped furniture persists across reload")


func _test_bedroom_unlock_paths() -> void:
	# Path 1: locked on fresh save at level 1.
	_reset_save(100, 1)
	_check(not CatHouseScript.is_room_unlocked(CatalogScript.ROOM_BEDROOM), "Bedroom starts locked at level 1 / 20 comfort")
	_check(not CatHouseScript.can_buy_bedroom(), "Cannot buy Bedroom with only 100 fish")

	# Path 2: unlock via fish purchase.
	_gs.set("fish", 300)
	_check(CatHouseScript.can_buy_bedroom() and CatHouseScript.buy_bedroom(), "Buying Bedroom succeeds with 300 fish")
	_check(int(_gs.get("fish")) == 50, "Buying Bedroom spends 250 fish")
	_check(CatHouseScript.is_room_unlocked(CatalogScript.ROOM_BEDROOM), "Bedroom is now unlocked")
	_check(CatHouseScript.equipped_item(CatalogScript.ROOM_BEDROOM, "sofa") == "bedroom_sofa_0",
		"Unlocking Bedroom grants starter bed")

	# Path 3: unlock organically by reaching BEDROOM_UNLOCK_LEVEL.
	_reset_save(100, CatalogScript.BEDROOM_UNLOCK_LEVEL - 1)
	_check(not CatHouseScript.is_room_unlocked(CatalogScript.ROOM_BEDROOM), "Bedroom still locked one level before BEDROOM_UNLOCK_LEVEL")
	_reset_save(100, CatalogScript.BEDROOM_UNLOCK_LEVEL)
	_check(CatHouseScript.is_room_unlocked(CatalogScript.ROOM_BEDROOM), "Bedroom unlocks automatically at BEDROOM_UNLOCK_LEVEL")

	# Path 4: unlock organically by reaching Comfort >= 30 in Living Room.
	_reset_save(500, 1)
	CatHouseScript.buy_item("living_room_plant_0")   # 20 + 7 + 10 harmony (4 style-0 items!) = 37 >= 30
	_check(CatHouseScript.is_room_unlocked(CatalogScript.ROOM_BEDROOM), "Bedroom unlocks automatically at Comfort >= 30")


func _test_cat_hosting_friendship_and_bonding() -> void:
	_reset_save(500, CatalogScript.BEDROOM_UNLOCK_LEVEL)
	# Locked cat cannot be placed.
	_check(not CatHouseScript.place_cat(CatalogScript.ROOM_LIVING, "common_01"), "Locked album cat cannot be placed")

	# Unlock 7 cats.
	for i: int in range(1, 8):
		CatAlbumScript.unlock("common_%02d" % i, false)
	for i: int in range(1, 7):
		_check(CatHouseScript.place_cat(CatalogScript.ROOM_LIVING, "common_%02d" % i),
			"Placing unlocked cat %d succeeds" % i)
	_check(CatHouseScript.room_cats(CatalogScript.ROOM_LIVING).size() == 6, "Living Room hosts 6 cats")
	_check(not CatHouseScript.place_cat(CatalogScript.ROOM_LIVING, "common_07"),
		"7th cat rejected when Living Room is at max 6")

	# Moving a cat to Bedroom removes it from Living Room.
	_check(CatHouseScript.place_cat(CatalogScript.ROOM_BEDROOM, "common_01"), "Moving common_01 to Bedroom succeeds")
	_check(CatHouseScript.cat_room("common_01") == CatalogScript.ROOM_BEDROOM, "common_01 is now in Bedroom")
	_check(CatHouseScript.room_cats(CatalogScript.ROOM_LIVING).size() == 5, "Living Room now has 5 cats")
	_check(CatHouseScript.remove_cat("common_01") and CatHouseScript.cat_room("common_01").is_empty(),
		"remove_cat removes common_01 cleanly")

	# Daily visit grows friendship once per date and builds pair bonds in 2 days.
	var v1: Dictionary = CatHouseScript.on_daily_visit("2026-12-06")
	_check(bool(v1["visited_today"]) and int(v1["cats_grown"]) == 5, "First daily visit grows all 5 hosted cats")
	_check(CatAlbumScript.friendship_level("common_02") == 2, "common_02 friendship grew to 2")
	_check(CatHouseScript.pair_days("common_02", "common_03") == 1 and not CatHouseScript.are_bonded("common_02", "common_03"),
		"Pair days = 1 after day 1 (not bonded yet)")

	var v_dup: Dictionary = CatHouseScript.on_daily_visit("2026-12-06")
	_check(not bool(v_dup["visited_today"]), "Second visit same day is idempotent")

	var v2: Dictionary = CatHouseScript.on_daily_visit("2026-12-07")
	_check(bool(v2["visited_today"]) and CatHouseScript.are_bonded("common_02", "common_03"),
		"After 2 shared days common_02 and common_03 are bonded")


func _test_comfort_harmony_and_daily_bonus() -> void:
	_reset_save(50000, CatalogScript.BEDROOM_UNLOCK_LEVEL, 3)
	_check(CatHouseScript.room_harmony_bonus(CatalogScript.ROOM_LIVING) == 0, "3 starter items have 0 harmony bonus")
	CatHouseScript.buy_item("living_room_plant_0")
	_check(CatHouseScript.room_harmony_bonus(CatalogScript.ROOM_LIVING) == CatHouseScript.HARMONY_TIER1_BONUS,
		"4 matching style items grant +10 harmony bonus")

	# Equip 8 style-3 luxury items in Living Room to hit 250+ comfort & tier-2 harmony.
	for slot: String in ["sofa", "rug", "lamp", "curtain", "plant", "cat_bed", "scratcher", "shelf"]:
		CatHouseScript.buy_item(CatalogScript.item_id_for(CatalogScript.ROOM_LIVING, slot, 3))
	_check(CatHouseScript.room_harmony_bonus(CatalogScript.ROOM_LIVING) == CatHouseScript.HARMONY_TIER2_BONUS,
		"7 matching style items grant +25 harmony bonus")
	var score: int = CatHouseScript.comfort_score()
	_check(score >= 250, "High-style room reaches 250+ comfort (got %d)" % score)
	_check(CatHouseScript.daily_bonus_fish(score) == 20 and CatHouseScript.weekly_bonus_hint_eligible(score),
		"250+ comfort grants +20 daily fish and weekly hint eligibility")

	var fish_before: int = int(_gs.get("fish"))
	var hints_before: int = int(_gs.get("hints"))
	var claim1: Dictionary = CatHouseScript.claim_daily_bonus("2026-12-07")
	_check(bool(claim1["claimed"]) and int(claim1["fish"]) == 20 and bool(claim1["hint"]),
		"First daily claim pays +20 fish and +1 weekly hint")
	_check(int(_gs.get("fish")) == fish_before + 20 and int(_gs.get("hints")) == hints_before + 1,
		"GameState fish and hints incremented")
	_check(not CatHouseScript.can_claim_daily_bonus("2026-12-07"), "Cannot claim twice on same day")

	# Next day in same week: pays fish again, does NOT pay a second weekly hint.
	var claim2: Dictionary = CatHouseScript.claim_daily_bonus("2026-12-08")
	_check(bool(claim2["claimed"]) and int(claim2["fish"]) == 20 and not bool(claim2["hint"]),
		"Next day in same week pays fish only (no duplicate weekly hint)")


func _test_photo_memories() -> void:
	_reset_save(500, 1)
	_check(CatHouseScript.saved_photos().is_empty(), "Fresh save has no saved photos")
	CatHouseScript.record_photo("house_living_room_1.png", CatalogScript.ROOM_LIVING, "polaroid", "2026-12-06")
	var list: Array[Dictionary] = CatHouseScript.saved_photos()
	_check(list.size() == 1 and str(list[0]["filter"]) == "polaroid", "Recorded photo persists in CatHouse")


func _check(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		print("FAIL: " + label)
