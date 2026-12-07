class_name RoomArtKyoto
extends RefCounted

## Day 16 (design 8.2 / EK A room 9): Kyoto House main-menu vignette.
## Serene Japanese room with sliding shoji screens opening onto a Kyoto garden, tatami floor,
## and a warm wooden andon floor lantern.
## Cumulative 50-level stages:
##   1  empty room + shoji screens & garden view + tatami floor + andon floor lantern
##   10 woven Japanese floor runner rug
##   20 low wooden chabudai table with tea set (kyusu teapot + two matcha teacups) + zabuton + hanging scroll
##   30 potted bonsai on wooden stand + stone lantern (toro) in the garden + blossoming sakura branch & petals
##   40 woven straw cat bed + temari ball toy + Sakura (white-red-black Japanese Bobtail, pom-pom tail, petal)
##   50 final futon bed (with napping kitten tucked under rose duvet) + warm string lights
## Drawn purely with CanvasItem.draw_* and Palette / RoomTheme colours (no text).

const PaletteScript = preload("res://scripts/autoload/palette.gd")
const RoomThemeScript = preload("res://scripts/core/room_theme.gd")

const ROOM_INDEX: int = 8

static var _glow_texture: GradientTexture2D = null


static func draw(ci: CanvasItem, w: float, h: float, stage: int, night: bool) -> void:
	if ci == null or w < 10.0 or h < 10.0:
		return
	var u: float = minf(w, h * 1.6) / 100.0
	var bg_col: Color = _pcolor("bg", night)
	var text_col: Color = _pcolor("text", night)
	var grid_col: Color = _pcolor("grid", night)
	var lamp_col: Color = _pcolor("lamp", night)
	var ink: Color = Color(text_col.r, text_col.g, text_col.b, 0.55 if night else 0.45)
	var day_text: Color = _pcolor("text", false)
	var cat_ink: Color = Color(day_text.r, day_text.g, day_text.b, 0.72 if night else 0.58)

	var floor_y: float = h * 0.70
	var shoji_top: float = h * 0.10
	var shoji_bot: float = maxf(shoji_top + 6.0, floor_y - u * 1.4)
	var shoji_r: Rect2 = Rect2(Vector2(w * 0.14, shoji_top), Vector2(w * 0.64, shoji_bot - shoji_top))
	var panel_w: float = shoji_r.size.x * 0.22
	var open_r: Rect2 = Rect2(
		Vector2(shoji_r.position.x + panel_w, shoji_r.position.y),
		Vector2(maxf(4.0, shoji_r.size.x - panel_w * 2.0), shoji_r.size.y)
	)
	var lamp_x: float = w * 0.915
	var lamp_base_y: float = floor_y + u * 4.4
	var lamp_mid_y: float = lamp_base_y - u * 9.6

	_draw_wall_and_shoji(ci, w, floor_y, shoji_r, open_r, u, night, bg_col, grid_col, lamp_col, ink, stage >= 30)
	_draw_tatami_floor(ci, w, h, floor_y, u, night, ink)

	# Warm radial glow from the andon paper lantern at night.
	if night:
		var glow_r: float = minf(u * 30.0, minf(w - lamp_x + u * 18.0, h * 0.58) * 1.6)
		_draw_glow(ci, Vector2(lamp_x, lamp_mid_y), glow_r, lamp_col, 0.34)

	if stage >= 50:
		_draw_string_lights(ci, w, h, u, night, lamp_col, text_col)

	if stage >= 10:
		var rug_half: Vector2 = Vector2(minf(w * 0.21, u * 21.0), u * 4.4)
		_draw_kyoto_rug(ci, Vector2(w * 0.46, floor_y + u * 10.6), rug_half, u, night, bg_col, ink)

	if stage >= 20:
		_draw_hanging_scroll(ci, Vector2(w * 0.835, h * 0.14), u, night, bg_col, grid_col, lamp_col, ink)
		_draw_chabudai_and_tea(ci, w * 0.30, floor_y + u * 0.5, floor_y + u * 5.8, u, night, bg_col, lamp_col, ink)

	if stage >= 30:
		_draw_bonsai_on_stand(ci, Vector2(w * 0.11, floor_y + u * 4.8), u, night, ink)
		_draw_fallen_petals(ci, w, floor_y, u, night)

	if stage >= 40:
		_draw_sakura_bed_and_toy(ci, Vector2(w * 0.50, floor_y + u * 10.6), u, night, bg_col, text_col, ink, cat_ink)

	if stage >= 50:
		_draw_futon_bed(ci, Vector2(w * 0.755, floor_y + u * 9.4), w, u, night, bg_col, text_col, ink, cat_ink)

	_draw_andon_lamp(ci, lamp_x, lamp_base_y, u, night, bg_col, lamp_col, ink)


# --- Wall, shoji screens, garden view & tatami floor -----------------------------------------------

static func _draw_wall_and_shoji(ci: CanvasItem, w: float, floor_y: float, shoji_r: Rect2, open_r: Rect2,
		u: float, night: bool, bg_col: Color, grid_col: Color, lamp_col: Color, ink: Color,
		garden_decor: bool) -> void:
	var inner_w: float = maxf(w - 4.0, 2.0)
	var wall_h: float = maxf(floor_y - 2.0, 2.0)
	var top_r: int = int(minf(22.0, minf(inner_w * 0.5, wall_h)))

	# Warm Japanese juraku plaster wall.
	var wall_col: Color = bg_col.lerp(grid_col, 0.38) if night else bg_col.lerp(grid_col, 0.16)
	ci.draw_style_box(_rounded_box(wall_col, top_r, top_r, 0, 0), Rect2(Vector2(2.0, 2.0), Vector2(inner_w, wall_h)))

	var wood: Color = _blanket(0, night).lerp(_blanket(4, night), 0.45).darkened(0.38 if night else 0.28)
	var wood_dark: Color = wood.darkened(0.16)
	var beam_h: float = maxf(2.0, u * 1.45)

	# Upper horizontal nageshi beam across the wall.
	ci.draw_rect(Rect2(Vector2(2.0, shoji_r.position.y - beam_h), Vector2(inner_w, beam_h)), wood, true)
	ci.draw_line(Vector2(2.0, shoji_r.position.y - beam_h), Vector2(w - 2.0, shoji_r.position.y - beam_h),
		Color(ink.r, ink.g, ink.b, 0.30), maxf(1.0, u * 0.30), true)

	# Open garden backdrop behind the shoji opening.
	_draw_garden_view(ci, open_r, u, night, bg_col, lamp_col, ink, garden_decor)

	# Left and right sliding translucent shoji paper screen panels.
	var left_panel: Rect2 = Rect2(
		shoji_r.position,
		Vector2(maxf(2.0, open_r.position.x - shoji_r.position.x), shoji_r.size.y)
	)
	var right_panel: Rect2 = Rect2(
		Vector2(open_r.end.x, shoji_r.position.y),
		Vector2(maxf(2.0, shoji_r.end.x - open_r.end.x), shoji_r.size.y)
	)
	_draw_shoji_panel(ci, left_panel, u, night, bg_col, grid_col, lamp_col, wood, ink, true)
	_draw_shoji_panel(ci, right_panel, u, night, bg_col, grid_col, lamp_col, wood, ink, false)

	# Vertical cedar posts (hashira) framing the shoji bay and outer lintel track.
	var post_w: float = maxf(2.0, u * 1.35)
	var post_xs: Array[float] = [shoji_r.position.x - post_w * 0.5, shoji_r.end.x - post_w * 0.5]
	for px: float in post_xs:
		ci.draw_rect(Rect2(Vector2(px, 2.0), Vector2(post_w, maxf(2.0, floor_y - 2.0))), wood_dark, true)
		ci.draw_line(Vector2(px, 2.0), Vector2(px, floor_y), Color(ink.r, ink.g, ink.b, 0.28), maxf(1.0, u * 0.25), true)

	# Lower wooden shoji track / sill (shikii) right along the floor line.
	var track_h: float = maxf(2.0, floor_y - shoji_r.end.y)
	ci.draw_rect(Rect2(Vector2(2.0, shoji_r.end.y), Vector2(inner_w, track_h)), wood, true)
	ci.draw_line(Vector2(2.0, shoji_r.end.y), Vector2(w - 2.0, shoji_r.end.y),
		Color(ink.r, ink.g, ink.b, 0.32), maxf(1.1, u * 0.32), true)


