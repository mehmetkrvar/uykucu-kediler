class_name RoomArtIstanbul
extends RefCounted

## Day 16 (design 8.2 / EK A room 8): Istanbul Balcony main-menu vignette.
## A balcony on the Bosphorus: the house wall with its glass door on the left, an iron railing in front of
## the strait (far shore with a simple mosque silhouette, a ferry on the water), blue-white tile floor.
## Cumulative 50-level stages:
##   1  empty balcony + view + hanging mosaic lantern (the lamp)
##   10 kilim rug
##   20 low wooden tea table with a tea tray (double teapot, two tulip tea glasses) + a straw stool
##   30 red geraniums (rail planter + floor pot), a simit on the stool, a nazar bead by the door
##   40 round cushion bed + yarn toy + Van Kedisi (white, one blue and one amber eye, auburn tail)
##   50 final floor-cushion (minder) bed with a napping cat + warm string lights
## Drawn purely with CanvasItem.draw_* and Palette / RoomTheme colours (no text).

const PaletteScript = preload("res://scripts/autoload/palette.gd")
const RoomThemeScript = preload("res://scripts/core/room_theme.gd")

const ROOM_INDEX: int = 7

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
	var wall_x: float = w * 0.27
	var rail_top: float = floor_y - u * 10.0
	var sea_top: float = rail_top - maxf(u * 7.5, rail_top * 0.30)
	var lamp_x: float = w * 0.90
	var shade_y: float = clampf(rail_top - u * 14.0, h * 0.26, h * 0.40)

	_draw_view(ci, w, h, wall_x, sea_top, floor_y, rail_top, u, night, bg_col, grid_col, lamp_col, ink)
	_draw_tile_floor(ci, w, h, floor_y, night, ink)
	_draw_house_wall(ci, wall_x, floor_y, h, u, night, bg_col, grid_col, lamp_col, ink)

	# Warm lantern glow at night over the view and the balcony.
	if night:
		var glow_r: float = minf(u * 30.0, minf(w - lamp_x + u * 18.0, h * 0.58) * 1.6)
		_draw_glow(ci, Vector2(lamp_x, shade_y + u * 1.0), glow_r, lamp_col, 0.32)

	_draw_railing(ci, wall_x, w, rail_top, floor_y, u, night, ink)

	if stage >= 50:
		_draw_string_lights(ci, w, h, u, night, lamp_col, text_col)
	if stage >= 10:
		var rug_half: Vector2 = Vector2(minf(w * 0.20, u * 20.0), u * 3.8)
		_draw_kilim(ci, Vector2(w * 0.49, floor_y + u * 9.8), rug_half, u, night, bg_col, ink)
	if stage >= 30:
		_draw_nazar(ci, Vector2(wall_x - u * 2.6, h * 0.22), u, night, bg_col, ink)
		_draw_rail_planter(ci, Vector2(w * 0.75, rail_top), u, night, ink)
		_draw_geranium_pot(ci, Vector2(wall_x - u * 4.5, floor_y + u * 4.6), u, night, ink)
	if stage >= 20:
		var stool_c: Vector2 = Vector2(w * 0.305, floor_y + u * 1.4)
		_draw_stool(ci, stool_c, floor_y + u * 6.4, u, night, ink)
		if stage >= 30:
			_draw_simit_plate(ci, stool_c + Vector2(0.0, -u * 0.2), u, night, bg_col, ink)
		_draw_tea_table(ci, w * 0.45, floor_y - u * 1.6, floor_y + u * 6.2, u, night, bg_col, lamp_col, ink)
	if stage >= 40:
		_draw_van_bed_and_toy(ci, Vector2(w * 0.59, floor_y + u * 9.4), u, night, bg_col, text_col, ink, cat_ink)
	if stage >= 50:
		_draw_minder_bed(ci, Vector2(w * 0.835, floor_y + u * 8.4), u, night, bg_col, text_col, ink, cat_ink)

	_draw_mosaic_lantern(ci, lamp_x, shade_y, u, night, lamp_col, ink)


# --- Background: sky, the far shore with a mosque, the Bosphorus and a ferry -----------------------

