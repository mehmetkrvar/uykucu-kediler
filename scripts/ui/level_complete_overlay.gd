class_name LevelCompleteOverlay
extends Control

## Cozy full-rect level completion overlay for Uykucu Kediler (Sleepy Cats).
## Fades in smoothly over 0.4 s (unless reduce_motion is enabled), keeps its
## rounded celebration card inside SafeAreaContainer, and places a large NEXT
## button and smaller MENU button comfortably in the bottom third of the screen.

const PaletteScript = preload("res://scripts/autoload/palette.gd")
const SafeAreaContainerScript = preload("res://scripts/ui/safe_area_container.gd")
const THEME_PATH: String = "res://ui/theme/main_theme.tres"

const BUTTON_CORNER_RADIUS: int = 28
const CARD_CORNER_RADIUS: int = 32
const CORNER_DETAIL: int = 12
const NEXT_BUTTON_HEIGHT: float = 112.0
const MENU_BUTTON_HEIGHT: float = 96.0
const MENU_BUTTON_MIN_WIDTH: float = 280.0
const HEADLINE_FONT_SIZE: int = 40
const TITLE_FONT_SIZE: int = 26
const NEXT_FONT_SIZE: int = 34
const MENU_FONT_SIZE: int = 28
const MEDALLION_SIZE: Vector2 = Vector2(96.0, 96.0)
const MAX_CARD_WIDTH: float = 600.0
const CARD_SIDE_MARGIN: float = 64.0
const FADE_IN_DURATION: float = 0.4

signal next_pressed
signal menu_pressed

var safe_area_container: SafeAreaContainerScript = null
var backdrop: ColorRect = null
var card: PanelContainer = null
var headline_label: Label = null
var level_title_label: Label = null
var time_label: Label = null
## Day 13: extra line (peak "You did it!", Big Bed / finale "Triple reward!"); key-based so it re-translates.
var extra_label: Label = null
var _extra_keys: PackedStringArray = PackedStringArray()
var next_button: Button = null
var menu_button: Button = null

var _ui_built: bool = false
var _is_open: bool = false
var _level_number: int = 1
var _raw_title_text: String = ""
var _time_ms: int = -1
var _medallion: _CelebrationCatMedallion = null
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


func _exit_tree() -> void:
	_kill_fade_tween()
	_disconnect_signals()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_refresh_texts()


## time_ms >= 0 shows a "Time 1:23" line under the level title; -1 hides it.
## Day 13: extra lines for the next open() (e.g. ["PEAK_DONE"], ["REWARD_X3"]); [] clears.
func set_extra(keys: PackedStringArray) -> void:
	_extra_keys = keys


func open(level_number: int, title_text: String, time_ms: int = -1) -> void:
	_ensure_ui()
	_level_number = level_number
	_raw_title_text = title_text
	_time_ms = time_ms

	_refresh_texts()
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


