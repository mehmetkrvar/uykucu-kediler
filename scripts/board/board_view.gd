class_name BoardView
extends Control

## Visual renderer for a Shikaku cat puzzle board.
## Draws the room-themed board floor, grid lines, room obstacles, ambient steam,
## patterned pastel blankets, and drag preview rect in _draw().
## CatView child Controls are positioned over their cells so cats draw on top.

const BoardLayoutScript = preload("res://scripts/board/board_layout.gd")
const CatViewScript = preload("res://scripts/board/cat_view.gd")
const BoardStateScript = preload("res://scripts/core/board_state.gd")
const LevelDataScript = preload("res://scripts/core/level_data.gd")
const CatDataScript = preload("res://scripts/core/cat_data.gd")
const BlanketScript = preload("res://scripts/core/blanket.gd")
const DragLogicScript = preload("res://scripts/core/drag_logic.gd")
const RuleCheckerScript = preload("res://scripts/core/rule_checker.gd")
const SolverScript = preload("res://scripts/core/solver.gd")
const RoomThemeScript = preload("res://scripts/core/room_theme.gd")
const PaletteScript = preload("res://scripts/autoload/palette.gd")
const BoardDecorScript = preload("res://scripts/board/board_decor.gd")
const ArtAssetsScript = preload("res://scripts/core/art_assets.gd")
const RoomEffectsScript = preload("res://scripts/board/room_effects.gd")

signal layout_changed

const INNER_PADDING: float = 12.0
const BLANKET_INSET: float = 3.0
const FLOOR_CORNER_RADIUS: float = 18.0
const BLANKET_CORNER_RADIUS: float = 14.0
const PATTERN_COUNT: int = 6

const PLACE_ANIM_SEC: float = 0.3
const REMOVE_ANIM_SEC: float = 0.3
const PLACE_RIPPLE_SEC: float = 0.4
const INVALID_FLASH_SEC: float = 0.35
const REDUCE_MOTION_ANIM_SEC: float = 0.12
const CLEAR_STAGGER_SEC: float = 0.03
const PUFF_COUNT: int = 7
const HINT_PULSE_SPEED: float = 3.2
const MISTAKE_DELAY_SEC: float = 1.5
const MISTAKE_DELAY_MS: int = 1500
const OBSTACLE_WIGGLE_SEC: float = 0.35
const OBSTACLE_WIGGLE_REDUCE_SEC: float = 0.22
const OBSTACLE_HOP_RATIO: float = 0.06
const OBSTACLE_TILT_MAX_RAD: float = 8.0 * PI / 180.0
const STEAM_CYCLE_TEAPOT_SEC: float = 2.4
const STEAM_CYCLE_CUP_SEC: float = 2.1
const TEAPOT_STEAM_OFFSETS: Array[Vector2] = [
	Vector2(-0.35, 0.39),
	Vector2(-0.31, 0.37),
	Vector2(-0.02, 0.28),
]
const TEAPOT_STEAM_PHASES: Array[float] = [0.0, 0.46, 0.24]
const TEAPOT_STEAM_RISES: Array[float] = [0.62, 0.56, 0.46]
const TEAPOT_STEAM_SCALES: Array[float] = [1.0, 0.88, 0.78]
const MIRROR_DOT_SPACING: float = 11.0
const MIRROR_SPARKLE_CYCLE_SEC: float = 5.4
const MIRROR_SPARKLE_COUNT: int = 5


class _PlaceAnim:
	extends RefCounted

	var elapsed: float = 0.0
	var duration: float = 0.4
	var reduce_motion: bool = false


class _RemoveGhost:
	extends RefCounted

	var blanket_id: int = 0
	var rect: Rect2i = Rect2i()
	var color_index: int = 0
	var fixed: bool = false
	var verdict: int = 0
	var elapsed: float = 0.0
	var duration: float = 0.3
	var reduce_motion: bool = false
	var puff_origins: PackedVector2Array = PackedVector2Array()
	var puff_dirs: PackedVector2Array = PackedVector2Array()
	var puff_radii: PackedFloat32Array = PackedFloat32Array()
	var puff_travels: PackedFloat32Array = PackedFloat32Array()


class _InvalidFlash:
	extends RefCounted

	var rect: Rect2i = Rect2i()
	var elapsed: float = 0.0
	var duration: float = 0.35


class _CatCandidates:
	extends RefCounted

	var rects: Array[Rect2i] = []


class _ObstacleWiggle:
	extends RefCounted

	var elapsed: float = 0.0
	var duration: float = 0.35
	var reduce_motion: bool = false
	var tilt_sign: float = 1.0


class _SteamSource:
	extends RefCounted

	var cell: Vector2i = Vector2i.ZERO
	var is_teapot: bool = true
	var phase: float = 0.0

var state: BoardStateScript = null
var layout: BoardLayoutScript = null
var high_contrast_grid: bool = false:
	set(value):
		if high_contrast_grid != value:
			high_contrast_grid = value
			queue_redraw()
var preview_rect: Rect2i = Rect2i():
	set(value):
		if preview_rect != value:
			preview_rect = value
			queue_redraw()
var _preview_status: int = DragLogicScript.Status.OK
var preview_status: int:
	get:
		return _preview_status
	set(value):
		if _preview_status != value:
			_preview_status = value
			queue_redraw()
var preview_valid: bool:
	get:
		return _preview_status != DragLogicScript.Status.BLOCKED
	set(value):
		var mapped: int = DragLogicScript.Status.OK if value else DragLogicScript.Status.BLOCKED
		if _preview_status != mapped:
			_preview_status = mapped
			queue_redraw()
var hint_rect: Rect2i = Rect2i():
	set(value):
		if hint_rect != value:
			hint_rect = value
			if _has_hint_rect():
				_hint_pulse_time = 0.0
			_sync_processing()
			_request_redraw()
var hint_cat: Vector2i = Vector2i(-1, -1):
	set(value):
		if hint_cat != value:
			hint_cat = value
			if _has_hint_cat():
				_hint_pulse_time = 0.0
			_sync_processing()
			_request_redraw()
var show_mistakes: bool = false:
	set(value):
		if show_mistakes != value:
			show_mistakes = value
			_refresh_mistakes()
			_request_redraw()
var sure_glow: bool = false:
	set(value):
		if sure_glow != value:
			sure_glow = value
			if sure_glow:
				if _sure_glow_dirty:
					_recompute_sure_glow()
			else:
				_sure_glow_cats.clear()
				_sure_glow_dirty = true
			_request_redraw()
var room_index: int = 0:
	set(value):
		if room_index != value:
			room_index = value
			_rebuild_steam_sources()
			_sync_room_effects(true)
			_sync_processing()
			_request_redraw()
## Day 23: Screen-reader / keyboard traversal highlight cell (-1,-1 = hidden).
var focused_cell: Vector2i = Vector2i(-1, -1):
	set(value):
		if focused_cell != value:
			focused_cell = value
			_request_redraw()

var _cat_views: Dictionary[Vector2i, CatViewScript] = {}
var _known_blankets: Array[BlanketScript] = []
var _place_anims: Dictionary[int, _PlaceAnim] = {}
var _remove_ghosts: Array[_RemoveGhost] = []
var _invalid_flashes: Array[_InvalidFlash] = []
var _obstacle_wiggles: Dictionary[Vector2i, _ObstacleWiggle] = {}
var _steam_sources: Array[_SteamSource] = []
var _effect_time: float = 0.0
var _has_mirror_axis: bool = false
var _mirror_axis_time: float = 0.0
var _hint_pulse_time: float = 0.0
var _redraw_requests: int = 0
var _mistake_timer: Timer = null
var _blanket_placed_ms: Dictionary[int, int] = {}
var _mistake_marked: Dictionary[int, bool] = {}
var _base_candidates: Dictionary[Vector2i, _CatCandidates] = {}
var _base_candidates_built: bool = false
var _sure_glow_cats: Dictionary[Vector2i, bool] = {}
var _sure_glow_dirty: bool = true
var _sure_glow_recompute_count: int = 0
var _room_effects: RoomEffectsScript = null
var _fx_effect: StringName = &""
var _fx_rect: Rect2 = Rect2()
var _fx_cell_size: float = 0.0
var _camera_tween: Tween = null
var _camera_active: bool = false


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_PASS
	set_process(false)
	# Day 16: ambient room effect layer, added before CatView children so it draws above the board's
	# own drawing and below every CatView.
	_room_effects = RoomEffectsScript.new()
	_room_effects.name = "RoomEffects"
	_room_effects.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_room_effects)
	_room_effects.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_PASS
	if not resized.is_connected(_on_resized):
		resized.connect(_on_resized)
	_mistake_timer = Timer.new()
	_mistake_timer.name = "MistakeTimer"
	_mistake_timer.one_shot = true
	_mistake_timer.timeout.connect(_on_mistake_timer_timeout)
	add_child(_mistake_timer)
	var palette_node: Node = _get_palette()
	if palette_node != null and palette_node.has_signal("theme_changed"):
		if not palette_node.theme_changed.is_connected(_on_theme_changed):
			palette_node.theme_changed.connect(_on_theme_changed)
	if state != null:
		_rebuild_steam_sources()
		_recompute_layout()
	_refresh_mistakes()
	_sync_processing()


func _exit_tree() -> void:
	set_process(false)
	_kill_camera_tween()
	if _mistake_timer != null:
		_mistake_timer.stop()
	if state != null and state.changed.is_connected(_on_state_changed):
		state.changed.disconnect(_on_state_changed)
	var palette_node: Node = _get_palette()
	if palette_node != null and palette_node.has_signal("theme_changed"):
		if palette_node.theme_changed.is_connected(_on_theme_changed):
			palette_node.theme_changed.disconnect(_on_theme_changed)


