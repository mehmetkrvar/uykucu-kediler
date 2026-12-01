class_name Blanket
extends RefCounted

var rect: Rect2i = Rect2i()
var color_index: int = 0
var fixed: bool = false


func _init(r: Rect2i = Rect2i(), color: int = 0, is_fixed: bool = false) -> void:
	rect = r
	color_index = color
	fixed = is_fixed


func area() -> int:
	if rect.size.x <= 0 or rect.size.y <= 0:
		return 0
	return rect.size.x * rect.size.y


func contains(p: Vector2i) -> bool:
	if rect.size.x <= 0 or rect.size.y <= 0:
		return false
	return rect.has_point(p)


func cells() -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	if rect.size.x <= 0 or rect.size.y <= 0:
		return result
	for y: int in range(rect.position.y, rect.position.y + rect.size.y):
		for x: int in range(rect.position.x, rect.position.x + rect.size.x):
			result.append(Vector2i(x, y))
	return result


func overlaps(other_rect: Rect2i) -> bool:
	if rect.size.x <= 0 or rect.size.y <= 0 or other_rect.size.x <= 0 or other_rect.size.y <= 0:
		return false
	var ax1: int = rect.position.x
	var ay1: int = rect.position.y
	var ax2: int = ax1 + rect.size.x
	var ay2: int = ay1 + rect.size.y
	var bx1: int = other_rect.position.x
	var by1: int = other_rect.position.y
	var bx2: int = bx1 + other_rect.size.x
	var by2: int = by1 + other_rect.size.y
	return ax1 < bx2 and bx1 < ax2 and ay1 < by2 and by1 < ay2


func touches_edge(other_rect: Rect2i) -> bool:
	if rect.size.x <= 0 or rect.size.y <= 0 or other_rect.size.x <= 0 or other_rect.size.y <= 0:
		return false
	var ax1: int = rect.position.x
	var ay1: int = rect.position.y
	var ax2: int = ax1 + rect.size.x
	var ay2: int = ay1 + rect.size.y
	var bx1: int = other_rect.position.x
	var by1: int = other_rect.position.y
	var bx2: int = bx1 + other_rect.size.x
	var by2: int = by1 + other_rect.size.y

	var shares_vertical_edge: bool = (ax2 == bx1 or bx2 == ax1) and (ay1 < by2 and by1 < ay2)
	var shares_horizontal_edge: bool = (ay2 == by1 or by2 == ay1) and (ax1 < bx2 and bx1 < ax2)
	return shares_vertical_edge or shares_horizontal_edge
