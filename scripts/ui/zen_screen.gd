class_name ZenScreen
extends Control

## Day 22 / Stage 1 Redesign (design 11.3): Zen Mode setup screen — unlocks after Level 30
## (current_level >= 31). Features a compact live board preview strip, 64 px pillow chips
## with kind emblems and shape silhouettes via UiIcons, an X / 3 kinds pill, and cached
## UiTheme styles that update only changed chip groups on selection.

const SafeAreaContainerScript = preload("res://scripts/ui/safe_area_container.gd")
const TouchScrollScript = preload("res://scripts/ui/touch_scroll.gd")
const ZenModeScript = preload("res://scripts/core/zen_mode.gd")
const PaletteScript = preload("res://scripts/autoload/palette.gd")
const THEME_PATH: String = "res://ui/theme/main_theme.tres"

var safe_area_container: SafeAreaContainerScript
var back_button: Button
var solved_pill: PanelContainer
var solved_label: Label
var title_label: Label
var sub_label: Label
var locked_card: PanelContainer
var locked_label: Label
var config_scroll: ScrollContainer
var size_buttons: Array[Button] = []
var tier_minus_button: Button
var tier_label: Label
var tier_plus_button: Button
var kind_buttons: Dictionary = {}     # kind_name -> Button
var shape_buttons: Dictionary = {}    # shape_name ("" = rect) -> Button
var play_button: Button

var config: Dictionary = {}

var _background: ColorRect
var _header_cat: _ZenHeaderCat
var _solved_icon: UiIconView
var _lock_icon: UiIconView
var _preview_card: PanelContainer
var _board_preview: _BoardPreview
var _preview_title_label: Label
var _preview_meta_label: Label
var _preview_paws: _TierPaws
var _kinds_count_pill: PanelContainer
var _kinds_count_label: Label
var _section_cards: Array[PanelContainer] = []
var _section_titles: Array[Label] = []
var _section_icons: Array[UiIconView] = []
var _kind_icons: Dictionary = {}      # kind_name -> UiIconView
var _shape_glyphs: Dictionary = {}    # shape_name -> _ShapeGlyph
var _shape_masks: Dictionary = {}     # shape_name -> PackedStringArray
var _stagger_tweens: Array[Tween] = []


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if theme == null and ResourceLoader.exists(THEME_PATH):
		theme = load(THEME_PATH) as Theme
	config = ZenModeScript.saved_config()
	_build_shape_masks()
	_build_ui()
	_connect_signals()
	refresh()
	var cards: Array[Control] = []
	if locked_card.visible:
		cards.append(locked_card)
	else:
		cards.append(_preview_card)
		for sc: PanelContainer in _section_cards:
			cards.append(sc)
	_stagger_cards(cards)


func _exit_tree() -> void:
	_kill_animations()
	_disconnect_signals()


func _notification(what: int) -> void:
	if not is_node_ready():
		return
	if what == NOTIFICATION_TRANSLATION_CHANGED:
		refresh()
	elif what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_go_back()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		var vp: Viewport = get_viewport()
		if vp != null:
			vp.set_input_as_handled()
		_go_back()


## Refreshes unlock state, labels, preview, and palette styling across the screen.
func refresh() -> void:
	if play_button == null:
		return
	var unlocked: bool = ZenModeScript.is_unlocked(_current_level())
	back_button.text = tr("BACK")
	solved_label.text = LocaleUtil.format_count(ZenModeScript.solved_count(), "ZEN_SOLVED_PILL_ONE", "ZEN_SOLVED_PILL")
	title_label.text = tr("ZEN_TITLE")
	sub_label.text = tr("ZEN_SUB")

	locked_card.visible = not unlocked
	config_scroll.visible = unlocked
	play_button.visible = unlocked
	if not unlocked:
		locked_label.text = tr("ZEN_LOCKED_TEXT")
	else:
		_refresh_controls()
	_apply_palette()
	AppSettings.apply_accessibility_to_tree(self)
	AppSettings.set_accessible_label(back_button, back_button.text)
	AppSettings.set_accessible_label(play_button, play_button.text)


## Selects a board size preset and restyles only the size chips + live preview.
func select_size(sz: Vector2i) -> void:
	config["width"] = sz.x
	config["height"] = sz.y
	config = ZenModeScript.sanitize_config(config)
	_refresh_preview()
	_apply_size_styles()
	for sb: Button in size_buttons:
		AppSettings.apply_accessibility_to_tree(sb)


## Steps the difficulty tier (T1..T9) and updates the stepper + live preview.
func step_tier(delta: int) -> void:
	config["tier"] = clampi(int(config["tier"]) + delta, ZenModeScript.MIN_TIER, ZenModeScript.MAX_TIER)
	_refresh_tier_controls()
	_refresh_preview()


## Toggles a special cat kind (up to MAX_KINDS) and restyles only kind chips + preview.
func toggle_kind(kind_name: String) -> void:
	var list: Array = (config["kinds"] as Array).duplicate()
	if list.has(kind_name):
		list.erase(kind_name)
	elif list.size() < ZenModeScript.MAX_KINDS:
		list.append(kind_name)
	config["kinds"] = list
	config = ZenModeScript.sanitize_config(config)
	_refresh_kinds_pill()
	_refresh_preview()
	_apply_kind_styles()
	for kb_v: Variant in kind_buttons.values():
		var kb: Button = kb_v as Button
		if kb != null:
			AppSettings.apply_accessibility_to_tree(kb)


