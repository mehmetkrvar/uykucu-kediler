class_name RoomOwnerCard
extends Control

## Day 13 (design 8.6): after a room finale, the room owner's one-sentence thank-you note on a small,
## slightly tilted paper card. Tap anywhere (or the close button / Android back) to continue.
## Art pack: the room's painted thank-you drawing (ArtAssets.thanks_prop) sits on the card's top-right corner
## like a sticker and sways gently while the card is open (still when reduce_motion is on).

signal closed

const CARD_WIDTH_RATIO := 0.82
const CARD_MAX_WIDTH := 600.0
const TILT_DEG := -2.5
const NOTE_FONT_SIZE := 38
const SIGN_FONT_SIZE := 28
const BUTTON_HEIGHT := 96.0
const FADE_SEC := 0.35
const PROP_MAX_SIDE := 176.0
const PROP_TILT_DEG := 7.0
const PROP_SWAY_DEG := 2.5
const PROP_SWAY_SEC := 1.8

var room_index: int = 0
var note_label: Label = null
var sign_label: Label = null
var close_button: Button = null

var _dim: ColorRect = null
var _card: Control = null
var _tween: Tween = null
var _sway_tween: Tween = null
var _prop: TextureRect = null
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
	_refresh_texts()
	_is_open = true
	visible = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	_layout_card()
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_kill_sway()
	var night: bool = _is_night()
	_apply_night(night)
	_update_prop(night)
	if is_inside_tree() and not _reduce_motion():
		modulate.a = 0.0
		_card.scale = Vector2(0.92, 0.92)
		_tween = create_tween().set_parallel(true)
		_tween.tween_property(self, "modulate:a", 1.0, FADE_SEC).set_trans(Tween.TRANS_SINE)
		_tween.tween_property(_card, "scale", Vector2.ONE, FADE_SEC).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_start_sway()
	else:
		modulate.a = 1.0
		_card.scale = Vector2.ONE


func close() -> void:
	if not _is_open:
		return
	_is_open = false
	_kill_sway()
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	closed.emit()


func _exit_tree() -> void:
	_kill_sway()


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

	# The room's painted thank-you drawing, pinned to the top-right corner (laid out in _layout_card).
	_prop = TextureRect.new()
	_prop.name = "ThanksProp"
	_prop.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_prop.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_prop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_prop.visible = false
	_card.add_child(_prop)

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
	_layout_prop()


func _layout_prop() -> void:
	if _prop == null or _prop.texture == null:
		return
	var tsz: Vector2 = _prop.texture.get_size()
	var side: float = clampf(_card.size.x * 0.30, 110.0, PROP_MAX_SIDE)
	var k: float = side / maxf(maxf(tsz.x, tsz.y), 1.0)
	var psz: Vector2 = tsz * k
	_prop.size = psz
	# Centre just inside the corner so it overlaps the paper's edge like a sticker, clear of the note.
	var centre: Vector2 = Vector2(_card.size.x - psz.x * 0.34, psz.y * 0.10 + 8.0)
	_prop.position = centre - psz * 0.5
	_prop.pivot_offset = psz * 0.5
	if _sway_tween == null or not _sway_tween.is_valid():
		_prop.rotation = deg_to_rad(PROP_TILT_DEG)


func _update_prop(night: bool) -> void:
	if _prop == null:
		return
	var tex: Texture2D = ArtAssets.thanks_prop(room_index)
	_prop.texture = tex
	_prop.visible = tex != null
	_prop.modulate = Color(0.90, 0.88, 0.97) if night else Color.WHITE
	if _card is _Paper:
		(_card as _Paper).show_heart = tex == null
	_layout_prop()


func _start_sway() -> void:
	if _prop == null or not _prop.visible or not is_inside_tree():
		return
	var lo: float = deg_to_rad(PROP_TILT_DEG - PROP_SWAY_DEG)
	var hi: float = deg_to_rad(PROP_TILT_DEG + PROP_SWAY_DEG)
	_prop.rotation = deg_to_rad(PROP_TILT_DEG)
	_sway_tween = create_tween().set_loops()
	_sway_tween.tween_property(_prop, "rotation", hi, PROP_SWAY_SEC * 0.5).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_sway_tween.tween_property(_prop, "rotation", lo, PROP_SWAY_SEC).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_sway_tween.tween_property(_prop, "rotation", deg_to_rad(PROP_TILT_DEG), PROP_SWAY_SEC * 0.5) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


