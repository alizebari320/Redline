extends "res://car_mesh.gd"
## Dashboards for the driver's view of the cars in designs.gd, in the camera
## space cars.gd uses: eye at the origin, looking along -Z, wheel straight ahead.

const NIGHT = Color("0a0d14")
const WALNUT = Color("5b3a22")
## layout, accent light, dash colour, second material, wheel radius, badge
const STYLES = {
	"minnow_pico": ["dials", Color("22cfbd"), Color("59687a"), Color("dfe5ea"), 0.172, "PICO"],
	"aldine_vela": ["dials", Color("ffd9a0"), Color("2a2320"), WALNUT, 0.182, "VELA"],
	"brannock_maul": ["dials", Color("ff8b24"), Color("22252c"), Color("84919e"), 0.180, "V8"],
	"nordvik_skar": ["rally", Color("ffd23c"), Color("2c313a"), Color("1b202a"), 0.170, "SKAR"],
	"terrax_bastion": ["tower", Color("a8e070"), Color("4c4a40"), Color("2b2f36"), 0.190, "4X4"],
	"harrow_packhorse": ["tower", Color("ffb45c"), Color("50463c"), WALNUT, 0.192, "H8"],
	"lumen_arc": ["screen", Color("46e0ff"), Color("868e97"), Color("8e9aa6"), 0.168, "ARC"],
	"castellan_meridian": ["screen", Color("ffe2ad"), Color("7a5c3e"), WALNUT, 0.182, "XII"],
	"dobbin_haul": ["tower", Color("8fd0ff"), Color("49525e"), Color("353c48"), 0.196, "HAUL"],
	"fennick_splinter": ["race", Color("ff4335"), Color("171b23"), Color("d1dce5"), 0.150, "13"],
	"auriga_nocturne": ["race", Color("d9a8ff"), Color("2e1c2a"), Color("d9b36a"), 0.156, "N"],
	"veldt_kestrel": ["screen", Color("ff9a5c"), Color("3c2326"), Color("84919e"), 0.176, "K"],
	"cinder_vesper": ["rally", Color("ff6a2c"), Color("b7ae9c"), Color("22262f"), 0.168, "V12"],
}


func dashboard(id: String) -> ArrayMesh:
	var style: Array = STYLES.get(id, STYLES.nordvik_skar)
	var accent: Color = style[1]
	var pad: Color = style[2]
	var trim: Color = style[3]
	call("_" + style[0], accent, pad, trim, style[5])
	_steering(style[0], style[4], accent, pad, trim)
	return mesh()


## The top of the dash as a rolled shelf from door to door.
func _shelf(high: float, near: float, deep: float, roll: float, pad: Color, front: Color, finish: int = MATTE) -> void:
	var line := [[near - deep, high], [near - deep * 0.45, high + 0.012], [near - roll, high - 0.004], [near - roll * 0.3, high - roll * 0.30], [near, high - roll]]
	for i in line.size() - 1:
		var a := Vector3(0, line[i][1], line[i][0])
		var b := Vector3(0, line[i + 1][1], line[i + 1][0])
		for s in [-1.0, 1.0]:
			var drop := Vector3(s * 1.40, -0.03, 0.05)
			quad(a, a + drop, b + drop, b, Vector3(0, 1, 0.25 * i), pad.lightened(0.05 * (3 - i)))
	for s in [-1.0, 1.0]:
		var a := Vector3(0, high - roll, near)
		var b := Vector3(s * 1.40, high - roll - 0.03, near + 0.05)
		quad(a, b, b - Y * 0.10, a - Y * 0.10, Z, front, finish)
		quad(a - Y * 0.10, b - Y * 0.10, b - Y * 0.5 + Z * 0.05, a - Y * 0.5 + Z * 0.05, Z, pad.darkened(0.35))


func _dial(p: Vector3, r: float, accent: Color, marks: int, from: float = -2.2, to: float = 2.2, bezel: Color = ALLOY) -> void:
	ring(p, X, Y, 0.0, r, Z, NIGHT, MATTE, 28)
	ring(p + Z * 0.004, X, Y, r * 0.94, r * 1.05, Z, bezel, METAL, 28)
	for j in marks + 1:
		var t := lerpf(from, to, float(j) / marks)
		var d := Y * cos(t) + X * sin(t)
		var major := j % 4 == 0
		strip(p + d * r * (0.66 if major else 0.76) + Z * 0.006, p + d * r * 0.86 + Z * 0.006, r * (0.050 if major else 0.026), Z, accent if t > to * 0.72 else ICE, LED)
	var needle := Y * cos(from * 0.82) + X * sin(from * 0.82)
	strip(p + Z * 0.009, p + needle * r * 0.72 + Z * 0.009, r * 0.045, Z, accent, LED)
	ring(p + Z * 0.010, X, Y, 0.0, r * 0.11, Z, GRAPHITE, METAL, 10)


