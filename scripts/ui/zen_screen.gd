class_name ZenScreen
extends Control

## Day 22 (design 11.3): Zen Mode setup screen — unlocks after Level 30 (current_level >= 31).
## Pick board size (5x5..12x16), difficulty (T1..T9), special cat kinds (up to 3), and board
## shape (rectangle or ShapeLibrary). Endless calm puzzles with no timer and no pressure.

const SafeAreaContainerScript = preload("res://scripts/ui/safe_area_container.gd")
const TouchScrollScript = preload("res://scripts/ui/touch_scroll.gd")
const ZenModeScript = preload("res://scripts/core/zen_mode.gd")
const PaletteScript = preload("res://scripts/autoload/palette.gd")
const ArtAssetsScript = preload("res://scripts/core/art_assets.gd")
const THEME_PATH: String = "res://ui/theme/main_theme.tres"

const CORNER_DETAIL: int = 12
const MIN_BUTTON_HEIGHT: float = 92.0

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
var _section_cards: Array[PanelContainer] = []
var _section_titles: Array[Label] = []


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if theme == null and ResourceLoader.exists(THEME_PATH):
		theme = load(THEME_PATH) as Theme
	config = ZenModeScript.saved_config()
	_build_ui()
	_connect_signals()
	refresh()


func _exit_tree() -> void:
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


func select_size(sz: Vector2i) -> void:
	config["width"] = sz.x
	config["height"] = sz.y
	config = ZenModeScript.sanitize_config(config)
	_refresh_controls()
	_apply_palette()


func step_tier(delta: int) -> void:
	config["tier"] = clampi(int(config["tier"]) + delta, ZenModeScript.MIN_TIER, ZenModeScript.MAX_TIER)
	_refresh_controls()
	_apply_palette()


func toggle_kind(kind_name: String) -> void:
	var list: Array = (config["kinds"] as Array).duplicate()
	if list.has(kind_name):
		list.erase(kind_name)
	elif list.size() < ZenModeScript.MAX_KINDS:
		list.append(kind_name)
	config["kinds"] = list
	config = ZenModeScript.sanitize_config(config)
	_refresh_controls()
	_apply_palette()


