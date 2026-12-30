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
var _bend := PackedFloat32Array() # curvature
var _fast := PackedFloat32Array() # planned speed in m/s
var _planned_wet := 0.0
var _planned_pace := 0.0
var _index := 0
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
var _blocks: Array[Vector3] = [] # ahead, beside, speed of cars in the way
var _free_left := -99.0
var _free_right := 99.0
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
		_lines[key] = _prepare(path, loop, swing)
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
	_bend = plan[2]
	length = plan[3]
	_planned_pace = 0.0


## Even spacing, then a minimum-bending line inside the allowed swing.
static func _prepare(path: PackedVector2Array, loop: bool, room: float) -> Array:
	var raw := PackedVector2Array()
	for p in path:
		if raw.is_empty() or raw[-1].distance_to(p) > 0.05:
			raw.append(p)
	if raw.size() < 2:
		return [PackedVector2Array(), PackedFloat32Array(), PackedFloat32Array(), 0.0]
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
	_soften(line, loop, 14 if room > 0.5 else 26)
	if room > 0.5:
		_open(line, loop, room)
	_soften(line, loop, 2)
	if not loop:
		# Something to steer at after the finish.
		var way := line[-2].direction_to(line[-1])
		for i in range(1, 17):
			line.append(line[count] + way * SPACING * i)
			station.append(total + SPACING * i)
	return [line, station, _curvature(line, loop), total]


static func _soften(line: PackedVector2Array, loop: bool, rounds: int) -> void:
	var n := line.size()
	for pass_index in rounds:
		var before := line[n - 1]
		var first := line[0]
		for i in n:
			var here := line[i]
			if loop or (i > 0 and i < n - 1):
				line[i] = here * 0.5 + (before + (line[i + 1] if i < n - 1 else first)) * 0.25
			before = here


## Relax the bending energy, coarse to fine, without leaving the allowed band.
static func _open(line: PackedVector2Array, loop: bool, room: float) -> void:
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
				line[i] = middle[i] + (p - middle[i]).limit_length(room)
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
		out[i] = absf(a.angle_to(b)) / maxf(0.1, span)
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
		var spare := _bend[i] - lift * hold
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
	var from := 0 if anywhere else _index - 3
	var to := n - 1 if anywhere else _index + 9
	var best := INF
	var found := _index
	var share := 0.0
	for raw in range(from, to + 1):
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
		if not _loop and i >= n - 1:
			return _line[n - 1]
		var part := _line[i].distance_to(_line[j])
		if left <= part:
			return _line[i].move_toward(_line[j], left)
		left -= part
		i = j
	return _line[i]


func _planned(distance: float) -> float:
	var n := _line.size()
	var i := _index + int(distance / SPACING + _along)
	return _fast[i % n] if _loop else _fast[mini(i, n - 1)]


# --- The driver -------------------------------------------------------------

