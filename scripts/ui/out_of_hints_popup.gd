class_name OutOfHintsPopup
extends Control

## Cozy full-rect modal shown when the player has 0 hints left (design 15.5).
## Uses UiTheme and UiWidgets (backdrop scrim, popup card with peeking cat,
## current fish FishPill, glowing bulb icon, 3D pillow buttons >= 96 px,
## spring entrance, and AppSettings accessibility scaling).

const SafeAreaContainerScript = preload("res://scripts/ui/safe_area_container.gd")
const RewardsScript = preload("res://scripts/core/rewards.gd")
const FishIconScript = preload("res://scripts/ui/fish_icon.gd")
const THEME_PATH: String = "res://ui/theme/main_theme.tres"

const DEFAULT_FISH_PRICE: int = RewardsScript.HINT_PRICE
const FISH_ICON_SIZE: Vector2 = Vector2(28.0, 20.0)
const BULB_ICON_SIZE: Vector2 = Vector2(36.0, 36.0)
const SAD_PAMUK_SIZE: Vector2 = Vector2(132.0, 132.0)
const MIN_BUTTON_HEIGHT: float = 96.0
const MAX_CARD_WIDTH: float = 600.0
const CARD_SIDE_MARGIN: float = 64.0

signal purchased
signal closed

var safe_area_container: SafeAreaContainerScript = null
var backdrop: ColorRect = null
var card: PanelContainer = null
var title_label: Label = null
var bulb_icon: UiIconView = null
var fish_pill: FishPill = null
var watch_button: Button = null
var buy_button: Button = null
var buy_fish_icon: FishIconScript = null
var buy_label: Label = null
var close_button: Button = null

var _sad_pamuk: _SadPamukView = null
var _day_card_box: StyleBoxTexture = null
var _close_icon_tex: Texture2D = null
var _ui_built: bool = false
var _is_open: bool = false
var _fish_price: int = DEFAULT_FISH_PRICE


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
	if fish_pill != null:
		fish_pill.set_amount(_current_fish(), false)
	AppSettings.apply_accessibility_to_tree(self)


func _exit_tree() -> void:
	UiWidgets.cancel_modal_tween(self, card)
	if _sad_pamuk != null:
		_sad_pamuk.set_active(false)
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


## Opens the modal for buying a hint at `price` fish and syncs current fish balance.
func open(price: int = DEFAULT_FISH_PRICE) -> void:
	_ensure_ui()
	_fish_price = maxi(0, price)

	_refresh_texts()
	_apply_palette()
	_refresh_buy_state()
	if fish_pill != null:
		fish_pill.set_amount(_current_fish(), false)
	_update_card_width()
	AppSettings.apply_accessibility_to_tree(self)

	_is_open = true
	visible = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	if _sad_pamuk != null:
		_sad_pamuk.set_active(true)
	UiWidgets.modal_open(self, card)


## Synchronously hides the modal without emitting purchased or closed.
func close() -> void:
	UiWidgets.cancel_modal_tween(self, card)
	if _sad_pamuk != null:
		_sad_pamuk.set_active(false)
	_is_open = false
	visible = false


