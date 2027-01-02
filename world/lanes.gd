extends RefCounted
## Adds the lanes of the wider network to traffic_lanes.gd, with limits, right of
## way, neighbours for overtaking, and every legal way on at the end of each lane.

const Net = preload("res://world/network.gd")
const Plan = preload("res://world/plan.gd")
const Lanes = preload("res://traffic_lanes.gd")
const SAMPLE := 6.0 # spacing of the height and pace tables
const GRIP := 3.4 # sideways m/s^2 a commuter accepts
const EASE := 2.4 # braking m/s^2 planned ahead of a bend


static func extend(web: Lanes, roads) -> void:
	var net: Net = roads.net
	var arriving := {} # joint -> lanes
	var leaving := {}
	for link in net.links:
		if link.kind in [Plan.LOT, Plan.CIRCUIT] or link.garage >= 0:
			continue
		var offsets := _offsets(link)
		for back in ([false] if link.one_way else [false, true]):
			var row: Array[Lanes.Lane] = []
			for offset: float in offsets:
				var lane := _lane(net, link, back, offset, row.is_empty(), offset == offsets[-1])
				if lane == null:
					break
				lane.id = web.lanes.size()
				web.lanes.append(lane)
				row.append(lane)
			for i in row.size():
				if i > 0: row[i].left = row[i - 1].id
				if i < row.size() - 1: row[i].right = row[i + 1].id
				var inner: float = offsets[i] - offsets[i - 1] if i > 0 else (INF if link.one_way else 2.0 * offsets[0])
				Lanes._measure(row[i], offsets[i], link.half, inner, offsets[i + 1] - offsets[i] if i < row.size() - 1 else INF)
				_file(leaving, link.b if back else link.a, row[i])
				_file(arriving, link.a if back else link.b, row[i])
	for j in net.joints.size():
		var joint := net.joints[j]
		var into: Array = arriving.get(j, [])
		var out: Array = leaving.get(j, [])
		if joint.kind == Net.GATE:
			_gate(web, joint, into, out)
			continue
		var top := 0
		for lane: Lanes.Lane in into:
			top = maxi(top, lane.rank)
		for lane: Lanes.Lane in into:
			lane.joint = j
			_ways(net, joint, lane, out)
			_right_of_way(net, joint, lane, into, top)
	_sites(web)


static func _file(book: Dictionary, joint: int, lane: Lanes.Lane) -> void:
	if not book.has(joint):
		book[joint] = []
	book[joint].append(lane)


static func _offsets(link: Net.Link) -> Array:
	var data: Array = Plan.KINDS[link.kind]
	if link.kind == Plan.AVENUE and link.half < 14.0:
		return [3.5]
	var out := []
	for i: int in data[1]:
		out.append(data[2] + data[3] * i)
	return out


## Distance from a joint at which the lane begins or ends.
static func _setback(net: Net, link: Net.Link, end: bool) -> float:
	var joint := net.joints[link.b if end else link.a]
	match joint.kind:
		Net.CIRCLE: return 6.0 if link.kind == Plan.ROUNDABOUT else 9.5
		Net.MERGE: return 5.0
		Net.PLAIN: return 3.0
	return (link.trim_b if end else link.trim_a) + 2.0


static func _lane(net: Net, link: Net.Link, back: bool, offset: float, inner: bool, outer: bool) -> Lanes.Lane:
	var from := _setback(net, link, false)
	var to := link.length - _setback(net, link, true)
	if to - from < 9.0:
		return null
	var lane := Lanes.Lane.new()
	var line := PackedVector2Array()
	var side := -offset if back else offset
	for i in range(link.first, link.first + link.count - 1):
		var s := net.stations[i]
		var e := s + net.lens[i]
		if e <= from or s >= to:
			continue
		if line.is_empty():
			var t := maxf(0.0, (from - s) / net.lens[i])
			line.append(net.points[i].lerp(net.points[i + 1], t) + net.sides[i].lerp(net.sides[i + 1], t) * side)
		var t := minf(1.0, (to - s) / net.lens[i])
		var p := net.points[i].lerp(net.points[i + 1], t) + net.sides[i].lerp(net.sides[i + 1], t) * side
		if p.distance_squared_to(line[-1]) > 0.04:
			line.append(p)
	if back:
		line.reverse()
	for p in line:
		lane.path.add_point(p)
	lane.link = link.id
	lane.back = back
	lane.inset = to if back else from
	lane.cut = link.length - (to - from)
	lane.outer = outer
	lane.inner = inner
	lane.length = lane.path.get_baked_length()
	lane.entry = line[0].direction_to(line[1])
	lane.exit = line[-2].direction_to(line[-1])
	lane.origin = net.joints[link.b if back else link.a].pos
	lane.destination = net.joints[link.a if back else link.b].pos
	lane.axis = 1 if absf(lane.exit.x) > absf(lane.exit.y) else 0
	lane.limit = link.limit / 3.6
	if link.kind == Plan.HIGHWAY:
		lane.limit += (0.0 if outer else (3.0 if not inner else 6.0)) - 4.0
	lane.rank = link.priority
	lane.kind = link.kind
	lane.control = Lanes.FREE
	return lane


