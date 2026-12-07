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
const ArtAssetsScript = preload("res://scripts/core/art_assets.gd")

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


var cat: CatDataScript = null
var state: State = State.WAITING
var badge_text: String = "":
	set(value):
		if badge_text != value:
			badge_text = value
			queue_redraw()

## Orange badge: the cat's own kind rule (shape, pair, neighbours, window) is not met yet.
var badge_warn: bool = false:
	set(value):
		if badge_warn != value:
			badge_warn = value
			queue_redraw()

## Mystery cat: > 0 shows this number instead of "?" while sleeping.
var revealed_number: int = 0:
	set(value):
		if revealed_number != value:
			revealed_number = value
			queue_redraw()

## Twin/kitten/mother/mirror group accent; alpha 0 = none.
var pair_color: Color = Color(0.0, 0.0, 0.0, 0.0):
	set(value):
		if pair_color != value:
			pair_color = value
			queue_redraw()

## Mirror cat: which side of the cat faces the board's middle (-1 left, +1 right, 0 unset).
var mirror_side: int = 0:
	set(value):
		var clamped: int = clampi(value, -1, 1)
		if mirror_side != clamped:
			mirror_side = clamped
			queue_redraw()

## Room index (0..23) for a signature cat look; -1 = regular board cat.
var signature_room: int = -1:
	set(value):
		if signature_room != value:
			signature_room = value
			queue_redraw()

## Day 20: arbitrary catalog look Dictionary (takes precedence over signature_room when non-empty).
## Optional 1-of-40 album cat id ("common_01", "rare_01", "legend_01", "secret_01"...)
var album_cat_id: String = "":
	set(value):
		if album_cat_id != value:
			album_cat_id = value
			queue_redraw()

var custom_look: Dictionary = {}:
	set(value):
		custom_look = value
		queue_redraw()

## Day 20: renders the cat as a soft muted silhouette (used for locked album portraits).
var silhouette: bool = false:
	set(value):
		if silhouette != value:
			silhouette = value
			_update_processing()
			queue_redraw()

## Day 20 (design 9.4): warm shimmering golden aura + sparkles (Golden Guest / Golden Fur).
var golden_aura: bool = false:
	set(value):
		if golden_aura != value:
			golden_aura = value
			_update_processing()
			queue_redraw()

## When false, omits the puzzle number and special-kind badges (used on portrait cards).
var show_badge: bool = true:
	set(value):
		if show_badge != value:
			show_badge = value
			queue_redraw()

var _draw_sig_look: Dictionary = {}
var _golden_time: float = 0.0

var _blink_timer: Timer = null
var _is_blinking: bool = false
var _reaction: _Reaction = _Reaction.NONE
var _reaction_amount: float = 0.0:
	set(value):
		if not is_equal_approx(_reaction_amount, value):
			_reaction_amount = value
			queue_redraw()
var _reaction_timer: Timer = null
var _reaction_tween: Tween = null
var _ear_flick_timer: Timer = null
var _ear_flick_tween: Tween = null
var _ear_flick_angle: float = 0.0:
	set(value):
		if not is_equal_approx(_ear_flick_angle, value):
			_ear_flick_angle = value
			queue_redraw()
var _ear_flick_side: int = 1
var _breath_tween: Tween = null
var _breath_scale: float = 1.0:
	set(value):
		if not is_equal_approx(_breath_scale, value):
			_breath_scale = value
			queue_redraw()
var _sleep_delay_tween: Tween = null
var _settle_tween: Tween = null
var _settle_scale: Vector2 = Vector2.ONE:
	set(value):
		if not _settle_scale.is_equal_approx(value):
			_settle_scale = value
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

var _rng: RandomNumberGenerator = RandomNumberGenerator.new()

