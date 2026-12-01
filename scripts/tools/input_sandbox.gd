extends Control

## Manual touch-input sandbox scene for Day 3 verification.
## Loads handmade level 4 into a BoardView with a sibling BoardInput overlay
## inside a safe-area margin container and logs blanket placement/removal events.

const BoardInputScript = preload("res://scripts/board/board_input.gd")

var board_view: BoardView = null
var board_input: BoardInputScript = null
var _background: ColorRect = null


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_ui()
	_load_sandbox_level()
	_connect_palette()
	_apply_palette()


func _exit_tree() -> void:
	var palette_node: Node = get_node_or_null("/root/Palette")
	if palette_node != null and palette_node.has_signal("theme_changed"):
		if palette_node.theme_changed.is_connected(_on_theme_changed):
			palette_node.theme_changed.disconnect(_on_theme_changed)


func _build_ui() -> void:
	_background = ColorRect.new()
	_background.name = "Background"
	_background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_background)

	var margin: SafeAreaContainer = SafeAreaContainer.new()
	margin.name = "SafeAreaContainer"
	add_child(margin)

	board_view = BoardView.new()
	board_view.name = "BoardView"
	board_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board_view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	board_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	margin.add_child(board_view)

	board_input = BoardInputScript.new()
	board_input.name = "BoardInput"
	board_input.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	board_input.size_flags_vertical = Control.SIZE_EXPAND_FILL
	margin.add_child(board_input)


func _load_sandbox_level() -> void:
	var level: LevelData = LevelRepository.load_level(4)
	if level == null:
		push_error("InputSandbox: failed to load level 4")
		return
	var state: BoardState = BoardState.new(level)
	board_view.set_board(state)
	board_input.setup(board_view)
	board_input.blanket_placed.connect(_on_blanket_placed)
	board_input.blanket_removed.connect(_on_blanket_removed)


func _on_blanket_placed(blanket: Blanket, removed: Array) -> void:
	print(
		"blanket_placed: rect=%s color=%d removed=%d"
		% [str(blanket.rect), blanket.color_index, removed.size()]
	)


func _on_blanket_removed(blanket: Blanket) -> void:
	print(
		"blanket_removed: rect=%s color=%d"
		% [str(blanket.rect), blanket.color_index]
	)


func _connect_palette() -> void:
	var palette_node: Node = get_node_or_null("/root/Palette")
	if palette_node != null and palette_node.has_signal("theme_changed"):
		if not palette_node.theme_changed.is_connected(_on_theme_changed):
			palette_node.theme_changed.connect(_on_theme_changed)


func _on_theme_changed(_is_night: bool) -> void:
	_apply_palette()


func _apply_palette() -> void:
	var palette_node: Node = get_node_or_null("/root/Palette")
	if palette_node != null and palette_node.has_method("color"):
		_background.color = palette_node.call("color", "bg") as Color
	else:
		_background.color = Color("#FFF6EC")
