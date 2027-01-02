extends RefCounted
## How ordinary drivers behave at junctions and between lanes. traffic.gd owns the
## drivers and moves them; everything here only looks and decides.

const Lanes = preload("res://traffic_lanes.gd")
const Plan = preload("res://world/plan.gd")
const SHORT := 200.0 # metres of road that a fast car crosses while another makes up its mind
const HALT := 1.2 # seconds a driver stands at a stop sign


## True while a driver should wait at the end of its lane. "last_axis" is the direction
## that had green last, for the moment in which nobody has.
static func must_wait(car, traffic: Array, player, signal_axis: int, joint_pos: Vector2, last_axis := -1) -> bool:
	var lane: Lanes.Lane = car.road
	match lane.control:
		Lanes.FREE:
			# Priority ends where a left turn crosses the oncoming lane.
			if lane.joint == -1 or lane.kind == Plan.HIGHWAY or lane.exit.angle_to(car.next.entry) > -0.6:
				return false
			if car.waited > 15.0:
				return _occupied(car, traffic, joint_pos)
			return _oncoming(car, traffic, player, joint_pos, signal_axis)
		Lanes.SIGNAL:
			if signal_axis != lane.axis:
				# A steady stream came the other way: turn left as the light changes.
				return signal_axis >= 0 or last_axis != lane.axis or car.waited < 5.0 or car.turning >= 0 or _occupied(car, traffic, joint_pos)
			if car.waited < 20.0:
				for other in traffic: # somebody from the last green is still on the way out
					if other.pos.is_finite() and other.road.axis != lane.axis and other.committed and (other.speed > 1.0 or other.distance > other.road.length and other.stopped < 20.0) and _inside(car, other, joint_pos):
						return true
			return lane.exit.angle_to(car.next.entry) < -0.6 and _oncoming(car, traffic, player, joint_pos, signal_axis)
	if lane.halt and car.waited < HALT:
		return true # "waited" only counts while standing at the line
	if car.waited > 22.0:
		return false
	# Seconds until this car is across, or up to speed on the other road.
	var far: float = lane.length - car.distance + 18.0 + 2.0 * car.extra
	var need: float = (sqrt(car.speed * car.speed + 2.0 * car.pull * far) - car.speed) / car.pull
	need = clampf(need + (1.8 if car.turning < 0 else 0.7), 3.2, 7.5)
	if car.waited > 9.0:
		need *= 0.65 # nobody is letting us in: take a smaller gap
	for other in traffic:
		if other == car or other.road == null or not other.pos.is_finite():
			continue
		if lane.control == Lanes.MERGE:
			if other.road.id in lane.rivals and _beside(car, other):
				return true
			continue
		if (other.committed or other.distance >= other.road.length) and _inside(car, other, joint_pos) and _crosses(car, other):
			return true
		if other.road.id in lane.rivals:
			if other.distance >= other.road.length:
				continue
			if lane.control == Lanes.SHARE:
				var later: float = other.road.length - other.distance - lane.length + car.distance
				if other.committed or later < 0.0 or later == 0.0 and other.road.id < lane.id:
					return true
			elif _coming(other, need):
				return true
		elif lane.control != Lanes.SHARE and other.next.length < SHORT and other.next.id in lane.rivals and _follows(other, need, signal_axis):
			return true
	# The player always gets the benefit of the doubt.
	var gap: Vector2 = joint_pos - player.pos
	var pace: float = player.velocity.length()
	if pace > 4.0 and gap.length_squared() < pow(14.0 + pace * 2.2, 2) and player.velocity.dot(gap) > 0.7 * pace * gap.length():
		return car.heading.dot(player.velocity) < 0.8 * pace
	return false


## Somebody comes the other way while this car wants to turn left.
static func _oncoming(car, traffic: Array, player, joint_pos: Vector2, signal_axis: int) -> bool:
	var lane: Lanes.Lane = car.road
	if player.velocity.dot(lane.exit) < -3.0 and _meets(player, lane, joint_pos):
		return true
	for other in traffic:
		if other == car or other.road == null or not other.pos.is_finite():
			continue
		if other.road.joint != lane.joint:
			if other.next != null and other.next.joint == lane.joint and other.next.length < SHORT and other.next.exit.dot(lane.exit) < -0.8 and _follows(other, 3.5, signal_axis):
				return true
			continue
		if other.road.exit.dot(lane.exit) < -0.8 and _coming(other, 3.0) and other.road.exit.angle_to(other.next.entry) > -0.6:
			return true
	return false


## The player comes towards the end of this lane and will be there within three seconds.
static func _meets(player, lane: Lanes.Lane, joint_pos: Vector2) -> bool:
	var gap: Vector2 = joint_pos - player.pos
	var along: float = -gap.dot(lane.exit)
	return along > -6.0 and along < 9.0 - 3.0 * player.velocity.dot(lane.exit) and absf(gap.cross(lane.exit)) < 14.0


