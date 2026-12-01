extends SceneTree

const UndoStackScript = preload("res://scripts/core/undo_stack.gd")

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
	_test_board_state_add_and_remove_blankets()
	_test_undo_place_and_empty()
	_test_undo_overlap_replace()
	_test_undo_remove()
	_test_undo_clear_and_empty_clear()
	_test_multi_step_reverse_order_to_empty()
	_test_changed_signal_and_reset()
	_finish()


func _make_level() -> LevelData:
	return LevelData.from_dict({
		"id": "undo_test_board",
		"width": 5,
		"height": 4,
		"tier": 1,
		"rows": [
			".....",
			".....",
			".....",
			".....",
		],
		"cats": [
			{"x": 0, "y": 0, "n": 10},
			{"x": 4, "y": 3, "n": 10},
		],
	})


func _test_board_state_add_and_remove_blankets() -> void:
	var state: BoardState = BoardState.new(_make_level())
	var state_emits: Array[int] = [0]
	state.changed.connect(func() -> void: state_emits[0] += 1)

	var b1: Blanket = Blanket.new(Rect2i(0, 0, 2, 1), 4, false)
	var b2: Blanket = Blanket.new(Rect2i(1, 0, 2, 1), 5, true) # overlaps b1, fixed=true
	var add_list: Array[Blanket] = [b1, b2]
	state.add_blankets(add_list)

	_check(
		state.blankets.size() == 2
		and state.blankets[0] == b1
		and state.blankets[1] == b2
		and state.blankets[0].color_index == 4
		and state.blankets[1].color_index == 5,
		"add_blankets appends exact Blanket objects with same colors and no overlap resolution"
	)
	_check(state_emits[0] == 1, "add_blankets emits BoardState.changed exactly once")

	var absent: Blanket = Blanket.new(Rect2i(4, 3, 1, 1), 2, false)
	var rem_list: Array[Blanket] = [b2, absent]
	state.remove_blankets(rem_list)

	_check(
		state.blankets.size() == 1 and state.blankets[0] == b1,
		"remove_blankets removes present objects (including fixed ones) and ignores absent ones"
	)
	_check(state_emits[0] == 2, "remove_blankets emits BoardState.changed exactly once")

	var empty_list: Array[Blanket] = []
	state.add_blankets(empty_list)
	state.remove_blankets(empty_list)
	_check(
		state.blankets.size() == 1 and state_emits[0] == 2,
		"add_blankets and remove_blankets handle empty lists safely without spurious signals"
	)


func _test_undo_place_and_empty() -> void:
	var state: BoardState = BoardState.new(_make_level())
	var undo: UndoStackScript = UndoStackScript.new(state)
	var undo_emits: Array[int] = [0]
	undo.changed.connect(func() -> void: undo_emits[0] += 1)

	_check(
		not undo.can_undo() and undo.size() == 0,
		"Fresh UndoStack starts empty with can_undo() == false and size() == 0"
	)
	_check(
		not undo.undo() and undo_emits[0] == 0,
		"undo() on empty stack returns false without emitting changed"
	)

	var removed: Array[Blanket] = state.place(Rect2i(0, 0, 2, 2))
	var placed: Blanket = state.blanket_at(Vector2i(0, 0))
	undo.record_place(placed, removed)
	_check(
		undo.can_undo() and undo.size() == 1 and undo_emits[0] == 1,
		"record_place pushes entry, sets can_undo() == true, and emits changed"
	)

	var undone: bool = undo.undo()
	_check(
		undone
		and state.blankets.is_empty()
		and not undo.can_undo()
		and undo.size() == 0
		and undo_emits[0] == 2,
		"undo() of place removes placed blanket, empties stack, and emits changed"
	)
	_check(
		not undo.undo() and undo_emits[0] == 2,
		"Second undo() after emptying stack returns false without emitting changed"
	)


