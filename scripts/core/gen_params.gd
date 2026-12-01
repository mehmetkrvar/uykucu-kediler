class_name GenParams
extends RefCounted

## Parameters for deterministic Day 6 level generation.

@warning_ignore("shadowed_global_identifier")
var seed: int = 0
var width: int = 6
var height: int = 6
var tier: int = 1
var id: String = "" # default "gen_<seed>"
var obstacles: int = 0
var mask_rows: PackedStringArray = PackedStringArray() # optional shape: "." playable, "_" void; size must match width/height
var kinds: Dictionary = {} # kind name -> count (box/long/grumpy/social/window/sleepy/mystery = cats; twin/mirror/kitten = pairs)
var min_area: int = 1
var max_area: int = 9
var require_kind_relevance: bool = true # with kinds: turning special cats into normal ones must give > 1 solution
var max_attempts: int = 300


func to_dict() -> Dictionary:
	var rows_out: Array[String] = []
	for row: String in mask_rows:
		rows_out.append(row)
	return {
		"seed": seed,
		"width": width,
		"height": height,
		"tier": tier,
		"id": id,
		"obstacles": obstacles,
		"mask_rows": rows_out,
		"kinds": _copy_kinds(kinds),
		"min_area": min_area,
		"max_area": max_area,
		"require_kind_relevance": require_kind_relevance,
		"max_attempts": max_attempts,
	}


static func from_dict(d: Dictionary) -> GenParams:
	var p: GenParams = new()
	p.seed = int(d.get("seed", 0))
	p.width = int(d.get("width", 6))
	p.height = int(d.get("height", 6))
	p.tier = int(d.get("tier", 1))
	var raw_id: Variant = d.get("id", "")
	p.id = str(raw_id) if raw_id != null else ""
	p.obstacles = int(d.get("obstacles", 0))

	var raw_mask: Variant = d.get("mask_rows", null)
	if raw_mask is PackedStringArray:
		p.mask_rows = (raw_mask as PackedStringArray).duplicate()
	elif raw_mask is Array:
		var arr: Array = raw_mask as Array
		var rows: PackedStringArray = PackedStringArray()
		for item: Variant in arr:
			rows.append(str(item))
		p.mask_rows = rows

	var raw_kinds: Variant = d.get("kinds", null)
	if raw_kinds is Dictionary:
		p.kinds = _copy_kinds(raw_kinds as Dictionary)

	p.min_area = int(d.get("min_area", 1))
	p.max_area = int(d.get("max_area", 9))
	p.require_kind_relevance = bool(d.get("require_kind_relevance", true))
	p.max_attempts = int(d.get("max_attempts", 300))
	return p


func duplicate_params() -> GenParams:
	return _clone(self)


static func _clone(src: GenParams) -> GenParams:
	var copy: GenParams = new()
	copy.seed = src.seed
	copy.width = src.width
	copy.height = src.height
	copy.tier = src.tier
	copy.id = src.id
	copy.obstacles = src.obstacles
	copy.mask_rows = src.mask_rows.duplicate()
	copy.kinds = _copy_kinds(src.kinds)
	copy.min_area = src.min_area
	copy.max_area = src.max_area
	copy.require_kind_relevance = src.require_kind_relevance
	copy.max_attempts = src.max_attempts
	return copy


static func _copy_kinds(src: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for key: Variant in src.keys():
		var k_str: String = str(key)
		var val: Variant = src[key]
		if val is int or val is float:
			out[k_str] = int(val)
		elif val is Dictionary:
			out[k_str] = (val as Dictionary).duplicate(true)
		elif val is Array:
			out[k_str] = (val as Array).duplicate(true)
		else:
			out[k_str] = val
	return out
