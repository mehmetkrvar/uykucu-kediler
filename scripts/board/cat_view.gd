class_name CatView
extends Control

## Procedural cozy placeholder cat rendered purely with CanvasItem draw_* calls.
## Displays cat fur, posture/expression for WAITING / RESTLESS / SLEEPING,
## curl-to-sleep and wake-stretch transitions, rising "z" sleep letters,
## a readable number badge above the head, special-kind icon, and idle/reaction
## animations respecting SaveManager settings.reduce_motion.

const CatDataScript = preload("res://scripts/core/cat_data.gd")
const SignatureCatsScript = preload("res://scripts/core/signature_cats.gd")
const CatCatalogScript = preload("res://scripts/core/cat_catalog.gd")
const AppSettingsScript = preload("res://scripts/core/app_settings.gd")
const CatSpriteScript = preload("res://scripts/board/cat_sprite.gd")

enum State { WAITING, RESTLESS, SLEEPING }
enum _Reaction { NONE, LOOK_UP, YAWN }

const BLINK_MIN_SEC: float = 3.0
const BLINK_MAX_SEC: float = 6.0
const BLINK_DURATION_SEC: float = 0.14
const LOOK_UP_DURATION_SEC: float = 0.7
const YAWN_DURATION_SEC: float = 0.8
const EAR_FLICK_WAIT_SEC: float = 0.95
const EAR_FLICK_MAX_RAD: float = 0.24
const BREATH_MAX_SCALE: float = 1.03
const BREATH_HALF_CYCLE_SEC: float = 1.5

const CURL_DURATION_SEC: float = 0.4
const WAKE_STRETCH_DURATION_SEC: float = 0.35
const HEAD_SHAKE_DURATION_SEC: float = 0.45
const HEAD_SHAKE_MAX_RAD: float = 0.28
const MYSTERY_BOB_SPEED: float = 2.6
const ZZZ_MIN_INTERVAL_SEC: float = 2.5
const ZZZ_MAX_INTERVAL_SEC: float = 4.0
const ZZZ_LIFETIME_SEC: float = 1.6
const ZZZ_MAX_AUTO: int = 2
const ZZZ_MAX_TOTAL: int = 4

# Day 19 night look (Palette.is_night()): waiting cats are sleepier. Day look is unchanged.
const NIGHT_BLINK_MIN_SEC: float = 5.0
const NIGHT_BLINK_MAX_SEC: float = 9.0
const NIGHT_BLINK_DURATION_SEC: float = 0.55
## Eye close amount of a slow night blink (heavy, half-closed lids).
const NIGHT_BLINK_EYE_CLOSE: float = 0.50
## Eye close amount of a waiting cat's resting eyes at night (slightly drooping lids).
const NIGHT_REST_EYE_CLOSE: float = 0.22
const NIGHT_YAWN_MIN_SEC: float = 12.0
const NIGHT_YAWN_MAX_SEC: float = 25.0
const NIGHT_YAWN_DURATION_SEC: float = 1.2
## How far a waiting cat's tail relaxes toward the curled pose at night (0 = day pose).
const NIGHT_TAIL_RELAX: float = 0.32

const FUR_PALETTE: Array[Color] = [
	Color("#FFF6E5"), # warm cream
	Color("#F7BE84"), # marmalade ginger
	Color("#D2D0E4"), # soft blue-grey
	Color("#EBD2A9"), # butterscotch biscuit
	Color("#CAA68C"), # cozy mocha
	Color("#F6C7C2"), # soft peach-rose
]

const PAIR_PALETTE: Array[Color] = [
	Color("#E66F93"), # soft rose
	Color("#5BA8DE"), # sky blue
	Color("#55B98A"), # fresh mint
	Color("#9D7BE0"), # soft lavender
	Color("#EE944A"), # warm apricot
	Color("#3FA6A6"), # calm teal
]


## Painted body picture: rect inside the cell, as fractions of the cell's short side (s).
const SPRITE_TOP_FRAC: float = 0.32
const SPRITE_BOTTOM_FRAC: float = 0.97
const SPRITE_WIDTH_FRAC: float = 0.92
const SPRITE_LONG_WIDTH_FRAC: float = 1.18
const SPRITE_KITTEN_SCALE: float = 0.82
## Night: warm, slightly dimmed picture (matches _apply_night_fur_tint on the procedural cat).
const SPRITE_NIGHT_MODULATE: Color = Color(0.95, 0.91, 0.84, 1.0)


## Golden aura halo drawn behind the painted body (the body sprite is also drawn behind the parent).
class _SpriteBackLayer:
	extends Control

	var owner_view: Control = null

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		show_behind_parent = true

	func _draw() -> void:
		if owner_view != null and is_instance_valid(owner_view):
			owner_view.call("_draw_sprite_back_layer", self)


class _ZzzItem:
	var age: float = 0.0
	var lifetime: float = 1.6
	var start_x_frac: float = 0.21
	var start_y_frac: float = 0.49
	var drift_x_frac: float = 0.15
	var rise_y_frac: float = 0.34
	var sway_amp_frac: float = 0.04
	var sway_freq: float = 1.35
	var sway_phase: float = 0.0
	var size_scale: float = 1.0
	var glyph: String = "z"
	var is_auto: bool = true


signal badge_visual_changed

var cat: CatDataScript = null
var state: State = State.WAITING
## When true (set by BoardView), badges & kind icons are drawn in batched passes by BoardView's
## shared badge layer instead of breaking GL batching per CatView.
var defer_badge_to_board: bool = false
var badge_text: String = "":
	set(value):
		if badge_text != value:
			badge_text = value
			_sync_sprite_state()
			badge_visual_changed.emit()
			if not defer_badge_to_board:
				queue_redraw()

## Orange badge: the cat's own kind rule (shape, pair, neighbours, window) is not met yet.
var badge_warn: bool = false:
	set(value):
		if badge_warn != value:
			badge_warn = value
			_sync_sprite_state()
			badge_visual_changed.emit()
			if not defer_badge_to_board:
				queue_redraw()

## Mystery cat: > 0 shows this number instead of "?" while sleeping.
var revealed_number: int = 0:
	set(value):
		if revealed_number != value:
			revealed_number = value
			badge_visual_changed.emit()
			if not defer_badge_to_board:
				queue_redraw()

## Twin/kitten/mother/mirror group accent; alpha 0 = none.
var pair_color: Color = Color(0.0, 0.0, 0.0, 0.0):
	set(value):
		if pair_color != value:
			pair_color = value
			badge_visual_changed.emit()
			queue_redraw()

## Mirror cat: which side of the cat faces the board's middle (-1 left, +1 right, 0 unset).
var mirror_side: int = 0:
	set(value):
		var clamped: int = clampi(value, -1, 1)
		if mirror_side != clamped:
			mirror_side = clamped
			_sync_sprite_look()
			queue_redraw()

## Room index (0..23) for a signature cat look; -1 = regular board cat.
var signature_room: int = -1:
	set(value):
		if signature_room != value:
			signature_room = value
			_sync_sprite_look()
			queue_redraw()

## Day 20: arbitrary catalog look Dictionary (takes precedence over signature_room when non-empty).
var custom_look: Dictionary = {}:
	set(value):
		custom_look = value
		_sync_sprite_look()
		queue_redraw()

## Day 20: renders the cat as a soft muted silhouette (used for locked album portraits).
var silhouette: bool = false:
	set(value):
		if silhouette != value:
			silhouette = value
			_sync_sprite_look()
			_update_processing()
			queue_redraw()

## Day 20 (design 9.4): warm shimmering golden aura + sparkles (Golden Guest / Golden Fur).
var golden_aura: bool = false:
	set(value):
		if golden_aura != value:
			golden_aura = value
			_sync_sprite_look()
			_update_processing()
			queue_redraw()

## When false, omits the puzzle number and special-kind badges (used on portrait cards).
var show_badge: bool = true:
	set(value):
		if show_badge != value:
			show_badge = value
			badge_visual_changed.emit()
			if not defer_badge_to_board:
				queue_redraw()

var _draw_sig_look: Dictionary = {}
var _golden_time: float = 0.0

## Painted body (CatSpriteView child, drawn behind this node's own marks); procedural body is the fallback.
var _sprite: CatSpriteScript = null
var _sprite_back: _SpriteBackLayer = null

var _blink_timer: Timer = null
var _is_blinking: bool = false
var _reaction: _Reaction = _Reaction.NONE
var _reaction_amount: float = 0.0:
	set(value):
		if not is_equal_approx(_reaction_amount, value):
			_reaction_amount = value
			_sync_sprite_state()
			_sync_sprite_pose()
			if _needs_cat_view_pose_redraw():
				queue_redraw()
var _reaction_timer: Timer = null
var _reaction_tween: Tween = null
var _ear_flick_timer: Timer = null
var _ear_flick_tween: Tween = null
var _ear_flick_angle: float = 0.0:
	set(value):
		if not is_equal_approx(_ear_flick_angle, value):
			_ear_flick_angle = value
			_sync_sprite_pose()
			if _needs_cat_view_pose_redraw():
				queue_redraw()
var _ear_flick_side: int = 1
var _breath_tween: Tween = null
var _breath_scale: float = 1.0:
	set(value):
		if not is_equal_approx(_breath_scale, value):
			_breath_scale = value
			# When the painted CatSpriteView is active, it breathes via its own transform; skipping
			# CatView.queue_redraw() avoids 60 Hz full badge+text redraws on every sleeping cat.
			if not _sprite_active():
				queue_redraw()
var _sleep_delay_tween: Tween = null
var _settle_tween: Tween = null
var _settle_scale: Vector2 = Vector2.ONE:
	set(value):
		if not _settle_scale.is_equal_approx(value):
			_settle_scale = value
			_sync_sprite_pose()
			if _needs_cat_view_pose_redraw():
				queue_redraw()

var _curl_active: bool = false
var _curl_elapsed: float = 0.0
var _curl_from: float = 0.0
var _curl_progress: float = 0.0
var _curl_from_restless: bool = false
var _pending_settle_after_curl: bool = false

var _stretch_active: bool = false
var _stretch_elapsed: float = 0.0
var _stretch_progress: float = 0.0
var _stretch_from_curl: float = 0.0

var _shake_active: bool = false
var _shake_elapsed: float = 0.0
var _shake_angle: float = 0.0
var _mystery_bob_time: float = 0.0

var _zzz_timer: Timer = null
var _zzz_items: Array[_ZzzItem] = []
var _passive_redraw_accum: float = 0.0
const PASSIVE_REDRAW_INTERVAL_SEC: float = 1.0 / 24.0

var _rng: RandomNumberGenerator = RandomNumberGenerator.new()

## Night yawns: one-shot timer driven by the cat's own seeded rng (see _seed_yawn_rng).
var _yawn_timer: Timer = null
var _yawn_rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rng.randomize()
	_seed_yawn_rng()
	set_process(false)
	_sprite_back = _SpriteBackLayer.new()
	_sprite_back.name = "SpriteBack"
	_sprite_back.owner_view = self
	_sprite_back.visible = false
	add_child(_sprite_back)
	_sprite = CatSpriteScript.new()
	_sprite.name = "CatSprite"
	_sprite.show_behind_parent = true
	_sprite.visible = false
	add_child(_sprite)
	resized.connect(_layout_sprite)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var palette_node: Node = _get_palette()
	if palette_node != null and palette_node.has_signal("theme_changed"):
		if not palette_node.theme_changed.is_connected(_on_theme_changed):
			palette_node.theme_changed.connect(_on_theme_changed)

	_blink_timer = Timer.new()
	_blink_timer.name = "BlinkTimer"
	_blink_timer.one_shot = true
	_blink_timer.timeout.connect(_on_blink_timeout)
	add_child(_blink_timer)

	_reaction_timer = Timer.new()
	_reaction_timer.name = "ReactionTimer"
	_reaction_timer.one_shot = true
	_reaction_timer.timeout.connect(_on_reaction_timeout)
	add_child(_reaction_timer)

	_ear_flick_timer = Timer.new()
	_ear_flick_timer.name = "EarFlickTimer"
	_ear_flick_timer.one_shot = true
	_ear_flick_timer.timeout.connect(_on_ear_flick_timeout)
	add_child(_ear_flick_timer)

	_zzz_timer = Timer.new()
	_zzz_timer.name = "ZzzTimer"
	_zzz_timer.one_shot = true
	_zzz_timer.timeout.connect(_on_zzz_timeout)
	add_child(_zzz_timer)

	_yawn_timer = Timer.new()
	_yawn_timer.name = "NightYawnTimer"
	_yawn_timer.one_shot = true
	_yawn_timer.timeout.connect(_on_night_yawn_timeout)
	add_child(_yawn_timer)

	if _reaction != _Reaction.NONE:
		var dur: float = YAWN_DURATION_SEC if _reaction == _Reaction.YAWN else LOOK_UP_DURATION_SEC
		_start_reaction(_reaction, dur)

	_sync_state_animations()
	_schedule_next_blink(true)
	_sync_night_yawn()
	_update_processing()
	_sync_sprite_look()
	queue_redraw()


func _exit_tree() -> void:
	_kill_reaction_tween()
	_kill_breath_tween()
	_kill_ear_flick_tween()
	_kill_sleep_delay_tween()
	_kill_settle_tween()
	_curl_active = false
	_stretch_active = false
	_finish_shake()
	_mystery_bob_time = 0.0
	_pending_settle_after_curl = false
	_zzz_items.clear()
	if _zzz_timer != null:
		_zzz_timer.stop()
	set_process(false)
	var palette_node: Node = _get_palette()
	if palette_node != null and palette_node.has_signal("theme_changed"):
		if palette_node.theme_changed.is_connected(_on_theme_changed):
			palette_node.theme_changed.disconnect(_on_theme_changed)


func _process(delta: float) -> void:
	var fast_dirty: bool = false
	var passive_dirty: bool = false

	if _curl_active:
		_curl_elapsed += delta
		var frac: float = clampf(_curl_elapsed / CURL_DURATION_SEC, 0.0, 1.0)
		_curl_progress = lerpf(_curl_from, 1.0, frac)
		fast_dirty = true
		if _curl_elapsed >= CURL_DURATION_SEC:
			_finish_curl()

	if _stretch_active:
		_stretch_elapsed += delta
		_stretch_progress = clampf(_stretch_elapsed / WAKE_STRETCH_DURATION_SEC, 0.0, 1.0)
		fast_dirty = true
		if _stretch_elapsed >= WAKE_STRETCH_DURATION_SEC:
			_finish_stretch()

	if _shake_active:
		if _should_reduce_motion():
			_finish_shake()
		else:
			_shake_elapsed += delta
			if _shake_elapsed >= HEAD_SHAKE_DURATION_SEC:
				_finish_shake()
			else:
				var u: float = clampf(_shake_elapsed / HEAD_SHAKE_DURATION_SEC, 0.0, 1.0)
				var decay: float = exp(-1.6 * u)
				_shake_angle = -sin(u * TAU * 1.5) * HEAD_SHAKE_MAX_RAD * decay
		fast_dirty = true

	if _needs_mystery_bob():
		_mystery_bob_time += delta
		passive_dirty = true

	if _needs_golden_shimmer():
		_golden_time += delta
		passive_dirty = true

	if not _zzz_items.is_empty():
		var write_idx: int = 0
		for i: int in range(_zzz_items.size()):
			var item: _ZzzItem = _zzz_items[i]
			item.age += delta
			if item.age < item.lifetime:
				_zzz_items[write_idx] = item
				write_idx += 1
		if write_idx < _zzz_items.size():
			_zzz_items.resize(write_idx)
		passive_dirty = true

	if fast_dirty:
		_passive_redraw_accum = 0.0
		_sync_sprite_pose()
		if _needs_golden_shimmer() and _sprite_back != null and _sprite_back.visible:
			_sprite_back.queue_redraw()
		if _needs_cat_view_pose_redraw() or not _zzz_items.is_empty() or _needs_golden_shimmer():
			queue_redraw()
	elif passive_dirty:
		_passive_redraw_accum += delta
		if _passive_redraw_accum >= PASSIVE_REDRAW_INTERVAL_SEC or _zzz_items.is_empty():
			_passive_redraw_accum = 0.0
			_sync_sprite_pose()
			if _needs_golden_shimmer() and _sprite_back != null and _sprite_back.visible:
				_sprite_back.queue_redraw()
			if not _zzz_items.is_empty() or _needs_golden_shimmer() or _needs_cat_view_pose_redraw():
				queue_redraw()
	_update_processing()


static func pair_color_for(group: int) -> Color:
	if group <= 0:
		return Color(0.0, 0.0, 0.0, 0.0)
	var idx: int = posmod(group - 1, PAIR_PALETTE.size())
	return PAIR_PALETTE[idx]


func setup(c: CatDataScript) -> void:
	cat = c
	_seed_yawn_rng()
	_sync_night_yawn()
	_update_processing()
	_sync_sprite_look()
	queue_redraw()


## Night yawn scheduling (Day 19): true while a sleepy yawn is queued for this waiting cat.
func is_night_yawn_scheduled() -> bool:
	return _yawn_timer != null and not _yawn_timer.is_stopped()


func set_state(s: State) -> void:
	_kill_sleep_delay_tween()
	if state == s:
		return
	var prev_state: State = state
	var prev_curl: float = _effective_curl()
	state = s
	badge_visual_changed.emit()

	if state != State.WAITING:
		_is_blinking = false

	if state == State.SLEEPING:
		_clear_reaction()
		_finish_shake()
		_stretch_active = false
		_stretch_elapsed = 0.0
		_stretch_progress = 0.0
		_stretch_from_curl = 0.0
		_pending_settle_after_curl = false
		if is_inside_tree() and not _should_reduce_motion():
			_curl_active = true
			_curl_elapsed = 0.0
			_curl_from = prev_curl
			_curl_progress = prev_curl
			_curl_from_restless = prev_state == State.RESTLESS
		else:
			_curl_active = false
			_curl_elapsed = 0.0
			_curl_from = 1.0
			_curl_progress = 1.0
			_curl_from_restless = false
	else:
		_stop_settle_bounce()
		_pending_settle_after_curl = false
		_curl_active = false
		_curl_elapsed = 0.0
		_curl_from = 0.0
		_curl_progress = 0.0
		_curl_from_restless = false
		if prev_state == State.SLEEPING and is_inside_tree() and not _should_reduce_motion():
			_stretch_active = true
			_stretch_elapsed = 0.0
			_stretch_progress = 0.0
			_stretch_from_curl = maxf(prev_curl, 0.25)
		else:
			_stretch_active = false
			_stretch_elapsed = 0.0
			_stretch_progress = 0.0
			_stretch_from_curl = 0.0

	_sync_state_animations()
	_sync_night_yawn()
	_sync_sprite_state()
	_sync_sprite_pose()
	queue_redraw()


func play_sleep(delay: float) -> void:
	_kill_sleep_delay_tween()
	if not is_inside_tree():
		set_state(State.SLEEPING)
		return
	if delay <= 0.0:
		_execute_play_sleep()
		return
	_sleep_delay_tween = create_tween()
	_sleep_delay_tween.tween_interval(delay)
	_sleep_delay_tween.tween_callback(_execute_play_sleep)


func spawn_zzz() -> void:
	if state != State.SLEEPING or _should_reduce_motion():
		return
	if _zzz_items.size() >= ZZZ_MAX_TOTAL:
		return
	_add_zzz_item(false)


func is_curling() -> bool:
	return _curl_active


func is_stretching() -> bool:
	return _stretch_active


func zzz_count() -> int:
	return _zzz_items.size()


func shake_head() -> void:
	if _should_reduce_motion():
		if _shake_active:
			_finish_shake()
			_update_processing()
			queue_redraw()
		return
	_shake_active = true
	_shake_elapsed = 0.0
	_shake_angle = 0.0
	_update_processing()
	queue_redraw()


func is_shaking_head() -> bool:
	return _shake_active


func look_up() -> void:
	if state == State.SLEEPING:
		return
	_start_reaction(_Reaction.LOOK_UP, LOOK_UP_DURATION_SEC)


func yawn() -> void:
	if state == State.SLEEPING:
		return
	_start_reaction(_Reaction.YAWN, YAWN_DURATION_SEC)


func _execute_play_sleep() -> void:
	_sleep_delay_tween = null
	var was_sleeping: bool = state == State.SLEEPING
	if not was_sleeping:
		set_state(State.SLEEPING)
	if _curl_active:
		_pending_settle_after_curl = true
	else:
		_pending_settle_after_curl = false
		_trigger_settle_bounce()


func _finish_curl() -> void:
	_curl_active = false
	_curl_elapsed = 0.0
	_curl_progress = 1.0
	_curl_from = 1.0
	_curl_from_restless = false
	if state == State.SLEEPING:
		_start_breathing()
		if _pending_settle_after_curl:
			_pending_settle_after_curl = false
			_trigger_settle_bounce()


func _finish_stretch() -> void:
	_stretch_active = false
	_stretch_elapsed = 0.0
	_stretch_progress = 0.0
	_stretch_from_curl = 0.0


func _finish_shake() -> void:
	_shake_active = false
	_shake_elapsed = 0.0
	_shake_angle = 0.0


func _is_mystery_back() -> bool:
	return cat != null and cat.kind == CatDataScript.Kind.MYSTERY and state != State.SLEEPING


func _needs_mystery_bob() -> bool:
	return _is_mystery_back() and is_inside_tree() and not _should_reduce_motion()


func _needs_golden_shimmer() -> bool:
	return golden_aura and not silhouette and is_inside_tree() and not _should_reduce_motion()


func _update_processing() -> void:
	set_process(
		_curl_active
		or _stretch_active
		or _shake_active
		or not _zzz_items.is_empty()
		or _needs_mystery_bob()
		or _needs_golden_shimmer()
	)


func _effective_curl() -> float:
	if state == State.SLEEPING:
		if _curl_active:
			return _ease_in_out_cubic(_curl_progress)
		return 1.0
	if _stretch_active:
		var uncurl_frac: float = clampf(_stretch_progress / 0.45, 0.0, 1.0)
		return _stretch_from_curl * (1.0 - _ease_out_quad(uncurl_frac))
	return 0.0