## Where a driver may go next, with how popular each choice is.
static func _ways(net: Net, joint: Net.Joint, lane: Lanes.Lane, out: Array) -> void:
	for next: Lanes.Lane in out:
		var same := next.link == lane.link
		if same and (joint.arms.size() > 1 or joint.kind == Net.CIRCLE):
			continue # no turning round, except at a dead end
		var turn := lane.exit.angle_to(next.entry) # positive to the right
		var weight := 1.0
		if joint.kind == Net.MERGE:
			if next.kind == lane.kind:
				if next.inner != lane.inner or next.outer != lane.outer:
					continue
				weight = 3.0
			elif not (next.outer and lane.outer):
				continue
		elif joint.kind == Net.CIRCLE:
			weight = 1.6 if next.kind == Plan.ROUNDABOUT else 1.0
		elif absf(turn) < 0.6:
			if next.inner != lane.inner and next.outer != lane.outer:
				continue
			weight = 2.2
		elif turn > 0.0:
			if not lane.outer or not next.outer:
				continue
		elif not lane.inner or not next.inner:
			continue
		if _car_park(net, net.links[next.link], next.back):
			continue
		if next.kind == Plan.DIRT and lane.kind != Plan.DIRT:
			weight *= 0.15
		elif next.kind == Plan.HIGHWAY or next.kind == Plan.RAMP and lane.kind != Plan.HIGHWAY:
			weight *= 1.5
		_way(lane, next.id, weight)
	if lane.ways.is_empty():
		# The end of the road: turn round.
		for next: Lanes.Lane in out:
			if next.link == lane.link and next.inner:
				_way(lane, next.id, 1.0)
				lane.pace_end = 3.0
				return


## The short drive of a car park is no way through.
static func _car_park(net: Net, link: Net.Link, back: bool) -> bool:
	for arm: Array in net.joints[link.a if back else link.b].arms:
		if net.links[arm[0]].kind in [Plan.LOT, Plan.CIRCUIT]:
			return true
	return false


static func _right_of_way(net: Net, joint: Net.Joint, lane: Lanes.Lane, into: Array, top: int) -> void:
	lane.stop = 6.0
	match joint.kind:
		Net.CROSSING:
			var roads := 0
			for arm: Array in joint.arms:
				roads += int(net.links[arm[0]].kind != Plan.LOT)
			if joint.signal_on:
				lane.control = Lanes.SIGNAL
			elif roads > 2:
				# Equal roads: whoever is closer goes first.
				lane.control = Lanes.YIELD if lane.rank < top else Lanes.SHARE
				lane.halt = lane.link in joint.halt and lane.control == Lanes.YIELD
				var level := true
				for other: Lanes.Lane in into:
					level = level and other.rank == top
				if lane.control == Lanes.SHARE and not level:
					lane.control = Lanes.FREE
				for other: Lanes.Lane in into:
					if other.link != lane.link and (other.rank > lane.rank or lane.control == Lanes.SHARE):
						lane.rivals.append(other.id)
		Net.CIRCLE:
			lane.stop = 4.0
			if lane.kind != Plan.ROUNDABOUT:
				lane.control = Lanes.YIELD
				for other: Lanes.Lane in into:
					if other.kind == Plan.ROUNDABOUT:
						lane.rivals.append(other.id)
		Net.MERGE:
			lane.stop = 1.0
			if lane.kind == Plan.RAMP:
				lane.control = Lanes.MERGE
				for other: Lanes.Lane in into:
					if other.kind == Plan.HIGHWAY and other.outer:
						lane.rivals.append(other.id)
						lane.stop = maxf(lane.stop, _touches(lane, other))


