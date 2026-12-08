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
const AMBIENT_REDRAW_INTERVAL_SEC: float = 1.0 / 24.0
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
			_request_overlay_redraw()
var _preview_status: int = DragLogicScript.Status.OK
var preview_status: int:
	get:
		return _preview_status
	set(value):
		if _preview_status != value:
			_preview_status = value
			_request_overlay_redraw()
var preview_valid: bool:
	get:
		return _preview_status != DragLogicScript.Status.BLOCKED
	set(value):
		var mapped: int = DragLogicScript.Status.OK if value else DragLogicScript.Status.BLOCKED
		if _preview_status != mapped:
			_preview_status = mapped
			_request_overlay_redraw()
var hint_rect: Rect2i = Rect2i():
	set(value):
		if hint_rect != value:
			hint_rect = value
			if _has_hint_rect():
				_hint_pulse_time = 0.0
			_sync_processing()
			_request_overlay_redraw()
var hint_cat: Vector2i = Vector2i(-1, -1):
	set(value):
		if hint_cat != value:
			hint_cat = value
			if _has_hint_cat():
				_hint_pulse_time = 0.0
			_sync_processing()
			_request_overlay_redraw()
var show_mistakes: bool = false:
	set(value):
		if show_mistakes != value:
			show_mistakes = value
			_refresh_mistakes()
			_blankets_dirty = true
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
			_floor_mesh_dirty = true
			_rebuild_steam_sources()
			_sync_room_effects(true)
			_sync_processing()
			_request_redraw()
## Day 23: Screen-reader / keyboard traversal highlight cell (-1,-1 = hidden).
var focused_cell: Vector2i = Vector2i(-1, -1):
	set(value):
		if focused_cell != value:
			focused_cell = value
			_request_overlay_redraw()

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
var _overlay_layer: Control = null
var _badges_layer: Control = null
var _room_effects: RoomEffectsScript = null
var _fx_effect: StringName = &""
var _fx_rect: Rect2 = Rect2()
var _fx_cell_size: float = 0.0
var _camera_tween: Tween = null
var _camera_active: bool = false
var _floor_mesh: ArrayMesh = null
var _floor_mesh_dirty: bool = true
var _grid_lines: PackedVector2Array = PackedVector2Array()
var _grid_lines_dirty: bool = true
var _has_void_cached: bool = false
var _void_cache_dirty: bool = true
var _blanket_verdicts: Dictionary[int, int] = {}
var _static_blanket_meshes: Dictionary = {}
var _blankets_dirty: bool = true
var _ambient_redraw_accum: float = 0.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_PASS
	set_process(false)
	# Lightweight overlay layer for fast-changing visuals (drag preview, steam, mirror axis, hints,
	# puffs, invalid flashes, focus) so dragging & steam never rebuild the floor/grid/blankets!
	_overlay_layer = Control.new()
	_overlay_layer.name = "BoardOverlay"
	_overlay_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay_layer.draw.connect(_on_overlay_draw)
	add_child(_overlay_layer)
	# Day 16: ambient room effect layer, added before CatView children so it draws above the board's
	# own drawing and below every CatView.
	_room_effects = RoomEffectsScript.new()
	_room_effects.name = "RoomEffects"
	_room_effects.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_room_effects)
	_room_effects.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# Batched cat-badge layer rendered strictly after all CatViews (still z_index=0 so popups/loupe stay above).
	_badges_layer = Control.new()
	_badges_layer.name = "BoardBadges"
	_badges_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_badges_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_badges_layer.draw.connect(_on_badges_draw)
	add_child(_badges_layer)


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
	var base_dirty: bool = false
	var overlay_fast_dirty: bool = false

	if not _place_anims.is_empty():
		base_dirty = true
		var expired_place_ids: Array[int] = []
		for bid: int in _place_anims.keys():
			var anim: _PlaceAnim = _place_anims[bid]
			anim.elapsed += dt
			if anim.elapsed >= anim.duration:
				expired_place_ids.append(bid)
		for bid: int in expired_place_ids:
			_place_anims.erase(bid)
			_blankets_dirty = true

	if not _remove_ghosts.is_empty():
		base_dirty = true
		overlay_fast_dirty = true
		for i: int in range(_remove_ghosts.size() - 1, -1, -1):
			var ghost: _RemoveGhost = _remove_ghosts[i]
			ghost.elapsed += dt
			if ghost.elapsed >= ghost.duration:
				_remove_ghosts.remove_at(i)

	if not _invalid_flashes.is_empty():
		overlay_fast_dirty = true
		for i: int in range(_invalid_flashes.size() - 1, -1, -1):
			var flash: _InvalidFlash = _invalid_flashes[i]
			flash.elapsed += dt
			if flash.elapsed >= flash.duration:
				_invalid_flashes.remove_at(i)

	if not _obstacle_wiggles.is_empty():
		base_dirty = true
		var expired_wiggles: Array[Vector2i] = []
		for cell: Vector2i in _obstacle_wiggles.keys():
			var wiggle: _ObstacleWiggle = _obstacle_wiggles[cell]
			wiggle.elapsed += dt
			if wiggle.elapsed >= wiggle.duration:
				expired_wiggles.append(cell)
		for cell: Vector2i in expired_wiggles:
			_obstacle_wiggles.erase(cell)

	var ambient_active: bool = false
	if _is_hint_pulsing():
		_hint_pulse_time += dt
		ambient_active = true

	if is_effect_running():
		_effect_time += dt
		ambient_active = true

	if _is_mirror_shimmer_running():
		_mirror_axis_time += dt
		ambient_active = true

	if base_dirty:
		_request_redraw()
		_ambient_redraw_accum = 0.0
	elif overlay_fast_dirty:
		_request_overlay_redraw()
		_ambient_redraw_accum = 0.0
	elif ambient_active:
		_ambient_redraw_accum += dt
		if _ambient_redraw_accum >= AMBIENT_REDRAW_INTERVAL_SEC:
			_ambient_redraw_accum = 0.0
			_request_overlay_redraw()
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
	_floor_mesh = null
	_floor_mesh_dirty = true
	_grid_lines_dirty = true
	_void_cache_dirty = true
	_blanket_verdicts.clear()
	_static_blanket_meshes.clear()
	_blankets_dirty = true

	state = s
	if state == null or state.level == null:
		_known_blankets.clear()
		layout = null
		_sync_room_effects(true)
		_sync_processing()
		if _badges_layer != null:
			_badges_layer.queue_redraw()
		_request_redraw()
		return

	_snapshot_blankets()
	_refresh_blanket_verdicts()
	for b: BlanketScript in state.blankets:
		if b != null:
			_blanket_placed_ms[b.get_instance_id()] = -1

	if not state.changed.is_connected(_on_state_changed):
		state.changed.connect(_on_state_changed)

	if _overlay_layer != null and _overlay_layer.get_parent() == self:
		move_child(_overlay_layer, 0)
	if _room_effects != null and _room_effects.get_parent() == self:
		move_child(_room_effects, 1 if (_overlay_layer != null and _overlay_layer.get_parent() == self) else 0)

	for cat_data: CatDataScript in state.level.cats:
		var cv: CatViewScript = CatViewScript.new()
		cv.name = "Cat_%d_%d" % [cat_data.pos.x, cat_data.pos.y]
		cv.defer_badge_to_board = true
		cv.badge_visual_changed.connect(_on_cat_badge_changed)
		cv.setup(cat_data)
		var sp: CatSpriteView = cv.sprite_view()
		if sp != null:
			sp.enable_shared_material()
		_apply_cat_view_accents(cv, cat_data, state.level)
		add_child(cv)
		_cat_views[cat_data.pos] = cv

	if _badges_layer != null and _badges_layer.get_parent() == self:
		move_child(_badges_layer, get_child_count() - 1)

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
			_request_overlay_redraw()
			return
	var flash: _InvalidFlash = _InvalidFlash.new()
	flash.rect = r
	flash.elapsed = 0.0
	flash.duration = INVALID_FLASH_SEC
	_invalid_flashes.append(flash)
	_sync_processing()
	_request_overlay_redraw()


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
		_blankets_dirty = true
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
	_refresh_blanket_verdicts()
	_blankets_dirty = true
	_refresh_mistakes()
	if sure_glow:
		_recompute_sure_glow()
	else:
		_sure_glow_dirty = true
	_sync_processing()
	_request_redraw()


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
	if _overlay_layer != null:
		_overlay_layer.queue_redraw()


func _request_overlay_redraw() -> void:
	_redraw_requests += 1
	if _overlay_layer != null:
		_overlay_layer.queue_redraw()
	else:
		queue_redraw()


func _refresh_blanket_verdicts() -> void:
	_blanket_verdicts.clear()
	if state == null:
		return
	for b: BlanketScript in state.blankets:
		if b != null:
			_blanket_verdicts[b.get_instance_id()] = RuleCheckerScript.blanket_verdict(state, b)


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


func refresh_badges() -> void:
	if _badges_layer != null:
		_badges_layer.queue_redraw()


func _on_theme_changed(_is_night: bool) -> void:
	_blankets_dirty = true
	_sync_room_effects(true)
	if _badges_layer != null:
		_badges_layer.queue_redraw()
	_request_redraw()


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
	_floor_mesh_dirty = true
	_grid_lines_dirty = true
	_blankets_dirty = true
	_position_cat_views()
	_sync_room_effects(force_effects)
	layout_changed.emit()
	_request_redraw()


func _on_cat_badge_changed() -> void:
	if _badges_layer != null:
		_badges_layer.queue_redraw()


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
	if _badges_layer != null:
		_badges_layer.queue_redraw()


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
	_draw_obstacles(level, outline, is_night)
	_draw_remove_ghost_bodies(outline, text_col, is_night)
	_draw_blankets(outline, text_col, is_night)
	_draw_sure_glow(is_night)


func _on_overlay_draw() -> void:
	if _overlay_layer == null or state == null or state.level == null or layout == null or layout.cell_size <= 0.0:
		return
	var ci: CanvasItem = _overlay_layer
	var level: LevelDataScript = state.level
	var is_night: bool = _is_night_mode()
	_draw_mirror_axis(ci, level, is_night)
	_draw_steam(ci, is_night)
	_draw_hint_rect(ci, is_night)
	_draw_hint_cat(ci, is_night)
	_draw_remove_ghost_puffs(ci, is_night)
	_draw_preview(ci, is_night)
	_draw_invalid_flashes(ci, is_night)
	_draw_focused_cell(ci, is_night)


func _on_badges_draw() -> void:
	if _badges_layer == null or _cat_views.is_empty():
		return
	var ci: CanvasItem = _badges_layer
	var items: Array[Dictionary] = []
	for pos: Vector2i in _cat_views.keys():
		var cv: CatViewScript = _cat_views[pos]
		if not is_instance_valid(cv) or not cv.visible:
			continue
		var info: Dictionary = cv.compute_badge_draw_data()
		if info.is_empty():
			continue
		info["cv"] = cv
		info["offset"] = cv.position
		items.append(info)
	if items.is_empty():
		return

	# Pass 1: all badge discs grouped by texture kind ("cream", "mystery", "orange") -> 1-3 draw calls total!
	for kind_key: String in ["cream", "mystery", "orange"]:
		for info: Dictionary in items:
			if str(info["badge_kind"]) != kind_key:
				continue
			var off: Vector2 = info["offset"] as Vector2
			var badge_r: float = float(info["badge_r"])
			var badge_c: Vector2 = (info["badge_c"] as Vector2) + off
			var is_pill: bool = bool(info["is_pill"])
			if is_pill:
				var pr: Rect2 = info["pill_rect"] as Rect2
				pr.position += off
				if not BoardDecorScript.draw_badge_pill(ci, kind_key, pr):
					var outline: Color = info["outline"] as Color
					var fill: Color = info["fill"] as Color
					var lw: float = float(info["lw"])
					var pts: PackedVector2Array = _rounded_rect_points(pr, badge_r, badge_r, badge_r, badge_r)
					ci.draw_colored_polygon(pts, fill)
					ci.draw_polyline(_close_polyline(pts), outline, lw, true)
			else:
				if not BoardDecorScript.draw_badge_disc(ci, kind_key, badge_c, badge_r):
					var outline: Color = info["outline"] as Color
					var fill: Color = info["fill"] as Color
					var lw: float = float(info["lw"])
					ci.draw_circle(badge_c, badge_r, fill)
					ci.draw_arc(badge_c, badge_r, 0.0, TAU, 24, outline, lw, true)

	# Pass 2: all badge numbers together -> 1 batched font draw call for ALL cats!
	var use_dyslexia: bool = AppSettings.is_dyslexia_font()
	for info: Dictionary in items:
		var label: String = str(info["label"])
		var font: Font = info["font"] as Font
		if font == null or label.is_empty():
			continue
		var off: Vector2 = info["offset"] as Vector2
		var tpos: Vector2 = (info["text_pos"] as Vector2) + off
		var fsz: int = int(info["font_size"])
		var outline: Color = info["outline"] as Color
		if use_dyslexia:
			ci.draw_string_outline(font, tpos, label, HORIZONTAL_ALIGNMENT_LEFT, -1.0, fsz, 1, outline)
		ci.draw_string(font, tpos, label, HORIZONTAL_ALIGNMENT_LEFT, -1.0, fsz, outline)

	# Pass 3: special-kind mini badges (only non-normal/non-mystery cats).
	for info: Dictionary in items:
		var cv: CatViewScript = info["cv"] as CatViewScript
		cv.draw_kind_badge_to(ci, info["offset"] as Vector2, info)


