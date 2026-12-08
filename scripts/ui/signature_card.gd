class_name SignatureCard
extends Control

## Day 16 (design 8.1, 8.6, EK B): after a room finale (and the owner's thank-you card) a paper card
## flips over and reveals the room's signature cat, sleeping, with its name and "A new friend joins
## your album!". Tap / button / Android back: the card shrinks and flies to the top-right corner (the
## album), then `closed` is emitted. reduce_motion: no flip, no flight, plain fades.

const PaletteScript = preload("res://scripts/autoload/palette.gd")
const CatDataScript = preload("res://scripts/core/cat_data.gd")
const CatViewScript = preload("res://scripts/board/cat_view.gd")
const SignatureCatsScript = preload("res://scripts/core/signature_cats.gd")
const CatCatalogScript = preload("res://scripts/core/cat_catalog.gd")
const THEME_PATH: String = "res://ui/theme/main_theme.tres"

signal closed

const CARD_WIDTH_RATIO: float = 0.80
const CARD_MAX_WIDTH: float = 560.0
const TILT_DEG: float = 2.0
const NAME_FONT_SIZE: int = 44
const LINE_FONT_SIZE: int = 28
const BUTTON_FONT_SIZE: int = 32
const BUTTON_HEIGHT: float = 96.0
const BUTTON_CORNER_RADIUS: int = 28
const APPEAR_SEC: float = 0.28
const FLIP_HALF_SEC: float = 0.22
const FLIGHT_SEC: float = 0.48
const FADE_SEC: float = 0.28
const CORNER_MARGIN: float = 72.0
const TAP_GUARD_MS: int = 600

var room_index: int = 0
## Day 20: catalog cat id when opened via open_cat(); empty for room-based open().
var cat_id: String = ""
var cat_view: CatViewScript = null
var rarity_label: Label = null
var name_label: Label = null
var line_label: Label = null
var close_button: Button = null

var _dim: ColorRect = null
var _card: _Face = null
var _front: VBoxContainer = null
var _cat_holder: Control = null
var _portrait: _PortraitView = null
var _tween: Tween = null
var _is_open: bool = false
var _closing: bool = false
var _face_shown: bool = false
var _opened_msec: int = 0


func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if theme == null and ResourceLoader.exists(THEME_PATH):
		theme = load(THEME_PATH) as Theme
	var palette_node: Node = _get_palette()
	if palette_node != null and palette_node.has_signal("theme_changed"):
		if not palette_node.is_connected("theme_changed", _on_theme_changed):
			palette_node.connect("theme_changed", _on_theme_changed)


func _exit_tree() -> void:
	_kill_tween()
	if _portrait != null:
		_portrait.set_active(false)
	var palette_node: Node = _get_palette()
	if palette_node != null and palette_node.has_signal("theme_changed"):
		if palette_node.is_connected("theme_changed", _on_theme_changed):
			palette_node.disconnect("theme_changed", _on_theme_changed)


func is_open() -> bool:
	return _is_open


## True while the card is shrinking away (flight or fade) after close().
func is_closing() -> bool:
	return _closing


## True once the card shows the cat side (after the flip, at once under reduce_motion).
func is_face_shown() -> bool:
	return _face_shown


func is_animating() -> bool:
	return _tween != null and _tween.is_valid() and _tween.is_running()


func open(index: int) -> void:
	cat_id = ""
	room_index = posmod(index, Rooms.ROOM_COUNT)
	_open_common()


## Day 20: opens the reveal card for any CatCatalog entry (Common, Rare, Legendary or Secret).
func open_cat(id: String) -> void:
	if not CatCatalogScript.has_cat(id):
		return
	cat_id = id
	var entry: Dictionary = CatCatalogScript.get_cat(id)
	var r_idx: int = int(entry.get("room_index", -1))
	room_index = r_idx if r_idx >= 0 else 0
	_open_common()


