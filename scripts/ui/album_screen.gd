class_name AlbumScreen
extends Control

## Day 20 (design 9.1, 9.2, 9.3, 9.4, EK B): the Cat Album screen for the first 40 collectible cats.
## Built in code like MainMenu and DailyScreen: SafeAreaContainer, live Palette day/night colours,
## reduce_motion support, rarity filter pills, 3-column portrait grid, and an interactive Cat Detail
## modal with tap-to-nap CatView, friendship hearts, and Golden Shard crafting.

const SafeAreaContainerScript = preload("res://scripts/ui/safe_area_container.gd")
const TouchScrollScript = preload("res://scripts/ui/touch_scroll.gd")
const CatDataScript = preload("res://scripts/core/cat_data.gd")
const CatViewScript = preload("res://scripts/board/cat_view.gd")
const CatCatalogScript = preload("res://scripts/core/cat_catalog.gd")
const CatAlbumScript = preload("res://scripts/core/cat_album.gd")
const PaletteScript = preload("res://scripts/autoload/palette.gd")
const THEME_PATH: String = "res://ui/theme/main_theme.tres"

const FILTER_ALL: int = -1
const FILTER_ORDER: Array[int] = [
	FILTER_ALL,
	CatCatalogScript.Rarity.COMMON,
	CatCatalogScript.Rarity.RARE,
	CatCatalogScript.Rarity.LEGENDARY,
	CatCatalogScript.Rarity.SECRET,
]

const BUTTON_CORNER_RADIUS: int = 28
const CARD_CORNER_RADIUS: int = 28
const TILE_CORNER_RADIUS: int = 24
const PILL_CORNER_RADIUS: int = 24
const CORNER_DETAIL: int = 12
const MIN_BUTTON_HEIGHT: float = 96.0
const TOP_BUTTON_MIN_WIDTH: float = 148.0
const FILTER_BUTTON_HEIGHT: float = 64.0
const TILE_MIN_SIZE: Vector2 = Vector2(180.0, 214.0)
const TILE_CAT_SIZE: float = 136.0
const DETAIL_CAT_SIZE: float = 212.0
const TITLE_FONT_SIZE: int = 40
const SECONDARY_FONT_SIZE: int = 26
const FILTER_FONT_SIZE: int = 20
const TILE_NAME_FONT_SIZE: int = 21
const TILE_NUM_FONT_SIZE: int = 17
const DETAIL_NAME_FONT_SIZE: int = 38
const DETAIL_SUB_FONT_SIZE: int = 22
const DETAIL_BODY_FONT_SIZE: int = 24
const DETAIL_FACT_FONT_SIZE: int = 22

var safe_area_container: SafeAreaContainerScript
var back_button: Button
var title_label: Label
var progress_pill: PanelContainer
var progress_label: Label
var shard_pill: PanelContainer
var shard_label: Label
var progress_bar: Control
var filter_buttons: Array[Button] = []
var active_filter: int = FILTER_ALL
var scroll_container: ScrollContainer
var grid: GridContainer
## cat_id -> Button tile in the grid.
var tiles: Dictionary = {}

# Detail modal controls.
var detail_overlay: Control
var detail_backdrop: ColorRect
var detail_card: PanelContainer
var detail_cat_id: String = ""
var detail_number_label: Label
var detail_rarity_pill: PanelContainer
var detail_rarity_label: Label
var detail_golden_tag: Label
var detail_portrait_button: Button
var detail_cat_view: CatViewScript
var detail_secret_mark: Control
var detail_tap_hint_label: Label
var detail_name_label: Label
var detail_info_card: PanelContainer
var detail_breed_title: Label
var detail_breed_label: Label
var detail_room_title: Label
var detail_room_label: Label
var detail_personality_title: Label
var detail_personality_label: Label
var detail_personality_desc_label: Label
var detail_spot_title: Label
var detail_spot_label: Label
var detail_friendship_title: Label
var detail_friendship_hearts: Control
var detail_fact_card: PanelContainer
var detail_fact_label: Label
var detail_source_card: PanelContainer
var detail_source_label: Label
var detail_golden_button: Button
var detail_close_button: Button

var _background: ColorRect
var _progress_paw: Control
var _shard_star: Control
var _tile_refs: Dictionary = {}   # cat_id -> Dictionary of inner node refs
var _detail_open: bool = false
var _detail_tween: Tween = null


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if theme == null and ResourceLoader.exists(THEME_PATH):
		theme = load(THEME_PATH) as Theme
	CatAlbumScript.check_milestones()
	_build_ui()
	_connect_signals()
	refresh()


func _exit_tree() -> void:
	_kill_detail_tween()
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
	if grid == null:
		return
	_refresh_header()
	_refresh_filter_texts()
	_rebuild_grid()
	if _detail_open and not detail_cat_id.is_empty():
		_refresh_detail_content()
	_apply_palette()
	AppSettings.apply_accessibility_to_tree(self)


func set_filter(rarity: int) -> void:
	if not FILTER_ORDER.has(rarity):
		rarity = FILTER_ALL
	if active_filter == rarity:
		return
	active_filter = rarity
	_rebuild_grid()
	_apply_palette()
	if scroll_container != null:
		scroll_container.scroll_vertical = 0


func visible_tile_count() -> int:
	return tiles.size()


func is_detail_open() -> bool:
	return _detail_open


func open_detail(cat_id: String) -> void:
	if not CatCatalogScript.has_cat(cat_id) or detail_overlay == null:
		return
	detail_cat_id = cat_id
	if CatAlbumScript.is_unlocked(cat_id):
		CatAlbumScript.mark_seen(cat_id)
	_detail_open = true
	detail_overlay.visible = true
	detail_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_refresh_detail_content()
	_refresh_tile_unseen(cat_id)
	_apply_palette()
	_kill_detail_tween()
	if _reduce_motion() or not is_inside_tree():
		detail_overlay.modulate.a = 1.0
	else:
		detail_overlay.modulate.a = 0.0
		_detail_tween = create_tween()
		_detail_tween.tween_property(detail_overlay, "modulate:a", 1.0, 0.18).set_trans(Tween.TRANS_SINE)