func _has_void_cells(level: LevelDataScript) -> bool:
	if not _void_cache_dirty:
		return _has_void_cached
	_void_cache_dirty = false
	_has_void_cached = false
	for y: int in range(level.height):
		for x: int in range(level.width):
			if level.cell(Vector2i(x, y)) == LevelDataScript.CELL_VOID:
				_has_void_cached = true
				return true
	return false


func _draw_floor(level: LevelDataScript, grid_col: Color, outline: Color, is_night: bool) -> void:
	var style: StringName = RoomThemeScript.floor_style(room_index)
	var colors: PackedColorArray = RoomThemeScript.floor_colors(room_index, is_night)
	var base_col: Color = colors[0] if colors.size() >= 1 else grid_col
	var alt_col: Color = colors[1] if colors.size() >= 2 else base_col
	var border_col: Color = base_col.lightened(0.14) if is_night else base_col.darkened(0.12)
	var shadow_col: Color = Color(outline.r, outline.g, outline.b, 0.16 if is_night else 0.10)
	var radius: float = minf(FLOOR_CORNER_RADIUS, layout.cell_size * 0.25)
	var seam_col: Color = alt_col.darkened(0.11) if is_night else alt_col.darkened(0.06)
	seam_col.a = 0.65 if is_night else 0.72
	var is_decor: bool = BoardDecorScript.draws_floor(style)

	var floor_tex: Texture2D = BoardDecorScript.floor_picture(room_index)
	if floor_tex != null:
		_draw_floor_picture(level, floor_tex, outline, radius, is_night)
		return

	if not _has_void_cells(level):
		var br: Rect2 = layout.board_rect()
		var shadow_pts: PackedVector2Array = _rounded_rect_points(
			Rect2(br.position + Vector2(0.0, 4.0), br.size),
			radius,
			radius,
			radius,
			radius
		)
		draw_colored_polygon(shadow_pts, shadow_col)
		var floor_pts: PackedVector2Array = _rounded_rect_points(br, radius, radius, radius, radius)
		draw_colored_polygon(floor_pts, base_col)

		if style == RoomThemeScript.FLOOR_CHECKER:
			for y: int in range(level.height):
				for x: int in range(level.width):
					if (x + y) % 2 == 0:
						continue
					var p: Vector2i = Vector2i(x, y)
					var r: Rect2 = layout.cell_rect(p)
					var cr: Vector4 = _cell_outer_radii(level, p, radius)
					var tile_pts: PackedVector2Array = _rounded_rect_points(r, cr.x, cr.y, cr.z, cr.w)
					draw_colored_polygon(tile_pts, alt_col)
		elif is_decor:
			_draw_decor_floor_cells(level, style, PackedColorArray([base_col, alt_col]), radius, is_night)
		else:
			for y: int in range(level.height):
				for x: int in range(level.width):
					var p: Vector2i = Vector2i(x, y)
					var r: Rect2 = layout.cell_rect(p)
					var cr: Vector4 = _cell_outer_radii(level, p, radius)
					_draw_parquet_cell(p, r, cr, alt_col, seam_col)

		var outer_col: Color = Color(outline.r, outline.g, outline.b, 0.56) if high_contrast_grid and not is_night else (Color(0.95, 0.90, 0.83, 0.56) if high_contrast_grid else border_col)
		var outer_w: float = 2.6 if high_contrast_grid else 2.0
		draw_polyline(_close_polyline(floor_pts), outer_col, outer_w, true)
		return

	# Shaped board with void cells: draw only non-void cells with rounded outer corners.
	for y: int in range(level.height):
		for x: int in range(level.width):
			var p: Vector2i = Vector2i(x, y)
			if level.cell(p) == LevelDataScript.CELL_VOID:
				continue
			var r: Rect2 = layout.cell_rect(p)
			var cr: Vector4 = _cell_outer_radii(level, p, radius)
			var shadow_pts: PackedVector2Array = _rounded_rect_points(
				Rect2(r.position + Vector2(0.0, 3.0), r.size),
				cr.x,
				cr.y,
				cr.z,
				cr.w
			)
			draw_colored_polygon(shadow_pts, shadow_col)

	for y: int in range(level.height):
		for x: int in range(level.width):
			var p: Vector2i = Vector2i(x, y)
			if level.cell(p) == LevelDataScript.CELL_VOID:
				continue
			var r: Rect2 = layout.cell_rect(p)
			var cr: Vector4 = _cell_outer_radii(level, p, radius)
			var tile_pts: PackedVector2Array = _rounded_rect_points(r, cr.x, cr.y, cr.z, cr.w)
			if style == RoomThemeScript.FLOOR_CHECKER:
				var tile_col: Color = alt_col if ((x + y) % 2 == 1) else base_col
				draw_colored_polygon(tile_pts, tile_col)
			elif is_decor:
				draw_colored_polygon(tile_pts, base_col)
			else:
				draw_colored_polygon(tile_pts, base_col)
				_draw_parquet_cell(p, r, cr, alt_col, seam_col)

	# Day 16 floors: textures go on after every base tile, so a border that reaches into a neighbour
	# (carpet, concave corners) is not painted over by that neighbour's base.
	if is_decor:
		_draw_decor_floor_cells(level, style, PackedColorArray([base_col, alt_col]), radius, is_night)


## Art pack: the room's painted floor (floors/floor_01..09) under the grid, one painted tile per cell where
## the picture has a tile grid (BoardDecor.floor_tile_spec), otherwise the seamless picture every 2 cells.
## A rectangular board gets a soft drop shadow and a rounded ink frame (like the pack's game screen); a
## shaped board a shadow per cell. Night: the picture is multiplied by the room's night floor tint.
func _draw_floor_picture(level: LevelDataScript, tex: Texture2D, outline: Color, radius: float, is_night: bool) -> void:
	var tint: Color = BoardDecorScript.floor_night_tint(room_index) if is_night else Color.WHITE
	var shadow_col: Color = Color(0.04, 0.02, 0.10, 0.34) if is_night else Color(outline.r, outline.g, outline.b, 0.16)
	var frame_col: Color = Color("#1E1830") if is_night else outline
	if high_contrast_grid:
		frame_col = Color(0.95, 0.90, 0.83) if is_night else outline.darkened(0.2)
	if _floor_mesh_dirty:
		_floor_mesh = BoardDecorScript.build_floor_picture_mesh(level, layout, room_index, radius)
		_floor_mesh_dirty = false
	if not _has_void_cells(level):
		var br: Rect2 = layout.board_rect()
		var frame_w: float = clampf(layout.cell_size * 0.06, 3.0, 5.0)
		var fr: Rect2 = br.grow(frame_w)
		var fr_rad: float = radius + frame_w
		draw_colored_polygon(_rounded_rect_points(Rect2(fr.position + Vector2(0.0, 5.0), fr.size),
			fr_rad, fr_rad, fr_rad, fr_rad), shadow_col)
		draw_colored_polygon(_rounded_rect_points(fr, fr_rad, fr_rad, fr_rad, fr_rad), frame_col)
	elif _floor_mesh != null:
		# Reuse the batched floor mesh offset by (0, 4) so shaped boards render their drop shadow
		# in 1 draw call instead of 100+ per-cell polygons.
		draw_mesh(_floor_mesh, null, Transform2D(0.0, Vector2(0.0, 4.0)), shadow_col)
	else:
		for y: int in range(level.height):
			for x: int in range(level.width):
				var sp: Vector2i = Vector2i(x, y)
				if level.cell(sp) == LevelDataScript.CELL_VOID:
					continue
				var sr: Rect2 = layout.cell_rect(sp)
				var scr: Vector4 = _cell_outer_radii(level, sp, radius)
				draw_colored_polygon(_rounded_rect_points(Rect2(sr.position + Vector2(0.0, 4.0), sr.size),
					scr.x, scr.y, scr.z, scr.w), shadow_col)
	if _floor_mesh != null:
		draw_mesh(_floor_mesh, tex, Transform2D.IDENTITY, tint)
	else:
		var tile_spec: Vector3 = BoardDecorScript.floor_tile_spec(room_index)
		for y: int in range(level.height):
			for x: int in range(level.width):
				var p: Vector2i = Vector2i(x, y)
				if level.cell(p) == LevelDataScript.CELL_VOID:
					continue
				BoardDecorScript.draw_floor_picture_cell(self, tex, layout.cell_rect(p), p, tile_spec,
					_cell_outer_radii(level, p, radius), tint)


## Day 16: carpet / grass / knit / straw / tile / tatami texture on every non-void cell via BoardDecor.
func _draw_decor_floor_cells(
	level: LevelDataScript,
	style: StringName,
	colors: PackedColorArray,
	radius: float,
	is_night: bool
) -> void:
	for y: int in range(level.height):
		for x: int in range(level.width):
			var p: Vector2i = Vector2i(x, y)
			if level.cell(p) == LevelDataScript.CELL_VOID:
				continue
			BoardDecorScript.draw_floor_cell(
				self,
				style,
				layout.cell_rect(p),
				p,
				colors,
				_cell_outer_radii(level, p, radius),
				is_night,
				_cell_edge_mask(level, p)
			)


## BoardDecor.EDGE_* bits for the neighbours of p that are void or outside the board.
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


func _draw_parquet_cell(
	p: Vector2i,
	r: Rect2,
	cr: Vector4,
	alt_col: Color,
	seam_col: Color
) -> void:
	# Chef (Day 14): planks run along the cell rows, so every seam lies on a grid line. Lines inside a cell
	# looked like extra grid lines and made the puzzle harder to read. Every other row is a touch darker,
	# with a faint short wood-grain mark well away from the cell edges.
	if r.size.x <= 4.0 or r.size.y <= 4.0:
		return
	if p.y % 2 == 1:
		draw_colored_polygon(_rounded_rect_points(r, cr.x, cr.y, cr.z, cr.w), alt_col)
	if r.size.x < 36.0:
		return
	var grain: Color = seam_col
	grain.a *= 0.45
	var gy: float = r.position.y + r.size.y * (0.32 if (p.x + p.y) % 2 == 0 else 0.68)
	var gx: float = r.position.x + r.size.x * (0.22 if p.x % 2 == 0 else 0.42)
	draw_line(Vector2(gx, gy), Vector2(gx + r.size.x * 0.34, gy), grain, 1.0, true)


func _rebuild_grid_lines(level: LevelDataScript) -> void:
	_grid_lines = PackedVector2Array()
	_grid_lines_dirty = false
	if level == null or layout == null or layout.cell_size <= 0.0:
		return
	if not _has_void_cells(level):
		var br: Rect2 = layout.board_rect()
		for x: int in range(1, level.width):
			var vx: float = layout.origin.x + float(x) * layout.cell_size
			_grid_lines.append(Vector2(vx, br.position.y))
			_grid_lines.append(Vector2(vx, br.end.y))
		for y: int in range(1, level.height):
			var hy: float = layout.origin.y + float(y) * layout.cell_size
			_grid_lines.append(Vector2(br.position.x, hy))
			_grid_lines.append(Vector2(br.end.x, hy))
		return
	for y: int in range(level.height):
		for x: int in range(level.width):
			var p: Vector2i = Vector2i(x, y)
			if level.cell(p) == LevelDataScript.CELL_VOID:
				continue
			var r: Rect2 = layout.cell_rect(p)
			if x + 1 < level.width and level.cell(Vector2i(x + 1, y)) != LevelDataScript.CELL_VOID:
				var vx: float = r.end.x
				_grid_lines.append(Vector2(vx, r.position.y))
				_grid_lines.append(Vector2(vx, r.end.y))
			if y + 1 < level.height and level.cell(Vector2i(x, y + 1)) != LevelDataScript.CELL_VOID:
				var hy: float = r.end.y
				_grid_lines.append(Vector2(r.position.x, hy))
				_grid_lines.append(Vector2(r.end.x, hy))


