class_name MainMenu
extends Control

## Main menu screen for Uykucu Kediler (Sleepy Cats).
## Portrait, one-handed layout with safe-area padding, bottom-third primary
## action, live Palette day/night updates, and left-handed bottom-row mirroring.

const SafeAreaContainerScript = preload("res://scripts/ui/safe_area_container.gd")
const THEME_PATH: String = "res://ui/theme/main_theme.tres"

const BUTTON_CORNER_RADIUS: int = 28
const PANEL_CORNER_RADIUS: int = 32
const PILL_CORNER_RADIUS: int = 28
const CORNER_DETAIL: int = 12
const MIN_BUTTON_HEIGHT: float = 96.0
const PLAY_BUTTON_HEIGHT: float = 112.0
const SECONDARY_FONT_SIZE: int = 28
const PLAY_FONT_SIZE: int = 36
const TITLE_FONT_SIZE: int = 56
const FISH_FONT_SIZE: int = 30
const FISH_DOT_SIZE: float = 24.0
const FISH_DOT_BLANKET_INDEX: int = 4

var safe_area_container: SafeAreaContainerScript
var fish_label: Label
var settings_button: Button
var title_label: Label
var room_placeholder: Panel
var play_button: Button
var bottom_row: HBoxContainer
var daily_puzzle_button: Button
var album_button: Button

var _background: ColorRect
var _fish_counter: PanelContainer
var _fish_badge: Panel


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if theme == null and ResourceLoader.exists(THEME_PATH):
		theme = load(THEME_PATH) as Theme

	_build_ui()
	_connect_signals()
	refresh()
	# Build the level behind PLAY while the player looks at the menu.
	LevelRepository.prebuild(GameState.current_level)


func _exit_tree() -> void:
	_disconnect_signals()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_refresh_texts()


func refresh() -> void:
	_refresh_texts()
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

	# Center: title and rounded placeholder panel for the cozy room illustration.
	var center_section: VBoxContainer = VBoxContainer.new()
	center_section.name = "CenterSection"
	center_section.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center_section.size_flags_vertical = Control.SIZE_EXPAND_FILL
	center_section.size_flags_stretch_ratio = 2.0
	center_section.alignment = BoxContainer.ALIGNMENT_CENTER
	center_section.add_theme_constant_override("separation", 24)
	content.add_child(center_section)

	title_label = Label.new()
	title_label.name = "TitleLabel"
	title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title_label.add_theme_font_size_override("font_size", TITLE_FONT_SIZE)
	center_section.add_child(title_label)

	room_placeholder = Panel.new()
	room_placeholder.name = "RoomPlaceholder"
	room_placeholder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	room_placeholder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	room_placeholder.custom_minimum_size = Vector2(0.0, 280.0)
	center_section.add_child(room_placeholder)

	# Bottom third: big PLAY button and smaller disabled secondary row.
	var bottom_section: VBoxContainer = VBoxContainer.new()
	bottom_section.name = "BottomSection"
	bottom_section.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bottom_section.size_flags_vertical = Control.SIZE_EXPAND_FILL
	bottom_section.size_flags_stretch_ratio = 1.0
	bottom_section.alignment = BoxContainer.ALIGNMENT_END
	bottom_section.add_theme_constant_override("separation", 20)
	content.add_child(bottom_section)

	play_button = Button.new()
	play_button.name = "PlayButton"
	play_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	play_button.custom_minimum_size = Vector2(0.0, PLAY_BUTTON_HEIGHT)
	play_button.add_theme_font_size_override("font_size", PLAY_FONT_SIZE)
	play_button.pressed.connect(_on_play_pressed)
	bottom_section.add_child(play_button)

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
	bottom_row.add_child(daily_puzzle_button)

	album_button = Button.new()
	album_button.name = "AlbumButton"
	album_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	album_button.custom_minimum_size = Vector2(0.0, MIN_BUTTON_HEIGHT)
	album_button.add_theme_font_size_override("font_size", SECONDARY_FONT_SIZE)
	album_button.disabled = true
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
	fish_label.text = _format_tr("FISH_COUNT", GameState.fish)
	settings_button.text = tr("SETTINGS")
	title_label.text = tr("TITLE")
	play_button.text = _format_tr("PLAY_LEVEL", GameState.current_level)
	daily_puzzle_button.text = tr("DAILY_PUZZLE")
	album_button.text = tr("ALBUM")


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