func close_detail() -> void:
	if not _detail_open or detail_overlay == null:
		return
	_detail_open = false
	_kill_detail_tween()
	detail_overlay.visible = false
	detail_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE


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
	content.add_theme_constant_override("separation", 14)
	safe_area_container.add_child(content)

	_build_top_bar(content)
	_build_title_and_progress(content)
	_build_filter_bar(content)
	_build_grid_area(content)
	_build_detail_modal()


func _build_top_bar(content: VBoxContainer) -> void:
	var top_bar: HBoxContainer = HBoxContainer.new()
	top_bar.name = "TopBar"
	top_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_bar.add_theme_constant_override("separation", 12)
	content.add_child(top_bar)

	back_button = Button.new()
	back_button.name = "BackButton"
	back_button.custom_minimum_size = Vector2(TOP_BUTTON_MIN_WIDTH, MIN_BUTTON_HEIGHT)
	back_button.add_theme_font_size_override("font_size", SECONDARY_FONT_SIZE)
	back_button.pressed.connect(_on_back_pressed)
	top_bar.add_child(back_button)

	var spacer: Control = Control.new()
	spacer.name = "TopSpacer"
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_bar.add_child(spacer)

	progress_pill = PanelContainer.new()
	progress_pill.name = "ProgressPill"
	progress_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	progress_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_bar.add_child(progress_pill)

	var prog_row: HBoxContainer = HBoxContainer.new()
	prog_row.name = "ProgressRow"
	prog_row.alignment = BoxContainer.ALIGNMENT_CENTER
	prog_row.add_theme_constant_override("separation", 8)
	prog_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	progress_pill.add_child(prog_row)

	var paw: _PawBadge = _PawBadge.new()
	paw.name = "PawBadge"
	paw.custom_minimum_size = Vector2(24.0, 24.0)
	paw.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	prog_row.add_child(paw)
	_progress_paw = paw

	progress_label = _make_label("ProgressLabel", 26, HORIZONTAL_ALIGNMENT_CENTER)
	prog_row.add_child(progress_label)

	shard_pill = PanelContainer.new()
	shard_pill.name = "ShardPill"
	shard_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	shard_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_bar.add_child(shard_pill)

	var shard_row: HBoxContainer = HBoxContainer.new()
	shard_row.name = "ShardRow"
	shard_row.alignment = BoxContainer.ALIGNMENT_CENTER
	shard_row.add_theme_constant_override("separation", 8)
	shard_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shard_pill.add_child(shard_row)

	var star: _StarGlyph = _StarGlyph.new()
	star.name = "ShardStar"
	star.custom_minimum_size = Vector2(24.0, 24.0)
	star.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	shard_row.add_child(star)
	_shard_star = star

	shard_label = _make_label("ShardLabel", 26, HORIZONTAL_ALIGNMENT_CENTER)
	shard_row.add_child(shard_label)


func _build_title_and_progress(content: VBoxContainer) -> void:
	title_label = _make_label("TitleLabel", TITLE_FONT_SIZE, HORIZONTAL_ALIGNMENT_CENTER)
	title_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(title_label)

	var bar: _AlbumBar = _AlbumBar.new()
	bar.name = "AlbumProgressBar"
	bar.custom_minimum_size = Vector2(0.0, 16.0)
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(bar)
	progress_bar = bar


func _build_filter_bar(content: VBoxContainer) -> void:
	var row: HBoxContainer = HBoxContainer.new()
	row.name = "FilterBar"
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 8)
	content.add_child(row)

	filter_buttons.clear()
	for rarity: int in FILTER_ORDER:
		var btn: Button = Button.new()
		btn.name = "Filter_%d" % rarity
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(0.0, FILTER_BUTTON_HEIGHT)
		btn.add_theme_font_size_override("font_size", FILTER_FONT_SIZE)
		btn.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		btn.pressed.connect(_on_filter_pressed.bind(rarity))
		row.add_child(btn)
		filter_buttons.append(btn)


func _build_grid_area(content: VBoxContainer) -> void:
	scroll_container = TouchScrollScript.new()
	scroll_container.name = "AlbumScroll"
	scroll_container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll_container.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll_container.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	content.add_child(scroll_container)

	var pad: MarginContainer = MarginContainer.new()
	pad.name = "GridPadding"
	pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pad.add_theme_constant_override("margin_left", 4)
	pad.add_theme_constant_override("margin_right", 14)
	pad.add_theme_constant_override("margin_top", 4)
	pad.add_theme_constant_override("margin_bottom", 24)
	scroll_container.add_child(pad)

	grid = GridContainer.new()
	grid.name = "CatGrid"
	grid.columns = 3
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 14)
	pad.add_child(grid)


