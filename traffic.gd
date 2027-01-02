extends Node3D
## The game owns the simulation clock. All positions here are ground-plane (x,z).

const Glide = preload("res://vehicles/glide.gd")
const Cars = preload("res://cars.gd")
const Network = preload("res://traffic_lanes.gd")
const Force = preload("res://police/force.gd")
const Bodies = preload("res://world/bodies.gd")
const Manners = preload("res://world/manners.gd")
const Survey = preload("res://world/lanes.gd")
const Plan = preload("res://world/plan.gd")
const Rescue = preload("res://world/rescue.gd")
const Passing = preload("res://world/passing.gd")
const START := Vector2(-476.5, 265.0)
const MAX_TRAFFIC := 32
## Seconds between the decisions of a driver, which is the longest step the rules below
## allow. Everybody moves at every step; only looking around is rationed.
const THINK := 0.05
const SEEN := 36.0 # metres ahead that a driver minds others, further when driving fast
const CENSUS := 0.5 # seconds between two counts of the cars around
const GAP := 0.6 # seconds kept behind the car in front
const JAM := 30.0 # seconds of standing that no queue or light explains
const TOUCH := 20.0 # metres: nothing further away can meet the player in this step
const AWAKE := 40.0 # metres from the player within which drivers look more often ...
const LOOK := 0.0333 # ... every so many seconds
const FAR := 150.0 # beyond this they look half as often as the others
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
	var bend := 0.0 # length of the way through the junction
	var distance := 0.0
	var cruise := 0.0
	var offset := 0.0
	var committed := false
	var waited := 0.0 # seconds at a give-way line
	var freeing := 0.0 # seconds left to drive out of a knot at a junction
	var mood := 1.0 # 0.8 patient .. 1.2 hurried
	var held := 0.0 # seconds behind something slower
	var shift := 0.0 # metres still to go sideways into the lane
	var turning := 0 # which way it leaves the lane
	var indicator := 0 # -1 left, 1 right
	var height := 0.0
	var pitch := 0.0
	# What the driver has decided, until it looks again
	var turn_to_look := 0 # spreads the decisions of different drivers over the steps
	var since := 0.0 # seconds since the last look ...
	var idle := 0.0 # ... and since it last moved
	var fresh := true # something changed: look at the next step
	var desired := 0.0 # speed it aims for
	var stopping := false # before a line
	var evade := 0.0 # place in the lane it aims for ...
	var ease := 3.8 # ... and how quickly it gets there
	var slope := 0.0
	var side := 0 # on which side it goes round the player, 0 when it does not
	var near: Array[Driver] = [] # the cars around; only the first "count" are meant
	var count := 0
	var census := 0.0 # seconds until it counts them again
	# Vehicle
	var rig: Node3D # carries the model, the shell and the lamps
	var siren := false # on a call
	var kind := 0
	var arm := 1.3
	var wide := 0.95
	var pull := 3.6 # m/s^2 away from a standstill
	var extra := 0.0 # longer than a car by this much on each side
	var shell: MeshInstance3D # body of a van, lorry, bus or taxi
	var lamps: Array[MeshInstance3D] = []
	var lit := -1 # what of it is shown, one bit for each part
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

var rescue := Rescue.new()
var passing := Passing.new()
var steady := false # no flashing, an accessibility setting
var people # world/people.gd, when it runs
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
var _last_axis := -1 # who had green last
var _night := 0.0
var _last_pos := Vector2.INF
var _turn := 0
# Open country shows further than city streets: spawn, keep and draw distances.
var _inner := 245.0
var _outer := 310.0
var _drop := 365.0
var _draw := 265.0
var _demand := 1.0
var _style := 0


func setup(roads, player) -> void:
	_roads = roads
	_player = player
	_network = Network.new(roads)
	if not police.is_inside_tree():
		add_child(police)
		add_child(rescue)
		add_child(passing)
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


## The models that a replay records. They stand below car.rig, not directly below this node.
func replay_cars() -> Array:
	var models := []
	for car in _traffic:
		if car.model: models.append(car.model)
	return models


## Works, breakdowns and the like (world/road_zone.gd), and the vehicles standing there.
var zones: Array = []
var parked: Array = []
var network: Network:
	get: return _network


