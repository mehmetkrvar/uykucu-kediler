class_name RuleTip
extends Control

## Day 15 (design 5.13): soft rounded speech bubble reminding a cat's rule in
## one sentence when long-pressed. Palette day/night aware, autowraps up to
## 80% of screen width, stays inside the safe screen area with a 16 px margin,
## appears above the cat (or below when there is no room), fades in quickly
## (instant with reduce_motion), and uses MOUSE_FILTER_IGNORE so it never eats
## input.

const PaletteScript = preload("res://scripts/autoload/palette.gd")

const FONT_SIZE: int = 26
const H_PADDING: float = 22.0
const V_PADDING: float = 14.0
const MIN_BUBBLE_WIDTH: float = 120.0
const SCREEN_MARGIN: float = 16.0
const MAX_WIDTH_RATIO: float = 0.80
const CORNER_RADIUS: float = 22.0
const TAIL_HEIGHT: float = 12.0
const TAIL_HALF_WIDTH: float = 12.0
const ANCHOR_GAP: float = 10.0
const SHADOW_OFFSET: float = 4.0
const SPEAKER_SIZE: float = 44.0
const SPEAKER_GAP: float = 10.0
const MIN_BUBBLE_FOR_SPEAKER: float = 220.0
const SPEAKER_BOB_AMP: float = 1.8
const SPEAKER_BOB_PERIOD: float = 2.4
const FADE_IN_SEC: float = 0.14
const FALLBACK_SCREEN_SIZE: Vector2 = Vector2(720.0, 1280.0)

var _cat: CatData = null
var _anchor_global: Rect2 = Rect2()
var _text: String = ""
var _showing: bool = false
var _bubble_rect: Rect2 = Rect2()
var _tail_on_bottom: bool = true
var _tail_cx: float = 0.0
var _paragraph: TextParagraph = TextParagraph.new()
var _fade_tween: Tween = null
var _pamuk_tex: Texture2D = null
var _art_loaded: bool = false
var _show_speaker: bool = false
var _bob_time: float = 0.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false
	set_process(false)
	_paragraph.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_paragraph.break_flags = TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE
	_paragraph.max_lines_visible = -1
	_paragraph.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ensure_art()
	if not resized.is_connected(_on_resized):
		resized.connect(_on_resized)
	var palette_node: Node = _get_palette()
	if palette_node != null and palette_node.has_signal("theme_changed"):
		if not palette_node.theme_changed.is_connected(_on_theme_changed):
			palette_node.theme_changed.connect(_on_theme_changed)
	if _showing:
		_relayout()
	_sync_bob_process()


func _exit_tree() -> void:
	set_process(false)
	_kill_fade()
	if resized.is_connected(_on_resized):
		resized.disconnect(_on_resized)
	var palette_node: Node = _get_palette()
	if palette_node != null and palette_node.has_signal("theme_changed"):
		if palette_node.theme_changed.is_connected(_on_theme_changed):
			palette_node.theme_changed.disconnect(_on_theme_changed)


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and _showing and _cat != null:
		_text = tr(rule_key(_cat))
		_relayout()


## Returns the localization key "RULE_<KIND>" using the CatData.KIND_NAMES key upper-cased.
static func rule_key(cat: CatData) -> String:
	if cat == null:
		return "RULE_NORMAL"
	for name_key: String in CatData.KIND_NAMES.keys():
		if CatData.KIND_NAMES[name_key] == cat.kind:
			return "RULE_" + name_key.to_upper()
	return "RULE_" + cat.kind_name().to_upper()


## Shows the translated rule sentence pointing at anchor_global (Control global coords).
func show_for(cat: CatData, anchor_global: Rect2) -> void:
	if cat == null:
		hide_tip()
		return
	var was_showing: bool = _showing and visible
	_cat = cat
	_anchor_global = anchor_global
	_text = tr(rule_key(cat))
	_showing = true
	_ensure_art()
	_relayout()
	_kill_fade()
	visible = true
	_sync_bob_process()
	if was_showing or not is_inside_tree() or _should_reduce_motion():
		modulate.a = 1.0
	else:
		modulate.a = 0.0
		_fade_tween = create_tween()
		_fade_tween.tween_property(self, "modulate:a", 1.0, FADE_IN_SEC) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	queue_redraw()