func _add_zzz_item(is_auto: bool) -> void:
	var item: _ZzzItem = _ZzzItem.new()
	item.age = 0.0
	item.lifetime = ZZZ_LIFETIME_SEC
	item.start_x_frac = _rng.randf_range(0.18, 0.24)
	item.start_y_frac = _rng.randf_range(0.47, 0.52)
	item.drift_x_frac = _rng.randf_range(0.11, 0.17)
	item.rise_y_frac = _rng.randf_range(0.31, 0.37)
	item.sway_amp_frac = _rng.randf_range(0.032, 0.048)
	item.sway_freq = _rng.randf_range(1.15, 1.55)
	item.sway_phase = _rng.randf_range(0.0, TAU)
	item.size_scale = _rng.randf_range(0.92, 1.12)
	item.glyph = "z"
	item.is_auto = is_auto
	_zzz_items.append(item)
	_update_processing()
	queue_redraw()


func _schedule_next_zzz() -> void:
	if _zzz_timer == null or not is_inside_tree():
		return
	if state != State.SLEEPING or _should_reduce_motion():
		_zzz_timer.stop()
		return
	_zzz_timer.start(_rng.randf_range(ZZZ_MIN_INTERVAL_SEC, ZZZ_MAX_INTERVAL_SEC))


func _stop_zzz() -> void:
	if _zzz_timer != null:
		_zzz_timer.stop()
	if not _zzz_items.is_empty():
		_zzz_items.clear()


func _on_zzz_timeout() -> void:
	if state != State.SLEEPING or not is_inside_tree() or _should_reduce_motion():
		return
	if _zzz_items.size() < ZZZ_MAX_AUTO:
		_add_zzz_item(true)
	_schedule_next_zzz()


func _trigger_settle_bounce() -> void:
	_kill_settle_tween()
	_settle_scale = Vector2.ONE
	if not is_inside_tree() or _should_reduce_motion():
		return
	_settle_tween = create_tween()
	_settle_tween.tween_property(self, "_settle_scale", Vector2(1.10, 0.90), 0.08) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_settle_tween.tween_property(self, "_settle_scale", Vector2(0.97, 1.04), 0.11) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_settle_tween.tween_property(self, "_settle_scale", Vector2.ONE, 0.13) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


func _stop_settle_bounce() -> void:
	_kill_settle_tween()
	_settle_scale = Vector2.ONE


func _kill_sleep_delay_tween() -> void:
	if _sleep_delay_tween != null and _sleep_delay_tween.is_valid():
		_sleep_delay_tween.kill()
	_sleep_delay_tween = null


func _kill_settle_tween() -> void:
	if _settle_tween != null and _settle_tween.is_valid():
		_settle_tween.kill()
	_settle_tween = null


func _sync_state_animations() -> void:
	if state == State.SLEEPING:
		_stop_ear_flick()
		if _should_reduce_motion():
			_stop_breathing()
			_stop_zzz()
		else:
			if _curl_active:
				_stop_breathing()
			else:
				_start_breathing()
			_schedule_next_zzz()
	elif state == State.RESTLESS:
		_stop_breathing()
		_stop_zzz()
		_start_ear_flick_schedule()
	else:
		_stop_breathing()
		_stop_zzz()
		_stop_ear_flick()
	if _sprite != null:
		_sprite.refresh_motion()
	_update_processing()


func _start_breathing() -> void:
	_kill_breath_tween()
	_breath_scale = 1.0
	if state != State.SLEEPING or _curl_active or not is_inside_tree() or _should_reduce_motion():
		return
	_breath_tween = create_tween()
	_breath_tween.set_loops()
	_breath_tween.tween_property(self, "_breath_scale", BREATH_MAX_SCALE, BREATH_HALF_CYCLE_SEC) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_breath_tween.tween_property(self, "_breath_scale", 1.0, BREATH_HALF_CYCLE_SEC) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


func _stop_breathing() -> void:
	_kill_breath_tween()
	_breath_scale = 1.0


func _kill_breath_tween() -> void:
	if _breath_tween != null and _breath_tween.is_valid():
		_breath_tween.kill()
	_breath_tween = null


func _start_ear_flick_schedule() -> void:
	_stop_ear_flick()
	if state != State.RESTLESS or not is_inside_tree() or _should_reduce_motion():
		return
	if _ear_flick_timer != null:
		_ear_flick_timer.start(EAR_FLICK_WAIT_SEC)


func _stop_ear_flick() -> void:
	_kill_ear_flick_tween()
	if _ear_flick_timer != null:
		_ear_flick_timer.stop()
	_ear_flick_angle = 0.0


func _kill_ear_flick_tween() -> void:
	if _ear_flick_tween != null and _ear_flick_tween.is_valid():
		_ear_flick_tween.kill()
	_ear_flick_tween = null


func _on_ear_flick_timeout() -> void:
	if state != State.RESTLESS or not is_inside_tree() or _should_reduce_motion():
		_ear_flick_angle = 0.0
		return
	_kill_ear_flick_tween()
	_ear_flick_tween = create_tween()
	_ear_flick_tween.tween_property(self, "_ear_flick_angle", EAR_FLICK_MAX_RAD, 0.06) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_ear_flick_tween.tween_property(self, "_ear_flick_angle", -EAR_FLICK_MAX_RAD * 0.35, 0.07) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_ear_flick_tween.tween_property(self, "_ear_flick_angle", EAR_FLICK_MAX_RAD * 0.55, 0.06) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_ear_flick_tween.tween_property(self, "_ear_flick_angle", 0.0, 0.09) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_ear_flick_tween.tween_callback(_on_ear_flick_finished)


func _on_ear_flick_finished() -> void:
	_ear_flick_tween = null
	_ear_flick_angle = 0.0
	_ear_flick_side = -_ear_flick_side
	if state == State.RESTLESS and is_inside_tree() and not _should_reduce_motion():
		if _ear_flick_timer != null:
			_ear_flick_timer.start(EAR_FLICK_WAIT_SEC)


func _start_reaction(kind: _Reaction, duration: float) -> void:
	_kill_reaction_tween()
	if _reaction_timer != null:
		_reaction_timer.stop()
	_is_blinking = false
	_reaction = kind
	_sync_sprite_state()

	if not is_inside_tree():
		_reaction_amount = 1.0
		queue_redraw()
		return

	if _should_reduce_motion():
		_reaction_amount = 1.0
		queue_redraw()
		if _reaction_timer != null:
			_reaction_timer.start(duration)
		return

	var ease_in: float = 0.11
	var ease_out: float = 0.15
	var hold: float = maxf(duration - ease_in - ease_out, 0.1)
	_reaction_amount = 0.0
	queue_redraw()
	_reaction_tween = create_tween()
	_reaction_tween.tween_property(self, "_reaction_amount", 1.0, ease_in) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_reaction_tween.tween_interval(hold)
	_reaction_tween.tween_property(self, "_reaction_amount", 0.0, ease_out) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_reaction_tween.tween_callback(_on_reaction_timeout)


func _clear_reaction() -> void:
	_kill_reaction_tween()
	if _reaction_timer != null:
		_reaction_timer.stop()
	_reaction = _Reaction.NONE
	_reaction_amount = 0.0
	_sync_sprite_state()


func _kill_reaction_tween() -> void:
	if _reaction_tween != null and _reaction_tween.is_valid():
		_reaction_tween.kill()
	_reaction_tween = null


func _on_reaction_timeout() -> void:
	_reaction = _Reaction.NONE
	_reaction_amount = 0.0
	_reaction_tween = null
	_sync_sprite_state()
	queue_redraw()


func _on_theme_changed(_is_night: bool) -> void:
	_sync_night_yawn()
	_sync_sprite_look()
	badge_visual_changed.emit()
	queue_redraw()


# ---------------------------------------------------------------------------
# Day 19: sleepier waiting cats at night
# ---------------------------------------------------------------------------

func _seed_yawn_rng() -> void:
	var key: String = "cat_yawn"
	if cat != null:
		key = "cat_yawn|%d|%d|%d|%d" % [cat.pos.x, cat.pos.y, cat.number, int(cat.kind)]
	_yawn_rng.seed = hash(key)


func _night_yawn_allowed() -> bool:
	return (
		cat != null
		and is_inside_tree()
		and state == State.WAITING
		and _is_night_mode()
		and not _should_reduce_motion()
	)


## Starts (or stops) the night yawn timer to match the current state and theme.
func _sync_night_yawn() -> void:
	if _yawn_timer == null:
		return
	if not _night_yawn_allowed():
		_yawn_timer.stop()
		return
	if _yawn_timer.is_stopped():
		_yawn_timer.start(_yawn_rng.randf_range(NIGHT_YAWN_MIN_SEC, NIGHT_YAWN_MAX_SEC))


func _on_night_yawn_timeout() -> void:
	if not _night_yawn_allowed():
		return
	if _reaction == _Reaction.NONE and not _stretch_active and not _shake_active:
		_start_reaction(_Reaction.YAWN, NIGHT_YAWN_DURATION_SEC)
	_yawn_timer.start(_yawn_rng.randf_range(NIGHT_YAWN_MIN_SEC, NIGHT_YAWN_MAX_SEC))


## Night: how far an awake (non-restless) cat's tail relaxes toward the curled pose; 0 by day.
func _night_tail_relax(use_restless: bool, perk: float, stretch_amt: float) -> float:
	if use_restless or not _is_night_mode():
		return 0.0
	return NIGHT_TAIL_RELAX * (1.0 - clampf(perk, 0.0, 1.0)) * (1.0 - clampf(stretch_amt, 0.0, 1.0))


## Night waiting cats rest with slightly drooping lids (not restless, grumpy or reacting cats).
func _night_rest_droop(look_amt: float, stretch_amt: float) -> bool:
	return (
		state == State.WAITING
		and look_amt <= 0.01
		and stretch_amt <= 0.01
		and cat != null
		and cat.kind != CatDataScript.Kind.GRUMPY
		and not _has_signature_look()
		and _is_night_mode()
	)


func _on_blink_timeout() -> void:
	if _is_blinking:
		_is_blinking = false
		if not _sprite_active():
			queue_redraw()
		_schedule_next_blink(false)
		return

	if (
		state == State.WAITING
		and not _is_mystery_back()
		and _reaction == _Reaction.NONE
		and not _stretch_active
		and not _should_reduce_motion()
	):
		_is_blinking = true
		if not _sprite_active():
			queue_redraw()
		if _blink_timer != null:
			# Night: a slow, heavy-lidded blink that rests half-closed a little longer.
			_blink_timer.start(NIGHT_BLINK_DURATION_SEC if _is_night_mode() else BLINK_DURATION_SEC)
	else:
		_schedule_next_blink(false)


func _schedule_next_blink(initial: bool) -> void:
	if _blink_timer == null or not is_inside_tree():
		return
	var night: bool = _is_night_mode()
	var max_wait: float = NIGHT_BLINK_MAX_SEC if night else BLINK_MAX_SEC
	var min_wait: float = 1.5 if initial else (NIGHT_BLINK_MIN_SEC if night else BLINK_MIN_SEC)
	_blink_timer.start(_rng.randf_range(min_wait, max_wait))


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


func _is_night_mode() -> bool:
	var palette_node: Node = _get_palette()
	if palette_node != null and palette_node.has_method("is_night"):
		return bool(palette_node.call("is_night"))
	return false


func _outline_color() -> Color:
	# Always dark brown (#4A3B32 from Palette.DAY["text"]) so cats and badges
	# stay crisp and readable in both day and night modes.
	var palette_node: Node = _get_palette()
	if palette_node != null:
		var day_dict: Variant = palette_node.get("DAY")
		if day_dict is Dictionary and (day_dict as Dictionary).has("text"):
			return (day_dict as Dictionary)["text"] as Color
	return Color("#4A3B32")


func _badge_fill_color() -> Color:
	var palette_node: Node = _get_palette()
	var base: Color = Color("#FFF6EC")
	if palette_node != null:
		var day_dict: Variant = palette_node.get("DAY")
		if day_dict is Dictionary and (day_dict as Dictionary).has("bg"):
			base = (day_dict as Dictionary)["bg"] as Color
	if _is_night_mode():
		var lamp: Color = _night_lamp_color()
		return base.lerp(lamp, 0.14)
	return base.lightened(0.45)


func _night_lamp_color() -> Color:
	var palette_node: Node = _get_palette()
	if palette_node != null:
		var night_dict: Variant = palette_node.get("NIGHT")
		if night_dict is Dictionary and (night_dict as Dictionary).has("lamp"):
			return (night_dict as Dictionary)["lamp"] as Color
	return Color("#FFD98E")


func _apply_night_fur_tint(col: Color) -> Color:
	if _is_night_mode():
		var warmed: Color = col.lerp(_night_lamp_color(), 0.10)
		return Color.from_hsv(warmed.h, warmed.s * 0.90, warmed.v * 0.94, col.a)
	return col


func _apply_night_accent_tint(col: Color) -> Color:
	if _is_night_mode():
		var warmed: Color = col.lerp(_night_lamp_color(), 0.08)
		return Color.from_hsv(warmed.h, warmed.s * 0.92, warmed.v * 0.94, col.a)
	return col


func _has_signature_look() -> bool:
	return not _draw_sig_look.is_empty()


func _sig_pattern() -> StringName:
	if not _has_signature_look():
		return SignatureCatsScript.PATTERN_NONE
	return _draw_sig_look.get("pattern", SignatureCatsScript.PATTERN_NONE) as StringName


func _sig_pattern_color(fallback: Color) -> Color:
	if not _has_signature_look():
		return fallback
	var col: Color = _draw_sig_look.get("pattern_color", fallback) as Color
	return _apply_night_fur_tint(col)


func _sig_accessory() -> StringName:
	if not _has_signature_look():
		return SignatureCatsScript.ACCESSORY_NONE
	return _draw_sig_look.get("accessory", SignatureCatsScript.ACCESSORY_NONE) as StringName


func _sig_ears() -> StringName:
	if not _has_signature_look():
		return SignatureCatsScript.EARS_NORMAL
	return _draw_sig_look.get("ears", SignatureCatsScript.EARS_NORMAL) as StringName


func _sig_tail() -> StringName:
	if not _has_signature_look():
		return SignatureCatsScript.TAIL_NORMAL
	return _draw_sig_look.get("tail", SignatureCatsScript.TAIL_NORMAL) as StringName


func _sig_eye_color(side: float, fallback: Color) -> Color:
	if not _has_signature_look():
		return fallback
	var raw_eyes: Variant = _draw_sig_look.get("eyes", null)
	if raw_eyes is Array:
		var arr: Array = raw_eyes as Array
		if arr.size() >= 2:
			var idx: int = 0 if side < 0.0 else 1
			if arr[idx] is Color:
				return _apply_night_accent_tint(arr[idx] as Color)
	return fallback


func _calico_dark_color() -> Color:
	return _apply_night_fur_tint(Color("#473837"))


func _fur_color() -> Color:
	if not custom_look.is_empty():
		var custom_fur: Color = custom_look.get("fur", FUR_PALETTE[0]) as Color
		return _apply_night_fur_tint(custom_fur)
	if signature_room >= 0:
		var look: Dictionary = _draw_sig_look if not _draw_sig_look.is_empty() else SignatureCatsScript.look(signature_room)
		var sig_fur: Color = look.get("fur", FUR_PALETTE[0]) as Color
		return _apply_night_fur_tint(sig_fur)
	var idx: int = 0
	if cat != null:
		# Non-zero mod 6 for every orthogonal & diagonal neighbor offset.
		idx = posmod(cat.pos.x * 5 + cat.pos.y * 2, FUR_PALETTE.size())
	var col: Color = FUR_PALETTE[idx]
	return _apply_night_fur_tint(col)


func _pair_draw_color() -> Color:
	var col: Color = pair_color
	if _is_night_mode() and col.a > 0.01:
		var tinted: Color = col.lerp(_night_lamp_color(), 0.10)
		col = Color(tinted.r, tinted.g, tinted.b, col.a)
	return col


func _draw() -> void:
	if cat == null:
		return
	var s: float = minf(size.x, size.y)
	if s < 8.0:
		return

	if not custom_look.is_empty():
		_draw_sig_look = custom_look
	elif signature_room >= 0:
		_draw_sig_look = SignatureCatsScript.look(signature_room)
	else:
		_draw_sig_look = {}

	var cx: float = size.x * 0.5
	var top_y: float = (size.y - s) * 0.5
	var outline: Color = _outline_color()
	var fur: Color = _fur_color()
	var lw: float = clampf(s * 0.028, 1.5, 3.0)

	# Kittens render slightly more compact and cozy.
	var body_scale: float = 0.90 if cat.kind == CatDataScript.Kind.KITTEN else 1.0
	var ground_y: float = top_y + s * 0.89

	var is_mystery_back: bool = _is_mystery_back()
	if _sprite_active():
		if silhouette:
			_draw_sig_look = {}
			return
		_draw_sprite_marks(s, outline, lw)
	else:
		if silhouette:
			_draw_cat_silhouette(cx, top_y, ground_y, s, body_scale, lw)
			_draw_sig_look = {}
			return

		if golden_aura:
			_draw_golden_aura_back(cx, top_y, s)

		var curl_t: float = _effective_curl()
		var stretch_amt: float = pow(maxf(sin(_stretch_progress * PI), 0.0), 0.85) if _stretch_active else 0.0
		var eye_close: float = _eye_close_amount(curl_t)

		var stretch_scale: Vector2 = Vector2(
			1.0 - 0.09 * stretch_amt,
			1.0 + 0.13 * stretch_amt
		)
		var total_scale: Vector2 = Vector2(
			_settle_scale.x * stretch_scale.x,
			_settle_scale.y * stretch_scale.y
		)
		var base_xform: Transform2D = Transform2D.IDENTITY
		var has_base_xform: bool = not total_scale.is_equal_approx(Vector2.ONE)
		if has_base_xform:
			base_xform = _scale_around_xform(Vector2(cx, ground_y), total_scale)
			draw_set_transform_matrix(base_xform)

		if is_mystery_back:
			var m_shadow_rx: float = s * (0.29 - 0.03 * stretch_amt) * body_scale
			var m_shadow_ry: float = s * 0.060 * body_scale
			_draw_shadow(Vector2(cx, ground_y), m_shadow_rx, m_shadow_ry, outline)
			_draw_mystery_back_body(cx, top_y, s, body_scale, fur, outline, lw, stretch_amt)
			_draw_mystery_back_head(cx, top_y, s, body_scale, fur, outline, lw, stretch_amt, base_xform)
			if _sig_accessory() == SignatureCatsScript.ACCESSORY_SCARF:
				_draw_signature_scarf(cx, top_y, s, body_scale, outline, lw, 0.0)
			_draw_mystery_back_tail(cx, top_y, s, body_scale, fur, outline, lw, stretch_amt)
		elif cat.kind == CatDataScript.Kind.BOX:
			_draw_shadow(Vector2(cx, ground_y), s * 0.345, s * 0.058, outline)
			_draw_box_back(cx, top_y, ground_y, s, outline, lw)
			if curl_t < 0.85:
				_draw_box_tail(cx, top_y, s, fur, outline, lw, curl_t, stretch_amt)
			_draw_box_cat_body(cx, top_y, s, fur, outline, lw, curl_t, stretch_amt)
			_draw_head_and_face(cx, top_y, s, body_scale, fur, outline, lw, curl_t, stretch_amt, eye_close, base_xform)
			if _sig_accessory() == SignatureCatsScript.ACCESSORY_SCARF:
				_draw_signature_scarf(cx, top_y - s * 0.04, s, 0.90, outline, lw, curl_t)
			_draw_box_front(cx, top_y, ground_y, s, fur, outline, lw, curl_t)
		elif cat.kind == CatDataScript.Kind.LONG:
			var long_body_x: float = cx + s * 0.02
			var long_rx: float = _long_body_rx(s, curl_t, stretch_amt)
			_draw_shadow(Vector2(long_body_x, ground_y), long_rx * 1.02, s * 0.056, outline)
			_draw_long_tail(long_body_x, long_rx, cx, top_y, s, fur, outline, lw, curl_t, stretch_amt)
			_draw_long_body(long_body_x, long_rx, top_y, ground_y, s, fur, outline, lw, curl_t, stretch_amt)
			_draw_head_and_face(cx, top_y, s, body_scale, fur, outline, lw, curl_t, stretch_amt, eye_close, base_xform)
			if _sig_accessory() == SignatureCatsScript.ACCESSORY_SCARF:
				var long_head_x: float = maxf(long_body_x - long_rx * lerpf(0.62, 0.56, curl_t), cx - s * 0.27)
				_draw_signature_scarf(long_head_x, top_y, s, 0.78, outline, lw, curl_t)
		else:
			var shadow_rx: float = s * (lerpf(0.29, 0.325, curl_t) - 0.03 * stretch_amt) * body_scale
			var shadow_ry: float = s * lerpf(0.060, 0.066, curl_t) * body_scale
			_draw_shadow(Vector2(cx, ground_y), shadow_rx, shadow_ry, outline)
			_draw_tail(cx, top_y, s, body_scale, fur, outline, lw, curl_t, stretch_amt)
			_draw_body(cx, top_y, s, body_scale, fur, outline, lw, curl_t, stretch_amt)
			_draw_head_and_face(cx, top_y, s, body_scale, fur, outline, lw, curl_t, stretch_amt, eye_close, base_xform)
			if _sig_accessory() == SignatureCatsScript.ACCESSORY_SCARF:
				_draw_signature_scarf(cx, top_y, s, body_scale, outline, lw, curl_t)
			elif _sig_accessory() == CatCatalogScript.ACCESSORY_BOW:
				_draw_signature_bow(cx, top_y, s, body_scale, outline, lw, curl_t)
			if cat.kind == CatDataScript.Kind.TWIN and pair_color.a > 0.01:
				_draw_twin_ribbon(cx, top_y, s, body_scale, outline, lw, curl_t)

		draw_set_transform_matrix(Transform2D.IDENTITY)

	if golden_aura:
		_draw_golden_sparkles(cx, top_y, s)

	if is_mystery_back and not _sprite_active():
		_draw_mystery_thought_bubble(cx, top_y, s, outline, lw)
	elif cat.kind == CatDataScript.Kind.MIRROR and pair_color.a > 0.01:
		_draw_mirror_sparkle(cx, top_y, s, outline, lw)

	if show_badge and not defer_badge_to_board:
		var badge_half_w: float = _draw_badge(cx, top_y, s, outline, lw)
		_draw_kind_badge(cx, top_y, s, badge_half_w, outline, lw)
	if state == State.SLEEPING:
		if _should_reduce_motion():
			_draw_sleep_z(cx, top_y, s, outline)
		elif not _zzz_items.is_empty():
			_draw_rising_zzz(cx, top_y, s, outline)

	_draw_sig_look = {}


