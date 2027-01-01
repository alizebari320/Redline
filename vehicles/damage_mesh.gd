extends RefCounted
## Bends a copy of a car's coachwork. Works on any mesh made with car_mesh.gd:
## it only relies on UV.x holding the finish. The work is spread over frames, and
## the same damage always gives the same shape, so it cannot jitter or explode.

const Panels = preload("res://car_mesh.gd")
const STAGES := [0.0, 0.12, 0.38, 0.72] # zone damage at which each stage begins
const AMOUNT := [0.0, 0.34, 0.68, 1.0]
const SLICE := 1400 # vertices handled per call

var done := false
var mesh: ArrayMesh

var _source: Mesh
var _zones := PackedFloat32Array([0, 0, 0, 0])
var _length := 2.2
var _width := 0.98
var _surface := 0
var _arrays: Array = []
var _before := PackedVector3Array()
var _cursor := 0
var _phase := 0
var _seed := 0.0


## Stage 0..3 of one zone.
static func stage(damage: float) -> int:
	var result := 0
	for i in STAGES.size():
		if damage >= STAGES[i]:
			result = i
	return result


## zones: stages of front, rear, left and right.
func begin(source: Mesh, zones: PackedInt32Array, half_length: float, half_width: float, seed_value: int = 0) -> void:
	_source = source
	for i in 4:
		_zones[i] = AMOUNT[zones[i]]
	_length = half_length
	_width = half_width
	_seed = float(seed_value % 17) * 1.7
	mesh = ArrayMesh.new()
	_surface = 0
	_arrays = []
	done = false


func step() -> void:
	if done:
		return
	if _arrays.is_empty():
		_arrays = _source.surface_get_arrays(_surface)
		_arrays[Mesh.ARRAY_TANGENT] = null # the renderer may have added these
		_before = _arrays[Mesh.ARRAY_VERTEX].duplicate()
		_cursor = 0
		_phase = 0
	if _phase == 0:
		_bend()
	elif _phase == 1:
		_shade()
	else:
		if _surface == 0:
			_scratch()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _arrays)
		_arrays = []
		_surface += 1
		done = _surface >= _source.get_surface_count()


func finish() -> ArrayMesh:
	while not done:
		step()
	return mesh


static func _noise(a: float, b: float) -> float:
	return 0.5 + 0.5 * sin(a * 1.7 + sin(b * 2.3) * 1.5) * cos(b * 1.9 + a * 0.7)


## How far a point of the undamaged body has moved. A smooth function of place,
## so panels that touch keep touching.
func offset(p: Vector3) -> Vector3:
	var d := Vector3.ZERO
	var crush := 0.62
	if _zones[0] > 0.0 and p.z < crush - _length:
		var t := clampf((crush - _length - p.z) / crush, 0.0, 1.1)
		var a := _zones[0] * pow(t, 1.4)
		# The fascia is one tall panel with details laid on it: keep height linear.
		d.z += a * (0.30 * (0.30 + 0.75 * _noise(p.x * 1.25 + _seed, _seed)) + 0.09 * p.y)
		d.y += a * (0.085 * sin(p.x * 4.4 + p.z * 7.0 + _seed) if p.y > 0.5 else 0.0)
		if _zones[0] > 0.5: # the bumper hangs from one side
			d.y -= a * 0.13 * clampf((0.62 - p.y) / 0.46, 0.0, 1.0) * clampf(0.5 + 0.5 * p.x / _width, 0.0, 1.0)
	if _zones[1] > 0.0 and p.z > _length - crush:
		var t := clampf((p.z - _length + crush) / crush, 0.0, 1.1)
		var a := _zones[1] * pow(t, 1.4)
		d.z -= a * (0.27 * (0.30 + 0.75 * _noise(p.x * 1.25 + _seed + 3.0, _seed)) + 0.07 * p.y)
		d.y += a * (0.06 * sin(p.x * 5.1 - p.z * 6.0 + _seed) if p.y > 0.55 else 0.0)
		if _zones[1] > 0.5:
			d.y -= a * 0.11 * clampf((0.72 - p.y) / 0.56, 0.0, 1.0) * clampf(0.5 - 0.5 * p.x / _width, 0.0, 1.0)
	var side := _zones[3] if p.x > 0.0 else _zones[2]
	if side > 0.0:
		var out := smoothstep(_width * 0.52, _width * 0.95, absf(p.x))
		var low := 1.0 - 0.75 * smoothstep(0.85, 1.25, p.y)
		var dent := smoothstep(0.30, 0.85, _noise(p.z * 1.5 + _seed, p.y * 1.3 + signf(p.x)))
		d.x -= signf(p.x) * side * out * low * (0.035 + 0.135 * dent)
	if p.y + d.y < 0.07 and d.y < 0.0:
		d.y = minf(0.0, 0.07 - p.y)
	return d