func _build_detail_modal() -> void:
	detail_overlay = Control.new()
	detail_overlay.name = "DetailOverlay"
	detail_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	detail_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	detail_overlay.visible = false
	add_child(detail_overlay)

	detail_backdrop = ColorRect.new()
	detail_backdrop.name = "Backdrop"
	detail_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	detail_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	detail_backdrop.gui_input.connect(_on_detail_backdrop_input)
	detail_overlay.add_child(detail_backdrop)

	var safe_modal: SafeAreaContainerScript = SafeAreaContainerScript.new()
	safe_modal.name = "DetailSafeArea"
	safe_modal.mouse_filter = Control.MOUSE_FILTER_IGNORE
	detail_overlay.add_child(safe_modal)

	var center: CenterContainer = CenterContainer.new()
	center.name = "DetailCenter"
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	safe_modal.add_child(center)

	detail_card = PanelContainer.new()
	detail_card.name = "DetailCard"
	detail_card.custom_minimum_size = Vector2(600.0, 0.0)
	detail_card.mouse_filter = Control.MOUSE_FILTER_STOP
	center.add_child(detail_card)

	var outer_box: VBoxContainer = VBoxContainer.new()
	outer_box.name = "DetailBox"
	outer_box.add_theme_constant_override("separation", 14)
	detail_card.add_child(outer_box)

	# Header: #number, rarity pill, optional golden tag.
	var header_row: HBoxContainer = HBoxContainer.new()
	header_row.name = "HeaderRow"
	header_row.alignment = BoxContainer.ALIGNMENT_CENTER
	header_row.add_theme_constant_override("separation", 12)
	outer_box.add_child(header_row)

	detail_number_label = _make_label("NumberLabel", 22, HORIZONTAL_ALIGNMENT_LEFT)
	header_row.add_child(detail_number_label)

	var h_spacer: Control = Control.new()
	h_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header_row.add_child(h_spacer)

	detail_rarity_pill = PanelContainer.new()
	detail_rarity_pill.name = "RarityPill"
	detail_rarity_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header_row.add_child(detail_rarity_pill)

	detail_rarity_label = _make_label("RarityLabel", 20, HORIZONTAL_ALIGNMENT_CENTER)
	detail_rarity_pill.add_child(detail_rarity_label)

	detail_golden_tag = _make_label("GoldenTag", 20, HORIZONTAL_ALIGNMENT_RIGHT)
	detail_golden_tag.visible = false
	header_row.add_child(detail_golden_tag)

	# Interactive portrait (tap to curl up / wake up on unlocked cats).
	var portrait_center: CenterContainer = CenterContainer.new()
	portrait_center.name = "PortraitCenter"
	outer_box.add_child(portrait_center)

	detail_portrait_button = Button.new()
	detail_portrait_button.name = "PortraitButton"
	detail_portrait_button.custom_minimum_size = Vector2(DETAIL_CAT_SIZE + 20.0, DETAIL_CAT_SIZE + 20.0)
	detail_portrait_button.flat = true
	detail_portrait_button.pressed.connect(_on_detail_portrait_pressed)
	portrait_center.add_child(detail_portrait_button)

	var dummy_cat: CatDataScript = CatDataScript.new()
	dummy_cat.kind = CatDataScript.Kind.NORMAL
	dummy_cat.number = 1
	detail_cat_view = CatViewScript.new()
	detail_cat_view.name = "DetailCatView"
	detail_cat_view.show_badge = false
	detail_cat_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	detail_cat_view.setup(dummy_cat)
	detail_portrait_button.add_child(detail_cat_view)

	var qmark: _SecretMark = _SecretMark.new()
	qmark.name = "DetailSecretMark"
	qmark.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	qmark.visible = false
	detail_portrait_button.add_child(qmark)
	detail_secret_mark = qmark

	detail_tap_hint_label = _make_label("TapHintLabel", 18, HORIZONTAL_ALIGNMENT_CENTER)
	outer_box.add_child(detail_tap_hint_label)

	detail_name_label = _make_label("DetailNameLabel", DETAIL_NAME_FONT_SIZE, HORIZONTAL_ALIGNMENT_CENTER)
	detail_name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	outer_box.add_child(detail_name_label)

	# Unlocked cat metadata card.
	detail_info_card = PanelContainer.new()
	detail_info_card.name = "InfoCard"
	detail_info_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	outer_box.add_child(detail_info_card)

	var info_box: VBoxContainer = VBoxContainer.new()
	info_box.name = "InfoBox"
	info_box.add_theme_constant_override("separation", 8)
	detail_info_card.add_child(info_box)

	var breed_pair: Array = _make_info_row(info_box, "Breed")
	detail_breed_title = breed_pair[0] as Label
	detail_breed_label = breed_pair[1] as Label

	var room_pair: Array = _make_info_row(info_box, "Room")
	detail_room_title = room_pair[0] as Label
	detail_room_label = room_pair[1] as Label

	var pers_pair: Array = _make_info_row(info_box, "Personality")
	detail_personality_title = pers_pair[0] as Label
	detail_personality_label = pers_pair[1] as Label

	detail_personality_desc_label = _make_label("PersonalityDesc", 19, HORIZONTAL_ALIGNMENT_LEFT)
	detail_personality_desc_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info_box.add_child(detail_personality_desc_label)

	var spot_pair: Array = _make_info_row(info_box, "Spot")
	detail_spot_title = spot_pair[0] as Label
	detail_spot_label = spot_pair[1] as Label

	var friend_row: HBoxContainer = HBoxContainer.new()
	friend_row.name = "FriendshipRow"
	friend_row.add_theme_constant_override("separation", 10)
	info_box.add_child(friend_row)

	detail_friendship_title = _make_label("FriendshipTitle", DETAIL_SUB_FONT_SIZE, HORIZONTAL_ALIGNMENT_LEFT)
	friend_row.add_child(detail_friendship_title)

	var f_spacer: Control = Control.new()
	f_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	f_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	friend_row.add_child(f_spacer)

	var hearts: _HeartsRow = _HeartsRow.new()
	hearts.name = "FriendshipHearts"
	hearts.custom_minimum_size = Vector2(150.0, 26.0)
	hearts.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	friend_row.add_child(hearts)
	detail_friendship_hearts = hearts

	# Fun fact box (unlocked cats).
	detail_fact_card = PanelContainer.new()
	detail_fact_card.name = "FactCard"
	detail_fact_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	outer_box.add_child(detail_fact_card)

	detail_fact_label = _make_label("FactLabel", DETAIL_FACT_FONT_SIZE, HORIZONTAL_ALIGNMENT_CENTER)
	detail_fact_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	detail_fact_card.add_child(detail_fact_label)

	# Locked source explanation box (locked cats).
	detail_source_card = PanelContainer.new()
	detail_source_card.name = "SourceCard"
	detail_source_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	outer_box.add_child(detail_source_card)

	detail_source_label = _make_label("SourceLabel", DETAIL_BODY_FONT_SIZE, HORIZONTAL_ALIGNMENT_CENTER)
	detail_source_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	detail_source_card.add_child(detail_source_label)

	# Golden Shard craft / unlock button.
	detail_golden_button = Button.new()
	detail_golden_button.name = "GoldenButton"
	detail_golden_button.custom_minimum_size = Vector2(0.0, 80.0)
	detail_golden_button.add_theme_font_size_override("font_size", 24)
	detail_golden_button.pressed.connect(_on_detail_golden_pressed)
	outer_box.add_child(detail_golden_button)

	detail_close_button = Button.new()
	detail_close_button.name = "CloseButton"
	detail_close_button.custom_minimum_size = Vector2(0.0, MIN_BUTTON_HEIGHT)
	detail_close_button.add_theme_font_size_override("font_size", 30)
	detail_close_button.pressed.connect(_on_detail_close_pressed)
	outer_box.add_child(detail_close_button)


