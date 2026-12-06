extends SceneTree
## Day 20: CatCatalog & CatAlbum core tests.
## Verifies the 40-cat catalog (rarities, unique ids, valid looks, EN/TR localization),
## persistent album save/load, SignatureCats backwards-compatible sync, Big Bed and weekly
## chest unlocks, Golden Guest determinism & shards, Golden Fur craft, Legendary shard unlock,
## friendship progression, and Secret/Legendary milestones.
## Uses a temporary save path; never touches the player's save.
## Run: godot --headless --path . --script res://tests/test_album.gd

const CatCatalogScript = preload("res://scripts/core/cat_catalog.gd")
const CatAlbumScript = preload("res://scripts/core/cat_album.gd")
const SignatureCatsScript = preload("res://scripts/core/signature_cats.gd")

const TEST_SAVE: String = "user://test_album_save.json"

var _passed: int = 0
var _failed: int = 0
var _sm: Node = null
var _old_path: String = ""
var _old_locale: String = ""


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_old_locale = TranslationServer.get_locale()
	_sm = root.get_node_or_null(^"SaveManager")
	if _sm != null:
		_old_path = str(_sm.get("save_path"))
		_cleanup_temp_save()
		_sm.set("save_path", TEST_SAVE)
		_sm.call("load_data")

	_test_catalog_integrity()
	_test_catalog_localization()
	_test_album_unlocks_and_sync()
	_test_big_bed_and_weekly_chest()
	_test_golden_guest_and_crafting()
	_test_milestones_and_friendship()

	TranslationServer.set_locale(_old_locale)
	if _sm != null:
		var t: Variant = _sm.get("_debounce_timer")
		if t is Timer:
			(t as Timer).stop()
		_sm.set("save_path", _old_path)
		_sm.call("load_data")
	_cleanup_temp_save()

	print("Album core tests finished: %d passed, %d failed" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _reset_save() -> void:
	_cleanup_temp_save()
	if _sm != null:
		_sm.call("load_data")


func _cleanup_temp_save() -> void:
	for p: String in [TEST_SAVE, TEST_SAVE + ".bak", TEST_SAVE + ".tmp"]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))


func _test_catalog_integrity() -> void:
	var all_cats: Array[Dictionary] = CatCatalogScript.all()
	_check(all_cats.size() == CatCatalogScript.TOTAL_COUNT and all_cats.size() == 40,
		"CatCatalog contains exactly 40 cats (got %d)" % all_cats.size())
	_check(CatCatalogScript.count_by_rarity(CatCatalogScript.Rarity.COMMON) == 27, "27 Common cats")
	_check(CatCatalogScript.count_by_rarity(CatCatalogScript.Rarity.RARE) == 9, "9 Rare cats (rooms 1-9)")
	_check(CatCatalogScript.count_by_rarity(CatCatalogScript.Rarity.LEGENDARY) == 2, "2 Legendary cats")
	_check(CatCatalogScript.count_by_rarity(CatCatalogScript.Rarity.SECRET) == 2, "2 Secret cats")

	var seen_ids: Dictionary = {}
	var looks_ok: bool = true
	var numbers_ok: bool = true
	var personalities_ok: bool = true
	for i: int in range(all_cats.size()):
		var c: Dictionary = all_cats[i]
		var cid: String = str(c["id"])
		if seen_ids.has(cid):
			looks_ok = false
		seen_ids[cid] = true
		if int(c["number"]) != i + 1:
			numbers_ok = false
		if not CatCatalogScript.PERSONALITIES.has(c["personality"]):
			personalities_ok = false
		var lk: Dictionary = CatCatalogScript.look(cid, false)
		var g_lk: Dictionary = CatCatalogScript.look(cid, true)
		if not (lk.get("fur") is Color and lk.get("eyes") is Array and (lk["eyes"] as Array).size() == 2):
			looks_ok = false
		if not (bool(g_lk.get("golden", false)) and g_lk.get("fur") is Color):
			looks_ok = false

	_check(seen_ids.size() == 40, "All 40 cat ids are unique")
	_check(numbers_ok, "Cat numbers are sequential 1..40")
	_check(personalities_ok, "Every cat has a valid personality from the 7-personality list")
	_check(looks_ok, "Every cat has valid normal and golden look descriptors")

	for r_idx: int in range(9):
		var rid: String = CatCatalogScript.rare_id_for_room(r_idx)
		var r_cat: Dictionary = CatCatalogScript.get_cat(rid)
		_check(not r_cat.is_empty() and str(r_cat["name_key"]) == SignatureCatsScript.name_key(r_idx),
			"Rare cat %s matches SignatureCats room %d name key" % [rid, r_idx])
	_check(CatCatalogScript.rare_id_for_room(9).is_empty(), "Rooms beyond 8 have no v1.0 album rare id yet")
	_check(CatCatalogScript.get_cat("nonexistent").is_empty(), "Unknown cat id returns empty dict")


