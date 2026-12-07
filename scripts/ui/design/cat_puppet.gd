class_name CatPuppet
extends Control

## Redesign Stage 2: Animated storybook cat Control wrapping CatPainter.
## Draws the cat centred in its rect (height = min(size.y, size.x / 1.3) * 0.9),
## provides breathing, tail sway, random blinks, rare ear twitches, rising vector "z"s
## while curled asleep, and choreographed wake_up / fall_asleep transitions.
## Uses _process only while visible and motion is enabled, redrawing at most 30 Hz.
## With reduce_motion enabled, wake_up / fall_asleep jump to the settled end state and
## emit their signals deferred.

signal woke_up
signal fell_asleep

const _CatPainter = preload("res://scripts/ui/design/cat_painter.gd")

enum _Seq { NONE, WAKING, SLEEPING }

const MAX_REDRAW_HZ: float = 30.0
const REDRAW_INTERVAL: float = 1.0 / MAX_REDRAW_HZ

const BREATH_PERIOD_ASLEEP: float = 3.2
const BREATH_PERIOD_AWAKE: float = 2.4

const WAKE_DURATION: float = 1.30
const SLEEP_DURATION: float = 1.10
const BLINK_DURATION: float = 0.16
const STANDALONE_YAWN_DURATION: float = 0.65
const EAR_TWITCH_DURATION: float = 0.24

const BLINK_MIN_WAIT: float = 2.5
const BLINK_MAX_WAIT: float = 5.0
const EAR_MIN_WAIT: float = 6.0
const EAR_MAX_WAIT: float = 12.0

const ZZZ_SPAWN_INTERVAL: float = 1.35
const ZZZ_LIFETIME: float = 2.1
const ZZZ_MAX_COUNT: int = 3


class _ZzzParticle:
	var age: float = 0.0
	var lifetime: float = ZZZ_LIFETIME
	var drift_x: float = 0.18
	var rise_y: float = 0.38
	var sway_amp: float = 0.04
	var sway_phase: float = 0.0


var look: Dictionary = _CatPainter.pamuk_look():
	set(value):
		look = value
		queue_redraw()

var pose: int = _CatPainter.Pose.CURL:
	set(value):
		var clamped: int = clampi(value, _CatPainter.Pose.CURL, _CatPainter.Pose.SIT)
		if pose != clamped:
			pose = clamped
			if _seq == _Seq.NONE:
				_from_pose = clamped
				_target_pose = clamped
				_pose_blend = 1.0
				queue_redraw()

var show_zzz: bool = true:
	set(value):
		if show_zzz != value:
			show_zzz = value
			if not show_zzz:
				_zzz_items.clear()
			queue_redraw()

var facing: int = 1:
	set(value):
		var norm: int = -1 if value < 0 else 1
		if facing != norm:
			facing = norm
			queue_redraw()

var _awake: bool = false
var _seq: _Seq = _Seq.NONE
var _seq_delay: float = 0.0
var _seq_elapsed: float = 0.0
var _seq_start_eye_open: float = 0.0

var _from_pose: int = _CatPainter.Pose.CURL
var _target_pose: int = _CatPainter.Pose.CURL
var _pose_blend: float = 1.0

var _eye_open: float = 0.0
var _yawn_val: float = 0.0
var _ear_twitch_val: float = 0.0
var _hop_y: float = 0.0
var _breath_val: float = 0.0
var _tail_val: float = 0.0

var _breath_phase: float = 0.0
var _tail_phase: float = 0.0
var _redraw_accum: float = 0.0

var _blink_active: bool = false
var _blink_elapsed: float = 0.0
var _blink_wait: float = 3.2

var _standalone_yawn_active: bool = false
var _standalone_yawn_elapsed: float = 0.0

var _ear_idle_active: bool = false
var _ear_idle_elapsed: float = 0.0
var _ear_idle_sign: float = 1.0
var _ear_wait: float = 7.5

var _zzz_spawn_timer: float = 0.45
var _zzz_items: Array[_ZzzParticle] = []

