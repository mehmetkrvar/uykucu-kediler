class_name UiIcons
extends RefCounted

## Storybook icon painter for the design system. Draws the painted art pack picture for an id when
## one exists (assets/art/ui/icons, ui/kit, vfx, pajama stages, read through ArtAssets) and falls back
## to the scalable vector glyph authored on a normalised square centred inside rect.
## A call whose primary, secondary and ink colours are all the same asks for a one-colour glyph
## (tinted marks such as a check inside a coloured seal): it always uses the vector drawing.

## The 33 Stage 1 contract ids come first; the art pack ids follow.
const IDS: Array[StringName] = [
	&"back", &"close", &"settings", &"share", &"lock", &"check", &"plus", &"minus", &"bulb",
	&"clock", &"globe", &"speaker", &"eye", &"loupe", &"sparkle", &"star", &"heart", &"paw",
	&"moon_star", &"snowflake", &"chest", &"quest", &"calendar", &"zen", &"album", &"house",
	&"pajama_0", &"pajama_1", &"pajama_2", &"pajama_3", &"pajama_4", &"pajama_5", &"pajama_6",
	# Art pack icons (assets/art/ui/icons).
	&"undo", &"restart", &"hint_lantern", &"fit_zoom", &"camera", &"gift", &"golden_shard",
	&"close_x", &"moon", &"pajama", &"quests",
	&"diff_easy", &"diff_medium", &"diff_hard",
	&"quest_big_bed", &"quest_blanket", &"quest_buy_item", &"quest_hintless", &"quest_peak",
	&"quest_pet_cat", &"quest_speed",
	&"sec_accessibility", &"sec_assists", &"sec_audio", &"sec_controls", &"sec_language", &"sec_theme",
	&"slot_cat_bed", &"slot_curtain", &"slot_lamp", &"slot_painting", &"slot_plant", &"slot_rug",
	&"slot_scratcher", &"slot_shelf", &"slot_sofa", &"slot_toy",
	# Art pack kit and effect pictures (assets/art/ui/kit, assets/art/vfx).
	&"chest_closed", &"chest_open", &"doorway", &"notif_dot",
	&"fish", &"gold_star", &"star_glow", &"golden_ring", &"lamp_halo", &"medallion", &"zzz",
]

## id -> art pack picture: "icon:<file>" (ui/icons), "kit:<file>" (ui/kit), "vfx:<file>" (vfx),
## "board:<file>" (board), "pajama:<stage>" (pajama/stage_N).
const PICTURES: Dictionary[StringName, String] = {
	&"back": "icon:back", &"close": "icon:close_x", &"settings": "icon:settings", &"share": "icon:share",
	&"lock": "icon:lock", &"check": "icon:check", &"bulb": "icon:sec_assists", &"clock": "icon:quest_speed",
	&"globe": "icon:sec_language", &"speaker": "icon:sec_audio", &"eye": "icon:sec_accessibility",
	&"loupe": "board:loupe", &"sparkle": "icon:golden_shard", &"star": "icon:star", &"heart": "icon:heart",
	&"moon_star": "icon:moon", &"snowflake": "icon:snowflake", &"chest": "icon:chest", &"quest": "icon:quests",
	&"calendar": "icon:calendar", &"zen": "icon:zen", &"album": "icon:album", &"house": "icon:house",
	&"pajama_0": "pajama:0", &"pajama_1": "pajama:1", &"pajama_2": "pajama:2", &"pajama_3": "pajama:3",
	&"pajama_4": "pajama:4", &"pajama_5": "pajama:5", &"pajama_6": "pajama:6",
	&"undo": "icon:undo", &"restart": "icon:restart", &"hint_lantern": "icon:hint_lantern",
	&"fit_zoom": "icon:fit_zoom", &"camera": "icon:camera", &"gift": "icon:gift",
	&"golden_shard": "icon:golden_shard", &"close_x": "icon:close_x", &"moon": "icon:moon",
	&"pajama": "icon:pajama", &"quests": "icon:quests",
	&"diff_easy": "icon:diff_easy", &"diff_medium": "icon:diff_medium", &"diff_hard": "icon:diff_hard",
	&"quest_big_bed": "icon:quest_big_bed", &"quest_blanket": "icon:quest_blanket",
	&"quest_buy_item": "icon:quest_buy_item", &"quest_hintless": "icon:quest_hintless",
	&"quest_peak": "icon:quest_peak", &"quest_pet_cat": "icon:quest_pet_cat", &"quest_speed": "icon:quest_speed",
	&"sec_accessibility": "icon:sec_accessibility", &"sec_assists": "icon:sec_assists",
	&"sec_audio": "icon:sec_audio", &"sec_controls": "icon:sec_controls",
	&"sec_language": "icon:sec_language", &"sec_theme": "icon:sec_theme",
	&"slot_cat_bed": "icon:slot_cat_bed", &"slot_curtain": "icon:slot_curtain", &"slot_lamp": "icon:slot_lamp",
	&"slot_painting": "icon:slot_painting", &"slot_plant": "icon:slot_plant", &"slot_rug": "icon:slot_rug",
	&"slot_scratcher": "icon:slot_scratcher", &"slot_shelf": "icon:slot_shelf", &"slot_sofa": "icon:slot_sofa",
	&"slot_toy": "icon:slot_toy",
	&"chest_closed": "kit:chest_closed", &"chest_open": "kit:chest_open", &"doorway": "kit:doorway",
	&"notif_dot": "kit:notif_dot",
	&"fish": "vfx:fish_md", &"gold_star": "vfx:gold_star", &"star_glow": "vfx:star_glow_1",
	&"golden_ring": "vfx:golden_ring", &"lamp_halo": "vfx:lamp_halo", &"medallion": "vfx:medallion_pamuk",
	&"zzz": "vfx:zzz_1",
}

## Art pack ids without their own vector glyph -> the vector glyph drawn when the picture is missing.
const VECTOR_FALLBACK: Dictionary[StringName, StringName] = {
	&"undo": &"back", &"restart": &"back", &"hint_lantern": &"bulb", &"fit_zoom": &"loupe",
	&"camera": &"eye", &"gift": &"chest", &"golden_shard": &"sparkle", &"close_x": &"close",
	&"moon": &"moon_star", &"pajama": &"pajama_1", &"quests": &"quest",
	&"diff_easy": &"paw", &"diff_medium": &"star", &"diff_hard": &"moon_star",
	&"quest_big_bed": &"house", &"quest_blanket": &"pajama_4", &"quest_buy_item": &"house",
	&"quest_hintless": &"bulb", &"quest_peak": &"star", &"quest_pet_cat": &"heart", &"quest_speed": &"clock",
	&"sec_accessibility": &"eye", &"sec_assists": &"bulb", &"sec_audio": &"speaker", &"sec_controls": &"paw",
	&"sec_language": &"globe", &"sec_theme": &"moon_star",
	&"slot_cat_bed": &"house", &"slot_curtain": &"house", &"slot_lamp": &"bulb", &"slot_painting": &"album",
	&"slot_plant": &"zen", &"slot_rug": &"house", &"slot_scratcher": &"paw", &"slot_shelf": &"album",
	&"slot_sofa": &"house", &"slot_toy": &"heart",
	&"chest_closed": &"chest", &"chest_open": &"chest", &"doorway": &"house", &"notif_dot": &"heart",
	&"fish": &"heart", &"gold_star": &"star", &"star_glow": &"star", &"golden_ring": &"sparkle",
	&"lamp_halo": &"sparkle", &"medallion": &"paw", &"zzz": &"moon_star",
}

## Downscaled copies are made at these pixel sizes so small icons stay smooth (pack pictures have no mipmaps).
const _SIZE_BUCKETS: Array[int] = [24, 32, 48, 64, 96, 128, 192]
## Device pixels per logical pixel assumed when picking a bucket (720 px logical on ~1080 px phones).
const _DENSITY: float = 1.5

static var _picture_cache: Dictionary[StringName, Texture2D] = {}
static var _missing: Dictionary[StringName, bool] = {}


## Returns true when id is a supported icon identifier in IDS.
static func has(id: StringName) -> bool:
	return IDS.has(id)


## Returns the full-size art pack picture for id, or null when the id has none or the file is missing.
static func picture(id: StringName) -> Texture2D:
	if _picture_cache.has(id):
		return _picture_cache[id]
	if _missing.has(id) or not PICTURES.has(id):
		return null
	var spec: String = PICTURES[id]
	var sep: int = spec.find(":")
	var kind: String = spec.substr(0, sep)
	var file: String = spec.substr(sep + 1)
	var tex: Texture2D = null
	match kind:
		"icon":
			tex = ArtAssets.icon(file)
		"kit":
			tex = ArtAssets.kit(file)
		"vfx":
			tex = ArtAssets.vfx(file)
		"board":
			tex = ArtAssets.board_tex(file)
		"pajama":
			tex = ArtAssets.pajama_stage(int(file))
	if tex == null:
		_missing[id] = true
		return null
	_picture_cache[id] = tex
	return tex