func _process(delta: float) -> void:
	var dt: float = maxf(delta, 0.0)

	var expired_place_ids: Array[int] = []
	for bid: int in _place_anims.keys():
		var anim: _PlaceAnim = _place_anims[bid]
		anim.elapsed += dt
		if anim.elapsed >= anim.duration:
			expired_place_ids.append(bid)
	for bid: int in expired_place_ids:
		_place_anims.erase(bid)

	for i: int in range(_remove_ghosts.size() - 1, -1, -1):
		var ghost: _RemoveGhost = _remove_ghosts[i]
		ghost.elapsed += dt
		if ghost.elapsed >= ghost.duration:
			_remove_ghosts.remove_at(i)

	for i: int in range(_invalid_flashes.size() - 1, -1, -1):
		var flash: _InvalidFlash = _invalid_flashes[i]
		flash.elapsed += dt
		if flash.elapsed >= flash.duration:
			_invalid_flashes.remove_at(i)

	var expired_wiggles: Array[Vector2i] = []
	for cell: Vector2i in _obstacle_wiggles.keys():
		var wiggle: _ObstacleWiggle = _obstacle_wiggles[cell]
		wiggle.elapsed += dt
		if wiggle.elapsed >= wiggle.duration:
			expired_wiggles.append(cell)
	for cell: Vector2i in expired_wiggles:
		_obstacle_wiggles.erase(cell)

	if _is_hint_pulsing():
		_hint_pulse_time += dt

	if is_effect_running():
		_effect_time += dt

	if _is_mirror_shimmer_running():
		_mirror_axis_time += dt

	_request_redraw()
	_sync_processing()


func set_board(s: BoardStateScript) -> void:
	if state != null and state.changed.is_connected(_on_state_changed):
		state.changed.disconnect(_on_state_changed)

	for pos: Vector2i in _cat_views.keys():
		var old_view: CatViewScript = _cat_views[pos]
		if is_instance_valid(old_view):
			remove_child(old_view)
			old_view.queue_free()
	_cat_views.clear()
	_clear_animations()
	_steam_sources.clear()
	_effect_time = 0.0
	_has_mirror_axis = false
	_mirror_axis_time = 0.0
	hint_rect = Rect2i()
	hint_cat = Vector2i(-1, -1)
	_hint_pulse_time = 0.0
	_blanket_placed_ms.clear()
	_mistake_marked.clear()
	if _mistake_timer != null:
		_mistake_timer.stop()
	_base_candidates.clear()
	_base_candidates_built = false
	_sure_glow_cats.clear()
	_sure_glow_dirty = true

	state = s
	if state == null or state.level == null:
		_known_blankets.clear()
		layout = null
		_sync_room_effects(true)
		_sync_processing()
		queue_redraw()
		return

	_snapshot_blankets()
	for b: BlanketScript in state.blankets:
		if b != null:
			_blanket_placed_ms[b.get_instance_id()] = -1

	if not state.changed.is_connected(_on_state_changed):
		state.changed.connect(_on_state_changed)

	if _room_effects != null and _room_effects.get_parent() == self:
		move_child(_room_effects, 0)

	for cat_data: CatDataScript in state.level.cats:
		var cv: CatViewScript = CatViewScript.new()
		cv.name = "Cat_%d_%d" % [cat_data.pos.x, cat_data.pos.y]
		cv.setup(cat_data)
		_apply_cat_view_accents(cv, cat_data, state.level)
		add_child(cv)
		_cat_views[cat_data.pos] = cv

	_has_mirror_axis = _detect_mirror_axis()
	_rebuild_steam_sources()
	_refresh_mistakes()
	if sure_glow:
		_recompute_sure_glow()
	_recompute_layout(true)
	_sync_processing()


## Day 16: the ambient room effect layer (dust, pollen, snow, sakura...), below the cat views.
func room_effects() -> RoomEffectsScript:
	return _room_effects


func is_animating() -> bool:
	return (
		not _place_anims.is_empty()
		or not _remove_ghosts.is_empty()
		or not _invalid_flashes.is_empty()
		or not _obstacle_wiggles.is_empty()
		or _is_hint_pulsing()
	)


func wiggle_obstacle(cell: Vector2i) -> void:
	if state == null or state.level == null:
		return
	if state.level.cell(cell) != LevelDataScript.CELL_OBSTACLE:
		return
	var reduced: bool = _should_reduce_motion()
	var tilt_sign: float = 1.0 if ((cell.x + cell.y) % 2 == 0) else -1.0
	if _obstacle_wiggles.has(cell):
		tilt_sign = -_obstacle_wiggles[cell].tilt_sign
	var wiggle: _ObstacleWiggle = _ObstacleWiggle.new()
	wiggle.elapsed = 0.0
	wiggle.duration = OBSTACLE_WIGGLE_REDUCE_SEC if reduced else OBSTACLE_WIGGLE_SEC
	wiggle.reduce_motion = reduced
	wiggle.tilt_sign = tilt_sign
	_obstacle_wiggles[cell] = wiggle
	_sync_processing()
	_request_redraw()


func bump_obstacles(rect: Rect2i) -> void:
	if state == null or state.level == null:
		return
	if rect.size.x <= 0 or rect.size.y <= 0:
		return
	var x0: int = maxi(rect.position.x, 0)
	var y0: int = maxi(rect.position.y, 0)
	var x1: int = mini(rect.position.x + rect.size.x, state.level.width)
	var y1: int = mini(rect.position.y + rect.size.y, state.level.height)
	for y: int in range(y0, y1):
		for x: int in range(x0, x1):
			var p: Vector2i = Vector2i(x, y)
			if state.level.cell(p) == LevelDataScript.CELL_OBSTACLE:
				wiggle_obstacle(p)


func obstacle_cells() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if state == null or state.level == null:
		return out
	var level: LevelDataScript = state.level
	for y: int in range(level.height):
		for x: int in range(level.width):
			var p: Vector2i = Vector2i(x, y)
			if level.cell(p) == LevelDataScript.CELL_OBSTACLE:
				out.append(p)
	return out


func is_obstacle_animating() -> bool:
	return not _obstacle_wiggles.is_empty()


func is_effect_running() -> bool:
	if _steam_sources.is_empty():
		return false
	if RoomThemeScript.effect(room_index) != RoomThemeScript.EFFECT_STEAM:
		return false
	if _should_reduce_motion():
		return false
	return true


func has_mirror_axis() -> bool:
	return _has_mirror_axis


func is_mistake_marked(b: BlanketScript) -> bool:
	if b == null or not show_mistakes:
		return false
	return _mistake_marked.has(b.get_instance_id())


func sure_glow_cats() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for pos: Vector2i in _sure_glow_cats.keys():
		out.append(pos)
	return out


func is_sure_glow_cat(p: Vector2i) -> bool:
	return sure_glow and _sure_glow_cats.has(p)


func flash_invalid(r: Rect2i) -> void:
	if r.size.x <= 0 or r.size.y <= 0:
		return
	for existing: _InvalidFlash in _invalid_flashes:
		if existing.rect == r:
			existing.elapsed = 0.0
			existing.duration = INVALID_FLASH_SEC
			_sync_processing()
			queue_redraw()
			return
	var flash: _InvalidFlash = _InvalidFlash.new()
	flash.rect = r
	flash.elapsed = 0.0
	flash.duration = INVALID_FLASH_SEC
	_invalid_flashes.append(flash)
	_sync_processing()
	queue_redraw()


func play_wave(order: Array[Rect2i], step: float = 0.06) -> void:
	if state == null or order.is_empty():
		return
	var reduced: bool = _should_reduce_motion()
	var eff_step: float = 0.0 if reduced else maxf(step, 0.0)
	var anim_dur: float = REDUCE_MOTION_ANIM_SEC if reduced else maxf(PLACE_ANIM_SEC, PLACE_RIPPLE_SEC)
	var seen_ids: Dictionary[int, bool] = {}
	var wave_idx: int = 0
	for r: Rect2i in order:
		for b: BlanketScript in state.blankets:
			if b == null or b.rect != r:
				continue
			var bid: int = b.get_instance_id()
			if seen_ids.has(bid):
				break
			seen_ids[bid] = true
			var anim: _PlaceAnim = _PlaceAnim.new()
			anim.elapsed = -float(wave_idx) * eff_step
			anim.duration = anim_dur
			anim.reduce_motion = reduced
			_place_anims[bid] = anim
			wave_idx += 1
			break
	if wave_idx > 0:
		_sync_processing()
		_request_redraw()


func cat_view_at(p: Vector2i) -> CatViewScript:
	if _cat_views.has(p):
		return _cat_views[p]
	return null


func cell_center_local(c: Vector2i) -> Vector2:
	if layout == null:
		return Vector2.ZERO
	return layout.cell_rect(c).get_center()


## Day 24 (design 4.5e): applies pinch-zoom scale & pan offset cleanly inside BoardArea.
func set_camera(z: float, pan: Vector2) -> void:
	_kill_camera_tween()
	_camera_active = z > 1.01
	pivot_offset = Vector2.ZERO
	scale = Vector2(z, z)
	position = pan if _camera_active else Vector2.ZERO


## Resets BoardView back to 1x fitted view (smoothly unless reduce_motion or animated=false).
func reset_camera(animated: bool = true) -> void:
	_kill_camera_tween()
	_camera_active = false
	pivot_offset = Vector2.ZERO
	if not animated or _should_reduce_motion() or not is_inside_tree():
		scale = Vector2.ONE
		position = Vector2.ZERO
		return
	_camera_tween = create_tween()
	_camera_tween.set_parallel(true)
	_camera_tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_camera_tween.tween_property(self, "scale", Vector2.ONE, 0.18)
	_camera_tween.tween_property(self, "position", Vector2.ZERO, 0.18)


func _kill_camera_tween() -> void:
	if _camera_tween != null and _camera_tween.is_valid():
		_camera_tween.kill()
	_camera_tween = null


func _on_resized() -> void:
	_recompute_layout()


