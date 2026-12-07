class_name RoomArtWinterCabin
extends RefCounted

## Day 16 (design 8.2 / EK A room 6): Winter Cabin main menu vignette.
## Horizontal log walls, cozy cabin floor, snowy winter window with pines and flakes,
## stone fireplace with crackling fire, cabin floor lantern (stage 1), knitted Nordic rug
## (10), stacked firewood logs, cabin armchair and timber side table (20), potted mini spruce,
## pine wreath, mantel candles/stockings and steaming cocoa mug (30), knitted cat bed, yarn
## toy and napping Kardan (fluffy grey-white Norwegian Forest Cat with a red scarf, 40),
## plush sheepskin fur-rug bed (post halı yatağı) by the hearth and warm string lights (50).
## Drawn with Palette and RoomTheme colours only, never contains text.

const PaletteScript = preload("res://scripts/autoload/palette.gd")
const ROOM_INDEX: int = 5

static var _glow_texture: GradientTexture2D = null


static func draw(ci: CanvasItem, w: float, h: float, stage: int, night: bool) -> void:
	if ci == null or w < 10.0 or h < 10.0:
		return

	var text_col: Color = _pcolor("text", night)
	var grid_col: Color = _pcolor("grid", night)
	var bg_col: Color = _pcolor("bg", night)
	var lamp_col: Color = _pcolor("lamp", night)
	var ink: Color = Color(text_col.r, text_col.g, text_col.b, 0.55 if night else 0.45)
	var u: float = minf(w, h * 1.6) / 100.0
	var floor_y: float = h * 0.70

	var win_cx: float = w * 0.22
	var win_w: float = minf(w * 0.24, u * 22.5)
	var win_r: Rect2 = Rect2(Vector2(win_cx - win_w * 0.5, h * 0.14), Vector2(win_w, h * 0.34))
	var fp_cx: float = w * 0.62
	var fp_w: float = minf(w * 0.24, u * 23.0)
	var lamp_x: float = w * 0.91
	var shade_y: float = maxf(h * 0.30, floor_y - u * 22.0)
	var table_x: float = w * 0.41
	var table_top_y: float = floor_y - u * 4.4
	var rug_c: Vector2 = Vector2(w * 0.34, floor_y + u * 10.6)
	var rug_half: Vector2 = Vector2(minf(w * 0.21, u * 20.0), u * 4.8)

	_draw_log_walls_and_floor(ci, w, h, floor_y, u, night, grid_col, ink)

	# Warm radial glow from the fireplace hearth and the right-side cabin lantern.
	_draw_glow(ci, Vector2(fp_cx, floor_y - u * 3.0), u * (24.0 if night else 16.0), lamp_col, 0.26 if night else 0.12)
	if night:
		var glow_r: float = minf(u * 25.0, minf(w - lamp_x + u * 16.0, h * 0.55) * 1.55)
		_draw_glow(ci, Vector2(lamp_x, shade_y + u * 2.0), glow_r, lamp_col, 0.30)

	_draw_snowy_window(ci, win_r, u, night, bg_col, lamp_col, ink)
	_draw_fireplace(ci, fp_cx, fp_w, floor_y, u, night, bg_col, grid_col, lamp_col, ink, stage >= 30)

	if stage >= 50:
		_draw_string_lights(ci, w, h, u, night, lamp_col, text_col)
	if stage >= 10:
		_draw_knitted_rug(ci, rug_c, rug_half, u, night, bg_col, ink)
	if stage >= 20:
		_draw_cabin_chair(ci, w * 0.11, floor_y, u, night, ink)
		_draw_side_table(ci, table_x, table_top_y, floor_y + u * 3.2, u, night, ink)
		var wood_x: float = (fp_cx + fp_w * 0.5 + lamp_x) * 0.5
		_draw_woodpile(ci, Vector2(wood_x, floor_y + u * 3.2), u, night, bg_col, ink)
	if stage >= 30:
		_draw_mini_spruce(ci, Vector2(w * 0.25, floor_y + u * 3.4), u, night, lamp_col, ink)
		_draw_cocoa_mug(ci, Vector2(table_x, table_top_y), u, night, bg_col, lamp_col, ink)
	if stage >= 50:
		_draw_fur_rug_bed(ci, Vector2(fp_cx + u * 1.4, floor_y + u * 10.0), u, night, bg_col, ink)
	if stage >= 40:
		_draw_kardan_and_bed(ci, Vector2(rug_c.x, floor_y + u * 9.3), u, night, bg_col, text_col, ink)

	_draw_cabin_lantern(ci, lamp_x, shade_y, floor_y + u * 4.4, u, night, lamp_col, ink)


static func _draw_log_walls_and_floor(ci: CanvasItem, w: float, h: float, floor_y: float, u: float,
		night: bool, grid_col: Color, ink: Color) -> void:
	var inner_w: float = maxf(w - 4.0, 2.0)
	var wall_h: float = maxf(floor_y - 2.0, 2.0)
	var floor_h: float = maxf(h - floor_y - 2.0, 2.0)
	var top_r: int = int(minf(22.0, minf(inner_w * 0.5, wall_h)))
	var bot_r: int = int(minf(22.0, minf(inner_w * 0.5, floor_h)))

	# Warm timber log wall backdrop.
	var log_base: Color = _blanket(0, night).lerp(_blanket(4, night), 0.45).darkened(0.42 if night else 0.14)
	if night:
		log_base = log_base.lerp(grid_col, 0.35)
	var wall_box: StyleBoxFlat = _sbox(log_base, 0.0)
	wall_box.corner_radius_top_left = top_r
	wall_box.corner_radius_top_right = top_r
	wall_box.corner_detail = 10
	ci.draw_style_box(wall_box, Rect2(Vector2(2.0, 2.0), Vector2(inner_w, wall_h)))

	# Horizontal rounded-timber log courses.
	var courses: int = 7
	var log_h: float = wall_h / float(courses)
	var groove_col: Color = Color(ink.r, ink.g, ink.b, 0.34 if night else 0.24)
	var hi_col: Color = Color(1.0, 1.0, 1.0, 0.06 if night else 0.14)
	for i: int in courses:
		var ly: float = 2.0 + float(i) * log_h
		var shade_col: Color = log_base.darkened(0.05) if i % 2 == 1 else log_base.lightened(0.03)
		if i > 0:
			ci.draw_rect(Rect2(Vector2(2.0, ly), Vector2(inner_w, log_h)), shade_col, true)
			ci.draw_line(Vector2(2.0, ly), Vector2(w - 2.0, ly), groove_col, maxf(1.4, u * 0.42), true)
			ci.draw_line(Vector2(4.0, ly + log_h * 0.24), Vector2(w - 4.0, ly + log_h * 0.24), hi_col, maxf(1.0, u * 0.32), true)
		# Subtle corner log-end notch bands on far left and far right (skip top rounded row).
		if i > 0:
			var notch_w: float = u * 2.8
			ci.draw_rect(Rect2(Vector2(2.0, ly + 1.0), Vector2(notch_w, maxf(2.0, log_h - 2.0))),
				Color(groove_col.r, groove_col.g, groove_col.b, 0.24), true)
			ci.draw_rect(Rect2(Vector2(w - 2.0 - notch_w, ly + 1.0), Vector2(notch_w, maxf(2.0, log_h - 2.0))),
				Color(groove_col.r, groove_col.g, groove_col.b, 0.24), true)

	# Heavy timber baseboard.
	var base_h: float = maxf(2.0, u * 1.5)
	ci.draw_rect(Rect2(Vector2(2.0, floor_y - base_h), Vector2(inner_w, base_h)), log_base.darkened(0.18), true)

	# Cabin floor using RoomTheme colours (warm knit/wood base).
	var cols: PackedColorArray = RoomTheme.floor_colors(ROOM_INDEX, night)
	var floor_a: Color = cols[0].lightened(0.05) if night else cols[0]
	var floor_b: Color = cols[1]
	var floor_box: StyleBoxFlat = _sbox(floor_a, 0.0)
	floor_box.corner_radius_bottom_left = bot_r
	floor_box.corner_radius_bottom_right = bot_r
	floor_box.corner_detail = 10
	ci.draw_style_box(floor_box, Rect2(Vector2(2.0, floor_y), Vector2(inner_w, floor_h)))

	var strip_h: float = minf(u * 2.2, floor_h * 0.22)
	ci.draw_rect(Rect2(Vector2(2.0, floor_y + u * 1.0), Vector2(inner_w, strip_h)), Color(floor_b.r, floor_b.g, floor_b.b, 0.60), true)
	ci.draw_line(Vector2(2.0, floor_y), Vector2(w - 2.0, floor_y), Color(ink.r, ink.g, ink.b, 0.26), 2.0, true)


