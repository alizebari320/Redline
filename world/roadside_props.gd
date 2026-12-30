extends RefCounted
## Everything that stands beside a road for a reason: cameras, cones, signs, the
## plant of a road gang and warning triangles. Built once per kind and shared. The
## origin is on the ground; the side drivers see is +Z.

const Panels = preload("res://car_mesh.gd")
const Cars = preload("res://cars.gd")
const ORANGE := Color("ff6a1a")
const YELLOW := Color("f4b81c")
const AMBER := Color("ffab2e")
const POLE := Color("7d868e")
const RED := Color("d3262b")
const X := Vector3.RIGHT
const Y := Vector3.UP
const Z := Vector3.BACK

static var _meshes := {}
static var _finish: ShaderMaterial


static func finish() -> ShaderMaterial:
	if _finish == null:
		_finish = Cars._material(Color.WHITE)
	return _finish


static func node(kind: String, shadow := true) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = mesh(kind)
	part.material_override = finish()
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	part.visibility_range_end = 420.0
	return part


## "limit 40" and "limit 70" are signs with that number.
static func mesh(kind: String) -> ArrayMesh:
	if not _meshes.has(kind):
		var m := Panels.new()
		match kind.get_slice(" ", 0):
			"cone": _cone(m)
			"camera": _camera(m)
			"works": _works(m)
			"limit": _limit(m, kind.get_slice(" ", 1))
			"merge": _merge(m)
			"board": _board(m)
			"barrier": _barrier(m)
			"roller": _roller(m)
			"patch": _patch(m)
			"triangle": _triangle(m, 0.42, 0.05, 0.0)
			"beacon": m.box(Vector3.ZERO, Vector3(0.2, 0.16, 0.2), AMBER, Panels.LED)
		_meshes[kind] = m.mesh()
	return _meshes[kind]


static func _disc(m: Panels, at: Vector3, radius: float, tint: Color, finish_id := Panels.MATTE) -> void:
	for i in 16:
		var a := Vector3(cos(TAU * i / 16.0), sin(TAU * i / 16.0), 0) * radius
		var b := Vector3(cos(TAU * (i + 1) / 16.0), sin(TAU * (i + 1) / 16.0), 0) * radius
		m.tri(at, at + a, at + b, Z, tint, finish_id)
		m.tri(at - Z * 0.03, at + a - Z * 0.03, at + b - Z * 0.03, -Z, POLE)


static func _cone(m: Panels) -> void:
	m.box(Vector3(0, 0.03, 0), Vector3(0.44, 0.06, 0.44), Panels.INK)
	var rings := [[0.06, 0.16, ORANGE], [0.3, 0.115, Panels.WHITE], [0.45, 0.085, ORANGE], [0.74, 0.03, ORANGE]]
	for i in 3:
		for k in 8:
			var a := Vector3(cos(TAU * k / 8.0), 0, sin(TAU * k / 8.0))
			var b := Vector3(cos(TAU * (k + 1) / 8.0), 0, sin(TAU * (k + 1) / 8.0))
			m.quad(a * rings[i][1] + Y * rings[i][0], b * rings[i][1] + Y * rings[i][0], b * rings[i + 1][1] + Y * rings[i + 1][0], a * rings[i + 1][1] + Y * rings[i + 1][0], a + b, rings[i][2])


static func _post(m: Panels, top: float) -> void:
	m.box(Vector3(0, top * 0.5, -0.06), Vector3(0.09, top, 0.09), POLE, Panels.METAL)


static func _camera(m: Panels) -> void:
	_post(m, 3.3)
	m.box(Vector3(0, 3.5, 0), Vector3(0.62, 0.95, 0.6), YELLOW)
	for i in 3:
		m.box(Vector3(-0.21 + i * 0.21, 3.02, 0.305), Vector3(0.1, 0.1, 0.02), Panels.INK)
	m.ring(Vector3(0, 3.68, 0.31), X, Y, 0.0, 0.17, Z, Panels.INK)
	m.ring(Vector3(0, 3.68, 0.32), X, Y, 0.0, 0.1, Z, Panels.GRAPHITE, Panels.METAL)
	m.box(Vector3(0, 3.32, 0.31), Vector3(0.44, 0.18, 0.02), Panels.ALLOY)


static func _triangle(m: Panels, size: float, low: float, depth: float) -> void:
	var a := Vector3(-size, low, depth)
	var b := Vector3(size, low, depth)
	var c := Vector3(0, low + size * 1.73, depth)
	m.tri(a, b, c, Z, RED)
	m.tri(a - Z * 0.03, b - Z * 0.03, c - Z * 0.03, -Z, POLE)
	var mid := (a + b + c) / 3.0
	m.tri(mid + (a - mid) * 0.66 + Z * 0.01, mid + (b - mid) * 0.66 + Z * 0.01, mid + (c - mid) * 0.66 + Z * 0.01, Z, Panels.WHITE)


