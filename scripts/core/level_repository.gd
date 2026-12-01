class_name LevelRepository
extends RefCounted

## Loads handmade levels by 1-based index and cycles through sample levels
## once handmade levels are exhausted. Uses FileAccess only (mobile-export safe).

const HANDMADE_DIR := "res://levels/handmade/"
const SAMPLE_DIR := "res://levels/samples/"


static func load_level(number: int) -> LevelData:
	if number < 1:
		push_error("LevelRepository.load_level: level number must be >= 1, got %d" % number)
		return null

	var handmade_path: String = _handmade_path(number)
	if FileAccess.file_exists(handmade_path):
		return LevelData.load_file(handmade_path)

	var s_count: int = _sample_count()
	if s_count <= 0:
		push_error("LevelRepository.load_level: no sample levels found in %s" % SAMPLE_DIR)
		return null

	var h_count: int = handmade_count()
	var offset: int = maxi(0, number - h_count - 1)
	var sample_index: int = (offset % s_count) + 1
	return LevelData.load_file(_sample_path(sample_index))


static func handmade_count() -> int:
	var count: int = 0
	while FileAccess.file_exists(_handmade_path(count + 1)):
		count += 1
	return count


static func _sample_count() -> int:
	var count: int = 0
	while FileAccess.file_exists(_sample_path(count + 1)):
		count += 1
	return count


static func _handmade_path(index: int) -> String:
	return "%slevel_%03d.json" % [HANDMADE_DIR, index]


static func _sample_path(index: int) -> String:
	return "%ssample_%02d.json" % [SAMPLE_DIR, index]
