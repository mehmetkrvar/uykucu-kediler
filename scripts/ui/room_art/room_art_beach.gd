class_name RoomArtBeach
extends RefCounted

## Day 16 (design 8.2 / EK A room 7): Beach House main-menu vignette.
## Cumulative 50-level stages:
##   1  empty coastal room + big window to the sea (gentle waves) + rattan floor lamp
##   10 woven straw mat
##   20 striped surfboard + low driftwood side table
##   30 seashells & starfish (window sill + mat edge) + potted coastal palm
##   40 woven rope cat bed + beach ball toy + Dalga (sand tabby with turquoise eyes)
##   50 final beach lounger bed + warm string lights
## Drawn purely with CanvasItem.draw_* and Palette / RoomTheme colours (no text).

const PaletteScript = preload("res://scripts/autoload/palette.gd")
const RoomThemeScript = preload("res://scripts/core/room_theme.gd")

const ROOM_INDEX: int = 6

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
	var day_ink_base: Color = _pcolor("text", false)
	var cat_ink: Color = Color(day_ink_base.r, day_ink_base.g, day_ink_base.b, 0.72 if night else 0.58)

	var floor_y: float = h * 0.70
	var lamp_x: float = w * 0.90
	var shade_y: float = maxf(h * 0.29, floor_y - u * 26.0)

	_draw_wall_and_floor(ci, w, h, floor_y, u, night, bg_col, grid_col, ink)

	if night:
		var glow_r: float = minf(u * 30.0, minf(w - lamp_x + u * 16.0, h * 0.58) * 1.6)
		_draw_glow(ci, Vector2(lamp_x, shade_y + u * 3.0), glow_r, lamp_col, 0.32)

	var win_w: float = clampf(w * 0.44, u * 36.0, u * 54.0)
	var win_r: Rect2 = Rect2(Vector2(w * 0.08, h * 0.12), Vector2(win_w, h * 0.44))
	_draw_sea_window(ci, win_r, u, night, bg_col, grid_col, lamp_col, ink)

	if stage >= 50:
		_draw_string_lights(ci, w, h, u, night, lamp_col, text_col)

	if stage >= 10:
		var mat_half: Vector2 = Vector2(minf(w * 0.24, u * 26.0), u * 5.6)
		_draw_straw_mat(ci, Vector2(w * 0.40, floor_y + u * 10.6), mat_half, u, night, ink)

	var table_x: float = w * 0.12
	var table_top_y: float = floor_y - u * 3.0
	if stage >= 20:
		_draw_surfboard(ci, Vector2(w * 0.65, floor_y + u * 1.8), u, night, ink)
		_draw_driftwood_table(ci, table_x, table_top_y, floor_y, u, night, ink)

	if stage >= 30:
		_draw_window_shells(ci, win_r, u, night, ink)
		_draw_coastal_plant(ci, Vector2(table_x, table_top_y), u, night, ink)
		_draw_floor_shells(ci, Vector2(w * 0.19, floor_y + u * 13.4), u, night, ink)

	if stage >= 40:
		_draw_dalga_bed_and_ball(ci, Vector2(w * 0.39, floor_y + u * 9.8), u, night, ink, cat_ink)

	if stage >= 50:
		_draw_beach_lounger_bed(ci, Vector2(w * 0.69, floor_y + u * 8.4), u, night, bg_col, text_col, lamp_col, ink, cat_ink)

	_draw_rattan_lamp(ci, lamp_x, shade_y, floor_y + u * 4.8, u, night, lamp_col)


static func _draw_wall_and_floor(ci: CanvasItem, w: float, h: float, floor_y: float, u: float,
		night: bool, bg_col: Color, grid_col: Color, ink: Color) -> void:
	var inner_w: float = maxf(w - 4.0, 2.0)
	var wall_h: float = maxf(floor_y - 2.0, 2.0)
	var floor_h: float = maxf(h - floor_y - 2.0, 2.0)
	var top_r: int = int(minf(22.0, minf(inner_w * 0.5, wall_h)))
	var bot_r: int = int(minf(22.0, minf(inner_w * 0.5, floor_h)))

	# Subtle sunlit whitewashed coastal wall.
	var wall_col: Color = bg_col.lerp(grid_col, 0.35) if night else bg_col.lerp(_blanket(3, false), 0.05)
	var wall_box: StyleBoxFlat = _rounded_box(wall_col, top_r, top_r, 0, 0)
	ci.draw_style_box(wall_box, Rect2(Vector2(2.0, 2.0), Vector2(inner_w, wall_h)))

	# Faint vertical beadboard grooves in the lower wall.
	var groove_col: Color = Color(ink.r, ink.g, ink.b, 0.07 if night else 0.06)
	var panel_top: float = floor_y - minf(wall_h * 0.36, u * 14.0)
	var step_x: float = maxf(10.0, u * 6.5)
	var gx: float = 2.0 + step_x
	while gx < w - 4.0:
		ci.draw_line(Vector2(gx, panel_top), Vector2(gx, floor_y - u * 1.2), groove_col, 1.0, true)
		gx += step_x
	ci.draw_line(Vector2(2.0, panel_top), Vector2(w - 2.0, panel_top), Color(ink.r, ink.g, ink.b, 0.12), 1.4, true)

	# Baseboard trim.
	var trim_h: float = maxf(2.0, u * 1.4)
	var trim_col: Color = grid_col.lightened(0.10) if night else grid_col.darkened(0.05)
	ci.draw_rect(Rect2(Vector2(2.0, floor_y - trim_h), Vector2(inner_w, trim_h)),
		Color(trim_col.r, trim_col.g, trim_col.b, 0.60), true)

	# Warm sandy straw-deck floor using RoomTheme colours.
	var fcols: PackedColorArray = RoomThemeScript.floor_colors(ROOM_INDEX, night)
	var f_base: Color = fcols[0].lightened(0.05) if night else fcols[0]
	var f_alt: Color = fcols[1]
	var floor_box: StyleBoxFlat = _rounded_box(f_base, 0, 0, bot_r, bot_r)
	ci.draw_style_box(floor_box, Rect2(Vector2(2.0, floor_y), Vector2(inner_w, floor_h)))

	# Soft alternating horizontal coastal floorboards.
	var planks: int = 3 if floor_h >= 54.0 else 2
	var plank_h: float = floor_h / float(planks)
	for row: int in range(planks):
		var py: float = floor_y + float(row) * plank_h
		if row % 2 == 1:
			if row == planks - 1:
				var last_box: StyleBoxFlat = _rounded_box(f_alt, 0, 0, bot_r, bot_r)
				ci.draw_style_box(last_box, Rect2(Vector2(2.0, py), Vector2(inner_w, plank_h)))
			else:
				ci.draw_rect(Rect2(Vector2(2.0, py), Vector2(inner_w, plank_h)), f_alt, true)
		if row > 0:
			ci.draw_line(Vector2(4.0, py), Vector2(w - 4.0, py), Color(ink.r, ink.g, ink.b, 0.10), 1.1, true)

	ci.draw_line(Vector2(2.0, floor_y), Vector2(w - 2.0, floor_y), Color(ink.r, ink.g, ink.b, 0.22), 2.0, true)


