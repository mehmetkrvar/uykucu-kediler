class_name QuestsScreen
extends Control

## Day 22 / Stage 1 Redesign (design 12.2, EK D): Daily Quests screen — 3 gentle daily quests
## with animated UiDraw progress bars, category icons, individual Claim buttons (15 / 25 / 40 fish),
## and the All-3 completion bonus chest card (+50 fish). Updates quest cards in-place without
## rebuilding the node tree on taps.

const SafeAreaContainerScript = preload("res://scripts/ui/safe_area_container.gd")
const DailyQuestsScript = preload("res://scripts/core/daily_quests.gd")
const PaletteScript = preload("res://scripts/autoload/palette.gd")
const THEME_PATH: String = "res://ui/theme/main_theme.tres"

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
var _fish_pill: FishPill
var _bonus_icon: _BonusChestArt
var _bonus_ready: bool = false
var _quest_refs: Array[Dictionary] = []
var _pulse_tweens: Array[Tween] = []
var _stagger_tweens: Array[Tween] = []
var _initial_refresh: bool = true


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if theme == null and ResourceLoader.exists(THEME_PATH):
		theme = load(THEME_PATH) as Theme
	_build_ui()
	_connect_signals()
	refresh()
	_initial_refresh = false
	var cards: Array[Control] = []
	for r: Dictionary in _quest_refs:
		var c: Control = r["card"] as Control
		if c != null:
			cards.append(c)
	cards.append(bonus_card)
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


## Refreshes all 3 quest cards and the All-3 bonus card in place.
func refresh() -> void:
	if quest_list == null:
		return
	var d: String = date_override
	back_button.text = tr("BACK")
	if _fish_pill != null:
		_fish_pill.set_amount(_current_fish(), false)
		fish_label = _fish_pill.amount_label
	if fish_label != null:
		fish_label.text = LocaleUtil.format_number(_current_fish())
	title_label.text = tr("QUESTS_TITLE")
	sub_label.text = tr("QUESTS_SUB")
	_update_quest_cards(d)
	_refresh_bonus_card(d)
	_apply_palette()
	AppSettings.apply_accessibility_to_tree(self)
	_refresh_claim_pulses()
	AppSettings.set_accessible_label(back_button, back_button.text)
	AppSettings.set_accessible_label(bonus_button, bonus_button.text)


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
	content.add_theme_constant_override("separation", UiTokens.SP_MD)
	safe_area_container.add_child(content)

	# Top bar.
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

	# Header.
	title_label = _new_label("TitleLabel", HORIZONTAL_ALIGNMENT_CENTER)
	content.add_child(title_label)

	sub_label = _new_label("SubLabel", HORIZONTAL_ALIGNMENT_CENTER)
	sub_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(sub_label)

	# 3 reusable quest card slots (updated in-place on refresh).
	quest_list = VBoxContainer.new()
	quest_list.name = "QuestList"
	quest_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	quest_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	quest_list.add_theme_constant_override("separation", UiTokens.SP_MD)
	content.add_child(quest_list)
	_build_quest_slots()

	# All-3 bonus chest hero card.
	var hero_bonus: _BonusHeroCard = _BonusHeroCard.new()
	hero_bonus.name = "BonusCard"
	hero_bonus.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_child(hero_bonus)
	bonus_card = hero_bonus

	var bbox: VBoxContainer = VBoxContainer.new()
	bbox.add_theme_constant_override("separation", 12)
	bonus_card.add_child(bbox)

	var bhead: HBoxContainer = HBoxContainer.new()
	bhead.alignment = BoxContainer.ALIGNMENT_CENTER
	bhead.add_theme_constant_override("separation", 14)
	bbox.add_child(bhead)

	_bonus_icon = _BonusChestArt.new()
	_bonus_icon.name = "BonusChestIcon"
	_bonus_icon.custom_minimum_size = Vector2(64.0, 58.0)
	_bonus_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bhead.add_child(_bonus_icon)

	bonus_title_label = _new_label("BonusTitle", HORIZONTAL_ALIGNMENT_LEFT)
	bonus_title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bonus_title_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	bhead.add_child(bonus_title_label)

	bonus_progress_label = _new_label("BonusProgress", HORIZONTAL_ALIGNMENT_RIGHT)
	bhead.add_child(bonus_progress_label)

	bonus_button = Button.new()
	bonus_button.name = "BonusButton"
	bonus_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bonus_button.custom_minimum_size = Vector2(0.0, float(UiTokens.BTN_H))
	bonus_button.pressed.connect(_on_claim_bonus_pressed)
	bbox.add_child(bonus_button)


