extends Node3D
## The game owns the simulation clock. All positions here are ground-plane (x,z).

const Cars = preload("res://cars.gd")
const Network = preload("res://traffic_lanes.gd")
const START := Vector2(-476.5, 265.0)
const MAX_TRAFFIC := 32
const MODELS := [1, 1, 1, 2, 2, 3, 3, 0, 4]
const PAINT := [0xbec9d6ff, 0x285190ff, 0xd89630ff, 0x415268ff, 0xede8dcff,
	0x235c62ff, 0x853031ff, 0x797d89ff, 0x777496ff, 0x273241ff]
const COP_SPEED := [0.0, 32.0, 38.0, 44.0, 49.0, 55.0] # m/s

class Driver:
	var model: Node3D
	var pos := Vector2.INF
	var heading := Vector2.UP
	var speed := 0.0
	var braking := false
	var spin := 0.0
	var steer := 0.0
	var cooldown := 0.0
	var stagger := 0.0
	var slide := 0.0
	var slide_target := 0.0
	var stopped := 0.0
	# Commuter
	var road: Network.Lane
	var next: Network.Lane
	var crossing: Curve2D
	var distance := 0.0
	var cruise := 0.0
	var offset := 0.0
	var committed := false
	# Police unit
	var slot := -1
	var route := PackedVector2Array()
	var waypoint := 0
	var rethink := 0.0
	var barricade := 0.0

var heat := 0
var busted := false
var escaped := false
var escape_progress := 0.0
var cop_positions := PackedVector2Array()
var traffic_positions := PackedVector2Array()

var _roads
var _player
var _network: Network
var _random := RandomNumberGenerator.new()
var _traffic: Array[Driver] = []
var _police: Array[Driver] = []
var _sites: Array[Network.Site] = []
var _ring: Array[Network.Site] = []
var _center := Vector2.INF
var _density := 0.75
var _enforcement := true
var _clock := 0.0
var _signal_axis := -2
var _night := 0.0
var _reckless := 0.0
var _pressure := 0.0
var _pinned := 0.0
var capture_progress: float:
	get: return clampf(_pinned / (3.4 - heat * 0.18), 0.0, 1.0)
var _last_pos := Vector2.INF


func setup(roads, player) -> void:
	_roads = roads
	_player = player
	_network = Network.new(roads)
	reset()


func reset() -> void:
	clear_pursuit()
	_clock = 0.0
	_signals()
	_last_pos = _player.pos
	_cache_sites()
	for car in _traffic:
		car.pos = Vector2.INF
	_resize_traffic()
	_publish()


func set_density(fraction: float) -> void:
	_density = clampf(fraction, 0.0, 1.0)
	if _network != null:
		_resize_traffic()
		_publish()


func set_enforcement(on: bool) -> void:
	_enforcement = on
	if not on:
		clear_pursuit()


func clear_pursuit() -> void:
	for unit in _police:
		unit.model.queue_free()
	_police.clear()
	cop_positions.clear()
	heat = 0
	busted = false
	escaped = false
	escape_progress = 0.0
	_reckless = 0.0
	_pressure = 0.0
	_pinned = 0.0


func start_pursuit(level: int = 1) -> void:
	clear_pursuit()
	if not _enforcement:
		return
	if _center.distance_squared_to(_player.pos) > 50.0 * 50.0:
		_cache_sites()
	heat = clampi(level, 1, 5)
	for i in heat:
		_dispatch(i)
	_publish()


func step(dt: float, night: float) -> void:
	_night = night
	var jumped := _last_pos.distance_squared_to(_player.pos) > 100.0 * 100.0
	_last_pos = _player.pos
	if jumped or _center.distance_squared_to(_player.pos) > 50.0 * 50.0:
		_cache_sites()
	if jumped:
		for car in _traffic:
			car.pos = Vector2.INF
		_resize_traffic()
	# A slow render frame must not skip across a stop line or a car body.
	var ticks := clampi(ceili(dt * 20.0), 1, 6)
	var delta := minf(dt, 0.3) / ticks
	for _tick in ticks:
		_clock += delta
		_signals()
		for car in _traffic:
			if car.pos.distance_squared_to(_player.pos) > 365.0 * 365.0:
				_spawn(car, -1)
			if car.pos.is_finite():
				_drive(car, delta)
				if car.pos.is_finite():
					_contact(car, delta)
		if _enforcement and not busted and not escaped:
			if heat > 0:
				_chase(delta)
			else:
				# About 9 seconds at 230 km/h, or several serious at-fault hits.
				var rate := clampf((_player.speed - 200.0) / 255.0, -0.035, 0.16)
				_reckless = maxf(0.0, _reckless + delta * rate)
				if _reckless >= 1.0:
					start_pursuit()
	_publish()