static func _draw_sea_window(ci: CanvasItem, r: Rect2, u: float, night: bool, bg_col: Color,
		grid_col: Color, lamp_col: Color, ink: Color) -> void:
	var frame_col: Color = grid_col.lightened(0.18) if night else bg_col.lerp(grid_col, 0.65).darkened(0.06)
	var border_w: int = maxi(2, int(u * 1.5))
	var inset: float = float(border_w)
	var rad: int = maxi(4, int(u * 2.0))

	# Sky backdrop inside the window.
	var sky: Color = bg_col.darkened(0.36) if night else _blanket(3, false).lightened(0.38)
	var win_box: StyleBoxFlat = _rounded_box(sky, rad, rad, 4, 4, frame_col, border_w)
	ci.draw_style_box(win_box, r)

	var inner: Rect2 = Rect2(
		Vector2(r.position.x + inset, r.position.y + inset),
		Vector2(maxf(4.0, r.size.x - inset * 2.0), maxf(4.0, r.size.y - inset * 2.0))
	)
	var horizon_y: float = inner.position.y + inner.size.y * 0.56

	# Warm sunset/horizon mist strip right above the sea.
	var haze_col: Color = Color(lamp_col.r, lamp_col.g, lamp_col.b, 0.10) if night \
		else Color(_blanket(4, false).r, _blanket(4, false).g, _blanket(4, false).b, 0.28)
	ci.draw_rect(Rect2(Vector2(inner.position.x, horizon_y - inner.size.y * 0.14),
		Vector2(inner.size.x, inner.size.y * 0.14)), haze_col, true)

	# Celestial body & sky details.
	var cel_c: Vector2 = Vector2(inner.position.x + inner.size.x * 0.72, inner.position.y + inner.size.y * 0.25)
	if night:
		ci.draw_circle(cel_c, u * 3.5, lamp_col)
		ci.draw_circle(cel_c + Vector2(u * 1.5, -u * 1.0), u * 2.9, sky)
		_draw_glow(ci, cel_c, u * 8.5, lamp_col, 0.18)
		var stars: Array[Vector2] = [
			Vector2(0.18, 0.16), Vector2(0.34, 0.28), Vector2(0.49, 0.15),
			Vector2(0.24, 0.42), Vector2(0.56, 0.36), Vector2(0.86, 0.20),
		]
		for i: int in range(stars.size()):
			var sr: float = u * (0.72 if i % 2 == 0 else 0.52)
			ci.draw_circle(inner.position + inner.size * stars[i], sr, Color(lamp_col.r, lamp_col.g, lamp_col.b, 0.88))
	else:
		var sun: Color = _blanket(4, false)
		ci.draw_circle(cel_c, u * 5.2, Color(sun.r, sun.g, sun.b, 0.35))
		ci.draw_circle(cel_c, u * 3.4, sun)
		var cloud: Color = Color(1.0, 1.0, 1.0, 0.84)
		var cc: Vector2 = Vector2(inner.position.x + inner.size.x * 0.28, inner.position.y + inner.size.y * 0.30)
		ci.draw_circle(cc, u * 2.3, cloud)
		ci.draw_circle(cc + Vector2(u * 2.4, u * 0.5), u * 1.8, cloud)
		ci.draw_circle(cc + Vector2(-u * 2.2, u * 0.6), u * 1.6, cloud)
		# Two tiny distant coastal gulls.
		var gull_col: Color = Color(ink.r, ink.g, ink.b, 0.42)
		var gulls: Array[Vector2] = [
			inner.position + Vector2(inner.size.x * 0.48, inner.size.y * 0.22),
			inner.position + Vector2(inner.size.x * 0.56, inner.size.y * 0.31),
		]
		for g: Vector2 in gulls:
			var gw: float = u * 1.6
			ci.draw_polyline(PackedVector2Array([
				g + Vector2(-gw, u * 0.3), g + Vector2(-gw * 0.3, -u * 0.4),
				g, g + Vector2(gw * 0.3, -u * 0.4), g + Vector2(gw, u * 0.3),
			]), gull_col, maxf(1.1, u * 0.32), true)

	# Sea body with gentle waves.
	var sea_deep: Color = bg_col.darkened(0.45).lerp(_blanket(3, true), 0.22) if night \
		else _blanket(3, false).lerp(_blanket(1, false), 0.30).darkened(0.10)
	var sea_mid: Color = sea_deep.lightened(0.10) if night else sea_deep.lightened(0.14)
	var sea_h: float = maxf(2.0, inner.end.y - horizon_y)
	ci.draw_rect(Rect2(Vector2(inner.position.x, horizon_y), Vector2(inner.size.x, sea_h)), sea_deep, true)
	ci.draw_rect(Rect2(Vector2(inner.position.x, horizon_y + sea_h * 0.45),
		Vector2(inner.size.x, sea_h * 0.55)), sea_mid, true)

	# Gentle curved wave bands across the water.
	var wave_col: Color = Color(lamp_col.r, lamp_col.g, lamp_col.b, 0.28) if night \
		else Color(1.0, 1.0, 1.0, 0.56)
	var wave_rows: Array[float] = [0.22, 0.54, 0.80]
	for ri: int in range(wave_rows.size()):
		var wy: float = horizon_y + sea_h * wave_rows[ri]
		var wpts: PackedVector2Array = PackedVector2Array()
		var segs: int = 18
		for si: int in range(segs + 1):
			var t: float = float(si) / float(segs)
			var wx: float = inner.position.x + t * inner.size.x
			var phase: float = t * TAU * 2.5 + float(ri) * 1.4
			wpts.append(Vector2(wx, wy + sin(phase) * u * 0.72))
		ci.draw_polyline(wpts, wave_col, maxf(1.2, u * 0.38), true)

	# Moonlight shimmer path on the sea at night.
	if night:
		var moon_x: float = cel_c.x
		for mi: int in range(4):
			var mf: float = 0.16 + float(mi) * 0.22
			var my: float = horizon_y + sea_h * mf
			var hw: float = u * (2.6 + float(mi) * 1.1)
			var x0: float = clampf(moon_x - hw, inner.position.x + 2.0, inner.end.x - 2.0)
			var x1: float = clampf(moon_x + hw, inner.position.x + 2.0, inner.end.x - 2.0)
			ci.draw_line(Vector2(x0, my), Vector2(x1, my),
				Color(lamp_col.r, lamp_col.g, lamp_col.b, 0.42 - float(mi) * 0.06), maxf(1.3, u * 0.42), true)

	# Window center mullion and upper transom bar.
	var mull_w: float = maxf(1.4, u * 0.95)
	var mid_x: float = r.position.x + r.size.x * 0.5
	ci.draw_line(Vector2(mid_x, r.position.y + inset), Vector2(mid_x, r.end.y - inset), frame_col, mull_w, true)

	# Breezy sheer side curtains billowing softly inward.
	var curtain_col: Color = Color(bg_col.r, bg_col.g, bg_col.b, 0.62) if not night \
		else Color(grid_col.lightened(0.26).r, grid_col.lightened(0.26).g, grid_col.lightened(0.26).b, 0.50)
	var curtain_edge: Color = Color(ink.r, ink.g, ink.b, 0.22)
	var cur_w: float = minf(inner.size.x * 0.20, u * 8.0)
	var left_cur: PackedVector2Array = PackedVector2Array([
		Vector2(inner.position.x, inner.position.y),
		Vector2(inner.position.x + cur_w, inner.position.y),
		Vector2(inner.position.x + cur_w * 0.58, inner.position.y + inner.size.y * 0.48),
		Vector2(inner.position.x + cur_w * 1.15, inner.end.y),
		Vector2(inner.position.x, inner.end.y),
	])
	var right_cur: PackedVector2Array = PackedVector2Array([
		Vector2(inner.end.x, inner.position.y),
		Vector2(inner.end.x - cur_w, inner.position.y),
		Vector2(inner.end.x - cur_w * 0.58, inner.position.y + inner.size.y * 0.48),
		Vector2(inner.end.x - cur_w * 0.92, inner.end.y),
		Vector2(inner.end.x, inner.end.y),
	])
	ci.draw_colored_polygon(left_cur, curtain_col)
	ci.draw_colored_polygon(right_cur, curtain_col)
	ci.draw_polyline(PackedVector2Array([left_cur[1], left_cur[2], left_cur[3]]), curtain_edge, maxf(1.1, u * 0.32), true)
	ci.draw_polyline(PackedVector2Array([right_cur[1], right_cur[2], right_cur[3]]), curtain_edge, maxf(1.1, u * 0.32), true)

	# Re-stroke window frame edge cleanly over the curtains + add wide coastal sill.
	var frame_outline: StyleBoxFlat = _rounded_box(Color(0.0, 0.0, 0.0, 0.0), rad, rad, 4, 4, frame_col, border_w)
	ci.draw_style_box(frame_outline, r)
	var sill: StyleBoxFlat = _rounded_box(frame_col, maxi(2, int(u * 0.9)), maxi(2, int(u * 0.9)),
		maxi(2, int(u * 0.9)), maxi(2, int(u * 0.9)), Color(ink.r, ink.g, ink.b, 0.30), 1)
	ci.draw_style_box(sill, Rect2(Vector2(r.position.x - u * 2.2, r.end.y - u * 0.4),
		Vector2(r.size.x + u * 4.4, u * 2.4)))


