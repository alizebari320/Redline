extends RefCounted
## Vans, lorries, buses and taxis for ordinary traffic. One shared mesh per kind and
## paint, so any driver can swap vehicles out of sight without building anything.

const Kit = preload("res://world/kit.gd")
enum { CAR, TAXI, VAN, PICKUP, TRUCK, BUS, AMBULANCE, FIRE }
## Half length, half width, contact arm (half the core of the body), pulling away, top speed factor
const SIZE := {
	CAR: [2.25, 0.95, 1.3, 1.0, 1.0], TAXI: [2.3, 0.95, 1.35, 1.05, 1.0], VAN: [2.75, 1.0, 1.8, 0.8, 0.95],
	PICKUP: [2.7, 1.0, 1.7, 0.95, 1.0], TRUCK: [5.0, 1.25, 3.9, 0.5, 0.85], BUS: [5.9, 1.27, 4.8, 0.55, 0.85],
	AMBULANCE: [2.95, 1.05, 1.95, 1.1, 1.0], FIRE: [4.3, 1.25, 3.25, 0.8, 0.95],
}
const PAINTS := {
	TAXI: [Color("f2b632")], VAN: [Color("e6e8e8"), Color("3b6ea0"), Color("a33c35"), Color("4f5a63")],
	PICKUP: [Color("7c2f2b"), Color("35506b"), Color("d8d9d4"), Color("51604a")],
	TRUCK: [Color("c9d2d6"), Color("c8703a"), Color("2f6f73"), Color("8a3f4a")], BUS: [Color("d2483d"), Color("2f7d8c")],
	AMBULANCE: [Color("f0f1ec")], FIRE: [Color("b8231c")],
}
const GLASS := Color("22303d")
const TYRE := Color("1c2025")
const Z := Vector3.FORWARD # the nose points along -Z

static var _shells: Dictionary[int, ArrayMesh] = {}
static var _lamps: Dictionary[int, ArrayMesh] = {}
static var _body_paint: StandardMaterial3D
static var _glow: StandardMaterial3D


## Which vehicles suit a road. "night" thins out buses and lorries.
static func choose(random: RandomNumberGenerator, style: int, highway: bool, night: float) -> int:
	var Plan = preload("res://world/plan.gd")
	# Weights: car, taxi, van, pickup, truck, bus
	var odds := [70.0, 6.0, 9.0, 5.0, 4.0, 3.0]
	match style:
		Plan.CITY, Plan.MARKET: odds = [66.0, 12.0, 9.0, 3.0, 2.0, 6.0]
		Plan.PORT: odds = [34.0, 1.0, 16.0, 9.0, 34.0, 1.0]
		Plan.FARM: odds = [48.0, 0.0, 10.0, 26.0, 12.0, 2.0]
		Plan.DESERT: odds = [58.0, 0.0, 9.0, 22.0, 7.0, 1.0]
		Plan.AIRPORT: odds = [48.0, 22.0, 10.0, 3.0, 7.0, 9.0]
		Plan.BEACH: odds = [68.0, 8.0, 8.0, 8.0, 1.0, 5.0]
		Plan.SUBURB: odds = [72.0, 3.0, 10.0, 9.0, 2.0, 4.0]
	if highway:
		odds[4] += 10.0
	odds.append_array([1.3, 0.8]) # ambulance, fire engine: anywhere, but rarely
	odds[4] *= 1.0 - 0.4 * night
	odds[5] *= 1.0 - 0.6 * night
	var total := 0.0
	for value: float in odds:
		total += value
	var pick := random.randf() * total
	for kind in odds.size():
		pick -= odds[kind]
		if pick <= 0.0:
			return kind
	return CAR


static func shell(kind: int, paint: int) -> ArrayMesh:
	paint = posmod(paint, PAINTS[kind].size())
	var key := kind * 16 + paint
	if not _shells.has(key):
		_shells[key] = _build(kind, PAINTS[kind][paint])
	return _shells[key]


