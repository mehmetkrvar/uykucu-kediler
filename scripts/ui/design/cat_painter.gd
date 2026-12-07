class_name CatPainter
extends RefCounted

## Redesign Stage 2: Unified warm-storybook procedural cat renderer (code-drawn, no images).
## Draws round, expressive, varied cats in three cozy poses (CURL, LOAF, SIT) from the
## CatCatalog / SignatureCats look Dictionary, with distinct coat patterns, ear/tail styles,
## accessories, breathing, blinking/closing eyes, yawning, ear twitch, tail sway, and
## cooler moonlight shading at night. Zero StyleBoxFlat allocations and zero transform side effects.

const _SignatureCats = preload("res://scripts/core/signature_cats.gd")
const _CatCatalog = preload("res://scripts/core/cat_catalog.gd")

enum Pose { CURL, LOAF, SIT }

const _DEFAULT_FUR: Color = Color("#FFF6E5")
const _DEFAULT_EYE: Color = Color("#5A8652")
const _CALICO_DARK: Color = Color("#45363B")
const _WARM_INK_DAY: Color = Color("#4D362B")
const _COOL_INK_NIGHT: Color = Color("#2C2242")
const _NIGHT_SHADE_TINT: Color = Color("#463E70")
const _DAY_SHADE_TINT: Color = Color("#9B6B52")
const _BLUSH_DAY: Color = Color("#F592A4")
const _BLUSH_NIGHT: Color = Color("#E588A4")
const _INNER_EAR_PINK: Color = Color("#F7B3C1")
const _NOSE_PINK: Color = Color("#EE8FA2")
const _YAWN_CAVITY: Color = Color("#9A485A")
const _YAWN_TONGUE: Color = Color("#F599AA")


## Returns a fresh look Dictionary for Pamuk: cream-white plush coat, pink inner ears,
## soft blue-grey eyes, fluffy tail, and cozy red scarf (&"scarf").
static func pamuk_look() -> Dictionary:
	var eyes: Array[Color] = [Color("#6A839A"), Color("#6A839A")]
	return {
		"fur": Color("#FFFBF4"),
		"pattern": _SignatureCats.PATTERN_PLUSH,
		"pattern_color": Color("#F49AA8"),
		"inner_ear": Color("#F7B2C0"),
		"eyes": eyes,
		"accessory": _SignatureCats.ACCESSORY_SCARF,
		"ears": _SignatureCats.EARS_NORMAL,
		"tail": _SignatureCats.TAIL_FLUFFY,
	}


## Draws a storybook cat fitted inside a (size * 1.3) x size box centred on center,
## with feet / resting bottom at center.y + size * 0.5.
## state keys (all optional):
##   "pose": int (Pose, default SIT)
##   "breath": float (-1..1, body scale 1 +/- 0.025)
##   "eye_open": float (0..1, 0 = closed happy arcs; defaults to 0 for CURL else 1)
##   "yawn": float (0..1, mouth opens, eyes squeeze, head tilts up)
##   "ear_twitch": float (-1..1)
##   "tail": float (-1..1, sway)
##   "facing": int (1 or -1, default 1)
##   "alpha": float (0..1, default 1)
##   "night": bool (default false, cooler moonlight shading)
static func draw_cat(
	ci: CanvasItem,
	center: Vector2,
	size: float,
	look: Dictionary,
	state: Dictionary = {}
) -> void:
	if ci == null or size <= 1.0:
		return

	var alpha: float = clampf(_dict_float(state, "alpha", 1.0), 0.0, 1.0)
	if alpha <= 0.002:
		return

	var pose: int = clampi(_dict_int(state, "pose", Pose.SIT), Pose.CURL, Pose.SIT)
	var breath: float = clampf(_dict_float(state, "breath", 0.0), -1.0, 1.0)
	var default_eye_open: float = 0.0 if pose == Pose.CURL else 1.0
	var eye_open: float = clampf(_dict_float(state, "eye_open", default_eye_open), 0.0, 1.0)
	var yawn_amt: float = clampf(_dict_float(state, "yawn", 0.0), 0.0, 1.0)
	var ear_twitch: float = clampf(_dict_float(state, "ear_twitch", 0.0), -1.0, 1.0)
	var tail_sway: float = clampf(_dict_float(state, "tail", 0.0), -1.0, 1.0)
	var facing_i: int = _dict_int(state, "facing", 1)
	var facing: float = -1.0 if facing_i < 0 else 1.0
	var night: bool = _dict_bool(state, "night", false)

	# Unpack look dictionary with safe fallbacks.
	var raw_fur: Color = _dict_color(look, "fur", _DEFAULT_FUR)
	var pat: StringName = _dict_string_name(look, "pattern", _SignatureCats.PATTERN_NONE)
	var raw_pat_col: Color = _dict_color(look, "pattern_color", raw_fur.darkened(0.22))
	var acc: StringName = _dict_string_name(look, "accessory", _SignatureCats.ACCESSORY_NONE)
	var ears_style: StringName = _dict_string_name(look, "ears", _SignatureCats.EARS_NORMAL)
	var tail_style: StringName = _dict_string_name(look, "tail", _SignatureCats.TAIL_NORMAL)
	var is_golden: bool = _dict_bool(look, "golden", false)
	var eye_pair: Array[Color] = _extract_eyes(look)

	var fur: Color = _apply_alpha(_shade_for_time(raw_fur, night), alpha)
	var pat_col: Color = _apply_alpha(_shade_for_time(raw_pat_col, night), alpha)
	var outline: Color = _outline_color(raw_fur, night, alpha)
	var back_shade: Color = _back_shade_color(raw_fur, night, alpha)
	var belly_col: Color = _belly_color(raw_fur, night, alpha)
	var calico_dark: Color = _apply_alpha(_shade_for_time(_CALICO_DARK, night), alpha)
	var eye_l: Color = _apply_alpha(_shade_accent(eye_pair[0], night), alpha)
	var eye_r: Color = _apply_alpha(_shade_accent(eye_pair[1], night), alpha)
	var custom_ear: Color = _dict_color(look, "inner_ear", _INNER_EAR_PINK)
	var inner_ear: Color = _inner_ear_color(raw_fur, raw_pat_col, custom_ear, pat, ears_style, night, alpha)
	var lw: float = clampf(size * 0.022, 1.5, 2.2)

	var style: Dictionary = {
		"fur": fur,
		"pat": pat,
		"pat_col": pat_col,
		"acc": acc,
		"ears": ears_style,
		"tail": tail_style,
		"outline": outline,
		"back_shade": back_shade,
		"belly": belly_col,
		"calico_dark": calico_dark,
		"eye_l": eye_l,
		"eye_r": eye_r,
		"inner_ear": inner_ear,
		"lw": lw,
		"alpha": alpha,
		"night": night,
	}

	var anim: Dictionary = {
		"pose": pose,
		"breath": breath,
		"eye_open": eye_open,
		"yawn": yawn_amt,
		"ear_twitch": ear_twitch,
		"tail": tail_sway,
		"facing": facing,
	}

	if is_golden:
		_draw_golden_halo(ci, center, size, alpha, night)

	# 1) Soft layered ground contact shadow resting along bottom edge (center.y + size * 0.5).
	_draw_ground_shadow(ci, center, size, pose, facing, night, alpha)

	# 2) Tail behind body for SIT and LOAF (CURL wraps tail in front after body).
	if pose != Pose.CURL:
		_draw_tail(ci, center, size, style, anim)

	# 3) Body, coat pattern, belly/back shading, paws.
	_draw_body_and_paws(ci, center, size, style, anim)

	# 4) Curled tail wraps snugly around the front of the body in CURL pose.
	if pose == Pose.CURL:
		_draw_tail(ci, center, size, style, anim)

	# 5) Round chubby head, ears, coat face markings, eyes, nose, mouth, blush, whiskers, head accessories.
	_draw_head_and_face(ci, center, size, style, anim)

	# 6) Neck accessories (scarf / bow) sit cleanly around the collar right beneath the chin.
	if acc == _SignatureCats.ACCESSORY_SCARF:
		_draw_scarf(ci, center, size, style, anim)
	elif acc == _CatCatalog.ACCESSORY_BOW:
		_draw_bow(ci, center, size, style, anim)

	if is_golden:
		_draw_golden_sparkles(ci, center, size, facing, alpha)


# --- Shadow & Golden Aura ------------------------------------------------------------------------

static func _draw_ground_shadow(
	ci: CanvasItem,
	center: Vector2,
	s: float,
	pose: int,
	facing: float,
	night: bool,
	alpha: float
) -> void:
	var sc: Vector2
	var rx: float
	var ry: float
	if pose == Pose.CURL:
		sc = Vector2(0.01 * s, 0.435 * s)
		rx = 0.47 * s
		ry = 0.062 * s
	elif pose == Pose.LOAF:
		sc = Vector2(0.02 * s, 0.440 * s)
		rx = 0.43 * s
		ry = 0.058 * s
	else:
		sc = Vector2(0.01 * s, 0.445 * s)
		rx = 0.37 * s
		ry = 0.054 * s

	var shadow_rgb: Color = Color("#120D24") if night else Color("#4A3428")
	var base_a: float = (0.20 if night else 0.14) * alpha
	var scales: Array[float] = [1.08, 0.96, 0.80]
	var weights: Array[float] = [0.30, 0.38, 0.44]
	for i: int in 3:
		var pts: PackedVector2Array = _ellipse_poly(sc, rx * scales[i], ry * scales[i], 24)
		var col: Color = Color(shadow_rgb.r, shadow_rgb.g, shadow_rgb.b, base_a * weights[i])
		ci.draw_colored_polygon(_map_poly(pts, center, facing), col)


static func _draw_golden_halo(ci: CanvasItem, center: Vector2, s: float, alpha: float, night: bool) -> void:
	var glow_c: Vector2 = center + Vector2(0.0, 0.04 * s)
	var boost: float = 1.25 if night else 1.0
	ci.draw_circle(glow_c, s * 0.56, Color(1.0, 0.86, 0.42, 0.10 * boost * alpha))
	ci.draw_circle(glow_c, s * 0.40, Color(1.0, 0.91, 0.56, 0.16 * boost * alpha))


static func _draw_golden_sparkles(
	ci: CanvasItem,
	center: Vector2,
	s: float,
	facing: float,
	alpha: float
) -> void:
	var specs: Array[Vector3] = [
		Vector3(-0.44, -0.26, 0.062),
		Vector3(0.46, -0.22, 0.054),
		Vector3(-0.48, 0.22, 0.044),
		Vector3(0.48, 0.20, 0.048),
	]
	var col: Color = Color(1.0, 0.93, 0.58, 0.88 * alpha)
	var core: Color = Color(1.0, 0.99, 0.86, 0.92 * alpha)
	for sp: Vector3 in specs:
		var pt: Vector2 = _map_pt(Vector2(sp.x * s, sp.y * s), center, facing)
		_draw_star4(ci, pt, sp.z * s, col)
		_draw_star4(ci, pt, sp.z * s * 0.45, core)


# --- Tail ----------------------------------------------------------------------------------------

