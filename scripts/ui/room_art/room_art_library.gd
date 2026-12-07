class_name RoomArtLibrary
extends RefCounted

## Day 16 (design 8.2 / EK A room 3): Library main menu vignette.
## Burgundy carpet, arched rain-streaked window, reading floor lamp (stage 1),
## woven rug (10), tall bookcase and wingback reading chair (20), potted fern,
## windowsill books/teacup and framed print (30), cat bed, yarn toy and napping
## Profesör (grey Scottish Fold with round glasses, 40), reading-armchair bed
## and warm string lights (50). Drawn with Palette and RoomTheme colours only.

const PaletteScript = preload("res://scripts/autoload/palette.gd")
const ROOM_INDEX: int = 2

static var _glow_gradient: Gradient = null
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

	var lamp_x: float = w * 0.89
	var shade_y: float = h * 0.33
	var case_x: float = w * 0.045
	var case_w: float = minf(w * 0.22, u * 22.0)
	var chair_x: float = w * 0.74
	var win_cx: float = w * 0.47
	var win_w: float = minf(w * 0.24, u * 25.0)
	var win_r: Rect2 = Rect2(Vector2(win_cx - win_w * 0.5, h * 0.13), Vector2(win_w, h * 0.41))

	_draw_wall_and_floor(ci, w, h, floor_y, u, night, grid_col, ink)

	# Warm radial lamp glow over wall and floor at night.
	if night:
		var glow_r: float = minf(u * 28.0, minf(w - lamp_x + u * 16.0, h * 0.55) * 1.55)
		var glow_c: Vector2 = Vector2(lamp_x - u * 1.5, shade_y + u * 3.0)
		ci.draw_texture_rect(
			_glow_tex(),
			Rect2(glow_c - Vector2(glow_r, glow_r), Vector2(glow_r, glow_r) * 2.0),
			false,
			Color(lamp_col.r, lamp_col.g, lamp_col.b, 0.32)
		)

	_draw_rainy_window(ci, win_r, floor_y, u, night, bg_col, lamp_col, ink)

	if stage >= 50:
		_draw_string_lights(ci, w, h, u, night, lamp_col, text_col)
	if stage >= 30:
		_draw_wall_frame(ci, Vector2(w * 0.65, h * 0.20), u, night, bg_col, grid_col, ink)
	if stage >= 10:
		var rug_half: Vector2 = Vector2(minf(w * 0.21, u * 20.0), u * 4.9)
		_draw_library_rug(ci, Vector2(win_cx, floor_y + u * 10.2), rug_half, u, night, bg_col, lamp_col, ink)
	if stage >= 20:
		_draw_bookcase(ci, case_x, case_w, floor_y, h, u, night, bg_col, grid_col, ink)
		_draw_reading_chair(ci, chair_x, floor_y, u, night, bg_col, ink, stage >= 50)
	if stage >= 30:
		_draw_library_plant(ci, Vector2(case_x + case_w + u * 4.4, floor_y + u * 3.4), u, night, ink)
		_draw_sill_decor(ci, win_r, u, night, bg_col, lamp_col, ink)
		if stage >= 20:
			_draw_bookcase_ivy(ci, case_x + case_w - u * 2.2, maxf(h * 0.16, floor_y - u * 33.5), u, night)
	if stage >= 40:
		_draw_profesor_and_bed(ci, Vector2(win_cx - u * 0.8, floor_y + u * 8.6), u, night, bg_col, text_col, ink)

	_draw_reading_lamp(ci, lamp_x, shade_y, floor_y + u * 4.0, u, night, lamp_col, ink)


static func _draw_wall_and_floor(ci: CanvasItem, w: float, h: float, floor_y: float, u: float,
		night: bool, grid_col: Color, ink: Color) -> void:
	var floor_w: float = maxf(w - 4.0, 2.0)
	var floor_h: float = maxf(h - floor_y - 2.0, 2.0)
	var corner_r: int = int(minf(22.0, minf(floor_w * 0.5, floor_h)))

	# Subtle library wainscoting below a thin chair rail.
	var rail_y: float = floor_y - u * 11.5
	var wainscot_col: Color = grid_col.lightened(0.06) if night else grid_col.darkened(0.03)
	ci.draw_rect(
		Rect2(Vector2(2.0, rail_y), Vector2(floor_w, floor_y - rail_y)),
		Color(wainscot_col.r, wainscot_col.g, wainscot_col.b, 0.28),
		true
	)
	ci.draw_line(
		Vector2(2.0, rail_y),
		Vector2(w - 2.0, rail_y),
		Color(ink.r, ink.g, ink.b, 0.16),
		maxf(1.4, u * 0.45),
		true
	)
	var base_h: float = maxf(2.0, u * 1.5)
	ci.draw_rect(
		Rect2(Vector2(2.0, floor_y - base_h), Vector2(floor_w, base_h)),
		Color(wainscot_col.r, wainscot_col.g, wainscot_col.b, 0.55),
		true
	)

	# Burgundy carpet floor using RoomTheme colours.
	var cols: PackedColorArray = RoomTheme.floor_colors(ROOM_INDEX, night)
	var carpet_main: Color = cols[0].lightened(0.05) if night else cols[0]
	var carpet_alt: Color = cols[1]
	var floor_box: StyleBoxFlat = StyleBoxFlat.new()
	floor_box.bg_color = carpet_main
	floor_box.corner_radius_bottom_left = corner_r
	floor_box.corner_radius_bottom_right = corner_r
	floor_box.corner_detail = 10
	ci.draw_style_box(floor_box, Rect2(Vector2(2.0, floor_y), Vector2(floor_w, floor_h)))

	# Soft woven border strip along the back of the carpet.
	var strip_h: float = minf(u * 2.4, floor_h * 0.22)
	ci.draw_rect(
		Rect2(Vector2(2.0, floor_y + u * 1.2), Vector2(floor_w, strip_h)),
		Color(carpet_alt.r, carpet_alt.g, carpet_alt.b, 0.55),
		true
	)
	ci.draw_line(
		Vector2(2.0, floor_y),
		Vector2(w - 2.0, floor_y),
		Color(ink.r, ink.g, ink.b, 0.22),
		2.0,
		true
	)


