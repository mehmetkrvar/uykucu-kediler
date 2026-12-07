class_name MainMenu
extends Control

## Main menu screen for Uykucu Kediler (Sleepy Cats).
## Portrait, one-handed layout with safe-area padding, bottom-third primary
## action, live Palette day/night updates, and left-handed bottom-row mirroring.
## Day 8: room card (room name, cozy room vignette that fills up over the 50 levels of the room,
## "12 / 50" progress bar), PLAY / CONTINUE (an unfinished board of the current level always
## resumes, design 11.1) and a tier chip for the level behind PLAY when it is already built.

const SafeAreaContainerScript = preload("res://scripts/ui/safe_area_container.gd")
const FishIconScript = preload("res://scripts/ui/fish_icon.gd")
const SettingsScreenScript = preload("res://scripts/ui/settings_screen.gd")
const AppSettingsScript = preload("res://scripts/core/app_settings.gd")
const FeatureUnlocksScript = preload("res://scripts/core/feature_unlocks.gd")
const ArtAssetsScript = preload("res://scripts/core/art_assets.gd")
const THEME_PATH: String = "res://ui/theme/main_theme.tres"

const BUTTON_CORNER_RADIUS: int = 28
const PANEL_CORNER_RADIUS: int = 32
const ART_CORNER_RADIUS: int = 24
const PILL_CORNER_RADIUS: int = 28
const CORNER_DETAIL: int = 12
const MIN_BUTTON_HEIGHT: float = 96.0
const PLAY_BUTTON_HEIGHT: float = 112.0
const SECONDARY_FONT_SIZE: int = 28
const PLAY_FONT_SIZE: int = 36
const TITLE_FONT_SIZE: int = 56
const ROOM_NAME_FONT_SIZE: int = 34
const ROOM_PROGRESS_FONT_SIZE: int = 26
const TIER_FONT_SIZE: int = 24
const FISH_FONT_SIZE: int = 30
const FISH_ICON_SIZE: Vector2 = Vector2(30.0, 22.0)
const TIER_CHIP_BLANKET_INDEX: int = 2
const TIER_POLL_SEC: float = 1.0
const PRESS_SCALE: float = 0.96
const DAILY_CAPTION_FONT_SIZE: int = 22
const DAILY_BADGE_FONT_SIZE: int = 20
const DAILY_DOT_SIZE: float = 18.0
const DAILY_BADGE_BLANKET_INDEX: int = 5
const VIGNETTE_MIN_HEIGHT: float = 220.0
const ROUTINE_VIGNETTE_MIN_HEIGHT: float = 128.0   # the vignette gives a little room to the routine card
const ROUTINE_TITLE_FONT_SIZE: int = 28
const ROUTINE_SUB_FONT_SIZE: int = 22
const ROUTINE_MOON_SIZE: float = 56.0
const ROUTINE_BUTTON_MIN_WIDTH: float = 190.0
const ROUTINE_BUTTON_BLANKET_INDEX: int = 2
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
var _room_art: _RoomArt
var _logo_rect: TextureRect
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
	_set_btn_icon(daily_puzzle_button, "calendar" if daily_unlocked else "lock", 28)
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
	house_dot.size = Vector2(DAILY_DOT_SIZE, DAILY_DOT_SIZE)
	house_dot.position = Vector2(maxf(0.0, w - DAILY_DOT_SIZE - 12.0), 10.0)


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
	quests_dot.size = Vector2(14.0, 14.0)
	quests_dot.position = Vector2(maxf(0.0, w - 20.0), 6.0)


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
	# Top bar: fish counter + placeholder settings button.
	var top_bar: HBoxContainer = HBoxContainer.new()
	top_bar.name = "TopBar"
	top_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_bar.alignment = BoxContainer.ALIGNMENT_CENTER
	top_bar.add_theme_constant_override("separation", 16)
	content.add_child(top_bar)

	_fish_counter = PanelContainer.new()
	_fish_counter.name = "FishCounter"
	_fish_counter.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top_bar.add_child(_fish_counter)

	var fish_row: HBoxContainer = HBoxContainer.new()
	fish_row.name = "FishRow"
	fish_row.alignment = BoxContainer.ALIGNMENT_CENTER
	fish_row.add_theme_constant_override("separation", 12)
	_fish_counter.add_child(fish_row)

	_fish_badge = FishIconScript.new()
	_fish_badge.name = "FishBadge"
	_fish_badge.custom_minimum_size = FISH_ICON_SIZE
	_fish_badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_fish_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fish_row.add_child(_fish_badge)

	fish_label = Label.new()
	fish_label.name = "FishLabel"
	fish_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	fish_label.add_theme_font_size_override("font_size", FISH_FONT_SIZE)
	fish_row.add_child(fish_label)

	var top_spacer: Control = Control.new()
	top_spacer.name = "TopSpacer"
	top_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_bar.add_child(top_spacer)

	house_button = Button.new()
	house_button.name = "HouseButton"
	house_button.custom_minimum_size = Vector2(172.0, MIN_BUTTON_HEIGHT)
	house_button.add_theme_font_size_override("font_size", SECONDARY_FONT_SIZE)
	_set_btn_icon(house_button, "house", 26)
	house_button.pressed.connect(_on_house_pressed)
	top_bar.add_child(house_button)

	var h_dot: _DailyDot = _DailyDot.new()
	h_dot.name = "HouseDot"
	h_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h_dot.visible = false
	house_button.add_child(h_dot)
	house_dot = h_dot
	house_button.resized.connect(_place_house_mark)

	settings_button = Button.new()
	settings_button.name = "SettingsButton"
	settings_button.custom_minimum_size = Vector2(160.0, MIN_BUTTON_HEIGHT)
	settings_button.add_theme_font_size_override("font_size", SECONDARY_FONT_SIZE)
	_set_btn_icon(settings_button, "settings", 26)
	settings_button.pressed.connect(_on_settings_pressed)
	top_bar.add_child(settings_button)


