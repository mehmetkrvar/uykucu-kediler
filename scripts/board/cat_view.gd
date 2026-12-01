class_name CatView
extends Control

## Procedural cozy placeholder cat rendered purely with CanvasItem draw_* calls.
## Displays cat fur, posture/expression for WAITING / RESTLESS / SLEEPING,
## a readable number badge above the head, special-kind icon, and an optional
## idle blink animation respecting SaveManager settings.reduce_motion.

const CatDataScript = preload("res://scripts/core/cat_data.gd")

enum State { WAITING, RESTLESS, SLEEPING }
enum _Reaction { NONE, LOOK_UP, YAWN }

const BLINK_MIN_SEC: float = 3.0
const BLINK_MAX_SEC: float = 6.0
const BLINK_DURATION_SEC: float = 0.14
const LOOK_UP_DURATION_SEC: float = 0.7
const YAWN_DURATION_SEC: float = 0.8

const FUR_PALETTE: Array[Color] = [
	Color("#FFF6E5"), # warm cream
	Color("#F7BE84"), # marmalade ginger
	Color("#D2D0E4"), # soft blue-grey
	Color("#EBD2A9"), # butterscotch biscuit
	Color("#CAA68C"), # cozy mocha
	Color("#F6C7C2"), # soft peach-rose
]

var cat: CatDataScript = null
var state: State = State.WAITING

var _blink_timer: Timer = null
var _is_blinking: bool = false
var _reaction: _Reaction = _Reaction.NONE
var _reaction_amount: float = 0.0:
	set(value):
		if not is_equal_approx(_reaction_amount, value):
			_reaction_amount = value
			queue_redraw()
var _reaction_timer: Timer = null
var _reaction_tween: Tween = null
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rng.randomize()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var palette_node: Node = _get_palette()
	if palette_node != null and palette_node.has_signal("theme_changed"):
		if not palette_node.theme_changed.is_connected(_on_theme_changed):
			palette_node.theme_changed.connect(_on_theme_changed)

	_blink_timer = Timer.new()
	_blink_timer.name = "BlinkTimer"
	_blink_timer.one_shot = true
	_blink_timer.timeout.connect(_on_blink_timeout)
	add_child(_blink_timer)

	_reaction_timer = Timer.new()
	_reaction_timer.name = "ReactionTimer"
	_reaction_timer.one_shot = true
	_reaction_timer.timeout.connect(_on_reaction_timeout)
	add_child(_reaction_timer)

	if _reaction != _Reaction.NONE:
		var dur: float = YAWN_DURATION_SEC if _reaction == _Reaction.YAWN else LOOK_UP_DURATION_SEC
		_start_reaction(_reaction, dur)

	_schedule_next_blink(true)
	queue_redraw()


func _exit_tree() -> void:
	_kill_reaction_tween()
	var palette_node: Node = _get_palette()
	if palette_node != null and palette_node.has_signal("theme_changed"):
		if palette_node.theme_changed.is_connected(_on_theme_changed):
			palette_node.theme_changed.disconnect(_on_theme_changed)


func setup(c: CatDataScript) -> void:
	cat = c
	queue_redraw()


func set_state(s: State) -> void:
	if state == s:
		return
	state = s
	if state != State.WAITING:
		_is_blinking = false
	if state == State.SLEEPING:
		_clear_reaction()
	queue_redraw()


func look_up() -> void:
	if state == State.SLEEPING:
		return
	_start_reaction(_Reaction.LOOK_UP, LOOK_UP_DURATION_SEC)


func yawn() -> void:
	if state == State.SLEEPING:
		return
	_start_reaction(_Reaction.YAWN, YAWN_DURATION_SEC)


func _start_reaction(kind: _Reaction, duration: float) -> void:
	_kill_reaction_tween()
	if _reaction_timer != null:
		_reaction_timer.stop()
	_is_blinking = false
	_reaction = kind

	if not is_inside_tree():
		_reaction_amount = 1.0
		queue_redraw()
		return

	if _should_reduce_motion():
		_reaction_amount = 1.0
		queue_redraw()
		if _reaction_timer != null:
			_reaction_timer.start(duration)
		return

	var ease_in: float = 0.11
	var ease_out: float = 0.15
	var hold: float = maxf(duration - ease_in - ease_out, 0.1)
	_reaction_amount = 0.0
	queue_redraw()
	_reaction_tween = create_tween()
	_reaction_tween.tween_property(self, "_reaction_amount", 1.0, ease_in) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_reaction_tween.tween_interval(hold)
	_reaction_tween.tween_property(self, "_reaction_amount", 0.0, ease_out) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_reaction_tween.tween_callback(_on_reaction_timeout)


func _clear_reaction() -> void:
	_kill_reaction_tween()
	if _reaction_timer != null:
		_reaction_timer.stop()
	_reaction = _Reaction.NONE
	_reaction_amount = 0.0


