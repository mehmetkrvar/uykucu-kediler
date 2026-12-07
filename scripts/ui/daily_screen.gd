class_name DailyScreen
extends Control

## Day 18: the Daily Puzzle screen (design 11.2, 12.1, 17.6). Built in code like MainMenu: safe area,
## Palette colours (day / night), reduce_motion, rounded paper cards, all text from strings.csv.
## Shows today's puzzle (weekday, board size, tier, difficulty paws), the streak with a small moon,
## the week strip, the streak freeze row and the main button: Play / Continue, or when today is solved
## the solved line, today's time and a Share button (copies DailyPuzzle.share_text to the clipboard).
## The moon, paws, snowflake and week circles are drawn in code and never contain text.

const SafeAreaContainerScript = preload("res://scripts/ui/safe_area_container.gd")
const FishIconScript = preload("res://scripts/ui/fish_icon.gd")
const THEME_PATH: String = "res://ui/theme/main_theme.tres"

const BUTTON_CORNER_RADIUS: int = 28
const CARD_CORNER_RADIUS: int = 32
const PILL_CORNER_RADIUS: int = 28
const CORNER_DETAIL: int = 12
const MIN_BUTTON_HEIGHT: float = 96.0
const MAIN_BUTTON_HEIGHT: float = 112.0
const TOP_BUTTON_MIN_WIDTH: float = 160.0
const MAIN_FONT_SIZE: int = 36
const SECONDARY_FONT_SIZE: int = 28
const TITLE_FONT_SIZE: int = 44
const WEEKDAY_FONT_SIZE: int = 36
const INFO_FONT_SIZE: int = 28
const STREAK_FONT_SIZE: int = 30
const SMALL_FONT_SIZE: int = 24
const WEEK_LABEL_FONT_SIZE: int = 22
const FISH_FONT_SIZE: int = 30
const FISH_ICON_SIZE: Vector2 = Vector2(30.0, 22.0)
const BUY_FISH_ICON_SIZE: Vector2 = Vector2(28.0, 20.0)
const PAW_COUNT: int = 5
const PAW_SIZE: float = 40.0
const WEEK_CIRCLE_SIZE: float = 56.0
const MOON_SIZE: float = 38.0
const SNOWFLAKE_SIZE: float = 36.0
const DAY_CHECK_SEC: float = 30.0
const TOAST_SEC: float = 1.6
const PRESS_SCALE: float = 0.96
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
var _fish_counter: PanelContainer
var _fish_badge: FishIconScript
var _buy_fish_icon: FishIconScript
var _buy_row: HBoxContainer
var _info_dot: Control
var _toast_layer: Control
var _toast_tween: Tween
var _press_tweens: Dictionary = {}
var _day_timer: Timer


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if theme == null and ResourceLoader.exists(THEME_PATH):
		theme = load(THEME_PATH) as Theme
	_build_ui()
	_connect_signals()
	refresh()
	if prebuild_on_ready:
		DailyPuzzle.prebuild(date)


func _exit_tree() -> void:
	_disconnect_signals()


func _notification(what: int) -> void:
	if not is_node_ready():
		return
	match what:
		NOTIFICATION_TRANSLATION_CHANGED:
			_refresh_texts()
		NOTIFICATION_APPLICATION_RESUMED:
			_check_day(true)
		NOTIFICATION_WM_GO_BACK_REQUEST:
			_go_back()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_go_back()


## Reads everything again from DailyPuzzle / GameState and updates the screen.
func refresh() -> void:
	date = _current_date()
	_refresh_data()
	_refresh_texts()
	_apply_palette()
	AppSettings.apply_accessibility_to_tree(self)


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
	content.add_theme_constant_override("separation", 20)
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
	top_bar.add_theme_constant_override("separation", 16)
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

	_fish_counter = PanelContainer.new()
	_fish_counter.name = "FishCounter"
	_fish_counter.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_fish_counter.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_bar.add_child(_fish_counter)

	var fish_row: HBoxContainer = HBoxContainer.new()
	fish_row.name = "FishRow"
	fish_row.alignment = BoxContainer.ALIGNMENT_CENTER
	fish_row.add_theme_constant_override("separation", 12)
	fish_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fish_counter.add_child(fish_row)

	_fish_badge = FishIconScript.new()
	_fish_badge.name = "FishBadge"
	_fish_badge.custom_minimum_size = FISH_ICON_SIZE
	_fish_badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	fish_row.add_child(_fish_badge)

	fish_label = Label.new()
	fish_label.name = "FishLabel"
	fish_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	fish_label.add_theme_font_size_override("font_size", FISH_FONT_SIZE)
	fish_row.add_child(fish_label)


