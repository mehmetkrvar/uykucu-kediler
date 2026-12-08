class_name LogoView
extends Control

## Storybook game title lockup for Uykucu Kediler / Sleepy Cats.
## Shows the art pack's painted logo (ArtAssets.logo(locale, night): espresso letters by day, cream
## letters by night) fitted to the control. The reveal plays on the picture: it is cut into one
## vertical slice per title letter, and each slice rises 18 px and fades in with a 0.03 s stagger,
## then the moon glow and 3 twinkling 4-point sparkles pop in; once settled the logo floats gently.
## When the picture is missing it falls back to the code-drawn lockup: tr("TITLE") in Nunito
## ExtraBold (UiTokens.font(&"display")) fitted to the control width, soft shadow, cream highlight,
## golden crescent moon on the last word, sparkles and a stitched quilt ribbon with a paw medallion.

## Emitted once when play_reveal() completes (deferred immediately when reduce_motion is on).
signal revealed

const MAX_FONT_SIZE: int = 84
const MIN_FONT_SIZE: int = 18
const DEFAULT_MIN_SIZE: Vector2 = Vector2(240.0, 128.0)

const REVEAL_DURATION: float = 1.0
const LETTER_RISE_PX: float = 18.0
const LETTER_STAGGER: float = 0.03
const LETTER_RISE_DUR: float = 0.36
const LETTER_FADE_DUR: float = 0.24
const RIBBON_START: float = 0.30
const RIBBON_DUR: float = 0.42
const PAW_START: float = 0.48
const PAW_DUR: float = 0.28
const MOON_START: float = 0.46
const MOON_DUR: float = 0.42
const SPARKLE_POP_DUR: float = 0.24
const IDLE_REDRAW_INTERVAL: float = 1.0 / 30.0
## Picture mode: gentle idle float (px) and its speed.
const PICTURE_FLOAT_PX: float = 2.0
const PICTURE_FLOAT_SPEED: float = 1.5
## Moon position inside the pack logo pictures (fraction of the picture size).
const PICTURE_MOON: Vector2 = Vector2(0.915, 0.14)
const _BACK_OVERSHOOT: float = 1.70158

var _revealed: bool = false
var _reveal_time: float = 0.0
var _reveal_tween: Tween = null
var _reveal_generation: int = 0
var _pending_reveal: bool = false
var _pending_delay: float = 0.0

var _idle_time: float = 0.0
var _idle_accum: float = 0.0

var _layout_dirty: bool = true
var _title_text: String = ""
var _cached_font: Font = null
var _cached_size: Vector2 = Vector2(-1.0, -1.0)
var _font_size: int = MAX_FONT_SIZE
var _text_width: float = 0.0
var _ascent: float = 0.0
var _descent: float = 0.0
var _chars: Array[String] = []
var _char_x: PackedFloat32Array = PackedFloat32Array()
var _char_stagger_idx: PackedInt32Array = PackedInt32Array()
var _letter_count: int = 0
var _last_word_start_x: float = 0.0
var _last_word_end_x: float = 0.0

var _logo_tex: Texture2D = null
var _logo_key: String = ""


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if custom_minimum_size == Vector2.ZERO:
		custom_minimum_size = DEFAULT_MIN_SIZE
	set_process(false)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_connect_autoloads()
	if not resized.is_connected(_on_resized):
		resized.connect(_on_resized)
	_layout_dirty = true
	_ensure_layout()
	_refresh_picture()
	if _pending_reveal:
		var delay_sec: float = _pending_delay
		_pending_reveal = false
		_pending_delay = 0.0
		play_reveal(delay_sec)
	else:
		_sync_idle_processing()
		queue_redraw()


func _exit_tree() -> void:
	_kill_reveal_tween()
	set_process(false)
	_disconnect_autoloads()
	if resized.is_connected(_on_resized):
		resized.disconnect(_on_resized)


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED:
		_layout_dirty = true
		_ensure_layout()
		_refresh_picture()
		queue_redraw()
	elif what == NOTIFICATION_VISIBILITY_CHANGED:
		_sync_idle_processing()
		if is_visible_in_tree():
			queue_redraw()


func _process(delta: float) -> void:
	if not _revealed or not is_visible_in_tree() or not UiTokens.motion_enabled():
		set_process(false)
		_idle_accum = 0.0
		return
	_idle_time += delta
	_idle_accum += delta
	if _idle_accum >= IDLE_REDRAW_INTERVAL:
		_idle_accum = fmod(_idle_accum, IDLE_REDRAW_INTERVAL)
		queue_redraw()