static func _draw_tail(
	ci: CanvasItem,
	center: Vector2,
	s: float,
	style: Dictionary,
	anim: Dictionary
) -> void:
	var pose: int = int(anim["pose"])
	var sway: float = float(anim["tail"])
	var facing: float = float(anim["facing"])
	var tail_style: StringName = style["tail"] as StringName
	var pat: StringName = style["pat"] as StringName
	var fur: Color = style["fur"] as Color
	var pat_col: Color = style["pat_col"] as Color
	var outline: Color = style["outline"] as Color
	var lw: float = float(style["lw"])

	if tail_style == _SignatureCats.TAIL_BOBTAIL:
		_draw_bobtail(ci, center, s, style, anim)
		return

	var base_thick: float = clampf(s * 0.088, 3.6, 22.0)
	if tail_style == _SignatureCats.TAIL_FLUFFY or pat == _SignatureCats.PATTERN_PLUSH:
		base_thick *= 1.32
	elif tail_style == _SignatureCats.TAIL_AUBURN:
		base_thick *= 1.12

	var tail_col: Color = fur.darkened(0.05)
	if (
		tail_style == _SignatureCats.TAIL_AUBURN
		or pat == _SignatureCats.PATTERN_VAN
		or pat == _SignatureCats.PATTERN_POINTS
	):
		tail_col = pat_col
	tail_col.a = fur.a

	var p0: Vector2
	var p1: Vector2
	var p2: Vector2
	var p3: Vector2
	if pose == Pose.CURL:
		p0 = Vector2(0.39 * s, 0.27 * s)
		p1 = Vector2((0.52 + 0.025 * sway) * s, 0.39 * s)
		p2 = Vector2(0.31 * s, (0.478 + 0.012 * sway) * s)
		p3 = Vector2((0.02 + 0.030 * sway) * s, (0.438 - 0.014 * sway) * s)
	elif pose == Pose.LOAF:
		p0 = Vector2(0.35 * s, 0.35 * s)
		p1 = Vector2((0.53 + 0.035 * sway) * s, (0.35 - 0.015 * sway) * s)
		p2 = Vector2((0.56 + 0.050 * sway) * s, (0.20 - 0.035 * sway) * s)
		p3 = Vector2((0.44 + 0.055 * sway) * s, (0.14 - 0.030 * sway) * s)
	else:
		p0 = Vector2(0.24 * s, 0.38 * s)
		p1 = Vector2((0.50 + 0.040 * sway) * s, (0.36 - 0.020 * sway) * s)
		p2 = Vector2((0.54 + 0.065 * sway) * s, (0.12 - 0.045 * sway) * s)
		p3 = Vector2((0.40 + 0.075 * sway) * s, (0.02 - 0.035 * sway) * s)

	var local_pts: PackedVector2Array = _sample_cubic_bezier(p0, p1, p2, p3, 18)
	var pts: PackedVector2Array = _map_poly(local_pts, center, facing)
	var last_i: int = pts.size() - 1
	var outer_w: float = base_thick + lw * 2.0

	var is_fluffy: bool = tail_style == _SignatureCats.TAIL_FLUFFY or pat == _SignatureCats.PATTERN_PLUSH
	if is_fluffy:
		var fluff_idx: Array[int] = [int(last_i * 0.45), int(last_i * 0.68), int(last_i * 0.86), last_i]
		var fluff_rad: Array[float] = [0.60, 0.68, 0.70, 0.62]
		ci.draw_polyline(pts, outline, outer_w, true)
		ci.draw_circle(pts[last_i], outer_w * 0.5, outline)
		for fi: int in fluff_idx.size():
			ci.draw_circle(pts[fluff_idx[fi]], base_thick * fluff_rad[fi] + lw, outline)
		ci.draw_polyline(pts, tail_col, base_thick, true)
		ci.draw_circle(pts[last_i], base_thick * 0.5, tail_col)
		for fi: int in fluff_idx.size():
			ci.draw_circle(pts[fluff_idx[fi]], base_thick * fluff_rad[fi], tail_col)
		# Soft plush cream highlight puff near tip.
		var tip_hi: Color = tail_col.lightened(0.20)
		tip_hi.a = fur.a * 0.72
		ci.draw_circle(pts[last_i] + Vector2(0.0, -base_thick * 0.14), base_thick * 0.34, tip_hi)
	else:
		ci.draw_polyline(pts, outline, outer_w, true)
		ci.draw_circle(pts[last_i], outer_w * 0.5, outline)
		ci.draw_polyline(pts, tail_col, base_thick, true)
		ci.draw_circle(pts[last_i], base_thick * 0.5, tail_col)

	# Coat-specific tail markings so every pattern carries onto the tail.
	if pat == _SignatureCats.PATTERN_TABBY or pat == _SignatureCats.PATTERN_VAN:
		var ring_col: Color = pat_col.darkened(0.18) if pat == _SignatureCats.PATTERN_VAN else pat_col
		ring_col.a = fur.a * 0.90
		var ring_w: float = maxf(lw * 1.15, 1.8)
		for frac: float in [0.28, 0.50, 0.72, 0.88]:
			var idx: int = clampi(int(roundf(float(last_i) * frac)), 1, last_i - 1)
			var tang: Vector2 = (pts[idx + 1] - pts[idx - 1]).normalized()
			var perp: Vector2 = Vector2(-tang.y, tang.x) * (base_thick * 0.44)
			ci.draw_line(pts[idx] - perp, pts[idx] + perp, ring_col, ring_w, true)
	elif pat == _SignatureCats.PATTERN_CALICO:
		var mid_i: int = int(last_i * 0.58)
		var cal_dark: Color = style["calico_dark"] as Color
		ci.draw_circle(pts[mid_i], base_thick * 0.44, cal_dark)
		ci.draw_circle(pts[last_i], base_thick * 0.48, pat_col)
	elif pat == _SignatureCats.PATTERN_SPOTS:
		for frac: float in [0.34, 0.62, 0.84]:
			var idx: int = clampi(int(roundf(float(last_i) * frac)), 1, last_i - 1)
			ci.draw_circle(pts[idx], base_thick * 0.30, pat_col)
	elif pat == _CatCatalog.PATTERN_TUXEDO:
		# Formal tuxedo dip-dyed light tail tip.
		var tip_seg: PackedVector2Array = pts.slice(maxi(last_i - 3, 0), pts.size())
		if tip_seg.size() >= 2:
			ci.draw_polyline(tip_seg, pat_col, base_thick * 0.96, true)
		ci.draw_circle(pts[last_i], base_thick * 0.48, pat_col)
	elif pat == _SignatureCats.PATTERN_POINTS:
		var tip_dark: Color = pat_col.darkened(0.16)
		tip_dark.a = fur.a
		var tip_seg: PackedVector2Array = pts.slice(maxi(last_i - 5, 0), pts.size())
		if tip_seg.size() >= 2:
			ci.draw_polyline(tip_seg, tip_dark, base_thick * 0.94, true)
		ci.draw_circle(pts[last_i], base_thick * 0.47, tip_dark)
	elif pat == _CatCatalog.PATTERN_STARS:
		for frac: float in [0.46, 0.78]:
			var idx: int = clampi(int(roundf(float(last_i) * frac)), 1, last_i - 1)
			_draw_star4(ci, pts[idx], base_thick * 0.46, pat_col)
	elif tail_style == _SignatureCats.TAIL_AUBURN:
		var warm_tip: Color = tail_col.lightened(0.22)
		warm_tip.a = fur.a
		ci.draw_circle(pts[last_i], base_thick * 0.34, warm_tip)


static func _draw_bobtail(
	ci: CanvasItem,
	center: Vector2,
	s: float,
	style: Dictionary,
	anim: Dictionary
) -> void:
	var pose: int = int(anim["pose"])
	var sway: float = float(anim["tail"])
	var facing: float = float(anim["facing"])
	var fur: Color = style["fur"] as Color
	var pat: StringName = style["pat"] as StringName
	var pat_col: Color = style["pat_col"] as Color
	var outline: Color = style["outline"] as Color
	var lw: float = float(style["lw"])

	var bob_r: float = clampf(s * 0.092, 4.4, 24.0)
	var bob_local: Vector2
	if pose == Pose.CURL:
		bob_local = Vector2(0.45 * s, (0.24 - 0.015 * sway) * s)
	elif pose == Pose.LOAF:
		bob_local = Vector2(0.42 * s, (0.27 - 0.018 * sway) * s)
	else:
		bob_local = Vector2(0.32 * s, (0.31 - 0.022 * sway) * s)

	var bc: Vector2 = _map_pt(bob_local, center, facing)
	var puffs: Array[Vector2] = [
		Vector2(-bob_r * 0.38, -bob_r * 0.34),
		Vector2(bob_r * 0.36, -bob_r * 0.30),
		Vector2(bob_r * 0.42, bob_r * 0.22),
		Vector2(-bob_r * 0.16, bob_r * 0.38),
	]
	ci.draw_circle(bc, bob_r + lw, outline)
	for off: Vector2 in puffs:
		ci.draw_circle(bc + off, bob_r * 0.56 + lw, outline)
	ci.draw_circle(bc, bob_r, fur)
	for off: Vector2 in puffs:
		ci.draw_circle(bc + off, bob_r * 0.56, fur)
	if pat == _SignatureCats.PATTERN_CALICO:
		ci.draw_circle(bc + Vector2(bob_r * 0.24 * facing, -bob_r * 0.14), bob_r * 0.46, pat_col)
	elif pat == _SignatureCats.PATTERN_SPOTS:
		ci.draw_circle(bc + Vector2(bob_r * 0.18 * facing, -bob_r * 0.10), bob_r * 0.30, pat_col)


# --- Body, Patterns & Paws -----------------------------------------------------------------------

static func _draw_body_and_paws(
	ci: CanvasItem,
	center: Vector2,
	s: float,
	style: Dictionary,
	anim: Dictionary
) -> void:
	var pose: int = int(anim["pose"])
	var breath: float = float(anim["breath"])
	var facing: float = float(anim["facing"])
	var fur: Color = style["fur"] as Color
	var pat: StringName = style["pat"] as StringName
	var pat_col: Color = style["pat_col"] as Color
	var outline: Color = style["outline"] as Color
	var back_shade: Color = style["back_shade"] as Color
	var belly_col: Color = style["belly"] as Color
	var lw: float = float(style["lw"])

	var b_scale: float = 1.0 + breath * 0.025
	var plush_w: float = 1.06 if pat == _SignatureCats.PATTERN_PLUSH else 1.0
	var bc: Vector2
	var rx: float
	var ry: float
	var body_local: PackedVector2Array

	if pose == Pose.CURL:
		rx = 0.455 * s * b_scale * plush_w
		ry = 0.242 * s * b_scale
		bc = Vector2(0.03 * s, 0.448 * s - ry)
		body_local = _cozy_loaf_poly(bc, rx, ry, 0.16, 36)
	elif pose == Pose.LOAF:
		rx = 0.395 * s * b_scale * plush_w
		ry = 0.215 * s * b_scale
		bc = Vector2(0.03 * s, 0.446 * s - ry)
		body_local = _cozy_loaf_poly(bc, rx, ry, 0.20, 36)
	else:
		rx = 0.320 * s * b_scale * plush_w
		ry = 0.258 * s * b_scale
		bc = Vector2(0.0, 0.456 * s - ry)
		body_local = _seated_pear_poly(bc, rx, ry, 36)

	# Extra plush outer shoulder fluff puffs behind the body contour.
	if pat == _SignatureCats.PATTERN_PLUSH:
		_draw_plush_body_tufts(ci, center, bc, rx, ry, fur, outline, lw, facing)

	# Base body fill.
	ci.draw_colored_polygon(_map_poly(body_local, center, facing), fur)

	# Gentle storybook shading: darker cushioned back/flank + soft lighter belly.
	var shade_patch: PackedVector2Array = _ellipse_poly(
		bc + Vector2(rx * 0.34, -ry * 0.18),
		rx * 0.76,
		ry * 0.78,
		24
	)
	_draw_clipped_local(ci, shade_patch, body_local, back_shade, center, facing)

	if pat != _CatCatalog.PATTERN_TUXEDO and pat != _CatCatalog.PATTERN_BOOTS:
		var belly_off: Vector2 = Vector2(-rx * 0.12, ry * 0.18) if pose == Pose.LOAF else Vector2(0.0, ry * 0.20)
		var belly_rx: float = rx * (0.48 if pose == Pose.CURL else 0.56)
		var belly_ry: float = ry * (0.50 if pose == Pose.CURL else 0.62)
		var belly_patch: PackedVector2Array = _ellipse_poly(bc + belly_off, belly_rx, belly_ry, 22)
		_draw_clipped_local(ci, belly_patch, body_local, belly_col, center, facing)

	# Subtle warm moonlight/sunlight rim sheen along top curve of back.
	var hi_col: Color = Color(1.0, 0.98, 0.92, (0.16 if bool(style["night"]) else 0.22) * float(style["alpha"]))
	var hi_patch: PackedVector2Array = _ellipse_poly(
		bc + Vector2(rx * 0.10, -ry * 0.58),
		rx * 0.48,
		ry * 0.22,
		18
	)
	_draw_clipped_local(ci, hi_patch, body_local, hi_col, center, facing)

	# Coat body pattern (clipped cleanly to body_local!).
	_draw_body_pattern(ci, center, bc, rx, ry, body_local, style, pose, facing)

	# Smooth warm outline around body.
	var body_world: PackedVector2Array = _map_poly(body_local, center, facing)
	ci.draw_polyline(_close_poly(body_world), outline, lw, true)

	# Subtle cozy haunch fold curve on LOAF and CURL.
	if pose == Pose.CURL or pose == Pose.LOAF:
		var fold_col: Color = Color(outline.r, outline.g, outline.b, outline.a * 0.28)
		var fold_pts: PackedVector2Array = PackedVector2Array()
		var fc: Vector2 = bc + Vector2(rx * 0.28, ry * 0.14)
		for i: int in 11:
			var a: float = lerpf(-0.95, 0.55, float(i) / 10.0)
			fold_pts.append(fc + Vector2(cos(a) * rx * 0.34, sin(a) * ry * 0.46))
		ci.draw_polyline(_map_poly(fold_pts, center, facing), fold_col, maxf(lw * 0.72, 1.1), true)

	# Paws per pose (respecting Tuxedo, Boots, and Points paw colours!).
	var paw_col: Color = fur.lightened(0.14)
	paw_col.a = fur.a
	if (
		pat == _SignatureCats.PATTERN_POINTS
		or pat == _CatCatalog.PATTERN_TUXEDO
		or pat == _CatCatalog.PATTERN_BOOTS
	):
		paw_col = pat_col
	_draw_paws(ci, center, s, bc, ry, pose, paw_col, pat, fur, outline, lw, facing)


static func _draw_plush_body_tufts(
	ci: CanvasItem,
	center: Vector2,
	bc: Vector2,
	rx: float,
	ry: float,
	fur: Color,
	outline: Color,
	lw: float,
	facing: float
) -> void:
	var tufts: Array[Vector3] = [
		Vector3(-0.92, 0.10, 0.16),
		Vector3(0.92, 0.08, 0.17),
		Vector3(0.84, 0.42, 0.15),
		Vector3(-0.84, 0.42, 0.15),
	]
	for t: Vector3 in tufts:
		var pt: Vector2 = _map_pt(bc + Vector2(rx * t.x, ry * t.y), center, facing)
		ci.draw_circle(pt, rx * t.z + lw, outline)
	for t: Vector3 in tufts:
		var pt: Vector2 = _map_pt(bc + Vector2(rx * t.x, ry * t.y), center, facing)
		ci.draw_circle(pt, rx * t.z, fur)


