class_name SignatureCats
extends RefCounted

## Day 16 (design 8.1, 8.6, 9.1, EK A, EK B): static data and save helpers for the
## 24 room signature cats. Each room has its own signature cat that appears as a
## cosmetic guest on generated non-finale boards and joins the album when the
## room finale is solved.

const SAVE_KEY: String = "signature_cats"

const PATTERN_NONE: StringName = &""
const PATTERN_PLUSH: StringName = &"plush"
const PATTERN_TABBY: StringName = &"tabby"
const PATTERN_CALICO: StringName = &"calico"
const PATTERN_MANE: StringName = &"mane"
const PATTERN_VAN: StringName = &"van"
const PATTERN_POINTS: StringName = &"points"
const PATTERN_SPOTS: StringName = &"spots"

const ACCESSORY_NONE: StringName = &""
const ACCESSORY_GLASSES: StringName = &"glasses"
const ACCESSORY_DAISY: StringName = &"daisy"
const ACCESSORY_CROWN: StringName = &"crown"
const ACCESSORY_SCARF: StringName = &"scarf"
const ACCESSORY_PETAL: StringName = &"petal"

const EARS_NORMAL: StringName = &"normal"
const EARS_FOLDED: StringName = &"folded"

const TAIL_NORMAL: StringName = &"normal"
const TAIL_FLUFFY: StringName = &"fluffy"
const TAIL_AUBURN: StringName = &"auburn"
const TAIL_BOBTAIL: StringName = &"bobtail"

