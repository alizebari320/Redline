extends RefCounted
## Drives a VehicleSim the way a person would: only through pedals and steering,
## on the same tyres as the player. No nodes, no randomness, no rails.
##
##   setup(roads, spec, upgrades, skill)   place(pos, yaw)
##   follow(path, loop)    drive a course; "progress" counts metres of that path
##   chase(point, velocity) hunt a moving target across the road network
##   step(dt, others)      think and advance "sim"; others need pos and velocity
## Contact is the caller's job: ai.sim.collide(other_sim) after everyone moved.

const Sim = preload("res://vehicles/vehicle_sim.gd")
const SPACING := 4.0 # metres between points of the driving line
const REPLAN := 0.45 # seconds between route updates during a chase
const DIRECT := 48.0 # distance below which a visible target is steered at directly
const CAR_WIDTH := 2.7 # lateral room wanted between two centres
const TOUCHING := Sim.CONTACT_WIDTH + 0.25 # lateral distance at which passing is safe
const NOSE_TO_TAIL := Sim.CONTACT_WIDTH + Sim.BODY_ARM * 2.0 # centres of two cars in line that touch
const CUTTING := 50.0 # m^2, a car runs this times the curvature inside its line
const KERB := 2.0 # metres from the line to the edge of the road
const YAW_GAIN := 0.6
const FOLLOW := 0.75 # share of the brakes that the distance to the car ahead counts on
const TURNING := 0.7 # how much of the tyres a full turn keeps from the brakes
const RESERVE := 0.86
const LOOK := 0.05 # seconds between two looks at the other cars
const CREEP := 3.2 # m/s kept behind a standing car, so that the driver notices being stuck

var sim := Sim.new()
var progress := 0.0 # metres along the followed path; keeps counting on a loop
var finished := false
var length := 0.0 # metres of the followed path
var controls := {}

# Tuning by the owner. All of it may change at any time.
var skill := 0.5
var pace := 1.0 # scales cornering and top speed; keep within 0.85..1.1 to stay fair
var lane := 0.0 # metres right of the ideal line
var swing := 6.0 # how far the line may leave the given path to open up corners
var speed_limit := INF # m/s
var nitro := true # allowed to boost on straights
var wet := 0.0
var gap := 0.0 # metres to stay behind the target during a chase

var _roads
var _line := PackedVector2Array()
var _station := PackedFloat32Array() # metres of the original path at each line point
var _way := PackedVector2Array() # direction of the line at each point
var _bend := PackedFloat32Array() # curvature, positive to the right
var _fast := PackedFloat32Array() # planned speed in m/s
var _kerbs := PackedVector3Array() # the next stretch: metres free left and right, sharpest bend
var _corners_at := PackedInt32Array() # number of the corner that comes next at each point
var _corner := -1
var _habit := 0 # what this driver's mistakes are drawn from
var _haste := 0.0 # seconds by which it brakes late for this corner
var _bold := 1.0 # how much of its speed it takes through
var _miss := 0.0 # metres beside the line
var _planned_wet := 0.0
var _planned_pace := 0.0
var _pedals := {"gas": 0.0, "brake": 0.0, "steer": 0.0, "handbrake": false, "boost": false, "wet": 0.0, "response": 1.15}
var _index := 0
var _walk := 0 # counts the steps, for a wider search now and then
var _along := 0.0 # share of the current line segment
var _loop := false
var _laps := 0
var _chasing := false
var _target := Vector2.INF
var _target_velocity := Vector2.ZERO
var _replan := 0.0
var _shift := 0.0 # current sideways offset, moves smoothly
var _stuck := 0.0
var _reverse := 0.0
var _blocks := PackedVector3Array() # cars to get past: room to add at this speed, metres beside, speed that avoids them
var _free_left := -99.0 # how far the cars alongside let us move
var _free_right := 99.0
var _caution := INF # m/s, highest speed that still avoids the cars ahead
var _look := 0.0 # seconds until the next look at the other cars
var _minding := false # they decide where we go: to _held, between _low and _high
var _reserve := 1.0 # share of the corner speed beside somebody slow
var _held := 0.0
var _low := 0.0
var _high := 0.0
var _grip := 24.0 # lateral grip in m/s^2 at low speed

static var _lines := {} # the last few prepared courses, shared by a field of cars


func setup(roads, spec, upgrades: Dictionary = {}, ability: float = 0.5) -> void:
	_roads = roads
	skill = clampf(ability, 0.0, 1.0)
	sim.damage_mode = Sim.Damage.OFF
	sim.setup(roads, spec, upgrades)
	stop()