static func _draw_body_pattern(
	ci: CanvasItem,
	center: Vector2,
	bc: Vector2,
	rx: float,
	ry: float,
	body_local: PackedVector2Array,
	style: Dictionary,
	pose: int,
	facing: float
) -> void:
	var pat: StringName = style["pat"] as StringName
	var pat_col: Color = style["pat_col"] as Color
	var outline: Color = style["outline"] as Color
	var lw: float = float(style["lw"])
	var alpha: float = float(style["alpha"])

	if pat == _SignatureCats.PATTERN_TABBY:
		# Crisp curved tabby dorsal & flank stripes.
		var sw: float = maxf(lw * 1.35, 2.0)
		var stripe_col: Color = Color(pat_col.r, pat_col.g, pat_col.b, alpha * 0.92)
		if pose == Pose.SIT:
			for side: float in [-1.0, 1.0]:
				for row: int in 3:
					var y_off: float = ry * (-0.34 + float(row) * 0.34)
					var strip: PackedVector2Array = _ribbon_poly(
						PackedVector2Array([
							bc + Vector2(side * rx * 0.96, y_off - ry * 0.06),
							bc + Vector2(side * rx * 0.64, y_off + ry * 0.06),
							bc + Vector2(side * rx * 0.42, y_off - ry * 0.02),
						]),
						sw * 0.55
					)
					_draw_clipped_local(ci, strip, body_local, stripe_col, center, facing)
		else:
			# Arched dorsal tiger-tabby stripes across the curved back.
			var xs: Array[float] = [-0.18, 0.14, 0.44, 0.68]
			for xf: float in xs:
				var strip: PackedVector2Array = _ribbon_poly(
					PackedVector2Array([
						bc + Vector2(rx * xf, -ry * 1.02),
						bc + Vector2(rx * (xf + 0.06), -ry * 0.32),
						bc + Vector2(rx * (xf - 0.02), ry * 0.24),
					]),
					sw * 0.62
				)
				_draw_clipped_local(ci, strip, body_local, stripe_col, center, facing)

	elif pat == _SignatureCats.PATTERN_CALICO:
		var cal_dark: Color = style["calico_dark"] as Color
		var patch_a: PackedVector2Array = _ellipse_poly(
			bc + Vector2(rx * 0.46, -ry * 0.18),
			rx * 0.44,
			ry * 0.58,
			20
		)
		var patch_b: PackedVector2Array = _ellipse_poly(
			bc + Vector2(-rx * 0.48, ry * 0.06),
			rx * 0.38,
			ry * 0.52,
			20
		)
		var patch_c: PackedVector2Array = _ellipse_poly(
			bc + Vector2(rx * 0.12, -ry * 0.66),
			rx * 0.26,
			ry * 0.32,
			16
		)
		_draw_clipped_local(ci, patch_a, body_local, pat_col, center, facing)
		_draw_clipped_local(ci, patch_b, body_local, cal_dark, center, facing)
		_draw_clipped_local(ci, patch_c, body_local, cal_dark, center, facing)

	elif pat == _SignatureCats.PATTERN_SPOTS:
		# Bengal / Ocicat leopard rosettes (dark outer spot + warm soft core on larger ones).
		var spots: Array[Vector4] = [
			Vector4(-0.50, -0.22, 0.16, 0.19),
			Vector4(-0.18, -0.44, 0.14, 0.16),
			Vector4(0.16, -0.24, 0.17, 0.20),
			Vector4(0.52, -0.18, 0.16, 0.18),
			Vector4(-0.34, 0.22, 0.13, 0.16),
			Vector4(0.06, 0.18, 0.14, 0.16),
			Vector4(0.44, 0.24, 0.15, 0.17),
		]
		var core_col: Color = pat_col.lightened(0.26)
		core_col.a = alpha * 0.70
		for sp: Vector4 in spots:
			var sc: Vector2 = bc + Vector2(rx * sp.x, ry * sp.y)
			var spot_poly: PackedVector2Array = _ellipse_poly(sc, rx * sp.z, ry * sp.w, 14)
			_draw_clipped_local(ci, spot_poly, body_local, pat_col, center, facing)
			if sp.z >= 0.15:
				var core_poly: PackedVector2Array = _ellipse_poly(sc, rx * sp.z * 0.46, ry * sp.w * 0.46, 10)
				_draw_clipped_local(ci, core_poly, body_local, core_col, center, facing)

	elif pat == _SignatureCats.PATTERN_MANE:
		# Plush scalloped chest ruff tucked snugly under the chin/neck.
		var ruff_c: Vector2 = bc + (Vector2(-rx * 0.26, -ry * 0.24) if pose != Pose.SIT else Vector2(0.0, -ry * 0.42))
		var edge_col: Color = Color(outline.r, outline.g, outline.b, alpha * 0.26)
		var tufts: Array[Vector3] = [
			Vector3(-0.38, -0.02, 0.24),
			Vector3(-0.18, 0.12, 0.28),
			Vector3(0.02, 0.16, 0.29),
			Vector3(0.22, 0.12, 0.27),
			Vector3(0.40, -0.02, 0.23),
		]
		for t: Vector3 in tufts:
			var tc: Vector2 = ruff_c + Vector2(rx * t.x, ry * t.y)
			var trx: float = rx * t.z
			var try_r: float = ry * t.z * 1.15
			var puff: PackedVector2Array = _ellipse_poly(tc, trx, try_r, 14)
			_draw_clipped_local(ci, puff, body_local, pat_col, center, facing)
			var arc: PackedVector2Array = PackedVector2Array()
			for i: int in 9:
				var a: float = lerpf(0.22, PI - 0.22, float(i) / 8.0)
				arc.append(tc + Vector2(cos(a) * trx, sin(a) * try_r))
			ci.draw_polyline(_map_poly(arc, center, facing), edge_col, maxf(lw * 0.58, 1.0), true)

	elif pat == _SignatureCats.PATTERN_VAN:
		# Classic Turkish Van thumbprint saddle mark on upper back/shoulder.
		var mark_c: Vector2 = bc + Vector2(rx * 0.34, -ry * 0.48)
		var mark: PackedVector2Array = _ellipse_poly(mark_c, rx * 0.26, ry * 0.28, 16)
		_draw_clipped_local(ci, mark, body_local, pat_col, center, facing)

	elif pat == _SignatureCats.PATTERN_POINTS:
		# Soft toasted-cream dorsal gradient shading along the upper back.
		var toast: Color = Color(pat_col.r, pat_col.g, pat_col.b, alpha * 0.18)
		var toast_patch: PackedVector2Array = _ellipse_poly(
			bc + Vector2(rx * 0.20, -ry * 0.46),
			rx * 0.72,
			ry * 0.46,
			20
		)
		_draw_clipped_local(ci, toast_patch, body_local, toast, center, facing)

	elif pat == _CatCatalog.PATTERN_TUXEDO:
		# Crisp formal V-shaped tuxedo dress shirt bib on the chest.
		var bib_x: float = bc.x - (rx * 0.22 if pose != Pose.SIT else 0.0)
		var bib_pts: PackedVector2Array = PackedVector2Array([
			Vector2(bib_x - rx * 0.36, bc.y - ry * 0.95),
			Vector2(bib_x + rx * 0.36, bc.y - ry * 0.95),
			Vector2(bib_x + rx * 0.28, bc.y + ry * 0.16),
			Vector2(bib_x, bc.y + ry * 0.68),
			Vector2(bib_x - rx * 0.28, bc.y + ry * 0.16),
		])
		_draw_clipped_local(ci, bib_pts, body_local, pat_col, center, facing)

	elif pat == _CatCatalog.PATTERN_BOOTS:
		# Broad cozy white chest & belly splash wrapping along the underside.
		var splash_c: Vector2 = bc + Vector2(-rx * 0.08 if pose != Pose.SIT else 0.0, ry * 0.34)
		var splash: PackedVector2Array = _ellipse_poly(splash_c, rx * 0.66, ry * 0.64, 22)
		_draw_clipped_local(ci, splash, body_local, pat_col, center, facing)

	elif pat == _CatCatalog.PATTERN_STARS:
		# Sparkling constellation of 4-point stars + tiny stardust dots.
		var stars: Array[Vector3] = [
			Vector3(-0.38, -0.22, 0.12),
			Vector3(0.08, -0.34, 0.10),
			Vector3(0.42, -0.14, 0.13),
			Vector3(-0.14, 0.20, 0.09),
			Vector3(0.32, 0.26, 0.10),
		]
		for st: Vector3 in stars:
			var sp: Vector2 = _map_pt(bc + Vector2(rx * st.x, ry * st.y), center, facing)
			_draw_star4(ci, sp, rx * st.z, pat_col)
		var dots: Array[Vector2] = [
			Vector2(-0.56, 0.06),
			Vector2(0.22, -0.02),
			Vector2(0.58, 0.12),
			Vector2(-0.34, 0.38),
		]
		for d: Vector2 in dots:
			var dp: Vector2 = _map_pt(bc + Vector2(rx * d.x, ry * d.y), center, facing)
			ci.draw_circle(dp, maxf(rx * 0.032, 1.0), pat_col)


static func _draw_paws(
	ci: CanvasItem,
	center: Vector2,
	s: float,
	bc: Vector2,
	ry: float,
	pose: int,
	paw_col: Color,
	pat: StringName,
	fur: Color,
	outline: Color,
	lw: float,
	facing: float
) -> void:
	var paw_lw: float = maxf(lw * 0.88, 1.2)
	if pose == Pose.SIT:
		# Cute upright front legs + neat side-by-side paws resting at bottom (+0.49s).
		var leg_w: float = s * 0.105
		var leg_top_y: float = bc.y + ry * 0.18
		var paw_y: float = 0.436 * s
		var paw_rx: float = s * 0.082
		var paw_ry: float = s * 0.056
		var dx: float = s * 0.118

		for side: float in [-1.0, 1.0]:
			var lx: float = side * dx
			# For BOOTS pattern, draw crisp taller white sock cuffs up the lower leg!
			if pat == _CatCatalog.PATTERN_BOOTS:
				var sock_rect: PackedVector2Array = PackedVector2Array([
					Vector2(lx - leg_w * 0.52, paw_y - s * 0.11),
					Vector2(lx + leg_w * 0.52, paw_y - s * 0.11),
					Vector2(lx + leg_w * 0.48, paw_y + paw_ry * 0.3),
					Vector2(lx - leg_w * 0.48, paw_y + paw_ry * 0.3),
				])
				var sock_w: PackedVector2Array = _map_poly(sock_rect, center, facing)
				ci.draw_colored_polygon(sock_w, paw_col)
				# Subtle boot cuff line at top of sock.
				ci.draw_line(sock_w[0], sock_w[1], Color(outline.r, outline.g, outline.b, outline.a * 0.40), maxf(lw * 0.65, 1.0), true)
			else:
				# Gentle vertical leg seam lines giving upright seated structure.
				var leg_col: Color = fur.darkened(0.03)
				leg_col.a = fur.a
				var leg_pts: PackedVector2Array = PackedVector2Array([
					Vector2(lx - leg_w * 0.46, leg_top_y),
					Vector2(lx + leg_w * 0.46, leg_top_y),
					Vector2(lx + leg_w * 0.42, paw_y),
					Vector2(lx - leg_w * 0.42, paw_y),
				])
				ci.draw_colored_polygon(_map_poly(leg_pts, center, facing), leg_col)

			# Leg side contour strokes.
			var outer_x: float = lx + side * leg_w * 0.46
			var inner_x: float = lx - side * leg_w * 0.42
			ci.draw_line(
				_map_pt(Vector2(outer_x, leg_top_y + s * 0.03), center, facing),
				_map_pt(Vector2(outer_x, paw_y - paw_ry * 0.3), center, facing),
				Color(outline.r, outline.g, outline.b, outline.a * 0.55),
				maxf(lw * 0.72, 1.1),
				true
			)
			ci.draw_line(
				_map_pt(Vector2(inner_x, leg_top_y + s * 0.06), center, facing),
				_map_pt(Vector2(inner_x, paw_y - paw_ry * 0.3), center, facing),
				Color(outline.r, outline.g, outline.b, outline.a * 0.55),
				maxf(lw * 0.72, 1.1),
				true
			)

			# Plump oval paw pad with two tiny toe divider ticks.
			var pc: Vector2 = Vector2(lx, paw_y)
			var paw_poly: PackedVector2Array = _map_poly(_ellipse_poly(pc, paw_rx, paw_ry, 18), center, facing)
			ci.draw_colored_polygon(paw_poly, paw_col)
			ci.draw_polyline(_close_poly(paw_poly), outline, paw_lw, true)
			for toe: float in [-0.26, 0.26]:
				var t0: Vector2 = _map_pt(pc + Vector2(toe * paw_rx, paw_ry * 0.35), center, facing)
				var t1: Vector2 = _map_pt(pc + Vector2(toe * paw_rx, paw_ry * 0.92), center, facing)
				ci.draw_line(t0, t1, Color(outline.r, outline.g, outline.b, outline.a * 0.65), maxf(lw * 0.60, 1.0), true)

	elif pose == Pose.LOAF:
		# Neat tucked front paws peeking cleanly from under the front chest.
		var paw_rx: float = s * (0.086 if pat == _CatCatalog.PATTERN_BOOTS else 0.076)
		var paw_ry: float = s * 0.048
		var centers: Array[Vector2] = [
			Vector2(-0.165 * s, 0.432 * s),
			Vector2(-0.005 * s, 0.436 * s),
		]
		for pc: Vector2 in centers:
			var paw_poly: PackedVector2Array = _map_poly(_ellipse_poly(pc, paw_rx, paw_ry, 16), center, facing)
			ci.draw_colored_polygon(paw_poly, paw_col)
			ci.draw_polyline(_close_poly(paw_poly), outline, paw_lw, true)
			var t0: Vector2 = _map_pt(pc + Vector2(0.0, paw_ry * 0.32), center, facing)
			var t1: Vector2 = _map_pt(pc + Vector2(0.0, paw_ry * 0.90), center, facing)
			ci.draw_line(t0, t1, Color(outline.r, outline.g, outline.b, outline.a * 0.60), maxf(lw * 0.58, 1.0), true)

	else:
		# CURL: tucked front paws resting cozily underneath the sleeping chin.
		var paw_rx: float = s * (0.088 if pat == _CatCatalog.PATTERN_BOOTS else 0.078)
		var paw_ry: float = s * 0.050
		var centers: Array[Vector2] = [
			Vector2(-0.26 * s, 0.375 * s),
			Vector2(-0.10 * s, 0.410 * s),
		]
		for pc: Vector2 in centers:
			var paw_poly: PackedVector2Array = _map_poly(_ellipse_poly(pc, paw_rx, paw_ry, 16), center, facing)
			ci.draw_colored_polygon(paw_poly, paw_col)
			ci.draw_polyline(_close_poly(paw_poly), outline, paw_lw, true)