func _on_state_changed() -> void:
	if state == null:
		_clear_animations()
		_steam_sources.clear()
		_has_mirror_axis = false
		_mirror_axis_time = 0.0
		_known_blankets.clear()
		_blanket_placed_ms.clear()
		_mistake_marked.clear()
		if _mistake_timer != null:
			_mistake_timer.stop()
		_base_candidates.clear()
		_base_candidates_built = false
		_sure_glow_cats.clear()
		_sure_glow_dirty = true
		_sync_processing()
		queue_redraw()
		return

	var prev_ids: Dictionary[int, bool] = {}
	for prev_b: BlanketScript in _known_blankets:
		if prev_b != null:
			prev_ids[prev_b.get_instance_id()] = true

	var curr_ids: Dictionary[int, bool] = {}
	var added_blankets: Array[BlanketScript] = []
	for curr_b: BlanketScript in state.blankets:
		if curr_b == null:
			continue
		var cid: int = curr_b.get_instance_id()
		curr_ids[cid] = true
		if not prev_ids.has(cid):
			added_blankets.append(curr_b)

	var removed_blankets: Array[BlanketScript] = []
	for prev_b: BlanketScript in _known_blankets:
		if prev_b == null:
			continue
		var pid: int = prev_b.get_instance_id()
		if not curr_ids.has(pid):
			removed_blankets.append(prev_b)

	var reduced: bool = _should_reduce_motion()
	var now_ms: int = Time.get_ticks_msec()

	if not removed_blankets.is_empty():
		if removed_blankets.size() > 1 and not reduced:
			removed_blankets.sort_custom(func(a: BlanketScript, b: BlanketScript) -> bool:
				if a.rect.position.y != b.rect.position.y:
					return a.rect.position.y < b.rect.position.y
				return a.rect.position.x < b.rect.position.x
			)
		for i: int in range(removed_blankets.size()):
			var rem_b: BlanketScript = removed_blankets[i]
			var rem_id: int = rem_b.get_instance_id()
			_place_anims.erase(rem_id)
			_blanket_placed_ms.erase(rem_id)
			_mistake_marked.erase(rem_id)
			var stagger: float = float(i) * CLEAR_STAGGER_SEC if (removed_blankets.size() > 1 and not reduced) else 0.0
			_spawn_remove_ghost(rem_b, stagger, reduced)

	for add_b: BlanketScript in added_blankets:
		var add_id: int = add_b.get_instance_id()
		_cancel_ghost_for_blanket(add_id)
		_blanket_placed_ms[add_id] = now_ms
		_mistake_marked.erase(add_id)
		var anim: _PlaceAnim = _PlaceAnim.new()
		anim.elapsed = 0.0
		anim.reduce_motion = reduced
		anim.duration = REDUCE_MOTION_ANIM_SEC if reduced else maxf(PLACE_ANIM_SEC, PLACE_RIPPLE_SEC)
		_place_anims[add_id] = anim

	_snapshot_blankets()
	_refresh_mistakes()
	if sure_glow:
		_recompute_sure_glow()
	else:
		_sure_glow_dirty = true
	_sync_processing()
	queue_redraw()


func _has_hint_rect() -> bool:
	return hint_rect.size.x > 0 and hint_rect.size.y > 0


func _has_hint_cat() -> bool:
	return hint_cat.x >= 0 and hint_cat.y >= 0


func _is_hint_pulsing() -> bool:
	return (_has_hint_rect() or _has_hint_cat()) and not _should_reduce_motion()


func _is_wrong_blanket(b: BlanketScript) -> bool:
	if b == null or b.fixed or state == null or state.level == null:
		return false
	if state.level.solution.is_empty():
		return false
	return not state.level.solution.has(b.rect)


func _refresh_mistakes() -> void:
	_mistake_marked.clear()
	if _mistake_timer != null:
		_mistake_timer.stop()
	if not show_mistakes or state == null or state.level == null:
		return
	if state.level.solution.is_empty():
		return

	var now_ms: int = Time.get_ticks_msec()
	var next_wait_ms: int = -1
	for b: BlanketScript in state.blankets:
		if not _is_wrong_blanket(b):
			continue
		var bid: int = b.get_instance_id()
		var placed_ms: int = int(_blanket_placed_ms.get(bid, -1))
		if placed_ms < 0:
			_mistake_marked[bid] = true
			continue
		var age_ms: int = now_ms - placed_ms
		if age_ms >= MISTAKE_DELAY_MS:
			_mistake_marked[bid] = true
		else:
			var rem_ms: int = MISTAKE_DELAY_MS - age_ms
			if next_wait_ms < 0 or rem_ms < next_wait_ms:
				next_wait_ms = rem_ms

	if next_wait_ms > 0 and _mistake_timer != null and _mistake_timer.is_inside_tree():
		_mistake_timer.start(maxf(float(next_wait_ms) / 1000.0, 0.01))


func _on_mistake_timer_timeout() -> void:
	_refresh_mistakes()
	_request_redraw()


func _request_redraw() -> void:
	_redraw_requests += 1
	queue_redraw()


func _ensure_base_candidates() -> void:
	if _base_candidates_built:
		return
	_base_candidates.clear()
	_base_candidates_built = true
	if state == null or state.level == null:
		return
	for cat: CatDataScript in state.level.cats:
		if cat == null:
			continue
		var entry: _CatCandidates = _CatCandidates.new()
		entry.rects = SolverScript.candidates(state.level, cat)
		_base_candidates[cat.pos] = entry


func _recompute_sure_glow() -> void:
	_sure_glow_cats.clear()
	_sure_glow_dirty = false
	_sure_glow_recompute_count += 1
	if not sure_glow or state == null or state.level == null:
		return
	_ensure_base_candidates()
	for cat: CatDataScript in state.level.cats:
		if cat == null:
			continue
		if state.blanket_at(cat.pos) != null:
			continue
		if not _base_candidates.has(cat.pos):
			continue
		var entry: _CatCandidates = _base_candidates[cat.pos]
		var valid_count: int = 0
		for cand: Rect2i in entry.rects:
			var overlaps_any: bool = false
			for b: BlanketScript in state.blankets:
				if b != null and b.overlaps(cand):
					overlaps_any = true
					break
			if not overlaps_any:
				valid_count += 1
				if valid_count > 1:
					break
		if valid_count == 1:
			_sure_glow_cats[cat.pos] = true


func _snapshot_blankets() -> void:
	_known_blankets.clear()
	if state == null:
		return
	for b: BlanketScript in state.blankets:
		if b != null:
			_known_blankets.append(b)


func _clear_animations() -> void:
	_place_anims.clear()
	_remove_ghosts.clear()
	_invalid_flashes.clear()
	_obstacle_wiggles.clear()


func _sync_processing() -> void:
	set_process(is_animating() or is_effect_running() or _is_mirror_shimmer_running())


func _is_mirror_shimmer_running() -> bool:
	return _has_mirror_axis and not _should_reduce_motion()


func _detect_mirror_axis() -> bool:
	if state == null or state.level == null:
		return false
	for cat_data: CatDataScript in state.level.cats:
		if cat_data != null and cat_data.kind == CatDataScript.Kind.MIRROR:
			return true
	return false


func _apply_cat_view_accents(cv: CatViewScript, cat_data: CatDataScript, level: LevelDataScript) -> void:
	if cv == null or cat_data == null:
		return
	var is_paired_kind: bool = (
		cat_data.kind == CatDataScript.Kind.TWIN
		or cat_data.kind == CatDataScript.Kind.KITTEN
		or cat_data.kind == CatDataScript.Kind.MOTHER
		or cat_data.kind == CatDataScript.Kind.MIRROR
	)
	if is_paired_kind and cat_data.group > 0:
		cv.pair_color = CatViewScript.pair_color_for(cat_data.group)
	else:
		cv.pair_color = Color(0.0, 0.0, 0.0, 0.0)
	if cat_data.kind == CatDataScript.Kind.MIRROR and level != null and level.width > 0:
		var mid_x: float = float(level.width - 1) * 0.5
		if float(cat_data.pos.x) < mid_x:
			cv.mirror_side = 1
		elif float(cat_data.pos.x) > mid_x:
			cv.mirror_side = -1
		else:
			cv.mirror_side = 0
	else:
		cv.mirror_side = 0


func _rebuild_steam_sources() -> void:
	_steam_sources.clear()
	if state == null or state.level == null:
		return
	if RoomThemeScript.effect(room_index) != RoomThemeScript.EFFECT_STEAM:
		return
	var level: LevelDataScript = state.level
	for y: int in range(level.height):
		for x: int in range(level.width):
			var p: Vector2i = Vector2i(x, y)
			if level.cell(p) != LevelDataScript.CELL_OBSTACLE:
				continue
			var style: StringName = RoomThemeScript.obstacle_style_at(room_index, p)
			if style != RoomThemeScript.OBSTACLE_TEAPOT and style != RoomThemeScript.OBSTACLE_CUP:
				continue
			var src: _SteamSource = _SteamSource.new()
			src.cell = p
			src.is_teapot = (style == RoomThemeScript.OBSTACLE_TEAPOT)
			src.phase = float(posmod(p.x * 73 + p.y * 137 + 19, 1000)) / 1000.0
			_steam_sources.append(src)


func _spawn_remove_ghost(b: BlanketScript, stagger_delay: float, reduced: bool) -> void:
	if b == null or b.rect.size.x <= 0 or b.rect.size.y <= 0:
		return
	var ghost: _RemoveGhost = _RemoveGhost.new()
	ghost.blanket_id = b.get_instance_id()
	ghost.rect = b.rect
	ghost.color_index = b.color_index
	ghost.fixed = b.fixed
	ghost.verdict = RuleCheckerScript.blanket_verdict(state, b)
	ghost.elapsed = -stagger_delay
	ghost.duration = REDUCE_MOTION_ANIM_SEC if reduced else REMOVE_ANIM_SEC
	ghost.reduce_motion = reduced
	if not reduced:
		_populate_ghost_puffs(ghost)
	_remove_ghosts.append(ghost)


