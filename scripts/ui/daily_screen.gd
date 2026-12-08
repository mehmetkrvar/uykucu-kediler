class_name DailyScreen
extends Control

## Day 18 / Stage 1 Redesign: the Daily Puzzle screen (design 11.2, 12.1, 17.6).
## Built on the shared design system (UiTokens, UiTheme, UiDraw, UiIcons, FishPill):
## safe area, storybook backdrop, stitched hero card with warm weekday band, true-crescent
## moon with twinkling star, difficulty paws, week strip with breathing today ring,
## sky-tinted streak freeze card, and press-feel pillow buttons.

const SafeAreaContainerScript = preload("res://scripts/ui/safe_area_container.gd")
const FishIconScript = preload("res://scripts/ui/fish_icon.gd")
const PaletteScript = preload("res://scripts/autoload/palette.gd")
const THEME_PATH: String = "res://ui/theme/main_theme.tres"

const TOP_BUTTON_MIN_WIDTH: float = 160.0
const BUY_FISH_ICON_SIZE: Vector2 = Vector2(28.0, 20.0)
const PAW_COUNT: int = 5
const PAW_SIZE: float = 40.0
const WEEK_CIRCLE_SIZE: float = 56.0
const MOON_SIZE: float = 40.0
const SNOWFLAKE_SIZE: float = 36.0
const CHEST_SIZE: Vector2 = Vector2(66.0, 58.0)
const DAY_CHECK_SEC: float = 30.0
const FREEZE_BLANKET_INDEX: int = 3   # sky
const PAW_BLANKET_INDEX: int = 0      # peach
const MOON_BLANKET_INDEX: int = 4     # butter

## Fixed date "YYYY-MM-DD" instead of today (tests). Set before the screen enters the tree.
var date_override: String = ""
## false = do not start DailyPuzzle.prebuild in _ready (tests).
var prebuild_on_ready: bool = true

var safe_area_container: SafeAreaContainerScript
var back_button: Button
var fish_label: Label
var title_label: Label
var info_card: PanelContainer
var weekday_label: Label
var size_label: Label
var tier_label: Label
var paws: Control
var streak_label: Label
var best_label: Label
var moon: Control
var week_circles: Array[Control] = []
var week_labels: Array[Label] = []
var weekly_chest: Control
var freeze_card: PanelContainer
var snowflake: Control
var freeze_label: Label
var freeze_owned_label: Label
var freeze_buy_button: Button
## Day 24 fix: buying a streak freeze (200 fish) asks first.
var freeze_confirm: ConfirmPopup
var freeze_buy_label: Label
var freeze_price_label: Label
var play_button: Button
var solved_box: VBoxContainer
var solved_label: Label
var time_label: Label
var share_button: Button
var toast_pill: PanelContainer
var toast_label: Label

## Date shown ("YYYY-MM-DD"), filled by refresh().
var date: String = ""
var puzzle_number: int = 0
var weekday: int = 1
var board_width: int = 0
var board_height: int = 0
var tier: int = 0
var streak: int = 0
var best: int = 0
var solved_today: bool = false
## True when Play resumes a saved daily board of today.
var is_continue: bool = false
var week_states: Array = []
var free_freeze: bool = true
var freezes_owned: int = 0
## Last text copied by Share (the clipboard is not readable in headless runs).
var last_share_text: String = ""

var _background: ColorRect
var _fish_pill: FishPill
var _weekday_band: PanelContainer
var _buy_fish_icon: FishIconScript
var _buy_row: HBoxContainer
var _info_dot: Control
var _card_line: Control
var _chest_label: Label
var _chest_anim_date: String = ""
var _bottom_section: VBoxContainer
var _toast_layer: Control
var _toast_tween: Tween
var _moon_twinkle_tween: Tween
var _today_pulse_tween: Tween
var _stagger_tweens: Array[Tween] = []
var _day_timer: Timer


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if theme == null and ResourceLoader.exists(THEME_PATH):
		theme = load(THEME_PATH) as Theme
	_build_ui()
	_connect_signals()
	refresh()
	var stagger_targets: Array[Control] = [info_card, freeze_card, _bottom_section]
	_stagger_cards(stagger_targets)
	if prebuild_on_ready:
		DailyPuzzle.prebuild(date)


func _exit_tree() -> void:
	_kill_animations()
	_disconnect_signals()


func _notification(what: int) -> void:
	if not is_node_ready():
		return
	match what:
		NOTIFICATION_TRANSLATION_CHANGED:
			_refresh_texts()
			AppSettings.apply_accessibility_to_tree(self)
		NOTIFICATION_APPLICATION_RESUMED:
			_check_day(true)
		NOTIFICATION_WM_GO_BACK_REQUEST:
			_go_back()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		var vp: Viewport = get_viewport()
		if vp != null:
			vp.set_input_as_handled()
		_go_back()


## Reads everything again from DailyPuzzle / GameState and updates the screen.
func refresh() -> void:
	date = _current_date()
	_refresh_data()
	_refresh_texts()
	_apply_palette()
	AppSettings.apply_accessibility_to_tree(self)
	_start_idle_animations()


# ---------------------------------------------------------------------------
# Building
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
	content.add_theme_constant_override("separation", UiTokens.SP_MD)
	safe_area_container.add_child(content)

	_build_top_bar(content)
	_build_middle(content)
	_build_bottom(content)
	_build_toast()

	freeze_confirm = ConfirmPopup.new()
	freeze_confirm.name = "FreezeConfirm"
	freeze_confirm.visible = false
	freeze_confirm.confirmed.connect(_on_buy_freeze_confirmed)
	add_child(freeze_confirm)

	_day_timer = Timer.new()
	_day_timer.name = "DayCheckTimer"
	_day_timer.wait_time = DAY_CHECK_SEC
	_day_timer.one_shot = false
	_day_timer.autostart = true
	_day_timer.timeout.connect(_on_day_timer)
	add_child(_day_timer)