## Lamp clusters: 0 brakes, 1 left and 2 right indicators, 3 and 4 the two halves of a beacon.
static func lamp(kind: int, which: int) -> ArrayMesh:
	var key := kind * 8 + which
	if not _lamps.has(key):
		var kit := Kit.new()
		var half: float = SIZE[kind][0]
		var wide: float = SIZE[kind][1]
		var y := 0.72 if kind == CAR or kind == TAXI else 0.95
		if which == 0:
			for s: float in [-1.0, 1.0]:
				kit.box(Vector3(s * wide * 0.78, y, half + 0.03), Vector3(0.36, 0.16, 0.06), Color("ff2a1c"))
		elif which > 2:
			var s := -1.0 if which == 3 else 1.0
			var top := 2.62 if kind == AMBULANCE else 2.72
			var tint := Color("ff2418") if which == 3 else Color("4f86ff")
			for z: float in [-half + (1.1 if kind == AMBULANCE else 0.8), half - 0.25]:
				kit.box(Vector3(s * wide * 0.45, top, z), Vector3(wide * 0.62, 0.2, 0.26), tint)
			kit.box(Vector3(s * wide * 0.5, 0.78, -half - 0.05), Vector3(0.22, 0.12, 0.06), tint)
		else:
			var s := -1.0 if which == 1 else 1.0
			for z: float in [-half + 0.12, half - 0.05]:
				kit.box(Vector3(s * wide * 0.96, y - 0.02, z), Vector3(0.2, 0.15, 0.24), Color("ffa21f"))
		_lamps[key] = _mesh(kit, null)
	return _lamps[key]


static func _mesh(solid: Kit, glow: Kit) -> ArrayMesh:
	if _glow == null:
		_body_paint = StandardMaterial3D.new()
		_body_paint.vertex_color_use_as_albedo = true
		_body_paint.vertex_color_is_srgb = true
		_body_paint.roughness = 0.42
		_glow = StandardMaterial3D.new()
		_glow.vertex_color_use_as_albedo = true
		_glow.vertex_color_is_srgb = true
		_glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_glow.albedo_color = Color(2.2, 2.2, 2.2)
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, solid.take())
	mesh.surface_set_material(0, _body_paint if glow else _glow)
	if glow and not glow.empty():
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, glow.take())
		mesh.surface_set_material(1, _glow)
	return mesh


## A box with a narrower top: cabins and bonnets. z runs from nose to tail.
static func _hull(kit: Kit, z0: float, z1: float, y0: float, y1: float, w0: float, w1: float, lean0: float, lean1: float, tint: Color) -> void:
	var a := [Vector3(-w0, y0, z0), Vector3(w0, y0, z0), Vector3(w0, y0, z1), Vector3(-w0, y0, z1)]
	var b := [Vector3(-w1, y1, z0 + lean0), Vector3(w1, y1, z0 + lean0), Vector3(w1, y1, z1 - lean1), Vector3(-w1, y1, z1 - lean1)]
	kit.quad(a[1], b[1], b[0], a[0], tint)
	kit.quad(a[2], b[2], b[1], a[1], tint)
	kit.quad(a[3], b[3], b[2], a[2], tint)
	kit.quad(a[0], b[0], b[3], a[3], tint)
	kit.quad(b[3], b[0], b[1], b[2], tint)


static func _wheel(kit: Kit, x: float, z: float, r: float) -> void:
	var stand := kit.at
	kit.at = Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(x + 0.13, r, z))
	kit.drum(Vector3.ZERO, r, 0.26, TYRE, 0.0, -1.0, 12)
	kit.at = Transform3D(Basis(Vector3.BACK, -PI * 0.5), Vector3(x - 0.13, r, z))
	kit.drum(Vector3.UP * 0.005, r, 0.26, TYRE, 0.0, -1.0, 12)
	kit.at = stand
	kit.box(Vector3(x + signf(x) * 0.14, r, z), Vector3(0.02, r * 0.9, r * 0.9), Color("9aa3a9"))