static func _draw_straw_mat(ci: CanvasItem, center: Vector2, half: Vector2, u: float,
		night: bool, ink: Color) -> void:
	var fcols: PackedColorArray = RoomThemeScript.floor_colors(ROOM_INDEX, night)
	var straw: Color = fcols[1].lerp(_blanket(4, night), 0.42).darkened(0.06 if not night else 0.04)
	var trim: Color = _blanket(3, night).darkened(0.10 if night else 0.06)
	var line_w: float = maxf(1.2, u * 0.38)

	var outer: PackedVector2Array = _ellipse(center, half, 36)
	ci.draw_colored_polygon(outer, straw)
	ci.draw_polyline(_closed(outer), Color(ink.r, ink.g, ink.b, 0.40), line_w, true)

	# Coastal sky-blue braided trim ring.
	var band: PackedVector2Array = _ellipse(center, half * 0.84, 34)
	ci.draw_polyline(_closed(band), trim, maxf(2.0, u * 0.95), true)

	# Inner woven straw rings.
	var inner1: PackedVector2Array = _ellipse(center, half * 0.68, 30)
	ci.draw_colored_polygon(inner1, straw.lightened(0.10 if not night else 0.08))
	ci.draw_polyline(_closed(inner1), straw.darkened(0.16), maxf(1.1, u * 0.34), true)
	var inner2: PackedVector2Array = _ellipse(center, half * 0.44, 24)
	ci.draw_polyline(_closed(inner2), straw.darkened(0.14), maxf(1.0, u * 0.30), true)