func _ensure_ui() -> void:
	if _ui_built:
		return
	_ui_built = true

	backdrop = ColorRect.new()
	backdrop.name = "Backdrop"
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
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

	# Keep the sleeping board softly visible above while buttons sit in the bottom third.
	var top_spacer: Control = Control.new()
	top_spacer.name = "TopSpacer"
	top_spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	top_spacer.size_flags_stretch_ratio = 1.25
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
	bottom_spacer.size_flags_stretch_ratio = 0.45
	bottom_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layout_vbox.add_child(bottom_spacer)

	var card_vbox: VBoxContainer = VBoxContainer.new()
	card_vbox.name = "CardVBox"
	card_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card_vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	card_vbox.add_theme_constant_override("separation", 16)
	card_vbox.mouse_filter = Control.MOUSE_FILTER_PASS
	card.add_child(card_vbox)

	_medallion = _CelebrationCatMedallion.new()
	_medallion.name = "SleepingCatMedallion"
	_medallion.custom_minimum_size = MEDALLION_SIZE
	_medallion.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_medallion.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card_vbox.add_child(_medallion)

	headline_label = Label.new()
	headline_label.name = "HeadlineLabel"
	headline_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	headline_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	headline_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	headline_label.add_theme_font_size_override("font_size", HEADLINE_FONT_SIZE)
	headline_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card_vbox.add_child(headline_label)

	level_title_label = Label.new()
	level_title_label.name = "LevelTitleLabel"
	level_title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	level_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	level_title_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	level_title_label.add_theme_font_size_override("font_size", TITLE_FONT_SIZE)
	level_title_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card_vbox.add_child(level_title_label)

	time_label = Label.new()
	time_label.name = "TimeLabel"
	time_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	time_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	time_label.add_theme_font_size_override("font_size", TITLE_FONT_SIZE)
	time_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	time_label.visible = false
	card_vbox.add_child(time_label)

	extra_label = Label.new()
	extra_label.name = "ExtraLabel"
	extra_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	extra_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	extra_label.add_theme_font_size_override("font_size", TITLE_FONT_SIZE + 4)
	extra_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	extra_label.visible = false
	card_vbox.add_child(extra_label)

	var action_spacer: Control = Control.new()
	action_spacer.name = "ActionSpacer"
	action_spacer.custom_minimum_size = Vector2(0.0, 10.0)
	action_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card_vbox.add_child(action_spacer)

	next_button = Button.new()
	next_button.name = "NextButton"
	next_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	next_button.custom_minimum_size = Vector2(0.0, NEXT_BUTTON_HEIGHT)
	next_button.add_theme_font_size_override("font_size", NEXT_FONT_SIZE)
	next_button.pressed.connect(_on_next_pressed)
	card_vbox.add_child(next_button)

	menu_button = Button.new()
	menu_button.name = "MenuButton"
	menu_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	menu_button.custom_minimum_size = Vector2(MENU_BUTTON_MIN_WIDTH, MENU_BUTTON_HEIGHT)
	menu_button.add_theme_font_size_override("font_size", MENU_FONT_SIZE)
	menu_button.pressed.connect(_on_menu_pressed)
	card_vbox.add_child(menu_button)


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
	if menu_button != null:
		var menu_w: float = clampf(card_w * 0.54, 200.0, MENU_BUTTON_MIN_WIDTH)
		menu_button.custom_minimum_size = Vector2(menu_w, MENU_BUTTON_HEIGHT)


func _on_next_pressed() -> void:
	if not _is_open:
		return
	_play_sfx(&"ui_tap")
	next_pressed.emit()


func _on_menu_pressed() -> void:
	if not _is_open:
		return
	_play_sfx(&"ui_tap")
	menu_pressed.emit()


func _kill_fade_tween() -> void:
	if _fade_tween != null and _fade_tween.is_valid():
		_fade_tween.kill()
	_fade_tween = null


func _refresh_texts() -> void:
	if headline_label != null:
		headline_label.text = tr("RESULT_ALL_ASLEEP")
	if level_title_label != null:
		level_title_label.text = _format_level_title()
	if extra_label != null:
		var parts: PackedStringArray = PackedStringArray()
		for k: String in _extra_keys:
			parts.append(tr(k))
		extra_label.text = "  ·  ".join(parts)
		extra_label.visible = not _extra_keys.is_empty()
	if time_label != null:
		time_label.visible = _time_ms >= 0
		time_label.text = "%s  %s" % [tr("TIME_LABEL"), format_time(_time_ms)] if _time_ms >= 0 else ""
	if next_button != null:
		next_button.text = tr("NEXT_LEVEL")
	if menu_button != null:
		menu_button.text = tr("MAIN_MENU")


## "m:ss" (minutes are not wrapped into hours): 83000 -> "1:23", 5000 -> "0:05".
static func format_time(ms: int) -> String:
	var total_s: int = floori(maxi(0, ms) / 1000.0)
	return "%d:%02d" % [floori(total_s / 60.0), total_s % 60]