## Take over the zones. Anyone standing in a lane that has just been shut leaves.
func set_zones(list: Array) -> void:
	zones = list
	for car in _traffic:
		if car.pos.is_finite() and _shut(car.road, car.distance, 6.0):
			_recycle(car)


func _shut(lane: Network.Lane, s: float, room: float) -> bool:
	for zone in zones:
		if zone.shuts(lane, s, room):
			return true
	return false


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
	var turns := maxi(1, floori(THINK / delta + 0.01))
	var close := maxi(1, floori(LOOK / delta + 0.01))
	for _tick in ticks:
		_clock += delta
		_turn += 1
		_signals()
		rescue.refresh(_traffic, police.bodies)
		for car in _traffic:
			var away := car.pos.distance_squared_to(_player.pos)
			if away > _drop * _drop:
				_recycle(car)
			if car.pos.is_finite():
				car.since += delta
				car.idle += delta
				var turn := _turn + car.turn_to_look
				if car.fresh or turn % (close if away < AWAKE * AWAKE else turns if away < FAR * FAR else 2 * turns) == 0:
					_decide(car, car.since)
					car.since = 0.0
				elif away > _draw * _draw and turn % turns != 0:
					continue # not drawn: fewer and longer steps
				_move(car, car.idle)
				if car.pos.is_finite():
					_contact(car, car.idle, away)
				car.idle = 0.0
		police.step(delta, night)
	rescue.sound(_player.pos)
	passing.follow(_traffic, _player, dt)
	_publish()


func _new_car() -> Driver:
	var car := Driver.new()
	car.turn_to_look = _traffic.size()
	car.rig = Node3D.new()
	car.rig.visible = false
	Glide.start(car.rig)
	add_child(car.rig)
	var id: int = MODELS[_random.randi_range(0, MODELS.size() - 1)]
	var paint := Color.hex(PAINT[_random.randi_range(0, PAINT.size() - 1)])
	car.model = Cars.build(id, paint, 0, false, false)
	_mount(car, car.model)
	car.mood = _random.randf_range(0.83, 1.17)
	return car


## Parts stand still on their vehicle, so one move for each vehicle is enough.
func _mount(car: Driver, part: Node3D) -> void:
	part.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	car.rig.add_child(part)


## Out of sight: come back somewhere else, or stay away while the roads are quiet.
func _recycle(car: Driver) -> void:
	car.pos = Vector2.INF
	var out := 0
	for other in _traffic:
		out += int(other.pos.is_finite())
	if out < roundi(MAX_TRAFFIC * _density * _demand):
		_spawn(car, -1)


## Change the vehicle for one that suits the road. Only ever done out of sight.
func _dress(car: Driver) -> void:
	car.kind = Bodies.choose(_random, _style, car.road.kind == Plan.HIGHWAY and car.road.link >= 0, _night)
	if car.kind == Bodies.TRUCK and car.road.kind == Plan.MOUNTAIN and car.road.link >= 0:
		car.kind = Bodies.PICKUP
	car.siren = false
	if car.kind >= Bodies.AMBULANCE:
		for other in _traffic:
			if other != car and other.kind >= Bodies.AMBULANCE and other.pos.is_finite():
				car.kind = Bodies.VAN # one at a time, or it is no longer an event
		car.siren = car.kind >= Bodies.AMBULANCE and _random.randf() < 0.7
	var size: Array = Bodies.SIZE[car.kind]
	car.arm = size[2]
	car.wide = size[1]
	car.pull = 3.6 * size[3]
	car.extra = size[0] - 2.25
	car.mood = _random.randf_range(0.83, 1.17) * size[4]
	if car.siren:
		car.mood = 1.35
	car.lit = -1
	if car.shell == null:
		car.shell = MeshInstance3D.new()
		car.shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		_mount(car, car.shell)
		for i in 5:
			var lamp := MeshInstance3D.new()
			lamp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			lamp.visible = false
			_mount(car, lamp)
			car.lamps.append(lamp)
	car.shell.visible = false
	if car.kind != Bodies.CAR:
		car.shell.mesh = Bodies.shell(car.kind, _random.randi())
	for i in (5 if car.kind >= Bodies.AMBULANCE else 3):
		car.lamps[i].mesh = Bodies.lamp(car.kind, i)