static func _draw_surfboard(ci: CanvasItem, base_c: Vector2, u: float, night: bool, ink: Color) -> void:
	var line_w: float = maxf(1.4, u * 0.42)
	var tilt: float = -0.14
	var board_h: float = u * 31.5
	var max_hw: float = u * 4.5

	var dir_up: Vector2 = Vector2(sin(tilt), -cos(tilt))
	var dir_right: Vector2 = Vector2(cos(tilt), sin(tilt))

	# Classic surfboard silhouette from tail (t=0) to pointed nose (t=1).
	var t_vals: Array[float] = [0.0, 0.08, 0.25, 0.48, 0.72, 0.88, 0.96, 1.0]
	var w_vals: Array[float] = [0.36, 0.68, 0.92, 1.00, 0.88, 0.56, 0.24, 0.0]

	var poly: PackedVector2Array = PackedVector2Array()
	for i: int in range(t_vals.size()):
		var p: Vector2 = base_c + dir_up * (t_vals[i] * board_h) + dir_right * (w_vals[i] * max_hw)
		poly.append(p)
	for i: int in range(t_vals.size() - 2, -1, -1):
		var p: Vector2 = base_c + dir_up * (t_vals[i] * board_h) - dir_right * (w_vals[i] * max_hw)
		poly.append(p)

	var board_col: Color = _blanket(3, night).lightened(0.16 if not night else 0.06)
	var stripe_butter: Color = _blanket(4, night)
	var stripe_coral: Color = _blanket(0, night).darkened(0.06)

	ci.draw_colored_polygon(poly, board_col)

	# Horizontal retro coastal stripes across the mid-upper surfboard.
	var bands: Array[Vector2] = [Vector2(0.56, 0.68), Vector2(0.45, 0.53)]
	var band_cols: Array[Color] = [stripe_coral, stripe_butter]
	for bi: int in range(bands.size()):
		var t0: float = bands[bi].x
		var t1: float = bands[bi].y
		var hw0: float = _surf_width(t0) * max_hw
		var hw1: float = _surf_width(t1) * max_hw
		var bpoly: PackedVector2Array = PackedVector2Array([
			base_c + dir_up * (t0 * board_h) - dir_right * hw0,
			base_c + dir_up * (t0 * board_h) + dir_right * hw0,
			base_c + dir_up * (t1 * board_h) + dir_right * hw1,
			base_c + dir_up * (t1 * board_h) - dir_right * hw1,
		])
		ci.draw_colored_polygon(bpoly, band_cols[bi])

	# Wooden center stringer line + outline.
	ci.draw_line(base_c + dir_up * (board_h * 0.03), base_c + dir_up * (board_h * 0.96),
		Color(ink.r, ink.g, ink.b, 0.36), maxf(1.1, u * 0.34), true)
	ci.draw_polyline(_closed(poly), ink, line_w, true)


static func _surf_width(t: float) -> float:
	var t_vals: Array[float] = [0.0, 0.08, 0.25, 0.48, 0.72, 0.88, 0.96, 1.0]
	var w_vals: Array[float] = [0.36, 0.68, 0.92, 1.00, 0.88, 0.56, 0.24, 0.0]
	if t <= t_vals[0]:
		return w_vals[0]
	for i: int in range(t_vals.size() - 1):
		if t <= t_vals[i + 1]:
			var frac: float = (t - t_vals[i]) / maxf(0.0001, t_vals[i + 1] - t_vals[i])
			return lerpf(w_vals[i], w_vals[i + 1], frac)
	return w_vals[w_vals.size() - 1]


static func _draw_driftwood_table(ci: CanvasItem, cx: float, top_y: float, floor_y: float, u: float,
		night: bool, ink: Color) -> void:
	var wood: Color = _blanket(4, night).lerp(_blanket(0, night), 0.38).darkened(0.24 if night else 0.16)
	var border_col: Color = Color(ink.r, ink.g, ink.b, 0.62)
	var line_w: float = maxf(1.3, u * 0.38)
	var tw: float = u * 13.5
	var x0: float = cx - tw * 0.5
	var leg_bot: float = floor_y + u * 5.2
	var leg_w: float = maxf(2.0, u * 1.2)

	# Legs and lower driftwood shelf slat.
	var lx0: float = x0 + u * 1.6
	var lx1: float = x0 + tw - u * 1.6 - leg_w
	ci.draw_rect(Rect2(Vector2(lx0, top_y + u * 1.8), Vector2(leg_w, leg_bot - top_y - u * 1.8)), wood.darkened(0.08), true)
	ci.draw_rect(Rect2(Vector2(lx0, top_y + u * 1.8), Vector2(leg_w, leg_bot - top_y - u * 1.8)), border_col, false, line_w * 0.8)
	ci.draw_rect(Rect2(Vector2(lx1, top_y + u * 1.8), Vector2(leg_w, leg_bot - top_y - u * 1.8)), wood.darkened(0.08), true)
	ci.draw_rect(Rect2(Vector2(lx1, top_y + u * 1.8), Vector2(leg_w, leg_bot - top_y - u * 1.8)), border_col, false, line_w * 0.8)

	var shelf_y: float = leg_bot - u * 2.4
	ci.draw_rect(Rect2(Vector2(lx0 + leg_w, shelf_y), Vector2(lx1 - lx0 - leg_w, u * 1.1)), wood.darkened(0.04), true)
	ci.draw_rect(Rect2(Vector2(lx0 + leg_w, shelf_y), Vector2(lx1 - lx0 - leg_w, u * 1.1)), border_col, false, line_w * 0.7)

	# Tabletop slab.
	var slab: StyleBoxFlat = _rounded_box(wood, maxi(2, int(u * 0.7)), maxi(2, int(u * 0.7)),
		maxi(2, int(u * 0.7)), maxi(2, int(u * 0.7)), border_col, maxi(1, int(line_w)))
	ci.draw_style_box(slab, Rect2(Vector2(x0, top_y), Vector2(tw, u * 2.0)))