## 24 entries (rooms 0..23, matching Rooms.ROOM_COUNT and EK A / EK B NADIR list).
## Rooms 0..8 carry full coats, patterns, eyes, ears, tails and small accessories;
## rooms 9..23 carry their EK B coat looks (accessories arrive with their rooms).
const _LOOKS: Array[Dictionary] = [
	{ # 0 Living Room — Pamuk (white, chubby, pink nose)
		"fur": Color("#FFFBF4"),
		"pattern": PATTERN_PLUSH,
		"pattern_color": Color("#F49AA8"),
		"eyes": [Color("#4A3B32"), Color("#4A3B32")],
		"accessory": ACCESSORY_NONE,
		"ears": EARS_NORMAL,
		"tail": TAIL_FLUFFY,
	},
	{ # 1 Kitchen — Tarcin / Cinnamon (ginger tabby)
		"fur": Color("#F2A85C"),
		"pattern": PATTERN_TABBY,
		"pattern_color": Color("#C76D2C"),
		"eyes": [Color("#5B8A4E"), Color("#5B8A4E")],
		"accessory": ACCESSORY_NONE,
		"ears": EARS_NORMAL,
		"tail": TAIL_NORMAL,
	},
	{ # 2 Library — Profesor / Professor (grey Scottish Fold, folded ears, round glasses)
		"fur": Color("#B6BAC8"),
		"pattern": PATTERN_NONE,
		"pattern_color": Color("#8E93A6"),
		"eyes": [Color("#D89A3E"), Color("#D89A3E")],
		"accessory": ACCESSORY_GLASSES,
		"ears": EARS_FOLDED,
		"tail": TAIL_NORMAL,
	},
	{ # 3 Garden — Papatya / Daisy (calico, a daisy behind the ear)
		"fur": Color("#FFF8EE"),
		"pattern": PATTERN_CALICO,
		"pattern_color": Color("#E8964A"),
		"eyes": [Color("#5B9654"), Color("#5B9654")],
		"accessory": ACCESSORY_DAISY,
		"ears": EARS_NORMAL,
		"tail": TAIL_NORMAL,
	},
	{ # 4 Attic — Kutu Kral / Box King (blue-grey British Shorthair, tiny crown)
		"fur": Color("#9AA6BC"),
		"pattern": PATTERN_PLUSH,
		"pattern_color": Color("#7D899E"),
		"eyes": [Color("#DF9A3A"), Color("#DF9A3A")],
		"accessory": ACCESSORY_CROWN,
		"ears": EARS_NORMAL,
		"tail": TAIL_FLUFFY,
	},
	{ # 5 Winter Cabin — Kardan / Snowy (fluffy grey-white Norwegian Forest, mane, red scarf)
		"fur": Color("#DFE3EC"),
		"pattern": PATTERN_MANE,
		"pattern_color": Color("#FFFBF5"),
		"eyes": [Color("#5892AD"), Color("#5892AD")],
		"accessory": ACCESSORY_SCARF,
		"ears": EARS_NORMAL,
		"tail": TAIL_FLUFFY,
	},
	{ # 6 Beach House — Dalga / Wave (sand tabby, turquoise eyes)
		"fur": Color("#ECD4A9"),
		"pattern": PATTERN_TABBY,
		"pattern_color": Color("#C49B63"),
		"eyes": [Color("#36B2B8"), Color("#36B2B8")],
		"accessory": ACCESSORY_NONE,
		"ears": EARS_NORMAL,
		"tail": TAIL_NORMAL,
	},
	{ # 7 Istanbul Balcony — Van Kedisi / Van Cat (white, one blue & one amber eye, auburn tail)
		"fur": Color("#FFFDF8"),
		"pattern": PATTERN_VAN,
		"pattern_color": Color("#C86C3C"),
		"eyes": [Color("#4AA6E8"), Color("#E69D32")],
		"accessory": ACCESSORY_NONE,
		"ears": EARS_NORMAL,
		"tail": TAIL_AUBURN,
	},
	{ # 8 Kyoto House — Sakura (white-red-black Japanese Bobtail, pom-pom tail, petal)
		"fur": Color("#FFFBF5"),
		"pattern": PATTERN_CALICO,
		"pattern_color": Color("#DE6848"),
		"eyes": [Color("#C8863C"), Color("#C8863C")],
		"accessory": ACCESSORY_PETAL,
		"ears": EARS_NORMAL,
		"tail": TAIL_BOBTAIL,
	},
	{ # 9 Paris Rooftop Studio — Bereli / Beret (Chartreux)
		"fur": Color("#8D99AE"),
		"pattern": PATTERN_NONE,
		"pattern_color": Color("#707C91"),
		"eyes": [Color("#D89432"), Color("#D89432")],
		"accessory": ACCESSORY_NONE,
		"ears": EARS_NORMAL,
		"tail": TAIL_NORMAL,
	},
	{ # 10 Marrakesh Courtyard — Kum / Sand (Abyssinian)
		"fur": Color("#D9A26B"),
		"pattern": PATTERN_TABBY,
		"pattern_color": Color("#A86D3A"),
		"eyes": [Color("#6E9E52"), Color("#6E9E52")],
		"accessory": ACCESSORY_NONE,
		"ears": EARS_NORMAL,
		"tail": TAIL_NORMAL,
	},
	{ # 11 Nordic Forest House — Yosun / Moss (Maine Coon)
		"fur": Color("#B89A7C"),
		"pattern": PATTERN_MANE,
		"pattern_color": Color("#E8DBC8"),
		"eyes": [Color("#629456"), Color("#629456")],
		"accessory": ACCESSORY_NONE,
		"ears": EARS_NORMAL,
		"tail": TAIL_FLUFFY,
	},
	{ # 12 Venice House — Maske / Mask (Siamese)
		"fur": Color("#F5E8D3"),
		"pattern": PATTERN_POINTS,
		"pattern_color": Color("#6B5041"),
		"eyes": [Color("#52A2E6"), Color("#52A2E6")],
		"accessory": ACCESSORY_NONE,
		"ears": EARS_NORMAL,
		"tail": TAIL_NORMAL,
	},
	{ # 13 Cappadocia Cave — Ankara Kedisi / Ankara Cat (long-haired white Turkish Angora)
		"fur": Color("#FFFDF9"),
		"pattern": PATTERN_MANE,
		"pattern_color": Color("#F4ECE4"),
		"eyes": [Color("#65B2A8"), Color("#65B2A8")],
		"accessory": ACCESSORY_NONE,
		"ears": EARS_NORMAL,
		"tail": TAIL_FLUFFY,
	},
	{ # 14 New York Loft — Duman / Smoke (Russian Blue)
		"fur": Color("#92A1B5"),
		"pattern": PATTERN_NONE,
		"pattern_color": Color("#77879C"),
		"eyes": [Color("#54B272"), Color("#54B272")],
		"accessory": ACCESSORY_NONE,
		"ears": EARS_NORMAL,
		"tail": TAIL_NORMAL,
	},
	{ # 15 Jaipur Pink Palace — Mucevher / Jewel (Bengal)
		"fur": Color("#EBB86B"),
		"pattern": PATTERN_SPOTS,
		"pattern_color": Color("#9A5E2A"),
		"eyes": [Color("#5CA45E"), Color("#5CA45E")],
		"accessory": ACCESSORY_NONE,
		"ears": EARS_NORMAL,
		"tail": TAIL_NORMAL,
	},
	{ # 16 Amazon Treehouse — Benek / Speckle (Ocicat)
		"fur": Color("#DFC098"),
		"pattern": PATTERN_SPOTS,
		"pattern_color": Color("#8E6342"),
		"eyes": [Color("#CFA03A"), Color("#CFA03A")],
		"accessory": ACCESSORY_NONE,
		"ears": EARS_NORMAL,
		"tail": TAIL_NORMAL,
	},
	{ # 17 Northern Lights Igloo — Aurora (Siberian)
		"fur": Color("#DDE4EE"),
		"pattern": PATTERN_MANE,
		"pattern_color": Color("#F6FAFF"),
		"eyes": [Color("#5CB8C4"), Color("#5CB8C4")],
		"accessory": ACCESSORY_NONE,
		"ears": EARS_NORMAL,
		"tail": TAIL_FLUFFY,
	},
	{ # 18 Night Train — Bilet / Ticket (classic tabby conductor)
		"fur": Color("#C6B19A"),
		"pattern": PATTERN_TABBY,
		"pattern_color": Color("#7E6854"),
		"eyes": [Color("#C8953E"), Color("#C8953E")],
		"accessory": ACCESSORY_NONE,
		"ears": EARS_NORMAL,
		"tail": TAIL_NORMAL,
	},
	{ # 19 Lighthouse — Fener / Lantern (orange Maine Coon)
		"fur": Color("#EE9B52"),
		"pattern": PATTERN_MANE,
		"pattern_color": Color("#FCE6C8"),
		"eyes": [Color("#D89436"), Color("#D89436")],
		"accessory": ACCESSORY_NONE,
		"ears": EARS_NORMAL,
		"tail": TAIL_FLUFFY,
	},
	{ # 20 Cloud Castle — Pamukbulut / Cloudpuff (Ragdoll)
		"fur": Color("#FBF7F2"),
		"pattern": PATTERN_POINTS,
		"pattern_color": Color("#9FA8BE"),
		"eyes": [Color("#62AEEC"), Color("#62AEEC")],
		"accessory": ACCESSORY_NONE,
		"ears": EARS_NORMAL,
		"tail": TAIL_FLUFFY,
	},
	{ # 21 Star Observatory — Takimyildiz / Constellation (dark star-spotted coat)
		"fur": Color("#645D7A"),
		"pattern": PATTERN_SPOTS,
		"pattern_color": Color("#FFF4D4"),
		"eyes": [Color("#F0C052"), Color("#F0C052")],
		"accessory": ACCESSORY_NONE,
		"ears": EARS_NORMAL,
		"tail": TAIL_NORMAL,
	},
	{ # 22 Moon Base — Astronot / Astronaut (Sphynx)
		"fur": Color("#E9C7C4"),
		"pattern": PATTERN_NONE,
		"pattern_color": Color("#D2A8A8"),
		"eyes": [Color("#7FB8D8"), Color("#7FB8D8")],
		"accessory": ACCESSORY_NONE,
		"ears": EARS_NORMAL,
		"tail": TAIL_NORMAL,
	},
	{ # 23 Dream Palace — Ninni / Lullaby (moonlight coat)
		"fur": Color("#EFE9FA"),
		"pattern": PATTERN_POINTS,
		"pattern_color": Color("#C7B6E8"),
		"eyes": [Color("#E8BC5A"), Color("#E8BC5A")],
		"accessory": ACCESSORY_NONE,
		"ears": EARS_NORMAL,
		"tail": TAIL_FLUFFY,
	},
]


