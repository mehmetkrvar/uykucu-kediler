class_name QuestsScreen
extends Control

## Day 22 (design 12.2, EK D): Daily Quests screen — 3 gentle daily quests with progress bars,
## individual Claim buttons (15 / 25 / 40 fish), and the All-3 completion bonus (+50 fish).

const SafeAreaContainerScript = preload("res://scripts/ui/safe_area_container.gd")
const FishIconScript = preload("res://scripts/ui/fish_icon.gd")
const DailyQuestsScript = preload("res://scripts/core/daily_quests.gd")
const PaletteScript = preload("res://scripts/autoload/palette.gd")
const ArtAssetsScript = preload("res://scripts/core/art_assets.gd")
const THEME_PATH: String = "res://ui/theme/main_theme.tres"

const CORNER_DETAIL: int = 12
const MIN_BUTTON_HEIGHT: float = 92.0

var date_override: String = ""

var safe_area_container: SafeAreaContainerScript
var back_button: Button
var fish_counter: PanelContainer
var fish_label: Label
var title_label: Label
var sub_label: Label
var quest_list: VBoxContainer
var claim_buttons: Dictionary = {}   # quest_id -> Button
var bonus_card: PanelContainer
var bonus_title_label: Label
var bonus_progress_label: Label
var bonus_button: Button

var _background: ColorRect
var _fish_badge: FishIconScript
var _quest_refs: Array[Dictionary] = []


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if theme == null and ResourceLoader.exists(THEME_PATH):
		theme = load(THEME_PATH) as Theme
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
	if quest_list == null:
		return
	var d: String = date_override
	back_button.text = tr("BACK")
	fish_label.text = LocaleUtil.format_number(_current_fish())
	title_label.text = tr("QUESTS_TITLE")
	sub_label.text = tr("QUESTS_SUB")
	_rebuild_quest_cards(d)
	_refresh_bonus_card(d)
	_apply_palette()
	AppSettings.apply_accessibility_to_tree(self)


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
	content.add_theme_constant_override("separation", 18)
	safe_area_container.add_child(content)

	# Top bar.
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

	# Header.
	title_label = _make_label("TitleLabel", 42, HORIZONTAL_ALIGNMENT_CENTER)
	content.add_child(title_label)

	sub_label = _make_label("SubLabel", 23, HORIZONTAL_ALIGNMENT_CENTER)
	sub_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(sub_label)

	# 3 quest cards.
	quest_list = VBoxContainer.new()
	quest_list.name = "QuestList"
	quest_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	quest_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	quest_list.add_theme_constant_override("separation", 16)
	content.add_child(quest_list)

	# All-3 bonus chest card.
	bonus_card = PanelContainer.new()
	bonus_card.name = "BonusCard"
	bonus_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_child(bonus_card)

	var bbox: VBoxContainer = VBoxContainer.new()
	bbox.add_theme_constant_override("separation", 12)
	bonus_card.add_child(bbox)

	var bhead: HBoxContainer = HBoxContainer.new()
	bhead.add_theme_constant_override("separation", 12)
	bbox.add_child(bhead)

	var gift_rect: TextureRect = ArtAssetsScript.make_icon_rect(ArtAssetsScript.icon("gift"), Vector2(36.0, 36.0))
	gift_rect.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bhead.add_child(gift_rect)

	bonus_title_label = _make_label("BonusTitle", 28, HORIZONTAL_ALIGNMENT_LEFT)
	bonus_title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bhead.add_child(bonus_title_label)

	bonus_progress_label = _make_label("BonusProgress", 26, HORIZONTAL_ALIGNMENT_RIGHT)
	bhead.add_child(bonus_progress_label)

	bonus_button = Button.new()
	bonus_button.name = "BonusButton"
	bonus_button.custom_minimum_size = Vector2(0.0, 96.0)
	bonus_button.add_theme_font_size_override("font_size", 28)
	bonus_button.pressed.connect(_on_claim_bonus_pressed)
	bbox.add_child(bonus_button)