func _scrap(car: Driver) -> void:
	car.rig.queue_free()


func _resize_traffic() -> void:
	var count := roundi(MAX_TRAFFIC * _density)
	while _traffic.size() > count:
		var car: Driver = _traffic.pop_back()
		_scrap(car)
	while _traffic.size() < count:
		_traffic.append(_new_car())
	for i in count:
		if not _traffic[i].pos.is_finite() and i < roundi(count * _demand):
			_spawn(_traffic[i], i)


func _cache_sites() -> void:
	_center = _player.pos
	_sites.clear()
	_ring.clear()
	_style = Plan.style(_center)
	var town := maxf(absf(_center.x), absf(_center.y)) < 560.0
	_inner = 245.0 if town else 350.0
	_outer = 310.0 if town else 440.0
	_drop = 365.0 if town else 500.0
	_draw = 265.0 if town else 440.0
	var kind := -1
	var best := 40.0 * 40.0
	for site in _network.sites_near(_center, _outer):
		var d2 := _center.distance_squared_to(site.pos)
		if site.pos.distance_squared_to(START) >= 25.0 * 25.0:
			_sites.append(site)
			if d2 >= _inner * _inner:
				_ring.append(site)
			if d2 < best and site.lane.link >= 0:
				best = d2
				kind = site.lane.kind
	_demand = Manners.demand(_style, kind, _night)


func _room(pos: Vector2) -> bool:
	if pos.distance_squared_to(_player.pos) < 30.0 * 30.0 or pos.distance_squared_to(START) < 25.0 * 25.0:
		return false
	for car in _traffic:
		if pos.distance_squared_to(car.pos) < pow(12.0 + 2.0 * car.extra, 2): # the newcomer may be a lorry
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
			if score < best and _room(site.pos) and not _shut(site.lane, site.distance, 60.0):
				spot = site
				best = score
	if spot == null and not choices.is_empty():
		var start := _random.randi_range(0, choices.size() - 1)
		for i in choices.size():
			var candidate := choices[(start + i) % choices.size()]
			if _room(candidate.pos) and not _shut(candidate.lane, candidate.distance, 60.0):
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
	_dress(car)
	car.pos = spot.pos
	car.heading = _tangent(car.road.path, car.distance)
	car.cruise = car.road.limit * car.mood
	# As if it had been on the way for a while: ready to stop at the end of the lane, and
	# behind whoever is in front.
	car.speed = minf(car.cruise, sqrt(10.0 * maxf(0.0, car.road.length - car.distance - car.road.stop - car.extra)))
	for other in _traffic:
		if other != car and other.road == car.road and other.distance > car.distance and other.pos.is_finite():
			car.speed = minf(car.speed, _headway(other.distance - car.distance, other.speed, car.extra + other.extra))
	for zone in zones:
		car.speed = minf(car.speed, zone.pace(car.road, car.distance, car.extra))
	car.waited = 0.0
	car.held = 0.0
	car.shift = 0.0
	car.cooldown = 0.0
	car.stagger = 0.0
	car.stopped = 0.0
	car.freeing = 0.0
	car.offset = 0.0
	car.slide = 0.0
	car.slide_target = 0.0
	car.steer = 0.0
	car.braking = false
	car.desired = car.speed
	car.since = 0.0
	car.idle = 0.0
	car.fresh = true
	car.side = 0
	car.census = 0.0
	for other in _traffic:
		if other.pos.distance_squared_to(car.pos) < 120.0 * 120.0:
			other.census = 0.0


func _plan(car: Driver, lane: Network.Lane) -> void:
	car.road = lane
	car.next = _network.choose_exit(lane, _random)
	car.crossing = Network.connector(lane, car.next)
	car.bend = car.crossing.get_baked_length()
	car.committed = false
	car.waited = 0.0
	car.cruise = lane.limit * car.mood
	car.fresh = true
	for ahead: Network.Lane in [lane, car.next]:
		if ahead.link >= 0 and ahead.level.is_empty():
			Survey.survey(ahead, _roads.net)
	var turn := lane.exit.angle_to(car.next.entry)
	car.turning = 0 if absf(turn) < 0.45 else (1 if turn > 0.0 else -1)