func _populate_ghost_puffs(ghost: _RemoveGhost) -> void:
	var r: Rect2i = ghost.rect
	var seed_val: int = (
		r.position.x * 31
		+ r.position.y * 17
		+ r.size.x * 7
		+ r.size.y * 13
		+ ghost.color_index * 5
	)
	var base_angle: float = float(posmod(seed_val, 360)) * (PI / 180.0)
	ghost.puff_origins.resize(PUFF_COUNT)
	ghost.puff_dirs.resize(PUFF_COUNT)
	ghost.puff_radii.resize(PUFF_COUNT)
	ghost.puff_travels.resize(PUFF_COUNT)
	for i: int in range(PUFF_COUNT):
		var frac: float = float(i) / float(PUFF_COUNT)
		var jitter: float = sin(float(i * 3 + seed_val)) * 0.22
		var ang: float = base_angle + frac * TAU + jitter
		var dir_vec: Vector2 = Vector2(cos(ang), sin(ang))
		var edge_dist: float = 0.62 + 0.20 * cos(float(i * 5 + seed_val))
		ghost.puff_origins[i] = dir_vec * edge_dist
		ghost.puff_dirs[i] = dir_vec
		ghost.puff_radii[i] = 0.13 + 0.05 * (0.5 + 0.5 * sin(float(i * 7 + seed_val)))
		ghost.puff_travels[i] = 0.30 + 0.16 * (0.5 + 0.5 * cos(float(i * 11 + seed_val)))


func _cancel_ghost_for_blanket(blanket_id: int) -> void:
	for i: int in range(_remove_ghosts.size() - 1, -1, -1):
		if _remove_ghosts[i].blanket_id == blanket_id:
			_remove_ghosts.remove_at(i)


func _should_reduce_motion() -> bool:
	if not is_inside_tree():
		return false
	var sm: Node = get_node_or_null("/root/SaveManager")
	if sm != null and sm.has_method("get_value"):
		return bool(sm.call("get_value", "settings.reduce_motion", false))
	return false


func _on_theme_changed(_is_night: bool) -> void:
	_sync_room_effects(true)
	queue_redraw()


## Passes the room's ambient effect, the board rect and the cell size to the RoomEffects layer.
## force = false skips the call when nothing changed (a resize to the same layout keeps the effect running).
## EFFECT_STEAM stays BoardView's own (RoomEffects draws nothing for it).
func _sync_room_effects(force: bool) -> void:
	if _room_effects == null:
		return
	var effect: StringName = RoomThemeScript.EFFECT_NONE
	var board_r: Rect2 = Rect2()
	var cs: float = 0.0
	if state != null and state.level != null and layout != null and layout.cell_size > 0.0:
		effect = RoomThemeScript.effect(room_index)
		board_r = layout.board_rect()
		cs = layout.cell_size
	if not force and effect == _fx_effect and board_r == _fx_rect and is_equal_approx(cs, _fx_cell_size):
		return
	_fx_effect = effect
	_fx_rect = board_r
	_fx_cell_size = cs
	_room_effects.setup(effect, board_r, cs)


func _recompute_layout(force_effects: bool = false) -> void:
	if state == null or state.level == null:
		return
	var avail_size: Vector2 = Vector2(
		maxf(size.x - INNER_PADDING * 2.0, 0.0),
		maxf(size.y - INNER_PADDING * 2.0, 0.0)
	)
	var available: Rect2 = Rect2(Vector2(INNER_PADDING, INNER_PADDING), avail_size)
	layout = BoardLayoutScript.fit(Vector2i(state.level.width, state.level.height), available)
	_position_cat_views()
	_sync_room_effects(force_effects)
	layout_changed.emit()
	queue_redraw()


func _position_cat_views() -> void:
	if layout == null:
		return
	for pos: Vector2i in _cat_views.keys():
		var cv: CatViewScript = _cat_views[pos]
		if is_instance_valid(cv):
			var r: Rect2 = layout.cell_rect(pos)
			cv.position = r.position
			cv.size = r.size
			cv.queue_redraw()


func _get_palette() -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null("/root/Palette")


func _palette_color(key: String, fallback: Color) -> Color:
	var palette_node: Node = _get_palette()
	if palette_node != null and palette_node.has_method("color"):
		return palette_node.call("color", key) as Color
	return fallback


func _palette_blanket_color(index: int) -> Color:
	var palette_node: Node = _get_palette()
	if palette_node != null and palette_node.has_method("blanket_color"):
		return palette_node.call("blanket_color", index) as Color
	return Color("#FFB49A")


func _is_night_mode() -> bool:
	var palette_node: Node = _get_palette()
	if palette_node != null and palette_node.has_method("is_night"):
		return bool(palette_node.call("is_night"))
	return false


func _outline_color() -> Color:
	var palette_node: Node = _get_palette()
	if palette_node != null:
		var day_dict: Variant = palette_node.get("DAY")
		if day_dict is Dictionary and (day_dict as Dictionary).has("text"):
			return (day_dict as Dictionary)["text"] as Color
	return Color("#4A3B32")


func _lamp_color() -> Color:
	var palette_node: Node = _get_palette()
	if palette_node != null:
		var night_dict: Variant = palette_node.get("NIGHT")
		if night_dict is Dictionary and (night_dict as Dictionary).has("lamp"):
			return (night_dict as Dictionary)["lamp"] as Color
	return PaletteScript.NIGHT["lamp"]


func _draw() -> void:
	if state == null or state.level == null or layout == null or layout.cell_size <= 0.0:
		return

	var level: LevelDataScript = state.level
	var is_night: bool = _is_night_mode()
	var grid_col: Color = _palette_color("grid", Color("#F3E3CC"))
	var text_col: Color = _palette_color("text", Color("#4A3B32"))
	var outline: Color = _outline_color()

	_draw_floor(level, grid_col, outline, is_night)
	_draw_grid_lines(level, text_col, is_night)
	_draw_mirror_axis(level, is_night)
	_draw_obstacles(level, outline, is_night)
	_draw_steam(is_night)
	_draw_remove_ghost_bodies(outline, text_col, is_night)
	_draw_blankets(outline, text_col, is_night)
	_draw_sure_glow(is_night)
	_draw_hint_rect(is_night)
	_draw_hint_cat(is_night)
	_draw_remove_ghost_puffs(is_night)
	_draw_preview(is_night)
	_draw_invalid_flashes(is_night)
	_draw_focused_cell(is_night)


func _has_void_cells(level: LevelDataScript) -> bool:
	for y: int in range(level.height):
		for x: int in range(level.width):
			if level.cell(Vector2i(x, y)) == LevelDataScript.CELL_VOID:
				return true
	return false


func _draw_floor(level: LevelDataScript, grid_col: Color, outline: Color, is_night: bool) -> void:
	var b_rect: Rect2 = layout.board_rect()
	var rad: float = minf(FLOOR_CORNER_RADIUS, layout.cell_size * 0.28)
	var has_voids: bool = _has_void_cells(level)
	var floor_style: StringName = RoomThemeScript.floor_style(room_index)
	var floor_cols: PackedColorArray = RoomThemeScript.floor_colors(room_index, is_night)

	# Soft ambient shadow beneath the board (or per-cell when the board has cutout void cells).
	var shadow_col: Color = Color(0.05, 0.04, 0.12, 0.24) if is_night else Color(outline.r, outline.g, outline.b, 0.09)
	if not has_voids:
		var shadow_rect: Rect2 = b_rect.grow(3.0)
		shadow_rect.position.y += 5.0
		draw_colored_polygon(_rounded_rect_points(shadow_rect, rad + 2.0, rad + 2.0, rad + 2.0, rad + 2.0), shadow_col)
	else:
		for y: int in range(level.height):
			for x: int in range(level.width):
				var p: Vector2i = Vector2i(x, y)
				if level.cell(p) == LevelDataScript.CELL_VOID:
					continue
				var sr: Rect2 = layout.cell_rect(p)
				sr.position.y += 5.0
				var sr_rad: Vector4 = _cell_outer_radii(level, p, rad)
				draw_colored_polygon(_rounded_rect_points(sr, sr_rad.x, sr_rad.y, sr_rad.z, sr_rad.w), shadow_col)

	# Illustrated floor tiles across all 9 rooms via unified BoardDecor.
	for y: int in range(level.height):
		for x: int in range(level.width):
			var p: Vector2i = Vector2i(x, y)
			if level.cell(p) == LevelDataScript.CELL_VOID:
				continue
			var r: Rect2 = layout.cell_rect(p)
			var c_rad: Vector4 = _cell_outer_radii(level, p, rad)
			var mask: int = _cell_edge_mask(level, p)
			BoardDecorScript.draw_floor_cell(self, floor_style, r, p, floor_cols, c_rad, is_night, mask, room_index)

	var border_col: Color = Color("#19132B") if is_night else Color("#4A3B32")
	if not has_voids:
		var border_pts: PackedVector2Array = _rounded_rect_points(b_rect, rad, rad, rad, rad)
		draw_polyline(_close_polyline(border_pts), border_col, 4.0, true)
	else:
		for y: int in range(level.height):
			for x: int in range(level.width):
				var p: Vector2i = Vector2i(x, y)
				if level.cell(p) == LevelDataScript.CELL_VOID:
					continue
				var cr: Rect2 = layout.cell_rect(p)
				if not level.in_bounds(p + Vector2i(0, -1)) or level.cell(p + Vector2i(0, -1)) == LevelDataScript.CELL_VOID:
					draw_line(Vector2(cr.position.x, cr.position.y), Vector2(cr.end.x, cr.position.y), border_col, 4.0, true)
				if not level.in_bounds(p + Vector2i(0, 1)) or level.cell(p + Vector2i(0, 1)) == LevelDataScript.CELL_VOID:
					draw_line(Vector2(cr.position.x, cr.end.y), Vector2(cr.end.x, cr.end.y), border_col, 4.0, true)
				if not level.in_bounds(p + Vector2i(-1, 0)) or level.cell(p + Vector2i(-1, 0)) == LevelDataScript.CELL_VOID:
					draw_line(Vector2(cr.position.x, cr.position.y), Vector2(cr.position.x, cr.end.y), border_col, 4.0, true)
				if not level.in_bounds(p + Vector2i(1, 0)) or level.cell(p + Vector2i(1, 0)) == LevelDataScript.CELL_VOID:
					draw_line(Vector2(cr.end.x, cr.position.y), Vector2(cr.end.x, cr.end.y), border_col, 4.0, true)