func _build_quest_slots() -> void:
	_quest_refs.clear()
	for idx: int in range(DailyQuestsScript.QUEST_COUNT):
		var card: PanelContainer = PanelContainer.new()
		card.name = "QuestCard_%d" % idx
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		quest_list.add_child(card)

		var row: HBoxContainer = HBoxContainer.new()
		row.add_theme_constant_override("separation", 14)
		card.add_child(row)

		var icon_wrap: PanelContainer = PanelContainer.new()
		icon_wrap.name = "CategoryBadge"
		icon_wrap.custom_minimum_size = Vector2(60.0, 60.0)
		icon_wrap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		icon_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(icon_wrap)

		var icon_view: _QuestArtIcon = _QuestArtIcon.new()
		icon_view.name = "CategoryIcon"
		icon_view.custom_minimum_size = Vector2(44.0, 44.0)
		icon_view.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		icon_view.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		icon_wrap.add_child(icon_view)

		var left: VBoxContainer = VBoxContainer.new()
		left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		left.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		left.add_theme_constant_override("separation", 6)
		row.add_child(left)

		var tier_lbl: Label = _new_label("Tier", HORIZONTAL_ALIGNMENT_LEFT)
		left.add_child(tier_lbl)

		var name_lbl: Label = _new_label("Name", HORIZONTAL_ALIGNMENT_LEFT)
		name_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		left.add_child(name_lbl)

		var prog_row: HBoxContainer = HBoxContainer.new()
		prog_row.add_theme_constant_override("separation", 10)
		left.add_child(prog_row)

		var bar: _QuestBar = _QuestBar.new()
		bar.name = "ProgressBar"
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		bar.custom_minimum_size = Vector2(0.0, 18.0)
		prog_row.add_child(bar)

		var prog_lbl: Label = _new_label("Prog", HORIZONTAL_ALIGNMENT_RIGHT)
		prog_row.add_child(prog_lbl)

		var btn: Button = Button.new()
		btn.name = "Claim_%d" % idx
		btn.custom_minimum_size = Vector2(156.0, float(UiTokens.BTN_H))
		btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		btn.pressed.connect(_on_claim_slot_pressed.bind(idx))
		row.add_child(btn)

		_quest_refs.append({
			"card": card,
			"icon_wrap": icon_wrap,
			"icon_view": icon_view,
			"tier_lbl": tier_lbl,
			"name_lbl": name_lbl,
			"prog_lbl": prog_lbl,
			"bar": bar,
			"btn": btn,
			"quest_id": "",
			"tier": 0,
			"cat": "",
			"ready": false,
			"claimed": false,
		})