static func _draw_view(ci: CanvasItem, w: float, h: float, x0: float, sea_top: float, floor_y: float,
		rail_top: float, u: float, night: bool, bg_col: Color, grid_col: Color, lamp_col: Color,
		ink: Color) -> void:
	var view_r: Rect2 = Rect2(Vector2(x0, 2.0), Vector2(maxf(2.0, w - 2.0 - x0), maxf(2.0, floor_y - 2.0)))
	var vw: float = view_r.size.x
	var top_r: int = int(minf(22.0, minf(vw * 0.5, view_r.size.y)))
	var sky: Color = bg_col.darkened(0.30) if night else _blanket(3, false).lightened(0.42)
	ci.draw_style_box(_rounded_box(sky, 0, top_r, 0, 0), view_r)

	# Soft warm haze above the water.
	var haze_h: float = (sea_top - 2.0) * 0.30
	var butter: Color = _blanket(4, false)
	var haze: Color = Color(lamp_col.r, lamp_col.g, lamp_col.b, 0.08) if night else Color(butter.r, butter.g, butter.b, 0.26)
	ci.draw_rect(Rect2(Vector2(x0, sea_top - haze_h), Vector2(vw, haze_h)), haze, true)

	# Sun / moon and stars, gulls by day.
	var cel_c: Vector2 = Vector2(w * 0.73, maxf(h * 0.14, u * 6.0))
	if night:
		ci.draw_circle(cel_c, u * 3.4, lamp_col)
		ci.draw_circle(cel_c + Vector2(u * 1.5, -u * 1.0), u * 2.9, sky)
		_draw_glow(ci, cel_c, u * 8.0, lamp_col, 0.18)
		var stars: Array[Vector2] = [
			Vector2(0.06, 0.12), Vector2(0.20, 0.30), Vector2(0.34, 0.10), Vector2(0.50, 0.24),
			Vector2(0.64, 0.08), Vector2(0.86, 0.36), Vector2(0.12, 0.48),
		]
		for i: int in stars.size():
			var sp: Vector2 = Vector2(x0 + vw * stars[i].x, 2.0 + (sea_top - 2.0) * stars[i].y)
			ci.draw_circle(sp, u * (0.68 if i % 2 == 0 else 0.5), Color(lamp_col.r, lamp_col.g, lamp_col.b, 0.85))
	else:
		var sun: Color = _blanket(4, false)
		ci.draw_circle(cel_c, u * 5.0, Color(sun.r, sun.g, sun.b, 0.35))
		ci.draw_circle(cel_c, u * 3.4, sun)
		var cloud: Color = Color(1.0, 1.0, 1.0, 0.84)
		var cc: Vector2 = Vector2(x0 + vw * 0.16, 2.0 + (sea_top - 2.0) * 0.26)
		ci.draw_circle(cc, u * 2.2, cloud)
		ci.draw_circle(cc + Vector2(u * 2.3, u * 0.5), u * 1.7, cloud)
		ci.draw_circle(cc + Vector2(-u * 2.1, u * 0.6), u * 1.5, cloud)
		var gull_col: Color = Color(ink.r, ink.g, ink.b, 0.45)
		var gulls: Array[Vector2] = [
			Vector2(x0 + vw * 0.30, 2.0 + (sea_top - 2.0) * 0.20),
			Vector2(x0 + vw * 0.37, 2.0 + (sea_top - 2.0) * 0.32),
		]
		for g: Vector2 in gulls:
			var gw: float = u * 1.6
			ci.draw_polyline(PackedVector2Array([
				g + Vector2(-gw, u * 0.3), g + Vector2(-gw * 0.3, -u * 0.4),
				g, g + Vector2(gw * 0.3, -u * 0.4), g + Vector2(gw, u * 0.3),
			]), gull_col, maxf(1.1, u * 0.32), true)

	# Far shore colours (soft, low contrast so the room stays in front).
	var shore: Color = bg_col.lerp(grid_col, 0.85).lightened(0.06) if night \
		else _blanket(2, false).lerp(_blanket(3, false), 0.30).lerp(bg_col, 0.40)
	var silhouette: Color = shore.darkened(0.10) if night else shore.darkened(0.12)

	# Houses on the far hill (drawn first so the hill hides their feet).
	var house_ts: Array[float] = [0.04, 0.11, 0.19, 0.66, 0.74, 0.83, 0.92]
	var house_hs: Array[float] = [2.6, 3.4, 2.2, 3.0, 2.4, 3.6, 2.8]
	for i: int in house_ts.size():
		var hx: float = x0 + vw * house_ts[i]
		var hh: float = u * house_hs[i]
		var hw: float = u * (2.4 if i % 2 == 0 else 3.0)
		var base_y: float = sea_top - u * 1.0
		var hcol: Color = shore.lightened(0.10) if i % 2 == 0 else shore.lightened(0.04)
		ci.draw_rect(Rect2(Vector2(hx - hw * 0.5, base_y - hh), Vector2(hw, hh)), hcol, true)
		ci.draw_colored_polygon(PackedVector2Array([
			Vector2(hx - hw * 0.62, base_y - hh), Vector2(hx, base_y - hh - u * 1.2),
			Vector2(hx + hw * 0.62, base_y - hh),
		]), silhouette)
		if night and i % 3 != 1:
			ci.draw_circle(Vector2(hx, base_y - hh * 0.55), maxf(1.0, u * 0.34), Color(lamp_col.r, lamp_col.g, lamp_col.b, 0.85))

	# Mosque silhouette: a central dome on a drum, half domes, small corner domes, two slim minarets.
	var mx: float = x0 + vw * 0.42
	var m: float = u * 0.72
	var mbase: float = sea_top - u * 1.2
	_draw_mosque(ci, mx, mbase, m, silhouette, night, lamp_col)

	# Rolling far hill along the water line.
	var hill: PackedVector2Array = PackedVector2Array()
	var segs: int = 24
	hill.append(Vector2(x0, sea_top + 1.0))
	for i: int in segs + 1:
		var t: float = float(i) / float(segs)
		var hy: float = sea_top - u * (1.6 + 0.9 * sin(t * PI * 2.2 + 0.6) + 0.5 * sin(t * PI * 5.0))
		hill.append(Vector2(x0 + vw * t, hy))
	hill.append(Vector2(x0 + vw, sea_top + 1.0))
	ci.draw_colored_polygon(hill, shore)

	# The Bosphorus.
	var sea_deep: Color = bg_col.darkened(0.42).lerp(_blanket(3, true), 0.24) if night \
		else _blanket(3, false).lerp(_blanket(1, false), 0.25).darkened(0.08)
	var sea_near: Color = sea_deep.lightened(0.08 if night else 0.12)
	var sea_h: float = maxf(2.0, floor_y - sea_top)
	ci.draw_rect(Rect2(Vector2(x0, sea_top), Vector2(vw, sea_h)), sea_deep, true)
	ci.draw_rect(Rect2(Vector2(x0, sea_top + sea_h * 0.42), Vector2(vw, sea_h * 0.58)), sea_near, true)

	# Little wave dashes.
	var wave_col: Color = Color(lamp_col.r, lamp_col.g, lamp_col.b, 0.26) if night else Color(1.0, 1.0, 1.0, 0.55)
	var dashes: Array[Vector2] = [
		Vector2(0.08, 0.20), Vector2(0.30, 0.14), Vector2(0.55, 0.22), Vector2(0.80, 0.16),
		Vector2(0.18, 0.46), Vector2(0.46, 0.52), Vector2(0.68, 0.44), Vector2(0.92, 0.50),
		Vector2(0.04, 0.74), Vector2(0.36, 0.80), Vector2(0.60, 0.76), Vector2(0.84, 0.82),
	]
	var water_h: float = maxf(2.0, rail_top - sea_top + u * 4.0)
	for d: Vector2 in dashes:
		var dc: Vector2 = Vector2(x0 + vw * d.x, sea_top + water_h * d.y)
		ci.draw_arc(dc, u * 1.3, PI * 1.15, PI * 1.85, 6, wave_col, maxf(1.1, u * 0.34), true)

	# Night: the shore lights and the moon reflect on the water.
	if night:
		for i: int in house_ts.size():
			if i % 3 == 1:
				continue
			var rx: float = x0 + vw * house_ts[i]
			for k: int in 2:
				var ry: float = sea_top + u * (1.4 + float(k) * 1.5)
				var hw2: float = u * (0.9 - float(k) * 0.25)
				ci.draw_line(Vector2(rx - hw2, ry), Vector2(rx + hw2, ry),
					Color(lamp_col.r, lamp_col.g, lamp_col.b, 0.40 - float(k) * 0.14), maxf(1.0, u * 0.32), true)
		for k: int in 3:
			var my: float = sea_top + water_h * (0.18 + float(k) * 0.24)
			var mw: float = u * (2.2 + float(k) * 1.0)
			ci.draw_line(Vector2(cel_c.x - mw, my), Vector2(cel_c.x + mw, my),
				Color(lamp_col.r, lamp_col.g, lamp_col.b, 0.36 - float(k) * 0.08), maxf(1.2, u * 0.4), true)

	# A city ferry crossing the strait.
	var fy: float = sea_top + (rail_top - sea_top) * 0.55
	_draw_ferry(ci, Vector2(x0 + vw * 0.17, fy), u * 0.9, night, bg_col, lamp_col, ink)


static func _draw_mosque(ci: CanvasItem, mx: float, base: float, m: float, col: Color, night: bool,
		lamp_col: Color) -> void:
	# Minarets: slim towers with a balcony ring and a pointed cap.
	var sides: Array[float] = [-1.0, 1.0]
	for s: float in sides:
		var tx: float = mx + s * m * 11.5
		ci.draw_rect(Rect2(Vector2(tx - m * 0.55, base - m * 13.0), Vector2(m * 1.1, m * 13.0)), col, true)
		ci.draw_rect(Rect2(Vector2(tx - m * 0.95, base - m * 9.8), Vector2(m * 1.9, m * 0.7)), col, true)
		ci.draw_colored_polygon(PackedVector2Array([
			Vector2(tx - m * 0.65, base - m * 13.0), Vector2(tx, base - m * 16.2),
			Vector2(tx + m * 0.65, base - m * 13.0),
		]), col)
		if night:
			ci.draw_circle(Vector2(tx, base - m * 10.2), maxf(0.9, m * 0.42), Color(lamp_col.r, lamp_col.g, lamp_col.b, 0.80))
	# Prayer hall, half domes, corner domes, drum and the main dome.
	ci.draw_rect(Rect2(Vector2(mx - m * 9.0, base - m * 4.2), Vector2(m * 18.0, m * 4.2)), col, true)
	for s: float in sides:
		ci.draw_colored_polygon(_half_disc(Vector2(mx + s * m * 5.0, base - m * 4.2), m * 3.0, 12), col)
		ci.draw_colored_polygon(_half_disc(Vector2(mx + s * m * 8.0, base - m * 4.2), m * 1.4, 8), col)
	ci.draw_rect(Rect2(Vector2(mx - m * 4.2, base - m * 6.4), Vector2(m * 8.4, m * 2.4)), col, true)
	ci.draw_colored_polygon(_half_disc(Vector2(mx, base - m * 6.3), m * 4.3, 16), col)
	ci.draw_line(Vector2(mx, base - m * 10.5), Vector2(mx, base - m * 12.0), col, maxf(1.0, m * 0.35), true)
	if night:
		for k: int in 3:
			ci.draw_circle(Vector2(mx + (float(k) - 1.0) * m * 3.0, base - m * 2.0), maxf(0.9, m * 0.38),
				Color(lamp_col.r, lamp_col.g, lamp_col.b, 0.70))


