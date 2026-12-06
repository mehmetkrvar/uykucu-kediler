class_name CatHouseCatalog
extends RefCounted

## Day 21 (design 10.2, 10.5): static catalog for the Cat House's first two rooms
## (Living Room and Bedroom), each with 10 furniture slots x 4 style options (80 items total).
## Prices span 150-2500 fish (starter pieces are free so the house starts cozy).

const ROOM_LIVING: String = "living_room"
const ROOM_BEDROOM: String = "bedroom"
const ROOM_ORDER: Array[String] = [ROOM_LIVING, ROOM_BEDROOM]

const SLOTS: Array[String] = [
	"sofa",
	"rug",
	"lamp",
	"curtain",
	"plant",
	"cat_bed",
	"scratcher",
	"shelf",
	"painting",
	"toy",
]

const OPTIONS_PER_SLOT: int = 4

const STYLE_KEYS: Array[String] = [
	"HOUSE_STYLE_0",   # Cozy Classic
	"HOUSE_STYLE_1",   # Pastel Meadow
	"HOUSE_STYLE_2",   # Nordic Wood
	"HOUSE_STYLE_3",   # Starry Velvet
]

const BEDROOM_UNLOCK_COMFORT: int = 30
const BEDROOM_UNLOCK_LEVEL: int = 101   # Day 24 fix: the Cat House itself opens at level 41 (FeatureUnlocks)
const BEDROOM_UNLOCK_PRICE: int = 250

const _STARTER_OWNED: PackedStringArray = [
	"living_room_sofa_0",
	"living_room_rug_0",
	"living_room_lamp_0",
]

## Style color sets (primary, secondary, accent) per room & style 0..3.
const _LIVING_PALETTES: Array[Dictionary] = [
	{"primary": Color("#D99B72"), "secondary": Color("#F5DFC6"), "accent": Color("#8A5D44")}, # Classic warm terracotta
	{"primary": Color("#F2A6B8"), "secondary": Color("#CFEAD9"), "accent": Color("#F7D88A")}, # Pastel meadow
	{"primary": Color("#8FAAC2"), "secondary": Color("#E8D6BE"), "accent": Color("#637B91")}, # Nordic wood & slate
	{"primary": Color("#6F5C9A"), "secondary": Color("#F5D382"), "accent": Color("#A98CE0")}, # Starry velvet
]

const _BEDROOM_PALETTES: Array[Dictionary] = [
	{"primary": Color("#C99684"), "secondary": Color("#F7E7D4"), "accent": Color("#7D584B")}, # Warm linen
	{"primary": Color("#B8D9B4"), "secondary": Color("#FCE8D8"), "accent": Color("#EFA3B8")}, # Sage & blush
	{"primary": Color("#A2B7C8"), "secondary": Color("#EFE3CE"), "accent": Color("#6A7F94")}, # Cloud nordic
	{"primary": Color("#5B4E8A"), "secondary": Color("#FFE096"), "accent": Color("#9A82D4")}, # Midnight velvet
]

## Base price & comfort per slot across the 4 styles (0..3).
## Prices remain within GDD 10.2's 150-2500 fish window (starter 3 items in Living Room and
## bedroom starter bed are overridden to 0).
## Day 27 balance: upper styles about 12 % / 22 % cheaper so a free player fills both rooms in about
## 9 months (design 14.4, EconomyModel); still 150 - 2,500 fish (design 14.3).
const _SLOT_SPECS: Dictionary = {
	"sofa":      {"prices": [250, 550, 950, 1950], "comfort": [8, 16, 24, 36]},
	"rug":       {"prices": [150, 350, 650, 1250],  "comfort": [6, 12, 18, 28]},
	"lamp":      {"prices": [150, 320, 600, 1150],  "comfort": [6, 12, 18, 28]},
	"curtain":   {"prices": [180, 380, 700, 1300],  "comfort": [7, 13, 20, 30]},
	"plant":     {"prices": [150, 300, 580, 1100],  "comfort": [7, 13, 19, 28]},
	"cat_bed":   {"prices": [200, 450, 850, 1650],  "comfort": [10, 18, 26, 36]},
	"scratcher": {"prices": [220, 480, 880, 1700], "comfort": [9, 17, 25, 34]},
	"shelf":     {"prices": [180, 400, 750, 1400],  "comfort": [7, 14, 21, 30]},
	"painting":  {"prices": [160, 360, 690, 1300],  "comfort": [6, 13, 20, 29]},
	"toy":       {"prices": [150, 280, 530, 1000],  "comfort": [8, 14, 20, 28]},
}