func _build_middle(content: VBoxContainer) -> void:
	var middle: VBoxContainer = VBoxContainer.new()
	middle.name = "Middle"
	middle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	middle.size_flags_vertical = Control.SIZE_EXPAND_FILL
	middle.alignment = BoxContainer.ALIGNMENT_CENTER
	middle.add_theme_constant_override("separation", 20)
	content.add_child(middle)

	title_label = _make_label("TitleLabel", TITLE_FONT_SIZE, HORIZONTAL_ALIGNMENT_CENTER)
	title_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	middle.add_child(title_label)

	# Paper card: weekday, size + tier, paws, streak, best, week strip.
	info_card = PanelContainer.new()
	info_card.name = "InfoCard"
	info_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	middle.add_child(info_card)

	var card_box: VBoxContainer = VBoxContainer.new()
	card_box.name = "CardBox"
	card_box.add_theme_constant_override("separation", 12)
	card_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info_card.add_child(card_box)

	weekday_label = _make_label("WeekdayLabel", WEEKDAY_FONT_SIZE, HORIZONTAL_ALIGNMENT_CENTER)
	card_box.add_child(weekday_label)

	var size_row: HBoxContainer = HBoxContainer.new()
	size_row.name = "SizeRow"
	size_row.alignment = BoxContainer.ALIGNMENT_CENTER
	size_row.add_theme_constant_override("separation", 18)
	size_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card_box.add_child(size_row)

	size_label = _make_label("SizeLabel", INFO_FONT_SIZE, HORIZONTAL_ALIGNMENT_CENTER)
	size_row.add_child(size_label)
	var dot: _Dot = _Dot.new()
	dot.name = "InfoDot"
	dot.custom_minimum_size = Vector2(10.0, 10.0)
	dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	size_row.add_child(dot)
	_info_dot = dot
	tier_label = _make_label("TierLabel", INFO_FONT_SIZE, HORIZONTAL_ALIGNMENT_CENTER)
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

	streak_label = _make_label("StreakLabel", STREAK_FONT_SIZE, HORIZONTAL_ALIGNMENT_LEFT)
	streak_row.add_child(streak_label)

	best_label = _make_label("BestLabel", SMALL_FONT_SIZE, HORIZONTAL_ALIGNMENT_CENTER)
	card_box.add_child(best_label)

	var week_row: HBoxContainer = HBoxContainer.new()
	week_row.name = "WeekStrip"
	week_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	week_row.add_theme_constant_override("separation", 4)
	week_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card_box.add_child(week_row)
	week_circles.clear()
	week_labels.clear()
	for i: int in 7:
		var cell: VBoxContainer = VBoxContainer.new()
		cell.name = "Day%d" % (i + 1)
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cell.add_theme_constant_override("separation", 4)
		cell.mouse_filter = Control.MOUSE_FILTER_IGNORE
		week_row.add_child(cell)
		var circle: _DayCircle = _DayCircle.new()
		circle.name = "Circle"
		circle.custom_minimum_size = Vector2(WEEK_CIRCLE_SIZE, WEEK_CIRCLE_SIZE)
		circle.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		cell.add_child(circle)
		week_circles.append(circle)
		var day_label: Label = _make_label("Label", WEEK_LABEL_FONT_SIZE, HORIZONTAL_ALIGNMENT_CENTER)
		cell.add_child(day_label)
		week_labels.append(day_label)

	# Streak freeze card.
	freeze_card = PanelContainer.new()
	freeze_card.name = "FreezeCard"
	freeze_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	freeze_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	middle.add_child(freeze_card)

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

	var flake: _Snowflake = _Snowflake.new()
	flake.name = "Snowflake"
	flake.custom_minimum_size = Vector2(SNOWFLAKE_SIZE, SNOWFLAKE_SIZE)
	flake.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	freeze_top.add_child(flake)
	snowflake = flake

	freeze_label = _make_label("FreezeLabel", SMALL_FONT_SIZE, HORIZONTAL_ALIGNMENT_LEFT)
	freeze_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	freeze_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	freeze_top.add_child(freeze_label)

	var freeze_bottom: HBoxContainer = HBoxContainer.new()
	freeze_bottom.name = "FreezeBottom"
	freeze_bottom.add_theme_constant_override("separation", 14)
	freeze_bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	freeze_box.add_child(freeze_bottom)

	freeze_owned_label = _make_label("FreezeOwnedLabel", SMALL_FONT_SIZE, HORIZONTAL_ALIGNMENT_LEFT)
	freeze_owned_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	freeze_owned_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	freeze_bottom.add_child(freeze_owned_label)

	freeze_buy_button = Button.new()
	freeze_buy_button.name = "FreezeBuyButton"
	freeze_buy_button.custom_minimum_size = Vector2(TOP_BUTTON_MIN_WIDTH, MIN_BUTTON_HEIGHT)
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

	freeze_buy_label = _make_label("BuyLabel", SMALL_FONT_SIZE, HORIZONTAL_ALIGNMENT_CENTER)
	_buy_row.add_child(freeze_buy_label)
	_buy_fish_icon = FishIconScript.new()
	_buy_fish_icon.name = "BuyFishIcon"
	_buy_fish_icon.custom_minimum_size = BUY_FISH_ICON_SIZE
	_buy_fish_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_buy_row.add_child(_buy_fish_icon)
	freeze_price_label = _make_label("PriceLabel", SMALL_FONT_SIZE, HORIZONTAL_ALIGNMENT_CENTER)
	_buy_row.add_child(freeze_price_label)


