extends RefCounted
## How ordinary drivers behave at junctions and between lanes. traffic.gd owns the
## drivers and moves them; everything here only looks and decides.

const Lanes = preload("res://traffic_lanes.gd")
const Plan = preload("res://world/plan.gd")
const HALT := 1.2 # seconds a driver stands at a stop sign


## True while a driver should wait at the end of its lane.
static func must_wait(car, traffic: Array, player, signal_axis: int, joint_pos: Vector2) -> bool:
	var lane: Lanes.Lane = car.road
	match lane.control:
		Lanes.FREE:
			return false
		Lanes.SIGNAL:
			if signal_axis != lane.axis:
				# A steady stream came the other way: turn left as the light changes.
				return signal_axis >= 0 or lane.link < 0 or car.waited < 5.0 or car.turning >= 0 or _occupied(car, traffic, joint_pos)
			if lane.link < 0 or lane.exit.angle_to(car.next.entry) > -0.6:
				return false
			# Turning left across the oncoming side.
			for other in traffic:
				if other == car or other.road == null or other.road.link < 0 or other.road.joint != lane.joint:
					continue
				if other.road.exit.dot(lane.exit) < -0.8 and _coming(other, 3.0) and other.road.exit.angle_to(other.next.entry) > -0.6:
					return true
			return false
	if lane.halt and car.waited < HALT:
		return true # "waited" only counts while standing at the line
	if car.waited > 9.0:
		# Nobody is letting us in: take the next chance, once the junction is empty.
		return lane.control != Lanes.MERGE and car.waited < 22.0 and _occupied(car, traffic, joint_pos)
	for other in traffic:
		if other == car or other.road == null or not other.pos.is_finite():
			continue
		if other.road.joint == lane.joint and other.distance >= other.road.length and lane.control != Lanes.MERGE:
			if other.road != lane and other.pos.distance_squared_to(joint_pos) < 26.0 * 26.0:
				return true # still in the junction
			continue
		if other.road.id in lane.rivals:
			if lane.control == Lanes.SHARE:
				if other.committed or other.road.length - other.distance < lane.length - car.distance - 1.5:
					return true
			elif _coming(other, 3.2):
				return true
	# The player always gets the benefit of the doubt.
	var gap: Vector2 = joint_pos - player.pos
	var pace: float = player.velocity.length()
	if pace > 4.0 and gap.length_squared() < pow(14.0 + pace * 2.2, 2) and player.velocity.dot(gap) > 0.7 * pace * gap.length():
		return car.heading.dot(player.velocity) < 0.8 * pace
	return false


## Somebody is still inside the junction, or can no longer stop before it.
static func _occupied(car, traffic: Array, joint_pos: Vector2) -> bool:
	for other in traffic:
		if other == car or other.road == null or other.road == car.road or not other.pos.is_finite():
			continue
		if other.pos.distance_squared_to(joint_pos) < 26.0 * 26.0 and other.speed > 1.5 and absf(other.height - car.height) < 3.6:
			if other.distance >= other.road.length or other.committed:
				return true
	return false


static func _coming(other, seconds: float) -> bool:
	var away: float = other.road.length - other.distance
	return away < 9.0 + other.speed * seconds and (other.speed > 1.5 or away < 9.0)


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
		if gap > -10.0 - spare - maxf(0.0, other.speed - car.speed) * 2.5 and gap < 13.0 + spare:
			return false
	var to_player: Vector2 = player.pos - lane.path.sample_baked(at)
	var along: float = car.heading.dot(to_player)
	var closing: float = maxf(0.0, car.heading.dot(player.velocity) - car.speed)
	return absf(car.heading.cross(to_player)) > 2.4 or along > 16.0 or along < -11.0 - closing * 2.0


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
