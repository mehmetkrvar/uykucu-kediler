class_name BoardDecor
extends RefCounted

## Day 16: static drawing helpers for the room floors and obstacles of rooms 3-9 (EK A).
## Everything draws on the CanvasItem passed in (BoardView), with ci.draw_* calls, so the obstacle
## wiggle transform BoardView sets around an obstacle applies here too.
## Floors stay LOW CONTRAST: the texture lives inside the cells and never draws a straight line through
## the middle of a cell (Day 14 lesson: lines inside cells read as extra grid lines).
## Obstacles follow the plant / teapot / cup in BoardView: same size (s = shorter cell side, art between
## ~0.15 s and the ground shadow at 0.855 s), same outline weight, soft ground shadow, night tint toward
## the lamp colour. BoardView draws the recessed tile base before calling draw_obstacle.

const RoomThemeScript = preload("res://scripts/core/room_theme.gd")
const PaletteScript = preload("res://scripts/autoload/palette.gd")

## Optional `edges` bitmask for draw_floor_cell: which neighbours are void / outside the board.
const EDGE_TOP: int = 1
const EDGE_RIGHT: int = 2
const EDGE_BOTTOM: int = 4
const EDGE_LEFT: int = 8
const EDGE_TOP_RIGHT: int = 16
const EDGE_BOTTOM_RIGHT: int = 32
const EDGE_BOTTOM_LEFT: int = 64
const EDGE_TOP_LEFT: int = 128

const _FLOOR_STYLES: Array[StringName] = [
	RoomThemeScript.FLOOR_CARPET,
	RoomThemeScript.FLOOR_GRASS,
	RoomThemeScript.FLOOR_KNIT,
	RoomThemeScript.FLOOR_STRAW,
	RoomThemeScript.FLOOR_TILE,
	RoomThemeScript.FLOOR_TATAMI,
]

const _OBSTACLE_STYLES: Array[StringName] = [
	RoomThemeScript.OBSTACLE_BOOKS,
	RoomThemeScript.OBSTACLE_FLOWER_POT,
	RoomThemeScript.OBSTACLE_WATERING_CAN,
	RoomThemeScript.OBSTACLE_BOX,
	RoomThemeScript.OBSTACLE_CHEST,
	RoomThemeScript.OBSTACLE_WOODPILE,
	RoomThemeScript.OBSTACLE_SANDCASTLE,
	RoomThemeScript.OBSTACLE_SHELL,
	RoomThemeScript.OBSTACLE_GERANIUM,
	RoomThemeScript.OBSTACLE_SIMIT_TRAY,
	RoomThemeScript.OBSTACLE_BONSAI,
	RoomThemeScript.OBSTACLE_STONE_LANTERN,
]

const _BOOK_COLORS: Array[Color] = [
	Color("#E8907E"),
	Color("#8FC1A0"),
	Color("#8DB4DE"),
	Color("#F2C46F"),
	Color("#C7A0DA"),
]


# --- Public API ---------------------------------------------------------------------------------

## True for the Day 16 floors BoardDecor draws (carpet, grass, knit, straw, tile, tatami).
static func draws_floor(style: StringName) -> bool:
	return _FLOOR_STYLES.has(style)


## Draws the texture of one floor cell on top of its base colour (BoardView fills the base first).
## colors = [base, alternate] from RoomTheme.floor_colors; radii = rounded outer corners (tl, tr, br, bl);
## edges = optional EDGE_* mask of void / outside neighbours (carpet uses it for its woven border).
static func draw_floor_cell(ci: CanvasItem, style: StringName, r: Rect2, cell: Vector2i,
		colors: PackedColorArray, radii: Vector4, is_night: bool, edges: int = 0) -> void:
	if ci == null or r.size.x < 6.0 or r.size.y < 6.0:
		return
	var base: Color = colors[0] if colors.size() >= 1 else PaletteScript.DAY["grid"]
	var alt: Color = colors[1] if colors.size() >= 2 else base
	match style:
		RoomThemeScript.FLOOR_CARPET:
			_floor_carpet(ci, r, cell, base, alt, radii, is_night, edges)
		RoomThemeScript.FLOOR_GRASS:
			_floor_grass(ci, r, cell, base, alt, radii, is_night)
		RoomThemeScript.FLOOR_KNIT:
			_floor_knit(ci, r, base, alt, radii, is_night)
		RoomThemeScript.FLOOR_STRAW:
			_floor_straw(ci, r, cell, base, alt, radii, is_night)
		RoomThemeScript.FLOOR_TILE:
			_floor_tile(ci, r, base, alt, radii, is_night)
		RoomThemeScript.FLOOR_TATAMI:
			_floor_tatami(ci, r, cell, base, alt, radii, is_night)


## True for the 12 Day 16 obstacle styles.
static func draws_obstacle(style: StringName) -> bool:
	return _OBSTACLE_STYLES.has(style)


## Draws one obstacle inside cell rect r. variant (optional, e.g. a hash of the cell) picks small
## colour variations so neighbouring obstacles of the same style are not identical.
static func draw_obstacle(ci: CanvasItem, style: StringName, r: Rect2, outline: Color, is_night: bool,
		variant: int = 0) -> void:
	if ci == null:
		return
	var s: float = minf(r.size.x, r.size.y)
	if s <= 4.0:
		return
	var o: Vector2 = Vector2(r.get_center().x, r.position.y + (r.size.y - s) * 0.5)
	var lw: float = clampf(s * 0.026, 1.4, 2.8)
	var v: int = absi(variant)
	match style:
		RoomThemeScript.OBSTACLE_BOOKS:
			_obs_books(ci, o, s, lw, outline, is_night, v)
		RoomThemeScript.OBSTACLE_FLOWER_POT:
			_obs_flower_pot(ci, o, s, lw, outline, is_night, v)
		RoomThemeScript.OBSTACLE_WATERING_CAN:
			_obs_watering_can(ci, o, s, lw, outline, is_night, v)
		RoomThemeScript.OBSTACLE_BOX:
			_obs_box(ci, o, s, lw, outline, is_night)
		RoomThemeScript.OBSTACLE_CHEST:
			_obs_chest(ci, o, s, lw, outline, is_night)
		RoomThemeScript.OBSTACLE_WOODPILE:
			_obs_woodpile(ci, o, s, lw, outline, is_night)
		RoomThemeScript.OBSTACLE_SANDCASTLE:
			_obs_sandcastle(ci, o, s, lw, outline, is_night)
		RoomThemeScript.OBSTACLE_SHELL:
			_obs_shell(ci, o, s, lw, outline, is_night, v)
		RoomThemeScript.OBSTACLE_GERANIUM:
			_obs_geranium(ci, o, s, lw, outline, is_night, v)
		RoomThemeScript.OBSTACLE_SIMIT_TRAY:
			_obs_simit_tray(ci, o, s, lw, outline, is_night)
		RoomThemeScript.OBSTACLE_BONSAI:
			_obs_bonsai(ci, o, s, lw, outline, is_night, v)
		RoomThemeScript.OBSTACLE_STONE_LANTERN:
			_obs_stone_lantern(ci, o, s, lw, outline, is_night)


# --- Painted art pack (pictures through ArtAssets; callers fall back to the code drawing on false) ----

## How board cells map onto each floor picture (floor_01..09, one per room): Vector3(origin, pitch, count)
## in picture px. Cell (x, y) shows the square at origin + (x mod count, y mod count) * pitch. Floors with
## a painted tile grid (living room squares, kitchen checks, attic planks, straw weave, cini tiles) use the
## measured grid so every cell is one painted tile with the grout on the cell edges; the others (carpet,
## grass, knit, tatami) repeat the whole seamless picture every 2 cells.
const _FLOOR_TILES: Array[Vector3] = [
	Vector3(44.0, 55.0, 3.0),
	Vector3(36.0, 46.0, 4.0),
	Vector3(0.0, 128.0, 2.0),
	Vector3(0.0, 128.0, 2.0),
	Vector3(31.0, 62.33, 3.0),
	Vector3(0.0, 128.0, 2.0),
	Vector3(24.0, 69.67, 3.0),
	Vector3(59.5, 68.5, 2.0),
	Vector3(0.0, 128.0, 2.0),
]

## Quilt scale: picture pixels per board cell. k = cell_size / QUILT_REF_CELL.
const QUILT_REF_CELL: float = 150.0

## Region of blanket_mystery.png holding the round "?" medallion (drawn on its own, never stretched).
const MYSTERY_MARK_REGION: Rect2 = Rect2(86.0, 50.0, 76.0, 76.0)

## 9-slice specs for the blanket pictures, measured on the pictures (scripts in the art notes):
## content = the outer edge of the brown outline (the part that lines up with the blanket rect),
## margins = corner / border band (l, t, r, b) kept at uniform scale, loops = Vector3i(start, length, seam
## error x10): columns / rows `start` and `start + length` look alike, so the middle can repeat or skip
## that span without a visible seam. cut_x = source columns removed before slicing (the "?" medallion).
const _QUILT_SPECS: Dictionary = {
	"0": {
		"content": Rect2(9, 7, 302, 183), "margins": Vector4(40, 38, 40, 50),
		"loops_x": [Vector3i(215, 12, 21), Vector3i(180, 47, 27), Vector3i(161, 55, 36), Vector3i(145, 84, 61),
			Vector3i(143, 101, 64), Vector3i(92, 137, 76), Vector3i(76, 168, 58), Vector3i(57, 207, 69),
			Vector3i(46, 227, 72)],
		"loops_y": [Vector3i(88, 16, 19), Vector3i(85, 20, 27), Vector3i(80, 31, 28), Vector3i(71, 47, 35),
			Vector3i(68, 52, 42), Vector3i(63, 64, 41), Vector3i(54, 79, 47), Vector3i(50, 86, 50),
			Vector3i(42, 97, 47), Vector3i(38, 106, 61)],
	},
	"1": {
		"content": Rect2(9, 7, 302, 184), "margins": Vector4(40, 38, 40, 50),
		"loops_x": [Vector3i(215, 12, 19), Vector3i(171, 47, 34), Vector3i(160, 55, 34), Vector3i(144, 84, 74),
			Vector3i(142, 103, 69), Vector3i(112, 135, 72), Vector3i(78, 167, 51), Vector3i(72, 201, 79),
			Vector3i(46, 227, 73)],
		"loops_y": [Vector3i(94, 10, 29), Vector3i(78, 20, 43), Vector3i(78, 41, 50), Vector3i(69, 52, 38),
			Vector3i(65, 64, 50), Vector3i(49, 80, 58), Vector3i(46, 85, 62), Vector3i(39, 106, 55)],
	},
	"2": {
		"content": Rect2(9, 7, 302, 184), "margins": Vector4(40, 38, 40, 50),
		"loops_x": [Vector3i(190, 11, 26), Vector3i(180, 33, 28), Vector3i(162, 67, 42), Vector3i(148, 80, 71),
			Vector3i(127, 120, 83), Vector3i(109, 137, 84), Vector3i(75, 169, 66), Vector3i(60, 202, 65),
			Vector3i(42, 233, 69)],
		"loops_y": [Vector3i(91, 11, 29), Vector3i(81, 32, 37), Vector3i(72, 47, 37), Vector3i(69, 53, 48),
			Vector3i(61, 69, 44), Vector3i(51, 83, 50), Vector3i(47, 96, 57), Vector3i(38, 112, 71)],
	},
	"3": {
		"content": Rect2(8, 6, 303, 184), "margins": Vector4(40, 38, 40, 50),
		"loops_x": [Vector3i(217, 10, 54), Vector3i(164, 50, 41), Vector3i(161, 55, 50), Vector3i(143, 102, 78),
			Vector3i(93, 157, 73), Vector3i(60, 204, 71)],
		"loops_y": [Vector3i(90, 10, 62), Vector3i(68, 51, 50), Vector3i(67, 53, 48), Vector3i(41, 94, 76),
			Vector3i(38, 100, 61), Vector3i(38, 106, 74)],
	},
	"4": {
		"content": Rect2(9, 7, 302, 183), "margins": Vector4(40, 38, 40, 50),
		"loops_x": [Vector3i(211, 17, 28), Vector3i(175, 35, 31), Vector3i(177, 55, 42), Vector3i(145, 87, 72),
			Vector3i(93, 122, 83), Vector3i(78, 153, 78), Vector3i(77, 186, 68), Vector3i(59, 204, 69),
			Vector3i(48, 221, 71)],
		"loops_y": [Vector3i(86, 18, 25), Vector3i(85, 20, 28), Vector3i(80, 31, 33), Vector3i(73, 42, 53),
			Vector3i(66, 59, 55), Vector3i(53, 80, 58), Vector3i(50, 84, 62), Vector3i(43, 95, 71)],
	},
	"5": {
		"content": Rect2(8, 6, 303, 183), "margins": Vector4(40, 38, 40, 50),
		"loops_x": [Vector3i(183, 12, 27), Vector3i(168, 34, 40), Vector3i(157, 55, 57), Vector3i(143, 84, 81),
			Vector3i(77, 155, 81), Vector3i(76, 187, 71), Vector3i(73, 192, 76), Vector3i(60, 218, 90)],
		"loops_y": [Vector3i(93, 13, 58), Vector3i(80, 30, 33), Vector3i(80, 33, 30), Vector3i(62, 63, 49),
			Vector3i(43, 92, 55), Vector3i(41, 94, 62), Vector3i(38, 105, 82)],
	},
	"mystery": {
		"content": Rect2(8, 4, 102, 168), "margins": Vector4(36, 36, 36, 46), "cut_x": Vector2i(67, 199),
		# Soft pillow shading, no pattern: the middle stretches (repeats showed as vertical bands).
		"loops_x": [],
		"loops_y": [Vector3i(83, 10, 24), Vector3i(77, 19, 40), Vector3i(69, 36, 51), Vector3i(66, 42, 55),
			Vector3i(63, 46, 61), Vector3i(52, 66, 75), Vector3i(36, 91, 82)],
	},
	"error": {
		"content": Rect2(9, 6, 233, 163), "margins": Vector4(38, 36, 38, 46),
		"loops_x": [Vector3i(141, 10, 24), Vector3i(134, 26, 44), Vector3i(134, 42, 66), Vector3i(122, 59, 84),
			Vector3i(67, 96, 95), Vector3i(81, 116, 95), Vector3i(61, 138, 89), Vector3i(44, 159, 94)],
		"loops_y": [Vector3i(84, 14, 34), Vector3i(82, 19, 48), Vector3i(74, 29, 52), Vector3i(69, 37, 68),
			Vector3i(60, 53, 69), Vector3i(48, 73, 73), Vector3i(40, 87, 75), Vector3i(36, 92, 85)],
	},
	"hint": {
		"content": Rect2(4, 2, 224, 169), "margins": Vector4(26, 26, 26, 26),
		"loops_x": [Vector3i(26, 20, 0), Vector3i(26, 39, 0), Vector3i(26, 58, 0), Vector3i(26, 78, 0),
			Vector3i(26, 97, 0), Vector3i(26, 116, 0), Vector3i(26, 136, 0), Vector3i(26, 155, 0)],
		"loops_y": [Vector3i(27, 19, 0), Vector3i(27, 38, 0), Vector3i(27, 57, 0), Vector3i(27, 76, 0),
			Vector3i(27, 96, 0), Vector3i(27, 115, 0)],
	},
}


