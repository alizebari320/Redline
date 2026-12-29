extends Node3D

## Port Azure events. The game owns the countdown and calls step only while driving.
const Cars = preload("res://cars.gd")
const Markers = preload("res://event_markers.gd")
const PAYOUT = {"race": 2400, "drag": 1400, "time": 2000, "drift": 1800}
const DRIFT_GOAL = 4000
const DRIFT_SECONDS = 60.0
const DRIFT_BONUS = 300
const TURN_RADIUS = 22.0
const GATE_LEAD = 26.0

class Gate:
	var distance: float
	var center: Vector2
	var forward: Vector2
	var turn: int

class Rival:
	var car: Node3D
	var lane: float
	var line: float
	var accel: float
	var top: float
	var reaction: float
	var distance = 0.0
	var speed = 0.0
	var spin = 0.0
	var finish = INF
	var contact = 0.0

var mode = ""
var finished = false
var won = false
var reward = 0
var result_text = ""
var info = ""
var clock = 0.0
var target = Vector2.INF
var route = PackedVector2Array()
var rivals = PackedVector2Array()
var rank = 1
var total = 1

var _roads
var _player
var _markers: Markers
var _opponents: Array[Rival] = []
var _course = PackedVector2Array()
var _meters = PackedFloat32Array()
var _gates: Array[Gate] = []
var _next = 0
var _length = 0.0
var _limit = 0.0
var _last_pos = Vector2.ZERO
var _progress = 0.0
var _guide_time = 0.0
var _score = 0.0
var _chain = 0.0
var _last_slide = -10.0
var _bonus_until = -1.0
var _bonus_flash = -1.0

func setup(roads, player) -> void:
	_roads = roads
	_player = player
	_markers = Markers.new()
	add_child(_markers)
	_markers.setup(roads)

func cancel() -> void:
	for ai in _opponents:
		ai.car.free()
	_opponents.clear()
	if _markers:
		_markers.clear()
	mode = ""
	finished = false
	won = false
	reward = 0
	result_text = ""
	info = ""
	clock = 0.0
	target = Vector2.INF
	route = PackedVector2Array()
	rivals = PackedVector2Array()
	rank = 1
	total = 1
	_course.clear()
	_meters.clear()
	_gates.clear()
	_next = 0
	_length = 0.0
	_progress = 0.0
	_guide_time = 0.0
	_score = 0.0
	_chain = 0.0
	_last_slide = -10.0
	_bonus_until = -1.0
	_bonus_flash = -1.0

func start(event_mode: String) -> void:
	cancel()
	if not PAYOUT.has(event_mode):
		return
	mode = event_mode
	match mode:
		"race":
			# Coast highway, cross town through the center, then the long westbound sprint.
			for p in [Vector2(-480, 265), Vector2(-480, -320), Vector2(0, -320),
					Vector2(0, 0), Vector2(320, 0), Vector2(320, 320), Vector2(-415, 320)]:
				_point(p)
			_gate(135.0)
			_city_turns()
			_gate(_length - 375.0)
			_gate(_length)
			_limit = 150.0
		"drag":
			_point(Vector2(400, 160))
			_point(Vector2(-400, 160))
			for distance in [200.0, 400.0, 600.0, 800.0]:
				_gate(distance)
			_limit = 35.0
		"time":
			_point(Vector2(-480, -160))
			for p in _roads.mountain:
				_point(p)
			_point(Vector2(480, -160))
			_gate(135.0)
			# Even arc-length spacing keeps dense spline samples out of the gate count.
			var intervals = maxi(2, ceili((_length - 590.0) / 125.0))
			for i in range(intervals + 1):
				var s = lerpf(295.0, _length - 295.0, float(i) / intervals)
				var incoming = _at(s) - _at(s - 18.0)
				var outgoing = _at(s + 80.0) - _at(s + 30.0)
				var angle = incoming.angle_to(outgoing)
				_gate(s, int(signf(angle)) if absf(angle) > 0.30 else 0)
			_gate(_length - 135.0)
			_gate(_length)
			_limit = ceilf(_length / 23.0) + 6.0
		"drift":
			# Repeatable bonus loop; slides anywhere in the city still score.
			for p in [Vector2(0, 108), Vector2(0, 0), Vector2(160, 0),
					Vector2(160, 160), Vector2(0, 160), Vector2(0, 108)]:
				_point(p)
			_city_turns()
			_limit = DRIFT_SECONDS
	var forward = _course[0].direction_to(_course[1])
	_last_pos = _course[0] + Vector2(-forward.y, forward.x) * 3.5
	_player.teleport(_last_pos, atan2(-forward.x, -forward.y))
	if mode == "race" or mode == "drag":
		_spawn_rivals()
	_show_target()
	_guide(_last_pos)
	_update_info()

