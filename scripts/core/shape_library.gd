class_name ShapeLibrary
extends RefCounted

## Day 13: silhouettes for shaped boards (design 6.4). A shape is an implicit test over normalised
## coordinates u, v in [-1, 1] (v grows downwards) sampled at cell centres, then cleaned up so the
## generator can always tile it: largest 4-connected piece only, no playable cell with fewer than two
## playable neighbours, and at least MIN_FILL of the rectangle playable (grown outwards if needed).
## Pure and deterministic: the same name and size always give the same rows.

const NAMES: Array[String] = ["heart", "cat_head", "paw", "fish", "moon", "cup", "house", "star", "cloud", "leaf"]
const MIN_FILL := 0.50   # silhouettes must stay recognisable; finals use big boards
const MAX_FILL := 0.90   # a "shape" with almost no void would not read as a silhouette

## Design 6.4 themes per room (8.5 order). Rooms without an own entry use the shared "Herkese" set.
const ROOM_SHAPES: Dictionary = {
	0: ["heart", "cat_head", "cloud"],        # Living Room: cushion / rug feel
	1: ["cup", "fish", "heart"],              # Kitchen
	2: ["house", "moon", "star"],             # Library (book shapes are later)
	3: ["leaf", "cloud", "heart"],            # Garden: flower, leaf
	4: ["house", "star", "moon"],             # Attic: triangle roof
	5: ["star", "cloud", "house"],            # Winter Cabin: snowflake, fireplace
	6: ["fish", "cloud", "moon"],             # Beach House: shell, wave
	7: ["moon", "star", "leaf"],              # Istanbul: crescent, tulip
	8: ["leaf", "cloud", "heart"],            # Kyoto: sakura, fan
	18: ["moon", "star", "cloud"],            # Night Train
	22: ["moon", "star", "cat_head"],         # Moon Base: crescent, star
}
const SHARED_SHAPES: Array[String] = ["heart", "cat_head", "paw", "fish", "moon"]


static func room_shapes(room_index: int) -> Array[String]:
	var out: Array[String] = []
	var list: Array = ROOM_SHAPES.get(room_index % 24, SHARED_SHAPES) as Array
	for s: Variant in list:
		out.append(str(s))
	return out


static func mask(name: String, width: int, height: int) -> PackedStringArray:
	var w: int = maxi(width, 1)
	var h: int = maxi(height, 1)
	var cells: PackedByteArray = PackedByteArray()
	cells.resize(w * h)
	for y: int in h:
		for x: int in w:
			var u: float = (float(x) + 0.5) / float(w) * 2.0 - 1.0
			var v: float = (float(y) + 0.5) / float(h) * 2.0 - 1.0
			cells[y * w + x] = 1 if _inside(name, u, v) else 0
	_clean(cells, w, h)
	var rows: PackedStringArray = PackedStringArray()
	for y: int in h:
		var line: String = ""
		for x: int in w:
			line += "." if cells[y * w + x] == 1 else "_"
		rows.append(line)
	return rows


## Share of playable cells in a mask (tests and callers).
static func fill_ratio(rows: PackedStringArray) -> float:
	var total: int = 0
	var play: int = 0
	for r: String in rows:
		total += r.length()
		play += r.count(".")
	return float(play) / float(maxi(total, 1))


static func _inside(name: String, u: float, v: float) -> bool:
	match name:
		"heart":
			var x: float = u * 1.22
			var y: float = -v * 1.22 + 0.22
			var a: float = x * x + y * y - 1.0
			return a * a * a - x * x * y * y * y <= 0.0
		"cat_head":
			if _in_ellipse(u, v, 0.0, 0.2, 0.92, 0.78):
				return true
			return _in_triangle(u, v, Vector2(-0.88, -0.2), Vector2(-0.25, -0.5), Vector2(-0.75, -1.0)) \
					or _in_triangle(u, v, Vector2(0.88, -0.2), Vector2(0.25, -0.5), Vector2(0.75, -1.0))
		"paw":
			if _in_ellipse(u, v, 0.0, 0.42, 0.72, 0.56):
				return true
			for c: Vector2 in [Vector2(-0.72, -0.18), Vector2(-0.27, -0.62), Vector2(0.27, -0.62), Vector2(0.72, -0.18)]:
				if _in_ellipse(u, v, c.x, c.y, 0.3, 0.33):
					return true
			return false
		"fish":
			# Body + tail, drawn upright (nose up) because boards are portrait.
			if _in_ellipse(u, v, 0.0, -0.22, 0.7, 0.78):
				return true
			var t: float = v - 0.42
			return t >= 0.0 and t <= 0.58 and absf(u) <= 0.15 + t * 1.25
		"moon":
			return _in_ellipse(u, v, 0.0, 0.0, 0.98, 0.98) and not _in_ellipse(u, v, 0.5, -0.22, 0.7, 0.74)
		"cup":
			var body: bool = u >= -0.78 and u <= 0.42 and v >= -0.55 and v <= 0.62
			var bottom: bool = _in_ellipse(u, v, -0.18, 0.55, 0.6, 0.25)
			var handle_d: float = Vector2((u - 0.55) / 0.38, v / 0.42).length()
			var handle: bool = handle_d <= 1.0 and u > 0.3
			var saucer: bool = v >= 0.72 and absf(u + 0.1) <= 0.95
			var steam: bool = v < -0.6 and absf(u + 0.18) <= 0.18
			return body or bottom or handle or saucer or steam
		"house":
			var roof: bool = v <= -0.05 and v >= -1.0 and absf(u) <= (v + 1.0) * 1.05
			var walls: bool = absf(u) <= 0.8 and v >= -0.12
			var chimney: bool = u >= 0.42 and u <= 0.68 and v >= -0.85 and v <= -0.3
			return roof or walls or chimney
		"star":
			var ang: float = atan2(u, -v)                 # 0 at the top point
			var r: float = Vector2(u, v).length()
			var seg: float = TAU / 5.0
			var k: float = fposmod(ang + seg * 0.5, seg) - seg * 0.5   # angle to nearest point
			var outer: float = 1.02
			var inner: float = 0.56
			var lim: float = lerpf(outer, inner, absf(k) / (seg * 0.5))
			return r <= lim
		"cloud":
			for c: Vector3 in [Vector3(-0.55, 0.2, 0.48), Vector3(0.0, -0.15, 0.62), Vector3(0.55, 0.15, 0.5),
					Vector3(-0.2, 0.45, 0.5), Vector3(0.3, 0.5, 0.45)]:
				if Vector2(u - c.x, (v - c.y) * 0.9).length() <= c.z:
					return true
			return false
		"leaf":
			# Lens of two circles (pointed top and bottom) + a little stem.
			var a1: bool = Vector2(u + 0.62, v).length() <= 1.42
			var a2: bool = Vector2(u - 0.62, v).length() <= 1.42
			var stem: bool = v > 0.8 and absf(u - 0.05) <= 0.14
			return (a1 and a2 and absf(v) <= 0.92) or stem
	return true


