extends Control

## Standalone visual preview scene for Day 2/3/4 BoardView, CatView, and AreaBadge verification.
## Builds a 6x6 LevelData showcasing Day 4 feedback visuals:
## - sleeping cats under OK blankets (breathing + "z"),
## - one NO_CAT desaturated grey blanket with "?",
## - one MULTI_CAT blanket (3 px warning border) with two RESTLESS ear-flicking cats,
## - one WRONG_AREA cat (eyes open, pill badge_text "3/4"),
## - plus the Day 3 CORRECT 4/4 drag preview, AreaBadge, and look_up()/yawn() reactions.
## Pass user arg "night" to force Palette night mode.

const SafeAreaContainerScript = preload("res://scripts/ui/safe_area_container.gd")
const BoardViewScript = preload("res://scripts/board/board_view.gd")
const CatViewScript = preload("res://scripts/board/cat_view.gd")
const AreaBadgeScript = preload("res://scripts/board/area_badge.gd")
const LevelDataScript = preload("res://scripts/core/level_data.gd")
const CatDataScript = preload("res://scripts/core/cat_data.gd")
const BoardStateScript = preload("res://scripts/core/board_state.gd")
const DragLogicScript = preload("res://scripts/core/drag_logic.gd")
const RuleCheckerScript = preload("res://scripts/core/rule_checker.gd")

const REACTION_INITIAL_DELAY_SEC: float = 0.72
const REACTION_REPEAT_SEC: float = 1.15

var board_view: BoardViewScript = null
var area_badge: AreaBadgeScript = null

var _background: ColorRect = null
var _title_label: Label = null
var _reaction_timer: Timer = null
var _reaction_started: bool = false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_apply_cmdline_night_arg()
	_build_ui()
	_populate_preview_board()
	_setup_reaction_timer()
	_connect_palette()
	_apply_palette()
	_position_area_badge.call_deferred()


func _exit_tree() -> void:
	var palette_node: Node = get_node_or_null("/root/Palette")
	if palette_node != null and palette_node.has_signal("theme_changed"):
		if palette_node.theme_changed.is_connected(_on_theme_changed):
			palette_node.theme_changed.disconnect(_on_theme_changed)


func _apply_cmdline_night_arg() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.has("night") or args.has("--night"):
		var palette_node: Node = get_node_or_null("/root/Palette")
		if palette_node != null and palette_node.has_method("set_night_mode"):
			palette_node.call("set_night_mode", 1) # Palette.NightMode.ON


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

	var board_holder: Control = Control.new()
	board_holder.name = "BoardHolder"
	board_holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	board_holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(board_holder)

	board_view = BoardViewScript.new()
	board_view.name = "BoardView"
	board_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board_view.layout_changed.connect(_position_area_badge)
	board_holder.add_child(board_view)

	var overlay: Control = Control.new()
	overlay.name = "Overlay"
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	board_holder.add_child(overlay)

	area_badge = AreaBadgeScript.new()
	area_badge.name = "AreaBadge"
	overlay.add_child(area_badge)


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
			{"x": 3, "y": 1, "n": 4, "kind": "normal"},
			{"x": 2, "y": 3, "n": 4, "kind": "normal"},
			{"x": 0, "y": 4, "n": 4, "kind": "normal"},
			{"x": 5, "y": 3, "n": 4, "kind": "normal"},
			{"x": 2, "y": 5, "n": 6, "kind": "normal"},
			{"x": 5, "y": 5, "n": 4, "kind": "mystery"},
		],
	}

	var level: LevelDataScript = LevelDataScript.from_dict(level_dict)
	var state: BoardStateScript = BoardStateScript.new(level)

	# OK blankets (two sleeping cats at (4,0) and (0,0)), NO_CAT empty blanket at (0,2),
	# MULTI_CAT blanket at (0,3)-(2,4) covering two RESTLESS cats, and WRONG_AREA blanket
	# at (2,1)-(4,1) giving the cat at (3,1) a "3/4" pill badge.
	state.place(Rect2i(Vector2i(2, 0), Vector2i(4, 1)))
	state.place(Rect2i(Vector2i(0, 0), Vector2i(2, 2)))
	state.place(Rect2i(Vector2i(0, 2), Vector2i(2, 1)))
	state.place(Rect2i(Vector2i(0, 3), Vector2i(3, 2)))
	state.place(Rect2i(Vector2i(2, 1), Vector2i(3, 1)))

	board_view.set_board(state)

	for cat_data: CatDataScript in level.cats:
		var cv: CatViewScript = board_view.cat_view_at(cat_data.pos)
		if cv == null:
			continue
		var mood: int = RuleCheckerScript.cat_mood(state, cat_data)
		match mood:
			RuleCheckerScript.CatMood.SLEEPING:
				cv.set_state(CatViewScript.State.SLEEPING)
			RuleCheckerScript.CatMood.RESTLESS:
				cv.set_state(CatViewScript.State.RESTLESS)
			_:
				cv.set_state(CatViewScript.State.WAITING)
		cv.badge_text = RuleCheckerScript.cat_badge_text(state, cat_data)

	# Show a CORRECT 4/4 preview rect covering the n=4 cat at (5, 3).
	board_view.preview_rect = Rect2i(Vector2i(4, 3), Vector2i(2, 2))
	board_view.preview_status = DragLogicScript.Status.CORRECT


func _position_area_badge() -> void:
	if board_view == null or area_badge == null or board_view.layout == null:
		return
	if board_view.layout.cell_size <= 0.0:
		return
	# Anchor finger at the bottom-left cell of the 4/4 preview rect so the pill floats
	# cleanly above it inside the preview area without obscuring the yawning cat at (5, 3).
	var finger_local: Vector2 = board_view.cell_center_local(Vector2i(4, 4))
	area_badge.show_at(finger_local, "4/4", true)


func _setup_reaction_timer() -> void:
	_reaction_timer = Timer.new()
	_reaction_timer.name = "ReactionTimer"
	_reaction_timer.one_shot = true
	_reaction_timer.timeout.connect(_on_reaction_timer_timeout)
	add_child(_reaction_timer)
	_reaction_timer.start(REACTION_INITIAL_DELAY_SEC)


func _on_reaction_timer_timeout() -> void:
	_trigger_cat_reactions()
	if not _reaction_started:
		_reaction_started = true
		_reaction_timer.one_shot = false
		_reaction_timer.wait_time = REACTION_REPEAT_SEC
		_reaction_timer.start()


func _trigger_cat_reactions() -> void:
	if board_view == null:
		return
	var yawn_cat: CatViewScript = board_view.cat_view_at(Vector2i(5, 3))
	if yawn_cat != null:
		yawn_cat.yawn()
	var look_cat: CatViewScript = board_view.cat_view_at(Vector2i(2, 5))
	if look_cat != null:
		look_cat.look_up()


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
