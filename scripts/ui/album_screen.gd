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
const TILE_MIN_SIZE: Vector2 = Vector2(180.0, 236.0)
const TILE_CAT_SIZE: float = 150.0
## Art pack: painted portrait culling / sleepy life.
const CULL_CHECK_SEC: float = 0.2
const TILE_NAP_SEC: float = 4.5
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
var _detail_portrait: _AlbumPortrait = null
var _detail_portrait_cat: String = ""
var _cull_wait: float = 0.0
var _tap_rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if theme == null and ResourceLoader.exists(THEME_PATH):
		theme = load(THEME_PATH) as Theme
	CatAlbumScript.check_milestones()
	_tap_rng.randomize()
	_build_ui()
	_connect_signals()
	refresh()
	set_process(true)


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


## Art pack: only portraits inside the visible scroll area animate (checked a few times a second).
func _process(delta: float) -> void:
	_cull_wait -= delta
	if _cull_wait > 0.0:
		return
	_cull_wait = CULL_CHECK_SEC
	_update_portrait_culling()


func _update_portrait_culling() -> void:
	var motion: bool = UiTokens.motion_enabled() and is_visible_in_tree()
	# The detail card covers the grid: grid portraits rest while it is open (running naps still finish).
	var grid_motion: bool = motion and not _detail_open
	var view: Rect2 = scroll_container.get_global_rect() if scroll_container != null else Rect2()
	view = view.grow(40.0)
	for cid_v: Variant in _tile_refs.keys():
		var refs: Dictionary = _tile_refs[cid_v] as Dictionary
		var portrait: _AlbumPortrait = refs.get("portrait", null) as _AlbumPortrait
		if portrait == null:
			continue
		var on_screen: bool = grid_motion and portrait.mode == _AlbumPortrait.Mode.OPEN \
				and view.intersects(portrait.get_global_rect())
		if portrait.animating != on_screen:
			portrait.animating = on_screen
	if _detail_portrait != null:
		var want: bool = motion and _detail_open and _detail_portrait.visible
		if _detail_portrait.animating != want:
			_detail_portrait.animating = want


## Deterministic "dozing" cats: about a third by day, two thirds at night.
func _is_dozing(cat_id: String) -> bool:
	var h: int = absi(hash(cat_id))
	if _is_night_mode():
		return h % 3 != 2
	return h % 3 == 0


