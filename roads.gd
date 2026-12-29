extends Node3D
## Port Azure streets and the summit road. All coordinates are in metres (x, z).

const Batch = preload("res://road_mesh.gd")
const Grid = preload("res://road_grid.gd")
const Ridge = preload("res://road_ridge.gd")
const LIMIT := 480.0
const STEP := 160.0
const HALF_WIDTH := 14.0
const CLEARANCE := 1.1
const BRIDGE_HEIGHT := 42.0
const BRIDGE_END := 150.0
const CELL := 64.0
const TAR := Color("575e70")
const RUBBER := Color("535a6b")
const GUTTER := Color("414958")
const WHITE := Color("e1e6e5")
const GOLD := Color("ffc355")

var nodes: Array[Vector2] = []
var edges: Array[Vector2i] = []
var mountain := PackedVector2Array()
var heights := PackedFloat32Array()
var lengths := PackedFloat32Array()
var sides := PackedVector3Array()
var bridge_z: float

var _graph := AStar2D.new()
var _bins: Dictionary[Vector2i, PackedInt32Array] = {}
var _mountain_start: int
var _direction := Vector2.UP
var _asphalt: StandardMaterial3D
var _stone: StandardMaterial3D
var _paint: StandardMaterial3D
var _lamps: StandardMaterial3D
var _signals: MeshInstance3D
var _signal_axis := 0
var asphalt: Batch
var stone: Batch
var paint: Batch
var lamps: Batch


func setup() -> void:
	if not nodes.is_empty():
		return
	_build_graph()
	_materials()
	_begin_sector()
	Grid.new().build(self)
	Ridge.new().build(self)
	set_night(0.0)


func _build_graph() -> void:
	for row in 7:
		for col in 7:
			nodes.append(Vector2(col * STEP - LIMIT, row * STEP - LIMIT))
	# First 42 edges run east; the next 42 run south, ordered by column.
	for row in 7:
		for col in 6:
			var i := row * 7 + col
			edges.append(Vector2i(i, i + 1))
	for col in 7:
		for row in 6:
			var i := row * 7 + col
			edges.append(Vector2i(i, i + 7))
	_mountain_start = edges.size()
	_mountain_path()
	var previous := 0
	for i in range(1, mountain.size()):
		var current := 6
		if i < mountain.size() - 1:
			current = nodes.size()
			nodes.append(mountain[i])
		edges.append(Vector2i(previous, current))
		previous = current
	_graph.reserve_space(nodes.size() + 2)
	for i in nodes.size():
		_graph.add_point(i, nodes[i])
	for e in edges:
		_graph.connect_points(e.x, e.y)


func _line_to(p: Vector2) -> void:
	var start := mountain[-1]
	var count := ceili(start.distance_to(p) / 35.0)
	for i in range(1, count + 1):
		mountain.append(start.lerp(p, float(i) / count))


func _bend(degrees: float, radius: float) -> void:
	var angle := deg_to_rad(degrees)
	var right := Vector2(-_direction.y, _direction.x)
	var center := mountain[-1] + right * radius * signf(angle)
	var arm := mountain[-1] - center
	var count := ceili(absf(degrees) / 7.5)
	for i in range(1, count + 1):
		mountain.append(center + arm.rotated(angle * i / count))
	_direction = _direction.rotated(angle)


func _mountain_path() -> void:
	# Tangent circular arcs keep both edges of even the tightest hairpin open.
	mountain.append(nodes[0])
	_line_to(Vector2(-480, -512))
	_line_to(Vector2(-480, -575))
	_bend(125.0, 70.0)
	_line_to(mountain[-1] + _direction * 53.0)
	_bend(-215.0, 52.0)
	_line_to(mountain[-1] + _direction * 55.0)
	_bend(180.0, 55.0)
	bridge_z = mountain[-1].y
	_line_to(Vector2(-BRIDGE_END, bridge_z))
	var west := mountain.size() - 1
	_line_to(Vector2(BRIDGE_END, bridge_z))
	var east := mountain.size() - 1
	_line_to(Vector2(170.0, bridge_z))
	_bend(120.0, 89.0)
	_bend(-145.0, 65.0)
	var last_bend_x := LIMIT - 67.0 * (1.0 + sin(deg_to_rad(25.0)))
	_line_to(mountain[-1] + _direction * ((last_bend_x - mountain[-1].x) / _direction.x))
	_bend(115.0, 67.0)
	_line_to(Vector2(480, -512))
	_line_to(nodes[6])
	lengths.append(0.0)
	for i in range(1, mountain.size()):
		lengths.append(lengths[-1] + mountain[i - 1].distance_to(mountain[i]))
	for i in mountain.size():
		var up := smoothstep(32.0, lengths[west], lengths[i])
		var down := smoothstep(32.0, lengths[-1] - lengths[east], lengths[-1] - lengths[i])
		heights.append(BRIDGE_HEIGHT * minf(up, down))
		var a := mountain[maxi(i - 1, 0)].direction_to(mountain[i])
		var b := mountain[i].direction_to(mountain[mini(i + 1, mountain.size() - 1)])
		var tangent := (a + b).normalized()
		# Identical miter points on adjacent segments eliminate wedge-shaped gaps.
		var scale := 1.0 / maxf(tangent.dot(a), tangent.dot(b))
		sides.append(Vector3(-tangent.y, 0.0, tangent.x) * scale)


