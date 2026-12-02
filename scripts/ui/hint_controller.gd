class_name HintController
extends Node

## Orchestrates the Day 12 three-step hint flow with Pamuk (design 15.1-15.5):
##   1) Nudge (free once per level; subsequent nudges in the same level cost 1 hint):
##      Pamuk walks to the target cat and explains why; HintActionCard appears at the bottom
##      with [Show (<hints>)] for STEP or [Lift it] (free) for WRONG_BLANKET.
##   2) Show (costs 1 hint; opens OutOfHintsPopup if 0 hints left):
##      Sets view.hint_rect to the solution rect and switches the card to [Place it].
##   3) Place (free, covered by the same hint):
##      Places the solution rect on BoardState, emits blanket_placed for undo/session tracking,
##      and cancels the active hint.
## Any player touch on the board or external board change cancels the active hint.
## After IDLE_GLOW_SEC without touch, board change, or hint use, the hint button glows softly.

const PaletteScript = preload("res://scripts/autoload/palette.gd")
const SafeAreaContainerScript = preload("res://scripts/ui/safe_area_container.gd")
const RewardsScript = preload("res://scripts/core/rewards.gd")
const THEME_PATH: String = "res://ui/theme/main_theme.tres"

const IDLE_GLOW_SEC: float = 90.0
const FISH_PRICE: int = RewardsScript.HINT_PRICE

const MIN_IDLE_WAIT_SEC: float = 0.01
const CARD_CORNER_RADIUS: int = 32
const BUTTON_CORNER_RADIUS: int = 28
const CORNER_DETAIL: int = 12
const MIN_BUTTON_HEIGHT: float = 96.0
const CLOSE_BUTTON_MIN_WIDTH: float = 176.0
const ACTION_FONT_SIZE: int = 28
const CLOSE_FONT_SIZE: int = 26
const MAX_CARD_WIDTH: float = 640.0
const CARD_SIDE_MARGIN: float = 48.0
const CARD_FADE_SEC: float = 0.18
const GLOW_HALF_CYCLE_SEC: float = 0.9

enum Stage { NONE, NUDGE, SHOW, WRONG_BLANKET }
enum PendingAction { NONE, PAID_NUDGE, SHOW }

signal hint_used(paid: bool)
signal action_started
signal blanket_placed(blanket: Blanket, removed: Array)
signal blanket_removed(blanket: Blanket)
signal popup_visibility_changed

## Test-only multiplier applied to IDLE_GLOW_SEC.
var time_scale: float = 1.0:
	set(value):
		time_scale = maxf(value, 0.0001)
		if _configured and not _idle_glowing and not _idle_paused and not is_active() and not is_popup_open():
			_restart_idle_timer()

var action_card: PanelContainer = null
var action_button: Button = null
var close_button: Button = null
var out_of_hints_popup: OutOfHintsPopup = null

var _screen_root: Control = null
var _view: BoardView = null
var _input: BoardInput = null
var _state: BoardState = null
var _pamuk: PamukView = null
var _hint_button: Button = null
var _session: LevelSession = null

var _card_layer: Control = null
var _idle_timer: Timer = null
var _glow_tween: Tween = null
var _card_fade_tween: Tween = null

var _configured: bool = false
var _stage: Stage = Stage.NONE
var _pending_action: PendingAction = PendingAction.NONE
var _pending_hint: Dictionary = {}
var _free_nudge_used: bool = false
var _self_change: bool = false
var _idle_glowing: bool = false
var _idle_paused: bool = false

var _current_rect: Rect2i = Rect2i()
var _current_cat: Vector2i = Vector2i(-1, -1)
var _current_text_key: String = ""


func setup(screen_root: Control, view: BoardView, input: BoardInput, state: BoardState, pamuk: PamukView,
		hint_button: Button, session: LevelSession) -> void:
	_disconnect_all()
	_stop_idle_glow()
	_stop_idle_timer()

	var root_changed: bool = _screen_root != screen_root
	if root_changed:
		_cleanup_ui()

	_screen_root = screen_root
	_view = view
	_input = input
	_state = state
	_pamuk = pamuk
	_hint_button = hint_button
	_session = session

	_stage = Stage.NONE
	_pending_action = PendingAction.NONE
	_pending_hint = {}
	_free_nudge_used = false
	_self_change = false
	_idle_paused = false
	_current_rect = Rect2i()
	_current_cat = Vector2i(-1, -1)
	_current_text_key = ""

	if _view != null and is_instance_valid(_view):
		_view.hint_rect = Rect2i()
		_view.hint_cat = Vector2i(-1, -1)
	if _pamuk != null and is_instance_valid(_pamuk):
		_pamuk.hide_pamuk()

	_ensure_idle_timer()
	_ensure_ui()
	_hide_action_card()
	if out_of_hints_popup != null and is_instance_valid(out_of_hints_popup):
		out_of_hints_popup.close()

	_connect_all()
	_apply_palette()
	_update_card_width()
	_configured = true

	if is_inside_tree():
		_restart_idle_timer()


