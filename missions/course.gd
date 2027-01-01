extends RefCounted
## A drivable course: a street polyline measured in metres. Loops accept any
## distance and wrap, so laps are simply longer distances along the same course.

const SHARP := 0.45 # radians; the ridge's sampled bends stay well below this

var points := PackedVector2Array()
var meters := PackedFloat32Array()
var length := 0.0
var loop := false
## Sharp street corners as [distance, side] with side 1 for a right turn.
var corners: Array = []


## Join the stops along connected streets. "bridge" stands for the summit bridge.
static func through(roads, stops: Array, closed := false):
	var course = new()
	course.loop = closed
	var places: Array[Vector2] = []
	for stop: Variant in stops:
		places.append(roads.closest(Vector2(0.0, roads.bridge_z) if stop is String else stop))
	if closed:
		places.append(places[0])
	for i in range(1, places.size()):
		for p: Vector2 in roads.route(places[i - 1], places[i]):
			course._append(p)
	course._find_corners()
	return course


func _append(p: Vector2) -> void:
	if not points.is_empty():
		var gap := points[-1].distance_to(p)
		if gap < 0.05:
			return
		# A stop just beside a crossing makes the route step over it and back.
		if points.size() > 1 and gap < 1.0 and points[-2].distance_to(p) < 0.05:
			length -= gap
			points.remove_at(points.size() - 1)
			meters.remove_at(meters.size() - 1)
			return
		# Merge collinear street nodes, so a straight is one segment.
		if points.size() > 1 and points[-2].direction_to(points[-1]).dot(points[-1].direction_to(p)) > 0.999999:
			length += gap
			points[-1] = p
			meters[-1] = length
			return
		length += gap
	points.append(p)
	meters.append(length)


func _find_corners() -> void:
	corners.clear()
	for i in range(1, points.size() - 1):
		_corner(meters[i], points[i] - points[i - 1], points[i + 1] - points[i])
	if loop and points.size() > 2:
		_corner(length, points[-1] - points[-2], points[1] - points[0])


func _corner(s: float, incoming: Vector2, outgoing: Vector2) -> void:
	var angle := incoming.angle_to(outgoing)
	if absf(angle) > SHARP:
		corners.append([s, int(signf(angle))])


func wrapped(s: float) -> float:
	return fposmod(s, length) if loop else clampf(s, 0.0, length)


func _segment(s: float) -> int:
	return clampi(meters.bsearch(s, false) - 1, 0, meters.size() - 2)


func at(s: float) -> Vector2:
	s = wrapped(s)
	var i := _segment(s)
	return points[i].move_toward(points[i + 1], clampf(s - meters[i], 0.0, meters[i + 1] - meters[i]))


func forward(s: float) -> Vector2:
	if not loop:
		s = clampf(s, 2.0, length - 2.0)
	return at(s - 2.0).direction_to(at(s + 2.0))


func right(s: float) -> Vector2:
	var f := forward(s)
	return Vector2(-f.y, f.x)


## Distance of the course point nearest to p, looking only between two
## distances. Passing near a later block therefore never advances anyone.
func project(p: Vector2, first: float, last: float) -> float:
	if not loop:
		first = clampf(first, 0.0, length)
		last = clampf(last, first, length)
	var best := INF
	var result := first
	var s := first
	while s < last - 0.01:
		var base := floorf((s + 0.001) / length) * length if loop else 0.0
		var i := _segment(s - base)
		var stop := minf(last, base + meters[i + 1])
		if stop <= s: # rounding landed just short of a vertex
			s += 0.002
			continue
		var dir := points[i].direction_to(points[i + 1])
		var t := clampf((p - points[i]).dot(dir), s - base - meters[i], stop - base - meters[i])
		var offset := p.distance_squared_to(points[i] + dir * t)
		if offset < best - 0.0001:
			best = offset
			result = base + meters[i] + t
		s = stop
	return result


## Street points from one distance to another, including both ends.
func slice(first: float, last: float) -> PackedVector2Array:
	var out := PackedVector2Array([at(first)])
	var s := first
	while s < last - 0.01:
		var base := floorf((s + 0.001) / length) * length if loop else 0.0
		var stop := base + meters[_segment(s - base) + 1]
		if stop <= s:
			s += 0.002
			continue
		s = minf(stop, last)
		out.append(at(s))
	return out


## Checkpoints of one lap as [distance, side]: one ahead of each street corner,
## then enough between them that no two are more than "spacing" apart.
func checkpoints(spacing: float, finish: float, lead := 26.0) -> Array:
	var fixed: Array = []
	for corner: Array in corners:
		var s: float = corner[0] - lead
		if s > 55.0 and s < finish - 45.0:
			fixed.append([s, corner[1]])
	fixed.append([finish, 0])
	var out: Array = []
	var last := 0.0
	for gate: Array in fixed:
		var gap: float = gate[0] - last
		var pieces := maxi(1, ceili(gap / spacing))
		for k in range(1, pieces):
			out.append([last + gap * k / pieces, 0])
		out.append(gate)
		last = gate[0]
	return out
