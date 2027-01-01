extends RefCounted
## Cars whose coachwork was modelled by hand and is licensed for reuse: see
## ASSET_CREDITS.md, docs/assets.json and scripts/import-cars.py. The result is the
## same as from cars.gd, with the game's own paint, lamps, glass, tyres and kits.
##
## Only the level in use is loaded. Levels 0..3 follow the graphics preset, "far"
## is the traffic version, and each of them carries farther levels of its own.

const Cars = preload("res://cars.gd")
const Panels = preload("res://car_mesh.gd")
const Trim = preload("res://car_trim.gd")
const Wheels = preload("res://vehicles/bodies/wheels.gd")
const ROOT := "res://vehicles/models/%s/%s.res"
const ATLAS := "res://vehicles/models/series.png"
const WHITE := Vector2(0.875, 0.72) # a plain white place in it

## By "model" of the catalog entry. axles, radius, track: where the wheels stand.
## size: half length, half width, waist and roof. roof: [z, height] from the foot of
## the screen to the foot of the rear window. cant: half width of the roof.
## tyre: factory tyre. plates: as in fleet.gd. aero: what stands above this
## height and behind this z is the factory wing, which a wing from the workshop replaces.
## real_wheel: the wheel of the model with its own tyre. fit: the game adds number plates.
## series: surfaces look up the shared picture ATLAS at UV2, see skin(). radii, tracks: wheel
## radius and half track of the front and the rear axle, where they differ.
const DATA := {
	0: {"id": "bmw_m4", "axles": [-1.320, 1.320], "radius": 0.340, "track": [0.731, 0.731], "tyre": 0, "real_wheel": true,
		"size": [2.32, 0.966, 0.88, 1.319], "roof": [[-0.74, 0.96], [-0.15, 1.27], [0.72, 1.31], [1.78, 0.92]], "glass": [-0.15, 0.72], "cant": 0.70,
		"eye": 1.12, "plate": "AZ-071", "plates": [[0.52, 0.0, 0.42, 1.0, 0.0], [0.45, 0.0, 0.42, -1.0, 0.0]]},
	7: {"id": "bmw_e30", "axles": [-1.220, 1.220], "radius": 0.315, "track": [0.66, 0.66], "tyre": 0, "real_wheel": true,
		"size": [2.11, 0.88, 0.84, 1.28], "roof": [[-0.93, 0.84], [-0.25, 1.25], [0.70, 1.25], [1.32, 0.88]], "glass": [-0.25, 0.70], "cant": 0.64,
		"eye": 1.05, "plate": "AZ-210", "plates": [[0.53, 0.0, 0.42, 1.0, 0.0], [0.42, 0.0, 0.42, -1.0, 0.0]]},
	12: {"id": "tesla_model3", "axles": [-1.450, 1.450], "radius": 0.360, "track": [0.88, 0.88], "tyre": 0, "real_wheel": true,
		"size": [2.50, 1.10, 0.87, 1.43], "roof": [[-1.15, 0.87], [-0.36, 1.38], [0.46, 1.43], [1.55, 1.02]], "glass": [-0.36, 0.46], "cant": 0.75,
		"eye": 1.20, "plate": "AZ-318", "plates": [[0.59, 0.0, 0.42, 1.0, 0.0], [0.46, 0.0, 0.42, -1.0, 0.0]]},
	# The series of one artist, see scripts/import-series.py.
	1: {"id": "tempest_rs", "series": true, "real_wheel": true, "axles": [-1.261, 1.261], "radius": 0.299, "radii": [0.299, 0.299], "track": [0.719, 0.737], "tracks": [0.719, 0.737], "tyre": 0,
		"size": [1.976, 0.838, 0.905, 1.35], "roof": [[-0.81, 0.905], [-0.258, 1.328], [1.249, 1.323], [1.73, 0.953]], "glass": [-0.258, 1.249], "cant": 0.568,
		"aero": [1.3, 1.295], "fit": true, "eye": 1.035, "plate": "AZ-137", "plates": [[0.746, 0.0, 0.42, 1.0, 0.0]]},
	2: {"id": "vanta_gt", "series": true, "real_wheel": true, "axles": [-1.37, 1.37], "radius": 0.322, "radii": [0.322, 0.322], "track": [0.856, 0.856], "tracks": [0.856, 0.856], "tyre": 0,
		"size": [2.619, 1.005, 0.948, 1.329], "roof": [[-0.559, 0.948], [0.017, 1.315], [1.168, 1.275], [1.747, 0.982]], "glass": [0.017, 1.168], "cant": 0.657,
		"fit": true, "eye": 1.083, "plate": "AZ-174", "plates": [[0.512, 0.0, 0.42, 1.0, 0.0]]},
	3: {"id": "mistral_x", "series": true, "real_wheel": true, "axles": [-1.359, 1.359], "radius": 0.325, "radii": [0.325, 0.325], "track": [0.763, 0.763], "tracks": [0.763, 0.763], "tyre": 0,
		"size": [2.342, 0.903, 0.947, 1.349], "roof": [[-0.889, 0.947], [-0.2, 1.312], [0.994, 1.309], [1.668, 1.02]], "glass": [-0.2, 0.994], "cant": 0.597,
		"aero": [1.06, 1.85], "fit": true, "eye": 1.085, "plate": "AZ-211", "plates": [[0.486, 0.0, 0.42, 1.0, 0.0]]},
	4: {"id": "solstice_r", "series": true, "real_wheel": true, "axles": [-1.305, 1.305], "radius": 0.32, "radii": [0.306, 0.335], "track": [0.825, 0.802], "tracks": [0.825, 0.802], "tyre": 0,
		"size": [2.304, 0.959, 0.771, 1.18], "roof": [[-0.995, 0.771], [-0.205, 1.117], [0.773, 1.148], [0.823, 0.896]], "glass": [-0.205, 0.773], "cant": 0.562,
		"fit": true, "eye": 0.986, "plate": "AZ-248", "plates": [[0.38, 0.0, 0.42, 1.0, 0.0]]},
	6: {"id": "minnow_pico", "series": true, "real_wheel": true, "axles": [-1.01, 1.01], "radius": 0.236, "radii": [0.236, 0.236], "track": [0.619, 0.619], "tracks": [0.619, 0.619], "tyre": 0,
		"size": [1.59, 0.717, 0.893, 1.324], "roof": [[-0.683, 0.893], [-0.432, 1.287], [1.078, 1.293], [1.303, 0.883]], "glass": [-0.432, 1.078], "cant": 0.491,
		"fit": true, "eye": 1.076, "plate": "AZ-322", "plates": [[0.508, 0.0, 0.42, 1.0, 0.0], [0.247, 0.0, 0.42, -1.0, 0.0]]},
	8: {"id": "brannock_maul", "series": true, "real_wheel": true, "axles": [-1.467, 1.467], "radius": 0.316, "radii": [0.316, 0.316], "track": [0.778, 0.778], "tracks": [0.778, 0.778], "tyre": 0,
		"size": [2.784, 0.969, 1.001, 1.399], "roof": [[-0.806, 1.001], [-0.269, 1.382], [1.227, 1.344], [1.622, 1.043]], "glass": [-0.269, 1.227], "cant": 0.652,
		"fit": true, "eye": 1.123, "plate": "AZ-396", "plates": [[0.563, 0.0, 0.42, 1.0, 0.0]]},
	9: {"id": "nordvik_skar", "series": true, "real_wheel": true, "axles": [-1.279, 1.279], "radius": 0.322, "radii": [0.322, 0.322], "track": [0.746, 0.746], "tracks": [0.746, 0.746], "tyre": 0,
		"size": [2.197, 0.881, 0.977, 1.38], "roof": [[-1.101, 0.977], [-0.494, 1.272], [1.496, 1.328], [1.91, 1.03]], "glass": [-0.494, 1.496], "cant": 0.583,
		"fit": true, "eye": 1.111, "plate": "AZ-433", "plates": [[0.718, 0.0, 0.42, 1.0, 0.0], [0.358, 0.0, 0.42, -1.0, 0.0]]},
	10: {"id": "terrax_bastion", "series": true, "real_wheel": true, "axles": [-1.306, 1.306], "radius": 0.389, "radii": [0.389, 0.389], "track": [0.782, 0.782], "tracks": [0.782, 0.782], "tyre": 2,
		"size": [2.412, 0.937, 1.365, 1.955], "roof": [[-0.641, 1.365], [-0.412, 1.873], [2.047, 1.942], [2.097, 1.42]], "glass": [-0.412, 2.047], "cant": 0.682,
		"fit": true, "eye": 1.516, "plate": "AZ-470", "plates": [[0.679, 0.0, 0.42, 1.0, 0.0], [0.663, 0.0, 0.42, -1.0, 0.0]]},
	11: {"id": "harrow_packhorse", "series": true, "real_wheel": true, "axles": [-1.45, 1.45], "radius": 0.349, "radii": [0.349, 0.349], "track": [0.78, 0.78], "tracks": [0.78, 0.78], "tyre": 2,
		"size": [2.599, 0.918, 1.241, 1.686], "roof": [[-0.987, 1.241], [-0.537, 1.666], [0.456, 1.686], [0.572, 1.257]], "glass": [-0.537, 0.456], "cant": 0.639,
		"fit": true, "eye": 1.401, "plate": "AZ-507", "plates": [[0.898, 0.0, 0.42, 1.0, 0.0]]},
	13: {"id": "castellan_meridian", "series": true, "real_wheel": true, "axles": [-1.294, 1.294], "radius": 0.306, "radii": [0.306, 0.306], "track": [0.719, 0.719], "tracks": [0.719, 0.719], "tyre": 0,
		"size": [2.317, 0.883, 0.942, 1.377], "roof": [[-0.844, 0.942], [-0.21, 1.335], [1.196, 1.334], [1.827, 1.032]], "glass": [-0.21, 1.196], "cant": 0.564,
		"fit": true, "eye": 1.025, "plate": "AZ-581", "plates": [[0.744, 0.0, 0.42, 1.0, 0.0], [0.346, 0.0, 0.42, -1.0, 0.0]]},
	14: {"id": "dobbin_haul", "series": true, "real_wheel": true, "axles": [-1.568, 1.568], "radius": 0.351, "radii": [0.351, 0.351], "track": [0.829, 0.829], "tracks": [0.829, 0.829], "tyre": 0,
		"size": [2.656, 0.979, 1.387, 1.929], "roof": [[-1.705, 1.387], [-1.26, 1.901], [-0.06, 0.395], [0.44, 1.387]], "glass": [-1.26, -0.06], "cant": 0.822,
		"fit": true, "eye": 1.507, "plate": "AZ-618", "plates": [[0.465, 0.0, 0.42, 1.0, 0.0], [0.42, 0.0, 0.42, -1.0, 0.0]]},
	15: {"id": "fennick_splinter", "series": true, "real_wheel": true, "axles": [-1.168, 1.168], "radius": 0.301, "radii": [0.301, 0.301], "track": [0.706, 0.706], "tracks": [0.706, 0.706], "tyre": 0,
		"size": [1.917, 0.824, 0.733, 1.091], "roof": [[-0.943, 0.733], [-0.301, 1.05], [0.574, 1.084], [0.624, 0.827]], "glass": [-0.301, 0.574], "cant": 0.509,
		"fit": true, "eye": 0.92, "plate": "AZ-655", "plates": [[0.563, 0.0, 0.42, 1.0, 0.0]]},
	16: {"id": "auriga_nocturne", "series": true, "real_wheel": true, "axles": [-1.374, 1.374], "radius": 0.346, "radii": [0.326, 0.367], "track": [0.773, 0.8], "tracks": [0.773, 0.8], "tyre": 0,
		"size": [2.353, 0.978, 0.913, 1.316], "roof": [[-1.317, 0.913], [-0.81, 0.949], [0.542, 1.311], [0.592, 1.119]], "glass": [-0.81, 0.542], "cant": 0.588,
		"aero": [1.12, 1.6], "fit": true, "eye": 1.027, "plate": "AZ-692", "plates": [[0.487, 0.0, 0.42, 1.0, 0.0]]},
	17: {"id": "veldt_kestrel", "series": true, "real_wheel": true, "axles": [-1.337, 1.337], "radius": 0.326, "radii": [0.326, 0.326], "track": [0.718, 0.718], "tracks": [0.718, 0.718], "tyre": 0,
		"size": [2.169, 0.884, 1.09, 1.52], "roof": [[-1.085, 1.09], [-0.372, 1.445], [1.736, 1.481], [2.001, 1.118]], "glass": [-0.372, 1.736], "cant": 0.588,
		"fit": true, "eye": 1.282, "plate": "AZ-729", "plates": [[0.787, 0.0, 0.42, 1.0, 0.0], [0.455, 0.0, 0.42, -1.0, 0.0]]},
	18: {"id": "cinder_vesper", "series": true, "real_wheel": true, "axles": [-1.22, 1.22], "radius": 0.304, "radii": [0.282, 0.326], "track": [0.774, 0.774], "tracks": [0.774, 0.774], "tyre": 0,
		"size": [2.131, 0.927, 0.792, 1.131], "roof": [[-0.725, 0.792], [-0.061, 1.096], [0.844, 1.13], [0.924, 0.822]], "glass": [-0.061, 0.844], "cant": 0.629,
		"aero": [0.98, 1.76], "fit": true, "eye": 0.915, "plate": "AZ-766", "plates": [[0.753, 0.0, 0.42, 1.0, 0.0]]},
}