## Localization key "SIG_1".."SIG_24" for the room's signature cat; wraps like Rooms.
static func name_key(room_index: int) -> String:
	return "SIG_%d" % (posmod(room_index, Rooms.ROOM_COUNT) + 1)


## Returns a fresh visual descriptor Dictionary for the room's signature cat:
## {"fur": Color, "pattern": StringName, "pattern_color": Color,
##  "eyes": [Color, Color], "accessory": StringName, "ears": StringName, "tail": StringName}
static func look(room_index: int) -> Dictionary:
	var idx: int = posmod(room_index, _LOOKS.size())
	var src: Dictionary = _LOOKS[idx]
	var src_eyes: Array = src["eyes"] as Array
	var eyes_copy: Array[Color] = [src_eyes[0] as Color, src_eyes[1] as Color]
	return {
		"fur": src["fur"] as Color,
		"pattern": src["pattern"] as StringName,
		"pattern_color": src["pattern_color"] as Color,
		"eyes": eyes_copy,
		"accessory": src["accessory"] as StringName,
		"ears": src["ears"] as StringName,
		"tail": src["tail"] as StringName,
	}


## Deterministic index into level.cats for the room's cosmetic guest cat, or -1.
## Applies to generated non-finale levels (level_number > 5, not finale) that have at
## least one NORMAL cat. Uses LevelPlan.fnv1a_32 so every device picks the same cat.
static func guest_cat_index(level: LevelData, level_number: int) -> int:
	if level == null:
		return -1
	if level_number <= LevelPlan.TUTORIAL_SIZES.size():
		return -1
	if level.tag == "finale" or LevelPlan.level_tag(level_number) == "finale":
		return -1
	var normal_indices: Array[int] = []
	for i: int in range(level.cats.size()):
		var c: CatData = level.cats[i]
		if c != null and c.kind == CatData.Kind.NORMAL:
			normal_indices.append(i)
	if normal_indices.is_empty():
		return -1
	var h: int = LevelPlan.fnv1a_32("sleepycats|signature_guest|%d" % level_number)
	var pick: int = posmod(h, normal_indices.size())
	return normal_indices[pick]