## No room on the other side: whoever drives on now will stand in the junction.
static func full(car, count: int) -> bool:
	for i in count:
		var other = car.near[i]
		if other.speed > 2.0 or not other.pos.is_finite():
			continue
		if other.road == car.next and other.distance < 7.5 + other.extra + 2.0 * car.extra:
			return true
		if other.road == car.road and other.next == car.next and other.distance > car.road.length - car.road.stop + 2.0:
			return true
	return false


## Somebody is still inside the junction, or can no longer stop before it.
static func _occupied(car, traffic: Array, joint_pos: Vector2) -> bool:
	for other in traffic:
		if other == car or other.road == null or other.road == car.road or not other.pos.is_finite():
			continue
		if other.stopped < 1.5 and (other.distance >= other.road.length or other.committed) and _inside(car, other, joint_pos) and _crosses(car, other):
			return true
	return false


## On the way through the same junction, and not nearly out of it.
static func _inside(car, other, joint_pos: Vector2) -> bool:
	if other.road.joint != car.road.joint or other.pos.distance_squared_to(joint_pos) > 27.0 * 27.0:
		return false
	return other.distance - other.extra < other.road.length + other.crossing.get_baked_length() * 0.75


## Would the ways of two cars through a junction meet?
static func _crosses(car, other) -> bool:
	var facing: float = other.road.exit.dot(car.road.exit)
	if facing > 0.8:
		return false # side by side
	return facing > -0.8 or (other.turning < 0) != (car.turning < 0)


## A car on the main road too close to slip in front of it, or behind it.
static func _beside(car, other) -> bool:
	var gap: float = (other.road.length - other.distance) - (car.road.length - car.distance)
	var room: float = 9.0 + car.extra + other.extra
	var patience: float = 1.0 if car.waited < 9.0 else 0.6
	return gap > -room - maxf(0.0, car.speed - other.speed) * 1.5 and gap < room + (other.speed * 0.5 + maxf(0.0, other.speed - car.speed) * 3.0) * patience


## The same one block further back, on a road that is cut into short pieces.
static func _follows(other, seconds: float, signal_axis: int) -> bool:
	if other.road.control == Lanes.SIGNAL and signal_axis != other.road.axis:
		return false
	var away: float = other.road.length + other.crossing.get_baked_length() - other.distance + other.next.length
	return away < 9.0 + maxf(other.speed, other.desired * 0.8) * seconds


static func _coming(other, seconds: float) -> bool:
	var away: float = other.road.length - other.distance
	var line: float = 9.0 + other.extra # from where it stands first at the line
	return away < line + other.speed * seconds and (other.speed > 1.5 or away < line)


## The lane to change to, or null. "dir" is -1 for left and 1 for right.
static func beside(car, web: Lanes, dir: int) -> Lanes.Lane:
	var id: int = car.road.left if dir < 0 else car.road.right
	return web.lanes[id] if id >= 0 else null


## Enough room in another lane at the same place along the road?
static func open_lane(car, lane: Lanes.Lane, traffic: Array, player) -> bool:
	var at: float = car.distance / car.road.length * lane.length
	for other in traffic:
		if other == car or other.road != lane:
			continue
		var gap: float = other.distance - at
		var spare: float = car.extra + other.extra
		if gap > -10.0 - spare - maxf(0.0, other.speed - car.speed) * 2.5 and gap < 10.0 + spare + 0.4 * car.speed + maxf(0.0, car.speed - other.speed) * 1.5:
			return false
	var to_player: Vector2 = player.pos - lane.path.sample_baked(at)
	var along: float = car.heading.dot(to_player)
	var pace: float = car.heading.dot(player.velocity)
	var closing: float = maxf(0.0, pace - car.speed)
	return absf(car.heading.cross(to_player)) > 2.4 or along > (16.0 if pace > -1.0 else 30.0 + 3.0 * (car.speed - pace)) or along < -11.0 - closing * 2.0


## How busy a place is, from 0 to 1.
static func demand(style: int, kind: int, night: float) -> float:
	var busy := 1.0
	match style:
		Plan.MARKET: busy = 0.95
		Plan.PORT, Plan.BEACH, Plan.AIRPORT: busy = 0.7
		Plan.SUBURB: busy = 0.6
		Plan.FARM: busy = 0.36
		Plan.ALPINE, Plan.FOREST, Plan.DESERT: busy = 0.28
	if kind == Plan.HIGHWAY:
		busy = maxf(busy, 0.8)
	return busy * (1.0 - 0.45 * night * (0.6 if style in [Plan.CITY, Plan.MARKET] else 1.0))


## Table lookup along a lane, linear between samples.
static func along(table: PackedFloat32Array, s: float) -> float:
	var at := clampf(s / 6.0, 0.0, table.size() - 1.001)
	var i := int(at)
	return lerpf(table[i], table[i + 1], at - i)