func _ready() -> void:
	_ensure_idle_timer()
	if _configured:
		_connect_global_signals()
		_apply_palette()
		_restart_idle_timer()


func _exit_tree() -> void:
	_stop_idle_glow()
	_stop_idle_timer()
	_kill_card_fade_tween()
	_disconnect_all()
	_cleanup_ui()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and _configured:
		_refresh_action_card_texts()
		if is_active() and not _current_text_key.is_empty() and _pamuk != null and is_instance_valid(_pamuk):
			_pamuk.say(tr(_current_text_key))


func on_hint_pressed() -> void:
	if _state == null or _state.level == null or _view == null or _pamuk == null:
		return
	if is_popup_open():
		return

	_stop_idle_glow()
	_stop_idle_timer()

	# Already showing the dashed solution rect or pointing out a wrong blanket: keep it active.
	if _stage == Stage.SHOW:
		_show_action_card()
		return
	if _stage == Stage.WRONG_BLANKET:
		_show_action_card()
		return

	var hint: Dictionary = HintEngine.next_hint(_state)
	var kind: int = int(hint.get("kind", HintEngine.Kind.NONE))
	if kind == HintEngine.Kind.NONE:
		cancel()
		return

	if kind == HintEngine.Kind.WRONG_BLANKET:
		_apply_hint_data(hint, "HINT_WRONG")
		_stage = Stage.WRONG_BLANKET
		_present_nudge()
		hint_used.emit(false)
		return

	# STEP: first nudge in this level is free; subsequent nudges in the same level cost 1 hint.
	if not _free_nudge_used:
		_free_nudge_used = true
		_apply_hint_data(hint, "HINT_SINGLE")
		_stage = Stage.NUDGE
		_present_nudge()
		hint_used.emit(false)
		return

	if not _consume_one_hint():
		_pending_hint = hint
		_pending_action = PendingAction.PAID_NUDGE
		_open_out_of_hints_popup()
		return

	_record_paid_hint()
	_apply_hint_data(hint, "HINT_SINGLE")
	_stage = Stage.NUDGE
	_present_nudge()
	hint_used.emit(true)


func cancel() -> void:
	var had_activity: bool = is_active() or is_popup_open()
	_stage = Stage.NONE
	_pending_action = PendingAction.NONE
	_pending_hint = {}
	_current_rect = Rect2i()
	_current_cat = Vector2i(-1, -1)
	_current_text_key = ""

	if _pamuk != null and is_instance_valid(_pamuk):
		_pamuk.hide_pamuk()
	if _view != null and is_instance_valid(_view):
		_view.hint_rect = Rect2i()
		_view.hint_cat = Vector2i(-1, -1)

	_hide_action_card()
	if out_of_hints_popup != null and is_instance_valid(out_of_hints_popup) and out_of_hints_popup.visible:
		out_of_hints_popup.close()

	if had_activity:
		_restart_idle_timer()


func is_active() -> bool:
	return _stage != Stage.NONE


func is_popup_open() -> bool:
	return out_of_hints_popup != null and is_instance_valid(out_of_hints_popup) and out_of_hints_popup.is_open()


func is_idle_glowing() -> bool:
	return _idle_glowing


func set_idle_paused(paused: bool) -> void:
	if _idle_paused == paused:
		return
	_idle_paused = paused
	if _idle_paused:
		_stop_idle_timer()
		_stop_idle_glow()
	elif _configured and not is_active() and not is_popup_open():
		_restart_idle_timer()


# ---------------------------------------------------------------------------
# Hint flow steps
# ---------------------------------------------------------------------------

func _apply_hint_data(hint: Dictionary, fallback_key: String) -> void:
	var rect_v: Variant = hint.get("rect", Rect2i())
	_current_rect = rect_v as Rect2i if rect_v is Rect2i else Rect2i()
	var cat_v: Variant = hint.get("cat", Vector2i(-1, -1))
	_current_cat = cat_v as Vector2i if cat_v is Vector2i else Vector2i(-1, -1)
	var key: String = str(hint.get("text_key", ""))
	_current_text_key = key if not key.is_empty() else fallback_key