## True when the signature cat for room_index (0..23) has been won and saved.
static func has_won(room_index: int) -> bool:
	if room_index < 0 or room_index >= Rooms.ROOM_COUNT:
		return false
	return won_rooms().has(room_index)


## Records room_index (0..23) as won in SaveManager under SAVE_KEY (idempotent).
static func mark_won(room_index: int) -> void:
	if room_index < 0 or room_index >= Rooms.ROOM_COUNT:
		return
	var sm: Node = _save_manager()
	if sm == null or not sm.has_method("get_value") or not sm.has_method("set_value"):
		return
	var rooms_won: Array[int] = won_rooms()
	if rooms_won.has(room_index):
		return
	rooms_won.append(room_index)
	rooms_won.sort()
	sm.call("set_value", SAVE_KEY, rooms_won)


## Returns all won room indices (0..23) from SaveManager as a sorted Array[int].
static func won_rooms() -> Array[int]:
	var out: Array[int] = []
	var sm: Node = _save_manager()
	if sm == null or not sm.has_method("get_value"):
		return out
	var raw: Variant = sm.call("get_value", SAVE_KEY, [])
	if not (raw is Array):
		return out
	for item: Variant in (raw as Array):
		if item is int or item is float:
			var idx: int = int(item)
			if idx >= 0 and idx < Rooms.ROOM_COUNT and not out.has(idx):
				out.append(idx)
	out.sort()
	return out


static func _save_manager() -> Node:
	var loop: MainLoop = Engine.get_main_loop()
	if loop is SceneTree:
		var tree: SceneTree = loop as SceneTree
		if tree.root != null:
			return tree.root.get_node_or_null(^"SaveManager")
	return null
