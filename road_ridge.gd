extends RefCounted
## The two climbing approaches, Skyline Bridge and its rocky river valley.

const Batch = preload("res://road_mesh.gd")
const X := Vector3.RIGHT
const Z := Vector3.BACK
const U := Vector3.UP
const STEEL := Color("8897ac")
const SILVER := Color("d0dce1")
const DARK := Color("384457")
const BLUE := Color("61daec")
const RED := Color("ff5e43")
const AMBER := Color("ffb537")
const ROCK := Color("596376")

var _r
var _stone: Batch
var _lamps: Batch
var _paint: Batch
var _rng := RandomNumberGenerator.new()


func _batch() -> void:
	_stone = _r.stone
	_lamps = _r.lamps
	_paint = _r.paint


func build(roads) -> void:
	_r = roads
	_rng.seed = 23017
	_batch()
	var section := 0
	var section_start := 0.0
	for i in _r.mountain.size() - 1:
		_segment(i)
		if _r.lengths[i + 1] - section_start > 275.0 or i == _r.mountain.size() - 2:
			_r.submit_sector("RidgeRoad_%d" % section)
			section += 1
			section_start = _r.lengths[i + 1]
			_batch()
	_bridge()
	_r.submit_sector("SkylineBridge")
	_batch()
	_landscape()
	_r.submit_sector("AzureRidge")


func _point(i: int) -> Vector3:
	var p: Vector2 = _r.mountain[i]
	return Vector3(p.x, _r.heights[i], p.y)


func _segment(i: int) -> void:
	var a := _point(i)
	var b := _point(i + 1)
	var start: float = _r.lengths[i]
	var end: float = _r.lengths[i + 1]
	var sa: Vector3 = _r.sides[i]
	var sb: Vector3 = _r.sides[i + 1]
	var first: bool = i == 0
	var last: bool = i == _r.mountain.size() - 2
	# The grid already owns the 28 m square at each junction.
	if first:
		a -= Z * 14.0
		start += 14.0
	if last:
		b -= Z * 14.0
		end -= 14.0
	_r.pave(a, b, sa, sb, start, end, 7.5 if first else 0.0, 7.5 if last else 0.0)
	var mid := (a + b) * 0.5
	var bridge: bool = absf(mid.x) < _r.BRIDGE_END and absf(mid.z - _r.bridge_z) < 0.01
	var bend := sa.cross(sb).y
	for sign_side: float in [-1.0, 1.0]:
		var ra := sa * sign_side
		var rb := sb * sign_side
		var edge0 := a + ra * 14.0
		var edge1 := b + rb * 14.0
		var bank0 := a + ra * 16.0 - U * 0.05
		var bank1 := b + rb * 16.0 - U * 0.05
		_stone.top(edge0, edge1, bank1, bank0, STEEL if bridge else ROCK)
		if not bridge:
			var foot0 := a + ra * 21.0 - U * 4.8
			var foot1 := b + rb * 21.0 - U * 4.8
			_stone.top(bank0, bank1, foot1, foot0, ROCK)
			_stone.quad(foot0, foot1, foot1 - U * 63.0, foot0 - U * 63.0, DARK)
		_rail(a, b, ra, rb, start, end, bridge)
		if bend * sign_side > 0.045 and i % 2 == 0:
			_chevron(mid, (ra + rb).normalized())


func _rail(a: Vector3, b: Vector3, ra: Vector3, rb: Vector3, start: float,
		end: float, bridge: bool) -> void:
	var x := a + ra * 14.6
	var y := b + rb * 14.6
	var lip := U * 0.86
	var lower := U * 0.46
	_stone.quad(x + lower, y + lower, y + lip, x + lip, STEEL)
	_stone.top(x + lip, y + lip, y + lip + rb * 0.29, x + lip + ra * 0.29, SILVER)
	var highlight := _lamps if bridge else _paint
	var tint := BLUE if bridge else SILVER
	highlight.quad(x + lip + U * 0.01, y + lip + U * 0.01,
		y + lip + U * 0.083, x + lip + U * 0.083, tint)
	if bridge:
		_stone.quad(x, y, y + lower, x + lower, DARK)
	var distance := ceilf(start / 6.0) * 6.0
	while distance < end:
		var t := (distance - start) / (end - start)
		var p := x.lerp(y, t)
		var n := ra.lerp(rb, t).normalized()
		_stone.box(p + n * 0.165 + U * 0.42, Vector3(0.22, 1.0, 0.22), DARK)
		if int(distance / 6.0) % 2 == 0:
			_lamps.box(p + n * 0.165 + U * 1.02, Vector3(0.24, 0.2, 0.24),
				BLUE if bridge else AMBER)
		distance += 6.0