func hide_tip() -> void:
	_showing = false
	set_process(false)
	_bob_time = 0.0
	_cat = null
	_text = ""
	_bubble_rect = Rect2()
	_kill_fade()
	visible = false
	modulate.a = 1.0


func is_showing() -> bool:
	return _showing


func current_text() -> String:
	return _text


func bubble_rect() -> Rect2:
	return _bubble_rect


## Bounding rect of the drawn bubble including its pointing tail in local coordinates.
func bubble_bounds() -> Rect2:
	if not _showing or _bubble_rect.size.x <= 0.0 or _bubble_rect.size.y <= 0.0:
		return Rect2()
	if _tail_on_bottom:
		return Rect2(_bubble_rect.position, Vector2(_bubble_rect.size.x, _bubble_rect.size.y + TAIL_HEIGHT))
	return Rect2(
		Vector2(_bubble_rect.position.x, _bubble_rect.position.y - TAIL_HEIGHT),
		Vector2(_bubble_rect.size.x, _bubble_rect.size.y + TAIL_HEIGHT)
	)


func is_above() -> bool:
	return _tail_on_bottom


func _process(delta: float) -> void:
	if not _showing or not visible or not _show_speaker or _should_reduce_motion():
		set_process(false)
		return
	_bob_time += maxf(delta, 0.0)
	queue_redraw()


func _ensure_art() -> void:
	if _art_loaded:
		return
	_art_loaded = true
	_pamuk_tex = ArtAssets.pamuk("talk")


func _sync_bob_process() -> void:
	var run: bool = is_inside_tree() and _showing and visible and _show_speaker and not _should_reduce_motion()
	if not run:
		_bob_time = 0.0
	set_process(run)


func _kill_fade() -> void:
	if _fade_tween != null and _fade_tween.is_valid():
		_fade_tween.kill()
	_fade_tween = null


func _on_resized() -> void:
	if _showing:
		_relayout()
		_sync_bob_process()


func _on_theme_changed(_is_night: bool) -> void:
	if _showing:
		queue_redraw()


func _screen_size() -> Vector2:
	if size.x > 1.0 and size.y > 1.0:
		return size
	if is_inside_tree():
		var vp: Viewport = get_viewport()
		if vp != null:
			var vp_size: Vector2 = vp.get_visible_rect().size
			if vp_size.x > 1.0 and vp_size.y > 1.0:
				return vp_size
	return FALLBACK_SCREEN_SIZE


func _safe_bounds_local() -> Rect2:
	var scr: Vector2 = _screen_size()
	var left: float = SCREEN_MARGIN
	var top: float = SCREEN_MARGIN
	var right: float = SCREEN_MARGIN
	var bottom: float = SCREEN_MARGIN

	if is_inside_tree():
		var vp: Viewport = get_viewport()
		var safe_area: Rect2i = DisplayServer.get_display_safe_area()
		var screen_px: Vector2i = DisplayServer.screen_get_size()
		if vp != null and safe_area.has_area() and screen_px.x > 0 and screen_px.y > 0:
			var vp_size: Vector2 = vp.get_visible_rect().size
			if vp_size.x > 0.0 and vp_size.y > 0.0:
				var inset_left: float = 0.0
				var inset_top: float = 0.0
				var inset_right: float = 0.0
				var inset_bottom: float = 0.0
				var is_mobile: bool = OS.has_feature("ios") or OS.has_feature("android") or OS.has_feature("mobile")
				if is_mobile:
					var scale_x: float = vp_size.x / float(screen_px.x)
					var scale_y: float = vp_size.y / float(screen_px.y)
					inset_left = float(maxi(0, safe_area.position.x)) * scale_x
					inset_top = float(maxi(0, safe_area.position.y)) * scale_y
					inset_right = float(maxi(0, screen_px.x - safe_area.end.x)) * scale_x
					inset_bottom = float(maxi(0, screen_px.y - safe_area.end.y)) * scale_y
				else:
					var win_rect: Rect2i = Rect2i(DisplayServer.window_get_position(), DisplayServer.window_get_size())
					if win_rect.has_area():
						var clipped: Rect2i = safe_area.intersection(win_rect)
						if clipped.has_area():
							var scale_x: float = vp_size.x / float(win_rect.size.x)
							var scale_y: float = vp_size.y / float(win_rect.size.y)
							inset_left = float(maxi(0, clipped.position.x - win_rect.position.x)) * scale_x
							inset_top = float(maxi(0, clipped.position.y - win_rect.position.y)) * scale_y
							inset_right = float(maxi(0, win_rect.end.x - clipped.end.x)) * scale_x
							inset_bottom = float(maxi(0, win_rect.end.y - clipped.end.y)) * scale_y

				var max_h_inset: float = maxf(0.0, scr.x - SCREEN_MARGIN * 2.0 - 40.0)
				if inset_left + inset_right <= max_h_inset:
					left += inset_left
					right += inset_right
				var max_v_inset: float = maxf(0.0, scr.y - SCREEN_MARGIN * 2.0 - 40.0)
				if inset_top + inset_bottom <= max_v_inset:
					top += inset_top
					bottom += inset_bottom

	var w: float = maxf(scr.x - left - right, 1.0)
	var h: float = maxf(scr.y - top - bottom, 1.0)
	return Rect2(Vector2(left, top), Vector2(w, h))