## Plays the ~1.0 s storybook reveal animation (letters rise 18 px + fade with 0.03 s stagger,
## ribbon draws from center, moon swings in, sparkles pop) and emits revealed when done.
## Under settings.reduce_motion, snaps immediately to the settled frame and emits revealed deferred.
func play_reveal(delay: float = 0.0) -> void:
	_kill_reveal_tween()
	_pending_reveal = false
	_pending_delay = 0.0
	_reveal_generation += 1
	var gen: int = _reveal_generation

	if not UiTokens.motion_enabled():
		_revealed = true
		_reveal_time = REVEAL_DURATION
		_idle_time = 0.0
		_sync_idle_processing()
		queue_redraw()
		_emit_revealed_if_gen.call_deferred(gen)
		return

	_revealed = false
	_reveal_time = 0.0
	_idle_time = 0.0
	set_process(false)
	queue_redraw()

	if not is_inside_tree():
		_pending_reveal = true
		_pending_delay = maxf(delay, 0.0)
		return

	var wait_sec: float = maxf(delay, 0.0)
	_reveal_tween = create_tween()
	if wait_sec > 0.0:
		_reveal_tween.tween_interval(wait_sec)
	_reveal_tween.tween_method(_set_reveal_time, 0.0, REVEAL_DURATION, REVEAL_DURATION)
	_reveal_tween.tween_callback(_finish_reveal.bind(gen))


## Displays the final settled title lockup immediately without playing the reveal animation.
func show_settled() -> void:
	_kill_reveal_tween()
	_pending_reveal = false
	_pending_delay = 0.0
	_reveal_generation += 1
	_revealed = true
	_reveal_time = REVEAL_DURATION
	_sync_idle_processing()
	queue_redraw()


## Returns true once the logo has finished revealing or show_settled() has been called.
func is_revealed() -> bool:
	return _revealed


func _draw() -> void:
	if size.x <= 2.0 or size.y <= 2.0:
		return
	_ensure_layout()
	if _cached_font == null or _chars.is_empty():
		return
	if not _revealed and _reveal_time <= 0.0:
		return

	var t: float = REVEAL_DURATION if _revealed else clampf(_reveal_time, 0.0, REVEAL_DURATION)
	var night: bool = UiTokens.is_night()
	var motion_on: bool = UiTokens.motion_enabled()
	if _logo_tex != null:
		_draw_picture(t, night, motion_on)
		return

	var moon_size: float = clampf(float(_font_size) * 0.56, 12.0, minf(42.0, maxf(12.0, size.y * 0.45)))
	var ribbon_h: float = clampf(float(_font_size) * 0.28, 10.0, 20.0)
	var med_r: float = clampf(ribbon_h * 0.86, 8.0, 18.0)
	var top_pad: float = moon_size * 0.34
	var ribbon_gap: float = maxf(6.0, float(_font_size) * 0.14)
	var total_h: float = top_pad + _ascent + _descent + ribbon_gap + ribbon_h * 0.5 + med_r
	var block_top: float = (size.y - total_h) * 0.5
	var baseline_y: float = block_top + top_pad + _ascent
	var text_origin_x: float = (size.x - _text_width) * 0.5
	var cx: float = size.x * 0.5
	var ribbon_cy: float = minf(baseline_y + _descent + ribbon_gap + ribbon_h * 0.5, size.y - med_r - 3.0)

	_draw_ribbon_and_paw(t, cx, ribbon_cy, ribbon_h, med_r, night)
	_draw_letters(t, text_origin_x, baseline_y, night)

	var moon_anchor_x: float = text_origin_x + lerpf(_last_word_start_x, _last_word_end_x, 0.90)
	var min_mx: float = minf(moon_size * 0.65, size.x * 0.5)
	var max_mx: float = maxf(size.x - moon_size * 0.65, size.x * 0.5)
	var moon_x: float = clampf(moon_anchor_x, min_mx, max_mx)
	var min_my: float = minf(moon_size * 0.52, size.y * 0.5)
	var max_my: float = maxf(size.y - moon_size * 0.52, size.y * 0.5)
	var moon_y: float = clampf(baseline_y - _ascent * 0.90, min_my, max_my)
	var moon_center: Vector2 = Vector2(moon_x, moon_y)
	_draw_moon(t, moon_center, moon_size, night, motion_on)
	_draw_sparkles(t, text_origin_x, baseline_y, moon_center, moon_size, night, motion_on)