static func _draw_snowy_window(ci: CanvasItem, r: Rect2, u: float, night: bool,
		bg_col: Color, lamp_col: Color, ink: Color) -> void:
	var wood_frame: Color = _blanket(0, night).lerp(_blanket(4, night), 0.35).darkened(0.42 if night else 0.32)
	var sky: Color = bg_col.darkened(0.40) if night else _blanket(3, night).lerp(bg_col, 0.16)
	var snow_col: Color = Color(1.0, 1.0, 1.0, 0.88 if not night else 0.72)

	var box: StyleBoxFlat = _sbox(sky, u * 1.4, maxf(2.0, u * 1.5), wood_frame)
	ci.draw_style_box(box, r)

	var inset: float = minf(maxf(2.0, u * 1.5), minf(r.size.x, r.size.y) * 0.25)
	var inner_r: Rect2 = r.grow(-inset)

	# Celestial body: crescent moon & stars at night, crisp pale winter sun by day.
	var cel: Vector2 = inner_r.position + Vector2(inner_r.size.x * 0.72, inner_r.size.y * 0.26)
	if night:
		ci.draw_circle(cel, u * 2.6, lamp_col)
		ci.draw_circle(cel + Vector2(u * 1.1, -u * 0.7), u * 2.2, sky)
		var stars: Array[Vector2] = [Vector2(0.22, 0.24), Vector2(0.44, 0.18), Vector2(0.32, 0.44)]
		for sp: Vector2 in stars:
			ci.draw_circle(inner_r.position + inner_r.size * sp, maxf(0.9, u * 0.48), Color(lamp_col.r, lamp_col.g, lamp_col.b, 0.82))
	else:
		var sun: Color = _blanket(4, night)
		ci.draw_circle(cel, u * 3.4, Color(sun.r, sun.g, sun.b, 0.35))
		ci.draw_circle(cel, u * 2.3, sun)

	# Distant snowy hill and two evergreen pine trees outside the cabin.
	var hill_y: float = inner_r.end.y - inner_r.size.y * 0.22
	var snow_drift: PackedVector2Array = PackedVector2Array([
		Vector2(inner_r.position.x, inner_r.end.y),
		Vector2(inner_r.position.x, hill_y + u * 0.8),
		Vector2(inner_r.position.x + inner_r.size.x * 0.45, hill_y - u * 0.9),
		Vector2(inner_r.end.x, hill_y + u * 0.4),
		Vector2(inner_r.end.x, inner_r.end.y),
	])
	ci.draw_colored_polygon(snow_drift, snow_col)

	var pine_col: Color = _pcolor("positive", night).darkened(0.38 if night else 0.28)
	var pine_xs: Array[float] = [0.28, 0.74]
	var pine_hs: Array[float] = [0.46, 0.38]
	for i: int in pine_xs.size():
		var px: float = inner_r.position.x + inner_r.size.x * pine_xs[i]
		var ph: float = inner_r.size.y * pine_hs[i]
		var py: float = hill_y + u * 0.4
		var pw: float = u * (3.1 if i == 0 else 2.5)
		var tri: PackedVector2Array = PackedVector2Array([
			Vector2(px, py - ph), Vector2(px + pw, py), Vector2(px - pw, py),
		])
		ci.draw_colored_polygon(tri, pine_col)
		# Tiny snow cap on pine tip.
		var cap: PackedVector2Array = PackedVector2Array([
			Vector2(px, py - ph), Vector2(px + pw * 0.42, py - ph * 0.62), Vector2(px - pw * 0.42, py - ph * 0.62),
		])
		ci.draw_colored_polygon(cap, snow_col)

	# Falling snowflakes outside the window glass.
	var flakes: Array[Vector2] = [
		Vector2(0.18, 0.34), Vector2(0.40, 0.30), Vector2(0.56, 0.22),
		Vector2(0.84, 0.42), Vector2(0.24, 0.62), Vector2(0.52, 0.56),
		Vector2(0.68, 0.68), Vector2(0.86, 0.74),
	]
	for fl: Vector2 in flakes:
		ci.draw_circle(inner_r.position + inner_r.size * fl, maxf(1.0, u * 0.52), snow_col)

	# Cross mullions and snow-dusted wooden sill.
	var mid_x: float = r.position.x + r.size.x * 0.5
	var mid_y: float = r.position.y + r.size.y * 0.54
	var mull_w: float = maxf(1.4, u * 1.05)
	ci.draw_line(Vector2(mid_x, r.position.y + inset * 0.5), Vector2(mid_x, r.end.y), wood_frame, mull_w, true)
	ci.draw_line(Vector2(r.position.x + inset * 0.5, mid_y), Vector2(r.end.x - inset * 0.5, mid_y), wood_frame, mull_w, true)

	# Soft snow pillows tucked on the lower panes.
	ci.draw_colored_polygon(_ellipse(Vector2(r.position.x + r.size.x * 0.28, r.end.y - inset), Vector2(u * 3.4, u * 1.0), 12), snow_col)
	ci.draw_colored_polygon(_ellipse(Vector2(r.position.x + r.size.x * 0.72, r.end.y - inset), Vector2(u * 3.4, u * 1.0), 12), snow_col)

	var sill: StyleBoxFlat = _sbox(wood_frame.lightened(0.08), u * 0.8, 1.0, Color(ink.r, ink.g, ink.b, 0.38))
	ci.draw_style_box(sill, Rect2(Vector2(r.position.x - u * 2.0, r.end.y - u * 0.4), Vector2(r.size.x + u * 4.0, u * 2.1)))


