class_name RoomTheme
extends RefCounted

## Day 14 (design 8.1 / EK A): what each room looks and sounds like on the board.
## Pure static data, no nodes. Rooms without their own entry yet use the Living Room look
## (Day 16 fills in rooms 3-9). Every function accepts any room index (wraps like Rooms).

const FLOOR_PARQUET: StringName = &"parquet"
const FLOOR_CHECKER: StringName = &"checker"

const OBSTACLE_PLANT: StringName = &"plant"
const OBSTACLE_TEAPOT: StringName = &"teapot"
const OBSTACLE_CUP: StringName = &"cup"

const EFFECT_NONE: StringName = &""
const EFFECT_STEAM: StringName = &"steam"

const INSTRUMENT_PIANO: StringName = &"piano"
const INSTRUMENT_GUITAR: StringName = &"guitar"

const PERCUSSION_NONE: StringName = &""
const PERCUSSION_SPOON: StringName = &"spoon"

const SFX_OBSTACLE_LEAF: StringName = &"obstacle_leaf"
const SFX_OBSTACLE_CLINK: StringName = &"obstacle_clink"

## floor_day / floor_night: [base, alternate] tile colours. The base is close to Palette "grid" so blankets,
## cats and badges keep their contrast; the alternate is the second plank / tile tone.
const _THEMES: Array[Dictionary] = [
	{ # 0 Living Room: wooden parquet, potted plant, piano.
		"floor": FLOOR_PARQUET,
		"floor_day": [Color("#F3E3CC"), Color("#F0DDC3")],
		"floor_night": [Color("#3A3155"), Color("#372F51")],
		"obstacles": [OBSTACLE_PLANT],
		"effect": EFFECT_NONE,
		"instrument": INSTRUMENT_PIANO,
		"percussion": PERCUSSION_NONE,
	},
	{ # 1 Kitchen: soft black-and-white tiles (cream + warm taupe, never harsh), teapot and cup, steam,
		# guitar with little spoon clinks.
		"floor": FLOOR_CHECKER,
		"floor_day": [Color("#F7EDE0"), Color("#E4D8CB")],
		"floor_night": [Color("#3B3352"), Color("#2F2843")],
		"obstacles": [OBSTACLE_TEAPOT, OBSTACLE_CUP],
		"effect": EFFECT_STEAM,
		"instrument": INSTRUMENT_GUITAR,
		"percussion": PERCUSSION_SPOON,
	},
]


static func _theme(room_index: int) -> Dictionary:
	var i: int = posmod(room_index, Rooms.ROOM_COUNT)
	if i < _THEMES.size():
		return _THEMES[i]
	return _THEMES[0]


## True when the room has its own entry (false = it borrows the Living Room look for now).
static func has_theme(room_index: int) -> bool:
	return posmod(room_index, Rooms.ROOM_COUNT) < _THEMES.size()


static func floor_style(room_index: int) -> StringName:
	return StringName(_theme(room_index)["floor"])


## [base, alternate] floor colours for day or night.
static func floor_colors(room_index: int, is_night: bool) -> PackedColorArray:
	var pair: Array = _theme(room_index)["floor_night" if is_night else "floor_day"]
	return PackedColorArray([pair[0], pair[1]])


static func obstacle_styles(room_index: int) -> Array[StringName]:
	var out: Array[StringName] = []
	for s: Variant in _theme(room_index)["obstacles"]:
		out.append(StringName(s))
	return out


## Deterministic style for the obstacle on a cell (same board -> same picture on every device).
static func obstacle_style_at(room_index: int, cell: Vector2i) -> StringName:
	var styles: Array[StringName] = obstacle_styles(room_index)
	if styles.size() == 1:
		return styles[0]
	var h: int = posmod(cell.x * 73856093 ^ cell.y * 19349663, 1 << 20)
	return styles[h % styles.size()]


static func effect(room_index: int) -> StringName:
	return StringName(_theme(room_index)["effect"])


static func instrument(room_index: int) -> StringName:
	return StringName(_theme(room_index)["instrument"])


static func percussion(room_index: int) -> StringName:
	return StringName(_theme(room_index)["percussion"])


## Sound for tapping an obstacle of this style: leaves rustle, porcelain clinks.
static func obstacle_tap_sfx(style: StringName) -> StringName:
	if style == OBSTACLE_TEAPOT or style == OBSTACLE_CUP:
		return SFX_OBSTACLE_CLINK
	return SFX_OBSTACLE_LEAF