func _update_quest_cards(d: String) -> void:
	claim_buttons.clear()
	var quests: Array[Dictionary] = DailyQuestsScript.quests_for(d)
	var animate_bars: bool = (not _initial_refresh) and UiTokens.motion_enabled()
	for i: int in range(_quest_refs.size()):
		var slot: Dictionary = _quest_refs[i]
		var card: PanelContainer = slot["card"] as PanelContainer
		if i >= quests.size():
			card.visible = false
			continue
		card.visible = true
		var q: Dictionary = quests[i]
		var qid: String = str(q["id"])
		var tier: int = int(q["tier"])
		var cat: String = str(q.get("cat", ""))
		var prog: int = int(q["progress"])
		var target: int = int(q["target"])
		var reward: int = int(q["reward"])
		var claimed: bool = bool(q["claimed"])
		var done: bool = prog >= target

		card.name = "QuestCard_" + qid
		var btn: Button = slot["btn"] as Button
		btn.name = "Claim_" + qid
		btn.disabled = (not done) or claimed
		if claimed:
			btn.text = tr("QUEST_CLAIMED")
		elif done:
			btn.text = _format_tr("QUEST_CLAIM_N", reward)
		else:
			btn.text = "+%d" % reward
		claim_buttons[qid] = btn

		var icon_view: _QuestArtIcon = slot["icon_view"] as _QuestArtIcon
		icon_view.set_quest_icon(_quest_art_icon_name(qid, cat), _category_icon_id(cat), _category_color_key(cat))

		var tier_lbl: Label = slot["tier_lbl"] as Label
		tier_lbl.text = tr(DailyQuestsScript.tier_key(tier))

		var name_lbl: Label = slot["name_lbl"] as Label
		name_lbl.text = tr(DailyQuestsScript.title_key(qid))

		var prog_lbl: Label = slot["prog_lbl"] as Label
		prog_lbl.text = "%d / %d" % [prog, target]

		var bar: _QuestBar = slot["bar"] as _QuestBar
		var ratio: float = float(prog) / float(maxi(target, 1))
		bar.set_ratio(ratio, animate_bars)

		slot["quest_id"] = qid
		slot["tier"] = tier
		slot["cat"] = cat
		slot["ready"] = done and not claimed
		slot["claimed"] = claimed
		AppSettings.set_accessible_label(btn, "%s: %s" % [name_lbl.text, btn.text])


func _refresh_bonus_card(d: String) -> void:
	var comp: int = DailyQuestsScript.completed_count(d)
	var st: Dictionary = DailyQuestsScript.state(d)
	var claimed: bool = bool(st.get("bonus_claimed", false))
	var ready: bool = DailyQuestsScript.can_claim_all_bonus(d)
	_bonus_ready = ready
	if _bonus_icon != null:
		_bonus_icon.set_state(claimed, ready)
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
	var is_night: bool = UiTokens.is_night()
	var pos_col: Color = UiTokens.color("positive")
	var surf_alt: Color = UiTokens.color("surface_alt")
	var border_col: Color = UiTokens.color("border")
	var highlight_col: Color = UiTokens.color("highlight")

	UiTheme.apply_screen_backdrop(_background)
	UiTheme.apply_label(title_label, UiTokens.TYPE_TITLE, &"display", "text")
	UiTheme.apply_label(sub_label, UiTokens.TYPE_CAPTION, &"body", "text_muted")
	UiTheme.apply_button(back_button, UiTheme.Variant.SECONDARY, UiTokens.TYPE_H2)

	if _fish_pill != null:
		UiTheme.apply_card(_fish_pill, &"pill")
		if fish_label != null:
			UiTheme.apply_label(fish_label, UiTokens.TYPE_H2, &"bold", "text")

	for r: Dictionary in _quest_refs:
		var card: PanelContainer = r["card"] as PanelContainer
		UiTheme.apply_card(card, &"card")
		var icon_wrap: PanelContainer = r["icon_wrap"] as PanelContainer
		UiTheme.apply_card(icon_wrap, &"inset")
		var icon_view: _QuestArtIcon = r["icon_view"] as _QuestArtIcon
		icon_view.is_night = is_night
		icon_view.queue_redraw()

		var tier: int = int(r["tier"])
		var tier_lbl: Label = r["tier_lbl"] as Label
		UiTheme.apply_label(tier_lbl, UiTokens.TYPE_MICRO, &"bold", "text_muted")
		var tier_col: Color = _blanket_color(1 if tier == 0 else (3 if tier == 1 else 2))
		tier_lbl.add_theme_color_override("font_color", tier_col.darkened(0.32) if not is_night else tier_col)

		var name_lbl: Label = r["name_lbl"] as Label
		UiTheme.apply_label(name_lbl, UiTokens.TYPE_BODY, &"bold", "text")
		var prog_lbl: Label = r["prog_lbl"] as Label
		UiTheme.apply_label(prog_lbl, UiTokens.TYPE_CAPTION, &"bold", "text_muted")

		var bar: _QuestBar = r["bar"] as _QuestBar
		bar.track_color = surf_alt
		bar.fill_color = pos_col
		bar.border_color = border_col
		bar.sheen_color = highlight_col
		bar.queue_redraw()

		var btn: Button = r["btn"] as Button
		var ready: bool = bool(r["ready"])
		UiTheme.apply_button(btn, UiTheme.Variant.ACCENT if ready else UiTheme.Variant.SECONDARY, UiTokens.TYPE_BODY)

	UiTheme.apply_card(bonus_card, &"hero")
	var hero_bonus: _BonusHeroCard = bonus_card as _BonusHeroCard
	if hero_bonus != null:
		var accent_col: Color = UiTokens.color("accent")
		hero_bonus.tint_color = Color(accent_col.r, accent_col.g, accent_col.b, 0.14 if is_night else 0.16)
		hero_bonus.rim_color = highlight_col
		hero_bonus.stitch_color = Color(border_col.r, border_col.g, border_col.b, 0.72)
		hero_bonus.queue_redraw()
	if _bonus_icon != null:
		_bonus_icon.is_night = is_night
		_bonus_icon.glow_color = UiTokens.color("lamp") if is_night else UiTokens.color("accent")
		_bonus_icon.primary_color = UiTokens.color("accent")
		_bonus_icon.secondary_color = UiTokens.color("lamp")
		_bonus_icon.ink_color = UiTokens.color("text")
		_bonus_icon.queue_redraw()
	UiTheme.apply_label(bonus_title_label, UiTokens.TYPE_H2, &"bold", "text")
	UiTheme.apply_label(bonus_progress_label, UiTokens.TYPE_H2, &"bold", "text")
	UiTheme.apply_button(
		bonus_button,
		UiTheme.Variant.ACCENT if _bonus_ready else UiTheme.Variant.SECONDARY,
		UiTokens.TYPE_H2
	)


