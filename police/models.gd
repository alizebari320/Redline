extends RefCounted
## Bodies of the police fleet and its equipment. Patrol cars reuse the coachwork
## from cars.gd; the armoured truck, helicopter and road equipment are built here.
## Each mesh is made once and shared.

const Cars = preload("res://cars.gd")
const Panels = preload("res://car_mesh.gd")
const X := Vector3.RIGHT
const Y := Vector3.UP
const Z := Vector3.BACK
const NAVY := Color("16233c")
const PALE := Color("c3ccd6")
const SLATE := Color("2b3440")

static var _meshes := {}


## A drivable unit: a cars.gd vehicle, so lamps and strobes work the same way.
static func build(type: String) -> Node3D:
	if type == "unmarked":
		var plain: Node3D = Cars.build(2, Color("1a1d24"), 0, false, false)
		plain.police = true
		_attach(plain, "Strobes", _mesh("strobes"), plain.finish)
		return plain
	var car: Node3D = Cars.build(5, PALE, 0, false, false)
	if type == "interceptor":
		car.finish.set_shader_parameter("paint", PALE)
	elif type == "heavy":
		car.name = "Heavy"
		car.shell.mesh = _mesh("heavy")
		car.shell.set_surface_override_material(0, car.finish)
		car.finish.set_shader_parameter("paint", SLATE)
	return car


static func animate(model: Node3D, braking: bool, lamps: bool, siren: float) -> void:
	Cars.animate(model, 0.0, 0.0, braking, lamps, siren, false)


static func _attach(parent: Node3D, label: String, mesh: Mesh, material: Material) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.name = label
	part.mesh = mesh
	part.material_override = material
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(part)
	return part


static func _mesh(key: String) -> ArrayMesh:
	if not _meshes.has(key):
		var panels := Panels.new()
		match key:
			"strobes": _strobes(panels)
			"heavy": _heavy(panels)
			"fuselage": _fuselage(panels)
			"rotor": _rotor(panels)
			"tail_rotor": _tail_rotor(panels)
			"spikes": _spikes(panels)
			"flares": _flares(panels)
			"carport": _carport(panels)
		_meshes[key] = panels.mesh()
	return _meshes[key]


static func _strobes(m: Panels) -> void:
	for s: float in [-1.0, 1.0]:
		var tag := Panels.BLUE if s < 0.0 else Panels.RED
		var tint := Color("227aff") if s < 0.0 else Color("ff3b30")
		m.box(Vector3(s * 0.30, 0.52, -2.33), Vector3(0.22, 0.07, 0.05), tint, tag)
		m.box(Vector3(s * 0.34, 1.17, -0.34), Vector3(0.26, 0.05, 0.05), tint, tag)
		m.box(Vector3(s * 0.34, 1.10, 1.30), Vector3(0.26, 0.05, 0.05), tint, tag)


## Side profile from (z, y) points, given clockwise seen from the right, with its own half width per point.
static func _extrude(m: Panels, profile: Array, tint: Color, finish: int) -> void:
	var middle := Vector3.ZERO
	for p: Vector3 in profile:
		middle += Vector3(0, p.y, p.x) / profile.size()
	for i in profile.size():
		var a: Vector3 = profile[i]
		var b: Vector3 = profile[(i + 1) % profile.size()]
		var la := Vector3(-a.z, a.y, a.x)
		var ra := Vector3(a.z, a.y, a.x)
		var lb := Vector3(-b.z, b.y, b.x)
		var rb := Vector3(b.z, b.y, b.x)
		m.quad(la, ra, rb, lb, Vector3(0, (a.y + b.y) * 0.5, (a.x + b.x) * 0.5) - middle, tint, finish)
		for s: float in [-1.0, 1.0]:
			var hub := Vector3(s * (a.z + b.z) * 0.5, middle.y, middle.z)
			m.tri(hub, Vector3(s * a.z, a.y, a.x), Vector3(s * b.z, b.y, b.x), X * s, tint, finish)


