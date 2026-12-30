extends RefCounted
## Workshop parts and set-up sliders. Everything here ends up in the physical
## description the simulation drives: apply() returns an adjusted copy of a spec.
## Stored per car in profile.cars[i].tuning, validated on every read.

const Spec = preload("res://vehicles/vehicle_spec.gd")

## key: label, low, high, step, factory value, unit, part that unlocks it, help
const SLIDERS := {
	"final_drive": ["Final drive", 0.80, 1.25, 0.05, 1.0, "x", "", "Short pulls harder. Long runs faster."],
	"spread": ["Gear spread", -0.15, 0.15, 0.05, 0.0, "", "gearbox", "Negative packs the gears close together."],
	"brake_bias": ["Brake balance", -0.12, 0.12, 0.02, 0.0, "", "brakes", "Forward is safe. Rearward turns in on the brakes."],
	"stiffness": ["Spring rate", 0.60, 1.60, 0.10, 1.0, "x", "suspension", "Stiff reacts at once. Soft copes with rain and bumps."],
	"ride": ["Ride height", -0.08, 0.12, 0.02, 0.0, " m", "", "Low lowers the centre of gravity."],
	"camber": ["Camber", -5.0, 0.0, 0.5, -1.0, "°", "", "Some lean grips in corners, too much hurts braking."],
	"pressure": ["Tyre pressure", 1.6, 3.0, 0.1, 2.2, " bar", "", "Low grips and drags. High rolls freely."],
	"downforce": ["Wing angle", 0.40, 2.0, 0.20, 1.0, "x", "aero", "Grip at speed, paid for in top speed."],
	"diff": ["Differential lock", 0.0, 1.0, 0.10, 0.4, "", "diff", "Locked drives harder out of corners but pushes wide."],
	"steer_lock": ["Steering lock", 0.75, 1.35, 0.05, 1.0, "x", "", "More angle for hairpins and long slides."],
	"valve": ["Nitro valve", 0.60, 1.50, 0.10, 1.0, "x", "nitro", "Open pushes harder and empties the bottle sooner."],
}

## Parts beyond profile.PARTS: price per stage.
const PARTS := {
	"gearbox": {"title": "Transmission", "prices": [1100, 2400, 4600], "about": "Quicker shifts, and adjustable gear spread"},
	"diff": {"title": "Adjustable differential", "prices": [2600], "about": "Puts power down, and unlocks its lock setting"},
}
const COMPOUNDS := [
	{"title": "Factory", "price": 0, "grip": 1.0, "wet": 0.0, "drag": 1.0},
	{"title": "Touring rain", "price": 900, "grip": 0.98, "wet": -0.09, "drag": 1.01},
	{"title": "Track soft", "price": 2800, "grip": 1.06, "wet": 0.10, "drag": 1.02},
	{"title": "Drift hard", "price": 700, "grip": 0.90, "wet": 0.02, "drag": 0.98},
	{"title": "Mud and gravel", "price": 1400, "grip": 0.965, "wet": -0.12, "drag": 1.05},
]
const INDUCTION := [
	{"title": "Turbocharger", "price": 0, "tilt": [-0.030, -0.015, 0.0, 0.008, 0.014, 0.018, 0.018], "about": "Turbo stages breathe best at high revs"},
	{"title": "Supercharger", "price": 3600, "tilt": [0.045, 0.035, 0.020, 0.005, -0.008, -0.018, -0.026], "about": "Turbo stages turn into instant low-down torque"},
]
## Torque in Nm, redline, cylinders, extra mass, nose weight, voice.
const SWAPS := [
	{"title": "Factory engine", "price": 0},
	{"title": "Twin-cam six", "price": 9500, "torque": 760.0, "redline": 8200.0, "cylinders": 6, "mass": 25.0, "nose": 0.005, "voice": 1.04},
	{"title": "Crossplane eight", "price": 16500, "torque": 1090.0, "redline": 6900.0, "cylinders": 8, "mass": 85.0, "nose": 0.018, "voice": 0.78},
	{"title": "Racing ten", "price": 34000, "torque": 1130.0, "redline": 8700.0, "cylinders": 10, "mass": 50.0, "nose": 0.010, "voice": 1.12},
]
const PRESETS := {
	"street": {},
	"race": {"final_drive": 0.95, "spread": -0.10, "brake_bias": -0.02, "stiffness": 1.4, "ride": -0.06, "camber": -2.5, "pressure": 2.0, "downforce": 1.6, "diff": 0.5, "steer_lock": 1.0},
	"drift": {"final_drive": 1.10, "spread": -0.05, "brake_bias": 0.04, "stiffness": 1.3, "ride": -0.04, "camber": -3.5, "pressure": 2.6, "downforce": 0.6, "diff": 1.0, "steer_lock": 1.35},
	"off-road": {"final_drive": 1.15, "spread": 0.0, "brake_bias": -0.02, "stiffness": 0.7, "ride": 0.12, "camber": 0.0, "pressure": 1.7, "downforce": 0.8, "diff": 0.7, "steer_lock": 1.15},
}