func _build_top_bar(content: VBoxContainer) -> void:
	var top_bar: HBoxContainer = HBoxContainer.new()
	top_bar.name = "TopBar"
	top_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_bar.add_theme_constant_override("separation", UiTokens.SP_MD)
	content.add_child(top_bar)

	back_button = Button.new()
	back_button.name = "BackButton"
	back_button.custom_minimum_size = Vector2(TOP_BUTTON_MIN_WIDTH, float(UiTokens.BTN_H))
	back_button.pressed.connect(_on_back_pressed)
	top_bar.add_child(back_button)

	var spacer: Control = Control.new()
	spacer.name = "TopSpacer"
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_bar.add_child(spacer)

	_fish_pill = FishPill.new()
	_fish_pill.name = "FishCounter"
	_fish_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_fish_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_bar.add_child(_fish_pill)
	fish_label = _fish_pill.amount_label


func _build_middle(content: VBoxContainer) -> void:
	var middle: VBoxContainer = VBoxContainer.new()
	middle.name = "Middle"
	middle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	middle.size_flags_vertical = Control.SIZE_EXPAND_FILL
	middle.alignment = BoxContainer.ALIGNMENT_CENTER
	middle.add_theme_constant_override("separation", UiTokens.SP_MD)
	content.add_child(middle)

	title_label = _new_label("TitleLabel", HORIZONTAL_ALIGNMENT_CENTER)
	title_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	middle.add_child(title_label)

	# Stitched storybook hero card: weekday band, size + tier, paws, streak, best, week strip.
	var hero_card: _StoryHeroCard = _StoryHeroCard.new()
	hero_card.name = "InfoCard"
	hero_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hero_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	middle.add_child(hero_card)
	info_card = hero_card

	var card_box: VBoxContainer = VBoxContainer.new()
	card_box.name = "CardBox"
	card_box.add_theme_constant_override("separation", 12)
	card_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info_card.add_child(card_box)

	_weekday_band = PanelContainer.new()
	_weekday_band.name = "WeekdayBand"
	_weekday_band.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_weekday_band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card_box.add_child(_weekday_band)

	weekday_label = _new_label("WeekdayLabel", HORIZONTAL_ALIGNMENT_CENTER)
	_weekday_band.add_child(weekday_label)

	var size_row: HBoxContainer = HBoxContainer.new()
	size_row.name = "SizeRow"
	size_row.alignment = BoxContainer.ALIGNMENT_CENTER
	size_row.add_theme_constant_override("separation", UiTokens.SP_MD)
	size_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card_box.add_child(size_row)

	size_label = _new_label("SizeLabel", HORIZONTAL_ALIGNMENT_CENTER)
	size_row.add_child(size_label)
	var dot: _Dot = _Dot.new()
	dot.name = "InfoDot"
	dot.custom_minimum_size = Vector2(10.0, 10.0)
	dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	size_row.add_child(dot)
	_info_dot = dot
	tier_label = _new_label("TierLabel", HORIZONTAL_ALIGNMENT_CENTER)
	size_row.add_child(tier_label)

	var paw_row: _Paws = _Paws.new()
	paw_row.name = "Paws"
	paw_row.custom_minimum_size = Vector2(PAW_SIZE * float(PAW_COUNT) + 12.0 * float(PAW_COUNT - 1), PAW_SIZE)
	paw_row.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	card_box.add_child(paw_row)
	paws = paw_row

	var line: _Line = _Line.new()
	line.name = "CardLine"
	line.custom_minimum_size = Vector2(0.0, 10.0)
	line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card_box.add_child(line)
	_card_line = line

	var streak_row: HBoxContainer = HBoxContainer.new()
	streak_row.name = "StreakRow"
	streak_row.alignment = BoxContainer.ALIGNMENT_CENTER
	streak_row.add_theme_constant_override("separation", 14)
	streak_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card_box.add_child(streak_row)

	var moon_art: _Moon = _Moon.new()
	moon_art.name = "Moon"
	moon_art.custom_minimum_size = Vector2(MOON_SIZE, MOON_SIZE)
	moon_art.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	streak_row.add_child(moon_art)
	moon = moon_art

	streak_label = _new_label("StreakLabel", HORIZONTAL_ALIGNMENT_LEFT)
	streak_row.add_child(streak_label)

	best_label = _new_label("BestLabel", HORIZONTAL_ALIGNMENT_CENTER)
	card_box.add_child(best_label)

	var week_row: HBoxContainer = HBoxContainer.new()
	week_row.name = "WeekStrip"
	week_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	week_row.add_theme_constant_override("separation", UiTokens.SP_XS)
	week_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card_box.add_child(week_row)
	week_circles.clear()
	week_labels.clear()
	for i: int in 7:
		var cell: VBoxContainer = VBoxContainer.new()
		cell.name = "Day%d" % (i + 1)
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cell.add_theme_constant_override("separation", UiTokens.SP_XS)
		cell.mouse_filter = Control.MOUSE_FILTER_IGNORE
		week_row.add_child(cell)
		var circle: _DayCircle = _DayCircle.new()
		circle.name = "Circle"
		circle.custom_minimum_size = Vector2(WEEK_CIRCLE_SIZE, WEEK_CIRCLE_SIZE)
		circle.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		cell.add_child(circle)
		week_circles.append(circle)
		var day_label: Label = _new_label("Label", HORIZONTAL_ALIGNMENT_CENTER)
		cell.add_child(day_label)
		week_labels.append(day_label)

	var chest_cell: VBoxContainer = VBoxContainer.new()
	chest_cell.name = "WeeklyChestCell"
	chest_cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	chest_cell.add_theme_constant_override("separation", UiTokens.SP_XS)
	chest_cell.mouse_filter = Control.MOUSE_FILTER_IGNORE
	week_row.add_child(chest_cell)
	var chest_art: _WeeklyChest = _WeeklyChest.new()
	chest_art.name = "WeeklyChest"
	chest_art.custom_minimum_size = CHEST_SIZE
	chest_art.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	chest_cell.add_child(chest_art)
	weekly_chest = chest_art
	_chest_label = _new_label("ChestLabel", HORIZONTAL_ALIGNMENT_CENTER)
	chest_cell.add_child(_chest_label)

	# Sky-tinted streak freeze card.
	var f_card: _TintedCard = _TintedCard.new()
	f_card.name = "FreezeCard"
	f_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	f_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	middle.add_child(f_card)
	freeze_card = f_card

	var freeze_box: VBoxContainer = VBoxContainer.new()
	freeze_box.name = "FreezeBox"
	freeze_box.add_theme_constant_override("separation", 10)
	freeze_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	freeze_card.add_child(freeze_box)

	var freeze_top: HBoxContainer = HBoxContainer.new()
	freeze_top.name = "FreezeTop"
	freeze_top.add_theme_constant_override("separation", 14)
	freeze_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	freeze_box.add_child(freeze_top)

	var flake: UiIconView = UiIconView.new()
	flake.name = "Snowflake"
	flake.icon_id = &"snowflake"
	flake.primary_key = "info"
	flake.secondary_key = "surface"
	flake.ink_key = "text"
	flake.custom_minimum_size = Vector2(SNOWFLAKE_SIZE, SNOWFLAKE_SIZE)
	flake.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	freeze_top.add_child(flake)
	snowflake = flake

	freeze_label = _new_label("FreezeLabel", HORIZONTAL_ALIGNMENT_LEFT)
	freeze_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	freeze_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	freeze_top.add_child(freeze_label)

	var freeze_bottom: HBoxContainer = HBoxContainer.new()
	freeze_bottom.name = "FreezeBottom"
	freeze_bottom.add_theme_constant_override("separation", 14)
	freeze_bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	freeze_box.add_child(freeze_bottom)

	freeze_owned_label = _new_label("FreezeOwnedLabel", HORIZONTAL_ALIGNMENT_LEFT)
	freeze_owned_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	freeze_owned_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	freeze_bottom.add_child(freeze_owned_label)

	freeze_buy_button = Button.new()
	freeze_buy_button.name = "FreezeBuyButton"
	freeze_buy_button.custom_minimum_size = Vector2(TOP_BUTTON_MIN_WIDTH, float(UiTokens.BTN_H))
	freeze_buy_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	freeze_buy_button.pressed.connect(_on_buy_freeze_pressed)
	freeze_bottom.add_child(freeze_buy_button)

	_buy_row = HBoxContainer.new()
	_buy_row.name = "BuyRow"
	_buy_row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_buy_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_buy_row.add_theme_constant_override("separation", 10)
	_buy_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	freeze_buy_button.add_child(_buy_row)

	freeze_buy_label = _new_label("BuyLabel", HORIZONTAL_ALIGNMENT_CENTER)
	_buy_row.add_child(freeze_buy_label)
	_buy_fish_icon = FishIconScript.new()
	_buy_fish_icon.name = "BuyFishIcon"
	_buy_fish_icon.custom_minimum_size = BUY_FISH_ICON_SIZE
	_buy_fish_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_buy_row.add_child(_buy_fish_icon)
	freeze_price_label = _new_label("PriceLabel", HORIZONTAL_ALIGNMENT_CENTER)
	_buy_row.add_child(freeze_price_label)


