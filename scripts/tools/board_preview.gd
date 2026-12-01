extends Control

## Standalone visual preview scene for Day 2 BoardView & CatView verification.
## Builds a 6x6 LevelData with 2 obstacles, 7 cats across multiple kinds,
## 3 placed blankets via BoardState.place(), SLEEPING and RESTLESS cat states,
## and an invalid drag preview_rect.

const SafeAreaContainerScript = preload("res://scripts/ui/safe_area_container.gd")
const BoardViewScript = preload("res://scripts/board/board_view.gd")
const CatViewScript = preload("res://scripts/board/cat_view.gd")
const LevelDataScript = preload("res://scripts/core/level_data.gd")
const BoardStateScript = preload("res://scripts/core/board_state.gd")

var board_view: BoardViewScript = null
var _background: ColorRect = null
var _title_label: Label = null


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_ui()
	_populate_preview_board()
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

	var safe_area: SafeAreaContainerScript = SafeAreaContainerScript.new()
	safe_area.name = "SafeAreaContainer"
	add_child(safe_area)

	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.name = "Layout"
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_theme_constant_override("separation", 16)
	safe_area.add_child(vbox)

	_title_label = Label.new()
	_title_label.name = "TitleLabel"
	_title_label.text = tr("TITLE")
	_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title_label.add_theme_font_size_override("font_size", 36)
	vbox.add_child(_title_label)

	board_view = BoardViewScript.new()
	board_view.name = "BoardView"
	board_view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	board_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(board_view)


func _populate_preview_board() -> void:
	var level_dict: Dictionary = {
		"id": "board_preview_6x6",
		"width": 6,
		"height": 6,
		"tier": 1,
		"rows": [
			"......",
			".....#",
			"......",
			"......",
			"......",
			"#.....",
		],
		"cats": [
			{"x": 0, "y": 0, "n": 4, "kind": "box"},
			{"x": 4, "y": 0, "n": 4, "kind": "long"},
			{"x": 3, "y": 1, "n": 6, "kind": "mystery"},
			{"x": 1, "y": 3, "n": 6, "kind": "normal"},
			{"x": 3, "y": 4, "n": 6, "kind": "grumpy"},
			{"x": 5, "y": 3, "n": 4, "kind": "normal"},
			{"x": 2, "y": 5, "n": 4, "kind": "normal"},
		],
	}

	var level: LevelDataScript = LevelDataScript.from_dict(level_dict)
	var state: BoardStateScript = BoardStateScript.new(level)

	# Three pairwise edge-touching blankets so BoardState assigns 3 distinct colors/patterns.
	state.place(Rect2i(Vector2i(0, 0), Vector2i(2, 2)))
	state.place(Rect2i(Vector2i(2, 0), Vector2i(4, 1)))
	state.place(Rect2i(Vector2i(2, 1), Vector2i(3, 2)))

	board_view.set_board(state)

	var sleeping_cat: CatViewScript = board_view.cat_view_at(Vector2i(0, 0))
	if sleeping_cat != null:
		sleeping_cat.set_state(CatViewScript.State.SLEEPING)

	var restless_cat: CatViewScript = board_view.cat_view_at(Vector2i(1, 3))
	if restless_cat != null:
		restless_cat.set_state(CatViewScript.State.RESTLESS)

	# Show an invalid drag preview overlapping the bottom-left obstacle and cat.
	board_view.preview_rect = Rect2i(Vector2i(0, 4), Vector2i(3, 2))
	board_view.preview_valid = false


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
		_title_label.add_theme_color_override("font_color", palette_node.call("color", "text") as Color)
	else:
		_background.color = Color("#FFF6EC")
		_title_label.add_theme_color_override("font_color", Color("#4A3B32"))
