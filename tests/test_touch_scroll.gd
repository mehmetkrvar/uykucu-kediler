extends SceneTree
## Automated touch-scrolling tests for TouchScroll across all 5 scrollable UI screens:
## AlbumScreen, SettingsScreen, CatHouseScreen, ZenScreen, and PajamaScreen.
## Pushes real Android-style paired InputEventScreenTouch/Drag + emulated InputEventMouseButton/Motion
## events through Viewport.push_input() to verify:
##   - Dragging on cards (PanelContainer) and tiles/buttons (Button) scrolls smoothly without snagging
##   - Dragging cancels button presses (no accidental click on release)
##   - Follow-up taps right after dragging still work (gui.mouse_focus_mask is never stranded)
##   - Vertical swipes on HSlider scroll and restore slider value; horizontal drags adjust the slider
##   - Modal overlays (Album detail, Cat House comfort) block scrolling behind them
##   - Momentum coasting continues smoothly after flick and stops on hide / settle
## Uses a temp save path and restores all globals on exit.
## Run: godot --headless --path . --script res://tests/test_touch_scroll.gd

const TouchScrollScript = preload("res://scripts/ui/touch_scroll.gd")
const AlbumScreenScript = preload("res://scripts/ui/album_screen.gd")
const SettingsScreenScript = preload("res://scripts/ui/settings_screen.gd")
const CatHouseScreenScript = preload("res://scripts/ui/cat_house_screen.gd")
const ZenScreenScript = preload("res://scripts/ui/zen_screen.gd")
const PajamaScreenScript = preload("res://scripts/ui/pajama_screen.gd")
const CatCatalogScript = preload("res://scripts/core/cat_catalog.gd")
const CatAlbumScript = preload("res://scripts/core/cat_album.gd")
const AppSettingsScript = preload("res://scripts/core/app_settings.gd")

const TEST_SAVE: String = "user://test_touch_scroll_save.json"
const VIEW_SIZE: Vector2 = Vector2(720.0, 1280.0)

var _passed: int = 0
var _failed: int = 0
var _sm: Node
var _gs: Node
var _pal: Node
var _router: Node
var _audio: Node
var _old_path: String = ""
var _old_level: int = 1
var _old_fish: int = 100
var _old_night: int = 0
var _old_warm: bool = true
var _old_hour: int = -1
var _old_locale: String = "en"
var _old_transitioning: bool = false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_sm = root.get_node_or_null(^"SaveManager")
	_gs = root.get_node_or_null(^"GameState")
	_pal = root.get_node_or_null(^"Palette")
	_router = root.get_node_or_null(^"Router")
	_audio = root.get_node_or_null(^"Audio")
	_check(_sm != null and _gs != null and _pal != null and _router != null, "autoloads present")
	if _sm == null or _gs == null or _pal == null or _router == null:
		_finish()
		return

	_old_path = str(_sm.get("save_path"))
	_old_level = int(_gs.get("current_level"))
	_old_fish = int(_gs.get("fish"))
	_old_night = int(_pal.get("night_mode"))
	_old_warm = bool(_pal.get("warm_night"))
	_old_hour = int(_pal.get("hour_override"))
	_old_locale = TranslationServer.get_locale()
	_old_transitioning = bool(_router.get("_transitioning"))

	_delete_test_files()
	_sm.set("save_path", TEST_SAVE)
	_router.set("_transitioning", true)
	_reset_save()

	# Size root window cleanly so global rects match 720x1280 portrait mobile viewport.
	root.size = Vector2i(int(VIEW_SIZE.x), int(VIEW_SIZE.y))

	await _test_album_screen()
	await _test_settings_screen()
	await _test_cat_house_screen()
	await _test_zen_screen()
	await _test_pajama_screen()

	# Restore globals cleanly.
	var timer: Timer = _sm.get("_debounce_timer") as Timer
	if timer != null:
		timer.stop()
	_router.set("_transitioning", _old_transitioning)
	_gs.set("current_level", _old_level)
	_gs.set("fish", _old_fish)
	_pal.set("hour_override", _old_hour)
	_pal.set("warm_night", _old_warm)
	_pal.call("set_night_mode", _old_night)
	TranslationServer.set_locale(_old_locale)
	_sm.set("save_path", _old_path)
	_sm.call("load_data")
	if _audio != null and _audio.has_method("apply_settings"):
		_audio.call("apply_settings")
	_delete_test_files()
	_check(str(_sm.get("save_path")) == _old_path, "save_path restored")
	_check(not FileAccess.file_exists(TEST_SAVE), "temp save deleted")
	_finish()


