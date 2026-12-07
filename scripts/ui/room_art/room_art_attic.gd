class_name RoomArtAttic
extends RefCounted

## Day 16 (design 8.2 / EK A room 5): Attic main menu vignette.
## Sloped timber roof eaves, old plank floor, skylight window casting a slanted light beam,
## vintage brass floor lamp (stage 1), braided patchwork rug (10), stacked cardboard boxes
## and wooden rocking horse (20), potted fern, windowsill music box and framed keepsake print
## (30), cardboard-box cat bed, wooden blocks and napping Kutu Kral (blue-grey British
## Shorthair with a tiny golden crown, 40), open toy-chest bed with a sleeping kitten and warm
## string lights along the rafters (50). Drawn with Palette and RoomTheme colours only.

const PaletteScript = preload("res://scripts/autoload/palette.gd")
const ROOM_INDEX: int = 4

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

	var lamp_x: float = w * 0.915
	var shade_y: float = maxf(floor_y * 0.44, floor_y - u * 19.5)
	var win_cx: float = w * 0.37
	var win_w: float = minf(w * 0.23, u * 22.0)
	var win_r: Rect2 = Rect2(Vector2(win_cx - win_w * 0.5, h * 0.14), Vector2(win_w, h * 0.34))
	var box_x: float = w * 0.055
	var rug_c: Vector2 = Vector2(w * 0.43, floor_y + u * 10.6)
	var rug_half: Vector2 = Vector2(minf(w * 0.22, u * 21.0), u * 4.8)

	_draw_wall_roof_and_floor(ci, w, h, floor_y, u, night, bg_col, grid_col, ink)

	# Warm radial lamp glow over wall and floor at night.
	if night:
		var glow_r: float = minf(u * 26.0, minf(w - lamp_x + u * 16.0, h * 0.55) * 1.55)
		_draw_glow(ci, Vector2(lamp_x, shade_y + u * 2.4), glow_r, lamp_col, 0.32)

	_draw_roof_window_and_beam(ci, win_r, floor_y, u, night, bg_col, lamp_col, ink)

	if stage >= 50:
		_draw_string_lights(ci, w, h, u, night, lamp_col, text_col)
	if stage >= 30:
		_draw_keepsake_frame(ci, Vector2(w * 0.56, h * 0.19), u, night, bg_col, grid_col, ink)
	if stage >= 10:
		_draw_braided_rug(ci, rug_c, rug_half, u, night, ink)
	if stage >= 20:
		_draw_cardboard_boxes(ci, box_x, floor_y, u, night, bg_col, ink)
		_draw_rocking_horse(ci, w * 0.59, floor_y + u * 2.6, u, night, bg_col, ink)
	if stage >= 30:
		_draw_attic_plant(ci, Vector2(box_x + u * 18.8, floor_y + u * 3.6), u, night, ink)
		_draw_sill_keepsakes(ci, win_r, u, night, lamp_col, ink)
	if stage >= 40:
		_draw_kutu_kral_and_blocks(ci, Vector2(rug_c.x, floor_y + u * 9.4), u, night, bg_col, text_col, lamp_col, ink)
	if stage >= 50:
		_draw_toy_chest_bed(ci, Vector2(w * 0.77, floor_y + u * 8.4), u, night, bg_col, lamp_col, ink)

	_draw_attic_lamp(ci, lamp_x, shade_y, floor_y + u * 4.5, u, night, lamp_col, ink)