## Selects a board shape ("" = rectangle) and restyles only shape chips + preview.
func select_shape(shape_name: String) -> void:
	config["shape"] = shape_name
	config = ZenModeScript.sanitize_config(config)
	_refresh_preview()
	_apply_shape_styles()
	for shb_v: Variant in shape_buttons.values():
		var shb: Button = shb_v as Button
		if shb != null:
			AppSettings.apply_accessibility_to_tree(shb)


func _build_shape_masks() -> void:
	_shape_masks.clear()
	_shape_masks[""] = PackedStringArray([".....", ".....", ".....", ".....", "....."])
	for sn: String in ShapeLibrary.NAMES:
		_shape_masks[sn] = ShapeLibrary.mask(sn, 7, 7)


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

	var top_bar: HBoxContainer = HBoxContainer.new()
	top_bar.name = "TopBar"
	top_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_bar.add_theme_constant_override("separation", UiTokens.SP_MD)
	content.add_child(top_bar)

	back_button = Button.new()
	back_button.name = "BackButton"
	back_button.custom_minimum_size = Vector2(160.0, float(UiTokens.BTN_H))
	back_button.pressed.connect(_on_back_pressed)
	top_bar.add_child(back_button)

	var spacer: Control = Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_bar.add_child(spacer)

	solved_pill = PanelContainer.new()
	solved_pill.name = "SolvedPill"
	solved_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	solved_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_bar.add_child(solved_pill)

	var solved_row: HBoxContainer = HBoxContainer.new()
	solved_row.alignment = BoxContainer.ALIGNMENT_CENTER
	solved_row.add_theme_constant_override("separation", UiTokens.SP_SM)
	solved_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	solved_pill.add_child(solved_row)

	_solved_icon = UiIconView.new()
	_solved_icon.name = "SolvedZenIcon"
	_solved_icon.icon_id = &"zen"
	_solved_icon.primary_key = "positive"
	_solved_icon.secondary_key = "surface"
	_solved_icon.ink_key = "text"
	_solved_icon.custom_minimum_size = Vector2(26.0, 26.0)
	_solved_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	solved_row.add_child(_solved_icon)

	solved_label = _new_label("SolvedLabel", HORIZONTAL_ALIGNMENT_CENTER)
	solved_row.add_child(solved_label)

	_header_cat = _ZenHeaderCat.new()
	_header_cat.name = "ZenHeaderCat"
	_header_cat.custom_minimum_size = Vector2(148.0, 106.0)
	_header_cat.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	content.add_child(_header_cat)

	title_label = _new_label("TitleLabel", HORIZONTAL_ALIGNMENT_CENTER)
	content.add_child(title_label)

	sub_label = _new_label("SubLabel", HORIZONTAL_ALIGNMENT_CENTER)
	sub_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(sub_label)

	var lock_hero: _ZenHeroCard = _ZenHeroCard.new()
	lock_hero.name = "LockedCard"
	lock_hero.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lock_hero.visible = false
	content.add_child(lock_hero)
	locked_card = lock_hero

	var lock_box: VBoxContainer = VBoxContainer.new()
	lock_box.alignment = BoxContainer.ALIGNMENT_CENTER
	lock_box.add_theme_constant_override("separation", 12)
	lock_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	locked_card.add_child(lock_box)

	_lock_icon = UiIconView.new()
	_lock_icon.name = "LockIcon"
	_lock_icon.icon_id = &"lock"
	_lock_icon.primary_key = "accent"
	_lock_icon.secondary_key = "surface"
	_lock_icon.ink_key = "text"
	_lock_icon.custom_minimum_size = Vector2(44.0, 44.0)
	_lock_icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	lock_box.add_child(_lock_icon)

	locked_label = _new_label("LockedLabel", HORIZONTAL_ALIGNMENT_CENTER)
	locked_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lock_box.add_child(locked_label)

	config_scroll = TouchScrollScript.new()
	config_scroll.name = "ZenConfigScroll"
	config_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	config_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	config_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	content.add_child(config_scroll)

	var cfg_margin: MarginContainer = MarginContainer.new()
	cfg_margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cfg_margin.add_theme_constant_override("margin_right", 10)
	cfg_margin.add_theme_constant_override("margin_bottom", 6)
	config_scroll.add_child(cfg_margin)

	var cfg_box: VBoxContainer = VBoxContainer.new()
	cfg_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cfg_box.add_theme_constant_override("separation", 14)
	cfg_margin.add_child(cfg_box)

	# Compact live Board Preview strip at top of scroll.
	var prev_hero: _ZenHeroCard = _ZenHeroCard.new()
	prev_hero.name = "BoardPreviewCard"
	prev_hero.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cfg_box.add_child(prev_hero)
	_preview_card = prev_hero

	var prev_row: HBoxContainer = HBoxContainer.new()
	prev_row.alignment = BoxContainer.ALIGNMENT_CENTER
	prev_row.add_theme_constant_override("separation", UiTokens.SP_MD)
	prev_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_preview_card.add_child(prev_row)

	_board_preview = _BoardPreview.new()
	_board_preview.name = "BoardPreview"
	_board_preview.custom_minimum_size = Vector2(72.0, 72.0)
	_board_preview.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	prev_row.add_child(_board_preview)

	var prev_info: VBoxContainer = VBoxContainer.new()
	prev_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	prev_info.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	prev_info.add_theme_constant_override("separation", 4)
	prev_info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	prev_row.add_child(prev_info)

	_preview_title_label = _new_label("PreviewTitle", HORIZONTAL_ALIGNMENT_LEFT)
	prev_info.add_child(_preview_title_label)

	_preview_paws = _TierPaws.new()
	_preview_paws.name = "PreviewPaws"
	_preview_paws.custom_minimum_size = Vector2(130.0, 22.0)
	_preview_paws.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	prev_info.add_child(_preview_paws)

	_preview_meta_label = _new_label("PreviewMeta", HORIZONTAL_ALIGNMENT_LEFT)
	_preview_meta_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	prev_info.add_child(_preview_meta_label)

	# 1) Size presets (4x2 grid).
	var size_sec: VBoxContainer = _make_section(cfg_box, "ZEN_SIZE_TITLE", &"zen", "positive")
	var size_grid: GridContainer = GridContainer.new()
	size_grid.columns = 4
	size_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_grid.add_theme_constant_override("h_separation", UiTokens.SP_SM)
	size_grid.add_theme_constant_override("v_separation", UiTokens.SP_SM)
	size_sec.add_child(size_grid)
	size_buttons.clear()
	for sz: Vector2i in ZenModeScript.SIZE_PRESETS:
		var sb: Button = Button.new()
		sb.name = "Size_%dx%d" % [sz.x, sz.y]
		sb.text = "%d×%d" % [sz.x, sz.y]
		sb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sb.custom_minimum_size = Vector2(0.0, float(UiTokens.CHIP_H))
		sb.pressed.connect(_on_size_pressed.bind(sz))
		size_grid.add_child(sb)
		size_buttons.append(sb)

	# 2) Difficulty Tier T1..T9 stepper.
	var tier_sec: VBoxContainer = _make_section(cfg_box, "ZEN_TIER_TITLE", &"paw", "accent")
	var tier_row: HBoxContainer = HBoxContainer.new()
	tier_row.alignment = BoxContainer.ALIGNMENT_CENTER
	tier_row.add_theme_constant_override("separation", UiTokens.SP_MD)
	tier_sec.add_child(tier_row)

	tier_minus_button = Button.new()
	tier_minus_button.name = "TierMinus"
	tier_minus_button.text = "−"
	tier_minus_button.custom_minimum_size = Vector2(88.0, 68.0)
	tier_minus_button.pressed.connect(_on_tier_step.bind(-1))
	tier_row.add_child(tier_minus_button)

	tier_label = _new_label("TierLabel", HORIZONTAL_ALIGNMENT_CENTER)
	tier_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tier_row.add_child(tier_label)

	tier_plus_button = Button.new()
	tier_plus_button.name = "TierPlus"
	tier_plus_button.text = "+"
	tier_plus_button.custom_minimum_size = Vector2(88.0, 68.0)
	tier_plus_button.pressed.connect(_on_tier_step.bind(1))
	tier_row.add_child(tier_plus_button)

	# 3) Special Cat Kinds (up to 3) with X / 3 pill on header.
	var kind_sec: VBoxContainer = _make_section(cfg_box, "ZEN_KINDS_TITLE", &"sparkle", "info", true)
	var kind_grid: GridContainer = GridContainer.new()
	kind_grid.columns = 2
	kind_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	kind_grid.add_theme_constant_override("h_separation", UiTokens.SP_SM)
	kind_grid.add_theme_constant_override("v_separation", UiTokens.SP_SM)
	kind_sec.add_child(kind_grid)
	kind_buttons.clear()
	_kind_icons.clear()
	for k: String in ZenModeScript.ALLOWED_KINDS:
		var kb: Button = Button.new()
		kb.name = "Kind_" + k
		kb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		kb.custom_minimum_size = Vector2(0.0, float(UiTokens.CHIP_H))
		kb.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		kb.pressed.connect(_on_kind_pressed.bind(k))
		kind_grid.add_child(kb)
		kind_buttons[k] = kb

		var emblem: UiIconView = UiIconView.new()
		emblem.name = "KindEmblem_" + k
		emblem.icon_id = _kind_icon_id(k)
		emblem.primary_key = "info"
		emblem.secondary_key = "surface"
		emblem.ink_key = "text"
		emblem.custom_minimum_size = Vector2(22.0, 22.0)
		emblem.anchor_left = 0.0
		emblem.anchor_right = 0.0
		emblem.anchor_top = 0.5
		emblem.anchor_bottom = 0.5
		emblem.offset_left = 12.0
		emblem.offset_right = 34.0
		emblem.offset_top = -11.0
		emblem.offset_bottom = 11.0
		kb.add_child(emblem)
		_kind_icons[k] = emblem

	# 4) Board Shape (Rectangle + ShapeLibrary) with drawn silhouettes.
	var shape_sec: VBoxContainer = _make_section(cfg_box, "ZEN_SHAPE_TITLE", &"star", "pajama")
	var shape_grid: GridContainer = GridContainer.new()
	shape_grid.columns = 3
	shape_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	shape_grid.add_theme_constant_override("h_separation", UiTokens.SP_SM)
	shape_grid.add_theme_constant_override("v_separation", UiTokens.SP_SM)
	shape_sec.add_child(shape_grid)
	shape_buttons.clear()
	_shape_glyphs.clear()
	var shapes: Array[String] = [""]
	for sn: String in ShapeLibrary.NAMES:
		shapes.append(sn)
	for sn: String in shapes:
		var shb: Button = Button.new()
		shb.name = "Shape_" + ("rect" if sn.is_empty() else sn)
		shb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		shb.custom_minimum_size = Vector2(0.0, float(UiTokens.CHIP_H))
		shb.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		shb.pressed.connect(_on_shape_pressed.bind(sn))
		shape_grid.add_child(shb)
		shape_buttons[sn] = shb

		var glyph: _ShapeGlyph = _ShapeGlyph.new()
		glyph.name = "ShapeGlyph_" + ("rect" if sn.is_empty() else sn)
		glyph.set_shape(sn, _shape_masks.get(sn, PackedStringArray()) as PackedStringArray)
		glyph.anchor_left = 0.0
		glyph.anchor_right = 0.0
		glyph.anchor_top = 0.5
		glyph.anchor_bottom = 0.5
		glyph.offset_left = 8.0
		glyph.offset_right = 34.0
		glyph.offset_top = -13.0
		glyph.offset_bottom = 13.0
		shb.add_child(glyph)
		_shape_glyphs[sn] = glyph

	play_button = Button.new()
	play_button.name = "PlayZenButton"
	play_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	play_button.custom_minimum_size = Vector2(0.0, float(UiTokens.BTN_PRIMARY_H))
	play_button.pressed.connect(_on_play_pressed)
	content.add_child(play_button)

	if config_scroll is TouchScrollScript:
		(config_scroll as TouchScrollScript).fix_child_filters()