# Recover on the current sector, facing along the racing line. Leave enough
# approach to cross the next gate and never count a respawn as travel.
func recover() -> bool:
	if mode.is_empty() or finished:
		return false
	var s = _project(_player.pos)
	if not (mode == "drift" and _next == 0 and s >= _gates[-1].distance):
		s = minf(s, _gates[_next].distance - 12.0)
	# Keep the car off the apex, where the tangent changes in one frame.
	if mode in ["race", "drift"]:
		for i in range(1, _meters.size() - 1):
			if absf(s - _meters[i]) < 10.0:
				s = _meters[i] - 10.0
	var forward = _at(s - 2.0).direction_to(_at(s + 2.0))
	var right = Vector2(-forward.y, forward.x)
	for lane in [3.5, -3.5, 10.5, -10.5]:
		var point = _at(s) + right * lane
		var occupied = false
		for rival in rivals:
			if point.distance_squared_to(rival) < 5.0 * 5.0:
				occupied = true
				break
		if occupied:
			continue
		_player.teleport(point, atan2(-forward.x, -forward.y))
		_last_pos = _player.pos
		_progress = s
		_chain = 0.0
		_bonus_until = -1.0
		_guide(_last_pos)
		_update_info()
		return true
	return false

func _point(p: Vector2) -> void:
	if not _course.is_empty():
		var gap = _course[-1].distance_to(p)
		if gap < 0.02:
			return
		_length += gap
	_course.append(p)
	_meters.append(_length)

func _city_turns() -> void:
	for i in range(1, _course.size() - 1):
		var incoming = _course[i] - _course[i - 1]
		var outgoing = _course[i + 1] - _course[i]
		_gate(_meters[i] - GATE_LEAD, int(signf(incoming.cross(outgoing))))

func _gate(distance: float, turn: int = 0) -> void:
	var g = Gate.new()
	g.distance = distance
	g.center = _at(distance)
	g.forward = _at(distance - 4.0).direction_to(_at(distance + 4.0))
	g.turn = turn
	_gates.append(g)

func _segment(s: float) -> int:
	return clampi(_meters.bsearch(s, false) - 1, 0, _meters.size() - 2)

func _at(s: float) -> Vector2:
	var i = _segment(s)
	return _course[i].move_toward(_course[i + 1], clampf(s - _meters[i], 0.0, _meters[i + 1] - _meters[i]))

func _show_target() -> void:
	var g = _gates[_next]
	target = g.center
	var finish = mode != "drift" and _next == _gates.size() - 1
	_markers.gate(target, g.forward, g.turn, finish, mode == "drift")
	if g.turn != 0 and mode != "time":
		_markers.turn_board(_at(g.distance + GATE_LEAD), g.forward, g.turn)
	_guide_time = 0.0

## Return the sub-frame crossing fraction or INF. The finish uses the stripe,
## not a proximity radius, so either lane can win a close drag race fairly.
func _crossing(g: Gate, p: Vector2) -> float:
	var before = (_last_pos - g.center).dot(g.forward)
	var after = (p - g.center).dot(g.forward)
	# Merely approaching the plane, parking on it, or reversing across it
	# must not score. Count a forward crossing at its actual sub-frame time.
	if before >= 0.0 or after < 0.0:
		return INF
	var fraction = before / (before - after)
	var lateral = (_last_pos.lerp(p, fraction) - g.center).cross(g.forward)
	return fraction if absf(lateral) <= 15.5 else INF