func place(pos: Vector2, yaw: float) -> void:
	sim.place(pos, yaw)
	_stuck = 0.0
	_reverse = 0.0
	_replan = 0.0
	_shift = lane
	_habit = hash(Vector3i(roundi(pos.x * 10.0), roundi(pos.y * 10.0), roundi(skill * 100.0))) & 0xFFFFFF
	_corner = -1
	_look = absf(fmod(pos.x + pos.y, LOOK)) # not everybody in the same step
	_find(true)


## Forget the course; the car brakes to a halt.
func stop() -> void:
	_line = PackedVector2Array()
	_chasing = false
	finished = false
	progress = 0.0
	length = 0.0
	_laps = 0
	_index = 0


func follow(path: PackedVector2Array, loop: bool = false) -> void:
	stop()
	_loop = loop
	var key := hash([path, loop, swing])
	if not _lines.has(key):
		if _lines.size() > 6:
			_lines.clear()
		_lines[key] = _prepare(path, loop, swing, _roads)
		_lines[key].append(_margins(_lines[key]) if swing > 0.5 else PackedVector3Array())
		_lines[key].append(_corners(_lines[key][3], loop) if swing > 0.5 else PackedInt32Array())
	_use(_lines[key])
	_find(true)


func chase(target: Vector2, velocity: Vector2) -> void:
	if not _chasing:
		stop()
		_chasing = true
		_replan = 0.0
	_target = target
	_target_velocity = velocity


func step(dt: float, others: Array = []) -> void:
	if dt <= 0.0:
		return
	controls = _drive(dt, others)
	sim.advance(dt, controls)
	if not _chasing:
		_find(false)


# --- The line ---------------------------------------------------------------

func _use(plan: Array) -> void:
	_line = plan[0]
	_station = plan[1]
	_way = plan[2]
	_bend = plan[3]
	length = plan[4]
	_kerbs = plan[5] if plan.size() > 5 else PackedVector3Array()
	_corners_at = plan[6] if plan.size() > 6 else PackedInt32Array()
	_corner = -1
	_haste = 0.0
	_bold = 1.0
	_miss = 0.0
	_planned_pace = 0.0


## Even spacing, then a minimum-bending line inside the allowed swing.
## "roads" keeps the line on roads too narrow for the whole swing.
static func _prepare(path: PackedVector2Array, loop: bool, room: float, roads = null) -> Array:
	var raw := PackedVector2Array()
	for p in path:
		if raw.is_empty() or raw[-1].distance_to(p) > 0.05:
			raw.append(p)
	if raw.size() < 2:
		return [PackedVector2Array(), PackedFloat32Array(), PackedVector2Array(), PackedFloat32Array(), 0.0]
	if loop and raw[0].distance_to(raw[-1]) > 0.05:
		raw.append(raw[0])
	var total := 0.0
	for i in range(1, raw.size()):
		total += raw[i - 1].distance_to(raw[i])
	var count := maxi(3, ceili(total / SPACING))
	var gap_length := total / count
	var line := PackedVector2Array()
	var station := PackedFloat32Array()
	var segment := 0
	var passed := 0.0
	var part := raw[0].distance_to(raw[1])
	for i in count + 1:
		var s := i * gap_length
		while s > passed + part and segment < raw.size() - 2:
			passed += part
			segment += 1
			part = raw[segment].distance_to(raw[segment + 1])
		line.append(raw[segment].lerp(raw[segment + 1], clampf((s - passed) / part, 0.0, 1.0)))
		station.append(s)
	if loop:
		line.remove_at(count) # the same place as the first point
		station.remove_at(count)
	# Square street corners first become rounded ones.
	var rooms := _swings(line, room, roads)
	_soften(line, loop, 14 if room > 0.5 else 26)
	if room > 0.5:
		_open(line, loop, rooms)
		_keep_on(line, loop, rooms, room, roads)
	_soften(line, loop, 2)
	if not loop:
		# Something to steer at after the finish.
		var way := line[-2].direction_to(line[-1])
		for i in range(1, 17):
			line.append(line[count] + way * SPACING * i)
			station.append(total + SPACING * i)
	return [line, station, _directions(line, loop), _curvature(line, loop), total]