# --- Head, Ears, Face & Accessories --------------------------------------------------------------

static func _head_transform(s: float, anim: Dictionary) -> Dictionary:
	var pose: int = int(anim["pose"])
	var breath: float = float(anim["breath"])
	var yawn_amt: float = float(anim["yawn"])
	var hc: Vector2
	var rx: float
	var ry: float
	var rot: float

	if pose == Pose.CURL:
		hc = Vector2(-0.14 * s, (0.145 - 0.022 * yawn_amt - 0.008 * breath) * s)
		rx = 0.280 * s * (1.0 + 0.03 * yawn_amt)
		ry = 0.214 * s
		rot = 0.13 * (1.0 - 0.55 * yawn_amt) - 0.05 * yawn_amt
	elif pose == Pose.LOAF:
		hc = Vector2(-0.085 * s, (-0.015 - 0.018 * yawn_amt - 0.007 * breath) * s)
		rx = 0.292 * s * (1.0 + 0.03 * yawn_amt)
		ry = 0.222 * s
		rot = -0.09 * yawn_amt
	else:
		hc = Vector2(0.0, (-0.115 - 0.018 * yawn_amt - 0.008 * breath) * s)
		rx = 0.300 * s * (1.0 + 0.03 * yawn_amt)
		ry = 0.228 * s
		rot = -0.10 * yawn_amt

	return {"hc": hc, "rx": rx, "ry": ry, "rot": rot}


static func _draw_head_and_face(
	ci: CanvasItem,
	center: Vector2,
	s: float,
	style: Dictionary,
	anim: Dictionary
) -> void:
	var ht: Dictionary = _head_transform(s, anim)
	var hc: Vector2 = ht["hc"] as Vector2
	var rx: float = float(ht["rx"])
	var ry: float = float(ht["ry"])
	var head_rot: float = float(ht["rot"])

	var pat: StringName = style["pat"] as StringName
	if pat == _SignatureCats.PATTERN_PLUSH:
		rx *= 1.06

	var facing: float = float(anim["facing"])
	var eye_open: float = float(anim["eye_open"])
	var yawn_amt: float = float(anim["yawn"])
	var ear_twitch: float = float(anim["ear_twitch"])
	var fur: Color = style["fur"] as Color
	var pat_col: Color = style["pat_col"] as Color
	var outline: Color = style["outline"] as Color
	var inner_ear: Color = style["inner_ear"] as Color
	var ears_style: StringName = style["ears"] as StringName
	var acc: StringName = style["acc"] as StringName
	var lw: float = float(style["lw"])
	var alpha: float = float(style["alpha"])
	var night: bool = bool(style["night"])

	# Fluffy cheek ruff behind the head for MANE coats.
	if pat == _SignatureCats.PATTERN_MANE:
		_draw_cheek_ruff(ci, center, hc, rx, ry, head_rot, fur, pat_col, outline, lw, facing)
	elif pat == _SignatureCats.PATTERN_PLUSH:
		_draw_plush_cheek_tufts(ci, center, hc, rx, ry, head_rot, fur, outline, lw, facing)

	# Ear base angles along the chubby head contour.
	var t_l_out: float = -2.62
	var t_l_in: float = -1.96
	var t_r_in: float = -1.18
	var t_r_out: float = -0.52

	# Compute ear tips in head-local coordinates (with yawn relax + ear twitch!).
	var ear_spread: float = lerpf(0.80, 0.94, yawn_amt)
	var ear_height: float = lerpf(1.44, 1.24, yawn_amt)
	var left_tip: Vector2 = Vector2(-rx * ear_spread, -ry * ear_height)
	var right_tip: Vector2 = Vector2(rx * ear_spread, -ry * ear_height)

	var folded: bool = ears_style == _SignatureCats.EARS_FOLDED
	if folded:
		left_tip = Vector2(-rx * 0.92, -ry * 1.02)
		right_tip = Vector2(rx * 0.92, -ry * 1.02)

	if not is_zero_approx(ear_twitch):
		var l_base: Vector2 = (_head_pt(rx, ry, t_l_out) + _head_pt(rx, ry, t_l_in)) * 0.5
		var r_base: Vector2 = (_head_pt(rx, ry, t_r_in) + _head_pt(rx, ry, t_r_out)) * 0.5
		if ear_twitch > 0.0:
			right_tip = _rotate_around(right_tip, r_base, -ear_twitch * 0.28)
			left_tip = _rotate_around(left_tip, l_base, ear_twitch * 0.08)
		else:
			left_tip = _rotate_around(left_tip, l_base, -ear_twitch * 0.28)
			right_tip = _rotate_around(right_tip, r_base, ear_twitch * 0.08)

	# Build seamless chubby-cheek head + rounded ears silhouette in head-local space.
	var head_local: PackedVector2Array = PackedVector2Array()
	_append_head_arc(head_local, rx, ry, t_l_in, t_r_in, 8)
	_append_rounded_ear(head_local, _head_pt(rx, ry, t_r_in), right_tip, _head_pt(rx, ry, t_r_out))
	_append_head_arc(head_local, rx, ry, t_r_out, t_l_out + TAU, 26)
	_append_rounded_ear(head_local, _head_pt(rx, ry, t_l_out), left_tip, _head_pt(rx, ry, t_l_in))

	# Fill head base fur.
	ci.draw_colored_polygon(_map_head_poly(head_local, hc, head_rot, center, facing), fur)

	# Subtle warm chin/lower-cheek shading so the round head feels softly 3D.
	var chin_shade: Color = style["back_shade"] as Color
	chin_shade.a *= 0.52
	var chin_patch: PackedVector2Array = _ellipse_poly(Vector2(rx * 0.22, ry * 0.58), rx * 0.78, ry * 0.56, 20)
	_draw_clipped_head(ci, chin_patch, head_local, chin_shade, hc, head_rot, center, facing)

	# Coat pattern markings on the face/head (clipped cleanly to head_local!).
	_draw_head_pattern(ci, head_local, rx, ry, left_tip, right_tip, style, hc, head_rot, center, facing)

	# Inner ear blush shells + tiny storybook inner ear fluff strokes.
	_draw_inner_ear_shell(
		ci,
		_head_pt(rx, ry, t_l_out),
		left_tip,
		_head_pt(rx, ry, t_l_in),
		inner_ear,
		fur,
		folded,
		hc,
		head_rot,
		center,
		facing
	)
	_draw_inner_ear_shell(
		ci,
		_head_pt(rx, ry, t_r_in),
		right_tip,
		_head_pt(rx, ry, t_r_out),
		inner_ear,
		fur,
		folded,
		hc,
		head_rot,
		center,
		facing
	)

	# Cute lynx ear-tip tufts on MANE coats.
	if pat == _SignatureCats.PATTERN_MANE and not folded:
		for tip: Vector2 in [left_tip, right_tip]:
			var sgn: float = -1.0 if tip.x < 0.0 else 1.0
			var tuft: PackedVector2Array = PackedVector2Array([
				tip + Vector2(-sgn * rx * 0.06, ry * 0.04),
				tip + Vector2(sgn * rx * 0.05, -ry * 0.12),
				tip + Vector2(sgn * rx * 0.08, ry * 0.06),
			])
			var tw: PackedVector2Array = _map_head_poly(tuft, hc, head_rot, center, facing)
			ci.draw_colored_polygon(tw, pat_col)
			ci.draw_polyline(tw, outline, maxf(lw * 0.75, 1.1), true)

	# Seamless head + ears outline.
	var head_world: PackedVector2Array = _map_head_poly(head_local, hc, head_rot, center, facing)
	ci.draw_polyline(_close_poly(head_world), outline, lw, true)

	# Folded ear flap creases.
	if folded:
		_draw_folded_creases(ci, rx, ry, t_l_out, t_l_in, t_r_in, t_r_out, left_tip, right_tip, outline, lw, hc, head_rot, center, facing)

	# Plush signature forehead curl tuft between ears (Pamuk, Box King...).
	if pat == _SignatureCats.PATTERN_PLUSH:
		var tb: Vector2 = Vector2(0.0, -ry * 0.94)
		var tuft_pts: PackedVector2Array = PackedVector2Array([
			tb + Vector2(-rx * 0.14, ry * 0.08),
			tb + Vector2(-rx * 0.08, -ry * 0.18),
			tb + Vector2(rx * 0.02, -ry * 0.06),
			tb + Vector2(rx * 0.12, -ry * 0.15),
			tb + Vector2(rx * 0.15, ry * 0.08),
		])
		var tw: PackedVector2Array = _map_head_poly(tuft_pts, hc, head_rot, center, facing)
		ci.draw_colored_polygon(tw, fur)
		ci.draw_polyline(tw, outline, maxf(lw * 0.78, 1.1), true)

	# Rosy watercolor blush cheeks (2 soft feathered layers).
	var blush_base: Color = _BLUSH_NIGHT if night else _BLUSH_DAY
	for side: float in [-1.0, 1.0]:
		var cc: Vector2 = Vector2(side * rx * 0.56, ry * 0.25)
		var outer_b: PackedVector2Array = _ellipse_poly(cc, rx * 0.21, ry * 0.135, 14)
		var inner_b: PackedVector2Array = _ellipse_poly(cc, rx * 0.13, ry * 0.082, 12)
		ci.draw_colored_polygon(
			_map_head_poly(outer_b, hc, head_rot, center, facing),
			Color(blush_base.r, blush_base.g, blush_base.b, 0.22 * alpha)
		)
		ci.draw_colored_polygon(
			_map_head_poly(inner_b, hc, head_rot, center, facing),
			Color(blush_base.r, blush_base.g, blush_base.b, 0.28 * alpha)
		)

	# Delicate curved whiskers sweeping gently off both cheeks.
	var whisk_col: Color = Color(outline.r, outline.g, outline.b, 0.58 * alpha)
	var whisk_w: float = maxf(lw * 0.54, 1.0)
	for side: float in [-1.0, 1.0]:
		var w1: PackedVector2Array = PackedVector2Array([
			Vector2(side * rx * 0.72, ry * 0.11),
			Vector2(side * rx * 0.94, ry * 0.05),
			Vector2(side * rx * 1.14, ry * 0.01),
		])
		var w2: PackedVector2Array = PackedVector2Array([
			Vector2(side * rx * 0.72, ry * 0.26),
			Vector2(side * rx * 0.94, ry * 0.28),
			Vector2(side * rx * 1.13, ry * 0.32),
		])
		ci.draw_polyline(_map_head_poly(w1, hc, head_rot, center, facing), whisk_col, whisk_w, true)
		ci.draw_polyline(_map_head_poly(w2, hc, head_rot, center, facing), whisk_col, whisk_w, true)

	# Expressive storybook eyes.
	var eye_dx: float = rx * 0.38
	var eye_y: float = ry * (0.03 - 0.05 * yawn_amt)
	var eye_r: float = clampf(rx * 0.185, 2.2, 26.0)
	_draw_eyes(ci, eye_dx, eye_y, eye_r, eye_open, yawn_amt, style, hc, head_rot, center, facing)

	# Tiny rounded pink nose.
	var nose_y: float = ry * (0.23 - 0.05 * yawn_amt)
	var nose_w: float = maxf(rx * 0.125, 2.0)
	var nose_h: float = maxf(ry * 0.105, 1.6)
	var nose_col: Color = _apply_alpha(_shade_accent(_NOSE_PINK, night), alpha)
	if pat == _SignatureCats.PATTERN_PLUSH:
		nose_w *= 1.16
		nose_h *= 1.16
		nose_col = pat_col
	elif pat == _SignatureCats.PATTERN_POINTS:
		nose_col = pat_col.lerp(nose_col, 0.35)
		nose_col.a = alpha
	var nose_pts: PackedVector2Array = PackedVector2Array([
		Vector2(-nose_w, nose_y - nose_h * 0.42),
		Vector2(0.0, nose_y - nose_h * 0.56),
		Vector2(nose_w, nose_y - nose_h * 0.42),
		Vector2(nose_w * 0.62, nose_y + nose_h * 0.22),
		Vector2(0.0, nose_y + nose_h * 0.68),
		Vector2(-nose_w * 0.62, nose_y + nose_h * 0.22),
	])
	ci.draw_colored_polygon(_map_head_poly(nose_pts, hc, head_rot, center, facing), nose_col)
	# Tiny cream nose highlight dot.
	var nose_hi: Vector2 = _map_head_pt(Vector2(-nose_w * 0.25, nose_y - nose_h * 0.22), hc, head_rot, center, facing)
	ci.draw_circle(nose_hi, maxf(nose_w * 0.18, 0.7), Color(1.0, 1.0, 1.0, 0.55 * alpha))

	# Cute :3 mouth or wide rosy yawn with little tongue.
	_draw_mouth(ci, rx, ry, nose_y, nose_w, nose_h, yawn_amt, outline, lw, alpha, night, hc, head_rot, center, facing)

	# Head accessories (glasses, daisy, crown, petal, moon, star).
	if acc == _SignatureCats.ACCESSORY_GLASSES:
		_draw_glasses(ci, rx, eye_dx, eye_y, eye_r, outline, lw, alpha, hc, head_rot, center, facing)
	elif acc != _SignatureCats.ACCESSORY_NONE and acc != _SignatureCats.ACCESSORY_SCARF and acc != _CatCatalog.ACCESSORY_BOW:
		_draw_head_accessory(ci, acc, rx, ry, t_l_out, t_r_out, outline, lw, alpha, night, hc, head_rot, center, facing)