## Static bounded cache of single-surface ArrayMeshes for quilts (keyed by quilt key, size, and scale k).
static var _quilt_mesh_cache: Dictionary = {}
const _QUILT_CACHE_MAX: int = 160


static func clear_quilt_cache() -> void:
	_quilt_mesh_cache.clear()


## Builds a single ArrayMesh combining every non-void cell of a painted floor so the whole floor draws
## in ONE draw call instead of W*H separate draw_polygon calls.
static func build_floor_picture_mesh(
	level: LevelData,
	layout: BoardLayout,
	room_index: int,
	radius: float
) -> ArrayMesh:
	var tex: Texture2D = floor_picture(room_index)
	if level == null or layout == null or tex == null:
		return null
	var tsz: Vector2 = tex.get_size()
	if tsz.x <= 0.0 or tsz.y <= 0.0:
		return null
	var spec: Vector3 = floor_tile_spec(room_index)
	var n: int = maxi(int(spec.z), 1)
	var pitch: float = maxf(spec.y, 1.0)
	var tile: Vector2 = Vector2(pitch, pitch)
	var inv_tsz: Vector2 = Vector2(1.0 / tsz.x, 1.0 / tsz.y)

	var verts: PackedVector2Array = PackedVector2Array()
	var uvs: PackedVector2Array = PackedVector2Array()
	for y: int in range(level.height):
		for x: int in range(level.width):
			var p: Vector2i = Vector2i(x, y)
			if level.cell(p) == LevelData.CELL_VOID:
				continue
			var r: Rect2 = layout.cell_rect(p)
			if r.size.x < 2.0 or r.size.y < 2.0:
				continue
			var up_void: bool = level.cell(Vector2i(x, y - 1)) == LevelData.CELL_VOID
			var dn_void: bool = level.cell(Vector2i(x, y + 1)) == LevelData.CELL_VOID
			var lf_void: bool = level.cell(Vector2i(x - 1, y)) == LevelData.CELL_VOID
			var rt_void: bool = level.cell(Vector2i(x + 1, y)) == LevelData.CELL_VOID
			var radii: Vector4 = Vector4(
				radius if (up_void and lf_void) else 0.0,
				radius if (up_void and rt_void) else 0.0,
				radius if (dn_void and rt_void) else 0.0,
				radius if (dn_void and lf_void) else 0.0
			)
			var src_pos: Vector2 = Vector2(spec.x, spec.x) + Vector2(float(posmod(x, n)), float(posmod(y, n))) * pitch
			var pts: PackedVector2Array = _rr(r, radii)
			var pc: int = pts.size()
			if pc < 3:
				continue
			var inv_rsize: Vector2 = Vector2(1.0 / r.size.x, 1.0 / r.size.y)
			var p0: Vector2 = pts[0]
			var uv0: Vector2 = (src_pos + (p0 - r.position) * inv_rsize * tile) * inv_tsz
			for i: int in range(1, pc - 1):
				var p1: Vector2 = pts[i]
				var p2: Vector2 = pts[i + 1]
				var uv1: Vector2 = (src_pos + (p1 - r.position) * inv_rsize * tile) * inv_tsz
				var uv2: Vector2 = (src_pos + (p2 - r.position) * inv_rsize * tile) * inv_tsz
				verts.append(p0)
				verts.append(p1)
				verts.append(p2)
				uvs.append(uv0)
				uvs.append(uv1)
				uvs.append(uv2)
	if verts.is_empty():
		return null
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	var mesh: ArrayMesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## Painted floor picture for a room (floor_01..09; rooms without their own theme use the Living Room's).
static func floor_picture(room_index: int) -> Texture2D:
	return ArtAssets.floor_tex(_floor_art_index(room_index))


static func floor_tile_spec(room_index: int) -> Vector3:
	return _FLOOR_TILES[_floor_art_index(room_index)]


static func _floor_art_index(room_index: int) -> int:
	var i: int = posmod(room_index, Rooms.ROOM_COUNT)
	return i if i < _FLOOR_TILES.size() else 0


## One floor cell cut from the floor picture (see _FLOOR_TILES: spec = Vector3(origin, pitch, count)),
## clipped to the cell's rounded outer corners. modulate = night tint.
static func draw_floor_picture_cell(ci: CanvasItem, tex: Texture2D, r: Rect2, cell: Vector2i,
		spec: Vector3, radii: Vector4, modulate: Color = Color.WHITE) -> void:
	if ci == null or tex == null or r.size.x < 2.0 or r.size.y < 2.0:
		return
	var tsz: Vector2 = tex.get_size()
	if tsz.x <= 0.0 or tsz.y <= 0.0:
		return
	var n: int = maxi(int(spec.z), 1)
	var pitch: float = maxf(spec.y, 1.0)
	var tile: Vector2 = Vector2(pitch, pitch)
	var src_pos: Vector2 = Vector2(spec.x, spec.x) + Vector2(float(posmod(cell.x, n)), float(posmod(cell.y, n))) * pitch
	var pts: PackedVector2Array = _rr(r, radii)
	if pts.size() < 3:
		return
	var uvs: PackedVector2Array = PackedVector2Array()
	uvs.resize(pts.size())
	for i: int in range(pts.size()):
		var local: Vector2 = (pts[i] - r.position) / r.size
		uvs[i] = (src_pos + local * tile) / tsz
	ci.draw_polygon(pts, PackedColorArray([modulate]), uvs, tex)


## Painted obstacle picture (props/obs_*) standing on the bottom of cell r. Returns false when the
## picture is missing (the caller draws the code obstacle instead). flip mirrors it left-right.
static func draw_obstacle_picture(ci: CanvasItem, style: StringName, r: Rect2, is_night: bool,
		variant: int = 0, flip: bool = false) -> bool:
	if ci == null:
		return false
	var tex: Texture2D = ArtAssets.obstacle(style, variant)
	if tex == null:
		return false
	var s: float = minf(r.size.x, r.size.y)
	if s <= 4.0:
		return true
	var tsz: Vector2 = tex.get_size()
	if tsz.x <= 0.0 or tsz.y <= 0.0:
		return false
	var top: float = r.position.y + (r.size.y - s) * 0.5
	var box: Rect2 = Rect2(Vector2(r.get_center().x - s * 0.43, top + s * 0.08), Vector2(s * 0.86, s * 0.84))
	var sc: float = minf(box.size.x / tsz.x, box.size.y / tsz.y)
	var dst_size: Vector2 = tsz * sc
	var dst_pos: Vector2 = Vector2(box.get_center().x - dst_size.x * 0.5, box.end.y - dst_size.y)
	var mod: Color = obstacle_night_tint() if is_night else Color.WHITE
	if flip:
		ci.draw_texture_rect(tex, Rect2(dst_pos, Vector2(-dst_size.x, dst_size.y)), false, mod)
	else:
		ci.draw_texture_rect(tex, Rect2(dst_pos, dst_size), false, mod)
	return true


## Multiplied over painted props at night: cooler and dimmer, a touch of lamp warmth.
static func obstacle_night_tint() -> Color:
	return Color(0.70, 0.66, 0.84)


## Deterministic colour / picture variant for the obstacle on cell p (same board -> same look everywhere).
static func obstacle_variant(p: Vector2i) -> int:
	return posmod(p.x * 7 + p.y * 13 + (p.x >> 1) * 3, 1024)


## Whether the painted prop on a cell is mirrored for variety (never the teapot or cup: their steam
## rises from a fixed spout / rim).
static func obstacle_flip(style: StringName, variant: int) -> bool:
	return (
		(variant >> 2) % 2 == 1
		and style != RoomThemeScript.OBSTACLE_TEAPOT
		and style != RoomThemeScript.OBSTACLE_CUP
	)


## Night multiply colour for a room's painted floor: the room's night / day floor colour ratio, lifted a
## little so the painted texture still reads in the dark.
static func floor_night_tint(room_index: int) -> Color:
	var day: PackedColorArray = RoomThemeScript.floor_colors(room_index, false)
	var night: PackedColorArray = RoomThemeScript.floor_colors(room_index, true)
	if day.is_empty() or night.is_empty():
		return Color(0.42, 0.38, 0.62)
	var d: Color = day[0]
	var n: Color = night[0]
	var ratio: Color = Color(
		clampf(n.r / maxf(d.r, 0.05), 0.0, 1.0),
		clampf(n.g / maxf(d.g, 0.05), 0.0, 1.0),
		clampf(n.b / maxf(d.b, 0.05), 0.0, 1.0)
	)
	return ratio.lerp(Color.WHITE, 0.26)


static func quilt_texture(key: String) -> Texture2D:
	match key:
		"mystery", "error", "hint":
			return ArtAssets.blanket_state(key)
	return ArtAssets.blanket(int(key))


## Quilt key for a blanket colour index (blanket_0..5 match Palette.BLANKETS order and pattern).
static func blanket_key(color_index: int) -> String:
	return str(posmod(color_index, 6))


## Mutable reference-counted geometry buffer for batching quilts into a single ArrayMesh without
## GDScript PackedArray copy-on-write detachment.
class QuiltBuffer extends RefCounted:
	var verts: PackedVector2Array = PackedVector2Array()
	var uvs: PackedVector2Array = PackedVector2Array()
	var cols: PackedColorArray = PackedColorArray()


## Draws a blanket picture as a 9-slice quilt whose brown outline lands on br, using a single cached
## ArrayMesh (tiles + blended seams in ONE draw call instead of 15-48 draw calls). Returns false when
## the picture is missing.
static func draw_quilt(ci: CanvasItem, key: String, br: Rect2, k: float, modulate: Color = Color.WHITE) -> bool:
	if ci == null or not _QUILT_SPECS.has(key):
		return false
	var tex: Texture2D = quilt_texture(key)
	if tex == null:
		return false
	if br.size.x < 4.0 or br.size.y < 4.0 or k <= 0.0:
		return true
	var mesh: ArrayMesh = _get_quilt_mesh(key, tex, br.size, k)
	if mesh == null:
		return false
	ci.draw_mesh(mesh, tex, Transform2D(0.0, br.position), modulate)
	return true


## Appends all tile and seam-blend triangles for one quilt at rect `br` into a QuiltBuffer so
## BoardView can batch every static blanket sharing the same texture into ONE single draw call.
static func append_quilt_geometry(
	buf: QuiltBuffer,
	key: String,
	br: Rect2,
	k: float,
	modulate: Color = Color.WHITE
) -> bool:
	if buf == null or not _QUILT_SPECS.has(key):
		return false
	var tex: Texture2D = quilt_texture(key)
	if tex == null:
		return false
	if br.size.x < 4.0 or br.size.y < 4.0 or k <= 0.0:
		return true
	_emit_quilt_arrays(buf, key, tex, br, k, modulate)
	return true


static func _get_quilt_mesh(key: String, tex: Texture2D, sz: Vector2, k: float) -> ArrayMesh:
	var cache_key: String = "%s|%d|%d|%d" % [key, roundi(sz.x * 2.0), roundi(sz.y * 2.0), roundi(k * 200.0)]
	if _quilt_mesh_cache.has(cache_key):
		return _quilt_mesh_cache[cache_key] as ArrayMesh
	var buf: QuiltBuffer = QuiltBuffer.new()
	_emit_quilt_arrays(buf, key, tex, Rect2(Vector2.ZERO, sz), k, Color.WHITE)
	if buf.verts.is_empty():
		return null
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = buf.verts
	arrays[Mesh.ARRAY_TEX_UV] = buf.uvs
	arrays[Mesh.ARRAY_COLOR] = buf.cols
	var mesh: ArrayMesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	if _quilt_mesh_cache.size() >= _QUILT_CACHE_MAX:
		_quilt_mesh_cache.clear()
	_quilt_mesh_cache[cache_key] = mesh
	return mesh


