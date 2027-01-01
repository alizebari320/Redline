extends "res://car_mesh.gd"
## Wheel designs. Local X is the axle, facing out along +X; the radius is 1 and
## the car scales it. Metal carries the rim zone so its colour is a uniform.

const RIMS = 3.0
const NIGHT = Color("0a0d14")
## name, kind, spokes, and the numbers each kind needs. Append only: saves use the index.
const DESIGNS = [
	{"name": "Split five", "kind": "fork", "count": 5, "wide": 0.075, "fork": 0.27, "tint": Color("c5cbd0")},
	{"name": "Forged seven", "kind": "spoke", "count": 7, "wide": 0.075, "tint": Color("d5a469")},
	{"name": "Slipstream ten", "kind": "blade", "count": 10, "wide": 0.055, "twist": 0.24, "tint": Color("495567")},
	{"name": "Twin six", "kind": "fork", "count": 6, "wide": 0.062, "fork": 0.34, "tint": Color("e4ecf2")},
	{"name": "Steelie", "kind": "disc", "count": 8, "hole": 0.075, "tint": Color("b7bfc7")},
	{"name": "Laced wire", "kind": "wire", "count": 24, "wide": 0.012, "tint": Color("dfe6ec")},
	{"name": "Drag five", "kind": "spoke", "count": 5, "wide": 0.125, "tint": Color("b9c1c9"), "deep": 0.05},
	{"name": "Stage eight", "kind": "spoke", "count": 8, "wide": 0.058, "tint": Color("f2f3ee")},
	{"name": "Beadlock", "kind": "disc", "count": 6, "hole": 0.115, "tint": Color("3a414c"), "bolts": 16},
	{"name": "Aero shutter", "kind": "shutter", "count": 5, "tint": Color("8e9aa6")},
	{"name": "Cathedral twenty", "kind": "spoke", "count": 20, "wide": 0.020, "tint": Color("dfe6ec")},
	{"name": "Crossweave", "kind": "mesh", "count": 12, "wide": 0.024, "tint": Color("c8973a")},
	{"name": "Ventus turbine", "kind": "blade", "count": 14, "wide": 0.040, "twist": -0.34, "tint": Color("59626e")},
	{"name": "Star shield", "kind": "star", "count": 5, "wide": 0.17, "tint": Color("cfd6dc")},
]
const TYRES = ["Street", "Semi-slick", "All-terrain", "Whitewall"]
## Rim radius as a share of the tyre's.
const SIZES = [0.67, 0.755, 0.81, 0.855]

var zone := 0.0
var round_steps := 30 # facets around the tyre


func _vertex(p: Vector3, n: Vector3, c: Color, finish: int) -> void:
	points.append(p)
	normals.append(n)
	colors.append(c)
	tags.append(Vector2(finish, zone))


func wheel(index: int, size: int, tyre: int) -> ArrayMesh:
	var d: Dictionary = DESIGNS[clampi(index, 0, DESIGNS.size() - 1)]
	var rim: float = SIZES[clampi(size, 0, SIZES.size() - 1)]
	_tyre(rim, clampi(tyre, 0, TYRES.size() - 1))
	var dark := NIGHT
	ring(X * 0.070, Y, Z, 0.0, rim, X, dark, MATTE, 24)
	ring(X * 0.072, Y, Z, 0.24, rim * 0.80, X, STEEL, METAL, 24)
	ring(X * 0.073, Y, Z, 0.24, rim * 0.46, X, GRAPHITE, METAL, 20)
	for j in 14:
		var u := _spin(j * TAU / 14.0)
		quad(X * 0.0745 + u[0] * rim * 0.66, X * 0.0745 + u[0] * rim * 0.69 + u[1] * 0.014, X * 0.0745 + u[0] * rim * 0.72, X * 0.0745 + u[0] * rim * 0.69 - u[1] * 0.014, X, CARBON)
	var tint: Color = d.tint
	zone = RIMS
	# Barrel and lip
	ring(X * 0.070, Y, Z, rim * 0.93, rim * 0.965, X * 0.34 - Y * 0.0, tint.darkened(0.45), METAL, 28, X * 0.066)
	ring(X * 0.137, Y, Z, rim * 0.915, rim, X, tint, METAL, 28)
	ring(X * 0.1385, Y, Z, rim * 0.975, rim, X, tint.lightened(0.35), METAL, 28)
	call("_" + d.kind, d, rim, tint)
	if d.has("bolts"):
		for j in int(d.bolts):
			var u := _spin((j + 0.5) * TAU / d.bolts)
			ring(X * 0.142 + u[0] * rim * 0.955, Y, Z, 0.0, 0.016, X, STEEL, METAL, 6)
	ring(X * 0.128, Y, Z, 0.0, 0.17, X, tint, METAL, 14)
	zone = 0.0
	ring(X * 0.131, Y, Z, 0.0, 0.085, X, CARBON, MATTE, 14)
	for j in 5:
		var u := _spin(j * TAU / 5.0)
		ring(u[0] * 0.126 + X * 0.131, Y, Z, 0.0, 0.021, X, INK, MATTE, 6)
	return mesh()


