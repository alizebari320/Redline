extends RefCounted
## Every road outside the original city as short straight segments with height,
## width and class. Built once from world/plan.gd; read-only afterwards, so the
## chunk builders may use it from worker threads. roads.gd adds the hot queries.

const Plan = preload("res://world/plan.gd")
const Land = preload("res://world/coast_land.gd")
const GRID := 32.0
const RAMP_HALF := 5.0
const REACH := 72.0 # the grid lists every segment this close to a cell

enum { GROUND, BRIDGE, TUNNEL, FRAME } # FRAME: a floor or ramp inside a building
## Joint kinds: how the arms at a node meet.
enum { PLAIN, CROSSING, MERGE, GATE, CIRCLE }

class Link:
	var id: int
	var kind: int
	var name: String
	var half: float
	var limit: float
	var a: int # joint at each end
	var b: int
	var one_way := false
	var first: int # vertex and segment index of the first point
	var count: int # points; there are count - 1 segments
	var length: float
	var trim_a := 0.0 # paving belongs to the joint this far in
	var trim_b := 0.0
	var box: Rect2
	var lanes: int # each way
	var priority: int
	var garage := -1 # storey of a multi-storey car park
	var roofed := false # another storey above
	var coast := false # one of the roads of Badinan Coast
	var stone := false # its bridges stand on stone arches
	var side_path := -1 # carriageway number for the ring

class Joint:
	var pos: Vector2
	var height: float
	var kind := PLAIN
	var arms := [] # [link id, true at its end], sorted by bearing
	var signal_on := false
	var halt := PackedInt32Array() # links whose drivers find a stop sign here
	var key := ""
	var radius := 0.0 # roundabouts only
	var center := Vector2.INF

var links: Array[Link] = []
var joints: Array[Joint] = []
# One entry per point. Segment i runs from point i to i + 1.
var points := PackedVector2Array()
var heights := PackedFloat32Array()
var sides := PackedVector2Array() # mitred right-hand vector
var stations := PackedFloat32Array() # metres along the link
var halves := PackedFloat32Array()
var decks := PackedByteArray()
var owner := PackedInt32Array()
var dirs := PackedVector2Array()
var lens := PackedFloat32Array() # 0 for the entry after a link's last segment
var alone := PackedByteArray() # 1 when no other road touches this one here
var grid: Dictionary[Vector2i, PackedInt32Array] = {}
## Closed circles for the islands: joint positions share these.
var circles: Array[Dictionary] = []
var ring_paths: Array[PackedInt32Array] = [PackedInt32Array(), PackedInt32Array()]

## The same arrays as the land was first shaped from, before Badinan Coast grew:
## world/terrain.gd needs them so that the rest of the map keeps its exact ground.
var survey := {}

var _names: Dictionary[String, int] = {}
var _arms: Dictionary[String, Array] = {} # roundabout arms waiting for their circle


func build() -> void:
	for i in Plan.ROADS.size():
		var road: Array = Plan.ROADS[i]
		var from := links.size()
		_road(road[0], road[1], road[2], road[3])
		for link: Link in links.slice(from):
			link.coast = i >= Plan.ROADS.size() - Plan.BAZAAR_ROADS
	_highway()
	for data: Dictionary in Plan.GARAGES:
		_garage(data)
	for key: String in _arms:
		_circle(key)
	_coast()
	for link in links:
		for end in [false, true]:
			joints[link.b if end else link.a].arms.append([link.id, end])
	_index()
	for joint in joints:
		_join(joint)
	_mark_alone()
	_stop_signs()


## A few minor roads meet a bigger one without lights and with a poor view: there
## a stop sign replaces the triangle. Every third such junction gets one.
func _stop_signs() -> void:
	var found := 0
	for joint in joints:
		if joint.kind != CROSSING or joint.signal_on:
			continue
		var top := 0
		var roads := 0
		for arm: Array in joint.arms:
			if links[arm[0]].kind != Plan.LOT:
				roads += 1
				top = maxi(top, links[arm[0]].priority)
		if roads < 3:
			continue
		var minor := PackedInt32Array()
		for arm: Array in joint.arms:
			var link := links[arm[0]]
			if link.priority < top and link.kind in [Plan.STREET, Plan.COUNTRY, Plan.SERVICE] and link.garage < 0 and link.length > 60.0:
				minor.append(link.id)
		if minor.is_empty():
			continue
		if found % 3 == 0:
			joint.halt = minor
		found += 1


# --- Badinan Coast --------------------------------------------------------