func _bin(key: Vector2i) -> PackedInt32Array:
	# A segment farther than the nearest + cell diagonal at the cell center
	# cannot win anywhere in the cell (triangle inequality).
	var center := (Vector2(key) + Vector2(0.5, 0.5)) * CELL
	var distances := PackedFloat32Array()
	var best := INF
	for i in mountain.size() - 1:
		var snap := Geometry2D.get_closest_point_to_segment(center, mountain[i], mountain[i + 1])
		var d := center.distance_to(snap)
		distances.append(d)
		best = minf(best, d)
	var entries := PackedInt32Array()
	for i in distances.size():
		if distances[i] <= best + CELL * 1.415:
			entries.append(i)
	_bins[key] = entries
	return entries


func ridge_segment(p: Vector2) -> int:
	var key := Vector2i((p / CELL).floor())
	var candidates := _bins[key] if _bins.has(key) else _bin(key)
	var best := INF
	var result := 0
	for i in candidates:
		var q := Geometry2D.get_closest_point_to_segment(p, mountain[i], mountain[i + 1])
		var d := p.distance_squared_to(q)
		if d < best:
			best = d
			result = i
	return result


func _edge(p: Vector2) -> int:
	var tile := ((p + Vector2(LIMIT, LIMIT)) / STEP).clampf(0.0, 6.0)
	var col := int(roundf(tile.x))
	var row := int(roundf(tile.y))
	var horizontal := row * 6 + mini(int(tile.x), 5)
	if p.y < -LIMIT:
		var m := ridge_segment(p)
		var q := Geometry2D.get_closest_point_to_segment(p, mountain[m], mountain[m + 1])
		var north := Vector2(clampf(p.x, -LIMIT, LIMIT), -LIMIT)
		return _mountain_start + m if p.distance_squared_to(q) < p.distance_squared_to(north) else horizontal
	var qx := Vector2(col * STEP - LIMIT, clampf(p.y, -LIMIT, LIMIT))
	var qz := Vector2(clampf(p.x, -LIMIT, LIMIT), row * STEP - LIMIT)
	if p.distance_squared_to(qx) < p.distance_squared_to(qz):
		return 42 + col * 6 + mini(int(tile.y), 5)
	return horizontal


func _project(p: Vector2, edge: Vector2i) -> Vector2:
	return Geometry2D.get_closest_point_to_segment(p, nodes[edge.x], nodes[edge.y])


func closest(p: Vector2) -> Vector2:
	return _project(p, edges[_edge(p)])


# At a junction, choose the connected street best aligned with the car.
# At the map edge only headings leading back onto asphalt are valid.
func recovery_direction(point: Vector2, facing: Vector2) -> Vector2:
	var best = -INF
	var result = facing
	for edge in edges:
		if _project(point, edge).distance_squared_to(point) > 0.01:
			continue
		for end in [nodes[edge.x], nodes[edge.y]]:
			if end.distance_squared_to(point) < 0.01:
				continue
			var direction = point.direction_to(end)
			var ahead = point + direction * 6.0
			if ahead.distance_to(closest(ahead)) > 1.0:
				continue
			var score = direction.dot(facing)
			if score > best:
				best = score
				result = direction
	return result


func confine(p: Vector2) -> Vector2:
	var q := closest(p)
	return q + (p - q).limit_length(HALF_WIDTH - CLEARANCE)