## Returns true while the modal is open and visible.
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
	card_vbox.add_theme_constant_override("separation", UiTokens.SP_MD)
	card_vbox.mouse_filter = Control.MOUSE_FILTER_PASS
	card.add_child(card_vbox)

	var title_wrap: MarginContainer = MarginContainer.new()
	title_wrap.name = "TitleWrap"
	title_wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_wrap.add_theme_constant_override("margin_left", UiTokens.SP_SM)
	title_wrap.add_theme_constant_override("margin_right", UiTokens.SP_SM)
	title_wrap.add_theme_constant_override("margin_top", UiTokens.SP_XS)
	title_wrap.add_theme_constant_override("margin_bottom", UiTokens.SP_XS)
	title_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card_vbox.add_child(title_wrap)

	var header_vbox: VBoxContainer = VBoxContainer.new()
	header_vbox.name = "HeaderVBox"
	header_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header_vbox.add_theme_constant_override("separation", UiTokens.SP_SM)
	header_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_wrap.add_child(header_vbox)

	_close_icon_tex = ArtAssets.icon("close_x")

	_sad_pamuk = _SadPamukView.new()
	_sad_pamuk.name = "SadPamukArt"
	_sad_pamuk.custom_minimum_size = SAD_PAMUK_SIZE
	_sad_pamuk.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_sad_pamuk.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sad_pamuk.load_art()
	header_vbox.add_child(_sad_pamuk)

	bulb_icon = UiIconView.new()
	bulb_icon.name = "BulbIcon"
	bulb_icon.icon_id = &"bulb"
	bulb_icon.primary_key = "accent"
	bulb_icon.secondary_key = "lamp"
	bulb_icon.ink_key = "text"
	bulb_icon.custom_minimum_size = BULB_ICON_SIZE
	bulb_icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	bulb_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header_vbox.add_child(bulb_icon)

	var has_sad_art: bool = _sad_pamuk.has_art()
	_sad_pamuk.visible = has_sad_art
	bulb_icon.visible = not has_sad_art

	title_label = Label.new()
	title_label.name = "TitleLabel"
	title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header_vbox.add_child(title_label)

	fish_pill = FishPill.new()
	fish_pill.name = "FishPill"
	fish_pill.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	header_vbox.add_child(fish_pill)

	# Ads arrive later: shown disabled with a soft "soon" label.
	watch_button = Button.new()
	watch_button.name = "WatchVideoButton"
	watch_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	watch_button.custom_minimum_size = Vector2(0.0, MIN_BUTTON_HEIGHT)
	watch_button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	watch_button.disabled = true
	card_vbox.add_child(watch_button)

	buy_button = Button.new()
	buy_button.name = "BuyHintButton"
	buy_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	buy_button.custom_minimum_size = Vector2(0.0, MIN_BUTTON_HEIGHT)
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
	buy_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	buy_row.add_child(buy_label)

	close_button = Button.new()
	close_button.name = "CloseButton"
	close_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	close_button.custom_minimum_size = Vector2(0.0, MIN_BUTTON_HEIGHT)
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
		AppSettings.set_accessible_label(watch_button, watch_button.text)
	if buy_button != null:
		buy_button.text = ""
	if buy_label != null:
		buy_label.text = _format_tr("BUY_HINT", _fish_price)
		if buy_button != null:
			AppSettings.set_accessible_label(buy_button, buy_label.text)
	if close_button != null:
		close_button.text = tr("CLOSE")
		AppSettings.set_accessible_label(close_button, close_button.text)


func _refresh_buy_state() -> void:
	if buy_button != null:
		buy_button.disabled = _current_fish() < _fish_price
		_refresh_buy_visuals()
	if watch_button != null:
		watch_button.disabled = true


func _refresh_buy_visuals() -> void:
	var is_disabled: bool = buy_button != null and buy_button.disabled
	var base_text_col: Color = UiTokens.color("on_positive")
	if buy_label != null:
		var col: Color = Color(base_text_col.r, base_text_col.g, base_text_col.b, 0.45) if is_disabled else base_text_col
		buy_label.add_theme_color_override(&"font_color", col)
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


func _apply_palette() -> void:
	UiWidgets.style_modal(backdrop, card)
	if card != null and not UiTokens.is_night() and not UiTokens.high_contrast():
		if _day_card_box == null:
			_day_card_box = ArtAssets.make_kit_stylebox("card_panel", 176, 0.18, 0.16, 0.22, 28.0, 26.0, Color.WHITE)
		if _day_card_box != null:
			card.add_theme_stylebox_override(&"panel", _day_card_box)
	if _sad_pamuk != null:
		_sad_pamuk.queue_redraw()
	if title_label != null:
		UiTheme.apply_label(title_label, UiTokens.TYPE_H1, &"display", "text")
	if bulb_icon != null:
		bulb_icon.queue_redraw()
	if fish_pill != null:
		fish_pill.apply_theme()
	if watch_button != null:
		UiTheme.apply_button(watch_button, UiTheme.Variant.SECONDARY, UiTokens.TYPE_BODY)
	if buy_button != null:
		UiTheme.apply_button(buy_button, UiTheme.Variant.PRIMARY, UiTokens.TYPE_H2)
	if buy_label != null:
		UiTheme.apply_label(buy_label, UiTokens.TYPE_H2, &"bold", "on_positive")
	_refresh_buy_visuals()
	if close_button != null:
		UiTheme.apply_button(close_button, UiTheme.Variant.SECONDARY, UiTokens.TYPE_H2)
		if _close_icon_tex != null:
			ArtAssets.apply_button_icon(close_button, _close_icon_tex, 24, 10)