func _test_undo_overlap_replace() -> void:
	var state: BoardState = BoardState.new(_make_level())
	var undo: UndoStackScript = UndoStackScript.new(state)

	# Seed two blankets with explicit non-default colors (4 and 5) plus an untouched neighbor
	var b1: Blanket = Blanket.new(Rect2i(0, 0, 2, 1), 4, false)
	var b2: Blanket = Blanket.new(Rect2i(0, 1, 2, 1), 5, false)
	var seed_list: Array[Blanket] = [b1, b2]
	state.add_blankets(seed_list)
	state.place(Rect2i(3, 0, 2, 2))
	var b_aside: Blanket = state.blanket_at(Vector2i(3, 0))

	# Overlap-replace both b1 and b2 with a single 2x2 blanket
	var replaced: Array[Blanket] = state.place(Rect2i(0, 0, 2, 2))
	var overlap_b: Blanket = state.blanket_at(Vector2i(0, 0))
	_check(
		replaced.size() == 2 and replaced.has(b1) and replaced.has(b2) and overlap_b != null,
		"Overlapping place() replaces both b1 and b2 with new blanket"
	)

	undo.record_place(overlap_b, replaced)
	# Mutate caller's array to confirm UndoStack stored its own copy
	replaced.clear()

	var undone: bool = undo.undo()
	_check(undone, "undo() of overlap-replace returns true")
	_check(
		not state.blankets.has(overlap_b) and state.blankets.size() == 3,
		"undo() removes the overlapping blanket and restores board blanket count"
	)
	_check(
		state.blanket_at(Vector2i(0, 0)) == b1
		and state.blanket_at(Vector2i(0, 0)).color_index == 4
		and state.blanket_at(Vector2i(0, 1)) == b2
		and state.blanket_at(Vector2i(0, 1)).color_index == 5,
		"undo() of overlap-replace restores exact replaced Blanket objects and their color_index values"
	)
	_check(
		state.blanket_at(Vector2i(3, 0)) == b_aside,
		"undo() of overlap-replace leaves unrelated blankets untouched"
	)

	# Also verify re-placing at the exact same spot (color flips 0 -> 1) restores original object & color
	var state2: BoardState = BoardState.new(_make_level())
	var undo2: UndoStackScript = UndoStackScript.new(state2)
	state2.place(Rect2i(0, 0, 2, 2))
	var orig_b: Blanket = state2.blanket_at(Vector2i(0, 0))
	var orig_color: int = orig_b.color_index

	var rep2: Array[Blanket] = state2.place(Rect2i(0, 0, 2, 2))
	var new_b: Blanket = state2.blanket_at(Vector2i(0, 0))
	_check(
		new_b != orig_b and new_b.color_index != orig_color,
		"Re-placing at same rect produces a distinct Blanket with a different color_index"
	)
	undo2.record_place(new_b, rep2)
	_check(
		undo2.undo()
		and state2.blanket_at(Vector2i(0, 0)) == orig_b
		and state2.blanket_at(Vector2i(0, 0)).color_index == orig_color,
		"Undoing same-rect replace restores exact original Blanket object and original color_index"
	)


func _test_undo_remove() -> void:
	var state: BoardState = BoardState.new(_make_level())
	var undo: UndoStackScript = UndoStackScript.new(state)

	state.place(Rect2i(1, 1, 2, 2))
	var target: Blanket = state.blanket_at(Vector2i(1, 1))
	var orig_color: int = target.color_index

	state.remove(target)
	undo.record_remove(target)
	_check(
		state.blanket_at(Vector2i(1, 1)) == null and undo.size() == 1,
		"Removing blanket clears it from BoardState and records remove action"
	)

	_check(
		undo.undo()
		and state.blanket_at(Vector2i(1, 1)) == target
		and state.blanket_at(Vector2i(1, 1)).color_index == orig_color
		and undo.size() == 0,
		"undo() of remove restores exact Blanket object and color_index"
	)