func _make_section(
	parent: VBoxContainer,
	title_key: String,
	icon_id: StringName,
	icon_color_key: String,
	with_kinds_pill: bool = false
) -> VBoxContainer:
	var card: PanelContainer = PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(card)
	_section_cards.append(card)

	var vb: VBoxContainer = VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	card.add_child(vb)

	var hdr: HBoxContainer = HBoxContainer.new()
	hdr.alignment = BoxContainer.ALIGNMENT_CENTER
	hdr.add_theme_constant_override("separation", 10)
	hdr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(hdr)

	var ic: UiIconView = UiIconView.new()
	ic.name = "SecIcon_" + title_key
	ic.icon_id = icon_id
	ic.primary_key = icon_color_key
	ic.secondary_key = "surface"
	ic.ink_key = "text"
	ic.custom_minimum_size = Vector2(26.0, 26.0)
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hdr.add_child(ic)
	_section_icons.append(ic)

	var lbl: Label = _new_label(title_key, HORIZONTAL_ALIGNMENT_LEFT)
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.set_meta("tr_key", title_key)
	hdr.add_child(lbl)
	_section_titles.append(lbl)

	if with_kinds_pill:
		_kinds_count_pill = PanelContainer.new()
		_kinds_count_pill.name = "KindsCountPill"
		_kinds_count_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_kinds_count_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hdr.add_child(_kinds_count_pill)

		_kinds_count_label = _new_label("KindsCountLabel", HORIZONTAL_ALIGNMENT_CENTER)
		_kinds_count_pill.add_child(_kinds_count_label)

	return vb