func _draw_letters(t: float, origin_x: float, baseline_y: float, night: bool) -> void:
	var font: Font = _cached_font
	var text_base: Color = UiTokens.color("text")
	var accent_col: Color = UiTokens.color("accent")
	var surface_col: Color = UiTokens.color("surface")
	var shadow_col: Color = UiTokens.color("shadow")
	var lamp_col: Color = UiTokens.color("lamp")

	var main_col: Color = text_base if night else text_base.lerp(accent_col, 0.06)
	var hi_col: Color = lamp_col.lerp(Color.WHITE, 0.55) if night else surface_col
	var hi_alpha_max: float = 0.28 if night else 0.20
	var bevel_col: Color = lamp_col if night else surface_col
	var bevel_alpha_max: float = 0.16 if night else 0.42
	var rim_outline_col: Color = UiTokens.color("border_strong").darkened(0.30) if night else text_base.darkened(0.10)

	var scale_k: float = clampf(float(_font_size) / 72.0, 0.45, 1.0)
	var shadow_offsets: Array[Vector2] = [
		Vector2(0.0, 5.5 * scale_k),
		Vector2(0.0, 3.2 * scale_k),
		Vector2(0.0, 1.5 * scale_k),
	]
	var shadow_strokes: Array[int] = [
		maxi(1, int(roundf(5.0 * scale_k))),
		maxi(1, int(roundf(3.0 * scale_k))),
		maxi(1, int(roundf(1.5 * scale_k))),
	]
	var shadow_alphas: Array[float] = [0.22, 0.36, 0.54]
	if not night:
		shadow_alphas = [0.10, 0.17, 0.28]

	var effective_stagger: float = LETTER_STAGGER
	if _letter_count > 1:
		effective_stagger = minf(LETTER_STAGGER, 0.45 / float(_letter_count - 1))

	var hi_offset: Vector2 = Vector2(0.0, -maxf(1.0, 1.4 * scale_k))
	var bevel_offset: Vector2 = Vector2(0.0, -maxf(1.0, 1.8 * scale_k))

	for i: int in _chars.size():
		var stagger_idx: int = _char_stagger_idx[i]
		if stagger_idx < 0:
			continue
		var ch: String = _chars[i]
		var start_t: float = float(stagger_idx) * effective_stagger
		var local_t: float = t - start_t
		if local_t <= 0.0:
			continue

		var rise_u: float = clampf(local_t / LETTER_RISE_DUR, 0.0, 1.0)
		var fade_u: float = clampf(local_t / LETTER_FADE_DUR, 0.0, 1.0)
		var rise_eased: float = _ease_out_back(rise_u)
		var alpha: float = _ease_out_cubic(fade_u)
		if alpha <= 0.005:
			continue

		var offset_y: float = (1.0 - rise_eased) * LETTER_RISE_PX
		var pos: Vector2 = Vector2(origin_x + _char_x[i], baseline_y + offset_y)

		for s_idx: int in 3:
			var sc: Color = Color(shadow_col.r, shadow_col.g, shadow_col.b, shadow_alphas[s_idx] * alpha)
			var spos: Vector2 = pos + shadow_offsets[s_idx]
			draw_string_outline(font, spos, ch, HORIZONTAL_ALIGNMENT_LEFT, -1.0, _font_size, shadow_strokes[s_idx], sc)
			draw_string(font, spos, ch, HORIZONTAL_ALIGNMENT_LEFT, -1.0, _font_size, sc)

		var bc: Color = Color(bevel_col.r, bevel_col.g, bevel_col.b, bevel_alpha_max * alpha)
		draw_string(font, pos + bevel_offset, ch, HORIZONTAL_ALIGNMENT_LEFT, -1.0, _font_size, bc)

		var oc: Color = Color(rim_outline_col.r, rim_outline_col.g, rim_outline_col.b, 0.45 * alpha)
		draw_string_outline(font, pos, ch, HORIZONTAL_ALIGNMENT_LEFT, -1.0, _font_size, 1, oc)
		var fc: Color = Color(main_col.r, main_col.g, main_col.b, alpha)
		draw_string(font, pos, ch, HORIZONTAL_ALIGNMENT_LEFT, -1.0, _font_size, fc)

		var hc: Color = Color(hi_col.r, hi_col.g, hi_col.b, hi_alpha_max * alpha)
		draw_string(font, pos + hi_offset, ch, HORIZONTAL_ALIGNMENT_LEFT, -1.0, _font_size, hc)