func _test_album_screen() -> void:
	_reset_save()
	# Unlock first 15 cats so tiles are populated and clickable.
	var cats: Array[Dictionary] = CatCatalogScript.all()
	for i: int in range(mini(15, cats.size())):
		CatAlbumScript.unlock(str(cats[i]["id"]))

	var screen: AlbumScreenScript = AlbumScreenScript.new()
	var holder: Control = _mount(screen, VIEW_SIZE)
	await _settle()

	_check(screen.scroll_container is TouchScrollScript, "AlbumScreen uses TouchScroll")
	_check(not screen.scroll_container.follow_focus, "AlbumScreen follow_focus disabled")

	var first_id: String = str(cats[0]["id"])
	var tile: Button = screen.tiles[first_id] as Button
	_check(tile != null, "AlbumScreen tile 0 exists")
	_check(tile.mouse_filter == Control.MOUSE_FILTER_PASS, "AlbumScreen tile has MOUSE_FILTER_PASS")

	# 1) Touch down directly on a cat tile button and drag UP 200 px -> must scroll and NOT open modal.
	var start: Vector2 = _center_of(tile)
	await _touch_drag(start, start + Vector2(0.0, -200.0), 8)
	_check(screen.scroll_container.scroll_vertical >= 100, "AlbumScreen scrolls when dragging on cat tile (got %d)" % screen.scroll_container.scroll_vertical)
	_check(not screen.is_detail_open(), "AlbumScreen drag on tile does NOT trigger click/modal")

	# Wait for coasting to settle (or stop cleanly).
	screen.scroll_container.scroll_vertical = 0
	(screen.scroll_container as TouchScrollScript).call("_stop_all")
	await _settle()

	# 2) Follow-up tap on a DIFFERENT tile right after drag -> confirms mouse_focus_mask wasn't stuck!
	var second_id: String = str(cats[1]["id"])
	var tile2: Button = screen.tiles[second_id] as Button
	var tap_pos: Vector2 = _center_of(tile2)
	await _touch_tap(tap_pos)
	_check(screen.is_detail_open(), "AlbumScreen follow-up tap after drag opens cat detail")
	_check(screen.detail_cat_id == second_id, "AlbumScreen detail opened for tapped cat (%s)" % screen.detail_cat_id)

	# 3) While detail_overlay modal is open, dragging must NOT scroll AlbumScroll underneath!
	var scroll_before_modal_drag: int = screen.scroll_container.scroll_vertical
	await _touch_drag(Vector2(360.0, 760.0), Vector2(360.0, 480.0), 6)
	_check(screen.scroll_container.scroll_vertical == scroll_before_modal_drag, "AlbumScreen modal blocks scroll underneath")

	screen.close_detail()
	await _settle()
	_unmount(holder)