func _station(p: Vector2, i: int) -> float:
	# At a turn, the edges have different lengths from the centerline. Interpolate
	# along the strip directly under the car, using the same miters as the mesh.
	var delta := mountain[i + 1] - mountain[i]
	var right := Vector2(-delta.y, delta.x).normalized()
	var offset := clampf((p - mountain[i]).dot(right), -HALF_WIDTH, HALF_WIDTH)
	var ra := Vector2(sides[i].x, sides[i].z) * offset
	var rb := Vector2(sides[i + 1].x, sides[i + 1].z) * offset
	return (p - mountain[i] - ra).dot(delta) / (delta + rb - ra).dot(delta)


func ridge_height(p: Vector2, i: int) -> float:
	var t := _station(p, i)
	# Both neighboring segments can project to the shared vertex on an outside turn.
	if t > 1.0 and i < mountain.size() - 2:
		i += 1
		t = _station(p, i)
	elif t < 0.0 and i > 0:
		i -= 1
		t = _station(p, i)
	return lerpf(heights[i], heights[i + 1], clampf(t, 0.0, 1.0))


func altitude(p: Vector2) -> float:
	if p.y >= -512.0:
		return 0.0
	var i := _edge(p) - _mountain_start
	return ridge_height(p, i) if i >= 0 else 0.0


func district(p: Vector2) -> String:
	if p.y < -500.0:
		if absf(p.x) < BRIDGE_END and absf(p.y - bridge_z) < 24.0:
			return "Skyline Bridge"
		return "Azure Ridge"
	if p.x < -365.0:
		return "Sunset Bay"
	if p.y < -285.0:
		return "North Heights"
	if p.x > 275.0:
		return "Eastside"
	if p.y > 270.0:
		return "South Quay"
	return "Port Azure"


func route(a: Vector2, b: Vector2) -> PackedVector2Array:
	var e := edges[_edge(a)]
	var f := edges[_edge(b)]
	var start := _project(a, e)
	var finish := _project(b, f)
	if start == finish:
		return PackedVector2Array([start])
	if e == f:
		return PackedVector2Array([start, finish])
	# Temporary vertices let A* choose either end of each snapped segment,
	# including the case where going back through the grid is faster.
	var s := nodes.size()
	var t := s + 1
	_graph.add_point(s, start)
	_graph.add_point(t, finish)
	_graph.connect_points(s, e.x)
	_graph.connect_points(s, e.y)
	_graph.connect_points(t, f.x)
	_graph.connect_points(t, f.y)
	var points := _graph.get_point_path(s, t)
	_graph.remove_point(t)
	_graph.remove_point(s)
	var result := PackedVector2Array()
	for point in points:
		if result.is_empty() or point != result[-1]:
			result.append(point)
	return result


func _material(roughness: float, emissive: bool = false) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = roughness
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	if emissive:
		mat.emission_enabled = true
		mat.emission = Color.WHITE
		mat.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
	return mat


func _materials() -> void:
	_stone = _material(0.92)
	_asphalt = _material(0.73)
	_paint = _material(0.61, true)
	_lamps = _material(0.45, true)
	var noise := RandomNumberGenerator.new()
	noise.seed = 71259
	var grain := Image.create(128, 128, false, Image.FORMAT_L8)
	for y in 128:
		for x in 128:
			var value := noise.randf_range(0.74, 1.0)
			grain.set_pixel(x, y, Color(value, value, value))
	grain.generate_mipmaps()
	_asphalt.albedo_texture = ImageTexture.create_from_image(grain)


func set_night(factor: float) -> void:
	var night := clampf(factor, 0.0, 1.0)
	_paint.emission_energy_multiplier = lerpf(0.025, 0.42, night)
	_lamps.emission_energy_multiplier = lerpf(0.6, 2.4, night)


func set_wet(factor: float) -> void:
	# Rain darkens the tarmac and sharpens sky and headlight reflections.
	var wet := clampf(factor, 0.0, 1.0)
	_asphalt.albedo_color = Color.WHITE.lerp(Color("bcc8df"), wet)
	_asphalt.roughness = lerpf(0.73, 0.24, wet)
	_asphalt.metallic_specular = lerpf(0.5, 0.72, wet)
	_paint.roughness = lerpf(0.61, 0.31, wet)


