extends SceneTree
## Day 22: core tests for DailyQuests, PajamaParty, and ZenMode.
## Uses a temporary save path and temporary cache dir; never touches the player's save.
## Run: godot --headless --path . --script res://tests/test_day22_core.gd

const DailyQuestsScript = preload("res://scripts/core/daily_quests.gd")
const PajamaPartyScript = preload("res://scripts/core/pajama_party.gd")
const ZenModeScript = preload("res://scripts/core/zen_mode.gd")
const CatAlbumScript = preload("res://scripts/core/cat_album.gd")

const TEST_SAVE: String = "user://test_day22_core_save.json"
const TEST_CACHE: String = "user://test_day22_pajama_cache/"

var _passed: int = 0
var _failed: int = 0
var _sm: Node = null
var _gs: Node = null
var _old_path: String = ""
var _old_cache: String = ""
var _old_locale: String = ""
var _old_fish: int = 100
var _old_level: int = 1


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_old_locale = TranslationServer.get_locale()
	_old_cache = PajamaPartyScript.cache_dir
	PajamaPartyScript.cache_dir = TEST_CACHE
	_sm = root.get_node_or_null(^"SaveManager")
	_gs = root.get_node_or_null(^"GameState")
	if _gs != null:
		_old_fish = int(_gs.get("fish"))
		_old_level = int(_gs.get("current_level"))
	if _sm != null:
		_old_path = str(_sm.get("save_path"))
		_cleanup()
		_sm.set("save_path", TEST_SAVE)
		_sm.call("load_data")

	_test_strings_localization()
	_test_daily_quests()
	_test_pajama_party()
	_test_zen_mode()

	TranslationServer.set_locale(_old_locale)
	PajamaPartyScript.cache_dir = _old_cache
	if _gs != null:
		_gs.set("fish", _old_fish)
		_gs.set("current_level", _old_level)
	if _sm != null:
		var t: Variant = _sm.get("_debounce_timer")
		if t is Timer:
			(t as Timer).stop()
		_sm.set("save_path", _old_path)
		_sm.call("load_data")
	_cleanup()

	print("Day 22 core tests finished: %d passed, %d failed" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _reset(fish: int = 100, level: int = 1) -> void:
	_cleanup()
	if _sm != null:
		_sm.call("load_data")
	if _gs != null:
		_gs.set("fish", fish)
		_gs.set("current_level", level)


func _cleanup() -> void:
	for p: String in [TEST_SAVE, TEST_SAVE + ".bak", TEST_SAVE + ".tmp"]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
	var dir: DirAccess = DirAccess.open(TEST_CACHE)
	if dir != null:
		for f: String in dir.get_files():
			DirAccess.remove_absolute(TEST_CACHE.path_join(f))


func _test_strings_localization() -> void:
	var keys: Array[String] = [
		"QUESTS_SHORT", "QUESTS_TITLE", "QUESTS_SUB", "QUESTS_ALL_BONUS", "QUESTS_FINISH_ALL",
		"QUEST_CLAIMED", "QUEST_CLAIM_N", "QUEST_TIER_EASY", "QUEST_TIER_MEDIUM", "QUEST_TIER_HARD",
		"QUEST_SOLVE_2", "QUEST_DRAG_5", "QUEST_DAILY_1", "QUEST_BIG_BED_1", "QUEST_PET_CAT",
		"QUEST_SOLVE_3", "QUEST_HINTLESS_1", "QUEST_FAST_LEVEL", "QUEST_BUY_ITEM", "QUEST_ROUTINE_1",
		"QUEST_MYSTERY_1", "QUEST_BOX_LONG_1", "QUEST_SOLVE_5", "QUEST_HINTLESS_STREAK_2",
		"QUEST_PEAK_HINTLESS", "QUEST_PAJAMA_2",
		"PAJAMA_SHORT", "PAJAMA_TITLE", "PAJAMA_PROGRESS", "PAJAMA_STAGE_1", "PAJAMA_STAGE_2",
		"PAJAMA_STAGE_3", "PAJAMA_STAGE_4", "PAJAMA_STAGE_5", "PAJAMA_STAGE_6", "PAJAMA_STAGE_7",
		"PAJAMA_STAGE_DONE", "PAJAMA_GRAND_TITLE", "PAJAMA_GRAND_DESC", "PAJAMA_GRAND_DONE",
		"PAJAMA_GRAND_SHARD", "PAJAMA_PLAY", "PAJAMA_CONTINUE", "PAJAMA_REPLAY",
		"PAJAMA_STAGE_COMPLETE", "PAJAMA_NEXT_STAGE",
		"ZEN_SHORT", "ZEN_TITLE", "ZEN_SUB", "ZEN_LOCKED_TEXT", "ZEN_SOLVED_PILL",
		"ZEN_SIZE_TITLE", "ZEN_TIER_TITLE", "ZEN_KINDS_TITLE", "ZEN_SHAPE_TITLE",
		"ZEN_PLAY", "ZEN_DONE", "ZEN_NEXT", "ZEN_SHAPE_RECT", "ZEN_SHAPE_HEART",
		"ZEN_SHAPE_CAT_HEAD", "ZEN_SHAPE_PAW", "ZEN_SHAPE_FISH", "ZEN_SHAPE_MOON",
		"ZEN_SHAPE_CUP", "ZEN_SHAPE_HOUSE", "ZEN_SHAPE_STAR", "ZEN_SHAPE_CLOUD", "ZEN_SHAPE_LEAF",
	]
	for loc: String in ["en", "tr"]:
		TranslationServer.set_locale(loc)
		var missing: Array[String] = []
		for k: String in keys:
			if tr(k) == k:
				missing.append(k)
		_check(missing.is_empty(), "All Day 22 keys translated in '%s' (missing: %s)" % [loc, str(missing)])


func _test_daily_quests() -> void:
	_reset(100, 1)
	var d: String = "2026-12-06"
	var qs: Array[Dictionary] = DailyQuestsScript.quests_for(d)
	_check(qs.size() == 3, "DailyQuests generates exactly 3 quests")
	var cats: Dictionary = {}
	var tiers: Array[int] = []
	for q: Dictionary in qs:
		cats[str(q["cat"])] = true
		tiers.append(int(q["tier"]))
		_check(int(q["target"]) <= 5, "No exhausting quest target (> 5): %s" % str(q["id"]))
	_check(cats.size() == 3, "All 3 daily quests have distinct categories")
	_check(tiers == [0, 1, 2], "Daily quests include 1 Easy, 1 Medium, 1 Hard")

	# Feature gating: at level 1, daily_1/mystery_1/box_long_1/pet_cat cannot appear.
	for day_i: int in range(1, 20):
		var dt: String = "2026-11-%02d" % day_i
		for q: Dictionary in DailyQuestsScript.quests_for(dt):
			var qid: String = str(q["id"])
			_check(not ["daily_1", "mystery_1", "box_long_1", "pet_cat", "big_bed_1", "peak_hintless"].has(qid),
				"Gated quest '%s' does not appear at level 1 on %s" % [qid, dt])

	# Inject known quests on a fixed date to verify every progress trigger + claiming + +50 bonus.
	_sm.call("set_value", DailyQuestsScript.SAVE_KEY, {
		"date": d,
		"quests": [
			{"id": "drag_5", "tier": 0, "cat": "blankets", "target": 5, "progress": 0, "reward": 15, "claimed": false},
			{"id": "hintless_1", "tier": 1, "cat": "perfect", "target": 1, "progress": 0, "reward": 25, "claimed": false},
			{"id": "pajama_2", "tier": 2, "cat": "pajama", "target": 2, "progress": 0, "reward": 40, "claimed": false},
		],
		"bonus_claimed": false,
		"hintless_streak": 0,
	})
	# 1x1 tap does not count for drag_5.
	DailyQuestsScript.record_blanket_placed(1, d)
	_check(int(DailyQuestsScript.quests_for(d)[0]["progress"]) == 0, "1x1 tap blanket ignored by drag_5")
	for _i: int in range(5):
		DailyQuestsScript.record_blanket_placed(3, d)
	_check(int(DailyQuestsScript.quests_for(d)[0]["progress"]) == 5, "5 dragged blankets complete drag_5")
	_check(DailyQuestsScript.has_claimable(d), "has_claimable true when a quest is done")

	# Zen mode solve does NOT advance hintless_1.
	DailyQuestsScript.record_level_solved(null, 5000, 0, "zen", d)
	_check(int(DailyQuestsScript.quests_for(d)[1]["progress"]) == 0, "Zen solve does not advance quests")

	# 2 Pajama solves without hints complete both hintless_1 and pajama_2!
	DailyQuestsScript.record_level_solved(null, 30000, 0, "pajama", d)
	DailyQuestsScript.record_level_solved(null, 30000, 0, "pajama", d)
	_check(DailyQuestsScript.completed_count(d) == 3, "All 3 quests completed")
	_check(DailyQuestsScript.can_claim_all_bonus(d), "All-3 bonus ready")

	var p1: int = DailyQuestsScript.claim("drag_5", d)
	var p2: int = DailyQuestsScript.claim("hintless_1", d)
	var p3: int = DailyQuestsScript.claim("pajama_2", d)
	var p_dup: int = DailyQuestsScript.claim("drag_5", d)
	var p_bonus: int = DailyQuestsScript.claim_all_bonus(d)
	var p_bonus_dup: int = DailyQuestsScript.claim_all_bonus(d)
	_check(p1 == 15 and p2 == 25 and p3 == 40 and p_dup == 0, "Quest claims pay 15/25/40 once each")
	_check(p_bonus == 50 and p_bonus_dup == 0, "All-3 bonus pays +50 once")
	_check(int(_gs.get("fish")) == 100 + 15 + 25 + 40 + 50, "GameState fish matches total quest rewards (230)")
	_check(not DailyQuestsScript.has_claimable(d), "has_claimable false after everything claimed")


func _test_pajama_party() -> void:
	_reset(100, 10)
	var week: String = "2026-12-07"
	# Determinism & solvability on stages 0 and 1 (fast).
	var s0_a: LevelData = PajamaPartyScript.build(week, 0)
	var s0_b: LevelData = PajamaPartyScript.build(week, 0)
	_check(s0_a != null and s0_b != null and s0_a.to_dict() == s0_b.to_dict(),
		"PajamaParty stage 0 is deterministic for the same week")
	_check(s0_a != null and s0_a.validate().is_empty() and s0_a.tag == "pajama",
		"PajamaParty stage 0 validates cleanly with tag='pajama'")
	var cached: LevelData = PajamaPartyScript.load_level(week, 1)
	_check(cached != null and cached.validate().is_empty() and FileAccess.file_exists(PajamaPartyScript.cache_path(week, 1, PajamaPartyScript.current_feature_mask())),
		"PajamaParty.load_level builds and caches stage 1")

	# Solve stages 0..5 -> 20 fish each, no grand prize yet.
	for i: int in range(6):
		var r: Dictionary = PajamaPartyScript.on_stage_solved(i, week)
		_check(bool(r["granted"]) and int(r["fish"]) == 20 and not bool(r["grand_won"]),
			"Pajama stage %d pays 20 fish" % i)
	_check(PajamaPartyScript.next_stage(week) == 6, "Next stage is 6 after finishing 0..5")
	# Duplicate solve pays nothing.
	var dup: Dictionary = PajamaPartyScript.on_stage_solved(0, week)
	_check(not bool(dup["granted"]) and int(dup["total"]) == 0, "Replaying completed Pajama stage pays 0")

	# Solve final stage 6 -> 20 + 120 grand fish + 1 Golden Shard + event pattern!
	var fin: Dictionary = PajamaPartyScript.on_stage_solved(6, week)
	_check(bool(fin["granted"]) and bool(fin["grand_won"]) and int(fin["total"]) == 140,
		"Stage 7 pays 20 + 120 grand prize fish")
	_check(CatAlbumScript.golden_shards() == 1, "Completing all 7 stages awards +1 Golden Shard")
	_check(PajamaPartyScript.unlocked_patterns().size() == 1, "Completing all 7 stages unlocks event blanket pattern")
	_check(PajamaPartyScript.next_stage(week) == -1, "next_stage returns -1 when all 7 are done")


func _test_zen_mode() -> void:
	_reset(100, 15)
	_check(not ZenModeScript.is_unlocked(30), "Zen Mode locked at level 30")
	_check(ZenModeScript.is_unlocked(31), "Zen Mode unlocks at level 31 (after level 30)")

	var sanitized: Dictionary = ZenModeScript.sanitize_config({
		"width": 5, "height": 5, "tier": 99,
		"kinds": ["box", "long", "mystery", "twin"],
		"shape": "heart",
	})
	_check(int(sanitized["tier"]) == 9, "Zen tier clamps at T9")
	_check((sanitized["kinds"] as Array).size() == 3, "Zen kinds capped at max 3")
	_check(int(sanitized["width"]) >= 6 and int(sanitized["height"]) >= 6,
		"Shaped Zen board raises 5x5 to at least 6x6")

	ZenModeScript.save_config(sanitized)
	var loaded_cfg: Dictionary = ZenModeScript.saved_config()
	_check(str(loaded_cfg["shape"]) == "heart" and int(loaded_cfg["tier"]) == 9,
		"Zen config saves and reloads cleanly")

	# Build a normal 6x6 board and a shaped 7x7 board with a special kind.
	var z1: LevelData = ZenModeScript.build({"width": 6, "height": 6, "tier": 2, "kinds": ["box"], "shape": ""}, 42)
	_check(z1 != null and z1.validate().is_empty() and z1.tag == "zen" and z1.width == 6 and z1.height == 6,
		"ZenMode builds valid 6x6 box puzzle")
	var z2: LevelData = ZenModeScript.build({"width": 7, "height": 7, "tier": 3, "kinds": [], "shape": "heart"}, 99)
	_check(z2 != null and z2.validate().is_empty() and z2.tag == "zen",
		"ZenMode builds valid heart-shaped 7x7 puzzle")
	_check(ZenModeScript.record_solved() == 1 and ZenModeScript.solved_count() == 1,
		"ZenMode tracks symbolic solved count")


func _check(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		print("FAIL: " + label)
