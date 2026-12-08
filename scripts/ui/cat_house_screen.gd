class_name CatHouseScreen
extends Control

## Day 21 (design 10.1-10.5): the Cat House screen for Living Room & Bedroom.
## Features room switching (with Bedroom unlock card), interactive CatHouseRoomView,
## 10-slot x 4-style furniture shop/equipper, album cat hosting picker (up to 6/room),
## Comfort Score & daily bonus modal, and Photo Mode with filters & Polaroid capture.

const SafeAreaContainerScript = preload("res://scripts/ui/safe_area_container.gd")
const TouchScrollScript = preload("res://scripts/ui/touch_scroll.gd")
const FishIconScript = preload("res://scripts/ui/fish_icon.gd")
const CatDataScript = preload("res://scripts/core/cat_data.gd")
const CatViewScript = preload("res://scripts/board/cat_view.gd")
const CatCatalogScript = preload("res://scripts/core/cat_catalog.gd")
const CatAlbumScript = preload("res://scripts/core/cat_album.gd")
const CatalogScript = preload("res://scripts/core/cat_house_catalog.gd")
const CatHouseScript = preload("res://scripts/core/cat_house.gd")
const RoomViewScript = preload("res://scripts/ui/cat_house_room_view.gd")
const PaletteScript = preload("res://scripts/autoload/palette.gd")
const THEME_PATH: String = "res://ui/theme/main_theme.tres"

enum PanelMode { FURNITURE, CATS }

const CORNER_DETAIL: int = 12
const MIN_BUTTON_HEIGHT: float = 84.0
const ROOM_VIEW_MIN_HEIGHT: float = 400.0

var safe_area_container: SafeAreaContainerScript
var top_bar: HBoxContainer
var back_button: Button
var comfort_button: Button
var comfort_dot: Control
var fish_counter: PanelContainer
var fish_label: Label
var photo_button: Button
var room_tabs_row: HBoxContainer
var room_tab_buttons: Dictionary = {}   # room_id -> Button
var room_frame: PanelContainer
var room_view: RoomViewScript
var bedroom_lock_overlay: PanelContainer
var bedroom_lock_label: Label
var buy_bedroom_button: Button

var bottom_panel: VBoxContainer
var mode_furniture_button: Button
var mode_cats_button: Button
var furniture_panel: VBoxContainer
var slot_buttons: Dictionary = {}       # slot -> Button
var option_grid: GridContainer
var option_buttons: Dictionary = {}     # item_id -> Button
var cats_panel: VBoxContainer
var cats_grid: GridContainer
var cat_picker_buttons: Dictionary = {} # cat_id -> Button
var cats_empty_card: PanelContainer
var cats_empty_label: Label
var cats_open_album_button: Button

# Photo Mode controls.
var photo_bar: VBoxContainer
var filter_buttons: Dictionary = {}     # StringName -> Button
var snap_button: Button
var exit_photo_button: Button
var flash_rect: ColorRect
var toast_pill: PanelContainer
var toast_label: Label

# Comfort Bonus modal.
var comfort_overlay: Control
var comfort_backdrop: ColorRect
var comfort_card: PanelContainer
var comfort_modal_title: Label
var comfort_score_label: Label
var comfort_breakdown_label: Label
var comfort_milestones_label: Label
var claim_bonus_button: Button
var comfort_close_button: Button

var active_room: String = CatalogScript.ROOM_LIVING
var active_mode: PanelMode = PanelMode.FURNITURE
var active_slot: String = "sofa"
var photo_mode: bool = false
var last_photo_path: String = ""

var _background: ColorRect
var _fish_badge: FishIconScript
var _toast_tween: Tween = null
var _flash_tween: Tween = null
var _comfort_open: bool = false
var _option_refs: Dictionary = {}
var _cat_refs: Dictionary = {}
var _slot_scroll: TouchScrollScript
var _opt_scroll: TouchScrollScript
var _cats_scroll: TouchScrollScript
var _bedroom_preview: _StylePreviewBanner
var _slot_header_panel: PanelContainer
var _slot_header_icon: TextureRect
var _slot_header_label: Label
var _slot_header_preview: _StylePreviewBanner


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if theme == null and ResourceLoader.exists(THEME_PATH):
		theme = load(THEME_PATH) as Theme
	CatHouseScript.sync_room_unlocks()
	CatHouseScript.on_daily_visit()
	_build_ui()
	_connect_signals()
	refresh()


func _exit_tree() -> void:
	_kill_tweens()
	_disconnect_signals()


func _notification(what: int) -> void:
	if not is_node_ready():
		return
	match what:
		NOTIFICATION_TRANSLATION_CHANGED:
			refresh()
		NOTIFICATION_WM_GO_BACK_REQUEST:
			_handle_back()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		var vp: Viewport = get_viewport()
		if vp != null:
			vp.set_input_as_handled()
		_handle_back()


func refresh() -> void:
	if room_view == null:
		return
	CatHouseScript.sync_room_unlocks()
	_refresh_top_bar()
	_refresh_room_tabs()
	_refresh_room_stage()
	_refresh_bottom_panel()
	_refresh_photo_bar()
	if _comfort_open:
		_refresh_comfort_modal()
	_apply_palette()
	AppSettings.apply_accessibility_to_tree(self)


func set_room(room_id: String) -> void:
	if not CatalogScript.ROOM_ORDER.has(room_id):
		return
	active_room = room_id
	refresh()


func set_mode(mode: PanelMode) -> void:
	active_mode = mode
	_refresh_bottom_panel()
	_apply_palette()


func set_slot(slot: String) -> void:
	if not CatalogScript.SLOTS.has(slot):
		return
	active_slot = slot
	_refresh_slot_header()
	_rebuild_options()
	_apply_palette()


func set_photo_mode(on: bool) -> void:
	photo_mode = on
	if room_view != null:
		room_view.paused_wandering = on
		if not on:
			room_view.filter_mode = RoomViewScript.FILTER_NORMAL
			room_view.photo_caption = ""
		else:
			room_view.photo_caption = "%s  ·  %s" % [tr(CatalogScript.room_name_key(active_room)), DailyPuzzle.today()]
	top_bar.visible = not on
	room_tabs_row.visible = not on
	bottom_panel.visible = not on
	photo_bar.visible = on
	room_frame.size_flags_vertical = Control.SIZE_EXPAND_FILL if on else Control.SIZE_SHRINK_CENTER
	_refresh_photo_bar()
	_apply_palette()


func set_photo_filter(f: StringName) -> void:
	if not RoomViewScript.FILTERS.has(f):
		return
	if room_view != null:
		room_view.filter_mode = f
		room_view.photo_caption = "%s  ·  %s" % [tr(CatalogScript.room_name_key(active_room)), DailyPuzzle.today()]
	_apply_palette()


func is_comfort_modal_open() -> bool:
	return _comfort_open


func open_comfort_modal() -> void:
	if comfort_overlay == null:
		return
	_comfort_open = true
	comfort_overlay.visible = true
	comfort_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_refresh_comfort_modal()
	_apply_palette()
	UiWidgets.modal_open(comfort_overlay, comfort_card)


func close_comfort_modal() -> void:
	if not _comfort_open or comfort_overlay == null:
		return
	_comfort_open = false
	UiWidgets.cancel_modal_tween(comfort_overlay, comfort_card)
	comfort_overlay.visible = false
	comfort_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE


## Captures the current room view into user://cat_house_photos/ (safe headless) and records the memory.
func snap_photo() -> String:
	var fname: String = "house_%s_%d.png" % [active_room, int(Time.get_unix_time_from_system())]
	var full_path: String = CatHouseScript.PHOTOS_DIR.path_join(fname)
	var filter_name: String = String(room_view.filter_mode) if room_view != null else "normal"
	if DisplayServer.get_name() != "headless" and is_inside_tree() and get_viewport() != null:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(CatHouseScript.PHOTOS_DIR))
		var tex: ViewportTexture = get_viewport().get_texture()
		if tex != null:
			var img: Image = tex.get_image()
			if img != null and room_frame != null:
				var gr: Rect2 = room_frame.get_global_rect()
				var region: Rect2i = Rect2i(
					clampi(int(gr.position.x), 0, img.get_width() - 1),
					clampi(int(gr.position.y), 0, img.get_height() - 1),
					clampi(int(gr.size.x), 1, img.get_width()),
					clampi(int(gr.size.y), 1, img.get_height())
				)
				if region.position.x + region.size.x <= img.get_width() and region.position.y + region.size.y <= img.get_height():
					img = img.get_region(region)
				img.save_png(full_path)
	CatHouseScript.record_photo(fname, active_room, filter_name)
	last_photo_path = full_path
	_play_sfx(&"ui_tap")
	_play_flash()
	_show_toast(tr("HOUSE_PHOTO_SAVED"))
	return full_path


# ---------------------------------------------------------------------------
# UI construction
# ---------------------------------------------------------------------------

