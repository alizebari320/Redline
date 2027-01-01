extends RefCounted
## Which plot of land holds which building. Planned once for the whole map, so
## neighbouring chunks agree; read-only afterwards.

const Plan = preload("res://world/plan.gd")
const Network = preload("res://world/network.gd")
const Terrain = preload("res://world/terrain.gd")
const Landmarks = preload("res://world/landmarks.gd")
const Stops = preload("res://vehicles/service_stops.gd")
const Coast = preload("res://world/coast.gd")
const Land = preload("res://world/coast_land.gd")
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
var _coasting := false # the plots planned now belong to Badinan Coast

## What lines the roads of each district: kind, half width, half depth, distance
## to the road edge, gap to the next, weight. The road edge includes no pavement.
const ROWS := {
	Plan.SUBURB: [["house", 11.0, 14.0, 3.3, 0.8, 10.0], ["house_wide", 14.0, 14.0, 3.3, 0.8, 5.0],
		["terrace", 17.0, 10.0, 3.3, 3.0, 2.0], ["corner_shop", 10.0, 9.0, 3.3, 4.0, 0.6]],
	Plan.MARKET: [["shops", 10.0, 9.0, 3.3, 0.6, 9.0], ["shops_wide", 15.0, 10.0, 3.3, 0.6, 5.0],
		["office", 13.0, 12.0, 4.5, 4.0, 3.0], ["plaza", 9.0, 9.0, 3.3, 1.0, 1.2]],
	Plan.PORT: [["warehouse", 21.0, 15.0, 6.0, 7.0, 6.0], ["containers", 14.0, 12.0, 6.0, 5.0, 5.0],
		["tanks", 15.0, 13.0, 6.0, 6.0, 2.0], ["factory", 24.0, 16.0, 6.0, 8.0, 2.0], ["yard_office", 9.0, 8.0, 4.5, 6.0, 1.5]],
	Plan.BEACH: [["bungalow", 10.0, 12.0, 3.3, 1.2, 9.0], ["hotel", 16.0, 13.0, 4.5, 6.0, 3.0],
		["beach_bar", 9.0, 9.0, 3.3, 3.0, 2.0], ["shops", 10.0, 9.0, 3.3, 1.0, 1.5]],
	Plan.AIRPORT: [["warehouse", 21.0, 15.0, 9.0, 40.0, 2.0], ["yard_office", 9.0, 8.0, 7.0, 40.0, 1.0]],
	Plan.FARM: [["farm", 24.0, 22.0, 9.0, 130.0, 4.0], ["barn_yard", 17.0, 15.0, 8.0, 90.0, 3.0], ["orchard", 26.0, 22.0, 8.0, 40.0, 4.0],
		["greenhouse", 16.0, 14.0, 8.0, 100.0, 1.5], ["bales", 14.0, 12.0, 8.0, 60.0, 3.0]],
	Plan.ALPINE: [["chalet", 10.0, 10.0, 7.0, 60.0, 5.0], ["cabin", 7.0, 7.0, 7.0, 50.0, 3.0], ["logs", 7.0, 5.0, 7.0, 80.0, 2.0]],
	Plan.FOREST: [["cabin", 7.0, 7.0, 7.0, 90.0, 5.0], ["logs", 7.0, 5.0, 7.0, 60.0, 3.0], ["chalet", 10.0, 10.0, 7.0, 110.0, 2.0]],
	Plan.DESERT: [["hoodoo", 5.0, 5.0, 7.0, 45.0, 5.0], ["trading_post", 12.0, 9.0, 7.0, 260.0, 0.8]],
}
const LINED := [Plan.STREET, Plan.AVENUE, Plan.COUNTRY, Plan.MOUNTAIN, Plan.DIRT]
const STEEP := {Plan.DESERT: 7.0, Plan.ALPINE: 5.0, Plan.FOREST: 4.5, Plan.FARM: 4.0}