# ---------------------------------------------------------------------------
# Painted body (CatSpriteView child). The procedural body above stays as the fallback.
# ---------------------------------------------------------------------------

## True when the painted picture for this cat loaded and is drawn instead of the procedural body.
func uses_sprite() -> bool:
	return _sprite_active()


## The painted body child (null only before _init finished).
func sprite_view() -> CatSpriteScript:
	return _sprite


func _sprite_active() -> bool:
	return _sprite != null and cat != null and _sprite.has_picture()


func _sprite_kind() -> StringName:
	if cat == null:
		return &""
	match cat.kind:
		CatDataScript.Kind.MYSTERY:
			return &"mystery"
		CatDataScript.Kind.BOX:
			return &"box"
		CatDataScript.Kind.LONG:
			return &"long"
	return &""


## Board mood -> picture: sleeping, looking (finger near / yawn), uneasy (shares a blanket),
## wrong_shape (kind rule broken), uncertain (wrong area), waiting.
func _sprite_state_name() -> StringName:
	if state == State.SLEEPING:
		return &"sleeping"
	if _reaction != _Reaction.NONE:
		return &"looking"
	if state == State.RESTLESS:
		return &"uneasy"
	if badge_warn:
		return &"wrong_shape"
	if not badge_text.is_empty():
		return &"uncertain"
	return &"waiting"


## Stable per-cat coat index: 5x + 2y mod 12 differs for every orthogonal and diagonal neighbour.
## Twins / kitten & mother / mirror pairs share their group's coat.
func _sprite_coat_index() -> int:
	if cat == null:
		return 0
	var grouped: bool = (
		cat.group > 0
		and (
			cat.kind == CatDataScript.Kind.TWIN
			or cat.kind == CatDataScript.Kind.KITTEN
			or cat.kind == CatDataScript.Kind.MOTHER
			or cat.kind == CatDataScript.Kind.MIRROR
		)
	)
	if grouped:
		return posmod(cat.group * 7 + 3, CatSpriteScript.coat_count())
	return posmod(cat.pos.x * 5 + cat.pos.y * 2, CatSpriteScript.coat_count())


func _sprite_coat() -> Dictionary:
	if not custom_look.is_empty():
		return CatSpriteScript.coat_for_look(custom_look)
	if signature_room >= 0:
		return CatSpriteScript.coat_for_look(SignatureCatsScript.look(signature_room))
	return CatSpriteScript.coat_for_index(_sprite_coat_index())


func _sync_sprite_look() -> void:
	if _sprite == null:
		return
	if cat == null:
		_sprite.visible = false
		if _sprite_back != null:
			_sprite_back.visible = false
		return
	_sprite.kind = _sprite_kind()
	_sprite.coat = _sprite_coat()
	_sprite.silhouette = silhouette
	_sprite.flip_h = cat.kind == CatDataScript.Kind.MIRROR and mirror_side < 0
	_sprite.self_modulate = SPRITE_NIGHT_MODULATE if (_is_night_mode() and not silhouette) else Color.WHITE
	_sync_sprite_state()
	_layout_sprite()
	_sprite.visible = _sprite.has_picture()
	if _sprite_back != null:
		_sprite_back.visible = _sprite.visible and golden_aura and not silhouette
		_sprite_back.queue_redraw()


func _sync_sprite_state() -> void:
	if _sprite == null or cat == null:
		return
	_sprite.state = _sprite_state_name()


func _layout_sprite() -> void:
	if _sprite == null:
		return
	if _sprite_back != null:
		_sprite_back.position = Vector2.ZERO
		_sprite_back.size = size
	var s: float = minf(size.x, size.y)
	if s < 8.0:
		return
	var cx: float = size.x * 0.5
	var top_y: float = (size.y - s) * 0.5
	var bottom: float = top_y + s * SPRITE_BOTTOM_FRAC
	var h: float = s * (SPRITE_BOTTOM_FRAC - SPRITE_TOP_FRAC)
	var is_long: bool = cat != null and cat.kind == CatDataScript.Kind.LONG
	var w: float = s * (SPRITE_LONG_WIDTH_FRAC if is_long else SPRITE_WIDTH_FRAC)
	if cat != null and cat.kind == CatDataScript.Kind.KITTEN:
		w *= SPRITE_KITTEN_SCALE
		h *= SPRITE_KITTEN_SCALE
	_sprite.position = Vector2(cx - w * 0.5, bottom - h)
	_sprite.size = Vector2(w, h)
	_sync_sprite_pose()


## Applies the existing motion (settle bounce, wake stretch, curl dip, head shake, restless ear
## flick, mystery sway, look-up lift) to the painted body.
func _sync_sprite_pose() -> void:
	if _sprite == null:
		return
	var stretch_amt: float = pow(maxf(sin(_stretch_progress * PI), 0.0), 0.85) if _stretch_active else 0.0
	var sc: Vector2 = Vector2(
		_settle_scale.x * (1.0 - 0.09 * stretch_amt),
		_settle_scale.y * (1.0 + 0.13 * stretch_amt)
	)
	if _curl_active:
		var dip: float = sin(clampf(_curl_progress, 0.0, 1.0) * PI)
		sc *= Vector2(1.0 + 0.05 * dip, 1.0 - 0.07 * dip)
	_sprite.pose_scale = sc
	var rot: float = _shake_angle * 0.35 + _ear_flick_angle * 0.12 * float(_ear_flick_side)
	if _needs_mystery_bob():
		rot += sin(_mystery_bob_time * MYSTERY_BOB_SPEED) * 0.035
	_sprite.pose_rotation = rot
	var lift: float = 0.0
	if _reaction == _Reaction.LOOK_UP:
		lift = _reaction_amount * _sprite.size.y * 0.03
	_sprite.pose_offset = Vector2(0.0, -lift)


## Golden aura halo behind the painted body (called by the back layer's _draw).
func _draw_sprite_back_layer(layer: Control) -> void:
	if not golden_aura or silhouette or _sprite == null or not _sprite_active():
		return
	var s: float = minf(size.x, size.y)
	if s < 8.0:
		return
	var pulse: float = 0.5 + 0.5 * sin(_golden_time * 2.6) if not _should_reduce_motion() else 0.5
	var pr: Rect2 = _sprite.picture_rect()
	var center: Vector2 = _sprite.position + pr.position + pr.size * Vector2(0.5, 0.58)
	var outer_r: float = s * (0.43 + 0.03 * pulse)
	var inner_r: float = s * (0.31 + 0.02 * pulse)
	layer.draw_circle(center, outer_r, Color(1.0, 0.85, 0.36, 0.14 + 0.06 * pulse))
	layer.draw_circle(center, inner_r, Color(1.0, 0.90, 0.48, 0.22 + 0.08 * pulse))


## Accessories and the twin ribbon placed on the painted head / neck, moving with the picture.
func _draw_sprite_marks(s: float, outline: Color, lw: float) -> void:
	var acc: StringName = _sig_accessory()
	var twin: bool = cat.kind == CatDataScript.Kind.TWIN and pair_color.a > 0.01
	if acc == SignatureCatsScript.ACCESSORY_NONE and not twin:
		return
	var pic: String = _sprite.picture_name()
	if pic == "long_h" or pic == "long_v":
		# The long cat's head is tiny in the picture: only the twin ribbon would fit, and long is never a twin.
		if acc != SignatureCatsScript.ACCESSORY_CROWN and acc != CatCatalogScript.ACCESSORY_STAR:
			return
	var xf: Transform2D = Transform2D(0.0, _sprite.position) * _sprite.picture_transform()
	draw_set_transform_matrix(xf)
	var a: Vector4 = _sprite.head_anchor()
	var hc: Vector2 = Vector2(a.x, a.y)
	var rx: float = maxf(a.z, 2.0)
	var ry: float = maxf(a.w, 2.0)
	var m_lw: float = clampf(lw * 0.9, 1.0, 2.6)
	var facing: bool = pic in ["waiting", "looking", "uncertain", "wrong_shape", "uneasy", "box_awake"]
	var neck: Vector2 = Vector2(hc.x, hc.y + ry * 0.98)
	var neck_s: float = rx * 3.7
	if acc == SignatureCatsScript.ACCESSORY_GLASSES:
		if facing and pic != "looking":
			_draw_signature_glasses(hc, rx, rx * 0.40, hc.y + ry * 0.12, rx * 0.16, outline, m_lw)
	elif acc == SignatureCatsScript.ACCESSORY_SCARF:
		if pic != "box_sleep" and pic != "mystery_sleep" and pic != "sleeping":
			_draw_signature_scarf(neck.x, neck.y - neck_s * 0.79, neck_s, 1.0, outline, m_lw, 0.0)
	elif acc == CatCatalogScript.ACCESSORY_BOW:
		if facing:
			_draw_signature_bow(neck.x, neck.y - neck_s * 0.765, neck_s, 1.0, outline, m_lw, 0.0)
	elif acc != SignatureCatsScript.ACCESSORY_NONE:
		_draw_signature_head_accessory(acc, hc, rx, ry, outline, m_lw, -2.62, -0.52)
	if twin and facing:
		var ribbon_s: float = neck_s * 0.85
		_draw_twin_ribbon(neck.x, neck.y - ribbon_s * 0.79, ribbon_s, 1.0, outline, m_lw, 0.0)
	draw_set_transform_matrix(Transform2D.IDENTITY)


func _eye_close_amount(curl_t: float) -> float:
	if state == State.SLEEPING:
		if _curl_active:
			return clampf(curl_t / 0.88, 0.0, 1.0)
		return 1.0
	if _stretch_active:
		var open_frac: float = clampf(_stretch_progress / 0.50, 0.0, 1.0)
		return _stretch_from_curl * (1.0 - _ease_out_quad(open_frac))
	return 0.0


func _draw_shadow(center: Vector2, rx: float, ry: float, outline: Color) -> void:
	var shadow_col: Color = Color(outline.r, outline.g, outline.b, 0.15)
	var pts: PackedVector2Array = _ellipse_points(center, rx, ry, 24)
	draw_colored_polygon(pts, shadow_col)


func _draw_tail(
	cx: float,
	top_y: float,
	s: float,
	body_scale: float,
	fur: Color,
	outline: Color,
	lw: float,
	curl_t: float,
	stretch_amt: float
) -> void:
	var sig_tail: StringName = _sig_tail()
	var sig_pattern: StringName = _sig_pattern()
	if sig_tail == SignatureCatsScript.TAIL_BOBTAIL:
		_draw_bobtail(cx, top_y, s, body_scale, fur, outline, lw, curl_t, stretch_amt)
		return

	var tail_thick: float = clampf(s * 0.068 * body_scale, 3.2, 8.5)
	if sig_tail == SignatureCatsScript.TAIL_FLUFFY:
		tail_thick = clampf(tail_thick * 1.35, 4.2, 11.2)
	elif sig_tail == SignatureCatsScript.TAIL_AUBURN:
		tail_thick = clampf(tail_thick * 1.12, 3.6, 9.6)

	var tail_fur: Color = fur.darkened(0.06)
	if (
		sig_tail == SignatureCatsScript.TAIL_AUBURN
		or sig_pattern == SignatureCatsScript.PATTERN_VAN
		or sig_pattern == SignatureCatsScript.PATTERN_POINTS
	):
		tail_fur = _sig_pattern_color(tail_fur)

	var perk: float = _reaction_amount if _reaction == _Reaction.LOOK_UP else 0.0
	var w0: Vector2 = Vector2(cx + s * 0.21 * body_scale, top_y + s * 0.79)
	var w1: Vector2 = Vector2(cx + s * 0.37 * body_scale, top_y + s * (0.80 - 0.02 * perk - 0.05 * stretch_amt))
	var w2: Vector2 = Vector2(cx + s * 0.38 * body_scale, top_y + s * (0.65 - 0.04 * perk - 0.10 * stretch_amt))
	var w3: Vector2 = Vector2(
		cx + s * (0.31 + 0.02 * perk - 0.03 * stretch_amt) * body_scale,
		top_y + s * (0.61 - 0.055 * perk - 0.11 * stretch_amt)
	)

	var r0: Vector2 = Vector2(cx + s * 0.21 * body_scale, top_y + s * 0.77)
	var r1: Vector2 = Vector2(cx + s * 0.39 * body_scale, top_y + s * 0.74)
	var r2: Vector2 = Vector2(cx + s * 0.32 * body_scale, top_y + s * 0.58)
	var r3: Vector2 = Vector2(cx + s * 0.39 * body_scale, top_y + s * 0.51)

	# Snug curled tail wrapped softly along the lower-right side of the loaf.
	var c0: Vector2 = Vector2(cx + s * 0.22 * body_scale, top_y + s * 0.805)
	var c1: Vector2 = Vector2(cx + s * 0.39 * body_scale, top_y + s * 0.825)
	var c2: Vector2 = Vector2(cx + s * 0.36 * body_scale, top_y + s * 0.920)
	var c3: Vector2 = Vector2(cx + s * 0.16 * body_scale, top_y + s * 0.910)

	var use_restless: bool = (state == State.RESTLESS) or (_curl_active and _curl_from_restless)
	var tail_relax: float = _night_tail_relax(use_restless, perk, stretch_amt)
	if tail_relax > 0.0:
		# Night: the waiting tail rests lower and lazier, partway toward the curled pose.
		w1 = w1.lerp(c1, tail_relax)
		w2 = w2.lerp(c2, tail_relax)
		w3 = w3.lerp(c3, tail_relax)
	var a0: Vector2 = r0 if use_restless else w0
	var a1: Vector2 = r1 if use_restless else w1
	var a2: Vector2 = r2 if use_restless else w2
	var a3: Vector2 = r3 if use_restless else w3

	var segs: int = 16 if use_restless else 14
	var pts: PackedVector2Array = _sample_cubic_bezier(
		a0.lerp(c0, curl_t),
		a1.lerp(c1, curl_t),
		a2.lerp(c2, curl_t),
		a3.lerp(c3, curl_t),
		segs
	)

	var outer_w: float = tail_thick + lw * 2.0
	draw_polyline(pts, outline, outer_w, true)
	draw_circle(pts[pts.size() - 1], outer_w * 0.5, outline)
	if sig_tail == SignatureCatsScript.TAIL_FLUFFY:
		var last_i: int = pts.size() - 1
		var fluff_indices: Array[int] = [int(last_i * 0.55), int(last_i * 0.78), last_i]
		var fluff_scales: Array[float] = [0.64, 0.72, 0.68]
		for fi: int in range(fluff_indices.size()):
			var f_pt: Vector2 = pts[fluff_indices[fi]]
			var f_r: float = tail_thick * fluff_scales[fi]
			draw_circle(f_pt, f_r + lw, outline)
		draw_polyline(pts, tail_fur, tail_thick, true)
		draw_circle(pts[last_i], tail_thick * 0.5, tail_fur)
		for fi: int in range(fluff_indices.size()):
			var f_pt: Vector2 = pts[fluff_indices[fi]]
			var f_r: float = tail_thick * fluff_scales[fi]
			draw_circle(f_pt, f_r, tail_fur)
		# Soft plush highlight puff near the tip of the fluffy tail.
		draw_circle(pts[last_i], tail_thick * 0.34, tail_fur.lightened(0.22))
	else:
		draw_polyline(pts, tail_fur, tail_thick, true)
		draw_circle(pts[pts.size() - 1], tail_thick * 0.5, tail_fur)
		if sig_pattern == SignatureCatsScript.PATTERN_TABBY and pts.size() >= 6:
			var ring_col: Color = _sig_pattern_color(fur.darkened(0.20))
			var ring_w: float = maxf(lw * 0.78, 1.3)
			var last_i: int = pts.size() - 1
			for frac: float in [0.35, 0.58, 0.80]:
				var idx_p: int = clampi(int(roundf(float(last_i) * frac)), 1, last_i - 1)
				var tang: Vector2 = (pts[idx_p + 1] - pts[idx_p - 1]).normalized()
				var perp: Vector2 = Vector2(-tang.y, tang.x) * (tail_thick * 0.44)
				draw_line(pts[idx_p] - perp, pts[idx_p] + perp, ring_col, ring_w, true)
		elif sig_tail == SignatureCatsScript.TAIL_AUBURN:
			draw_circle(pts[pts.size() - 1], tail_thick * 0.28, tail_fur.lightened(0.18))


func _draw_bobtail(
	cx: float,
	top_y: float,
	s: float,
	body_scale: float,
	fur: Color,
	outline: Color,
	lw: float,
	curl_t: float,
	stretch_amt: float
) -> void:
	var perk: float = _reaction_amount if _reaction == _Reaction.LOOK_UP else 0.0
	var bob_r: float = clampf(s * 0.088 * body_scale, 4.8, 12.2)
	var bob_c: Vector2 = Vector2(
		cx + s * lerpf(0.258, 0.292, curl_t) * body_scale,
		top_y + s * (lerpf(0.775, 0.818, curl_t) - 0.025 * perk - 0.025 * stretch_amt)
	)
	var puff_r: float = bob_r * 0.56
	var puff_offs: Array[Vector2] = [
		Vector2(-bob_r * 0.36, -bob_r * 0.32),
		Vector2(bob_r * 0.34, -bob_r * 0.30),
		Vector2(bob_r * 0.42, bob_r * 0.22),
		Vector2(-bob_r * 0.14, bob_r * 0.38),
	]
	draw_circle(bob_c, bob_r + lw, outline)
	for off: Vector2 in puff_offs:
		draw_circle(bob_c + off, puff_r + lw, outline)
	draw_circle(bob_c, bob_r, fur)
	for off: Vector2 in puff_offs:
		draw_circle(bob_c + off, puff_r, fur)
	if _sig_pattern() == SignatureCatsScript.PATTERN_CALICO:
		draw_circle(
			bob_c + Vector2(bob_r * 0.24, -bob_r * 0.16),
			bob_r * 0.42,
			_sig_pattern_color(fur)
		)


func _draw_body(
	cx: float,
	top_y: float,
	s: float,
	body_scale: float,
	fur: Color,
	outline: Color,
	lw: float,
	curl_t: float,
	stretch_amt: float
) -> void:
	var sig_pattern: StringName = _sig_pattern()
	var breath: float = _breath_scale if (state == State.SLEEPING and not _curl_active) else 1.0
	var plush_mul: float = 1.05 if sig_pattern == SignatureCatsScript.PATTERN_PLUSH else 1.0
	var base_body_y: float = top_y + s * (lerpf(0.750, 0.780, curl_t) - 0.020 * stretch_amt)
	var base_rx: float = s * (lerpf(0.262, 0.305, curl_t) - 0.020 * stretch_amt) * body_scale * plush_mul
	var base_ry: float = s * (lerpf(0.158, 0.140, curl_t) + 0.022 * stretch_amt) * body_scale
	var rx: float = base_rx * breath
	var ry: float = base_ry * breath
	var body_y: float = base_body_y - (ry - base_ry) * 0.65
	var body_center: Vector2 = Vector2(cx, body_y)

	var body_pts: PackedVector2Array = _ellipse_points(body_center, rx, ry, 28)
	draw_colored_polygon(body_pts, fur)

	# Soft lighter chest/belly patch.
	var belly_col: Color = fur.lightened(0.32)
	var belly_pts: PackedVector2Array = _ellipse_points(
		Vector2(cx, body_y + ry * 0.14),
		rx * 0.56,
		ry * 0.60,
		20
	)
	draw_colored_polygon(belly_pts, belly_col)

	if _has_signature_look():
		_draw_body_signature_pattern(body_center, rx, ry, fur, outline, lw)

	draw_polyline(_close_polyline(body_pts), outline, lw, true)

	# Two tiny tucked front paws at the base of the loaf.
	var paw_rx: float = s * lerpf(0.062, 0.056, curl_t) * body_scale
	var paw_ry: float = s * lerpf(0.042, 0.036, curl_t) * body_scale
	var paw_y: float = base_body_y + base_ry * lerpf(0.78, 0.74, curl_t) + s * 0.012 * stretch_amt
	var paw_dx: float = base_rx * (lerpf(0.40, 0.31, curl_t) - 0.03 * stretch_amt)
	var paw_col: Color = fur.lightened(0.22)
	if (
		sig_pattern == SignatureCatsScript.PATTERN_POINTS
		or sig_pattern == CatCatalogScript.PATTERN_TUXEDO
		or sig_pattern == CatCatalogScript.PATTERN_BOOTS
	):
		paw_col = _sig_pattern_color(paw_col)
	for side: float in [-1.0, 1.0]:
		var paw_center: Vector2 = Vector2(cx + side * paw_dx, paw_y)
		var paw_pts: PackedVector2Array = _ellipse_points(paw_center, paw_rx, paw_ry, 16)
		draw_colored_polygon(paw_pts, paw_col)
		draw_polyline(_close_polyline(paw_pts), outline, lw * 0.9, true)


