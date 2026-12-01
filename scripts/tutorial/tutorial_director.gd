class_name TutorialDirector
extends Node

## Tutorial levels 1-5 (design 22.1): a ghost hand shows the moves, a short caption names the idea,
## the player never has to read a rule text. Level 1 the hand draws the first blanket itself; later
## levels only show the next missing blanket when the player stays idle. Any touch on the board stops
## the hand at once. Everything stops for good when the level is solved or this node leaves the tree.

enum Mode { NONE, INTRO, POINT, DEMO, TAP }

const IDLE_DEMO_SEC := 6.0
const FIRST_DEMO_DELAY := 0.7      # level 1: the hand starts drawing after this
const CAPTION_SEC := 6.0           # levels 2 and 5: how long the caption stays
const LIFT_DELAY := 1.0            # level 4: wrong blanket -> lift tap after this
const DEMO_DRAG_SEC := 1.1
const MIN_WAIT := 0.01
const TUTORIAL_LEVELS := 5

## Test-only: every director delay (and the demo drag duration) is multiplied by this.
var time_scale: float = 1.0

var level_number: int = 0
var view: BoardView = null
var input: BoardInput = null
var state: BoardState = null
var hand: GhostHand = null
var caption: TutorialCaption = null

var _mode: Mode = Mode.NONE
var _done: bool = false
var _configured: bool = false
var _started: bool = false
var _self_change: bool = false      # the director itself is placing a blanket
var _intro_pending: bool = false    # level 1: the first-blanket drag is still to come
var _demo_rect: Rect2i = Rect2i()   # rect the hand is drawing / cell it is tapping or pointing at
var _demo_drag: DragLogic = null    # drives the board preview while the hand draws
var _demo_preview: bool = false     # view.preview_rect currently belongs to the hand, not the finger
var _caption_key: String = ""
var _lift_target: Blanket = null    # level 4: the wrong blanket waiting for its lift tap
var _order: Array[Rect2i] = []      # demo order: solution, or the logic order on level 5

var _idle_timer: Timer = null
var _step_timer: Timer = null       # level 1 intro delay / level 4 lift delay
var _caption_timer: Timer = null


static func has_tutorial(number: int) -> bool:
	return number >= 1 and number <= TUTORIAL_LEVELS


func setup(number: int, v: BoardView, i: BoardInput, s: BoardState, h: GhostHand,
		c: TutorialCaption) -> void:
	_disconnect_all()
	level_number = number
	view = v
	input = i
	state = s
	hand = h
	caption = c
	_done = false
	_started = false
	_mode = Mode.NONE
	_order = _demo_order()
	_ensure_timers()
	_connect_all()
	_configured = true
	if is_inside_tree():
		_begin()


func _ready() -> void:
	if _configured and not _started:
		_begin()


func _exit_tree() -> void:
	_shutdown(false)
	_disconnect_all()
	_started = false


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and _caption_key != "" and _caption_ok():
		caption.show_text(tr(_caption_key))


# ---------------------------------------------------------------------------
# Start / stop
# ---------------------------------------------------------------------------

func _begin() -> void:
	_started = true
	if not has_tutorial(level_number) or state == null or state.level == null:
		_done = true
		return
	if RuleChecker.is_solved(state):
		_finish()
		return
	match level_number:
		1:
			_show_caption("TUTORIAL_1")
			var first: Rect2i = _order[0] if not _order.is_empty() else Rect2i()
			if first.has_area() and not _rect_placed(first) and _rect_free(first):
				_intro_pending = true
				_start_timer(_step_timer, FIRST_DEMO_DELAY)
			else:
				_point_next_cat()
		2:
			_show_caption("TUTORIAL_1")
			_start_timer(_caption_timer, CAPTION_SEC)
		3:
			if _one_cat_waiting() != null:
				_show_caption("TUTORIAL_3")
		5:
			_show_caption("TUTORIAL_LOGIC")
			_start_timer(_caption_timer, CAPTION_SEC)
	_restart_idle()


## Level solved: nothing may keep running or showing.
func _finish() -> void:
	_shutdown(true)