## Returns true when id has an art pack picture on disk.
static func has_picture(id: StringName) -> bool:
	return picture(id) != null


## Returns the picture for id downscaled to suit a rect of `logical_px` (cached per size bucket).
static func picture_for_size(id: StringName, logical_px: float) -> Texture2D:
	var tex: Texture2D = picture(id)
	if tex == null:
		return null
	var full: int = int(maxf(tex.get_width(), tex.get_height()))
	var want: float = logical_px * _DENSITY
	for b: int in _SIZE_BUCKETS:
		if float(b) >= want:
			if b >= full:
				return tex
			return ArtAssets.sized_texture(tex, b)
	return tex


## Draws the icon identified by id centred inside rect: the art pack picture (keeping its aspect,
## alpha from primary.a) when there is one, else the vector glyph in primary, secondary and ink.
static func draw(ci: CanvasItem, id: StringName, rect: Rect2, primary: Color, secondary: Color, ink: Color) -> void:
	if ci == null or rect.size.x <= 1.0 or rect.size.y <= 1.0:
		return
	var one_colour: bool = primary.is_equal_approx(secondary) and primary.is_equal_approx(ink)
	if not one_colour:
		var tex: Texture2D = picture_for_size(id, minf(rect.size.x, rect.size.y))
		if tex != null:
			ArtAssets.draw_contain(ci, tex, rect, Color(1.0, 1.0, 1.0, primary.a))
			return
	draw_vector(ci, id, rect, primary, secondary, ink)


## Draws the code-drawn vector glyph for id (art pack ids map to their nearest vector glyph).
static func draw_vector(ci: CanvasItem, id: StringName, rect: Rect2, primary: Color, secondary: Color, ink: Color) -> void:
	if ci == null or rect.size.x <= 1.0 or rect.size.y <= 1.0:
		return
	var vid: StringName = VECTOR_FALLBACK.get(id, id) as StringName
	var s: float = minf(rect.size.x, rect.size.y)
	var c: Vector2 = rect.get_center()
	match vid:
		&"back":
			_draw_back(ci, c, s, ink)
		&"close":
			_draw_close(ci, c, s, ink)
		&"settings":
			_draw_settings(ci, c, s, primary, secondary, ink)
		&"share":
			_draw_share(ci, c, s, primary, secondary, ink)
		&"lock":
			_draw_lock(ci, c, s, primary, secondary, ink)
		&"check":
			_draw_check(ci, c, s, ink)
		&"plus":
			_draw_plus(ci, c, s, ink)
		&"minus":
			_draw_minus(ci, c, s, ink)
		&"bulb":
			_draw_bulb(ci, c, s, primary, secondary, ink)
		&"clock":
			_draw_clock(ci, c, s, primary, secondary, ink)
		&"globe":
			_draw_globe(ci, c, s, primary, secondary, ink)
		&"speaker":
			_draw_speaker(ci, c, s, primary, ink)
		&"eye":
			_draw_eye(ci, c, s, primary, secondary, ink)
		&"loupe":
			_draw_loupe(ci, c, s, primary, secondary, ink)
		&"sparkle":
			_draw_sparkle(ci, c, s, primary, ink)
		&"star":
			_draw_star(ci, c, s, primary, ink)
		&"heart":
			_draw_heart(ci, c, s, primary, ink)
		&"paw":
			_draw_paw(ci, c, s, primary, ink)
		&"moon_star":
			_draw_moon_star(ci, c, s, primary, ink)
		&"snowflake":
			_draw_snowflake(ci, c, s, primary, secondary, ink)
		&"chest":
			_draw_chest(ci, c, s, primary, secondary, ink)
		&"quest":
			_draw_quest(ci, c, s, primary, secondary, ink)
		&"calendar":
			_draw_calendar(ci, c, s, primary, secondary, ink)
		&"zen":
			_draw_zen(ci, c, s, primary, secondary, ink)
		&"album":
			_draw_album(ci, c, s, primary, secondary, ink)
		&"house":
			_draw_house(ci, c, s, primary, secondary, ink)
		&"pajama_0":
			_draw_pajama_0(ci, c, s, primary, secondary, ink)
		&"pajama_1":
			_draw_pajama_1(ci, c, s, primary, secondary, ink)
		&"pajama_2":
			_draw_pajama_2(ci, c, s, primary, secondary, ink)
		&"pajama_3":
			_draw_pajama_3(ci, c, s, primary, secondary, ink)
		&"pajama_4":
			_draw_pajama_4(ci, c, s, primary, secondary, ink)
		&"pajama_5":
			_draw_pajama_5(ci, c, s, primary, secondary, ink)
		&"pajama_6":
			_draw_pajama_6(ci, c, s, primary, secondary, ink)


## Renders a ShapeLibrary.mask() row grid ('.' playable, '_' void) as a cozy miniature quilt silhouette.
static func draw_shape_silhouette(ci: CanvasItem, rows: PackedStringArray, rect: Rect2, fill: Color, ink: Color) -> void:
	if ci == null or rows.is_empty() or rect.size.x <= 1.0 or rect.size.y <= 1.0:
		return
	var h: int = rows.size()
	var w: int = 0
	for row: String in rows:
		if row.length() > w:
			w = row.length()
	if w <= 0:
		return
	var pad: float = minf(rect.size.x, rect.size.y) * 0.06
	var avail: Vector2 = rect.size - Vector2(pad * 2.0, pad * 2.0)
	if avail.x <= 1.0 or avail.y <= 1.0:
		return
	var cell: float = minf(avail.x / float(w), avail.y / float(h))
	var grid_size: Vector2 = Vector2(float(w) * cell, float(h) * cell)
	var origin: Vector2 = rect.position + (rect.size - grid_size) * 0.5
	var gap: float = clampf(cell * 0.09, 0.35, 1.3)
	var cr: float = clampf(cell * 0.24, 0.8, 3.5)
	var edges: PackedVector2Array = PackedVector2Array()
	for y: int in h:
		var line: String = rows[y]
		for x: int in line.length():
			if line.unicode_at(x) != 46: # '.'
				continue
			var pos: Vector2 = origin + Vector2(float(x) * cell, float(y) * cell)
			var tile: Rect2 = Rect2(pos + Vector2(gap, gap), Vector2(cell - gap * 2.0, cell - gap * 2.0))
			if tile.size.x >= 2.5 and tile.size.y >= 2.5:
				UiDraw.draw_rounded_rect(ci, tile, cr, fill)
			else:
				ci.draw_rect(Rect2(pos, Vector2(cell, cell)), fill, true)
			# Collect outer silhouette perimeter edges for crisp shape readability.
			if not _is_mask_dot(rows, x, y - 1):
				edges.append(pos)
				edges.append(pos + Vector2(cell, 0.0))
			if not _is_mask_dot(rows, x, y + 1):
				edges.append(pos + Vector2(0.0, cell))
				edges.append(pos + Vector2(cell, cell))
			if not _is_mask_dot(rows, x - 1, y):
				edges.append(pos)
				edges.append(pos + Vector2(0.0, cell))
			if not _is_mask_dot(rows, x + 1, y):
				edges.append(pos + Vector2(cell, 0.0))
				edges.append(pos + Vector2(cell, cell))
	if edges.size() >= 2 and ink.a > 0.0:
		var edge_col: Color = Color(ink.r, ink.g, ink.b, ink.a * 0.55)
		ci.draw_multiline(edges, edge_col, clampf(cell * 0.16, 1.0, 2.0), true)


# ---------------------------------------------------------------------------
# Chrome & UI icons
# ---------------------------------------------------------------------------

static func _draw_back(ci: CanvasItem, c: Vector2, s: float, ink: Color) -> void:
	var w: float = maxf(2.0, s * 0.095)
	_round_line(ci, c + Vector2(-0.24, 0.0) * s, c + Vector2(0.30, 0.0) * s, ink, w)
	var chev: PackedVector2Array = PackedVector2Array([
		c + Vector2(0.02, -0.27) * s,
		c + Vector2(-0.27, 0.0) * s,
		c + Vector2(0.02, 0.27) * s,
	])
	_round_polyline(ci, chev, ink, w)


static func _draw_close(ci: CanvasItem, c: Vector2, s: float, ink: Color) -> void:
	var w: float = maxf(2.0, s * 0.095)
	var r: float = s * 0.25
	_round_line(ci, c + Vector2(-r, -r), c + Vector2(r, r), ink, w)
	_round_line(ci, c + Vector2(r, -r), c + Vector2(-r, r), ink, w)