static func _draw_rainy_window(ci: CanvasItem, r: Rect2, floor_y: float, u: float, night: bool,
		bg_col: Color, lamp_col: Color, ink: Color) -> void:
	var wood_frame: Color = _blanket(0, night).lerp(_blanket(4, night), 0.30).darkened(0.38 if night else 0.32)
	var sky: Color = bg_col.darkened(0.38) if night \
		else _blanket(3, night).lerp(bg_col, 0.20).darkened(0.08)
	var arch_r: int = maxi(8, int(r.size.x * 0.48))

	# Faint diagonal window light band with dust motes on rainy afternoon.
	if not night:
		var beam: PackedVector2Array = PackedVector2Array([
			Vector2(r.position.x + u * 2.0, r.end.y),
			Vector2(r.end.x - u * 1.0, r.end.y),
			Vector2(r.end.x + u * 11.0, floor_y + u * 12.0),
			Vector2(r.position.x + u * 8.0, floor_y + u * 12.0),
		])
		ci.draw_colored_polygon(beam, Color(lamp_col.r, lamp_col.g, lamp_col.b, 0.08))
		var motes: Array[Vector2] = [
			Vector2(r.position.x + r.size.x * 0.45, r.end.y + u * 3.8),
			Vector2(r.position.x + r.size.x * 0.72, r.end.y + u * 6.5),
			Vector2(r.position.x + r.size.x * 0.58, r.end.y + u * 10.2),
			Vector2(r.position.x + r.size.x * 0.85, r.end.y + u * 12.6),
		]
		for mp: Vector2 in motes:
			ci.draw_circle(mp, maxf(1.0, u * 0.48), Color(lamp_col.r, lamp_col.g, lamp_col.b, 0.36))

	var box: StyleBoxFlat = StyleBoxFlat.new()
	box.bg_color = sky
	box.corner_radius_top_left = arch_r
	box.corner_radius_top_right = arch_r
	box.corner_radius_bottom_left = 4
	box.corner_radius_bottom_right = 4
	box.corner_detail = 14
	box.set_border_width_all(maxi(2, int(u * 1.5)))
	box.border_color = wood_frame
	ci.draw_style_box(box, r)

	var cel: Vector2 = r.position + Vector2(r.size.x * 0.64, r.size.y * 0.33)
	if night:
		ci.draw_circle(cel, u * 3.4, lamp_col)
		ci.draw_circle(cel + Vector2(u * 1.4, -u * 1.0), u * 2.9, sky)
		var stars: Array[Vector2] = [
			Vector2(0.28, 0.32), Vector2(0.45, 0.24), Vector2(0.32, 0.56), Vector2(0.72, 0.54),
		]
		for sp: Vector2 in stars:
			ci.draw_circle(r.position + r.size * sp, u * 0.55, Color(lamp_col.r, lamp_col.g, lamp_col.b, 0.80))
	else:
		# Cozy overcast rain cloud peeking past a soft pale sun.
		var sun: Color = _blanket(4, night)
		ci.draw_circle(cel, u * 3.0, Color(sun.r, sun.g, sun.b, 0.55))
		var cloud_col: Color = Color(1.0, 1.0, 1.0, 0.72)
		var cc: Vector2 = r.position + Vector2(r.size.x * 0.46, r.size.y * 0.42)
		ci.draw_circle(cc, u * 2.6, cloud_col)
		ci.draw_circle(cc + Vector2(u * 2.6, u * 0.6), u * 2.0, cloud_col)
		ci.draw_circle(cc + Vector2(-u * 2.4, u * 0.7), u * 1.9, cloud_col)

	# Rain streaks on the window glass (day and night).
	var rain_col: Color = Color(lamp_col.r, lamp_col.g, lamp_col.b, 0.36) if night \
		else Color(1.0, 1.0, 1.0, 0.62)
	var streaks: Array[Vector2] = [
		Vector2(0.22, 0.34), Vector2(0.36, 0.46), Vector2(0.52, 0.30),
		Vector2(0.68, 0.42), Vector2(0.26, 0.66), Vector2(0.46, 0.68),
		Vector2(0.74, 0.64), Vector2(0.60, 0.76),
	]
	var rain_w: float = maxf(1.1, u * 0.34)
	for st: Vector2 in streaks:
		var p0: Vector2 = r.position + r.size * st
		var p1: Vector2 = p0 + Vector2(-u * 1.2, u * 3.1)
		if p1.x > r.position.x + u * 1.8 and p1.y < r.end.y - u * 1.6:
			ci.draw_line(p0, p1, rain_col, rain_w, true)
	# A couple tiny droplets clinging to the panes.
	var drops: Array[Vector2] = [Vector2(0.34, 0.78), Vector2(0.65, 0.54), Vector2(0.42, 0.58)]
	for dp: Vector2 in drops:
		ci.draw_circle(r.position + r.size * dp, maxf(1.0, u * 0.42), Color(rain_col.r, rain_col.g, rain_col.b, rain_col.a * 1.1))

	# Mullions and sill.
	var inset: float = maxf(2.0, u * 1.5)
	var mid_x: float = r.position.x + r.size.x * 0.5
	var mull_w: float = maxf(1.5, u * 1.1)
	ci.draw_line(Vector2(mid_x, r.position.y + r.size.x * 0.14), Vector2(mid_x, r.end.y), wood_frame, mull_w, true)
	var mid_y: float = r.position.y + r.size.y * 0.56
	ci.draw_line(Vector2(r.position.x + inset * 0.5, mid_y), Vector2(r.end.x - inset * 0.5, mid_y), wood_frame, mull_w, true)

	# Cozy burgundy-rose curtains gathered softly at the window edges.
	var drape_col: Color = _blanket(5, night).darkened(0.32 if night else 0.24)
	var drape_w: float = u * 2.8
	var left_drape: PackedVector2Array = PackedVector2Array([
		Vector2(r.position.x + inset, r.position.y + r.size.y * 0.26),
		Vector2(r.position.x + inset + drape_w, r.position.y + r.size.y * 0.22),
		Vector2(r.position.x + inset + drape_w * 0.55, r.position.y + r.size.y * 0.62),
		Vector2(r.position.x + inset + drape_w * 0.95, r.end.y - inset),
		Vector2(r.position.x + inset, r.end.y - inset),
	])
	var right_drape: PackedVector2Array = PackedVector2Array([
		Vector2(r.end.x - inset, r.position.y + r.size.y * 0.26),
		Vector2(r.end.x - inset - drape_w, r.position.y + r.size.y * 0.22),
		Vector2(r.end.x - inset - drape_w * 0.55, r.position.y + r.size.y * 0.62),
		Vector2(r.end.x - inset - drape_w * 0.95, r.end.y - inset),
		Vector2(r.end.x - inset, r.end.y - inset),
	])
	ci.draw_colored_polygon(left_drape, Color(drape_col.r, drape_col.g, drape_col.b, 0.85))
	ci.draw_colored_polygon(right_drape, Color(drape_col.r, drape_col.g, drape_col.b, 0.85))
	ci.draw_polyline(left_drape, Color(ink.r, ink.g, ink.b, 0.35), maxf(1.0, u * 0.32), true)
	ci.draw_polyline(right_drape, Color(ink.r, ink.g, ink.b, 0.35), maxf(1.0, u * 0.32), true)

	# Window sill.
	var sill: StyleBoxFlat = StyleBoxFlat.new()
	sill.bg_color = wood_frame.lightened(0.08)
	sill.set_corner_radius_all(maxi(2, int(u)))
	sill.set_border_width_all(1)
	sill.border_color = Color(ink.r, ink.g, ink.b, 0.35)
	ci.draw_style_box(sill, Rect2(Vector2(r.position.x - u * 2.2, r.end.y - u * 0.4), Vector2(r.size.x + u * 4.4, u * 2.2)))