func _vents(x: float, y: float, z: float, wide: float, high: float, tint: Color) -> void:
	for s in [-1.0, 1.0]:
		var p := Vector3(s * x, y, z)
		quad(p + Vector3(-wide, high, 0), p + Vector3(wide, high, 0), p + Vector3(wide, -high, 0), p + Vector3(-wide, -high, 0), Z, INK)
		for k in 3: strip(p + Vector3(-wide, high * (0.6 - k * 0.6), 0.003), p + Vector3(wide, high * (0.6 - k * 0.6), 0.003), 0.007, Z, tint, METAL)


## Hooded round instruments: small cars and classics.
func _dials(accent: Color, pad: Color, trim: Color, badge: String) -> void:
	_shelf(-0.415, -0.62, 0.30, 0.05, pad, trim, METAL if trim.get_luminance() > 0.2 else MATTE)
	for s in [-1.0, 1.0]:
		var p := Vector3(s * 0.076, -0.415, -0.640)
		_dial(p, 0.062, accent, 24)
		# Hood over each dial
		for i in 10:
			var a := lerpf(0.05, 0.95, i / 10.0) * PI
			var b := lerpf(0.05, 0.95, (i + 1) / 10.0) * PI
			var u := Vector3(cos(a), sin(a), 0) * 0.072
			var v := Vector3(cos(b), sin(b), 0) * 0.072
			quad(p + u, p + v, p + v * 1.02 + Z * 0.045, p + u * 1.02 + Z * 0.045, u + v, pad.darkened(0.2))
	letters(badge, Vector3(0.40, -0.505, -0.612), X, Y, 0.13, 0.024, ALLOY, METAL)
	for i in 3: _dial(Vector3(0.30 + i * 0.075, -0.462, -0.614), 0.026, accent, 8)
	_vents(0.62, -0.50, -0.605, 0.055, 0.020, STEEL)


## Upright instrument board of trucks and vans.
func _tower(accent: Color, pad: Color, trim: Color, badge: String) -> void:
	_shelf(-0.400, -0.66, 0.26, 0.035, pad, pad.darkened(0.15))
	var c := Vector3(0, -0.425, -0.652)
	box(c, Vector3(0.40, 0.155, 0.02), INK)
	box(c + Vector3(0, 0.086, 0.02), Vector3(0.43, 0.018, 0.10), pad.darkened(0.3))
	_dial(c + Vector3(-0.105, 0.0, 0.013), 0.060, accent, 20)
	_dial(c + Vector3(0.105, 0.0, 0.013), 0.060, accent, 20)
	letters(badge, c + Vector3(0, 0.028, 0.014), X, Y, 0.055, 0.017, accent, LED)
	for i in 5: strip(c + Vector3(-0.024 + i * 0.012, -0.030, 0.014), c + Vector3(-0.024 + i * 0.012, -0.012, 0.014), 0.007, Z, accent if i < 4 else STEEL, LED)
	# Switch bank, radio and a grab handle
	var m := Vector3(0.46, -0.475, -0.628)
	box(m, Vector3(0.28, 0.115, 0.02), trim)
	box(m + Vector3(0, 0.022, 0.012), Vector3(0.21, 0.038, 0.004), NIGHT)
	letters("88-5", m + Vector3(0, 0.022, 0.015), X, Y, 0.075, 0.020, accent, LED)
	for i in 6: box(m + Vector3(-0.10 + i * 0.04, -0.028, 0.012), Vector3(0.022, 0.026, 0.010), GRAPHITE)
	box(Vector3(0.96, -0.440, -0.575), Vector3(0.34, 0.022, 0.024), INK)
	for x in [0.80, 1.12]: box(Vector3(x, -0.460, -0.590), Vector3(0.022, 0.05, 0.05), INK)
	_vents(0.245, -0.440, -0.640, 0.030, 0.045, GRAPHITE)