func _present_nudge() -> void:
	if _view != null and is_instance_valid(_view):
		_view.hint_rect = Rect2i()
		_view.hint_cat = _current_cat

	if _pamuk != null and is_instance_valid(_pamuk):
		if _pamuk.has_method("set_cell_size") and _view != null and _view.layout != null and _view.layout.cell_size > 0.0:
			_pamuk.call("set_cell_size", _view.layout.cell_size)
		var positions: Array[Vector2] = _compute_pamuk_positions(_current_cat)
		_pamuk.walk_to(positions[0], positions[1])
		_pamuk.say(tr(_current_text_key))

	_refresh_action_card_texts()
	_apply_action_button_palette()
	_show_action_card()
	_play_sfx(&"hint_glow")


func _attempt_show() -> void:
	if _stage != Stage.NUDGE or not _current_rect.has_area():
		return
	if not _consume_one_hint():
		_pending_action = PendingAction.SHOW
		_open_out_of_hints_popup()
		return

	_record_paid_hint()
	_stage = Stage.SHOW
	if _view != null and is_instance_valid(_view):
		_view.hint_rect = _current_rect
		_view.hint_cat = _current_cat
	_refresh_action_card_texts()
	_apply_action_button_palette()
	_show_action_card()
	_play_sfx(&"hint_glow")
	hint_used.emit(true)


func _perform_place() -> void:
	if _stage != Stage.SHOW or _state == null or not _current_rect.has_area():
		cancel()
		return
	var target_rect: Rect2i = _current_rect
	if not _state.can_place(target_rect):
		cancel()
		return

	action_started.emit()
	_self_change = true
	var removed: Array[Blanket] = _state.place(target_rect)
	_self_change = false

	var placed: Blanket = _state.blanket_at(target_rect.position)
	_play_sfx(&"blanket_place")
	Haptics.thud()
	if placed != null:
		blanket_placed.emit(placed, removed)
	cancel()


func _perform_lift() -> void:
	if _stage != Stage.WRONG_BLANKET or _state == null:
		cancel()
		return
	var target: Blanket = _find_wrong_blanket(_current_rect, _current_cat)
	if target == null:
		cancel()
		return

	action_started.emit()
	_self_change = true
	_state.remove(target)
	_self_change = false

	_play_sfx(&"blanket_remove")
	Haptics.puff()
	blanket_removed.emit(target)
	cancel()


func _find_wrong_blanket(target_rect: Rect2i, target_cat: Vector2i) -> Blanket:
	if _state == null:
		return null
	if target_rect.has_area():
		for b: Blanket in _state.blankets:
			if b != null and not b.fixed and b.rect == target_rect:
				return b
	if target_cat.x >= 0 and target_cat.y >= 0:
		var at_cat: Blanket = _state.blanket_at(target_cat)
		if at_cat != null and not at_cat.fixed:
			return at_cat
	if target_rect.has_area():
		for b: Blanket in _state.blankets:
			if b != null and not b.fixed and b.overlaps(target_rect):
				return b
	return null


func _open_out_of_hints_popup() -> void:
	_ensure_ui()
	if out_of_hints_popup == null or not is_instance_valid(out_of_hints_popup):
		return
	out_of_hints_popup.open(FISH_PRICE)


func _on_out_of_hints_purchased() -> void:
	var pending: PendingAction = _pending_action
	var saved_hint: Dictionary = _pending_hint
	_pending_action = PendingAction.NONE
	_pending_hint = {}

	if pending == PendingAction.SHOW:
		_attempt_show()
	elif pending == PendingAction.PAID_NUDGE:
		if _state == null:
			return
		var fresh: Dictionary = HintEngine.next_hint(_state)
		var chosen: Dictionary = fresh if int(fresh.get("kind", HintEngine.Kind.NONE)) != HintEngine.Kind.NONE else saved_hint
		var kind: int = int(chosen.get("kind", HintEngine.Kind.NONE))
		if kind == HintEngine.Kind.NONE:
			cancel()
			return
		if kind == HintEngine.Kind.WRONG_BLANKET:
			_apply_hint_data(chosen, "HINT_WRONG")
			_stage = Stage.WRONG_BLANKET
			_present_nudge()
			hint_used.emit(false)
			return
		if not _consume_one_hint():
			return
		_record_paid_hint()
		_apply_hint_data(chosen, "HINT_SINGLE")
		_stage = Stage.NUDGE
		_present_nudge()
		hint_used.emit(true)


func _on_out_of_hints_closed() -> void:
	_pending_action = PendingAction.NONE
	_pending_hint = {}
	if not is_active():
		_restart_idle_timer()


func _on_popup_visibility_changed() -> void:
	popup_visibility_changed.emit()


func _on_action_button_pressed() -> void:
	match _stage:
		Stage.NUDGE:
			_play_sfx(&"ui_tap")
			_attempt_show()
		Stage.SHOW:
			_perform_place()
		Stage.WRONG_BLANKET:
			_perform_lift()


func _on_close_button_pressed() -> void:
	_play_sfx(&"ui_tap")
	cancel()