## 0..1: how badly the area around a point was hit.
func harm(p: Vector3) -> float:
	var result := 0.0
	if p.z < 0.0:
		result = _zones[0] * smoothstep(-_length * 0.52, -_length * 0.88, p.z)
	else:
		result = _zones[1] * smoothstep(_length * 0.52, _length * 0.88, p.z)
	return maxf(result, (_zones[3] if p.x > 0.0 else _zones[2]) * smoothstep(_width * 0.7, _width * 0.95, absf(p.x)))


## Lamps on one side go at the second stage, on both at the third.
func lamp_broken(p: Vector3) -> bool:
	var level := _zones[0] if p.z < 0.0 else _zones[1]
	var side := _zones[3] if p.x > 0.0 else _zones[2]
	if level >= 1.0:
		return true
	var first := 1.0 if sin(_seed + 1.0 + signf(p.z)) > 0.0 else -1.0
	return level > 0.5 and (signf(p.x) == first or side > 0.5)


func _bend() -> void:
	var points: PackedVector3Array = _arrays[Mesh.ARRAY_VERTEX]
	var colors: PackedColorArray = _arrays[Mesh.ARRAY_COLOR]
	var tags: PackedVector2Array = _arrays[Mesh.ARRAY_TEX_UV]
	var end := mini(_cursor + SLICE, points.size())
	for i in range(_cursor, end):
		var p := _before[i]
		var level := harm(p)
		if level <= 0.0 and absf(p.z) < _length - 0.62:
			continue
		points[i] = p + offset(p)
		if _surface > 0 or level <= 0.0:
			continue
		var tag := roundi(tags[i].x)
		if tag == Panels.COAT:
			var scuff := level * smoothstep(0.35, 0.8, _noise(p.x * 5.0 + p.z * 4.0 + _seed, p.y * 7.0))
			colors[i] = colors[i].lerp(Color(0.34, 0.33, 0.33), scuff * 0.7)
		elif tag in [Panels.HEAD, Panels.TAIL, Panels.STOP, Panels.LED] and lamp_broken(p):
			tags[i].x = Panels.MATTE
			colors[i] = Color(0.10, 0.11, 0.13) if tag != Panels.TAIL else Color(0.16, 0.03, 0.04)
	_arrays[Mesh.ARRAY_VERTEX] = points
	_arrays[Mesh.ARRAY_COLOR] = colors
	_arrays[Mesh.ARRAY_TEX_UV] = tags
	_cursor = end
	if end == points.size():
		_phase = 1
		_cursor = 0


## Turn the normals with the panels, or a dent would not catch the light.
func _shade() -> void:
	var points: PackedVector3Array = _arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = _arrays[Mesh.ARRAY_NORMAL]
	var indices: PackedInt32Array = _arrays[Mesh.ARRAY_INDEX]
	var end := mini(_cursor + SLICE * 3, indices.size())
	for i in range(_cursor, end, 3):
		var a := indices[i]
		var b := indices[i + 1]
		var c := indices[i + 2]
		if points[a] == _before[a] and points[b] == _before[b] and points[c] == _before[c]:
			continue
		var was := (_before[c] - _before[a]).cross(_before[b] - _before[a]).normalized()
		var now := (points[c] - points[a]).cross(points[b] - points[a]).normalized()
		var turn := (now - was) * 0.5
		for k: int in [a, b, c]:
			var n := normals[k] + turn
			if n.length_squared() > 0.01:
				normals[k] = n.normalized()
	_arrays[Mesh.ARRAY_NORMAL] = normals
	_cursor = end
	if end >= indices.size():
		_phase = 2