func _draw_moon(t: float, moon_center: Vector2, moon_size: float, night: bool, motion_on: bool) -> void:
	var local_t: float = t - MOON_START
	if local_t <= 0.0:
		return
	var u: float = clampf(local_t / MOON_DUR, 0.0, 1.0)
	var eased: float = _ease_out_back(u)
	var alpha: float = _ease_out_cubic(clampf(local_t / (MOON_DUR * 0.55), 0.0, 1.0))
	var moon_scale: float = maxf(0.0, lerpf(0.08, 1.0, eased))
	if moon_scale <= 0.02 or alpha <= 0.01:
		return

	var lamp_col: Color = UiTokens.color("lamp")
	var accent_col: Color = UiTokens.color("accent")
	var surface_col: Color = UiTokens.color("surface")
	var text_col: Color = UiTokens.color("text")

	var glow_pulse: float = 1.0
	if _revealed and motion_on:
		glow_pulse = 1.0 + 0.07 * sin(_idle_time * 1.6)
	if night:
		var glow_radii: Array[float] = [1.45, 1.12, 0.82, 0.56]
		var glow_alphas: Array[float] = [0.06, 0.11, 0.18, 0.26]
		for g_idx: int in 4:
			var r: float = moon_size * glow_radii[g_idx] * moon_scale * glow_pulse
			var gc: Color = Color(lamp_col.r, lamp_col.g, lamp_col.b, glow_alphas[g_idx] * alpha)
			draw_circle(moon_center, r, gc)
	else:
		var day_halo: Color = Color(lamp_col.r, lamp_col.g, lamp_col.b, 0.14 * alpha)
		draw_circle(moon_center, moon_size * 0.72 * moon_scale, day_halo)

	var moon_rot: float = lerpf(-0.62, -0.08, eased)
	var moon_primary: Color = lamp_col if night else lamp_col.lerp(accent_col, 0.25)
	moon_primary.a = alpha
	var moon_secondary: Color = surface_col
	moon_secondary.a = alpha
	var moon_ink: Color = accent_col.darkened(0.32) if night else text_col.lerp(accent_col.darkened(0.35), 0.30)
	moon_ink.a = alpha

	draw_set_transform(moon_center, moon_rot, Vector2(moon_scale, moon_scale))
	var icon_rect: Rect2 = Rect2(Vector2(-moon_size * 0.5, -moon_size * 0.5), Vector2(moon_size, moon_size))
	UiIcons.draw(self, &"moon_star", icon_rect, moon_primary, moon_secondary, moon_ink)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_sparkles(t: float, origin_x: float, baseline_y: float, moon_center: Vector2,
		moon_size: float, night: bool, motion_on: bool) -> void:
	var lamp_col: Color = UiTokens.color("lamp")
	var accent_col: Color = UiTokens.color("accent")
	var surface_col: Color = UiTokens.color("surface")
	var border_col: Color = UiTokens.color("border_strong")

	var fill_base: Color = lamp_col if night else lamp_col.lerp(accent_col, 0.22)
	var core_base: Color = lamp_col.lerp(Color.WHITE, 0.82) if night else surface_col
	var out_base: Color = Color(accent_col.r, accent_col.g, accent_col.b, 0.55) if night else Color(border_col.r, border_col.g, border_col.b, 0.65)

	var r0: float = clampf(float(_font_size) * 0.145, 5.0, 11.0)
	var r1: float = clampf(float(_font_size) * 0.125, 4.5, 9.5)
	var r2: float = clampf(float(_font_size) * 0.110, 4.0, 8.5)
	var radii: Array[float] = [r0, r1, r2]

	var raw_positions: Array[Vector2] = [
		Vector2(origin_x - float(_font_size) * 0.24, baseline_y - _ascent * 0.80),
		Vector2(moon_center.x + moon_size * 0.56, moon_center.y - moon_size * 0.26),
		Vector2(origin_x + _text_width + float(_font_size) * 0.20, baseline_y - _ascent * 0.14),
	]
	var starts: Array[float] = [0.60, 0.68, 0.76]
	var phases: Array[float] = [0.0, 2.1, 4.3]
	var freqs: Array[float] = [2.2, 2.7, 1.9]

	for idx: int in 3:
		var local_t: float = t - starts[idx]
		if local_t <= 0.0:
			continue
		var u: float = clampf(local_t / SPARKLE_POP_DUR, 0.0, 1.0)
		var pop: float = maxf(0.0, _ease_out_back(u))
		if pop <= 0.02:
			continue

		var twinkle_scale: float = 1.0
		var twinkle_alpha: float = 0.96
		if _revealed and motion_on:
			var wave: float = 0.5 + 0.5 * sin(_idle_time * freqs[idx] + phases[idx])
			twinkle_scale = lerpf(0.76, 1.18, wave)
			twinkle_alpha = lerpf(0.58, 1.0, wave)

		var base_r: float = radii[idx]
		var draw_r: float = base_r * pop * twinkle_scale
		var margin: float = base_r + 3.0
		var mx: float = minf(margin, size.x * 0.5)
		var my: float = minf(margin, size.y * 0.5)
		var pos: Vector2 = Vector2(
			clampf(raw_positions[idx].x, mx, size.x - mx),
			clampf(raw_positions[idx].y, my, size.y - my)
		)

		var alpha: float = clampf(u * 1.4, 0.0, 1.0) * twinkle_alpha
		if night:
			var glow_col: Color = Color(lamp_col.r, lamp_col.g, lamp_col.b, 0.22 * alpha)
			draw_circle(pos, draw_r * 1.35, glow_col)

		var fill_col: Color = Color(fill_base.r, fill_base.g, fill_base.b, alpha)
		var core_col: Color = Color(core_base.r, core_base.g, core_base.b, 0.90 * alpha)
		var outline_col: Color = Color(out_base.r, out_base.g, out_base.b, out_base.a * alpha)
		_draw_sparkle_4(pos, draw_r, fill_col, core_col, outline_col, maxf(1.0, draw_r * 0.14))


