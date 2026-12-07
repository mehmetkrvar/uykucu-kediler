class_name OutOfHintsPopup
extends Control

## Cozy full-rect modal shown when the player has 0 hints left (design 15.5).
## Matches ConfirmPopup styling and safe-area layout with >= 96 px buttons:
##   - Disabled Watch Video button ("soon" state until Day 25 ads)
##   - Buy 1 hint with fish (60 fish; disabled when fish < price)
##   - Close button (also tapping the dim backdrop or Android back closes)

const PaletteScript = preload("res://scripts/autoload/palette.gd")
const SafeAreaContainerScript = preload("res://scripts/ui/safe_area_container.gd")
const RewardsScript = preload("res://scripts/core/rewards.gd")
const FishIconScript = preload("res://scripts/ui/fish_icon.gd")
const ArtAssetsScript = preload("res://scripts/core/art_assets.gd")
const THEME_PATH: String = "res://ui/theme/main_theme.tres"

const DEFAULT_FISH_PRICE: int = RewardsScript.HINT_PRICE
const FISH_ICON_SIZE: Vector2 = Vector2(28.0, 20.0)
const BUTTON_CORNER_RADIUS: int = 28
const CARD_CORNER_RADIUS: int = 32
const CORNER_DETAIL: int = 12
const MIN_BUTTON_HEIGHT: float = 96.0
const TITLE_FONT_SIZE: int = 36
const BUTTON_FONT_SIZE: int = 28
const WATCH_BUTTON_FONT_SIZE: int = 24
const MAX_CARD_WIDTH: float = 600.0
const CARD_SIDE_MARGIN: float = 64.0
const FADE_IN_DURATION: float = 0.18

signal purchased
signal closed

var safe_area_container: SafeAreaContainerScript = null
var backdrop: ColorRect = null
var card: PanelContainer = null
var title_label: Label = null
var watch_button: Button = null
var buy_button: Button = null
var buy_fish_icon: FishIconScript = null
var buy_label: Label = null
var close_button: Button = null

var _ui_built: bool = false
var _is_open: bool = false
var _fish_price: int = DEFAULT_FISH_PRICE
var _fade_tween: Tween = null


func _init() -> void:
	anchor_left = 0.0
	anchor_top = 0.0
	anchor_right = 1.0
	anchor_bottom = 1.0
	offset_left = 0.0
	offset_top = 0.0
	offset_right = 0.0
	offset_bottom = 0.0
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	grow_vertical = Control.GROW_DIRECTION_BOTH
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if theme == null and ResourceLoader.exists(THEME_PATH):
		theme = load(THEME_PATH) as Theme

	_ensure_ui()
	_connect_signals()
	_update_card_width()
	_apply_palette()
	_refresh_texts()
	_refresh_buy_state()


func _exit_tree() -> void:
	_kill_fade_tween()
	_disconnect_signals()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_refresh_texts()
	elif what == NOTIFICATION_WM_GO_BACK_REQUEST and _is_open:
		_trigger_close()


func _unhandled_input(event: InputEvent) -> void:
	if not _is_open or not visible:
		return
	if event.is_action_pressed("ui_cancel"):
		var vp: Viewport = get_viewport()
		if vp != null:
			vp.set_input_as_handled()
		_trigger_close()


func _gui_input(event: InputEvent) -> void:
	if not _is_open or not visible:
		return
	if _is_tap_event(event):
		var local_pos: Vector2 = _event_position(event)
		if not _point_inside_card(local_pos):
			if is_inside_tree():
				accept_event()
			_trigger_close()


func open(price: int = DEFAULT_FISH_PRICE) -> void:
	_ensure_ui()
	_fish_price = maxi(0, price)

	_refresh_texts()
	_refresh_buy_state()
	_apply_palette()
	_update_card_width()

	_kill_fade_tween()
	_is_open = true
	visible = true
	mouse_filter = Control.MOUSE_FILTER_STOP

	if is_inside_tree() and not _should_reduce_motion():
		modulate.a = 0.0
		_fade_tween = create_tween()
		_fade_tween.tween_property(self, "modulate:a", 1.0, FADE_IN_DURATION) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	else:
		modulate.a = 1.0


func close() -> void:
	_kill_fade_tween()
	_is_open = false
	visible = false
	modulate.a = 1.0


func is_open() -> bool:
	return _is_open and visible