static func _draw_cheek_ruff(
	ci: CanvasItem,
	center: Vector2,
	hc: Vector2,
	rx: float,
	ry: float,
	head_rot: float,
	fur: Color,
	pat_col: Color,
	outline: Color,
	lw: float,
	facing: float
) -> void:
	var ruff_col: Color = fur.lerp(pat_col, 0.58)
	ruff_col.a = fur.a
	var tufts: Array[Vector3] = [
		Vector3(0.95, 0.20, 0.19),
		Vector3(0.86, 0.56, 0.20),
		Vector3(0.58, 0.84, 0.18),
	]
	for side: float in [-1.0, 1.0]:
		for t: Vector3 in tufts:
			var pt: Vector2 = _map_head_pt(Vector2(side * rx * t.x, ry * t.y), hc, head_rot, center, facing)
			ci.draw_circle(pt, rx * t.z + lw, outline)
	for side: float in [-1.0, 1.0]:
		for t: Vector3 in tufts:
			var pt: Vector2 = _map_head_pt(Vector2(side * rx * t.x, ry * t.y), hc, head_rot, center, facing)
			ci.draw_circle(pt, rx * t.z, ruff_col)


static func _draw_plush_cheek_tufts(
	ci: CanvasItem,
	center: Vector2,
	hc: Vector2,
	rx: float,
	ry: float,
	head_rot: float,
	fur: Color,
	outline: Color,
	lw: float,
	facing: float
) -> void:
	var tufts: Array[Vector3] = [
		Vector3(0.96, 0.32, 0.14),
		Vector3(0.84, 0.62, 0.13),
	]
	for side: float in [-1.0, 1.0]:
		for t: Vector3 in tufts:
			var pt: Vector2 = _map_head_pt(Vector2(side * rx * t.x, ry * t.y), hc, head_rot, center, facing)
			ci.draw_circle(pt, rx * t.z + lw, outline)
	for side: float in [-1.0, 1.0]:
		for t: Vector3 in tufts:
			var pt: Vector2 = _map_head_pt(Vector2(side * rx * t.x, ry * t.y), hc, head_rot, center, facing)
			ci.draw_circle(pt, rx * t.z, fur)


static func _draw_head_pattern(
	ci: CanvasItem,
	head_local: PackedVector2Array,
	rx: float,
	ry: float,
	left_tip: Vector2,
	right_tip: Vector2,
	style: Dictionary,
	hc: Vector2,
	head_rot: float,
	center: Vector2,
	facing: float
) -> void:
	var pat: StringName = style["pat"] as StringName
	var pat_col: Color = style["pat_col"] as Color
	var lw: float = float(style["lw"])
	var alpha: float = float(style["alpha"])

	if pat == _SignatureCats.PATTERN_TABBY:
		# Classic tabby M-mark on forehead + 2 cheek stripes per side.
		var sw: float = maxf(lw * 1.05, 1.5)
		var col: Color = Color(pat_col.r, pat_col.g, pat_col.b, alpha * 0.95)
		for idx: int in [-1, 0, 1]:
			var sx: float = float(idx) * rx * 0.16
			var top_y: float = -ry * 0.90
			var bot_y: float = -ry * (0.48 if idx == 0 else 0.58)
			var pts: PackedVector2Array = PackedVector2Array([
				Vector2(sx, top_y),
				Vector2(sx * 0.88, bot_y),
			])
			ci.draw_polyline(_map_head_poly(pts, hc, head_rot, center, facing), col, sw, true)
		# Delicate M-arch connecting forehead stripes.
		var m_arch: PackedVector2Array = PackedVector2Array([
			Vector2(-rx * 0.24, -ry * 0.56),
			Vector2(-rx * 0.12, -ry * 0.72),
			Vector2(0.0, -ry * 0.52),
			Vector2(rx * 0.12, -ry * 0.72),
			Vector2(rx * 0.24, -ry * 0.56),
		])
		ci.draw_polyline(_map_head_poly(m_arch, hc, head_rot, center, facing), Color(col.r, col.g, col.b, col.a * 0.75), maxf(sw * 0.78, 1.2), true)
		for side: float in [-1.0, 1.0]:
			for yf: float in [-0.14, 0.04]:
				var c_pts: PackedVector2Array = PackedVector2Array([
					Vector2(side * rx * 0.96, ry * yf),
					Vector2(side * rx * 0.72, ry * (yf + 0.06)),
				])
				ci.draw_polyline(_map_head_poly(c_pts, hc, head_rot, center, facing), col, sw, true)

	elif pat == _SignatureCats.PATTERN_CALICO:
		var cal_dark: Color = style["calico_dark"] as Color
		var p_orange: PackedVector2Array = _ellipse_poly(Vector2(rx * 0.56, -ry * 0.58), rx * 0.52, ry * 0.64, 20)
		var p_dark: PackedVector2Array = _ellipse_poly(Vector2(-rx * 0.62, -ry * 0.62), rx * 0.42, ry * 0.52, 18)
		_draw_clipped_head(ci, p_orange, head_local, pat_col, hc, head_rot, center, facing)
		_draw_clipped_head(ci, p_dark, head_local, cal_dark, hc, head_rot, center, facing)

	elif pat == _SignatureCats.PATTERN_VAN:
		# Symmetrical Turkish Van cap patches around each ear with a clean white forehead blaze.
		for side: float in [-1.0, 1.0]:
			var cap: PackedVector2Array = _ellipse_poly(Vector2(side * rx * 0.52, -ry * 0.86), rx * 0.38, ry * 0.48, 16)
			_draw_clipped_head(ci, cap, head_local, pat_col, hc, head_rot, center, facing)

	elif pat == _SignatureCats.PATTERN_POINTS:
		# Softly blended 3-layer Siamese colourpoint face mask + dark ears!
		for tip: Vector2 in [left_tip, right_tip]:
			var ear_patch: PackedVector2Array = _ellipse_poly(tip * 0.74, rx * 0.42, ry * 0.46, 16)
			_draw_clipped_head(ci, ear_patch, head_local, Color(pat_col.r, pat_col.g, pat_col.b, alpha * 0.86), hc, head_rot, center, facing)
		var mask_specs: Array[Vector4] = [
			Vector4(0.0, 0.14, 0.64, 0.64),
			Vector4(0.0, 0.18, 0.50, 0.52),
			Vector4(0.0, 0.22, 0.36, 0.38),
		]
		var mask_alphas: Array[float] = [0.22, 0.36, 0.48]
		for i: int in mask_specs.size():
			var ms: Vector4 = mask_specs[i]
			var m_poly: PackedVector2Array = _ellipse_poly(Vector2(rx * ms.x, ry * ms.y), rx * ms.z, ry * ms.w, 18)
			var m_col: Color = Color(pat_col.r, pat_col.g, pat_col.b, alpha * mask_alphas[i])
			_draw_clipped_head(ci, m_poly, head_local, m_col, hc, head_rot, center, facing)

	elif pat == _SignatureCats.PATTERN_SPOTS:
		var spots: Array[Vector3] = [
			Vector3(-0.24, -0.66, 0.082),
			Vector3(0.22, -0.68, 0.078),
			Vector3(0.0, -0.46, 0.068),
			Vector3(-0.62, -0.26, 0.072),
			Vector3(0.64, -0.24, 0.072),
		]
		for sp: Vector3 in spots:
			var sp_poly: PackedVector2Array = _ellipse_poly(Vector2(rx * sp.x, ry * sp.y), rx * sp.z, rx * sp.z * 0.88, 12)
			_draw_clipped_head(ci, sp_poly, head_local, pat_col, hc, head_rot, center, facing)

	elif pat == _CatCatalog.PATTERN_TUXEDO:
		# Classic Tuxedo white muzzle & lower chin mask.
		var muzzle: PackedVector2Array = _ellipse_poly(Vector2(0.0, ry * 0.48), rx * 0.52, ry * 0.50, 20)
		_draw_clipped_head(ci, muzzle, head_local, pat_col, hc, head_rot, center, facing)
		var nose_tri: PackedVector2Array = PackedVector2Array([
			Vector2(-rx * 0.24, ry * 0.24),
			Vector2(0.0, -ry * 0.08),
			Vector2(rx * 0.24, ry * 0.24),
		])
		_draw_clipped_head(ci, nose_tri, head_local, pat_col, hc, head_rot, center, facing)

	elif pat == _CatCatalog.PATTERN_BOOTS:
		# Distinct bicolor Boots narrow vertical nose-bridge blaze + cute little chin spot.
		var blaze: PackedVector2Array = _ellipse_poly(Vector2(0.0, -ry * 0.14), rx * 0.11, ry * 0.34, 14)
		var chin: PackedVector2Array = _ellipse_poly(Vector2(0.0, ry * 0.72), rx * 0.32, ry * 0.26, 14)
		_draw_clipped_head(ci, blaze, head_local, pat_col, hc, head_rot, center, facing)
		_draw_clipped_head(ci, chin, head_local, pat_col, hc, head_rot, center, facing)

	elif pat == _CatCatalog.PATTERN_STARS:
		var star_c: Vector2 = _map_head_pt(Vector2(0.0, -ry * 0.62), hc, head_rot, center, facing)
		_draw_star4(ci, star_c, rx * 0.13, pat_col)
		for sx: float in [-0.28, 0.28]:
			var dp: Vector2 = _map_head_pt(Vector2(sx * rx, -ry * 0.50), hc, head_rot, center, facing)
			ci.draw_circle(dp, maxf(rx * 0.042, 1.0), pat_col)


static func _draw_inner_ear_shell(
	ci: CanvasItem,
	base_a: Vector2,
	tip: Vector2,
	base_b: Vector2,
	inner_col: Color,
	fur: Color,
	folded: bool,
	hc: Vector2,
	head_rot: float,
	center: Vector2,
	facing: float
) -> void:
	var mid: Vector2 = (base_a + base_b) * 0.5
	var ia: Vector2 = mid.lerp(base_a, 0.62).lerp(tip, 0.16)
	var ib: Vector2 = mid.lerp(base_b, 0.62).lerp(tip, 0.16)
	var it: Vector2 = mid.lerp(tip, 0.68 if folded else 0.78)
	var poly: PackedVector2Array = PackedVector2Array()
	poly.append(ia)
	_append_rounded_ear(poly, ia, it, ib)
	poly.append(ib)
	ci.draw_colored_polygon(_map_head_poly(poly, hc, head_rot, center, facing), inner_col)

	if not folded:
		# Tiny cozy inner-ear fur fluff tuft at the base of the ear.
		var tuft_c: Vector2 = mid.lerp(tip, 0.22)
		var fluff: PackedVector2Array = _ellipse_poly(tuft_c, base_a.distance_to(base_b) * 0.26, base_a.distance_to(tip) * 0.12, 10)
		ci.draw_colored_polygon(_map_head_poly(fluff, hc, head_rot, center, facing), fur)