func _refresh_claim_pulses() -> void:
	for tw: Tween in _pulse_tweens:
		if tw != null and tw.is_valid():
			tw.kill()
	_pulse_tweens.clear()
	for r: Dictionary in _quest_refs:
		var btn: Button = r["btn"] as Button
		btn.modulate = Color.WHITE
	if bonus_button != null:
		bonus_button.modulate = Color.WHITE
	if not UiTokens.motion_enabled() or not is_inside_tree():
		return
	for r: Dictionary in _quest_refs:
		if bool(r["ready"]):
			_start_halo_pulse(r["btn"] as Button)
	if _bonus_ready and bonus_button != null:
		_start_halo_pulse(bonus_button)


func _start_halo_pulse(btn: Button) -> void:
	if btn == null or not is_inside_tree():
		return
	var glow: Color = Color(1.06, 1.04, 0.98, 1.0)
	var tw: Tween = create_tween().set_loops()
	tw.tween_property(btn, "modulate", glow, 1.3).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_property(btn, "modulate", Color.WHITE, 1.3).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_pulse_tweens.append(tw)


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
	for tw: Tween in _pulse_tweens:
		if tw != null and tw.is_valid():
			tw.kill()
	_pulse_tweens.clear()
	for tw: Tween in _stagger_tweens:
		if tw != null and tw.is_valid():
			tw.kill()
	_stagger_tweens.clear()
	if _bonus_icon != null:
		_bonus_icon.stop_animation()


func _quest_art_icon_name(qid: String, cat: String) -> String:
	match qid:
		"pet_cat":
			return "quest_pet_cat"
		"buy_item":
			return "quest_buy_item"
		"big_bed_1":
			return "quest_big_bed"
		"drag_5":
			return "quest_blanket"
		"hintless_1", "hintless_streak_2":
			return "quest_hintless"
		"peak_hintless":
			return "quest_peak"
		"fast_level":
			return "quest_speed"
	match cat:
		"blankets":
			return "quest_blanket"
		"big_bed":
			return "quest_big_bed"
		"perfect":
			return "quest_hintless"
		"peak":
			return "quest_peak"
		"speed":
			return "quest_speed"
		"daily":
			return "calendar"
		"routine":
			return "moon"
		"pajama":
			return "pajama"
		"house":
			return "quest_buy_item"
		"kind":
			return "star"
		_:
			return "quests"