func _ensure_ui() -> void:
	if _ui_built:
		return
	_ui_built = true

	backdrop = ColorRect.new()
	backdrop.name = "Backdrop"
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	backdrop.gui_input.connect(_on_backdrop_gui_input)
	add_child(backdrop)

	safe_area_container = SafeAreaContainerScript.new()
	safe_area_container.name = "SafeAreaContainer"
	safe_area_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(safe_area_container)

	var layout_vbox: VBoxContainer = VBoxContainer.new()
	layout_vbox.name = "LayoutVBox"
	layout_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	layout_vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	layout_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	safe_area_container.add_child(layout_vbox)

	var top_spacer: Control = Control.new()
	top_spacer.name = "TopSpacer"
	top_spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	top_spacer.size_flags_stretch_ratio = 1.15
	top_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layout_vbox.add_child(top_spacer)

	card = PanelContainer.new()
	card.name = "Card"
	card.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	card.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	card.custom_minimum_size = Vector2(MAX_CARD_WIDTH, 0.0)
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	layout_vbox.add_child(card)

	var bottom_spacer: Control = Control.new()
	bottom_spacer.name = "BottomSpacer"
	bottom_spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	bottom_spacer.size_flags_stretch_ratio = 0.85
	bottom_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layout_vbox.add_child(bottom_spacer)

	var card_vbox: VBoxContainer = VBoxContainer.new()
	card_vbox.name = "CardVBox"
	card_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card_vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	card_vbox.add_theme_constant_override("separation", 18)
	card_vbox.mouse_filter = Control.MOUSE_FILTER_PASS
	card.add_child(card_vbox)

	var pamuk_art: TextureRect = ArtAssetsScript.make_icon_rect(
		ArtAssetsScript.pamuk("sad"), Vector2(128.0, 128.0)
	)
	pamuk_art.name = "SadPamukArt"
	pamuk_art.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	card_vbox.add_child(pamuk_art)

	var title_wrap: MarginContainer = MarginContainer.new()
	title_wrap.name = "TitleWrap"
	title_wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_wrap.add_theme_constant_override("margin_left", 8)
	title_wrap.add_theme_constant_override("margin_right", 8)
	title_wrap.add_theme_constant_override("margin_top", 4)
	title_wrap.add_theme_constant_override("margin_bottom", 8)
	title_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card_vbox.add_child(title_wrap)

	title_label = Label.new()
	title_label.name = "TitleLabel"
	title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title_label.add_theme_font_size_override("font_size", TITLE_FONT_SIZE)
	title_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_wrap.add_child(title_label)

	# Ads arrive on Day 25: shown disabled with a small "soon" state.
	watch_button = Button.new()
	watch_button.name = "WatchVideoButton"
	watch_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	watch_button.custom_minimum_size = Vector2(0.0, MIN_BUTTON_HEIGHT)
	watch_button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	watch_button.add_theme_font_size_override("font_size", WATCH_BUTTON_FONT_SIZE)
	watch_button.disabled = true
	card_vbox.add_child(watch_button)

	buy_button = Button.new()
	buy_button.name = "BuyHintButton"
	buy_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	buy_button.custom_minimum_size = Vector2(0.0, MIN_BUTTON_HEIGHT)
	buy_button.add_theme_font_size_override("font_size", BUTTON_FONT_SIZE)
	buy_button.pressed.connect(_on_buy_pressed)
	card_vbox.add_child(buy_button)

	var buy_row: HBoxContainer = HBoxContainer.new()
	buy_row.name = "BuyRow"
	buy_row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	buy_row.alignment = BoxContainer.ALIGNMENT_CENTER
	buy_row.add_theme_constant_override("separation", 10)
	buy_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	buy_button.add_child(buy_row)

	buy_fish_icon = FishIconScript.new()
	buy_fish_icon.name = "FishIcon"
	buy_fish_icon.custom_minimum_size = FISH_ICON_SIZE
	buy_fish_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	buy_fish_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	buy_row.add_child(buy_fish_icon)

	buy_label = Label.new()
	buy_label.name = "BuyLabel"
	buy_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	buy_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	buy_label.add_theme_font_size_override("font_size", BUTTON_FONT_SIZE)
	buy_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	buy_row.add_child(buy_label)

	close_button = Button.new()
	close_button.name = "CloseButton"
	close_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	close_button.custom_minimum_size = Vector2(0.0, MIN_BUTTON_HEIGHT)
	close_button.add_theme_font_size_override("font_size", BUTTON_FONT_SIZE)
	close_button.pressed.connect(_on_close_pressed)
	card_vbox.add_child(close_button)