static func _draw_folded_creases(
	ci: CanvasItem,
	rx: float,
	ry: float,
	t_l_out: float,
	t_l_in: float,
	t_r_in: float,
	t_r_out: float,
	left_tip: Vector2,
	right_tip: Vector2,
	outline: Color,
	lw: float,
	hc: Vector2,
	head_rot: float,
	center: Vector2,
	facing: float
) -> void:
	var c_col: Color = Color(outline.r, outline.g, outline.b, outline.a * 0.72)
	var c_w: float = maxf(lw * 0.75, 1.1)
	var pairs: Array[Array] = [
		[_head_pt(rx, ry, t_l_out), _head_pt(rx, ry, t_l_in), left_tip],
		[_head_pt(rx, ry, t_r_in), _head_pt(rx, ry, t_r_out), right_tip],
	]
	for p: Array in pairs:
		var a: Vector2 = p[0] as Vector2
		var b: Vector2 = p[1] as Vector2
		var tip: Vector2 = p[2] as Vector2
		var mid: Vector2 = (a + b) * 0.5
		var crease: PackedVector2Array = PackedVector2Array([
			a.lerp(tip, 0.34),
			mid.lerp(tip, 0.62),
			b.lerp(tip, 0.34),
		])
		ci.draw_polyline(_map_head_poly(crease, hc, head_rot, center, facing), c_col, c_w, true)


static func _draw_eyes(
	ci: CanvasItem,
	eye_dx: float,
	eye_y: float,
	eye_r: float,
	eye_open: float,
	yawn_amt: float,
	style: Dictionary,
	hc: Vector2,
	head_rot: float,
	center: Vector2,
	facing: float
) -> void:
	var outline: Color = style["outline"] as Color
	var fur: Color = style["fur"] as Color
	var lw: float = float(style["lw"])
	var alpha: float = float(style["alpha"])
	var glint_col: Color = Color(1.0, 0.99, 0.95, 0.95 * alpha)

	# Yawn squints (> <) take precedence when yawning widely.
	if yawn_amt > 0.25:
		var sq: float = clampf((yawn_amt - 0.25) / 0.75, 0.35, 1.0)
		var sq_w: float = eye_r * 1.12 * sq
		var sq_h: float = eye_r * 0.62 * sq
		for side: float in [-1.0, 1.0]:
			var ec: Vector2 = Vector2(side * eye_dx, eye_y)
			var pts: PackedVector2Array = PackedVector2Array([
				ec + Vector2(side * sq_w * 0.85, -sq_h),
				ec + Vector2(-side * sq_w * 0.78, 0.0),
				ec + Vector2(side * sq_w * 0.85, sq_h),
			])
			ci.draw_polyline(_map_head_poly(pts, hc, head_rot, center, facing), outline, maxf(lw * 0.95, 1.4), true)
		return

	# Fully closed happy sleeping arcs (eye_open <= 0.14).
	if eye_open <= 0.14:
		for side: float in [-1.0, 1.0]:
			var ec: Vector2 = Vector2(side * eye_dx, eye_y - eye_r * 0.14)
			var arc: PackedVector2Array = PackedVector2Array()
			for i: int in 11:
				var a: float = lerpf(0.24, PI - 0.24, float(i) / 10.0)
				arc.append(ec + Vector2(cos(a) * eye_r * 1.16, sin(a) * eye_r * 0.86))
			ci.draw_polyline(_map_head_poly(arc, hc, head_rot, center, facing), outline, maxf(lw * 0.98, 1.4), true)
			# Tiny cozy outer eyelash flick for warm storybook expression.
			var lash0: Vector2 = ec + Vector2(side * eye_r * 1.08, eye_r * 0.20)
			var lash1: Vector2 = ec + Vector2(side * eye_r * 1.32, eye_r * 0.04)
			ci.draw_line(
				_map_head_pt(lash0, hc, head_rot, center, facing),
				_map_head_pt(lash1, hc, head_rot, center, facing),
				outline,
				maxf(lw * 0.70, 1.1),
				true
			)
		return

	# Open or drowsy half-closed glossy storybook eyes!
	var iris_cols: Array[Color] = [style["eye_l"] as Color, style["eye_r"] as Color]
	for idx: int in 2:
		var side: float = -1.0 if idx == 0 else 1.0
		var iris: Color = iris_cols[idx]
		var ec_local: Vector2 = Vector2(side * eye_dx, eye_y)
		var ec_world: Vector2 = _map_head_pt(ec_local, hc, head_rot, center, facing)

		# Vertical squashing subtly when half-lidded.
		var open_y: float = lerpf(0.45, 1.04, clampf(eye_open, 0.0, 1.0))
		var erx: float = eye_r * 0.96
		var ery: float = eye_r * open_y

		# Outer warm ink eye shape.
		var outer_poly: PackedVector2Array = _ellipse_poly(ec_local, erx, ery, 18)
		ci.draw_colored_polygon(_map_head_poly(outer_poly, hc, head_rot, center, facing), outline)

		# Luminous colored iris fill + bright lower-iris glow.
		var iris_poly: PackedVector2Array = _ellipse_poly(ec_local + Vector2(0.0, ery * 0.05), erx * 0.82, ery * 0.82, 16)
		ci.draw_colored_polygon(_map_head_poly(iris_poly, hc, head_rot, center, facing), iris)
		var iris_glow: Color = iris.lightened(0.32)
		iris_glow.a = alpha * 0.65
		var glow_poly: PackedVector2Array = _ellipse_poly(ec_local + Vector2(0.0, ery * 0.34), erx * 0.52, ery * 0.30, 12)
		ci.draw_colored_polygon(_map_head_poly(glow_poly, hc, head_rot, center, facing), iris_glow)

		# Soft dark pupil.
		var pupil_poly: PackedVector2Array = _ellipse_poly(ec_local + Vector2(0.0, ery * 0.02), erx * 0.48, ery * 0.56, 14)
		ci.draw_colored_polygon(_map_head_poly(pupil_poly, hc, head_rot, center, facing), outline)

		# Storybook double catchlight sparkle!
		var glint1: Vector2 = _map_head_pt(ec_local + Vector2(-erx * 0.30, -ery * 0.30), hc, head_rot, center, facing)
		ci.draw_circle(glint1, maxf(eye_r * 0.30 * clampf(eye_open, 0.4, 1.0), 0.9), glint_col)
		if eye_open > 0.55:
			var glint2: Vector2 = _map_head_pt(ec_local + Vector2(erx * 0.28, ery * 0.28), hc, head_rot, center, facing)
			ci.draw_circle(glint2, maxf(eye_r * 0.14, 0.6), glint_col)

		# Drowsy drooping fur eyelid clipped cleanly to the eye contour when eye_open < 0.88.
		if eye_open < 0.88:
			var droop: float = clampf((0.88 - eye_open) / 0.74, 0.0, 1.0)
			var lid_y: float = ec_local.y - ery * lerpf(0.92, -0.25, droop)
			var lid_pts: PackedVector2Array = PackedVector2Array([
				Vector2(ec_local.x - erx * 1.18, ec_local.y - ery * 1.25),
				Vector2(ec_local.x + erx * 1.18, ec_local.y - ery * 1.25),
				Vector2(ec_local.x + erx * 1.18, lid_y),
				Vector2(ec_local.x, lid_y + ery * 0.20 * droop),
				Vector2(ec_local.x - erx * 1.18, lid_y),
			])
			_draw_clipped_head(ci, lid_pts, outer_poly, fur, hc, head_rot, center, facing)
			var lash_line: PackedVector2Array = PackedVector2Array([
				Vector2(ec_local.x - erx * 1.05, lid_y),
				Vector2(ec_local.x, lid_y + ery * 0.20 * droop),
				Vector2(ec_local.x + erx * 1.05, lid_y),
			])
			ci.draw_polyline(_map_head_poly(lash_line, hc, head_rot, center, facing), outline, maxf(lw * 0.95, 1.3), true)
		else:
			# Subtle tiny outer upper lash curl on wide-open cute eyes.
			var lash_a: Vector2 = ec_world + Vector2(side * facing * erx * 0.88, -ery * 0.30)
			var lash_b: Vector2 = ec_world + Vector2(side * facing * erx * 1.14, -ery * 0.46)
			ci.draw_line(lash_a, lash_b, outline, maxf(lw * 0.68, 1.0), true)


static func _draw_mouth(
	ci: CanvasItem,
	rx: float,
	ry: float,
	nose_y: float,
	nose_w: float,
	nose_h: float,
	yawn_amt: float,
	outline: Color,
	lw: float,
	alpha: float,
	night: bool,
	hc: Vector2,
	head_rot: float,
	center: Vector2,
	facing: float
) -> void:
	var mw: float = maxf(lw * 0.78, 1.2)
	if yawn_amt > 0.16:
		var o: float = clampf((yawn_amt - 0.16) / 0.84, 0.22, 1.0)
		var mc: Vector2 = Vector2(0.0, nose_y + ry * 0.30)
		var mrx: float = maxf(rx * 0.21 * o, 2.2)
		var mry: float = maxf(ry * 0.28 * o, 2.8)
		var cav_col: Color = _apply_alpha(_YAWN_CAVITY.darkened(0.10 if night else 0.0), alpha)
		var tng_col: Color = _apply_alpha(_YAWN_TONGUE.darkened(0.06 if night else 0.0), alpha)
		var m_local: PackedVector2Array = _ellipse_poly(mc, mrx, mry, 20)
		var m_world: PackedVector2Array = _map_head_poly(m_local, hc, head_rot, center, facing)
		ci.draw_colored_polygon(m_world, cav_col)
		var t_local: PackedVector2Array = _ellipse_poly(mc + Vector2(0.0, mry * 0.42), mrx * 0.70, mry * 0.48, 16)
		_draw_clipped_head(ci, t_local, m_local, tng_col, hc, head_rot, center, facing)
		ci.draw_polyline(_close_poly(m_world), outline, maxf(lw * 0.85, 1.2), true)
	else:
		# Cozy storybook :3 kitty smile.
		var mr: float = nose_w * 0.96
		var my: float = nose_y + nose_h * 0.62
		for side: float in [-1.0, 1.0]:
			var arc: PackedVector2Array = PackedVector2Array()
			var ac: Vector2 = Vector2(side * mr, my)
			for i: int in 9:
				var a: float = lerpf(0.18, PI - 0.18, float(i) / 8.0)
				arc.append(ac + Vector2(cos(a) * mr, sin(a) * mr * 0.78))
			ci.draw_polyline(_map_head_poly(arc, hc, head_rot, center, facing), outline, mw, true)


# --- Accessories ---------------------------------------------------------------------------------

static func _draw_scarf(
	ci: CanvasItem,
	center: Vector2,
	s: float,
	style: Dictionary,
	anim: Dictionary
) -> void:
	var pose: int = int(anim["pose"])
	var facing: float = float(anim["facing"])
	var outline: Color = style["outline"] as Color
	var lw: float = float(style["lw"])
	var alpha: float = float(style["alpha"])
	var night: bool = bool(style["night"])

	var red: Color = _apply_alpha(_shade_accent(Color("#DD5B52"), night), alpha)
	var red_dark: Color = _apply_alpha(_shade_accent(Color("#B9443C"), night), alpha)
	var stripe: Color = _apply_alpha(_shade_accent(Color("#FFF0D4"), night), alpha)

	var nc: Vector2
	var band_rx: float
	var band_ry: float
	if pose == Pose.CURL:
		nc = Vector2(-0.10 * s, 0.330 * s)
		band_rx = 0.215 * s
		band_ry = 0.048 * s
	elif pose == Pose.LOAF:
		nc = Vector2(-0.08 * s, 0.195 * s)
		band_rx = 0.220 * s
		band_ry = 0.052 * s
	else:
		nc = Vector2(0.0, 0.112 * s)
		band_rx = 0.230 * s
		band_ry = 0.054 * s

	# Cozy hanging knitted scarf tail on the viewer-right side of neck.
	var drop: float = s * (0.11 if pose == Pose.CURL else 0.16)
	var tail_x: float = nc.x + band_rx * 0.50
	var tail_w: float = s * 0.082
	var tail_pts: PackedVector2Array = PackedVector2Array([
		Vector2(tail_x - tail_w * 0.5, nc.y),
		Vector2(tail_x + tail_w * 0.5, nc.y),
		Vector2(tail_x + tail_w * 0.62, nc.y + drop),
		Vector2(tail_x - tail_w * 0.38, nc.y + drop),
	])
	var tw: PackedVector2Array = _map_poly(tail_pts, center, facing)
	ci.draw_colored_polygon(tw, red_dark)
	for frac: float in [0.42, 0.72]:
		var a: Vector2 = tw[0].lerp(tw[3], frac)
		var b: Vector2 = tw[1].lerp(tw[2], frac)
		ci.draw_line(a, b, stripe, maxf(lw * 0.85, 1.2), true)
	ci.draw_polyline(_close_poly(tw), outline, maxf(lw * 0.82, 1.2), true)
	# Tiny knit fringe at bottom of scarf tail.
	for i: int in 3:
		var f0: Vector2 = tw[3].lerp(tw[2], 0.18 + 0.32 * float(i))
		ci.draw_line(f0, f0 + Vector2(0.0, s * 0.024), outline, maxf(lw * 0.58, 1.0), true)

	# Knitted collar band: a curved crescent that wraps under the chin (a flat full ellipse read as a plate).
	var outer_rx: float = band_rx * 0.78
	var outer_ry: float = band_ry * 1.45
	var inner_rx: float = band_rx * 0.70
	var inner_ry: float = band_ry * 0.45
	var lift: float = band_ry * 0.85
	var band_pts: PackedVector2Array = PackedVector2Array()
	var steps: int = 14
	for i: int in steps + 1:
		var t: float = PI * float(i) / float(steps)
		band_pts.append(nc + Vector2(cos(t) * outer_rx, sin(t) * outer_ry))
	for i: int in range(steps, -1, -1):
		var t2: float = PI * float(i) / float(steps)
		band_pts.append(nc + Vector2(cos(t2) * inner_rx, sin(t2) * inner_ry - lift))
	var band_poly: PackedVector2Array = _map_poly(band_pts, center, facing)
	ci.draw_colored_polygon(band_poly, red)
	# Knit ridges across the band.
	for k: int in 4:
		var tk: float = PI * (0.2 + 0.2 * float(k))
		var a2: Vector2 = nc + Vector2(cos(tk) * outer_rx, sin(tk) * outer_ry)
		var b2: Vector2 = nc + Vector2(cos(tk) * inner_rx, sin(tk) * inner_ry - lift)
		var m: PackedVector2Array = _map_poly(PackedVector2Array([a2, b2]), center, facing)
		ci.draw_line(m[0], m[1], red_dark, maxf(lw * 0.7, 1.0), true)
	ci.draw_polyline(_close_poly(band_poly), outline, maxf(lw * 0.85, 1.2), true)