static func _draw_garden_view(ci: CanvasItem, r: Rect2, u: float, night: bool, bg_col: Color,
		lamp_col: Color, ink: Color, garden_decor: bool) -> void:
	var sky: Color = bg_col.darkened(0.36) if night else _blanket(3, false).lightened(0.42)
	ci.draw_rect(r, sky, true)

	var veranda_h: float = minf(r.size.y * 0.14, u * 2.5)
	var veranda_y: float = r.end.y - veranda_h
	var garden_h: float = minf(r.size.y * 0.16, u * 3.4)
	var horizon_y: float = veranda_y - garden_h

	# Soft warm horizon blush above the distant Kyoto hills.
	var haze_h: float = maxf(2.0, (horizon_y - r.position.y) * 0.28)
	var rose_tint: Color = _blanket(5, false).lerp(_blanket(4, false), 0.45)
	var haze_col: Color = Color(lamp_col.r, lamp_col.g, lamp_col.b, 0.08) if night \
		else Color(rose_tint.r, rose_tint.g, rose_tint.b, 0.26)
	ci.draw_rect(Rect2(Vector2(r.position.x, horizon_y - haze_h), Vector2(r.size.x, haze_h)), haze_col, true)

	# Sun & cloud by day; crescent moon & stars at night (upper-left so sakura branch frames right).
	var cel_c: Vector2 = Vector2(r.position.x + r.size.x * 0.30, r.position.y + r.size.y * 0.24)
	if night:
		ci.draw_circle(cel_c, u * 3.2, lamp_col)
		ci.draw_circle(cel_c + Vector2(u * 1.4, -u * 0.9), u * 2.7, sky)
		_draw_glow(ci, cel_c, u * 7.5, lamp_col, 0.18)
		var stars: Array[Vector2] = [
			Vector2(0.12, 0.14), Vector2(0.46, 0.16), Vector2(0.60, 0.28),
			Vector2(0.18, 0.40), Vector2(0.76, 0.14), Vector2(0.42, 0.38),
		]
		for i: int in range(stars.size()):
			var sr: float = u * (0.65 if i % 2 == 0 else 0.48)
			ci.draw_circle(r.position + r.size * stars[i], sr, Color(lamp_col.r, lamp_col.g, lamp_col.b, 0.85))
	else:
		var sun: Color = _blanket(4, false)
		ci.draw_circle(cel_c, u * 4.8, Color(sun.r, sun.g, sun.b, 0.32))
		ci.draw_circle(cel_c, u * 3.1, sun)
		var cloud: Color = Color(1.0, 1.0, 1.0, 0.80)
		var cc: Vector2 = Vector2(r.position.x + r.size.x * 0.56, r.position.y + r.size.y * 0.22)
		ci.draw_circle(cc, u * 2.1, cloud)
		ci.draw_circle(cc + Vector2(u * 2.2, u * 0.5), u * 1.6, cloud)
		ci.draw_circle(cc + Vector2(-u * 2.0, u * 0.5), u * 1.5, cloud)

	# Distant misty hills and a small Kyoto pagoda roof silhouette on the far ridge.
	var leaf: Color = _pcolor("positive", night)
	var hill_far: Color = leaf.lerp(sky, 0.62)
	var hill_near: Color = leaf.lerp(sky, 0.44)
	var far_hill: PackedVector2Array = _hill_poly(r.position.x, r.end.x, horizon_y + 1.0, u * 6.2, 0.35, 18)
	ci.draw_colored_polygon(far_hill, hill_far)
	_draw_distant_pagoda(ci, Vector2(r.position.x + r.size.x * 0.74, horizon_y - u * 4.2), u * 0.72,
		hill_near.darkened(0.14), night, lamp_col)
	var near_hill: PackedVector2Array = _hill_poly(r.position.x, r.end.x, horizon_y + 1.0, u * 3.8, 2.2, 18)
	ci.draw_colored_polygon(near_hill, hill_near)

	# Mossy garden strip and stepping stones beyond the veranda.
	var moss: Color = leaf.darkened(0.28 if night else 0.14)
	ci.draw_rect(Rect2(Vector2(r.position.x, horizon_y), Vector2(r.size.x, garden_h + 1.0)), moss, true)
	var stone_col: Color = bg_col.lightened(0.10) if not night else _pcolor("grid", true).lightened(0.20)
	var stone_xs: Array[float] = [0.46, 0.62, 0.78]
	for i: int in range(stone_xs.size()):
		var sc: Vector2 = Vector2(r.position.x + r.size.x * stone_xs[i], horizon_y + garden_h * (0.45 + float(i % 2) * 0.25))
		ci.draw_colored_polygon(_ellipse(sc, Vector2(u * 2.1, u * 0.65), 12), Color(stone_col.r, stone_col.g, stone_col.b, 0.65))

	# Wooden engawa veranda deck edge along the bottom of the shoji opening.
	var deck: Color = _blanket(4, night).lerp(_blanket(0, night), 0.35).darkened(0.28 if night else 0.16)
	ci.draw_rect(Rect2(Vector2(r.position.x, veranda_y), Vector2(r.size.x, veranda_h)), deck, true)
	ci.draw_line(Vector2(r.position.x, veranda_y), Vector2(r.end.x, veranda_y),
		Color(ink.r, ink.g, ink.b, 0.35), maxf(1.0, u * 0.32), true)

	# Stage 30 garden additions: stone lantern (toro) + blossoming sakura branch + drifting petals.
	if garden_decor:
		var toro_scale: float = minf(u * 1.0, r.size.y / 25.0)
		_draw_stone_lantern(ci, Vector2(r.position.x + r.size.x * 0.26, veranda_y - u * 0.3), toro_scale,
			night, bg_col, lamp_col, ink)
		_draw_sakura_branch(ci, r, u, night, bg_col, ink)


static func _draw_distant_pagoda(ci: CanvasItem, base_c: Vector2, s: float, col: Color,
		night: bool, lamp_col: Color) -> void:
	# Simple three-tier Kyoto temple roof silhouette on the misty hill.
	var tiers: Array[Vector3] = [
		Vector3(0.0, 5.2, 1.9),
		Vector3(-2.6, 4.1, 1.7),
		Vector3(-5.0, 3.0, 1.5),
	]
	for t: Vector3 in tiers:
		var y0: float = base_c.y + t.x * s
		var hw: float = t.y * s
		var bh: float = t.z * s
		ci.draw_rect(Rect2(Vector2(base_c.x - hw * 0.56, y0 - bh), Vector2(hw * 1.12, bh)), col, true)
		var roof: PackedVector2Array = PackedVector2Array([
			Vector2(base_c.x - hw, y0 - bh + s * 0.2),
			Vector2(base_c.x - hw * 0.52, y0 - bh - s * 1.0),
			Vector2(base_c.x + hw * 0.52, y0 - bh - s * 1.0),
			Vector2(base_c.x + hw, y0 - bh + s * 0.2),
		])
		ci.draw_colored_polygon(roof, col)
	ci.draw_line(base_c + Vector2(0.0, -s * 7.3), base_c + Vector2(0.0, -s * 9.8), col, maxf(1.0, s * 0.42), true)
	if night:
		ci.draw_circle(base_c + Vector2(0.0, -s * 1.0), maxf(0.9, s * 0.45), Color(lamp_col.r, lamp_col.g, lamp_col.b, 0.78))


static func _draw_shoji_panel(ci: CanvasItem, r: Rect2, u: float, night: bool, bg_col: Color,
		grid_col: Color, lamp_col: Color, wood: Color, ink: Color, handle_on_right: bool) -> void:
	var paper: Color = grid_col.lightened(0.18).lerp(lamp_col, 0.14) if night else bg_col.lightened(0.32)
	var kick_h: float = minf(r.size.y * 0.20, u * 6.5)
	var border_w: float = maxf(1.4, u * 0.72)

	# Translucent washi paper fill + soft backlit glow hint.
	ci.draw_rect(r, paper, true)
	if not night:
		ci.draw_rect(Rect2(r.position, Vector2(r.size.x, r.size.y * 0.45)), Color(1.0, 1.0, 1.0, 0.18), true)

	# Delicate wooden kumiko lattice bars inside the upper paper section.
	var paper_h: float = maxf(2.0, r.size.y - kick_h)
	var grid_line_w: float = maxf(1.0, u * 0.34)
	var lattice_col: Color = Color(wood.r, wood.g, wood.b, 0.78)
	var cols: int = 3
	for ci_idx: int in range(1, cols):
		var lx: float = r.position.x + r.size.x * (float(ci_idx) / float(cols))
		ci.draw_line(Vector2(lx, r.position.y), Vector2(lx, r.position.y + paper_h), lattice_col, grid_line_w, true)
	var rows: int = 4
	for ri: int in range(1, rows):
		var ly: float = r.position.y + paper_h * (float(ri) / float(rows))
		ci.draw_line(Vector2(r.position.x, ly), Vector2(r.end.x, ly), lattice_col, grid_line_w, true)

	# Lower wooden kickboard (koshi-ita).
	var kick_r: Rect2 = Rect2(Vector2(r.position.x, r.position.y + paper_h), Vector2(r.size.x, kick_h))
	ci.draw_rect(kick_r, wood.lightened(0.08 if not night else 0.04), true)
	ci.draw_line(Vector2(r.position.x, kick_r.position.y), Vector2(r.end.x, kick_r.position.y),
		wood.darkened(0.14), maxf(1.2, u * 0.42), true)

	# Outer cedar sash frame + recessed pull handle (hikite).
	ci.draw_rect(r, wood, false, border_w)
	ci.draw_rect(r, Color(ink.r, ink.g, ink.b, 0.32), false, maxf(1.0, u * 0.25))
	var hx: float = r.end.x - u * 1.4 if handle_on_right else r.position.x + u * 1.4
	var hy: float = r.position.y + paper_h * 0.62
	ci.draw_circle(Vector2(hx, hy), maxf(1.1, u * 0.55), wood.darkened(0.24))