var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rng.randomize()
	_breath_phase = _rng.randf_range(0.0, TAU)
	_tail_phase = _rng.randf_range(0.0, TAU)
	_blink_wait = _rng.randf_range(BLINK_MIN_WAIT, BLINK_MAX_WAIT)
	_ear_wait = _rng.randf_range(EAR_MIN_WAIT, EAR_MAX_WAIT)
	set_process(false)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if not visibility_changed.is_connected(_on_visibility_changed):
		visibility_changed.connect(_on_visibility_changed)
	if not resized.is_connected(queue_redraw):
		resized.connect(queue_redraw)
	_connect_autoloads()
	_sync_processing()
	queue_redraw()


func _exit_tree() -> void:
	set_process(false)
	_zzz_items.clear()
	if visibility_changed.is_connected(_on_visibility_changed):
		visibility_changed.disconnect(_on_visibility_changed)
	if resized.is_connected(queue_redraw):
		resized.disconnect(queue_redraw)
	_disconnect_autoloads()


# --- Public API ----------------------------------------------------------------------------------

## Plays the ~1.3 s wake-up choreography (ear twitch, eyes open, yawn, CURL -> SIT cross-fade
## with a small hop) after delay seconds, then emits woke_up.
## When reduce_motion is active, jumps directly to SIT awake and emits woke_up deferred.
func wake_up(delay: float = 0.0) -> void:
	_cancel_standalone_anims()
	if not UiTokens.motion_enabled() or not is_inside_tree():
		_apply_settled_awake(true)
		woke_up.emit.call_deferred()
		return

	_seq = _Seq.WAKING
	_seq_delay = maxf(delay, 0.0)
	_seq_elapsed = 0.0
	_seq_start_eye_open = _eye_open
	_from_pose = pose
	_target_pose = _CatPainter.Pose.SIT
	_pose_blend = 0.0 if _from_pose != _target_pose else 1.0
	_hop_y = 0.0
	_sync_processing()
	queue_redraw()


## Plays the ~1.1 s fall-asleep choreography (yawn, eyes close, SIT -> CURL cross-fade)
## after delay seconds, then emits fell_asleep.
## When reduce_motion is active, jumps directly to CURL asleep and emits fell_asleep deferred.
func fall_asleep(delay: float = 0.0) -> void:
	_cancel_standalone_anims()
	if not UiTokens.motion_enabled() or not is_inside_tree():
		_apply_settled_awake(false)
		fell_asleep.emit.call_deferred()
		return

	_seq = _Seq.SLEEPING
	_seq_delay = maxf(delay, 0.0)
	_seq_elapsed = 0.0
	_seq_start_eye_open = _eye_open
	_from_pose = pose
	_target_pose = _CatPainter.Pose.CURL
	_pose_blend = 0.0 if _from_pose != _target_pose else 1.0
	_hop_y = 0.0
	_sync_processing()
	queue_redraw()


## Triggers a gentle eye blink when awake and motion is enabled.
func blink() -> void:
	if not UiTokens.motion_enabled() or not is_inside_tree():
		return
	if _seq != _Seq.NONE or not _awake or _standalone_yawn_active:
		return
	_blink_active = true
	_blink_elapsed = 0.0
	_blink_wait = _rng.randf_range(BLINK_MIN_WAIT, BLINK_MAX_WAIT)
	_sync_processing()


## Triggers a standalone cozy yawn when motion is enabled.
func yawn() -> void:
	if not UiTokens.motion_enabled() or not is_inside_tree():
		return
	if _seq != _Seq.NONE:
		return
	_blink_active = false
	_standalone_yawn_active = true
	_standalone_yawn_elapsed = 0.0
	_sync_processing()


## Returns true when the puppet is currently awake.
func is_awake() -> bool:
	return _awake


## Immediately snaps the puppet to awake (SIT, eyes open) or asleep (CURL, eyes closed) with no animation.
func set_awake_now(awake: bool) -> void:
	_apply_settled_awake(awake)


# --- Frame Update (30 Hz Redraw Cap) -------------------------------------------------------------