# ---------------------------------------------------------------------------
# Board & external events
# ---------------------------------------------------------------------------

func _on_drag_started(_cell: Vector2i) -> void:
	_stop_idle_glow()
	if is_active() or is_popup_open():
		cancel()
	else:
		_restart_idle_timer()


func _on_board_changed() -> void:
	if _self_change:
		return
	_stop_idle_glow()
	if is_active() or is_popup_open():
		cancel()
	if _state != null and RuleChecker.is_solved(_state):
		_stop_idle_timer()
	else:
		_restart_idle_timer()


func _on_hints_changed(_amount: int) -> void:
	if _stage == Stage.NUDGE:
		_refresh_action_card_texts()


func _on_theme_changed(_is_night: bool) -> void:
	_apply_palette()
	if _idle_glowing:
		_start_idle_glow_visual()


func _on_card_layer_resized() -> void:
	_update_card_width()


# ---------------------------------------------------------------------------
# Idle 90 s glow
# ---------------------------------------------------------------------------

func _ensure_idle_timer() -> void:
	if _idle_timer != null and is_instance_valid(_idle_timer):
		return
	_idle_timer = Timer.new()
	_idle_timer.name = "HintIdleTimer"
	_idle_timer.one_shot = true
	_idle_timer.autostart = false
	_idle_timer.timeout.connect(_on_idle_timeout)
	add_child(_idle_timer)


func _restart_idle_timer() -> void:
	if _idle_timer == null or not is_instance_valid(_idle_timer) or not _idle_timer.is_inside_tree():
		return
	if _idle_paused or is_active() or is_popup_open():
		_idle_timer.stop()
		return
	if _state == null or _state.level == null or RuleChecker.is_solved(_state):
		_idle_timer.stop()
		return
	_idle_timer.start(maxf(MIN_IDLE_WAIT_SEC, IDLE_GLOW_SEC * time_scale))


func _stop_idle_timer() -> void:
	if _idle_timer != null and is_instance_valid(_idle_timer):
		_idle_timer.stop()


func _on_idle_timeout() -> void:
	if _idle_paused or is_active() or is_popup_open():
		return
	if _state == null or _state.level == null or RuleChecker.is_solved(_state):
		return
	if _hint_button == null or not is_instance_valid(_hint_button):
		return
	_idle_glowing = true
	_play_sfx(&"hint_glow")
	_start_idle_glow_visual()


func _start_idle_glow_visual() -> void:
	_kill_glow_tween()
	if _hint_button == null or not is_instance_valid(_hint_button):
		return
	var glow_tint: Color = _glow_modulate_color()
	if _should_reduce_motion() or not is_inside_tree():
		_hint_button.modulate = glow_tint
		return
	_hint_button.modulate = Color.WHITE
	_glow_tween = create_tween()
	_glow_tween.set_loops()
	_glow_tween.tween_property(_hint_button, "modulate", glow_tint, GLOW_HALF_CYCLE_SEC) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_glow_tween.tween_property(_hint_button, "modulate", Color.WHITE, GLOW_HALF_CYCLE_SEC) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


func _stop_idle_glow() -> void:
	_idle_glowing = false
	_kill_glow_tween()
	if _hint_button != null and is_instance_valid(_hint_button):
		_hint_button.modulate = Color.WHITE


func _kill_glow_tween() -> void:
	if _glow_tween != null and _glow_tween.is_valid():
		_glow_tween.kill()
	_glow_tween = null


func _glow_modulate_color() -> Color:
	var lamp: Color = PaletteScript.NIGHT["lamp"]
	var is_night: bool = _is_night_mode()
	var boost: float = 1.20 if is_night else 1.12
	return Color(
		clampf(lerpf(1.0, lamp.r, 0.35) * boost, 0.0, 1.35),
		clampf(lerpf(1.0, lamp.g, 0.35) * boost, 0.0, 1.35),
		clampf(lerpf(1.0, lamp.b, 0.35) * boost, 0.0, 1.35),
		1.0
	)


# ---------------------------------------------------------------------------
# Pamuk placement coordinates (in PamukView local space)
# ---------------------------------------------------------------------------