static func _draw_bow(
	ci: CanvasItem,
	center: Vector2,
	s: float,
	style: Dictionary,
	anim: Dictionary
) -> void:
	var pose: int = int(anim["pose"])
	var facing: float = float(anim["facing"])
	var outline: Color = style["outline"] as Color
	var lw: float = float(style["lw"])
	var alpha: float = float(style["alpha"])
	var night: bool = bool(style["night"])

	var bow_col: Color = _apply_alpha(_shade_accent(Color("#F084A2"), night), alpha)
	var bow_hi: Color = _apply_alpha(_shade_accent(Color("#FBAEC3"), night), alpha)
	var nc: Vector2
	if pose == Pose.CURL:
		nc = Vector2(-0.12 * s, 0.345 * s)
	elif pose == Pose.LOAF:
		nc = Vector2(-0.085 * s, 0.205 * s)
	else:
		nc = Vector2(0.0, 0.122 * s)

	var ww: float = s * 0.105
	var wh: float = s * 0.056
	var blw: float = maxf(lw * 0.78, 1.1)
	for side: float in [-1.0, 1.0]:
		var loop_pts: PackedVector2Array = PackedVector2Array([
			nc,
			nc + Vector2(side * ww * 0.78, -wh),
			nc + Vector2(side * ww, -wh * 0.28),
			nc + Vector2(side * ww, wh * 0.34),
			nc + Vector2(side * ww * 0.74, wh),
		])
		var lw_pts: PackedVector2Array = _map_poly(loop_pts, center, facing)
		ci.draw_colored_polygon(lw_pts, bow_col)
		ci.draw_polyline(_close_poly(lw_pts), outline, blw, true)

	var kc: Vector2 = _map_pt(nc, center, facing)
	var kr: float = maxf(s * 0.032, 2.2)
	ci.draw_circle(kc, kr, bow_hi)
	ci.draw_arc(kc, kr, 0.0, TAU, 16, outline, blw, true)


static func _draw_glasses(
	ci: CanvasItem,
	rx: float,
	eye_dx: float,
	eye_y: float,
	eye_r: float,
	outline: Color,
	lw: float,
	alpha: float,
	hc: Vector2,
	head_rot: float,
	center: Vector2,
	facing: float
) -> void:
	var rim_r: float = eye_r * 1.48
	var rim_w: float = maxf(lw * 0.76, 1.2)
	var lens_col: Color = Color(1.0, 0.99, 0.96, 0.18 * alpha)
	var shine_col: Color = Color(1.0, 1.0, 1.0, 0.56 * alpha)
	for side: float in [-1.0, 1.0]:
		var lc_local: Vector2 = Vector2(side * eye_dx, eye_y)
		var lc: Vector2 = _map_head_pt(lc_local, hc, head_rot, center, facing)
		ci.draw_circle(lc, rim_r, lens_col)
		ci.draw_arc(lc, rim_r, 0.0, TAU, 22, outline, rim_w, true)
		ci.draw_arc(lc, rim_r * 0.66, PI * 1.12, PI * 1.48, 6, shine_col, maxf(rim_w * 0.75, 1.0), true)
		var arm_a: Vector2 = _map_head_pt(Vector2(side * (eye_dx + rim_r), eye_y - rim_r * 0.22), hc, head_rot, center, facing)
		var arm_b: Vector2 = _map_head_pt(Vector2(side * rx * 0.96, eye_y - rim_r * 0.50), hc, head_rot, center, facing)
		ci.draw_line(arm_a, arm_b, outline, rim_w, true)
	var gap_half: float = maxf(eye_dx - rim_r, 0.8)
	var bridge: PackedVector2Array = PackedVector2Array()
	for i: int in 7:
		var a: float = lerpf(PI, TAU, float(i) / 6.0)
		bridge.append(Vector2(cos(a) * gap_half, eye_y - rim_r * 0.12 + sin(a) * rim_r * 0.30))
	ci.draw_polyline(_map_head_poly(bridge, hc, head_rot, center, facing), outline, rim_w, true)


static func _draw_head_accessory(
	ci: CanvasItem,
	acc: StringName,
	rx: float,
	ry: float,
	t_l_out: float,
	t_r_out: float,
	outline: Color,
	lw: float,
	alpha: float,
	night: bool,
	hc: Vector2,
	head_rot: float,
	center: Vector2,
	facing: float
) -> void:
	var alw: float = maxf(lw * 0.68, 1.1)

	if acc == _SignatureCats.ACCESSORY_DAISY:
		var dc_local: Vector2 = _head_pt(rx, ry, t_r_out) + Vector2(-rx * 0.06, -ry * 0.02)
		var dc: Vector2 = _map_head_pt(dc_local, hc, head_rot, center, facing)
		var pr: float = clampf(rx * 0.105, 1.8, 12.0)
		var petal_col: Color = _apply_alpha(_shade_accent(Color("#FFFDF6"), night), alpha)
		var mid_col: Color = _apply_alpha(_shade_accent(Color("#F6C442"), night), alpha)
		var p_centers: Array[Vector2] = []
		for i: int in 7:
			var a: float = float(i) * TAU / 7.0 - PI * 0.5
			p_centers.append(dc + Vector2(cos(a), sin(a)) * pr * 1.05)
		for pc: Vector2 in p_centers:
			ci.draw_circle(pc, pr * 0.62 + alw, outline)
		for pc: Vector2 in p_centers:
			ci.draw_circle(pc, pr * 0.62, petal_col)
		ci.draw_circle(dc, pr * 0.62, mid_col)
		ci.draw_arc(dc, pr * 0.62, 0.0, TAU, 14, outline, maxf(alw * 0.85, 0.9), true)

	elif acc == _SignatureCats.ACCESSORY_CROWN:
		var base: Vector2 = Vector2(0.0, -ry * 0.92)
		var cw: float = rx * 0.50
		var ch: float = ry * 0.36
		var tilt: float = -0.10
		var raw: PackedVector2Array = PackedVector2Array([
			Vector2(-cw * 0.5, 0.0),
			Vector2(-cw * 0.5, -ch),
			Vector2(-cw * 0.24, -ch * 0.46),
			Vector2(0.0, -ch * 1.08),
			Vector2(cw * 0.24, -ch * 0.46),
			Vector2(cw * 0.5, -ch),
			Vector2(cw * 0.5, 0.0),
		])
		for i: int in raw.size():
			raw[i] = base + raw[i].rotated(tilt)
		var gold: Color = _apply_alpha(_shade_accent(Color("#F4C450"), night), alpha)
		var jewel: Color = _apply_alpha(_shade_accent(Color("#E66F93"), night), alpha)
		var cw_pts: PackedVector2Array = _map_head_poly(raw, hc, head_rot, center, facing)
		ci.draw_colored_polygon(cw_pts, gold)
		ci.draw_polyline(_close_poly(cw_pts), outline, alw, true)
		var jr: float = maxf(cw * 0.075, 1.0)
		for tip_i: int in [1, 3, 5]:
			ci.draw_circle(cw_pts[tip_i], jr, jewel)
		var gem_c: Vector2 = _map_head_pt(base + Vector2(0.0, -ch * 0.32).rotated(tilt), hc, head_rot, center, facing)
		ci.draw_circle(gem_c, jr * 1.2, jewel)

	elif acc == _SignatureCats.ACCESSORY_PETAL:
		var pc_local: Vector2 = _head_pt(rx, ry, t_l_out) + Vector2(rx * 0.14, ry * 0.06)
		var prx: float = clampf(rx * 0.145, 2.2, 14.0)
		var pry: float = prx * 0.62
		var p_col: Color = _apply_alpha(_shade_accent(Color("#F8B6C9"), night), alpha)
		var p_pts: PackedVector2Array = _ellipse_poly(Vector2.ZERO, prx, pry, 14)
		for i: int in p_pts.size():
			p_pts[i] = pc_local + p_pts[i].rotated(-0.55)
		var pw: PackedVector2Array = _map_head_poly(p_pts, hc, head_rot, center, facing)
		ci.draw_colored_polygon(pw, p_col)
		ci.draw_polyline(_close_poly(pw), outline, alw, true)
		var tip_w: Vector2 = _map_head_pt(pc_local + Vector2(prx, 0.0).rotated(-0.55), hc, head_rot, center, facing)
		var mid_w: Vector2 = _map_head_pt(pc_local + Vector2(prx * 0.52, 0.0).rotated(-0.55), hc, head_rot, center, facing)
		ci.draw_line(tip_w, mid_w, outline, maxf(alw * 0.8, 0.9), true)

	elif acc == _CatCatalog.ACCESSORY_MOON:
		# True geometric crescent moon polygon (no opaque cutout circle).
		var mc: Vector2 = _map_head_pt(Vector2(0.0, -ry * 0.62), hc, head_rot, center, facing)
		var mr: float = clampf(rx * 0.17, 2.4, 15.0)
		var moon_col: Color = _apply_alpha(_shade_accent(Color("#FFE496"), night), alpha)
		var c_pts: PackedVector2Array = _crescent_poly(mc, mr)
		if c_pts.size() >= 3:
			ci.draw_colored_polygon(c_pts, moon_col)
			ci.draw_polyline(_close_poly(c_pts), outline, maxf(alw * 0.85, 1.0), true)

	elif acc == _CatCatalog.ACCESSORY_STAR:
		var sc: Vector2 = _map_head_pt(_head_pt(rx, ry, t_r_out) + Vector2(-rx * 0.10, ry * 0.02), hc, head_rot, center, facing)
		var sr: float = clampf(rx * 0.21, 2.8, 18.0)
		var star_col: Color = _apply_alpha(_shade_accent(Color("#FFE89C"), night), alpha)
		_draw_star4(ci, sc, sr + alw * 1.1, outline)
		_draw_star4(ci, sc, sr, star_col)


# --- Geometry & Polygon Helpers ------------------------------------------------------------------

static func _head_pt(rx: float, ry: float, angle: float) -> Vector2:
	var c: float = cos(angle)
	var sn: float = sin(angle)
	# Subtle chubby storybook cheek fullness on lower sides + gently cushioned chin.
	var cheek: float = 1.0 + 0.075 * exp(-pow((sn - 0.32) / 0.42, 2.0))
	var chin: float = 1.0 - 0.04 * maxf(sn, 0.0) * maxf(sn, 0.0)
	return Vector2(c * rx * cheek, sn * ry * chin)


static func _append_head_arc(
	out: PackedVector2Array,
	rx: float,
	ry: float,
	a_start: float,
	a_end: float,
	steps: int
) -> void:
	for i: int in range(steps + 1):
		var a: float = lerpf(a_start, a_end, float(i) / float(steps))
		var pt: Vector2 = _head_pt(rx, ry, a)
		if out.is_empty() or out[out.size() - 1].distance_squared_to(pt) > 0.0001:
			out.append(pt)


static func _append_rounded_ear(
	out: PackedVector2Array,
	base_a: Vector2,
	tip: Vector2,
	base_b: Vector2
) -> void:
	var q_in: Vector2 = base_a.lerp(tip, 0.72)
	var q_out: Vector2 = base_b.lerp(tip, 0.72)
	var mid_a: Vector2 = base_a.lerp(tip, 0.38) + (tip - base_b).normalized() * (base_a.distance_to(tip) * 0.06)
	out.append(mid_a)
	for i: int in 7:
		var t: float = float(i) / 6.0
		var omt: float = 1.0 - t
		var pt: Vector2 = omt * omt * q_in + 2.0 * omt * t * tip + t * t * q_out
		out.append(pt)
	var mid_b: Vector2 = base_b.lerp(tip, 0.38) + (tip - base_a).normalized() * (base_b.distance_to(tip) * 0.06)
	out.append(mid_b)


