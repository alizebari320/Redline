extends RefCounted
## What dispatch knows about the map: where a road leads, and who can see whom.
## One graph over the original streets and the wider network, in travel direction.

const SIGHT_STEP := 9.0
## Facades stand about 3.6 m behind the kerb in the city; the country is more open.
const FACADE := 3.6
const VERGE := 9.0
const CELL := 160.0
const GRID := 49 # the first nodes are the city junctions, the only ones with signals

var nodes := PackedVector2Array()
var links: Array[PackedInt32Array] = [] # where one may drive to from a node
var degree := PackedInt32Array()
var signals := PackedInt32Array()
var places := PackedInt32Array() # nodes worth sending somebody to

var _roads
var _into: Array[PackedInt32Array] = [] # links the other way round, to look back along a one-way road
var _base := 0
var _legacy := 0
var _bins: Dictionary[Vector2i, PackedInt32Array] = {}


func _init(roads) -> void:
	_roads = roads
	_base = roads.nodes.size()
	_legacy = roads.edges.size()
	var graph: AStar2D = roads._everywhere
	var count := graph.get_point_count()
	nodes.resize(count)
	links.resize(count)
	degree.resize(count)
	_into.resize(count)
	for i in count:
		nodes[i] = graph.get_point_position(i)
		links[i] = PackedInt32Array()
		_into[i] = PackedInt32Array()
	for i in count:
		for to in graph.get_point_connections(i):
			links[i].append(to)
			_into[to].append(i)
			degree[i] += 1
			if not graph.get_point_connections(to).has(i):
				degree[to] += 1 # a one-way road still counts at its far end
	for i in GRID:
		if links[i].size() > 2:
			signals.append(i)
	# Vertices of a bend are only metres apart; keep junctions and one place per 60 m.
	for i in count:
		var key := _key(nodes[i])
		var spare := i >= _base and degree[i] < 3
		if spare:
			for other in _nearby(nodes[i]):
				if nodes[other].distance_squared_to(nodes[i]) < 60.0 * 60.0:
					spare = false
					break
			if not spare:
				continue
		if not _bins.has(key):
			_bins[key] = PackedInt32Array()
		_bins[key].append(i)
		places.append(i)


static func _key(p: Vector2) -> Vector2i:
	return Vector2i((p / CELL).floor())


func _nearby(p: Vector2) -> PackedInt32Array:
	var out := PackedInt32Array()
	var key := _key(p)
	for x in range(-1, 2):
		for y in range(-1, 2):
			out.append_array(_bins.get(key + Vector2i(x, y), PackedInt32Array()))
	return out


## True when nothing solid stands between two places on the road.
func visible(a: Vector2, b: Vector2) -> bool:
	var steps := ceili(a.distance_to(b) / SIGHT_STEP)
	for i in range(1, steps):
		var p := a.lerp(b, float(i) / steps)
		var city := absf(p.x) <= 480.0 and absf(p.y) <= 480.0
		if _roads.clearance(p) > (FACADE if city else VERGE):
			return false
	return true


## Ends of the segment below a point, in travel direction on one-way roads.
func _ends(segment: int) -> Vector2i:
	if segment < _legacy:
		return _roads.edges[segment]
	var first := _base + segment - _legacy
	return Vector2i(first, first + 1)


func lane_offset(segment: int) -> float:
	return 3.5 if segment < _legacy else maxf(0.0, _roads.Plan.KINDS[_roads.net.links[_roads.net.owner[segment - _legacy]].kind][2])


## Follow the road the way a driver heading "way" most likely will. "bend" 0 goes
## straight on at junctions; -1 and 1 prefer the first left and right turn.
## Returns [point on the centreline, direction of travel, metres to the nearest junction, segment].
func ahead(from: Vector2, way: Vector2, distance: float, bend: int = 0, hint: int = -1) -> Array:
	var segment: int = _roads.segment_at(from, hint)
	var ends := _ends(segment)
	var last := ends.x
	var next := ends.y
	var table := links
	if way.dot(nodes[next] - nodes[last]) < 0.0:
		last = ends.y
		next = ends.x
		if _roads.is_one_way(segment):
			table = _into
	var here := Geometry2D.get_closest_point_to_segment(from, nodes[last], nodes[next])
	var left := distance
	var course := nodes[last].direction_to(nodes[next])
	for guard in 160:
		var leg := here.distance_to(nodes[next])
		if leg > 0.5:
			course = here.direction_to(nodes[next])
		if left <= leg:
			var point := here + course * left
			return [point, course, _junction_gap(point, last, next), _roads.segment_at(point, segment)]
		left -= leg
		here = nodes[next]
		segment = _roads.segment_at(here, segment)
		var pick := -1
		var best := -INF
		var turned := false
		for option in table[next]:
			if option == last:
				continue
			var to := here.direction_to(nodes[option])
			if here.distance_squared_to(nodes[option]) < 0.25:
				to = course # two names for the same place at a joint
			var turn := course.angle_to(to)
			var score := -absf(turn)
			if bend != 0 and degree[next] > 2 and turn * bend > 0.8:
				score = 1.0
				turned = true
			if score > best:
				best = score
				pick = option
		if pick < 0:
			return [here, course, 0.0, segment]
		if turned:
			bend = 0
		last = next
		next = pick
	return [here, course, 0.0, segment]


## Distance to a place where roads meet, looking a little past the segment's ends.
func _junction_gap(p: Vector2, a: int, b: int) -> float:
	var gap := INF
	for pair: Vector2i in [Vector2i(a, b), Vector2i(b, a)]:
		var node := pair.x
		var before := pair.y
		for step in 8:
			var d := p.distance_to(nodes[node])
			if degree[node] > 2 or links[node].size() < 2 and degree[node] < 2:
				gap = minf(gap, d)
				break
			if d > 60.0:
				break
			var further := -1
			for option in links[node]:
				if option != before:
					further = option
			if further < 0:
				break
			# A square street corner is no place for a closure either.
			if absf(nodes[before].direction_to(nodes[node]).cross(nodes[node].direction_to(nodes[further]))) > 0.5:
				gap = minf(gap, d)
				break
			before = node
			node = further
	return gap


## Places within a ring, for search parties and reinforcements.
func around(center: Vector2, near: float, far: float) -> PackedInt32Array:
	var out := PackedInt32Array()
	var low := _key(center - Vector2(far, far))
	var high := _key(center + Vector2(far, far))
	for x in range(low.x, high.x + 1):
		for y in range(low.y, high.y + 1):
			for i in _bins.get(Vector2i(x, y), PackedInt32Array()):
				var d := nodes[i].distance_squared_to(center)
				if d >= near * near and d <= far * far:
					out.append(i)
	return out


## The direction along the road at a point which best leads towards a goal,
## never against the traffic of a one-way road.
func along(p: Vector2, goal: Vector2) -> Vector2:
	var segment: int = _roads.segment_at(p)
	var way: Vector2 = _roads.direction_of(segment)
	return way if way.dot(goal - p) >= 0.0 or _roads.is_one_way(segment) else -way


## A place in the right-hand lane at a point on the centreline.
func lane_at(p: Vector2, way: Vector2) -> Vector2:
	return _roads.confine(p + Vector2(-way.y, way.x) * lane_offset(_roads.segment_at(p)))