## Roads added after everything else was numbered. They only ever append: a new
## road that meets an older one between its junctions divides it in place.
func _coast() -> void:
	survey = {"points": points.duplicate(), "heights": heights.duplicate(), "lens": lens.duplicate(), "decks": decks.duplicate()}
	_extend(Plan.COAST_JOINS, Plan.COAST_ROADS)
	_extend(Plan.EAST_JOINS, Plan.EAST_ROADS)
	# Whatever crosses the river does so on a bridge.
	for i in points.size():
		if lens[i] > 0.0 and links[owner[i]].coast and Land.river_gap(points[i].lerp(points[i + 1], 0.5)) < lens[i] * 0.5 + 5.0:
			decks[i] = BRIDGE


func _extend(places: Array, roads: Array) -> void:
	var known := _arms.keys()
	for key: String in places:
		_divide(key)
	var from := links.size()
	for road: Array in roads:
		_road(road[0], road[1], road[2], road[3])
	for key: String in _arms:
		if key not in known:
			_circle(key)
	for link: Link in links.slice(from):
		link.coast = true


const LEVEL := 16.0 # a junction on a slope is level this far out
const EASE := 60.0 # and the slope is made up over this length
const STEP := 39.0 # longest gap between points

## Cut an existing road at a place of Plan.NODES. Two neighbouring points move onto
## the new junction, those around them close the gaps, and a link for the far part is
## appended: every link, segment and junction keeps its number.
func _divide(key: String) -> void:
	var node: Vector3 = Plan.NODES[key]
	var p := Vector2(node.x, node.z)
	var best := -1
	var gap := 6.0
	for i in points.size():
		if lens[i] <= 0.0 or not links[owner[i]].coast:
			continue
		var d := p.distance_to(Geometry2D.get_closest_point_to_segment(p, points[i], points[i + 1]))
		if d < gap:
			gap = d
			best = i
	assert(best >= 0) # there is a road to divide
	var link := links[owner[best]]
	var last := link.first + link.count - 1
	var cut := stations[best] + (p - points[best]).dot(dirs[best])
	# The road as it was, to move points along.
	var line := points.slice(link.first, last + 1)
	var level := heights.slice(link.first, last + 1)
	var along := stations.slice(link.first, last + 1)
	var at := _on(line, along, level, cut)
	var steep := absf(_on(line, along, level, cut + 12.0).y - _on(line, along, level, cut - 12.0).y) > 0.96
	# Which two points to take: those that leave the most even road.
	var k := 0
	var moved := PackedFloat32Array()
	gap = INF
	for choice in range(maxi(1, best - link.first - 3), mini(link.count - 3, best - link.first + 3) + 1):
		var tried := _spread(along, cut, choice, LEVEL if steep else STEP)
		var worst := 0.0
		for i in tried.size() - 1:
			worst = maxf(worst, tried[i + 1] - tried[i])
		if worst < gap - 0.01:
			gap = worst
			k = choice + link.first
			moved = tried
	for i in moved.size():
		var s := moved[i]
		if steep and absf(s - cut) < LEVEL + EASE:
			var far := _on(line, along, level, cut + (LEVEL + EASE) * signf(s - cut)).y
			heights[link.first + i] = lerpf(at.y, far, maxf(0.0, absf(s - cut) - LEVEL) / EASE)
		elif absf(s - along[i]) > 0.01:
			heights[link.first + i] = _on(line, along, level, s).y
		if absf(s - along[i]) > 0.01:
			var to := _on(line, along, level, s)
			points[link.first + i] = Vector2(to.x, to.z)
	var rest := Link.new()
	for property: String in ["kind", "name", "half", "limit", "one_way", "lanes", "priority", "b", "coast", "stone"]:
		rest.set(property, link.get(property))
	rest.id = links.size()
	rest.first = k + 1
	rest.count = last - k
	link.count = k - link.first + 1
	links.append(rest)
	var joint := _add_joint(Vector2(at.x, at.z), at.y, CROSSING)
	joints[joint].key = key
	joints[joint].signal_on = key in Plan.SIGNALS
	_names[key] = joint
	link.b = joint
	rest.a = joint
	for i in range(rest.first, last + 1):
		owner[i] = rest.id
	_measure(link)
	_measure(rest)


## Stations for the points of a road when number k and the next one move to "cut".
static func _spread(along: PackedFloat32Array, cut: float, k: int, first: float) -> PackedFloat32Array:
	var out := along.duplicate()
	for way: int in [-1, 1]:
		var i := k if way < 0 else k + 1
		out[i] = cut
		var s := 0.0
		var end := 0 if way < 0 else along.size() - 1
		i += way
		while i != end:
			var old := (along[i] - cut) * way
			# Near enough to the last point, and to the end for the points that are left.
			var least := maxf(s + 4.0, absf(along[end] - cut) - absi(end - i) * STEP)
			s = minf(maxf(old, least), s + (first if s == 0.0 else STEP))
			out[i] = cut + s * way
			if s > old - 0.01 and s < old + 0.01 and s > LEVEL:
				break
			i += way
	return out