static func _draw_tatami_floor(ci: CanvasItem, w: float, h: float, floor_y: float, u: float,
		night: bool, ink: Color) -> void:
	var fcols: PackedColorArray = RoomThemeScript.floor_colors(ROOM_INDEX, night)
	var f_base: Color = fcols[0].lightened(0.04) if night else fcols[0]
	var f_alt: Color = fcols[1]
	var floor_w: float = maxf(w - 4.0, 2.0)
	var floor_h: float = maxf(h - floor_y - 2.0, 2.0)
	var bot_r: int = int(minf(22.0, minf(floor_w * 0.5, floor_h)))

	# Rounded tatami base.
	ci.draw_style_box(_rounded_box(f_base, 0, 0, bot_r, bot_r), Rect2(Vector2(2.0, floor_y), Vector2(floor_w, floor_h)))

	# Two rows of staggered tatami mats (top row: 3 mats, bottom row: 2 offset mats).
	var mid_y: float = floor_y + floor_h * 0.48
	var top_h: float = maxf(2.0, mid_y - floor_y)
	var bot_h: float = maxf(2.0, floor_y + floor_h - mid_y)
	var top_splits: Array[float] = [0.0, 0.32, 0.68, 1.0]
	var mid_x0: float = 2.0 + floor_w * top_splits[1]
	var mid_x1: float = 2.0 + floor_w * top_splits[2]
	ci.draw_rect(Rect2(Vector2(mid_x0, floor_y), Vector2(mid_x1 - mid_x0, top_h)), f_alt, true)
	var bot_split_x: float = 2.0 + floor_w * 0.50
	ci.draw_style_box(_rounded_box(f_alt, 0, 0, 0, bot_r), Rect2(Vector2(2.0, mid_y), Vector2(bot_split_x - 2.0, bot_h)))

	# Traditional woven dark olive-charcoal tatami borders (heri).
	var heri_col: Color = f_base.darkened(0.28) if night \
		else f_base.lerp(_pcolor("positive", false).darkened(0.42), 0.46)
	var heri_w: float = maxf(2.0, u * 0.85)
	ci.draw_line(Vector2(3.0, mid_y), Vector2(w - 3.0, mid_y), heri_col, heri_w, true)
	ci.draw_line(Vector2(mid_x0, floor_y), Vector2(mid_x0, mid_y), heri_col, heri_w * 0.9, true)
	ci.draw_line(Vector2(mid_x1, floor_y), Vector2(mid_x1, mid_y), heri_col, heri_w * 0.9, true)
	ci.draw_line(Vector2(bot_split_x, mid_y), Vector2(bot_split_x, h - 3.0), heri_col, heri_w * 0.9, true)

	# Subtle woven diamond dots along the center horizontal heri tape.
	var dot_col: Color = Color(f_base.lightened(0.18).r, f_base.lightened(0.18).g, f_base.lightened(0.18).b, 0.55)
	var step_x: float = maxf(10.0, u * 4.4)
	var dx: float = 2.0 + step_x * 0.6
	while dx < w - 6.0:
		ci.draw_circle(Vector2(dx, mid_y), maxf(0.8, heri_w * 0.22), dot_col)
		dx += step_x

	ci.draw_line(Vector2(2.0, floor_y), Vector2(w - 2.0, floor_y), Color(ink.r, ink.g, ink.b, 0.22), 2.0, true)


# --- Stage 10 / 20 / 30 / 40 / 50 pieces -----------------------------------------------------------

static func _draw_kyoto_rug(ci: CanvasItem, center: Vector2, half: Vector2, u: float, night: bool,
		bg_col: Color, ink: Color) -> void:
	var main_col: Color = _blanket(5, night).darkened(0.16 if night else 0.10)
	var trim_col: Color = _blanket(4, night).lerp(bg_col, 0.28) if not night else _blanket(4, night).darkened(0.12)
	var accent_col: Color = _blanket(2, night).darkened(0.10)
	var r: Rect2 = Rect2(center - half, half * 2.0)

	# Soft silk fringes on both ends.
	var fringe_col: Color = Color(ink.r, ink.g, ink.b, 0.38)
	var fringe_len: float = u * 1.25
	for i: int in range(5):
		var fy: float = r.position.y + r.size.y * (0.14 + float(i) * 0.18)
		ci.draw_line(Vector2(r.position.x - fringe_len, fy), Vector2(r.position.x + 1.0, fy), fringe_col, maxf(1.0, u * 0.30), true)
		ci.draw_line(Vector2(r.end.x - 1.0, fy), Vector2(r.end.x + fringe_len, fy), fringe_col, maxf(1.0, u * 0.30), true)

	ci.draw_style_box(_rounded_box(main_col, maxi(3, int(u * 1.1)), maxi(3, int(u * 1.1)),
		maxi(3, int(u * 1.1)), maxi(3, int(u * 1.1)), main_col.darkened(0.22), maxi(1, int(u * 0.35))), r)

	var inner: Rect2 = r.grow(-maxf(2.0, u * 1.15))
	if inner.size.x > 6.0 and inner.size.y > 4.0:
		ci.draw_rect(inner, trim_col, false, maxf(1.2, u * 0.42))
		# Soft end brocade bands.
		var band_w: float = maxf(2.0, u * 1.5)
		ci.draw_rect(Rect2(Vector2(inner.position.x + u * 1.4, inner.position.y + u * 0.4),
			Vector2(band_w, maxf(1.0, inner.size.y - u * 0.8))), Color(accent_col.r, accent_col.g, accent_col.b, 0.55), true)
		ci.draw_rect(Rect2(Vector2(inner.end.x - u * 1.4 - band_w, inner.position.y + u * 0.4),
			Vector2(band_w, maxf(1.0, inner.size.y - u * 0.8))), Color(accent_col.r, accent_col.g, accent_col.b, 0.55), true)

	# Delicate center blossom diamond motif.
	var dm: PackedVector2Array = PackedVector2Array([
		center + Vector2(0.0, -half.y * 0.48),
		center + Vector2(u * 3.0, 0.0),
		center + Vector2(0.0, half.y * 0.48),
		center + Vector2(-u * 3.0, 0.0),
	])
	ci.draw_colored_polygon(dm, Color(trim_col.r, trim_col.g, trim_col.b, 0.36))
	ci.draw_polyline(_closed(dm), Color(trim_col.r, trim_col.g, trim_col.b, 0.72), maxf(1.0, u * 0.32), true)


static func _draw_hanging_scroll(ci: CanvasItem, top_c: Vector2, u: float, night: bool, bg_col: Color,
		grid_col: Color, lamp_col: Color, ink: Color) -> void:
	var sw: float = u * 5.8
	var sh: float = u * 11.4
	var x0: float = top_c.x - sw * 0.5
	var y0: float = top_c.y + u * 1.6
	var line_w: float = maxf(1.0, u * 0.30)

	# Hanging silk cord from pin.
	var cord_col: Color = Color(ink.r, ink.g, ink.b, 0.52)
	ci.draw_circle(top_c, maxf(1.0, u * 0.42), cord_col)
	ci.draw_line(top_c, Vector2(x0 + u * 0.8, y0), cord_col, line_w, true)
	ci.draw_line(top_c, Vector2(x0 + sw - u * 0.8, y0), cord_col, line_w, true)

	# Celadon silk mount and cream paper panel.
	var mount_col: Color = _blanket(1, night).darkened(0.20 if night else 0.12)
	var paper_col: Color = grid_col.lightened(0.22) if night else bg_col.lightened(0.35)
	var scroll_r: Rect2 = Rect2(Vector2(x0, y0), Vector2(sw, sh))
	ci.draw_rect(scroll_r, mount_col, true)
	ci.draw_rect(scroll_r, Color(ink.r, ink.g, ink.b, 0.45), false, line_w)

	var art_r: Rect2 = Rect2(Vector2(x0 + u * 0.85, y0 + u * 1.8), Vector2(maxf(2.0, sw - u * 1.7), maxf(2.0, sh - u * 3.8)))
	ci.draw_rect(art_r, paper_col, true)

	# Minimalist sumi-e ink mountain and soft red/golden sun-moon brush circle (no text).
	var orb_col: Color = lamp_col if night else _blanket(5, false).lerp(_pcolor("warning", false), 0.35)
	ci.draw_circle(Vector2(art_r.position.x + art_r.size.x * 0.64, art_r.position.y + art_r.size.y * 0.30),
		u * 1.05, Color(orb_col.r, orb_col.g, orb_col.b, 0.78))
	var mtn: PackedVector2Array = PackedVector2Array([
		Vector2(art_r.position.x, art_r.end.y),
		Vector2(art_r.position.x + art_r.size.x * 0.38, art_r.position.y + art_r.size.y * 0.56),
		Vector2(art_r.position.x + art_r.size.x * 0.66, art_r.position.y + art_r.size.y * 0.72),
		Vector2(art_r.position.x + art_r.size.x * 0.84, art_r.position.y + art_r.size.y * 0.62),
		Vector2(art_r.end.x, art_r.end.y),
	])
	ci.draw_colored_polygon(mtn, Color(ink.r, ink.g, ink.b, 0.36))

	# Wooden top & bottom scroll rollers.
	var wood: Color = _blanket(0, night).lerp(_blanket(4, night), 0.4).darkened(0.36 if night else 0.28)
	ci.draw_rect(Rect2(Vector2(x0 - u * 0.65, y0 - u * 0.45), Vector2(sw + u * 1.3, u * 0.85)), wood, true)
	ci.draw_rect(Rect2(Vector2(x0 - u * 0.85, y0 + sh - u * 0.35), Vector2(sw + u * 1.7, u * 1.0)), wood, true)