## Two flat screens on a low, calm dash.
func _screen(accent: Color, pad: Color, trim: Color, badge: String) -> void:
	_shelf(-0.440, -0.64, 0.32, 0.045, pad, trim, METAL if trim.get_luminance() > 0.2 else MATTE)
	strip(Vector3(-1.35, -0.512, -0.58), Vector3(0, -0.487, -0.634), 0.006, Z, accent, LED)
	strip(Vector3(0, -0.487, -0.634), Vector3(1.35, -0.512, -0.58), 0.006, Z, accent, LED)
	var c := Vector3(0, -0.412, -0.655)
	box(c, Vector3(0.31, 0.105, 0.010), INK)
	quad(c + Vector3(-0.15, 0.048, 0.006), c + Vector3(0.15, 0.048, 0.006), c + Vector3(0.15, -0.048, 0.006), c + Vector3(-0.15, -0.048, 0.006), Z, NIGHT)
	for i in 14:
		var h := 0.010 + 0.030 * pow(i / 13.0, 1.5)
		strip(c + Vector3(-0.135 + i * 0.0125, -0.034, 0.008), c + Vector3(-0.135 + i * 0.0125, -0.034 + h, 0.008), 0.007, Z, accent if i > 9 else ICE, LED)
	letters(badge, c + Vector3(0.095, 0.022, 0.008), X, Y, 0.062, 0.018, accent, LED)
	for i in 3: strip(c + Vector3(0.062, -0.005 - i * 0.014, 0.008), c + Vector3(0.128 - i * 0.012, -0.005 - i * 0.014, 0.008), 0.005, Z, STEEL, LED)
	var m := Vector3(0.48, -0.430, -0.625)
	box(m, Vector3(0.36, 0.145, 0.010), INK, MATTE, Basis(Y, -0.10))
	var tilt := Basis(Y, -0.10)
	for i in 4:
		var a := m + tilt * Vector3(-0.15 + i * 0.085, 0.045, 0.007)
		var b := m + tilt * Vector3(-0.11 + i * 0.085, -0.045, 0.007)
		strip(a, b, 0.004, Z, accent if i == 1 else GRAPHITE, LED)
	strip(m + tilt * Vector3(-0.16, -0.02, 0.007), m + tilt * Vector3(0.16, 0.012, 0.007), 0.006, Z, accent, LED)
	_vents(0.98, -0.500, -0.585, 0.11, 0.010, STEEL)


## A driver-focused board with switches: rally and seventies supercars.
func _rally(accent: Color, pad: Color, trim: Color, badge: String) -> void:
	_shelf(-0.430, -0.65, 0.30, 0.04, pad, trim)
	var c := Vector3(0, -0.408, -0.650)
	box(c, Vector3(0.33, 0.125, 0.02), trim)
	quad(c + Vector3(-0.175, 0.066, 0.0), c + Vector3(0.175, 0.066, 0.0), c + Vector3(0.165, 0.058, 0.06), c + Vector3(-0.165, 0.058, 0.06), Y, pad)
	_dial(c + Vector3(0, -0.004, 0.013), 0.054, accent, 24, -2.4, 1.9, GRAPHITE)
	for s in [-1.0, 1.0]:
		_dial(c + Vector3(s * 0.108, 0.022, 0.013), 0.027, accent, 8, -2.0, 2.0, GRAPHITE)
		_dial(c + Vector3(s * 0.108, -0.034, 0.013), 0.021, accent, 8, -2.0, 2.0, GRAPHITE)
	var m := Vector3(0.44, -0.470, -0.628)
	box(m, Vector3(0.30, 0.135, 0.02), trim, MATTE, Basis(Y, -0.16))
	for i in 6: box(m + Vector3(-0.11 + i * 0.044, -0.022, 0.018 + i * 0.006), Vector3(0.012, 0.034, 0.016), accent if i in [0, 5] else STEEL, LED if i in [0, 5] else METAL)
	letters(badge, m + Vector3(0.0, 0.036, 0.020), X, Y, 0.13, 0.024, ICE, LED)
	_vents(0.86, -0.500, -0.595, 0.06, 0.018, GRAPHITE)