static func _on(line: PackedVector2Array, along: PackedFloat32Array, level: PackedFloat32Array, s: float) -> Vector3:
	var i := clampi(along.bsearch(s, false) - 1, 0, line.size() - 2)
	var t := clampf((s - along[i]) / maxf(0.001, along[i + 1] - along[i]), 0.0, 1.0)
	var p := line[i].lerp(line[i + 1], t)
	return Vector3(p.x, lerpf(level[i], level[i + 1], t), p.y)


## Where a junction is: one on a divided road takes the height of that road.
func _at(key: String) -> Vector3:
	if _names.has(key):
		var joint := joints[_names[key]]
		return Vector3(joint.pos.x, joint.height, joint.pos.y)
	return Plan.NODES[key]


# --- Shape ---------------------------------------------------------------

func _joint(key: String) -> int:
	if _names.has(key):
		return _names[key]
	var at: Vector3 = Plan.NODES[key]
	var i := _add_joint(Vector2(at.x, at.z), at.y, GATE if key.begins_with("city_") else CROSSING)
	joints[i].key = key
	joints[i].signal_on = key in Plan.SIGNALS
	_names[key] = i
	return i


func _add_joint(p: Vector2, h: float, kind: int) -> int:
	var joint := Joint.new()
	joint.pos = p
	joint.height = h
	joint.kind = kind
	joints.append(joint)
	return joints.size() - 1


func _road(kind: int, label: String, chain: Array, options: Dictionary) -> void:
	var run: Array = []
	var from := ""
	for item: Variant in chain:
		if item is String and not item.begins_with("~"):
			var at := _at(item)
			run.append(at)
			if run.size() > 1:
				_stretch(kind, label, run, from, item, options)
				run = [at]
			from = item
		else:
			run.append(item)
	if run.size() > 1:
		_stretch(kind, label, run, from, "", options)


## One road between two junctions.
func _stretch(kind: int, label: String, run: Array, from: String, to: String, options: Dictionary) -> void:
	if kind == Plan.LOT:
		# A short drive leads in; the car park itself is one very wide road.
		var gate := _add_joint(Vector2(run[1].x, run[1].z), run[1].y, PLAIN)
		_link(Plan.STREET, label, [run[0], run[1]], _joint(from), gate, {})
		var tail := _joint(to) if to else _add_joint(Vector2(run[-1].x, run[-1].z), run[-1].y, PLAIN)
		_link(kind, label, run.slice(1), gate, tail, options)
		return
	var ends := [from, to]
	var ids := [-1, -1]
	for i in 2:
		var key: String = ends[i]
		if key in Plan.ROUNDABOUTS:
			# Stop at the circle, on the bearing the road arrives with.
			var hub: Vector3 = Plan.NODES[key]
			var next: Vector3 = run[1] if i == 0 else run[-2]
			var out := Vector2(next.x - hub.x, next.z - hub.z).normalized()
			var p := Vector2(hub.x, hub.z) + out * float(Plan.ROUNDABOUTS[key])
			ids[i] = _add_joint(p, hub.y, CIRCLE)
			joints[ids[i]].key = key
			joints[ids[i]].center = Vector2(hub.x, hub.z)
			joints[ids[i]].radius = Plan.ROUNDABOUTS[key]
			run[0 if i == 0 else -1] = Vector3(p.x, hub.y, p.y)
			if not _arms.has(key):
				_arms[key] = []
			_arms[key].append(ids[i])
		elif key:
			ids[i] = _joint(key)
		else:
			ids[i] = _add_joint(Vector2(run[-1].x, run[-1].z), run[-1].y, PLAIN)
	_link(kind, label, run, ids[0], ids[1], options)


func _circle(key: String) -> void:
	var hub: Vector3 = Plan.NODES[key]
	var center := Vector2(hub.x, hub.z)
	var radius: float = Plan.ROUNDABOUTS[key]
	var ids: Array = _arms[key]
	# Traffic circulates anticlockwise seen from above, z pointing down the map.
	ids.sort_custom(func(a, b): return (joints[a].pos - center).angle() > (joints[b].pos - center).angle())
	circles.append({"pos": center, "height": hub.y, "radius": radius, "key": key})
	for i in ids.size():
		var a: int = ids[i]
		var b: int = ids[(i + 1) % ids.size()]
		var start := (joints[a].pos - center).angle()
		var sweep := fposmod(start - (joints[b].pos - center).angle(), TAU)
		if sweep < 0.01:
			sweep = TAU
		var steps := maxi(2, ceili(sweep / deg_to_rad(12.0)))
		var line := PackedVector2Array()
		for k in steps + 1:
			line.append(center + Vector2.from_angle(start - sweep * k / steps) * radius)
		line[0] = joints[a].pos
		line[steps] = joints[b].pos
		var level := PackedFloat32Array()
		level.resize(line.size())
		level.fill(hub.y)
		var link := _store(Plan.ROUNDABOUT, "Roundabout", line, level, PackedByteArray(), a, b, {"one_way": true})
		# True tangents keep the ring smooth across the arms.
		for k in line.size():
			var out := (line[k] - center).normalized()
			sides[link.first + k] = out / cos(sweep / steps * 0.5)