static func _draw_settings(ci: CanvasItem, c: Vector2, s: float, primary: Color, secondary: Color, ink: Color) -> void:
	var out_col: Color = _soft_ink(ink, 0.65)
	var ow: float = maxf(1.2, s * 0.045)
	var teeth: int = 8
	var gear_pts: PackedVector2Array = PackedVector2Array()
	var r_out: float = s * 0.40
	var r_in: float = s * 0.285
	for i: int in teeth:
		var base_a: float = TAU * float(i) / float(teeth) - PI * 0.5
		var step_a: float = TAU / float(teeth)
		gear_pts.append(c + Vector2(cos(base_a - step_a * 0.20), sin(base_a - step_a * 0.20)) * r_in)
		gear_pts.append(c + Vector2(cos(base_a - step_a * 0.14), sin(base_a - step_a * 0.14)) * r_out)
		gear_pts.append(c + Vector2(cos(base_a + step_a * 0.14), sin(base_a + step_a * 0.14)) * r_out)
		gear_pts.append(c + Vector2(cos(base_a + step_a * 0.20), sin(base_a + step_a * 0.20)) * r_in)
	_poly_outlined(ci, gear_pts, primary, out_col, ow)
	ci.draw_arc(c, s * 0.22, -PI * 0.85, -PI * 0.25, 10, primary.lightened(0.32), maxf(1.2, s * 0.04), true)
	ci.draw_circle(c, s * 0.135, secondary)
	ci.draw_arc(c, s * 0.135, 0.0, TAU, 20, out_col, ow, true)


static func _draw_share(ci: CanvasItem, c: Vector2, s: float, primary: Color, secondary: Color, ink: Color) -> void:
	var p_left: Vector2 = c + Vector2(-0.24, 0.0) * s
	var p_top: Vector2 = c + Vector2(0.22, -0.25) * s
	var p_bot: Vector2 = c + Vector2(0.22, 0.25) * s
	var lw: float = maxf(1.8, s * 0.072)
	_round_line(ci, p_left, p_top, ink, lw)
	_round_line(ci, p_left, p_bot, ink, lw)
	var nr: float = s * 0.125
	var ow: float = maxf(1.2, s * 0.045)
	for p: Vector2 in [p_left, p_top, p_bot]:
		ci.draw_circle(p, nr, primary)
		ci.draw_arc(p, nr, 0.0, TAU, 18, ink, ow, true)
		ci.draw_circle(p + Vector2(-nr * 0.28, -nr * 0.28), nr * 0.24, secondary)


static func _draw_lock(ci: CanvasItem, c: Vector2, s: float, primary: Color, secondary: Color, ink: Color) -> void:
	var shackle_w: float = maxf(2.0, s * 0.08)
	var shackle_r: float = s * 0.165
	var shackle_c: Vector2 = c + Vector2(0.0, -0.15) * s
	var shackle: PackedVector2Array = PackedVector2Array()
	shackle.append(Vector2(shackle_c.x - shackle_r, c.y - 0.02 * s))
	for i: int in 13:
		var a: float = lerpf(PI, TAU, float(i) / 12.0)
		shackle.append(shackle_c + Vector2(cos(a) * shackle_r, sin(a) * shackle_r))
	shackle.append(Vector2(shackle_c.x + shackle_r, c.y - 0.02 * s))
	_round_polyline(ci, shackle, ink, shackle_w)
	var body: Rect2 = Rect2(c + Vector2(-0.30, -0.05) * s, Vector2(0.60, 0.43) * s)
	var br: float = s * 0.11
	UiDraw.draw_gradient_rounded_rect(ci, body, br, primary.lightened(0.06), primary.darkened(0.10))
	UiDraw.draw_inner_rim(ci, body, br, Color(1.0, 1.0, 1.0, 0.35), maxf(1.0, s * 0.03))
	_draw_rounded_outline(ci, body, br, _soft_ink(ink, 0.72), maxf(1.2, s * 0.045))
	var key_c: Vector2 = body.get_center() + Vector2(0.0, -0.02 * s)
	ci.draw_circle(key_c, s * 0.062, secondary)
	ci.draw_circle(key_c, s * 0.042, ink)
	_round_line(ci, key_c, key_c + Vector2(0.0, 0.10 * s), ink, maxf(1.5, s * 0.052))


static func _draw_check(ci: CanvasItem, c: Vector2, s: float, ink: Color) -> void:
	var w: float = maxf(2.2, s * 0.105)
	var pts: PackedVector2Array = PackedVector2Array([
		c + Vector2(-0.29, 0.02) * s,
		c + Vector2(-0.07, 0.25) * s,
		c + Vector2(0.32, -0.23) * s,
	])
	_round_polyline(ci, pts, ink, w)


static func _draw_plus(ci: CanvasItem, c: Vector2, s: float, ink: Color) -> void:
	var w: float = maxf(2.2, s * 0.10)
	var r: float = s * 0.27
	_round_line(ci, c + Vector2(-r, 0.0), c + Vector2(r, 0.0), ink, w)
	_round_line(ci, c + Vector2(0.0, -r), c + Vector2(0.0, r), ink, w)


static func _draw_minus(ci: CanvasItem, c: Vector2, s: float, ink: Color) -> void:
	var w: float = maxf(2.2, s * 0.10)
	var r: float = s * 0.28
	_round_line(ci, c + Vector2(-r, 0.0), c + Vector2(r, 0.0), ink, w)


static func _draw_bulb(ci: CanvasItem, c: Vector2, s: float, primary: Color, secondary: Color, ink: Color) -> void:
	var ow: float = maxf(1.2, s * 0.045)
	var out_col: Color = _soft_ink(ink, 0.72)
	# Warm light rays around top of bulb.
	var ray_col: Color = Color(primary.r, primary.g, primary.b, primary.a * 0.72)
	var ray_c: Vector2 = c + Vector2(0.0, -0.09) * s
	for i: int in 5:
		var a: float = lerpf(-PI * 0.92, -PI * 0.08, float(i) / 4.0)
		var dir: Vector2 = Vector2(cos(a), sin(a))
		_round_line(ci, ray_c + dir * (s * 0.34), ray_c + dir * (s * 0.43), ray_col, maxf(1.4, s * 0.045))
	# Bulb glass silhouette (smooth pear contour).
	var pts: PackedVector2Array = PackedVector2Array()
	var br: float = s * 0.245
	for i: int in 19:
		var a: float = lerpf(PI * 0.26, -PI * 1.26, float(i) / 18.0)
		pts.append(ray_c + Vector2(cos(a) * br, sin(a) * br))
	pts.append(c + Vector2(-0.11, 0.22) * s)
	pts.append(c + Vector2(0.11, 0.22) * s)
	_poly_outlined(ci, pts, primary, out_col, ow)
	# Glass specular sheen + cozy filament.
	ci.draw_arc(ray_c, br * 0.66, -PI * 0.85, -PI * 0.38, 8, primary.lightened(0.36), maxf(1.3, s * 0.045), true)
	var fil: PackedVector2Array = PackedVector2Array([
		c + Vector2(-0.055, 0.16) * s,
		c + Vector2(-0.055, -0.02) * s,
		c + Vector2(0.0, -0.07) * s,
		c + Vector2(0.055, -0.02) * s,
		c + Vector2(0.055, 0.16) * s,
	])
	ci.draw_polyline(fil, _soft_ink(ink, 0.45), maxf(1.0, s * 0.032), true)
	# Screw cap base.
	var cap: Rect2 = Rect2(c + Vector2(-0.125, 0.21) * s, Vector2(0.25, 0.13) * s)
	UiDraw.draw_rounded_rect(ci, cap, s * 0.05, secondary.darkened(0.10))
	_draw_rounded_outline(ci, cap, s * 0.05, out_col, ow)
	_round_line(ci, c + Vector2(-0.07, 0.37) * s, c + Vector2(0.07, 0.37) * s, out_col, maxf(1.5, s * 0.05))


static func _draw_clock(ci: CanvasItem, c: Vector2, s: float, primary: Color, secondary: Color, ink: Color) -> void:
	var ow: float = maxf(1.2, s * 0.045)
	var out_col: Color = _soft_ink(ink, 0.72)
	var face_c: Vector2 = c + Vector2(0.0, 0.04) * s
	var r: float = s * 0.33
	# Little alarm feet and top bells.
	_round_line(ci, face_c + Vector2(-0.20, 0.26) * s, face_c + Vector2(-0.27, 0.35) * s, out_col, maxf(1.6, s * 0.06))
	_round_line(ci, face_c + Vector2(0.20, 0.26) * s, face_c + Vector2(0.27, 0.35) * s, out_col, maxf(1.6, s * 0.06))
	for sign_x: float in [-1.0, 1.0]:
		var bell_c: Vector2 = face_c + Vector2(sign_x * 0.26, -0.27) * s
		_draw_rot_ellipse(ci, bell_c, Vector2(0.12, 0.075) * s, sign_x * 0.65, primary, 14)
		_draw_rot_ellipse_outline(ci, bell_c, Vector2(0.12, 0.075) * s, sign_x * 0.65, out_col, ow, 14)
	# Outer rim + face.
	ci.draw_circle(face_c, r, primary)
	ci.draw_circle(face_c, r * 0.80, secondary)
	ci.draw_arc(face_c, r, 0.0, TAU, 28, out_col, ow, true)
	# Cardinal hour dots + clock hands.
	for k: int in 4:
		var a: float = float(k) * PI * 0.5
		ci.draw_circle(face_c + Vector2(cos(a), sin(a)) * (r * 0.62), maxf(1.0, s * 0.025), _soft_ink(ink, 0.45))
	var hw: float = maxf(1.5, s * 0.055)
	_round_line(ci, face_c, face_c + Vector2(0.0, -r * 0.52), ink, hw)
	_round_line(ci, face_c, face_c + Vector2(r * 0.36, -r * 0.16), ink, hw)
	ci.draw_circle(face_c, maxf(1.5, s * 0.042), primary.darkened(0.12))


