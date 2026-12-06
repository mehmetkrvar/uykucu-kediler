class_name EconomyModel
extends RefCounted

## Day 27 balance tool (design 14.2 - 14.4, 22): simulates a free player's fish day by day with the game's
## real constants (Rewards, LevelPlan tags, DailyQuests, CatHouse comfort and catalog prices). Deterministic:
## chances are fractional accumulators, not random numbers. Used by scripts/tools/economy_report.gd and
## tests/test_day27_balance.gd. Not shipped (scripts/tools is excluded from exports).
##
## Profile keys (all optional, defaults = design 22 "typical free player"):
##   days                  simulated days (180)
##   levels_week1 / levels_month1 / levels_later   journey levels per day (12 / 8 / 5): about 80 levels in the
##                          first week, 260 in the first month and 750 after four months (design 22.3 - 22.5)
##   perfect_rate          share of levels finished without paid hints and help settings (0.6)
##   daily_rate            days the daily puzzle is solved once unlocked (0.8)
##   quest_rates           [easy, medium, hard] completion chances once quests are open ([0.9, 0.75, 0.5])
##   house_share           share of each day's fish put towards Cat House items once it is open (0.5)
##   hints_per_day         paid hints bought with fish per day (0.0; the capacity is reported separately)

const DEFAULTS: Dictionary = {
	"days": 180,
	"levels_week1": 12,
	"levels_month1": 8,
	"levels_later": 5,
	"perfect_rate": 0.6,
	"daily_rate": 0.8,
	"quest_rates": [0.9, 0.75, 0.5],
	"house_share": 0.5,
	"hints_per_day": 0.0,
}


static func profile(overrides: Dictionary = {}) -> Dictionary:
	var p: Dictionary = DEFAULTS.duplicate(true)
	for k: Variant in overrides.keys():
		p[k] = overrides[k]
	return p


## Expected quest fish per day once quests are open (3 quests: easy, medium, hard, plus the all-3 bonus).
static func quest_fish_per_day(rates: Array) -> float:
	var e: float = float(rates[0])
	var m: float = float(rates[1])
	var h: float = float(rates[2])
	return DailyQuests.EASY_FISH * e + DailyQuests.MEDIUM_FISH * m + DailyQuests.HARD_FISH * h \
		+ DailyQuests.ALL_BONUS_FISH * e * m * h


## Cat House items that can be bought (starter items are owned already), cheapest first.
static func house_items() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for room: String in CatHouseCatalog.rooms():
		for item: Dictionary in CatHouseCatalog.items_for_room(room):
			if bool(item.get("starter", false)) or int(item.get("price", 0)) <= 0:
				continue
			out.append(item)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a.get("price", 0)) < int(b.get("price", 0)))
	return out


static func house_total_price() -> int:
	var total: int = 0
	for item: Dictionary in house_items():
		total += int(item.get("price", 0))
	return total


static func _comfort_bonus(comfort: int) -> int:
	var bonus: int = 0
	for i: int in range(CatHouse.COMFORT_THRESHOLDS.size()):
		if comfort >= int(CatHouse.COMFORT_THRESHOLDS[i]):
			bonus = int(CatHouse.COMFORT_DAILY_FISH[i])
	return bonus


static func _levels_on(day: int, p: Dictionary) -> int:
	if day <= 7:
		return int(p["levels_week1"])
	if day <= 30:
		return int(p["levels_month1"])
	return int(p["levels_later"])