func _build_ui() -> void:
	_background = ColorRect.new()
	_background.name = "Background"
	_background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_background)

	safe_area_container = SafeAreaContainerScript.new()
	safe_area_container.name = "SafeAreaContainer"
	add_child(safe_area_container)

	var content: VBoxContainer = VBoxContainer.new()
	content.name = "Content"
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 12)
	safe_area_container.add_child(content)

	_build_top_bar(content)
	_build_room_tabs(content)
	_build_room_stage(content)
	_build_bottom_panel(content)
	_build_photo_bar(content)
	_build_comfort_modal()
	_build_flash_and_toast()


func _build_top_bar(content: VBoxContainer) -> void:
	top_bar = HBoxContainer.new()
	top_bar.name = "TopBar"
	top_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_bar.add_theme_constant_override("separation", 10)
	content.add_child(top_bar)

	back_button = Button.new()
	back_button.name = "BackButton"
	back_button.custom_minimum_size = Vector2(124.0, MIN_BUTTON_HEIGHT)
	back_button.add_theme_font_size_override("font_size", 24)
	back_button.pressed.connect(_on_back_pressed)
	ArtAssets.apply_button_icon(back_button, ArtAssets.icon("back"), 24, 6)
	UiTheme.attach_press_feel(back_button)
	top_bar.add_child(back_button)

	comfort_button = Button.new()
	comfort_button.name = "ComfortButton"
	comfort_button.custom_minimum_size = Vector2(164.0, MIN_BUTTON_HEIGHT)
	comfort_button.add_theme_font_size_override("font_size", 22)
	comfort_button.pressed.connect(_on_comfort_pressed)
	ArtAssets.apply_button_icon(comfort_button, ArtAssets.icon("heart"), 24, 6)
	UiTheme.attach_press_feel(comfort_button)
	top_bar.add_child(comfort_button)

	var cdot: _Dot = _Dot.new()
	cdot.name = "ComfortDot"
	cdot.visible = false
	comfort_button.add_child(cdot)
	comfort_dot = cdot
	comfort_button.resized.connect(_place_comfort_dot)

	var spacer: Control = Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_bar.add_child(spacer)

	fish_counter = PanelContainer.new()
	fish_counter.name = "FishCounter"
	fish_counter.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	fish_counter.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_bar.add_child(fish_counter)

	var frow: HBoxContainer = HBoxContainer.new()
	frow.alignment = BoxContainer.ALIGNMENT_CENTER
	frow.add_theme_constant_override("separation", 8)
	frow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fish_counter.add_child(frow)

	_fish_badge = FishIconScript.new()
	_fish_badge.name = "FishBadge"
	_fish_badge.custom_minimum_size = Vector2(28.0, 20.0)
	_fish_badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	frow.add_child(_fish_badge)

	fish_label = _make_label("FishLabel", 25, HORIZONTAL_ALIGNMENT_CENTER)
	frow.add_child(fish_label)

	photo_button = Button.new()
	photo_button.name = "PhotoButton"
	photo_button.custom_minimum_size = Vector2(124.0, MIN_BUTTON_HEIGHT)
	photo_button.add_theme_font_size_override("font_size", 22)
	photo_button.pressed.connect(_on_photo_pressed)
	ArtAssets.apply_button_icon(photo_button, ArtAssets.icon("camera"), 24, 6)
	UiTheme.attach_press_feel(photo_button)
	top_bar.add_child(photo_button)


func _build_room_tabs(content: VBoxContainer) -> void:
	room_tabs_row = HBoxContainer.new()
	room_tabs_row.name = "RoomTabs"
	room_tabs_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	room_tabs_row.add_theme_constant_override("separation", 12)
	content.add_child(room_tabs_row)

	room_tab_buttons.clear()
	for rid: String in CatalogScript.ROOM_ORDER:
		var btn: Button = Button.new()
		btn.name = "RoomTab_" + rid
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(0.0, 62.0)
		btn.add_theme_font_size_override("font_size", 24)
		btn.pressed.connect(_on_room_tab_pressed.bind(rid))
		UiTheme.attach_press_feel(btn)
		room_tabs_row.add_child(btn)
		room_tab_buttons[rid] = btn


func _build_room_stage(content: VBoxContainer) -> void:
	room_frame = PanelContainer.new()
	room_frame.name = "RoomFrame"
	room_frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	room_frame.custom_minimum_size = Vector2(0.0, ROOM_VIEW_MIN_HEIGHT)
	room_frame.clip_contents = true
	content.add_child(room_frame)

	var holder: Control = Control.new()
	holder.name = "RoomHolder"
	holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	room_frame.add_child(holder)

	room_view = RoomViewScript.new()
	room_view.name = "CatHouseRoomView"
	room_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	holder.add_child(room_view)

	# Locked Bedroom overlay inside the room frame.
	bedroom_lock_overlay = PanelContainer.new()
	bedroom_lock_overlay.name = "BedroomLockOverlay"
	bedroom_lock_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bedroom_lock_overlay.visible = false
	holder.add_child(bedroom_lock_overlay)

	var lock_center: CenterContainer = CenterContainer.new()
	lock_center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lock_center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	bedroom_lock_overlay.add_child(lock_center)

	var lock_box: VBoxContainer = VBoxContainer.new()
	lock_box.custom_minimum_size = Vector2(520.0, 0.0)
	lock_box.add_theme_constant_override("separation", 14)
	lock_center.add_child(lock_box)

	_bedroom_preview = _StylePreviewBanner.new()
	_bedroom_preview.name = "BedroomPreview"
	_bedroom_preview.custom_minimum_size = Vector2(0.0, 148.0)
	_bedroom_preview.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_bedroom_preview.texture = ArtAssets.cat_house_room(CatalogScript.ROOM_BEDROOM, 2)
	_bedroom_preview.center_icon = ArtAssets.icon("lock")
	_bedroom_preview.primary = Color("#A2B7C8")
	_bedroom_preview.secondary = Color("#EFE3CE")
	_bedroom_preview.accent = Color("#6A7F94")
	lock_box.add_child(_bedroom_preview)

	bedroom_lock_label = _make_label("BedroomLockLabel", 25, HORIZONTAL_ALIGNMENT_CENTER)
	bedroom_lock_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lock_box.add_child(bedroom_lock_label)

	buy_bedroom_button = Button.new()
	buy_bedroom_button.name = "BuyBedroomButton"
	buy_bedroom_button.custom_minimum_size = Vector2(0.0, 92.0)
	buy_bedroom_button.add_theme_font_size_override("font_size", 26)
	buy_bedroom_button.pressed.connect(_on_buy_bedroom_pressed)
	UiTheme.attach_press_feel(buy_bedroom_button)
	lock_box.add_child(buy_bedroom_button)


