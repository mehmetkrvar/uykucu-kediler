class_name RoomArtGarden
extends RefCounted

## Day 16 (design 8.2 / EK A room 4): Garden main menu vignette.
## Lawn under an open sky with a cottage wall and its shuttered window, garden lantern (stage 1),
## gingham picnic blanket (10), picket fence, apple tree and garden bench (20), flower border,
## window box, flower pot and watering can (30), wicker basket, ball and a butterfly with Papatya
## napping (calico with a daisy behind the ear, 40), flowery hammock with a sleeping kitten and warm
## string lights (50). Drawn with Palette and RoomTheme colours only, never contains text.

const PaletteScript = preload("res://scripts/autoload/palette.gd")
const ROOM_INDEX: int = 3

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

	var cot_w: float = minf(w * 0.25, u * 27.0)
	var lamp_x: float = w * 0.93
	var lamp_top: float = maxf(h * 0.30, floor_y - u * 20.0)
	var tree_x: float = w * 0.60
	var post_x: float = minf(w * 0.85, lamp_x - u * 7.0)
	var picnic_c: Vector2 = Vector2(w * 0.45, floor_y + u * 10.8)
	var picnic_half: Vector2 = Vector2(minf(w * 0.21, u * 14.5), u * 4.8)

	_draw_sky(ci, w, floor_y, u, night, bg_col, lamp_col)
	_draw_lawn(ci, w, h, floor_y, u, night)

	# Warm lantern glow over the lawn at night.
	if night:
		var glow_r: float = minf(u * 24.0, (w - lamp_x + u * 14.0) * 1.4)
		_draw_glow(ci, Vector2(lamp_x, lamp_top + u * 2.5), glow_r, lamp_col, 0.30)

	_draw_cottage(ci, cot_w, floor_y, h, u, night, bg_col, grid_col, lamp_col, ink, stage >= 30)

	if stage >= 50:
		_draw_string_lights(ci, w, h, u, night, lamp_col, text_col)
	if stage >= 20:
		_draw_fence(ci, cot_w, w, floor_y, u, night, bg_col, grid_col, ink)
	if stage >= 30:
		_draw_flower_border(ci, cot_w, tree_x, post_x, lamp_x, floor_y, u, night, bg_col, ink)
	if stage >= 20:
		_draw_tree(ci, tree_x, floor_y, u, night, ink, stage >= 30)
		_draw_bench(ci, cot_w + u * 11.0, floor_y, u, night, ink)
	if stage >= 10:
		_draw_picnic_blanket(ci, picnic_c, picnic_half, u, night, bg_col, ink)
	if stage >= 30:
		_draw_flower_pot(ci, Vector2(cot_w * 0.40, floor_y + u * 9.0), u, night, bg_col, ink)
		_draw_watering_can(ci, Vector2(cot_w * 0.80, floor_y + u * 10.4), u, night, ink)
	if stage >= 50:
		_draw_hammock(ci, tree_x, post_x, floor_y, u, night, bg_col, ink)
	if stage >= 40:
		_draw_papatya_basket(ci, picnic_c + Vector2(-u * 1.5, -u * 0.8), u, night, bg_col, ink)
		_draw_ball(ci, picnic_c + Vector2(picnic_half.x - u * 3.0, u * 1.2), u, night, ink)
		_draw_butterfly(ci, Vector2(picnic_c.x + u * 9.0, floor_y - u * 3.5), u, night, ink)
	if stage >= 30 and night:
		_draw_fireflies(ci, w, floor_y, u, lamp_col)

	_draw_lantern(ci, lamp_x, lamp_top, floor_y + u * 4.0, u, night, lamp_col, ink)


static func _draw_sky(ci: CanvasItem, w: float, floor_y: float, u: float, night: bool,
		bg_col: Color, lamp_col: Color) -> void:
	var sky: Color = _blanket(3, night).lerp(bg_col, 0.55) if not night \
		else bg_col.lerp(_blanket(3, night), 0.10).darkened(0.16)
	var box: StyleBoxFlat = _sbox(sky, 0.0)
	box.corner_radius_top_left = 22
	box.corner_radius_top_right = 22
	box.corner_detail = 10
	ci.draw_style_box(box, Rect2(Vector2(2.0, 2.0), Vector2(maxf(2.0, w - 4.0), maxf(2.0, floor_y - 2.0))))

	# Sun with a soft halo and two clouds by day, a crescent moon and stars at night.
	var cel: Vector2 = Vector2(w * 0.40, floor_y * 0.26)
	if night:
		ci.draw_circle(cel, u * 3.4, lamp_col)
		ci.draw_circle(cel + Vector2(u * 1.4, -u * 1.0), u * 2.9, sky)
		var stars: Array[Vector2] = [
			Vector2(0.30, 0.16), Vector2(0.50, 0.30), Vector2(0.58, 0.12), Vector2(0.70, 0.36),
			Vector2(0.80, 0.18), Vector2(0.46, 0.52), Vector2(0.90, 0.48),
		]
		for i: int in stars.size():
			var sr: float = u * (0.62 if i % 2 == 0 else 0.45)
			ci.draw_circle(Vector2(w * stars[i].x, floor_y * stars[i].y), sr, Color(lamp_col, 0.85))
	else:
		var sun: Color = _blanket(4, night)
		ci.draw_circle(cel, u * 5.0, Color(sun, 0.35))
		ci.draw_circle(cel, u * 3.6, sun)
		var cloud: Color = Color(1.0, 1.0, 1.0, 0.85)
		var clouds: Array[Vector2] = [Vector2(w * 0.53, floor_y * 0.36), Vector2(w * 0.78, floor_y * 0.20)]
		for i: int in clouds.size():
			var cc: Vector2 = clouds[i]
			var s: float = 1.0 if i == 0 else 0.8
			ci.draw_circle(cc, u * 2.5 * s, cloud)
			ci.draw_circle(cc + Vector2(u * 2.7 * s, u * 0.6 * s), u * 1.9 * s, cloud)
			ci.draw_circle(cc + Vector2(-u * 2.5 * s, u * 0.7 * s), u * 1.8 * s, cloud)

	# Two soft distant hills on the horizon.
	var leaf: Color = _pcolor("positive", night)
	var hill_a: Color = leaf.lerp(sky, 0.66)
	var hill_b: Color = leaf.lerp(sky, 0.56)
	ci.draw_colored_polygon(_half_ellipse(Vector2(w * 0.28, floor_y + 1.0), Vector2(w * 0.25, u * 7.5), 24), hill_a)
	ci.draw_colored_polygon(_half_ellipse(Vector2(w * 0.73, floor_y + 1.0), Vector2(w * 0.25, u * 10.0), 24), hill_b)