static func _draw_wall_roof_and_floor(ci: CanvasItem, w: float, h: float, floor_y: float, u: float,
		night: bool, bg_col: Color, grid_col: Color, ink: Color) -> void:
	var floor_w: float = maxf(w - 4.0, 2.0)
	var floor_h: float = maxf(h - floor_y - 2.0, 2.0)
	var corner_r: int = int(minf(22.0, minf(floor_w * 0.5, floor_h)))
	var lw: float = maxf(1.3, u * 0.38)

	# Subtle warm attic gable plaster wall backdrop with faint vertical wood siding hints.
	var wall_col: Color = bg_col.lerp(grid_col, 0.35) if night else bg_col.lerp(grid_col, 0.16)
	var wall_top_r: int = int(minf(22.0, minf(floor_w * 0.5, maxf(floor_y - 2.0, 2.0))))
	var wall_box: StyleBoxFlat = _sbox(wall_col, 0.0)
	wall_box.corner_radius_top_left = wall_top_r
	wall_box.corner_radius_top_right = wall_top_r
	wall_box.corner_detail = 10
	ci.draw_style_box(wall_box, Rect2(Vector2(2.0, 2.0), Vector2(floor_w, maxf(2.0, floor_y - 2.0))))

	var board_step: float = maxf(14.0, u * 8.0)
	var seam_col: Color = Color(ink.r, ink.g, ink.b, 0.06 if night else 0.05)
	var bx: float = 2.0 + board_step
	while bx < w - 4.0:
		ci.draw_line(Vector2(bx, 4.0), Vector2(bx, floor_y - u * 1.4), seam_col, 1.0, true)
		bx += board_step

	# Sloped attic roof eaves in the top-left and top-right corners with dark timber rafters.
	var eave_col: Color = grid_col.darkened(0.24 if night else 0.12)
	var beam_col: Color = _blanket(0, night).lerp(_blanket(4, night), 0.35).darkened(0.42 if night else 0.34)
	var slope_x: float = w * 0.22
	var slope_y: float = floor_y * 0.56
	var left_eave: PackedVector2Array = PackedVector2Array([
		Vector2(2.0, 2.0),
		Vector2(slope_x, 2.0),
		Vector2(2.0, slope_y),
	])
	var right_eave: PackedVector2Array = PackedVector2Array([
		Vector2(w - 2.0, 2.0),
		Vector2(w - slope_x, 2.0),
		Vector2(w - 2.0, slope_y),
	])
	ci.draw_colored_polygon(left_eave, eave_col)
	ci.draw_colored_polygon(right_eave, eave_col)

	# Horizontal collar beam near the peak.
	var collar_y: float = h * 0.105
	var collar_t: float = clampf((collar_y - 2.0) / maxf(1.0, slope_y - 2.0), 0.0, 1.0)
	var collar_lx: float = lerpf(slope_x, 2.0, collar_t)
	var collar_rx: float = lerpf(w - slope_x, w - 2.0, collar_t)
	var beam_th: float = maxf(2.4, u * 1.75)
	ci.draw_rect(Rect2(Vector2(collar_lx, collar_y - beam_th * 0.5), Vector2(maxf(2.0, collar_rx - collar_lx), beam_th)), beam_col, true)
	ci.draw_line(Vector2(collar_lx, collar_y + beam_th * 0.5), Vector2(collar_rx, collar_y + beam_th * 0.5),
		Color(ink.r, ink.g, ink.b, 0.35), maxf(1.0, u * 0.3), true)

	# Sloped roof rafters framing both eaves.
	var rafter_w: float = maxf(3.0, u * 2.2)
	ci.draw_line(Vector2(2.0, slope_y), Vector2(slope_x, 2.0), beam_col, rafter_w, true)
	ci.draw_line(Vector2(w - 2.0, slope_y), Vector2(w - slope_x, 2.0), beam_col, rafter_w, true)
	ci.draw_line(Vector2(2.0, slope_y + rafter_w * 0.45), Vector2(slope_x + rafter_w * 0.35, 2.0),
		Color(ink.r, ink.g, ink.b, 0.32), lw * 0.8, true)
	ci.draw_line(Vector2(w - 2.0, slope_y + rafter_w * 0.45), Vector2(w - slope_x - rafter_w * 0.35, 2.0),
		Color(ink.r, ink.g, ink.b, 0.32), lw * 0.8, true)

	# Timber baseboard strip.
	var base_h: float = maxf(2.0, u * 1.5)
	ci.draw_rect(Rect2(Vector2(2.0, floor_y - base_h), Vector2(floor_w, base_h)), beam_col.lightened(0.14), true)

	# Old wooden plank floor using RoomTheme colours.
	var cols: PackedColorArray = RoomTheme.floor_colors(ROOM_INDEX, night)
	var plank_a: Color = cols[0].lightened(0.05) if night else cols[0]
	var plank_b: Color = cols[1]
	var floor_box: StyleBoxFlat = _sbox(plank_a, 0.0)
	floor_box.corner_radius_bottom_left = corner_r
	floor_box.corner_radius_bottom_right = corner_r
	floor_box.corner_detail = 10
	ci.draw_style_box(floor_box, Rect2(Vector2(2.0, floor_y), Vector2(floor_w, floor_h)))

	var rows: int = 4
	var row_h: float = floor_h / float(rows)
	var joint_col: Color = Color(ink.r, ink.g, ink.b, 0.16 if night else 0.14)
	for r: int in rows:
		var ry: float = floor_y + float(r) * row_h
		if r % 2 == 1 and r < rows - 1:
			ci.draw_rect(Rect2(Vector2(2.0, ry), Vector2(floor_w, row_h)), plank_b, true)
		if r > 0:
			ci.draw_line(Vector2(4.0, ry), Vector2(w - 4.0, ry), joint_col, maxf(1.0, u * 0.28), true)
		# Staggered vertical plank end-joints with tiny nail dots.
		var offset_frac: float = 0.22 if r % 2 == 0 else 0.38
		for j: int in 3:
			var jx: float = 2.0 + floor_w * (offset_frac + float(j) * 0.28)
			if jx > 10.0 and jx < w - 10.0:
				ci.draw_line(Vector2(jx, ry + 1.0), Vector2(jx, minf(h - 3.0, ry + row_h - 1.0)), joint_col, 1.0, true)
				ci.draw_circle(Vector2(jx + u * 0.8, ry + row_h * 0.5), maxf(0.9, u * 0.25), joint_col)

	ci.draw_line(Vector2(2.0, floor_y), Vector2(w - 2.0, floor_y), Color(ink.r, ink.g, ink.b, 0.24), 2.0, true)


static func _draw_roof_window_and_beam(ci: CanvasItem, r: Rect2, floor_y: float, u: float, night: bool,
		bg_col: Color, lamp_col: Color, ink: Color) -> void:
	var frame_col: Color = _blanket(0, night).lerp(_blanket(4, night), 0.35).darkened(0.38 if night else 0.30)
	var sky: Color = bg_col.darkened(0.36) if night else _blanket(3, night).lightened(0.32)

	# Slanted roof-window light beam across the attic floor with floating dust motes.
	var beam_col: Color = Color(lamp_col.r, lamp_col.g, lamp_col.b, 0.08 if night else 0.14)
	var beam: PackedVector2Array = PackedVector2Array([
		Vector2(r.position.x + u * 1.4, r.end.y - u * 0.4),
		Vector2(r.end.x - u * 1.2, r.end.y - u * 0.4),
		Vector2(r.end.x + u * 18.0, floor_y + u * 13.5),
		Vector2(r.position.x + u * 10.0, floor_y + u * 13.5),
	])
	ci.draw_colored_polygon(beam, beam_col)

	var motes: Array[Vector2] = [
		Vector2(0.28, 0.24), Vector2(0.58, 0.38), Vector2(0.42, 0.58),
		Vector2(0.72, 0.68), Vector2(0.52, 0.82),
	]
	var mote_col: Color = Color(lamp_col.r, lamp_col.g, lamp_col.b, 0.36 if night else 0.48)
	for mp: Vector2 in motes:
		var mx: float = lerpf(r.position.x + u * 3.0, r.end.x + u * 12.0, mp.x) + mp.y * u * 5.0
		var my: float = lerpf(r.end.y + u * 1.5, floor_y + u * 11.0, mp.y)
		ci.draw_circle(Vector2(mx, my), maxf(1.0, u * 0.46), mote_col)

	# Pitched dormer / attic roof window box.
	var arch_r: int = maxi(5, int(u * 2.2))
	var box: StyleBoxFlat = StyleBoxFlat.new()
	box.bg_color = sky
	box.corner_radius_top_left = arch_r
	box.corner_radius_top_right = arch_r
	box.corner_radius_bottom_left = 3
	box.corner_radius_bottom_right = 3
	box.corner_detail = 10
	box.set_border_width_all(maxi(2, int(u * 1.45)))
	box.border_color = frame_col
	ci.draw_style_box(box, r)

	var cel: Vector2 = r.position + Vector2(r.size.x * 0.66, r.size.y * 0.34)
	if night:
		ci.draw_circle(cel, u * 3.2, lamp_col)
		ci.draw_circle(cel + Vector2(u * 1.3, -u * 0.9), u * 2.7, sky)
		var stars: Array[Vector2] = [
			Vector2(0.24, 0.30), Vector2(0.44, 0.24), Vector2(0.32, 0.60), Vector2(0.74, 0.62),
		]
		for sp: Vector2 in stars:
			ci.draw_circle(r.position + r.size * sp, maxf(1.0, u * 0.55), Color(lamp_col.r, lamp_col.g, lamp_col.b, 0.85))
	else:
		var sun: Color = _blanket(4, night)
		ci.draw_circle(cel, u * 4.2, Color(sun.r, sun.g, sun.b, 0.35))
		ci.draw_circle(cel, u * 2.9, sun)
		var cloud: Color = Color(1.0, 1.0, 1.0, 0.84)
		var cc: Vector2 = r.position + Vector2(r.size.x * 0.34, r.size.y * 0.62)
		ci.draw_circle(cc, u * 2.0, cloud)
		ci.draw_circle(cc + Vector2(u * 2.0, u * 0.5), u * 1.5, cloud)
		ci.draw_circle(cc + Vector2(-u * 1.9, u * 0.5), u * 1.4, cloud)

	# Crisp skylight mullions and wooden sill.
	var inset: float = maxf(2.0, u * 1.4)
	var mid_x: float = r.position.x + r.size.x * 0.5
	var mid_y: float = r.position.y + r.size.y * 0.52
	var mull_w: float = maxf(1.4, u * 1.0)
	ci.draw_line(Vector2(mid_x, r.position.y + inset), Vector2(mid_x, r.end.y), frame_col, mull_w, true)
	ci.draw_line(Vector2(r.position.x + inset * 0.5, mid_y), Vector2(r.end.x - inset * 0.5, mid_y), frame_col, mull_w, true)

	# Subtle gable roof cap above window frame.
	var peak: PackedVector2Array = PackedVector2Array([
		Vector2(r.position.x - u * 1.6, r.position.y + u * 1.0),
		Vector2(mid_x, r.position.y - u * 3.0),
		Vector2(r.end.x + u * 1.6, r.position.y + u * 1.0),
	])
	ci.draw_polyline(peak, frame_col, maxf(2.0, u * 1.2), true)

	var sill: StyleBoxFlat = _sbox(frame_col.lightened(0.08), u * 0.8, 1.0, Color(ink.r, ink.g, ink.b, 0.35))
	ci.draw_style_box(sill, Rect2(Vector2(r.position.x - u * 2.0, r.end.y - u * 0.4), Vector2(r.size.x + u * 4.0, u * 2.1)))


