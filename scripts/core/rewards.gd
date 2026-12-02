class_name Rewards
extends RefCounted

## Fish economy (design 14.2 / 14.3 / 15.3). Static data + the one place that pays a finished level.
## Save keys (SaveManager autoload):
##   "rewarded_level": int   highest level number that was already paid (a level is paid at most once)
##   "perfect_streak": int   levels in a row finished without paid hints and with help settings off
##   "stats.fish_earned": int  total fish earned from levels (inside the "stats" dictionary)
## GameState.add_fish is the only way fish are added; nothing here touches "hints".

const SaveManagerScript = preload("res://scripts/autoload/save_manager.gd")

const LEVEL_FISH := 10          # a normal level
const PERFECT_BONUS := 5        # + on any level solved "perfect"
const BIG_BED_FISH := 30        # every 10th level (3x)
const FINALE_FISH := 150        # every room's 50th level
const DAILY_FISH := 25          # Day 18: solving the daily puzzle (once per date)
const WEEKLY_CHEST_FISH := 100  # Day 18: every 7th day of a daily streak
const FREEZE_PRICE := 200       # Day 18: one extra streak freeze bought with fish
const HINT_PRICE := 60          # 1 hint bought with fish (OutOfHintsPopup / HintController.FISH_PRICE)
const STARTING_FISH := 100      # new save (SaveManager default)
const STARTING_HINTS := 3


## Base fish for a level tag ("", "big_bed", "finale", "breath", "peak", ...). Unknown tags pay LEVEL_FISH.
static func base_for_tag(tag: String) -> int:
	match tag:
		"big_bed":
			return BIG_BED_FISH
		"finale":
			return FINALE_FISH
		_:
			return LEVEL_FISH


## Design 15.3: "Perfect" = no paid hint in this level (the free first nudge does not count) and neither help
## setting (settings.show_mistakes, settings.sure_glow) is on.
static func is_perfect(hints_used: int, help_on: bool) -> bool:
	return hints_used <= 0 and not help_on


## {"base": int, "perfect": bool, "bonus": int, "total": int, "tag": String} for a finished level.
static func compute(tag: String, perfect: bool) -> Dictionary:
	var base: int = base_for_tag(tag)
	var bonus: int = PERFECT_BONUS if perfect else 0
	return {"base": base, "perfect": perfect, "bonus": bonus, "total": base + bonus, "tag": tag}


## True when level `number` has not been paid yet.
static func can_grant(number: int) -> bool:
	var sm: SaveManagerScript = _save_manager()
	if sm == null or number <= 0:
		return false
	return number > int(sm.get_value("rewarded_level", 0))


## Pays a finished journey level once: adds the fish through GameState, stores "rewarded_level",
## updates "perfect_streak" and stats.fish_earned. Returns compute(...) plus "granted": bool and
## "fish_before": int (fish before paying). A level that was already paid returns granted=false, total kept.
static func grant(number: int, tag: String, perfect: bool) -> Dictionary:
	var r: Dictionary = compute(tag, perfect)
	var gs: Node = _game_state()
	var before: int = int(gs.get("fish")) if gs != null else 0
	r["fish_before"] = before
	r["granted"] = false
	if not can_grant(number):
		return r
	var sm: SaveManagerScript = _save_manager()
	sm.set_value("rewarded_level", number)
	var streak: int = int(sm.get_value("perfect_streak", 0))
	sm.set_value("perfect_streak", streak + 1 if perfect else 0)
	var stats_v: Variant = sm.get_value("stats", {})
	var stats: Dictionary = (stats_v as Dictionary).duplicate() if stats_v is Dictionary else {}
	stats["fish_earned"] = int(stats.get("fish_earned", 0)) + int(r["total"])
	sm.set_value("stats", stats)
	if gs != null and gs.has_method("add_fish"):
		gs.call("add_fish", int(r["total"]))
	r["granted"] = true
	return r


static func perfect_streak() -> int:
	var sm: SaveManagerScript = _save_manager()
	return int(sm.get_value("perfect_streak", 0)) if sm != null else 0


static func _save_manager() -> SaveManagerScript:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		return null
	return tree.root.get_node_or_null("SaveManager") as SaveManagerScript


static func _game_state() -> Node:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		return null
	return tree.root.get_node_or_null("GameState")
