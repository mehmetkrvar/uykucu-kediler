extends Control

## Standalone visual preview scene for Day 2/3/4 BoardView, CatView, and AreaBadge verification.
## Builds a 6x6 LevelData showcasing Day 4 feedback visuals:
## - sleeping cats under OK blankets (breathing + "z"),
## - one NO_CAT desaturated grey blanket with "?",
## - one MULTI_CAT blanket (3 px warning border) with two RESTLESS ear-flicking cats,
## - one WRONG_AREA cat (eyes open, pill badge_text "3/4"),
## - plus the Day 3 CORRECT 4/4 drag preview, AreaBadge, and look_up()/yawn() reactions.
## Pass user arg "night" to force Palette night mode.
## Pass user arg "ghost" for the Day 9 tutorial look: a TutorialCaption (TUTORIAL_1) above the board and a
## GhostHand mid play_drag over a 2x2 blanket area, driving the live preview + AreaBadge (loops).

const SafeAreaContainerScript = preload("res://scripts/ui/safe_area_container.gd")
const BoardViewScript = preload("res://scripts/board/board_view.gd")
const CatViewScript = preload("res://scripts/board/cat_view.gd")
const AreaBadgeScript = preload("res://scripts/board/area_badge.gd")
const LevelDataScript = preload("res://scripts/core/level_data.gd")
const CatDataScript = preload("res://scripts/core/cat_data.gd")
const BoardStateScript = preload("res://scripts/core/board_state.gd")
const DragLogicScript = preload("res://scripts/core/drag_logic.gd")
const RuleCheckerScript = preload("res://scripts/core/rule_checker.gd")
const GhostHandScript = preload("res://scripts/board/ghost_hand.gd")
const TutorialCaptionScript = preload("res://scripts/ui/tutorial_caption.gd")

const REACTION_INITIAL_DELAY_SEC: float = 0.72
const REACTION_REPEAT_SEC: float = 1.15
const GHOST_START_SEC: float = 0.05
const GHOST_DRAG_SEC: float = 1.6
const GHOST_PAUSE_SEC: float = 0.8
const GHOST_FROM_CELL: Vector2i = Vector2i(2, 2)
const GHOST_TO_CELL: Vector2i = Vector2i(3, 3)

var board_view: BoardViewScript = null
var area_badge: AreaBadgeScript = null
var ghost_hand: GhostHandScript = null
var caption: TutorialCaptionScript = null

var _background: ColorRect = null
var _title_label: Label = null
var _reaction_timer: Timer = null
var _reaction_started: bool = false
var _ghost_mode: bool = false
var _ghost_state: BoardStateScript = null
var _ghost_drag: DragLogicScript = null


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_apply_cmdline_night_arg()
	_ghost_mode = OS.get_cmdline_user_args().has("ghost")
	_build_ui()
	if _ghost_mode:
		_populate_ghost_board()
	else:
		_populate_preview_board()
		_setup_reaction_timer()
	_connect_palette()
	_apply_palette()
	if _ghost_mode:
		get_tree().create_timer(GHOST_START_SEC).timeout.connect(_play_ghost_demo)
	else:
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

	if _ghost_mode:
		caption = TutorialCaptionScript.new()
		caption.name = "TutorialCaption"
		caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		vbox.add_child(caption)
		caption.show_text(tr("TUTORIAL_1"))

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

	if _ghost_mode:
		ghost_hand = GhostHandScript.new()
		ghost_hand.name = "GhostHand"
		ghost_hand.on_drag_progress = _on_ghost_progress
		ghost_hand.finished.connect(_on_ghost_finished)
		overlay.add_child(ghost_hand)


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


func _populate_ghost_board() -> void:
	# Same 6x6 cats, only two cosy blankets placed so the ghost drag reads clearly.
	var level: LevelDataScript = LevelDataScript.from_dict({
		"id": "board_preview_ghost",
		"width": 6,
		"height": 6,
		"tier": 1,
		"rows": ["......", ".....#", "......", "......", "......", "#....."],
		"cats": [
			{"x": 0, "y": 0, "n": 4, "kind": "box"},
			{"x": 4, "y": 0, "n": 4, "kind": "long"},
			{"x": 3, "y": 1, "n": 4},
			{"x": 2, "y": 3, "n": 4},
			{"x": 0, "y": 4, "n": 4},
			{"x": 5, "y": 3, "n": 4},
			{"x": 2, "y": 5, "n": 6},
			{"x": 5, "y": 5, "n": 4, "kind": "mystery"},
		],
	})
	_ghost_state = BoardStateScript.new(level)
	_ghost_state.place(Rect2i(Vector2i(2, 0), Vector2i(4, 1)))
	_ghost_state.place(Rect2i(Vector2i(0, 0), Vector2i(2, 2)))
	board_view.set_board(_ghost_state)
	for cat_data: CatDataScript in level.cats:
		var cv: CatViewScript = board_view.cat_view_at(cat_data.pos)
		if cv == null:
			continue
		if RuleCheckerScript.cat_mood(_ghost_state, cat_data) == RuleCheckerScript.CatMood.SLEEPING:
			cv.set_state(CatViewScript.State.SLEEPING)
		else:
			cv.set_state(CatViewScript.State.WAITING)
	_ghost_drag = DragLogicScript.new(_ghost_state)


func _play_ghost_demo() -> void:
	if ghost_hand == null or board_view == null or board_view.layout == null:
		return
	var from_local: Vector2 = board_view.cell_center_local(GHOST_FROM_CELL)
	var to_local: Vector2 = board_view.cell_center_local(GHOST_TO_CELL)
	ghost_hand.play_drag(from_local, to_local, GHOST_DRAG_SEC)


func _on_ghost_progress(at_local: Vector2) -> void:
	if board_view == null or board_view.layout == null or _ghost_drag == null:
		return
	var cell: Vector2i = board_view.layout.local_to_cell(at_local)
	if not _ghost_drag.active:
		if not _ghost_drag.begin(cell):
			return
		var cv: CatViewScript = board_view.cat_view_at(cell)
		if cv != null:
			cv.look_up()
	elif _ghost_drag.update(cell):
		for cat_data: CatDataScript in _ghost_state.cats_in(_ghost_drag.rect()):
			var yawner: CatViewScript = board_view.cat_view_at(cat_data.pos)
			if yawner != null:
				yawner.yawn()
	board_view.preview_rect = _ghost_drag.rect()
	board_view.preview_status = _ghost_drag.status()
	area_badge.show_at(at_local, _ghost_drag.badge_text(), _ghost_drag.status() == DragLogicScript.Status.CORRECT)


func _restart_ghost_demo() -> void:
	if ghost_hand == null:
		return
	ghost_hand.stop()
	if _ghost_drag != null:
		_ghost_drag.cancel()
	_play_ghost_demo()


func _on_ghost_finished() -> void:
	if _ghost_drag != null:
		_ghost_drag.cancel()
	board_view.preview_rect = Rect2i()
	area_badge.hide_badge()
	get_tree().create_timer(GHOST_PAUSE_SEC).timeout.connect(_play_ghost_demo)


func _position_area_badge() -> void:
	if _ghost_mode:
		# The board moved/resized: restart a running demo so the paw follows the new cell positions.
		if ghost_hand != null and ghost_hand.is_busy():
			_restart_ghost_demo.call_deferred()
		return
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
