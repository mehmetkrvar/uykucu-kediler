class_name RoomTheme
extends RefCounted

## Day 14 / Day 16 (design 8.1 / EK A): what each room looks and sounds like on the board.
## Pure static data, no nodes. Rooms 1-9 have their own entry; later rooms borrow the Living Room look
## until their day comes. Every function accepts any room index (wraps like Rooms).

const FLOOR_PARQUET: StringName = &"parquet"     # Living Room, Attic (old planks, other colours)
const FLOOR_CHECKER: StringName = &"checker"     # Kitchen tiles
const FLOOR_CARPET: StringName = &"carpet"       # Library: soft burgundy carpet with a woven border feel
const FLOOR_GRASS: StringName = &"grass"         # Garden: lawn with tiny blade marks
const FLOOR_KNIT: StringName = &"knit"           # Winter Cabin: knitted rug (cable / zigzag stitch)
const FLOOR_STRAW: StringName = &"straw"         # Beach House: woven straw mat
const FLOOR_TILE: StringName = &"tile"           # Istanbul Balcony: patterned blue-white tiles (cini)
const FLOOR_TATAMI: StringName = &"tatami"       # Kyoto House: tatami mats with dark border strips

const OBSTACLE_PLANT: StringName = &"plant"
const OBSTACLE_TEAPOT: StringName = &"teapot"
const OBSTACLE_CUP: StringName = &"cup"
const OBSTACLE_BOOKS: StringName = &"books"
const OBSTACLE_FLOWER_POT: StringName = &"flower_pot"
const OBSTACLE_WATERING_CAN: StringName = &"watering_can"
const OBSTACLE_BOX: StringName = &"box"
const OBSTACLE_CHEST: StringName = &"chest"
const OBSTACLE_WOODPILE: StringName = &"woodpile"
const OBSTACLE_SANDCASTLE: StringName = &"sandcastle"
const OBSTACLE_SHELL: StringName = &"shell"
const OBSTACLE_GERANIUM: StringName = &"geranium"
const OBSTACLE_SIMIT_TRAY: StringName = &"simit_tray"
const OBSTACLE_BONSAI: StringName = &"bonsai"
const OBSTACLE_STONE_LANTERN: StringName = &"stone_lantern"

const EFFECT_NONE: StringName = &""
const EFFECT_STEAM: StringName = &"steam"          # Kitchen (drawn by BoardView itself, Day 14)
const EFFECT_DUST: StringName = &"dust"            # Library: dust motes drifting in a light beam
const EFFECT_POLLEN: StringName = &"pollen"        # Garden: a butterfly or two and floating pollen
const EFFECT_LIGHT_BEAM: StringName = &"light_beam"  # Attic: slanted beam from the roof window
const EFFECT_SNOW: StringName = &"snow"            # Winter Cabin: a few slow snowflakes and warm fire glow
const EFFECT_WAVE_LIGHT: StringName = &"wave_light"  # Beach House: soft rippling water light
const EFFECT_GULL_SHADOW: StringName = &"gull_shadow"  # Istanbul: a seagull shadow passing now and then
const EFFECT_SAKURA: StringName = &"sakura"        # Kyoto: falling cherry petals

const INSTRUMENT_PIANO: StringName = &"piano"
const INSTRUMENT_GUITAR: StringName = &"guitar"
const INSTRUMENT_CELLO: StringName = &"cello"
const INSTRUMENT_FLUTE: StringName = &"flute"
const INSTRUMENT_MUSIC_BOX: StringName = &"music_box"
const INSTRUMENT_UKULELE: StringName = &"ukulele"
const INSTRUMENT_OUD: StringName = &"oud"
const INSTRUMENT_KOTO: StringName = &"koto"

const PERCUSSION_NONE: StringName = &""
const PERCUSSION_SPOON: StringName = &"spoon"
const PERCUSSION_NEY: StringName = &"ney"          # Istanbul: a breathy ney phrase now and then
const PERCUSSION_CHIME: StringName = &"chime"      # Kyoto: wind chime tinkles

const AMBIENCE_NONE: StringName = &""
const AMBIENCE_RAIN: StringName = &"rain"
const AMBIENCE_BIRDS: StringName = &"birds"
const AMBIENCE_FIRE: StringName = &"fire"
const AMBIENCE_WAVES: StringName = &"waves"
const AMBIENCE_HARBOUR: StringName = &"harbour"    # Istanbul: gulls far away, a distant ferry horn
const AMBIENCE_WIND: StringName = &"wind"

const SFX_OBSTACLE_LEAF: StringName = &"obstacle_leaf"
const SFX_OBSTACLE_CLINK: StringName = &"obstacle_clink"
const SFX_OBSTACLE_KNOCK: StringName = &"obstacle_knock"   # Day 16: soft wooden / paper knock