static func _heavy(m: Panels) -> void:
	# Points are (z, y, half width): hull first, then the armoured cabin on top.
	_extrude(m, [Vector3(-2.62, 0.50, 1.02), Vector3(-2.66, 1.08, 1.04), Vector3(-2.40, 1.26, 1.08), Vector3(-1.18, 1.42, 1.13),
		Vector3(2.50, 1.42, 1.13), Vector3(2.62, 0.62, 1.10), Vector3(1.2, 0.46, 1.08), Vector3(-1.2, 0.46, 1.08)], Color.WHITE, Panels.COAT)
	_extrude(m, [Vector3(-1.22, 1.40, 1.10), Vector3(-0.56, 2.24, 0.94), Vector3(-0.30, 2.32, 0.92), Vector3(2.20, 2.32, 0.92),
		Vector3(2.52, 1.40, 1.10)], Color.WHITE, Panels.COAT)
	var glass := Color("9fb4c9")
	# Split windscreen and narrow side slots.
	for s: float in [-1.0, 1.0]:
		m.quad(Vector3(s * 0.05, 1.52, -1.145), Vector3(s * 0.95, 1.52, -1.145), Vector3(s * 0.84, 2.13, -0.665), Vector3(s * 0.05, 2.13, -0.665), Vector3(0, 0.6, -1), glass, Panels.GLASS)
		for z: float in [-0.42, 0.52, 1.42]:
			m.quad(Vector3(s * 1.085, 1.58, z - 0.36), Vector3(s * 1.085, 1.58, z + 0.40), Vector3(s * 0.985, 2.10, z + 0.36), Vector3(s * 0.985, 2.10, z - 0.18), X * s, glass, Panels.GLASS)
		# White band with lettering on the flanks.
		var q := Vector3(s * 1.137, 1.17, 0.42)
		m.quad(q - Z * 1.02 - Y * 0.17, q + Z * 1.02 - Y * 0.17, q + Z * 1.02 + Y * 0.17, q - Z * 1.02 + Y * 0.17, X * s, Color("e8edf2"))
		m.letters("POLICE", q + X * s * 0.008, -Z * s, Y, 1.5, 0.21, Color("102343"), Panels.MATTE, 0.23)
		m.box(Vector3(s * 1.15, 0.52, 0.0), Vector3(0.16, 0.10, 2.0), Panels.CARBON)
		for z: float in [-1.68, 1.68]:
			var hub := Vector3(s * 1.09, 0.47, z)
			m.ring(hub + X * s * 0.012, Y, Z, 0.0, 0.62, X * s, Panels.INK, Panels.MATTE, 14)
			m.ring(hub + X * s * 0.06, Y, Z, 0.0, 0.47, X * s, Panels.RUBBER, Panels.MATTE, 14)
			m.ring(hub + X * s * 0.06, Y, Z, 0.47, 0.47, Vector3.ZERO, Panels.RUBBER, Panels.MATTE, 14, -X * s * 0.34)
			m.ring(hub + X * s * 0.068, Y, Z, 0.0, 0.26, X * s, Panels.STEEL, Panels.METAL, 10)
		m.box(Vector3(s * 0.74, 0.98, -2.68), Vector3(0.34, 0.16, 0.07), Panels.ICE, Panels.HEAD)
		m.box(Vector3(s * 0.90, 1.16, 2.575), Vector3(0.20, 0.30, 0.06), Color("ff3325"), Panels.TAIL)
		var tag := Panels.BLUE if s < 0.0 else Panels.RED
		var tint := Color("227aff") if s < 0.0 else Color("ff3b30")
		m.box(Vector3(s * 0.42, 2.42, -0.10), Vector3(0.62, 0.13, 0.26), tint, tag)
		m.box(Vector3(s * 0.62, 2.38, 2.10), Vector3(0.28, 0.10, 0.12), tint, tag)
		m.box(Vector3(s * 0.46, 0.94, -2.79), Vector3(0.09, 0.86, 0.12), Panels.INK)
	for y: float in [0.60, 0.94, 1.28]:
		m.box(Vector3(0, y, -2.82), Vector3(1.62, 0.09, 0.09), Panels.INK)
	m.box(Vector3(0, 0.62, -2.72), Vector3(2.08, 0.26, 0.16), Panels.GRAPHITE)
	m.box(Vector3(0, 2.38, -0.10), Vector3(0.18, 0.12, 0.24), Panels.GRAPHITE)
	m.box(Vector3(0, 2.37, 1.15), Vector3(1.0, 0.08, 1.1), Panels.GRAPHITE)
	m.quad(Vector3(-0.72, 1.55, 2.475), Vector3(0.72, 1.55, 2.475), Vector3(0.66, 2.05, 2.30), Vector3(-0.66, 2.05, 2.30), Z, glass, Panels.GLASS)