static func _tangent(path: Curve2D, s: float) -> Vector2:
	return path.sample_baked(maxf(0.0, s - 1.0)).direction_to(path.sample_baked(s + 1.0))


func _signals() -> void:
	# North/south starts green; allow a clear interval before releasing cross traffic.
	var phase := fposmod(_clock, 16.0)
	var axis := 0 if phase < 8.0 else 1
	_last_axis = axis
	if fposmod(phase, 8.0) >= 6.7:
		axis = -1
	if axis != _signal_axis:
		_signal_axis = axis
		if _roads.has_method("set_signals"):
			_roads.set_signals(axis)


## Everybody close enough to matter before the next census.
func _count(car: Driver) -> void:
	car.census = CENSUS
	var count := 0
	var around := _sight(car.speed + 2.0) + 30.0
	for other in _traffic:
		if other != car and car.pos.distance_squared_to(other.pos) < around * around:
			if count < car.near.size(): car.near[count] = other
			else: car.near.append(other)
			count += 1
	car.count = count


## Metres within which a driver minds other cars: enough to stop behind a queue.
static func _sight(speed: float) -> float:
	return maxf(SEEN, 12.0 + speed * 0.8 + speed * speed / 13.0)


## Look around and settle on a speed and a place in the lane.
func _decide(car: Driver, dt: float) -> void:
	car.fresh = false
	car.census -= dt
	if car.census <= 0.0:
		_count(car)
	var remaining := car.road.length - car.distance
	var desired := car.cruise
	var stopping := false
	var leaving := false
	var slowed := false
	if car.road.link >= 0 and remaining > 0.0:
		desired = minf(desired, Manners.along(car.road.pace, car.distance + car.speed * 0.35))
	for zone in zones:
		desired = minf(desired, zone.pace(car.road, car.distance, car.extra))
	if remaining < 40.0 + car.speed:
		if car.road.exit.dot(car.next.entry) < 0.86:
			var corner := 7.5 if car.road.outer else 10.5
			desired = minf(desired, sqrt(corner * corner + 10.0 * maxf(remaining, 0.0)))
		var to_line := remaining - car.road.stop - car.extra
		if car.committed and car.speed < 2.5 and to_line > -0.5:
			car.committed = false # held up before it was over the line: look again
		if not car.committed:
			if to_line < car.speed * car.speed / 16.0 - 0.45:
				car.committed = true
			elif to_line < 3.0 + car.speed * car.speed / 7.0:
				if _must_wait(car):
					stopping = true
					if car.speed < 0.6:
						car.waited += dt
					desired = minf(desired, sqrt(maxf(0.0, to_line) * 11.0))
				elif to_line < 1.5:
					leaving = true
		if car.siren and remaining < 34.0 and Manners.must_wait(car, _traffic, _player, _signal_axis, car.road.destination, _last_axis):
			desired = minf(desired, 8.0) # against the lights only at a careful pace
	# Follow the next bumper, including cars already turning into this lane.
	var to_next := remaining + car.bend
	var overtaking := false
	var sight := _sight(car.speed)
	sight *= sight
	var joining := to_next < 34.0 + car.speed
	for i in car.count:
		var other := car.near[i]
		var gap := other.pos - car.pos
		if gap.length_squared() > sight:
			continue
		if joining and other.road != car.road and (other.next == car.next or other.road == car.next) \
				and not (car.road.control == Network.FREE and other.road.control != Network.FREE and other.road != car.next and not other.committed):
			# Two streams join: line up behind whoever is nearer to the shared lane.
			var ahead := to_next + other.distance
			if other.road != car.next:
				ahead = to_next - (other.road.length + other.bend - other.distance)
			if ahead > 0.0 or ahead == 0.0 and car.get_instance_id() > other.get_instance_id():
				desired = minf(desired, _headway(ahead, other.speed, car.extra + other.extra))
		var along := car.heading.dot(gap)
		if car.siren and along > -9.0 and absf(car.heading.cross(gap)) < 5.0 and car.heading.dot(other.heading) > 0.7 and absf(other.height - car.height) < 3.6:
			overtaking = true # also while alongside
		var alignment := 1.0
		if other.road == car.road and remaining > 0.0 and (other.distance < other.road.length or other.next == car.next):
			# In the same lane, round a bend as well.
			along = other.distance - car.distance
			if along <= 0.0 or absf(other.offset + other.slide - car.offset - car.slide) > 2.45:
				continue
		else:
			if along <= 0.0 or absf(car.heading.cross(gap)) > 2.45:
				continue
			if absf(other.height - car.height) > 3.6:
				continue # on the bridge above, or the road below
			alignment = car.heading.dot(other.heading)
		if alignment < 0.5:
			# Somebody crosses: in time for that, but not for everyone seen round a bend.
			if along > 10.0 + (car.speed if alignment > -0.5 else 0.0) or car.freeing > 0.0:
				continue
			# Two that block each other: one drives clear while the other stands still.
			if car.stopped > 1.5 and (other.freeing <= 0.0 or car.stopped > 7.0):
				car.freeing = 4.0
				continue
		var lead := maxf(0.0, alignment * other.speed)
		var room := _headway(along, lead, car.extra + other.extra)
		slowed = slowed or room < car.cruise * 0.86 and alignment > 0.7
		desired = minf(desired, room)
	var evade := 0.0
	var gap: Vector2 = _player.pos - car.pos
	var along := car.heading.dot(gap)
	var side := INF
	if along > -12.0 and along < 95.0 and absf(car.heading.cross(gap)) < 30.0 and absf(_player.position.y - car.height) < 3.6 + along * 0.1:
		# Where the player is seen from this car's own way on, which may bend.
		for i in 2:
			_along_way(car, car.distance + along)
			gap = _player.pos - _place
			along += _way.dot(gap)
		side = _way.cross(gap)
	# In the lane, or where the car still is on its way over from another one.
	var body := (absf(side) < 4.0 + absf(car.offset) or absf(side - car.shift) < 3.5) and along > -3.0 - car.extra * 1.9
	if not body or along > 33.0 and _way.dot(_player.velocity) > -1.0:
		car.side = 0
	else:
		var lead := _way.dot(_player.velocity)
		if lead < 5.0:
			evade = _go_round(car, along, side, lead)
			desired = minf(desired, _pass_speed)
		elif along > 0.0 and along < 33.0 and absf(side - car.offset) < 2.2:
			car.side = 0
			var room := sqrt(lead * lead + 13.0 * maxf(0.0, along - 5.8 - car.extra))
			slowed = slowed or room < car.cruise * 0.86
			desired = minf(desired, room)
	for unit in police.bodies:
		var to_unit := unit.pos - car.pos
		if to_unit.length_squared() < 28.0 * 28.0 and absf(car.heading.cross(to_unit)) < 3.0:
			if car.heading.dot(to_unit) > 0.0:
				desired = minf(desired, sqrt(15.0 * maxf(to_unit.length() - 6.0, 0.0)))
	if people:
		for p: Vector2 in people.crossing:
			var to_them := p - car.pos
			var ahead := car.heading.dot(to_them)
			if ahead > 0.0 and ahead < 34.0 and absf(car.heading.cross(to_them)) < 3.4:
				desired = minf(desired, sqrt(11.0 * maxf(0.0, ahead - 4.6 - car.extra)))
	var duty := 0
	var ease := 3.8
	if car.siren:
		if car.side == 0 and (overtaking or along > 0.0 and along < 40.0 and absf(side - car.offset) < 4.0):
			evade = -1.8 * Rescue.edge(car)
	elif not rescue.sirens.is_empty():
		duty = rescue.duty(car)
		if duty > 0 and car.side == 0:
			evade = (1.9 if car.extra < 1.0 else 1.5) * Rescue.edge(car)
			ease = clampf(car.speed * 0.6, 0.7, 3.8) # hardly any sideways without rolling
			if duty == 2 and remaining > 0.0 and not car.committed:
				desired = minf(desired, 5.0) # never slow down inside a junction
	if car.side != 0:
		ease = clampf(car.speed * 0.6, 0.6 if _way.dot(_player.velocity) > -1.0 else 2.0, 3.8)
	if leaving and desired > 2.5:
		car.committed = true # off it goes, and the others can see that
	car.desired = desired
	car.stopping = stopping
	car.evade = evade
	car.ease = ease
	_consider_lanes(car, dt, slowed and duty == 0 and not car.siren, remaining)
	if car.side != 0:
		car.indicator = car.side
	if duty == 2:
		car.indicator = int(Rescue.edge(car))
	car.freeing = maxf(0.0, car.freeing - dt)
	if car.road.link >= 0 or car.next.link >= 0:
		car.slope = atan2(_level(car, car.distance + 2.5) - _level(car, car.distance - 2.5), 5.0)


