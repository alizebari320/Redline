extends RefCounted
## Small shared models drawn many times through MultiMesh. Built once.

const Kit = preload("res://world/kit.gd")
const Signs = preload("res://world/signs.gd")
const Land = preload("res://world/coast_land.gd")
const U := Vector3.UP


static func models(city) -> Dictionary[String, Mesh]:
	var out: Dictionary[String, Mesh] = {}
	# The original street lamp, palm and tree, so both parts of the map match.
	city._lamp_model()
	out["lamp"] = city._mesh(city._city)
	city._palm_model()
	out["palm"] = city._mesh(city._city)
	city._tree_model()
	out["tree"] = city._mesh(city._city)
	for name: String in ["pine", "birch", "bush", "rock", "cactus", "sage", "boulder", "far_pine", "far_tree", "rotor"]:
		var kit := Kit.new()
		kit.rng.seed = 5
		Callable(new(), "_" + name).call(kit)
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, kit.take())
		mesh.surface_set_material(0, city._city)
		out[name] = mesh
	out["sign"] = Signs.model()
	out["reservoir"] = _reservoir(city._sea)
	return out


## The lake behind the dam of Badinan Coast, in world coordinates above its level.
static func _reservoir(water: Material) -> ArrayMesh:
	var outline := Geometry2D.offset_polygon(Land.LAKE, 14.0)[0]
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	for index in Geometry2D.triangulate_polygon(outline):
		var p := outline[index] - Land.LAKE[0]
		# Water never shows on the valley side of the dam.
		var q := Geometry2D.get_closest_point_to_segment(outline[index], Land.DAM[0], Land.DAM[1])
		if outline[index].y > q.y: p = q - Land.LAKE[0]
		points.append(Vector3(p.x, 0, p.y))
		normals.append(U)
	# Clockwise from above, whichever way the outline runs.
	for k in range(0, points.size(), 3):
		if (points[k + 1] - points[k]).cross(points[k + 2] - points[k]).y > 0.0:
			var swap := points[k + 1]
			points[k + 1] = points[k + 2]
			points[k + 2] = swap
	var data := []
	data.resize(Mesh.ARRAY_MAX)
	data[Mesh.ARRAY_VERTEX] = points
	data[Mesh.ARRAY_NORMAL] = normals
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, data)
	mesh.surface_set_material(0, water)
	return mesh


func _pine(kit: Kit) -> void:
	kit.box(U * 1.0, Vector3(0.42, 2.6, 0.42), Color("54413a"))
	for layer in 4:
		var y := 1.7 + layer * 2.0
		kit.drum(U * y, 2.7 - layer * 0.56, 2.9, Color("24534a").lightened(0.035 * layer), 0.0, 0.05, 7, false)


func _birch(kit: Kit) -> void:
	kit.beam(Vector3.ZERO, Vector3(0.3, 5.6, 0.1), 0.3, Color("d9d6cb"))
	_crown(kit, Vector3(0.2, 5.4, 0), 1.9, 2.7, Color("7da05a"))
	_crown(kit, Vector3(0.7, 3.9, 0.5), 1.25, 1.5, Color("6b9152"))


func _bush(kit: Kit) -> void:
	_crown(kit, U * 0.55, 1.1, 0.85, Color("4d7f52"))
	_crown(kit, Vector3(0.9, 0.4, 0.3), 0.7, 0.6, Color("5e8f58"))


func _rock(kit: Kit) -> void:
	_crown(kit, U * 0.5, 1.5, 1.1, Color("717781"), 5)
	_crown(kit, Vector3(1.4, 0.2, 0.6), 0.8, 0.6, Color("7d8087"), 5)


func _cactus(kit: Kit) -> void:
	var green := Color("4f7a4a")
	kit.drum(Vector3.ZERO, 0.34, 4.2, green, 0.0, 0.27, 7)
	for arm: Array in [[1.0, 1.7, 1.5], [-1.0, 2.3, 1.1]]:
		var s: float = arm[0]
		kit.beam(Vector3(s * 0.2, arm[1], 0), Vector3(s * 0.95, arm[1] + 0.12, 0), 0.38, green.darkened(0.06))
		kit.drum(Vector3(s * 0.95, arm[1] - 0.05, 0), 0.22, arm[2], green.lightened(0.05), 0.0, 0.17, 6)


func _sage(kit: Kit) -> void:
	_crown(kit, U * 0.32, 0.75, 0.55, Color("9a9a68"), 5)
	_crown(kit, Vector3(0.7, 0.22, 0.3), 0.45, 0.4, Color("8a8a58"), 5)


func _boulder(kit: Kit) -> void:
	_crown(kit, U * 0.7, 1.9, 1.5, Color("b8603c"), 6)
	_crown(kit, Vector3(1.7, 0.3, 0.8), 1.0, 0.9, Color("a34f33"), 5)


func _far_pine(kit: Kit) -> void:
	kit.drum(U * 0.6, 2.6, 8.6, Color("27564c"), 0.0, 0.05, 5, false)


func _far_tree(kit: Kit) -> void:
	_crown(kit, U * 4.6, 2.7, 2.9, Color("3e8060"), 5)


## Three blades, seen from +Z.
func _rotor(kit: Kit) -> void:
	kit.box(Vector3(0, 0, 0.2), Vector3(1.8, 1.8, 1.8), Color("d5dadb"), 0.0, true)
	for k in 3:
		var a := TAU * k / 3.0 + 0.3
		var r := Vector3(cos(a), sin(a), 0)
		var s := Vector3(-r.y, r.x, 0)
		kit.leaf(s * -0.7, r * 27.0, s * 1.3, Color("eef1f1"))
		kit.leaf(s * -0.7 + Vector3(0, 0, 0.5), r * 27.0, s * 1.3, Color("dfe4e5"))


## Faceted ball of leaves.
static func _crown(kit: Kit, center: Vector3, radius: float, high: float, tint: Color, steps := 7) -> void:
	for i in steps:
		var a := TAU * i / steps
		var b := TAU * (i + 1) / steps
		var u := Vector3(cos(a), 0, -sin(a)) * radius
		var v := Vector3(cos(b), 0, -sin(b)) * radius
		var low := center - U * high * 0.35
		var top := center + U * high * 0.45
		kit.tri(center - U * high * 0.8, low + u, low + v, tint.darkened(0.25))
		kit.quad(low + u, top + u * 0.78, top + v * 0.78, low + v, tint)
		kit.tri(top + u * 0.78, center + U * high, top + v * 0.78, tint.lightened(0.12))