static func _draw_chabudai_and_tea(ci: CanvasItem, cx: float, top_y: float, leg_bot: float, u: float,
		night: bool, bg_col: Color, lamp_col: Color, ink: Color) -> void:
	var line_w: float = maxf(1.3, u * 0.38)
	var border_col: Color = Color(ink.r, ink.g, ink.b, 0.65)
	var tw: float = u * 16.0
	var x0: float = cx - tw * 0.5

	# Two flat zabuton floor cushions tucked neatly behind-left and behind-right of the low table.
	var zab_cols: Array[Color] = [
		_blanket(3, night).darkened(0.10 if night else 0.04),
		_blanket(2, night).darkened(0.10 if night else 0.04),
	]
	var zab_xs: Array[float] = [cx - u * 6.8, cx + u * 6.8]
	for zi: int in range(2):
		var zc: Vector2 = Vector2(zab_xs[zi], leg_bot - u * 1.0)
		var zr: Rect2 = Rect2(zc + Vector2(-u * 3.8, -u * 1.2), Vector2(u * 7.6, u * 2.2))
		ci.draw_style_box(_rounded_box(zab_cols[zi], maxi(2, int(u * 1.0)), maxi(2, int(u * 1.0)),
			maxi(2, int(u * 0.9)), maxi(2, int(u * 0.9)), border_col, maxi(1, int(line_w * 0.8))), zr)

	# Low wooden chabudai table (warm dark cedar lacquer).
	var wood: Color = _blanket(0, night).lerp(_blanket(4, night), 0.35).darkened(0.36 if night else 0.26)
	var wood_dark: Color = wood.darkened(0.12)
	var leg_w: float = maxf(2.0, u * 1.25)
	var leg_xs: Array[float] = [x0 + u * 1.8, x0 + tw - u * 1.8 - leg_w]
	for lx: float in leg_xs:
		var lr: Rect2 = Rect2(Vector2(lx, top_y + u * 1.5), Vector2(leg_w, maxf(2.0, leg_bot - (top_y + u * 1.5))))
		ci.draw_rect(lr, wood_dark, true)
		ci.draw_rect(lr, border_col, false, line_w * 0.8)
	# Under-table apron bar.
	var apron_r: Rect2 = Rect2(Vector2(x0 + u * 1.8, top_y + u * 1.5), Vector2(tw - u * 3.6, u * 1.15))
	ci.draw_rect(apron_r, wood_dark, true)
	ci.draw_rect(apron_r, border_col, false, line_w * 0.7)
	# Tabletop slab.
	ci.draw_style_box(_rounded_box(wood, maxi(2, int(u * 0.8)), maxi(2, int(u * 0.8)),
		maxi(2, int(u * 0.6)), maxi(2, int(u * 0.6)), border_col, maxi(1, int(line_w))),
		Rect2(Vector2(x0, top_y), Vector2(tw, u * 1.8)))

	# Bamboo tea tray on top of the chabudai.
	var tray_col: Color = _blanket(4, night).darkened(0.24 if night else 0.16)
	var tray_r: Rect2 = Rect2(Vector2(cx - u * 6.8, top_y - u * 0.75), Vector2(u * 13.6, u * 0.95))
	ci.draw_style_box(_rounded_box(tray_col, 2, 2, 1, 1, border_col, 1), tray_r)

	# Japanese kyusu teapot with classic straight side-handle!
	var tp_base: Vector2 = Vector2(cx - u * 2.5, top_y - u * 0.75)
	var pot_col: Color = _pcolor("positive", night).darkened(0.24 if night else 0.14)
	var handle_col: Color = wood.lightened(0.10)
	# Short spout pointing left.
	var spout: PackedVector2Array = PackedVector2Array([
		tp_base + Vector2(-u * 2.1, -u * 1.4),
		tp_base + Vector2(-u * 3.7, -u * 2.7),
		tp_base + Vector2(-u * 3.3, -u * 3.3),
		tp_base + Vector2(-u * 1.8, -u * 2.3),
	])
	ci.draw_colored_polygon(spout, pot_col.darkened(0.08))
	ci.draw_polyline(_closed(spout), ink, maxf(1.0, line_w * 0.85), true)
	# Straight tubular kyusu side-handle pointing right.
	var handle_pts: PackedVector2Array = PackedVector2Array([
		tp_base + Vector2(u * 2.2, -u * 1.8),
		tp_base + Vector2(u * 4.4, -u * 2.7),
		tp_base + Vector2(u * 4.2, -u * 3.35),
		tp_base + Vector2(u * 2.0, -u * 2.4),
	])
	ci.draw_colored_polygon(handle_pts, handle_col)
	ci.draw_polyline(_closed(handle_pts), ink, maxf(1.0, line_w * 0.8), true)
	# Round flat-bottom kyusu body.
	var body: PackedVector2Array = PackedVector2Array()
	var bsegs: int = 16
	for i: int in range(bsegs + 1):
		var a: float = PI + PI * float(i) / float(bsegs)
		body.append(tp_base + Vector2(cos(a) * u * 2.65, sin(a) * u * 3.1))
	ci.draw_colored_polygon(body, pot_col)
	ci.draw_polyline(_closed(body), ink, line_w, true)
	# Recessed lid rim + knob + subtle glaze shine.
	ci.draw_line(tp_base + Vector2(-u * 1.5, -u * 2.7), tp_base + Vector2(u * 1.5, -u * 2.7),
		ink, maxf(1.0, line_w * 0.85), true)
	ci.draw_circle(tp_base + Vector2(0.0, -u * 3.35), u * 0.52, pot_col.darkened(0.18))
	ci.draw_circle(tp_base + Vector2(-u * 0.9, -u * 1.5), u * 0.45, Color(1.0, 1.0, 1.0, 0.35 if not night else 0.18))

	# Two handleless yunomi matcha teacups on the right side of the tray.
	var cup_col: Color = bg_col.lightened(0.45) if not night else _pcolor("text", true).darkened(0.14)
	var matcha_col: Color = _pcolor("positive", night).lightened(0.08 if not night else 0.0)
	var cup_xs: Array[float] = [cx + u * 2.4, cx + u * 5.2]
	var mist_day: Color = _blanket(3, false).lerp(bg_col, 0.35)
	var steam_col: Color = Color(lamp_col.r, lamp_col.g, lamp_col.b, 0.34) if night \
		else Color(mist_day.r, mist_day.g, mist_day.b, 0.62)
	for ci_idx: int in range(cup_xs.size()):
		var cb: Vector2 = Vector2(cup_xs[ci_idx], top_y - u * 0.75)
		var cup_pts: PackedVector2Array = PackedVector2Array([
			cb + Vector2(-u * 0.85, 0.0),
			cb + Vector2(u * 0.85, 0.0),
			cb + Vector2(u * 1.05, -u * 2.15),
			cb + Vector2(-u * 1.05, -u * 2.15),
		])
		ci.draw_colored_polygon(cup_pts, cup_col)
		# Soft matcha meniscus along the top lip of the yunomi.
		ci.draw_colored_polygon(_ellipse(cb + Vector2(0.0, -u * 2.05), Vector2(u * 0.92, u * 0.28), 12), matcha_col)
		# Decorative ceramic band around cup middle.
		ci.draw_line(cb + Vector2(-u * 0.9, -u * 1.0), cb + Vector2(u * 0.9, -u * 1.0),
			_blanket(3, night).darkened(0.16), maxf(1.0, u * 0.32), true)
		ci.draw_polyline(_closed(cup_pts), Color(ink.r, ink.g, ink.b, 0.60), maxf(1.0, u * 0.30), true)
		# Gentle steam wisp rising above each matcha cup.
		var wisp: PackedVector2Array = PackedVector2Array()
		for wi: int in range(7):
			var t: float = float(wi) / 6.0
			wisp.append(cb + Vector2(sin(t * TAU * 0.75 + float(ci_idx) * 1.3) * u * 0.45, -u * 2.6 - t * u * 2.8))
		ci.draw_polyline(wisp, steam_col, maxf(1.0, u * 0.34), true)


static func _draw_bonsai_on_stand(ci: CanvasItem, base_c: Vector2, u: float, night: bool, ink: Color) -> void:
	var line_w: float = maxf(1.2, u * 0.36)
	var border_col: Color = Color(ink.r, ink.g, ink.b, 0.62)
	var stand_wood: Color = _blanket(0, night).lerp(_blanket(4, night), 0.30).darkened(0.42 if night else 0.34)

	# Low wooden kadan bonsai display stand.
	var sw: float = u * 10.6
	var sh: float = u * 3.6
	var top_y: float = base_c.y - sh
	var leg_w: float = maxf(1.8, u * 1.15)
	var sl_xs: Array[float] = [base_c.x - sw * 0.42, base_c.x + sw * 0.42 - leg_w]
	for lx: float in sl_xs:
		var lr: Rect2 = Rect2(Vector2(lx, top_y + u * 1.0), Vector2(leg_w, sh - u * 1.0))
		ci.draw_rect(lr, stand_wood, true)
		ci.draw_rect(lr, border_col, false, line_w * 0.8)
	ci.draw_style_box(_rounded_box(stand_wood.lightened(0.06), 2, 2, 2, 2, border_col, maxi(1, int(line_w))),
		Rect2(Vector2(base_c.x - sw * 0.5, top_y), Vector2(sw, u * 1.2)))

	# Shallow glazed ceramic bonsai tray pot with little feet and green moss.
	var pot_col: Color = _blanket(3, night).darkened(0.28 if night else 0.18)
	var pot_rim: Color = pot_col.lightened(0.14)
	var pot_base_y: float = top_y
	var pot_top_y: float = pot_base_y - u * 2.8
	var pot_hw: float = u * 4.4
	var foot_xs: Array[float] = [base_c.x - pot_hw * 0.72, base_c.x + pot_hw * 0.72]
	for fx: float in foot_xs:
		ci.draw_rect(Rect2(Vector2(fx - u * 0.7, pot_base_y - u * 0.75), Vector2(u * 1.4, u * 0.75)), pot_col.darkened(0.14), true)
	var pot_r: Rect2 = Rect2(Vector2(base_c.x - pot_hw, pot_top_y), Vector2(pot_hw * 2.0, u * 2.3))
	ci.draw_style_box(_rounded_box(pot_col, 1, 1, maxi(2, int(u * 0.7)), maxi(2, int(u * 0.7)), border_col, maxi(1, int(line_w))), pot_r)
	ci.draw_style_box(_rounded_box(pot_rim, 2, 2, 1, 1, border_col, maxi(1, int(line_w * 0.85))),
		Rect2(Vector2(base_c.x - pot_hw - u * 0.45, pot_top_y - u * 0.45), Vector2(pot_hw * 2.0 + u * 0.9, u * 0.9)))

	var leaf: Color = _pcolor("positive", night)
	var leaf_hi: Color = leaf.lightened(0.18 if not night else 0.10)
	var moss_col: Color = leaf.darkened(0.16)
	ci.draw_colored_polygon(_ellipse(Vector2(base_c.x, pot_top_y - u * 0.45), Vector2(pot_hw * 0.80, u * 0.65), 14), moss_col)

	# S-curved woody bonsai trunk and reaching branches.
	var bark: Color = _blanket(0, night).lerp(_blanket(4, night), 0.35).darkened(0.38 if night else 0.30)
	var trunk_pts: PackedVector2Array = _bezier(
		Vector2(base_c.x + u * 0.4, pot_top_y - u * 0.4),
		Vector2(base_c.x - u * 2.6, pot_top_y - u * 3.4),
		Vector2(base_c.x + u * 2.4, pot_top_y - u * 6.4),
		Vector2(base_c.x - u * 0.3, pot_top_y - u * 9.8),
		12
	)
	var br_l: PackedVector2Array = PackedVector2Array([
		Vector2(base_c.x - u * 0.7, pot_top_y - u * 4.2),
		Vector2(base_c.x - u * 3.8, pot_top_y - u * 5.8),
	])
	var br_r: PackedVector2Array = PackedVector2Array([
		Vector2(base_c.x + u * 0.9, pot_top_y - u * 6.6),
		Vector2(base_c.x + u * 3.6, pot_top_y - u * 8.0),
	])
	var tw: float = maxf(2.0, u * 1.45)
	var bw: float = maxf(1.3, u * 0.85)
	ci.draw_polyline(trunk_pts, border_col, tw + line_w * 1.4, true)
	ci.draw_polyline(br_l, border_col, bw + line_w * 1.3, true)
	ci.draw_polyline(br_r, border_col, bw + line_w * 1.3, true)
	ci.draw_polyline(trunk_pts, bark, tw, true)
	ci.draw_polyline(br_l, bark, bw, true)
	ci.draw_polyline(br_r, bark, bw, true)

	# Three cloud-shaped bonsai foliage pads (outline underlay, fill, sunlit highlight).
	var pads: Array[Vector3] = [
		Vector3(-3.8, -6.2, 1.55),
		Vector3(3.6, -8.3, 1.45),
		Vector3(-0.3, -10.8, 1.65),
	]
	for p: Vector3 in pads:
		var pc: Vector2 = Vector2(base_c.x + p.x * u, pot_top_y + p.y * u)
		var pr: float = p.z * u
		var puffs: Array[Vector2] = [
			pc + Vector2(-pr * 0.95, pr * 0.18),
			pc + Vector2(0.0, -pr * 0.28),
			pc + Vector2(pr * 0.95, pr * 0.18),
		]
		for puff: Vector2 in puffs:
			ci.draw_circle(puff, pr + line_w * 0.72, border_col)
		for puff: Vector2 in puffs:
			ci.draw_circle(puff, pr, leaf)
		for puff: Vector2 in puffs:
			ci.draw_circle(puff + Vector2(-pr * 0.22, -pr * 0.28), pr * 0.42, leaf_hi)