func _test_undo_clear_and_empty_clear() -> void:
	var state: BoardState = BoardState.new(_make_level())
	var undo: UndoStackScript = UndoStackScript.new(state)
	var emits: Array[int] = [0]
	undo.changed.connect(func() -> void: emits[0] += 1)

	# Clear on empty board must NOT be recorded and must NOT emit changed
	var empty_before: Array = state.blankets.duplicate()
	state.clear()
	undo.record_clear(empty_before)
	_check(
		undo.size() == 0 and not undo.can_undo() and emits[0] == 0,
		"Clear of empty board is not recorded and does not emit changed"
	)

	undo.record_clear([])
	_check(
		undo.size() == 0 and not undo.can_undo() and emits[0] == 0,
		"record_clear([]) with empty array literal is not recorded"
	)

	# Place 3 blankets, record their exact references & colors, then clear
	state.place(Rect2i(0, 0, 2, 1))
	state.place(Rect2i(2, 0, 2, 1))
	state.place(Rect2i(0, 2, 3, 2))
	var b1: Blanket = state.blanket_at(Vector2i(0, 0))
	var b2: Blanket = state.blanket_at(Vector2i(2, 0))
	var b3: Blanket = state.blanket_at(Vector2i(0, 2))
	var c1: int = b1.color_index
	var c2: int = b2.color_index
	var c3: int = b3.color_index

	var snapshot: Array = state.blankets.duplicate()
	state.clear()
	undo.record_clear(snapshot)
	snapshot.clear()

	_check(
		state.blankets.is_empty() and undo.size() == 1 and undo.can_undo() and emits[0] == 1,
		"Clear of non-empty board is recorded and emits changed"
	)

	_check(undo.undo(), "undo() of clear returns true")
	_check(
		state.blankets.size() == 3
		and state.blanket_at(Vector2i(0, 0)) == b1 and b1.color_index == c1
		and state.blanket_at(Vector2i(2, 0)) == b2 and b2.color_index == c2
		and state.blanket_at(Vector2i(0, 2)) == b3 and b3.color_index == c3
		and undo.size() == 0
		and emits[0] == 2,
		"undo() of clear restores all cleared Blanket objects and their exact colors"
	)


func _test_multi_step_reverse_order_to_empty() -> void:
	var state: BoardState = BoardState.new(_make_level())
	var undo: UndoStackScript = UndoStackScript.new(state)

	# Action 1: place b1
	var rem1: Array[Blanket] = state.place(Rect2i(0, 0, 2, 1))
	var b1: Blanket = state.blanket_at(Vector2i(0, 0))
	var c1: int = b1.color_index
	undo.record_place(b1, rem1)

	# Action 2: place b2
	var rem2: Array[Blanket] = state.place(Rect2i(0, 1, 2, 1))
	var b2: Blanket = state.blanket_at(Vector2i(0, 1))
	var c2: int = b2.color_index
	undo.record_place(b2, rem2)

	# Action 3: place b3
	var rem3: Array[Blanket] = state.place(Rect2i(2, 0, 2, 2))
	var b3: Blanket = state.blanket_at(Vector2i(2, 0))
	var c3: int = b3.color_index
	undo.record_place(b3, rem3)

	# Action 4: overlap-replace b1 & b2 with b4
	var rem4: Array[Blanket] = state.place(Rect2i(0, 0, 2, 2))
	var b4: Blanket = state.blanket_at(Vector2i(0, 0))
	var c4: int = b4.color_index
	undo.record_place(b4, rem4)

	# Action 5: remove b3
	state.remove(b3)
	undo.record_remove(b3)

	# Action 6: place b5
	var rem6: Array[Blanket] = state.place(Rect2i(2, 2, 2, 1))
	var b5: Blanket = state.blanket_at(Vector2i(2, 2))
	var c5: int = b5.color_index
	undo.record_place(b5, rem6)

	# Action 7: clear remaining blankets (b4, b5)
	var cleared_before: Array = state.blankets.duplicate()
	state.clear()
	undo.record_clear(cleared_before)

	_check(
		undo.size() == 7 and state.blankets.is_empty(),
		"7 mixed actions recorded cleanly; board is empty after final clear"
	)

	# Undo 7 (clear) -> {b4, b5}
	_check(
		undo.undo()
		and undo.size() == 6
		and state.blankets.size() == 2
		and state.blankets.has(b4) and b4.color_index == c4
		and state.blankets.has(b5) and b5.color_index == c5,
		"Reverse undo step 1/7 restores {b4, b5} after clear"
	)

	# Undo 6 (place b5) -> {b4}
	_check(
		undo.undo()
		and undo.size() == 5
		and state.blankets.size() == 1
		and state.blankets.has(b4) and b4.color_index == c4,
		"Reverse undo step 2/7 removes b5 leaving {b4}"
	)

	# Undo 5 (remove b3) -> {b4, b3}
	_check(
		undo.undo()
		and undo.size() == 4
		and state.blankets.size() == 2
		and state.blankets.has(b4)
		and state.blankets.has(b3) and b3.color_index == c3,
		"Reverse undo step 3/7 restores removed b3 leaving {b4, b3}"
	)

	# Undo 4 (overlap-replace b1, b2 with b4) -> {b1, b2, b3}
	_check(
		undo.undo()
		and undo.size() == 3
		and state.blankets.size() == 3
		and not state.blankets.has(b4)
		and state.blankets.has(b1) and b1.color_index == c1
		and state.blankets.has(b2) and b2.color_index == c2
		and state.blankets.has(b3) and b3.color_index == c3,
		"Reverse undo step 4/7 removes b4 and restores exact {b1, b2} alongside b3"
	)

	# Undo 3 (place b3) -> {b1, b2}
	_check(
		undo.undo()
		and undo.size() == 2
		and state.blankets.size() == 2
		and state.blankets.has(b1)
		and state.blankets.has(b2),
		"Reverse undo step 5/7 removes b3 leaving {b1, b2}"
	)

	# Undo 2 (place b2) -> {b1}
	_check(
		undo.undo()
		and undo.size() == 1
		and state.blankets.size() == 1
		and state.blankets.has(b1) and b1.color_index == c1,
		"Reverse undo step 6/7 removes b2 leaving {b1}"
	)

	# Undo 1 (place b1) -> empty
	_check(
		undo.undo()
		and undo.size() == 0
		and not undo.can_undo()
		and state.blankets.is_empty(),
		"Reverse undo step 7/7 removes b1 returning board cleanly to empty"
	)

	# Extra undo -> false
	_check(
		not undo.undo() and state.blankets.is_empty(),
		"Undo after reaching empty returns false"
	)


