extends RefCounted
## Directed lanes, trimmed at the crosswalks. The short connector curves through
## intersections are created only when a driver chooses the next road.

const More = preload("res://world/lanes.gd")
const CELL := 128.0
const GATE := 17.5 # start turning after the stop stripe, clear of the far curb
const BODY := 1.1 # from the middle of a car to its side, and a hand's width
const STOP_AHEAD := 23.5 - GATE # front bumper clears the painted stripe at 20.79 m

## Who goes first at the end of a lane.
enum { SIGNAL, FREE, YIELD, SHARE, MERGE }

class Lane:
	var path := Curve2D.new()
	var origin: Vector2
	var destination: Vector2
	var entry: Vector2
	var exit: Vector2
	var length: float
	var outer: bool
	var axis: int
	var straight := -1
	var turn := -1
	# Set by world/lanes.gd for roads outside the original city.
	var id := -1
	var link := -1 # road of world/network.gd, -1 for the original streets
	var kind := 0
	var back := false
	var inset := 0.0
	var cut := 0.0
	var inner := false
	# How far a car can leave the middle of the lane to the left and to the right: up to
	# the edge of the road, and before it is in the way of the lane beside it.
	var edge := Vector2(2.8, 2.35)
	var free := Vector2(2.8, 2.35)
	var left := -1 # neighbouring lanes in the same direction
	var right := -1
	var start: Vector2 # the first point of the path
	var ruled := false # one straight line from the first point to the last
	var limit := 15.0 # m/s
	var rank := 0
	var joint := -1 # where it ends: index in the network, or below -1 on the original streets
	var control := SIGNAL
	var stop := STOP_AHEAD
	var halt := false # a stop sign: stand still before going, even when nobody comes
	var ways := PackedInt32Array() # every legal continuation ...
	var weights := PackedFloat32Array() # ... and how often it is taken
	var rivals := PackedInt32Array() # lanes to give way to
	var level := PackedFloat32Array()
	var pace := PackedFloat32Array()
	var pace_end := 60.0

class Site:
	var lane: Lane
	var distance: float
	var pos: Vector2

var lanes: Array[Lane] = []
var sites: Array[Site] = []
var _cells: Dictionary[Vector2i, Array] = {}


func _init(roads) -> void:
	for edge in roads.edges:
		var a: Vector2 = roads.nodes[edge.x]
		var b: Vector2 = roads.nodes[edge.y]
		# Add the mountain as one continuous road, even if its intermediate
		# points also appear in the routing graph.
		if minf(a.y, b.y) >= -480.0 and is_equal_approx(a.distance_to(b), 160.0):
			_add_road(PackedVector2Array([a, b]))
	if roads.mountain.size() > 2:
		_add_road(roads.mountain)
	var exits := {}
	for i in lanes.size():
		var key := lanes[i].origin
		if not exits.has(key):
			exits[key] = []
		exits[key].append(i)
	for lane in lanes:
		var fallback := -1
		for index: int in exits[lane.destination]:
			var option := lanes[index]
			if option.outer != lane.outer or option.destination == lane.origin:
				continue
			fallback = index
			if lane.exit.dot(option.entry) > 0.86:
				lane.straight = index
			elif (lane.exit.cross(option.entry) > 0.0) == lane.outer:
				lane.turn = index
		# Both lanes turn at the corners of the map.
		if lane.straight < 0 and lane.turn < 0:
			lane.turn = fallback
	for i in lanes.size():
		lanes[i].id = i
		lanes[i].inner = not lanes[i].outer
		lanes[i].limit = 14.5 if lanes[i].outer else 16.5
		lanes[i].joint = -2 - roads.nodes.find(lanes[i].destination)
		_measure(lanes[i], 10.5 if lanes[i].outer else 3.5, roads.HALF_WIDTH, 7.0, 7.0 if lanes[i].outer else INF)
	if "net" in roads:
		More.extend(self, roads)
	for site in sites:
		var key := Vector2i((site.pos / CELL).floor())
		if not _cells.has(key):
			_cells[key] = []
		_cells[key].append(site)