static func _draw_stone_lantern(ci: CanvasItem, base_c: Vector2, s: float, night: bool, bg_col: Color,
		lamp_col: Color, ink: Color) -> void:
	var line_w: float = maxf(1.0, s * 0.34)
	var border_col: Color = Color(ink.r, ink.g, ink.b, 0.62)
	var stone: Color = _pcolor("grid", true).lightened(0.24) if night else bg_col.lerp(_pcolor("grid", false), 0.75).darkened(0.08)
	var stone_dark: Color = stone.darkened(0.14)
	var moss: Color = _pcolor("positive", night).darkened(0.08)

	# Flared base pedestal.
	var base_pts: PackedVector2Array = PackedVector2Array([
		base_c + Vector2(-s * 3.1, 0.0),
		base_c + Vector2(-s * 2.4, -s * 1.4),
		base_c + Vector2(s * 2.4, -s * 1.4),
		base_c + Vector2(s * 3.1, 0.0),
	])
	ci.draw_colored_polygon(base_pts, stone_dark)
	ci.draw_polyline(_closed(base_pts), border_col, line_w, true)

	# Pillar shaft + middle platform shelf.
	var shaft_r: Rect2 = Rect2(base_c + Vector2(-s * 1.05, -s * 4.8), Vector2(s * 2.1, s * 3.5))
	ci.draw_rect(shaft_r, stone, true)
	ci.draw_rect(shaft_r, border_col, false, line_w)
	var shelf_r: Rect2 = Rect2(base_c + Vector2(-s * 2.7, -s * 5.7), Vector2(s * 5.4, s * 1.0))
	ci.draw_style_box(_rounded_box(stone_dark, 1, 1, 1, 1, border_col, maxi(1, int(line_w))), shelf_r)

	# Lantern firebox with glowing paper light window.
	var box_r: Rect2 = Rect2(base_c + Vector2(-s * 2.1, -s * 8.6), Vector2(s * 4.2, s * 3.0))
	ci.draw_rect(box_r, stone, true)
	ci.draw_rect(box_r, border_col, false, line_w)
	var win_c: Vector2 = box_r.get_center()
	if night:
		_draw_glow(ci, win_c, s * 6.4, lamp_col, 0.36)
	var win_col: Color = lamp_col.lightened(0.15) if night else _blanket(4, false).lightened(0.20)
	var win_r: Rect2 = Rect2(win_c + Vector2(-s * 1.0, -s * 0.95), Vector2(s * 2.0, s * 1.9))
	ci.draw_style_box(_rounded_box(win_col, maxi(1, int(s * 0.45)), maxi(1, int(s * 0.45)), 1, 1, border_col, 1), win_r)

	# Upturned hexagonal stone roof + lotus jewel finial (hoju).
	var roof: PackedVector2Array = PackedVector2Array([
		base_c + Vector2(-s * 4.6, -s * 9.3),
		base_c + Vector2(-s * 1.4, -s * 11.2),
		base_c + Vector2(s * 1.4, -s * 11.2),
		base_c + Vector2(s * 4.6, -s * 9.3),
		base_c + Vector2(s * 3.7, -s * 8.4),
		base_c + Vector2(-s * 3.7, -s * 8.4),
	])
	ci.draw_colored_polygon(roof, stone_dark)
	ci.draw_polyline(_closed(roof), border_col, line_w, true)
	var jewel: PackedVector2Array = PackedVector2Array([
		base_c + Vector2(0.0, -s * 13.4),
		base_c + Vector2(s * 0.9, -s * 11.9),
		base_c + Vector2(s * 0.7, -s * 11.2),
		base_c + Vector2(-s * 0.7, -s * 11.2),
		base_c + Vector2(-s * 0.9, -s * 11.9),
	])
	ci.draw_colored_polygon(jewel, stone)
	ci.draw_polyline(_closed(jewel), border_col, maxf(1.0, line_w * 0.85), true)

	# Tiny green moss touches on the base and roof corner.
	ci.draw_colored_polygon(_ellipse(base_c + Vector2(-s * 1.7, -s * 1.25), Vector2(s * 0.9, s * 0.35), 10), moss)
	ci.draw_colored_polygon(_ellipse(base_c + Vector2(s * 2.2, -s * 9.5), Vector2(s * 0.95, s * 0.35), 10), moss)


static func _draw_sakura_branch(ci: CanvasItem, r: Rect2, u: float, night: bool, bg_col: Color,
		ink: Color) -> void:
	var bark: Color = _blanket(0, night).lerp(_pcolor("text", false), 0.52).darkened(0.18 if night else 0.08)
	var bough_w: float = maxf(1.8, u * 0.95)
	var twig_w: float = maxf(1.1, u * 0.50)

	# Main cherry bough arching from the upper-right of the shoji opening.
	var p0: Vector2 = Vector2(r.end.x + 1.0, r.position.y + r.size.y * 0.15)
	var p1: Vector2 = Vector2(r.position.x + r.size.x * 0.80, r.position.y + r.size.y * 0.21)
	var p2: Vector2 = Vector2(r.position.x + r.size.x * 0.64, r.position.y + r.size.y * 0.31)
	var p3: Vector2 = Vector2(r.position.x + r.size.x * 0.48, r.position.y + r.size.y * 0.34)
	var bough: PackedVector2Array = _bezier(p0, p1, p2, p3, 14)
	ci.draw_polyline(bough, bark, bough_w, true)

	# Two delicate side twigs branching off the main bough.
	var twig_up: PackedVector2Array = PackedVector2Array([
		Vector2(r.position.x + r.size.x * 0.75, r.position.y + r.size.y * 0.23),
		Vector2(r.position.x + r.size.x * 0.66, r.position.y + r.size.y * 0.14),
		Vector2(r.position.x + r.size.x * 0.56, r.position.y + r.size.y * 0.12),
	])
	var twig_dn: PackedVector2Array = PackedVector2Array([
		Vector2(r.position.x + r.size.x * 0.84, r.position.y + r.size.y * 0.20),
		Vector2(r.position.x + r.size.x * 0.80, r.position.y + r.size.y * 0.34),
		Vector2(r.position.x + r.size.x * 0.72, r.position.y + r.size.y * 0.44),
	])
	ci.draw_polyline(twig_up, bark, twig_w, true)
	ci.draw_polyline(twig_dn, bark, twig_w, true)

	# Clusters of soft five-petal sakura blossoms along the branch and twigs.
	var blossoms: Array[Vector3] = [
		Vector3(0.92, 0.17, 1.55),
		Vector3(0.84, 0.22, 1.45),
		Vector3(0.75, 0.18, 1.65),
		Vector3(0.66, 0.13, 1.35),
		Vector3(0.57, 0.12, 1.15),
		Vector3(0.65, 0.29, 1.50),
		Vector3(0.55, 0.33, 1.40),
		Vector3(0.47, 0.34, 1.20),
		Vector3(0.80, 0.35, 1.35),
		Vector3(0.72, 0.44, 1.25),
	]
	for b: Vector3 in blossoms:
		var bc: Vector2 = Vector2(r.position.x + r.size.x * b.x, r.position.y + r.size.y * b.y)
		_draw_sakura_blossom(ci, bc, u * b.z, night, bg_col, ink)

	# Drifting pink sakura petals floating gently down in the open garden air.
	var petal_col: Color = _blanket(5, night).lightened(0.16 if not night else 0.04)
	var drifts: Array[Vector3] = [
		Vector3(0.58, 0.48, 0.45),
		Vector3(0.46, 0.56, -0.35),
		Vector3(0.83, 0.54, 0.70),
		Vector3(0.66, 0.68, -0.50),
	]
	for d: Vector3 in drifts:
		var dc: Vector2 = Vector2(r.position.x + r.size.x * d.x, r.position.y + r.size.y * d.y)
		ci.draw_colored_polygon(_rot_ellipse(dc, Vector2(u * 1.0, u * 0.52), d.z, 10), Color(petal_col.r, petal_col.g, petal_col.b, 0.90))


