extends RefCounted
## Police balance in one place. Vehicle figures use the units of
## vehicles/vehicle_spec.gd; "top" is km/h. No unit outruns a tuned hypercar.

const Catalog = preload("res://vehicles/catalog.gd")

## sight: metres of clear view by day. toughness: hard hits (m/s in total) until it gives up.
## siren: name in police/radio.gd. nerve: added to the driving skill of the heat level.
const TYPES := {
	"patrol": {"title": "Patrol", "sight": 118.0, "toughness": 62.0, "siren": "wail", "nerve": 0.0, "gap": 6.0,
		"spec": {"id": "police_patrol", "title": "Patrol", "model": 5, "mass": 1640.0, "front_weight": 0.53, "torque": 720.0,
			"redline": 7200.0, "top": 212.0, "tire_grip": 0.98, "brakes": 21.0, "stability": 0.62}},
	"interceptor": {"title": "Interceptor", "sight": 130.0, "toughness": 58.0, "siren": "yelp", "nerve": 0.1, "gap": 4.6,
		"spec": {"id": "police_interceptor", "title": "Interceptor", "model": 5, "mass": 1450.0, "front_weight": 0.51, "torque": 780.0,
			"redline": 7800.0, "top": 246.0, "tire_grip": 1.05, "brakes": 23.0, "stability": 0.55, "downforce": 0.8}},
	"unmarked": {"title": "Unmarked", "sight": 130.0, "toughness": 58.0, "siren": "chirp", "nerve": 0.15, "gap": 3.0,
		"spec": {"id": "police_unmarked", "title": "Unmarked", "model": 2, "mass": 1520.0, "front_weight": 0.51, "torque": 940.0,
			"redline": 7200.0, "top": 254.0, "tire_grip": 1.05, "brakes": 22.5, "stability": 0.5, "downforce": 0.8}},
	"heavy": {"title": "Heavy", "sight": 115.0, "toughness": 170.0, "siren": "horn", "nerve": 0.0, "gap": 0.0,
		"spec": {"id": "police_heavy", "title": "Heavy", "model": 5, "mass": 3400.0, "front_weight": 0.50, "torque": 1720.0,
			"redline": 5200.0, "top": 196.0, "wheel_radius": 0.46, "tire_grip": 0.94, "brakes": 18.0, "stability": 0.75, "cg_height": 0.72,
			"wheelbase": 3.1, "half_width": 1.12, "half_length": 2.6}},
	"helicopter": {"title": "Air unit", "sight": 95.0, "toughness": INF, "siren": "rotor", "nerve": 0.0, "gap": 0.0},
}
const ORDER := ["patrol", "interceptor", "unmarked", "heavy", "helicopter"]

## One entry per heat level; index 0 is the routine patrol.
## skill, engine: driving ability and power stage of every unit.
## escalate: seconds of close pursuit before the next level.
## search: seconds out of sight until the pursuit is called off.
## radius: width of the search zone, growing by "spread" m/s.
## block: seconds between roadblocks (0 = none), with "cars" across the road.
## air: [seconds until the helicopter arrives, seconds on station, seconds to refuel].
## fine and bounty in credits. fine includes towing and repairs.
const HEAT := [
	{},
	{"units": ["patrol"], "skill": 0.15, "engine": 0, "escalate": 38.0, "search": 8.0, "radius": 90.0, "spread": 3.0,
		"block": 0.0, "cars": 0, "spikes": false, "box": 0, "cut": 0, "reply": 11.0, "air": [], "fine": 300, "bounty": 700},
	{"units": ["patrol", "interceptor", "patrol"], "skill": 0.22, "engine": 0, "escalate": 50.0, "search": 10.0, "radius": 110.0, "spread": 4.0,
		"block": 0.0, "cars": 0, "spikes": false, "box": 0, "cut": 1, "reply": 9.0, "air": [], "fine": 700, "bounty": 1800},
	{"units": ["interceptor", "patrol", "interceptor"], "skill": 0.28, "engine": 0, "escalate": 60.0, "search": 11.0, "radius": 130.0, "spread": 5.0,
		"block": 21.0, "cars": 2, "spikes": false, "box": 3, "cut": 1, "reply": 7.5, "air": [], "fine": 1400, "bounty": 3400},
	{"units": ["interceptor", "heavy", "interceptor", "patrol"], "skill": 0.42, "engine": 1, "escalate": 65.0, "search": 13.5, "radius": 150.0, "spread": 6.0,
		"block": 17.0, "cars": 2, "spikes": true, "box": 4, "cut": 2, "reply": 6.5, "air": [30.0, 24.0, 40.0], "fine": 2600, "bounty": 5800},
	{"units": ["unmarked", "interceptor", "heavy", "unmarked", "interceptor"], "skill": 0.60, "engine": 2, "escalate": INF, "search": 16.0, "radius": 170.0, "spread": 7.0,
		"block": 14.0, "cars": 3, "spikes": true, "box": 4, "cut": 3, "reply": 5.5, "air": [4.0, 40.0, 26.0], "fine": 4200, "bounty": 9000},
]

## Settings menu: Off, Relaxed, Standard, Strict.
const STRICTNESS := [
	{"patrols": 0, "rate": 0.0, "public": false, "cap": 5},
	{"patrols": 1, "rate": 0.5, "public": false, "cap": 3},
	{"patrols": 2, "rate": 1.0, "public": true, "cap": 5},
	{"patrols": 3, "rate": 1.6, "public": true, "cap": 5},
]

static var _specs := {}


static func spec(type: String):
	if not _specs.has(type):
		_specs[type] = Catalog.make(TYPES[type].spec)
	return _specs[type]


static func index_of(type: String) -> int:
	return ORDER.find(type)