## Room beside a lane that lies "offset" metres right of the middle of a road, with other
## lanes that far to its left and right; INF for none.
static func _measure(lane: Lane, offset: float, half: float, to_left: float, to_right: float) -> void:
	lane.start = lane.path.sample_baked(0.0)
	var way := lane.start.direction_to(lane.path.sample_baked(lane.length))
	lane.ruled = true
	for i in lane.path.point_count:
		lane.ruled = lane.ruled and absf(way.cross(lane.path.get_point_position(i) - lane.start)) < 0.01
	if lane.ruled:
		lane.entry = way
		lane.exit = way
	lane.edge = Vector2(half + offset, half - offset) - Vector2(BODY, BODY)
	lane.free = Vector2(minf(lane.edge.x, to_left - 2.0 * BODY), minf(lane.edge.y, to_right - 2.0 * BODY))


## Spawn places within a distance.
func sites_near(p: Vector2, radius: float) -> Array[Site]:
	var out: Array[Site] = []
	var low := Vector2i(((p - Vector2(radius, radius)) / CELL).floor())
	var high := Vector2i(((p + Vector2(radius, radius)) / CELL).floor())
	for x in range(low.x, high.x + 1):
		for y in range(low.y, high.y + 1):
			for site: Site in _cells.get(Vector2i(x, y), []):
				if site.pos.distance_squared_to(p) <= radius * radius:
					out.append(site)
	return out


func _add_road(points: PackedVector2Array) -> void:
	for _direction in 2:
		var center := Curve2D.new()
		for point in points:
			center.add_point(point)
		var end := center.get_baked_length() - GATE
		var steps := 1 if points.size() == 2 else ceili((end - GATE) / 5.0)
		for outer in [false, true]:
			var lane := Lane.new()
			lane.origin = points[0]
			lane.destination = points[-1]
			lane.outer = outer
			var offset := 10.5 if outer else 3.5
			for i in steps + 1:
				var s := lerpf(GATE, end, float(i) / steps)
				var tangent := center.sample_baked(s - 4.0).direction_to(center.sample_baked(s + 4.0))
				lane.path.add_point(center.sample_baked(s) + Vector2(-tangent.y, tangent.x) * offset)
			lane.length = lane.path.get_baked_length()
			lane.entry = lane.path.get_point_position(0).direction_to(lane.path.get_point_position(1))
			lane.exit = lane.path.get_point_position(steps - 1).direction_to(lane.path.get_point_position(steps))
			lane.axis = 1 if absf(lane.exit.x) > 0.7 else 0
			lanes.append(lane)
			var count := maxi(1, roundi(lane.length / 30.0))
			for i in count:
				var spot := Site.new()
				spot.lane = lane
				spot.distance = lane.length * (i + 0.5) / count
				spot.pos = lane.path.sample_baked(spot.distance)
				sites.append(spot)
		points.reverse()


func choose_exit(lane: Lane, random: RandomNumberGenerator) -> Lane:
	if not lane.ways.is_empty():
		var total := 0.0
		for weight in lane.weights:
			total += weight
		var pick := random.randf() * total
		for i in lane.ways.size():
			pick -= lane.weights[i]
			if pick <= 0.0:
				return lanes[lane.ways[i]]
		return lanes[lane.ways[0]]
	if lane.link >= 0:
		return null # a dead end
	if lane.straight < 0 or (lane.turn >= 0 and random.randf() < 0.32):
		return lanes[lane.turn]
	return lanes[lane.straight]


static func connector(lane: Lane, next: Lane) -> Curve2D:
	var curve := Curve2D.new()
	curve.bake_interval = 1.0
	var start := lane.path.sample_baked(lane.length)
	var end := next.path.sample_baked(0.0)
	var handle := start.distance_to(end) * 0.39
	curve.add_point(start, Vector2.ZERO, lane.exit * handle)
	curve.add_point(end, -next.entry * handle)
	return curve