static func _draw_globe(ci: CanvasItem, c: Vector2, s: float, primary: Color, secondary: Color, ink: Color) -> void:
	var r: float = s * 0.36
	var ow: float = maxf(1.3, s * 0.048)
	var line_col: Color = _soft_ink(ink, 0.72)
	ci.draw_circle(c, r, primary.lerp(secondary, 0.35))
	# Latitude arcs (upper and lower) + equator.
	var lat_y: float = r * 0.46
	var lat_x: float = sqrt(maxf(0.0, r * r - lat_y * lat_y))
	ci.draw_line(c + Vector2(-r, 0.0), c + Vector2(r, 0.0), line_col, ow, true)
	ci.draw_line(c + Vector2(-lat_x, -lat_y), c + Vector2(lat_x, -lat_y), line_col, ow * 0.85, true)
	ci.draw_line(c + Vector2(-lat_x, lat_y), c + Vector2(lat_x, lat_y), line_col, ow * 0.85, true)
	# Meridian ellipse + central vertical axis.
	ci.draw_line(c + Vector2(0.0, -r), c + Vector2(0.0, r), line_col, ow * 0.85, true)
	_draw_ellipse_outline(ci, c, Vector2(r * 0.52, r), line_col, ow * 0.9, 24)
	# Specular glint + outer border.
	ci.draw_circle(c + Vector2(-r * 0.34, -r * 0.34), r * 0.13, Color(1.0, 1.0, 1.0, 0.45))
	ci.draw_arc(c, r, 0.0, TAU, 28, ink, ow, true)


static func _draw_speaker(ci: CanvasItem, c: Vector2, s: float, primary: Color, ink: Color) -> void:
	var ow: float = maxf(1.3, s * 0.048)
	var cone: PackedVector2Array = PackedVector2Array([
		c + Vector2(-0.36, -0.11) * s,
		c + Vector2(-0.15, -0.11) * s,
		c + Vector2(0.05, -0.28) * s,
		c + Vector2(0.05, 0.28) * s,
		c + Vector2(-0.15, 0.11) * s,
		c + Vector2(-0.36, 0.11) * s,
	])
	_poly_outlined(ci, cone, primary, ink, ow)
	var wave_c: Vector2 = c + Vector2(0.04, 0.0) * s
	var ww: float = maxf(1.6, s * 0.062)
	ci.draw_arc(wave_c, s * 0.19, -0.72, 0.72, 12, ink, ww, true)
	ci.draw_arc(wave_c, s * 0.32, -0.78, 0.78, 14, _soft_ink(ink, 0.72), ww, true)


static func _draw_eye(ci: CanvasItem, c: Vector2, s: float, primary: Color, secondary: Color, ink: Color) -> void:
	var ow: float = maxf(1.4, s * 0.052)
	var pts: PackedVector2Array = PackedVector2Array()
	var steps: int = 12
	var half_w: float = s * 0.40
	var peak_h: float = s * 0.26
	for i: int in range(steps + 1):
		var t: float = float(i) / float(steps)
		var x: float = lerpf(-half_w, half_w, t)
		var y: float = -sin(t * PI) * peak_h
		pts.append(c + Vector2(x, y))
	for i: int in range(1, steps):
		var t: float = float(i) / float(steps)
		var x: float = lerpf(half_w, -half_w, t)
		var y: float = sin(t * PI) * peak_h
		pts.append(c + Vector2(x, y))
	_poly_outlined(ci, pts, secondary, ink, ow)
	ci.draw_circle(c, s * 0.155, primary)
	ci.draw_arc(c, s * 0.155, 0.0, TAU, 20, _soft_ink(ink, 0.65), ow * 0.8, true)
	ci.draw_circle(c, s * 0.075, ink)
	ci.draw_circle(c + Vector2(-0.055, -0.055) * s, s * 0.036, Color(1.0, 1.0, 1.0, 0.92))


static func _draw_loupe(ci: CanvasItem, c: Vector2, s: float, primary: Color, secondary: Color, ink: Color) -> void:
	var lens_c: Vector2 = c + Vector2(-0.07, -0.07) * s
	var lr: float = s * 0.26
	var handle_start: Vector2 = lens_c + Vector2(lr * 0.70, lr * 0.70)
	var handle_end: Vector2 = c + Vector2(0.35, 0.35) * s
	_round_line(ci, handle_start, handle_end, ink, maxf(2.6, s * 0.125))
	_round_line(ci, handle_start, handle_end, primary.darkened(0.12), maxf(1.4, s * 0.06))
	ci.draw_circle(lens_c, lr, primary.lerp(secondary, 0.68))
	ci.draw_arc(lens_c, lr * 0.66, -PI * 0.85, -PI * 0.35, 8, Color(1.0, 1.0, 1.0, 0.65), maxf(1.3, s * 0.048), true)
	ci.draw_arc(lens_c, lr, 0.0, TAU, 24, primary, maxf(2.0, s * 0.075), true)
	ci.draw_arc(lens_c, lr + maxf(0.8, s * 0.025), 0.0, TAU, 24, _soft_ink(ink, 0.72), maxf(1.2, s * 0.042), true)


static func _draw_sparkle(ci: CanvasItem, c: Vector2, s: float, primary: Color, ink: Color) -> void:
	var out_col: Color = _soft_ink(ink, 0.60)
	var ow: float = maxf(1.1, s * 0.04)
	var main_c: Vector2 = c + Vector2(-0.05, 0.03) * s
	_draw_sparkle_4(ci, main_c, s * 0.36, primary, out_col, ow)
	_draw_sparkle_4(ci, main_c, s * 0.16, primary.lightened(0.36), Color(0, 0, 0, 0), 0.0)
	_draw_sparkle_4(ci, c + Vector2(0.27, -0.25) * s, s * 0.145, primary.lightened(0.16), out_col, ow * 0.8)
	_draw_sparkle_4(ci, c + Vector2(0.28, 0.22) * s, s * 0.105, primary.lightened(0.24), Color(0, 0, 0, 0), 0.0)


static func _draw_star(ci: CanvasItem, c: Vector2, s: float, primary: Color, ink: Color) -> void:
	var out_col: Color = _soft_ink(ink, 0.68)
	var ow: float = maxf(1.2, s * 0.045)
	var star_c: Vector2 = c + Vector2(0.0, 0.03) * s
	_draw_star_poly(ci, star_c, s * 0.40, s * 0.20, 5, -PI * 0.5, primary, out_col, ow)
	# Warm inner highlight diamond on top-left lobe.
	_draw_star_poly(ci, star_c + Vector2(-0.03, -0.04) * s, s * 0.18, s * 0.09, 5, -PI * 0.5,
		primary.lightened(0.28), Color(0, 0, 0, 0), 0.0)


static func _draw_heart(ci: CanvasItem, c: Vector2, s: float, primary: Color, ink: Color) -> void:
	var out_col: Color = _soft_ink(ink, 0.68)
	var ow: float = maxf(1.2, s * 0.045)
	var pts: PackedVector2Array = PackedVector2Array()
	var steps: int = 28
	var scale_x: float = s * 0.024
	var scale_y: float = s * 0.025
	var hc: Vector2 = c + Vector2(0.0, -0.02) * s
	for i: int in steps:
		var t: float = TAU * float(i) / float(steps)
		var st: float = sin(t)
		var hx: float = 16.0 * st * st * st
		var hy: float = -(13.0 * cos(t) - 5.0 * cos(2.0 * t) - 2.0 * cos(3.0 * t) - cos(4.0 * t))
		pts.append(hc + Vector2(hx * scale_x, hy * scale_y))
	_poly_outlined(ci, pts, primary, out_col, ow)
	_draw_rot_ellipse(ci, c + Vector2(-0.15, -0.14) * s, Vector2(0.085, 0.048) * s, -0.55, primary.lightened(0.35), 12)


# ---------------------------------------------------------------------------
# Cozy storybook motifs
# ---------------------------------------------------------------------------

