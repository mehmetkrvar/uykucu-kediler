class_name BoardLayout
extends RefCounted

## Computes and converts grid-cell coordinates to/from local pixel coordinates
## for a Shikaku puzzle board inside a given available Rect2.

const MIN_CELL_PX: float = 68.0 # ~34 pt at 720 px viewport width
const MAX_CELL_PX: float = 128.0

var grid_size: Vector2i = Vector2i.ZERO
var origin: Vector2 = Vector2.ZERO
var cell_size: float = 0.0
var needs_magnifier: bool = false


static func fit(grid: Vector2i, available: Rect2) -> BoardLayout:
	var layout: BoardLayout = new()
	layout.grid_size = Vector2i(maxi(grid.x, 0), maxi(grid.y, 0))
	if layout.grid_size.x <= 0 or layout.grid_size.y <= 0 \
			or available.size.x <= 0.0 or available.size.y <= 0.0:
		layout.cell_size = 0.0
		layout.origin = available.position + available.size * 0.5
		layout.needs_magnifier = false
		return layout

	var max_w: float = available.size.x / float(layout.grid_size.x)
	var max_h: float = available.size.y / float(layout.grid_size.y)
	var fitted: float = minf(minf(max_w, max_h), MAX_CELL_PX)

	layout.cell_size = fitted
	layout.needs_magnifier = fitted < MIN_CELL_PX
	var total_size: Vector2 = Vector2(
		float(layout.grid_size.x) * fitted,
		float(layout.grid_size.y) * fitted
	)
	layout.origin = available.position + (available.size - total_size) * 0.5
	return layout


func cell_rect(c: Vector2i) -> Rect2:
	return Rect2(
		origin + Vector2(float(c.x), float(c.y)) * cell_size,
		Vector2(cell_size, cell_size)
	)


func rect_to_local(r: Rect2i) -> Rect2:
	return Rect2(
		origin + Vector2(float(r.position.x), float(r.position.y)) * cell_size,
		Vector2(float(r.size.x), float(r.size.y)) * cell_size
	)


func local_to_cell(p: Vector2) -> Vector2i:
	if cell_size <= 0.0:
		return Vector2i.ZERO
	var rel: Vector2 = (p - origin) / cell_size
	return Vector2i(int(floorf(rel.x)), int(floorf(rel.y)))


func clamp_cell(c: Vector2i) -> Vector2i:
	if grid_size.x <= 0 or grid_size.y <= 0:
		return Vector2i.ZERO
	return Vector2i(
		clampi(c.x, 0, grid_size.x - 1),
		clampi(c.y, 0, grid_size.y - 1)
	)


func board_rect() -> Rect2:
	return Rect2(
		origin,
		Vector2(float(grid_size.x) * cell_size, float(grid_size.y) * cell_size)
	)