func _make_info_row(parent: VBoxContainer, row_name: String) -> Array:
	var row: HBoxContainer = HBoxContainer.new()
	row.name = row_name + "Row"
	row.add_theme_constant_override("separation", 12)
	parent.add_child(row)

	var k_lbl: Label = _make_label(row_name + "Key", DETAIL_SUB_FONT_SIZE, HORIZONTAL_ALIGNMENT_LEFT)
	row.add_child(k_lbl)

	var v_lbl: Label = _make_label(row_name + "Val", DETAIL_BODY_FONT_SIZE, HORIZONTAL_ALIGNMENT_RIGHT)
	v_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	row.add_child(v_lbl)
	return [k_lbl, v_lbl]


func _make_label(node_name: String, font_size: int, align: HorizontalAlignment) -> Label:
	var lbl: Label = Label.new()
	lbl.name = node_name
	lbl.horizontal_alignment = align
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.add_theme_font_size_override("font_size", font_size)
	return lbl


# ---------------------------------------------------------------------------
# Grid & data refresh
# ---------------------------------------------------------------------------

func _refresh_header() -> void:
	back_button.text = tr("BACK")
	title_label.text = tr("ALBUM_TITLE")
	var unlocked: int = CatAlbumScript.unlocked_count()
	var total: int = CatCatalogScript.TOTAL_COUNT
	progress_label.text = _format_tr2("ALBUM_PROGRESS", unlocked, total)
	shard_label.text = _format_tr("ALBUM_SHARDS", CatAlbumScript.golden_shards())
	var bar: _AlbumBar = progress_bar as _AlbumBar
	if bar != null:
		bar.ratio = float(unlocked) / float(maxi(total, 1))
		bar.queue_redraw()


func _refresh_filter_texts() -> void:
	for i: int in range(FILTER_ORDER.size()):
		if i >= filter_buttons.size():
			break
		var rarity: int = FILTER_ORDER[i]
		var btn: Button = filter_buttons[i]
		if rarity == FILTER_ALL:
			btn.text = tr("ALBUM_ALL")
		else:
			btn.text = tr(CatCatalogScript.rarity_key(rarity))


func _rebuild_grid() -> void:
	if grid == null:
		return
	for child: Node in grid.get_children():
		grid.remove_child(child)
		child.queue_free()
	tiles.clear()
	_tile_refs.clear()

	var entries: Array[Dictionary] = CatCatalogScript.all() if active_filter == FILTER_ALL \
			else CatCatalogScript.by_rarity(active_filter)
	var album_state: Dictionary = CatAlbumScript.state()
	var unlocked_map: Dictionary = album_state["unlocked"] as Dictionary
	var unseen_arr: Array = album_state["unseen"] as Array

	for entry: Dictionary in entries:
		var cid: String = str(entry["id"])
		var is_open_cat: bool = unlocked_map.has(cid)
		var is_unseen: bool = unseen_arr.has(cid)
		var is_golden: bool = is_open_cat and bool((unlocked_map[cid] as Dictionary).get("golden", false))
		var tile: Button = _create_tile(entry, is_open_cat, is_unseen, is_golden)
		grid.add_child(tile)
		tiles[cid] = tile
	if scroll_container is TouchScrollScript:
		(scroll_container as TouchScrollScript).fix_child_filters()


func _create_tile(entry: Dictionary, unlocked: bool, unseen: bool, golden: bool) -> Button:
	var cid: String = str(entry["id"])
	var rarity: int = int(entry["rarity"])
	var is_secret_locked: bool = (not unlocked) and rarity == CatCatalogScript.Rarity.SECRET

	var tile: Button = Button.new()
	tile.name = "Tile_" + cid
	tile.custom_minimum_size = TILE_MIN_SIZE
	tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tile.clip_contents = true
	tile.pressed.connect(_on_tile_pressed.bind(cid))

	var box: VBoxContainer = VBoxContainer.new()
	box.name = "TileBox"
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	box.offset_left = 10.0
	box.offset_right = -10.0
	box.offset_top = 10.0
	box.offset_bottom = -10.0
	box.add_theme_constant_override("separation", 4)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tile.add_child(box)

	var top_row: HBoxContainer = HBoxContainer.new()
	top_row.name = "TileTop"
	top_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_row.add_theme_constant_override("separation", 6)
	box.add_child(top_row)

	var num_lbl: Label = _make_label("Num", TILE_NUM_FONT_SIZE, HORIZONTAL_ALIGNMENT_LEFT)
	num_lbl.text = "#%02d" % int(entry["number"])
	top_row.add_child(num_lbl)

	var sp: Control = Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_row.add_child(sp)

	var unseen_dot: _DotMark = _DotMark.new()
	unseen_dot.name = "UnseenDot"
	unseen_dot.custom_minimum_size = Vector2(14.0, 14.0)
	unseen_dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	unseen_dot.visible = unseen
	top_row.add_child(unseen_dot)

	var gold_mark: _StarGlyph = _StarGlyph.new()
	gold_mark.name = "GoldStar"
	gold_mark.custom_minimum_size = Vector2(16.0, 16.0)
	gold_mark.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	gold_mark.visible = golden
	top_row.add_child(gold_mark)

	var pip: _DotMark = _DotMark.new()
	pip.name = "RarityPip"
	pip.custom_minimum_size = Vector2(14.0, 14.0)
	pip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top_row.add_child(pip)

	# Portrait area.
	var port_center: CenterContainer = CenterContainer.new()
	port_center.name = "Portrait"
	port_center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	port_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(port_center)

	var cv: CatViewScript = null
	var qmark: _SecretMark = null
	if is_secret_locked:
		qmark = _SecretMark.new()
		qmark.name = "SecretMark"
		qmark.custom_minimum_size = Vector2(TILE_CAT_SIZE, TILE_CAT_SIZE)
		port_center.add_child(qmark)
	else:
		var dummy: CatDataScript = CatDataScript.new()
		dummy.kind = CatDataScript.Kind.NORMAL
		dummy.number = 1
		cv = CatViewScript.new()
		cv.name = "CatPortrait"
		cv.custom_minimum_size = Vector2(TILE_CAT_SIZE, TILE_CAT_SIZE)
		cv.show_badge = false
		cv.custom_look = CatCatalogScript.look(cid, golden)
		cv.silhouette = not unlocked
		cv.golden_aura = golden
		cv.setup(dummy)
		port_center.add_child(cv)

	var name_lbl: Label = _make_label("Name", TILE_NAME_FONT_SIZE, HORIZONTAL_ALIGNMENT_CENTER)
	name_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_lbl.text = tr("ALBUM_SECRET_NAME") if is_secret_locked else tr(str(entry["name_key"]))
	box.add_child(name_lbl)

	_tile_refs[cid] = {
		"tile": tile,
		"rarity": rarity,
		"unlocked": unlocked,
		"golden": golden,
		"num": num_lbl,
		"name": name_lbl,
		"pip": pip,
		"unseen": unseen_dot,
		"gold_star": gold_mark,
		"cat_view": cv,
		"secret_mark": qmark,
	}
	return tile