func select_shape(shape_name: String) -> void:
	config["shape"] = shape_name
	config = ZenModeScript.sanitize_config(config)
	_refresh_controls()
	_apply_palette()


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

	var top_bar: HBoxContainer = HBoxContainer.new()
	top_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_child(top_bar)

	back_button = Button.new()
	back_button.name = "BackButton"
	back_button.custom_minimum_size = Vector2(150.0, MIN_BUTTON_HEIGHT)
	back_button.add_theme_font_size_override("font_size", 26)
	ArtAssetsScript.apply_button_icon(back_button, ArtAssetsScript.icon("back"), 26, 8)
	back_button.pressed.connect(_on_back_pressed)
	top_bar.add_child(back_button)

	var spacer: Control = Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_bar.add_child(spacer)

	solved_pill = PanelContainer.new()
	solved_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	solved_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_bar.add_child(solved_pill)

	solved_label = _make_label("SolvedLabel", 24, HORIZONTAL_ALIGNMENT_CENTER)
	solved_pill.add_child(solved_label)

	var header_row: HBoxContainer = HBoxContainer.new()
	header_row.alignment = BoxContainer.ALIGNMENT_CENTER
	header_row.add_theme_constant_override("separation", 14)
	content.add_child(header_row)

	var zen_cat: TextureRect = ArtAssetsScript.make_icon_rect(ArtAssetsScript.zen_header(), Vector2(88.0, 88.0))
	zen_cat.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header_row.add_child(zen_cat)

	var hdr_col: VBoxContainer = VBoxContainer.new()
	hdr_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr_col.add_theme_constant_override("separation", 4)
	header_row.add_child(hdr_col)

	title_label = _make_label("TitleLabel", 38, HORIZONTAL_ALIGNMENT_LEFT)
	hdr_col.add_child(title_label)

	sub_label = _make_label("SubLabel", 21, HORIZONTAL_ALIGNMENT_LEFT)
	sub_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hdr_col.add_child(sub_label)

	locked_card = PanelContainer.new()
	locked_card.name = "LockedCard"
	locked_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	locked_card.visible = false
	content.add_child(locked_card)

	locked_label = _make_label("LockedLabel", 26, HORIZONTAL_ALIGNMENT_CENTER)
	locked_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	locked_card.add_child(locked_label)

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

	# 1) Size presets (4x2 grid).
	var size_sec: VBoxContainer = _make_section(cfg_box, "ZEN_SIZE_TITLE")
	var size_grid: GridContainer = GridContainer.new()
	size_grid.columns = 4
	size_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_grid.add_theme_constant_override("h_separation", 8)
	size_grid.add_theme_constant_override("v_separation", 8)
	size_sec.add_child(size_grid)
	size_buttons.clear()
	for sz: Vector2i in ZenModeScript.SIZE_PRESETS:
		var sb: Button = Button.new()
		sb.name = "Size_%dx%d" % [sz.x, sz.y]
		sb.text = "%d×%d" % [sz.x, sz.y]
		sb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sb.custom_minimum_size = Vector2(0.0, 56.0)
		sb.add_theme_font_size_override("font_size", 21)
		sb.pressed.connect(_on_size_pressed.bind(sz))
		size_grid.add_child(sb)
		size_buttons.append(sb)

	# 2) Difficulty Tier T1..T9 stepper.
	var tier_sec: VBoxContainer = _make_section(cfg_box, "ZEN_TIER_TITLE")
	var tier_row: HBoxContainer = HBoxContainer.new()
	tier_row.alignment = BoxContainer.ALIGNMENT_CENTER
	tier_row.add_theme_constant_override("separation", 16)
	tier_sec.add_child(tier_row)

	tier_minus_button = Button.new()
	tier_minus_button.name = "TierMinus"
	tier_minus_button.text = "−"
	tier_minus_button.custom_minimum_size = Vector2(88.0, 68.0)
	tier_minus_button.add_theme_font_size_override("font_size", 32)
	tier_minus_button.pressed.connect(_on_tier_step.bind(-1))
	tier_row.add_child(tier_minus_button)

	tier_label = _make_label("TierLabel", 26, HORIZONTAL_ALIGNMENT_CENTER)
	tier_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tier_row.add_child(tier_label)

	tier_plus_button = Button.new()
	tier_plus_button.name = "TierPlus"
	tier_plus_button.text = "+"
	tier_plus_button.custom_minimum_size = Vector2(88.0, 68.0)
	tier_plus_button.add_theme_font_size_override("font_size", 32)
	tier_plus_button.pressed.connect(_on_tier_step.bind(1))
	tier_row.add_child(tier_plus_button)

	# 3) Special Cat Kinds (up to 3).
	var kind_sec: VBoxContainer = _make_section(cfg_box, "ZEN_KINDS_TITLE")
	var kind_grid: GridContainer = GridContainer.new()
	kind_grid.columns = 2
	kind_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	kind_grid.add_theme_constant_override("h_separation", 8)
	kind_grid.add_theme_constant_override("v_separation", 8)
	kind_sec.add_child(kind_grid)
	kind_buttons.clear()
	for k: String in ZenModeScript.ALLOWED_KINDS:
		var kb: Button = Button.new()
		kb.name = "Kind_" + k
		kb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		kb.custom_minimum_size = Vector2(0.0, 54.0)
		kb.add_theme_font_size_override("font_size", 20)
		kb.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		kb.pressed.connect(_on_kind_pressed.bind(k))
		kind_grid.add_child(kb)
		kind_buttons[k] = kb

	# 4) Board Shape (Rectangle + ShapeLibrary).
	var shape_sec: VBoxContainer = _make_section(cfg_box, "ZEN_SHAPE_TITLE")
	var shape_grid: GridContainer = GridContainer.new()
	shape_grid.columns = 3
	shape_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	shape_grid.add_theme_constant_override("h_separation", 8)
	shape_grid.add_theme_constant_override("v_separation", 8)
	shape_sec.add_child(shape_grid)
	shape_buttons.clear()
	var shapes: Array[String] = [""]
	for sn: String in ShapeLibrary.NAMES:
		shapes.append(sn)
	for sn: String in shapes:
		var shb: Button = Button.new()
		shb.name = "Shape_" + ("rect" if sn.is_empty() else sn)
		shb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		shb.custom_minimum_size = Vector2(0.0, 62.0)
		shb.add_theme_font_size_override("font_size", 19)
		shb.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		ArtAssetsScript.apply_button_icon(shb, ArtAssetsScript.zen_shape(sn), 28, 6)
		shb.pressed.connect(_on_shape_pressed.bind(sn))
		shape_grid.add_child(shb)
		shape_buttons[sn] = shb

	play_button = Button.new()
	play_button.name = "PlayZenButton"
	play_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	play_button.custom_minimum_size = Vector2(0.0, 108.0)
	play_button.add_theme_font_size_override("font_size", 32)
	play_button.pressed.connect(_on_play_pressed)
	content.add_child(play_button)
	if config_scroll is TouchScrollScript:
		(config_scroll as TouchScrollScript).fix_child_filters()


