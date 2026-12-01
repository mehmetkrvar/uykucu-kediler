extends SceneTree

const BoardLayoutScript = preload("res://scripts/board/board_layout.gd")

var _passed: int = 0
var _failed: int = 0
var _ran: bool = false


func _process(_delta: float) -> bool:
	if _ran:
		return false
	_ran = true
	_run_tests()
	return false


func _run_tests() -> void:
	# 1) fit respects MAX_CELL_PX and centers a small grid inside available rect
	var avail_large: Rect2 = Rect2(Vector2(20.0, 40.0), Vector2(600.0, 800.0))
	var small_layout: BoardLayoutScript = BoardLayoutScript.fit(Vector2i(3, 3), avail_large)
	_check(
		is_equal_approx(small_layout.cell_size, BoardLayoutScript.MAX_CELL_PX),
		"fit caps cell_size at MAX_CELL_PX (128.0) for 3x3 in 600x800"
	)
	_check(not small_layout.needs_magnifier, "needs_magnifier is false when cell_size == MAX_CELL_PX")

	var small_board: Rect2 = small_layout.board_rect()
	var expected_small_size: Vector2 = Vector2(3.0 * BoardLayoutScript.MAX_CELL_PX, 3.0 * BoardLayoutScript.MAX_CELL_PX)
	_check(
		small_board.size.is_equal_approx(expected_small_size),
		"board_rect size equals grid_size * cell_size"
	)
	_check(
		small_board.get_center().is_equal_approx(avail_large.get_center()),
		"fit centers the 3x3 grid inside an offset available Rect2"
	)

	# 2) fit centers a rectangular grid constrained by width or height
	var avail_6x6: Rect2 = Rect2(Vector2(12.0, 12.0), Vector2(696.0, 900.0))
	var layout_6x6: BoardLayoutScript = BoardLayoutScript.fit(Vector2i(6, 6), avail_6x6)
	_check(
		is_equal_approx(layout_6x6.cell_size, 116.0),
		"6x6 in 696x900 yields cell_size 116.0"
	)
	_check(not layout_6x6.needs_magnifier, "6x6 in 696x900 does not need magnifier")
	_check(
		layout_6x6.board_rect().get_center().is_equal_approx(avail_6x6.get_center()),
		"6x6 grid is centered in 696x900 rect"
	)

	# 3) needs_magnifier is true for 12x16 in a 696x900 rect
	var avail_dense: Rect2 = Rect2(Vector2.ZERO, Vector2(696.0, 900.0))
	var dense_layout: BoardLayoutScript = BoardLayoutScript.fit(Vector2i(12, 16), avail_dense)
	_check(
		is_equal_approx(dense_layout.cell_size, 56.25),
		"12x16 in 696x900 yields cell_size 56.25 (900 / 16)"
	)
	_check(
		dense_layout.cell_size < BoardLayoutScript.MIN_CELL_PX and dense_layout.needs_magnifier,
		"needs_magnifier is true for 12x16 in 696x900"
	)
	_check(
		dense_layout.board_rect().get_center().is_equal_approx(avail_dense.get_center()),
		"12x16 grid is centered in 696x900 rect"
	)

	# Boundary check: cell_size == MIN_CELL_PX => needs_magnifier is false
	var exact_min_avail: Rect2 = Rect2(Vector2.ZERO, Vector2(680.0, 680.0))
	var exact_min_layout: BoardLayoutScript = BoardLayoutScript.fit(Vector2i(10, 10), exact_min_avail)
	_check(
		is_equal_approx(exact_min_layout.cell_size, BoardLayoutScript.MIN_CELL_PX) and not exact_min_layout.needs_magnifier,
		"needs_magnifier is false when cell_size equals MIN_CELL_PX exactly"
	)

	# 4) local_to_cell / cell_rect round trip across every cell + rect_to_local
	var round_trip_ok: bool = true
	for y: int in range(layout_6x6.grid_size.y):
		for x: int in range(layout_6x6.grid_size.x):
			var c: Vector2i = Vector2i(x, y)
			var r: Rect2 = layout_6x6.cell_rect(c)
			var back_center: Vector2i = layout_6x6.local_to_cell(r.get_center())
			var back_tl: Vector2i = layout_6x6.local_to_cell(r.position + Vector2(1.0, 1.0))
			var back_br: Vector2i = layout_6x6.local_to_cell(r.end - Vector2(1.0, 1.0))
			if back_center != c or back_tl != c or back_br != c:
				round_trip_ok = false
	_check(round_trip_ok, "local_to_cell(cell_rect(c)) round trip holds for all 6x6 cells")

	# Out-of-bounds points map to out-of-bounds cell indices (including negative)
	var before_origin: Vector2i = layout_6x6.local_to_cell(layout_6x6.origin - Vector2(1.0, 1.0))
	var after_end: Vector2i = layout_6x6.local_to_cell(layout_6x6.board_rect().end + Vector2(1.0, 1.0))
	_check(before_origin == Vector2i(-1, -1), "local_to_cell just before origin returns (-1, -1)")
	_check(after_end == Vector2i(6, 6), "local_to_cell just past board end returns (6, 6)")

	# rect_to_local check
	var sub_grid: Rect2i = Rect2i(Vector2i(1, 2), Vector2i(3, 2))
	var sub_local: Rect2 = layout_6x6.rect_to_local(sub_grid)
	var tl_cell: Rect2 = layout_6x6.cell_rect(Vector2i(1, 2))
	var br_cell: Rect2 = layout_6x6.cell_rect(Vector2i(3, 3))
	_check(
		sub_local.position.is_equal_approx(tl_cell.position) and sub_local.end.is_equal_approx(br_cell.end),
		"rect_to_local spans exact top-left to bottom-right cell bounds"
	)

	# 5) clamp_cell checks
	_check(layout_6x6.clamp_cell(Vector2i(-3, -1)) == Vector2i(0, 0), "clamp_cell clamps negative coords to (0, 0)")
	_check(layout_6x6.clamp_cell(Vector2i(9, 12)) == Vector2i(5, 5), "clamp_cell clamps overflow coords to (w-1, h-1)")
	_check(layout_6x6.clamp_cell(Vector2i(2, 4)) == Vector2i(2, 4), "clamp_cell preserves in-bounds coords")
	_check(layout_6x6.clamp_cell(Vector2i(-1, 8)) == Vector2i(0, 5), "clamp_cell clamps mixed axes independently")

	print("Layout tests finished: %d passed, %d failed" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _check(condition: bool, label: String) -> void:
	if condition:
		_passed += 1
		print("PASS: %s" % label)
	else:
		_failed += 1
		print("FAIL: %s" % label)