func _kill_reaction_tween() -> void:
	if _reaction_tween != null and _reaction_tween.is_valid():
		_reaction_tween.kill()
	_reaction_tween = null


func _on_reaction_timeout() -> void:
	_reaction = _Reaction.NONE
	_reaction_amount = 0.0
	_reaction_tween = null
	queue_redraw()


func _on_theme_changed(_is_night: bool) -> void:
	queue_redraw()


func _on_blink_timeout() -> void:
	if _is_blinking:
		_is_blinking = false
		queue_redraw()
		_schedule_next_blink(false)
		return

	if state == State.WAITING and _reaction == _Reaction.NONE and not _should_reduce_motion():
		_is_blinking = true
		queue_redraw()
		if _blink_timer != null:
			_blink_timer.start(BLINK_DURATION_SEC)
	else:
		_schedule_next_blink(false)


func _schedule_next_blink(initial: bool) -> void:
	if _blink_timer == null or not is_inside_tree():
		return
	var min_wait: float = 1.5 if initial else BLINK_MIN_SEC
	_blink_timer.start(_rng.randf_range(min_wait, BLINK_MAX_SEC))


func _should_reduce_motion() -> bool:
	var sm: Node = get_node_or_null("/root/SaveManager")
	if sm != null and sm.has_method("get_value"):
		return bool(sm.call("get_value", "settings.reduce_motion", false))
	return false


func _get_palette() -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null("/root/Palette")


func _is_night_mode() -> bool:
	var palette_node: Node = _get_palette()
	if palette_node != null and palette_node.has_method("is_night"):
		return bool(palette_node.call("is_night"))
	return false


func _outline_color() -> Color:
	# Always dark brown (#4A3B32 from Palette.DAY["text"]) so cats and badges
	# stay crisp and readable in both day and night modes.
	var palette_node: Node = _get_palette()
	if palette_node != null:
		var day_dict: Variant = palette_node.get("DAY")
		if day_dict is Dictionary and (day_dict as Dictionary).has("text"):
			return (day_dict as Dictionary)["text"] as Color
	return Color("#4A3B32")


func _badge_fill_color() -> Color:
	var palette_node: Node = _get_palette()
	var base: Color = Color("#FFF6EC")
	if palette_node != null:
		var day_dict: Variant = palette_node.get("DAY")
		if day_dict is Dictionary and (day_dict as Dictionary).has("bg"):
			base = (day_dict as Dictionary)["bg"] as Color
	if _is_night_mode():
		var lamp: Color = _night_lamp_color()
		return base.lerp(lamp, 0.14)
	return base.lightened(0.45)


func _night_lamp_color() -> Color:
	var palette_node: Node = _get_palette()
	if palette_node != null:
		var night_dict: Variant = palette_node.get("NIGHT")
		if night_dict is Dictionary and (night_dict as Dictionary).has("lamp"):
			return (night_dict as Dictionary)["lamp"] as Color
	return Color("#FFD98E")


func _fur_color() -> Color:
	var idx: int = 0
	if cat != null:
		# Non-zero mod 6 for every orthogonal & diagonal neighbor offset.
		idx = posmod(cat.pos.x * 5 + cat.pos.y * 2, FUR_PALETTE.size())
	var col: Color = FUR_PALETTE[idx]
	if _is_night_mode():
		col = col.lerp(_night_lamp_color(), 0.10)
		col = Color.from_hsv(col.h, col.s * 0.90, col.v * 0.94, 1.0)
	return col


func _draw() -> void:
	if cat == null:
		return
	var s: float = minf(size.x, size.y)
	if s < 8.0:
		return

	var cx: float = size.x * 0.5
	var top_y: float = (size.y - s) * 0.5
	var outline: Color = _outline_color()
	var fur: Color = _fur_color()
	var lw: float = clampf(s * 0.028, 1.5, 3.0)

	# Kittens render slightly more compact and cozy.
	var body_scale: float = 0.90 if cat.kind == CatDataScript.Kind.KITTEN else 1.0
	var ground_y: float = top_y + s * 0.89

	_draw_shadow(Vector2(cx, ground_y), s * 0.29 * body_scale, s * 0.060 * body_scale, outline)
	_draw_tail(cx, top_y, s, body_scale, fur, outline, lw)
	_draw_body(cx, top_y, s, body_scale, fur, outline, lw)
	_draw_head_and_face(cx, top_y, s, body_scale, fur, outline, lw)
	_draw_badge(cx, top_y, s, outline, lw)
	_draw_kind_badge(cx, top_y, s, outline, lw)
	if state == State.SLEEPING:
		_draw_sleep_z(cx, top_y, s, outline)


func _draw_shadow(center: Vector2, rx: float, ry: float, outline: Color) -> void:
	var shadow_col: Color = Color(outline.r, outline.g, outline.b, 0.15)
	var pts: PackedVector2Array = _ellipse_points(center, rx, ry, 24)
	draw_colored_polygon(pts, shadow_col)