## How far the line may leave each point of the path: less on a narrow road.
static func _swings(line: PackedVector2Array, room: float, roads) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(line.size())
	out.fill(room)
	if roads != null and room > 0.5 and roads.has_method("half_width"):
		for i in line.size():
			out[i] = clampf(roads.half_width(roads.segment_at(line[i])) - KERB, 0.5, room)
	return out


## Rounding a corner between narrow roads cuts across its inside: move back onto the road.
static func _keep_on(line: PackedVector2Array, loop: bool, rooms: PackedFloat32Array, room: float, roads) -> void:
	if roads == null:
		return
	var ways := _directions(line, loop)
	for i in line.size():
		if rooms[i] >= room:
			continue
		var edge := Vector2(-ways[i].y, ways[i].x) * KERB
		var p: Vector2 = roads.confine(line[i] + edge) - edge
		line[i] = roads.confine(p - edge) + edge


## Averages every point with its neighbours. The three points in hand are carried
## along: this is most of the work of preparing a course.
static func _soften(line: PackedVector2Array, loop: bool, rounds: int) -> void:
	var last := line.size() - 1
	for pass_index in rounds:
		var first := line[0]
		var before := line[last]
		var here := first
		if not loop: # the ends stay where they are
			before = first
			here = line[1]
		for i in range(0 if loop else 1, last):
			var next := line[i + 1]
			line[i] = here * 0.5 + (before + next) * 0.25
			before = here
			here = next
		if loop:
			line[last] = here * 0.5 + (before + first) * 0.25


## Relax the bending energy, coarse to fine, without leaving the allowed band.
static func _open(line: PackedVector2Array, loop: bool, rooms: PackedFloat32Array) -> void:
	var n := line.size()
	var middle := line.duplicate()
	for stride: int in [16, 8, 4, 2, 1]:
		var knots := PackedInt32Array()
		for i in range(0, n, stride):
			knots.append(i)
		if not loop and knots[-1] != n - 1:
			knots.append(n - 1)
		var k := knots.size()
		if k < 6:
			continue
		for pass_index in int(9.0 * sqrt(stride)):
			for j in range(0 if loop else 1, k if loop else k - 1):
				var a := line[knots[(j - 1 + k) % k]]
				var b := line[knots[(j + 1) % k]]
				var i := knots[j]
				var p := (a + b) * 0.5
				if loop or (j > 1 and j < k - 2):
					p = (a + b) * (2.0 / 3.0) - (line[knots[(j - 2 + k) % k]] + line[knots[(j + 2) % k]]) / 6.0
				line[i] = middle[i] + (p - middle[i]).limit_length(rooms[i])
		if stride == 1:
			break
		# Fill in between the knots with their sideways offsets.
		for j in (k if loop else k - 1):
			var from := knots[j]
			var to := knots[(j + 1) % k] if j < k - 1 else n
			var a := line[from] - middle[from]
			var b := line[to % n] - middle[to % n]
			for i in range(from + 1, to):
				line[i] = middle[i] + a.lerp(b, float(i - from) / (to - from))


static func _directions(line: PackedVector2Array, loop: bool) -> PackedVector2Array:
	var n := line.size()
	var out := PackedVector2Array()
	out.resize(n)
	for i in n:
		var before := line[(i - 1 + n) % n] if loop or i > 0 else line[0]
		var after := line[(i + 1) % n] if loop or i < n - 1 else line[n - 1]
		out[i] = before.direction_to(after)
	return out


static func _curvature(line: PackedVector2Array, loop: bool) -> PackedFloat32Array:
	var n := line.size()
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		if not loop and (i == 0 or i == n - 1):
			continue
		var a := line[i] - line[(i - 1 + n) % n]
		var b := line[(i + 1) % n] - line[i]
		var span := (a.length() + b.length()) * 0.5
		out[i] = a.angle_to(b) / maxf(0.1, span)
	return out


## Which corner comes next at each point, or is being driven. On a loop the last
## straight belongs to the first corner.
static func _corners(bend: PackedFloat32Array, loop: bool) -> PackedInt32Array:
	var out := PackedInt32Array()
	out.resize(bend.size())
	var number := 0
	var calm := -1 # points since the last bend, -1 before the first one
	for i in bend.size():
		if absf(bend[i]) > 0.008: calm = 0
		elif calm >= 0: calm += 1
		if calm > 3:
			number += 1
			calm = -1
		out[i] = number
	if loop and number > 0 and calm < 0:
		for i in range(bend.size() - 1, -1, -1):
			if out[i] != number: break
			out[i] = 0
	return out