func build(network: Network, land: Terrain) -> void:
	net = network
	terrain = land
	lots.clear()
	_chunks.clear()
	_cells.clear()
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
	_rng.seed = 90210
	_coasting = false
	for place: Array in Landmarks.PLACES:
		var pos: Vector2 = place[1]
		var height: float = place[4] if place.size() > 4 else ground(pos, place[2], deg_to_rad(place[3]))
		_add(place[0], pos, place[2], deg_to_rad(place[3]), height)
	_forecourts(false)
	for link in net.links:
		if link.kind in LINED and not link.coast:
			for side: float in [1.0, -1.0]:
				_row(link, side)
	_coast()


## Keep the ground of fuel stations and garages free, and pave it.
func _forecourts(coast: bool) -> void:
	for stop: Dictionary in Stops.PLACES:
		if maxf(absf(stop.road.x), absf(stop.road.y)) > 520.0 and stop.has("coast") == coast:
			_add("coast_" + stop.kind if coast else "forecourt", Stops.kerb_of(stop) + stop.side * 7.9, Vector2(11.0, 4.8), atan2(-stop.side.x, -stop.side.y), _road_level(stop.road) + 0.1)


# --- Badinan Coast ----------------------------------------------------------
# Planned after the older map has all its plots, with a seed of its own, so neither
# disturbs the other.

func _coast() -> void:
	_rng.seed = 73021
	_coasting = true
	for place: Array in Coast.PLACES:
		var pos: Vector2 = place[1]
		var yaw := deg_to_rad(place[3])
		_add(place[0], pos, place[2], yaw, place[4] if place.size() > 4 else ground(pos, place[2], yaw))
	_forecourts(true)
	for board: Array in Coast.SIGNS:
		_board(board)
	for joint in net.joints:
		_plates(joint)
	for link in net.links:
		if link.coast and link.kind in LINED:
			for side: float in [1.0, -1.0]:
				_coast_row(link, side)
	_thickets()


## A board for drivers on the right-hand side of a road, near the point asked for.
func _board(board: Array) -> void:
	var way: Vector2 = board[1].normalized()
	var half := Vector2(2.3, 0.5)
	for shift: float in [0.0, 6.0, -6.0, 12.0, -12.0, 18.0, -18.0]:
		var best := INF
		var road := Vector2.ZERO
		var edge := 0.0
		var go := way
		for i in net.near(board[0] + way * shift):
			var q := Geometry2D.get_closest_point_to_segment(board[0] + way * shift, net.points[i], net.points[i + 1])
			var d := q.distance_squared_to(board[0] + way * shift)
			if d < best:
				best = d
				road = q
				edge = net.halves[i]
				go = net.dirs[i] if net.dirs[i].dot(way) > 0.0 else -net.dirs[i]
		if best == INF:
			continue
		var pos := road + Vector2(-go.y, go.x) * (edge + 3.2 + half.x)
		var yaw := atan2(-go.x, -go.y)
		if _free(pos, half, yaw, 2.95):
			_add("road_sign", pos, half, yaw, maxf(ground(pos, half, yaw), _road_level(road) - 1.0))
			Coast.post(pos, board[2])
			return


## Names of the streets that meet here, on a post at one corner.
func _plates(joint: Network.Joint) -> void:
	if joint.kind != Network.CROSSING or joint.arms.size() < 3 or not (Plan.BAZAAR.grow(260.0).has_point(joint.pos) or Plan.NIZARKE.merge(Plan.MALTA).grow(20.0).has_point(joint.pos)):
		return
	var names := []
	var seen := {}
	var ways := PackedVector2Array()
	for arm: Array in joint.arms:
		var link := net.links[arm[0]]
		var i := link.first + link.count - 2 if arm[1] else link.first
		var way := -net.dirs[i] if arm[1] else net.dirs[i]
		ways.append(way)
		var key := Coast.plate(link.name)
		if not key.is_empty() and not seen.has(key):
			seen[key] = true
			names.append([key, atan2(-way.y, way.x)])
	if names.size() < 2:
		return
	for i in ways.size():
		var turn := ways[i].angle_to(ways[(i + 1) % ways.size()])
		if absf(turn) > 2.6:
			continue
		var out := ways[i].rotated(turn * 0.5)
		for k in range(8, 40):
			var pos := joint.pos + out * float(k)
			if _free(pos, Vector2(0.5, 0.5), 0.0, 3.1):
				_add("street_plate", pos, Vector2(0.5, 0.5), 0.0, maxf(ground(pos, Vector2(0.5, 0.5), 0.0), joint.height - 0.5))
				Coast.post(pos, names)
				return


