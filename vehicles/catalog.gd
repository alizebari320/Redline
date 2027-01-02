extends RefCounted
## Every drivable vehicle, in save and showroom order. Append only: the first
## five ids match the order used by version 1 save files.

const Spec = preload("res://vehicles/vehicle_spec.gd")
const Extra = preload("res://vehicles/extra.gd")

## The 15 cars of the artist's series are fictional. Mass, weight distribution, height of the
## centre of gravity, driven wheels, gears, redline and cylinders are estimates after the kind
## of car each one shows (table in docs/fleet.md); sizes come from the model. Torque is on the
## game's own scale, well above a real engine: it keeps every car near the pace its id had
## before, so that careers and medals stay fair.
const DATA := [
	{"id": "kairo_s1", "title": "BMW M4 Competition", "style": "SPORT COUPE", "maker": "BMW", "model": 0,
		# Mass, gears and cylinders close to the real car; torque on the game's scale.
		"mass": 1725.0, "front_weight": 0.53, "torque": 905.0, "redline": 7200.0, "top": 232.0, "curve": [0.74, 0.96, 1.00, 1.00, 0.98, 0.90, 0.74], "gears": [5.00, 3.20, 2.14, 1.72, 1.31, 1.00, 0.82, 0.64], "throttle_rate": 18.0, "engine_braking": 0.11, "shift_time": 0.06,
		"tire_grip": 1.0, "traction": 1.15, "brakes": 22.0, "stability": 0.55, "cg_height": 0.48, "half_width": 0.98, "half_length": 2.22,
		"tank": 52.0, "burn": 0.326, "cylinders": 6, "voice_pitch": 1.0},
	{"id": "tempest_rs", "title": "Asti Stradale '89", "style": "RALLY HATCH", "maker": "Asti", "model": 1,
		"mass": 1300.0, "front_weight": 0.59, "front_drive": 0.47, "wheelbase": 2.522, "wheel_radius": 0.299, "torque": 690.0, "redline": 7200.0, "top": 215.0,
		"curve": [0.74, 0.95, 1.0, 0.99, 0.92, 0.80, 0.63], "gears": [3.50, 2.235, 1.518, 1.132, 0.928], "throttle_rate": 11.0,
		"tire_grip": 1.08, "wet_loss": 0.16, "off_road": 1.0, "brakes": 22.8, "stability": 0.45, "cg_height": 0.52, "steer_lock": 0.54, "downforce": 0.55, "suspension": 0.82,
		"half_width": 0.838, "half_length": 1.976, "tank": 48.0, "burn": 0.38, "cylinders": 4, "voice_pitch": 0.94},
	{"id": "vanta_gt", "title": "Phoenix 455 '71", "style": "MUSCLE", "maker": "Phoenix", "model": 2,
		"mass": 1700.0, "front_weight": 0.55, "wheelbase": 2.740, "wheel_radius": 0.322, "torque": 1110.0, "redline": 5600.0, "top": 252.0,
		"curve": [0.80, 0.96, 1.0, 0.98, 0.93, 0.84, 0.70], "gears": [2.85, 2.02, 1.35, 1.00], "throttle_rate": 13.0,
		"tire_grip": 0.96, "traction": 0.96, "brakes": 20.8, "stability": 0.32, "cg_height": 0.51, "steer_lock": 0.58, "downforce": 0.59, "shift_time": 0.14,
		"half_width": 1.005, "half_length": 2.445, "tank": 70.0, "burn": 0.52, "cylinders": 8, "voice_pitch": 0.80},
	{"id": "mistral_x", "title": "JDM Sport '99", "style": "STREET TUNER", "maker": "JDM", "model": 3,
		"mass": 1560.0, "front_weight": 0.55, "front_drive": 0.20, "wheelbase": 2.718, "wheel_radius": 0.325, "torque": 680.0, "redline": 8000.0, "top": 250.0,
		"curve": [0.52, 0.68, 0.84, 0.96, 1.0, 0.97, 0.84], "gears": [3.83, 2.36, 1.69, 1.31, 1.00, 0.79], "throttle_rate": 12.0,
		"tire_grip": 1.05, "brakes": 23.0, "stability": 0.38, "cg_height": 0.47, "steer_lock": 0.57, "downforce": 0.64, "shift_time": 0.095,
		"half_width": 0.903, "half_length": 2.342, "tank": 54.0, "burn": 0.36, "cylinders": 6, "voice_pitch": 1.08},
	{"id": "solstice_r", "title": "Cheetah '84", "style": "SUPERCAR", "maker": "Cheetah", "model": 4,
		"mass": 1630.0, "front_weight": 0.41, "wheelbase": 2.610, "wheel_radius": 0.320, "torque": 1250.0, "redline": 6800.0, "top": 292.0,
		"curve": [0.60, 0.76, 0.90, 0.98, 1.0, 0.96, 0.84], "gears": [3.14, 2.01, 1.53, 1.17, 0.875], "throttle_rate": 18.0,
		"tire_grip": 1.10, "traction": 1.10, "brakes": 24.5, "stability": 0.52, "cg_height": 0.43, "steer_lock": 0.55, "downforce": 1.43, "shift_time": 0.07,
		"half_width": 0.959, "half_length": 2.304, "tank": 62.0, "burn": 0.52, "cylinders": 12, "voice_pitch": 1.04},
	{"id": "minnow_pico", "title": "Lasley '67", "style": "CITY CAR", "class": "economy", "maker": "Lasley", "model": 6, "paint": 3,
		"mass": 700.0, "front_weight": 0.62, "front_drive": 1.0, "wheelbase": 2.020, "wheel_radius": 0.236, "torque": 280.0, "redline": 7000.0, "top": 182.0,
		"curve": [0.82, 0.96, 1.0, 0.97, 0.90, 0.80, 0.66], "gears": [3.20, 1.92, 1.36, 1.00], "throttle_rate": 15.0,
		"tire_grip": 1.07, "wet_loss": 0.17, "brakes": 21.0, "brake_bias": 0.66, "stability": 0.62, "cg_height": 0.48, "steer_lock": 0.56, "suspension": 0.85, "downforce": 0.22,
		"half_width": 0.717, "half_length": 1.590, "tank": 36.0, "burn": 0.40, "nitro_power": 8.0, "cylinders": 4, "voice_pitch": 1.12},
	{"id": "aldine_vela", "title": "BMW M3 E30", "style": "CLASSIC COUPE", "class": "sport", "maker": "BMW", "model": 7, "paint": 0,
		"mass": 1200.0, "front_weight": 0.51, "wheelbase": 2.44, "wheel_radius": 0.315, "torque": 515.0, "redline": 7200.0, "top": 212.0,
		"curve": [0.66, 0.82, 0.94, 1.0, 0.99, 0.92, 0.78], "gears": [3.72, 2.40, 1.77, 1.26, 1.00], "throttle_rate": 22.0,
		"tire_grip": 1.06, "wet_loss": 0.27, "brakes": 19.0, "stability": 0.26, "cg_height": 0.48, "steer_lock": 0.60, "suspension": 0.75, "downforce": 0.22, "shift_time": 0.16,
		"half_width": 0.83, "half_length": 2.06, "tank": 48.0, "burn": 0.33, "cylinders": 4, "voice_pitch": 0.98},
	{"id": "brannock_maul", "title": "Duke '69", "style": "BIG BLOCK MUSCLE", "class": "muscle", "maker": "Duke", "model": 8, "paint": 0,
		"mass": 1740.0, "front_weight": 0.57, "wheelbase": 2.934, "wheel_radius": 0.316, "torque": 1090.0, "redline": 5600.0, "top": 242.0,
		"curve": [0.92, 1.0, 1.0, 0.95, 0.87, 0.76, 0.60], "gears": [2.75, 1.93, 1.39, 1.00], "throttle_rate": 12.0,
		"tire_grip": 0.91, "traction": 0.96, "wet_loss": 0.29, "brakes": 18.8, "stability": 0.30, "cg_height": 0.52, "steer_lock": 0.57, "suspension": 0.70, "downforce": 0.35, "shift_time": 0.19,
		"half_width": 0.969, "half_length": 2.615, "tank": 78.0, "burn": 0.65, "cylinders": 8, "voice_pitch": 0.68},
	{"id": "nordvik_skar", "title": "Sigil '07", "style": "STAGE RALLY", "class": "rally", "maker": "Sigil", "model": 9, "paint": 1,
		"mass": 1390.0, "front_weight": 0.62, "front_drive": 1.00, "wheelbase": 2.558, "wheel_radius": 0.322, "torque": 750.0, "redline": 7000.0, "top": 220.0,
		"curve": [0.62, 0.90, 1.0, 1.0, 0.96, 0.86, 0.68], "gears": [3.60, 2.24, 1.56, 1.18, 0.94, 0.78], "throttle_rate": 12.0,
		"tire_grip": 1.07, "traction": 1.32, "wet_loss": 0.11, "off_road": 1.0, "brakes": 22.5, "stability": 0.45, "cg_height": 0.52, "steer_lock": 0.68, "suspension": 0.90, "downforce": 0.83, "shift_time": 0.08,
		"half_width": 0.881, "half_length": 2.197, "tank": 50.0, "burn": 0.41, "cylinders": 5, "voice_pitch": 0.96},
	{"id": "terrax_bastion", "title": "Bokaroo '67", "style": "OFF-ROADER", "class": "utility", "maker": "Bokaroo", "model": 10, "paint": 9,
		"mass": 1850.0, "front_weight": 0.54, "front_drive": 0.5, "wheelbase": 2.612, "wheel_radius": 0.389, "torque": 795.0, "redline": 4800.0, "idle_rpm": 750.0, "top": 170.0,
		"curve": [0.90, 1.0, 1.0, 0.96, 0.88, 0.76, 0.60], "gears": [4.00, 2.41, 1.50, 1.00], "throttle_rate": 11.0,
		"tire_grip": 0.89, "wet_loss": 0.09, "off_road": 1.0, "brakes": 19.0, "stability": 0.60, "cg_height": 0.74, "steer_lock": 0.62, "suspension": 0.60, "downforce": 0.09, "shift_time": 0.18,
		"half_width": 0.937, "half_length": 2.295, "tank": 90.0, "burn": 0.59, "cylinders": 8, "voice_pitch": 0.62},
	{"id": "harrow_packhorse", "title": "Lightbody Lifted '85", "style": "PICKUP", "class": "utility", "maker": "Lightbody", "model": 11, "paint": 1,
		"mass": 1650.0, "front_weight": 0.57, "front_drive": 0.45, "wheelbase": 2.900, "wheel_radius": 0.349, "torque": 620.0, "redline": 5600.0, "idle_rpm": 750.0, "top": 175.0,
		"curve": [0.90, 1.0, 1.0, 0.96, 0.88, 0.77, 0.62], "gears": [3.95, 2.14, 1.38, 1.00, 0.85], "throttle_rate": 12.0,
		"tire_grip": 0.88, "wet_loss": 0.19, "off_road": 0.5, "brakes": 19.0, "stability": 0.38, "cg_height": 0.72, "steer_lock": 0.53, "suspension": 0.62, "downforce": 0.08, "shift_time": 0.17,
		"half_width": 0.918, "half_length": 2.465, "tank": 95.0, "burn": 0.73, "cylinders": 4, "voice_pitch": 0.74},
	{"id": "lumen_arc", "title": "Tesla Model 3", "style": "ELECTRIC SPORTS", "class": "electric", "maker": "Tesla", "model": 12, "paint": 4, "electric": true,
		"mass": 1840.0, "front_weight": 0.48, "front_drive": 0.42, "wheelbase": 2.90, "wheel_radius": 0.360, "torque": 2500.0, "redline": 8700.0, "idle_rpm": 0.0, "top": 242.0,
		"curve": [1.00, 1.00, 0.72, 0.50, 0.39, 0.32, 0.27], "gears": [1.00], "throttle_rate": 32.0, "engine_braking": 0.38,
		"tire_grip": 1.08, "wet_loss": 0.18, "brakes": 23.5, "stability": 0.62, "cg_height": 0.44, "suspension": 1.05, "downforce": 0.60, "shift_time": 0.03,
		"half_width": 0.975, "half_length": 2.27, "tank": 60.0, "burn": 0.48, "cylinders": 0, "voice_pitch": 1.30},
	{"id": "castellan_meridian", "title": "Tozzo '98", "style": "LUXURY SALOON", "class": "luxury", "maker": "Tozzo", "model": 13, "paint": 5,
		"mass": 1420.0, "front_weight": 0.54, "wheelbase": 2.588, "wheel_radius": 0.306, "torque": 735.0, "redline": 7000.0, "idle_rpm": 700.0, "top": 246.0,
		"curve": [0.88, 0.99, 1.0, 0.98, 0.92, 0.82, 0.66], "gears": [3.87, 2.18, 1.48, 1.22, 1.00, 0.87], "throttle_rate": 17.0,
		"tire_grip": 1.02, "wet_loss": 0.15, "brakes": 21.8, "stability": 0.60, "cg_height": 0.48, "steer_lock": 0.48, "suspension": 0.82, "downforce": 0.38, "shift_time": 0.10,
		"half_width": 0.883, "half_length": 2.205, "tank": 88.0, "burn": 0.66, "cylinders": 6, "voice_pitch": 0.84},
	{"id": "dobbin_haul", "title": "Shvan '92", "style": "DELIVERY VAN", "class": "utility", "maker": "Shvan", "model": 14, "paint": 4,
		"mass": 2100.0, "front_weight": 0.54, "wheelbase": 3.136, "wheel_radius": 0.351, "torque": 745.0, "redline": 4800.0, "idle_rpm": 750.0, "top": 171.0,
		"curve": [0.84, 1.0, 1.0, 0.95, 0.86, 0.74, 0.58], "gears": [3.06, 1.63, 1.00, 0.70], "throttle_rate": 13.0,
		"tire_grip": 0.86, "wet_loss": 0.18, "brakes": 18.8, "stability": 0.66, "cg_height": 0.80, "steer_lock": 0.63, "suspension": 0.55, "downforce": 0.09, "shift_time": 0.16,
		"half_width": 0.979, "half_length": 2.470, "tank": 80.0, "burn": 0.34, "cylinders": 8, "voice_pitch": 0.56},
	{"id": "fennick_splinter", "title": "Roadster '00", "style": "TRACK CAR", "class": "track", "maker": "Roadster", "model": 15, "paint": 8,
		"mass": 870.0, "front_weight": 0.39, "wheelbase": 2.336, "wheel_radius": 0.301, "torque": 445.0, "redline": 7600.0, "top": 228.0,
		"curve": [0.54, 0.70, 0.84, 0.95, 1.0, 0.98, 0.88], "gears": [3.58, 2.02, 1.35, 0.98, 0.81], "throttle_rate": 22.0,
		"tire_grip": 1.17, "wet_loss": 0.32, "brakes": 26.0, "brake_bias": 0.58, "stability": 0.45, "cg_height": 0.38, "steer_lock": 0.55, "suspension": 1.45, "downforce": 1.25, "shift_time": 0.05,
		"half_width": 0.824, "half_length": 1.870, "tank": 34.0, "burn": 0.32, "cylinders": 4, "voice_pitch": 1.24},
	{"id": "auriga_nocturne", "title": "Saba V12 '95", "style": "V12 HYPERCAR", "class": "hyper", "maker": "Saba", "model": 16, "paint": 6,
		"mass": 1530.0, "front_weight": 0.41, "wheelbase": 2.748, "wheel_radius": 0.346, "torque": 1310.0, "redline": 7600.0, "top": 324.0,
		"curve": [0.66, 0.84, 0.95, 1.0, 1.0, 0.95, 0.83], "gears": [2.31, 1.52, 1.12, 0.88, 0.68], "throttle_rate": 22.0,
		"tire_grip": 1.13, "traction": 1.15, "wet_loss": 0.21, "brakes": 26.0, "stability": 0.48, "cg_height": 0.42, "steer_lock": 0.55, "suspension": 1.35, "downforce": 1.82, "shift_time": 0.045,
		"half_width": 0.978, "half_length": 2.255, "tank": 70.0, "burn": 0.69, "cylinders": 12, "voice_pitch": 1.18},
	{"id": "veldt_kestrel", "title": "Urban '10", "style": "PERFORMANCE SUV", "class": "suv", "maker": "Urban", "model": 17, "paint": 0,
		"mass": 1400.0, "front_weight": 0.59, "front_drive": 0.62, "wheelbase": 2.674, "wheel_radius": 0.326, "torque": 860.0, "redline": 6400.0, "top": 240.0,
		"curve": [0.86, 1.0, 1.0, 0.97, 0.91, 0.82, 0.68], "gears": [4.45, 2.59, 1.69, 1.17, 0.87, 0.68], "throttle_rate": 11.0,
		"tire_grip": 0.98, "wet_loss": 0.14, "off_road": 0.4, "brakes": 22.8, "stability": 0.58, "cg_height": 0.62, "steer_lock": 0.53, "suspension": 0.78, "downforce": 0.40, "shift_time": 0.08,
		"half_width": 0.884, "half_length": 2.169, "tank": 85.0, "burn": 0.80, "cylinders": 4, "voice_pitch": 0.88},
	{"id": "cinder_vesper", "title": "Hazer Turbo '81", "style": "WEDGE SUPERCAR", "class": "super", "maker": "Hazer", "model": 18, "paint": 2,
		"mass": 1240.0, "front_weight": 0.43, "wheelbase": 2.440, "wheel_radius": 0.304, "torque": 805.0, "redline": 7000.0, "top": 276.0,
		"curve": [0.64, 0.80, 0.93, 1.0, 1.0, 0.93, 0.78], "gears": [2.92, 1.94, 1.32, 0.97, 0.76], "throttle_rate": 9.0,
		"tire_grip": 1.06, "wet_loss": 0.27, "brakes": 22.4, "stability": 0.38, "cg_height": 0.43, "steer_lock": 0.57, "suspension": 1.10, "downforce": 0.74, "shift_time": 0.12,
		"half_width": 0.927, "half_length": 2.131, "tank": 85.0, "burn": 0.65, "cylinders": 4, "voice_pitch": 0.81},
] + Extra.DATA