## Night yawns: one-shot timer driven by the cat's own seeded rng (see _seed_yawn_rng).
var _yawn_timer: Timer = null
var _yawn_rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rng.randomize()
	_seed_yawn_rng()
	set_process(false)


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
	var dirty: bool = false

	if _curl_active:
		_curl_elapsed += delta
		var frac: float = clampf(_curl_elapsed / CURL_DURATION_SEC, 0.0, 1.0)
		_curl_progress = lerpf(_curl_from, 1.0, frac)
		dirty = true
		if _curl_elapsed >= CURL_DURATION_SEC:
			_finish_curl()

	if _stretch_active:
		_stretch_elapsed += delta
		_stretch_progress = clampf(_stretch_elapsed / WAKE_STRETCH_DURATION_SEC, 0.0, 1.0)
		dirty = true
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
		dirty = true

	if _needs_mystery_bob():
		_mystery_bob_time += delta
		dirty = true

	if _needs_golden_shimmer():
		_golden_time += delta
		dirty = true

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
		dirty = true

	if dirty:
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


func _kill_reaction_tween() -> void:
	if _reaction_tween != null and _reaction_tween.is_valid():
		_reaction_tween.kill()
	_reaction_tween = null


func _on_reaction_timeout() -> void:
	_reaction = _Reaction.NONE
	_reaction_amount = 0.0
	_reaction_tween = null
	queue_redraw()


func _on_theme_changed(_is_night: bool) -> void:
	_sync_night_yawn()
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
	var body_scale: float = 0.90 if cat.kind == CatDataScript.Kind.KITTEN else 1.0
	var ground_y: float = top_y + s * 0.89

	if silhouette:
		_draw_cat_silhouette(cx, top_y, s)
		_draw_sig_look = {}
		return

	if golden_aura:
		_draw_golden_aura_back(cx, top_y, s)

	var curl_t: float = _effective_curl()
	var stretch_amt: float = pow(maxf(sin(_stretch_progress * PI), 0.0), 0.85) if _stretch_active else 0.0
	var stretch_scale: Vector2 = Vector2(1.0 - 0.09 * stretch_amt, 1.0 + 0.13 * stretch_amt)
	var breath_s: float = _breath_scale if state == State.SLEEPING else 1.0
	var total_scale: Vector2 = Vector2(
		_settle_scale.x * stretch_scale.x * breath_s,
		_settle_scale.y * stretch_scale.y * (1.0 + (breath_s - 1.0) * 1.4)
	)
	var shake_rad: float = _shake_angle if _shake_active else 0.0
	var pivot: Vector2 = Vector2(cx, ground_y)
	var has_xform: bool = (not total_scale.is_equal_approx(Vector2.ONE)) or absf(shake_rad) > 0.001
	if has_xform:
		var xform: Transform2D = Transform2D(0.0, pivot) * Transform2D(shake_rad, Vector2.ZERO) * Transform2D().scaled(total_scale) * Transform2D(0.0, -pivot)
		draw_set_transform_matrix(xform)

	# Soft ground shadow beneath cat (omitted on framed album portraits).
	var is_portrait_card: bool = (not show_badge) and (not album_cat_id.is_empty() or signature_room >= 0) and state != State.SLEEPING
	if not is_portrait_card:
		var sh_col: Color = Color(0.06, 0.05, 0.12, 0.28) if _is_night_mode() else Color(outline.r, outline.g, outline.b, 0.14)
		_draw_shadow_ellipse(Vector2(cx, ground_y - s * 0.02), s * 0.31 * body_scale, s * 0.075 * body_scale, sh_col)

	var sprite_tex: Texture2D = _pick_cat_texture(curl_t)
	var sprite_rect: Rect2
	if is_portrait_card:
		var pad: float = s * 0.03
		sprite_rect = Rect2(Vector2(cx - s * 0.5 + pad, top_y + pad), Vector2(s - pad * 2.0, s - pad * 2.0))
	else:
		var cat_h: float = s * (0.76 if show_badge else 0.88) * body_scale
		var cat_w: float = s * (0.86 if cat.kind == CatDataScript.Kind.LONG else 0.82) * body_scale
		var cat_y: float = ground_y - cat_h + s * 0.03
		sprite_rect = Rect2(Vector2(cx - cat_w * 0.5, cat_y), Vector2(cat_w, cat_h))

	if sprite_tex != null:
		var mod: Color = _sprite_tint(is_portrait_card)
		var flip_h: bool = (mirror_side < 0)
		ArtAssetsScript.draw_contain(self, sprite_tex, sprite_rect, mod, flip_h)

	# Pair-colour ribbon dot for Twin / Kitten / Mother / Mirror groups.
	var pcol: Color = _pair_draw_color()
	if pcol.a > 0.05 and show_badge:
		var dot_c: Vector2 = Vector2(cx + s * 0.24, ground_y - s * 0.14)
		draw_circle(dot_c, maxf(s * 0.075, 4.5), outline)
		draw_circle(dot_c, maxf(s * 0.058, 3.2), pcol)

	if has_xform:
		draw_set_transform_matrix(Transform2D.IDENTITY)

	if golden_aura:
		_draw_golden_sparkles(cx, top_y, s)

	if show_badge:
		_draw_badge(cx, top_y, s, outline)

	if state == State.SLEEPING:
		_draw_rising_zzz(cx, top_y, s)

	_draw_sig_look = {}