static func _emit_quilt_arrays(
	buf: QuiltBuffer,
	key: String,
	tex: Texture2D,
	br: Rect2,
	k: float,
	modulate: Color
) -> void:
	var spec: Dictionary = _QUILT_SPECS[key]
	var cut: Vector2i = spec.get("cut_x", Vector2i(-1, -1)) as Vector2i
	var tsz: Vector2 = tex.get_size()
	if tsz.x <= 0.0 or tsz.y <= 0.0:
		return
	var inv_tsz: Vector2 = Vector2(1.0 / tsz.x, 1.0 / tsz.y)
	var vsz: Vector2 = tsz
	if cut.x >= 0:
		vsz.x -= float(cut.y - cut.x)
	var content: Rect2 = spec["content"] as Rect2
	var m: Vector4 = spec["margins"] as Vector4
	var kk: float = k
	var band_x: float = m.x + m.z - content.position.x - (vsz.x - content.end.x)
	var band_y: float = m.y + m.w - content.position.y - (vsz.y - content.end.y)
	if band_x > 0.0:
		kk = minf(kk, br.size.x * 0.7 / band_x)
	if band_y > 0.0:
		kk = minf(kk, br.size.y * 0.7 / band_y)
	var d0: Vector2 = br.position - content.position * kk
	var d1: Vector2 = br.end + (vsz - content.end) * kk
	var xs: Array[Vector4] = _quilt_axis(vsz.x, m.x, m.z, spec["loops_x"] as Array, d0.x, d1.x, kk)
	var ys: Array[Vector4] = _quilt_axis(vsz.y, m.y, m.w, spec["loops_y"] as Array, d0.y, d1.y, kk)
	if cut.x >= 0:
		xs = _quilt_split_cut(xs, cut)
	for ys_seg: Vector4 in ys:
		if ys_seg.w <= 0.01:
			continue
		var y0: float = ys_seg.z
		var y1: float = y0 + ys_seg.w
		var v0: float = ys_seg.x * inv_tsz.y
		var v1: float = (ys_seg.x + ys_seg.y) * inv_tsz.y
		for xs_seg: Vector4 in xs:
			if xs_seg.w <= 0.01:
				continue
			var x0: float = xs_seg.z
			var x1: float = x0 + xs_seg.w
			var u0: float = xs_seg.x * inv_tsz.x
			var u1: float = (xs_seg.x + xs_seg.y) * inv_tsz.x
			_push_quad(buf,
				Vector2(x0, y0), Vector2(x1, y0), Vector2(x1, y1), Vector2(x0, y1),
				Vector2(u0, v0), Vector2(u1, v0), Vector2(u1, v1), Vector2(u0, v1),
				modulate, modulate, modulate, modulate)
	_append_seam_blends(buf, inv_tsz, xs, ys, true, tsz.x - m.z, cut, modulate)
	_append_seam_blends(buf, inv_tsz, ys, xs, false, tsz.y - m.w, Vector2i(-1, -1), modulate)


static func _push_quad(
	buf: QuiltBuffer,
	p0: Vector2, p1: Vector2, p2: Vector2, p3: Vector2,
	uv0: Vector2, uv1: Vector2, uv2: Vector2, uv3: Vector2,
	c0: Color, c1: Color, c2: Color, c3: Color
) -> void:
	buf.verts.append(p0)
	buf.verts.append(p1)
	buf.verts.append(p2)
	buf.verts.append(p0)
	buf.verts.append(p2)
	buf.verts.append(p3)
	buf.uvs.append(uv0)
	buf.uvs.append(uv1)
	buf.uvs.append(uv2)
	buf.uvs.append(uv0)
	buf.uvs.append(uv2)
	buf.uvs.append(uv3)
	buf.cols.append(c0)
	buf.cols.append(c1)
	buf.cols.append(c2)
	buf.cols.append(c0)
	buf.cols.append(c2)
	buf.cols.append(c3)


## Hides the tone step where a repeated or skipped span meets its neighbour by emitting faded quads
## straight into the same ArrayMesh surface (0 extra draw calls).
static func _append_seam_blends(
	buf: QuiltBuffer,
	inv_tsz: Vector2,
	along: Array[Vector4],
	across: Array[Vector4],
	horizontal: bool,
	src_hi: float,
	cut: Vector2i,
	modulate: Color
) -> void:
	var clear: Color = Color(modulate.r, modulate.g, modulate.b, 0.0)
	for i: int in range(along.size() - 1):
		var a: Vector4 = along[i]
		var b: Vector4 = along[i + 1]
		var a_end: float = a.x + a.y
		if absf(b.x - a_end) < 0.5 or a.y <= 0.01 or a.w <= 0.01 or b.w <= 0.01:
			continue
		var sc: float = a.w / a.y
		var w_dst: float = minf(18.0, minf(a.w, b.w) * 0.5)
		var lim: float = src_hi
		if cut.x >= 0 and a_end <= float(cut.x) + 0.5:
			lim = minf(lim, float(cut.x) + 16.0)
		var w_src: float = minf(w_dst / sc, lim - a_end)
		if w_src <= 0.5:
			continue
		w_dst = w_src * sc
		var d: float = a.z + a.w
		for c: Vector4 in across:
			if c.w <= 0.01 or c.y <= 0.01:
				continue
			if horizontal:
				_push_quad(buf,
					Vector2(d, c.z), Vector2(d + w_dst, c.z),
					Vector2(d + w_dst, c.z + c.w), Vector2(d, c.z + c.w),
					Vector2(a_end, c.x) * inv_tsz, Vector2(a_end + w_src, c.x) * inv_tsz,
					Vector2(a_end + w_src, c.x + c.y) * inv_tsz, Vector2(a_end, c.x + c.y) * inv_tsz,
					modulate, clear, clear, modulate)
			else:
				_push_quad(buf,
					Vector2(c.z, d), Vector2(c.z + c.w, d),
					Vector2(c.z + c.w, d + w_dst), Vector2(c.z, d + w_dst),
					Vector2(c.x, a_end) * inv_tsz, Vector2(c.x + c.y, a_end) * inv_tsz,
					Vector2(c.x + c.y, a_end + w_src) * inv_tsz, Vector2(c.x, a_end + w_src) * inv_tsz,
					modulate, modulate, clear, clear)


## The "?" medallion of blanket_mystery, centred on center, size px across.
static func draw_mystery_mark(ci: CanvasItem, center: Vector2, size: float, modulate: Color = Color.WHITE) -> bool:
	var tex: Texture2D = ArtAssets.blanket_state("mystery")
	if ci == null or tex == null:
		return false
	var half: Vector2 = Vector2(size, size) * 0.5
	ci.draw_texture_rect_region(tex, Rect2(center - half, half * 2.0), MYSTERY_MARK_REGION, modulate)
	return true


## One axis of the quilt: Vector4(src_start, src_len, dst_start, dst_len) pieces, margins first / last.
static func _quilt_axis(t_len: float, m0: float, m1: float, loops: Array, d_start: float, d_end: float,
		k: float) -> Array[Vector4]:
	var out: Array[Vector4] = []
	var dm0: float = m0 * k
	var dm1: float = m1 * k
	var ld: float = maxf((d_end - d_start) - dm0 - dm1, 0.0)
	out.append(Vector4(0.0, m0, d_start, dm0))
	var mids: Array[Vector2] = _quilt_plan(m0, t_len - m1, loops, ld / maxf(k, 0.0001))
	var total: float = 0.0
	for p: Vector2 in mids:
		total += p.y
	var f: float = ld / maxf(total, 0.0001)
	var x: float = d_start + dm0
	for p: Vector2 in mids:
		out.append(Vector4(p.x, p.y, x, p.y * f))
		x += p.y * f
	out.append(Vector4(t_len - m1, m1, d_end - dm1, dm1))
	return out


## Middle source spans (start, length) whose total length is closest to s: the plain middle, the middle
## with one look-alike span skipped, or with a long look-alike span repeated n times.
static func _quilt_plan(lo: float, hi: float, loops: Array, s: float) -> Array[Vector2]:
	var c: float = hi - lo
	var plan: Array[Vector2] = [Vector2(lo, c)]
	if c <= 1.0 or s <= 0.5:
		return plan
	var best: float = absf(log(s / c))
	for lp_v: Variant in loops:
		var lp: Vector3i = lp_v as Vector3i
		var a: float = float(lp.x)
		var l: float = float(lp.y)
		var pen: float = 0.002 * float(lp.z)
		if a < lo or a + l > hi:
			continue
		if l < c - 4.0:
			var cost_skip: float = absf(log(s / (c - l))) + pen
			if cost_skip < best:
				best = cost_skip
				plan = [Vector2(lo, a - lo), Vector2(a + l, hi - a - l)]
		if l >= c * 0.4 and s > c:
			var n_mid: int = maxi(roundi((s - c) / l), 1)
			for n: int in [n_mid - 1, n_mid, n_mid + 1]:
				if n < 1:
					continue
				var cost_rep: float = absf(log(s / (c + float(n) * l))) + pen * float(n)
				if cost_rep < best:
					best = cost_rep
					plan = [Vector2(lo, a + l - lo)]
					for _i: int in range(n - 1):
						plan.append(Vector2(a, l))
					plan.append(Vector2(a, hi - a))
	var cleaned: Array[Vector2] = []
	for p: Vector2 in plan:
		if p.y > 0.01:
			cleaned.append(p)
	return cleaned


## Maps pieces from the virtual (cut) picture back to real picture columns, splitting any piece that
## crosses the removed span.
static func _quilt_split_cut(xs: Array[Vector4], cut: Vector2i) -> Array[Vector4]:
	var out: Array[Vector4] = []
	var c0: float = float(cut.x)
	var shift: float = float(cut.y - cut.x)
	for seg: Vector4 in xs:
		var v0: float = seg.x
		var v1: float = seg.x + seg.y
		if v1 <= c0:
			out.append(seg)
		elif v0 >= c0:
			out.append(Vector4(v0 + shift, seg.y, seg.z, seg.w))
		else:
			var f: float = (c0 - v0) / maxf(seg.y, 0.0001)
			out.append(Vector4(v0, c0 - v0, seg.z, seg.w * f))
			out.append(Vector4(c0 + shift, v1 - c0, seg.z + seg.w * f, seg.w * (1.0 - f)))
	return out


## Multiplied over the blanket pictures at night: a little dimmer and cooler, like Palette's night blankets.
static func quilt_night_tint() -> Color:
	return Color(0.80, 0.78, 0.90)


## One frame of the removal poof (poof_1 big burst, poof_2 medium, poof_3 small wisp), centred on center,
## size px across (the picture keeps its aspect). Returns false when the picture is missing.
static func draw_poof(ci: CanvasItem, frame_idx: int, center: Vector2, size: float, modulate: Color = Color.WHITE) -> bool:
	var tex: Texture2D = ArtAssets.poof(frame_idx)
	if ci == null or tex == null:
		return false
	if size <= 1.0 or modulate.a <= 0.003:
		return true
	ArtAssets.draw_contain(ci, tex, Rect2(center - Vector2(size, size) * 0.5, Vector2(size, size)), modulate)
	return true


# --- Number badges (board/badge_*.png, board/special_*.png) -----------------------------------------

## Badge picture ids: cream (normal), green (satisfied), orange (kind rule not met yet), mystery ("?").
const BADGE_CREAM: String = "cream"
const BADGE_GREEN: String = "green"
const BADGE_ORANGE: String = "orange"
const BADGE_MYSTERY: String = "mystery"
## badge_*.png: the disc spans x 1..136, y 2..138 (a soft drop band below it), the face inside the ring
## has radius ~54 around (68.5, 70).
const _BADGE_DISC: Rect2 = Rect2(1.0, 2.0, 136.0, 136.0)


## Badge disc picture centred on center with radius r (the drop band hangs below). The caller draws the
## number on top as real text. Returns false when the picture is missing.
static func draw_badge_disc(ci: CanvasItem, kind: String, center: Vector2, r: float, modulate: Color = Color.WHITE) -> bool:
	var tex: Texture2D = ArtAssets.badge(kind)
	if ci == null or tex == null:
		return false
	if r <= 1.0:
		return true
	var k: float = (r * 2.0) / _BADGE_DISC.size.x
	var pos: Vector2 = center - (_BADGE_DISC.position + _BADGE_DISC.size * 0.5) * k
	ci.draw_texture_rect(tex, Rect2(pos, tex.get_size() * k), false, modulate)
	return true


## Badge picture stretched into a pill (rect = the disc part; the drop band hangs below): the left and
## right halves of the disc keep their shape, the 2 px middle column stretches. For "3/4" area labels.
static func draw_badge_pill(ci: CanvasItem, kind: String, rect: Rect2, modulate: Color = Color.WHITE) -> bool:
	var tex: Texture2D = ArtAssets.badge(kind)
	if ci == null or tex == null:
		return false
	if rect.size.x <= 2.0 or rect.size.y <= 2.0:
		return true
	var tsz: Vector2 = tex.get_size()
	var k: float = rect.size.y / _BADGE_DISC.size.y
	var top: float = rect.position.y - _BADGE_DISC.position.y * k
	var h: float = tsz.y * k
	var mid_x: float = _BADGE_DISC.position.x + _BADGE_DISC.size.x * 0.5
	var cap_src: float = mid_x - 1.0
	var cap_w: float = minf((cap_src - _BADGE_DISC.position.x) * k, rect.size.x * 0.5)
	var left_src: Rect2 = Rect2(_BADGE_DISC.position.x, 0.0, cap_w / k, tsz.y)
	var right_src: Rect2 = Rect2(_BADGE_DISC.end.x - cap_w / k, 0.0, cap_w / k, tsz.y)
	ci.draw_texture_rect_region(tex, Rect2(rect.position.x, top, cap_w, h), left_src, modulate)
	var mid_w: float = rect.size.x - cap_w * 2.0
	if mid_w > 0.01:
		ci.draw_texture_rect_region(tex, Rect2(rect.position.x + cap_w, top, mid_w, h),
			Rect2(cap_src, 0.0, 2.0, tsz.y), modulate)
	ci.draw_texture_rect_region(tex, Rect2(rect.end.x - cap_w, top, cap_w, h), right_src, modulate)
	return true


## Small round special-kind mark (special_box / special_long / special_mystery), size px across.
static func draw_special_mark(ci: CanvasItem, kind: String, center: Vector2, size: float, modulate: Color = Color.WHITE) -> bool:
	var tex: Texture2D = ArtAssets.special_icon(kind)
	if ci == null or tex == null:
		return false
	if size <= 1.0:
		return true
	ArtAssets.draw_contain(ci, tex, Rect2(center - Vector2(size, size) * 0.5, Vector2(size, size)), modulate)
	return true


## Number (or "?") centred on a badge disc as real text, dark ink with a thin cream halo.
static func draw_badge_text(ci: CanvasItem, font: Font, text: String, center: Vector2, font_size: int,
		ink: Color, halo: Color = Color(0, 0, 0, 0)) -> void:
	if ci == null or font == null or text.is_empty() or font_size <= 0:
		return
	var ts: Vector2 = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size)
	var asc: float = font.get_ascent(font_size)
	var desc: float = font.get_descent(font_size)
	var pos: Vector2 = Vector2(center.x - ts.x * 0.5, center.y + (asc - desc) * 0.5)
	if halo.a > 0.01:
		ci.draw_string_outline(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size,
			maxi(2, int(roundf(float(font_size) * 0.12))), halo)
	ci.draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size, ink)