static func _spin(t: float) -> Array:
	var r := Y * cos(t) + Z * sin(t)
	return [r, X.cross(r)]


func _tyre(rim: float, kind: int) -> void:
	var n := round_steps
	var bulge := 0.128 if kind != 2 else 0.140
	var tread := 0.103 if kind != 1 else 0.112
	ring(-X * 0.120, Y, Z, 0.0, 0.93, -X, RUBBER, MATTE, 20)
	ring(-X * 0.120, Y, Z, 0.93, 0.997, -X * 0.55, RUBBER, MATTE, n, X * 0.020)
	ring(-X * tread, Y, Z, 0.997, 0.997, Vector3.ZERO, RUBBER, MATTE, n, X * tread * 2.0)
	ring(X * tread, Y, Z, 0.997, 0.94, X * 0.7, RUBBER, MATTE, n, X * (tread - bulge))
	ring(X * bulge, Y, Z, 0.94, rim + 0.02, X * 2.0, CARBON, MATTE, n, X * 0.004)
	ring(X * 0.133, Y, Z, rim, rim + 0.022, X, RUBBER, MATTE, n)
	if kind == 3:
		ring(X * (bulge + 0.003), Y, Z, lerpf(rim, 0.94, 0.30), lerpf(rim, 0.94, 0.72), X, Color("dedcd2"), MATTE, n)
	if kind == 1:
		ring(X * (bulge + 0.003), Y, Z, lerpf(rim, 0.94, 0.5), lerpf(rim, 0.94, 0.62), X, Color("d9b23c"), MATTE, n)
	var blocks: int = [32, 0, 22, 28][kind]
	for j in blocks:
		var u := _spin(j * TAU / blocks)
		var p: Vector3 = u[0] * (1.0 if kind != 2 else 1.0)
		if kind == 2:
			# Chunky shoulder lugs
			for side in [-1.0, 1.0]:
				box(p * 1.004 + X * side * 0.092 + u[1] * side * 0.05, Vector3(0.075, 0.032, 0.13), INK, MATTE, Basis(X, u[0], u[1]))
			box(p * 1.002 + u[1] * 0.10, Vector3(0.07, 0.022, 0.10), INK, MATTE, Basis(X, u[0], u[1]))
		else:
			for side in [-1.0, 1.0]:
				var q: Vector3 = p + X * side * 0.100 + u[1] * 0.055
				quad(p - u[1] * 0.011, p + u[1] * 0.011, q + u[1] * 0.010, q - u[1] * 0.010, u[0], INK)
	if kind == 1:
		for side in [-0.05, 0.05]:
			ring(X * side, Y, Z, 0.999, 0.999, Vector3.ZERO, INK, MATTE, n, X * 0.014)


## A tapered beam from the hub to the rim with visible flanks.
func _beam(a: Vector3, b: Vector3, u: Vector3, wa: float, wb: float, deep: float, tint: Color) -> void:
	quad(a - u * wa, a + u * wa, b + u * wb, b - u * wb, X, tint, METAL)
	for s in [-1.0, 1.0]:
		quad(a + u * wa * s, a + u * wa * s - X * deep, b + u * wb * s - X * deep, b + u * wb * s, u * s, tint.darkened(0.5), METAL)


func _spoke(d: Dictionary, rim: float, tint: Color) -> void:
	var deep: float = d.get("deep", 0.0)
	for j in d.count:
		var u := _spin(j * TAU / d.count)
		_beam(u[0] * 0.14 + X * (0.120 - deep), u[0] * rim * 0.95 + X * 0.136, u[1], d.wide, d.wide * 0.72, 0.034, tint)


func _fork(d: Dictionary, rim: float, tint: Color) -> void:
	for j in d.count:
		var u := _spin(j * TAU / d.count)
		var knee: Vector3 = u[0] * rim * 0.50 + X * 0.131
		_beam(u[0] * 0.14 + X * 0.120, knee, u[1], d.wide, d.wide * 0.8, 0.026, tint)
		for s in [-1.0, 1.0]:
			var bend: float = s * d.fork
			var tip: Vector3 = (u[0] * cos(bend) + u[1] * sin(bend)) * rim * 0.95 + X * 0.137
			_beam(knee - u[0] * 0.02 + u[1] * s * 0.024, tip, u[1], 0.040, 0.040, 0.030, tint)