func _refresh_tile_unseen(cat_id: String) -> void:
	if not _tile_refs.has(cat_id):
		return
	var refs: Dictionary = _tile_refs[cat_id] as Dictionary
	var dot: Control = refs.get("unseen", null) as Control
	if dot != null:
		dot.visible = CatAlbumScript.unseen_ids().has(cat_id)


func _refresh_detail_content() -> void:
	if detail_cat_id.is_empty() or not CatCatalogScript.has_cat(detail_cat_id):
		return
	var entry: Dictionary = CatCatalogScript.get_cat(detail_cat_id)
	var unlocked: bool = CatAlbumScript.is_unlocked(detail_cat_id)
	var rarity: int = int(entry["rarity"])
	var golden: bool = unlocked and CatAlbumScript.is_golden_fur(detail_cat_id)
	var is_secret_locked: bool = (not unlocked) and rarity == CatCatalogScript.Rarity.SECRET

	detail_number_label.text = "#%02d" % int(entry["number"])
	detail_rarity_label.text = tr(CatCatalogScript.rarity_key(rarity))
	detail_golden_tag.visible = golden
	detail_golden_tag.text = tr("ALBUM_GOLDEN_ACTIVE")

	if is_secret_locked:
		detail_cat_view.visible = false
		detail_secret_mark.visible = true
		detail_tap_hint_label.visible = false
		detail_name_label.text = tr("ALBUM_SECRET_NAME")
	else:
		detail_cat_view.visible = true
		detail_secret_mark.visible = false
		detail_cat_view.custom_look = CatCatalogScript.look(detail_cat_id, golden)
		detail_cat_view.silhouette = not unlocked
		detail_cat_view.golden_aura = golden
		if not unlocked:
			detail_cat_view.set_state(CatViewScript.State.WAITING)
		detail_tap_hint_label.visible = unlocked
		detail_tap_hint_label.text = tr("ALBUM_TAP_NAP")
		detail_name_label.text = tr(str(entry["name_key"]))

	detail_info_card.visible = unlocked
	detail_fact_card.visible = unlocked
	detail_source_card.visible = not unlocked

	if unlocked:
		detail_breed_title.text = tr("ALBUM_BREED")
		detail_breed_label.text = tr(str(entry["breed_key"]))
		detail_room_title.text = tr("ALBUM_ROOM")
		var r_idx: int = int(entry["room_index"])
		detail_room_label.text = tr(Rooms.room_name_key(r_idx)) if r_idx >= 0 else tr("ALBUM_ROOM_ANY")
		var pers: StringName = entry["personality"] as StringName
		detail_personality_title.text = tr("ALBUM_PERSONALITY")
		detail_personality_label.text = tr(CatCatalogScript.personality_key(pers))
		detail_personality_desc_label.text = tr(CatCatalogScript.personality_desc_key(pers))
		detail_spot_title.text = tr("ALBUM_SPOT")
		detail_spot_label.text = tr(str(entry["spot_key"]))
		detail_friendship_title.text = tr("ALBUM_FRIENDSHIP")
		var hearts: _HeartsRow = detail_friendship_hearts as _HeartsRow
		if hearts != null:
			hearts.filled = CatAlbumScript.friendship_level(detail_cat_id)
			hearts.queue_redraw()
		detail_fact_label.text = tr(str(entry["fact_key"]))

		if golden:
			detail_golden_button.visible = false
		else:
			detail_golden_button.visible = true
			detail_golden_button.text = _format_tr("ALBUM_GOLDEN_CRAFT", CatAlbumScript.SHARDS_PER_CRAFT)
			detail_golden_button.disabled = not CatAlbumScript.can_craft_golden(detail_cat_id)
	else:
		var src_key: String = str(entry["source_key"])
		if rarity == CatCatalogScript.Rarity.RARE and int(entry["room_index"]) >= 0:
			var room_name: String = tr(Rooms.room_name_key(int(entry["room_index"])))
			var pat: String = tr(src_key)
			detail_source_label.text = pat % room_name if pat.contains("%s") else pat
		else:
			detail_source_label.text = tr(src_key)

		if rarity == CatCatalogScript.Rarity.LEGENDARY:
			detail_golden_button.visible = true
			detail_golden_button.text = _format_tr("ALBUM_UNLOCK_LEGEND", CatAlbumScript.SHARDS_PER_CRAFT)
			detail_golden_button.disabled = not CatAlbumScript.can_unlock_legendary(detail_cat_id)
		else:
			detail_golden_button.visible = false

	detail_close_button.text = tr("CLOSE")


# ---------------------------------------------------------------------------
# Palette & styling
# ---------------------------------------------------------------------------

