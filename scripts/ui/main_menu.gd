class_name MainMenu
extends Control

## Main menu screen for Uykucu Kediler (Sleepy Cats).
## Portrait, one-handed layout with safe-area padding, bottom-third primary
## action, live Palette day/night updates, and left-handed bottom-row mirroring.
## Day 8: room card (room name, cozy room vignette that fills up over the 50 levels of the room,
## "12 / 50" progress bar), PLAY / CONTINUE (an unfinished board of the current level always
## resumes, design 11.1) and a tier chip for the level behind PLAY when it is already built.
## Art pack (main_menu_day / main_menu_night_bedtime mockups): fish pill with the fish picture, round
## Cat House and Settings buttons, a tray of Quests / Pajama / Zen pills, the painted room (ArtAssets.room)
## in a rounded storybook frame with live overlays, the peach PLAY pill and a starry routine card at night.
## Every button wears its pack icon; the old procedural room drawing stays only as the fallback.

const SafeAreaContainerScript = preload("res://scripts/ui/safe_area_container.gd")
const FishIconScript = preload("res://scripts/ui/fish_icon.gd")
const SettingsScreenScript = preload("res://scripts/ui/settings_screen.gd")
const AppSettingsScript = preload("res://scripts/core/app_settings.gd")
const FeatureUnlocksScript = preload("res://scripts/core/feature_unlocks.gd")
const THEME_PATH: String = "res://ui/theme/main_theme.tres"

const CORNER_DETAIL: int = 12
const MIN_BUTTON_HEIGHT: float = 96.0
const PLAY_BUTTON_HEIGHT: float = 112.0
const SECONDARY_FONT_SIZE: int = 28
const PLAY_FONT_SIZE: int = 36
const TITLE_FONT_SIZE: int = 56
const ROOM_NAME_FONT_SIZE: int = 22
const ROOM_PROGRESS_FONT_SIZE: int = 26
const TIER_FONT_SIZE: int = 24
const FISH_FONT_SIZE: int = 34
const FISH_ICON_SIZE: Vector2 = Vector2(30.0, 22.0)
const FISH_HOLDER_SIZE: Vector2 = Vector2(66.0, 54.0)
const CIRCLE_BUTTON_SIZE: float = 96.0
const CIRCLE_ICON_SIZE: float = 62.0
const ACTIVITY_BUTTON_HEIGHT: float = 112.0
const ACTIVITY_ICON_PX: int = 64
const ACTIVITY_FONT_SIZE: int = 21
const BUTTON_ICON_PX: int = 52
const BOTTOM_FONT_SIZE: int = 26
const ROOM_FRAME_RADIUS: float = 26.0
const TIER_POLL_SEC: float = 1.0
const PRESS_SCALE: float = 0.96
const DAILY_CAPTION_FONT_SIZE: int = 22
const DAILY_BADGE_FONT_SIZE: int = 20
const DAILY_DOT_SIZE: float = 18.0
const VIGNETTE_MIN_HEIGHT: float = 220.0
const ROUTINE_VIGNETTE_MIN_HEIGHT: float = 128.0   # the vignette gives a little room to the routine card
const ROUTINE_TITLE_FONT_SIZE: int = 28
const ROUTINE_SUB_FONT_SIZE: int = 22
const ROUTINE_MOON_SIZE: float = 72.0
const ROUTINE_BUTTON_MIN_WIDTH: float = 190.0
const LOCKED_ALPHA: float = 0.55          # locked feature buttons (Cat House, Quests, Pajama) look quiet
const LOCK_TOAST_SEC: float = 2.2
const LOCK_TOAST_FONT_SIZE: int = 24

var safe_area_container: SafeAreaContainerScript
var fish_label: Label
## Day 21: Cat House button in TopBar with daily comfort bonus dot.
var house_button: Button
var house_dot: Control
var settings_button: Button
var title_label: Label
## Day 22: compact 3-pill activity strip above the room card (Quests, Pajama Party, Zen Mode).
var activity_row: HBoxContainer
var quests_button: Button
var quests_dot: Control
var pajama_button: Button
var zen_button: Button
## Day 24 fix: short "opens after level N" note when a locked feature button is pressed.
var lock_toast: PanelContainer
var lock_toast_label: Label
var last_lock_message: String = ""
var _lock_toast_tween: Tween
var room_card: PanelContainer
var room_placeholder: Panel        # frame of the room vignette inside the room card
var room_name_label: Label
var room_progress_label: Label
var room_progress_bar: Control
var play_button: Button
var tier_chip: PanelContainer
var tier_label: Label
var bottom_row: HBoxContainer
var daily_puzzle_button: Button
var daily_column: VBoxContainer     # daily button + its locked caption (moves as one in left-handed mode)
var daily_lock_label: Label         # tr(DAILY_LOCKED) under the button while the daily puzzle is locked
var daily_new_badge: PanelContainer # tr(DAILY_NEW) badge until the unlocked daily button is pressed once
var daily_new_label: Label
var daily_dot: Control              # small dot while today's daily puzzle is not solved
## True when the daily puzzle is open for the current level (Day 18).
var daily_unlocked: bool = false
var album_button: Button
## Day 20: small dot on the Album button while the player has newly unlocked unseen cats.
var album_dot: Control
## Day 19: Bedtime Routine card (only 21:00-06:00), last row of the bottom section.
var routine_card: PanelContainer
var routine_row: HBoxContainer
var routine_moon: Control
var routine_title_label: Label
var routine_sub_label: Label        # ROUTINE_SUB, ROUTINE_PROGRESS or ROUTINE_SLEEP_WELL
var routine_button: Button          # ROUTINE_START / ROUTINE_CONTINUE; hidden when done tonight
## True while the routine card is shown; routine_done when tonight's 3 boards are finished.
var routine_visible: bool = false
var routine_done: bool = false

## True when PLAY resumes an unfinished board of the current level.
var is_continue: bool = false
## Tier (1..10) of the level behind PLAY, 0 while unknown (level not built yet).
var shown_tier: int = 0

var _background: ColorRect
var _fish_counter: PanelContainer
var _fish_badge: FishIconScript
var _activity_tray: PanelContainer
var _room_name_chip: PanelContainer
var _routine_stars: Control
var _room_art: _RoomArt
var _tier_timer: Timer
var _press_tween: Tween
## Day 23: live modal settings & accessibility overlay.
var settings_overlay: SettingsScreenScript


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if theme == null and ResourceLoader.exists(THEME_PATH):
		theme = load(THEME_PATH) as Theme

	_build_ui()
	_connect_signals()
	refresh()
	_start_music(Rooms.display_index(GameState.current_level), Palette.is_night())
	# Build the level behind PLAY while the player looks at the menu (worker thread).
	LevelRepository.prebuild(GameState.current_level, current_help())
	# Day 18: build today's daily puzzle in the background so it is ready when opened.
	if daily_unlocked:
		DailyPuzzle.prebuild(DailyPuzzle.today())


func _exit_tree() -> void:
	_disconnect_signals()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_refresh_texts()
		AppSettingsScript.apply_accessibility_to_tree(self)
	elif what == NOTIFICATION_WM_GO_BACK_REQUEST and is_node_ready():
		if settings_overlay != null and settings_overlay.is_open():
			settings_overlay.close()
	elif what == NOTIFICATION_APPLICATION_RESUMED and is_node_ready():
		_refresh_daily()   # the day may have changed while the app was away
		_refresh_album()
		_refresh_house()
		_refresh_activities()
		_refresh_routine()


func refresh() -> void:
	_refresh_daily()
	_refresh_album()
	_refresh_house()
	_refresh_activities()
	_refresh_texts()   # also refreshes the Bedtime Routine card
	_refresh_room()
	_refresh_tier_chip()
	_apply_left_handed_layout()
	_apply_palette()
	AppSettingsScript.apply_accessibility_to_tree(self)


## Day 18: daily button state — locked caption, "New!" badge (until pressed once) and the
## "not solved today" dot.
func _refresh_daily() -> void:
	if daily_puzzle_button == null:
		return
	daily_unlocked = DailyPuzzle.is_unlocked(GameState.current_level)
	daily_puzzle_button.disabled = not daily_unlocked
	daily_lock_label.visible = not daily_unlocked
	var show_new: bool = daily_unlocked and not DailyPuzzle.seen_unlock()
	daily_new_badge.visible = show_new
	daily_dot.visible = daily_unlocked and not show_new and not DailyPuzzle.is_solved(DailyPuzzle.today())
	_place_daily_marks()


func _place_daily_marks() -> void:
	if daily_puzzle_button == null:
		return
	var w: float = daily_puzzle_button.size.x
	if daily_new_badge != null:
		daily_new_badge.reset_size()
		var badge_size: Vector2 = daily_new_badge.get_combined_minimum_size()
		daily_new_badge.size = badge_size
		# Inside the button's top-right corner: above it the tier pill can sit right there.
		daily_new_badge.position = Vector2(maxf(0.0, w - badge_size.x - 8.0), 6.0)
	if daily_dot != null:
		daily_dot.size = Vector2(DAILY_DOT_SIZE, DAILY_DOT_SIZE)
		daily_dot.position = Vector2(maxf(0.0, w - DAILY_DOT_SIZE - 14.0), 12.0)


## Day 20: Album button dot when the player has newly unlocked cats they haven't viewed yet.
func _refresh_album() -> void:
	if album_button == null:
		return
	album_button.disabled = false
	if album_dot != null:
		album_dot.visible = CatAlbum.has_unseen()
		_place_album_mark()


func _place_album_mark() -> void:
	if album_button == null or album_dot == null:
		return
	var w: float = album_button.size.x
	album_dot.size = Vector2(DAILY_DOT_SIZE, DAILY_DOT_SIZE)
	album_dot.position = Vector2(maxf(0.0, w - DAILY_DOT_SIZE - 14.0), 12.0)


## Day 21: Cat House button dot while a daily Comfort Bonus is ready to claim.
func _refresh_house() -> void:
	if house_button == null:
		return
	if house_dot != null:
		house_dot.visible = is_feature_unlocked(FeatureUnlocksScript.FEATURE_CAT_HOUSE) and CatHouse.can_claim_daily_bonus()
		_place_house_mark()


func _place_house_mark() -> void:
	if house_button == null or house_dot == null:
		return
	var w: float = house_button.size.x
	house_dot.size = Vector2(DAILY_DOT_SIZE + 4.0, DAILY_DOT_SIZE + 4.0)
	house_dot.position = Vector2(maxf(0.0, w - DAILY_DOT_SIZE - 6.0), 0.0)


## Day 22: Quests claimable dot, Pajama Party progress, and Zen Mode unlock look.
func _refresh_activities() -> void:
	if quests_button == null:
		return
	if quests_dot != null:
		quests_dot.visible = is_feature_unlocked(FeatureUnlocksScript.FEATURE_QUESTS) and DailyQuests.has_claimable()
		_place_quests_mark()
	if pajama_button != null:
		var done_n: int = PajamaParty.completed_count()
		pajama_button.text = "%s %d/%d" % [tr("PAJAMA_SHORT"), done_n, PajamaParty.STAGE_COUNT]
	if zen_button != null:
		zen_button.text = tr("ZEN_SHORT")


func _place_quests_mark() -> void:
	if quests_button == null or quests_dot == null:
		return
	var w: float = quests_button.size.x
	quests_dot.size = Vector2(DAILY_DOT_SIZE, DAILY_DOT_SIZE)
	quests_dot.position = Vector2(maxf(0.0, w - DAILY_DOT_SIZE - 10.0), 8.0)


## Day 19: the Bedtime Routine card is shown only 21:00-06:00 (SleepRoutine.is_available(), any theme).
## Start / Continue with the night's progress, or a calm "sleep well" line (no button) once the three
## boards are done tonight. The vignette shrinks a little while the card is shown so nothing overlaps.
func _refresh_routine() -> void:
	if routine_card == null:
		return
	var show_card: bool = SleepRoutine.is_available()
	routine_visible = show_card
	routine_card.visible = show_card
	if room_placeholder != null:
		room_placeholder.custom_minimum_size.y = ROUTINE_VIGNETTE_MIN_HEIGHT if show_card else VIGNETTE_MIN_HEIGHT
	if not show_card:
		routine_done = false
		return
	var index: int = SleepRoutine.current_index()
	routine_done = SleepRoutine.is_done_tonight()
	routine_title_label.text = tr("ROUTINE_TITLE")
	if routine_done:
		routine_sub_label.text = tr("ROUTINE_SLEEP_WELL")
		routine_button.visible = false
	else:
		var started: bool = index > 0 or not SleepRoutine.load_board().is_empty()
		routine_sub_label.text = _format_tr("ROUTINE_PROGRESS", index) if index > 0 else tr("ROUTINE_SUB")
		routine_button.text = tr("ROUTINE_CONTINUE" if started else "ROUTINE_START")
		routine_button.visible = true
	if routine_moon != null:
		routine_moon.queue_redraw()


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
	content.add_theme_constant_override("separation", 24)
	safe_area_container.add_child(content)

	_build_top_bar(content)
	_build_center(content)
	_build_bottom(content)

	_tier_timer = Timer.new()
	_tier_timer.name = "TierPollTimer"
	_tier_timer.wait_time = TIER_POLL_SEC
	_tier_timer.one_shot = false
	_tier_timer.timeout.connect(_on_tier_poll)
	add_child(_tier_timer)

	_build_lock_toast()

	settings_overlay = SettingsScreenScript.new()
	settings_overlay.name = "SettingsOverlay"
	settings_overlay.modal_mode = true
	settings_overlay.closed.connect(_on_settings_closed)
	add_child(settings_overlay)


func _build_top_bar(content: VBoxContainer) -> void:
	# Top bar: fish pill (fish picture + count) on the left, round Cat House and Settings buttons on the right.
	var top_bar: HBoxContainer = HBoxContainer.new()
	top_bar.name = "TopBar"
	top_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_bar.alignment = BoxContainer.ALIGNMENT_CENTER
	top_bar.add_theme_constant_override("separation", 18)
	content.add_child(top_bar)

	_fish_counter = PanelContainer.new()
	_fish_counter.name = "FishCounter"
	_fish_counter.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_fish_counter.custom_minimum_size = Vector2(220.0, 0.0)
	top_bar.add_child(_fish_counter)

	var fish_row: HBoxContainer = HBoxContainer.new()
	fish_row.name = "FishRow"
	fish_row.alignment = BoxContainer.ALIGNMENT_BEGIN
	fish_row.add_theme_constant_override("separation", 12)
	_fish_counter.add_child(fish_row)

	# The pack's golden fish (FishIcon picks the fish picture by size) in a larger holder like the mockup;
	# the badge keeps its small minimum size and fills the holder.
	var fish_holder: Control = Control.new()
	fish_holder.name = "FishHolder"
	fish_holder.custom_minimum_size = FISH_HOLDER_SIZE
	fish_holder.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	fish_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fish_row.add_child(fish_holder)
	_fish_badge = FishIconScript.new()
	_fish_badge.name = "FishBadge"
	_fish_badge.custom_minimum_size = FISH_ICON_SIZE
	_fish_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fish_badge.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fish_holder.add_child(_fish_badge)

	fish_label = Label.new()
	fish_label.name = "FishLabel"
	fish_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	fish_label.add_theme_font_override("font", UiTokens.font(&"display"))
	fish_label.add_theme_font_size_override("font_size", FISH_FONT_SIZE)
	fish_row.add_child(fish_label)

	var top_spacer: Control = Control.new()
	top_spacer.name = "TopSpacer"
	top_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_bar.add_child(top_spacer)

	house_button = _make_circle_button("HouseButton", &"house")
	house_button.pressed.connect(_on_house_pressed)
	top_bar.add_child(house_button)

	var h_dot: _DailyDot = _DailyDot.new()
	h_dot.name = "HouseDot"
	h_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h_dot.visible = false
	house_button.add_child(h_dot)
	house_dot = h_dot
	house_button.resized.connect(_place_house_mark)

	settings_button = _make_circle_button("SettingsButton", &"settings")
	settings_button.pressed.connect(_on_settings_pressed)
	top_bar.add_child(settings_button)


## Round icon-only storybook button (the mockup's Cat House / Settings buttons): the pack icon on a cream
## circle; the name lives in the accessible label and tooltip. The icon falls back to the vector glyph.
func _make_circle_button(node_name: String, icon_id: StringName) -> Button:
	var btn: Button = Button.new()
	btn.name = node_name
	btn.custom_minimum_size = Vector2(CIRCLE_BUTTON_SIZE, CIRCLE_BUTTON_SIZE)
	btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	btn.add_theme_font_size_override("font_size", SECONDARY_FONT_SIZE)
	var view: UiIconView = UiIconView.new()
	view.name = "Icon"
	view.icon_id = icon_id
	view.custom_minimum_size = Vector2(CIRCLE_ICON_SIZE, CIRCLE_ICON_SIZE)
	view.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	view.offset_left = -CIRCLE_ICON_SIZE * 0.5
	view.offset_right = CIRCLE_ICON_SIZE * 0.5
	view.offset_top = -CIRCLE_ICON_SIZE * 0.5 - 2.0
	view.offset_bottom = CIRCLE_ICON_SIZE * 0.5 - 2.0
	btn.add_child(view)
	UiTheme.attach_press_feel(btn)
	return btn


## Pill button with its pack icon (ArtAssets picture; no icon when the picture is missing).
func _make_icon_button(node_name: String, icon_id: StringName, height: float, font_size: int, icon_px: int,
		icon_on_top: bool) -> Button:
	var btn: Button = Button.new()
	btn.name = node_name
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.custom_minimum_size = Vector2(0.0, height)
	btn.add_theme_font_override("font", UiTokens.font(&"bold"))
	btn.add_theme_font_size_override("font_size", font_size)
	btn.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var pic: Texture2D = UiIcons.picture(icon_id)
	if pic != null:
		ArtAssets.apply_button_icon(btn, pic, icon_px, 6 if icon_on_top else 12)
		if icon_on_top:
			btn.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
			btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UiTheme.attach_press_feel(btn)
	return btn