func _open_common() -> void:
	_ensure_ui()
	_kill_tween()
	_refresh_texts()
	_apply_palette()
	_is_open = true
	_closing = false
	visible = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	_opened_msec = Time.get_ticks_msec()
	_layout_card()
	_card.scale = Vector2.ONE
	if not is_inside_tree() or _reduce_motion():
		_show_face(true)
		if is_inside_tree():
			modulate.a = 0.0
			_tween = create_tween()
			_tween.tween_property(self, "modulate:a", 1.0, FADE_SEC).set_trans(Tween.TRANS_SINE)
		else:
			modulate.a = 1.0
		return
	# Back side first, pop in, then flip over (scale.x 1 -> 0, swap faces, 0 -> 1).
	_show_face(false)
	modulate.a = 0.0
	_card.scale = Vector2(0.9, 0.9)
	_tween = create_tween()
	_tween.set_parallel(true)
	_tween.tween_property(self, "modulate:a", 1.0, APPEAR_SEC).set_trans(Tween.TRANS_SINE)
	_tween.tween_property(_card, "scale", Vector2.ONE, APPEAR_SEC) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_tween.chain().tween_interval(0.12)
	_tween.chain().tween_property(_card, "scale:x", 0.0, FLIP_HALF_SEC) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	_tween.chain().tween_callback(_on_flip_middle)
	_tween.chain().tween_property(_card, "scale:x", 1.0, FLIP_HALF_SEC) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## Shrinks the card into the top-right corner (reduce_motion: fades), then emits `closed`.
func close() -> void:
	if not _is_open or _closing:
		return
	_closing = true
	_kill_tween()
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if not is_inside_tree():
		_finish_close()
		return
	if _reduce_motion():
		_tween = create_tween()
		_tween.tween_property(self, "modulate:a", 0.0, FADE_SEC).set_trans(Tween.TRANS_SINE)
		_tween.tween_callback(_finish_close)
		return
	if not _face_shown:
		_show_face(true)
	_card.scale = Vector2(maxf(_card.scale.x, 0.01), _card.scale.y)
	var target_center: Vector2 = Vector2(size.x - CORNER_MARGIN, CORNER_MARGIN + _safe_top())
	var end_scale: float = 0.1
	var target_pos: Vector2 = target_center - _card.size * 0.5
	_tween = create_tween()
	_tween.set_parallel(true)
	_tween.tween_property(_card, "scale", Vector2(end_scale, end_scale), FLIGHT_SEC) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_tween.tween_property(_card, "position", target_pos, FLIGHT_SEC) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	_tween.tween_property(_card, "rotation", deg_to_rad(TILT_DEG + 24.0), FLIGHT_SEC) \
		.set_trans(Tween.TRANS_SINE)
	if _dim != null:
		_tween.tween_property(_dim, "modulate:a", 0.0, FLIGHT_SEC).set_trans(Tween.TRANS_SINE)
	_tween.chain().tween_property(_card, "modulate:a", 0.0, 0.08)
	_tween.chain().tween_callback(_finish_close)


func _finish_close() -> void:
	_tween = null
	_is_open = false
	_closing = false
	visible = false
	modulate.a = 1.0
	if _portrait != null:
		_portrait.set_active(false)
	if _dim != null:
		_dim.modulate.a = 1.0
	if _card != null:
		_card.modulate.a = 1.0
		_card.scale = Vector2.ONE
		_layout_card()
	closed.emit()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and name_label != null:
		_refresh_texts()
	elif what == NOTIFICATION_RESIZED and _card != null and not _closing:
		_layout_card()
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


func _gui_input(event: InputEvent) -> void:
	if not _is_open:
		return
	var tap: bool = (event is InputEventScreenTouch and not (event as InputEventScreenTouch).pressed) \
			or (event is InputEventMouseButton and not (event as InputEventMouseButton).pressed \
				and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT)
	if tap:
		accept_event()
		if Time.get_ticks_msec() - _opened_msec >= TAP_GUARD_MS:
			close()


func _on_close_pressed() -> void:
	_play_sfx(&"ui_tap")
	close()


func _on_flip_middle() -> void:
	_show_face(true)
	_play_sfx(&"cat_unlock")


func _show_face(face: bool) -> void:
	_face_shown = face
	if _card != null:
		_card.show_back = not face
		_card.queue_redraw()
	if _front != null:
		_front.visible = face
	if _portrait != null:
		_portrait.set_active(face and _is_open and not _closing and _portrait.visible, _reduce_motion())