func _build_center(content: VBoxContainer) -> void:
	# Center: title and the room card (vignette + room name + room progress).
	var center_section: VBoxContainer = VBoxContainer.new()
	center_section.name = "CenterSection"
	center_section.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center_section.size_flags_vertical = Control.SIZE_EXPAND_FILL
	center_section.size_flags_stretch_ratio = 3.0
	center_section.alignment = BoxContainer.ALIGNMENT_CENTER
	center_section.add_theme_constant_override("separation", 20)
	content.add_child(center_section)

	_logo_rect = TextureRect.new()
	_logo_rect.name = "LogoRect"
	_logo_rect.custom_minimum_size = Vector2(0.0, 96.0)
	_logo_rect.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_logo_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_logo_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_logo_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center_section.add_child(_logo_rect)

	title_label = Label.new()
	title_label.name = "TitleLabel"
	title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title_label.add_theme_font_size_override("font_size", TITLE_FONT_SIZE)
	title_label.visible = false
	center_section.add_child(title_label)

	# Day 22: compact 3-pill activity bar (Quests, Pajama Party, Zen Mode).
	activity_row = HBoxContainer.new()
	activity_row.name = "ActivityRow"
	activity_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	activity_row.add_theme_constant_override("separation", 10)
	center_section.add_child(activity_row)

	quests_button = Button.new()
	quests_button.name = "QuestsButton"
	quests_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	quests_button.custom_minimum_size = Vector2(0.0, 58.0)
	quests_button.add_theme_font_size_override("font_size", 22)
	quests_button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_set_btn_icon(quests_button, "quests", 24)
	quests_button.pressed.connect(_on_quests_pressed)
	activity_row.add_child(quests_button)

	var q_dot: _DailyDot = _DailyDot.new()
	q_dot.name = "QuestsDot"
	q_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	q_dot.visible = false
	quests_button.add_child(q_dot)
	quests_dot = q_dot
	quests_button.resized.connect(_place_quests_mark)

	pajama_button = Button.new()
	pajama_button.name = "PajamaButton"
	pajama_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pajama_button.custom_minimum_size = Vector2(0.0, 58.0)
	pajama_button.add_theme_font_size_override("font_size", 22)
	pajama_button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_set_btn_icon(pajama_button, "pajama", 24)
	pajama_button.pressed.connect(_on_pajama_pressed)
	activity_row.add_child(pajama_button)

	zen_button = Button.new()
	zen_button.name = "ZenButton"
	zen_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	zen_button.custom_minimum_size = Vector2(0.0, 58.0)
	zen_button.add_theme_font_size_override("font_size", 22)
	zen_button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_set_btn_icon(zen_button, "zen", 24)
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

	room_name_label = Label.new()
	room_name_label.name = "RoomNameLabel"
	room_name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	room_name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	room_name_label.add_theme_font_size_override("font_size", ROOM_NAME_FONT_SIZE)
	card_box.add_child(room_name_label)

	var progress_row: HBoxContainer = HBoxContainer.new()
	progress_row.name = "RoomProgressRow"
	progress_row.add_theme_constant_override("separation", 16)
	progress_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card_box.add_child(progress_row)

	var bar: _RoomBar = _RoomBar.new()
	bar.name = "RoomProgressBar"
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.custom_minimum_size = Vector2(0.0, 22.0)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	progress_row.add_child(bar)
	room_progress_bar = bar

	room_progress_label = Label.new()
	room_progress_label.name = "RoomProgressLabel"
	room_progress_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	room_progress_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	room_progress_label.custom_minimum_size = Vector2(96.0, 0.0)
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

	daily_puzzle_button = Button.new()
	daily_puzzle_button.name = "DailyPuzzleButton"
	daily_puzzle_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	daily_puzzle_button.custom_minimum_size = Vector2(0.0, MIN_BUTTON_HEIGHT)
	daily_puzzle_button.add_theme_font_size_override("font_size", SECONDARY_FONT_SIZE)
	daily_puzzle_button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	daily_puzzle_button.disabled = true
	_set_btn_icon(daily_puzzle_button, "calendar", 28)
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

	album_button = Button.new()
	album_button.name = "AlbumButton"
	album_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	album_button.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	album_button.custom_minimum_size = Vector2(0.0, MIN_BUTTON_HEIGHT)
	album_button.add_theme_font_size_override("font_size", SECONDARY_FONT_SIZE)
	album_button.disabled = false
	_set_btn_icon(album_button, "album", 28)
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
	routine_button.add_theme_font_size_override("font_size", SECONDARY_FONT_SIZE)
	routine_button.pressed.connect(_on_routine_pressed)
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
		house_button.text = tr("CAT_HOUSE")
		AppSettingsScript.set_accessible_label(house_button, house_button.text)
	if quests_button != null:
		quests_button.text = tr("QUESTS_SHORT")
		AppSettingsScript.set_accessible_label(quests_button, tr("QUESTS_TITLE"))
	_refresh_activities()
	settings_button.text = tr("SETTINGS")
	AppSettingsScript.set_accessible_label(settings_button, settings_button.text)
	title_label.text = tr("TITLE")
	_refresh_logo()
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
	var grid_col: Color = Palette.color("grid")
	var positive_col: Color = Palette.color("positive")
	var border_col: Color = grid_col.lightened(0.14) if is_night else grid_col.darkened(0.08)
	var shadow_col: Color = Color(text_col.r, text_col.g, text_col.b, 0.14)
	if is_night:
		shadow_col = Color(0.0, 0.0, 0.0, 0.28)
	var soft_text: Color = Color(text_col.r, text_col.g, text_col.b, 0.78)

	_background.color = bg_col
	title_label.add_theme_color_override("font_color", text_col)
	_refresh_logo()
	fish_label.add_theme_color_override("font_color", text_col)
	room_name_label.add_theme_color_override("font_color", text_col)
	room_progress_label.add_theme_color_override("font_color", soft_text)

	var fish_pill_style: StyleBoxFlat = _make_rounded_box(
		grid_col, PILL_CORNER_RADIUS, border_col, 2, shadow_col, 6, Vector2(0.0, 3.0))
	fish_pill_style.content_margin_left = 22.0
	fish_pill_style.content_margin_top = 14.0
	fish_pill_style.content_margin_right = 24.0
	fish_pill_style.content_margin_bottom = 14.0
	_fish_counter.add_theme_stylebox_override("panel", fish_pill_style)

	if _fish_badge != null:
		_fish_badge.queue_redraw()

	# Room card: soft rounded panel with the vignette framed inside it.
	var card_style: StyleBoxFlat = _make_rounded_box(
		grid_col, PANEL_CORNER_RADIUS, border_col, 2, shadow_col, 10, Vector2(0.0, 4.0))
	_set_box_margins(card_style, 18.0, 18.0)
	card_style.content_margin_bottom = 22.0
	room_card.add_theme_stylebox_override("panel", card_style)

	var wall_col: Color = bg_col.lerp(grid_col, 0.35) if is_night else bg_col
	var art_style: StyleBoxFlat = _make_rounded_box(
		wall_col, ART_CORNER_RADIUS, border_col, 2, Color(0.0, 0.0, 0.0, 0.0), 0, Vector2.ZERO)
	room_placeholder.add_theme_stylebox_override("panel", art_style)
	if _room_art != null:
		_room_art.queue_redraw()

	var bar: _RoomBar = room_progress_bar as _RoomBar
	if bar != null:
		bar.track_color = bg_col
		bar.border_color = border_col
		bar.fill_color = positive_col
		bar.queue_redraw()

	var chip_col: Color = Palette.blanket_color(TIER_CHIP_BLANKET_INDEX)
	var chip_style: StyleBoxFlat = _make_rounded_box(
		chip_col, 22, chip_col.darkened(0.12), 2, Color(0.0, 0.0, 0.0, 0.0), 0, Vector2.ZERO)
	chip_style.content_margin_left = 22.0
	chip_style.content_margin_right = 22.0
	chip_style.content_margin_top = 6.0
	chip_style.content_margin_bottom = 6.0
	tier_chip.add_theme_stylebox_override("panel", chip_style)
	tier_label.add_theme_color_override("font_color", bg_col if is_night else text_col)

	var play_text_col: Color = bg_col if is_night else text_col
	_apply_button_palette(play_button, positive_col, positive_col.darkened(0.12), play_text_col, shadow_col, 28.0)

	var use_custom_button_style: bool = is_night or theme == null
	var secondary_buttons: Array[Button] = [house_button, settings_button, daily_puzzle_button, album_button]
	for btn: Button in secondary_buttons:
		var mx: float = 14.0 if (btn == daily_puzzle_button or btn == album_button) else 18.0
		if use_custom_button_style:
			_apply_button_palette(btn, grid_col, border_col, text_col, shadow_col, mx)
		else:
			_clear_button_overrides(btn)
			if btn == daily_puzzle_button:
				_apply_button_palette(btn, grid_col, border_col, text_col, shadow_col, 14.0)
	if quests_button != null:
		_apply_button_palette(quests_button, Palette.blanket_color(4).lerp(grid_col, 0.35), border_col, text_col, shadow_col, 12.0)
		_apply_button_palette(pajama_button, Palette.blanket_color(2).lerp(grid_col, 0.35), border_col, text_col, shadow_col, 12.0)
	_apply_locked_looks()
	if lock_toast != null:
		var toast_box: StyleBoxFlat = _make_rounded_box(grid_col.lerp(bg_col, 0.2), PILL_CORNER_RADIUS, border_col, 2,
			shadow_col, 8, Vector2(0.0, 3.0))
		toast_box.content_margin_left = 28.0
		toast_box.content_margin_right = 28.0
		toast_box.content_margin_top = 14.0
		toast_box.content_margin_bottom = 14.0
		lock_toast.add_theme_stylebox_override("panel", toast_box)
		lock_toast_label.add_theme_color_override("font_color", text_col)
		var zen_on: bool = ZenMode.is_unlocked(GameState.current_level)
		_apply_button_palette(zen_button, Palette.blanket_color(1).lerp(grid_col, 0.35) if zen_on else grid_col,
			border_col, text_col if zen_on else Color(text_col.r, text_col.g, text_col.b, 0.58), shadow_col, 12.0)

	_apply_daily_palette(is_night, bg_col, text_col)
	_apply_routine_palette(is_night, bg_col, text_col, grid_col, border_col, shadow_col)