static func _draw_fireplace(ci: CanvasItem, cx: float, fw: float, floor_y: float, u: float,
		night: bool, bg_col: Color, grid_col: Color, lamp_col: Color, ink: Color,
		decorated: bool) -> void:
	var stone: Color = grid_col.lightened(0.14) if night else bg_col.lerp(grid_col, 0.72).darkened(0.10)
	var stone_alt: Color = stone.darkened(0.10)
	var wood: Color = _blanket(0, night).lerp(_blanket(4, night), 0.35).darkened(0.38 if night else 0.28)
	var border: Color = Color(ink.r, ink.g, ink.b, 0.58)
	var lw: float = maxf(1.2, u * 0.38)
	var base_y: float = floor_y + u * 2.2
	var mantel_y: float = floor_y - u * 16.5

	# Upper stone chimney breast rising to the ceiling.
	var chim_w: float = fw * 0.72
	var chim_r: Rect2 = Rect2(Vector2(cx - chim_w * 0.5, 2.0), Vector2(chim_w, maxf(4.0, mantel_y - 2.0)))
	ci.draw_rect(chim_r, stone, true)
	ci.draw_rect(chim_r, border, false, lw)

	# Lower stone hearth body.
	var body_r: Rect2 = Rect2(Vector2(cx - fw * 0.5, mantel_y), Vector2(fw, base_y - mantel_y))
	ci.draw_style_box(_sbox(stone, u * 0.6, lw, border), body_r)

	# Subtle stacked stone blocks on chimney and hearth cheeks.
	var blocks: Array[Rect2] = [
		Rect2(Vector2(chim_r.position.x + u * 1.2, mantel_y - u * 11.0), Vector2(u * 4.4, u * 2.4)),
		Rect2(Vector2(chim_r.end.x - u * 5.8, mantel_y - u * 7.8), Vector2(u * 4.6, u * 2.4)),
		Rect2(Vector2(body_r.position.x + u * 0.9, mantel_y + u * 3.8), Vector2(u * 3.6, u * 2.6)),
		Rect2(Vector2(body_r.end.x - u * 4.5, mantel_y + u * 6.8), Vector2(u * 3.6, u * 2.6)),
	]
	for br: Rect2 in blocks:
		if br.position.y > 4.0:
			ci.draw_style_box(_sbox(stone_alt, u * 0.4, 1.0, Color(ink.r, ink.g, ink.b, 0.25)), br)

	# Stone hearth slab along the floor.
	ci.draw_style_box(_sbox(stone.darkened(0.14), u * 0.5, lw, border),
		Rect2(Vector2(cx - fw * 0.56, base_y - u * 1.2), Vector2(fw * 1.12, u * 2.0)))

	# Arched dark firebox cavity.
	var box_w: float = fw * 0.54
	var box_h: float = u * 11.0
	var box_r: Rect2 = Rect2(Vector2(cx - box_w * 0.5, base_y - u * 1.0 - box_h), Vector2(box_w, box_h))
	var cavity: Color = _pcolor("text", false).darkened(0.45)
	var arch_box: StyleBoxFlat = _sbox(cavity, 0.0, lw, border)
	var arch_r: int = maxi(5, int(box_w * 0.45))
	arch_box.corner_radius_top_left = arch_r
	arch_box.corner_radius_top_right = arch_r
	ci.draw_style_box(arch_box, box_r)

	# Glowing embers, crossed logs, and cozy layered flame inside the firebox.
	var fire_y: float = box_r.end.y - u * 1.0
	ci.draw_colored_polygon(_ellipse(Vector2(cx, fire_y), Vector2(box_w * 0.36, u * 1.1), 16),
		Color(_pcolor("warning", night).r, _pcolor("warning", night).g, _pcolor("warning", night).b, 0.55))
	ci.draw_line(Vector2(cx - u * 3.4, fire_y - u * 0.4), Vector2(cx + u * 3.2, fire_y - u * 1.6), wood.darkened(0.16), maxf(2.0, u * 1.2), true)
	ci.draw_line(Vector2(cx - u * 3.0, fire_y - u * 1.7), Vector2(cx + u * 3.4, fire_y - u * 0.3), wood, maxf(2.0, u * 1.2), true)

	var flame_outer: Color = _pcolor("warning", night).lerp(_blanket(0, night), 0.45)
	var flame_mid: Color = _blanket(0, night).lerp(lamp_col, 0.55)
	var flame_core: Color = lamp_col.lightened(0.25)
	var f1: PackedVector2Array = PackedVector2Array([
		Vector2(cx - u * 3.0, fire_y - u * 0.9),
		Vector2(cx - u * 2.2, fire_y - u * 4.4),
		Vector2(cx - u * 0.9, fire_y - u * 3.3),
		Vector2(cx, fire_y - u * 6.8),
		Vector2(cx + u * 1.1, fire_y - u * 3.6),
		Vector2(cx + u * 2.4, fire_y - u * 4.6),
		Vector2(cx + u * 3.0, fire_y - u * 0.9),
	])
	var f2: PackedVector2Array = PackedVector2Array([
		Vector2(cx - u * 1.9, fire_y - u * 1.0),
		Vector2(cx - u * 0.8, fire_y - u * 3.8),
		Vector2(cx + u * 0.1, fire_y - u * 5.0),
		Vector2(cx + u * 1.0, fire_y - u * 3.4),
		Vector2(cx + u * 1.9, fire_y - u * 1.0),
	])
	ci.draw_colored_polygon(f1, flame_outer)
	ci.draw_colored_polygon(f2, flame_mid)
	ci.draw_colored_polygon(_ellipse(Vector2(cx, fire_y - u * 2.1), Vector2(u * 1.05, u * 1.45), 14), flame_core)

	# Heavy timber mantel beam.
	var mantel_r: Rect2 = Rect2(Vector2(cx - fw * 0.58, mantel_y - u * 1.3), Vector2(fw * 1.16, u * 2.4))
	ci.draw_style_box(_sbox(wood, u * 0.6, lw, border), mantel_r)

	# Stage 30 mantel decorations: pine wreath, candles, evergreen sprig, and two knit stockings.
	if decorated:
		var pine: Color = _pcolor("positive", night).darkened(0.20 if night else 0.12)
		var berry: Color = _pcolor("warning", night).darkened(0.06)

		# Pine wreath above mantel.
		var wc: Vector2 = Vector2(cx, mantel_y - u * 7.2)
		if wc.y - u * 3.6 > 4.0:
			ci.draw_arc(wc, u * 3.3, 0.0, TAU, 24, pine, maxf(2.6, u * 1.7), true)
			ci.draw_arc(wc, u * 3.3, 0.0, TAU, 24, pine.lightened(0.14), maxf(1.2, u * 0.55), true)
			var b_angles: Array[float] = [0.5, 1.8, 3.1, 4.4, 5.6]
			for ba: float in b_angles:
				ci.draw_circle(wc + Vector2(cos(ba), sin(ba)) * u * 3.2, maxf(1.1, u * 0.52), berry)
			# Little red bow at the bottom of the wreath.
			var bow_c: Vector2 = wc + Vector2(0.0, u * 3.2)
			ci.draw_colored_polygon(_ellipse(bow_c + Vector2(-u * 1.1, 0.0), Vector2(u * 1.1, u * 0.65), 10), berry)
			ci.draw_colored_polygon(_ellipse(bow_c + Vector2(u * 1.1, 0.0), Vector2(u * 1.1, u * 0.65), 10), berry)
			ci.draw_circle(bow_c, u * 0.55, berry.darkened(0.12))

		# Two warm pillar candles on the left side of the mantel.
		var candle_col: Color = bg_col.lightened(0.35) if not night else _pcolor("text", night).darkened(0.06)
		var c1_x: float = mantel_r.position.x + u * 2.8
		var c2_x: float = mantel_r.position.x + u * 5.3
		var c_heights: Array[float] = [3.4, 2.5]
		var c_xs: Array[float] = [c1_x, c2_x]
		for i: int in 2:
			var cr: Rect2 = Rect2(Vector2(c_xs[i] - u * 0.85, mantel_r.position.y - u * c_heights[i]), Vector2(u * 1.7, u * c_heights[i]))
			ci.draw_style_box(_sbox(candle_col, u * 0.3, 1.0, border), cr)
			var fl_p: Vector2 = Vector2(c_xs[i], cr.position.y - u * 0.85)
			if night:
				_draw_glow(ci, fl_p, u * 2.4, lamp_col, 0.40)
			ci.draw_colored_polygon(_ellipse(fl_p, Vector2(u * 0.45, u * 0.78), 10), lamp_col)

		# Pine sprig on the right of the mantel.
		var sp_x: float = mantel_r.end.x - u * 4.0
		ci.draw_colored_polygon(_ellipse(Vector2(sp_x, mantel_r.position.y - u * 0.7), Vector2(u * 2.8, u * 0.9), 12), pine)
		ci.draw_circle(Vector2(sp_x - u * 0.8, mantel_r.position.y - u * 0.9), maxf(1.0, u * 0.45), berry)
		ci.draw_circle(Vector2(sp_x + u * 0.9, mantel_r.position.y - u * 0.8), maxf(1.0, u * 0.45), berry)

		# Two cozy knitted stockings hanging from the mantel corners.
		var stock_xs: Array[float] = [mantel_r.position.x + u * 2.4, mantel_r.end.x - u * 2.6]
		var stock_cols: Array[Color] = [berry, _pcolor("positive", night).darkened(0.08)]
		for i: int in 2:
			var sx: float = stock_xs[i]
			var sy: float = mantel_r.end.y - u * 0.2
			var sock: PackedVector2Array = PackedVector2Array([
				Vector2(sx - u * 1.0, sy),
				Vector2(sx + u * 1.0, sy),
				Vector2(sx + u * 1.0, sy + u * 3.8),
				Vector2(sx + u * 2.2, sy + u * 4.5),
				Vector2(sx + u * 1.8, sy + u * 5.6),
				Vector2(sx - u * 1.0, sy + u * 5.2),
			])
			ci.draw_colored_polygon(sock, stock_cols[i])
			ci.draw_polyline(_closed(sock), border, maxf(1.0, u * 0.28), true)
			ci.draw_style_box(_sbox(candle_col, u * 0.35, 1.0, border),
				Rect2(Vector2(sx - u * 1.2, sy - u * 0.2), Vector2(u * 2.4, u * 1.2)))