## Nobody drives every corner alike. The less skill, the more the braking point, the
## speed and the line are off, and now and then one is misjudged altogether. All of it
## follows from the place on the grid, so a race can be repeated.
func _approach(corner: int) -> void:
	_corner = corner
	var slack := 1.0 - skill
	var luck := hash(Vector3i(_habit, corner, _laps))
	_haste = slack * ((luck & 255) / 255.0 * 0.5 - 0.32)
	_bold = 1.0 + slack * ((luck >> 8 & 255) / 255.0 - 0.6) * 0.10
	_miss = slack * ((luck >> 16 & 255) / 255.0 - 0.5) * 2.6
	if (luck >> 24 & 255) / 255.0 < slack * 0.14:
		_haste = 0.2 + 0.25 * slack # brakes too late and runs wide


## Room between the line and the kerbs. Each point knows the narrowest place and
## the sharpest bend of the next 32 metres, so that nobody is led past a car into
## the corner of a house.
func _margins(plan: Array) -> PackedVector3Array:
	var line: PackedVector2Array = plan[0]
	var way: PackedVector2Array = plan[2]
	var bend: PackedFloat32Array = plan[3]
	var n := line.size()
	var here := PackedVector3Array()
	for i in n:
		var across := Vector2(-way[i].y, way[i].x)
		var inside := bend[i] * CUTTING
		here.append(Vector3(_room(line[i], -across) + minf(0.0, inside), _room(line[i], across) - maxf(0.0, inside), bend[i]))
	var out := here.duplicate()
	for i in n:
		for k in range(1, 9):
			var next := here[(i + k) % n if _loop else mini(i + k, n - 1)]
			out[i] = Vector3(minf(out[i].x, next.x), minf(out[i].y, next.y), next.z if absf(next.z) > absf(out[i].z) else out[i].z)
	return out


## Fastest sensible speed at every point: grip in corners, brakes before them.
func _plan() -> void:
	_planned_wet = wet
	_planned_pace = pace
	var n := _line.size()
	_fast.resize(n)
	_grip = Sim.TIRE * sim._grip * (1.0 - wet * sim._wet_loss) * Sim.G
	var nerve := lerpf(0.55, 0.86, skill) * pace * pace
	var lift := Sim.TIRE * sim._grip * sim.spec.downforce / sim._mass
	var top := _top_speed()
	var ground: bool = _roads.has_method("surface_at")
	for i in n:
		var hold := nerve
		if ground:
			hold *= _roads.surface_at(_line[i]).x
		var spare := absf(_bend[i]) - lift * hold
		_fast[i] = top if spare < 0.0005 else minf(top, sqrt(_grip * hold / spare))
	var brakes := minf(sim._brakes, _grip * 0.75) * lerpf(0.50, 0.78, skill)
	for round_index in (2 if _loop else 1):
		for i in range(n - 1, -1, -1):
			if i == n - 1 and not _loop:
				continue
			var j := (i + 1) % n
			var room := _line[i].distance_to(_line[j])
			_fast[i] = minf(_fast[i], sqrt(_fast[j] * _fast[j] + 2.0 * brakes * room))


func _top_speed() -> float:
	return 110.0 * lerpf(0.90, 1.0, skill) * pace


## Follow the nearest place on the line from where the car was last seen.
func _find(anywhere: bool) -> void:
	var n := _line.size()
	if n < 2:
		return
	var p := sim.pos
	var best := INF
	var found := _index
	var share := 0.0
	_walk += 1
	# From step to step the car stays on a piece of the line or goes on to the next one.
	var nearby := not anywhere and _walk % 16 != 0
	if nearby:
		var i := _index
		if not _loop: i = mini(i, n - 2)
		for guard in 3:
			var a := _line[i]
			var way := _line[(i + 1) % n] - a
			var t := (p - a).dot(way) / maxf(0.0001, way.length_squared())
			found = i
			share = clampf(t, 0.0, 1.0)
			best = p.distance_squared_to(a + way * share)
			if t <= 1.0 or not _loop and i >= n - 2:
				nearby = t >= 0.0 or i != _index
				break
			i = (i + 1) % n
	if not nearby: # search some way around, or everywhere
		best = INF
		for raw in range(0 if anywhere else _index - 3, n if anywhere else _index + 10):
			var i := posmod(raw, n) if _loop else raw
			if i < 0 or (not _loop and i > n - 2):
				continue
			var a := _line[i]
			var way := _line[(i + 1) % n] - a
			var t := clampf((p - a).dot(way) / maxf(0.0001, way.length_squared()), 0.0, 1.0)
			var d := p.distance_squared_to(a + way * t)
			if d < best:
				best = d
				found = i
				share = t
	if not anywhere and best > 55.0 * 55.0:
		_find(true) # thrown off or moved by the owner
		return
	if _loop and not anywhere:
		if found < n * 0.25 and _index > n * 0.75: _laps += 1
		elif found > n * 0.75 and _index < n * 0.25: _laps -= 1
	_index = found
	_along = share
	var next := _station[found + 1] if found + 1 < n else length
	progress = _laps * length + lerpf(_station[found], next, share)
	if not _loop and not _chasing and progress >= length:
		finished = true


