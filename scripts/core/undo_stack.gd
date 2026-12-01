class_name UndoStack
extends RefCounted

## Unlimited in-memory undo stack for BoardState actions (place, remove, clear).
## Reverts actions using exact Blanket object references and color_index values.

signal changed


class _Entry:
	extends RefCounted

	var added: Array[Blanket] = []
	var removed: Array[Blanket] = []

	func _init(p_added: Array[Blanket], p_removed: Array[Blanket]) -> void:
		added = p_added
		removed = p_removed


var state: BoardState = null
var _stack: Array[_Entry] = []


func _init(s: BoardState = null) -> void:
	state = s


func record_place(placed: Blanket, removed: Array) -> void:
	if placed == null:
		return
	var added_list: Array[Blanket] = [placed]
	var removed_list: Array[Blanket] = _to_blanket_array(removed)
	_stack.append(_Entry.new(added_list, removed_list))
	changed.emit()


func record_remove(b: Blanket) -> void:
	if b == null:
		return
	var added_list: Array[Blanket] = []
	var removed_list: Array[Blanket] = [b]
	_stack.append(_Entry.new(added_list, removed_list))
	changed.emit()


func record_clear(removed: Array) -> void:
	var removed_list: Array[Blanket] = _to_blanket_array(removed)
	if removed_list.is_empty():
		return
	var added_list: Array[Blanket] = []
	_stack.append(_Entry.new(added_list, removed_list))
	changed.emit()


func can_undo() -> bool:
	return not _stack.is_empty()


func undo() -> bool:
	if _stack.is_empty() or state == null:
		return false
	var last_idx: int = _stack.size() - 1
	var entry: _Entry = _stack[last_idx]
	_stack.remove_at(last_idx)

	if not entry.added.is_empty():
		state.remove_blankets(entry.added)
	if not entry.removed.is_empty():
		state.add_blankets(entry.removed)

	changed.emit()
	return true


func size() -> int:
	return _stack.size()


func reset() -> void:
	_stack.clear()
	changed.emit()


static func _to_blanket_array(raw: Array) -> Array[Blanket]:
	var result: Array[Blanket] = []
	for item: Variant in raw:
		if item is Blanket:
			result.append(item as Blanket)
	return result
