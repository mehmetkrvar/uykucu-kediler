extends SceneTree
## Day 24 review fixes: feature unlock levels (Quests 6, Cat House 41, Pajama Party 61) with quiet locked
## buttons and an "opens after level N" note, the Bedtime Routine quest only for evening players, Pajama
## Party stages without kinds the player has not met, and Kyoto "Bonus Nights" after level 450.
## Uses a temporary save path; never touches the player's save.
## Run: godot --headless --path . --script res://tests/test_day24_fixes.gd

const FeatureUnlocksScript = preload("res://scripts/core/feature_unlocks.gd")
const PajamaPartyScript = preload("res://scripts/core/pajama_party.gd")
const DailyQuestsScript = preload("res://scripts/core/daily_quests.gd")

const MAIN_MENU_PATH: String = "res://scripts/ui/main_menu.gd"
const GAME_SCREEN_PATH: String = "res://scripts/ui/game_screen.gd"
const TEST_SAVE: String = "user://test_day24_fixes_save.json"
const TEST_CACHE: String = "user://test_day24_fixes_pajama/"
const WEEK: String = "2026-12-07"

var _passed: int = 0
var _failed: int = 0
var _sm: Node = null
var _gs: Node = null
var _pal: Node = null
var _old_path: String = ""
var _old_cache: String = ""
var _old_locale: String = ""
var _old_fish: int = 100
var _old_level: int = 1
var _old_hour: int = -1


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_old_locale = TranslationServer.get_locale()
	_old_cache = PajamaPartyScript.cache_dir
	PajamaPartyScript.cache_dir = TEST_CACHE
	_sm = root.get_node_or_null(^"SaveManager")
	_gs = root.get_node_or_null(^"GameState")
	_pal = root.get_node_or_null(^"Palette")
	if _pal != null:
		_old_hour = int(_pal.get("hour_override"))
	if _gs != null:
		_old_fish = int(_gs.get("fish"))
		_old_level = int(_gs.get("current_level"))
	if _sm != null:
		_old_path = str(_sm.get("save_path"))
		_cleanup()
		_sm.set("save_path", TEST_SAVE)
		_sm.call("load_data")
	TranslationServer.set_locale("en")

	_test_feature_unlocks()
	_test_rooms_bonus_night()
	_test_quest_pool()
	_test_pajama_features()
	await _test_main_menu_locks()
	await _test_main_menu_bonus_night()
	await _test_game_screen_bonus_finale()

	await process_frame
	TranslationServer.set_locale(_old_locale)
	PajamaPartyScript.cache_dir = _old_cache
	if _pal != null:
		_pal.set("hour_override", _old_hour)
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

	print("Day 24 fixes tests finished: %d passed, %d failed" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _reset(fish: int = 100, level: int = 1) -> void:
	_cleanup()
	if _sm != null:
		_sm.call("load_data")
		_sm.call("set_value", "settings.reduce_motion", true)
	if _gs != null:
		_gs.set("fish", fish)
		_gs.set("current_level", level)
		_gs.set("daily_date", "")
		_gs.set("routine_active", false)
		_gs.set("pajama_stage", -1)
		_gs.set("zen_config", {})


func _cleanup() -> void:
	for p: String in [TEST_SAVE, TEST_SAVE + ".bak", TEST_SAVE + ".tmp"]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
	var dir: DirAccess = DirAccess.open(TEST_CACHE)
	if dir != null:
		for f: String in dir.get_files():
			DirAccess.remove_absolute(TEST_CACHE.path_join(f))


func _test_feature_unlocks() -> void:
	var F: GDScript = FeatureUnlocksScript
	_check(not F.is_unlocked(F.FEATURE_QUESTS, 5) and F.is_unlocked(F.FEATURE_QUESTS, 6), "Quests open at level 6")
	_check(not F.is_unlocked(F.FEATURE_CAT_HOUSE, 40) and F.is_unlocked(F.FEATURE_CAT_HOUSE, 41),
		"Cat House opens at level 41")
	_check(not F.is_unlocked(F.FEATURE_PAJAMA, 60) and F.is_unlocked(F.FEATURE_PAJAMA, 61), "Pajama Party opens at level 61")
	_check(F.finish_level(F.FEATURE_CAT_HOUSE) == 40 and F.finish_level(F.FEATURE_PAJAMA) == 60,
		"finish_level is the level to finish (unlock - 1)")
	_check(F.is_unlocked(&"unknown", 1), "Unknown features are open")
	_check(F.PAJAMA >= LevelPlan.OBSTACLE_START, "Pajama Party opens after the obstacle intro")
	_check(CatHouseCatalog.BEDROOM_UNLOCK_LEVEL > F.CAT_HOUSE, "Bedroom level unlock comes after the Cat House opens")


func _test_rooms_bonus_night() -> void:
	_check(Rooms.released_levels() == 450, "v1.0 ships 450 levels (9 rooms)")
	_check(not Rooms.is_bonus_night(450) and Rooms.is_bonus_night(451), "Bonus Nights start at level 451")
	_check(Rooms.bonus_night_number(450) == 0 and Rooms.bonus_night_number(451) == 1 and Rooms.bonus_night_number(500) == 50,
		"Bonus Night numbers")
	_check(Rooms.display_index(450) == 8 and Rooms.display_index(451) == 8 and Rooms.display_index(1234) == 8,
		"Bonus Nights look like Kyoto (room 9)")
	_check(Rooms.display_index(1) == 0 and Rooms.display_index(260) == 5, "Shipped rooms keep their own look")
	_check(Rooms.room_index(451) == 9 and Rooms.room_index(500) == 9, "Generation room index unchanged (rule 3)")


func _quest_ids(d: String) -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	for q: Dictionary in DailyQuestsScript.quests_for(d):
		out.append(str(q["id"]))
	return out


func _test_quest_pool() -> void:
	# Over many dates, a level-10 daytime player never gets house, pajama or routine quests.
	_pal.set("hour_override", 10)
	var bad: Array[String] = []
	var routine_seen_night: bool = false
	for day: int in range(1, 29):
		_reset(100, 10)
		var d: String = "2027-02-%02d" % day
		for id: String in _quest_ids(d):
			if id in ["pet_cat", "buy_item", "pajama_2", "routine_1"]:
				bad.append("%s:%s" % [d, id])
	_check(bad.is_empty(), "Daytime level-10 quests skip locked features and the routine %s" % str(bad))
	_check(not DailyQuestsScript.is_routine_quest_hour(), "10:00 is not a routine quest hour")
	_pal.set("hour_override", 22)
	_check(DailyQuestsScript.is_routine_quest_hour(), "22:00 is a routine quest hour")
	_pal.set("hour_override", 3)
	_check(DailyQuestsScript.is_routine_quest_hour(), "03:00 is a routine quest hour")
	_pal.set("hour_override", 19)
	for day: int in range(1, 29):
		_reset(100, 10)
		if "routine_1" in _quest_ids("2027-03-%02d" % day):
			routine_seen_night = true
			break
	_check(routine_seen_night, "Evening players can get the Bedtime Routine quest")
	# Pajama quest appears only once Pajama Party is open.
	var pajama_seen: bool = false
	for day: int in range(1, 29):
		_reset(100, FeatureUnlocksScript.PAJAMA)
		if "pajama_2" in _quest_ids("2027-04-%02d" % day):
			pajama_seen = true
			break
	_check(pajama_seen, "Pajama quest can appear from level %d" % FeatureUnlocksScript.PAJAMA)
	_pal.set("hour_override", _old_hour)


func _test_pajama_features() -> void:
	var P: GDScript = PajamaPartyScript
	_check(P.feature_mask(10) == 0, "level 10: no obstacles, no kinds")
	_check(P.feature_mask(61) == P.FEATURE_OBSTACLES, "level 61: obstacles only")
	_check(P.feature_mask(106) == P.FEATURE_OBSTACLES | P.FEATURE_MYSTERY, "level 106: + mystery")
	_check(P.feature_mask(206) == P.FULL_MASK - P.FEATURE_LONG, "level 206: + box")
	_check(P.feature_mask(306) == P.FULL_MASK and P.feature_mask(-1) == P.FULL_MASK, "level 306 / -1: everything")
	var spec: Dictionary = P.stage_spec_for(3, P.FEATURE_OBSTACLES)
	_check(int(spec["obstacles"]) == 1 and (spec["kinds"] as Dictionary).is_empty(), "stage 4 without mystery keeps its obstacle")
	var spec2: Dictionary = P.stage_spec_for(4, P.feature_mask(206))
	_check((spec2["kinds"] as Dictionary).has("box") and not (spec2["kinds"] as Dictionary).has("long"),
		"stage 5 at level 206 keeps box, drops long")
	_check(P.level_id(WEEK, 1) == "pajama_%s_1" % WEEK and P.level_id(WEEK, 1, 1) == "pajama_%s_1_f1" % WEEK,
		"reduced stages have their own level id")
	_check(P.cache_path(WEEK, 1) != P.cache_path(WEEK, 1, 1), "reduced stages have their own cache file")
	# Stage 2 (box cat) for a level-61 player: no box cat on the board.
	var lvl: LevelData = P.build(WEEK, 1, P.feature_mask(61))
	var has_special: bool = false
	if lvl != null:
		for c: CatData in lvl.cats:
			if c.kind != CatData.Kind.NORMAL:
				has_special = true
	_check(lvl != null and lvl.validate().is_empty() and not has_special and lvl.id.ends_with("_f1"),
		"stage 2 for a level-61 player has only normal cats")
	var full: LevelData = P.build(WEEK, 1)
	var has_box: bool = false
	if full != null:
		for c: CatData in full.cats:
			if c.kind == CatData.Kind.BOX:
				has_box = true
	_check(full != null and has_box and full.id == P.level_id(WEEK, 1), "the full stage 2 keeps its box cat")
	# load_level uses the current player's mask and caches under it.
	_reset(100, 70)
	var loaded: LevelData = P.load_level(WEEK, 1)
	_check(loaded != null and loaded.id == P.level_id(WEEK, 1, P.feature_mask(70))
		and FileAccess.file_exists(P.cache_path(WEEK, 1, P.feature_mask(70))), "load_level follows current_level")


func _open_menu() -> Control:
	var menu_script: GDScript = load(MAIN_MENU_PATH) as GDScript
	var menu: Control = menu_script.new() as Control
	root.add_child(menu)
	await process_frame
	await process_frame
	return menu


func _close(node: Node) -> void:
	await _wait_prebuild()
	node.queue_free()
	await process_frame


func _wait_prebuild() -> void:
	var t0: int = Time.get_ticks_msec()
	while not LevelRepository._prebuilding.is_empty() and Time.get_ticks_msec() - t0 < 60000:
		await process_frame


func _test_main_menu_locks() -> void:
	_reset(100, 10)
	var menu: Control = await _open_menu()
	var house: Button = menu.get("house_button") as Button
	var quests: Button = menu.get("quests_button") as Button
	var pajama: Button = menu.get("pajama_button") as Button
	_check(house.modulate.a < 0.9 and pajama.modulate.a < 0.9, "level 10: Cat House and Pajama look locked")
	_check(quests.modulate.a > 0.99, "level 10: Quests are open")
	house.pressed.emit()
	await process_frame
	var toast: Control = menu.get("lock_toast") as Control
	_check(menu.is_inside_tree() and toast != null and toast.visible
		and str(menu.get("last_lock_message")) == "Opens after level 40", "locked Cat House shows 'Opens after level 40'")
	pajama.pressed.emit()
	_check(str(menu.get("last_lock_message")) == "Opens after level 60", "locked Pajama shows 'Opens after level 60'")
	TranslationServer.set_locale("tr")
	pajama.pressed.emit()
	_check(str(menu.get("last_lock_message")) == "60. bölümü bitirince açılır", "Turkish lock note")
	TranslationServer.set_locale("en")
	await _close(menu)

	_reset(100, 3)
	menu = await _open_menu()
	quests = menu.get("quests_button") as Button
	_check(quests.modulate.a < 0.9, "level 3: Quests look locked")
	quests.pressed.emit()
	_check(str(menu.get("last_lock_message")) == "Opens after level 5", "locked Quests shows 'Opens after level 5'")
	await _close(menu)

	_reset(100, 61)
	menu = await _open_menu()
	for name: String in ["house_button", "quests_button", "pajama_button"]:
		_check((menu.get(name) as Button).modulate.a > 0.99, "level 61: %s is open" % name)
	await _close(menu)


func _test_main_menu_bonus_night() -> void:
	_reset(100, 460)
	var menu: Control = await _open_menu()
	var name_label: Label = menu.get("room_name_label") as Label
	_check(name_label != null and name_label.text == "Kyoto House · Bonus Night", "level 460 room card: Kyoto Bonus Night (%s)"
		% (name_label.text if name_label != null else "null"))
	var art: Variant = menu.get("_room_art")
	_check(art != null and int(art.get("room_index")) == 8 and int(art.get("level_in_room")) == Rooms.ROOM_LENGTH,
		"level 460 vignette: Kyoto fully furnished")
	await _close(menu)
	_reset(100, 300)
	menu = await _open_menu()
	name_label = menu.get("room_name_label") as Label
	_check(name_label != null and not name_label.text.contains("Bonus"), "shipped rooms keep their own name")
	await _close(menu)


func _test_game_screen_bonus_finale() -> void:
	_reset(100, 500)
	var game_script: GDScript = load(GAME_SCREEN_PATH) as GDScript
	var screen: Control = game_script.new() as Control
	root.add_child(screen)
	await process_frame
	var lvl: LevelData = screen.get("level") as LevelData
	_check(lvl != null and lvl.tag == "finale", "level 500 is still a finale board (same everywhere)")
	_check(int((screen.get("board_view") as Node).get("room_index")) == 8, "level 500 board uses the Kyoto look")
	var title: String = str(screen.call("_top_title"))
	_check(title.contains("Bonus Night") and not title.contains("Room Finale"), "level 500 title says Bonus Night (%s)" % title)
	screen.call("_on_level_solved")
	_check(not SignatureCats.has_won(9), "Bonus finale does not hand out the unshipped room's signature cat")
	screen.call("_show_complete_overlay")
	var owner: Node = screen.get("owner_card") as Node
	var sig: Node = screen.get("signature_card") as Node
	_check(owner != null and not bool(owner.call("is_open")) and sig != null and not bool(sig.call("is_open")),
		"Bonus finale opens no owner or signature card")
	var ov: Control = screen.get("complete_overlay") as Control
	_check(ov != null and ov.visible and str(ov.get("_headline_key")) == "BONUS_NIGHT_DONE",
		"Bonus finale result card says BONUS_NIGHT_DONE")
	_check(int(_gs.get("current_level")) == 501, "Bonus Nights still advance the journey")
	await _close(screen)


func _check(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		print("FAIL: " + label)