func _draw_body_signature_pattern(
	body_center: Vector2,
	rx: float,
	ry: float,
	fur: Color,
	outline: Color,
	lw: float
) -> void:
	var sig_pattern: StringName = _sig_pattern()
	var p_col: Color = _sig_pattern_color(fur.darkened(0.18))
	if sig_pattern == SignatureCatsScript.PATTERN_TABBY:
		var sw: float = maxf(lw * 0.92, 1.4)
		for side: float in [-1.0, 1.0]:
			for row: int in range(2):
				var y_off: float = ry * (-0.28 + float(row) * 0.42)
				var p0: Vector2 = body_center + Vector2(side * rx * 0.84, y_off - ry * 0.08)
				var p1: Vector2 = body_center + Vector2(side * rx * 0.56, y_off + ry * 0.05)
				var p2: Vector2 = body_center + Vector2(side * rx * 0.38, y_off - ry * 0.04)
				draw_polyline(PackedVector2Array([p0, p1, p2]), p_col, sw, true)
	elif sig_pattern == SignatureCatsScript.PATTERN_CALICO:
		var patch_a: PackedVector2Array = _ellipse_points(
			body_center + Vector2(rx * 0.44, -ry * 0.06),
			rx * 0.34,
			ry * 0.52,
			16
		)
		draw_colored_polygon(patch_a, p_col)
		var patch_b: PackedVector2Array = _ellipse_points(
			body_center + Vector2(-rx * 0.46, ry * 0.08),
			rx * 0.30,
			ry * 0.46,
			16
		)
		draw_colored_polygon(patch_b, _calico_dark_color())
	elif sig_pattern == SignatureCatsScript.PATTERN_SPOTS:
		var spot_defs: Array[Vector4] = [
			Vector4(-0.52, -0.18, 0.13, 0.17),
			Vector4(-0.28, 0.16, 0.11, 0.15),
			Vector4(0.06, -0.04, 0.10, 0.14),
			Vector4(0.40, -0.22, 0.13, 0.16),
			Vector4(0.50, 0.18, 0.11, 0.14),
		]
		for sd: Vector4 in spot_defs:
			var sc: Vector2 = body_center + Vector2(rx * sd.x, ry * sd.y)
			draw_colored_polygon(_ellipse_points(sc, rx * sd.z, ry * sd.w, 12), p_col)
	elif sig_pattern == SignatureCatsScript.PATTERN_MANE:
		# Fluffy scalloped chest mane tucked snugly below the head.
		var mane_y: float = body_center.y - ry * 0.24
		var tuft_col: Color = p_col
		var edge_col: Color = Color(outline.r, outline.g, outline.b, 0.26)
		var tufts: Array[Vector3] = [
			Vector3(-0.34, -0.04, 0.26),
			Vector3(-0.14, 0.08, 0.30),
			Vector3(0.14, 0.08, 0.30),
			Vector3(0.34, -0.04, 0.26),
		]
		for t: Vector3 in tufts:
			var tc: Vector2 = Vector2(body_center.x + rx * t.x, mane_y + ry * t.y)
			var tr_x: float = rx * t.z
			var tr_y: float = ry * (t.z * 1.18)
			draw_colored_polygon(_ellipse_points(tc, tr_x, tr_y, 14), tuft_col)
			var arc_pts: PackedVector2Array = PackedVector2Array()
			_append_ellipse_arc(arc_pts, tc, tr_x, tr_y, 0.18, PI - 0.18, 8)
			draw_polyline(arc_pts, edge_col, maxf(lw * 0.60, 1.0), true)
	elif sig_pattern == CatCatalogScript.PATTERN_TUXEDO:
		var bib_pts: PackedVector2Array = _ellipse_points(
			body_center + Vector2(0.0, ry * 0.04),
			rx * 0.44,
			ry * 0.72,
			18
		)
		draw_colored_polygon(bib_pts, p_col)
	elif sig_pattern == CatCatalogScript.PATTERN_STARS:
		var star_defs: Array[Vector3] = [
			Vector3(-0.44, -0.14, 0.10),
			Vector3(0.08, 0.06, 0.08),
			Vector3(0.42, -0.16, 0.10),
			Vector3(-0.18, 0.24, 0.07),
			Vector3(0.32, 0.22, 0.07),
		]
		for sd: Vector3 in star_defs:
			var sc: Vector2 = body_center + Vector2(rx * sd.x, ry * sd.y)
			_draw_four_point_star(sc, rx * sd.z, p_col)


func _draw_head_and_face(
	cx: float,
	top_y: float,
	s: float,
	body_scale: float,
	fur: Color,
	outline: Color,
	lw: float,
	curl_t: float,
	stretch_amt: float,
	eye_close: float,
	base_xform: Transform2D
) -> void:
	var look_amt: float = _reaction_amount if _reaction == _Reaction.LOOK_UP else 0.0
	var yawn_amt: float = _reaction_amount if _reaction == _Reaction.YAWN else 0.0
	var breath_phase: float = (
		clampf((_breath_scale - 1.0) / (BREATH_MAX_SCALE - 1.0), 0.0, 1.0)
		if (state == State.SLEEPING and not _curl_active)
		else 0.0
	)

	var head_y_frac: float = lerpf(0.615, 0.665, curl_t)
	var head_x: float = cx - s * 0.026 * body_scale * curl_t
	var rx: float = s * 0.238 * body_scale * (1.0 + 0.035 * yawn_amt)
	var ry: float = s * 0.180 * body_scale * (1.0 + 0.02 * look_amt)
	var head_scale: float = body_scale
	var neck_dx: float = 0.0
	var neck_dy_mul: float = 0.85

	if cat.kind == CatDataScript.Kind.BOX:
		head_y_frac = lerpf(0.582, 0.655, curl_t)
		head_y_frac -= 0.024 * look_amt + 0.024 * yawn_amt + 0.008 * breath_phase + 0.018 * stretch_amt
		head_x = cx - s * 0.018 * curl_t
		rx = s * 0.226 * (1.0 + 0.035 * yawn_amt)
		ry = s * 0.168 * (1.0 + 0.02 * look_amt)
		head_scale = 0.95
		neck_dy_mul = 0.80
	elif cat.kind == CatDataScript.Kind.LONG:
		var long_body_x: float = cx + s * 0.02
		var long_rx: float = _long_body_rx(s, curl_t, stretch_amt)
		head_x = maxf(long_body_x - long_rx * lerpf(0.62, 0.56, curl_t), cx - s * 0.27)
		head_y_frac = lerpf(0.615, 0.695, curl_t)
		head_y_frac -= 0.022 * look_amt + 0.010 * yawn_amt + 0.006 * breath_phase + 0.018 * stretch_amt
		rx = s * 0.188 * (1.0 + 0.035 * yawn_amt)
		ry = s * 0.146 * (1.0 + 0.02 * look_amt)
		head_scale = 0.80
		neck_dx = rx * 0.25
		neck_dy_mul = 0.72
	else:
		head_y_frac -= 0.026 * look_amt + 0.010 * yawn_amt + 0.007 * breath_phase + 0.022 * stretch_amt
	if _sig_pattern() == SignatureCatsScript.PATTERN_PLUSH:
		# Chubby round cheeks (Pamuk, Box King).
		rx *= 1.05

	var hc: Vector2 = Vector2(head_x, top_y + s * head_y_frac)
	var neck_pivot: Vector2 = Vector2(hc.x + neck_dx, hc.y + ry * neck_dy_mul)

	var head_rot: float = 0.14 * curl_t - 0.045 * stretch_amt
	var head_xform: Transform2D = base_xform
	var has_head_xform: bool = false
	if not is_zero_approx(_shake_angle):
		head_xform = head_xform * _rotate_around_xform(neck_pivot, _shake_angle)
		has_head_xform = true
	if not is_zero_approx(head_rot):
		head_xform = head_xform * _rotate_around_xform(hc, head_rot)
		has_head_xform = true
	if has_head_xform:
		draw_set_transform_matrix(head_xform)

	# Ear base angles along the head ellipse (0 = right, -PI/2 = top, -PI = left).
	var t_l_outer: float = -2.62
	var t_l_inner: float = -1.94
	var t_r_inner: float = -1.20
	var t_r_outer: float = -0.52

	var sleep_left_tip: Vector2 = hc + Vector2(-rx * 0.86, -ry * 1.30)
	var sleep_right_tip: Vector2 = hc + Vector2(rx * 0.86, -ry * 1.30)

	var awake_left_tip: Vector2
	var awake_right_tip: Vector2
	var use_restless_ears: bool = (state == State.RESTLESS) or (_curl_active and _curl_from_restless)
	if use_restless_ears:
		# Flattened "airplane" ears pinned sideways/back, with periodic ear flick rotation.
		awake_left_tip = hc + Vector2(-rx * 1.24, -ry * 0.84)
		awake_right_tip = hc + Vector2(rx * 1.24, -ry * 0.84)
		if state == State.RESTLESS and curl_t < 0.05 and not is_zero_approx(_ear_flick_angle):
			var left_base: Vector2 = (
				_ellipse_pt(hc, rx, ry, t_l_outer) + _ellipse_pt(hc, rx, ry, t_l_inner)
			) * 0.5
			var right_base: Vector2 = (
				_ellipse_pt(hc, rx, ry, t_r_inner) + _ellipse_pt(hc, rx, ry, t_r_outer)
			) * 0.5
			var left_weight: float = 1.0 if _ear_flick_side < 0 else 0.55
			var right_weight: float = 1.0 if _ear_flick_side > 0 else 0.55
			awake_left_tip = _rotate_point(awake_left_tip, left_base, _ear_flick_angle * left_weight)
			awake_right_tip = _rotate_point(awake_right_tip, right_base, -_ear_flick_angle * right_weight)
	else:
		# Perky triangular kitty ears; perk slightly on look_up/stretch, relax outward on yawn.
		var ear_x: float = lerpf(0.78, 0.72, look_amt) - 0.03 * stretch_amt
		var ear_y: float = lerpf(1.40, 1.44, look_amt) + 0.04 * stretch_amt
		ear_x = lerpf(ear_x, 0.98, yawn_amt)
		ear_y = lerpf(ear_y, 1.18, yawn_amt)
		awake_left_tip = hc + Vector2(-rx * ear_x, -ry * ear_y)
		awake_right_tip = hc + Vector2(rx * ear_x, -ry * ear_y)

	var left_tip: Vector2 = awake_left_tip.lerp(sleep_left_tip, curl_t)
	var right_tip: Vector2 = awake_right_tip.lerp(sleep_right_tip, curl_t)
	var sig_folded: bool = _sig_ears() == SignatureCatsScript.EARS_FOLDED
	if sig_folded:
		left_tip = _folded_ear_tip(hc, left_tip)
		right_tip = _folded_ear_tip(hc, right_tip)
	var sig_pattern: StringName = _sig_pattern()
	if sig_pattern == SignatureCatsScript.PATTERN_MANE:
		_draw_signature_cheek_ruff(hc, rx, ry, fur, outline, lw)

	# Build one seamless silhouette combining forehead, right ear, cheeks/chin, and left ear.
	var silhouette: PackedVector2Array = PackedVector2Array()
	_append_ellipse_arc(silhouette, hc, rx, ry, t_l_inner, t_r_inner, 8)
	_append_rounded_tip(
		silhouette,
		_ellipse_pt(hc, rx, ry, t_r_inner),
		right_tip,
		_ellipse_pt(hc, rx, ry, t_r_outer)
	)
	_append_ellipse_arc(silhouette, hc, rx, ry, t_r_outer, t_l_outer + TAU, 22)
	_append_rounded_tip(
		silhouette,
		_ellipse_pt(hc, rx, ry, t_l_outer),
		left_tip,
		_ellipse_pt(hc, rx, ry, t_l_inner)
	)

	draw_colored_polygon(silhouette, fur)
	if _has_signature_look():
		_draw_signature_head_pattern(hc, rx, ry, fur, lw, silhouette)

	# Soft inner-ear blush triangles (folded ears show a darker fur flap instead;
	# pointed coats get darker ear insides).
	var inner_ear_col: Color = Color("#F4B6BF").lerp(fur, 0.25)
	if sig_folded:
		inner_ear_col = fur.darkened(0.14)
	elif sig_pattern == SignatureCatsScript.PATTERN_POINTS:
		inner_ear_col = _sig_pattern_color(fur.darkened(0.3)).lerp(Color("#F4B6BF"), 0.25)
	_draw_inner_ear(
		_ellipse_pt(hc, rx, ry, t_l_outer),
		left_tip,
		_ellipse_pt(hc, rx, ry, t_l_inner),
		inner_ear_col
	)
	_draw_inner_ear(
		_ellipse_pt(hc, rx, ry, t_r_inner),
		right_tip,
		_ellipse_pt(hc, rx, ry, t_r_outer),
		inner_ear_col
	)

	if not _has_signature_look():
		# Subtle warm forehead tabby marks.
		var stripe_col: Color = fur.darkened(0.16)
		var stripe_w: float = maxf(lw * 0.85, 1.3)
		for idx: int in [-1, 0, 1]:
			var sx: float = hc.x + float(idx) * rx * 0.16
			var sy_top: float = hc.y - ry * 0.86
			var sy_bot: float = hc.y - ry * (0.56 if idx == 0 else 0.64)
			draw_line(Vector2(sx, sy_top), Vector2(sx, sy_bot), stripe_col, stripe_w, true)

	# Seamless head + ears outline.
	draw_polyline(_close_polyline(silhouette), outline, lw, true)
	if sig_folded:
		_draw_folded_ear_creases(hc, rx, ry, left_tip, right_tip, outline, lw)

	# Soft rosy cheeks.
	var blush_col: Color = Color("#F49AA6")
	blush_col.a = clampf(0.42 + 0.12 * look_amt + 0.10 * yawn_amt + 0.06 * curl_t, 0.0, 0.70)
	for side: float in [-1.0, 1.0]:
		var cheek_c: Vector2 = hc + Vector2(side * rx * 0.56, ry * (0.24 - 0.04 * look_amt))
		draw_colored_polygon(_ellipse_points(cheek_c, rx * 0.18, ry * 0.12, 12), blush_col)

	# Delicate whiskers on left & right cheeks.
	var whisker_col: Color = Color(outline.r, outline.g, outline.b, 0.62)
	var whisker_w: float = maxf(lw * 0.55, 1.0)
	for side: float in [-1.0, 1.0]:
		var w_start_1: Vector2 = hc + Vector2(side * rx * 0.72, ry * 0.12)
		var w_end_1: Vector2 = hc + Vector2(side * rx * 1.12, ry * 0.02)
		var w_start_2: Vector2 = hc + Vector2(side * rx * 0.72, ry * 0.26)
		var w_end_2: Vector2 = hc + Vector2(side * rx * 1.12, ry * 0.30)
		draw_line(w_start_1, w_end_1, whisker_col, whisker_w, true)
		draw_line(w_start_2, w_end_2, whisker_col, whisker_w, true)

	# Eyes.
	var eye_dx: float = rx * 0.39
	var eye_y: float = hc.y + ry * (0.02 - 0.09 * look_amt - 0.03 * yawn_amt)
	var eye_r: float = clampf(s * 0.039 * head_scale, 2.0, 5.4)

	if eye_close >= 0.88:
		# Peaceful downward-curved closed eyes.
		for side: float in [-1.0, 1.0]:
			var ec: Vector2 = Vector2(hc.x + side * eye_dx, eye_y - eye_r * 0.15)
			var arc_pts: PackedVector2Array = PackedVector2Array()
			_append_ellipse_arc(arc_pts, ec, eye_r * 1.25, eye_r * 0.95, 0.25, PI - 0.25, 10)
			draw_polyline(arc_pts, outline, lw * 0.95, true)
	elif eye_close > 0.05 and yawn_amt <= 0.22:
		# Progressive drowsy closing (curl) or opening (wake stretch).
		_draw_closing_eyes(hc, eye_dx, eye_y, eye_r, eye_close, outline, lw)
	elif yawn_amt > 0.22:
		# Tight cozy squeezed-shut yawn squints (> <).
		var sq_w: float = eye_r * 1.25 * clampf(yawn_amt, 0.5, 1.0)
		var sq_h: float = eye_r * 0.78 * clampf(yawn_amt, 0.5, 1.0)
		for side: float in [-1.0, 1.0]:
			var ec: Vector2 = Vector2(hc.x + side * eye_dx, eye_y)
			var outer_x: float = ec.x + side * sq_w * 0.85
			var inner_x: float = ec.x - side * sq_w * 0.85
			var squint_pts: PackedVector2Array = PackedVector2Array([
				Vector2(outer_x, ec.y - sq_h),
				Vector2(inner_x, ec.y),
				Vector2(outer_x, ec.y + sq_h),
			])
			draw_polyline(squint_pts, outline, lw * 0.98, true)
	elif _is_blinking and _is_night_mode():
		# Night: slow sleepy blink, the lids rest half-closed.
		_draw_closing_eyes(hc, eye_dx, eye_y, eye_r, NIGHT_BLINK_EYE_CLOSE, outline, lw)
	elif _is_blinking:
		# Happy gentle blink arcs.
		for side: float in [-1.0, 1.0]:
			var ec: Vector2 = Vector2(hc.x + side * eye_dx, eye_y + eye_r * 0.25)
			var arc_pts: PackedVector2Array = PackedVector2Array()
			_append_ellipse_arc(arc_pts, ec, eye_r * 1.2, eye_r * 0.75, PI + 0.35, TAU - 0.35, 10)
			draw_polyline(arc_pts, outline, lw * 0.95, true)
	else:
		# Open bright eyes with warm cream highlight sparkle (widen & double-sparkle on look_up).
		var glint_col: Color = _badge_fill_color()
		var eff_eye_r: float = eye_r * (1.0 + 0.36 * look_amt + 0.12 * stretch_amt)
		var night_droop: bool = _night_rest_droop(look_amt, stretch_amt)
		if night_droop:
			# Night: resting eyes with softly drooping lids.
			_draw_closing_eyes(hc, eye_dx, eye_y, eye_r, NIGHT_REST_EYE_CLOSE, outline, lw)
		for side: float in ([] if night_droop else [-1.0, 1.0]):
			var ec: Vector2 = Vector2(hc.x + side * eye_dx, eye_y)
			draw_circle(ec, eff_eye_r, outline)
			if _has_signature_look():
				# Coloured iris ring around a big soft pupil (odd eyes for the Van cat).
				var iris: Color = _sig_eye_color(side, outline)
				draw_circle(ec, eff_eye_r * 0.80, iris)
				draw_circle(ec + Vector2(0.0, eff_eye_r * 0.06), eff_eye_r * 0.50, outline)
			var glint_r: float = maxf(eff_eye_r * lerpf(0.28, 0.35, look_amt), 0.8)
			var glint_off: Vector2 = Vector2(-eff_eye_r * 0.28, -eff_eye_r * lerpf(0.30, 0.38, look_amt))
			draw_circle(ec + glint_off, glint_r, glint_col)
			if look_amt > 0.25:
				var tiny_glint_r: float = maxf(eff_eye_r * 0.17 * look_amt, 0.6)
				draw_circle(ec + Vector2(eff_eye_r * 0.28, eff_eye_r * 0.24), tiny_glint_r, glint_col)

		if state == State.RESTLESS or cat.kind == CatDataScript.Kind.GRUMPY:
			# Little furrowed brows for restless or grumpy cats.
			for side: float in [-1.0, 1.0]:
				var brow_outer: Vector2 = Vector2(hc.x + side * (eye_dx + eff_eye_r * 1.15), eye_y - eff_eye_r * 1.55)
				var brow_inner: Vector2 = Vector2(hc.x + side * (eye_dx - eff_eye_r * 0.95), eye_y - eff_eye_r * 0.95)
				draw_line(brow_outer, brow_inner, outline, lw * 0.85, true)
		elif look_amt > 0.25:
			# Subtle lifted curious eyebrow arches when looking up toward the finger.
			for side: float in [-1.0, 1.0]:
				var bc: Vector2 = Vector2(hc.x + side * eye_dx, eye_y - eff_eye_r * 1.38)
				var brow_arc: PackedVector2Array = PackedVector2Array()
				_append_ellipse_arc(brow_arc, bc, eff_eye_r * 0.82, eff_eye_r * 0.42, PI + 0.35, TAU - 0.35, 8)
				draw_polyline(brow_arc, Color(outline.r, outline.g, outline.b, 0.72 * look_amt), maxf(lw * 0.65, 1.1), true)

	# Tiny pink triangle nose.
	var nose_y: float = hc.y + ry * (0.22 - 0.08 * look_amt - 0.06 * yawn_amt)
	var nose_w: float = maxf(rx * 0.14, 2.0)
	var nose_h: float = maxf(ry * 0.12, 1.6)
	var nose_col: Color = Color("#EA8FA0")
	if sig_pattern == SignatureCatsScript.PATTERN_PLUSH:
		# Plush coats: a slightly bigger button nose in the coat's nose colour
		# (Pamuk pink, Box King blue-grey).
		nose_w *= 1.18
		nose_h *= 1.18
		nose_col = _sig_pattern_color(nose_col)
	var nose_pts: PackedVector2Array = PackedVector2Array([
		Vector2(hc.x - nose_w, nose_y - nose_h * 0.45),
		Vector2(hc.x + nose_w, nose_y - nose_h * 0.45),
		Vector2(hc.x, nose_y + nose_h * 0.65),
	])
	draw_colored_polygon(nose_pts, nose_col)

	# Kitty mouth: open rosy yawn mouth when yawning, wavy frown when restless, :3 otherwise.
	var mouth_w: float = maxf(lw * 0.72, 1.2)
	if yawn_amt > 0.20:
		var open_scale: float = clampf(yawn_amt, 0.25, 1.0)
		var mouth_c: Vector2 = Vector2(hc.x, nose_y + ry * 0.33)
		var mouth_rx: float = maxf(rx * 0.23 * open_scale, 2.5)
		var mouth_ry: float = maxf(ry * 0.30 * open_scale, 3.0)
		var mouth_pts: PackedVector2Array = _ellipse_points(mouth_c, mouth_rx, mouth_ry, 20)
		var cavity_col: Color = Color("#9B4A59")
		if _is_night_mode():
			cavity_col = cavity_col.darkened(0.10)
		draw_colored_polygon(mouth_pts, cavity_col)

		# Soft pink tongue tucked inside the lower half of the yawn.
		var tongue_c: Vector2 = Vector2(hc.x, mouth_c.y + mouth_ry * 0.40)
		var tongue_pts: PackedVector2Array = _ellipse_points(tongue_c, mouth_rx * 0.68, mouth_ry * 0.48, 16)
		var tongue_col: Color = Color("#F49AA8")
		if _is_night_mode():
			tongue_col = tongue_col.darkened(0.06)
		draw_colored_polygon(tongue_pts, tongue_col)
		draw_polyline(_close_polyline(mouth_pts), outline, maxf(lw * 0.85, 1.3), true)
	elif state == State.RESTLESS and curl_t < 0.45:
		var frown_pts: PackedVector2Array = PackedVector2Array()
		_append_ellipse_arc(
			frown_pts,
			Vector2(hc.x, nose_y + nose_h * 2.1),
			nose_w * 1.35,
			nose_h * 0.95,
			PI + 0.45,
			TAU - 0.45,
			8
		)
		draw_polyline(frown_pts, outline, mouth_w, true)
	else:
		var mouth_r: float = nose_w * 0.95
		var mouth_y: float = nose_y + nose_h * 0.65
		var left_m: PackedVector2Array = PackedVector2Array()
		_append_ellipse_arc(left_m, Vector2(hc.x - mouth_r, mouth_y), mouth_r, mouth_r * 0.8, 0.15, PI - 0.2, 8)
		var right_m: PackedVector2Array = PackedVector2Array()
		_append_ellipse_arc(right_m, Vector2(hc.x + mouth_r, mouth_y), mouth_r, mouth_r * 0.8, 0.2, PI - 0.15, 8)
		draw_polyline(left_m, outline, mouth_w, true)
		draw_polyline(right_m, outline, mouth_w, true)

	var accessory: StringName = _sig_accessory()
	if accessory == SignatureCatsScript.ACCESSORY_GLASSES:
		_draw_signature_glasses(hc, rx, eye_dx, eye_y, eye_r, outline, lw)
	elif accessory != SignatureCatsScript.ACCESSORY_NONE:
		_draw_signature_head_accessory(accessory, hc, rx, ry, outline, lw, t_l_outer, t_r_outer)

	if has_head_xform:
		draw_set_transform_matrix(base_xform)