## Point on the line some metres ahead of the car.
func _ahead(distance: float) -> Vector2:
	var n := _line.size()
	var i := _index
	var left := distance + _along * _line[i].distance_to(_line[(i + 1) % n])
	for guard in 40:
		var j := (i + 1) % n
		if not _loop and i >= n - 1: # straight on behind the end
			var beyond := (sim.pos - _line[i]).dot(_way[i])
			return _line[i] + _way[i] * (left + maxf(0.0, beyond))
		var part := _line[i].distance_to(_line[j])
		if left <= part:
			return _line[i].move_toward(_line[j], left)
		left -= part
		i = j
	return _line[i]


func _planned(distance: float) -> float:
	var n := _line.size()
	var i := _index + floori(distance / SPACING + _along)
	return _fast[posmod(i, n)] if _loop else _fast[clampi(i, 0, n - 1)]


# --- The driver -------------------------------------------------------------

func _drive(dt: float, others: Array) -> Dictionary:
	var out := _pedals
	out.gas = 0.0
	out.brake = 0.0
	out.steer = 0.0
	out.boost = false
	out.wet = wet
	var fwd := sim.forward()
	var right := Vector2(-fwd.y, fwd.x)
	var u := sim.velocity.dot(fwd)
	var mps := sim.velocity.length()
	var reach := clampf(4.5 + mps * 0.42, 6.0, 26.0)
	var aim := Vector2.INF
	var ideal := _top_speed()
	var course := fwd
	var near := Vector2.INF # where the line is, some way ahead
	var here := Vector2.ZERO # direction of the line beside the car
	var off := 0.0 # metres right of the line
	if _chasing:
		var distance := sim.pos.distance_to(_target)
		var middle := sim.pos.lerp(_target, 0.5)
		var visible: bool = distance < DIRECT and _roads.confine(middle).distance_squared_to(middle) < 1.0
		if visible:
			aim = _target + _target_velocity * clampf(distance / maxf(12.0, mps + 6.0), 0.0, 0.9)
			course = sim.pos.direction_to(aim)
			ideal = maxf(4.0, _target_velocity.dot(course) + (distance - gap) * 0.9)
			_replan = 0.0
		else:
			_replan -= dt
			if _replan <= 0.0 or _line.size() < 2:
				_replan = REPLAN
				_route()
	elif _line.size() < 2 or finished and mps < 0.5:
		out.brake = 1.0 if u > 0.4 else 0.0
		return out
	if not aim.is_finite():
		if _line.size() < 2:
			return out
		if _chasing:
			_find(false)
		if absf(wet - _planned_wet) > 0.04 or absf(pace - _planned_pace) > 0.015:
			_plan()
		near = _ahead(reach)
		course = near.direction_to(_ahead(reach + 3.0))
		if course.is_zero_approx():
			course = fwd
		aim = near
		var next := (_index + 1) % _line.size()
		here = _way[_index].lerp(_way[next], _along)
		off = (sim.pos - _line[_index].lerp(_line[next], _along)).dot(Vector2(-here.y, here.x))
		if not _corners_at.is_empty() and _corners_at[_index] != _corner:
			_approach(_corners_at[_index])
		# With somebody close ahead nobody brakes late.
		var planned := _bold * _reserve * _planned(mps * (0.10 - (_haste if _blocks.is_empty() else minf(_haste, 0.0))))
		if not _kerbs.is_empty(): # inside of the line the bend is tighter
			planned *= sqrt(clampf(1.0 - _shift * _kerbs[_index].z, 0.4, 1.0))
		ideal = minf(ideal, planned)
		if finished:
			ideal = 0.0
	ideal = minf(ideal, speed_limit)

	# --- Other cars: move over, or follow when there is no room.
	var across := Vector2(-course.y, course.x)
	var want := lane + _miss + (1.0 - skill) * 0.5 * sin(progress * 0.017)
	if others.is_empty():
		_caution = INF
		_minding = false
		_reserve = 1.0
		_blocks.clear()
	else:
		_look -= dt
		if _look <= 0.0:
			_look = maxf(0.0, _look + LOOK)
			_mind(others, want, off, near, here if near.is_finite() else course, across)
		if _minding:
			want = _held
			# No time for a gentle change of lane where a car is beside us already.
			_shift = clampf(_shift, _low, _high)
		ideal = minf(ideal, _caution)
	want = clampf(want, -11.0, 11.0)
	_shift = move_toward(_shift, want, dt * (3.4 + mps * 0.07))
	aim += across * _shift
	# Keep the aim point clear of the kerb on both sides.
	if not near.is_finite() or _kerbs.is_empty() or _shift + 1.9 > _kerbs[_index].y or 1.9 - _shift > _kerbs[_index].x:
		var edge := across * (1.9 if _shift >= 0.0 else -1.9)
		aim = _roads.confine(aim + edge) - edge
		aim = _roads.confine(aim - edge) + edge

	# --- Steering: the arc that passes through the aim point.
	var to_aim := aim - sim.pos
	var heading := sim.velocity / mps if u > 6.0 else fwd
	var error := heading.angle_to(to_aim)
	var body := fwd.angle_to(to_aim)
	var curve := 2.0 * sin(clampf(error, -1.5, 1.5)) / maxf(4.0, to_aim.length())
	if u < 6.0 and absf(body) > 1.3:
		curve = signf(body) * 0.25
	var press := Sim.G + sim.spec.downforce * u * u / sim._mass
	var loose := _loose(sim.surface)
	var hold := _hold(loose)
	var peak := Sim.PEAK_FRONT * (1.0 + sim._loose_peak * loose)
	var tightest := hold * press / maxf(9.0, u * u)
	var lock := minf(sim.spec.steer_lock, atan(sim.spec.wheelbase * tightest) + peak * 1.15)
	var effort := minf(0.97, absf(curve) / tightest)
	var slip := peak * (1.0 - sqrt(1.0 - effort))
	var steer := (atan(sim.spec.wheelbase * curve) + signf(curve) * slip) / lock
	# Turn in as fast as asked and no faster. Measured against the quickest turn the
	# tyres allow: a fixed amount is lost at speed, where the car then weaves.
	steer += (sim.yaw_rate + curve * u) * YAW_GAIN / maxf(0.3, tightest * u)
	# Never carry more speed than the arc being asked for allows.
	if absf(curve) > 0.002:
		ideal = minf(ideal, sqrt(hold * press * lerpf(0.72, 0.95, skill) / absf(curve)) + 2.0)
	# Hard braking unloads the rear tyres and the smallest slide becomes a spin:
	# steer against any angle beyond the one the bend itself needs.
	if u > 6.0:
		var drift := fwd.angle_to(sim.velocity) + signf(curve) * slip - curve * sim.spec.wheelbase * 0.5
		steer += drift * clampf((u - ideal) * 0.28, 0.0, 1.0) / lock
	out.steer = clampf(steer, -1.0, 1.0)

	# --- Getting free: back away from whatever blocks the nose.
	if _reverse > 0.0:
		_reverse -= dt
		out.brake = 0.85
		out.steer = -signf(body) if absf(body) > 0.15 else 0.0
		return out
	if ideal > 3.0 and absf(u) < 1.2:
		_stuck += dt
		if _stuck > 1.3:
			_stuck = 0.0
			_reverse = 1.5
	else:
		_stuck = maxf(0.0, _stuck - dt * 2.0)

	# --- Pedals.
	var short := ideal - u
	var slide := absf(sim.velocity.dot(right)) / maxf(6.0, mps)
	if short > 0.0:
		out.gas = clampf(short * 0.6 + 0.25, 0.0, lerpf(0.88, 1.0, skill))
		out.gas *= 1.0 - 0.7 * smoothstep(0.16, 0.45, slide)
		# Use boost to build speed on clear straights. Leave room to react at high speed.
		out.boost = nitro and not _chasing and skill > 0.25 and short > 9.0 and effort < 0.25 \
			and u > 14.0 and u < 45.0 and (others.is_empty() or _blocks.is_empty())
	elif short < -0.8:
		# What the front tyres need to turn is not there for braking.
		out.brake = clampf(-short * 0.28, 0.0, sqrt(1.0 - TURNING * effort * effort))
		if u < 1.0:
			out.brake = 0.0 # holding the pedal at rest would select reverse
	return out