## Runs the simulation. Returns {"days": [per-day dictionaries], "summary": {...}}.
## Per day: day, level (behind PLAY at the end of the day), income, levels_fish, daily_fish, quest_fish,
## comfort_fish, fish (wallet), items (house items bought), comfort, spent_house, spent_hints.
static func simulate(overrides: Dictionary = {}) -> Dictionary:
	var p: Dictionary = profile(overrides)
	var level: int = 1
	var fish: float = float(Rewards.STARTING_FISH)
	var perfect_acc: float = 0.0
	var daily_acc: float = 0.0
	var daily_streak: int = 0
	var house_pot: float = 0.0
	var items: Array[Dictionary] = house_items()
	var next_item: int = 0
	var equipped: Dictionary = {}   # "room/slot" -> comfort of the equipped item (only equipped items count)
	_equip_starters(equipped, CatHouseCatalog.ROOM_LIVING)
	var comfort: int = _sum(equipped)
	var bedroom_open: bool = false
	var rows: Array[Dictionary] = []
	var quest_day: float = quest_fish_per_day(p["quest_rates"] as Array)
	var total_income: float = 0.0
	var house_full_day: int = -1
	for day: int in range(1, int(p["days"]) + 1):
		var levels_fish: float = 0.0
		for i: int in range(_levels_on(day, p)):
			var tag: String = LevelPlan.level_tag(level)
			perfect_acc += float(p["perfect_rate"])
			var perfect: bool = perfect_acc >= 1.0
			if perfect:
				perfect_acc -= 1.0
			levels_fish += float(Rewards.compute(tag, perfect)["total"])
			level += 1
		var daily_fish: float = 0.0
		if DailyPuzzle.is_unlocked(level):
			daily_acc += float(p["daily_rate"])
			if daily_acc >= 1.0:
				daily_acc -= 1.0
				daily_fish += float(Rewards.DAILY_FISH)
				daily_streak += 1
				if daily_streak % 7 == 0:
					daily_fish += float(Rewards.WEEKLY_CHEST_FISH)
			# a missed day is covered by the weekly free freeze: the streak keeps going
		var quest_fish: float = quest_day if FeatureUnlocks.is_unlocked(FeatureUnlocks.FEATURE_QUESTS, level) else 0.0
		var house_open: bool = FeatureUnlocks.is_unlocked(FeatureUnlocks.FEATURE_CAT_HOUSE, level)
		# Hosted cats: one Big Bed cat every 10 levels, at most 6 in the Living Room, CAT_BASE_COMFORT each.
		var cats_comfort: int = mini(CatHouse.MAX_CATS_PER_ROOM, level / 10) * CatHouse.CAT_BASE_COMFORT
		var comfort_fish: float = float(_comfort_bonus(comfort + cats_comfort)) if house_open else 0.0
		var income: float = levels_fish + daily_fish + quest_fish + comfort_fish
		total_income += income
		fish += income
		var spent_hints: float = float(p["hints_per_day"]) * float(Rewards.HINT_PRICE)
		spent_hints = minf(spent_hints, fish)
		fish -= spent_hints
		var spent_house: float = 0.0
		if house_open:
			if not bedroom_open and (comfort + cats_comfort >= CatHouseCatalog.BEDROOM_UNLOCK_COMFORT
					or level >= CatHouseCatalog.BEDROOM_UNLOCK_LEVEL):
				bedroom_open = true
				_equip_starters(equipped, CatHouseCatalog.ROOM_BEDROOM)
				comfort = _sum(equipped)
			var share: float = maxf(0.0, income - spent_hints) * float(p["house_share"])
			house_pot += minf(share, fish)
			while next_item < items.size():
				var item: Dictionary = items[next_item]
				var room_id: String = str(item.get("room_id", CatHouseCatalog.ROOM_LIVING))
				var room_ok: bool = room_id == CatHouseCatalog.ROOM_LIVING or bedroom_open
				if not room_ok:
					break
				var price: float = float(item.get("price", 0))
				if house_pot < price or fish < price:
					break
				house_pot -= price
				fish -= price
				spent_house += price
				var key: String = "%s/%s" % [room_id, str(item.get("slot", ""))]
				equipped[key] = maxi(int(equipped.get(key, 0)), int(item.get("comfort", 0)))
				comfort = _sum(equipped)
				next_item += 1
			if next_item >= items.size() and house_full_day < 0:
				house_full_day = day
		rows.append({
			"day": day, "level": level, "income": income, "levels_fish": levels_fish, "daily_fish": daily_fish,
			"quest_fish": quest_fish, "comfort_fish": comfort_fish, "fish": fish, "items": next_item,
			"comfort": comfort, "spent_house": spent_house, "spent_hints": spent_hints,
		})
	var summary: Dictionary = {
		"days": int(p["days"]),
		"final_level": level,
		"avg_income": total_income / float(maxi(1, int(p["days"]))),
		"avg_income_week2_month3": _avg(rows, 8, 90, "income"),
		"hint_capacity_week2_month3": _avg(rows, 8, 90, "income") / float(Rewards.HINT_PRICE),
		"house_items": items.size(),
		"house_total_price": house_total_price(),
		"house_items_bought": next_item,
		"house_full_day": house_full_day,
		"final_comfort": comfort,
		"level_day7": int(rows[mini(6, rows.size() - 1)]["level"]),
		"level_day30": int(rows[mini(29, rows.size() - 1)]["level"]),
	}
	return {"days": rows, "summary": summary}


static func _equip_starters(equipped: Dictionary, room_id: String) -> void:
	var st: Dictionary = CatHouseCatalog.starter_equipped(room_id)
	for slot: Variant in st.keys():
		var it: Dictionary = CatHouseCatalog.get_item(str(st[slot]))
		equipped["%s/%s" % [room_id, str(slot)]] = int(it.get("comfort", 0))


static func _sum(d: Dictionary) -> int:
	var t: int = 0
	for v: Variant in d.values():
		t += int(v)
	return t


static func _avg(rows: Array[Dictionary], from_day: int, to_day: int, key: String) -> float:
	var total: float = 0.0
	var n: int = 0
	for r: Dictionary in rows:
		var d: int = int(r["day"])
		if d >= from_day and d <= to_day:
			total += float(r[key])
			n += 1
	return total / float(maxi(1, n))