func _compute_pamuk_positions(cat_cell: Vector2i) -> Array[Vector2]:
	if _view == null or _view.layout == null or _pamuk == null:
		return [Vector2.ZERO, Vector2.ZERO]

	var safe_cell: Vector2i = cat_cell
	if safe_cell.x < 0 or safe_cell.y < 0:
		safe_cell = _current_rect.position if _current_rect.has_area() else Vector2i.ZERO

	var look_at_local: Vector2 = _view_to_pamuk(_view.cell_center_local(safe_cell))
	var br_view: Rect2 = _view.layout.board_rect()
	var br_tl: Vector2 = _view_to_pamuk(br_view.position)
	var br_br: Vector2 = _view_to_pamuk(br_view.end)
	var board_r: Rect2 = Rect2(br_tl, br_br - br_tl)

	var area_size: Vector2 = _pamuk.size
	if area_size.x <= 1.0 or area_size.y <= 1.0:
		if _screen_root != null and _screen_root.size.x > 1.0 and _screen_root.size.y > 1.0:
			area_size = _screen_root.size
		else:
			area_size = Vector2(720.0, 1280.0)

	var cell_px: float = maxf(_view.layout.cell_size, 48.0)
	var pamuk_px: float = minf(cell_px * 1.2, 96.0)
	var half_p: float = pamuk_px * 0.5
	var gap: float = 14.0

	var min_x: float = half_p + 16.0
	var max_x: float = maxf(min_x, area_size.x - half_p - 16.0)
	var min_y: float = maxf(half_p + 120.0, area_size.y * 0.14)
	var max_y: float = maxf(min_y, area_size.y - 210.0)

	var candidates: Array[Vector2] = []
	var top_y: float = board_r.position.y - half_p - gap
	if top_y >= min_y and top_y <= max_y:
		candidates.append(Vector2(clampf(look_at_local.x, min_x, max_x), top_y))
	var bot_y: float = board_r.end.y + half_p + gap
	if bot_y >= min_y and bot_y <= max_y:
		candidates.append(Vector2(clampf(look_at_local.x, min_x, max_x), bot_y))
	var left_x: float = board_r.position.x - half_p - gap
	if left_x >= min_x and left_x <= max_x:
		candidates.append(Vector2(left_x, clampf(look_at_local.y, min_y, max_y)))
	var right_x: float = board_r.end.x + half_p + gap
	if right_x >= min_x and right_x <= max_x:
		candidates.append(Vector2(right_x, clampf(look_at_local.y, min_y, max_y)))

	var target_local: Vector2 = look_at_local
	if not candidates.is_empty():
		target_local = candidates[0]
		var best_d2: float = target_local.distance_squared_to(look_at_local)
		for i: int in range(1, candidates.size()):
			var d2: float = candidates[i].distance_squared_to(look_at_local)
			if d2 < best_d2:
				best_d2 = d2
				target_local = candidates[i]
	else:
		# Tight board: stand beside the cat on the side with more room toward the center.
		var offset_x: float = -cell_px * 1.15 if look_at_local.x >= board_r.get_center().x else cell_px * 1.15
		target_local = Vector2(
			clampf(look_at_local.x + offset_x, min_x, max_x),
			clampf(look_at_local.y, min_y, max_y)
		)

	return [target_local, look_at_local]


func _view_to_pamuk(view_local: Vector2) -> Vector2:
	if _view == null or _pamuk == null:
		return view_local
	var g: Vector2 = _view.get_global_transform() * view_local
	return _pamuk.get_global_transform().affine_inverse() * g


# ---------------------------------------------------------------------------
# HintActionCard & OutOfHintsPopup UI
# ---------------------------------------------------------------------------

func _ensure_ui() -> void:
	if _screen_root == null or not is_instance_valid(_screen_root):
		return

	if _card_layer == null or not is_instance_valid(_card_layer):
		_card_layer = Control.new()
		_card_layer.name = "HintActionLayer"
		_card_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_card_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if ResourceLoader.exists(THEME_PATH):
			_card_layer.theme = load(THEME_PATH) as Theme
		_card_layer.resized.connect(_on_card_layer_resized)
		_screen_root.add_child(_card_layer)
		if _pamuk != null and is_instance_valid(_pamuk) and _pamuk.get_parent() == _screen_root:
			_screen_root.move_child(_card_layer, _pamuk.get_index() + 1)

		var safe_area: SafeAreaContainerScript = SafeAreaContainerScript.new()
		safe_area.name = "HintSafeArea"
		safe_area.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_card_layer.add_child(safe_area)

		var vbox: VBoxContainer = VBoxContainer.new()
		vbox.name = "HintCardVBox"
		vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
		vbox.alignment = BoxContainer.ALIGNMENT_END
		vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
		safe_area.add_child(vbox)

		action_card = PanelContainer.new()
		action_card.name = "HintActionCard"
		action_card.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		action_card.size_flags_vertical = Control.SIZE_SHRINK_END
		action_card.custom_minimum_size = Vector2(MAX_CARD_WIDTH, 0.0)
		action_card.mouse_filter = Control.MOUSE_FILTER_STOP
		action_card.visible = false
		vbox.add_child(action_card)

		var row: HBoxContainer = HBoxContainer.new()
		row.name = "HintActionRow"
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_theme_constant_override("separation", 14)
		row.mouse_filter = Control.MOUSE_FILTER_PASS
		action_card.add_child(row)

		action_button = Button.new()
		action_button.name = "HintActionButton"
		action_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		action_button.custom_minimum_size = Vector2(0.0, MIN_BUTTON_HEIGHT)
		action_button.add_theme_font_size_override("font_size", ACTION_FONT_SIZE)
		action_button.pressed.connect(_on_action_button_pressed)
		row.add_child(action_button)

		close_button = Button.new()
		close_button.name = "HintCloseButton"
		close_button.size_flags_horizontal = Control.SIZE_SHRINK_END
		close_button.custom_minimum_size = Vector2(CLOSE_BUTTON_MIN_WIDTH, MIN_BUTTON_HEIGHT)
		close_button.add_theme_font_size_override("font_size", CLOSE_FONT_SIZE)
		close_button.pressed.connect(_on_close_button_pressed)
		row.add_child(close_button)

	if out_of_hints_popup == null or not is_instance_valid(out_of_hints_popup):
		out_of_hints_popup = OutOfHintsPopup.new()
		out_of_hints_popup.name = "OutOfHintsPopup"
		out_of_hints_popup.purchased.connect(_on_out_of_hints_purchased)
		out_of_hints_popup.closed.connect(_on_out_of_hints_closed)
		out_of_hints_popup.visibility_changed.connect(_on_popup_visibility_changed)
		_screen_root.add_child(out_of_hints_popup)


