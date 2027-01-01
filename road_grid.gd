extends RefCounted
## Junctions own their corner paving. Straight road sections own the spaces
## between corners, so a street never draws on top of another street.

const Batch = preload("res://road_mesh.gd")
const STONE := Color("8c95a5")
const KERB := Color("bec2c8")
const POST := Color("344050")
const STEEL := Color("69788d")
const LAMP_RED := Color("ff472b")
const LAMP_GREEN := Color("54f3ba")
const WALL := Color("858d9e")
const U := Vector3.UP
const X := Vector3.RIGHT
const Z := Vector3.BACK

var _r
var _stone: Batch
var _paint: Batch
var _lamps: Batch
var _lenses: Array[Batch] = [Batch.new(), Batch.new(), Batch.new(), Batch.new()]


func build(roads) -> void:
	_r = roads
	# Compact tiles of two by two junctions: what is behind the camera is not drawn.
	for tile in 16:
		_stone = _r.stone
		_paint = _r.paint
		_lamps = _r.lamps
		for place in 4:
			var row := (tile >> 2) * 2 + (place >> 1)
			var col := (tile & 3) * 2 + (place & 1)
			if row > 6 or col > 6: continue
			var node: Vector2 = _r.nodes[row * 7 + col]
			var p := Vector3(node.x, 0.0, node.y)
			_junction(p)
			if col < 6:
				_street(p, X, Z)
			if row < 6:
				_street(p, Z, -X)
		_r.submit_sector("Avenues_%d_%d" % [tile >> 2, tile & 3])
	_r.submit_signals(_lenses)


func _connected(p: Vector3, f: Vector3) -> bool:
	for joint in _r.net.joints:
		# A road of the wider network continues here.
		if joint.kind == _r.Network.GATE and joint.pos.distance_squared_to(Vector2(p.x, p.z)) < 1.0:
			var out: Vector2 = _r.net.bearing(joint.arms[0])
			if out.dot(Vector2(f.x, f.z)) > 0.9:
				return true
	var next := p + f * 160.0
	if absf(next.x) <= 480.0 and absf(next.z) <= 480.0:
		return true
	return next.z < -480.0 and absf(p.x) == 480.0


func _junction(p: Vector3) -> void:
	_r.asphalt.top(p - X * 14.0 - Z * 14.0, p + X * 14.0 - Z * 14.0,
		p + X * 14.0 + Z * 14.0, p - X * 14.0 + Z * 14.0, _r.TAR)
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			var corner := p + X * (16.0 * sx) + Z * (16.0 * sz)
			_stone.box(corner - U * 0.08, Vector3(4, 0.48, 4), STONE)
	for f: Vector3 in [X, Z, -X, -Z]:
		var s := Vector3(-f.z, 0, f.x)
		if _connected(p, f):
			_crossing(p, f, s)
			_signal(p, f, s)
		else:
			_walk(p + f * 14.0 - s * 14.0, s, f, 28.0, true)


func _street(p: Vector3, f: Vector3, s: Vector3) -> void:
	_r.pave(p + f * 14.0, p + f * 146.0, s, s, 0.0, 132.0, 7.5, 7.5)
	for n: Vector3 in [s, -s]:
		var edge := p + n * 14.0
		var outside := absf(edge.x) > 480.0 or absf(edge.z) > 480.0
		_walk(edge + f * 18.0, f, n, 124.0, outside)
		for d: float in [26.0, 134.0]:
			var drain := edge - n * 0.23 + f * d + U * 0.018
			_rect(_stone, drain, f, n, 1.23, 0.35, Color("28323f"))
			for i in 5:
				_rect(_stone, drain + f * ((i - 2) * 0.21) + U * 0.009,
					f, n, 0.055, 0.35, STEEL)