func _drive(dt: float, others: Array) -> Dictionary:
	var out := {"gas": 0.0, "brake": 0.0, "steer": 0.0, "handbrake": false, "boost": false, "wet": wet, "response": 1.15}
	var fwd := sim.forward()
	var right := Vector2(-fwd.y, fwd.x)
	var u := sim.velocity.dot(fwd)
	var mps := sim.velocity.length()
	var reach := clampf(4.5 + mps * 0.42, 6.0, 26.0)
	var aim := Vector2.INF
	var ideal := _top_speed()
	var course := fwd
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
		var near := _ahead(reach)
		course = near.direction_to(_ahead(reach + 3.0))
		if course.is_zero_approx():
			course = fwd
		aim = near
		ideal = minf(ideal, _planned(mps * 0.10))
		if finished:
			ideal = 0.0
	ideal = minf(ideal, speed_limit)

	# --- Other cars: move over, or follow when there is no room.
	var across := Vector2(-course.y, course.x)
	var want := lane + (1.0 - skill) * 0.5 * sin(progress * 0.017)
	if not others.is_empty():
		_look_around(others, course, across, u)
		if not _blocks.is_empty() or _free_left > -90.0 or _free_right < 90.0:
			var off := _shift if _line.size() < 2 else (sim.pos - _ahead(0.0)).dot(across)
			var dodge := _dodge(want - off, across)
			# Racers can change lanes without braking. In a pursuit keep aiming at
			# the moving target unless traffic actually forces a slowdown.
			if not _chasing or is_finite(dodge.y):
				want = off + dodge.x
				ideal = minf(ideal, dodge.y)
	want = clampf(want, -11.0, 11.0)
	_shift = move_toward(_shift, want, dt * (3.4 + mps * 0.07))
	aim += across * _shift
	# Keep the aim point clear of the kerb on both sides.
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
	var hold := Sim.TIRE * sim._grip * (1.0 - wet * sim._wet_loss)
	var tightest := hold * press / maxf(9.0, u * u)
	var lock := minf(sim.spec.steer_lock, atan(sim.spec.wheelbase * tightest) + Sim.PEAK_FRONT * 1.15)
	var effort := minf(0.97, absf(curve) / tightest)
	var slip := Sim.PEAK_FRONT * (1.0 - sqrt(1.0 - effort))
	var steer := (atan(sim.spec.wheelbase * curve) + signf(curve) * slip) / lock
	# Damp the swing of the tail.
	steer += (sim.yaw_rate + curve * u) * 0.10
	out.steer = clampf(steer, -1.0, 1.0)
	# Never carry more speed than the arc being asked for allows.
	if absf(curve) > 0.002:
		ideal = minf(ideal, sqrt(hold * press * lerpf(0.72, 0.95, skill) / absf(curve)) + 2.0)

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
	if short > 0.0:
		out.gas = clampf(short * 0.6 + 0.25, 0.0, lerpf(0.88, 1.0, skill))
		var slide := absf(sim.velocity.dot(right)) / maxf(6.0, mps)
		out.gas *= 1.0 - 0.7 * smoothstep(0.16, 0.45, slide)
		# Use boost to build speed on clear straights. Leave room to react at high speed.
		out.boost = nitro and not _chasing and skill > 0.25 and short > 9.0 and effort < 0.25 \
			and u > 14.0 and u < 45.0 and (others.is_empty() or _blocks.is_empty())
	elif short < -0.8:
		out.brake = clampf(-short * 0.28, 0.0, 1.0)
		if u < 1.0:
			out.brake = 0.0 # holding the pedal at rest would select reverse
	return out


## Sort nearby cars into those in the way and those alongside.
func _look_around(others: Array, course: Vector2, across: Vector2, u: float) -> void:
	_blocks.clear()
	_free_left = -99.0
	_free_right = 99.0
	for other in others:
		if other == null or other == sim:
			continue
		var offset: Vector2 = other.pos - sim.pos
		if absf(offset.x) > 130.0 or absf(offset.y) > 130.0:
			continue
		var ahead := offset.dot(course)
		var beside := offset.dot(across)
		var along: float = other.velocity.dot(course)
		if absf(ahead) < 5.8:
			if beside > 0.0: _free_right = minf(_free_right, beside - CAR_WIDTH)
			else: _free_left = maxf(_free_left, beside + CAR_WIDTH)
		elif ahead > 0.0 and ahead < 10.0 + maxf(0.0, u - along) * 2.0 and absf(beside) < 14.0:
			_blocks.append(Vector3(ahead, beside, along))


## Sideways move (x) and speed (y) that clear the cars around, starting from the
## move the course asks for. An infinite speed leaves the planned speed alone.
func _dodge(wish: float, across: Vector2) -> Vector2:
	var left := maxf(_free_left, -_room(sim.pos, -across))
	var right := minf(_free_right, _room(sim.pos, across))
	if left > right: # squeezed: stay in the middle of what there is
		left = (left + right) * 0.5
		right = left
	var best := clampf(wish, left, right)
	if not _clear(best):
		var cost := INF
		var found := best
		for block in _blocks:
			for side: float in [-1.0, 1.0]:
				var move := block.y + side * CAR_WIDTH * 1.02
				if move >= left and move <= right and _clear(move):
					var price := absf(move) + absf(move - wish) * 0.3
					if price < cost:
						cost = price
						found = move
		best = found
		if cost == INF:
			best = clampf(0.0, left, right)
	# Brake for anything the move will not clear in time.
	var limit := INF
	for block in _blocks:
		var overlap := CAR_WIDTH - 0.3 - absf(block.y)
		if overlap <= 0.0:
			continue
		var travel := absf(best) if absf(best - block.y) >= CAR_WIDTH - 0.3 else INF
		var needed := travel / 5.0 + 0.35
		var closing := sim.velocity.length() - block.z
		if closing > 0.0 and (block.x - 5.0) < closing * needed:
			limit = minf(limit, maxf(0.0, block.z) + sqrt(24.0 * maxf(0.0, block.x - 6.5)))
	return Vector2(best, limit)


func _clear(move: float) -> bool:
	for block in _blocks:
		if absf(move - block.y) < CAR_WIDTH:
			return false
	return true


## Free road beside a point, in metres.
func _room(p: Vector2, way: Vector2) -> float:
	return (_roads.confine(p + way * 12.0) - p).dot(way) - 0.6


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