func _refresh_controls() -> void:
	for lbl: Label in _section_titles:
		lbl.text = tr(str(lbl.get_meta("tr_key")))
	_refresh_tier_controls()
	_refresh_kinds_pill()
	for k: String in ZenModeScript.ALLOWED_KINDS:
		var kb: Button = kind_buttons[k] as Button
		kb.text = tr("INTRO_%s_TITLE" % k.to_upper())
		AppSettings.set_accessible_label(kb, kb.text)
	for sn_v: Variant in shape_buttons.keys():
		var sn: String = str(sn_v)
		var shb: Button = shape_buttons[sn] as Button
		shb.text = tr("ZEN_SHAPE_RECT") if sn.is_empty() else tr("ZEN_SHAPE_%s" % sn.to_upper())
		AppSettings.set_accessible_label(shb, shb.text)
	play_button.text = tr("ZEN_PLAY")
	_refresh_preview()


func _refresh_tier_controls() -> void:
	var tier: int = int(config["tier"])
	tier_label.text = "T%d  ·  %s" % [tier, tr("TIER_%d" % tier)]
	tier_minus_button.disabled = (tier <= ZenModeScript.MIN_TIER)
	tier_plus_button.disabled = (tier >= ZenModeScript.MAX_TIER)


func _refresh_kinds_pill() -> void:
	if _kinds_count_label == null:
		return
	var active_kinds: Array = config.get("kinds", []) as Array
	_kinds_count_label.text = "%d / %d" % [active_kinds.size(), ZenModeScript.MAX_KINDS]