func _draw_grid_lines(level: LevelDataScript, text_col: Color, is_night: bool) -> void:
	if _grid_lines_dirty:
		_rebuild_grid_lines(level)
	if _grid_lines.size() < 2:
		return
	var line_alpha: float = 0.56 if high_contrast_grid else (0.18 if is_night else 0.16)
	var line_w: float = 2.4 if high_contrast_grid else 1.5
	var line_col: Color = Color(text_col.r, text_col.g, text_col.b, line_alpha)
	draw_multiline(_grid_lines, line_col, line_w, false)


func _draw_focused_cell(ci: CanvasItem, is_night: bool) -> void:
	if state == null or state.level == null or layout == null:
		return
	if not state.level.in_bounds(focused_cell):
		return
	var r: Rect2 = layout.cell_rect(focused_cell).grow(-2.0)
	if r.size.x <= 4.0 or r.size.y <= 4.0:
		return
	var ring_col: Color = _lamp_color() if is_night else _palette_color("text", Color("#4A3B32"))
	var halo_col: Color = Color(1.0, 1.0, 1.0, 0.78) if not is_night else Color(0.15, 0.12, 0.25, 0.78)
	ci.draw_rect(r.grow(1.5), halo_col, false, 5.5, true)
	ci.draw_rect(r, ring_col, false, 3.0, true)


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


func _draw_mirror_axis(ci: CanvasItem, level: LevelDataScript, is_night: bool) -> void:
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
		ci.draw_line(Vector2(axis_x, seg_y0), Vector2(axis_x, seg_y1), glow_col, glow_w, true)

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
			ci.draw_circle(pt, dot_r + 1.5, Color(shimmer_base.r, shimmer_base.g, shimmer_base.b, halo_a))
			ci.draw_circle(pt, dot_r, Color(shimmer_base.r, shimmer_base.g, shimmer_base.b, dot_a))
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
		ci.draw_circle(sp_c, sp_r * 0.85, Color(shimmer_base.r, shimmer_base.g, shimmer_base.b, alpha * 0.30))
		_draw_mirror_sparkle_star(
			ci,
			sp_c,
			sp_r,
			sp_r * 0.32,
			Color(shimmer_base.r, shimmer_base.g, shimmer_base.b, alpha)
		)
		ci.draw_circle(sp_c, maxf(sp_r * 0.24, 1.1), Color(spark_core.r, spark_core.g, spark_core.b, alpha * 0.90))


func _draw_mirror_sparkle_star(ci: CanvasItem, center: Vector2, outer_r: float, inner_r: float, col: Color) -> void:
	var pts: PackedVector2Array = PackedVector2Array()
	pts.resize(8)
	for i: int in range(8):
		var ang: float = float(i) * (PI * 0.25) - PI * 0.5
		var rad: float = outer_r if (i % 2 == 0) else inner_r
		pts[i] = center + Vector2(cos(ang) * rad, sin(ang) * rad)
	ci.draw_colored_polygon(pts, col)


func _draw_obstacles(level: LevelDataScript, outline: Color, is_night: bool) -> void:
	var obs_cells: Array[Vector2i] = []
	for y: int in range(level.height):
		for x: int in range(level.width):
			var p: Vector2i = Vector2i(x, y)
			if level.cell(p) == LevelDataScript.CELL_OBSTACLE:
				obs_cells.append(p)
	if obs_cells.is_empty():
		return
	# Pass 1: draw every recessed obstacle tile base together so all white polygons batch into 1 draw call.
	for p: Vector2i in obs_cells:
		_draw_obstacle_tile_base(layout.cell_rect(p), outline, is_night)
	# Pass 2: draw all obstacle pictures / wiggles / flashes.
	for p: Vector2i in obs_cells:
		var cell_r: Rect2 = layout.cell_rect(p)
		var has_xform: bool = false
		var flash_alpha: float = 0.0
		if _obstacle_wiggles.has(p):
			var wiggle: _ObstacleWiggle = _obstacle_wiggles[p]
			var wt: float = clampf(wiggle.elapsed / maxf(wiggle.duration, 0.001), 0.0, 1.0)
			if wiggle.reduce_motion:
				flash_alpha = sin(wt * PI) * (1.0 - wt * 0.3) * (0.42 if is_night else 0.52)
			else:
				var s: float = minf(cell_r.size.x, cell_r.size.y)
				var hop_norm: float = clampf(sin(wt * PI) * (1.0 - wt) * 1.72, 0.0, 1.0)
				var hop_y: float = s * OBSTACLE_HOP_RATIO * hop_norm
				var spring: float = clampf(
					sin(wt * TAU * 2.0) * exp(-2.2 * wt) * (1.0 - wt) * 1.5,
					-1.0,
					1.0
				)
				var tilt_rad: float = spring * OBSTACLE_TILT_MAX_RAD * wiggle.tilt_sign
				var pivot: Vector2 = Vector2(
					cell_r.get_center().x,
					cell_r.position.y + cell_r.size.y * 0.78
				)
				var xform_pos: Vector2 = pivot + Vector2(0.0, -hop_y) - pivot.rotated(tilt_rad)
				draw_set_transform(xform_pos, tilt_rad, Vector2.ONE)
				has_xform = true

		var style: StringName = RoomThemeScript.obstacle_style_at(room_index, p)
		var variant: int = BoardDecorScript.obstacle_variant(p)
		# Art pack: the painted prop (wiggle transform above still applies); code drawing as fallback.
		var flip: bool = BoardDecorScript.obstacle_flip(style, variant)
		if BoardDecorScript.draw_obstacle_picture(self, style, cell_r, is_night, variant, flip):
			pass
		else:
			_draw_obstacle_code(style, cell_r, p, outline, is_night, variant)

		if has_xform:
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

		if flash_alpha > 0.004:
			_draw_obstacle_flash(cell_r, flash_alpha, is_night)


## The code-drawn obstacle (fallback when the painted prop picture is missing).
func _draw_obstacle_code(style: StringName, cell_r: Rect2, p: Vector2i, outline: Color, is_night: bool, variant: int) -> void:
	match style:
		RoomThemeScript.OBSTACLE_TEAPOT:
			_draw_teapot(cell_r, p, outline, is_night)
		RoomThemeScript.OBSTACLE_CUP:
			_draw_cup(cell_r, p, outline, is_night)
		RoomThemeScript.OBSTACLE_PLANT:
			_draw_potted_plant(cell_r, outline, is_night)
		_:
			if BoardDecorScript.draws_obstacle(style):
				BoardDecorScript.draw_obstacle(self, style, cell_r, outline, is_night, variant)
			else:
				_draw_potted_plant(cell_r, outline, is_night)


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


func _draw_potted_plant(cell_r: Rect2, outline: Color, is_night: bool) -> void:
	var s: float = minf(cell_r.size.x, cell_r.size.y)
	var cx: float = cell_r.get_center().x
	var top_y: float = cell_r.position.y + (cell_r.size.y - s) * 0.5
	var lw: float = clampf(s * 0.026, 1.4, 2.8)

	var pot_col: Color = Color("#D98C6C")
	var pot_rim_col: Color = Color("#E59F80")
	var soil_col: Color = Color("#7A5945")
	var leaf_dark: Color = Color("#6CAE75")
	var leaf_light: Color = Color("#8CC98A")
	var bud_col: Color = Color("#FFF0C9")

	if is_night:
		var lamp: Color = Color("#FFD98E")
		pot_col = pot_col.lerp(lamp, 0.08).darkened(0.14)
		pot_rim_col = pot_rim_col.lerp(lamp, 0.08).darkened(0.14)
		leaf_dark = leaf_dark.lerp(lamp, 0.06).darkened(0.16)
		leaf_light = leaf_light.lerp(lamp, 0.08).darkened(0.12)

	# Ground shadow under pot.
	var shadow_col: Color = Color(outline.r, outline.g, outline.b, 0.16)
	draw_colored_polygon(_ellipse_points(Vector2(cx, top_y + s * 0.855), s * 0.23, s * 0.052, 20), shadow_col)

	# Leaf cluster behind pot rim.
	var stem_base: Vector2 = Vector2(cx, top_y + s * 0.56)
	_draw_leaf(stem_base, Vector2(cx - s * 0.24, top_y + s * 0.34), s * 0.115, leaf_dark, outline, lw)
	_draw_leaf(stem_base, Vector2(cx + s * 0.24, top_y + s * 0.34), s * 0.115, leaf_dark, outline, lw)
	_draw_leaf(stem_base, Vector2(cx - s * 0.15, top_y + s * 0.21), s * 0.105, leaf_light, outline, lw)
	_draw_leaf(stem_base, Vector2(cx + s * 0.15, top_y + s * 0.21), s * 0.105, leaf_light, outline, lw)
	_draw_leaf(stem_base, Vector2(cx, top_y + s * 0.15), s * 0.11, leaf_light.lightened(0.08), outline, lw)

	# Tiny warm coral-cream blossom tucked on the right leaf.
	var flower_c: Vector2 = Vector2(cx + s * 0.085, top_y + s * 0.255)
	var petal_r: float = maxf(s * 0.032, 2.0)
	var petal_col: Color = Color("#F8C5CC")
	if is_night:
		petal_col = petal_col.darkened(0.08)
	for i: int in range(5):
		var ang: float = float(i) * (TAU / 5.0) - PI * 0.5
		var pc: Vector2 = flower_c + Vector2(cos(ang), sin(ang)) * (petal_r * 0.85)
		draw_circle(pc, petal_r, petal_col)
		draw_arc(pc, petal_r, 0.0, TAU, 12, outline, maxf(lw * 0.5, 0.9), true)
	draw_circle(flower_c, petal_r * 0.65, bud_col)

	# Soil peek inside top of pot.
	draw_colored_polygon(
		_ellipse_points(Vector2(cx, top_y + s * 0.57), s * 0.18, s * 0.04, 16),
		soil_col
	)

	# Terracotta pot body (tapered trapezoid).
	var pot_top_y: float = top_y + s * 0.61
	var pot_bot_y: float = top_y + s * 0.84
	var pot_pts: PackedVector2Array = PackedVector2Array([
		Vector2(cx - s * 0.19, pot_top_y),
		Vector2(cx + s * 0.19, pot_top_y),
		Vector2(cx + s * 0.14, pot_bot_y),
		Vector2(cx - s * 0.14, pot_bot_y),
	])
	draw_colored_polygon(pot_pts, pot_col)
	# Subtle highlight stripe on left side of pot.
	draw_line(
		Vector2(cx - s * 0.11, pot_top_y + s * 0.04),
		Vector2(cx - s * 0.085, pot_bot_y - s * 0.04),
		pot_rim_col.lightened(0.22),
		maxf(s * 0.032, 2.0),
		true
	)
	draw_polyline(_close_polyline(pot_pts), outline, lw, true)

	# Pot rim lip.
	var rim_r: Rect2 = Rect2(
		Vector2(cx - s * 0.225, top_y + s * 0.545),
		Vector2(s * 0.45, s * 0.082)
	)
	var rim_rad: float = minf(rim_r.size.y * 0.42, 5.0)
	var rim_pts: PackedVector2Array = _rounded_rect_points(rim_r, rim_rad, rim_rad, rim_rad, rim_rad)
	draw_colored_polygon(rim_pts, pot_rim_col)
	draw_polyline(_close_polyline(rim_pts), outline, lw, true)