static func _draw_library_rug(ci: CanvasItem, center: Vector2, half: Vector2, u: float,
		night: bool, bg_col: Color, lamp_col: Color, ink: Color) -> void:
	var rug_col: Color = _blanket(5, night).lerp(_pcolor("warning", night), 0.35).darkened(0.24 if night else 0.16)
	var trim_col: Color = lamp_col.lerp(bg_col, 0.30) if not night else lamp_col.darkened(0.20)
	var r: Rect2 = Rect2(center - half, half * 2.0)

	# Woven fringes on both ends.
	var fringe_col: Color = Color(ink.r, ink.g, ink.b, 0.42)
	var fringe_len: float = u * 1.4
	for i: int in 5:
		var fy: float = r.position.y + r.size.y * (0.16 + float(i) * 0.17)
		ci.draw_line(Vector2(r.position.x - fringe_len, fy), Vector2(r.position.x + 1.0, fy), fringe_col, maxf(1.1, u * 0.34), true)
		ci.draw_line(Vector2(r.end.x - 1.0, fy), Vector2(r.end.x + fringe_len, fy), fringe_col, maxf(1.1, u * 0.34), true)

	var mat: StyleBoxFlat = StyleBoxFlat.new()
	mat.bg_color = rug_col
	mat.set_corner_radius_all(maxi(4, int(u * 1.6)))
	mat.corner_detail = 8
	mat.set_border_width_all(maxi(1, int(u * 0.38)))
	mat.border_color = rug_col.darkened(0.22)
	ci.draw_style_box(mat, r)

	var inner: Rect2 = r.grow(-u * 1.2)
	if inner.size.x > 6.0 and inner.size.y > 4.0:
		ci.draw_rect(inner, Color(trim_col.r, trim_col.g, trim_col.b, 0.55), false, maxf(1.3, u * 0.42))
	# Central medallion diamond.
	var dm: PackedVector2Array = PackedVector2Array([
		center + Vector2(0.0, -half.y * 0.56),
		center + Vector2(half.x * 0.34, 0.0),
		center + Vector2(0.0, half.y * 0.56),
		center + Vector2(-half.x * 0.34, 0.0),
	])
	ci.draw_colored_polygon(dm, Color(trim_col.r, trim_col.g, trim_col.b, 0.28))
	ci.draw_polyline(_closed(dm), Color(trim_col.r, trim_col.g, trim_col.b, 0.55), maxf(1.1, u * 0.34), true)