## Look at the other cars and settle where to go until the next look: "want" is the place
## the course asks for, "off" where we are, both in metres right of the line.
func _mind(others: Array, want: float, off: float, near: Vector2, here: Vector2, across: Vector2) -> void:
	_look_around(others, here, off, near.is_finite())
	_reserve = 1.0
	_minding = not _blocks.is_empty() or _free_left > -90.0 or _free_right < 90.0
	# Racers can change lanes without braking. In a pursuit keep aiming at
	# the moving target unless traffic actually forces a slowdown.
	if not _minding or _chasing and not is_finite(_caution):
		_minding = false
		return
	var kerb: Vector2
	if not near.is_finite():
		kerb = Vector2(_room(sim.pos, -across), _room(sim.pos, across))
	else:
		if _kerbs.is_empty():
			kerb = Vector2(_room(near, -across), _room(near, across))
		else:
			kerb = Vector2(_kerbs[_index].x, _kerbs[_index].y)
		kerb += Vector2(off, -off)
	var left := maxf(_free_left, -kerb.x)
	var right := minf(_free_right, kerb.y)
	if left > right: # squeezed: the middle of what there is, but never the kerb
		left = clampf((left + right) * 0.5, -kerb.x, maxf(-kerb.x, kerb.y))
		right = left
	var move := _dodge(want - off, left, right)
	for block in _blocks: # no way past, or only after crossing behind it: fall in
		if absf(move - block.y) < TOUCHING or move * block.y > 0.0 and absf(move) > absf(block.y) - TOUCHING:
			_caution = minf(_caution, block.z)
		# A bend that carries us wide towards somebody much slower: leave a reserve.
		if block.x > 0.3 and not _kerbs.is_empty() and _kerbs[_index].z * (move - block.y) > 0.004:
			_reserve = RESERVE
	_held = off + move
	_low = off + left
	_high = off + right


