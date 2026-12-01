class_name InvisibleHelp
extends RefCounted

## Day 13: invisible help (design 7.6, 15.4). A help level in quarter tiers, -4 (one tier easier) .. +3
## (three quarters harder), stored in the save as "help_level". It moves at most one step per finished
## level, based on the last 5 results (Progress.recent). The level number together with the help level
## decides which level is built (LevelBuilder.build(n, help)), so every device gets the same level for the
## same pair. The player is never told.

const MIN_Q := -4
const MAX_Q := 3
const SAVE_KEY := "help_level"
## Expected solve time per tier T1..T10 in seconds (design 7.1 target ranges, middle values).
const EXPECTED_SEC: Array[int] = [45, 75, 112, 150, 210, 270, 345, 420, 540, 660]
const WINDOW := 5
const SLOW_RATIO := 1.6
const FAST_RATIO := 0.6
const HINTS_IN_WINDOW := 3
const HINTS_IN_LEVEL := 3
const NEW_ROOM_LEVELS := 3   # first levels of a room drift back toward 0
const TUTORIAL_LEVELS := 5


static func help_level() -> int:
	var sm: Node = _save_manager()
	if sm == null:
		return 0
	return clampi(int(sm.call("get_value", SAVE_KEY, 0)), MIN_Q, MAX_Q)


static func expected_ms(tier: int) -> int:
	return EXPECTED_SEC[clampi(tier, 1, 10) - 1] * 1000


## Call after Progress.record_completion for the finished level. Returns the (possibly) new help level.
static func update_after(level_number: int, tier: int, session: LevelSession) -> int:
	var current: int = help_level()
	if level_number <= TUTORIAL_LEVELS:
		return current
	var step: int = decide_step(level_number, tier, session, Progress.recent(WINDOW))
	var next: int = clampi(current + step, MIN_Q, MAX_Q)
	if next != current:
		var sm: Node = _save_manager()
		if sm != null:
			sm.call("set_value", SAVE_KEY, next)
	return next


## Pure decision (-1, 0 or +1) so it can be tested without a save. `recent` is newest last and already
## contains the finished level.
static func decide_step(level_number: int, tier: int, session: LevelSession, recent: Array) -> int:
	var level_hints: int = session.hints_used if session != null else 0
	var total_ratio: float = 0.0
	var counted: int = 0
	var window_hints: int = 0
	for e: Variant in recent:
		if not e is Dictionary:
			continue
		var d: Dictionary = e
		var t: int = int(d.get("tier", tier))
		total_ratio += float(d.get("ms", 0)) / float(expected_ms(t))
		window_hints += int(d.get("hints", 0))
		counted += 1
	var avg_ratio: float = total_ratio / float(counted) if counted > 0 else 1.0

	if level_hints >= HINTS_IN_LEVEL or window_hints >= HINTS_IN_WINDOW \
			or (counted > 0 and avg_ratio > SLOW_RATIO):
		return -1
	if counted >= WINDOW and window_hints == 0 and avg_ratio < FAST_RATIO:
		return 1
	if Rooms.level_in_room(level_number) <= NEW_ROOM_LEVELS:
		var current: int = help_level()
		return -signi(current)
	return 0


static func _save_manager() -> Node:
	var loop: MainLoop = Engine.get_main_loop()
	if loop is SceneTree:
		return (loop as SceneTree).root.get_node_or_null(^"SaveManager")
	return null
