class_name PajamaScreen
extends Control

## Day 22 / Stage 1 Redesign (design 12.3): weekly Pajama Party screen — 7 themed puzzle recipes
## along a dotted sleepover path with pajama_0..6 icons, green check seals, live weekly blanket
## pattern swatch in the stitched grand reward card, and in-place row updates.

const SafeAreaContainerScript = preload("res://scripts/ui/safe_area_container.gd")
const TouchScrollScript = preload("res://scripts/ui/touch_scroll.gd")
const PajamaPartyScript = preload("res://scripts/core/pajama_party.gd")
const PaletteScript = preload("res://scripts/autoload/palette.gd")
const THEME_PATH: String = "res://ui/theme/main_theme.tres"

const STAGE_ROW_HEIGHT: float = 88.0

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
var _fish_pill: FishPill
var _pattern_swatch: _PatternSwatch
var _stage_refs: Array[Dictionary] = []
var _stage_scroll: TouchScrollScript
var _stagger_tweens: Array[Tween] = []


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if theme == null and ResourceLoader.exists(THEME_PATH):
		theme = load(THEME_PATH) as Theme
	var nxt: int = PajamaPartyScript.next_stage(week_override)
	selected_stage = nxt if nxt >= 0 else 0
	_build_ui()
	_connect_signals()
	refresh()
	var cards: Array[Control] = []
	for btn: Button in stage_buttons:
		cards.append(btn)
	cards.append(grand_card)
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


## Refreshes header, all 7 stage rows in-place, grand reward swatch, and play button.
func refresh() -> void:
	if stage_list == null:
		return
	var w: String = _active_week()
	back_button.text = tr("BACK")
	if _fish_pill != null:
		_fish_pill.set_amount(_current_fish(), false)
		fish_label = _fish_pill.amount_label
	if fish_label != null:
		fish_label.text = LocaleUtil.format_number(_current_fish())
	title_label.text = tr("PAJAMA_TITLE")
	var done_n: int = PajamaPartyScript.completed_count(w)
	progress_label.text = _format_tr2("PAJAMA_PROGRESS", done_n, PajamaPartyScript.STAGE_COUNT)
	_update_stages_in_place(w)
	_refresh_grand_and_play(w, done_n)
	_apply_palette()
	AppSettings.apply_accessibility_to_tree(self)
	AppSettings.set_accessible_label(back_button, back_button.text)
	AppSettings.set_accessible_label(play_button, play_button.text)


## Selects a stage index (0..6) and restyles stage rows in-place without rebuilding nodes.
func select_stage(idx: int) -> void:
	selected_stage = clampi(idx, 0, PajamaPartyScript.STAGE_COUNT - 1)
	if stage_list == null:
		return
	var w: String = _active_week()
	var done_n: int = PajamaPartyScript.completed_count(w)
	_update_stages_in_place(w)
	_refresh_grand_and_play(w, done_n)
	_apply_stage_styles()
	AppSettings.apply_accessibility_to_tree(self)


func _active_week() -> String:
	return week_override if not week_override.is_empty() else PajamaPartyScript.current_week()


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

	_fish_pill = FishPill.new()
	_fish_pill.name = "FishCounter"
	_fish_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_fish_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_bar.add_child(_fish_pill)
	fish_counter = _fish_pill
	fish_label = _fish_pill.amount_label

	title_label = _new_label("TitleLabel", HORIZONTAL_ALIGNMENT_CENTER)
	content.add_child(title_label)

	progress_label = _new_label("ProgressLabel", HORIZONTAL_ALIGNMENT_CENTER)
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
	_build_stage_rows()

	var hero_grand: _GrandHeroCard = _GrandHeroCard.new()
	hero_grand.name = "GrandCard"
	hero_grand.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_child(hero_grand)
	grand_card = hero_grand

	var grow: HBoxContainer = HBoxContainer.new()
	grow.alignment = BoxContainer.ALIGNMENT_CENTER
	grow.add_theme_constant_override("separation", UiTokens.SP_MD)
	grow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	grand_card.add_child(grow)

	_pattern_swatch = _PatternSwatch.new()
	_pattern_swatch.name = "PatternSwatch"
	_pattern_swatch.custom_minimum_size = Vector2(104.0, 104.0)
	_pattern_swatch.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	grow.add_child(_pattern_swatch)

	var gbox: VBoxContainer = VBoxContainer.new()
	gbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gbox.add_theme_constant_override("separation", 4)
	gbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	grow.add_child(gbox)

	grand_title_label = _new_label("GrandTitle", HORIZONTAL_ALIGNMENT_LEFT)
	gbox.add_child(grand_title_label)

	grand_desc_label = _new_label("GrandDesc", HORIZONTAL_ALIGNMENT_LEFT)
	grand_desc_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	gbox.add_child(grand_desc_label)

	play_button = Button.new()
	play_button.name = "PlayPajamaButton"
	play_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	play_button.custom_minimum_size = Vector2(0.0, float(UiTokens.BTN_PRIMARY_H))
	play_button.pressed.connect(_on_play_pressed)
	content.add_child(play_button)

	_stage_scroll.fix_child_filters()