func _refresh_preview() -> void:
	var w: int = int(config.get("width", 6))
	var h: int = int(config.get("height", 6))
	var tier: int = int(config.get("tier", 1))
	var shape_name: String = str(config.get("shape", ""))
	var active_kinds: Array = config.get("kinds", []) as Array

	if _preview_title_label != null:
		_preview_title_label.text = "%d × %d  ·  T%d %s" % [w, h, tier, tr("TIER_%d" % tier)]
	if _preview_paws != null:
		_preview_paws.filled = clampi(int(ceilf(float(tier) * 0.55)), 1, 5)
	if _preview_meta_label != null:
		var shape_txt: String = tr("ZEN_SHAPE_RECT") if shape_name.is_empty() else tr("ZEN_SHAPE_%s" % shape_name.to_upper())
		var parts: PackedStringArray = PackedStringArray([shape_txt])
		for k_v: Variant in active_kinds:
			parts.append(tr("INTRO_%s_TITLE" % str(k_v).to_upper()))
		_preview_meta_label.text = " · ".join(parts)
	if _board_preview != null:
		_board_preview.rows = _shape_masks.get(shape_name, _shape_masks[""]) as PackedStringArray
		_board_preview.kind_count = active_kinds.size()
		_board_preview.queue_redraw()


func _apply_palette() -> void:
	var is_night: bool = UiTokens.is_night()
	var border_col: Color = UiTokens.color("border")
	var highlight_col: Color = UiTokens.color("highlight")
	var pos_col: Color = UiTokens.color("positive")
	var text_col: Color = UiTokens.color("text")

	UiTheme.apply_screen_backdrop(_background)
	UiTheme.apply_scroll(config_scroll)
	UiTheme.apply_label(title_label, UiTokens.TYPE_TITLE, &"display", "text")
	UiTheme.apply_label(sub_label, UiTokens.TYPE_CAPTION, &"body", "text_muted")
	UiTheme.apply_label(solved_label, UiTokens.TYPE_CAPTION, &"bold", "text")
	UiTheme.apply_label(locked_label, UiTokens.TYPE_H2, &"bold", "text")
	UiTheme.apply_label(tier_label, UiTokens.TYPE_H2, &"bold", "text")
	UiTheme.apply_button(back_button, UiTheme.Variant.SECONDARY, UiTokens.TYPE_H2)

	UiTheme.apply_card(solved_pill, &"pill")
	if _solved_icon != null:
		_solved_icon.queue_redraw()
	if _header_cat != null:
		_header_cat.is_night = is_night
		_header_cat.glow_color = UiTokens.color("lamp") if is_night else pos_col
		_header_cat.fallback_primary = pos_col
		_header_cat.fallback_secondary = UiTokens.color("surface")
		_header_cat.fallback_ink = text_col
		_header_cat.refresh_float()
		_header_cat.queue_redraw()

	UiTheme.apply_card(locked_card, &"hero")
	var lock_hero: _ZenHeroCard = locked_card as _ZenHeroCard
	if lock_hero != null:
		lock_hero.tint_color = Color(pos_col.r, pos_col.g, pos_col.b, 0.10)
		lock_hero.rim_color = highlight_col
		lock_hero.stitch_color = Color(border_col.r, border_col.g, border_col.b, 0.72)
		lock_hero.queue_redraw()
	if _lock_icon != null:
		_lock_icon.queue_redraw()

	UiTheme.apply_card(_preview_card, &"hero")
	var prev_hero: _ZenHeroCard = _preview_card as _ZenHeroCard
	if prev_hero != null:
		prev_hero.tint_color = Color(pos_col.r, pos_col.g, pos_col.b, 0.12 if is_night else 0.10)
		prev_hero.rim_color = highlight_col
		prev_hero.stitch_color = Color(border_col.r, border_col.g, border_col.b, 0.68)
		prev_hero.queue_redraw()

	UiTheme.apply_label(_preview_title_label, UiTokens.TYPE_BODY, &"bold", "text")
	UiTheme.apply_label(_preview_meta_label, UiTokens.TYPE_MICRO, &"body", "text_muted")
	if _preview_paws != null:
		_preview_paws.fill_color = _blanket_color(0).darkened(0.0 if is_night else 0.06)
		_preview_paws.empty_color = Color(text_col.r, text_col.g, text_col.b, 0.14)
		_preview_paws.ink_color = Color(text_col.r, text_col.g, text_col.b, 0.4)
		_preview_paws.queue_redraw()
	if _board_preview != null:
		_board_preview.bg_color = UiTokens.color("surface_alt")
		_board_preview.fill_color = _blanket_color(1)
		_board_preview.ink_color = text_col
		var pips: Array[Color] = [_blanket_color(0), _blanket_color(3), _blanket_color(2)]
		_board_preview.pip_colors = pips
		_board_preview.queue_redraw()

	for c: PanelContainer in _section_cards:
		UiTheme.apply_card(c, &"card")
	for lbl: Label in _section_titles:
		UiTheme.apply_label(lbl, UiTokens.TYPE_H2, &"bold", "text")
	for ic: UiIconView in _section_icons:
		ic.queue_redraw()
	if _kinds_count_pill != null:
		UiTheme.apply_card(_kinds_count_pill, &"pill")
	if _kinds_count_label != null:
		UiTheme.apply_label(_kinds_count_label, UiTokens.TYPE_MICRO, &"bold", "text")

	_apply_size_styles()
	UiTheme.apply_button(tier_minus_button, UiTheme.Variant.CHIP_IDLE, UiTokens.TYPE_H1)
	UiTheme.apply_button(tier_plus_button, UiTheme.Variant.CHIP_IDLE, UiTokens.TYPE_H1)
	_apply_kind_styles()
	_apply_shape_styles()
	UiTheme.apply_button(play_button, UiTheme.Variant.PRIMARY, UiTokens.TYPE_H1)