func _apply_routine_palette(is_night: bool, bg_col: Color, text_col: Color, grid_col: Color, border_col: Color,
		shadow_col: Color) -> void:
	if routine_card == null:
		return
	var lamp_col: Color = Palette.color("lamp")
	# A quiet, slightly deeper card than the room card, with a faint warm lamp rim.
	var fill: Color = grid_col.lerp(bg_col, 0.45) if is_night else grid_col.lerp(Palette.blanket_color(2), 0.18)
	var rim: Color = Color(lamp_col.r, lamp_col.g, lamp_col.b, 0.38) if is_night else border_col
	var card_style: StyleBoxFlat = _make_rounded_box(fill, PANEL_CORNER_RADIUS, rim, 2, shadow_col, 8, Vector2(0.0, 3.0))
	card_style.content_margin_left = 20.0
	card_style.content_margin_right = 14.0
	card_style.content_margin_top = 12.0
	card_style.content_margin_bottom = 12.0
	routine_card.add_theme_stylebox_override("panel", card_style)
	routine_title_label.add_theme_color_override("font_color", text_col)
	routine_sub_label.add_theme_color_override("font_color", Color(text_col.r, text_col.g, text_col.b, 0.74))
	var moon: _RoutineMoon = routine_moon as _RoutineMoon
	if moon != null:
		moon.moon_color = lamp_col if is_night else lamp_col.darkened(0.12)
		moon.cut_color = fill
		moon.ink = Color(text_col.r, text_col.g, text_col.b, 0.35)
		moon.queue_redraw()
	var btn_fill: Color = Palette.blanket_color(ROUTINE_BUTTON_BLANKET_INDEX)
	_apply_button_palette(routine_button, btn_fill, btn_fill.darkened(0.12), bg_col if is_night else text_col,
		shadow_col, 24.0)


