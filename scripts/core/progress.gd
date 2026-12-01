class_name Progress
extends RefCounted

## Finished-level statistics on the SaveManager autoload (design 7.6: invisible help reads the last results).
## Save keys:
##   "stats":  {"levels_completed": int, "play_ms": int, "best": {"<n>": {"ms", "moves", "hints"}}}
##   "recent": [{"n", "tier", "ms", "hints", "undos", "restarts"}, ...] newest last, at most RECENT_MAX
## Never calls GameState.complete_level (GameScreen does that).

const SaveManagerScript = preload("res://scripts/autoload/save_manager.gd")

const RECENT_MAX := 20


## Records one finished level. "best" keeps the fastest run of that level (ties keep the older one).
static func record_completion(level: LevelData, number: int, session: LevelSession) -> void:
	var sm: SaveManagerScript = _save_manager()
	if sm == null or number <= 0:
		return
	var ms: int = session.current_ms() if session != null else 0
	var moves: int = session.moves if session != null else 0
	var hints: int = session.hints_used if session != null else 0
	var undos: int = session.undos if session != null else 0
	var restarts: int = session.restarts if session != null else 0

	var stats: Dictionary = _stats(sm)
	stats["levels_completed"] = int(stats.get("levels_completed", 0)) + 1
	stats["play_ms"] = int(stats.get("play_ms", 0)) + ms
	var best_v: Variant = stats.get("best", {})
	var best: Dictionary = (best_v as Dictionary) if best_v is Dictionary else {}
	var key: String = str(number)
	var prev: Variant = best.get(key, null)
	if not (prev is Dictionary) or ms < int((prev as Dictionary).get("ms", 0)):
		best[key] = {"ms": ms, "moves": moves, "hints": hints}
	stats["best"] = best
	sm.set_value("stats", stats)

	var list: Array = _recent_list(sm)
	list.append({
		"n": number,
		"tier": level.tier if level != null else 0,
		"ms": ms,
		"hints": hints,
		"undos": undos,
		"restarts": restarts,
	})
	while list.size() > RECENT_MAX:
		list.remove_at(0)
	sm.set_value("recent", list)


## The last `count` finished levels, newest last (ints, copies).
static func recent(count: int) -> Array:
	var sm: SaveManagerScript = _save_manager()
	if sm == null or count <= 0:
		return []
	var list: Array = _recent_list(sm)
	var from: int = maxi(0, list.size() - count)
	return list.slice(from)


static func levels_completed() -> int:
	var sm: SaveManagerScript = _save_manager()
	if sm == null:
		return 0
	return int(_stats(sm).get("levels_completed", 0))


## {"ms", "moves", "hints"} of the best run of that level, {} if never finished.
static func best_for(number: int) -> Dictionary:
	var sm: SaveManagerScript = _save_manager()
	if sm == null:
		return {}
	var best: Variant = _stats(sm).get("best", {})
	if not (best is Dictionary):
		return {}
	var entry: Variant = (best as Dictionary).get(str(number), null)
	if not (entry is Dictionary):
		return {}
	var e: Dictionary = entry as Dictionary
	return {"ms": int(e.get("ms", 0)), "moves": int(e.get("moves", 0)), "hints": int(e.get("hints", 0))}


static func _stats(sm: SaveManagerScript) -> Dictionary:
	var v: Variant = sm.get_value("stats", {})
	if v is Dictionary:
		return (v as Dictionary).duplicate(true)
	return {}


## Copy of the "recent" list with JSON floats turned back into ints.
static func _recent_list(sm: SaveManagerScript) -> Array:
	var out: Array = []
	var v: Variant = sm.get_value("recent", [])
	if not (v is Array):
		return out
	for item: Variant in v as Array:
		if not (item is Dictionary):
			continue
		var d: Dictionary = item as Dictionary
		out.append({
			"n": int(d.get("n", 0)),
			"tier": int(d.get("tier", 0)),
			"ms": int(d.get("ms", 0)),
			"hints": int(d.get("hints", 0)),
			"undos": int(d.get("undos", 0)),
			"restarts": int(d.get("restarts", 0)),
		})
	return out


static func _save_manager() -> SaveManagerScript:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		return null
	return tree.root.get_node_or_null("SaveManager") as SaveManagerScript