func _link(kind: int, label: String, run: Array, a: int, b: int, options: Dictionary) -> Link:
	var shape := smooth(run, options.get("r", Plan.KINDS[kind][7]), false)
	var line: PackedVector2Array = shape[0]
	var level := _profile(line, shape[1], 0.0 if kind == Plan.LOT else 24.0)
	return _store(kind, label, line, level, shape[2], a, b, options)


## Round the corners of a control polygon with arcs. Returns the points, the
## height controls as Vector2(station, height) and a structure per segment.
static func smooth(run: Array, radius: float, closed: bool) -> Array:
	var corners: Array[Vector3] = []
	var marks: Dictionary[int, int] = {}
	for item: Variant in run:
		if item is String:
			marks[corners.size() - 1] = ["~ground", "~bridge", "~tunnel"].find(item)
		else:
			corners.append(item)
	var n := corners.size()
	var line := PackedVector2Array()
	var controls := PackedVector2Array()
	var structure := PackedByteArray()
	var station := 0.0
	var deck := GROUND
	if closed and marks.has(n - 1):
		deck = marks[n - 1] as int
	for i in n + (1 if closed else 0):
		var c := corners[i % n]
		var p := Vector2(c.x, c.z)
		var arc := PackedVector2Array([p])
		if closed or (i > 0 and i < n - 1):
			var before := corners[posmod(i - 1, n)]
			var after := corners[(i + 1) % n]
			var into := Vector2(before.x, before.z).direction_to(p)
			var out := p.direction_to(Vector2(after.x, after.z))
			var angle := into.angle_to(out)
			if absf(angle) > 0.004:
				var room := minf(p.distance_to(Vector2(before.x, before.z)), p.distance_to(Vector2(after.x, after.z))) * 0.49
				var cut := minf(radius * tan(absf(angle) * 0.5), room)
				var r := cut / tan(absf(angle) * 0.5)
				var start := p - into * cut
				var hub := start + into.orthogonal() * -r * signf(angle)
				var steps := maxi(1, ceili(absf(angle) / deg_to_rad(4.0 if radius > 200.0 else 7.5)))
				arc.clear()
				for k in steps + 1:
					arc.append(hub + (start - hub).rotated(angle * k / steps))
		# Straight part since the previous corner.
		if not line.is_empty():
			var last := line[-1]
			var gap := last.distance_to(arc[0])
			var steps := maxi(1, ceili(gap / 32.0))
			for k in range(1, steps + 1):
				if gap > 0.05:
					line.append(last.lerp(arc[0], float(k) / steps))
					structure.append(deck)
					station += gap / steps
		else:
			line.append(arc[0])
		var middle := station
		for k in range(1, arc.size()):
			station += arc[k - 1].distance_to(arc[k])
			line.append(arc[k])
			structure.append(deck)
		middle = (middle + station) * 0.5
		controls.append(Vector2(middle, c.y))
		if marks.has(i % n):
			deck = marks[i % n] as int
	if closed:
		# The walk visited the first corner twice: keep it from the end only.
		var seam := 0
		while line[seam].distance_to(line[-1]) > 0.05 and seam < 80:
			seam += 1
		controls.remove_at(0)
		var skip := 0.0
		for k in seam:
			skip += line[k].distance_to(line[k + 1])
		line = line.slice(seam)
		structure = structure.slice(seam)
		for k in controls.size():
			controls[k].x -= skip
	return [line, controls, structure]


## Smooth monotone heights through the controls, level for "flat" metres at both ends.
static func _profile(line: PackedVector2Array, controls: PackedVector2Array, flat: float) -> PackedFloat32Array:
	var length := 0.0
	for i in range(1, line.size()):
		length += line[i - 1].distance_to(line[i])
	var knots := PackedVector2Array()
	flat = minf(flat, length * 0.2)
	knots.append(Vector2(0.0, controls[0].y))
	if flat > 0.0:
		knots.append(Vector2(flat, controls[0].y))
	for c in controls.slice(1, -1):
		if c.x > knots[-1].x + 6.0 and c.x < length - flat - 6.0:
			knots.append(c)
	if flat > 0.0:
		knots.append(Vector2(length - flat, controls[-1].y))
	knots.append(Vector2(length, controls[-1].y))
	return hermite(line, knots, false)


