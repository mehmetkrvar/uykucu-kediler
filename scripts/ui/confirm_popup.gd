class_name ConfirmPopup
extends Control

## Cozy full-rect confirmation modal for Uykucu Kediler (Sleepy Cats).
## Uses UiTheme and UiWidgets (backdrop scrim, popup card with peeking cat,
## 3D pillow buttons, spring entrance, and AppSettings accessibility scaling).
## Tapping the dim background or pressing Android back cancels and closes.

const SafeAreaContainerScript = preload("res://scripts/ui/safe_area_container.gd")
const THEME_PATH: String = "res://ui/theme/main_theme.tres"

const MIN_BUTTON_HEIGHT: float = 96.0
const MESSAGE_MIN_HEIGHT: float = 160.0
const MAX_CARD_WIDTH: float = 600.0
const CARD_SIDE_MARGIN: float = 64.0

signal confirmed
signal cancelled

var safe_area_container: SafeAreaContainerScript = null
var backdrop: ColorRect = null
var card: PanelContainer = null
var message_label: Label = null
var yes_button: Button = null
var no_button: Button = null

var _day_card_box: StyleBoxTexture = null
var _close_icon_tex: Texture2D = null
var _ui_built: bool = false
var _is_open: bool = false
var _raw_message: String = ""
var _raw_yes_text: String = "YES"
var _raw_no_text: String = "NO"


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
	AppSettings.apply_accessibility_to_tree(self)


func _exit_tree() -> void:
	UiWidgets.cancel_modal_tween(self, card)
	_disconnect_signals()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_refresh_texts()
	elif what == NOTIFICATION_WM_GO_BACK_REQUEST and _is_open:
		_trigger_cancel()


func _unhandled_input(event: InputEvent) -> void:
	if not _is_open or not visible:
		return
	if event.is_action_pressed("ui_cancel"):
		var vp: Viewport = get_viewport()
		if vp != null:
			vp.set_input_as_handled()
		_trigger_cancel()


func _gui_input(event: InputEvent) -> void:
	if not _is_open or not visible:
		return
	if _is_tap_event(event):
		var local_pos: Vector2 = _event_position(event)
		if not _point_inside_card(local_pos):
			if is_inside_tree():
				accept_event()
			_trigger_cancel()


## Opens the modal with localized prompt and button texts.
func open(message: String, yes_text: String, no_text: String) -> void:
	_ensure_ui()
	_raw_message = message
	_raw_yes_text = yes_text if not yes_text.is_empty() else "YES"
	_raw_no_text = no_text if not no_text.is_empty() else "NO"

	_refresh_texts()
	_apply_palette()
	_update_card_width()
	AppSettings.apply_accessibility_to_tree(self)

	_is_open = true
	visible = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	UiWidgets.modal_open(self, card)


## Synchronously hides the modal without emitting confirmed or cancelled.
func close() -> void:
	UiWidgets.cancel_modal_tween(self, card)
	_is_open = false
	visible = false


func _ensure_ui() -> void:
	if _ui_built:
		return
	_ui_built = true
	_close_icon_tex = ArtAssets.icon("close_x")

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
	card_vbox.add_theme_constant_override("separation", 28)
	card_vbox.mouse_filter = Control.MOUSE_FILTER_PASS
	card.add_child(card_vbox)

	# Top half of card: warm centered prompt text.
	var message_wrap: MarginContainer = MarginContainer.new()
	message_wrap.name = "MessageWrap"
	message_wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	message_wrap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	message_wrap.custom_minimum_size = Vector2(0.0, MESSAGE_MIN_HEIGHT)
	message_wrap.add_theme_constant_override("margin_left", UiTokens.SP_SM)
	message_wrap.add_theme_constant_override("margin_right", UiTokens.SP_SM)
	message_wrap.add_theme_constant_override("margin_top", UiTokens.SP_SM)
	message_wrap.add_theme_constant_override("margin_bottom", UiTokens.SP_SM)
	message_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card_vbox.add_child(message_wrap)

	message_label = Label.new()
	message_label.name = "MessageLabel"
	message_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	message_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	message_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	message_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	message_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	message_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	message_wrap.add_child(message_label)

	# Bottom half of card: >= 96 px high No / Yes buttons.
	var buttons_row: HBoxContainer = HBoxContainer.new()
	buttons_row.name = "ButtonsRow"
	buttons_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	buttons_row.add_theme_constant_override("separation", UiTokens.SP_MD)
	buttons_row.mouse_filter = Control.MOUSE_FILTER_PASS
	card_vbox.add_child(buttons_row)

	no_button = Button.new()
	no_button.name = "NoButton"
	no_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	no_button.custom_minimum_size = Vector2(0.0, MIN_BUTTON_HEIGHT)
	no_button.pressed.connect(_on_no_pressed)
	buttons_row.add_child(no_button)

	yes_button = Button.new()
	yes_button.name = "YesButton"
	yes_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	yes_button.custom_minimum_size = Vector2(0.0, MIN_BUTTON_HEIGHT)
	yes_button.pressed.connect(_on_yes_pressed)
	buttons_row.add_child(yes_button)