func _global_rect_to_local(r: Rect2) -> Rect2:
	var inv: Transform2D = get_global_transform().affine_inverse()
	var p0: Vector2 = inv * r.position
	var p1: Vector2 = inv * r.end
	var tl: Vector2 = Vector2(minf(p0.x, p1.x), minf(p0.y, p1.y))
	var br: Vector2 = Vector2(maxf(p0.x, p1.x), maxf(p0.y, p1.y))
	return Rect2(tl, br - tl)


func _font() -> Font:
	var f: Font = get_theme_default_font() if is_inside_tree() else null
	if f == null:
		f = ThemeDB.fallback_font
	return f


func _text_block_size() -> Vector2:
	var lines: int = _paragraph.get_line_count()
	var w: float = 0.0
	var h: float = 0.0
	for i: int in range(lines):
		w = maxf(w, _paragraph.get_line_width(i))
		h += _paragraph.get_line_size(i).y
	if lines == 0:
		var f: Font = _font()
		h = f.get_height(FONT_SIZE) if f != null else float(FONT_SIZE)
	return Vector2(w, h)


func _relayout() -> void:
	_ensure_art()
	var scr: Vector2 = _screen_size()
	var bounds: Rect2 = _safe_bounds_local()
	var max_bubble_w: float = minf(scr.x * MAX_WIDTH_RATIO, bounds.size.x)
	_show_speaker = _pamuk_tex != null and max_bubble_w >= MIN_BUBBLE_FOR_SPEAKER
	var speaker_extra: float = (SPEAKER_SIZE + SPEAKER_GAP) if _show_speaker else 0.0
	var max_text_w: float = maxf(48.0, max_bubble_w - H_PADDING * 2.0 - speaker_extra)

	_paragraph.clear()
	var f: Font = _font()
	if f != null and not _text.is_empty():
		_paragraph.add_string(_text, f, FONT_SIZE)
	_paragraph.width = max_text_w

	var block: Vector2 = _text_block_size()
	var inner_h: float = maxf(block.y, SPEAKER_SIZE) if _show_speaker else block.y
	var bsize: Vector2 = Vector2(
		minf(maxf(block.x + speaker_extra + H_PADDING * 2.0, MIN_BUBBLE_WIDTH), max_bubble_w),
		inner_h + V_PADDING * 2.0
	)

	var anchor_local: Rect2 = _global_rect_to_local(_anchor_global)
	var anchor_cx: float = anchor_local.position.x + anchor_local.size.x * 0.5

	var bx: float = anchor_cx - bsize.x * 0.5
	var max_bx: float = maxf(bounds.position.x, bounds.end.x - bsize.x)
	bx = clampf(bx, bounds.position.x, max_bx)

	var above_y: float = anchor_local.position.y - ANCHOR_GAP - TAIL_HEIGHT - bsize.y
	var below_y: float = anchor_local.end.y + ANCHOR_GAP + TAIL_HEIGHT
	var fits_above: bool = above_y >= bounds.position.y
	var fits_below: bool = below_y + bsize.y <= bounds.end.y

	var by: float = above_y
	if fits_above:
		_tail_on_bottom = true
		var max_above_y: float = maxf(bounds.position.y, bounds.end.y - bsize.y - TAIL_HEIGHT)
		by = clampf(above_y, bounds.position.y, max_above_y)
	elif fits_below:
		_tail_on_bottom = false
		var min_below_y: float = bounds.position.y + TAIL_HEIGHT
		var max_below_y: float = maxf(min_below_y, bounds.end.y - bsize.y)
		by = clampf(below_y, min_below_y, max_below_y)
	else:
		var space_above: float = anchor_local.position.y - bounds.position.y
		var space_below: float = bounds.end.y - anchor_local.end.y
		if space_below >= space_above:
			_tail_on_bottom = false
			var min_below_y: float = bounds.position.y + TAIL_HEIGHT
			var max_below_y: float = maxf(min_below_y, bounds.end.y - bsize.y)
			by = clampf(below_y, min_below_y, max_below_y)
		else:
			_tail_on_bottom = true
			var max_above_y: float = maxf(bounds.position.y, bounds.end.y - bsize.y - TAIL_HEIGHT)
			by = clampf(above_y, bounds.position.y, max_above_y)

	_bubble_rect = Rect2(Vector2(bx, by), bsize)
	var rad: float = minf(CORNER_RADIUS, minf(_bubble_rect.size.x, _bubble_rect.size.y) * 0.5)
	var tail_min_x: float = _bubble_rect.position.x + rad + TAIL_HALF_WIDTH + 2.0
	var tail_max_x: float = _bubble_rect.end.x - rad - TAIL_HALF_WIDTH - 2.0
	_tail_cx = _bubble_rect.position.x + _bubble_rect.size.x * 0.5
	if tail_max_x > tail_min_x:
		_tail_cx = clampf(anchor_cx, tail_min_x, tail_max_x)
	queue_redraw()


