extends RefCounted
## One indexed surface for all geometry sharing a material in a road sector.

var _vertices := PackedVector3Array()
var _normals := PackedVector3Array()
var _colors := PackedColorArray()
var _indices := PackedInt32Array()


func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, tint: Color) -> void:
	var i := _vertices.size()
	var normal := (b - a).cross(d - a).normalized()
	_vertices.append(a)
	_vertices.append(b)
	_vertices.append(c)
	_vertices.append(d)
	for k in 4:
		_normals.append(normal)
		_colors.append(tint)
	# Godot's front faces wind clockwise.
	_indices.append(i)
	_indices.append(i + 2)
	_indices.append(i + 1)
	_indices.append(i)
	_indices.append(i + 3)
	_indices.append(i + 2)


func top(a: Vector3, b: Vector3, c: Vector3, d: Vector3, tint: Color) -> void:
	if (b - a).cross(d - a).y < 0.0:
		quad(a, d, c, b, tint)
	else:
		quad(a, b, c, d, tint)


func triangle(a: Vector3, b: Vector3, c: Vector3, tint: Color) -> void:
	var i := _vertices.size()
	var normal := (b - a).cross(c - a).normalized()
	_vertices.append(a)
	_vertices.append(b)
	_vertices.append(c)
	for k in 3:
		_normals.append(normal)
		_colors.append(tint)
	_indices.append(i)
	_indices.append(i + 2)
	_indices.append(i + 1)


func box(center: Vector3, size: Vector3, tint: Color) -> void:
	_prism(center, Vector3.RIGHT * size.x * 0.5, Vector3.UP * size.y * 0.5,
		Vector3.BACK * size.z * 0.5, tint)


func beam(a: Vector3, b: Vector3, width: float, height: float, tint: Color) -> void:
	var axis := (b - a).normalized()
	var side := Vector3.RIGHT if absf(axis.y) > 0.9999 else Vector3.UP.cross(axis).normalized()
	_prism((a + b) * 0.5, side * width * 0.5, axis.cross(side) * height * 0.5,
		(b - a) * 0.5, tint)


func _prism(center: Vector3, x: Vector3, y: Vector3, z: Vector3, tint: Color) -> void:
	var a := center - x - y - z
	var b := center + x - y - z
	var c := center + x + y - z
	var d := center - x + y - z
	var e := center - x - y + z
	var f := center + x - y + z
	var g := center + x + y + z
	var h := center - x + y + z
	quad(a, d, c, b, tint)
	quad(e, f, g, h, tint)
	quad(b, c, g, f, tint)
	quad(a, e, h, d, tint)
	quad(d, h, g, c, tint)
	quad(a, b, f, e, tint)


func submit(mesh: ArrayMesh, material: Material, textured: bool = false) -> void:
	if _vertices.is_empty():
		return
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, surface(textured))
	mesh.surface_set_material(mesh.get_surface_count() - 1, material)


func is_empty() -> bool:
	return _vertices.is_empty()


## Arrays for ArrayMesh.add_surface_from_arrays. May run on a worker thread.
func surface(textured: bool = false) -> Array:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _vertices
	arrays[Mesh.ARRAY_NORMAL] = _normals
	arrays[Mesh.ARRAY_COLOR] = _colors
	arrays[Mesh.ARRAY_INDEX] = _indices
	if textured:
		var uv := PackedVector2Array()
		uv.resize(_vertices.size())
		for k in _vertices.size():
			var p := _vertices[k]
			uv[k] = Vector2(p.x, p.z) / 6.4
		arrays[Mesh.ARRAY_TEX_UV] = uv
	return arrays