static func number(value: Variant, low: float, high: float, fallback: float) -> float:
	return clampf(value, low, high) if (value is float or value is int) and is_finite(value) else fallback


static func whole(value: Variant, high: int) -> int:
	return int(number(value, 0, high, 0))


## A complete, safe copy of whatever a save file holds.
static func clean(raw: Variant, spec: Spec = null) -> Dictionary:
	var source: Dictionary = raw if raw is Dictionary else {}
	var out := {}
	for key: String in SLIDERS:
		var row: Array = SLIDERS[key]
		out[key] = snappedf(number(source.get(key), row[1], row[2], row[4]), row[3] * 0.5)
	out.gearbox = whole(source.get("gearbox"), 3)
	out.diff_kit = whole(source.get("diff_kit"), 1) # "diff" is the slider
	out.compound = whole(source.get("compound"), COMPOUNDS.size() - 1)
	out.induction = whole(source.get("induction"), INDUCTION.size() - 1)
	out.swap = whole(source.get("swap"), SWAPS.size() - 1)
	if spec and out.swap > 0 and not swap_fits(spec, out.swap): out.swap = 0
	return out


## An engine swap must be an upgrade, and electric cars have no engine to swap.
static func swap_fits(spec: Spec, index: int) -> bool:
	if index == 0: return true
	return not spec.electric and SWAPS[index].torque * SWAPS[index].redline > spec.torque * spec.redline * 1.06


## Is the part that makes a slider adjustable fitted?
static func unlocked(key: String, car: Dictionary) -> bool:
	var needs: String = SLIDERS[key][6]
	var tuning: Dictionary = car.get("tuning", {})
	match needs:
		"": return true
		"gearbox": return whole(tuning.get("gearbox"), 3) > 0
		"diff": return whole(tuning.get("diff_kit"), 1) > 0
		"aero":
			var custom: Dictionary = car.get("custom", {})
			return whole(custom.get("spoiler"), 9) > 0 or car.get("wing", false) == true
	return whole(car.get(needs), 3) > 0


## The factory description changed by parts and set-up. Returns the original
## object when nothing differs, so stock cars stay bit for bit identical.
static func apply(spec: Spec, upgrades: Dictionary) -> Spec:
	var raw: Variant = upgrades.get("tuning")
	if not raw is Dictionary or raw.is_empty(): return spec
	var t := clean(raw, spec)
	var s: Spec = spec.duplicate()
	s.curve = spec.curve.duplicate()
	s.gears = spec.gears.duplicate()
	if t.swap > 0:
		var engine: Dictionary = SWAPS[t.swap]
		# Keep each gear's road speed, so the car stays drivable with any engine.
		s.final_drive *= engine.redline / s.redline
		s.torque = engine.torque
		s.redline = engine.redline
		s.idle_rpm = 900.0
		s.cylinders = engine.cylinders
		s.voice_pitch = engine.voice
		s.curve = PackedFloat32Array([0.70, 0.86, 0.96, 1.0, 1.0, 0.94, 0.80])
		s.mass += engine.mass
		s.front_weight = minf(0.64, s.front_weight + engine.nose)
	var boost := whole(upgrades.get("turbo"), 3)
	if boost > 0 and not s.electric and t.induction > 0:
		# Shape the gain of the turbo stages; their size is the simulation's own.
		var tilt: Array = INDUCTION[t.induction].tilt
		for i in s.curve.size(): s.curve[i] *= 1.0 + tilt[mini(i, tilt.size() - 1)] * boost
	s.shift_time *= [1.0, 0.82, 0.64, 0.46][t.gearbox]
	# Gears: a close set pulls the lower ratios towards top gear.
	var last := s.gears.size() - 1
	for i in last: s.gears[i] *= pow(s.gears[i] / s.gears[last], t.spread * 0.8)
	s.brake_bias = clampf(s.brake_bias + t.brake_bias, 0.45, 0.80)
	s.suspension *= t.stiffness
	s.stability = clampf(s.stability - 0.16 * (t.stiffness - 1.0) + 0.14 * (t.diff - 0.4) * t.diff_kit, 0.05, 1.0)
	s.wet_loss = clampf(s.wet_loss + 0.05 * (t.stiffness - 1.0) + 0.02 * (t.pressure - 2.2), 0.03, 0.6)
	s.cg_height = maxf(0.2, s.cg_height * (1.0 - 0.10 * (t.stiffness - 1.0)) + t.ride)
	# Tyres: best cornering near 2.0 bar and -2.5 degrees, each with its price.
	var lean: float = (t.camber + 2.5) / 2.5
	var stock_lean := (SLIDERS.camber[4] + 2.5) / 2.5
	var firm: float = t.pressure - 2.0
	var grip: float = (1.0 - 0.022 * (lean * lean - stock_lean * stock_lean)) * (1.0 - 0.055 * (firm * firm - 0.04))
	var rubber: Dictionary = COMPOUNDS[t.compound]
	s.tire_grip *= grip * rubber.grip
	s.wet_loss = clampf(s.wet_loss + rubber.wet, 0.03, 0.6)
	s.brakes *= 1.0 - 0.012 * maxf(0.0, -t.camber - 1.0)
	s.traction *= (1.0 - 0.012 * maxf(0.0, -t.camber - 1.0)) * (1.0 + (0.03 + 0.05 * (t.diff - 0.4)) * t.diff_kit)
	s.downforce *= t.downforce * (1.0 - 2.0 * t.ride)
	s.drag *= rubber.drag * (1.0 + 0.09 * (t.downforce - 1.0)) * (1.0 + 0.35 * t.ride) * (1.0 - 0.045 * (t.pressure - 2.2))
	# The simulation adds the upgrade stages on top of these two.
	s.nitro_power *= t.valve
	s.nitro_seconds /= pow(t.valve, 1.15)
	s.steer_lock = clampf(s.steer_lock * t.steer_lock, 0.35, 0.85)
	return s