func _apply_palette() -> void:
	var is_night: bool = Palette.is_night()
	var bg_col: Color = Palette.color("bg")
	var text_col: Color = Palette.color("text")
	var grid_col: Color = Palette.color("grid")
	var positive_col: Color = Palette.color("positive")
	var border_col: Color = grid_col.lightened(0.14) if is_night else grid_col.darkened(0.08)
	var shadow_col: Color = Color(text_col.r, text_col.g, text_col.b, 0.14)

	_background.color = bg_col
	title_label.add_theme_color_override("font_color", text_col)
	fish_label.add_theme_color_override("font_color", text_col)

	var fish_pill_style: StyleBoxFlat = _make_rounded_box(
		grid_col,
		PILL_CORNER_RADIUS,
		border_col,
		2,
		shadow_col,
		6,
		Vector2(0.0, 3.0)
	)
	fish_pill_style.content_margin_left = 22.0
	fish_pill_style.content_margin_top = 14.0
	fish_pill_style.content_margin_right = 24.0
	fish_pill_style.content_margin_bottom = 14.0
	_fish_counter.add_theme_stylebox_override("panel", fish_pill_style)

	var badge_color: Color = Palette.blanket_color(FISH_DOT_BLANKET_INDEX)
	var badge_style: StyleBoxFlat = _make_rounded_box(
		badge_color,
		int(FISH_DOT_SIZE * 0.5),
		badge_color.darkened(0.12),
		2,
		Color(text_col.r, text_col.g, text_col.b, 0.0),
		0,
		Vector2.ZERO
	)
	_fish_badge.add_theme_stylebox_override("panel", badge_style)

	var room_style: StyleBoxFlat = _make_rounded_box(
		grid_col,
		PANEL_CORNER_RADIUS,
		border_col,
		2,
		shadow_col,
		10,
		Vector2(0.0, 4.0)
	)
	room_placeholder.add_theme_stylebox_override("panel", room_style)

	var play_text_col: Color = bg_col if is_night else text_col
	_apply_button_palette(
		play_button,
		positive_col,
		positive_col.darkened(0.12),
		play_text_col,
		shadow_col,
		28.0
	)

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
		fill,
		BUTTON_CORNER_RADIUS,
		border,
		2,
		shadow_color,
		8,
		Vector2(0.0, 4.0)
	)
	_set_box_margins(normal_box, margin_x, 18.0)

	var hover_box: StyleBoxFlat = _make_rounded_box(
		fill.lightened(0.05),
		BUTTON_CORNER_RADIUS,
		border.darkened(0.05),
		2,
		shadow_color,
		10,
		Vector2(0.0, 5.0)
	)
	_set_box_margins(hover_box, margin_x, 18.0)

	var pressed_box: StyleBoxFlat = _make_rounded_box(
		fill.darkened(0.08),
		BUTTON_CORNER_RADIUS,
		border.darkened(0.10),
		2,
		shadow_color,
		3,
		Vector2(0.0, 1.0)
	)
	_set_box_margins(pressed_box, margin_x, 18.0)

	var disabled_box: StyleBoxFlat = _make_rounded_box(
		Color(fill.r, fill.g, fill.b, 0.65),
		BUTTON_CORNER_RADIUS,
		Color(border.r, border.g, border.b, 0.65),
		2,
		Color(shadow_color.r, shadow_color.g, shadow_color.b, 0.0),
		0,
		Vector2.ZERO
	)
	_set_box_margins(disabled_box, margin_x, 18.0)

	button.add_theme_stylebox_override("normal", normal_box)
	button.add_theme_stylebox_override("hover", hover_box)
	button.add_theme_stylebox_override("pressed", pressed_box)
	button.add_theme_stylebox_override("hover_pressed", pressed_box.duplicate() as StyleBoxFlat)
	button.add_theme_stylebox_override("disabled", disabled_box)

	var pressed_text: Color = label_color.darkened(0.10)
	var disabled_text: Color = Color(label_color.r, label_color.g, label_color.b, 0.45)
	button.add_theme_color_override("font_color", label_color)
	button.add_theme_color_override("font_hover_color", label_color)
	button.add_theme_color_override("font_pressed_color", pressed_text)
	button.add_theme_color_override("font_hover_pressed_color", pressed_text)
	button.add_theme_color_override("font_focus_color", label_color)
	button.add_theme_color_override("font_disabled_color", disabled_text)


func _clear_button_overrides(button: Button) -> void:
	var style_names: Array[String] = ["normal", "hover", "pressed", "hover_pressed", "disabled"]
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
	box.corner_radius_top_left = radius
	box.corner_radius_top_right = radius
	box.corner_radius_bottom_right = radius
	box.corner_radius_bottom_left = radius
	box.corner_detail = CORNER_DETAIL
	box.anti_aliasing = true
	box.anti_aliasing_size = 1.0
	box.border_width_left = border_width
	box.border_width_top = border_width
	box.border_width_right = border_width
	box.border_width_bottom = border_width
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


func _on_fish_changed(_amount: int) -> void:
	fish_label.text = _format_tr("FISH_COUNT", GameState.fish)


func _on_level_changed(_level: int) -> void:
	play_button.text = _format_tr("PLAY_LEVEL", GameState.current_level)


func _on_theme_changed(_is_night: bool) -> void:
	_apply_palette()


func _on_save_updated() -> void:
	_apply_left_handed_layout()


func _on_play_pressed() -> void:
	Router.go_to("game")


func _on_settings_pressed() -> void:
	# Placeholder for future Settings modal.
	pass
