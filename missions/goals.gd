extends RefCounted
## Achievements and rotating challenges. Both read counters from the "stats"
## record, so neither needs hooks in the modes themselves.

## id: [title, what to do, counter, amount, credits]
const ACHIEVEMENTS := {
	"first_win": ["Off the Line", "Win any event", "wins", 1, 500],
	"wins_10": ["Regular", "Win 10 events", "wins", 10, 1500],
	"wins_50": ["Fixture of the Night", "Win 50 events", "wins", 50, 6000],
	"gold_5": ["Bright Metal", "Earn 5 gold medals", "gold", 5, 1500],
	"gold_25": ["Heavy Pockets", "Earn 25 gold medals", "gold", 25, 6000],
	"all_modes": ["Jack of All Roads", "Win in 12 different modes", "modes_won", 12, 5000],
	"km_25": ["Run In", "Drive 25 km", "km", 25, 800],
	"km_250": ["High Mileage", "Drive 250 km", "km", 250, 4000],
	"speed_250": ["Two Fifty", "Reach 250 km/h", "top_speed", 250, 1500],
	"speed_300": ["Past Three Hundred", "Reach 300 km/h", "top_speed", 300, 4000],
	"drift_20k": ["Tire Smoke", "Score 20,000 drift points", "drift", 20000, 1500],
	"drift_200k": ["Sideways City", "Score 200,000 drift points", "drift", 200000, 6000],
	"escape_1": ["Not Today, Officer", "Escape the police", "escapes", 1, 800],
	"escape_10": ["Smoke Without Fire", "Escape the police 10 times", "escapes", 10, 4000],
	"clean_5": ["Spotless", "Win 5 events without a knock", "clean_wins", 5, 2000],
	"taxi_10": ["Meter Running", "Complete 3 taxi shifts", "wins_taxi", 3, 1500],
	"park_gold": ["Between the Lines", "Win precision parking 3 times", "wins_parking", 3, 1500],
	"ghost_3": ["Chasing Yourself", "Beat 3 ghosts", "wins_ghost", 3, 1500],
	"duel_5": ["Nothing Personal", "Win 5 rival duels", "wins_duel", 5, 2500],
	"cars_3": ["Two-Car Problem", "Own 3 cars", "cars", 3, 2000],
	"cars_10": ["Collector", "Own 10 cars", "cars", 10, 10000],
	"tuned": ["Everything Louder", "Fit 7 upgrade stages", "upgrades", 7, 1500],
	"level_5": ["Known Name", "Reach driver level 5", "level", 5, 2500],
	"level_10": ["Household Name", "Reach driver level 10", "level", 10, 8000],
	"chapter_2": ["First Key", "Finish the Harbor Lights chapter", "chapters", 2, 2000],
	"chapter_5": ["Four on the Ring", "Finish five career chapters", "chapters", 5, 5000],
	"chapter_8": ["All the Lamps", "Finish the career", "chapters", 8, 25000],
	"daily_10": ["Creature of Habit", "Complete 10 rotating challenges", "dailies", 10, 3000],
	"sights": ["Tourist", "Find every sight", "sights", 14, 6000],
	"tags_12": ["Something Red", "Collect 12 hidden tags", "tags", 12, 2000],
	"landlord": ["Landlord", "Own five properties", "properties", 5, 10000],
}
## [text, counter, small amount, large amount, credits]
const DAILY := [
	["Win events", "wins", 2, 3, 1500],
	["Kilometres driven", "km", 6, 12, 1000],
	["Drift points", "drift", 3000, 8000, 1200],
	["Gold medals", "gold", 1, 2, 1600],
	["Finish events of any kind", "events", 3, 5, 1100],
	["Win without a knock", "clean_wins", 1, 2, 1700],
	["Credits earned", "earned", 5000, 10000, 1200],
	["Win circuit races", "wins_circuit", 1, 2, 1700],
	["Complete delivery rounds", "wins_delivery", 1, 2, 1500],
	["Beat checkpoint sprints", "wins_sprint", 1, 2, 1500],
]
const WEEKLY := [
	["Win events", "wins", 12, 18, 6000],
	["Kilometres driven", "km", 50, 80, 5000],
	["Gold medals", "gold", 6, 10, 7000],
	["Drift points", "drift", 30000, 60000, 5500],
	["Escape the police", "escapes", 3, 5, 6500],
]


## Three daily tasks and one weekly, the same for everybody on that date.
static func deal(day: int) -> Array:
	var out: Array = []
	var random := RandomNumberGenerator.new()
	random.seed = hash("day %d" % day)
	var deck: Array = range(DAILY.size())
	for i in 3:
		out.append(_task(DAILY[deck.pop_at(random.randi_range(0, deck.size() - 1))], random, "daily"))
	random.seed = hash("week %d" % ((day + 3) / 7))
	out.append(_task(WEEKLY[random.randi_range(0, WEEKLY.size() - 1)], random, "weekly"))
	return out


static func _task(entry: Array, random: RandomNumberGenerator, span: String) -> Dictionary:
	var large := random.randf() < 0.5
	var goal: int = entry[3] if large else entry[2]
	return {"text": entry[0], "stat": entry[1], "goal": goal, "credits": roundi(entry[4] * (1.35 if large else 1.0) / 100.0) * 100, "span": span}


static func today() -> int:
	return int(Time.get_unix_time_from_system() / 86400.0)