# --- Floors -------------------------------------------------------------------------------------

## Library: soft pile speckle in every cell, plus a faint woven border band just inside the board edge.
static func _floor_carpet(ci: CanvasItem, r: Rect2, cell: Vector2i, base: Color, alt: Color,
		radii: Vector4, is_night: bool, edges: int) -> void:
	var s: float = minf(r.size.x, r.size.y)
	var deep: Color = alt.darkened(0.09 if is_night else 0.05)
	var lite: Color = base.lightened(0.05 if is_night else 0.32)
	var count: int = clampi(int(s * s / 650.0), 5, 20)
	var dot_r: float = clampf(s * 0.013, 0.8, 1.7)
	for i: int in range(count):
		var fx: float = lerpf(0.10, 0.90, _rand(cell, i * 2 + 1))
		var fy: float = lerpf(0.10, 0.90, _rand(cell, i * 2 + 2))
		var col: Color = lite if i % 3 == 0 else deep
		col.a = 0.75
		var rad: float = dot_r * lerpf(0.75, 1.2, _rand(cell, i + 41))
		ci.draw_circle(r.position + Vector2(r.size.x * fx, r.size.y * fy), rad, col)
	if (edges & (EDGE_TOP | EDGE_RIGHT | EDGE_BOTTOM | EDGE_LEFT)) != 0:
		_carpet_border(ci, r, base, alt, radii, is_night, edges)


## The border band runs parallel to the board edge, ~15% inside it, and meets the neighbouring
## edge cells' bands, so together they form one rug border around the whole board.
static func _carpet_border(ci: CanvasItem, r: Rect2, base: Color, alt: Color, _radii: Vector4,
		is_night: bool, edges: int) -> void:
	var s: float = minf(r.size.x, r.size.y)
	var d: float = s * 0.15
	var bw: float = clampf(s * 0.05, 1.6, 4.5)
	var band_col: Color = base.lerp(alt.darkened(0.10 if is_night else 0.06), 0.85)
	var stitch_col: Color = base.lerp(alt.darkened(0.22 if is_night else 0.16), 0.75)
	var origins: Array[Vector2] = [
		r.position,
		Vector2(r.end.x, r.position.y),
		r.end,
		Vector2(r.position.x, r.end.y),
	]
	var dirs: Array[Vector2] = [Vector2.RIGHT, Vector2.DOWN, Vector2.LEFT, Vector2.UP]
	var normals: Array[Vector2] = [Vector2.DOWN, Vector2.LEFT, Vector2.UP, Vector2.RIGHT]
	var lengths: Array[float] = [r.size.x, r.size.y, r.size.x, r.size.y]
	var side_bits: Array[int] = [EDGE_TOP, EDGE_RIGHT, EDGE_BOTTOM, EDGE_LEFT]
	var start_diag: Array[int] = [EDGE_TOP_LEFT, EDGE_TOP_RIGHT, EDGE_BOTTOM_RIGHT, EDGE_BOTTOM_LEFT]
	var end_diag: Array[int] = [EDGE_TOP_RIGHT, EDGE_BOTTOM_RIGHT, EDGE_BOTTOM_LEFT, EDGE_TOP_LEFT]
	for i: int in range(4):
		if (edges & side_bits[i]) == 0:
			continue
		var prev_side: int = side_bits[(i + 3) % 4]
		var next_side: int = side_bits[(i + 1) % 4]
		var a0: float = 0.0
		var a1: float = lengths[i]
		if (edges & prev_side) != 0:
			a0 = d - bw * 0.5
		elif (edges & start_diag[i]) == 0:
			a0 = -d - bw * 0.5        # concave corner: reach into the neighbour to meet its band
		if (edges & next_side) != 0:
			a1 = lengths[i] - d + bw * 0.5
		elif (edges & end_diag[i]) == 0:
			a1 = lengths[i] + d + bw * 0.5
		if a1 - a0 <= 1.0:
			continue
		var p0: Vector2 = origins[i] + dirs[i] * a0 + normals[i] * d
		var p1: Vector2 = origins[i] + dirs[i] * a1 + normals[i] * d
		ci.draw_line(p0, p1, band_col, bw, true)
		# Tiny woven zigzag on the band.
		var step: float = maxf(bw * 1.7, 3.0)
		var zig: PackedVector2Array = PackedVector2Array()
		var t: float = a0 + bw * 0.5
		var up: bool = true
		while t <= a1 - bw * 0.5:
			var off: float = bw * (0.28 if up else -0.28)
			zig.append(origins[i] + dirs[i] * t + normals[i] * (d + off))
			t += step * 0.5
			up = not up
		if zig.size() >= 2:
			ci.draw_polyline(zig, stitch_col, maxf(bw * 0.22, 0.8), true)


## Garden: mown lawn stripes per column (the stripe edges are the grid lines) and a few tiny
## blade tufts per cell; now and then a tiny clover flower.
static func _floor_grass(ci: CanvasItem, r: Rect2, cell: Vector2i, base: Color, alt: Color,
		radii: Vector4, is_night: bool) -> void:
	var s: float = minf(r.size.x, r.size.y)
	var stripe: bool = posmod(cell.x, 2) == 1
	if stripe:
		ci.draw_colored_polygon(_rr(r, radii), alt)
	var ground: Color = alt if stripe else base
	var blade: Color = ground.lerp(Color("#8DB89A"), 0.18) if is_night else ground.darkened(0.12)
	var blade_hi: Color = ground.lightened(0.05) if is_night else ground.darkened(0.06)
	var tufts: int = 2 if s < 64.0 else (3 if s < 104.0 else 4)
	var bw: float = clampf(s * 0.014, 0.9, 1.7)
	var slot0: int = _hash(cell, 7) % 4
	var slot_x: Array[float] = [0.27, 0.73, 0.27, 0.73]
	var slot_y: Array[float] = [0.30, 0.30, 0.72, 0.72]
	var angles: Array[float] = [-0.45, -0.04, 0.38]
	var lens: Array[float] = [0.72, 1.0, 0.80]
	for i: int in range(tufts):
		var slot: int = (slot0 + i) % 4
		var fx: float = slot_x[slot] + (_rand(cell, 10 + i) - 0.5) * 0.18
		var fy: float = slot_y[slot] + (_rand(cell, 20 + i) - 0.5) * 0.16
		var root: Vector2 = r.position + Vector2(r.size.x * fx, r.size.y * fy)
		var h: float = s * lerpf(0.065, 0.095, _rand(cell, 30 + i))
		var col: Color = blade if i % 2 == 0 else blade_hi
		for k: int in range(3):
			var a: float = angles[k] + (_rand(cell, 50 + i * 3 + k) - 0.5) * 0.2
			var tip: Vector2 = root + Vector2(sin(a), -cos(a)) * h * lens[k]
			var mid: Vector2 = root.lerp(tip, 0.55) + Vector2(sin(a) * h * 0.08, 0.0)
			ci.draw_polyline(PackedVector2Array([root, mid, tip]), col, bw, true)
	if tufts <= 3 and s >= 40.0 and _hash(cell, 31) % 5 == 0:
		var fslot: int = (slot0 + 3) % 4
		var fc: Vector2 = r.position + Vector2(r.size.x * slot_x[fslot], r.size.y * slot_y[fslot])
		var pr: float = maxf(s * 0.016, 1.0)
		var petal: Color = Color(1.0, 1.0, 0.98, 0.78)
		var heart: Color = PaletteScript.BLANKETS[4]
		if is_night:
			petal = Color(PaletteScript.NIGHT["lamp"]).lerp(ground, 0.55)
			petal.a = 0.55
			heart = heart.lerp(ground, 0.45)
		for k: int in range(5):
			var ang: float = float(k) * TAU / 5.0 - PI * 0.5
			ci.draw_circle(fc + Vector2(cos(ang), sin(ang)) * pr * 1.05, pr, petal)
		ci.draw_circle(fc, pr * 0.7, heart)


## Winter Cabin: knitted rug, rows of soft V stitches. An even number of stitch columns, so no
## column of stitch points runs down the middle of a cell.
static func _floor_knit(ci: CanvasItem, r: Rect2, base: Color, alt: Color, radii: Vector4,
		is_night: bool) -> void:
	var s: float = minf(r.size.x, r.size.y)
	var cols: int = 2 if s < 84.0 else 4
	var rows: int = 3 if s < 84.0 else 5
	var cw: float = r.size.x / float(cols)
	var rh: float = r.size.y / float(rows)
	var leg_col: Color = alt.darkened(0.05 if is_night else 0.015)
	var hi_col: Color = base.lightened(0.04 if is_night else 0.30)
	hi_col.a = 0.55
	var tilt: float = 0.42
	var rx: float = cw * 0.15
	var ry: float = rh * 0.40
	var segs: int = 10 if s >= 60.0 else 8
	var has_radii: bool = radii.x > 0.5 or radii.y > 0.5 or radii.z > 0.5 or radii.w > 0.5
	for k: int in range(rows):
		for c: int in range(cols):
			var ctr: Vector2 = r.position + Vector2((float(c) + 0.5) * cw, (float(k) + 0.5) * rh)
			for side_i: int in range(2):
				var side: float = -1.0 if side_i == 0 else 1.0
				var lc: Vector2 = ctr + Vector2(side * cw * 0.16, 0.0)
				if has_radii and not _point_in_rr(lc, r, radii, 1.0):
					continue
				var poly: PackedVector2Array = _ellipse_rot(lc, rx, ry, side * tilt, segs)
				if has_radii:
					poly = _clamp_poly_to_rr(poly, r, radii, 0.6)
				if poly.size() >= 3:
					ci.draw_colored_polygon(poly, leg_col)
				if s >= 56.0:
					var hi_pt: Vector2 = lc + Vector2(-side * rx * 0.15, -ry * 0.35)
					var hi_r: float = maxf(rx * 0.28, 0.7)
					if not has_radii or _point_in_rr(hi_pt, r, radii, hi_r + 0.6):
						ci.draw_circle(hi_pt, hi_r, hi_col)


## Beach House: woven straw mat. Each cell is one weave block of three rounded strands; the strand
## direction alternates per cell, so the block edges are the grid lines.
static func _floor_straw(ci: CanvasItem, r: Rect2, cell: Vector2i, base: Color, alt: Color,
		radii: Vector4, is_night: bool) -> void:
	var horiz: bool = posmod(cell.x + cell.y, 2) == 0
	var along_len: float = r.size.x if horiz else r.size.y
	var across_len: float = r.size.y if horiz else r.size.x
	var pad_along: float = along_len * 0.07
	var pad_across: float = across_len * 0.06
	var n: int = 3
	var band: float = (across_len - pad_across * 2.0) / float(n)
	var th: float = band * 0.80
	var strand: Color = alt.darkened(0.03 if is_night else 0.0)
	var hi: Color = base.lightened(0.05 if is_night else 0.38)
	hi.a = 0.7
	var hw: float = maxf(th * 0.16, 0.8)
	var has_radii: bool = radii.x > 0.5 or radii.y > 0.5 or radii.z > 0.5 or radii.w > 0.5
	for i: int in range(n):
		var c_across: float = pad_across + band * (float(i) + 0.5)
		var sr: Rect2
		if horiz:
			sr = Rect2(r.position.x + pad_along, r.position.y + c_across - th * 0.5, along_len - pad_along * 2.0, th)
		else:
			sr = Rect2(r.position.x + c_across - th * 0.5, r.position.y + pad_along, th, along_len - pad_along * 2.0)
		var rad: float = th * 0.5
		var poly: PackedVector2Array = _rr(sr, Vector4(rad, rad, rad, rad))
		if has_radii:
			poly = _clamp_poly_to_rr(poly, r, radii, 0.6)
		if poly.size() >= 3:
			ci.draw_colored_polygon(poly, strand)
		if th < 3.0:
			continue
		# Short sheen dash, alternating ends, so the strands read as over-under straw.
		var t0: float = 0.16 if posmod(i + cell.x + cell.y, 2) == 0 else 0.48
		var t1: float = t0 + 0.34
		var off: float = -th * 0.18
		var a: Vector2
		var b: Vector2
		if horiz:
			a = Vector2(sr.position.x + sr.size.x * t0, sr.get_center().y + off)
			b = Vector2(sr.position.x + sr.size.x * t1, sr.get_center().y + off)
		else:
			a = Vector2(sr.get_center().x + off, sr.position.y + sr.size.y * t0)
			b = Vector2(sr.get_center().x + off, sr.position.y + sr.size.y * t1)
		if not has_radii or (_point_in_rr(a, r, radii, hw + 0.5) and _point_in_rr(b, r, radii, hw + 0.5)):
			ci.draw_line(a, b, hi, hw, true)


## Istanbul Balcony: blue-white cini tiles. A small four-petal flower in the centre of each tile and
## quarter dots in the tile corners (four tiles together make a little round dot on each crossing).
static func _floor_tile(ci: CanvasItem, r: Rect2, base: Color, alt: Color, radii: Vector4,
		is_night: bool) -> void:
	var s: float = minf(r.size.x, r.size.y)
	var cobalt: Color = Color("#5E8FC6")
	var turq: Color = Color("#74B9B2")
	var petal_col: Color = base.lerp(cobalt, 0.20 if is_night else 0.26)
	var heart_col: Color = base.lerp(cobalt, 0.32 if is_night else 0.42)
	var corner_col: Color = alt.lerp(turq, 0.18 if is_night else 0.26)
	var dot_col: Color = base.lerp(cobalt, 0.16 if is_night else 0.22)
	var c: Vector2 = r.get_center()
	var pd: float = s * 0.12
	var prx: float = s * 0.095
	var pry: float = s * 0.055
	for k: int in range(4):
		var ang: float = PI * 0.25 + float(k) * PI * 0.5
		var pc: Vector2 = c + Vector2(cos(ang), sin(ang)) * pd
		ci.draw_colored_polygon(_ellipse_rot(pc, pry, prx, ang - PI * 0.5, 12), petal_col)
	if s >= 44.0:
		for k: int in range(4):
			var ang2: float = float(k) * PI * 0.5
			ci.draw_circle(c + Vector2(cos(ang2), sin(ang2)) * s * 0.165, maxf(s * 0.016, 0.9), dot_col)
	ci.draw_circle(c, maxf(s * 0.04, 1.2), heart_col)
	ci.draw_circle(c, maxf(s * 0.016, 0.7), base)
	var rc: float = s * 0.10
	var corners: Array[Vector2] = [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]
	var starts: Array[float] = [0.0, PI * 0.5, PI, PI * 1.5]
	var rads: Array[float] = [radii.x, radii.y, radii.z, radii.w]
	for k: int in range(4):
		if rads[k] > 0.5:
			continue
		var pie: PackedVector2Array = PackedVector2Array([corners[k]])
		for j: int in range(7):
			var ang3: float = starts[k] + float(j) / 6.0 * PI * 0.5
			pie.append(corners[k] + Vector2(cos(ang3), sin(ang3)) * rc)
		ci.draw_colored_polygon(pie, corner_col)