static func _draw_lawn(ci: CanvasItem, w: float, h: float, floor_y: float, u: float, night: bool) -> void:
	var floor_w: float = maxf(w - 4.0, 2.0)
	var floor_h: float = maxf(h - floor_y - 2.0, 2.0)
	var corner_r: int = int(minf(22.0, minf(floor_w * 0.5, floor_h)))
	var cols: PackedColorArray = RoomTheme.floor_colors(ROOM_INDEX, night)
	var grass: Color = cols[0].lightened(0.05) if night else cols[0]
	var grass_alt: Color = cols[1]

	var floor_box: StyleBoxFlat = _sbox(grass, 0.0)
	floor_box.corner_radius_bottom_left = corner_r
	floor_box.corner_radius_bottom_right = corner_r
	floor_box.corner_detail = 10
	ci.draw_style_box(floor_box, Rect2(Vector2(2.0, floor_y), Vector2(floor_w, floor_h)))
	# Slightly deeper grass right under the horizon.
	ci.draw_rect(Rect2(Vector2(2.0, floor_y), Vector2(floor_w, minf(u * 2.4, floor_h * 0.25))), grass_alt, true)

	# A few tiny grass tufts scattered over the lawn.
	var leaf: Color = _pcolor("positive", night)
	var tuft_col: Color = Color(leaf.lerp(grass, 0.30), 0.85)
	var tufts: Array[Vector2] = [
		Vector2(0.05, 0.50), Vector2(0.16, 0.82), Vector2(0.29, 0.40), Vector2(0.36, 0.88),
		Vector2(0.62, 0.52), Vector2(0.70, 0.84), Vector2(0.80, 0.42), Vector2(0.92, 0.76),
	]
	var blades: Array[Vector3] = [Vector3(-0.9, -0.7, 1.4), Vector3(0.0, 0.2, 2.1), Vector3(0.9, 0.8, 1.5)]
	for t: Vector2 in tufts:
		var p: Vector2 = Vector2(w * t.x, floor_y + floor_h * t.y)
		for b: Vector3 in blades:
			var root: Vector2 = p + Vector2(b.x * u * 0.5, 0.0)
			ci.draw_colored_polygon(PackedVector2Array([
				root + Vector2(-u * 0.32, 0.0), root + Vector2(u * 0.32, 0.0), root + Vector2(b.y * u, -b.z * u),
			]), tuft_col)


static func _draw_cottage(ci: CanvasItem, cw: float, floor_y: float, h: float, u: float, night: bool,
		bg_col: Color, grid_col: Color, lamp_col: Color, ink: Color, window_box: bool) -> void:
	var roof_y: float = maxf(h * 0.08, floor_y - u * 34.0)
	var roof_end_x: float = cw + u * 3.5
	var roof_drop: float = u * 5.5
	var roof_th: float = u * 3.6
	var wall_col: Color = bg_col.lerp(_blanket(4, night), 0.24) if not night else grid_col.lightened(0.10)
	var border: Color = Color(ink, 0.55)
	var line_w: float = maxf(1.3, u * 0.40)

	# Plaster wall under the roof line.
	var wall_top_l: float = roof_y + roof_th
	var wall_top_r: float = wall_top_l + roof_drop * (cw - 2.0) / maxf(1.0, roof_end_x - 2.0)
	var wall: PackedVector2Array = PackedVector2Array([
		Vector2(2.0, wall_top_l), Vector2(cw, wall_top_r), Vector2(cw, floor_y), Vector2(2.0, floor_y),
	])
	ci.draw_colored_polygon(wall, wall_col)
	ci.draw_line(Vector2(cw, wall_top_r), Vector2(cw, floor_y), border, line_w, true)
	# Stone footing along the bottom.
	var foot_h: float = u * 2.4
	ci.draw_rect(Rect2(Vector2(2.0, floor_y - foot_h), Vector2(cw - 2.0, foot_h)), wall_col.darkened(0.12), true)
	var stone_w: float = u * 4.2
	var sx: float = 2.0 + u * 2.6
	while sx < cw - u * 0.5:
		ci.draw_line(Vector2(sx, floor_y - foot_h), Vector2(sx, floor_y), Color(ink, 0.20), maxf(1.0, u * 0.28), true)
		sx += stone_w

	# Terracotta roof edge sloping toward the garden.
	var tile: Color = _blanket(0, night).darkened(0.20 if night else 0.14)
	var roof: PackedVector2Array = PackedVector2Array([
		Vector2(2.0, roof_y), Vector2(roof_end_x, roof_y + roof_drop),
		Vector2(roof_end_x, roof_y + roof_drop + roof_th), Vector2(2.0, roof_y + roof_th),
	])
	ci.draw_colored_polygon(roof, tile)
	for i: int in 4:
		var t: float = (float(i) + 0.6) / 4.4
		var p: Vector2 = Vector2(2.0, roof_y).lerp(Vector2(roof_end_x, roof_y + roof_drop), t)
		ci.draw_line(p + Vector2(0.0, u * 0.4), p + Vector2(0.0, roof_th - u * 0.3), tile.darkened(0.18), maxf(1.0, u * 0.32), true)
	ci.draw_polyline(_closed(roof), border, line_w, true)

	# Shuttered window, warmly lit from inside at night.
	var cx: float = 2.0 + (cw - 2.0) * 0.5
	var ww: float = minf((cw - 2.0) * 0.44, u * 12.0)
	var wh: float = minf(u * 12.0, maxf(u * 6.0, floor_y - foot_h - wall_top_r - u * 9.0))
	var wy: float = wall_top_r + u * 4.0
	var win_r: Rect2 = Rect2(Vector2(cx - ww * 0.5, wy), Vector2(ww, wh))
	var frame_col: Color = _blanket(0, night).lerp(_blanket(4, night), 0.4).darkened(0.34 if night else 0.28)
	var shutter_col: Color = _pcolor("positive", night).darkened(0.26 if night else 0.10)
	var shutter_w: float = ww * 0.38
	var sides: Array[int] = [-1, 1]
	for side: int in sides:
		var sxp: float = win_r.position.x - shutter_w - u * 0.4 if side < 0 else win_r.end.x + u * 0.4
		var sr: Rect2 = Rect2(Vector2(sxp, wy), Vector2(shutter_w, wh))
		ci.draw_style_box(_sbox(shutter_col, u * 0.5, line_w * 0.8, border), sr)
		for k: int in 3:
			var ly: float = wy + wh * (0.25 + float(k) * 0.25)
			ci.draw_line(Vector2(sr.position.x + u * 0.6, ly), Vector2(sr.end.x - u * 0.6, ly),
				shutter_col.darkened(0.22), maxf(1.0, u * 0.32), true)

	var glass: Color = lamp_col if night else _blanket(3, night).lightened(0.30)
	var win_box: StyleBoxFlat = _sbox(glass, u * 0.6, maxf(2.0, u * 1.1), frame_col)
	ci.draw_style_box(win_box, win_r)
	if night:
		# Soft curtain silhouettes against the lamp-lit room.
		var drape: Color = Color(_blanket(5, night).darkened(0.18), 0.75)
		var inset: float = maxf(2.0, u * 1.1)
		var left_drape: PackedVector2Array = PackedVector2Array([
			win_r.position + Vector2(inset, inset), win_r.position + Vector2(inset + ww * 0.30, inset),
			win_r.position + Vector2(inset + ww * 0.12, wh - inset), win_r.position + Vector2(inset, wh - inset),
		])
		var right_drape: PackedVector2Array = PackedVector2Array([
			Vector2(win_r.end.x - inset, wy + inset), Vector2(win_r.end.x - inset - ww * 0.30, wy + inset),
			Vector2(win_r.end.x - inset - ww * 0.12, win_r.end.y - inset), Vector2(win_r.end.x - inset, win_r.end.y - inset),
		])
		ci.draw_colored_polygon(left_drape, drape)
		ci.draw_colored_polygon(right_drape, drape)
	else:
		# Diagonal glint on the glass.
		var glint: Color = Color(1.0, 1.0, 1.0, 0.55)
		ci.draw_line(win_r.position + Vector2(ww * 0.20, wh * 0.62), win_r.position + Vector2(ww * 0.42, wh * 0.30),
			glint, maxf(1.2, u * 0.45), true)
	var mull_w: float = maxf(1.4, u * 0.8)
	ci.draw_line(Vector2(cx, wy), Vector2(cx, win_r.end.y), frame_col, mull_w, true)
	ci.draw_line(Vector2(win_r.position.x, wy + wh * 0.5), Vector2(win_r.end.x, wy + wh * 0.5), frame_col, mull_w, true)
	ci.draw_style_box(_sbox(frame_col, u * 0.6), Rect2(Vector2(win_r.position.x - u * 1.4, win_r.end.y - u * 0.3),
		Vector2(ww + u * 2.8, u * 1.6)))

	if window_box:
		_draw_window_box(ci, win_r, u, night, bg_col, ink)


