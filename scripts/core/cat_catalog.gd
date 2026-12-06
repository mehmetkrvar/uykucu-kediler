class_name CatCatalog
extends RefCounted

## Day 20 (design 9.1, 9.2, 9.3, EK B): static catalog of the first 40 collectible cats
## for the Cat Album: 27 Common, 9 Rare (rooms 1-9 signature cats), 2 Legendary and 2 Secret.
## Every user-facing string is a localization key in res://localization/strings.csv.

const SignatureCatsScript = preload("res://scripts/core/signature_cats.gd")

const TOTAL_COUNT: int = 40

enum Rarity { COMMON, RARE, LEGENDARY, SECRET }

const RARITY_KEYS: Array[String] = [
	"ALBUM_RARITY_COMMON",
	"ALBUM_RARITY_RARE",
	"ALBUM_RARITY_LEGENDARY",
	"ALBUM_RARITY_SECRET",
]

## Extra coat patterns and accessories beyond SignatureCats (rendered by CatView).
const PATTERN_TUXEDO: StringName = &"tuxedo"
const PATTERN_BOOTS: StringName = &"boots"
const PATTERN_STARS: StringName = &"stars"

const ACCESSORY_MOON: StringName = &"moon"
const ACCESSORY_STAR: StringName = &"star"
const ACCESSORY_BOW: StringName = &"bow"

const PERSONALITIES: Array[StringName] = [
	&"sleepy",
	&"curious",
	&"playful",
	&"shy",
	&"lazy",
	&"princess",
	&"greedy",
]

static var _entries_cache: Array[Dictionary] = []
static var _by_id_cache: Dictionary = {}


## All 40 catalog entries in album display order (Common 1-27, Rare 28-36, Legendary 37-38, Secret 39-40).
static func all() -> Array[Dictionary]:
	_ensure_built()
	var out: Array[Dictionary] = []
	for entry: Dictionary in _entries_cache:
		out.append(_copy_entry(entry))
	return out


## Ordered PackedStringArray of all 40 cat ids.
static func ids() -> PackedStringArray:
	_ensure_built()
	var out: PackedStringArray = PackedStringArray()
	for entry: Dictionary in _entries_cache:
		out.append(str(entry["id"]))
	return out


static func has_cat(cat_id: String) -> bool:
	_ensure_built()
	return _by_id_cache.has(cat_id)


## Returns a fresh copy of the catalog entry Dictionary for cat_id, or {} if unknown.
static func get_cat(cat_id: String) -> Dictionary:
	_ensure_built()
	if not _by_id_cache.has(cat_id):
		return {}
	return _copy_entry(_by_id_cache[cat_id] as Dictionary)


static func by_rarity(rarity: int) -> Array[Dictionary]:
	_ensure_built()
	var out: Array[Dictionary] = []
	for entry: Dictionary in _entries_cache:
		if int(entry["rarity"]) == rarity:
			out.append(_copy_entry(entry))
	return out


static func count_by_rarity(rarity: int) -> int:
	_ensure_built()
	var total: int = 0
	for entry: Dictionary in _entries_cache:
		if int(entry["rarity"]) == rarity:
			total += 1
	return total


## Maps themed rooms 0..8 to their Rare catalog ids ("rare_01".."rare_09"); "" for rooms without an album entry yet.
static func rare_id_for_room(room_index: int) -> String:
	if room_index < 0 or room_index >= 9:
		return ""
	return "rare_%02d" % (room_index + 1)


static func rarity_key(rarity: int) -> String:
	if rarity >= 0 and rarity < RARITY_KEYS.size():
		return RARITY_KEYS[rarity]
	return RARITY_KEYS[0]


static func personality_key(personality: StringName) -> String:
	return "PERS_%s" % String(personality).to_upper()


static func personality_desc_key(personality: StringName) -> String:
	return "PERS_%s_DESC" % String(personality).to_upper()


