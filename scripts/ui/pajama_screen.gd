class_name PajamaScreen
extends Control

## Day 22 (design 12.3): weekly Pajama Party screen — 7 themed puzzle recipes, pajama piece
## progress badges, weekly grand reward summary (120 fish + 1 Golden Shard + event pattern),
## and Play / Continue into the selected stage.

const SafeAreaContainerScript = preload("res://scripts/ui/safe_area_container.gd")
const TouchScrollScript = preload("res://scripts/ui/touch_scroll.gd")
const FishIconScript = preload("res://scripts/ui/fish_icon.gd")
const PajamaPartyScript = preload("res://scripts/core/pajama_party.gd")
const PaletteScript = preload("res://scripts/autoload/palette.gd")
const ArtAssetsScript = preload("res://scripts/core/art_assets.gd")
const THEME_PATH: String = "res://ui/theme/main_theme.tres"

const CORNER_DETAIL: int = 12
const MIN_BUTTON_HEIGHT: float = 92.0

var week_override: String = ""

var safe_area_container: SafeAreaContainerScript
var back_button: Button
var fish_counter: PanelContainer
var fish_label: Label
var title_label: Label
var progress_label: Label
var stage_list: VBoxContainer
var stage_buttons: Array[Button] = []
var grand_card: PanelContainer
var grand_title_label: Label
var grand_desc_label: Label
var play_button: Button

var selected_stage: int = 0

var _background: ColorRect
var _fish_badge: FishIconScript
var _stage_refs: Array[Dictionary] = []
var _stage_scroll: TouchScrollScript


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if theme == null and ResourceLoader.exists(THEME_PATH):
		theme = load(THEME_PATH) as Theme
	var nxt: int = PajamaPartyScript.next_stage(week_override)
	selected_stage = nxt if nxt >= 0 else 0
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
	if stage_list == null:
		return
	var w: String = week_override if not week_override.is_empty() else PajamaPartyScript.current_week()
	back_button.text = tr("BACK")
	fish_label.text = LocaleUtil.format_number(_current_fish())
	title_label.text = tr("PAJAMA_TITLE")
	var done_n: int = PajamaPartyScript.completed_count(w)
	progress_label.text = _format_tr2("PAJAMA_PROGRESS", done_n, PajamaPartyScript.STAGE_COUNT)
	_rebuild_stages(w)
	_refresh_grand_and_play(w, done_n)
	_apply_palette()
	AppSettings.apply_accessibility_to_tree(self)


func select_stage(idx: int) -> void:
	selected_stage = clampi(idx, 0, PajamaPartyScript.STAGE_COUNT - 1)
	refresh()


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
	top_bar.add_theme_constant_override("separation", 12)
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

	fish_counter = PanelContainer.new()
	fish_counter.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	fish_counter.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_bar.add_child(fish_counter)

	var frow: HBoxContainer = HBoxContainer.new()
	frow.alignment = BoxContainer.ALIGNMENT_CENTER
	frow.add_theme_constant_override("separation", 10)
	frow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fish_counter.add_child(frow)

	_fish_badge = FishIconScript.new()
	_fish_badge.custom_minimum_size = Vector2(30.0, 22.0)
	_fish_badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	frow.add_child(_fish_badge)

	fish_label = _make_label("FishLabel", 28, HORIZONTAL_ALIGNMENT_CENTER)
	frow.add_child(fish_label)

	title_label = _make_label("TitleLabel", 40, HORIZONTAL_ALIGNMENT_CENTER)
	content.add_child(title_label)

	progress_label = _make_label("ProgressLabel", 24, HORIZONTAL_ALIGNMENT_CENTER)
	content.add_child(progress_label)

	_stage_scroll = TouchScrollScript.new()
	_stage_scroll.name = "PajamaStageScroll"
	_stage_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_stage_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_stage_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	content.add_child(_stage_scroll)

	stage_list = VBoxContainer.new()
	stage_list.name = "StageList"
	stage_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stage_list.add_theme_constant_override("separation", 10)
	_stage_scroll.add_child(stage_list)

	grand_card = PanelContainer.new()
	grand_card.name = "GrandCard"
	grand_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_child(grand_card)

	var grow: HBoxContainer = HBoxContainer.new()
	grow.add_theme_constant_override("separation", 14)
	grow.alignment = BoxContainer.ALIGNMENT_CENTER
	grand_card.add_child(grow)

	var gcat: TextureRect = ArtAssetsScript.make_icon_rect(ArtAssetsScript.pajama_grand(), Vector2(68.0, 68.0))
	gcat.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	grow.add_child(gcat)

	var gbox: VBoxContainer = VBoxContainer.new()
	gbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gbox.add_theme_constant_override("separation", 4)
	grow.add_child(gbox)

	grand_title_label = _make_label("GrandTitle", 24, HORIZONTAL_ALIGNMENT_LEFT)
	gbox.add_child(grand_title_label)

	grand_desc_label = _make_label("GrandDesc", 20, HORIZONTAL_ALIGNMENT_LEFT)
	grand_desc_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	gbox.add_child(grand_desc_label)

	play_button = Button.new()
	play_button.name = "PlayPajamaButton"
	play_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	play_button.custom_minimum_size = Vector2(0.0, 108.0)
	play_button.add_theme_font_size_override("font_size", 32)
	play_button.pressed.connect(_on_play_pressed)
	content.add_child(play_button)