static func _draw_window_box(ci: CanvasItem, win_r: Rect2, u: float, night: bool, bg_col: Color,
		ink: Color) -> void:
	var box_top: float = win_r.end.y + u * 1.3
	var box_r: Rect2 = Rect2(Vector2(win_r.position.x - u * 0.6, box_top), Vector2(win_r.size.x + u * 1.2, u * 2.6))
	var leaf: Color = _pcolor("positive", night).darkened(0.08 if night else 0.0)
	var heads: Array[Color] = [_blanket(5, night), _blanket(4, night), _blanket(2, night), _blanket(5, night), _blanket(0, night)]
	for i: int in heads.size():
		var fx: float = box_r.position.x + box_r.size.x * (0.12 + 0.19 * float(i))
		var fy: float = box_top - u * (1.0 + 0.5 * float(i % 2))
		ci.draw_colored_polygon(_ellipse(Vector2(fx - u * 0.7, box_top - u * 0.3), Vector2(u * 0.9, u * 0.6), 10), leaf)
		ci.draw_circle(Vector2(fx, fy), u * 0.95, heads[i])
		ci.draw_circle(Vector2(fx, fy), u * 0.38, bg_col.lerp(_blanket(4, night), 0.6))
	var wood: Color = _blanket(0, night).lerp(_blanket(4, night), 0.4).darkened(0.30 if night else 0.22)
	ci.draw_style_box(_sbox(wood, u * 0.6, maxf(1.0, u * 0.32), Color(ink, 0.55)), box_r)


static func _draw_fence(ci: CanvasItem, x0: float, w: float, floor_y: float, u: float, night: bool,
		bg_col: Color, grid_col: Color, ink: Color) -> void:
	var col: Color = bg_col.lightened(0.35) if not night else grid_col.lightened(0.22)
	var outline: Color = Color(ink, 0.38)
	var lw: float = maxf(1.0, u * 0.32)
	var top_y: float = floor_y - u * 8.5
	var bot_y: float = floor_y + u * 1.2
	var x_end: float = w - 3.0
	# Rails behind the pickets.
	var rail_ys: Array[float] = [floor_y - u * 6.4, floor_y - u * 2.4]
	for ry: float in rail_ys:
		var rr: Rect2 = Rect2(Vector2(x0, ry), Vector2(maxf(2.0, x_end - x0), u * 1.1))
		ci.draw_rect(rr, col.darkened(0.06), true)
		ci.draw_rect(rr, outline, false, lw)
	var pw: float = u * 2.2
	var step: float = u * 3.7
	var x: float = x0 + u * 1.0
	while x + pw <= x_end:
		var picket: PackedVector2Array = PackedVector2Array([
			Vector2(x, bot_y), Vector2(x, top_y + u * 1.2), Vector2(x + pw * 0.5, top_y),
			Vector2(x + pw, top_y + u * 1.2), Vector2(x + pw, bot_y),
		])
		ci.draw_colored_polygon(picket, col)
		ci.draw_polyline(_closed(picket), outline, lw, true)
		x += step