func _build_bottom(content: VBoxContainer) -> void:
	var bottom: VBoxContainer = VBoxContainer.new()
	bottom.name = "BottomSection"
	bottom.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bottom.alignment = BoxContainer.ALIGNMENT_END
	bottom.add_theme_constant_override("separation", 14)
	content.add_child(bottom)

	solved_box = VBoxContainer.new()
	solved_box.name = "SolvedBox"
	solved_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	solved_box.add_theme_constant_override("separation", 10)
	bottom.add_child(solved_box)

	solved_label = _make_label("SolvedLabel", SECONDARY_FONT_SIZE, HORIZONTAL_ALIGNMENT_CENTER)
	solved_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	solved_box.add_child(solved_label)
	time_label = _make_label("TimeLabel", SMALL_FONT_SIZE, HORIZONTAL_ALIGNMENT_CENTER)
	time_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	solved_box.add_child(time_label)

	share_button = Button.new()
	share_button.name = "ShareButton"
	share_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	share_button.custom_minimum_size = Vector2(0.0, MIN_BUTTON_HEIGHT)
	share_button.add_theme_font_size_override("font_size", SECONDARY_FONT_SIZE)
	share_button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	share_button.pressed.connect(_on_share_pressed)
	_wire_press_scale(share_button)
	solved_box.add_child(share_button)

	play_button = Button.new()
	play_button.name = "PlayButton"
	play_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	play_button.custom_minimum_size = Vector2(0.0, MAIN_BUTTON_HEIGHT)
	play_button.add_theme_font_size_override("font_size", MAIN_FONT_SIZE)
	play_button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	play_button.pressed.connect(_on_play_pressed)
	_wire_press_scale(play_button)
	bottom.add_child(play_button)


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

	toast_label = _make_label("ToastLabel", SMALL_FONT_SIZE, HORIZONTAL_ALIGNMENT_CENTER)
	toast_pill.add_child(toast_label)


