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
## Pass user arg "sleepfx" for the Day 10 cat animation showcase: sleeping cats with rising "z" letters,
## several cats mid-curl at staggered progress, and a cat mid wake-stretch right around t = 1.0 s (loops).
## Pass user arg "hint" for the Day 12 hint & Pamuk showcase: Pamuk next to the board saying tr("HINT_OVERLAP")
## with hint_rect and hint_cat set, one wrong blanket with the show_mistakes dotted edge, and sure_glow on.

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
const PamukViewScript = preload("res://scripts/board/pamuk_view.gd")

const REACTION_INITIAL_DELAY_SEC: float = 0.72
const REACTION_REPEAT_SEC: float = 1.15
const GHOST_START_SEC: float = 0.05
const GHOST_DRAG_SEC: float = 1.6
const GHOST_PAUSE_SEC: float = 0.8
const GHOST_FROM_CELL: Vector2i = Vector2i(2, 2)
const GHOST_TO_CELL: Vector2i = Vector2i(3, 3)

const SLEEPFX_ZZZ_WAVE_1_SEC: float = 0.35
const SLEEPFX_ZZZ_WAVE_2_SEC: float = 0.72
const SLEEPFX_CURL_DELAY_A_SEC: float = 0.70
const SLEEPFX_CURL_DELAY_B_SEC: float = 0.80
const SLEEPFX_CURL_DELAY_C_SEC: float = 0.88
const SLEEPFX_WAKE_DELAY_SEC: float = 0.82
const SLEEPFX_LOOP_RESET_SEC: float = 2.60
const SLEEPFX_SLEEPING_CELLS: Array[Vector2i] = [
	Vector2i(0, 0),
	Vector2i(4, 0),
	Vector2i(0, 4),
	Vector2i(5, 4),
]
const SLEEPFX_CURL_CELL_A: Vector2i = Vector2i(3, 1)
const SLEEPFX_CURL_CELL_B: Vector2i = Vector2i(1, 2)
const SLEEPFX_CURL_CELL_C: Vector2i = Vector2i(4, 2)
const SLEEPFX_CURL_CELLS: Array[Vector2i] = [
	SLEEPFX_CURL_CELL_A,
	SLEEPFX_CURL_CELL_B,
	SLEEPFX_CURL_CELL_C,
]
const SLEEPFX_WAKE_CELL: Vector2i = Vector2i(4, 5)
const HINT_CAT_CELL: Vector2i = Vector2i(1, 0)
const HINT_TARGET_RECT: Rect2i = Rect2i(Vector2i(0, 0), Vector2i(3, 1))

var board_view: BoardViewScript = null
var area_badge: AreaBadgeScript = null
var ghost_hand: GhostHandScript = null
var caption: TutorialCaptionScript = null
var pamuk_view: PamukViewScript = null

var _background: ColorRect = null
var _title_label: Label = null
var _reaction_timer: Timer = null
var _reaction_started: bool = false
var _ghost_mode: bool = false
var _sleepfx_mode: bool = false
var _hint_mode: bool = false
var _hint_walk_started: bool = false
var _last_pamuk_spot: Vector2 = Vector2.ZERO
var _sleepfx_cycle: int = 0
var _ghost_state: BoardStateScript = null
var _ghost_drag: DragLogicScript = null


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_apply_cmdline_night_arg()
	var user_args: PackedStringArray = OS.get_cmdline_user_args()
	_ghost_mode = user_args.has("ghost")
	_sleepfx_mode = not _ghost_mode and (user_args.has("sleepfx") or user_args.has("--sleepfx"))
	_hint_mode = not _ghost_mode and not _sleepfx_mode and (user_args.has("hint") or user_args.has("--hint"))
	_build_ui()
	if _ghost_mode:
		_populate_ghost_board()
	elif _sleepfx_mode:
		_populate_sleepfx_board()
	elif _hint_mode:
		_populate_hint_board()
	else:
		_populate_preview_board()
		_setup_reaction_timer()
	_connect_palette()
	_apply_palette()
	if _ghost_mode:
		get_tree().create_timer(GHOST_START_SEC).timeout.connect(_play_ghost_demo)
	elif _sleepfx_mode:
		area_badge.hide_badge()
		_start_sleepfx_cycle()
	elif _hint_mode:
		area_badge.hide_badge()
		_position_hint_preview.call_deferred()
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

	if _hint_mode:
		pamuk_view = PamukViewScript.new()
		pamuk_view.name = "PamukView"
		overlay.add_child(pamuk_view)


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
	if _sleepfx_mode:
		return
	if _hint_mode:
		_position_hint_preview()
		return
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