## Bare metal scratches and cracked glass, laid on top of the panels.
func _scratch() -> void:
	var extra := Panels.new()
	var points: PackedVector3Array = _arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = _arrays[Mesh.ARRAY_NORMAL]
	var tags: PackedVector2Array = _arrays[Mesh.ARRAY_TEX_UV]
	var indices: PackedInt32Array = _arrays[Mesh.ARRAY_INDEX]
	var rng := RandomNumberGenerator.new()
	rng.seed = 91 + int(_seed * 10.0)
	var wanted := int(22.0 * (_zones[0] + _zones[1] + _zones[2] + _zones[3]))
	for attempt in 900:
		if wanted <= 0:
			break
		var i := rng.randi_range(0, indices.size() / 3 - 1) * 3
		var a := points[indices[i]]
		var b := points[indices[i + 1]]
		var c := points[indices[i + 2]]
		var n := normals[indices[i]]
		if roundi(tags[indices[i]].x) != Panels.COAT or (b - a).cross(c - a).length() < 0.012:
			continue
		var middle := (a + b + c) / 3.0
		if harm(middle) < 0.25 or rng.randf() > harm(middle) + 0.2:
			continue
		var from := middle.lerp(a.lerp(b, rng.randf()), rng.randf_range(0.2, 0.8))
		var to := middle.lerp(b.lerp(c, rng.randf()), rng.randf_range(0.4, 0.9))
		var way := (to - from).limit_length(rng.randf_range(0.12, 0.42))
		if way.length() < 0.05:
			continue
		var tint: Color = [Panels.STEEL, Panels.GRAPHITE, Color("a9a59c")][wanted % 3]
		for k in rng.randi_range(1, 3):
			var beside := n.cross(way.normalized()) * 0.016 * k
			extra.strip(from + beside + n * 0.004, from + beside + way * rng.randf_range(0.6, 1.0) + n * 0.004,
				rng.randf_range(0.003, 0.009), n, tint, Panels.MATTE)
		wanted -= 1
	if _source.get_surface_count() > 1:
		_crack(extra, _source.surface_get_arrays(1), rng)
	if extra.points.is_empty():
		return
	var base := points.size()
	points.append_array(extra.points)
	normals.append_array(extra.normals)
	var colors: PackedColorArray = _arrays[Mesh.ARRAY_COLOR]
	colors.append_array(extra.colors)
	tags.append_array(extra.tags)
	for index in extra.indices:
		indices.append(base + index)
	_arrays[Mesh.ARRAY_VERTEX] = points
	_arrays[Mesh.ARRAY_NORMAL] = normals
	_arrays[Mesh.ARRAY_COLOR] = colors
	_arrays[Mesh.ARRAY_TEX_UV] = tags
	if _arrays[Mesh.ARRAY_TEX_UV2] is PackedVector2Array: # zero: no place in the picture of the car
		var plain := PackedVector2Array()
		plain.resize(extra.points.size())
		plain.fill(Vector2.ZERO)
		var places: PackedVector2Array = _arrays[Mesh.ARRAY_TEX_UV2]
		places.append_array(plain)
		_arrays[Mesh.ARRAY_TEX_UV2] = places
	_arrays[Mesh.ARRAY_INDEX] = indices


func _crack(extra: Panels, glass: Array, rng: RandomNumberGenerator) -> void:
	var points: PackedVector3Array = glass[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = glass[Mesh.ARRAY_NORMAL]
	var indices: PackedInt32Array = glass[Mesh.ARRAY_INDEX]
	# The largest pane facing each struck direction.
	for way: Array in [[Vector3(0, 0.4, -1), _zones[0]], [Vector3(0, 0.4, 1), _zones[1]],
			[Vector3.LEFT, _zones[2]], [Vector3.RIGHT, _zones[3]]]:
		if way[1] < 0.6:
			continue
		var best := 0.0
		var pane := -1
		for i in range(0, indices.size(), 3):
			var a := points[indices[i]]
			var facing := normals[indices[i]].dot(way[0].normalized())
			var area := (points[indices[i + 1]] - a).cross(points[indices[i + 2]] - a).length() * facing * rng.randf_range(0.8, 1.0)
			if facing > 0.45 and area > best:
				best = area
				pane = i
		if pane < 0:
			continue
		var n := normals[indices[pane]]
		var hit := (points[indices[pane]] + points[indices[pane + 1]] + points[indices[pane + 2]]) / 3.0
		hit += offset(hit) + n * 0.006
		var u := n.cross(Vector3.UP).normalized()
		var v := u.cross(n)
		var reach := minf(0.26, sqrt(best) * 0.42) * (0.75 if way[1] < 1.0 else 1.0)
		cracks(extra, hit, u, v, n, reach, rng)


## A star of cracks with two broken rings, in the plane of u and v.
static func cracks(extra: Panels, hit: Vector3, u: Vector3, v: Vector3, n: Vector3, reach: float, rng: RandomNumberGenerator, thickness: float = 0.004) -> void:
	var rays := 11
	var spokes: Array[PackedVector3Array] = []
	for r in rays:
		var angle := (r + rng.randf_range(-0.3, 0.3)) * TAU / rays
		var spoke := PackedVector3Array([hit])
		var length := reach * rng.randf_range(0.55, 1.0)
		for k in 4:
			angle += rng.randf_range(-0.16, 0.16)
			spoke.append(spoke[-1] + (u * cos(angle) + v * sin(angle)) * length * 0.25)
			extra.strip(spoke[-2], spoke[-1], thickness * (1.3 - 0.25 * k), n, Color(0.86, 0.93, 0.98), Panels.MATTE)
		spokes.append(spoke)
	for r in rays:
		for ring: int in [1, 2]:
			if rng.randf() < 0.78:
				extra.strip(spokes[r][ring], spokes[(r + 1) % rays][ring], thickness * 0.7, n, Color(0.80, 0.88, 0.94), Panels.MATTE)