static func _draw_paw(ci: CanvasItem, c: Vector2, s: float, primary: Color, ink: Color) -> void:
	var out_col: Color = _soft_ink(ink, 0.55)
	var ow: float = maxf(1.1, s * 0.038)
	var hi: Color = primary.lightened(0.32)
	var shade: Color = primary.darkened(0.12)
	# Main pad (plump cozy cushion).
	var pad_c: Vector2 = c + Vector2(0.0, 0.16) * s
	var pad_r: Vector2 = Vector2(0.25, 0.20) * s
	_draw_ellipse(ci, pad_c, pad_r, primary, 22)
	_draw_ellipse(ci, pad_c + Vector2(0.0, 0.04) * s, Vector2(0.21, 0.12) * s, Color(shade.r, shade.g, shade.b, 0.32), 18)
	_draw_ellipse(ci, pad_c + Vector2(-0.06, -0.05) * s, Vector2(0.09, 0.05) * s, Color(hi.r, hi.g, hi.b, 0.65), 12)
	_draw_ellipse_outline(ci, pad_c, pad_r, out_col, ow, 22)
	# Four softly tilted toe beans with tiny highlight dots.
	var toes: Array[Vector3] = [
		Vector3(-0.29, -0.05, -0.35),
		Vector3(-0.11, -0.25, -0.12),
		Vector3(0.11, -0.25, 0.12),
		Vector3(0.29, -0.05, 0.35),
	]
	var toe_r: Vector2 = Vector2(0.095, 0.118) * s
	for t: Vector3 in toes:
		var tc: Vector2 = c + Vector2(t.x, t.y) * s
		_draw_rot_ellipse(ci, tc, toe_r, t.z, primary, 16)
		_draw_rot_ellipse_outline(ci, tc, toe_r, t.z, out_col, ow, 16)
		ci.draw_circle(tc + Vector2(-0.025, -0.032) * s, s * 0.028, Color(hi.r, hi.g, hi.b, 0.72))


static func _draw_moon_star(ci: CanvasItem, c: Vector2, s: float, primary: Color, ink: Color) -> void:
	var out_col: Color = _soft_ink(ink, 0.65)
	var ow: float = maxf(1.2, s * 0.042)
	# True crescent polygon from two intersecting circles (never uses an opaque cutout circle).
	var mc: Vector2 = c + Vector2(-0.05, 0.04) * s
	var outer_r: float = s * 0.38
	var ic: Vector2 = mc + Vector2(outer_r * 0.56, -outer_r * 0.30)
	var inner_r: float = outer_r * 0.80
	var d: float = mc.distance_to(ic)
	var dir_ang: float = (ic - mc).angle()
	var cos_a: float = clampf((outer_r * outer_r + d * d - inner_r * inner_r) / (2.0 * outer_r * d), -1.0, 1.0)
	var half_outer: float = acos(cos_a)
	var a_start: float = dir_ang + half_outer
	var a_end: float = dir_ang + TAU - half_outer
	var pts: PackedVector2Array = PackedVector2Array()
	var outer_steps: int = 18
	for i: int in range(outer_steps + 1):
		var a: float = lerpf(a_start, a_end, float(i) / float(outer_steps))
		pts.append(mc + Vector2(cos(a) * outer_r, sin(a) * outer_r))
	var p_end: Vector2 = mc + Vector2(cos(a_end) * outer_r, sin(a_end) * outer_r)
	var p_start: Vector2 = mc + Vector2(cos(a_start) * outer_r, sin(a_start) * outer_r)
	var inner_mid: float = (mc - ic).angle()
	var ia0: float = wrapf((p_end - ic).angle() - inner_mid, -PI, PI)
	var ia1: float = wrapf((p_start - ic).angle() - inner_mid, -PI, PI)
	var inner_steps: int = 14
	for i: int in range(1, inner_steps):
		var a: float = inner_mid + lerpf(ia0, ia1, float(i) / float(inner_steps))
		pts.append(ic + Vector2(cos(a) * inner_r, sin(a) * inner_r))
	_poly_outlined(ci, pts, primary, out_col, ow)
	# Warm highlight arc along outer belly.
	ci.draw_arc(mc, outer_r * 0.78, dir_ang + half_outer + 0.55, dir_ang + TAU - half_outer - 0.55,
		10, Color(primary.lightened(0.35).r, primary.lightened(0.35).g, primary.lightened(0.35).b, 0.75),
		maxf(1.2, s * 0.036), true)
	# Companion twinkle star tucked into the crescent hollow.
	_draw_sparkle_4(ci, c + Vector2(0.24, -0.22) * s, s * 0.145, primary.lightened(0.24), out_col, ow * 0.85)


static func _draw_snowflake(ci: CanvasItem, c: Vector2, s: float, primary: Color, secondary: Color, ink: Color) -> void:
	var r: float = s * 0.40
	var lw: float = maxf(1.6, s * 0.068)
	var bw: float = maxf(1.2, s * 0.048)
	var out_col: Color = _soft_ink(ink, 0.45)
	for k: int in 3:
		var a: float = -PI * 0.5 + float(k) * (PI / 3.0)
		var d: Vector2 = Vector2(cos(a), sin(a))
		var perp: Vector2 = Vector2(-d.y, d.x)
		_round_line(ci, c - d * r, c + d * r, primary, lw)
		for sign_dir: float in [-1.0, 1.0]:
			var base: Vector2 = c + d * (r * 0.56 * sign_dir)
			var out_pt: Vector2 = c + d * (r * 0.80 * sign_dir)
			var side: Vector2 = perp * (r * 0.25)
			_round_line(ci, base, out_pt + side, primary, bw)
			_round_line(ci, base, out_pt - side, primary, bw)
	# Center crystal hexagon.
	var hex: PackedVector2Array = PackedVector2Array()
	var hr: float = s * 0.115
	for k: int in 6:
		var a: float = float(k) * (TAU / 6.0) - PI * 0.5
		hex.append(c + Vector2(cos(a) * hr, sin(a) * hr))
	_poly_outlined(ci, hex, secondary, out_col, maxf(1.0, s * 0.035))


static func _draw_chest(ci: CanvasItem, c: Vector2, s: float, primary: Color, secondary: Color, ink: Color) -> void:
	var ow: float = maxf(1.2, s * 0.045)
	var out_col: Color = _soft_ink(ink, 0.75)
	var wood_dark: Color = primary.darkened(0.18)
	var wood_light: Color = primary.lightened(0.12)
	# Lower wooden box.
	var base: Rect2 = Rect2(c + Vector2(-0.35, -0.02) * s, Vector2(0.70, 0.36) * s)
	UiDraw.draw_gradient_rounded_rect(ci, base, s * 0.07, primary, wood_dark)
	_draw_rounded_outline(ci, base, s * 0.07, out_col, ow)
	# Domed lid.
	var lid: Rect2 = Rect2(c + Vector2(-0.38, -0.27) * s, Vector2(0.76, 0.27) * s)
	UiDraw.draw_gradient_rounded_rect(ci, lid, s * 0.13, wood_light, primary)
	UiDraw.draw_inner_rim(ci, lid, s * 0.13, Color(1.0, 1.0, 1.0, 0.40), maxf(1.0, s * 0.032))
	_draw_rounded_outline(ci, lid, s * 0.13, out_col, ow)
	# Ribbon / brass side straps.
	var strap_w: float = s * 0.075
	for sx: float in [-0.21, 0.21]:
		var strap: Rect2 = Rect2(Vector2(c.x + sx * s - strap_w * 0.5, lid.position.y + s * 0.02),
			Vector2(strap_w, base.end.y - lid.position.y - s * 0.04))
		UiDraw.draw_rounded_rect(ci, strap, s * 0.025, secondary)
		_draw_rounded_outline(ci, strap, s * 0.025, out_col, ow * 0.8)
	# Center gold clasp.
	var clasp: Rect2 = Rect2(c + Vector2(-0.085, -0.09) * s, Vector2(0.17, 0.18) * s)
	UiDraw.draw_rounded_rect(ci, clasp, s * 0.045, primary.lightened(0.32))
	_draw_rounded_outline(ci, clasp, s * 0.045, out_col, ow)
	ci.draw_circle(clasp.get_center(), s * 0.032, ink)