func _cleanup_ui() -> void:
	if _card_layer != null and is_instance_valid(_card_layer):
		if _card_layer.resized.is_connected(_on_card_layer_resized):
			_card_layer.resized.disconnect(_on_card_layer_resized)
		if not _card_layer.is_queued_for_deletion():
			_card_layer.queue_free()
	_card_layer = null
	action_card = null
	action_button = null
	close_button = null

	if out_of_hints_popup != null and is_instance_valid(out_of_hints_popup):
		if out_of_hints_popup.purchased.is_connected(_on_out_of_hints_purchased):
			out_of_hints_popup.purchased.disconnect(_on_out_of_hints_purchased)
		if out_of_hints_popup.closed.is_connected(_on_out_of_hints_closed):
			out_of_hints_popup.closed.disconnect(_on_out_of_hints_closed)
		if out_of_hints_popup.visibility_changed.is_connected(_on_popup_visibility_changed):
			out_of_hints_popup.visibility_changed.disconnect(_on_popup_visibility_changed)
		if not out_of_hints_popup.is_queued_for_deletion():
			out_of_hints_popup.queue_free()
	out_of_hints_popup = null


func _show_action_card() -> void:
	if action_card == null or not is_instance_valid(action_card):
		return
	var was_visible: bool = action_card.visible
	_kill_card_fade_tween()
	action_card.visible = true
	if was_visible or not is_inside_tree() or _should_reduce_motion():
		action_card.modulate.a = 1.0
		return
	action_card.modulate.a = 0.0
	_card_fade_tween = create_tween()
	_card_fade_tween.tween_property(action_card, "modulate:a", 1.0, CARD_FADE_SEC) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


func _hide_action_card() -> void:
	_kill_card_fade_tween()
	if action_card == null or not is_instance_valid(action_card):
		return
	action_card.visible = false
	action_card.modulate.a = 1.0


func _kill_card_fade_tween() -> void:
	if _card_fade_tween != null and _card_fade_tween.is_valid():
		_card_fade_tween.kill()
	_card_fade_tween = null


func _update_card_width() -> void:
	if action_card == null or not is_instance_valid(action_card):
		return
	var avail_w: float = _card_layer.size.x if (_card_layer != null and _card_layer.size.x > 0.0) else (MAX_CARD_WIDTH + CARD_SIDE_MARGIN)
	var card_w: float = clampf(avail_w - CARD_SIDE_MARGIN, 280.0, MAX_CARD_WIDTH)
	action_card.custom_minimum_size = Vector2(card_w, 0.0)


func _refresh_action_card_texts() -> void:
	if action_button != null and is_instance_valid(action_button):
		match _stage:
			Stage.NUDGE:
				action_button.text = _format_tr("HINT_SHOW", _get_hints_count())
			Stage.SHOW:
				action_button.text = tr("HINT_PLACE")
			Stage.WRONG_BLANKET:
				action_button.text = tr("HINT_LIFT")
			_:
				action_button.text = ""
	if close_button != null and is_instance_valid(close_button):
		close_button.text = tr("CLOSE")


