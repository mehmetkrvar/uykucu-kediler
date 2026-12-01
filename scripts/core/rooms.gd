class_name Rooms
extends RefCounted

## Rooms of the journey (design 8.2 / 8.5): every ROOM_LENGTH levels the player moves to the next room.
## 24 rooms cover levels 1..1200; from 1201 on the "season tour" revisits them in the same order.
## Names are localization keys ROOM_1 .. ROOM_24 (strings.csv).

const ROOM_LENGTH := 50
const ROOM_COUNT := 24


## 0-based room index: 1-50 -> 0, 51-100 -> 1, ..., 1151-1200 -> 23, 1201 -> 0 again.
## Numbers below 1 are treated as level 1.
static func room_index(level_number: int) -> int:
	var n: int = maxi(level_number, 1)
	return int((n - 1) / ROOM_LENGTH) % ROOM_COUNT


## "ROOM_1" .. "ROOM_24"; any index wraps into the list.
static func room_name_key(index: int) -> String:
	return "ROOM_%d" % (posmod(index, ROOM_COUNT) + 1)


## Position of the level inside its room: 1..ROOM_LENGTH.
static func level_in_room(level_number: int) -> int:
	var n: int = maxi(level_number, 1)
	return (n - 1) % ROOM_LENGTH + 1


static func room_count() -> int:
	return ROOM_COUNT