static func _draw_bookcase(ci: CanvasItem, x: float, cw: float, floor_y: float, h: float,
		u: float, night: bool, bg_col: Color, grid_col: Color, ink: Color) -> void:
	var base_y: float = floor_y + u * 2.8
	var top_y: float = maxf(h * 0.16, floor_y - u * 33.5)
	var ch: float = maxf(u * 16.0, base_y - top_y)
	var wood: Color = _blanket(0, night).lerp(_blanket(4, night), 0.35).darkened(0.36 if night else 0.28)
	var recess: Color = bg_col.darkened(0.45) if night else wood.darkened(0.24)
	var border_col: Color = Color(ink.r, ink.g, ink.b, 0.65)
	var line_w: float = maxf(1.3, u * 0.40)

	# Outer wooden cabinet.
	var body_box: StyleBoxFlat = StyleBoxFlat.new()
	body_box.bg_color = wood
	body_box.corner_radius_top_left = maxi(2, int(u * 0.8))
	body_box.corner_radius_top_right = maxi(2, int(u * 0.8))
	body_box.set_border_width_all(maxi(1, int(line_w)))
	body_box.border_color = border_col
	ci.draw_style_box(body_box, Rect2(Vector2(x, top_y), Vector2(cw, ch)))

	# Crown molding cap along top.
	var cap_box: StyleBoxFlat = StyleBoxFlat.new()
	cap_box.bg_color = wood.lightened(0.08)
	cap_box.set_corner_radius_all(maxi(2, int(u * 0.6)))
	cap_box.set_border_width_all(1)
	cap_box.border_color = border_col
	ci.draw_style_box(cap_box, Rect2(Vector2(x - u * 1.0, top_y - u * 1.2), Vector2(cw + u * 2.0, u * 1.9)))

	# 3 shelves with colourful books.
	var side_pad: float = u * 1.5
	var inner_w: float = maxf(6.0, cw - side_pad * 2.0)
	var shelf_gap: float = (ch - u * 3.8) / 3.0
	var book_counts: Array[int] = [6, 5, 6]
	var height_ratios: Array[float] = [0.76, 0.66, 0.82, 0.68, 0.78, 0.72]
	var color_offsets: Array[int] = [0, 3, 1]

	for row: int in 3:
		var sy: float = top_y + u * 1.6 + float(row) * shelf_gap
		var sh: float = maxf(4.0, shelf_gap - u * 1.3)
		ci.draw_rect(Rect2(Vector2(x + side_pad, sy), Vector2(inner_w, sh)), recess, true)

		var count: int = book_counts[row]
		var bw: float = (inner_w - u * 0.8) / float(count)
		var book_bottom: float = sy + sh - 0.5
		for bi: int in count:
			var bx: float = x + side_pad + u * 0.4 + float(bi) * bw
			var hr: float = height_ratios[(bi + row * 2) % height_ratios.size()]
			var bh: float = maxf(3.0, sh * hr)
			var bcol: Color = _blanket(bi + color_offsets[row], night)
			if row == 1 and bi == count - 1:
				# Gently leaning book at the right end of the middle shelf.
				var lean: PackedVector2Array = PackedVector2Array([
					Vector2(bx - u * 0.4, book_bottom - bh),
					Vector2(bx + bw * 0.78 - u * 0.4, book_bottom - bh),
					Vector2(bx + bw * 0.92, book_bottom),
					Vector2(bx + bw * 0.14, book_bottom),
				])
				ci.draw_colored_polygon(lean, bcol)
				ci.draw_polyline(_closed(lean), Color(ink.r, ink.g, ink.b, 0.45), maxf(1.0, u * 0.28), true)
			else:
				var br: Rect2 = Rect2(Vector2(bx + 0.5, book_bottom - bh), Vector2(maxf(2.0, bw - 1.2), bh))
				ci.draw_rect(br, bcol, true)
				ci.draw_rect(br, Color(ink.r, ink.g, ink.b, 0.40), false, maxf(1.0, u * 0.28))
				# Little horizontal gold/cream spine band.
				var band_col: Color = grid_col.lightened(0.25) if night else bg_col
				ci.draw_line(
					Vector2(br.position.x + 1.0, br.position.y + bh * 0.26),
					Vector2(br.end.x - 1.0, br.position.y + bh * 0.26),
					Color(band_col.r, band_col.g, band_col.b, 0.65),
					maxf(1.0, u * 0.30),
					true
				)

		# Shelf plank underneath.
		ci.draw_rect(Rect2(Vector2(x + u * 0.8, sy + sh), Vector2(cw - u * 1.6, u * 1.2)), wood.lightened(0.06), true)


static func _draw_bookcase_ivy(ci: CanvasItem, anchor_x: float, top_y: float, u: float, night: bool) -> void:
	var leaf: Color = _pcolor("positive", night)
	if night:
		leaf = leaf.darkened(0.10)
	var vine: PackedVector2Array = PackedVector2Array([
		Vector2(anchor_x, top_y - u * 1.0),
		Vector2(anchor_x + u * 1.4, top_y + u * 2.0),
		Vector2(anchor_x + u * 0.6, top_y + u * 5.2),
		Vector2(anchor_x + u * 1.6, top_y + u * 8.2),
	])
	ci.draw_polyline(vine, leaf.darkened(0.18), maxf(1.1, u * 0.35), true)
	var offsets: Array[Vector2] = [
		Vector2(0.2, 0.6), Vector2(2.0, 2.5), Vector2(-0.3, 4.4), Vector2(1.8, 6.2), Vector2(1.4, 8.6),
	]
	for i: int in offsets.size():
		var col: Color = leaf if i % 2 == 0 else leaf.darkened(0.10)
		ci.draw_colored_polygon(_ellipse(Vector2(anchor_x, top_y) + offsets[i] * u, Vector2(u * 1.05, u * 0.72), 10), col)