static func _draw_knitted_rug(ci: CanvasItem, center: Vector2, half: Vector2, u: float,
		night: bool, bg_col: Color, ink: Color) -> void:
	var rug_col: Color = _pcolor("warning", night).lerp(_blanket(5, night), 0.35).darkened(0.24 if night else 0.14)
	var cream: Color = bg_col.lightened(0.22) if not night else _pcolor("text", night).darkened(0.14)
	var r: Rect2 = Rect2(center - half, half * 2.0)

	# Tassel fringes on left and right ends.
	var fringe_col: Color = Color(cream.r, cream.g, cream.b, 0.72)
	var flen: float = u * 1.4
	for i: int in 5:
		var fy: float = r.position.y + r.size.y * (0.16 + float(i) * 0.17)
		ci.draw_line(Vector2(r.position.x - flen, fy), Vector2(r.position.x + 1.0, fy), fringe_col, maxf(1.1, u * 0.34), true)
		ci.draw_line(Vector2(r.end.x - 1.0, fy), Vector2(r.end.x + flen, fy), fringe_col, maxf(1.1, u * 0.34), true)

	ci.draw_style_box(_sbox(rug_col, u * 1.5, maxf(1.1, u * 0.36), rug_col.darkened(0.24)), r)

	# Knit Nordic zigzag / diamond stripes across the rug.
	var band_y: float = center.y
	var zig: PackedVector2Array = PackedVector2Array()
	var steps: int = 12
	for i: int in steps + 1:
		var t: float = float(i) / float(steps)
		var zx: float = lerpf(r.position.x + u * 1.8, r.end.x - u * 1.8, t)
		var zy: float = band_y + (-u * 1.6 if i % 2 == 0 else u * 1.6)
		zig.append(Vector2(zx, zy))
	ci.draw_polyline(zig, Color(cream.r, cream.g, cream.b, 0.65), maxf(1.3, u * 0.42), true)
	ci.draw_line(Vector2(r.position.x + u * 1.4, r.position.y + u * 1.2), Vector2(r.end.x - u * 1.4, r.position.y + u * 1.2),
		Color(cream.r, cream.g, cream.b, 0.48), maxf(1.1, u * 0.34), true)
	ci.draw_line(Vector2(r.position.x + u * 1.4, r.end.y - u * 1.2), Vector2(r.end.x - u * 1.4, r.end.y - u * 1.2),
		Color(cream.r, cream.g, cream.b, 0.48), maxf(1.1, u * 0.34), true)
	ci.draw_style_box(_sbox(Color(0.0, 0.0, 0.0, 0.0), u * 1.5, maxf(1.0, u * 0.32), Color(ink.r, ink.g, ink.b, 0.32)), r)


static func _draw_cabin_chair(ci: CanvasItem, cx: float, floor_y: float, u: float,
		night: bool, ink: Color) -> void:
	var wood: Color = _blanket(0, night).lerp(_blanket(4, night), 0.40).darkened(0.32 if night else 0.22)
	var cushion: Color = _blanket(4, night).darkened(0.10 if night else 0.02)
	var border: Color = Color(ink.r, ink.g, ink.b, 0.62)
	var lw: float = maxf(1.2, u * 0.38)
	var hw: float = u * 6.4
	var seat_y: float = floor_y - u * 1.4
	var back_top: float = floor_y - u * 11.4
	var leg_bot: float = floor_y + u * 3.8
	var post_w: float = maxf(2.0, u * 1.25)

	# Back vertical posts & slats.
	var post_xs: Array[float] = [cx - hw + u * 0.6, cx + hw - u * 0.6 - post_w]
	for px: float in post_xs:
		var pr: Rect2 = Rect2(Vector2(px, back_top), Vector2(post_w, leg_bot - back_top))
		ci.draw_rect(pr, wood, true)
		ci.draw_rect(pr, border, false, lw * 0.8)
	var slat_ys: Array[float] = [back_top + u * 1.2, back_top + u * 4.4]
	for sy: float in slat_ys:
		ci.draw_style_box(_sbox(wood.lightened(0.06), u * 0.45, lw * 0.8, border),
			Rect2(Vector2(cx - hw + u * 0.8, sy), Vector2(hw * 2.0 - u * 1.6, u * 1.8)))

	# Front legs, wooden seat, and cozy quilted butter cushion.
	var front_xs: Array[float] = [cx - hw + u * 1.6, cx + hw - u * 1.6 - post_w]
	for fx: float in front_xs:
		var fr: Rect2 = Rect2(Vector2(fx, seat_y + u * 1.4), Vector2(post_w, leg_bot - seat_y - u * 1.4))
		ci.draw_rect(fr, wood.darkened(0.08), true)
		ci.draw_rect(fr, border, false, lw * 0.8)
	ci.draw_style_box(_sbox(wood.lightened(0.04), u * 0.6, lw, border),
		Rect2(Vector2(cx - hw - u * 0.4, seat_y), Vector2(hw * 2.0 + u * 0.8, u * 1.8)))
	ci.draw_style_box(_sbox(cushion, u * 1.0, lw * 0.85, border),
		Rect2(Vector2(cx - hw + u * 0.8, seat_y - u * 1.6), Vector2(hw * 2.0 - u * 1.6, u * 2.0)))