static func _draw_tree(ci: CanvasItem, x: float, floor_y: float, u: float, night: bool, ink: Color,
		fruit: bool) -> void:
	var wood: Color = _blanket(0, night).lerp(_blanket(4, night), 0.35).darkened(0.38 if night else 0.30)
	var lw: float = maxf(1.3, u * 0.40)
	var trunk: PackedVector2Array = PackedVector2Array([
		Vector2(x - u * 1.7, floor_y + u * 4.0), Vector2(x + u * 1.7, floor_y + u * 4.0),
		Vector2(x + u * 1.0, floor_y - u * 16.0), Vector2(x - u * 1.0, floor_y - u * 16.0),
	])
	ci.draw_colored_polygon(trunk, wood)
	ci.draw_polyline(_closed(trunk), Color(ink, 0.55), lw, true)
	ci.draw_line(Vector2(x + u * 0.3, floor_y - u * 10.0), Vector2(x + u * 3.4, floor_y - u * 14.5), wood, maxf(1.6, u * 0.8), true)

	# Leafy crown: dark rims first so the overlapping circles read as one outlined shape.
	var leaf: Color = _pcolor("positive", night)
	if night:
		leaf = leaf.darkened(0.12)
	var rim: Color = leaf.darkened(0.30)
	var c: Vector2 = Vector2(x, floor_y - u * 21.0)
	var blobs: Array[Vector3] = [
		Vector3(-5.0, 1.6, 5.0), Vector3(5.0, 1.8, 4.8), Vector3(0.0, -2.6, 6.0),
		Vector3(-2.6, 3.6, 4.4), Vector3(2.8, 3.8, 4.2),
	]
	for b: Vector3 in blobs:
		ci.draw_circle(c + Vector2(b.x, b.y) * u, b.z * u + lw, rim)
	for i: int in blobs.size():
		var b: Vector3 = blobs[i]
		ci.draw_circle(c + Vector2(b.x, b.y) * u, b.z * u, leaf if i != 3 else leaf.darkened(0.06))
	var hi: Color = leaf.lightened(0.16)
	ci.draw_colored_polygon(_ellipse(c + Vector2(-2.0, -4.6) * u, Vector2(u * 2.2, u * 1.2), 12), hi)
	ci.draw_colored_polygon(_ellipse(c + Vector2(4.2, -0.6) * u, Vector2(u * 1.6, u * 0.9), 12), hi)
	if fruit:
		var apple: Color = _pcolor("warning", night).lerp(_blanket(0, night), 0.25)
		var apples: Array[Vector2] = [Vector2(-4.4, 2.2), Vector2(1.6, -0.6), Vector2(5.4, 3.0), Vector2(-1.0, 5.2)]
		for a: Vector2 in apples:
			ci.draw_circle(c + a * u, u * 0.95, apple)
			ci.draw_circle(c + a * u + Vector2(-u * 0.3, -u * 0.3), u * 0.3, Color(1.0, 1.0, 1.0, 0.45 if not night else 0.22))


static func _draw_bench(ci: CanvasItem, cx: float, floor_y: float, u: float, night: bool, ink: Color) -> void:
	var wood: Color = _blanket(0, night).lerp(_blanket(4, night), 0.55).darkened(0.30 if night else 0.20)
	var border: Color = Color(ink, 0.60)
	var lw: float = maxf(1.2, u * 0.38)
	var hw: float = u * 8.0
	var seat_y: float = floor_y - u * 0.6
	var leg_w: float = maxf(2.0, u * 1.2)
	var post_xs: Array[float] = [cx - hw + u * 1.0, cx + hw - u * 1.0 - leg_w]
	for px: float in post_xs:
		var pr: Rect2 = Rect2(Vector2(px, floor_y - u * 9.0), Vector2(leg_w, u * 9.0 + u * 4.0))
		ci.draw_rect(pr, wood.darkened(0.06), true)
		ci.draw_rect(pr, border, false, lw * 0.8)
	var slat_ys: Array[float] = [floor_y - u * 8.2, floor_y - u * 5.4]
	for sy: float in slat_ys:
		ci.draw_style_box(_sbox(wood, u * 0.5, lw * 0.8, border), Rect2(Vector2(cx - hw + u * 0.4, sy), Vector2(hw * 2.0 - u * 0.8, u * 1.5)))
	var front_xs: Array[float] = [cx - hw + u * 2.4, cx + hw - u * 2.4 - leg_w]
	for fx: float in front_xs:
		var fr: Rect2 = Rect2(Vector2(fx, seat_y + u * 1.0), Vector2(leg_w, floor_y + u * 4.6 - seat_y - u * 1.0))
		ci.draw_rect(fr, wood.darkened(0.10), true)
		ci.draw_rect(fr, border, false, lw * 0.8)
	ci.draw_style_box(_sbox(wood.lightened(0.04), u * 0.6, lw, border), Rect2(Vector2(cx - hw - u * 0.6, seat_y - u * 0.6), Vector2(hw * 2.0 + u * 1.2, u * 1.9)))


static func _draw_picnic_blanket(ci: CanvasItem, c: Vector2, half: Vector2, u: float, night: bool,
		bg_col: Color, ink: Color) -> void:
	var r: Rect2 = Rect2(c - half, half * 2.0)
	var base: Color = bg_col.lightened(0.30) if not night else _pcolor("grid", night).lightened(0.16)
	var check: Color = _blanket(5, night).darkened(0.04 if night else 0.0)
	ci.draw_style_box(_sbox(base, u * 1.2, maxf(1.0, u * 0.36), check.darkened(0.18)), r)
	# Gingham: vertical and horizontal translucent bands, darker where they cross.
	var inner: Rect2 = r.grow(-u * 0.7)
	if inner.size.x > 4.0 and inner.size.y > 4.0:
		var cols: int = 9
		var rows: int = 3
		var cw: float = inner.size.x / float(cols)
		var rh: float = inner.size.y / float(rows)
		var band: Color = Color(check, 0.42)
		for i: int in cols:
			if i % 2 == 0:
				ci.draw_rect(Rect2(Vector2(inner.position.x + float(i) * cw, inner.position.y), Vector2(cw, inner.size.y)), band, true)
		for j: int in rows:
			if j % 2 == 0:
				ci.draw_rect(Rect2(Vector2(inner.position.x, inner.position.y + float(j) * rh), Vector2(inner.size.x, rh)), band, true)
	ci.draw_style_box(_sbox(Color(0, 0, 0, 0), u * 1.2, maxf(1.0, u * 0.34), Color(ink, 0.35)), r)


static func _draw_flower_border(ci: CanvasItem, x0: float, tree_x: float, post_x: float, lamp_x: float,
		floor_y: float, u: float, night: bool, bg_col: Color, ink: Color) -> void:
	var xs: Array[float] = [x0 + u * 22.5, x0 + u * 27.5, tree_x - u * 7.5, tree_x + u * 6.0, post_x - u * 4.5,
		(post_x + lamp_x) * 0.5 + u * 0.5]
	for i: int in xs.size():
		_draw_flower_clump(ci, Vector2(xs[i], floor_y + u * 1.4), u, night, bg_col, ink, i)


