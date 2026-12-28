extends RefCounted
## Directed lanes, trimmed at the crosswalks. The short connector curves through
## intersections are created only when a driver chooses the next road.

const GATE := 17.5 # start turning after the stop stripe, clear of the far curb
const STOP_AHEAD := 23.5 - GATE # front bumper clears the painted stripe at 20.79 m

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

class Site:
	var lane: Lane
	var distance: float
	var pos: Vector2

var lanes: Array[Lane] = []
var sites: Array[Site] = []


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