static func part_price(key: String, stage: int) -> int:
	var prices: Array = PARTS[key].prices
	return prices[stage] if stage < prices.size() else 0


## Spend credits on a workshop part. kind: gearbox, diff, compound, induction or
## swap; index is the chosen variant (ignored for staged parts). "" means done.
static func buy(profile, id: int, kind: String, index: int = 0) -> String:
	if id < 0 or id >= profile.cars.size() or not profile.cars[id].owned: return "Buy this car first"
	var car: Dictionary = profile.cars[id]
	var spec: Spec = load("res://vehicles/catalog.gd").spec(id)
	var now := clean(car.tuning, spec)
	var price := 0
	if PARTS.has(kind):
		var key := "diff_kit" if kind == "diff" else kind
		if now[key] >= PARTS[kind].prices.size(): return "Fully upgraded"
		price = part_price(kind, now[key])
		if profile.credits < price: return "Insufficient credits"
		car.tuning[key] = now[key] + 1
	else:
		var list: Array = {"compound": COMPOUNDS, "induction": INDUCTION, "swap": SWAPS}.get(kind, [])
		if index < 0 or index >= list.size(): return "Unknown part"
		if kind == "swap" and not swap_fits(spec, index): return "This engine does not suit the car"
		if kind == "induction" and spec.electric: return "Electric cars need no induction"
		if now[kind] == index: return "Already fitted"
		price = 0 if has_part(car, kind, index) else list[index].price
		if profile.credits < price: return "Insufficient credits"
		if price > 0:
			var shelf: Array = _shelf(car)
			shelf.append("%s%d" % [kind, index])
			car.tuning.shelf = shelf
		car.tuning[kind] = index
	profile.credits -= price
	profile.save()
	return ""


static func has_part(car: Dictionary, kind: String, index: int) -> bool:
	return index == 0 or "%s%d" % [kind, index] in _shelf(car)


static func _shelf(car: Dictionary) -> Array:
	var shelf: Variant = car.get("tuning", {}).get("shelf")
	return shelf.filter(func(entry): return entry is String and entry.length() < 16).slice(0, 24) if shelf is Array else []


## Everything spent on workshop parts, for resale.
static func invested(car: Dictionary) -> int:
	var t := clean(car.get("tuning", {}))
	var total := 0
	for kind: String in PARTS:
		for stage in t["diff_kit" if kind == "diff" else kind]: total += part_price(kind, stage)
	for list in [["compound", COMPOUNDS], ["induction", INDUCTION], ["swap", SWAPS]]:
		for i in range(1, list[1].size()):
			if has_part(car, list[0], i): total += list[1][i].price
	return total


## Move one slider by whole steps. Returns false when its part is missing.
static func adjust(car: Dictionary, key: String, direction: int) -> bool:
	if not SLIDERS.has(key) or not unlocked(key, car): return false
	var row: Array = SLIDERS[key]
	var value: float = clean(car.tuning)[key]
	car.tuning[key] = snappedf(clampf(value + row[3] * direction, row[1], row[2]), 0.005)
	return true


## Apply a preset to every slider whose part is fitted.
static func preset(car: Dictionary, name: String) -> void:
	for key: String in SLIDERS:
		if unlocked(key, car): car.tuning[key] = PRESETS[name].get(key, SLIDERS[key][4])


static func reset(car: Dictionary) -> void:
	for key: String in SLIDERS: car.tuning.erase(key)


static func text(key: String, value: float) -> String:
	var row: Array = SLIDERS[key]
	match key:
		"diff": return "%d%%" % roundi(value * 100)
		"brake_bias": return "Factory" if is_zero_approx(value) else "%d%% %s" % [roundi(absf(value) * 100), "front" if value > 0 else "rear"]
		"spread": return "Factory" if is_zero_approx(value) else ("Close %d" if value < 0 else "Wide %d") % roundi(absf(value) * 20)
		"ride": return "Factory" if is_zero_approx(value) else "%+d mm" % roundi(value * 1000)
		"camber", "pressure": return "%.1f%s" % [value, row[5]]
	return "%.2f%s" % [value, row[5]]