func _build_bottom_panel(content: VBoxContainer) -> void:
	bottom_panel = VBoxContainer.new()
	bottom_panel.name = "BottomPanel"
	bottom_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bottom_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	bottom_panel.add_theme_constant_override("separation", 10)
	content.add_child(bottom_panel)

	var mode_row: HBoxContainer = HBoxContainer.new()
	mode_row.name = "ModeRow"
	mode_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mode_row.add_theme_constant_override("separation", 12)
	bottom_panel.add_child(mode_row)

	mode_furniture_button = Button.new()
	mode_furniture_button.name = "ModeFurnitureButton"
	mode_furniture_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mode_furniture_button.custom_minimum_size = Vector2(0.0, 60.0)
	mode_furniture_button.add_theme_font_size_override("font_size", 23)
	mode_furniture_button.pressed.connect(_on_mode_pressed.bind(PanelMode.FURNITURE))
	ArtAssets.apply_button_icon(mode_furniture_button, ArtAssets.slot_icon("sofa"), 24, 8)
	UiTheme.attach_press_feel(mode_furniture_button)
	mode_row.add_child(mode_furniture_button)

	mode_cats_button = Button.new()
	mode_cats_button.name = "ModeCatsButton"
	mode_cats_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mode_cats_button.custom_minimum_size = Vector2(0.0, 60.0)
	mode_cats_button.add_theme_font_size_override("font_size", 23)
	mode_cats_button.pressed.connect(_on_mode_pressed.bind(PanelMode.CATS))
	ArtAssets.apply_button_icon(mode_cats_button, ArtAssets.icon("album"), 24, 8)
	UiTheme.attach_press_feel(mode_cats_button)
	mode_row.add_child(mode_cats_button)

	# Furniture sub-panel: 10 horizontal slot pills + active style header + 2x2 style cards.
	furniture_panel = VBoxContainer.new()
	furniture_panel.name = "FurniturePanel"
	furniture_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	furniture_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	furniture_panel.add_theme_constant_override("separation", 8)
	bottom_panel.add_child(furniture_panel)

	_slot_scroll = TouchScrollScript.new()
	_slot_scroll.name = "SlotScroll"
	_slot_scroll.custom_minimum_size = Vector2(0.0, 66.0)
	_slot_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_slot_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	furniture_panel.add_child(_slot_scroll)

	var slot_row: HBoxContainer = HBoxContainer.new()
	slot_row.name = "SlotRow"
	slot_row.add_theme_constant_override("separation", 8)
	_slot_scroll.add_child(slot_row)

	slot_buttons.clear()
	for slot: String in CatalogScript.SLOTS:
		var sbtn: Button = Button.new()
		sbtn.name = "Slot_" + slot
		sbtn.custom_minimum_size = Vector2(144.0, 58.0)
		sbtn.add_theme_font_size_override("font_size", 20)
		sbtn.pressed.connect(_on_slot_pressed.bind(slot))
		var stex: Texture2D = ArtAssets.slot_icon(slot)
		if stex != null:
			ArtAssets.apply_button_icon(sbtn, stex, 26, 7)
		UiTheme.attach_press_feel(sbtn)
		slot_row.add_child(sbtn)
		slot_buttons[slot] = sbtn
	_slot_scroll.fix_child_filters()

	# Compact style header showing active slot icon, equipped style name, and room style preview.
	_slot_header_panel = PanelContainer.new()
	_slot_header_panel.name = "StyleHeader"
	_slot_header_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_slot_header_panel.custom_minimum_size = Vector2(0.0, 52.0)
	_slot_header_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	furniture_panel.add_child(_slot_header_panel)

	var sh_row: HBoxContainer = HBoxContainer.new()
	sh_row.name = "StyleHeaderRow"
	sh_row.add_theme_constant_override("separation", 10)
	sh_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_slot_header_panel.add_child(sh_row)

	_slot_header_icon = ArtAssets.make_icon_rect(ArtAssets.slot_icon(active_slot), Vector2(32.0, 32.0), "SlotHeaderIcon")
	_slot_header_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sh_row.add_child(_slot_header_icon)

	_slot_header_label = _make_label("SlotHeaderLabel", 20, HORIZONTAL_ALIGNMENT_LEFT)
	_slot_header_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_slot_header_label.clip_text = true
	_slot_header_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	sh_row.add_child(_slot_header_label)

	_slot_header_preview = _StylePreviewBanner.new()
	_slot_header_preview.name = "StyleHeaderPreview"
	_slot_header_preview.custom_minimum_size = Vector2(88.0, 40.0)
	_slot_header_preview.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sh_row.add_child(_slot_header_preview)

	_opt_scroll = TouchScrollScript.new()
	_opt_scroll.name = "OptionScroll"
	_opt_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_opt_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_opt_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	furniture_panel.add_child(_opt_scroll)

	option_grid = GridContainer.new()
	option_grid.name = "OptionGrid"
	option_grid.columns = 2
	option_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	option_grid.add_theme_constant_override("h_separation", 12)
	option_grid.add_theme_constant_override("v_separation", 12)
	_opt_scroll.add_child(option_grid)

	# Cats sub-panel: unlocked album cats grid or empty-state prompt.
	cats_panel = VBoxContainer.new()
	cats_panel.name = "CatsPanel"
	cats_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cats_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cats_panel.visible = false
	bottom_panel.add_child(cats_panel)

	cats_empty_card = PanelContainer.new()
	cats_empty_card.name = "CatsEmptyCard"
	cats_empty_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cats_empty_card.visible = false
	cats_panel.add_child(cats_empty_card)

	var empty_box: VBoxContainer = VBoxContainer.new()
	empty_box.add_theme_constant_override("separation", 14)
	cats_empty_card.add_child(empty_box)

	cats_empty_label = _make_label("CatsEmptyLabel", 23, HORIZONTAL_ALIGNMENT_CENTER)
	cats_empty_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	empty_box.add_child(cats_empty_label)

	cats_open_album_button = Button.new()
	cats_open_album_button.name = "OpenAlbumButton"
	cats_open_album_button.custom_minimum_size = Vector2(0.0, 80.0)
	cats_open_album_button.add_theme_font_size_override("font_size", 24)
	cats_open_album_button.pressed.connect(_on_open_album_pressed)
	ArtAssets.apply_button_icon(cats_open_album_button, ArtAssets.icon("album"), 26, 8)
	UiTheme.attach_press_feel(cats_open_album_button)
	empty_box.add_child(cats_open_album_button)

	_cats_scroll = TouchScrollScript.new()
	_cats_scroll.name = "CatsScroll"
	_cats_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cats_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_cats_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	cats_panel.add_child(_cats_scroll)

	cats_grid = GridContainer.new()
	cats_grid.name = "CatsGrid"
	cats_grid.columns = 3
	cats_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cats_grid.add_theme_constant_override("h_separation", 10)
	cats_grid.add_theme_constant_override("v_separation", 10)
	_cats_scroll.add_child(cats_grid)


func _build_photo_bar(content: VBoxContainer) -> void:
	photo_bar = VBoxContainer.new()
	photo_bar.name = "PhotoBar"
	photo_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	photo_bar.add_theme_constant_override("separation", 12)
	photo_bar.visible = false
	content.add_child(photo_bar)

	var f_row: HBoxContainer = HBoxContainer.new()
	f_row.name = "FilterRow"
	f_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	f_row.add_theme_constant_override("separation", 8)
	photo_bar.add_child(f_row)

	filter_buttons.clear()
	for f: StringName in RoomViewScript.FILTERS:
		var btn: Button = Button.new()
		btn.name = "PhotoFilter_" + String(f)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(0.0, 62.0)
		btn.add_theme_font_size_override("font_size", 19)
		btn.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		btn.pressed.connect(_on_filter_pressed.bind(f))
		UiTheme.attach_press_feel(btn)
		f_row.add_child(btn)
		filter_buttons[f] = btn

	var act_row: HBoxContainer = HBoxContainer.new()
	act_row.name = "PhotoActions"
	act_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	act_row.add_theme_constant_override("separation", 14)
	photo_bar.add_child(act_row)

	exit_photo_button = Button.new()
	exit_photo_button.name = "ExitPhotoButton"
	exit_photo_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	exit_photo_button.custom_minimum_size = Vector2(0.0, 96.0)
	exit_photo_button.add_theme_font_size_override("font_size", 28)
	exit_photo_button.pressed.connect(_on_exit_photo_pressed)
	UiTheme.attach_press_feel(exit_photo_button)
	act_row.add_child(exit_photo_button)

	snap_button = Button.new()
	snap_button.name = "SnapButton"
	snap_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	snap_button.size_flags_stretch_ratio = 1.6
	snap_button.custom_minimum_size = Vector2(0.0, 96.0)
	snap_button.add_theme_font_size_override("font_size", 30)
	snap_button.pressed.connect(_on_snap_pressed)
	ArtAssets.apply_button_icon(snap_button, ArtAssets.icon("camera"), 28, 10)
	UiTheme.attach_press_feel(snap_button)
	act_row.add_child(snap_button)


func _build_comfort_modal() -> void:
	comfort_overlay = Control.new()
	comfort_overlay.name = "ComfortOverlay"
	comfort_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	comfort_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	comfort_overlay.visible = false
	add_child(comfort_overlay)

	comfort_backdrop = ColorRect.new()
	comfort_backdrop.name = "ComfortBackdrop"
	comfort_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	comfort_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	comfort_backdrop.gui_input.connect(_on_comfort_backdrop_input)
	comfort_overlay.add_child(comfort_backdrop)

	var safe_m: SafeAreaContainerScript = SafeAreaContainerScript.new()
	safe_m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	comfort_overlay.add_child(safe_m)

	var center: CenterContainer = CenterContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	safe_m.add_child(center)

	comfort_card = PanelContainer.new()
	comfort_card.name = "ComfortCard"
	comfort_card.custom_minimum_size = Vector2(590.0, 0.0)
	comfort_card.mouse_filter = Control.MOUSE_FILTER_STOP
	center.add_child(comfort_card)

	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 14)
	comfort_card.add_child(vbox)

	comfort_modal_title = _make_label("ComfortTitle", 34, HORIZONTAL_ALIGNMENT_CENTER)
	vbox.add_child(comfort_modal_title)

	comfort_score_label = _make_label("ComfortScore", 44, HORIZONTAL_ALIGNMENT_CENTER)
	vbox.add_child(comfort_score_label)

	comfort_breakdown_label = _make_label("ComfortBreakdown", 22, HORIZONTAL_ALIGNMENT_CENTER)
	comfort_breakdown_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(comfort_breakdown_label)

	comfort_milestones_label = _make_label("ComfortMilestones", 22, HORIZONTAL_ALIGNMENT_LEFT)
	comfort_milestones_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(comfort_milestones_label)

	claim_bonus_button = Button.new()
	claim_bonus_button.name = "ClaimBonusButton"
	claim_bonus_button.custom_minimum_size = Vector2(0.0, 92.0)
	claim_bonus_button.add_theme_font_size_override("font_size", 26)
	claim_bonus_button.pressed.connect(_on_claim_bonus_pressed)
	UiTheme.attach_press_feel(claim_bonus_button)
	vbox.add_child(claim_bonus_button)

	comfort_close_button = Button.new()
	comfort_close_button.name = "ComfortCloseButton"
	comfort_close_button.custom_minimum_size = Vector2(0.0, 84.0)
	comfort_close_button.add_theme_font_size_override("font_size", 26)
	comfort_close_button.pressed.connect(_on_comfort_close_pressed)
	UiTheme.attach_press_feel(comfort_close_button)
	vbox.add_child(comfort_close_button)