func _test_catalog_localization() -> void:
	var ui_keys: Array[String] = [
		"ALBUM_TITLE", "ALBUM_PROGRESS", "ALBUM_ALL", "ALBUM_RARITY_COMMON", "ALBUM_RARITY_RARE",
		"ALBUM_RARITY_LEGENDARY", "ALBUM_RARITY_SECRET", "ALBUM_SECRET_NAME", "ALBUM_BREED",
		"ALBUM_ROOM", "ALBUM_ROOM_ANY", "ALBUM_PERSONALITY", "ALBUM_SPOT", "ALBUM_FACT",
		"ALBUM_FRIENDSHIP", "ALBUM_TAP_NAP", "ALBUM_GOLDEN_ACTIVE", "ALBUM_GOLDEN_CRAFT",
		"ALBUM_SHARDS", "ALBUM_GOLDEN_SHARD", "ALBUM_UNLOCK_LEGEND",
		"ALBUM_SRC_COMMON", "ALBUM_SRC_RARE", "ALBUM_SRC_LEGEND", "ALBUM_SRC_SECRET",
	]
	for loc: String in ["en", "tr"]:
		TranslationServer.set_locale(loc)
		var missing: Array[String] = []
		for k: String in ui_keys:
			if tr(k) == k:
				missing.append(k)
		for p: StringName in CatCatalogScript.PERSONALITIES:
			var pk: String = CatCatalogScript.personality_key(p)
			var dk: String = CatCatalogScript.personality_desc_key(p)
			if tr(pk) == pk:
				missing.append(pk)
			if tr(dk) == dk:
				missing.append(dk)
		for c: Dictionary in CatCatalogScript.all():
			for field: String in ["name_key", "breed_key", "spot_key", "fact_key", "source_key"]:
				var key: String = str(c[field])
				if tr(key) == key:
					missing.append(key)
		_check(missing.is_empty(), "All album strings translated in '%s' (missing: %s)" % [loc, str(missing)])


func _test_album_unlocks_and_sync() -> void:
	_reset_save()
	_check(CatAlbumScript.unlocked_count() == 0, "Fresh album starts with 0 unlocked cats")
	_check(not CatAlbumScript.has_unseen(), "Fresh album has no unseen cats")

	_check(CatAlbumScript.unlock("common_01", true), "Unlocking common_01 returns true first time")
	_check(not CatAlbumScript.unlock("common_01", true), "Unlocking common_01 again is idempotent (false)")
	_check(CatAlbumScript.is_unlocked("common_01"), "common_01 is unlocked")
	_check(CatAlbumScript.has_unseen() and CatAlbumScript.unseen_ids().has("common_01"), "common_01 marked unseen")
	CatAlbumScript.mark_seen("common_01")
	_check(not CatAlbumScript.has_unseen(), "mark_seen clears unseen flag")

	# Backwards-compatible sync with Day 16 SignatureCats.
	SignatureCatsScript.mark_won(0)   # Pamuk -> rare_01
	SignatureCatsScript.mark_won(7)   # Van Cat -> rare_08
	_check(CatAlbumScript.is_unlocked("rare_01") and CatAlbumScript.is_unlocked("rare_08"),
		"SignatureCats.won_rooms() automatically appear unlocked in CatAlbum")
	_check(CatAlbumScript.unlocked_count() == 3, "Unlocked count includes merged signature cats (3)")
	_check(CatAlbumScript.unlocked_count_by_rarity(CatCatalogScript.Rarity.RARE) == 2, "Rare unlocked count is 2")

	# Reload from disk and verify persistence.
	_sm.call("flush")
	_sm.call("load_data")
	_check(CatAlbumScript.is_unlocked("common_01") and CatAlbumScript.is_unlocked("rare_01"),
		"Album state persists across SaveManager.load_data()")


func _test_big_bed_and_weekly_chest() -> void:
	_reset_save()
	var c1: String = CatAlbumScript.unlock_for_big_bed(10)
	_check(c1 == "common_01", "Big Bed level 10 unlocks common_01 (got '%s')" % c1)
	var dup: String = CatAlbumScript.unlock_for_big_bed(10)
	_check(dup.is_empty(), "Same Big Bed level 10 does not grant a second cat")
	var c2: String = CatAlbumScript.unlock_for_big_bed(20)
	_check(c2 == "common_02", "Big Bed level 20 unlocks common_02 (got '%s')" % c2)

	var w1: String = CatAlbumScript.unlock_for_weekly_chest(7)
	_check(w1 == "common_03", "Weekly chest streak 7 unlocks common_03 (got '%s')" % w1)
	var w_dup: String = CatAlbumScript.unlock_for_weekly_chest(7)
	_check(w_dup.is_empty(), "Same weekly chest streak 7 does not grant twice")
	_check(CatAlbumScript.unlock_for_weekly_chest(5).is_empty(), "Non-multiple-of-7 streak grants no chest cat")
	_check(CatAlbumScript.unlocked_count_by_rarity(CatCatalogScript.Rarity.COMMON) == 3, "3 Common cats unlocked")


