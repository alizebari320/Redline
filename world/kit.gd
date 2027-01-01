extends RefCounted
## Geometry for buildings and street furniture outside the original city, in the
## vertex format of city.gd's facade shader: UV2.x is the face kind (negative
## glows, 1 curtain wall, 2 balconies, 3 masonry, 4 shop glass, 5 corrugated).
## Everything passes through "at", so a model is built once around its own origin.

const City = preload("res://city.gd")
const UP := Vector3.UP
const X := Vector3.RIGHT
const Z := Vector3.BACK
const WHITE := Color("e6e4dc")
const INK := Color("20283e")
const STEEL := Color("566273")
const DARK := Color("2f3a4a")
const GLOW := Color("ffe9bd")
const GOLD := Color("ffcd78")
const CORAL := Color("ff594e")
const ICE := Color("77f4fa")
const WOOD := Color("7d5c43")
const BRICK := Color("a85f4b")
# Letters city.gd did not need, on the same 4 by 6 pen grid.
const EXTRA := {
	"B": [0, 6, 36, 45, 44, 33, 3, -1, 33, 42, 41, 30, 0], "D": [0, 6, 26, 45, 41, 20, 0], "J": [46, 41, 30, 10, 1],
	"K": [6, 0, -1, 46, 3, 40], "Q": [1, 5, 16, 36, 45, 41, 30, 10, 1, -1, 22, 40], "W": [6, 10, 24, 30, 46],
	"X": [6, 40, -1, 46, 0], "1": [15, 26, 20, -1, 10, 30], "2": [5, 16, 36, 45, 44, 0, 40], "3": [6, 46, 23, 33, 42, 41, 30, 10, 1],
	"4": [36, 2, 42, -1, 36, 30], "5": [46, 6, 3, 33, 42, 41, 30, 10, 1], "6": [36, 16, 5, 1, 10, 30, 41, 42, 33, 3],
	"8": [13, 4, 5, 16, 36, 45, 44, 33, 13, 2, 1, 10, 30, 41, 42, 33], "9": [43, 13, 4, 5, 16, 36, 45, 41, 30, 10], "-": [3, 43],
}

var at := Transform3D.IDENTITY
var rng := RandomNumberGenerator.new()
var _v := PackedVector3Array()
var _n := PackedVector3Array()
var _uv := PackedVector2Array()
var _code := PackedVector2Array()
var _c := PackedColorArray()
var _i := PackedInt32Array()


func empty() -> bool:
	return _v.is_empty()


func size() -> int:
	return _v.size()


## Surface arrays for ArrayMesh.add_surface_from_arrays; the kit is then empty.
func take() -> Array:
	var data := []
	data.resize(Mesh.ARRAY_MAX)
	data[Mesh.ARRAY_VERTEX] = _v
	data[Mesh.ARRAY_NORMAL] = _n
	data[Mesh.ARRAY_COLOR] = _c
	data[Mesh.ARRAY_TEX_UV] = _uv
	data[Mesh.ARRAY_TEX_UV2] = _code
	data[Mesh.ARRAY_INDEX] = _i
	_v = PackedVector3Array()
	_n = PackedVector3Array()
	_uv = PackedVector2Array()
	_code = PackedVector2Array()
	_c = PackedColorArray()
	_i = PackedInt32Array()
	return data


func place(p: Vector3, yaw: float) -> void:
	at = Transform3D(Basis(UP, yaw), p)


func word(names: Array) -> String:
	return names[rng.randi_range(0, names.size() - 1)]


func pick(colors: Array) -> Color:
	return colors[rng.randi_range(0, colors.size() - 1)]


## Corners clockwise seen from outside: bottom left, top left, top right, bottom right.
func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, tint: Color, kind := 0.0, bays := Vector2.ONE, seed_value := 0.0) -> void:
	var k := _v.size()
	var n := (at.basis * (d - a).cross(b - a)).normalized()
	_v.append(at * a)
	_v.append(at * b)
	_v.append(at * c)
	_v.append(at * d)
	_uv.append(Vector2.ZERO)
	_uv.append(Vector2(0, bays.y))
	_uv.append(bays)
	_uv.append(Vector2(bays.x, 0))
	var code := Vector2(kind, seed_value)
	for v in 4:
		_n.append(n)
		_c.append(tint)
		_code.append(code)
	_i.append(k)
	_i.append(k + 1)
	_i.append(k + 2)
	_i.append(k)
	_i.append(k + 2)
	_i.append(k + 3)