func _build_bottom(content: VBoxContainer) -> void:
	_bottom_section = VBoxContainer.new()
	_bottom_section.name = "BottomSection"
	_bottom_section.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_bottom_section.alignment = BoxContainer.ALIGNMENT_END
	_bottom_section.add_theme_constant_override("separation", 14)
	content.add_child(_bottom_section)

	solved_box = VBoxContainer.new()
	solved_box.name = "SolvedBox"
	solved_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	solved_box.add_theme_constant_override("separation", 10)
	_bottom_section.add_child(solved_box)

	solved_label = _new_label("SolvedLabel", HORIZONTAL_ALIGNMENT_CENTER)
	solved_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	solved_box.add_child(solved_label)
	time_label = _new_label("TimeLabel", HORIZONTAL_ALIGNMENT_CENTER)
	time_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	solved_box.add_child(time_label)

	share_button = Button.new()
	share_button.name = "ShareButton"
	share_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	share_button.custom_minimum_size = Vector2(0.0, float(UiTokens.BTN_H))
	share_button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	share_button.pressed.connect(_on_share_pressed)
	solved_box.add_child(share_button)

	play_button = Button.new()
	play_button.name = "PlayButton"
	play_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	play_button.custom_minimum_size = Vector2(0.0, float(UiTokens.BTN_PRIMARY_H))
	play_button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	play_button.pressed.connect(_on_play_pressed)
	_bottom_section.add_child(play_button)


func _build_toast() -> void:
	_toast_layer = Control.new()
	_toast_layer.name = "ToastLayer"
	_toast_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_toast_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_toast_layer)

	toast_pill = PanelContainer.new()
	toast_pill.name = "Toast"
	toast_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toast_pill.visible = false
	_toast_layer.add_child(toast_pill)

	toast_label = _new_label("ToastLabel", HORIZONTAL_ALIGNMENT_CENTER)
	toast_pill.add_child(toast_label)


func _new_label(node_name: String, align: HorizontalAlignment) -> Label:
	var label: Label = Label.new()
	label.name = node_name
	label.horizontal_alignment = align
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


# ---------------------------------------------------------------------------
# Data and texts
# ---------------------------------------------------------------------------

func _current_date() -> String:
	if not date_override.is_empty():
		return date_override
	return DailyPuzzle.today()


func _refresh_data() -> void:
	var sp: Dictionary = DailyPuzzle.spec(date)
	board_width = int(sp.get("width", 0))
	board_height = int(sp.get("height", 0))
	tier = clampi(int(sp.get("tier", 1)), 1, 10)
	weekday = clampi(DailyPuzzle.weekday(date), 1, 7)
	puzzle_number = DailyPuzzle.puzzle_number(date)
	streak = DailyPuzzle.streak_for(date)
	best = DailyPuzzle.best_streak()
	solved_today = DailyPuzzle.is_solved(date)
	is_continue = not solved_today and not DailyPuzzle.load_board(date).is_empty()
	week_states = DailyPuzzle.week_status(date)
	free_freeze = DailyPuzzle.free_freeze_available(date)
	freezes_owned = DailyPuzzle.freezes_owned()

	var paw_art: _Paws = paws as _Paws
	if paw_art != null:
		paw_art.filled = clampi(tier - 2, 0, PAW_COUNT)
	for i: int in week_circles.size():
		var circle: _DayCircle = week_circles[i] as _DayCircle
		if circle == null:
			continue
		circle.state = str(week_states[i]) if i < week_states.size() else "future"
		circle.is_today = (i + 1) == weekday
		circle.queue_redraw()

	var chest_art: _WeeklyChest = weekly_chest as _WeeklyChest
	if chest_art != null:
		var chest_open: bool = _is_weekly_chest_open()
		chest_art.progress_ratio = clampf(float(_weekly_chest_days(chest_open)) / 7.0, 0.0, 1.0)
		if chest_open and _chest_anim_date != date:
			_chest_anim_date = date
			chest_art.play_open_animation()
		else:
			if not chest_open and _chest_anim_date == date:
				_chest_anim_date = ""
			chest_art.set_open_state(chest_open)

	play_button.visible = not solved_today
	solved_box.visible = solved_today
	freeze_owned_label.visible = freezes_owned > 0
	_refresh_buy_button()