func _make_section(parent: VBoxContainer, title_key: String) -> VBoxContainer:
	var card: PanelContainer = PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(card)
	_section_cards.append(card)
	var vb: VBoxContainer = VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	card.add_child(vb)
	var lbl: Label = _make_label(title_key, 23, HORIZONTAL_ALIGNMENT_LEFT)
	lbl.set_meta("tr_key", title_key)
	vb.add_child(lbl)
	_section_titles.append(lbl)
	return vb


func _refresh_controls() -> void:
	for lbl: Label in _section_titles:
		lbl.text = tr(str(lbl.get_meta("tr_key")))
	var tier: int = int(config["tier"])
	tier_label.text = "T%d  ·  %s" % [tier, tr("TIER_%d" % tier)]
	tier_minus_button.disabled = (tier <= ZenModeScript.MIN_TIER)
	tier_plus_button.disabled = (tier >= ZenModeScript.MAX_TIER)
	for k: String in ZenModeScript.ALLOWED_KINDS:
		var kb: Button = kind_buttons[k] as Button
		kb.text = tr("INTRO_%s_TITLE" % k.to_upper())
	for sn_v: Variant in shape_buttons.keys():
		var sn: String = str(sn_v)
		var shb: Button = shape_buttons[sn] as Button
		shb.text = tr("ZEN_SHAPE_RECT") if sn.is_empty() else tr("ZEN_SHAPE_%s" % sn.to_upper())
	play_button.text = tr("ZEN_PLAY")


func _apply_palette() -> void:
	var is_night: bool = _is_night_mode()
	var bg_col: Color = _palette_color("bg")
	var text_col: Color = _palette_color("text")
	var grid_col: Color = _palette_color("grid")
	var pos_col: Color = _palette_color("positive")
	var border_col: Color = grid_col.lightened(0.14) if is_night else grid_col.darkened(0.08)
	var shadow_col: Color = Color(0.0, 0.0, 0.0, 0.28) if is_night else Color(text_col.r, text_col.g, text_col.b, 0.14)
	var soft_text: Color = Color(text_col.r, text_col.g, text_col.b, 0.72)
	var on_accent: Color = bg_col if is_night else text_col

	_background.color = bg_col
	title_label.add_theme_color_override("font_color", text_col)
	sub_label.add_theme_color_override("font_color", soft_text)
	solved_label.add_theme_color_override("font_color", text_col)
	locked_label.add_theme_color_override("font_color", text_col)
	tier_label.add_theme_color_override("font_color", text_col)
	_apply_button_palette(back_button, grid_col, border_col, text_col, shadow_col)

	var p_style: StyleBoxFlat = _make_box(grid_col, 24, border_col, 2, shadow_col, 4, Vector2(0.0, 2.0))
	_set_margins(p_style, 18.0, 12.0)
	solved_pill.add_theme_stylebox_override("panel", p_style)

	var card_fill: Color = grid_col.lightened(0.04) if is_night else bg_col.lightened(0.28)
	var l_style: StyleBoxFlat = _make_box(card_fill, 26, border_col, 2, shadow_col, 6, Vector2(0.0, 3.0))
	_set_margins(l_style, 26.0, 28.0)
	locked_card.add_theme_stylebox_override("panel", l_style)

	for c: PanelContainer in _section_cards:
		var cs: StyleBoxFlat = _make_box(card_fill, 24, border_col, 2, shadow_col, 4, Vector2(0.0, 2.0))
		_set_margins(cs, 18.0, 16.0)
		c.add_theme_stylebox_override("panel", cs)
	for lbl: Label in _section_titles:
		lbl.add_theme_color_override("font_color", text_col)

	var cur_w: int = int(config["width"])
	var cur_h: int = int(config["height"])
	for i: int in range(ZenModeScript.SIZE_PRESETS.size()):
		var sz: Vector2i = ZenModeScript.SIZE_PRESETS[i]
		var active: bool = (sz.x == cur_w and sz.y == cur_h)
		_apply_button_palette(size_buttons[i], _palette_blanket_color(1) if active else grid_col,
			border_col, on_accent if active else soft_text, Color(0, 0, 0, 0), 16, 8.0)

	_apply_button_palette(tier_minus_button, grid_col, border_col, text_col, shadow_col, 20, 8.0)
	_apply_button_palette(tier_plus_button, grid_col, border_col, text_col, shadow_col, 20, 8.0)

	var active_kinds: Array = config["kinds"] as Array
	for k: String in ZenModeScript.ALLOWED_KINDS:
		var active: bool = active_kinds.has(k)
		_apply_button_palette(kind_buttons[k] as Button, _palette_blanket_color(3) if active else grid_col,
			border_col, on_accent if active else soft_text, Color(0, 0, 0, 0), 16, 8.0)

	var cur_shape: String = str(config["shape"])
	for sn_v: Variant in shape_buttons.keys():
		var sn: String = str(sn_v)
		var active: bool = (sn == cur_shape)
		_apply_button_palette(shape_buttons[sn] as Button, _palette_blanket_color(2) if active else grid_col,
			border_col, on_accent if active else soft_text, Color(0, 0, 0, 0), 16, 8.0)

	_apply_button_palette(play_button, pos_col, pos_col.darkened(0.12), on_accent, shadow_col)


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