func _populate_hint_board() -> void:
	# Valid 5x5 level with solution so show_mistakes and sure_glow both compute genuinely:
	# - (3,0,2,2) placed correctly -> sleeping cat at (4,0), no mistake edge.
	# - (0,4,4,1) placed wrongly (not in solution) -> sleeping cat at (1,4) WITH show_mistakes dotted edge.
	# - sure_glow cats with 1 candidate left: (0,1) box n=4 and (4,3) normal n=4.
	# - hint_cat = (1,0), hint_rect = (0,0,3,1) with Pamuk beside the board saying tr("HINT_OVERLAP").
	var level_dict: Dictionary = {
		"id": "board_preview_hint",
		"width": 5,
		"height": 5,
		"tier": 1,
		"rows": [
			".....",
			".....",
			".....",
			".....",
			".....",
		],
		"cats": [
			{"x": 1, "y": 0, "n": 3, "kind": "normal"},
			{"x": 4, "y": 0, "n": 4, "kind": "normal"},
			{"x": 0, "y": 1, "n": 4, "kind": "box"},
			{"x": 2, "y": 3, "n": 3, "kind": "long"},
			{"x": 4, "y": 3, "n": 4, "kind": "normal"},
			{"x": 1, "y": 4, "n": 4, "kind": "normal"},
			{"x": 4, "y": 4, "n": 3, "kind": "normal"},
		],
		"solution": [
			{"x": 0, "y": 0, "w": 3, "h": 1},
			{"x": 3, "y": 0, "w": 2, "h": 2},
			{"x": 0, "y": 1, "w": 2, "h": 2},
			{"x": 2, "y": 1, "w": 1, "h": 3},
			{"x": 3, "y": 2, "w": 2, "h": 2},
			{"x": 0, "y": 3, "w": 2, "h": 2},
			{"x": 2, "y": 4, "w": 3, "h": 1},
		],
	}

	var level: LevelDataScript = LevelDataScript.from_dict(level_dict)
	var state: BoardStateScript = BoardStateScript.new(level)
	state.place(Rect2i(Vector2i(3, 0), Vector2i(2, 2)))
	state.place(Rect2i(Vector2i(0, 4), Vector2i(4, 1)))

	board_view.set_board(state)
	board_view.preview_rect = Rect2i()
	board_view.show_mistakes = true
	board_view.sure_glow = true
	board_view.hint_rect = HINT_TARGET_RECT
	board_view.hint_cat = HINT_CAT_CELL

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


func _position_hint_preview() -> void:
	if pamuk_view == null or board_view == null or board_view.layout == null:
		return
	if board_view.layout.cell_size <= 0.0:
		return
	pamuk_view.set_cell_size(board_view.layout.cell_size)
	var board_r: Rect2 = board_view.layout.board_rect()
	var cat_center: Vector2 = board_view.cell_center_local(HINT_CAT_CELL)
	var spot_x: float = clampf(cat_center.x - 18.0, board_r.position.x + 52.0, board_r.end.x - 52.0)
	var spot_y: float = board_r.position.y - pamuk_view.cat_size * 0.48
	if board_r.position.y < pamuk_view.cat_size * 1.45:
		spot_y = board_r.end.y + pamuk_view.cat_size * 0.56
	var pamuk_spot: Vector2 = Vector2(spot_x, spot_y)
	if _hint_walk_started and pamuk_spot.distance_to(_last_pamuk_spot) <= 2.0:
		return
	_hint_walk_started = true
	_last_pamuk_spot = pamuk_spot
	pamuk_view.walk_to(pamuk_spot, cat_center)
	pamuk_view.say(tr("HINT_OVERLAP"))


func _populate_sleepfx_board() -> void:
	var level_dict: Dictionary = {
		"id": "board_preview_sleepfx",
		"width": 6,
		"height": 6,
		"tier": 1,
		"rows": [
			"......",
			".....#",
			"......",
			"......",
			"......",
			"......",
		],
		"cats": [
			{"x": 0, "y": 0, "n": 4, "kind": "box"},
			{"x": 4, "y": 0, "n": 4, "kind": "long"},
			{"x": 3, "y": 1, "n": 3, "kind": "normal"},
			{"x": 1, "y": 2, "n": 4, "kind": "normal"},
			{"x": 4, "y": 2, "n": 4, "kind": "normal"},
			{"x": 0, "y": 4, "n": 4, "kind": "normal"},
			{"x": 5, "y": 4, "n": 4, "kind": "mystery"},
			{"x": 2, "y": 4, "n": 4, "kind": "normal"},
			{"x": 4, "y": 5, "n": 4, "kind": "normal"},
		],
	}

	var level: LevelDataScript = LevelDataScript.from_dict(level_dict)
	var state: BoardStateScript = BoardStateScript.new(level)

	# Cozy OK blankets over the 4 sleeping cats and 3 mid-curl cats; bottom-center cats stay uncovered
	# to show a calm awake reference next to a mid-wake-stretch cat.
	state.place(Rect2i(Vector2i(0, 0), Vector2i(2, 2)))
	state.place(Rect2i(Vector2i(2, 0), Vector2i(4, 1)))
	state.place(Rect2i(Vector2i(2, 1), Vector2i(3, 1)))
	state.place(Rect2i(Vector2i(0, 2), Vector2i(2, 2)))
	state.place(Rect2i(Vector2i(3, 2), Vector2i(2, 2)))
	state.place(Rect2i(Vector2i(0, 4), Vector2i(2, 2)))
	state.place(Rect2i(Vector2i(5, 2), Vector2i(1, 4)))

	board_view.set_board(state)
	board_view.preview_rect = Rect2i()

	for pos: Vector2i in SLEEPFX_SLEEPING_CELLS:
		var cv: CatViewScript = board_view.cat_view_at(pos)
		if cv != null:
			cv.set_state(CatViewScript.State.SLEEPING)

	var wake_cv: CatViewScript = board_view.cat_view_at(SLEEPFX_WAKE_CELL)
	if wake_cv != null:
		wake_cv.set_state(CatViewScript.State.SLEEPING)