func _process(delta: float) -> void:
	if not is_visible_in_tree() or not UiTokens.motion_enabled():
		_sync_processing()
		return

	var dt: float = maxf(delta, 0.0)

	# Continuous calm breathing (3.2 s asleep, 2.4 s awake) and gentle organic tail sway.
	var breath_period: float = BREATH_PERIOD_AWAKE if _awake else BREATH_PERIOD_ASLEEP
	_breath_phase = fposmod(_breath_phase + dt * (TAU / breath_period), TAU)
	_breath_val = sin(_breath_phase)

	var tail_amp: float = 0.82 if _awake else 0.34
	_tail_phase = fposmod(_tail_phase + dt * 1.45, TAU)
	_tail_val = (sin(_tail_phase) * 0.78 + sin(_tail_phase * 0.43 + 1.1) * 0.22) * tail_amp

	var force_redraw: bool = false
	var emit_woke: bool = false
	var emit_slept: bool = false

	# Active wake_up / fall_asleep choreography.
	if _seq == _Seq.WAKING:
		if _seq_delay > 0.0:
			_seq_delay = maxf(0.0, _seq_delay - dt)
		else:
			_seq_elapsed += dt
			var t: float = _seq_elapsed
			# 0.00..0.22 s: cute double ear twitch.
			if t < 0.22:
				var eu: float = t / 0.22
				_ear_twitch_val = sin(eu * TAU * 1.25) * (1.0 - eu * 0.35) * 0.90
			else:
				_ear_twitch_val = 0.0

			# 0.16..0.44 s: drowsy eyes open -> 0.85, then brighten to 1.0 on hop.
			if t < 0.16:
				_eye_open = _seq_start_eye_open
			elif t < 0.44:
				_eye_open = lerpf(_seq_start_eye_open, maxf(_seq_start_eye_open, 0.85), _smoothstep((t - 0.16) / 0.28))
			elif t < 0.84:
				_eye_open = maxf(_seq_start_eye_open, 0.85)
			else:
				_eye_open = lerpf(maxf(_seq_start_eye_open, 0.85), 1.0, _smoothstep((t - 0.84) / 0.32))

			# 0.36..0.96 s (~0.60 s): big cozy yawn.
			if t >= 0.36 and t < 0.96:
				var yu: float = (t - 0.36) / 0.60
				_yawn_val = sin(yu * PI)
			else:
				_yawn_val = 0.0

			# 0.84..1.24 s: CURL -> SIT cross-fade with a small playful hop.
			if t >= 0.84 and t < 1.24:
				var hu: float = (t - 0.84) / 0.40
				_pose_blend = _smoothstep(hu)
				_hop_y = sin(hu * PI) * 0.10
				if hu >= 0.5:
					pose = _CatPainter.Pose.SIT
			elif t >= 1.24:
				_pose_blend = 1.0
				_hop_y = 0.0
				pose = _CatPainter.Pose.SIT

			if t >= WAKE_DURATION:
				_seq = _Seq.NONE
				_awake = true
				_from_pose = _CatPainter.Pose.SIT
				_target_pose = _CatPainter.Pose.SIT
				_pose_blend = 1.0
				pose = _CatPainter.Pose.SIT
				_eye_open = 1.0
				_yawn_val = 0.0
				_ear_twitch_val = 0.0
				_hop_y = 0.0
				_blink_wait = _rng.randf_range(BLINK_MIN_WAIT, BLINK_MAX_WAIT)
				force_redraw = true
				emit_woke = true

	elif _seq == _Seq.SLEEPING:
		if _seq_delay > 0.0:
			_seq_delay = maxf(0.0, _seq_delay - dt)
		else:
			_seq_elapsed += dt
			var t: float = _seq_elapsed
			_ear_twitch_val = 0.0

			# 0.00..0.52 s: sleepy yawn.
			if t < 0.52:
				var yu: float = t / 0.52
				_yawn_val = sin(yu * PI) * 0.92
			else:
				_yawn_val = 0.0

			# 0.42..0.82 s: eyes droop smoothly shut.
			if t < 0.42:
				_eye_open = _seq_start_eye_open
			elif t < 0.82:
				_eye_open = lerpf(_seq_start_eye_open, 0.0, _smoothstep((t - 0.42) / 0.40))
			else:
				_eye_open = 0.0

			# 0.62..1.06 s: SIT -> CURL cross-fade with gentle cozy settle.
			if t >= 0.62 and t < 1.06:
				var cu: float = (t - 0.62) / 0.44
				_pose_blend = _smoothstep(cu)
				_hop_y = -sin(cu * PI) * 0.03
				if cu >= 0.5:
					pose = _CatPainter.Pose.CURL
			elif t >= 1.06:
				_pose_blend = 1.0
				_hop_y = 0.0
				pose = _CatPainter.Pose.CURL

			if t >= SLEEP_DURATION:
				_seq = _Seq.NONE
				_awake = false
				_from_pose = _CatPainter.Pose.CURL
				_target_pose = _CatPainter.Pose.CURL
				_pose_blend = 1.0
				pose = _CatPainter.Pose.CURL
				_eye_open = 0.0
				_yawn_val = 0.0
				_ear_twitch_val = 0.0
				_hop_y = 0.0
				_zzz_spawn_timer = 0.35
				force_redraw = true
				emit_slept = true

	else:
		# Idle standalone animations (blink, standalone yawn, rare ear twitch).
		_step_idle_life(dt)

	# Rising vector Zzz particles while curled asleep.
	_step_zzz(dt)

	# Cap redraws to at most 30 Hz (or redraw immediately on discrete completion).
	_redraw_accum += dt
	if force_redraw or _redraw_accum >= REDRAW_INTERVAL:
		_redraw_accum = 0.0
		queue_redraw()

	if emit_woke:
		woke_up.emit()
	elif emit_slept:
		fell_asleep.emit()