func _build_stage_rows() -> void:
	stage_buttons.clear()
	_stage_refs.clear()
	for i: int in range(PajamaPartyScript.STAGE_COUNT):
		var btn: Button = Button.new()
		btn.name = "Stage_%d" % i
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(0.0, STAGE_ROW_HEIGHT)
		btn.pressed.connect(_on_stage_pressed.bind(i))
		stage_list.add_child(btn)
		stage_buttons.append(btn)

		var row: HBoxContainer = HBoxContainer.new()
		row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		row.offset_left = 18.0
		row.offset_right = -18.0
		row.offset_top = 8.0
		row.offset_bottom = -8.0
		row.add_theme_constant_override("separation", 14)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		btn.add_child(row)

		var badge: _StageBadge = _StageBadge.new()
		badge.name = "StageBadge_%d" % i
		badge.custom_minimum_size = Vector2(66.0, 70.0)
		badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		badge.set_stage(i, PajamaPartyScript.STAGE_COUNT)
		row.add_child(badge)

		var mid: VBoxContainer = VBoxContainer.new()
		mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mid.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mid.add_theme_constant_override("separation", 2)
		mid.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(mid)

		var n_lbl: Label = _new_label("StageName", HORIZONTAL_ALIGNMENT_LEFT)
		mid.add_child(n_lbl)

		var meta_lbl: Label = _new_label("StageMeta", HORIZONTAL_ALIGNMENT_LEFT)
		mid.add_child(meta_lbl)

		var right_lbl: Label = _new_label("StageRight", HORIZONTAL_ALIGNMENT_RIGHT)
		row.add_child(right_lbl)

		_stage_refs.append({
			"btn": btn,
			"badge": badge,
			"name": n_lbl,
			"meta": meta_lbl,
			"right": right_lbl,
			"done": false,
			"selected": false,
		})


func _update_stages_in_place(w: String) -> void:
	for i: int in range(_stage_refs.size()):
		var spec: Dictionary = PajamaPartyScript.stage_spec(i)
		var done: bool = PajamaPartyScript.is_stage_completed(i, w)
		var sel: bool = (i == selected_stage)
		var r: Dictionary = _stage_refs[i]

		var badge: _StageBadge = r["badge"] as _StageBadge
		badge.done = done
		badge.selected = sel

		var n_lbl: Label = r["name"] as Label
		n_lbl.text = tr(str(spec["name_key"]))

		var meta_lbl: Label = r["meta"] as Label
		meta_lbl.text = "%d × %d  ·  %s" % [int(spec["w"]), int(spec["h"]), tr("TIER_%d" % int(spec["tier"]))]

		var right_lbl: Label = r["right"] as Label
		right_lbl.text = tr("PAJAMA_STAGE_DONE") if done else ("+%d" % PajamaPartyScript.STAGE_FISH)

		r["done"] = done
		r["selected"] = sel
		AppSettings.set_accessible_label(r["btn"] as Button, "%s (%s)" % [n_lbl.text, right_lbl.text])


func _refresh_grand_and_play(w: String, done_n: int) -> void:
	grand_title_label.text = tr("PAJAMA_GRAND_TITLE")
	grand_desc_label.text = tr("PAJAMA_GRAND_DONE") if done_n >= PajamaPartyScript.STAGE_COUNT else tr("PAJAMA_GRAND_DESC")
	if _pattern_swatch != null:
		_pattern_swatch.pattern_id = PajamaPartyScript.pattern_for_week(w)
		_pattern_swatch.queue_redraw()
	var has_saved: bool = not PajamaPartyScript.load_board(selected_stage, w).is_empty()
	if PajamaPartyScript.is_stage_completed(selected_stage, w):
		play_button.text = _format_tr("PAJAMA_REPLAY", selected_stage + 1)
	elif has_saved:
		play_button.text = _format_tr("PAJAMA_CONTINUE", selected_stage + 1)
	else:
		play_button.text = _format_tr("PAJAMA_PLAY", selected_stage + 1)


