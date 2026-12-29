extends RefCounted
## A race course as pure geometry: used by the server to judge races and by clients to
## draw the way. The server alone decides whether a gate was passed.

## Points are road centres in metres; "ridge" stands for the mountain road.
## "gates" is the spacing between checkpoints, "loop" allows laps.
const TRACKS := [
	{"title": "Coast sprint", "modes": ["race", "time"], "points": [[-480, 265], [-480, -320], [0, -320], [0, 0], [320, 0], [320, 320], [-415, 320]], "gates": 160.0, "loop": false},
	{"title": "Downtown circuit", "modes": ["race", "time", "drift"], "points": [[0, 108], [0, 0], [160, 0], [160, 160], [0, 160], [0, 108]], "gates": 80.0, "loop": true},
	{"title": "Harbor circuit", "modes": ["race", "time"], "points": [[-320, 240], [-320, 0], [160, 0], [160, 320], [-320, 320], [-320, 240]], "gates": 160.0, "loop": true},
	{"title": "Azure Ridge", "modes": ["race", "time"], "points": [[-480, -160], "ridge", [480, -160]], "gates": 125.0, "loop": false},
	{"title": "Cross-town strip", "modes": ["drag"], "points": [[400, 160], [-400, 160]], "gates": 200.0, "loop": false},
	{"title": "North strip", "modes": ["drag"], "points": [[400, -320], [-400, -320]], "gates": 200.0, "loop": false},
]
const HALF_WIDTH := 15.5
const LANES := [3.5, -3.5, 10.5, -10.5]

var track := 0
var points := PackedVector2Array()
var meters := PackedFloat32Array()
var gates := PackedFloat32Array() # distance along one lap
var length := 0.0
var loop := false


## The tracks a mode can use, as indices into TRACKS. Free roam has none.
static func tracks(mode: String) -> Array[int]:
	var out: Array[int] = []
	for i in TRACKS.size():
		if mode in TRACKS[i].modes:
			out.append(i)
	return out


func _init(roads, index: int) -> void:
	track = clampi(index, 0, TRACKS.size() - 1)
	loop = TRACKS[track].loop
	for p: Variant in TRACKS[track].points:
		if p is String:
			for q: Vector2 in roads.mountain:
				_add(q)
		else:
			_add(Vector2(p[0], p[1]))
	var count := maxi(1, roundi(length / float(TRACKS[track].gates)))
	for i in range(1, count + 1):
		gates.append(length * i / count)


func _add(p: Vector2) -> void:
	if not points.is_empty():
		var gap := points[-1].distance_to(p)
		if gap < 0.02:
			return
		length += gap
	points.append(p)
	meters.append(length)


func _segment(s: float) -> int:
	return clampi(meters.bsearch(s, false) - 1, 0, meters.size() - 2)


func at(s: float) -> Vector2:
	if loop:
		s = fposmod(s, length) if s < 0.0 or s > length else s
	var i := _segment(s)
	return points[i] + points[i].direction_to(points[i + 1]) * (s - meters[i])


func forward(s: float) -> Vector2:
	var a := at(s - 4.0)
	var b := at(s + 4.0)
	return a.direction_to(b)


## Where along the lap a car is, looking only between two distances: a road that
## passes close to a later part of the course must not count as progress.
func project(p: Vector2, from: float, to: float) -> float:
	var best := INF
	var s := from
	for i in range(_segment(from), _segment(to) + 1):
		var direction := points[i].direction_to(points[i + 1])
		var t := clampf((p - points[i]).dot(direction), maxf(0.0, from - meters[i]), maxf(0.0, minf(to, meters[i + 1]) - meters[i]))
		var gap := p.distance_squared_to(points[i] + direction * t)
		if gap < best:
			best = gap
			s = meters[i] + t
	return s


## Share of this step at which a gate was crossed forwards, or INF.
func crossing(gate: int, before: Vector2, after: Vector2) -> float:
	var center := at(gates[gate])
	var direction := forward(gates[gate])
	var a := (before - center).dot(direction)
	var b := (after - center).dot(direction)
	if a >= 0.0 or b < 0.0:
		return INF
	var t := a / (a - b)
	return t if absf((before.lerp(after, t) - center).cross(direction)) <= HALF_WIDTH else INF


## Starting place: four lanes, rows eight metres apart behind the line.
## Returns x, z and heading.
func grid(slot: int) -> Vector3:
	var direction := points[0].direction_to(points[1])
	var right := Vector2(-direction.y, direction.x)
	var p: Vector2 = points[0] - direction * (2.0 + 8.0 * (slot / LANES.size())) + right * LANES[slot % LANES.size()]
	return Vector3(p.x, p.y, atan2(-direction.x, -direction.y))


## Back on the course at a distance, in one of the lanes.
func place(s: float, lane: int) -> Vector3:
	var direction := forward(s)
	var p: Vector2 = at(s) + Vector2(-direction.y, direction.x) * LANES[posmod(lane, LANES.size())]
	return Vector3(p.x, p.y, atan2(-direction.x, -direction.y))