## Monotone cubic interpolation, so a road never dips below or rises above its controls.
static func hermite(line: PackedVector2Array, knots: PackedVector2Array, periodic: bool) -> PackedFloat32Array:
	var n := knots.size()
	var grade := PackedFloat32Array()
	for i in n - 1:
		grade.append((knots[i + 1].y - knots[i].y) / maxf(0.01, knots[i + 1].x - knots[i].x))
	var slope := PackedFloat32Array()
	for i in n:
		var before := grade[i - 1] if i > 0 else (grade[n - 2] if periodic else 0.0)
		var after := grade[i] if i < n - 1 else (grade[0] if periodic else 0.0)
		slope.append(0.0 if before * after <= 0.0 else 2.0 * before * after / (before + after))
	var out := PackedFloat32Array()
	var s := 0.0
	var k := 0
	for i in line.size():
		if i > 0:
			s += line[i - 1].distance_to(line[i])
		while k < n - 2 and s > knots[k + 1].x:
			k += 1
		var w := knots[k + 1].x - knots[k].x
		var t := clampf((s - knots[k].x) / maxf(0.01, w), 0.0, 1.0)
		var tt := t * t
		var ttt := tt * t
		out.append((2.0 * ttt - 3.0 * tt + 1.0) * knots[k].y + (ttt - 2.0 * tt + t) * w * slope[k]
			+ (3.0 * tt - 2.0 * ttt) * knots[k + 1].y + (ttt - tt) * w * slope[k + 1])
	return out


func _store(kind: int, label: String, line: PackedVector2Array, level: PackedFloat32Array,
		structure: PackedByteArray, a: int, b: int, options: Dictionary) -> Link:
	var link := Link.new()
	var data: Array = Plan.KINDS[kind]
	link.id = links.size()
	link.kind = kind
	link.name = label
	link.half = options.get("half", data[0])
	link.lanes = 1 if kind == Plan.AVENUE and link.half < 14.0 else data[1]
	link.limit = data[4]
	link.one_way = options.get("one_way", kind in [Plan.HIGHWAY, Plan.RAMP, Plan.ROUNDABOUT])
	link.priority = [2, 4, 6, 1, 3, 3, 0, 5, 1, 0, 0][kind]
	link.a = a
	link.b = b
	link.first = points.size()
	link.count = line.size()
	link.stone = options.get("stone", false)
	for i in line.size():
		points.append(line[i])
		heights.append(level[i])
		sides.append(Vector2.ZERO)
		stations.append(0.0)
		halves.append(link.half)
		decks.append(structure[i] if i < structure.size() else GROUND)
		owner.append(link.id)
		dirs.append(Vector2.ZERO)
		lens.append(0.0)
	_measure(link)
	links.append(link)
	return link


## Everything about a link that follows from its points.
func _measure(link: Link) -> void:
	var station := 0.0
	var n := link.count
	var line := points.slice(link.first, link.first + n)
	link.box = Rect2(line[0], Vector2.ZERO)
	for i in n:
		var into := line[maxi(i - 1, 0)].direction_to(line[i])
		var out := line[i].direction_to(line[mini(i + 1, n - 1)])
		var tangent := (into + out).normalized()
		var stretch := 1.0 / maxf(0.5, maxf(tangent.dot(into), tangent.dot(out)))
		if i > 0:
			station += line[i - 1].distance_to(line[i])
		sides[link.first + i] = Vector2(-tangent.y, tangent.x) * stretch
		stations[link.first + i] = station
		dirs[link.first + i] = out
		lens[link.first + i] = line[i].distance_to(line[i + 1]) if i < n - 1 else 0.0
		link.box = link.box.expand(line[i])
	link.length = station


## Floors one above the other, and a ramp from the far end of each back to the near
## end of the next. Ramps leave and arrive level, inside the ends of the floors.
func _garage(data: Dictionary) -> void:
	var near: Vector3 = data.at
	var way: Vector2 = data.way
	var right := Vector2(-way.y, way.x)
	var far := Vector2(near.x, near.z) + way * float(data.long)
	var turn: float = data.half + 11.0 # from the end of a floor to the bend of its ramp
	var out: float = data.half + RAMP_HALF + 2.0 # from the floor's middle to the ramp's
	var here := _add_joint(Vector2(near.x, near.z), near.y, PLAIN)
	_link(Plan.STREET, data.name, [Plan.NODES[data.from], near], _joint(data.from), here, {})
	for level: int in data.levels:
		var h := near.y + level * float(data.rise)
		var there := _add_joint(far, h, PLAIN)
		var parts := [_link(Plan.LOT, data.name, [Vector3(near.x, h, near.z), Vector3(far.x, h, far.y)], here, there, {"half": data.half})]
		if level < data.levels - 1:
			var up: float = h + float(data.rise)
			here = _add_joint(Vector2(near.x, near.z), up, PLAIN)
			var a := far + way * turn
			var b := a + right * out
			var d := Vector2(near.x, near.z) - way * turn
			var c := d + right * out
			parts.append(_link(Plan.SERVICE, data.name, [Vector3(far.x, h, far.y), Vector3(a.x, h, a.y), Vector3(b.x, h, b.y),
				Vector3(c.x, up, c.y), Vector3(d.x, up, d.y), Vector3(near.x, up, near.z)], there, here, {"half": RAMP_HALF, "r": 11.5}))
		for link: Link in parts:
			link.garage = level
			link.roofed = level < data.levels - 1 and (link.kind == Plan.LOT or level < data.levels - 2)
			link.limit = 20.0
			if level > 0 or link.kind != Plan.LOT:
				for i in range(link.first, link.first + link.count):
					decks[i] = FRAME