func submit_signals(lenses: Array[Batch]) -> void:
	# All junctions follow a common phase. Each axis has a red and a green
	# surface, so changing the phase never rebuilds geometry or visits each light.
	var off := _material(0.72)
	off.vertex_color_use_as_albedo = false
	off.albedo_color = Color("17212b")
	var mesh := ArrayMesh.new()
	for batch in lenses:
		batch.submit(mesh, off)
	_signals = MeshInstance3D.new()
	_signals.name = "TrafficSignals"
	_signals.mesh = mesh
	_signals.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_signals)
	_apply_signals()


func set_signals(axis: int) -> void:
	# 0: north/south, 1: east/west, -1: all red for crossing clearance.
	if axis == _signal_axis:
		return
	_signal_axis = axis
	if _signals != null:
		_apply_signals()


func _apply_signals() -> void:
	for axis in 2:
		var go := axis == _signal_axis
		_signals.set_surface_override_material(axis * 2, null if go else _lamps)
		_signals.set_surface_override_material(axis * 2 + 1, _lamps if go else null)


func _begin_sector() -> void:
	asphalt = Batch.new()
	stone = Batch.new()
	paint = Batch.new()
	lamps = Batch.new()


func submit_sector(label: String) -> void:
	var mesh := ArrayMesh.new()
	asphalt.submit(mesh, _asphalt, true)
	stone.submit(mesh, _stone)
	paint.submit(mesh, _paint)
	lamps.submit(mesh, _lamps)
	var part := MeshInstance3D.new()
	part.name = label
	part.mesh = mesh
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(part)
	_begin_sector()


func _band(batch: Batch, a: Vector3, b: Vector3, sa: Vector3, sb: Vector3,
		near: float, far: float, tint: Color) -> void:
	batch.top(a + sa * near, a + sa * far, b + sb * far, b + sb * near, tint)


func pave(a: Vector3, b: Vector3, sa: Vector3, sb: Vector3, start: float, end: float,
		trim_a: float = 0.0, trim_b: float = 0.0) -> void:
	# A common station coordinate keeps broken lines continuous through bends.
	# Asphalt is partitioned into adjacent ribbons, including worn wheel tracks.
	var t1 := trim_a / (end - start)
	var t2 := 1.0 - trim_b / (end - start)
	var pa := a.lerp(b, t1) + Vector3.UP * 0.019
	var pb := a.lerp(b, t2) + Vector3.UP * 0.019
	var right_a := sa.lerp(sb, t1)
	var right_b := sa.lerp(sb, t2)
	for side: float in [-1.0, 1.0]:
		var ra := sa * side
		var rb := sb * side
		for lane: float in [0.0, 7.0]:
			_band(asphalt, a, b, ra, rb, lane, lane + 2.17, TAR)
			_band(asphalt, a, b, ra, rb, lane + 2.17, lane + 2.92, RUBBER)
			_band(asphalt, a, b, ra, rb, lane + 2.92, lane + 4.08, TAR)
			_band(asphalt, a, b, ra, rb, lane + 4.08, lane + 4.83, RUBBER)
			var edge := 7.0 if lane == 0.0 else 13.56
			_band(asphalt, a, b, ra, rb, lane + 4.83, edge, TAR)
		_band(asphalt, a, b, ra, rb, 13.56, HALF_WIDTH, GUTTER)
		_band(paint, pa, pb, right_a * side, right_b * side, 0.12, 0.29, GOLD)
		_band(paint, pa, pb, right_a * side, right_b * side, 13.14, 13.34, WHITE)
	var station := floorf((start + trim_a) / 12.0) * 12.0
	while station < end - trim_b:
		var first := maxf(station + 3.0, start + trim_a)
		var last := minf(station + 7.7, end - trim_b)
		if last > first:
			var u := (first - start) / (end - start)
			var v := (last - start) / (end - start)
			var p := a.lerp(b, u) + Vector3.UP * 0.021
			var q := a.lerp(b, v) + Vector3.UP * 0.021
			for side: float in [-1.0, 1.0]:
				_band(paint, p, q, sa.lerp(sb, u) * side, sa.lerp(sb, v) * side,
					6.89, 7.11, WHITE)
		if station >= start + trim_a:
			var stud := a.lerp(b, (station - start) / (end - start)) + Vector3.UP * 0.033
			lamps.top(stud + Vector3(-0.08, 0, -0.11), stud + Vector3(0.08, 0, -0.11),
				stud + Vector3(0.08, 0, 0.11), stud + Vector3(-0.08, 0, 0.11), GOLD)
		station += 12.0