func _test_changed_signal_and_reset() -> void:
	var state: BoardState = BoardState.new(_make_level())
	var undo: UndoStackScript = UndoStackScript.new(state)
	var emits: Array[int] = [0]
	undo.changed.connect(func() -> void: emits[0] += 1)

	var rem1: Array[Blanket] = state.place(Rect2i(0, 0, 2, 1))
	var b1: Blanket = state.blanket_at(Vector2i(0, 0))
	undo.record_place(b1, rem1)
	_check(emits[0] == 1, "changed signal fires on record_place")

	state.remove(b1)
	undo.record_remove(b1)
	_check(emits[0] == 2, "changed signal fires on record_remove")

	var rem2: Array[Blanket] = state.place(Rect2i(1, 1, 2, 2))
	var b2: Blanket = state.blanket_at(Vector2i(1, 1))
	undo.record_place(b2, rem2)
	_check(emits[0] == 3, "changed signal fires on second record_place")

	undo.record_clear([])
	_check(emits[0] == 3, "changed signal does not fire on empty record_clear")

	var before_clear: Array = state.blankets.duplicate()
	state.clear()
	undo.record_clear(before_clear)
	_check(emits[0] == 4, "changed signal fires on non-empty record_clear")

	undo.undo()
	_check(emits[0] == 5 and undo.size() == 3 and state.blankets.size() == 1, "changed signal fires on undo")

	undo.reset()
	_check(
		emits[0] == 6
		and undo.size() == 0
		and not undo.can_undo()
		and state.blankets.size() == 1,
		"reset() forgets history, sets size() == 0 and can_undo() == false, emits changed, and leaves board intact"
	)
	_check(
		not undo.undo() and emits[0] == 6,
		"undo() after reset() returns false without emitting changed"
	)


func _check(condition: bool, label: String) -> void:
	if condition:
		_passed += 1
		print("PASS: %s" % label)
	else:
		_failed += 1
		print("FAIL: %s" % label)


func _finish() -> void:
	print("Undo tests finished: %d passed, %d failed" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)