static func _draw_side_table(ci: CanvasItem, cx: float, top_y: float, bot_y: float, u: float,
		night: bool, ink: Color) -> void:
	var wood: Color = _blanket(0, night).lerp(_blanket(4, night), 0.45).darkened(0.30 if night else 0.20)
	var border: Color = Color(ink.r, ink.g, ink.b, 0.62)
	var lw: float = maxf(1.2, u * 0.38)
	var hw: float = u * 4.6
	var leg_w: float = maxf(1.8, u * 1.05)

	var leg_xs: Array[float] = [cx - hw + u * 0.9, cx + hw - u * 0.9 - leg_w]
	for lx: float in leg_xs:
		var lr: Rect2 = Rect2(Vector2(lx, top_y + u * 1.4), Vector2(leg_w, bot_y - top_y - u * 1.4))
		ci.draw_rect(lr, wood.darkened(0.08), true)
		ci.draw_rect(lr, border, false, lw * 0.8)
	ci.draw_rect(Rect2(Vector2(cx - hw + u * 1.2, bot_y - u * 2.2), Vector2(hw * 2.0 - u * 2.4, u * 0.9)), wood.darkened(0.12), true)
	ci.draw_style_box(_sbox(wood.lightened(0.06), u * 0.6, lw, border),
		Rect2(Vector2(cx - hw, top_y), Vector2(hw * 2.0, u * 1.7)))


static func _draw_woodpile(ci: CanvasItem, base: Vector2, u: float, night: bool,
		bg_col: Color, ink: Color) -> void:
	# Stacked firewood logs in a dark-iron log cradle beside the fireplace (EK A obstacle).
	var bark: Color = _blanket(0, night).lerp(_blanket(4, night), 0.35).darkened(0.42 if night else 0.34)
	var cut: Color = bg_col.lerp(_blanket(4, night), 0.55) if not night else _blanket(4, night).darkened(0.24)
	var iron: Color = Color(ink.r, ink.g, ink.b, 0.78)
	var lw: float = maxf(1.1, u * 0.34)

	# Dark-iron U-cradle behind and around the logs.
	var hw: float = u * 5.2
	ci.draw_line(base + Vector2(-hw, -u * 6.2), base + Vector2(-hw, -u * 0.6), iron, maxf(1.8, u * 0.62), true)
	ci.draw_line(base + Vector2(hw, -u * 6.2), base + Vector2(hw, -u * 0.6), iron, maxf(1.8, u * 0.62), true)
	ci.draw_line(base + Vector2(-hw, -u * 0.6), base + Vector2(hw, -u * 0.6), iron, maxf(1.8, u * 0.62), true)
	ci.draw_line(base + Vector2(-hw + u * 0.8, -u * 0.6), base + Vector2(-hw + u * 0.4, u * 0.5), iron, maxf(1.6, u * 0.55), true)
	ci.draw_line(base + Vector2(hw - u * 0.8, -u * 0.6), base + Vector2(hw - u * 0.4, u * 0.5), iron, maxf(1.6, u * 0.55), true)

	# Pyramid of round stacked cut logs (3 bottom, 2 middle, 1 top).
	var r: float = u * 1.45
	var logs: Array[Vector2] = [
		Vector2(-2.9, -2.0), Vector2(0.0, -2.0), Vector2(2.9, -2.0),
		Vector2(-1.45, -4.4), Vector2(1.45, -4.4),
		Vector2(0.0, -6.8),
	]
	for lp: Vector2 in logs:
		var lc: Vector2 = base + lp * u
		ci.draw_circle(lc, r, bark)
		ci.draw_circle(lc, r * 0.74, cut)
		ci.draw_arc(lc, r * 0.36, 0.0, TAU, 10, bark.lightened(0.18), maxf(0.9, u * 0.24), true)
		ci.draw_arc(lc, r, 0.0, TAU, 14, Color(ink.r, ink.g, ink.b, 0.52), lw, true)


static func _draw_mini_spruce(ci: CanvasItem, base: Vector2, u: float, night: bool,
		lamp_col: Color, ink: Color) -> void:
	var pine: Color = _pcolor("positive", night).darkened(0.24 if night else 0.14)
	var border: Color = Color(ink.r, ink.g, ink.b, 0.50)
	var lw: float = maxf(1.1, u * 0.34)
	var pot_top: float = base.y - u * 4.4

	# Three layered evergreen tiers.
	var tiers: Array[Vector3] = [
		Vector3(0.0, -3.6, 3.8),
		Vector3(-2.6, -6.6, 3.1),
		Vector3(-5.2, -9.2, 2.2),
	]
	for i: int in tiers.size():
		var tv: Vector3 = tiers[i]
		var tri: PackedVector2Array = PackedVector2Array([
			Vector2(base.x, pot_top + tv.y * u),
			Vector2(base.x + tv.z * u, pot_top + tv.x * u),
			Vector2(base.x - tv.z * u, pot_top + tv.x * u),
		])
		ci.draw_colored_polygon(tri, pine.lightened(0.05 * float(i)))
		ci.draw_polyline(_closed(tri), border, lw * 0.8, true)

	# Tiny warm berries / ornament dots on the mini spruce.
	var dots: Array[Vector2] = [Vector2(-1.4, -2.0), Vector2(1.2, -4.6), Vector2(-0.6, -6.8)]
	for dp: Vector2 in dots:
		ci.draw_circle(Vector2(base.x, pot_top) + dp * u, maxf(1.0, u * 0.45),
			lamp_col if night else _pcolor("warning", night))

	# Terracotta pot.
	var pot: PackedVector2Array = PackedVector2Array([
		Vector2(base.x - u * 2.5, pot_top), Vector2(base.x + u * 2.5, pot_top),
		Vector2(base.x + u * 1.9, base.y), Vector2(base.x - u * 1.9, base.y),
	])
	var pot_col: Color = _blanket(0, night).darkened(0.20)
	ci.draw_colored_polygon(pot, pot_col)
	ci.draw_polyline(_closed(pot), border, lw, true)
	ci.draw_line(Vector2(base.x - u * 2.9, pot_top), Vector2(base.x + u * 2.9, pot_top),
		pot_col.darkened(0.14), maxf(1.5, u * 0.58), true)


