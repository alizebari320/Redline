extends RefCounted
## Route planning for the satnav: quickest or shortest way over every road, obeying
## one-way traffic, with the turns along it. roads.route() stays what courses use.

const Net = preload("res://world/network.gd")
const Plan = preload("res://world/plan.gd")
enum { FASTEST, SHORTEST }
const TOP := 34.0 # m/s; the quickest pace, so that weights never fall below 1
const CORNER := 0.7 # radians that count as a turn
const TURNING_BACK := 140.0 # metres worth driving to avoid turning round

class Trip:
	var points := PackedVector2Array()
	var stations := PackedFloat32Array() # metres from the start to each point
	var seconds := PackedFloat32Array() # and the time it takes
	var turns: Array[Dictionary] = [] # {kind, side, station, road, exit}
	var length: float:
		get: return stations[-1] if not stations.is_empty() else 0.0
	var time: float:
		get: return seconds[-1] if not seconds.is_empty() else 0.0

var _roads
var _graphs: Array[AStar2D] = [null, null]
var _pace := PackedFloat32Array() # m/s an ordinary driver averages, by graph point
var _joint := PackedInt32Array() # joint at a graph point, or -1


func _init(roads) -> void:
	_roads = roads


## The graph is a copy of the one in roads.gd, with its own weights.
func _graph(mode: int) -> AStar2D:
	if _graphs[mode]:
		return _graphs[mode]
	var source: AStar2D = _roads._everywhere
	var base: int = _roads.nodes.size()
	var net: Net = _roads.net
	if _pace.is_empty():
		_pace.resize(base + net.points.size() + 2)
		_joint.resize(_pace.size())
		_joint.fill(-1)
		for id in base:
			# Lights every 160 m, against an open road over the ridge.
			_pace[id] = 9.5 if absf(_roads.nodes[id].y) <= 480.0 else 15.0
		for i in net.points.size():
			var link := net.links[net.owner[i]]
			var share := 0.92
			match link.kind:
				Plan.AVENUE, Plan.STREET: share = 0.62
				Plan.ROUNDABOUT, Plan.RAMP, Plan.DIRT: share = 0.75
				Plan.LOT, Plan.CIRCUIT: share = 0.15
			_pace[base + i] = clampf(link.limit / 3.6 * share, 2.0, TOP)
		_pace[-1] = 9.0
		_pace[-2] = 9.0
		for j in net.joints.size():
			for arm: Array in net.joints[j].arms:
				var link := net.links[arm[0]]
				_joint[base + link.first + (link.count - 1 if arm[1] else 0)] = j
			if net.joints[j].kind == Net.GATE:
				_joint[_roads.nodes.find(net.joints[j].pos)] = j
	var graph := AStar2D.new()
	graph.reserve_space(source.get_point_count() + 2)
	for id in source.get_point_ids():
		var weight := TOP / _pace[id] if mode == FASTEST else 1.0
		if mode == SHORTEST and id >= base and net.links[net.owner[id - base]].kind in [Plan.LOT, Plan.CIRCUIT]:
			weight = 6.0 # never a short cut across a car park
		graph.add_point(id, source.get_point_position(id), weight)
	for id in source.get_point_ids():
		for other in source.get_point_connections(id):
			graph.connect_points(id, other, false)
	_graphs[mode] = graph
	return graph


## "heading" is where the car points, or zero; it avoids needless turning round.
func plan(a: Vector2, b: Vector2, mode := FASTEST, hint_a := -1, hint_b := -1, heading := Vector2.ZERO) -> Trip:
	var from: int = _roads.segment_at(a, hint_a)
	var to: int = _roads.segment_at(b, hint_b)
	var start: Vector2 = _roads._snap(a, from)
	var finish: Vector2 = _roads._snap(b, to)
	if start.is_equal_approx(finish):
		return _measure(PackedInt32Array(), PackedVector2Array([start]))
	var way: Vector2 = _roads.direction_of(from)
	if from == to and (not _roads.is_one_way(from) or (finish - start).dot(way) > 0.0):
		var graph := _graph(mode) # fills the pace table
		var size := graph.get_point_count()
		return _measure(PackedInt32Array([_ends(from).y, _ends(from).y] if size else []), PackedVector2Array([start, finish]))
	var graph := _graph(mode)
	var s: int = _pace.size() - 2
	var t := s + 1
	graph.add_point(s, start)
	graph.add_point(t, finish)
	var goal := _ends(to)
	graph.connect_points(goal.x, t, false)
	if not _roads.is_one_way(to):
		graph.connect_points(goal.y, t, false)
	var exits := _ends(from)
	var best := PackedInt64Array()
	var best_cost := INF
	for id in ([exits.y] if _roads.is_one_way(from) else [exits.y, exits.x]):
		graph.connect_points(s, id, false)
		var ids := graph.get_id_path(s, t)
		graph.disconnect_points(s, id, false)
		if ids.is_empty():
			continue
		var cost := 0.0
		for i in range(1, ids.size()):
			cost += graph.get_point_position(ids[i - 1]).distance_to(graph.get_point_position(ids[i])) * graph.get_point_weight_scale(ids[i])
		if heading != Vector2.ZERO and heading.dot(graph.get_point_position(id) - start) < 0.0:
			cost += TURNING_BACK * (TOP / _pace[id] if mode == FASTEST else 1.0)
		if cost < best_cost:
			best_cost = cost
			best = ids
	var line := PackedVector2Array()
	var kept := PackedInt32Array()
	for id in best:
		var p := graph.get_point_position(id)
		if line.is_empty() or p.distance_squared_to(line[-1]) > 0.01:
			line.append(p)
			kept.append(id)
	graph.remove_point(t)
	graph.remove_point(s)
	return _measure(kept, line)