func _apply_palette() -> void:
	var is_night: bool = _is_night_mode()
	var bg_col: Color = _palette_color("bg")
	var text_col: Color = _palette_color("text")
	var grid_col: Color = _palette_color("grid")
	var border_col: Color = grid_col.lightened(0.16) if is_night else grid_col.darkened(0.08)
	var shadow_col: Color = Color(text_col.r, text_col.g, text_col.b, 0.16)

	if action_card != null and is_instance_valid(action_card):
		var card_fill: Color = bg_col.lerp(grid_col, 0.35) if is_night else bg_col
		var card_shadow: Color = Color(0.0, 0.0, 0.0, 0.36) if is_night else Color(text_col.r, text_col.g, text_col.b, 0.22)
		var card_box: StyleBoxFlat = _make_rounded_box(
			card_fill,
			CARD_CORNER_RADIUS,
			border_col,
			2,
			card_shadow,
			16,
			Vector2(0.0, 6.0)
		)
		card_box.content_margin_left = 20.0
		card_box.content_margin_top = 20.0
		card_box.content_margin_right = 20.0
		card_box.content_margin_bottom = 20.0
		action_card.add_theme_stylebox_override("panel", card_box)

	_apply_action_button_palette()

	if close_button != null and is_instance_valid(close_button):
		_apply_button_palette(close_button, grid_col, border_col, text_col, shadow_col, 18.0)


func _apply_action_button_palette() -> void:
	if action_button == null or not is_instance_valid(action_button):
		return
	var is_night: bool = _is_night_mode()
	var bg_col: Color = _palette_color("bg")
	var text_col: Color = _palette_color("text")
	var positive_col: Color = _palette_color("positive")
	var warning_col: Color = _palette_color("warning")
	var shadow_col: Color = Color(text_col.r, text_col.g, text_col.b, 0.16)
	var btn_text_col: Color = bg_col if is_night else text_col

	if _stage == Stage.WRONG_BLANKET:
		var lift_fill: Color = warning_col.lerp(bg_col, 0.22) if not is_night else warning_col
		_apply_button_palette(action_button, lift_fill, warning_col.darkened(0.12), btn_text_col, shadow_col, 20.0)
	else:
		_apply_button_palette(action_button, positive_col, positive_col.darkened(0.12), btn_text_col, shadow_col, 20.0)


func _apply_button_palette(
	button: Button,
	fill: Color,
	border: Color,
	label_color: Color,
	shadow_color: Color,
	margin_x: float
) -> void:
	var normal_box: StyleBoxFlat = _make_rounded_box(
		fill,
		BUTTON_CORNER_RADIUS,
		border,
		2,
		shadow_color,
		8,
		Vector2(0.0, 4.0)
	)
	_set_box_margins(normal_box, margin_x, 18.0)

	var hover_box: StyleBoxFlat = _make_rounded_box(
		fill.lightened(0.05),
		BUTTON_CORNER_RADIUS,
		border.darkened(0.05),
		2,
		shadow_color,
		10,
		Vector2(0.0, 5.0)
	)
	_set_box_margins(hover_box, margin_x, 18.0)

	var pressed_box: StyleBoxFlat = _make_rounded_box(
		fill.darkened(0.08),
		BUTTON_CORNER_RADIUS,
		border.darkened(0.10),
		2,
		shadow_color,
		3,
		Vector2(0.0, 1.0)
	)
	_set_box_margins(pressed_box, margin_x, 18.0)

	var disabled_box: StyleBoxFlat = _make_rounded_box(
		Color(fill.r, fill.g, fill.b, 0.65),
		BUTTON_CORNER_RADIUS,
		Color(border.r, border.g, border.b, 0.65),
		2,
		Color(shadow_color.r, shadow_color.g, shadow_color.b, 0.0),
		0,
		Vector2.ZERO
	)
	_set_box_margins(disabled_box, margin_x, 18.0)

	button.add_theme_stylebox_override("normal", normal_box)
	button.add_theme_stylebox_override("hover", hover_box)
	button.add_theme_stylebox_override("pressed", pressed_box)
	button.add_theme_stylebox_override("hover_pressed", pressed_box.duplicate() as StyleBoxFlat)
	button.add_theme_stylebox_override("disabled", disabled_box)

	var pressed_text: Color = label_color.darkened(0.10)
	var disabled_text: Color = Color(label_color.r, label_color.g, label_color.b, 0.45)
	button.add_theme_color_override("font_color", label_color)
	button.add_theme_color_override("font_hover_color", label_color)
	button.add_theme_color_override("font_pressed_color", pressed_text)
	button.add_theme_color_override("font_hover_pressed_color", pressed_text)
	button.add_theme_color_override("font_focus_color", label_color)
	button.add_theme_color_override("font_disabled_color", disabled_text)