func _test_settings_screen() -> void:
	_reset_save()
	var screen: SettingsScreenScript = SettingsScreenScript.new()
	var holder: Control = _mount(screen, VIEW_SIZE)
	await _settle()

	_check(screen.scroll is TouchScrollScript, "SettingsScreen uses TouchScroll")
	var ts: TouchScrollScript = screen.scroll as TouchScrollScript

	# Verify section cards (PanelContainer) were converted to MOUSE_FILTER_PASS.
	var panels: Array = screen.get("_section_panels") as Array
	_check(panels.size() >= 4, "SettingsScreen has section panels")
	var first_panel: PanelContainer = panels[0] as PanelContainer
	_check(first_panel.mouse_filter == Control.MOUSE_FILTER_PASS, "SettingsScreen section card is MOUSE_FILTER_PASS")

	# 1) Drag directly on a section card (PanelContainer) -> scrolls down cleanly!
	var card_pt: Vector2 = first_panel.get_global_rect().position + Vector2(30.0, 24.0)
	await _touch_drag(card_pt, card_pt + Vector2(0.0, -180.0), 6)
	_check(screen.scroll.scroll_vertical >= 90, "SettingsScreen scrolls when dragging on PanelContainer card (got %d)" % screen.scroll.scroll_vertical)

	# Reset to top cleanly.
	ts.call("_stop_all")
	screen.scroll.scroll_vertical = 0
	await _settle()

	# 2) Drag directly on a button (LangEN button) -> scrolls without changing language!
	var locale_before: String = TranslationServer.get_locale()
	var en_btn_pt: Vector2 = _center_of(screen.lang_en_button)
	var tr_btn_pt: Vector2 = _center_of(screen.lang_tr_button)
	var drag_btn_pt: Vector2 = en_btn_pt if locale_before.begins_with("tr") else tr_btn_pt
	await _touch_drag(drag_btn_pt, drag_btn_pt + Vector2(0.0, -180.0), 6)
	_check(screen.scroll.scroll_vertical >= 90, "SettingsScreen scrolls when dragging on Button (got %d)" % screen.scroll.scroll_vertical)
	_check(TranslationServer.get_locale() == locale_before, "SettingsScreen drag on language Button did NOT switch locale")

	# 2b) Drag directly on haptics_toggle Button -> scrolls without flipping haptics!
	ts.call("_stop_all")
	screen.scroll.scroll_vertical = 0
	await _settle()
	var haptics_before: bool = AppSettingsScript.is_haptics()
	var hap_pt: Vector2 = _center_of(screen.haptics_toggle)
	await _touch_drag(hap_pt, hap_pt + Vector2(0.0, -180.0), 6)
	_check(screen.scroll.scroll_vertical >= 90, "SettingsScreen scrolls when dragging on haptics toggle Button (got %d)" % screen.scroll.scroll_vertical)
	_check(AppSettingsScript.is_haptics() == haptics_before, "SettingsScreen drag on haptics toggle did NOT flip haptics")

	# Reset to top cleanly.
	ts.call("_stop_all")
	screen.scroll.scroll_vertical = 0
	await _settle()

	# 3) Vertical swipe directly on music_slider -> scrolls AND restores exact music_slider.value!
	screen.music_slider.value = 0.5
	await _settle()
	var slider_before: float = screen.music_slider.value
	var slider_rect: Rect2 = screen.music_slider.get_global_rect()
	# Touch off-center (75% across track) so naive HSlider touch-down would jump value to ~0.75!
	var slider_pt: Vector2 = Vector2(slider_rect.position.x + slider_rect.size.x * 0.75, slider_rect.get_center().y)
	await _touch_drag(slider_pt, slider_pt + Vector2(0.0, -180.0), 6)
	_check(screen.scroll.scroll_vertical >= 90, "SettingsScreen vertical swipe on HSlider scrolls (got %d)" % screen.scroll.scroll_vertical)
	_check(is_equal_approx(screen.music_slider.value, slider_before), "SettingsScreen vertical swipe restores HSlider value (expected %.2f got %.2f)" % [slider_before, screen.music_slider.value])

	# Reset to top cleanly.
	ts.call("_stop_all")
	screen.scroll.scroll_vertical = 0
	await _settle()

	# 4) Horizontal drag on music_slider -> adjusts slider and does NOT scroll!
	var slider_left: Vector2 = Vector2(slider_rect.position.x + slider_rect.size.x * 0.2, slider_rect.get_center().y)
	var slider_right: Vector2 = Vector2(slider_rect.position.x + slider_rect.size.x * 0.85, slider_rect.get_center().y)
	await _touch_drag(slider_left, slider_right, 6)
	_check(screen.scroll.scroll_vertical == 0, "SettingsScreen horizontal drag on HSlider does NOT scroll")
	_check(not ts.is_dragging(), "SettingsScreen not in scroll drag after horizontal slider gesture")
	_check(screen.music_slider.value >= 0.7, "SettingsScreen horizontal drag moved HSlider value (got %.2f)" % screen.music_slider.value)

	# 5) Momentum coasting + visibility-hide cancellation.
	ts.call("_stop_all")
	screen.scroll.scroll_vertical = 0
	await _settle()
	await _touch_drag(Vector2(360.0, 900.0), Vector2(360.0, 620.0), 4)
	_check(ts.is_coasting(), "SettingsScreen enters momentum coasting after flick")
	var v_after_release: int = screen.scroll.scroll_vertical
	for _i: int in range(6):
		ts._process(0.03)
	_check(screen.scroll.scroll_vertical > v_after_release, "SettingsScreen momentum coasting continues scrolling (%d -> %d)" % [v_after_release, screen.scroll.scroll_vertical])

	# Hiding the screen stops coasting immediately.
	screen.visible = false
	await _settle()
	_check(not ts.is_coasting(), "TouchScroll stops coasting when hidden")
	_unmount(holder)