func step(dt: float, night: float) -> void:
	if mode.is_empty() or finished or dt <= 0.0:
		return
	var p: Vector2 = _player.pos
	# Score only the portion of a slide inside the challenge window.
	if mode == "drift":
		dt = minf(dt, _limit - clock)
	clock += dt
	var crossed_finish = false
	# Several gates can be crossed in one physics step at high speed.
	for i in range(_next, _gates.size()):
		var fraction = _crossing(_gates[i], p)
		if fraction == INF:
			break
		_next += 1
		if mode == "drift":
			_bonus_until = clock + 2.4
			_next %= _gates.size()
			_show_target()
			break
		if _next == _gates.size():
			clock -= dt * (1.0 - fraction)
			dt *= fraction
			crossed_finish = true
			break
		_show_target()
	_progress = _length if crossed_finish else _project(p)
	if not _opponents.is_empty():
		_step_rivals(dt, night)
	if mode == "drift":
		_slide(dt)
	if clock > _limit + 0.000001 or (clock >= _limit - 0.000001 and not crossed_finish and _score < DRIFT_GOAL):
		clock = _limit
		var detail = "%d / %d PTS" % [int(_score), DRIFT_GOAL] if mode == "drift" else "%d / %d GATES" % [_next, _gates.size()]
		_end(false, "TIME UP   •   " + detail)
	elif mode == "drift" and _score >= DRIFT_GOAL:
		_end(true, "%d PTS   •   %.1f s LEFT" % [int(_score), _limit - clock])
	elif crossed_finish:
		if mode == "time":
			_end(true, "%.2f s   •   %.2f s TO SPARE" % [clock, _limit - clock])
		elif rank == 1:
			_end(true, "1 / %d   •   %.2f s" % [total, clock])
		else:
			var leader = clock
			for ai in _opponents:
				leader = minf(leader, ai.finish)
			_end(false, "%d / %d   •   +%.2f s" % [rank, total, clock - leader])
	else:
		_last_pos = p
		_guide_time -= dt
		if _guide_time <= 0.0:
			_guide(p)
		_update_info()

func _end(success: bool, text: String) -> void:
	finished = true
	won = success
	reward = PAYOUT[mode] if won else 0
	result_text = text
	info = text
	target = Vector2.INF
	route = PackedVector2Array()
	_markers.clear()

func _slide(dt: float) -> void:
	var slip = clampf(_player.drift, 0.0, 1.0)
	var speed = clampf(_player.speed, 0.0, 160.0)
	if clock - _last_slide > 1.6:
		_chain = 0.0
	if speed < 28.0 or slip < 0.12:
		return
	_chain = minf(8.0, _chain + dt)
	_last_slide = clock
	_score += (speed - 12.0) * (1.5 + 4.5 * slip) * (1.0 + _chain / 4.0) * dt
	if clock <= _bonus_until:
		_score += DRIFT_BONUS
		_bonus_until = -1.0
		_bonus_flash = clock + 1.0

func _update_info() -> void:
	var turn = _gates[_next].turn
	var cue = "RIGHT" if turn > 0 else ("LEFT" if turn < 0 else "AHEAD")
	if _next == _gates.size() - 1:
		cue = "FINISH"
	match mode:
		"race":
			info = "GATE %d/%d   %s" % [_next + 1, _gates.size(), cue]
		"drag":
			info = "%d m TO FINISH" % ceili(_length - _progress)
		"time":
			info = "GATE %d/%d   %d s LEFT" % [_next + 1, _gates.size(), ceili(_limit - clock)]
		"drift":
			var combo = "+%d" % DRIFT_BONUS if clock < _bonus_flash else "×%.1f" % (1.0 + _chain / 4.0)
			if _score == 0.0:
				combo = "SLIDE"
			info = "%d/%d  %s  %d s" % [int(_score), DRIFT_GOAL, combo, ceili(_limit - clock)]