static var _items_by_id: Dictionary = {}
static var _items_by_room: Dictionary = {}


static func rooms() -> Array[String]:
	return ROOM_ORDER.duplicate()


static func room_name_key(room_id: String) -> String:
	if room_id == ROOM_BEDROOM:
		return "HOUSE_ROOM_BEDROOM"
	return "HOUSE_ROOM_LIVING"


static func slot_name_key(room_id: String, slot: String) -> String:
	if room_id == ROOM_BEDROOM and slot == "sofa":
		return "HOUSE_SLOT_BED"
	return "HOUSE_SLOT_%s" % slot.to_upper()


static func style_name_key(style: int) -> String:
	if style >= 0 and style < STYLE_KEYS.size():
		return STYLE_KEYS[style]
	return STYLE_KEYS[0]


static func item_id_for(room_id: String, slot: String, style: int) -> String:
	return "%s_%s_%d" % [room_id, slot, style]


static func has_item(item_id: String) -> bool:
	_ensure_built()
	return _items_by_id.has(item_id)


static func get_item(item_id: String) -> Dictionary:
	_ensure_built()
	if not _items_by_id.has(item_id):
		return {}
	return _copy_item(_items_by_id[item_id] as Dictionary)


static func items_for_room(room_id: String) -> Array[Dictionary]:
	_ensure_built()
	var out: Array[Dictionary] = []
	if not _items_by_room.has(room_id):
		return out
	for item: Dictionary in (_items_by_room[room_id] as Array):
		out.append(_copy_item(item))
	return out


static func items_for_slot(room_id: String, slot: String) -> Array[Dictionary]:
	_ensure_built()
	var out: Array[Dictionary] = []
	for style: int in range(OPTIONS_PER_SLOT):
		var iid: String = item_id_for(room_id, slot, style)
		if _items_by_id.has(iid):
			out.append(_copy_item(_items_by_id[iid] as Dictionary))
	return out


static func total_item_count() -> int:
	_ensure_built()
	return _items_by_id.size()


static func starter_owned() -> PackedStringArray:
	return _STARTER_OWNED.duplicate()


static func starter_equipped(room_id: String) -> Dictionary:
	if room_id == ROOM_LIVING:
		return {
			"sofa": "living_room_sofa_0",
			"rug": "living_room_rug_0",
			"lamp": "living_room_lamp_0",
		}
	if room_id == ROOM_BEDROOM:
		return {
			"sofa": "bedroom_sofa_0",
		}
	return {}


static func _ensure_built() -> void:
	if not _items_by_id.is_empty():
		return
	for room_id: String in ROOM_ORDER:
		var list: Array[Dictionary] = []
		var palettes: Array[Dictionary] = _BEDROOM_PALETTES if room_id == ROOM_BEDROOM else _LIVING_PALETTES
		for slot: String in SLOTS:
			var spec: Dictionary = _SLOT_SPECS[slot] as Dictionary
			var prices: Array = spec["prices"] as Array
			var comforts: Array = spec["comfort"] as Array
			for style: int in range(OPTIONS_PER_SLOT):
				var iid: String = item_id_for(room_id, slot, style)
				var is_free_starter: bool = _STARTER_OWNED.has(iid) or iid == "bedroom_sofa_0"
				var price: int = 0 if is_free_starter else int(prices[style])
				var pal: Dictionary = palettes[style]
				var entry: Dictionary = {
					"id": iid,
					"room_id": room_id,
					"slot": slot,
					"style": style,
					"price": price,
					"comfort": int(comforts[style]),
					"starter": is_free_starter,
					"primary": pal["primary"] as Color,
					"secondary": pal["secondary"] as Color,
					"accent": pal["accent"] as Color,
				}
				_items_by_id[iid] = entry
				list.append(entry)
		_items_by_room[room_id] = list


static func _copy_item(src: Dictionary) -> Dictionary:
	return {
		"id": str(src["id"]),
		"room_id": str(src["room_id"]),
		"slot": str(src["slot"]),
		"style": int(src["style"]),
		"price": int(src["price"]),
		"comfort": int(src["comfort"]),
		"starter": bool(src["starter"]),
		"primary": src["primary"] as Color,
		"secondary": src["secondary"] as Color,
		"accent": src["accent"] as Color,
	}