func _test_cat_house_screen() -> void:
	_reset_save()
	# Unlock 15 cats so CatsScroll overflows vertically!
	var cats: Array[Dictionary] = CatCatalogScript.all()
	for i: int in range(mini(15, cats.size())):
		CatAlbumScript.unlock(str(cats[i]["id"]))

	var screen: CatHouseScreenScript = CatHouseScreenScript.new()
	var holder: Control = _mount(screen, VIEW_SIZE)
	await _settle()

	var slot_scroll: TouchScrollScript = screen.get("_slot_scroll") as TouchScrollScript
	var opt_scroll: TouchScrollScript = screen.get("_opt_scroll") as TouchScrollScript
	var cats_scroll: TouchScrollScript = screen.get("_cats_scroll") as TouchScrollScript
	_check(slot_scroll != null and opt_scroll != null and cats_scroll != null, "CatHouseScreen uses TouchScroll for all 3 scroll areas")

	# 1) Horizontal drag directly across slot buttons in SlotScroll.
	var sofa_btn: Button = screen.slot_buttons["sofa"] as Button
	var rug_btn: Button = screen.slot_buttons["rug"] as Button
	var slot_before: String = screen.active_slot
	var drag_start: Vector2 = _center_of(rug_btn)
	await _touch_drag(drag_start, drag_start + Vector2(-220.0, 0.0), 6)
	_check(slot_scroll.scroll_horizontal >= 80, "CatHouseScreen SlotScroll drags horizontally on buttons (got %d)" % slot_scroll.scroll_horizontal)
	_check(screen.active_slot == slot_before, "CatHouseScreen horizontal drag on SlotScroll did NOT falsely select slot")

	# Follow-up tap on a slot button works cleanly.
	slot_scroll.call("_stop_all")
	slot_scroll.scroll_horizontal = 0
	await _settle()
	await _touch_tap(_center_of(rug_btn))
	_check(screen.active_slot == "rug", "CatHouseScreen follow-up tap on slot button selects rug")
	_check(sofa_btn.mouse_filter == Control.MOUSE_FILTER_PASS, "CatHouseScreen slot button is MOUSE_FILTER_PASS")

	# 2) Switch to CATS panel and drag vertically directly on a cat picker button.
	screen.set_mode(CatHouseScreenScript.PanelMode.CATS)
	await _settle()
	var first_cat_id: String = str(cats[0]["id"])
	var pick_btn: Button = screen.cat_picker_buttons[first_cat_id] as Button
	_check(pick_btn != null, "CatHouseScreen cat picker button exists")
	var pick_pt: Vector2 = _center_of(pick_btn)
	await _touch_drag(pick_pt, pick_pt + Vector2(0.0, -180.0), 6)
	_check(cats_scroll.scroll_vertical >= 60, "CatHouseScreen CatsScroll drags vertically on cat cards (got %d)" % cats_scroll.scroll_vertical)

	# 3) Comfort overlay modal blocks CatsScroll underneath.
	cats_scroll.call("_stop_all")
	var before_comfort: int = cats_scroll.scroll_vertical
	screen.open_comfort_modal()
	await _settle()
	await _touch_drag(Vector2(360.0, 900.0), Vector2(360.0, 700.0), 6)
	_check(cats_scroll.scroll_vertical == before_comfort, "CatHouseScreen comfort modal blocks scroll underneath")
	screen.close_comfort_modal()
	await _settle()
	_unmount(holder)


func _test_zen_screen() -> void:
	_reset_save()
	_gs.set("current_level", 35)   # Unlock Zen Mode.
	var screen: ZenScreenScript = ZenScreenScript.new()
	# Compact height (720x980) guarantees Zen config cards overflow vertically on shorter phones too.
	var holder: Control = _mount(screen, Vector2(720.0, 980.0))
	await _settle()

	_check(screen.config_scroll is TouchScrollScript, "ZenScreen uses TouchScroll")
	var size_btn: Button = screen.size_buttons[0]
	var w_before: int = int(screen.config["width"])
	var h_before: int = int(screen.config["height"])
	var pt: Vector2 = _center_of(size_btn)
	await _touch_drag(pt, pt + Vector2(0.0, -180.0), 6)
	_check(screen.config_scroll.scroll_vertical >= 60, "ZenScreen scrolls vertically when dragging on size buttons (got %d)" % screen.config_scroll.scroll_vertical)
	_check(int(screen.config["width"]) == w_before and int(screen.config["height"]) == h_before, "ZenScreen drag on size button did NOT change size")
	_unmount(holder)