static func _draw_sakura_blossom(ci: CanvasItem, c: Vector2, r: float, night: bool, bg_col: Color,
		ink: Color) -> void:
	var petal: Color = _blanket(5, night).lightened(0.14 if not night else 0.02)
	var petal_hi: Color = petal.lerp(bg_col.lightened(0.4), 0.35) if not night else petal.lightened(0.10)
	var stamen: Color = _blanket(4, night).darkened(0.06)
	var outline: Color = Color(ink.r, ink.g, ink.b, 0.25)
	for i: int in range(5):
		var a: float = -PI * 0.5 + TAU * float(i) / 5.0
		var pc: Vector2 = c + Vector2(cos(a), sin(a)) * (r * 0.62)
		ci.draw_circle(pc, r * 0.48, outline)
	for i: int in range(5):
		var a: float = -PI * 0.5 + TAU * float(i) / 5.0
		var pc: Vector2 = c + Vector2(cos(a), sin(a)) * (r * 0.62)
		ci.draw_circle(pc, r * 0.42, petal if i % 2 == 0 else petal_hi)
	ci.draw_circle(c, r * 0.26, stamen)


static func _draw_fallen_petals(ci: CanvasItem, w: float, floor_y: float, u: float, night: bool) -> void:
	var petal_col: Color = _blanket(5, night).lightened(0.16 if not night else 0.04)
	var spots: Array[Vector3] = [
		Vector3(0.41, 2.2, 0.35),
		Vector3(0.58, 3.0, -0.45),
		Vector3(0.65, 13.6, 0.60),
		Vector3(0.24, 12.8, -0.25),
	]
	for sp: Vector3 in spots:
		var pc: Vector2 = Vector2(w * sp.x, floor_y + u * sp.y)
		ci.draw_colored_polygon(_rot_ellipse(pc, Vector2(u * 0.95, u * 0.48), sp.z, 10),
			Color(petal_col.r, petal_col.g, petal_col.b, 0.85))


static func _draw_sakura_bed_and_toy(ci: CanvasItem, center: Vector2, u: float, night: bool,
		bg_col: Color, text_col: Color, ink: Color, cat_ink: Color) -> void:
	var line_w: float = maxf(1.4, u * 0.42)

	# Traditional Japanese embroidered temari ball toy to the left of Sakura's bed.
	var tc: Vector2 = center + Vector2(-u * 11.4, u * 1.9)
	var ball_r: float = u * 2.2
	ci.draw_circle(tc, ball_r, _blanket(2, night))
	ci.draw_arc(tc, ball_r * 0.62, -0.6, 2.3, 10, _blanket(4, night), maxf(1.2, u * 0.42), true)
	ci.draw_arc(tc, ball_r * 0.62, 2.5, 5.4, 10, _blanket(5, night), maxf(1.2, u * 0.42), true)
	ci.draw_line(tc + Vector2(-ball_r * 0.85, 0.0), tc + Vector2(ball_r * 0.85, 0.0),
		_blanket(1, night), maxf(1.1, u * 0.36), true)
	ci.draw_circle(tc, ball_r * 0.26, _blanket(4, night))
	ci.draw_arc(tc, ball_r, 0.0, TAU, 18, ink, maxf(1.2, u * 0.36), true)

	# Woven straw cat bed with soft mint-jade inner cushion.
	var straw_rim: Color = _blanket(4, night).lerp(_blanket(0, night), 0.28).darkened(0.20 if night else 0.14)
	var cushion_col: Color = _blanket(1, night).darkened(0.08 if night else 0.02)
	var bed_outer: PackedVector2Array = _ellipse(center, Vector2(u * 9.0, u * 4.2), 32)
	ci.draw_colored_polygon(bed_outer, straw_rim)
	ci.draw_polyline(_closed(bed_outer), Color(ink.r, ink.g, ink.b, 0.52), line_w, true)
	var bed_inner: PackedVector2Array = _ellipse(center + Vector2(0.0, -u * 0.35), Vector2(u * 7.2, u * 2.95), 28)
	ci.draw_colored_polygon(bed_inner, cushion_col)
	ci.draw_polyline(_closed(bed_inner), cushion_col.darkened(0.18), maxf(1.0, u * 0.30), true)

	# Signature Cat: Sakura (white-red-black Japanese Bobtail, fluffy pom-pom bobtail, sakura petal!).
	var fur_white: Color = bg_col.lightened(0.6) if not night else text_col.darkened(0.04)
	var fur_red: Color = _pcolor("warning", night).lerp(_blanket(0, night), 0.32)
	var fur_black: Color = _pcolor("text", false).darkened(0.28 if not night else 0.16)
	var c: Vector2 = center + Vector2(u * 0.6, -u * 1.1)

	# Curled white body with distinct vermilion-red and charcoal-black calico patches.
	var body: PackedVector2Array = _ellipse(c, Vector2(u * 6.2, u * 3.5), 30)
	ci.draw_colored_polygon(body, fur_white)
	ci.draw_colored_polygon(_ellipse(c + Vector2(u * 1.6, -u * 1.1), Vector2(u * 2.5, u * 1.75), 18), fur_red)
	ci.draw_colored_polygon(_ellipse(c + Vector2(-u * 1.5, -u * 1.3), Vector2(u * 1.75, u * 1.35), 16), fur_black)
	ci.draw_colored_polygon(_ellipse(c + Vector2(u * 3.9, u * 0.6), Vector2(u * 1.35, u * 1.05), 14), fur_black)
	ci.draw_polyline(_closed(body), cat_ink, line_w, true)

	# Signature Japanese Bobtail: cute fluffy pom-pom tail at the right haunch!
	var bob_c: Vector2 = c + Vector2(u * 5.9, -u * 0.7)
	var bob_puffs: Array[Vector3] = [
		Vector3(0.0, 0.0, 1.75),
		Vector3(-0.9, -0.7, 1.15),
		Vector3(0.95, -0.5, 1.15),
		Vector3(0.55, 0.85, 1.10),
		Vector3(-0.75, 0.8, 1.05),
	]
	for bp: Vector3 in bob_puffs:
		ci.draw_circle(bob_c + Vector2(bp.x, bp.y) * u, bp.z * u + line_w * 0.75, cat_ink)
	for i: int in range(bob_puffs.size()):
		var bp: Vector3 = bob_puffs[i]
		var pcol: Color = fur_red if i == 2 else (fur_black if i == 3 else fur_white)
		ci.draw_circle(bob_c + Vector2(bp.x, bp.y) * u, bp.z * u, pcol)

	# Head + ears (one vermilion-red ear, one charcoal-black ear).
	var head_c: Vector2 = c + Vector2(-u * 4.7, -u * 1.1)
	var ear_l: PackedVector2Array = PackedVector2Array([
		head_c + Vector2(-u * 2.8, -u * 0.9),
		head_c + Vector2(-u * 2.2, -u * 4.0),
		head_c + Vector2(-u * 0.5, -u * 2.3),
	])
	var ear_r: PackedVector2Array = PackedVector2Array([
		head_c + Vector2(u * 0.4, -u * 2.4),
		head_c + Vector2(u * 2.0, -u * 4.0),
		head_c + Vector2(u * 2.6, -u * 1.1),
	])
	var ear_in: Color = _blanket(5, night).lightened(0.10)
	ci.draw_colored_polygon(ear_l, fur_red)
	ci.draw_colored_polygon(ear_r, fur_black)
	var ears: Array[PackedVector2Array] = [ear_l, ear_r]
	for ear: PackedVector2Array in ears:
		var mid: Vector2 = (ear[0] + ear[1] + ear[2]) / 3.0
		ci.draw_colored_polygon(PackedVector2Array([
			ear[0].lerp(mid, 0.48), ear[1].lerp(mid, 0.40), ear[2].lerp(mid, 0.48),
		]), ear_in)
		ci.draw_polyline(_closed(ear), cat_ink, line_w, true)

	var hr: Vector2 = Vector2(u * 3.25, u * 2.75)
	var head: PackedVector2Array = _ellipse(head_c, hr, 26)
	ci.draw_colored_polygon(head, fur_white)
	# Classic Japanese mi-ke calico forehead patches (red left, charcoal right, crisp white blaze).
	var patch_l: PackedVector2Array = PackedVector2Array()
	for i: int in range(7):
		var a: float = lerpf(PI + 0.30, PI + 1.38, float(i) / 6.0)
		patch_l.append(head_c + Vector2(cos(a) * hr.x * 0.97, sin(a) * hr.y * 0.97))
	patch_l.append(head_c + Vector2(-u * 0.45, -u * 0.95))
	patch_l.append(head_c + Vector2(-u * 2.25, -u * 0.85))
	ci.draw_colored_polygon(patch_l, fur_red)

	var patch_r: PackedVector2Array = PackedVector2Array()
	for i: int in range(7):
		var a: float = lerpf(TAU - 0.30, TAU - 1.38, float(i) / 6.0)
		patch_r.append(head_c + Vector2(cos(a) * hr.x * 0.97, sin(a) * hr.y * 0.97))
	patch_r.append(head_c + Vector2(u * 0.45, -u * 0.95))
	patch_r.append(head_c + Vector2(u * 2.25, -u * 0.85))
	ci.draw_colored_polygon(patch_r, fur_black)
	ci.draw_polyline(_closed(head), cat_ink, line_w, true)

	# Peaceful closed sleepy eyes, tiny pink nose, and rosy cheeks.
	ci.draw_arc(head_c + Vector2(-u * 1.2, u * 0.10), u * 0.78, 0.2, PI - 0.2, 8, cat_ink, line_w, true)
	ci.draw_arc(head_c + Vector2(u * 1.2, u * 0.10), u * 0.78, 0.2, PI - 0.2, 8, cat_ink, line_w, true)
	var blush: Color = _blanket(5, night)
	ci.draw_circle(head_c + Vector2(0.0, u * 0.92), u * 0.34, blush.darkened(0.16))
	ci.draw_circle(head_c + Vector2(-u * 1.95, u * 1.15), u * 0.58, Color(blush.r, blush.g, blush.b, 0.65))
	ci.draw_circle(head_c + Vector2(u * 1.95, u * 1.15), u * 0.58, Color(blush.r, blush.g, blush.b, 0.65))

	# Signature pink sakura petal tucked behind her right ear!
	var pet_c: Vector2 = head_c + Vector2(u * 2.65, -u * 2.55)
	var pet_pts: PackedVector2Array = _rot_ellipse(pet_c, Vector2(u * 1.35, u * 0.82), -0.52, 14)
	ci.draw_colored_polygon(pet_pts, blush.lightened(0.12 if not night else 0.04))
	ci.draw_polyline(_closed(pet_pts), Color(cat_ink.r, cat_ink.g, cat_ink.b, 0.65), maxf(1.0, u * 0.30), true)

	_draw_sleep_zs(ci, head_c + Vector2(u * 2.8, -u * 4.8), u, ink, line_w)


