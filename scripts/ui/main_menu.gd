class_name MainMenu
extends Control

## Main menu screen for Uykucu Kediler (Sleepy Cats).
## Portrait, one-handed layout with safe-area padding, bottom-third primary
## action, live Palette day/night updates, and left-handed bottom-row mirroring.
## Day 8: room card (room name, cozy room vignette that fills up over the 50 levels of the room,
## "12 / 50" progress bar), PLAY / CONTINUE (an unfinished board of the current level always
## resumes, design 11.1) and a tier chip for the level behind PLAY when it is already built.

const SafeAreaContainerScript = preload("res://scripts/ui/safe_area_container.gd")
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
const FISH_DOT_SIZE: float = 24.0
const FISH_DOT_BLANKET_INDEX: int = 4
const TIER_CHIP_BLANKET_INDEX: int = 2
const TIER_POLL_SEC: float = 1.0
const PRESS_SCALE: float = 0.96

var safe_area_container: SafeAreaContainerScript
var fish_label: Label
var settings_button: Button
var title_label: Label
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
var album_button: Button

## True when PLAY resumes an unfinished board of the current level.
var is_continue: bool = false
## Tier (1..10) of the level behind PLAY, 0 while unknown (level not built yet).
var shown_tier: int = 0

var _background: ColorRect
var _fish_counter: PanelContainer
var _fish_badge: Panel
var _room_art: _RoomArt
var _tier_timer: Timer
var _press_tween: Tween


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if theme == null and ResourceLoader.exists(THEME_PATH):
		theme = load(THEME_PATH) as Theme

	_build_ui()
	_connect_signals()
	refresh()
	_start_music(Rooms.room_index(GameState.current_level), Palette.is_night())
	# Build the level behind PLAY while the player looks at the menu (worker thread).
	LevelRepository.prebuild(GameState.current_level, current_help())


func _exit_tree() -> void:
	_disconnect_signals()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_refresh_texts()


func refresh() -> void:
	_refresh_texts()
	_refresh_room()
	_refresh_tier_chip()
	_apply_left_handed_layout()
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

	_fish_badge = Panel.new()
	_fish_badge.name = "FishBadge"
	_fish_badge.custom_minimum_size = Vector2(FISH_DOT_SIZE, FISH_DOT_SIZE)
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

	settings_button = Button.new()
	settings_button.name = "SettingsButton"
	settings_button.custom_minimum_size = Vector2(160.0, MIN_BUTTON_HEIGHT)
	settings_button.add_theme_font_size_override("font_size", SECONDARY_FONT_SIZE)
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

	title_label = Label.new()
	title_label.name = "TitleLabel"
	title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title_label.add_theme_font_size_override("font_size", TITLE_FONT_SIZE)
	center_section.add_child(title_label)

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
	room_placeholder.custom_minimum_size = Vector2(0.0, 220.0)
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

	daily_puzzle_button = Button.new()
	daily_puzzle_button.name = "DailyPuzzleButton"
	daily_puzzle_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	daily_puzzle_button.custom_minimum_size = Vector2(0.0, MIN_BUTTON_HEIGHT)
	daily_puzzle_button.add_theme_font_size_override("font_size", SECONDARY_FONT_SIZE)
	daily_puzzle_button.disabled = true
	daily_puzzle_button.pressed.connect(_on_daily_puzzle_pressed)
	bottom_row.add_child(daily_puzzle_button)

	album_button = Button.new()
	album_button.name = "AlbumButton"
	album_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	album_button.custom_minimum_size = Vector2(0.0, MIN_BUTTON_HEIGHT)
	album_button.add_theme_font_size_override("font_size", SECONDARY_FONT_SIZE)
	album_button.disabled = true
	album_button.pressed.connect(_on_album_pressed)
	bottom_row.add_child(album_button)


func _connect_signals() -> void:
	if not GameState.fish_changed.is_connected(_on_fish_changed):
		GameState.fish_changed.connect(_on_fish_changed)
	if not GameState.level_changed.is_connected(_on_level_changed):
		GameState.level_changed.connect(_on_level_changed)
	if not Palette.theme_changed.is_connected(_on_theme_changed):
		Palette.theme_changed.connect(_on_theme_changed)
	if not SaveManager.saved.is_connected(_on_save_updated):
		SaveManager.saved.connect(_on_save_updated)


func _disconnect_signals() -> void:
	if GameState.fish_changed.is_connected(_on_fish_changed):
		GameState.fish_changed.disconnect(_on_fish_changed)
	if GameState.level_changed.is_connected(_on_level_changed):
		GameState.level_changed.disconnect(_on_level_changed)
	if Palette.theme_changed.is_connected(_on_theme_changed):
		Palette.theme_changed.disconnect(_on_theme_changed)
	if SaveManager.saved.is_connected(_on_save_updated):
		SaveManager.saved.disconnect(_on_save_updated)


