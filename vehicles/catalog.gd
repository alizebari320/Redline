extends RefCounted
## Every drivable vehicle, in save and showroom order. Append only: the first
## five ids match the order used by version 1 save files.

const Spec = preload("res://vehicles/vehicle_spec.gd")

const DATA := [
	{"id": "kairo_s1", "title": "Kairo S1", "style": "SPORT COUPE", "maker": "Kairo", "price": 0, "model": 0,
		"mass": 1340.0, "front_weight": 0.51, "torque": 655.0, "redline": 8000.0, "top": 232.0,
		"tire_grip": 1.0, "brakes": 22.0, "stability": 0.55, "half_width": 0.98, "half_length": 2.22,
		"tank": 52.0, "cylinders": 4, "voice_pitch": 1.0},
	{"id": "tempest_rs", "title": "Tempest RS", "style": "RALLY HATCH", "maker": "Tempest", "price": 8500, "model": 1,
		"mass": 1290.0, "front_weight": 0.57, "front_drive": 0.45, "torque": 660.0, "redline": 7600.0, "top": 218.0,
		"curve": [0.74, 0.95, 1.0, 0.99, 0.92, 0.80, 0.63], "gears": [4.2, 2.65, 1.86, 1.42, 1.13, 0.92],
		"tire_grip": 1.08, "wet_loss": 0.16, "brakes": 22.8, "stability": 0.45, "cg_height": 0.52, "suspension": 0.82,
		"half_width": 0.94, "half_length": 2.07, "tank": 48.0, "burn": 0.38, "cylinders": 4, "voice_pitch": 0.94},
	{"id": "vanta_gt", "title": "Vanta GT", "style": "MUSCLE", "maker": "Vanta", "price": 15500, "model": 2,
		"mass": 1560.0, "front_weight": 0.51, "torque": 980.0, "redline": 6800.0, "top": 259.0,
		"curve": [0.80, 0.96, 1.0, 0.98, 0.93, 0.84, 0.70], "gears": [3.6, 2.35, 1.70, 1.31, 1.04, 0.84],
		"tire_grip": 0.96, "brakes": 20.8, "stability": 0.32, "cg_height": 0.48, "shift_time": 0.14,
		"half_width": 0.99, "half_length": 2.32, "tank": 70.0, "burn": 0.55, "cylinders": 8, "voice_pitch": 0.80},
	{"id": "mistral_x", "title": "Mistral X", "style": "STREET TUNER", "maker": "Mistral", "price": 24500, "model": 3,
		"mass": 1280.0, "front_weight": 0.52, "torque": 675.0, "redline": 8500.0, "top": 246.0,
		"curve": [0.52, 0.68, 0.84, 0.96, 1.0, 0.97, 0.84], "gears": [4.1, 2.62, 1.88, 1.45, 1.16, 0.94],
		"tire_grip": 1.05, "brakes": 23.0, "stability": 0.38, "cg_height": 0.43, "shift_time": 0.095,
		"half_width": 0.95, "half_length": 2.16, "tank": 54.0, "cylinders": 6, "voice_pitch": 1.08},
	{"id": "solstice_r", "title": "Solstice R", "style": "HYPERCAR", "maker": "Solstice", "price": 37500, "model": 4,
		"mass": 1310.0, "front_weight": 0.43, "front_drive": 0.25, "torque": 940.0, "redline": 8600.0, "top": 296.0,
		"curve": [0.60, 0.76, 0.90, 0.98, 1.0, 0.96, 0.84], "gears": [3.7, 2.45, 1.80, 1.40, 1.12, 0.92],
		"tire_grip": 1.10, "brakes": 24.5, "stability": 0.60, "cg_height": 0.40, "downforce": 1.25, "shift_time": 0.07,
		"half_width": 1.02, "half_length": 2.25, "tank": 62.0, "burn": 0.60, "cylinders": 10, "voice_pitch": 1.14},
]

static var _specs: Array[Spec] = []


static func all() -> Array[Spec]:
	if _specs.is_empty():
		for entry in DATA:
			_specs.append(make(entry))
	return _specs


static func size() -> int:
	return DATA.size()


static func spec(index: int) -> Spec:
	var list := all()
	return list[clampi(index, 0, list.size() - 1)]


static func index_of(id: String) -> int:
	for i in DATA.size():
		if DATA[i].id == id:
			return i
	return -1


## Build a spec from plain data. "top" (km/h) is a design target: the final
## drive and drag are derived from it, so power upgrades still raise it.
static func make(data: Dictionary) -> Spec:
	var s := Spec.new()
	for key: String in data:
		if key == "top":
			continue
		var value: Variant = data[key]
		s.set(key, PackedFloat32Array(value) if value is Array else value)
	if data.has("top"):
		gear_for(s, data.top / 3.6)
	return s


static func gear_for(s: Spec, top: float) -> void:
	# The top gear reaches the redline 20% above the design speed, which leaves
	# room for tuning and nitro. Drag balances the engine at the design speed.
	s.final_drive = s.redline * TAU / 60.0 * s.wheel_radius / (s.gears[-1] * top * 1.2)
	var force := s.torque_at(s.redline / 1.2) * s.gears[-1] * s.final_drive * 0.92 / s.wheel_radius
	s.drag = maxf(0.2, (force - s.mass * 0.16) / (top * top))
