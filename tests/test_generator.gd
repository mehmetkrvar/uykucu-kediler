extends SceneTree
## Day 6: LevelGenerator determinism, validity, uniqueness, boring filter, kinds and speed.
## Run: godot --headless --path . --script res://tests/test_generator.gd

const TARGET_MS := {5: 150, 6: 150, 7: 500, 8: 500, 10: 2000}
const SPECIAL_KINDS: Array[String] = ["box", "long", "twin", "kitten", "grumpy", "social", "window", "sleepy", "mystery", "mirror"]

var _passed: int = 0
var _failed: int = 0


func _initialize() -> void:
	_test_determinism()
	_test_sizes()
	_test_mask()
	_test_kinds()
	_test_recent_signatures()
	print("Generator tests finished: %d passed, %d failed" % [_passed, _failed])
	quit(1 if _failed > 0 else 0)


func _params(seed: int, w: int, h: int, tier: int = 1, obstacles: int = 0, kinds: Dictionary = {}) -> GenParams:
	var p: GenParams = GenParams.new()
	p.seed = seed
	p.width = w
	p.height = h
	p.tier = tier
	p.obstacles = obstacles
	p.kinds = kinds
	return p


func _test_determinism() -> void:
	var a: LevelData = LevelGenerator.generate(_params(4242, 7, 7, 3, 2, {"box": 1}))
	var b: LevelData = LevelGenerator.generate(_params(4242, 7, 7, 3, 2, {"box": 1}))
	var c: LevelData = LevelGenerator.generate(_params(4243, 7, 7, 3, 2, {"box": 1}))
	_check(a != null and b != null and c != null, "determinism levels generated")
	if a == null or b == null or c == null:
		return
	_check(JSON.stringify(a.to_dict()) == JSON.stringify(b.to_dict()), "same seed gives identical level")
	_check(JSON.stringify(a.to_dict()) != JSON.stringify(c.to_dict()), "different seed gives a different level")


func _test_sizes() -> void:
	var specs: Array[Array] = [[5, 5, 1, 0], [6, 6, 2, 0], [7, 7, 3, 2], [8, 8, 4, 3], [10, 10, 6, 4]]
	for spec: Array in specs:
		var w: int = spec[0]
		var total_ms: int = 0
		var ok: int = 0
		for i: int in 8:
			var p: GenParams = _params(1000 + i * 17 + w, w, spec[1], spec[2], spec[3])
			var t0: int = Time.get_ticks_msec()
			var lvl: LevelData = LevelGenerator.generate(p)
			total_ms += Time.get_ticks_msec() - t0
			if _valid_unique(lvl, "%dx%d seed %d" % [w, spec[1], p.seed]):
				ok += 1
				_check(_count_obstacles(lvl) == spec[3], "%dx%d seed %d has %d obstacles" % [w, spec[1], p.seed, spec[3]])
		_check(ok == 8, "%dx%d: 8/8 valid unique non-boring levels" % [w, spec[1]])
		var avg: int = total_ms / 8
		var target: int = int(TARGET_MS[w])
		print("INFO: %dx%d average %d ms (target %d ms)" % [w, spec[1], avg, target])
		_check(avg <= target * 3, "%dx%d average time within 3x target" % [w, spec[1]])


func _test_mask() -> void:
	var p: GenParams = _params(77, 7, 7, 4)
	p.mask_rows = PackedStringArray(["__...__", "_....._", ".......", ".......", ".......", "_....._", "__...__"])
	var lvl: LevelData = LevelGenerator.generate(p)
	if _valid_unique(lvl, "void mask 7x7"):
		var voids: int = 0
		for v: int in lvl.cells:
			if v == LevelData.CELL_VOID:
				voids += 1
		_check(voids == 12, "void mask respected (12 void cells, got %d)" % voids)


func _test_kinds() -> void:
	var requests: Array[Dictionary] = []
	for k: String in SPECIAL_KINDS:
		requests.append({k: 1})
	requests.append({"box": 1, "long": 1, "window": 1})
	var seed: int = 500
	for req: Dictionary in requests:
		seed += 11
		var lvl: LevelData = LevelGenerator.generate(_params(seed, 7, 7, 4, 0, req))
		var label: String = "kinds %s" % str(req.keys())
		if not _valid_unique(lvl, label):
			continue
		for k: String in req.keys():
			_check(_has_kind(lvl, k), "%s contains a %s cat" % [label, k])
		if not req.has("mystery"):   # a mystery cat hides information instead of adding a rule
			_check(_count_solutions_as_normal(lvl) > 1, "%s: kind rule matters (normal cats -> several solutions)" % label)


func _test_recent_signatures() -> void:
	var recent: PackedStringArray = []
	var dup: bool = false
	for i: int in 25:
		var lvl: LevelData = LevelGenerator.generate(_params(9000 + i, 5, 5, 1), recent)
		if lvl == null:
			_check(false, "recent signatures run seed %d generated" % (9000 + i))
			return
		var sig: String = BoringFilter.signature(lvl)
		if recent.has(sig):
			dup = true
		recent.append(sig)
		if recent.size() > 20:
			recent.remove_at(0)
	_check(not dup, "25 5x5 levels in a row never repeat a signature of the last 20")


func _valid_unique(lvl: LevelData, label: String) -> bool:
	if lvl == null:
		_check(false, "%s generated" % label)
		return false
	var errors: PackedStringArray = lvl.validate()
	_check(errors.is_empty(), "%s validate() empty %s" % [label, str(errors)])
	var n: int = Solver.count_solutions(lvl, 2)
	_check(n == 1, "%s unique (count=%d)" % [label, n])
	var codes: PackedStringArray = BoringFilter.reasons(lvl)
	_check(codes.is_empty(), "%s not boring %s" % [label, str(codes)])
	_check(lvl.cats.size() == lvl.solution.size(), "%s one cat per solution rect" % label)
	return errors.is_empty() and n == 1


func _count_obstacles(lvl: LevelData) -> int:
	var n: int = 0
	for v: int in lvl.cells:
		if v == LevelData.CELL_OBSTACLE:
			n += 1
	return n


func _has_kind(lvl: LevelData, k: String) -> bool:
	for c: CatData in lvl.cats:
		if c.kind_name() == k:
			return true
	return false


func _count_solutions_as_normal(lvl: LevelData) -> int:
	var d: Dictionary = lvl.to_dict()
	var cats: Array = d["cats"]
	for c: Variant in cats:
		var cd: Dictionary = c
		cd["kind"] = "normal"
		cd.erase("group")
	d.erase("fixed")
	var relaxed: LevelData = LevelData.from_dict(d)
	return Solver.count_solutions(relaxed, 2)


func _check(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		print("FAIL: " + label)