func _rebuild_stages(w: String) -> void:
	for child: Node in stage_list.get_children():
		stage_list.remove_child(child)
		child.queue_free()
	stage_buttons.clear()
	_stage_refs.clear()

	for i: int in range(PajamaPartyScript.STAGE_COUNT):
		var spec: Dictionary = PajamaPartyScript.stage_spec(i)
		var done: bool = PajamaPartyScript.is_stage_completed(i, w)
		var sel: bool = (i == selected_stage)

		var btn: Button = Button.new()
		btn.name = "Stage_%d" % i
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(0.0, 82.0)
		btn.pressed.connect(_on_stage_pressed.bind(i))
		stage_list.add_child(btn)
		stage_buttons.append(btn)

		var row: HBoxContainer = HBoxContainer.new()
		row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		row.offset_left = 18.0
		row.offset_right = -18.0
		row.offset_top = 10.0
		row.offset_bottom = -10.0
		row.add_theme_constant_override("separation", 14)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		btn.add_child(row)

		var badge: _StageBadge = _StageBadge.new()
		badge.custom_minimum_size = Vector2(54.0, 54.0)
		badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		badge.stage_index = i
		badge.number = i + 1
		badge.done = done
		row.add_child(badge)

		var mid: VBoxContainer = VBoxContainer.new()
		mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mid.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mid.add_theme_constant_override("separation", 2)
		mid.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(mid)

		var n_lbl: Label = _make_label("StageName", 24, HORIZONTAL_ALIGNMENT_LEFT)
		n_lbl.text = tr(str(spec["name_key"]))
		mid.add_child(n_lbl)

		var meta_lbl: Label = _make_label("StageMeta", 19, HORIZONTAL_ALIGNMENT_LEFT)
		meta_lbl.text = "%d × %d  ·  %s" % [int(spec["w"]), int(spec["h"]), tr("TIER_%d" % int(spec["tier"]))]
		mid.add_child(meta_lbl)

		var right_lbl: Label = _make_label("StageRight", 21, HORIZONTAL_ALIGNMENT_RIGHT)
		right_lbl.text = tr("PAJAMA_STAGE_DONE") if done else ("+%d" % PajamaPartyScript.STAGE_FISH)
		row.add_child(right_lbl)

		_stage_refs.append({
			"btn": btn,
			"badge": badge,
			"name": n_lbl,
			"meta": meta_lbl,
			"right": right_lbl,
			"done": done,
			"selected": sel,
		})
	if _stage_scroll != null:
		_stage_scroll.fix_child_filters()


func _refresh_grand_and_play(w: String, done_n: int) -> void:
	grand_title_label.text = tr("PAJAMA_GRAND_TITLE")
	grand_desc_label.text = tr("PAJAMA_GRAND_DONE") if done_n >= PajamaPartyScript.STAGE_COUNT else tr("PAJAMA_GRAND_DESC")
	var has_saved: bool = not PajamaPartyScript.load_board(selected_stage, w).is_empty()
	if PajamaPartyScript.is_stage_completed(selected_stage, w):
		play_button.text = _format_tr("PAJAMA_REPLAY", selected_stage + 1)
	elif has_saved:
		play_button.text = _format_tr("PAJAMA_CONTINUE", selected_stage + 1)
	else:
		play_button.text = _format_tr("PAJAMA_PLAY", selected_stage + 1)