func _chevron(base: Vector3, out: Vector3) -> void:
	var center := base + out * 16.0 + U * 2.04
	_stone.box(center - U * 1.41, Vector3(0.14, 1.85, 0.14), DARK)
	var forward := Vector3(-out.z, 0, out.x)
	var left := -out * 0.88
	var high := U * 0.71
	_stone.quad(center + left - high, center + left + high, center - left + high,
		center - left - high, Color("242e40"))
	# Arrows point inward from the outside of a turn, readable from both directions.
	for direction: float in [-1.0, 1.0]:
		var q := center + forward * direction * 0.018
		for up: float in [-1.0, 1.0]:
			var elbow := q + U * up * 0.62
			_paint.quad(q - out * 0.69, q - out * 0.04, elbow + out * 0.68,
				elbow + out * 0.03, AMBER)


func _bridge() -> void:
	var origin := Vector3(0.0, _r.BRIDGE_HEIGHT, _r.bridge_z)
	_stone.box(origin - U * 1.29, Vector3(300.0, 2.4, 32.0), DARK)
	for side: float in [-1.0, 1.0]:
		var edge := origin + Z * (side * 15.98)
		_stone.box(edge - U * 0.88, Vector3(300.0, 1.58, 0.36), STEEL)
		_lamps.box(edge - U * 1.72, Vector3(300.0, 0.13, 0.41), BLUE)
		var tower := origin + X * (side * 95.0)
		_stone.box(tower - U * 4.1, Vector3(7.3, 3.4, 39.2), STEEL)
		_stone.box(tower + U * 35.1, Vector3(3.0, 2.5, 36.0), SILVER)
		_lamps.box(tower + U * 34.02, Vector3(3.11, 0.18, 33.4), BLUE)
		for s: float in [-1.0, 1.0]:
			var foot := tower + Z * (s * 17.85)
			var top := foot + U * 45.5
			_stone.box(foot + U * 20.5, Vector3(4.0, 50.0, 3.35), SILVER)
			_stone.box(foot - U * 33.2, Vector3(5.2, 57.0, 4.7), STEEL)
			_stone.beam(foot + U * 24.0, tower + Z * (s * 8.2) + U * 35.15, 2.5, 2.1, SILVER)
			_stone.beam(foot - U * 17.5, tower + Z * (s * 4.0) - U * 4.1, 2.95, 2.8, STEEL)
			_stone.box(top - U * 1.9, Vector3(4.21, 2.1, 3.56), DARK)
			_lamps.box(top - U * 1.3, Vector3(4.32, 0.32, 3.63), RED)
			_lamps.box(top + U * 0.2, Vector3(0.86, 0.4, 0.86), RED)
			for face: float in [-1.0, 1.0]:
				var inset := foot + X * (face * 2.025) + U * 20.82
				_lamps.box(inset, Vector3(0.09, 39.0, 0.24), BLUE)
		_cables(origin + Z * (side * 16.85))


func _cables(origin: Vector3) -> void:
	var prev := origin - X * 150.0 + U * 1.0
	for i in range(-15, 17):
		var ax := absi(i)
		var x := i * 9.5
		var h := 8.0 + 35.0 * pow(ax / 10.0, 2.0)
		if ax > 10:
			x = signi(i) * (95.0 + (ax - 10) * 55.0 / 6.0)
			h = 1.0 + 42.0 * pow((16 - ax) / 6.0, 1.42)
		var point := origin + X * x + U * h
		_stone.beam(prev, point, 0.48, 0.5, SILVER)
		_lamps.beam(prev + U * 0.34, point + U * 0.34, 0.14, 0.14, BLUE)
		if ax != 10 and ax < 16:
			var attach := origin + X * x
			_stone.beam(attach, point, 0.145, 0.145, SILVER)
			_stone.box(attach - U * 0.6, Vector3(0.5, 1.6, 2.2), STEEL)
			_lamps.box(attach + U * 0.53, Vector3(0.32, 0.65, 0.32), BLUE)
		prev = point


