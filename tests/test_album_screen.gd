extends SceneTree
## Day 20: CatView custom_look / silhouette / golden_aura, SignatureCard.open_cat,
## AlbumScreen UI (filters, tiles, secret '?' masking, detail modal, Golden Fur & Legendary
## shard buttons, day/night), MainMenu AlbumButton + unseen dot, and GameScreen Big Bed /
## Golden Guest / Daily Weekly Chest wiring.
## Uses a temporary save path; never touches the player's save.
## Run: godot --headless --path . --script res://tests/test_album_screen.gd

const CatCatalogScript = preload("res://scripts/core/cat_catalog.gd")
const CatAlbumScript = preload("res://scripts/core/cat_album.gd")
const CatViewScript = preload("res://scripts/board/cat_view.gd")
const CatDataScript = preload("res://scripts/core/cat_data.gd")
const SignatureCardScript = preload("res://scripts/ui/signature_card.gd")
const AlbumScreenScript = preload("res://scripts/ui/album_screen.gd")

const MAIN_MENU_PATH: String = "res://scripts/ui/main_menu.gd"
const GAME_SCREEN_PATH: String = "res://scripts/ui/game_screen.gd"
const TEST_SAVE: String = "user://test_album_screen_save.json"
const SCREEN_SIZE: Vector2 = Vector2(720.0, 1280.0)

var _passed: int = 0
var _failed: int = 0
var _sm: Node = null
var _gs: Node = null
var _pal: Node = null
var _old_path: String = ""
var _old_locale: String = ""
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
		_old_level = int(_gs.get("current_level"))
	if _sm != null:
		_old_path = str(_sm.get("save_path"))
		_cleanup_temp_save()
		_sm.set("save_path", TEST_SAVE)
		_sm.call("load_data")
		_sm.call("set_value", "settings.reduce_motion", true)

	await _test_cat_view_album_modes()
	await _test_signature_card_open_cat()
	await _test_album_screen_ui()
	await _test_main_menu_album_button()
	await _test_game_screen_big_bed_and_golden()

	await process_frame
	TranslationServer.set_locale(_old_locale)
	if _pal != null:
		_pal.call("set_night_mode", _old_night_mode)
	if _gs != null:
		_gs.set("current_level", _old_level)
	if _sm != null:
		var t: Variant = _sm.get("_debounce_timer")
		if t is Timer:
			(t as Timer).stop()
		_sm.set("save_path", _old_path)
		_sm.call("load_data")
	_cleanup_temp_save()

	print("Album screen tests finished: %d passed, %d failed" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _reset_save() -> void:
	_cleanup_temp_save()
	if _sm != null:
		_sm.call("load_data")
		_sm.call("set_value", "settings.reduce_motion", true)


func _cleanup_temp_save() -> void:
	for p: String in [TEST_SAVE, TEST_SAVE + ".bak", TEST_SAVE + ".tmp"]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))


func _test_cat_view_album_modes() -> void:
	var c: CatDataScript = CatDataScript.new()
	c.kind = CatDataScript.Kind.NORMAL
	c.number = 1
	var cv: CatViewScript = CatViewScript.new()
	cv.size = Vector2(140.0, 140.0)
	cv.show_badge = false
	cv.setup(c)
	root.add_child(cv)
	await process_frame

	# Exercise every catalog look (normal, golden, silhouette) in day and night.
	for night_mode: int in [2, 1]:
		if _pal != null:
			_pal.call("set_night_mode", night_mode)
		for cid: String in ["common_03", "common_12", "common_18", "rare_01", "legend_01", "legend_02", "secret_01"]:
			cv.custom_look = CatCatalogScript.look(cid, false)
			cv.silhouette = false
			cv.golden_aura = false
			cv.queue_redraw()
			await process_frame

			cv.silhouette = true
			cv.queue_redraw()
			await process_frame

			cv.silhouette = false
			cv.custom_look = CatCatalogScript.look(cid, true)
			cv.golden_aura = true
			cv.queue_redraw()
			await process_frame

	_check(cv.golden_aura and not cv.custom_look.is_empty(), "CatView renders custom_look, silhouette and golden_aura cleanly")
	root.remove_child(cv)
	cv.free()


func _test_signature_card_open_cat() -> void:
	TranslationServer.set_locale("tr")
	var card: SignatureCardScript = SignatureCardScript.new()
	root.add_child(card)
	await process_frame

	var closed_count: Array[int] = [0]
	card.closed.connect(func() -> void: closed_count[0] += 1)
	card.open_cat("common_01")
	await process_frame

	_check(card.is_open() and card.cat_id == "common_01", "SignatureCard.open_cat opens for common_01")
	_check(card.name_label.text == tr("CAT_COMMON_01_NAME"), "SignatureCard displays catalog cat name (%s)" % card.name_label.text)
	_check(card.rarity_label != null and card.rarity_label.visible and card.rarity_label.text == tr("ALBUM_RARITY_COMMON"),
		"SignatureCard shows rarity label for open_cat")
	card.close()
	await create_timer(0.35).timeout
	_check(not card.is_open() and closed_count[0] == 1, "SignatureCard.open_cat closes and emits closed once")

	root.remove_child(card)
	card.free()