func _make_label(node_name: String, font_size: int, align: HorizontalAlignment) -> Label:
	var label: Label = Label.new()
	label.name = node_name
	label.horizontal_alignment = align
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", font_size)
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

	play_button.visible = not solved_today
	solved_box.visible = solved_today
	freeze_owned_label.visible = freezes_owned > 0
	_refresh_buy_button()


func _refresh_buy_button() -> void:
	freeze_buy_button.disabled = GameState.fish < Rewards.FREEZE_PRICE


func _refresh_texts() -> void:
	back_button.text = tr("BACK")
	fish_label.text = LocaleUtil.format_number(GameState.fish)
	title_label.text = _fmt1("DAILY_TITLE_N", puzzle_number)
	weekday_label.text = tr("WEEKDAY_%d" % weekday)
	size_label.text = "%d × %d" % [board_width, board_height]
	tier_label.text = tr("TIER_%d" % tier)
	streak_label.text = _fmt1("DAILY_STREAK", streak)
	best_label.text = _fmt1("DAILY_BEST", best)
	for i: int in week_labels.size():
		week_labels[i].text = tr("WEEKDAY_SHORT_%d" % (i + 1))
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


func _fit_buy_button() -> void:
	# The button's look comes from its own stylebox; the label row inside sets the width.
	var row_w: float = _buy_row.get_combined_minimum_size().x
	freeze_buy_button.custom_minimum_size = Vector2(maxf(TOP_BUTTON_MIN_WIDTH, row_w + 48.0), MIN_BUTTON_HEIGHT)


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
# Palette
# ---------------------------------------------------------------------------