static func _draw_cocoa_mug(ci: CanvasItem, base: Vector2, u: float, night: bool,
		bg_col: Color, lamp_col: Color, ink: Color) -> void:
	var mug_col: Color = _pcolor("warning", night).darkened(0.06 if not night else 0.10)
	var border: Color = Color(ink.r, ink.g, ink.b, 0.58)
	var lw: float = maxf(1.1, u * 0.34)
	var mr: Rect2 = Rect2(Vector2(base.x - u * 1.7, base.y - u * 2.8), Vector2(u * 3.4, u * 2.8))
	ci.draw_arc(Vector2(mr.end.x, base.y - u * 1.4), u * 0.85, -PI * 0.45, PI * 0.45, 8, border, lw * 1.1, true)
	ci.draw_style_box(_sbox(mug_col, u * 0.55, lw, border), mr)
	var stripe: Color = bg_col.lightened(0.35) if not night else _pcolor("text", night)
	ci.draw_line(Vector2(mr.position.x + u * 0.4, base.y - u * 1.4), Vector2(mr.end.x - u * 0.4, base.y - u * 1.4),
		Color(stripe.r, stripe.g, stripe.b, 0.72), maxf(1.1, u * 0.36), true)
	# Gentle rising steam curl.
	var steam_col: Color = Color(lamp_col.r, lamp_col.g, lamp_col.b, 0.40) if night else Color(1.0, 1.0, 1.0, 0.68)
	var steam: PackedVector2Array = PackedVector2Array([
		Vector2(base.x - u * 0.4, base.y - u * 3.3),
		Vector2(base.x + u * 0.4, base.y - u * 4.8),
		Vector2(base.x - u * 0.2, base.y - u * 6.4),
	])
	ci.draw_polyline(steam, steam_col, maxf(1.1, u * 0.34), true)


static func _draw_kardan_and_bed(ci: CanvasItem, center: Vector2, u: float, night: bool,
		bg_col: Color, text_col: Color, ink: Color) -> void:
	var lw: float = maxf(1.35, u * 0.40)

	# Cozy red yarn ball beside the cat bed.
	var yarn_col: Color = _pcolor("warning", night).darkened(0.06 if not night else 0.10)
	var yc: Vector2 = center + Vector2(-u * 11.4, u * 2.2)
	ci.draw_circle(yc, u * 2.1, yarn_col)
	ci.draw_arc(yc, u * 1.35, -0.5, 2.2, 10, yarn_col.darkened(0.22), maxf(1.1, u * 0.35), true)
	ci.draw_arc(yc, u * 1.85, 2.5, 4.7, 10, yarn_col.darkened(0.22), maxf(1.1, u * 0.35), true)
	ci.draw_polyline(PackedVector2Array([
		yc + Vector2(u * 1.9, u * 0.9), yc + Vector2(u * 4.0, u * 1.8), yc + Vector2(u * 6.0, u * 1.1),
	]), yarn_col.darkened(0.18), maxf(1.1, u * 0.34), true)

	# Round knitted wool cat bed.
	var bed_col: Color = _blanket(3, night).darkened(0.20 if night else 0.10)
	var bed_outer: PackedVector2Array = _ellipse(center, Vector2(u * 9.3, u * 4.3), 30)
	ci.draw_colored_polygon(bed_outer, bed_col)
	ci.draw_polyline(_closed(bed_outer), Color(ink.r, ink.g, ink.b, 0.52), lw, true)
	var bed_inner: PackedVector2Array = _ellipse(center + Vector2(0.0, -u * 0.3), Vector2(u * 7.3, u * 3.0), 26)
	ci.draw_colored_polygon(bed_inner, bed_col.lightened(0.22 if not night else 0.10))

	# Kardan: fluffy grey-white Norwegian Forest Cat with plush white mane & cozy red scarf!
	var grey_src: Color = _blanket(3, night).lerp(text_col if not night else bg_col.lightened(0.45), 0.32)
	var fur_grey: Color = Color.from_hsv(grey_src.h, grey_src.s * 0.18, 0.72 if night else 0.82, 1.0)
	var fur_white: Color = bg_col.lightened(0.55) if not night else text_col.darkened(0.04)
	var fur_dark: Color = fur_grey.darkened(0.18)
	var warn_col: Color = _pcolor("warning", night)
	var scarf_col: Color = Color.from_hsv(warn_col.h, minf(warn_col.s * 1.25, 0.78),
		0.76 if night else 0.84, 1.0)
	var c: Vector2 = center + Vector2(u * 0.9, -u * 1.1)

	# Fluffy Norwegian Forest body (slightly wider & fluffier).
	var body: PackedVector2Array = _ellipse(c, Vector2(u * 6.7, u * 3.8), 28)
	ci.draw_colored_polygon(body, fur_grey)
	ci.draw_colored_polygon(_ellipse(c + Vector2(-u * 1.4, u * 0.6), Vector2(u * 3.8, u * 2.2), 18), fur_white)
	ci.draw_polyline(_closed(body), ink, lw, true)

	# Extra-fluffy grey-white plumed tail wrapped around the front.
	var tail: PackedVector2Array = PackedVector2Array()
	for i: int in 13:
		var a: float = lerpf(-0.35, 2.05, float(i) / 12.0)
		tail.append(c + Vector2(cos(a) * u * 5.8, sin(a) * u * 2.7))
	ci.draw_polyline(tail, fur_dark, u * 1.9, true)
	ci.draw_polyline(tail, fur_white, u * 0.85, true)

	# Plush white ruff / mane around the neck & chest.
	var head_c: Vector2 = c + Vector2(-u * 4.8, -u * 1.2)
	var mane_pts: Array[Vector2] = [
		Vector2(-1.6, 2.0), Vector2(0.0, 2.5), Vector2(1.7, 2.1), Vector2(2.6, 0.9),
	]
	for mp: Vector2 in mane_pts:
		ci.draw_circle(head_c + mp * u, u * 1.35, fur_white)

	# Cozy red scarf wrapped around the neck with two trailing fringe tails!
	var scarf_band: PackedVector2Array = _ellipse(head_c + Vector2(u * 0.3, u * 2.0), Vector2(u * 2.9, u * 1.05), 18)
	ci.draw_colored_polygon(scarf_band, scarf_col)
	ci.draw_polyline(_closed(scarf_band), Color(ink.r, ink.g, ink.b, 0.60), maxf(1.1, u * 0.32), true)
	var tail_a: PackedVector2Array = PackedVector2Array([
		head_c + Vector2(u * 1.2, u * 2.2),
		head_c + Vector2(u * 2.8, u * 2.1),
		head_c + Vector2(u * 3.7, u * 4.5),
		head_c + Vector2(u * 2.0, u * 4.7),
	])
	ci.draw_colored_polygon(tail_a, scarf_col)
	ci.draw_line(head_c + Vector2(u * 1.7, u * 3.6), head_c + Vector2(u * 3.3, u * 3.5),
		fur_white, maxf(1.0, u * 0.32), true)
	ci.draw_polyline(_closed(tail_a), Color(ink.r, ink.g, ink.b, 0.60), maxf(1.0, u * 0.30), true)

	# Tufted Norwegian Forest Cat ears and fluffy grey-white face.
	var ear_l: PackedVector2Array = PackedVector2Array([
		head_c + Vector2(-u * 2.9, -u * 0.9), head_c + Vector2(-u * 2.4, -u * 4.2), head_c + Vector2(-u * 0.5, -u * 2.3),
	])
	var ear_r: PackedVector2Array = PackedVector2Array([
		head_c + Vector2(u * 0.4, -u * 2.4), head_c + Vector2(u * 2.1, -u * 4.2), head_c + Vector2(u * 2.8, -u * 1.0),
	])
	ci.draw_colored_polygon(ear_l, fur_grey)
	ci.draw_colored_polygon(ear_r, fur_grey)
	ci.draw_polyline(_closed(ear_l), ink, lw, true)
	ci.draw_polyline(_closed(ear_r), ink, lw, true)

	var head: PackedVector2Array = _ellipse(head_c, Vector2(u * 3.4, u * 2.9), 26)
	ci.draw_colored_polygon(head, fur_grey)
	# Fluffy white lower cheeks & muzzle.
	ci.draw_colored_polygon(_ellipse(head_c + Vector2(0.0, u * 0.85), Vector2(u * 2.5, u * 1.65), 18), fur_white)
	ci.draw_polyline(_closed(head), ink, lw, true)

	# Closed sleepy eyes & blush.
	ci.draw_arc(head_c + Vector2(-u * 1.25, u * 0.0), u * 0.72, 0.2, PI - 0.2, 8, ink, lw, true)
	ci.draw_arc(head_c + Vector2(u * 1.25, u * 0.0), u * 0.72, 0.2, PI - 0.2, 8, ink, lw, true)
	var blush: Color = _blanket(5, night)
	ci.draw_circle(head_c + Vector2(-u * 2.0, u * 1.05), u * 0.58, Color(blush.r, blush.g, blush.b, 0.62))
	ci.draw_circle(head_c + Vector2(u * 2.0, u * 1.05), u * 0.58, Color(blush.r, blush.g, blush.b, 0.62))

	_draw_sleep_zs(ci, head_c + Vector2(u * 2.7, -u * 4.7), u * 0.92, ink, lw)