func _step_idle_life(dt: float) -> void:
	# Standalone yawn.
	if _standalone_yawn_active:
		_standalone_yawn_elapsed += dt
		if _standalone_yawn_elapsed >= STANDALONE_YAWN_DURATION:
			_standalone_yawn_active = false
			_standalone_yawn_elapsed = 0.0
			_yawn_val = 0.0
		else:
			var yu: float = _standalone_yawn_elapsed / STANDALONE_YAWN_DURATION
			_yawn_val = sin(yu * PI)
	else:
		_yawn_val = 0.0

	# Awake random blinking every 2.5 - 5.0 s.
	if _awake:
		if _blink_active:
			_blink_elapsed += dt
			if _blink_elapsed >= BLINK_DURATION:
				_blink_active = false
				_blink_elapsed = 0.0
				_eye_open = 1.0
			else:
				var bu: float = _blink_elapsed / BLINK_DURATION
				_eye_open = 1.0 - sin(bu * PI)
		else:
			_eye_open = 1.0
			if not _standalone_yawn_active:
				_blink_wait -= dt
				if _blink_wait <= 0.0:
					_blink_active = true
					_blink_elapsed = 0.0
					_blink_wait = _rng.randf_range(BLINK_MIN_WAIT, BLINK_MAX_WAIT)
	else:
		_blink_active = false
		_eye_open = 0.0

	# Rare ear twitch (asleep or awake).
	if _ear_idle_active:
		_ear_idle_elapsed += dt
		if _ear_idle_elapsed >= EAR_TWITCH_DURATION:
			_ear_idle_active = false
			_ear_idle_elapsed = 0.0
			_ear_twitch_val = 0.0
		else:
			var eu: float = _ear_idle_elapsed / EAR_TWITCH_DURATION
			_ear_twitch_val = sin(eu * TAU) * (1.0 - eu * 0.3) * 0.72 * _ear_idle_sign
	else:
		_ear_twitch_val = 0.0
		_ear_wait -= dt
		if _ear_wait <= 0.0:
			_ear_idle_active = true
			_ear_idle_elapsed = 0.0
			_ear_idle_sign = 1.0 if _rng.randf() >= 0.5 else -1.0
			_ear_wait = _rng.randf_range(EAR_MIN_WAIT, EAR_MAX_WAIT)