func _draw_ribbon_and_paw(t: float, cx: float, ribbon_cy: float, ribbon_h: float, med_r: float, night: bool) -> void:
	var rib_local: float = t - RIBBON_START
	var surface_col: Color = UiTokens.color("surface")
	var surface_alt: Color = UiTokens.color("surface_alt")
	var accent_col: Color = UiTokens.color("accent")
	var border_strong: Color = UiTokens.color("border_strong")
	var highlight_col: Color = UiTokens.color("highlight")
	var shadow_col: Color = UiTokens.color("shadow")
	var lamp_col: Color = UiTokens.color("lamp")
	var text_col: Color = UiTokens.color("text")
	var bg_col: Color = UiTokens.color("bg")

	if rib_local > 0.0:
		var rib_u: float = clampf(rib_local / RIBBON_DUR, 0.0, 1.0)
		var rib_eased: float = _ease_out_cubic(rib_u)
		var min_rw: float = minf(size.x * 0.50, 140.0)
		var max_rw: float = maxf(min_rw, size.x - 44.0)
		var full_w: float = clampf(_text_width * 0.88, min_rw, max_rw)
		var cur_w: float = full_w * rib_eased
		var rib_alpha: float = clampf(rib_u * 2.4, 0.0, 1.0)
		if cur_w >= 6.0 and rib_alpha > 0.01:
			var rib_rect: Rect2 = Rect2(Vector2(cx - cur_w * 0.5, ribbon_cy - ribbon_h * 0.5), Vector2(cur_w, ribbon_h))
			var rib_r: float = ribbon_h * 0.5

			var sh_col: Color = Color(shadow_col.r, shadow_col.g, shadow_col.b, shadow_col.a * rib_alpha)
			UiDraw.draw_soft_shadow(self, rib_rect, rib_r, sh_col, Vector2(0.0, 2.5))

			var top_col: Color = surface_col.lightened(0.08) if night else accent_col.lerp(surface_col, 0.54)
			var bot_col: Color = surface_alt if night else accent_col.lerp(surface_alt, 0.38)
			top_col.a = rib_alpha
			bot_col.a = rib_alpha
			UiDraw.draw_gradient_rounded_rect(self, rib_rect, rib_r, top_col, bot_col)

			var rim_col: Color = Color(highlight_col.r, highlight_col.g, highlight_col.b, highlight_col.a * rib_alpha)
			UiDraw.draw_inner_rim(self, rib_rect, rib_r, rim_col, 1.2)

			var b_col: Color = Color(border_strong.r, border_strong.g, border_strong.b, 0.85 * rib_alpha)
			var b_pts: PackedVector2Array = UiDraw.rounded_rect_points(rib_rect.grow(-0.7), maxf(0.0, rib_r - 0.7), 6)
			if b_pts.size() >= 2:
				draw_polyline(b_pts, b_col, 1.4, true)

			var stitch_col: Color = Color(lamp_col.r, lamp_col.g, lamp_col.b, 0.72 * rib_alpha) if night else surface_col.lerp(border_strong, 0.38)
			if not night:
				stitch_col.a = 0.85 * rib_alpha
			var stitch_inset: float = clampf(ribbon_h * 0.20, 2.5, 4.0)
			var dash_len: float = clampf(ribbon_h * 0.36, 4.0, 7.0)
			var gap_len: float = clampf(ribbon_h * 0.26, 3.0, 5.0)
			var stitch_w: float = clampf(ribbon_h * 0.09, 1.3, 1.8)
			UiDraw.draw_stitched_border(self, rib_rect, rib_r, stitch_col, stitch_inset, dash_len, gap_len, stitch_w)

	var paw_local: float = t - PAW_START
	if paw_local > 0.0:
		var paw_u: float = clampf(paw_local / PAW_DUR, 0.0, 1.0)
		var paw_scale: float = maxf(0.0, _ease_out_back(paw_u))
		if paw_scale > 0.02:
			var med_center: Vector2 = Vector2(cx, ribbon_cy)
			draw_set_transform(med_center, 0.0, Vector2(paw_scale, paw_scale))
			var med_shadow: Color = Color(shadow_col.r, shadow_col.g, shadow_col.b, shadow_col.a * 0.9)
			draw_circle(Vector2(0.0, 2.0), med_r + 1.5, med_shadow)
			var med_fill: Color = surface_col.lightened(0.06) if night else surface_col
			draw_circle(Vector2.ZERO, med_r, med_fill)
			var med_ring: Color = Color(lamp_col.r, lamp_col.g, lamp_col.b, 0.85) if night else border_strong
			draw_arc(Vector2.ZERO, med_r, 0.0, TAU, 24, med_ring, 1.6, true)
			var paw_box: float = med_r * 1.44
			var paw_rect: Rect2 = Rect2(Vector2(-paw_box * 0.5, -paw_box * 0.5), Vector2(paw_box, paw_box))
			var paw_primary: Color = lamp_col.lerp(accent_col, 0.35) if night else accent_col
			var paw_ink: Color = bg_col if night else text_col
			UiIcons.draw(self, &"paw", paw_rect, paw_primary, surface_col, paw_ink)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_sparkle_4(center: Vector2, radius: float, fill: Color, core: Color, outline: Color, width: float) -> void:
	if radius <= 0.5 or fill.a <= 0.01:
		return
	var inner: float = radius * 0.28
	var pts: PackedVector2Array = PackedVector2Array([
		center + Vector2(0.0, -radius),
		center + Vector2(inner, -inner),
		center + Vector2(radius, 0.0),
		center + Vector2(inner, inner),
		center + Vector2(0.0, radius),
		center + Vector2(-inner, inner),
		center + Vector2(-radius, 0.0),
		center + Vector2(-inner, -inner),
	])
	draw_colored_polygon(pts, fill)
	if outline.a > 0.01 and width > 0.0:
		var closed: PackedVector2Array = PackedVector2Array(pts)
		closed.append(pts[0])
		draw_polyline(closed, outline, width, true)
	var core_r: float = radius * 0.42
	var core_in: float = core_r * 0.34
	var core_pts: PackedVector2Array = PackedVector2Array([
		center + Vector2(0.0, -core_r),
		center + Vector2(core_in, -core_in),
		center + Vector2(core_r, 0.0),
		center + Vector2(core_in, core_in),
		center + Vector2(0.0, core_r),
		center + Vector2(-core_in, core_in),
		center + Vector2(-core_r, 0.0),
		center + Vector2(-core_in, -core_in),
	])
	draw_colored_polygon(core_pts, core)