static func _draw_braided_rug(ci: CanvasItem, center: Vector2, half: Vector2, u: float,
		night: bool, ink: Color) -> void:
	var rings: Array[Color] = [
		_blanket(0, night).darkened(0.14 if night else 0.06),
		_blanket(4, night).darkened(0.10 if night else 0.04),
		_blanket(3, night).darkened(0.12 if night else 0.05),
		_blanket(1, night).darkened(0.10 if night else 0.04),
	]
	var scales: Array[float] = [1.0, 0.80, 0.58, 0.34]
	var outline: Color = Color(ink.r, ink.g, ink.b, 0.42)
	for i: int in rings.size():
		var pts: PackedVector2Array = _ellipse(center, half * scales[i], 32)
		ci.draw_colored_polygon(pts, rings[i])
		ci.draw_polyline(_closed(pts), outline if i == 0 else rings[i].darkened(0.14), maxf(1.1, u * 0.32), true)


static func _draw_cardboard_boxes(ci: CanvasItem, x: float, floor_y: float, u: float, night: bool,
		bg_col: Color, ink: Color) -> void:
	var card: Color = _blanket(4, night).lerp(_blanket(0, night), 0.38).darkened(0.24 if night else 0.14)
	var card_dark: Color = card.darkened(0.14)
	var tape: Color = bg_col.lerp(_blanket(4, night), 0.55) if not night else _blanket(4, night).darkened(0.24)
	var border: Color = Color(ink.r, ink.g, ink.b, 0.62)
	var lw: float = maxf(1.3, u * 0.38)

	# Bottom large cardboard box.
	var b1_w: float = u * 13.0
	var b1_h: float = u * 8.6
	var b1_y: float = floor_y + u * 3.0 - b1_h
	var b1: Rect2 = Rect2(Vector2(x, b1_y), Vector2(b1_w, b1_h))
	ci.draw_style_box(_sbox(card, u * 0.6, lw, border), b1)
	# Tape stripe across top center and down front.
	ci.draw_rect(Rect2(Vector2(b1.position.x + b1_w * 0.40, b1.position.y + 1.0), Vector2(b1_w * 0.20, u * 3.4)), tape, true)
	ci.draw_line(Vector2(b1.position.x + u * 0.8, b1.position.y + u * 1.4), Vector2(b1.end.x - u * 0.8, b1.position.y + u * 1.4),
		card_dark, maxf(1.1, u * 0.32), true)
	# Small shipping label square (no text).
	var lbl: Rect2 = Rect2(Vector2(b1.position.x + u * 1.6, b1.end.y - u * 3.2), Vector2(u * 3.4, u * 2.1))
	ci.draw_rect(lbl, Color(tape.r, tape.g, tape.b, 0.72), true)
	ci.draw_rect(lbl, Color(ink.r, ink.g, ink.b, 0.32), false, 1.0)

	# Small side box peeking next to the large box.
	var s_w: float = u * 5.8
	var s_h: float = u * 5.2
	var sr: Rect2 = Rect2(Vector2(b1.end.x - u * 1.2, floor_y + u * 3.2 - s_h), Vector2(s_w, s_h))
	ci.draw_style_box(_sbox(card.lightened(0.06), u * 0.5, lw, border), sr)
	ci.draw_rect(Rect2(Vector2(sr.position.x + s_w * 0.38, sr.position.y + 1.0), Vector2(s_w * 0.24, u * 2.0)), tape, true)

	# Top stacked cardboard box with slightly open flaps.
	var b2_w: float = u * 9.8
	var b2_h: float = u * 6.4
	var b2_x: float = x + u * 1.4
	var b2_y: float = b1_y - b2_h + u * 0.3
	var b2: Rect2 = Rect2(Vector2(b2_x, b2_y), Vector2(b2_w, b2_h))
	# Open back flap peeking up.
	var flap_l: PackedVector2Array = PackedVector2Array([
		Vector2(b2.position.x, b2.position.y + u * 0.3),
		Vector2(b2.position.x - u * 1.4, b2.position.y - u * 2.0),
		Vector2(b2.position.x + b2_w * 0.45, b2.position.y - u * 1.6),
		Vector2(b2.position.x + b2_w * 0.5, b2.position.y + u * 0.3),
	])
	var flap_r: PackedVector2Array = PackedVector2Array([
		Vector2(b2.position.x + b2_w * 0.5, b2.position.y + u * 0.3),
		Vector2(b2.position.x + b2_w * 0.58, b2.position.y - u * 1.8),
		Vector2(b2.end.x + u * 1.2, b2.position.y - u * 1.4),
		Vector2(b2.end.x, b2.position.y + u * 0.3),
	])
	ci.draw_colored_polygon(flap_l, card_dark)
	ci.draw_colored_polygon(flap_r, card.lightened(0.05))
	ci.draw_polyline(_closed(flap_l), border, lw * 0.85, true)
	ci.draw_polyline(_closed(flap_r), border, lw * 0.85, true)
	ci.draw_style_box(_sbox(card.lightened(0.04), u * 0.5, lw, border), b2)
	ci.draw_rect(Rect2(Vector2(b2.position.x + b2_w * 0.40, b2.position.y + 1.0), Vector2(b2_w * 0.20, u * 2.6)), tape, true)