func _pick_cat_texture(curl_t: float) -> Texture2D:
	var asleep_pose: bool = (state == State.SLEEPING) or (curl_t > 0.55)
	if not show_badge:
		if not album_cat_id.is_empty():
			if asleep_pose:
				return ArtAssetsScript.tabby("sleeping")
			var p: Texture2D = ArtAssetsScript.album_cat(album_cat_id)
			if p != null:
				return p
		if signature_room >= 0 and not asleep_pose:
			var sp: Texture2D = ArtAssetsScript.album_cat("rare_%02d" % (posmod(signature_room, 9) + 1))
			if sp != null:
				return sp

	if cat.kind == CatDataScript.Kind.MYSTERY:
		return ArtAssetsScript.special_cat("mystery_sleep" if asleep_pose else "mystery_awake")
	if cat.kind == CatDataScript.Kind.BOX:
		return ArtAssetsScript.special_cat("box_sleep" if asleep_pose else "box_awake")
	if cat.kind == CatDataScript.Kind.LONG:
		if asleep_pose:
			return ArtAssetsScript.tabby("sleeping")
		return ArtAssetsScript.special_cat("long_v" if size.y > size.x * 1.25 else "long_h")

	if asleep_pose:
		return ArtAssetsScript.tabby("sleeping")
	if state == State.RESTLESS:
		return ArtAssetsScript.tabby("uneasy")
	if _shake_active or badge_warn:
		return ArtAssetsScript.tabby("wrong_shape")
	if _reaction == _Reaction.YAWN or _reaction == _Reaction.LOOK_UP:
		return ArtAssetsScript.tabby("looking")
	if badge_text.contains("/"):
		return ArtAssetsScript.tabby("uncertain")
	return ArtAssetsScript.tabby("waiting")


func _sprite_tint(is_portrait_card: bool) -> Color:
	var mod: Color = Color.WHITE
	if golden_aura:
		mod = Color(1.06, 0.99, 0.80, 1.0)
	elif not is_portrait_card and cat.kind == CatDataScript.Kind.NORMAL:
		var fur: Color = _fur_color()
		mod = Color.WHITE.lerp(fur.lightened(0.28), 0.24)
	if _is_night_mode() and not is_portrait_card:
		mod = mod.lerp(Color(0.95, 0.91, 0.98, 1.0), 0.14)
	return mod