func _apply_daily_palette(is_night: bool, bg_col: Color, text_col: Color) -> void:
	if daily_lock_label == null:
		return
	daily_lock_label.add_theme_color_override("font_color", Color(text_col.r, text_col.g, text_col.b, 0.62))
	var badge_col: Color = Palette.blanket_color(DAILY_BADGE_BLANKET_INDEX)
	var badge_style: StyleBoxFlat = _make_rounded_box(
		badge_col, 18, badge_col.darkened(0.15), 2, Color(0.0, 0.0, 0.0, 0.18), 4, Vector2(0.0, 2.0))
	badge_style.content_margin_left = 14.0
	badge_style.content_margin_right = 14.0
	badge_style.content_margin_top = 4.0
	badge_style.content_margin_bottom = 4.0
	daily_new_badge.add_theme_stylebox_override("panel", badge_style)
	daily_new_label.add_theme_color_override("font_color", bg_col if is_night else text_col)
	var dot: _DailyDot = daily_dot as _DailyDot
	if dot != null:
		dot.color = badge_col.darkened(0.05 if is_night else 0.2)
		dot.rim = bg_col
		dot.queue_redraw()
	var a_dot: _DailyDot = album_dot as _DailyDot
	if a_dot != null:
		a_dot.color = badge_col.darkened(0.05 if is_night else 0.2)
		a_dot.rim = bg_col
		a_dot.queue_redraw()
	var h_dot: _DailyDot = house_dot as _DailyDot
	if h_dot != null:
		h_dot.color = badge_col.darkened(0.05 if is_night else 0.2)
		h_dot.rim = bg_col
		h_dot.queue_redraw()
	var q_dot: _DailyDot = quests_dot as _DailyDot
	if q_dot != null:
		q_dot.color = badge_col.darkened(0.05 if is_night else 0.2)
		q_dot.rim = bg_col
		q_dot.queue_redraw()