## Graph points at the two ends of a road segment; y is the forward one.
func _ends(id: int) -> Vector2i:
	if id < _roads._legacy:
		return _roads.edges[id]
	var first: int = _roads.nodes.size() + id - _roads._legacy
	return Vector2i(first, first + 1)


func _link(id: int) -> int:
	var i: int = id - _roads.nodes.size()
	return _roads.net.owner[i] if i >= 0 and i < _roads.net.points.size() else -1


func _measure(ids: PackedInt32Array, line: PackedVector2Array) -> Trip:
	var trip := Trip.new()
	trip.points = line
	trip.stations.append(0.0)
	trip.seconds.append(0.0)
	for i in range(1, line.size()):
		var leg := line[i].distance_to(line[i - 1])
		trip.stations.append(trip.stations[-1] + leg)
		trip.seconds.append(trip.seconds[-1] + leg / _pace[ids[i]])
	if line.size() > 1:
		_find_turns(trip, ids)
	trip.turns.append({"kind": "arrive", "side": 0, "station": trip.length, "road": "", "exit": 0})
	return trip


func _find_turns(trip: Trip, ids: PackedInt32Array) -> void:
	var net: Net = _roads.net
	var base: int = _roads.nodes.size()
	var points := trip.points
	var circling := {}
	for i in range(1, ids.size() - 1):
		var before := _link(ids[i])
		var after := _link(ids[i + 1]) if i + 1 < ids.size() - 1 else before
		if i + 1 == ids.size() - 1:
			# The last leg may leave a joint by another road than the one it came on.
			after = before
		var station := trip.stations[i]
		if not circling.is_empty():
			if after >= 0 and net.links[after].kind == Plan.ROUNDABOUT:
				var j := _joint[ids[i]]
				if j >= 0 and j != circling.joint:
					circling.joint = j
					circling.exit += int(_leads_out(j))
				continue
			circling.exit += int(_joint[ids[i]] != circling.joint and _leads_out(_joint[ids[i]]))
			var side := _side(points, trip.stations, circling.station, station)
			trip.turns.append({"kind": "roundabout", "side": side, "station": circling.station, "road": _name(after, points, i), "exit": maxi(1, circling.exit)})
			circling = {}
			continue
		if after >= 0 and after != before and net.links[after].kind == Plan.ROUNDABOUT:
			circling = {"station": station, "exit": 0, "joint": _joint[ids[i]]}
			continue
		if ids[i] < base and (ids[i - 1] < base or i == 1) and (ids[i + 1] < base or i + 1 == ids.size() - 1):
			# Original streets: junctions are single points.
			var bend := (points[i] - points[i - 1]).angle_to(points[i + 1] - points[i])
			if absf(bend) > CORNER:
				trip.turns.append({"kind": "turn", "side": signi(roundi(signf(bend))), "station": station, "road": _name(-1, points, i + 1), "exit": 0})
			continue
		if before == after or trip.turns.size() > 0 and station - trip.turns[-1].station < 1.0:
			continue
		var old := net.links[before].kind if before >= 0 else -1
		var new := net.links[after].kind if after >= 0 else -1
		if new == Plan.RAMP and old != Plan.RAMP:
			trip.turns.append({"kind": "exit" if old == Plan.HIGHWAY else "ramp", "side": 1, "station": station, "road": net.links[after].name, "exit": 0})
		elif new == Plan.HIGHWAY and old == Plan.RAMP:
			trip.turns.append({"kind": "merge", "side": -1, "station": station, "road": net.links[after].name, "exit": 0})
		else:
			var bend := (points[i] - _back(points, i, 18.0)).angle_to(_on(points, i, 18.0) - points[i])
			if absf(bend) > CORNER and _choices(ids[i]) > 2:
				trip.turns.append({"kind": "turn", "side": 1 if bend > 0.0 else -1, "station": station, "road": _name(after, points, i + 1), "exit": 0})


func _choices(id: int) -> int:
	return _roads.net.joints[_joint[id]].arms.size() + (3 if _roads.net.joints[_joint[id]].kind == Net.GATE else 0) if _joint[id] >= 0 else 0


## A joint of a roundabout by which traffic can leave it.
func _leads_out(joint: int) -> bool:
	if joint < 0:
		return false
	for arm: Array in _roads.net.joints[joint].arms:
		var link: Net.Link = _roads.net.links[arm[0]]
		if link.kind != Plan.ROUNDABOUT and not (link.one_way and arm[1]):
			return true
	return false


func _name(link: int, points: PackedVector2Array, i: int) -> String:
	if link >= 0:
		return _roads.net.links[link].name
	return _roads.road_name(_roads.segment_at(points[mini(i, points.size() - 1)]))


static func _back(points: PackedVector2Array, i: int, reach: float) -> Vector2:
	var k := i
	while k > 0 and points[k].distance_to(points[i]) < reach:
		k -= 1
	return points[k]


static func _on(points: PackedVector2Array, i: int, reach: float) -> Vector2:
	var k := i
	while k < points.size() - 1 and points[k].distance_to(points[i]) < reach:
		k += 1
	return points[k]


## Which way a roundabout is left, compared with the way in.
static func _side(points: PackedVector2Array, stations: PackedFloat32Array, from: float, to: float) -> int:
	var a := maxi(1, stations.bsearch(from))
	var b := mini(points.size() - 2, stations.bsearch(to))
	var bend := (points[a] - _back(points, a, 25.0)).angle_to(_on(points, b, 25.0) - points[b])
	return 0 if absf(bend) < 0.6 else (1 if bend > 0.0 else -1)