static var _meshes := {}
static var _wheels := {}
static var _infos := {}
static var _atlas: Texture2D


static func has(model: int) -> bool:
	return DATA.has(model)


## Give a finish the picture of this car's surfaces. Cars without one stay as they are: the
## shaders ignore the picture wherever UV2 is zero, as on every part the game builds itself.
static func skin(model: int, finish: ShaderMaterial) -> void:
	if not DATA.has(model) or not DATA[model].get("series", false): return
	if _atlas == null: _atlas = load(ATLAS)
	finish.set_shader_parameter("skin", _atlas)


static func mesh(model: int, part: String) -> Mesh:
	var path := ROOT % [DATA[model].id, part]
	if not _meshes.has(path): _meshes[path] = load(path)
	return _meshes[path]


## Measurements taken from the finished body: see gauge() in scripts/import-cars.py.
static func info(model: int) -> Dictionary:
	if not _infos.has(model): _infos[model] = load(ROOT % [DATA[model].id, "info"]).get_meta("info")
	return _infos[model]


## The measurements vehicles/cockpit.gd needs, as in designs.gd.
static func design(model: int) -> Dictionary:
	var d: Dictionary = DATA[model]
	var gauge: Dictionary = info(model).gauge
	var hood: float = d.roof[0][0] + 0.05
	var out := {"id": d.id, "size": [d.size[0], d.size[1], d.axles[0], d.axles[1], d.radius], "roof": d.roof, "glass": d.glass, "cant": [[-9.0, d.cant], [9.0, d.cant]],
		"eye": d.get("eye", d.size[3] - 0.19), "hood": [hood, read(gauge.top, 0.0, hood) + 0.24], "bumper": [-d.size[0] - 0.14, 0.55]}
	return out