func _portrait_phase(cat_id: String) -> float:
	return float(absi(hash(cat_id + "#phase")) % 1000) / 1000.0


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
	# The grid cat keeps the mood of the detail card: put to sleep there, it naps a little longer here.
	if detail_cat_view != null and detail_cat_view.state == CatViewScript.State.SLEEPING:
		var refs: Dictionary = _tile_refs.get(detail_cat_id, {}) as Dictionary
		var portrait: _AlbumPortrait = refs.get("portrait", null) as _AlbumPortrait
		if portrait != null and portrait.mode == _AlbumPortrait.Mode.OPEN:
			portrait.nap(TILE_NAP_SEC)
	_cull_wait = 0.0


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

	_detail_portrait = _AlbumPortrait.new()
	_detail_portrait.name = "DetailPortrait"
	_detail_portrait.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_detail_portrait.offset_left = 6.0
	_detail_portrait.offset_top = 6.0
	_detail_portrait.offset_right = -6.0
	_detail_portrait.offset_bottom = -6.0
	_detail_portrait.visible = false
	detail_portrait_button.add_child(_detail_portrait)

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
	_cull_wait = 0.0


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
	var portrait: _AlbumPortrait = null
	var pic: Texture2D = ArtAssets.album_cat(cid) if unlocked else ArtAssets.album_cat("card_locked")
	if is_secret_locked:
		qmark = _SecretMark.new()
		qmark.name = "SecretMark"
		qmark.custom_minimum_size = Vector2(TILE_CAT_SIZE, TILE_CAT_SIZE)
		port_center.add_child(qmark)
	elif pic != null:
		portrait = _AlbumPortrait.new()
		portrait.name = "CatPortrait"
		portrait.custom_minimum_size = Vector2(TILE_CAT_SIZE, TILE_CAT_SIZE)
		portrait.picture = pic
		portrait.mode = _AlbumPortrait.Mode.OPEN if unlocked else _AlbumPortrait.Mode.LOCKED
		portrait.golden = golden
		portrait.dozing = unlocked and _is_dozing(cid)
		portrait.night = _is_night_mode()
		portrait.phase = _portrait_phase(cid)
		port_center.add_child(portrait)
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
		"portrait": portrait,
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

	var dpic: Texture2D = ArtAssets.album_cat(detail_cat_id) if unlocked else ArtAssets.album_cat("card_locked")
	var use_pic: bool = dpic != null and not is_secret_locked
	if _detail_portrait != null:
		_detail_portrait.visible = use_pic
		if use_pic:
			if _detail_portrait_cat != detail_cat_id:
				_detail_portrait_cat = detail_cat_id
				_detail_portrait.reset_effects()
			_detail_portrait.picture = dpic
			_detail_portrait.mode = _AlbumPortrait.Mode.OPEN if unlocked else _AlbumPortrait.Mode.LOCKED
			_detail_portrait.golden = golden
			_detail_portrait.dozing = unlocked and _is_dozing(detail_cat_id)
			_detail_portrait.night = _is_night_mode()
			_detail_portrait.phase = _portrait_phase(detail_cat_id)
			_detail_portrait.hold_nap = unlocked and detail_cat_view.state == CatViewScript.State.SLEEPING
			_detail_portrait.queue_redraw()
	if is_secret_locked:
		detail_cat_view.visible = false
		detail_secret_mark.visible = true
		detail_tap_hint_label.visible = false
		detail_name_label.text = tr("ALBUM_SECRET_NAME")
	else:
		detail_cat_view.visible = not use_pic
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
		var portrait: _AlbumPortrait = refs.get("portrait", null) as _AlbumPortrait
		if portrait != null:
			portrait.night = is_night
			portrait.dozing = unlocked and _is_dozing(str(cid))
			portrait.queue_redraw()
	if _detail_portrait != null:
		_detail_portrait.night = is_night
		if not detail_cat_id.is_empty():
			_detail_portrait.dozing = CatAlbumScript.is_unlocked(detail_cat_id) and _is_dozing(detail_cat_id)
		_detail_portrait.queue_redraw()
	_cull_wait = 0.0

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
	_tile_react(cat_id)
	open_detail(cat_id)


## Tapping a collected cat makes it curl up for a short nap or purr a little heart.
func _tile_react(cat_id: String) -> void:
	if not _tile_refs.has(cat_id):
		return
	var portrait: _AlbumPortrait = (_tile_refs[cat_id] as Dictionary).get("portrait", null) as _AlbumPortrait
	if portrait == null or portrait.mode != _AlbumPortrait.Mode.OPEN:
		return
	if portrait.is_napping() or _tap_rng.randf() < 0.5:
		portrait.purr()
	else:
		portrait.nap(TILE_NAP_SEC)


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
		_play_sfx(&"mrr")
		if _detail_portrait != null:
			_detail_portrait.wake()
			_detail_portrait.purr()
	else:
		detail_cat_view.set_state(CatViewScript.State.SLEEPING)
		_play_sfx(&"cat_sleep")
		if _detail_portrait != null:
			_detail_portrait.hold_nap = true
			_detail_portrait.nap(0.6)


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
		var card: Texture2D = ArtAssets.album_cat("card_secret")
		if card != null:
			ArtAssets.draw_contain(self, card, Rect2(Vector2.ZERO, size))
			return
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
		# Art pack: painted hearts (full / empty) when present, vector hearts otherwise.
		var full_tex: Texture2D = ArtAssets.album_cat("heart_full")
		var empty_tex: Texture2D = ArtAssets.album_cat("heart_empty")
		var side: float = minf(step * 0.86, size.y)
		for i: int in range(total):
			var cx: float = step * (float(i) + 0.5)
			var cy: float = size.y * 0.52
			var tex: Texture2D = full_tex if i < filled else empty_tex
			if tex != null:
				var cell: Rect2 = Rect2(Vector2(cx, size.y * 0.5) - Vector2(side, side) * 0.5, Vector2(side, side))
				ArtAssets.draw_contain(self, tex, cell, Color(1.0, 1.0, 1.0, 1.0 if i < filled else 0.85))
				continue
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