func _new_car(police: bool) -> Driver:
	var car := Driver.new()
	var id: int = 5 if police else MODELS[_random.randi_range(0, MODELS.size() - 1)]
	var paint := Color("e4edf7") if police else Color.hex(PAINT[_random.randi_range(0, PAINT.size() - 1)])
	car.model = Cars.build(id, paint, 0, false, false)
	add_child(car.model)
	return car


func _resize_traffic() -> void:
	var count := roundi(MAX_TRAFFIC * _density)
	while _traffic.size() > count:
		var car: Driver = _traffic.pop_back()
		car.model.queue_free()
	while _traffic.size() < count:
		_traffic.append(_new_car(false))
	for i in count:
		if not _traffic[i].pos.is_finite():
			_spawn(_traffic[i], i)


func _cache_sites() -> void:
	_center = _player.pos
	_sites.clear()
	_ring.clear()
	for site in _network.sites:
		var d2 := _center.distance_squared_to(site.pos)
		if d2 <= 310.0 * 310.0 and site.pos.distance_squared_to(START) >= 25.0 * 25.0:
			_sites.append(site)
			if d2 >= 245.0 * 245.0:
				_ring.append(site)


func _room(pos: Vector2) -> bool:
	if pos.distance_squared_to(_player.pos) < 30.0 * 30.0 or pos.distance_squared_to(START) < 25.0 * 25.0:
		return false
	for car in _traffic:
		if pos.distance_squared_to(car.pos) < 8.0 * 8.0:
			return false
	for car in _police:
		if pos.distance_squared_to(car.pos) < 5.0 * 5.0:
			return false
	return true


func _spawn(car: Driver, seed_index: int) -> void:
	var spot: Network.Site
	var choices := _ring if seed_index < 0 and not _ring.is_empty() else _sites
	# Place a few cars on the player's street on reset. Recycled models only
	# enter at the far edge of the population, well outside the immediate race.
	if seed_index >= 0 and seed_index < 4:
		var forward := Vector2.UP.rotated(-_player.yaw)
		var aim: Vector2 = _player.pos + forward * [60.0, -65.0, 128.0, 195.0][seed_index]
		var best := INF
		for site in choices:
			var score := aim.distance_squared_to(site.pos)
			if seed_index == 0 and site.lane.entry.dot(forward) > 0.0:
				score += 500.0
			if score < best and _room(site.pos):
				spot = site
				best = score
	if spot == null and not choices.is_empty():
		var start := _random.randi_range(0, choices.size() - 1)
		for i in choices.size():
			var candidate := choices[(start + i) % choices.size()]
			if _room(candidate.pos):
				spot = candidate
				break
	if spot == null and seed_index < 0 and not _ring.is_empty():
		# A narrow stretch of ridge can exhaust the outer spawn ring.
		_spawn(car, MAX_TRAFFIC)
		return
	if spot == null:
		car.pos = Vector2.INF
		return
	car.distance = spot.distance
	_plan(car, spot.lane)
	car.pos = spot.pos
	car.heading = _tangent(car.road.path, car.distance)
	car.cruise = _random.randf_range(12.0, 17.0) + (0.0 if car.road.outer else 2.0)
	car.speed = minf(car.cruise, sqrt(12.0 * maxf(0.0, car.road.length - car.distance - Network.STOP_AHEAD)))
	car.cooldown = 0.0
	car.stagger = 0.0
	car.stopped = 0.0
	car.offset = 0.0
	car.slide = 0.0
	car.slide_target = 0.0
	car.steer = 0.0
	car.braking = false


func _plan(car: Driver, lane: Network.Lane) -> void:
	car.road = lane
	car.next = _network.choose_exit(lane, _random)
	car.crossing = Network.connector(lane, car.next)
	car.committed = false


static func _tangent(path: Curve2D, s: float) -> Vector2:
	return path.sample_baked(maxf(0.0, s - 1.0)).direction_to(path.sample_baked(s + 1.0))


func _signals() -> void:
	# North/south starts green; allow a clear interval before releasing cross traffic.
	var phase := fposmod(_clock, 16.0)
	var axis := 0 if phase < 8.0 else 1
	if fposmod(phase, 8.0) >= 6.7:
		axis = -1
	if axis != _signal_axis:
		_signal_axis = axis
		if _roads.has_method("set_signals"):
			_roads.set_signals(axis)