func _test_pajama_screen() -> void:
	_reset_save()
	var screen: PajamaScreenScript = PajamaScreenScript.new()
	# Compact height (720x960) guarantees 7 pajama stage cards overflow vertically.
	var holder: Control = _mount(screen, Vector2(720.0, 960.0))
	await _settle()

	var stage_scroll: TouchScrollScript = screen.get("_stage_scroll") as TouchScrollScript
	_check(stage_scroll != null, "PajamaScreen uses TouchScroll")
	var sel_before: int = screen.selected_stage
	var btn_idx: int = 1 if sel_before != 1 else 2
	var btn: Button = screen.stage_buttons[btn_idx]
	_check(btn.mouse_filter == Control.MOUSE_FILTER_PASS, "PajamaScreen stage card has MOUSE_FILTER_PASS")

	var pt: Vector2 = _center_of(btn)
	await _touch_drag(pt, pt + Vector2(0.0, -180.0), 6)
	_check(stage_scroll.scroll_vertical >= 50, "PajamaScreen scrolls when dragging on stage card (got %d)" % stage_scroll.scroll_vertical)
	_check(screen.selected_stage == sel_before, "PajamaScreen drag on stage card did NOT change selected stage")
	_unmount(holder)


## Simulates Android single-finger drag with BOTH ScreenTouch/Drag and emulated Mouse events.
func _touch_drag(from: Vector2, to: Vector2, steps: int) -> void:
	var st_down: InputEventScreenTouch = InputEventScreenTouch.new()
	st_down.index = 0
	st_down.pressed = true
	st_down.position = from
	root.push_input(st_down)

	var mb_down: InputEventMouseButton = InputEventMouseButton.new()
	mb_down.button_index = MOUSE_BUTTON_LEFT
	mb_down.pressed = true
	mb_down.position = from
	mb_down.global_position = from
	root.push_input(mb_down)

	var prev: Vector2 = from
	for i: int in range(1, steps + 1):
		await process_frame
		var cur: Vector2 = from.lerp(to, float(i) / float(steps))
		var sd: InputEventScreenDrag = InputEventScreenDrag.new()
		sd.index = 0
		sd.position = cur
		sd.relative = cur - prev
		root.push_input(sd)

		var mm: InputEventMouseMotion = InputEventMouseMotion.new()
		mm.position = cur
		mm.global_position = cur
		mm.relative = cur - prev
		mm.button_mask = MOUSE_BUTTON_MASK_LEFT
		root.push_input(mm)
		prev = cur

	await process_frame
	var st_up: InputEventScreenTouch = InputEventScreenTouch.new()
	st_up.index = 0
	st_up.pressed = false
	st_up.position = to
	root.push_input(st_up)

	var mb_up: InputEventMouseButton = InputEventMouseButton.new()
	mb_up.button_index = MOUSE_BUTTON_LEFT
	mb_up.pressed = false
	mb_up.position = to
	mb_up.global_position = to
	root.push_input(mb_up)
	await process_frame


## Simulates Android single-finger tap with paired ScreenTouch + emulated MouseButton.
func _touch_tap(pos: Vector2) -> void:
	var st_down: InputEventScreenTouch = InputEventScreenTouch.new()
	st_down.index = 0
	st_down.pressed = true
	st_down.position = pos
	root.push_input(st_down)

	var mb_down: InputEventMouseButton = InputEventMouseButton.new()
	mb_down.button_index = MOUSE_BUTTON_LEFT
	mb_down.pressed = true
	mb_down.position = pos
	mb_down.global_position = pos
	root.push_input(mb_down)

	await process_frame

	var st_up: InputEventScreenTouch = InputEventScreenTouch.new()
	st_up.index = 0
	st_up.pressed = false
	st_up.position = pos
	root.push_input(st_up)

	var mb_up: InputEventMouseButton = InputEventMouseButton.new()
	mb_up.button_index = MOUSE_BUTTON_LEFT
	mb_up.pressed = false
	mb_up.position = pos
	mb_up.global_position = pos
	root.push_input(mb_up)
	await process_frame
	await process_frame


func _mount(screen: Control, sz: Vector2) -> Control:
	var holder: Control = Control.new()
	holder.position = Vector2.ZERO
	holder.size = sz
	root.add_child(holder)
	holder.add_child(screen)
	return holder


func _unmount(holder: Control) -> void:
	holder.queue_free()


func _settle() -> void:
	for _i: int in range(4):
		await process_frame


func _center_of(ctrl: Control) -> Vector2:
	return ctrl.get_global_rect().get_center()


func _reset_save() -> void:
	_sm.call("save_data", {})
	_sm.call("load_data")
	_gs.set("current_level", 1)
	_gs.set("fish", 100)
	AppSettingsScript.reset_to_defaults()


func _delete_test_files() -> void:
	for p: String in [TEST_SAVE, TEST_SAVE + ".bak", TEST_SAVE + ".tmp"]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))


func _check(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		printerr("FAIL: ", msg)


func _finish() -> void:
	print("test_touch_scroll: %d passed, %d failed" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)