func _apply_palette() -> void:
	var is_night: bool = Palette.is_night()
	var bg_col: Color = Palette.color("bg")
	var text_col: Color = Palette.color("text")
	var grid_col: Color = Palette.color("grid")
	var positive_col: Color = Palette.color("positive")
	var lamp_col: Color = Palette.color("lamp")
	var border_col: Color = grid_col.lightened(0.14) if is_night else grid_col.darkened(0.08)
	var shadow_col: Color = Color(0.0, 0.0, 0.0, 0.28) if is_night else Color(text_col.r, text_col.g, text_col.b, 0.14)
	var soft_text: Color = Color(text_col.r, text_col.g, text_col.b, 0.78)
	var faint_text: Color = Color(text_col.r, text_col.g, text_col.b, 0.55)

	_background.color = bg_col
	var main_labels: Array[Label] = [fish_label, title_label, weekday_label, size_label, tier_label, streak_label,
		freeze_label, solved_label, toast_label, freeze_buy_label, freeze_price_label]
	for label: Label in main_labels:
		label.add_theme_color_override("font_color", text_col)
	var soft_labels: Array[Label] = [best_label, freeze_owned_label, time_label]
	for label: Label in soft_labels:
		label.add_theme_color_override("font_color", soft_text)
	for i: int in week_labels.size():
		week_labels[i].add_theme_color_override("font_color", text_col if (i + 1) == weekday else faint_text)

	var pill: StyleBoxFlat = _make_rounded_box(grid_col, PILL_CORNER_RADIUS, border_col, 2, shadow_col, 6, Vector2(0.0, 3.0))
	pill.content_margin_left = 22.0
	pill.content_margin_right = 24.0
	pill.content_margin_top = 14.0
	pill.content_margin_bottom = 14.0
	_fish_counter.add_theme_stylebox_override("panel", pill)

	var card: StyleBoxFlat = _make_rounded_box(grid_col, CARD_CORNER_RADIUS, border_col, 2, shadow_col, 10, Vector2(0.0, 4.0))
	_set_box_margins(card, 22.0, 20.0)
	info_card.add_theme_stylebox_override("panel", card)

	var freeze_fill: Color = bg_col.lerp(grid_col, 0.55)
	var freeze_box: StyleBoxFlat = _make_rounded_box(freeze_fill, PILL_CORNER_RADIUS, border_col, 2, shadow_col, 6, Vector2(0.0, 3.0))
	_set_box_margins(freeze_box, 20.0, 16.0)
	freeze_card.add_theme_stylebox_override("panel", freeze_box)

	var toast_box: StyleBoxFlat = _make_rounded_box(grid_col.lerp(bg_col, 0.2), PILL_CORNER_RADIUS, border_col, 2,
		shadow_col, 10, Vector2(0.0, 4.0))
	_set_box_margins(toast_box, 28.0, 14.0)
	toast_pill.add_theme_stylebox_override("panel", toast_box)

	var ink: Color = Color(text_col.r, text_col.g, text_col.b, 0.5 if is_night else 0.4)
	var dot: _Dot = _info_dot as _Dot
	if dot != null:
		dot.color = Color(text_col.r, text_col.g, text_col.b, 0.35)
		dot.queue_redraw()
	var paw_art: _Paws = paws as _Paws
	if paw_art != null:
		paw_art.fill_color = Palette.blanket_color(PAW_BLANKET_INDEX).darkened(0.0 if is_night else 0.06)
		paw_art.empty_color = Color(text_col.r, text_col.g, text_col.b, 0.13)
		paw_art.queue_redraw()
	var moon_art: _Moon = moon as _Moon
	if moon_art != null:
		moon_art.moon_color = lamp_col if is_night else Palette.blanket_color(MOON_BLANKET_INDEX).darkened(0.08)
		moon_art.cut_color = grid_col
		moon_art.star_color = Color(lamp_col.r, lamp_col.g, lamp_col.b, 0.9) if is_night else ink
		moon_art.queue_redraw()
	var line: _Line = info_card.find_child("CardLine", true, false) as _Line
	if line != null:
		line.color = Color(text_col.r, text_col.g, text_col.b, 0.12)
		line.queue_redraw()
	var freeze_col: Color = Palette.blanket_color(FREEZE_BLANKET_INDEX)
	var flake: _Snowflake = snowflake as _Snowflake
	if flake != null:
		flake.color = freeze_col.darkened(0.05 if is_night else 0.25)
		flake.queue_redraw()
	for c: Control in week_circles:
		var circle: _DayCircle = c as _DayCircle
		if circle == null:
			continue
		circle.solved_color = positive_col
		circle.mark_color = grid_col.lightened(0.5) if is_night else bg_col
		circle.freeze_color = freeze_col
		circle.flake_color = freeze_col.darkened(0.05 if is_night else 0.3)
		circle.ink = text_col
		circle.ring_color = lamp_col if is_night else Color(text_col.r, text_col.g, text_col.b, 0.6)
		circle.queue_redraw()

	if _fish_badge != null:
		_fish_badge.queue_redraw()
	if _buy_fish_icon != null:
		_buy_fish_icon.queue_redraw()

	var main_text: Color = bg_col if is_night else text_col
	_apply_button_palette(play_button, positive_col, positive_col.darkened(0.12), main_text, shadow_col, 28.0)
	_apply_button_palette(share_button, positive_col, positive_col.darkened(0.12), main_text, shadow_col, 24.0)
	_apply_button_palette(back_button, grid_col, border_col, text_col, shadow_col, 24.0)
	var buy_fill: Color = bg_col.lerp(grid_col, 0.25) if is_night else bg_col
	_apply_button_palette(freeze_buy_button, buy_fill, border_col, text_col, shadow_col, 20.0)
	var buy_alpha: float = 0.45 if freeze_buy_button.disabled else 1.0
	_buy_row.modulate = Color(1.0, 1.0, 1.0, buy_alpha)