static func _draw_ferry(ci: CanvasItem, c: Vector2, f: float, night: bool, bg_col: Color, lamp_col: Color,
		ink: Color) -> void:
	var line_w: float = maxf(1.0, f * 0.32)
	var hull_col: Color = bg_col.lightened(0.5) if not night else _pcolor("text", true).darkened(0.12)
	var band_col: Color = _blanket(3, night).darkened(0.30)
	# Wake behind the ferry.
	var wake: Color = Color(1.0, 1.0, 1.0, 0.45) if not night else Color(lamp_col.r, lamp_col.g, lamp_col.b, 0.22)
	ci.draw_line(c + Vector2(f * 7.0, f * 0.4), c + Vector2(f * 11.0, f * 0.2), wake, maxf(1.0, f * 0.36), true)
	ci.draw_line(c + Vector2(f * 7.4, f * 1.1), c + Vector2(f * 10.0, f * 1.2), wake, maxf(1.0, f * 0.3), true)
	# Hull.
	var hull: PackedVector2Array = PackedVector2Array([
		c + Vector2(-f * 7.4, -f * 1.6), c + Vector2(f * 7.0, -f * 1.6),
		c + Vector2(f * 6.0, f * 0.7), c + Vector2(-f * 6.4, f * 0.7),
	])
	ci.draw_colored_polygon(hull, hull_col)
	ci.draw_colored_polygon(PackedVector2Array([
		c + Vector2(-f * 6.9, -f * 0.5), c + Vector2(f * 6.6, -f * 0.5),
		c + Vector2(f * 6.0, f * 0.7), c + Vector2(-f * 6.4, f * 0.7),
	]), band_col)
	ci.draw_polyline(_closed(hull), ink, line_w, true)
	# Cabin with a row of windows.
	var cabin: Rect2 = Rect2(c + Vector2(-f * 5.0, -f * 3.6), Vector2(f * 9.0, f * 2.0))
	ci.draw_style_box(_rounded_box(hull_col, maxi(1, int(f * 0.6)), maxi(1, int(f * 0.6)), 0, 0,
		ink, maxi(1, int(line_w))), cabin)
	var win_col: Color = Color(lamp_col.r, lamp_col.g, lamp_col.b, 0.95) if night else band_col.lightened(0.25)
	for k: int in 5:
		var wx: float = cabin.position.x + f * 1.0 + float(k) * f * 1.65
		ci.draw_rect(Rect2(Vector2(wx, cabin.position.y + f * 0.6), Vector2(f * 0.9, f * 0.8)), win_col, true)
	# Funnel.
	var funnel: Rect2 = Rect2(c + Vector2(-f * 0.4, -f * 5.6), Vector2(f * 1.6, f * 2.0))
	ci.draw_rect(funnel, _blanket(4, night).darkened(0.05), true)
	ci.draw_rect(Rect2(funnel.position, Vector2(funnel.size.x, f * 0.6)), Color(ink.r, ink.g, ink.b, 0.85), true)
	ci.draw_rect(funnel, ink, false, maxf(1.0, line_w * 0.8))
	if not night:
		var puff: Color = Color(1.0, 1.0, 1.0, 0.6)
		ci.draw_circle(funnel.position + Vector2(f * 1.6, -f * 1.0), f * 0.9, puff)
		ci.draw_circle(funnel.position + Vector2(f * 3.0, -f * 1.8), f * 0.7, Color(puff.r, puff.g, puff.b, 0.45))


# --- Balcony structure -------------------------------------------------------------------------------

static func _draw_tile_floor(ci: CanvasItem, w: float, h: float, floor_y: float, night: bool,
		ink: Color) -> void:
	var fcols: PackedColorArray = RoomThemeScript.floor_colors(ROOM_INDEX, night)
	var f_base: Color = fcols[0].lightened(0.04) if night else fcols[0]
	var f_alt: Color = fcols[1]
	var floor_w: float = maxf(w - 4.0, 2.0)
	var floor_h: float = maxf(h - floor_y - 2.0, 2.0)
	var corner_r: int = int(minf(22.0, minf(floor_w * 0.5, floor_h)))
	ci.draw_style_box(_rounded_box(f_base, 0, 0, corner_r, corner_r), Rect2(Vector2(2.0, floor_y), Vector2(floor_w, floor_h)))

	# Square tiles, each with a small four-petal cini motif.
	var rows: int = 2 if floor_h < 110.0 else 3
	var tile_h: float = floor_h / float(rows)
	var cols: int = maxi(6, int(round(floor_w / maxf(tile_h, 1.0))))
	var tile_w: float = floor_w / float(cols)
	var joint: Color = f_alt.darkened(0.02) if night else f_alt
	for row: int in range(1, rows):
		var ly: float = floor_y + float(row) * tile_h
		ci.draw_line(Vector2(4.0, ly), Vector2(w - 4.0, ly), joint, 1.2, true)
	for col: int in range(1, cols):
		var lx: float = 2.0 + float(col) * tile_w
		ci.draw_line(Vector2(lx, floor_y + 1.0), Vector2(lx, h - 3.0), joint, 1.2, true)
	var blue: Color = _blanket(3, night).darkened(0.10)
	var motif: Color = Color(blue.r, blue.g, blue.b, 0.20 if night else 0.32)
	var petal_r: Vector2 = Vector2(tile_h * 0.10, tile_h * 0.065)
	for row: int in rows:
		for col: int in cols:
			var tc: Vector2 = Vector2(2.0 + (float(col) + 0.5) * tile_w, floor_y + (float(row) + 0.5) * tile_h)
			for k: int in 4:
				var a: float = float(k) * PI * 0.5
				var pc: Vector2 = tc + Vector2(cos(a), sin(a)) * tile_h * 0.12
				ci.draw_colored_polygon(_rot_ellipse(pc, petal_r, a, 8), motif)
			ci.draw_circle(tc, tile_h * 0.05, Color(motif.r, motif.g, motif.b, motif.a * 1.2))
	ci.draw_line(Vector2(2.0, floor_y), Vector2(w - 2.0, floor_y), Color(ink.r, ink.g, ink.b, 0.22), 2.0, true)


static func _draw_house_wall(ci: CanvasItem, wall_x: float, floor_y: float, h: float, u: float, night: bool,
		bg_col: Color, grid_col: Color, lamp_col: Color, ink: Color) -> void:
	var ww: float = maxf(2.0, wall_x - 2.0)
	var wh: float = maxf(2.0, floor_y - 2.0)
	var top_r: int = int(minf(22.0, minf(ww * 0.5, wh)))
	var wall_col: Color = bg_col.lerp(grid_col, 0.45).lightened(0.03) if night else bg_col.lerp(_blanket(0, false), 0.10)
	ci.draw_style_box(_rounded_box(wall_col, top_r, 0, 0, 0), Rect2(Vector2(2.0, 2.0), Vector2(ww, wh)))
	# Corner edge of the house.
	ci.draw_line(Vector2(wall_x, 2.0), Vector2(wall_x, floor_y), Color(ink.r, ink.g, ink.b, 0.30), maxf(1.4, u * 0.45), true)
	var trim_h: float = maxf(2.0, u * 1.3)
	var trim_col: Color = grid_col.lightened(0.10) if night else grid_col.darkened(0.06)
	ci.draw_rect(Rect2(Vector2(2.0, floor_y - trim_h), Vector2(ww, trim_h)), Color(trim_col.r, trim_col.g, trim_col.b, 0.65), true)

	# Arched French door to the living room.
	var door_x0: float = 2.0 + ww * 0.16
	var door_w: float = ww * 0.62
	var door_top: float = maxf(h * 0.15, floor_y - u * 30.0)
	var door_r: Rect2 = Rect2(Vector2(door_x0, door_top), Vector2(door_w, maxf(2.0, floor_y - trim_h - door_top)))
	var frame_col: Color = _blanket(4, night).lerp(_blanket(0, night), 0.40).darkened(0.26 if night else 0.18)
	if night:
		frame_col = frame_col.darkened(0.25)
	var glass: Color = lamp_col.lerp(bg_col, 0.40) if night else _blanket(3, false).lightened(0.30)
	var arch_r: int = int(door_w * 0.5)
	var border_w: int = maxi(2, int(u * 1.1))
	ci.draw_style_box(_rounded_box(glass, arch_r, arch_r, 2, 2, frame_col, border_w), door_r)
	if night:
		_draw_glow(ci, door_r.get_center(), door_w * 0.9, lamp_col, 0.18)
	else:
		# A soft diagonal reflection on the glass.
		var shine: Color = Color(1.0, 1.0, 1.0, 0.40)
		ci.draw_line(door_r.position + Vector2(door_w * 0.18, door_r.size.y * 0.62),
			door_r.position + Vector2(door_w * 0.36, door_r.size.y * 0.40), shine, maxf(1.5, u * 0.7), true)
		ci.draw_line(door_r.position + Vector2(door_w * 0.62, door_r.size.y * 0.72),
			door_r.position + Vector2(door_w * 0.76, door_r.size.y * 0.55), shine, maxf(1.2, u * 0.5), true)
	# Sheer curtain gathered on one side.
	var cur_col: Color = Color(bg_col.r, bg_col.g, bg_col.b, 0.55) if not night \
		else Color(lamp_col.r, lamp_col.g, lamp_col.b, 0.22)
	var inset: float = float(border_w)
	var cur: PackedVector2Array = PackedVector2Array([
		door_r.position + Vector2(inset, door_w * 0.36),
		door_r.position + Vector2(door_w * 0.30, door_w * 0.20),
		door_r.position + Vector2(door_w * 0.18, door_r.size.y * 0.55),
		door_r.position + Vector2(door_w * 0.26, door_r.size.y - inset),
		door_r.position + Vector2(inset, door_r.size.y - inset),
	])
	ci.draw_colored_polygon(cur, cur_col)
	# Mullions, handle and the step.
	var mull_w: float = maxf(1.4, u * 0.8)
	var mid_x: float = door_r.position.x + door_w * 0.5
	ci.draw_line(Vector2(mid_x, door_r.position.y + door_w * 0.12), Vector2(mid_x, door_r.end.y), frame_col, mull_w, true)
	var bar_y: float = door_r.position.y + door_w * 0.5
	ci.draw_line(Vector2(door_r.position.x, bar_y), Vector2(door_r.end.x, bar_y), frame_col, mull_w, true)
	ci.draw_circle(Vector2(mid_x + u * 1.4, door_r.position.y + door_r.size.y * 0.66), maxf(1.3, u * 0.5),
		Color(ink.r, ink.g, ink.b, 0.75))
	ci.draw_style_box(_rounded_box(frame_col, 2, 2, 2, 2), Rect2(Vector2(door_x0 - u * 1.4, floor_y - trim_h - u * 0.6),
		Vector2(door_w + u * 2.8, u * 1.6)))