func _draw() -> void:
	if not _showing or not visible or _text.is_empty():
		return
	if _bubble_rect.size.x < 4.0 or _bubble_rect.size.y < 4.0:
		return

	var is_night: bool = _is_night_mode()
	var text_col: Color = _palette_color("text")
	var fill_col: Color
	var border_base: Color
	if is_night:
		fill_col = _palette_color("grid").lerp(PaletteScript.NIGHT["lamp"], 0.08)
		border_base = PaletteScript.NIGHT["lamp"]
	else:
		fill_col = PaletteScript.DAY["bg"].lightened(0.55)
		border_base = PaletteScript.DAY["text"]

	var border_col: Color = Color(border_base.r, border_base.g, border_base.b, 0.58)
	var shadow_base: Color = PaletteScript.DAY["text"]
	var shadow_col: Color = Color(shadow_base.r, shadow_base.g, shadow_base.b, 0.30 if is_night else 0.12)

	var rad: float = minf(CORNER_RADIUS, minf(_bubble_rect.size.x, _bubble_rect.size.y) * 0.5)
	var outline_pts: PackedVector2Array = _bubble_points(_bubble_rect, rad, _tail_cx, _tail_on_bottom)
	var shadow_pts: PackedVector2Array = outline_pts.duplicate()
	for i: int in range(shadow_pts.size()):
		shadow_pts[i] += Vector2(0.0, SHADOW_OFFSET)

	draw_colored_polygon(shadow_pts, shadow_col)
	draw_colored_polygon(outline_pts, fill_col)
	draw_polyline(_close_polyline(outline_pts), border_col, 2.5, true)

	var block: Vector2 = _text_block_size()
	if _show_speaker and _pamuk_tex != null:
		var avatar_x: float = _bubble_rect.position.x + H_PADDING * 0.72
		var avatar_y: float = _bubble_rect.position.y + (_bubble_rect.size.y - SPEAKER_SIZE) * 0.5
		var bob_y: float = sin(_bob_time * (TAU / SPEAKER_BOB_PERIOD)) * SPEAKER_BOB_AMP \
			if (_showing and not _should_reduce_motion()) else 0.0
		var badge_c: Vector2 = Vector2(avatar_x + SPEAKER_SIZE * 0.5, avatar_y + SPEAKER_SIZE * 0.5)
		var badge_col: Color = Color(PaletteScript.NIGHT["lamp"], 0.16) if is_night \
			else Color(PaletteScript.DAY["grid"], 0.65)
		draw_circle(badge_c, SPEAKER_SIZE * 0.48, badge_col)
		var avatar_c: Vector2 = Vector2(badge_c.x, badge_c.y + bob_y)
		var avatar_local: Rect2 = Rect2(-Vector2(SPEAKER_SIZE, SPEAKER_SIZE) * 0.5, Vector2(SPEAKER_SIZE, SPEAKER_SIZE))
		draw_set_transform(avatar_c, 0.0, Vector2(-1.0, 1.0))
		ArtAssets.draw_contain(self, _pamuk_tex, avatar_local, Color.WHITE, false)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		var text_left: float = avatar_x + SPEAKER_SIZE + SPEAKER_GAP
		var text_right: float = _bubble_rect.end.x - H_PADDING
		var text_cx: float = (text_left + text_right) * 0.5
		var text_pos: Vector2 = Vector2(
			text_cx - _paragraph.width * 0.5,
			_bubble_rect.position.y + (_bubble_rect.size.y - block.y) * 0.5
		)
		_paragraph.draw(get_canvas_item(), text_pos, text_col)
	else:
		var text_pos: Vector2 = Vector2(
			_bubble_rect.position.x + (_bubble_rect.size.x - _paragraph.width) * 0.5,
			_bubble_rect.position.y + (_bubble_rect.size.y - block.y) * 0.5
		)
		_paragraph.draw(get_canvas_item(), text_pos, text_col)