## Kyoto House: one tatami mat per cell. Mats alternate their grain (a touch of sheen on the
## horizontal ones) and carry a thin darker binding on their two long sides, on the cell edges.
static func _floor_tatami(ci: CanvasItem, r: Rect2, cell: Vector2i, base: Color, alt: Color,
		radii: Vector4, is_night: bool) -> void:
	var s: float = minf(r.size.x, r.size.y)
	var horiz: bool = posmod(cell.x + cell.y, 2) == 0
	if horiz:
		ci.draw_colored_polygon(_rr(r, radii), alt)
	var bind_col: Color = base.darkened(0.20) if is_night else base.lerp(Color("#6F7656"), 0.30)
	var bind_w: float = clampf(s * 0.055, 1.6, 5.0)
	var dot_col: Color = base.lightened(0.06) if is_night else base.lerp(Color("#FFFFFF"), 0.55)
	var max_r: float = s * 0.5
	var tl: float = clampf(radii.x, 0.0, max_r)
	var tr: float = clampf(radii.y, 0.0, max_r)
	var br: float = clampf(radii.z, 0.0, max_r)
	var bl: float = clampf(radii.w, 0.0, max_r)
	var strips: Array[Rect2] = []
	if horiz:
		strips.append(Rect2(r.position.x + tl, r.position.y + 1.0, r.size.x - tl - tr, bind_w))
		strips.append(Rect2(r.position.x + bl, r.end.y - 1.0 - bind_w, r.size.x - bl - br, bind_w))
	else:
		strips.append(Rect2(r.position.x + 1.0, r.position.y + tl, bind_w, r.size.y - tl - bl))
		strips.append(Rect2(r.end.x - 1.0 - bind_w, r.position.y + tr, bind_w, r.size.y - tr - br))
	for sr: Rect2 in strips:
		if sr.size.x <= 1.0 or sr.size.y <= 1.0:
			continue
		ci.draw_colored_polygon(_rr(sr, Vector4.ZERO), bind_col)
		if bind_w < 3.0:
			continue
		# Tiny pattern dots on the binding (heri), like the woven border of a real mat.
		var along_x: bool = sr.size.x > sr.size.y
		var length: float = sr.size.x if along_x else sr.size.y
		var dots: int = maxi(int(length / (bind_w * 2.6)), 2)
		for j: int in range(dots):
			var t: float = (float(j) + 0.5) / float(dots)
			var p: Vector2 = (
				Vector2(sr.position.x + sr.size.x * t, sr.get_center().y)
				if along_x
				else Vector2(sr.get_center().x, sr.position.y + sr.size.y * t)
			)
			ci.draw_circle(p, bind_w * 0.18, dot_col)


# --- Obstacles ----------------------------------------------------------------------------------

## Library: a stack of three coloured books with a ribbon bookmark.
static func _obs_books(ci: CanvasItem, o: Vector2, s: float, lw: float, outline: Color, is_night: bool,
		v: int) -> void:
	_shadow(ci, o, s, 0.31, outline)
	var c1: Color = _tint(_BOOK_COLORS[v % 5], is_night)
	var c2: Color = _tint(_BOOK_COLORS[(v + 2) % 5], is_night)
	var c3: Color = _tint(_BOOK_COLORS[(v + 4) % 5], is_night)
	var paper: Color = _tint(Color("#FFF8EA"), is_night)
	var paper_line: Color = _tint(Color("#E9DCC6"), is_night)
	var ribbon: Color = _tint(Color("#E77B8E"), is_night)
	var thin: float = maxf(lw * 0.6, 0.9)

	# Bottom book: spine toward us, two bands and a label.
	var b1: PackedVector2Array = _box(o, s, -0.32, 0.675, 0.30, 0.845, 0.025)
	_fill(ci, b1, c1, outline, lw)
	var band1: Color = c1.lightened(0.30)
	for bx: float in [-0.25, 0.23]:
		ci.draw_line(_p(o, s, bx, 0.692), _p(o, s, bx, 0.828), band1, maxf(s * 0.022, 1.0), true)
	_fill(ci, _box(o, s, -0.09, 0.720, 0.07, 0.800, 0.012), c1.lightened(0.42), outline, thin)

	# Middle book: pages toward us.
	var b2: PackedVector2Array = _box(o, s, -0.28, 0.525, 0.27, 0.675, 0.03)
	_fill(ci, b2, c2, outline, lw)
	var pages: PackedVector2Array = _box(o, s, -0.25, 0.550, 0.25, 0.650, 0.012)
	ci.draw_colored_polygon(pages, paper)
	if s >= 48.0:
		for py: float in [0.583, 0.617]:
			ci.draw_line(_p(o, s, -0.23, py), _p(o, s, 0.23, py), paper_line, maxf(lw * 0.45, 0.8), true)

	# Top book: tilted a little, spine toward us.
	var b3: PackedVector2Array = _rot_box(o, s, Vector2(0.015, 0.455), Vector2(0.47, 0.140), -0.07, 0.025)
	_fill(ci, b3, c3, outline, lw)
	var band3: Color = c3.lightened(0.30)
	for bx3: float in [-0.15, 0.17]:
		var top_pt: Vector2 = _rot_pt(o, s, Vector2(0.015, 0.455), Vector2(bx3, -0.048), -0.07)
		var bot_pt: Vector2 = _rot_pt(o, s, Vector2(0.015, 0.455), Vector2(bx3, 0.048), -0.07)
		ci.draw_line(top_pt, bot_pt, band3, maxf(s * 0.02, 1.0), true)

	# Ribbon bookmark hanging from the top book over the pages.
	var rib: PackedVector2Array = _poly(o, s, [
		Vector2(-0.175, 0.515), Vector2(-0.125, 0.515), Vector2(-0.125, 0.650),
		Vector2(-0.15, 0.625), Vector2(-0.175, 0.650),
	])
	_fill(ci, rib, ribbon, outline, thin)


## Garden: a glazed pot with three round daisies.
static func _obs_flower_pot(ci: CanvasItem, o: Vector2, s: float, lw: float, outline: Color,
		is_night: bool, v: int) -> void:
	_shadow(ci, o, s, 0.24, outline)
	var pot_col: Color = Color("#9CC9E3") if v % 2 == 0 else Color("#F2CF7E")
	pot_col = _tint(pot_col, is_night)
	var rim_col: Color = pot_col.lightened(0.18)
	var leaf_dark: Color = _tint(Color("#6CAE75"), is_night)
	var leaf_light: Color = _tint(Color("#8CC98A"), is_night)
	var stem_col: Color = leaf_dark.darkened(0.12)
	var petal: Color = _tint(Color("#FFFDF6"), is_night)
	var heart: Color = _tint(Color("#F5C24C"), is_night)

	var stem_base: Vector2 = _p(o, s, 0.0, 0.57)
	_leaf(ci, stem_base, _p(o, s, -0.25, 0.43), s * 0.085, leaf_dark, outline, lw)
	_leaf(ci, stem_base, _p(o, s, 0.25, 0.45), s * 0.085, leaf_light, outline, lw)
	var centers: Array[Vector2] = [Vector2(-0.15, 0.34), Vector2(0.16, 0.31), Vector2(0.0, 0.195)]
	var stem_w: float = maxf(s * 0.024, 1.2)
	for c: Vector2 in centers:
		ci.draw_line(stem_base, _p(o, s, c.x, c.y), outline, stem_w + lw * 1.2, true)
		ci.draw_line(stem_base, _p(o, s, c.x, c.y), stem_col, stem_w, true)
	for c: Vector2 in centers:
		_daisy(ci, _p(o, s, c.x, c.y), s, petal, heart, outline, lw)

	# Soil, pot body and rim (same proportions as the Living Room plant pot).
	ci.draw_colored_polygon(_ellipse(_p(o, s, 0.0, 0.575), s * 0.18, s * 0.04, 16), _tint(Color("#7A5945"), is_night))
	var pot: PackedVector2Array = _poly(o, s, [
		Vector2(-0.19, 0.61), Vector2(0.19, 0.61), Vector2(0.145, 0.84), Vector2(-0.145, 0.84),
	])
	ci.draw_colored_polygon(pot, pot_col)
	ci.draw_line(_p(o, s, -0.11, 0.65), _p(o, s, -0.088, 0.80), rim_col.lightened(0.25), maxf(s * 0.03, 1.6), true)
	if s >= 40.0:
		var dot: Color = rim_col.lightened(0.35)
		for dx: float in [-0.06, 0.02, 0.10]:
			ci.draw_circle(_p(o, s, dx, 0.73), maxf(s * 0.018, 1.0), dot)
	ci.draw_polyline(_closed(pot), outline, lw, true)
	_fill(ci, _box(o, s, -0.225, 0.545, 0.225, 0.627, 0.03), rim_col, outline, lw)


## Garden: a little mint watering can with a rose spout and a painted heart.
static func _obs_watering_can(ci: CanvasItem, o: Vector2, s: float, lw: float, outline: Color,
		is_night: bool, v: int) -> void:
	_shadow(ci, o, s, 0.29, outline)
	var body: Color = Color("#9BD3C0") if v % 2 == 0 else Color("#F4B39C")
	body = _tint(body, is_night)
	var shade: Color = body.darkened(0.14)
	var inside: Color = body.darkened(0.38)
	var heart: Color = _tint(Color("#F49CB0") if v % 2 == 0 else Color("#FFF4E0"), is_night)
	var gloss: Color = Color(1.0, 1.0, 1.0, 0.5)
	if is_night:
		gloss = Color(PaletteScript.NIGHT["lamp"])
		gloss.a = 0.25

	# Handle arching over the top (behind the body).
	var handle: PackedVector2Array = _bezier(
		_p(o, s, -0.17, 0.48), _p(o, s, -0.17, 0.25), _p(o, s, 0.08, 0.25), _p(o, s, 0.08, 0.48), 12
	)
	var hw: float = maxf(s * 0.05, 2.2)
	ci.draw_polyline(handle, outline, hw + lw * 2.0, true)
	ci.draw_polyline(handle, body, hw, true)

	# Spout (behind the body) and its sprinkler rose.
	var spout: PackedVector2Array = _poly(o, s, [
		Vector2(0.10, 0.60), Vector2(0.345, 0.415), Vector2(0.375, 0.455), Vector2(0.10, 0.73),
	])
	_fill(ci, spout, body, outline, lw)
	var rose_c: Vector2 = _p(o, s, 0.375, 0.415)
	var rose_r: float = s * 0.055
	ci.draw_circle(rose_c, rose_r, shade)
	ci.draw_arc(rose_c, rose_r, 0.0, TAU, 18, outline, lw, true)
	if s >= 48.0:
		for k: int in range(3):
			var ang: float = -0.9 + float(k) * 0.9
			ci.draw_circle(rose_c + Vector2(cos(ang), sin(ang)) * rose_r * 0.45, maxf(s * 0.009, 0.8), inside)
		var drop: PackedVector2Array = _teardrop(_p(o, s, 0.42, 0.53), s * 0.03)
		ci.draw_colored_polygon(drop, _tint(Color("#A9D8F0"), is_night))

	# Body.
	var b: PackedVector2Array = _box(o, s, -0.22, 0.45, 0.15, 0.835, 0.075)
	ci.draw_colored_polygon(b, body)
	var belly: PackedVector2Array = PackedVector2Array([
		_p(o, s, -0.22, 0.75),
		_p(o, s, 0.15, 0.75),
	])
	var br_c: Vector2 = _p(o, s, 0.075, 0.76)
	var bl_c: Vector2 = _p(o, s, -0.145, 0.76)
	var corner_r: float = s * 0.075
	for i: int in range(7):
		var ang: float = float(i) / 6.0 * PI * 0.5
		belly.append(br_c + Vector2(cos(ang), sin(ang)) * corner_r)
	for i: int in range(7):
		var ang: float = PI * 0.5 + float(i) / 6.0 * PI * 0.5
		belly.append(bl_c + Vector2(cos(ang), sin(ang)) * corner_r)
	ci.draw_colored_polygon(belly, shade)
	ci.draw_line(_p(o, s, -0.175, 0.53), _p(o, s, -0.175, 0.70), gloss, maxf(s * 0.03, 1.5), true)
	_heart(ci, _p(o, s, -0.035, 0.625), s * 0.065, heart)
	ci.draw_polyline(_closed(b), outline, lw, true)
	# Opening on top.
	var top_open: PackedVector2Array = _ellipse(_p(o, s, -0.035, 0.452), s * 0.15, s * 0.034, 18)
	ci.draw_colored_polygon(top_open, inside)
	ci.draw_polyline(_closed(top_open), outline, lw, true)