static func _draw_railing(ci: CanvasItem, x0: float, w: float, rail_top: float, floor_y: float, u: float,
		night: bool, ink: Color) -> void:
	var iron: Color = Color(ink.r, ink.g, ink.b, 0.50 if night else 0.62)
	var bar_w: float = maxf(1.1, u * 0.36)
	var x1: float = w - 2.0
	var mid_y: float = rail_top + u * 5.0
	var low_y: float = floor_y - u * 1.0
	var step: float = maxf(7.0, u * 4.0)
	var x: float = x0 + step
	var prev: float = x0
	while x < x1 - u * 0.5:
		ci.draw_line(Vector2(x, rail_top + u * 0.8), Vector2(x, floor_y), iron, bar_w, true)
		ci.draw_arc(Vector2((prev + x) * 0.5, (rail_top + mid_y) * 0.5 + u * 0.4), u * 0.95, 0.0, TAU, 12,
			iron, maxf(1.0, u * 0.3), true)
		prev = x
		x += step
	ci.draw_line(Vector2(x0, mid_y), Vector2(x1, mid_y), iron, bar_w, true)
	ci.draw_line(Vector2(x0, low_y), Vector2(x1, low_y), iron, bar_w, true)
	# Top hand rail.
	var rail_col: Color = _blanket(4, night).lerp(_blanket(0, night), 0.40).darkened(0.30 if night else 0.22)
	ci.draw_style_box(_rounded_box(rail_col, 2, 2, 2, 2, Color(ink.r, ink.g, ink.b, 0.55), 1),
		Rect2(Vector2(x0, rail_top - u * 0.4), Vector2(x1 - x0, u * 1.4)))


static func _draw_mosaic_lantern(ci: CanvasItem, x: float, cy: float, u: float, night: bool, lamp_col: Color,
		ink: Color) -> void:
	var line_w: float = maxf(1.3, u * 0.4)
	var brass: Color = _blanket(4, night).darkened(0.22 if night else 0.18)
	var chain_col: Color = Color(ink.r, ink.g, ink.b, 0.75)
	var r: Vector2 = Vector2(u * 3.6, u * 3.9)
	# Chain from the top edge.
	ci.draw_line(Vector2(x, 2.0), Vector2(x, cy - r.y - u * 1.4), chain_col, maxf(1.3, u * 0.42), true)
	var link_y: float = 2.0 + u * 1.4
	while link_y < cy - r.y - u * 2.0:
		ci.draw_arc(Vector2(x, link_y), u * 0.45, 0.0, TAU, 8, chain_col, maxf(1.0, u * 0.28), true)
		link_y += u * 2.2
	# Glass globe with coloured mosaic diamonds.
	var glass: Color = lamp_col if night else _blanket(4, false).lerp(_pcolor("bg", false), 0.35)
	var globe: PackedVector2Array = _ellipse(Vector2(x, cy), r, 28)
	ci.draw_colored_polygon(globe, glass)
	var mosaic_idx: Array[int] = [0, 3, 1, 5, 2]
	var rows: Array[float] = [-0.42, 0.0, 0.42]
	for ri: int in rows.size():
		var ry: float = cy + r.y * rows[ri]
		var span: float = r.x * (0.62 if ri != 1 else 0.86)
		var count: int = 3 if ri != 1 else 4
		for k: int in count:
			var t: float = (float(k) + 0.5) / float(count)
			var dc: Vector2 = Vector2(x - span + t * span * 2.0, ry)
			var gem: Color = _blanket(mosaic_idx[(k + ri * 2) % mosaic_idx.size()], night)
			if night:
				gem = gem.lerp(lamp_col, 0.35)
			var d: float = u * (0.85 if ri == 1 else 0.7)
			ci.draw_colored_polygon(PackedVector2Array([
				dc + Vector2(0.0, -d * 1.2), dc + Vector2(d, 0.0), dc + Vector2(0.0, d * 1.2), dc + Vector2(-d, 0.0),
			]), Color(gem.r, gem.g, gem.b, 0.92))
	ci.draw_polyline(_closed(globe), Color(ink.r, ink.g, ink.b, 0.55), line_w, true)
	# Brass cap, collar and the drop finial.
	var cap: PackedVector2Array = _half_disc(Vector2(x, cy - r.y + u * 0.6), u * 2.2, 10)
	ci.draw_colored_polygon(cap, brass)
	ci.draw_polyline(cap, ink, maxf(1.0, line_w * 0.8), true)
	ci.draw_style_box(_rounded_box(brass, 1, 1, 1, 1), Rect2(Vector2(x - u * 1.6, cy + r.y - u * 0.7), Vector2(u * 3.2, u * 1.0)))
	ci.draw_colored_polygon(PackedVector2Array([
		Vector2(x - u * 1.0, cy + r.y + u * 0.3), Vector2(x + u * 1.0, cy + r.y + u * 0.3),
		Vector2(x, cy + r.y + u * 2.6),
	]), brass)
	ci.draw_circle(Vector2(x, cy + r.y + u * 2.9), u * 0.45, brass)
	if not night:
		ci.draw_circle(Vector2(x - r.x * 0.45, cy - r.y * 0.35), u * 0.7, Color(1.0, 1.0, 1.0, 0.55))


# --- Stage pieces --------------------------------------------------------------------------------------

static func _draw_kilim(ci: CanvasItem, center: Vector2, half: Vector2, u: float, night: bool, bg_col: Color,
		ink: Color) -> void:
	var red: Color = _blanket(0, night).darkened(0.16 if night else 0.10)
	var field: Color = red.lightened(0.10)
	var gold: Color = _blanket(4, night).darkened(0.04)
	var blue: Color = _blanket(3, night).darkened(0.12)
	var cream: Color = bg_col.lightened(0.3) if not night else _pcolor("text", true).darkened(0.18)
	var r: Rect2 = Rect2(center - half, half * 2.0)

	var fringe_col: Color = Color(ink.r, ink.g, ink.b, 0.42)
	var fringe_len: float = u * 1.3
	for i: int in 5:
		var fy: float = r.position.y + r.size.y * (0.14 + float(i) * 0.18)
		ci.draw_line(Vector2(r.position.x - fringe_len, fy), Vector2(r.position.x + 1.0, fy), fringe_col, maxf(1.1, u * 0.32), true)
		ci.draw_line(Vector2(r.end.x - 1.0, fy), Vector2(r.end.x + fringe_len, fy), fringe_col, maxf(1.1, u * 0.32), true)
	ci.draw_style_box(_rounded_box(red, 3, 3, 3, 3, red.darkened(0.2), maxi(1, int(u * 0.35))), r)
	var inner: Rect2 = r.grow(-maxf(2.0, u * 1.1))
	if inner.size.x > 4.0 and inner.size.y > 4.0:
		ci.draw_rect(inner, field, true)
		ci.draw_rect(inner, gold, false, maxf(1.2, u * 0.45))
	# Diamond (göz) motifs along the middle.
	var cy: float = center.y
	var count: int = 5
	var span: float = half.x * 0.78
	for k: int in count:
		var dx: float = center.x - span + span * 2.0 * float(k) / float(count - 1)
		var dh: float = half.y * 0.62
		var dw: float = minf(u * 2.6, half.x * 0.16)
		var outer: Color = gold if k % 2 == 0 else blue
		ci.draw_colored_polygon(PackedVector2Array([
			Vector2(dx, cy - dh), Vector2(dx + dw, cy), Vector2(dx, cy + dh), Vector2(dx - dw, cy),
		]), outer)
		ci.draw_colored_polygon(PackedVector2Array([
			Vector2(dx, cy - dh * 0.45), Vector2(dx + dw * 0.45, cy), Vector2(dx, cy + dh * 0.45), Vector2(dx - dw * 0.45, cy),
		]), cream)