func _apply_button_palette(button: Button, fill: Color, border: Color, label_color: Color, shadow_color: Color,
		margin_x: float) -> void:
	var normal_box: StyleBoxFlat = _make_rounded_box(fill, BUTTON_CORNER_RADIUS, border, 2, shadow_color, 8, Vector2(0.0, 4.0))
	_set_box_margins(normal_box, margin_x, 18.0)
	var hover_box: StyleBoxFlat = _make_rounded_box(fill.lightened(0.05), BUTTON_CORNER_RADIUS, border.darkened(0.05), 2,
		shadow_color, 10, Vector2(0.0, 5.0))
	_set_box_margins(hover_box, margin_x, 18.0)
	var pressed_box: StyleBoxFlat = _make_rounded_box(fill.darkened(0.08), BUTTON_CORNER_RADIUS, border.darkened(0.10), 2,
		shadow_color, 3, Vector2(0.0, 1.0))
	_set_box_margins(pressed_box, margin_x, 18.0)
	var disabled_box: StyleBoxFlat = _make_rounded_box(Color(fill.r, fill.g, fill.b, 0.65), BUTTON_CORNER_RADIUS,
		Color(border.r, border.g, border.b, 0.65), 2, Color(0.0, 0.0, 0.0, 0.0), 0, Vector2.ZERO)
	_set_box_margins(disabled_box, margin_x, 18.0)
	button.add_theme_stylebox_override("normal", normal_box)
	button.add_theme_stylebox_override("hover", hover_box)
	button.add_theme_stylebox_override("pressed", pressed_box)
	button.add_theme_stylebox_override("hover_pressed", pressed_box.duplicate() as StyleBoxFlat)
	button.add_theme_stylebox_override("disabled", disabled_box)
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	var pressed_text: Color = label_color.darkened(0.10)
	var disabled_text: Color = Color(label_color.r, label_color.g, label_color.b, 0.45)
	button.add_theme_color_override("font_color", label_color)
	button.add_theme_color_override("font_hover_color", label_color)
	button.add_theme_color_override("font_pressed_color", pressed_text)
	button.add_theme_color_override("font_hover_pressed_color", pressed_text)
	button.add_theme_color_override("font_focus_color", label_color)
	button.add_theme_color_override("font_disabled_color", disabled_text)


func _make_rounded_box(fill: Color, radius: int, border: Color, border_width: int, shadow: Color, shadow_size: int,
		shadow_offset: Vector2) -> StyleBoxFlat:
	var box: StyleBoxFlat = StyleBoxFlat.new()
	box.bg_color = fill
	box.set_corner_radius_all(radius)
	box.corner_detail = CORNER_DETAIL
	box.anti_aliasing = true
	box.anti_aliasing_size = 1.0
	box.set_border_width_all(border_width)
	box.border_color = border
	box.shadow_color = shadow
	box.shadow_size = shadow_size
	box.shadow_offset = shadow_offset
	return box


func _set_box_margins(box: StyleBoxFlat, margin_x: float, margin_y: float) -> void:
	box.content_margin_left = margin_x
	box.content_margin_top = margin_y
	box.content_margin_right = margin_x
	box.content_margin_bottom = margin_y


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
	fish_label.text = LocaleUtil.format_number(GameState.fish)
	_refresh_buy_button()
	_buy_row.modulate = Color(1.0, 1.0, 1.0, 0.45 if freeze_buy_button.disabled else 1.0)


func _on_theme_changed(_is_night: bool) -> void:
	_apply_palette()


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


## Short message pill above the bottom buttons; fades in and out (instant with reduce_motion).
func show_toast(text: String) -> void:
	toast_label.text = text
	toast_pill.visible = true
	_place_toast()
	if _toast_tween != null and _toast_tween.is_valid():
		_toast_tween.kill()
	if not is_inside_tree():
		return
	_toast_tween = create_tween()
	if _reduce_motion():
		toast_pill.modulate.a = 1.0
		_toast_tween.tween_interval(TOAST_SEC)
	else:
		toast_pill.modulate.a = 0.0
		_toast_tween.tween_property(toast_pill, "modulate:a", 1.0, 0.15)
		_toast_tween.tween_interval(TOAST_SEC - 0.4)
		_toast_tween.tween_property(toast_pill, "modulate:a", 0.0, 0.25)
	_toast_tween.tween_callback(_hide_toast)


func _hide_toast() -> void:
	toast_pill.visible = false


func _place_toast() -> void:
	toast_pill.reset_size()
	var pill_size: Vector2 = toast_pill.get_combined_minimum_size()
	toast_pill.size = pill_size
	# Just above the bottom section (solved box or Play button).
	var anchor_y: float = size.y * 0.7
	var target: Control = solved_box if solved_box.visible else play_button
	if target != null and target.is_inside_tree() and target.size.y > 0.0:
		anchor_y = target.global_position.y - global_position.y
	toast_pill.position = Vector2(roundf((size.x - pill_size.x) * 0.5), roundf(maxf(0.0, anchor_y - pill_size.y - 18.0)))