func _cell_edge_mask(level: LevelDataScript, p: Vector2i) -> int:
	var mask: int = 0
	var offsets: Array[Vector2i] = [
		Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0),
		Vector2i(1, -1), Vector2i(1, 1), Vector2i(-1, 1), Vector2i(-1, -1),
	]
	var bits: Array[int] = [
		BoardDecorScript.EDGE_TOP, BoardDecorScript.EDGE_RIGHT, BoardDecorScript.EDGE_BOTTOM,
		BoardDecorScript.EDGE_LEFT, BoardDecorScript.EDGE_TOP_RIGHT, BoardDecorScript.EDGE_BOTTOM_RIGHT,
		BoardDecorScript.EDGE_BOTTOM_LEFT, BoardDecorScript.EDGE_TOP_LEFT,
	]
	for i: int in range(offsets.size()):
		if level.cell(p + offsets[i]) == LevelDataScript.CELL_VOID:
			mask |= bits[i]
	return mask


func _cell_outer_radii(level: LevelDataScript, p: Vector2i, radius: float) -> Vector4:
	var up_void: bool = level.cell(p + Vector2i(0, -1)) == LevelDataScript.CELL_VOID
	var dn_void: bool = level.cell(p + Vector2i(0, 1)) == LevelDataScript.CELL_VOID
	var lf_void: bool = level.cell(p + Vector2i(-1, 0)) == LevelDataScript.CELL_VOID
	var rt_void: bool = level.cell(p + Vector2i(1, 0)) == LevelDataScript.CELL_VOID
	return Vector4(
		radius if (up_void and lf_void) else 0.0,
		radius if (up_void and rt_void) else 0.0,
		radius if (dn_void and rt_void) else 0.0,
		radius if (dn_void and lf_void) else 0.0
	)


func _draw_grid_lines(level: LevelDataScript, text_col: Color, is_night: bool) -> void:
	var line_alpha: float = 0.56 if high_contrast_grid else (0.18 if is_night else 0.16)
	var line_w: float = 2.4 if high_contrast_grid else 1.5
	var line_col: Color = Color(text_col.r, text_col.g, text_col.b, line_alpha)

	# Draw interior cell boundaries between pairs of non-void cells.
	for y: int in range(level.height):
		for x: int in range(level.width):
			var p: Vector2i = Vector2i(x, y)
			if level.cell(p) == LevelDataScript.CELL_VOID:
				continue
			var r: Rect2 = layout.cell_rect(p)
			if x + 1 < level.width and level.cell(Vector2i(x + 1, y)) != LevelDataScript.CELL_VOID:
				var vx: float = r.end.x
				draw_line(Vector2(vx, r.position.y), Vector2(vx, r.end.y), line_col, line_w, true)
			if y + 1 < level.height and level.cell(Vector2i(x, y + 1)) != LevelDataScript.CELL_VOID:
				var hy: float = r.end.y
				draw_line(Vector2(r.position.x, hy), Vector2(r.end.x, hy), line_col, line_w, true)


func _draw_focused_cell(is_night: bool) -> void:
	if state == null or state.level == null or layout == null:
		return
	if not state.level.in_bounds(focused_cell):
		return
	var r: Rect2 = layout.cell_rect(focused_cell).grow(-2.0)
	if r.size.x <= 4.0 or r.size.y <= 4.0:
		return
	var ring_col: Color = _lamp_color() if is_night else _palette_color("text", Color("#4A3B32"))
	var halo_col: Color = Color(1.0, 1.0, 1.0, 0.78) if not is_night else Color(0.15, 0.12, 0.25, 0.78)
	draw_rect(r.grow(1.5), halo_col, false, 5.5, true)
	draw_rect(r, ring_col, false, 3.0, true)


func _axis_row_visible(level: LevelDataScript, row_y: int) -> bool:
	if level == null or row_y < 0 or row_y >= level.height or level.width <= 0:
		return false
	var half_col: int = level.width >> 1
	if level.width % 2 == 1:
		return level.cell(Vector2i(half_col, row_y)) != LevelDataScript.CELL_VOID
	return (
		level.cell(Vector2i(half_col - 1, row_y)) != LevelDataScript.CELL_VOID
		or level.cell(Vector2i(half_col, row_y)) != LevelDataScript.CELL_VOID
	)


func _draw_mirror_axis(level: LevelDataScript, is_night: bool) -> void:
	if not _has_mirror_axis or level == null or layout == null or layout.cell_size <= 0.0:
		return
	var br: Rect2 = layout.board_rect()
	if br.size.x <= 4.0 or br.size.y <= 8.0:
		return

	var axis_x: float = br.position.x + br.size.x * 0.5
	var reduced: bool = _should_reduce_motion()
	var shimmer_base: Color
	var spark_core: Color
	if is_night:
		shimmer_base = _lamp_color().lerp(Color("#D4C8FF"), 0.52)
		spark_core = Color("#FAF7FF")
	else:
		shimmer_base = Color("#8D7CC7")
		spark_core = Color("#FFFDF9")

	# Faint vertical shimmer band on non-void rows along the board centre.
	var glow_w: float = clampf(layout.cell_size * 0.085, 4.0, 8.5)
	var glow_col: Color = Color(shimmer_base.r, shimmer_base.g, shimmer_base.b, 0.11 if is_night else 0.09)
	for row_y: int in range(level.height):
		if not _axis_row_visible(level, row_y):
			continue
		var seg_y0: float = layout.origin.y + float(row_y) * layout.cell_size
		var seg_y1: float = seg_y0 + layout.cell_size
		draw_line(Vector2(axis_x, seg_y0), Vector2(axis_x, seg_y1), glow_col, glow_w, true)

	# Faint dotted line along the board's vertical middle.
	var y_start: float = br.position.y + 5.0
	var y_end: float = br.end.y - 5.0
	var dot_r: float = clampf(layout.cell_size * 0.027, 1.7, 2.9)
	var y_pos: float = y_start
	while y_pos <= y_end:
		var row_y: int = clampi(int(floorf((y_pos - layout.origin.y) / layout.cell_size)), 0, level.height - 1)
		if _axis_row_visible(level, row_y):
			var wave: float = 1.0 if reduced else (0.76 + 0.24 * sin(y_pos * 0.048 - _mirror_axis_time * 2.4))
			var halo_a: float = (0.20 if is_night else 0.18) * wave
			var dot_a: float = (0.58 if is_night else 0.52) * wave
			var pt: Vector2 = Vector2(axis_x, y_pos)
			draw_circle(pt, dot_r + 1.5, Color(shimmer_base.r, shimmer_base.g, shimmer_base.b, halo_a))
			draw_circle(pt, dot_r, Color(shimmer_base.r, shimmer_base.g, shimmer_base.b, dot_a))
		y_pos += MIRROR_DOT_SPACING

	if reduced:
		return

	# Small 4-point sparkles drifting gently upward along the mirror line.
	var span_y: float = maxf(y_end - y_start, 1.0)
	var sp_count: int = clampi(int(roundf(span_y / 95.0)), 3, MIRROR_SPARKLE_COUNT + 2)
	for i: int in range(sp_count):
		var phase: float = float(i) / float(sp_count)
		var u: float = fposmod(_mirror_axis_time / MIRROR_SPARKLE_CYCLE_SEC + phase, 1.0)
		var sy: float = lerpf(y_end, y_start, u)
		var row_y: int = clampi(int(floorf((sy - layout.origin.y) / layout.cell_size)), 0, level.height - 1)
		if not _axis_row_visible(level, row_y):
			continue
		var env: float = sin(u * PI)
		var twinkle: float = 0.72 + 0.28 * sin(_mirror_axis_time * 3.8 + float(i) * 1.9)
		var alpha: float = env * twinkle * (0.78 if is_night else 0.70)
		if alpha <= 0.02:
			continue
		var weave_x: float = sin(u * TAU * 1.5 + float(i) * 2.1) * clampf(layout.cell_size * 0.032, 1.5, 3.2)
		var sp_c: Vector2 = Vector2(axis_x + weave_x, sy)
		var sp_r: float = clampf(layout.cell_size * 0.068, 3.8, 6.8) * lerpf(0.76, 1.12, twinkle)
		draw_circle(sp_c, sp_r * 0.85, Color(shimmer_base.r, shimmer_base.g, shimmer_base.b, alpha * 0.30))
		_draw_mirror_sparkle_star(
			sp_c,
			sp_r,
			sp_r * 0.32,
			Color(shimmer_base.r, shimmer_base.g, shimmer_base.b, alpha)
		)
		draw_circle(sp_c, maxf(sp_r * 0.24, 1.1), Color(spark_core.r, spark_core.g, spark_core.b, alpha * 0.90))


func _draw_mirror_sparkle_star(center: Vector2, outer_r: float, inner_r: float, col: Color) -> void:
	var pts: PackedVector2Array = PackedVector2Array()
	pts.resize(8)
	for i: int in range(8):
		var ang: float = float(i) * (PI * 0.25) - PI * 0.5
		var rad: float = outer_r if (i % 2 == 0) else inner_r
		pts[i] = center + Vector2(cos(ang) * rad, sin(ang) * rad)
	draw_colored_polygon(pts, col)


func _draw_obstacles(level: LevelDataScript, outline: Color, is_night: bool) -> void:
	for y: int in range(level.height):
		for x: int in range(level.width):
			var p: Vector2i = Vector2i(x, y)
			if level.cell(p) != LevelDataScript.CELL_OBSTACLE:
				continue
			var cell_r: Rect2 = layout.cell_rect(p)
			var s: float = minf(cell_r.size.x, cell_r.size.y)
			if s <= 4.0:
				continue

			_draw_obstacle_tile_base(cell_r, outline, is_night)

			var anim: _ObstacleWiggle = _obstacle_wiggles.get(p, null)
			var flash_alpha: float = 0.0
			var has_xform: bool = false
			if anim != null:
				if anim.reduce_motion:
					var rt: float = clampf(anim.elapsed / maxf(anim.duration, 0.001), 0.0, 1.0)
					flash_alpha = sin(rt * PI) * (0.28 if is_night else 0.36)
				else:
					var t: float = clampf(anim.elapsed / maxf(anim.duration, 0.001), 0.0, 1.0)
					var decay: float = pow(1.0 - t, 1.35)
					var wave: float = sin(t * TAU * 1.5) * decay * anim.tilt_sign
					var ang: float = wave * OBSTACLE_TILT_MAX_RAD
					var hop_y: float = -sin(t * PI) * s * OBSTACLE_HOP_RATIO
					var pivot: Vector2 = Vector2(cell_r.get_center().x, cell_r.end.y - s * 0.14 + hop_y)
					var xf: Transform2D = (
						Transform2D(0.0, pivot)
						* Transform2D(ang, Vector2.ZERO)
						* Transform2D(0.0, -pivot)
					)
					draw_set_transform_matrix(xf)
					has_xform = true

			var style: StringName = RoomThemeScript.obstacle_style_at(room_index, p)
			var variant: int = posmod(p.x * 7 + p.y * 13 + (p.x >> 1) * 3, 1024)
			BoardDecorScript.draw_obstacle(self, style, cell_r, outline, is_night, variant)

			if has_xform:
				draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

			if flash_alpha > 0.004:
				_draw_obstacle_flash(cell_r, flash_alpha, is_night)