func _draw_tail(
	cx: float,
	top_y: float,
	s: float,
	body_scale: float,
	fur: Color,
	outline: Color,
	lw: float
) -> void:
	var tail_thick: float = clampf(s * 0.068 * body_scale, 3.2, 8.5)
	var pts: PackedVector2Array = PackedVector2Array()
	var tail_fur: Color = fur.darkened(0.06)

	if state == State.SLEEPING:
		# Snug curled tail wrapped softly along the lower-right side.
		pts = _sample_cubic_bezier(
			Vector2(cx + s * 0.21 * body_scale, top_y + s * 0.80),
			Vector2(cx + s * 0.35 * body_scale, top_y + s * 0.82),
			Vector2(cx + s * 0.34 * body_scale, top_y + s * 0.90),
			Vector2(cx + s * 0.19 * body_scale, top_y + s * 0.885),
			14
		)
	elif state == State.RESTLESS:
		# Lifted, swishing S-curve tail.
		pts = _sample_cubic_bezier(
			Vector2(cx + s * 0.21 * body_scale, top_y + s * 0.77),
			Vector2(cx + s * 0.39 * body_scale, top_y + s * 0.74),
			Vector2(cx + s * 0.32 * body_scale, top_y + s * 0.58),
			Vector2(cx + s * 0.39 * body_scale, top_y + s * 0.51),
			16
		)
	else:
		# Relaxed curved question-mark tail resting beside the loaf (perks up slightly on look_up).
		var perk: float = _reaction_amount if _reaction == _Reaction.LOOK_UP else 0.0
		pts = _sample_cubic_bezier(
			Vector2(cx + s * 0.21 * body_scale, top_y + s * 0.79),
			Vector2(cx + s * 0.37 * body_scale, top_y + s * (0.80 - 0.02 * perk)),
			Vector2(cx + s * 0.38 * body_scale, top_y + s * (0.65 - 0.04 * perk)),
			Vector2(cx + s * (0.31 + 0.02 * perk) * body_scale, top_y + s * (0.61 - 0.055 * perk)),
			14
		)

	var outer_w: float = tail_thick + lw * 2.0
	draw_polyline(pts, outline, outer_w, true)
	draw_circle(pts[pts.size() - 1], outer_w * 0.5, outline)
	draw_polyline(pts, tail_fur, tail_thick, true)
	draw_circle(pts[pts.size() - 1], tail_thick * 0.5, tail_fur)


func _draw_body(
	cx: float,
	top_y: float,
	s: float,
	body_scale: float,
	fur: Color,
	outline: Color,
	lw: float
) -> void:
	var body_y: float = top_y + s * (0.765 if state == State.SLEEPING else 0.75)
	var rx: float = s * (0.285 if state == State.SLEEPING else 0.262) * body_scale
	var ry: float = s * (0.148 if state == State.SLEEPING else 0.158) * body_scale
	var body_center: Vector2 = Vector2(cx, body_y)

	var body_pts: PackedVector2Array = _ellipse_points(body_center, rx, ry, 28)
	draw_colored_polygon(body_pts, fur)

	# Soft lighter chest/belly patch.
	var belly_col: Color = fur.lightened(0.32)
	var belly_pts: PackedVector2Array = _ellipse_points(
		Vector2(cx, body_y + ry * 0.14),
		rx * 0.56,
		ry * 0.60,
		20
	)
	draw_colored_polygon(belly_pts, belly_col)

	draw_polyline(_close_polyline(body_pts), outline, lw, true)

	# Two tiny tucked front paws at the base of the loaf.
	var paw_rx: float = s * 0.062 * body_scale
	var paw_ry: float = s * 0.042 * body_scale
	var paw_y: float = body_y + ry * 0.78
	var paw_dx: float = rx * 0.40
	var paw_col: Color = fur.lightened(0.22)
	for side: float in [-1.0, 1.0]:
		var paw_center: Vector2 = Vector2(cx + side * paw_dx, paw_y)
		var paw_pts: PackedVector2Array = _ellipse_points(paw_center, paw_rx, paw_ry, 16)
		draw_colored_polygon(paw_pts, paw_col)
		draw_polyline(_close_polyline(paw_pts), outline, lw * 0.9, true)


