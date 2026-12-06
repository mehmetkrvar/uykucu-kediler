class_name Rooms
extends RefCounted

## Rooms of the journey (design 8.2 / 8.5): every ROOM_LENGTH levels the player moves to the next room.
## 24 rooms cover levels 1..1200; from 1201 on the "season tour" revisits them in the same order.
## Names are localization keys ROOM_1 .. ROOM_24 (strings.csv).

const ROOM_LENGTH := 50
const ROOM_COUNT := 24
## Rooms shipped in this version (design 23, v1.0 "Mahalle": rooms 1-9, levels 1-450). Levels after the
## last shipped room are "Bonus Nights" in the last shipped room (Kyoto) until an update brings the next
## room. Only the look changes: level numbers, boards and rewards stay the same on every device (rule 3).
const RELEASED_ROOMS := 9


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


## Day 24 fix: last level of the shipped rooms (450 in v1.0).
static func released_levels() -> int:
	return RELEASED_ROOMS * ROOM_LENGTH


## True for levels after the shipped rooms (451+ in v1.0): played as Kyoto "Bonus Nights".
static func is_bonus_night(level_number: int) -> bool:
	return level_number > released_levels()


## 1-based Bonus Night number (level 451 -> 1), 0 for a regular level.
static func bonus_night_number(level_number: int) -> int:
	return maxi(0, level_number - released_levels())


## Room whose look, music, owner and signature cat a level shows: the journey room, or the last shipped
## room for Bonus Nights. Level generation keeps using room_index() so boards never change.
static func display_index(level_number: int) -> int:
	if is_bonus_night(level_number):
		return RELEASED_ROOMS - 1
	return room_index(level_number)
