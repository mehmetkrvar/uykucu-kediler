class_name RoomOwnerCard
extends Control

## Day 13 (design 8.6): after a room finale, the room owner's one-sentence thank-you note on a small,
## slightly tilted paper card. Tap anywhere (or the close button / Android back) to continue.

signal closed

const ArtAssetsScript = preload("res://scripts/core/art_assets.gd")

const CARD_WIDTH_RATIO := 0.82
const CARD_MAX_WIDTH := 600.0
const TILT_DEG := -2.5
const NOTE_FONT_SIZE := 38
const SIGN_FONT_SIZE := 28
const BUTTON_HEIGHT := 96.0
const FADE_SEC := 0.35

var room_index: int = 0
var note_label: Label = null
var sign_label: Label = null
var close_button: Button = null

var _dim: ColorRect = null
var _card: Control = null
var _tween: Tween = null
var _is_open: bool = false


func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false


func is_open() -> bool:
	return _is_open


func open(index: int) -> void:
	room_index = clampi(index, 0, 23)
	_ensure_ui()
	if _card is _Paper:
		(_card as _Paper).room_index = room_index
		_card.queue_redraw()
	_refresh_texts()
	_is_open = true
	visible = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	_layout_card()
	if _tween != null and _tween.is_valid():
		_tween.kill()
	if is_inside_tree() and not _reduce_motion():
		modulate.a = 0.0
		_card.scale = Vector2(0.92, 0.92)
		_tween = create_tween().set_parallel(true)
		_tween.tween_property(self, "modulate:a", 1.0, FADE_SEC).set_trans(Tween.TRANS_SINE)
		_tween.tween_property(_card, "scale", Vector2.ONE, FADE_SEC).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	else:
		modulate.a = 1.0
		_card.scale = Vector2.ONE


func close() -> void:
	if not _is_open:
		return
	_is_open = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	closed.emit()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and note_label != null:
		_refresh_texts()
	elif what == NOTIFICATION_RESIZED and _card != null:
		_layout_card()
	elif what == NOTIFICATION_WM_GO_BACK_REQUEST and _is_open:
		close()


func _gui_input(event: InputEvent) -> void:
	if not _is_open:
		return
	var tap: bool = (event is InputEventScreenTouch and not (event as InputEventScreenTouch).pressed) \
			or (event is InputEventMouseButton and not (event as InputEventMouseButton).pressed)
	if tap:
		accept_event()
		close()


func _ensure_ui() -> void:
	if _card != null:
		return
	_dim = ColorRect.new()
	_dim.name = "Dim"
	_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dim.color = Color(0.05, 0.03, 0.08, 0.45)
	add_child(_dim)

	_card = _Paper.new()
	_card.name = "Card"
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_card)

	var box: VBoxContainer = VBoxContainer.new()
	box.name = "Box"
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	box.offset_left = 44.0
	box.offset_right = -44.0
	box.offset_top = 96.0
	box.offset_bottom = -32.0
	box.add_theme_constant_override("separation", 18)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.add_child(box)

	note_label = Label.new()
	note_label.name = "Note"
	note_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	note_label.add_theme_font_size_override("font_size", NOTE_FONT_SIZE)
	note_label.add_theme_color_override("font_color", Color("#4A3B32"))
	note_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(note_label)

	sign_label = Label.new()
	sign_label.name = "Sign"
	sign_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	sign_label.add_theme_font_size_override("font_size", SIGN_FONT_SIZE)
	sign_label.add_theme_color_override("font_color", Color("#8A6E5C"))
	sign_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(sign_label)

	var spacer: Control = Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(spacer)

	close_button = Button.new()
	close_button.name = "CloseButton"
	close_button.custom_minimum_size = Vector2(0.0, BUTTON_HEIGHT)
	close_button.add_theme_font_size_override("font_size", 32)
	ArtAssetsScript.apply_button_icon(close_button, ArtAssetsScript.icon("close_x"), 24, 8)
	ArtAssetsScript.style_primary_button(close_button, false, 24.0, 16.0, 30)
	close_button.pressed.connect(close)
	box.add_child(close_button)


func _refresh_texts() -> void:
	if note_label == null:
		return
	note_label.text = "“%s”" % tr("OWNER_%d" % (room_index + 1))
	sign_label.text = "— " + tr("ROOM_%d" % (room_index + 1))
	close_button.text = tr("CLOSE")


func _layout_card() -> void:
	if _card == null:
		return
	var w: float = minf(size.x * CARD_WIDTH_RATIO, CARD_MAX_WIDTH)
	var h: float = clampf(size.y * 0.46, 420.0, 640.0)
	_card.size = Vector2(w, h)
	_card.position = (size - _card.size) * 0.5
	_card.pivot_offset = _card.size * 0.5
	_card.rotation = deg_to_rad(TILT_DEG)


func _reduce_motion() -> bool:
	var sm: Node = get_node_or_null(^"/root/SaveManager")
	if sm == null:
		return false
	var settings: Variant = sm.call("get_value", "settings", {})
	return settings is Dictionary and bool((settings as Dictionary).get("reduce_motion", false))


## Cream paper with faint ruled lines, a soft shadow and the room's illustrated thank-you prop.
class _Paper:
	extends Control

	var room_index: int = 0

	func _draw() -> void:
		var r: Rect2 = Rect2(Vector2.ZERO, size)
		var shadow: StyleBoxFlat = StyleBoxFlat.new()
		shadow.bg_color = Color(0, 0, 0, 0.0)
		shadow.shadow_color = Color(0.1, 0.06, 0.03, 0.28)
		shadow.shadow_size = 18
		shadow.shadow_offset = Vector2(0, 8)
		shadow.set_corner_radius_all(18)
		draw_style_box(shadow, r)
		var paper: StyleBoxFlat = StyleBoxFlat.new()
		paper.bg_color = Color("#FFF8EA")
		paper.border_color = Color("#E8D6BC")
		paper.set_border_width_all(3)
		paper.set_corner_radius_all(18)
		draw_style_box(paper, r)
		var line_col: Color = Color("#E9DCC8")
		var y: float = 140.0
		while y < size.y - 140.0:
			draw_line(Vector2(36.0, y), Vector2(size.x - 36.0, y), line_col, 2.0)
			y += 46.0
		var prop_tex: Texture2D = ArtAssetsScript.thanks_prop(room_index)
		if prop_tex != null:
			ArtAssetsScript.draw_contain(self, prop_tex, Rect2(Vector2(28.0, 20.0), Vector2(76.0, 76.0)), Color.WHITE)
		var heart_tex: Texture2D = ArtAssetsScript.icon("heart")
		if heart_tex != null:
			ArtAssetsScript.draw_contain(self, heart_tex, Rect2(Vector2(size.x - 86.0, 30.0), Vector2(46.0, 46.0)), Color(1.0, 1.0, 1.0, 0.85))
		var door_tex: Texture2D = ArtAssetsScript.kit("doorway")
		if door_tex != null:
			ArtAssetsScript.draw_contain(self, door_tex, Rect2(Vector2(24.0, size.y - 168.0), Vector2(48.0, 64.0)), Color(1.0, 1.0, 1.0, 0.72))