func _draw_leaf(
	base: Vector2,
	tip: Vector2,
	half_width: float,
	fill: Color,
	outline: Color,
	lw: float
) -> void:
	var dir: Vector2 = tip - base
	var len_val: float = dir.length()
	if len_val < 1.0:
		return
	var u: Vector2 = dir / len_val
	var n: Vector2 = Vector2(-u.y, u.x)

	var pts: PackedVector2Array = PackedVector2Array()
	var segs: int = 8
	for i: int in range(segs + 1):
		var t: float = float(i) / float(segs)
		var bulge: float = sin(t * PI) * half_width
		pts.append(base.lerp(tip, t) + n * bulge)
	for i: int in range(segs - 1, 0, -1):
		var t: float = float(i) / float(segs)
		var bulge: float = sin(t * PI) * half_width
		pts.append(base.lerp(tip, t) - n * bulge)

	draw_colored_polygon(pts, fill)
	draw_line(base.lerp(tip, 0.16), base.lerp(tip, 0.78), fill.darkened(0.20), maxf(lw * 0.65, 1.0), true)
	draw_polyline(_close_polyline(pts), outline, lw, true)


func _draw_teapot(cell_r: Rect2, cell: Vector2i, outline: Color, is_night: bool) -> void:
	var s: float = minf(cell_r.size.x, cell_r.size.y)
	if s <= 4.0:
		return
	var cx: float = cell_r.get_center().x
	var top_y: float = cell_r.position.y + (cell_r.size.y - s) * 0.5
	var lw: float = clampf(s * 0.026, 1.4, 2.8)

	var is_blue: bool = ((cell.x ^ (cell.y >> 1)) & 1) == 0
	var body_col: Color = Color("#FFF7EB")
	var shade_col: Color = Color("#EFE0CA")
	var lid_col: Color = Color("#FAF0DF")
	var pat_col: Color = Color("#7FB2D6") if is_blue else Color("#E396AE")
	var pat_soft: Color = Color("#B7D4E8") if is_blue else Color("#F2C2D1")
	var gloss_col: Color = Color(1.0, 1.0, 1.0, 0.58)

	if is_night:
		var lamp: Color = _lamp_color()
		body_col = body_col.lerp(lamp, 0.10).darkened(0.16)
		shade_col = shade_col.lerp(lamp, 0.10).darkened(0.18)
		lid_col = lid_col.lerp(lamp, 0.10).darkened(0.16)
		pat_col = pat_col.lerp(lamp, 0.08).darkened(0.15)
		pat_soft = pat_soft.lerp(lamp, 0.08).darkened(0.15)
		gloss_col = Color(lamp.r, lamp.g, lamp.b, 0.26)

	# Ground shadow under kettle.
	var shadow_col: Color = Color(outline.r, outline.g, outline.b, 0.16)
	draw_colored_polygon(
		_ellipse_points(Vector2(cx, top_y + s * 0.855), s * 0.27, s * 0.054, 20),
		shadow_col
	)

	# Curved porcelain spout on the left (drawn behind body).
	var sp0: Vector2 = Vector2(cx - s * 0.16, top_y + s * 0.68)
	var sp1: Vector2 = Vector2(cx - s * 0.30, top_y + s * 0.62)
	var sp2: Vector2 = Vector2(cx - s * 0.37, top_y + s * 0.43)
	var spout_upper: PackedVector2Array = PackedVector2Array()
	var spout_lower: PackedVector2Array = PackedVector2Array()
	var spout_steps: int = 8
	for i: int in range(spout_steps + 1):
		var t: float = float(i) / float(spout_steps)
		var inv: float = 1.0 - t
		var pt: Vector2 = sp0 * (inv * inv) + sp1 * (2.0 * inv * t) + sp2 * (t * t)
		var deriv: Vector2 = (sp1 - sp0) * (2.0 * inv) + (sp2 - sp1) * (2.0 * t)
		var dlen: float = maxf(deriv.length(), 0.001)
		var tang: Vector2 = deriv / dlen
		var norm: Vector2 = Vector2(-tang.y, tang.x)
		var half_w: float = lerpf(s * 0.068, s * 0.028, t)
		spout_upper.append(pt - norm * half_w)
		spout_lower.append(pt + norm * half_w)
	var spout_pts: PackedVector2Array = PackedVector2Array()
	for i: int in range(spout_upper.size()):
		spout_pts.append(spout_upper[i])
	for i: int in range(spout_lower.size() - 1, -1, -1):
		spout_pts.append(spout_lower[i])
	draw_colored_polygon(spout_pts, body_col)
	draw_polyline(_close_polyline(spout_pts), outline, lw, true)

	# Curved handle loop on the right (drawn behind body).
	var h0: Vector2 = Vector2(cx + s * 0.17, top_y + s * 0.475)
	var h1: Vector2 = Vector2(cx + s * 0.43, top_y + s * 0.46)
	var h2: Vector2 = Vector2(cx + s * 0.41, top_y + s * 0.72)
	var h3: Vector2 = Vector2(cx + s * 0.17, top_y + s * 0.725)
	var handle_pts: PackedVector2Array = PackedVector2Array()
	var handle_steps: int = 12
	for i: int in range(handle_steps + 1):
		var t: float = float(i) / float(handle_steps)
		var inv: float = 1.0 - t
		var pt: Vector2 = (
			h0 * (inv * inv * inv)
			+ h1 * (3.0 * inv * inv * t)
			+ h2 * (3.0 * inv * t * t)
			+ h3 * (t * t * t)
		)
		handle_pts.append(pt)
	var handle_w: float = maxf(s * 0.056, 2.4)
	draw_polyline(handle_pts, outline, handle_w + lw * 2.0, true)
	draw_polyline(handle_pts, body_col, handle_w, true)

	# Small pedestal foot under belly.
	var foot_r: Rect2 = Rect2(
		Vector2(cx - s * 0.155, top_y + s * 0.785),
		Vector2(s * 0.31, s * 0.062)
	)
	var foot_rad: float = minf(foot_r.size.y * 0.45, 4.0)
	var foot_pts: PackedVector2Array = _rounded_rect_points(foot_r, foot_rad, foot_rad, foot_rad, foot_rad)
	draw_colored_polygon(foot_pts, shade_col)
	draw_polyline(_close_polyline(foot_pts), outline, lw, true)

	# Round plump cream porcelain kettle body.
	var body_center: Vector2 = Vector2(cx, top_y + s * 0.615)
	var body_rx: float = s * 0.265
	var body_ry: float = s * 0.215
	var body_pts: PackedVector2Array = _ellipse_points(body_center, body_rx, body_ry, 26)
	draw_colored_polygon(body_pts, body_col)

	# Gentle lower belly shading for cozy roundness.
	var belly_shade: PackedVector2Array = PackedVector2Array()
	var shade_segs: int = 14
	for i: int in range(shade_segs + 1):
		var ang: float = lerpf(0.18 * PI, 0.88 * PI, float(i) / float(shade_segs))
		belly_shade.append(body_center + Vector2(cos(ang) * body_rx * 0.95, sin(ang) * body_ry * 0.95))
	for i: int in range(shade_segs, -1, -1):
		var ang: float = lerpf(0.18 * PI, 0.88 * PI, float(i) / float(shade_segs))
		belly_shade.append(body_center + Vector2(cos(ang) * body_rx * 0.84, sin(ang) * body_ry * 0.78))
	draw_colored_polygon(belly_shade, Color(shade_col.r, shade_col.g, shade_col.b, 0.65))

	# Soft blue or rose painted porcelain pattern across the belly.
	var band_pts: PackedVector2Array = PackedVector2Array()
	var band_segs: int = 10
	for i: int in range(band_segs + 1):
		var u: float = lerpf(-0.84, 0.84, float(i) / float(band_segs))
		var bx: float = cx + u * body_rx
		var by: float = body_center.y + s * 0.025 + (1.0 - u * u) * s * 0.026
		band_pts.append(Vector2(bx, by))
	draw_polyline(band_pts, pat_soft, maxf(s * 0.026, 1.5), true)

	# Little floral medallion in the middle plus two dainty side dots.
	var motif_c: Vector2 = Vector2(cx, body_center.y + s * 0.042)
	var dot_r: float = maxf(s * 0.028, 1.5)
	for i: int in range(4):
		var ang: float = float(i) * (PI * 0.5) + PI * 0.25
		draw_circle(motif_c + Vector2(cos(ang), sin(ang)) * (dot_r * 0.92), dot_r * 0.78, pat_col)
	draw_circle(motif_c, dot_r * 0.55, body_col)
	draw_circle(Vector2(cx - s * 0.135, body_center.y + s * 0.032), maxf(s * 0.024, 1.4), pat_col)
	draw_circle(Vector2(cx + s * 0.135, body_center.y + s * 0.032), maxf(s * 0.024, 1.4), pat_col)

	# Porcelain glaze specular highlight on upper-left belly.
	draw_colored_polygon(
		_ellipse_points(Vector2(cx - s * 0.11, body_center.y - s * 0.085), s * 0.055, s * 0.028, 12),
		gloss_col
	)
	draw_polyline(_close_polyline(body_pts), outline, lw, true)

	# Domed lid sitting on top of the kettle.
	var lid_base_y: float = top_y + s * 0.425
	var dome_pts: PackedVector2Array = PackedVector2Array()
	var dome_segs: int = 12
	for i: int in range(dome_segs + 1):
		var ang: float = lerpf(PI, TAU, float(i) / float(dome_segs))
		dome_pts.append(Vector2(cx + cos(ang) * s * 0.15, lid_base_y + sin(ang) * s * 0.085))
	draw_colored_polygon(dome_pts, lid_col)
	draw_polyline(_close_polyline(dome_pts), outline, lw, true)

	# Lid collar rim with a soft painted stripe.
	var rim_r: Rect2 = Rect2(
		Vector2(cx - s * 0.175, lid_base_y - s * 0.024),
		Vector2(s * 0.35, s * 0.054)
	)
	var rim_rad: float = minf(rim_r.size.y * 0.45, 4.0)
	var rim_pts: PackedVector2Array = _rounded_rect_points(rim_r, rim_rad, rim_rad, rim_rad, rim_rad)
	draw_colored_polygon(rim_pts, lid_col)
	draw_line(
		Vector2(rim_r.position.x + rim_rad, rim_r.get_center().y),
		Vector2(rim_r.end.x - rim_rad, rim_r.get_center().y),
		pat_col,
		maxf(s * 0.018, 1.2),
		true
	)
	draw_polyline(_close_polyline(rim_pts), outline, lw, true)

	# Cute round lid knob on top.
	var knob_c: Vector2 = Vector2(cx, top_y + s * 0.31)
	var knob_r: float = maxf(s * 0.044, 2.2)
	draw_circle(knob_c, knob_r, pat_col)
	draw_circle(knob_c + Vector2(-knob_r * 0.28, -knob_r * 0.25), knob_r * 0.32, gloss_col)
	draw_arc(knob_c, knob_r, 0.0, TAU, 16, outline, lw, true)