static func _draw_coastal_plant(ci: CanvasItem, table_c: Vector2, u: float, night: bool,
		ink: Color) -> void:
	var leaf: Color = _pcolor("positive", night)
	var leaf_dark: Color = leaf.darkened(0.12)
	var line_w: float = maxf(1.2, u * 0.35)
	var pot_base_y: float = table_c.y + u * 0.2
	var px: float = table_c.x - u * 1.8
	var pot_top_y: float = pot_base_y - u * 4.4

	# Arching coastal palm / reed fronds.
	var fronds: Array[Vector4] = [
		Vector4(-2.8, -3.2, 1.3, -0.55),
		Vector4(-1.0, -4.6, 1.25, -0.18),
		Vector4(1.2, -4.8, 1.3, 0.22),
		Vector4(3.0, -3.0, 1.2, 0.62),
	]
	for i: int in range(fronds.size()):
		var f: Vector4 = fronds[i]
		var fcol: Color = leaf if i % 2 == 0 else leaf_dark
		var pts: PackedVector2Array = _rot_ellipse(
			Vector2(px + f.x * u, pot_top_y + f.y * u),
			Vector2(u * f.z, u * 3.1), f.w, 14
		)
		ci.draw_colored_polygon(pts, fcol)

	# Sandy terracotta pot with rim.
	var pot: PackedVector2Array = PackedVector2Array([
		Vector2(px - u * 2.6, pot_top_y),
		Vector2(px + u * 2.6, pot_top_y),
		Vector2(px + u * 2.0, pot_base_y),
		Vector2(px - u * 2.0, pot_base_y),
	])
	var pot_col: Color = _blanket(0, night).darkened(0.14)
	ci.draw_colored_polygon(pot, pot_col)
	ci.draw_polyline(_closed(pot), Color(ink.r, ink.g, ink.b, 0.50), line_w, true)
	ci.draw_line(Vector2(px - u * 2.9, pot_top_y), Vector2(px + u * 2.9, pot_top_y),
		pot_col.darkened(0.14), maxf(1.5, u * 0.58), true)

	# Tiny coastal sea-glass bottle next to the pot.
	var jx: float = table_c.x + u * 3.2
	var jar_col: Color = _blanket(1, night).lightened(0.10 if not night else 0.04)
	var jar_box: StyleBoxFlat = _rounded_box(Color(jar_col.r, jar_col.g, jar_col.b, 0.85),
		maxi(2, int(u * 0.8)), maxi(2, int(u * 0.8)), maxi(1, int(u * 0.5)), maxi(1, int(u * 0.5)),
		Color(ink.r, ink.g, ink.b, 0.45), 1)
	ci.draw_style_box(jar_box, Rect2(Vector2(jx - u * 1.3, pot_base_y - u * 3.1), Vector2(u * 2.6, u * 3.1)))
	ci.draw_rect(Rect2(Vector2(jx - u * 0.65, pot_base_y - u * 4.0), Vector2(u * 1.3, u * 1.0)),
		jar_col.darkened(0.10), true)


static func _draw_window_shells(ci: CanvasItem, win_r: Rect2, u: float, night: bool,
		ink: Color) -> void:
	var sill_y: float = win_r.end.y - u * 0.4
	_draw_scallop_shell(ci, Vector2(win_r.position.x + win_r.size.x * 0.24, sill_y), u * 0.95,
		_blanket(0, night), ink)
	_draw_starfish(ci, Vector2(win_r.position.x + win_r.size.x * 0.52, sill_y - u * 1.1), u * 1.65,
		_blanket(5, night).lerp(_blanket(0, night), 0.4), ink)
	_draw_scallop_shell(ci, Vector2(win_r.position.x + win_r.size.x * 0.78, sill_y), u * 0.85,
		_blanket(4, night), ink)


static func _draw_floor_shells(ci: CanvasItem, origin: Vector2, u: float, night: bool,
		ink: Color) -> void:
	_draw_scallop_shell(ci, origin, u * 1.15, _blanket(5, night).lightened(0.08 if not night else 0.0), ink)
	_draw_starfish(ci, origin + Vector2(-u * 4.2, u * 0.8), u * 1.9,
		_blanket(0, night).lerp(_blanket(4, night), 0.30), ink)


static func _draw_scallop_shell(ci: CanvasItem, base_c: Vector2, s: float, fill: Color,
		ink: Color) -> void:
	var line_w: float = maxf(1.1, s * 0.34)
	var pts: PackedVector2Array = PackedVector2Array([
		base_c + Vector2(-s * 0.8, 0.0),
		base_c + Vector2(s * 0.8, 0.0),
	])
	var segs: int = 8
	for i: int in range(segs + 1):
		var a: float = lerpf(-0.18, -PI + 0.18, float(i) / float(segs))
		var rib: float = 1.0 + (0.08 if i % 2 == 0 else -0.04)
		pts.append(base_c + Vector2(cos(a) * s * 2.2 * rib, sin(a) * s * 2.3 * rib - s * 0.4))
	ci.draw_colored_polygon(pts, fill)
	var rib_col: Color = Color(ink.r, ink.g, ink.b, 0.40)
	for ri: int in range(-1, 2):
		var ang: float = -PI * 0.5 + float(ri) * 0.46
		ci.draw_line(base_c + Vector2(0.0, -s * 0.3),
			base_c + Vector2(cos(ang) * s * 1.9, sin(ang) * s * 2.0 - s * 0.3), rib_col, line_w * 0.8, true)
	ci.draw_polyline(_closed(pts), Color(ink.r, ink.g, ink.b, 0.55), line_w, true)


static func _draw_starfish(ci: CanvasItem, center: Vector2, r: float, fill: Color,
		ink: Color) -> void:
	var pts: PackedVector2Array = PackedVector2Array()
	for i: int in range(10):
		var a: float = -PI * 0.5 + TAU * float(i) / 10.0
		var rad: float = r if i % 2 == 0 else r * 0.44
		pts.append(center + Vector2(cos(a) * rad, sin(a) * rad))
	ci.draw_colored_polygon(pts, fill)
	ci.draw_polyline(_closed(pts), Color(ink.r, ink.g, ink.b, 0.48), maxf(1.0, r * 0.18), true)