func _apply_palette() -> void:
	var is_night: bool = _is_night_mode()
	var bg_col: Color = _palette_color("bg")
	var text_col: Color = _palette_color("text")
	var pos_col: Color = _palette_color("positive")
	var border_col: Color = ArtAssetsScript.outline_color(is_night, false)
	var card_fill: Color = Color("#3C335C") if is_night else Color("#FFF9EE")
	var shadow_col: Color = Color(0.06, 0.04, 0.14, 0.34) if is_night else Color(0.29, 0.23, 0.20, 0.18)
	var soft_text: Color = Color(text_col.r, text_col.g, text_col.b, 0.72)
	var on_accent: Color = bg_col if is_night else text_col

	_background.color = bg_col
	title_label.add_theme_color_override("font_color", text_col)
	progress_label.add_theme_color_override("font_color", soft_text)
	fish_label.add_theme_color_override("font_color", text_col)
	ArtAssetsScript.style_secondary_button(back_button, is_night, card_fill, 18.0, 14.0, 26)
	ArtAssetsScript.style_card_panel(fish_counter, is_night, card_fill, 18.0, 12.0, 24)
	if _fish_badge != null:
		_fish_badge.queue_redraw()

	var accent: Color = _palette_blanket_color(2)   # cozy pajama lavender
	for r: Dictionary in _stage_refs:
		var btn: Button = r["btn"] as Button
		var sel: bool = bool(r["selected"])
		var done: bool = bool(r["done"])
		var fill: Color = (Color("#534685") if is_night else Color("#EFE4FF")) if sel else card_fill
		var b_col: Color = border_col
		var nb: StyleBoxFlat = ArtAssetsScript.make_storybook_box(fill, b_col, 24, 3, shadow_col if sel else Color(0, 0, 0, 0), 5 if sel else 0, Vector2(0.0, 3.0), 18.0, 12.0)
		var pb: StyleBoxFlat = ArtAssetsScript.make_storybook_box(fill.darkened(0.07), b_col, 24, 3, shadow_col, 2, Vector2(0.0, 1.0), 18.0, 12.0)
		btn.add_theme_stylebox_override("normal", nb)
		btn.add_theme_stylebox_override("hover", nb)
		btn.add_theme_stylebox_override("pressed", pb)
		btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		(r["name"] as Label).add_theme_color_override("font_color", text_col)
		(r["meta"] as Label).add_theme_color_override("font_color", soft_text)
		(r["right"] as Label).add_theme_color_override("font_color", pos_col.darkened(0.2 if not is_night else 0.0) if done else text_col)
		var badge: _StageBadge = r["badge"] as _StageBadge
		badge.fill = pos_col if done else accent
		badge.ink = on_accent
		badge.queue_redraw()

	var g_fill: Color = Color("#463E74") if is_night else Color("#FFF4DE")
	ArtAssetsScript.style_card_panel(grand_card, is_night, g_fill, 20.0, 14.0, 24)
	grand_title_label.add_theme_color_override("font_color", text_col)
	grand_desc_label.add_theme_color_override("font_color", soft_text)

	ArtAssetsScript.style_primary_button(play_button, is_night, 24.0, 16.0, 32)


func _on_back_pressed() -> void:
	_play_sfx(&"ui_tap")
	_go_back()


func _go_back() -> void:
	var router: Node = _get_autoload("Router")
	if router != null and router.has_method("go_to"):
		router.call("go_to", "main_menu")


func _on_stage_pressed(idx: int) -> void:
	_play_sfx(&"ui_tap")
	select_stage(idx)


func _on_play_pressed() -> void:
	_play_sfx(&"ui_tap")
	var gs: Node = _get_autoload("GameState")
	if gs != null:
		gs.set("daily_date", "")
		gs.set("routine_active", false)
		gs.set("zen_config", {})
		gs.set("pajama_stage", selected_stage)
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


func _apply_button_palette(btn: Button, fill: Color, border: Color, text_c: Color, shadow: Color) -> void:
	var nb: StyleBoxFlat = _make_box(fill, 24, border, 2, shadow, 5, Vector2(0.0, 3.0))
	_set_margins(nb, 18.0, 12.0)
	var pb: StyleBoxFlat = _make_box(fill.darkened(0.08), 24, border.darkened(0.1), 2, shadow, 2, Vector2(0.0, 1.0))
	_set_margins(pb, 18.0, 12.0)
	btn.add_theme_stylebox_override("normal", nb)
	btn.add_theme_stylebox_override("hover", nb)
	btn.add_theme_stylebox_override("pressed", pb)
	btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	btn.add_theme_color_override("font_color", text_c)
	btn.add_theme_color_override("font_hover_color", text_c)
	btn.add_theme_color_override("font_pressed_color", text_c)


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


func _current_fish() -> int:
	var gs: Node = _get_autoload("GameState")
	return int(gs.get("fish")) if gs != null else 0


func _play_sfx(id: StringName) -> void:
	var a: Node = _get_autoload("Audio")
	if a != null and a.has_method("play_sfx"):
		a.call("play_sfx", id)


func _format_tr(k: String, v: int) -> String:
	var pat: String = tr(k)
	return pat % v if pat.contains("%d") else "%s %d" % [pat, v]


func _format_tr2(k: String, a: int, b: int) -> String:
	var pat: String = tr(k)
	return pat % [a, b] if pat.count("%d") == 2 else "%d / %d" % [a, b]


class _StageBadge extends Control:
	var stage_index: int = 0
	var number: int = 1
	var done: bool = false
	var fill: Color = Color("#CDB4F6")
	var ink: Color = Color("#4A3B32")

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var stex: Texture2D = ArtAssetsScript.pajama_stage(stage_index)
		var full: Rect2 = Rect2(Vector2.ZERO, size)
		if stex != null:
			ArtAssetsScript.draw_contain(self, stex, full, Color.WHITE)
		else:
			draw_circle(size * 0.5, minf(size.x, size.y) * 0.46, fill)
		if done:
			var chk: Texture2D = ArtAssetsScript.icon("check")
			if chk != null:
				var bs: float = minf(size.x, size.y) * 0.42
				ArtAssetsScript.draw_contain(self, chk, Rect2(Vector2(size.x - bs, size.y - bs), Vector2(bs, bs)), Color.WHITE)
