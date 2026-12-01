class_name BoardMask
extends RefCounted

## Board cell-grid builder and connectivity checks for Day 6 level generation.
## Produces row-major PackedByteArray grids using LevelData.CELL_* values.

const _MAX_OBSTACLE_RETRIES: int = 24


static func make_cells(
	width: int,
	height: int,
	mask_rows: PackedStringArray,
	obstacles: int,
	rng: RandomNumberGenerator
) -> PackedByteArray:
	var empty_result: PackedByteArray = PackedByteArray()
	if width <= 0 or height <= 0 or obstacles < 0:
		return empty_result
	if obstacles > 0 and rng == null:
		return empty_result

	var total: int = width * height
	var base_cells: PackedByteArray = PackedByteArray()
	base_cells.resize(total)

	if mask_rows.is_empty():
		base_cells.fill(LevelData.CELL_EMPTY)
	else:
		if mask_rows.size() != height:
			return empty_result
		for y: int in range(height):
			var row_str: String = mask_rows[y]
			if row_str.length() != width:
				return empty_result
			var row_off: int = y * width
			for x: int in range(width):
				var ch: String = row_str.substr(x, 1)
				if ch == ".":
					base_cells[row_off + x] = LevelData.CELL_EMPTY
				elif ch == "_":
					base_cells[row_off + x] = LevelData.CELL_VOID
				else:
					return empty_result

	var playable_count: int = 0
	for i: int in range(total):
		if base_cells[i] == LevelData.CELL_EMPTY:
			playable_count += 1

	if playable_count == 0:
		return empty_result
	if not playable_connected(width, height, base_cells):
		return empty_result
	if obstacles == 0:
		return base_cells

	# Placing obstacles must leave at least 2 playable cells so no playable cell
	# can end up with zero playable neighbours.
	if playable_count - obstacles < 2:
		return empty_result

	var forbid_border: bool = (width < 7 or height < 7)
	var candidates: PackedInt32Array = PackedInt32Array()
	for y: int in range(height):
		if forbid_border and (y == 0 or y == height - 1):
			continue
		var row_off: int = y * width
		for x: int in range(width):
			if forbid_border and (x == 0 or x == width - 1):
				continue
			var idx: int = row_off + x
			if base_cells[idx] == LevelData.CELL_EMPTY:
				candidates.append(idx)

	if candidates.size() < obstacles:
		return empty_result

	for _retry: int in range(_MAX_OBSTACLE_RETRIES):
		var work: PackedByteArray = base_cells.duplicate()
		var order: PackedInt32Array = candidates.duplicate()
		for i: int in range(order.size() - 1, 0, -1):
			var j: int = rng.randi_range(0, i)
			var tmp: int = order[i]
			order[i] = order[j]
			order[j] = tmp

		var placed: int = 0
		var remaining_playable: int = playable_count
		for oi: int in range(order.size()):
			var idx: int = order[oi]
			var x: int = idx % width
			@warning_ignore("integer_division")
			var y: int = idx / width

			if _has_adjacent_obstacle(work, width, height, x, y):
				continue

			work[idx] = LevelData.CELL_OBSTACLE
			remaining_playable -= 1

			if _creates_isolated_playable(work, width, height, x, y):
				work[idx] = LevelData.CELL_EMPTY
				remaining_playable += 1
				continue

			if not _is_connected_count(work, width, height, remaining_playable):
				work[idx] = LevelData.CELL_EMPTY
				remaining_playable += 1
				continue

			placed += 1
			if placed == obstacles:
				return work

	return empty_result


static func playable_connected(width: int, height: int, cells: PackedByteArray) -> bool:
	if width <= 0 or height <= 0:
		return false
	var total: int = width * height
	if cells.size() != total:
		return false

	var playable_count: int = 0
	for i: int in range(total):
		if cells[i] == LevelData.CELL_EMPTY:
			playable_count += 1

	return _is_connected_count(cells, width, height, playable_count)