func _apply_palette() -> void:
	var is_night: bool = UiTokens.is_night()
	var border_col: Color = UiTokens.color("border")
	var highlight_col: Color = UiTokens.color("highlight")
	var pajama_col: Color = UiTokens.color("pajama")

	UiTheme.apply_screen_backdrop(_background)
	UiTheme.apply_label(title_label, UiTokens.TYPE_TITLE, &"display", "text")
	UiTheme.apply_label(progress_label, UiTokens.TYPE_BODY, &"bold", "text_muted")
	UiTheme.apply_button(back_button, UiTheme.Variant.SECONDARY, UiTokens.TYPE_H2)
	UiTheme.apply_scroll(_stage_scroll)

	if _fish_pill != null:
		UiTheme.apply_card(_fish_pill, &"pill")
		if fish_label != null:
			UiTheme.apply_label(fish_label, UiTokens.TYPE_H2, &"bold", "text")

	_apply_stage_styles()

	UiTheme.apply_card(grand_card, &"hero")
	var hero_grand: _GrandHeroCard = grand_card as _GrandHeroCard
	if hero_grand != null:
		hero_grand.tint_color = Color(pajama_col.r, pajama_col.g, pajama_col.b, 0.16 if is_night else 0.14)
		hero_grand.rim_color = highlight_col
		hero_grand.stitch_color = Color(border_col.r, border_col.g, border_col.b, 0.72)
		hero_grand.queue_redraw()

	if _pattern_swatch != null:
		_pattern_swatch.is_night = is_night
		_pattern_swatch.glow_color = UiTokens.color("lamp") if is_night else UiTokens.color("pajama")
		_pattern_swatch.base_color = _blanket_color(2)
		_pattern_swatch.accent_color = UiTokens.color("lamp") if is_night else _blanket_color(4)
		_pattern_swatch.ink_color = UiTokens.color("text")
		_pattern_swatch.border_color = UiTokens.color("border_strong")
		_pattern_swatch.refresh_breathing()
		_pattern_swatch.queue_redraw()

	UiTheme.apply_label(grand_title_label, UiTokens.TYPE_BODY, &"bold", "text")
	UiTheme.apply_label(grand_desc_label, UiTokens.TYPE_CAPTION, &"body", "text_muted")
	UiTheme.apply_button(play_button, UiTheme.Variant.PRIMARY, UiTokens.TYPE_H1)


func _apply_stage_styles() -> void:
	var is_night: bool = UiTokens.is_night()
	var text_col: Color = UiTokens.color("text")
	var pos_col: Color = UiTokens.color("positive")
	var on_pos: Color = UiTokens.color("on_positive")
	var pajama_col: Color = UiTokens.color("pajama")
	var surf_col: Color = UiTokens.color("surface")
	var border_strong: Color = UiTokens.color("border_strong")
	var lamp_col: Color = UiTokens.color("lamp")

	for r: Dictionary in _stage_refs:
		var btn: Button = r["btn"] as Button
		var sel: bool = bool(r["selected"])
		var done: bool = bool(r["done"])
		UiTheme.apply_button(btn, UiTheme.Variant.CHIP_ACTIVE if sel else UiTheme.Variant.CHIP_IDLE, UiTokens.TYPE_BODY)
		UiTheme.apply_label(r["name"] as Label, UiTokens.TYPE_BODY, &"bold", "text")
		UiTheme.apply_label(r["meta"] as Label, UiTokens.TYPE_CAPTION, &"body", "text_muted")
		var right_lbl: Label = r["right"] as Label
		UiTheme.apply_label(right_lbl, UiTokens.TYPE_CAPTION, &"bold", "text")
		if done:
			right_lbl.add_theme_color_override("font_color", pos_col if is_night else pos_col.darkened(0.24))

		var badge: _StageBadge = r["badge"] as _StageBadge
		badge.is_night = is_night
		badge.bg_color = pajama_col.lerp(surf_col, 0.45 if is_night else 0.55)
		badge.icon_primary = pajama_col
		badge.icon_secondary = surf_col
		badge.ink_color = text_col
		badge.check_fill = pos_col
		badge.check_ink = on_pos
		badge.path_color = Color(border_strong.r, border_strong.g, border_strong.b, 0.65)
		badge.ring_color = lamp_col if is_night else pajama_col.darkened(0.2)
		badge.queue_redraw()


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
	if _pattern_swatch != null:
		_pattern_swatch.stop_breathing()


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


func _on_theme_changed(_n: bool) -> void:
	_apply_palette()
	AppSettings.apply_accessibility_to_tree(self)