func _ensure_ui() -> void:
	if _card != null:
		return
	_dim = ColorRect.new()
	_dim.name = "Dim"
	_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_dim)

	_card = _Face.new()
	_card.name = "Card"
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.load_art()
	add_child(_card)

	_front = VBoxContainer.new()
	_front.name = "Front"
	_front.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_front.offset_left = 36.0
	_front.offset_right = -36.0
	_front.offset_top = 40.0
	_front.offset_bottom = -32.0
	_front.add_theme_constant_override("separation", 12)
	_front.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.add_child(_front)

	_cat_holder = Control.new()
	_cat_holder.name = "CatHolder"
	_cat_holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_cat_holder.custom_minimum_size = Vector2(0.0, 220.0)
	_cat_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cat_holder.resized.connect(_layout_cat)
	_front.add_child(_cat_holder)

	var c: CatDataScript = CatDataScript.new()
	c.kind = CatDataScript.Kind.NORMAL
	c.number = 1
	cat_view = CatViewScript.new()
	cat_view.name = "SignatureCat"
	cat_view.show_badge = false
	cat_view.setup(c)
	cat_view.set_state(CatViewScript.State.SLEEPING)
	_cat_holder.add_child(cat_view)

	_portrait = _PortraitView.new()
	_portrait.name = "AlbumPortrait"
	_portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_portrait.visible = false
	_portrait.load_art()
	_cat_holder.add_child(_portrait)

	rarity_label = Label.new()
	rarity_label.name = "RarityLabel"
	rarity_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rarity_label.add_theme_font_size_override("font_size", 22)
	rarity_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rarity_label.visible = false
	_front.add_child(rarity_label)

	name_label = Label.new()
	name_label.name = "NameLabel"
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	name_label.add_theme_font_size_override("font_size", NAME_FONT_SIZE)
	name_label.add_theme_constant_override("outline_size", 2)
	name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_front.add_child(name_label)

	line_label = Label.new()
	line_label.name = "LineLabel"
	line_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	line_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	line_label.add_theme_font_size_override("font_size", LINE_FONT_SIZE)
	line_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_front.add_child(line_label)

	close_button = Button.new()
	close_button.name = "CloseButton"
	close_button.custom_minimum_size = Vector2(0.0, BUTTON_HEIGHT)
	close_button.add_theme_font_size_override("font_size", BUTTON_FONT_SIZE)
	close_button.pressed.connect(_on_close_pressed)
	_front.add_child(close_button)


func _layout_card() -> void:
	if _card == null:
		return
	var avail: Vector2 = size if (size.x > 0.0 and size.y > 0.0) else Vector2(720.0, 1280.0)
	var w: float = minf(avail.x * CARD_WIDTH_RATIO, CARD_MAX_WIDTH)
	var h: float = clampf(avail.y * 0.52, 560.0, 720.0)
	h = minf(h, avail.y - 48.0)
	_card.size = Vector2(w, h)
	_card.position = (avail - _card.size) * 0.5
	_card.pivot_offset = _card.size * 0.5
	_card.rotation = deg_to_rad(TILT_DEG)
	_layout_cat()


func _layout_cat() -> void:
	if cat_view == null or _cat_holder == null:
		return
	var hs: Vector2 = _cat_holder.size
	var side: float = minf(hs.x * 0.72, hs.y)
	if side <= 0.0:
		side = 220.0
	cat_view.size = Vector2(side, side)
	cat_view.position = Vector2((hs.x - side) * 0.5, maxf(hs.y - side, 0.0) * 0.5)
	if _portrait != null:
		var pw: float = maxf(hs.x, side)
		var ph: float = maxf(hs.y, side)
		_portrait.position = Vector2.ZERO
		_portrait.size = Vector2(pw, ph)
		_portrait.queue_redraw()


func _refresh_texts() -> void:
	if name_label == null:
		return
	var is_legendary: bool = false
	if not cat_id.is_empty() and CatCatalogScript.has_cat(cat_id):
		var entry: Dictionary = CatCatalogScript.get_cat(cat_id)
		name_label.text = tr(str(entry["name_key"]))
		if rarity_label != null:
			rarity_label.text = tr(CatCatalogScript.rarity_key(int(entry["rarity"])))
			rarity_label.visible = true
		is_legendary = int(entry["rarity"]) == CatCatalogScript.Rarity.LEGENDARY
		if cat_view != null:
			cat_view.signature_room = -1
			cat_view.custom_look = CatCatalogScript.look(cat_id, false)
			cat_view.golden_aura = is_legendary
	else:
		name_label.text = tr(SignatureCatsScript.name_key(room_index))
		if rarity_label != null:
			rarity_label.visible = false
		if cat_view != null:
			cat_view.custom_look = {}
			cat_view.golden_aura = false
			cat_view.signature_room = room_index
	_sync_portrait(is_legendary)
	line_label.text = tr("SIG_NEW_FRIEND")
	close_button.text = tr("CLOSE")