## floor_day / floor_night: [base, alternate] colours. The base is close to Palette "grid" so blankets,
## cats and badges keep their contrast; the alternate is the second plank / tile / stitch tone.
const _THEMES: Array[Dictionary] = [
	{ # 0 Living Room: wooden parquet, potted plant, piano.
		"floor": FLOOR_PARQUET,
		"floor_day": [Color("#F3E3CC"), Color("#F0DDC3")],
		"floor_night": [Color("#3A3155"), Color("#372F51")],
		"obstacles": [OBSTACLE_PLANT],
		"effect": EFFECT_NONE,
		"instrument": INSTRUMENT_PIANO,
		"percussion": PERCUSSION_NONE,
		"ambience": AMBIENCE_NONE,
	},
	{ # 1 Kitchen: soft black-and-white tiles (cream + warm taupe), teapot and cup, steam, guitar + spoons.
		"floor": FLOOR_CHECKER,
		"floor_day": [Color("#F7EDE0"), Color("#E4D8CB")],
		"floor_night": [Color("#3B3352"), Color("#2F2843")],
		"obstacles": [OBSTACLE_TEAPOT, OBSTACLE_CUP],
		"effect": EFFECT_STEAM,
		"instrument": INSTRUMENT_GUITAR,
		"percussion": PERCUSSION_SPOON,
		"ambience": AMBIENCE_NONE,
	},
	{ # 2 Library: burgundy carpet (kept light), book stacks, dust in the light, cello + rain on the window.
		"floor": FLOOR_CARPET,
		"floor_day": [Color("#F0DCD6"), Color("#E6CBC4")],
		"floor_night": [Color("#3E3050"), Color("#392B4A")],
		"obstacles": [OBSTACLE_BOOKS],
		"effect": EFFECT_DUST,
		"instrument": INSTRUMENT_CELLO,
		"percussion": PERCUSSION_NONE,
		"ambience": AMBIENCE_RAIN,
	},
	{ # 3 Garden: grass, flower pot and watering can, butterflies and pollen, flute + birds.
		"floor": FLOOR_GRASS,
		"floor_day": [Color("#E4EED2"), Color("#DAE7C6")],
		"floor_night": [Color("#2F3A48"), Color("#2C3644")],
		"obstacles": [OBSTACLE_FLOWER_POT, OBSTACLE_WATERING_CAN],
		"effect": EFFECT_POLLEN,
		"instrument": INSTRUMENT_FLUTE,
		"percussion": PERCUSSION_NONE,
		"ambience": AMBIENCE_BIRDS,
	},
	{ # 4 Attic: old wooden planks, cardboard box and old chest, light beam from the roof window, music box.
		"floor": FLOOR_PARQUET,
		"floor_day": [Color("#EFE0CC"), Color("#E7D4BD")],
		"floor_night": [Color("#3A3150"), Color("#352C4A")],
		"obstacles": [OBSTACLE_BOX, OBSTACLE_CHEST],
		"effect": EFFECT_LIGHT_BEAM,
		"instrument": INSTRUMENT_MUSIC_BOX,
		"percussion": PERCUSSION_NONE,
		"ambience": AMBIENCE_NONE,
	},
	{ # 5 Winter Cabin: knitted rug, wood pile, snow and fire glow, acoustic guitar + crackling fire.
		"floor": FLOOR_KNIT,
		"floor_day": [Color("#F3E8E3"), Color("#EADBD4")],
		"floor_night": [Color("#3C3354"), Color("#382F4F")],
		"obstacles": [OBSTACLE_WOODPILE],
		"effect": EFFECT_SNOW,
		"instrument": INSTRUMENT_GUITAR,
		"percussion": PERCUSSION_NONE,
		"ambience": AMBIENCE_FIRE,
	},
	{ # 6 Beach House: straw mat, sandcastle and seashell, wave light, ukulele + waves.
		"floor": FLOOR_STRAW,
		"floor_day": [Color("#F5EACF"), Color("#ECDDBD")],
		"floor_night": [Color("#3A3452"), Color("#36304E")],
		"obstacles": [OBSTACLE_SANDCASTLE, OBSTACLE_SHELL],
		"effect": EFFECT_WAVE_LIGHT,
		"instrument": INSTRUMENT_UKULELE,
		"percussion": PERCUSSION_NONE,
		"ambience": AMBIENCE_WAVES,
	},
	{ # 7 Istanbul Balcony: blue-white patterned tiles, geranium pot and simit tray, gull shadow,
		# oud + a touch of ney, gulls and a distant ferry.
		"floor": FLOOR_TILE,
		"floor_day": [Color("#F1F2EF"), Color("#DDE7EE")],
		"floor_night": [Color("#323657"), Color("#2E3252")],
		"obstacles": [OBSTACLE_GERANIUM, OBSTACLE_SIMIT_TRAY],
		"effect": EFFECT_GULL_SHADOW,
		"instrument": INSTRUMENT_OUD,
		"percussion": PERCUSSION_NEY,
		"ambience": AMBIENCE_HARBOUR,
	},
	{ # 8 Kyoto House: tatami, bonsai and stone lantern, sakura petals, koto + wind chime.
		"floor": FLOOR_TATAMI,
		"floor_day": [Color("#ECEBCF"), Color("#E2E1C0")],
		"floor_night": [Color("#35354F"), Color("#31314B")],
		"obstacles": [OBSTACLE_BONSAI, OBSTACLE_STONE_LANTERN],
		"effect": EFFECT_SAKURA,
		"instrument": INSTRUMENT_KOTO,
		"percussion": PERCUSSION_CHIME,
		"ambience": AMBIENCE_WIND,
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


static func themed_room_count() -> int:
	return _THEMES.size()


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


static func ambience(room_index: int) -> StringName:
	return StringName(_theme(room_index).get("ambience", AMBIENCE_NONE))


## Sound for tapping an obstacle of this style: leaves rustle, porcelain / metal / stone clinks,
## paper, cardboard and wood knock.
static func obstacle_tap_sfx(style: StringName) -> StringName:
	match style:
		OBSTACLE_TEAPOT, OBSTACLE_CUP, OBSTACLE_WATERING_CAN, OBSTACLE_SHELL, OBSTACLE_SIMIT_TRAY, \
				OBSTACLE_STONE_LANTERN:
			return SFX_OBSTACLE_CLINK
		OBSTACLE_BOOKS, OBSTACLE_BOX, OBSTACLE_CHEST, OBSTACLE_WOODPILE:
			return SFX_OBSTACLE_KNOCK
	return SFX_OBSTACLE_LEAF