## Art pack: a painted album portrait with sleepy life. The picture keeps its own painted frame still while
## the inner picture breathes from the bottom (a tiny zoom, so nothing spills over the frame). Dozing cats get
## a soft moon-glow and floating zzz sprites; nap() adds a warm dim veil and slower breathing; purr() pops
## little hearts. Golden cats get a warm gold wash, a moving shimmer band, twinkling sparkles and the painted
## gold frame. Locked cards (card_locked) stay a still silhouette. Animates only while `animating` is true
## (the screen culls off-screen tiles) and motion is enabled; otherwise draws a settled frame.
class _AlbumPortrait extends Control:
	enum Mode { OPEN, LOCKED, SECRET }

	const INSET: float = 0.09
	const BREATH_AMP: float = 0.024
	const BREATH_AWAKE_SEC: float = 3.0
	const BREATH_DOZE_SEC: float = 4.2
	const BREATH_NAP_SEC: float = 5.2
	const FRAME_STEP_SEC: float = 1.0 / 30.0

	static var _gold_frame_box: StyleBoxTexture = null

	var picture: Texture2D = null
	var mode: int = Mode.OPEN
	var golden: bool = false
	var dozing: bool = false
	var night: bool = false
	var phase: float = 0.0
	## Detail card: nap until wake() instead of a timed nap.
	var hold_nap: bool = false
	var animating: bool = false:
		set(value):
			if value and not animating:
				# Coming into view: a dozing cat puffs its first zzz soon, not after a long wait.
				_zzz_wait = minf(_zzz_wait, 0.25 + _rng.randf() * 0.9)
			animating = value
			_update_processing()

	var _t: float = 0.0
	var _since_draw: float = 0.0
	var _nap_left: float = 0.0
	var _nap_amount: float = 0.0
	var _zzz: Array[Dictionary] = []
	var _zzz_wait: float = 1.0
	var _hearts: Array[Dictionary] = []
	var _rng: RandomNumberGenerator = RandomNumberGenerator.new()

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_process(false)

	func _ready() -> void:
		_rng.seed = hash(name) ^ int(phase * 1000.0)
		_zzz_wait = 0.6 + fmod(phase, 1.0) * 2.0
		_t = phase * 7.0
		visibility_changed.connect(_update_processing)
		_update_processing()

	func is_napping() -> bool:
		return hold_nap or _nap_left > 0.0

	## Curls up for `duration` seconds (or until wake() when hold_nap is set).
	func nap(duration: float = 4.5) -> void:
		if mode != Mode.OPEN:
			return
		_nap_left = maxf(_nap_left, duration)
		if not UiTokens.motion_enabled():
			# Reduced motion: a settled napping frame that simply ends after the nap.
			_nap_amount = 1.0
			if not hold_nap and is_inside_tree():
				get_tree().create_timer(duration).timeout.connect(_end_still_nap)
		_spawn_zzz()
		_update_processing()
		queue_redraw()

	func _end_still_nap() -> void:
		if UiTokens.motion_enabled() or hold_nap:
			return
		_nap_left = 0.0
		_nap_amount = 0.0
		queue_redraw()

	## Clears running naps, hearts and zzz (the detail card reuses one portrait for every cat).
	func reset_effects() -> void:
		hold_nap = false
		_nap_left = 0.0
		_nap_amount = 0.0
		_hearts.clear()
		_zzz.clear()
		_zzz_wait = 0.3 + _rng.randf() * 0.6
		_update_processing()
		queue_redraw()

	func wake() -> void:
		hold_nap = false
		_nap_left = 0.0
		if not UiTokens.motion_enabled():
			_nap_amount = 0.0
		_update_processing()
		queue_redraw()

	## Little purr: a pop of hearts over the head.
	func purr() -> void:
		if mode != Mode.OPEN:
			return
		var count: int = 3 if UiTokens.motion_enabled() else 1
		for i: int in range(count):
			_hearts.append({
				"age": -float(i) * 0.12,
				"life": 1.1,
				"x": 0.5 + (float(i) - float(count - 1) * 0.5) * 0.2,
				"s": 0.20 - float(i % 2) * 0.04,
			})
		if not UiTokens.motion_enabled() and is_inside_tree():
			# Reduced motion: one still heart that goes away again.
			get_tree().create_timer(0.9).timeout.connect(_clear_still_hearts)
		_update_processing()
		queue_redraw()

	func _clear_still_hearts() -> void:
		if UiTokens.motion_enabled():
			return
		_hearts.clear()
		queue_redraw()

	func _update_processing() -> void:
		var busy: bool = not _hearts.is_empty() or not _zzz.is_empty() or _nap_left > 0.0 \
				or absf(_nap_amount - (1.0 if hold_nap else 0.0)) > 0.001
		var run: bool = is_visible_in_tree() and UiTokens.motion_enabled() and (animating or busy)
		set_process(run)
		if not UiTokens.motion_enabled():
			_nap_amount = 1.0 if is_napping() else 0.0
			queue_redraw()

	func _process(delta: float) -> void:
		_t += delta
		if _nap_left > 0.0:
			_nap_left = maxf(0.0, _nap_left - delta)
		var nap_target: float = 1.0 if is_napping() else 0.0
		_nap_amount = move_toward(_nap_amount, nap_target, delta * 1.6)
		# Floating zzz while dozing or napping.
		if mode == Mode.OPEN and (dozing or is_napping()) and animating:
			_zzz_wait -= delta
			if _zzz_wait <= 0.0:
				_spawn_zzz()
				_zzz_wait = (1.5 if is_napping() else 2.6) + _rng.randf() * 1.2
		var w: int = 0
		for i: int in range(_zzz.size()):
			var z: Dictionary = _zzz[i]
			z["age"] = float(z["age"]) + delta
			if float(z["age"]) < float(z["life"]):
				_zzz[w] = z
				w += 1
		_zzz.resize(w)
		w = 0
		for i: int in range(_hearts.size()):
			var h: Dictionary = _hearts[i]
			h["age"] = float(h["age"]) + delta
			if float(h["age"]) < float(h["life"]):
				_hearts[w] = h
				w += 1
		_hearts.resize(w)
		_since_draw += delta
		if _since_draw >= FRAME_STEP_SEC:
			_since_draw = 0.0
			queue_redraw()
		if not animating and _hearts.is_empty() and _zzz.is_empty() and _nap_left <= 0.0 \
				and absf(_nap_amount - nap_target) <= 0.001:
			set_process(false)
			queue_redraw()

	func _spawn_zzz() -> void:
		if not UiTokens.motion_enabled() or _zzz.size() >= 3:
			return
		_zzz.append({"age": 0.0, "life": 2.6, "big": _rng.randf() < 0.5, "dx": _rng.randf_range(-0.04, 0.05)})

	func _picture_rect() -> Rect2:
		if picture == null:
			return Rect2(Vector2.ZERO, size)
		var tsz: Vector2 = picture.get_size()
		var sc: float = minf(size.x / tsz.x, size.y / tsz.y)
		var dsz: Vector2 = tsz * sc
		return Rect2((size - dsz) * 0.5, dsz)

	func _breath() -> float:
		if not UiTokens.motion_enabled() or mode != Mode.OPEN:
			return 0.0
		var period: float = BREATH_AWAKE_SEC
		if dozing:
			period = BREATH_DOZE_SEC
		period = lerpf(period, BREATH_NAP_SEC, _nap_amount)
		return 0.5 + 0.5 * sin(_t * TAU / period + phase * TAU)

	func _draw() -> void:
		if picture == null or size.x < 8.0 or size.y < 8.0:
			return
		var dst: Rect2 = _picture_rect()
		var sleepy: float = maxf(_nap_amount, 0.55 if dozing else 0.0)
		var pulse: float = 0.5 + 0.5 * sin(_t * 1.3 + phase * 4.0)
		# Soft moon-glow halo behind a dozing / napping cat.
		if mode == Mode.OPEN and sleepy > 0.0:
			var halo: Texture2D = ArtAssets.vfx("lamp_halo")
			var glow_col: Color = Color(0.74, 0.82, 1.0) if night else Color(1.0, 0.90, 0.68)
			glow_col.a = ((0.42 if night else 0.30) + 0.16 * pulse) * sleepy
			# Card-shaped glow hugging the frame (moonlight by night, lamplight by day).
			var rim_col: Color = Color(0.70, 0.80, 1.0) if night else Color(1.0, 0.86, 0.58)
			rim_col.a = ((0.55 if night else 0.32) + 0.2 * pulse) * sleepy
			UiDraw.draw_soft_shadow(self, dst.grow(-1.0), dst.size.x * 0.1, rim_col, Vector2.ZERO)
			var gsz: Vector2 = dst.size * 1.42
			var grect: Rect2 = Rect2(dst.get_center() - gsz * 0.5 - Vector2(0.0, dst.size.y * 0.04), gsz)
			if halo != null:
				draw_texture_rect(halo, grect, false, glow_col)
			else:
				draw_circle(grect.get_center(), gsz.x * 0.36, Color(glow_col.r, glow_col.g, glow_col.b, glow_col.a * 0.5))
		var tint: Color = Color.WHITE
		if golden:
			tint = Color(1.0, 0.93, 0.70)
		if night:
			tint = tint * Color(0.94, 0.93, 1.0)
		# Still painted frame (whole picture), then the breathing inner picture over it.
		draw_texture_rect(picture, dst, false, tint)
		if mode == Mode.OPEN:
			var b: float = _breath()
			if b > 0.0:
				var sy: float = 1.0 + BREATH_AMP * b
				var sx: float = 1.0 + BREATH_AMP * 0.35 * b
				var tsz: Vector2 = picture.get_size()
				var src_in: Rect2 = Rect2(tsz * INSET, tsz * (1.0 - INSET * 2.0))
				var dst_in: Rect2 = Rect2(dst.position + dst.size * INSET, dst.size * (1.0 - INSET * 2.0))
				var sw: float = src_in.size.x / sx
				var sh: float = src_in.size.y / sy
				var src: Rect2 = Rect2(
					Vector2(src_in.position.x + (src_in.size.x - sw) * 0.5, src_in.end.y - sh),
					Vector2(sw, sh)
				)
				draw_texture_rect_region(picture, dst_in, src, tint)
			_draw_veil(dst, sleepy)
		if golden:
			_draw_golden(dst)
		_draw_zzz(dst)
		_draw_hearts(dst)

	func _draw_veil(dst: Rect2, sleepy: float) -> void:
		var amount: float = maxf(_nap_amount, sleepy * 0.45)
		if amount <= 0.01:
			return
		var inner: Rect2 = Rect2(dst.position + dst.size * 0.035, dst.size * 0.93)
		var veil: Color = Color(0.20, 0.17, 0.36) if night else Color(0.42, 0.26, 0.16)
		veil.a = 0.24 * amount
		UiDraw.draw_rounded_rect(self, inner, dst.size.x * 0.09, veil)

	func _draw_golden(dst: Rect2) -> void:
		var inner: Rect2 = Rect2(dst.position + dst.size * INSET, dst.size * (1.0 - INSET * 2.0))
		# Moving shimmer band (diagonal), clipped to the inner picture.
		var cycle: float = 3.4
		var tt: float = fmod(_t + phase * cycle, cycle) / cycle if UiTokens.motion_enabled() else 0.35
		var span: float = inner.size.x + inner.size.y
		var cx: float = inner.position.x - inner.size.y + span * tt * 1.3
		var bw: float = inner.size.x * 0.16
		var band: PackedVector2Array = PackedVector2Array([
			Vector2(cx, inner.end.y), Vector2(cx + bw, inner.end.y),
			Vector2(cx + bw + inner.size.y, inner.position.y), Vector2(cx + inner.size.y, inner.position.y),
		])
		var box: PackedVector2Array = PackedVector2Array([
			inner.position, Vector2(inner.end.x, inner.position.y), inner.end, Vector2(inner.position.x, inner.end.y),
		])
		if UiTokens.motion_enabled():
			var clipped: Array[PackedVector2Array] = Geometry2D.intersect_polygons(band, box)
			for poly: PackedVector2Array in clipped:
				if poly.size() >= 3:
					draw_colored_polygon(poly, Color(1.0, 0.97, 0.82, 0.24))
		# Painted gold frame over the portrait's own frame.
		var box_style: StyleBoxTexture = _gold_frame()
		if box_style != null:
			var tex_w: float = box_style.texture.get_size().x
			var k: float = dst.size.x / tex_w
			draw_set_transform(dst.position, 0.0, Vector2(k, k))
			draw_style_box(box_style, Rect2(Vector2.ZERO, dst.size / k))
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		else:
			UiDraw.draw_inner_rim(self, dst.grow(-2.0), dst.size.x * 0.1, Color(0.95, 0.74, 0.26, 0.9), 3.0)
		# Twinkling sparkles.
		var spark: Texture2D = ArtAssets.vfx("sparkle")
		var spots: Array[Vector2] = [Vector2(0.20, 0.20), Vector2(0.82, 0.30), Vector2(0.74, 0.78)]
		for i: int in range(spots.size()):
			var tw: float = 0.5 + 0.5 * sin(_t * 2.4 + float(i) * 2.1 + phase * 5.0)
			if not UiTokens.motion_enabled():
				tw = 0.7
			var s: float = dst.size.x * (0.07 + 0.05 * tw)
			var c: Vector2 = dst.position + dst.size * spots[i]
			var col: Color = Color(1.0, 1.0, 1.0, 0.35 + 0.6 * tw)
			if spark != null:
				draw_texture_rect(spark, Rect2(c - Vector2(s, s) * 0.5, Vector2(s, s)), false, col)
			else:
				draw_circle(c, s * 0.25, Color(1.0, 0.95, 0.7, col.a))

	static func _gold_frame() -> StyleBoxTexture:
		if _gold_frame_box != null:
			return _gold_frame_box
		var tex: Texture2D = ArtAssets.album_cat("card_golden")
		if tex == null:
			return null
		var sb: StyleBoxTexture = StyleBoxTexture.new()
		sb.texture = tex
		var m: float = roundf(tex.get_size().x * 0.085)
		sb.texture_margin_left = m
		sb.texture_margin_right = m
		sb.texture_margin_top = m
		sb.texture_margin_bottom = m
		sb.draw_center = false
		_gold_frame_box = sb
		return sb

	func _draw_zzz(dst: Rect2) -> void:
		var items: Array[Dictionary] = _zzz
		if not UiTokens.motion_enabled() and mode == Mode.OPEN and (dozing or _nap_amount > 0.5):
			# Reduced motion: one settled zzz instead of floating ones.
			items = [{"age": 0.75, "life": 2.6, "big": true, "dx": 0.0, "still": true}]
		if items.is_empty():
			return
		var z1: Texture2D = ArtAssets.vfx("zzz_1")
		var z2: Texture2D = ArtAssets.vfx("zzz_2")
		var ink: Color = Color(0.46, 0.44, 0.78) if night else Color(0.45, 0.36, 0.62)
		for z: Dictionary in items:
			var t: float = clampf(float(z["age"]) / float(z["life"]), 0.0, 1.0)
			var a: float = minf(t / 0.18, 1.0) * (1.0 - smoothstep(0.6, 1.0, t))
			if z.has("still"):
				a = 0.9
			var tex: Texture2D = z1 if bool(z["big"]) else z2
			var wz: float = dst.size.x * lerpf(0.22, 0.34, t)
			var pos: Vector2 = dst.position + Vector2(
				dst.size.x * (0.56 + float(z["dx"]) + 0.12 * t + 0.03 * sin(t * 6.0)),
				dst.size.y * (0.44 - 0.28 * t))
			var col: Color = Color(ink.r, ink.g, ink.b, 0.92 * a)
			if tex != null:
				var hz: float = wz * tex.get_size().y / tex.get_size().x
				draw_texture_rect(tex, Rect2(pos - Vector2(0.0, hz), Vector2(wz, hz)), false, col)
			else:
				UiDraw.draw_z(self, pos, wz * 0.4, col, 2.0)

	func _draw_hearts(dst: Rect2) -> void:
		if _hearts.is_empty():
			return
		var heart: Texture2D = ArtAssets.album_cat("heart_full")
		for h: Dictionary in _hearts:
			var age: float = float(h["age"])
			if age < 0.0:
				continue
			var t: float = clampf(age / float(h["life"]), 0.0, 1.0)
			var pop: float = 1.0
			if UiTokens.motion_enabled():
				var k: float = minf(t / 0.2, 1.0)
				pop = k + 0.28 * sin(k * PI)
			var a: float = 1.0 - smoothstep(0.65, 1.0, t)
			var s: float = dst.size.x * float(h["s"]) * pop
			var c: Vector2 = dst.position + Vector2(dst.size.x * float(h["x"]), dst.size.y * (0.26 - 0.24 * t))
			var col: Color = Color(1.0, 1.0, 1.0, a)
			if heart != null:
				draw_texture_rect(heart, Rect2(c - Vector2(s, s) * 0.5, Vector2(s, s)), false, col)
			else:
				draw_circle(c, s * 0.3, Color(0.95, 0.48, 0.62, a))