func _build_center(content: VBoxContainer) -> void:
	# Center: the activity tray and the room card (painted room in a storybook frame + room progress).
	var center_section: VBoxContainer = VBoxContainer.new()
	center_section.name = "CenterSection"
	center_section.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center_section.size_flags_vertical = Control.SIZE_EXPAND_FILL
	center_section.size_flags_stretch_ratio = 3.0
	center_section.alignment = BoxContainer.ALIGNMENT_CENTER
	center_section.add_theme_constant_override("separation", 20)
	content.add_child(center_section)

	# The painted room is the hero of the art pack menu: the title text stays (accessibility, tests)
	# but is not shown, like in the mockups.
	title_label = Label.new()
	title_label.name = "TitleLabel"
	title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title_label.add_theme_font_size_override("font_size", TITLE_FONT_SIZE)
	title_label.visible = false
	center_section.add_child(title_label)

	# Day 22: tray of 3 pills (Quests, Pajama Party, Zen Mode), icon above a short label.
	_activity_tray = PanelContainer.new()
	_activity_tray.name = "ActivityTray"
	_activity_tray.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_activity_tray.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center_section.add_child(_activity_tray)

	activity_row = HBoxContainer.new()
	activity_row.name = "ActivityRow"
	activity_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	activity_row.add_theme_constant_override("separation", 12)
	_activity_tray.add_child(activity_row)

	quests_button = _make_icon_button("QuestsButton", &"quests", ACTIVITY_BUTTON_HEIGHT, ACTIVITY_FONT_SIZE,
			ACTIVITY_ICON_PX, true)
	quests_button.pressed.connect(_on_quests_pressed)
	activity_row.add_child(quests_button)

	var q_dot: _DailyDot = _DailyDot.new()
	q_dot.name = "QuestsDot"
	q_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	q_dot.visible = false
	quests_button.add_child(q_dot)
	quests_dot = q_dot
	quests_button.resized.connect(_place_quests_mark)

	pajama_button = _make_icon_button("PajamaButton", &"pajama", ACTIVITY_BUTTON_HEIGHT, ACTIVITY_FONT_SIZE,
			ACTIVITY_ICON_PX, true)
	pajama_button.pressed.connect(_on_pajama_pressed)
	activity_row.add_child(pajama_button)

	zen_button = _make_icon_button("ZenButton", &"zen", ACTIVITY_BUTTON_HEIGHT, ACTIVITY_FONT_SIZE,
			ACTIVITY_ICON_PX, true)
	zen_button.pressed.connect(_on_zen_pressed)
	activity_row.add_child(zen_button)

	room_card = PanelContainer.new()
	room_card.name = "RoomCard"
	room_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	room_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	room_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center_section.add_child(room_card)

	var card_box: VBoxContainer = VBoxContainer.new()
	card_box.name = "CardBox"
	card_box.add_theme_constant_override("separation", 14)
	room_card.add_child(card_box)

	room_placeholder = Panel.new()
	room_placeholder.name = "RoomPlaceholder"
	room_placeholder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	room_placeholder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	room_placeholder.custom_minimum_size = Vector2(0.0, VIGNETTE_MIN_HEIGHT)
	room_placeholder.clip_contents = true
	room_placeholder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card_box.add_child(room_placeholder)

	_room_art = _RoomArt.new()
	_room_art.name = "RoomArt"
	_room_art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_room_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	room_placeholder.add_child(_room_art)

	# Room name: a small storybook chip on the picture's bottom-left corner.
	_room_name_chip = PanelContainer.new()
	_room_name_chip.name = "RoomNameChip"
	_room_name_chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_room_name_chip.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_room_name_chip.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_room_name_chip.offset_left = 14.0
	_room_name_chip.offset_bottom = -14.0
	room_placeholder.add_child(_room_name_chip)

	room_name_label = Label.new()
	room_name_label.name = "RoomNameLabel"
	room_name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	room_name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	room_name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	room_name_label.add_theme_font_override("font", UiTokens.font(&"bold"))
	room_name_label.add_theme_font_size_override("font_size", ROOM_NAME_FONT_SIZE)
	_room_name_chip.add_child(room_name_label)

	var progress_row: HBoxContainer = HBoxContainer.new()
	progress_row.name = "RoomProgressRow"
	progress_row.add_theme_constant_override("separation", 16)
	progress_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card_box.add_child(progress_row)

	var bar: _RoomBar = _RoomBar.new()
	bar.name = "RoomProgressBar"
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.custom_minimum_size = Vector2(0.0, 26.0)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	progress_row.add_child(bar)
	room_progress_bar = bar

	room_progress_label = Label.new()
	room_progress_label.name = "RoomProgressLabel"
	room_progress_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	room_progress_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	room_progress_label.custom_minimum_size = Vector2(96.0, 0.0)
	room_progress_label.add_theme_font_override("font", UiTokens.font(&"bold"))
	room_progress_label.add_theme_font_size_override("font_size", ROOM_PROGRESS_FONT_SIZE)
	progress_row.add_child(room_progress_label)


func _build_bottom(content: VBoxContainer) -> void:
	# Bottom third: big PLAY button, tier chip and the smaller disabled secondary row.
	var bottom_section: VBoxContainer = VBoxContainer.new()
	bottom_section.name = "BottomSection"
	bottom_section.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bottom_section.size_flags_vertical = Control.SIZE_EXPAND_FILL
	bottom_section.size_flags_stretch_ratio = 1.0
	bottom_section.alignment = BoxContainer.ALIGNMENT_END
	bottom_section.add_theme_constant_override("separation", 16)
	content.add_child(bottom_section)

	play_button = Button.new()
	play_button.name = "PlayButton"
	play_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	play_button.custom_minimum_size = Vector2(0.0, PLAY_BUTTON_HEIGHT)
	play_button.add_theme_font_override("font", UiTokens.font(&"display"))
	play_button.add_theme_font_size_override("font_size", PLAY_FONT_SIZE)
	play_button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	play_button.pressed.connect(_on_play_pressed)
	play_button.button_down.connect(_on_play_button_down)
	play_button.button_up.connect(_on_play_button_up)
	play_button.resized.connect(_on_play_resized)
	bottom_section.add_child(play_button)

	tier_chip = PanelContainer.new()
	tier_chip.name = "TierChip"
	tier_chip.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	tier_chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom_section.add_child(tier_chip)

	tier_label = Label.new()
	tier_label.name = "TierLabel"
	tier_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tier_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	tier_label.add_theme_font_override("font", UiTokens.font(&"bold"))
	tier_label.add_theme_font_size_override("font_size", TIER_FONT_SIZE)
	tier_chip.add_child(tier_label)

	bottom_row = HBoxContainer.new()
	bottom_row.name = "BottomRow"
	bottom_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bottom_row.add_theme_constant_override("separation", 16)
	bottom_section.add_child(bottom_row)

	# Day 18: the daily button sits in a column with the small "opens after level 20" caption under it.
	daily_column = VBoxContainer.new()
	daily_column.name = "DailyColumn"
	daily_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	daily_column.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	daily_column.add_theme_constant_override("separation", 6)
	bottom_row.add_child(daily_column)

	daily_puzzle_button = _make_icon_button("DailyPuzzleButton", &"calendar", MIN_BUTTON_HEIGHT,
			BOTTOM_FONT_SIZE, BUTTON_ICON_PX, false)
	daily_puzzle_button.disabled = true
	daily_puzzle_button.pressed.connect(_on_daily_puzzle_pressed)
	daily_column.add_child(daily_puzzle_button)

	daily_lock_label = Label.new()
	daily_lock_label.name = "DailyLockLabel"
	daily_lock_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	daily_lock_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	daily_lock_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	daily_lock_label.add_theme_font_size_override("font_size", DAILY_CAPTION_FONT_SIZE)
	daily_column.add_child(daily_lock_label)

	# "New!" badge and the "not solved today" dot ride on the button's top-right corner.
	daily_new_badge = PanelContainer.new()
	daily_new_badge.name = "DailyNewBadge"
	daily_new_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	daily_new_badge.visible = false
	daily_puzzle_button.add_child(daily_new_badge)
	daily_new_label = Label.new()
	daily_new_label.name = "DailyNewLabel"
	daily_new_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	daily_new_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	daily_new_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	daily_new_label.add_theme_font_size_override("font_size", DAILY_BADGE_FONT_SIZE)
	daily_new_badge.add_child(daily_new_label)

	var dot: _DailyDot = _DailyDot.new()
	dot.name = "DailyDot"
	dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dot.visible = false
	daily_puzzle_button.add_child(dot)
	daily_dot = dot
	daily_puzzle_button.resized.connect(_place_daily_marks)

	album_button = _make_icon_button("AlbumButton", &"album", MIN_BUTTON_HEIGHT, BOTTOM_FONT_SIZE,
			BUTTON_ICON_PX, false)
	album_button.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	album_button.disabled = false
	album_button.pressed.connect(_on_album_pressed)
	bottom_row.add_child(album_button)

	var a_dot: _DailyDot = _DailyDot.new()
	a_dot.name = "AlbumDot"
	a_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	a_dot.visible = false
	album_button.add_child(a_dot)
	album_dot = a_dot
	album_button.resized.connect(_place_album_mark)

	_build_routine_card(bottom_section)


## Day 19: calm Bedtime Routine card under the daily / album row (hidden outside 21:00-06:00):
## drawn moon, title + subtitle (or progress / sleep well), and a Start / Continue button.
func _build_routine_card(bottom_section: VBoxContainer) -> void:
	routine_card = PanelContainer.new()
	routine_card.name = "RoutineCard"
	routine_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	routine_card.mouse_filter = Control.MOUSE_FILTER_PASS
	routine_card.visible = false
	bottom_section.add_child(routine_card)

	var stars: _RoutineStars = _RoutineStars.new()
	stars.name = "RoutineStars"
	stars.mouse_filter = Control.MOUSE_FILTER_IGNORE
	routine_card.add_child(stars)
	_routine_stars = stars

	routine_row = HBoxContainer.new()
	routine_row.name = "RoutineRow"
	routine_row.add_theme_constant_override("separation", 16)
	routine_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	routine_card.add_child(routine_row)

	var moon: _RoutineMoon = _RoutineMoon.new()
	moon.name = "RoutineMoon"
	moon.custom_minimum_size = Vector2(ROUTINE_MOON_SIZE, ROUTINE_MOON_SIZE)
	moon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	moon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	routine_row.add_child(moon)
	routine_moon = moon

	var text_box: VBoxContainer = VBoxContainer.new()
	text_box.name = "RoutineTextBox"
	text_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	text_box.add_theme_constant_override("separation", 2)
	text_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	routine_row.add_child(text_box)

	routine_title_label = Label.new()
	routine_title_label.name = "RoutineTitleLabel"
	routine_title_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	routine_title_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	routine_title_label.add_theme_font_override("font", UiTokens.font(&"display"))
	routine_title_label.add_theme_font_size_override("font_size", ROUTINE_TITLE_FONT_SIZE)
	text_box.add_child(routine_title_label)

	routine_sub_label = Label.new()
	routine_sub_label.name = "RoutineSubLabel"
	routine_sub_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	routine_sub_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	routine_sub_label.add_theme_font_size_override("font_size", ROUTINE_SUB_FONT_SIZE)
	text_box.add_child(routine_sub_label)

	routine_button = Button.new()
	routine_button.name = "RoutineButton"
	routine_button.custom_minimum_size = Vector2(ROUTINE_BUTTON_MIN_WIDTH, MIN_BUTTON_HEIGHT)
	routine_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	routine_button.add_theme_font_override("font", UiTokens.font(&"bold"))
	routine_button.add_theme_font_size_override("font_size", SECONDARY_FONT_SIZE)
	routine_button.pressed.connect(_on_routine_pressed)
	UiTheme.attach_press_feel(routine_button)
	routine_row.add_child(routine_button)


func _connect_signals() -> void:
	if not GameState.fish_changed.is_connected(_on_fish_changed):
		GameState.fish_changed.connect(_on_fish_changed)
	if not GameState.level_changed.is_connected(_on_level_changed):
		GameState.level_changed.connect(_on_level_changed)
	if not Palette.theme_changed.is_connected(_on_theme_changed):
		Palette.theme_changed.connect(_on_theme_changed)
	if not SaveManager.saved.is_connected(_on_save_updated):
		SaveManager.saved.connect(_on_save_updated)
	if GameState.has_signal("settings_changed") and not GameState.is_connected("settings_changed", _on_settings_changed):
		GameState.connect("settings_changed", _on_settings_changed)
	# Day 19: the routine card appears at 21:00 and leaves at 06:00 (Palette's time-of-day phase).
	if Palette.has_signal("phase_changed") and not Palette.is_connected("phase_changed", _on_phase_changed):
		Palette.connect("phase_changed", _on_phase_changed)


func _disconnect_signals() -> void:
	if GameState.fish_changed.is_connected(_on_fish_changed):
		GameState.fish_changed.disconnect(_on_fish_changed)
	if GameState.level_changed.is_connected(_on_level_changed):
		GameState.level_changed.disconnect(_on_level_changed)
	if Palette.theme_changed.is_connected(_on_theme_changed):
		Palette.theme_changed.disconnect(_on_theme_changed)
	if SaveManager.saved.is_connected(_on_save_updated):
		SaveManager.saved.disconnect(_on_save_updated)
	if GameState.has_signal("settings_changed") and GameState.is_connected("settings_changed", _on_settings_changed):
		GameState.disconnect("settings_changed", _on_settings_changed)
	if Palette.has_signal("phase_changed") and Palette.is_connected("phase_changed", _on_phase_changed):
		Palette.disconnect("phase_changed", _on_phase_changed)


func _refresh_texts() -> void:
	var level_number: int = GameState.current_level
	fish_label.text = LocaleUtil.format_number(GameState.fish)
	if house_button != null:
		# Round icon-only button (mockup): the name is spoken / shown as a tooltip.
		house_button.text = ""
		AppSettingsScript.set_accessible_label(house_button, tr("CAT_HOUSE"))
	if quests_button != null:
		quests_button.text = tr("QUESTS_SHORT")
		AppSettingsScript.set_accessible_label(quests_button, tr("QUESTS_TITLE"))
	_refresh_activities()
	settings_button.text = ""
	AppSettingsScript.set_accessible_label(settings_button, tr("SETTINGS"))
	title_label.text = tr("TITLE")
	is_continue = has_board_in_progress(level_number)
	play_button.text = _format_tr("CONTINUE" if is_continue else "PLAY_LEVEL", level_number)
	AppSettingsScript.set_accessible_label(play_button, play_button.text)
	daily_puzzle_button.text = tr("DAILY_PUZZLE")
	AppSettingsScript.set_accessible_label(daily_puzzle_button, daily_puzzle_button.text)
	daily_lock_label.text = tr("DAILY_LOCKED")
	daily_new_label.text = tr("DAILY_NEW")
	_place_daily_marks()
	album_button.text = tr("ALBUM")
	AppSettingsScript.set_accessible_label(album_button, album_button.text)
	if pajama_button != null:
		AppSettingsScript.set_accessible_label(pajama_button, tr("PAJAMA_TITLE"))
	if zen_button != null:
		AppSettingsScript.set_accessible_label(zen_button, tr("ZEN_TITLE"))
	if Rooms.is_bonus_night(level_number):
		room_name_label.text = tr("BONUS_NIGHT_ROOM") % tr(Rooms.room_name_key(Rooms.display_index(level_number)))
	else:
		room_name_label.text = tr(Rooms.room_name_key(Rooms.room_index(level_number)))
	room_progress_label.text = _format_tr2("ROOM_PROGRESS", Rooms.level_in_room(level_number), Rooms.ROOM_LENGTH)
	tier_label.text = tr("TIER_%d" % shown_tier) if shown_tier > 0 else ""
	_refresh_routine()


## True when the saved unfinished board belongs to `level_number` and has at least one blanket the
## player placed (pre-placed sleepy blankets do not count).
## Help level the level behind PLAY is built with: the one stored with a board in progress, else the
## current invisible help level (Day 13).
static func current_help() -> int:
	var saved: Variant = SaveManager.get_value("board_in_progress", null)
	if saved is Dictionary and int((saved as Dictionary).get("level_number", -1)) == GameState.current_level \
			and (saved as Dictionary).has("help"):
		return int((saved as Dictionary).get("help", 0))
	return InvisibleHelp.help_level()


static func has_board_in_progress(level_number: int) -> bool:
	var saved: Variant = SaveManager.get_value("board_in_progress", null)
	if not saved is Dictionary:
		return false
	var d: Dictionary = saved as Dictionary
	if int(d.get("level_number", -1)) != level_number:
		return false
	if level_number > LevelRepository.handmade_count() and int(d.get("plan", -1)) != LevelPlan.VERSION:
		return false   # made by an older level mapping: that board no longer exists
	var list: Variant = d.get("blankets", [])
	if not list is Array:
		return false
	for item: Variant in list as Array:
		if item is Dictionary and not bool((item as Dictionary).get("f", false)):
			return true
	return false


func _refresh_room() -> void:
	var level_number: int = GameState.current_level
	var in_room: int = Rooms.level_in_room(level_number)
	var bonus: bool = Rooms.is_bonus_night(level_number)
	var bar: _RoomBar = room_progress_bar as _RoomBar
	if bar != null:
		bar.ratio = float(in_room) / float(Rooms.ROOM_LENGTH)
	if _room_art != null:
		_room_art.room_index = Rooms.display_index(level_number)
		_room_art.level_in_room = Rooms.ROOM_LENGTH if bonus else in_room   # Bonus Nights: Kyoto fully furnished
		_room_art.queue_redraw()


## Shows the tier of the level behind PLAY only when it can be read cheaply (handmade file or cached
## generated level). Never builds a level here: the worker-thread prebuild fills the cache and a slow
## poll picks it up.
func _refresh_tier_chip() -> void:
	var level_number: int = GameState.current_level
	var tier: int = _known_tier(level_number)
	shown_tier = tier
	tier_label.text = tr("TIER_%d" % tier) if tier > 0 else ""
	# Keep the chip's space so the layout does not jump when the tier appears.
	tier_chip.modulate.a = 1.0 if tier > 0 else 0.0
	if tier > 0:
		_tier_timer.stop()
	elif _tier_timer.is_inside_tree() and _tier_timer.is_stopped():
		_tier_timer.start()


static func _known_tier(level_number: int) -> int:
	var level: LevelData = null
	if level_number >= 1 and level_number <= LevelRepository.handmade_count():
		level = LevelData.load_file("%slevel_%03d.json" % [LevelRepository.HANDMADE_DIR, level_number])
	elif level_number >= 1 and FileAccess.file_exists(LevelRepository.cache_path(level_number, current_help())):
		level = LevelRepository.load_cached(level_number, current_help())
	if level == null:
		return 0
	return clampi(level.tier, 1, 10)


func _apply_left_handed_layout() -> void:
	if bottom_row == null or daily_column == null or album_button == null:
		return
	if _is_left_handed():
		bottom_row.move_child(album_button, 0)
		bottom_row.move_child(daily_column, 1)
	else:
		bottom_row.move_child(daily_column, 0)
		bottom_row.move_child(album_button, 1)
	# Day 19: the routine button sits on the thumb's side (left for left-handed players).
	if routine_row != null and routine_button != null:
		routine_row.move_child(routine_button, 0 if _is_left_handed() else routine_row.get_child_count() - 1)