## Judge every nearby car along the course, not in a straight line, so that two
## cars in the same bend are beside each other and stay so. Finds the cars to get
## past, the room cars alongside leave, and the speed that still avoids a crash.
## "here" is the direction of the course beside the car, "off" our distance to the
## right of the line.
func _look_around(others: Array, here: Vector2, off: float, on_line: bool) -> void:
	_blocks.clear()
	_free_left = -99.0
	_free_right = 99.0
	_caution = INF
	var p := sim.pos
	var n := _line.size()
	var across := Vector2(-here.y, here.x)
	var pace_now := sim.velocity.dot(here)
	var slip := sim.velocity.dot(across)
	var sight := 16.0 + maxf(0.0, pace_now) * 2.3
	# What we can brake harder than a car ahead that is slowing down itself.
	var brakes := _braking()
	for other in others:
		if other == null or other == sim:
			continue
		var offset: Vector2 = other.pos - p
		var distance := offset.length_squared()
		if distance > sight * sight:
			continue
		var motion: Vector2 = other.velocity
		var ahead := offset.dot(here)
		var beside := offset.dot(across)
		var along := motion.dot(here)
		var drift := motion.dot(across)
		var wanted := 0.0 # the speed we would have in its place
		if on_line and absf(ahead) > 6.0:
			# Look up where the line passes the other car.
			var at := _index + _along + signf(ahead) * sqrt(distance) / SPACING
			var i := 0
			var t := 0.0
			for guard in 3:
				i = posmod(floori(at), n) if _loop else clampi(floori(at), 0, n - 2)
				var a := _line[i]
				var part := _line[(i + 1) % n] - a
				t = (other.pos - a).dot(part) / maxf(0.01, part.length_squared())
				if t >= 0.0 and t <= 1.0:
					break
				at = i + clampf(t, -5.0, 6.0)
			t = clampf(t, 0.0, 1.0)
			var j := (i + 1) % n
			var way := _way[i].lerp(_way[j], t)
			var side_way := Vector2(-way.y, way.x)
			beside = (other.pos - _line[i].lerp(_line[j], t)).dot(side_way) - off
			ahead = signf(ahead) * sqrt(maxf(0.0, distance - beside * beside))
			along = motion.dot(way)
			drift = motion.dot(side_way)
			wanted = _fast[i]
		var apart := absf(beside)
		if apart > 14.0:
			continue
		var side := 1.0 if beside > 0.0 else -1.0
		# Behind the finish everyone stops and the road may end: pass beside.
		var closing := pace_now - (minf(along, 0.0) if finished else along)
		var space := absf(ahead) - NOSE_TO_TAIL
		# Seconds until the two are alongside.
		var time := 0.0
		if space > 1.0:
			var rate := closing if ahead > 0.0 else -closing
			time = space / rate if rate > 0.1 else INF
		if ahead > 0.0:
			# The car ahead may have to brake as hard as we can: stop behind where it would.
			var most := along - 2.0
			if space > 0.0:
				most = sqrt(maxf(0.0, along) * along + 2.0 * FOLLOW * brakes * maxf(0.0, space - 1.0 - pace_now * 0.04))
			most = maxf(CREEP, most)
			# Also worth getting past: somebody we have caught up with who is slower here
			# than we would be.
			if time < 2.6 or space < 4.0 or wanted > along + 1.0 and space < 6.0 + pace_now * 0.5:
				_blocks.append(Vector3(clampf((pace_now - along) * 0.05, 0.0, 1.3), beside + clampf(drift, -6.0, 6.0) * minf(time, 0.5), most))
			# Sideways distance that will be left once both stop moving closer.
			var nearing := (slip - drift) * side
			var left := apart - (nearing * (0.15 + nearing / 16.0) if nearing > 0.0 else maxf(-1.2, nearing * minf(time, 0.35)))
			if left < TOUCHING:
				_caution = minf(_caution, most)
		if time < 0.8 and (ahead < 0.0 or apart > 1.6 or space < 0.0):
			var edge := beside + side * minf(0.0, clampf(drift * side, -7.0, 7.0) * 0.3)
			var free := edge - side * CAR_WIDTH
			if space > 1.0 and ahead < 0.0:
				free = side * maxf(0.0, free * side) # a car behind may not push us aside
			if side > 0.0: _free_right = minf(_free_right, free)
			else: _free_left = maxf(_free_left, free)