static func _draw_futon_bed(ci: CanvasItem, center: Vector2, w: float, u: float, night: bool,
		bg_col: Color, text_col: Color, ink: Color, cat_ink: Color) -> void:
	var line_w: float = maxf(1.4, u * 0.42)
	var hw: float = minf(w * 0.14, u * 11.4)
	var hh: float = u * 3.9
	var mat_col: Color = bg_col.lightened(0.45) if not night else text_col.darkened(0.12)
	var duvet_col: Color = _blanket(5, night).darkened(0.06 if night else 0.0)
	var cuff_col: Color = mat_col.lerp(_blanket(4, night), 0.20)
	var pillow_col: Color = _blanket(4, night).darkened(0.04 if night else 0.0)

	# Soft floor shadow under the futon mattress.
	var mat_r: Rect2 = Rect2(center + Vector2(-hw, -hh), Vector2(hw * 2.0, hh * 2.0))
	ci.draw_style_box(_rounded_box(Color(ink.r, ink.g, ink.b, 0.16), maxi(3, int(u * 1.6)), maxi(3, int(u * 1.6)),
		maxi(3, int(u * 1.6)), maxi(3, int(u * 1.6))), Rect2(mat_r.position + Vector2(0.0, u * 0.7), mat_r.size))

	# Thick quilted cream shikibuton mattress rolled on the tatami.
	ci.draw_style_box(_rounded_box(mat_col, maxi(3, int(u * 1.7)), maxi(3, int(u * 1.7)),
		maxi(3, int(u * 1.7)), maxi(3, int(u * 1.7)), ink, maxi(1, int(line_w))), mat_r)
	# Subtle futon quilting line along the left exposed side.
	ci.draw_line(Vector2(mat_r.position.x + u * 1.2, center.y + u * 1.5),
		Vector2(mat_r.position.x + hw * 0.65, center.y + u * 1.5),
		Color(ink.r, ink.g, ink.b, 0.18), maxf(1.0, u * 0.30), true)

	# Plump rectangular buckwheat pillow (makura) on the left end of the futon.
	var pil_r: Rect2 = Rect2(Vector2(mat_r.position.x + u * 1.3, mat_r.position.y + u * 1.0), Vector2(hw * 0.56, hh * 1.35))
	ci.draw_style_box(_rounded_box(pillow_col, maxi(3, int(u * 1.4)), maxi(3, int(u * 1.4)),
		maxi(3, int(u * 1.4)), maxi(3, int(u * 1.4)), ink, maxi(1, int(line_w * 0.85))), pil_r)
	ci.draw_line(Vector2(pil_r.position.x + u * 1.0, pil_r.position.y + u * 0.4),
		Vector2(pil_r.position.x + u * 1.0, pil_r.end.y - u * 0.4),
		duvet_col.darkened(0.08), maxf(1.1, u * 0.42), true)

	# Little cream-and-peach kitten resting its head on the makura pillow!
	var k_fur: Color = _blanket(0, night).lerp(mat_col, 0.42)
	var k_head: Vector2 = Vector2(pil_r.get_center().x + u * 1.0, pil_r.get_center().y - u * 1.0)
	var ear_l: PackedVector2Array = PackedVector2Array([
		k_head + Vector2(-u * 1.9, -u * 0.6),
		k_head + Vector2(-u * 1.5, -u * 3.0),
		k_head + Vector2(-u * 0.3, -u * 1.6),
	])
	var ear_r: PackedVector2Array = PackedVector2Array([
		k_head + Vector2(u * 0.3, -u * 1.7),
		k_head + Vector2(u * 1.5, -u * 3.0),
		k_head + Vector2(u * 1.9, -u * 0.6),
	])
	var k_ears: Array[PackedVector2Array] = [ear_l, ear_r]
	for ear: PackedVector2Array in k_ears:
		ci.draw_colored_polygon(ear, k_fur)
		ci.draw_polyline(_closed(ear), cat_ink, line_w * 0.85, true)
	var kh_pts: PackedVector2Array = _ellipse(k_head, Vector2(u * 2.35, u * 1.95), 22)
	ci.draw_colored_polygon(kh_pts, k_fur)
	ci.draw_polyline(_closed(kh_pts), cat_ink, line_w * 0.85, true)
	ci.draw_arc(k_head + Vector2(-u * 0.85, u * 0.08), u * 0.55, 0.2, PI - 0.2, 8, cat_ink, line_w * 0.85, true)
	ci.draw_arc(k_head + Vector2(u * 0.85, u * 0.08), u * 0.55, 0.2, PI - 0.2, 8, cat_ink, line_w * 0.85, true)
	var blush: Color = _blanket(5, night)
	ci.draw_circle(k_head + Vector2(-u * 1.4, u * 0.72), u * 0.42, Color(blush.r, blush.g, blush.b, 0.65))
	ci.draw_circle(k_head + Vector2(u * 1.4, u * 0.72), u * 0.42, Color(blush.r, blush.g, blush.b, 0.65))

	# Plump cherry-blossom-rose kakebuton duvet tucked snugly over the kitten!
	var duv_x0: float = mat_r.position.x + hw * 0.68
	var duv_w: float = maxf(4.0, mat_r.end.x - duv_x0 + u * 0.4)
	var duv_r: Rect2 = Rect2(Vector2(duv_x0, mat_r.position.y - u * 0.8), Vector2(duv_w, mat_r.size.y + u * 0.8))
	ci.draw_style_box(_rounded_box(duvet_col, maxi(3, int(u * 1.6)), maxi(3, int(u * 2.0)),
		maxi(3, int(u * 1.8)), maxi(3, int(u * 1.6)), ink, maxi(1, int(line_w))), duv_r)

	# Folded cream turnover cuff on the left edge of the duvet.
	var cuff_w: float = minf(u * 2.4, duv_w * 0.24)
	var cuff_r: Rect2 = Rect2(duv_r.position, Vector2(cuff_w, duv_r.size.y))
	ci.draw_style_box(_rounded_box(cuff_col, maxi(3, int(u * 1.5)), 2, 2, maxi(3, int(u * 1.5)),
		ink, maxi(1, int(line_w * 0.85))), cuff_r)

	# Two delicate sakura flower motifs embroidered on the rose duvet.
	var motif_1: Vector2 = Vector2(duv_r.position.x + duv_w * 0.52, duv_r.position.y + duv_r.size.y * 0.38)
	var motif_2: Vector2 = Vector2(duv_r.position.x + duv_w * 0.76, duv_r.position.y + duv_r.size.y * 0.66)
	_draw_sakura_blossom(ci, motif_1, u * 1.05, night, bg_col, ink)
	_draw_sakura_blossom(ci, motif_2, u * 0.90, night, bg_col, ink)

	_draw_sleep_zs(ci, k_head + Vector2(u * 1.6, -u * 3.6), u * 0.80, ink, line_w * 0.9)