static func _draw_fur_rug_bed(ci: CanvasItem, center: Vector2, u: float, night: bool,
		bg_col: Color, ink: Color) -> void:
	# Stage 50 final bed: plush scalloped sheepskin fur rug (post halı yatağı) in front of the fire.
	var pelt: Color = bg_col.lightened(0.50) if not night else _pcolor("text", night).darkened(0.08)
	var pelt_rim: Color = pelt.darkened(0.14 if not night else 0.18)
	var lw: float = maxf(1.3, u * 0.38)

	# Fluffy organic scalloped sheepskin silhouette using overlapping ellipses (rim first, then fill).
	var lobes: Array[Vector4] = [
		Vector4(0.0, 0.0, 8.8, 3.6),
		Vector4(-6.2, -1.8, 3.8, 2.2),
		Vector4(6.2, -1.7, 3.9, 2.1),
		Vector4(-6.6, 1.9, 3.6, 2.1),
		Vector4(6.4, 2.0, 3.8, 2.1),
		Vector4(0.0, -2.5, 4.6, 1.9),
		Vector4(0.2, 2.6, 5.0, 1.9),
	]
	for lv: Vector4 in lobes:
		ci.draw_colored_polygon(_ellipse(center + Vector2(lv.x, lv.y) * u, Vector2(lv.z + 0.45, lv.w + 0.38) * u, 16), pelt_rim)
	for lv: Vector4 in lobes:
		ci.draw_colored_polygon(_ellipse(center + Vector2(lv.x, lv.y) * u, Vector2(lv.z, lv.w) * u, 16), pelt)

	# Subtle wool-pile tufts inside the fur rug.
	var tuft_col: Color = pelt_rim.darkened(0.06)
	var tufts: Array[Vector2] = [Vector2(-5.2, -0.4), Vector2(5.4, 0.6), Vector2(-3.8, 2.0), Vector2(4.6, -1.8)]
	for tp: Vector2 in tufts:
		ci.draw_arc(center + tp * u, u * 0.85, 0.3, PI - 0.3, 6, tuft_col, maxf(1.0, u * 0.28), true)

	# Curled warm ginger-peach kitten sleeping peacefully on the hearthside fur rug.
	var k_fur: Color = _blanket(0, night).lerp(_blanket(4, night), 0.30)
	if night:
		k_fur = k_fur.darkened(0.08)
	var kc: Vector2 = center + Vector2(u * 0.8, -u * 0.4)
	var kbody: PackedVector2Array = _ellipse(kc, Vector2(u * 4.4, u * 2.4), 22)
	ci.draw_colored_polygon(kbody, k_fur)
	ci.draw_polyline(_closed(kbody), ink, lw, true)
	var ktail: PackedVector2Array = PackedVector2Array()
	for i: int in 11:
		var a: float = lerpf(-0.3, 1.9, float(i) / 10.0)
		ktail.append(kc + Vector2(cos(a) * u * 3.8, sin(a) * u * 1.8))
	ci.draw_polyline(ktail, k_fur.darkened(0.16), u * 0.95, true)

	var kh: Vector2 = kc + Vector2(-u * 3.3, -u * 0.7)
	var kel: PackedVector2Array = PackedVector2Array([
		kh + Vector2(-u * 2.0, -u * 0.6), kh + Vector2(-u * 1.6, -u * 3.0), kh + Vector2(-u * 0.3, -u * 1.6),
	])
	var ker: PackedVector2Array = PackedVector2Array([
		kh + Vector2(u * 0.2, -u * 1.6), kh + Vector2(u * 1.5, -u * 3.0), kh + Vector2(u * 1.9, -u * 0.6),
	])
	ci.draw_colored_polygon(kel, k_fur)
	ci.draw_colored_polygon(ker, k_fur)
	ci.draw_polyline(_closed(kel), ink, lw * 0.9, true)
	ci.draw_polyline(_closed(ker), ink, lw * 0.9, true)
	var khead: PackedVector2Array = _ellipse(kh, Vector2(u * 2.4, u * 2.0), 18)
	ci.draw_colored_polygon(khead, k_fur)
	ci.draw_polyline(_closed(khead), ink, lw, true)
	ci.draw_arc(kh + Vector2(-u * 0.85, u * 0.05), u * 0.56, 0.2, PI - 0.2, 7, ink, lw * 0.9, true)
	ci.draw_arc(kh + Vector2(u * 0.85, u * 0.05), u * 0.56, 0.2, PI - 0.2, 7, ink, lw * 0.9, true)
	var blush: Color = _blanket(5, night)
	ci.draw_circle(kh + Vector2(-u * 1.4, u * 0.8), u * 0.45, Color(blush.r, blush.g, blush.b, 0.62))
	ci.draw_circle(kh + Vector2(u * 1.4, u * 0.8), u * 0.45, Color(blush.r, blush.g, blush.b, 0.62))

	_draw_sleep_zs(ci, kh + Vector2(u * 1.9, -u * 3.5), u * 0.78, ink, lw)


