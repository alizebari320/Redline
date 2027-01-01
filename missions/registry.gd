extends RefCounted
## Every selectable mode. "script" names the class that runs it; "" means main.gd
## or events.gd does. "traffic" and "police" say what shares the road with it.
## "unit" is how records compare: time (lower wins), score, speed or place.
## All other keys are defaults that a career event may override.

const CATEGORIES := ["Racing", "Against the clock", "Skill", "City work", "Badinan Coast"]
const RACES := "res://missions/races.gd"
const TIMED := "res://missions/timed.gd"

const TABLE := {
	"race": {"title": "Street race", "about": "Beat three rivals through eight coastal gates.", "script": "", "traffic": false, "police": false,
		"category": "Racing", "unit": "time", "win": "Finish first", "lose": "Any other place, or 150 s"},
	"circuit": {"title": "Circuit race", "about": "Three laps downtown against four rivals. A podium finish earns a medal.", "script": RACES, "traffic": false, "police": false,
		"category": "Racing", "unit": "time", "win": "Finish first", "lose": "Any other place", "route": "downtown", "laps": 3, "field": 4},
	"elimination": {"title": "Elimination", "about": "The last car is taken out at every bell. Be the one still running.", "script": RACES, "traffic": false, "police": false,
		"category": "Racing", "unit": "place", "win": "Outlast five rivals", "lose": "Being last at the bell", "route": "harbor", "field": 5, "interval": 20.0},
	"downhill": {"title": "Mountain downhill", "about": "From the summit bridge to the coast, three abreast.", "script": RACES, "traffic": false, "police": false,
		"category": "Racing", "unit": "time", "win": "Reach the coast first", "lose": "Any other place", "route": "descent", "field": 3},
	"duel": {"title": "Rival duel", "about": "One rival, one road. Lead by 180 m and it is over early.", "script": RACES, "traffic": false, "police": false,
		"category": "Racing", "unit": "place", "win": "Finish first or break away", "lose": "Second, or 180 m behind", "route": "crosstown"},
	"endurance": {"title": "Endurance race", "about": "Four laps of the coastal ring on a light tank. Choose your pit stop.", "script": RACES, "traffic": false, "police": false,
		"category": "Racing", "unit": "time", "win": "Finish first", "lose": "Any other place, or an empty tank", "route": "ring", "laps": 4, "field": 3, "field_pace": 0.91, "fuel": 0.45},
	"drag": {"title": "Drag race", "about": "Win an 800 m sprint. Use nitro on the straight.", "script": "", "traffic": false, "police": false,
		"category": "Racing", "unit": "time", "win": "Finish first", "lose": "Any other place"},
	"time": {"title": "Time trial", "about": "Cross Azure Ridge in under 115 seconds.", "script": "", "traffic": false, "police": false,
		"category": "Against the clock", "unit": "time", "win": "Reach the far coast in time", "lose": "Time runs out"},
	"sprint": {"title": "Checkpoint sprint", "about": "The clock starts almost empty. Every gate adds a few seconds.", "script": TIMED, "traffic": false, "police": false,
		"category": "Against the clock", "unit": "time", "win": "Reach the last gate", "lose": "The clock hits zero", "route": "backstreets", "pace": 40.0, "start_time": 9.0},
	"speedtrap": {"title": "Speed traps", "about": "Five traps on one route. Only the sum of your speeds counts.", "script": TIMED, "traffic": false, "police": false,
		"category": "Against the clock", "unit": "speed", "win": "Reach the bronze total", "lose": "A lower total, or time runs out", "route": "ring", "traps": 5, "medals": [860.0, 760.0, 640.0]},
	"average": {"title": "Average-speed zone", "about": "Hold a high average through corners, not only on the straights.", "script": TIMED, "traffic": false, "police": false,
		"category": "Against the clock", "unit": "speed", "win": "Reach the bronze average", "lose": "A lower average", "route": "crosstown", "medals": [146.0, 130.0, 110.0]},
	"ghost": {"title": "Ghost race", "about": "Chase your own best run. The first time, chase the house ghost.", "script": TIMED, "traffic": false, "police": false,
		"category": "Against the clock", "unit": "time", "win": "Beat the ghost", "lose": "The ghost is quicker", "route": "eastside"},
	"drift": {"title": "Drift challenge", "about": "Score 4,000 points in 60 seconds. Slide past gates for a bonus.", "script": "", "traffic": false, "police": false,
		"category": "Skill", "unit": "time", "win": "Score 4,000 points", "lose": "Time runs out"},
	"highway": {"title": "Highway traffic", "about": "Pass traffic as closely as you dare. Contact breaks the combo.", "script": "res://missions/highway.gd", "traffic": true, "police": false,
		"category": "Skill", "unit": "score", "win": "Reach the bronze score", "lose": "Time runs out", "limit": 75.0, "medals": [6500.0, 4200.0, 2200.0]},
	"parking": {"title": "Precision parking", "about": "Three marked bays: nose in, parallel, and in reverse.", "script": "res://missions/parking.gd", "traffic": false, "police": false,
		"category": "Skill", "unit": "score", "win": "Reach the bronze score", "lose": "40 s on one bay", "limit": 40.0, "medals": [2300.0, 1900.0, 1300.0]},
	"challenges": {"title": "Street challenges", "about": "Three surprise tasks, starting wherever you last drove.", "script": "res://missions/challenges.gd", "traffic": true, "police": false,
		"category": "Skill", "unit": "count", "win": "Complete at least one", "lose": "Fail all three"},
	"pursuit": {"title": "Police pursuit", "about": "Pull away from the patrols to fill the escape bar.", "script": "", "traffic": true, "police": true,
		"category": "City work", "unit": "time", "win": "Fill the escape bar", "lose": "Being boxed in"},
	"taxi": {"title": "Taxi shift", "about": "Three trips. Score points for speed and passenger comfort.", "script": "res://missions/jobs.gd", "traffic": true, "police": false,
		"category": "City work", "unit": "score", "win": "Reach the bronze score", "lose": "Fall short of bronze", "fares": 3, "medals": [1900.0, 1450.0, 900.0]},
	"delivery": {"title": "Parcel delivery", "about": "Four fragile drops in any order before closing time.", "script": "res://missions/jobs.gd", "traffic": true, "police": false,
		"category": "City work", "unit": "time", "win": "Deliver everything in time", "lose": "Late, or broken cargo", "drops": 4},
	"bazaar_circuit": {"title": "Bazaar circuit", "about": "Three laps of the old trading town, past the mosque and along the river.", "script": RACES, "traffic": false, "police": false,
		"category": "Badinan Coast", "unit": "time", "win": "Finish first", "lose": "Any other place", "route": "bazaar", "laps": 3, "field": 4},
	"shore_sprint": {"title": "Shore sprint", "about": "From the bazaar to the lighthouse, first along the sea and then over the headland.", "script": RACES, "traffic": false, "police": false,
		"category": "Badinan Coast", "unit": "time", "win": "Finish first", "lose": "Any other place", "route": "shore", "field": 3},
	"hill_climb": {"title": "Zawa hill climb", "about": "Alone against the clock, from the hill quarter to the summit of Mount Zawa.", "script": "res://missions/hill_climb.gd", "traffic": false, "police": false,
		"category": "Badinan Coast", "unit": "time", "win": "Reach the bronze time", "lose": "Time runs out", "route": "zawa", "medals": [50.0, 60.0, 75.0]},
	"bread_round": {"title": "Bread round", "about": "Five homes wait for warm bread. Deliver in any order, before it gets cold.", "script": "res://missions/coast_jobs.gd", "traffic": true, "police": false,
		"category": "Badinan Coast", "unit": "time", "win": "Deliver everything in time", "lose": "Late, or broken cargo", "from": Vector2(3020, 2020),
		"stops": [Vector2(3010, 1745), Vector2(3190, 2400), Vector2(3806, 2655), Vector2(3850, 2135), Vector2(3645, 2090)]},
	"coast_tour": {"title": "Landmark tour", "about": "Eight landmarks of Badinan Coast, in the order you like. Driving past counts.", "script": "res://missions/coast_jobs.gd", "traffic": true, "police": false,
		"category": "Badinan Coast", "unit": "time", "win": "See every landmark in time", "lose": "Time runs out", "from": Vector2(2860, 2020), "pace": 18.0,
		"stops": [Vector2(3032, 2020), Vector2(3187, 2020), Vector2(3568, 2020), Vector2(3854, 2135), Vector2(3840, 2726), Vector2(4238, 2955), Vector2(3600, 1470), Vector2(3085, 1290)]},
	"gara_run": {"title": "Gara run", "about": "From the avenue of Nizarke through the gardens of Malta, then over Mount Gara to the dam road.", "script": RACES, "traffic": false, "police": false,
		"category": "Badinan Coast", "unit": "time", "win": "Finish first", "lose": "Any other place", "route": "gara", "field": 3},
	"online": {"title": "Online", "about": "Drive and race with others. Opens from the online menu.", "script": "res://net/online_mode.gd", "traffic": false, "police": false,
		"category": "", "unit": "time", "win": "Finish first, or simply drive", "lose": "Depends on the race", "hidden": true},
}


static func title(id: String) -> String:
	return "Free drive" if id == "free" else str(TABLE.get(id, {}).get("title", id.capitalize()))


static func in_category(category: String) -> Array[String]:
	var out: Array[String] = []
	for id: String in TABLE:
		if TABLE[id].category == category:
			out.append(id)
	return out


## A record as text, for example "1:23.45" or "3,200 PTS".
static func figure(value: float, unit: String) -> String:
	match unit:
		"time":
			var cs := roundi(value * 100.0)
			return "%d:%02d.%02d" % [cs / 6000, cs / 100 % 60, cs % 100]
		"speed": return "%.0f KM/H" % value
		"count": return "%d" % roundi(value)
		"score": return "%d PTS" % roundi(value)
	return "--"