static func _draw_reading_chair(ci: CanvasItem, cx: float, floor_y: float, u: float, night: bool,
		bg_col: Color, ink: Color, is_bed: bool) -> void:
	var leg_bot: float = floor_y + u * 4.8
	var seat_y: float = floor_y - u * 1.8
	var back_top: float = floor_y - u * 15.8
	var hw: float = u * 8.2
	var line_w: float = maxf(1.4, u * 0.42)
	var wood: Color = _blanket(0, night).lerp(_blanket(4, night), 0.35).darkened(0.34 if night else 0.24)
	var fabric: Color = _blanket(1, night).lerp(_pcolor("positive", night), 0.38).darkened(0.22 if night else 0.14)
	var fabric_light: Color = fabric.lightened(0.14 if not night else 0.10)

	# Tapered wooden legs.
	var leg_xs: Array[float] = [cx - hw + u * 1.8, cx + hw - u * 1.8]
	for lx: float in leg_xs:
		ci.draw_line(Vector2(lx, seat_y + u * 3.0), Vector2(lx, leg_bot), wood, maxf(2.0, u * 1.25), true)

	# High rounded wingback backrest.
	var back_box: StyleBoxFlat = StyleBoxFlat.new()
	back_box.bg_color = fabric
	back_box.corner_radius_top_left = maxi(6, int(u * 3.8))
	back_box.corner_radius_top_right = maxi(6, int(u * 3.8))
	back_box.corner_radius_bottom_left = maxi(2, int(u * 1.2))
	back_box.corner_radius_bottom_right = maxi(2, int(u * 1.2))
	back_box.set_border_width_all(maxi(1, int(line_w)))
	back_box.border_color = ink
	ci.draw_style_box(back_box, Rect2(Vector2(cx - hw * 0.86, back_top), Vector2(hw * 1.72, seat_y - back_top + u * 1.8)))

	# Soft tufted cushion dots on backrest.
	var tuft_col: Color = fabric.darkened(0.18)
	var tufts: Array[Vector2] = [
		Vector2(cx - u * 2.8, back_top + u * 4.5),
		Vector2(cx + u * 2.8, back_top + u * 4.5),
		Vector2(cx, back_top + u * 7.8),
	]
	for tp: Vector2 in tufts:
		ci.draw_circle(tp, maxf(1.2, u * 0.55), tuft_col)

	# Seat cushion.
	var seat_box: StyleBoxFlat = StyleBoxFlat.new()
	seat_box.bg_color = fabric_light
	seat_box.set_corner_radius_all(maxi(3, int(u * 1.6)))
	seat_box.set_border_width_all(maxi(1, int(line_w)))
	seat_box.border_color = ink
	ci.draw_style_box(seat_box, Rect2(Vector2(cx - hw + u * 0.8, seat_y - u * 0.8), Vector2((hw - u * 0.8) * 2.0, u * 4.4)))

	# Stage 50 upgrade: reading-armchair bed (plush pillow, draped blanket, curled snoozing kitten).
	if is_bed:
		# Cozy butter pillow tucked into the left corner of the armchair.
		var pillow_col: Color = _blanket(4, night)
		var pillow_pts: PackedVector2Array = _ellipse(Vector2(cx - u * 3.2, seat_y - u * 3.6), Vector2(u * 3.1, u * 2.4), 18)
		ci.draw_colored_polygon(pillow_pts, pillow_col)
		ci.draw_polyline(_closed(pillow_pts), ink, maxf(1.2, u * 0.36), true)

		# Curled warm cream-ginger kitten sleeping in the reading-armchair bed.
		var k_fur: Color = _blanket(0, night).lerp(bg_col, 0.28) if not night else _blanket(0, night).darkened(0.06)
		var kc: Vector2 = Vector2(cx + u * 1.2, seat_y - u * 2.0)
		var kbody: PackedVector2Array = _ellipse(kc, Vector2(u * 3.9, u * 2.2), 20)
		ci.draw_colored_polygon(kbody, k_fur)
		ci.draw_polyline(_closed(kbody), ink, maxf(1.2, u * 0.36), true)
		var kh: Vector2 = kc + Vector2(-u * 2.8, -u * 0.6)
		var kel: PackedVector2Array = PackedVector2Array([
			kh + Vector2(-u * 1.8, -u * 0.5), kh + Vector2(-u * 1.4, -u * 2.7), kh + Vector2(-u * 0.2, -u * 1.5),
		])
		var ker: PackedVector2Array = PackedVector2Array([
			kh + Vector2(u * 0.2, -u * 1.5), kh + Vector2(u * 1.4, -u * 2.7), kh + Vector2(u * 1.7, -u * 0.5),
		])
		ci.draw_colored_polygon(kel, k_fur)
		ci.draw_colored_polygon(ker, k_fur)
		ci.draw_polyline(_closed(kel), ink, maxf(1.1, u * 0.34), true)
		ci.draw_polyline(_closed(ker), ink, maxf(1.1, u * 0.34), true)
		var khead: PackedVector2Array = _ellipse(kh, Vector2(u * 2.1, u * 1.8), 18)
		ci.draw_colored_polygon(khead, k_fur)
		ci.draw_polyline(_closed(khead), ink, maxf(1.2, u * 0.36), true)
		ci.draw_arc(kh + Vector2(-u * 0.8, u * 0.05), u * 0.52, 0.2, PI - 0.2, 7, ink, maxf(1.1, u * 0.34), true)
		ci.draw_arc(kh + Vector2(u * 0.8, u * 0.05), u * 0.52, 0.2, PI - 0.2, 7, ink, maxf(1.1, u * 0.34), true)
		_draw_sleep_zs(ci, kh + Vector2(u * 2.0, -u * 3.4), u * 0.78, ink, maxf(1.1, u * 0.34))

	# Rounded padded armrests on left and right.
	var sides: Array[int] = [-1, 1]
	for side: int in sides:
		var s: float = float(side)
		var ax: float = cx + s * (hw - u * 1.5)
		var arm_box: StyleBoxFlat = StyleBoxFlat.new()
		arm_box.bg_color = fabric.darkened(0.06)
		arm_box.corner_radius_top_left = maxi(4, int(u * 1.8))
		arm_box.corner_radius_top_right = maxi(4, int(u * 1.8))
		arm_box.corner_radius_bottom_left = maxi(2, int(u * 0.8))
		arm_box.corner_radius_bottom_right = maxi(2, int(u * 0.8))
		arm_box.set_border_width_all(maxi(1, int(line_w)))
		arm_box.border_color = ink
		ci.draw_style_box(arm_box, Rect2(Vector2(ax - u * 1.9, seat_y - u * 4.4), Vector2(u * 3.8, u * 8.0)))

	# Draped soft peach quilt blanket over the right armrest at Stage 50.
	if is_bed:
		var quilt_col: Color = _blanket(0, night)
		var quilt_r: Rect2 = Rect2(Vector2(cx + hw - u * 3.8, seat_y - u * 4.7), Vector2(u * 4.3, u * 6.8))
		var qbox: StyleBoxFlat = StyleBoxFlat.new()
		qbox.bg_color = quilt_col
		qbox.set_corner_radius_all(maxi(2, int(u * 1.1)))
		qbox.set_border_width_all(1)
		qbox.border_color = ink
		ci.draw_style_box(qbox, quilt_r)
		ci.draw_line(
			Vector2(quilt_r.position.x + u * 0.5, quilt_r.end.y - u * 1.6),
			Vector2(quilt_r.end.x - u * 0.5, quilt_r.end.y - u * 1.6),
			quilt_col.darkened(0.18),
			maxf(1.2, u * 0.45),
			true
		)


