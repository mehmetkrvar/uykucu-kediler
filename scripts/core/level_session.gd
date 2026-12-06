class_name LevelSession
extends RefCounted

## One attempt at a level: active play time and a few counters (design 4.8: an interrupted level comes back
## with the same time). Time only runs between start() and pause(); one running span is capped so a phone
## left on the table does not add hours.

const MAX_SPAN_MS := 10 * 60 * 1000

var level_number: int = 0
var level_id: String = ""
var elapsed_ms: int = 0        # active play time only (closed spans)
var moves: int = 0             # blankets placed + removed by the player
var undos: int = 0
var restarts: int = 0
var hints_used: int = 0
## Day 27: LevelStats bits already counted for this attempt (LevelStats.FLAG_HINT / FLAG_EXIT).
var stats_flags: int = 0
var running: bool = false

## Optional clock for tests: returns milliseconds. Invalid Callable = Time.get_ticks_msec().
var clock: Callable = Callable()

var _span_start_ms: int = 0


func _init(number: int = 0, id: String = "") -> void:
	level_number = number
	level_id = id


## Begin or resume counting. Does nothing while already running.
func start() -> void:
	if running:
		return
	running = true
	_span_start_ms = _now()


## Adds the running span (capped) to elapsed_ms and stops counting.
func pause() -> void:
	if not running:
		return
	elapsed_ms += _running_span()
	running = false


## Elapsed time including the current running span.
func current_ms() -> int:
	if running:
		return elapsed_ms + _running_span()
	return elapsed_ms


func to_dict() -> Dictionary:
	return {
		"n": level_number,
		"id": level_id,
		"ms": current_ms(),
		"moves": moves,
		"undos": undos,
		"restarts": restarts,
		"hints": hints_used,
		"flags": stats_flags,
	}


static func from_dict(d: Dictionary) -> LevelSession:
	var s: LevelSession = LevelSession.new(int(d.get("n", 0)), str(d.get("id", "")))
	s.elapsed_ms = maxi(0, int(d.get("ms", 0)))
	s.moves = maxi(0, int(d.get("moves", 0)))
	s.undos = maxi(0, int(d.get("undos", 0)))
	s.restarts = maxi(0, int(d.get("restarts", 0)))
	s.hints_used = maxi(0, int(d.get("hints", 0)))
	s.stats_flags = maxi(0, int(d.get("flags", 0)))
	return s


## Length of a span between two clock readings: never negative, never more than MAX_SPAN_MS.
static func capped_span(from_ms: int, to_ms: int) -> int:
	return clampi(to_ms - from_ms, 0, MAX_SPAN_MS)


func _running_span() -> int:
	return capped_span(_span_start_ms, _now())


func _now() -> int:
	if clock.is_valid():
		return int(clock.call())
	return Time.get_ticks_msec()