## Fresh visual look descriptor compatible with CatView.custom_look.
## When golden is true, returns the shimmering Golden Fur variant (design 9.4).
static func look(cat_id: String, golden: bool = false) -> Dictionary:
	_ensure_built()
	if not _by_id_cache.has(cat_id):
		return {}
	var entry: Dictionary = _by_id_cache[cat_id] as Dictionary
	var room_idx: int = int(entry.get("room_index", -1))
	var base: Dictionary
	if int(entry["rarity"]) == Rarity.RARE and room_idx >= 0:
		base = SignatureCatsScript.look(room_idx)
	else:
		base = _copy_look(entry["look"] as Dictionary)
	if golden:
		return _make_golden_look(base)
	return base


static func _make_golden_look(base: Dictionary) -> Dictionary:
	var out: Dictionary = _copy_look(base)
	out["fur"] = Color("#F8D476")
	out["pattern_color"] = Color("#D99B2E")
	if (out["pattern"] as StringName) == SignatureCatsScript.PATTERN_NONE:
		out["pattern"] = PATTERN_STARS
		out["pattern_color"] = Color("#FFF6D1")
	out["eyes"] = [Color("#C97B18"), Color("#C97B18")]
	out["golden"] = true
	return out


static func _copy_look(src: Dictionary) -> Dictionary:
	var src_eyes: Array = src.get("eyes", [Color("#4A3B32"), Color("#4A3B32")]) as Array
	var eyes_copy: Array[Color] = [src_eyes[0] as Color, src_eyes[1] as Color]
	var out: Dictionary = {
		"fur": src.get("fur", Color("#FFF6E5")) as Color,
		"pattern": src.get("pattern", SignatureCatsScript.PATTERN_NONE) as StringName,
		"pattern_color": src.get("pattern_color", Color("#CAA68C")) as Color,
		"eyes": eyes_copy,
		"accessory": src.get("accessory", SignatureCatsScript.ACCESSORY_NONE) as StringName,
		"ears": src.get("ears", SignatureCatsScript.EARS_NORMAL) as StringName,
		"tail": src.get("tail", SignatureCatsScript.TAIL_NORMAL) as StringName,
	}
	if bool(src.get("golden", false)):
		out["golden"] = true
	return out


static func _copy_entry(src: Dictionary) -> Dictionary:
	var out: Dictionary = {
		"id": str(src["id"]),
		"number": int(src["number"]),
		"rarity": int(src["rarity"]),
		"room_index": int(src["room_index"]),
		"name_key": str(src["name_key"]),
		"breed_key": str(src["breed_key"]),
		"personality": src["personality"] as StringName,
		"spot_key": str(src["spot_key"]),
		"fact_key": str(src["fact_key"]),
		"source_key": str(src["source_key"]),
		"look": _copy_look(src["look"] as Dictionary),
	}
	return out


static func _make_look(
	fur_hex: String,
	pattern: StringName = SignatureCatsScript.PATTERN_NONE,
	pattern_hex: String = "#8E7A6A",
	eye_l_hex: String = "#5B8A4E",
	eye_r_hex: String = "",
	accessory: StringName = SignatureCatsScript.ACCESSORY_NONE,
	ears: StringName = SignatureCatsScript.EARS_NORMAL,
	tail: StringName = SignatureCatsScript.TAIL_NORMAL
) -> Dictionary:
	var right_hex: String = eye_l_hex if eye_r_hex.is_empty() else eye_r_hex
	var eyes: Array[Color] = [Color(eye_l_hex), Color(right_hex)]
	return {
		"fur": Color(fur_hex),
		"pattern": pattern,
		"pattern_color": Color(pattern_hex),
		"eyes": eyes,
		"accessory": accessory,
		"ears": ears,
		"tail": tail,
	}


