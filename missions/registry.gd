extends RefCounted
## Every selectable mode. "script" names the class that runs it; "" means main.gd
## or events.gd does. "traffic" and "police" say what shares the road with it.

const TABLE := {
	"race": {"title": "Street race", "about": "Beat three rivals through eight coastal gates.", "payout": 2400, "script": "", "traffic": false, "police": false},
	"drag": {"title": "Drag race", "about": "Win an 800 m sprint. Use nitro on the straight.", "payout": 1400, "script": "", "traffic": false, "police": false},
	"time": {"title": "Time trial", "about": "Cross Azure Ridge in under 115 seconds.", "payout": 2000, "script": "", "traffic": false, "police": false},
	"drift": {"title": "Drift challenge", "about": "Score 4,000 points in 60 seconds. Slide past gates for a bonus.", "payout": 1800, "script": "", "traffic": false, "police": false},
	"pursuit": {"title": "Police pursuit", "about": "Pull away from the patrols to fill the escape bar.", "payout": 4100, "script": "", "traffic": true, "police": true},
	# Started by the dealership only; it has no reward and leaves no trace in the profile.
	"testdrive": {"title": "Test drive", "about": "Ninety seconds in a dealer's car.", "payout": 0, "script": "res://missions/test_drive.gd", "traffic": true, "police": false,
		"category": "", "unit": "none"},
}


static func title(id: String) -> String:
	return "Free drive" if id == "free" else str(TABLE.get(id, {}).get("title", id.capitalize()))