static func _draw_rocking_horse(ci: CanvasItem, cx: float, base_y: float, u: float, night: bool,
		bg_col: Color, ink: Color) -> void:
	var wood: Color = _blanket(0, night).lerp(_blanket(4, night), 0.42).darkened(0.24 if night else 0.14)
	var wood_dark: Color = wood.darkened(0.18)
	var saddle: Color = _blanket(5, night).darkened(0.10 if night else 0.02)
	var mane: Color = bg_col.lerp(_blanket(4, night), 0.45) if not night else _pcolor("text", night).darkened(0.16)
	var border: Color = Color(ink.r, ink.g, ink.b, 0.65)
	var lw: float = maxf(1.2, u * 0.38)

	# Curved wooden rocker rail.
	var rocker_pts: PackedVector2Array = PackedVector2Array()
	var segs: int = 16
	for i: int in segs + 1:
		var t: float = float(i) / float(segs)
		var rx: float = cx + lerpf(-u * 7.8, u * 7.8, t)
		var curve: float = (t - 0.5) * 2.0
		var ry: float = base_y - (1.0 - curve * curve) * u * 0.1 - curve * curve * u * 2.2
		rocker_pts.append(Vector2(rx, ry))
	ci.draw_polyline(rocker_pts, wood_dark, maxf(2.2, u * 1.25), true)
	ci.draw_polyline(rocker_pts, border, maxf(1.0, u * 0.3), true)

	# Splayed wooden legs.
	var body_y: float = base_y - u * 6.2
	ci.draw_line(Vector2(cx - u * 3.2, body_y + u * 1.2), Vector2(cx - u * 5.2, base_y - u * 1.2), wood_dark, maxf(2.0, u * 1.15), true)
	ci.draw_line(Vector2(cx + u * 3.2, body_y + u * 1.2), Vector2(cx + u * 5.2, base_y - u * 1.2), wood_dark, maxf(2.0, u * 1.15), true)

	# Fluffy yarn tail on the right.
	var tail: PackedVector2Array = PackedVector2Array([
		Vector2(cx + u * 4.5, body_y - u * 0.6),
		Vector2(cx + u * 7.0, body_y - u * 0.2),
		Vector2(cx + u * 7.6, body_y + u * 2.4),
		Vector2(cx + u * 5.6, body_y + u * 2.0),
	])
	ci.draw_colored_polygon(tail, mane)
	ci.draw_polyline(_closed(tail), border, lw * 0.85, true)

	# Rounded horse torso.
	var body_r: Rect2 = Rect2(Vector2(cx - u * 4.8, body_y - u * 1.9), Vector2(u * 9.6, u * 3.8))
	ci.draw_style_box(_sbox(wood, u * 1.8, lw, border), body_r)
	# Painted rose saddle blanket across the middle.
	var sad_r: Rect2 = Rect2(Vector2(cx - u * 2.0, body_y - u * 2.0), Vector2(u * 4.0, u * 2.8))
	ci.draw_style_box(_sbox(saddle, u * 0.7, lw * 0.8, border), sad_r)

	# Neck and horse head facing left.
	var neck: PackedVector2Array = PackedVector2Array([
		Vector2(cx - u * 2.2, body_y - u * 1.4),
		Vector2(cx - u * 4.8, body_y - u * 6.6),
		Vector2(cx - u * 6.8, body_y - u * 5.8),
		Vector2(cx - u * 4.6, body_y - u * 0.4),
	])
	ci.draw_colored_polygon(neck, wood)
	ci.draw_polyline(_closed(neck), border, lw, true)

	# Mane tufts along the back of the neck.
	var mane_pts: PackedVector2Array = PackedVector2Array([
		Vector2(cx - u * 4.4, body_y - u * 6.4),
		Vector2(cx - u * 2.8, body_y - u * 5.2),
		Vector2(cx - u * 3.4, body_y - u * 4.0),
		Vector2(cx - u * 2.0, body_y - u * 2.8),
		Vector2(cx - u * 2.8, body_y - u * 1.8),
	])
	ci.draw_colored_polygon(mane_pts, mane)
	ci.draw_polyline(mane_pts, border, lw * 0.75, true)

	# Horse snout / head + wooden ear + eye dot + handle peg.
	var head: PackedVector2Array = PackedVector2Array([
		Vector2(cx - u * 4.6, body_y - u * 7.2),
		Vector2(cx - u * 8.4, body_y - u * 5.4),
		Vector2(cx - u * 7.8, body_y - u * 3.8),
		Vector2(cx - u * 4.4, body_y - u * 4.6),
	])
	ci.draw_colored_polygon(head, wood.lightened(0.05))
	ci.draw_polyline(_closed(head), border, lw, true)
	var ear: PackedVector2Array = PackedVector2Array([
		Vector2(cx - u * 5.4, body_y - u * 7.0),
		Vector2(cx - u * 4.8, body_y - u * 8.9),
		Vector2(cx - u * 3.9, body_y - u * 6.9),
	])
	ci.draw_colored_polygon(ear, wood)
	ci.draw_polyline(_closed(ear), border, lw * 0.8, true)
	ci.draw_circle(Vector2(cx - u * 5.8, body_y - u * 5.6), maxf(1.0, u * 0.42), border)
	# Little wooden handle dowel behind the head.
	ci.draw_line(Vector2(cx - u * 4.4, body_y - u * 5.6), Vector2(cx - u * 3.2, body_y - u * 5.9),
		wood_dark, maxf(1.4, u * 0.55), true)