func _reduce_motion() -> bool:
	return bool(SaveManager.get_value("settings.reduce_motion", false))


## Buttons shrink a little while pressed (design 17.6); skipped with reduce_motion.
func _wire_press_scale(button: Button) -> void:
	button.resized.connect(func() -> void: button.pivot_offset = button.size * 0.5)
	button.button_down.connect(func() -> void: _tween_scale(button, PRESS_SCALE, 0.08))
	button.button_up.connect(func() -> void: _tween_scale(button, 1.0, 0.14))


func _tween_scale(button: Button, target: float, duration: float) -> void:
	var old: Variant = _press_tweens.get(button, null)
	if old is Tween and (old as Tween).is_valid():
		(old as Tween).kill()
	if _reduce_motion() or not is_inside_tree():
		button.scale = Vector2.ONE
		return
	var tw: Tween = create_tween()
	tw.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.tween_property(button, "scale", Vector2(target, target), duration)
	_press_tweens[button] = tw


func _play_sfx(id: StringName) -> void:
	if not is_inside_tree():
		return
	var audio: Node = get_node_or_null(^"/root/Audio")
	if audio != null and audio.has_method("play_sfx"):
		audio.call("play_sfx", id)


# ---------------------------------------------------------------------------
# Drawn pieces (no text inside)
# ---------------------------------------------------------------------------

## Shared drawing helpers.
class _Art:
	static func ellipse(ci: CanvasItem, c: Vector2, r: Vector2, col: Color, segments: int = 24) -> void:
		var pts: PackedVector2Array = PackedVector2Array()
		for i: int in segments:
			var a: float = TAU * float(i) / float(segments)
			pts.append(c + Vector2(cos(a) * r.x, sin(a) * r.y))
		ci.draw_colored_polygon(pts, col)

	static func snowflake(ci: CanvasItem, c: Vector2, r: float, col: Color, width: float) -> void:
		for k: int in 3:
			var a: float = PI / 2.0 + float(k) * PI / 3.0
			var d: Vector2 = Vector2(cos(a), sin(a))
			ci.draw_line(c - d * r, c + d * r, col, width, true)
			for s: float in [-1.0, 1.0]:
				var tip: Vector2 = c + d * r * s
				var base: Vector2 = c + d * r * s * 0.55
				var side: Vector2 = Vector2(-d.y, d.x) * r * 0.28
				var out: Vector2 = base + (tip - base) * 0.45
				ci.draw_line(base, out + side, col, width * 0.8, true)
				ci.draw_line(base, out - side, col, width * 0.8, true)
		ci.draw_circle(c, width * 0.9, col)

	static func paw(ci: CanvasItem, rect: Rect2, col: Color) -> void:
		var s: float = minf(rect.size.x, rect.size.y)
		var c: Vector2 = rect.get_center()
		ellipse(ci, c + Vector2(0.0, s * 0.17), Vector2(s * 0.25, s * 0.20), col)
		var toes: Array[Vector2] = [Vector2(-0.29, -0.06), Vector2(-0.11, -0.25), Vector2(0.11, -0.25), Vector2(0.29, -0.06)]
		for t: Vector2 in toes:
			ellipse(ci, c + t * s, Vector2(s * 0.095, s * 0.11), col, 16)


## Small round dot (separator).
class _Dot extends Control:
	var color: Color = Color(0.5, 0.5, 0.5, 0.4)

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		draw_circle(size * 0.5, minf(size.x, size.y) * 0.3, color)


## Thin soft divider line.
class _Line extends Control:
	var color: Color = Color(0.5, 0.5, 0.5, 0.15)

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var y: float = size.y * 0.5
		var inset: float = size.x * 0.12
		draw_line(Vector2(inset, y), Vector2(size.x - inset, y), color, 2.0, true)