func _draw_head_and_face(
	cx: float,
	top_y: float,
	s: float,
	body_scale: float,
	fur: Color,
	outline: Color,
	lw: float
) -> void:
	var look_amt: float = _reaction_amount if _reaction == _Reaction.LOOK_UP else 0.0
	var yawn_amt: float = _reaction_amount if _reaction == _Reaction.YAWN else 0.0

	var head_y_frac: float = 0.635 if state == State.SLEEPING else 0.615
	head_y_frac -= 0.026 * look_amt + 0.010 * yawn_amt
	var hc: Vector2 = Vector2(cx, top_y + s * head_y_frac)
	var rx: float = s * 0.238 * body_scale * (1.0 + 0.035 * yawn_amt)
	var ry: float = s * 0.180 * body_scale * (1.0 + 0.02 * look_amt)

	# Ear base angles along the head ellipse (0 = right, -PI/2 = top, -PI = left).
	var t_l_outer: float = -2.62
	var t_l_inner: float = -1.94
	var t_r_inner: float = -1.20
	var t_r_outer: float = -0.52

	var left_tip: Vector2
	var right_tip: Vector2
	if state == State.RESTLESS:
		# Flattened "airplane" ears pinned sideways/back.
		left_tip = hc + Vector2(-rx * 1.24, -ry * 0.84)
		right_tip = hc + Vector2(rx * 1.24, -ry * 0.84)
	elif state == State.SLEEPING:
		# Soft slightly relaxed ears.
		left_tip = hc + Vector2(-rx * 0.84, -ry * 1.34)
		right_tip = hc + Vector2(rx * 0.84, -ry * 1.34)
	else:
		# Perky triangular kitty ears; perk slightly on look_up, relax outward on yawn.
		var ear_x: float = lerpf(0.78, 0.72, look_amt)
		var ear_y: float = lerpf(1.40, 1.44, look_amt)
		ear_x = lerpf(ear_x, 0.98, yawn_amt)
		ear_y = lerpf(ear_y, 1.18, yawn_amt)
		left_tip = hc + Vector2(-rx * ear_x, -ry * ear_y)
		right_tip = hc + Vector2(rx * ear_x, -ry * ear_y)

	# Build one seamless silhouette combining forehead, right ear, cheeks/chin, and left ear.
	var silhouette: PackedVector2Array = PackedVector2Array()
	_append_ellipse_arc(silhouette, hc, rx, ry, t_l_inner, t_r_inner, 8)
	_append_rounded_tip(
		silhouette,
		_ellipse_pt(hc, rx, ry, t_r_inner),
		right_tip,
		_ellipse_pt(hc, rx, ry, t_r_outer)
	)
	_append_ellipse_arc(silhouette, hc, rx, ry, t_r_outer, t_l_outer + TAU, 22)
	_append_rounded_tip(
		silhouette,
		_ellipse_pt(hc, rx, ry, t_l_outer),
		left_tip,
		_ellipse_pt(hc, rx, ry, t_l_inner)
	)

	draw_colored_polygon(silhouette, fur)

	# Soft inner-ear blush triangles.
	var inner_ear_col: Color = Color("#F4B6BF").lerp(fur, 0.25)
	_draw_inner_ear(
		_ellipse_pt(hc, rx, ry, t_l_outer),
		left_tip,
		_ellipse_pt(hc, rx, ry, t_l_inner),
		inner_ear_col
	)
	_draw_inner_ear(
		_ellipse_pt(hc, rx, ry, t_r_inner),
		right_tip,
		_ellipse_pt(hc, rx, ry, t_r_outer),
		inner_ear_col
	)

	# Subtle warm forehead tabby marks.
	var stripe_col: Color = fur.darkened(0.16)
	var stripe_w: float = maxf(lw * 0.85, 1.3)
	for idx: int in [-1, 0, 1]:
		var sx: float = hc.x + float(idx) * rx * 0.16
		var sy_top: float = hc.y - ry * 0.86
		var sy_bot: float = hc.y - ry * (0.56 if idx == 0 else 0.64)
		draw_line(Vector2(sx, sy_top), Vector2(sx, sy_bot), stripe_col, stripe_w, true)

	# Seamless head + ears outline.
	draw_polyline(_close_polyline(silhouette), outline, lw, true)

	# Soft rosy cheeks.
	var blush_col: Color = Color("#F49AA6")
	blush_col.a = clampf(0.42 + 0.12 * look_amt + 0.10 * yawn_amt, 0.0, 0.70)
	for side: float in [-1.0, 1.0]:
		var cheek_c: Vector2 = hc + Vector2(side * rx * 0.56, ry * (0.24 - 0.04 * look_amt))
		draw_colored_polygon(_ellipse_points(cheek_c, rx * 0.18, ry * 0.12, 12), blush_col)

	# Delicate whiskers on left & right cheeks.
	var whisker_col: Color = Color(outline.r, outline.g, outline.b, 0.62)
	var whisker_w: float = maxf(lw * 0.55, 1.0)
	for side: float in [-1.0, 1.0]:
		var w_start_1: Vector2 = hc + Vector2(side * rx * 0.72, ry * 0.12)
		var w_end_1: Vector2 = hc + Vector2(side * rx * 1.12, ry * 0.02)
		var w_start_2: Vector2 = hc + Vector2(side * rx * 0.72, ry * 0.26)
		var w_end_2: Vector2 = hc + Vector2(side * rx * 1.12, ry * 0.30)
		draw_line(w_start_1, w_end_1, whisker_col, whisker_w, true)
		draw_line(w_start_2, w_end_2, whisker_col, whisker_w, true)

	# Eyes.
	var eye_dx: float = rx * 0.39
	var eye_y: float = hc.y + ry * (0.02 - 0.09 * look_amt - 0.03 * yawn_amt)
	var eye_r: float = clampf(s * 0.039 * body_scale, 2.2, 5.4)

	if state == State.SLEEPING:
		# Peaceful downward-curved closed eyes.
		for side: float in [-1.0, 1.0]:
			var ec: Vector2 = Vector2(hc.x + side * eye_dx, eye_y - eye_r * 0.15)
			var arc_pts: PackedVector2Array = PackedVector2Array()
			_append_ellipse_arc(arc_pts, ec, eye_r * 1.25, eye_r * 0.95, 0.25, PI - 0.25, 10)
			draw_polyline(arc_pts, outline, lw * 0.95, true)
	elif yawn_amt > 0.22:
		# Tight cozy squeezed-shut yawn squints (> <).
		var sq_w: float = eye_r * 1.25 * clampf(yawn_amt, 0.5, 1.0)
		var sq_h: float = eye_r * 0.78 * clampf(yawn_amt, 0.5, 1.0)
		for side: float in [-1.0, 1.0]:
			var ec: Vector2 = Vector2(hc.x + side * eye_dx, eye_y)
			var outer_x: float = ec.x + side * sq_w * 0.85
			var inner_x: float = ec.x - side * sq_w * 0.85
			var squint_pts: PackedVector2Array = PackedVector2Array([
				Vector2(outer_x, ec.y - sq_h),
				Vector2(inner_x, ec.y),
				Vector2(outer_x, ec.y + sq_h),
			])
			draw_polyline(squint_pts, outline, lw * 0.98, true)
	elif _is_blinking:
		# Happy gentle blink arcs.
		for side: float in [-1.0, 1.0]:
			var ec: Vector2 = Vector2(hc.x + side * eye_dx, eye_y + eye_r * 0.25)
			var arc_pts: PackedVector2Array = PackedVector2Array()
			_append_ellipse_arc(arc_pts, ec, eye_r * 1.2, eye_r * 0.75, PI + 0.35, TAU - 0.35, 10)
			draw_polyline(arc_pts, outline, lw * 0.95, true)
	else:
		# Open bright eyes with warm cream highlight sparkle (widen & double-sparkle on look_up).
		var glint_col: Color = _badge_fill_color()
		var eff_eye_r: float = eye_r * (1.0 + 0.36 * look_amt)
		for side: float in [-1.0, 1.0]:
			var ec: Vector2 = Vector2(hc.x + side * eye_dx, eye_y)
			draw_circle(ec, eff_eye_r, outline)
			var glint_r: float = maxf(eff_eye_r * lerpf(0.28, 0.35, look_amt), 0.8)
			var glint_off: Vector2 = Vector2(-eff_eye_r * 0.28, -eff_eye_r * lerpf(0.30, 0.38, look_amt))
			draw_circle(ec + glint_off, glint_r, glint_col)
			if look_amt > 0.25:
				var tiny_glint_r: float = maxf(eff_eye_r * 0.17 * look_amt, 0.6)
				draw_circle(ec + Vector2(eff_eye_r * 0.28, eff_eye_r * 0.24), tiny_glint_r, glint_col)

		if state == State.RESTLESS or cat.kind == CatDataScript.Kind.GRUMPY:
			# Little furrowed brows for restless or grumpy cats.
			for side: float in [-1.0, 1.0]:
				var brow_outer: Vector2 = Vector2(hc.x + side * (eye_dx + eff_eye_r * 1.15), eye_y - eff_eye_r * 1.55)
				var brow_inner: Vector2 = Vector2(hc.x + side * (eye_dx - eff_eye_r * 0.95), eye_y - eff_eye_r * 0.95)
				draw_line(brow_outer, brow_inner, outline, lw * 0.85, true)
		elif look_amt > 0.25:
			# Subtle lifted curious eyebrow arches when looking up toward the finger.
			for side: float in [-1.0, 1.0]:
				var bc: Vector2 = Vector2(hc.x + side * eye_dx, eye_y - eff_eye_r * 1.38)
				var brow_arc: PackedVector2Array = PackedVector2Array()
				_append_ellipse_arc(brow_arc, bc, eff_eye_r * 0.82, eff_eye_r * 0.42, PI + 0.35, TAU - 0.35, 8)
				draw_polyline(brow_arc, Color(outline.r, outline.g, outline.b, 0.72 * look_amt), maxf(lw * 0.65, 1.1), true)

	# Tiny pink triangle nose.
	var nose_y: float = hc.y + ry * (0.22 - 0.08 * look_amt - 0.06 * yawn_amt)
	var nose_w: float = maxf(rx * 0.14, 2.0)
	var nose_h: float = maxf(ry * 0.12, 1.6)
	var nose_pts: PackedVector2Array = PackedVector2Array([
		Vector2(hc.x - nose_w, nose_y - nose_h * 0.45),
		Vector2(hc.x + nose_w, nose_y - nose_h * 0.45),
		Vector2(hc.x, nose_y + nose_h * 0.65),
	])
	var nose_col: Color = Color("#EA8FA0")
	draw_colored_polygon(nose_pts, nose_col)

	# Kitty mouth: open rosy yawn mouth when yawning, wavy frown when restless, :3 otherwise.
	var mouth_w: float = maxf(lw * 0.72, 1.2)
	if yawn_amt > 0.20:
		var open_scale: float = clampf(yawn_amt, 0.25, 1.0)
		var mouth_c: Vector2 = Vector2(hc.x, nose_y + ry * 0.33)
		var mouth_rx: float = maxf(rx * 0.23 * open_scale, 2.5)
		var mouth_ry: float = maxf(ry * 0.30 * open_scale, 3.0)
		var mouth_pts: PackedVector2Array = _ellipse_points(mouth_c, mouth_rx, mouth_ry, 20)
		var cavity_col: Color = Color("#9B4A59")
		if _is_night_mode():
			cavity_col = cavity_col.darkened(0.10)
		draw_colored_polygon(mouth_pts, cavity_col)

		# Soft pink tongue tucked inside the lower half of the yawn.
		var tongue_c: Vector2 = Vector2(hc.x, mouth_c.y + mouth_ry * 0.40)
		var tongue_pts: PackedVector2Array = _ellipse_points(tongue_c, mouth_rx * 0.68, mouth_ry * 0.48, 16)
		var tongue_col: Color = Color("#F49AA8")
		if _is_night_mode():
			tongue_col = tongue_col.darkened(0.06)
		draw_colored_polygon(tongue_pts, tongue_col)
		draw_polyline(_close_polyline(mouth_pts), outline, maxf(lw * 0.85, 1.3), true)
	elif state == State.RESTLESS:
		var frown_pts: PackedVector2Array = PackedVector2Array()
		_append_ellipse_arc(
			frown_pts,
			Vector2(hc.x, nose_y + nose_h * 2.1),
			nose_w * 1.35,
			nose_h * 0.95,
			PI + 0.45,
			TAU - 0.45,
			8
		)
		draw_polyline(frown_pts, outline, mouth_w, true)
	else:
		var mouth_r: float = nose_w * 0.95
		var mouth_y: float = nose_y + nose_h * 0.65
		var left_m: PackedVector2Array = PackedVector2Array()
		_append_ellipse_arc(left_m, Vector2(hc.x - mouth_r, mouth_y), mouth_r, mouth_r * 0.8, 0.15, PI - 0.2, 8)
		var right_m: PackedVector2Array = PackedVector2Array()
		_append_ellipse_arc(right_m, Vector2(hc.x + mouth_r, mouth_y), mouth_r, mouth_r * 0.8, 0.2, PI - 0.15, 8)
		draw_polyline(left_m, outline, mouth_w, true)
		draw_polyline(right_m, outline, mouth_w, true)