func _test_album_screen_ui() -> void:
	_reset_save()
	TranslationServer.set_locale("en")
	CatAlbumScript.unlock("common_01", true)
	CatAlbumScript.unlock("rare_01", true)
	CatAlbumScript.add_golden_shards(6)

	var screen: AlbumScreenScript = AlbumScreenScript.new()
	screen.size = SCREEN_SIZE
	root.add_child(screen)
	await process_frame

	_check(screen.visible_tile_count() == 40, "All filter shows 40 tiles (got %d)" % screen.visible_tile_count())
	_check(screen.progress_label.text == "2 / 40", "Progress pill shows '2 / 40' (got '%s')" % screen.progress_label.text)
	_check(screen.shard_label.text == "6", "Shard pill shows '6' (got '%s')" % screen.shard_label.text)

	# Secret locked tile hides the cat's name behind "???".
	var secret_tile: Button = screen.tiles.get("secret_01", null) as Button
	var secret_name_lbl: Label = secret_tile.find_child("Name", true, false) as Label if secret_tile != null else null
	_check(secret_name_lbl != null and secret_name_lbl.text == "???",
		"Locked secret tile shows '???' instead of spoiling name")

	# Rarity filtering.
	screen.set_filter(CatCatalogScript.Rarity.COMMON)
	await process_frame
	_check(screen.visible_tile_count() == 27, "Common filter shows 27 tiles")
	screen.set_filter(CatCatalogScript.Rarity.RARE)
	await process_frame
	_check(screen.visible_tile_count() == 9, "Rare filter shows 9 tiles")
	screen.set_filter(CatCatalogScript.Rarity.LEGENDARY)
	await process_frame
	_check(screen.visible_tile_count() == 2, "Legendary filter shows 2 tiles")
	screen.set_filter(CatCatalogScript.Rarity.SECRET)
	await process_frame
	_check(screen.visible_tile_count() == 2, "Secret filter shows 2 tiles")
	screen.set_filter(AlbumScreenScript.FILTER_ALL)
	await process_frame

	# Open unlocked detail card: marks seen, shows metadata & fun fact, allows tap-to-nap and Golden Fur craft.
	screen.open_detail("common_01")
	await process_frame
	_check(screen.is_detail_open(), "Detail modal opens for common_01")
	_check(not CatAlbumScript.unseen_ids().has("common_01"), "Opening detail marks cat as seen")
	_check(screen.detail_name_label.text == tr("CAT_COMMON_01_NAME"), "Detail shows cat name")
	_check(screen.detail_info_card.visible and screen.detail_fact_card.visible and not screen.detail_source_card.visible,
		"Unlocked detail shows metadata & fact cards, hides locked source card")
	_check(screen.detail_cat_view.state == CatViewScript.State.WAITING, "Portrait starts awake")
	screen.detail_portrait_button.pressed.emit()
	_check(screen.detail_cat_view.state == CatViewScript.State.SLEEPING, "Tapping portrait curls cat to sleep")
	screen.detail_portrait_button.pressed.emit()
	_check(screen.detail_cat_view.state == CatViewScript.State.WAITING, "Tapping portrait again wakes cat")

	_check(screen.detail_golden_button.visible and not screen.detail_golden_button.disabled,
		"Golden Fur craft button is enabled with 6 shards")
	screen.detail_golden_button.pressed.emit()
	await process_frame
	_check(CatAlbumScript.is_golden_fur("common_01") and CatAlbumScript.golden_shards() == 3,
		"Pressing Golden Fur button crafts Golden Fur and spends 3 shards")
	_check(screen.detail_golden_tag.visible and not screen.detail_golden_button.visible,
		"After crafting, Golden Fur tag shows and craft button hides")

	# Open locked Secret detail card: masks name as ??? and shows source hint.
	screen.open_detail("secret_01")
	await process_frame
	_check(screen.detail_name_label.text == "???" and screen.detail_secret_mark.visible,
		"Locked Secret detail masks name and shows '?' mark")
	_check(screen.detail_source_card.visible and not screen.detail_info_card.visible,
		"Locked Secret detail shows source card only")

	# Open locked Legendary detail card: unlock directly with remaining 3 shards.
	screen.open_detail("legend_01")
	await process_frame
	_check(screen.detail_golden_button.visible and not screen.detail_golden_button.disabled,
		"Locked Legendary shows enabled shard unlock button with 3 shards")
	screen.detail_golden_button.pressed.emit()
	await process_frame
	_check(CatAlbumScript.is_unlocked("legend_01") and CatAlbumScript.golden_shards() == 0,
		"Legendary unlocked with 3 shards from detail modal")
	_check(screen.detail_info_card.visible and screen.progress_label.text == "3 / 40",
		"Detail switches to unlocked metadata and header updates to '3 / 40'")

	# Night theme + Turkish localization smoke.
	if _pal != null:
		_pal.call("set_night_mode", 1)
	TranslationServer.set_locale("tr")
	screen.refresh()
	await process_frame
	_check(screen.title_label.text == tr("ALBUM_TITLE") and screen.title_label.text != "ALBUM_TITLE",
		"AlbumScreen updates to Turkish in night mode (%s)" % screen.title_label.text)

	screen.close_detail()
	_check(not screen.is_detail_open(), "close_detail closes modal")

	root.remove_child(screen)
	screen.free()