func _make_label(n: String, fs: int, align: HorizontalAlignment) -> Label:
	var l: Label = Label.new()
	l.name = n
	l.horizontal_alignment = align
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_size_override("font_size", fs)
	return l


func _apply_button_palette(btn: Button, fill: Color, border: Color, text_c: Color, shadow: Color, rad: int = 24, my: float = 12.0) -> void:
	var nb: StyleBoxFlat = _make_box(fill, rad, border, 2, shadow, 4 if shadow.a > 0.0 else 0, Vector2(0.0, 2.0))
	_set_margins(nb, 12.0, my)
	var pb: StyleBoxFlat = _make_box(fill.darkened(0.08), rad, border.darkened(0.1), 2, Color(0, 0, 0, 0), 0, Vector2.ZERO)
	_set_margins(pb, 12.0, my)
	var db: StyleBoxFlat = _make_box(Color(fill.r, fill.g, fill.b, 0.45), rad, Color(border.r, border.g, border.b, 0.45), 2, Color(0, 0, 0, 0), 0, Vector2.ZERO)
	_set_margins(db, 12.0, my)
	btn.add_theme_stylebox_override("normal", nb)
	btn.add_theme_stylebox_override("hover", nb)
	btn.add_theme_stylebox_override("pressed", pb)
	btn.add_theme_stylebox_override("disabled", db)
	btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	btn.add_theme_color_override("font_color", text_c)
	btn.add_theme_color_override("font_hover_color", text_c)
	btn.add_theme_color_override("font_pressed_color", text_c)
	btn.add_theme_color_override("font_disabled_color", Color(text_c.r, text_c.g, text_c.b, 0.45))


func _make_box(fill: Color, rad: int, border: Color, bw: int, sh: Color, sh_s: int, sh_o: Vector2) -> StyleBoxFlat:
	var b: StyleBoxFlat = StyleBoxFlat.new()
	b.bg_color = fill
	b.set_corner_radius_all(rad)
	b.corner_detail = CORNER_DETAIL
	b.anti_aliasing = true
	b.set_border_width_all(bw)
	b.border_color = border
	b.shadow_color = sh
	b.shadow_size = sh_s
	b.shadow_offset = sh_o
	return b


func _set_margins(b: StyleBoxFlat, mx: float, my: float) -> void:
	b.content_margin_left = mx
	b.content_margin_right = mx
	b.content_margin_top = my
	b.content_margin_bottom = my


func _get_autoload(n: String) -> Node:
	return get_node_or_null("/root/" + n) if is_inside_tree() else null


func _is_night_mode() -> bool:
	var p: Node = _get_autoload("Palette")
	return bool(p.call("is_night")) if (p != null and p.has_method("is_night")) else false


func _palette_color(k: String) -> Color:
	var p: Node = _get_autoload("Palette")
	if p != null and p.has_method("color"):
		return p.call("color", k) as Color
	return (PaletteScript.NIGHT if _is_night_mode() else PaletteScript.DAY).get(k, Color.WHITE) as Color


func _palette_blanket_color(idx: int) -> Color:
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


func _format_tr(k: String, v: int) -> String:
	var pat: String = tr(k)
	return pat % v if pat.contains("%d") else "%s %d" % [pat, v]