func _connect_signals() -> void:
	if not resized.is_connected(_on_resized):
		resized.connect(_on_resized)
	var palette_node: Node = _get_palette()
	if palette_node != null and palette_node.has_signal("theme_changed"):
		if not palette_node.is_connected("theme_changed", _on_theme_changed):
			palette_node.connect("theme_changed", _on_theme_changed)


func _disconnect_signals() -> void:
	if resized.is_connected(_on_resized):
		resized.disconnect(_on_resized)
	var palette_node: Node = _get_palette()
	if palette_node != null and palette_node.has_signal("theme_changed"):
		if palette_node.is_connected("theme_changed", _on_theme_changed):
			palette_node.disconnect("theme_changed", _on_theme_changed)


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


func _on_yes_pressed() -> void:
	if not _is_open:
		return
	_play_sfx(&"ui_tap")
	close()
	confirmed.emit()


func _on_no_pressed() -> void:
	if not _is_open:
		return
	_play_sfx(&"ui_tap")
	_trigger_cancel()


func _on_backdrop_gui_input(event: InputEvent) -> void:
	if not _is_open or not visible:
		return
	if _is_tap_event(event):
		if backdrop != null and backdrop.is_inside_tree():
			backdrop.accept_event()
		_trigger_cancel()


func _trigger_cancel() -> void:
	if not _is_open:
		return
	close()
	cancelled.emit()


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


func _refresh_texts() -> void:
	if message_label != null:
		message_label.text = tr(_raw_message) if not _raw_message.is_empty() else ""
	if yes_button != null:
		yes_button.text = tr(_raw_yes_text)
		AppSettings.set_accessible_label(yes_button, yes_button.text)
	if no_button != null:
		no_button.text = tr(_raw_no_text)
		AppSettings.set_accessible_label(no_button, no_button.text)


func _apply_palette() -> void:
	UiWidgets.style_modal(backdrop, card)
	if card != null and not UiTokens.is_night() and not UiTokens.high_contrast():
		if _day_card_box == null:
			_day_card_box = ArtAssets.make_kit_stylebox("card_panel", 176, 0.18, 0.16, 0.22, 28.0, 26.0, Color.WHITE)
		if _day_card_box != null:
			card.add_theme_stylebox_override(&"panel", _day_card_box)
	if message_label != null:
		UiTheme.apply_label(message_label, UiTokens.TYPE_H1, &"bold", "text")
	if no_button != null:
		UiTheme.apply_button(no_button, UiTheme.Variant.SECONDARY, UiTokens.TYPE_H2)
		if _close_icon_tex != null:
			ArtAssets.apply_button_icon(no_button, _close_icon_tex, 24, 10)
	if yes_button != null:
		UiTheme.apply_button(yes_button, UiTheme.Variant.PRIMARY, UiTokens.TYPE_H2)


func _on_theme_changed(_is_night: bool) -> void:
	_apply_palette()
	AppSettings.apply_accessibility_to_tree(self)


func _get_palette() -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null(^"/root/Palette")


func _get_audio() -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null(^"/root/Audio")


func _play_sfx(id: StringName) -> void:
	var audio: Node = _get_audio()
	if audio != null and audio.has_method("play_sfx"):
		audio.call("play_sfx", id)
