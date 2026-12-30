extends Node3D
## The game owns the simulation clock. All positions here are ground-plane (x,z).

const Glide = preload("res://vehicles/glide.gd")
const Cars = preload("res://cars.gd")
const Network = preload("res://traffic_lanes.gd")
const Force = preload("res://police/force.gd")
const START := Vector2(-476.5, 265.0)
const MAX_TRAFFIC := 32
const MODELS := [1, 1, 1, 2, 2, 3, 3, 0, 4]
const PAINT := [0xbec9d6ff, 0x285190ff, 0xd89630ff, 0x415268ff, 0xede8dcff,
	0x235c62ff, 0x853031ff, 0x797d89ff, 0x777496ff, 0x273241ff]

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
	var velocity: Vector2:
		get: return heading * speed

## Pursuits, patrols and closures. The names below stay for everyone who reads them here.
var police := Force.new()
var heat: int:
	get: return police.heat
var busted: bool:
	get: return police.busted
var escaped: bool:
	get: return police.escaped
var escape_progress: float:
	get: return police.escape_progress
var capture_progress: float:
	get: return police.capture_progress
var cop_positions: PackedVector2Array:
	get: return police.positions
var _police: Array:
	get: return police.units
var traffic_positions := PackedVector2Array()

var _roads
var _player
var _network: Network
var _random := RandomNumberGenerator.new()
var _traffic: Array[Driver] = []
var _sites: Array[Network.Site] = []
var _ring: Array[Network.Site] = []
var _center := Vector2.INF
var _density := 0.75
var _clock := 0.0
var _signal_axis := -2
var _night := 0.0
var _last_pos := Vector2.INF


func setup(roads, player) -> void:
	_roads = roads
	_player = player
	_network = Network.new(roads)
	if not police.is_inside_tree():
		add_child(police)
		police.setup(self, roads, player)
	reset()


func reset() -> void:
	police.reset()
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
	police.set_enforcement(on)


func clear_pursuit() -> void:
	police.clear()


func start_pursuit(level: int = 1) -> void:
	police.start(level)


## The cars police have to drive around.
func civilians() -> Array:
	return _traffic


## Direction with a green light: 0 north/south, 1 east/west, -1 none.
func signal_axis() -> int:
	return _signal_axis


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
		police.step(delta, night)
	_publish()


func _new_car() -> Driver:
	var car := Driver.new()
	var id: int = MODELS[_random.randi_range(0, MODELS.size() - 1)]
	var paint := Color.hex(PAINT[_random.randi_range(0, PAINT.size() - 1)])
	car.model = Cars.build(id, paint, 0, false, false)
	Glide.start(car.model)
	add_child(car.model)
	return car


func _resize_traffic() -> void:
	var count := roundi(MAX_TRAFFIC * _density)
	while _traffic.size() > count:
		var car: Driver = _traffic.pop_back()
		car.model.queue_free()
	while _traffic.size() < count:
		_traffic.append(_new_car())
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
	for car in police.bodies:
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
	for unit in police.bodies:
		var to_unit := unit.pos - car.pos
		if to_unit.length_squared() < 28.0 * 28.0 and absf(car.heading.cross(to_unit)) < 3.0:
			if car.heading.dot(to_unit) > 0.0:
				desired = minf(desired, sqrt(15.0 * maxf(to_unit.length() - 6.0, 0.0)))
			elif unit.lights:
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
	police.crash(closing, _player.speed > 80.0 and normal.dot(_player.velocity) < -16.0 and closing > 13.0)
	_player.impact(normal, minf(42.0, closing * 0.72))
	car.cooldown = 0.7
	car.stagger = clampf(closing * 0.038, 0.18, 1.3)
	car.speed *= 0.34
	_player.separate(separation, car.heading * car.speed)
	# Ease into the deflection over several frames instead of jumping lanes.
	car.slide_target = (-1.0 if car.heading.cross(normal) > 0.0 else 1.0) * minf(2.7, closing * 0.12)


func _publish() -> void:
	traffic_positions.clear()
	for car in _traffic:
		if car.pos.is_finite():
			traffic_positions.append(car.pos)
		_show_car(car)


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
	Glide.move(car.model, Vector3(car.pos.x, height, car.pos.y), Vector3(pitch, atan2(-car.heading.x, -car.heading.y) - car.slide * 0.11, 0.0))
	Cars.animate(car.model, car.spin, car.steer, car.braking, _night > 0.35, -1.0, false)