func _shutdown(hide_caption_too: bool) -> void:
	_done = true
	_intro_pending = false
	_lift_target = null
	for t: Timer in [_idle_timer, _step_timer, _caption_timer]:
		if t != null and is_instance_valid(t):
			t.stop()
	_stop_hand()
	if hand != null and is_instance_valid(hand):
		hand.on_drag_progress = Callable()
	if hide_caption_too:
		_hide_caption()


func _ensure_timers() -> void:
	if _idle_timer == null:
		_idle_timer = _make_timer("IdleTimer", _on_idle_timeout)
		_step_timer = _make_timer("StepTimer", _on_step_timeout)
		_caption_timer = _make_timer("CaptionTimer", _on_caption_timeout)


func _make_timer(node_name: String, callback: Callable) -> Timer:
	var t: Timer = Timer.new()
	t.name = node_name
	t.one_shot = true
	t.autostart = false
	t.timeout.connect(callback)
	add_child(t)
	return t


func _start_timer(t: Timer, seconds: float) -> void:
	if t == null or not t.is_inside_tree() or _done:
		return
	t.start(maxf(MIN_WAIT, seconds * time_scale))


func _restart_idle() -> void:
	if _done:
		return
	_start_timer(_idle_timer, IDLE_DEMO_SEC)


func _connect_all() -> void:
	if input != null:
		input.drag_started.connect(_on_drag_started)
		input.blanket_placed.connect(_on_blanket_placed)
	if state != null:
		state.changed.connect(_on_board_changed)
	if hand != null:
		hand.finished.connect(_on_hand_finished)


func _disconnect_all() -> void:
	if input != null and is_instance_valid(input):
		if input.drag_started.is_connected(_on_drag_started):
			input.drag_started.disconnect(_on_drag_started)
		if input.blanket_placed.is_connected(_on_blanket_placed):
			input.blanket_placed.disconnect(_on_blanket_placed)
	if state != null and state.changed.is_connected(_on_board_changed):
		state.changed.disconnect(_on_board_changed)
	if hand != null and is_instance_valid(hand) and hand.finished.is_connected(_on_hand_finished):
		hand.finished.disconnect(_on_hand_finished)


# ---------------------------------------------------------------------------
# Events
# ---------------------------------------------------------------------------

## Any touch on the board stops the hand at once (and cancels a pending intro / lift).
func _on_drag_started(_cell: Vector2i) -> void:
	if _done:
		return
	_intro_pending = false
	_lift_target = null
	if _step_timer != null:
		_step_timer.stop()
	_demo_preview = false   # the finger owns the preview now; do not clear it
	_stop_hand()
	_restart_idle()


func _on_blanket_placed(b: Blanket, _removed: Array) -> void:
	if _done:
		return
	if level_number == 2 and _caption_key == "TUTORIAL_1":
		_hide_caption()
	if level_number == 4 and b != null and RuleChecker.blanket_verdict(state, b) != RuleChecker.Verdict.OK:
		_lift_target = b
		_start_timer(_step_timer, LIFT_DELAY)


func _on_board_changed() -> void:
	if _done:
		return
	if RuleChecker.is_solved(state):
		_finish()
		return
	if _self_change:
		return
	# Undo / restart / a finished drag: whatever the hand was showing is out of date.
	if _mode != Mode.NONE:
		_clear_demo_preview()
		_stop_hand()
	if level_number == 3 and _caption_key == "TUTORIAL_3" and _one_cat_waiting() == null:
		_hide_caption()
	if level_number == 4 and _caption_key == "TUTORIAL_5" and _first_wrong_blanket() == null:
		_hide_caption()
	_restart_idle()


func _on_step_timeout() -> void:
	if _done:
		return
	if _intro_pending:
		_intro_pending = false
		_play_intro()
	elif _lift_target != null:
		var b: Blanket = _lift_target
		_lift_target = null
		if _finger_down() or _mode != Mode.NONE:
			return   # the idle check offers the lift again later
		if state.blankets.has(b) and RuleChecker.blanket_verdict(state, b) != RuleChecker.Verdict.OK:
			_play_lift(b)


