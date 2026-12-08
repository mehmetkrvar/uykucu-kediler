extends Node

const SAVE_PATH := "user://save.json"
const SAVE_VERSION := 2
const BACKUP_SUFFIX := ".bak"
const SAVE_DEBOUNCE_SECONDS := 0.5

signal saved

var save_path: String = SAVE_PATH
## false = play without saving anything (debug builds, launch with `-- nosave`, `-- level=N`,
## and/or `-- all_cats`): starts from an in-memory test save and never writes save.json.
var persist: bool = true

var _data: Dictionary = {}
var _dirty: bool = false
var _debounce_timer: Timer


func _ready() -> void:
	_debounce_timer = Timer.new()
	_debounce_timer.one_shot = true
	_debounce_timer.wait_time = SAVE_DEBOUNCE_SECONDS
	_debounce_timer.timeout.connect(_on_debounce_timeout)
	add_child(_debounce_timer)
	if OS.is_debug_build():
		var user_args: PackedStringArray = OS.get_cmdline_user_args()
		var start_level: int = 0
		for a: String in user_args:
			if a.begins_with("level="):
				start_level = maxi(1, int(a.substr(6)))
		var unlock_all_cats: bool = user_args.has("all_cats")
		if user_args.has("nosave") or start_level > 0 or unlock_all_cats:
			persist = false
			_data = _default_data()
			if start_level > 0:
				_data["current_level"] = start_level
			if unlock_all_cats:
				var catalog: Script = load("res://scripts/core/cat_catalog.gd") as Script
				var unlocked: Dictionary = {}
				if catalog != null:
					var idx: int = 0
					for cid: String in catalog.call("ids"):
						unlocked[cid] = {
							"at": 1 + idx,
							"friendship": 1 + (idx % 5),
							"golden": (idx % 7 == 0),
						}
						idx += 1
				_data["album"] = {
					"unlocked": unlocked,
					"unseen": [],
					"golden_shards": 6,
					"golden_levels": [],
					"big_bed_levels": [],
					"chest_streaks": [],
				}
				_data["fish"] = 5000
			print("SaveManager: nosave mode (level %d, all_cats=%s) - starting fresh, nothing will be written." % [
				int(_data["current_level"]), str(unlock_all_cats)
			])
			return
	load_data()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED \
			or what == NOTIFICATION_WM_CLOSE_REQUEST \
			or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		flush()


func load_data() -> Dictionary:
	var defaults: Dictionary = _default_data()
	if not FileAccess.file_exists(save_path):
		_data = defaults
		_dirty = false
		return _data.duplicate(true)

	var loaded: Variant = _read_save_file(save_path, true)
	var from_backup: bool = false
	if loaded == null:
		var bak_path: String = backup_path()
		if FileAccess.file_exists(bak_path):
			loaded = _read_save_file(bak_path, true)
			if loaded != null:
				from_backup = true
				push_warning("SaveManager: Restored the previous good save from %s." % bak_path)
		if loaded == null:
			push_warning("SaveManager: No usable save at %s; falling back to defaults." % save_path)
			_data = defaults
			_dirty = false
			return _data.duplicate(true)

	_data = _deep_merge(defaults, _migrate(loaded as Dictionary))
	# A save restored from the backup is written back soon (the corrupt file is never copied over the backup).
	_dirty = from_backup
	if from_backup and _debounce_timer != null and _debounce_timer.is_inside_tree():
		_debounce_timer.start(SAVE_DEBOUNCE_SECONDS)
	return _data.duplicate(true)


## Path of the previous good save, kept next to the save file.
func backup_path() -> String:
	return save_path + BACKUP_SUFFIX


func save_data(data: Dictionary) -> void:
	_data = data.duplicate(true)
	if not persist:
		_dirty = false
		return
	if _debounce_timer != null and not _debounce_timer.is_stopped():
		_debounce_timer.stop()

	var tmp_path: String = save_path + ".tmp"
	var base_dir: String = save_path.get_base_dir()
	if not base_dir.is_empty() and base_dir != "user://" and base_dir != "res://":
		DirAccess.make_dir_recursive_absolute(base_dir)

	var file: FileAccess = FileAccess.open(tmp_path, FileAccess.WRITE)
	if file == null:
		push_error("SaveManager: Failed to open temp file %s (err %d)." % [tmp_path, FileAccess.get_open_error()])
		return

	var json_text: String = JSON.stringify(_data, "\t")
	file.store_string(json_text)
	file.flush()
	file.close()

	# Keep the previous good save as a backup before it is replaced.
	if FileAccess.file_exists(save_path) and _read_save_file(save_path, false) != null:
		var copy_err: Error = DirAccess.copy_absolute(save_path, backup_path())
		if copy_err != OK:
			push_warning("SaveManager: Could not back up %s (err %d)." % [save_path, copy_err])

	var rename_err: Error = DirAccess.rename_absolute(tmp_path, save_path)
	if rename_err != OK:
		push_error("SaveManager: Failed to rename %s to %s (err %d)." % [tmp_path, save_path, rename_err])
		return

	_dirty = false
	saved.emit()