func _sync_portrait(is_legendary: bool) -> void:
	if _portrait == null or cat_view == null:
		return
	var album_id: String = cat_id if not cat_id.is_empty() else CatCatalogScript.rare_id_for_room(room_index)
	var portrait_tex: Texture2D = ArtAssets.album_cat(album_id) if not album_id.is_empty() else null
	if portrait_tex != null:
		var sleeping: bool = cat_view.state == CatViewScript.State.SLEEPING
		_portrait.configure(portrait_tex, sleeping, is_legendary)
		_portrait.visible = true
		cat_view.visible = false
		_portrait.set_active(_face_shown and _is_open and not _closing, _reduce_motion())
	else:
		_portrait.set_active(false, _reduce_motion())
		_portrait.visible = false
		cat_view.visible = true


func _apply_palette() -> void:
	if _card == null:
		return
	var is_night: bool = _is_night_mode()
	var bg_col: Color = _palette_color("bg")
	var text_col: Color = _palette_color("text")
	var grid_col: Color = _palette_color("grid")
	var positive_col: Color = _palette_color("positive")
	var lamp_col: Color = PaletteScript.NIGHT["lamp"] as Color
	if is_night:
		var night_dim: Color = bg_col.darkened(0.55)
		_dim.color = Color(night_dim.r, night_dim.g, night_dim.b, 0.68)
	else:
		_dim.color = Color(text_col.r, text_col.g, text_col.b, 0.46)

	_card.paper = bg_col.lerp(grid_col, 0.35) if is_night else bg_col.lightened(0.25)
	_card.border = grid_col.lightened(0.16) if is_night else grid_col.darkened(0.08)
	_card.ink = text_col
	_card.back_fill = _palette_blanket_color(2)
	_card.back_ink = _palette_blanket_color(2).lightened(0.35)
	_card.star = lamp_col
	_card.shadow = Color(0.0, 0.0, 0.0, 0.36) if is_night else Color(text_col.r, text_col.g, text_col.b, 0.22)
	_card.is_night = is_night
	_card.sync_styleboxes()
	_card.queue_redraw()
	if _portrait != null:
		_portrait.apply_theme(is_night, text_col, lamp_col)

	if rarity_label != null:
		rarity_label.add_theme_color_override("font_color", Color(text_col.r, text_col.g, text_col.b, 0.72))
	name_label.add_theme_color_override("font_color", text_col)
	name_label.add_theme_color_override("font_outline_color", Color(text_col.r, text_col.g, text_col.b, 0.40))
	line_label.add_theme_color_override("font_color", Color(text_col.r, text_col.g, text_col.b, 0.86))

	var btn_text: Color = bg_col if is_night else text_col
	var shadow_col: Color = Color(text_col.r, text_col.g, text_col.b, 0.16)
	var normal_box: StyleBoxFlat = _make_box(positive_col, positive_col.darkened(0.12), shadow_col, 8)
	var pressed_box: StyleBoxFlat = _make_box(positive_col.darkened(0.08), positive_col.darkened(0.2), shadow_col, 3)
	close_button.add_theme_stylebox_override("normal", normal_box)
	close_button.add_theme_stylebox_override("hover", normal_box)
	close_button.add_theme_stylebox_override("pressed", pressed_box)
	close_button.add_theme_stylebox_override("hover_pressed", pressed_box)
	close_button.add_theme_color_override("font_color", btn_text)
	close_button.add_theme_color_override("font_hover_color", btn_text)
	close_button.add_theme_color_override("font_pressed_color", btn_text.darkened(0.1))
	close_button.add_theme_color_override("font_hover_pressed_color", btn_text.darkened(0.1))
	close_button.add_theme_color_override("font_focus_color", btn_text)


func _make_box(fill: Color, border: Color, shadow: Color, shadow_size: int) -> StyleBoxFlat:
	var box: StyleBoxFlat = StyleBoxFlat.new()
	box.bg_color = fill
	box.set_corner_radius_all(BUTTON_CORNER_RADIUS)
	box.corner_detail = 12
	box.anti_aliasing = true
	box.set_border_width_all(2)
	box.border_color = border
	box.shadow_color = shadow
	box.shadow_size = shadow_size
	box.shadow_offset = Vector2(0.0, 4.0)
	box.content_margin_left = 24.0
	box.content_margin_right = 24.0
	box.content_margin_top = 18.0
	box.content_margin_bottom = 18.0
	return box