static func _draw_quest(ci: CanvasItem, c: Vector2, s: float, primary: Color, secondary: Color, ink: Color) -> void:
	var ow: float = maxf(1.2, s * 0.045)
	var out_col: Color = _soft_ink(ink, 0.72)
	var page: Rect2 = Rect2(c + Vector2(-0.29, -0.34) * s, Vector2(0.58, 0.68) * s)
	UiDraw.draw_rounded_rect(ci, page, s * 0.09, secondary)
	_draw_rounded_outline(ci, page, s * 0.09, out_col, ow)
	# Cozy top clip / header tab.
	var tab: Rect2 = Rect2(c + Vector2(-0.15, -0.40) * s, Vector2(0.30, 0.12) * s)
	UiDraw.draw_rounded_rect(ci, tab, s * 0.05, primary)
	_draw_rounded_outline(ci, tab, s * 0.05, out_col, ow)
	# Two checklist rows.
	var lw: float = maxf(1.4, s * 0.05)
	for row_y: float in [-0.11, 0.09]:
		var y: float = c.y + row_y * s
		ci.draw_circle(Vector2(c.x - 0.15 * s, y), s * 0.045, primary)
		_round_line(ci, Vector2(c.x - 0.04 * s, y), Vector2(c.x + 0.18 * s, y), _soft_ink(ink, 0.65), lw)
	# Bottom-right mini star seal.
	_draw_star_poly(ci, c + Vector2(0.21, 0.24) * s, s * 0.15, s * 0.075, 5, -PI * 0.5, primary, out_col, ow * 0.85)


static func _draw_calendar(ci: CanvasItem, c: Vector2, s: float, primary: Color, secondary: Color, ink: Color) -> void:
	var ow: float = maxf(1.2, s * 0.045)
	var out_col: Color = _soft_ink(ink, 0.72)
	var card: Rect2 = Rect2(c + Vector2(-0.34, -0.26) * s, Vector2(0.68, 0.62) * s)
	UiDraw.draw_rounded_rect(ci, card, s * 0.10, secondary)
	var header: Rect2 = Rect2(card.position, Vector2(card.size.x, 0.20 * s))
	UiDraw.draw_rounded_rect(ci, header, s * 0.10, primary)
	# Flatten lower corners of header bar seamlessly.
	ci.draw_rect(Rect2(Vector2(header.position.x, header.position.y + header.size.y * 0.5),
		Vector2(header.size.x, header.size.y * 0.5)), primary, true)
	ci.draw_line(Vector2(card.position.x, header.end.y), Vector2(card.end.x, header.end.y), out_col, ow, true)
	_draw_rounded_outline(ci, card, s * 0.10, out_col, ow)
	# Two binder rings.
	for rx: float in [-0.16, 0.16]:
		_round_line(ci, c + Vector2(rx, -0.34) * s, c + Vector2(rx, -0.20) * s, ink, maxf(1.8, s * 0.068))
	# 3x2 day dots with today highlighted.
	var dot_r: float = maxf(1.5, s * 0.045)
	for gy: int in 2:
		for gx: int in 3:
			var dp: Vector2 = c + Vector2(lerpf(-0.18, 0.18, float(gx) / 2.0), lerpf(0.06, 0.22, float(gy))) * s
			var is_today: bool = gx == 2 and gy == 0
			ci.draw_circle(dp, dot_r * (1.25 if is_today else 1.0), primary if is_today else _soft_ink(ink, 0.35))


static func _draw_zen(ci: CanvasItem, c: Vector2, s: float, primary: Color, secondary: Color, ink: Color) -> void:
	var ow: float = maxf(1.1, s * 0.04)
	var out_col: Color = _soft_ink(ink, 0.65)
	var base: Vector2 = c + Vector2(0.0, 0.24) * s
	# Outer calm leaves.
	for sign_x: float in [-1.0, 1.0]:
		var leaf_c: Vector2 = base + Vector2(sign_x * 0.24, -0.05) * s
		_draw_rot_ellipse(ci, leaf_c, Vector2(0.16, 0.075) * s, sign_x * -0.45, secondary, 14)
		_draw_rot_ellipse_outline(ci, leaf_c, Vector2(0.16, 0.075) * s, sign_x * -0.45, out_col, ow, 14)
	# Side lotus petals.
	for sign_x: float in [-1.0, 1.0]:
		var petal_c: Vector2 = base + Vector2(sign_x * 0.16, -0.18) * s
		_draw_rot_ellipse(ci, petal_c, Vector2(0.11, 0.22) * s, sign_x * 0.42, primary.lightened(0.14), 16)
		_draw_rot_ellipse_outline(ci, petal_c, Vector2(0.11, 0.22) * s, sign_x * 0.42, out_col, ow, 16)
	# Center upright lotus petal.
	var mid_c: Vector2 = base + Vector2(0.0, -0.24) * s
	_draw_ellipse(ci, mid_c, Vector2(0.125, 0.25) * s, primary, 18)
	_draw_ellipse(ci, mid_c + Vector2(-0.025, -0.04) * s, Vector2(0.045, 0.11) * s, primary.lightened(0.32), 12)
	_draw_ellipse_outline(ci, mid_c, Vector2(0.125, 0.25) * s, out_col, ow, 18)
	# Gentle breath line underneath.
	_round_line(ci, c + Vector2(-0.24, 0.34) * s, c + Vector2(0.24, 0.34) * s, _soft_ink(ink, 0.50), maxf(1.4, s * 0.048))


static func _draw_album(ci: CanvasItem, c: Vector2, s: float, primary: Color, secondary: Color, ink: Color) -> void:
	var ow: float = maxf(1.2, s * 0.045)
	var out_col: Color = _soft_ink(ink, 0.72)
	var book: Rect2 = Rect2(c + Vector2(-0.31, -0.35) * s, Vector2(0.64, 0.70) * s)
	UiDraw.draw_rounded_rect(ci, book, s * 0.08, primary)
	# Left spine band.
	var spine: Rect2 = Rect2(book.position, Vector2(0.14 * s, book.size.y))
	UiDraw.draw_rounded_rect(ci, spine, s * 0.08, primary.darkened(0.18))
	ci.draw_line(Vector2(spine.end.x, book.position.y), Vector2(spine.end.x, book.end.y), out_col, ow, true)
	_draw_rounded_outline(ci, book, s * 0.08, out_col, ow)
	# Cream photo frame on cover with tiny cat silhouette.
	var frame: Rect2 = Rect2(c + Vector2(-0.08, -0.18) * s, Vector2(0.32, 0.32) * s)
	UiDraw.draw_rounded_rect(ci, frame, s * 0.04, secondary)
	_draw_rounded_outline(ci, frame, s * 0.04, out_col, ow * 0.8)
	var fc: Vector2 = frame.get_center() + Vector2(0.0, 0.03 * s)
	var ear_l: PackedVector2Array = PackedVector2Array([
		fc + Vector2(-0.08, -0.02) * s, fc + Vector2(-0.07, -0.11) * s, fc + Vector2(-0.01, -0.05) * s,
	])
	var ear_r: PackedVector2Array = PackedVector2Array([
		fc + Vector2(0.08, -0.02) * s, fc + Vector2(0.07, -0.11) * s, fc + Vector2(0.01, -0.05) * s,
	])
	ci.draw_colored_polygon(ear_l, primary.darkened(0.10))
	ci.draw_colored_polygon(ear_r, primary.darkened(0.10))
	ci.draw_circle(fc, s * 0.075, primary.darkened(0.10))


static func _draw_house(ci: CanvasItem, c: Vector2, s: float, primary: Color, secondary: Color, ink: Color) -> void:
	var ow: float = maxf(1.2, s * 0.045)
	var out_col: Color = _soft_ink(ink, 0.72)
	# Chimney behind roof.
	var chim: Rect2 = Rect2(c + Vector2(0.14, -0.32) * s, Vector2(0.12, 0.22) * s)
	UiDraw.draw_rounded_rect(ci, chim, s * 0.03, primary.darkened(0.15))
	_draw_rounded_outline(ci, chim, s * 0.03, out_col, ow)
	# Cottage walls.
	var walls: Rect2 = Rect2(c + Vector2(-0.27, -0.02) * s, Vector2(0.54, 0.37) * s)
	UiDraw.draw_rounded_rect(ci, walls, s * 0.06, secondary)
	_draw_rounded_outline(ci, walls, s * 0.06, out_col, ow)
	# Arched doorway.
	var door: Rect2 = Rect2(c + Vector2(-0.09, 0.11) * s, Vector2(0.18, 0.24) * s)
	UiDraw.draw_rounded_rect(ci, door, s * 0.08, primary.darkened(0.14))
	_draw_rounded_outline(ci, door, s * 0.08, out_col, ow * 0.85)
	# Cozy pitched roof.
	var roof: PackedVector2Array = PackedVector2Array([
		c + Vector2(-0.39, 0.03) * s,
		c + Vector2(0.0, -0.34) * s,
		c + Vector2(0.39, 0.03) * s,
	])
	_poly_outlined(ci, roof, primary, out_col, ow)


# ---------------------------------------------------------------------------
# Pajama Party 7 stage motifs (pajama_0 .. pajama_6)
# ---------------------------------------------------------------------------

