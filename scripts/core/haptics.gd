class_name Haptics
extends RefCounted

## Static haptic feedback helpers for mobile devices.
## Safe to call in desktop and headless environments (no vibration, no errors
## when SaveManager or a SceneTree is absent).

const TICK_MS: int = 8
const TICK_AMPLITUDE: float = 0.35
const SOFT_MS: int = 18
const SOFT_AMPLITUDE: float = 0.55
const THUD_MS: int = 30
const THUD_AMPLITUDE: float = 0.80
const PUFF_MS: int = 12
const PUFF_AMPLITUDE: float = 0.45
## Invalid move (design 18.4): two short light pulses (~12 ms, 70 ms apart).
const INVALID_MS: int = 12
const INVALID_AMPLITUDE: float = 0.35
const INVALID_GAP_SEC: float = 0.07
## Level-complete purr (design 18.4): ~1.2 s of very light pulses that swell and fade.
const PURR_PULSES: int = 12
const PURR_TOTAL_SEC: float = 1.2
const PURR_MIN_MS: int = 15
const PURR_MAX_MS: int = 35
const PURR_MIN_AMPLITUDE: float = 0.15
const PURR_MAX_AMPLITUDE: float = 0.5


static func tick() -> void:
	_vibrate(TICK_MS, TICK_AMPLITUDE)


static func soft() -> void:
	_vibrate(SOFT_MS, SOFT_AMPLITUDE)


static func thud() -> void:
	_vibrate(THUD_MS, THUD_AMPLITUDE)


static func puff() -> void:
	_vibrate(PUFF_MS, PUFF_AMPLITUDE)


## Invalid move (design 18.4): two short light pulses (~12 ms, 70 ms apart).
static func invalid() -> void:
	if not enabled():
		return
	Input.vibrate_handheld(INVALID_MS, INVALID_AMPLITUDE * amplitude_scale())
	var loop: MainLoop = Engine.get_main_loop()
	if not (loop is SceneTree):
		return
	var tree: SceneTree = loop as SceneTree
	var timer: SceneTreeTimer = tree.create_timer(INVALID_GAP_SEC)
	timer.timeout.connect(_invalid_second_pulse)


static func _invalid_second_pulse() -> void:
	if not enabled():
		return
	Input.vibrate_handheld(INVALID_MS, INVALID_AMPLITUDE * amplitude_scale())


## Gentle purr: PURR_PULSES pulses spread over PURR_TOTAL_SEC on a SceneTree timer chain.
## Same enabled() rules as the other helpers (no-op headless / desktop / haptics off).
static func purr() -> void:
	if not enabled():
		return
	var loop: MainLoop = Engine.get_main_loop()
	if not (loop is SceneTree):
		return
	_purr_step(loop as SceneTree, 0)


## The purr pattern as [Vector2(duration_ms, amplitude), ...]: swells 0.15 -> 0.5 then fades -> 0.15.
static func purr_pattern() -> Array[Vector2]:
	var pattern: Array[Vector2] = []
	for i: int in range(PURR_PULSES):
		var k: float = sin(PI * float(i) / float(PURR_PULSES - 1))
		var ms: float = roundf(lerpf(float(PURR_MIN_MS), float(PURR_MAX_MS), k))
		pattern.append(Vector2(ms, lerpf(PURR_MIN_AMPLITUDE, PURR_MAX_AMPLITUDE, k)))
	return pattern


## Day 23 (design 18.4): haptics run at half intensity during Bedtime Routine (Audio soft mode).
static func amplitude_scale() -> float:
	var loop: MainLoop = Engine.get_main_loop()
	if not (loop is SceneTree):
		return 1.0
	var tree: SceneTree = loop as SceneTree
	if tree.root == null:
		return 1.0
	var audio: Node = tree.root.get_node_or_null("Audio")
	if audio != null and audio.has_method("is_soft_mode") and bool(audio.call("is_soft_mode")):
		return 0.5
	return 1.0


static func _purr_step(tree: SceneTree, index: int) -> void:
	if index >= PURR_PULSES or not enabled():
		return
	var pulse: Vector2 = purr_pattern()[index]
	Input.vibrate_handheld(int(pulse.x), pulse.y * amplitude_scale())
	if index + 1 < PURR_PULSES:
		var timer: SceneTreeTimer = tree.create_timer(PURR_TOTAL_SEC / float(PURR_PULSES))
		timer.timeout.connect(_purr_step.bind(tree, index + 1))


static func enabled() -> bool:
	if not _haptics_setting_enabled():
		return false
	if DisplayServer.get_name() == "headless":
		return false
	return OS.has_feature("mobile")


static func _haptics_setting_enabled() -> bool:
	var loop: MainLoop = Engine.get_main_loop()
	if not (loop is SceneTree):
		return true
	var tree: SceneTree = loop as SceneTree
	if tree.root == null:
		return true
	var sm: Node = tree.root.get_node_or_null("SaveManager")
	if sm == null or not sm.has_method("get_value"):
		return true
	var val: Variant = sm.call("get_value", "settings.haptics", true)
	if val == null:
		return true
	return bool(val)


static func _vibrate(duration_ms: int, amplitude: float) -> void:
	if not enabled():
		return
	Input.vibrate_handheld(duration_ms, amplitude * amplitude_scale())