static func _draw_wall_frame(ci: CanvasItem, pos: Vector2, u: float, night: bool,
		bg_col: Color, grid_col: Color, ink: Color) -> void:
	var fw: float = u * 7.2
	var fh: float = u * 8.8
	var frame_r: Rect2 = Rect2(pos, Vector2(fw, fh))
	var frame_box: StyleBoxFlat = StyleBoxFlat.new()
	frame_box.bg_color = grid_col.lightened(0.16) if night else bg_col.darkened(0.02)
	frame_box.set_corner_radius_all(maxi(2, int(u * 0.8)))
	frame_box.set_border_width_all(maxi(2, int(u * 0.75)))
	frame_box.border_color = _blanket(0, night).lerp(_blanket(4, night), 0.35).darkened(0.32)
	ci.draw_style_box(frame_box, frame_r)
	# Minimalist open-book / owl-cat silhouette art inside frame.
	var c: Vector2 = frame_r.get_center() + Vector2(0.0, u * 0.5)
	var art_col: Color = Color(ink.r, ink.g, ink.b, 0.55)
	ci.draw_circle(c, u * 1.7, art_col)
	var el: PackedVector2Array = PackedVector2Array([
		c + Vector2(-u * 1.5, -u * 0.8), c + Vector2(-u * 1.2, -u * 2.5), c + Vector2(-u * 0.2, -u * 1.5),
	])
	var er: PackedVector2Array = PackedVector2Array([
		c + Vector2(u * 0.2, -u * 1.5), c + Vector2(u * 1.2, -u * 2.5), c + Vector2(u * 1.5, -u * 0.8),
	])
	ci.draw_colored_polygon(el, art_col)
	ci.draw_colored_polygon(er, art_col)


static func _draw_library_plant(ci: CanvasItem, base: Vector2, u: float, night: bool, ink: Color) -> void:
	var leaf: Color = _pcolor("positive", night)
	if night:
		leaf = leaf.darkened(0.10)
	var fronds: Array[Vector2] = [
		Vector2(-3.2, -7.8), Vector2(-1.6, -11.4), Vector2(0.4, -12.0),
		Vector2(2.4, -10.4), Vector2(3.4, -7.4),
	]
	for i: int in fronds.size():
		var f: Vector2 = fronds[i]
		var col: Color = leaf if i % 2 == 0 else leaf.darkened(0.12)
		ci.draw_colored_polygon(_ellipse(base + f * u, Vector2(u * 1.65, u * 2.7), 14), col)
	var pot: PackedVector2Array = PackedVector2Array([
		base + Vector2(-u * 3.1, -u * 5.2),
		base + Vector2(u * 3.1, -u * 5.2),
		base + Vector2(u * 2.3, 0.0),
		base + Vector2(-u * 2.3, 0.0),
	])
	var pot_col: Color = _blanket(0, night).darkened(0.16)
	ci.draw_colored_polygon(pot, pot_col)
	ci.draw_polyline(_closed(pot), Color(ink.r, ink.g, ink.b, 0.45), maxf(1.2, u * 0.36), true)
	ci.draw_line(
		base + Vector2(-u * 3.5, -u * 5.2),
		base + Vector2(u * 3.5, -u * 5.2),
		pot_col.darkened(0.14),
		maxf(1.6, u * 0.65),
		true
	)


static func _draw_sill_decor(ci: CanvasItem, win_r: Rect2, u: float, night: bool,
		bg_col: Color, lamp_col: Color, ink: Color) -> void:
	var sill_y: float = win_r.end.y - u * 0.5
	var line_w: float = maxf(1.1, u * 0.34)

	# Horizontal stack of 2 books on the left side of the sill.
	var bx: float = win_r.position.x + win_r.size.x * 0.10
	var b1: Rect2 = Rect2(Vector2(bx, sill_y - u * 1.7), Vector2(u * 5.8, u * 1.7))
	var b2: Rect2 = Rect2(Vector2(bx + u * 0.5, sill_y - u * 3.2), Vector2(u * 4.8, u * 1.5))
	ci.draw_rect(b1, _blanket(2, night), true)
	ci.draw_rect(b1, Color(ink.r, ink.g, ink.b, 0.48), false, line_w)
	ci.draw_rect(b2, _blanket(4, night), true)
	ci.draw_rect(b2, Color(ink.r, ink.g, ink.b, 0.48), false, line_w)

	# Small warm teacup on the right side of the sill with a tiny steam curl.
	var cx: float = win_r.position.x + win_r.size.x * 0.78
	var cup_col: Color = bg_col.lightened(0.15) if not night else _blanket(4, night).darkened(0.15)
	var cup_r: Rect2 = Rect2(Vector2(cx - u * 1.6, sill_y - u * 2.5), Vector2(u * 3.2, u * 2.5))
	ci.draw_rect(cup_r, cup_col, true)
	ci.draw_rect(cup_r, Color(ink.r, ink.g, ink.b, 0.50), false, line_w)
	ci.draw_arc(Vector2(cx + u * 1.6, sill_y - u * 1.3), u * 0.85, -PI * 0.45, PI * 0.45, 8, ink, line_w, true)
	var steam_col: Color = Color(lamp_col.r, lamp_col.g, lamp_col.b, 0.38) if night \
		else Color(1.0, 1.0, 1.0, 0.65)
	var steam: PackedVector2Array = PackedVector2Array([
		Vector2(cx, sill_y - u * 3.0),
		Vector2(cx + u * 0.6, sill_y - u * 4.3),
		Vector2(cx - u * 0.3, sill_y - u * 5.6),
	])
	ci.draw_polyline(steam, steam_col, maxf(1.1, u * 0.34), true)