func _walk(edge: Vector3, f: Vector3, n: Vector3, length: float, outside: bool) -> void:
	var a := edge + U * 0.16
	var b := a + f * length
	_stone.quad(edge - U * 0.16, a, b, b - U * 0.32, KERB)
	_stone.top(a, b, b + n * 0.32, a + n * 0.32, KERB)
	_stone.quad(a + n * 4.0, b + n * 4.0, b + n * 4.0 - U * 0.6,
		a + n * 4.0 - U * 0.6, WALL)
	var count := roundi(length / 4.0)
	for i in count:
		var start := a + f * (length * i / count)
		var end := a + f * (length * (i + 1) / count)
		var tile := STONE if i % 2 == 0 else Color("8991a1")
		_stone.top(start + n * 0.32, start + n * 4.0, end + n * 4.0, end + n * 0.32, tile)
	if outside:
		var base := edge + n * 0.83 + U * 0.51
		_stone.beam(base, base + f * length, 0.52, 0.7, WALL)
		_stone.beam(base + U * 0.42, base + U * 0.42 + f * length, 0.34, 0.14, KERB)
		var distance := 4.0
		while distance < length:
			var reflector := base + f * distance + U * 0.11 - n * 0.268
			_panel(_lamps, reflector, f, 0.44, 0.14, Color("ff8d40"))
			distance += 12.0


func _rect(batch: Batch, center: Vector3, f: Vector3, s: Vector3, length: float,
		width: float, tint: Color) -> void:
	var u := f * length * 0.5
	var v := s * width * 0.5
	batch.top(center - u - v, center + u - v, center + u + v, center - u + v, tint)


func _panel(batch: Batch, center: Vector3, s: Vector3, width: float, height: float,
		tint: Color) -> void:
	var h := U * (height * 0.5)
	var w := s * (width * 0.5)
	batch.quad(center - w - h, center - w + h, center + w + h, center + w - h, tint)


func _crossing(p: Vector3, f: Vector3, s: Vector3) -> void:
	var crossing := p + f * 17.55 + U * 0.022
	for i in 14:
		_rect(_paint, crossing + s * ((i - 6.5) * 1.88), f, s, 3.2, 0.9, _r.WHITE)
	_rect(_paint, p + f * 20.79 - s * 6.88 + U * 0.022, f, s, 0.43, 12.66, _r.WHITE)
	for lane in 2:
		var direction := -f
		if not _connected(p, -f):
			var turn := s if lane == 0 else -s
			if not _connected(p, turn):
				turn = -turn
			direction = (turn - f).normalized()
		var center := p + f * 30.0 - s * (3.5 + lane * 7.0) + U * 0.022
		var right := Vector3(-direction.z, 0, direction.x)
		_rect(_paint, center - direction * 1.02, direction, right, 3.45, 0.45, _r.WHITE)
		var base := center + direction * 0.705
		_paint.triangle(base - right * 1.13, base + right * 1.13, center + direction * 3.25, _r.WHITE)


func _signal(p: Vector3, f: Vector3, s: Vector3) -> void:
	var foot := p + f * 15.51 - s * 15.55
	var pole := foot + U * 6.64
	var lens := pole + s * 7.64 - U * 0.77
	_stone.box(foot + U * 0.64, Vector3(0.44, 0.96, 0.44), POST)
	_stone.box(foot + U * 3.88, Vector3(0.2, 5.82, 0.2), STEEL)
	_stone.beam(pole, pole + s * 8.24, 0.21, 0.21, POST)
	_stone.beam(pole - U * 0.88, pole + s * 1.8, 0.105, 0.13, STEEL)
	_stone.box(lens, s.abs() * 0.74 + U * 1.65 + f.abs() * 0.41, POST)
	_panel(_paint, foot + f * 0.226 + U * 0.85, s, 0.43, 0.18, _r.GOLD)
	var axis := 0 if f.z != 0.0 else 1
	var face := lens + f * 0.24
	_panel(_stone, face, s, 0.37, 0.37, Color("17212b"))
	for i in 2:
		var batch := _lenses[axis * 2 + i]
		var color := LAMP_RED if i == 0 else LAMP_GREEN
		var at := face + U * (0.495 if i == 0 else -0.495)
		_panel(batch, at, s, 0.39, 0.25, color)
		for sign_y: float in [-1.0, 1.0]:
			var mid := at + U * (sign_y * 0.125)
			var outer := mid + U * (sign_y * 0.071)
			batch.quad(mid - s * 0.195, outer - s * 0.125, outer + s * 0.125, mid + s * 0.195, color)
