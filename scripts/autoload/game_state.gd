extends Node

const SaveManagerScript = preload("res://scripts/autoload/save_manager.gd")

signal fish_changed(amount: int)
signal hints_changed(amount: int)
signal level_changed(level: int)
## Day 23: emitted whenever a setting changes live via AppSettings ("*" when reset to defaults).
signal settings_changed(key: String)

var current_level: int = 1
var fish: int = 100
var hints: int = 3
## Day 18: date (YYYY-MM-DD) of the daily puzzle the next GameScreen opens; "" = journey level. Not saved.
## GameScreen copies it in _ready and clears it, so the next journey Play is never daily.
var daily_date: String = ""
## Day 19: true = the next GameScreen plays the Bedtime Routine's next board. Not saved.
## GameScreen copies it in _ready and clears it (like daily_date).
var routine_active: bool = false
## Day 22: 0..6 = the next GameScreen plays that weekly Pajama Party stage; -1 = not Pajama Party. Not saved.
var pajama_stage: int = -1
## Day 22: non-empty = the next GameScreen plays a calm Zen Mode puzzle with this config. Not saved.
var zen_config: Dictionary = {}


func _ready() -> void:
	var sm: SaveManagerScript = _save_manager()
	if sm == null:
		push_warning("GameState: SaveManager not found at /root/SaveManager.")
		return
	current_level = int(sm.get_value("current_level", 1))
	fish = int(sm.get_value("fish", 100))
	hints = int(sm.get_value("hints", 3))
	_apply_locale(sm)


func _apply_locale(sm: SaveManagerScript) -> void:
	var settings: Dictionary = sm.get_value("settings", {})
	var lang: String = str(settings.get("language", ""))
	if lang.is_empty():
		lang = LocaleUtil.pick_initial_locale()
	TranslationServer.set_locale(lang)


func add_fish(n: int) -> void:
	if n <= 0:
		return
	fish += n
	var sm: SaveManagerScript = _save_manager()
	if sm != null:
		sm.set_value("fish", fish)
	fish_changed.emit(fish)


func spend_fish(n: int) -> bool:
	if n < 0 or fish < n:
		return false
	if n == 0:
		return true
	fish -= n
	var sm: SaveManagerScript = _save_manager()
	if sm != null:
		sm.set_value("fish", fish)
	fish_changed.emit(fish)
	return true


func add_hints(n: int) -> void:
	if n <= 0:
		return
	hints += n
	var sm: SaveManagerScript = _save_manager()
	if sm != null:
		sm.set_value("hints", hints)
	hints_changed.emit(hints)


func use_hint() -> bool:
	if hints <= 0:
		return false
	hints -= 1
	var sm: SaveManagerScript = _save_manager()
	if sm != null:
		sm.set_value("hints", hints)
	hints_changed.emit(hints)
	return true


func complete_level() -> void:
	current_level += 1
	var sm: SaveManagerScript = _save_manager()
	if sm != null:
		sm.set_value("current_level", current_level)
		sm.flush()
	level_changed.emit(current_level)


func notify_setting_changed(key: String) -> void:
	settings_changed.emit(key)


func _save_manager() -> SaveManagerScript:
	if is_inside_tree():
		return get_node_or_null("/root/SaveManager") as SaveManagerScript
	var parent_node: Node = get_parent()
	if parent_node != null:
		return parent_node.get_node_or_null("SaveManager") as SaveManagerScript
	return null