## One step along the road towards what was decided.
func _move(car: Driver, dt: float) -> void:
	car.offset = move_toward(car.offset, car.evade, dt * car.ease)
	if car.shift != 0.0:
		car.shift = move_toward(car.shift, 0.0, dt * clampf(car.speed * 0.16, 0.4, 2.4))
	var desired := car.desired if car.stagger <= 0.0 else 0.0
	car.braking = desired < car.speed - 0.35 or desired < 0.5
	car.speed = move_toward(car.speed, desired, dt * (10.0 if car.braking else car.pull))
	car.stopped = car.stopped + dt if car.speed < 0.35 and not car.stopping else 0.0
	if car.stopped > JAM and car.pos.distance_squared_to(_player.pos) > 95.0 * 95.0:
		if car.pos.distance_squared_to(_player.pos) > _draw * _draw or _hidden(car):
			_recycle(car)
			return
		car.committed = true # jammed in view: work free instead of vanishing
		car.stopped = 0.0
	car.distance += car.speed * dt
	var segment_end := car.road.length + car.bend
	if car.distance >= segment_end:
		car.distance -= segment_end
		_plan(car, car.next)
	var in_junction := car.distance >= car.road.length
	var path := car.crossing if in_junction else car.road.path
	var s := car.distance - car.road.length if in_junction else car.distance
	var ruled := car.road.ruled and not in_junction
	var forward := car.road.entry if ruled else _tangent(path, s)
	car.steer = clampf(-car.heading.angle_to(forward) * 0.16 / maxf(dt, 0.001), -0.45, 0.45)
	car.heading = forward
	var shift := clampf(car.offset + car.slide, -car.road.edge.x, car.road.edge.y)
	car.pos = (car.road.start + forward * s if ruled else path.sample_baked(s)) + Vector2(-forward.y, forward.x) * (shift + car.shift)
	if car.road.link < 0 and car.next.link < 0:
		if shift != 0.0:
			car.pos = _roads.confine(car.pos)
		car.height = _roads.altitude(car.pos) if car.pos.y < -478.0 else 0.0
		car.pitch = atan2(_roads.altitude(car.pos + forward * 2.0) - _roads.altitude(car.pos - forward * 2.0), 4.0) if car.pos.y < -478.0 else 0.0
		return
	car.pitch = lerpf(car.pitch, car.slope, minf(1.0, dt * 9.0))
	car.height = _level(car, car.distance)