func _on_theme_changed(_is_night: bool) -> void:
	_apply_palette()


func _kill_tween() -> void:
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_tween = null


func _safe_top() -> float:
	var vp: Viewport = get_viewport()
	if vp == null or DisplayServer.get_name() == "headless":
		return 0.0
	var safe: Rect2i = DisplayServer.get_display_safe_area()
	var screen: Vector2i = DisplayServer.screen_get_size()
	if screen.y <= 0 or size.y <= 0.0:
		return 0.0
	return float(safe.position.y) * size.y / float(screen.y)


func _reduce_motion() -> bool:
	var sm: Node = get_node_or_null(^"/root/SaveManager") if is_inside_tree() else null
	if sm != null and sm.has_method("get_value"):
		return bool(sm.call("get_value", "settings.reduce_motion", false))
	return false


func _get_palette() -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null(^"/root/Palette")


func _play_sfx(id: StringName) -> void:
	if not is_inside_tree():
		return
	var audio: Node = get_node_or_null(^"/root/Audio")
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
		return day_dict[key] as Color
	var night_dict: Dictionary = PaletteScript.NIGHT
	if night_dict.has(key):
		return night_dict[key] as Color
	return Color.WHITE


func _palette_blanket_color(index: int) -> Color:
	var palette_node: Node = _get_palette()
	if palette_node != null and palette_node.has_method("blanket_color"):
		var col: Variant = palette_node.call("blanket_color", index)
		if col is Color:
			return col as Color
	return PaletteScript.BLANKETS[posmod(index, PaletteScript.BLANKETS.size())]