func _step_zzz(dt: float) -> void:
	if _is_asleep_for_zzz():
		_zzz_spawn_timer -= dt
		if _zzz_spawn_timer <= 0.0:
			if _zzz_items.size() < ZZZ_MAX_COUNT:
				var item: _ZzzParticle = _ZzzParticle.new()
				item.age = 0.0
				item.lifetime = ZZZ_LIFETIME
				item.drift_x = _rng.randf_range(0.14, 0.22)
				item.rise_y = _rng.randf_range(0.32, 0.42)
				item.sway_amp = _rng.randf_range(0.03, 0.05)
				item.sway_phase = _rng.randf_range(0.0, TAU)
				_zzz_items.append(item)
			_zzz_spawn_timer = ZZZ_SPAWN_INTERVAL
	else:
		_zzz_spawn_timer = 0.45

	if not _zzz_items.is_empty():
		var write_i: int = 0
		for i: int in _zzz_items.size():
			var p: _ZzzParticle = _zzz_items[i]
			p.age += dt
			if p.age < p.lifetime:
				_zzz_items[write_i] = p
				write_i += 1
		if write_i < _zzz_items.size():
			_zzz_items.resize(write_i)


# --- Drawing -------------------------------------------------------------------------------------

func _draw() -> void:
	var cat_h: float = minf(size.y, size.x / 1.3) * 0.9
	if cat_h <= 1.0:
		return

	var center: Vector2 = size * 0.5 + Vector2(0.0, -_hop_y * cat_h)
	var night: bool = UiTokens.is_night()

	var base_state: Dictionary = {
		"pose": pose,
		"breath": _breath_val,
		"eye_open": _eye_open,
		"yawn": _yawn_val,
		"ear_twitch": _ear_twitch_val,
		"tail": _tail_val,
		"facing": facing,
		"alpha": 1.0,
		"night": night,
	}

	if _pose_blend < 0.999 and _from_pose != _target_pose:
		var state_a: Dictionary = base_state.duplicate()
		state_a["pose"] = _from_pose
		state_a["alpha"] = clampf(1.0 - _pose_blend, 0.0, 1.0)
		_CatPainter.draw_cat(self, center, cat_h, look, state_a)

		var state_b: Dictionary = base_state.duplicate()
		state_b["pose"] = _target_pose
		state_b["alpha"] = clampf(_pose_blend, 0.0, 1.0)
		_CatPainter.draw_cat(self, center, cat_h, look, state_b)
	else:
		_CatPainter.draw_cat(self, center, cat_h, look, base_state)

	if show_zzz:
		_draw_zzz(center, cat_h, night)


func _draw_zzz(center: Vector2, cat_h: float, night: bool) -> void:
	var z_rgb: Color = UiTokens.color("lamp").lerp(UiTokens.color("text"), 0.35) if night else UiTokens.color("text")
	var dir_x: float = float(facing)
	var origin: Vector2 = center + Vector2(dir_x * cat_h * 0.16, -cat_h * 0.06)

	if not UiTokens.motion_enabled():
		if not _is_asleep_for_zzz():
			return
		var p1: Vector2 = origin + Vector2(dir_x * cat_h * 0.10, -cat_h * 0.14)
		var p2: Vector2 = origin + Vector2(dir_x * cat_h * 0.24, -cat_h * 0.30)
		UiDraw.draw_z(self, p1, cat_h * 0.13, Color(z_rgb.r, z_rgb.g, z_rgb.b, 0.72), maxf(cat_h * 0.022, 1.5))
		UiDraw.draw_z(self, p2, cat_h * 0.18, Color(z_rgb.r, z_rgb.g, z_rgb.b, 0.48), maxf(cat_h * 0.025, 1.6))
		return

	for item: _ZzzParticle in _zzz_items:
		var u: float = clampf(item.age / maxf(item.lifetime, 0.01), 0.0, 1.0)
		var fade_in: float = clampf(u / 0.18, 0.0, 1.0)
		var fade_out: float = clampf((1.0 - u) / 0.35, 0.0, 1.0)
		var a: float = minf(fade_in, fade_out) * 0.78
		if a <= 0.01:
			continue
		var sway: float = sin(u * TAU * 1.15 + item.sway_phase) * item.sway_amp * cat_h
		var pos: Vector2 = origin + Vector2(
			dir_x * item.drift_x * u * cat_h + sway,
			-item.rise_y * u * cat_h
		)
		var h: float = lerpf(cat_h * 0.10, cat_h * 0.19, u)
		var w: float = maxf(h * 0.15, 1.4)
		UiDraw.draw_z(self, pos, h, Color(z_rgb.r, z_rgb.g, z_rgb.b, a), w)