## Attic: a taped cardboard box in a three-quarter view with a little heart doodle.
static func _obs_box(ci: CanvasItem, o: Vector2, s: float, lw: float, outline: Color, is_night: bool) -> void:
	_shadow(ci, o, s, 0.31, outline)
	var front: Color = _tint(Color("#E2B887"), is_night)
	var side: Color = _tint(Color("#CFA06F"), is_night)
	var top: Color = _tint(Color("#EDCB9D"), is_night)
	var tape: Color = _tint(Color("#F6E4C2"), is_night)
	var doodle: Color = _tint(Color("#E98F86"), is_night)

	var side_pts: PackedVector2Array = _poly(o, s, [
		Vector2(0.15, 0.49), Vector2(0.29, 0.40), Vector2(0.29, 0.755), Vector2(0.15, 0.845),
	])
	_fill(ci, side_pts, side, outline, lw)
	var top_pts: PackedVector2Array = _poly(o, s, [
		Vector2(-0.27, 0.49), Vector2(-0.13, 0.40), Vector2(0.29, 0.40), Vector2(0.15, 0.49),
	])
	ci.draw_colored_polygon(top_pts, top)
	var tape_top: PackedVector2Array = _poly(o, s, [
		Vector2(-0.10, 0.49), Vector2(0.04, 0.40), Vector2(0.11, 0.40), Vector2(-0.03, 0.49),
	])
	ci.draw_colored_polygon(tape_top, tape)
	ci.draw_polyline(_closed(top_pts), outline, lw, true)
	var front_pts: PackedVector2Array = _box(o, s, -0.27, 0.49, 0.15, 0.845, 0.0)
	ci.draw_colored_polygon(front_pts, front)
	var tape_front: PackedVector2Array = _poly(o, s, [
		Vector2(-0.10, 0.49), Vector2(-0.03, 0.49), Vector2(-0.03, 0.605), Vector2(-0.05, 0.592),
		Vector2(-0.065, 0.608), Vector2(-0.083, 0.592), Vector2(-0.10, 0.605),
	])
	ci.draw_colored_polygon(tape_front, tape)
	ci.draw_polyline(_closed(tape_front), Color(outline.r, outline.g, outline.b, 0.35), maxf(lw * 0.5, 0.8), true)
	_heart(ci, _p(o, s, -0.06, 0.715), s * 0.06, doodle)
	ci.draw_polyline(_closed(front_pts), outline, lw, true)


## Attic: an old wooden chest with a domed lid, metal bands and a golden lock.
static func _obs_chest(ci: CanvasItem, o: Vector2, s: float, lw: float, outline: Color, is_night: bool) -> void:
	_shadow(ci, o, s, 0.32, outline)
	var wood: Color = _tint(Color("#C98F5E"), is_night)
	var lid_col: Color = _tint(Color("#D59C6A"), is_night)
	var lip: Color = _tint(Color("#B67B4D"), is_night)
	var metal: Color = _tint(Color("#B9B2AA"), is_night)
	var rivet: Color = _tint(Color("#8F877E"), is_night)
	var gold: Color = _tint(Color("#F0C36A"), is_night)
	var grain: Color = Color(lip.r, lip.g, lip.b, 0.75)

	# Body with a plank seam and a little grain.
	var body: PackedVector2Array = _box(o, s, -0.30, 0.555, 0.30, 0.845, 0.03)
	ci.draw_colored_polygon(body, wood)
	ci.draw_line(_p(o, s, -0.30, 0.70), _p(o, s, 0.30, 0.70), grain, maxf(lw * 0.55, 0.9), true)
	if s >= 48.0:
		ci.draw_line(_p(o, s, -0.12, 0.63), _p(o, s, -0.05, 0.63), grain, maxf(lw * 0.45, 0.8), true)
		ci.draw_line(_p(o, s, 0.04, 0.775), _p(o, s, 0.12, 0.775), grain, maxf(lw * 0.45, 0.8), true)
	# Domed lid.
	var lid: PackedVector2Array = PackedVector2Array()
	for i: int in range(17):
		var ang: float = lerpf(PI, TAU, float(i) / 16.0)
		lid.append(_p(o, s, cos(ang) * 0.30, 0.555 + sin(ang) * 0.20))
	_fill(ci, lid, lid_col, outline, lw)
	# Metal bands over lid and body.
	for bx: float in [-0.19, 0.19]:
		var x0: float = bx - 0.032
		var x1: float = bx + 0.032
		var strap: PackedVector2Array = PackedVector2Array()
		for j: int in range(5):
			var x: float = lerpf(x0, x1, float(j) / 4.0)
			strap.append(_p(o, s, x, 0.555 - 0.20 * sqrt(maxf(1.0 - (x / 0.30) * (x / 0.30), 0.0))))
		strap.append(_p(o, s, x1, 0.845))
		strap.append(_p(o, s, x0, 0.845))
		_fill(ci, strap, metal, outline, maxf(lw * 0.75, 1.0))
		if s >= 44.0:
			for ry: float in [0.47, 0.63, 0.78]:
				ci.draw_circle(_p(o, s, bx, ry), maxf(s * 0.011, 0.8), rivet)
	# Body outline before lid lip so the lip sits cleanly on top of the seam.
	ci.draw_polyline(_closed(body), outline, lw, true)
	# Lid lip.
	_fill(ci, _box(o, s, -0.315, 0.535, 0.315, 0.578, 0.015), lip, outline, lw)
	# Lock.
	var lock: PackedVector2Array = _box(o, s, -0.055, 0.555, 0.055, 0.66, 0.02)
	_fill(ci, lock, gold, outline, maxf(lw * 0.85, 1.0))
	ci.draw_circle(_p(o, s, 0.0, 0.595), maxf(s * 0.016, 0.9), outline)
	ci.draw_line(_p(o, s, 0.0, 0.597), _p(o, s, 0.0, 0.632), outline, maxf(s * 0.014, 0.9), true)


## Winter Cabin: six logs stacked end-on, with a little snow cap on the top one.
static func _obs_woodpile(ci: CanvasItem, o: Vector2, s: float, lw: float, outline: Color, is_night: bool) -> void:
	_shadow(ci, o, s, 0.31, outline)
	var bark: Color = _tint(Color("#A8714C"), is_night)
	var face: Color = _tint(Color("#F1D29E"), is_night)
	var ring: Color = _tint(Color("#D8A86C"), is_night)
	var snow: Color = _tint(Color("#FFFFFF"), is_night)
	var lr: float = 0.105
	var logs: Array[Vector2] = [
		Vector2(-0.21, 0.735), Vector2(0.0, 0.735), Vector2(0.21, 0.735),
		Vector2(-0.105, 0.553), Vector2(0.105, 0.553),
		Vector2(0.0, 0.371),
	]
	var ring_w: float = maxf(lw * 0.55, 0.9)
	for i: int in range(logs.size()):
		var c: Vector2 = _p(o, s, logs[i].x, logs[i].y)
		var rad: float = s * lr
		ci.draw_circle(c, rad, bark)
		ci.draw_arc(c, rad, 0.0, TAU, 24, outline, lw, true)
		ci.draw_circle(c, rad * 0.74, face)
		var a0: float = float(i) * 1.3
		ci.draw_arc(c, rad * 0.48, a0, a0 + TAU * 0.8, 14, ring, ring_w, true)
		if s >= 44.0:
			ci.draw_arc(c, rad * 0.22, a0 + 1.0, a0 + 1.0 + TAU * 0.75, 10, ring, ring_w, true)
	# Snow cap: a soft blob over the top log with a wavy lower edge.
	var top_c: Vector2 = _p(o, s, logs[5].x, logs[5].y)
	var cap_r: float = s * lr * 1.08
	var cap: PackedVector2Array = PackedVector2Array()
	for i: int in range(13):
		var ang: float = lerpf(PI + 0.42, TAU - 0.42, float(i) / 12.0)
		cap.append(top_c + Vector2(cos(ang), sin(ang)) * cap_r)
	var edge_y: float = top_c.y - cap_r * 0.30
	var x_right: float = top_c.x + cos(TAU - 0.42) * cap_r
	var x_left: float = top_c.x + cos(PI + 0.42) * cap_r
	for i: int in range(1, 6):
		var t: float = float(i) / 6.0
		var bump: float = (0.16 if i % 2 == 1 else -0.02) * cap_r
		cap.append(Vector2(lerpf(x_right, x_left, t), edge_y + bump))
	_fill(ci, cap, snow, outline, maxf(lw * 0.85, 1.0))


## Beach House: a sandcastle with a tower, a door and a tiny flag.
static func _obs_sandcastle(ci: CanvasItem, o: Vector2, s: float, lw: float, outline: Color, is_night: bool) -> void:
	_shadow(ci, o, s, 0.32, outline)
	var sand: Color = _tint(Color("#EDCF93"), is_night)
	var shade: Color = _tint(Color("#DDB673"), is_night)
	var door: Color = _tint(Color("#C99E5E"), is_night)
	var flag: Color = _tint(Color("#F28C7D"), is_night)

	var walls: PackedVector2Array = _poly(o, s, [
		Vector2(-0.32, 0.845), Vector2(-0.30, 0.545), Vector2(-0.22, 0.545), Vector2(-0.22, 0.60),
		Vector2(-0.17, 0.60), Vector2(-0.17, 0.545), Vector2(-0.12, 0.545), Vector2(-0.12, 0.62),
		Vector2(0.12, 0.62), Vector2(0.12, 0.545), Vector2(0.17, 0.545), Vector2(0.17, 0.60),
		Vector2(0.22, 0.60), Vector2(0.22, 0.545), Vector2(0.30, 0.545), Vector2(0.32, 0.845),
	])
	ci.draw_colored_polygon(walls, sand)
	ci.draw_colored_polygon(_box(o, s, -0.315, 0.79, 0.315, 0.845, 0.0), shade)
	ci.draw_polyline(_closed(walls), outline, lw, true)

	# Flag pole and flag behind the tower top.
	ci.draw_line(_p(o, s, 0.0, 0.31), _p(o, s, 0.0, 0.15), outline, maxf(lw * 0.8, 1.1), true)
	_fill(ci, _poly(o, s, [Vector2(0.0, 0.15), Vector2(0.14, 0.185), Vector2(0.0, 0.225)]), flag, outline,
		maxf(lw * 0.75, 1.0))

	var tower: PackedVector2Array = _poly(o, s, [
		Vector2(-0.13, 0.845), Vector2(-0.13, 0.30), Vector2(-0.075, 0.30), Vector2(-0.075, 0.35),
		Vector2(-0.028, 0.35), Vector2(-0.028, 0.30), Vector2(0.028, 0.30), Vector2(0.028, 0.35),
		Vector2(0.075, 0.35), Vector2(0.075, 0.30), Vector2(0.13, 0.30), Vector2(0.13, 0.845),
	])
	_fill(ci, tower, sand, outline, lw)
	# Arched door and a round window.
	var door_pts: PackedVector2Array = PackedVector2Array()
	for i: int in range(9):
		var ang: float = lerpf(PI, TAU, float(i) / 8.0)
		door_pts.append(_p(o, s, cos(ang) * 0.055, 0.715 + sin(ang) * 0.055))
	door_pts.append(_p(o, s, 0.055, 0.845))
	door_pts.append(_p(o, s, -0.055, 0.845))
	_fill(ci, door_pts, door, outline, maxf(lw * 0.8, 1.0))
	ci.draw_circle(_p(o, s, 0.0, 0.47), s * 0.03, door)
	ci.draw_arc(_p(o, s, 0.0, 0.47), s * 0.03, 0.0, TAU, 12, outline, maxf(lw * 0.6, 0.9), true)
	if s >= 44.0:
		for d: Vector2 in [Vector2(-0.24, 0.68), Vector2(-0.19, 0.74), Vector2(0.21, 0.66), Vector2(0.25, 0.73),
				Vector2(-0.07, 0.55), Vector2(0.06, 0.41)]:
			ci.draw_circle(_p(o, s, d.x, d.y), maxf(s * 0.011, 0.8), shade)


## Beach House: a scallop seashell.
static func _obs_shell(ci: CanvasItem, o: Vector2, s: float, lw: float, outline: Color, is_night: bool,
		v: int) -> void:
	_shadow(ci, o, s, 0.27, outline)
	var shell: Color = Color("#F9C9B5") if v % 2 == 0 else Color("#F6DDB8")
	shell = _tint(shell, is_night)
	var rib: Color = shell.darkened(0.15)
	var hi: Color = shell.lightened(0.35)
	var hinge: Vector2 = _p(o, s, 0.0, 0.80)
	var big_r: float = s * 0.46
	var a0: float = -PI + 0.40
	var a1: float = -0.40
	var bumps: int = 7
	var fan: PackedVector2Array = PackedVector2Array([hinge])
	var samples: int = bumps * 5
	for i: int in range(samples + 1):
		var t: float = float(i) / float(samples)
		var ang: float = lerpf(a0, a1, t)
		var rad: float = big_r * (0.91 + 0.09 * sqrt(absf(sin(t * float(bumps) * PI))))
		fan.append(hinge + Vector2(cos(ang), sin(ang)) * rad)
	ci.draw_colored_polygon(fan, shell)
	var rib_w: float = maxf(lw * 0.6, 0.9)
	for k: int in range(1, bumps):
		var ang2: float = lerpf(a0, a1, float(k) / float(bumps))
		var dv: Vector2 = Vector2(cos(ang2), sin(ang2))
		ci.draw_line(hinge + dv * big_r * 0.22, hinge + dv * big_r * 0.86, rib, rib_w, true)
	ci.draw_arc(hinge, big_r * 0.70, -PI + 0.85, -PI + 1.35, 8, hi, maxf(s * 0.028, 1.4), true)
	ci.draw_polyline(_closed(fan), outline, lw, true)
	var ears: PackedVector2Array = _poly(o, s, [
		Vector2(-0.12, 0.735), Vector2(0.12, 0.735), Vector2(0.075, 0.84), Vector2(-0.075, 0.84),
	])
	_fill(ci, ears, shell.darkened(0.05), outline, lw)