func _rebuild_quest_cards(d: String) -> void:
	for child: Node in quest_list.get_children():
		quest_list.remove_child(child)
		child.queue_free()
	claim_buttons.clear()
	_quest_refs.clear()

	for q: Dictionary in DailyQuestsScript.quests_for(d):
		var qid: String = str(q["id"])
		var tier: int = int(q["tier"])
		var prog: int = int(q["progress"])
		var target: int = int(q["target"])
		var reward: int = int(q["reward"])
		var claimed: bool = bool(q["claimed"])
		var done: bool = prog >= target

		var card: PanelContainer = PanelContainer.new()
		card.name = "QuestCard_" + qid
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		quest_list.add_child(card)

		var row: HBoxContainer = HBoxContainer.new()
		row.add_theme_constant_override("separation", 14)
		card.add_child(row)

		var q_icon_rect: TextureRect = ArtAssetsScript.make_icon_rect(
			ArtAssetsScript.icon(_quest_icon_name(qid)), Vector2(52.0, 52.0)
		)
		q_icon_rect.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(q_icon_rect)

		var left: VBoxContainer = VBoxContainer.new()
		left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		left.add_theme_constant_override("separation", 6)
		row.add_child(left)

		var tier_row: HBoxContainer = HBoxContainer.new()
		tier_row.add_theme_constant_override("separation", 6)
		left.add_child(tier_row)

		var diff_name: String = "diff_easy" if tier == 0 else ("diff_medium" if tier == 1 else "diff_hard")
		var diff_icon: TextureRect = ArtAssetsScript.make_icon_rect(ArtAssetsScript.icon(diff_name), Vector2(22.0, 22.0))
		diff_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		tier_row.add_child(diff_icon)

		var tier_lbl: Label = _make_label("Tier", 19, HORIZONTAL_ALIGNMENT_LEFT)
		tier_lbl.text = tr(DailyQuestsScript.tier_key(tier))
		tier_row.add_child(tier_lbl)

		var name_lbl: Label = _make_label("Name", 25, HORIZONTAL_ALIGNMENT_LEFT)
		name_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		name_lbl.text = tr(DailyQuestsScript.title_key(qid))
		left.add_child(name_lbl)

		var prog_row: HBoxContainer = HBoxContainer.new()
		prog_row.add_theme_constant_override("separation", 10)
		left.add_child(prog_row)

		var bar: _QuestBar = _QuestBar.new()
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		bar.custom_minimum_size = Vector2(0.0, 16.0)
		bar.ratio = float(prog) / float(maxi(target, 1))
		prog_row.add_child(bar)

		var prog_lbl: Label = _make_label("Prog", 21, HORIZONTAL_ALIGNMENT_RIGHT)
		prog_lbl.text = "%d / %d" % [prog, target]
		prog_row.add_child(prog_lbl)

		var btn: Button = Button.new()
		btn.name = "Claim_" + qid
		btn.custom_minimum_size = Vector2(156.0, 88.0)
		btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		btn.add_theme_font_size_override("font_size", 23)
		btn.disabled = (not done) or claimed
		if claimed:
			btn.text = tr("QUEST_CLAIMED")
		elif done:
			btn.text = _format_tr("QUEST_CLAIM_N", reward)
		else:
			btn.text = "+%d" % reward
		btn.pressed.connect(_on_claim_quest_pressed.bind(qid))
		row.add_child(btn)
		claim_buttons[qid] = btn

		_quest_refs.append({
			"card": card,
			"tier": tier,
			"tier_lbl": tier_lbl,
			"name_lbl": name_lbl,
			"prog_lbl": prog_lbl,
			"bar": bar,
			"btn": btn,
			"ready": done and not claimed,
			"claimed": claimed,
		})


func _quest_icon_name(qid: String) -> String:
	match qid:
		"drag_5":
			return "quest_blanket"
		"daily_1":
			return "calendar"
		"big_bed_1":
			return "quest_big_bed"
		"pet_cat":
			return "quest_pet_cat"
		"hintless_1", "hintless_streak_2":
			return "quest_hintless"
		"fast_level":
			return "quest_speed"
		"buy_item":
			return "quest_buy_item"
		"routine_1":
			return "moon"
		"peak_hintless":
			return "quest_peak"
		"pajama_2":
			return "pajama"
		_:
			return "star"