## A digging figure in a red triangle.
static func _works(m: Panels) -> void:
	_post(m, 1.7)
	_triangle(m, 0.72, 1.35, 0.0)
	m.ring(Vector3(-0.06, 1.98, 0.02), X, Y, 0.0, 0.07, Z, Panels.INK)
	m.strip(Vector3(-0.09, 1.88, 0.02), Vector3(0.02, 1.7, 0.02), 0.08, Z, Panels.INK)
	m.strip(Vector3(0.02, 1.7, 0.02), Vector3(-0.1, 1.52, 0.02), 0.06, Z, Panels.INK)
	m.strip(Vector3(-0.04, 1.82, 0.02), Vector3(0.24, 1.58, 0.02), 0.04, Z, Panels.INK)
	m.tri(Vector3(0.12, 1.5, 0.02), Vector3(0.36, 1.5, 0.02), Vector3(0.25, 1.62, 0.02), Z, Panels.INK)


static func _limit(m: Panels, number: String) -> void:
	_post(m, 2.0)
	_disc(m, Vector3(0, 2.1, 0), 0.62, RED)
	_disc(m, Vector3(0, 2.1, 0.01), 0.47, Panels.WHITE)
	m.letters(number, Vector3(0, 2.1, 0.03), X, Y, 0.58, 0.42, Panels.INK, Panels.MATTE, 0.2)


## The right-hand lane ends.
static func _merge(m: Panels) -> void:
	_post(m, 1.4)
	m.box(Vector3(0, 1.9, -0.02), Vector3(1.2, 1.2, 0.03), YELLOW)
	m.strip(Vector3(-0.28, 1.45, 0.01), Vector3(-0.28, 2.2, 0.01), 0.1, Z, Panels.INK)
	m.tri(Vector3(-0.46, 2.15, 0.01), Vector3(-0.1, 2.15, 0.01), Vector3(-0.28, 2.4, 0.01), Z, Panels.INK)
	m.strip(Vector3(0.3, 1.45, 0.01), Vector3(0.3, 1.8, 0.01), 0.1, Z, Panels.INK)
	m.strip(Vector3(0.3, 1.8, 0.01), Vector3(-0.22, 2.05, 0.01), 0.1, Z, Panels.INK)


## Trailer with an arrow of lamps pointing left, into the open lane.
static func _board(m: Panels) -> void:
	m.box(Vector3(0, 0.55, 0), Vector3(1.7, 0.18, 2.2), YELLOW)
	for s: float in [-0.92, 0.92]:
		m.box(Vector3(s, 0.32, 0), Vector3(0.18, 0.64, 0.64), Panels.RUBBER)
	m.box(Vector3(0, 1.1, 0), Vector3(0.16, 1.1, 0.16), POLE, Panels.METAL)
	m.box(Vector3(0, 2.3, 0.05), Vector3(2.5, 1.5, 0.1), Panels.INK)
	for i in 7:
		m.box(Vector3(-0.9 + i * 0.3, 2.3, 0.12), Vector3(0.15, 0.15, 0.05), AMBER, Panels.LED)
	for i in range(1, 3):
		for s: float in [-1.0, 1.0]:
			m.box(Vector3(-0.9 + i * 0.26, 2.3 + s * i * 0.25, 0.12), Vector3(0.15, 0.15, 0.05), AMBER, Panels.LED)


static func _barrier(m: Panels) -> void:
	for s: float in [-1.1, 1.1]:
		m.box(Vector3(s, 0.5, 0), Vector3(0.1, 1.0, 0.5), Panels.STEEL, Panels.METAL)
	for row in 2:
		for i in 6:
			m.box(Vector3(-1.25 + i * 0.5, 0.55 + row * 0.38, 0.0), Vector3(0.5, 0.26, 0.05), RED if i % 2 == 0 else Panels.WHITE)


## Road roller, seen from behind.
static func _roller(m: Panels) -> void:
	for z: float in [-1.7, 1.7]:
		for i in 12:
			var a := Vector3(0, sin(TAU * i / 12.0), cos(TAU * i / 12.0)) * 0.62
			var b := Vector3(0, sin(TAU * (i + 1) / 12.0), cos(TAU * (i + 1) / 12.0)) * 0.62
			var at := Vector3(0, 0.62, z)
			m.quad(at + a - X * 0.85, at + a + X * 0.85, at + b + X * 0.85, at + b - X * 0.85, a + b, Panels.STEEL, Panels.METAL)
			for s: float in [-0.85, 0.85]:
				m.tri(at + X * s, at + a + X * s, at + b + X * s, X * s, Panels.GRAPHITE)
	m.box(Vector3(0, 1.25, 0), Vector3(1.5, 0.7, 3.6), YELLOW)
	m.box(Vector3(0, 0.8, 0), Vector3(1.2, 0.5, 1.6), Panels.GRAPHITE)
	for x: float in [-0.65, 0.65]:
		for z: float in [-0.6, 0.8]:
			m.box(Vector3(x, 2.1, z), Vector3(0.07, 1.1, 0.07), Panels.INK)
	m.box(Vector3(0, 2.68, 0.1), Vector3(1.55, 0.1, 1.8), YELLOW)
	m.box(Vector3(0, 1.75, 0.5), Vector3(0.55, 0.35, 0.5), Panels.INK)


## Fresh asphalt with sawn edges.
static func _patch(m: Panels) -> void:
	m.quad(Vector3(-1.5, 0, 0.5), Vector3(1.5, 0, 0.5), Vector3(1.5, 0, -0.5), Vector3(-1.5, 0, -0.5), Y, Color("0c0d10"))