func _on_theme_changed(_is_night: bool) -> void:
	_apply_palette()
	AppSettings.apply_accessibility_to_tree(self)


func _get_palette() -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null(^"/root/Palette")


func _get_game_state() -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null(^"/root/GameState")


func _get_audio() -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null(^"/root/Audio")


func _play_sfx(id: StringName) -> void:
	var audio: Node = _get_audio()
	if audio != null and audio.has_method("play_sfx"):
		audio.call("play_sfx", id)


## Gently bobbing sad Pamuk portrait shown at the top of OutOfHintsPopup.
class _SadPamukView:
	extends Control

	const BOB_PERIOD: float = 2.6
	const BOB_AMPLITUDE: float = 4.5

	var _tex: Texture2D = null
	var _active: bool = false
	var _time: float = 0.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_process(false)

	func load_art() -> void:
		_tex = ArtAssets.pamuk("sad")

	func has_art() -> bool:
		return _tex != null

	func set_active(on: bool) -> void:
		_active = on
		if not on:
			_time = 0.0
		set_process(_active and _tex != null and UiTokens.motion_enabled())
		queue_redraw()

	func _process(delta: float) -> void:
		if not _active or not visible or _tex == null or not UiTokens.motion_enabled():
			set_process(false)
			return
		_time += maxf(delta, 0.0)
		queue_redraw()

	func _draw() -> void:
		if _tex == null or size.x < 16.0 or size.y < 16.0:
			return
		var tsz: Vector2 = _tex.get_size()
		if tsz.x <= 0.0 or tsz.y <= 0.0:
			return
		var motion: bool = _active and UiTokens.motion_enabled()
		var phase: float = (_time / BOB_PERIOD) * TAU
		var bob_y: float = sin(phase) * BOB_AMPLITUDE if motion else 0.0
		var breath: float = sin(phase - 0.5) if motion else 0.0
		var sx: float = 1.0 - breath * 0.014
		var sy: float = 1.0 + breath * 0.022

		var is_night: bool = UiTokens.is_night()
		var center: Vector2 = size * 0.5
		var glow_base: Color = UiTokens.color("lamp") if is_night else UiTokens.color("accent")
		draw_circle(center + Vector2(0.0, 2.0), minf(size.x, size.y) * 0.44,
			Color(glow_base.r, glow_base.g, glow_base.b, 0.14 if is_night else 0.11))

		var lift: float = clampf((-bob_y + BOB_AMPLITUDE) / (BOB_AMPLITUDE * 2.0), 0.0, 1.0)
		var sh_col: Color = Color(0.04, 0.02, 0.10, lerpf(0.28, 0.16, lift)) if is_night \
			else Color(0.29, 0.23, 0.20, lerpf(0.14, 0.08, lift))
		var sh_rx: float = size.x * lerpf(0.32, 0.27, lift)
		var sh_ry: float = maxf(size.y * 0.06, 4.0)
		draw_set_transform(Vector2(center.x, size.y - 8.0), 0.0, Vector2(sh_rx, sh_ry))
		draw_circle(Vector2.ZERO, 1.0, sh_col)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

		var pad: float = 8.0
		var avail_sz: Vector2 = Vector2(maxf(size.x - pad * 2.0, 16.0), maxf(size.y - pad * 2.0, 16.0))
		var sc: float = minf(avail_sz.x / tsz.x, avail_sz.y / tsz.y)
		var dst_sz: Vector2 = tsz * sc
		var base_rect: Rect2 = Rect2(center - dst_sz * 0.5 + Vector2(0.0, bob_y - 2.0), dst_sz)
		var pivot: Vector2 = Vector2(center.x, base_rect.end.y - dst_sz.y * 0.06)
		var local_rect: Rect2 = Rect2(base_rect.position - pivot, dst_sz)
		draw_set_transform(pivot, 0.0, Vector2(sx, sy))
		draw_texture_rect(_tex, local_rect, false, Color.WHITE)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