static func _cozy_loaf_poly(bc: Vector2, rx: float, ry: float, flat_bottom: float, segs: int) -> PackedVector2Array:
	var pts: PackedVector2Array = PackedVector2Array()
	pts.resize(segs)
	for i: int in segs:
		var a: float = TAU * float(i) / float(segs)
		var c: float = cos(a)
		var sn: float = sin(a)
		var y_mul: float = 1.0 - flat_bottom * maxf(sn, 0.0) * maxf(sn, 0.0)
		var x_mul: float = 1.0 + 0.05 * maxf(sn, 0.0)
		pts[i] = bc + Vector2(c * rx * x_mul, sn * ry * y_mul)
	return pts


static func _seated_pear_poly(bc: Vector2, rx: float, ry: float, segs: int) -> PackedVector2Array:
	var pts: PackedVector2Array = PackedVector2Array()
	pts.resize(segs)
	for i: int in segs:
		var a: float = TAU * float(i) / float(segs)
		var c: float = cos(a)
		var sn: float = sin(a)
		# Slender cozy shoulders at top, plump round marshmallow hips at bottom.
		var taper: float = lerpf(0.72, 1.06, clampf((sn + 1.0) * 0.5, 0.0, 1.0))
		var flat: float = 1.0 - 0.08 * maxf(sn, 0.0) * maxf(sn, 0.0)
		pts[i] = bc + Vector2(c * rx * taper, sn * ry * flat)
	return pts


static func _ellipse_poly(c: Vector2, rx: float, ry: float, segs: int) -> PackedVector2Array:
	var pts: PackedVector2Array = PackedVector2Array()
	pts.resize(segs)
	for i: int in segs:
		var a: float = TAU * float(i) / float(segs)
		pts[i] = c + Vector2(cos(a) * rx, sin(a) * ry)
	return pts


static func _ribbon_poly(spine: PackedVector2Array, half_w: float) -> PackedVector2Array:
	var n: int = spine.size()
	if n < 2:
		return PackedVector2Array()
	var left: PackedVector2Array = PackedVector2Array()
	var right: PackedVector2Array = PackedVector2Array()
	for i: int in n:
		var prev: Vector2 = spine[maxi(i - 1, 0)]
		var next: Vector2 = spine[mini(i + 1, n - 1)]
		var dir: Vector2 = (next - prev)
		if dir.length_squared() < 0.0001:
			dir = Vector2.RIGHT
		else:
			dir = dir.normalized()
		var perp: Vector2 = Vector2(-dir.y, dir.x) * half_w
		left.append(spine[i] + perp)
		right.append(spine[i] - perp)
	var out: PackedVector2Array = PackedVector2Array()
	for p: Vector2 in left:
		out.append(p)
	for i: int in range(n - 1, -1, -1):
		out.append(right[i])
	return out


static func _crescent_poly(mc: Vector2, outer_r: float) -> PackedVector2Array:
	var ic: Vector2 = mc + Vector2(outer_r * 0.56, -outer_r * 0.26)
	var inner_r: float = outer_r * 0.80
	var d: float = mc.distance_to(ic)
	if d <= 0.001:
		return PackedVector2Array()
	var dir_ang: float = (ic - mc).angle()
	var cos_a: float = clampf((outer_r * outer_r + d * d - inner_r * inner_r) / (2.0 * outer_r * d), -1.0, 1.0)
	var half_outer: float = acos(cos_a)
	var a_start: float = dir_ang + half_outer
	var a_end: float = dir_ang + TAU - half_outer
	var pts: PackedVector2Array = PackedVector2Array()
	for i: int in 15:
		var a: float = lerpf(a_start, a_end, float(i) / 14.0)
		pts.append(mc + Vector2(cos(a) * outer_r, sin(a) * outer_r))
	var p_end: Vector2 = mc + Vector2(cos(a_end) * outer_r, sin(a_end) * outer_r)
	var p_start: Vector2 = mc + Vector2(cos(a_start) * outer_r, sin(a_start) * outer_r)
	var inner_mid: float = (mc - ic).angle()
	var ia0: float = wrapf((p_end - ic).angle() - inner_mid, -PI, PI)
	var ia1: float = wrapf((p_start - ic).angle() - inner_mid, -PI, PI)
	for i: int in range(1, 11):
		var a: float = inner_mid + lerpf(ia0, ia1, float(i) / 11.0)
		pts.append(ic + Vector2(cos(a) * inner_r, sin(a) * inner_r))
	return pts


static func _draw_star4(ci: CanvasItem, c: Vector2, r: float, col: Color) -> void:
	if r <= 0.4 or col.a <= 0.002:
		return
	var inner: float = r * 0.34
	var pts: PackedVector2Array = PackedVector2Array([
		c + Vector2(0.0, -r),
		c + Vector2(inner, -inner),
		c + Vector2(r, 0.0),
		c + Vector2(inner, inner),
		c + Vector2(0.0, r),
		c + Vector2(-inner, inner),
		c + Vector2(-r, 0.0),
		c + Vector2(-inner, -inner),
	])
	ci.draw_colored_polygon(pts, col)


static func _sample_cubic_bezier(p0: Vector2, p1: Vector2, p2: Vector2, p3: Vector2, segs: int) -> PackedVector2Array:
	var pts: PackedVector2Array = PackedVector2Array()
	pts.resize(segs + 1)
	for i: int in range(segs + 1):
		var t: float = float(i) / float(segs)
		var u: float = 1.0 - t
		pts[i] = u * u * u * p0 + 3.0 * u * u * t * p1 + 3.0 * u * t * t * p2 + t * t * t * p3
	return pts


static func _close_poly(pts: PackedVector2Array) -> PackedVector2Array:
	if pts.is_empty():
		return pts
	var closed: PackedVector2Array = PackedVector2Array(pts)
	closed.append(pts[0])
	return closed


static func _rotate_around(pt: Vector2, pivot: Vector2, angle: float) -> Vector2:
	return pivot + (pt - pivot).rotated(angle)


static func _map_pt(local: Vector2, center: Vector2, facing: float) -> Vector2:
	return Vector2(center.x + local.x * facing, center.y + local.y)


static func _map_poly(pts: PackedVector2Array, center: Vector2, facing: float) -> PackedVector2Array:
	var out: PackedVector2Array = PackedVector2Array()
	out.resize(pts.size())
	for i: int in pts.size():
		out[i] = Vector2(center.x + pts[i].x * facing, center.y + pts[i].y)
	return out


static func _map_head_pt(
	local: Vector2,
	hc: Vector2,
	head_rot: float,
	center: Vector2,
	facing: float
) -> Vector2:
	var p: Vector2 = hc + (local.rotated(head_rot) if not is_zero_approx(head_rot) else local)
	return Vector2(center.x + p.x * facing, center.y + p.y)


static func _map_head_poly(
	pts: PackedVector2Array,
	hc: Vector2,
	head_rot: float,
	center: Vector2,
	facing: float
) -> PackedVector2Array:
	var out: PackedVector2Array = PackedVector2Array()
	out.resize(pts.size())
	var has_rot: bool = not is_zero_approx(head_rot)
	for i: int in pts.size():
		var p: Vector2 = hc + (pts[i].rotated(head_rot) if has_rot else pts[i])
		out[i] = Vector2(center.x + p.x * facing, center.y + p.y)
	return out


static func _draw_clipped_local(
	ci: CanvasItem,
	patch: PackedVector2Array,
	clip: PackedVector2Array,
	col: Color,
	center: Vector2,
	facing: float
) -> void:
	if patch.size() < 3 or clip.size() < 3 or col.a <= 0.002:
		return
	var parts: Array[PackedVector2Array] = Geometry2D.intersect_polygons(patch, clip)
	for part: PackedVector2Array in parts:
		if part.size() >= 3:
			ci.draw_colored_polygon(_map_poly(part, center, facing), col)


static func _draw_clipped_head(
	ci: CanvasItem,
	patch: PackedVector2Array,
	clip: PackedVector2Array,
	col: Color,
	hc: Vector2,
	head_rot: float,
	center: Vector2,
	facing: float
) -> void:
	if patch.size() < 3 or clip.size() < 3 or col.a <= 0.002:
		return
	var parts: Array[PackedVector2Array] = Geometry2D.intersect_polygons(patch, clip)
	for part: PackedVector2Array in parts:
		if part.size() >= 3:
			ci.draw_colored_polygon(_map_head_poly(part, hc, head_rot, center, facing), col)


# --- Color & Dictionary Helpers ------------------------------------------------------------------

static func _apply_alpha(c: Color, alpha: float) -> Color:
	return Color(c.r, c.g, c.b, c.a * alpha)


static func _shade_for_time(col: Color, night: bool) -> Color:
	if not night:
		return col
	# Cooler moonlight tint at night while preserving cozy coat readability.
	var cooled: Color = col.lerp(Color("#B6B2DE"), 0.14)
	return Color.from_hsv(cooled.h, cooled.s * 0.92, cooled.v * 0.93, col.a)


static func _shade_accent(col: Color, night: bool) -> Color:
	if not night:
		return col
	var cooled: Color = col.lerp(Color("#C9C2E8"), 0.10)
	return Color.from_hsv(cooled.h, cooled.s * 0.94, cooled.v * 0.94, col.a)


static func _outline_color(raw_fur: Color, night: bool, alpha: float) -> Color:
	# Warm cocoa outline by day, deep twilight plum by night; always harmonized with fur, never pure black.
	var target_ink: Color = _COOL_INK_NIGHT if night else _WARM_INK_DAY
	var fur_dark: Color = raw_fur.darkened(0.56)
	var ink: Color = fur_dark.lerp(target_ink, 0.56)
	if raw_fur.v < 0.38:
		ink = raw_fur.darkened(0.38).lerp(target_ink, 0.45)
	return Color(ink.r, ink.g, ink.b, alpha)


static func _back_shade_color(raw_fur: Color, night: bool, alpha: float) -> Color:
	var base: Color = _shade_for_time(raw_fur, night)
	var shade: Color = base.darkened(0.10 if night else 0.08).lerp(_NIGHT_SHADE_TINT if night else _DAY_SHADE_TINT, 0.14 if night else 0.08)
	return Color(shade.r, shade.g, shade.b, 0.55 * alpha)


static func _belly_color(raw_fur: Color, night: bool, alpha: float) -> Color:
	var base: Color = _shade_for_time(raw_fur, night)
	var light: Color = base.lightened(0.26).lerp(Color("#FFF9F0") if not night else Color("#E6E0F5"), 0.22)
	return Color(light.r, light.g, light.b, 0.72 * alpha)


static func _inner_ear_color(
	raw_fur: Color,
	raw_pat: Color,
	custom_ear: Color,
	pat: StringName,
	ears_style: StringName,
	night: bool,
	alpha: float
) -> Color:
	var c: Color
	if ears_style == _SignatureCats.EARS_FOLDED:
		c = _shade_for_time(raw_fur, night).darkened(0.14)
	elif pat == _SignatureCats.PATTERN_POINTS:
		c = _shade_for_time(raw_pat, night).lerp(custom_ear, 0.26)
	else:
		c = _shade_accent(custom_ear, night).lerp(_shade_for_time(raw_fur, night), 0.18)
	return Color(c.r, c.g, c.b, 0.90 * alpha)


static func _extract_eyes(look: Dictionary) -> Array[Color]:
	var raw: Variant = look.get("eyes", null)
	if raw is Array:
		var arr: Array = raw as Array
		if arr.size() >= 2 and arr[0] is Color and arr[1] is Color:
			return [arr[0] as Color, arr[1] as Color]
		if arr.size() >= 1 and arr[0] is Color:
			var one: Color = arr[0] as Color
			return [one, one]
	return [_DEFAULT_EYE, _DEFAULT_EYE]


static func _dict_float(d: Dictionary, key: String, fallback: float) -> float:
	if not d.has(key):
		return fallback
	var v: Variant = d[key]
	if v is float or v is int:
		return float(v)
	return fallback


static func _dict_int(d: Dictionary, key: String, fallback: int) -> int:
	if not d.has(key):
		return fallback
	var v: Variant = d[key]
	if v is int or v is float:
		return int(v)
	return fallback


static func _dict_bool(d: Dictionary, key: String, fallback: bool) -> bool:
	if not d.has(key):
		return fallback
	var v: Variant = d[key]
	if v is bool:
		return v as bool
	return fallback


static func _dict_color(d: Dictionary, key: String, fallback: Color) -> Color:
	if not d.has(key):
		return fallback
	var v: Variant = d[key]
	if v is Color:
		return v as Color
	return fallback


static func _dict_string_name(d: Dictionary, key: String, fallback: StringName) -> StringName:
	if not d.has(key):
		return fallback
	var v: Variant = d[key]
	if v is StringName:
		return v as StringName
	if v is String:
		return StringName(v as String)
	return fallback