func _apply_button_palette(
	button: Button,
	fill: Color,
	border: Color,
	label_color: Color,
	shadow_color: Color,
	margin_x: float
) -> void:
	var normal_box: StyleBoxFlat = _make_rounded_box(
		fill, BUTTON_CORNER_RADIUS, border, 2, shadow_color, 8, Vector2(0.0, 4.0))
	_set_box_margins(normal_box, margin_x, 18.0)

	var hover_box: StyleBoxFlat = _make_rounded_box(
		fill.lightened(0.05), BUTTON_CORNER_RADIUS, border.darkened(0.05), 2, shadow_color, 10, Vector2(0.0, 5.0))
	_set_box_margins(hover_box, margin_x, 18.0)

	var pressed_box: StyleBoxFlat = _make_rounded_box(
		fill.darkened(0.08), BUTTON_CORNER_RADIUS, border.darkened(0.10), 2, shadow_color, 3, Vector2(0.0, 1.0))
	_set_box_margins(pressed_box, margin_x, 18.0)

	var disabled_box: StyleBoxFlat = _make_rounded_box(
		Color(fill.r, fill.g, fill.b, 0.65), BUTTON_CORNER_RADIUS, Color(border.r, border.g, border.b, 0.65), 2,
		Color(shadow_color.r, shadow_color.g, shadow_color.b, 0.0), 0, Vector2.ZERO)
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


