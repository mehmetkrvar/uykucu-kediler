class_name LevelRepository
extends RefCounted

## Level source by 1-based number (Day 7): handmade level_%03d.json for 1..handmade_count(),
## otherwise the cached generated level user://levels/v<LevelPlan.VERSION>/<n>_h<help>.json, else
## LevelBuilder.build(n) which is then cached. Samples are kept for tests only.
## Uses FileAccess only for res:// (mobile-export safe: JSON files are not resources).

const HANDMADE_DIR := "res://levels/handmade/"
const SAMPLE_DIR := "res://levels/samples/"
const CACHE_ROOT := "user://levels/"

static var _build_mutex: Mutex = Mutex.new()
static var _prebuilding: Dictionary = {}
static var _task_ids: Array[int] = []
static var _state_mutex: Mutex = Mutex.new()


static func load_level(number: int, help: int = 0) -> LevelData:
	if number < 1:
		push_error("LevelRepository.load_level: level number must be >= 1, got %d" % number)
		return null

	if number <= handmade_count():
		return LevelData.load_file(_handmade_path(number))

	# One build at a time: a background prebuild of this level may be running; then we wait for it
	# and read its cache instead of building twice (LevelGenerator/LevelBuilder keep static stats).
	_build_mutex.lock()
	var cached: LevelData = load_cached(number, help)
	if cached != null:
		_build_mutex.unlock()
		return cached

	var built: LevelData = LevelBuilder.build(number, help)
	if built == null:
		_build_mutex.unlock()
		push_error("LevelRepository.load_level: could not build level %d" % number)
		return null
	_write_cache(number, built, help)
	_build_mutex.unlock()
	return built


## Builds and caches level `number` on a worker thread if it is not cached yet, so opening it later
## is instant (big boards can take seconds to build on a phone). Safe to call repeatedly.
static func prebuild(number: int, help: int = 0) -> void:
	_reap_tasks()
	if number <= handmade_count() or FileAccess.file_exists(cache_path(number, help)):
		return
	var key: String = "%d_h%d" % [number, help]
	_state_mutex.lock()
	var busy: bool = _prebuilding.has(key)
	_prebuilding[key] = true
	_state_mutex.unlock()
	if busy:
		return
	# Low priority so background generation never steals CPU frames from active mobile gameplay.
	var tid: int = WorkerThreadPool.add_task(_prebuild_task.bind(number, help), false, "prebuild level %s" % key)
	_state_mutex.lock()
	_task_ids.append(tid)
	_state_mutex.unlock()


static func _reap_tasks() -> void:
	_state_mutex.lock()
	var completed: Array[int] = []
	var still_running: Array[int] = []
	for tid: int in _task_ids:
		if WorkerThreadPool.is_task_completed(tid):
			completed.append(tid)
		else:
			still_running.append(tid)
	_task_ids = still_running
	_state_mutex.unlock()
	for tid: int in completed:
		WorkerThreadPool.wait_for_task_completion(tid)


static func _prebuild_task(number: int, help: int) -> void:
	load_level(number, help)
	_state_mutex.lock()
	_prebuilding.erase("%d_h%d" % [number, help])
	_state_mutex.unlock()


static func handmade_count() -> int:
	var count: int = 0
	while FileAccess.file_exists(_handmade_path(count + 1)):
		count += 1
	return count


## Cached generated level, or null when missing / unreadable / invalid / from another mapping.
static func load_cached(number: int, help: int = 0) -> LevelData:
	var path: String = cache_path(number, help)
	if not FileAccess.file_exists(path):
		return null
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		return null
	var text: String = file.get_as_text()
	file.close()
	var json: JSON = JSON.new()
	if json.parse(text) != OK: # silent: a broken cache file is simply rebuilt
		return null
	var parsed: Variant = json.data
	if not parsed is Dictionary:
		return null
	var level: LevelData = LevelData.from_dict(parsed as Dictionary)
	if level == null or level.id != "lvl_%d" % number or not level.validate().is_empty():
		return null
	return level


static func cache_dir() -> String:
	return "%sv%d/" % [CACHE_ROOT, LevelPlan.VERSION]


static func cache_path(number: int, help: int = 0) -> String:
	return "%s%d_h%d.json" % [cache_dir(), number, help]


## Deletes every cached generated level (all mapping versions). Never touches user://save.json.
static func clear_cache() -> void:
	_remove_dir_contents(CACHE_ROOT)


static func _write_cache(number: int, level: LevelData, help: int = 0) -> void:
	var dir_path: String = cache_dir()
	var err: Error = DirAccess.make_dir_recursive_absolute(dir_path)
	if err != OK and not DirAccess.dir_exists_absolute(dir_path):
		push_warning("LevelRepository: cannot create cache dir %s (err=%d)" % [dir_path, err])
		return
	var path: String = cache_path(number, help)
	var tmp_path: String = path + ".tmp"
	var file: FileAccess = FileAccess.open(tmp_path, FileAccess.WRITE)
	if file == null:
		push_warning("LevelRepository: cannot write %s (err=%d)" % [tmp_path, FileAccess.get_open_error()])
		return
	file.store_string(JSON.stringify(level.to_dict()))
	file.close()
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)
	err = DirAccess.rename_absolute(tmp_path, path)
	if err != OK:
		push_warning("LevelRepository: cannot move %s to %s (err=%d)" % [tmp_path, path, err])
		DirAccess.remove_absolute(tmp_path)


static func _remove_dir_contents(dir_path: String) -> void:
	var dir: DirAccess = DirAccess.open(dir_path)
	if dir == null:
		return
	dir.include_hidden = true
	for sub: String in dir.get_directories():
		var sub_path: String = dir_path.path_join(sub)
		_remove_dir_contents(sub_path)
		DirAccess.remove_absolute(sub_path)
	for f: String in dir.get_files():
		DirAccess.remove_absolute(dir_path.path_join(f))


static func _handmade_path(index: int) -> String:
	return "%slevel_%03d.json" % [HANDMADE_DIR, index]


static func _sample_path(index: int) -> String:
	return "%ssample_%02d.json" % [SAMPLE_DIR, index]