func _refresh_texts() -> void:
	var level_number: int = GameState.current_level
	fish_label.text = _format_tr("FISH_COUNT", GameState.fish)
	settings_button.text = tr("SETTINGS")
	title_label.text = tr("TITLE")
	is_continue = has_board_in_progress(level_number)
	play_button.text = _format_tr("CONTINUE" if is_continue else "PLAY_LEVEL", level_number)
	daily_puzzle_button.text = tr("DAILY_PUZZLE")
	album_button.text = tr("ALBUM")
	room_name_label.text = tr(Rooms.room_name_key(Rooms.room_index(level_number)))
	room_progress_label.text = _format_tr2("ROOM_PROGRESS", Rooms.level_in_room(level_number), Rooms.ROOM_LENGTH)
	tier_label.text = tr("TIER_%d" % shown_tier) if shown_tier > 0 else ""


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
	var bar: _RoomBar = room_progress_bar as _RoomBar
	if bar != null:
		bar.ratio = float(in_room) / float(Rooms.ROOM_LENGTH)
	if _room_art != null:
		_room_art.level_in_room = in_room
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
	if bottom_row == null or daily_puzzle_button == null or album_button == null:
		return
	if _is_left_handed():
		bottom_row.move_child(album_button, 0)
		bottom_row.move_child(daily_puzzle_button, 1)
	else:
		bottom_row.move_child(daily_puzzle_button, 0)
		bottom_row.move_child(album_button, 1)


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

	var badge_color: Color = Palette.blanket_color(FISH_DOT_BLANKET_INDEX)
	var badge_style: StyleBoxFlat = _make_rounded_box(
		badge_color, int(FISH_DOT_SIZE * 0.5), badge_color.darkened(0.12), 2,
		Color(text_col.r, text_col.g, text_col.b, 0.0), 0, Vector2.ZERO)
	_fish_badge.add_theme_stylebox_override("panel", badge_style)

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
	var secondary_buttons: Array[Button] = [settings_button, daily_puzzle_button, album_button]
	for btn: Button in secondary_buttons:
		if use_custom_button_style:
			_apply_button_palette(btn, grid_col, border_col, text_col, shadow_col, 24.0)
		else:
			_clear_button_overrides(btn)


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
	fish_label.text = _format_tr("FISH_COUNT", GameState.fish)


func _on_level_changed(_level: int) -> void:
	_refresh_texts()
	_refresh_room()
	_refresh_tier_chip()
	LevelRepository.prebuild(GameState.current_level, current_help())


func _on_theme_changed(_is_night: bool) -> void:
	_apply_palette()


func _on_save_updated() -> void:
	_apply_left_handed_layout()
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
	# Placeholder for future Settings modal.


func _on_daily_puzzle_pressed() -> void:
	_play_sfx(&"ui_tap")


func _on_album_pressed() -> void:
	_play_sfx(&"ui_tap")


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
		# Soft highlight on the upper half of the fill.
		var shine: Color = Color(1.0, 1.0, 1.0, 0.22)
		var shine_h: float = (h - inset * 2.0) * 0.32
		if fill_w > shine_h * 3.0:
			draw_line(Vector2(inset + shine_h * 1.5, inset + shine_h), Vector2(inset + fill_w - shine_h * 1.5, inset + shine_h),
				shine, shine_h, true)


## Cozy room vignette inside the room card (design 8.2): the room fills up while the player moves
## through its 50 levels - lamp from the start, rug at 10, shelf at 20, plant at 30, yarn ball and cat
## bed at 40, string lights at 50. Window shows the sun by day and the moon with stars at night.
## Drawn with Palette colours only and never contains text.
class _RoomArt extends Control:
	var level_in_room: int = 1
	var _glow_gradient: Gradient
	var _glow_texture: GradientTexture2D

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

	func _draw() -> void:
		var w: float = size.x
		var h: float = size.y
		if w < 10.0 or h < 10.0:
			return
		var night: bool = Palette.is_night()
		var text_col: Color = Palette.color("text")
		var grid_col: Color = Palette.color("grid")
		var bg_col: Color = Palette.color("bg")
		var lamp_col: Color = Palette.color("lamp")
		var ink: Color = Color(text_col.r, text_col.g, text_col.b, 0.55 if night else 0.45)
		var u: float = minf(w, h * 1.6) / 100.0   # scale unit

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