## Painted album cat portrait with gentle bottom-center breathing and drifting Zzz sprites when asleep.
class _PortraitView:
	extends Control

	const BREATH_PERIOD: float = 3.2

	var _tex: Texture2D = null
	var _zzz_1: Texture2D = null
	var _zzz_2: Texture2D = null
	var _halo_tex: Texture2D = null
	var _sleeping: bool = true
	var _golden: bool = false
	var _active: bool = false
	var _reduce_motion: bool = false
	var _is_night: bool = false
	var _ink: Color = Color("#4A3B32")
	var _lamp: Color = Color("#FFD98E")
	var _time: float = 0.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_process(false)

	func load_art() -> void:
		_zzz_1 = ArtAssets.vfx("zzz_1")
		_zzz_2 = ArtAssets.vfx("zzz_2")
		_halo_tex = ArtAssets.vfx("lamp_halo")

	func configure(tex: Texture2D, sleeping: bool, golden: bool) -> void:
		_tex = tex
		_sleeping = sleeping
		_golden = golden
		queue_redraw()

	func apply_theme(night: bool, ink_col: Color, lamp_col: Color) -> void:
		_is_night = night
		_ink = ink_col
		_lamp = lamp_col
		queue_redraw()

	func set_active(on: bool, reduced: bool = false) -> void:
		_active = on
		_reduce_motion = reduced
		if not on:
			_time = 0.0
		set_process(_active and not _reduce_motion and _tex != null)
		queue_redraw()

	func _process(delta: float) -> void:
		if not _active or _reduce_motion or not visible:
			set_process(false)
			return
		_time += maxf(delta, 0.0)
		queue_redraw()

	func _draw() -> void:
		if _tex == null or size.x < 16.0 or size.y < 16.0:
			return
		var pad_top: float = 12.0
		var pad_bot: float = 6.0
		var avail_h: float = maxf(size.y - pad_top - pad_bot, 40.0)
		var avail_w: float = maxf(size.x - 16.0, 40.0)
		var side: float = minf(avail_w, avail_h)
		var base_rect: Rect2 = Rect2(
			Vector2((size.x - side) * 0.5, pad_top + (avail_h - side) * 0.5),
			Vector2(side, side)
		)
		var center: Vector2 = base_rect.get_center()

		if _golden:
			var glow_r: float = side * 0.64
			var pulse: float = (1.0 + 0.06 * sin(_time * 2.2)) if (_active and not _reduce_motion) else 1.0
			if _halo_tex != null:
				var hr: float = glow_r * pulse
				ArtAssets.draw_contain(
					self,
					_halo_tex,
					Rect2(center - Vector2(hr, hr), Vector2(hr * 2.0, hr * 2.0)),
					Color(1.0, 0.92, 0.62, 0.55 if _is_night else 0.45)
				)
			else:
				draw_circle(center, glow_r * 0.85 * pulse, Color(_lamp.r, _lamp.g, _lamp.b, 0.24))

		# Soft drop shadow under the portrait card.
		var sh_col: Color = Color(0.04, 0.02, 0.10, 0.34) if _is_night else Color(0.29, 0.23, 0.20, 0.16)
		UiDraw.draw_soft_shadow(self, base_rect.grow(-side * 0.06), side * 0.14, sh_col, Vector2(0.0, 6.0))

		# Gentle bottom-centered breathing scale on the painted portrait.
		var breath: float = 0.0
		if _active and not _reduce_motion:
			breath = sin(_time * (TAU / BREATH_PERIOD))
		var sx: float = 1.0 - breath * 0.012
		var sy: float = 1.0 + breath * 0.024
		var pivot: Vector2 = Vector2(center.x, base_rect.end.y - side * 0.08)
		var local_rect: Rect2 = Rect2(base_rect.position - pivot, base_rect.size)
		draw_set_transform(pivot, 0.0, Vector2(sx, sy))
		ArtAssets.draw_contain(self, _tex, local_rect, Color.WHITE)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

		# Drifting Zzz sprites when the cat is shown asleep.
		if _sleeping:
			var origin: Vector2 = Vector2(base_rect.end.x - side * 0.14, base_rect.position.y + side * 0.18)
			var z_tint: Color = Color(1.0, 0.96, 0.86, 1.0) if _is_night else _ink
			for k: int in range(2):
				var t: float = fmod(_time * 0.28 + float(k) * 0.5, 1.0) if (_active and not _reduce_motion) else (0.32 + float(k) * 0.36)
				var zp: Vector2 = origin + Vector2(side * 0.14 * t + sin(t * TAU) * 4.0, -side * 0.24 * t)
				var fade: float = sin(t * PI) if (_active and not _reduce_motion) else (0.85 - float(k) * 0.25)
				var z_tex: Texture2D = _zzz_1 if (k == 0 and _zzz_1 != null) else (_zzz_2 if _zzz_2 != null else _zzz_1)
				if z_tex != null:
					var zw: float = side * lerpf(0.18, 0.28, t)
					var zh: float = zw * 0.68
					var zr: Rect2 = Rect2(zp - Vector2(zw, zh) * 0.5, Vector2(zw, zh))
					var mod: Color = Color(1.0, 0.97, 0.90, 0.90 * fade) if _is_night else Color(0.95, 0.86, 0.72, 0.92 * fade)
					ArtAssets.draw_contain(self, z_tex, zr, mod)
				else:
					UiDraw.draw_z(self, zp, side * lerpf(0.06, 0.09, t), Color(z_tint.r, z_tint.g, z_tint.b, 0.70 * fade), 2.2)