func _landscape() -> void:
	# Dense around the pass; widely spaced silhouettes beyond it. One mesh
	# replaces thousands of individual rock and tree instances.
	var previous := PackedVector3Array()
	for row in 42:
		var current := PackedVector3Array()
		var z := -498.0 - row * 13.0 - maxi(row - 35, 0) * 76.0
		for col in 92:
			var x := -502.0 + col * 13.0 + maxi(col - 85, 0) * 73.0
			var point := Vector2(x, z)
			if col > 0 and row > 0:
				point.x += _rng.randf_range(-2.3, 2.3)
				point.y += _rng.randf_range(-2.3, 2.3)
			var v := _terrain_vertex(point)
			current.append(v)
			if row == 0:
				continue
			if col == 0:
				var a := previous[0]
				_stone.quad(a, v, v - U * 180.0, a - U * 180.0, DARK)
				continue
			var nw := current[col - 1]
			var sw := previous[col - 1]
			var se := previous[col]
			_rock_face(sw, se, nw)
			_rock_face(nw, se, v)
		previous = current
	_stone.top(Vector3(-110, -4, -508), Vector3(110, -4, -508),
		Vector3(110, -4, -973), Vector3(-110, -4, -973), Color("336580"))


func _terrain_vertex(p: Vector2) -> Vector3:
	var i: int = _r.ridge_segment(p)
	var q := Geometry2D.get_closest_point_to_segment(p, _r.mountain[i], _r.mountain[i + 1])
	var d := p.distance_to(q)
	var level: float = _r.ridge_height(q, i)
	var relief := 30.0 + sin(p.x * 0.039 + p.y * 0.021) * 16.0 + cos(p.y * 0.042) * 9.0
	var coast := smoothstep(0.0, 95.0, -498.0 - p.y)
	var rough := _rng.randf_range(-1.0, 1.0)
	var h := level - 3.1 + 0.82 * rough
	h += (relief + 3.6 * rough) * smoothstep(30.0, 91.0, d)
	h += smoothstep(890.0, 1160.0, -p.y) * (77.0 + rough * 27.0)
	# Open the valley toward the city so the bridge silhouette is visible below.
	var valley := (1.0 - smoothstep(52.0, 152.0, absf(p.x))) * smoothstep(-965.0, -846.0, p.y)
	h = lerpf(h, -13.0 + rough * 4.0, valley)
	h = lerpf(-0.14, h, coast)
	var vertex := Vector3(p.x, h, p.y)
	if d > 28.0 and h > 0.8 and h < 95.0 and _rng.randf() < 0.21:
		_tree(vertex, _rng.randf_range(4.3, 13.5))
	return vertex


func _rock_face(a: Vector3, b: Vector3, c: Vector3) -> void:
	var normal := (b - a).cross(c - a).normalized()
	var color := Color("39495c") if normal.y < 0.74 else Color("435d65")
	if a.y > 87.0:
		color = Color("586687")
	color = color.lightened(_rng.randf_range(0.0, 0.057))
	_stone.triangle(a, b, c, color)


func _tree(p: Vector3, height: float) -> void:
	var bark := Color("313a4c")
	var shade := Color("203c48").lightened(_rng.randf_range(0.0, 0.065))
	_stone.box(p + U * (height * 0.05), Vector3(0.37, height * 0.64, 0.37), bark)
	for layer in 2:
		var base := p + U * (height * (0.17 + 0.32 * layer))
		var tip := p + U * (height * (0.73 + 0.27 * layer))
		var radius := height * (0.24 - 0.06 * layer)
		var tint := shade if layer == 0 else shade.lightened(0.038)
		for edge in 5:
			var left := X.rotated(U, -TAU * edge / 5.0) * radius
			var right := X.rotated(U, -TAU * (edge + 1) / 5.0) * radius
			_stone.triangle(base + left, tip, base + right, tint)