func tri(a: Vector3, b: Vector3, c: Vector3, tint: Color, kind := 0.0) -> void:
	var k := _v.size()
	var n := (at.basis * (c - a).cross(b - a)).normalized()
	_v.append(at * a)
	_v.append(at * b)
	_v.append(at * c)
	for v in 3:
		_n.append(n)
		_c.append(tint)
		_uv.append(Vector2.ZERO)
		_code.append(Vector2(kind, 0))
		_i.append(k + v)


## Both sides, for sails, flags and leaves.
func leaf(a: Vector3, b: Vector3, c: Vector3, tint: Color) -> void:
	tri(a, b, c, tint)
	tri(a, c, b, tint)


func box(center: Vector3, size3: Vector3, tint: Color, kind := 0.0, bottom := false) -> void:
	var x := X * size3.x * 0.5
	var z := Z * size3.z * 0.5
	var h := UP * size3.y
	var low := center - h * 0.5
	var a := low - x + z
	var b := low + x + z
	var c := low + x - z
	var d := low - x - z
	quad(a, a + h, b + h, b, tint, kind)
	quad(b, b + h, c + h, c, tint, kind)
	quad(c, c + h, d + h, d, tint, kind)
	quad(d, d + h, a + h, a, tint, kind)
	quad(a + h, d + h, c + h, b + h, tint, kind)
	if bottom:
		quad(a, b, c, d, tint, kind)


func beam(a: Vector3, b: Vector3, width: float, tint: Color, kind := 0.0) -> void:
	var axis := (b - a).normalized()
	var side := X if absf(axis.y) > 0.99 else axis.cross(UP).normalized()
	var x := side * width * 0.5
	var z := side.cross(axis) * width * 0.5
	quad(a - x + z, b - x + z, b + x + z, a + x + z, tint, kind)
	quad(a + x + z, b + x + z, b + x - z, a + x - z, tint, kind)
	quad(a + x - z, b + x - z, b - x - z, a - x - z, tint, kind)
	quad(a - x - z, b - x - z, b - x + z, a - x + z, tint, kind)


## Walls with window bays and a flat roof. "cut" bevels the corners.
func block(base: Vector3, w: float, d: float, h: float, tint: Color, kind: float, cut := 0.0, floor_height := 3.4) -> void:
	var x := X * w * 0.5
	var z := Z * d * 0.5
	var rise := UP * h
	var corners: Array[Vector3] = [base - x + z, base + x + z, base + x - z, base - x - z]
	if cut > 0.0:
		var dx := X * cut
		var dz := Z * cut
		corners = [base - x + z + dx, base + x + z - dx, base + x + z - dz, base + x - z + dz,
			base + x - z - dx, base - x - z + dx, base - x - z + dz, base - x + z - dz]
	var mark := rng.randf_range(0, 340)
	var spacing := 0.63 if kind == 5.0 else (3.8 if kind == 2.0 else 2.75)
	var levels := 1.0 if kind >= 4.0 else maxf(1.0, roundf(h / floor_height))
	for i in corners.size():
		var a := corners[i]
		var b := corners[(i + 1) % corners.size()]
		var bays := Vector2(maxf(1.0, roundf(a.distance_to(b) / spacing)), levels)
		quad(a, a + rise, b + rise, b, tint, kind, bays, mark + i)
		tri(base + rise, b + rise, a + rise, tint, minf(0, kind))


## Pitched roof with its ridge along x, resting on a w by d wall top.
func gable(base: Vector3, w: float, d: float, h: float, tint: Color, wall: Color, over := 0.5) -> void:
	var x := X * (w * 0.5 + over)
	var z := Z * (d * 0.5 + over)
	var top := base + UP * h
	var drop := UP * (h * over / (d * 0.5))
	for s: float in [-1.0, 1.0]:
		var e := base + z * s - drop
		if s > 0:
			quad(e - x, top - x, top + x, e + x, tint)
			quad(e - x - UP * 0.02, e + x - UP * 0.02, top + x - UP * 0.22, top - x - UP * 0.22, tint.darkened(0.35))
		else:
			quad(e + x, top + x, top - x, e - x, tint)
			quad(e + x - UP * 0.02, e - x - UP * 0.02, top - x - UP * 0.22, top + x - UP * 0.22, tint.darkened(0.35))
	var wx := X * w * 0.5
	var wz := Z * d * 0.5
	tri(base + wx + wz, base + wx + UP * (h - 0.1), base + wx - wz, wall)
	tri(base - wx - wz, base - wx + UP * (h - 0.1), base - wx + wz, wall)