func _draw_cup(cell_r: Rect2, cell: Vector2i, outline: Color, is_night: bool) -> void:
	var s: float = minf(cell_r.size.x, cell_r.size.y)
	if s <= 4.0:
		return
	var cx: float = cell_r.get_center().x
	var top_y: float = cell_r.position.y + (cell_r.size.y - s) * 0.5
	var lw: float = clampf(s * 0.026, 1.4, 2.8)

	var is_blue: bool = ((cell.x ^ (cell.y >> 1)) & 1) == 0
	var body_col: Color = Color("#FFF7EB")
	var shade_col: Color = Color("#EFE0CA")
	var pat_col: Color = Color("#7FB2D6") if is_blue else Color("#E396AE")
	var pat_soft: Color = Color("#B7D4E8") if is_blue else Color("#F2C2D1")
	var tea_col: Color = Color("#C98952")
	var gloss_col: Color = Color(1.0, 1.0, 1.0, 0.55)

	if is_night:
		var lamp: Color = _lamp_color()
		body_col = body_col.lerp(lamp, 0.10).darkened(0.16)
		shade_col = shade_col.lerp(lamp, 0.10).darkened(0.18)
		pat_col = pat_col.lerp(lamp, 0.08).darkened(0.15)
		pat_soft = pat_soft.lerp(lamp, 0.08).darkened(0.15)
		tea_col = tea_col.lerp(lamp, 0.08).darkened(0.18)
		gloss_col = Color(lamp.r, lamp.g, lamp.b, 0.25)

	# Ground shadow under saucer.
	var shadow_col: Color = Color(outline.r, outline.g, outline.b, 0.16)
	draw_colored_polygon(
		_ellipse_points(Vector2(cx, top_y + s * 0.855), s * 0.30, s * 0.052, 20),
		shadow_col
	)

	# Saucer plate.
	var saucer_c: Vector2 = Vector2(cx, top_y + s * 0.775)
	var saucer_rx: float = s * 0.335
	var saucer_ry: float = s * 0.095
	var saucer_pts: PackedVector2Array = _ellipse_points(saucer_c, saucer_rx, saucer_ry, 26)
	draw_colored_polygon(saucer_pts, body_col)
	draw_colored_polygon(
		_ellipse_points(Vector2(cx, saucer_c.y - s * 0.004), saucer_rx * 0.64, saucer_ry * 0.60, 18),
		shade_col
	)
	var saucer_accent: PackedVector2Array = PackedVector2Array()
	var acc_segs: int = 12
	for i: int in range(acc_segs + 1):
		var ang: float = lerpf(0.12 * PI, 0.88 * PI, float(i) / float(acc_segs))
		saucer_accent.append(saucer_c + Vector2(cos(ang) * saucer_rx * 0.86, sin(ang) * saucer_ry * 0.78))
	draw_polyline(saucer_accent, pat_soft, maxf(s * 0.016, 1.1), true)
	draw_polyline(_close_polyline(saucer_pts), outline, lw, true)

	# Little cup handle on the right (drawn behind cup body).
	var h0: Vector2 = Vector2(cx + s * 0.17, top_y + s * 0.50)
	var h1: Vector2 = Vector2(cx + s * 0.365, top_y + s * 0.49)
	var h2: Vector2 = Vector2(cx + s * 0.35, top_y + s * 0.675)
	var h3: Vector2 = Vector2(cx + s * 0.145, top_y + s * 0.675)
	var handle_pts: PackedVector2Array = PackedVector2Array()
	var handle_steps: int = 10
	for i: int in range(handle_steps + 1):
		var t: float = float(i) / float(handle_steps)
		var inv: float = 1.0 - t
		var pt: Vector2 = (
			h0 * (inv * inv * inv)
			+ h1 * (3.0 * inv * inv * t)
			+ h2 * (3.0 * inv * t * t)
			+ h3 * (t * t * t)
		)
		handle_pts.append(pt)
	var handle_w: float = maxf(s * 0.048, 2.2)
	draw_polyline(handle_pts, outline, handle_w + lw * 2.0, true)
	draw_polyline(handle_pts, body_col, handle_w, true)

	# Rounded tapered teacup body.
	var rim_y: float = top_y + s * 0.455
	var rim_rx: float = s * 0.215
	var rim_ry: float = s * 0.066
	var bot_y: float = top_y + s * 0.755
	var cup_pts: PackedVector2Array = PackedVector2Array()
	var wall_steps: int = 6
	for i: int in range(wall_steps + 1):
		var t: float = float(i) / float(wall_steps)
		var y_pos: float = lerpf(rim_y, bot_y - s * 0.055, t)
		var w_frac: float = lerpf(1.0, 0.68, t * t)
		cup_pts.append(Vector2(cx - rim_rx * w_frac, y_pos))
	var bot_segs: int = 8
	for i: int in range(1, bot_segs):
		var ang: float = lerpf(PI, 0.0, float(i) / float(bot_segs))
		cup_pts.append(Vector2(cx + cos(ang) * rim_rx * 0.68, (bot_y - s * 0.055) + sin(ang) * s * 0.055))
	for i: int in range(wall_steps, -1, -1):
		var t: float = float(i) / float(wall_steps)
		var y_pos: float = lerpf(rim_y, bot_y - s * 0.055, t)
		var w_frac: float = lerpf(1.0, 0.68, t * t)
		cup_pts.append(Vector2(cx + rim_rx * w_frac, y_pos))
	draw_colored_polygon(cup_pts, body_col)

	# Subtle painted porcelain band plus dainty center motif on the cup.
	var cup_band: PackedVector2Array = PackedVector2Array()
	var cb_segs: int = 8
	for i: int in range(cb_segs + 1):
		var u: float = lerpf(-0.84, 0.84, float(i) / float(cb_segs))
		var bx: float = cx + u * rim_rx * 0.90
		var by: float = top_y + s * 0.595 + (1.0 - u * u) * s * 0.022
		cup_band.append(Vector2(bx, by))
	draw_polyline(cup_band, pat_soft, maxf(s * 0.024, 1.3), true)
	draw_circle(Vector2(cx, top_y + s * 0.612), maxf(s * 0.028, 1.6), pat_col)
	draw_circle(Vector2(cx - s * 0.095, top_y + s * 0.602), maxf(s * 0.018, 1.1), pat_col)
	draw_circle(Vector2(cx + s * 0.095, top_y + s * 0.602), maxf(s * 0.018, 1.1), pat_col)

	# Soft specular highlight on the left side of the cup.
	draw_line(
		Vector2(cx - rim_rx * 0.56, top_y + s * 0.555),
		Vector2(cx - rim_rx * 0.44, top_y + s * 0.675),
		gloss_col,
		maxf(s * 0.030, 1.6),
		true
	)
	draw_polyline(_close_polyline(cup_pts), outline, lw, true)

	# Cup top opening rim and warm amber tea inside.
	var rim_c: Vector2 = Vector2(cx, rim_y)
	var rim_pts: PackedVector2Array = _ellipse_points(rim_c, rim_rx, rim_ry, 22)
	draw_colored_polygon(rim_pts, body_col)
	var tea_c: Vector2 = Vector2(cx, rim_y + s * 0.008)
	draw_colored_polygon(
		_ellipse_points(tea_c, rim_rx * 0.80, rim_ry * 0.72, 18),
		tea_col
	)
	draw_colored_polygon(
		_ellipse_points(Vector2(cx - rim_rx * 0.25, tea_c.y - rim_ry * 0.14), rim_rx * 0.24, rim_ry * 0.18, 10),
		Color(gloss_col.r, gloss_col.g, gloss_col.b, gloss_col.a * 0.75)
	)
	draw_polyline(_close_polyline(rim_pts), outline, lw, true)