static func build(model: int, paint: Color, wheel: int, wing: bool, detail: bool, bare: bool, level: int) -> Node3D:
	var data: Dictionary = DATA[model]
	var step := str(clampi(level, 0, 3)) if detail else "far"
	var car := Cars.Vehicle.new()
	car.name = data.id
	car.finish = Cars._material(paint)
	skin(model, car.finish)
	var body := Cars._part(car, "Coachwork", _bare(model, "body-" + step) if bare and data.has("aero") else mesh(model, "body-" + step), null)
	body.set_surface_override_material(0, car.finish)
	car.shell = body
	if wing and not bare: Cars._part(body, "Aero", _wing(model), car.finish)
	if not detail: return car # wheels and glass are part of it
	body.set_surface_override_material(1, Cars._glazing())
	car.set_meta("level", step)
	var rim: Mesh = Cars.trim_wheel(wheel) if wheel > 0 else factory_wheel(model, step, data.tyre)
	for axle in 2:
		for side: float in [-1.0, 1.0]:
			var part := Cars._part(car, "Wheel%d" % car.wheels.size(), rim, car.finish)
			var track: float = data.tracks[axle] if data.has("tracks") else info(model).track
			var radius: float = data.radii[axle] if data.has("radii") else data.radius
			part.position = Vector3(side * track, radius, data.axles[axle])
			part.rotation.y = PI if side < 0.0 else 0.0
			part.scale = Vector3(1.0, radius, radius)
			car.wheels.append(part)
	Cars._contact(car, data.size[1], data.size[0])
	return car