func _build_flash_and_toast() -> void:
	flash_rect = ColorRect.new()
	flash_rect.name = "PhotoFlash"
	flash_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	flash_rect.color = Color(1.0, 1.0, 1.0, 0.0)
	flash_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(flash_rect)

	var toast_layer: Control = Control.new()
	toast_layer.name = "ToastLayer"
	toast_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	toast_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(toast_layer)

	toast_pill = PanelContainer.new()
	toast_pill.name = "ToastPill"
	toast_pill.visible = false
	toast_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toast_layer.add_child(toast_pill)

	toast_label = _make_label("ToastLabel", 24, HORIZONTAL_ALIGNMENT_CENTER)
	toast_pill.add_child(toast_label)


func _make_label(node_name: String, font_size: int, align: HorizontalAlignment) -> Label:
	var lbl: Label = Label.new()
	lbl.name = node_name
	lbl.horizontal_alignment = align
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.add_theme_font_size_override("font_size", font_size)
	return lbl


# ---------------------------------------------------------------------------
# Refreshing UI
# ---------------------------------------------------------------------------

func _refresh_top_bar() -> void:
	back_button.text = tr("BACK")
	var comfort: int = CatHouseScript.comfort_score()
	comfort_button.text = _format_tr("HOUSE_COMFORT_PILL", comfort)
	if comfort_dot != null:
		comfort_dot.visible = CatHouseScript.can_claim_daily_bonus()
		_place_comfort_dot()
	fish_label.text = LocaleUtil.format_number(_current_fish())
	photo_button.text = tr("HOUSE_PHOTO")


func _place_comfort_dot() -> void:
	if comfort_button == null or comfort_dot == null:
		return
	comfort_dot.size = Vector2(14.0, 14.0)
	comfort_dot.position = Vector2(maxf(0.0, comfort_button.size.x - 20.0), 6.0)


func _refresh_room_tabs() -> void:
	for rid: String in CatalogScript.ROOM_ORDER:
		var btn: Button = room_tab_buttons[rid] as Button
		var unlocked: bool = CatHouseScript.is_room_unlocked(rid)
		var base_name: String = tr(CatalogScript.room_name_key(rid))
		btn.text = base_name if unlocked else ("%s · %s" % [base_name, tr("HOUSE_LOCKED_SHORT")])
		var tab_icon: Texture2D = null
		if rid == CatalogScript.ROOM_LIVING:
			tab_icon = ArtAssets.icon("house")
		elif unlocked:
			tab_icon = ArtAssets.icon("moon")
		else:
			tab_icon = ArtAssets.icon("lock")
		if tab_icon != null:
			ArtAssets.apply_button_icon(btn, tab_icon, 22, 8)
		else:
			btn.icon = null


func _refresh_room_stage() -> void:
	var unlocked: bool = CatHouseScript.is_room_unlocked(active_room)
	bedroom_lock_overlay.visible = not unlocked
	room_view.visible = unlocked
	if unlocked:
		room_view.refresh_room(active_room)
	else:
		if _bedroom_preview != null:
			_bedroom_preview.texture = ArtAssets.cat_house_room(CatalogScript.ROOM_BEDROOM, 2)
			_bedroom_preview.is_night = _is_night_mode()
			_bedroom_preview.queue_redraw()
		var pat: String = tr("HOUSE_BEDROOM_LOCK_TEXT")
		bedroom_lock_label.text = pat % [CatalogScript.BEDROOM_UNLOCK_COMFORT, CatalogScript.BEDROOM_UNLOCK_LEVEL] \
				if pat.count("%d") == 2 else pat
		buy_bedroom_button.text = _format_tr("HOUSE_UNLOCK_NOW", CatalogScript.BEDROOM_UNLOCK_PRICE)
		buy_bedroom_button.disabled = not CatHouseScript.can_buy_bedroom()


func _refresh_bottom_panel() -> void:
	var unlocked: bool = CatHouseScript.is_room_unlocked(active_room)
	bottom_panel.visible = (not photo_mode) and unlocked
	if not unlocked:
		return
	mode_furniture_button.text = tr("HOUSE_TAB_FURNITURE")
	var hosted_n: int = CatHouseScript.room_cats(active_room).size()
	mode_cats_button.text = _format_tr2("HOUSE_TAB_CATS", hosted_n, CatHouseScript.MAX_CATS_PER_ROOM)
	furniture_panel.visible = (active_mode == PanelMode.FURNITURE)
	cats_panel.visible = (active_mode == PanelMode.CATS)

	for slot: String in CatalogScript.SLOTS:
		var sbtn: Button = slot_buttons[slot] as Button
		sbtn.text = tr(CatalogScript.slot_name_key(active_room, slot))

	if active_mode == PanelMode.FURNITURE:
		_refresh_slot_header()
		_rebuild_options()
	else:
		_rebuild_cats_picker()


func _style_preview_texture(style: int) -> Texture2D:
	match style:
		0:
			return ArtAssets.cat_house_room(CatalogScript.ROOM_LIVING, 0)
		1:
			return ArtAssets.cat_house_room(CatalogScript.ROOM_LIVING, 1)
		2:
			return ArtAssets.cat_house_room(CatalogScript.ROOM_BEDROOM, 2)
		_:
			return ArtAssets.cat_house_room(CatalogScript.ROOM_BEDROOM, 3)


func _dominant_style(room_id: String) -> int:
	var eq: Dictionary = CatHouseScript.equipped_for_room(room_id)
	var counts: PackedInt32Array = PackedInt32Array([0, 0, 0, 0])
	for slot_v: Variant in eq.keys():
		var item: Dictionary = CatalogScript.get_item(str(eq[slot_v]))
		if not item.is_empty():
			var s_idx: int = clampi(int(item["style"]), 0, 3)
			counts[s_idx] += 1
	var best_style: int = 0
	var best_count: int = -1
	for s_idx: int in range(4):
		if counts[s_idx] > best_count:
			best_count = counts[s_idx]
			best_style = s_idx
	return best_style


func _refresh_slot_header() -> void:
	if _slot_header_panel == null:
		return
	var stex: Texture2D = ArtAssets.slot_icon(active_slot)
	if _slot_header_icon != null:
		_slot_header_icon.texture = stex
		_slot_header_icon.visible = (stex != null)
	var slot_name: String = tr(CatalogScript.slot_name_key(active_room, active_slot))
	var eq_id: String = CatHouseScript.equipped_item(active_room, active_slot)
	var eq_item: Dictionary = CatalogScript.get_item(eq_id)
	var dom_style: int = _dominant_style(active_room)
	if not eq_item.is_empty():
		var eq_style: int = int(eq_item["style"])
		_slot_header_label.text = "%s  ·  %s" % [slot_name, tr(CatalogScript.style_name_key(eq_style))]
		dom_style = eq_style
	else:
		_slot_header_label.text = "%s  ·  %s" % [slot_name, tr(CatalogScript.style_name_key(dom_style))]
	if _slot_header_preview != null:
		_slot_header_preview.texture = _style_preview_texture(dom_style)
		var sample_items: Array[Dictionary] = CatalogScript.items_for_slot(active_room, active_slot)
		if dom_style >= 0 and dom_style < sample_items.size():
			var si: Dictionary = sample_items[dom_style]
			_slot_header_preview.primary = si["primary"] as Color
			_slot_header_preview.secondary = si["secondary"] as Color
			_slot_header_preview.accent = si["accent"] as Color
		_slot_header_preview.is_night = _is_night_mode()
		_slot_header_preview.queue_redraw()