static func _is_connected_count(
	cells: PackedByteArray,
	width: int,
	height: int,
	playable_count: int
) -> bool:
	if playable_count <= 0:
		return false
	if playable_count == 1:
		return true

	var total: int = width * height
	var start_idx: int = -1
	for i: int in range(total):
		if cells[i] == LevelData.CELL_EMPTY:
			start_idx = i
			break
	if start_idx == -1:
		return false

	var visited: PackedByteArray = PackedByteArray()
	visited.resize(total)
	visited.fill(0)

	var queue: PackedInt32Array = PackedInt32Array()
	queue.resize(playable_count)
	var head: int = 0
	var tail: int = 0

	visited[start_idx] = 1
	queue[tail] = start_idx
	tail += 1

	while head < tail:
		var cur: int = queue[head]
		head += 1
		var x: int = cur % width
		@warning_ignore("integer_division")
		var y: int = cur / width

		if x > 0:
			var left_idx: int = cur - 1
			if visited[left_idx] == 0 and cells[left_idx] == LevelData.CELL_EMPTY:
				visited[left_idx] = 1
				queue[tail] = left_idx
				tail += 1
		if x + 1 < width:
			var right_idx: int = cur + 1
			if visited[right_idx] == 0 and cells[right_idx] == LevelData.CELL_EMPTY:
				visited[right_idx] = 1
				queue[tail] = right_idx
				tail += 1
		if y > 0:
			var up_idx: int = cur - width
			if visited[up_idx] == 0 and cells[up_idx] == LevelData.CELL_EMPTY:
				visited[up_idx] = 1
				queue[tail] = up_idx
				tail += 1
		if y + 1 < height:
			var down_idx: int = cur + width
			if visited[down_idx] == 0 and cells[down_idx] == LevelData.CELL_EMPTY:
				visited[down_idx] = 1
				queue[tail] = down_idx
				tail += 1

	return tail == playable_count


static func _has_adjacent_obstacle(
	cells: PackedByteArray,
	width: int,
	height: int,
	x: int,
	y: int
) -> bool:
	var idx: int = y * width + x
	if x > 0 and cells[idx - 1] == LevelData.CELL_OBSTACLE:
		return true
	if x + 1 < width and cells[idx + 1] == LevelData.CELL_OBSTACLE:
		return true
	if y > 0 and cells[idx - width] == LevelData.CELL_OBSTACLE:
		return true
	if y + 1 < height and cells[idx + width] == LevelData.CELL_OBSTACLE:
		return true
	return false


static func _creates_isolated_playable(
	cells: PackedByteArray,
	width: int,
	height: int,
	x: int,
	y: int
) -> bool:
	var idx: int = y * width + x
	if x > 0 and cells[idx - 1] == LevelData.CELL_EMPTY:
		if not _has_playable_neighbour(cells, width, height, x - 1, y):
			return true
	if x + 1 < width and cells[idx + 1] == LevelData.CELL_EMPTY:
		if not _has_playable_neighbour(cells, width, height, x + 1, y):
			return true
	if y > 0 and cells[idx - width] == LevelData.CELL_EMPTY:
		if not _has_playable_neighbour(cells, width, height, x, y - 1):
			return true
	if y + 1 < height and cells[idx + width] == LevelData.CELL_EMPTY:
		if not _has_playable_neighbour(cells, width, height, x, y + 1):
			return true
	return false


static func _has_playable_neighbour(
	cells: PackedByteArray,
	width: int,
	height: int,
	x: int,
	y: int
) -> bool:
	var idx: int = y * width + x
	if x > 0 and cells[idx - 1] == LevelData.CELL_EMPTY:
		return true
	if x + 1 < width and cells[idx + 1] == LevelData.CELL_EMPTY:
		return true
	if y > 0 and cells[idx - width] == LevelData.CELL_EMPTY:
		return true
	if y + 1 < height and cells[idx + width] == LevelData.CELL_EMPTY:
		return true
	return false