func _ensure_layout() -> void:
	var font: Font = UiTokens.font(&"display")
	if font == null:
		font = ThemeDB.fallback_font
	var current_title: String = _resolve_title()
	if not _layout_dirty \
			and current_title == _title_text \
			and font == _cached_font \
			and size.is_equal_approx(_cached_size):
		return
	_title_text = current_title
	_cached_font = font
	_cached_size = size
	_layout_dirty = false
	_compute_layout(font)


func _compute_layout(font: Font) -> void:
	_chars.clear()
	_char_x.clear()
	_char_stagger_idx.clear()
	_letter_count = 0
	_text_width = 0.0
	_ascent = 0.0
	_descent = 0.0
	_last_word_start_x = 0.0
	_last_word_end_x = 0.0
	_font_size = MIN_FONT_SIZE

	if font == null or _title_text.is_empty() or size.x <= 2.0 or size.y <= 2.0:
		return

	var pad_x: float = maxf(24.0, size.x * 0.08)
	var max_w: float = maxf(size.x - pad_x * 2.0, 16.0)
	var max_h_font: int = MAX_FONT_SIZE
	if size.y > 0.0:
		max_h_font = clampi(int(floorf(size.y * 0.50)), MIN_FONT_SIZE, MAX_FONT_SIZE)

	var lo: int = MIN_FONT_SIZE
	var hi: int = max_h_font
	var best: int = MIN_FONT_SIZE
	while lo <= hi:
		var mid: int = (lo + hi) >> 1
		var measured: Vector2 = font.get_string_size(_title_text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, mid)
		if measured.x <= max_w:
			best = mid
			lo = mid + 1
		else:
			hi = mid - 1
	_font_size = best

	_text_width = font.get_string_size(_title_text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, _font_size).x
	_ascent = font.get_ascent(_font_size)
	_descent = font.get_descent(_font_size)

	var n: int = _title_text.length()
	var prev_x: float = 0.0
	for i: int in n:
		var ch: String = _title_text.substr(i, 1)
		_chars.append(ch)
		_char_x.append(prev_x)
		if ch.strip_edges().is_empty():
			_char_stagger_idx.append(-1)
		else:
			_char_stagger_idx.append(_letter_count)
			_letter_count += 1
		prev_x = font.get_string_size(_title_text.substr(0, i + 1), HORIZONTAL_ALIGNMENT_LEFT, -1.0, _font_size).x

	var word_end: int = n - 1
	while word_end >= 0 and _chars[word_end].strip_edges().is_empty():
		word_end -= 1
	if word_end >= 0:
		var word_start: int = word_end
		while word_start > 0 and not _chars[word_start - 1].strip_edges().is_empty():
			word_start -= 1
		_last_word_start_x = _char_x[word_start]
		_last_word_end_x = font.get_string_size(_title_text.substr(0, word_end + 1), HORIZONTAL_ALIGNMENT_LEFT, -1.0, _font_size).x
	else:
		_last_word_start_x = 0.0
		_last_word_end_x = _text_width


func _resolve_title() -> String:
	var translated: String = tr("TITLE")
	if translated.is_empty():
		return "Sleepy Cats"
	return translated


func _set_reveal_time(val: float) -> void:
	_reveal_time = val
	queue_redraw()


func _finish_reveal(gen: int) -> void:
	if gen != _reveal_generation:
		return
	_reveal_tween = null
	_reveal_time = REVEAL_DURATION
	_revealed = true
	_sync_idle_processing()
	queue_redraw()
	revealed.emit()


func _emit_revealed_if_gen(gen: int) -> void:
	if gen != _reveal_generation:
		return
	revealed.emit()