func _rebuild_options() -> void:
	for child: Node in option_grid.get_children():
		option_grid.remove_child(child)
		child.queue_free()
	option_buttons.clear()
	_option_refs.clear()

	var equipped_id: String = CatHouseScript.equipped_item(active_room, active_slot)
	var fish_now: int = _current_fish()
	var slot_tex: Texture2D = ArtAssets.slot_icon(active_slot)
	var check_tex: Texture2D = ArtAssets.icon("check")
	var night: bool = _is_night_mode()

	for item: Dictionary in CatalogScript.items_for_slot(active_room, active_slot):
		var iid: String = str(item["id"])
		var style: int = int(item["style"])
		var owned: bool = CatHouseScript.is_owned(iid)
		var is_eq: bool = (iid == equipped_id)
		var price: int = int(item["price"])
		var can_buy: bool = owned or fish_now >= price

		var btn: Button = Button.new()
		btn.name = "Opt_" + iid
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(0.0, 206.0)
		btn.disabled = not can_buy
		btn.pressed.connect(_on_option_pressed.bind(iid))
		UiTheme.attach_press_feel(btn)

		var vbox: VBoxContainer = VBoxContainer.new()
		vbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		vbox.offset_left = 10.0
		vbox.offset_right = -10.0
		vbox.offset_top = 8.0
		vbox.offset_bottom = -8.0
		vbox.add_theme_constant_override("separation", 5)
		vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
		btn.add_child(vbox)

		var banner: _StylePreviewBanner = _StylePreviewBanner.new()
		banner.name = "StylePreview"
		banner.custom_minimum_size = Vector2(0.0, 92.0)
		banner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		banner.texture = _style_preview_texture(style)
		banner.badge_icon = slot_tex
		banner.primary = item["primary"] as Color
		banner.secondary = item["secondary"] as Color
		banner.accent = item["accent"] as Color
		banner.equipped = is_eq
		banner.is_night = night
		vbox.add_child(banner)

		var top_r: HBoxContainer = HBoxContainer.new()
		top_r.add_theme_constant_override("separation", 6)
		top_r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vbox.add_child(top_r)

		var swatch: _Swatch = _Swatch.new()
		swatch.custom_minimum_size = Vector2(54.0, 20.0)
		swatch.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		swatch.c1 = item["primary"] as Color
		swatch.c2 = item["secondary"] as Color
		swatch.c3 = item["accent"] as Color
		top_r.add_child(swatch)

		var sp: Control = Control.new()
		sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
		top_r.add_child(sp)

		var comf_lbl: Label = _make_label("Comfort", 18, HORIZONTAL_ALIGNMENT_RIGHT)
		comf_lbl.text = _format_tr("HOUSE_ITEM_COMFORT", int(item["comfort"]))
		top_r.add_child(comf_lbl)

		var name_lbl: Label = _make_label("StyleName", 20, HORIZONTAL_ALIGNMENT_LEFT)
		name_lbl.text = tr(CatalogScript.style_name_key(style))
		name_lbl.clip_text = true
		name_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		vbox.add_child(name_lbl)

		var status_row: HBoxContainer = HBoxContainer.new()
		status_row.add_theme_constant_override("separation", 6)
		status_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vbox.add_child(status_row)

		if is_eq and check_tex != null:
			var chk_icon: TextureRect = ArtAssets.make_icon_rect(check_tex, Vector2(18.0, 18.0), "EquippedCheck")
			chk_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			status_row.add_child(chk_icon)
		elif not owned:
			var f_icon: FishIconScript = FishIconScript.new()
			f_icon.custom_minimum_size = Vector2(22.0, 16.0)
			f_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			status_row.add_child(f_icon)

		var status_lbl: Label = _make_label("Status", 20, HORIZONTAL_ALIGNMENT_LEFT)
		if is_eq:
			status_lbl.text = tr("HOUSE_EQUIPPED")
		elif owned:
			status_lbl.text = tr("HOUSE_EQUIP")
		else:
			status_lbl.text = LocaleUtil.format_number(price)
		status_row.add_child(status_lbl)

		option_grid.add_child(btn)
		option_buttons[iid] = btn
		_option_refs[iid] = {
			"btn": btn,
			"equipped": is_eq,
			"owned": owned,
			"name": name_lbl,
			"comf": comf_lbl,
			"status": status_lbl,
			"banner": banner,
		}
	if _opt_scroll != null:
		_opt_scroll.fix_child_filters()


func _rebuild_cats_picker() -> void:
	for child: Node in cats_grid.get_children():
		cats_grid.remove_child(child)
		child.queue_free()
	cat_picker_buttons.clear()
	_cat_refs.clear()

	var unlocked_cats: PackedStringArray = CatAlbumScript.unlocked_ids()
	cats_empty_card.visible = unlocked_cats.is_empty()
	if unlocked_cats.is_empty():
		cats_empty_label.text = tr("HOUSE_NO_CATS")
		cats_open_album_button.text = tr("HOUSE_OPEN_ALBUM")
		return

	var here: PackedStringArray = CatHouseScript.room_cats(active_room)
	for cid: String in unlocked_cats:
		var cat: Dictionary = CatCatalogScript.get_cat(cid)
		var golden: bool = CatAlbumScript.is_golden_fur(cid)
		var in_this: bool = here.has(cid)
		var other_room: String = CatHouseScript.cat_room(cid)
		var in_other: bool = (not in_this) and (not other_room.is_empty())

		var btn: Button = Button.new()
		btn.name = "PickCat_" + cid
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(0.0, 178.0)
		btn.pressed.connect(_on_cat_pick_pressed.bind(cid))
		UiTheme.attach_press_feel(btn)

		var vbox: VBoxContainer = VBoxContainer.new()
		vbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		vbox.offset_left = 8.0
		vbox.offset_right = -8.0
		vbox.offset_top = 8.0
		vbox.offset_bottom = -8.0
		vbox.add_theme_constant_override("separation", 2)
		vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
		btn.add_child(vbox)

		var pc: CenterContainer = CenterContainer.new()
		pc.size_flags_vertical = Control.SIZE_EXPAND_FILL
		pc.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vbox.add_child(pc)

		var portrait_tex: Texture2D = ArtAssets.album_cat(cid)
		if portrait_tex != null:
			var portrait: _CatPortrait = _CatPortrait.new()
			portrait.name = "CatPortrait"
			portrait.custom_minimum_size = Vector2(96.0, 96.0)
			portrait.texture = portrait_tex
			portrait.golden = golden
			pc.add_child(portrait)
		else:
			var dummy: CatDataScript = CatDataScript.new()
			dummy.kind = CatDataScript.Kind.NORMAL
			dummy.number = 1
			var cv: CatViewScript = CatViewScript.new()
			cv.custom_minimum_size = Vector2(96.0, 96.0)
			cv.show_badge = false
			cv.custom_look = CatCatalogScript.look(cid, golden)
			cv.golden_aura = golden
			cv.setup(dummy)
			pc.add_child(cv)

		var name_lbl: Label = _make_label("CatName", 19, HORIZONTAL_ALIGNMENT_CENTER)
		name_lbl.text = tr(str(cat["name_key"]))
		name_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		vbox.add_child(name_lbl)

		var badge_lbl: Label = _make_label("CatStatus", 16, HORIZONTAL_ALIGNMENT_CENTER)
		if in_this:
			badge_lbl.text = tr("HOUSE_CAT_HERE")
		elif in_other:
			badge_lbl.text = tr(CatalogScript.room_name_key(other_room))
		else:
			badge_lbl.text = _format_tr("HOUSE_CAT_FRIEND", CatAlbumScript.friendship_level(cid))
		vbox.add_child(badge_lbl)

		cats_grid.add_child(btn)
		cat_picker_buttons[cid] = btn
		_cat_refs[cid] = {
			"btn": btn,
			"in_this": in_this,
			"name": name_lbl,
			"badge": badge_lbl,
		}
	if _cats_scroll != null:
		_cats_scroll.fix_child_filters()


func _refresh_photo_bar() -> void:
	for f: StringName in RoomViewScript.FILTERS:
		var btn: Button = filter_buttons[f] as Button
		btn.text = tr("HOUSE_FILTER_%s" % String(f).to_upper())
	snap_button.text = tr("HOUSE_SNAP")
	exit_photo_button.text = tr("CLOSE")


func _refresh_comfort_modal() -> void:
	var total: int = CatHouseScript.comfort_score()
	var liv: int = CatHouseScript.room_comfort(CatalogScript.ROOM_LIVING)
	var liv_h: int = CatHouseScript.room_harmony_bonus(CatalogScript.ROOM_LIVING)
	comfort_modal_title.text = tr("HOUSE_COMFORT_TITLE")
	comfort_score_label.text = str(total)
	if CatHouseScript.is_room_unlocked(CatalogScript.ROOM_BEDROOM):
		var bed: int = CatHouseScript.room_comfort(CatalogScript.ROOM_BEDROOM)
		var bed_h: int = CatHouseScript.room_harmony_bonus(CatalogScript.ROOM_BEDROOM)
		comfort_breakdown_label.text = "%s: %d (+%d)  ·  %s: %d (+%d)" % [
			tr("HOUSE_ROOM_LIVING"), liv, liv_h, tr("HOUSE_ROOM_BEDROOM"), bed, bed_h
		]
	else:
		comfort_breakdown_label.text = "%s: %d (%s +%d)" % [
			tr("HOUSE_ROOM_LIVING"), liv, tr("HOUSE_HARMONY"), liv_h
		]
	var lines: PackedStringArray = PackedStringArray()
	for i: int in range(CatHouseScript.COMFORT_THRESHOLDS.size()):
		var th: int = CatHouseScript.COMFORT_THRESHOLDS[i]
		var f_b: int = CatHouseScript.COMFORT_DAILY_FISH[i]
		var mark: String = "✓ " if total >= th else "○ "
		var line: String = mark + (_format_tr2("HOUSE_BONUS_TIER", th, f_b))
		if th >= CatHouseScript.WEEKLY_HINT_COMFORT:
			line += " + " + tr("HOUSE_BONUS_WEEKLY_HINT")
		lines.append(line)
	comfort_milestones_label.text = "\n".join(lines)

	var can_claim: bool = CatHouseScript.can_claim_daily_bonus()
	var daily_f: int = CatHouseScript.daily_bonus_fish(total)
	if can_claim:
		claim_bonus_button.disabled = false
		claim_bonus_button.text = _format_tr("HOUSE_CLAIM_BONUS", daily_f)
	elif daily_f <= 0:
		claim_bonus_button.disabled = true
		claim_bonus_button.text = _format_tr("HOUSE_NEED_COMFORT", CatHouseScript.COMFORT_THRESHOLDS[0])
	else:
		claim_bonus_button.disabled = true
		claim_bonus_button.text = tr("HOUSE_CLAIMED_TODAY")
	comfort_close_button.text = tr("CLOSE")