func _draw_badge(
	cx: float,
	top_y: float,
	s: float,
	outline: Color,
	lw: float
) -> void:
	var badge_r: float = clampf(s * 0.16, 11.2, 20.5)
	var badge_c: Vector2 = Vector2(cx, top_y + maxf(s * 0.195, badge_r + 3.0))

	var fill: Color = _badge_fill_color()
	if cat.kind == CatDataScript.Kind.MYSTERY:
		# Subtle lavender tint on the badge for mystery cats while keeping high contrast.
		fill = fill.lerp(Color("#DDD0F7"), 0.35)

	# Soft drop shadow under badge for separation over any blanket.
	draw_circle(badge_c + Vector2(0.0, maxf(s * 0.014, 1.0)), badge_r, Color(outline.r, outline.g, outline.b, 0.18))
	draw_circle(badge_c, badge_r, fill)
	draw_arc(badge_c, badge_r, 0.0, TAU, 32, outline, lw, true)

	var label: String = "?" if cat.kind == CatDataScript.Kind.MYSTERY else str(cat.number)
	var font: Font = ThemeDB.fallback_font
	if font == null:
		return

	var size_scale: float = 1.40 if label.length() == 1 else 1.12
	var font_size: int = maxi(int(round(badge_r * size_scale)), 12)
	var text_size: Vector2 = font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size)
	var ascent: float = font.get_ascent(font_size)
	var descent: float = font.get_descent(font_size)
	var text_pos: Vector2 = Vector2(
		badge_c.x - text_size.x * 0.5,
		badge_c.y + (ascent - descent) * 0.44
	)
	# Subtle 1 px same-color stroke makes digits look warm and bold at small cell sizes.
	draw_string_outline(font, text_pos, label, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size, 1, outline)
	draw_string(font, text_pos, label, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size, outline)