static func _draw_nazar(ci: CanvasItem, c: Vector2, u: float, night: bool, bg_col: Color, ink: Color) -> void:
	var string_col: Color = Color(ink.r, ink.g, ink.b, 0.55)
	ci.draw_line(c + Vector2(0.0, -u * 3.4), c + Vector2(0.0, -u * 1.7), string_col, maxf(1.0, u * 0.28), true)
	ci.draw_circle(c + Vector2(0.0, -u * 3.6), u * 0.35, string_col)
	var deep: Color = _blanket(3, night)
	deep = Color.from_hsv(deep.h, clampf(deep.s * 2.2, 0.5, 0.85), deep.v * (0.62 if night else 0.68), 1.0)
	var white: Color = bg_col.lightened(0.5) if not night else _pcolor("text", true)
	ci.draw_circle(c, u * 1.75, deep)
	ci.draw_circle(c, u * 1.15, white)
	ci.draw_circle(c, u * 0.78, _blanket(3, night).lightened(0.10))
	ci.draw_circle(c, u * 0.38, Color(_pcolor("text", false).r, _pcolor("text", false).g, _pcolor("text", false).b, 0.85))
	ci.draw_arc(c, u * 1.75, 0.0, TAU, 16, Color(ink.r, ink.g, ink.b, 0.45), maxf(1.0, u * 0.28), true)
	# Little tassel drop.
	ci.draw_line(c + Vector2(0.0, u * 1.75), c + Vector2(0.0, u * 3.0), string_col, maxf(1.0, u * 0.28), true)
	ci.draw_circle(c + Vector2(0.0, u * 3.2), u * 0.42, deep)


static func _geranium_color(night: bool) -> Color:
	var red: Color = _pcolor("warning", night).lerp(_blanket(5, night), 0.18)
	return red.darkened(0.06) if night else red


static func _draw_geranium_cluster(ci: CanvasItem, c: Vector2, r: float, red: Color) -> void:
	var offs: Array[Vector2] = [
		Vector2(0.0, 0.0), Vector2(-0.62, 0.2), Vector2(0.62, 0.22), Vector2(-0.3, -0.52), Vector2(0.34, -0.5),
	]
	for o: Vector2 in offs:
		ci.draw_circle(c + o * r, r * 0.52, red)
	ci.draw_circle(c + Vector2(-r * 0.2, -r * 0.2), r * 0.2, red.lightened(0.30))


static func _draw_rail_planter(ci: CanvasItem, c: Vector2, u: float, night: bool, ink: Color) -> void:
	var line_w: float = maxf(1.2, u * 0.36)
	var leaf: Color = _pcolor("positive", night)
	var red: Color = _geranium_color(night)
	var box_w: float = u * 12.0
	var box_h: float = u * 3.2
	var top_y: float = c.y - u * 1.6
	# Leaves and flower clusters above the box.
	var leaf_xs: Array[float] = [-4.4, -2.0, 0.4, 2.8, 4.6]
	for i: int in leaf_xs.size():
		var lc: Vector2 = Vector2(c.x + u * leaf_xs[i], top_y - u * (1.0 if i % 2 == 0 else 1.6))
		ci.draw_colored_polygon(_ellipse(lc, Vector2(u * 1.6, u * 1.2), 12), leaf if i % 2 == 0 else leaf.darkened(0.12))
	var flower_xs: Array[Vector2] = [Vector2(-3.2, -3.2), Vector2(0.6, -3.9), Vector2(3.8, -3.0)]
	for fp: Vector2 in flower_xs:
		ci.draw_line(Vector2(c.x + u * fp.x, top_y - u * 0.6), Vector2(c.x + u * fp.x, top_y + u * fp.y + u * 0.8),
			leaf.darkened(0.2), maxf(1.0, u * 0.3), true)
		_draw_geranium_cluster(ci, Vector2(c.x + u * fp.x, top_y + u * fp.y), u * 1.35, red)
	# Terracotta box hooked over the rail.
	var pot_col: Color = _blanket(0, night).darkened(0.20)
	ci.draw_style_box(_rounded_box(pot_col, 1, 1, maxi(2, int(u * 0.8)), maxi(2, int(u * 0.8)),
		Color(ink.r, ink.g, ink.b, 0.55), maxi(1, int(line_w))), Rect2(Vector2(c.x - box_w * 0.5, top_y), Vector2(box_w, box_h)))
	ci.draw_line(Vector2(c.x - box_w * 0.5 + u * 0.8, top_y + box_h * 0.45), Vector2(c.x + box_w * 0.5 - u * 0.8, top_y + box_h * 0.45),
		pot_col.darkened(0.14), maxf(1.0, u * 0.34), true)


static func _draw_geranium_pot(ci: CanvasItem, base: Vector2, u: float, night: bool, ink: Color) -> void:
	var leaf: Color = _pcolor("positive", night)
	var red: Color = _geranium_color(night)
	var pot_h: float = u * 4.4
	var top_y: float = base.y - pot_h
	var leaves: Array[Vector2] = [Vector2(-2.2, -1.4), Vector2(0.0, -2.2), Vector2(2.2, -1.3), Vector2(-1.0, -3.4), Vector2(1.3, -3.3)]
	for i: int in leaves.size():
		ci.draw_colored_polygon(_ellipse(Vector2(base.x, top_y) + leaves[i] * u, Vector2(u * 1.7, u * 1.3), 12),
			leaf if i % 2 == 0 else leaf.darkened(0.12))
	_draw_geranium_cluster(ci, Vector2(base.x - u * 1.4, top_y - u * 5.0), u * 1.45, red)
	_draw_geranium_cluster(ci, Vector2(base.x + u * 1.7, top_y - u * 4.3), u * 1.25, red)
	var pot_col: Color = _blanket(0, night).darkened(0.16)
	var pot: PackedVector2Array = PackedVector2Array([
		Vector2(base.x - u * 2.7, top_y), Vector2(base.x + u * 2.7, top_y),
		Vector2(base.x + u * 2.0, base.y), Vector2(base.x - u * 2.0, base.y),
	])
	ci.draw_colored_polygon(pot, pot_col)
	ci.draw_polyline(_closed(pot), Color(ink.r, ink.g, ink.b, 0.50), maxf(1.2, u * 0.36), true)
	ci.draw_line(Vector2(base.x - u * 3.0, top_y), Vector2(base.x + u * 3.0, top_y), pot_col.darkened(0.14), maxf(1.5, u * 0.6), true)


static func _draw_stool(ci: CanvasItem, seat_c: Vector2, leg_bot: float, u: float, night: bool, ink: Color) -> void:
	var wood: Color = _blanket(4, night).lerp(_blanket(0, night), 0.45).darkened(0.30 if night else 0.22)
	var straw: Color = _blanket(4, night).darkened(0.08 if night else 0.04)
	var border_col: Color = Color(ink.r, ink.g, ink.b, 0.62)
	var line_w: float = maxf(1.2, u * 0.38)
	var hw: float = u * 3.6
	var leg_w: float = maxf(1.8, u * 0.9)
	var lxs: Array[float] = [seat_c.x - hw + u * 0.4, seat_c.x + hw - u * 0.4 - leg_w]
	for lx: float in lxs:
		var lr: Rect2 = Rect2(Vector2(lx, seat_c.y), Vector2(leg_w, maxf(1.0, leg_bot - seat_c.y)))
		ci.draw_rect(lr, wood, true)
		ci.draw_rect(lr, border_col, false, line_w * 0.8)
	ci.draw_line(Vector2(lxs[0] + leg_w, leg_bot - u * 2.0), Vector2(lxs[1], leg_bot - u * 2.0), wood.darkened(0.08), maxf(1.2, u * 0.5), true)
	var seat: Rect2 = Rect2(Vector2(seat_c.x - hw, seat_c.y - u * 0.4), Vector2(hw * 2.0, u * 1.8))
	ci.draw_style_box(_rounded_box(straw, 2, 2, 2, 2, border_col, maxi(1, int(line_w))), seat)
	var weave: Color = straw.darkened(0.22)
	var k: float = seat.position.x + u * 0.9
	while k < seat.end.x - u * 0.5:
		ci.draw_line(Vector2(k, seat.position.y + u * 0.3), Vector2(k + u * 0.6, seat.end.y - u * 0.3), weave, maxf(1.0, u * 0.26), true)
		k += u * 1.2