func _refresh_buy_button() -> void:
	freeze_buy_button.disabled = GameState.fish < Rewards.FREEZE_PRICE


func _refresh_texts() -> void:
	back_button.text = tr("BACK")
	if _fish_pill != null:
		_fish_pill.set_amount(GameState.fish, false)
		fish_label = _fish_pill.amount_label
	if fish_label != null:
		fish_label.text = LocaleUtil.format_number(GameState.fish)
	title_label.text = _fmt1("DAILY_TITLE_N", puzzle_number)
	weekday_label.text = tr("WEEKDAY_%d" % weekday)
	size_label.text = "%d × %d" % [board_width, board_height]
	tier_label.text = tr("TIER_%d" % tier)
	streak_label.text = _fmt1("DAILY_STREAK", streak)
	best_label.text = _fmt1("DAILY_BEST", best)
	for i: int in week_labels.size():
		week_labels[i].text = tr("WEEKDAY_SHORT_%d" % (i + 1))
	if _chest_label != null:
		_chest_label.text = "%d/7" % _weekly_chest_days(_is_weekly_chest_open())
	freeze_label.text = tr("DAILY_FREEZE_FREE") if free_freeze else tr("DAILY_FREEZE_USED")
	freeze_owned_label.text = _fmt1("DAILY_FREEZE_OWNED", freezes_owned)
	freeze_buy_label.text = tr("DAILY_FREEZE_BUY")
	freeze_price_label.text = str(Rewards.FREEZE_PRICE)
	play_button.text = tr("DAILY_CONTINUE") if is_continue else tr("DAILY_PLAY")
	solved_label.text = tr("DAILY_SOLVED_TODAY")
	var result: Dictionary = DailyPuzzle.result_for(date) if solved_today else {}
	time_label.text = _fmt_time_line(int(result.get("ms", 0)), int(result.get("hints", 0)))
	share_button.text = tr("DAILY_SHARE")
	if toast_pill.visible:
		toast_label.text = tr("DAILY_COPIED")
		_place_toast()
	_fit_buy_button()
	AppSettings.set_accessible_label(back_button, back_button.text)
	AppSettings.set_accessible_label(play_button, play_button.text)
	AppSettings.set_accessible_label(share_button, share_button.text)
	AppSettings.set_accessible_label(freeze_buy_button, "%s %s" % [freeze_buy_label.text, freeze_price_label.text])


func _fit_buy_button() -> void:
	var row_w: float = _buy_row.get_combined_minimum_size().x
	freeze_buy_button.custom_minimum_size = Vector2(maxf(TOP_BUTTON_MIN_WIDTH, row_w + 48.0), float(UiTokens.BTN_H))


func _fmt1(key: String, value: int) -> String:
	var pattern: String = tr(key)
	if pattern.contains("%"):
		return pattern % value
	return "%s %d" % [pattern, value]


func _fmt_time_line(ms: int, hints: int) -> String:
	var pattern: String = tr("DAILY_TODAY_TIME")
	if pattern.contains("%s") and pattern.contains("%d"):
		return pattern % [DailyPuzzle.format_time(ms), hints]
	return "%s  %s" % [pattern, DailyPuzzle.format_time(ms)]


# ---------------------------------------------------------------------------
# Palette & Design System
# ---------------------------------------------------------------------------