func _draw_mystery_back_body(
	cx: float,
	top_y: float,
	s: float,
	body_scale: float,
	fur: Color,
	outline: Color,
	lw: float,
	stretch_amt: float
) -> void:
	var body_y: float = top_y + s * (0.750 - 0.020 * stretch_amt)
	var rx: float = s * (0.262 - 0.020 * stretch_amt) * body_scale
	var ry: float = s * (0.158 + 0.022 * stretch_amt) * body_scale
	var body_center: Vector2 = Vector2(cx, body_y)

	var body_pts: PackedVector2Array = _ellipse_points(body_center, rx, ry, 28)
	draw_colored_polygon(body_pts, fur)

	# Little tabby back stripes curving across the cat's back.
	var stripe_col: Color = fur.darkened(0.17)
	var stripe_w: float = maxf(lw * 0.95, 1.5)
	var stripe_ys: Array[float] = [-0.34, 0.0, 0.34]
	var stripe_ws: Array[float] = [0.40, 0.50, 0.36]
	for idx: int in range(stripe_ys.size()):
		var sy: float = body_y + ry * stripe_ys[idx]
		var sw: float = rx * stripe_ws[idx]
		var curve_pts: PackedVector2Array = PackedVector2Array([
			Vector2(cx - sw, sy - ry * 0.06),
			Vector2(cx, sy + ry * 0.08),
			Vector2(cx + sw, sy - ry * 0.06),
		])
		draw_polyline(curve_pts, stripe_col, stripe_w, true)

	draw_polyline(_close_polyline(body_pts), outline, lw, true)


func _draw_mystery_back_head(
	cx: float,
	top_y: float,
	s: float,
	body_scale: float,
	fur: Color,
	outline: Color,
	lw: float,
	stretch_amt: float,
	base_xform: Transform2D
) -> void:
	var look_amt: float = _reaction_amount if _reaction == _Reaction.LOOK_UP else 0.0
	var yawn_amt: float = _reaction_amount if _reaction == _Reaction.YAWN else 0.0
	var head_y_frac: float = 0.615 - 0.026 * look_amt - 0.010 * yawn_amt - 0.022 * stretch_amt
	var hc: Vector2 = Vector2(cx, top_y + s * head_y_frac)
	var rx: float = s * 0.238 * body_scale
	var ry: float = s * 0.180 * body_scale
	var neck_pivot: Vector2 = Vector2(hc.x, hc.y + ry * 0.85)

	var head_rot: float = -0.045 * stretch_amt
	var head_xform: Transform2D = base_xform
	var has_head_xform: bool = false
	if not is_zero_approx(_shake_angle):
		head_xform = head_xform * _rotate_around_xform(neck_pivot, _shake_angle)
		has_head_xform = true
	if not is_zero_approx(head_rot):
		head_xform = head_xform * _rotate_around_xform(hc, head_rot)
		has_head_xform = true
	if has_head_xform:
		draw_set_transform_matrix(head_xform)

	var t_l_outer: float = -2.62
	var t_l_inner: float = -1.94
	var t_r_inner: float = -1.20
	var t_r_outer: float = -0.52

	var left_tip: Vector2
	var right_tip: Vector2
	if state == State.RESTLESS:
		left_tip = hc + Vector2(-rx * 1.24, -ry * 0.84)
		right_tip = hc + Vector2(rx * 1.24, -ry * 0.84)
		if not is_zero_approx(_ear_flick_angle):
			var left_base: Vector2 = (
				_ellipse_pt(hc, rx, ry, t_l_outer) + _ellipse_pt(hc, rx, ry, t_l_inner)
			) * 0.5
			var right_base: Vector2 = (
				_ellipse_pt(hc, rx, ry, t_r_inner) + _ellipse_pt(hc, rx, ry, t_r_outer)
			) * 0.5
			var left_weight: float = 1.0 if _ear_flick_side < 0 else 0.55
			var right_weight: float = 1.0 if _ear_flick_side > 0 else 0.55
			left_tip = _rotate_point(left_tip, left_base, _ear_flick_angle * left_weight)
			right_tip = _rotate_point(right_tip, right_base, -_ear_flick_angle * right_weight)
	else:
		var ear_x: float = lerpf(0.78, 0.72, look_amt) - 0.03 * stretch_amt
		var ear_y: float = lerpf(1.40, 1.44, look_amt) + 0.04 * stretch_amt
		ear_x = lerpf(ear_x, 0.96, yawn_amt)
		ear_y = lerpf(ear_y, 1.20, yawn_amt)
		left_tip = hc + Vector2(-rx * ear_x, -ry * ear_y)
		right_tip = hc + Vector2(rx * ear_x, -ry * ear_y)
	var sig_folded: bool = _sig_ears() == SignatureCatsScript.EARS_FOLDED
	if sig_folded:
		left_tip = _folded_ear_tip(hc, left_tip)
		right_tip = _folded_ear_tip(hc, right_tip)

	var silhouette: PackedVector2Array = PackedVector2Array()
	_append_ellipse_arc(silhouette, hc, rx, ry, t_l_inner, t_r_inner, 8)
	_append_rounded_tip(
		silhouette,
		_ellipse_pt(hc, rx, ry, t_r_inner),
		right_tip,
		_ellipse_pt(hc, rx, ry, t_r_outer)
	)
	_append_ellipse_arc(silhouette, hc, rx, ry, t_r_outer, t_l_outer + TAU, 22)
	_append_rounded_tip(
		silhouette,
		_ellipse_pt(hc, rx, ry, t_l_outer),
		left_tip,
		_ellipse_pt(hc, rx, ry, t_l_inner)
	)

	draw_colored_polygon(silhouette, fur)

	# Subtle darker fur shading on the back of the ears (no front inner-ear blush).
	var ear_back_col: Color = fur.darkened(0.08)
	_draw_inner_ear(
		_ellipse_pt(hc, rx, ry, t_l_outer),
		left_tip,
		_ellipse_pt(hc, rx, ry, t_l_inner),
		ear_back_col
	)
	_draw_inner_ear(
		_ellipse_pt(hc, rx, ry, t_r_inner),
		right_tip,
		_ellipse_pt(hc, rx, ry, t_r_outer),
		ear_back_col
	)

	# Soft tabby nape stripes on the back of the head (no face: no eyes, nose, or mouth).
	# Signature coats: solid coats skip them, tabbies use their own stripe colour.
	var stripe_col: Color = fur.darkened(0.16)
	var stripe_w: float = maxf(lw * 0.85, 1.3)
	var nape_stripes: Array[int] = [-1, 0, 1]
	if _has_signature_look():
		if _sig_pattern() == SignatureCatsScript.PATTERN_TABBY:
			stripe_col = _sig_pattern_color(stripe_col)
		else:
			nape_stripes = []
	for idx: int in nape_stripes:
		var sx: float = hc.x + float(idx) * rx * 0.22
		var sy_top: float = hc.y - ry * (0.45 if idx == 0 else 0.36)
		var sy_bot: float = hc.y + ry * (0.28 if idx == 0 else 0.16)
		draw_line(Vector2(sx, sy_top), Vector2(sx, sy_bot), stripe_col, stripe_w, true)

	# Tiny whisker tips peeking slightly from behind the cheeks.
	var whisker_col: Color = Color(outline.r, outline.g, outline.b, 0.55)
	var whisker_w: float = maxf(lw * 0.55, 1.0)
	for side: float in [-1.0, 1.0]:
		draw_line(
			hc + Vector2(side * rx * 0.96, ry * 0.08),
			hc + Vector2(side * rx * 1.15, ry * 0.02),
			whisker_col,
			whisker_w,
			true
		)
		draw_line(
			hc + Vector2(side * rx * 0.96, ry * 0.22),
			hc + Vector2(side * rx * 1.14, ry * 0.26),
			whisker_col,
			whisker_w,
			true
		)

	draw_polyline(_close_polyline(silhouette), outline, lw, true)
	if sig_folded:
		_draw_folded_ear_creases(hc, rx, ry, left_tip, right_tip, outline, lw)
	var accessory: StringName = _sig_accessory()
	if accessory != SignatureCatsScript.ACCESSORY_NONE and accessory != SignatureCatsScript.ACCESSORY_GLASSES:
		# Seen from behind the head accessory sits mirrored (the daisy is still behind "its" ear).
		_draw_signature_head_accessory(accessory, hc, rx, ry, outline, lw, t_l_outer, t_r_outer)

	if has_head_xform:
		draw_set_transform_matrix(base_xform)


func _draw_mystery_back_tail(
	cx: float,
	top_y: float,
	s: float,
	body_scale: float,
	fur: Color,
	outline: Color,
	lw: float,
	stretch_amt: float
) -> void:
	var tail_thick: float = clampf(s * 0.072 * body_scale, 3.4, 9.0)
	var tail_fur: Color = fur.darkened(0.06)
	var sig_tail: StringName = _sig_tail()
	if sig_tail == SignatureCatsScript.TAIL_FLUFFY:
		tail_thick *= 1.3
	elif sig_tail == SignatureCatsScript.TAIL_BOBTAIL:
		tail_thick *= 1.2
	if (
		sig_tail == SignatureCatsScript.TAIL_AUBURN
		or _sig_pattern() == SignatureCatsScript.PATTERN_VAN
		or _sig_pattern() == SignatureCatsScript.PATTERN_POINTS
	):
		tail_fur = _sig_pattern_color(tail_fur)
	var perk: float = _reaction_amount if _reaction == _Reaction.LOOK_UP else 0.0

	var p0: Vector2 = Vector2(cx, top_y + s * 0.835)
	var p1: Vector2
	var p2: Vector2
	var p3: Vector2
	if state == State.RESTLESS:
		p1 = Vector2(cx + s * 0.18 * body_scale, top_y + s * 0.875)
		p2 = Vector2(cx + s * 0.37 * body_scale, top_y + s * 0.745)
		p3 = Vector2(cx + s * 0.33 * body_scale, top_y + s * 0.585)
	else:
		p1 = Vector2(cx + s * 0.14 * body_scale, top_y + s * 0.915)
		p2 = Vector2(cx + s * 0.36 * body_scale, top_y + s * (0.865 - 0.02 * perk - 0.03 * stretch_amt))
		p3 = Vector2(cx + s * 0.29 * body_scale, top_y + s * (0.725 - 0.04 * perk - 0.06 * stretch_amt))

	var pts: PackedVector2Array = _sample_cubic_bezier(p0, p1, p2, p3, 16)
	var outer_w: float = tail_thick + lw * 2.0
	draw_polyline(pts, outline, outer_w, true)
	draw_circle(pts[0], outer_w * 0.48, outline)
	draw_circle(pts[pts.size() - 1], outer_w * 0.54, outline)
	draw_polyline(pts, tail_fur, tail_thick, true)
	draw_circle(pts[0], tail_thick * 0.48, tail_fur)
	draw_circle(pts[pts.size() - 1], tail_thick * 0.54, tail_fur)


func _draw_mystery_thought_bubble(
	cx: float,
	top_y: float,
	s: float,
	outline: Color,
	lw: float
) -> void:
	var bob_y: float = 0.0 if _should_reduce_motion() else sin(_mystery_bob_time * MYSTERY_BOB_SPEED) * s * 0.022
	var bubble_r: float = clampf(s * 0.112, 7.2, 14.5)
	var bubble_x: float = minf(cx + s * 0.335, size.x - bubble_r - 2.0)
	var bubble_c: Vector2 = Vector2(bubble_x, top_y + s * 0.355 + bob_y)
	var fill: Color = _badge_fill_color().lerp(Color("#DDD0F7"), 0.36)
	var b_lw: float = maxf(lw * 0.72, 1.15)
	var shadow_col: Color = Color(outline.r, outline.g, outline.b, 0.16)

	# Trailing thought dots rising from the head toward the bubble.
	var dot2_c: Vector2 = Vector2(cx + s * 0.185, top_y + s * 0.490 + bob_y * 0.28)
	var dot2_r: float = maxf(s * 0.020, 1.4)
	draw_circle(dot2_c, dot2_r, fill)
	draw_arc(dot2_c, dot2_r, 0.0, TAU, 12, outline, maxf(b_lw * 0.8, 1.0), true)

	var dot1_c: Vector2 = Vector2(cx + s * 0.235, top_y + s * 0.440 + bob_y * 0.58)
	var dot1_r: float = maxf(s * 0.030, 2.0)
	draw_circle(dot1_c, dot1_r, fill)
	draw_arc(dot1_c, dot1_r, 0.0, TAU, 14, outline, maxf(b_lw * 0.85, 1.05), true)

	draw_circle(bubble_c + Vector2(0.0, maxf(s * 0.012, 1.0)), bubble_r, shadow_col)
	draw_circle(bubble_c, bubble_r, fill)
	draw_arc(bubble_c, bubble_r, 0.0, TAU, 24, outline, b_lw, true)

	var font: Font = ThemeDB.fallback_font
	if font != null:
		var q_size: int = maxi(int(roundf(bubble_r * 1.38)), 10)
		var q_text: String = "?"
		var ts: Vector2 = font.get_string_size(q_text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, q_size)
		var ascent: float = font.get_ascent(q_size)
		var descent: float = font.get_descent(q_size)
		var pos: Vector2 = Vector2(
			bubble_c.x - ts.x * 0.5,
			bubble_c.y + (ascent - descent) * 0.44
		)
		draw_string_outline(font, pos, q_text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, q_size, 1, outline)
		draw_string(font, pos, q_text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, q_size, outline)


func _box_kraft_colors() -> PackedColorArray:
	var kraft_front: Color = Color("#D6A774")
	var kraft_flap: Color = Color("#E3BC8E")
	var kraft_inner: Color = Color("#9B6E46")
	var tape_col: Color = Color("#F0E1C6")
	if _is_night_mode():
		var lamp: Color = _night_lamp_color()
		kraft_front = kraft_front.lerp(lamp, 0.08).darkened(0.16)
		kraft_flap = kraft_flap.lerp(lamp, 0.08).darkened(0.14)
		kraft_inner = kraft_inner.lerp(lamp, 0.06).darkened(0.18)
		tape_col = tape_col.lerp(lamp, 0.12).darkened(0.12)
	return PackedColorArray([kraft_front, kraft_flap, kraft_inner, tape_col])


func _draw_box_back(
	cx: float,
	top_y: float,
	ground_y: float,
	s: float,
	outline: Color,
	lw: float
) -> void:
	var cols: PackedColorArray = _box_kraft_colors()
	var kraft_inner: Color = cols[2]
	var kraft_flap: Color = cols[1]
	var box_hw: float = s * 0.285
	var back_y: float = top_y + s * 0.625
	var rim_y: float = top_y + s * 0.690
	var bot_y: float = ground_y - s * 0.005

	var inner_pts: PackedVector2Array = PackedVector2Array([
		Vector2(cx - box_hw, back_y),
		Vector2(cx + box_hw, back_y),
		Vector2(cx + box_hw * 0.96, bot_y),
		Vector2(cx - box_hw * 0.96, bot_y),
	])
	draw_colored_polygon(inner_pts, kraft_inner)
	# Subtle darker inner bottom shadow for box depth.
	var depth_pts: PackedVector2Array = PackedVector2Array([
		Vector2(cx - box_hw * 0.96, rim_y),
		Vector2(cx + box_hw * 0.96, rim_y),
		Vector2(cx + box_hw * 0.96, bot_y),
		Vector2(cx - box_hw * 0.96, bot_y),
	])
	draw_colored_polygon(depth_pts, kraft_inner.darkened(0.16))
	draw_line(Vector2(cx - box_hw, back_y), Vector2(cx + box_hw, back_y), outline, lw * 0.9, true)
	# Back rim lip highlight.
	draw_line(
		Vector2(cx - box_hw + lw * 0.5, back_y + lw * 0.6),
		Vector2(cx + box_hw - lw * 0.5, back_y + lw * 0.6),
		kraft_flap.darkened(0.18),
		maxf(lw * 0.55, 1.0),
		true
	)


func _draw_box_tail(
	cx: float,
	top_y: float,
	s: float,
	fur: Color,
	outline: Color,
	lw: float,
	curl_t: float,
	stretch_amt: float
) -> void:
	var tuck: float = clampf(curl_t / 0.85, 0.0, 1.0)
	var tail_thick: float = clampf(s * 0.062, 3.0, 7.6) * lerpf(1.0, 0.72, tuck)
	var tail_fur: Color = fur.darkened(0.06)
	var p0: Vector2 = Vector2(cx + s * 0.21, top_y + s * lerpf(0.68, 0.74, tuck))
	var p1: Vector2 = Vector2(cx + s * 0.35, top_y + s * lerpf(0.64 - 0.04 * stretch_amt, 0.73, tuck))
	var p2: Vector2 = Vector2(cx + s * 0.37, top_y + s * lerpf(0.53 - 0.07 * stretch_amt, 0.71, tuck))
	var p3: Vector2 = Vector2(cx + s * 0.30, top_y + s * lerpf(0.49 - 0.08 * stretch_amt, 0.70, tuck))
	var pts: PackedVector2Array = _sample_cubic_bezier(p0, p1, p2, p3, 12)
	var outer_w: float = tail_thick + lw * 1.9
	draw_polyline(pts, outline, outer_w, true)
	draw_circle(pts[pts.size() - 1], outer_w * 0.5, outline)
	draw_polyline(pts, tail_fur, tail_thick, true)
	draw_circle(pts[pts.size() - 1], tail_thick * 0.5, tail_fur)


func _draw_box_cat_body(
	cx: float,
	top_y: float,
	s: float,
	fur: Color,
	outline: Color,
	lw: float,
	curl_t: float,
	stretch_amt: float
) -> void:
	var breath: float = _breath_scale if (state == State.SLEEPING and not _curl_active) else 1.0
	var body_y: float = top_y + s * (lerpf(0.750, 0.805, curl_t) - 0.015 * stretch_amt)
	var rx: float = s * lerpf(0.220, 0.235, curl_t) * breath
	var ry: float = s * lerpf(0.115, 0.082, curl_t) * breath
	var body_pts: PackedVector2Array = _ellipse_points(Vector2(cx, body_y), rx, ry, 24)
	draw_colored_polygon(body_pts, fur)
	draw_polyline(_close_polyline(body_pts), outline, lw * 0.9, true)


func _draw_box_front(
	cx: float,
	top_y: float,
	ground_y: float,
	s: float,
	fur: Color,
	outline: Color,
	lw: float,
	curl_t: float
) -> void:
	var cols: PackedColorArray = _box_kraft_colors()
	var kraft_front: Color = cols[0]
	var kraft_flap: Color = cols[1]
	var tape_col: Color = cols[3]

	var box_hw: float = s * 0.285
	var bot_hw: float = box_hw * 0.94
	var back_y: float = top_y + s * 0.625
	var rim_y: float = top_y + s * 0.690
	var bot_y: float = ground_y - s * 0.005

	# Two open side flaps angled outward from the box rim.
	var flap_out_x: float = minf(s * 0.115, size.x * 0.47 - box_hw)
	var left_flap: PackedVector2Array = PackedVector2Array([
		Vector2(cx - box_hw, back_y),
		Vector2(cx - box_hw, rim_y),
		Vector2(cx - box_hw - flap_out_x, rim_y + s * 0.048),
		Vector2(cx - box_hw - flap_out_x * 0.82, back_y + s * 0.022),
	])
	var right_flap: PackedVector2Array = PackedVector2Array([
		Vector2(cx + box_hw, back_y),
		Vector2(cx + box_hw, rim_y),
		Vector2(cx + box_hw + flap_out_x, rim_y + s * 0.048),
		Vector2(cx + box_hw + flap_out_x * 0.82, back_y + s * 0.022),
	])
	draw_colored_polygon(left_flap, kraft_flap)
	draw_polyline(_close_polyline(left_flap), outline, lw * 0.92, true)
	draw_colored_polygon(right_flap, kraft_flap)
	draw_polyline(_close_polyline(right_flap), outline, lw * 0.92, true)

	# Main front cardboard panel drawn over the cat's lower body.
	var front_pts: PackedVector2Array = PackedVector2Array([
		Vector2(cx - box_hw, rim_y),
		Vector2(cx + box_hw, rim_y),
		Vector2(cx + bot_hw, bot_y),
		Vector2(cx - bot_hw, bot_y),
	])
	draw_colored_polygon(front_pts, kraft_front)

	# Soft shaded lower band on the front panel.
	var shade_y: float = lerpf(rim_y, bot_y, 0.72)
	var shade_hw: float = lerpf(box_hw, bot_hw, 0.72)
	var front_shade: PackedVector2Array = PackedVector2Array([
		Vector2(cx - shade_hw, shade_y),
		Vector2(cx + shade_hw, shade_y),
		Vector2(cx + bot_hw, bot_y),
		Vector2(cx - bot_hw, bot_y),
	])
	draw_colored_polygon(front_shade, kraft_front.darkened(0.09))

	# Packing tape stripe centered down the front of the box.
	var tape_hw: float = s * 0.046
	var tape_rect: Rect2 = Rect2(
		Vector2(cx - tape_hw, rim_y + 0.5),
		Vector2(tape_hw * 2.0, maxf(bot_y - rim_y - 1.0, 2.0))
	)
	draw_rect(tape_rect, Color(tape_col.r, tape_col.g, tape_col.b, 0.82), true)
	var tape_edge: Color = Color(outline.r, outline.g, outline.b, 0.28)
	draw_line(
		Vector2(tape_rect.position.x, tape_rect.position.y),
		Vector2(tape_rect.position.x, tape_rect.end.y),
		tape_edge,
		maxf(lw * 0.45, 1.0),
		true
	)
	draw_line(
		Vector2(tape_rect.end.x, tape_rect.position.y),
		Vector2(tape_rect.end.x, tape_rect.end.y),
		tape_edge,
		maxf(lw * 0.45, 1.0),
		true
	)

	draw_polyline(_close_polyline(front_pts), outline, lw, true)

	# Tiny front paws resting on the cardboard rim while peeking out (tuck away as cat curls to sleep).
	var paw_vis: float = clampf(1.0 - curl_t * 1.45, 0.0, 1.0)
	if paw_vis > 0.05:
		var paw_rx: float = s * 0.054 * lerpf(0.6, 1.0, paw_vis)
		var paw_ry: float = s * 0.036 * lerpf(0.5, 1.0, paw_vis)
		var paw_dx: float = s * 0.145
		var paw_col: Color = fur.lightened(0.22)
		for side: float in [-1.0, 1.0]:
			var pc: Vector2 = Vector2(cx + side * paw_dx, rim_y + s * 0.008)
			var paw_pts: PackedVector2Array = _ellipse_points(pc, paw_rx, paw_ry, 14)
			draw_colored_polygon(paw_pts, paw_col)
			draw_polyline(_close_polyline(paw_pts), outline, lw * 0.85, true)