static func _draw_simit_plate(ci: CanvasItem, c: Vector2, u: float, night: bool, bg_col: Color, ink: Color) -> void:
	var plate_col: Color = bg_col.lightened(0.5) if not night else _pcolor("text", true).darkened(0.18)
	var plate: PackedVector2Array = _ellipse(c + Vector2(0.0, -u * 0.5), Vector2(u * 3.3, u * 0.8), 18)
	ci.draw_colored_polygon(plate, plate_col)
	ci.draw_polyline(_closed(plate), Color(ink.r, ink.g, ink.b, 0.45), maxf(1.0, u * 0.3), true)
	var crust: Color = _blanket(0, night).lerp(_blanket(4, night), 0.35).darkened(0.30 if night else 0.24)
	var ring_c: Vector2 = c + Vector2(0.0, -u * 1.6)
	var outer: PackedVector2Array = _ellipse(ring_c, Vector2(u * 2.7, u * 1.35), 22)
	ci.draw_colored_polygon(outer, crust)
	ci.draw_colored_polygon(_ellipse(ring_c + Vector2(0.0, -u * 0.12), Vector2(u * 1.1, u * 0.42), 14), plate_col.darkened(0.05))
	ci.draw_polyline(_closed(outer), Color(ink.r, ink.g, ink.b, 0.55), maxf(1.0, u * 0.32), true)
	var seed_col: Color = _blanket(4, night).lightened(0.25)
	var seeds: Array[Vector2] = [
		Vector2(-1.9, -0.3), Vector2(-1.4, 0.6), Vector2(-0.4, 0.85), Vector2(0.7, 0.8), Vector2(1.7, 0.4),
		Vector2(2.0, -0.4), Vector2(1.1, -0.95), Vector2(-0.9, -0.95),
	]
	for sd: Vector2 in seeds:
		ci.draw_circle(ring_c + sd * u, maxf(0.7, u * 0.2), seed_col)


static func _draw_tea_table(ci: CanvasItem, cx: float, top_y: float, leg_bot: float, unit: float, night: bool,
		bg_col: Color, lamp_col: Color, ink: Color) -> void:
	var u: float = unit * 1.05
	var wood: Color = _blanket(0, night).lerp(_blanket(4, night), 0.50).darkened(0.26 if night else 0.18)
	var border_col: Color = Color(ink.r, ink.g, ink.b, 0.65)
	var line_w: float = maxf(1.3, u * 0.4)
	var tw: float = u * 16.0
	var x0: float = cx - tw * 0.5
	var leg_w: float = maxf(2.0, u * 1.2)
	# Two slightly splayed legs and a stretcher.
	var leg_l: PackedVector2Array = PackedVector2Array([
		Vector2(x0 + u * 2.2, top_y + u * 1.6), Vector2(x0 + u * 2.2 + leg_w, top_y + u * 1.6),
		Vector2(x0 + u * 1.6 + leg_w, leg_bot), Vector2(x0 + u * 1.6, leg_bot),
	])
	var leg_r: PackedVector2Array = PackedVector2Array([
		Vector2(x0 + tw - u * 2.2 - leg_w, top_y + u * 1.6), Vector2(x0 + tw - u * 2.2, top_y + u * 1.6),
		Vector2(x0 + tw - u * 1.6, leg_bot), Vector2(x0 + tw - u * 1.6 - leg_w, leg_bot),
	])
	var legs: Array[PackedVector2Array] = [leg_l, leg_r]
	for leg: PackedVector2Array in legs:
		ci.draw_colored_polygon(leg, wood.darkened(0.06))
		ci.draw_polyline(_closed(leg), border_col, line_w * 0.8, true)
	ci.draw_line(Vector2(x0 + u * 2.8, leg_bot - u * 2.2), Vector2(x0 + tw - u * 2.8, leg_bot - u * 2.2),
		wood.darkened(0.10), maxf(1.3, u * 0.55), true)
	ci.draw_style_box(_rounded_box(wood, 3, 3, 3, 3, border_col, maxi(1, int(line_w))),
		Rect2(Vector2(x0, top_y), Vector2(tw, u * 1.8)))

	# Brass tray.
	var brass: Color = _blanket(4, night).darkened(0.20 if night else 0.14)
	var tray: PackedVector2Array = _ellipse(Vector2(cx, top_y - u * 0.1), Vector2(u * 7.4, u * 0.85), 24)
	ci.draw_colored_polygon(tray, brass)
	ci.draw_polyline(_closed(tray), Color(ink.r, ink.g, ink.b, 0.55), maxf(1.0, u * 0.32), true)

	# Double teapot (çaydanlık): a kettle with the small brewing pot on top.
	var kb: Vector2 = Vector2(cx - u * 3.4, top_y - u * 0.5)
	var copper: Color = _blanket(0, night).darkened(0.12)
	var porcelain: Color = bg_col.lightened(0.5) if not night else _pcolor("text", true).darkened(0.14)
	var band: Color = _blanket(3, night).darkened(0.12)
	var body: PackedVector2Array = PackedVector2Array()
	for i: int in 15:
		var a: float = PI + PI * float(i) / 14.0
		body.append(kb + Vector2(cos(a) * u * 3.0, sin(a) * u * 3.0))
	ci.draw_line(kb + Vector2(u * 2.2, -u * 1.6), kb + Vector2(u * 4.0, -u * 3.0), ink, maxf(1.4, u * 0.6), true)
	ci.draw_colored_polygon(body, copper)
	ci.draw_polyline(_closed(body), ink, line_w, true)
	var pot_c: Vector2 = kb + Vector2(0.0, -u * 3.0)
	var pot: PackedVector2Array = PackedVector2Array()
	for i: int in 13:
		var a: float = PI + PI * float(i) / 12.0
		pot.append(pot_c + Vector2(cos(a) * u * 1.9, sin(a) * u * 2.1))
	ci.draw_line(pot_c + Vector2(-u * 1.5, -u * 1.0), pot_c + Vector2(-u * 2.9, -u * 2.0), ink, maxf(1.2, u * 0.45), true)
	ci.draw_colored_polygon(pot, porcelain)
	ci.draw_line(pot_c + Vector2(-u * 1.75, -u * 0.8), pot_c + Vector2(u * 1.75, -u * 0.8), band, maxf(1.2, u * 0.5), true)
	ci.draw_polyline(_closed(pot), ink, line_w * 0.9, true)
	ci.draw_circle(pot_c + Vector2(0.0, -u * 2.4), u * 0.5, porcelain.darkened(0.12))
	ci.draw_arc(kb + Vector2(-u * 1.0, -u * 1.4), u * 0.6, PI * 1.1, PI * 1.6, 6, Color(1.0, 1.0, 1.0, 0.35 if not night else 0.18),
		maxf(1.0, u * 0.32), true)

	# Two tulip tea glasses on little saucers.
	var tea: Color = Color.from_hsv(_blanket(0, false).h, 0.78, 0.66 if not night else 0.56, 1.0)
	var glass_xs: Array[float] = [cx + u * 1.6, cx + u * 4.6]
	for gx: float in glass_xs:
		var gb: Vector2 = Vector2(gx, top_y - u * 0.5)
		ci.draw_colored_polygon(_ellipse(gb + Vector2(0.0, u * 0.1), Vector2(u * 1.4, u * 0.38), 12), porcelain.darkened(0.04))
		var glass_pts: PackedVector2Array = PackedVector2Array([
			gb + Vector2(-u * 0.75, 0.0), gb + Vector2(u * 0.75, 0.0),
			gb + Vector2(u * 0.45, -u * 1.3), gb + Vector2(u * 0.85, -u * 2.9),
			gb + Vector2(-u * 0.85, -u * 2.9), gb + Vector2(-u * 0.45, -u * 1.3),
		])
		ci.draw_colored_polygon(glass_pts, Color(1.0, 1.0, 1.0, 0.45 if not night else 0.25))
		var tea_pts: PackedVector2Array = PackedVector2Array([
			gb + Vector2(-u * 0.7, -u * 0.1), gb + Vector2(u * 0.7, -u * 0.1),
			gb + Vector2(u * 0.45, -u * 1.3), gb + Vector2(u * 0.76, -u * 2.4),
			gb + Vector2(-u * 0.76, -u * 2.4), gb + Vector2(-u * 0.45, -u * 1.3),
		])
		ci.draw_colored_polygon(tea_pts, tea)
		ci.draw_polyline(_closed(glass_pts), Color(ink.r, ink.g, ink.b, 0.60), maxf(1.0, u * 0.3), true)
		# A thin wisp of steam.
		var mist: Color = _blanket(3, false).lerp(bg_col, 0.3)
		var steam: Color = Color(lamp_col.r, lamp_col.g, lamp_col.b, 0.32) if night else Color(mist.r, mist.g, mist.b, 0.6)
		var wisp: PackedVector2Array = PackedVector2Array()
		for i: int in 7:
			var t: float = float(i) / 6.0
			wisp.append(gb + Vector2(sin(t * TAU * 0.8) * u * 0.5, -u * 3.4 - t * u * 3.2))
		ci.draw_polyline(wisp, steam, maxf(1.0, u * 0.36), true)