func _kill_reveal_tween() -> void:
	if _reveal_tween != null and _reveal_tween.is_valid():
		_reveal_tween.kill()
	_reveal_tween = null


func _sync_idle_processing() -> void:
	var should_idle: bool = _revealed and is_inside_tree() and is_visible_in_tree() and UiTokens.motion_enabled()
	set_process(should_idle)
	if not should_idle:
		_idle_accum = 0.0


func _on_resized() -> void:
	_layout_dirty = true
	queue_redraw()


func _on_theme_changed(_is_night: bool) -> void:
	_refresh_picture()
	queue_redraw()


func _on_settings_changed(key: String) -> void:
	if key == "dyslexia_font" or key == "language" or key == "*":
		_layout_dirty = true
		_refresh_picture()
	if key == "reduce_motion" or key == "*":
		_sync_idle_processing()
	queue_redraw()


func _connect_autoloads() -> void:
	var pal: Node = _autoload(^"Palette")
	if pal != null and pal.has_signal(&"theme_changed"):
		if not pal.is_connected(&"theme_changed", _on_theme_changed):
			pal.connect(&"theme_changed", _on_theme_changed)
	var gs: Node = _autoload(^"GameState")
	if gs != null and gs.has_signal(&"settings_changed"):
		if not gs.is_connected(&"settings_changed", _on_settings_changed):
			gs.connect(&"settings_changed", _on_settings_changed)


func _disconnect_autoloads() -> void:
	var pal: Node = _autoload(^"Palette")
	if pal != null and pal.has_signal(&"theme_changed"):
		if pal.is_connected(&"theme_changed", _on_theme_changed):
			pal.disconnect(&"theme_changed", _on_theme_changed)
	var gs: Node = _autoload(^"GameState")
	if gs != null and gs.has_signal(&"settings_changed"):
		if gs.is_connected(&"settings_changed", _on_settings_changed):
			gs.disconnect(&"settings_changed", _on_settings_changed)


static func _autoload(node_path: NodePath) -> Node:
	var loop: MainLoop = Engine.get_main_loop()
	if loop is SceneTree:
		var tree: SceneTree = loop as SceneTree
		if tree.root != null:
			return tree.root.get_node_or_null(node_path)
	return null


static func _ease_out_cubic(t: float) -> float:
	var x: float = clampf(t, 0.0, 1.0)
	var inv: float = 1.0 - x
	return 1.0 - inv * inv * inv


static func _ease_out_back(t: float) -> float:
	var x: float = clampf(t, 0.0, 1.0)
	var inv: float = x - 1.0
	return 1.0 + inv * inv * ((_BACK_OVERSHOOT + 1.0) * inv + _BACK_OVERSHOOT)

# --- Picture mode (art pack logo) ----------------------------------------------------------------

## Picks the pack logo for the current locale and theme (cached by ArtAssets; never loaded in _draw()).
func _refresh_picture() -> void:
	var locale: String = TranslationServer.get_locale()
	var night: bool = UiTokens.is_night()
	var key: String = "%s|%d" % [locale.substr(0, 2).to_lower(), 1 if night else 0]
	if key == _logo_key:
		return
	_logo_key = key
	_logo_tex = ArtAssets.logo(locale, night)


func _picture_rect() -> Rect2:
	var tsz: Vector2 = _logo_tex.get_size()
	if tsz.x <= 0.0 or tsz.y <= 0.0:
		return Rect2()
	var pad_x: float = maxf(8.0, size.x * 0.03)
	var max_w: float = maxf(size.x - pad_x * 2.0, 8.0)
	var max_h: float = maxf(size.y * 0.84, 8.0)
	var sc: float = minf(max_w / tsz.x, max_h / tsz.y)
	var dsz: Vector2 = tsz * sc
	return Rect2((size - dsz) * 0.5, dsz)