static func _build(kind: int, paint: Color) -> ArrayMesh:
	var kit := Kit.new()
	var glow := Kit.new()
	var half: float = SIZE[kind][0]
	var w: float = SIZE[kind][1]
	var dark := Color("2b3138")
	match kind:
		TAXI:
			_hull(kit, -half, half, 0.32, 0.88, w, w * 0.96, 0.08, 0.04, paint)
			_hull(kit, -0.95, 1.75, 0.88, 1.44, w * 0.9, w * 0.74, 0.75, 0.55, GLASS)
			kit.box(Vector3(0, 1.45, 0.45), Vector3(w * 1.44, 0.06, 1.25), paint)
			for k in 8:
				kit.box(Vector3(-w * 0.985, 0.72, -1.4 + k * 0.4), Vector3(0.03, 0.12, 0.2), dark)
				kit.box(Vector3(w * 0.985, 0.72, -1.4 + k * 0.4), Vector3(0.03, 0.12, 0.2), dark)
			glow.box(Vector3(0, 1.58, 0.3), Vector3(0.7, 0.18, 0.26), Color("ffe9a8"))
		VAN:
			_hull(kit, -half, half, 0.38, 1.1, w, w, 0.1, 0.02, paint)
			_hull(kit, -half + 0.55, half, 1.1, 2.2, w * 0.99, w * 0.9, 0.75, 0.05, paint)
			kit.quad(Vector3(w * 0.88, 1.16, -half + 0.56), Vector3(w * 0.8, 2.0, -half + 1.18), Vector3(-w * 0.8, 2.0, -half + 1.18), Vector3(-w * 0.88, 1.16, -half + 0.56), GLASS)
			for s: float in [-1.0, 1.0]:
				kit.box(Vector3(s * w * 0.965, 1.56, -half + 1.75), Vector3(0.06, 0.6, 0.9), GLASS)
			kit.box(Vector3(0, 1.62, half - 0.02), Vector3(w * 1.4, 0.5, 0.06), GLASS)
		PICKUP:
			_hull(kit, -half, half, 0.45, 1.05, w, w, 0.08, 0.02, paint)
			_hull(kit, -1.35, 0.75, 1.05, 1.75, w * 0.92, w * 0.78, 0.6, 0.2, GLASS)
			kit.box(Vector3(0, 1.77, -0.1), Vector3(w * 1.5, 0.06, 1.1), paint)
			kit.flat(Vector3(0, 1.07, 1.75), w * 1.7, 1.75, dark)
			for s: float in [-1.0, 1.0]:
				kit.box(Vector3(s * w * 0.95, 1.18, 1.75), Vector3(0.1, 0.28, 1.9), paint)
			kit.box(Vector3(0, 1.18, half - 0.06), Vector3(w * 1.9, 0.28, 0.1), paint)
			kit.box(Vector3(-0.3, 1.25, 1.6), Vector3(0.7, 0.4, 0.8), Color("a98256"))
		TRUCK:
			kit.box(Vector3(0, 0.75, 0.4), Vector3(w * 1.5, 0.3, half * 2 - 1.0), dark)
			_hull(kit, -half, -half + 2.1, 0.5, 2.75, w, w * 0.94, 0.22, 0.0, paint)
			kit.quad(Vector3(w * 0.88, 1.6, -half + 0.08), Vector3(w * 0.84, 2.45, -half + 0.17), Vector3(-w * 0.84, 2.45, -half + 0.17), Vector3(-w * 0.88, 1.6, -half + 0.08), GLASS)
			for s: float in [-1.0, 1.0]:
				kit.box(Vector3(s * w * 0.98, 1.95, -half + 1.05), Vector3(0.06, 0.75, 0.9), GLASS)
				kit.box(Vector3(s * (w + 0.12), 2.1, -half + 0.35), Vector3(0.12, 0.5, 0.2), dark)
			kit.box(Vector3(0, 2.15, 1.25), Vector3(w * 2.0, 2.5, half * 2 - 2.6), Color("e3e6e5"), 0.0, true)
			kit.box(Vector3(0, 2.15, 1.25), Vector3(w * 2.02, 0.5, half * 2 - 2.62), paint)
		BUS:
			_hull(kit, -half, half, 0.38, 1.25, w, w, 0.06, 0.02, paint)
			_hull(kit, -half + 0.06, half - 0.02, 1.25, 2.35, w * 0.99, w * 0.96, 0.1, 0.03, GLASS)
			_hull(kit, -half + 0.16, half - 0.05, 2.35, 2.95, w * 0.98, w * 0.9, 0.05, 0.05, Color("eceeec"))
			for k in 7:
				for s: float in [-1.0, 1.0]:
					kit.box(Vector3(s * w * 0.985, 1.8, -half + 1.3 + k * 1.55), Vector3(0.05, 1.12, 0.14), paint)
			glow.box(Vector3(0, 2.56, -half + 0.2), Vector3(1.5, 0.28, 0.06), Color("ffcf6b"))
		AMBULANCE:
			_hull(kit, -half, half, 0.38, 1.1, w * 0.97, w * 0.97, 0.1, 0.02, paint)
			_hull(kit, -half + 0.5, -half + 2.2, 1.1, 2.1, w * 0.95, w * 0.86, 0.75, 0.0, paint)
			kit.quad(Vector3(w * 0.84, 1.16, -half + 0.51), Vector3(w * 0.78, 1.95, -half + 1.1), Vector3(-w * 0.78, 1.95, -half + 1.1), Vector3(-w * 0.84, 1.16, -half + 0.51), GLASS)
			_hull(kit, -half + 1.9, half, 0.6, 2.5, w, w * 0.97, 0.12, 0.03, paint)
			for s: float in [-1.0, 1.0]:
				kit.box(Vector3(s * w * 0.93, 1.52, -half + 1.5), Vector3(0.05, 0.55, 0.7), GLASS)
				kit.box(Vector3(s * w * 0.985, 1.12, 0.95), Vector3(0.07, 0.24, 3.95), Color("e2592b"))
				kit.text(Vector3(s * (w + 0.035), 1.72, 0.95), Vector3(s, 0, 0), 2.6, "AMBULANCE", Color("1f5fae"))
				kit.box(Vector3(s * w * 0.45, 1.75, half - 0.02), Vector3(0.6, 0.5, 0.05), GLASS)
			kit.box(Vector3(0, 1.12, half + 0.0), Vector3(w * 1.9, 0.24, 0.05), Color("e2592b"))
			kit.box(Vector3(0, 2.52, -half + 1.1), Vector3(w * 1.6, 0.1, 0.34), dark)
			kit.box(Vector3(0, 2.3, -half + 1.35), Vector3(w * 1.2, 0.4, 0.5), paint)
			kit.box(Vector3(0, 2.52, half - 0.25), Vector3(w * 1.6, 0.1, 0.3), dark)
		FIRE:
			_hull(kit, -half, -half + 2.3, 0.45, 2.55, w, w * 0.95, 0.18, 0.0, paint)
			kit.quad(Vector3(w * 0.9, 1.45, -half + 0.07), Vector3(w * 0.86, 2.3, -half + 0.15), Vector3(-w * 0.86, 2.3, -half + 0.15), Vector3(-w * 0.9, 1.45, -half + 0.07), GLASS)
			kit.box(Vector3(0, 1.5, 1.1), Vector3(w * 1.98, 1.9, half * 2 - 2.35), paint, 0.0, true)
			kit.box(Vector3(0, 0.98, 1.1), Vector3(w * 2.02, 0.2, half * 2 - 2.4), Color("f3f1e6"))
			for s: float in [-1.0, 1.0]:
				kit.box(Vector3(s * w * 0.985, 1.85, -half + 1.2), Vector3(0.05, 0.75, 1.3), GLASS)
				for k in 3:
					# Roller shutters over the lockers.
					kit.box(Vector3(s * w * 0.99, 1.62, -0.75 + k * 1.75), Vector3(0.06, 0.95, 1.5), Color("aeb6bb"))
				kit.box(Vector3(s * 0.42, 2.72, 0.9), Vector3(0.1, 0.12, half * 2 - 2.6), Color("cfd4d6"))
				kit.text(Vector3(s * (w + 0.03), 2.3, 1.1), Vector3(s, 0, 0), 1.5, "FIRE", Color("ffffff"))
			for k in 9:
				kit.box(Vector3(0, 2.72, -1.8 + k * 0.7), Vector3(0.8, 0.08, 0.08), Color("cfd4d6"))
			kit.box(Vector3(0, 2.6, -half + 0.8), Vector3(w * 1.6, 0.1, 0.36), dark)
			kit.box(Vector3(0, 1.6, half + 0.0), Vector3(w * 1.4, 0.9, 0.06), Color("aeb6bb"))
			for k in 6:
				kit.box(Vector3((k - 2.5) * 0.38, 0.98, half + 0.03), Vector3(0.19, 0.22, 0.04), Color("f2c230"))
	var r := 0.36 if kind in [TAXI, VAN, PICKUP] else (0.4 if kind == AMBULANCE else 0.5)
	for s: float in [-1.0, 1.0]:
		_wheel(kit, s * (w - 0.12), -half * 0.62, r)
		_wheel(kit, s * (w - 0.12), half * 0.62, r)
		if kind == TRUCK:
			_wheel(kit, s * (w - 0.12), half * 0.38, r)
		glow.box(Vector3(s * w * 0.72, 0.76, -half - 0.01), Vector3(0.36, 0.18, 0.08), Color("fff3d2"))
		kit.box(Vector3(s * w * 0.78, 0.72 if kind == TAXI else 0.95, half + 0.01), Vector3(0.38, 0.18, 0.05), Color("7d1c18"))
	kit.box(Vector3(0, 0.5, -half - 0.02), Vector3(w * 1.9, 0.16, 0.1), dark)
	kit.box(Vector3(0, 0.5, half + 0.02), Vector3(w * 1.9, 0.16, 0.1), dark)
	return _mesh(kit, glow)
