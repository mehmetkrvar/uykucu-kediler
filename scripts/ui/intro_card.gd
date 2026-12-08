class_name IntroCard
extends Control

## Day 14 (design 5): animated introduction card shown once the first time a mechanic appears.
## Full-screen dim + warm rounded card with an animated code-drawn illustration on top (~45%),
## title, one sentence, and a large "Got it" button. Tracks seen keys in SaveManager under SAVE_KEY.

const PaletteScript = preload("res://scripts/autoload/palette.gd")
const SafeAreaContainerScript = preload("res://scripts/ui/safe_area_container.gd")
const THEME_PATH: String = "res://ui/theme/main_theme.tres"

const SAVE_KEY: String = "seen_intros"
const CARD_CORNER_RADIUS: int = 32
const BUTTON_CORNER_RADIUS: int = 28
const CORNER_DETAIL: int = 12
const MAX_CARD_WIDTH: float = 600.0
const CARD_SIDE_MARGIN: float = 64.0
const MIN_BUTTON_HEIGHT: float = 96.0
const TITLE_FONT_SIZE: int = 38
const TEXT_FONT_SIZE: int = 27
const BUTTON_FONT_SIZE: int = 32
const FADE_IN_SEC: float = 0.25
const OUTSIDE_TAP_GUARD_MS: int = 600

signal closed

var intro_key: String = ""
var room_index: int = 0
var safe_area_container: SafeAreaContainerScript = null
var backdrop: ColorRect = null
var card: PanelContainer = null
var title_label: Label = null
var text_label: Label = null
var ok_button: Button = null

var _illustration: _IntroIllustration = null
var _day_card_box: StyleBoxTexture = null
var _ui_built: bool = false
var _is_open: bool = false
var _opened_msec: int = 0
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
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if theme == null and ResourceLoader.exists(THEME_PATH):
		theme = load(THEME_PATH) as Theme

	_ensure_ui()
	_connect_signals()
	_update_card_size()
	_apply_palette()
	_refresh_texts()


func _exit_tree() -> void:
	_kill_fade_tween()
	if _illustration != null:
		_illustration.set_active(false)
	_disconnect_signals()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and title_label != null:
		_refresh_texts()
	elif what == NOTIFICATION_WM_GO_BACK_REQUEST and _is_open:
		close()


func _unhandled_input(event: InputEvent) -> void:
	if not _is_open or not visible:
		return
	if event.is_action_pressed("ui_cancel"):
		var vp: Viewport = get_viewport()
		if vp != null:
			vp.set_input_as_handled()
		close()


static func has_seen(key: String) -> bool:
	if key.is_empty():
		return false
	var sm: Node = _save_manager()
	if sm == null or not sm.has_method("get_value"):
		return false
	var raw: Variant = sm.call("get_value", SAVE_KEY, [])
	if not (raw is Array):
		return false
	for item: Variant in (raw as Array):
		if str(item) == key:
			return true
	return false


static func mark_seen(key: String) -> void:
	if key.is_empty():
		return
	var sm: Node = _save_manager()
	if sm == null or not sm.has_method("get_value") or not sm.has_method("set_value"):
		return
	var raw: Variant = sm.call("get_value", SAVE_KEY, [])
	var seen: Array[String] = []
	if raw is Array:
		for item: Variant in (raw as Array):
			var s: String = str(item)
			if not s.is_empty() and not seen.has(s):
				seen.append(s)
	if seen.has(key):
		return
	seen.append(key)
	sm.call("set_value", SAVE_KEY, seen)


func is_open() -> bool:
	return _is_open


func open(key: String, p_room_index: int = 0) -> void:
	intro_key = key
	room_index = p_room_index
	mark_seen(key)

	_ensure_ui()
	_refresh_texts()
	_apply_palette()
	_update_card_size()

	var reduced: bool = _should_reduce_motion()
	if _illustration != null:
		_illustration.configure(intro_key, room_index, reduced)
		_illustration.set_active(true)

	_kill_fade_tween()
	_opened_msec = Time.get_ticks_msec()
	_is_open = true
	visible = true
	mouse_filter = Control.MOUSE_FILTER_STOP

	if is_inside_tree() and not reduced:
		modulate.a = 0.0
		if card != null:
			var card_sz: Vector2 = card.size if (card.size.x > 0.0 and card.size.y > 0.0) else card.get_combined_minimum_size()
			card.pivot_offset = card_sz * 0.5
			card.scale = Vector2(0.94, 0.94)
		_fade_tween = create_tween().set_parallel(true)
		_fade_tween.tween_property(self, "modulate:a", 1.0, FADE_IN_SEC) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		if card != null:
			_fade_tween.tween_property(card, "scale", Vector2.ONE, FADE_IN_SEC) \
				.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	else:
		modulate.a = 1.0
		if card != null:
			card.scale = Vector2.ONE


func close() -> void:
	if not _is_open:
		return
	_kill_fade_tween()
	_is_open = false
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	modulate.a = 1.0
	if card != null:
		card.scale = Vector2.ONE
	if _illustration != null:
		_illustration.set_active(false)
	closed.emit()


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
	top_spacer.size_flags_stretch_ratio = 1.0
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
	bottom_spacer.size_flags_stretch_ratio = 0.72
	bottom_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layout_vbox.add_child(bottom_spacer)

	var card_vbox: VBoxContainer = VBoxContainer.new()
	card_vbox.name = "CardVBox"
	card_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card_vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	card_vbox.add_theme_constant_override("separation", 18)
	card_vbox.mouse_filter = Control.MOUSE_FILTER_PASS
	card.add_child(card_vbox)

	_illustration = _IntroIllustration.new()
	_illustration.name = "Illustration"
	_illustration.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_illustration.custom_minimum_size = Vector2(0.0, 300.0)
	_illustration.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card_vbox.add_child(_illustration)

	title_label = Label.new()
	title_label.name = "TitleLabel"
	title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title_label.add_theme_font_size_override("font_size", TITLE_FONT_SIZE)
	title_label.add_theme_constant_override("outline_size", 2)
	title_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card_vbox.add_child(title_label)

	text_label = Label.new()
	text_label.name = "TextLabel"
	text_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	text_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text_label.add_theme_font_size_override("font_size", TEXT_FONT_SIZE)
	text_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card_vbox.add_child(text_label)

	var btn_spacer: Control = Control.new()
	btn_spacer.name = "ButtonSpacer"
	btn_spacer.custom_minimum_size = Vector2(0.0, 8.0)
	btn_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card_vbox.add_child(btn_spacer)

	ok_button = Button.new()
	ok_button.name = "OkButton"
	ok_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ok_button.custom_minimum_size = Vector2(0.0, MIN_BUTTON_HEIGHT)
	ok_button.add_theme_font_size_override("font_size", BUTTON_FONT_SIZE)
	ok_button.pressed.connect(_on_ok_pressed)
	card_vbox.add_child(ok_button)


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
	_update_card_size()


func _update_card_size() -> void:
	if card == null:
		return
	var avail_w: float = size.x if size.x > 0.0 else (MAX_CARD_WIDTH + CARD_SIDE_MARGIN)
	var avail_h: float = size.y if size.y > 0.0 else 1280.0
	var card_w: float = clampf(avail_w - CARD_SIDE_MARGIN, 280.0, MAX_CARD_WIDTH)
	card.custom_minimum_size = Vector2(card_w, 0.0)
	if _illustration != null:
		# About 45% of the card height goes to the animated illustration; fits 4x3 and 5x3 mini boards.
		var illus_h: float = clampf(avail_h * 0.25, 224.0, 320.0)
		_illustration.custom_minimum_size = Vector2(0.0, illus_h)


func _on_ok_pressed() -> void:
	if not _is_open:
		return
	_play_sfx(&"ui_tap")
	close()


func _on_backdrop_gui_input(event: InputEvent) -> void:
	if not _is_open or not visible:
		return
	var is_tap: bool = false
	var consume: bool = false
	if event is InputEventScreenTouch:
		var touch: InputEventScreenTouch = event as InputEventScreenTouch
		consume = true
		is_tap = touch.pressed
	elif event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			consume = true
			is_tap = mb.pressed
	if not consume:
		return
	if backdrop != null and backdrop.is_inside_tree():
		backdrop.accept_event()
	if is_tap and Time.get_ticks_msec() - _opened_msec >= OUTSIDE_TAP_GUARD_MS:
		_play_sfx(&"ui_tap")
		close()


func _refresh_texts() -> void:
	var upper_key: String = intro_key.to_upper()
	if title_label != null:
		title_label.text = tr("INTRO_%s_TITLE" % upper_key) if not upper_key.is_empty() else ""
	if text_label != null:
		text_label.text = tr("INTRO_%s_TEXT" % upper_key) if not upper_key.is_empty() else ""
	if ok_button != null:
		ok_button.text = tr("GOT_IT")


func _apply_palette() -> void:
	var is_night: bool = _is_night_mode()
	var bg_col: Color = _palette_color("bg")
	var text_col: Color = _palette_color("text")
	var grid_col: Color = _palette_color("grid")
	var positive_col: Color = _palette_color("positive")
	var warning_col: Color = _palette_color("warning")
	var lamp_col: Color = _palette_color("lamp")
	var border_col: Color = grid_col.lightened(0.16) if is_night else grid_col.darkened(0.08)
	var shadow_col: Color = Color(text_col.r, text_col.g, text_col.b, 0.16)

	if backdrop != null:
		if is_night:
			var night_dim: Color = bg_col.darkened(0.55)
			backdrop.color = Color(night_dim.r, night_dim.g, night_dim.b, 0.68)
		else:
			backdrop.color = Color(text_col.r, text_col.g, text_col.b, 0.46)

	if card != null:
		var applied_kit: bool = false
		if not is_night:
			if _day_card_box == null:
				_day_card_box = ArtAssets.make_kit_stylebox("card_panel", 176, 0.18, 0.16, 0.22, 28.0, 28.0, Color.WHITE)
			if _day_card_box != null:
				card.add_theme_stylebox_override("panel", _day_card_box)
				applied_kit = true
		if not applied_kit:
			var card_fill: Color = bg_col.lerp(grid_col, 0.35) if is_night else bg_col
			var card_shadow: Color = Color(0.0, 0.0, 0.0, 0.36) if is_night else Color(text_col.r, text_col.g, text_col.b, 0.22)
			var card_box: StyleBoxFlat = _make_rounded_box(
				card_fill,
				CARD_CORNER_RADIUS,
				border_col,
				2,
				card_shadow,
				18,
				Vector2(0.0, 8.0)
			)
			card_box.content_margin_left = 28.0
			card_box.content_margin_top = 28.0
			card_box.content_margin_right = 28.0
			card_box.content_margin_bottom = 28.0
			card.add_theme_stylebox_override("panel", card_box)

	if title_label != null:
		title_label.add_theme_color_override("font_color", text_col)
		title_label.add_theme_color_override("font_outline_color", Color(text_col.r, text_col.g, text_col.b, 0.42))

	if text_label != null:
		text_label.add_theme_color_override("font_color", Color(text_col.r, text_col.g, text_col.b, 0.88))

	if ok_button != null:
		var btn_text_col: Color = bg_col if is_night else text_col
		_apply_button_palette(
			ok_button,
			positive_col,
			positive_col.darkened(0.12),
			btn_text_col,
			shadow_col,
			28.0
		)

	if _illustration != null:
		var ink_col: Color = PaletteScript.DAY["text"]
		var blankets: Array[Color] = []
		for bi: int in range(6):
			blankets.append(_palette_blanket_color(bi))
		_illustration.apply_theme(
			is_night,
			bg_col,
			text_col,
			ink_col,
			grid_col,
			positive_col,
			warning_col,
			lamp_col,
			blankets
		)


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


func _kill_fade_tween() -> void:
	if _fade_tween != null and _fade_tween.is_valid():
		_fade_tween.kill()
	_fade_tween = null


func _on_theme_changed(_is_night: bool) -> void:
	_apply_palette()


func _should_reduce_motion() -> bool:
	var sm: Node = _save_manager()
	if sm != null and sm.has_method("get_value"):
		return bool(sm.call("get_value", "settings.reduce_motion", false))
	return false


static func _save_manager() -> Node:
	var loop: MainLoop = Engine.get_main_loop()
	if loop is SceneTree:
		var tree: SceneTree = loop as SceneTree
		if tree.root != null:
			return tree.root.get_node_or_null(^"SaveManager")
	return null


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


func _palette_blanket_color(index: int) -> Color:
	var palette_node: Node = _get_palette()
	if palette_node != null and palette_node.has_method("blanket_color"):
		var col: Variant = palette_node.call("blanket_color", index)
		if col is Color:
			return col as Color
	var blankets: Array[Color] = PaletteScript.BLANKETS
	var idx: int = posmod(index, blankets.size())
	return blankets[idx]