## Four-sided roof.
func hip(base: Vector3, w: float, d: float, h: float, tint: Color, over := 0.6) -> void:
	var x := X * (w * 0.5 + over)
	var z := Z * (d * 0.5 + over)
	var run := X * maxf(0.0, (w - d) * 0.5)
	var p := base + UP * h - run
	var q := base + UP * h + run
	quad(base - x + z, p, q, base + x + z, tint)
	quad(base + x - z, q, p, base - x - z, tint)
	tri(base + x + z, q, base + x - z, tint.darkened(0.08))
	tri(base - x - z, p, base - x + z, tint.darkened(0.08))
	quad(base - x + z, base + x + z, base + x - z, base - x - z, tint.darkened(0.4))


func drum(base: Vector3, radius: float, h: float, tint: Color, kind := 0.0, top_radius := -1.0, steps := 12, cap := true) -> void:
	var upper := radius if top_radius < 0.0 else top_radius
	for i in steps:
		var u := Vector3(cos(TAU * i / steps), 0, -sin(TAU * i / steps))
		var v := Vector3(cos(TAU * (i + 1) / steps), 0, -sin(TAU * (i + 1) / steps))
		quad(base + u * radius, base + u * upper + UP * h, base + v * upper + UP * h, base + v * radius, tint, kind)
		if cap and upper > 0.0:
			tri(base + UP * h, base + v * upper + UP * h, base + u * upper + UP * h, tint, minf(0, kind))


func flat(center: Vector3, w: float, d: float, tint: Color, kind := 0.0) -> void:
	var x := X * w * 0.5
	var z := Z * d * 0.5
	quad(center - x + z, center - x - z, center + x - z, center + x + z, tint, kind)


func text(mid: Vector3, face: Vector3, width: float, word: String, tint: Color, kind := -1.25, weight := 0.43) -> void:
	var right := UP.cross(face)
	var unit := width / (word.length() * 6.05 - 2.05)
	var origin := mid - right * (width * 0.5) - UP * (unit * 3)
	for letter in word:
		var pen := false
		var last := Vector3.ZERO
		var glyph: Array = EXTRA[letter] if EXTRA.has(letter) else City.GLYPHS.get(letter, [])
		for point: int in glyph:
			if point < 0:
				pen = false
				continue
			var y := point % 10
			var pos := origin + unit * (right * floorf(point * 0.1) + UP * y)
			if pen:
				var axis := (pos - last).normalized() * (weight * unit)
				var edge := face.cross(axis)
				quad(last - axis - edge, last - axis + edge, pos + axis + edge, pos + axis - edge, tint, kind)
			last = pos
			pen = true
		origin += right * (unit * 6.05)


## A lit sign panel facing "face".
func sign_board(mid: Vector3, face: Vector3, width: float, height: float, word: String, tint: Color, panel := INK) -> void:
	var x := UP.cross(face) * width * 0.5
	var y := UP * height * 0.5
	var back := -face * 0.18
	quad(mid - x - y, mid - x + y, mid + x + y, mid + x - y, panel)
	quad(mid + x - y + back, mid + x + y + back, mid - x + y + back, mid - x - y + back, panel.darkened(0.3))
	quad(mid - x + y, mid - x + y + back, mid + x + y + back, mid + x + y, panel)
	quad(mid + x - y, mid + x + y, mid + x + y + back, mid + x - y + back, panel)
	quad(mid - x - y + back, mid - x + y + back, mid - x + y, mid - x - y, panel)
	if word.is_empty(): return
	var fit := minf(width * 0.84, height * 0.62 / 6.0 * (word.length() * 6.05 - 2.05))
	text(mid + face * 0.05, face, fit, word, tint)
