extends Node3D
## Reusable flat-shaded markers for missions: rings, painted bays and cones.
## Everything is built once and hidden between events, so restarts leak nothing.

const Palette = preload("res://ui/palette.gd")
const TINTS := {"ice": Color("72f7fa"), "gold": Color("ffc355"), "red": Color("ff4839"), "green": Color("5fe39a"), "white": Color("f4f9ff")}
const MAX_CONES := 24

var cones := PackedVector2Array()

var _roads
var _rings: Array[MeshInstance3D] = []
var _bays: Array[MeshInstance3D] = []
var _cone_mesh: MultiMeshInstance3D
var _paints := {}
var _down := PackedByteArray()


func setup(roads) -> void:
	_roads = roads
	for tint: String in TINTS:
		var paint := StandardMaterial3D.new()
		paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		paint.albedo_color = Palette.tint(tint, TINTS[tint])
		paint.cull_mode = BaseMaterial3D.CULL_DISABLED
		_paints[tint] = paint


func clear() -> void:
	for ring in _rings:
		ring.visible = false
	for box in _bays:
		box.visible = false
	cones.clear()
	if _cone_mesh:
		_cone_mesh.multimesh.visible_instance_count = 0


## A ring on the road with a floating chevron: stop here.
func ring(p: Vector2, tint: String, index := 0) -> void:
	while _rings.size() <= index:
		_rings.append(_mesh_node(_ring_mesh()))
	var node := _rings[index]
	node.material_override = _paints[tint]
	node.position = Vector3(p.x, _roads.altitude(p), p.y)
	node.visible = true


func hide_ring(index := 0) -> void:
	if index < _rings.size():
		_rings[index].visible = false


## A painted rectangle, open at the back. size is width by length in metres.
func bay(p: Vector2, forward: Vector2, size: Vector2, tint: String, index := 0) -> void:
	while _bays.size() <= index:
		_bays.append(_mesh_node(null))
	var node := _bays[index]
	node.mesh = _bay_mesh(size)
	node.material_override = _paints[tint]
	node.position = Vector3(p.x, _roads.altitude(p) + 0.05, p.y)
	node.rotation = Vector3(0.0, atan2(-forward.x, -forward.y), 0.0)
	node.visible = true


func tint_bay(tint: String, index := 0) -> void:
	_bays[index].material_override = _paints[tint]


func place_cones(points: PackedVector2Array) -> void:
	if _cone_mesh == null:
		_cone_mesh = MultiMeshInstance3D.new()
		_cone_mesh.multimesh = MultiMesh.new()
		_cone_mesh.multimesh.transform_format = MultiMesh.TRANSFORM_3D
		_cone_mesh.multimesh.mesh = _cone()
		_cone_mesh.multimesh.instance_count = MAX_CONES
		add_child(_cone_mesh)
	cones = points
	_down = PackedByteArray()
	_down.resize(points.size())
	_cone_mesh.multimesh.visible_instance_count = points.size()
	for i in points.size():
		_cone_mesh.multimesh.set_instance_transform(i, Transform3D(Basis(), _ground(points[i])))


## Knock over cones under a car. Returns how many fell in this call.
func hit_cones(p: Vector2, forward: Vector2, half: Vector2) -> int:
	var hits := 0
	for i in cones.size():
		if _down[i]:
			continue
		var gap := cones[i] - p
		if absf(gap.dot(forward)) < half.y + 0.15 and absf(gap.cross(forward)) < half.x + 0.15:
			_down[i] = 1
			hits += 1
			var away := gap.normalized() if gap.length_squared() > 0.001 else forward
			var side := Vector3(away.x, 0.0, away.y)
			var pose := Basis(Vector3.UP.cross(side).normalized(), 1.45)
			_cone_mesh.multimesh.set_instance_transform(i, Transform3D(pose, _ground(cones[i] + away * 0.8) + Vector3.UP * 0.12))
	return hits


func _ground(p: Vector2) -> Vector3:
	return Vector3(p.x, _roads.altitude(p) + 0.02, p.y)


func _mesh_node(mesh: Mesh) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.visible = false
	add_child(node)
	return node


func _ring_mesh() -> ArrayMesh:
	var points := PackedVector3Array()
	for i in 40:
		var a := TAU * i / 40.0
		var b := TAU * (i + 1) / 40.0
		_quad(points, Vector3(sin(a) * 4.6, 0.06, cos(a) * 4.6), Vector3(sin(b) * 4.6, 0.06, cos(b) * 4.6),
			Vector3(sin(b) * 5.1, 0.06, cos(b) * 5.1), Vector3(sin(a) * 5.1, 0.06, cos(a) * 5.1))
		if i % 4 == 0: # low posts make the ring readable from a distance
			_quad(points, Vector3(sin(a) * 5.0, 0.06, cos(a) * 5.0), Vector3(sin(b) * 5.0, 0.06, cos(b) * 5.0),
				Vector3(sin(b) * 5.0, 0.7, cos(b) * 5.0), Vector3(sin(a) * 5.0, 0.7, cos(a) * 5.0))
	for turn in 2: # two crossed pointers above the ring
		var x := Vector3.RIGHT if turn == 0 else Vector3.BACK
		points.append_array(PackedVector3Array([Vector3.UP * 3.4, x * 0.95 + Vector3.UP * 5.2, -x * 0.95 + Vector3.UP * 5.2]))
	return _surface(points)


func _bay_mesh(size: Vector2) -> ArrayMesh:
	var points := PackedVector3Array()
	var w := size.x * 0.5
	var l := size.y * 0.5
	const T := 0.22
	for side: float in [-1.0, 1.0]:
		_flat(points, side * w - T * 0.5, -l, T, size.y)
	_flat(points, -w, -l, size.x, T)
	_flat(points, -w, l - T, size.x * 0.28, T)
	_flat(points, w - size.x * 0.28, l - T, size.x * 0.28, T)
	points.append_array(PackedVector3Array([Vector3(0, 0, -l + 0.6), Vector3(0.6, 0, -l + 1.5), Vector3(-0.6, 0, -l + 1.5)]))
	return _surface(points)


func _flat(points: PackedVector3Array, x: float, z: float, w: float, l: float) -> void:
	_quad(points, Vector3(x, 0, z), Vector3(x + w, 0, z), Vector3(x + w, 0, z + l), Vector3(x, 0, z + l))


func _quad(points: PackedVector3Array, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	points.append_array(PackedVector3Array([a, b, c, a, c, d]))


func _surface(points: PackedVector3Array) -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _cone() -> Mesh:
	var cone := CylinderMesh.new()
	cone.top_radius = 0.04
	cone.bottom_radius = 0.2
	cone.height = 0.7
	cone.radial_segments = 8
	cone.rings = 1
	var paint := StandardMaterial3D.new()
	paint.albedo_color = Color("ff7a1f")
	paint.emission_enabled = true
	paint.emission = Color("ff5a10")
	paint.emission_energy_multiplier = 0.35
	cone.material = paint
	return cone