func _format_level_title() -> String:
	var level_str: String = _format_tr("LEVEL_N", _level_number) if _level_number > 0 else ""
	if _raw_title_text.is_empty():
		return level_str
	var resolved_title: String = tr(_raw_title_text)
	if _level_number > 0 and not resolved_title.contains(str(_level_number)):
		return "%s  ·  %s" % [level_str, resolved_title]
	return resolved_title


func _format_tr(key: String, value: int) -> String:
	var pattern: String = tr(key)
	if pattern.contains("%"):
		return pattern % value
	return "%s %d" % [pattern, value]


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
			backdrop.color = Color(night_dim.r, night_dim.g, night_dim.b, 0.64)
		else:
			backdrop.color = Color(text_col.r, text_col.g, text_col.b, 0.40)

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
		card_box.content_margin_left = 30.0
		card_box.content_margin_top = 34.0
		card_box.content_margin_right = 30.0
		card_box.content_margin_bottom = 30.0
		card.add_theme_stylebox_override("panel", card_box)

	if _medallion != null:
		var halo_col: Color = Color(positive_col.r, positive_col.g, positive_col.b, 0.24 if is_night else 0.22)
		var fur_col: Color = _palette_blanket_color(4)
		var cheek_col: Color = _palette_blanket_color(5)
		var face_ink: Color = bg_col if is_night else text_col
		var z_col: Color = _palette_color("lamp") if is_night else positive_col.darkened(0.18)
		_medallion.apply_colors(halo_col, positive_col, fur_col, face_ink, cheek_col, z_col)

	if headline_label != null:
		headline_label.add_theme_color_override("font_color", text_col)

	if level_title_label != null:
		level_title_label.add_theme_color_override(
			"font_color",
			Color(text_col.r, text_col.g, text_col.b, 0.80)
		)

	if time_label != null:
		time_label.add_theme_color_override("font_color", text_col)
	if extra_label != null:
		extra_label.add_theme_color_override("font_color", text_col)

	if next_button != null:
		var next_text_col: Color = bg_col if is_night else text_col
		_apply_button_palette(
			next_button,
			positive_col,
			positive_col.darkened(0.12),
			next_text_col,
			shadow_col,
			28.0
		)

	if menu_button != null:
		_apply_button_palette(
			menu_button,
			grid_col,
			border_col,
			text_col,
			shadow_col,
			24.0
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
	var blankets: Array = PaletteScript.BLANKETS
	var idx: int = posmod(index, blankets.size())
	var fallback_col: Variant = blankets[idx]
	if fallback_col is Color:
		return fallback_col as Color
	return Color.WHITE


class _CelebrationCatMedallion extends Control:
	var _halo: Color = Color.TRANSPARENT
	var _ring: Color = Color.TRANSPARENT
	var _fur: Color = Color.TRANSPARENT
	var _ink: Color = Color.TRANSPARENT
	var _cheek: Color = Color.TRANSPARENT
	var _z_col: Color = Color.TRANSPARENT

	func apply_colors(halo: Color, ring: Color, fur: Color, ink: Color, cheek: Color, z_col: Color) -> void:
		_halo = halo
		_ring = ring
		_fur = fur
		_ink = ink
		_cheek = cheek
		_z_col = z_col
		queue_redraw()

	func _draw() -> void:
		var s: float = minf(size.x, size.y)
		if s < 24.0:
			return
		var center: Vector2 = size * 0.5
		var outer_r: float = s * 0.46
		var lw: float = clampf(s * 0.028, 1.8, 2.8)

		# Soft circular pastel halo behind the sleeping kitty.
		draw_circle(center, outer_r, _halo)
		draw_arc(center, outer_r, 0.0, TAU, 36, Color(_ring.r, _ring.g, _ring.b, 0.55), lw, true)

		var head_c: Vector2 = center + Vector2(-s * 0.03, s * 0.06)
		var rx: float = s * 0.24
		var ry: float = s * 0.19

		# Soft cozy ears.
		var left_ear: PackedVector2Array = PackedVector2Array([
			head_c + Vector2(-rx * 0.85, -ry * 0.18),
			head_c + Vector2(-rx * 0.72, -ry * 1.32),
			head_c + Vector2(-rx * 0.14, -ry * 0.76),
		])
		var right_ear: PackedVector2Array = PackedVector2Array([
			head_c + Vector2(rx * 0.14, -ry * 0.76),
			head_c + Vector2(rx * 0.72, -ry * 1.32),
			head_c + Vector2(rx * 0.85, -ry * 0.18),
		])
		draw_colored_polygon(left_ear, _fur)
		draw_colored_polygon(right_ear, _fur)
		draw_polyline(_close_poly(left_ear), _ink, lw, true)
		draw_polyline(_close_poly(right_ear), _ink, lw, true)

		# Warm round head.
		var head_pts: PackedVector2Array = _ellipse_points(head_c, rx, ry, 28)
		draw_colored_polygon(head_pts, _fur)
		draw_polyline(_close_poly(head_pts), _ink, lw, true)

		# Rosy sleepy cheeks.
		var blush: Color = Color(_cheek.r, _cheek.g, _cheek.b, 0.52)
		draw_circle(head_c + Vector2(-rx * 0.54, ry * 0.22), rx * 0.17, blush)
		draw_circle(head_c + Vector2(rx * 0.54, ry * 0.22), rx * 0.17, blush)

		# Peaceful closed sleeping eyes.
		var eye_rx: float = rx * 0.22
		var eye_ry: float = ry * 0.17
		for side: float in [-1.0, 1.0]:
			var ec: Vector2 = head_c + Vector2(side * rx * 0.36, -ry * 0.04)
			var arc_pts: PackedVector2Array = PackedVector2Array()
			for i: int in range(9):
				var ang: float = lerpf(0.22, PI - 0.22, float(i) / 8.0)
				arc_pts.append(ec + Vector2(cos(ang) * eye_rx, sin(ang) * eye_ry))
			draw_polyline(arc_pts, _ink, lw * 0.9, true)

		# Tiny nose + happy sleepy :3 smile.
		draw_circle(head_c + Vector2(0.0, ry * 0.22), maxf(s * 0.025, 1.8), _cheek)
		var mouth_r: float = rx * 0.13
		var mouth_y: float = head_c.y + ry * 0.32
		for side: float in [-1.0, 1.0]:
			var mc: Vector2 = Vector2(head_c.x + side * mouth_r, mouth_y)
			var m_pts: PackedVector2Array = PackedVector2Array()
			for i: int in range(7):
				var ang: float = lerpf(0.2, PI - 0.2, float(i) / 6.0)
				m_pts.append(mc + Vector2(cos(ang) * mouth_r, sin(ang) * mouth_r * 0.7))
			draw_polyline(m_pts, _ink, lw * 0.72, true)

		# Two soft floating "z" letters drifting up-right.
		var font: Font = ThemeDB.fallback_font
		if font != null:
			var z1_size: int = maxi(14, int(round(s * 0.19)))
			var z2_size: int = maxi(11, int(round(s * 0.14)))
			draw_string(font, head_c + Vector2(rx * 0.78, -ry * 0.50), "z", HORIZONTAL_ALIGNMENT_LEFT, -1.0, z1_size, _z_col)
			draw_string(font, head_c + Vector2(rx * 1.18, -ry * 1.15), "z", HORIZONTAL_ALIGNMENT_LEFT, -1.0, z2_size, _z_col)

	func _ellipse_points(center: Vector2, rx: float, ry: float, segments: int) -> PackedVector2Array:
		var pts: PackedVector2Array = PackedVector2Array()
		pts.resize(segments)
		for i: int in range(segments):
			var ang: float = float(i) / float(segments) * TAU
			pts[i] = center + Vector2(cos(ang) * rx, sin(ang) * ry)
		return pts

	func _close_poly(pts: PackedVector2Array) -> PackedVector2Array:
		var closed: PackedVector2Array = pts.duplicate()
		if not closed.is_empty():
			closed.append(closed[0])
		return closed