static func _draw_dalga_bed_and_ball(ci: CanvasItem, center: Vector2, u: float, night: bool,
		ink: Color, cat_ink: Color) -> void:
	var line_w: float = maxf(1.4, u * 0.42)

	# Striped pastel beach ball toy to the left of the cat bed.
	var bc: Vector2 = center + Vector2(-u * 13.0, u * 2.2)
	var br: float = u * 2.65
	var b_white: Color = _pcolor("bg", false).lightened(0.35) if not night else _pcolor("text", true).darkened(0.06)
	ci.draw_circle(bc, br, b_white)
	# Two curved pastel wedges (sky and peach).
	var wedge_l: PackedVector2Array = PackedVector2Array([bc])
	for i: int in range(7):
		var a: float = lerpf(PI * 0.65, PI * 1.35, float(i) / 6.0)
		wedge_l.append(bc + Vector2(cos(a) * br, sin(a) * br))
	ci.draw_colored_polygon(wedge_l, _blanket(3, night))
	var wedge_r: PackedVector2Array = PackedVector2Array([bc])
	for i: int in range(7):
		var a: float = lerpf(-PI * 0.35, PI * 0.35, float(i) / 6.0)
		wedge_r.append(bc + Vector2(cos(a) * br, sin(a) * br))
	ci.draw_colored_polygon(wedge_r, _blanket(0, night))
	ci.draw_circle(bc, u * 0.62, _blanket(4, night))
	ci.draw_arc(bc, br, 0.0, TAU, 20, ink, maxf(1.2, u * 0.38), true)

	# Woven rope cat basket bed with sky-blue cushion.
	var rim_col: Color = _blanket(4, night).lerp(_blanket(0, night), 0.32).darkened(0.18 if night else 0.12)
	var cushion_col: Color = _blanket(3, night).darkened(0.08 if night else 0.0)
	var outer: PackedVector2Array = _ellipse(center, Vector2(u * 9.5, u * 4.5), 32)
	ci.draw_colored_polygon(outer, rim_col)
	ci.draw_polyline(_closed(outer), Color(ink.r, ink.g, ink.b, 0.52), line_w, true)
	var inner: PackedVector2Array = _ellipse(center + Vector2(0.0, -u * 0.35), Vector2(u * 7.6, u * 3.1), 28)
	ci.draw_colored_polygon(inner, cushion_col)
	ci.draw_polyline(_closed(inner), cushion_col.darkened(0.18), maxf(1.1, u * 0.32), true)

	# Signature Cat: Dalga (sand tabby with turquoise sleepy eyes!).
	var sand_mix: Color = _blanket(4, night).lerp(_pcolor("grid", false), 0.28)
	var fur: Color = Color.from_hsv(sand_mix.h, clampf(sand_mix.s * 1.15, 0.22, 0.46),
		sand_mix.v * (0.82 if night else 0.96), 1.0)
	var stripe_col: Color = fur.darkened(0.32)
	var cream_fur: Color = fur.lightened(0.30 if not night else 0.18)
	var c: Vector2 = center + Vector2(u * 0.9, -u * 1.2)

	# Curled body + sandy tabby stripes.
	var body: PackedVector2Array = _ellipse(c, Vector2(u * 6.5, u * 3.7), 30)
	ci.draw_colored_polygon(body, fur)
	var stripe_xs: Array[float] = [-u * 1.8, u * 0.4, u * 2.6]
	for sx: float in stripe_xs:
		ci.draw_polyline(PackedVector2Array([
			c + Vector2(sx - u * 0.4, -u * 3.2),
			c + Vector2(sx + u * 0.25, -u * 1.5),
			c + Vector2(sx - u * 0.15, -u * 0.1),
		]), stripe_col, maxf(1.5, u * 0.68), true)
	ci.draw_polyline(_closed(body), cat_ink, line_w, true)

	# Striped tail tucked around the front.
	var tail: PackedVector2Array = PackedVector2Array()
	for i: int in range(13):
		var a: float = lerpf(-0.35, 2.05, float(i) / 12.0)
		tail.append(c + Vector2(cos(a) * u * 5.7, sin(a) * u * 2.7))
	ci.draw_polyline(tail, fur.darkened(0.10), u * 1.35, true)
	var ring_idxs: Array[int] = [3, 6, 9]
	for idx: int in ring_idxs:
		ci.draw_circle(tail[idx], u * 0.56, stripe_col)

	# Head and ears.
	var head_c: Vector2 = c + Vector2(-u * 4.8, -u * 1.2)
	var ear_l: PackedVector2Array = PackedVector2Array([
		head_c + Vector2(-u * 2.9, -u * 0.9),
		head_c + Vector2(-u * 2.3, -u * 4.2),
		head_c + Vector2(-u * 0.5, -u * 2.3),
	])
	var ear_r: PackedVector2Array = PackedVector2Array([
		head_c + Vector2(u * 0.4, -u * 2.5),
		head_c + Vector2(u * 2.0, -u * 4.2),
		head_c + Vector2(u * 2.7, -u * 1.1),
	])
	ci.draw_colored_polygon(ear_l, fur)
	ci.draw_colored_polygon(ear_r, fur)
	ci.draw_polyline(_closed(ear_l), cat_ink, line_w, true)
	ci.draw_polyline(_closed(ear_r), cat_ink, line_w, true)

	var head: PackedVector2Array = _ellipse(head_c, Vector2(u * 3.4, u * 2.9), 26)
	ci.draw_colored_polygon(head, fur)
	ci.draw_colored_polygon(_ellipse(head_c + Vector2(0.0, u * 1.1), Vector2(u * 1.75, u * 1.05), 16), cream_fur)
	var fh_xs: Array[float] = [-u * 0.85, 0.0, u * 0.85]
	for fx: float in fh_xs:
		ci.draw_line(head_c + Vector2(fx, -u * 2.5), head_c + Vector2(fx * 0.8, -u * 1.3),
			stripe_col, maxf(1.2, u * 0.40), true)
	ci.draw_polyline(_closed(head), cat_ink, line_w, true)

	# Dreamy half-closed turquoise eyes (Dalga's signature feature).
	var turq_mix: Color = _blanket(1, night).lerp(_blanket(3, night), 0.50)
	var turq: Color = Color.from_hsv(turq_mix.h, clampf(turq_mix.s * 1.75, 0.52, 0.78),
		clampf(turq_mix.v * (0.86 if night else 0.90), 0.65, 0.92), 1.0)
	_draw_sleepy_eye(ci, head_c + Vector2(-u * 1.25, u * 0.05), u * 0.85, turq, fur, cat_ink, line_w)
	_draw_sleepy_eye(ci, head_c + Vector2(u * 1.25, u * 0.05), u * 0.85, turq, fur, cat_ink, line_w)

	# Tiny rose nose and rosy cheeks.
	var blush: Color = _blanket(5, night)
	ci.draw_circle(head_c + Vector2(0.0, u * 0.85), u * 0.36, blush.darkened(0.16))
	ci.draw_circle(head_c + Vector2(-u * 2.0, u * 1.15), u * 0.60, Color(blush.r, blush.g, blush.b, 0.62))
	ci.draw_circle(head_c + Vector2(u * 2.0, u * 1.15), u * 0.60, Color(blush.r, blush.g, blush.b, 0.62))

	_draw_sleep_zs(ci, head_c + Vector2(u * 2.9, -u * 4.7), u, ink, line_w)


