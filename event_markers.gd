extends Node3D

## All panels use vertex color and share one unlit material. No light nodes,
## collision bodies or transparent layers, even on the illuminated gate rims.
const Palette = preload("res://ui/palette.gd")
const INK = Color("101c35")
const STEEL = Color("2a4465")
const ICE = Color("72f7fa")
const EDGE = Color("0099bd")
const WHITE = Color("efffff")
const RED = Color("ff4839")
const AMBER = Color("ffb339")
const ARROW_COUNT = 8

var _roads
var _arch: MeshInstance3D
var _board: MeshInstance3D
var _previous: MeshInstance3D
var _trail: MultiMeshInstance3D
var _last_arrows = PackedVector2Array()
var _material = StandardMaterial3D.new()
var _models = {}
var _vertices = PackedVector3Array()
var _colors = PackedColorArray()

func setup(roads) -> void:
	_roads = roads
	_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_material.vertex_color_use_as_albedo = true
	_material.vertex_color_is_srgb = true
	_arch = _instance("Checkpoint", 780.0)
	_board = _instance("Turn", 235.0)
	_previous = _instance("Exit", 235.0)
	_trail = MultiMeshInstance3D.new()
	_trail.name = "RacingLine"
	_trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var line = MultiMesh.new()
	line.transform_format = MultiMesh.TRANSFORM_3D
	line.mesh = _arrow_mesh()
	line.instance_count = ARROW_COUNT
	line.visible_instance_count = 0
	_trail.multimesh = line
	add_child(_trail)
	clear()

func _instance(label: String, distance: float) -> MeshInstance3D:
	var mesh = MeshInstance3D.new()
	mesh.name = label
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mesh.visibility_range_end = distance
	mesh.visibility_range_end_margin = 12.0
	add_child(mesh)
	return mesh

func clear() -> void:
	visible = false
	_previous.visible = false
	_board.visible = false
	_last_arrows.clear()
	_trail.multimesh.visible_instance_count = 0

func gate(p: Vector2, forward: Vector2, turn: int, finish: bool, drift: bool) -> void:
	visible = true
	if _board.visible:
		_previous.mesh = _board.mesh
		_previous.transform = _board.transform
		_previous.visible = true
		_board.visible = false
	var key = Palette.choice * 100 + (10 if finish else (5 + turn if drift else turn))
	if not _models.has(key):
		_models[key] = _arch_mesh(turn, finish, drift)
	_arch.mesh = _models[key]
	_arch.position = Vector3(p.x, _roads.altitude(p), p.y)
	_arch.rotation.y = atan2(-forward.x, -forward.y)

func turn_board(corner: Vector2, forward: Vector2, side: int) -> void:
	var key = Palette.choice * 100 + 20 + side
	if not _models.has(key):
		_models[key] = _board_mesh(side)
	var p = corner + forward * 12.7
	_board.mesh = _models[key]
	_board.position = Vector3(p.x, _roads.altitude(p), p.y)
	_board.rotation.y = atan2(-forward.x, -forward.y)
	_board.visible = true

func update_board(p: Vector2) -> void:
	# Retain the old sign through the apex after the HUD switches gates.
	if _previous.visible and p.distance_to(Vector2(_previous.position.x, _previous.position.z)) > 58.0:
		_previous.visible = false

func arrows(pairs: PackedVector2Array) -> void:
	if pairs == _last_arrows:
		return
	_last_arrows = pairs
	var line = _trail.multimesh
	line.visible_instance_count = mini(pairs.size() >> 1, ARROW_COUNT)
	for i in line.visible_instance_count:
		var p = pairs[i * 2]
		var forward = pairs[i * 2 + 1]
		var y: float = _roads.altitude(p)
		var slope = 0.0
		if p.y < -478.0:
			slope = (_roads.altitude(p + forward * 1.8) - _roads.altitude(p - forward * 1.8)) / 3.6
		var orientation = Basis.looking_at(Vector3(forward.x, slope, forward.y), Vector3.UP)
		line.set_instance_transform(i, Transform3D(orientation, Vector3(p.x, y + 0.14, p.y)))

func _mesh() -> ArrayMesh:
	var arrays = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _vertices
	arrays[Mesh.ARRAY_COLOR] = _colors
	var mesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, _material)
	_vertices = PackedVector3Array()
	_colors = PackedColorArray()
	return mesh

func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, tint: Color) -> void:
	_vertices.append_array(PackedVector3Array([a, b, c, a, c, d]))
	for i in 6:
		_colors.append(tint)

func _face(a: Vector2, b: Vector2, c: Vector2, d: Vector2, z: float, tint: Color) -> void:
	_quad(Vector3(a.x, a.y, z), Vector3(b.x, b.y, z), Vector3(c.x, c.y, z), Vector3(d.x, d.y, z), tint)

func _rect(x: float, y: float, w: float, h: float, z: float, tint: Color) -> void:
	_face(Vector2(x, y), Vector2(x + w, y), Vector2(x + w, y + h), Vector2(x, y + h), z, tint)

