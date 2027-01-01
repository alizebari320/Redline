extends RefCounted
## Every drivable vehicle, in save and showroom order. Append only: the first
## five ids match the order used by version 1 save files.

const Spec = preload("res://vehicles/vehicle_spec.gd")
const Extra = preload("res://vehicles/extra.gd")

## The 15 cars of the artist's series are fictional. Mass, drive and cylinders are estimates
## after the kind of car each one shows; sizes come from the model. Torque moves with mass and
## redline, so a car pulls like the one that had its id before and careers stay balanced. For
## the same reason the Cheetah, the Sigil and the Tozzo drive all four wheels.
const DATA := [
	{"id": "kairo_s1", "title": "BMW M4 Competition", "style": "SPORT COUPE", "maker": "BMW", "model": 0,
		# Kerb mass and cylinders of the real car; torque and fuel use scaled so its pace stays.
		"mass": 1725.0, "front_weight": 0.51, "torque": 843.0, "redline": 8000.0, "top": 232.0,
		"tire_grip": 1.0, "brakes": 22.0, "stability": 0.55, "half_width": 0.98, "half_length": 2.22,
		"tank": 52.0, "burn": 0.326, "cylinders": 6, "voice_pitch": 1.0},
	{"id": "tempest_rs", "title": "Asti Stradale '89", "style": "RALLY HATCH", "maker": "Asti", "model": 1,
		"mass": 1300.0, "front_weight": 0.57, "front_drive": 0.45, "wheelbase": 2.522, "wheel_radius": 0.299, "torque": 702.0, "redline": 7200.0, "top": 218.0,
		"curve": [0.74, 0.95, 1.0, 0.99, 0.92, 0.80, 0.63], "gears": [4.2, 2.65, 1.86, 1.42, 1.13, 0.92],
		"tire_grip": 1.08, "wet_loss": 0.16, "off_road": 1.0, "brakes": 22.8, "stability": 0.45, "cg_height": 0.50, "steer_lock": 0.54, "downforce": 0.55, "suspension": 0.82,
		"half_width": 0.838, "half_length": 1.976, "tank": 48.0, "burn": 0.38, "cylinders": 4, "voice_pitch": 0.94},
	{"id": "vanta_gt", "title": "Phoenix 455 '71", "style": "MUSCLE", "maker": "Phoenix", "model": 2,
		"mass": 1660.0, "front_weight": 0.51, "wheelbase": 2.740, "wheel_radius": 0.322, "torque": 1144.0, "redline": 6200.0, "top": 259.0,
		"curve": [0.80, 0.96, 1.0, 0.98, 0.93, 0.84, 0.70], "gears": [3.6, 2.35, 1.70, 1.31, 1.04, 0.84],
		"tire_grip": 0.96, "brakes": 20.8, "stability": 0.32, "cg_height": 0.50, "steer_lock": 0.58, "downforce": 0.59, "shift_time": 0.14,
		"half_width": 1.005, "half_length": 2.619, "tank": 70.0, "burn": 0.52, "cylinders": 8, "voice_pitch": 0.80},
	{"id": "mistral_x", "title": "JDM Sport '99", "style": "STREET TUNER", "maker": "JDM", "model": 3,
		"mass": 1480.0, "front_weight": 0.52, "wheelbase": 2.718, "wheel_radius": 0.325, "torque": 829.0, "redline": 8000.0, "top": 246.0,
		"curve": [0.52, 0.68, 0.84, 0.96, 1.0, 0.97, 0.84], "gears": [4.1, 2.62, 1.88, 1.45, 1.16, 0.94],
		"tire_grip": 1.05, "brakes": 23.0, "stability": 0.38, "cg_height": 0.44, "steer_lock": 0.57, "downforce": 0.64, "shift_time": 0.095,
		"half_width": 0.903, "half_length": 2.342, "tank": 54.0, "burn": 0.36, "cylinders": 6, "voice_pitch": 1.08},
	{"id": "solstice_r", "title": "Cheetah '84", "style": "SUPERCAR", "maker": "Cheetah", "model": 4,
		"mass": 1500.0, "front_weight": 0.43, "front_drive": 0.25, "wheelbase": 2.610, "wheel_radius": 0.320, "torque": 1218.0, "redline": 7600.0, "top": 296.0,
		"curve": [0.60, 0.76, 0.90, 0.98, 1.0, 0.96, 0.84], "gears": [3.7, 2.45, 1.80, 1.40, 1.12, 0.92],
		"tire_grip": 1.10, "brakes": 24.5, "stability": 0.60, "cg_height": 0.40, "steer_lock": 0.55, "downforce": 1.43, "shift_time": 0.07,
		"half_width": 0.959, "half_length": 2.304, "tank": 62.0, "burn": 0.52, "cylinders": 12, "voice_pitch": 1.04},
	{"id": "minnow_pico", "title": "Lasley '67", "style": "CITY CAR", "class": "economy", "maker": "Lasley", "model": 6, "paint": 3,
		"mass": 700.0, "front_weight": 0.60, "front_drive": 1.0, "wheelbase": 2.020, "wheel_radius": 0.236, "torque": 305.0, "redline": 7000.0, "top": 188.0,
		"curve": [0.82, 0.96, 1.0, 0.97, 0.90, 0.80, 0.66], "gears": [3.9, 2.35, 1.62, 1.24, 1.0],
		"tire_grip": 1.07, "wet_loss": 0.17, "brakes": 21.0, "brake_bias": 0.66, "stability": 0.62, "cg_height": 0.45, "steer_lock": 0.56, "suspension": 0.85, "downforce": 0.22,
		"half_width": 0.717, "half_length": 1.590, "tank": 36.0, "burn": 0.40, "nitro_power": 8.0, "cylinders": 4, "voice_pitch": 1.12},
	{"id": "aldine_vela", "title": "BMW M3 E30", "style": "CLASSIC COUPE", "class": "sport", "maker": "BMW", "model": 7, "paint": 0,
		"mass": 1200.0, "front_weight": 0.51, "wheelbase": 2.44, "wheel_radius": 0.315, "torque": 609.0, "redline": 7200.0, "top": 208.0,
		"curve": [0.66, 0.82, 0.94, 1.0, 0.99, 0.92, 0.78], "gears": [3.7, 2.25, 1.55, 1.18, 0.94],
		"tire_grip": 1.06, "wet_loss": 0.27, "brakes": 19.0, "stability": 0.26, "cg_height": 0.46, "steer_lock": 0.60, "suspension": 0.75, "downforce": 0.22, "shift_time": 0.16,
		"half_width": 0.83, "half_length": 2.06, "tank": 48.0, "burn": 0.33, "cylinders": 4, "voice_pitch": 0.98},
	{"id": "brannock_maul", "title": "Duke '69", "style": "BIG BLOCK MUSCLE", "class": "muscle", "maker": "Duke", "model": 8, "paint": 0,
		"mass": 1740.0, "front_weight": 0.56, "wheelbase": 2.934, "wheel_radius": 0.316, "torque": 1210.0, "redline": 6000.0, "top": 246.0,
		"curve": [0.92, 1.0, 1.0, 0.95, 0.87, 0.76, 0.60], "gears": [3.1, 1.95, 1.38, 1.0],
		"tire_grip": 0.91, "wet_loss": 0.29, "brakes": 18.8, "stability": 0.30, "cg_height": 0.52, "steer_lock": 0.57, "suspension": 0.70, "downforce": 0.35, "shift_time": 0.19,
		"half_width": 0.969, "half_length": 2.784, "tank": 78.0, "burn": 0.65, "cylinders": 8, "voice_pitch": 0.68},
	{"id": "nordvik_skar", "title": "Sigil '07", "style": "STAGE RALLY", "class": "rally", "maker": "Sigil", "model": 9, "paint": 1,
		"mass": 1400.0, "front_weight": 0.55, "front_drive": 0.5, "wheelbase": 2.558, "wheel_radius": 0.322, "torque": 844.0, "redline": 7400.0, "top": 214.0,
		"curve": [0.62, 0.90, 1.0, 1.0, 0.96, 0.86, 0.68], "gears": [4.4, 2.9, 2.08, 1.60, 1.26, 1.0],
		"tire_grip": 1.10, "wet_loss": 0.11, "off_road": 1.0, "brakes": 22.5, "stability": 0.30, "cg_height": 0.50, "steer_lock": 0.68, "suspension": 0.90, "downforce": 0.83, "shift_time": 0.08,
		"half_width": 0.881, "half_length": 2.197, "tank": 50.0, "burn": 0.41, "cylinders": 5, "voice_pitch": 0.96},
	{"id": "terrax_bastion", "title": "Bokaroo '67", "style": "OFF-ROADER", "class": "utility", "maker": "Bokaroo", "model": 10, "paint": 9,
		"mass": 1900.0, "front_weight": 0.53, "front_drive": 0.5, "wheelbase": 2.612, "wheel_radius": 0.389, "torque": 954.0, "redline": 5200.0, "idle_rpm": 750.0, "top": 178.0,
		"curve": [0.90, 1.0, 1.0, 0.96, 0.88, 0.76, 0.60], "gears": [4.6, 2.85, 1.95, 1.45, 1.10],
		"tire_grip": 0.94, "wet_loss": 0.09, "off_road": 1.0, "brakes": 19.0, "stability": 0.60, "cg_height": 0.66, "steer_lock": 0.62, "suspension": 0.60, "downforce": 0.09, "shift_time": 0.18,
		"half_width": 0.937, "half_length": 2.412, "tank": 90.0, "burn": 0.59, "cylinders": 8, "voice_pitch": 0.62},
	{"id": "harrow_packhorse", "title": "Lightbody Lifted '85", "style": "PICKUP", "class": "utility", "maker": "Lightbody", "model": 11, "paint": 1,
		"mass": 1650.0, "front_weight": 0.59, "wheelbase": 2.900, "wheel_radius": 0.349, "torque": 1029.0, "redline": 5600.0, "idle_rpm": 750.0, "top": 204.0,
		"curve": [0.90, 1.0, 1.0, 0.96, 0.88, 0.77, 0.62], "gears": [3.9, 2.5, 1.75, 1.32, 1.02],
		"tire_grip": 0.92, "wet_loss": 0.19, "off_road": 0.5, "brakes": 19.0, "stability": 0.38, "cg_height": 0.56, "steer_lock": 0.53, "suspension": 0.62, "downforce": 0.08, "shift_time": 0.17,
		"half_width": 0.918, "half_length": 2.599, "tank": 95.0, "burn": 0.73, "cylinders": 4, "voice_pitch": 0.74},
	{"id": "lumen_arc", "title": "Tesla Model 3", "style": "ELECTRIC SPORTS", "class": "electric", "maker": "Tesla", "model": 12, "paint": 4, "electric": true,
		"mass": 1840.0, "front_weight": 0.49, "front_drive": 0.40, "wheelbase": 2.90, "wheel_radius": 0.360, "torque": 1520.0, "redline": 8700.0, "idle_rpm": 0.0, "top": 238.0,
		"curve": [1.0, 1.0, 1.0, 0.86, 0.68, 0.54, 0.43], "gears": [1.75, 1.0], "engine_braking": 0.24,
		"tire_grip": 1.08, "wet_loss": 0.18, "brakes": 23.5, "stability": 0.62, "cg_height": 0.36, "suspension": 1.05, "downforce": 0.60, "shift_time": 0.03,
		"half_width": 0.975, "half_length": 2.27, "tank": 60.0, "burn": 0.48, "cylinders": 0, "voice_pitch": 1.30},
	{"id": "castellan_meridian", "title": "Tozzo '98", "style": "LUXURY SALOON", "class": "luxury", "maker": "Tozzo", "model": 13, "paint": 5,
		"mass": 1480.0, "front_weight": 0.53, "front_drive": 0.12, "wheelbase": 2.588, "wheel_radius": 0.306, "torque": 869.0, "redline": 7000.0, "idle_rpm": 700.0, "top": 252.0,
		"curve": [0.88, 0.99, 1.0, 0.98, 0.92, 0.82, 0.66], "gears": [4.3, 2.9, 2.1, 1.62, 1.28, 1.02, 0.84],
		"tire_grip": 1.02, "wet_loss": 0.15, "brakes": 21.8, "stability": 0.72, "cg_height": 0.39, "steer_lock": 0.48, "suspension": 0.72, "downforce": 0.38, "shift_time": 0.10,
		"half_width": 0.883, "half_length": 2.317, "tank": 88.0, "burn": 0.66, "cylinders": 6, "voice_pitch": 0.84},
	{"id": "dobbin_haul", "title": "Shvan '92", "style": "DELIVERY VAN", "class": "utility", "maker": "Shvan", "model": 14, "paint": 4,
		"mass": 2000.0, "front_weight": 0.55, "wheelbase": 3.136, "wheel_radius": 0.351, "torque": 942.0, "redline": 5000.0, "idle_rpm": 750.0, "top": 172.0,
		"curve": [0.84, 1.0, 1.0, 0.95, 0.86, 0.74, 0.58], "gears": [4.4, 2.7, 1.85, 1.38, 1.08, 0.88],
		"tire_grip": 0.93, "wet_loss": 0.18, "brakes": 18.8, "stability": 0.66, "cg_height": 0.70, "steer_lock": 0.63, "suspension": 0.60, "downforce": 0.09, "shift_time": 0.16,
		"half_width": 0.979, "half_length": 2.656, "tank": 80.0, "burn": 0.34, "cylinders": 8, "voice_pitch": 0.56},
	{"id": "fennick_splinter", "title": "Roadster '00", "style": "TRACK CAR", "class": "track", "maker": "Roadster", "model": 15, "paint": 8,
		"mass": 870.0, "front_weight": 0.45, "wheelbase": 2.336, "wheel_radius": 0.301, "torque": 486.0, "redline": 8400.0, "top": 226.0,
		"curve": [0.54, 0.70, 0.84, 0.95, 1.0, 0.98, 0.88], "gears": [3.5, 2.45, 1.86, 1.50, 1.24, 1.04],
		"tire_grip": 1.17, "wet_loss": 0.32, "brakes": 26.0, "brake_bias": 0.58, "stability": 0.68, "cg_height": 0.32, "steer_lock": 0.55, "suspension": 1.45, "downforce": 1.64, "shift_time": 0.05,
		"half_width": 0.824, "half_length": 1.917, "tank": 34.0, "burn": 0.32, "cylinders": 4, "voice_pitch": 1.24},
	{"id": "auriga_nocturne", "title": "Saba V12 '95", "style": "V12 HYPERCAR", "class": "hyper", "maker": "Saba", "model": 16, "paint": 6,
		"mass": 1480.0, "front_weight": 0.43, "front_drive": 0.30, "wheelbase": 2.748, "wheel_radius": 0.346, "torque": 1332.0, "redline": 8400.0, "top": 324.0,
		"curve": [0.66, 0.84, 0.95, 1.0, 1.0, 0.95, 0.83], "gears": [3.5, 2.45, 1.86, 1.48, 1.20, 1.0, 0.85],
		"tire_grip": 1.13, "wet_loss": 0.21, "brakes": 26.0, "stability": 0.56, "cg_height": 0.35, "steer_lock": 0.55, "suspension": 1.35, "downforce": 1.82, "shift_time": 0.045,
		"half_width": 0.978, "half_length": 2.353, "tank": 70.0, "burn": 0.69, "cylinders": 12, "voice_pitch": 1.18},
	{"id": "veldt_kestrel", "title": "Urban '10", "style": "PERFORMANCE SUV", "class": "suv", "maker": "Urban", "model": 17, "paint": 0,
		"mass": 1500.0, "front_weight": 0.53, "front_drive": 0.45, "wheelbase": 2.674, "wheel_radius": 0.326, "torque": 1012.0, "redline": 6800.0, "top": 250.0,
		"curve": [0.86, 1.0, 1.0, 0.97, 0.91, 0.82, 0.68], "gears": [4.5, 3.0, 2.15, 1.66, 1.30, 1.04, 0.86],
		"tire_grip": 1.05, "wet_loss": 0.14, "off_road": 0.4, "brakes": 22.8, "stability": 0.58, "cg_height": 0.54, "steer_lock": 0.53, "suspension": 0.95, "downforce": 0.40, "shift_time": 0.08,
		"half_width": 0.884, "half_length": 2.169, "tank": 85.0, "burn": 0.80, "cylinders": 4, "voice_pitch": 0.88},
	{"id": "cinder_vesper", "title": "Hazer Turbo '81", "style": "WEDGE SUPERCAR", "class": "super", "maker": "Hazer", "model": 18, "paint": 2,
		"mass": 1290.0, "front_weight": 0.42, "wheelbase": 2.440, "wheel_radius": 0.304, "torque": 883.0, "redline": 7000.0, "top": 282.0,
		"curve": [0.64, 0.80, 0.93, 1.0, 1.0, 0.93, 0.78], "gears": [3.4, 2.25, 1.62, 1.26, 1.0],
		"tire_grip": 1.06, "wet_loss": 0.27, "brakes": 22.4, "stability": 0.38, "cg_height": 0.37, "steer_lock": 0.57, "suspension": 1.10, "downforce": 0.74, "shift_time": 0.12,
		"half_width": 0.927, "half_length": 2.131, "tank": 85.0, "burn": 0.65, "cylinders": 6, "voice_pitch": 0.78},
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