func _draw_obstacle_tile_base(cell_r: Rect2, outline: Color, is_night: bool) -> void:
	var s: float = minf(cell_r.size.x, cell_r.size.y)
	var inset: float = minf(4.0, s * 0.08)
	var inset_r: Rect2 = cell_r.grow(-inset)
	if inset_r.size.x <= 2.0 or inset_r.size.y <= 2.0:
		return
	var tile_rad: float = minf(10.0, s * 0.14)
	var tile_tint: Color = Color(outline.r, outline.g, outline.b, 0.14 if is_night else 0.065)
	draw_colored_polygon(_rounded_rect_points(inset_r, tile_rad, tile_rad, tile_rad, tile_rad), tile_tint)


func _draw_obstacle_flash(cell_r: Rect2, flash_alpha: float, is_night: bool) -> void:
	var s: float = minf(cell_r.size.x, cell_r.size.y)
	var inset: float = minf(4.0, s * 0.08)
	var inset_r: Rect2 = cell_r.grow(-inset)
	if inset_r.size.x <= 2.0 or inset_r.size.y <= 2.0:
		return
	var tile_rad: float = minf(10.0, s * 0.14)
	var flash_base: Color = _lamp_color().lightened(0.35) if is_night else Color(1.0, 0.99, 0.94)
	var flash_col: Color = Color(flash_base.r, flash_base.g, flash_base.b, flash_alpha)
	draw_colored_polygon(_rounded_rect_points(inset_r, tile_rad, tile_rad, tile_rad, tile_rad), flash_col)


func _draw_steam(is_night: bool) -> void:
	if _steam_sources.is_empty():
		return
	if RoomThemeScript.effect(room_index) != RoomThemeScript.EFFECT_STEAM:
		return

	var reduced: bool = _should_reduce_motion()
	var wisp_col: Color = Color(0.95, 0.94, 1.0) if is_night else Color(1.0, 0.99, 0.97)
	var max_alpha: float = 0.54 if is_night else 0.66

	for src: _SteamSource in _steam_sources:
		if not state.level.in_bounds(src.cell):
			continue
		var cell_r: Rect2 = layout.cell_rect(src.cell)
		var s: float = minf(cell_r.size.x, cell_r.size.y)
		if s <= 4.0:
			continue
		var cx: float = cell_r.get_center().x
		var top_y: float = cell_r.position.y + (cell_r.size.y - s) * 0.5

		if reduced:
			var static_origin: Vector2 = (
				Vector2(cx - s * 0.33, top_y + s * 0.39)
				if src.is_teapot
				else Vector2(cx, top_y + s * 0.41)
			)
			var static_h: float = s * (0.34 if src.is_teapot else 0.24)
			var static_sway: float = s * (0.055 if src.is_teapot else 0.04)
			var static_w: float = clampf(s * (0.032 if src.is_teapot else 0.025), 1.4, 3.6)
			_draw_steam_wisp(
				static_origin,
				static_h,
				static_sway,
				src.phase * TAU,
				static_w,
				wisp_col,
				0.30 if is_night else 0.36
			)
			continue

		if src.is_teapot:
			for i: int in range(TEAPOT_STEAM_OFFSETS.size()):
				var u: float = fposmod(
					_effect_time / STEAM_CYCLE_TEAPOT_SEC + src.phase + TEAPOT_STEAM_PHASES[i],
					1.0
				)
				var env: float = sin(u * PI) * pow(1.0 - u, 0.45)
				var scale_f: float = TEAPOT_STEAM_SCALES[i]
				var alpha: float = env * max_alpha * scale_f
				if alpha <= 0.01:
					continue
				var off: Vector2 = TEAPOT_STEAM_OFFSETS[i]
				var base_pt: Vector2 = Vector2(cx + off.x * s, top_y + off.y * s)
				var rise_y: float = u * s * TEAPOT_STEAM_RISES[i]
				var drift_x: float = (-0.06 if i < 2 else 0.03) * s * u
				var origin_pt: Vector2 = base_pt + Vector2(drift_x, -rise_y)
				var wisp_h: float = s * lerpf(0.14, 0.24, u) * scale_f
				var sway: float = s * 0.055 * lerpf(0.6, 1.3, u)
				var width: float = clampf(s * 0.034, 1.5, 4.0) * lerpf(0.75, 1.35, u) * scale_f
				var curl_phase: float = src.phase * TAU + float(i) * 2.1 + u * 4.5
				_draw_steam_wisp(origin_pt, wisp_h, sway, curl_phase, width, wisp_col, alpha)
		else:
			var u: float = fposmod(_effect_time / STEAM_CYCLE_CUP_SEC + src.phase, 1.0)
			var env: float = sin(u * PI) * pow(1.0 - u, 0.45)
			var alpha: float = env * max_alpha * 0.82
			if alpha <= 0.01:
				continue
			var base_pt: Vector2 = Vector2(cx, top_y + s * 0.41)
			var rise_y: float = u * s * 0.48
			var origin_pt: Vector2 = base_pt + Vector2(sin(u * PI) * s * 0.025, -rise_y)
			var wisp_h: float = s * lerpf(0.11, 0.19, u)
			var sway: float = s * 0.042 * lerpf(0.6, 1.25, u)
			var width: float = clampf(s * 0.026, 1.3, 3.2) * lerpf(0.75, 1.3, u)
			var curl_phase: float = src.phase * TAU + u * 4.0
			_draw_steam_wisp(origin_pt, wisp_h, sway, curl_phase, width, wisp_col, alpha)


func _draw_steam_wisp(
	bottom: Vector2,
	height: float,
	sway: float,
	curl_phase: float,
	width: float,
	col: Color,
	alpha: float
) -> void:
	if height <= 1.0 or alpha <= 0.005:
		return
	var pts: PackedVector2Array = PackedVector2Array()
	var segs: int = 8
	for i: int in range(segs + 1):
		var t: float = float(i) / float(segs)
		var x_off: float = sin(t * PI * 1.65 + curl_phase) * sway * (0.45 + 0.55 * t)
		pts.append(Vector2(bottom.x + x_off, bottom.y - t * height))
	var halo_col: Color = Color(col.r, col.g, col.b, alpha * 0.36)
	var core_col: Color = Color(col.r, col.g, col.b, alpha)
	draw_polyline(pts, halo_col, width * 2.1, true)
	draw_polyline(pts, core_col, width, true)


func _draw_remove_ghost_bodies(outline: Color, text_col: Color, is_night: bool) -> void:
	for ghost: _RemoveGhost in _remove_ghosts:
		var ghost_scale: float = 1.0
		var ghost_alpha: float = 1.0
		if ghost.elapsed >= 0.0:
			var t: float = clampf(ghost.elapsed / maxf(ghost.duration, 0.001), 0.0, 1.0)
			if ghost.reduce_motion:
				ghost_scale = 1.0
				ghost_alpha = 1.0 - t
			else:
				var ease_t: float = 1.0 - (1.0 - t) * (1.0 - t)
				ghost_scale = lerpf(1.0, 0.6, ease_t)
				ghost_alpha = pow(1.0 - t, 1.25)
		_draw_single_blanket(
			ghost.rect,
			ghost.color_index,
			ghost.fixed,
			ghost.verdict,
			outline,
			text_col,
			is_night,
			ghost_scale,
			ghost_alpha,
			-1.0,
			0.0
		)


func _draw_remove_ghost_puffs(is_night: bool) -> void:
	if _remove_ghosts.is_empty():
		return
	for ghost: _RemoveGhost in _remove_ghosts:
		if ghost.reduce_motion or ghost.elapsed < 0.0 or ghost.puff_origins.is_empty():
			continue
		var u: float = clampf(ghost.elapsed / maxf(ghost.duration, 0.001), 0.0, 1.0)
		var ease_out: float = 1.0 - pow(1.0 - u, 2.0)
		var frame_idx: int = clampi(int(u * 3.0), 0, 2)
		var ptex: Texture2D = ArtAssetsScript.poof(frame_idx)
		var alpha: float = (1.0 - u) * (0.85 if is_night else 0.94)
		if alpha <= 0.01:
			continue
		var tint: Color = Color(0.92, 0.90, 0.98, alpha) if is_night else Color(1.0, 1.0, 1.0, alpha)
		var count: int = mini(ghost.puff_origins.size(), ghost.puff_dirs.size())
		for i: int in range(count):
			var travel: float = ghost.puff_travels[i] if i < ghost.puff_travels.size() else 28.0
			var base_r: float = ghost.puff_radii[i] if i < ghost.puff_radii.size() else 8.0
			var pos: Vector2 = ghost.puff_origins[i] + ghost.puff_dirs[i] * (travel * ease_out)
			var sz: float = maxf(18.0, base_r * lerpf(2.2, 3.8, u))
			var pr: Rect2 = Rect2(pos - Vector2(sz, sz) * 0.5, Vector2(sz, sz))
			if ptex != null:
				ArtAssetsScript.draw_contain(self, ptex, pr, tint)
			else:
				draw_circle(pos, base_r * lerpf(0.7, 1.4, u), Color(1.0, 0.98, 0.94, alpha * 0.7))