func _start_sleepfx_cycle() -> void:
	if not is_inside_tree() or board_view == null:
		return
	_sleepfx_cycle += 1
	var cycle_id: int = _sleepfx_cycle

	# Reset mid-curl cats to awake and ensure sleeping/wake-target cats are sleeping.
	for pos: Vector2i in SLEEPFX_CURL_CELLS:
		var cv: CatViewScript = board_view.cat_view_at(pos)
		if cv != null:
			cv.set_state(CatViewScript.State.WAITING)

	for pos: Vector2i in SLEEPFX_SLEEPING_CELLS:
		var cv: CatViewScript = board_view.cat_view_at(pos)
		if cv != null:
			cv.set_state(CatViewScript.State.SLEEPING)

	var wake_cv: CatViewScript = board_view.cat_view_at(SLEEPFX_WAKE_CELL)
	if wake_cv != null:
		wake_cv.set_state(CatViewScript.State.SLEEPING)

	# Staggered curl transitions timed so all 3 middle cats are mid-curl at ~1.0 s.
	var curl_a: CatViewScript = board_view.cat_view_at(SLEEPFX_CURL_CELL_A)
	if curl_a != null:
		curl_a.play_sleep(SLEEPFX_CURL_DELAY_A_SEC)
	var curl_c: CatViewScript = board_view.cat_view_at(SLEEPFX_CURL_CELL_C)
	if curl_c != null:
		curl_c.play_sleep(SLEEPFX_CURL_DELAY_C_SEC)

	get_tree().create_timer(SLEEPFX_ZZZ_WAVE_1_SEC).timeout.connect(_spawn_sleepfx_zzz.bind(cycle_id))
	get_tree().create_timer(SLEEPFX_ZZZ_WAVE_2_SEC).timeout.connect(_spawn_sleepfx_zzz.bind(cycle_id))
	get_tree().create_timer(SLEEPFX_CURL_DELAY_B_SEC).timeout.connect(_trigger_sleepfx_curl_b.bind(cycle_id))
	get_tree().create_timer(SLEEPFX_WAKE_DELAY_SEC).timeout.connect(_trigger_sleepfx_wake.bind(cycle_id))
	get_tree().create_timer(SLEEPFX_LOOP_RESET_SEC).timeout.connect(_on_sleepfx_loop_reset.bind(cycle_id))


func _spawn_sleepfx_zzz(cycle_id: int) -> void:
	if not is_inside_tree() or board_view == null or cycle_id != _sleepfx_cycle:
		return
	for pos: Vector2i in SLEEPFX_SLEEPING_CELLS:
		var cv: CatViewScript = board_view.cat_view_at(pos)
		if cv != null:
			cv.spawn_zzz()


func _trigger_sleepfx_curl_b(cycle_id: int) -> void:
	if not is_inside_tree() or board_view == null or cycle_id != _sleepfx_cycle:
		return
	var cv: CatViewScript = board_view.cat_view_at(SLEEPFX_CURL_CELL_B)
	if cv != null:
		cv.set_state(CatViewScript.State.SLEEPING)


func _trigger_sleepfx_wake(cycle_id: int) -> void:
	if not is_inside_tree() or board_view == null or cycle_id != _sleepfx_cycle:
		return
	var cv: CatViewScript = board_view.cat_view_at(SLEEPFX_WAKE_CELL)
	if cv != null:
		cv.set_state(CatViewScript.State.WAITING)


func _on_sleepfx_loop_reset(cycle_id: int) -> void:
	if not is_inside_tree() or board_view == null or cycle_id != _sleepfx_cycle:
		return
	_start_sleepfx_cycle()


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