func _blade(d: Dictionary, rim: float, tint: Color) -> void:
	for j in d.count:
		var u := _spin(j * TAU / d.count)
		var twist: float = d.twist
		var a: Vector3 = u[0] * 0.14 + X * 0.118
		var m: Vector3 = (u[0] * cos(twist * 0.35) + u[1] * sin(twist * 0.35)) * rim * 0.55 + X * 0.133
		var b: Vector3 = (u[0] * cos(twist) + u[1] * sin(twist)) * rim * 0.95 + X * 0.136
		_beam(a, m, u[1], d.wide, d.wide * 0.9, 0.026, tint)
		_beam(m, b, u[1], d.wide * 0.9, d.wide * 1.1, 0.026, tint)


func _wire(d: Dictionary, rim: float, tint: Color) -> void:
	for j in d.count:
		var a := _spin(j * TAU / d.count)
		var b := _spin((j + (1.6 if j % 2 == 0 else -1.6)) * TAU / d.count)
		strip(a[0] * 0.13 + X * (0.128 if j % 2 == 0 else 0.100), b[0] * rim * 0.95 + X * 0.120, d.wide * 1.6, X, tint, METAL)
	ring(X * 0.150, Y, Z, 0.0, 0.055, X, tint, METAL, 10)
	for j in 3:
		var u := _spin(j * TAU / 3.0)
		box(X * 0.148 + u[0] * 0.075, Vector3(0.016, 0.11, 0.045), tint, METAL, Basis(X, u[0], u[1]))


func _disc(d: Dictionary, rim: float, tint: Color) -> void:
	ring(X * 0.112, Y, Z, 0.15, rim * 0.93, X, tint, METAL, 24)
	ring(X * 0.112, Y, Z, 0.30, 0.36, X, tint.lightened(0.2), METAL, 24, X * 0.012)
	zone = 0.0
	for j in d.count:
		var u := _spin(j * TAU / d.count)
		ring(X * 0.1135 + u[0] * rim * 0.72, u[0], u[1], 0.0, d.hole, X, NIGHT, MATTE, 10)
	zone = RIMS
	for j in d.count:
		var u := _spin(j * TAU / d.count)
		ring(X * 0.1145 + u[0] * rim * 0.72, u[0], u[1], d.hole, d.hole * 1.18, X, tint.darkened(0.25), METAL, 10)


func _shutter(d: Dictionary, rim: float, tint: Color) -> void:
	# A nearly closed cover: five curved shutters with narrow gaps.
	for j in d.count:
		for k in 5:
			var a := _spin((j + 0.04 + k * 0.17) * TAU / d.count)
			var b := _spin((j + 0.04 + (k + 1) * 0.17) * TAU / d.count)
			var la := X * (0.120 + k * 0.004)
			var lb := X * (0.120 + (k + 1) * 0.004)
			var swirl := 0.35
			var a2 := _spin((j + 0.04 + k * 0.17 + swirl) * TAU / d.count)
			var b2 := _spin((j + 0.04 + (k + 1) * 0.17 + swirl) * TAU / d.count)
			quad(a[0] * 0.15 + la, b[0] * 0.15 + lb, b2[0] * rim * 0.93 + lb, a2[0] * rim * 0.93 + la, X, tint, METAL)
	ring(X * 0.1385, Y, Z, rim * 0.90, rim * 0.93, X, tint.lightened(0.3), METAL, 24)


func _mesh(d: Dictionary, rim: float, tint: Color) -> void:
	for j in d.count:
		for s in [-1.0, 1.0]:
			var a := _spin(j * TAU / d.count)
			var b := _spin((j + s * 1.15) * TAU / d.count)
			var n: Vector3 = X.cross((b[0] * rim - a[0] * 0.14).normalized())
			_beam(a[0] * 0.14 + X * 0.122, b[0] * rim * 0.95 + X * 0.137, n, d.wide, d.wide, 0.024, tint)


func _star(d: Dictionary, rim: float, tint: Color) -> void:
	for j in d.count:
		var u := _spin(j * TAU / d.count)
		_beam(u[0] * 0.13 + X * 0.120, u[0] * rim * 0.95 + X * 0.137, u[1], d.wide * 0.55, d.wide * 1.35, 0.03, tint)
		strip(u[0] * 0.20 + X * 0.129, u[0] * rim * 0.90 + X * 0.1385, 0.03, X, tint.darkened(0.35), METAL)