func _connect_signals() -> void:
	if not resized.is_connected(_on_resized):
		resized.connect(_on_resized)
	var palette_node: Node = _get_palette()
	if palette_node != null and palette_node.has_signal("theme_changed"):
		if not palette_node.is_connected("theme_changed", _on_theme_changed):
			palette_node.connect("theme_changed", _on_theme_changed)
	var gs: Node = _get_game_state()
	if gs != null and gs.has_signal("fish_changed"):
		if not gs.is_connected("fish_changed", _on_fish_changed):
			gs.connect("fish_changed", _on_fish_changed)


func _disconnect_signals() -> void:
	if resized.is_connected(_on_resized):
		resized.disconnect(_on_resized)
	var palette_node: Node = _get_palette()
	if palette_node != null and palette_node.has_signal("theme_changed"):
		if palette_node.is_connected("theme_changed", _on_theme_changed):
			palette_node.disconnect("theme_changed", _on_theme_changed)
	var gs: Node = _get_game_state()
	if gs != null and gs.has_signal("fish_changed"):
		if gs.is_connected("fish_changed", _on_fish_changed):
			gs.disconnect("fish_changed", _on_fish_changed)


func _on_resized() -> void:
	_update_card_width()


func _update_card_width() -> void:
	if card == null:
		return
	var avail_w: float = size.x
	if avail_w <= 0.0:
		avail_w = MAX_CARD_WIDTH + CARD_SIDE_MARGIN
	var card_w: float = clampf(avail_w - CARD_SIDE_MARGIN, 280.0, MAX_CARD_WIDTH)
	card.custom_minimum_size = Vector2(card_w, 0.0)


func _on_fish_changed(_amount: int) -> void:
	_refresh_buy_state()


func _on_buy_pressed() -> void:
	if not _is_open:
		return
	_play_sfx(&"ui_tap")
	var gs: Node = _get_game_state()
	if gs == null or not gs.has_method("spend_fish"):
		_refresh_buy_state()
		return
	var spent: bool = bool(gs.call("spend_fish", _fish_price))
	if not spent:
		_refresh_buy_state()
		return
	if gs.has_method("add_hints"):
		gs.call("add_hints", 1)
	close()
	purchased.emit()


func _on_close_pressed() -> void:
	if not _is_open:
		return
	_play_sfx(&"ui_tap")
	_trigger_close()


func _on_backdrop_gui_input(event: InputEvent) -> void:
	if not _is_open or not visible:
		return
	if _is_tap_event(event):
		if backdrop != null and backdrop.is_inside_tree():
			backdrop.accept_event()
		_trigger_close()


func _trigger_close() -> void:
	if not _is_open:
		return
	close()
	closed.emit()


func _refresh_texts() -> void:
	if title_label != null:
		title_label.text = tr("HINT_NONE_LEFT")
	if watch_button != null:
		watch_button.text = "%s (%s)" % [tr("WATCH_AD_HINT"), tr("SOON")]
		watch_button.disabled = true
	if buy_button != null:
		buy_button.text = ""
	if buy_label != null:
		buy_label.text = _format_tr("BUY_HINT", _fish_price)
	if close_button != null:
		close_button.text = tr("CLOSE")


func _refresh_buy_state() -> void:
	if buy_button != null:
		buy_button.disabled = _current_fish() < _fish_price
		var buy_text_col: Color = _palette_color("bg") if _is_night_mode() else _palette_color("text")
		_refresh_buy_visuals(buy_text_col)
	if watch_button != null:
		watch_button.disabled = true


func _refresh_buy_visuals(base_text_col: Color) -> void:
	var is_disabled: bool = buy_button != null and buy_button.disabled
	if buy_label != null:
		var col: Color = Color(base_text_col.r, base_text_col.g, base_text_col.b, 0.45) if is_disabled else base_text_col
		buy_label.add_theme_color_override("font_color", col)
	if buy_fish_icon != null:
		buy_fish_icon.modulate.a = 0.55 if is_disabled else 1.0
		buy_fish_icon.queue_redraw()


func _current_fish() -> int:
	var gs: Node = _get_game_state()
	if gs == null:
		return 0
	var raw: Variant = gs.get("fish")
	if raw is int or raw is float:
		return int(raw)
	return 0


func _format_tr(key: String, value: int) -> String:
	var pattern: String = tr(key)
	if pattern.contains("%"):
		return pattern % value
	return "%s %d" % [pattern, value]