func _long_body_rx(s: float, curl_t: float, stretch_amt: float) -> float:
	var raw_rx: float = s * (lerpf(0.380, 0.400, curl_t) - 0.018 * stretch_amt)
	return minf(raw_rx, size.x * 0.435)


func _draw_long_tail(
	body_x: float,
	long_rx: float,
	cx: float,
	top_y: float,
	s: float,
	fur: Color,
	outline: Color,
	lw: float,
	curl_t: float,
	stretch_amt: float
) -> void:
	var tail_thick: float = clampf(s * 0.058, 2.8, 7.2)
	var tail_fur: Color = fur.darkened(0.06)
	var perk: float = _reaction_amount if _reaction == _Reaction.LOOK_UP else 0.0
	var max_x: float = cx + minf(s * 0.465, size.x * 0.475)
	var tail_start_x: float = body_x + long_rx * 0.84

	var w0: Vector2 = Vector2(tail_start_x, top_y + s * 0.745)
	var w1: Vector2 = Vector2(minf(tail_start_x + s * 0.095, max_x), top_y + s * (0.71 - 0.02 * perk - 0.04 * stretch_amt))
	var w2: Vector2 = Vector2(minf(tail_start_x + s * 0.088, max_x), top_y + s * (0.58 - 0.04 * perk - 0.08 * stretch_amt))
	var w3: Vector2 = Vector2(minf(tail_start_x + s * 0.015, max_x - s * 0.03), top_y + s * (0.535 - 0.05 * perk - 0.09 * stretch_amt))

	var r0: Vector2 = Vector2(tail_start_x, top_y + s * 0.735)
	var r1: Vector2 = Vector2(minf(tail_start_x + s * 0.10, max_x), top_y + s * 0.67)
	var r2: Vector2 = Vector2(minf(tail_start_x + s * 0.03, max_x - s * 0.02), top_y + s * 0.54)
	var r3: Vector2 = Vector2(minf(tail_start_x + s * 0.085, max_x), top_y + s * 0.47)

	var c0: Vector2 = Vector2(tail_start_x, top_y + s * 0.790)
	var c1: Vector2 = Vector2(minf(tail_start_x + s * 0.085, max_x), top_y + s * 0.825)
	var c2: Vector2 = Vector2(body_x + long_rx * 0.76, top_y + s * 0.905)
	var c3: Vector2 = Vector2(body_x + long_rx * 0.28, top_y + s * 0.895)

	var use_restless: bool = (state == State.RESTLESS) or (_curl_active and _curl_from_restless)
	var tail_relax: float = _night_tail_relax(use_restless, perk, stretch_amt)
	if tail_relax > 0.0:
		# Night: the waiting tail rests lower and lazier, partway toward the curled pose.
		w1 = w1.lerp(c1, tail_relax)
		w2 = w2.lerp(c2, tail_relax)
		w3 = w3.lerp(c3, tail_relax)
	var a0: Vector2 = r0 if use_restless else w0
	var a1: Vector2 = r1 if use_restless else w1
	var a2: Vector2 = r2 if use_restless else w2
	var a3: Vector2 = r3 if use_restless else w3

	var pts: PackedVector2Array = _sample_cubic_bezier(
		a0.lerp(c0, curl_t),
		a1.lerp(c1, curl_t),
		a2.lerp(c2, curl_t),
		a3.lerp(c3, curl_t),
		14
	)
	var outer_w: float = tail_thick + lw * 2.0
	draw_polyline(pts, outline, outer_w, true)
	draw_circle(pts[pts.size() - 1], outer_w * 0.5, outline)
	draw_polyline(pts, tail_fur, tail_thick, true)
	draw_circle(pts[pts.size() - 1], tail_thick * 0.5, tail_fur)


func _draw_long_body(
	body_x: float,
	long_rx: float,
	top_y: float,
	ground_y: float,
	s: float,
	fur: Color,
	outline: Color,
	lw: float,
	curl_t: float,
	stretch_amt: float
) -> void:
	var breath: float = _breath_scale if (state == State.SLEEPING and not _curl_active) else 1.0
	var base_body_y: float = top_y + s * (lerpf(0.745, 0.788, curl_t) - 0.018 * stretch_amt)
	var base_ry: float = s * (lerpf(0.106, 0.118, curl_t) + 0.014 * stretch_amt)
	var rx: float = minf(long_rx * breath, size.x * 0.445)
	var ry: float = base_ry * breath
	var body_y: float = base_body_y - (ry - base_ry) * 0.60
	var body_center: Vector2 = Vector2(body_x, body_y)

	# Far-side stubby legs drawn behind the sausage body (tuck away when sleeping).
	var leg_vis: float = clampf(1.0 - curl_t * 1.35, 0.0, 1.0)
	var leg_rx: float = s * 0.036
	var leg_ry: float = s * 0.056 * lerpf(0.25, 1.0, leg_vis)
	var leg_y: float = minf(base_body_y + base_ry * 0.85, ground_y - leg_ry * 0.85)
	if leg_vis > 0.06:
		var far_col: Color = fur.darkened(0.09)
		for frac: float in [-0.34, 0.40]:
			var lc: Vector2 = Vector2(body_x + long_rx * frac, leg_y)
			var lpts: PackedVector2Array = _ellipse_points(lc, leg_rx, leg_ry, 12)
			draw_colored_polygon(lpts, far_col)
			draw_polyline(_close_polyline(lpts), outline, lw * 0.82, true)

	# Comically long sausage body ellipse.
	var body_pts: PackedVector2Array = _ellipse_points(body_center, rx, ry, 32)
	draw_colored_polygon(body_pts, fur)

	# Soft lighter belly strip along the lower half of the sausage.
	var belly_col: Color = fur.lightened(0.30)
	var belly_pts: PackedVector2Array = _ellipse_points(
		Vector2(body_x, body_y + ry * 0.24),
		rx * 0.72,
		ry * 0.52,
		22
	)
	draw_colored_polygon(belly_pts, belly_col)

	# Cute little back tabby stripes along the long sausage back.
	var stripe_col: Color = fur.darkened(0.16)
	var stripe_w: float = maxf(lw * 0.80, 1.3)
	for frac: float in [-0.14, 0.14, 0.42]:
		var sx: float = body_x + rx * frac
		draw_line(
			Vector2(sx, body_y - ry * 0.88),
			Vector2(sx, body_y - ry * 0.24),
			stripe_col,
			stripe_w,
			true
		)

	draw_polyline(_close_polyline(body_pts), outline, lw, true)

	# Near-side short stubby legs (awake) or tucked front loaf paws (sleeping).
	if leg_vis > 0.06:
		var paw_col: Color = fur.lightened(0.18)
		for frac: float in [-0.56, 0.60]:
			var lc: Vector2 = Vector2(body_x + long_rx * frac, leg_y)
			var lpts: PackedVector2Array = _ellipse_points(lc, leg_rx * 1.05, leg_ry, 12)
			draw_colored_polygon(lpts, paw_col)
			draw_polyline(_close_polyline(lpts), outline, lw * 0.85, true)
	if curl_t > 0.35:
		var tuck_scale: float = clampf((curl_t - 0.35) / 0.65, 0.0, 1.0)
		var paw_rx: float = s * 0.048 * tuck_scale
		var paw_ry: float = s * 0.030 * tuck_scale
		var paw_y: float = base_body_y + base_ry * 0.82
		var paw_col: Color = fur.lightened(0.22)
		for frac: float in [-0.66, -0.44]:
			var pc: Vector2 = Vector2(body_x + long_rx * frac, paw_y)
			var ppts: PackedVector2Array = _ellipse_points(pc, paw_rx, paw_ry, 12)
			draw_colored_polygon(ppts, paw_col)
			draw_polyline(_close_polyline(ppts), outline, lw * 0.82, true)


func _draw_twin_ribbon(
	cx: float,
	top_y: float,
	s: float,
	body_scale: float,
	outline: Color,
	lw: float,
	curl_t: float
) -> void:
	var r_col: Color = _pair_draw_color()
	if r_col.a <= 0.01:
		return
	var r_dark: Color = r_col.darkened(0.14)
	var r_light: Color = r_col.lightened(0.16)
	var neck_c: Vector2 = Vector2(
		cx - s * 0.015 * body_scale * curl_t,
		top_y + s * lerpf(0.790, 0.815, curl_t)
	)
	var bow_w: float = s * 0.112 * body_scale
	var bow_h: float = s * 0.056 * body_scale
	var knot_r: float = maxf(s * 0.032 * body_scale, 2.0)
	var r_lw: float = maxf(lw * 0.72, 1.15)

	# Two short ribbon tails tucked underneath the bow loops.
	for side: float in [-1.0, 1.0]:
		var tail_pts: PackedVector2Array = PackedVector2Array([
			neck_c + Vector2(side * knot_r * 0.35, knot_r * 0.25),
			neck_c + Vector2(side * bow_w * 0.64, bow_h * 1.48),
			neck_c + Vector2(side * bow_w * 0.18, bow_h * 1.32),
		])
		draw_colored_polygon(tail_pts, r_dark)
		draw_polyline(_close_polyline(tail_pts), outline, r_lw * 0.9, true)

	# Left and right puffed ribbon bow loops.
	for side: float in [-1.0, 1.0]:
		var loop_pts: PackedVector2Array = PackedVector2Array([
			neck_c,
			neck_c + Vector2(side * bow_w * 0.76, -bow_h * 0.95),
			neck_c + Vector2(side * bow_w, -bow_h * 0.30),
			neck_c + Vector2(side * bow_w, bow_h * 0.38),
			neck_c + Vector2(side * bow_w * 0.72, bow_h * 0.95),
		])
		draw_colored_polygon(loop_pts, r_col)
		draw_polyline(_close_polyline(loop_pts), outline, r_lw, true)

	# Center ribbon knot.
	draw_circle(neck_c, knot_r, r_light)
	draw_arc(neck_c, knot_r, 0.0, TAU, 14, outline, r_lw, true)


func _draw_mirror_sparkle(
	cx: float,
	top_y: float,
	s: float,
	outline: Color,
	lw: float
) -> void:
	var p_col: Color = _pair_draw_color()
	if p_col.a <= 0.01:
		return
	var side_sign: float = -1.0 if mirror_side < 0 else 1.0
	var sp_r: float = clampf(s * 0.105, 6.2, 13.5)
	var sp_x: float = clampf(cx + side_sign * s * 0.365, sp_r + 1.5, size.x - sp_r - 1.5)
	var sp_c: Vector2 = Vector2(sp_x, top_y + s * 0.50)

	# Subtle halo glow behind the 4-point sparkle.
	draw_circle(sp_c, sp_r * 0.82, Color(p_col.r, p_col.g, p_col.b, 0.24))
	_draw_sparkle_star(sp_c, sp_r, sp_r * 0.33, p_col, outline, maxf(lw * 0.65, 1.1))
	draw_circle(sp_c, maxf(sp_r * 0.22, 1.3), _badge_fill_color())

	# Tiny companion star dot just above-inward for extra mirror glint.
	var mini_c: Vector2 = sp_c + Vector2(-side_sign * sp_r * 0.55, -sp_r * 0.82)
	var mini_r: float = maxf(sp_r * 0.34, 2.2)
	_draw_sparkle_star(mini_c, mini_r, mini_r * 0.38, p_col.lightened(0.20), outline, maxf(lw * 0.45, 0.9))


func _draw_sparkle_star(
	center: Vector2,
	outer_r: float,
	inner_r: float,
	fill_col: Color,
	outline_col: Color,
	lw: float
) -> void:
	var pts: PackedVector2Array = PackedVector2Array()
	pts.resize(8)
	for i: int in range(8):
		var ang: float = float(i) * (PI * 0.25) - PI * 0.5
		var rad: float = outer_r if (i % 2 == 0) else inner_r
		pts[i] = center + Vector2(cos(ang) * rad, sin(ang) * rad)
	draw_colored_polygon(pts, fill_col)
	draw_polyline(_close_polyline(pts), outline_col, lw, true)


## Scottish Fold ear: the tip is pulled down and forward into a small rounded flap.
func _folded_ear_tip(hc: Vector2, tip: Vector2) -> Vector2:
	var d: Vector2 = tip - hc
	return hc + Vector2(d.x * 0.90, d.y * 0.76)


func _draw_folded_ear_creases(
	hc: Vector2,
	rx: float,
	ry: float,
	left_tip: Vector2,
	right_tip: Vector2,
	outline: Color,
	lw: float
) -> void:
	var crease_col: Color = Color(outline.r, outline.g, outline.b, 0.70)
	var crease_w: float = maxf(lw * 0.70, 1.0)
	var bases: Array[Vector2] = [
		_ellipse_pt(hc, rx, ry, -2.62), _ellipse_pt(hc, rx, ry, -1.94),
		_ellipse_pt(hc, rx, ry, -1.20), _ellipse_pt(hc, rx, ry, -0.52),
	]
	var tips: Array[Vector2] = [left_tip, right_tip]
	for i: int in range(2):
		var base_a: Vector2 = bases[i * 2]
		var base_b: Vector2 = bases[i * 2 + 1]
		var tip: Vector2 = tips[i]
		var mid: Vector2 = (base_a + base_b) * 0.5
		var crease: PackedVector2Array = PackedVector2Array([
			base_a.lerp(tip, 0.38),
			mid.lerp(tip, 0.62),
			base_b.lerp(tip, 0.38),
		])
		draw_polyline(crease, crease_col, crease_w, true)


## Fluffy cheek ruff for mane coats (Norwegian Forest, Maine Coon...). Drawn before
## the head so the head covers the inner half and only soft tufts peek out.
func _draw_signature_cheek_ruff(
	hc: Vector2,
	rx: float,
	ry: float,
	fur: Color,
	outline: Color,
	lw: float
) -> void:
	var ruff_col: Color = fur.lerp(_sig_pattern_color(fur), 0.5)
	var tufts: Array[Vector3] = [
		Vector3(0.94, 0.22, 0.17),
		Vector3(0.84, 0.56, 0.18),
		Vector3(0.58, 0.84, 0.17),
	]
	for side: float in [-1.0, 1.0]:
		for t: Vector3 in tufts:
			draw_circle(hc + Vector2(side * rx * t.x, ry * t.y), rx * t.z + lw, outline)
	for side: float in [-1.0, 1.0]:
		for t: Vector3 in tufts:
			draw_circle(hc + Vector2(side * rx * t.x, ry * t.y), rx * t.z, ruff_col)


## Coat pattern on the face, clipped to the head silhouette.
func _draw_signature_head_pattern(
	hc: Vector2,
	rx: float,
	ry: float,
	fur: Color,
	lw: float,
	silhouette: PackedVector2Array
) -> void:
	var sig_pattern: StringName = _sig_pattern()
	var p_col: Color = _sig_pattern_color(fur.darkened(0.18))
	if sig_pattern == SignatureCatsScript.PATTERN_TABBY:
		var stripe_w: float = maxf(lw * 0.95, 1.4)
		for idx: int in [-1, 0, 1]:
			var sx: float = hc.x + float(idx) * rx * 0.17
			var sy_top: float = hc.y - ry * 0.88
			var sy_bot: float = hc.y - ry * (0.54 if idx == 0 else 0.62)
			draw_line(Vector2(sx, sy_top), Vector2(sx, sy_bot), p_col, stripe_w, true)
		for side: float in [-1.0, 1.0]:
			for y_frac: float in [-0.20, -0.04]:
				draw_line(
					hc + Vector2(side * rx * 0.94, ry * y_frac),
					hc + Vector2(side * rx * 0.74, ry * (y_frac + 0.05)),
					p_col,
					stripe_w,
					true
				)
	elif sig_pattern == SignatureCatsScript.PATTERN_CALICO:
		_draw_clipped_patch(
			_ellipse_points(hc + Vector2(rx * 0.56, -ry * 0.58), rx * 0.46, ry * 0.56, 18),
			silhouette,
			p_col
		)
		_draw_clipped_patch(
			_ellipse_points(hc + Vector2(-rx * 0.66, -ry * 0.66), rx * 0.30, ry * 0.40, 16),
			silhouette,
			_calico_dark_color()
		)
	elif sig_pattern == SignatureCatsScript.PATTERN_VAN:
		for side: float in [-1.0, 1.0]:
			_draw_clipped_patch(
				_ellipse_points(hc + Vector2(side * rx * 0.46, -ry * 0.80), rx * 0.27, ry * 0.32, 14),
				silhouette,
				p_col
			)
	elif sig_pattern == SignatureCatsScript.PATTERN_POINTS:
		var mask_col: Color = fur.lerp(p_col, 0.62)
		_draw_clipped_patch(
			_ellipse_points(hc + Vector2(0.0, ry * 0.22), rx * 0.50, ry * 0.56, 20),
			silhouette,
			mask_col
		)
	elif sig_pattern == SignatureCatsScript.PATTERN_SPOTS:
		var spots: Array[Vector3] = [
			Vector3(-0.22, -0.64, 0.075),
			Vector3(0.20, -0.68, 0.070),
			Vector3(0.0, -0.46, 0.060),
			Vector3(-0.62, -0.30, 0.065),
			Vector3(0.64, -0.28, 0.065),
		]
		for sp: Vector3 in spots:
			draw_circle(hc + Vector2(rx * sp.x, ry * sp.y), rx * sp.z, p_col)
	elif sig_pattern == CatCatalogScript.PATTERN_TUXEDO:
		_draw_clipped_patch(
			_ellipse_points(hc + Vector2(0.0, ry * 0.44), rx * 0.46, ry * 0.46, 18),
			silhouette,
			p_col
		)
	elif sig_pattern == CatCatalogScript.PATTERN_STARS:
		_draw_four_point_star(hc + Vector2(0.0, -ry * 0.62), rx * 0.10, p_col)
		draw_circle(hc + Vector2(-rx * 0.26, -ry * 0.48), rx * 0.038, p_col)
		draw_circle(hc + Vector2(rx * 0.26, -ry * 0.50), rx * 0.038, p_col)


func _draw_clipped_patch(patch: PackedVector2Array, clip: PackedVector2Array, col: Color) -> void:
	var parts: Array[PackedVector2Array] = Geometry2D.intersect_polygons(patch, clip)
	for part: PackedVector2Array in parts:
		if part.size() >= 3:
			draw_colored_polygon(part, col)


## Professor's small round glasses (drawn in every state, over open or closed eyes).
func _draw_signature_glasses(
	hc: Vector2,
	rx: float,
	eye_dx: float,
	eye_y: float,
	eye_r: float,
	outline: Color,
	lw: float
) -> void:
	var rim_r: float = eye_r * 1.62
	var rim_w: float = maxf(lw * 0.72, 1.1)
	var lens_col: Color = Color(1.0, 1.0, 1.0, 0.16)
	var glint_col: Color = Color(1.0, 1.0, 1.0, 0.55)
	for side: float in [-1.0, 1.0]:
		var lc: Vector2 = Vector2(hc.x + side * eye_dx, eye_y)
		draw_circle(lc, rim_r, lens_col)
		draw_arc(lc, rim_r, 0.0, TAU, 20, outline, rim_w, true)
		draw_arc(lc, rim_r * 0.66, PI * 1.10, PI * 1.45, 5, glint_col, maxf(rim_w * 0.8, 1.0), true)
		# Temple arm back toward the side of the head.
		draw_line(
			Vector2(lc.x + side * rim_r, lc.y - rim_r * 0.25),
			Vector2(hc.x + side * rx * 0.97, lc.y - rim_r * 0.55),
			outline,
			rim_w,
			true
		)
	var bridge: PackedVector2Array = PackedVector2Array()
	var gap_half: float = maxf(eye_dx - rim_r, 0.5)
	_append_ellipse_arc(
		bridge,
		Vector2(hc.x, eye_y - rim_r * 0.15),
		gap_half,
		rim_r * 0.35,
		PI,
		TAU,
		6
	)
	draw_polyline(bridge, outline, rim_w, true)