static func _draw_andon_lamp(ci: CanvasItem, x: float, base_y: float, u: float, night: bool,
		bg_col: Color, lamp_col: Color, ink: Color) -> void:
	var line_w: float = maxf(1.3, u * 0.40)
	var wood: Color = _blanket(0, night).lerp(_blanket(4, night), 0.35).darkened(0.40 if night else 0.30)
	var border_col: Color = Color(ink.r, ink.g, ink.b, 0.65)
	var hw: float = u * 3.6
	var h_total: float = u * 16.8
	var top_y: float = base_y - h_total

	# Soft warm glow puddle on the tatami around the andon at night.
	if night:
		ci.draw_colored_polygon(_ellipse(Vector2(x, base_y - u * 0.4), Vector2(u * 9.5, u * 2.4), 24),
			Color(lamp_col.r, lamp_col.g, lamp_col.b, 0.14))

	# Wooden base feet & plinth.
	var foot_r: Rect2 = Rect2(Vector2(x - hw - u * 0.8, base_y - u * 1.6), Vector2((hw + u * 0.8) * 2.0, u * 1.6))
	ci.draw_style_box(_rounded_box(wood, 2, 2, 2, 2, border_col, maxi(1, int(line_w))), foot_r)

	# Glowing translucent washi paper lantern shade inside the cedar frame.
	var shade_r: Rect2 = Rect2(Vector2(x - hw, top_y + u * 1.6), Vector2(hw * 2.0, h_total - u * 3.4))
	var paper: Color = lamp_col.lerp(bg_col.lightened(0.3), 0.15) if night \
		else _blanket(4, false).lerp(bg_col.lightened(0.4), 0.55)
	ci.draw_rect(shade_r, paper, true)
	if night:
		var flame_c: Vector2 = shade_r.get_center() + Vector2(0.0, u * 0.8)
		ci.draw_circle(flame_c, u * 2.1, Color(1.0, 1.0, 1.0, 0.34))
		ci.draw_colored_polygon(_ellipse(flame_c, Vector2(u * 0.75, u * 1.35), 14),
			Color(1.0, 1.0, 1.0, 0.62))

	# Wooden frame rails and horizontal lattice slats across the andon shade.
	var rail_w: float = maxf(1.4, u * 0.68)
	ci.draw_rect(shade_r, wood, false, rail_w)
	var slat_fs: Array[float] = [0.33, 0.67]
	for sf: float in slat_fs:
		var sy: float = shade_r.position.y + shade_r.size.y * sf
		ci.draw_line(Vector2(shade_r.position.x, sy), Vector2(shade_r.end.x, sy),
			wood, maxf(1.1, u * 0.42), true)
	ci.draw_rect(shade_r, border_col, false, maxf(1.0, u * 0.28))

	# Gently overhanging cedar top cap + tiny wooden finial.
	var cap_r: Rect2 = Rect2(Vector2(x - hw - u * 0.9, top_y + u * 0.5), Vector2((hw + u * 0.9) * 2.0, u * 1.3))
	ci.draw_style_box(_rounded_box(wood.lightened(0.06), 2, 2, 1, 1, border_col, maxi(1, int(line_w))), cap_r)
	ci.draw_circle(Vector2(x, top_y + u * 0.15), u * 0.65, wood)


# --- Shared helpers (matching the other Day 16 room vignettes) -------------------------------------

static func _draw_string_lights(ci: CanvasItem, w: float, h: float, u: float, night: bool,
		lamp_col: Color, text_col: Color) -> void:
	var count: int = 9
	var wire: Color = Color(text_col.r, text_col.g, text_col.b, 0.30)
	var pts: PackedVector2Array = PackedVector2Array()
	for i: int in range(count + 1):
		var t: float = float(i) / float(count)
		pts.append(Vector2(w * 0.06 + t * w * 0.88, h * 0.055 + sin(t * PI) * h * 0.055))
	ci.draw_polyline(pts, wire, 1.5, true)
	for i: int in range(1, count):
		var bulb_pos: Vector2 = pts[i] + Vector2(0.0, u * 1.15)
		var bulb: Color = lamp_col if night else _blanket(i, false)
		if night:
			_draw_glow(ci, bulb_pos, u * 3.4, lamp_col, 0.30)
		ci.draw_circle(bulb_pos, u * 1.05, bulb)


static func _draw_sleep_zs(ci: CanvasItem, origin: Vector2, u: float, ink: Color, line_w: float) -> void:
	var z_col: Color = Color(ink.r, ink.g, ink.b, 0.60)
	var zs: Array[Vector2] = [origin, origin + Vector2(u * 3.0, -u * 3.4)]
	var z_sizes: Array[float] = [0.95, 1.3]
	for i: int in range(zs.size()):
		var s: float = u * z_sizes[i]
		var p: Vector2 = zs[i]
		ci.draw_polyline(PackedVector2Array([
			p + Vector2(-s, -s), p + Vector2(s, -s), p + Vector2(-s, s), p + Vector2(s, s),
		]), z_col, line_w, true)


static func _hill_poly(x0: float, x1: float, base_y: float, peak_h: float, phase: float,
		segs: int) -> PackedVector2Array:
	var pts: PackedVector2Array = PackedVector2Array()
	pts.append(Vector2(x0, base_y))
	for i: int in range(segs + 1):
		var t: float = float(i) / float(segs)
		var hy: float = base_y - peak_h * maxf(0.06, 0.45 + 0.35 * sin(t * PI * 2.1 + phase) + 0.20 * sin(t * PI * 4.3 + phase * 0.5))
		pts.append(Vector2(lerpf(x0, x1, t), hy))
	pts.append(Vector2(x1, base_y))
	return pts


static func _bezier(p0: Vector2, p1: Vector2, p2: Vector2, p3: Vector2, steps: int) -> PackedVector2Array:
	var pts: PackedVector2Array = PackedVector2Array()
	for i: int in range(steps + 1):
		var t: float = float(i) / float(steps)
		var inv: float = 1.0 - t
		pts.append(p0 * (inv * inv * inv) + p1 * (3.0 * inv * inv * t) + p2 * (3.0 * inv * t * t) + p3 * (t * t * t))
	return pts


static func _rounded_box(fill: Color, rad_tl: int, rad_tr: int, rad_br: int, rad_bl: int,
		border: Color = Color(0.0, 0.0, 0.0, 0.0), border_w: int = 0) -> StyleBoxFlat:
	var box: StyleBoxFlat = StyleBoxFlat.new()
	box.bg_color = fill
	box.corner_radius_top_left = maxi(0, rad_tl)
	box.corner_radius_top_right = maxi(0, rad_tr)
	box.corner_radius_bottom_right = maxi(0, rad_br)
	box.corner_radius_bottom_left = maxi(0, rad_bl)
	box.corner_detail = 10
	if border_w > 0:
		box.set_border_width_all(border_w)
		box.border_color = border
	return box


static func _ellipse(center: Vector2, radius: Vector2, segments: int) -> PackedVector2Array:
	var pts: PackedVector2Array = PackedVector2Array()
	for i: int in range(segments):
		var a: float = TAU * float(i) / float(segments)
		pts.append(center + Vector2(cos(a) * radius.x, sin(a) * radius.y))
	return pts


static func _rot_ellipse(center: Vector2, radius: Vector2, angle: float,
		segments: int) -> PackedVector2Array:
	var ca: float = cos(angle)
	var sa: float = sin(angle)
	var pts: PackedVector2Array = PackedVector2Array()
	for i: int in range(segments):
		var a: float = TAU * float(i) / float(segments)
		var lx: float = cos(a) * radius.x
		var ly: float = sin(a) * radius.y
		pts.append(center + Vector2(lx * ca - ly * sa, lx * sa + ly * ca))
	return pts


static func _closed(pts: PackedVector2Array) -> PackedVector2Array:
	var out: PackedVector2Array = pts.duplicate()
	if pts.size() > 0:
		out.append(pts[0])
	return out


static func _get_glow_texture() -> GradientTexture2D:
	if _glow_texture == null:
		var grad: Gradient = Gradient.new()
		grad.offsets = PackedFloat32Array([0.0, 1.0])
		grad.colors = PackedColorArray([Color(1.0, 1.0, 1.0, 1.0), Color(1.0, 1.0, 1.0, 0.0)])
		grad.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CUBIC
		var tex: GradientTexture2D = GradientTexture2D.new()
		tex.gradient = grad
		tex.fill = GradientTexture2D.FILL_RADIAL
		tex.fill_from = Vector2(0.5, 0.5)
		tex.fill_to = Vector2(1.0, 0.5)
		tex.width = 128
		tex.height = 128
		_glow_texture = tex
	return _glow_texture


static func _draw_glow(ci: CanvasItem, center: Vector2, r: float, col: Color, alpha: float) -> void:
	if r <= 0.5 or alpha <= 0.0:
		return
	var rect: Rect2 = Rect2(center - Vector2(r, r), Vector2(r * 2.0, r * 2.0))
	ci.draw_texture_rect(_get_glow_texture(), rect, false, Color(col.r, col.g, col.b, alpha))


static func _palette() -> PaletteScript:
	var loop: MainLoop = Engine.get_main_loop()
	if not (loop is SceneTree):
		return null
	var tree: SceneTree = loop as SceneTree
	if tree.root == null:
		return null
	return tree.root.get_node_or_null(^"Palette") as PaletteScript


static func _pcolor(key: String, night: bool) -> Color:
	var pal: PaletteScript = _palette()
	if pal != null and pal.is_night() == night:
		return pal.color(key)
	var primary: Dictionary[String, Color] = PaletteScript.NIGHT if night else PaletteScript.DAY
	if primary.has(key):
		return primary[key]
	var secondary: Dictionary[String, Color] = PaletteScript.DAY if night else PaletteScript.NIGHT
	if secondary.has(key):
		return secondary[key]
	return Color.WHITE


static func _blanket(index: int, night: bool) -> Color:
	var pal: PaletteScript = _palette()
	if pal != null and pal.is_night() == night:
		return pal.blanket_color(index)
	var blankets: Array[Color] = PaletteScript.BLANKETS
	var count: int = blankets.size()
	if count == 0:
		return Color.WHITE
	var base: Color = blankets[posmod(index, count)]
	if not night:
		return base
	var lamp: Color = PaletteScript.NIGHT["lamp"]
	var warmed: Color = base.lerp(lamp, PaletteScript.NIGHT_BLANKET_WARM_BLEND)
	var target_s: float = clampf(base.s * PaletteScript.NIGHT_BLANKET_SATURATION_SCALE, 0.0, 1.0)
	var target_v: float = clampf(base.v * PaletteScript.NIGHT_BLANKET_VALUE_SCALE, 0.0, 1.0)
	return Color.from_hsv(warmed.h, target_s, target_v, base.a)