# --- Internal Helpers ----------------------------------------------------------------------------

func _is_asleep_for_zzz() -> bool:
	return (
		show_zzz
		and _seq == _Seq.NONE
		and pose == _CatPainter.Pose.CURL
		and _eye_open <= 0.05
	)


func _apply_settled_awake(awake: bool) -> void:
	_cancel_standalone_anims()
	_seq = _Seq.NONE
	_seq_delay = 0.0
	_seq_elapsed = 0.0
	_awake = awake
	var target: int = _CatPainter.Pose.SIT if awake else _CatPainter.Pose.CURL
	_from_pose = target
	_target_pose = target
	_pose_blend = 1.0
	pose = target
	_eye_open = 1.0 if awake else 0.0
	_yawn_val = 0.0
	_ear_twitch_val = 0.0
	_hop_y = 0.0
	_breath_val = 0.0
	_tail_val = 0.0
	if awake:
		_zzz_items.clear()
	_sync_processing()
	queue_redraw()


func _cancel_standalone_anims() -> void:
	_blink_active = false
	_blink_elapsed = 0.0
	_standalone_yawn_active = false
	_standalone_yawn_elapsed = 0.0
	_ear_idle_active = false
	_ear_idle_elapsed = 0.0


func _sync_processing() -> void:
	var should_run: bool = is_inside_tree() and is_visible_in_tree() and UiTokens.motion_enabled()
	set_process(should_run)


func _on_visibility_changed() -> void:
	_sync_processing()
	if is_visible_in_tree():
		queue_redraw()


func _on_theme_changed(_is_night: bool) -> void:
	queue_redraw()


func _on_settings_changed(key: String) -> void:
	if key == "reduce_motion":
		if not UiTokens.motion_enabled():
			var prev_seq: _Seq = _seq
			if prev_seq == _Seq.WAKING:
				_apply_settled_awake(true)
				woke_up.emit.call_deferred()
			elif prev_seq == _Seq.SLEEPING:
				_apply_settled_awake(false)
				fell_asleep.emit.call_deferred()
			else:
				_breath_val = 0.0
				_tail_val = 0.0
				_yawn_val = 0.0
				_ear_twitch_val = 0.0
				_zzz_items.clear()
				queue_redraw()
		_sync_processing()


func _connect_autoloads() -> void:
	var pal: Node = _autoload(^"Palette")
	if pal != null and pal.has_signal("theme_changed"):
		if not pal.is_connected("theme_changed", _on_theme_changed):
			pal.connect("theme_changed", _on_theme_changed)
	var gs: Node = _autoload(^"GameState")
	if gs != null and gs.has_signal("settings_changed"):
		if not gs.is_connected("settings_changed", _on_settings_changed):
			gs.connect("settings_changed", _on_settings_changed)


func _disconnect_autoloads() -> void:
	var pal: Node = _autoload(^"Palette")
	if pal != null and pal.has_signal("theme_changed"):
		if pal.is_connected("theme_changed", _on_theme_changed):
			pal.disconnect("theme_changed", _on_theme_changed)
	var gs: Node = _autoload(^"GameState")
	if gs != null and gs.has_signal("settings_changed"):
		if gs.is_connected("settings_changed", _on_settings_changed):
			gs.disconnect("settings_changed", _on_settings_changed)


static func _smoothstep(t: float) -> float:
	var x: float = clampf(t, 0.0, 1.0)
	return x * x * (3.0 - 2.0 * x)


static func _autoload(node_path: NodePath) -> Node:
	var loop: MainLoop = Engine.get_main_loop()
	if loop is SceneTree:
		var tree: SceneTree = loop as SceneTree
		if tree.root != null:
			return tree.root.get_node_or_null(node_path)
	return null