func _is_tap_event(event: InputEvent) -> bool:
	if event is InputEventScreenTouch:
		return (event as InputEventScreenTouch).pressed
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		return mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed
	return false


func _event_position(event: InputEvent) -> Vector2:
	if event is InputEventScreenTouch:
		return (event as InputEventScreenTouch).position
	if event is InputEventMouseButton:
		return (event as InputEventMouseButton).position
	return Vector2.ZERO


func _point_inside_card(local_pos: Vector2) -> bool:
	if card == null or card.size.x <= 0.0 or card.size.y <= 0.0:
		return false
	var global_pos: Vector2 = get_global_transform() * local_pos
	return card.get_global_rect().has_point(global_pos)


func _kill_fade_tween() -> void:
	if _fade_tween != null and _fade_tween.is_valid():
		_fade_tween.kill()
	_fade_tween = null


func _apply_palette() -> void:
	var is_night: bool = _is_night_mode()
	var bg_col: Color = _palette_color("bg")
	var text_col: Color = _palette_color("text")
	var grid_col: Color = _palette_color("grid")
	var positive_col: Color = _palette_color("positive")
	var border_col: Color = grid_col.lightened(0.16) if is_night else grid_col.darkened(0.08)
	var shadow_col: Color = Color(text_col.r, text_col.g, text_col.b, 0.16)

	if backdrop != null:
		if is_night:
			var night_dim: Color = bg_col.darkened(0.55)
			backdrop.color = Color(night_dim.r, night_dim.g, night_dim.b, 0.68)
		else:
			backdrop.color = Color(text_col.r, text_col.g, text_col.b, 0.46)

	if card != null:
		var card_fill: Color = bg_col.lerp(grid_col, 0.35) if is_night else bg_col
		var card_shadow: Color = Color(0.0, 0.0, 0.0, 0.36) if is_night else Color(text_col.r, text_col.g, text_col.b, 0.22)
		var card_box: StyleBoxFlat = _make_rounded_box(
			card_fill,
			CARD_CORNER_RADIUS,
			border_col,
			2,
			card_shadow,
			16,
			Vector2(0.0, 8.0)
		)
		card_box.content_margin_left = 28.0
		card_box.content_margin_top = 32.0
		card_box.content_margin_right = 28.0
		card_box.content_margin_bottom = 28.0
		card.add_theme_stylebox_override("panel", card_box)

	if title_label != null:
		title_label.add_theme_color_override("font_color", text_col)

	if watch_button != null:
		_apply_button_palette(watch_button, grid_col, border_col, text_col, shadow_col, 20.0)

	if buy_button != null:
		var buy_text_col: Color = bg_col if is_night else text_col
		_apply_button_palette(
			buy_button,
			positive_col,
			positive_col.darkened(0.12),
			buy_text_col,
			shadow_col,
			20.0
		)
		_refresh_buy_visuals(buy_text_col)

	if close_button != null:
		_apply_button_palette(close_button, grid_col, border_col, text_col, shadow_col, 20.0)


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


func _on_theme_changed(_is_night: bool) -> void:
	_apply_palette()


func _should_reduce_motion() -> bool:
	if not is_inside_tree():
		return false
	var sm: Node = get_node_or_null("/root/SaveManager")
	if sm != null and sm.has_method("get_value"):
		return bool(sm.call("get_value", "settings.reduce_motion", false))
	return false


func _get_palette() -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null("/root/Palette")


func _get_game_state() -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null("/root/GameState")


func _get_audio() -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null(^"/root/Audio")


func _play_sfx(id: StringName) -> void:
	var audio: Node = _get_audio()
	if audio != null and audio.has_method("play_sfx"):
		audio.call("play_sfx", id)


func _is_night_mode() -> bool:
	var palette_node: Node = _get_palette()
	if palette_node != null and palette_node.has_method("is_night"):
		return bool(palette_node.call("is_night"))
	return false


func _palette_color(key: String) -> Color:
	var palette_node: Node = _get_palette()
	if palette_node != null and palette_node.has_method("color"):
		var col: Variant = palette_node.call("color", key)
		if col is Color:
			return col as Color
	var day_dict: Dictionary = PaletteScript.DAY
	if day_dict.has(key):
		var day_col: Variant = day_dict[key]
		if day_col is Color:
			return day_col as Color
	var night_dict: Dictionary = PaletteScript.NIGHT
	if night_dict.has(key):
		var night_col: Variant = night_dict[key]
		if night_col is Color:
			return night_col as Color
	return Color.WHITE