func _apply_size_styles() -> void:
	var cur_w: int = int(config.get("width", 6))
	var cur_h: int = int(config.get("height", 6))
	for i: int in range(ZenModeScript.SIZE_PRESETS.size()):
		var sz: Vector2i = ZenModeScript.SIZE_PRESETS[i]
		var active: bool = (sz.x == cur_w and sz.y == cur_h)
		UiTheme.apply_button(
			size_buttons[i],
			UiTheme.Variant.CHIP_ACTIVE if active else UiTheme.Variant.CHIP_IDLE,
			UiTokens.TYPE_CAPTION
		)


func _apply_kind_styles() -> void:
	var active_kinds: Array = config.get("kinds", []) as Array
	for k: String in ZenModeScript.ALLOWED_KINDS:
		var active: bool = active_kinds.has(k)
		var kb: Button = kind_buttons[k] as Button
		UiTheme.apply_button(
			kb,
			UiTheme.Variant.CHIP_ACTIVE if active else UiTheme.Variant.CHIP_IDLE,
			UiTokens.TYPE_CAPTION
		)
		var ic: UiIconView = _kind_icons.get(k, null) as UiIconView
		if ic != null:
			ic.primary_key = "on_positive" if active else "info"
			ic.ink_key = "on_positive" if active else "text"
			ic.queue_redraw()


func _apply_shape_styles() -> void:
	var is_night: bool = UiTokens.is_night()
	var cur_shape: String = str(config.get("shape", ""))
	var text_col: Color = UiTokens.color("text")
	var on_pos: Color = UiTokens.color("on_positive")
	var pajama_col: Color = UiTokens.color("pajama")
	for sn_v: Variant in shape_buttons.keys():
		var sn: String = str(sn_v)
		var active: bool = (sn == cur_shape)
		var shb: Button = shape_buttons[sn] as Button
		UiTheme.apply_button(
			shb,
			UiTheme.Variant.CHIP_ACTIVE if active else UiTheme.Variant.CHIP_IDLE,
			UiTokens.TYPE_MICRO
		)
		var glyph: _ShapeGlyph = _shape_glyphs.get(sn, null) as _ShapeGlyph
		if glyph != null:
			glyph.is_night = is_night
			glyph.is_active = active
			glyph.badge_color = Color(1.0, 0.94, 0.80, 0.96) if active else Color(0.95, 0.90, 0.82, 0.88)
			glyph.fill_color = on_pos if active else pajama_col
			glyph.ink_color = on_pos if active else text_col
			glyph.queue_redraw()


func _kind_icon_id(kind_name: String) -> StringName:
	match kind_name:
		"mystery":
			return &"bulb"
		"box":
			return &"album"
		"long":
			return &"minus"
		"twin":
			return &"heart"
		"kitten":
			return &"paw"
		"grumpy":
			return &"lock"
		"social":
			return &"sparkle"
		"window":
			return &"eye"
		"sleepy":
			return &"moon_star"
		"mirror":
			return &"star"
		_:
			return &"paw"


func _stagger_cards(cards: Array[Control]) -> void:
	for tw: Tween in _stagger_tweens:
		if tw != null and tw.is_valid():
			tw.kill()
	_stagger_tweens.clear()
	if not UiTokens.motion_enabled() or not is_inside_tree():
		for c: Control in cards:
			if c != null:
				c.modulate.a = 1.0
				c.scale = Vector2.ONE
		return
	for i: int in range(cards.size()):
		var c: Control = cards[i]
		if c == null or not c.visible:
			continue
		c.modulate.a = 0.0
		c.pivot_offset = c.size * 0.5
		c.scale = Vector2(0.97, 0.97)
		var tw: Tween = create_tween()
		tw.set_parallel(true)
		var delay: float = float(i) * UiTokens.DUR_CARD_STAGGER
		tw.tween_property(c, "modulate:a", 1.0, 0.22).set_delay(delay).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		tw.tween_property(c, "scale", Vector2.ONE, 0.22).set_delay(delay).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_stagger_tweens.append(tw)


func _kill_animations() -> void:
	for tw: Tween in _stagger_tweens:
		if tw != null and tw.is_valid():
			tw.kill()
	_stagger_tweens.clear()
	if _header_cat != null:
		_header_cat.stop_float()