# --- The ring highway -----------------------------------------------------

func _highway() -> void:
	var shape := smooth(Plan.RING, 320.0, true)
	var line: PackedVector2Array = shape[0]
	var structure: PackedByteArray = shape[2]
	var controls: PackedVector2Array = shape[1]
	var length := 0.0
	var along := PackedFloat32Array([0.0])
	for i in range(1, line.size()):
		length += line[i - 1].distance_to(line[i])
		along.append(length)
	# The last control is the first corner again; repeat it at the start.
	var knots := PackedVector2Array([Vector2(controls[-1].x - length, controls[-1].y)])
	knots.append_array(controls)
	if controls[-1].x < length:
		knots.append(Vector2(controls[0].x + length, controls[0].y))
	var level := hermite(line, knots, true)
	var n := line.size() - 1
	for side in 2:
		var lane := PackedVector2Array()
		var h := PackedFloat32Array()
		var deck := PackedByteArray()
		for i in n:
			var into := line[posmod(i - 1, n)].direction_to(line[i])
			var out := line[i].direction_to(line[i + 1])
			var t := (into + out).normalized()
			var right := Vector2(-t.y, t.x) / maxf(0.5, t.dot(into))
			lane.append(line[i] + right * (Plan.MEDIAN if side == 0 else -Plan.MEDIAN))
			h.append(level[i])
			deck.append(structure[i])
		if side == 1:
			lane.reverse()
			h.reverse()
			var turned := PackedByteArray()
			for i in n:
				turned.append(deck[posmod(n - 2 - i, n)])
			deck = turned
		_carriageway(side, lane, h, deck)


## Cut one carriageway at its slip roads and attach them.
func _carriageway(side: int, lane: PackedVector2Array, h: PackedFloat32Array, deck: PackedByteArray) -> void:
	var n := lane.size()
	var along := PackedFloat32Array([0.0])
	for i in n:
		along.append(along[-1] + lane[i].distance_to(lane[(i + 1) % n]))
	var total := along[-1]
	var cuts: Array = [] # [station, interchange, is_exit]
	for k in Plan.INTERCHANGES.size():
		var info: Array = Plan.INTERCHANGES[k]
		var here := _nearest_station(lane, along, info[1])
		cuts.append([fposmod(here - info[4], total), k, true])
		cuts.append([fposmod(here + info[4], total), k, false])
	cuts.sort_custom(func(a, b): return a[0] < b[0])
	var ids := PackedInt32Array()
	for cut: Array in cuts:
		var at := _sample(lane, along, h, cut[0])
		ids.append(_add_joint(Vector2(at.x, at.z), at.y, MERGE))
	for c in cuts.size():
		var from: float = cuts[c][0]
		var to: float = cuts[(c + 1) % cuts.size()][0]
		if to <= from:
			to += total
		var line := PackedVector2Array()
		var level := PackedFloat32Array()
		var parts := PackedByteArray()
		var start := _sample(lane, along, h, from)
		line.append(Vector2(start.x, start.z))
		level.append(start.y)
		var i := along.bsearch(from, false)
		parts.append(deck[posmod(i - 1, n)])
		while true:
			var lap := 0.0 if i < n else total
			var s := along[i % n] + lap if i % n != 0 or lap == 0.0 else total
			if s >= to - 0.5:
				break
			if s > from + 0.5:
				line.append(lane[i % n])
				level.append(h[i % n])
				parts.append(deck[i % n])
			else:
				parts[0] = deck[i % n]
			i += 1
		var stop := _sample(lane, along, h, fposmod(to, total))
		line.append(Vector2(stop.x, stop.z))
		level.append(stop.y)
		var link := _store(Plan.HIGHWAY, Plan.HIGHWAY_NAME, line, level, parts, ids[c], ids[(c + 1) % ids.size()], {})
		link.side_path = side
		ring_paths[side].append(link.id)
	for c in cuts.size():
		_slip(side, lane, along, h, deck, cuts[c], ids[c])