static func _draw_keepsake_frame(ci: CanvasItem, pos: Vector2, u: float, night: bool,
		bg_col: Color, grid_col: Color, ink: Color) -> void:
	var fw: float = u * 7.4
	var fh: float = u * 8.6
	var frame_r: Rect2 = Rect2(pos, Vector2(fw, fh))
	var frame_col: Color = _blanket(0, night).lerp(_blanket(4, night), 0.35).darkened(0.30)
	var fill_col: Color = grid_col.lightened(0.16) if night else bg_col.darkened(0.02)
	ci.draw_style_box(_sbox(fill_col, u * 0.7, maxf(2.0, u * 0.7), frame_col), frame_r)
	# Minimalist star & house memory doodle inside frame.
	var c: Vector2 = frame_r.get_center()
	var art_col: Color = Color(ink.r, ink.g, ink.b, 0.52)
	var roof: PackedVector2Array = PackedVector2Array([
		c + Vector2(-u * 2.0, u * 0.2),
		c + Vector2(0.0, -u * 1.6),
		c + Vector2(u * 2.0, u * 0.2),
	])
	ci.draw_colored_polygon(roof, _blanket(0, night).darkened(0.12))
	ci.draw_rect(Rect2(c + Vector2(-u * 1.4, u * 0.2), Vector2(u * 2.8, u * 1.9)), _blanket(4, night), true)
	ci.draw_rect(Rect2(c + Vector2(-u * 1.4, u * 0.2), Vector2(u * 2.8, u * 1.9)), art_col, false, 1.0)
	ci.draw_circle(c + Vector2(u * 1.4, -u * 1.9), u * 0.55, _blanket(4, night))


static func _draw_attic_plant(ci: CanvasItem, base: Vector2, u: float, night: bool, ink: Color) -> void:
	var leaf: Color = _pcolor("positive", night).darkened(0.10 if night else 0.02)
	var leaves: Array[Vector2] = [
		Vector2(-2.6, -7.2), Vector2(-1.1, -10.4), Vector2(0.8, -10.8),
		Vector2(2.6, -8.4), Vector2(0.0, -7.6),
	]
	for i: int in leaves.size():
		var col: Color = leaf if i % 2 == 0 else leaf.darkened(0.10)
		ci.draw_colored_polygon(_ellipse(base + leaves[i] * u, Vector2(u * 1.5, u * 2.4), 12), col)
	var pot: PackedVector2Array = PackedVector2Array([
		base + Vector2(-u * 2.7, -u * 4.8),
		base + Vector2(u * 2.7, -u * 4.8),
		base + Vector2(u * 2.0, 0.0),
		base + Vector2(-u * 2.0, 0.0),
	])
	var pot_col: Color = _blanket(0, night).darkened(0.18)
	ci.draw_colored_polygon(pot, pot_col)
	ci.draw_polyline(_closed(pot), Color(ink.r, ink.g, ink.b, 0.48), maxf(1.2, u * 0.35), true)
	ci.draw_line(base + Vector2(-u * 3.1, -u * 4.8), base + Vector2(u * 3.1, -u * 4.8),
		pot_col.darkened(0.14), maxf(1.5, u * 0.6), true)


static func _draw_sill_keepsakes(ci: CanvasItem, win_r: Rect2, u: float, night: bool,
		lamp_col: Color, ink: Color) -> void:
	var sill_y: float = win_r.end.y - u * 0.4
	var lw: float = maxf(1.1, u * 0.34)
	var border: Color = Color(ink.r, ink.g, ink.b, 0.55)

	# Vintage wind-up music box on the left of the sill (EK A: müzik kutusu).
	var mx: float = win_r.position.x + win_r.size.x * 0.14
	var m_r: Rect2 = Rect2(Vector2(mx, sill_y - u * 2.7), Vector2(u * 4.4, u * 2.7))
	var box_col: Color = _blanket(2, night).darkened(0.16 if night else 0.08)
	ci.draw_style_box(_sbox(box_col, u * 0.5, lw, border), m_r)
	var brass: Color = lamp_col.darkened(0.18 if not night else 0.08)
	# Tiny wind-up key sticking out on the right side.
	ci.draw_line(Vector2(m_r.end.x, sill_y - u * 1.4), Vector2(m_r.end.x + u * 1.1, sill_y - u * 1.4), brass, lw, true)
	ci.draw_arc(Vector2(m_r.end.x + u * 1.5, sill_y - u * 1.4), u * 0.55, 0.0, TAU, 10, brass, lw, true)
	# Clasp dot.
	ci.draw_circle(Vector2(mx + u * 2.2, sill_y - u * 1.4), maxf(1.0, u * 0.38), brass)

	# Tiny trailing ivy pot on the right side of the sill.
	var px: float = win_r.position.x + win_r.size.x * 0.78
	var leaf: Color = _pcolor("positive", night).darkened(0.08 if night else 0.0)
	ci.draw_circle(Vector2(px - u * 0.9, sill_y - u * 2.8), u * 0.9, leaf)
	ci.draw_circle(Vector2(px + u * 0.8, sill_y - u * 3.1), u * 0.85, leaf.darkened(0.10))
	ci.draw_circle(Vector2(px, sill_y - u * 3.7), u * 0.8, leaf.lightened(0.08))
	var pot: PackedVector2Array = PackedVector2Array([
		Vector2(px - u * 1.4, sill_y - u * 2.2), Vector2(px + u * 1.4, sill_y - u * 2.2),
		Vector2(px + u * 1.0, sill_y), Vector2(px - u * 1.0, sill_y),
	])
	ci.draw_colored_polygon(pot, _blanket(0, night).darkened(0.16))
	ci.draw_polyline(_closed(pot), border, lw, true)