static func _draw_profesor_and_bed(ci: CanvasItem, center: Vector2, u: float, night: bool,
		bg_col: Color, text_col: Color, ink: Color) -> void:
	var line_w: float = maxf(1.4, u * 0.42)

	# Soft yarn ball toy next to the cat bed.
	var yarn_col: Color = _blanket(2, night)
	var yc: Vector2 = center + Vector2(-u * 11.2, u * 2.3)
	ci.draw_circle(yc, u * 2.2, yarn_col)
	ci.draw_arc(yc, u * 1.4, -0.5, 2.2, 10, yarn_col.darkened(0.22), maxf(1.2, u * 0.36), true)
	ci.draw_arc(yc, u * 1.9, 2.5, 4.7, 10, yarn_col.darkened(0.22), maxf(1.2, u * 0.36), true)
	var thread: PackedVector2Array = PackedVector2Array([
		yc + Vector2(u * 2.0, u * 0.9),
		yc + Vector2(u * 4.2, u * 1.9),
		yc + Vector2(u * 6.4, u * 1.2),
	])
	ci.draw_polyline(thread, yarn_col.darkened(0.16), maxf(1.2, u * 0.36), true)

	# Round cozy cat bed cushion.
	var bed_col: Color = _blanket(4, night).darkened(0.16 if night else 0.08)
	var bed_outer: PackedVector2Array = _ellipse(center, Vector2(u * 9.4, u * 4.3), 30)
	ci.draw_colored_polygon(bed_outer, bed_col)
	ci.draw_polyline(_closed(bed_outer), Color(ink.r, ink.g, ink.b, 0.50), line_w, true)
	var bed_inner: PackedVector2Array = _ellipse(center + Vector2(0.0, -u * 0.3), Vector2(u * 7.4, u * 3.0), 26)
	ci.draw_colored_polygon(bed_inner, bed_col.lightened(0.24 if not night else 0.10))

	# Profesör: grey Scottish Fold with folded ears and round spectacles!
	var grey_base: Color = _blanket(3, night).lerp(text_col if not night else bg_col.lightened(0.45), 0.48)
	var fur: Color = Color.from_hsv(grey_base.h, grey_base.s * 0.22, 0.64 if night else 0.70, 1.0)
	var fur_dark: Color = fur.darkened(0.18)
	var fur_light: Color = fur.lightened(0.20)
	var c: Vector2 = center + Vector2(u * 0.8, -u * 1.1)

	var body: PackedVector2Array = _ellipse(c, Vector2(u * 6.5, u * 3.7), 28)
	ci.draw_colored_polygon(body, fur)
	ci.draw_polyline(_closed(body), ink, line_w, true)

	# Curled grey tail wrapped around the front.
	var tail: PackedVector2Array = PackedVector2Array()
	for i: int in 13:
		var a: float = lerpf(-0.35, 2.05, float(i) / 12.0)
		tail.append(c + Vector2(cos(a) * u * 5.7, sin(a) * u * 2.7))
	ci.draw_polyline(tail, fur_dark, u * 1.35, true)

	# Round Scottish Fold head.
	var head_c: Vector2 = c + Vector2(-u * 4.8, -u * 1.1)
	var head: PackedVector2Array = _ellipse(head_c, Vector2(u * 3.4, u * 2.9), 26)
	ci.draw_colored_polygon(head, fur)
	ci.draw_colored_polygon(_ellipse(head_c + Vector2(0.0, u * 1.0), Vector2(u * 1.6, u * 1.0), 14), fur_light)
	ci.draw_polyline(_closed(head), ink, line_w, true)

	# Signature folded-down Scottish Fold ears hugging the upper sides of the head.
	var fold_l: PackedVector2Array = PackedVector2Array([
		head_c + Vector2(-u * 1.2, -u * 2.6),
		head_c + Vector2(-u * 3.4, -u * 2.2),
		head_c + Vector2(-u * 3.1, -u * 0.4),
		head_c + Vector2(-u * 1.8, -u * 1.6),
	])
	var fold_r: PackedVector2Array = PackedVector2Array([
		head_c + Vector2(u * 1.2, -u * 2.6),
		head_c + Vector2(u * 3.4, -u * 2.2),
		head_c + Vector2(u * 3.1, -u * 0.4),
		head_c + Vector2(u * 1.8, -u * 1.6),
	])
	ci.draw_colored_polygon(fold_l, fur_dark)
	ci.draw_colored_polygon(fold_r, fur_dark)
	ci.draw_polyline(_closed(fold_l), ink, line_w * 0.9, true)
	ci.draw_polyline(_closed(fold_r), ink, line_w * 0.9, true)

	# Closed sleepy eyes.
	var eye_l: Vector2 = head_c + Vector2(-u * 1.32, u * 0.05)
	var eye_r: Vector2 = head_c + Vector2(u * 1.32, u * 0.05)
	ci.draw_arc(eye_l, u * 0.62, 0.2, PI - 0.2, 8, ink, line_w * 0.9, true)
	ci.draw_arc(eye_r, u * 0.62, 0.2, PI - 0.2, 8, ink, line_w * 0.9, true)

	# Round professor glasses over both eyes.
	var lens_r: float = u * 1.05
	var rim_col: Color = _pcolor("lamp", night).darkened(0.28) if not night else _pcolor("lamp", night)
	var glass_tint: Color = Color(1.0, 1.0, 1.0, 0.24)
	ci.draw_circle(eye_l, lens_r, glass_tint)
	ci.draw_circle(eye_r, lens_r, glass_tint)
	ci.draw_arc(eye_l, lens_r, 0.0, TAU, 16, rim_col, maxf(1.3, u * 0.40), true)
	ci.draw_arc(eye_r, lens_r, 0.0, TAU, 16, rim_col, maxf(1.3, u * 0.40), true)
	ci.draw_line(
		eye_l + Vector2(lens_r, -u * 0.1),
		eye_r + Vector2(-lens_r, -u * 0.1),
		rim_col,
		maxf(1.2, u * 0.36),
		true
	)

	var blush: Color = _blanket(5, night)
	ci.draw_circle(head_c + Vector2(-u * 2.0, u * 1.2), u * 0.56, Color(blush.r, blush.g, blush.b, 0.62))
	ci.draw_circle(head_c + Vector2(u * 2.0, u * 1.2), u * 0.56, Color(blush.r, blush.g, blush.b, 0.62))

	_draw_sleep_zs(ci, head_c + Vector2(u * 2.9, -u * 4.5), u, ink, line_w)