static func _draw_beach_lounger_bed(ci: CanvasItem, center: Vector2, u: float, night: bool,
		bg_col: Color, text_col: Color, lamp_col: Color, ink: Color, cat_ink: Color) -> void:
	var line_w: float = maxf(1.4, u * 0.42)
	var wood: Color = _blanket(4, night).lerp(_blanket(0, night), 0.42).darkened(0.24 if night else 0.16)
	var wood_dark: Color = wood.darkened(0.14)
	var pad_sky: Color = _blanket(3, night).darkened(0.06 if night else 0.0)
	var pad_cream: Color = bg_col.lightened(0.35) if not night else text_col.lerp(lamp_col, 0.14).darkened(0.08)
	var pillow_col: Color = _blanket(0, night)
	var blank_col: Color = _blanket(1, night)

	var left_x: float = center.x - u * 12.6
	var mid_x: float = center.x + u * 4.4
	var right_x: float = center.x + u * 11.8
	var seat_y: float = center.y + u * 0.2
	var leg_bot: float = center.y + u * 5.2
	var back_top: Vector2 = Vector2(right_x, seat_y - u * 9.6)

	# Wooden lounger legs (front, middle, rear brace).
	var leg_w: float = maxf(1.8, u * 1.15)
	var leg_xs: Array[float] = [left_x + u * 2.0, mid_x - u * 0.6, right_x - u * 2.2]
	for lx: float in leg_xs:
		ci.draw_line(Vector2(lx, seat_y + u * 1.2), Vector2(lx, leg_bot), wood_dark, leg_w, true)
	ci.draw_line(Vector2(left_x + u * 2.0, leg_bot - u * 1.4),
		Vector2(right_x - u * 2.2, leg_bot - u * 1.4), wood_dark, maxf(1.3, u * 0.65), true)

	# Reclined wooden backrest frame & flat bed frame.
	var frame_pts: PackedVector2Array = PackedVector2Array([
		Vector2(left_x, seat_y + u * 0.6),
		Vector2(mid_x + u * 0.4, seat_y + u * 0.6),
		back_top + Vector2(u * 0.8, u * 0.8),
		back_top + Vector2(-u * 0.5, -u * 0.2),
		Vector2(mid_x - u * 0.3, seat_y - u * 0.8),
		Vector2(left_x, seat_y - u * 0.8),
	])
	ci.draw_colored_polygon(frame_pts, wood)
	ci.draw_polyline(_closed(frame_pts), ink, line_w, true)

	# Striped reclined backrest cushion resting cleanly along the angled wood backrest.
	var back_pad: PackedVector2Array = PackedVector2Array([
		Vector2(mid_x - u * 0.3, seat_y - u * 0.8),
		Vector2(mid_x - u * 2.0, seat_y - u * 2.1),
		back_top + Vector2(-u * 2.2, -u * 1.4),
		back_top + Vector2(-u * 0.5, -u * 0.2),
	])
	ci.draw_colored_polygon(back_pad, pad_sky)
	ci.draw_polyline(_closed(back_pad), ink, line_w * 0.9, true)

	# Striped flat lounger mattress pad.
	var pad_r: Rect2 = Rect2(Vector2(left_x + u * 0.5, seat_y - u * 2.8), Vector2(mid_x - left_x, u * 2.4))
	var pad_box: StyleBoxFlat = _rounded_box(pad_cream, maxi(2, int(u * 1.0)), maxi(2, int(u * 1.0)),
		maxi(1, int(u * 0.5)), maxi(1, int(u * 0.5)), ink, maxi(1, int(line_w * 0.85)))
	ci.draw_style_box(pad_box, pad_r)
	for si: int in range(4):
		var sx: float = pad_r.position.x + u * (1.6 + float(si) * 4.0)
		if sx + u * 1.7 < pad_r.end.x - u * 0.4:
			ci.draw_rect(Rect2(Vector2(sx, pad_r.position.y + u * 0.3),
				Vector2(u * 1.7, pad_r.size.y - u * 0.6)), pad_sky, true)

	# Plump rolled peach headrest pillow resting snugly against the upper backrest cushion.
	var pill_c: Vector2 = Vector2(mid_x + u * 2.1, seat_y - u * 6.9)
	var pill: PackedVector2Array = _rot_ellipse(pill_c, Vector2(u * 2.4, u * 1.4), -0.91, 16)
	ci.draw_colored_polygon(pill, pillow_col)
	ci.draw_polyline(_closed(pill), ink, line_w * 0.85, true)

	# Cozy curled cream kitten snoozing under a small folded mint beach blanket!
	var k_fur: Color = pad_cream.lerp(_blanket(4, night), 0.35)
	var k_head: Vector2 = Vector2(center.x - u * 2.0, seat_y - u * 4.5)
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
	ci.draw_colored_polygon(ear_l, k_fur)
	ci.draw_colored_polygon(ear_r, k_fur)
	ci.draw_polyline(_closed(ear_l), cat_ink, line_w * 0.85, true)
	ci.draw_polyline(_closed(ear_r), cat_ink, line_w * 0.85, true)
	var kh_pts: PackedVector2Array = _ellipse(k_head, Vector2(u * 2.3, u * 1.9), 20)
	ci.draw_colored_polygon(kh_pts, k_fur)
	ci.draw_polyline(_closed(kh_pts), cat_ink, line_w * 0.85, true)
	ci.draw_arc(k_head + Vector2(-u * 0.85, u * 0.05), u * 0.55, 0.2, PI - 0.2, 8, cat_ink, line_w * 0.85, true)
	ci.draw_arc(k_head + Vector2(u * 0.85, u * 0.05), u * 0.55, 0.2, PI - 0.2, 8, cat_ink, line_w * 0.85, true)
	var blush: Color = _blanket(5, night)
	ci.draw_circle(k_head + Vector2(-u * 1.35, u * 0.7), u * 0.42, Color(blush.r, blush.g, blush.b, 0.65))
	ci.draw_circle(k_head + Vector2(u * 1.35, u * 0.7), u * 0.42, Color(blush.r, blush.g, blush.b, 0.65))

	# Folded mint beach blanket draped over the kitten's body on the lounger.
	var quilt: PackedVector2Array = PackedVector2Array([
		Vector2(left_x + u * 2.2, seat_y - u * 2.5),
		Vector2(center.x - u * 0.4, seat_y - u * 4.4),
		Vector2(mid_x - u * 1.2, seat_y - u * 3.6),
		Vector2(mid_x - u * 0.4, seat_y - u * 0.8),
		Vector2(left_x + u * 2.6, seat_y - u * 0.8),
	])
	ci.draw_colored_polygon(quilt, blank_col)
	ci.draw_polyline(_closed(quilt), ink, line_w * 0.85, true)
	_draw_sleep_zs(ci, k_head + Vector2(u * 2.2, -u * 3.2), u * 0.80, ink, line_w * 0.9)