## Showroom classes in browsing order. Cars 0..4 predate the "class" key.
const CLASSES := {"economy": "Economy", "sport": "Sports coupes", "muscle": "Muscle", "rally": "Rally", "luxury": "Luxury",
	"suv": "Performance SUVs", "utility": "Trucks and off-road", "electric": "Electric", "track": "Track", "super": "Supercars", "hyper": "Hypercars"}
const FIRST_CLASSES := ["sport", "rally", "muscle", "sport", "hyper"]

static var _specs: Array[Spec] = []


static func all() -> Array[Spec]:
	if _specs.is_empty():
		for entry in DATA:
			_specs.append(make(entry))
	return _specs


static func size() -> int:
	return DATA.size()


## Preview vehicles are appended to the playable catalog, outside career progress.
static func collection_size() -> int:
	return DATA.size() - Extra.DATA.size()


static func preview(id: int) -> bool:
	return id >= collection_size() and id < size()


static func spec(index: int) -> Spec:
	var list := all()
	return list[clampi(index, 0, list.size() - 1)]


static func index_of(id: String) -> int:
	for i in DATA.size():
		if DATA[i].id == id:
			return i
	return -1


static func class_of(index: int) -> String:
	return DATA[index].get("class", FIRST_CLASSES[index] if index < FIRST_CLASSES.size() else "sport")


static func in_class(key: String) -> Array[int]:
	var out: Array[int] = []
	for i in DATA.size():
		if class_of(i) == key: out.append(i)
	return out


## Build a spec from plain data. "top" (km/h) is a design target: the final
## drive and drag are derived from it, so power upgrades still raise it.
static func make(data: Dictionary) -> Spec:
	var s := Spec.new()
	for key: String in data:
		if key in ["top", "class", "paint", "omit"]:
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
