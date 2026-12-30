extends RefCounted
## Where people can walk: the pavement along every street, round the corners, and
## over the crossings. Built once from roads.gd and world/network.gd.

const Net = preload("res://world/network.gd")
const Plan = preload("res://world/plan.gd")
const OUT := 1.7 # from the kerb to the middle of the pavement
const ZEBRA := 2.9 # from the end of the road to the middle of its crossing
const KERB := 0.16

class Leg:
	var a: int # spot at each end
	var b: int
	var line := PackedVector3Array()
	var length := 0.0
	var crossing := false
	var axis := -1 # traffic axis of the road crossed, -1 without lights
	var style := 0

var spots := PackedVector3Array()
var legs: Array[Leg] = []
var at_spot: Array[PackedInt32Array] = [] # legs meeting at each spot
var _cells: Dictionary[Vector2i, PackedInt32Array] = {}
const CELL := 64.0


func _init(roads) -> void:
	var net: Net = roads.net
	var arms := {} # place -> [[bearing, half, trim, axis, key, height, paved]]
	var lights := {}
	for i in roads.nodes.size():
		arms[i] = []
	for id in roads.edges.size():
		var e: Vector2i = roads.edges[id]
		var street: bool = id < roads._mountain_start
		for end in 2:
			var here: int = e.x if end == 0 else e.y
			var there: int = e.y if end == 0 else e.x
			var way: Vector2 = roads.nodes[here].direction_to(roads.nodes[there])
			arms[here].append([way, 14.0, 14.65, _axis(way), [id, end], 0.0, street])
	for node in arms:
		lights[node] = true
	var gates := {}
	for j in net.joints.size():
		var joint := net.joints[j]
		var place: int = roads.nodes.size() + j
		if joint.kind == Net.GATE:
			place = roads.nodes.find(joint.pos)
			gates[j] = place
		else:
			arms[place] = []
			lights[place] = joint.signal_on
		for arm: Array in joint.arms:
			var link := net.links[arm[0]]
			var way := net.bearing(arm)
			var trim: float = link.trim_b if arm[1] else link.trim_a
			if joint.kind == Net.CIRCLE:
				trim = maxf(trim, 9.0)
			arms[place].append([way, link.half, maxf(trim, 1.0), _axis(way), [roads.edges.size() + link.id, int(arm[1])], joint.height, link.kind in [Plan.STREET, Plan.AVENUE]])
	var ends := {} # [road, end, side] -> spot
	for place: int in arms:
		var list: Array = arms[place]
		if list.is_empty():
			continue
		var centre: Vector2 = roads.nodes[place] if place < roads.nodes.size() else net.joints[place - roads.nodes.size()].pos
		list.sort_custom(func(p: Array, q: Array) -> bool: return p[0].angle() < q[0].angle())
		for arm: Array in list:
			if not arm[6]:
				continue
			var right := Vector2(-arm[0].y, arm[0].x)
			var pair := []
			for side: int in [-1, 1]:
				var p: Vector2 = centre + arm[0] * (arm[2] + ZEBRA) + right * side * (arm[1] + OUT)
				pair.append(_spot(Vector3(p.x, arm[5] + KERB, p.y)))
				# Sides are counted along the road, not as seen from the junction.
				ends[[arm[4][0], arm[4][1], side if arm[4][1] == 0 else -side]] = pair[-1]
			if list.size() > 2 or place >= roads.nodes.size() and net.joints[place - roads.nodes.size()].kind != Net.PLAIN:
				var leg := _leg(pair[0], pair[1], [spots[pair[0]], spots[pair[1]]])
				leg.crossing = true
				leg.axis = arm[3] if lights[place] else -1
		for i in list.size():
			var arm: Array = list[i]
			var next: Array = list[(i + 1) % list.size()]
			if list.size() < 2 or not arm[6] or not next[6]:
				continue
			var from: int = ends[[arm[4][0], arm[4][1], 1 if arm[4][1] == 0 else -1]]
			var to: int = ends[[next[4][0], next[4][1], -1 if next[4][1] == 0 else 1]]
			var corner := []
			var turn := fposmod(arm[0].angle_to(next[0]), TAU)
			if absf(turn - PI) > 0.2 and turn > PI:
				# The outside of a bend: go round it.
				var bisector: Vector2 = -(arm[0] + next[0]).normalized()
				var p: Vector2 = centre + bisector * (arm[1] + OUT) * 1.35
				corner = [Vector3(p.x, arm[5] + KERB, p.y)]
			var line: Array = [spots[from]] + corner + [spots[to]]
			if _open(net, line):
				_leg(from, to, line)
	# Pavements along the roads.
	for id in roads._mountain_start:
		for side: int in [-1, 1]:
			var a: int = ends[[id, 0, side]]
			var b: int = ends[[id, 1, side]]
			_leg(a, b, [spots[a], spots[b]])
	for link in net.links:
		for side: int in [-1, 1]:
			var a: int = ends.get([roads.edges.size() + link.id, 0, side], -1)
			var b: int = ends.get([roads.edges.size() + link.id, 1, side], -1)
			if a < 0 or b < 0:
				continue
			var from := (spots[a] - Vector3(net.points[link.first].x, 0, net.points[link.first].y)).length()
			var line := [spots[a]]
			for i in range(link.first + 1, link.first + link.count - 1):
				if net.stations[i] > from and net.stations[i] < link.length - link.trim_b - ZEBRA - 1.0:
					var p := net.points[i] + net.sides[i] * side * (link.half + OUT)
					line.append(Vector3(p.x, net.heights[i] + KERB, p.y))
			line.append(spots[b])
			if _open(net, line) and link.length > link.trim_a + link.trim_b + 14.0:
				_leg(a, b, line)
	for i in legs.size():
		var leg := legs[i]
		var middle := leg.line[leg.line.size() / 2]
		leg.style = Plan.style(Vector2(middle.x, middle.z))
		var seen := {}
		for k in range(1, leg.line.size()):
			for t in ceili(leg.line[k].distance_to(leg.line[k - 1]) / 30.0) + 1:
				var p := leg.line[k - 1].move_toward(leg.line[k], t * 30.0)
				var cell := Vector2i((Vector2(p.x, p.z) / CELL).floor())
				if not seen.has(cell):
					seen[cell] = true
					if not _cells.has(cell):
						_cells[cell] = PackedInt32Array()
					_cells[cell].append(i)