func get_value(key: String, default_value: Variant = null) -> Variant:
	if _data.is_empty():
		_data = _default_data()

	if _data.has(key):
		return _data[key]

	if key.contains("."):
		var parts: PackedStringArray = key.split(".")
		var current: Variant = _data
		for part: String in parts:
			if current is Dictionary and (current as Dictionary).has(part):
				current = (current as Dictionary)[part]
			else:
				return default_value
		return current

	return default_value


func set_value(key: String, value: Variant) -> void:
	if _data.is_empty():
		_data = _default_data()

	if key.contains(".") and not _data.has(key):
		var parts: PackedStringArray = key.split(".")
		var current: Dictionary = _data
		for i: int in range(parts.size() - 1):
			var part: String = parts[i]
			if not current.has(part) or not (current[part] is Dictionary):
				current[part] = {}
			current = current[part] as Dictionary
		current[parts[parts.size() - 1]] = value
	else:
		_data[key] = value

	_dirty = true
	if _debounce_timer != null and _debounce_timer.is_inside_tree():
		_debounce_timer.start(SAVE_DEBOUNCE_SECONDS)


func flush() -> void:
	if _debounce_timer != null and not _debounce_timer.is_stopped():
		_debounce_timer.stop()
	if not _dirty:
		return
	save_data(_data)


func _on_debounce_timeout() -> void:
	flush()


func _default_data() -> Dictionary:
	return {
		"version": SAVE_VERSION,
		"current_level": 1,
		"fish": 100,
		"hints": 3,
		"settings": {
			"music": 0.8,
			"sfx": 1.0,
			"ambient": 0.7,
			"haptics": true,
			"night_mode": 0,
			"left_handed": false,
			"reduce_motion": false,
			"warm_night": true,
			"large_text": false,
			"high_contrast_grid": false,
			"dyslexia_font": false,
			"screen_reader": false,
			"show_mistakes": false,
			"sure_glow": false,
			"bedtime_reminder": false,
			"bedtime_hour": 22,
			"smart_drag": false,
			"chain_draw": false,
			"last_cat_auto": false,
			"magnifier_mode": 2,
			"language": "",
		},
		"board_in_progress": null,
		"stats": _default_stats(),
		"recent": [],
	}


func _default_stats() -> Dictionary:
	return {"levels_completed": 0, "play_ms": 0, "best": {}}


## Upgrades loaded save data to SAVE_VERSION (runs on every load, before merging with the defaults).
## v1 -> v2: adds "stats" and "recent"; an in-progress board without a "session" gets a fresh one.
func _migrate(data: Dictionary) -> Dictionary:
	var d: Dictionary = data.duplicate(true)
	var raw_version: Variant = d.get("version", 1)
	var version: int = int(raw_version) if (raw_version is int or raw_version is float) else 1
	if version < 2:
		if not (d.get("stats", null) is Dictionary):
			d["stats"] = _default_stats()
		if not (d.get("recent", null) is Array):
			d["recent"] = []
		var board: Variant = d.get("board_in_progress", null)
		if board is Dictionary and not (board as Dictionary).has("session"):
			var b: Dictionary = board as Dictionary
			var fresh: LevelSession = LevelSession.new(int(b.get("level_number", 0)), str(b.get("level_id", "")))
			b["session"] = fresh.to_dict()
		version = 2
	d["version"] = maxi(version, SAVE_VERSION)
	return d


## Parsed save file as a Dictionary, or null when it cannot be opened or is not a JSON object.
func _read_save_file(path: String, warn: bool) -> Variant:
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		if warn:
			push_warning("SaveManager: Could not open %s (err %d)." % [path, FileAccess.get_open_error()])
		return null
	var raw_text: String = file.get_as_text()
	file.close()
	var json: JSON = JSON.new()
	if json.parse(raw_text) != OK or not (json.data is Dictionary):
		if warn:
			push_warning("SaveManager: Corrupt save file at %s." % path)
		return null
	return json.data as Dictionary


func _deep_merge(defaults: Dictionary, loaded: Dictionary) -> Dictionary:
	var result: Dictionary = defaults.duplicate(true)
	for key: Variant in loaded.keys():
		var loaded_val: Variant = loaded[key]
		if result.has(key):
			var default_val: Variant = result[key]
			if default_val is Dictionary:
				if loaded_val is Dictionary:
					result[key] = _deep_merge(default_val as Dictionary, loaded_val as Dictionary)
			elif default_val is int and (loaded_val is int or loaded_val is float):
				result[key] = int(loaded_val)
			elif default_val is float and (loaded_val is int or loaded_val is float):
				result[key] = float(loaded_val)
			elif default_val == null or typeof(loaded_val) == typeof(default_val):
				result[key] = _clone_variant(loaded_val)
		else:
			result[key] = _clone_variant(loaded_val)
	return result


func _clone_variant(value: Variant) -> Variant:
	if value is Dictionary:
		return (value as Dictionary).duplicate(true)
	if value is Array:
		return (value as Array).duplicate(true)
	return value