var _place := Vector2.ZERO # what _along_way() found
var _way := Vector2.UP
var _pass_speed := INF # what _go_round() found


## The middle of the lane, and its direction, at a distance along the way of a car.
func _along_way(car: Driver, s: float) -> void:
	var path := car.road.path
	if s > car.road.length:
		s -= car.road.length
		path = car.crossing
		var bend := car.bend
		if s > bend:
			s -= bend
			path = car.next.path
	_place = path.sample_baked(s)
	_way = _tangent(path, s)


## Past a player who stands in the way, crawls or comes the wrong way, "along" metres
## ahead and "side" metres right of the middle of the lane. Returns the place in the lane
## to steer for, and sets _pass_speed. The car prefers the smaller move, keeps to the side
## it has chosen, and goes where others drive only while nobody comes.
func _go_round(car: Driver, along: float, side: float, lead: float) -> float:
	var need := 1.4 + car.wide + 1.25 * absf(_way.cross(_player.sim.forward())) # a car that stands across is wider
	var best := INF
	var goal := 0.0
	var turn := 0
	for dir: int in [1, -1]:
		var place := side + dir * need
		if dir > 0 and place < 0.0 or dir < 0 and place > 0.0:
			place = 0.0 # passes without leaving the middle
		if place > car.road.edge.y or place < -car.road.edge.x:
			continue
		var price := absf(place - car.offset) - (1.5 if car.side == dir else 0.0)
		var tight := place > car.road.free.y or place < -car.road.free.x
		if tight:
			price += 5.0
		if lead < -1.0:
			price += 1.5 if dir < 0 else 0.0 # both give way to their right
		if price < best and not (tight and _coming(car, place, along)):
			best = price
			goal = place
			turn = dir
	_pass_speed = INF
	var clear := absf(side - car.offset - car.shift - car.slide) - need + 0.4
	if along > 0.0 and clear < 0.0:
		# Roll up no faster than there is time to get out of the way.
		var spare := maxf(0.0, along - (6.4 if turn != 0 else 8.5) - car.extra)
		_pass_speed = sqrt(11.0 * spare)
		if lead < -1.0:
			_pass_speed = minf(_pass_speed, sqrt(6.0 * maxf(0.0, spare + lead * 1.2)))
	elif along < 16.0 + car.extra:
		_pass_speed = 8.0
	car.side = turn
	if turn == 0:
		return clampf(car.offset, -car.road.free.x, car.road.free.y)
	return goal