## Animated mini-board illustration drawn purely with draw_* primitives.
## Only processes while open and not reduce_motion.
class _IntroIllustration extends Control:
	const LOOP_SEC: float = 3.2
	const STATIC_FINAL_TIME: float = 2.65
	const ANIMATED_KEYS: Array[String] = [
		"obstacle",
		"mystery",
		"box",
		"long",
		"twin",
		"kitten",
		"grumpy",
		"social",
		"window",
		"sleepy",
		"mirror",
	]

	const P_BAD_ALPHA: int = 0
	const P_BAD_GROW: int = 1
	const P_BAD_ORANGE: int = 2
	const P_BAD_SHAKE: int = 3
	const P_HEAD_SHAKE: int = 4
	const P_GOOD_ALPHA: int = 5
	const P_GOOD_GROW: int = 6
	const P_GOOD_SCALE: int = 7
	const P_SLEEPING: int = 8
	const P_Z_PROG: int = 9

	var _key: String = ""
	var _room_index: int = 0
	var _reduce_motion: bool = false
	var _active: bool = false
	var _anim_time: float = 0.0
	var _art_tex: Texture2D = null
	var _sparkle_tex: Texture2D = null

	var _is_night: bool = false
	var _bg: Color = Color("#FFF6EC")
	var _text: Color = Color("#4A3B32")
	var _ink: Color = Color("#4A3B32")
	var _grid: Color = Color("#F3E3CC")
	var _positive: Color = Color("#7BC47F")
	var _warning: Color = Color("#E57373")
	var _lamp: Color = Color("#FFD98E")
	var _blanket_try: Color = Color("#FFB49A")
	var _blanket_ok: Color = Color("#A8E6CF")
	var _fur: Color = Color("#FFE29A")
	var _cheek: Color = Color("#F7A8C4")
	var _blankets: Array[Color] = [
		Color("#FFB49A"),
		Color("#A8E6CF"),
		Color("#CDB4F6"),
		Color("#A0D2EB"),
		Color("#FFE29A"),
		Color("#F7A8C4"),
	]

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_process(false)

	func configure(key: String, p_room_index: int, reduced: bool) -> void:
		_key = key.to_lower()
		_room_index = p_room_index
		_reduce_motion = reduced
		_anim_time = STATIC_FINAL_TIME if reduced else 0.0
		_art_tex = ArtAssets.intro_art(_key)
		if _sparkle_tex == null:
			_sparkle_tex = ArtAssets.vfx("sparkle")
		_sync_process()
		queue_redraw()

	func set_active(on: bool) -> void:
		_active = on
		if on and not _reduce_motion:
			_anim_time = 0.0
		elif on and _reduce_motion:
			_anim_time = STATIC_FINAL_TIME
		_sync_process()
		queue_redraw()

	func apply_theme(
		is_night: bool,
		bg: Color,
		text: Color,
		ink: Color,
		grid: Color,
		positive: Color,
		warning: Color,
		lamp: Color,
		blankets: Array[Color]
	) -> void:
		_is_night = is_night
		_bg = bg
		_text = text
		_ink = ink
		_grid = grid
		_positive = positive
		_warning = warning
		_lamp = lamp
		if not blankets.is_empty():
			_blankets.clear()
			for col: Color in blankets:
				_blankets.append(col)
			_blanket_try = _bcol(0)
			_blanket_ok = _bcol(1)
			_fur = _bcol(4)
			_cheek = _bcol(5)
		queue_redraw()

	func _sync_process() -> void:
		set_process(_active and not _reduce_motion and ANIMATED_KEYS.has(_key))

	func _process(delta: float) -> void:
		if not _active or _reduce_motion:
			set_process(false)
			return
		_anim_time = fmod(_anim_time + maxf(delta, 0.0), LOOP_SEC)
		queue_redraw()

	func _draw() -> void:
		if size.x < 40.0 or size.y < 40.0:
			return
		# Soft warm rounded frame behind the illustration.
		var frame_r: Rect2 = Rect2(Vector2.ZERO, size)
		var frame_rad: float = 22.0
		var frame_fill: Color = _grid.lerp(_bg, 0.42) if not _is_night else _bg.lerp(_grid, 0.55)
		var frame_border: Color = _grid.lightened(0.12) if _is_night else _grid.darkened(0.08)
		var frame_pts: PackedVector2Array = _rounded_rect_points(frame_r, frame_rad, frame_rad, frame_rad, frame_rad)
		draw_colored_polygon(frame_pts, frame_fill)
		draw_polyline(_close_poly(frame_pts), Color(frame_border.r, frame_border.g, frame_border.b, 0.7), 2.0, true)

		if _art_tex != null:
			_draw_painted_intro()
			return

		match _key:
			"obstacle":
				_draw_obstacle_demo()
			"mystery":
				_draw_mystery_demo()
			"box":
				_draw_box_demo()
			"long":
				_draw_long_demo()
			"twin":
				_draw_twin_demo()
			"kitten":
				_draw_kitten_demo()
			"grumpy":
				_draw_grumpy_demo()
			"social":
				_draw_social_demo()
			"window":
				_draw_window_demo()
			"sleepy":
				_draw_sleepy_demo()
			"mirror":
				_draw_mirror_demo()
			_:
				_draw_sitting_cat()

	func _demo_time() -> float:
		return STATIC_FINAL_TIME if _reduce_motion else fmod(_anim_time, LOOP_SEC)

	func _draw_painted_intro() -> void:
		if _art_tex == null:
			return
		var tsz: Vector2 = _art_tex.get_size()
		if tsz.x <= 0.0 or tsz.y <= 0.0:
			return
		var t: float = _demo_time()
		var phase: float = (t / LOOP_SEC) * TAU
		var bob_y: float = 0.0
		var breath: float = 0.0
		var rot: float = 0.0
		if not _reduce_motion:
			bob_y = sin(phase) * 6.0
			breath = sin(phase - 0.5) * 0.018
			rot = sin(phase) * 0.016

		var pad_x: float = 18.0
		var pad_y: float = 16.0
		var avail_sz: Vector2 = Vector2(maxf(size.x - pad_x * 2.0, 20.0), maxf(size.y - pad_y * 2.0, 20.0))
		var sc: float = minf(avail_sz.x / tsz.x, avail_sz.y / tsz.y)
		var dst_sz: Vector2 = tsz * sc
		var center: Vector2 = size * 0.5

		# Soft ground shadow that gently tightens as the painted art floats upward.
		var lift: float = clampf((-bob_y + 6.0) / 12.0, 0.0, 1.0)
		var sh_rx: float = minf(dst_sz.x, dst_sz.y) * lerpf(0.30, 0.25, lift)
		var sh_ry: float = maxf(sh_rx * 0.14, 5.0)
		var sh_c: Vector2 = Vector2(center.x, minf(size.y - 16.0, center.y + dst_sz.y * 0.48))
		var sh_col: Color = Color(0.05, 0.03, 0.12, lerpf(0.28, 0.16, lift)) if _is_night \
			else Color(_ink.r, _ink.g, _ink.b, lerpf(0.14, 0.08, lift))
		draw_set_transform(sh_c, 0.0, Vector2(sh_rx, sh_ry))
		draw_circle(Vector2.ZERO, 1.0, sh_col)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

		var mod: Color = Color(0.95, 0.93, 0.99, 1.0) if _is_night else Color.WHITE
		var local_rect: Rect2 = Rect2(-dst_sz * 0.5, dst_sz)
		draw_set_transform(center + Vector2(0.0, bob_y - 2.0), rot, Vector2(1.0 + breath, 1.0 - breath * 0.6))
		draw_texture_rect(_art_tex, local_rect, false, mod)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

		if _sparkle_tex != null:
			var sp_offsets: Array[Vector2] = [
				Vector2(-dst_sz.x * 0.44, -dst_sz.y * 0.34),
				Vector2(dst_sz.x * 0.44, -dst_sz.y * 0.24),
			]
			for i: int in range(sp_offsets.size()):
				var tw: float = (0.55 + 0.45 * sin(phase + float(i) * PI)) if not _reduce_motion else 0.55
				var sp_sz: float = (18.0 + 4.0 * tw) if i == 0 else (14.0 + 3.0 * tw)
				var sp_pos: Vector2 = center + sp_offsets[i] + Vector2(0.0, bob_y * 0.35)
				ArtAssets.draw_contain(
					self,
					_sparkle_tex,
					Rect2(sp_pos - Vector2(sp_sz, sp_sz) * 0.5, Vector2(sp_sz, sp_sz)),
					Color(1.0, 0.97, 0.88, 0.72 * tw)
				)

	func _bcol(idx: int) -> Color:
		if _blankets.is_empty():
			return _blanket_ok
		return _blankets[posmod(idx, _blankets.size())]

	func _orange_accent() -> Color:
		var mix: Color = _warning.lerp(_lamp, 0.55)
		var sat: float = clampf(mix.s + 0.24, 0.0, 0.85)
		var val: float = clampf(mix.v, 0.88, 0.96) if _is_night else clampf(mix.v * 0.96, 0.84, 0.94)
		return Color.from_hsv(0.078, sat, val, 1.0)

	func _ribbon_color() -> Color:
		var base: Color = _warning.lerp(_cheek, 0.35)
		return base.darkened(0.08)

	func _paw_color() -> Color:
		var base: Color = _bcol(3).lerp(_bcol(2), 0.38)
		return base.darkened(0.28) if _is_night else base.darkened(0.32)

	func _badge_cream() -> Color:
		return _text if _is_night else _bg

	func _mirror_color() -> Color:
		var base: Color = _bcol(2).lerp(_lamp, 0.35)
		return base.lightened(0.18) if _is_night else base.darkened(0.28)

	func _fur_color(variant: int = 0) -> Color:
		if variant == 1:
			var cream: Color = _bg.lerp(_fur, 0.28) if not _is_night else _text.lerp(_fur, 0.35).darkened(0.10)
			return cream
		if variant == 2:
			var ginger: Color = _bcol(0).lerp(_fur, 0.38)
			return ginger.darkened(0.08) if _is_night else ginger
		return _fur.darkened(0.08) if _is_night else _fur

	func _cardboard_color() -> Color:
		if _is_night:
			return _lamp.lerp(_ink, 0.48)
		return _grid.lerp(_ink, 0.22)

	func _fit_board(
		cols: int,
		rows: int,
		pad_left: float = 24.0,
		pad_right: float = 24.0,
		pad_top: float = 34.0,
		pad_bot: float = 20.0,
		max_cell: float = 112.0
	) -> Rect2:
		var avail_w: float = maxf(size.x - pad_left - pad_right, 48.0)
		var avail_h: float = maxf(size.y - pad_top - pad_bot, 40.0)
		var cell_sz: float = minf(minf(avail_w / float(cols), avail_h / float(rows)), max_cell)
		var bw: float = cell_sz * float(cols)
		var bh: float = cell_sz * float(rows)
		var orig: Vector2 = Vector2(
			pad_left + (avail_w - bw) * 0.5,
			pad_top + (avail_h - bh) * 0.5
		)
		return Rect2(orig, Vector2(bw, bh))

	func _cell_rect(orig: Vector2, cell_sz: float, col: float, row: float, w: float = 1.0, h: float = 1.0) -> Rect2:
		return Rect2(orig + Vector2(col * cell_sz, row * cell_sz), Vector2(w * cell_sz, h * cell_sz))

	func _draw_mini_board(board_r: Rect2, cols: int, rows: int) -> void:
		var cell_sz: float = board_r.size.x / float(cols)
		var board_rad: float = minf(14.0, cell_sz * 0.18)

		# Soft drop shadow under the mini board.
		var sh_pts: PackedVector2Array = _rounded_rect_points(
			Rect2(board_r.position + Vector2(0.0, 4.0), board_r.size),
			board_rad, board_rad, board_rad, board_rad
		)
		draw_colored_polygon(sh_pts, Color(_ink.r, _ink.g, _ink.b, 0.18 if _is_night else 0.11))

		var floor_cols: PackedColorArray = RoomTheme.floor_colors(_room_index, _is_night)
		var base_col: Color = floor_cols[0] if floor_cols.size() > 0 else _grid
		var alt_col: Color = floor_cols[1] if floor_cols.size() > 1 else _grid.darkened(0.06)
		var fstyle: StringName = RoomTheme.floor_style(_room_index)

		for row_i: int in range(rows):
			for col_i: int in range(cols):
				var tile_r: Rect2 = Rect2(
					board_r.position + Vector2(float(col_i) * cell_sz, float(row_i) * cell_sz),
					Vector2(cell_sz, cell_sz)
				)
				var r_tl: float = board_rad if (col_i == 0 and row_i == 0) else 0.0
				var r_tr: float = board_rad if (col_i == cols - 1 and row_i == 0) else 0.0
				var r_br: float = board_rad if (col_i == cols - 1 and row_i == rows - 1) else 0.0
				var r_bl: float = board_rad if (col_i == 0 and row_i == rows - 1) else 0.0
				var tile_col: Color = base_col
				if fstyle == RoomTheme.FLOOR_CHECKER:
					if (col_i + row_i) % 2 == 1:
						tile_col = alt_col
				elif row_i % 2 == 1:
					tile_col = alt_col
				var tile_pts: PackedVector2Array = _rounded_rect_points(tile_r, r_tl, r_tr, r_br, r_bl)
				draw_colored_polygon(tile_pts, tile_col)

		var line_col: Color = Color(_text.r, _text.g, _text.b, 0.22 if _is_night else 0.18)
		for cx_i: int in range(1, cols):
			var lx: float = board_r.position.x + float(cx_i) * cell_sz
			draw_line(Vector2(lx, board_r.position.y), Vector2(lx, board_r.end.y), line_col, 1.5, true)
		for cy_i: int in range(1, rows):
			var ly: float = board_r.position.y + float(cy_i) * cell_sz
			draw_line(Vector2(board_r.position.x, ly), Vector2(board_r.end.x, ly), line_col, 1.5, true)

		var border_col: Color = base_col.lightened(0.16) if _is_night else base_col.darkened(0.14)
		var outer_pts: PackedVector2Array = _rounded_rect_points(board_r, board_rad, board_rad, board_rad, board_rad)
		draw_polyline(_close_poly(outer_pts), border_col, 2.0, true)

	func _draw_mini_blanket(
		raw_r: Rect2,
		fill_col: Color,
		alpha: float,
		edge_col: Color,
		edge_w: float = 2.4,
		fill_alpha_mul: float = 0.94,
		pop_scale: float = 1.0,
		shake_x: float = 0.0,
		show_quilt: bool = true
	) -> void:
		if alpha <= 0.01:
			return
		var inset: float = 3.5
		var br: Rect2 = Rect2(
			raw_r.position + Vector2(inset + shake_x, inset),
			raw_r.size - Vector2(inset * 2.0, inset * 2.0)
		)
		if br.size.x <= 6.0 or br.size.y <= 6.0:
			return
		if not is_equal_approx(pop_scale, 1.0):
			var bc: Vector2 = br.get_center()
			br = Rect2(bc - br.size * 0.5 * pop_scale, br.size * pop_scale)
		var brad: float = minf(11.0, minf(br.size.x, br.size.y) * 0.24)
		var pts: PackedVector2Array = _rounded_rect_points(br, brad, brad, brad, brad)
		draw_colored_polygon(pts, Color(fill_col.r, fill_col.g, fill_col.b, fill_alpha_mul * alpha))
		if show_quilt:
			var inner_r: Rect2 = br.grow(-4.5)
			if inner_r.size.x > 8.0 and inner_r.size.y > 8.0:
				var in_rad: float = maxf(brad - 3.5, 2.0)
				var in_pts: PackedVector2Array = _rounded_rect_points(inner_r, in_rad, in_rad, in_rad, in_rad)
				draw_polyline(_close_poly(in_pts), Color(1.0, 1.0, 1.0, 0.30 * alpha), 1.2, true)
		draw_polyline(_close_poly(pts), Color(edge_col.r, edge_col.g, edge_col.b, alpha), edge_w, true)

	func _draw_good_blanket(
		raw_r: Rect2,
		fill_col: Color,
		alpha: float,
		sleeping: bool,
		pop_scale: float = 1.0
	) -> void:
		var edge_col: Color = _positive if sleeping else fill_col.darkened(0.22)
		var edge_w: float = 2.6 if sleeping else 2.0
		_draw_mini_blanket(raw_r, fill_col, alpha, edge_col, edge_w, 0.94, pop_scale, 0.0, true)

	func _draw_wrong_blanket(raw_r: Rect2, alpha: float, orange_mix: float, shake_x: float) -> void:
		var orange: Color = _orange_accent()
		var fill_col: Color = _blanket_try.lerp(orange, orange_mix * 0.35)
		var edge_col: Color = _bg.lerp(orange, orange_mix)
		_draw_mini_blanket(raw_r, fill_col, alpha, edge_col, 3.2, 0.46, 1.0, shake_x, false)

	func _draw_glowing_blanket(raw_r: Rect2, fill_col: Color, pulse: float) -> void:
		var inset: float = 3.5
		var br: Rect2 = Rect2(raw_r.position + Vector2(inset, inset), raw_r.size - Vector2(inset * 2.0, inset * 2.0))
		if br.size.x <= 8.0 or br.size.y <= 8.0:
			return
		var brad: float = minf(11.0, minf(br.size.x, br.size.y) * 0.24)
		var pts: PackedVector2Array = _rounded_rect_points(br, brad, brad, brad, brad)
		var closed: PackedVector2Array = _close_poly(pts)
		var glow_col: Color = _lamp
		draw_polyline(closed, Color(glow_col.r, glow_col.g, glow_col.b, lerpf(0.26, 0.44, pulse)), 8.5, true)
		draw_polyline(closed, Color(glow_col.r, glow_col.g, glow_col.b, lerpf(0.50, 0.72, pulse)), 5.0, true)
		var edge_col: Color = glow_col.lightened(0.16) if _is_night else glow_col.darkened(0.14)
		_draw_mini_blanket(raw_r, fill_col, 1.0, edge_col, 2.8, 0.95, 1.0, 0.0, true)
		var sp_r: float = clampf(minf(br.size.x, br.size.y) * 0.11, 4.5, 8.5) * lerpf(0.85, 1.15, pulse)
		_draw_sparkle(Vector2(br.end.x - 5.0, br.position.y + 5.0), sp_r, glow_col)
		_draw_sparkle(Vector2(br.position.x + 6.0, br.end.y - 6.0), sp_r * 0.78, glow_col)

	func _eval_try_phases(t: float) -> PackedFloat32Array:
		var out: PackedFloat32Array = PackedFloat32Array()
		out.resize(10)
		for i: int in range(10):
			out[i] = 0.0
		out[P_GOOD_SCALE] = 1.0

		if t >= 0.18 and t < 0.62:
			var u: float = _ease_out_cubic((t - 0.18) / 0.44)
			out[P_BAD_GROW] = lerpf(0.25, 1.0, u)
			out[P_BAD_ALPHA] = clampf(u * 1.6, 0.0, 1.0)
			out[P_BAD_ORANGE] = clampf((u - 0.45) / 0.55, 0.0, 1.0) * 0.72
		elif t >= 0.62 and t < 1.32:
			var u: float = (t - 0.62) / 0.70
			var damp: float = 1.0 - u
			out[P_BAD_GROW] = 1.0
			out[P_BAD_ALPHA] = 1.0
			out[P_BAD_ORANGE] = 1.0
			out[P_BAD_SHAKE] = 0.0 if _reduce_motion else (sin(u * TAU * 3.0) * damp * 0.075)
			out[P_HEAD_SHAKE] = u
		elif t >= 1.32 and t < 1.58:
			var u: float = (t - 1.32) / 0.26
			var e: float = u * u
			out[P_BAD_GROW] = lerpf(1.0, 0.25, e)
			out[P_BAD_ALPHA] = 1.0 - e
			out[P_BAD_ORANGE] = 1.0
		elif t >= 1.74 and t < 2.14:
			var u: float = _ease_out_cubic((t - 1.74) / 0.40)
			out[P_GOOD_GROW] = lerpf(0.25, 1.0, u)
			out[P_GOOD_ALPHA] = clampf(u * 1.5, 0.0, 1.0)
		elif t >= 2.14 and t < 3.05:
			var u: float = (t - 2.14) / 0.91
			out[P_GOOD_GROW] = 1.0
			out[P_GOOD_ALPHA] = 1.0
			if not _reduce_motion and u < 0.22:
				out[P_GOOD_SCALE] = 1.0 + sin((u / 0.22) * PI) * 0.045
			out[P_SLEEPING] = 1.0
			out[P_Z_PROG] = 0.55 if _reduce_motion else u
		elif t >= 3.05:
			var u: float = clampf((t - 3.05) / 0.15, 0.0, 1.0)
			out[P_GOOD_GROW] = 1.0
			out[P_GOOD_ALPHA] = 1.0 - u
			out[P_SLEEPING] = 1.0 if u < 0.5 else 0.0
			out[P_Z_PROG] = 1.0
		return out

	func _head_shake_offset(shake_u: float, s: float) -> Vector2:
		if _reduce_motion or shake_u <= 0.0 or shake_u >= 1.0:
			return Vector2.ZERO
		var damp: float = 1.0 - shake_u
		return Vector2(sin(shake_u * TAU * 3.0) * damp * s * 0.095, 0.0)

	func _head_shake_rot(shake_u: float) -> float:
		if _reduce_motion or shake_u <= 0.0 or shake_u >= 1.0:
			return 0.0
		var damp: float = 1.0 - shake_u
		return sin(shake_u * TAU * 3.0) * damp * 0.16

	## 1) Mystery cat: back turned + "?" bubble -> remaining free cells covered -> turns around and "4" appears.
	func _draw_mystery_demo() -> void:
		var t: float = _demo_time()
		var board_r: Rect2 = _fit_board(3, 2)
		var orig: Vector2 = board_r.position
		var cell_sz: float = board_r.size.x / 3.0
		_draw_mini_board(board_r, 3, 2)

		# Pre-placed blanket on the left (1x2) so the remaining 2x2 area belongs to the mystery cat.
		var left_r: Rect2 = _cell_rect(orig, cell_sz, 0.0, 0.0, 1.0, 2.0)
		_draw_mini_blanket(left_r, _bcol(3), 0.90, _bcol(3).darkened(0.24), 2.0, 0.88, 1.0, 0.0, true)
		var helper_cell: Rect2 = _cell_rect(orig, cell_sz, 0.0, 1.0)
		var helper_s: float = cell_sz
		_draw_cat_head_at(
			helper_cell.get_center() + Vector2(0.0, helper_s * 0.08),
			helper_s * 0.23,
			helper_s * 0.18,
			clampf(helper_s * 0.028, 1.4, 2.2),
			_fur_color(1),
			true,
			"calm"
		)
		_draw_mini_badge(helper_cell, "text", _badge_cream(), "2")

		var blanket_alpha: float = 0.0
		var blanket_grow: float = 0.0
		var pop_scale: float = 1.0
		var turn_u: float = 0.0
		var revealed: bool = false
		var z_prog: float = 0.0

		if t >= 0.62 and t < 1.28:
			var u: float = _ease_out_cubic((t - 0.62) / 0.66)
			blanket_grow = lerpf(0.30, 1.0, u)
			blanket_alpha = clampf(u * 1.5, 0.0, 1.0)
		elif t >= 1.28 and t < 1.72:
			var u: float = (t - 1.28) / 0.44
			blanket_grow = 1.0
			blanket_alpha = 1.0
			if not _reduce_motion and u < 0.45:
				pop_scale = 1.0 + sin((u / 0.45) * PI) * 0.045
			turn_u = u
			revealed = u >= 0.5
		elif t >= 1.72 and t < 3.04:
			var u: float = (t - 1.72) / 1.32
			blanket_grow = 1.0
			blanket_alpha = 1.0
			turn_u = 1.0
			revealed = true
			z_prog = 0.55 if _reduce_motion else u
		elif t >= 3.04:
			var u: float = clampf((t - 3.04) / 0.16, 0.0, 1.0)
			blanket_grow = 1.0
			blanket_alpha = 1.0 - u
			turn_u = 1.0
			revealed = u < 0.5
			z_prog = 1.0

		if blanket_alpha > 0.01 and blanket_grow > 0.05:
			var bw: float = lerpf(1.0, 2.0, blanket_grow)
			var bh: float = lerpf(1.0, 2.0, blanket_grow)
			var good_r: Rect2 = _cell_rect(orig, cell_sz, 1.0, 0.0, bw, bh)
			_draw_good_blanket(good_r, _bcol(1), blanket_alpha, revealed, pop_scale)

		var cat_cell: Rect2 = _cell_rect(orig, cell_sz, 1.0, 0.0)
		var cat_center: Vector2 = cat_cell.get_center()
		var flip_sx: float = 1.0
		if not _reduce_motion and turn_u > 0.0 and turn_u < 1.0:
			flip_sx = maxf(absf(cos(turn_u * PI)), 0.12)

		var use_flip: bool = not is_equal_approx(flip_sx, 1.0)
		if use_flip:
			draw_set_transform(cat_center, 0.0, Vector2(flip_sx, 1.0))
			var local_cell: Rect2 = Rect2(-Vector2(cell_sz, cell_sz) * 0.5, Vector2(cell_sz, cell_sz))
			if revealed:
				_draw_cat_head_at(
					Vector2(0.0, cell_sz * 0.06),
					cell_sz * 0.27,
					cell_sz * 0.21,
					clampf(cell_sz * 0.03, 1.5, 2.4),
					_fur_color(0),
					true,
					"calm"
				)
			else:
				_draw_mystery_back_cat(local_cell, t)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		else:
			if revealed:
				_draw_cat_head_at(
					cat_center + Vector2(0.0, cell_sz * 0.06),
					cell_sz * 0.27,
					cell_sz * 0.21,
					clampf(cell_sz * 0.03, 1.5, 2.4),
					_fur_color(0),
					true,
					"calm"
				)
			else:
				_draw_mystery_back_cat(cat_cell, t)

		var badge_tint: Color = _badge_cream().lerp(_bcol(2), 0.42)
		if revealed:
			_draw_mini_badge(cat_cell, "text", badge_tint, "4")
			if z_prog > 0.01:
				_draw_sleep_zz(cat_cell, z_prog)
		else:
			_draw_mystery_bubble(cat_cell, t)

	## 2) Box cat: wrong 4x1 strip -> orange + head shake; right 2x2 square -> cat in cardboard box sleeps.
	func _draw_box_demo() -> void:
		var t: float = _demo_time()
		var board_r: Rect2 = _fit_board(4, 3)
		var orig: Vector2 = board_r.position
		var cell_sz: float = board_r.size.x / 4.0
		_draw_mini_board(board_r, 4, 3)

		var p: PackedFloat32Array = _eval_try_phases(t)
		var sleeping: bool = p[P_SLEEPING] > 0.5

		if p[P_GOOD_ALPHA] > 0.01 and p[P_GOOD_GROW] > 0.05:
			var g: float = p[P_GOOD_GROW]
			var y0: float = lerpf(1.0, 0.0, g)
			var good_r: Rect2 = _cell_rect(orig, cell_sz, 1.0, y0, lerpf(1.0, 2.0, g), lerpf(1.0, 2.0, g))
			_draw_good_blanket(good_r, _bcol(1), p[P_GOOD_ALPHA], sleeping, p[P_GOOD_SCALE])

		if p[P_BAD_ALPHA] > 0.01 and p[P_BAD_GROW] > 0.05:
			var g: float = p[P_BAD_GROW]
			var x0: float = lerpf(1.0, 0.0, g)
			var bad_r: Rect2 = _cell_rect(orig, cell_sz, x0, 1.0, lerpf(1.0, 4.0, g), 1.0)
			_draw_wrong_blanket(bad_r, p[P_BAD_ALPHA], p[P_BAD_ORANGE], p[P_BAD_SHAKE] * cell_sz)

		var cat_cell: Rect2 = _cell_rect(orig, cell_sz, 1.0, 1.0)
		_draw_box_cat(cat_cell, sleeping, p[P_HEAD_SHAKE])
		_draw_mini_badge(cat_cell, "square", _ink)
		if sleeping:
			_draw_sleep_zz(cat_cell, p[P_Z_PROG])

	## 3) Long cat: wrong 2x2 square -> orange + head shake; right 4x1 strip -> long sausage cat sleeps.
	func _draw_long_demo() -> void:
		var t: float = _demo_time()
		var board_r: Rect2 = _fit_board(5, 3)
		var orig: Vector2 = board_r.position
		var cell_sz: float = board_r.size.x / 5.0
		_draw_mini_board(board_r, 5, 3)

		var p: PackedFloat32Array = _eval_try_phases(t)
		var sleeping: bool = p[P_SLEEPING] > 0.5

		if p[P_GOOD_ALPHA] > 0.01 and p[P_GOOD_GROW] > 0.05:
			var g: float = p[P_GOOD_GROW]
			var x0: float = lerpf(2.0, 0.0, g)
			var good_r: Rect2 = _cell_rect(orig, cell_sz, x0, 1.0, lerpf(1.0, 4.0, g), 1.0)
			_draw_good_blanket(good_r, _bcol(1), p[P_GOOD_ALPHA], sleeping, p[P_GOOD_SCALE])

		if p[P_BAD_ALPHA] > 0.01 and p[P_BAD_GROW] > 0.05:
			var g: float = p[P_BAD_GROW]
			var x0: float = lerpf(2.0, 1.0, g)
			var y0: float = lerpf(1.0, 0.0, g)
			var bad_r: Rect2 = _cell_rect(orig, cell_sz, x0, y0, lerpf(1.0, 2.0, g), lerpf(1.0, 2.0, g))
			_draw_wrong_blanket(bad_r, p[P_BAD_ALPHA], p[P_BAD_ORANGE], p[P_BAD_SHAKE] * cell_sz)

		var cat_cell: Rect2 = _cell_rect(orig, cell_sz, 2.0, 1.0)
		_draw_long_cat(cat_cell, sleeping, p[P_HEAD_SHAKE])
		_draw_mini_badge(cat_cell, "arrow", _ink)
		if sleeping:
			_draw_sleep_zz(cat_cell, p[P_Z_PROG])

	## 4) Twin cats: same ribbon colour; left 2x1 stays tucked; right tries 1x2 -> orange + head shake, then 2x1 -> both sleep.
	func _draw_twin_demo() -> void:
		var t: float = _demo_time()
		var board_r: Rect2 = _fit_board(4, 3)
		var orig: Vector2 = board_r.position
		var cell_sz: float = board_r.size.x / 4.0
		_draw_mini_board(board_r, 4, 3)

		var p: PackedFloat32Array = _eval_try_phases(t)
		var sleeping: bool = p[P_SLEEPING] > 0.5
		var rib_col: Color = _ribbon_color()

		# First twin's 2x1 horizontal blanket is already placed.
		var twin_a_blanket: Rect2 = _cell_rect(orig, cell_sz, 0.0, 0.0, 2.0, 1.0)
		_draw_good_blanket(twin_a_blanket, _bcol(3), 1.0, sleeping, 1.0)

		if p[P_GOOD_ALPHA] > 0.01 and p[P_GOOD_GROW] > 0.05:
			var g: float = p[P_GOOD_GROW]
			var good_r: Rect2 = _cell_rect(orig, cell_sz, 2.0, 1.0, lerpf(1.0, 2.0, g), 1.0)
			_draw_good_blanket(good_r, _bcol(1), p[P_GOOD_ALPHA], sleeping, p[P_GOOD_SCALE])

		if p[P_BAD_ALPHA] > 0.01 and p[P_BAD_GROW] > 0.05:
			var g: float = p[P_BAD_GROW]
			var bad_r: Rect2 = _cell_rect(orig, cell_sz, 2.0, 1.0, 1.0, lerpf(1.0, 2.0, g))
			_draw_wrong_blanket(bad_r, p[P_BAD_ALPHA], p[P_BAD_ORANGE], p[P_BAD_SHAKE] * cell_sz)

		var cat_a_cell: Rect2 = _cell_rect(orig, cell_sz, 0.0, 0.0)
		var cat_b_cell: Rect2 = _cell_rect(orig, cell_sz, 2.0, 1.0)
		_draw_twin_cat(cat_a_cell, rib_col, _fur_color(0), sleeping, 0.0)
		_draw_twin_cat(cat_b_cell, rib_col, _fur_color(1), sleeping, p[P_HEAD_SHAKE])
		if sleeping:
			_draw_sleep_zz(cat_a_cell, p[P_Z_PROG])
			_draw_sleep_zz(cat_b_cell, p[P_Z_PROG])

	## 5) Kitten & mother: same paw colour; gap try -> orange + head shake; touching mother's blanket -> both sleep.
	func _draw_kitten_demo() -> void:
		var t: float = _demo_time()
		var board_r: Rect2 = _fit_board(4, 3)
		var orig: Vector2 = board_r.position
		var cell_sz: float = board_r.size.x / 4.0
		_draw_mini_board(board_r, 4, 3)

		var p: PackedFloat32Array = _eval_try_phases(t)
		var sleeping: bool = p[P_SLEEPING] > 0.5
		var paw_col: Color = _paw_color()

		# Mother's 1x2 blanket on the left.
		var mother_blanket: Rect2 = _cell_rect(orig, cell_sz, 0.0, 0.0, 1.0, 2.0)
		_draw_good_blanket(mother_blanket, _bcol(3), 1.0, sleeping, 1.0)

		if p[P_GOOD_ALPHA] > 0.01 and p[P_GOOD_GROW] > 0.05:
			var g: float = p[P_GOOD_GROW]
			var x0: float = lerpf(2.0, 1.0, g)
			var good_r: Rect2 = _cell_rect(orig, cell_sz, x0, 1.0, lerpf(1.0, 2.0, g), 1.0)
			_draw_good_blanket(good_r, _bcol(1), p[P_GOOD_ALPHA], sleeping, p[P_GOOD_SCALE])

		if p[P_BAD_ALPHA] > 0.01 and p[P_BAD_GROW] > 0.05:
			var g: float = p[P_BAD_GROW]
			var bad_r: Rect2 = _cell_rect(orig, cell_sz, 2.0, 1.0, lerpf(1.0, 2.0, g), 1.0)
			_draw_wrong_blanket(bad_r, p[P_BAD_ALPHA], p[P_BAD_ORANGE], p[P_BAD_SHAKE] * cell_sz)

		# Cozy shared-edge glow + tiny heart when the kitten's blanket touches its mother's.
		if sleeping:
			var seam_top: Vector2 = orig + Vector2(cell_sz, cell_sz * 1.12)
			var seam_bot: Vector2 = orig + Vector2(cell_sz, cell_sz * 1.88)
			draw_line(seam_top, seam_bot, Color(_lamp.r, _lamp.g, _lamp.b, 0.85), 5.0, true)
			_draw_edge_marker(orig + Vector2(cell_sz, cell_sz * 1.5), cell_sz, _cheek.darkened(0.08), true)

		var mother_cell: Rect2 = _cell_rect(orig, cell_sz, 0.0, 1.0)
		var kitten_cell: Rect2 = _cell_rect(orig, cell_sz, 2.0, 1.0)
		_draw_mother_cat(mother_cell, sleeping)
		_draw_mini_badge(mother_cell, "paw", paw_col)
		_draw_kitten_cat(kitten_cell, sleeping, p[P_HEAD_SHAKE])
		_draw_mini_badge(kitten_cell, "paw", paw_col)
		if sleeping:
			_draw_sleep_zz(mother_cell, p[P_Z_PROG])
			_draw_sleep_zz(kitten_cell, p[P_Z_PROG])

	## 6) Grumpy cat: lightning badge; touching 3 blankets -> orange + head shake; touching only 2 -> sleeps.
	func _draw_grumpy_demo() -> void:
		var t: float = _demo_time()
		var board_r: Rect2 = _fit_board(4, 3)
		var orig: Vector2 = board_r.position
		var cell_sz: float = board_r.size.x / 4.0
		_draw_mini_board(board_r, 4, 3)
		_draw_neighbour_blankets(orig, cell_sz)

		var p: PackedFloat32Array = _eval_try_phases(t)
		var sleeping: bool = p[P_SLEEPING] > 0.5

		if p[P_GOOD_ALPHA] > 0.01 and p[P_GOOD_GROW] > 0.05:
			var g: float = p[P_GOOD_GROW]
			var y0: float = lerpf(1.0, 0.0, g)
			var good_r: Rect2 = _cell_rect(orig, cell_sz, 2.0, y0, 1.0, lerpf(1.0, 2.0, g))
			_draw_good_blanket(good_r, _bcol(1), p[P_GOOD_ALPHA], sleeping, p[P_GOOD_SCALE])

		if p[P_BAD_ALPHA] > 0.01 and p[P_BAD_GROW] > 0.05:
			var g: float = p[P_BAD_GROW]
			var x0: float = lerpf(2.0, 1.0, g)
			var bad_r: Rect2 = _cell_rect(orig, cell_sz, x0, 1.0, lerpf(1.0, 2.0, g), 1.0)
			_draw_wrong_blanket(bad_r, p[P_BAD_ALPHA], p[P_BAD_ORANGE], p[P_BAD_SHAKE] * cell_sz)

		if p[P_BAD_ORANGE] > 0.75 and p[P_BAD_ALPHA] > 0.4:
			var oc: Color = _orange_accent()
			_draw_edge_marker(orig + Vector2(cell_sz * 1.5, cell_sz * 1.0), cell_sz, oc)
			_draw_edge_marker(orig + Vector2(cell_sz * 1.0, cell_sz * 1.5), cell_sz, oc)
			_draw_edge_marker(orig + Vector2(cell_sz * 2.0, cell_sz * 2.0), cell_sz, oc)
		elif sleeping:
			_draw_edge_marker(orig + Vector2(cell_sz * 2.0, cell_sz * 0.5), cell_sz, _positive)
			_draw_edge_marker(orig + Vector2(cell_sz * 2.5, cell_sz * 2.0), cell_sz, _positive)

		var cat_cell: Rect2 = _cell_rect(orig, cell_sz, 2.0, 1.0)
		_draw_grumpy_cat(cat_cell, sleeping, p[P_HEAD_SHAKE])
		_draw_mini_badge(cat_cell, "lightning", _orange_accent())
		if sleeping:
			_draw_sleep_zz(cat_cell, p[P_Z_PROG])

	## 7) Social cat: heart badge; touching only 2 blankets -> orange + head shake; touching 3 -> sleeps.
	func _draw_social_demo() -> void:
		var t: float = _demo_time()
		var board_r: Rect2 = _fit_board(4, 3)
		var orig: Vector2 = board_r.position
		var cell_sz: float = board_r.size.x / 4.0
		_draw_mini_board(board_r, 4, 3)
		_draw_neighbour_blankets(orig, cell_sz)

		var p: PackedFloat32Array = _eval_try_phases(t)
		var sleeping: bool = p[P_SLEEPING] > 0.5

		if p[P_GOOD_ALPHA] > 0.01 and p[P_GOOD_GROW] > 0.05:
			var g: float = p[P_GOOD_GROW]
			var x0: float = lerpf(2.0, 1.0, g)
			var good_r: Rect2 = _cell_rect(orig, cell_sz, x0, 1.0, lerpf(1.0, 2.0, g), 1.0)
			_draw_good_blanket(good_r, _bcol(1), p[P_GOOD_ALPHA], sleeping, p[P_GOOD_SCALE])

		if p[P_BAD_ALPHA] > 0.01 and p[P_BAD_GROW] > 0.05:
			var g: float = p[P_BAD_GROW]
			var y0: float = lerpf(1.0, 0.0, g)
			var bad_r: Rect2 = _cell_rect(orig, cell_sz, 2.0, y0, 1.0, lerpf(1.0, 2.0, g))
			_draw_wrong_blanket(bad_r, p[P_BAD_ALPHA], p[P_BAD_ORANGE], p[P_BAD_SHAKE] * cell_sz)

		if p[P_BAD_ORANGE] > 0.75 and p[P_BAD_ALPHA] > 0.4:
			var oc: Color = _orange_accent()
			_draw_edge_marker(orig + Vector2(cell_sz * 2.0, cell_sz * 0.5), cell_sz, oc)
			_draw_edge_marker(orig + Vector2(cell_sz * 2.5, cell_sz * 2.0), cell_sz, oc)
		elif sleeping:
			var hc: Color = _cheek.darkened(0.08)
			_draw_edge_marker(orig + Vector2(cell_sz * 1.5, cell_sz * 1.0), cell_sz, hc, true)
			_draw_edge_marker(orig + Vector2(cell_sz * 1.0, cell_sz * 1.5), cell_sz, hc, true)
			_draw_edge_marker(orig + Vector2(cell_sz * 2.0, cell_sz * 2.0), cell_sz, hc, true)

		var cat_cell: Rect2 = _cell_rect(orig, cell_sz, 2.0, 1.0)
		_draw_social_cat(cat_cell, sleeping, p[P_HEAD_SHAKE])
		_draw_mini_badge(cat_cell, "heart", _ribbon_color())
		if sleeping:
			_draw_sleep_zz(cat_cell, p[P_Z_PROG])

	## 8) Window cat: looking at a little sun at the board edge; interior blanket -> orange; edge blanket -> sleeps.
	func _draw_window_demo() -> void:
		var t: float = _demo_time()
		var sun_pad: float = clampf(size.x * 0.14, 40.0, 76.0)
		var board_r: Rect2 = _fit_board(4, 3, 24.0, sun_pad, 34.0, 20.0)
		var orig: Vector2 = board_r.position
		var cell_sz: float = board_r.size.x / 4.0
		_draw_mini_board(board_r, 4, 3)

		var p: PackedFloat32Array = _eval_try_phases(t)
		var sleeping: bool = p[P_SLEEPING] > 0.5

		# Little warm sun just outside the right outer edge of the board.
		var sun_center: Vector2 = Vector2(
			board_r.end.x + sun_pad * 0.48,
			orig.y + cell_sz * 1.5
		)
		var sun_r: float = clampf(minf(cell_sz * 0.21, sun_pad * 0.24), 9.0, 17.0)
		var sun_rot: float = 0.0 if _reduce_motion else (t * TAU / LOOP_SEC * 0.25)
		_draw_mini_sun(sun_center, sun_r, sun_rot, sleeping)

		if p[P_GOOD_ALPHA] > 0.01 and p[P_GOOD_GROW] > 0.05:
			var g: float = p[P_GOOD_GROW]
			var good_r: Rect2 = _cell_rect(orig, cell_sz, 2.0, 1.0, lerpf(1.0, 2.0, g), 1.0)
			_draw_good_blanket(good_r, _bcol(1), p[P_GOOD_ALPHA], sleeping, p[P_GOOD_SCALE])

		if p[P_BAD_ALPHA] > 0.01 and p[P_BAD_GROW] > 0.05:
			var g: float = p[P_BAD_GROW]
			var x0: float = lerpf(2.0, 1.0, g)
			var bad_r: Rect2 = _cell_rect(orig, cell_sz, x0, 1.0, lerpf(1.0, 2.0, g), 1.0)
			_draw_wrong_blanket(bad_r, p[P_BAD_ALPHA], p[P_BAD_ORANGE], p[P_BAD_SHAKE] * cell_sz)

		# Warm sunlit outer edge highlight when the blanket reaches the board's edge.
		if sleeping:
			var edge_a: Vector2 = Vector2(board_r.end.x, orig.y + cell_sz * 1.08)
			var edge_b: Vector2 = Vector2(board_r.end.x, orig.y + cell_sz * 1.92)
			draw_line(edge_a, edge_b, Color(_lamp.r, _lamp.g, _lamp.b, 0.90), 5.0, true)

		var cat_cell: Rect2 = _cell_rect(orig, cell_sz, 2.0, 1.0)
		_draw_window_cat(cat_cell, sleeping, p[P_HEAD_SHAKE])
		_draw_mini_badge(cat_cell, "sun", _orange_accent())
		if sleeping:
			_draw_sleep_zz(cat_cell, p[P_Z_PROG])

	## 9) Sleepy cat: already snoring in a glowing fixed blanket; overlapping try bounces back orange, neighbour fits beside it.
	func _draw_sleepy_demo() -> void:
		var t: float = _demo_time()
		var board_r: Rect2 = _fit_board(3, 2)
		var orig: Vector2 = board_r.position
		var cell_sz: float = board_r.size.x / 3.0
		_draw_mini_board(board_r, 3, 2)

		var p: PackedFloat32Array = _eval_try_phases(t)
		var other_sleeping: bool = p[P_SLEEPING] > 0.5
		var glow_pulse: float = 0.65 if _reduce_motion else (0.5 + 0.5 * sin(t * TAU / LOOP_SEC * 2.0))
		if p[P_BAD_ORANGE] > 0.5:
			glow_pulse = 1.0

		# Neighbour cat's good blanket beside the fixed sleepy blanket.
		if p[P_GOOD_ALPHA] > 0.01 and p[P_GOOD_GROW] > 0.05:
			var g: float = p[P_GOOD_GROW]
			var good_r: Rect2 = _cell_rect(orig, cell_sz, 2.0, 0.0, 1.0, lerpf(1.0, 2.0, g))
			_draw_good_blanket(good_r, _bcol(1), p[P_GOOD_ALPHA], other_sleeping, p[P_GOOD_SCALE])

		# Pre-placed fixed glowing blanket (always there, never moves).
		var fixed_r: Rect2 = _cell_rect(orig, cell_sz, 0.0, 0.0, 2.0, 1.0)
		_draw_glowing_blanket(fixed_r, _bcol(2), glow_pulse)

		# Wrong try attempting to overlap the glowing fixed blanket.
		if p[P_BAD_ALPHA] > 0.01 and p[P_BAD_GROW] > 0.05:
			var g: float = p[P_BAD_GROW]
			var x0: float = lerpf(2.0, 1.0, g)
			var bad_r: Rect2 = _cell_rect(orig, cell_sz, x0, 0.0, lerpf(1.0, 2.0, g), 1.0)
			_draw_wrong_blanket(bad_r, p[P_BAD_ALPHA], p[P_BAD_ORANGE], p[P_BAD_SHAKE] * cell_sz)

		# Sleepy cat always snoring peacefully inside its glowing blanket.
		var sleepy_cell: Rect2 = _cell_rect(orig, cell_sz, 0.0, 0.0)
		var breath_sc: float = 1.0 if _reduce_motion else (1.0 + 0.035 * sin(t * TAU / LOOP_SEC * 2.0))
		_draw_sleepy_cat(sleepy_cell, breath_sc)
		_draw_mini_badge(sleepy_cell, "moon", _ink)
		var snore_prog: float = 0.55 if _reduce_motion else fmod(t / 1.6, 1.0)
		_draw_sleep_zz(sleepy_cell, snore_prog)

		# Neighbour normal cat on the right.
		var other_cell: Rect2 = _cell_rect(orig, cell_sz, 2.0, 0.0)
		var other_off: Vector2 = _head_shake_offset(p[P_HEAD_SHAKE], cell_sz)
		var other_rot: float = _head_shake_rot(p[P_HEAD_SHAKE])
		var other_expr: String = "shake" if (p[P_HEAD_SHAKE] > 0.0 and not other_sleeping) else "calm"
		_draw_cat_head_at(
			other_cell.get_center() + Vector2(0.0, cell_sz * 0.06) + other_off,
			cell_sz * 0.25,
			cell_sz * (0.20 if other_sleeping else 0.22),
			clampf(cell_sz * 0.03, 1.5, 2.4),
			_fur_color(1),
			other_sleeping,
			other_expr,
			0.0,
			other_rot
		)
		if other_sleeping:
			_draw_sleep_zz(other_cell, p[P_Z_PROG])

	## 10) Mirror cats: dotted vertical middle line; left blanket appears, right non-mirror turns orange, then mirrored right blanket makes both sleep.
	func _draw_mirror_demo() -> void:
		var t: float = _demo_time()
		var board_r: Rect2 = _fit_board(4, 3)
		var orig: Vector2 = board_r.position
		var cell_sz: float = board_r.size.x / 4.0
		_draw_mini_board(board_r, 4, 3)

		var left_alpha: float = 0.0
		var left_grow: float = 0.0
		var bad_alpha: float = 0.0
		var bad_grow: float = 0.0
		var bad_orange: float = 0.0
		var bad_shake: float = 0.0
		var head_shake: float = 0.0
		var right_alpha: float = 0.0
		var right_grow: float = 0.0
		var right_scale: float = 1.0
		var sleeping: bool = false
		var z_prog: float = 0.0

		if t < 0.36:
			var u: float = _ease_out_cubic(t / 0.36)
			left_grow = lerpf(0.25, 1.0, u)
			left_alpha = clampf(u * 1.6, 0.0, 1.0)
		elif t < 3.04:
			left_grow = 1.0
			left_alpha = 1.0
		else:
			var u: float = clampf((t - 3.04) / 0.16, 0.0, 1.0)
			left_grow = 1.0
			left_alpha = 1.0 - u

		if t >= 0.46 and t < 0.82:
			var u: float = _ease_out_cubic((t - 0.46) / 0.36)
			bad_grow = lerpf(0.25, 1.0, u)
			bad_alpha = clampf(u * 1.6, 0.0, 1.0)
			bad_orange = clampf((u - 0.45) / 0.55, 0.0, 1.0) * 0.72
		elif t >= 0.82 and t < 1.38:
			var u: float = (t - 0.82) / 0.56
			var damp: float = 1.0 - u
			bad_grow = 1.0
			bad_alpha = 1.0
			bad_orange = 1.0
			bad_shake = 0.0 if _reduce_motion else (sin(u * TAU * 3.0) * damp * 0.075)
			head_shake = u
		elif t >= 1.38 and t < 1.62:
			var u: float = (t - 1.38) / 0.24
			var e: float = u * u
			bad_grow = lerpf(1.0, 0.25, e)
			bad_alpha = 1.0 - e
			bad_orange = 1.0
		elif t >= 1.74 and t < 2.14:
			var u: float = _ease_out_cubic((t - 1.74) / 0.40)
			right_grow = lerpf(0.25, 1.0, u)
			right_alpha = clampf(u * 1.5, 0.0, 1.0)
		elif t >= 2.14 and t < 3.04:
			var u: float = (t - 2.14) / 0.90
			right_grow = 1.0
			right_alpha = 1.0
			if not _reduce_motion and u < 0.22:
				right_scale = 1.0 + sin((u / 0.22) * PI) * 0.045
			sleeping = true
			z_prog = 0.55 if _reduce_motion else u
		elif t >= 3.04:
			var u: float = clampf((t - 3.04) / 0.16, 0.0, 1.0)
			right_grow = 1.0
			right_alpha = 1.0 - u
			sleeping = u < 0.5
			z_prog = 1.0

		# Dotted vertical middle mirror axis down the exact centre of the 4x3 board.
		var axis_x: float = orig.x + cell_sz * 2.0
		var axis_pulse: float = 0.85 if _reduce_motion else (0.55 + 0.45 * sin(t * TAU / LOOP_SEC * 2.0))
		if sleeping:
			axis_pulse = 1.0
		_draw_mirror_axis(axis_x, board_r.position.y - 7.0, board_r.end.y + 7.0, axis_pulse)

		if left_alpha > 0.01 and left_grow > 0.05:
			var y0: float = lerpf(1.0, 0.0, left_grow)
			var left_r: Rect2 = _cell_rect(orig, cell_sz, 0.0, y0, 1.0, lerpf(1.0, 2.0, left_grow))
			_draw_good_blanket(left_r, _bcol(3), left_alpha, sleeping, 1.0)

		if right_alpha > 0.01 and right_grow > 0.05:
			var y0: float = lerpf(1.0, 0.0, right_grow)
			var right_r: Rect2 = _cell_rect(orig, cell_sz, 3.0, y0, 1.0, lerpf(1.0, 2.0, right_grow))
			_draw_good_blanket(right_r, _bcol(1), right_alpha, sleeping, right_scale)

		if bad_alpha > 0.01 and bad_grow > 0.05:
			var x0: float = lerpf(3.0, 2.0, bad_grow)
			var bad_r: Rect2 = _cell_rect(orig, cell_sz, x0, 1.0, lerpf(1.0, 2.0, bad_grow), 1.0)
			_draw_wrong_blanket(bad_r, bad_alpha, bad_orange, bad_shake * cell_sz)

		var left_cat_cell: Rect2 = _cell_rect(orig, cell_sz, 0.0, 1.0)
		var right_cat_cell: Rect2 = _cell_rect(orig, cell_sz, 3.0, 1.0)
		_draw_mirror_cat(left_cat_cell, 1.0, _fur_color(0), sleeping, 0.0)
		_draw_mirror_cat(right_cat_cell, -1.0, _fur_color(1), sleeping, head_shake)
		if sleeping:
			_draw_sleep_zz(left_cat_cell, z_prog)
			_draw_sleep_zz(right_cat_cell, z_prog)

	func _draw_neighbour_blankets(orig: Vector2, cell_sz: float) -> void:
		var b1: Rect2 = _cell_rect(orig, cell_sz, 0.0, 0.0, 2.0, 1.0)
		var b2: Rect2 = _cell_rect(orig, cell_sz, 0.0, 1.0, 1.0, 2.0)
		var b3: Rect2 = _cell_rect(orig, cell_sz, 1.0, 2.0, 2.0, 1.0)
		_draw_mini_blanket(b1, _bcol(3), 0.92, _bcol(3).darkened(0.24), 1.9, 0.88, 1.0, 0.0, true)
		_draw_mini_blanket(b2, _bcol(2), 0.92, _bcol(2).darkened(0.24), 1.9, 0.88, 1.0, 0.0, true)
		_draw_mini_blanket(b3, _bcol(5), 0.92, _bcol(5).darkened(0.24), 1.9, 0.88, 1.0, 0.0, true)

	func _draw_edge_marker(pos: Vector2, cell_sz: float, col: Color, is_heart: bool = false) -> void:
		var r: float = clampf(cell_sz * 0.095, 5.5, 9.0)
		draw_circle(pos, r * 1.28, Color(_bg.r, _bg.g, _bg.b, 0.92))
		if is_heart:
			_draw_heart_poly(pos + Vector2(0.0, r * 0.08), r * 0.96, col)
		else:
			draw_circle(pos, r * 0.84, col)
			draw_arc(pos, r * 0.84, 0.0, TAU, 14, _ink, 1.2, true)

	func _draw_mirror_axis(axis_x: float, top_y: float, bot_y: float, pulse: float) -> void:
		var mcol: Color = _mirror_color()
		var glow_col: Color = Color(mcol.r, mcol.g, mcol.b, lerpf(0.18, 0.34, pulse))
		var dot_col: Color = Color(mcol.r, mcol.g, mcol.b, lerpf(0.72, 0.98, pulse))
		draw_line(Vector2(axis_x, top_y), Vector2(axis_x, bot_y), glow_col, 7.0, true)
		var step: float = 12.0
		var dash_len: float = 5.5
		var y_cur: float = top_y
		while y_cur < bot_y:
			var y_end: float = minf(y_cur + dash_len, bot_y)
			draw_line(Vector2(axis_x, y_cur), Vector2(axis_x, y_end), dot_col, 2.8, true)
			y_cur += step
		var sp_r: float = lerpf(5.0, 7.5, pulse)
		_draw_sparkle(Vector2(axis_x, top_y), sp_r, dot_col)
		_draw_sparkle(Vector2(axis_x, (top_y + bot_y) * 0.5), sp_r * 0.92, dot_col)
		_draw_sparkle(Vector2(axis_x, bot_y), sp_r, dot_col)

	func _draw_mini_sun(center: Vector2, r: float, rot: float, bright: bool) -> void:
		var sun_col: Color = _lamp if _is_night else _lamp.lerp(_orange_accent(), 0.25)
		var ray_col: Color = _orange_accent().lerp(sun_col, 0.45)
		var halo_a: float = 0.28 if bright else 0.16
		draw_circle(center, r * (1.72 if bright else 1.48), Color(sun_col.r, sun_col.g, sun_col.b, halo_a))
		for i: int in range(8):
			var ang: float = rot + float(i) * (TAU / 8.0)
			var dir: Vector2 = Vector2(cos(ang), sin(ang))
			draw_line(center + dir * (r * 1.18), center + dir * (r * 1.62), ray_col, 2.2, true)
		draw_circle(center, r, sun_col)
		draw_arc(center, r, 0.0, TAU, 20, _ink, 1.6, true)

	func _draw_mystery_back_cat(cell_r: Rect2, t: float) -> void:
		var s: float = minf(cell_r.size.x, cell_r.size.y)
		var c: Vector2 = cell_r.get_center()
		var lw: float = clampf(s * 0.03, 1.5, 2.4)
		var fur_col: Color = _fur_color(0)

		# Sitting back body oval.
		var body_c: Vector2 = c + Vector2(0.0, s * 0.18)
		var body_pts: PackedVector2Array = _ellipse_points(body_c, s * 0.24, s * 0.21, 22)
		draw_colored_polygon(body_pts, fur_col)
		draw_polyline(_close_poly(body_pts), _ink, lw, true)

		# Back of head + ears (no face — turned away from viewer).
		var head_c: Vector2 = c + Vector2(0.0, -s * 0.06)
		var rx: float = s * 0.23
		var ry: float = s * 0.19
		var left_ear: PackedVector2Array = PackedVector2Array([
			head_c + Vector2(-rx * 0.84, -ry * 0.16),
			head_c + Vector2(-rx * 0.72, -ry * 1.24),
			head_c + Vector2(-rx * 0.14, -ry * 0.72),
		])
		var right_ear: PackedVector2Array = PackedVector2Array([
			head_c + Vector2(rx * 0.14, -ry * 0.72),
			head_c + Vector2(rx * 0.72, -ry * 1.24),
			head_c + Vector2(rx * 0.84, -ry * 0.16),
		])
		draw_colored_polygon(left_ear, fur_col)
		draw_colored_polygon(right_ear, fur_col)
		draw_polyline(_close_poly(left_ear), _ink, lw, true)
		draw_polyline(_close_poly(right_ear), _ink, lw, true)

		var head_pts: PackedVector2Array = _ellipse_points(head_c, rx, ry, 24)
		draw_colored_polygon(head_pts, fur_col)
		draw_polyline(_close_poly(head_pts), _ink, lw, true)

		# Soft nape stripes on the back of the head so it reads unmistakably as turned away.
		var stripe_col: Color = fur_col.darkened(0.20)
		draw_line(head_c + Vector2(-rx * 0.24, -ry * 0.56), head_c + Vector2(-rx * 0.16, -ry * 0.18), stripe_col, lw * 0.9, true)
		draw_line(head_c + Vector2(0.0, -ry * 0.62), head_c + Vector2(0.0, -ry * 0.16), stripe_col, lw * 0.9, true)
		draw_line(head_c + Vector2(rx * 0.24, -ry * 0.56), head_c + Vector2(rx * 0.16, -ry * 0.18), stripe_col, lw * 0.9, true)

		# Curled tail in front of the back body, gently swaying.
		var sway: float = 0.0 if _reduce_motion else (sin(t * TAU / LOOP_SEC * 2.0) * s * 0.04)
		var tail_pts: PackedVector2Array = PackedVector2Array([
			body_c + Vector2(0.0, s * 0.16),
			body_c + Vector2(s * 0.16, s * 0.15),
			body_c + Vector2(s * 0.22 + sway, s * 0.01),
			body_c + Vector2(s * 0.13 + sway, -s * 0.08),
		])
		draw_polyline(tail_pts, _ink, lw * 2.6, true)
		draw_polyline(tail_pts, fur_col, lw * 1.4, true)

	func _draw_mystery_bubble(cat_cell_r: Rect2, t: float) -> void:
		var font: Font = ThemeDB.fallback_font
		if font == null:
			return
		var s: float = minf(cat_cell_r.size.x, cat_cell_r.size.y)
		var bob: float = 0.0 if _reduce_motion else (sin(t * TAU / LOOP_SEC * 2.0) * s * 0.03)
		var bc: Vector2 = Vector2(cat_cell_r.end.x - s * 0.12, cat_cell_r.position.y + s * 0.14 + bob)
		var r: float = clampf(s * 0.17, 10.0, 17.0)
		var fill: Color = _badge_cream().lerp(_bcol(2), 0.36)
		var edge: Color = _bcol(2).darkened(0.38)
		draw_circle(bc + Vector2(-r * 0.85, r * 0.90), maxf(r * 0.20, 2.0), fill)
		draw_arc(bc + Vector2(-r * 0.85, r * 0.90), maxf(r * 0.20, 2.0), 0.0, TAU, 10, edge, 1.3, true)
		draw_circle(bc, r, fill)
		draw_arc(bc, r, 0.0, TAU, 18, edge, 2.0, true)
		var fsize: int = clampi(int(roundf(r * 1.32)), 12, 22)
		var ts: Vector2 = font.get_string_size("?", HORIZONTAL_ALIGNMENT_LEFT, -1.0, fsize)
		var asc: float = font.get_ascent(fsize)
		var desc: float = font.get_descent(fsize)
		var tpos: Vector2 = Vector2(bc.x - ts.x * 0.5, bc.y + (asc - desc) * 0.44)
		draw_string_outline(font, tpos, "?", HORIZONTAL_ALIGNMENT_LEFT, -1.0, fsize, 1, _ink)
		draw_string(font, tpos, "?", HORIZONTAL_ALIGNMENT_LEFT, -1.0, fsize, _ink)

	func _draw_box_cat(cell_r: Rect2, sleeping: bool, shake_u: float) -> void:
		var s: float = minf(cell_r.size.x, cell_r.size.y)
		var c: Vector2 = cell_r.get_center()
		var lw: float = clampf(s * 0.028, 1.4, 2.2)
		var box_col: Color = _cardboard_color()
		var flap_col: Color = box_col.lightened(0.10)
		var inside_col: Color = box_col.darkened(0.34)
		var tape_col: Color = box_col.lightened(0.24)

		var box_w: float = s * 0.62
		var box_h: float = s * 0.34
		var box_top: float = c.y + s * 0.06
		var box_r: Rect2 = Rect2(Vector2(c.x - box_w * 0.5, box_top), Vector2(box_w, box_h))

		# Dark box opening behind the cat's head.
		var open_pts: PackedVector2Array = PackedVector2Array([
			Vector2(box_r.position.x + s * 0.03, box_top),
			Vector2(box_r.end.x - s * 0.03, box_top),
			Vector2(box_r.end.x - s * 0.08, box_top - s * 0.08),
			Vector2(box_r.position.x + s * 0.08, box_top - s * 0.08),
		])
		draw_colored_polygon(open_pts, inside_col)
		draw_polyline(_close_poly(open_pts), _ink, lw * 0.85, true)

		# Cat head peeking out of (or curled down inside) the box.
		var head_y: float = box_top - s * (0.08 if sleeping else 0.14)
		var shake_off: Vector2 = _head_shake_offset(shake_u, s)
		var shake_rot: float = _head_shake_rot(shake_u)
		var expr: String = "shake" if (shake_u > 0.0 and not sleeping) else "calm"
		_draw_cat_head_at(
			Vector2(c.x, head_y) + shake_off,
			s * 0.23,
			s * (0.18 if sleeping else 0.20),
			lw,
			_fur_color(0),
			sleeping,
			expr,
			0.0,
			shake_rot
		)

		# Cardboard box front panel + packing tape stripe.
		var front_pts: PackedVector2Array = _rounded_rect_points(box_r, 3.0, 3.0, 5.0, 5.0)
		draw_colored_polygon(front_pts, box_col)
		var tape_w: float = box_w * 0.16
		draw_rect(Rect2(Vector2(c.x - tape_w * 0.5, box_top + 1.0), Vector2(tape_w, box_h * 0.52)), tape_col, true)
		draw_polyline(_close_poly(front_pts), _ink, lw, true)

		# Open angled cardboard side flaps.
		var left_flap: PackedVector2Array = PackedVector2Array([
			Vector2(box_r.position.x, box_top),
			Vector2(box_r.position.x - s * 0.10, box_top + s * 0.07),
			Vector2(box_r.position.x - s * 0.04, box_top + s * 0.17),
			Vector2(box_r.position.x + s * 0.04, box_top + s * 0.09),
		])
		var right_flap: PackedVector2Array = PackedVector2Array([
			Vector2(box_r.end.x, box_top),
			Vector2(box_r.end.x + s * 0.10, box_top + s * 0.07),
			Vector2(box_r.end.x + s * 0.04, box_top + s * 0.17),
			Vector2(box_r.end.x - s * 0.04, box_top + s * 0.09),
		])
		draw_colored_polygon(left_flap, flap_col)
		draw_colored_polygon(right_flap, flap_col)
		draw_polyline(_close_poly(left_flap), _ink, lw * 0.9, true)
		draw_polyline(_close_poly(right_flap), _ink, lw * 0.9, true)

		# Two cute front paws resting on the front rim of the box.
		var fur_col: Color = _fur_color(0)
		for side: float in [-1.0, 1.0]:
			var paw_c: Vector2 = Vector2(c.x + side * box_w * 0.25, box_top + s * 0.01)
			var paw_pts: PackedVector2Array = _ellipse_points(paw_c, s * 0.065, s * 0.042, 12)
			draw_colored_polygon(paw_pts, fur_col)
			draw_polyline(_close_poly(paw_pts), _ink, lw * 0.85, true)

	func _draw_long_cat(cell_r: Rect2, sleeping: bool, shake_u: float) -> void:
		var s: float = minf(cell_r.size.x, cell_r.size.y)
		var c: Vector2 = cell_r.get_center() + Vector2(0.0, s * 0.14)
		var lw: float = clampf(s * 0.028, 1.4, 2.2)
		var fur_col: Color = _fur_color(2)

		var stretch: float = 1.24 if sleeping else 1.0
		var body_w: float = s * 0.88 * stretch
		var body_h: float = s * (0.28 if sleeping else 0.31)
		var body_r: Rect2 = Rect2(Vector2(c.x - body_w * 0.5, c.y - body_h * 0.5), Vector2(body_w, body_h))

		# Stubby cute sausage legs underneath.
		if not sleeping:
			for lx_frac: float in [-0.34, -0.16, 0.18, 0.34]:
				var leg_r: Rect2 = Rect2(
					Vector2(c.x + lx_frac * body_w - s * 0.045, body_r.end.y - s * 0.04),
					Vector2(s * 0.09, s * 0.12)
				)
				var leg_pts: PackedVector2Array = _rounded_rect_points(leg_r, 3.0, 3.0, 4.0, 4.0)
				draw_colored_polygon(leg_pts, fur_col)
				draw_polyline(_close_poly(leg_pts), _ink, lw * 0.85, true)

		# Little curled tail on the right end of the sausage body.
		var tail_pts: PackedVector2Array = PackedVector2Array([
			Vector2(body_r.end.x - s * 0.03, c.y - s * 0.02),
			Vector2(body_r.end.x + s * 0.11, c.y - s * 0.10),
			Vector2(body_r.end.x + s * 0.14, c.y - s * 0.21),
		])
		draw_polyline(tail_pts, _ink, lw * 2.5, true)
		draw_polyline(tail_pts, fur_col, lw * 1.35, true)

		# Long sausage capsule body.
		var cap_rad: float = body_h * 0.48
		var body_pts: PackedVector2Array = _rounded_rect_points(body_r, cap_rad, cap_rad, cap_rad, cap_rad)
		draw_colored_polygon(body_pts, fur_col)
		draw_polyline(_close_poly(body_pts), _ink, lw, true)

		# Cute cat head on the left end of the sausage.
		var head_c: Vector2 = Vector2(body_r.position.x + s * 0.14, c.y - s * (0.04 if sleeping else 0.08))
		var shake_off: Vector2 = _head_shake_offset(shake_u, s)
		var shake_rot: float = _head_shake_rot(shake_u)
		var expr: String = "shake" if (shake_u > 0.0 and not sleeping) else "calm"
		_draw_cat_head_at(
			head_c + shake_off,
			s * 0.21,
			s * (0.17 if sleeping else 0.185),
			lw,
			fur_col,
			sleeping,
			expr,
			0.0,
			shake_rot
		)

	func _draw_twin_cat(cell_r: Rect2, ribbon_col: Color, fur_col: Color, sleeping: bool, shake_u: float) -> void:
		var s: float = minf(cell_r.size.x, cell_r.size.y)
		var c: Vector2 = cell_r.get_center() + Vector2(0.0, s * 0.02)
		var lw: float = clampf(s * 0.028, 1.4, 2.2)
		var shake_off: Vector2 = _head_shake_offset(shake_u, s)
		var shake_rot: float = _head_shake_rot(shake_u)
		var expr: String = "shake" if (shake_u > 0.0 and not sleeping) else "calm"

		_draw_cat_head_at(
			c + shake_off,
			s * 0.26,
			s * (0.20 if sleeping else 0.22),
			lw,
			fur_col,
			sleeping,
			expr,
			0.0,
			shake_rot
		)
		_draw_bow_ribbon(c + Vector2(0.0, s * 0.23) + shake_off * 0.5, s * 0.15, ribbon_col, lw * 0.85)

	func _draw_mother_cat(cell_r: Rect2, sleeping: bool) -> void:
		var s: float = minf(cell_r.size.x, cell_r.size.y)
		var c: Vector2 = cell_r.get_center() + Vector2(0.0, s * 0.07)
		var lw: float = clampf(s * 0.03, 1.5, 2.4)
		_draw_cat_head_at(
			c,
			s * 0.29,
			s * (0.22 if sleeping else 0.24),
			lw,
			_fur_color(0),
			sleeping,
			"calm",
			0.08 if not sleeping else 0.0
		)

	func _draw_kitten_cat(cell_r: Rect2, sleeping: bool, shake_u: float) -> void:
		var s: float = minf(cell_r.size.x, cell_r.size.y)
		var c: Vector2 = cell_r.get_center() + Vector2(0.0, s * 0.14)
		var lw: float = clampf(s * 0.026, 1.3, 2.0)
		var shake_off: Vector2 = _head_shake_offset(shake_u, s)
		var shake_rot: float = _head_shake_rot(shake_u)
		var expr: String = "shake" if (shake_u > 0.0 and not sleeping) else "calm"
		_draw_cat_head_at(
			c + shake_off,
			s * 0.20,
			s * (0.16 if sleeping else 0.18),
			lw,
			_fur_color(1),
			sleeping,
			expr,
			-0.08 if not sleeping else 0.0,
			shake_rot
		)

	func _draw_grumpy_cat(cell_r: Rect2, sleeping: bool, shake_u: float) -> void:
		var s: float = minf(cell_r.size.x, cell_r.size.y)
		var c: Vector2 = cell_r.get_center() + Vector2(0.0, s * 0.06)
		var lw: float = clampf(s * 0.029, 1.4, 2.3)
		var shake_off: Vector2 = _head_shake_offset(shake_u, s)
		var shake_rot: float = _head_shake_rot(shake_u)
		_draw_cat_head_at(
			c + shake_off,
			s * 0.26,
			s * (0.20 if sleeping else 0.22),
			lw,
			_fur_color(2),
			sleeping,
			"grumpy",
			0.0,
			shake_rot
		)

	func _draw_social_cat(cell_r: Rect2, sleeping: bool, shake_u: float) -> void:
		var s: float = minf(cell_r.size.x, cell_r.size.y)
		var c: Vector2 = cell_r.get_center() + Vector2(0.0, s * 0.06)
		var lw: float = clampf(s * 0.029, 1.4, 2.3)
		var fur_col: Color = _fur_color(0)
		var shake_off: Vector2 = _head_shake_offset(shake_u, s)
		var shake_rot: float = _head_shake_rot(shake_u)

		# Little cheerful welcoming paws on the sides when awake.
		if not sleeping:
			for side: float in [-1.0, 1.0]:
				var paw_c: Vector2 = c + Vector2(side * s * 0.30, s * 0.12) + shake_off * 0.4
				var paw_pts: PackedVector2Array = _ellipse_points(paw_c, s * 0.07, s * 0.055, 12)
				draw_colored_polygon(paw_pts, fur_col)
				draw_polyline(_close_poly(paw_pts), _ink, lw * 0.85, true)

		var expr: String = "shake" if (shake_u > 0.0 and not sleeping) else "social"
		_draw_cat_head_at(
			c + shake_off,
			s * 0.26,
			s * (0.20 if sleeping else 0.22),
			lw,
			fur_col,
			sleeping,
			expr,
			0.0,
			shake_rot
		)

	func _draw_window_cat(cell_r: Rect2, sleeping: bool, shake_u: float) -> void:
		var s: float = minf(cell_r.size.x, cell_r.size.y)
		var c: Vector2 = cell_r.get_center() + Vector2(0.0, s * 0.06)
		var lw: float = clampf(s * 0.029, 1.4, 2.3)
		var shake_off: Vector2 = _head_shake_offset(shake_u, s)
		var shake_rot: float = _head_shake_rot(shake_u)
		var expr: String = "shake" if (shake_u > 0.0 and not sleeping) else "calm"
		# Eyes look eagerly right toward the little sun at the board edge.
		_draw_cat_head_at(
			c + shake_off,
			s * 0.26,
			s * (0.20 if sleeping else 0.22),
			lw,
			_fur_color(0),
			sleeping,
			expr,
			0.12 if not sleeping else 0.0,
			shake_rot
		)

	func _draw_sleepy_cat(cell_r: Rect2, breath_sc: float) -> void:
		var s: float = minf(cell_r.size.x, cell_r.size.y)
		var c: Vector2 = cell_r.get_center() + Vector2(0.0, s * 0.08)
		var lw: float = clampf(s * 0.03, 1.5, 2.3)
		var fur_col: Color = _fur_color(0)
		var rx: float = s * 0.27 * breath_sc
		var ry: float = s * 0.20 * breath_sc
		_draw_cat_head_at(c, rx, ry, lw, fur_col, true, "snore")

	func _draw_mirror_cat(cell_r: Rect2, face_dir: float, fur_col: Color, sleeping: bool, shake_u: float) -> void:
		var s: float = minf(cell_r.size.x, cell_r.size.y)
		var c: Vector2 = cell_r.get_center() + Vector2(0.0, s * 0.06)
		var lw: float = clampf(s * 0.028, 1.4, 2.2)
		var shake_off: Vector2 = _head_shake_offset(shake_u, s)
		var shake_rot: float = _head_shake_rot(shake_u)
		var expr: String = "shake" if (shake_u > 0.0 and not sleeping) else "calm"
		_draw_cat_head_at(
			c + shake_off,
			s * 0.25,
			s * (0.20 if sleeping else 0.22),
			lw,
			fur_col,
			sleeping,
			expr,
			face_dir * 0.10 if not sleeping else 0.0,
			shake_rot
		)
		# Small sparkle on the side facing the vertical mirror axis.
		var sp_pos: Vector2 = c + Vector2(face_dir * s * 0.34, -s * 0.18)
		_draw_sparkle(sp_pos, clampf(s * 0.09, 4.5, 8.0), _mirror_color())

	func _draw_cat_head_at(
		c: Vector2,
		rx: float,
		ry: float,
		lw: float,
		fur_col: Color,
		sleeping: bool,
		expr: String = "calm",
		eye_dx_shift: float = 0.0,
		rot: float = 0.0
	) -> void:
		var use_rot: bool = not is_zero_approx(rot)
		var hc: Vector2 = Vector2.ZERO if use_rot else c
		if use_rot:
			draw_set_transform(c, rot, Vector2.ONE)

		var ear_drop: float = ry * (0.26 if (expr == "puzzled" or (expr == "grumpy" and not sleeping)) else 0.0)
		var left_ear: PackedVector2Array = PackedVector2Array([
			hc + Vector2(-rx * 0.85, -ry * 0.18),
			hc + Vector2(-rx * 0.74, -ry * 1.26 + ear_drop),
			hc + Vector2(-rx * 0.14, -ry * 0.74),
		])
		var right_ear: PackedVector2Array = PackedVector2Array([
			hc + Vector2(rx * 0.14, -ry * 0.74),
			hc + Vector2(rx * 0.74, -ry * 1.26 + ear_drop),
			hc + Vector2(rx * 0.85, -ry * 0.18),
		])
		draw_colored_polygon(left_ear, fur_col)
		draw_colored_polygon(right_ear, fur_col)
		draw_polyline(_close_poly(left_ear), _ink, lw, true)
		draw_polyline(_close_poly(right_ear), _ink, lw, true)

		var head_pts: PackedVector2Array = _ellipse_points(hc, rx, ry, 24)
		draw_colored_polygon(head_pts, fur_col)
		draw_polyline(_close_poly(head_pts), _ink, lw, true)

		var blush_a: float = 0.68 if expr == "social" else 0.50
		var blush: Color = Color(_cheek.r, _cheek.g, _cheek.b, blush_a)
		draw_circle(hc + Vector2(-rx * 0.54, ry * 0.20), rx * 0.16, blush)
		draw_circle(hc + Vector2(rx * 0.54, ry * 0.20), rx * 0.16, blush)

		if sleeping:
			var erx: float = rx * 0.23
			var ery: float = ry * 0.18
			for side: float in [-1.0, 1.0]:
				var ec: Vector2 = hc + Vector2(side * rx * 0.36, -ry * 0.04)
				var arc_pts: PackedVector2Array = PackedVector2Array()
				for i: int in range(8):
					var ang: float = lerpf(0.22, PI - 0.22, float(i) / 7.0)
					arc_pts.append(ec + Vector2(cos(ang) * erx, sin(ang) * ery))
				draw_polyline(arc_pts, _ink, lw * 0.9, true)
		else:
			var eye_r: float = rx * (0.14 if expr == "puzzled" else 0.125)
			var shift_px: float = rx * eye_dx_shift
			var l_eye: Vector2 = hc + Vector2(-rx * 0.34 + shift_px, -ry * 0.05)
			var r_eye: Vector2 = hc + Vector2(rx * 0.34 + shift_px, -ry * (0.09 if expr == "puzzled" else 0.05))
			draw_circle(l_eye, eye_r, _ink)
			draw_circle(r_eye, eye_r * (1.12 if expr == "puzzled" else 1.0), _ink)
			draw_circle(l_eye + Vector2(-eye_r * 0.26, -eye_r * 0.28), eye_r * 0.34, Color.WHITE)
			draw_circle(r_eye + Vector2(-eye_r * 0.26, -eye_r * 0.28), eye_r * 0.34, Color.WHITE)

			if expr == "grumpy":
				# Angry V-brows slanting toward the nose.
				draw_line(
					l_eye + Vector2(-rx * 0.18, -ry * 0.26),
					l_eye + Vector2(rx * 0.18, -ry * 0.10),
					_ink,
					lw * 1.15,
					true
				)
				draw_line(
					r_eye + Vector2(rx * 0.18, -ry * 0.26),
					r_eye + Vector2(-rx * 0.18, -ry * 0.10),
					_ink,
					lw * 1.15,
					true
				)

		draw_circle(hc + Vector2(0.0, ry * 0.18), maxf(rx * 0.10, 1.6), _cheek)
		if expr == "snore":
			draw_circle(hc + Vector2(0.0, ry * 0.36), maxf(rx * 0.13, 1.9), _ink)
		elif expr == "puzzled" and not sleeping:
			draw_circle(hc + Vector2(0.0, ry * 0.38), maxf(rx * 0.13, 2.0), _ink)
		elif expr == "grumpy" and not sleeping:
			var f_pts: PackedVector2Array = PackedVector2Array()
			for i: int in range(8):
				var ang: float = lerpf(PI + 0.35, TAU - 0.35, float(i) / 7.0)
				f_pts.append(hc + Vector2(cos(ang) * rx * 0.22, ry * 0.44 + sin(ang) * ry * 0.15))
			draw_polyline(f_pts, _ink, lw * 0.85, true)
		elif expr == "shake" and not sleeping:
			draw_line(hc + Vector2(-rx * 0.18, ry * 0.38), hc + Vector2(rx * 0.18, ry * 0.38), _ink, lw * 0.85, true)
		elif expr == "social":
			var sm_pts: PackedVector2Array = PackedVector2Array()
			for i: int in range(9):
				var ang: float = lerpf(0.18, PI - 0.18, float(i) / 8.0)
				sm_pts.append(hc + Vector2(cos(ang) * rx * 0.28, ry * 0.26 + sin(ang) * ry * 0.22))
			draw_polyline(sm_pts, _ink, lw * 0.90, true)
		else:
			var mr: float = rx * 0.12
			var my: float = hc.y + ry * 0.28
			for side: float in [-1.0, 1.0]:
				var mc: Vector2 = Vector2(hc.x + side * mr, my)
				var m_pts: PackedVector2Array = PackedVector2Array()
				for i: int in range(6):
					var ang: float = lerpf(0.2, PI - 0.2, float(i) / 5.0)
					m_pts.append(mc + Vector2(cos(ang) * mr, sin(ang) * mr * 0.7))
				draw_polyline(m_pts, _ink, lw * 0.72, true)

		if use_rot:
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	func _draw_bow_ribbon(center: Vector2, half_w: float, col: Color, lw: float) -> void:
		var h: float = half_w * 0.62
		var left_wing: PackedVector2Array = PackedVector2Array([
			center,
			center + Vector2(-half_w, -h),
			center + Vector2(-half_w, h),
		])
		var right_wing: PackedVector2Array = PackedVector2Array([
			center,
			center + Vector2(half_w, -h),
			center + Vector2(half_w, h),
		])
		draw_colored_polygon(left_wing, col)
		draw_colored_polygon(right_wing, col)
		draw_polyline(_close_poly(left_wing), _ink, lw, true)
		draw_polyline(_close_poly(right_wing), _ink, lw, true)
		draw_circle(center, maxf(half_w * 0.28, 2.5), col.lightened(0.12))
		draw_arc(center, maxf(half_w * 0.28, 2.5), 0.0, TAU, 12, _ink, lw, true)

	func _draw_mini_badge(cell_r: Rect2, kind: String, accent_col: Color, label_txt: String = "") -> void:
		var s: float = minf(cell_r.size.x, cell_r.size.y)
		var r: float = clampf(s * 0.135, 8.0, 12.5)
		var bc: Vector2 = cell_r.position + Vector2(r + 2.5, r + 2.5)
		var fill: Color = accent_col if kind == "text" else _badge_cream()
		draw_circle(bc + Vector2(0.0, 1.0), r, Color(_ink.r, _ink.g, _ink.b, 0.16))
		draw_circle(bc, r, fill)
		draw_arc(bc, r, 0.0, TAU, 18, _ink, 1.6, true)

		var ir: float = r * 0.56
		var ilw: float = 1.6
		match kind:
			"square":
				var sq: Rect2 = Rect2(bc - Vector2(ir * 0.78, ir * 0.78), Vector2(ir * 1.56, ir * 1.56))
				draw_rect(sq, accent_col, false, ilw, true)
			"arrow":
				var lx: float = bc.x - ir * 0.98
				var rx_p: float = bc.x + ir * 0.98
				var hd: float = ir * 0.48
				draw_line(Vector2(lx, bc.y), Vector2(rx_p, bc.y), accent_col, ilw, true)
				draw_polyline(PackedVector2Array([
					Vector2(lx + hd, bc.y - hd * 0.7),
					Vector2(lx, bc.y),
					Vector2(lx + hd, bc.y + hd * 0.7),
				]), accent_col, ilw, true)
				draw_polyline(PackedVector2Array([
					Vector2(rx_p - hd, bc.y - hd * 0.7),
					Vector2(rx_p, bc.y),
					Vector2(rx_p - hd, bc.y + hd * 0.7),
				]), accent_col, ilw, true)
			"paw":
				draw_circle(bc + Vector2(0.0, ir * 0.34), ir * 0.44, accent_col)
				draw_circle(bc + Vector2(-ir * 0.54, -ir * 0.24), ir * 0.24, accent_col)
				draw_circle(bc + Vector2(0.0, -ir * 0.52), ir * 0.24, accent_col)
				draw_circle(bc + Vector2(ir * 0.54, -ir * 0.24), ir * 0.24, accent_col)
			"lightning":
				var bolt: PackedVector2Array = PackedVector2Array([
					bc + Vector2(ir * 0.24, -ir * 0.96),
					bc + Vector2(-ir * 0.52, ir * 0.08),
					bc + Vector2(ir * 0.14, ir * 0.08),
					bc + Vector2(-ir * 0.24, ir * 0.96),
				])
				draw_polyline(bolt, accent_col, ilw * 1.15, true)
			"heart":
				_draw_heart_poly(bc + Vector2(0.0, ir * 0.08), ir * 1.05, accent_col)
			"sun":
				draw_circle(bc, ir * 0.42, accent_col)
				for i: int in range(8):
					var ang: float = float(i) * (TAU / 8.0)
					var dv: Vector2 = Vector2(cos(ang), sin(ang))
					draw_line(bc + dv * (ir * 0.68), bc + dv * (ir * 1.06), accent_col, 1.2, true)
			"moon":
				draw_circle(bc, ir * 0.84, accent_col)
				draw_circle(bc + Vector2(ir * 0.40, -ir * 0.14), ir * 0.70, fill)
			"text":
				var font: Font = ThemeDB.fallback_font
				if font != null and not label_txt.is_empty():
					var fsize: int = clampi(int(roundf(r * 1.32)), 11, 20)
					var ts: Vector2 = font.get_string_size(label_txt, HORIZONTAL_ALIGNMENT_LEFT, -1.0, fsize)
					var asc: float = font.get_ascent(fsize)
					var desc: float = font.get_descent(fsize)
					var tpos: Vector2 = Vector2(bc.x - ts.x * 0.5, bc.y + (asc - desc) * 0.44)
					draw_string_outline(font, tpos, label_txt, HORIZONTAL_ALIGNMENT_LEFT, -1.0, fsize, 1, _ink)
					draw_string(font, tpos, label_txt, HORIZONTAL_ALIGNMENT_LEFT, -1.0, fsize, _ink)

	func _draw_heart_poly(center: Vector2, r: float, col: Color) -> void:
		var pts: PackedVector2Array = PackedVector2Array()
		var steps: int = 16
		for i: int in range(steps):
			var ang: float = float(i) / float(steps) * TAU
			var hx: float = 16.0 * pow(sin(ang), 3.0)
			var hy: float = -(13.0 * cos(ang) - 5.0 * cos(2.0 * ang) - 2.0 * cos(3.0 * ang) - cos(4.0 * ang))
			pts.append(center + Vector2(hx, hy) * (r / 16.0))
		draw_colored_polygon(pts, col)

	func _draw_sparkle(center: Vector2, r: float, col: Color) -> void:
		var inner: float = r * 0.30
		var pts: PackedVector2Array = PackedVector2Array([
			center + Vector2(0.0, -r),
			center + Vector2(inner, -inner),
			center + Vector2(r, 0.0),
			center + Vector2(inner, inner),
			center + Vector2(0.0, r),
			center + Vector2(-inner, inner),
			center + Vector2(-r, 0.0),
			center + Vector2(-inner, -inner),
		])
		draw_colored_polygon(pts, col)

	func _draw_obstacle_demo() -> void:
		var t: float = STATIC_FINAL_TIME if _reduce_motion else fmod(_anim_time, LOOP_SEC)
		var pad_x: float = 26.0
		var pad_top: float = 34.0
		var pad_bot: float = 22.0
		var avail_w: float = maxf(size.x - pad_x * 2.0, 60.0)
		var avail_h: float = maxf(size.y - pad_top - pad_bot, 48.0)
		var cell_sz: float = minf(avail_w / 3.0, avail_h / 2.0)
		var board_w: float = cell_sz * 3.0
		var board_h: float = cell_sz * 2.0
		var origin: Vector2 = Vector2(
			(size.x - board_w) * 0.5,
			pad_top + (avail_h - board_h) * 0.5
		)
		var board_r: Rect2 = Rect2(origin, Vector2(board_w, board_h))
		var board_rad: float = minf(14.0, cell_sz * 0.18)

		# Board drop shadow.
		var sh_pts: PackedVector2Array = _rounded_rect_points(
			Rect2(board_r.position + Vector2(0.0, 4.0), board_r.size),
			board_rad, board_rad, board_rad, board_rad
		)
		draw_colored_polygon(sh_pts, Color(_ink.r, _ink.g, _ink.b, 0.18 if _is_night else 0.11))

		# 3x2 floor tiles using RoomTheme.floor_colors.
		var floor_cols: PackedColorArray = RoomTheme.floor_colors(_room_index, _is_night)
		var base_col: Color = floor_cols[0] if floor_cols.size() > 0 else _grid
		var alt_col: Color = floor_cols[1] if floor_cols.size() > 1 else _grid.darkened(0.06)
		var fstyle: StringName = RoomTheme.floor_style(_room_index)

		for row: int in range(2):
			for col: int in range(3):
				var tile_r: Rect2 = Rect2(
					origin + Vector2(float(col) * cell_sz, float(row) * cell_sz),
					Vector2(cell_sz, cell_sz)
				)
				var r_tl: float = board_rad if (col == 0 and row == 0) else 0.0
				var r_tr: float = board_rad if (col == 2 and row == 0) else 0.0
				var r_br: float = board_rad if (col == 2 and row == 1) else 0.0
				var r_bl: float = board_rad if (col == 0 and row == 1) else 0.0
				var tile_col: Color = base_col
				if fstyle == RoomTheme.FLOOR_CHECKER and ((col + row) % 2 == 1):
					tile_col = alt_col
				var tile_pts: PackedVector2Array = _rounded_rect_points(tile_r, r_tl, r_tr, r_br, r_bl)
				draw_colored_polygon(tile_pts, tile_col)
				if fstyle != RoomTheme.FLOOR_CHECKER:
					# Soft parquet plank seams in alternate colour.
					var seam_y1: float = tile_r.position.y + cell_sz * 0.33
					var seam_y2: float = tile_r.position.y + cell_sz * 0.67
					draw_line(
						Vector2(tile_r.position.x + 2.0, seam_y1),
						Vector2(tile_r.end.x - 2.0, seam_y1),
						alt_col,
						1.6,
						true
					)
					draw_line(
						Vector2(tile_r.position.x + 2.0, seam_y2),
						Vector2(tile_r.end.x - 2.0, seam_y2),
						alt_col,
						1.6,
						true
					)

		# Interior grid lines and outer border.
		var line_col: Color = Color(_text.r, _text.g, _text.b, 0.22 if _is_night else 0.18)
		for cx_i: int in range(1, 3):
			var lx: float = origin.x + float(cx_i) * cell_sz
			draw_line(Vector2(lx, origin.y), Vector2(lx, board_r.end.y), line_col, 1.5, true)
		var ly: float = origin.y + cell_sz
		draw_line(Vector2(origin.x, ly), Vector2(board_r.end.x, ly), line_col, 1.5, true)
		var border_col: Color = base_col.lightened(0.16) if _is_night else base_col.darkened(0.14)
		var outer_pts: PackedVector2Array = _rounded_rect_points(board_r, board_rad, board_rad, board_rad, board_rad)
		draw_polyline(_close_poly(outer_pts), border_col, 2.0, true)

		# Recessed tile pad under the middle-top obstacle cell (1, 0).
		var obs_cell_r: Rect2 = Rect2(origin + Vector2(cell_sz, 0.0), Vector2(cell_sz, cell_sz))
		var pad_r: Rect2 = obs_cell_r.grow(-4.0)
		var pad_rad: float = minf(9.0, cell_sz * 0.13)
		var pad_pts: PackedVector2Array = _rounded_rect_points(pad_r, pad_rad, pad_rad, pad_rad, pad_rad)
		draw_colored_polygon(pad_pts, Color(_ink.r, _ink.g, _ink.b, 0.16 if _is_night else 0.07))

		# Evaluate loop phase (3.2 s).
		var bad_alpha: float = 0.0
		var bad_cells_w: float = 0.0
		var bad_red: float = 0.0
		var bad_shake_x: float = 0.0
		var obs_hop: float = 0.0
		var obs_tilt: float = 0.0
		var q_alpha: float = 0.0

		var good_alpha: float = 0.0
		var good_cells_h: float = 0.0
		var good_scale: float = 1.0
		var cat_sleeping: bool = false
		var z_progress: float = 0.0

		if t >= 0.20 and t < 0.65:
			var u: float = _ease_out_cubic((t - 0.20) / 0.45)
			bad_cells_w = lerpf(0.85, 2.0, u)
			bad_alpha = clampf(u * 1.6, 0.0, 1.0)
			bad_red = clampf((u - 0.45) / 0.55, 0.0, 1.0) * 0.65
		elif t >= 0.65 and t < 1.25:
			var u: float = (t - 0.65) / 0.60
			bad_cells_w = 2.0
			bad_alpha = 1.0
			bad_red = 1.0
			var damp: float = 1.0 - u
			bad_shake_x = sin(u * TAU * 3.5) * damp * cell_sz * 0.08
			obs_hop = -sin(minf(u * 2.1, 1.0) * PI) * cell_sz * 0.065
			obs_tilt = sin(u * TAU * 2.5) * damp * 0.15
			q_alpha = clampf(u * 4.0, 0.0, 1.0)
		elif t >= 1.25 and t < 1.55:
			var u: float = (t - 1.25) / 0.30
			var e: float = u * u
			bad_cells_w = lerpf(2.0, 0.35, e)
			bad_alpha = 1.0 - e
			bad_red = 1.0
			q_alpha = 1.0 - u
		elif t >= 1.75 and t < 2.15:
			var u: float = _ease_out_cubic((t - 1.75) / 0.40)
			good_cells_h = lerpf(0.85, 2.0, u)
			good_alpha = clampf(u * 1.5, 0.0, 1.0)
		elif t >= 2.15 and t < 3.05:
			var u: float = (t - 2.15) / 0.90
			good_cells_h = 2.0
			good_alpha = 1.0
			if not _reduce_motion and u < 0.22:
				good_scale = 1.0 + sin((u / 0.22) * PI) * 0.045
			cat_sleeping = true
			z_progress = 0.55 if _reduce_motion else u
		elif t >= 3.05:
			var u: float = (t - 3.05) / 0.15
			good_cells_h = 2.0
			good_alpha = 1.0 - u
			cat_sleeping = u < 0.5
			z_progress = 1.0

		# 1) Good vertical blanket covering (0,0) and (0,1) — neither contains the obstacle.
		if good_alpha > 0.01 and good_cells_h > 0.05:
			var inset: float = 4.0
			var gr: Rect2 = Rect2(
				origin + Vector2(inset, inset),
				Vector2(cell_sz - inset * 2.0, cell_sz * good_cells_h - inset * 2.0)
			)
			if not is_equal_approx(good_scale, 1.0):
				var gc: Vector2 = gr.get_center()
				gr = Rect2(gc - gr.size * 0.5 * good_scale, gr.size * good_scale)
			var grad: float = minf(12.0, minf(gr.size.x, gr.size.y) * 0.24)
			var g_pts: PackedVector2Array = _rounded_rect_points(gr, grad, grad, grad, grad)
			var g_fill: Color = Color(_blanket_ok.r, _blanket_ok.g, _blanket_ok.b, 0.94 * good_alpha)
			draw_colored_polygon(g_pts, g_fill)
			var g_edge: Color = _positive if cat_sleeping else _blanket_ok.darkened(0.22)
			draw_polyline(_close_poly(g_pts), Color(g_edge.r, g_edge.g, g_edge.b, good_alpha), 2.4, true)
			# Soft inner quilt line.
			var inner_gr: Rect2 = gr.grow(-5.0)
			if inner_gr.size.x > 8.0 and inner_gr.size.y > 8.0:
				var in_rad: float = maxf(grad - 4.0, 2.0)
				var in_pts: PackedVector2Array = _rounded_rect_points(inner_gr, in_rad, in_rad, in_rad, in_rad)
				draw_polyline(_close_poly(in_pts), Color(1.0, 1.0, 1.0, 0.30 * good_alpha), 1.3, true)

		# 2) Obstacle in middle-top cell (1, 0): teapot for kitchen styles, plant for plant.
		var obs_style: StringName = RoomTheme.obstacle_style_at(_room_index, Vector2i(1, 0))
		var is_kitchen: bool = (obs_style == RoomTheme.OBSTACLE_TEAPOT or obs_style == RoomTheme.OBSTACLE_CUP)
		var obs_pivot: Vector2 = obs_cell_r.get_center() + Vector2(0.0, obs_hop)
		if not is_zero_approx(obs_tilt) or not is_zero_approx(obs_hop):
			draw_set_transform(obs_pivot, obs_tilt, Vector2.ONE)
			var local_obs_r: Rect2 = Rect2(-obs_cell_r.size * 0.5, obs_cell_r.size)
			if is_kitchen:
				_draw_mini_teapot(local_obs_r, t)
			else:
				_draw_mini_plant(local_obs_r)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		else:
			if is_kitchen:
				_draw_mini_teapot(obs_cell_r, t)
			else:
				_draw_mini_plant(obs_cell_r)

		# 3) Bad horizontal blanket trying to cover (0,0) + (1,0) including the obstacle.
		if bad_alpha > 0.01 and bad_cells_w > 0.05:
			var inset: float = 4.0
			var br: Rect2 = Rect2(
				origin + Vector2(inset + bad_shake_x, inset),
				Vector2(cell_sz * bad_cells_w - inset * 2.0, cell_sz - inset * 2.0)
			)
			if br.size.x > 6.0 and br.size.y > 6.0:
				var brad: float = minf(12.0, minf(br.size.x, br.size.y) * 0.24)
				var b_pts: PackedVector2Array = _rounded_rect_points(br, brad, brad, brad, brad)
				var base_fill: Color = _blanket_try.lerp(_warning, bad_red * 0.45)
				draw_colored_polygon(b_pts, Color(base_fill.r, base_fill.g, base_fill.b, 0.42 * bad_alpha))
				var edge_col: Color = _bg.lerp(_warning, bad_red)
				draw_polyline(_close_poly(b_pts), Color(edge_col.r, edge_col.g, edge_col.b, 0.95 * bad_alpha), 3.2, true)

		# 4) Small cat in top-left cell (0, 0) with puzzled "?" or sleeping "zZ".
		var cat_cell_r: Rect2 = Rect2(origin, Vector2(cell_sz, cell_sz))
		_draw_mini_cat(cat_cell_r, q_alpha > 0.05, cat_sleeping)
		if q_alpha > 0.02:
			_draw_question_bubble(cat_cell_r, q_alpha)
		if cat_sleeping:
			_draw_sleep_zz(cat_cell_r, z_progress)

	func _draw_mini_teapot(cell_r: Rect2, t: float) -> void:
		var s: float = minf(cell_r.size.x, cell_r.size.y)
		var c: Vector2 = cell_r.get_center()
		var lw: float = clampf(s * 0.03, 1.4, 2.4)
		var body_col: Color = Color("#F8F1E7")
		var band_col: Color = Color("#8EB4C8")
		var knob_col: Color = Color("#E09F7D")
		if _is_night:
			body_col = body_col.lerp(_lamp, 0.14).darkened(0.18)
			band_col = band_col.lerp(_lamp, 0.10).darkened(0.20)
			knob_col = knob_col.lerp(_lamp, 0.10).darkened(0.16)

		# Ground shadow.
		draw_colored_polygon(
			_ellipse_points(c + Vector2(0.0, s * 0.31), s * 0.25, s * 0.055, 16),
			Color(_ink.r, _ink.g, _ink.b, 0.18)
		)

		# Right C-handle.
		draw_arc(
			c + Vector2(s * 0.21, s * 0.06),
			s * 0.115,
			-PI * 0.42,
			PI * 0.42,
			12,
			_ink,
			lw * 1.45,
			true
		)
		draw_arc(
			c + Vector2(s * 0.21, s * 0.06),
			s * 0.115,
			-PI * 0.36,
			PI * 0.36,
			10,
			body_col,
			maxf(lw * 0.55, 1.0),
			true
		)

		# Left spout.
		var spout: PackedVector2Array = PackedVector2Array([
			c + Vector2(-s * 0.18, s * 0.10),
			c + Vector2(-s * 0.35, -s * 0.05),
			c + Vector2(-s * 0.31, -s * 0.11),
			c + Vector2(-s * 0.16, -s * 0.01),
		])
		draw_colored_polygon(spout, body_col)
		draw_polyline(_close_poly(spout), _ink, lw, true)

		# Round teapot body.
		var body_c: Vector2 = c + Vector2(0.0, s * 0.09)
		var body_pts: PackedVector2Array = _ellipse_points(body_c, s * 0.24, s * 0.20, 22)
		draw_colored_polygon(body_pts, body_col)
		# Soft decorative porcelain stripe across belly.
		draw_line(
			body_c + Vector2(-s * 0.21, s * 0.02),
			body_c + Vector2(s * 0.21, s * 0.02),
			band_col,
			maxf(s * 0.065, 3.0),
			true
		)
		draw_polyline(_close_poly(body_pts), _ink, lw, true)

		# Lid dome + round knob.
		var lid_c: Vector2 = c + Vector2(0.0, -s * 0.10)
		var lid_pts: PackedVector2Array = _ellipse_points(lid_c, s * 0.145, s * 0.06, 16)
		draw_colored_polygon(lid_pts, band_col.lightened(0.22))
		draw_polyline(_close_poly(lid_pts), _ink, lw, true)
		draw_circle(c + Vector2(0.0, -s * 0.175), s * 0.042, knob_col)
		draw_arc(c + Vector2(0.0, -s * 0.175), s * 0.042, 0.0, TAU, 12, _ink, lw * 0.85, true)

		# Subtle steam wisp above the spout.
		var steam_col: Color = Color(1.0, 1.0, 1.0, 0.42 if _is_night else 0.55)
		var sway: float = 0.0 if _reduce_motion else sin(t * TAU / LOOP_SEC * 2.0) * s * 0.03
		var wisp: PackedVector2Array = PackedVector2Array([
			c + Vector2(-s * 0.33, -s * 0.15),
			c + Vector2(-s * 0.35 + sway, -s * 0.24),
			c + Vector2(-s * 0.31 - sway * 0.6, -s * 0.33),
		])
		draw_polyline(wisp, steam_col, maxf(lw * 0.9, 1.6), true)

	func _draw_mini_plant(cell_r: Rect2) -> void:
		var s: float = minf(cell_r.size.x, cell_r.size.y)
		var c: Vector2 = cell_r.get_center()
		var lw: float = clampf(s * 0.03, 1.4, 2.4)
		var pot_col: Color = Color("#D98C6C")
		var rim_col: Color = Color("#E59F80")
		var leaf_dark: Color = Color("#6CAE75")
		var leaf_light: Color = Color("#8CC98A")
		if _is_night:
			pot_col = pot_col.lerp(_lamp, 0.08).darkened(0.14)
			rim_col = rim_col.lerp(_lamp, 0.08).darkened(0.14)
			leaf_dark = leaf_dark.lerp(_lamp, 0.06).darkened(0.16)
			leaf_light = leaf_light.lerp(_lamp, 0.08).darkened(0.12)

		draw_colored_polygon(
			_ellipse_points(c + Vector2(0.0, s * 0.32), s * 0.22, s * 0.05, 16),
			Color(_ink.r, _ink.g, _ink.b, 0.18)
		)

		var stem: Vector2 = c + Vector2(0.0, s * 0.03)
		_draw_leaf(stem, c + Vector2(-s * 0.24, -s * 0.16), s * 0.10, leaf_dark, lw)
		_draw_leaf(stem, c + Vector2(s * 0.24, -s * 0.16), s * 0.10, leaf_dark, lw)
		_draw_leaf(stem, c + Vector2(-s * 0.12, -s * 0.29), s * 0.095, leaf_light, lw)
		_draw_leaf(stem, c + Vector2(s * 0.12, -s * 0.29), s * 0.095, leaf_light, lw)
		_draw_leaf(stem, c + Vector2(0.0, -s * 0.34), s * 0.095, leaf_light.lightened(0.08), lw)

		var pot_pts: PackedVector2Array = PackedVector2Array([
			c + Vector2(-s * 0.18, s * 0.08),
			c + Vector2(s * 0.18, s * 0.08),
			c + Vector2(s * 0.13, s * 0.31),
			c + Vector2(-s * 0.13, s * 0.31),
		])
		draw_colored_polygon(pot_pts, pot_col)
		draw_polyline(_close_poly(pot_pts), _ink, lw, true)

		var rim_r: Rect2 = Rect2(c + Vector2(-s * 0.21, s * 0.02), Vector2(s * 0.42, s * 0.075))
		var rim_rad: float = minf(rim_r.size.y * 0.45, 4.0)
		var rim_pts: PackedVector2Array = _rounded_rect_points(rim_r, rim_rad, rim_rad, rim_rad, rim_rad)
		draw_colored_polygon(rim_pts, rim_col)
		draw_polyline(_close_poly(rim_pts), _ink, lw, true)

	func _draw_leaf(base: Vector2, tip: Vector2, half_w: float, fill: Color, lw: float) -> void:
		var dir: Vector2 = tip - base
		var dist: float = dir.length()
		if dist < 1.0:
			return
		var u: Vector2 = dir / dist
		var n: Vector2 = Vector2(-u.y, u.x)
		var pts: PackedVector2Array = PackedVector2Array()
		var segs: int = 6
		for i: int in range(segs + 1):
			var f: float = float(i) / float(segs)
			pts.append(base.lerp(tip, f) + n * (sin(f * PI) * half_w))
		for i: int in range(segs - 1, 0, -1):
			var f: float = float(i) / float(segs)
			pts.append(base.lerp(tip, f) - n * (sin(f * PI) * half_w))
		draw_colored_polygon(pts, fill)
		draw_polyline(_close_poly(pts), _ink, lw, true)

	func _draw_mini_cat(cell_r: Rect2, puzzled: bool, sleeping: bool) -> void:
		var s: float = minf(cell_r.size.x, cell_r.size.y)
		var c: Vector2 = cell_r.get_center() + Vector2(0.0, s * 0.05)
		var rx: float = s * 0.27
		var ry: float = s * (0.21 if sleeping else 0.23)
		var lw: float = clampf(s * 0.03, 1.5, 2.4)
		var fur_col: Color = _fur.darkened(0.08) if _is_night else _fur

		# Ears (slightly flattened when puzzled).
		var ear_drop: float = ry * (0.24 if puzzled else 0.0)
		var left_ear: PackedVector2Array = PackedVector2Array([
			c + Vector2(-rx * 0.85, -ry * 0.18),
			c + Vector2(-rx * 0.74, -ry * 1.26 + ear_drop),
			c + Vector2(-rx * 0.14, -ry * 0.74),
		])
		var right_ear: PackedVector2Array = PackedVector2Array([
			c + Vector2(rx * 0.14, -ry * 0.74),
			c + Vector2(rx * 0.74, -ry * 1.26 + ear_drop),
			c + Vector2(rx * 0.85, -ry * 0.18),
		])
		draw_colored_polygon(left_ear, fur_col)
		draw_colored_polygon(right_ear, fur_col)
		draw_polyline(_close_poly(left_ear), _ink, lw, true)
		draw_polyline(_close_poly(right_ear), _ink, lw, true)

		# Round head.
		var head_pts: PackedVector2Array = _ellipse_points(c, rx, ry, 24)
		draw_colored_polygon(head_pts, fur_col)
		draw_polyline(_close_poly(head_pts), _ink, lw, true)

		# Soft rosy cheeks.
		var blush: Color = Color(_cheek.r, _cheek.g, _cheek.b, 0.50)
		draw_circle(c + Vector2(-rx * 0.54, ry * 0.20), rx * 0.16, blush)
		draw_circle(c + Vector2(rx * 0.54, ry * 0.20), rx * 0.16, blush)

		# Eyes: closed curves when sleeping, wide/uneven when puzzled, calm dots otherwise.
		if sleeping:
			var erx: float = rx * 0.23
			var ery: float = ry * 0.18
			for side: float in [-1.0, 1.0]:
				var ec: Vector2 = c + Vector2(side * rx * 0.36, -ry * 0.04)
				var arc_pts: PackedVector2Array = PackedVector2Array()
				for i: int in range(8):
					var ang: float = lerpf(0.22, PI - 0.22, float(i) / 7.0)
					arc_pts.append(ec + Vector2(cos(ang) * erx, sin(ang) * ery))
				draw_polyline(arc_pts, _ink, lw * 0.9, true)
		else:
			var eye_r: float = rx * (0.145 if puzzled else 0.12)
			draw_circle(c + Vector2(-rx * 0.34, -ry * 0.05), eye_r, _ink)
			draw_circle(c + Vector2(rx * 0.34, -ry * (0.09 if puzzled else 0.05)), eye_r * (1.12 if puzzled else 1.0), _ink)
			draw_circle(c + Vector2(-rx * 0.37, -ry * 0.09), eye_r * 0.34, Color.WHITE)
			draw_circle(c + Vector2(rx * 0.31, -ry * 0.11), eye_r * 0.34, Color.WHITE)

		# Tiny nose + mouth.
		draw_circle(c + Vector2(0.0, ry * 0.18), maxf(s * 0.028, 1.6), _cheek)
		if puzzled:
			draw_circle(c + Vector2(0.0, ry * 0.38), maxf(s * 0.036, 2.0), _ink)
		else:
			var mr: float = rx * 0.12
			var my: float = c.y + ry * 0.28
			for side: float in [-1.0, 1.0]:
				var mc: Vector2 = Vector2(c.x + side * mr, my)
				var m_pts: PackedVector2Array = PackedVector2Array()
				for i: int in range(6):
					var ang: float = lerpf(0.2, PI - 0.2, float(i) / 5.0)
					m_pts.append(mc + Vector2(cos(ang) * mr, sin(ang) * mr * 0.7))
				draw_polyline(m_pts, _ink, lw * 0.72, true)

	func _draw_question_bubble(cat_cell_r: Rect2, alpha: float) -> void:
		var font: Font = ThemeDB.fallback_font
		if font == null:
			return
		var s: float = minf(cat_cell_r.size.x, cat_cell_r.size.y)
		var bc: Vector2 = Vector2(cat_cell_r.end.x - s * 0.14, cat_cell_r.position.y + s * 0.12)
		var r: float = clampf(s * 0.17, 10.0, 18.0)
		draw_circle(bc, r, Color(_bg.r, _bg.g, _bg.b, 0.96 * alpha))
		draw_arc(bc, r, 0.0, TAU, 18, Color(_warning.r, _warning.g, _warning.b, alpha), 2.2, true)
		var fsize: int = clampi(int(roundf(r * 1.35)), 13, 24)
		var ts: Vector2 = font.get_string_size("?", HORIZONTAL_ALIGNMENT_LEFT, -1.0, fsize)
		var asc: float = font.get_ascent(fsize)
		var desc: float = font.get_descent(fsize)
		var tpos: Vector2 = Vector2(bc.x - ts.x * 0.5, bc.y + (asc - desc) * 0.44)
		var qcol: Color = Color(_warning.r, _warning.g, _warning.b, alpha)
		draw_string_outline(font, tpos, "?", HORIZONTAL_ALIGNMENT_LEFT, -1.0, fsize, 1, qcol)
		draw_string(font, tpos, "?", HORIZONTAL_ALIGNMENT_LEFT, -1.0, fsize, qcol)

	func _draw_sleep_zz(cat_cell_r: Rect2, progress: float) -> void:
		var font: Font = ThemeDB.fallback_font
		if font == null:
			return
		var s: float = minf(cat_cell_r.size.x, cat_cell_r.size.y)
		var z_col: Color = _lamp if _is_night else _positive.darkened(0.24)
		var fade_in: float = clampf(progress * 3.5, 0.0, 1.0)
		var lift: float = 0.0 if _reduce_motion else (progress * s * 0.14)
		var base_p: Vector2 = Vector2(cat_cell_r.end.x - s * 0.18, cat_cell_r.position.y + s * 0.24 - lift)
		var s1: int = clampi(int(roundf(s * 0.20)), 13, 22)
		var s2: int = clampi(int(roundf(s * 0.27)), 16, 28)
		var c1: Color = Color(z_col.r, z_col.g, z_col.b, 0.92 * fade_in)
		var c2: Color = Color(z_col.r, z_col.g, z_col.b, 0.85 * fade_in)
		draw_string_outline(font, base_p, "z", HORIZONTAL_ALIGNMENT_LEFT, -1.0, s1, 1, c1)
		draw_string(font, base_p, "z", HORIZONTAL_ALIGNMENT_LEFT, -1.0, s1, c1)
		var p2: Vector2 = base_p + Vector2(s * 0.14, -s * 0.16)
		draw_string_outline(font, p2, "Z", HORIZONTAL_ALIGNMENT_LEFT, -1.0, s2, 1, c2)
		draw_string(font, p2, "Z", HORIZONTAL_ALIGNMENT_LEFT, -1.0, s2, c2)

	## Fallback illustration for unknown intro keys: a cozy sitting cat on a soft cushion.
	func _draw_sitting_cat() -> void:
		var s: float = minf(size.x, size.y)
		var c: Vector2 = size * 0.5
		var lw: float = clampf(s * 0.014, 1.8, 2.8)
		var fur_col: Color = _fur.darkened(0.08) if _is_night else _fur

		# Soft circular cushion beneath the sitting cat.
		var cushion_c: Vector2 = c + Vector2(0.0, s * 0.27)
		draw_colored_polygon(
			_ellipse_points(cushion_c, s * 0.34, s * 0.11, 28),
			Color(_blanket_try.r, _blanket_try.g, _blanket_try.b, 0.45 if _is_night else 0.60)
		)

		# Curled tail to the right.
		var tail_pts: PackedVector2Array = PackedVector2Array([
			c + Vector2(s * 0.14, s * 0.24),
			c + Vector2(s * 0.28, s * 0.22),
			c + Vector2(s * 0.31, s * 0.10),
			c + Vector2(s * 0.24, s * 0.05),
		])
		draw_polyline(tail_pts, _ink, lw * 3.0, true)
		draw_polyline(tail_pts, fur_col, lw * 1.8, true)

		# Sitting body oval.
		var body_c: Vector2 = c + Vector2(0.0, s * 0.13)
		var body_pts: PackedVector2Array = _ellipse_points(body_c, s * 0.17, s * 0.19, 26)
		draw_colored_polygon(body_pts, fur_col)
		draw_polyline(_close_poly(body_pts), _ink, lw, true)

		# Little front paws tucked together.
		for side: float in [-1.0, 1.0]:
			var paw_c: Vector2 = c + Vector2(side * s * 0.06, s * 0.29)
			var paw_pts: PackedVector2Array = _ellipse_points(paw_c, s * 0.052, s * 0.032, 14)
			draw_colored_polygon(paw_pts, fur_col.lightened(0.06))
			draw_polyline(_close_poly(paw_pts), _ink, lw * 0.85, true)

		# Head + ears.
		var head_c: Vector2 = c + Vector2(0.0, -s * 0.12)
		var rx: float = s * 0.17
		var ry: float = s * 0.14
		var left_ear: PackedVector2Array = PackedVector2Array([
			head_c + Vector2(-rx * 0.82, -ry * 0.20),
			head_c + Vector2(-rx * 0.70, -ry * 1.28),
			head_c + Vector2(-rx * 0.14, -ry * 0.74),
		])
		var right_ear: PackedVector2Array = PackedVector2Array([
			head_c + Vector2(rx * 0.14, -ry * 0.74),
			head_c + Vector2(rx * 0.70, -ry * 1.28),
			head_c + Vector2(rx * 0.82, -ry * 0.20),
		])
		draw_colored_polygon(left_ear, fur_col)
		draw_colored_polygon(right_ear, fur_col)
		draw_polyline(_close_poly(left_ear), _ink, lw, true)
		draw_polyline(_close_poly(right_ear), _ink, lw, true)

		var head_pts: PackedVector2Array = _ellipse_points(head_c, rx, ry, 28)
		draw_colored_polygon(head_pts, fur_col)
		draw_polyline(_close_poly(head_pts), _ink, lw, true)

		# Cheeks, calm eyes, tiny nose and smile.
		var blush: Color = Color(_cheek.r, _cheek.g, _cheek.b, 0.50)
		draw_circle(head_c + Vector2(-rx * 0.52, ry * 0.20), rx * 0.16, blush)
		draw_circle(head_c + Vector2(rx * 0.52, ry * 0.20), rx * 0.16, blush)
		var eye_r: float = rx * 0.12
		draw_circle(head_c + Vector2(-rx * 0.34, -ry * 0.05), eye_r, _ink)
		draw_circle(head_c + Vector2(rx * 0.34, -ry * 0.05), eye_r, _ink)
		draw_circle(head_c + Vector2(-rx * 0.37, -ry * 0.09), eye_r * 0.34, Color.WHITE)
		draw_circle(head_c + Vector2(rx * 0.31, -ry * 0.09), eye_r * 0.34, Color.WHITE)
		draw_circle(head_c + Vector2(0.0, ry * 0.18), maxf(s * 0.015, 2.0), _cheek)
		var mr: float = rx * 0.12
		var my: float = head_c.y + ry * 0.28
		for side: float in [-1.0, 1.0]:
			var mc: Vector2 = Vector2(head_c.x + side * mr, my)
			var m_pts: PackedVector2Array = PackedVector2Array()
			for i: int in range(7):
				var ang: float = lerpf(0.2, PI - 0.2, float(i) / 6.0)
				m_pts.append(mc + Vector2(cos(ang) * mr, sin(ang) * mr * 0.7))
			draw_polyline(m_pts, _ink, lw * 0.72, true)

	func _ease_out_cubic(x: float) -> float:
		var u: float = 1.0 - clampf(x, 0.0, 1.0)
		return 1.0 - u * u * u

	func _ellipse_points(center: Vector2, rx: float, ry: float, segments: int) -> PackedVector2Array:
		var pts: PackedVector2Array = PackedVector2Array()
		pts.resize(segments)
		for i: int in range(segments):
			var ang: float = float(i) / float(segments) * TAU
			pts[i] = center + Vector2(cos(ang) * rx, sin(ang) * ry)
		return pts

	func _rounded_rect_points(
		r: Rect2,
		r_tl: float,
		r_tr: float,
		r_br: float,
		r_bl: float
	) -> PackedVector2Array:
		var max_r: float = minf(r.size.x, r.size.y) * 0.5
		var rad_tl: float = clampf(r_tl, 0.0, max_r)
		var rad_tr: float = clampf(r_tr, 0.0, max_r)
		var rad_br: float = clampf(r_br, 0.0, max_r)
		var rad_bl: float = clampf(r_bl, 0.0, max_r)
		var pts: PackedVector2Array = PackedVector2Array()
		_append_corner(pts, Vector2(r.position.x + rad_tl, r.position.y + rad_tl), rad_tl, PI, PI * 1.5)
		_append_corner(pts, Vector2(r.end.x - rad_tr, r.position.y + rad_tr), rad_tr, PI * 1.5, TAU)
		_append_corner(pts, Vector2(r.end.x - rad_br, r.end.y - rad_br), rad_br, 0.0, PI * 0.5)
		_append_corner(pts, Vector2(r.position.x + rad_bl, r.end.y - rad_bl), rad_bl, PI * 0.5, PI)
		return pts

	func _append_corner(
		pts: PackedVector2Array,
		center: Vector2,
		radius: float,
		start_ang: float,
		end_ang: float
	) -> void:
		if radius <= 0.5:
			pts.append(center)
			return
		var steps: int = 5
		for i: int in range(steps + 1):
			var ang: float = lerpf(start_ang, end_ang, float(i) / float(steps))
			pts.append(center + Vector2(cos(ang) * radius, sin(ang) * radius))

	func _close_poly(pts: PackedVector2Array) -> PackedVector2Array:
		var out_pts: PackedVector2Array = pts.duplicate()
		if not out_pts.is_empty():
			out_pts.append(out_pts[0])
		return out_pts