func _draw_cat_silhouette(cx: float, top_y: float, s: float) -> void:
	var locked_tex: Texture2D = ArtAssetsScript.album_cat("card_locked")
	if locked_tex != null:
		var pad: float = s * 0.03
		ArtAssetsScript.draw_contain(self, locked_tex, Rect2(Vector2(cx - s * 0.5 + pad, top_y + pad), Vector2(s - pad * 2.0, s - pad * 2.0)))


func _draw_golden_aura_back(cx: float, top_y: float, s: float) -> void:
	var ring_tex: Texture2D = ArtAssetsScript.vfx("golden_ring")
	if ring_tex == null:
		return
	var pulse: float = 0.96 + 0.06 * sin(_golden_time * 3.0)
	var sz: float = s * 0.96 * pulse
	var center: Vector2 = Vector2(cx, top_y + s * 0.54)
	var ang: float = 0.0 if _should_reduce_motion() else _golden_time * 0.45
	draw_set_transform(center, ang, Vector2.ONE)
	ArtAssetsScript.draw_contain(self, ring_tex, Rect2(-Vector2(sz, sz) * 0.5, Vector2(sz, sz)), Color(1.0, 1.0, 1.0, 0.85))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_golden_sparkles(cx: float, top_y: float, s: float) -> void:
	var sp_tex: Texture2D = ArtAssetsScript.vfx("sparkle")
	if sp_tex == null:
		return
	var offsets: Array[Vector2] = [
		Vector2(-0.36, 0.22),
		Vector2(0.36, 0.26),
		Vector2(-0.32, 0.72),
		Vector2(0.34, 0.70),
	]
	for i: int in range(offsets.size()):
		var ph: float = 0.65 + 0.35 * sin(_golden_time * 3.4 + float(i) * 1.7)
		var sp_s: float = s * 0.16 * ph
		var pos: Vector2 = Vector2(cx + offsets[i].x * s, top_y + offsets[i].y * s)
		ArtAssetsScript.draw_contain(self, sp_tex, Rect2(pos - Vector2(sp_s, sp_s) * 0.5, Vector2(sp_s, sp_s)), Color(1.0, 1.0, 1.0, 0.85 * ph))


func _badge_label() -> String:
	if cat == null:
		return ""
	if cat.kind == CatDataScript.Kind.MYSTERY:
		if state == State.SLEEPING and revealed_number > 0:
			return str(revealed_number)
		return "?"
	if not badge_text.is_empty():
		return badge_text
	return str(cat.number)