## Five small paws; `filled` of them coloured (difficulty).
class _Paws extends Control:
	var filled: int = 0:
		set(value):
			filled = clampi(value, 0, 5)
			queue_redraw()
	var fill_color: Color = Color(1.0, 0.7, 0.6)
	var empty_color: Color = Color(0.3, 0.2, 0.2, 0.13)

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var count: int = 5
		var s: float = minf(size.y, size.x / float(count))
		var gap: float = (size.x - s * float(count)) / float(maxi(1, count - 1))
		for i: int in count:
			var r: Rect2 = Rect2(Vector2(float(i) * (s + gap), (size.y - s) * 0.5), Vector2(s, s))
			_Art.paw(self, r, fill_color if i < filled else empty_color)


## Crescent moon with a tiny star (streak).
class _Moon extends Control:
	var moon_color: Color = Color(1.0, 0.85, 0.55)
	var cut_color: Color = Color(0.95, 0.9, 0.8)
	var star_color: Color = Color(0.4, 0.3, 0.2, 0.4)

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var s: float = minf(size.x, size.y)
		var c: Vector2 = size * 0.5 + Vector2(-s * 0.06, s * 0.04)
		var r: float = s * 0.40
		draw_circle(c, r, moon_color)
		draw_circle(c + Vector2(r * 0.48, -r * 0.30), r * 0.80, cut_color)
		var star: Vector2 = size * 0.5 + Vector2(s * 0.34, -s * 0.30)
		var sr: float = maxf(1.5, s * 0.07)
		draw_line(star - Vector2(sr, 0.0), star + Vector2(sr, 0.0), star_color, maxf(1.0, s * 0.04), true)
		draw_line(star - Vector2(0.0, sr), star + Vector2(0.0, sr), star_color, maxf(1.0, s * 0.04), true)


## Snowflake mark (streak freeze).
class _Snowflake extends Control:
	var color: Color = Color(0.4, 0.6, 0.8)

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var s: float = minf(size.x, size.y)
		_Art.snowflake(self, size * 0.5, s * 0.42, color, maxf(1.5, s * 0.07))


## One day of the week strip: filled (solved), snowflake (freeze), faint (missed / future), ring (today).
class _DayCircle extends Control:
	var state: String = "future"
	var is_today: bool = false
	var solved_color: Color = Color(0.48, 0.77, 0.5)
	var mark_color: Color = Color(1.0, 1.0, 1.0)
	var freeze_color: Color = Color(0.63, 0.82, 0.92)
	var flake_color: Color = Color(0.4, 0.6, 0.8)
	var ink: Color = Color(0.3, 0.23, 0.2)
	var ring_color: Color = Color(0.3, 0.23, 0.2, 0.6)

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var s: float = minf(size.x, size.y)
		var c: Vector2 = size * 0.5
		var ring_w: float = maxf(2.0, s * 0.06)
		var r: float = s * 0.5 - ring_w * 1.8
		match state:
			"solved":
				draw_circle(c, r, solved_color)
				var w: float = maxf(2.0, r * 0.17)
				var pts: PackedVector2Array = PackedVector2Array([
					c + Vector2(-0.42, 0.02) * r, c + Vector2(-0.12, 0.32) * r, c + Vector2(0.42, -0.28) * r])
				draw_polyline(pts, mark_color, w, true)
			"freeze":
				draw_circle(c, r, Color(freeze_color.r, freeze_color.g, freeze_color.b, 0.55))
				_Art.snowflake(self, c, r * 0.62, flake_color, maxf(1.5, r * 0.11))
			"today":
				draw_circle(c, r, Color(ink.r, ink.g, ink.b, 0.07))
			"missed":
				draw_circle(c, r, Color(ink.r, ink.g, ink.b, 0.10))
				draw_line(c - Vector2(r * 0.3, 0.0), c + Vector2(r * 0.3, 0.0), Color(ink.r, ink.g, ink.b, 0.22),
					maxf(1.5, r * 0.1), true)
			_:
				draw_arc(c, r - 1.0, 0.0, TAU, 40, Color(ink.r, ink.g, ink.b, 0.20), 2.0, true)
		if is_today:
			draw_arc(c, r + ring_w * 0.9, 0.0, TAU, 48, ring_color, ring_w, true)