func _refresh_bonus_card(d: String) -> void:
	var comp: int = DailyQuestsScript.completed_count(d)
	var st: Dictionary = DailyQuestsScript.state(d)
	var claimed: bool = bool(st.get("bonus_claimed", false))
	var ready: bool = DailyQuestsScript.can_claim_all_bonus(d)
	bonus_title_label.text = _format_tr("QUESTS_ALL_BONUS", DailyQuestsScript.ALL_BONUS_FISH)
	bonus_progress_label.text = "%d / %d" % [comp, DailyQuestsScript.QUEST_COUNT]
	bonus_button.disabled = not ready
	if claimed:
		bonus_button.text = tr("QUEST_CLAIMED")
	elif ready:
		bonus_button.text = _format_tr("QUEST_CLAIM_N", DailyQuestsScript.ALL_BONUS_FISH)
	else:
		bonus_button.text = tr("QUESTS_FINISH_ALL")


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
	fish_label.add_theme_color_override("font_color", text_col)
	_apply_button_palette(back_button, grid_col, border_col, text_col, shadow_col)

	var f_style: StyleBoxFlat = _make_box(grid_col, 24, border_col, 2, shadow_col, 4, Vector2(0.0, 2.0))
	_set_margins(f_style, 18.0, 12.0)
	fish_counter.add_theme_stylebox_override("panel", f_style)
	if _fish_badge != null:
		_fish_badge.queue_redraw()

	for r: Dictionary in _quest_refs:
		var card: PanelContainer = r["card"] as PanelContainer
		var c_fill: Color = grid_col.lightened(0.04) if is_night else bg_col.lightened(0.28)
		var c_style: StyleBoxFlat = _make_box(c_fill, 26, border_col, 2, shadow_col, 6, Vector2(0.0, 3.0))
		_set_margins(c_style, 20.0, 18.0)
		card.add_theme_stylebox_override("panel", c_style)
		var tier: int = int(r["tier"])
		var tier_col: Color = _palette_blanket_color(1 if tier == 0 else (3 if tier == 1 else 2))
		(r["tier_lbl"] as Label).add_theme_color_override("font_color", tier_col.darkened(0.32) if not is_night else tier_col)
		(r["name_lbl"] as Label).add_theme_color_override("font_color", text_col)
		(r["prog_lbl"] as Label).add_theme_color_override("font_color", soft_text)
		var bar: _QuestBar = r["bar"] as _QuestBar
		bar.track_color = bg_col if not is_night else bg_col.lightened(0.08)
		bar.fill_color = pos_col
		bar.queue_redraw()
		var btn: Button = r["btn"] as Button
		if bool(r["ready"]):
			_apply_button_palette(btn, pos_col, pos_col.darkened(0.12), on_accent, shadow_col)
		else:
			_apply_button_palette(btn, grid_col, border_col, text_col, Color(0, 0, 0, 0))

	var b_fill: Color = _palette_blanket_color(4).lerp(grid_col, 0.55 if is_night else 0.45)
	var b_style: StyleBoxFlat = _make_box(b_fill, 28, border_col, 2, shadow_col, 8, Vector2(0.0, 4.0))
	_set_margins(b_style, 22.0, 20.0)
	bonus_card.add_theme_stylebox_override("panel", b_style)
	bonus_title_label.add_theme_color_override("font_color", text_col)
	bonus_progress_label.add_theme_color_override("font_color", text_col)
	_apply_button_palette(bonus_button, pos_col, pos_col.darkened(0.12), on_accent, shadow_col)


func _on_back_pressed() -> void:
	_play_sfx(&"ui_tap")
	_go_back()


func _go_back() -> void:
	var router: Node = _get_autoload("Router")
	if router != null and router.has_method("go_to"):
		router.call("go_to", "main_menu")


func _on_claim_quest_pressed(qid: String) -> void:
	if DailyQuestsScript.claim(qid, date_override) > 0:
		_play_sfx(&"fish_fly")
		refresh()


func _on_claim_bonus_pressed() -> void:
	if DailyQuestsScript.claim_all_bonus(date_override) > 0:
		_play_sfx(&"cat_unlock")
		refresh()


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


func _on_fish_changed(_a: int) -> void:
	fish_label.text = LocaleUtil.format_number(_current_fish())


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
	_set_margins(nb, 18.0, 14.0)
	var pb: StyleBoxFlat = _make_box(fill.darkened(0.08), 24, border.darkened(0.1), 2, shadow, 2, Vector2(0.0, 1.0))
	_set_margins(pb, 18.0, 14.0)
	var db: StyleBoxFlat = _make_box(Color(fill.r, fill.g, fill.b, 0.5), 24, Color(border.r, border.g, border.b, 0.5), 2, Color(0, 0, 0, 0), 0, Vector2.ZERO)
	_set_margins(db, 18.0, 14.0)
	btn.add_theme_stylebox_override("normal", nb)
	btn.add_theme_stylebox_override("hover", nb)
	btn.add_theme_stylebox_override("pressed", pb)
	btn.add_theme_stylebox_override("disabled", db)
	btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	btn.add_theme_color_override("font_color", text_c)
	btn.add_theme_color_override("font_hover_color", text_c)
	btn.add_theme_color_override("font_pressed_color", text_c)
	btn.add_theme_color_override("font_disabled_color", Color(text_c.r, text_c.g, text_c.b, 0.5))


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


class _QuestBar extends Control:
	var ratio: float = 0.0
	var track_color: Color = Color("#F3E3CC")
	var fill_color: Color = Color("#7BC47F")

	func _draw() -> void:
		var r: Rect2 = Rect2(Vector2.ZERO, size)
		if r.size.x <= 2.0 or r.size.y <= 2.0:
			return
		var sb: StyleBoxFlat = StyleBoxFlat.new()
		sb.bg_color = track_color
		sb.set_corner_radius_all(int(r.size.y * 0.5))
		draw_style_box(sb, r)
		var fw: float = clampf(ratio, 0.0, 1.0) * r.size.x
		if fw > 2.0:
			var fb: StyleBoxFlat = StyleBoxFlat.new()
			fb.bg_color = fill_color
			fb.set_corner_radius_all(int(r.size.y * 0.5))
			draw_style_box(fb, Rect2(Vector2.ZERO, Vector2(maxf(fw, r.size.y), r.size.y)))
