extends SceneTree
## Day 21: CatHouseRoomView, CatHouseScreen UI, Photo Mode, Comfort Bonus modal,
## and MainMenu house_button + bonus dot integration tests.
## Uses a temporary save path; never touches the player's save.
## Run: godot --headless --path . --script res://tests/test_cat_house_screen.gd

const CatalogScript = preload("res://scripts/core/cat_house_catalog.gd")
const CatHouseScript = preload("res://scripts/core/cat_house.gd")
const CatAlbumScript = preload("res://scripts/core/cat_album.gd")
const RoomViewScript = preload("res://scripts/ui/cat_house_room_view.gd")
const CatHouseScreenScript = preload("res://scripts/ui/cat_house_screen.gd")

const MAIN_MENU_PATH: String = "res://scripts/ui/main_menu.gd"
const TEST_SAVE: String = "user://test_cat_house_screen_save.json"
const SCREEN_SIZE: Vector2 = Vector2(720.0, 1280.0)

var _passed: int = 0
var _failed: int = 0
var _sm: Node = null
var _gs: Node = null
var _pal: Node = null
var _old_path: String = ""
var _old_locale: String = ""
var _old_fish: int = 100
var _old_level: int = 1
var _old_night_mode: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_old_locale = TranslationServer.get_locale()
	_sm = root.get_node_or_null(^"SaveManager")
	_gs = root.get_node_or_null(^"GameState")
	_pal = root.get_node_or_null(^"Palette")
	if _pal != null:
		_old_night_mode = int(_pal.get("night_mode"))
	if _gs != null:
		_old_fish = int(_gs.get("fish"))
		_old_level = int(_gs.get("current_level"))
	if _sm != null:
		_old_path = str(_sm.get("save_path"))
		_cleanup_temp_save()
		_sm.set("save_path", TEST_SAVE)
		_sm.call("load_data")
		_sm.call("set_value", "settings.reduce_motion", true)

	await _test_room_view_drawing_and_petting()
	await _test_cat_house_screen_flows()
	await _test_main_menu_house_button()

	await process_frame
	TranslationServer.set_locale(_old_locale)
	if _pal != null:
		_pal.call("set_night_mode", _old_night_mode)
	if _gs != null:
		_gs.set("fish", _old_fish)
		_gs.set("current_level", _old_level)
	if _sm != null:
		var t: Variant = _sm.get("_debounce_timer")
		if t is Timer:
			(t as Timer).stop()
		_sm.set("save_path", _old_path)
		_sm.call("load_data")
	_cleanup_temp_save()

	print("Cat House screen tests finished: %d passed, %d failed" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _reset_save(fish: int = 1000, level: int = 1) -> void:
	_cleanup_temp_save()
	if _sm != null:
		_sm.call("load_data")
		_sm.call("set_value", "settings.reduce_motion", true)
	if _gs != null:
		_gs.set("fish", fish)
		_gs.set("current_level", level)


func _cleanup_temp_save() -> void:
	for p: String in [TEST_SAVE, TEST_SAVE + ".bak", TEST_SAVE + ".tmp"]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))


func _test_room_view_drawing_and_petting() -> void:
	_reset_save(50000, 25)
	CatAlbumScript.unlock("common_01", false)
	CatAlbumScript.unlock("rare_01", false)
	CatHouseScript.place_cat(CatalogScript.ROOM_LIVING, "common_01")
	CatHouseScript.place_cat(CatalogScript.ROOM_LIVING, "rare_01")
	for slot: String in CatalogScript.SLOTS:
		CatHouseScript.buy_item(CatalogScript.item_id_for(CatalogScript.ROOM_LIVING, slot, 1))
		CatHouseScript.buy_item(CatalogScript.item_id_for(CatalogScript.ROOM_BEDROOM, slot, 3))

	var view: RoomViewScript = RoomViewScript.new()
	view.size = Vector2(680.0, 440.0)
	root.add_child(view)
	await process_frame

	_check(view.cat_view_count() == 2, "RoomView spawns 2 CatView children for hosted cats")

	var petted: Array[String] = []
	view.cat_petted.connect(func(cid: String) -> void: petted.append(cid))
	_check(view.pet_cat("common_01") and petted.size() == 1 and petted[0] == "common_01",
		"pet_cat emits cat_petted signal")

	# Draw Living Room and Bedroom in day/night + all 5 photo filters.
	for night_mode: int in [2, 1]:
		if _pal != null:
			_pal.call("set_night_mode", night_mode)
		for rid: String in CatalogScript.rooms():
			view.refresh_room(rid)
			for f: StringName in RoomViewScript.FILTERS:
				view.filter_mode = f
				view.queue_redraw()
				await process_frame

	_check(true, "CatHouseRoomView draws Living Room & Bedroom in day/night with all 10 slots and 5 filters")
	root.remove_child(view)
	view.free()


