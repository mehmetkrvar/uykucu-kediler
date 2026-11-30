extends Node

const SAVE_PATH := "user://save.json"
const SAVE_VERSION := 1
const SAVE_DEBOUNCE_SECONDS := 0.5

signal saved

var save_path: String = SAVE_PATH

var _data: Dictionary = {}
var _dirty: bool = false
var _debounce_timer: Timer


func _ready() -> void:
	_debounce_timer = Timer.new()
	_debounce_timer.one_shot = true
	_debounce_timer.wait_time = SAVE_DEBOUNCE_SECONDS
	_debounce_timer.timeout.connect(_on_debounce_timeout)
	add_child(_debounce_timer)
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

	var file: FileAccess = FileAccess.open(save_path, FileAccess.READ)
	if file == null:
		push_warning("SaveManager: Could not open %s (err %d); using defaults." % [save_path, FileAccess.get_open_error()])
		_data = defaults
		_dirty = false
		return _data.duplicate(true)

	var raw_text: String = file.get_as_text()
	file.close()

	var json: JSON = JSON.new()
	var parse_err: Error = json.parse(raw_text)
	if parse_err != OK or not (json.data is Dictionary):
		push_warning("SaveManager: Corrupt save file at %s; falling back to defaults." % save_path)
		_data = defaults
		_dirty = false
		return _data.duplicate(true)

	_data = _deep_merge(defaults, json.data as Dictionary)
	_dirty = false
	return _data.duplicate(true)


func save_data(data: Dictionary) -> void:
	_data = data.duplicate(true)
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
			"language": "",
		},
		"board_in_progress": null,
	}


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