static func _draw_van_bed_and_toy(ci: CanvasItem, center: Vector2, u: float, night: bool, bg_col: Color,
		text_col: Color, ink: Color, cat_ink: Color) -> void:
	var line_w: float = maxf(1.4, u * 0.42)

	# Yarn ball toy.
	var yarn_col: Color = _blanket(1, night)
	var yc: Vector2 = center + Vector2(-u * 11.4, u * 2.4)
	ci.draw_circle(yc, u * 2.3, yarn_col)
	ci.draw_arc(yc, u * 1.5, -0.5, 2.2, 10, yarn_col.darkened(0.22), maxf(1.2, u * 0.36), true)
	ci.draw_arc(yc, u * 1.9, 2.5, 4.7, 10, yarn_col.darkened(0.22), maxf(1.2, u * 0.36), true)
	ci.draw_polyline(PackedVector2Array([
		yc + Vector2(u * 2.0, u * 1.0), yc + Vector2(u * 4.2, u * 2.0), yc + Vector2(u * 6.4, u * 1.2),
	]), yarn_col.darkened(0.16), maxf(1.2, u * 0.36), true)

	# Round cushion bed.
	var bed_col: Color = _blanket(2, night).darkened(0.10 if night else 0.0)
	var outer: PackedVector2Array = _ellipse(center, Vector2(u * 9.4, u * 4.4), 32)
	ci.draw_colored_polygon(outer, bed_col)
	ci.draw_polyline(_closed(outer), Color(ink.r, ink.g, ink.b, 0.50), line_w, true)
	ci.draw_colored_polygon(_ellipse(center + Vector2(0.0, -u * 0.3), Vector2(u * 7.4, u * 3.1), 28),
		bed_col.lightened(0.22 if not night else 0.10))

	# Van Kedisi: snow-white, auburn head patches and tail, one blue and one amber eye.
	var fur: Color = bg_col.lightened(0.6) if not night else text_col.darkened(0.04)
	var auburn: Color = _blanket(0, night)
	auburn = Color.from_hsv(auburn.h, clampf(auburn.s * 1.6, 0.45, 0.75), auburn.v * (0.70 if night else 0.80), 1.0)
	var c: Vector2 = center + Vector2(u * 0.8, -u * 1.1)
	var body: PackedVector2Array = _ellipse(c, Vector2(u * 6.4, u * 3.6), 30)
	ci.draw_colored_polygon(body, fur)
	ci.draw_polyline(_closed(body), cat_ink, line_w, true)

	# Auburn ringed tail wrapped around the front.
	var tail: PackedVector2Array = PackedVector2Array()
	for i: int in 13:
		var a: float = lerpf(-0.35, 2.05, float(i) / 12.0)
		tail.append(c + Vector2(cos(a) * u * 5.6, sin(a) * u * 2.7))
	ci.draw_polyline(tail, auburn, u * 1.4, true)
	var ring_idxs: Array[int] = [3, 6, 9]
	for idx: int in ring_idxs:
		ci.draw_circle(tail[idx], u * 0.55, auburn.darkened(0.22))

	var head_c: Vector2 = c + Vector2(-u * 4.8, -u * 1.1)
	var ear_l: PackedVector2Array = PackedVector2Array([
		head_c + Vector2(-u * 2.9, -u * 0.9), head_c + Vector2(-u * 2.3, -u * 4.1), head_c + Vector2(-u * 0.5, -u * 2.3),
	])
	var ear_r: PackedVector2Array = PackedVector2Array([
		head_c + Vector2(u * 0.4, -u * 2.5), head_c + Vector2(u * 2.0, -u * 4.1), head_c + Vector2(u * 2.7, -u * 1.1),
	])
	var ear_in: Color = _blanket(5, night).lightened(0.12)
	var ears: Array[PackedVector2Array] = [ear_l, ear_r]
	for ear: PackedVector2Array in ears:
		ci.draw_colored_polygon(ear, fur)
		var mid: Vector2 = (ear[0] + ear[1] + ear[2]) / 3.0
		ci.draw_colored_polygon(PackedVector2Array([
			ear[0].lerp(mid, 0.45), ear[1].lerp(mid, 0.35), ear[2].lerp(mid, 0.45),
		]), ear_in)
		ci.draw_polyline(_closed(ear), cat_ink, line_w, true)

	var hr: Vector2 = Vector2(u * 3.3, u * 2.8)
	var head: PackedVector2Array = _ellipse(head_c, hr, 26)
	ci.draw_colored_polygon(head, fur)
	# Two auburn patches on top of the head with a white blaze between them.
	var sides: Array[float] = [-1.0, 1.0]
	for s: float in sides:
		var patch: PackedVector2Array = PackedVector2Array()
		var a0: float = PI + 0.30 if s < 0.0 else TAU - 0.30
		var a1: float = PI + 1.36 if s < 0.0 else TAU - 1.36
		for i: int in 7:
			var a: float = lerpf(a0, a1, float(i) / 6.0)
			patch.append(head_c + Vector2(cos(a) * hr.x * 0.97, sin(a) * hr.y * 0.97))
		patch.append(head_c + Vector2(s * u * 0.5, -u * 1.0))
		patch.append(head_c + Vector2(s * u * 2.3, -u * 0.9))
		ci.draw_colored_polygon(patch, auburn)
	ci.draw_polyline(_closed(head), cat_ink, line_w, true)

	var blue_eye: Color = _blanket(3, night)
	blue_eye = Color.from_hsv(blue_eye.h, clampf(blue_eye.s * 2.0, 0.5, 0.8), clampf(blue_eye.v * 0.9, 0.6, 0.92), 1.0)
	var amber_eye: Color = _blanket(4, night)
	amber_eye = Color.from_hsv(lerpf(amber_eye.h, 0.09, 0.5), clampf(amber_eye.s * 2.2, 0.6, 0.85), clampf(amber_eye.v * 0.92, 0.6, 0.92), 1.0)
	_draw_sleepy_eye(ci, head_c + Vector2(-u * 1.25, u * 0.15), u * 0.85, blue_eye, fur, cat_ink, line_w)
	_draw_sleepy_eye(ci, head_c + Vector2(u * 1.25, u * 0.15), u * 0.85, amber_eye, fur, cat_ink, line_w)
	var blush: Color = _blanket(5, night)
	ci.draw_circle(head_c + Vector2(0.0, u * 0.95), u * 0.36, blush.darkened(0.16))
	ci.draw_circle(head_c + Vector2(-u * 2.0, u * 1.2), u * 0.58, Color(blush.r, blush.g, blush.b, 0.62))
	ci.draw_circle(head_c + Vector2(u * 2.0, u * 1.2), u * 0.58, Color(blush.r, blush.g, blush.b, 0.62))
	_draw_sleep_zs(ci, head_c + Vector2(u * 2.9, -u * 4.8), u, ink, line_w)