func _on_caption_timeout() -> void:
	if _done:
		return
	if (level_number == 2 and _caption_key == "TUTORIAL_1") \
			or (level_number == 5 and _caption_key == "TUTORIAL_LOGIC"):
		_hide_caption()


func _on_idle_timeout() -> void:
	if _done:
		return
	if _finger_down() or (input != null and not input.enabled) or _intro_pending:
		_restart_idle()
		return
	match _mode:
		Mode.POINT:
			_restart_idle()   # level 1 keeps pointing until the player touches
			return
		Mode.INTRO, Mode.DEMO, Mode.TAP:
			if hand != null and hand.is_busy():
				_restart_idle()
			else:
				_on_hand_finished()   # the hand never reported its end: treat it as done
			return
	if level_number == 4:
		var wrong: Blanket = _first_wrong_blanket()
		if wrong != null:
			_play_lift(wrong)
			return
	if level_number == 3:
		var one: CatData = _one_cat_waiting()
		if one != null:
			_play_tap_cell(one.pos)
			return
	_play_demo()


func _on_hand_finished() -> void:
	var m: Mode = _mode
	if m == Mode.NONE or m == Mode.POINT:
		return
	_mode = Mode.NONE
	_clear_demo_preview()
	if _done:
		return
	if m == Mode.INTRO:
		_complete_intro()
	_restart_idle()


func _on_hand_progress(pos: Variant) -> void:
	if not _demo_preview or _demo_drag == null or view == null or view.layout == null:
		return
	if not (pos is Vector2):
		return
	var cell: Vector2i = view.layout.local_to_cell(_hand_to_view(pos as Vector2))
	# The hand glides from the first cell to the last; keep the preview inside the demo rect.
	cell = Vector2i(clampi(cell.x, _demo_rect.position.x, _demo_rect.end.x - 1),
			clampi(cell.y, _demo_rect.position.y, _demo_rect.end.y - 1))
	if _demo_drag.update(cell):
		view.preview_rect = _demo_drag.rect()
		view.preview_status = _demo_drag.status()


# ---------------------------------------------------------------------------
# Hand actions
# ---------------------------------------------------------------------------

## Level 1: the hand draws the first blanket and the director places it when the hand lets go.
func _play_intro() -> void:
	var r: Rect2i = _order[0]
	if _rect_placed(r) or not _rect_free(r) or _finger_down():
		_point_next_cat()
		return
	_start_drag(r, Mode.INTRO)


func _complete_intro() -> void:
	var r: Rect2i = _order[0]
	if not _rect_placed(r) and _rect_free(r) and state.can_place(r):
		_self_change = true
		state.place(r)
		_self_change = false
		Haptics.thud()
		if RuleChecker.is_solved(state):
			_finish()
			return
	_point_next_cat()


## Level 1 after the intro: point at the next cat that still needs its blanket until the player touches.
func _point_next_cat() -> void:
	var r: Rect2i = _next_missing_rect()
	if not r.has_area() or hand == null:
		return
	var cats: Array[CatData] = state.cats_in(r)
	var target: Vector2i = cats[0].pos if cats.size() == 1 else r.position
	_mode = Mode.POINT
	_demo_rect = Rect2i(target, Vector2i.ONE)
	hand.show_at(_cell_to_hand(target))


func _play_demo() -> void:
	var r: Rect2i = _next_missing_rect()
	if not r.has_area():
		_restart_idle()
		return
	if r.size == Vector2i.ONE:
		_play_tap_cell(r.position)
		return
	_start_drag(r, Mode.DEMO)


func _start_drag(r: Rect2i, mode: Mode) -> void:
	if hand == null:
		return
	_mode = mode
	_demo_rect = r
	_demo_drag = DragLogic.new(state)
	if _demo_drag.begin(r.position) and view != null:
		_demo_preview = true
		view.preview_rect = _demo_drag.rect()
		view.preview_status = _demo_drag.status()
	_wake_cats_in(r)
	hand.on_drag_progress = _on_hand_progress
	hand.play_drag(_cell_to_hand(r.position), _cell_to_hand(r.end - Vector2i.ONE),
			maxf(0.15, DEMO_DRAG_SEC * time_scale))


