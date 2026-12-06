class_name FeatureUnlocks
extends RefCounted

## Levels at which the menu features open (design 22.2 - 22.4: features arrive one by one, a new player
## is never shown everything in the first minute). "Level" is GameState.current_level, the level behind
## PLAY: a feature that opens "after level 40" needs current_level >= 41.
##   Daily Quests   6  (after the 5 tutorial levels; design 22.2 "first session: first daily quests")
##   Daily Puzzle  21  (DailyPuzzle.UNLOCK_LEVEL, design 22.3)
##   Zen Mode      31  (ZenMode.UNLOCK_LEVEL, design 22.3)
##   Cat House     41  (first week, a few Big Bed cats to host already)
##   Pajama Party  61  (after the first room finale and the obstacle intro; first weekly event)
## Pajama Party stages only use the cat kinds the player has already met (PajamaParty.allowed_features).

const QUESTS := 6
const CAT_HOUSE := 41
const PAJAMA := 61

const FEATURE_QUESTS: StringName = &"quests"
const FEATURE_CAT_HOUSE: StringName = &"cat_house"
const FEATURE_PAJAMA: StringName = &"pajama"


## Level the feature opens at (current_level needed); 1 for unknown features.
static func unlock_level(feature: StringName) -> int:
	match feature:
		FEATURE_QUESTS:
			return QUESTS
		FEATURE_CAT_HOUSE:
			return CAT_HOUSE
		FEATURE_PAJAMA:
			return PAJAMA
	return 1


static func is_unlocked(feature: StringName, current_level: int) -> bool:
	return current_level >= unlock_level(feature)


## The last level the player must finish ("opens after level N"), for the locked message.
static func finish_level(feature: StringName) -> int:
	return maxi(1, unlock_level(feature) - 1)