func _apply_palette() -> void:
	var is_night: bool = UiTokens.is_night()
	var text_col: Color = UiTokens.color("text")
	var positive_col: Color = UiTokens.color("positive")
	var on_pos_col: Color = UiTokens.color("on_positive")
	var lamp_col: Color = UiTokens.color("lamp")
	var info_col: Color = UiTokens.color("info")
	var border_col: Color = UiTokens.color("border")

	UiTheme.apply_screen_backdrop(_background)

	UiTheme.apply_label(title_label, UiTokens.TYPE_TITLE, &"display", "text")
	UiTheme.apply_label(weekday_label, UiTokens.TYPE_H1, &"display", "text")
	UiTheme.apply_label(size_label, UiTokens.TYPE_H2, &"bold", "text")
	UiTheme.apply_label(tier_label, UiTokens.TYPE_H2, &"bold", "text")
	UiTheme.apply_label(streak_label, UiTokens.TYPE_H2, &"bold", "text")
	UiTheme.apply_label(best_label, UiTokens.TYPE_BODY, &"body", "text_muted")
	UiTheme.apply_label(freeze_label, UiTokens.TYPE_BODY, &"bold", "text")
	UiTheme.apply_label(freeze_owned_label, UiTokens.TYPE_CAPTION, &"body", "text_muted")
	UiTheme.apply_label(freeze_buy_label, UiTokens.TYPE_BODY, &"bold", "text")
	UiTheme.apply_label(freeze_price_label, UiTokens.TYPE_BODY, &"bold", "text")
	UiTheme.apply_label(solved_label, UiTokens.TYPE_H2, &"bold", "text")
	UiTheme.apply_label(time_label, UiTokens.TYPE_BODY, &"body", "text_muted")
	UiTheme.apply_label(toast_label, UiTokens.TYPE_BODY, &"bold", "text")
	for i: int in week_labels.size():
		var is_cur: bool = (i + 1) == weekday
		UiTheme.apply_label(
			week_labels[i],
			UiTokens.TYPE_CAPTION,
			&"bold" if is_cur else &"body",
			"text" if is_cur else "text_muted"
		)
	if _chest_label != null:
		var chest_open_lbl: bool = _is_weekly_chest_open()
		UiTheme.apply_label(
			_chest_label,
			UiTokens.TYPE_CAPTION,
			&"bold",
			"text" if chest_open_lbl else "text_muted"
		)

	if _fish_pill != null:
		UiTheme.apply_card(_fish_pill, &"pill")
		if fish_label != null:
			UiTheme.apply_label(fish_label, UiTokens.TYPE_H2, &"bold", "text")

	UiTheme.apply_card(info_card, &"hero")
	var hero_card: _StoryHeroCard = info_card as _StoryHeroCard
	if hero_card != null:
		var surf: Color = UiTokens.color("surface")
		var surf_alt: Color = UiTokens.color("surface_alt")
		hero_card.top_color = surf
		hero_card.bottom_color = surf.lerp(surf_alt, 0.65)
		hero_card.rim_color = UiTokens.color("highlight")
		hero_card.stitch_color = Color(border_col.r, border_col.g, border_col.b, 0.65 if is_night else 0.78)
		hero_card.queue_redraw()

	UiTheme.apply_card(_weekday_band, &"pill")

	UiTheme.apply_card(freeze_card, &"card")
	var f_card: _TintedCard = freeze_card as _TintedCard
	if f_card != null:
		f_card.tint_color = Color(info_col.r, info_col.g, info_col.b, 0.14 if is_night else 0.12)
		f_card.rim_color = UiTokens.color("highlight")
		f_card.queue_redraw()

	UiTheme.apply_card(toast_pill, &"toast")

	var dot: _Dot = _info_dot as _Dot
	if dot != null:
		dot.color = Color(text_col.r, text_col.g, text_col.b, 0.35)
		dot.queue_redraw()

	var paw_art: _Paws = paws as _Paws
	if paw_art != null:
		var peach: Color = _blanket_color(PAW_BLANKET_INDEX)
		paw_art.fill_color = peach.darkened(0.0 if is_night else 0.06)
		paw_art.highlight_color = peach.lightened(0.25)
		paw_art.empty_color = Color(text_col.r, text_col.g, text_col.b, 0.14)
		paw_art.ink_color = Color(text_col.r, text_col.g, text_col.b, 0.42)
		paw_art.queue_redraw()

	var moon_art: _Moon = moon as _Moon
	if moon_art != null:
		moon_art.moon_color = lamp_col if is_night else _blanket_color(MOON_BLANKET_INDEX).darkened(0.08)
		moon_art.star_color = lamp_col if is_night else UiTokens.color("accent")
		moon_art.ink_color = Color(text_col.r, text_col.g, text_col.b, 0.55)
		moon_art.queue_redraw()

	var line: _Line = _card_line as _Line
	if line != null:
		line.color = Color(border_col.r, border_col.g, border_col.b, 0.55)
		line.queue_redraw()

	if snowflake != null:
		snowflake.queue_redraw()

	var chest_art: _WeeklyChest = weekly_chest as _WeeklyChest
	if chest_art != null:
		chest_art.is_night = is_night
		chest_art.glow_color = lamp_col if is_night else UiTokens.color("accent")
		chest_art.primary_color = UiTokens.color("accent")
		chest_art.secondary_color = lamp_col
		chest_art.ink_color = text_col
		chest_art.queue_redraw()

	var freeze_col: Color = _blanket_color(FREEZE_BLANKET_INDEX)
	for c: Control in week_circles:
		var circle: _DayCircle = c as _DayCircle
		if circle == null:
			continue
		circle.solved_color = positive_col
		circle.mark_color = on_pos_col
		circle.freeze_color = freeze_col
		circle.flake_color = info_col.lightened(0.18) if is_night else info_col.darkened(0.22)
		circle.ink = text_col
		circle.ring_color = lamp_col if is_night else UiTokens.color("accent")
		circle.queue_redraw()

	if _buy_fish_icon != null:
		_buy_fish_icon.queue_redraw()

	UiTheme.apply_button(play_button, UiTheme.Variant.PRIMARY, UiTokens.TYPE_H1)
	UiTheme.apply_button(share_button, UiTheme.Variant.PRIMARY, UiTokens.TYPE_H2)
	UiTheme.apply_button(back_button, UiTheme.Variant.SECONDARY, UiTokens.TYPE_H2)
	UiTheme.apply_button(freeze_buy_button, UiTheme.Variant.SECONDARY, UiTokens.TYPE_BODY)
	_buy_row.modulate = Color(1.0, 1.0, 1.0, 0.45 if freeze_buy_button.disabled else 1.0)


func _blanket_color(idx: int) -> Color:
	var p: Node = get_node_or_null(^"/root/Palette") if is_inside_tree() else null
	if p != null and p.has_method("blanket_color"):
		return p.call("blanket_color", idx) as Color
	return PaletteScript.BLANKETS[posmod(idx, PaletteScript.BLANKETS.size())]


# ---------------------------------------------------------------------------
# Signals and actions
# ---------------------------------------------------------------------------

func _connect_signals() -> void:
	if not GameState.fish_changed.is_connected(_on_fish_changed):
		GameState.fish_changed.connect(_on_fish_changed)
	if not Palette.theme_changed.is_connected(_on_theme_changed):
		Palette.theme_changed.connect(_on_theme_changed)


func _disconnect_signals() -> void:
	if GameState.fish_changed.is_connected(_on_fish_changed):
		GameState.fish_changed.disconnect(_on_fish_changed)
	if Palette.theme_changed.is_connected(_on_theme_changed):
		Palette.theme_changed.disconnect(_on_theme_changed)


func _on_fish_changed(_amount: int) -> void:
	if _fish_pill != null:
		_fish_pill.set_amount(GameState.fish, UiTokens.motion_enabled())
		fish_label = _fish_pill.amount_label
	if not UiTokens.motion_enabled() and fish_label != null:
		fish_label.text = LocaleUtil.format_number(GameState.fish)
	_refresh_buy_button()
	_buy_row.modulate = Color(1.0, 1.0, 1.0, 0.45 if freeze_buy_button.disabled else 1.0)


func _on_theme_changed(_is_night: bool) -> void:
	_apply_palette()
	AppSettings.apply_accessibility_to_tree(self)


func _on_day_timer() -> void:
	_check_day(false)