static func _draw_rattan_lamp(ci: CanvasItem, x: float, shade_y: float, base_y: float, u: float,
		night: bool, lamp_col: Color) -> void:
	var pole_col: Color = _blanket(4, night).lerp(_blanket(0, night), 0.38).darkened(0.32 if night else 0.24)
	var line_w: float = maxf(1.4, u * 0.42)
	var top_w: float = u * 3.8
	var bot_w: float = u * 7.2
	var sh: float = u * 6.8

	if night:
		var cone: PackedVector2Array = PackedVector2Array([
			Vector2(x - bot_w, shade_y + sh * 0.5),
			Vector2(x + bot_w, shade_y + sh * 0.5),
			Vector2(x + bot_w * 2.0, base_y),
			Vector2(x - bot_w * 2.0, base_y),
		])
		ci.draw_colored_polygon(cone, Color(lamp_col.r, lamp_col.g, lamp_col.b, 0.11))

	ci.draw_line(Vector2(x, shade_y + sh * 0.45), Vector2(x, base_y), pole_col, maxf(2.0, u * 0.85), true)
	var foot: StyleBoxFlat = _rounded_box(pole_col, maxi(2, int(u * 1.1)), maxi(2, int(u * 1.1)),
		maxi(2, int(u * 1.1)), maxi(2, int(u * 1.1)))
	ci.draw_style_box(foot, Rect2(Vector2(x - u * 3.8, base_y - u * 1.1), Vector2(u * 7.6, u * 1.8)))

	var shade_col: Color = lamp_col.lerp(_blanket(4, night), 0.35) if night else _blanket(4, false).lerp(_blanket(0, false), 0.32)
	var shade: PackedVector2Array = PackedVector2Array([
		Vector2(x - top_w, shade_y - sh * 0.5),
		Vector2(x + top_w, shade_y - sh * 0.5),
		Vector2(x + bot_w, shade_y + sh * 0.5),
		Vector2(x - bot_w, shade_y + sh * 0.5),
	])
	ci.draw_colored_polygon(shade, shade_col)
	# Subtle rattan horizontal weave strips.
	var weave_col: Color = shade_col.darkened(0.22)
	for ri: int in range(1, 3):
		var frac: float = float(ri) / 3.0
		var wy: float = lerpf(shade_y - sh * 0.5, shade_y + sh * 0.5, frac)
		var hw: float = lerpf(top_w, bot_w, frac)
		ci.draw_line(Vector2(x - hw + u * 0.4, wy), Vector2(x + hw - u * 0.4, wy),
			Color(weave_col.r, weave_col.g, weave_col.b, 0.55), maxf(1.1, u * 0.34), true)
	ci.draw_polyline(_closed(shade), shade_col.darkened(0.22), line_w, true)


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


static func _draw_sleepy_eye(ci: CanvasItem, center: Vector2, r: float, iris_col: Color,
		lid_col: Color, line_col: Color, line_w: float) -> void:
	ci.draw_circle(center, r, iris_col)
	ci.draw_circle(center + Vector2(0.0, r * 0.22), r * 0.38, line_col)
	ci.draw_circle(center + Vector2(-r * 0.26, r * 0.14), r * 0.18, Color(1.0, 1.0, 1.0, 0.85))
	ci.draw_arc(center, r, 0.08, PI - 0.08, 10, Color(line_col.r, line_col.g, line_col.b, 0.45), maxf(1.0, line_w * 0.65), true)
	# Drooping sleepy eyelid covering the upper ~46% of the iris (strictly convex cap).
	var lid: PackedVector2Array = PackedVector2Array()
	var segs: int = 10
	for i: int in range(segs + 1):
		var a: float = lerpf(PI + 0.08, TAU - 0.08, float(i) / float(segs))
		lid.append(center + Vector2(cos(a) * (r * 1.12), sin(a) * (r * 1.12)))
	ci.draw_colored_polygon(lid, lid_col)
	ci.draw_polyline(PackedVector2Array([
		center + Vector2(-r * 1.06, -r * 0.08),
		center + Vector2(0.0, r * 0.05),
		center + Vector2(r * 1.06, -r * 0.08),
	]), line_col, line_w * 0.92, true)


static func _draw_sleep_zs(ci: CanvasItem, origin: Vector2, u: float, ink: Color,
		line_w: float) -> void:
	var z_col: Color = Color(ink.r, ink.g, ink.b, 0.60)
	var zs: Array[Vector2] = [origin, origin + Vector2(u * 3.0, -u * 3.4)]
	var z_sizes: Array[float] = [0.95, 1.3]
	for i: int in range(zs.size()):
		var s: float = u * z_sizes[i]
		var p: Vector2 = zs[i]
		ci.draw_polyline(PackedVector2Array([
			p + Vector2(-s, -s), p + Vector2(s, -s), p + Vector2(-s, s), p + Vector2(s, s),
		]), z_col, line_w, true)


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
	var tex: GradientTexture2D = _get_glow_texture()
	var rect: Rect2 = Rect2(center - Vector2(r, r), Vector2(r * 2.0, r * 2.0))
	ci.draw_texture_rect(tex, rect, false, Color(col.r, col.g, col.b, alpha))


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