static func _ensure_built() -> void:
	if not _entries_cache.is_empty():
		return

	var P_NONE: StringName = SignatureCatsScript.PATTERN_NONE
	var P_PLUSH: StringName = SignatureCatsScript.PATTERN_PLUSH
	var P_TABBY: StringName = SignatureCatsScript.PATTERN_TABBY
	var P_CALICO: StringName = SignatureCatsScript.PATTERN_CALICO
	var P_MANE: StringName = SignatureCatsScript.PATTERN_MANE
	var P_POINTS: StringName = SignatureCatsScript.PATTERN_POINTS
	var P_SPOTS: StringName = SignatureCatsScript.PATTERN_SPOTS
	var A_NONE: StringName = SignatureCatsScript.ACCESSORY_NONE
	var E_NORM: StringName = SignatureCatsScript.EARS_NORMAL
	var E_FOLD: StringName = SignatureCatsScript.EARS_FOLDED
	var T_NORM: StringName = SignatureCatsScript.TAIL_NORMAL
	var T_FLUF: StringName = SignatureCatsScript.TAIL_FLUFFY
	var T_BOB: StringName = SignatureCatsScript.TAIL_BOBTAIL

	# 27 Common cats (EK B #1..27), three cozy companions per themed room 0..8.
	var common_defs: Array[Array] = [
		["common_01", 0, "BREED_TABBY", &"sleepy", "SPOT_WINDOWSILL",
			_make_look("#CFA986", P_TABBY, "#7B5B43", "#649452")],
		["common_02", 0, "BREED_GINGER", &"greedy", "SPOT_SOFA_CORNER",
			_make_look("#F4AD66", P_TABBY, "#CC722C", "#D49334")],
		["common_03", 0, "BREED_TUXEDO", &"princess", "SPOT_WOOL_RUG",
			_make_look("#4B4756", PATTERN_TUXEDO, "#FFFBF5", "#60A65E", "", ACCESSORY_BOW)],
		["common_04", 1, "BREED_CALICO", &"curious", "SPOT_KITCHEN_STOOL",
			_make_look("#FFF7EC", P_CALICO, "#E9964C", "#5E9654")],
		["common_05", 1, "BREED_BLACK", &"shy", "SPOT_WARM_OVEN",
			_make_look("#45404E", P_NONE, "#322E3A", "#E8B73E")],
		["common_06", 1, "BREED_FLUFFY", &"sleepy", "SPOT_BREAD_BASKET",
			_make_look("#FFF8F0", P_PLUSH, "#F4B4BE", "#639FD4", "", A_NONE, E_NORM, T_FLUF)],
		["common_07", 2, "BREED_SHORTHAIR", &"lazy", "SPOT_BOOKSHELF",
			_make_look("#A6A4AE", P_NONE, "#7D7A87", "#D69C3E")],
		["common_08", 2, "BREED_SPOTTED", &"playful", "SPOT_READING_CHAIR",
			_make_look("#EFE2CC", P_SPOTS, "#8B6950", "#5C985A")],
		["common_09", 2, "BREED_TABBY", &"curious", "SPOT_DESK_LAMP",
			_make_look("#9EA5B5", P_TABBY, "#5E667A", "#689E68")],
		["common_10", 3, "BREED_CREAM", &"sleepy", "SPOT_GARDEN_BENCH",
			_make_look("#F8E5C5", P_PLUSH, "#DFC195", "#C48A3B")],
		["common_11", 3, "BREED_TIGER_TABBY", &"playful", "SPOT_SUNNY_GRASS",
			_make_look("#E8A45E", P_TABBY, "#8B4E24", "#55924C")],
		["common_12", 3, "BREED_BICOLOR", &"curious", "SPOT_FLOWER_BED",
			_make_look("#8E6E58", PATTERN_BOOTS, "#FFFBF4", "#649E5A")],
		["common_13", 4, "BREED_TUXEDO", &"princess", "SPOT_OLD_TRUNK",
			_make_look("#6B6472", PATTERN_TUXEDO, "#FFFBF4", "#D89A3A")],
		["common_14", 4, "BREED_SPOTTED", &"greedy", "SPOT_CARDBOARD_BOX",
			_make_look("#E5C79C", P_SPOTS, "#9A6C44", "#B88438")],
		["common_15", 4, "BREED_SHORTHAIR", &"shy", "SPOT_BLANKET_PILE",
			_make_look("#B88962", P_TABBY, "#7A5236", "#649252")],
		["common_16", 5, "BREED_SHORTHAIR", &"lazy", "SPOT_FIREPLACE_MAT",
			_make_look("#5C625B", P_NONE, "#404640", "#B5BD4C")],
		["common_17", 5, "BREED_FLUFFY", &"sleepy", "SPOT_KNIT_BLANKET",
			_make_look("#DDA162", P_MANE, "#FBEAD0", "#CA8C36", "", A_NONE, E_NORM, T_FLUF)],
		["common_18", 5, "BREED_BLACK", &"shy", "SPOT_CABIN_WINDOW",
			_make_look("#3D425A", PATTERN_STARS, "#D6DDF5", "#6EBCE0")],
		["common_19", 6, "BREED_SHORTHAIR", &"lazy", "SPOT_STRAW_MAT",
			_make_look("#959BA8", P_PLUSH, "#737A8A", "#5BA89C")],
		["common_20", 6, "BREED_CREAM", &"greedy", "SPOT_HAMMOCK",
			_make_look("#F2C76E", P_TABBY, "#C98D32", "#5D9E60")],
		["common_21", 6, "BREED_SPOTTED", &"playful", "SPOT_PORCH_SWING",
			_make_look("#F7EFE2", P_SPOTS, "#C48A62", "#4BA6B2", "", A_NONE, E_NORM, T_BOB)],
		["common_22", 7, "BREED_FLUFFY", &"princess", "SPOT_BALCONY_CUSHION",
			_make_look("#F6D6CF", P_PLUSH, "#E0A89E", "#5A9862", "", ACCESSORY_BOW, E_NORM, T_FLUF)],
		["common_23", 7, "BREED_BICOLOR", &"playful", "SPOT_GERANIUM_POT",
			_make_look("#7C889B", PATTERN_BOOTS, "#FFFDF8", "#4D9EC4")],
		["common_24", 7, "BREED_CREAM", &"greedy", "SPOT_TEA_TABLE",
			_make_look("#F5DFCE", P_POINTS, "#C6947E", "#62A4C8", "", A_NONE, E_FOLD, T_FLUF)],
		["common_25", 8, "BREED_TABBY", &"curious", "SPOT_TATAMI_MAT",
			_make_look("#D8935A", P_TABBY, "#9C5528", "#C88E38")],
		["common_26", 8, "BREED_SIAMESE", &"princess", "SPOT_SHOJI_SUNBEAM",
			_make_look("#EEDCC8", P_POINTS, "#6E5240", "#54A4E2")],
		["common_27", 8, "BREED_SHORTHAIR", &"sleepy", "SPOT_WARM_FUTON",
			_make_look("#7D5845", P_PLUSH, "#5B3D2E", "#D8A13E")],
	]

	var num: int = 1
	for row: Array in common_defs:
		var cid: String = str(row[0])
		var upper: String = cid.to_upper()
		var entry: Dictionary = {
			"id": cid,
			"number": num,
			"rarity": Rarity.COMMON,
			"room_index": int(row[1]),
			"name_key": "CAT_%s_NAME" % upper,
			"breed_key": str(row[2]),
			"personality": row[3] as StringName,
			"spot_key": str(row[4]),
			"fact_key": "CAT_%s_FACT" % upper,
			"source_key": "ALBUM_SRC_COMMON",
			"look": row[5] as Dictionary,
		}
		_register(entry)
		num += 1

	# 9 Rare cats: signature cats of rooms 0..8 (reuse SignatureCats name_key and look).
	var rare_defs: Array[Array] = [
		[0, "BREED_FLUFFY", &"sleepy", "SPOT_SOFA_CORNER"],
		[1, "BREED_GINGER", &"greedy", "SPOT_BREAD_BASKET"],
		[2, "BREED_SCOTTISH_FOLD", &"curious", "SPOT_BOOKSHELF"],
		[3, "BREED_CALICO", &"playful", "SPOT_FLOWER_BED"],
		[4, "BREED_BRITISH_SHORTHAIR", &"princess", "SPOT_CARDBOARD_BOX"],
		[5, "BREED_NORWEGIAN_FOREST", &"lazy", "SPOT_FIREPLACE_MAT"],
		[6, "BREED_TABBY", &"lazy", "SPOT_HAMMOCK"],
		[7, "BREED_TURKISH_VAN", &"curious", "SPOT_WINDOWSILL"],
		[8, "BREED_JAPANESE_BOBTAIL", &"shy", "SPOT_WARM_FUTON"],
	]
	for row: Array in rare_defs:
		var r_idx: int = int(row[0])
		var cid: String = rare_id_for_room(r_idx)
		var upper: String = cid.to_upper()
		var entry: Dictionary = {
			"id": cid,
			"number": num,
			"rarity": Rarity.RARE,
			"room_index": r_idx,
			"name_key": SignatureCatsScript.name_key(r_idx),
			"breed_key": str(row[1]),
			"personality": row[2] as StringName,
			"spot_key": str(row[3]),
			"fact_key": "CAT_%s_FACT" % upper,
			"source_key": "ALBUM_SRC_RARE",
			"look": SignatureCatsScript.look(r_idx),
		}
		_register(entry)
		num += 1

	# 2 Legendary cats (EK B: Ay Kedisi / Moon Cat, Yıldız Tozu / Stardust).
	_register({
		"id": "legend_01",
		"number": num,
		"rarity": Rarity.LEGENDARY,
		"room_index": -1,
		"name_key": "CAT_LEGEND_01_NAME",
		"breed_key": "BREED_CELESTIAL",
		"personality": &"sleepy",
		"spot_key": "SPOT_MOONBEAM",
		"fact_key": "CAT_LEGEND_01_FACT",
		"source_key": "ALBUM_SRC_LEGEND",
		"look": _make_look("#E8E2F8", PATTERN_STARS, "#FFD98E", "#F2C452", "#F2C452", ACCESSORY_MOON, E_NORM, T_FLUF),
	})
	num += 1

	_register({
		"id": "legend_02",
		"number": num,
		"rarity": Rarity.LEGENDARY,
		"room_index": -1,
		"name_key": "CAT_LEGEND_02_NAME",
		"breed_key": "BREED_CELESTIAL",
		"personality": &"curious",
		"spot_key": "SPOT_STARRY_ROOF",
		"fact_key": "CAT_LEGEND_02_FACT",
		"source_key": "ALBUM_SRC_LEGEND",
		"look": _make_look("#6E6596", PATTERN_STARS, "#FFE9A8", "#7CD4F2", "#F2C452", ACCESSORY_STAR, E_NORM, T_FLUF),
	})
	num += 1

	# 2 Secret cats (EK B: Sonsuz Uyku / Endless Sleep, Sadık Bekçi / Faithful Keeper).
	_register({
		"id": "secret_01",
		"number": num,
		"rarity": Rarity.SECRET,
		"room_index": -1,
		"name_key": "CAT_SECRET_01_NAME",
		"breed_key": "BREED_MYTHIC",
		"personality": &"sleepy",
		"spot_key": "SPOT_CLOUD_PILLOW",
		"fact_key": "CAT_SECRET_01_FACT",
		"source_key": "ALBUM_SRC_SECRET",
		"look": _make_look("#D8E6FA", P_MANE, "#FFFDF8", "#9EC8F8", "#9EC8F8", ACCESSORY_MOON, E_NORM, T_FLUF),
	})
	num += 1

	_register({
		"id": "secret_02",
		"number": num,
		"rarity": Rarity.SECRET,
		"room_index": -1,
		"name_key": "CAT_SECRET_02_NAME",
		"breed_key": "BREED_MYTHIC",
		"personality": &"princess",
		"spot_key": "SPOT_LANTERN_STEP",
		"fact_key": "CAT_SECRET_02_FACT",
		"source_key": "ALBUM_SRC_SECRET",
		"look": _make_look("#F2D9AE", P_PLUSH, "#FFF6DE", "#E8A638", "#E8A638", ACCESSORY_STAR, E_NORM, T_FLUF),
	})


static func _register(entry: Dictionary) -> void:
	_entries_cache.append(entry)
	_by_id_cache[str(entry["id"])] = entry