## Small head accessories: daisy behind the ear, tiny crown, sakura petal. They stay
## below the number badge (the badge sits above the ear tips).
func _draw_signature_head_accessory(
	accessory: StringName,
	hc: Vector2,
	rx: float,
	ry: float,
	outline: Color,
	lw: float,
	t_l_outer: float,
	t_r_outer: float
) -> void:
	var a_lw: float = maxf(lw * 0.62, 1.0)
	if accessory == SignatureCatsScript.ACCESSORY_DAISY:
		var dc: Vector2 = _ellipse_pt(hc, rx, ry, t_r_outer) + Vector2(-rx * 0.06, ry * 0.02)
		var pr: float = clampf(rx * 0.085, 1.6, 6.0)
		var petal_col: Color = _apply_night_accent_tint(Color("#FFFDF6"))
		var center_col: Color = _apply_night_accent_tint(Color("#F5C342"))
		var petal_centres: Array[Vector2] = []
		for i: int in range(7):
			var ang: float = float(i) * TAU / 7.0 - PI * 0.5
			petal_centres.append(dc + Vector2(cos(ang), sin(ang)) * pr * 1.05)
		for pc: Vector2 in petal_centres:
			draw_circle(pc, pr * 0.62 + a_lw, outline)
		for pc: Vector2 in petal_centres:
			draw_circle(pc, pr * 0.62, petal_col)
		draw_circle(dc, pr * 0.62, center_col)
		draw_arc(dc, pr * 0.62, 0.0, TAU, 12, outline, maxf(a_lw * 0.8, 0.9), true)
	elif accessory == SignatureCatsScript.ACCESSORY_CROWN:
		var base: Vector2 = hc + Vector2(0.0, -ry * 0.90)
		var w: float = rx * 0.50
		var h: float = ry * 0.36
		var pts: PackedVector2Array = PackedVector2Array([
			Vector2(-w * 0.5, 0.0),
			Vector2(-w * 0.5, -h),
			Vector2(-w * 0.25, -h * 0.48),
			Vector2(0.0, -h * 1.08),
			Vector2(w * 0.25, -h * 0.48),
			Vector2(w * 0.5, -h),
			Vector2(w * 0.5, 0.0),
		])
		var tilt: float = -0.12
		for i: int in range(pts.size()):
			pts[i] = base + pts[i].rotated(tilt)
		var gold: Color = _apply_night_accent_tint(Color("#F2C14E"))
		var jewel: Color = _apply_night_accent_tint(Color("#E66F93"))
		draw_colored_polygon(pts, gold)
		draw_polyline(_close_polyline(pts), outline, a_lw, true)
		var jewel_r: float = maxf(w * 0.07, 0.9)
		for tip_i: int in [1, 3, 5]:
			draw_circle(pts[tip_i], jewel_r, jewel)
		draw_circle(base + Vector2(0.0, -h * 0.30).rotated(tilt), jewel_r * 1.2, jewel)
	elif accessory == SignatureCatsScript.ACCESSORY_PETAL:
		var pc: Vector2 = _ellipse_pt(hc, rx, ry, t_l_outer) + Vector2(rx * 0.16, ry * 0.10)
		var prx: float = clampf(rx * 0.13, 2.0, 7.5)
		var pry: float = prx * 0.62
		var petal_col: Color = _apply_night_accent_tint(Color("#F7B6C8"))
		var petal_pts: PackedVector2Array = _ellipse_points(Vector2.ZERO, prx, pry, 14)
		for i: int in range(petal_pts.size()):
			petal_pts[i] = pc + petal_pts[i].rotated(-0.55)
		draw_colored_polygon(petal_pts, petal_col)
		draw_polyline(_close_polyline(petal_pts), outline, a_lw, true)
		# Little notch line at the petal tip and a lighter vein.
		var tip: Vector2 = pc + Vector2(prx, 0.0).rotated(-0.55)
		draw_line(tip, pc + Vector2(prx * 0.55, 0.0).rotated(-0.55), outline, maxf(a_lw * 0.8, 0.9), true)
		draw_circle(pc + Vector2(-prx * 0.15, -pry * 0.15).rotated(-0.55), pry * 0.32, petal_col.lightened(0.30))
	elif accessory == CatCatalogScript.ACCESSORY_MOON:
		var mc: Vector2 = hc + Vector2(0.0, -ry * 0.62)
		var mr: float = clampf(rx * 0.16, 2.2, 8.5)
		var moon_col: Color = _apply_night_accent_tint(Color("#FFE294"))
		draw_circle(mc, mr + a_lw * 0.7, outline)
		draw_circle(mc, mr, moon_col)
		var cut_col: Color = _fur_color()
		draw_circle(mc + Vector2(mr * 0.42, -mr * 0.16), mr * 0.80, cut_col)
	elif accessory == CatCatalogScript.ACCESSORY_STAR:
		var sc: Vector2 = _ellipse_pt(hc, rx, ry, t_r_outer) + Vector2(-rx * 0.10, ry * 0.04)
		var sr: float = clampf(rx * 0.20, 2.6, 10.0)
		var star_col: Color = _apply_night_accent_tint(Color("#FFE89C"))
		_draw_four_point_star(sc, sr + a_lw * 1.1, outline)
		_draw_four_point_star(sc, sr, star_col)


## Small pastel bow tie under the chin (used by Tuxedo / Princess album cats).
func _draw_signature_bow(
	cx: float,
	top_y: float,
	s: float,
	body_scale: float,
	outline: Color,
	lw: float,
	curl_t: float
) -> void:
	var neck_c: Vector2 = Vector2(
		cx - s * 0.015 * body_scale * curl_t,
		top_y + s * lerpf(0.765, 0.790, curl_t)
	)
	var wing_w: float = s * 0.075 * body_scale
	var wing_h: float = s * 0.042 * body_scale
	var bow_col: Color = _apply_night_accent_tint(Color("#F288A4"))
	var a_lw: float = maxf(lw * 0.65, 1.0)
	for side: float in [-1.0, 1.0]:
		var pts: PackedVector2Array = PackedVector2Array([
			neck_c,
			neck_c + Vector2(side * wing_w, -wing_h),
			neck_c + Vector2(side * wing_w * 0.88, wing_h),
		])
		draw_colored_polygon(pts, bow_col)
		draw_polyline(_close_polyline(pts), outline, a_lw, true)
	var knot_r: float = maxf(s * 0.022 * body_scale, 2.0)
	draw_circle(neck_c, knot_r + a_lw * 0.6, outline)
	draw_circle(neck_c, knot_r, bow_col.lightened(0.18))


func _draw_four_point_star(center: Vector2, r: float, col: Color) -> void:
	var inner: float = r * 0.34
	var pts: PackedVector2Array = PackedVector2Array([
		center + Vector2(0.0, -r),
		center + Vector2(inner, -inner),
		center + Vector2(r, 0.0),
		center + Vector2(inner, inner),
		center + Vector2(0.0, r),
		center + Vector2(-inner, inner),
		center + Vector2(-r, 0.0),
		center + Vector2(-inner, -inner),
	])
	draw_colored_polygon(pts, col)


## Day 20: clean flat silhouette for locked album portraits (preserves ear/tail shape without face/pattern spoilers).
func _draw_cat_silhouette(cx: float, top_y: float, ground_y: float, s: float, body_scale: float, lw: float) -> void:
	var night: bool = _is_night_mode()
	var base_text: Color = _outline_color()
	var fill: Color = Color(0.55, 0.50, 0.68, 0.42) if night else Color(base_text.r, base_text.g, base_text.b, 0.22)
	var edge: Color = Color(0.75, 0.70, 0.86, 0.48) if night else Color(base_text.r, base_text.g, base_text.b, 0.34)
	_draw_shadow(Vector2(cx, ground_y), s * 0.28 * body_scale, s * 0.055 * body_scale, edge)

	# Tail silhouette.
	var sig_tail: StringName = _sig_tail()
	if sig_tail == SignatureCatsScript.TAIL_BOBTAIL:
		var bob_c: Vector2 = Vector2(cx + s * 0.27 * body_scale, top_y + s * 0.76)
		draw_circle(bob_c, s * 0.070 * body_scale, fill)
	else:
		var t_thick: float = clampf(s * (0.088 if sig_tail == SignatureCatsScript.TAIL_FLUFFY else 0.068) * body_scale, 3.2, 10.0)
		var pts: PackedVector2Array = _sample_cubic_bezier(
			Vector2(cx + s * 0.21 * body_scale, top_y + s * 0.79),
			Vector2(cx + s * 0.37 * body_scale, top_y + s * 0.80),
			Vector2(cx + s * 0.38 * body_scale, top_y + s * 0.65),
			Vector2(cx + s * 0.31 * body_scale, top_y + s * 0.61),
			14
		)
		draw_polyline(pts, fill, t_thick, true)
		draw_circle(pts[pts.size() - 1], t_thick * 0.5, fill)

	# Body loaf silhouette.
	var body_c: Vector2 = Vector2(cx, top_y + s * 0.750)
	var body_pts: PackedVector2Array = _ellipse_points(body_c, s * 0.262 * body_scale, s * 0.158 * body_scale, 24)
	draw_colored_polygon(body_pts, fill)

	# Head + ears silhouette.
	var hc: Vector2 = Vector2(cx, top_y + s * 0.615)
	var rx: float = s * 0.238 * body_scale
	var ry: float = s * 0.180 * body_scale
	var t_l_outer: float = -2.62
	var t_l_inner: float = -1.94
	var t_r_inner: float = -1.20
	var t_r_outer: float = -0.52
	var left_tip: Vector2 = hc + Vector2(-rx * 0.78, -ry * 1.40)
	var right_tip: Vector2 = hc + Vector2(rx * 0.78, -ry * 1.40)
	if _sig_ears() == SignatureCatsScript.EARS_FOLDED:
		left_tip = _folded_ear_tip(hc, left_tip)
		right_tip = _folded_ear_tip(hc, right_tip)
	var head_pts: PackedVector2Array = PackedVector2Array()
	_append_ellipse_arc(head_pts, hc, rx, ry, t_l_inner, t_r_inner, 8)
	_append_rounded_tip(head_pts, _ellipse_pt(hc, rx, ry, t_r_inner), right_tip, _ellipse_pt(hc, rx, ry, t_r_outer))
	_append_ellipse_arc(head_pts, hc, rx, ry, t_r_outer, t_l_outer + TAU, 20)
	_append_rounded_tip(head_pts, _ellipse_pt(hc, rx, ry, t_l_outer), left_tip, _ellipse_pt(hc, rx, ry, t_l_inner))
	draw_colored_polygon(head_pts, fill)
	draw_polyline(_close_polyline(head_pts), edge, lw * 0.85, true)


## Day 20: soft warm golden halo behind a Golden Guest or Golden Fur cat.
func _draw_golden_aura_back(cx: float, top_y: float, s: float) -> void:
	var pulse: float = 0.5 + 0.5 * sin(_golden_time * 2.6) if not _should_reduce_motion() else 0.5
	var center: Vector2 = Vector2(cx, top_y + s * 0.66)
	var outer_r: float = s * (0.43 + 0.03 * pulse)
	var inner_r: float = s * (0.31 + 0.02 * pulse)
	draw_circle(center, outer_r, Color(1.0, 0.85, 0.36, 0.14 + 0.06 * pulse))
	draw_circle(center, inner_r, Color(1.0, 0.90, 0.48, 0.22 + 0.08 * pulse))


## Day 20: subtle twinkling golden 4-point sparkles around the cat.
func _draw_golden_sparkles(cx: float, top_y: float, s: float) -> void:
	var static_mode: bool = _should_reduce_motion()
	var specs: Array[Vector4] = [
		Vector4(-0.34, 0.44, 0.068, 0.0),
		Vector4(0.35, 0.48, 0.058, 1.8),
		Vector4(-0.30, 0.80, 0.048, 3.2),
		Vector4(0.33, 0.78, 0.052, 4.7),
	]
	for sp: Vector4 in specs:
		var phase: float = 0.78 if static_mode else (0.38 + 0.62 * (0.5 + 0.5 * sin(_golden_time * 3.0 + sp.w)))
		var pos: Vector2 = Vector2(cx + s * sp.x, top_y + s * sp.y)
		var r: float = s * sp.z * (0.85 + 0.25 * phase)
		var col: Color = Color(1.0, 0.92, 0.52, 0.85 * phase)
		_draw_four_point_star(pos, r, col)


## Kardan's red scarf around the neck, with one knitted end hanging down.
func _draw_signature_scarf(
	cx: float,
	top_y: float,
	s: float,
	body_scale: float,
	outline: Color,
	lw: float,
	curl_t: float
) -> void:
	var red: Color = _apply_night_accent_tint(Color("#D9574F"))
	var stripe: Color = _apply_night_accent_tint(Color("#F6E6CC"))
	var neck_c: Vector2 = Vector2(
		cx - s * 0.015 * body_scale * curl_t,
		top_y + s * lerpf(0.790, 0.815, curl_t)
	)
	var band_rx: float = s * 0.165 * body_scale
	var band_ry: float = s * 0.042 * body_scale
	var band_w: float = maxf(s * 0.048 * body_scale, 3.0)
	var band: PackedVector2Array = PackedVector2Array()
	_append_ellipse_arc(band, neck_c - Vector2(0.0, band_ry), band_rx, band_ry, 0.10 * PI, 0.90 * PI, 14)
	draw_polyline(band, outline, band_w + lw * 2.0, true)
	draw_circle(band[0], (band_w + lw * 2.0) * 0.5, outline)
	draw_circle(band[band.size() - 1], (band_w + lw * 2.0) * 0.5, outline)
	draw_polyline(band, red, band_w, true)
	draw_circle(band[0], band_w * 0.5, red)
	draw_circle(band[band.size() - 1], band_w * 0.5, red)

	# Hanging end on the cat's left (viewer's right), tilted slightly outward.
	var knot: Vector2 = _ellipse_pt(neck_c - Vector2(0.0, band_ry), band_rx, band_ry, 0.30 * PI)
	var ew: float = band_w * 0.95
	var drop: float = s * 0.085 * body_scale * (1.0 - 0.35 * curl_t)
	var lean: float = s * 0.018
	var end_pts: PackedVector2Array = PackedVector2Array([
		knot + Vector2(-ew * 0.5, 0.0),
		knot + Vector2(ew * 0.5, 0.0),
		knot + Vector2(ew * 0.5 + lean, drop),
		knot + Vector2(-ew * 0.5 + lean, drop),
	])
	draw_colored_polygon(end_pts, red)
	var s_w: float = maxf(lw * 0.7, 1.0)
	for frac: float in [0.40, 0.72]:
		var a: Vector2 = end_pts[0].lerp(end_pts[3], frac)
		var b: Vector2 = end_pts[1].lerp(end_pts[2], frac)
		draw_line(a, b, stripe, s_w, true)
	draw_polyline(_close_polyline(end_pts), outline, maxf(lw * 0.8, 1.0), true)
	# Tiny fringe.
	for i: int in range(3):
		var f0: Vector2 = end_pts[3].lerp(end_pts[2], 0.2 + 0.3 * float(i))
		draw_line(f0, f0 + Vector2(lean * 0.2, s * 0.018), outline, maxf(lw * 0.55, 0.9), true)


func _draw_closing_eyes(
	hc: Vector2,
	eye_dx: float,
	eye_y: float,
	eye_r: float,
	eye_close: float,
	outline: Color,
	lw: float
) -> void:
	var u: float = clampf((eye_close - 0.05) / 0.83, 0.0, 1.0)
	if u < 0.65:
		var p: float = u / 0.65
		var glint_col: Color = _badge_fill_color()
		var erx: float = eye_r * lerpf(1.0, 1.15, p)
		var ery: float = maxf(eye_r * lerpf(1.0, 0.22, p), 0.75)
		for side: float in [-1.0, 1.0]:
			var ec: Vector2 = Vector2(hc.x + side * eye_dx, eye_y + eye_r * 0.18 * p)
			draw_colored_polygon(_ellipse_points(ec, erx, ery, 14), outline)
			if p < 0.72:
				var glint_r: float = maxf(eye_r * 0.28 * (1.0 - p / 0.72), 0.6)
				draw_circle(ec + Vector2(-erx * 0.24, -ery * 0.24), glint_r, glint_col)
			# Soft drooping eyelid line across the top of the eye.
			var lid_pts: PackedVector2Array = PackedVector2Array()
			var lid_y: float = ec.y - ery * lerpf(0.85, 0.25, p)
			var lid_curve: float = eye_r * lerpf(-0.22, 0.24, p)
			lid_pts.append(Vector2(ec.x - erx * 1.12, lid_y))
			lid_pts.append(Vector2(ec.x, lid_y + lid_curve))
			lid_pts.append(Vector2(ec.x + erx * 1.12, lid_y))
			draw_polyline(lid_pts, outline, lw * 0.92, true)
	else:
		var q: float = (u - 0.65) / 0.35
		for side: float in [-1.0, 1.0]:
			var ec: Vector2 = Vector2(hc.x + side * eye_dx, eye_y + lerpf(eye_r * 0.10, -eye_r * 0.15, q))
			var arc_ry: float = eye_r * lerpf(0.28, 0.95, q)
			var arc_pts: PackedVector2Array = PackedVector2Array()
			_append_ellipse_arc(arc_pts, ec, eye_r * 1.25, arc_ry, 0.25, PI - 0.25, 10)
			draw_polyline(arc_pts, outline, lw * 0.95, true)


func _badge_label() -> String:
	if not badge_text.is_empty():
		return badge_text
	if cat == null:
		return ""
	if cat.kind == CatDataScript.Kind.MYSTERY:
		if state == State.SLEEPING and revealed_number > 0:
			return str(revealed_number)
		return "?"
	return str(cat.number)


func _needs_cat_view_pose_redraw() -> bool:
	if not _sprite_active():
		return true
	if cat == null:
		return false
	if cat.kind == CatDataScript.Kind.TWIN and pair_color.a > 0.01:
		return true
	if signature_room >= 0 or not custom_look.is_empty():
		return _sig_accessory() != SignatureCatsScript.ACCESSORY_NONE
	return false


## Returns pre-calculated badge layout data in this CatView's local coordinates so BoardView can
## batch all cat badge discs (1-3 draw calls) and all digits (1 draw call) across the entire board.
func compute_badge_draw_data() -> Dictionary:
	if cat == null or not show_badge or silhouette:
		return {}
	var s: float = minf(size.x, size.y)
	if s < 8.0:
		return {}
	var cx: float = size.x * 0.5
	var top_y: float = (size.y - s) * 0.5
	var badge_r: float = clampf(s * 0.16, 11.2, 20.5)
	if AppSettingsScript.is_large_text():
		badge_r = clampf(badge_r * 1.12, 12.5, 23.0)
	var badge_c: Vector2 = Vector2(cx, top_y + maxf(s * 0.195, badge_r + 3.0))
	var label: String = _badge_label()
	var font: Font = AppSettingsScript.dyslexia_variation() if AppSettingsScript.is_dyslexia_font() else UiTokens.font(&"display")
	var is_pill: bool = label.length() > 1
	var fill: Color = _badge_fill_color()
	if cat.kind == CatDataScript.Kind.MYSTERY and label == "?":
		fill = fill.lerp(Color("#DDD0F7"), 0.35)
	var badge_kind: String = "cream"
	if cat.kind == CatDataScript.Kind.MYSTERY and label == "?":
		badge_kind = "mystery"
	if badge_warn:
		fill = Color("#FFC07A")
		badge_kind = "orange"
	var font_size: int = maxi(int(round(badge_r * 1.40)), 12)
	var text_size: Vector2 = Vector2.ZERO
	var pill_h: float = badge_r * 2.0
	var pill_w: float = pill_h
	var pill_rect: Rect2 = Rect2()
	if is_pill:
		var scale_factor: float = 1.06 if label.length() <= 3 else 0.94
		font_size = maxi(int(round(badge_r * scale_factor)), 10)
		var pad_x: float = maxf(badge_r * 0.56, 6.0)
		var max_pill_w: float = maxf(size.x - 6.0, pill_h)
		if font != null:
			text_size = font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size)
			while font_size > 9 and text_size.x + pad_x * 2.0 > max_pill_w:
				font_size -= 1
				text_size = font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size)
			pill_w = clampf(maxf(pill_h, text_size.x + pad_x * 2.0), pill_h, max_pill_w)
		else:
			pill_w = minf(pill_h * 1.55, max_pill_w)
		pill_rect = Rect2(
			Vector2(badge_c.x - pill_w * 0.5, badge_c.y - pill_h * 0.5),
			Vector2(pill_w, pill_h)
		)
	elif font != null:
		text_size = font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size)
	var ascent: float = font.get_ascent(font_size) if font != null else 0.0
	var descent: float = font.get_descent(font_size) if font != null else 0.0
	var text_pos: Vector2 = Vector2(
		badge_c.x - text_size.x * 0.5,
		badge_c.y + (ascent - descent) * 0.44
	)
	return {
		"s": s,
		"cx": cx,
		"top_y": top_y,
		"lw": clampf(s * 0.028, 1.5, 3.0),
		"badge_r": badge_r,
		"badge_c": badge_c,
		"badge_kind": badge_kind,
		"badge_half_w": pill_w * 0.5,
		"is_pill": is_pill,
		"pill_rect": pill_rect,
		"fill": fill,
		"label": label,
		"font": font,
		"font_size": font_size,
		"text_pos": text_pos,
		"outline": _outline_color(),
	}