## Distance before the end of a slip road at which it comes too close to the lane it
## joins for two cars side by side: whoever gives way has to do it before that.
static func _touches(lane: Lanes.Lane, main: Lanes.Lane) -> float:
	var s := 3.0
	while s < lane.length * 0.6:
		var p := lane.path.sample_baked(lane.length - s)
		if p.distance_to(main.path.get_closest_point(p)) > 2.9:
			break
		s += 3.0
	return s


## New roads leave the original grid at its outer crossings.
static func _gate(web: Lanes, joint: Net.Joint, into: Array, out: Array) -> void:
	var here: Array[Lanes.Lane] = []
	var away: Array[Lanes.Lane] = []
	for lane in web.lanes:
		if lane.link < 0 and lane.destination.distance_squared_to(joint.pos) < 1.0: here.append(lane)
		if lane.link < 0 and lane.origin.distance_squared_to(joint.pos) < 1.0: away.append(lane)
	for lane in here:
		if lane.straight >= 0: _way(lane, lane.straight, 2.0)
		if lane.turn >= 0 and lane.turn != lane.straight: _way(lane, lane.turn, 1.0)
		for next: Lanes.Lane in out:
			_link_grid(lane, next)
	for lane: Lanes.Lane in into:
		lane.control = Lanes.SIGNAL
		lane.stop = 6.0
		if not here.is_empty(): lane.joint = here[0].joint
		for next in away:
			_link_grid(lane, next)


static func _way(lane: Lanes.Lane, id: int, weight: float) -> void:
	lane.ways.append(id)
	lane.weights.append(weight)


static func _link_grid(lane: Lanes.Lane, next: Lanes.Lane) -> void:
	var turn := lane.exit.angle_to(next.entry)
	if absf(turn) > 2.4:
		return
	if absf(turn) < 0.6:
		if lane.outer == next.outer: _way(lane, next.id, 2.0)
	elif turn > 0.0 and lane.outer and next.outer or turn < 0.0 and not lane.outer and not next.outer:
		_way(lane, next.id, 1.2)


static func _sites(web: Lanes) -> void:
	for lane in web.lanes:
		if lane.link < 0 or lane.kind == Plan.ROUNDABOUT or lane.kind == Plan.RAMP:
			continue
		var spacing := 60.0 if lane.kind == Plan.HIGHWAY else 40.0
		var count := maxi(1, roundi(lane.length / spacing))
		for i in count:
			var spot := Lanes.Site.new()
			spot.lane = lane
			spot.distance = lane.length * (i + 0.5) / count
			spot.pos = lane.path.sample_baked(spot.distance)
			web.sites.append(spot)


## Height and advisable speed along a lane, made when somebody first drives it.
static func survey(lane: Lanes.Lane, net: Net) -> void:
	var link := net.links[lane.link]
	var count := ceili(lane.length / SAMPLE) + 2
	lane.level.resize(count)
	lane.pace.resize(count)
	var inset := lane.inset
	var way := -1.0 if lane.back else 1.0
	for i in count:
		var s := minf(i * SAMPLE, lane.length)
		var at: Vector3 = net.along(link, inset + way * s * _stretch(link, lane))[0]
		lane.level[i] = at.y
		var a := lane.path.sample_baked(maxf(0.0, s - 7.0))
		var b := lane.path.sample_baked(s)
		var c := lane.path.sample_baked(minf(lane.length, s + 7.0))
		var bend := absf((b - a).angle_to(c - b)) if a != b and b != c else 0.0
		lane.pace[i] = minf(lane.limit * 1.25, sqrt(GRIP * 7.0 / maxf(bend, 0.0004)))
	lane.pace[count - 1] = minf(lane.pace[count - 1], lane.pace_end)
	for i in range(count - 2, -1, -1):
		lane.pace[i] = minf(lane.pace[i], sqrt(lane.pace[i + 1] * lane.pace[i + 1] + 2.0 * EASE * SAMPLE))


## An outer lane of a bend is longer than the centre line it is measured by.
static func _stretch(link: Net.Link, lane: Lanes.Lane) -> float:
	return (link.length - lane.cut) / maxf(1.0, lane.length)