static func _draw_kutu_kral_and_blocks(ci: CanvasItem, center: Vector2, u: float, night: bool,
		bg_col: Color, text_col: Color, lamp_col: Color, ink: Color) -> void:
	var lw: float = maxf(1.35, u * 0.40)
	var border: Color = Color(ink.r, ink.g, ink.b, 0.65)

	# Toy wooden blocks + small yarn ball beside the box bed.
	var bx: float = center.x - u * 12.2
	var by: float = center.y + u * 2.6
	var blk1: Rect2 = Rect2(Vector2(bx, by - u * 2.4), Vector2(u * 2.5, u * 2.4))
	var blk2: Rect2 = Rect2(Vector2(bx + u * 2.8, by - u * 2.2), Vector2(u * 2.4, u * 2.2))
	var blk3: Rect2 = Rect2(Vector2(bx + u * 1.3, by - u * 4.5), Vector2(u * 2.3, u * 2.2))
	ci.draw_style_box(_sbox(_blanket(5, night), u * 0.35, lw * 0.75, border), blk1)
	ci.draw_style_box(_sbox(_blanket(3, night), u * 0.35, lw * 0.75, border), blk2)
	ci.draw_style_box(_sbox(_blanket(4, night), u * 0.35, lw * 0.75, border), blk3)

	# Low open cardboard-box cat bed (Kutu Kral refuses to leave his box!).
	var card: Color = _blanket(4, night).lerp(_blanket(0, night), 0.35).darkened(0.22 if night else 0.12)
	var card_inside: Color = card.darkened(0.20)
	var cushion: Color = _blanket(0, night).lightened(0.12 if not night else 0.0)
	var bw: float = u * 17.0
	var bh: float = u * 4.6
	var rim_y: float = center.y - u * 1.6
	var bot_y: float = rim_y + bh

	# Back wall of cardboard box + cozy blanket lining.
	ci.draw_style_box(_sbox(card_inside, u * 0.6, lw * 0.85, border),
		Rect2(Vector2(center.x - bw * 0.48, rim_y - u * 2.0), Vector2(bw * 0.96, u * 3.0)))
	ci.draw_colored_polygon(_ellipse(Vector2(center.x, rim_y - u * 0.2), Vector2(bw * 0.44, u * 2.1), 24), cushion)

	# Kutu Kral: plush blue-grey British Shorthair with a tiny golden crown!
	var blue_base: Color = _blanket(3, night).lerp(text_col if not night else bg_col.lightened(0.45), 0.42)
	var fur: Color = Color.from_hsv(blue_base.h, clampf(blue_base.s * 0.55, 0.12, 0.32), 0.62 if night else 0.68, 1.0)
	var fur_dark: Color = fur.darkened(0.18)
	var fur_light: Color = fur.lightened(0.18)
	var c: Vector2 = Vector2(center.x + u * 1.2, rim_y - u * 1.2)

	var body: PackedVector2Array = _ellipse(c, Vector2(u * 6.0, u * 3.5), 28)
	ci.draw_colored_polygon(body, fur)
	ci.draw_polyline(_closed(body), ink, lw, true)

	# Plush blue-grey tail curled over the rim.
	var tail: PackedVector2Array = PackedVector2Array()
	for i: int in 11:
		var a: float = lerpf(-0.25, 1.55, float(i) / 10.0)
		tail.append(c + Vector2(cos(a) * u * 5.2, sin(a) * u * 2.4))
	ci.draw_polyline(tail, fur_dark, u * 1.45, true)

	# Round plush British Shorthair head & small rounded triangular ears.
	var head_c: Vector2 = c + Vector2(-u * 4.4, -u * 1.2)
	var ear_l: PackedVector2Array = PackedVector2Array([
		head_c + Vector2(-u * 2.8, -u * 0.9), head_c + Vector2(-u * 2.2, -u * 3.6), head_c + Vector2(-u * 0.5, -u * 2.1),
	])
	var ear_r: PackedVector2Array = PackedVector2Array([
		head_c + Vector2(u * 0.4, -u * 2.2), head_c + Vector2(u * 2.0, -u * 3.6), head_c + Vector2(u * 2.7, -u * 1.0),
	])
	ci.draw_colored_polygon(ear_l, fur)
	ci.draw_colored_polygon(ear_r, fur)
	ci.draw_polyline(_closed(ear_l), ink, lw, true)
	ci.draw_polyline(_closed(ear_r), ink, lw, true)

	var head: PackedVector2Array = _ellipse(head_c, Vector2(u * 3.4, u * 2.9), 26)
	ci.draw_colored_polygon(head, fur)
	ci.draw_colored_polygon(_ellipse(head_c + Vector2(0.0, u * 1.0), Vector2(u * 1.7, u * 1.0), 14), fur_light)
	ci.draw_polyline(_closed(head), ink, lw, true)

	# Closed sleepy eyes & blush.
	ci.draw_arc(head_c + Vector2(-u * 1.2, u * 0.05), u * 0.72, 0.2, PI - 0.2, 8, ink, lw, true)
	ci.draw_arc(head_c + Vector2(u * 1.2, u * 0.05), u * 0.72, 0.2, PI - 0.2, 8, ink, lw, true)
	var blush: Color = _blanket(5, night)
	ci.draw_circle(head_c + Vector2(-u * 2.0, u * 1.05), u * 0.58, Color(blush.r, blush.g, blush.b, 0.60))
	ci.draw_circle(head_c + Vector2(u * 2.0, u * 1.05), u * 0.58, Color(blush.r, blush.g, blush.b, 0.60))

	# Tiny golden crown sitting proudly between Kutu Kral's ears!
	var gold: Color = lamp_col if night else _blanket(4, night).darkened(0.06)
	var crown_base_y: float = head_c.y - u * 2.6
	var crown: PackedVector2Array = PackedVector2Array([
		Vector2(head_c.x - u * 1.35, crown_base_y),
		Vector2(head_c.x - u * 1.55, crown_base_y - u * 1.8),
		Vector2(head_c.x - u * 0.65, crown_base_y - u * 0.9),
		Vector2(head_c.x, crown_base_y - u * 2.15),
		Vector2(head_c.x + u * 0.65, crown_base_y - u * 0.9),
		Vector2(head_c.x + u * 1.55, crown_base_y - u * 1.8),
		Vector2(head_c.x + u * 1.35, crown_base_y),
	])
	ci.draw_colored_polygon(crown, gold)
	ci.draw_polyline(_closed(crown), border, maxf(1.0, u * 0.30), true)
	ci.draw_circle(Vector2(head_c.x, crown_base_y - u * 0.55), maxf(0.9, u * 0.32), _pcolor("warning", night))

	# Front wall & side folded flaps of the cardboard box bed (drawn over lower body so cat sits inside).
	var front_r: Rect2 = Rect2(Vector2(center.x - bw * 0.5, rim_y), Vector2(bw, bh))
	ci.draw_style_box(_sbox(card, u * 0.6, lw, border), front_r)
	# Tape stripe down the front center of the box bed.
	var tape_col: Color = bg_col.lerp(_blanket(4, night), 0.50) if not night else _blanket(4, night).darkened(0.24)
	ci.draw_rect(Rect2(Vector2(center.x - u * 1.5, rim_y + 1.0), Vector2(u * 3.0, bh - 2.0)), Color(tape_col.r, tape_col.g, tape_col.b, 0.72), true)
	# Side folded-out flaps.
	var side_l: PackedVector2Array = PackedVector2Array([
		Vector2(front_r.position.x, rim_y),
		Vector2(front_r.position.x - u * 1.8, rim_y + u * 1.4),
		Vector2(front_r.position.x - u * 1.4, rim_y + u * 3.0),
		Vector2(front_r.position.x, rim_y + u * 2.2),
	])
	var side_r: PackedVector2Array = PackedVector2Array([
		Vector2(front_r.end.x, rim_y),
		Vector2(front_r.end.x + u * 1.8, rim_y + u * 1.4),
		Vector2(front_r.end.x + u * 1.4, rim_y + u * 3.0),
		Vector2(front_r.end.x, rim_y + u * 2.2),
	])
	ci.draw_colored_polygon(side_l, card.lightened(0.06))
	ci.draw_colored_polygon(side_r, card.lightened(0.06))
	ci.draw_polyline(_closed(side_l), border, lw * 0.85, true)
	ci.draw_polyline(_closed(side_r), border, lw * 0.85, true)
	# Soft shadow under box base.
	ci.draw_line(Vector2(front_r.position.x + u * 0.6, bot_y + u * 0.4), Vector2(front_r.end.x - u * 0.6, bot_y + u * 0.4),
		Color(ink.r, ink.g, ink.b, 0.18), maxf(1.4, u * 0.5), true)

	_draw_sleep_zs(ci, head_c + Vector2(u * 2.6, -u * 4.9), u * 0.92, ink, lw)


