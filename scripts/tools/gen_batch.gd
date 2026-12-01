extends SceneTree
## Generates a batch of levels and prints stats (Day 6).
## godot --headless --path . --script res://scripts/tools/gen_batch.gd -- count=20 w=8 h=8 seed=1 obstacles=2 kinds=box:1,twin:1 tier=3 out=user://gen/


func _initialize() -> void:
	var opts: Dictionary = {}
	for a: String in OS.get_cmdline_user_args():
		var eq: int = a.find("=")
		if eq > 0:
			opts[a.substr(0, eq)] = a.substr(eq + 1)
	var count: int = int(opts.get("count", "10"))
	var base_seed: int = int(opts.get("seed", "1"))
	var out_dir: String = str(opts.get("out", ""))
	if not out_dir.is_empty():
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out_dir))

	var failed: int = 0
	var times: Array[int] = []
	var rejects: Dictionary = {}
	var recent: PackedStringArray = []
	for i: int in count:
		var p: GenParams = GenParams.new()
		p.seed = base_seed + i
		p.width = int(opts.get("w", "6"))
		p.height = int(opts.get("h", "6"))
		p.tier = int(opts.get("tier", "1"))
		p.obstacles = int(opts.get("obstacles", "0"))
		p.kinds = _parse_kinds(str(opts.get("kinds", "")))
		var lvl: LevelData = LevelGenerator.generate(p, recent)
		var st: Dictionary = LevelGenerator.last_stats
		var ms: int = int(st.get("ms", 0))
		times.append(ms)
		var rj: Dictionary = st.get("rejects", {})
		for k: Variant in rj.keys():
			rejects[k] = int(rejects.get(k, 0)) + int(rj[k])
		if lvl == null:
			failed += 1
			print("FAIL | seed=%d | attempts=%d | ms=%d | rejects=%s" % [p.seed, int(st.get("attempts", 0)), ms, str(rj)])
			continue
		recent.append(BoringFilter.signature(lvl))
		if recent.size() > 20:
			recent.remove_at(0)
		var areas: Array[int] = []
		for r: Rect2i in lvl.solution:
			areas.append(r.get_area())
		areas.sort()
		var kinds_found: Array[String] = []
		for c: CatData in lvl.cats:
			if c.kind != CatData.Kind.NORMAL:
				kinds_found.append(c.kind_name())
		print("OK   | %s | %dx%d | cats=%d | attempts=%d | ms=%d | areas=%s%s" % [
			lvl.id, lvl.width, lvl.height, lvl.cats.size(), int(st.get("attempts", 0)), ms,
			str(areas), (" | kinds=" + ",".join(kinds_found)) if not kinds_found.is_empty() else ""])
		if not out_dir.is_empty():
			var f: FileAccess = FileAccess.open(out_dir.path_join(lvl.id + ".json"), FileAccess.WRITE)
			if f != null:
				f.store_string(JSON.stringify(lvl.to_dict(), "\t"))

	var total: int = 0
	var mx: int = 0
	for t: int in times:
		total += t
		mx = maxi(mx, t)
	print("gen_batch: %d/%d ok | avg %d ms | max %d ms | rejects %s" % [
		count - failed, count, total / maxi(times.size(), 1), mx, str(rejects)])
	quit(1 if failed > 0 else 0)


func _parse_kinds(s: String) -> Dictionary:
	var d: Dictionary = {}
	if s.is_empty():
		return d
	for part: String in s.split(","):
		var kv: PackedStringArray = part.split(":")
		if kv.size() == 2:
			d[kv[0].strip_edges()] = int(kv[1])
	return d