static func _draw_flower_clump(ci: CanvasItem, base: Vector2, u: float, night: bool, bg_col: Color,
		ink: Color, variant: int) -> void:
	var leaf: Color = _pcolor("positive", night).darkened(0.10 if night else 0.04)
	var stem_w: float = maxf(1.1, u * 0.36)
	var offsets: Array[Vector2] = [Vector2(-1.4, -4.6), Vector2(0.2, -6.4), Vector2(1.6, -4.0)]
	ci.draw_colored_polygon(_ellipse(base + Vector2(-u * 1.2, -u * 0.9), Vector2(u * 1.3, u * 0.7), 10), leaf)
	ci.draw_colored_polygon(_ellipse(base + Vector2(u * 1.3, -u * 1.0), Vector2(u * 1.3, u * 0.7), 10), leaf.darkened(0.08))
	for k: int in offsets.size():
		var head: Vector2 = base + offsets[k] * u
		ci.draw_line(base, head, leaf.darkened(0.10), stem_w, true)
		var kind: int = (variant + k) % 3
		if kind == 0:
			_draw_daisy(ci, head, u * 0.95, night, bg_col)
		elif kind == 1:
			# Tulip cup.
			var tc: Color = _blanket(5, night) if variant % 2 == 0 else _blanket(0, night)
			var cup: PackedVector2Array = PackedVector2Array([
				head + Vector2(-u * 1.0, -u * 1.1), head + Vector2(-u * 0.35, -u * 0.5), head + Vector2(0.0, -u * 1.2),
				head + Vector2(u * 0.35, -u * 0.5), head + Vector2(u * 1.0, -u * 1.1), head + Vector2(u * 0.8, u * 0.4),
				head + Vector2(-u * 0.8, u * 0.4),
			])
			ci.draw_colored_polygon(cup, tc)
			ci.draw_polyline(_closed(cup), Color(ink, 0.30), maxf(1.0, u * 0.26), true)
		else:
			# Little lavender pom.
			var lc: Color = _blanket(2, night)
			ci.draw_circle(head, u * 0.9, lc)
			ci.draw_circle(head + Vector2(-u * 0.3, -u * 0.3), u * 0.35, lc.lightened(0.25))


static func _draw_daisy(ci: CanvasItem, c: Vector2, r: float, night: bool, bg_col: Color) -> void:
	var petal: Color = bg_col.lightened(0.6) if not night else _pcolor("text", night).darkened(0.08)
	for i: int in 6:
		var a: float = TAU * float(i) / 6.0
		ci.draw_circle(c + Vector2(cos(a), sin(a)) * r * 0.72, r * 0.48, petal)
	ci.draw_circle(c, r * 0.42, _blanket(4, night).darkened(0.08))


static func _draw_flower_pot(ci: CanvasItem, base: Vector2, u: float, night: bool, bg_col: Color,
		ink: Color) -> void:
	var leaf: Color = _pcolor("positive", night).darkened(0.08 if night else 0.0)
	var stem_w: float = maxf(1.1, u * 0.36)
	var top_y: float = base.y - u * 4.6
	var heads: Array[Vector2] = [Vector2(-1.6, -4.0), Vector2(0.4, -5.6), Vector2(2.0, -3.6)]
	for hp: Vector2 in heads:
		ci.draw_line(Vector2(base.x, top_y), Vector2(base.x, top_y) + hp * u, leaf.darkened(0.10), stem_w, true)
	ci.draw_colored_polygon(_ellipse(Vector2(base.x - u * 1.3, top_y - u * 1.0), Vector2(u * 1.4, u * 0.7), 10), leaf)
	ci.draw_colored_polygon(_ellipse(Vector2(base.x + u * 1.4, top_y - u * 1.3), Vector2(u * 1.4, u * 0.7), 10), leaf.darkened(0.08))
	for hp: Vector2 in heads:
		_draw_daisy(ci, Vector2(base.x, top_y) + hp * u, u * 1.05, night, bg_col)
	var pot_col: Color = _blanket(0, night).darkened(0.16)
	var pot: PackedVector2Array = PackedVector2Array([
		Vector2(base.x - u * 2.9, top_y), Vector2(base.x + u * 2.9, top_y),
		Vector2(base.x + u * 2.1, base.y), Vector2(base.x - u * 2.1, base.y),
	])
	ci.draw_colored_polygon(pot, pot_col)
	ci.draw_polyline(_closed(pot), Color(ink, 0.45), maxf(1.2, u * 0.36), true)
	ci.draw_line(Vector2(base.x - u * 3.3, top_y), Vector2(base.x + u * 3.3, top_y), pot_col.darkened(0.14), maxf(1.6, u * 0.65), true)


static func _draw_watering_can(ci: CanvasItem, base: Vector2, u: float, night: bool, ink: Color) -> void:
	var metal: Color = _blanket(3, night).darkened(0.14 if night else 0.06)
	var outline: Color = Color(ink, 0.60)
	var lw: float = maxf(1.2, u * 0.38)
	var body_r: Rect2 = Rect2(Vector2(base.x - u * 3.0, base.y - u * 5.2), Vector2(u * 6.0, u * 5.2))
	# Spout and sprinkler rose pointing toward the lawn.
	var spout: PackedVector2Array = PackedVector2Array([
		Vector2(body_r.end.x - u * 0.4, base.y - u * 1.4), Vector2(body_r.end.x - u * 0.4, base.y - u * 2.8),
		Vector2(body_r.end.x + u * 3.6, base.y - u * 6.0), Vector2(body_r.end.x + u * 4.2, base.y - u * 5.2),
	])
	ci.draw_colored_polygon(spout, metal.darkened(0.06))
	ci.draw_polyline(_closed(spout), outline, lw, true)
	var rose_c: Vector2 = Vector2(body_r.end.x + u * 4.3, base.y - u * 6.0)
	ci.draw_circle(rose_c, u * 0.95, metal.darkened(0.12))
	ci.draw_arc(rose_c, u * 0.95, 0.0, TAU, 12, outline, lw, true)
	# Handle loop over the top.
	ci.draw_arc(Vector2(body_r.position.x + u * 2.6, body_r.position.y), u * 2.3, PI, TAU, 12, outline, maxf(1.6, u * 0.6), true)
	ci.draw_style_box(_sbox(metal, u * 1.0, lw, outline), body_r)
	ci.draw_line(Vector2(body_r.position.x + u * 0.5, body_r.position.y + u * 1.4), Vector2(body_r.end.x - u * 0.5, body_r.position.y + u * 1.4),
		metal.darkened(0.16), maxf(1.0, u * 0.32), true)
	ci.draw_circle(Vector2(body_r.position.x + u * 1.4, body_r.position.y + u * 2.8), u * 0.55, Color(1.0, 1.0, 1.0, 0.45 if not night else 0.22))