func _is_left_handed() -> bool:
	var settings_val: Variant = SaveManager.get_value("settings", null)
	if settings_val is Dictionary:
		var settings_dict: Dictionary = settings_val as Dictionary
		if settings_dict.has("left_handed"):
			return bool(settings_dict.get("left_handed", false))
	return bool(SaveManager.get_value("settings.left_handed", false))


func _reduce_motion() -> bool:
	return bool(SaveManager.get_value("settings.reduce_motion", false))


func _apply_palette() -> void:
	var is_night: bool = Palette.is_night()
	var bg_col: Color = Palette.color("bg")
	var text_col: Color = Palette.color("text")
	var soft_text: Color = Color(text_col.r, text_col.g, text_col.b, 0.80)

	_background.color = bg_col
	if _background.material == null or _background.get_meta(&"night", not is_night) != is_night:
		_background.material = UiDraw.backdrop_material(is_night)
		_background.set_meta(&"night", is_night)
	title_label.add_theme_color_override("font_color", text_col)
	fish_label.add_theme_color_override("font_color", text_col)
	room_name_label.add_theme_color_override("font_color", text_col)
	room_progress_label.add_theme_color_override("font_color", soft_text)

	# Fish pill, activity tray and room card: the kit's cream (dusk indigo at night) storybook shapes.
	var fish_box: StyleBoxFlat = UiTheme.card_box(&"pill").duplicate() as StyleBoxFlat
	fish_box.content_margin_left = 16.0
	fish_box.content_margin_right = 26.0
	fish_box.content_margin_top = 10.0
	fish_box.content_margin_bottom = 10.0
	_fish_counter.add_theme_stylebox_override("panel", fish_box)
	if _fish_badge != null:
		_fish_badge.queue_redraw()

	var tray_box: StyleBoxFlat = UiTheme.card_box(&"card").duplicate() as StyleBoxFlat
	tray_box.bg_color = UiTokens.color("surface_alt")
	tray_box.set_corner_radius_all(UiTokens.R_XL)
	tray_box.content_margin_left = 10.0
	tray_box.content_margin_right = 10.0
	tray_box.content_margin_top = 10.0
	tray_box.content_margin_bottom = 12.0
	_activity_tray.add_theme_stylebox_override("panel", tray_box)

	var card_style: StyleBoxFlat = UiTheme.card_box(&"hero").duplicate() as StyleBoxFlat
	card_style.content_margin_left = 16.0
	card_style.content_margin_right = 16.0
	card_style.content_margin_top = 16.0
	card_style.content_margin_bottom = 18.0
	room_card.add_theme_stylebox_override("panel", card_style)
	# The room picture draws its own rounded frame: the placeholder panel stays empty.
	room_placeholder.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	if _room_art != null:
		_room_art.frame_fill = card_style.bg_color
		_room_art.frame_ink = card_style.border_color
		_room_art.queue_redraw()

	var chip_box: StyleBoxFlat = UiTheme.card_box(&"pill").duplicate() as StyleBoxFlat
	chip_box.bg_color = Color(chip_box.bg_color.r, chip_box.bg_color.g, chip_box.bg_color.b, 0.92)
	chip_box.set_border_width_all(2)
	chip_box.shadow_size = 0
	chip_box.shadow_offset = Vector2.ZERO
	chip_box.content_margin_left = 16.0
	chip_box.content_margin_right = 16.0
	chip_box.content_margin_top = 4.0
	chip_box.content_margin_bottom = 5.0
	_room_name_chip.add_theme_stylebox_override("panel", chip_box)

	var bar: _RoomBar = room_progress_bar as _RoomBar
	if bar != null:
		bar.track_color = Color("#3E3566") if is_night else Color("#FFF9EE")
		bar.border_color = UiTokens.color("ink")
		bar.fill_color = Palette.color("positive")
		bar.queue_redraw()

	var tier_box: StyleBoxFlat = UiTheme.card_box(&"pill").duplicate() as StyleBoxFlat
	tier_box.set_border_width_all(2)
	tier_box.content_margin_left = 22.0
	tier_box.content_margin_right = 22.0
	tier_box.content_margin_top = 5.0
	tier_box.content_margin_bottom = 6.0
	tier_chip.add_theme_stylebox_override("panel", tier_box)
	tier_label.add_theme_color_override("font_color", soft_text)

	_style_button(play_button, UiTheme.Variant.PRIMARY)
	for btn: Button in [house_button, settings_button]:
		_style_button(btn, UiTheme.Variant.CIRCLE)
	for btn: Button in [daily_puzzle_button, album_button, quests_button, pajama_button, zen_button]:
		_style_button(btn, UiTheme.Variant.SECONDARY)
	_apply_locked_looks()
	if lock_toast != null:
		lock_toast.add_theme_stylebox_override("panel", UiTheme.card_box(&"toast"))
		lock_toast_label.add_theme_color_override("font_color", text_col)
	var zen_on: bool = ZenMode.is_unlocked(GameState.current_level)
	zen_button.modulate.a = 1.0 if zen_on else LOCKED_ALPHA

	_apply_daily_palette(is_night, bg_col, text_col)
	_apply_routine_palette(is_night)


## Kit pillow button looks from UiTheme (cached boxes), keeping this screen's own font sizes.
func _style_button(button: Button, variant: int) -> void:
	if button == null:
		return
	var pressed_box: StyleBox = UiTheme.button_box(variant, &"pressed")
	button.add_theme_stylebox_override("normal", UiTheme.button_box(variant, &"normal"))
	button.add_theme_stylebox_override("hover", UiTheme.button_box(variant, &"hover"))
	button.add_theme_stylebox_override("pressed", pressed_box)
	button.add_theme_stylebox_override("hover_pressed", pressed_box)
	button.add_theme_stylebox_override("disabled", UiTheme.button_box(variant, &"disabled"))
	button.add_theme_stylebox_override("focus", UiTheme.button_box(variant, &"focus"))
	var txt: Color = UiTokens.color("on_primary") if variant == UiTheme.Variant.PRIMARY else UiTokens.color("text")
	_set_button_text_colors(button, txt)


func _set_button_text_colors(button: Button, txt: Color) -> void:
	button.add_theme_color_override("font_color", txt)
	button.add_theme_color_override("font_hover_color", txt)
	button.add_theme_color_override("font_pressed_color", txt.darkened(0.08))
	button.add_theme_color_override("font_hover_pressed_color", txt.darkened(0.08))
	button.add_theme_color_override("font_focus_color", txt)
	button.add_theme_color_override("font_disabled_color", Color(txt.r, txt.g, txt.b, 0.50))


## Bedtime Routine card like the night mockup: a deep starry violet card, the glowing moon picture and
## a golden button (the same look by day at 22:00, it is a night card).
func _apply_routine_palette(is_night: bool) -> void:
	if routine_card == null:
		return
	var fill: Color = Color("#4B4385")
	var ink: Color = UiTokens.color("ink") if is_night else Color("#2E2650")
	var card_style: StyleBoxFlat = UiTheme.card_box(&"hero").duplicate() as StyleBoxFlat
	card_style.bg_color = fill
	card_style.border_color = ink
	card_style.content_margin_left = 18.0
	card_style.content_margin_right = 16.0
	card_style.content_margin_top = 10.0
	card_style.content_margin_bottom = 10.0
	routine_card.add_theme_stylebox_override("panel", card_style)
	var cream: Color = Color("#FBF1DE")
	routine_title_label.add_theme_color_override("font_color", cream)
	routine_sub_label.add_theme_color_override("font_color", Color(cream.r, cream.g, cream.b, 0.80))
	var moon: _RoutineMoon = routine_moon as _RoutineMoon
	if moon != null:
		moon.moon_color = Palette.color("lamp")
		moon.cut_color = fill
		moon.ink = Color(cream.r, cream.g, cream.b, 0.35)
		moon.queue_redraw()
	if _routine_stars != null:
		_routine_stars.queue_redraw()
	var gold: Color = Color("#F4C766")
	var radius: int = 22
	var normal_box: StyleBoxFlat = _make_rounded_box(gold, radius, ink, 3, Color("#231C3F"), 1, Vector2(0.0, 5.0))
	_set_box_margins(normal_box, 22.0, 12.0)
	var pressed_box: StyleBoxFlat = _make_rounded_box(gold.darkened(0.08), radius, ink, 3, Color("#231C3F"), 1,
			Vector2(0.0, 2.0))
	_set_box_margins(pressed_box, 22.0, 14.0)
	routine_button.add_theme_stylebox_override("normal", normal_box)
	routine_button.add_theme_stylebox_override("hover", normal_box)
	routine_button.add_theme_stylebox_override("pressed", pressed_box)
	routine_button.add_theme_stylebox_override("hover_pressed", pressed_box)
	routine_button.add_theme_stylebox_override("disabled", normal_box)
	routine_button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	_set_button_text_colors(routine_button, Color("#3A2A1E"))


func _apply_daily_palette(is_night: bool, bg_col: Color, text_col: Color) -> void:
	if daily_lock_label == null:
		return
	daily_lock_label.add_theme_color_override("font_color", Color(text_col.r, text_col.g, text_col.b, 0.66))
	var badge_col: Color = UiTokens.color("primary")
	var badge_style: StyleBoxFlat = _make_rounded_box(
		badge_col, 18, UiTokens.color("ink"), 2, Color(0.0, 0.0, 0.0, 0.0), 0, Vector2.ZERO)
	badge_style.content_margin_left = 14.0
	badge_style.content_margin_right = 14.0
	badge_style.content_margin_top = 3.0
	badge_style.content_margin_bottom = 4.0
	daily_new_badge.add_theme_stylebox_override("panel", badge_style)
	daily_new_label.add_theme_color_override("font_color", UiTokens.color("on_primary"))
	# Notification dots: the kit's coral dot picture with a surface-coloured rim.
	var rim: Color = UiTokens.color("surface") if not is_night else bg_col
	for dot_ctrl: Control in [daily_dot, album_dot, house_dot, quests_dot]:
		var dot: _DailyDot = dot_ctrl as _DailyDot
		if dot != null:
			dot.color = Color("#F07C6C")
			dot.rim = rim
			dot.queue_redraw()