## Somebody will be in that place beside the lane before the car is past the player.
func _coming(car: Driver, place: float, along: float) -> bool:
	var time := (maxf(0.0, along) + 12.0 + car.extra * 2.0) / maxf(4.0, car.speed * 0.7)
	var right := Vector2(-car.heading.y, car.heading.x)
	for i in car.count:
		var other := car.near[i]
		if other.road == car.road:
			continue
		var gap := other.pos - car.pos
		var ahead := car.heading.dot(gap)
		if absf(right.dot(gap) + car.offset - place) > 2.3 or absf(other.height - car.height) > 3.6:
			continue
		var pace := car.heading.dot(other.velocity) # against the speed of this car
		if ahead > 0.0 and ahead < along + 14.0 + car.extra + maxf(0.0, -pace) * time:
			return true
		if ahead <= 0.0 and ahead > -9.0 - other.extra * 2.0 - maxf(0.0, pace - car.speed) * time:
			return true
	return false


func _must_wait(car: Driver) -> bool:
	var joint := car.road.destination
	if car.siren:
		return Rescue.blocked(car, _traffic, police.bodies, _player, joint) and car.waited < 6.0
	if not rescue.sirens.is_empty() and car.waited < 15.0 and rescue.crossing(car, joint):
		return true
	if car.waited < 20.0 and Manners.full(car, car.count):
		return true
	return Manners.must_wait(car, _traffic, _player, _signal_axis, joint, _last_axis)


## Speed that keeps a safe distance; below the leader's when already too close.
static func _headway(gap: float, lead: float, extra: float) -> float:
	var spare := gap - 6.2 - extra - GAP * lead
	return sqrt(lead * lead + 12.0 * spare) if spare > 0.0 else lead * clampf(1.0 + spare * 0.14, 0.35, 1.0)


## Road height at a distance along the lane and the turn after it.
func _level(car: Driver, s: float) -> float:
	var from := Manners.along(car.road.level, minf(s, car.road.length)) if car.road.link >= 0 else _edge_height(car.road.path, s)
	if s <= car.road.length:
		return from
	var to := car.next.level[0] if car.next.link >= 0 else _edge_height(car.next.path, 0.0)
	return lerpf(from, to, clampf((s - car.road.length) / maxf(1.0, car.bend), 0.0, 1.0))


func _edge_height(path: Curve2D, s: float) -> float:
	var p := path.sample_baked(clampf(s, 0.0, path.get_baked_length()))
	return _roads.altitude(p) if p.y < -478.0 else 0.0


## Behind the camera's view, as far as traffic can tell.
func _hidden(car: Driver) -> bool:
	var ahead := Vector2.UP.rotated(-_player.yaw)
	return ahead.dot(car.pos - _player.pos) < -30.0