func _draw_blankets(outline: Color, text_col: Color, is_night: bool) -> void:
	for b: BlanketScript in state.blankets:
		if b == null or b.rect.size.x <= 0 or b.rect.size.y <= 0:
			continue
		var verdict: int = RuleCheckerScript.blanket_verdict(state, b)
		var anim_scale: float = 1.0
		var anim_alpha: float = 1.0
		var ripple_t: float = -1.0
		var ripple_elapsed: float = 0.0
		var bid: int = b.get_instance_id()
		if _place_anims.has(bid):
			var anim: _PlaceAnim = _place_anims[bid]
			if anim.elapsed >= 0.0:
				if anim.reduce_motion:
					anim_alpha = clampf(anim.elapsed / maxf(anim.duration, 0.001), 0.0, 1.0)
				else:
					var st: float = clampf(anim.elapsed / PLACE_ANIM_SEC, 0.0, 1.0)
					anim_scale = lerpf(0.9, 1.0, _ease_out_back(st))
					anim_alpha = lerpf(0.72, 1.0, clampf(st / 0.35, 0.0, 1.0))
					if anim.elapsed < PLACE_RIPPLE_SEC:
						ripple_t = clampf(anim.elapsed / PLACE_RIPPLE_SEC, 0.0, 1.0)
						ripple_elapsed = anim.elapsed
		var show_mistake_edge: bool = show_mistakes and _mistake_marked.has(bid)
		_draw_single_blanket(
			b.rect,
			b.color_index,
			b.fixed,
			verdict,
			outline,
			text_col,
			is_night,
			anim_scale,
			anim_alpha,
			ripple_t,
			ripple_elapsed,
			show_mistake_edge
		)


func _draw_single_blanket(
	rect_grid: Rect2i,
	color_index: int,
	fixed: bool,
	verdict: int,
	outline: Color,
	text_col: Color,
	is_night: bool,
	anim_scale: float = 1.0,
	anim_alpha: float = 1.0,
	ripple_t: float = -1.0,
	ripple_elapsed: float = 0.0,
	show_mistake_edge: bool = false
) -> void:
	var raw_r: Rect2 = layout.rect_to_local(rect_grid).grow(-BLANKET_INSET)
	if raw_r.size.x <= 4.0 or raw_r.size.y <= 4.0:
		return
	var clamped_alpha: float = clampf(anim_alpha, 0.0, 1.0)
	if clamped_alpha <= 0.005:
		return

	var has_no_cat: bool = (verdict == RuleCheckerScript.Verdict.NO_CAT)
	var has_mystery: bool = false
	if state != null:
		for c_data: CatDataScript in state.cats_in(rect_grid):
			if c_data.kind == CatDataScript.Kind.MYSTERY:
				has_mystery = true
				break

	var r: Rect2 = raw_r
	if not is_equal_approx(anim_scale, 1.0):
		var c: Vector2 = raw_r.get_center()
		var ns: Vector2 = raw_r.size * anim_scale
		r = Rect2(c - ns * 0.5, ns)
	if ripple_t >= 0.0 and ripple_t < 1.0:
		var swell: float = sin(ripple_elapsed * 20.0) * (1.0 - ripple_t) * minf(2.6, minf(r.size.x, r.size.y) * 0.02)
		r = r.grow(swell)

	var rad: float = minf(BLANKET_CORNER_RADIUS, minf(r.size.x, r.size.y) * 0.24)
	var shadow_r: Rect2 = r
	shadow_r.position.y += 3.0
	var shadow_col: Color = Color(
		outline.r, outline.g, outline.b, (0.20 if is_night else 0.11) * clamped_alpha
	)
	draw_colored_polygon(_rounded_rect_points(shadow_r, rad, rad, rad, rad), shadow_col)

	var is_wrong: bool = (
		verdict == RuleCheckerScript.Verdict.WRONG_AREA
		or verdict == RuleCheckerScript.Verdict.WRONG_SHAPE
		or verdict == RuleCheckerScript.Verdict.RULE_BROKEN
		or verdict == RuleCheckerScript.Verdict.MULTI_CAT
	)
	var tex: Texture2D = null
	if show_mistake_edge or (is_wrong and verdict == RuleCheckerScript.Verdict.MULTI_CAT):
		tex = ArtAssetsScript.blanket_state("error")
	elif has_mystery and not fixed:
		tex = ArtAssetsScript.blanket_state("mystery")
	else:
		tex = ArtAssetsScript.blanket(color_index)

	var night_tint: Color = Color(0.84, 0.82, 0.90, clamped_alpha) if is_night else Color(1.0, 1.0, 1.0, clamped_alpha)
	if has_no_cat:
		night_tint = Color(night_tint.r * 0.88, night_tint.g * 0.88, night_tint.b * 0.90, clamped_alpha * 0.82)
	elif is_wrong and not show_mistake_edge:
		night_tint = Color(night_tint.r * 0.94, night_tint.g * 0.90, night_tint.b * 0.90, clamped_alpha * 0.92)

	var min_side: float = minf(r.size.x, r.size.y)
	var q_px: int = clampi(int(roundf(min_side / 16.0)) * 16, 64, 240)
	var margin: float = minf(26.0, min_side * 0.25)
	if tex != null:
		var fit_tex: Texture2D = ArtAssetsScript.sized_texture(tex, q_px, true)
		ArtAssetsScript.draw_nine_patch(self, fit_tex, r, margin, night_tint, false)
	else:
		var base_col: Color = _palette_blanket_color(color_index)
		base_col.a = clamped_alpha
		draw_colored_polygon(_rounded_rect_points(r, rad, rad, rad, rad), base_col)

	if has_no_cat and not show_mistake_edge:
		var hint_tex: Texture2D = ArtAssetsScript.blanket_state("hint")
		if hint_tex != null:
			var no_cat_tint: Color = Color(text_col.r, text_col.g, text_col.b, 0.36 * clamped_alpha)
			ArtAssetsScript.draw_nine_patch(self, hint_tex, r.grow(-2.0), minf(18.0, margin), no_cat_tint, false)
	if fixed:
		var pts: PackedVector2Array = _rounded_rect_points(r.grow(-1.0), rad, rad, rad, rad)
		draw_polyline(_close_polyline(pts), Color(outline.r, outline.g, outline.b, 0.32 * clamped_alpha), 2.4, true)


func _draw_sure_glow(is_night: bool) -> void:
	if not sure_glow or _sure_glow_cats.is_empty():
		return
	var pos_col: Color = _palette_color("positive", Color("#7BC47F"))
	var lamp_col: Color = _lamp_color()
	var glow_col: Color = pos_col.lerp(lamp_col, 0.42 if is_night else 0.35)
	var base_r: float = layout.cell_size * 0.43

	for cat_pos: Vector2i in _sure_glow_cats.keys():
		if not state.level.in_bounds(cat_pos):
			continue
		var cell_r: Rect2 = layout.cell_rect(cat_pos)
		var center: Vector2 = cell_r.get_center() + Vector2(0.0, cell_r.size.y * 0.06)
		var outer_a: float = 0.22 if is_night else 0.20
		var mid_a: float = 0.26 if is_night else 0.22
		var rim_a: float = 0.50 if is_night else 0.44
		draw_circle(center, base_r * 1.06, Color(glow_col.r, glow_col.g, glow_col.b, outer_a))
		draw_circle(center, base_r * 0.78, Color(glow_col.r, glow_col.g, glow_col.b, mid_a))
		draw_arc(center, base_r * 0.92, 0.0, TAU, 32, Color(glow_col.r, glow_col.g, glow_col.b, rim_a), 2.2, true)


func _draw_hint_rect(is_night: bool) -> void:
	if not _has_hint_rect():
		return
	var hr: Rect2 = layout.rect_to_local(hint_rect).grow(-BLANKET_INSET)
	if hr.size.x <= 4.0 or hr.size.y <= 4.0:
		return
	var pulse: float = 0.72 + 0.28 * sin(_hint_pulse_time * HINT_PULSE_SPEED) if _is_hint_pulsing() else 0.88
	var lamp: Color = _lamp_color()
	var rad: float = minf(BLANKET_CORNER_RADIUS, minf(hr.size.x, hr.size.y) * 0.24)
	var pts: PackedVector2Array = _rounded_rect_points(hr, rad, rad, rad, rad)
	var glow_a: float = (0.14 if is_night else 0.16) * pulse
	draw_colored_polygon(pts, Color(lamp.r, lamp.g, lamp.b, glow_a))

	var htex: Texture2D = ArtAssetsScript.blanket_state("hint")
	if htex != null:
		var margin: float = minf(24.0, minf(hr.size.x, hr.size.y) * 0.28)
		ArtAssetsScript.draw_nine_patch(self, htex, hr, margin, Color(1.0, 1.0, 1.0, 0.85 * pulse), false)
	else:
		var closed_pts: PackedVector2Array = _close_polyline(pts)
		draw_polyline(closed_pts, Color(lamp.r, lamp.g, lamp.b, 0.90 * pulse), 3.4, true)


func _draw_hint_cat(is_night: bool) -> void:
	if not _has_hint_cat() or not state.level.in_bounds(hint_cat):
		return
	var cell_r: Rect2 = layout.cell_rect(hint_cat)
	var center: Vector2 = cell_r.get_center() + Vector2(0.0, cell_r.size.y * 0.07)
	var pulse: float = 0.65 if _should_reduce_motion() else (0.5 + 0.5 * sin(_hint_pulse_time * HINT_PULSE_SPEED))
	var ring_r: float = layout.cell_size * lerpf(0.39, 0.425, pulse)
	var lamp_col: Color = _lamp_color()
	var outline: Color = _outline_color()
	var ring_core: Color = lamp_col.lightened(0.28) if is_night else lamp_col.darkened(0.06)

	draw_circle(center, ring_r * 1.14, Color(lamp_col.r, lamp_col.g, lamp_col.b, lerpf(0.14, 0.26, pulse)))
	draw_circle(center, ring_r * 0.86, Color(lamp_col.r, lamp_col.g, lamp_col.b, lerpf(0.16, 0.28, pulse)))
	if not is_night:
		draw_arc(center, ring_r, 0.0, TAU, 36, Color(outline.r, outline.g, outline.b, lerpf(0.18, 0.28, pulse)), 5.8, true)
	draw_arc(center, ring_r, 0.0, TAU, 36, Color(lamp_col.r, lamp_col.g, lamp_col.b, lerpf(0.38, 0.60, pulse)), lerpf(6.4, 8.2, pulse), true)
	draw_arc(center, ring_r, 0.0, TAU, 36, Color(ring_core.r, ring_core.g, ring_core.b, lerpf(0.86, 1.0, pulse)), lerpf(3.0, 3.8, pulse), true)