func _test_main_menu_album_button() -> void:
	_reset_save()
	if _gs != null:
		_gs.set("current_level", 1)
	var menu_script: GDScript = load(MAIN_MENU_PATH) as GDScript
	var menu: Control = menu_script.new() as Control
	menu.size = SCREEN_SIZE
	root.add_child(menu)
	await process_frame

	var btn: Button = menu.get("album_button") as Button
	var dot: Control = menu.get("album_dot") as Control
	_check(btn != null and not btn.disabled, "MainMenu AlbumButton is enabled")
	_check(dot != null and not dot.visible, "MainMenu album_dot is hidden when no unseen cats")

	CatAlbumScript.unlock("common_01", true)
	menu.call("_refresh_album")
	_check(dot != null and dot.visible, "MainMenu album_dot appears when an unseen cat is unlocked")

	CatAlbumScript.mark_all_seen()
	menu.call("_refresh_album")
	_check(dot != null and not dot.visible, "MainMenu album_dot hides once seen")

	root.remove_child(menu)
	menu.free()
	await process_frame
	var t0: int = Time.get_ticks_msec()
	while not LevelRepository._prebuilding.is_empty() and Time.get_ticks_msec() - t0 < 30000:
		await process_frame


func _test_game_screen_big_bed_and_golden() -> void:
	_reset_save()
	if _gs != null:
		_gs.set("current_level", 2)
	var game_script: GDScript = load(GAME_SCREEN_PATH) as GDScript
	var screen: Control = game_script.new() as Control
	screen.size = SCREEN_SIZE
	root.add_child(screen)
	await process_frame

	# Clean tutorial nodes if any.
	for child: Node in screen.get_children():
		if child.name == "TutorialDirector":
			child.queue_free()

	# Simulate Big Bed level 10 solved through _on_level_solved -> unlocks common_01 & queues SignatureCard.
	var lvl: LevelData = screen.get("level") as LevelData
	lvl.tag = "big_bed"
	screen.set("_played_level", 10)
	screen.set("won", false)
	screen.set("_owner_card_done", false)
	screen.set("_signature_card_done", false)
	screen.call("_on_level_solved")
	_check(CatAlbumScript.is_unlocked("common_01"), "Solving Big Bed level 10 unlocks common_01 in CatAlbum")
	_check(str(screen.get("_unlocked_cat_id")) == "common_01", "GameScreen queues common_01 for reveal card")

	screen.call("_show_complete_overlay")
	var sig_card: Control = screen.get("signature_card") as Control
	_check(sig_card != null and bool(sig_card.call("is_open")) and str(sig_card.get("cat_id")) == "common_01",
		"Big Bed reveal opens SignatureCard for common_01 before result card")
	if sig_card != null:
		sig_card.call("close")
	await create_timer(0.4).timeout
	var overlay: Control = screen.get("complete_overlay") as Control
	_check(overlay != null and overlay.visible, "LevelCompleteOverlay opens after Big Bed cat reveal card")

	# Simulate Golden Guest marking on level 15.
	lvl.tag = ""
	screen.set("_played_level", 15)
	screen.call("_mark_signature_guest")
	var g_idx: int = int(screen.get("_golden_guest_idx"))
	_check(g_idx >= 0, "Level 15 marks a Golden Guest cat (idx=%d)" % g_idx)
	var bv: BoardView = screen.get("board_view") as BoardView
	var g_cv: CatView = bv.cat_view_at(lvl.cats[g_idx].pos) if (bv != null and g_idx >= 0) else null
	_check(g_cv != null and g_cv.golden_aura, "Golden Guest CatView has golden_aura enabled")

	screen.queue_free()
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