func _draw_steam(ci: CanvasItem, is_night: bool) -> void:
	if _steam_sources.is_empty():
		return
	if RoomThemeScript.effect(room_index) != RoomThemeScript.EFFECT_STEAM:
		return

	var reduced: bool = _should_reduce_motion()
	var wisp_col: Color = Color(0.95, 0.94, 1.0) if is_night else Color(1.0, 0.99, 0.97)
	var max_alpha: float = 0.54 if is_night else 0.66
	# The code teapot pours to the left, the painted ones (props/obs_teapot_*) to the right.
	var spout_x: float = 1.0 if ArtAssets.obstacle(RoomThemeScript.OBSTACLE_TEAPOT, 0) != null else -1.0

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
				Vector2(cx + spout_x * s * 0.33, top_y + s * 0.39)
				if src.is_teapot
				else Vector2(cx, top_y + s * 0.41)
			)
			var static_h: float = s * (0.34 if src.is_teapot else 0.24)
			var static_sway: float = s * (0.055 if src.is_teapot else 0.04)
			var static_w: float = clampf(s * (0.032 if src.is_teapot else 0.025), 1.4, 3.6)
			_draw_steam_wisp(
				ci,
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
				var base_pt: Vector2 = Vector2(cx - spout_x * off.x * s, top_y + off.y * s)
				var rise_y: float = u * s * TEAPOT_STEAM_RISES[i]
				var drift_x: float = -spout_x * (-0.06 if i < 2 else 0.03) * s * u
				var origin_pt: Vector2 = base_pt + Vector2(drift_x, -rise_y)
				var wisp_h: float = s * lerpf(0.14, 0.24, u) * scale_f
				var sway: float = s * 0.055 * lerpf(0.6, 1.3, u)
				var width: float = clampf(s * 0.034, 1.5, 4.0) * lerpf(0.75, 1.35, u) * scale_f
				var curl_phase: float = src.phase * TAU + float(i) * 2.1 + u * 4.5
				_draw_steam_wisp(ci, origin_pt, wisp_h, sway, curl_phase, width, wisp_col, alpha)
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
			_draw_steam_wisp(ci, origin_pt, wisp_h, sway, curl_phase, width, wisp_col, alpha)


func _draw_steam_wisp(
	ci: CanvasItem,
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
	ci.draw_polyline(pts, halo_col, width * 2.1, true)
	ci.draw_polyline(pts, core_col, width, true)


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


func _draw_remove_ghost_puffs(ci: CanvasItem, is_night: bool) -> void:
	for ghost: _RemoveGhost in _remove_ghosts:
		if ghost.reduce_motion or ghost.elapsed < 0.0 or ghost.puff_origins.is_empty():
			continue
		var t: float = clampf(ghost.elapsed / maxf(ghost.duration, 0.001), 0.0, 1.0)
		var ease_t: float = 1.0 - (1.0 - t) * (1.0 - t)
		var fade_in: float = minf(t / 0.16, 1.0)
		var puff_alpha: float = fade_in * (1.0 - t) * (0.58 if is_night else 0.72)
		if puff_alpha <= 0.005:
			continue

		var br: Rect2 = layout.rect_to_local(ghost.rect).grow(-BLANKET_INSET)
		if br.size.x <= 4.0 or br.size.y <= 4.0:
			continue
		var center: Vector2 = br.get_center()
		var half_size: Vector2 = br.size * 0.5
		var unit: float = minf(layout.cell_size, minf(br.size.x, br.size.y))
		var blanket_col: Color = _palette_blanket_color(ghost.color_index)
		var cloud_base: Color
		if is_night:
			cloud_base = _palette_color("text", Color("#F1E4D3")).lerp(blanket_col, 0.22)
		else:
			cloud_base = _palette_color("bg", Color("#FFF6EC")).lightened(0.65).lerp(blanket_col, 0.16)
		var halo_col: Color = Color(cloud_base.r, cloud_base.g, cloud_base.b, puff_alpha * 0.38)
		var core_col: Color = Color(cloud_base.r, cloud_base.g, cloud_base.b, puff_alpha)

		# Art pack: painted poof frames (poof_1 burst -> poof_2 -> poof_3 wisp) on the same puff paths.
		if ArtAssets.poof(0) != null:
			var tint: Color = Color(0.78, 0.76, 0.92) if is_night else Color.WHITE
			var frame_idx: int = clampi(int(ease_t * 3.0), 0, 2)
			var p_alpha: float = fade_in * (1.0 - t) * (0.85 if is_night else 0.95)
			var pcount: int = ghost.puff_origins.size()
			for i: int in range(pcount):
				var orig_p: Vector2 = ghost.puff_origins[i]
				var pos_p: Vector2 = (
					center
					+ Vector2(orig_p.x * half_size.x, orig_p.y * half_size.y)
					+ ghost.puff_dirs[i] * (ghost.puff_travels[i] * unit * ease_t)
				)
				var size_p: float = clampf(unit * ghost.puff_radii[i], 6.0, 20.0) * lerpf(2.4, 2.9, ease_t)
				BoardDecorScript.draw_poof(ci, posmod(frame_idx + i % 2, 3), pos_p, size_p,
					Color(tint.r, tint.g, tint.b, p_alpha))
			# One bigger central burst while the quilt shrinks away.
			var big: float = unit * lerpf(0.55, 0.95, ease_t)
			BoardDecorScript.draw_poof(ci, frame_idx, center, big, Color(tint.r, tint.g, tint.b, p_alpha * 0.9))
			continue

		var count: int = ghost.puff_origins.size()
		for i: int in range(count):
			var orig: Vector2 = ghost.puff_origins[i]
			var dir_vec: Vector2 = ghost.puff_dirs[i]
			var pos: Vector2 = (
				center
				+ Vector2(orig.x * half_size.x, orig.y * half_size.y)
				+ dir_vec * (ghost.puff_travels[i] * unit * ease_t)
			)
			var puff_r: float = clampf(unit * ghost.puff_radii[i], 6.0, 20.0) * lerpf(0.6, 1.2, ease_t)
			if puff_r > 0.5:
				ci.draw_circle(pos, puff_r * 1.35, halo_col)
				ci.draw_circle(pos, puff_r, core_col)


func _rebuild_static_blanket_meshes() -> void:
	_static_blanket_meshes.clear()
	_blankets_dirty = false
	if state == null or layout == null or layout.cell_size <= 0.0:
		return
	var k: float = _quilt_k()
	var buckets: Dictionary = {}
	for b: BlanketScript in state.blankets:
		if b == null or b.rect.size.x <= 0 or b.rect.size.y <= 0:
			continue
		var bid: int = b.get_instance_id()
		if _place_anims.has(bid):
			continue
		var verdict: int = int(_blanket_verdicts.get(bid, RuleCheckerScript.Verdict.OK))
		var key: String = "mystery" if verdict == RuleCheckerScript.Verdict.NO_CAT else BoardDecorScript.blanket_key(b.color_index)
		if BoardDecorScript.quilt_texture(key) == null:
			continue
		var br: Rect2 = layout.rect_to_local(b.rect).grow(-BLANKET_INSET)
		if br.size.x <= 4.0 or br.size.y <= 4.0:
			continue
		var buf: BoardDecorScript.QuiltBuffer
		if buckets.has(key):
			buf = buckets[key] as BoardDecorScript.QuiltBuffer
		else:
			buf = BoardDecorScript.QuiltBuffer.new()
			buckets[key] = buf
		BoardDecorScript.append_quilt_geometry(buf, key, br, k, Color.WHITE)
	for key_v: Variant in buckets.keys():
		var key: String = str(key_v)
		var buf: BoardDecorScript.QuiltBuffer = buckets[key] as BoardDecorScript.QuiltBuffer
		if buf == null or buf.verts.is_empty():
			continue
		var arrays: Array = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = buf.verts
		arrays[Mesh.ARRAY_TEX_UV] = buf.uvs
		arrays[Mesh.ARRAY_COLOR] = buf.cols
		var mesh: ArrayMesh = ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		_static_blanket_meshes[key] = mesh


func _draw_blankets(outline: Color, text_col: Color, is_night: bool) -> void:
	if state == null or state.blankets.is_empty():
		return
	if _blanket_verdicts.size() != state.blankets.size():
		_refresh_blanket_verdicts()
	if _blankets_dirty:
		_rebuild_static_blanket_meshes()

	# 1) Draw all static painted quilts batched by texture (<= 7 draw calls total for any board size!).
	var quilt_tint: Color = BoardDecorScript.quilt_night_tint() if is_night else Color.WHITE
	for key_v: Variant in _static_blanket_meshes.keys():
		var key: String = str(key_v)
		var mesh: ArrayMesh = _static_blanket_meshes[key] as ArrayMesh
		var tex: Texture2D = BoardDecorScript.quilt_texture(key)
		if mesh != null and tex != null:
			draw_mesh(mesh, tex, Transform2D.IDENTITY, quilt_tint)

	# 2) Draw static quilt overlays (mystery "?", MULTI_CAT / fixed / mistake edges) + animated or fallback blankets.
	for b: BlanketScript in state.blankets:
		if b == null or b.rect.size.x <= 0 or b.rect.size.y <= 0:
			continue
		var bid: int = b.get_instance_id()
		var verdict: int = int(_blanket_verdicts.get(bid, RuleCheckerScript.blanket_verdict(state, b)))
		var show_mistake_edge: bool = show_mistakes and _mistake_marked.has(bid)
		var key: String = "mystery" if verdict == RuleCheckerScript.Verdict.NO_CAT else BoardDecorScript.blanket_key(b.color_index)
		var has_quilt: bool = BoardDecorScript.quilt_texture(key) != null
		if not _place_anims.has(bid) and has_quilt:
			if verdict == RuleCheckerScript.Verdict.NO_CAT or verdict == RuleCheckerScript.Verdict.MULTI_CAT or b.fixed or (show_mistake_edge and not b.fixed):
				var br: Rect2 = layout.rect_to_local(b.rect).grow(-BLANKET_INSET)
				if br.size.x > 4.0 and br.size.y > 4.0:
					_draw_quilt_overlays(br, b.fixed, verdict, is_night, 1.0, show_mistake_edge)
			continue
		var anim_scale: float = 1.0
		var anim_alpha: float = 1.0
		var ripple_t: float = -1.0
		var ripple_elapsed: float = 0.0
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
	cell_r: Rect2i,
	color_index: int,
	is_fixed: bool,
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
	if anim_alpha <= 0.002 or anim_scale <= 0.01:
		return
	var raw_r: Rect2 = layout.rect_to_local(cell_r)
	var br: Rect2 = raw_r.grow(-BLANKET_INSET)
	if br.size.x <= 4.0 or br.size.y <= 4.0:
		return

	if _draw_quilt_blanket(br, color_index, is_fixed, verdict, is_night, anim_scale, anim_alpha, ripple_t,
			show_mistake_edge):
		return

	var has_scale: bool = not is_equal_approx(anim_scale, 1.0)
	if has_scale:
		var center: Vector2 = br.get_center()
		draw_set_transform(center * (1.0 - anim_scale), 0.0, Vector2(anim_scale, anim_scale))

	var rad: float = minf(BLANKET_CORNER_RADIUS, minf(br.size.x, br.size.y) * 0.24)
	var base_col: Color = _palette_blanket_color(color_index)
	var is_no_cat: bool = verdict == RuleCheckerScript.Verdict.NO_CAT
	var is_multi_cat: bool = verdict == RuleCheckerScript.Verdict.MULTI_CAT
	var fill_col: Color = _desaturate_blanket_color(base_col, is_night) if is_no_cat else base_col
	var draw_fill: Color = Color(fill_col.r, fill_col.g, fill_col.b, fill_col.a * anim_alpha)

	var use_ripple: bool = ripple_t >= 0.0 and ripple_t < 1.0 and br.size.x >= 16.0 and br.size.y >= 16.0
	var blanket_pts: PackedVector2Array
	if use_ripple:
		blanket_pts = _rippled_rounded_rect_points(br, rad, ripple_t, ripple_elapsed)
	else:
		blanket_pts = _rounded_rect_points(br, rad, rad, rad, rad)
	var closed_pts: PackedVector2Array = _close_polyline(blanket_pts)

	# Plush soft shadow beneath blanket.
	var shadow_pts: PackedVector2Array = _rounded_rect_points(
		Rect2(br.position + Vector2(0.0, 2.5), br.size),
		rad,
		rad,
		rad,
		rad
	)
	draw_colored_polygon(shadow_pts, Color(outline.r, outline.g, outline.b, (0.16 if is_night else 0.12) * anim_alpha))

	# Main pastel blanket fill (soft desaturated grey when NO_CAT).
	draw_colored_polygon(blanket_pts, draw_fill)

	# Subtle per-color-index pattern clipped neatly inside the blanket.
	var pat_alpha: float = (0.55 if is_no_cat else 1.0) * anim_alpha
	_draw_blanket_pattern(br, rad, color_index, fill_col, is_night, pat_alpha)

	# Subtle quilted inner stitch line.
	var stitch_inset: float = minf(5.5, minf(br.size.x, br.size.y) * 0.12)
	var stitch_r: Rect2 = br.grow(-stitch_inset)
	var stitch_rad: float = maxf(rad - stitch_inset * 0.7, 2.0)
	var stitch_alpha: float = ((0.14 if is_night else 0.24) if is_no_cat else (0.22 if is_night else 0.36)) * anim_alpha
	var stitch_col: Color = Color(1.0, 1.0, 1.0, stitch_alpha)
	_draw_dashed_rounded_rect(self, stitch_r, stitch_rad, stitch_col, 1.3, 6.0, 5.0)

	# Outer blanket border: 3 px Palette warning border for MULTI_CAT, warm border otherwise.
	if is_multi_cat:
		var warn_col: Color = _palette_color("warning", Color("#E57373"))
		var warn_halo: Color = Color(warn_col.r, warn_col.g, warn_col.b, (0.26 if is_night else 0.22) * anim_alpha)
		var warn_line: Color = Color(warn_col.r, warn_col.g, warn_col.b, warn_col.a * anim_alpha)
		draw_polyline(closed_pts, warn_halo, 5.0, true)
		draw_polyline(closed_pts, warn_line, 3.0, true)
	else:
		var border_base: Color = fill_col.darkened(0.24 if is_night else 0.20)
		var border_col: Color = Color(border_base.r, border_base.g, border_base.b, border_base.a * anim_alpha)
		var border_w: float = 2.6 if is_fixed else 1.8
		draw_polyline(closed_pts, border_col, border_w, true)

	# Help setting 15.3 (show_mistakes): dotted warning edge on wrong blankets 1.5 s after placement.
	if show_mistake_edge and not is_fixed:
		var warn_base: Color = _palette_color("warning", Color("#E57373"))
		var dot_base: Color = warn_base.lightened(0.06) if is_night else warn_base.darkened(0.10)
		var dot_col: Color = Color(dot_base.r, dot_base.g, dot_base.b, 0.96 * anim_alpha)
		var halo_base: Color = _palette_color("grid", Color("#3A3155")).darkened(0.25) if is_night else _palette_color("bg", Color("#FFF6EC")).lightened(0.65)
		var halo_col: Color = Color(halo_base.r, halo_base.g, halo_base.b, 0.82 * anim_alpha)
		_draw_dotted_rounded_rect(br, rad, dot_col, halo_col, 2.7, 10.5)

	# Small "?" marker in the middle of a NO_CAT blanket.
	if is_no_cat:
		_draw_no_cat_marker(br, fill_col, outline, text_col, is_night, anim_alpha)

	if has_scale:
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## Picture px -> screen px for the blanket quilts (BoardDecor.QUILT_REF_CELL picture px per board cell).
func _quilt_k() -> float:
	return layout.cell_size / BoardDecorScript.QUILT_REF_CELL


## Art pack blanket: the colour's quilt picture (blanket_0..5, same order as Palette.BLANKETS) stretched as
## a 9-slice onto br; NO_CAT shows the grey mystery quilt with its "?" medallion. Placement keeps its
## scale-in and alpha, and the outline ripple becomes a short plush wobble (x and y scale in counter-phase).
## MULTI_CAT keeps the warning border, show_mistakes the dotted edge. Returns false when the picture is
## missing (the caller draws the code blanket).
func _draw_quilt_blanket(
	br: Rect2,
	color_index: int,
	is_fixed: bool,
	verdict: int,
	is_night: bool,
	anim_scale: float,
	anim_alpha: float,
	ripple_t: float,
	show_mistake_edge: bool
) -> bool:
	var is_no_cat: bool = verdict == RuleCheckerScript.Verdict.NO_CAT
	var key: String = "mystery" if is_no_cat else BoardDecorScript.blanket_key(color_index)
	if BoardDecorScript.quilt_texture(key) == null:
		return false
	var sc: Vector2 = Vector2(anim_scale, anim_scale)
	if ripple_t >= 0.0 and ripple_t < 1.0:
		var fade: float = (1.0 - ripple_t) * (1.0 - ripple_t)
		var wob: float = sin(ripple_t * TAU * 1.5) * 0.035 * fade
		sc *= Vector2(1.0 + wob, 1.0 - wob)
	var center: Vector2 = br.get_center()
	var has_xform: bool = not sc.is_equal_approx(Vector2.ONE)
	if has_xform:
		draw_set_transform(center - center * sc, 0.0, sc)

	var tint: Color = BoardDecorScript.quilt_night_tint() if is_night else Color.WHITE
	var mod: Color = Color(tint.r, tint.g, tint.b, anim_alpha)
	BoardDecorScript.draw_quilt(self, key, br, _quilt_k(), mod)
	_draw_quilt_overlays(br, is_fixed, verdict, is_night, anim_alpha, show_mistake_edge)

	if has_xform:
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	return true


func _draw_quilt_overlays(
	br: Rect2,
	is_fixed: bool,
	verdict: int,
	is_night: bool,
	anim_alpha: float,
	show_mistake_edge: bool
) -> void:
	var is_no_cat: bool = verdict == RuleCheckerScript.Verdict.NO_CAT
	if is_no_cat:
		var tint: Color = BoardDecorScript.quilt_night_tint() if is_night else Color.WHITE
		var unit: float = minf(layout.cell_size, minf(br.size.x, br.size.y))
		BoardDecorScript.draw_mystery_mark(self, br.get_center(), clampf(unit * 0.42, 20.0, 56.0),
			Color(tint.r, tint.g, tint.b, anim_alpha))

	var need_outline: bool = verdict == RuleCheckerScript.Verdict.MULTI_CAT or is_fixed
	var need_mistake: bool = show_mistake_edge and not is_fixed
	if not need_outline and not need_mistake:
		return

	var rad: float = minf(BLANKET_CORNER_RADIUS, minf(br.size.x, br.size.y) * 0.24)
	if need_outline:
		var closed_pts: PackedVector2Array = _close_polyline(_rounded_rect_points(br, rad, rad, rad, rad))
		if verdict == RuleCheckerScript.Verdict.MULTI_CAT:
			var warn_col: Color = _palette_color("warning", Color("#E57373"))
			draw_polyline(closed_pts, Color(warn_col.r, warn_col.g, warn_col.b, (0.30 if is_night else 0.26) * anim_alpha), 6.0, true)
			draw_polyline(closed_pts, Color(warn_col.r, warn_col.g, warn_col.b, warn_col.a * anim_alpha), 3.0, true)
		elif is_fixed:
			var ink: Color = _outline_color()
			draw_polyline(closed_pts, Color(ink.r, ink.g, ink.b, 0.5 * anim_alpha), 2.0, true)

	if need_mistake:
		var warn_base: Color = _palette_color("warning", Color("#E57373"))
		var dot_base: Color = warn_base.lightened(0.06) if is_night else warn_base.darkened(0.10)
		var dot_col: Color = Color(dot_base.r, dot_base.g, dot_base.b, 0.96 * anim_alpha)
		var halo_base: Color = _palette_color("grid", Color("#3A3155")).darkened(0.25) if is_night else _palette_color("bg", Color("#FFF6EC")).lightened(0.65)
		var halo_col: Color = Color(halo_base.r, halo_base.g, halo_base.b, 0.82 * anim_alpha)
		_draw_dotted_rounded_rect(br, rad, dot_col, halo_col, 2.7, 10.5)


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


func _draw_hint_rect(ci: CanvasItem, is_night: bool) -> void:
	if not _has_hint_rect():
		return
	var hr: Rect2 = layout.rect_to_local(hint_rect).grow(-BLANKET_INSET)
	if hr.size.x <= 4.0 or hr.size.y <= 4.0:
		return

	var pulse: float = 0.65 if _should_reduce_motion() else (0.5 + 0.5 * sin(_hint_pulse_time * HINT_PULSE_SPEED))
	var rad: float = minf(BLANKET_CORNER_RADIUS, minf(hr.size.x, hr.size.y) * 0.24)
	var lamp_col: Color = _lamp_color()
	var outline: Color = _outline_color()
	var warm_white: Color
	if is_night:
		warm_white = _palette_color("text", Color("#F1E4D3")).lightened(0.28)
	else:
		warm_white = _palette_color("bg", Color("#FFF6EC")).lightened(0.68)

	# Gentle warm interior tint so the target footprint reads clearly on both day and night floors.
	var fill_pts: PackedVector2Array = _rounded_rect_points(hr, rad, rad, rad, rad)
	var fill_alpha: float = lerpf(0.11, 0.21, pulse) if is_night else lerpf(0.10, 0.19, pulse)
	ci.draw_colored_polygon(fill_pts, Color(lamp_col.r, lamp_col.g, lamp_col.b, fill_alpha))

	# Art pack (day): the stitched hint outline (blanket_hint) pulsing over a soft lamp glow. At night its
	# dark stitches would vanish on the dark floor, so the lamp-coloured dashes below stay.
	if not is_night and BoardDecorScript.quilt_texture("hint") != null:
		var glow_col: Color = Color(lamp_col.r, lamp_col.g, lamp_col.b, lerpf(0.34, 0.62, pulse))
		ci.draw_polyline(_close_polyline(fill_pts), glow_col, lerpf(6.0, 9.0, pulse), true)
		BoardDecorScript.draw_quilt(ci, "hint", hr, _quilt_k(), Color(1.0, 1.0, 1.0, lerpf(0.82, 1.0, pulse)))
		return

	var dash_len: float = 13.0
	var gap_len: float = 8.0
	if is_night:
		var halo_col: Color = Color(lamp_col.r, lamp_col.g, lamp_col.b, lerpf(0.24, 0.42, pulse))
		var main_col: Color = Color(lamp_col.r, lamp_col.g, lamp_col.b, lerpf(0.84, 1.0, pulse))
		var core_col: Color = Color(warm_white.r, warm_white.g, warm_white.b, lerpf(0.55, 0.85, pulse))
		_draw_dashed_rounded_rect(ci, hr, rad, halo_col, lerpf(7.4, 9.2, pulse), dash_len, gap_len)
		_draw_dashed_rounded_rect(ci, hr, rad, main_col, lerpf(3.6, 4.4, pulse), dash_len, gap_len)
		_draw_dashed_rounded_rect(ci, hr, rad, core_col, 1.8, dash_len, gap_len)
	else:
		var contrast_col: Color = Color(outline.r, outline.g, outline.b, lerpf(0.26, 0.38, pulse))
		var lamp_warm: Color = lamp_col.darkened(0.10)
		var main_col: Color = Color(lamp_warm.r, lamp_warm.g, lamp_warm.b, lerpf(0.84, 1.0, pulse))
		var core_col: Color = Color(warm_white.r, warm_white.g, warm_white.b, lerpf(0.80, 0.96, pulse))
		_draw_dashed_rounded_rect(ci, hr, rad, contrast_col, lerpf(6.6, 7.8, pulse), dash_len, gap_len)
		_draw_dashed_rounded_rect(ci, hr, rad, main_col, lerpf(4.4, 5.2, pulse), dash_len, gap_len)
		_draw_dashed_rounded_rect(ci, hr, rad, core_col, 2.2, dash_len, gap_len)


func _draw_hint_cat(ci: CanvasItem, is_night: bool) -> void:
	if not _has_hint_cat() or not state.level.in_bounds(hint_cat):
		return
	var cell_r: Rect2 = layout.cell_rect(hint_cat)
	var center: Vector2 = cell_r.get_center() + Vector2(0.0, cell_r.size.y * 0.07)
	var pulse: float = 0.65 if _should_reduce_motion() else (0.5 + 0.5 * sin(_hint_pulse_time * HINT_PULSE_SPEED))
	var ring_r: float = layout.cell_size * lerpf(0.39, 0.425, pulse)
	var lamp_col: Color = _lamp_color()
	var outline: Color = _outline_color()
	var ring_core: Color = lamp_col.lightened(0.28) if is_night else lamp_col.darkened(0.06)

	ci.draw_circle(center, ring_r * 1.14, Color(lamp_col.r, lamp_col.g, lamp_col.b, lerpf(0.14, 0.26, pulse)))
	ci.draw_circle(center, ring_r * 0.86, Color(lamp_col.r, lamp_col.g, lamp_col.b, lerpf(0.16, 0.28, pulse)))
	if not is_night:
		ci.draw_arc(center, ring_r, 0.0, TAU, 36, Color(outline.r, outline.g, outline.b, lerpf(0.18, 0.28, pulse)), 5.8, true)
	ci.draw_arc(center, ring_r, 0.0, TAU, 36, Color(lamp_col.r, lamp_col.g, lamp_col.b, lerpf(0.38, 0.60, pulse)), lerpf(6.4, 8.2, pulse), true)
	ci.draw_arc(center, ring_r, 0.0, TAU, 36, Color(ring_core.r, ring_core.g, ring_core.b, lerpf(0.86, 1.0, pulse)), lerpf(3.0, 3.8, pulse), true)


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


func _draw_invalid_flashes(ci: CanvasItem, is_night: bool) -> void:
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
		# Art pack: the red-bordered error quilt fades out with a soft warning halo.
		if BoardDecorScript.quilt_texture("error") != null:
			var tint: Color = BoardDecorScript.quilt_night_tint() if is_night else Color.WHITE
			ci.draw_polyline(closed_pts, Color(warn_col.r, warn_col.g, warn_col.b, (0.30 if is_night else 0.26) * fade), 7.0, true)
			BoardDecorScript.draw_quilt(ci, "error", fr, _quilt_k(), Color(tint.r, tint.g, tint.b, 0.9 * fade))
			continue
		var fill_col: Color = Color(warn_col.r, warn_col.g, warn_col.b, (0.34 if is_night else 0.30) * fade)
		var halo_col: Color = Color(warn_col.r, warn_col.g, warn_col.b, (0.28 if is_night else 0.24) * fade)
		var border_col: Color = Color(warn_col.r, warn_col.g, warn_col.b, (0.92 if is_night else 0.88) * fade)
		ci.draw_colored_polygon(pts, fill_col)
		ci.draw_polyline(closed_pts, halo_col, 6.5, true)
		ci.draw_polyline(closed_pts, border_col, 3.4, true)


func _ease_out_back(t: float) -> float:
	var c1: float = 4.15
	var c3: float = c1 + 1.0
	var u: float = t - 1.0
	return 1.0 + c3 * u * u * u + c1 * u * u


func _rippled_rounded_rect_points(
	br: Rect2,
	rad: float,
	ripple_t: float,
	ripple_elapsed: float
) -> PackedVector2Array:
	var base_pts: PackedVector2Array = _close_polyline(_rounded_rect_points(br, rad, rad, rad, rad))
	if base_pts.size() < 4:
		return _rounded_rect_points(br, rad, rad, rad, rad)

	var seg_count: int = base_pts.size() - 1
	var seg_lens: PackedFloat32Array = PackedFloat32Array()
	seg_lens.resize(seg_count)
	var total_len: float = 0.0
	for i: int in range(seg_count):
		var seg_l: float = base_pts[i].distance_to(base_pts[i + 1])
		seg_lens[i] = seg_l
		total_len += seg_l
	if total_len <= 1.0:
		return _rounded_rect_points(br, rad, rad, rad, rad)

	var sample_count: int = clampi(int(roundf(total_len / 10.0)), 36, 96)
	var sampled: PackedVector2Array = PackedVector2Array()
	sampled.resize(sample_count)
	var seg_idx: int = 0
	var seg_start_dist: float = 0.0
	for s_i: int in range(sample_count):
		var target_dist: float = (float(s_i) / float(sample_count)) * total_len
		while seg_idx < seg_count - 1 and seg_start_dist + seg_lens[seg_idx] < target_dist:
			seg_start_dist += seg_lens[seg_idx]
			seg_idx += 1
		var cur_seg_len: float = seg_lens[seg_idx]
		var local_t: float = 0.0
		if cur_seg_len > 0.0001:
			local_t = clampf((target_dist - seg_start_dist) / cur_seg_len, 0.0, 1.0)
		sampled[s_i] = base_pts[seg_idx].lerp(base_pts[seg_idx + 1], local_t)

	var fade: float = (1.0 - ripple_t) * (1.0 - ripple_t)
	var max_amp: float = minf(3.0, minf(br.size.x, br.size.y) * 0.04)
	var amp: float = max_amp * fade
	var wave_cycles: float = 5.0
	var out_pts: PackedVector2Array = PackedVector2Array()
	out_pts.resize(sample_count)
	for s_i: int in range(sample_count):
		var prev_pt: Vector2 = sampled[(s_i - 1 + sample_count) % sample_count]
		var next_pt: Vector2 = sampled[(s_i + 1) % sample_count]
		var tang: Vector2 = next_pt - prev_pt
		var tang_len: float = tang.length()
		var outward: Vector2 = Vector2.ZERO
		if tang_len > 0.0001:
			outward = Vector2(tang.y / tang_len, -tang.x / tang_len)
		var u: float = float(s_i) / float(sample_count)
		var phase: float = u * TAU * wave_cycles - ripple_elapsed * 14.0
		out_pts[s_i] = sampled[s_i] + outward * (sin(phase) * amp)
	return out_pts


func _desaturate_blanket_color(col: Color, is_night: bool) -> Color:
	var lum: float = col.get_luminance()
	if is_night:
		var grey_val: float = clampf(lum * 0.66, 0.36, 0.50)
		var night_grey: Color = Color(grey_val, grey_val * 0.98, grey_val * 1.05, col.a)
		return night_grey.lerp(col, 0.14)
	var day_grey_val: float = clampf(lum * 0.94, 0.72, 0.81)
	var day_grey: Color = Color(day_grey_val, day_grey_val * 0.99, day_grey_val * 0.97, col.a)
	return day_grey.lerp(col, 0.14)


func _draw_no_cat_marker(
	br: Rect2,
	fill_col: Color,
	outline: Color,
	text_col: Color,
	is_night: bool,
	alpha_scale: float = 1.0
) -> void:
	var font: Font = ThemeDB.fallback_font
	if font == null:
		return
	var unit: float = minf(layout.cell_size, minf(br.size.x, br.size.y))
	var font_size: int = clampi(int(round(unit * 0.28)), 14, 28)
	var center: Vector2 = br.get_center()

	# Subtle soft medallion behind "?" so blanket patterns never clutter the glyph.
	var disc_r: float = clampf(float(font_size) * 0.68, 10.0, unit * 0.32)
	var disc_col: Color
	var glyph_col: Color
	if is_night:
		disc_col = fill_col.darkened(0.24)
		disc_col.a = 0.72 * alpha_scale
		glyph_col = Color(text_col.r, text_col.g, text_col.b, 0.88 * alpha_scale)
	else:
		disc_col = fill_col.lightened(0.26)
		disc_col.a = 0.76 * alpha_scale
		glyph_col = Color(outline.r, outline.g, outline.b, 0.72 * alpha_scale)

	draw_circle(center, disc_r, disc_col)

	var label: String = "?"
	var text_size: Vector2 = font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size)
	var ascent: float = font.get_ascent(font_size)
	var descent: float = font.get_descent(font_size)
	var text_pos: Vector2 = Vector2(
		center.x - text_size.x * 0.5,
		center.y + (ascent - descent) * 0.44
	)
	draw_string_outline(font, text_pos, label, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size, 1, glyph_col)
	draw_string(font, text_pos, label, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size, glyph_col)


func _draw_blanket_pattern(
	br: Rect2,
	radius: float,
	color_index: int,
	base_col: Color,
	is_night: bool,
	alpha_scale: float = 1.0
) -> void:
	var pad: float = maxf(radius * 0.45, 5.0)
	var inner: Rect2 = br.grow(-pad)
	if inner.size.x <= 4.0 or inner.size.y <= 4.0:
		return

	var pat_idx: int = posmod(color_index, PATTERN_COUNT)
	var pat_col: Color = base_col.darkened(0.32 if is_night else 0.26)
	pat_col.a = (0.24 if is_night else 0.20) * alpha_scale
	var pat_light: Color = Color(1.0, 1.0, 1.0, (0.18 if is_night else 0.26) * alpha_scale)

	match pat_idx:
		0:
			# Stripes (soft vertical stripes).
			var step: float = 16.0
			var stripe_w: float = 4.0
			var x: float = inner.position.x + step * 0.5
			while x < inner.end.x:
				draw_line(Vector2(x, inner.position.y), Vector2(x, inner.end.y), pat_col, stripe_w, true)
				x += step
		1:
			# Dots (staggered clean soft polka dots).
			var step: float = 18.0
			var dot_r: float = 3.0
			var dot_col: Color = pat_light
			dot_col.a = (0.28 if is_night else 0.38) * alpha_scale
			var row: int = 0
			var y: float = inner.position.y + step * 0.45
			while y < inner.end.y:
				var offset_x: float = (step * 0.5) if (row % 2 == 1) else 0.0
				var x: float = inner.position.x + step * 0.45 + offset_x
				while x < inner.end.x:
					draw_circle(Vector2(x, y), dot_r, dot_col)
					x += step
				y += step * 0.85
				row += 1
		2:
			# Small checks (subtle gingham squares).
			var step: float = 18.0
			var sq_size: float = 7.5
			var check_col: Color = pat_col
			check_col.a = (0.18 if is_night else 0.16) * alpha_scale
			var row: int = 0
			var y: float = inner.position.y + 3.0
			while y + sq_size <= inner.end.y:
				var col_idx: int = row % 2
				var x: float = inner.position.x + 3.0 + float(col_idx) * step * 0.5
				while x + sq_size <= inner.end.x:
					draw_rect(Rect2(Vector2(x, y), Vector2(sq_size, sq_size)), check_col, true)
					x += step
				y += step * 0.5
				row += 1
		3:
			# Diagonal lines (45-degree lines clipped cleanly to inner rect).
			var step: float = 15.0
			var diag_span: float = inner.size.x + inner.size.y
			var d: float = step * 0.5
			while d < diag_span:
				var p0: Vector2 = Vector2(inner.position.x + d, inner.position.y)
				var p1: Vector2 = Vector2(inner.position.x, inner.position.y + d)
				var clipped: PackedVector2Array = _clip_segment_to_rect(p0, p1, inner)
				if clipped.size() == 2:
					draw_line(clipped[0], clipped[1], pat_col, 2.2, true)
				d += step
		4:
			# Tiny hearts (staggered pattern).
			var step: float = 22.0
			var heart_r: float = 3.8
			var row: int = 0
			var y: float = inner.position.y + heart_r + 4.0
			while y + heart_r < inner.end.y:
				var offset_x: float = (step * 0.5) if (row % 2 == 1) else 0.0
				var x: float = inner.position.x + heart_r + 4.0 + offset_x
				while x + heart_r < inner.end.x:
					_draw_tiny_heart(Vector2(x, y), heart_r, pat_col)
					x += step
				y += step * 0.82
				row += 1
		5:
			# Waves (gentle horizontal sine ripples).
			var row_step: float = 17.0
			var wave_amp: float = 2.8
			var wave_len: float = 20.0
			var y: float = inner.position.y + wave_amp + 4.0
			while y + wave_amp < inner.end.y:
				var wave_pts: PackedVector2Array = PackedVector2Array()
				var x: float = inner.position.x
				while x <= inner.end.x:
					var phase: float = (x - inner.position.x) / wave_len * TAU
					wave_pts.append(Vector2(x, y + sin(phase) * wave_amp))
					x += 3.0
				if wave_pts.size() >= 2:
					draw_polyline(wave_pts, pat_col, 1.9, true)
				y += row_step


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


func _draw_preview(ci: CanvasItem, is_night: bool) -> void:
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
	var fabric_base: Color = _palette_blanket_color(color_idx)
	var tint: Color = BoardDecorScript.quilt_night_tint() if is_night else Color.WHITE
	var quilt_key: String = "error" if _preview_status == DragLogicScript.Status.BLOCKED else BoardDecorScript.blanket_key(color_idx)
	var use_quilt: bool = BoardDecorScript.quilt_texture(quilt_key) != null

	if _preview_status == DragLogicScript.Status.BLOCKED and use_quilt:
		# Art pack: the red-bordered error quilt, see-through, with the warning edge on top.
		var warn_q: Color = _palette_color("warning", Color("#E57373"))
		BoardDecorScript.draw_quilt(ci, "error", pr, _quilt_k(), Color(tint.r, tint.g, tint.b, 0.72))
		ci.draw_polyline(closed_pts, Color(warn_q.r, warn_q.g, warn_q.b, 0.9), 3.0, true)
		return

	if use_quilt:
		# Art pack: the predicted colour's quilt, see-through, under the status edge below.
		BoardDecorScript.draw_quilt(ci, quilt_key, pr, _quilt_k(), Color(tint.r, tint.g, tint.b, 0.58 if is_night else 0.6))

	if _preview_status == DragLogicScript.Status.BLOCKED:
		var warn_col: Color = _palette_color("warning", Color("#E57373"))
		var blocked_fabric: Color = Color(fabric_base.r, fabric_base.g, fabric_base.b, 0.24 if is_night else 0.26)
		ci.draw_colored_polygon(pts, blocked_fabric)
		var warn_tint: Color = Color(warn_col.r, warn_col.g, warn_col.b, 0.26 if is_night else 0.22)
		ci.draw_colored_polygon(pts, warn_tint)
		ci.draw_polyline(closed_pts, warn_col, 3.6, true)
		return

	# Semi-transparent fabric preview fallback when painted quilt texture is unavailable.
	if not use_quilt:
		var fabric_alpha: float = 0.46 if is_night else 0.45
		var fabric_fill: Color = Color(fabric_base.r, fabric_base.g, fabric_base.b, fabric_alpha)
		ci.draw_colored_polygon(pts, fabric_fill)

	match _preview_status:
		DragLogicScript.Status.CORRECT:
			var pos_col: Color = _palette_color("positive", Color("#7BC47F"))
			var pos_glow: Color = Color(pos_col.r, pos_col.g, pos_col.b, 0.24 if is_night else 0.22)
			var pos_edge: Color = pos_col.darkened(0.28)
			pos_edge.a = 0.35 if is_night else 0.40
			ci.draw_polyline(closed_pts, pos_glow, 7.2, true)
			ci.draw_polyline(closed_pts, pos_edge, 5.2, true)
			ci.draw_polyline(closed_pts, pos_col, 4.0, true)
		DragLogicScript.Status.MULTI_CAT:
			var warn_col: Color = _palette_color("warning", Color("#E57373"))
			var warn_back: Color = Color(outline.r, outline.g, outline.b, 0.16 if is_night else 0.12)
			_draw_dashed_rounded_rect(ci, pr, rad, warn_back, 4.8, 11.0, 7.0)
			_draw_dashed_rounded_rect(ci, pr, rad, warn_col, 3.4, 11.0, 7.0)
		_:
			# OK and NO_CAT: warm white solid border with subtle contrast halo for day/night clarity.
			var warm_white: Color
			if is_night:
				warm_white = _palette_color("text", Color("#F1E4D3")).lightened(0.22)
				warm_white.a = 0.92
			else:
				warm_white = _palette_color("bg", Color("#FFF6EC")).lightened(0.55)
				warm_white.a = 0.96
			var backing: Color = Color(outline.r, outline.g, outline.b, 0.26 if is_night else 0.22)
			ci.draw_polyline(closed_pts, backing, 4.6, true)
			ci.draw_polyline(closed_pts, warm_white, 3.0, true)


func _draw_tiny_heart(center: Vector2, r: float, col: Color) -> void:
	var pts: PackedVector2Array = PackedVector2Array()
	var steps: int = 14
	for i: int in range(steps):
		var t: float = float(i) / float(steps) * TAU
		var hx: float = 16.0 * pow(sin(t), 3.0)
		var hy: float = -(13.0 * cos(t) - 5.0 * cos(2.0 * t) - 2.0 * cos(3.0 * t) - cos(4.0 * t))
		pts.append(center + Vector2(hx, hy) * (r / 16.0))
	draw_colored_polygon(pts, col)


func _draw_dashed_rounded_rect(
	ci: CanvasItem,
	rect: Rect2,
	radius: float,
	color: Color,
	width: float,
	dash_len: float,
	gap_len: float
) -> void:
	var pts: PackedVector2Array = _close_polyline(
		_rounded_rect_points(rect, radius, radius, radius, radius)
	)
	if pts.size() < 2:
		return

	var drawing_dash: bool = true
	var remaining: float = dash_len
	var current_seg: PackedVector2Array = PackedVector2Array()

	for i: int in range(pts.size() - 1):
		var a: Vector2 = pts[i]
		var b: Vector2 = pts[i + 1]
		var seg_len: float = a.distance_to(b)
		if seg_len < 0.001:
			continue
		var dir: Vector2 = (b - a) / seg_len
		var pos: float = 0.0

		while pos < seg_len:
			var step: float = minf(remaining, seg_len - pos)
			var p_start: Vector2 = a + dir * pos
			var p_end: Vector2 = a + dir * (pos + step)
			if drawing_dash:
				if current_seg.is_empty():
					current_seg.append(p_start)
				current_seg.append(p_end)
			pos += step
			remaining -= step
			if remaining <= 0.001:
				if drawing_dash and current_seg.size() >= 2:
					ci.draw_polyline(current_seg, color, width, true)
				current_seg = PackedVector2Array()
				drawing_dash = not drawing_dash
				remaining = dash_len if drawing_dash else gap_len

	if drawing_dash and current_seg.size() >= 2:
		ci.draw_polyline(current_seg, color, width, true)


func _clip_segment_to_rect(p0: Vector2, p1: Vector2, r: Rect2) -> PackedVector2Array:
	# Liang-Barsky exact line-segment clipping against an axis-aligned Rect2.
	var dx: float = p1.x - p0.x
	var dy: float = p1.y - p0.y
	var t0: float = 0.0
	var t1: float = 1.0

	var p_vals: Array[float] = [-dx, dx, -dy, dy]
	var q_vals: Array[float] = [
		p0.x - r.position.x,
		r.end.x - p0.x,
		p0.y - r.position.y,
		r.end.y - p0.y,
	]

	for i: int in range(4):
		var pv: float = p_vals[i]
		var qv: float = q_vals[i]
		if absf(pv) < 0.00001:
			if qv < 0.0:
				return PackedVector2Array()
		else:
			var t: float = qv / pv
			if pv < 0.0:
				if t > t1:
					return PackedVector2Array()
				if t > t0:
					t0 = t
			else:
				if t < t0:
					return PackedVector2Array()
				if t < t1:
					t1 = t

	return PackedVector2Array([
		Vector2(p0.x + t0 * dx, p0.y + t0 * dy),
		Vector2(p0.x + t1 * dx, p0.y + t1 * dy),
	])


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