## Restrict projection to the active sector. Passing near a later block must
## never advance the checkpoint, rank or minimap route.
func _project(p: Vector2) -> float:
	var first = _gates[_next - 1].distance if _next > 0 else 0.0
	var s = _project_sector(p, first, _gates[_next].distance)
	if mode == "drift" and _next == 0:
		# The start line divides the sector between the fourth and first turns.
		var tail = _project_sector(p, _gates[-1].distance, _length)
		if p.distance_squared_to(_at(tail)) < p.distance_squared_to(_at(s)):
			return tail
	return s

func _project_sector(p: Vector2, first: float, last: float) -> float:
	var best = INF
	var s = first
	for i in range(_segment(first), _segment(last) + 1):
		var dir = _course[i].direction_to(_course[i + 1])
		var t = clampf((p - _course[i]).dot(dir), maxf(0.0, first - _meters[i]), minf(last, _meters[i + 1]) - _meters[i])
		var offset = p.distance_squared_to(_course[i] + dir * t)
		if offset < best:
			best = offset
			s = _meters[i] + t
	return s

func _guide(p: Vector2) -> void:
	_guide_time = 0.14
	var from = _progress
	var path = PackedVector2Array([p])
	var lost = p.distance_to(_at(from)) > 32.0
	if lost:
		path = _roads.route(p, target)
		from = _gates[_next].distance
	else:
		path.append(_at(from))
	for i in range(_segment(from) + 1, _course.size()):
		path.append(_course[i])
	if mode == "drift" and from >= _gates[-1].distance:
		path.append(_course[1])
	route = path
	_markers.update_board(p)
	var arrows = PackedVector2Array()
	if not lost:
		var s = ceilf((from + 5.0) / 18.0) * 18.0
		while (mode == "drift" or s < _length - 3.0) and arrows.size() < 2 * Markers.ARROW_COUNT:
			var sample = fposmod(s, _length) if mode == "drift" else s
			arrows.append(_at(sample))
			arrows.append(_at(sample - 5.0).direction_to(_at(sample + 5.0)))
			s += 18.0
	_markers.arrows(arrows)

func _spawn_rivals() -> void:
	var drag = mode == "drag"
	for i in 3:
		var ai = Rival.new()
		ai.lane = [-3.5, 10.5, -10.5][i]
		ai.line = ai.lane if drag else [-1.8, 6.4, -6.8][i]
		ai.accel = [9.1, 9.55, 8.3][i] if drag else [7.6, 7.1, 6.65][i]
		ai.top = [59.8, 56.0, 57.5][i] if drag else [45.0, 42.5, 40.0][i]
		ai.reaction = [0.21, 0.11, 0.29][i]
		if not drag:
			ai.distance = [7.0, 3.5, 10.5][i]
			rank += 1
		ai.car = Cars.build([1, 2, 3][i], [Color("2583f4"), Color("ffb022"), Color("9851eb")][i], i, i != 1, true)
		add_child(ai.car)
		_opponents.append(ai)
		rivals.append(Vector2.ZERO)
		_place(ai, i, 0.0, false, 0.0)
	total = _opponents.size() + 1