static func _draw_hammock(ci: CanvasItem, tree_x: float, post_x: float, floor_y: float, u: float,
		night: bool, bg_col: Color, ink: Color) -> void:
	var wood: Color = _blanket(0, night).lerp(_blanket(4, night), 0.35).darkened(0.38 if night else 0.30)
	var lw: float = maxf(1.2, u * 0.38)
	var outline: Color = Color(ink, 0.60)
	# Wooden post on the right.
	var post_r: Rect2 = Rect2(Vector2(post_x - u * 0.9, floor_y - u * 11.5), Vector2(u * 1.8, u * 15.7))
	ci.draw_rect(post_r, wood, true)
	ci.draw_rect(post_r, outline, false, lw * 0.8)
	ci.draw_circle(Vector2(post_x, floor_y - u * 11.5), u * 1.2, wood.lightened(0.06))

	var a: Vector2 = Vector2(tree_x + u * 1.1, floor_y - u * 10.0)
	var b: Vector2 = Vector2(post_x - u * 0.9, floor_y - u * 10.0)
	var e1: Vector2 = a + Vector2(u * 4.0, u * 4.2)
	var e2: Vector2 = b + Vector2(-u * 4.0, u * 4.2)
	var rope: Color = Color(ink, 0.55)
	for k: int in 3:
		var dy: float = (float(k) - 1.0) * u * 0.7
		ci.draw_line(a, e1 + Vector2(0.0, dy), rope, maxf(1.0, u * 0.28), true)
		ci.draw_line(b, e2 + Vector2(0.0, dy), rope, maxf(1.0, u * 0.28), true)
	ci.draw_circle(a, u * 0.5, rope)
	ci.draw_circle(b, u * 0.5, rope)

	var sag: float = u * 3.2
	var depth: float = u * 3.8
	var n: int = 16
	var top_pts: PackedVector2Array = PackedVector2Array()
	var bottom_pts: PackedVector2Array = PackedVector2Array()
	for i: int in n + 1:
		var t: float = float(i) / float(n)
		var x: float = lerpf(e1.x, e2.x, t)
		top_pts.append(Vector2(x, e1.y + sin(PI * t) * sag))
	for i: int in n + 1:
		var t: float = 1.0 - float(i) / float(n)
		var x: float = lerpf(e1.x, e2.x, t)
		bottom_pts.append(Vector2(x, e1.y + u * 0.8 + sin(PI * t) * (sag + depth)))

	# Kitten curled in the hammock, mostly hidden by the fabric.
	var mid: Vector2 = Vector2(lerpf(e1.x, e2.x, 0.55), e1.y + sin(PI * 0.55) * sag)
	var fur: Color = _blanket(4, night).lerp(bg_col, 0.35) if not night else _pcolor("text", night).darkened(0.10)
	var back: PackedVector2Array = _ellipse(mid + Vector2(u * 0.8, -u * 0.4), Vector2(u * 4.2, u * 2.2), 20)
	ci.draw_colored_polygon(back, fur)
	ci.draw_polyline(_closed(back), Color(ink, 0.70), lw, true)
	var head_c: Vector2 = mid + Vector2(-u * 3.4, -u * 1.0)
	_draw_kitten_head(ci, head_c, u * 0.82, fur, _blanket(0, night).darkened(0.12), _blanket(5, night),
		Color(ink, 0.70), lw)

	var fabric: PackedVector2Array = top_pts.duplicate()
	fabric.append_array(bottom_pts)
	var cloth: Color = _blanket(1, night).darkened(0.04 if night else 0.0)
	ci.draw_colored_polygon(fabric, cloth)
	# Stripes and daisies on the cloth.
	var stripe: PackedVector2Array = PackedVector2Array()
	for i: int in n + 1:
		var t: float = float(i) / float(n)
		stripe.append(Vector2(lerpf(e1.x, e2.x, t), e1.y + u * 1.6 + sin(PI * t) * (sag + depth * 0.45)))
	ci.draw_polyline(stripe, cloth.darkened(0.12), maxf(1.2, u * 0.45), true)
	var dots: Array[float] = [0.25, 0.5, 0.75]
	for t: float in dots:
		var p: Vector2 = Vector2(lerpf(e1.x, e2.x, t), e1.y + u * 0.6 + sin(PI * t) * (sag + depth * 0.72))
		_draw_daisy(ci, p, u * 0.75, night, bg_col)
	ci.draw_polyline(_closed(fabric), outline, lw, true)
	# Garland of little blossoms along the top edge.
	var blossom_cols: Array[Color] = [_blanket(5, night), _blanket(4, night), _blanket(2, night), _blanket(0, night)]
	for i: int in 7:
		var t: float = (float(i) + 0.5) / 7.0
		var p: Vector2 = Vector2(lerpf(e1.x, e2.x, t), e1.y + sin(PI * t) * sag)
		if absf(p.x - head_c.x) < u * 2.4:
			continue
		ci.draw_circle(p, u * 0.75, blossom_cols[i % blossom_cols.size()])
		ci.draw_circle(p, u * 0.28, bg_col.lerp(_blanket(4, night), 0.5))
	_draw_sleep_zs(ci, head_c + Vector2(u * 1.6, -u * 4.4), u * 0.8, ink, lw)


static func _draw_kitten_head(ci: CanvasItem, head_c: Vector2, s: float, fur: Color, ear_col: Color,
		blush: Color, outline: Color, lw: float) -> void:
	var ear_l: PackedVector2Array = PackedVector2Array([
		head_c + Vector2(-s * 2.4, -s * 0.7), head_c + Vector2(-s * 2.0, -s * 3.5), head_c + Vector2(-s * 0.4, -s * 1.9),
	])
	var ear_r: PackedVector2Array = PackedVector2Array([
		head_c + Vector2(s * 0.3, -s * 2.0), head_c + Vector2(s * 1.8, -s * 3.5), head_c + Vector2(s * 2.3, -s * 0.8),
	])
	ci.draw_colored_polygon(ear_l, ear_col)
	ci.draw_colored_polygon(ear_r, ear_col)
	ci.draw_polyline(_closed(ear_l), outline, lw, true)
	ci.draw_polyline(_closed(ear_r), outline, lw, true)
	var head: PackedVector2Array = _ellipse(head_c, Vector2(s * 2.7, s * 2.3), 22)
	ci.draw_colored_polygon(head, fur)
	ci.draw_polyline(_closed(head), outline, lw, true)
	ci.draw_arc(head_c + Vector2(-s * 1.0, s * 0.1), s * 0.68, 0.2, PI - 0.2, 8, outline, lw, true)
	ci.draw_arc(head_c + Vector2(s * 1.0, s * 0.1), s * 0.68, 0.2, PI - 0.2, 8, outline, lw, true)
	ci.draw_circle(head_c + Vector2(-s * 1.6, s * 0.9), s * 0.52, Color(blush, 0.6))
	ci.draw_circle(head_c + Vector2(s * 1.6, s * 0.9), s * 0.52, Color(blush, 0.6))


