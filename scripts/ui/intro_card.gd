class_name IntroCard
extends Control

## Day 14 (design 5): animated introduction card shown once the first time a mechanic appears.
## Full-screen dim + warm rounded card with an animated code-drawn illustration on top (~45%),
## title, one sentence, and a large "Got it" button. Tracks seen keys in SaveManager under SAVE_KEY.

const PaletteScript = preload("res://scripts/autoload/palette.gd")
const SafeAreaContainerScript = preload("res://scripts/ui/safe_area_container.gd")
const ArtAssetsScript = preload("res://scripts/core/art_assets.gd")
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


## Illustrated introduction artwork for mechanics and special cats.
## Uses the dedicated circular intro illustrations for obstacle/mystery/box/long and
## sprite-composed animated mini-boards for later-room mechanics.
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
	const ART_KEYS: Array[String] = ["obstacle", "mystery", "box", "long"]

	var _key: String = ""
	var _room_index: int = 0
	var _reduce_motion: bool = false
	var _active: bool = false
	var _anim_time: float = 0.0

	var _is_night: bool = false
	var _bg: Color = Color("#FFF6EC")
	var _text: Color = Color("#4A3B32")
	var _ink: Color = Color("#4A3B32")
	var _grid: Color = Color("#F3E3CC")
	var _positive: Color = Color("#7BC47F")
	var _warning: Color = Color("#E57373")
	var _lamp: Color = Color("#FFD98E")

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_process(false)

	func configure(key: String, p_room_index: int, reduced: bool) -> void:
		_key = key.to_lower()
		_room_index = p_room_index
		_reduce_motion = reduced
		_anim_time = STATIC_FINAL_TIME if reduced else 0.0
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
		_blankets: Array[Color]
	) -> void:
		_is_night = is_night
		_bg = bg
		_text = text
		_ink = ink
		_grid = grid
		_positive = positive
		_warning = warning
		_lamp = lamp
		queue_redraw()

	func _sync_process() -> void:
		set_process(_active and not _reduce_motion and ANIMATED_KEYS.has(_key))

	func _process(delta: float) -> void:
		if not _active or _reduce_motion or not ANIMATED_KEYS.has(_key):
			set_process(false)
			return
		_anim_time = fmod(_anim_time + maxf(delta, 0.0), LOOP_SEC)
		queue_redraw()

	func _draw() -> void:
		if size.x < 16.0 or size.y < 16.0:
			return
		var t: float = STATIC_FINAL_TIME if _reduce_motion else _anim_time
		if ART_KEYS.has(_key):
			_draw_art_medallion(t)
		elif ANIMATED_KEYS.has(_key):
			_draw_mini_board(t)
		else:
			_draw_fallback_pamuk()

	func _draw_art_medallion(t: float) -> void:
		var s: float = minf(size.x, size.y)
		var c: Vector2 = size * 0.5
		var bob: float = 0.0 if _reduce_motion else sin(t / LOOP_SEC * TAU) * 5.0
		var pulse: float = 1.0 if _reduce_motion else (1.0 + sin(t / LOOP_SEC * TAU) * 0.025)
		var halo: Texture2D = ArtAssetsScript.vfx("lamp_halo")
		if halo != null:
			var hr: float = s * 0.56 * pulse
			ArtAssetsScript.draw_contain(
				self, halo, Rect2(c - Vector2(hr, hr), Vector2(hr * 2.0, hr * 2.0)),
				Color(1.0, 0.96, 0.85, 0.55 if _is_night else 0.42)
			)
		var art: Texture2D = ArtAssetsScript.intro_art(_key)
		if art != null:
			var d: float = s * 0.92 * pulse
			var dst: Rect2 = Rect2(Vector2(c.x - d * 0.5, c.y - d * 0.5 + bob), Vector2(d, d))
			ArtAssetsScript.draw_contain(self, art, dst, Color.WHITE)
		var sp: Texture2D = ArtAssetsScript.vfx("sparkle")
		if sp != null:
			var sa: float = 0.78 if _reduce_motion else (0.45 + 0.45 * absf(sin(t * 2.4)))
			var ss: float = s * 0.14
			ArtAssetsScript.draw_contain(self, sp, Rect2(c + Vector2(s * 0.34, -s * 0.38) - Vector2(ss * 0.5, ss * 0.5), Vector2(ss, ss)), Color(1.0, 1.0, 1.0, sa))
			ArtAssetsScript.draw_contain(self, sp, Rect2(c + Vector2(-s * 0.36, s * 0.28) - Vector2(ss * 0.4, ss * 0.4), Vector2(ss * 0.8, ss * 0.8)), Color(1.0, 1.0, 1.0, sa * 0.8))

	func _draw_fallback_pamuk() -> void:
		var s: float = minf(size.x, size.y)
		var c: Vector2 = size * 0.5
		var halo: Texture2D = ArtAssetsScript.vfx("lamp_halo")
		if halo != null:
			ArtAssetsScript.draw_contain(self, halo, Rect2(c - Vector2(s * 0.45, s * 0.45), Vector2(s * 0.9, s * 0.9)), Color(1.0, 0.95, 0.82, 0.45))
		var ptex: Texture2D = ArtAssetsScript.pamuk("idle")
		if ptex != null:
			ArtAssetsScript.draw_contain(self, ptex, Rect2(c - Vector2(s * 0.38, s * 0.38), Vector2(s * 0.76, s * 0.76)), Color.WHITE)

	func _draw_mini_board(t: float) -> void:
		# Animated two-beat mini-board (0..1.35 s = wrong/try beat, 1.45..3.2 s = correct/sleep beat).
		var is_good: bool = _reduce_motion or t >= 1.45
		var beat_p: float = 1.0 if _reduce_motion else (
			clampf(t / 0.55, 0.0, 1.0) if not is_good else clampf((t - 1.45) / 0.55, 0.0, 1.0)
		)
		var cols: int = 4
		var rows: int = 3
		var cell: float = minf((size.x - 40.0) / float(cols), (size.y - 28.0) / float(rows))
		var bw: float = cell * float(cols)
		var bh: float = cell * float(rows)
		var orig: Vector2 = (size - Vector2(bw, bh)) * 0.5
		var ftex: Texture2D = ArtAssetsScript.floor_tex(maxi(0, _room_index))
		var ftint: Color = Color(0.72, 0.70, 0.84, 1.0) if _is_night else Color(1.0, 1.0, 1.0, 0.96)
		for gy: int in range(rows):
			for gx: int in range(cols):
				var cr: Rect2 = Rect2(orig + Vector2(float(gx) * cell, float(gy) * cell), Vector2(cell, cell))
				if ftex != null:
					draw_texture_rect(ftex, cr, false, ftint)
				else:
					draw_rect(cr, _grid, true)
				draw_rect(cr, Color(_ink.r, _ink.g, _ink.b, 0.16), false, 1.5)

		var b_rects: Array = []
		var b_cols: Array = []
		var cats: Array = []
		var show_axis: bool = (_key == "mirror")
		var show_window: bool = (_key == "window")
		match _key:
			"twin":
				cats = [{"p": Vector2i(0, 1), "n": "2"}, {"p": Vector2i(3, 1), "n": "2"}]
				b_rects = [Rect2i(0, 0, 1, 2), Rect2i(2, 1, 2, 1)] if not is_good else [Rect2i(0, 0, 1, 2), Rect2i(3, 0, 1, 2)]
				b_cols = [0, 3]
			"kitten":
				cats = [{"p": Vector2i(0, 1), "n": "2"}, {"p": Vector2i(2, 1), "n": "4"}]
				b_rects = [Rect2i(0, 0, 1, 2), Rect2i(2, 0, 2, 2)] if not is_good else [Rect2i(0, 1, 2, 1), Rect2i(2, 0, 2, 2)]
				b_cols = [4, 2]
			"grumpy":
				cats = [{"p": Vector2i(1, 1), "n": "3"}, {"p": Vector2i(2, 1), "n": "2"}]
				b_rects = [Rect2i(1, 0, 1, 3), Rect2i(2, 0, 1, 2)] if not is_good else [Rect2i(0, 0, 1, 3), Rect2i(2, 0, 1, 2)]
				if is_good:
					cats[0]["p"] = Vector2i(0, 1)
				b_cols = [1, 5]
			"social":
				cats = [{"p": Vector2i(0, 1), "n": "2"}, {"p": Vector2i(3, 1), "n": "2"}]
				b_rects = [Rect2i(0, 0, 1, 2), Rect2i(3, 0, 1, 2)] if not is_good else [Rect2i(0, 1, 2, 1), Rect2i(2, 1, 2, 1)]
				b_cols = [5, 0]
			"window":
				cats = [{"p": Vector2i(1, 1), "n": "3"}]
				b_rects = [Rect2i(1, 1, 3, 1)] if not is_good else [Rect2i(1, 0, 1, 3)]
				b_cols = [3]
			"sleepy":
				cats = [{"p": Vector2i(1, 1), "n": "4"}]
				b_rects = [Rect2i(1, 1, 2, 2)] if not is_good else [Rect2i(0, 0, 2, 2)]
				b_cols = [2]
			"mirror":
				cats = [{"p": Vector2i(0, 1), "n": "2"}, {"p": Vector2i(3, 1), "n": "2"}]
				b_rects = [Rect2i(0, 0, 1, 2), Rect2i(2, 1, 2, 1)] if not is_good else [Rect2i(0, 0, 1, 2), Rect2i(3, 0, 1, 2)]
				b_cols = [3, 3]

		if show_axis:
			var ax_x: float = orig.x + bw * 0.5
			draw_dashed_line(Vector2(ax_x, orig.y - 6.0), Vector2(ax_x, orig.y + bh + 6.0), _lamp, 3.0, 8.0)
		if show_window:
			draw_line(Vector2(orig.x, orig.y), Vector2(orig.x + bw, orig.y), _lamp, 5.0, true)

		for i: int in range(b_rects.size()):
			var br: Rect2i = b_rects[i]
			var lr: Rect2 = Rect2(
				orig + Vector2(float(br.position.x) * cell, float(br.position.y) * cell),
				Vector2(float(br.size.x) * cell, float(br.size.y) * cell)
			).grow(-3.0)
			var btex: Texture2D = ArtAssetsScript.blanket_state("error") if not is_good else ArtAssetsScript.blanket(b_cols[i % b_cols.size()])
			if btex != null:
				ArtAssetsScript.draw_nine_patch(self, btex, lr, minf(16.0, cell * 0.25), Color(1.0, 1.0, 1.0, 0.92 * beat_p), true)

		var cat_tex: Texture2D = ArtAssetsScript.tabby("sleeping" if is_good else "uneasy")
		var badge_tex: Texture2D = ArtAssetsScript.badge("green" if is_good else "orange")
		var z_tex: Texture2D = ArtAssetsScript.vfx("zzz_1")
		for c_info: Dictionary in cats:
			var cp: Vector2i = c_info["p"] as Vector2i
			var cr: Rect2 = Rect2(orig + Vector2(float(cp.x) * cell, float(cp.y) * cell), Vector2(cell, cell))
			if cat_tex != null:
				ArtAssetsScript.draw_contain(self, cat_tex, cr.grow(-cell * 0.08), Color.WHITE)
			var bsz: float = cell * 0.36
			var br_pos: Vector2 = cr.position + Vector2(cr.size.x - bsz * 1.08, bsz * 0.08)
			if badge_tex != null:
				ArtAssetsScript.draw_contain(self, badge_tex, Rect2(br_pos, Vector2(bsz, bsz)), Color.WHITE)
			var font: Font = ThemeDB.fallback_font
			if font != null:
				var fsz: int = maxi(12, int(round(bsz * 0.62)))
				var txt: String = str(c_info["n"])
				var tw: float = font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1.0, fsz).x
				draw_string(font, br_pos + Vector2((bsz - tw) * 0.5, bsz * 0.72), txt, HORIZONTAL_ALIGNMENT_LEFT, -1.0, fsz, _ink)
			if is_good and z_tex != null:
				var z_off: float = 0.0 if _reduce_motion else -sin((t - 1.45) * 2.0) * 6.0
				ArtAssetsScript.draw_contain(self, z_tex, Rect2(cr.position + Vector2(cell * 0.08, -cell * 0.10 + z_off), Vector2(cell * 0.32, cell * 0.32)), Color(1.0, 1.0, 1.0, 0.88))