func _on_fish_changed(_a: int) -> void:
	if _fish_pill != null:
		_fish_pill.set_amount(_current_fish(), UiTokens.motion_enabled())
		fish_label = _fish_pill.amount_label
	if not UiTokens.motion_enabled() and fish_label != null:
		fish_label.text = LocaleUtil.format_number(_current_fish())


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


## Hero GrandCard PanelContainer with soft lavender wash, bevel rim and stitched border.
class _GrandHeroCard extends PanelContainer:
	var tint_color: Color = Color(0.71, 0.60, 0.90, 0.14)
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


## Sleepover path badge: dotted connectors, ArtAssets.pajama_stage(0..6) medallion (vector fallback),
## selection halo, and green check seal when solved.
class _StageBadge extends Control:
	var stage_index: int = 0
	var total_stages: int = 7
	var done: bool = false
	var selected: bool = false
	var is_night: bool = false
	var bg_color: Color = Color("#E6DCF8")
	var icon_primary: Color = Color("#B69AE6")
	var icon_secondary: Color = Color("#FFFBF5")
	var ink_color: Color = Color("#4A3B32")
	var check_fill: Color = Color("#7BC47F")
	var check_ink: Color = Color("#233A25")
	var path_color: Color = Color("#C4A484")
	var ring_color: Color = Color("#8D6EC8")
	var _stage_tex: Texture2D = null

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func set_stage(idx: int, total: int) -> void:
		stage_index = clampi(idx, 0, 6)
		total_stages = total
		var raw: Texture2D = ArtAssets.pajama_stage(stage_index)
		_stage_tex = ArtAssets.sized_texture(raw, 128) if raw != null else null
		queue_redraw()

	func _draw() -> void:
		var c: Vector2 = size * 0.5
		var s: float = minf(size.x, size.y)
		var r: float = s * (0.43 if _stage_tex != null else 0.38)

		# Vertical dotted sleepover path connecting consecutive stages.
		if stage_index > 0:
			_draw_dots(Vector2(c.x, 0.0), Vector2(c.x, maxf(0.0, c.y - r - 1.0)))
		if stage_index < total_stages - 1:
			_draw_dots(Vector2(c.x, minf(size.y, c.y + r + 1.0)), Vector2(c.x, size.y))

		if _stage_tex != null:
			if selected:
				if is_night:
					draw_circle(c, r + 4.0, Color(ring_color.r, ring_color.g, ring_color.b, 0.24))
				draw_arc(c, r + 2.0, 0.0, TAU, 36, ring_color, 2.8, true)
			var med_sz: float = r * 2.04
			var med_rect: Rect2 = Rect2(c - Vector2(med_sz * 0.5, med_sz * 0.5), Vector2(med_sz, med_sz))
			var tint: Color = Color(0.95, 0.94, 1.0, 1.0) if is_night else Color.WHITE
			ArtAssets.draw_contain(self, _stage_tex, med_rect, tint)
		else:
			draw_circle(c, r, bg_color)
			if selected:
				draw_arc(c, r + 2.0, 0.0, TAU, 36, ring_color, 2.5, true)
			var icon_id: StringName = StringName("pajama_%d" % clampi(stage_index, 0, 6))
			var icon_sz: float = r * 1.32
			var icon_r: Rect2 = Rect2(c - Vector2(icon_sz * 0.5, icon_sz * 0.5), Vector2(icon_sz, icon_sz))
			UiIcons.draw_vector(self, icon_id, icon_r, icon_primary, icon_secondary, ink_color)

		if done:
			var seal_r: float = r * 0.40
			var seal_c: Vector2 = c + Vector2(r * 0.68, r * 0.62)
			draw_circle(seal_c, seal_r + 1.5, icon_secondary)
			draw_circle(seal_c, seal_r, check_fill)
			var chk_r: Rect2 = Rect2(seal_c - Vector2(seal_r * 0.65, seal_r * 0.65), Vector2(seal_r * 1.3, seal_r * 1.3))
			UiIcons.draw_vector(self, &"check", chk_r, check_ink, check_ink, check_ink)

	func _draw_dots(a: Vector2, b: Vector2) -> void:
		var dist: float = a.distance_to(b)
		if dist < 2.0:
			return
		var steps: int = maxi(1, int(dist / 5.5))
		for k: int in range(steps + 1):
			var p: Vector2 = a.lerp(b, float(k) / float(maxi(1, steps)))
			draw_circle(p, 1.8, path_color)


