extends RefCounted
## What dispatch knows about the map: where a road leads, and who can see whom.
## Reads only the public graph (nodes, edges) and queries of the road network.

const SIGHT_STEP := 9.0
## Facades stand about 17.5 m from the middle of the road; beyond that a sight line is blocked.
const FACADE := 17.6

var nodes: Array[Vector2] = []
var links: Array[PackedInt32Array] = []
var junctions := PackedInt32Array() # three or more roads meet

var _roads
var _edges: Array[Vector2i] = []


func _init(roads) -> void:
	_roads = roads
	nodes.assign(roads.nodes)
	_edges.assign(roads.edges)
	links.resize(nodes.size())
	for i in nodes.size():
		links[i] = PackedInt32Array()
	for e in _edges:
		links[e.x].append(e.y)
		links[e.y].append(e.x)
	for i in nodes.size():
		if links[i].size() > 2:
			junctions.append(i)


## True when nothing solid stands between two places on the road.
func visible(a: Vector2, b: Vector2) -> bool:
	var steps := ceili(a.distance_to(b) / SIGHT_STEP)
	for i in range(1, steps):
		var p := a.lerp(b, float(i) / steps)
		if p.distance_squared_to(_roads.closest(p)) > FACADE * FACADE:
			return false
	return true


## Index of the road segment a point lies on.
func locate(p: Vector2) -> int:
	var best := INF
	var found := 0
	for i in _edges.size():
		var q := Geometry2D.get_closest_point_to_segment(p, nodes[_edges[i].x], nodes[_edges[i].y])
		var d := p.distance_squared_to(q)
		if d < best:
			best = d
			found = i
	return found


## Follow the road the way a driver heading "way" most likely will. "bend" 0 goes
## straight on at junctions; -1 and 1 prefer the first left and right turn.
## Returns [point on the centreline, direction of travel, metres to the nearest junction].
func ahead(from: Vector2, way: Vector2, distance: float, bend: int = 0) -> Array:
	var edge := _edges[locate(from)]
	var a := nodes[edge.x]
	var b := nodes[edge.y]
	var last := edge.x
	var next := edge.y
	if way.dot(b - a) < 0.0:
		last = edge.y
		next = edge.x
	var here := Geometry2D.get_closest_point_to_segment(from, a, b)
	var left := distance
	for guard in 60:
		var leg := here.distance_to(nodes[next])
		var course := nodes[last].direction_to(nodes[next])
		if left <= leg:
			var point := here + course * left
			return [point, course, _junction_gap(point, last, next)]
		left -= leg
		here = nodes[next]
		var pick := -1
		var best := -INF
		var turned := false
		for option in links[next]:
			if option == last:
				continue
			var turn := course.angle_to(here.direction_to(nodes[option]))
			var score := -absf(turn)
			if bend != 0 and links[next].size() > 2 and turn * bend > 0.8:
				score = 1.0
				turned = true
			if score > best:
				best = score
				pick = option
		if pick < 0:
			return [here, course, 0.0]
		if turned:
			bend = 0
		last = next
		next = pick
	return [here, way, 0.0]


func _junction_gap(p: Vector2, a: int, b: int) -> float:
	var gap := INF
	for node in [a, b]:
		if links[node].size() != 2 or absf(nodes[node].direction_to(nodes[links[node][0]]).cross(nodes[node].direction_to(nodes[links[node][1]]))) > 0.5:
			gap = minf(gap, p.distance_to(nodes[node]))
	return gap


## Junctions within a ring, for search parties and reinforcements.
func around(center: Vector2, near: float, far: float) -> PackedInt32Array:
	var out := PackedInt32Array()
	for i in nodes.size():
		var d := nodes[i].distance_squared_to(center)
		if d >= near * near and d <= far * far:
			out.append(i)
	return out


## The heading along the road at a point which best leads towards a goal.
func along(p: Vector2, goal: Vector2) -> Vector2:
	var e := _edges[locate(p)]
	var way := nodes[e.x].direction_to(nodes[e.y])
	return way if way.dot(goal - p) >= 0.0 else -way