# ---------------------------------------------------------------------------
# Palette styling
# ---------------------------------------------------------------------------

func _apply_palette() -> void:
	if _background == null:
		return
	var is_night: bool = _is_night_mode()
	var bg_col: Color = _palette_color("bg")
	var text_col: Color = _palette_color("text")
	var grid_col: Color = _palette_color("grid")
	var positive_col: Color = _palette_color("positive")
	var border_col: Color = grid_col.lightened(0.14) if is_night else grid_col.darkened(0.08)
	var shadow_col: Color = Color(0.0, 0.0, 0.0, 0.28) if is_night else Color(text_col.r, text_col.g, text_col.b, 0.14)
	var soft_text: Color = Color(text_col.r, text_col.g, text_col.b, 0.72)
	var on_accent: Color = bg_col if is_night else text_col

	UiTheme.apply_screen_backdrop(_background)
	UiTheme.apply_scroll(_slot_scroll)
	UiTheme.apply_scroll(_opt_scroll)
	UiTheme.apply_scroll(_cats_scroll)
	fish_label.add_theme_color_override("font_color", text_col)
	_apply_button_palette(back_button, grid_col, border_col, text_col, shadow_col, 12.0)
	_apply_button_palette(comfort_button, _palette_blanket_color(0), border_col, on_accent, shadow_col, 12.0)
	_apply_button_palette(photo_button, _palette_blanket_color(3), border_col, on_accent, shadow_col, 12.0)

	var dot: _Dot = comfort_dot as _Dot
	if dot != null:
		dot.color = _palette_blanket_color(5).darkened(0.12)
		dot.rim = bg_col
		dot.queue_redraw()

	var f_style: StyleBoxFlat = _make_box(grid_col, 24, border_col, 2, shadow_col, 4, Vector2(0.0, 2.0))
	_set_margins(f_style, 16.0, 10.0)
	fish_counter.add_theme_stylebox_override("panel", f_style)
	if _fish_badge != null:
		_fish_badge.queue_redraw()

	# Room tabs.
	for rid: String in CatalogScript.ROOM_ORDER:
		var btn: Button = room_tab_buttons[rid] as Button
		if rid == active_room:
			_apply_button_palette(btn, positive_col, positive_col.darkened(0.12), on_accent, shadow_col, 12.0, 22, 10.0)
		else:
			_apply_button_palette(btn, grid_col, border_col, soft_text, Color(0, 0, 0, 0), 12.0, 22, 10.0)

	var frame_style: StyleBoxFlat = _make_box(grid_col, 24, border_col, 3, shadow_col, 8, Vector2(0.0, 4.0))
	room_frame.add_theme_stylebox_override("panel", frame_style)

	var lock_style: StyleBoxFlat = _make_box(bg_col.lerp(grid_col, 0.55), 22, border_col, 2, Color(0, 0, 0, 0), 0, Vector2.ZERO)
	_set_margins(lock_style, 24.0, 20.0)
	bedroom_lock_overlay.add_theme_stylebox_override("panel", lock_style)
	if _bedroom_preview != null:
		_bedroom_preview.is_night = is_night
		_bedroom_preview.border_col = border_col
		_bedroom_preview.queue_redraw()
	bedroom_lock_label.add_theme_color_override("font_color", text_col)
	_apply_button_palette(buy_bedroom_button, _palette_blanket_color(4), border_col, on_accent, shadow_col, 20.0)

	# Mode buttons.
	var furn_active: bool = (active_mode == PanelMode.FURNITURE)
	_apply_button_palette(mode_furniture_button, _palette_blanket_color(1) if furn_active else grid_col,
		border_col, on_accent if furn_active else soft_text, shadow_col if furn_active else Color(0, 0, 0, 0), 12.0, 20, 8.0)
	_apply_button_palette(mode_cats_button, _palette_blanket_color(5) if not furn_active else grid_col,
		border_col, on_accent if not furn_active else soft_text, shadow_col if not furn_active else Color(0, 0, 0, 0), 12.0, 20, 8.0)

	# Slot buttons & active style header.
	for slot: String in CatalogScript.SLOTS:
		var sbtn: Button = slot_buttons[slot] as Button
		var active: bool = (slot == active_slot)
		if active:
			_apply_button_palette(sbtn, _palette_blanket_color(2), border_col, on_accent, shadow_col, 12.0, 18, 6.0)
		else:
			_apply_button_palette(sbtn, grid_col, border_col, soft_text, Color(0, 0, 0, 0), 12.0, 18, 6.0)

	if _slot_header_panel != null:
		var sh_fill: Color = grid_col.lightened(0.05) if is_night else bg_col.lightened(0.24)
		var sh_style: StyleBoxFlat = _make_box(sh_fill, 18, border_col, 2, Color(0, 0, 0, 0), 0, Vector2.ZERO)
		_set_margins(sh_style, 12.0, 6.0)
		_slot_header_panel.add_theme_stylebox_override("panel", sh_style)
	if _slot_header_label != null:
		_slot_header_label.add_theme_color_override("font_color", text_col)
	if _slot_header_preview != null:
		_slot_header_preview.is_night = is_night
		_slot_header_preview.border_col = border_col
		_slot_header_preview.queue_redraw()

	# Furniture option cards.
	for iid_v: Variant in _option_refs.keys():
		var r: Dictionary = _option_refs[iid_v] as Dictionary
		var btn: Button = r["btn"] as Button
		var is_eq: bool = bool(r["equipped"])
		var fill: Color = positive_col.lerp(bg_col, 0.65) if is_eq else (grid_col.lightened(0.06) if is_night else bg_col.lightened(0.28))
		var b_col: Color = positive_col if is_eq else border_col
		_apply_button_palette(btn, fill, b_col, text_col, shadow_col, 10.0, 20, 8.0)
		(r["name"] as Label).add_theme_color_override("font_color", text_col)
		(r["comf"] as Label).add_theme_color_override("font_color", soft_text)
		(r["status"] as Label).add_theme_color_override("font_color", positive_col.darkened(0.25 if not is_night else 0.0) if is_eq else text_col)
		var banner: _StylePreviewBanner = r.get("banner", null) as _StylePreviewBanner
		if banner != null:
			banner.is_night = is_night
			banner.border_col = positive_col if is_eq else border_col
			banner.queue_redraw()

	# Cats picker cards.
	var empty_style: StyleBoxFlat = _make_box(grid_col, 24, border_col, 2, shadow_col, 4, Vector2(0.0, 2.0))
	_set_margins(empty_style, 24.0, 24.0)
	cats_empty_card.add_theme_stylebox_override("panel", empty_style)
	cats_empty_label.add_theme_color_override("font_color", text_col)
	_apply_button_palette(cats_open_album_button, positive_col, positive_col.darkened(0.12), on_accent, shadow_col, 20.0)

	for cid_v: Variant in _cat_refs.keys():
		var cr: Dictionary = _cat_refs[cid_v] as Dictionary
		var cbtn: Button = cr["btn"] as Button
		var in_this: bool = bool(cr["in_this"])
		var fill: Color = positive_col.lerp(bg_col, 0.62) if in_this else (grid_col.lightened(0.05) if is_night else bg_col.lightened(0.28))
		_apply_button_palette(cbtn, fill, positive_col if in_this else border_col, text_col, shadow_col, 6.0, 20, 6.0)
		(cr["name"] as Label).add_theme_color_override("font_color", text_col)
		(cr["badge"] as Label).add_theme_color_override("font_color", soft_text)

	# Photo bar.
	var cur_f: StringName = room_view.filter_mode if room_view != null else RoomViewScript.FILTER_NORMAL
	for f: StringName in RoomViewScript.FILTERS:
		var fb: Button = filter_buttons[f] as Button
		if f == cur_f:
			_apply_button_palette(fb, _palette_blanket_color(4), border_col, on_accent, shadow_col, 8.0, 18, 8.0)
		else:
			_apply_button_palette(fb, grid_col, border_col, soft_text, Color(0, 0, 0, 0), 8.0, 18, 8.0)
	_apply_button_palette(exit_photo_button, grid_col, border_col, text_col, shadow_col, 16.0)
	_apply_button_palette(snap_button, positive_col, positive_col.darkened(0.12), on_accent, shadow_col, 20.0)

	# Comfort modal.
	UiWidgets.style_modal(comfort_backdrop, comfort_card)
	for lbl: Label in [comfort_modal_title, comfort_score_label, comfort_milestones_label]:
		lbl.add_theme_color_override("font_color", text_col)
	comfort_breakdown_label.add_theme_color_override("font_color", soft_text)
	_apply_button_palette(claim_bonus_button, _palette_blanket_color(4), border_col, on_accent, shadow_col, 18.0)
	_apply_button_palette(comfort_close_button, positive_col, positive_col.darkened(0.12), on_accent, shadow_col, 18.0)

	var t_style: StyleBoxFlat = _make_box(text_col, 20, border_col, 1, shadow_col, 6, Vector2(0.0, 3.0))
	_set_margins(t_style, 22.0, 12.0)
	toast_pill.add_theme_stylebox_override("panel", t_style)
	toast_label.add_theme_color_override("font_color", bg_col)