func draw_kind_badge_to(ci: CanvasItem, offset: Vector2, data: Dictionary) -> void:
	if ci == null or cat == null or cat.kind == CatDataScript.Kind.NORMAL or cat.kind == CatDataScript.Kind.MYSTERY:
		return
	var s: float = float(data["s"])
	var cx: float = float(data["cx"]) + offset.x
	var top_y: float = float(data["top_y"]) + offset.y
	var badge_half_w: float = float(data["badge_half_w"])
	var outline: Color = data["outline"] as Color
	var lw: float = float(data["lw"])
	var badge_r: float = clampf(s * 0.16, 11.2, 20.5)
	var mini_r: float = clampf(s * 0.10, 7.0, 12.8)
	var badge_y: float = top_y + maxf(s * 0.195, badge_r + 3.0)
	var gap: float = maxf(s * 0.024, 1.5)
	var mini_x: float = cx - badge_half_w - mini_r - gap
	mini_x = maxf(mini_x, offset.x + mini_r + 3.0)
	var c: Vector2 = Vector2(mini_x, badge_y)

	var fill: Color = _badge_fill_color()
	ci.draw_circle(c + Vector2(0.0, 1.0), mini_r, Color(outline.r, outline.g, outline.b, 0.16))
	ci.draw_circle(c, mini_r, fill)
	var has_pair_ring: bool = (
		pair_color.a > 0.01
		and (cat.kind == CatDataScript.Kind.KITTEN or cat.kind == CatDataScript.Kind.MOTHER)
	)
	if has_pair_ring:
		var ring_col: Color = _pair_draw_color()
		ci.draw_arc(c, mini_r, 0.0, TAU, 24, outline, maxf(lw * 1.10, 2.0), true)
		ci.draw_arc(c, mini_r - maxf(lw * 0.24, 0.45), 0.0, TAU, 24, ring_col, maxf(lw * 1.02, 1.8), true)
	else:
		ci.draw_arc(c, mini_r, 0.0, TAU, 24, outline, maxf(lw * 0.8, 1.3), true)

	var icon_r: float = mini_r * 0.54
	var icon_lw: float = maxf(lw * 0.85, 1.4)
	match cat.kind:
		CatDataScript.Kind.BOX:
			var sq_half: float = icon_r * 0.82
			var sq: Rect2 = Rect2(c - Vector2(sq_half, sq_half), Vector2(sq_half * 2.0, sq_half * 2.0))
			ci.draw_rect(sq, outline, false, icon_lw, true)
		CatDataScript.Kind.LONG:
			var lx: float = c.x - icon_r * 1.05
			var rx_p: float = c.x + icon_r * 1.05
			var head: float = icon_r * 0.55
			ci.draw_line(Vector2(lx, c.y), Vector2(rx_p, c.y), outline, icon_lw, true)
			ci.draw_polyline(PackedVector2Array([
				Vector2(lx + head, c.y - head * 0.75),
				Vector2(lx, c.y),
				Vector2(lx + head, c.y + head * 0.75),
			]), outline, icon_lw, true)
			ci.draw_polyline(PackedVector2Array([
				Vector2(rx_p - head, c.y - head * 0.75),
				Vector2(rx_p, c.y),
				Vector2(rx_p - head, c.y + head * 0.75),
			]), outline, icon_lw, true)
		CatDataScript.Kind.GRUMPY:
			var bolt: PackedVector2Array = PackedVector2Array([
				c + Vector2(icon_r * 0.25, -icon_r * 1.05),
				c + Vector2(-icon_r * 0.55, icon_r * 0.08),
				c + Vector2(icon_r * 0.12, icon_r * 0.08),
				c + Vector2(-icon_r * 0.25, icon_r * 1.05),
			])
			ci.draw_polyline(bolt, outline, icon_lw, true)
		CatDataScript.Kind.SOCIAL:
			var pts: PackedVector2Array = PackedVector2Array()
			var r_h: float = icon_r * 1.05
			for i: int in range(16):
				var t: float = float(i) / 16.0 * TAU
				var hx: float = 16.0 * pow(sin(t), 3.0)
				var hy: float = -(13.0 * cos(t) - 5.0 * cos(2.0 * t) - 2.0 * cos(3.0 * t) - cos(4.0 * t))
				pts.append(c + Vector2(hx, hy) * (r_h / 16.0))
			ci.draw_colored_polygon(pts, Color("#E4788A"))
		CatDataScript.Kind.TWIN:
			var tr_r: float = icon_r * 0.56
			ci.draw_arc(c + Vector2(-tr_r * 0.7, 0.0), tr_r, 0.0, TAU, 16, outline, icon_lw, true)
			ci.draw_arc(c + Vector2(tr_r * 0.7, 0.0), tr_r, 0.0, TAU, 16, outline, icon_lw, true)
		CatDataScript.Kind.KITTEN, CatDataScript.Kind.MOTHER:
			var paw_col: Color = _pair_draw_color().darkened(0.08) if pair_color.a > 0.01 else outline
			var paw_scale: float = 0.92 if cat.kind == CatDataScript.Kind.KITTEN else 1.08
			var pr: float = icon_r * paw_scale
			ci.draw_circle(c + Vector2(0.0, pr * 0.35), pr * 0.44, paw_col)
			ci.draw_circle(c + Vector2(-pr * 0.55, -pr * 0.25), pr * 0.24, paw_col)
			ci.draw_circle(c + Vector2(0.0, -pr * 0.52), pr * 0.24, paw_col)
			ci.draw_circle(c + Vector2(pr * 0.55, -pr * 0.25), pr * 0.24, paw_col)
		CatDataScript.Kind.WINDOW:
			ci.draw_circle(c, icon_r * 0.38, outline)
			for i: int in range(8):
				var ang: float = float(i) * (TAU / 8.0)
				var dir: Vector2 = Vector2(cos(ang), sin(ang))
				ci.draw_line(c + dir * (icon_r * 0.66), c + dir * (icon_r * 1.08), outline, maxf(icon_lw * 0.72, 1.1), true)
		CatDataScript.Kind.SLEEPY:
			ci.draw_circle(c, icon_r * 0.86, outline)
			ci.draw_circle(c + Vector2(icon_r * 0.40, -icon_r * 0.14), icon_r * 0.72, fill)
		CatDataScript.Kind.MIRROR:
			ci.draw_line(c + Vector2(0.0, -icon_r), c + Vector2(0.0, icon_r), outline, icon_lw, true)
			ci.draw_colored_polygon(PackedVector2Array([
				c + Vector2(-icon_r * 0.28, -icon_r * 0.55),
				c + Vector2(-icon_r * 0.95, 0.0),
				c + Vector2(-icon_r * 0.28, icon_r * 0.55),
			]), outline)
			ci.draw_colored_polygon(PackedVector2Array([
				c + Vector2(icon_r * 0.28, -icon_r * 0.55),
				c + Vector2(icon_r * 0.95, 0.0),
				c + Vector2(icon_r * 0.28, icon_r * 0.55),
			]), outline)


func _draw_badge(
	cx: float,
	top_y: float,
	s: float,
	outline: Color,
	lw: float
) -> float:
	var badge_r: float = clampf(s * 0.16, 11.2, 20.5)
	if AppSettingsScript.is_large_text():
		badge_r = clampf(badge_r * 1.12, 12.5, 23.0)
	var badge_c: Vector2 = Vector2(cx, top_y + maxf(s * 0.195, badge_r + 3.0))
	var label: String = _badge_label()
	var use_dyslexia: bool = AppSettingsScript.is_dyslexia_font()
	var font: Font = AppSettingsScript.dyslexia_variation() if use_dyslexia else UiTokens.font(&"display")
	var is_pill: bool = label.length() > 1

	var fill: Color = _badge_fill_color()
	if cat.kind == CatDataScript.Kind.MYSTERY and label == "?":
		# Subtle lavender tint on the badge for mystery cats while it still shows "?".
		fill = fill.lerp(Color("#DDD0F7"), 0.35)
	var badge_kind: String = "cream"
	if cat.kind == CatDataScript.Kind.MYSTERY and label == "?":
		badge_kind = "mystery"
	if badge_warn:
		# Design 3.5: right area but wrong shape / kind rule broken -> orange badge (text stays dark).
		fill = Color("#FFC07A")
		badge_kind = "orange"

	var font_size: int = maxi(int(round(badge_r * 1.40)), 12)
	var text_size: Vector2 = Vector2.ZERO
	var pill_h: float = badge_r * 2.0
	var pill_w: float = pill_h

	if is_pill:
		var scale_factor: float = 1.06 if label.length() <= 3 else 0.94
		font_size = maxi(int(round(badge_r * scale_factor)), 10)
		var pad_x: float = maxf(badge_r * 0.56, 6.0)
		var max_pill_w: float = maxf(size.x - 6.0, pill_h)
		if font != null:
			text_size = font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size)
			while font_size > 9 and text_size.x + pad_x * 2.0 > max_pill_w:
				font_size -= 1
				text_size = font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size)
			pill_w = clampf(maxf(pill_h, text_size.x + pad_x * 2.0), pill_h, max_pill_w)
		else:
			pill_w = minf(pill_h * 1.55, max_pill_w)

		var pill_rect: Rect2 = Rect2(
			Vector2(badge_c.x - pill_w * 0.5, badge_c.y - pill_h * 0.5),
			Vector2(pill_w, pill_h)
		)
		# Painted pack badge first; the code-drawn pill is the fallback.
		if not BoardDecor.draw_badge_pill(self, badge_kind, pill_rect):
			var shadow_offset: Vector2 = Vector2(0.0, maxf(s * 0.014, 1.0))
			var shadow_rect: Rect2 = Rect2(pill_rect.position + shadow_offset, pill_rect.size)
			var shadow_pts: PackedVector2Array = _pill_points(shadow_rect, badge_r)
			draw_colored_polygon(shadow_pts, Color(outline.r, outline.g, outline.b, 0.18))
			var pill_pts: PackedVector2Array = _pill_points(pill_rect, badge_r)
			draw_colored_polygon(pill_pts, fill)
			draw_polyline(_close_polyline(pill_pts), outline, lw, true)
	else:
		if font != null:
			text_size = font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size)
		# Painted pack badge first; the code-drawn disc is the fallback.
		if not BoardDecor.draw_badge_disc(self, badge_kind, badge_c, badge_r):
			# Soft drop shadow under badge for separation over any blanket.
			draw_circle(
				badge_c + Vector2(0.0, maxf(s * 0.014, 1.0)),
				badge_r,
				Color(outline.r, outline.g, outline.b, 0.18)
			)
			draw_circle(badge_c, badge_r, fill)
			draw_arc(badge_c, badge_r, 0.0, TAU, 32, outline, lw, true)

	if font != null and not label.is_empty():
		var ascent: float = font.get_ascent(font_size)
		var descent: float = font.get_descent(font_size)
		var text_pos: Vector2 = Vector2(
			badge_c.x - text_size.x * 0.5,
			badge_c.y + (ascent - descent) * 0.44
		)
		if use_dyslexia:
			draw_string_outline(font, text_pos, label, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size, 1, outline)
		draw_string(font, text_pos, label, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size, outline)

	return pill_w * 0.5


func _draw_kind_badge(
	cx: float,
	top_y: float,
	s: float,
	badge_half_w: float,
	outline: Color,
	lw: float
) -> void:
	if cat.kind == CatDataScript.Kind.NORMAL or cat.kind == CatDataScript.Kind.MYSTERY:
		return

	var badge_r: float = clampf(s * 0.16, 11.2, 20.5)
	var mini_r: float = clampf(s * 0.10, 7.0, 12.8)
	var badge_y: float = top_y + maxf(s * 0.195, badge_r + 3.0)
	var gap: float = maxf(s * 0.024, 1.5)
	var mini_x: float = cx - badge_half_w - mini_r - gap
	mini_x = maxf(mini_x, mini_r + 3.0)
	var c: Vector2 = Vector2(mini_x, badge_y)

	var fill: Color = _badge_fill_color()
	draw_circle(c + Vector2(0.0, 1.0), mini_r, Color(outline.r, outline.g, outline.b, 0.16))
	draw_circle(c, mini_r, fill)
	var has_pair_ring: bool = (
		pair_color.a > 0.01
		and (cat.kind == CatDataScript.Kind.KITTEN or cat.kind == CatDataScript.Kind.MOTHER)
	)
	if has_pair_ring:
		var ring_col: Color = _pair_draw_color()
		draw_arc(c, mini_r, 0.0, TAU, 24, outline, maxf(lw * 1.10, 2.0), true)
		draw_arc(c, mini_r - maxf(lw * 0.24, 0.45), 0.0, TAU, 24, ring_col, maxf(lw * 1.02, 1.8), true)
	else:
		draw_arc(c, mini_r, 0.0, TAU, 24, outline, maxf(lw * 0.8, 1.3), true)

	var icon_r: float = mini_r * 0.54
	var icon_lw: float = maxf(lw * 0.85, 1.4)

	match cat.kind:
		CatDataScript.Kind.BOX:
			var sq_half: float = icon_r * 0.82
			var sq: Rect2 = Rect2(c - Vector2(sq_half, sq_half), Vector2(sq_half * 2.0, sq_half * 2.0))
			draw_rect(sq, outline, false, icon_lw, true)
		CatDataScript.Kind.LONG:
			var lx: float = c.x - icon_r * 1.05
			var rx_p: float = c.x + icon_r * 1.05
			var head: float = icon_r * 0.55
			draw_line(Vector2(lx, c.y), Vector2(rx_p, c.y), outline, icon_lw, true)
			draw_polyline(PackedVector2Array([
				Vector2(lx + head, c.y - head * 0.75),
				Vector2(lx, c.y),
				Vector2(lx + head, c.y + head * 0.75),
			]), outline, icon_lw, true)
			draw_polyline(PackedVector2Array([
				Vector2(rx_p - head, c.y - head * 0.75),
				Vector2(rx_p, c.y),
				Vector2(rx_p - head, c.y + head * 0.75),
			]), outline, icon_lw, true)
		CatDataScript.Kind.GRUMPY:
			# Crisp lightning bolt.
			var bolt: PackedVector2Array = PackedVector2Array([
				c + Vector2(icon_r * 0.25, -icon_r * 1.05),
				c + Vector2(-icon_r * 0.55, icon_r * 0.08),
				c + Vector2(icon_r * 0.12, icon_r * 0.08),
				c + Vector2(-icon_r * 0.25, icon_r * 1.05),
			])
			draw_polyline(bolt, outline, icon_lw, true)
		CatDataScript.Kind.SOCIAL:
			_draw_heart_icon(c, icon_r * 1.05, Color("#E4788A"))
		CatDataScript.Kind.TWIN:
			var tr_r: float = icon_r * 0.56
			draw_arc(c + Vector2(-tr_r * 0.7, 0.0), tr_r, 0.0, TAU, 16, outline, icon_lw, true)
			draw_arc(c + Vector2(tr_r * 0.7, 0.0), tr_r, 0.0, TAU, 16, outline, icon_lw, true)
		CatDataScript.Kind.KITTEN, CatDataScript.Kind.MOTHER:
			# Matching paw print accent for kitten & mother (tinted pair_color when paired).
			var paw_col: Color = _pair_draw_color().darkened(0.08) if pair_color.a > 0.01 else outline
			var paw_scale: float = 0.92 if cat.kind == CatDataScript.Kind.KITTEN else 1.08
			var pr: float = icon_r * paw_scale
			draw_circle(c + Vector2(0.0, pr * 0.35), pr * 0.44, paw_col)
			draw_circle(c + Vector2(-pr * 0.55, -pr * 0.25), pr * 0.24, paw_col)
			draw_circle(c + Vector2(0.0, -pr * 0.52), pr * 0.24, paw_col)
			draw_circle(c + Vector2(pr * 0.55, -pr * 0.25), pr * 0.24, paw_col)
		CatDataScript.Kind.WINDOW:
			# Tiny sun with crisp separated rays.
			draw_circle(c, icon_r * 0.38, outline)
			for i: int in range(8):
				var ang: float = float(i) * (TAU / 8.0)
				var dir: Vector2 = Vector2(cos(ang), sin(ang))
				draw_line(c + dir * (icon_r * 0.66), c + dir * (icon_r * 1.08), outline, maxf(icon_lw * 0.72, 1.1), true)
		CatDataScript.Kind.SLEEPY:
			# Crisp crescent moon drawn with circle + inner badge-fill cutout (no self-intersecting polygon).
			draw_circle(c, icon_r * 0.86, outline)
			draw_circle(c + Vector2(icon_r * 0.40, -icon_r * 0.14), icon_r * 0.72, fill)
		CatDataScript.Kind.MIRROR:
			draw_line(c + Vector2(0.0, -icon_r), c + Vector2(0.0, icon_r), outline, icon_lw, true)
			draw_colored_polygon(PackedVector2Array([
				c + Vector2(-icon_r * 0.28, -icon_r * 0.55),
				c + Vector2(-icon_r * 0.95, 0.0),
				c + Vector2(-icon_r * 0.28, icon_r * 0.55),
			]), outline)
			draw_colored_polygon(PackedVector2Array([
				c + Vector2(icon_r * 0.28, -icon_r * 0.55),
				c + Vector2(icon_r * 0.95, 0.0),
				c + Vector2(icon_r * 0.28, icon_r * 0.55),
			]), outline)


func _draw_sleep_z(cx: float, top_y: float, s: float, outline: Color) -> void:
	var font: Font = ThemeDB.fallback_font
	if font == null:
		return
	var z_size_1: int = maxi(int(round(s * 0.16)), 11)
	var z_size_2: int = maxi(int(round(s * 0.115)), 9)
	var halo_col: Color = _badge_fill_color()

	var p1: Vector2 = Vector2(cx + s * 0.22, top_y + s * 0.38)
	var p2: Vector2 = Vector2(cx + s * 0.33, top_y + s * 0.25)

	draw_string_outline(font, p1, "z", HORIZONTAL_ALIGNMENT_LEFT, -1.0, z_size_1, 4, halo_col)
	draw_string(font, p1, "z", HORIZONTAL_ALIGNMENT_LEFT, -1.0, z_size_1, outline)
	draw_string_outline(font, p2, "z", HORIZONTAL_ALIGNMENT_LEFT, -1.0, z_size_2, 3, halo_col)
	draw_string(font, p2, "z", HORIZONTAL_ALIGNMENT_LEFT, -1.0, z_size_2, outline)


func _draw_rising_zzz(cx: float, top_y: float, s: float, outline: Color) -> void:
	var font: Font = UiTokens.font(&"bold")
	if font == null:
		return
	var halo_base: Color = _badge_fill_color()
	# Fixed base font_size scaled via GPU transform avoids FreeType glyph-atlas thrashing across sizes 9..26!
	var base_font_size: int = clampi(int(round(s * 0.18)), 10, 22)
	var outline_px: int = clampi(int(round(float(base_font_size) * 0.24)), 2, 4)
	for item: _ZzzItem in _zzz_items:
		var u: float = clampf(item.age / maxf(item.lifetime, 0.01), 0.0, 1.0)
		var alpha: float = 1.0
		if u < 0.15:
			alpha = u / 0.15
		elif u > 0.62:
			alpha = 1.0 - smoothstep(0.62, 1.0, u)
		alpha = clampf(alpha, 0.0, 1.0)
		if alpha <= 0.01:
			continue

		var rise_u: float = 1.0 - pow(1.0 - u, 1.35)
		var sway: float = sin(u * TAU * item.sway_freq + item.sway_phase) * item.sway_amp_frac
		var px: float = cx + s * (item.start_x_frac + item.drift_x_frac * u + sway)
		var py: float = top_y + s * (item.start_y_frac - item.rise_y_frac * rise_u)
		var grow: float = lerpf(0.78, 1.15, u) * item.size_scale

		var halo_col: Color = Color(halo_base.r, halo_base.g, halo_base.b, alpha * 0.88)
		var text_col: Color = Color(outline.r, outline.g, outline.b, alpha * 0.95)
		draw_set_transform(Vector2(px, py), 0.0, Vector2(grow, grow))
		draw_string_outline(font, Vector2.ZERO, item.glyph, HORIZONTAL_ALIGNMENT_LEFT, -1.0, base_font_size, outline_px, halo_col)
		draw_string(font, Vector2.ZERO, item.glyph, HORIZONTAL_ALIGNMENT_LEFT, -1.0, base_font_size, text_col)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_heart_icon(center: Vector2, r: float, col: Color) -> void:
	var pts: PackedVector2Array = PackedVector2Array()
	var steps: int = 20
	for i: int in range(steps):
		var t: float = float(i) / float(steps) * TAU
		var hx: float = 16.0 * pow(sin(t), 3.0)
		var hy: float = -(13.0 * cos(t) - 5.0 * cos(2.0 * t) - 2.0 * cos(3.0 * t) - cos(4.0 * t))
		pts.append(center + Vector2(hx, hy) * (r / 16.0))
	draw_colored_polygon(pts, col)


func _draw_inner_ear(base_a: Vector2, tip: Vector2, base_b: Vector2, col: Color) -> void:
	var mid_base: Vector2 = (base_a + base_b) * 0.5
	var p_a: Vector2 = mid_base.lerp(base_a, 0.58).lerp(tip, 0.14)
	var p_b: Vector2 = mid_base.lerp(base_b, 0.58).lerp(tip, 0.14)
	var p_tip: Vector2 = mid_base.lerp(tip, 0.72)
	draw_colored_polygon(PackedVector2Array([p_a, p_tip, p_b]), col)


func _append_rounded_tip(
	target: PackedVector2Array,
	base_a: Vector2,
	tip: Vector2,
	base_b: Vector2
) -> void:
	target.append(base_a.lerp(tip, 0.82))
	target.append(tip.lerp((base_a + base_b) * 0.5, 0.08))
	target.append(base_b.lerp(tip, 0.82))


func _ellipse_pt(center: Vector2, rx: float, ry: float, angle: float) -> Vector2:
	return center + Vector2(cos(angle) * rx, sin(angle) * ry)


func _ellipse_points(center: Vector2, rx: float, ry: float, segments: int) -> PackedVector2Array:
	var pts: PackedVector2Array = PackedVector2Array()
	pts.resize(segments)
	for i: int in range(segments):
		var t: float = float(i) / float(segments) * TAU
		pts[i] = _ellipse_pt(center, rx, ry, t)
	return pts


func _append_ellipse_arc(
	target: PackedVector2Array,
	center: Vector2,
	rx: float,
	ry: float,
	start_angle: float,
	end_angle: float,
	segments: int
) -> void:
	for i: int in range(segments + 1):
		var frac: float = float(i) / float(segments)
		var ang: float = lerpf(start_angle, end_angle, frac)
		target.append(_ellipse_pt(center, rx, ry, ang))


func _close_polyline(pts: PackedVector2Array) -> PackedVector2Array:
	var closed: PackedVector2Array = pts.duplicate()
	if not closed.is_empty():
		closed.append(closed[0])
	return closed


func _sample_cubic_bezier(
	p0: Vector2,
	p1: Vector2,
	p2: Vector2,
	p3: Vector2,
	segments: int
) -> PackedVector2Array:
	var pts: PackedVector2Array = PackedVector2Array()
	pts.resize(segments + 1)
	for i: int in range(segments + 1):
		var t: float = float(i) / float(segments)
		var u: float = 1.0 - t
		pts[i] = (u * u * u) * p0 \
			+ (3.0 * u * u * t) * p1 \
			+ (3.0 * u * t * t) * p2 \
			+ (t * t * t) * p3
	return pts


func _pill_points(rect: Rect2, radius: float) -> PackedVector2Array:
	var r: float = minf(radius, minf(rect.size.x, rect.size.y) * 0.5)
	var pts: PackedVector2Array = PackedVector2Array()
	var segs: int = 12
	var right_c: Vector2 = Vector2(rect.end.x - r, rect.position.y + r)
	var left_c: Vector2 = Vector2(rect.position.x + r, rect.position.y + r)
	for i: int in range(segs + 1):
		var ang: float = lerpf(-PI * 0.5, PI * 0.5, float(i) / float(segs))
		pts.append(right_c + Vector2(cos(ang) * r, sin(ang) * r))
	for i: int in range(segs + 1):
		var ang: float = lerpf(PI * 0.5, PI * 1.5, float(i) / float(segs))
		pts.append(left_c + Vector2(cos(ang) * r, sin(ang) * r))
	return pts


func _rotate_point(pt: Vector2, pivot: Vector2, angle: float) -> Vector2:
	return pivot + (pt - pivot).rotated(angle)


func _scale_around_xform(pivot: Vector2, sc: Vector2) -> Transform2D:
	return Transform2D(
		Vector2(sc.x, 0.0),
		Vector2(0.0, sc.y),
		Vector2(pivot.x * (1.0 - sc.x), pivot.y * (1.0 - sc.y))
	)


func _rotate_around_xform(pivot: Vector2, angle: float) -> Transform2D:
	var c: float = cos(angle)
	var sn: float = sin(angle)
	var origin: Vector2 = Vector2(
		pivot.x - (pivot.x * c - pivot.y * sn),
		pivot.y - (pivot.x * sn + pivot.y * c)
	)
	return Transform2D(Vector2(c, sn), Vector2(-sn, c), origin)


func _ease_in_out_cubic(t: float) -> float:
	var x: float = clampf(t, 0.0, 1.0)
	if x < 0.5:
		return 4.0 * x * x * x
	return 1.0 - pow(-2.0 * x + 2.0, 3.0) * 0.5


func _ease_out_quad(t: float) -> float:
	var x: float = clampf(t, 0.0, 1.0)
	return 1.0 - (1.0 - x) * (1.0 - x)