## Deceleration in m/s^2 that the brakes and tyres of this car manage now.
func _braking() -> float:
	var loose := _loose(sim.surface)
	var hold := _hold(loose)
	return minf(sim._brakes * minf(1.0, hold / (Sim.TIRE * 0.92)), hold * Sim.G * (0.94 - Sim.LOOSE_BRAKE * loose))


## Grip of the tyres on the ground under the car, and how loose that ground is, both
## as the car itself works them out.
func _hold(loose: float) -> float:
	return Sim.TIRE * sim._grip * sim.surface * (1.0 - wet * sim._wet_loss) * lerpf(1.0, sim._loose_grip, loose)


static func _loose(surface: float) -> float:
	return clampf((0.96 - surface) * 4.6, 0.0, 1.0)


## Sideways move that clears the cars around, starting from the move the course
## asks for.
func _dodge(wish: float, left: float, right: float) -> float:
	var best := clampf(wish, left, right)
	if _clear(best, 1.0):
		return best
	best = clampf(0.0, left, right)
	for share: float in [1.0, 0.0]: # past at arm's length if need be
		var cost := INF
		for block in _blocks:
			for side: float in [-1.0, 1.0]:
				var move := block.y + side * (CAR_WIDTH * 1.02 + block.x * share)
				if move >= left and move <= right and _clear(move, share):
					var price := absf(move) + absf(move - wish) * 0.3
					if price < cost:
						cost = price
						best = move
		if cost < INF:
			break
	return best


func _clear(move: float, share: float) -> bool:
	for block in _blocks:
		if absf(move - block.y) < TOUCHING + 0.1 + block.x * share:
			return false
	return true


## Free road beside a point, in metres.
func _room(p: Vector2, way: Vector2) -> float:
	var free := 12.0
	for guard in 5: # a house corner sticks out between two streets: close in on it
		var q := p + way * free
		var inside: float = q.distance_to(_roads.confine(q))
		if inside < 0.05:
			break
		free -= inside
	return free - 0.6


func _route() -> void:
	var path: PackedVector2Array = _roads.route(sim.pos, _target)
	# Only the next few corners matter before the following update.
	var kept := PackedVector2Array()
	var total := 0.0
	for p in path:
		if not kept.is_empty():
			total += kept[-1].distance_to(p)
		kept.append(p)
		if total > 260.0:
			break
	_use(_prepare(kept, false, 0.0))
	_find(true)