static func _draw_minder_bed(ci: CanvasItem, center: Vector2, u: float, night: bool, bg_col: Color,
		text_col: Color, ink: Color, cat_ink: Color) -> void:
	var line_w: float = maxf(1.4, u * 0.42)
	var cushion: Color = _blanket(0, night).darkened(0.04 if night else 0.0)
	var back_col: Color = _blanket(3, night).darkened(0.06)
	var gold: Color = _blanket(4, night).darkened(0.06)
	var cream: Color = bg_col.lightened(0.3) if not night else text_col.darkened(0.16)

	# Back cushion (yastık) leaning on the railing.
	var back_r: Rect2 = Rect2(center + Vector2(-u * 9.6, -u * 9.0), Vector2(u * 19.2, u * 6.4))
	ci.draw_style_box(_rounded_box(back_col, maxi(3, int(u * 2.2)), maxi(3, int(u * 2.2)), maxi(3, int(u * 1.6)),
		maxi(3, int(u * 1.6)), ink, maxi(1, int(line_w))), back_r)
	ci.draw_line(Vector2(back_r.position.x + u * 1.8, back_r.get_center().y), Vector2(back_r.end.x - u * 1.8, back_r.get_center().y),
		Color(cream.r, cream.g, cream.b, 0.7), maxf(1.2, u * 0.5), true)

	# Big flat floor cushion with a woven zigzag band and corner tassels.
	var seat_r: Rect2 = Rect2(center + Vector2(-u * 12.0, -u * 3.4), Vector2(u * 24.0, u * 5.2))
	var tassel_col: Color = gold.darkened(0.10)
	var tassels: Array[Vector2] = [seat_r.position + Vector2(u * 0.6, seat_r.size.y - u * 0.6), seat_r.end - Vector2(u * 0.6, u * 0.6)]
	for ti: int in tassels.size():
		var tp: Vector2 = tassels[ti]
		var out_dir: Vector2 = Vector2(-1.0 if ti == 0 else 1.0, 0.7)
		ci.draw_line(tp, tp + out_dir * u * 1.6, tassel_col, maxf(1.4, u * 0.6), true)
		ci.draw_circle(tp + out_dir * u * 1.9, u * 0.6, tassel_col)
	ci.draw_style_box(_rounded_box(cushion, maxi(3, int(u * 1.8)), maxi(3, int(u * 1.8)), maxi(3, int(u * 1.8)),
		maxi(3, int(u * 1.8)), ink, maxi(1, int(line_w))), seat_r)
	var zig: PackedVector2Array = PackedVector2Array()
	var band_y: float = seat_r.position.y + seat_r.size.y * 0.62
	var n: int = 14
	for i: int in n + 1:
		var t: float = float(i) / float(n)
		zig.append(Vector2(seat_r.position.x + u * 1.6 + t * (seat_r.size.x - u * 3.2), band_y + (u * 0.7 if i % 2 == 0 else -u * 0.7)))
	ci.draw_polyline(zig, gold, maxf(1.3, u * 0.5), true)
	ci.draw_line(Vector2(seat_r.position.x + u * 1.6, band_y - u * 1.5), Vector2(seat_r.end.x - u * 1.6, band_y - u * 1.5),
		Color(cream.r, cream.g, cream.b, 0.7), maxf(1.0, u * 0.36), true)

	# A soft grey tabby curled up on the cushion.
	var fur: Color = _blanket(2, night).lerp(_pcolor("grid", false), 0.45).darkened(0.12 if night else 0.06)
	var stripe: Color = fur.darkened(0.25)
	var c: Vector2 = center + Vector2(u * 2.0, -u * 5.0)
	var body: PackedVector2Array = _ellipse(c, Vector2(u * 5.4, u * 2.9), 28)
	ci.draw_colored_polygon(body, fur)
	var stripe_xs: Array[float] = [-u * 1.2, u * 0.8, u * 2.7]
	for sx: float in stripe_xs:
		ci.draw_polyline(PackedVector2Array([
			c + Vector2(sx - u * 0.3, -u * 2.6), c + Vector2(sx + u * 0.2, -u * 1.3), c + Vector2(sx - u * 0.1, -u * 0.2),
		]), stripe, maxf(1.3, u * 0.58), true)
	ci.draw_polyline(_closed(body), cat_ink, line_w, true)
	var tail: PackedVector2Array = PackedVector2Array()
	for i: int in 11:
		var a: float = lerpf(-0.3, 2.0, float(i) / 10.0)
		tail.append(c + Vector2(cos(a) * u * 4.8, sin(a) * u * 2.2))
	ci.draw_polyline(tail, fur.darkened(0.12), u * 1.2, true)
	var head_c: Vector2 = c + Vector2(-u * 4.2, -u * 0.8)
	var ear_l: PackedVector2Array = PackedVector2Array([
		head_c + Vector2(-u * 2.5, -u * 0.7), head_c + Vector2(-u * 2.0, -u * 3.5), head_c + Vector2(-u * 0.4, -u * 2.0),
	])
	var ear_r: PackedVector2Array = PackedVector2Array([
		head_c + Vector2(u * 0.3, -u * 2.1), head_c + Vector2(u * 1.8, -u * 3.5), head_c + Vector2(u * 2.4, -u * 0.8),
	])
	var ears: Array[PackedVector2Array] = [ear_l, ear_r]
	for ear: PackedVector2Array in ears:
		ci.draw_colored_polygon(ear, fur)
		ci.draw_polyline(_closed(ear), cat_ink, line_w, true)
	var head: PackedVector2Array = _ellipse(head_c, Vector2(u * 2.8, u * 2.4), 24)
	ci.draw_colored_polygon(head, fur)
	var fh_xs: Array[float] = [-u * 0.7, 0.0, u * 0.7]
	for fx: float in fh_xs:
		ci.draw_line(head_c + Vector2(fx, -u * 2.1), head_c + Vector2(fx * 0.8, -u * 1.1), stripe, maxf(1.1, u * 0.36), true)
	ci.draw_polyline(_closed(head), cat_ink, line_w, true)
	ci.draw_arc(head_c + Vector2(-u * 1.0, u * 0.1), u * 0.68, 0.2, PI - 0.2, 8, cat_ink, line_w, true)
	ci.draw_arc(head_c + Vector2(u * 1.0, u * 0.1), u * 0.68, 0.2, PI - 0.2, 8, cat_ink, line_w, true)
	var blush: Color = _blanket(5, night)
	ci.draw_circle(head_c + Vector2(-u * 1.6, u * 1.0), u * 0.52, Color(blush.r, blush.g, blush.b, 0.65))
	ci.draw_circle(head_c + Vector2(u * 1.6, u * 1.0), u * 0.52, Color(blush.r, blush.g, blush.b, 0.65))
	_draw_sleep_zs(ci, head_c + Vector2(u * 2.4, -u * 4.0), u * 0.85, ink, line_w)


# --- Shared helpers (same as the other room vignettes) ---------------------------------------------------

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
	# Drooping eyelid over the upper half of the eye.
	var lid: PackedVector2Array = PackedVector2Array()
	var segs: int = 10
	for i: int in range(segs + 1):
		var a: float = lerpf(PI + 0.08, TAU - 0.08, float(i) / float(segs))
		lid.append(center + Vector2(cos(a) * (r * 1.12), sin(a) * (r * 1.12)))
	ci.draw_colored_polygon(lid, lid_col)
	ci.draw_polyline(PackedVector2Array([
		center + Vector2(-r * 1.06, -r * 0.08), center + Vector2(0.0, r * 0.05), center + Vector2(r * 1.06, -r * 0.08),
	]), line_col, line_w * 0.92, true)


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


static func _half_disc(center: Vector2, r: float, segments: int) -> PackedVector2Array:
	var pts: PackedVector2Array = PackedVector2Array()
	for i: int in segments + 1:
		var a: float = PI + PI * float(i) / float(segments)
		pts.append(center + Vector2(cos(a) * r, sin(a) * r))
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


static func _rot_ellipse(center: Vector2, radius: Vector2, angle: float, segments: int) -> PackedVector2Array:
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


## Palette colour for the requested theme (the live Palette when it matches, else its constants).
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