func _category_icon_id(cat: String) -> StringName:
	match cat:
		"levels":
			return &"paw"
		"blankets":
			return &"sparkle"
		"daily":
			return &"calendar"
		"big_bed", "peak":
			return &"star"
		"house":
			return &"house"
		"perfect":
			return &"heart"
		"speed":
			return &"clock"
		"routine":
			return &"moon_star"
		"kind":
			return &"eye"
		"pajama":
			return &"pajama_0"
		_:
			return &"quest"


func _category_color_key(cat: String) -> String:
	match cat:
		"perfect", "levels":
			return "positive"
		"daily", "speed":
			return "info"
		"pajama", "routine":
			return "pajama"
		_:
			return "accent"


func _on_back_pressed() -> void:
	_play_sfx(&"ui_tap")
	_go_back()


func _go_back() -> void:
	var router: Node = _get_autoload("Router")
	if router != null and router.has_method("go_to"):
		router.call("go_to", "main_menu")


func _on_claim_slot_pressed(slot_idx: int) -> void:
	if slot_idx < 0 or slot_idx >= _quest_refs.size():
		return
	var qid: String = str(_quest_refs[slot_idx].get("quest_id", ""))
	if qid.is_empty():
		return
	if DailyQuestsScript.claim(qid, date_override) > 0:
		_play_sfx(&"fish_fly")
		refresh()


func _on_claim_bonus_pressed() -> void:
	if DailyQuestsScript.claim_all_bonus(date_override) > 0:
		_play_sfx(&"cat_unlock")
		refresh()
		if _bonus_icon != null:
			_bonus_icon.play_open_animation()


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


## Hero bonus PanelContainer with warm honey wash, bevel rim and stitched border.
class _BonusHeroCard extends PanelContainer:
	var tint_color: Color = Color(0.95, 0.65, 0.35, 0.16)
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


## Zero-allocation progress bar drawn via UiDraw.draw_progress_bar with smooth fill tween.
class _QuestBar extends Control:
	var ratio: float = 0.0:
		set(value):
			ratio = clampf(value, 0.0, 1.0)
			queue_redraw()
	var track_color: Color = Color("#F6E9D7")
	var fill_color: Color = Color("#7BC47F")
	var border_color: Color = Color("#E2CCB0")
	var sheen_color: Color = Color(1.0, 1.0, 1.0, 0.45)
	var _fill_tween: Tween = null

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _exit_tree() -> void:
		if _fill_tween != null and _fill_tween.is_valid():
			_fill_tween.kill()

	func set_ratio(target: float, animate: bool) -> void:
		var clamped: float = clampf(target, 0.0, 1.0)
		if _fill_tween != null and _fill_tween.is_valid():
			_fill_tween.kill()
		if not animate or not is_inside_tree() or is_equal_approx(ratio, clamped):
			ratio = clamped
			return
		_fill_tween = create_tween()
		_fill_tween.tween_property(self, "ratio", clamped, UiTokens.DUR_PROGRESS).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

	func _draw() -> void:
		var r: Rect2 = Rect2(Vector2.ZERO, size)
		if r.size.x <= 2.0 or r.size.y <= 2.0:
			return
		UiDraw.draw_progress_bar(self, r, ratio, track_color, fill_color, border_color, sheen_color)