func _apply_palette() -> void:
	if _background == null:
		return
	var is_night: bool = _is_night_mode()
	var bg_col: Color = _palette_color("bg")
	var text_col: Color = _palette_color("text")
	var grid_col: Color = _palette_color("grid")
	var positive_col: Color = _palette_color("positive")
	var lamp_col: Color = PaletteScript.NIGHT["lamp"] as Color
	var border_col: Color = grid_col.lightened(0.14) if is_night else grid_col.darkened(0.08)
	var shadow_col: Color = Color(0.0, 0.0, 0.0, 0.28) if is_night else Color(text_col.r, text_col.g, text_col.b, 0.14)
	var soft_text: Color = Color(text_col.r, text_col.g, text_col.b, 0.72)
	var btn_on_accent_text: Color = bg_col if is_night else text_col

	_background.color = bg_col
	title_label.add_theme_color_override("font_color", text_col)
	progress_label.add_theme_color_override("font_color", text_col)
	shard_label.add_theme_color_override("font_color", text_col)

	_apply_button_palette(back_button, grid_col, border_col, text_col, shadow_col, 20.0)

	var pill_style: StyleBoxFlat = _make_box(grid_col, PILL_CORNER_RADIUS, border_col, 2, shadow_col, 5, Vector2(0.0, 2.0))
	_set_margins(pill_style, 16.0, 10.0)
	progress_pill.add_theme_stylebox_override("panel", pill_style)

	var shard_fill: Color = _palette_blanket_color(4).lerp(grid_col, 0.55 if is_night else 0.45)
	var shard_style: StyleBoxFlat = _make_box(shard_fill, PILL_CORNER_RADIUS, border_col, 2, shadow_col, 5, Vector2(0.0, 2.0))
	_set_margins(shard_style, 16.0, 10.0)
	shard_pill.add_theme_stylebox_override("panel", shard_style)

	var paw: _PawBadge = _progress_paw as _PawBadge
	if paw != null:
		paw.color = positive_col
		paw.queue_redraw()
	var star: _StarGlyph = _shard_star as _StarGlyph
	if star != null:
		star.color = lamp_col if is_night else Color("#E5A82E")
		star.outline = text_col
		star.queue_redraw()

	var bar: _AlbumBar = progress_bar as _AlbumBar
	if bar != null:
		bar.track_color = grid_col
		bar.border_color = border_col
		bar.fill_color = positive_col
		bar.queue_redraw()

	# Filter tabs.
	for i: int in range(FILTER_ORDER.size()):
		if i >= filter_buttons.size():
			break
		var rarity: int = FILTER_ORDER[i]
		var btn: Button = filter_buttons[i]
		var active: bool = (rarity == active_filter)
		if active:
			var accent: Color = _rarity_color(rarity)
			_apply_button_palette(btn, accent, accent.darkened(0.14), btn_on_accent_text, shadow_col, 8.0, 20, 10.0)
		else:
			_apply_button_palette(btn, grid_col, border_col, soft_text, Color(0, 0, 0, 0), 8.0, 20, 10.0)

	# Tiles.
	var gold_border: Color = lamp_col if is_night else Color("#E0A834")
	var unseen_col: Color = _palette_blanket_color(5).darkened(0.05 if is_night else 0.18)
	for cid: Variant in _tile_refs.keys():
		var refs: Dictionary = _tile_refs[cid] as Dictionary
		var tile: Button = refs["tile"] as Button
		var rarity: int = int(refs["rarity"])
		var unlocked: bool = bool(refs["unlocked"])
		var golden: bool = bool(refs["golden"])
		var card_fill: Color
		if unlocked:
			card_fill = grid_col.lightened(0.06) if is_night else bg_col.lightened(0.32)
		else:
			card_fill = grid_col.darkened(0.08) if is_night else grid_col.lerp(bg_col, 0.35)
		var tile_border: Color = gold_border if golden else (_rarity_color(rarity).darkened(0.08) if unlocked else border_col)
		var bw: int = 3 if golden else 2
		var nbox: StyleBoxFlat = _make_box(card_fill, TILE_CORNER_RADIUS, tile_border, bw, shadow_col, 6 if unlocked else 2, Vector2(0.0, 3.0))
		var pbox: StyleBoxFlat = _make_box(card_fill.darkened(0.06), TILE_CORNER_RADIUS, tile_border, bw, shadow_col, 2, Vector2(0.0, 1.0))
		tile.add_theme_stylebox_override("normal", nbox)
		tile.add_theme_stylebox_override("hover", nbox)
		tile.add_theme_stylebox_override("pressed", pbox)
		tile.add_theme_stylebox_override("focus", StyleBoxEmpty.new())

		(refs["num"] as Label).add_theme_color_override("font_color", Color(text_col.r, text_col.g, text_col.b, 0.55))
		(refs["name"] as Label).add_theme_color_override("font_color", text_col if unlocked else soft_text)
		var pip: _DotMark = refs["pip"] as _DotMark
		pip.color = _rarity_color(rarity)
		pip.rim = card_fill
		pip.queue_redraw()
		var udot: _DotMark = refs["unseen"] as _DotMark
		udot.color = unseen_col
		udot.rim = card_fill
		udot.queue_redraw()
		var gstar: _StarGlyph = refs["gold_star"] as _StarGlyph
		gstar.color = gold_border
		gstar.outline = text_col
		gstar.queue_redraw()
		var smark: _SecretMark = refs["secret_mark"] as _SecretMark
		if smark != null:
			smark.fill = _rarity_color(CatCatalogScript.Rarity.SECRET).lerp(grid_col, 0.45)
			smark.ink = text_col
			smark.queue_redraw()

	_apply_detail_palette(is_night, bg_col, text_col, soft_text, grid_col, border_col, positive_col, gold_border, shadow_col)


