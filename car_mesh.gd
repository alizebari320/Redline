extends RefCounted
## A single indexed surface. UV.x selects a finish; COLOR holds its local tint.
## All panels use Godot's clockwise winding, with an explicit outward direction.

const MATTE = 0
const COAT = 1
const GLASS = 2
const METAL = 3
const TAIL = 4
const STOP = 5
const HEAD = 6
const BLUE = 7
const RED = 8
const LED = 9
const FIRE = 10
const INK = Color("080c13")
const CARBON = Color("1b202a")
const GRAPHITE = Color("353c48")
const STEEL = Color("84919e")
const ALLOY = Color("d1dce5")
const ICE = Color("c1eeff")
const RUBBER = Color("151820")
const WHITE = Color.WHITE
const X = Vector3.RIGHT
const Y = Vector3.UP
const Z = Vector3.BACK

var points := PackedVector3Array()
var normals := PackedVector3Array()
var colors := PackedColorArray()
var tags := PackedVector2Array()
var indices := PackedInt32Array()

func _vertex(p: Vector3, n: Vector3, c: Color, finish: int) -> void:
	points.append(p)
	normals.append(n)
	colors.append(c)
	tags.append(Vector2(finish, 0.0))

func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, outward: Vector3,
		tint: Color, finish: int = MATTE, near_n := Vector3.ZERO, far_n := Vector3.ZERO) -> void:
	var n = (c-a).cross(d-b).normalized()
	var flip = n.dot(outward) > 0.0
	if not flip:
		n = -n
	var i = points.size()
	var left = n if near_n.is_zero_approx() else near_n
	var right = n if far_n.is_zero_approx() else far_n
	_vertex(a, left, tint, finish)
	_vertex(b, left, tint, finish)
	_vertex(c, right, tint, finish)
	_vertex(d, right, tint, finish)
	indices.append_array(PackedInt32Array([i,i+2,i+1, i,i+3,i+2] if flip else [i,i+1,i+2, i,i+2,i+3]))

func tri(a: Vector3, b: Vector3, c: Vector3, outward: Vector3, tint: Color, finish: int = MATTE) -> void:
	var n = (b-a).cross(c-a).normalized()
	var flip = n.dot(outward) > 0.0
	if not flip:
		n = -n
	var i = points.size()
	_vertex(a, n, tint, finish)
	_vertex(b, n, tint, finish)
	_vertex(c, n, tint, finish)
	indices.append_array(PackedInt32Array([i,i+2,i+1] if flip else [i,i+1,i+2]))

func strip(a: Vector3, b: Vector3, width: float, n: Vector3, tint: Color, finish: int = MATTE) -> void:
	var v = (b-a).cross(n).normalized() * (width * 0.5)
	quad(a+v, a-v, b-v, b+v, n, tint, finish)

func box(p: Vector3, size: Vector3, tint: Color, finish: int = MATTE, axes := Basis.IDENTITY) -> void:
	var x = axes.x * (size.x * 0.5)
	var y = axes.y * (size.y * 0.5)
	var z = axes.z * (size.z * 0.5)
	for side in [-1.0, 1.0]:
		var q = p + side*x
		quad(q-y-z, q+y-z, q+y+z, q-y+z, x*side, tint, finish)
		q = p + side*y
		quad(q-x-z, q+x-z, q+x+z, q-x+z, y*side, tint, finish)
		q = p + side*z
		quad(q-x-y, q+x-y, q+x+y, q-x+y, z*side, tint, finish)

## Elliptical annulus with optional axial depth. Supports lamp bezels, wheels,
## gauge faces, exhaust pipes and the steering wheel with the same primitive.
func ring(p: Vector3, u: Vector3, v: Vector3, inner: float, outer: float, n: Vector3,
		tint: Color, finish: int = MATTE, count: int = 20, offset := Vector3.ZERO) -> void:
	var a = u
	for i in range(1,count+1):
		var angle = i * TAU / count
		var b = u*cos(angle) + v*sin(angle)
		if inner == 0.0:
			tri(p, p+a*outer, p+b*outer, n, tint, finish)
		else:
			var face = n if offset.is_zero_approx() else (a+b).normalized() + n
			quad(p+a*inner, p+a*outer+offset, p+b*outer+offset, p+b*inner, face, tint, finish)
		a = b

## Small geometric lettering; each pair of digits indexes a stroke on a 3x3 grid.
const STROKES = {
	"A":"6028 35", "C":"2068", "E":"2068 35", "F":"206 35", "G":"206854", "H":"06 28 35",
	"I":"02 17 68", "K":"06 238", "L":"068", "M":"60428", "N":"6082", "O":"02860", "P":"60253",
	"R":"60253 48", "S":"203586", "T":"02 17", "U":"0682", "V":"072", "X":"08 26", "Z":"0268",
	"0":"02860", "1":"317 68", "2":"025368", "3":"0286 45", "4":"035 28", "5":"203586", "6":"206853",
	"B":"60153 576", "D":"601576", "J":"2863", "Q":"02860 48", "W":"06482", "Y":"04 24 47",
	"7":"027", "8":"02860 35", "9":"30286 35", "-":"35"
}

func letters(text: String, p: Vector3, right: Vector3, up: Vector3, width: float, height: float,
		tint: Color, finish: int = MATTE, thickness: float = 0.16) -> void:
	var dx = width / (text.length() * 1.48 - 0.48)
	var normal = right.cross(up).normalized()
	for i in text.length():
		var ch = text[i]
		var origin = p + (i*1.48*dx - width*0.5)*right + up*height*0.5
		for path in STROKES.get(ch, "").split(" "):
			var last = origin
			for j in path.length():
				var k = int(path[j])
				var q = origin + right * (float(k%3)*dx*0.5) - up * (floor(k/3.0)*height*0.5)
				if j > 0:
					strip(last, q, dx*thickness, normal, tint, finish)
				last = q

func add_surface(result: ArrayMesh) -> void:
	var arrays = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_TEX_UV] = tags
	arrays[Mesh.ARRAY_INDEX] = indices
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)

func mesh() -> ArrayMesh:
	var result = ArrayMesh.new()
	add_surface(result)
	return result