func _draw_badge(cx: float, top_y: float, s: float, outline: Color) -> void:
	var label: String = _badge_label()
	if label.is_empty():
		return

	var badge_d: float = clampf(s * 0.34, 24.0, 44.0)
	var badge_w: float = badge_d
	if label.length() >= 3:
		badge_w = badge_d * 1.48
	elif label.length() == 2:
		badge_w = badge_d * 1.15
	var badge_c: Vector2 = Vector2(cx, top_y + badge_d * 0.52)
	var badge_rect: Rect2 = Rect2(badge_c - Vector2(badge_w * 0.5, badge_d * 0.5), Vector2(badge_w, badge_d))

	var kind_key: String = "cream"
	if _is_mystery_back():
		kind_key = "mystery"
	elif state == State.SLEEPING:
		kind_key = "green"
	elif badge_warn:
		kind_key = "orange"

	var btex: Texture2D = ArtAssetsScript.badge(kind_key)
	if btex != null:
		if badge_w > badge_d * 1.06:
			var ptex: Texture2D = ArtAssetsScript.board_tex("sleep_fill") if state == State.SLEEPING else ArtAssetsScript.kit("pill_panel")
			if ptex != null:
				var mod: Color = Color("#FFBF80") if badge_warn else Color.WHITE
				ArtAssetsScript.draw_nine_patch(self, ptex, badge_rect, 18.0, mod, false)
			else:
				ArtAssetsScript.draw_contain(self, btex, badge_rect)
		else:
			ArtAssetsScript.draw_contain(self, btex, badge_rect)

	if kind_key != "mystery":
		var font: Font = ArtAssetsScript.ui_font("extrabold")
		if font != null:
			var fs: int = clampi(int(roundf(badge_d * (0.50 if label.length() >= 3 else 0.58))), 12, 24)
			var ts: Vector2 = font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1.0, fs)
			var asc: float = font.get_ascent(fs)
			var desc: float = font.get_descent(fs)
			var tp: Vector2 = Vector2(badge_c.x - ts.x * 0.5, badge_c.y + (asc - desc) * 0.43)
			var txt_col: Color = Color("#FFFFFF") if state == State.SLEEPING else outline
			var stroke_col: Color = Color("#3A6E3E") if state == State.SLEEPING else outline
			draw_string_outline(font, tp, label, HORIZONTAL_ALIGNMENT_LEFT, -1.0, fs, 2 if state == State.SLEEPING else 1, stroke_col)
			draw_string(font, tp, label, HORIZONTAL_ALIGNMENT_LEFT, -1.0, fs, txt_col)

	var spec_key: String = ""
	if cat.kind == CatDataScript.Kind.BOX:
		spec_key = "box"
	elif cat.kind == CatDataScript.Kind.LONG:
		spec_key = "long"
	elif cat.kind == CatDataScript.Kind.MYSTERY and state == State.SLEEPING:
		spec_key = "mystery"
	if not spec_key.is_empty():
		var stex: Texture2D = ArtAssetsScript.special_icon(spec_key)
		if stex != null:
			var ic_d: float = clampf(badge_d * 0.58, 16.0, 26.0)
			var ic_pos: Vector2 = Vector2(badge_rect.end.x - ic_d * 0.35, badge_rect.position.y - ic_d * 0.15)
			ArtAssetsScript.draw_contain(self, stex, Rect2(ic_pos, Vector2(ic_d, ic_d)))


func _draw_rising_zzz(cx: float, top_y: float, s: float) -> void:
	var ztex: Texture2D = ArtAssetsScript.vfx("zzz_1")
	if ztex == null or _zzz_items.is_empty():
		return
	for item: _ZzzItem in _zzz_items:
		var t: float = clampf(item.age / maxf(item.lifetime, 0.01), 0.0, 1.0)
		var alpha: float = sin(t * PI) * 0.92
		if alpha <= 0.02:
			continue
		var sway: float = sin(item.age * item.sway_freq * TAU + item.sway_phase) * s * item.sway_amp_frac
		var pos: Vector2 = Vector2(
			cx + s * (item.start_x_frac + item.drift_x_frac * t) + sway,
			top_y + s * (item.start_y_frac - item.rise_y_frac * t)
		)
		var zs: float = clampf(s * 0.24 * item.size_scale * lerpf(0.75, 1.15, t), 14.0, 34.0)
		ArtAssetsScript.draw_contain(self, ztex, Rect2(pos - Vector2(zs, zs) * 0.5, Vector2(zs, zs)), Color(1.0, 1.0, 1.0, alpha))


func _draw_shadow_ellipse(center: Vector2, rx: float, ry: float, col: Color) -> void:
	var pts: PackedVector2Array = PackedVector2Array()
	pts.resize(18)
	for i: int in range(18):
		var ang: float = float(i) / 18.0 * TAU
		pts[i] = center + Vector2(cos(ang) * rx, sin(ang) * ry)
	draw_colored_polygon(pts, col)


func _ease_in_out_cubic(t: float) -> float:
	var x: float = clampf(t, 0.0, 1.0)
	if x < 0.5:
		return 4.0 * x * x * x
	return 1.0 - pow(-2.0 * x + 2.0, 3.0) * 0.5


func _ease_out_quad(t: float) -> float:
	var x: float = clampf(t, 0.0, 1.0)
	return 1.0 - (1.0 - x) * (1.0 - x)