static func _draw_toy_chest_bed(ci: CanvasItem, center: Vector2, u: float, night: bool,
		bg_col: Color, lamp_col: Color, ink: Color) -> void:
	# Stage 50 final bed: vintage open wooden toy chest lined with quilt & pillow and a snoozing kitten.
	var wood: Color = _blanket(0, night).lerp(_blanket(4, night), 0.30).darkened(0.34 if night else 0.24)
	var wood_light: Color = wood.lightened(0.10)
	var brass: Color = lamp_col.darkened(0.28 if not night else 0.16)
	var border: Color = Color(ink.r, ink.g, ink.b, 0.65)
	var lw: float = maxf(1.3, u * 0.38)
	var hw: float = u * 7.6
	var base_y: float = center.y + u * 2.8
	var rim_y: float = base_y - u * 5.8

	# Propped-open hinged wooden chest lid behind the bed.
	var lid_r: Rect2 = Rect2(Vector2(center.x - hw, rim_y - u * 5.6), Vector2(hw * 2.0, u * 5.6))
	var lid_box: StyleBoxFlat = _sbox(wood.darkened(0.08), 0.0, lw, border)
	lid_box.corner_radius_top_left = maxi(3, int(u * 1.4))
	lid_box.corner_radius_top_right = maxi(3, int(u * 1.4))
	ci.draw_style_box(lid_box, lid_r)
	# Brass straps on open lid.
	var strap_xs: Array[float] = [center.x - hw + u * 2.0, center.x + hw - u * 3.1]
	for sx: float in strap_xs:
		ci.draw_rect(Rect2(Vector2(sx, lid_r.position.y + u * 0.4), Vector2(u * 1.1, lid_r.size.y - u * 0.6)), brass, true)

	# Plush pillow and pastel quilt poking up out of the toy chest.
	var pillow_col: Color = _blanket(2, night)
	var quilt_col: Color = _blanket(1, night)
	var pil: PackedVector2Array = _ellipse(Vector2(center.x - u * 3.8, rim_y - u * 1.6), Vector2(u * 3.1, u * 2.2), 18)
	ci.draw_colored_polygon(pil, pillow_col)
	ci.draw_polyline(_closed(pil), border, lw * 0.85, true)
	ci.draw_colored_polygon(_ellipse(Vector2(center.x + u * 0.8, rim_y - u * 0.4), Vector2(u * 6.4, u * 2.2), 20), quilt_col)

	# Curled cream-ginger kitten sleeping happily in the toy-chest bed.
	var k_fur: Color = _blanket(4, night).lerp(bg_col, 0.36) if not night else _pcolor("text", night).darkened(0.08)
	var k_ear: Color = _blanket(0, night).darkened(0.14)
	var kc: Vector2 = Vector2(center.x + u * 1.6, rim_y - u * 1.2)
	var kbody: PackedVector2Array = _ellipse(kc, Vector2(u * 4.0, u * 2.2), 20)
	ci.draw_colored_polygon(kbody, k_fur)
	ci.draw_polyline(_closed(kbody), ink, lw, true)
	var kh: Vector2 = Vector2(center.x - u * 1.8, rim_y - u * 1.9)
	var kel: PackedVector2Array = PackedVector2Array([
		kh + Vector2(-u * 2.0, -u * 0.6), kh + Vector2(-u * 1.6, -u * 3.0), kh + Vector2(-u * 0.3, -u * 1.6),
	])
	var ker: PackedVector2Array = PackedVector2Array([
		kh + Vector2(u * 0.2, -u * 1.6), kh + Vector2(u * 1.5, -u * 3.0), kh + Vector2(u * 1.9, -u * 0.6),
	])
	ci.draw_colored_polygon(kel, k_ear)
	ci.draw_colored_polygon(ker, k_ear)
	ci.draw_polyline(_closed(kel), ink, lw * 0.9, true)
	ci.draw_polyline(_closed(ker), ink, lw * 0.9, true)
	var khead: PackedVector2Array = _ellipse(kh, Vector2(u * 2.4, u * 2.0), 18)
	ci.draw_colored_polygon(khead, k_fur)
	ci.draw_polyline(_closed(khead), ink, lw, true)
	ci.draw_arc(kh + Vector2(-u * 0.85, u * 0.1), u * 0.58, 0.2, PI - 0.2, 7, ink, lw * 0.9, true)
	ci.draw_arc(kh + Vector2(u * 0.85, u * 0.1), u * 0.58, 0.2, PI - 0.2, 7, ink, lw * 0.9, true)
	var blush: Color = _blanket(5, night)
	ci.draw_circle(kh + Vector2(-u * 1.4, u * 0.8), u * 0.45, Color(blush.r, blush.g, blush.b, 0.62))
	ci.draw_circle(kh + Vector2(u * 1.4, u * 0.8), u * 0.45, Color(blush.r, blush.g, blush.b, 0.62))

	# Front wooden chest body with brass bands and lock plate.
	var body_r: Rect2 = Rect2(Vector2(center.x - hw, rim_y), Vector2(hw * 2.0, base_y - rim_y))
	ci.draw_style_box(_sbox(wood, u * 0.7, lw, border), body_r)
	ci.draw_line(Vector2(body_r.position.x + u * 0.6, rim_y + u * 2.9), Vector2(body_r.end.x - u * 0.6, rim_y + u * 2.9),
		wood.darkened(0.18), maxf(1.0, u * 0.30), true)
	for sx: float in strap_xs:
		ci.draw_rect(Rect2(Vector2(sx, rim_y + 1.0), Vector2(u * 1.1, body_r.size.y - 2.0)), brass, true)
	# Top wooden trim rim and brass clasp.
	ci.draw_style_box(_sbox(wood_light, u * 0.4, lw * 0.8, border),
		Rect2(Vector2(center.x - hw - u * 0.4, rim_y - u * 0.4), Vector2((hw + u * 0.4) * 2.0, u * 1.2)))
	ci.draw_style_box(_sbox(brass, u * 0.4, 1.0, border),
		Rect2(Vector2(center.x - u * 1.1, rim_y + u * 0.3), Vector2(u * 2.2, u * 2.0)))

	# Draped quilt corner hanging over the right rim of the chest.
	var drape: PackedVector2Array = PackedVector2Array([
		Vector2(center.x + u * 2.8, rim_y - u * 0.4),
		Vector2(center.x + u * 6.4, rim_y - u * 0.4),
		Vector2(center.x + u * 5.6, rim_y + u * 2.6),
		Vector2(center.x + u * 3.4, rim_y + u * 2.1),
	])
	ci.draw_colored_polygon(drape, quilt_col)
	ci.draw_polyline(_closed(drape), border, lw * 0.8, true)

	_draw_sleep_zs(ci, kh + Vector2(u * 1.9, -u * 3.5), u * 0.78, ink, lw)