## Overtake something slow, and drift back to the right afterwards.
func _consider_lanes(car: Driver, dt: float, slowed: bool, remaining: float) -> void:
	car.held = car.held + dt if slowed else maxf(0.0, car.held - dt * 0.5)
	car.indicator = 0
	if car.shift != 0.0:
		car.indicator = -1 if car.shift > 0.0 else 1
		return
	var ending := false
	for zone in zones:
		ending = ending or zone.ends(car.road, car.distance)
	if remaining < 45.0 + car.speed * 1.2:
		if remaining < 55.0 and (car.road.control != Network.FREE or car.road.outer and car.next.kind == Plan.RAMP):
			car.indicator = car.turning if car.next.kind != Plan.RAMP else 1
		return
	if car.road.left < 0 and car.road.right < 0 or car.speed < 5.0 and not ending:
		return
	var dir := 0
	if ending or car.held > 2.6 - car.mood:
		dir = -1 if car.road.left >= 0 else 1
	elif car.held <= 0.0 and car.road.right >= 0 and _random.randf() < dt * 0.05:
		dir = 1
	if dir == 0:
		return
	var lane := Manners.beside(car, _network, dir)
	if ending:
		car.indicator = dir
	elif lane != null and _shut(lane, car.distance, 190.0):
		return
	if lane == null or not Manners.open_lane(car, lane, _traffic, _player):
		return
	var from := car.pos
	_plan(car, lane)
	car.distance = lane.path.get_closest_offset(from)
	var way := _tangent(lane.path, car.distance)
	car.shift = way.cross(from - lane.path.sample_baked(car.distance)) - car.offset - car.slide
	car.held = 0.0
	car.indicator = dir


func _contact(car: Driver, dt: float, away: float) -> void:
	car.spin = fmod(car.spin + car.speed * dt / 0.34, TAU)
	if car.cooldown > 0.0:
		car.cooldown -= dt
	if car.stagger > 0.0:
		car.stagger -= dt
	if car.slide != car.slide_target:
		car.slide = move_toward(car.slide, car.slide_target, dt * 9.0)
	elif car.slide_target != 0.0:
		car.slide_target = 0.0
	if away > TOUCH * TOUCH or absf(_player.position.y - car.height) > 3.6:
		return
	var separation: Vector2 = _player.sim.overlap(car.pos, car.heading, car.arm, 1.86 + car.extra * 0.03) if car.kind != Bodies.CAR else _player.overlap(car.pos, car.heading)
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
	var away := car.pos.distance_squared_to(_player.pos)
	var seen := away < _draw * _draw
	if not seen and not car.rig.visible or car.shell == null:
		return # never dressed, or out of sight as before
	var plain := car.kind == Bodies.CAR
	var lit := 0 # one bit for each part that is to be seen
	if seen:
		lit = 64 if plain else 32 | int(car.braking)
		if car.indicator != 0 and fmod(_clock + car.mood * 7.0, 0.8) < 0.42:
			lit |= 2 if car.indicator < 0 else 4
		if car.siren:
			# Two flashes on each side in turn, or both sides lit all the time.
			var beat := fmod(_clock, 0.9)
			var on := fmod(beat, 0.15) < 0.09
			lit |= 8 * int(steady or on and beat < 0.3) | 16 * int(steady or on and beat >= 0.45 and beat < 0.75)
	if lit != car.lit:
		car.lit = lit
		car.rig.visible = seen
		car.model.visible = plain
		car.shell.visible = not plain
		for i in 5:
			car.lamps[i].visible = lit & 1 << i != 0
	if not seen:
		return
	var lean := clampf(car.shift * -0.02, -0.05, 0.05) if absf(car.shift) > 0.05 else 0.0
	Glide.move(car.rig, Vector3(car.pos.x, car.height, car.pos.y), Vector3(car.pitch, atan2(-car.heading.x, -car.heading.y) - car.slide * 0.11 + lean, 0.0))
	if plain and (away < AWAKE * AWAKE or (_turn + car.turn_to_look) % 4 == 0): # wheels and brake lights
		Cars.animate(car.model, car.spin, car.steer, car.braking, _night > 0.35, -1.0, false)