static func _draw_cabin_lantern(ci: CanvasItem, x: float, top_y: float, base_y: float, u: float,
		night: bool, lamp_col: Color, ink: Color) -> void:
	var iron: Color = Color(ink.r, ink.g, ink.b, 0.84)
	var lw: float = maxf(1.2, u * 0.38)
	var pole_w: float = maxf(2.0, u * 0.80)

	# Standing iron cabin post and base.
	ci.draw_line(Vector2(x, top_y + u * 5.2), Vector2(x, base_y), iron, pole_w, true)
	ci.draw_style_box(_sbox(iron, u * 1.0), Rect2(Vector2(x - u * 3.2, base_y - u * 1.1), Vector2(u * 6.4, u * 1.8)))

	# Warm hurricane glass lantern housing with cozy glowing flame.
	var glass_r: Rect2 = Rect2(Vector2(x - u * 2.4, top_y + u * 0.6), Vector2(u * 4.8, u * 4.8))
	var glass_lit: Color = lamp_col.lightened(0.32)
	var glass_col: Color = lamp_col if night else Color(glass_lit.r, glass_lit.g, glass_lit.b, 0.86)
	ci.draw_style_box(_sbox(glass_col, u * 0.8, lw, iron), glass_r)
	ci.draw_circle(glass_r.get_center() + Vector2(0.0, u * 0.5), u * (1.2 if night else 0.9),
		lamp_col.lightened(0.24) if night else lamp_col)
	ci.draw_line(Vector2(x, glass_r.position.y + u * 0.3), Vector2(x, glass_r.end.y - u * 0.3), Color(ink.r, ink.g, ink.b, 0.42), maxf(1.0, u * 0.30), true)

	# Lantern base tray, pitched hood, and top ring.
	ci.draw_style_box(_sbox(iron, u * 0.4), Rect2(Vector2(x - u * 3.0, glass_r.end.y - u * 0.2), Vector2(u * 6.0, u * 1.1)))
	var hood: PackedVector2Array = PackedVector2Array([
		Vector2(x - u * 3.4, top_y + u * 0.8), Vector2(x + u * 3.4, top_y + u * 0.8),
		Vector2(x + u * 1.2, top_y - u * 1.6), Vector2(x - u * 1.2, top_y - u * 1.6),
	])
	ci.draw_colored_polygon(hood, iron)
	ci.draw_arc(Vector2(x, top_y - u * 2.2), u * 0.75, 0.0, TAU, 12, iron, maxf(1.2, u * 0.40), true)


static func _draw_string_lights(ci: CanvasItem, w: float, h: float, u: float, night: bool,
		lamp_col: Color, text_col: Color) -> void:
	var count: int = 9
	var wire: Color = Color(text_col.r, text_col.g, text_col.b, 0.34)
	var pts: PackedVector2Array = PackedVector2Array()
	for i: int in count + 1:
		var t: float = float(i) / float(count)
		pts.append(Vector2(w * 0.06 + t * w * 0.88, h * 0.055 + sin(t * PI) * h * 0.055))
	ci.draw_polyline(pts, wire, 1.5, true)
	for i: int in range(1, count):
		var bulb: Color = lamp_col if night else _blanket(i, night)
		var bc: Vector2 = pts[i] + Vector2(0.0, u * 1.05)
		if night:
			_draw_glow(ci, bc, u * 3.3, lamp_col, 0.32)
		ci.draw_circle(bc, u * 1.05, bulb)


static func _draw_sleep_zs(ci: CanvasItem, origin: Vector2, u: float, ink: Color, line_w: float) -> void:
	var z_col: Color = Color(ink.r, ink.g, ink.b, 0.60)
	var zs: Array[Vector2] = [origin, origin + Vector2(u * 2.8, -u * 3.2)]
	var z_sizes: Array[float] = [0.90, 1.25]
	for i: int in zs.size():
		var s: float = u * z_sizes[i]
		var p: Vector2 = zs[i]
		ci.draw_polyline(PackedVector2Array([
			p + Vector2(-s, -s), p + Vector2(s, -s), p + Vector2(-s, s), p + Vector2(s, s),
		]), z_col, line_w, true)


static func _draw_glow(ci: CanvasItem, c: Vector2, r: float, col: Color, alpha: float) -> void:
	if r <= 0.5:
		return
	ci.draw_texture_rect(_glow_tex(), Rect2(c - Vector2(r, r), Vector2(r, r) * 2.0), false,
		Color(col.r, col.g, col.b, alpha))


static func _glow_tex() -> GradientTexture2D:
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


static func _sbox(fill: Color, radius: float, border: float = 0.0,
		border_col: Color = Color(0.0, 0.0, 0.0, 0.0)) -> StyleBoxFlat:
	var b: StyleBoxFlat = StyleBoxFlat.new()
	b.bg_color = fill
	b.set_corner_radius_all(maxi(0, int(radius)))
	b.corner_detail = 8
	if border > 0.0:
		b.set_border_width_all(maxi(1, int(border)))
		b.border_color = border_col
	return b


static func _palette() -> Node:
	var loop: MainLoop = Engine.get_main_loop()
	if loop is SceneTree:
		var tree: SceneTree = loop as SceneTree
		if tree.root != null:
			return tree.root.get_node_or_null(^"Palette")
	return null


static func _pcolor(key: String, night: bool) -> Color:
	var pal: Node = _palette()
	if pal != null and pal.has_method("color") and pal.has_method("is_night"):
		if bool(pal.call("is_night")) == night:
			var col: Variant = pal.call("color", key)
			if col is Color:
				return col as Color
	var active: Dictionary = PaletteScript.NIGHT if night else PaletteScript.DAY
	if active.has(key):
		var c1: Variant = active[key]
		if c1 is Color:
			return c1 as Color
	var fallback: Dictionary = PaletteScript.DAY if night else PaletteScript.NIGHT
	if fallback.has(key):
		var c2: Variant = fallback[key]
		if c2 is Color:
			return c2 as Color
	return Color.WHITE


static func _blanket(index: int, night: bool) -> Color:
	var pal: Node = _palette()
	if pal != null and pal.has_method("blanket_color") and pal.has_method("is_night"):
		if bool(pal.call("is_night")) == night:
			var col: Variant = pal.call("blanket_color", index)
			if col is Color:
				return col as Color
	var blankets: Array[Color] = PaletteScript.BLANKETS
	var count: int = blankets.size()
	if count == 0:
		return Color.WHITE
	var base: Color = blankets[posmod(index, count)]
	if not night:
		return base
	var lamp_v: Variant = PaletteScript.NIGHT["lamp"]
	var lamp: Color = lamp_v as Color if lamp_v is Color else Color.WHITE
	var warmed: Color = base.lerp(lamp, PaletteScript.NIGHT_BLANKET_WARM_BLEND)
	var target_s: float = clampf(base.s * PaletteScript.NIGHT_BLANKET_SATURATION_SCALE, 0.0, 1.0)
	var target_v: float = clampf(base.v * PaletteScript.NIGHT_BLANKET_VALUE_SCALE, 0.0, 1.0)
	return Color.from_hsv(warmed.h, target_s, target_v, base.a)


static func _ellipse(center: Vector2, radius: Vector2, segments: int) -> PackedVector2Array:
	var pts: PackedVector2Array = PackedVector2Array()
	for i: int in segments:
		var a: float = TAU * float(i) / float(segments)
		pts.append(center + Vector2(cos(a) * radius.x, sin(a) * radius.y))
	return pts


static func _closed(pts: PackedVector2Array) -> PackedVector2Array:
	var out: PackedVector2Array = pts.duplicate()
	if pts.size() > 0:
		out.append(pts[0])
	return out