## The wing older garages could order for any car.
static func _wing(model: int) -> Mesh:
	var key := "wing %d" % model
	if not _meshes.has(key):
		var kit = load("res://vehicles/bodies/kit.gd").new(model)
		kit._spoiler3()
		_meshes[key] = kit.mesh()
	return _meshes[key]


static func _bare(model: int, part: String) -> Mesh:
	var key := "bare %d %s" % [model, part]
	if _meshes.has(key): return _meshes[key]
	var from: Array = DATA[model].aero
	var painted: bool = DATA[model].get("series", false)
	var whole := mesh(model, part)
	var result := ArrayMesh.new()
	for surface in whole.get_surface_count():
		var arrays := whole.surface_get_arrays(surface)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var tags: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
		var all: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var kept := PackedInt32Array()
		for i in range(0, all.size(), 3):
			var aero := surface == 0
			for k in 3:
				var p := points[all[i + k]]
				aero = aero and p.y > from[0] and p.z > from[1] and (painted or roundi(tags[all[i + k]].x) != Panels.COAT)
			if not aero: kept.append_array([all[i], all[i + 1], all[i + 2]])
		arrays[Mesh.ARRAY_INDEX] = kept
		result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_meshes[key] = result
	return result


## The wheel of the model. Another choice of tyre brings a rim of the game's own.
static func factory_wheel(model: int, step: String, tyre: int) -> Mesh:
	if tyre == DATA[model].tyre: return mesh(model, "wheel-" + step)
	if not _wheels.has(tyre): _wheels[tyre] = Wheels.new().wheel(0, 1, tyre)
	return _wheels[tyre]


# --- For body kits: the body as a height field, read like the curves of coach.gd ---

## Value of one of the four maps, between its cells.
static func read(map: Dictionary, u: float, v: float) -> float:
	var nu := int(map.size[0])
	var nv := int(map.size[1])
	var a := clampf((u - map.u[0]) / (map.u[1] - map.u[0]) * nu - 0.5, 0.0, nu - 1.001)
	var b := clampf((v - map.v[0]) / (map.v[1] - map.v[0]) * nv - 0.5, 0.0, nv - 1.001)
	var i := int(a)
	var j := int(b)
	var data: PackedFloat32Array = map.data
	return lerpf(lerpf(data[i * nv + j], data[i * nv + j + 1], b - j), lerpf(data[(i + 1) * nv + j], data[(i + 1) * nv + j + 1], b - j), a - i)