func _apply_button_palette(
	button: Button,
	fill: Color,
	border: Color,
	label_color: Color,
	shadow_color: Color,
	margin_x: float,
	radius: int = 24,
	margin_y: float = 12.0
) -> void:
	var nbox: StyleBoxFlat = _make_box(fill, radius, border, 2, shadow_color, 5, Vector2(0.0, 3.0))
	_set_margins(nbox, margin_x, margin_y)
	var pbox: StyleBoxFlat = _make_box(fill.darkened(0.08), radius, border.darkened(0.1), 2, shadow_color, 2, Vector2(0.0, 1.0))
	_set_margins(pbox, margin_x, margin_y)
	var dbox: StyleBoxFlat = _make_box(Color(fill.r, fill.g, fill.b, 0.50), radius, Color(border.r, border.g, border.b, 0.50), 2, Color(0, 0, 0, 0), 0, Vector2.ZERO)
	_set_margins(dbox, margin_x, margin_y)
	button.add_theme_stylebox_override("normal", nbox)
	button.add_theme_stylebox_override("hover", nbox)
	button.add_theme_stylebox_override("pressed", pbox)
	button.add_theme_stylebox_override("hover_pressed", pbox)
	button.add_theme_stylebox_override("disabled", dbox)
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	button.add_theme_color_override("font_color", label_color)
	button.add_theme_color_override("font_hover_color", label_color)
	button.add_theme_color_override("font_pressed_color", label_color.darkened(0.1))
	button.add_theme_color_override("font_hover_pressed_color", label_color.darkened(0.1))
	button.add_theme_color_override("font_focus_color", label_color)
	button.add_theme_color_override("font_disabled_color", Color(label_color.r, label_color.g, label_color.b, 0.45))


func _make_box(fill: Color, radius: int, border: Color, bw: int, shadow: Color, sh_size: int, sh_off: Vector2) -> StyleBoxFlat:
	var box: StyleBoxFlat = StyleBoxFlat.new()
	box.bg_color = fill
	box.set_corner_radius_all(radius)
	box.corner_detail = CORNER_DETAIL
	box.anti_aliasing = true
	box.set_border_width_all(bw)
	box.border_color = border
	box.shadow_color = shadow
	box.shadow_size = sh_size
	box.shadow_offset = sh_off
	return box


func _set_margins(box: StyleBoxFlat, mx: float, my: float) -> void:
	box.content_margin_left = mx
	box.content_margin_right = mx
	box.content_margin_top = my
	box.content_margin_bottom = my


# ---------------------------------------------------------------------------
# Signal handlers
# ---------------------------------------------------------------------------

func _connect_signals() -> void:
	var pal: Node = _get_autoload("Palette")
	if pal != null and pal.has_signal("theme_changed") and not pal.is_connected("theme_changed", _on_theme_changed):
		pal.connect("theme_changed", _on_theme_changed)
	var gs: Node = _get_autoload("GameState")
	if gs != null and gs.has_signal("fish_changed") and not gs.is_connected("fish_changed", _on_fish_changed):
		gs.connect("fish_changed", _on_fish_changed)


func _disconnect_signals() -> void:
	var pal: Node = _get_autoload("Palette")
	if pal != null and pal.has_signal("theme_changed") and pal.is_connected("theme_changed", _on_theme_changed):
		pal.disconnect("theme_changed", _on_theme_changed)
	var gs: Node = _get_autoload("GameState")
	if gs != null and gs.has_signal("fish_changed") and gs.is_connected("fish_changed", _on_fish_changed):
		gs.disconnect("fish_changed", _on_fish_changed)


func _on_theme_changed(_is_night: bool) -> void:
	_apply_palette()


func _on_fish_changed(_amount: int) -> void:
	_refresh_top_bar()
	if not CatHouseScript.is_room_unlocked(active_room):
		_refresh_room_stage()
	elif active_mode == PanelMode.FURNITURE:
		_rebuild_options()
		_apply_palette()


func _on_back_pressed() -> void:
	_play_sfx(&"ui_tap")
	_go_back()


func _handle_back() -> void:
	if _comfort_open:
		close_comfort_modal()
	elif photo_mode:
		set_photo_mode(false)
	else:
		_go_back()


func _go_back() -> void:
	var router: Node = _get_autoload("Router")
	if router != null and router.has_method("go_to"):
		router.call("go_to", "main_menu")


func _on_comfort_pressed() -> void:
	_play_sfx(&"ui_tap")
	open_comfort_modal()


func _on_comfort_close_pressed() -> void:
	_play_sfx(&"ui_tap")
	close_comfort_modal()


func _on_comfort_backdrop_input(event: InputEvent) -> void:
	if not _comfort_open:
		return
	var tap: bool = (event is InputEventScreenTouch and not (event as InputEventScreenTouch).pressed) \
			or (event is InputEventMouseButton and not (event as InputEventMouseButton).pressed \
				and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT)
	if tap:
		close_comfort_modal()


func _on_claim_bonus_pressed() -> void:
	var res: Dictionary = CatHouseScript.claim_daily_bonus()
	if bool(res.get("claimed", false)):
		_play_sfx(&"fish_fly")
		refresh()


func _on_photo_pressed() -> void:
	_play_sfx(&"ui_tap")
	set_photo_mode(true)


func _on_exit_photo_pressed() -> void:
	_play_sfx(&"ui_tap")
	set_photo_mode(false)


func _on_filter_pressed(f: StringName) -> void:
	_play_sfx(&"ui_tap")
	set_photo_filter(f)


func _on_snap_pressed() -> void:
	snap_photo()


func _on_room_tab_pressed(rid: String) -> void:
	_play_sfx(&"ui_tap")
	set_room(rid)


func _on_buy_bedroom_pressed() -> void:
	if CatHouseScript.buy_bedroom():
		_play_sfx(&"cat_unlock")
		refresh()


func _on_mode_pressed(mode: PanelMode) -> void:
	_play_sfx(&"ui_tap")
	set_mode(mode)


func _on_slot_pressed(slot: String) -> void:
	_play_sfx(&"ui_tap")
	set_slot(slot)


func _on_option_pressed(item_id: String) -> void:
	var eq_id: String = CatHouseScript.equipped_item(active_room, active_slot)
	if item_id == eq_id:
		return
	if CatHouseScript.is_owned(item_id):
		if CatHouseScript.equip_item(item_id):
			_play_sfx(&"blanket_place")
			refresh()
	else:
		if CatHouseScript.buy_item(item_id):
			_play_sfx(&"fish_fly")
			refresh()


func _on_cat_pick_pressed(cat_id: String) -> void:
	var here: PackedStringArray = CatHouseScript.room_cats(active_room)
	if here.has(cat_id):
		CatHouseScript.remove_cat(cat_id)
		_play_sfx(&"blanket_remove")
		refresh()
	else:
		if CatHouseScript.place_cat(active_room, cat_id):
			_play_sfx(&"cat_sleep")
			refresh()
		else:
			_play_sfx(&"invalid")
			_show_toast(tr("HOUSE_ROOM_FULL"))


func _on_open_album_pressed() -> void:
	_play_sfx(&"ui_tap")
	var router: Node = _get_autoload("Router")
	if router != null and router.has_method("go_to"):
		router.call("go_to", "album")