## The calendar day can change while the screen is open (midnight): show the new puzzle.
func _check_day(always_refresh: bool) -> void:
	var now_date: String = _current_date()
	if now_date != date:
		refresh()
		if prebuild_on_ready:
			DailyPuzzle.prebuild(date)
	elif always_refresh:
		refresh()


func _on_play_pressed() -> void:
	_play_sfx(&"ui_tap")
	if solved_today:
		return
	GameState.daily_date = date
	Router.go_to("game")


func _on_back_pressed() -> void:
	_play_sfx(&"ui_tap")
	_go_back()


func _go_back() -> void:
	if freeze_confirm != null and freeze_confirm.is_visible_in_tree():
		return   # the popup handles back itself (cancel)
	Router.go_to("main_menu")


func _on_share_pressed() -> void:
	_play_sfx(&"ui_tap")
	if not DailyPuzzle.is_solved(date):
		return
	var result: Dictionary = DailyPuzzle.result_for(date)
	var flow: String = str(result.get("flow", ""))
	if flow.is_empty():
		flow = "GGGGG"
	last_share_text = DailyPuzzle.share_text(date, _cat_count(date), int(result.get("ms", 0)),
		int(result.get("hints", 0)), DailyPuzzle.streak_for(date), flow)
	DisplayServer.clipboard_set(last_share_text)
	show_toast(tr("DAILY_COPIED"))


func _cat_count(for_date: String) -> int:
	var level: LevelData = DailyPuzzle.load_level(for_date)
	return level.cats.size() if level != null else 0


func _on_buy_freeze_pressed() -> void:
	_play_sfx(&"ui_tap")
	if GameState.fish < Rewards.FREEZE_PRICE:
		_refresh_buy_button()
		return
	freeze_confirm.open(tr("DAILY_FREEZE_CONFIRM") % LocaleUtil.format_number(Rewards.FREEZE_PRICE), tr("YES"), tr("NO"))


func _on_buy_freeze_confirmed() -> void:
	if GameState.fish < Rewards.FREEZE_PRICE:
		_refresh_buy_button()
		return
	if DailyPuzzle.buy_freeze():
		refresh()


## Short message pill above the bottom buttons; slides and fades in/out (instant with reduce_motion).
func show_toast(text: String) -> void:
	toast_label.text = text
	toast_pill.visible = true
	_place_toast()
	if _toast_tween != null and _toast_tween.is_valid():
		_toast_tween.kill()
	if not is_inside_tree():
		return
	var target_y: float = toast_pill.position.y
	_toast_tween = create_tween()
	if not UiTokens.motion_enabled():
		toast_pill.modulate.a = 1.0
		_toast_tween.tween_interval(UiTokens.TOAST_HOLD)
	else:
		toast_pill.modulate.a = 0.0
		toast_pill.position.y = target_y + 10.0
		_toast_tween.set_parallel(true)
		_toast_tween.tween_property(toast_pill, "modulate:a", 1.0, UiTokens.DUR_TOAST_IN).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		_toast_tween.tween_property(toast_pill, "position:y", target_y, UiTokens.DUR_TOAST_IN).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_toast_tween.chain().tween_interval(UiTokens.TOAST_HOLD)
		_toast_tween.tween_property(toast_pill, "modulate:a", 0.0, UiTokens.DUR_TOAST_OUT).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	_toast_tween.tween_callback(_hide_toast)


func _hide_toast() -> void:
	toast_pill.visible = false


func _place_toast() -> void:
	toast_pill.reset_size()
	var pill_size: Vector2 = toast_pill.get_combined_minimum_size()
	toast_pill.size = pill_size
	var anchor_y: float = size.y * 0.7
	var target: Control = solved_box if solved_box.visible else play_button
	if target != null and target.is_inside_tree() and target.size.y > 0.0:
		anchor_y = target.global_position.y - global_position.y
	toast_pill.position = Vector2(roundf((size.x - pill_size.x) * 0.5), roundf(maxf(0.0, anchor_y - pill_size.y - 18.0)))


func _start_idle_animations() -> void:
	if _moon_twinkle_tween != null and _moon_twinkle_tween.is_valid():
		_moon_twinkle_tween.kill()
	if _today_pulse_tween != null and _today_pulse_tween.is_valid():
		_today_pulse_tween.kill()
	var moon_art: _Moon = moon as _Moon
	if moon_art != null:
		moon_art.twinkle = 1.0
	var today_circle: _DayCircle = null
	for c: Control in week_circles:
		var dc: _DayCircle = c as _DayCircle
		if dc != null:
			dc.ring_pulse = 0.0
			if dc.is_today:
				today_circle = dc
	if not UiTokens.motion_enabled() or not is_inside_tree():
		return
	if moon_art != null:
		_moon_twinkle_tween = create_tween().set_loops()
		_moon_twinkle_tween.tween_property(moon_art, "twinkle", 0.45, 1.7).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		_moon_twinkle_tween.tween_property(moon_art, "twinkle", 1.0, 1.7).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	if today_circle != null:
		_today_pulse_tween = create_tween().set_loops()
		_today_pulse_tween.tween_property(today_circle, "ring_pulse", 1.0, 1.3).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		_today_pulse_tween.tween_property(today_circle, "ring_pulse", 0.0, 1.3).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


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
	if _toast_tween != null and _toast_tween.is_valid():
		_toast_tween.kill()
	if _moon_twinkle_tween != null and _moon_twinkle_tween.is_valid():
		_moon_twinkle_tween.kill()
	if _today_pulse_tween != null and _today_pulse_tween.is_valid():
		_today_pulse_tween.kill()
	for tw: Tween in _stagger_tweens:
		if tw != null and tw.is_valid():
			tw.kill()
	_stagger_tweens.clear()
	var chest_art: _WeeklyChest = weekly_chest as _WeeklyChest
	if chest_art != null:
		chest_art.stop_animation()


func _is_weekly_chest_open() -> bool:
	if solved_today and streak > 0 and streak % 7 == 0:
		return true
	if week_states.size() < 7:
		return false
	var solved_count: int = 0
	for s_v: Variant in week_states:
		var st: String = str(s_v)
		if st == "solved":
			solved_count += 1
		elif st != "freeze":
			return false
	return solved_count > 0


func _weekly_chest_days(chest_open: bool) -> int:
	if chest_open:
		return 7
	return posmod(streak, 7)