static func _fuselage(m: Panels) -> void:
	# Stations along the hull: z, radius x, radius y, centre y.
	var hull := [[-2.45, 0.05, 0.05, -0.18], [-2.2, 0.44, 0.40, -0.14], [-1.5, 0.80, 0.72, 0.0], [-0.5, 0.92, 0.86, 0.08],
		[0.7, 0.90, 0.84, 0.12], [1.7, 0.52, 0.52, 0.26], [2.5, 0.23, 0.23, 0.36], [5.7, 0.12, 0.13, 0.50]]
	var sides := 12
	for i in hull.size() - 1:
		for k in sides:
			var t := TAU * k / sides
			var u := TAU * (k + 1) / sides
			var ring := []
			for pair in [[hull[i], t], [hull[i], u], [hull[i + 1], u], [hull[i + 1], t]]:
				var h: Array = pair[0]
				ring.append(Vector3(cos(pair[1]) * h[1], h[3] + sin(pair[1]) * h[2], h[0]))
			var mid := (t + u) * 0.5
			var out := Vector3(cos(mid), sin(mid), 0.0)
			var glazed: bool = i < 3 and sin(mid) > -0.15 and not (i == 2 and absf(cos(mid)) < 0.3)
			m.quad(ring[0], ring[1], ring[2], ring[3], out + Z * (-0.8 if i < 2 else 0.0), Color("8fa9c4") if glazed else Color.WHITE, Panels.GLASS if glazed else Panels.COAT)
	m.box(Vector3(0, 1.06, 0.25), Vector3(0.62, 0.36, 1.7), Panels.GRAPHITE)
	m.box(Vector3(0, 1.40, 0.10), Vector3(0.12, 0.5, 0.12), Panels.STEEL, Panels.METAL)
	m.quad(Vector3(0.02, 0.40, 5.1), Vector3(0.02, 1.62, 5.72), Vector3(0.02, 1.62, 6.15), Vector3(0.02, 0.40, 5.8), X, Color.WHITE, Panels.COAT)
	m.box(Vector3(0, 0.48, 4.7), Vector3(1.7, 0.05, 0.42), Color.WHITE, Panels.COAT)
	for s: float in [-1.0, 1.0]:
		m.box(Vector3(s * 0.94, -1.16, -0.15), Vector3(0.09, 0.09, 3.3), Panels.STEEL, Panels.METAL)
		for z: float in [-0.95, 0.65]:
			m.strip(Vector3(s * 0.55, -0.55, z), Vector3(s * 0.94, -1.14, z), 0.09, Z, Panels.STEEL, Panels.METAL)
		m.letters("POLICE", Vector3(s * 0.245, 0.37, 3.45), -Z * s, Y, 1.5, 0.24, Color("eef3f8"), Panels.LED, 0.2)
		m.box(Vector3(s * 0.93, -0.40, 0.2), Vector3(0.07, 0.10, 0.18), Color("227aff") if s < 0.0 else Color("ff3b30"), Panels.BLUE if s < 0.0 else Panels.RED)
	m.box(Vector3(0, 1.66, 5.95), Vector3(0.10, 0.10, 0.12), Color("ff5040"), Panels.LED)
	m.box(Vector3(0, -0.92, -1.25), Vector3(0.34, 0.30, 0.34), Panels.GRAPHITE)
	m.box(Vector3(0, -1.08, -1.25), Vector3(0.24, 0.05, 0.24), Color("f4f8ff"), Panels.LED)