func _free(pos: Vector2, half: Vector2, yaw: float, room: float) -> bool:
	for p in outline(pos, half, yaw):
		if covers(p, 0.3) or net.clearance(p) < room:
			return false
	return true


## Does this plot surround one too small to touch its outline, such as a signpost?
func _holds(pos: Vector2, half: Vector2, yaw: float) -> bool:
	for p in PackedVector2Array([pos]) + outline(pos, half, yaw):
		for lot: Lot in _cells.get(Vector2i((p / CELL).floor()), []):
			var q := (lot.pos - pos).rotated(yaw)
			var room := minf(lot.half.x, lot.half.y)
			if absf(q.x) < half.x + room and absf(q.y) < half.y + room:
				return true
	return false


func _coast_row(link: Network.Link, side: float) -> void:
	var s := link.trim_a + 3.0
	var end := link.length - link.trim_b - 3.0
	while s < end:
		var probe := net.along(link, s)
		var beside: Vector2 = Vector2(probe[0].x, probe[0].z) + net.sides[probe[2]] * side * (link.half + 14.0)
		var style := Plan.style(beside)
		var options := Coast.rows(beside, style)
		if net.decks[probe[2]] != Network.GROUND or options.is_empty():
			s += 12.0
			continue
		var wild := style == Plan.FARM
		var placed := false
		# What was drawn first, or else whatever still fits here.
		for choice: Array in [_choose(options)] + options:
			var half := Vector2(choice[1], choice[2])
			var middle := s + half.x
			if middle + half.x > end:
				continue
			var at := net.along(link, middle)
			var out: Vector2 = net.sides[at[2]].normalized() * side
			var pos := Vector2(at[0].x, at[0].z) + out * (link.half + float(choice[3]) + half.y)
			var yaw := atan2(-out.x, -out.y)
			var steep := 60.0 if choice[0] == "thicket" else (5.6 if style != Plan.MARKET or beside.x > 3700.0 else 3.0)
			var level := vacant(pos, half, yaw, 4.5 if wild else 3.1, steep)
			if level < -9.0 or Land.river_gap(pos) < half.length() + 2.0 or _holds(pos, half, yaw):
				continue
			_add(choice[0], pos, half, yaw, level if wild else maxf(level, at[0].y + 0.12))
			s = middle + half.x + float(choice[4]) * _rng.randf_range(0.7, 1.5)
			placed = true
			break
		if not placed:
			s += 5.0


## Oaks and rocks on the open slopes, away from the roads.
func _thickets() -> void:
	var step := 78.0
	var half := Vector2(15, 15)
	for x in int(Land.AREA.size.x / step):
		for y in int(Land.AREA.size.y / step):
			var pos := Land.AREA.position + Vector2(x + _rng.randf(), y + _rng.randf()) * step
			var yaw := _rng.randf() * TAU
			if Plan.style(pos) != Plan.FARM or Land.river_gap(pos) < 30.0 or Land.outside(Land.LAKE, pos) < 26.0 or Geometry2D.get_closest_point_to_segment(pos, Land.DAM[0], Land.DAM[1]).distance_to(pos) < 120.0:
				continue
			var level := vacant(pos, half, yaw, 7.0, 80.0)
			if level > -9.0:
				_add("thicket", pos, half, yaw, level)


## Fill one side of a road.
func _row(link: Network.Link, side: float) -> void:
	var s := link.trim_a + 5.0
	var end := link.length - link.trim_b - 5.0
	while s < end:
		var probe := net.along(link, s)
		var at: Vector3 = probe[0]
		var beside: Vector2 = Vector2(at.x, at.z) + net.sides[probe[2]] * side * (link.half + 16.0)
		var style := Plan.style(beside)
		if net.decks[probe[2]] != Network.GROUND or not ROWS.has(style):
			s += 12.0
			continue
		var choice := _choose(ROWS[style])
		var half := Vector2(choice[1], choice[2])
		var middle := s + half.x
		if middle + half.x > end:
			# Only something narrower still fits here.
			choice = ROWS[style][0]
			half = Vector2(choice[1], choice[2])
			middle = s + half.x
			if middle + half.x > end:
				return
		probe = net.along(link, middle)
		at = probe[0]
		var out: Vector2 = net.sides[probe[2]].normalized() * side
		var pos := Vector2(at.x, at.z) + out * (link.half + float(choice[3]) + half.y)
		var yaw := atan2(-out.x, -out.y)
		var level := vacant(pos, half, yaw, 3.15 if style in [Plan.SUBURB, Plan.MARKET, Plan.BEACH] else 4.5, STEEP.get(style, 3.0))
		if level > -9.0:
			_add(choice[0], pos, half, yaw, maxf(level, at.y + 0.12 if link.kind in [Plan.STREET, Plan.AVENUE] else -9.0))
			s = middle + half.x + float(choice[4]) * _rng.randf_range(0.8, 1.6)
		else:
			s += 7.0