func _drive(car: Driver, dt: float) -> void:
	var remaining := car.road.length - car.distance
	var desired := car.cruise
	var stopping := false
	if remaining < 40.0:
		if car.road.exit.dot(car.next.entry) < 0.86:
			var corner := 7.5 if car.road.outer else 10.5
			desired = minf(desired, sqrt(corner * corner + 10.0 * maxf(remaining, 0.0)))
		if not car.committed:
			var to_line := remaining - Network.STOP_AHEAD
			if to_line < car.speed * car.speed / 16.0 - 0.45:
				car.committed = true
			elif _signal_axis != car.road.axis:
				stopping = true
				desired = minf(desired, sqrt(maxf(0.0, to_line) * 11.0))
	# Follow the next bumper, including cars already turning into this lane.
	for other in _traffic:
		if other == car or car.pos.distance_squared_to(other.pos) > 36.0 * 36.0:
			continue
		var gap := other.pos - car.pos
		var along := car.heading.dot(gap)
		if along <= 0.0 or absf(car.heading.cross(gap)) > 2.45:
			continue
		var alignment := car.heading.dot(other.heading)
		if alignment < 0.5 and (along > 10.0 or car.stopped > 1.5):
			continue
		var lead := maxf(0.0, alignment * other.speed)
		desired = minf(desired, sqrt(lead * lead + 12.0 * maxf(along - 6.2, 0.0)))
	var evade := 0.0
	var gap: Vector2 = _player.pos - car.pos
	var along := car.heading.dot(gap)
	var side := car.heading.cross(gap)
	if along > -3.0 and along < 33.0 and absf(side) < 3.2:
		var lead := car.heading.dot(_player.velocity)
		if lead < 5.0:
			# Ease past a parked car, using the spare width of this lane.
			var lateral := side + car.offset
			evade = clampf(lateral + (-2.9 if lateral > 0.0 else 2.9), -2.8, 2.8)
		if along > 0.0 and absf(side) < 2.2 and lead >= -1.0:
			desired = minf(desired, sqrt(lead * lead + 13.0 * maxf(0.0, along - 5.8)))
	for unit in _police:
		var to_unit := unit.pos - car.pos
		if to_unit.length_squared() < 28.0 * 28.0 and absf(car.heading.cross(to_unit)) < 3.0:
			if car.heading.dot(to_unit) > 0.0:
				desired = minf(desired, sqrt(15.0 * maxf(to_unit.length() - 6.0, 0.0)))
			else:
				evade = 1.6
	car.offset = move_toward(car.offset, evade, dt * 3.8)
	if car.stagger > 0.0:
		desired = 0.0
	car.braking = desired < car.speed - 0.35 or desired < 0.5
	car.speed = move_toward(car.speed, desired, dt * (10.0 if car.braking else 3.6))
	car.stopped = car.stopped + dt if car.speed < 0.35 and not stopping else 0.0
	if car.stopped > 12.0 and car.pos.distance_squared_to(_player.pos) > 95.0 * 95.0:
		_spawn(car, -1)
		return
	car.distance += car.speed * dt
	var segment_end := car.road.length + car.crossing.get_baked_length()
	if car.distance >= segment_end:
		car.distance -= segment_end
		_plan(car, car.next)
	var in_junction := car.distance >= car.road.length
	var path := car.crossing if in_junction else car.road.path
	var s := car.distance - car.road.length if in_junction else car.distance
	var forward := _tangent(path, s)
	car.steer = clampf(-car.heading.angle_to(forward) * 0.16 / maxf(dt, 0.001), -0.45, 0.45)
	car.heading = forward
	var shift := clampf(car.offset + car.slide, -2.8, 2.35 if car.road.outer else 2.8)
	car.pos = path.sample_baked(s) + Vector2(-forward.y, forward.x) * shift
	if shift != 0.0:
		car.pos = _roads.confine(car.pos)