func _draw_kind_badge(
	cx: float,
	top_y: float,
	s: float,
	outline: Color,
	lw: float
) -> void:
	if cat.kind == CatDataScript.Kind.NORMAL or cat.kind == CatDataScript.Kind.MYSTERY:
		return

	var badge_r: float = clampf(s * 0.16, 11.2, 20.5)
	var mini_r: float = clampf(s * 0.10, 7.0, 12.8)
	var badge_y: float = top_y + maxf(s * 0.195, badge_r + 3.0)
	var gap: float = maxf(s * 0.024, 1.5)
	var mini_x: float = cx - badge_r - mini_r - gap
	mini_x = maxf(mini_x, mini_r + 4.0)
	var c: Vector2 = Vector2(mini_x, badge_y)

	var fill: Color = _badge_fill_color()
	draw_circle(c + Vector2(0.0, 1.0), mini_r, Color(outline.r, outline.g, outline.b, 0.16))
	draw_circle(c, mini_r, fill)
	draw_arc(c, mini_r, 0.0, TAU, 24, outline, maxf(lw * 0.8, 1.3), true)

	var icon_r: float = mini_r * 0.54
	var icon_lw: float = maxf(lw * 0.85, 1.4)

	match cat.kind:
		CatDataScript.Kind.BOX:
			var sq_half: float = icon_r * 0.82
			var sq: Rect2 = Rect2(c - Vector2(sq_half, sq_half), Vector2(sq_half * 2.0, sq_half * 2.0))
			draw_rect(sq, outline, false, icon_lw, true)
		CatDataScript.Kind.LONG:
			var lx: float = c.x - icon_r * 1.05
			var rx_p: float = c.x + icon_r * 1.05
			var head: float = icon_r * 0.55
			draw_line(Vector2(lx, c.y), Vector2(rx_p, c.y), outline, icon_lw, true)
			draw_polyline(PackedVector2Array([
				Vector2(lx + head, c.y - head * 0.75),
				Vector2(lx, c.y),
				Vector2(lx + head, c.y + head * 0.75),
			]), outline, icon_lw, true)
			draw_polyline(PackedVector2Array([
				Vector2(rx_p - head, c.y - head * 0.75),
				Vector2(rx_p, c.y),
				Vector2(rx_p - head, c.y + head * 0.75),
			]), outline, icon_lw, true)
		CatDataScript.Kind.GRUMPY:
			# Crisp lightning bolt.
			var bolt: PackedVector2Array = PackedVector2Array([
				c + Vector2(icon_r * 0.25, -icon_r * 1.05),
				c + Vector2(-icon_r * 0.55, icon_r * 0.08),
				c + Vector2(icon_r * 0.12, icon_r * 0.08),
				c + Vector2(-icon_r * 0.25, icon_r * 1.05),
			])
			draw_polyline(bolt, outline, icon_lw, true)
		CatDataScript.Kind.SOCIAL:
			_draw_heart_icon(c, icon_r * 1.05, Color("#E4788A"))
		CatDataScript.Kind.TWIN:
			var tr_r: float = icon_r * 0.56
			draw_arc(c + Vector2(-tr_r * 0.7, 0.0), tr_r, 0.0, TAU, 16, outline, icon_lw, true)
			draw_arc(c + Vector2(tr_r * 0.7, 0.0), tr_r, 0.0, TAU, 16, outline, icon_lw, true)
		CatDataScript.Kind.KITTEN:
			# Tiny paw print.
			draw_circle(c + Vector2(0.0, icon_r * 0.35), icon_r * 0.44, outline)
			draw_circle(c + Vector2(-icon_r * 0.55, -icon_r * 0.25), icon_r * 0.24, outline)
			draw_circle(c + Vector2(0.0, -icon_r * 0.52), icon_r * 0.24, outline)
			draw_circle(c + Vector2(icon_r * 0.55, -icon_r * 0.25), icon_r * 0.24, outline)
		CatDataScript.Kind.MOTHER:
			_draw_heart_icon(c, icon_r * 1.1, outline)
		CatDataScript.Kind.WINDOW:
			# Tiny sun with crisp separated rays.
			draw_circle(c, icon_r * 0.38, outline)
			for i: int in range(8):
				var ang: float = float(i) * (TAU / 8.0)
				var dir: Vector2 = Vector2(cos(ang), sin(ang))
				draw_line(c + dir * (icon_r * 0.66), c + dir * (icon_r * 1.08), outline, maxf(icon_lw * 0.72, 1.1), true)
		CatDataScript.Kind.SLEEPY:
			# Crisp crescent moon drawn with circle + inner badge-fill cutout (no self-intersecting polygon).
			draw_circle(c, icon_r * 0.86, outline)
			draw_circle(c + Vector2(icon_r * 0.40, -icon_r * 0.14), icon_r * 0.72, fill)
		CatDataScript.Kind.MIRROR:
			draw_line(c + Vector2(0.0, -icon_r), c + Vector2(0.0, icon_r), outline, icon_lw, true)
			draw_colored_polygon(PackedVector2Array([
				c + Vector2(-icon_r * 0.28, -icon_r * 0.55),
				c + Vector2(-icon_r * 0.95, 0.0),
				c + Vector2(-icon_r * 0.28, icon_r * 0.55),
			]), outline)
			draw_colored_polygon(PackedVector2Array([
				c + Vector2(icon_r * 0.28, -icon_r * 0.55),
				c + Vector2(icon_r * 0.95, 0.0),
				c + Vector2(icon_r * 0.28, icon_r * 0.55),
			]), outline)