func _play_flash() -> void:
	if flash_rect == null or _reduce_motion() or not is_inside_tree():
		return
	if _flash_tween != null and _flash_tween.is_valid():
		_flash_tween.kill()
	flash_rect.color = Color(1.0, 1.0, 1.0, 0.72)
	_flash_tween = create_tween()
	_flash_tween.tween_property(flash_rect, "color:a", 0.0, 0.28).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func _show_toast(msg: String) -> void:
	if toast_pill == null or toast_label == null:
		return
	toast_label.text = msg
	toast_pill.visible = true
	toast_pill.reset_size()
	var tsize: Vector2 = toast_pill.get_combined_minimum_size()
	toast_pill.size = tsize
	var avail: Vector2 = size if (size.x > 0.0 and size.y > 0.0) else Vector2(720.0, 1280.0)
	toast_pill.position = Vector2((avail.x - tsize.x) * 0.5, avail.y * 0.16)
	toast_pill.modulate.a = 1.0
	if not is_inside_tree():
		return
	if _toast_tween != null and _toast_tween.is_valid():
		_toast_tween.kill()
	_toast_tween = create_tween()
	_toast_tween.tween_interval(1.4)
	_toast_tween.tween_property(toast_pill, "modulate:a", 0.0, 0.25)
	_toast_tween.tween_callback(func() -> void: toast_pill.visible = false)


func _kill_tweens() -> void:
	if _toast_tween != null and _toast_tween.is_valid():
		_toast_tween.kill()
	if _flash_tween != null and _flash_tween.is_valid():
		_flash_tween.kill()
	UiWidgets.cancel_modal_tween(comfort_overlay, comfort_card)


# ---------------------------------------------------------------------------
# Autoload & formatting helpers
# ---------------------------------------------------------------------------

func _get_autoload(node_name: String) -> Node:
	if is_inside_tree():
		return get_node_or_null("/root/" + node_name)
	return null


func _is_night_mode() -> bool:
	var pal: Node = _get_autoload("Palette")
	if pal != null and pal.has_method("is_night"):
		return bool(pal.call("is_night"))
	return false


func _palette_color(key: String) -> Color:
	var pal: Node = _get_autoload("Palette")
	if pal != null and pal.has_method("color"):
		var col: Variant = pal.call("color", key)
		if col is Color:
			return col as Color
	var table: Dictionary = PaletteScript.NIGHT if _is_night_mode() else PaletteScript.DAY
	return table.get(key, Color.WHITE) as Color


func _palette_blanket_color(idx: int) -> Color:
	var pal: Node = _get_autoload("Palette")
	if pal != null and pal.has_method("blanket_color"):
		var col: Variant = pal.call("blanket_color", idx)
		if col is Color:
			return col as Color
	return PaletteScript.BLANKETS[posmod(idx, PaletteScript.BLANKETS.size())]


func _current_fish() -> int:
	var gs: Node = _get_autoload("GameState")
	return int(gs.get("fish")) if gs != null else 0


func _reduce_motion() -> bool:
	var sm: Node = _get_autoload("SaveManager")
	if sm != null and sm.has_method("get_value"):
		return bool(sm.call("get_value", "settings.reduce_motion", false))
	return false


func _play_sfx(id: StringName) -> void:
	var audio: Node = _get_autoload("Audio")
	if audio != null and audio.has_method("play_sfx"):
		audio.call("play_sfx", id)


func _format_tr(key: String, value: int) -> String:
	var pat: String = tr(key)
	if pat.contains("%d"):
		return pat % value
	return "%s %d" % [pat, value]


func _format_tr2(key: String, a: int, b: int) -> String:
	var pat: String = tr(key)
	if pat.count("%d") == 2:
		return pat % [a, b]
	return "%d / %d" % [a, b]


# ---------------------------------------------------------------------------
# Small procedural UI helpers
# ---------------------------------------------------------------------------

class _Dot extends Control:
	var color: Color = Color("#E57373")
	var rim: Color = Color("#FFF6EC")

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var c: Vector2 = size * 0.5
		var r: float = minf(size.x, size.y) * 0.5
		draw_circle(c, r, rim)
		draw_circle(c, maxf(r - 2.0, 1.0), color)


class _Swatch extends Control:
	var c1: Color = Color("#D99B72")
	var c2: Color = Color("#F5DFC6")
	var c3: Color = Color("#8A5D44")

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var r: float = minf(size.y * 0.44, 9.0)
		var y: float = size.y * 0.5
		var cols: Array[Color] = [c1, c2, c3]
		for i: int in range(3):
			var cx: float = r + 1.0 + float(i) * (r * 1.85)
			draw_circle(Vector2(cx, y), r, cols[i])
			draw_arc(Vector2(cx, y), r, 0.0, TAU, 16, Color(0.2, 0.16, 0.14, 0.35), 1.2, true)


## Style preview card banner drawing one of the 4 painted Cat House room pictures (with color-gradient
## fallback when textures are unavailable), optional bottom-left slot icon pill, and optional lock badge.
class _StylePreviewBanner extends Control:
	var texture: Texture2D = null
	var badge_icon: Texture2D = null
	var center_icon: Texture2D = null
	var primary: Color = Color("#D99B72")
	var secondary: Color = Color("#F5DFC6")
	var accent: Color = Color("#8A5D44")
	var border_col: Color = Color("#C4A484")
	var equipped: bool = false
	var is_night: bool = false

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		if size.x < 4.0 or size.y < 4.0:
			return
		var rect: Rect2 = Rect2(Vector2.ZERO, size)
		if texture != null:
			var tint: Color = Color(0.84, 0.82, 0.94, 1.0) if is_night else Color.WHITE
			ArtAssets.draw_cover(self, texture, rect, tint)
			if center_icon != null:
				draw_rect(rect, Color(0.14, 0.10, 0.20, 0.34))
		else:
			UiDraw.draw_gradient_rounded_rect(self, rect, 10.0, secondary, primary)
			draw_rect(Rect2(0.0, size.y * 0.72, size.x, size.y * 0.28), Color(accent.r, accent.g, accent.b, 0.35))

		# Framed border around the preview picture.
		var bw: float = 2.5 if equipped else 1.8
		draw_rect(rect.grow(-bw * 0.5), border_col, false, bw)

		# Cozy bottom-left slot icon medallion on shop cards.
		if badge_icon != null and size.y >= 56.0:
			var br: float = 17.0
			var bc: Vector2 = Vector2(br + 7.0, size.y - br - 7.0)
			var pill_bg: Color = Color(0.24, 0.20, 0.36, 0.92) if is_night else Color(1.0, 0.98, 0.94, 0.94)
			var pill_rim: Color = Color(0.75, 0.68, 0.88, 0.75) if is_night else Color(0.29, 0.23, 0.20, 0.55)
			draw_circle(bc + Vector2(0.0, 1.5), br, Color(0.0, 0.0, 0.0, 0.22))
			draw_circle(bc, br, pill_bg)
			draw_arc(bc, br, 0.0, TAU, 24, pill_rim, 1.8, true)
			ArtAssets.draw_contain(
				self,
				badge_icon,
				Rect2(bc - Vector2(12.0, 12.0), Vector2(24.0, 24.0)),
				Color.WHITE
			)

		# Centered icon medallion (used for locked Bedroom preview).
		if center_icon != null:
			var cr: float = minf(size.y * 0.26, 30.0)
			var cc: Vector2 = size * 0.5
			var cbg: Color = Color(0.22, 0.18, 0.34, 0.92) if is_night else Color(1.0, 0.97, 0.91, 0.94)
			draw_circle(cc + Vector2(0.0, 2.0), cr, Color(0.0, 0.0, 0.0, 0.28))
			draw_circle(cc, cr, cbg)
			draw_arc(cc, cr, 0.0, TAU, 24, border_col, 2.0, true)
			var isz: float = cr * 1.25
			ArtAssets.draw_contain(
				self,
				center_icon,
				Rect2(cc - Vector2(isz * 0.5, isz * 0.5), Vector2(isz, isz)),
				Color.WHITE
			)


## Painted album cat portrait with optional Golden Fur halo for the Cat House cat picker.
class _CatPortrait extends Control:
	var texture: Texture2D = null
	var golden: bool = false

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		if size.x < 4.0 or size.y < 4.0:
			return
		var rect: Rect2 = Rect2(Vector2.ZERO, size)
		if golden:
			var ring: Texture2D = ArtAssets.vfx("golden_ring")
			if ring != null:
				ArtAssets.draw_contain(self, ring, rect.grow(4.0), Color(1.0, 0.95, 0.78, 0.85))
			else:
				draw_circle(size * 0.5, minf(size.x, size.y) * 0.48, Color(1.0, 0.86, 0.38, 0.28))
		if texture != null:
			var pad: float = 4.0 if golden else 2.0
			var tint: Color = Color(1.0, 0.95, 0.80, 1.0) if golden else Color.WHITE
			ArtAssets.draw_contain(self, texture, rect.grow(-pad), tint)