func _choose(options: Array) -> Array:
	var total := 0.0
	for option: Array in options:
		total += option[5]
	var pick := _rng.randf() * total
	for option: Array in options:
		pick -= option[5]
		if pick <= 0.0:
			return option
	return options[0]


## Points round the edge of a plot, close enough together to notice a road.
static func outline(pos: Vector2, half: Vector2, yaw: float) -> PackedVector2Array:
	var x := Vector2(cos(yaw), -sin(yaw)) * half.x
	var z := Vector2(sin(yaw), cos(yaw)) * half.y
	var out := PackedVector2Array([pos])
	var nx := maxi(1, ceili(half.x / 6.0))
	var nz := maxi(1, ceili(half.y / 6.0))
	for i in nx + 1:
		var t := float(i) / nx * 2.0 - 1.0
		out.append(pos + x * t + z)
		out.append(pos + x * t - z)
	for i in range(1, nz):
		var t := float(i) / nz * 2.0 - 1.0
		out.append(pos + z * t + x)
		out.append(pos + z * t - x)
	return out


## The level for a building here, or -100 if there is no room.
func vacant(pos: Vector2, half: Vector2, yaw: float, room: float, steep: float) -> float:
	if absf(pos.x) < 515.0 + half.y and absf(pos.y) < 515.0 + half.y:
		return -100.0
	var points := outline(pos, half, yaw)
	for p in points:
		if covers(p, 0.7) or terrain.shore(p) < 12.0 or terrain.ridge_gap(p) < 9.0:
			return -100.0
	for p in points:
		if net.clearance(p) < room:
			return -100.0
	var low := INF
	var high := -INF
	for p in points:
		var h := terrain.height(p)
		low = minf(low, h)
		high = maxf(high, h)
		if high - low > steep or low < -1.0:
			return -100.0
	return high + 0.08


## Level on which a building stands: the highest ground under it.
func ground(pos: Vector2, half: Vector2, yaw: float) -> float:
	var high := -INF
	for p in outline(pos, half, yaw):
		high = maxf(high, terrain.height(p))
	return high + 0.08


func _road_level(p: Vector2) -> float:
	var best := INF
	var level := 0.0
	for i in net.near(p):
		var d := Geometry2D.get_closest_point_to_segment(p, net.points[i], net.points[i + 1]).distance_squared_to(p)
		if d < best:
			best = d
			level = net.height_at(i, p)
	return level


func _add(kind: String, pos: Vector2, half: Vector2, yaw: float, height: float) -> void:
	var lot := Lot.new()
	lot.kind = kind
	lot.pos = pos
	lot.half = half
	lot.yaw = yaw
	lot.height = height
	lot.mark = lots.size() * 7919 + 13 if not _coasting else absi(hash(Vector2i(pos * 10.0)) * 7919 + 13)
	lots.append(lot)
	var key := _chunk(pos)
	if not _chunks.has(key):
		_chunks[key] = []
	_chunks[key].append(lot)
	var reach := Vector2(half.length(), half.length()) + Vector2(4, 4)
	var a := Vector2i(((pos - reach) / CELL).floor())
	var b := Vector2i(((pos + reach) / CELL).floor())
	for x in range(a.x, b.x + 1):
		for y in range(a.y, b.y + 1):
			var cell := Vector2i(x, y)
			if not _cells.has(cell):
				_cells[cell] = []
			_cells[cell].append(lot)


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