func _make_rounded_box(
	fill: Color,
	radius: int,
	border: Color,
	border_width: int,
	shadow: Color,
	shadow_size: int,
	shadow_offset: Vector2
) -> StyleBoxFlat:
	var box: StyleBoxFlat = StyleBoxFlat.new()
	box.bg_color = fill
	box.corner_radius_top_left = radius
	box.corner_radius_top_right = radius
	box.corner_radius_bottom_right = radius
	box.corner_radius_bottom_left = radius
	box.corner_detail = CORNER_DETAIL
	box.anti_aliasing = true
	box.anti_aliasing_size = 1.0
	box.border_width_left = border_width
	box.border_width_top = border_width
	box.border_width_right = border_width
	box.border_width_bottom = border_width
	box.border_color = border
	box.shadow_color = shadow
	box.shadow_size = shadow_size
	box.shadow_offset = shadow_offset
	return box


func _set_box_margins(box: StyleBoxFlat, margin_x: float, margin_y: float) -> void:
	box.content_margin_left = margin_x
	box.content_margin_top = margin_y
	box.content_margin_right = margin_x
	box.content_margin_bottom = margin_y


# ---------------------------------------------------------------------------
# Connections & autoload helpers
# ---------------------------------------------------------------------------

func _connect_all() -> void:
	if _input != null and is_instance_valid(_input):
		if not _input.drag_started.is_connected(_on_drag_started):
			_input.drag_started.connect(_on_drag_started)
	if _state != null:
		if not _state.changed.is_connected(_on_board_changed):
			_state.changed.connect(_on_board_changed)
	_connect_global_signals()


func _connect_global_signals() -> void:
	var palette_node: Node = _get_palette()
	if palette_node != null and palette_node.has_signal("theme_changed"):
		if not palette_node.is_connected("theme_changed", _on_theme_changed):
			palette_node.connect("theme_changed", _on_theme_changed)
	var gs: Node = _get_game_state()
	if gs != null and gs.has_signal("hints_changed"):
		if not gs.is_connected("hints_changed", _on_hints_changed):
			gs.connect("hints_changed", _on_hints_changed)


func _disconnect_all() -> void:
	if _input != null and is_instance_valid(_input):
		if _input.drag_started.is_connected(_on_drag_started):
			_input.drag_started.disconnect(_on_drag_started)
	if _state != null:
		if _state.changed.is_connected(_on_board_changed):
			_state.changed.disconnect(_on_board_changed)
	var palette_node: Node = _get_palette()
	if palette_node != null and palette_node.has_signal("theme_changed"):
		if palette_node.is_connected("theme_changed", _on_theme_changed):
			palette_node.disconnect("theme_changed", _on_theme_changed)
	var gs: Node = _get_game_state()
	if gs != null and gs.has_signal("hints_changed"):
		if gs.is_connected("hints_changed", _on_hints_changed):
			gs.disconnect("hints_changed", _on_hints_changed)


func _consume_one_hint() -> bool:
	var gs: Node = _get_game_state()
	if gs == null or not gs.has_method("use_hint"):
		return false
	return bool(gs.call("use_hint"))


func _record_paid_hint() -> void:
	if _session != null:
		_session.hints_used += 1


func _get_hints_count() -> int:
	var gs: Node = _get_game_state()
	if gs == null:
		return 0
	var raw: Variant = gs.get("hints")
	if raw is int or raw is float:
		return int(raw)
	return 0


func _format_tr(key: String, value: int) -> String:
	var pattern: String = tr(key)
	if pattern.contains("%"):
		return pattern % value
	return "%s %d" % [pattern, value]


func _should_reduce_motion() -> bool:
	if not is_inside_tree():
		return false
	var sm: Node = get_node_or_null("/root/SaveManager")
	if sm != null and sm.has_method("get_value"):
		return bool(sm.call("get_value", "settings.reduce_motion", false))
	return false


func _get_palette() -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null("/root/Palette")


func _get_game_state() -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null("/root/GameState")


func _get_audio() -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null(^"/root/Audio")


func _play_sfx(id: StringName) -> void:
	var audio: Node = _get_audio()
	if audio != null and audio.has_method("play_sfx"):
		audio.call("play_sfx", id)


func _is_night_mode() -> bool:
	var palette_node: Node = _get_palette()
	if palette_node != null and palette_node.has_method("is_night"):
		return bool(palette_node.call("is_night"))
	return false


func _palette_color(key: String) -> Color:
	var palette_node: Node = _get_palette()
	if palette_node != null and palette_node.has_method("color"):
		var col: Variant = palette_node.call("color", key)
		if col is Color:
			return col as Color
	var day_dict: Dictionary = PaletteScript.DAY
	if day_dict.has(key):
		var day_col: Variant = day_dict[key]
		if day_col is Color:
			return day_col as Color
	var night_dict: Dictionary = PaletteScript.NIGHT
	if night_dict.has(key):
		var night_col: Variant = night_dict[key]
		if night_col is Color:
			return night_col as Color
	return Color.WHITE
