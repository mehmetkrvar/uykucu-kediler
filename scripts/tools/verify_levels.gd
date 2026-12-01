extends SceneTree

## CLI level verification tool.
## Usage:
##   godot --headless --path . --script res://scripts/tools/verify_levels.gd [-- <res path to json> ...]
## Without arguments, verifies every handmade level, every sample level, and
## every res://levels/tests/kinds_*.json listed below (no DirAccess needed).
## Exits with code 1 if any level is invalid, missing, non-unique, or mismatches
## its stored solution.

const TESTS_DIR: String = "res://levels/tests/"
const KIND_TEST_FILES: Array[String] = [
	"kinds_mystery.json",
	"kinds_box.json",
	"kinds_long.json",
	"kinds_twin.json",
	"kinds_kitten.json",
	"kinds_grumpy.json",
	"kinds_social.json",
	"kinds_window.json",
	"kinds_sleepy.json",
	"kinds_mirror.json",
	"kinds_mixed.json",
]

var _ran: bool = false


func _process(_delta: float) -> bool:
	if _ran:
		return false
	_ran = true
	_run()
	return false


func _run() -> void:
	var total_t0: int = Time.get_ticks_msec()
	var paths: Array[String] = _collect_paths()
	if paths.is_empty():
		print("FAIL | no level paths to verify")
		quit(1)
		return

	var ok_count: int = 0
	var failed_count: int = 0
	for path: String in paths:
		if _verify_path(path):
			ok_count += 1
		else:
			failed_count += 1

	var total_ms: int = Time.get_ticks_msec() - total_t0
	print(
		"verify_levels: %d checked, %d ok, %d failed (%d ms)"
		% [paths.size(), ok_count, failed_count, total_ms]
	)
	quit(0 if failed_count == 0 else 1)


func _collect_paths() -> Array[String]:
	var result: Array[String] = []
	var user_args: PackedStringArray = OS.get_cmdline_user_args()
	for raw_arg: String in user_args:
		var arg: String = raw_arg.strip_edges()
		if arg.is_empty():
			continue
		if (
			not FileAccess.file_exists(arg)
			and not arg.begins_with("res://")
			and not arg.begins_with("user://")
		):
			var res_candidate: String = "res://" + arg
			if FileAccess.file_exists(res_candidate):
				arg = res_candidate
		result.append(arg)

	if not result.is_empty():
		return result

	var h_idx: int = 1
	while true:
		var h_path: String = "%slevel_%03d.json" % [LevelRepository.HANDMADE_DIR, h_idx]
		if not FileAccess.file_exists(h_path):
			break
		result.append(h_path)
		h_idx += 1

	var s_idx: int = 1
	while true:
		var s_path: String = "%ssample_%02d.json" % [LevelRepository.SAMPLE_DIR, s_idx]
		if not FileAccess.file_exists(s_path):
			break
		result.append(s_path)
		s_idx += 1

	for file_name: String in KIND_TEST_FILES:
		result.append(TESTS_DIR + file_name)

	return result


func _verify_path(path: String) -> bool:
	var fallback_id: String = path.get_file().get_basename()
	if not FileAccess.file_exists(path):
		print(
			"FAIL | id=%s | size=0x0 | cats=0 | errors=1 | solutions=0 | ms=0 | match=no | detail=file not found (%s)"
			% [fallback_id, path]
		)
		return false

	var level: LevelData = LevelData.load_file(path)
	if level == null:
		print(
			"FAIL | id=%s | size=0x0 | cats=0 | errors=1 | solutions=0 | ms=0 | match=no | detail=failed to load JSON (%s)"
			% [fallback_id, path]
		)
		return false

	var level_id: String = level.id if not level.id.is_empty() else fallback_id
	var errs: PackedStringArray = level.validate()

	var t0: int = Time.get_ticks_msec()
	var sol_count: int = 0
	var match_str: String = "none"
	var solution_mismatch: bool = false

	var can_solve: bool = (
		level.width > 0
		and level.height > 0
		and level.cells.size() == level.width * level.height
	)
	if can_solve:
		sol_count = Solver.count_solutions(level, 2)
		if not level.solution.is_empty():
			if sol_count == 1:
				var solved: Array[Rect2i] = Solver.solve(level)
				if _rect_sets_equal(solved, level.solution):
					match_str = "yes"
				else:
					match_str = "no"
					solution_mismatch = true
			else:
				match_str = "no"
	elif not level.solution.is_empty():
		match_str = "no"

	var elapsed_ms: int = Time.get_ticks_msec() - t0
	var is_ok: bool = errs.is_empty() and sol_count == 1 and not solution_mismatch
	var status_tag: String = "OK  " if is_ok else "FAIL"

	var line: String = (
		"%s | id=%s | size=%dx%d | cats=%d | errors=%d | solutions=%d | ms=%d | match=%s"
		% [
			status_tag,
			level_id,
			level.width,
			level.height,
			level.cats.size(),
			errs.size(),
			sol_count,
			elapsed_ms,
			match_str,
		]
	)
	if not errs.is_empty():
		line += " | detail=%s" % "; ".join(errs)
	print(line)
	return is_ok


func _rect_sets_equal(a: Array[Rect2i], b: Array[Rect2i]) -> bool:
	if a.size() != b.size():
		return false
	var seen_a: Dictionary[Rect2i, bool] = {}
	for r: Rect2i in a:
		if seen_a.has(r):
			return false
		seen_a[r] = true
	for r: Rect2i in b:
		if not seen_a.has(r):
			return false
	return true