static func _rotor(m: Panels) -> void:
	for i in 4:
		var way := Basis(Y, i * PI * 0.5)
		m.box(way * Vector3(0, 0, -2.6), Vector3(0.26, 0.035, 4.6), Panels.CARBON, Panels.MATTE, way)
	m.box(Vector3.ZERO, Vector3(0.36, 0.14, 0.36), Panels.STEEL, Panels.METAL)


static func _tail_rotor(m: Panels) -> void:
	for i in 2:
		m.box(Vector3.ZERO, Vector3(0.03, 1.5, 0.13), Panels.CARBON, Panels.MATTE, Basis(X, i * PI * 0.5))


## Six metres of spikes across the X axis.
static func _spikes(m: Panels) -> void:
	m.box(Vector3(0, 0.03, 0), Vector3(6.0, 0.05, 0.42), Panels.INK)
	for i in 30:
		for row: float in [-0.11, 0.11]:
			var p := Vector3(-2.9 + i * 0.2, 0.05, row)
			for w: Vector3 in [X, -X, Z, -Z]:
				var side := Vector3(w.z, 0, w.x) * 0.045
				m.tri(p + w * 0.045 - side, p + w * 0.045 + side, p + Y * 0.17, w, Panels.STEEL, Panels.METAL)
	for s: float in [-1.0, 1.0]:
		m.box(Vector3(s * 3.12, 0.12, 0), Vector3(0.24, 0.22, 0.46), Color("ff8a1f"), Panels.LED)
	for i in 6:
		m.box(Vector3(-2.5 + i, 0.062, 0.24), Vector3(0.5, 0.02, 0.07), Color("ffb02e"), Panels.LED)


## A row of burning flares that warns of a closure well before the cars.
static func _flares(m: Panels) -> void:
	for i in 5:
		var p := Vector3(-2.6 + i * 1.3, 0.07, 0.35 * (i % 2))
		m.box(p, Vector3(0.42, 0.09, 0.09), Color("a5281c"))
		m.box(p + X * 0.27, Vector3(0.16, 0.16, 0.16), Color("ff4a26"), Panels.LED)


## Covered bay over the kerb lane, open at both ends. The street runs along Z
## and the kerb is on the right; the origin is the middle of the lane.
static func _carport(m: Panels) -> void:
	m.box(Vector3(0.7, 4.75, 0), Vector3(8.0, 0.22, 15.0), Color("38475c"))
	m.box(Vector3(0.7, 4.60, 0), Vector3(7.6, 0.08, 14.4), Color("20293a"))
	for z: float in [-6.6, -2.2, 2.2, 6.6]:
		m.box(Vector3(4.35, 2.35, z), Vector3(0.30, 4.7, 0.30), Panels.STEEL)
		m.box(Vector3(0.7, 4.50, z), Vector3(7.4, 0.26, 0.20), Panels.STEEL)
		m.box(Vector3(0.2, 4.53, z), Vector3(2.6, 0.05, 0.24), Color("bfe9ff"), Panels.LED)
	m.box(Vector3(4.50, 2.2, 0), Vector3(0.10, 4.2, 13.4), Color("4b5d74"))
	for s: float in [-1.0, 1.0]:
		m.box(Vector3(0.7, 5.10, s * 7.45), Vector3(3.4, 0.62, 0.12), Color("122036"))
		m.letters("COVER", Vector3(0.7, 5.10, s * 7.53), X * s, Y, 2.4, 0.36, Color("8ff6e2"), Panels.LED, 0.2)