## Istanbul Balcony: a red geranium in a white-washed pot with a cini-blue rim.
static func _obs_geranium(ci: CanvasItem, o: Vector2, s: float, lw: float, outline: Color, is_night: bool,
		v: int) -> void:
	_shadow(ci, o, s, 0.24, outline)
	var pot_col: Color = _tint(Color("#F6F0E6"), is_night)
	var band_col: Color = _tint(Color("#86ACD6"), is_night)
	var leaf_col: Color = _tint(Color("#7DB774"), is_night)
	var leaf_zone: Color = _tint(Color("#669F5F"), is_night)
	var bloom: Color = Color("#EE6B66") if v % 3 != 2 else Color("#F08AA0")
	bloom = _tint(bloom, is_night)
	var bloom_hi: Color = bloom.lightened(0.35)
	var stem_col: Color = leaf_zone.darkened(0.1)

	var stem_base: Vector2 = _p(o, s, 0.0, 0.57)
	var stem_w: float = maxf(s * 0.022, 1.1)
	var clusters: Array[Vector2] = [Vector2(-0.11, 0.30), Vector2(0.12, 0.235)]
	for c: Vector2 in clusters:
		ci.draw_line(stem_base, _p(o, s, c.x, c.y), outline, stem_w + lw * 1.2, true)
		ci.draw_line(stem_base, _p(o, s, c.x, c.y), stem_col, stem_w, true)
	# Round leaves with the darker zonal ring.
	for lc: Vector2 in [Vector2(-0.20, 0.49), Vector2(0.21, 0.47), Vector2(0.04, 0.45)]:
		var lp: Vector2 = _p(o, s, lc.x, lc.y)
		var lrad: float = s * 0.085
		ci.draw_circle(lp, lrad, leaf_col)
		if s >= 40.0:
			ci.draw_arc(lp, lrad * 0.55, 0.0, TAU, 16, leaf_zone, maxf(lw * 0.7, 1.0), true)
		ci.draw_arc(lp, lrad, 0.0, TAU, 20, outline, lw, true)
	# Flower balls made of small florets: outline underlay, then fills.
	for c: Vector2 in clusters:
		var cc: Vector2 = _p(o, s, c.x, c.y)
		var fr: float = s * 0.045
		var pts: Array[Vector2] = [cc]
		for k: int in range(6):
			var ang: float = float(k) * TAU / 6.0 + 0.3
			pts.append(cc + Vector2(cos(ang), sin(ang)) * fr * 1.25)
		for p: Vector2 in pts:
			ci.draw_circle(p, fr + lw * 0.6, outline)
		for p: Vector2 in pts:
			ci.draw_circle(p, fr, bloom)
		if s >= 44.0:
			for p: Vector2 in pts:
				ci.draw_circle(p + Vector2(-fr * 0.2, -fr * 0.2), fr * 0.32, bloom_hi)
	# Pot.
	ci.draw_colored_polygon(_ellipse(_p(o, s, 0.0, 0.575), s * 0.18, s * 0.04, 16), _tint(Color("#7A5945"), is_night))
	var pot: PackedVector2Array = _poly(o, s, [
		Vector2(-0.19, 0.61), Vector2(0.19, 0.61), Vector2(0.145, 0.84), Vector2(-0.145, 0.84),
	])
	ci.draw_colored_polygon(pot, pot_col)
	if s >= 40.0:
		for dx: float in [-0.08, 0.0, 0.08]:
			var dp: Vector2 = _p(o, s, dx, 0.725)
			_diamond(ci, dp, s * 0.026, band_col)
	ci.draw_polyline(_closed(pot), outline, lw, true)
	_fill(ci, _box(o, s, -0.225, 0.545, 0.225, 0.627, 0.03), band_col, outline, lw)


## Istanbul Balcony: a round brass tray with a sesame simit and a tulip glass of tea.
static func _obs_simit_tray(ci: CanvasItem, o: Vector2, s: float, lw: float, outline: Color, is_night: bool) -> void:
	_shadow(ci, o, s, 0.35, outline)
	var brass_side: Color = _tint(Color("#CF9C45"), is_night)
	var brass: Color = _tint(Color("#E7BA62"), is_night)
	var brass_in: Color = _tint(Color("#F1CC80"), is_night)
	var simit_side: Color = _tint(Color("#B9733A"), is_night)
	var simit_top: Color = _tint(Color("#D8904D"), is_night)
	var sesame: Color = _tint(Color("#FBEBC5"), is_night)
	var saucer: Color = _tint(Color("#FBF7F0"), is_night)
	var tea: Color = _tint(Color("#CF5E3C"), is_night)
	var glass: Color = _tint(Color("#FFFDF8"), is_night)
	glass.a = 0.55
	var gloss: Color = Color(1.0, 1.0, 1.0, 0.6)
	if is_night:
		gloss = Color(PaletteScript.NIGHT["lamp"])
		gloss.a = 0.3

	# Tray: side, top and inner well.
	var side_pts: PackedVector2Array = _ellipse(_p(o, s, 0.0, 0.765), s * 0.37, s * 0.11, 28)
	_fill(ci, side_pts, brass_side, outline, lw)
	var top_pts: PackedVector2Array = _ellipse(_p(o, s, 0.0, 0.74), s * 0.37, s * 0.11, 28)
	_fill(ci, top_pts, brass, outline, lw)
	ci.draw_colored_polygon(_ellipse(_p(o, s, 0.0, 0.742), s * 0.31, s * 0.082, 26), brass_in)

	# Simit.
	var sc: Vector2 = _p(o, s, -0.13, 0.70)
	var s_side: PackedVector2Array = _ellipse(sc + Vector2(0.0, s * 0.02), s * 0.165, s * 0.074, 24)
	_fill(ci, s_side, simit_side, outline, lw)
	var s_top: PackedVector2Array = _ellipse(sc, s * 0.165, s * 0.074, 24)
	_fill(ci, s_top, simit_top, outline, lw)
	var hole: PackedVector2Array = _ellipse(sc + Vector2(0.0, s * 0.006), s * 0.055, s * 0.023, 14)
	_fill(ci, hole, brass_in, outline, maxf(lw * 0.8, 1.0))
	if s >= 40.0:
		for k: int in range(9):
			var ang: float = float(k) * TAU / 9.0 + 0.2
			var sp: Vector2 = sc + Vector2(cos(ang) * s * 0.112, sin(ang) * s * 0.049)
			ci.draw_circle(sp, maxf(s * 0.011, 0.75), sesame)

	# Tea glass on its saucer.
	var gx: float = 0.165
	var sau: PackedVector2Array = _ellipse(_p(o, s, gx, 0.722), s * 0.105, s * 0.032, 18)
	_fill(ci, sau, saucer, outline, maxf(lw * 0.85, 1.0))
	var prof: Array[Vector2] = [
		Vector2(0.074, 0.395), Vector2(0.068, 0.45), Vector2(0.053, 0.52), Vector2(0.047, 0.565),
		Vector2(0.055, 0.625), Vector2(0.066, 0.675), Vector2(0.062, 0.712),
	]
	var gl: PackedVector2Array = PackedVector2Array()
	for pt: Vector2 in prof:
		gl.append(_p(o, s, gx - pt.x, pt.y))
	for i: int in range(prof.size() - 1, -1, -1):
		gl.append(_p(o, s, gx + prof[i].x, prof[i].y))
	ci.draw_colored_polygon(gl, glass)
	var tea_pts: PackedVector2Array = PackedVector2Array()
	for i: int in range(1, prof.size()):
		tea_pts.append(_p(o, s, gx - prof[i].x + 0.012, prof[i].y - (0.006 if i == prof.size() - 1 else 0.0)))
	for i: int in range(prof.size() - 1, 0, -1):
		tea_pts.append(_p(o, s, gx + prof[i].x - 0.012, prof[i].y - (0.006 if i == prof.size() - 1 else 0.0)))
	ci.draw_colored_polygon(tea_pts, tea)
	ci.draw_line(_p(o, s, gx - 0.040, 0.47), _p(o, s, gx - 0.030, 0.55), gloss, maxf(s * 0.018, 1.0), true)
	ci.draw_polyline(_closed(gl), outline, lw, true)


## Kyoto House: a bonsai with cloud-shaped foliage pads in a shallow glazed pot.
static func _obs_bonsai(ci: CanvasItem, o: Vector2, s: float, lw: float, outline: Color, is_night: bool,
		v: int) -> void:
	_shadow(ci, o, s, 0.30, outline)
	var pot_col: Color = Color("#8FA3C0") if v % 2 == 0 else Color("#C07B62")
	pot_col = _tint(pot_col, is_night)
	var rim_col: Color = pot_col.lightened(0.15)
	var trunk: Color = _tint(Color("#9B6A4A"), is_night)
	var moss: Color = _tint(Color("#86A866"), is_night)
	var pad_col: Color = _tint(Color("#7FB77E"), is_night)
	var pad_hi: Color = _tint(Color("#A3D39A"), is_night)

	# Trunk and branches (outline underlay, then wood).
	var trunk_pts: PackedVector2Array = _bezier(
		_p(o, s, 0.03, 0.70), _p(o, s, -0.12, 0.58), _p(o, s, 0.14, 0.46), _p(o, s, -0.02, 0.29), 12
	)
	var tw: float = maxf(s * 0.06, 2.4)
	var bw: float = maxf(s * 0.03, 1.4)
	var br1: PackedVector2Array = PackedVector2Array([_p(o, s, -0.03, 0.555), _p(o, s, -0.17, 0.49)])
	var br2: PackedVector2Array = PackedVector2Array([_p(o, s, 0.06, 0.45), _p(o, s, 0.16, 0.39)])
	ci.draw_polyline(trunk_pts, outline, tw + lw * 2.0, true)
	ci.draw_polyline(br1, outline, bw + lw * 2.0, true)
	ci.draw_polyline(br2, outline, bw + lw * 2.0, true)
	ci.draw_polyline(trunk_pts, trunk, tw, true)
	ci.draw_polyline(br1, trunk, bw, true)
	ci.draw_polyline(br2, trunk, bw, true)

	# Foliage pads: each pad is a little cloud of three circles.
	var pads: Array[Vector2] = [Vector2(-0.18, 0.47), Vector2(0.17, 0.375), Vector2(-0.02, 0.255)]
	var pad_scale: Array[float] = [1.0, 0.92, 0.85]
	for i: int in range(pads.size()):
		var pc: Vector2 = _p(o, s, pads[i].x, pads[i].y)
		var pr: float = s * 0.062 * pad_scale[i]
		var circles: Array[Vector2] = [
			pc + Vector2(-pr * 1.05, pr * 0.15), pc + Vector2(0.0, -pr * 0.3), pc + Vector2(pr * 1.05, pr * 0.15),
		]
		for c: Vector2 in circles:
			ci.draw_circle(c, pr + lw * 0.7, outline)
		for c: Vector2 in circles:
			ci.draw_circle(c, pr, pad_col)
		for c: Vector2 in circles:
			ci.draw_circle(c + Vector2(-pr * 0.25, -pr * 0.3), pr * 0.42, pad_hi)

	# Shallow pot with moss, a rim and two little feet.
	ci.draw_colored_polygon(_ellipse(_p(o, s, 0.0, 0.69), s * 0.22, s * 0.032, 16), moss)
	for fx: float in [-0.20, 0.20]:
		_fill(ci, _box(o, s, fx - 0.045, 0.79, fx + 0.045, 0.84, 0.01), pot_col.darkened(0.1), outline, maxf(lw * 0.8, 1.0))
	_fill(ci, _box(o, s, -0.27, 0.705, 0.27, 0.80, 0.025), pot_col, outline, lw)
	_fill(ci, _box(o, s, -0.30, 0.68, 0.30, 0.718, 0.015), rim_col, outline, lw)


## Kyoto House: a stone toro lantern with a softly glowing window.
static func _obs_stone_lantern(ci: CanvasItem, o: Vector2, s: float, lw: float, outline: Color,
		is_night: bool) -> void:
	_shadow(ci, o, s, 0.24, outline)
	var stone: Color = _tint(Color("#CCC7BF"), is_night)
	var stone_dark: Color = _tint(Color("#B4AEA5"), is_night)
	var moss: Color = _tint(Color("#93BD82"), is_night)
	var lamp: Color = Color(PaletteScript.NIGHT["lamp"])
	var window: Color = lamp.lightened(0.2) if is_night else Color("#FCE9B8")

	_fill(ci, _poly(o, s, [
		Vector2(-0.20, 0.845), Vector2(-0.16, 0.775), Vector2(0.16, 0.775), Vector2(0.20, 0.845),
	]), stone_dark, outline, lw)
	_fill(ci, _box(o, s, -0.06, 0.62, 0.06, 0.78, 0.01), stone, outline, lw)
	_fill(ci, _box(o, s, -0.17, 0.58, 0.17, 0.635, 0.02), stone_dark, outline, lw)
	# Fire box with its window.
	_fill(ci, _box(o, s, -0.13, 0.435, 0.13, 0.585, 0.015), stone, outline, lw)
	var glow_c: Vector2 = _p(o, s, 0.0, 0.51)
	if is_night:
		ci.draw_circle(glow_c, s * 0.16, Color(lamp.r, lamp.g, lamp.b, 0.16))
		ci.draw_circle(glow_c, s * 0.10, Color(lamp.r, lamp.g, lamp.b, 0.20))
	var win: PackedVector2Array = _box(o, s, -0.06, 0.465, 0.06, 0.555, 0.025)
	_fill(ci, win, window, outline, maxf(lw * 0.8, 1.0))
	# Roof with upturned corners, then the jewel on top.
	var roof: PackedVector2Array = _poly(o, s, [
		Vector2(-0.31, 0.40), Vector2(-0.085, 0.325), Vector2(0.085, 0.325), Vector2(0.31, 0.40),
		Vector2(0.25, 0.445), Vector2(-0.25, 0.445),
	])
	_fill(ci, roof, stone_dark, outline, lw)
	ci.draw_line(_p(o, s, -0.22, 0.418), _p(o, s, 0.22, 0.418), stone.lightened(0.1), maxf(s * 0.016, 1.0), true)
	_fill(ci, _ellipse(_p(o, s, 0.0, 0.328), s * 0.05, s * 0.016, 12), stone, outline, maxf(lw * 0.8, 1.0))
	var jewel: PackedVector2Array = _teardrop(_p(o, s, 0.0, 0.275), s * 0.045)
	_fill(ci, jewel, stone, outline, maxf(lw * 0.85, 1.0))
	# Moss patches.
	ci.draw_colored_polygon(_ellipse(_p(o, s, -0.12, 0.79), s * 0.04, s * 0.014, 10), moss)
	ci.draw_colored_polygon(_ellipse(_p(o, s, 0.16, 0.385), s * 0.045, s * 0.014, 10), moss)


# --- Small shapes ------------------------------------------------------------------------------

