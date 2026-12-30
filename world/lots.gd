extends RefCounted
## Which plot of land holds which building. Planned once for the whole map, so
## neighbouring chunks agree; read-only afterwards.

const Plan = preload("res://world/plan.gd")
const Network = preload("res://world/network.gd")
const Terrain = preload("res://world/terrain.gd")
const SIZE := 256.0
const CELL := 32.0

class Lot:
	var kind: String
	var pos: Vector2
	var yaw: float # local +Z faces the road
	var half: Vector2 # half width along the road, half depth
	var height: float
	var mark: int # seed for variations

var lots: Array[Lot] = []
var net: Network
var terrain: Terrain
var _chunks: Dictionary[Vector2i, Array] = {}
var _cells: Dictionary[Vector2i, Array] = {}
var _segments: Dictionary[Vector2i, PackedInt32Array] = {}
var _joints: Dictionary[Vector2i, Array] = {}
var _rng := RandomNumberGenerator.new()


func build(network: Network, land: Terrain) -> void:
	net = network
	terrain = land
	for i in net.points.size():
		if net.lens[i] > 0.0:
			var key := _chunk((net.points[i] + net.points[i + 1]) * 0.5)
			if not _segments.has(key):
				_segments[key] = PackedInt32Array()
			_segments[key].append(i)
	for joint in net.joints:
		var key := _chunk(joint.pos)
		if not _joints.has(key):
			_joints[key] = []
		_joints[key].append(joint)


static func _chunk(p: Vector2) -> Vector2i:
	return Vector2i((p / SIZE).floor())


func segments_in(key: Vector2i) -> PackedInt32Array:
	return _segments.get(key, PackedInt32Array())


func joints_in(key: Vector2i) -> Array:
	return _joints.get(key, [])


func in_chunk(key: Vector2i) -> Array:
	return _chunks.get(key, [])


## Inside a building plot, grown by a margin.
func covers(p: Vector2, margin := 0.0) -> bool:
	for lot: Lot in _cells.get(Vector2i((p / CELL).floor()), []):
		var q := (p - lot.pos).rotated(lot.yaw)
		if absf(q.x) < lot.half.x + margin and absf(q.y) < lot.half.y + margin:
			return true
	return false