func _on_back_pressed() -> void:
	_play_sfx(&"ui_tap")
	_go_back()


func _go_back() -> void:
	var router: Node = _get_autoload("Router")
	if router != null and router.has_method("go_to"):
		router.call("go_to", "main_menu")


func _on_size_pressed(sz: Vector2i) -> void:
	_play_sfx(&"ui_tap")
	select_size(sz)


func _on_tier_step(delta: int) -> void:
	_play_sfx(&"ui_tap")
	step_tier(delta)


func _on_kind_pressed(k: String) -> void:
	_play_sfx(&"ui_tap")
	toggle_kind(k)


func _on_shape_pressed(sn: String) -> void:
	_play_sfx(&"ui_tap")
	select_shape(sn)


func _on_play_pressed() -> void:
	_play_sfx(&"ui_tap")
	var saved: Dictionary = ZenModeScript.save_config(config)
	var gs: Node = _get_autoload("GameState")
	if gs != null:
		gs.set("daily_date", "")
		gs.set("routine_active", false)
		gs.set("pajama_stage", -1)
		gs.set("zen_config", saved)
	var router: Node = _get_autoload("Router")
	if router != null and router.has_method("go_to"):
		router.call("go_to", "game")


func _connect_signals() -> void:
	var pal: Node = _get_autoload("Palette")
	if pal != null and pal.has_signal("theme_changed") and not pal.is_connected("theme_changed", _on_theme_changed):
		pal.connect("theme_changed", _on_theme_changed)


func _disconnect_signals() -> void:
	var pal: Node = _get_autoload("Palette")
	if pal != null and pal.has_signal("theme_changed") and pal.is_connected("theme_changed", _on_theme_changed):
		pal.disconnect("theme_changed", _on_theme_changed)


func _on_theme_changed(_n: bool) -> void:
	_apply_palette()
	AppSettings.apply_accessibility_to_tree(self)


func _new_label(n: String, align: HorizontalAlignment) -> Label:
	var l: Label = Label.new()
	l.name = n
	l.horizontal_alignment = align
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _get_autoload(n: String) -> Node:
	return get_node_or_null("/root/" + n) if is_inside_tree() else null


func _blanket_color(idx: int) -> Color:
	var p: Node = _get_autoload("Palette")
	if p != null and p.has_method("blanket_color"):
		return p.call("blanket_color", idx) as Color
	return PaletteScript.BLANKETS[posmod(idx, PaletteScript.BLANKETS.size())]


func _current_level() -> int:
	var gs: Node = _get_autoload("GameState")
	return int(gs.get("current_level")) if gs != null else 1


func _play_sfx(id: StringName) -> void:
	var a: Node = _get_autoload("Audio")
	if a != null and a.has_method("play_sfx"):
		a.call("play_sfx", id)


## Hero PanelContainer with gentle wash, bevel rim and stitched border.
class _ZenHeroCard extends PanelContainer:
	var tint_color: Color = Color(0.48, 0.77, 0.50, 0.10)
	var rim_color: Color = Color(1.0, 1.0, 1.0, 0.5)
	var stitch_color: Color = Color("#E2CCB0")

	func _draw() -> void:
		if size.x <= 8.0 or size.y <= 8.0:
			return
		var inset_b: float = 3.0 if UiTokens.high_contrast() else 2.0
		var inner: Rect2 = Rect2(Vector2(inset_b, inset_b), Vector2(size.x - inset_b * 2.0, size.y - inset_b * 2.0 - 2.0))
		var r: float = maxf(4.0, float(UiTokens.R_XL) - inset_b)
		UiDraw.draw_rounded_rect(self, inner, r, tint_color)
		UiDraw.draw_inner_rim(self, inner, r, rim_color)
		UiDraw.draw_stitched_border(self, Rect2(Vector2.ZERO, size), float(UiTokens.R_XL), stitch_color, 8.0, 9.0, 6.0, 2.0)


## Compact live board silhouette + active kind pips preview.
class _BoardPreview extends Control:
	var rows: PackedStringArray = PackedStringArray()
	var kind_count: int = 0
	var bg_color: Color = Color("#F6E9D7")
	var fill_color: Color = Color("#A8E6CF")
	var ink_color: Color = Color("#4A3B32")
	var pip_colors: Array[Color] = [Color("#FFB49A"), Color("#A0D2EB"), Color("#CDB4F6")]

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var rect: Rect2 = Rect2(Vector2.ZERO, size)
		if rect.size.x <= 8.0 or rect.size.y <= 8.0:
			return
		UiDraw.draw_rounded_rect(self, rect, float(UiTokens.R_SM), bg_color)
		var sil_rect: Rect2 = rect.grow(-8.0)
		if not rows.is_empty():
			UiIcons.draw_shape_silhouette(self, rows, sil_rect, fill_color, Color(ink_color.r, ink_color.g, ink_color.b, 0.55))
		for i: int in range(mini(kind_count, pip_colors.size())):
			var px: float = rect.size.x - 10.0 - float(i) * 12.0
			var py: float = rect.size.y - 10.0
			draw_circle(Vector2(px, py), 5.0, bg_color)
			draw_circle(Vector2(px, py), 3.6, pip_colors[i])


