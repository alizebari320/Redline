extends RefCounted
## A stretch of road with something on it: slower for everyone, and perhaps a lane
## shut. world/roadside.gd makes them; traffic.gd asks them how to drive.

const SLOW := 2.4 # braking m/s^2 that looks unhurried
const LOOK := 170.0 # a driver sees the signs this far away
const STAND := 9.0 # front of the queue, behind the first cones

var pos: Vector2
var way: Vector2
var height := 0.0
var reach := 60.0
var limit := INF # m/s
var _spans := {} # lane: Vector2(first metre, last metre)
var _shut_lane = null
var _shut := Vector2.INF


## Cover every lane that passes "at" in the direction "course", "before" metres
## ahead of it and "after" metres beyond.
func cover(web, at: Vector2, course: Vector2, link: int, before: float, after: float) -> void:
	pos = at
	way = course
	reach = maxf(before, after)
	_spans.clear()
	for site in web.sites_near(at, 60.0):
		var lane = site.lane
		if _spans.has(lane) or lane.link != link:
			continue
		var s: float = lane.path.get_closest_offset(at)
		var p: Vector2 = lane.path.sample_baked(s)
		var along: Vector2 = lane.path.sample_baked(maxf(0.0, s - 1.0)).direction_to(lane.path.sample_baked(s + 1.0))
		if along.dot(course) > 0.9 and p.distance_squared_to(at) < 18.0 * 18.0:
			_spans[lane] = Vector2(s - before, s + after)


func close(lane, from: float, to: float) -> void:
	_shut_lane = lane
	_shut = Vector2(from, to)


func lanes() -> Array:
	return _spans.keys()


## True where a car may not be.
func shuts(lane, s: float, room := 0.0) -> bool:
	return lane == _shut_lane and s > _shut.x - room and s < _shut.y + room


## Speed a driver keeps to at this place along a lane.
func pace(lane, s: float, extra := 0.0) -> float:
	if not _spans.has(lane):
		return INF
	var span: Vector2 = _spans[lane]
	if s > span.y:
		return INF
	var v := sqrt(limit * limit + 2.0 * SLOW * maxf(0.0, span.x - s))
	if lane == _shut_lane and s < _shut.x:
		v = minf(v, sqrt(9.0 * maxf(0.0, _shut.x - STAND - extra - s)))
	return v


## True once a driver should be leaving a lane that ends ahead.
func ends(lane, s: float) -> bool:
	return lane == _shut_lane and s < _shut.y and _shut.x - s < LOOK


## The posted limit where a car is, or INF.
func posted(p: Vector2, motion: Vector2, ground: float) -> float:
	var arm := p - pos
	if absf(arm.dot(way)) > reach or absf(arm.cross(way)) > 16.0 or motion.dot(way) < 0.0 or absf(ground - height) > 4.0:
		return INF
	return limit