func _apply_detail_palette(
	is_night: bool,
	bg_col: Color,
	text_col: Color,
	soft_text: Color,
	grid_col: Color,
	border_col: Color,
	positive_col: Color,
	gold_col: Color,
	shadow_col: Color
) -> void:
	if detail_backdrop == null:
		return
	if is_night:
		var nd: Color = bg_col.darkened(0.55)
		detail_backdrop.color = Color(nd.r, nd.g, nd.b, 0.72)
	else:
		detail_backdrop.color = Color(text_col.r, text_col.g, text_col.b, 0.48)

	var paper: Color = bg_col.lerp(grid_col, 0.35) if is_night else bg_col.lightened(0.28)
	var card_style: StyleBoxFlat = _make_box(paper, CARD_CORNER_RADIUS, border_col, 2, shadow_col, 14, Vector2(0.0, 6.0))
	_set_margins(card_style, 26.0, 24.0)
	detail_card.add_theme_stylebox_override("panel", card_style)

	var inset_fill: Color = grid_col.darkened(0.05) if is_night else grid_col.lerp(bg_col, 0.35)
	var inset_style: StyleBoxFlat = _make_box(inset_fill, 20, border_col, 1, Color(0, 0, 0, 0), 0, Vector2.ZERO)
	_set_margins(inset_style, 18.0, 14.0)
	detail_info_card.add_theme_stylebox_override("panel", inset_style)
	detail_fact_card.add_theme_stylebox_override("panel", inset_style.duplicate() as StyleBoxFlat)
	detail_source_card.add_theme_stylebox_override("panel", inset_style.duplicate() as StyleBoxFlat)

	var rarity: int = CatCatalogScript.Rarity.COMMON
	if not detail_cat_id.is_empty() and CatCatalogScript.has_cat(detail_cat_id):
		rarity = int(CatCatalogScript.get_cat(detail_cat_id)["rarity"])
	var rar_col: Color = _rarity_color(rarity)
	var rar_style: StyleBoxFlat = _make_box(rar_col, 16, rar_col.darkened(0.14), 1, Color(0, 0, 0, 0), 0, Vector2.ZERO)
	_set_margins(rar_style, 14.0, 5.0)
	detail_rarity_pill.add_theme_stylebox_override("panel", rar_style)
	detail_rarity_label.add_theme_color_override("font_color", bg_col if is_night else text_col)

	detail_number_label.add_theme_color_override("font_color", soft_text)
	detail_golden_tag.add_theme_color_override("font_color", gold_col)
	detail_tap_hint_label.add_theme_color_override("font_color", Color(text_col.r, text_col.g, text_col.b, 0.56))
	detail_name_label.add_theme_color_override("font_color", text_col)
	for k_lbl: Label in [detail_breed_title, detail_room_title, detail_personality_title, detail_spot_title, detail_friendship_title]:
		k_lbl.add_theme_color_override("font_color", soft_text)
	for v_lbl: Label in [detail_breed_label, detail_room_label, detail_personality_label, detail_spot_label, detail_fact_label, detail_source_label]:
		v_lbl.add_theme_color_override("font_color", text_col)
	detail_personality_desc_label.add_theme_color_override("font_color", soft_text)

	var smark: _SecretMark = detail_secret_mark as _SecretMark
	if smark != null:
		smark.fill = _rarity_color(CatCatalogScript.Rarity.SECRET).lerp(grid_col, 0.45)
		smark.ink = text_col
		smark.queue_redraw()
	var hearts: _HeartsRow = detail_friendship_hearts as _HeartsRow
	if hearts != null:
		hearts.fill_color = _palette_blanket_color(5).darkened(0.05 if is_night else 0.14)
		hearts.empty_color = inset_fill.lerp(text_col, 0.22)
		hearts.queue_redraw()

	var btn_text: Color = bg_col if is_night else text_col
	_apply_button_palette(detail_golden_button, gold_col, gold_col.darkened(0.16), btn_text, shadow_col, 20.0)
	_apply_button_palette(detail_close_button, positive_col, positive_col.darkened(0.12), btn_text, shadow_col, 24.0)


func _rarity_color(rarity: int) -> Color:
	match rarity:
		FILTER_ALL:
			return _palette_color("positive")
		CatCatalogScript.Rarity.COMMON:
			return _palette_blanket_color(1)   # mint
		CatCatalogScript.Rarity.RARE:
			return _palette_blanket_color(3)   # sky
		CatCatalogScript.Rarity.LEGENDARY:
			return _palette_blanket_color(4)   # butter / gold
		CatCatalogScript.Rarity.SECRET:
			return _palette_blanket_color(2)   # lavender
	return _palette_blanket_color(0)


func _apply_button_palette(
	button: Button,
	fill: Color,
	border: Color,
	label_color: Color,
	shadow_color: Color,
	margin_x: float,
	radius: int = BUTTON_CORNER_RADIUS,
	margin_y: float = 16.0
) -> void:
	var nbox: StyleBoxFlat = _make_box(fill, radius, border, 2, shadow_color, 6, Vector2(0.0, 3.0))
	_set_margins(nbox, margin_x, margin_y)
	var pbox: StyleBoxFlat = _make_box(fill.darkened(0.08), radius, border.darkened(0.10), 2, shadow_color, 2, Vector2(0.0, 1.0))
	_set_margins(pbox, margin_x, margin_y)
	var dbox: StyleBoxFlat = _make_box(Color(fill.r, fill.g, fill.b, 0.48), radius, Color(border.r, border.g, border.b, 0.48), 2, Color(0, 0, 0, 0), 0, Vector2.ZERO)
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


func _make_box(
	fill: Color,
	radius: int,
	border: Color,
	border_width: int,
	shadow: Color,
	shadow_size: int,
	shadow_offset: Vector2
) -> StyleBoxFlat:
	var box: StyleBoxFlat = StyleBoxFlat.new()
	box.bg_color = fill
	box.set_corner_radius_all(radius)
	box.corner_detail = CORNER_DETAIL
	box.anti_aliasing = true
	box.set_border_width_all(border_width)
	box.border_color = border
	box.shadow_color = shadow
	box.shadow_size = shadow_size
	box.shadow_offset = shadow_offset
	return box


func _set_margins(box: StyleBoxFlat, mx: float, my: float) -> void:
	box.content_margin_left = mx
	box.content_margin_right = mx
	box.content_margin_top = my
	box.content_margin_bottom = my


# ---------------------------------------------------------------------------
# Signals & interactions
# ---------------------------------------------------------------------------

func _connect_signals() -> void:
	var pal: Node = _get_autoload("Palette")
	if pal != null and pal.has_signal("theme_changed") and not pal.is_connected("theme_changed", _on_theme_changed):
		pal.connect("theme_changed", _on_theme_changed)


func _disconnect_signals() -> void:
	var pal: Node = _get_autoload("Palette")
	if pal != null and pal.has_signal("theme_changed") and pal.is_connected("theme_changed", _on_theme_changed):
		pal.disconnect("theme_changed", _on_theme_changed)


func _on_theme_changed(_is_night: bool) -> void:
	_apply_palette()


func _on_back_pressed() -> void:
	_play_sfx(&"ui_tap")
	_go_back()


func _handle_back() -> void:
	if _detail_open:
		close_detail()
	else:
		_go_back()


func _go_back() -> void:
	var router: Node = _get_autoload("Router")
	if router != null and router.has_method("go_to"):
		router.call("go_to", "main_menu")


func _on_filter_pressed(rarity: int) -> void:
	_play_sfx(&"ui_tap")
	set_filter(rarity)


func _on_tile_pressed(cat_id: String) -> void:
	_play_sfx(&"ui_tap")
	open_detail(cat_id)


func _on_detail_backdrop_input(event: InputEvent) -> void:
	if not _detail_open:
		return
	var tap: bool = (event is InputEventScreenTouch and not (event as InputEventScreenTouch).pressed) \
			or (event is InputEventMouseButton and not (event as InputEventMouseButton).pressed \
				and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT)
	if tap:
		close_detail()