## Paper card. Front: cream paper with a soft glow behind the cat and a little star in each top
## corner. Back: a lavender blanket pattern with paw prints and a moon, like an album card's back.
class _Face:
	extends Control

	var show_back: bool = true
	var is_night: bool = false
	var paper: Color = Color("#FFF6EC")
	var border: Color = Color("#F3E3CC")
	var ink: Color = Color("#4A3B32")
	var back_fill: Color = Color("#CDB4F6")
	var back_ink: Color = Color("#E6DAFB")
	var star: Color = Color("#FFD98E")
	var shadow: Color = Color(0.29, 0.23, 0.2, 0.22)

	var _star_tex: Texture2D = null
	var _glow_tex: Texture2D = null
	var _shadow_box: StyleBoxFlat = null
	var _front_box: StyleBoxFlat = null
	var _back_box: StyleBoxFlat = null

	func load_art() -> void:
		_star_tex = ArtAssets.vfx("gold_star")
		_glow_tex = ArtAssets.vfx("lamp_halo")
		sync_styleboxes()

	func sync_styleboxes() -> void:
		if _shadow_box == null:
			_shadow_box = StyleBoxFlat.new()
			_shadow_box.bg_color = Color(0.0, 0.0, 0.0, 0.0)
			_shadow_box.shadow_size = 18
			_shadow_box.shadow_offset = Vector2(0.0, 8.0)
			_shadow_box.set_corner_radius_all(24)
		_shadow_box.shadow_color = shadow

		if _front_box == null:
			_front_box = StyleBoxFlat.new()
			_front_box.set_corner_radius_all(24)
			_front_box.corner_detail = 12
			_front_box.anti_aliasing = true
			_front_box.set_border_width_all(3)
		_front_box.bg_color = paper
		_front_box.border_color = border

		if _back_box == null:
			_back_box = StyleBoxFlat.new()
			_back_box.set_corner_radius_all(24)
			_back_box.corner_detail = 12
			_back_box.anti_aliasing = true
			_back_box.set_border_width_all(3)
		_back_box.bg_color = back_fill
		_back_box.border_color = border

	func _draw() -> void:
		if _shadow_box == null:
			sync_styleboxes()
		var r: Rect2 = Rect2(Vector2.ZERO, size)
		draw_style_box(_shadow_box, r)
		if show_back:
			draw_style_box(_back_box, r)
			_draw_back()
		else:
			draw_style_box(_front_box, r)
			_draw_front()

	func _draw_front() -> void:
		var glow_c: Vector2 = Vector2(size.x * 0.5, size.y * 0.30)
		var glow_r: float = minf(size.x, size.y) * 0.30
		if _glow_tex != null:
			var hr: float = glow_r * 1.15
			ArtAssets.draw_contain(
				self,
				_glow_tex,
				Rect2(glow_c - Vector2(hr, hr), Vector2(hr * 2.0, hr * 2.0)),
				Color(1.0, 0.96, 0.84, 0.30 if is_night else 0.38)
			)
		else:
			for i: int in range(4):
				var f: float = 1.0 - float(i) * 0.22
				draw_circle(glow_c, glow_r * f, Color(star.r, star.g, star.b, 0.10))
		for corner: Vector2 in [Vector2(40.0, 40.0), Vector2(size.x - 40.0, 40.0)]:
			if _star_tex != null:
				var sr: Rect2 = Rect2(corner - Vector2(15.0, 15.0), Vector2(30.0, 30.0))
				ArtAssets.draw_contain(self, _star_tex, sr, Color.WHITE)
			else:
				_draw_star(corner, 13.0, star, ink)

	func _draw_back() -> void:
		var inner: Rect2 = Rect2(Vector2(18.0, 18.0), size - Vector2(36.0, 36.0))
		draw_rect(inner, back_ink, false, 3.0)
		var step: float = 92.0
		var row: int = 0
		var y: float = inner.position.y + 46.0
		while y < inner.end.y - 20.0:
			var x: float = inner.position.x + (46.0 if row % 2 == 0 else 92.0)
			while x < inner.end.x - 20.0:
				_draw_paw(Vector2(x, y), 10.0, back_ink)
				x += step
			y += step * 0.8
			row += 1
		var mc: Vector2 = size * 0.5
		var mr: float = minf(size.x, size.y) * 0.16
		draw_circle(mc, mr + 10.0, back_fill)
		draw_circle(mc, mr, star)
		draw_circle(mc + Vector2(mr * 0.42, -mr * 0.28), mr * 0.86, back_fill)
		draw_arc(mc, mr + 10.0, 0.0, TAU, 40, back_ink, 3.0, true)

	func _draw_paw(c: Vector2, r: float, col: Color) -> void:
		draw_circle(c + Vector2(0.0, r * 0.5), r, col)
		for t: Vector2 in [Vector2(-1.05, -0.6), Vector2(-0.38, -1.2), Vector2(0.38, -1.2), Vector2(1.05, -0.6)]:
			draw_circle(c + t * r, r * 0.42, col)

	func _draw_star(c: Vector2, r: float, fill: Color, line: Color) -> void:
		var pts: PackedVector2Array = PackedVector2Array()
		for i: int in range(10):
			var ang: float = float(i) * PI / 5.0 - PI * 0.5
			var rad: float = r if i % 2 == 0 else r * 0.45
			pts.append(c + Vector2(cos(ang), sin(ang)) * rad)
		draw_colored_polygon(pts, fill)
		pts.append(pts[0])
		draw_polyline(pts, Color(line.r, line.g, line.b, 0.5), 2.0, true)
