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


static func tick() -> void:
	_vibrate(TICK_MS, TICK_AMPLITUDE)


static func soft() -> void:
	_vibrate(SOFT_MS, SOFT_AMPLITUDE)


static func thud() -> void:
	_vibrate(THUD_MS, THUD_AMPLITUDE)


static func puff() -> void:
	_vibrate(PUFF_MS, PUFF_AMPLITUDE)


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
	Input.vibrate_handheld(duration_ms, amplitude)