func _draw_sleep_z(cx: float, top_y: float, s: float, outline: Color) -> void:
	var font: Font = ThemeDB.fallback_font
	if font == null:
		return
	var z_size_1: int = maxi(int(round(s * 0.16)), 11)
	var z_size_2: int = maxi(int(round(s * 0.115)), 9)
	var halo_col: Color = _badge_fill_color()

	var p1: Vector2 = Vector2(cx + s * 0.22, top_y + s * 0.38)
	var p2: Vector2 = Vector2(cx + s * 0.33, top_y + s * 0.25)

	draw_string_outline(font, p1, "z", HORIZONTAL_ALIGNMENT_LEFT, -1.0, z_size_1, 4, halo_col)
	draw_string(font, p1, "z", HORIZONTAL_ALIGNMENT_LEFT, -1.0, z_size_1, outline)
	draw_string_outline(font, p2, "z", HORIZONTAL_ALIGNMENT_LEFT, -1.0, z_size_2, 3, halo_col)
	draw_string(font, p2, "z", HORIZONTAL_ALIGNMENT_LEFT, -1.0, z_size_2, outline)


func _draw_heart_icon(center: Vector2, r: float, col: Color) -> void:
	var pts: PackedVector2Array = PackedVector2Array()
	var steps: int = 20
	for i: int in range(steps):
		var t: float = float(i) / float(steps) * TAU
		var hx: float = 16.0 * pow(sin(t), 3.0)
		var hy: float = -(13.0 * cos(t) - 5.0 * cos(2.0 * t) - 2.0 * cos(3.0 * t) - cos(4.0 * t))
		pts.append(center + Vector2(hx, hy) * (r / 16.0))
	draw_colored_polygon(pts, col)