func _contact(car: Driver, dt: float) -> void:
	car.spin = fmod(car.spin + car.speed * dt / 0.34, TAU)
	car.cooldown = maxf(0.0, car.cooldown - dt)
	car.stagger = maxf(0.0, car.stagger - dt)
	car.slide = move_toward(car.slide, car.slide_target, dt * 9.0)
	if is_equal_approx(car.slide, car.slide_target):
		car.slide_target = 0.0
	var separation: Vector2 = _player.overlap(car.pos, car.heading)
	if separation.is_zero_approx():
		return
	var normal := separation.normalized()
	var closing: float = (car.heading * car.speed - _player.velocity).dot(normal)
	if car.cooldown > 0.0 or closing < 0.5:
		_player.separate(separation, car.heading * car.speed)
		return
	if _enforcement and heat == 0 and _player.speed > 80.0 and normal.dot(_player.velocity) < -16.0 and closing > 13.0:
		_reckless += clampf(closing / 65.0, 0.28, 0.58)
	_player.impact(normal, minf(42.0, closing * 0.72))
	car.cooldown = 0.7
	car.stagger = clampf(closing * 0.038, 0.18, 1.3)
	car.speed *= 0.34
	_player.separate(separation, car.heading * car.speed)
	# Ease into the deflection over several frames instead of jumping lanes.
	car.slide_target = (-1.0 if car.heading.cross(normal) > 0.0 else 1.0) * minf(2.7, closing * 0.12)
	car.rethink = 0.0


func _dispatch(slot: int) -> void:
	var unit := _new_car(true)
	unit.slot = slot
	var forward := Vector2.UP.rotated(-_player.yaw)
	var right := Vector2(-forward.y, forward.x)
	var from_front := slot >= 2
	var offset: float = [-53.0, -90.0, 185.0, 142.0, 142.0][slot]
	var aim: Vector2 = _player.pos + forward * offset
	var candidate: Vector2 = _roads.confine(aim + right * (-6.5 if slot == 2 else 0.0))
	if slot >= 3:
		# Two cruisers can cover the outbound lanes. The other half of the
		# boulevard always remains open, with plenty of warning distance.
		var center: Vector2 = _roads.closest(aim)
		var block := center + right * (3.5 if slot == 3 else 10.5)
		if center.distance_to(aim) <= 13.0 and block.distance_to(_roads.confine(block)) < 0.1 and _room(block):
			candidate = block
			unit.barricade = 10.0
	if not _room(candidate) or (slot >= 3 and unit.barricade <= 0.0):
		var best := INF
		for site in _sites:
			var score := site.pos.distance_squared_to(aim)
			if score < best and _room(site.pos):
				candidate = site.pos
				best = score
	unit.pos = candidate
	unit.heading = right if unit.barricade > 0.0 else candidate.direction_to(_player.pos)
	unit.speed = 0.0 if unit.barricade > 0.0 else (12.0 if from_front else 8.0)
	_police.append(unit)


func _chase(dt: float) -> void:
	var nearest := INF
	var blocked := false
	for unit in _police:
		_pursue(unit, dt)
		_contact(unit, dt)
		var distance: float = unit.pos.distance_to(_player.pos)
		if distance < nearest:
			nearest = distance
			blocked = false
			if unit.waypoint < unit.route.size() - 1:
				var corner := unit.route[unit.waypoint]
				var line := Geometry2D.get_closest_point_to_segment(corner, unit.pos, _player.pos)
				blocked = corner.distance_squared_to(line) > 14.0 * 14.0
	var pinned: bool = nearest < 8.5 and _player.speed < 15.0
	_pinned = maxf(0.0, _pinned + dt * (1.0 if pinned else -2.0))
	if capture_progress >= 1.0:
		busted = true
		return
	var lost := nearest > 110.0 + 8.0 * heat or (blocked and nearest > 74.0 + 4.0 * heat)
	escape_progress = move_toward(escape_progress, 1.0 if lost else 0.0, dt / (6.0 + heat if lost else 3.0))
	if escape_progress >= 1.0:
		escaped = true
		return
	if heat < 5 and nearest < 85.0 and escape_progress == 0.0:
		_pressure += dt
		if _pressure >= 22.0 + 3.0 * heat:
			_pressure = 0.0
			_dispatch(heat)
			heat += 1