## Painted quest row icon via ArtAssets.icon("quest_*") with vector fallback when missing.
class _QuestArtIcon extends Control:
	var is_night: bool = false
	var _art_name: String = "quests"
	var _fallback_id: StringName = &"quest"
	var _color_key: String = "accent"
	var _tex: Texture2D = null

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func set_quest_icon(art_name: String, fallback_id: StringName, color_key: String) -> void:
		_fallback_id = fallback_id
		_color_key = color_key
		if _art_name != art_name or _tex == null:
			_art_name = art_name
			var raw: Texture2D = ArtAssets.icon(art_name)
			_tex = ArtAssets.sized_texture(raw, 96) if raw != null else null
		queue_redraw()

	func _draw() -> void:
		if size.x <= 2.0 or size.y <= 2.0:
			return
		var rect: Rect2 = Rect2(Vector2.ZERO, size)
		if _tex != null:
			var tint: Color = Color(0.96, 0.95, 1.0, 1.0) if is_night else Color.WHITE
			ArtAssets.draw_contain(self, _tex, rect, tint)
			return
		UiIcons.draw_vector(
			self,
			_fallback_id,
			rect,
			UiTokens.color(_color_key),
			UiTokens.color("surface"),
			UiTokens.color("text")
		)


## All-3 bonus chest picture (ArtAssets.kit chest_closed / chest_open) with ready wiggle and open pop.
class _BonusChestArt extends Control:
	var is_night: bool = false
	var glow_color: Color = Color("#F2A65A")
	var primary_color: Color = Color("#F2A65A")
	var secondary_color: Color = Color("#FFD98E")
	var ink_color: Color = Color("#4A3B32")

	var _tex_closed: Texture2D = null
	var _tex_open: Texture2D = null
	var _tex_sparkle: Texture2D = null
	var _ready_pulse: bool = false
	var _show_open_tex: bool = false:
		set(value):
			_show_open_tex = value
			queue_redraw()
	var _wobble_rot: float = 0.0:
		set(value):
			_wobble_rot = value
			queue_redraw()
	var _chest_scale: Vector2 = Vector2.ONE:
		set(value):
			_chest_scale = value
			queue_redraw()
	var _sparkle_t: float = 0.0:
		set(value):
			_sparkle_t = value
			queue_redraw()
	var _anim_tween: Tween = null
	var _idle_tween: Tween = null

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		_prefetch()

	func _exit_tree() -> void:
		stop_animation()

	func _prefetch() -> void:
		var closed_raw: Texture2D = ArtAssets.kit("chest_closed")
		if closed_raw == null:
			closed_raw = ArtAssets.icon("chest")
		_tex_closed = ArtAssets.sized_texture(closed_raw, 128) if closed_raw != null else null
		var open_raw: Texture2D = ArtAssets.kit("chest_open")
		_tex_open = ArtAssets.sized_texture(open_raw, 128) if open_raw != null else null
		var star_raw: Texture2D = ArtAssets.vfx("gold_star")
		_tex_sparkle = ArtAssets.sized_texture(star_raw, 48) if star_raw != null else null

	func stop_animation() -> void:
		if _anim_tween != null and _anim_tween.is_valid():
			_anim_tween.kill()
		_anim_tween = null
		if _idle_tween != null and _idle_tween.is_valid():
			_idle_tween.kill()
		_idle_tween = null

	func set_state(claimed: bool, ready: bool) -> void:
		_ready_pulse = ready and not claimed
		if _anim_tween != null and _anim_tween.is_valid():
			return
		_show_open_tex = claimed
		_sparkle_t = 0.0
		_start_idle_if_needed()
		queue_redraw()

	func _start_idle_if_needed() -> void:
		if _idle_tween != null and _idle_tween.is_valid():
			_idle_tween.kill()
		_idle_tween = null
		_wobble_rot = 0.0
		_chest_scale = Vector2.ONE
		if not _ready_pulse or not UiTokens.motion_enabled() or not is_inside_tree():
			return
		_idle_tween = create_tween().set_loops()
		_idle_tween.tween_interval(1.2)
		_idle_tween.tween_property(self, "_wobble_rot", -0.09, 0.09).set_trans(Tween.TRANS_SINE)
		_idle_tween.tween_property(self, "_wobble_rot", 0.09, 0.10).set_trans(Tween.TRANS_SINE)
		_idle_tween.tween_property(self, "_wobble_rot", -0.05, 0.08).set_trans(Tween.TRANS_SINE)
		_idle_tween.tween_property(self, "_wobble_rot", 0.0, 0.08).set_trans(Tween.TRANS_SINE)

	func play_open_animation() -> void:
		stop_animation()
		_ready_pulse = false
		if not UiTokens.motion_enabled() or not is_inside_tree():
			_show_open_tex = true
			_wobble_rot = 0.0
			_chest_scale = Vector2.ONE
			_sparkle_t = 0.0
			queue_redraw()
			return
		_show_open_tex = false
		_wobble_rot = 0.0
		_chest_scale = Vector2.ONE
		_sparkle_t = 0.0
		_anim_tween = create_tween()
		_anim_tween.tween_property(self, "_wobble_rot", -0.14, 0.07).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		_anim_tween.tween_property(self, "_wobble_rot", 0.14, 0.08).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		_anim_tween.tween_property(self, "_wobble_rot", -0.09, 0.07).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		_anim_tween.tween_property(self, "_wobble_rot", 0.0, 0.06).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		_anim_tween.parallel().tween_property(self, "_chest_scale", Vector2(1.09, 0.89), 0.06).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		_anim_tween.tween_callback(func() -> void:
			_show_open_tex = true
			_chest_scale = Vector2(1.20, 1.20)
		)
		_anim_tween.tween_property(self, "_chest_scale", Vector2.ONE, 0.28).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_anim_tween.parallel().tween_property(self, "_sparkle_t", 1.0, 0.52).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		_anim_tween.tween_callback(func() -> void:
			_sparkle_t = 0.0
		)

	func _draw() -> void:
		if size.x <= 4.0 or size.y <= 4.0:
			return
		var center: Vector2 = size * 0.5
		if _show_open_tex or _ready_pulse or is_night:
			var glow_r: float = minf(size.x, size.y) * 0.54
			var a: float = 0.24 if (_show_open_tex or _ready_pulse) else 0.14
			draw_circle(center, glow_r, Color(glow_color.r, glow_color.g, glow_color.b, a))

		var pivot: Vector2 = Vector2(size.x * 0.5, size.y * 0.80)
		draw_set_transform(pivot, _wobble_rot, _chest_scale)
		var local_rect: Rect2 = Rect2(-pivot + Vector2(2.0, 1.0), Vector2(size.x - 4.0, size.y - 2.0))
		var tex: Texture2D = _tex_open if (_show_open_tex and _tex_open != null) else _tex_closed
		if tex != null:
			var tint: Color = Color(0.96, 0.94, 1.0, 1.0) if is_night else Color.WHITE
			ArtAssets.draw_contain(self, tex, local_rect, tint)
		else:
			UiIcons.draw_vector(self, &"chest", local_rect, primary_color, secondary_color, ink_color)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

		if _sparkle_t > 0.001 and _sparkle_t < 0.999:
			var burst_origin: Vector2 = Vector2(size.x * 0.5, size.y * 0.36)
			var angles: Array[float] = [-2.50, -1.95, -1.57, -1.18, -0.62]
			var max_dist: float = minf(size.x, size.y) * 0.55
			var fade: float = sin(_sparkle_t * PI)
			var star_sz: float = lerpf(8.0, 15.0, fade)
			for i: int in angles.size():
				var ang: float = angles[i]
				var dist: float = max_dist * (0.35 + 0.65 * _sparkle_t) * (0.85 if i % 2 == 1 else 1.0)
				var sp_c: Vector2 = burst_origin + Vector2(cos(ang), sin(ang)) * dist
				var sp_rect: Rect2 = Rect2(sp_c - Vector2(star_sz * 0.5, star_sz * 0.5), Vector2(star_sz, star_sz))
				if _tex_sparkle != null:
					ArtAssets.draw_contain(self, _tex_sparkle, sp_rect, Color(1.0, 0.98, 0.90, fade))
				else:
					UiIcons.draw_vector(self, &"sparkle", sp_rect, Color(glow_color.r, glow_color.g, glow_color.b, fade),
						secondary_color, Color(ink_color.r, ink_color.g, ink_color.b, fade * 0.6))