func _play_tap_cell(cell: Vector2i) -> void:
	if hand == null:
		return
	_mode = Mode.TAP
	_demo_rect = Rect2i(cell, Vector2i.ONE)
	_wake_cats_in(_demo_rect)
	hand.play_tap(_cell_to_hand(cell))


## Level 4: tap the wrong blanket (a cell near its middle) and say that a tap lifts it.
func _play_lift(b: Blanket) -> void:
	_show_caption("TUTORIAL_5")
	var r: Rect2i = b.rect
	_play_tap_cell(r.position + (r.size - Vector2i.ONE) / 2)
	_demo_rect = r


func _stop_hand() -> void:
	var was: Mode = _mode
	_mode = Mode.NONE
	if was == Mode.INTRO:
		_intro_pending = false
	_clear_demo_preview()
	if hand != null and is_instance_valid(hand) and (was != Mode.NONE or hand.is_busy()):
		hand.stop()


func _clear_demo_preview() -> void:
	if _demo_preview and view != null and is_instance_valid(view):
		view.preview_rect = Rect2i()
		view.preview_status = DragLogic.Status.NONE
	_demo_preview = false
	_demo_drag = null


func _wake_cats_in(r: Rect2i) -> void:
	if view == null:
		return
	for cat: CatData in state.cats_in(r):
		var cv: CatView = view.cat_view_at(cat.pos)
		if cv != null:
			cv.look_up()


# ---------------------------------------------------------------------------
# Captions
# ---------------------------------------------------------------------------

func _caption_ok() -> bool:
	return caption != null and is_instance_valid(caption)


func _show_caption(key: String) -> void:
	_caption_key = key
	if _caption_ok():
		caption.show_text(tr(key))


func _hide_caption() -> void:
	_caption_key = ""
	if _caption_ok():
		caption.hide_caption()


# ---------------------------------------------------------------------------
# Board queries
# ---------------------------------------------------------------------------

func _demo_order() -> Array[Rect2i]:
	var out: Array[Rect2i] = []
	if state == null or state.level == null:
		return out
	if level_number == 5:
		var res: LogicResult = LogicSolver.solve(state.level)
		if res.solved:
			out = res.placements.duplicate()
	if out.is_empty():
		out = state.level.solution.duplicate()
	return out


## The first rect of the demo order that is not on the board exactly as it should be.
func _next_missing_rect() -> Rect2i:
	for r: Rect2i in _order:
		if not _rect_placed(r):
			return r
	return Rect2i()


func _rect_placed(r: Rect2i) -> bool:
	var b: Blanket = state.blanket_at(r.position)
	return b != null and b.rect == r


func _rect_free(r: Rect2i) -> bool:
	for b: Blanket in state.blankets:
		if b.overlaps(r):
			return false
	return true


## Level 3: the "1" cat while it has no blanket.
func _one_cat_waiting() -> CatData:
	for cat: CatData in state.level.cats:
		if cat.number == 1 and cat.kind != CatData.Kind.MYSTERY and state.blanket_at(cat.pos) == null:
			return cat
	return null


func _first_wrong_blanket() -> Blanket:
	for b: Blanket in state.blankets:
		if not b.fixed and RuleChecker.blanket_verdict(state, b) != RuleChecker.Verdict.OK:
			return b
	return null


## A finger is on the board: BoardInput shows its preview from touch down to release.
func _finger_down() -> bool:
	return view != null and not _demo_preview and view.preview_rect.has_area()


func _cell_to_hand(c: Vector2i) -> Vector2:
	if view == null or hand == null:
		return Vector2.ZERO
	var g: Vector2 = view.get_global_transform() * view.cell_center_local(c)
	return hand.get_global_transform().affine_inverse() * g


func _hand_to_view(p: Vector2) -> Vector2:
	var g: Vector2 = hand.get_global_transform() * p
	return view.get_global_transform().affine_inverse() * g