## Bare carbon, a data display and shift lights.
func _race(accent: Color, pad: Color, trim: Color, badge: String) -> void:
	_shelf(-0.470, -0.66, 0.24, 0.03, pad, pad.darkened(0.2))
	var c := Vector3(0, -0.418, -0.640)
	box(c, Vector3(0.225, 0.110, 0.022), INK)
	box(c - Y * 0.075 - Z * 0.02, Vector3(0.05, 0.06, 0.05), trim, METAL)
	for i in 10: box(c + Vector3(-0.090 + i * 0.020, 0.043, 0.012), Vector3(0.012, 0.010, 0.004), [Color("5cff7a"), Color("ffd23c"), Color("ff4335")][mini(2, i / 4)], LED)
	letters(badge, c + Vector3(-0.055, 0.002, 0.012), X, Y, 0.052, 0.042, ICE, LED)
	for i in 5: strip(c + Vector3(0.010, 0.022 - i * 0.014, 0.012), c + Vector3(0.090 - (i % 3) * 0.014, 0.022 - i * 0.014, 0.012), 0.007, Z, accent if i == 0 else ICE, LED)
	for s in [-1.0, 1.0]:
		var a := Vector3(s * 0.30, -0.50, -0.62)
		strip(a, a + Vector3(s * 0.75, -0.02, 0.05), 0.030, Vector3(0, 0.6, 1), trim, METAL)
	for i in 5: ring(Vector3(0.24 + i * 0.045, -0.525, -0.618), X, Y, 0.0, 0.012, Z, [accent, STEEL, STEEL, Color("ffd23c"), Color("5cff7a")][i], LED if i in [0, 3, 4] else METAL, 10)


func _steering(layout: String, r: float, accent: Color, pad: Color, trim: Color) -> void:
	var p := Vector3(0, -0.375, -0.434)
	var up := Vector3(0, 0.973, -0.231)
	var out := X.cross(up)
	var thick := {"dials": 0.018, "tower": 0.026, "race": 0.034}.get(layout, 0.028) as float
	var rim: Color = trim if layout == "dials" else CARBON
	if layout == "race":
		# Open top and bottom, with two grips.
		for s in [-1.0, 1.0]:
			var last := Vector3.ZERO
			for i in 9:
				var a := lerpf(-0.62, 0.72, i / 8.0)
				var q: Vector3 = p + (X * s * cos(a) + up * sin(a)) * r
				if i > 0: strip(last, q, thick, out, CARBON if i % 2 == 0 else INK)
				last = q
			strip(p + (X * s * cos(0.72) + up * sin(0.72)) * r, p + X * s * 0.045 + up * 0.055, thick * 0.8, out, CARBON)
			strip(p + (X * s * cos(-0.62) + up * sin(-0.62)) * r, p + X * s * 0.045 - up * 0.045, thick * 0.8, out, CARBON)
		box(p, Vector3(0.12, 0.10, 0.030), INK, MATTE, Basis(X, up, out))
		for i in 6: ring(p + X * (-0.04 + (i % 3) * 0.04) + up * (0.022 if i < 3 else -0.022) + out * 0.018, X, up, 0.0, 0.009, out, [accent, STEEL, Color("ffd23c"), Color("5cff7a"), STEEL, accent][i], LED, 8)
		return
	ring(p, X, up, r - thick, r, out, INK, MATTE, 44)
	ring(p + out * 0.002, X, up, r - thick * 0.82, r - thick * 0.18, out, rim, MATTE, 44)
	ring(p + out * 0.016, X, up, 0.0, 0.058 if layout == "dials" else 0.074, out, INK, MATTE, 22)
	var spokes: Array = {"dials": [0.12, PI - 0.12, -PI / 2.0], "tower": [-0.10, PI + 0.10, -1.05, PI + 1.05]}.get(layout, [0.10, PI - 0.10, -PI / 2.0])
	for a: float in spokes:
		var d: Vector3 = X * cos(a) + up * sin(a)
		strip(p + d * 0.05 + out * 0.010, p + d * (r - thick * 0.6) + out * 0.003, 0.016 if layout == "dials" else 0.034, out, ALLOY if layout == "dials" else pad.darkened(0.3), METAL if layout == "dials" else MATTE)
	if layout == "dials": ring(p + out * 0.020, X, up, 0.0, 0.028, out, ALLOY, METAL, 16)
	else: ring(p + out * 0.018, X, up, 0.030, 0.036, out, accent, LED, 20)
	if layout == "rally": strip(p + up * (r - thick) + out * 0.004, p + up * r + out * 0.004, 0.020, out, accent, LED)