static func _draw_reading_lamp(ci: CanvasItem, x: float, shade_y: float, base_y: float, u: float,
		night: bool, lamp_col: Color, ink: Color) -> void:
	var brass: Color = lamp_col.darkened(0.32 if night else 0.38)
	var pole_w: float = maxf(2.0, u * 0.78)
	var arch_r: float = u * 1.6
	var shade_x: float = x - arch_r * 2.0

	# Curved reading lamp pole & weighted round foot connecting cleanly to dome top.
	var dome_top_y: float = shade_y - u * 2.0
	ci.draw_line(Vector2(x, dome_top_y), Vector2(x, base_y), brass, pole_w, true)
	ci.draw_arc(Vector2(x - arch_r, dome_top_y), arch_r, PI, TAU, 10, brass, pole_w, true)
	var foot: StyleBoxFlat = StyleBoxFlat.new()
	foot.bg_color = brass.darkened(0.12)
	foot.set_corner_radius_all(maxi(2, int(u * 1.1)))
	ci.draw_style_box(foot, Rect2(Vector2(x - u * 3.8, base_y - u * 1.2), Vector2(u * 7.6, u * 2.0)))

	# Warm light cone onto the reading chair at night.
	if night:
		var cone: PackedVector2Array = PackedVector2Array([
			Vector2(shade_x - u * 5.2, shade_y + u * 2.4),
			Vector2(shade_x + u * 5.2, shade_y + u * 2.4),
			Vector2(shade_x + u * 12.0, base_y),
			Vector2(shade_x - u * 16.0, base_y),
		])
		ci.draw_colored_polygon(cone, Color(lamp_col.r, lamp_col.g, lamp_col.b, 0.11))

	# Warm bulb peeking under classic library banker/bell shade.
	var bulb_col: Color = lamp_col if night else lamp_col.lightened(0.25)
	ci.draw_circle(Vector2(shade_x, shade_y + u * 2.5), u * 1.45, bulb_col)

	var shade_col: Color = lamp_col.lerp(_pcolor("positive", night), 0.32) if night \
		else _pcolor("positive", night).darkened(0.18)
	var dome: PackedVector2Array = PackedVector2Array()
	var segs: int = 16
	for i: int in segs + 1:
		var a: float = PI + PI * float(i) / float(segs)
		dome.append(Vector2(shade_x + cos(a) * u * 5.8, shade_y + u * 2.4 + sin(a) * u * 4.4))
	ci.draw_colored_polygon(dome, shade_col)
	ci.draw_polyline(_closed(dome), ink, maxf(1.3, u * 0.40), true)


static func _draw_string_lights(ci: CanvasItem, w: float, h: float, u: float, night: bool,
		lamp_col: Color, text_col: Color) -> void:
	var count: int = 9
	var wire: Color = Color(text_col.r, text_col.g, text_col.b, 0.30)
	var pts: PackedVector2Array = PackedVector2Array()
	for i: int in count + 1:
		var t: float = float(i) / float(count)
		pts.append(Vector2(w * 0.06 + t * w * 0.88, h * 0.055 + sin(t * PI) * h * 0.055))
	ci.draw_polyline(pts, wire, 1.5, true)
	for i: int in range(1, count):
		var bulb: Color = lamp_col if night else _blanket(i, night)
		var bc: Vector2 = pts[i] + Vector2(0.0, u * 1.1)
		if night:
			var gr: float = u * 3.3
			ci.draw_texture_rect(
				_glow_tex(),
				Rect2(bc - Vector2(gr, gr), Vector2(gr, gr) * 2.0),
				false,
				Color(lamp_col.r, lamp_col.g, lamp_col.b, 0.32)
			)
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


static func _glow_tex() -> GradientTexture2D:
	if _glow_texture == null:
		_glow_gradient = Gradient.new()
		_glow_gradient.offsets = PackedFloat32Array([0.0, 1.0])
		_glow_gradient.colors = PackedColorArray([Color(1.0, 1.0, 1.0, 1.0), Color(1.0, 1.0, 1.0, 0.0)])
		_glow_gradient.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CUBIC
		_glow_texture = GradientTexture2D.new()
		_glow_texture.gradient = _glow_gradient
		_glow_texture.fill = GradientTexture2D.FILL_RADIAL
		_glow_texture.fill_from = Vector2(0.5, 0.5)
		_glow_texture.fill_to = Vector2(1.0, 0.5)
		_glow_texture.width = 128
		_glow_texture.height = 128
	return _glow_texture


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