func _on_detail_portrait_pressed() -> void:
	if detail_cat_id.is_empty() or not CatAlbumScript.is_unlocked(detail_cat_id):
		return
	if detail_cat_view.state == CatViewScript.State.SLEEPING:
		detail_cat_view.set_state(CatViewScript.State.WAITING)
		_play_sfx(&"ui_tap")
	else:
		detail_cat_view.set_state(CatViewScript.State.SLEEPING)
		_play_sfx(&"cat_sleep")


func _on_detail_golden_pressed() -> void:
	if detail_cat_id.is_empty():
		return
	var changed: bool = false
	if CatAlbumScript.can_craft_golden(detail_cat_id):
		changed = CatAlbumScript.craft_golden_fur(detail_cat_id)
	elif CatAlbumScript.can_unlock_legendary(detail_cat_id):
		changed = CatAlbumScript.unlock_legendary_with_shards(detail_cat_id)
	if changed:
		_play_sfx(&"cat_unlock")
		refresh()


func _on_detail_close_pressed() -> void:
	_play_sfx(&"ui_tap")
	close_detail()


func _kill_detail_tween() -> void:
	if _detail_tween != null and _detail_tween.is_valid():
		_detail_tween.kill()
	_detail_tween = null


# ---------------------------------------------------------------------------
# Autoload & formatting helpers (safe when preloaded in headless tests)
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
# Small procedural UI glyphs (drawn with draw_*, no text in art)
# ---------------------------------------------------------------------------

class _AlbumBar extends Control:
	var ratio: float = 0.0
	var track_color: Color = Color("#F3E3CC")
	var border_color: Color = Color("#DEC8AA")
	var fill_color: Color = Color("#7BC47F")

	func _draw() -> void:
		var r: Rect2 = Rect2(Vector2.ZERO, size)
		if r.size.x <= 2.0 or r.size.y <= 2.0:
			return
		var rad: float = r.size.y * 0.5
		var track: StyleBoxFlat = StyleBoxFlat.new()
		track.bg_color = track_color
		track.set_corner_radius_all(int(rad))
		track.set_border_width_all(1)
		track.border_color = border_color
		draw_style_box(track, r)
		var fill_w: float = clampf(ratio, 0.0, 1.0) * r.size.x
		if fill_w > 2.0:
			var fbox: StyleBoxFlat = StyleBoxFlat.new()
			fbox.bg_color = fill_color
			fbox.set_corner_radius_all(int(rad))
			draw_style_box(fbox, Rect2(Vector2.ZERO, Vector2(maxf(fill_w, r.size.y), r.size.y)))


class _DotMark extends Control:
	var color: Color = Color("#7BC47F")
	var rim: Color = Color("#FFF6EC")

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var c: Vector2 = size * 0.5
		var r: float = minf(size.x, size.y) * 0.5
		draw_circle(c, r, rim)
		draw_circle(c, maxf(r - 1.8, 1.0), color)


class _StarGlyph extends Control:
	var color: Color = Color("#FFD98E")
	var outline: Color = Color("#4A3B32")

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var c: Vector2 = size * 0.5
		var r: float = minf(size.x, size.y) * 0.46
		var inner: float = r * 0.36
		var pts: PackedVector2Array = PackedVector2Array([
			c + Vector2(0.0, -r), c + Vector2(inner, -inner),
			c + Vector2(r, 0.0), c + Vector2(inner, inner),
			c + Vector2(0.0, r), c + Vector2(-inner, inner),
			c + Vector2(-r, 0.0), c + Vector2(-inner, -inner),
		])
		draw_colored_polygon(pts, color)
		var closed: PackedVector2Array = pts.duplicate()
		closed.append(pts[0])
		draw_polyline(closed, Color(outline.r, outline.g, outline.b, 0.65), 1.4, true)


class _PawBadge extends Control:
	var color: Color = Color("#7BC47F")

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var c: Vector2 = size * 0.5
		var u: float = minf(size.x, size.y) * 0.5
		draw_circle(c + Vector2(0.0, u * 0.30), u * 0.38, color)
		for toe: Vector2 in [Vector2(-0.58, -0.10), Vector2(-0.22, -0.48), Vector2(0.22, -0.48), Vector2(0.58, -0.10)]:
			draw_circle(c + toe * u, u * 0.19, color)


class _SecretMark extends Control:
	var fill: Color = Color("#CDB4F6")
	var ink: Color = Color("#4A3B32")

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var c: Vector2 = size * 0.5
		var r: float = minf(size.x, size.y) * 0.38
		draw_circle(c, r, Color(fill.r, fill.g, fill.b, 0.55))
		draw_arc(c, r, 0.0, TAU, 28, Color(ink.r, ink.g, ink.b, 0.35), 2.2, true)
		var font: Font = ThemeDB.fallback_font
		var fsize: int = maxi(int(r * 1.15), 22)
		var text: String = "?"
		var ts: Vector2 = font.get_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, -1, fsize)
		var ascent: float = font.get_ascent(fsize)
		var pos: Vector2 = Vector2(c.x - ts.x * 0.5, c.y + ascent * 0.36)
		draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, Color(ink.r, ink.g, ink.b, 0.78))


class _HeartsRow extends Control:
	var filled: int = 1
	var total: int = 5
	var fill_color: Color = Color("#F288A4")
	var empty_color: Color = Color(0.3, 0.25, 0.2, 0.22)

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var step: float = size.x / float(maxi(total, 1))
		var r: float = minf(step * 0.34, size.y * 0.38)
		for i: int in range(total):
			var cx: float = step * (float(i) + 0.5)
			var cy: float = size.y * 0.52
			var col: Color = fill_color if i < filled else empty_color
			_draw_heart(Vector2(cx, cy), r, col)

	func _draw_heart(c: Vector2, r: float, col: Color) -> void:
		draw_circle(c + Vector2(-r * 0.45, -r * 0.22), r * 0.52, col)
		draw_circle(c + Vector2(r * 0.45, -r * 0.22), r * 0.52, col)
		var tri: PackedVector2Array = PackedVector2Array([
			c + Vector2(-r * 0.94, -r * 0.04),
			c + Vector2(r * 0.94, -r * 0.04),
			c + Vector2(0.0, r * 0.92),
		])
		draw_colored_polygon(tri, col)