static func _draw_papatya_basket(ci: CanvasItem, center: Vector2, u: float, night: bool, bg_col: Color,
		ink: Color) -> void:
	var lw: float = maxf(1.4, u * 0.42)
	# Round wicker basket with a lavender cushion.
	var wicker: Color = _blanket(4, night).lerp(_blanket(0, night), 0.35).darkened(0.24 if night else 0.14)
	var outer: PackedVector2Array = _ellipse(center, Vector2(u * 9.2, u * 4.2), 32)
	ci.draw_colored_polygon(outer, wicker)
	for i: int in 7:
		var a: float = PI * (0.12 + 0.76 * float(i) / 6.0)
		var p: Vector2 = center + Vector2(cos(a) * u * 9.2, sin(a) * u * 4.2)
		ci.draw_line(p, p.lerp(center, 0.22), wicker.darkened(0.22), maxf(1.0, u * 0.32), true)
	ci.draw_polyline(_closed(outer), Color(ink, 0.55), lw, true)
	var cushion: PackedVector2Array = _ellipse(center + Vector2(0.0, -u * 0.4), Vector2(u * 7.4, u * 2.9), 28)
	ci.draw_colored_polygon(cushion, _blanket(2, night).lightened(0.10 if not night else 0.0))

	# Papatya: calico (white, ginger and dark patches) with a daisy behind the ear.
	var white_fur: Color = bg_col.lightened(0.55) if not night else _pcolor("text", night).darkened(0.10)
	var base_orange: Color = _blanket(0, night).lerp(_blanket(4, night), 0.45)
	var ginger: Color = Color.from_hsv(base_orange.h, minf(base_orange.s * 1.45, 0.72), base_orange.v * (0.84 if night else 0.96), 1.0)
	var dark: Color = _pcolor("text", false).lightened(0.14 if night else 0.08)
	var c: Vector2 = center + Vector2(u * 0.8, -u * 1.1)

	var body: PackedVector2Array = _ellipse(c, Vector2(u * 6.4, u * 3.6), 30)
	ci.draw_colored_polygon(body, white_fur)
	ci.draw_colored_polygon(_ellipse(c + Vector2(u * 1.8, -u * 1.0), Vector2(u * 2.6, u * 1.8), 18), ginger)
	ci.draw_colored_polygon(_ellipse(c + Vector2(-u * 1.4, -u * 1.5), Vector2(u * 1.8, u * 1.3), 16), dark)
	ci.draw_colored_polygon(_ellipse(c + Vector2(u * 4.2, u * 0.4), Vector2(u * 1.2, u * 1.0), 12), dark)
	ci.draw_polyline(_closed(body), ink, lw, true)

	# Tail: ginger with a dark tip, tucked around the front.
	var tail: PackedVector2Array = PackedVector2Array()
	for i: int in 13:
		var a: float = lerpf(-0.35, 2.05, float(i) / 12.0)
		tail.append(c + Vector2(cos(a) * u * 5.6, sin(a) * u * 2.7))
	ci.draw_polyline(tail, ginger.darkened(0.06), u * 1.35, true)
	ci.draw_circle(tail[tail.size() - 1], u * 0.68, dark)

	# Head: white face, one ginger ear, one dark ear.
	var head_c: Vector2 = c + Vector2(-u * 4.8, -u * 1.1)
	var ear_l: PackedVector2Array = PackedVector2Array([
		head_c + Vector2(-u * 2.9, -u * 0.9), head_c + Vector2(-u * 2.3, -u * 4.1), head_c + Vector2(-u * 0.5, -u * 2.3),
	])
	var ear_r: PackedVector2Array = PackedVector2Array([
		head_c + Vector2(u * 0.4, -u * 2.5), head_c + Vector2(u * 2.0, -u * 4.1), head_c + Vector2(u * 2.7, -u * 1.1),
	])
	ci.draw_colored_polygon(ear_l, ginger)
	ci.draw_colored_polygon(ear_r, dark)
	ci.draw_polyline(_closed(ear_l), ink, lw, true)
	ci.draw_polyline(_closed(ear_r), ink, lw, true)
	var head: PackedVector2Array = _ellipse(head_c, Vector2(u * 3.3, u * 2.8), 26)
	ci.draw_colored_polygon(head, white_fur)
	ci.draw_colored_polygon(_ellipse(head_c + Vector2(-u * 1.5, -u * 1.3), Vector2(u * 1.5, u * 1.2), 14), ginger)
	ci.draw_colored_polygon(_ellipse(head_c + Vector2(u * 1.7, -u * 1.5), Vector2(u * 1.2, u * 0.9), 12), dark)
	ci.draw_polyline(_closed(head), ink, lw, true)
	ci.draw_arc(head_c + Vector2(-u * 1.2, u * 0.1), u * 0.8, 0.2, PI - 0.2, 8, ink, lw, true)
	ci.draw_arc(head_c + Vector2(u * 1.2, u * 0.1), u * 0.8, 0.2, PI - 0.2, 8, ink, lw, true)
	var blush: Color = _blanket(5, night)
	ci.draw_circle(head_c + Vector2(-u * 1.9, u * 1.1), u * 0.62, Color(blush, 0.65))
	ci.draw_circle(head_c + Vector2(u * 1.9, u * 1.1), u * 0.62, Color(blush, 0.65))
	# Daisy tucked behind the right ear.
	_draw_daisy(ci, head_c + Vector2(u * 2.9, -u * 2.6), u * 1.25, night, bg_col)

	_draw_sleep_zs(ci, head_c + Vector2(u * 1.0, -u * 5.6), u, ink, lw)


static func _draw_ball(ci: CanvasItem, c: Vector2, u: float, night: bool, ink: Color) -> void:
	var r: float = u * 1.9
	ci.draw_circle(c, r, _blanket(4, night))
	var band: PackedVector2Array = PackedVector2Array([
		c + Vector2(-r * 0.95, -r * 0.30), c + Vector2(r * 0.95, -r * 0.30),
		c + Vector2(r * 0.95, r * 0.30), c + Vector2(-r * 0.95, r * 0.30),
	])
	ci.draw_colored_polygon(band, _blanket(5, night))
	ci.draw_arc(c, r, 0.0, TAU, 18, Color(ink, 0.60), maxf(1.2, u * 0.36), true)
	ci.draw_circle(c + Vector2(-r * 0.4, -r * 0.5), r * 0.22, Color(1.0, 1.0, 1.0, 0.55 if not night else 0.25))