func _slip(side: int, lane: PackedVector2Array, along: PackedFloat32Array, h: PackedFloat32Array,
		deck: PackedByteArray, cut: Array, merge: int) -> void:
	var info: Array = Plan.INTERCHANGES[cut[1]]
	var leaving: bool = cut[2]
	var key: String = info[2 + side]
	var node: Vector3 = Plan.NODES[key]
	var total := along[-1]
	var here := _nearest_station(lane, along, info[1])
	var sign_s := -1.0 if leaving else 1.0
	var reach: float = info[4]
	var run := []
	# Offsets to the right of travel. Start on the outer lane and peel away.
	for step: Array in [[reach, 3.7], [reach - 55.0, 4.6]]:
		var s := fposmod(here + sign_s * float(step[0]), total)
		var at := _sample(lane, along, h, s)
		var ahead := _sample(lane, along, h, fposmod(s + 1.0, total))
		var t := Vector2(at.x, at.z).direction_to(Vector2(ahead.x, ahead.z))
		run.append(at + Vector3(-t.y, 0, t.x) * float(step[1]))
	var hub := _sample(lane, along, h, here)
	var fore := _sample(lane, along, h, fposmod(here + 1.0, total))
	var dir := Vector2(hub.x, hub.z).direction_to(Vector2(fore.x, fore.z))
	var mouth := Vector2(node.x, node.z) + dir * sign_s * reach * 0.34
	run.append(Vector3(mouth.x, node.y, mouth.y))
	run.append(node)
	if not leaving:
		run.reverse()
	# In travel order an exit runs from the carriageway to the junction.
	var end := -1
	if key in Plan.ROUNDABOUTS:
		var radius: float = Plan.ROUNDABOUTS[key]
		var p := Vector2(node.x, node.z) + dir * sign_s * radius
		end = _add_joint(p, node.y, CIRCLE)
		joints[end].key = key
		joints[end].center = Vector2(node.x, node.z)
		joints[end].radius = radius
		_arms[key].append(end)
		run[-1 if leaving else 0] = Vector3(p.x, node.y, p.y)
	else:
		end = _joint(key)
	var shape := smooth(run, 80.0, false)
	var line: PackedVector2Array = shape[0]
	# Follow the carriageway's height for as long as the two roads overlap.
	var knots := PackedVector2Array()
	var count := line.size()
	var s := 0.0
	for i in count:
		var k := i if leaving else count - 1 - i
		if i > 0:
			s += line[k].distance_to(line[k + (-1 if leaving else 1)])
		var station := _nearest_station(lane, along, line[k])
		var at := _sample(lane, along, h, station)
		if Vector2(at.x, at.z).distance_to(line[k]) > 8.5 + 5.0 + 2.0:
			break
		knots.append(Vector2(s, at.y))
	var full := 0.0
	for i in range(1, count):
		full += line[i - 1].distance_to(line[i])
	knots.append(Vector2(full - 26.0, node.y))
	knots.append(Vector2(full, node.y))
	if not leaving:
		knots.reverse()
		for i in knots.size():
			knots[i].x = full - knots[i].x
	var level := hermite(line, knots, false)
	var base := posmod(along.bsearch(cut[0], false) - 1, lane.size())
	var parts := PackedByteArray()
	for i in count - 1:
		var high := (level[i] + level[i + 1]) * 0.5 > node.y + 3.2
		parts.append(BRIDGE if deck[base] == BRIDGE and high else GROUND)
	var a := merge if leaving else end
	var b := end if leaving else merge
	_store(Plan.RAMP, info[0] + (" exit" if leaving else " entry"), line, level, parts, a, b, {})


static func _nearest_station(line: PackedVector2Array, along: PackedFloat32Array, p: Vector2) -> float:
	var best := INF
	var result := 0.0
	var n := line.size()
	for i in n:
		var a := line[i]
		var q := Geometry2D.get_closest_point_to_segment(p, a, line[(i + 1) % n])
		var d := q.distance_squared_to(p)
		if d < best:
			best = d
			result = along[i] + a.distance_to(q)
	return fposmod(result, along[-1])


static func _sample(line: PackedVector2Array, along: PackedFloat32Array, h: PackedFloat32Array, s: float) -> Vector3:
	var n := line.size()
	var i := clampi(along.bsearch(s, false) - 1, 0, n - 1)
	var t := clampf((s - along[i]) / maxf(0.001, along[i + 1] - along[i]), 0.0, 1.0)
	var p := line[i].lerp(line[(i + 1) % n], t)
	return Vector3(p.x, lerpf(h[i], h[(i + 1) % n], t), p.y)


# --- Lookups --------------------------------------------------------------

