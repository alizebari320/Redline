extends RefCounted
## Every drivable vehicle, in save and showroom order. Append only: the first
## five ids match the order used by version 1 save files.

const Spec = preload("res://vehicles/vehicle_spec.gd")
const Extra = preload("res://vehicles/extra.gd")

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
	# The bodies of the cars below live in vehicles/bodies/ (model 6 and up).
	{"id": "minnow_pico", "title": "Minnow Pico", "style": "CITY HATCH", "class": "economy", "maker": "Minnow", "price": 2800, "model": 6, "paint": 3,
		"mass": 940.0, "front_weight": 0.60, "front_drive": 1.0, "wheelbase": 2.40, "wheel_radius": 0.302, "torque": 410.0, "redline": 7000.0, "top": 188.0,
		"curve": [0.82, 0.96, 1.0, 0.97, 0.90, 0.80, 0.66], "gears": [3.9, 2.35, 1.62, 1.24, 1.0],
		"tire_grip": 1.07, "wet_loss": 0.17, "brakes": 21.0, "brake_bias": 0.66, "stability": 0.62, "cg_height": 0.53, "steer_lock": 0.64, "suspension": 0.85, "downforce": 0.30,
		"half_width": 0.86, "half_length": 1.84, "tank": 36.0, "burn": 0.30, "nitro_seconds": 2.8, "nitro_power": 8.0, "cylinders": 3, "voice_pitch": 1.16},
	{"id": "aldine_vela", "title": "Aldine Vela", "style": "CLASSIC COUPE", "class": "sport", "maker": "Aldine", "price": 6200, "model": 7, "paint": 0,
		"mass": 985.0, "front_weight": 0.51, "wheelbase": 2.44, "wheel_radius": 0.315, "torque": 500.0, "redline": 7200.0, "top": 208.0,
		"curve": [0.66, 0.82, 0.94, 1.0, 0.99, 0.92, 0.78], "gears": [3.7, 2.25, 1.55, 1.18, 0.94],
		"tire_grip": 1.06, "wet_loss": 0.27, "brakes": 19.0, "stability": 0.26, "cg_height": 0.46, "steer_lock": 0.60, "suspension": 0.75, "downforce": 0.22, "shift_time": 0.16,
		"half_width": 0.83, "half_length": 2.06, "tank": 48.0, "burn": 0.40, "cylinders": 6, "voice_pitch": 0.98},
	{"id": "brannock_maul", "title": "Brannock Maul", "style": "BIG BLOCK MUSCLE", "class": "muscle", "maker": "Brannock", "price": 13200, "model": 8, "paint": 0,
		"mass": 1720.0, "front_weight": 0.56, "wheelbase": 2.85, "wheel_radius": 0.352, "torque": 1220.0, "redline": 6000.0, "top": 246.0,
		"curve": [0.92, 1.0, 1.0, 0.95, 0.87, 0.76, 0.60], "gears": [3.1, 1.95, 1.38, 1.0],
		"tire_grip": 0.91, "wet_loss": 0.29, "brakes": 18.8, "stability": 0.30, "cg_height": 0.50, "suspension": 0.70, "downforce": 0.35, "shift_time": 0.19,
		"half_width": 0.985, "half_length": 2.42, "tank": 78.0, "burn": 0.66, "cylinders": 8, "voice_pitch": 0.68},
	{"id": "nordvik_skar", "title": "Nordvik Skar", "style": "STAGE RALLY", "class": "rally", "maker": "Nordvik", "price": 19800, "model": 9, "paint": 1,
		"mass": 1260.0, "front_weight": 0.55, "front_drive": 0.5, "wheelbase": 2.58, "wheel_radius": 0.336, "torque": 760.0, "redline": 7400.0, "top": 214.0,
		"curve": [0.62, 0.90, 1.0, 1.0, 0.96, 0.86, 0.68], "gears": [4.4, 2.9, 2.08, 1.60, 1.26, 1.0],
		"tire_grip": 1.10, "wet_loss": 0.11, "brakes": 22.5, "stability": 0.30, "cg_height": 0.50, "steer_lock": 0.68, "suspension": 0.90, "downforce": 0.75, "shift_time": 0.08,
		"half_width": 0.925, "half_length": 2.17, "tank": 50.0, "burn": 0.46, "cylinders": 5, "voice_pitch": 0.96},
	{"id": "terrax_bastion", "title": "Terrax Bastion", "style": "OFF-ROADER", "class": "utility", "maker": "Terrax", "price": 9600, "model": 10, "paint": 9,
		"mass": 2150.0, "front_weight": 0.53, "front_drive": 0.5, "wheelbase": 2.64, "wheel_radius": 0.418, "torque": 1080.0, "redline": 5200.0, "idle_rpm": 750.0, "top": 178.0,
		"curve": [0.90, 1.0, 1.0, 0.96, 0.88, 0.76, 0.60], "gears": [4.6, 2.85, 1.95, 1.45, 1.10],
		"tire_grip": 0.94, "wet_loss": 0.09, "brakes": 19.0, "stability": 0.60, "cg_height": 0.66, "steer_lock": 0.62, "suspension": 0.60, "downforce": 0.10, "shift_time": 0.18,
		"half_width": 0.95, "half_length": 2.10, "tank": 90.0, "burn": 0.52, "cylinders": 6, "voice_pitch": 0.66},
	{"id": "harrow_packhorse", "title": "Harrow Packhorse", "style": "PICKUP", "class": "utility", "maker": "Harrow", "price": 11400, "model": 11, "paint": 1,
		"mass": 2020.0, "front_weight": 0.59, "wheelbase": 3.12, "wheel_radius": 0.392, "torque": 1260.0, "redline": 5600.0, "idle_rpm": 750.0, "top": 204.0,
		"curve": [0.90, 1.0, 1.0, 0.96, 0.88, 0.77, 0.62], "gears": [3.9, 2.5, 1.75, 1.32, 1.02],
		"tire_grip": 0.92, "wet_loss": 0.19, "brakes": 19.0, "stability": 0.38, "cg_height": 0.60, "suspension": 0.62, "downforce": 0.10, "shift_time": 0.17,
		"half_width": 0.965, "half_length": 2.55, "tank": 95.0, "burn": 0.60, "cylinders": 8, "voice_pitch": 0.60},
	{"id": "lumen_arc", "title": "Lumen Arc", "style": "ELECTRIC SPORTS", "class": "electric", "maker": "Lumen", "price": 29500, "model": 12, "paint": 4, "electric": true,
		"mass": 1840.0, "front_weight": 0.49, "front_drive": 0.40, "wheelbase": 2.90, "wheel_radius": 0.360, "torque": 1520.0, "redline": 8700.0, "idle_rpm": 0.0, "top": 238.0,
		"curve": [1.0, 1.0, 1.0, 0.86, 0.68, 0.54, 0.43], "gears": [1.75, 1.0], "engine_braking": 0.24,
		"tire_grip": 1.08, "wet_loss": 0.18, "brakes": 23.5, "stability": 0.62, "cg_height": 0.36, "suspension": 1.05, "downforce": 0.60, "shift_time": 0.03,
		"half_width": 0.975, "half_length": 2.27, "tank": 60.0, "burn": 0.48, "nitro_seconds": 3.0, "cylinders": 0, "voice_pitch": 1.30},
	{"id": "castellan_meridian", "title": "Castellan Meridian", "style": "LUXURY SALOON", "class": "luxury", "maker": "Castellan", "price": 21500, "model": 13, "paint": 5,
		"mass": 1960.0, "front_weight": 0.53, "front_drive": 0.12, "wheelbase": 3.15, "wheel_radius": 0.362, "torque": 1240.0, "redline": 6500.0, "idle_rpm": 700.0, "top": 252.0,
		"curve": [0.88, 0.99, 1.0, 0.98, 0.92, 0.82, 0.66], "gears": [4.3, 2.9, 2.1, 1.62, 1.28, 1.02, 0.84],
		"tire_grip": 1.02, "wet_loss": 0.15, "brakes": 21.8, "stability": 0.72, "cg_height": 0.48, "suspension": 0.72, "downforce": 0.50, "shift_time": 0.10,
		"half_width": 0.96, "half_length": 2.55, "tank": 88.0, "burn": 0.50, "cylinders": 12, "voice_pitch": 0.84},
	{"id": "dobbin_haul", "title": "Dobbin Haul", "style": "DELIVERY VAN", "class": "utility", "maker": "Dobbin", "price": 3900, "model": 14, "paint": 4,
		"mass": 1880.0, "front_weight": 0.57, "front_drive": 1.0, "wheelbase": 3.04, "wheel_radius": 0.338, "torque": 820.0, "redline": 5400.0, "idle_rpm": 750.0, "top": 172.0,
		"curve": [0.84, 1.0, 1.0, 0.95, 0.86, 0.74, 0.58], "gears": [4.4, 2.7, 1.85, 1.38, 1.08, 0.88],
		"tire_grip": 0.93, "wet_loss": 0.18, "brakes": 18.8, "brake_bias": 0.66, "stability": 0.66, "cg_height": 0.68, "steer_lock": 0.62, "suspension": 0.60, "downforce": 0.08, "shift_time": 0.16,
		"half_width": 0.975, "half_length": 2.46, "tank": 80.0, "burn": 0.36, "cylinders": 4, "voice_pitch": 0.72},
	{"id": "fennick_splinter", "title": "Fennick Splinter", "style": "TRACK CAR", "class": "track", "maker": "Fennick", "price": 33500, "model": 15, "paint": 8,
		"mass": 690.0, "front_weight": 0.45, "wheelbase": 2.38, "wheel_radius": 0.312, "torque": 360.0, "redline": 9000.0, "top": 226.0,
		"curve": [0.54, 0.70, 0.84, 0.95, 1.0, 0.98, 0.88], "gears": [3.5, 2.45, 1.86, 1.50, 1.24, 1.04],
		"tire_grip": 1.17, "wet_loss": 0.32, "brakes": 26.0, "brake_bias": 0.58, "stability": 0.68, "cg_height": 0.33, "suspension": 1.45, "downforce": 1.30, "shift_time": 0.05,
		"half_width": 0.90, "half_length": 1.93, "tank": 34.0, "burn": 0.40, "nitro_seconds": 2.6, "cylinders": 4, "voice_pitch": 1.24},
	{"id": "auriga_nocturne", "title": "Auriga Nocturne", "style": "HYPERCAR", "class": "hyper", "maker": "Auriga", "price": 64000, "model": 16, "paint": 6,
		"mass": 1420.0, "front_weight": 0.43, "front_drive": 0.30, "wheelbase": 2.80, "wheel_radius": 0.358, "torque": 1220.0, "redline": 8800.0, "top": 324.0,
		"curve": [0.66, 0.84, 0.95, 1.0, 1.0, 0.95, 0.83], "gears": [3.5, 2.45, 1.86, 1.48, 1.20, 1.0, 0.85],
		"tire_grip": 1.13, "wet_loss": 0.21, "brakes": 26.0, "stability": 0.56, "cg_height": 0.36, "suspension": 1.35, "downforce": 1.75, "shift_time": 0.045,
		"half_width": 1.02, "half_length": 2.36, "tank": 70.0, "burn": 0.72, "cylinders": 12, "voice_pitch": 1.18},
	{"id": "veldt_kestrel", "title": "Veldt Kestrel", "style": "PERFORMANCE SUV", "class": "suv", "maker": "Veldt", "price": 26500, "model": 17, "paint": 0,
		"mass": 2060.0, "front_weight": 0.53, "front_drive": 0.45, "wheelbase": 2.86, "wheel_radius": 0.398, "torque": 1390.0, "redline": 6800.0, "top": 250.0,
		"curve": [0.86, 1.0, 1.0, 0.97, 0.91, 0.82, 0.68], "gears": [4.5, 3.0, 2.15, 1.66, 1.30, 1.04, 0.86],
		"tire_grip": 1.05, "wet_loss": 0.14, "brakes": 22.8, "stability": 0.58, "cg_height": 0.58, "suspension": 0.95, "downforce": 0.55, "shift_time": 0.08,
		"half_width": 0.99, "half_length": 2.35, "tank": 85.0, "burn": 0.58, "cylinders": 8, "voice_pitch": 0.92},
	{"id": "cinder_vesper", "title": "Cinder Vesper", "style": "WEDGE SUPERCAR", "class": "super", "maker": "Cinder", "price": 31500, "model": 18, "paint": 2,
		"mass": 1400.0, "front_weight": 0.42, "wheelbase": 2.50, "wheel_radius": 0.345, "torque": 860.0, "redline": 7800.0, "top": 282.0,
		"curve": [0.64, 0.80, 0.93, 1.0, 1.0, 0.93, 0.78], "gears": [3.4, 2.25, 1.62, 1.26, 1.0],
		"tire_grip": 1.06, "wet_loss": 0.27, "brakes": 22.4, "stability": 0.38, "cg_height": 0.38, "steer_lock": 0.58, "suspension": 1.10, "downforce": 0.80, "shift_time": 0.12,
		"half_width": 0.985, "half_length": 2.18, "tank": 85.0, "burn": 0.60, "cylinders": 12, "voice_pitch": 1.02},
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