func _draw_picture(t: float, night: bool, motion_on: bool) -> void:
	var rect: Rect2 = _picture_rect()
	if rect.size.x <= 1.0 or rect.size.y <= 1.0:
		return
	if _revealed and motion_on:
		rect.position.y += sin(_idle_time * PICTURE_FLOAT_SPEED) * PICTURE_FLOAT_PX
	var tsz: Vector2 = _logo_tex.get_size()
	var moon_center: Vector2 = rect.position + rect.size * PICTURE_MOON
	var moon_size: float = rect.size.y * 0.30

	# Warm lamp glow behind the painted moon (night), swelling in with the moon's reveal.
	var moon_u: float = clampf((t - MOON_START) / MOON_DUR, 0.0, 1.0)
	if night and moon_u > 0.0:
		var lamp_col: Color = UiTokens.color("lamp")
		var breathe: float = 1.0
		if _revealed and motion_on:
			breathe = 0.85 + 0.15 * sin(_idle_time * 1.3)
		# Many faint discs stacked from large to small read as a soft radial glow.
		var grow: float = _ease_out_cubic(moon_u)
		for ring: int in 8:
			var k: float = 1.0 - float(ring) / 8.0
			var rr: float = moon_size * (0.75 + 1.05 * k) * grow
			draw_circle(moon_center, rr, Color(lamp_col.r, lamp_col.g, lamp_col.b, 0.035 * breathe * moon_u))

	var slices: int = clampi(_letter_count, 6, 16)
	var settled: bool = _revealed or t >= REVEAL_DURATION
	if settled:
		draw_texture_rect(_logo_tex, rect, false)
	else:
		var src_w: float = tsz.x / float(slices)
		var dst_w: float = rect.size.x / float(slices)
		for i: int in slices:
			var local_t: float = t - float(i) * LETTER_STAGGER
			if local_t <= 0.0:
				continue
			var rise: float = _ease_out_back(local_t / LETTER_RISE_DUR)
			var alpha: float = clampf(local_t / LETTER_FADE_DUR, 0.0, 1.0)
			if alpha <= 0.0:
				continue
			var dy: float = (1.0 - rise) * LETTER_RISE_PX
			# Overlap slices by a pixel so no seam shows while they move.
			var src: Rect2 = Rect2(Vector2(src_w * float(i), 0.0), Vector2(src_w + 1.0, tsz.y))
			var dst: Rect2 = Rect2(Vector2(rect.position.x + dst_w * float(i), rect.position.y + dy),
				Vector2(dst_w + dst_w / src_w, rect.size.y))
			if i == slices - 1:
				src.size.x = src_w
				dst.size.x = dst_w
			draw_texture_rect_region(_logo_tex, dst, src, Color(1.0, 1.0, 1.0, alpha))

	_draw_picture_sparkles(t, rect, moon_center, moon_size, night, motion_on)


func _draw_picture_sparkles(t: float, rect: Rect2, moon_center: Vector2, moon_size: float,
		night: bool, motion_on: bool) -> void:
	var lamp_col: Color = UiTokens.color("lamp")
	var accent_col: Color = UiTokens.color("accent")
	var ink_col: Color = UiTokens.color("ink")
	var fill_base: Color = lamp_col if night else lamp_col.lerp(accent_col, 0.22)
	var core_base: Color = lamp_col.lerp(Color.WHITE, 0.82) if night else UiTokens.color("surface")
	var out_base: Color = Color(accent_col.r, accent_col.g, accent_col.b, 0.55) if night \
		else Color(ink_col.r, ink_col.g, ink_col.b, 0.55)

	var base_r: float = clampf(rect.size.y * 0.075, 4.0, 12.0)
	var radii: Array[float] = [base_r, base_r * 0.86, base_r * 0.74]
	var raw_positions: Array[Vector2] = [
		rect.position + Vector2(rect.size.x * 0.005, rect.size.y * 0.16),
		moon_center + Vector2(-moon_size * 1.05, -moon_size * 0.05),
		rect.position + Vector2(rect.size.x * 0.985, rect.size.y * 0.62),
	]
	var starts: Array[float] = [0.60, 0.68, 0.76]
	var phases: Array[float] = [0.0, 2.1, 4.3]
	var freqs: Array[float] = [2.2, 2.7, 1.9]

	for idx: int in 3:
		var local_t: float = t - starts[idx]
		if local_t <= 0.0:
			continue
		var u: float = clampf(local_t / SPARKLE_POP_DUR, 0.0, 1.0)
		var pop: float = maxf(0.0, _ease_out_back(u))
		if pop <= 0.02:
			continue
		var twinkle_scale: float = 1.0
		var twinkle_alpha: float = 0.96
		if _revealed and motion_on:
			var wave: float = 0.5 + 0.5 * sin(_idle_time * freqs[idx] + phases[idx])
			twinkle_scale = lerpf(0.76, 1.18, wave)
			twinkle_alpha = lerpf(0.58, 1.0, wave)
		var draw_r: float = radii[idx] * pop * twinkle_scale
		var margin: float = radii[idx] + 3.0
		var mx: float = minf(margin, size.x * 0.5)
		var my: float = minf(margin, size.y * 0.5)
		var pos: Vector2 = Vector2(
			clampf(raw_positions[idx].x, mx, size.x - mx),
			clampf(raw_positions[idx].y, my, size.y - my)
		)
		var alpha: float = clampf(u * 1.4, 0.0, 1.0) * twinkle_alpha
		if night:
			draw_circle(pos, draw_r * 1.35, Color(lamp_col.r, lamp_col.g, lamp_col.b, 0.22 * alpha))
		var fill_col: Color = Color(fill_base.r, fill_base.g, fill_base.b, alpha)
		var core_col: Color = Color(core_base.r, core_base.g, core_base.b, 0.90 * alpha)
		var outline_col: Color = Color(out_base.r, out_base.g, out_base.b, out_base.a * alpha)
		_draw_sparkle_4(pos, draw_r, fill_col, core_col, outline_col, maxf(1.0, draw_r * 0.14))
