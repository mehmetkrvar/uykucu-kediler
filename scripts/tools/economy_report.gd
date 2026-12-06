extends SceneTree
## Day 27: prints the free-player fish simulation (EconomyModel) week by week.
## godot --headless --path . --script res://scripts/tools/economy_report.gd -- [days=180] [levels_later=5]
##   [perfect_rate=0.6] [daily_rate=0.8] [house_share=0.5] [hints_per_day=0]


func _initialize() -> void:
	var overrides: Dictionary = {}
	for a: String in OS.get_cmdline_user_args():
		var eq: int = a.find("=")
		if eq <= 0:
			continue
		var key: String = a.substr(0, eq)
		var val: String = a.substr(eq + 1)
		overrides[key] = float(val) if val.contains(".") else int(val)
	var res: Dictionary = EconomyModel.simulate(overrides)
	var rows: Array = res["days"]
	print("day | level | income/day (levels+daily+quests+comfort) | wallet | house items | comfort")
	var week: Dictionary = {}
	for r: Dictionary in rows:
		var d: int = int(r["day"])
		for k: String in ["income", "levels_fish", "daily_fish", "quest_fish", "comfort_fish"]:
			week[k] = float(week.get(k, 0.0)) + float(r[k])
		if d % 7 == 0 or d == rows.size():
			var n: float = float((d - 1) % 7 + 1)
			print("%3d | %4d | %5.0f (%3.0f + %3.0f + %3.0f + %2.0f) | %6.0f | %2d | %3d" % [
				d, int(r["level"]), week["income"] / n, week["levels_fish"] / n, week["daily_fish"] / n,
				week["quest_fish"] / n, week["comfort_fish"] / n, float(r["fish"]), int(r["items"]), int(r["comfort"])])
			week = {}
	var s: Dictionary = res["summary"]
	print("")
	print("Summary: level after 7 days %d, after 30 days %d, after %d days %d" % [
		int(s["level_day7"]), int(s["level_day30"]), int(s["days"]), int(s["final_level"])])
	print("Average income day 8-90: %.0f fish = %.1f hints a day (design 14.4: 3-4)" % [
		float(s["avg_income_week2_month3"]), float(s["hint_capacity_week2_month3"])])
	print("Cat House: %d items, %d fish in all; bought %d; full on day %d (design 14.4: whole house of 6 rooms in 8-10 months)" % [
		int(s["house_items"]), int(s["house_total_price"]), int(s["house_items_bought"]), int(s["house_full_day"])])
	quit()