## Stage 0: Warm Milk Mug.
static func _draw_pajama_0(ci: CanvasItem, c: Vector2, s: float, primary: Color, secondary: Color, ink: Color) -> void:
	var ow: float = maxf(1.2, s * 0.045)
	var out_col: Color = _soft_ink(ink, 0.72)
	# Handle loop on right.
	var hc: Vector2 = c + Vector2(0.17, 0.12) * s
	ci.draw_arc(hc, s * 0.13, -PI * 0.5, PI * 0.5, 14, ink, maxf(2.0, s * 0.085), true)
	ci.draw_arc(hc, s * 0.13, -PI * 0.5, PI * 0.5, 14, primary, maxf(1.1, s * 0.042), true)
	# Mug body.
	var mug: Rect2 = Rect2(c + Vector2(-0.30, -0.07) * s, Vector2(0.49, 0.42) * s)
	UiDraw.draw_gradient_rounded_rect(ci, mug, s * 0.11, primary.lightened(0.08), primary.darkened(0.10))
	_draw_rounded_outline(ci, mug, s * 0.11, out_col, ow)
	# Warm milk surface ellipse at top.
	_draw_ellipse(ci, c + Vector2(-0.055, -0.04) * s, Vector2(0.21, 0.065) * s, secondary, 16)
	_draw_ellipse_outline(ci, c + Vector2(-0.055, -0.04) * s, Vector2(0.21, 0.065) * s, out_col, ow * 0.8, 16)
	# Rising steam wisps.
	var sw: float = maxf(1.2, s * 0.042)
	for sx: float in [-0.14, 0.03]:
		var steam: PackedVector2Array = PackedVector2Array([
			c + Vector2(sx, -0.17) * s,
			c + Vector2(sx - 0.04, -0.25) * s,
			c + Vector2(sx + 0.03, -0.34) * s,
		])
		_round_polyline(ci, steam, _soft_ink(ink, 0.50), sw)


## Stage 1: Plaid Pajama Swatch.
static func _draw_pajama_1(ci: CanvasItem, c: Vector2, s: float, primary: Color, secondary: Color, ink: Color) -> void:
	var ow: float = maxf(1.2, s * 0.045)
	var out_col: Color = _soft_ink(ink, 0.72)
	var swatch: Rect2 = Rect2(c + Vector2(-0.33, -0.33) * s, Vector2(0.66, 0.66) * s)
	UiDraw.draw_rounded_rect(ci, swatch, s * 0.12, primary)
	# Woven plaid stripes.
	var band_col: Color = Color(secondary.r, secondary.g, secondary.b, 0.52)
	var dark_band: Color = Color(primary.darkened(0.22).r, primary.darkened(0.22).g, primary.darkened(0.22).b, 0.45)
	var bw: float = s * 0.11
	var inner_pad: float = s * 0.06
	ci.draw_rect(Rect2(Vector2(c.x - 0.17 * s, swatch.position.y + inner_pad), Vector2(bw, swatch.size.y - inner_pad * 2.0)), band_col, true)
	ci.draw_rect(Rect2(Vector2(c.x + 0.06 * s, swatch.position.y + inner_pad), Vector2(bw, swatch.size.y - inner_pad * 2.0)), dark_band, true)
	ci.draw_rect(Rect2(Vector2(swatch.position.x + inner_pad, c.y - 0.17 * s), Vector2(swatch.size.x - inner_pad * 2.0, bw)), band_col, true)
	ci.draw_rect(Rect2(Vector2(swatch.position.x + inner_pad, c.y + 0.06 * s), Vector2(swatch.size.x - inner_pad * 2.0, bw)), dark_band, true)
	UiDraw.draw_stitched_border(ci, swatch, s * 0.12, _soft_ink(ink, 0.40), maxf(3.0, s * 0.08), maxf(3.0, s * 0.09), maxf(2.5, s * 0.07), maxf(1.0, s * 0.032))
	_draw_rounded_outline(ci, swatch, s * 0.12, out_col, ow)


## Stage 2: Long Striped Sock.
static func _draw_pajama_2(ci: CanvasItem, c: Vector2, s: float, primary: Color, secondary: Color, ink: Color) -> void:
	var ow: float = maxf(1.2, s * 0.045)
	var out_col: Color = _soft_ink(ink, 0.72)
	# Sock contour (shaft + rounded heel + foot + rounded toe).
	var pts: PackedVector2Array = PackedVector2Array([
		c + Vector2(-0.24, -0.34) * s,
		c + Vector2(0.04, -0.34) * s,
		c + Vector2(0.04, 0.02) * s,
		c + Vector2(0.24, 0.08) * s,
		c + Vector2(0.35, 0.17) * s,
		c + Vector2(0.34, 0.28) * s,
		c + Vector2(0.22, 0.35) * s,
		c + Vector2(-0.14, 0.34) * s,
		c + Vector2(-0.26, 0.22) * s,
		c + Vector2(-0.24, 0.05) * s,
	])
	_poly_outlined(ci, pts, primary, out_col, ow)
	# Cozy ribbed cuff + stripes + toe cap.
	var cuff: Rect2 = Rect2(c + Vector2(-0.26, -0.36) * s, Vector2(0.32, 0.12) * s)
	UiDraw.draw_rounded_rect(ci, cuff, s * 0.05, secondary)
	_draw_rounded_outline(ci, cuff, s * 0.05, out_col, ow * 0.85)
	_round_line(ci, c + Vector2(-0.20, -0.13) * s, c + Vector2(0.0, -0.13) * s, secondary, maxf(1.8, s * 0.06))
	_round_line(ci, c + Vector2(-0.20, -0.02) * s, c + Vector2(0.0, -0.02) * s, secondary, maxf(1.8, s * 0.06))
	ci.draw_circle(c + Vector2(0.25, 0.22) * s, s * 0.085, secondary)


## Stage 3: Sleep Mask.
static func _draw_pajama_3(ci: CanvasItem, c: Vector2, s: float, primary: Color, secondary: Color, ink: Color) -> void:
	var ow: float = maxf(1.2, s * 0.045)
	var out_col: Color = _soft_ink(ink, 0.72)
	# Side elastic straps.
	_round_line(ci, c + Vector2(-0.42, 0.0) * s, c + Vector2(0.42, 0.0) * s, _soft_ink(ink, 0.55), maxf(1.8, s * 0.06))
	# Peanut/butterfly pillow mask contour.
	var pts: PackedVector2Array = PackedVector2Array([
		c + Vector2(-0.36, -0.08) * s,
		c + Vector2(-0.24, -0.22) * s,
		c + Vector2(-0.08, -0.22) * s,
		c + Vector2(0.0, -0.16) * s,
		c + Vector2(0.08, -0.22) * s,
		c + Vector2(0.24, -0.22) * s,
		c + Vector2(0.36, -0.08) * s,
		c + Vector2(0.35, 0.10) * s,
		c + Vector2(0.22, 0.22) * s,
		c + Vector2(0.08, 0.20) * s,
		c + Vector2(0.0, 0.09) * s,
		c + Vector2(-0.08, 0.20) * s,
		c + Vector2(-0.22, 0.22) * s,
		c + Vector2(-0.35, 0.10) * s,
	])
	_poly_outlined(ci, pts, primary, out_col, ow)
	# Soft sleepy closed eyes on the mask.
	var ew: float = maxf(1.4, s * 0.048)
	ci.draw_arc(c + Vector2(-0.16, -0.01) * s, s * 0.08, 0.2, PI - 0.2, 10, ink, ew, true)
	ci.draw_arc(c + Vector2(0.16, -0.01) * s, s * 0.08, 0.2, PI - 0.2, 10, ink, ew, true)
	ci.draw_circle(c + Vector2(0.0, -0.06) * s, s * 0.032, secondary)


## Stage 4: Fluffy Pillow.
static func _draw_pajama_4(ci: CanvasItem, c: Vector2, s: float, primary: Color, secondary: Color, ink: Color) -> void:
	var ow: float = maxf(1.2, s * 0.045)
	var out_col: Color = _soft_ink(ink, 0.72)
	# Pinched cushion silhouette with 4 puffed corners.
	var pts: PackedVector2Array = PackedVector2Array([
		c + Vector2(-0.35, -0.27) * s,
		c + Vector2(0.0, -0.21) * s,
		c + Vector2(0.35, -0.27) * s,
		c + Vector2(0.29, 0.0) * s,
		c + Vector2(0.35, 0.27) * s,
		c + Vector2(0.0, 0.21) * s,
		c + Vector2(-0.35, 0.27) * s,
		c + Vector2(-0.29, 0.0) * s,
	])
	_poly_outlined(ci, pts, primary, out_col, ow)
	# Inner quilt stitch square + plump highlight.
	var inner: Rect2 = Rect2(c + Vector2(-0.18, -0.13) * s, Vector2(0.36, 0.26) * s)
	UiDraw.draw_stitched_border(ci, inner, s * 0.05, Color(secondary.r, secondary.g, secondary.b, 0.85),
		0.0, maxf(3.0, s * 0.09), maxf(2.0, s * 0.06), maxf(1.2, s * 0.038))
	_draw_rot_ellipse(ci, c + Vector2(-0.12, -0.07) * s, Vector2(0.09, 0.035) * s, -0.25, primary.lightened(0.34), 10)