static func _draw_attic_lamp(ci: CanvasItem, x: float, shade_y: float, base_y: float, u: float,
		night: bool, lamp_col: Color, ink: Color) -> void:
	var brass: Color = lamp_col.darkened(0.34 if night else 0.40)
	var pole_w: float = maxf(2.0, u * 0.78)
	var top_w: float = u * 3.2
	var bot_w: float = u * 6.4
	var sh: float = u * 5.6

	# Light cone on the attic floor at night.
	if night:
		var cone: PackedVector2Array = PackedVector2Array([
			Vector2(x - bot_w, shade_y + sh * 0.5),
			Vector2(x + bot_w, shade_y + sh * 0.5),
			Vector2(x + bot_w * 2.0, base_y),
			Vector2(x - bot_w * 2.0, base_y),
		])
		ci.draw_colored_polygon(cone, Color(lamp_col.r, lamp_col.g, lamp_col.b, 0.11))

	# Standing brass pole and rounded antique foot.
	ci.draw_line(Vector2(x, shade_y + sh * 0.4), Vector2(x, base_y), brass, pole_w, true)
	ci.draw_style_box(_sbox(brass.darkened(0.12), u * 1.0),
		Rect2(Vector2(x - u * 3.5, base_y - u * 1.1), Vector2(u * 7.0, u * 1.8)))
	ci.draw_circle(Vector2(x, shade_y - sh * 0.5 - u * 0.5), u * 0.65, brass)

	# Warm pleated fabric shade.
	var shade_col: Color = lamp_col if night else _blanket(4, night).lerp(_blanket(0, night), 0.35)
	var shade: PackedVector2Array = PackedVector2Array([
		Vector2(x - top_w, shade_y - sh * 0.5),
		Vector2(x + top_w, shade_y - sh * 0.5),
		Vector2(x + bot_w, shade_y + sh * 0.5),
		Vector2(x - bot_w, shade_y + sh * 0.5),
	])
	ci.draw_colored_polygon(shade, shade_col)
	# Soft pleat lines.
	var pleat_col: Color = shade_col.darkened(0.16)
	for i: int in range(-1, 2):
		var f: float = float(i) * 0.45
		ci.draw_line(Vector2(x + top_w * f, shade_y - sh * 0.46), Vector2(x + bot_w * f, shade_y + sh * 0.46),
			pleat_col, maxf(1.0, u * 0.28), true)
	ci.draw_polyline(_closed(shade), ink, maxf(1.3, u * 0.38), true)


static func _draw_string_lights(ci: CanvasItem, w: float, h: float, u: float, night: bool,
		lamp_col: Color, text_col: Color) -> void:
	var count: int = 9
	var wire: Color = Color(text_col.r, text_col.g, text_col.b, 0.32)
	var pts: PackedVector2Array = PackedVector2Array()
	for i: int in count + 1:
		var t: float = float(i) / float(count)
		pts.append(Vector2(w * 0.14 + t * w * 0.72, h * 0.08 + sin(t * PI) * h * 0.045))
	ci.draw_polyline(pts, wire, 1.5, true)
	for i: int in range(1, count):
		var bulb: Color = lamp_col if night else _blanket(i, night)
		var bc: Vector2 = pts[i] + Vector2(0.0, u * 1.05)
		if night:
			_draw_glow(ci, bc, u * 3.2, lamp_col, 0.32)
		ci.draw_circle(bc, u * 1.0, bulb)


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