static func _in_ellipse(u: float, v: float, cx: float, cy: float, rx: float, ry: float) -> bool:
	var dx: float = (u - cx) / rx
	var dy: float = (v - cy) / ry
	return dx * dx + dy * dy <= 1.0


static func _in_triangle(u: float, v: float, a: Vector2, b: Vector2, c: Vector2) -> bool:
	var p: Vector2 = Vector2(u, v)
	var d1: float = (p - b).cross(a - b)
	var d2: float = (p - c).cross(b - c)
	var d3: float = (p - a).cross(c - a)
	var has_neg: bool = d1 < 0.0 or d2 < 0.0 or d3 < 0.0
	var has_pos: bool = d1 > 0.0 or d2 > 0.0 or d3 > 0.0
	return not (has_neg and has_pos)


## Largest piece only, prune thin cells, grow to MIN_FILL, repeat until stable.
static func _clean(cells: PackedByteArray, w: int, h: int) -> void:
	for _round: int in 6:
		_keep_largest(cells, w, h)
		_prune(cells, w, h)
		if _fill(cells) >= MIN_FILL:
			break
		_grow(cells, w, h)
	_keep_largest(cells, w, h)
	_prune(cells, w, h)
	# Never leave an empty board.
	if _fill(cells) <= 0.0:
		for i: int in cells.size():
			cells[i] = 1


static func _fill(cells: PackedByteArray) -> float:
	var n: int = 0
	for c: int in cells:
		n += c
	return float(n) / float(maxi(cells.size(), 1))


static func _neighbours(cells: PackedByteArray, w: int, h: int, x: int, y: int) -> int:
	var n: int = 0
	if x > 0 and cells[y * w + x - 1] == 1:
		n += 1
	if x < w - 1 and cells[y * w + x + 1] == 1:
		n += 1
	if y > 0 and cells[(y - 1) * w + x] == 1:
		n += 1
	if y < h - 1 and cells[(y + 1) * w + x] == 1:
		n += 1
	return n


static func _prune(cells: PackedByteArray, w: int, h: int) -> void:
	var changed: bool = true
	while changed:
		changed = false
		for y: int in h:
			for x: int in w:
				if cells[y * w + x] == 1 and _neighbours(cells, w, h, x, y) < 2:
					cells[y * w + x] = 0
					changed = true


static func _grow(cells: PackedByteArray, w: int, h: int) -> void:
	# Add every void cell touching the shape with >= 2 playable neighbours (rounds the outline outwards).
	var add: Array[int] = []
	for y: int in h:
		for x: int in w:
			if cells[y * w + x] == 0 and _neighbours(cells, w, h, x, y) >= 2:
				add.append(y * w + x)
	if add.is_empty():
		for y: int in h:
			for x: int in w:
				if cells[y * w + x] == 0 and _neighbours(cells, w, h, x, y) >= 1:
					add.append(y * w + x)
	for i: int in add:
		cells[i] = 1


static func _keep_largest(cells: PackedByteArray, w: int, h: int) -> void:
	var label: PackedInt32Array = PackedInt32Array()
	label.resize(w * h)
	label.fill(-1)
	var best_label: int = -1
	var best_size: int = 0
	var next: int = 0
	for start: int in w * h:
		if cells[start] != 1 or label[start] != -1:
			continue
		var stack: Array[int] = [start]
		label[start] = next
		var size: int = 0
		while not stack.is_empty():
			var i: int = stack.pop_back()
			size += 1
			var x: int = i % w
			var y: int = i / w
			for nb: int in [i - 1 if x > 0 else -1, i + 1 if x < w - 1 else -1,
					i - w if y > 0 else -1, i + w if y < h - 1 else -1]:
				if nb >= 0 and cells[nb] == 1 and label[nb] == -1:
					label[nb] = next
					stack.append(nb)
		if size > best_size:
			best_size = size
			best_label = next
		next += 1
	for i: int in w * h:
		if cells[i] == 1 and label[i] != best_label:
			cells[i] = 0