func _draw_dotted_rounded_rect(
	rect: Rect2,
	radius: float,
	color: Color,
	halo_color: Color,
	dot_radius: float,
	spacing: float
) -> void:
	var pts: PackedVector2Array = _close_polyline(
		_rounded_rect_points(rect, radius, radius, radius, radius)
	)
	if pts.size() < 2:
		return

	var seg_count: int = pts.size() - 1
	var seg_lens: PackedFloat32Array = PackedFloat32Array()
	seg_lens.resize(seg_count)
	var total_len: float = 0.0
	for i: int in range(seg_count):
		var seg_l: float = pts[i].distance_to(pts[i + 1])
		seg_lens[i] = seg_l
		total_len += seg_l
	if total_len <= 1.0:
		return

	var dot_count: int = maxi(int(roundf(total_len / maxf(spacing, 4.0))), 8)
	var step: float = total_len / float(dot_count)
	var seg_idx: int = 0
	var seg_start_dist: float = 0.0

	for k: int in range(dot_count):
		var target_dist: float = float(k) * step
		while seg_idx < seg_count - 1 and seg_start_dist + seg_lens[seg_idx] < target_dist:
			seg_start_dist += seg_lens[seg_idx]
			seg_idx += 1
		var seg_l: float = seg_lens[seg_idx]
		var local_t: float = 0.0
		if seg_l > 0.0001:
			local_t = clampf((target_dist - seg_start_dist) / seg_l, 0.0, 1.0)
		var pt: Vector2 = pts[seg_idx].lerp(pts[seg_idx + 1], local_t)
		draw_circle(pt, dot_radius + 1.3, halo_color)
		draw_circle(pt, dot_radius, color)


func _draw_invalid_flashes(is_night: bool) -> void:
	if _invalid_flashes.is_empty():
		return
	var warn_col: Color = _palette_color("warning", Color("#E57373"))
	for flash: _InvalidFlash in _invalid_flashes:
		var fr: Rect2 = layout.rect_to_local(flash.rect).grow(-BLANKET_INSET)
		if fr.size.x <= 4.0 or fr.size.y <= 4.0:
			continue
		var t: float = clampf(flash.elapsed / maxf(flash.duration, 0.001), 0.0, 1.0)
		var fade: float = (1.0 - t) * (1.0 - t)
		if fade <= 0.004:
			continue
		var rad: float = minf(BLANKET_CORNER_RADIUS, minf(fr.size.x, fr.size.y) * 0.24)
		var pts: PackedVector2Array = _rounded_rect_points(fr, rad, rad, rad, rad)
		var closed_pts: PackedVector2Array = _close_polyline(pts)
		var fill_col: Color = Color(warn_col.r, warn_col.g, warn_col.b, (0.34 if is_night else 0.30) * fade)
		var halo_col: Color = Color(warn_col.r, warn_col.g, warn_col.b, (0.28 if is_night else 0.24) * fade)
		var border_col: Color = Color(warn_col.r, warn_col.g, warn_col.b, (0.92 if is_night else 0.88) * fade)
		draw_colored_polygon(pts, fill_col)
		draw_polyline(closed_pts, halo_col, 6.5, true)
		draw_polyline(closed_pts, border_col, 3.4, true)


func _ease_out_back(t: float) -> float:
	var c1: float = 4.15
	var c3: float = c1 + 1.0
	var u: float = t - 1.0
	return 1.0 + c3 * u * u * u + c1 * u * u


func _preview_color_index(r: Rect2i) -> int:
	if state == null:
		return 0
	var color_count: int = BoardStateScript.COLOR_COUNT
	var neighbor_counts: Array[int] = []
	neighbor_counts.resize(color_count)
	neighbor_counts.fill(0)

	var removed: Array[BlanketScript] = []
	var probe: BlanketScript = BlanketScript.new(r)
	for b: BlanketScript in state.blankets:
		if b == null:
			continue
		if b.overlaps(r):
			removed.append(b)
		elif probe.touches_edge(b.rect):
			var c: int = posmod(b.color_index, color_count)
			neighbor_counts[c] += 1

	var avoid_colors: Dictionary[int, bool] = {}
	if removed.size() == 1:
		avoid_colors[posmod(removed[0].color_index, color_count)] = true
	else:
		for b: BlanketScript in removed:
			if b.rect == r:
				avoid_colors[posmod(b.color_index, color_count)] = true

	for c: int in range(color_count):
		if neighbor_counts[c] == 0 and not avoid_colors.has(c):
			return c
	for c: int in range(color_count):
		if neighbor_counts[c] == 0:
			return c

	var best_color: int = 0
	var best_count: int = neighbor_counts[0]
	for c: int in range(1, color_count):
		if neighbor_counts[c] < best_count:
			best_count = neighbor_counts[c]
			best_color = c
	return best_color


func _draw_preview(is_night: bool) -> void:
	if preview_rect.size.x <= 0 or preview_rect.size.y <= 0:
		return
	if _preview_status == DragLogicScript.Status.NONE:
		return

	var pr: Rect2 = layout.rect_to_local(preview_rect).grow(-BLANKET_INSET)
	if pr.size.x <= 4.0 or pr.size.y <= 4.0:
		return

	var rad: float = minf(BLANKET_CORNER_RADIUS, minf(pr.size.x, pr.size.y) * 0.24)
	var pts: PackedVector2Array = _rounded_rect_points(pr, rad, rad, rad, rad)
	var closed_pts: PackedVector2Array = _close_polyline(pts)
	var outline: Color = _outline_color()
	var color_idx: int = _preview_color_index(preview_rect)
	var btex: Texture2D = ArtAssetsScript.blanket(color_idx)
	var margin: float = minf(24.0, minf(pr.size.x, pr.size.y) * 0.28)

	if _preview_status == DragLogicScript.Status.BLOCKED:
		var warn_col: Color = _palette_color("warning", Color("#E57373"))
		if btex != null:
			ArtAssetsScript.draw_nine_patch(self, btex, pr, margin, Color(1.0, 0.72, 0.72, 0.36), false)
		draw_colored_polygon(pts, Color(warn_col.r, warn_col.g, warn_col.b, 0.22))
		draw_polyline(closed_pts, warn_col, 3.6, true)
		return

	if btex != null:
		var pmod: Color = Color(0.90, 0.88, 0.94, 0.56) if is_night else Color(1.0, 1.0, 1.0, 0.54)
		ArtAssetsScript.draw_nine_patch(self, btex, pr, margin, pmod, false)

	match _preview_status:
		DragLogicScript.Status.CORRECT:
			var pos_col: Color = _palette_color("positive", Color("#7BC47F"))
			draw_polyline(closed_pts, Color(pos_col.r, pos_col.g, pos_col.b, 0.24), 7.2, true)
			draw_polyline(closed_pts, pos_col, 4.0, true)
		DragLogicScript.Status.MULTI_CAT:
			var warn_col: Color = _palette_color("warning", Color("#E57373"))
			var htex: Texture2D = ArtAssetsScript.blanket_state("hint")
			if htex != null:
				ArtAssetsScript.draw_nine_patch(self, htex, pr, margin, Color(warn_col.r, warn_col.g, warn_col.b, 0.95), false)
			else:
				draw_polyline(closed_pts, warn_col, 3.4, true)
		_:
			var warm_white: Color = Color(0.96, 0.94, 0.90, 0.92) if is_night else Color(1.0, 0.99, 0.96, 0.96)
			draw_polyline(closed_pts, Color(outline.r, outline.g, outline.b, 0.24), 4.6, true)
			draw_polyline(closed_pts, warm_white, 3.0, true)


func _rounded_rect_points(
	rect: Rect2,
	r_tl: float,
	r_tr: float,
	r_br: float,
	r_bl: float
) -> PackedVector2Array:
	var max_r: float = minf(rect.size.x, rect.size.y) * 0.5
	var tl: float = clampf(r_tl, 0.0, max_r)
	var tr: float = clampf(r_tr, 0.0, max_r)
	var br: float = clampf(r_br, 0.0, max_r)
	var bl: float = clampf(r_bl, 0.0, max_r)

	var pts: PackedVector2Array = PackedVector2Array()
	_append_corner(pts, Vector2(rect.position.x + tl, rect.position.y + tl), tl, PI, PI * 1.5)
	_append_corner(pts, Vector2(rect.end.x - tr, rect.position.y + tr), tr, PI * 1.5, TAU)
	_append_corner(pts, Vector2(rect.end.x - br, rect.end.y - br), br, 0.0, PI * 0.5)
	_append_corner(pts, Vector2(rect.position.x + bl, rect.end.y - bl), bl, PI * 0.5, PI)
	return pts


func _append_corner(
	target: PackedVector2Array,
	center: Vector2,
	radius: float,
	start_angle: float,
	end_angle: float
) -> void:
	if radius <= 0.5:
		target.append(center)
		return
	var segs: int = 6
	for i: int in range(segs + 1):
		var ang: float = lerpf(start_angle, end_angle, float(i) / float(segs))
		target.append(center + Vector2(cos(ang) * radius, sin(ang) * radius))


func _ellipse_points(center: Vector2, rx: float, ry: float, segments: int) -> PackedVector2Array:
	var pts: PackedVector2Array = PackedVector2Array()
	pts.resize(segments)
	for i: int in range(segments):
		var ang: float = float(i) / float(segments) * TAU
		pts[i] = center + Vector2(cos(ang) * rx, sin(ang) * ry)
	return pts


func _close_polyline(pts: PackedVector2Array) -> PackedVector2Array:
	var closed: PackedVector2Array = pts.duplicate()
	if not closed.is_empty():
		closed.append(closed[0])
	return closed