func _test_golden_guest_and_crafting() -> void:
	_reset_save()
	_check(not CatAlbumScript.is_golden_guest_level(10), "Level 10 is not a golden guest level")
	_check(CatAlbumScript.is_golden_guest_level(15), "Level 15 is a golden guest level")
	_check(CatAlbumScript.is_golden_guest_level(30), "Level 30 is a golden guest level")
	_check(not CatAlbumScript.is_golden_guest_level(150), "Level 150 (Room Finale) is not a golden guest level")

	var lvl: LevelData = LevelData.from_dict({
		"id": "lvl_15", "width": 3, "height": 3, "tier": 1,
		"rows": ["...", "...", "..."],
		"cats": [
			{"x": 0, "y": 0, "n": 3},
			{"x": 1, "y": 1, "n": 3},
			{"x": 2, "y": 2, "n": 3},
		],
	})
	var g1: int = CatAlbumScript.golden_guest_index(lvl, 15, 0)
	var g2: int = CatAlbumScript.golden_guest_index(lvl, 15, 0)
	_check(g1 >= 0 and g1 == g2 and g1 != 0, "golden_guest_index is deterministic and avoids excluded index")

	var col1: Dictionary = CatAlbumScript.collect_golden_shard(15)
	_check(bool(col1["granted"]) and int(col1["shards"]) == 1, "Collecting shard on level 15 grants +1")
	var col_dup: Dictionary = CatAlbumScript.collect_golden_shard(15)
	_check(not bool(col_dup["granted"]) and int(col_dup["shards"]) == 1, "Same golden level cannot be collected twice")
	CatAlbumScript.add_golden_shards(2)
	_check(CatAlbumScript.golden_shards() == 3, "Player now has 3 golden shards")

	# Craft Golden Fur on an owned cat.
	CatAlbumScript.unlock("common_01", false)
	_check(CatAlbumScript.can_craft_golden("common_01"), "Can craft Golden Fur with 3 shards")
	_check(CatAlbumScript.craft_golden_fur("common_01"), "craft_golden_fur succeeds")
	_check(CatAlbumScript.is_golden_fur("common_01") and CatAlbumScript.golden_shards() == 0,
		"Golden Fur applied and 3 shards spent")
	_check(not CatAlbumScript.can_craft_golden("common_01"), "Cannot craft Golden Fur twice on same cat")

	# Unlock a Legendary cat with 3 shards.
	_check(not CatAlbumScript.can_unlock_legendary("legend_01"), "Cannot unlock Legendary with 0 shards")
	CatAlbumScript.add_golden_shards(3)
	_check(CatAlbumScript.can_unlock_legendary("legend_01"), "Can unlock Legendary with 3 shards")
	_check(CatAlbumScript.unlock_legendary_with_shards("legend_01"), "unlock_legendary_with_shards succeeds")
	_check(CatAlbumScript.is_unlocked("legend_01") and CatAlbumScript.golden_shards() == 0,
		"Legendary unlocked and 3 shards spent")


func _test_milestones_and_friendship() -> void:
	_reset_save()
	CatAlbumScript.unlock("common_01", false)
	_check(CatAlbumScript.friendship_level("common_01") == 1, "Newly unlocked cat starts at friendship 1")
	_check(CatAlbumScript.add_friendship("common_01", 2) == 3, "add_friendship advances to 3")
	_check(CatAlbumScript.add_friendship("common_01", 10) == 5, "Friendship clamps at 5")
	_check(CatAlbumScript.friendship_level("common_02") == 0, "Locked cat has friendship 0")

	# Secret & Legendary milestones.
	_sm.call("set_value", "stats", {"levels_completed": 1000, "play_ms": 0, "best": {}})
	_sm.call("set_value", "daily", {"best": 30, "streak": 30, "last": "2026-12-06"})
	_sm.call("set_value", "routine", {"completed": 7, "index": 0, "night": ""})
	var unlocked_now: PackedStringArray = CatAlbumScript.check_milestones()
	_check(unlocked_now.has("secret_01"), "1000 levels unlocks secret_01 (Endless Sleep)")
	_check(unlocked_now.has("secret_02"), "30-day streak unlocks secret_02 (Faithful Keeper)")
	_check(unlocked_now.has("legend_01"), "7 Bedtime Routines unlocks legend_01 (Moon Cat)")
	_check(CatAlbumScript.check_milestones().is_empty(), "check_milestones is idempotent once earned")

	# Unlock 15+ cats -> legend_02 (Stardust).
	for i: int in range(1, 16):
		CatAlbumScript.unlock("common_%02d" % i, false)
	var m2: PackedStringArray = CatAlbumScript.check_milestones()
	_check(m2.has("legend_02") and CatAlbumScript.is_unlocked("legend_02"),
		"15 collected cats unlocks legend_02 (Stardust)")


func _check(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		print("FAIL: " + label)