## Mini difficulty paw indicator for the live Zen preview strip.
class _TierPaws extends Control:
	var filled: int = 1:
		set(value):
			filled = clampi(value, 0, 5)
			queue_redraw()
	var fill_color: Color = Color("#FFB49A")
	var empty_color: Color = Color(0.3, 0.2, 0.2, 0.14)
	var ink_color: Color = Color(0.3, 0.2, 0.2, 0.4)

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var count: int = 5
		var s: float = minf(size.y, size.x / float(count))
		var gap: float = 4.0
		for i: int in count:
			var r: Rect2 = Rect2(Vector2(float(i) * (s + gap), (size.y - s) * 0.5), Vector2(s, s))
			if i < filled:
				UiIcons.draw(self, &"paw", r, fill_color, fill_color.lightened(0.2), ink_color)
			else:
				UiIcons.draw(self, &"paw", r, empty_color, empty_color, Color(ink_color.r, ink_color.g, ink_color.b, 0.12))


## Gently floating meditating lotus cat header via ArtAssets.zen_header() with vector lotus fallback.
class _ZenHeaderCat extends Control:
	var is_night: bool = false
	var glow_color: Color = Color("#7BC47F")
	var fallback_primary: Color = Color("#7BC47F")
	var fallback_secondary: Color = Color("#FFFBF5")
	var fallback_ink: Color = Color("#4A3B32")

	var _tex: Texture2D = null
	var _float_t: float = 0.5:
		set(value):
			_float_t = value
			queue_redraw()
	var _float_tween: Tween = null

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		var raw: Texture2D = ArtAssets.zen_header()
		_tex = ArtAssets.sized_texture(raw, 240) if raw != null else null

	func _exit_tree() -> void:
		stop_float()

	func stop_float() -> void:
		if _float_tween != null and _float_tween.is_valid():
			_float_tween.kill()
		_float_tween = null
		_float_t = 0.5

	func refresh_float() -> void:
		if not UiTokens.motion_enabled() or not is_inside_tree():
			stop_float()
			return
		if _float_tween != null and _float_tween.is_valid():
			return
		_float_t = 0.0
		_float_tween = create_tween().set_loops()
		_float_tween.tween_property(self, "_float_t", 1.0, 2.6).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		_float_tween.tween_property(self, "_float_t", 0.0, 2.6).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

	func _draw() -> void:
		if size.x <= 8.0 or size.y <= 8.0:
			return
		var center: Vector2 = size * 0.5
		var bob_y: float = lerpf(-4.5, 4.5, _float_t)
		var breath: float = lerpf(1.0, 1.022, 1.0 - _float_t)
		var halo_r: float = minf(size.x, size.y) * 0.46
		var halo_a: float = 0.20 if is_night else 0.11
		draw_circle(center + Vector2(0.0, bob_y * 0.35), halo_r, Color(glow_color.r, glow_color.g, glow_color.b, halo_a))

		var pivot: Vector2 = Vector2(center.x, size.y * 0.62 + bob_y)
		draw_set_transform(pivot, 0.0, Vector2(breath, breath))
		var art_rect: Rect2 = Rect2(Vector2(-size.x * 0.5 + 4.0, -size.y * 0.62 + 6.0), Vector2(size.x - 8.0, size.y - 12.0))
		if _tex != null:
			var tint: Color = Color(0.95, 0.94, 1.0, 1.0) if is_night else Color.WHITE
			ArtAssets.draw_contain(self, _tex, art_rect, tint)
		else:
			UiIcons.draw_vector(self, &"zen", art_rect, fallback_primary, fallback_secondary, fallback_ink)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## Shape badge rendered inside each shape chip via ArtAssets.zen_shape() with silhouette fallback.
class _ShapeGlyph extends Control:
	var shape_name: String = ""
	var rows: PackedStringArray = PackedStringArray()
	var is_night: bool = false
	var is_active: bool = false
	var badge_color: Color = Color(0.95, 0.90, 0.82, 0.88)
	var fill_color: Color = Color("#B69AE6")
	var ink_color: Color = Color("#4A3B32")
	var _tex: Texture2D = null

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func set_shape(sn: String, mask_rows: PackedStringArray) -> void:
		shape_name = sn
		rows = mask_rows
		var raw: Texture2D = ArtAssets.zen_shape(sn)
		_tex = ArtAssets.sized_texture(raw, 64) if raw != null else null
		queue_redraw()

	func _draw() -> void:
		if size.x <= 4.0 or size.y <= 4.0:
			return
		var rect: Rect2 = Rect2(Vector2.ZERO, size)
		if _tex != null:
			if is_night:
				# zen/shape_*.png are dark espresso silhouettes; give them a cozy warm sticker badge at night.
				UiDraw.draw_rounded_rect(self, rect, 7.0, badge_color)
				ArtAssets.draw_contain(self, _tex, rect.grow(-2.5), Color.WHITE)
			else:
				ArtAssets.draw_contain(self, _tex, rect, Color.WHITE)
			return
		if rows.is_empty():
			return
		UiIcons.draw_shape_silhouette(self, rows, rect, fill_color, Color(ink_color.r, ink_color.g, ink_color.b, 0.6))
