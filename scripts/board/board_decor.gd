class_name BoardDecor
extends RefCounted

## Illustrated room floor tiles and obstacle sprites for all 9 shipped rooms.
## Preserves the lightweight draw_floor_cell / draw_obstacle contract used by
## BoardView (including wiggle transforms) and BoardDecor unit tests.

const RoomThemeScript = preload("res://scripts/core/room_theme.gd")
const PaletteScript = preload("res://scripts/autoload/palette.gd")
const ArtAssetsScript = preload("res://scripts/core/art_assets.gd")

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
	RoomThemeScript.FLOOR_PARQUET,
	RoomThemeScript.FLOOR_CHECKER,
	RoomThemeScript.FLOOR_CARPET,
	RoomThemeScript.FLOOR_GRASS,
	RoomThemeScript.FLOOR_KNIT,
	RoomThemeScript.FLOOR_STRAW,
	RoomThemeScript.FLOOR_TILE,
	RoomThemeScript.FLOOR_TATAMI,
]

const _OBSTACLE_STYLES: Array[StringName] = [
	RoomThemeScript.OBSTACLE_PLANT,
	RoomThemeScript.OBSTACLE_TEAPOT,
	RoomThemeScript.OBSTACLE_CUP,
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


static func draws_floor(style: StringName) -> bool:
	return _FLOOR_STYLES.has(style)


## Draws the illustrated room floor texture inside cell rect `r`, keeping low contrast
## and clean day/night atmosphere. Optional `room_index` distinguishes Attic planks (4)
## from Living Room parquet (0).
static func draw_floor_cell(
	ci: CanvasItem,
	style: StringName,
	r: Rect2,
	cell: Vector2i,
	colors: PackedColorArray,
	_radii: Vector4,
	is_night: bool,
	edges: int = 0,
	room_index: int = -1
) -> void:
	if ci == null or r.size.x < 6.0 or r.size.y < 6.0 or not _FLOOR_STYLES.has(style):
		return
	var texture: Texture2D = ArtAssetsScript.floor_for_style(style, room_index)
	if texture == null:
		return

	# Sample a deterministic 1/2-tile sub-region per cell so neighbours feel continuous & varied
	# without harsh high-frequency lines running through the cell center.
	var tsz: Vector2 = texture.get_size()
	var sub_w: float = tsz.x * 0.5
	var sub_h: float = tsz.y * 0.5
	var qx: int = posmod(cell.x, 2)
	var qy: int = posmod(cell.y, 2)
	var src: Rect2 = Rect2(Vector2(float(qx) * sub_w, float(qy) * sub_h), Vector2(sub_w, sub_h))

	# Keep texture gentle and well-harmonised with Day cream and Night navy grid colours.
	var mod: Color
	if is_night:
		var base_n: Color = colors[0] if colors.size() >= 1 else PaletteScript.NIGHT["grid"]
		var tint_n: Color = base_n.lightened(0.28)
		mod = Color(tint_n.r, tint_n.g, tint_n.b, 0.34)
	else:
		mod = Color(1.0, 1.0, 1.0, 0.55)
		if (cell.x + cell.y) % 2 == 1:
			mod = Color(0.96, 0.94, 0.91, 0.58)

	ci.draw_texture_rect_region(texture, r, src, mod)

	# Subtle woven border accent on outer carpet edges (Library room).
	if style == RoomThemeScript.FLOOR_CARPET and edges != 0:
		var b_col: Color = Color(0.75, 0.52, 0.52, 0.22 if is_night else 0.30)
		var bw: float = clampf(minf(r.size.x, r.size.y) * 0.08, 2.0, 5.0)
		if (edges & EDGE_TOP) != 0:
			ci.draw_rect(Rect2(r.position, Vector2(r.size.x, bw)), b_col, true)
		if (edges & EDGE_BOTTOM) != 0:
			ci.draw_rect(Rect2(Vector2(r.position.x, r.end.y - bw), Vector2(r.size.x, bw)), b_col, true)
		if (edges & EDGE_LEFT) != 0:
			ci.draw_rect(Rect2(r.position, Vector2(bw, r.size.y)), b_col, true)
		if (edges & EDGE_RIGHT) != 0:
			ci.draw_rect(Rect2(Vector2(r.end.x - bw, r.position.y), Vector2(bw, r.size.y)), b_col, true)


static func draws_obstacle(style: StringName) -> bool:
	return _OBSTACLE_STYLES.has(style)


## Draws an illustrated room obstacle sprite inside cell rect `r` with a soft ground shadow.
static func draw_obstacle(
	ci: CanvasItem,
	style: StringName,
	r: Rect2,
	outline: Color,
	is_night: bool,
	variant: int = 0
) -> void:
	if ci == null or not _OBSTACLE_STYLES.has(style):
		return
	var s: float = minf(r.size.x, r.size.y)
	if s <= 4.0:
		return

	var texture: Texture2D = ArtAssetsScript.obstacle(style, variant)
	if texture == null:
		return

	# Soft elliptical ground shadow under the obstacle.
	var cx: float = r.get_center().x
	var shadow_y: float = r.position.y + r.size.y * 0.84
	var sh_col: Color = Color(0.08, 0.06, 0.14, 0.30) if is_night else Color(outline.r, outline.g, outline.b, 0.16)
	var pts: PackedVector2Array = PackedVector2Array()
	var rx: float = s * 0.32
	var ry: float = s * 0.09
	for i: int in range(16):
		var a: float = TAU * float(i) / 16.0
		pts.append(Vector2(cx + cos(a) * rx, shadow_y + sin(a) * ry))
	ci.draw_colored_polygon(pts, sh_col)

	# Fit illustrated sprite cleanly inside the cell with cozy breathing room.
	var inset: float = s * 0.08
	var dst_area: Rect2 = Rect2(
		Vector2(r.get_center().x - (s * 0.5 - inset), r.position.y + (r.size.y - s) * 0.5 + inset),
		Vector2(s - inset * 2.0, s - inset * 2.0)
	)
	var mod: Color = Color(0.92, 0.89, 0.96, 1.0) if is_night else Color.WHITE
	if is_night and style == RoomThemeScript.OBSTACLE_STONE_LANTERN:
		mod = Color(1.04, 0.98, 0.88, 1.0)
	ArtAssetsScript.draw_contain(ci, texture, dst_area, mod)