func _clear_button_overrides(button: Button) -> void:
	var style_names: Array[String] = ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]
	for style_name: String in style_names:
		button.remove_theme_stylebox_override(style_name)
	var color_names: Array[String] = [
		"font_color",
		"font_hover_color",
		"font_pressed_color",
		"font_hover_pressed_color",
		"font_focus_color",
		"font_disabled_color",
	]
	for color_name: String in color_names:
		button.remove_theme_color_override(color_name)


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


func _set_btn_icon(btn: Button, icon_name: String, max_px: int) -> void:
	if btn == null:
		return
	ArtAssetsScript.apply_button_icon(btn, ArtAssetsScript.icon(icon_name), max_px, 8)


func _refresh_logo() -> void:
	if _logo_rect == null:
		return
	var tex: Texture2D = ArtAssetsScript.logo(TranslationServer.get_locale(), Palette.is_night())
	_logo_rect.texture = tex
	_logo_rect.visible = (tex != null)
	if title_label != null:
		title_label.visible = (tex == null)


## Illustrated notification dot for Daily, Album, Cat House, and Quests buttons.
class _DailyDot extends Control:
	var color: Color = Color(0.9, 0.5, 0.6)
	var rim: Color = Color(1.0, 1.0, 1.0)

	func _draw() -> void:
		var dot_tex: Texture2D = ArtAssetsScript.kit("notif_dot")
		if dot_tex != null:
			ArtAssetsScript.draw_contain(self, dot_tex, Rect2(Vector2.ZERO, size), Color.WHITE)
		else:
			var r: float = minf(size.x, size.y) * 0.5
			draw_circle(size * 0.5, r, rim)
			draw_circle(size * 0.5, r - 3.0, color)


## Illustrated crescent moon on the Bedtime Routine card.
class _RoutineMoon extends Control:
	var moon_color: Color = Color(1.0, 0.85, 0.56)
	var cut_color: Color = Color(0.23, 0.19, 0.33)
	var ink: Color = Color(1.0, 1.0, 1.0, 0.3)

	func _draw() -> void:
		var side: float = minf(size.x, size.y)
		if side < 4.0:
			return
		var mtex: Texture2D = ArtAssetsScript.icon("moon")
		if mtex != null:
			ArtAssetsScript.draw_contain(self, mtex, Rect2(Vector2.ZERO, size), Color.WHITE)