func _kill_sway() -> void:
	if _sway_tween != null and _sway_tween.is_valid():
		_sway_tween.kill()
	_sway_tween = null
	if _prop != null:
		_prop.rotation = deg_to_rad(PROP_TILT_DEG)


func _apply_night(night: bool) -> void:
	if _dim != null:
		_dim.color = Color(0.04, 0.03, 0.10, 0.62) if night else Color(0.05, 0.03, 0.08, 0.45)
	if _card is _Paper:
		var paper: _Paper = _card as _Paper
		paper.night = night
		paper.queue_redraw()
	if note_label != null:
		note_label.add_theme_color_override("font_color", Color("#3E3149") if night else Color("#4A3B32"))
	if sign_label != null:
		sign_label.add_theme_color_override("font_color", Color("#7A6688") if night else Color("#8A6E5C"))
	if close_button != null:
		ArtAssets.style_primary_button(close_button, false)


func _is_night() -> bool:
	var pal: Node = get_node_or_null(^"/root/Palette") if is_inside_tree() else null
	if pal != null and pal.has_method("is_night"):
		return bool(pal.call("is_night"))
	return false


func _reduce_motion() -> bool:
	var sm: Node = get_node_or_null(^"/root/SaveManager") if is_inside_tree() else null
	if sm == null:
		return false
	var settings: Variant = sm.call("get_value", "settings", {})
	return settings is Dictionary and bool((settings as Dictionary).get("reduce_motion", false))


## Cream paper with faint ruled lines, a soft shadow and a little paw stamp in the corner.
class _Paper:
	extends Control

	var night: bool = false
	var show_heart: bool = true
	var _shadow_box: StyleBoxFlat = null
	var _paper_box: StyleBoxFlat = null

	func _draw() -> void:
		var r: Rect2 = Rect2(Vector2.ZERO, size)
		if _shadow_box == null:
			_shadow_box = StyleBoxFlat.new()
			_shadow_box.bg_color = Color(0, 0, 0, 0.0)
			_shadow_box.shadow_color = Color(0.1, 0.06, 0.03, 0.28)
			_shadow_box.shadow_size = 18
			_shadow_box.shadow_offset = Vector2(0, 8)
			_shadow_box.set_corner_radius_all(18)
			_paper_box = StyleBoxFlat.new()
			_paper_box.set_border_width_all(3)
			_paper_box.set_corner_radius_all(18)
		# By night the note is the same paper, lit by a warm lamp: a little deeper cream and rim.
		_paper_box.bg_color = Color("#F6E9D2") if night else Color("#FFF8EA")
		_paper_box.border_color = Color("#CDB79A") if night else Color("#E8D6BC")
		draw_style_box(_shadow_box, r)
		draw_style_box(_paper_box, r)
		var line_col: Color = Color("#E2D1B6") if night else Color("#E9DCC8")
		var y: float = 140.0
		while y < size.y - 140.0:
			draw_line(Vector2(36.0, y), Vector2(size.x - 36.0, y), line_col, 2.0)
			y += 46.0
		# Paw stamp (top-left) and a tiny heart (top-right).
		var paw_c: Vector2 = Vector2(64.0, 58.0)
		var ink: Color = Color("#E7A3A3")
		draw_circle(paw_c + Vector2(0, 8), 15.0, ink)
		for t: Vector2 in [Vector2(-16, -10), Vector2(-6, -20), Vector2(6, -20), Vector2(16, -10)]:
			draw_circle(paw_c + t, 6.5, ink)
		if not show_heart:
			return
		var hc: Vector2 = Vector2(size.x - 64.0, 56.0)
		draw_circle(hc + Vector2(-7, -4), 9.0, ink)
		draw_circle(hc + Vector2(7, -4), 9.0, ink)
		draw_colored_polygon(PackedVector2Array([hc + Vector2(-15.5, 0), hc + Vector2(15.5, 0), hc + Vector2(0, 17)]), ink)