static func _draw_butterfly(ci: CanvasItem, c: Vector2, u: float, night: bool, ink: Color) -> void:
	var wing: Color = _blanket(2, night)
	var wing2: Color = _blanket(4, night)
	var outline: Color = Color(ink, 0.50)
	var lw: float = maxf(1.0, u * 0.30)
	var wings: Array[Vector4] = [
		Vector4(-1.3, -0.9, 1.4, 1.1), Vector4(1.3, -0.9, 1.4, 1.1), Vector4(-1.0, 0.9, 0.9, 0.8), Vector4(1.0, 0.9, 0.9, 0.8),
	]
	for i: int in wings.size():
		var wv: Vector4 = wings[i]
		var pts: PackedVector2Array = _ellipse(c + Vector2(wv.x, wv.y) * u, Vector2(wv.z, wv.w) * u, 14)
		ci.draw_colored_polygon(pts, wing if i < 2 else wing2)
		ci.draw_polyline(_closed(pts), outline, lw, true)
	ci.draw_line(c + Vector2(0.0, -u * 1.4), c + Vector2(0.0, u * 1.5), Color(ink, 0.75), maxf(1.4, u * 0.5), true)
	ci.draw_line(c + Vector2(0.0, -u * 1.4), c + Vector2(-u * 0.8, -u * 2.6), outline, lw, true)
	ci.draw_line(c + Vector2(0.0, -u * 1.4), c + Vector2(u * 0.8, -u * 2.6), outline, lw, true)


static func _draw_fireflies(ci: CanvasItem, w: float, floor_y: float, u: float, lamp_col: Color) -> void:
	var spots: Array[Vector2] = [Vector2(0.30, 0.84), Vector2(0.52, 0.74), Vector2(0.71, 0.90), Vector2(0.86, 0.66)]
	for s: Vector2 in spots:
		var p: Vector2 = Vector2(w * s.x, floor_y * s.y)
		_draw_glow(ci, p, u * 2.4, lamp_col, 0.55)
		ci.draw_circle(p, maxf(1.0, u * 0.45), lamp_col)


static func _draw_lantern(ci: CanvasItem, x: float, top_y: float, base_y: float, u: float, night: bool,
		lamp_col: Color, ink: Color) -> void:
	var iron: Color = Color(ink, 0.80)
	var lw: float = maxf(1.2, u * 0.38)
	if night:
		ci.draw_colored_polygon(_ellipse(Vector2(x, base_y - u * 0.8), Vector2(u * 9.0, u * 2.0), 24), Color(lamp_col, 0.12))
	ci.draw_line(Vector2(x, top_y + u * 5.5), Vector2(x, base_y), iron, maxf(2.0, u * 0.8), true)
	ci.draw_style_box(_sbox(iron, u * 1.0), Rect2(Vector2(x - u * 2.8, base_y - u * 1.2), Vector2(u * 5.6, u * 1.8)))
	# Glass housing with the flame.
	var glass_r: Rect2 = Rect2(Vector2(x - u * 2.2, top_y + u * 0.6), Vector2(u * 4.4, u * 4.8))
	var glass: Color = lamp_col if night else Color(lamp_col.lightened(0.35), 0.85)
	ci.draw_rect(glass_r, glass, true)
	ci.draw_circle(glass_r.get_center() + Vector2(0.0, u * 0.6), u * (1.1 if night else 0.85), lamp_col.lightened(0.20) if night else lamp_col)
	ci.draw_rect(glass_r, iron, false, lw)
	ci.draw_line(Vector2(x, glass_r.position.y), Vector2(x, glass_r.end.y), Color(ink, 0.45), maxf(1.0, u * 0.3), true)
	ci.draw_style_box(_sbox(iron, u * 0.4), Rect2(Vector2(x - u * 2.8, glass_r.end.y - u * 0.2), Vector2(u * 5.6, u * 1.0)))
	var cap: PackedVector2Array = PackedVector2Array([
		Vector2(x - u * 3.2, top_y + u * 0.8), Vector2(x + u * 3.2, top_y + u * 0.8),
		Vector2(x + u * 1.1, top_y - u * 1.5), Vector2(x - u * 1.1, top_y - u * 1.5),
	])
	ci.draw_colored_polygon(cap, iron)
	ci.draw_circle(Vector2(x, top_y - u * 2.0), u * 0.75, iron)


static func _draw_string_lights(ci: CanvasItem, w: float, h: float, u: float, night: bool,
		lamp_col: Color, text_col: Color) -> void:
	var count: int = 9
	var wire: Color = Color(text_col, 0.30)
	var pts: PackedVector2Array = PackedVector2Array()
	for i: int in count + 1:
		var t: float = float(i) / float(count)
		pts.append(Vector2(w * 0.06 + t * w * 0.88, h * 0.055 + sin(t * PI) * h * 0.055))
	ci.draw_polyline(pts, wire, 1.5, true)
	for i: int in range(1, count):
		var bulb: Color = lamp_col if night else _blanket(i, night)
		var bc: Vector2 = pts[i] + Vector2(0.0, u * 1.1)
		if night:
			_draw_glow(ci, bc, u * 3.3, lamp_col, 0.32)
		ci.draw_circle(bc, u * 1.05, bulb)


static func _draw_sleep_zs(ci: CanvasItem, origin: Vector2, u: float, ink: Color, line_w: float) -> void:
	var z_col: Color = Color(ink, 0.60)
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
	ci.draw_texture_rect(_glow_tex(), Rect2(c - Vector2(r, r), Vector2(r, r) * 2.0), false, Color(col, alpha))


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


static func _sbox(fill: Color, radius: float, border: float = 0.0, border_col: Color = Color(0, 0, 0, 0)) -> StyleBoxFlat:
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


## Palette colour for the requested theme: the Palette autoload when its mode matches, else its constants.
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


## Upper half of an ellipse, closed along its flat bottom edge.
static func _half_ellipse(center: Vector2, radius: Vector2, segments: int) -> PackedVector2Array:
	var pts: PackedVector2Array = PackedVector2Array()
	for i: int in segments + 1:
		var a: float = PI + PI * float(i) / float(segments)
		pts.append(center + Vector2(cos(a) * radius.x, sin(a) * radius.y))
	return pts


static func _closed(pts: PackedVector2Array) -> PackedVector2Array:
	var out: PackedVector2Array = pts.duplicate()
	if pts.size() > 0:
		out.append(pts[0])
	return out