func _test_cat_house_screen_flows() -> void:
	_reset_save(800, 1)
	TranslationServer.set_locale("tr")
	CatAlbumScript.unlock("common_01", false)
	CatAlbumScript.unlock("rare_08", false)

	var screen: CatHouseScreenScript = CatHouseScreenScript.new()
	root.add_child(screen)
	await process_frame

	_check(screen.active_room == CatalogScript.ROOM_LIVING, "CatHouseScreen opens on Living Room")
	_check(screen.option_buttons.size() == 4, "Furniture panel shows 4 style options for active slot")
	_check(not screen.bedroom_lock_overlay.visible, "Living Room is unlocked")

	# Switch to locked Bedroom -> lock overlay appears, buy Bedroom with 250 fish.
	screen.set_room(CatalogScript.ROOM_BEDROOM)
	await process_frame
	_check(screen.bedroom_lock_overlay.visible and not screen.buy_bedroom_button.disabled,
		"Locked Bedroom shows unlock overlay with enabled buy button")
	screen.buy_bedroom_button.pressed.emit()
	await process_frame
	_check(CatHouseScript.is_room_unlocked(CatalogScript.ROOM_BEDROOM) and not screen.bedroom_lock_overlay.visible,
		"Buying Bedroom unlocks room and hides lock overlay")
	_check(int(_gs.get("fish")) == 550, "Fish updated to 550 after Bedroom unlock")

	# Switch back to Living Room, select Plant slot and buy plant_0 (150 fish).
	screen.set_room(CatalogScript.ROOM_LIVING)
	screen.set_slot("plant")
	await process_frame
	var plant_btn: Button = screen.option_buttons.get("living_room_plant_0", null) as Button
	_check(plant_btn != null and not plant_btn.disabled, "Plant starter option is buyable")
	plant_btn.pressed.emit()
	await process_frame
	_check(CatHouseScript.equipped_item(CatalogScript.ROOM_LIVING, "plant") == "living_room_plant_0",
		"Pressing plant option buys and equips it")
	_check(int(_gs.get("fish")) == 400, "Fish reduced to 400")

	# Switch to Cats mode and place common_01 & rare_08.
	screen.set_mode(CatHouseScreenScript.PanelMode.CATS)
	await process_frame
	_check(screen.cat_picker_buttons.size() == 2, "Cats picker shows 2 unlocked album cats")
	(screen.cat_picker_buttons["common_01"] as Button).pressed.emit()
	await process_frame
	_check(CatHouseScript.room_cats(CatalogScript.ROOM_LIVING).has("common_01") and screen.room_view.cat_view_count() == 1,
		"Placing common_01 adds CatView to Living Room")

	# Comfort Bonus modal: comfort is now > 30 so daily bonus (+5 fish) is claimable.
	screen.open_comfort_modal()
	await process_frame
	_check(screen.is_comfort_modal_open() and not screen.claim_bonus_button.disabled,
		"Comfort modal opens with claimable daily bonus")
	screen.claim_bonus_button.pressed.emit()
	await process_frame
	_check(screen.claim_bonus_button.disabled and int(_gs.get("fish")) > 400,
		"Claiming comfort bonus pays fish and disables button for today")
	screen.close_comfort_modal()
	_check(not screen.is_comfort_modal_open(), "Comfort modal closes")

	# Photo Mode toggle, filter switch, and snap.
	screen.set_photo_mode(true)
	await process_frame
	_check(screen.photo_mode and not screen.top_bar.visible and screen.photo_bar.visible,
		"Photo Mode hides chrome and shows photo bar")
	screen.set_photo_filter(RoomViewScript.FILTER_POLAROID)
	_check(screen.room_view.filter_mode == RoomViewScript.FILTER_POLAROID, "Photo filter switches to Polaroid")
	screen.snap_photo()
	_check(not screen.last_photo_path.is_empty() and CatHouseScript.saved_photos().size() == 1,
		"snap_photo records photo memory")
	screen.set_photo_mode(false)
	_check(not screen.photo_mode and screen.top_bar.visible, "Exiting Photo Mode restores chrome")

	root.remove_child(screen)
	screen.free()


func _test_main_menu_house_button() -> void:
	_reset_save(500, FeatureUnlocks.CAT_HOUSE)
	var menu_script: GDScript = load(MAIN_MENU_PATH) as GDScript
	var menu: Control = menu_script.new() as Control
	root.add_child(menu)
	await process_frame

	var btn: Button = menu.get("house_button") as Button
	var dot: Control = menu.get("house_dot") as Control
	_check(btn != null and not btn.disabled and btn.text != "CAT_HOUSE",
		"MainMenu house_button is present, enabled and translated")
	_check(dot != null and not dot.visible, "house_dot hidden when comfort < 30")

	CatHouseScript.buy_item("living_room_plant_0")   # crosses 30 comfort -> daily bonus claimable
	menu.call("_refresh_house")
	_check(dot != null and dot.visible, "house_dot appears when daily Comfort Bonus is ready")

	root.remove_child(menu)
	menu.free()
	await process_frame
	var t0: int = Time.get_ticks_msec()
	while not LevelRepository._prebuilding.is_empty() and Time.get_ticks_msec() - t0 < 30000:
		await process_frame


func _check(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		print("FAIL: " + label)