func _play_sfx(id: StringName) -> void:
	if not is_inside_tree():
		return
	var audio: Node = get_node_or_null(^"/root/Audio")
	if audio != null and audio.has_method("play_sfx"):
		audio.call("play_sfx", id)


# ---------------------------------------------------------------------------
# Drawn pieces (using UiDraw and UiIcons; no text inside)
# ---------------------------------------------------------------------------

## Hero PanelContainer decorated with a subtle vertical gradient, inner top rim and stitched quilt seam.
class _StoryHeroCard extends PanelContainer:
	var top_color: Color = Color("#FFFBF5")
	var bottom_color: Color = Color("#F6E9D7")
	var rim_color: Color = Color(1.0, 1.0, 1.0, 0.5)
	var stitch_color: Color = Color("#E2CCB0")

	func _draw() -> void:
		if size.x <= 8.0 or size.y <= 8.0:
			return
		var inset_b: float = 3.0 if UiTokens.high_contrast() else 2.0
		var inner: Rect2 = Rect2(Vector2(inset_b, inset_b), Vector2(size.x - inset_b * 2.0, size.y - inset_b * 2.0 - 2.0))
		var r: float = maxf(4.0, float(UiTokens.R_XL) - inset_b)
		UiDraw.draw_gradient_rounded_rect(self, inner, r, top_color, bottom_color)
		UiDraw.draw_inner_rim(self, inner, r, rim_color)
		UiDraw.draw_stitched_border(self, Rect2(Vector2.ZERO, size), float(UiTokens.R_XL), stitch_color, 8.0, 9.0, 6.0, 2.0)


## Secondary PanelContainer with a soft tinted wash and warm top bevel rim.
class _TintedCard extends PanelContainer:
	var tint_color: Color = Color(0.46, 0.71, 0.85, 0.12)
	var rim_color: Color = Color(1.0, 1.0, 1.0, 0.5)

	func _draw() -> void:
		if size.x <= 8.0 or size.y <= 8.0:
			return
		var inset_b: float = 3.0 if UiTokens.high_contrast() else 2.0
		var inner: Rect2 = Rect2(Vector2(inset_b, inset_b), Vector2(size.x - inset_b * 2.0, size.y - inset_b * 2.0))
		var r: float = maxf(4.0, float(UiTokens.R_LG) - inset_b)
		UiDraw.draw_rounded_rect(self, inner, r, tint_color)
		UiDraw.draw_inner_rim(self, inner, r, rim_color)


## Small round dot (separator).
class _Dot extends Control:
	var color: Color = Color(0.5, 0.5, 0.5, 0.4)

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		draw_circle(size * 0.5, minf(size.x, size.y) * 0.3, color)


## Thin soft divider line.
class _Line extends Control:
	var color: Color = Color(0.5, 0.5, 0.5, 0.25)

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var y: float = size.y * 0.5
		var inset: float = size.x * 0.10
		draw_line(Vector2(inset, y), Vector2(size.x - inset, y), color, 2.0, true)


## Five difficulty paws drawn via UiIcons (&"paw"); `filled` of them coloured.
class _Paws extends Control:
	var filled: int = 0:
		set(value):
			filled = clampi(value, 0, 5)
			queue_redraw()
	var fill_color: Color = Color(1.0, 0.7, 0.6)
	var highlight_color: Color = Color(1.0, 0.86, 0.8)
	var empty_color: Color = Color(0.3, 0.2, 0.2, 0.14)
	var ink_color: Color = Color(0.3, 0.2, 0.2, 0.4)

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var count: int = 5
		var s: float = minf(size.y, size.x / float(count))
		var gap: float = (size.x - s * float(count)) / float(maxi(1, count - 1))
		for i: int in count:
			var r: Rect2 = Rect2(Vector2(float(i) * (s + gap), (size.y - s) * 0.5), Vector2(s, s))
			if i < filled:
				UiIcons.draw(self, &"paw", r, fill_color, highlight_color, ink_color)
			else:
				var faint_ink: Color = Color(ink_color.r, ink_color.g, ink_color.b, 0.12)
				UiIcons.draw(self, &"paw", r, empty_color, empty_color, faint_ink)


## True-crescent moon with a gently twinkling star via UiIcons (&"moon_star").
class _Moon extends Control:
	var moon_color: Color = Color(1.0, 0.85, 0.55)
	var star_color: Color = Color(1.0, 0.85, 0.55)
	var ink_color: Color = Color(0.4, 0.3, 0.2, 0.4)
	var twinkle: float = 1.0:
		set(value):
			twinkle = clampf(value, 0.2, 1.2)
			queue_redraw()

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var star_col: Color = Color(star_color.r, star_color.g, star_color.b, clampf(twinkle, 0.35, 1.0))
		UiIcons.draw(self, &"moon_star", Rect2(Vector2.ZERO, size), moon_color, star_col, ink_color)
		if UiIcons.has_picture(&"moon_star"):
			var gl_a: float = clampf((twinkle - 0.45) / 0.55, 0.0, 1.0) * 0.65
			if gl_a > 0.02:
				var gc: Vector2 = Vector2(size.x * 0.72, size.y * 0.26)
				draw_circle(gc, minf(size.x, size.y) * 0.16, Color(star_color.r, star_color.g, star_color.b, gl_a * 0.55))