## Rounded "12 / 50" room progress bar (Palette bg track, Palette positive fill).
class _RoomBar extends Control:
	var ratio: float = 0.0:
		set(value):
			ratio = clampf(value, 0.0, 1.0)
			queue_redraw()
	var track_color: Color = Color.WHITE
	var fill_color: Color = Color.WHITE
	var border_color: Color = Color.WHITE

	func _draw() -> void:
		var h: float = size.y
		var radius: int = int(h * 0.5)
		var track: StyleBoxFlat = StyleBoxFlat.new()
		track.bg_color = track_color
		track.set_corner_radius_all(radius)
		track.corner_detail = 10
		track.set_border_width_all(2)
		track.border_color = border_color
		draw_style_box(track, Rect2(Vector2.ZERO, size))
		if ratio <= 0.0:
			return
		var inset: float = 3.0
		var inner_w: float = size.x - inset * 2.0
		var fill_w: float = maxf(inner_w * ratio, h - inset * 2.0)
		var fill: StyleBoxFlat = StyleBoxFlat.new()
		fill.bg_color = fill_color
		fill.set_corner_radius_all(int((h - inset * 2.0) * 0.5))
		fill.corner_detail = 10
		draw_style_box(fill, Rect2(Vector2(inset, inset), Vector2(fill_w, h - inset * 2.0)))
		var shine: Color = Color(1.0, 1.0, 1.0, 0.22)
		var shine_h: float = (h - inset * 2.0) * 0.32
		if fill_w > shine_h * 3.0:
			draw_line(Vector2(inset + shine_h * 1.5, inset + shine_h), Vector2(inset + fill_w - shine_h * 1.5, inset + shine_h),
				shine, shine_h, true)


## Illustrated room vignette inside the Main Menu room card (all 9 rooms Day & Night).
## Keeps room_index and level_in_room properties for progressive warmth & milestone polish.
class _RoomArt extends Control:
	var room_index: int = 0
	var level_in_room: int = 1

	func _draw() -> void:
		var w: float = size.x
		var h: float = size.y
		if w < 10.0 or h < 10.0:
			return
		var night: bool = Palette.is_night()
		var room: int = posmod(room_index, Rooms.RELEASED_ROOMS)
		var tex: Texture2D = ArtAssetsScript.room(room, night)
		var full: Rect2 = Rect2(Vector2.ZERO, size)
		if tex != null:
			# Subtle progressive warmth as the room fills from level 1 -> 50.
			var prog: float = clampf(float(level_in_room) / float(Rooms.ROOM_LENGTH), 0.0, 1.0)
			var brightness: float = lerpf(0.92, 1.0, prog)
			ArtAssetsScript.draw_cover(self, tex, full, Color(brightness, brightness, brightness, 1.0))
			# Warm milestone glow & twinkling sparkles as room nears completion (level >= 40).
			if level_in_room >= 40:
				var halo: Texture2D = ArtAssetsScript.vfx("lamp_halo")
				if halo != null:
					var hr: float = minf(w, h) * 0.55
					ArtAssetsScript.draw_contain(
						self, halo, Rect2(Vector2(w * 0.5 - hr, h * 0.12 - hr * 0.4), Vector2(hr * 2.0, hr * 1.6)),
						Color(1.0, 0.94, 0.76, 0.24 if night else 0.16)
					)
			if level_in_room >= 50:
				var sp: Texture2D = ArtAssetsScript.vfx("sparkle")
				if sp != null:
					for pt: Vector2 in [Vector2(0.14, 0.18), Vector2(0.50, 0.12), Vector2(0.86, 0.20)]:
						var c: Vector2 = Vector2(w * pt.x, h * pt.y)
						ArtAssetsScript.draw_contain(self, sp, Rect2(c - Vector2(14.0, 14.0), Vector2(28.0, 28.0)), Color(1.0, 0.97, 0.86, 0.85))
		else:
			draw_rect(full, Palette.color("bg"), true)