func _pursue(unit: Driver, dt: float) -> void:
	var distance: float = unit.pos.distance_to(_player.pos)
	if unit.barricade > 0.0:
		unit.barricade -= dt
		unit.braking = true
		if distance > 8.0 and distance < 195.0:
			return
		unit.barricade = 0.0
	var goal: Vector2 = _player.pos
	if unit.slot > 0 and distance > 18.0:
		# Secondary units cut toward the player's predicted exit from a block.
		var lead := minf(1.8, 0.55 * unit.slot) * clampf((distance - 18.0) / 50.0, 0.0, 1.0)
		goal = _roads.confine(goal + _player.velocity.limit_length(42.0) * lead)
	unit.rethink -= dt
	if unit.rethink <= 0.0:
		unit.rethink = 0.36 + unit.slot * 0.052
		unit.route = _roads.route(unit.pos, goal) if distance > 24.0 else PackedVector2Array()
		unit.waypoint = 1 # index zero is the snapped position of this cruiser
	var desired: float = COP_SPEED[heat]
	while unit.waypoint < unit.route.size() - 1:
		var corner := unit.route[unit.waypoint]
		var gap := unit.pos.distance_to(corner)
		if gap < 12.0:
			unit.waypoint += 1
			continue
		var after := corner.direction_to(unit.route[unit.waypoint + 1])
		if unit.pos.direction_to(corner).dot(after) < 0.82:
			desired = minf(desired, sqrt(16.0 * 16.0 + 27.0 * (gap - 12.0)))
		goal = corner
		break
	var aim := unit.pos.direction_to(goal)
	var side := 0.0
	for other in _traffic:
		var gap := other.pos - unit.pos
		if not gap.is_finite() or gap.length_squared() > 35.0 * 35.0 or gap.dot(aim) < 0.0:
			continue
		var lateral := aim.cross(gap)
		if absf(lateral) < 3.0:
			side += (-1.0 if lateral > 0.0 else 1.0) * (3.0 - absf(lateral)) * 0.22
	for other in _police:
		if other == unit:
			continue
		var gap := other.pos - unit.pos
		if gap.length_squared() < 10.0 * 10.0 and gap.dot(aim) > 0.0:
			side += -0.85 if aim.cross(gap) > 0.0 else 0.85
			if gap.length_squared() < 6.0 * 6.0:
				desired = minf(desired, other.speed)
	var angle := unit.heading.angle_to(aim.rotated(clampf(side, -0.85, 0.85)))
	var turn_rate := clampf(34.0 / maxf(unit.speed, 1.0), 0.85, 3.1)
	unit.steer = clampf(-angle, -0.5, 0.5)
	unit.heading = unit.heading.rotated(clampf(angle, -turn_rate * dt, turn_rate * dt))
	if absf(angle) > 0.65:
		desired = minf(desired, 14.0 if absf(angle) < 1.45 else 2.0)
	if distance < 38.0 and _player.speed < 30.0:
		desired = minf(desired, sqrt(23.0 * maxf(distance - 4.8, 0.0)))
	if unit.stagger > 0.0:
		desired = 0.0
	unit.braking = desired < unit.speed - 0.5 or desired < 0.5
	unit.speed = move_toward(unit.speed, desired, dt * (17.0 if unit.braking else 7.0 + heat))
	var before := unit.pos
	var move := unit.heading * unit.speed + Vector2(-unit.heading.y, unit.heading.x) * unit.slide
	unit.pos = _roads.confine(before + move * dt)
	unit.stopped = unit.stopped + dt if distance > 10.0 and before.distance_to(unit.pos) < dt else 0.0
	if unit.stopped > 1.5:
		# Pull away from a curb under our own power, never warp onto the player.
		unit.heading = unit.pos.direction_to(_roads.closest(unit.pos)).lerp(aim, 0.35).normalized()
		unit.speed = 4.0
		unit.stopped = 0.0
		unit.rethink = 0.0


func _publish() -> void:
	traffic_positions.clear()
	cop_positions.clear()
	for car in _traffic:
		if car.pos.is_finite():
			traffic_positions.append(car.pos)
		_show_car(car)
	for unit in _police:
		cop_positions.append(unit.pos)
		_show_car(unit)


func _show_car(car: Driver) -> void:
	var d2 := car.pos.distance_squared_to(_player.pos)
	car.model.visible = d2 < 265.0 * 265.0
	if not car.model.visible:
		return
	var height := 0.0
	var pitch := 0.0
	if car.pos.y < -478.0:
		height = _roads.altitude(car.pos)
		pitch = atan2(_roads.altitude(car.pos + car.heading * 2.0) - _roads.altitude(car.pos - car.heading * 2.0), 4.0)
	car.model.position = Vector3(car.pos.x, height, car.pos.y)
	car.model.rotation = Vector3(pitch, atan2(-car.heading.x, -car.heading.y) - car.slide * 0.11, 0.0)
	var siren := _clock + 0.13 * car.slot if car.slot >= 0 else -1.0
	Cars.animate(car.model, car.spin, car.steer, car.braking, _night > 0.35 or car.slot >= 0, siren, false)
