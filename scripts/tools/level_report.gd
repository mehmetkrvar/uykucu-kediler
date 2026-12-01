extends SceneTree
## Day 7: what the player gets for a range of level numbers.
## godot --headless --path . --script res://scripts/tools/level_report.gd -- from=6 to=120 step=1 [nocache]
## Without nocache levels come from LevelRepository (cache read and written as in the game);
## with nocache every level is built with LevelBuilder and nothing is written.
## Handmade levels are listed (measured with Difficulty) but left out of the tier statistics.


func _initialize() -> void:
	var opts: Dictionary = {}
	var nocache: bool = false
	for a: String in OS.get_cmdline_user_args():
		if a == "nocache":
			nocache = true
			continue
		var eq: int = a.find("=")
		if eq > 0:
			opts[a.substr(0, eq)] = a.substr(eq + 1)
	var from_n: int = maxi(1, int(opts.get("from", "6")))
	var to_n: int = int(opts.get("to", "120"))
	var step: int = maxi(1, int(opts.get("step", "1")))
	var handmade: int = LevelRepository.handmade_count()

	print("Level report %d..%d step %d (%s), LevelPlan v%d" % [
		from_n, to_n, step, "nocache" if nocache else "cache", LevelPlan.VERSION])
	print("n | size | target | tier | cats | kinds | obstacles | attempts | ms")

	var built_count: int = 0
	var match_count: int = 0
	var near_count: int = 0
	var failed: int = 0
	var times: Array[int] = []
	var max_ms: int = 0
	var max_ms_n: int = 0
	var miss_by: Dictionary = {} # signed (tier - target) -> count
	var rejects: Dictionary = {}
	var fallbacks: int = 0

	var n: int = from_n
	while n <= to_n:
		var target: int = LevelPlan.target_tier(n)
		var level: LevelData = null
		var attempts_text: String = "-"
		var ms: int = -1
		var source: String = ""
		var t0: int = Time.get_ticks_msec()
		if n <= handmade:
			level = LevelRepository.load_level(n)
			source = "handmade"
		elif nocache:
			level = LevelBuilder.build(n)
			source = "built"
		else:
			var was_cached: bool = LevelRepository.load_cached(n) != null
			level = LevelRepository.load_level(n)
			source = "cached" if was_cached else "built"
		var elapsed: int = Time.get_ticks_msec() - t0
		if source == "built":
			var st: Dictionary = LevelBuilder.last_stats
			attempts_text = "%d" % int(st.get("attempts", 0))
			if bool(st.get("fallback", false)):
				attempts_text += " (fallback)"
				fallbacks += 1
			var rj: Dictionary = st.get("rejects", {})
			for k: Variant in rj.keys():
				rejects[k] = int(rejects.get(k, 0)) + int(rj[k])
			ms = elapsed
		elif source == "cached":
			attempts_text = "cached"

		if level == null:
			failed += 1
			print("%d | FAIL (no level) | %d | - | - | - | - | %s | %d" % [n, target, attempts_text, elapsed])
			n += step
			continue

		var tier: int = level.tier
		if source == "handmade":
			tier = int(Difficulty.measure(level).get("tier", 0))
			attempts_text = "handmade"
		else:
			built_count += 1
			var d: int = tier - target
			miss_by[d] = int(miss_by.get(d, 0)) + 1
			if d == 0:
				match_count += 1
			if absi(d) <= 1:
				near_count += 1
			if ms >= 0:
				times.append(ms)
				if ms > max_ms:
					max_ms = ms
					max_ms_n = n

		print("%d | %dx%d | T%d | T%d | %d | %s | %d | %s | %s" % [
			n, level.width, level.height, target, tier, level.cats.size(), _kinds_text(level),
			_obstacles(level), attempts_text, str(ms) if ms >= 0 else "-"])
		n += step

	print("---")
	if not times.is_empty():
		var total: int = 0
		for t: int in times:
			total += t
		print("Build time: avg %d ms, max %d ms (level %d), %d builds" % [
			total / times.size(), max_ms, max_ms_n, times.size()])
	if built_count > 0:
		print("Tier match: %d / %d (%.1f%%), within +-1: %d / %d (%.1f%%)" % [
			match_count, built_count, 100.0 * match_count / built_count,
			near_count, built_count, 100.0 * near_count / built_count])
		var keys: Array = miss_by.keys()
		keys.sort()
		var parts: PackedStringArray = []
		for k: Variant in keys:
			parts.append("%+d:%d" % [int(k), int(miss_by[k])])
		print("Measured - target: %s" % ", ".join(parts))
	if fallbacks > 0:
		print("Fallback builds: %d" % fallbacks)
	if not rejects.is_empty():
		print("Builder rejects: %s" % str(rejects))
	if failed > 0:
		print("FAILED levels: %d" % failed)
	quit(1 if failed > 0 else 0)


func _kinds_text(level: LevelData) -> String:
	var counts: Dictionary = {}
	var order: Array[String] = []
	for c: CatData in level.cats:
		if c.kind == CatData.Kind.NORMAL:
			continue
		var k: String = c.kind_name()
		if not counts.has(k):
			order.append(k)
		counts[k] = int(counts.get(k, 0)) + 1
	if order.is_empty():
		return "-"
	var parts: PackedStringArray = []
	for k: String in order:
		parts.append("%s:%d" % [k, int(counts[k])])
	return ",".join(parts)


func _obstacles(level: LevelData) -> int:
	var count: int = 0
	for v: int in level.cells:
		if v == LevelData.CELL_OBSTACLE:
			count += 1
	return count