## Grand reward cat illustration (ArtAssets.pajama_grand) with gentle bottom-pivot breathing scale;
## falls back to the procedural weekly collectible blanket pattern swatch when the picture is missing.
class _PatternSwatch extends Control:
	var pattern_id: String = "pajama_stars"
	var is_night: bool = false
	var glow_color: Color = Color("#FFD98E")
	var base_color: Color = Color("#CDB4F6")
	var accent_color: Color = Color("#FFE29A")
	var ink_color: Color = Color("#4A3B32")
	var border_color: Color = Color("#C4A484")

	var _grand_tex: Texture2D = null
	var _breath_scale: Vector2 = Vector2.ONE:
		set(value):
			_breath_scale = value
			queue_redraw()
	var _breath_tween: Tween = null

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		var raw: Texture2D = ArtAssets.pajama_grand()
		_grand_tex = ArtAssets.sized_texture(raw, 256) if raw != null else null

	func _exit_tree() -> void:
		stop_breathing()

	func stop_breathing() -> void:
		if _breath_tween != null and _breath_tween.is_valid():
			_breath_tween.kill()
		_breath_tween = null
		_breath_scale = Vector2.ONE

	func refresh_breathing() -> void:
		if _grand_tex == null or not UiTokens.motion_enabled() or not is_inside_tree():
			stop_breathing()
			return
		if _breath_tween != null and _breath_tween.is_valid():
			return
		_breath_scale = Vector2.ONE
		_breath_tween = create_tween().set_loops()
		_breath_tween.tween_property(self, "_breath_scale", Vector2(1.028, 1.042), 2.2).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		_breath_tween.tween_property(self, "_breath_scale", Vector2.ONE, 2.4).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

	func _draw() -> void:
		var rect: Rect2 = Rect2(Vector2.ZERO, size)
		if rect.size.x <= 8.0 or rect.size.y <= 8.0:
			return
		if _grand_tex != null:
			var center: Vector2 = rect.get_center()
			var halo_r: float = minf(rect.size.x, rect.size.y) * 0.48
			draw_circle(center, halo_r, Color(glow_color.r, glow_color.g, glow_color.b, 0.20 if is_night else 0.12))
			var pivot: Vector2 = Vector2(rect.size.x * 0.5, rect.size.y * 0.90)
			draw_set_transform(pivot, 0.0, _breath_scale)
			var local_rect: Rect2 = Rect2(-pivot + Vector2(2.0, 2.0), rect.size - Vector2(4.0, 4.0))
			var tint: Color = Color(0.96, 0.95, 1.0, 1.0) if is_night else Color.WHITE
			ArtAssets.draw_contain(self, _grand_tex, local_rect, tint)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			return

		UiDraw.draw_rounded_rect(self, rect, float(UiTokens.R_SM), base_color)
		var soft_ink: Color = Color(ink_color.r, ink_color.g, ink_color.b, 0.35)
		match pattern_id:
			"pajama_stripes":
				var stripe_col: Color = Color(accent_color.r, accent_color.g, accent_color.b, 0.65)
				for i: int in range(4):
					var y: float = 10.0 + float(i) * (rect.size.y - 20.0) / 3.0
					draw_line(Vector2(8.0, y), Vector2(rect.size.x - 8.0, y), stripe_col, 4.0, true)
			"pajama_clouds":
				var cloud_col: Color = Color(1.0, 1.0, 1.0, 0.65)
				var centers: Array[Vector2] = [Vector2(0.32, 0.36), Vector2(0.68, 0.64)]
				for rel: Vector2 in centers:
					var cp: Vector2 = rect.size * rel
					draw_circle(cp + Vector2(-7.0, 2.0), 7.0, cloud_col)
					draw_circle(cp + Vector2(0.0, -2.0), 8.5, cloud_col)
					draw_circle(cp + Vector2(8.0, 2.0), 6.5, cloud_col)
			"pajama_moons":
				var positions: Array[Vector2] = [Vector2(0.28, 0.32), Vector2(0.68, 0.66)]
				for rel: Vector2 in positions:
					var mr: Rect2 = Rect2(rect.size * rel - Vector2(10.0, 10.0), Vector2(20.0, 20.0))
					UiIcons.draw_vector(self, &"moon_star", mr, accent_color, accent_color, soft_ink)
			_:
				var stars: Array[Vector2] = [Vector2(0.28, 0.30), Vector2(0.72, 0.34), Vector2(0.50, 0.68)]
				for rel: Vector2 in stars:
					var sr: Rect2 = Rect2(rect.size * rel - Vector2(8.0, 8.0), Vector2(16.0, 16.0))
					UiIcons.draw_vector(self, &"star", sr, accent_color, accent_color, soft_ink)
		UiDraw.draw_stitched_border(self, rect, float(UiTokens.R_SM), border_color, 4.0, 6.0, 4.0, 1.5)