## Stage 5: Starry Slipper.
static func _draw_pajama_5(ci: CanvasItem, c: Vector2, s: float, primary: Color, secondary: Color, ink: Color) -> void:
	var ow: float = maxf(1.2, s * 0.045)
	var out_col: Color = _soft_ink(ink, 0.72)
	# Cozy house slipper upper body.
	var upper: PackedVector2Array = PackedVector2Array([
		c + Vector2(-0.35, 0.16) * s,
		c + Vector2(-0.34, -0.06) * s,
		c + Vector2(-0.14, -0.14) * s,
		c + Vector2(0.06, -0.18) * s,
		c + Vector2(0.26, -0.09) * s,
		c + Vector2(0.38, 0.06) * s,
		c + Vector2(0.36, 0.18) * s,
	])
	_poly_outlined(ci, upper, primary, out_col, ow)
	# Fluffy collar cuff around ankle opening.
	_draw_rot_ellipse(ci, c + Vector2(-0.21, -0.08) * s, Vector2(0.15, 0.075) * s, -0.25, secondary, 14)
	_draw_rot_ellipse_outline(ci, c + Vector2(-0.21, -0.08) * s, Vector2(0.15, 0.075) * s, -0.25, out_col, ow * 0.85, 14)
	# Soft thick sole base.
	var sole: Rect2 = Rect2(c + Vector2(-0.37, 0.15) * s, Vector2(0.75, 0.13) * s)
	UiDraw.draw_rounded_rect(ci, sole, s * 0.065, secondary)
	_draw_rounded_outline(ci, sole, s * 0.065, out_col, ow)
	# Tiny star on the toe.
	_draw_star_poly(ci, c + Vector2(0.13, 0.01) * s, s * 0.11, s * 0.055, 5, -PI * 0.5, primary.lightened(0.34), out_col, ow * 0.7)


## Stage 6: Moon Crown (Pajama Finale).
static func _draw_pajama_6(ci: CanvasItem, c: Vector2, s: float, primary: Color, secondary: Color, ink: Color) -> void:
	var ow: float = maxf(1.2, s * 0.045)
	var out_col: Color = _soft_ink(ink, 0.72)
	var crown: PackedVector2Array = PackedVector2Array([
		c + Vector2(-0.35, 0.24) * s,
		c + Vector2(-0.37, -0.14) * s,
		c + Vector2(-0.16, 0.02) * s,
		c + Vector2(0.0, -0.28) * s,
		c + Vector2(0.16, 0.02) * s,
		c + Vector2(0.37, -0.14) * s,
		c + Vector2(0.35, 0.24) * s,
	])
	_poly_outlined(ci, crown, primary, out_col, ow)
	# Base trim band.
	var band: Rect2 = Rect2(c + Vector2(-0.36, 0.17) * s, Vector2(0.72, 0.13) * s)
	UiDraw.draw_rounded_rect(ci, band, s * 0.06, secondary)
	_draw_rounded_outline(ci, band, s * 0.06, out_col, ow)
	# Pearls on the three peaks.
	for tip: Vector2 in [c + Vector2(-0.37, -0.17) * s, c + Vector2(0.0, -0.31) * s, c + Vector2(0.37, -0.17) * s]:
		ci.draw_circle(tip, s * 0.055, secondary)
		ci.draw_arc(tip, s * 0.055, 0.0, TAU, 12, out_col, ow * 0.85, true)
	# Center mini jewel / sparkle.
	_draw_sparkle_4(ci, c + Vector2(0.0, 0.03) * s, s * 0.11, secondary, out_col, ow * 0.75)


# ---------------------------------------------------------------------------
# Internal vector helpers
# ---------------------------------------------------------------------------

static func _soft_ink(ink: Color, alpha_scale: float) -> Color:
	return Color(ink.r, ink.g, ink.b, ink.a * alpha_scale)


static func _is_mask_dot(rows: PackedStringArray, x: int, y: int) -> bool:
	if y < 0 or y >= rows.size():
		return false
	var line: String = rows[y]
	if x < 0 or x >= line.length():
		return false
	return line.unicode_at(x) == 46


static func _round_line(ci: CanvasItem, a: Vector2, b: Vector2, color: Color, width: float) -> void:
	ci.draw_line(a, b, color, width, true)
	var cap_r: float = width * 0.5
	ci.draw_circle(a, cap_r, color)
	ci.draw_circle(b, cap_r, color)


static func _round_polyline(ci: CanvasItem, pts: PackedVector2Array, color: Color, width: float) -> void:
	if pts.size() < 2:
		return
	ci.draw_polyline(pts, color, width, true)
	var cap_r: float = width * 0.5
	for p: Vector2 in pts:
		ci.draw_circle(p, cap_r, color)


static func _poly_outlined(ci: CanvasItem, pts: PackedVector2Array, fill: Color, outline: Color, width: float) -> void:
	if pts.size() < 3:
		return
	ci.draw_colored_polygon(pts, fill)
	if outline.a > 0.0 and width > 0.0:
		var closed: PackedVector2Array = PackedVector2Array(pts)
		closed.append(pts[0])
		ci.draw_polyline(closed, outline, width, true)


static func _draw_rounded_outline(ci: CanvasItem, rect: Rect2, radius: float, color: Color, width: float) -> void:
	if color.a <= 0.0 or width <= 0.0:
		return
	var pts: PackedVector2Array = UiDraw.rounded_rect_points(rect, radius, 6)
	if pts.size() >= 2:
		ci.draw_polyline(pts, color, width, true)


static func _draw_ellipse(ci: CanvasItem, center: Vector2, radii: Vector2, color: Color, segments: int = 20) -> void:
	var pts: PackedVector2Array = PackedVector2Array()
	for i: int in segments:
		var a: float = TAU * float(i) / float(segments)
		pts.append(center + Vector2(cos(a) * radii.x, sin(a) * radii.y))
	ci.draw_colored_polygon(pts, color)


static func _draw_ellipse_outline(ci: CanvasItem, center: Vector2, radii: Vector2, color: Color, width: float,
		segments: int = 20) -> void:
	var pts: PackedVector2Array = PackedVector2Array()
	for i: int in range(segments + 1):
		var a: float = TAU * float(i) / float(segments)
		pts.append(center + Vector2(cos(a) * radii.x, sin(a) * radii.y))
	ci.draw_polyline(pts, color, width, true)


static func _draw_rot_ellipse(ci: CanvasItem, center: Vector2, radii: Vector2, angle: float, color: Color,
		segments: int = 16) -> void:
	var ca: float = cos(angle)
	var sa: float = sin(angle)
	var pts: PackedVector2Array = PackedVector2Array()
	for i: int in segments:
		var t: float = TAU * float(i) / float(segments)
		var lx: float = cos(t) * radii.x
		var ly: float = sin(t) * radii.y
		pts.append(center + Vector2(lx * ca - ly * sa, lx * sa + ly * ca))
	ci.draw_colored_polygon(pts, color)


static func _draw_rot_ellipse_outline(ci: CanvasItem, center: Vector2, radii: Vector2, angle: float, color: Color,
		width: float, segments: int = 16) -> void:
	var ca: float = cos(angle)
	var sa: float = sin(angle)
	var pts: PackedVector2Array = PackedVector2Array()
	for i: int in range(segments + 1):
		var t: float = TAU * float(i) / float(segments)
		var lx: float = cos(t) * radii.x
		var ly: float = sin(t) * radii.y
		pts.append(center + Vector2(lx * ca - ly * sa, lx * sa + ly * ca))
	ci.draw_polyline(pts, color, width, true)


static func _draw_star_poly(ci: CanvasItem, center: Vector2, outer_r: float, inner_r: float, points: int,
		rot_offset: float, fill: Color, outline: Color, width: float) -> void:
	var pts: PackedVector2Array = PackedVector2Array()
	var total: int = points * 2
	for i: int in total:
		var a: float = rot_offset + TAU * float(i) / float(total)
		var rad: float = outer_r if (i % 2) == 0 else inner_r
		pts.append(center + Vector2(cos(a) * rad, sin(a) * rad))
	_poly_outlined(ci, pts, fill, outline, width)


static func _draw_sparkle_4(ci: CanvasItem, center: Vector2, r: float, fill: Color, outline: Color, width: float) -> void:
	var inner: float = r * 0.30
	var pts: PackedVector2Array = PackedVector2Array([
		center + Vector2(0.0, -r),
		center + Vector2(inner, -inner),
		center + Vector2(r, 0.0),
		center + Vector2(inner, inner),
		center + Vector2(0.0, r),
		center + Vector2(-inner, inner),
		center + Vector2(-r, 0.0),
		center + Vector2(-inner, -inner),
	])
	_poly_outlined(ci, pts, fill, outline, width)