## A pavement that runs into another road or a car park is no way to walk. The margin
## leaves room for people who keep to one side, see DRIFT in world/people.gd.
static func _open(net: Net, line: Array) -> bool:
	for k in range(1, line.size()):
		for step in ceili(line[k].distance_to(line[k - 1]) / 2.0) + 1:
			var p: Vector3 = line[k - 1].move_toward(line[k], step * 2.0)
			if net.clearance(Vector2(p.x, p.z), -1, p.y) < 0.95:
				return false
	return true


static func _axis(way: Vector2) -> int:
	return 1 if absf(way.x) > absf(way.y) else 0


func _spot(p: Vector3) -> int:
	spots.append(p)
	at_spot.append(PackedInt32Array())
	return spots.size() - 1


func _leg(a: int, b: int, line: Array) -> Leg:
	var leg := Leg.new()
	leg.a = a
	leg.b = b
	leg.line = PackedVector3Array(line)
	for i in range(1, line.size()):
		leg.length += line[i].distance_to(line[i - 1])
	at_spot[a].append(legs.size())
	at_spot[b].append(legs.size())
	legs.append(leg)
	return leg


## Legs with some part within reach of a point.
func near(p: Vector2, reach: float) -> PackedInt32Array:
	var found := {}
	var low := Vector2i(((p - Vector2(reach, reach)) / CELL).floor())
	var high := Vector2i(((p + Vector2(reach, reach)) / CELL).floor())
	for x in range(low.x, high.x + 1):
		for y in range(low.y, high.y + 1):
			for id in _cells.get(Vector2i(x, y), PackedInt32Array()):
				found[id] = true
	return PackedInt32Array(found.keys())