func _rim(a: Vector2, b: Vector2, accent: Color) -> void:
	# Thick steel chassis, colored front lip, then a narrower hot core.
	var normal = a.direction_to(b).orthogonal()
	var end = a.direction_to(b) * 0.14
	var strip = normal * 0.49
	_face(a - end - strip, b + end - strip, b + end + strip, a - end + strip, 0.0, INK)
	for side in [-1.0, 1.0]:
		var c = a + strip * side
		var d = b + strip * side
		_quad(Vector3(c.x, c.y, 0), Vector3(d.x, d.y, 0), Vector3(d.x, d.y, -0.64), Vector3(c.x, c.y, -0.64), STEEL)
	strip = normal * 0.33
	_face(a - strip, b - strip, b + strip, a + strip, 0.035, accent)
	strip = normal * 0.095
	_face(a - strip, b - strip, b + strip, a + strip, 0.065, WHITE)

func _chevron(x: float, y: float, side: int, size: float, z: float, tint: Color) -> void:
	var tip = Vector2(x + 0.70 * size * side, y)
	for v in [-1.0, 1.0]:
		var tail = Vector2(x - 0.22 * size * side, y + size * v)
		var width = Vector2(0.68 * size * side, 0)
		_face(tip, tail, tail - width, tip - width, z, tint)

func _arch_mesh(turn: int, finish: bool, drift: bool) -> ArrayMesh:
	var accent = Palette.tint("red", RED) if finish else (Palette.tint("gold", AMBER) if drift else Palette.tint("ice", ICE))
	for side in [-1.0, 1.0]:
		var foot = Vector2(side * 13.95, -1.8)
		var knee = Vector2(side * 13.95, 4.45)
		var crown = Vector2(side * 11.65, 6.75)
		_rim(foot, knee, accent)
		_rim(knee, crown, accent)
		_rect(foot.x - 0.56, -0.1, 1.12, 1.28, 0.085, INK)
		for j in 3:
			_rect(foot.x - 0.47, 0.08 + 0.36 * j, 0.94, 0.18, 0.11, accent)
		for j in 4:
			var x = side * (6.3 + j * 1.25)
			var slash = Vector2(side * 0.42, 0.66)
			var a = Vector2(x, 6.42)
			var b = a + Vector2(side * 0.42, 0)
			_face(a, b, b + slash, a + slash, 0.10, INK)
	_rim(Vector2(-11.65, 6.75), Vector2(11.65, 6.75), accent)
	_rect(-5.35, 5.87, 10.70, 1.96, 0.13, INK)
	_rect(-5.35, 5.87, 10.70, 0.11, 0.16, accent)
	if finish:
		for x in 18:
			for row in 3:
				if (x + row) % 2 == 0:
					_rect(-5.04 + x * 0.56, 6.03 + row * 0.56, 0.56, 0.56, 0.18, WHITE)
		for x in 36:
			for row in 2:
				var a = Vector3(-13.5 + 0.75 * x, 0.09, -0.75 + row * 0.75)
				var b = a + Vector3.RIGHT * 0.75
				_quad(a, b, b + Vector3.BACK * 0.75, a + Vector3.BACK * 0.75, WHITE if (x + row) % 2 == 0 else INK)
	elif turn != 0:
		for x in range(-2, 3):
			_chevron(x * 1.90, 6.87, turn, 0.76, 0.18, WHITE if abs(x) < 2 else accent)
	else:
		for x in [-3.0, 0.0, 3.0]:
			for side in [-1.0, 1.0]:
				var start = Vector2(x, 6.10)
				var end = start + Vector2(1.12 * side, 0.92)
				_face(start, end, end + Vector2(0, 0.61), start + Vector2(0, 0.61), 0.18, WHITE)
	return _mesh()

func _board_mesh(side: int) -> ArrayMesh:
	_rect(-8.4, 0.48, 16.8, 3.45, 0, INK)
	_rect(-8.4, 3.72, 16.8, 0.21, 0.03, Palette.tint("red", RED))
	_rect(-8.4, 0.48, 16.8, 0.15, 0.03, Palette.tint("ice", ICE))
	for x in range(-2, 3):
		_chevron(x * 3.30, 2.16, side, 1.32, 0.05, WHITE if abs(x) < 2 else Palette.tint("red", RED))
	return _mesh()

func _arrow_mesh() -> ArrayMesh:
	for side in [-1.0, 1.0]:
		for j in 2:
			var tip = Vector3(0, 0, -1.76 + j * 1.12)
			var tail = tip + Vector3(side * 1.52, 0, 1.65)
			var width = Vector3.BACK * (0.78 if j == 0 else 0.34)
			_quad(tip, tail, tail + width, tip + width, Palette.tint("ice", ICE) if j == 0 else Palette.tint("edge", EDGE))
	return _mesh()