func _make_rounded_box(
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


func _format_tr(key: String, value: int) -> String:
	var pattern: String = tr(key)
	if pattern.contains("%"):
		return pattern % value
	return "%s %d" % [pattern, value]


func _format_tr2(key: String, a: int, b: int) -> String:
	var pattern: String = tr(key)
	if pattern.count("%d") == 2:
		return pattern % [a, b]
	return "%d / %d" % [a, b]


func _on_fish_changed(_amount: int) -> void:
	fish_label.text = LocaleUtil.format_number(GameState.fish)


func _on_level_changed(_level: int) -> void:
	_refresh_daily()
	_refresh_texts()
	_refresh_room()
	_refresh_tier_chip()
	LevelRepository.prebuild(GameState.current_level, current_help())
	if daily_unlocked:
		DailyPuzzle.prebuild(DailyPuzzle.today())


func _on_theme_changed(_is_night: bool) -> void:
	_refresh_routine()
	_apply_palette()


func _on_phase_changed(_phase: int) -> void:
	_refresh_routine()


func _on_save_updated() -> void:
	_apply_left_handed_layout()
	_refresh_daily()
	_refresh_album()
	_refresh_house()
	_refresh_activities()
	_refresh_routine()
	var was_continue: bool = is_continue
	if has_board_in_progress(GameState.current_level) != was_continue:
		_refresh_texts()


func _on_tier_poll() -> void:
	if not is_inside_tree():
		return
	if FileAccess.file_exists(LevelRepository.cache_path(GameState.current_level, current_help())):
		_refresh_tier_chip()
		_refresh_texts()


func _on_play_pressed() -> void:
	_play_sfx(&"ui_tap")
	# Clear transient mode flags so journey PLAY always opens the journey level.
	GameState.daily_date = ""
	GameState.routine_active = false
	GameState.pajama_stage = -1
	GameState.zen_config = {}
	Router.go_to("game")


func _on_play_resized() -> void:
	play_button.pivot_offset = play_button.size * 0.5


## Buttons shrink a little while pressed (design 17.6); skipped with reduce_motion.
func _on_play_button_down() -> void:
	_tween_play_scale(PRESS_SCALE, 0.08)


func _on_play_button_up() -> void:
	_tween_play_scale(1.0, 0.14)


func _tween_play_scale(target: float, duration: float) -> void:
	if _press_tween != null and _press_tween.is_valid():
		_press_tween.kill()
	if _reduce_motion() or not is_inside_tree():
		play_button.scale = Vector2.ONE
		return
	_press_tween = create_tween()
	_press_tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_press_tween.tween_property(play_button, "scale", Vector2(target, target), duration)


func _on_settings_pressed() -> void:
	_play_sfx(&"ui_tap")
	if settings_overlay != null:
		settings_overlay.open()


func _on_settings_closed() -> void:
	refresh()


func _on_settings_changed(_key: String) -> void:
	if not is_node_ready():
		return
	_apply_left_handed_layout()
	_refresh_texts()
	_apply_palette()
	AppSettingsScript.apply_accessibility_to_tree(self)


func _on_daily_puzzle_pressed() -> void:
	if not DailyPuzzle.is_unlocked(GameState.current_level):
		return
	_play_sfx(&"ui_tap")
	if not DailyPuzzle.seen_unlock():
		DailyPuzzle.mark_seen_unlock()
	_refresh_daily()
	Router.go_to("daily")


func _on_album_pressed() -> void:
	_play_sfx(&"ui_tap")
	Router.go_to("album")


func _on_house_pressed() -> void:
	_play_sfx(&"ui_tap")
	if not is_feature_unlocked(FeatureUnlocksScript.FEATURE_CAT_HOUSE):
		show_lock_toast(FeatureUnlocksScript.FEATURE_CAT_HOUSE)
		return
	Router.go_to("cat_house")


func _on_quests_pressed() -> void:
	_play_sfx(&"ui_tap")
	if not is_feature_unlocked(FeatureUnlocksScript.FEATURE_QUESTS):
		show_lock_toast(FeatureUnlocksScript.FEATURE_QUESTS)
		return
	Router.go_to("quests")


func _on_pajama_pressed() -> void:
	_play_sfx(&"ui_tap")
	if not is_feature_unlocked(FeatureUnlocksScript.FEATURE_PAJAMA):
		show_lock_toast(FeatureUnlocksScript.FEATURE_PAJAMA)
		return
	Router.go_to("pajama")


## Day 24 fix: Cat House, Daily Quests and Pajama Party open level by level (FeatureUnlocks).
static func is_feature_unlocked(feature: StringName) -> bool:
	return FeatureUnlocksScript.is_unlocked(feature, GameState.current_level)


## Locked buttons stay visible but quiet (like Zen Mode before level 31); a tap explains when they open.
func _apply_locked_looks() -> void:
	var pairs: Array = [
		[house_button, FeatureUnlocksScript.FEATURE_CAT_HOUSE],
		[quests_button, FeatureUnlocksScript.FEATURE_QUESTS],
		[pajama_button, FeatureUnlocksScript.FEATURE_PAJAMA],
	]
	for pair: Array in pairs:
		var btn: Button = pair[0] as Button
		if btn != null:
			btn.modulate.a = 1.0 if is_feature_unlocked(pair[1] as StringName) else LOCKED_ALPHA


func _build_lock_toast() -> void:
	lock_toast = PanelContainer.new()
	lock_toast.name = "LockToast"
	lock_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lock_toast.visible = false
	add_child(lock_toast)
	lock_toast_label = Label.new()
	lock_toast_label.name = "LockToastLabel"
	lock_toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lock_toast_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lock_toast_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lock_toast_label.add_theme_font_size_override("font_size", LOCK_TOAST_FONT_SIZE)
	lock_toast.add_child(lock_toast_label)


## "Opens after level N" for a locked feature; fades in and out (instant with reduce_motion).
func show_lock_toast(feature: StringName) -> void:
	if lock_toast == null:
		return
	last_lock_message = _format_tr("FEATURE_LOCKED", FeatureUnlocksScript.finish_level(feature))
	lock_toast_label.text = last_lock_message
	lock_toast.visible = true
	lock_toast.reset_size()
	var pill: Vector2 = lock_toast.get_combined_minimum_size()
	lock_toast.size = pill
	var anchor_y: float = size.y * 0.62
	if play_button != null and play_button.is_inside_tree() and play_button.size.y > 0.0:
		anchor_y = play_button.global_position.y - global_position.y
	lock_toast.position = Vector2(roundf((size.x - pill.x) * 0.5), roundf(maxf(0.0, anchor_y - pill.y - 18.0)))
	AppSettingsScript.speak(last_lock_message)
	if _lock_toast_tween != null and _lock_toast_tween.is_valid():
		_lock_toast_tween.kill()
	if not is_inside_tree():
		return
	_lock_toast_tween = create_tween()
	if _reduce_motion():
		lock_toast.modulate.a = 1.0
		_lock_toast_tween.tween_interval(LOCK_TOAST_SEC)
	else:
		lock_toast.modulate.a = 0.0
		_lock_toast_tween.tween_property(lock_toast, "modulate:a", 1.0, 0.15)
		_lock_toast_tween.tween_interval(LOCK_TOAST_SEC - 0.4)
		_lock_toast_tween.tween_property(lock_toast, "modulate:a", 0.0, 0.25)
	_lock_toast_tween.tween_callback(func() -> void: lock_toast.visible = false)


func _on_zen_pressed() -> void:
	_play_sfx(&"ui_tap")
	Router.go_to("zen")


## Day 19: start or continue tonight's Bedtime Routine (the game screen reads and clears the flag).
func _on_routine_pressed() -> void:
	if not SleepRoutine.is_available() or SleepRoutine.is_done_tonight():
		_refresh_routine()
		return
	_play_sfx(&"ui_tap")
	GameState.routine_active = true
	Router.go_to("game")


func _get_audio() -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null(^"/root/Audio")


func _play_sfx(id: StringName) -> void:
	var audio: Node = _get_audio()
	if audio != null and audio.has_method("play_sfx"):
		audio.call("play_sfx", id)


func _start_music(room_index: int, is_night: bool) -> void:
	var audio: Node = _get_audio()
	if audio != null and audio.has_method("start_music"):
		audio.call("start_music", room_index, is_night)


## Day 18: small round "today's daily puzzle is waiting" dot on the daily button (drawn, no text).
class _DailyDot extends Control:
	var color: Color = Color(0.9, 0.5, 0.6)
	var rim: Color = Color(1.0, 1.0, 1.0)
	var _picture: Texture2D = ArtAssets.kit("notif_dot")

	func _draw() -> void:
		var r: float = minf(size.x, size.y) * 0.5
		draw_circle(size * 0.5, r, rim)
		if _picture != null:
			var inner: float = (r - 2.0) * 2.0
			draw_texture_rect(_picture, Rect2(size * 0.5 - Vector2(inner, inner) * 0.5, Vector2(inner, inner)), false)
		else:
			draw_circle(size * 0.5, r - 3.0, color)


## Day 19: small crescent moon with two tiny stars on the Bedtime Routine card (drawn, no text).
class _RoutineMoon extends Control:
	var moon_color: Color = Color(1.0, 0.85, 0.56)
	var cut_color: Color = Color(0.23, 0.19, 0.33)
	var ink: Color = Color(1.0, 1.0, 1.0, 0.3)

	var _picture: Texture2D = UiIcons.picture(&"moon")

	func _draw() -> void:
		var side: float = minf(size.x, size.y)
		if side < 4.0:
			return
		if _picture != null:
			var glow_c: Vector2 = size * 0.5
			for k: int in range(4):
				draw_circle(glow_c, side * (0.62 - 0.08 * float(k)), Color(moon_color.r, moon_color.g, moon_color.b, 0.06))
			ArtAssets.draw_contain(self, _picture, Rect2(Vector2.ZERO, size))
			return
		var c: Vector2 = size * 0.5 + Vector2(-side * 0.04, side * 0.04)
		var r: float = side * 0.34
		draw_circle(c, r * 1.35, Color(moon_color.r, moon_color.g, moon_color.b, 0.12))
		draw_circle(c, r, moon_color)
		draw_circle(c + Vector2(r * 0.48, -r * 0.34), r * 0.86, cut_color)
		for st: Vector3 in [Vector3(0.80, 0.22, 0.07), Vector3(0.66, 0.70, 0.05)]:
			_star(Vector2(size.x * st.x, size.y * st.y), side * st.z, moon_color)

	func _star(p: Vector2, r: float, col: Color) -> void:
		var pts: PackedVector2Array = PackedVector2Array()
		for i: int in range(8):
			var ang: float = float(i) * PI * 0.25 - PI * 0.5
			pts.append(p + Vector2(cos(ang), sin(ang)) * (r if i % 2 == 0 else r * 0.32))
		draw_colored_polygon(pts, col)


## Rounded "12 / 50" room progress bar: cream track, green fill, ink outline (UiDraw, no StyleBox per draw).
class _RoomBar extends Control:
	var ratio: float = 0.0:
		set(value):
			ratio = clampf(value, 0.0, 1.0)
			queue_redraw()
	var track_color: Color = Color.WHITE
	var fill_color: Color = Color.WHITE
	var border_color: Color = Color.WHITE

	func _draw() -> void:
		var rect: Rect2 = Rect2(Vector2.ZERO, size)
		UiDraw.draw_progress_bar(self, rect, ratio, track_color, fill_color, border_color, Color(1.0, 1.0, 1.0, 0.40))


## Night mockup routine card: a few twinkle-still stars scattered on the violet card (drawn once).
class _RoutineStars extends Control:
	## Kept to the card's edges and around the moon so they never sit on the text.
	const STARS: PackedVector3Array = [
		Vector3(0.02, 0.14, 3.0), Vector3(0.17, 0.08, 4.0), Vector3(0.19, 0.90, 3.0), Vector3(0.03, 0.88, 2.5),
		Vector3(0.36, 0.02, 2.5), Vector3(0.52, 0.03, 3.5), Vector3(0.44, 1.00, 2.5), Vector3(0.62, 0.98, 3.0),
		Vector3(0.66, 0.06, 2.5),
	]

	func _draw() -> void:
		if size.x < 10.0 or size.y < 10.0:
			return
		var col: Color = Color(1.0, 0.92, 0.70, 0.85)
		for st: Vector3 in STARS:
			var c: Vector2 = Vector2(size.x * st.x, size.y * st.y)
			var r: float = st.z
			var pts: PackedVector2Array = PackedVector2Array()
			for i: int in range(8):
				var ang: float = float(i) * PI * 0.25 - PI * 0.5
				pts.append(c + Vector2(cos(ang), sin(ang)) * (r * 1.6 if i % 2 == 0 else r * 0.45))
			draw_colored_polygon(pts, col)


## Room vignette inside the room card. Art pack: the painted room (ArtAssets.room(room, night)) cover-fitted
## in a rounded storybook frame and brought to life by the RoomFx child: string lights twinkling one by one,
## dust motes drifting in the daylight, lamps glowing and pulsing at night, and a cheap touch per room
## (kettle steam in the kitchen, rain on the library window, fireflies in the garden, snow behind the cabin
## window and the fire flickering, sea glints at the beach and in Istanbul with tea steam, cherry petals in
## Kyoto). Overlays run through a throttled _process only while visible with motion on.
## Fallback (picture missing): the cozy procedural room that fills up over the 50 levels of the room
## (design 8.2 / Day 14): Living Room / Kitchen here, the other rooms in their RoomArt* drawers.
class _RoomArt extends Control:
	const FX_STEP: float = 1.0 / 24.0
	const PIC_SIZE: Vector2 = Vector2(960.0, 644.0)
	## String light bulbs traced from the painted rooms (normalised picture coordinates; day and night pictures
	## line up). Living Room, Attic, Winter Cabin, Beach, Istanbul and Kyoto share one strand.
	const BULBS_SHARED: PackedVector2Array = [
		Vector2(0.013, 0.107), Vector2(0.042, 0.125), Vector2(0.081, 0.138), Vector2(0.120, 0.143),
		Vector2(0.158, 0.139), Vector2(0.206, 0.122), Vector2(0.253, 0.090), Vector2(0.291, 0.049),
		Vector2(0.320, 0.050), Vector2(0.353, 0.081), Vector2(0.389, 0.104), Vector2(0.432, 0.122),
		Vector2(0.480, 0.132), Vector2(0.515, 0.133), Vector2(0.558, 0.128), Vector2(0.601, 0.114),
		Vector2(0.642, 0.092), Vector2(0.685, 0.056), Vector2(0.712, 0.044), Vector2(0.742, 0.080),
		Vector2(0.778, 0.112), Vector2(0.831, 0.141), Vector2(0.878, 0.152), Vector2(0.920, 0.152),
		Vector2(0.960, 0.142), Vector2(0.991, 0.125),
	]
	const BULBS_KITCHEN: PackedVector2Array = [
		Vector2(0.019, 0.115), Vector2(0.066, 0.125), Vector2(0.113, 0.122), Vector2(0.159, 0.108),
		Vector2(0.195, 0.090), Vector2(0.229, 0.065), Vector2(0.259, 0.032), Vector2(0.306, 0.036),
		Vector2(0.344, 0.068), Vector2(0.388, 0.090), Vector2(0.427, 0.103), Vector2(0.466, 0.111),
		Vector2(0.534, 0.110), Vector2(0.577, 0.101), Vector2(0.619, 0.084), Vector2(0.662, 0.060),
		Vector2(0.697, 0.030), Vector2(0.755, 0.036), Vector2(0.787, 0.074), Vector2(0.820, 0.102),
		Vector2(0.852, 0.121), Vector2(0.889, 0.133), Vector2(0.932, 0.138), Vector2(0.971, 0.128),
	]
	const BULBS_LIBRARY: PackedVector2Array = [
		Vector2(0.175, 0.034), Vector2(0.207, 0.055), Vector2(0.241, 0.069), Vector2(0.279, 0.079),
		Vector2(0.324, 0.081), Vector2(0.360, 0.075), Vector2(0.396, 0.059), Vector2(0.436, 0.028),
		Vector2(0.514, 0.019), Vector2(0.549, 0.046), Vector2(0.587, 0.066), Vector2(0.631, 0.078),
		Vector2(0.674, 0.078), Vector2(0.718, 0.061), Vector2(0.752, 0.038), Vector2(0.783, 0.032),
		Vector2(0.805, 0.056), Vector2(0.832, 0.078), Vector2(0.859, 0.094), Vector2(0.894, 0.107),
		Vector2(0.935, 0.114), Vector2(0.983, 0.108),
	]
	const BULBS_GARDEN: PackedVector2Array = [
		Vector2(0.467, 0.438), Vector2(0.498, 0.446), Vector2(0.531, 0.446), Vector2(0.564, 0.439),
		Vector2(0.595, 0.426), Vector2(0.622, 0.410), Vector2(0.663, 0.405), Vector2(0.690, 0.420),
		Vector2(0.727, 0.431), Vector2(0.762, 0.434), Vector2(0.794, 0.433), Vector2(0.830, 0.426),
		Vector2(0.862, 0.416), Vector2(0.897, 0.402), Vector2(0.929, 0.384), Vector2(0.961, 0.361),
	]
	## Lamps that glow and pulse at night, per room: x, y (normalised picture), radius (fraction of height).
	const LAMPS: Array[PackedVector3Array] = [
		[Vector3(0.145, 0.44, 0.30)],
		[Vector3(0.50, 0.23, 0.30), Vector3(0.33, 0.62, 0.16)],
		[Vector3(0.50, 0.40, 0.30)],
		[Vector3(0.12, 0.36, 0.22), Vector3(0.93, 0.80, 0.16)],
		[Vector3(0.70, 0.37, 0.30)],
		[Vector3(0.50, 0.63, 0.34), Vector3(0.28, 0.77, 0.14)],
		[Vector3(0.86, 0.39, 0.28)],
		[Vector3(0.27, 0.22, 0.20)],
		[Vector3(0.09, 0.73, 0.22), Vector3(0.43, 0.48, 0.14)],
	]
	## Daylight dust motes: x, y (normalised frame), speed, size.
	const MOTES: PackedVector4Array = [
		Vector4(0.10, 0.30, 1.0, 2.4), Vector4(0.22, 0.62, 0.7, 1.8), Vector4(0.31, 0.44, 1.2, 2.8),
		Vector4(0.43, 0.70, 0.8, 2.0), Vector4(0.52, 0.36, 1.1, 2.2), Vector4(0.61, 0.55, 0.9, 2.6),
		Vector4(0.70, 0.28, 0.6, 1.8), Vector4(0.78, 0.66, 1.3, 2.4), Vector4(0.86, 0.40, 0.8, 2.0),
		Vector4(0.94, 0.58, 1.0, 2.2), Vector4(0.36, 0.22, 0.9, 1.6), Vector4(0.66, 0.80, 0.7, 2.0),
	]

	var room_index: int = 0:
		set(value):
			room_index = value
			_load_pictures()
			queue_redraw()
	var level_in_room: int = 1:
		set(value):
			level_in_room = value
			queue_redraw()
	## Room card colour outside the rounded frame corners, and the frame's ink line.
	var frame_fill: Color = Color(1.0, 0.984, 0.961)
	var frame_ink: Color = Color(0.306, 0.227, 0.165)
	var _glow_gradient: Gradient
	var _glow_texture: GradientTexture2D
	var _soft: GradientTexture2D
	var _day_pic: Texture2D = null
	var _night_pic: Texture2D = null
	var _fx: Control = null
	var _fx_time: float = 0.0
	var _fx_accum: float = 0.0
	# Cover fit: the frame on screen and the visible part of the picture (normalised).
	var _frame: Rect2 = Rect2()
	var _src: Rect2 = Rect2(0.0, 0.0, 1.0, 1.0)
	var _px: float = 1.0   # screen px per picture px

	func _init() -> void:
		_glow_gradient = Gradient.new()
		_glow_gradient.offsets = PackedFloat32Array([0.0, 1.0])
		_glow_gradient.colors = PackedColorArray([Color(1.0, 1.0, 1.0, 0.3), Color(1.0, 1.0, 1.0, 0.0)])
		_glow_gradient.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CUBIC
		_glow_texture = GradientTexture2D.new()
		_glow_texture.gradient = _glow_gradient
		_glow_texture.fill = GradientTexture2D.FILL_RADIAL
		_glow_texture.fill_from = Vector2(0.5, 0.5)
		_glow_texture.fill_to = Vector2(1.0, 0.5)
		_glow_texture.width = 128
		_glow_texture.height = 128
		var soft_grad: Gradient = Gradient.new()
		soft_grad.offsets = PackedFloat32Array([0.0, 0.4, 1.0])
		soft_grad.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.42), Color(1, 1, 1, 0)])
		_soft = GradientTexture2D.new()
		_soft.gradient = soft_grad
		_soft.fill = GradientTexture2D.FILL_RADIAL
		_soft.fill_from = Vector2(0.5, 0.5)
		_soft.fill_to = Vector2(1.0, 0.5)
		_soft.width = 64
		_soft.height = 64
		_fx = Control.new()
		_fx.name = "RoomFx"
		_fx.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_fx.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_fx.draw.connect(_draw_fx)
		add_child(_fx)
		resized.connect(_on_resized)
		_load_pictures()

	func _on_resized() -> void:
		queue_redraw()
		if _fx != null:
			_fx.queue_redraw()

	func _load_pictures() -> void:
		var room: int = posmod(room_index, Rooms.ROOM_COUNT)
		if room < Rooms.RELEASED_ROOMS:
			_day_pic = ArtAssets.room(room, false)
			_night_pic = ArtAssets.room(room, true)
		else:
			_day_pic = null
			_night_pic = null
		if _fx != null:
			_fx.queue_redraw()

	## The painted room for the current theme (the other time of day when one picture is missing).
	func _picture() -> Texture2D:
		if Palette.is_night():
			return _night_pic if _night_pic != null else _day_pic
		return _day_pic if _day_pic != null else _night_pic

	func _process(delta: float) -> void:
		if _fx == null or _picture() == null or not is_visible_in_tree() or not UiTokens.motion_enabled():
			return
		_fx_accum += delta
		if _fx_accum >= FX_STEP:
			_fx_time += _fx_accum
			_fx_accum = 0.0
			_fx.queue_redraw()

	func _radius() -> float:
		return minf(ROOM_FRAME_RADIUS, minf(size.x, size.y) * 0.25)

	func _fit(pic: Texture2D) -> void:
		_frame = Rect2(Vector2.ZERO, size)
		var tsz: Vector2 = pic.get_size() if pic != null else PIC_SIZE
		var tex_aspect: float = tsz.x / maxf(1.0, tsz.y)
		var frame_aspect: float = _frame.size.x / maxf(1.0, _frame.size.y)
		if frame_aspect < tex_aspect:
			var sw: float = frame_aspect / tex_aspect
			_src = Rect2((1.0 - sw) * 0.5, 0.0, sw, 1.0)
		else:
			# Wide frames crop the floor first so the string lights stay in view.
			var sh: float = tex_aspect / frame_aspect
			_src = Rect2(0.0, (1.0 - sh) * 0.3, 1.0, sh)
		_px = _frame.size.x / maxf(1.0, _src.size.x * tsz.x)

	func _to_screen(uv: Vector2) -> Vector2:
		return _frame.position + (uv - _src.position) / _src.size * _frame.size

	func _draw() -> void:
		var w: float = size.x
		var h: float = size.y
		if w < 10.0 or h < 10.0:
			return
		var night: bool = Palette.is_night()
		var pic: Texture2D = _picture()
		if pic != null:
			_fit(pic)
			var pts: PackedVector2Array = UiDraw.rounded_rect_points(_frame, _radius(), 8)
			if pts.size() > 3:
				pts.resize(pts.size() - 1)
				var uvs: PackedVector2Array = PackedVector2Array()
				for p: Vector2 in pts:
					uvs.append(_src.position + (p - _frame.position) / _frame.size * _src.size)
				draw_colored_polygon(pts, Color.WHITE, uvs, pic)
			return

		# Fallback: the procedural room on a rounded wall.
		var wall: Color = Palette.color("bg").lerp(Palette.color("grid"), 0.35) if night else Palette.color("bg")
		UiDraw.draw_rounded_rect(self, Rect2(Vector2.ZERO, size), _radius(), wall)
		var room: int = posmod(room_index, Rooms.ROOM_COUNT)
		match room:
			2:
				RoomArtLibrary.draw(self, w, h, level_in_room, night)
				return
			3:
				RoomArtGarden.draw(self, w, h, level_in_room, night)
				return
			4:
				RoomArtAttic.draw(self, w, h, level_in_room, night)
				return
			5:
				RoomArtWinterCabin.draw(self, w, h, level_in_room, night)
				return
			6:
				RoomArtBeach.draw(self, w, h, level_in_room, night)
				return
			7:
				RoomArtIstanbul.draw(self, w, h, level_in_room, night)
				return
			8:
				RoomArtKyoto.draw(self, w, h, level_in_room, night)
				return

		var text_col: Color = Palette.color("text")
		var grid_col: Color = Palette.color("grid")
		var bg_col: Color = Palette.color("bg")
		var lamp_col: Color = Palette.color("lamp")
		var ink: Color = Color(text_col.r, text_col.g, text_col.b, 0.55 if night else 0.45)
		var u: float = minf(w, h * 1.6) / 100.0   # scale unit

		if room == 1:
			_draw_kitchen(w, h, u, night, bg_col, grid_col, lamp_col, ink)
		else:
			_draw_living_room(w, h, u, night, bg_col, grid_col, lamp_col, ink)

	func _draw_living_room(w: float, h: float, u: float, night: bool, bg_col: Color, grid_col: Color,
			lamp_col: Color, ink: Color) -> void:
		var lamp_x: float = w * 0.84
		var shade_y: float = h * 0.34

		# Floor.
		var floor_y: float = h * 0.70
		var floor_box: StyleBoxFlat = StyleBoxFlat.new()
		floor_box.bg_color = grid_col.lightened(0.06) if night else grid_col
		floor_box.corner_radius_bottom_left = 22
		floor_box.corner_radius_bottom_right = 22
		floor_box.corner_detail = 10
		draw_style_box(floor_box, Rect2(Vector2(2.0, floor_y), Vector2(w - 4.0, h - floor_y - 2.0)))
		draw_line(Vector2(2.0, floor_y), Vector2(w - 2.0, floor_y), Color(ink.r, ink.g, ink.b, 0.18), 2.0, true)

		# Warm lamp glow at night: a smooth radial gradient over wall and floor.
		_glow_gradient.set_color(0, Color(lamp_col.r, lamp_col.g, lamp_col.b, 0.30))
		_glow_gradient.set_color(1, Color(lamp_col.r, lamp_col.g, lamp_col.b, 0.0))
		if night:
			var glow_r: float = minf(u * 26.0, minf(w - lamp_x, h * 0.5) * 1.6)
			var glow_c: Vector2 = Vector2(lamp_x, shade_y + u * 3.0)
			draw_texture_rect(_glow_texture, Rect2(glow_c - Vector2(glow_r, glow_r), Vector2(glow_r, glow_r) * 2.0), false)

		_draw_window(Rect2(Vector2(w * 0.10, h * 0.13), Vector2(w * 0.28, h * 0.40)), night, bg_col, grid_col, lamp_col, u)

		if level_in_room >= 50:
			_draw_string_lights(w, h, u, night, lamp_col)
		if level_in_room >= 20:
			_draw_shelf(Vector2(w * 0.47, h * 0.30), u, ink)
		if level_in_room >= 10:
			_draw_rug(Vector2(w * 0.50, h * 0.83), Vector2(u * 30.0, u * 6.4), night)
		if level_in_room >= 30:
			_draw_plant(Vector2(w * 0.08, floor_y + u * 6.0), u, ink)
		if level_in_room >= 40:
			_draw_cat_bed_and_yarn(Vector2(w * 0.70, h * 0.88), u)
		_draw_lamp(lamp_x, shade_y, floor_y + u * 3.0, u, night, lamp_col, ink)
		_draw_cat(Vector2(w * 0.48, h * 0.80), u, ink, night)

	func _draw_kitchen(w: float, h: float, u: float, night: bool, bg_col: Color, grid_col: Color,
			lamp_col: Color, ink: Color) -> void:
		var floor_y: float = h * 0.70
		var counter_x: float = w * 0.05
		var counter_w: float = minf(w * 0.34, u * 39.0)
		var counter_end: float = counter_x + counter_w
		var table_x: float = w * 0.815
		var table_left: float = table_x - u * 14.5
		var mid_x: float = (counter_end + table_left) * 0.5
		var lamp_x: float = table_x
		var shade_y: float = maxf(h * 0.24, floor_y - u * 28.0)

		_draw_kitchen_floor(w, h, floor_y, u, night, grid_col, ink)

		# Warm pendant lamp glow at night over wall and floor.
		_glow_gradient.set_color(0, Color(lamp_col.r, lamp_col.g, lamp_col.b, 0.30))
		_glow_gradient.set_color(1, Color(lamp_col.r, lamp_col.g, lamp_col.b, 0.0))
		if night:
			var glow_r: float = minf(u * 28.0, minf(w - lamp_x + u * 12.0, h * 0.55) * 1.5)
			var glow_c: Vector2 = Vector2(lamp_x, shade_y + u * 3.0)
			draw_texture_rect(_glow_texture, Rect2(glow_c - Vector2(glow_r, glow_r), Vector2(glow_r, glow_r) * 2.0), false)

		var win_w: float = maxf(u * 12.0, minf((table_left - counter_end) * 0.78, u * 26.0))
		var win_r: Rect2 = Rect2(Vector2(mid_x - win_w * 0.5, h * 0.16), Vector2(win_w, h * 0.34))
		_draw_kitchen_window(win_r, night, bg_col, grid_col, lamp_col, u)

		if level_in_room >= 50:
			_draw_string_lights(w, h, u, night, lamp_col)
		if level_in_room >= 30:
			_draw_herb_pots(win_r, u, night, ink)
			_draw_utensil_rail(counter_x, counter_w, h * 0.23, u, night, grid_col, ink)
		if level_in_room >= 10:
			var rug_half: Vector2 = Vector2(minf(counter_w * 0.42, u * 13.0), u * 3.6)
			_draw_kitchen_rug(Vector2(counter_x + counter_w * 0.5, floor_y + u * 10.5), rug_half, u, night, bg_col, ink)
		if level_in_room >= 20:
			_draw_counter_and_stove(counter_x, counter_w, floor_y, u, night, bg_col, grid_col, lamp_col, ink)
			var table_top_y: float = floor_y - u * 4.5
			_draw_table_and_chairs(table_x, table_top_y, floor_y, u, night, bg_col, ink)
			if level_in_room >= 50:
				_draw_bread_basket_bed(table_x, table_top_y, u, night, bg_col, ink)
		if level_in_room >= 40:
			_draw_tarcin_bed_and_yarn(Vector2(mid_x, floor_y + u * 9.5), u, night, ink)
		_draw_hanging_lamp(lamp_x, shade_y, floor_y + u * 6.8, u, night, lamp_col, ink)

	func _draw_kitchen_floor(w: float, h: float, floor_y: float, u: float, night: bool,
			grid_col: Color, ink: Color) -> void:
		var floor_cols: PackedColorArray = RoomTheme.floor_colors(1, night)
		var tile_light: Color = floor_cols[0].lightened(0.06) if night else floor_cols[0]
		var tile_dark: Color = floor_cols[1]
		var floor_w: float = maxf(w - 4.0, 2.0)
		var floor_h: float = maxf(h - floor_y - 2.0, 2.0)
		var corner_r: int = int(minf(22.0, minf(floor_w * 0.5, floor_h)))

		# Subtle wall baseboard strip just above the floor line.
		var trim_h: float = maxf(2.0, u * 1.4)
		var trim_col: Color = grid_col.lightened(0.10) if night else grid_col.darkened(0.05)
		draw_rect(Rect2(Vector2(2.0, floor_y - trim_h), Vector2(floor_w, trim_h)),
			Color(trim_col.r, trim_col.g, trim_col.b, 0.55), true)

		# Base rounded floor panel in light tile tone.
		var floor_box: StyleBoxFlat = StyleBoxFlat.new()
		floor_box.bg_color = tile_light
		floor_box.corner_radius_bottom_left = corner_r
		floor_box.corner_radius_bottom_right = corner_r
		floor_box.corner_detail = 10
		draw_style_box(floor_box, Rect2(Vector2(2.0, floor_y), Vector2(floor_w, floor_h)))

		# Flat, perspective-free soft checker tiles.
		var rows: int = 2 if floor_h < 68.0 else 3
		var tile_h: float = floor_h / float(rows)
		var cols: int = maxi(6, int(round(floor_w / maxf(tile_h * 1.08, 1.0))))
		var tile_w: float = floor_w / float(cols)
		for row: int in rows:
			for col: int in cols:
				if (row + col) % 2 == 1:
					var tile_rect: Rect2 = Rect2(
						Vector2(2.0 + float(col) * tile_w, floor_y + float(row) * tile_h),
						Vector2(tile_w, tile_h)
					)
					if row == rows - 1 and (col == 0 or col == cols - 1):
						var corner_box: StyleBoxFlat = StyleBoxFlat.new()
						corner_box.bg_color = tile_dark
						corner_box.corner_detail = 10
						var tile_r: int = int(minf(float(corner_r), minf(tile_w, tile_h)))
						if col == 0:
							corner_box.corner_radius_bottom_left = tile_r
						else:
							corner_box.corner_radius_bottom_right = tile_r
						draw_style_box(corner_box, tile_rect)
					else:
						draw_rect(tile_rect, tile_dark, true)

		draw_line(Vector2(2.0, floor_y), Vector2(w - 2.0, floor_y), Color(ink.r, ink.g, ink.b, 0.22), 2.0, true)

	func _draw_kitchen_window(r: Rect2, night: bool, bg_col: Color, grid_col: Color, lamp_col: Color,
			u: float) -> void:
		var frame_col: Color = grid_col.lightened(0.18) if night else grid_col.darkened(0.10)
		var sky: Color = bg_col.darkened(0.35) if night else Palette.blanket_color(3).lightened(0.35)
		var box: StyleBoxFlat = StyleBoxFlat.new()
		box.bg_color = sky
		var top_rad: int = maxi(4, int(u * 2.2))
		box.corner_radius_top_left = top_rad
		box.corner_radius_top_right = top_rad
		box.corner_radius_bottom_left = 4
		box.corner_radius_bottom_right = 4
		box.corner_detail = 10
		box.set_border_width_all(maxi(2, int(u * 1.5)))
		box.border_color = frame_col
		draw_style_box(box, r)

		var c: Vector2 = r.position + Vector2(r.size.x * 0.66, r.size.y * 0.34)
		if night:
			draw_circle(c, u * 3.8, lamp_col)
			draw_circle(c + Vector2(u * 1.6, -u * 1.1), u * 3.2, sky)
			var stars: Array[Vector2] = [
				Vector2(0.24, 0.28), Vector2(0.42, 0.44), Vector2(0.28, 0.64),
				Vector2(0.76, 0.62), Vector2(0.55, 0.24),
			]
			for i: int in stars.size():
				var sr: float = u * (0.75 if i % 2 == 0 else 0.55)
				draw_circle(r.position + r.size * stars[i], sr, Color(lamp_col.r, lamp_col.g, lamp_col.b, 0.9))
		else:
			var sun: Color = Palette.blanket_color(4)
			draw_circle(c, u * 4.8, Color(sun.r, sun.g, sun.b, 0.35))
			draw_circle(c, u * 3.4, sun)
			var cloud: Color = Color(1.0, 1.0, 1.0, 0.85)
			var cc: Vector2 = r.position + Vector2(r.size.x * 0.32, r.size.y * 0.56)
			draw_circle(cc, u * 2.2, cloud)
			draw_circle(cc + Vector2(u * 2.3, u * 0.5), u * 1.7, cloud)
			draw_circle(cc + Vector2(-u * 2.1, u * 0.6), u * 1.6, cloud)

		# Subtle cafe curtain valance along the top inner edge.
		var valance_col: Color = Palette.blanket_color(4).lerp(bg_col, 0.55) if not night else grid_col.lightened(0.22)
		var inset: float = maxf(2.0, u * 1.5)
		var val_w: float = r.size.x - inset * 2.0
		var scallops: int = 5
		if val_w > 6.0:
			var step_w: float = val_w / float(scallops)
			var sc_r: float = minf(step_w * 0.5, u * 1.8)
			var val_y: float = r.position.y + inset
			var val_fill: Color = Color(valance_col.r, valance_col.g, valance_col.b, 0.72)
			for i: int in scallops:
				var sc_x: float = r.position.x + inset + (float(i) + 0.5) * step_w
				var arc_pts: PackedVector2Array = PackedVector2Array()
				for k: int in 9:
					var a: float = PI * float(k) / 8.0
					arc_pts.append(Vector2(sc_x + cos(a) * sc_r, val_y + sin(a) * sc_r))
				draw_colored_polygon(arc_pts, val_fill)

		# Mullions and sill.
		var mid_x: float = r.position.x + r.size.x * 0.5
		var mull_w: float = maxf(1.5, u * 1.1)
		draw_line(Vector2(mid_x, r.position.y + inset), Vector2(mid_x, r.end.y), frame_col, mull_w, true)
		var mid_y: float = r.position.y + r.size.y * 0.56
		draw_line(Vector2(r.position.x, mid_y), Vector2(r.end.x, mid_y), frame_col, mull_w, true)
		var sill: StyleBoxFlat = StyleBoxFlat.new()
		sill.bg_color = frame_col
		sill.set_corner_radius_all(maxi(2, int(u)))
		draw_style_box(sill, Rect2(Vector2(r.position.x - u * 2.2, r.end.y - u * 0.4), Vector2(r.size.x + u * 4.4, u * 2.2)))

	func _draw_hanging_lamp(x: float, shade_y: float, floor_target_y: float, u: float, night: bool,
			lamp_col: Color, ink: Color) -> void:
		var cord_col: Color = Color(ink.r, ink.g, ink.b, 0.78)
		var line_w: float = maxf(1.5, u * 0.55)
		var dome_rx: float = u * 7.2
		var dome_ry: float = u * 4.6
		var rim_y: float = shade_y + u * 1.8

		# Soft warm light cone at night onto the dining nook.
		if night:
			var cone: PackedVector2Array = PackedVector2Array([
				Vector2(x - dome_rx * 0.85, rim_y),
				Vector2(x + dome_rx * 0.85, rim_y),
				Vector2(x + dome_rx * 2.4, floor_target_y),
				Vector2(x - dome_rx * 2.4, floor_target_y),
			])
			draw_colored_polygon(cone, Color(lamp_col.r, lamp_col.g, lamp_col.b, 0.10))

		# Cord from ceiling to lamp socket.
		draw_line(Vector2(x, 2.0), Vector2(x, rim_y - dome_ry - u * 0.8), cord_col, line_w, true)
		var cap: StyleBoxFlat = StyleBoxFlat.new()
		cap.bg_color = cord_col
		cap.corner_radius_bottom_left = maxi(2, int(u * 1.0))
		cap.corner_radius_bottom_right = maxi(2, int(u * 1.0))
		draw_style_box(cap, Rect2(Vector2(x - u * 2.2, 2.0), Vector2(u * 4.4, u * 1.4)))

		# Warm bulb peeking underneath the dome rim.
		var bulb_col: Color = lamp_col if night else lamp_col.lightened(0.25)
		draw_circle(Vector2(x, rim_y + u * 0.3), u * 1.7, bulb_col)

		# Pendant enamel dome shade.
		var dome: PackedVector2Array = PackedVector2Array()
		var segs: int = 18
		for i: int in segs + 1:
			var a: float = PI + PI * float(i) / float(segs)
			dome.append(Vector2(x + cos(a) * dome_rx, rim_y + sin(a) * dome_ry))
		var shade_col: Color = lamp_col.lerp(Palette.blanket_color(0), 0.35) if night else Palette.blanket_color(0)
		draw_colored_polygon(dome, shade_col)
		draw_polyline(_closed(dome), shade_col.darkened(0.20), maxf(1.5, u * 0.45), true)

		# Small socket neck on top of the dome.
		var neck: StyleBoxFlat = StyleBoxFlat.new()
		neck.bg_color = cord_col
		neck.set_corner_radius_all(maxi(1, int(u * 0.6)))
		draw_style_box(neck, Rect2(Vector2(x - u * 1.3, rim_y - dome_ry - u * 1.2), Vector2(u * 2.6, u * 1.6)))

	func _draw_kitchen_rug(center: Vector2, half: Vector2, u: float, night: bool, bg_col: Color,
			ink: Color) -> void:
		var rug_col: Color = Palette.blanket_color(5)
		var stripe_col: Color = Palette.blanket_color(4).lerp(bg_col, 0.25) if not night else rug_col.lightened(0.18)
		var r: Rect2 = Rect2(center - half, half * 2.0)

		# Woven fringes on left and right ends.
		var fringe_col: Color = Color(ink.r, ink.g, ink.b, 0.42)
		var fringe_len: float = u * 1.3
		for i: int in 4:
			var fy: float = r.position.y + r.size.y * (0.20 + float(i) * 0.20)
			draw_line(Vector2(r.position.x - fringe_len, fy), Vector2(r.position.x + 1.0, fy), fringe_col, maxf(1.2, u * 0.35), true)
			draw_line(Vector2(r.end.x - 1.0, fy), Vector2(r.end.x + fringe_len, fy), fringe_col, maxf(1.2, u * 0.35), true)

		var mat: StyleBoxFlat = StyleBoxFlat.new()
		mat.bg_color = rug_col
		mat.set_corner_radius_all(maxi(4, int(u * 1.6)))
		mat.corner_detail = 8
		mat.set_border_width_all(maxi(1, int(u * 0.35)))
		mat.border_color = rug_col.darkened(0.18)
		draw_style_box(mat, r)

		# Woven end stripes and inner stitch hint.
		var stripe_w: float = maxf(2.0, u * 1.2)
		var inset_y: float = maxf(2.0, u * 0.6)
		var sh: float = maxf(2.0, r.size.y - inset_y * 2.0)
		draw_rect(Rect2(Vector2(r.position.x + u * 2.4, r.position.y + inset_y), Vector2(stripe_w, sh)), stripe_col, true)
		draw_rect(Rect2(Vector2(r.end.x - u * 2.4 - stripe_w, r.position.y + inset_y), Vector2(stripe_w, sh)), stripe_col, true)
		var inner_r: Rect2 = r.grow(-u * 1.0)
		if inner_r.size.x > 4.0 and inner_r.size.y > 2.0:
			draw_rect(inner_r, Color(stripe_col.r, stripe_col.g, stripe_col.b, 0.35), false, maxf(1.2, u * 0.35))

	func _draw_counter_and_stove(x: float, cw: float, floor_y: float, u: float, night: bool,
			bg_col: Color, grid_col: Color, lamp_col: Color, ink: Color) -> void:
		var base_y: float = floor_y + u * 3.0
		var ch: float = u * 14.5
		var top_y: float = base_y - ch
		var cab_w: float = cw * 0.54
		var stove_x: float = x + cab_w
		var stove_w: float = cw - cab_w
		var line_w: float = maxf(1.4, u * 0.42)
		var wood_col: Color = Palette.blanket_color(0).lerp(Palette.blanket_color(4), 0.45).darkened(0.24 if night else 0.14)
		var cab_col: Color = grid_col.lightened(0.14) if night else bg_col.lerp(grid_col, 0.55)
		var stove_col: Color = grid_col.lightened(0.22) if night else bg_col.darkened(0.03)
		var border_col: Color = Color(ink.r, ink.g, ink.b, 0.65)

		# Left cabinet body.
		var cab_box: StyleBoxFlat = StyleBoxFlat.new()
		cab_box.bg_color = cab_col
		cab_box.corner_radius_bottom_left = maxi(2, int(u * 0.8))
		cab_box.set_border_width_all(maxi(1, int(line_w)))
		cab_box.border_color = border_col
		draw_style_box(cab_box, Rect2(Vector2(x, top_y + u * 1.4), Vector2(cab_w, ch - u * 1.4)))

		# Two cabinet door panels with round knobs.
		var door_pad: float = u * 1.4
		var door_gap: float = u * 1.0
		var door_w: float = maxf(2.0, (cab_w - door_pad * 2.0 - door_gap) * 0.5)
		var door_y: float = top_y + u * 3.4
		var door_h: float = maxf(3.0, ch - u * 5.0)
		var door_outline: Color = Color(ink.r, ink.g, ink.b, 0.30)
		for i: int in 2:
			var dx: float = x + door_pad + float(i) * (door_w + door_gap)
			var dr: Rect2 = Rect2(Vector2(dx, door_y), Vector2(door_w, door_h))
			draw_rect(dr, Color(wood_col.r, wood_col.g, wood_col.b, 0.12), true)
			draw_rect(dr, door_outline, false, maxf(1.2, u * 0.35))
			var knob_x: float = dr.end.x - u * 1.2 if i == 0 else dr.position.x + u * 1.2
			draw_circle(Vector2(knob_x, door_y + door_h * 0.45), maxf(1.3, u * 0.55), border_col)

		# Wooden countertop slab overhanging the cabinet.
		var slab: StyleBoxFlat = StyleBoxFlat.new()
		slab.bg_color = wood_col
		slab.set_corner_radius_all(maxi(2, int(u * 0.7)))
		slab.set_border_width_all(maxi(1, int(line_w)))
		slab.border_color = border_col
		draw_style_box(slab, Rect2(Vector2(x - u * 0.8, top_y), Vector2(cab_w + u * 1.2, u * 2.0)))

		# Right built-in stove / oven unit.
		var stove_box: StyleBoxFlat = StyleBoxFlat.new()
		stove_box.bg_color = stove_col
		stove_box.corner_radius_top_right = maxi(2, int(u * 0.7))
		stove_box.corner_radius_bottom_right = maxi(2, int(u * 0.8))
		stove_box.set_border_width_all(maxi(1, int(line_w)))
		stove_box.border_color = border_col
		draw_style_box(stove_box, Rect2(Vector2(stove_x, top_y), Vector2(stove_w, ch)))

		# Stove burner knobs.
		var knob_y: float = top_y + u * 1.6
		for i: int in 3:
			var kx: float = stove_x + stove_w * (0.24 + float(i) * 0.26)
			draw_circle(Vector2(kx, knob_y), maxf(1.4, u * 0.65), border_col)

		# Oven door, handle, and warm glass window.
		var ov_pad: float = u * 1.6
		var ov_r: Rect2 = Rect2(
			Vector2(stove_x + ov_pad, top_y + u * 3.4),
			Vector2(maxf(4.0, stove_w - ov_pad * 2.0), maxf(4.0, ch - u * 5.0))
		)
		draw_line(Vector2(ov_r.position.x + u * 0.8, ov_r.position.y + u * 0.8),
			Vector2(ov_r.end.x - u * 0.8, ov_r.position.y + u * 0.8), border_col, maxf(1.8, u * 0.6), true)
		var win_box: StyleBoxFlat = StyleBoxFlat.new()
		win_box.bg_color = bg_col.darkened(0.45) if night else Palette.color("text").lerp(grid_col, 0.30)
		win_box.set_corner_radius_all(maxi(2, int(u * 0.9)))
		win_box.set_border_width_all(maxi(1, int(u * 0.35)))
		win_box.border_color = border_col
		var glass_r: Rect2 = Rect2(
			Vector2(ov_r.position.x + u * 0.6, ov_r.position.y + u * 2.2),
			Vector2(maxf(3.0, ov_r.size.x - u * 1.2), maxf(3.0, ov_r.size.y - u * 2.8))
		)
		draw_style_box(win_box, glass_r)
		var glow_r: Rect2 = glass_r.grow(-u * 0.7)
		if glow_r.size.x > 2.0 and glow_r.size.y > 2.0:
			draw_rect(glow_r, Color(lamp_col.r, lamp_col.g, lamp_col.b, 0.34 if night else 0.22), true)

		# Burner grate bar on top of the stove.
		var grate_col: Color = Color(ink.r, ink.g, ink.b, 0.80)
		draw_line(Vector2(stove_x + u * 1.8, top_y - u * 0.5), Vector2(stove_x + stove_w - u * 1.8, top_y - u * 0.5),
			grate_col, maxf(1.8, u * 0.65), true)

		# Cozy kettle sitting on the stove + small static steam wisp.
		_draw_kettle(Vector2(stove_x + stove_w * 0.50, top_y - u * 0.8), u, night, bg_col, lamp_col, ink)

	func _draw_kettle(base_c: Vector2, u: float, night: bool, bg_col: Color, lamp_col: Color,
			ink: Color) -> void:
		var kettle_col: Color = Palette.blanket_color(1)
		if night:
			kettle_col = kettle_col.darkened(0.08)
		var line_w: float = maxf(1.4, u * 0.42)
		var body_rx: float = u * 3.8
		var body_ry: float = u * 4.4

		# Spout pointing right toward open wall space.
		var spout: PackedVector2Array = PackedVector2Array([
			base_c + Vector2(body_rx * 0.72, -u * 2.4),
			base_c + Vector2(body_rx + u * 2.1, -u * 4.2),
			base_c + Vector2(body_rx + u * 1.7, -u * 5.0),
			base_c + Vector2(body_rx * 0.60, -u * 3.5),
		])
		draw_colored_polygon(spout, kettle_col.darkened(0.06))
		draw_polyline(_closed(spout), ink, line_w, true)

		# Arched handle over the top.
		draw_arc(base_c + Vector2(0.0, -u * 3.4), u * 3.0, PI * 1.12, PI * 1.88, 14, ink, maxf(1.6, u * 0.55), true)

		# Rounded flat-bottom kettle body.
		var body: PackedVector2Array = PackedVector2Array()
		var segs: int = 16
		for i: int in segs + 1:
			var a: float = PI + PI * float(i) / float(segs)
			body.append(base_c + Vector2(cos(a) * body_rx, sin(a) * body_ry))
		draw_colored_polygon(body, kettle_col)
		draw_polyline(_closed(body), ink, line_w, true)

		# Lid rim and knob.
		draw_line(base_c + Vector2(-u * 1.8, -body_ry + u * 0.5), base_c + Vector2(u * 1.8, -body_ry + u * 0.5),
			ink, line_w, true)
		var knob_c: Vector2 = base_c + Vector2(0.0, -body_ry - u * 0.45)
		draw_circle(knob_c, u * 0.75, kettle_col.darkened(0.18))
		draw_arc(knob_c, u * 0.75, 0.0, TAU, 10, ink, maxf(1.0, u * 0.3), true)

		# Ceramic highlight dot.
		draw_circle(base_c + Vector2(-u * 1.4, -u * 2.0), u * 0.75, Color(1.0, 1.0, 1.0, 0.45 if not night else 0.22))

		# Small gentle static steam wisps rising from the spout.
		var steam_base: Vector2 = base_c + Vector2(body_rx + u * 2.0, -u * 5.2)
		var day_mist: Color = Palette.blanket_color(3).lerp(bg_col, 0.32)
		var steam_col: Color = Color(lamp_col.r, lamp_col.g, lamp_col.b, 0.36) if night \
			else Color(day_mist.r, day_mist.g, day_mist.b, 0.65)
		var wisp1: PackedVector2Array = PackedVector2Array()
		var wisp2: PackedVector2Array = PackedVector2Array()
		for i: int in 9:
			var t: float = float(i) / 8.0
			wisp1.append(steam_base + Vector2(sin(t * TAU * 0.85) * u * 1.1 + t * u * 0.8, -t * u * 6.4))
			wisp2.append(steam_base + Vector2(u * 1.7 + sin(t * TAU * 0.85 + 1.4) * u * 0.85 + t * u * 0.6, -u * 1.0 - t * u * 4.6))
		draw_polyline(wisp1, steam_col, maxf(1.5, u * 0.52), true)
		draw_polyline(wisp2, Color(steam_col.r, steam_col.g, steam_col.b, steam_col.a * 0.72), maxf(1.2, u * 0.42), true)
		draw_circle(wisp1[8] + Vector2(u * 0.3, -u * 0.5), u * 0.9, Color(steam_col.r, steam_col.g, steam_col.b, steam_col.a * 0.45))

	func _draw_table_and_chairs(table_x: float, table_top_y: float, floor_y: float, u: float,
			night: bool, bg_col: Color, ink: Color) -> void:
		var leg_bot_y: float = floor_y + u * 6.8
		var wood: Color = Palette.blanket_color(0).lerp(Palette.blanket_color(4), 0.55).darkened(0.24 if night else 0.16)
		var chair_wood: Color = wood.darkened(0.08)
		var cushion_col: Color = Palette.blanket_color(4) if not night else Palette.blanket_color(4).darkened(0.10)
		var border_col: Color = Color(ink.r, ink.g, ink.b, 0.65)
		var line_w: float = maxf(1.4, u * 0.42)
		var leg_w: float = maxf(2.0, u * 1.35)

		# Two cozy chairs tucked on the left and right of the table.
		var seat_y: float = floor_y + u * 0.4
		var back_top_y: float = table_top_y - u * 5.2
		var sides: Array[int] = [-1, 1]
		for side: int in sides:
			var s: float = float(side)
			var outer_x: float = table_x + s * u * 13.4
			var inner_x: float = table_x + s * u * 7.6
			var min_x: float = minf(outer_x, inner_x)
			var seat_w: float = absf(outer_x - inner_x)
			var post_r: Rect2 = Rect2(Vector2(outer_x - leg_w * 0.5, back_top_y), Vector2(leg_w, leg_bot_y - back_top_y))
			draw_rect(post_r, chair_wood, true)
			draw_rect(post_r, border_col, false, line_w * 0.8)
			draw_circle(Vector2(outer_x, back_top_y), leg_w * 0.72, chair_wood)
			var front_x: float = table_x + s * u * 8.4
			var fleg_r: Rect2 = Rect2(Vector2(front_x - leg_w * 0.5, seat_y + u * 1.2), Vector2(leg_w, leg_bot_y - (seat_y + u * 1.2)))
			draw_rect(fleg_r, chair_wood, true)
			draw_rect(fleg_r, border_col, false, line_w * 0.8)
			var seat_box: StyleBoxFlat = StyleBoxFlat.new()
			seat_box.bg_color = chair_wood
			seat_box.set_corner_radius_all(maxi(2, int(u * 0.6)))
			seat_box.set_border_width_all(maxi(1, int(line_w * 0.8)))
			seat_box.border_color = border_col
			draw_style_box(seat_box, Rect2(Vector2(min_x, seat_y), Vector2(seat_w, u * 1.5)))
			var pad_box: StyleBoxFlat = StyleBoxFlat.new()
			pad_box.bg_color = cushion_col
			pad_box.set_corner_radius_all(maxi(2, int(u * 0.7)))
			draw_style_box(pad_box, Rect2(Vector2(min_x + u * 0.7, seat_y - u * 0.7), Vector2(maxf(2.0, seat_w - u * 1.4), u * 1.0)))

		# Kitchen dining table in front of the tucked chair seats.
		var table_w: float = u * 18.0
		var table_x0: float = table_x - table_w * 0.5
		var leg_xs: Array[float] = [table_x0 + u * 1.6, table_x0 + table_w - u * 1.6 - leg_w]
		for lx: float in leg_xs:
			var tleg_r: Rect2 = Rect2(Vector2(lx, table_top_y + u * 2.2), Vector2(leg_w, leg_bot_y - (table_top_y + u * 2.2)))
			draw_rect(tleg_r, wood.darkened(0.06), true)
			draw_rect(tleg_r, border_col, false, line_w * 0.8)
		var apron_r: Rect2 = Rect2(Vector2(table_x0 + u * 1.6, table_top_y + u * 1.8), Vector2(table_w - u * 3.2, u * 1.4))
		draw_rect(apron_r, wood.darkened(0.10), true)
		draw_rect(apron_r, border_col, false, line_w * 0.7)
		var top_box: StyleBoxFlat = StyleBoxFlat.new()
		top_box.bg_color = wood
		top_box.set_corner_radius_all(maxi(2, int(u * 0.9)))
		top_box.set_border_width_all(maxi(1, int(line_w)))
		top_box.border_color = border_col
		draw_style_box(top_box, Rect2(Vector2(table_x0, table_top_y), Vector2(table_w, u * 2.1)))
		var runner_col: Color = bg_col.lerp(Palette.blanket_color(3), 0.35) if not night else Palette.blanket_color(3).darkened(0.15)
		draw_rect(Rect2(Vector2(table_x - u * 5.2, table_top_y + u * 0.3), Vector2(u * 10.4, u * 1.5)),
			Color(runner_col.r, runner_col.g, runner_col.b, 0.75), true)

	func _draw_herb_pots(win_r: Rect2, u: float, night: bool, ink: Color) -> void:
		var sill_y: float = win_r.end.y - u * 0.4
		var leaf_base: Color = Palette.color("positive")
		if night:
			leaf_base = leaf_base.darkened(0.10)
		var fracs: Array[float] = [0.22, 0.50, 0.78]
		var heights: Array[float] = [2.5, 3.0, 2.3]
		var pot_cols: Array[Color] = [
			Palette.blanket_color(0).darkened(0.14),
			Palette.blanket_color(4).darkened(0.08),
			Palette.blanket_color(0).darkened(0.08),
		]
		var line_w: float = maxf(1.2, u * 0.35)
		for i: int in 3:
			var px: float = win_r.position.x + win_r.size.x * fracs[i]
			var ph: float = u * heights[i]
			var pw: float = u * 1.65
			var pot_top: float = sill_y - ph
			var lcol: Color = leaf_base if i == 0 else (leaf_base.darkened(0.10) if i == 1 else leaf_base.lightened(0.08))
			var sprigs: Array[Vector2] = [Vector2(-1.4, -1.6), Vector2(0.0, -2.6), Vector2(1.4, -1.5)]
			if i == 1:
				sprigs = [Vector2(-1.1, -2.2), Vector2(0.0, -3.4), Vector2(1.1, -2.2)]
			for sp: Vector2 in sprigs:
				draw_colored_polygon(_ellipse(Vector2(px, pot_top) + sp * u, Vector2(u * 0.95, u * 1.55), 12), lcol)
			var pot: PackedVector2Array = PackedVector2Array([
				Vector2(px - pw, pot_top),
				Vector2(px + pw, pot_top),
				Vector2(px + pw * 0.76, sill_y),
				Vector2(px - pw * 0.76, sill_y),
			])
			draw_colored_polygon(pot, pot_cols[i])
			draw_polyline(_closed(pot), Color(ink.r, ink.g, ink.b, 0.45), line_w, true)
			draw_line(Vector2(px - pw * 1.12, pot_top), Vector2(px + pw * 1.12, pot_top),
				pot_cols[i].darkened(0.14), maxf(1.5, u * 0.6), true)

	func _draw_utensil_rail(counter_x: float, counter_w: float, rail_y: float, u: float, night: bool,
			grid_col: Color, ink: Color) -> void:
		var x0: float = counter_x + u * 1.4
		var x1: float = counter_x + counter_w * 0.62
		var bar_col: Color = Color(ink.r, ink.g, ink.b, 0.72)
		var line_w: float = maxf(1.4, u * 0.42)
		var rail_w: float = maxf(1.8, u * 0.65)
		draw_line(Vector2(x0, rail_y), Vector2(x1, rail_y), bar_col, rail_w, true)
		draw_circle(Vector2(x0, rail_y), u * 0.85, bar_col)
		draw_circle(Vector2(x1, rail_y), u * 0.85, bar_col)

		var span: float = x1 - x0
		var pan_dark: Color = grid_col.lightened(0.20) if night else Palette.color("text").lerp(grid_col, 0.28)
		var copper: Color = Palette.blanket_color(0).darkened(0.18 if night else 0.14)
		var wood: Color = Palette.blanket_color(4).lerp(Palette.blanket_color(0), 0.4).darkened(0.22 if night else 0.14)

		# 1) Frying pan / skillet.
		var p1x: float = x0 + span * 0.16
		draw_line(Vector2(p1x, rail_y), Vector2(p1x, rail_y + u * 4.2), bar_col, maxf(1.6, u * 0.55), true)
		var p1c: Vector2 = Vector2(p1x, rail_y + u * 6.8)
		draw_circle(p1c, u * 2.9, pan_dark)
		draw_circle(p1c, u * 2.0, pan_dark.lightened(0.12))
		draw_arc(p1c, u * 2.9, 0.0, TAU, 18, ink, line_w, true)

		# 2) Warm copper saucepan.
		var p2x: float = x0 + span * 0.46
		draw_line(Vector2(p2x, rail_y), Vector2(p2x, rail_y + u * 3.4), bar_col, maxf(1.5, u * 0.5), true)
		var p2c: Vector2 = Vector2(p2x, rail_y + u * 5.6)
		draw_circle(p2c, u * 2.3, copper)
		draw_arc(p2c, u * 1.4, PI * 1.15, PI * 1.65, 8, Color(1.0, 1.0, 1.0, 0.32 if not night else 0.18), maxf(1.2, u * 0.38), true)
		draw_arc(p2c, u * 2.3, 0.0, TAU, 16, ink, line_w, true)

		# 3) Ladle.
		var p3x: float = x0 + span * 0.72
		draw_line(Vector2(p3x, rail_y), Vector2(p3x, rail_y + u * 5.8), bar_col, maxf(1.3, u * 0.42), true)
		var ladle: PackedVector2Array = PackedVector2Array()
		for i: int in 11:
			var a: float = PI * float(i) / 10.0
			ladle.append(Vector2(p3x + cos(a) * u * 1.45, rail_y + u * 5.8 + sin(a) * u * 1.25))
		draw_colored_polygon(ladle, copper.lightened(0.12))
		draw_polyline(_closed(ladle), ink, maxf(1.1, u * 0.35), true)

		# 4) Wooden spoon.
		var p4x: float = x0 + span * 0.90
		draw_line(Vector2(p4x, rail_y), Vector2(p4x, rail_y + u * 5.2), wood, maxf(1.4, u * 0.45), true)
		var spoon_pts: PackedVector2Array = _ellipse(Vector2(p4x, rail_y + u * 6.4), Vector2(u * 1.05, u * 1.55), 14)
		draw_colored_polygon(spoon_pts, wood)
		draw_polyline(_closed(spoon_pts), ink, maxf(1.1, u * 0.35), true)

	func _draw_tarcin_bed_and_yarn(center: Vector2, u: float, night: bool, ink: Color) -> void:
		var line_w: float = maxf(1.4, u * 0.42)

		# Yarn ball next to the cat bed.
		var yarn_col: Color = Palette.blanket_color(2)
		var yc: Vector2 = center + Vector2(-u * 11.0, u * 2.4)
		draw_circle(yc, u * 2.4, yarn_col)
		draw_arc(yc, u * 1.5, -0.5, 2.2, 10, yarn_col.darkened(0.22), maxf(1.3, u * 0.38), true)
		draw_arc(yc, u * 2.0, 2.5, 4.7, 10, yarn_col.darkened(0.22), maxf(1.3, u * 0.38), true)
		var thread: PackedVector2Array = PackedVector2Array([
			yc + Vector2(u * 2.1, u * 1.1),
			yc + Vector2(u * 4.4, u * 2.1),
			yc + Vector2(u * 6.8, u * 1.3),
		])
		draw_polyline(thread, yarn_col.darkened(0.16), maxf(1.3, u * 0.38), true)

		# Cozy oval cat bed cushion.
		var bed_col: Color = Palette.blanket_color(3)
		if night:
			bed_col = bed_col.darkened(0.12)
		var bed_outer: PackedVector2Array = _ellipse(center, Vector2(u * 9.4, u * 4.4), 32)
		draw_colored_polygon(bed_outer, bed_col)
		draw_polyline(_closed(bed_outer), Color(ink.r, ink.g, ink.b, 0.50), line_w, true)
		var bed_inner: PackedVector2Array = _ellipse(center + Vector2(0.0, -u * 0.3), Vector2(u * 7.4, u * 3.1), 28)
		draw_colored_polygon(bed_inner, bed_col.lightened(0.24 if not night else 0.10))

		# Ginger tabby cat (Tarçın, sarman: orange with darker stripes) napping in the bed.
		var base_orange: Color = Palette.blanket_color(0).lerp(Palette.blanket_color(4), 0.45)
		var fur: Color = Color.from_hsv(base_orange.h, minf(base_orange.s * 1.45, 0.72),
			base_orange.v * (0.84 if night else 0.96), 1.0)
		var stripe_col: Color = fur.darkened(0.32)
		var cream_fur: Color = fur.lightened(0.30)
		var c: Vector2 = center + Vector2(u * 0.8, -u * 1.1)

		var body: PackedVector2Array = _ellipse(c, Vector2(u * 6.4, u * 3.6), 30)
		draw_colored_polygon(body, fur)
		var stripe_xs: Array[float] = [-u * 1.8, u * 0.4, u * 2.5]
		for sx: float in stripe_xs:
			var st: PackedVector2Array = PackedVector2Array([
				c + Vector2(sx - u * 0.5, -u * 3.1),
				c + Vector2(sx + u * 0.2, -u * 1.5),
				c + Vector2(sx - u * 0.2, -u * 0.1),
			])
			draw_polyline(st, stripe_col, maxf(1.6, u * 0.72), true)
		draw_polyline(_closed(body), ink, line_w, true)

		# Striped tail tucked around the front of the body.
		var tail: PackedVector2Array = PackedVector2Array()
		for i: int in 13:
			var a: float = lerpf(-0.35, 2.05, float(i) / 12.0)
			tail.append(c + Vector2(cos(a) * u * 5.6, sin(a) * u * 2.7))
		draw_polyline(tail, fur.darkened(0.10), u * 1.35, true)
		var tail_idxs: Array[int] = [3, 6, 9]
		for idx: int in tail_idxs:
			draw_circle(tail[idx], u * 0.58, stripe_col)

		# Head and triangular ears.
		var head_c: Vector2 = c + Vector2(-u * 4.8, -u * 1.1)
		var ear_l: PackedVector2Array = PackedVector2Array([
			head_c + Vector2(-u * 2.9, -u * 0.9),
			head_c + Vector2(-u * 2.3, -u * 4.1),
			head_c + Vector2(-u * 0.5, -u * 2.3),
		])
		var ear_r: PackedVector2Array = PackedVector2Array([
			head_c + Vector2(u * 0.4, -u * 2.5),
			head_c + Vector2(u * 2.0, -u * 4.1),
			head_c + Vector2(u * 2.7, -u * 1.1),
		])
		draw_colored_polygon(ear_l, fur)
		draw_colored_polygon(ear_r, fur)
		draw_polyline(_closed(ear_l), ink, line_w, true)
		draw_polyline(_closed(ear_r), ink, line_w, true)

		var head: PackedVector2Array = _ellipse(head_c, Vector2(u * 3.3, u * 2.8), 26)
		draw_colored_polygon(head, fur)
		draw_colored_polygon(_ellipse(head_c + Vector2(0.0, u * 1.1), Vector2(u * 1.7, u * 1.1), 16), cream_fur)
		var forehead_xs: Array[float] = [-u * 0.85, 0.0, u * 0.85]
		for fx: float in forehead_xs:
			draw_line(head_c + Vector2(fx, -u * 2.4), head_c + Vector2(fx * 0.8, -u * 1.1), stripe_col, maxf(1.2, u * 0.42), true)
		draw_line(head_c + Vector2(-u * 2.9, u * 0.3), head_c + Vector2(-u * 2.0, u * 0.5), stripe_col, maxf(1.1, u * 0.36), true)
		draw_line(head_c + Vector2(u * 2.9, u * 0.3), head_c + Vector2(u * 2.0, u * 0.5), stripe_col, maxf(1.1, u * 0.36), true)
		draw_polyline(_closed(head), ink, line_w, true)

		# Closed sleepy eyes and rose blush.
		draw_arc(head_c + Vector2(-u * 1.2, u * 0.0), u * 0.8, 0.2, PI - 0.2, 8, ink, line_w, true)
		draw_arc(head_c + Vector2(u * 1.2, u * 0.0), u * 0.8, 0.2, PI - 0.2, 8, ink, line_w, true)
		var blush: Color = Palette.blanket_color(5)
		draw_circle(head_c + Vector2(-u * 1.9, u * 1.1), u * 0.62, Color(blush.r, blush.g, blush.b, 0.65))
		draw_circle(head_c + Vector2(u * 1.9, u * 1.1), u * 0.62, Color(blush.r, blush.g, blush.b, 0.65))

		_draw_sleep_zs(head_c + Vector2(u * 2.8, -u * 4.8), u, ink, line_w)

	func _draw_bread_basket_bed(table_x: float, table_top_y: float, u: float, night: bool,
			bg_col: Color, ink: Color) -> void:
		var line_w: float = maxf(1.4, u * 0.42)
		var wicker: Color = Palette.blanket_color(4).lerp(Palette.blanket_color(0), 0.35).darkened(0.22 if night else 0.14)
		var wicker_dark: Color = wicker.darkened(0.24)
		var cloth_col: Color = bg_col.lerp(Palette.blanket_color(5), 0.28) if not night else Palette.blanket_color(5).darkened(0.14)
		var base_y: float = table_top_y + u * 0.3
		var rim_y: float = base_y - u * 4.8

		# Curled cream cat nestled inside the bread basket.
		var cat_fur: Color = Palette.blanket_color(4).lerp(bg_col, 0.35) if not night else Palette.color("text").darkened(0.08)
		var ear_tip: Color = Palette.blanket_color(0).darkened(0.14)
		var back_c: Vector2 = Vector2(table_x + u * 1.4, rim_y - u * 0.5)
		var back_pts: PackedVector2Array = _ellipse(back_c, Vector2(u * 4.6, u * 2.8), 24)
		draw_colored_polygon(back_pts, cat_fur)
		draw_polyline(_closed(back_pts), ink, line_w, true)

		var head_c: Vector2 = Vector2(table_x - u * 2.5, rim_y - u * 1.4)
		var ear_l: PackedVector2Array = PackedVector2Array([
			head_c + Vector2(-u * 2.4, -u * 0.7),
			head_c + Vector2(-u * 2.0, -u * 3.5),
			head_c + Vector2(-u * 0.4, -u * 1.9),
		])
		var ear_r: PackedVector2Array = PackedVector2Array([
			head_c + Vector2(u * 0.3, -u * 2.0),
			head_c + Vector2(u * 1.8, -u * 3.5),
			head_c + Vector2(u * 2.3, -u * 0.8),
		])
		draw_colored_polygon(ear_l, ear_tip)
		draw_colored_polygon(ear_r, ear_tip)
		draw_polyline(_closed(ear_l), ink, line_w, true)
		draw_polyline(_closed(ear_r), ink, line_w, true)
		var head_pts: PackedVector2Array = _ellipse(head_c, Vector2(u * 2.7, u * 2.3), 22)
		draw_colored_polygon(head_pts, cat_fur)
		draw_polyline(_closed(head_pts), ink, line_w, true)
		draw_arc(head_c + Vector2(-u * 1.0, u * 0.1), u * 0.68, 0.2, PI - 0.2, 8, ink, line_w, true)
		draw_arc(head_c + Vector2(u * 1.0, u * 0.1), u * 0.68, 0.2, PI - 0.2, 8, ink, line_w, true)
		var blush: Color = Palette.blanket_color(5)
		draw_circle(head_c + Vector2(-u * 1.6, u * 0.9), u * 0.52, Color(blush.r, blush.g, blush.b, 0.65))
		draw_circle(head_c + Vector2(u * 1.6, u * 0.9), u * 0.52, Color(blush.r, blush.g, blush.b, 0.65))

		# Woven wicker basket front wall.
		var top_hw: float = u * 6.5
		var bot_hw: float = u * 4.8
		var basket: PackedVector2Array = PackedVector2Array([
			Vector2(table_x - top_hw, rim_y),
			Vector2(table_x + top_hw, rim_y),
			Vector2(table_x + bot_hw, base_y),
			Vector2(table_x - bot_hw, base_y),
		])
		draw_colored_polygon(basket, wicker)
		var row_fs: Array[float] = [0.36, 0.68]
		for row_f: float in row_fs:
			var wy: float = lerpf(rim_y, base_y, row_f)
			var hw: float = lerpf(top_hw, bot_hw, row_f)
			draw_line(Vector2(table_x - hw + u * 0.3, wy), Vector2(table_x + hw - u * 0.3, wy),
				wicker_dark, maxf(1.2, u * 0.38), true)
		for i: int in range(-2, 3):
			var frac: float = float(i) * 0.36
			draw_line(Vector2(table_x + top_hw * frac, rim_y + u * 0.4),
				Vector2(table_x + bot_hw * frac, base_y - u * 0.2),
				wicker_dark, maxf(1.2, u * 0.36), true)
		draw_polyline(_closed(basket), ink, line_w, true)

		# Rolled wicker rim and folded cloth liner flaps.
		var rim_box: StyleBoxFlat = StyleBoxFlat.new()
		rim_box.bg_color = wicker.lightened(0.08)
		rim_box.set_corner_radius_all(maxi(2, int(u * 0.8)))
		rim_box.set_border_width_all(maxi(1, int(line_w * 0.85)))
		rim_box.border_color = ink
		draw_style_box(rim_box, Rect2(Vector2(table_x - top_hw - u * 0.5, rim_y - u * 0.7), Vector2((top_hw + u * 0.5) * 2.0, u * 1.5)))

		var sides: Array[int] = [-1, 1]
		for side: int in sides:
			var s: float = float(side)
			var flap: PackedVector2Array = PackedVector2Array([
				Vector2(table_x + s * u * 3.0, rim_y - u * 0.4),
				Vector2(table_x + s * u * 5.8, rim_y - u * 0.4),
				Vector2(table_x + s * u * 4.5, rim_y + u * 1.7),
			])
			draw_colored_polygon(flap, cloth_col)
			draw_polyline(_closed(flap), Color(ink.r, ink.g, ink.b, 0.45), maxf(1.1, u * 0.34), true)

		_draw_sleep_zs(head_c + Vector2(u * 2.4, -u * 3.8), u * 0.85, ink, line_w)

	func _draw_sleep_zs(origin: Vector2, u: float, ink: Color, line_w: float) -> void:
		var z_col: Color = Color(ink.r, ink.g, ink.b, 0.6)
		var zs: Array[Vector2] = [origin, origin + Vector2(u * 3.0, -u * 3.4)]
		var z_sizes: Array[float] = [0.95, 1.3]
		for i: int in zs.size():
			var s: float = u * z_sizes[i]
			var p: Vector2 = zs[i]
			draw_polyline(PackedVector2Array([
				p + Vector2(-s, -s), p + Vector2(s, -s), p + Vector2(-s, s), p + Vector2(s, s),
			]), z_col, line_w, true)

	func _draw_window(r: Rect2, night: bool, bg_col: Color, grid_col: Color, lamp_col: Color,
			u: float) -> void:
		var frame_col: Color = grid_col.lightened(0.18) if night else grid_col.darkened(0.10)
		var sky: Color = bg_col.darkened(0.35) if night else Palette.blanket_color(3).lightened(0.35)
		var box: StyleBoxFlat = StyleBoxFlat.new()
		box.bg_color = sky
		box.set_corner_radius_all(int(r.size.x * 0.5))
		box.corner_radius_bottom_left = 8
		box.corner_radius_bottom_right = 8
		box.corner_detail = 12
		box.set_border_width_all(int(u * 1.6))
		box.border_color = frame_col
		draw_style_box(box, r)
		var c: Vector2 = r.position + Vector2(r.size.x * 0.64, r.size.y * 0.38)
		if night:
			draw_circle(c, u * 4.2, lamp_col)
			draw_circle(c + Vector2(u * 1.8, -u * 1.2), u * 3.6, sky)
			var stars: Array[Vector2] = [Vector2(0.25, 0.30), Vector2(0.40, 0.62), Vector2(0.78, 0.70), Vector2(0.30, 0.80)]
			for s: Vector2 in stars:
				draw_circle(r.position + r.size * s, u * 0.7, Color(lamp_col.r, lamp_col.g, lamp_col.b, 0.9))
		else:
			var sun: Color = Palette.blanket_color(4)
			draw_circle(c, u * 5.4, Color(sun.r, sun.g, sun.b, 0.35))
			draw_circle(c, u * 3.8, sun)
			# A soft cloud.
			var cloud: Color = Color(1.0, 1.0, 1.0, 0.85)
			var cc: Vector2 = r.position + Vector2(r.size.x * 0.34, r.size.y * 0.66)
			draw_circle(cc, u * 2.6, cloud)
			draw_circle(cc + Vector2(u * 2.8, u * 0.6), u * 2.0, cloud)
			draw_circle(cc + Vector2(-u * 2.6, u * 0.8), u * 1.8, cloud)
		# Mullions and sill.
		var mid_x: float = r.position.x + r.size.x * 0.5
		var mull_w: float = u * 1.2
		draw_line(Vector2(mid_x, r.position.y + r.size.x * 0.12), Vector2(mid_x, r.end.y), frame_col, mull_w, true)
		var mid_y: float = r.position.y + r.size.y * 0.58
		draw_line(Vector2(r.position.x, mid_y), Vector2(r.end.x, mid_y), frame_col, mull_w, true)
		var sill: StyleBoxFlat = StyleBoxFlat.new()
		sill.bg_color = frame_col
		sill.set_corner_radius_all(int(u))
		draw_style_box(sill, Rect2(Vector2(r.position.x - u * 2.0, r.end.y - u * 0.4), Vector2(r.size.x + u * 4.0, u * 2.2)))

	func _draw_lamp(x: float, shade_y: float, base_y: float, u: float, night: bool, lamp_col: Color, ink: Color) -> void:
		var pole_col: Color = Color(ink.r, ink.g, ink.b, 0.8)
		draw_line(Vector2(x, shade_y + u * 3.0), Vector2(x, base_y), pole_col, maxf(2.0, u * 0.8), true)
		var foot: StyleBoxFlat = StyleBoxFlat.new()
		foot.bg_color = pole_col
		foot.set_corner_radius_all(int(u * 1.2))
		draw_style_box(foot, Rect2(Vector2(x - u * 4.0, base_y - u * 1.2), Vector2(u * 8.0, u * 2.0)))
		var shade_col: Color = lamp_col if night else Palette.blanket_color(0)
		var top_w: float = u * 4.0
		var bot_w: float = u * 8.0
		var sh: float = u * 7.0
		var shade: PackedVector2Array = PackedVector2Array([
			Vector2(x - top_w, shade_y - sh * 0.5), Vector2(x + top_w, shade_y - sh * 0.5),
			Vector2(x + bot_w, shade_y + sh * 0.5), Vector2(x - bot_w, shade_y + sh * 0.5)])
		draw_colored_polygon(shade, shade_col)
		draw_polyline(_closed(shade), shade_col.darkened(0.15), maxf(1.5, u * 0.4), true)
		if night:
			# Light cone onto the floor.
			var cone: PackedVector2Array = PackedVector2Array([
				Vector2(x - bot_w, shade_y + sh * 0.5), Vector2(x + bot_w, shade_y + sh * 0.5),
				Vector2(x + bot_w * 2.2, base_y), Vector2(x - bot_w * 2.2, base_y)])
			draw_colored_polygon(cone, Color(lamp_col.r, lamp_col.g, lamp_col.b, 0.10))

	func _draw_rug(center: Vector2, radius: Vector2, night: bool) -> void:
		var rug: Color = Palette.blanket_color(5)
		draw_colored_polygon(_ellipse(center, radius, 40), rug)
		draw_colored_polygon(_ellipse(center, radius * 0.78, 40), rug.lightened(0.18 if not night else 0.10))
		draw_polyline(_closed(_ellipse(center, radius * 0.6, 40)), rug.darkened(0.08), 2.0, true)

	func _draw_shelf(pos: Vector2, u: float, ink: Color) -> void:
		var plank_w: float = u * 22.0
		var plank: StyleBoxFlat = StyleBoxFlat.new()
		plank.bg_color = Color(ink.r, ink.g, ink.b, 0.55)
		plank.set_corner_radius_all(int(u * 0.6))
		draw_style_box(plank, Rect2(pos + Vector2(0.0, u * 8.0), Vector2(plank_w, u * 1.4)))
		var heights: Array[float] = [7.0, 8.0, 6.0, 7.5]
		var x: float = pos.x + u * 2.0
		for i: int in heights.size():
			var bh: float = u * heights[i]
			var book: StyleBoxFlat = StyleBoxFlat.new()
			book.bg_color = Palette.blanket_color(i + 1)
			book.set_corner_radius_all(int(u * 0.5))
			draw_style_box(book, Rect2(Vector2(x, pos.y + u * 8.0 - bh), Vector2(u * 2.6, bh)))
			x += u * 3.2
		# A tiny framed picture next to the books.
		var frame: StyleBoxFlat = StyleBoxFlat.new()
		frame.bg_color = Palette.blanket_color(1).lightened(0.3)
		frame.set_border_width_all(int(maxf(2.0, u * 0.6)))
		frame.border_color = Color(ink.r, ink.g, ink.b, 0.6)
		frame.set_corner_radius_all(int(u * 0.6))
		draw_style_box(frame, Rect2(pos + Vector2(u * 15.5, u * 2.0), Vector2(u * 5.0, u * 6.0)))

	func _draw_plant(base: Vector2, u: float, ink: Color) -> void:
		var leaf: Color = Palette.color("positive")
		var leaves: Array[Vector2] = [Vector2(0.0, -11.0), Vector2(-3.2, -8.5), Vector2(3.2, -8.8), Vector2(-1.6, -13.0),
			Vector2(1.8, -12.6)]
		for l: Vector2 in leaves:
			draw_colored_polygon(_ellipse(base + l * u, Vector2(u * 2.0, u * 3.2), 16), leaf if l.x <= 0.0 else leaf.darkened(0.1))
		var pot: PackedVector2Array = PackedVector2Array([
			Vector2(base.x - u * 4.0, base.y - u * 6.0), Vector2(base.x + u * 4.0, base.y - u * 6.0),
			Vector2(base.x + u * 3.0, base.y + u * 1.0), Vector2(base.x - u * 3.0, base.y + u * 1.0)])
		var pot_col: Color = Palette.blanket_color(0).darkened(0.12)
		draw_colored_polygon(pot, pot_col)
		draw_polyline(_closed(pot), Color(ink.r, ink.g, ink.b, 0.35), 1.5, true)

	func _draw_cat_bed_and_yarn(pos: Vector2, u: float) -> void:
		var yarn: Color = Palette.blanket_color(2)
		var yc: Vector2 = pos + Vector2(u * 6.0, -u * 1.0)
		draw_circle(yc, u * 2.8, yarn)
		draw_arc(yc, u * 1.8, -0.6, 2.2, 10, yarn.darkened(0.2), 1.5, true)
		draw_arc(yc, u * 2.4, 2.6, 4.6, 10, yarn.darkened(0.2), 1.5, true)
		var thread: PackedVector2Array = PackedVector2Array([yc + Vector2(-u * 2.6, u * 1.0),
			yc + Vector2(-u * 5.0, u * 2.4), yc + Vector2(-u * 8.0, u * 1.6)])
		draw_polyline(thread, yarn.darkened(0.15), 1.5, true)

	func _draw_string_lights(w: float, h: float, u: float, night: bool, lamp_col: Color) -> void:
		var count: int = 9
		var wire: Color = Color(Palette.color("text").r, Palette.color("text").g, Palette.color("text").b, 0.3)
		var pts: PackedVector2Array = PackedVector2Array()
		for i: int in count + 1:
			var t: float = float(i) / float(count)
			pts.append(Vector2(w * 0.06 + t * w * 0.88, h * 0.06 + sin(t * PI) * h * 0.06))
		draw_polyline(pts, wire, 1.5, true)
		for i: int in range(1, count):
			var bulb: Color = lamp_col if night else Palette.blanket_color(i)
			if night:
				var gr: float = u * 3.4
				draw_texture_rect(_glow_texture, Rect2(pts[i] + Vector2(-gr, u * 1.2 - gr), Vector2(gr, gr) * 2.0), false)
			draw_circle(pts[i] + Vector2(0.0, u * 1.2), u * 1.1, bulb)

	func _draw_cat(c: Vector2, u: float, ink: Color, night: bool) -> void:
		var fur: Color = Palette.blanket_color(0).lerp(Palette.blanket_color(4), 0.35)
		if night:
			fur = fur.darkened(0.08)
		var line_w: float = maxf(1.5, u * 0.45)
		var body: PackedVector2Array = _ellipse(c, Vector2(u * 7.4, u * 4.2), 32)
		draw_colored_polygon(body, fur)
		draw_polyline(_closed(body), ink, line_w, true)
		# Tail tucked around the front of the body.
		var tail: PackedVector2Array = PackedVector2Array()
		for i: int in 13:
			var a: float = lerpf(-0.35, 2.05, float(i) / 12.0)
			tail.append(c + Vector2(cos(a) * u * 6.4, sin(a) * u * 3.1))
		draw_polyline(tail, fur.darkened(0.16), u * 1.5, true)
		var head_c: Vector2 = c + Vector2(-u * 5.6, -u * 1.4)
		var ear_l: PackedVector2Array = PackedVector2Array([head_c + Vector2(-u * 3.2, -u * 1.0),
			head_c + Vector2(-u * 2.6, -u * 4.6), head_c + Vector2(-u * 0.6, -u * 2.6)])
		var ear_r: PackedVector2Array = PackedVector2Array([head_c + Vector2(u * 0.4, -u * 2.8),
			head_c + Vector2(u * 2.2, -u * 4.6), head_c + Vector2(u * 3.0, -u * 1.2)])
		draw_colored_polygon(ear_l, fur)
		draw_colored_polygon(ear_r, fur)
		draw_polyline(_closed(ear_l), ink, line_w, true)
		draw_polyline(_closed(ear_r), ink, line_w, true)
		var head: PackedVector2Array = _ellipse(head_c, Vector2(u * 3.6, u * 3.1), 28)
		draw_colored_polygon(head, fur)
		draw_polyline(_closed(head), ink, line_w, true)
		# Closed sleepy eyes and blush.
		draw_arc(head_c + Vector2(-u * 1.4, u * 0.0), u * 0.9, 0.2, PI - 0.2, 8, ink, line_w, true)
		draw_arc(head_c + Vector2(u * 1.3, u * 0.0), u * 0.9, 0.2, PI - 0.2, 8, ink, line_w, true)
		var blush: Color = Palette.blanket_color(5)
		draw_circle(head_c + Vector2(-u * 2.2, u * 1.3), u * 0.7, Color(blush.r, blush.g, blush.b, 0.7))
		draw_circle(head_c + Vector2(u * 2.1, u * 1.3), u * 0.7, Color(blush.r, blush.g, blush.b, 0.7))
		# Little "z" made of strokes (no text in images, design 17.6).
		var z_col: Color = Color(ink.r, ink.g, ink.b, 0.6)
		var zs: Array[Vector2] = [head_c + Vector2(u * 3.2, -u * 5.6), head_c + Vector2(u * 6.6, -u * 9.6)]
		var z_size: Array[float] = [1.0, 1.4]
		for i: int in zs.size():
			var s: float = u * z_size[i]
			var p: Vector2 = zs[i]
			draw_polyline(PackedVector2Array([p + Vector2(-s, -s), p + Vector2(s, -s), p + Vector2(-s, s),
				p + Vector2(s, s)]), z_col, line_w, true)

	static func _ellipse(center: Vector2, radius: Vector2, segments: int) -> PackedVector2Array:
		var pts: PackedVector2Array = PackedVector2Array()
		for i: int in segments:
			var a: float = TAU * float(i) / float(segments)
			pts.append(center + Vector2(cos(a) * radius.x, sin(a) * radius.y))
		return pts

	static func _closed(pts: PackedVector2Array) -> PackedVector2Array:
		var out: PackedVector2Array = pts.duplicate()
		if pts.size() > 0:
			out.append(pts[0])
		return out

	# --- Art pack live overlays (RoomFx child) -------------------------------------------------------

	func _draw_fx() -> void:
		if size.x < 10.0 or size.y < 10.0:
			return
		var pic: Texture2D = _picture()
		if pic != null:
			_fit(pic)
			var night: bool = Palette.is_night()
			var motion: bool = UiTokens.motion_enabled()
			var t: float = _fx_time if motion else 0.0
			var room: int = posmod(room_index, Rooms.ROOM_COUNT)
			if night:
				_fx_lamps(room, t, motion)
			_fx_room_touch(room, night, t, motion)
			_fx_lights(room, night, t, motion)
			if not night and motion:
				_fx_motes(t)
		_fx_frame()

	func _fx_glow(c: Vector2, r: float, col: Color) -> void:
		if r <= 0.5 or col.a <= 0.003:
			return
		_fx.draw_texture_rect(_soft, Rect2(c - Vector2(r, r), Vector2(r, r) * 2.0), false, col)

	func _bulbs_for(room: int) -> PackedVector2Array:
		match room:
			1:
				return BULBS_KITCHEN
			2:
				return BULBS_LIBRARY
			3:
				return BULBS_GARDEN
		return BULBS_SHARED

	## String lights: a warm pulse runs along the strand so the bulbs light up one by one.
	func _fx_lights(room: int, night: bool, t: float, motion: bool) -> void:
		var bulbs: PackedVector2Array = _bulbs_for(room)
		var warm: Color = Color(1.0, 0.86, 0.50)
		for i: int in range(bulbs.size()):
			var b: float = 0.6
			if motion:
				var wave: float = 0.5 + 0.5 * sin(t * 2.6 - float(i) * 0.62)
				b = 0.25 + 0.75 * pow(wave, 4.0)
				b *= 0.94 + 0.06 * sin(t * 11.0 + float(i) * 1.9)
			var p: Vector2 = _to_screen(bulbs[i])
			var halo: float = 15.0 * _px * (0.75 + 0.5 * b)
			if night:
				_fx_glow(p, halo * 1.25, Color(warm.r, warm.g, warm.b, 0.22 + 0.40 * b))
				_fx_glow(p, 6.0 * _px, Color(1.0, 0.97, 0.82, 0.35 + 0.55 * b))
			else:
				_fx_glow(p, halo, Color(warm.r, warm.g, warm.b, 0.06 + 0.36 * b))
				_fx_glow(p, 5.0 * _px, Color(1.0, 0.98, 0.85, 0.10 + 0.45 * b))

	## Night lamps: a soft warm pool that breathes slowly.
	func _fx_lamps(room: int, t: float, motion: bool) -> void:
		if room < 0 or room >= LAMPS.size():
			return
		var lamps: PackedVector3Array = LAMPS[room]
		var pic_h: float = _frame.size.y / maxf(0.01, _src.size.y)
		for i: int in range(lamps.size()):
			var lamp: Vector3 = lamps[i]
			var pulse: float = 0.5 + 0.5 * sin(t * 1.7 + float(i) * 1.3) if motion else 0.5
			var c: Vector2 = _to_screen(Vector2(lamp.x, lamp.y))
			var r: float = lamp.z * pic_h
			_fx_glow(c, r * (0.92 + 0.10 * pulse), Color(1.0, 0.80, 0.45, 0.16 + 0.12 * pulse))
			_fx_glow(c, r * 0.35, Color(1.0, 0.90, 0.66, 0.16 + 0.14 * pulse))

	## Daylight dust motes drifting slowly up through the room.
	func _fx_motes(t: float) -> void:
		for i: int in range(MOTES.size()):
			var m: Vector4 = MOTES[i]
			var x: float = fposmod(m.x + t * 0.010 * m.z, 1.0)
			var y: float = 0.18 + 0.72 * fposmod(m.y - t * 0.022 * m.z, 1.0)
			x += sin(t * 0.9 * m.z + float(i) * 1.7) * 0.012
			var edge: float = smoothstep(0.18, 0.30, y) * (1.0 - smoothstep(0.80, 0.90, y))
			var tw: float = 0.55 + 0.45 * sin(t * 2.1 + float(i) * 2.3)
			var p: Vector2 = _frame.position + Vector2(x, y) * _frame.size
			var col_a: float = 0.70 * edge * tw
			_fx_glow(p, m.w * 3.2, Color(1.0, 0.96, 0.84, col_a * 0.55))
			_fx.draw_circle(p, m.w * 0.75, Color(1.0, 0.99, 0.94, col_a))

	func _fx_room_touch(room: int, night: bool, t: float, motion: bool) -> void:
		match room:
			1:
				_fx_flicker(Vector2(0.33, 0.62), 0.11, t, night)
				if motion:
					_fx_steam(Vector2(0.348, 0.405), t, night)
			2:
				if motion:
					_fx_rain(Rect2(0.318, 0.17, 0.138, 0.35), t, night)
			3:
				if night and motion:
					_fx_fireflies(Rect2(0.30, 0.50, 0.66, 0.36), t)
			5:
				_fx_flicker(Vector2(0.50, 0.64), 0.20, t, night)
				if motion:
					_fx_snow(Rect2(0.175, 0.20, 0.18, 0.31), t)
					_fx_steam(Vector2(0.600, 0.365), t, night)
			6:
				_fx_glints(Rect2(0.42, 0.40, 0.16, 0.08) if night else Rect2(0.28, 0.40, 0.44, 0.07), t, motion)
			7:
				_fx_glints(Rect2(0.30, 0.38, 0.50, 0.07), t, motion)
				if motion:
					_fx_steam(Vector2(0.538, 0.352), t, night)
			8:
				if motion:
					_fx_petals(t)

	## Fire / oven glow flickering (day and night).
	func _fx_flicker(at: Vector2, radius: float, t: float, night: bool) -> void:
		var pic_h: float = _frame.size.y / maxf(0.01, _src.size.y)
		var n: float = 0.5 + 0.25 * sin(t * 7.3) + 0.15 * sin(t * 13.1 + 1.2) + 0.10 * sin(t * 23.0)
		var c: Vector2 = _to_screen(at)
		var a: float = (0.16 if night else 0.10) + 0.10 * n
		_fx_glow(c, radius * pic_h * (0.9 + 0.15 * n), Color(1.0, 0.66, 0.30, a))

	## Three soft wisps rising from a kettle / teapot / mug.
	func _fx_steam(at: Vector2, t: float, night: bool) -> void:
		var base: Vector2 = _to_screen(at)
		var pic_h: float = _frame.size.y / maxf(0.01, _src.size.y)
		for k: int in range(3):
			var ph: float = fposmod(t / 2.6 + float(k) / 3.0, 1.0)
			var rise: float = ph * 0.11 * pic_h
			var sway: float = sin(ph * TAU * 1.2 + float(k) * 2.0) * 0.012 * pic_h
			var p: Vector2 = base + Vector2(sway, -rise)
			var a: float = sin(ph * PI) * (0.38 if night else 0.55)
			var r: float = (3.0 + 7.0 * ph) * _px
			_fx_glow(p, r * 1.6, Color(1.0, 1.0, 1.0, a))

	## Rain streaks on the library window.
	func _fx_rain(win: Rect2, t: float, night: bool) -> void:
		var r0: Vector2 = _to_screen(win.position)
		var r1: Vector2 = _to_screen(win.end)
		var rect: Rect2 = Rect2(r0, r1 - r0)
		var col: Color = Color(0.86, 0.92, 1.0, 0.42 if night else 0.60)
		for i: int in range(16):
			var fx: float = fposmod(float(i) * 0.618034, 1.0)
			var speed: float = 0.9 + 0.5 * fposmod(float(i) * 0.37, 1.0)
			var ph: float = fposmod(t * speed * 0.9 + float(i) * 0.211, 1.0)
			var top: Vector2 = rect.position + Vector2(fx * rect.size.x, ph * rect.size.y)
			var length: float = rect.size.y * 0.09
			var bottom: Vector2 = top + Vector2(-length * 0.12, length)
			if bottom.y > rect.end.y:
				bottom = top.lerp(bottom, (rect.end.y - top.y) / maxf(0.01, bottom.y - top.y))
			_fx.draw_line(top, bottom, col, maxf(1.0, 1.4 * _px * 1.4), true)

	## Snowflakes falling behind the cabin window.
	func _fx_snow(win: Rect2, t: float) -> void:
		var r0: Vector2 = _to_screen(win.position)
		var r1: Vector2 = _to_screen(win.end)
		var rect: Rect2 = Rect2(r0, r1 - r0)
		for i: int in range(18):
			var fx: float = fposmod(float(i) * 0.618034 + 0.11, 1.0)
			var speed: float = 0.10 + 0.07 * fposmod(float(i) * 0.43, 1.0)
			var ph: float = fposmod(t * speed + float(i) * 0.173, 1.0)
			var x: float = rect.position.x + fx * rect.size.x + sin(t * 1.3 + float(i)) * rect.size.x * 0.04
			if x < rect.position.x or x > rect.end.x:
				continue
			var p: Vector2 = Vector2(x, rect.position.y + ph * rect.size.y)
			var a: float = smoothstep(0.0, 0.08, ph) * (1.0 - smoothstep(0.9, 1.0, ph))
			_fx.draw_circle(p, maxf(1.2, (1.2 + fposmod(float(i) * 0.29, 1.0)) * _px * 1.6), Color(1.0, 1.0, 1.0, 0.90 * a))

	## Fireflies over the night garden.
	func _fx_fireflies(area: Rect2, t: float) -> void:
		for i: int in range(9):
			var sx: float = fposmod(float(i) * 0.618034 + 0.05, 1.0)
			var sy: float = fposmod(float(i) * 0.414214 + 0.2, 1.0)
			var uv: Vector2 = area.position + Vector2(
				sx + sin(t * 0.50 + float(i) * 1.9) * 0.06, sy + sin(t * 0.67 + float(i) * 2.7) * 0.08) * area.size
			var blink: float = clampf(0.5 + 0.5 * sin(t * 1.9 + float(i) * 2.2), 0.0, 1.0)
			var p: Vector2 = _to_screen(uv)
			_fx_glow(p, 9.0 * _px * 1.4, Color(0.86, 1.0, 0.55, 0.45 * blink))
			_fx.draw_circle(p, maxf(1.2, 1.8 * _px), Color(1.0, 1.0, 0.78, 0.9 * blink))

	## Little twinkles on the sea.
	func _fx_glints(area: Rect2, t: float, motion: bool) -> void:
		for i: int in range(7):
			var uv: Vector2 = area.position + Vector2(fposmod(float(i) * 0.618034, 1.0),
					fposmod(float(i) * 0.38 + 0.1, 1.0)) * area.size
			var tw: float = 0.5 + 0.5 * sin(t * 2.4 + float(i) * 2.1) if motion else 0.4
			if tw < 0.45:
				continue
			var p: Vector2 = _to_screen(uv)
			var r: float = (2.0 + 4.0 * (tw - 0.45)) * _px * 1.5
			var col: Color = Color(1.0, 0.98, 0.88, (tw - 0.45) * 1.6)
			_fx.draw_line(p - Vector2(r, 0.0), p + Vector2(r, 0.0), col, maxf(1.0, _px * 1.4), true)
			_fx.draw_line(p - Vector2(0.0, r * 0.7), p + Vector2(0.0, r * 0.7), col, maxf(1.0, _px * 1.2), true)

	## Cherry petals drifting down from the tree in the open shoji (Kyoto).
	func _fx_petals(t: float) -> void:
		for i: int in range(10):
			var ph: float = fposmod(t / 6.5 + float(i) / 10.0, 1.0)
			var sx: float = 0.56 + 0.18 * fposmod(float(i) * 0.618034, 1.0)
			var sy: float = 0.14 + 0.10 * fposmod(float(i) * 0.414214, 1.0)
			var uv: Vector2 = Vector2(sx - 0.20 * ph + sin(ph * TAU * 2.0 + float(i)) * 0.02, sy + 0.50 * ph)
			var a: float = smoothstep(0.0, 0.1, ph) * (1.0 - smoothstep(0.75, 1.0, ph))
			var p: Vector2 = _to_screen(uv)
			var ang: float = t * 2.2 + float(i) * 1.3
			var rx: float = 3.6 * _px * 1.4
			var ry: float = 2.0 * _px * 1.4
			var pts: PackedVector2Array = PackedVector2Array()
			for k: int in range(8):
				var a2: float = float(k) / 8.0 * TAU
				pts.append(p + Vector2(cos(a2) * rx, sin(a2) * ry * absf(cos(ang))).rotated(ang))
			_fx.draw_colored_polygon(pts, Color(1.0, 0.78, 0.84, 0.92 * a))

	## Storybook frame: the card colour fills the cut-off corners, then an ink line around the picture.
	func _fx_frame() -> void:
		var rect: Rect2 = Rect2(Vector2.ZERO, size)
		var r: float = _radius()
		var corners: Array[Vector2] = [rect.position, Vector2(rect.end.x, rect.position.y), rect.end,
				Vector2(rect.position.x, rect.end.y)]
		var centers: Array[Vector2] = [rect.position + Vector2(r, r), Vector2(rect.end.x - r, rect.position.y + r),
				rect.end - Vector2(r, r), Vector2(rect.position.x + r, rect.end.y - r)]
		var starts: Array[float] = [PI, PI * 1.5, 0.0, PI * 0.5]
		for k: int in range(4):
			var pts: PackedVector2Array = PackedVector2Array([corners[k]])
			for step: int in range(9):
				var a: float = starts[k] + PI * 0.5 * float(step) / 8.0
				pts.append(centers[k] + Vector2(cos(a), sin(a)) * r)
			_fx.draw_colored_polygon(pts, frame_fill)
		var outline: PackedVector2Array = UiDraw.rounded_rect_points(rect.grow(-1.5), maxf(0.0, r - 1.5), 8)
		if outline.size() > 2:
			_fx.draw_polyline(outline, frame_ink, 3.0, true)