func _draw_inner_ear(base_a: Vector2, tip: Vector2, base_b: Vector2, col: Color) -> void:
	var mid_base: Vector2 = (base_a + base_b) * 0.5
	var p_a: Vector2 = mid_base.lerp(base_a, 0.58).lerp(tip, 0.14)
	var p_b: Vector2 = mid_base.lerp(base_b, 0.58).lerp(tip, 0.14)
	var p_tip: Vector2 = mid_base.lerp(tip, 0.72)
	draw_colored_polygon(PackedVector2Array([p_a, p_tip, p_b]), col)


func _append_rounded_tip(
	target: PackedVector2Array,
	base_a: Vector2,
	tip: Vector2,
	base_b: Vector2
) -> void:
	target.append(base_a.lerp(tip, 0.82))
	target.append(tip.lerp((base_a + base_b) * 0.5, 0.08))
	target.append(base_b.lerp(tip, 0.82))


func _ellipse_pt(center: Vector2, rx: float, ry: float, angle: float) -> Vector2:
	return center + Vector2(cos(angle) * rx, sin(angle) * ry)


func _ellipse_points(center: Vector2, rx: float, ry: float, segments: int) -> PackedVector2Array:
	var pts: PackedVector2Array = PackedVector2Array()
	pts.resize(segments)
	for i: int in range(segments):
		var t: float = float(i) / float(segments) * TAU
		pts[i] = _ellipse_pt(center, rx, ry, t)
	return pts


func _append_ellipse_arc(
	target: PackedVector2Array,
	center: Vector2,
	rx: float,
	ry: float,
	start_angle: float,
	end_angle: float,
	segments: int
) -> void:
	for i: int in range(segments + 1):
		var frac: float = float(i) / float(segments)
		var ang: float = lerpf(start_angle, end_angle, frac)
		target.append(_ellipse_pt(center, rx, ry, ang))


func _close_polyline(pts: PackedVector2Array) -> PackedVector2Array:
	var closed: PackedVector2Array = pts.duplicate()
	if not closed.is_empty():
		closed.append(closed[0])
	return closed


func _sample_cubic_bezier(
	p0: Vector2,
	p1: Vector2,
	p2: Vector2,
	p3: Vector2,
	segments: int
) -> PackedVector2Array:
	var pts: PackedVector2Array = PackedVector2Array()
	pts.resize(segments + 1)
	for i: int in range(segments + 1):
		var t: float = float(i) / float(segments)
		var u: float = 1.0 - t
		pts[i] = (u * u * u) * p0 \
			+ (3.0 * u * u * t) * p1 \
			+ (3.0 * u * t * t) * p2 \
			+ (t * t * t) * p3
	return pts