func _index() -> void:
	for i in points.size():
		if lens[i] <= 0.0:
			continue
		var reach := halves[i] + REACH
		var a := points[i]
		var b := points[i + 1]
		var lo := Vector2i(((a.min(b) - Vector2(reach, reach)) / GRID).floor())
		var hi := Vector2i(((a.max(b) + Vector2(reach, reach)) / GRID).floor())
		var limit := reach + GRID * 0.708
		for x in range(lo.x, hi.x + 1):
			for y in range(lo.y, hi.y + 1):
				var key := Vector2i(x, y)
				var center := (Vector2(key) + Vector2(0.5, 0.5)) * GRID
				if center.distance_to(Geometry2D.get_closest_point_to_segment(center, a, b)) > limit:
					continue
				if not grid.has(key):
					grid[key] = PackedInt32Array()
				grid[key].append(i)


## Segments within REACH metres of a corridor around the point.
func near(p: Vector2) -> PackedInt32Array:
	return grid.get(Vector2i((p / GRID).floor()), PackedInt32Array())


func height_at(i: int, p: Vector2) -> float:
	var ha := heights[i]
	var hb := heights[i + 1]
	if ha == hb:
		return ha
	# Interpolate along the mitred strip under the point, as the mesh does.
	var a := points[i]
	var delta := points[i + 1] - a
	var d := dirs[i]
	var offset := clampf((p - a).dot(Vector2(-d.y, d.x)), -halves[i], halves[i])
	var ra := sides[i] * offset
	var rb := sides[i + 1] * offset
	return lerpf(ha, hb, clampf((p - a - ra).dot(delta) / (delta + rb - ra).dot(delta), 0.0, 1.0))


## Distance from the edge of the nearest corridor; negative on a road.
## level: only roads within 4 m of this height. skip: a link to ignore.
func clearance(p: Vector2, skip := -1, level := INF) -> float:
	var best := REACH
	for i in near(p):
		if owner[i] == skip:
			continue
		var a := points[i]
		var d := p.distance_to(a + dirs[i] * clampf((p - a).dot(dirs[i]), 0.0, lens[i])) - halves[i]
		if d < best and (level == INF or absf(height_at(i, p) - level) < 4.0):
			best = d
	return best


func _mark_alone() -> void:
	alone.resize(points.size())
	for i in points.size():
		if lens[i] <= 0.0:
			continue
		var a := points[i]
		var b := points[i + 1]
		var free := 1
		for j in near((a + b) * 0.5):
			if owner[j] == owner[i] and absf(stations[j] - stations[i]) < 48.0:
				continue
			var pair := Geometry2D.get_closest_points_between_segments(a, b, points[j], points[j + 1])
			if pair[0].distance_to(pair[1]) < halves[i] + halves[j] + 1.0:
				free = 0
				break
		alone[i] = free


## Sort the arms of a junction and find where their edges meet.
func _join(joint: Joint) -> void:
	joint.arms.sort_custom(func(a, b): return bearing(a).angle() < bearing(b).angle())
	if joint.kind != CROSSING and joint.kind != GATE:
		return
	var paved := []
	for arm: Array in joint.arms:
		if links[arm[0]].kind != Plan.LOT:
			paved.append(arm)
	var n := paved.size()
	if n < 2 and joint.kind == CROSSING:
		return
	for i in n:
		var link := links[paved[i][0]]
		var trim := 0.0
		if joint.kind == GATE:
			trim = 14.0
		else:
			for step in [1, n - 1]:
				var other: Array = paved[(i + step) % n]
				var angle := absf(bearing(paved[i]).angle_to(bearing(other)))
				if angle < 2.9:
					trim = maxf(trim, (links[other[0]].half + link.half * cos(angle)) / sin(angle))
		trim = minf(trim, link.length * 0.45)
		if paved[i][1]:
			link.trim_b = trim
		else:
			link.trim_a = trim


## Unit vector leaving the junction along an arm.
func bearing(arm: Array) -> Vector2:
	var link := links[arm[0]]
	return -dirs[link.first + link.count - 2] if arm[1] else dirs[link.first]


## Position on a link's centre line, with height, and its direction.
func along(link: Link, s: float) -> Array:
	var lo := link.first
	var hi := link.first + link.count - 1
	while hi - lo > 1:
		var mid := (lo + hi) >> 1
		if stations[mid] <= s:
			lo = mid
		else:
			hi = mid
	var t := clampf((s - stations[lo]) / maxf(0.001, lens[lo]), 0.0, 1.0)
	var p := points[lo].lerp(points[lo + 1], t)
	return [Vector3(p.x, lerpf(heights[lo], heights[lo + 1], t), p.y), dirs[lo], lo]


func joint_named(key: String) -> Joint:
	return joints[_names[key]] if _names.has(key) else null
