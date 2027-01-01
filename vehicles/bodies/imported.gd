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

## By "model" of the catalog entry. axles, radius, track: where the wheels stand.
## size: half length, half width, waist and roof. roof: [z, height] from the foot of
## the screen to the foot of the rear window. cant: half width of the roof.
## tyre: factory tyre. plates: as in fleet.gd. aero: trim above this height and behind
## this z is the factory wing, which a wing from the workshop replaces.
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
	4: {"id": "solstice_r", "axles": [-1.385, 1.390], "radius": 0.362, "track": [0.845, 0.845], "tyre": 0,
		"size": [2.18, 1.01, 0.88, 1.21], "roof": [[-1.60, 0.72], [-0.30, 1.19], [0.25, 1.20], [1.00, 1.11]], "glass": [-0.30, 0.30], "cant": 0.52,
		"aero": [1.02, 1.10], "plate": "AZ-014", "plates": [[0.56, 0.0, 0.42, 1.0, 0.0]], "script": ["SOLSTICE", 0.80, 0.56, 0.045], "pipes": [[0.11, 0.33, 0.045, 0.02]]},
	10: {"id": "terrax_bastion", "axles": [-1.390, 1.390], "radius": 0.438, "track": [0.845, 0.845], "tyre": 2,
		"size": [2.08, 0.92, 1.18, 1.69], "roof": [[-1.02, 1.28], [-0.30, 1.67], [0.40, 1.66], [1.60, 1.48]], "glass": [-0.28, 0.45], "cant": 0.58,
		"plate": "AZ-418", "plates": [[0.96, 0.0, 0.42, 1.0, 0.02]], "script": ["TERRAX", 1.12, 0.62, 0.07], "pipes": [[0.52, 0.62, 0.04, 0.04]]},
	16: {"id": "auriga_nocturne", "axles": [-1.475, 1.455], "radius": 0.378, "track": [0.84, 0.84], "tyre": 1,
		"size": [2.34, 0.985, 0.84, 1.09], "roof": [[-1.30, 0.70], [-0.30, 1.09], [0.20, 1.06], [0.55, 1.02]], "glass": [-0.28, 0.25], "cant": 0.34,
		"plate": "AZ-900", "plates": [[0.62, 0.0, 0.40, 1.0, 0.0]], "pipes": [[0.10, 0.44, 0.05, 0.02]]},
}

static var _meshes := {}
static var _wheels := {}
static var _infos := {}


static func has(model: int) -> bool:
	return DATA.has(model)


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
			var track: float = info(model).track if data.get("real_wheel", false) else data.track[axle]
			part.position = Vector3(side * track, data.radius, data.axles[axle])
			part.rotation.y = PI if side < 0.0 else 0.0
			part.scale = Vector3(1.0, data.radius, data.radius)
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
				aero = aero and p.y > from[0] and p.z > from[1] and roundi(tags[all[i + k]].x) != Panels.COAT
			if not aero: kept.append_array([all[i], all[i + 1], all[i + 2]])
		arrays[Mesh.ARRAY_INDEX] = kept
		result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_meshes[key] = result
	return result


## The modelled rim inside one of the game's tyres, so every tyre choice fits it.
static func factory_wheel(model: int, step: String, tyre: int) -> Mesh:
	var key := "%d %s %d" % [model, step, tyre]
	if _wheels.has(key): return _wheels[key]
	if DATA[model].get("real_wheel", false):
		if tyre == DATA[model].tyre: return mesh(model, "wheel-" + step)
		return Wheels.new().wheel(0, 1, tyre)
	var maker := Wheels.new()
	maker.round_steps = [18, 24, 36, 48][int(step)]
	var reach: float = info(model).rim
	maker._tyre(reach, tyre)
	maker.ring(Panels.X * -0.06, Panels.Y, Panels.Z, 0.0, reach, Panels.X, Panels.INK, Panels.MATTE, 16)
	var rim := mesh(model, "wheel-" + step).surface_get_arrays(0)
	var base := maker.points.size()
	maker.points.append_array(rim[Mesh.ARRAY_VERTEX])
	maker.normals.append_array(rim[Mesh.ARRAY_NORMAL])
	maker.colors.append_array(rim[Mesh.ARRAY_COLOR])
	maker.tags.append_array(rim[Mesh.ARRAY_TEX_UV])
	for index: int in rim[Mesh.ARRAY_INDEX]: maker.indices.append(base + index)
	_wheels[key] = maker.mesh()
	return _wheels[key]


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