## Weekly streak chest: ArtAssets.kit("chest_closed"/"chest_open") with wobble-then-open & sparkle pop.
class _WeeklyChest extends Control:
	var is_open: bool = false
	var progress_ratio: float = 0.0:
		set(value):
			progress_ratio = clampf(value, 0.0, 1.0)
			queue_redraw()
	var is_night: bool = false
	var glow_color: Color = Color("#F2A65A")
	var primary_color: Color = Color("#F2A65A")
	var secondary_color: Color = Color("#FFD98E")
	var ink_color: Color = Color("#4A3B32")

	var _tex_closed: Texture2D = null
	var _tex_open: Texture2D = null
	var _tex_sparkle: Texture2D = null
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

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		_prefetch()

	func _exit_tree() -> void:
		stop_animation()

	func _prefetch() -> void:
		var closed_raw: Texture2D = ArtAssets.kit("chest_closed")
		_tex_closed = ArtAssets.sized_texture(closed_raw, 128) if closed_raw != null else null
		var open_raw: Texture2D = ArtAssets.kit("chest_open")
		_tex_open = ArtAssets.sized_texture(open_raw, 128) if open_raw != null else null
		var star_raw: Texture2D = ArtAssets.vfx("gold_star")
		_tex_sparkle = ArtAssets.sized_texture(star_raw, 48) if star_raw != null else null

	func stop_animation() -> void:
		if _anim_tween != null and _anim_tween.is_valid():
			_anim_tween.kill()
		_anim_tween = null

	func set_open_state(opened: bool) -> void:
		stop_animation()
		is_open = opened
		_show_open_tex = opened
		_wobble_rot = 0.0
		_chest_scale = Vector2.ONE
		_sparkle_t = 0.0
		queue_redraw()

	func play_open_animation() -> void:
		stop_animation()
		is_open = true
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
		# 1) Playful wobble + anticipation squash before popping open.
		_anim_tween.tween_property(self, "_wobble_rot", -0.15, 0.07).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		_anim_tween.tween_property(self, "_wobble_rot", 0.15, 0.08).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		_anim_tween.tween_property(self, "_wobble_rot", -0.10, 0.07).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		_anim_tween.tween_property(self, "_wobble_rot", 0.07, 0.06).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		_anim_tween.tween_property(self, "_wobble_rot", 0.0, 0.07).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		_anim_tween.parallel().tween_property(self, "_chest_scale", Vector2(1.10, 0.88), 0.07).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		# 2) Swap to chest_open with spring pop + sparkle burst.
		_anim_tween.tween_callback(func() -> void:
			_show_open_tex = true
			_chest_scale = Vector2(1.22, 1.22)
		)
		_anim_tween.tween_property(self, "_chest_scale", Vector2.ONE, 0.30).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_anim_tween.parallel().tween_property(self, "_sparkle_t", 1.0, 0.55).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		_anim_tween.tween_callback(func() -> void:
			_sparkle_t = 0.0
		)

	func _draw() -> void:
		if size.x <= 4.0 or size.y <= 4.0:
			return
		var center: Vector2 = size * 0.5
		var glow_r: float = minf(size.x, size.y) * 0.54
		if _show_open_tex or progress_ratio >= 0.80 or is_night:
			var base_a: float = 0.24 if _show_open_tex else (0.14 if is_night else 0.12)
			draw_circle(center, glow_r, Color(glow_color.r, glow_color.g, glow_color.b, base_a))
			if _show_open_tex:
				draw_circle(center, glow_r * 0.68, Color(glow_color.r, glow_color.g, glow_color.b, base_a * 0.7))

		var pivot: Vector2 = Vector2(size.x * 0.5, size.y * 0.80)
		draw_set_transform(pivot, _wobble_rot, _chest_scale)
		var local_rect: Rect2 = Rect2(-pivot + Vector2(2.0, 1.0), Vector2(size.x - 4.0, size.y - 2.0))
		var tex: Texture2D = _tex_open if _show_open_tex else _tex_closed
		if tex != null:
			var tint: Color = Color(0.96, 0.94, 1.0, 1.0) if is_night else Color.WHITE
			ArtAssets.draw_contain(self, tex, local_rect, tint)
		else:
			UiIcons.draw_vector(self, &"chest", local_rect, primary_color, secondary_color, ink_color)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

		# Sparkle pop burst around the opened chest lid.
		if _sparkle_t > 0.001 and _sparkle_t < 0.999:
			var burst_origin: Vector2 = Vector2(size.x * 0.5, size.y * 0.36)
			var angles: Array[float] = [-2.55, -2.05, -1.57, -1.08, -0.58]
			var max_dist: float = minf(size.x, size.y) * 0.56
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


## One day of the week strip: filled (solved), snowflake (freeze), faint (missed / future), breathing ring (today).
class _DayCircle extends Control:
	var state: String = "future"
	var is_today: bool = false
	var solved_color: Color = Color(0.48, 0.77, 0.5)
	var mark_color: Color = Color(0.14, 0.23, 0.15)
	var freeze_color: Color = Color(0.63, 0.82, 0.92)
	var flake_color: Color = Color(0.4, 0.6, 0.8)
	var ink: Color = Color(0.3, 0.23, 0.2)
	var ring_color: Color = Color(0.95, 0.65, 0.35)
	var ring_pulse: float = 0.0:
		set(value):
			ring_pulse = value
			queue_redraw()

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var s: float = minf(size.x, size.y)
		var c: Vector2 = size * 0.5
		var ring_w: float = maxf(2.0, s * 0.06)
		var r: float = s * 0.5 - ring_w * 1.9
		var icon_r: Rect2 = Rect2(c - Vector2(r * 0.62, r * 0.62), Vector2(r * 1.24, r * 1.24))
		match state:
			"solved":
				draw_circle(c, r, solved_color)
				UiIcons.draw(self, &"check", icon_r, mark_color, mark_color, mark_color)
			"freeze":
				draw_circle(c, r, Color(freeze_color.r, freeze_color.g, freeze_color.b, 0.55))
				UiIcons.draw(self, &"snowflake", icon_r, flake_color, freeze_color, flake_color)
			"today":
				draw_circle(c, r, Color(ring_color.r, ring_color.g, ring_color.b, 0.14))
			"missed":
				draw_circle(c, r, Color(ink.r, ink.g, ink.b, 0.10))
				draw_line(c - Vector2(r * 0.3, 0.0), c + Vector2(r * 0.3, 0.0), Color(ink.r, ink.g, ink.b, 0.28),
					maxf(1.5, r * 0.1), true)
			_:
				draw_arc(c, r - 1.0, 0.0, TAU, 40, Color(ink.r, ink.g, ink.b, 0.22), 2.0, true)
		if is_today:
			if ring_pulse > 0.01:
				var halo_col: Color = Color(ring_color.r, ring_color.g, ring_color.b, 0.28 * (1.0 - ring_pulse * 0.5))
				draw_arc(c, r + ring_w * (0.9 + ring_pulse * 1.1), 0.0, TAU, 48, halo_col, ring_w * 0.9, true)
			draw_arc(c, r + ring_w * 0.9, 0.0, TAU, 48, ring_color, ring_w, true)