func _bubble_points(r: Rect2, rad: float, tail_cx: float, tail_on_bottom: bool) -> PackedVector2Array:
	var pts: PackedVector2Array = PackedVector2Array()
	var segs: int = 8
	var effective_hw: float = minf(TAIL_HALF_WIDTH, maxf(0.0, r.size.x * 0.5 - rad - 2.0))
	var draw_tail: bool = effective_hw >= 2.0
	var tip_half: float = minf(3.0, effective_hw * 0.4)
	var corners: Array[Vector2] = [
		Vector2(r.end.x - rad, r.position.y + rad),
		Vector2(r.end.x - rad, r.end.y - rad),
		Vector2(r.position.x + rad, r.end.y - rad),
		Vector2(r.position.x + rad, r.position.y + rad),
	]
	var starts: Array[float] = [-PI * 0.5, 0.0, PI * 0.5, PI]
	for c: int in range(4):
		for i: int in range(segs + 1):
			var ang: float = starts[c] + PI * 0.5 * float(i) / float(segs)
			pts.append(corners[c] + Vector2(cos(ang), sin(ang)) * rad)
		if draw_tail and c == 1 and tail_on_bottom:
			var by: float = r.end.y
			pts.append(Vector2(tail_cx + effective_hw, by))
			pts.append(Vector2(tail_cx + tip_half, by + TAIL_HEIGHT - 2.0))
			pts.append(Vector2(tail_cx, by + TAIL_HEIGHT))
			pts.append(Vector2(tail_cx - tip_half, by + TAIL_HEIGHT - 2.0))
			pts.append(Vector2(tail_cx - effective_hw, by))
		elif draw_tail and c == 3 and not tail_on_bottom:
			var ty: float = r.position.y
			pts.append(Vector2(tail_cx - effective_hw, ty))
			pts.append(Vector2(tail_cx - tip_half, ty - TAIL_HEIGHT + 2.0))
			pts.append(Vector2(tail_cx, ty - TAIL_HEIGHT))
			pts.append(Vector2(tail_cx + tip_half, ty - TAIL_HEIGHT + 2.0))
			pts.append(Vector2(tail_cx + effective_hw, ty))
	return pts


func _close_polyline(pts: PackedVector2Array) -> PackedVector2Array:
	var closed: PackedVector2Array = pts.duplicate()
	if not closed.is_empty():
		closed.append(closed[0])
	return closed


func _should_reduce_motion() -> bool:
	if not is_inside_tree():
		return false
	var sm: Node = get_node_or_null(^"/root/SaveManager")
	if sm != null and sm.has_method("get_value"):
		return bool(sm.call("get_value", "settings.reduce_motion", false))
	return false


func _get_palette() -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null(^"/root/Palette")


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
	if PaletteScript.DAY.has(key):
		return PaletteScript.DAY[key]
	if PaletteScript.NIGHT.has(key):
		return PaletteScript.NIGHT[key]
	return Color.WHITE