func _step_rivals(dt: float, night: float) -> void:
	rank = 1
	for index in _opponents.size():
		var ai = _opponents[index]
		var elapsed = clampf(clock - ai.reaction, 0.0, dt)
		var target_speed = ai.top
		var travel_scale = 1.0
		if mode == "race":
			# Easy to catch after a spin, but quicker when the player pulls clear.
			target_speed += clampf((_progress - ai.distance) * 0.028, -6.5, 4.5)
			var turn = _near_turn(ai.distance)
			if turn >= 0:
				var remaining = _meters[turn] - TURN_RADIUS - ai.distance
				var radius = TURN_RADIUS - ai.line * _turn_side(turn)
				var apex_speed = sqrt(12.0 * radius)
				target_speed = minf(target_speed, sqrt(apex_speed * apex_speed + 23.0 * maxf(0.0, remaining)))
				if remaining <= 0.0:
					travel_scale = 4.0 * TURN_RADIUS / (PI * radius)
		if ai.distance >= _length:
			target_speed = 0.0
		ai.contact -= dt
		var braking = ai.speed > target_speed + 0.2
		# Both sprints have limited run-out between the stripe and the bay.
		var accel = 32.0 if ai.distance >= _length else (15.0 if braking else ai.accel)
		var speed = move_toward(ai.speed, target_speed, accel * elapsed)
		var traveled = (ai.speed + speed) * 0.5 * elapsed
		ai.speed = speed
		ai.spin = fmod(ai.spin + traveled / 0.335, TAU)
		ai.distance += traveled * travel_scale
		if ai.distance >= _length and ai.finish == INF:
			ai.finish = clock - elapsed * (ai.distance - _length) / maxf(0.001, traveled)
		ai.distance = minf(ai.distance, _length + 64.0)
		var ahead = ai.distance > _progress
		if _next == _gates.size():
			ahead = ai.finish < clock - 0.0001
		if ahead:
			rank += 1
		_place(ai, index, night, braking, elapsed)
		if _next < _gates.size() and ai.finish == INF:
			_contact(ai, rivals[index])

func _contact(ai: Rival, position_2d: Vector2) -> void:
	var forward = Vector2.UP.rotated(-ai.car.rotation.y)
	var correction: Vector2 = _player.overlap(position_2d, forward)
	if correction.is_zero_approx():
		return
	var n = correction.normalized()
	var closing: float = (forward * ai.speed - _player.velocity).dot(n)
	if ai.contact <= 0.0 and closing > 1.5:
		_player.impact(n, minf(12.0, closing * 0.45))
		ai.contact = 0.45
	# A rival behind us must yield instead of accelerating us down the course.
	if n.dot(forward) > 0.5:
		ai.speed = minf(ai.speed, maxf(0.0, _player.velocity.dot(forward)))
	_player.separate(correction, forward * ai.speed)

func _near_turn(s: float) -> int:
	for i in range(1, _course.size() - 1):
		if s < _meters[i] + TURN_RADIUS:
			return i
	return -1

func _turn_side(i: int) -> float:
	return signf((_course[i] - _course[i - 1]).cross(_course[i + 1] - _course[i]))

func _place(ai: Rival, index: int, night: float, braking: bool, dt: float) -> void:
	var s = ai.distance
	var edge = _segment(s)
	var forward = _course[edge].direction_to(_course[edge + 1])
	var lane = lerpf(ai.lane, ai.line, smoothstep(55.0, 155.0, s))
	var pos = _course[edge] + forward * (s - _meters[edge])
	var steer = 0.0
	# Concentric, lane-specific quarter-circles, tangent to each approach/exit.
	var corner = _near_turn(s)
	if corner >= 0 and s > _meters[corner] - TURN_RADIUS:
		var side = _turn_side(corner)
		var incoming = _course[corner - 1].direction_to(_course[corner])
		var outgoing = _course[corner].direction_to(_course[corner + 1])
		var center = _course[corner] + (outgoing - incoming) * TURN_RADIUS
		var t = (s - _meters[corner] + TURN_RADIUS) / (2.0 * TURN_RADIUS)
		var rotation_angle = side * t * PI * 0.5
		pos = center - outgoing.rotated(rotation_angle) * TURN_RADIUS
		forward = incoming.rotated(rotation_angle)
		steer = -side * 0.20
	pos += Vector2(-forward.y, forward.x) * lane
	rivals[index] = pos
	ai.car.position = Vector3(pos.x, 0.0, pos.y)
	ai.car.rotation.y = atan2(-forward.x, -forward.y)
	var boost = mode == "drag" and dt > 0.0 and s > 70.0 and s < 230.0
	Cars.animate(ai.car, ai.spin, steer, braking, night > 0.28, -1.0, boost)