static func _daisy(ci: CanvasItem, c: Vector2, s: float, petal: Color, heart: Color, outline: Color,
		lw: float) -> void:
	var ring: float = s * 0.06
	var pr: float = maxf(s * 0.038, 1.6)
	var count: int = 8 if s >= 56.0 else 6
	var pts: Array[Vector2] = []
	for k: int in range(count):
		var ang: float = float(k) * TAU / float(count) - PI * 0.5
		pts.append(c + Vector2(cos(ang), sin(ang)) * ring)
	for p: Vector2 in pts:
		ci.draw_circle(p, pr + lw * 0.6, outline)
	for p: Vector2 in pts:
		ci.draw_circle(p, pr, petal)
	var hr: float = maxf(s * 0.036, 1.5)
	ci.draw_circle(c, hr, heart)
	ci.draw_arc(c, hr, 0.0, TAU, 12, outline, maxf(lw * 0.55, 0.8), true)


static func _heart(ci: CanvasItem, c: Vector2, size: float, col: Color) -> void:
	if size < 2.0:
		return
	var r: float = size * 0.32
	ci.draw_circle(c + Vector2(-r * 0.95, -r * 0.35), r, col)
	ci.draw_circle(c + Vector2(r * 0.95, -r * 0.35), r, col)
	ci.draw_colored_polygon(PackedVector2Array([
		c + Vector2(-r * 1.88, -r * 0.05),
		c + Vector2(r * 1.88, -r * 0.05),
		c + Vector2(0.0, r * 1.9),
	]), col)


static func _diamond(ci: CanvasItem, c: Vector2, size: float, col: Color) -> void:
	ci.draw_colored_polygon(PackedVector2Array([
		c + Vector2(0.0, -size), c + Vector2(size * 0.8, 0.0), c + Vector2(0.0, size), c + Vector2(-size * 0.8, 0.0),
	]), col)


## Teardrop pointing up, round bottom centred at c.
static func _teardrop(c: Vector2, rad: float) -> PackedVector2Array:
	var pts: PackedVector2Array = PackedVector2Array([c + Vector2(0.0, -rad * 1.9)])
	for i: int in range(13):
		var ang: float = lerpf(-PI * 0.18, PI * 1.18, float(i) / 12.0)
		pts.append(c + Vector2(cos(ang), sin(ang)) * rad)
	return pts


static func _leaf(ci: CanvasItem, base: Vector2, tip: Vector2, half_width: float, fill: Color, outline: Color,
		lw: float) -> void:
	var dir: Vector2 = tip - base
	var len_val: float = dir.length()
	if len_val < 1.0:
		return
	var u: Vector2 = dir / len_val
	var n: Vector2 = Vector2(-u.y, u.x)
	var pts: PackedVector2Array = PackedVector2Array()
	var segs: int = 8
	for i: int in range(segs + 1):
		var t: float = float(i) / float(segs)
		pts.append(base.lerp(tip, t) + n * sin(t * PI) * half_width)
	for i: int in range(segs - 1, 0, -1):
		var t: float = float(i) / float(segs)
		pts.append(base.lerp(tip, t) - n * sin(t * PI) * half_width)
	ci.draw_colored_polygon(pts, fill)
	ci.draw_line(base.lerp(tip, 0.16), base.lerp(tip, 0.78), fill.darkened(0.20), maxf(lw * 0.65, 1.0), true)
	ci.draw_polyline(_closed(pts), outline, lw, true)


# --- Helpers -----------------------------------------------------------------------------------

## Soft ground shadow, same place and alpha as the plant / teapot / cup.
static func _shadow(ci: CanvasItem, o: Vector2, s: float, rx: float, outline: Color) -> void:
	var col: Color = Color(outline.r, outline.g, outline.b, 0.16)
	ci.draw_colored_polygon(_ellipse(o + Vector2(0.0, s * 0.855), s * rx, s * 0.052, 20), col)


## Night tint used by every obstacle: a touch of lamp warmth, then darker (like the plant / teapot).
static func _tint(c: Color, is_night: bool) -> Color:
	if not is_night:
		return c
	var lamp: Color = PaletteScript.NIGHT["lamp"]
	var out: Color = c.lerp(lamp, 0.09).darkened(0.15)
	out.a = c.a
	return out


static func _fill(ci: CanvasItem, pts: PackedVector2Array, fill: Color, outline: Color, lw: float) -> void:
	if pts.size() < 3:
		return
	ci.draw_colored_polygon(pts, fill)
	ci.draw_polyline(_closed(pts), outline, lw, true)


## Point in the obstacle's unit space: x from the cell centre, y from the top of the square art area.
static func _p(o: Vector2, s: float, x: float, y: float) -> Vector2:
	return o + Vector2(x * s, y * s)


static func _poly(o: Vector2, s: float, unit_pts: Array) -> PackedVector2Array:
	var out: PackedVector2Array = PackedVector2Array()
	for p: Variant in unit_pts:
		out.append(o + (p as Vector2) * s)
	return out


## Rounded box in unit space (corner radius in units of s).
static func _box(o: Vector2, s: float, x0: float, y0: float, x1: float, y1: float, rad: float) -> PackedVector2Array:
	var rect: Rect2 = Rect2(_p(o, s, x0, y0), Vector2((x1 - x0) * s, (y1 - y0) * s))
	var rp: float = rad * s
	return _rr(rect, Vector4(rp, rp, rp, rp))


## Rounded box rotated by ang around its centre (all in unit space).
static func _rot_box(o: Vector2, s: float, center: Vector2, size: Vector2, ang: float, rad: float) -> PackedVector2Array:
	var px_size: Vector2 = size * s
	var rp: float = rad * s
	var local: PackedVector2Array = _rr(Rect2(-px_size * 0.5, px_size), Vector4(rp, rp, rp, rp))
	var ctr: Vector2 = o + center * s
	var out: PackedVector2Array = PackedVector2Array()
	out.resize(local.size())
	for i: int in range(local.size()):
		out[i] = ctr + local[i].rotated(ang)
	return out


static func _rot_pt(o: Vector2, s: float, center: Vector2, local: Vector2, ang: float) -> Vector2:
	return o + (center + local.rotated(ang)) * s


static func _bezier(p0: Vector2, p1: Vector2, p2: Vector2, p3: Vector2, steps: int) -> PackedVector2Array:
	var pts: PackedVector2Array = PackedVector2Array()
	for i: int in range(steps + 1):
		var t: float = float(i) / float(steps)
		var inv: float = 1.0 - t
		pts.append(p0 * (inv * inv * inv) + p1 * (3.0 * inv * inv * t) + p2 * (3.0 * inv * t * t) + p3 * (t * t * t))
	return pts


## Rounded rect points; radii = (tl, tr, br, bl), clamped to half the shorter side.
static func _rr(rect: Rect2, radii: Vector4) -> PackedVector2Array:
	var max_r: float = minf(rect.size.x, rect.size.y) * 0.5
	var rs: Array[float] = [
		clampf(radii.x, 0.0, max_r), clampf(radii.y, 0.0, max_r),
		clampf(radii.z, 0.0, max_r), clampf(radii.w, 0.0, max_r),
	]
	var sharp: Array[Vector2] = [
		rect.position,
		Vector2(rect.end.x, rect.position.y),
		rect.end,
		Vector2(rect.position.x, rect.end.y),
	]
	var centers: Array[Vector2] = [
		Vector2(rect.position.x + rs[0], rect.position.y + rs[0]),
		Vector2(rect.end.x - rs[1], rect.position.y + rs[1]),
		Vector2(rect.end.x - rs[2], rect.end.y - rs[2]),
		Vector2(rect.position.x + rs[3], rect.end.y - rs[3]),
	]
	var starts: Array[float] = [PI, PI * 1.5, 0.0, PI * 0.5]
	var pts: PackedVector2Array = PackedVector2Array()
	for k: int in range(4):
		if rs[k] <= 0.5:
			var sp: Vector2 = sharp[k]
			if pts.is_empty() or pts[pts.size() - 1].distance_squared_to(sp) >= 0.0001:
				pts.append(sp)
			continue
		for i: int in range(7):
			var ang: float = starts[k] + float(i) / 6.0 * PI * 0.5
			var ap: Vector2 = centers[k] + Vector2(cos(ang), sin(ang)) * rs[k]
			if pts.is_empty() or pts[pts.size() - 1].distance_squared_to(ap) >= 0.0001:
				pts.append(ap)
	if pts.size() >= 2 and pts[pts.size() - 1].distance_squared_to(pts[0]) < 0.0001:
		pts.resize(pts.size() - 1)
	return pts


static func _point_in_rr(pt: Vector2, rect: Rect2, radii: Vector4, margin: float = 0.0) -> bool:
	if pt.x < rect.position.x + margin or pt.x > rect.end.x - margin \
			or pt.y < rect.position.y + margin or pt.y > rect.end.y - margin:
		return false
	var max_r: float = minf(rect.size.x, rect.size.y) * 0.5
	var tl: float = clampf(radii.x, 0.0, max_r)
	if tl > 0.5 and pt.x < rect.position.x + tl and pt.y < rect.position.y + tl:
		return pt.distance_to(Vector2(rect.position.x + tl, rect.position.y + tl)) <= maxf(tl - margin, 0.0)
	var tr: float = clampf(radii.y, 0.0, max_r)
	if tr > 0.5 and pt.x > rect.end.x - tr and pt.y < rect.position.y + tr:
		return pt.distance_to(Vector2(rect.end.x - tr, rect.position.y + tr)) <= maxf(tr - margin, 0.0)
	var br: float = clampf(radii.z, 0.0, max_r)
	if br > 0.5 and pt.x > rect.end.x - br and pt.y > rect.end.y - br:
		return pt.distance_to(Vector2(rect.end.x - br, rect.end.y - br)) <= maxf(br - margin, 0.0)
	var bl: float = clampf(radii.w, 0.0, max_r)
	if bl > 0.5 and pt.x < rect.position.x + bl and pt.y > rect.end.y - bl:
		return pt.distance_to(Vector2(rect.position.x + bl, rect.end.y - bl)) <= maxf(bl - margin, 0.0)
	return true


## Projects any polygon vertices that poke past rounded outer corners back onto the rounded boundary.
static func _clamp_poly_to_rr(pts: PackedVector2Array, rect: Rect2, radii: Vector4,
		margin: float = 0.0) -> PackedVector2Array:
	var max_r: float = minf(rect.size.x, rect.size.y) * 0.5
	var tl: float = clampf(radii.x, 0.0, max_r)
	var tr: float = clampf(radii.y, 0.0, max_r)
	var br: float = clampf(radii.z, 0.0, max_r)
	var bl: float = clampf(radii.w, 0.0, max_r)
	var out: PackedVector2Array = PackedVector2Array()
	for i: int in range(pts.size()):
		var p: Vector2 = Vector2(
			clampf(pts[i].x, rect.position.x + margin, rect.end.x - margin),
			clampf(pts[i].y, rect.position.y + margin, rect.end.y - margin)
		)
		if tl > 0.5 and p.x < rect.position.x + tl and p.y < rect.position.y + tl:
			var c: Vector2 = Vector2(rect.position.x + tl, rect.position.y + tl)
			var er: float = maxf(tl - margin, 0.0)
			var v: Vector2 = p - c
			if v.length() > er and v.length() > 0.0001:
				p = c + v.normalized() * er
		elif tr > 0.5 and p.x > rect.end.x - tr and p.y < rect.position.y + tr:
			var c: Vector2 = Vector2(rect.end.x - tr, rect.position.y + tr)
			var er: float = maxf(tr - margin, 0.0)
			var v: Vector2 = p - c
			if v.length() > er and v.length() > 0.0001:
				p = c + v.normalized() * er
		elif br > 0.5 and p.x > rect.end.x - br and p.y > rect.end.y - br:
			var c: Vector2 = Vector2(rect.end.x - br, rect.end.y - br)
			var er: float = maxf(br - margin, 0.0)
			var v: Vector2 = p - c
			if v.length() > er and v.length() > 0.0001:
				p = c + v.normalized() * er
		elif bl > 0.5 and p.x < rect.position.x + bl and p.y > rect.end.y - bl:
			var c: Vector2 = Vector2(rect.position.x + bl, rect.end.y - bl)
			var er: float = maxf(bl - margin, 0.0)
			var v: Vector2 = p - c
			if v.length() > er and v.length() > 0.0001:
				p = c + v.normalized() * er
		if out.is_empty() or out[out.size() - 1].distance_squared_to(p) >= 0.0001:
			out.append(p)
	if out.size() >= 2 and out[out.size() - 1].distance_squared_to(out[0]) < 0.0001:
		out.resize(out.size() - 1)
	return out


static func _ellipse(center: Vector2, rx: float, ry: float, segments: int) -> PackedVector2Array:
	var pts: PackedVector2Array = PackedVector2Array()
	pts.resize(segments)
	for i: int in range(segments):
		var ang: float = float(i) / float(segments) * TAU
		pts[i] = center + Vector2(cos(ang) * rx, sin(ang) * ry)
	return pts


## Ellipse rotated by ang (radians, clockwise on screen).
static func _ellipse_rot(center: Vector2, rx: float, ry: float, ang: float, segments: int) -> PackedVector2Array:
	var pts: PackedVector2Array = PackedVector2Array()
	pts.resize(segments)
	for i: int in range(segments):
		var t: float = float(i) / float(segments) * TAU
		pts[i] = center + Vector2(cos(t) * rx, sin(t) * ry).rotated(ang)
	return pts


static func _closed(pts: PackedVector2Array) -> PackedVector2Array:
	var out: PackedVector2Array = pts.duplicate()
	if not out.is_empty():
		out.append(out[0])
	return out


## Deterministic per-cell hash (same on every device).
static func _hash(cell: Vector2i, salt: int) -> int:
	var h: int = ((cell.x * 73856093) ^ (cell.y * 19349663) ^ (salt * 83492791)) & 0xFFFFFFFF
	h = ((h ^ (h >> 13)) * 1274126177) & 0xFFFFFFFF
	h = h ^ (h >> 16)
	return h & 0x7FFFFFFF


static func _rand(cell: Vector2i, salt: int) -> float:
	return float(_hash(cell, salt) % 10007) / 10006.0
