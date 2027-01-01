extends "res://core/module.gd"
## People on the pavements: a fixed crowd drawn in one call, kept around the player.
## They walk, wait at the lights, cross at crossings, and always get out of the way
## of a car. Nobody can be hit: a body is moved aside before a car could reach it.

const Footways = preload("res://world/footways.gd")
const Plan = preload("res://world/plan.gd")
const Kit = preload("res://world/kit.gd")
const Props = preload("res://world/props.gd")
const Platform = preload("res://mobile/platform.gd")
const MOST := 110
const NEAR := 95.0 # nobody appears closer than this in view
const FAR := 175.0
## Everybody within CLOSE takes every step; further away every third one, and every
## sixth beyond MIDDLE, where such a step is about a pixel.
const CLOSE := 45.0
const MIDDLE := 85.0
const GONE := 200.0
const WALKING := 1.45
const RUNNING := 6.2
const DRIFT := 0.7 # how far to one side of the pavement people walk
const KERB_GAP := 0.2 # nobody on a pavement stands closer to the road than this
const MARGIN := 1.75 # sideways from the middle of a car, always kept

class Walker:
	var leg: Footways.Leg
	var forth := true # from leg.a to leg.b
	var i := 1 # next corner of the leg's line
	var pos := Vector3.INF
	var heading := Vector2.UP
	var drift := 0.0 # sideways place on the pavement
	var pace := 1.4
	var aside := Vector2.ZERO # pushed off the path by a car
	var fright := 0.0
	var startle := 0.0 # arms up, standing
	var hurry := 0.0 # seconds of running after a horn or a close shave
	var pause := 0.0
	var phase := 0.0
	var stride := 0.0
	var yaw := 0.0
	var seed_value := 0.0
	var missed := 0 # steps since the last one it took

## A car as people see it coming.
class Danger:
	var pos := Vector2.INF
	var velocity := Vector2.ZERO
	var pace := 0.0
	var heading := Vector2.UP
	var way := Vector2.UP # where it is going, or facing while it stands
	var height := 0.0
	var reach := 0.0 # squared distance at which people look up
	var half := 0.0 # of its length

var ways: Footways
var walkers: Array[Walker] = []
## Those on the roadway now, for traffic to brake for.
var crossing := PackedVector2Array()
var dodged := 0 # times somebody had to jump, for tests
var _many := MultiMeshInstance3D.new()
var _buffer := PackedFloat32Array()
var _random := RandomNumberGenerator.new()
var _near: Array[Footways.Leg] = []
var _center := Vector2.INF
var _wanted := 0
var _used_places := 0 # up to the last person who is out
var _setting := -1
var _tick := 0
var _wait := 0.0
var _cars: Array[Danger] = [] # everybody watches out for these: the player, then the police
var _all: Array[Danger] = [] # with ordinary traffic, which brakes; matters on crossings
var _pool: Array[Danger] = []
var _used := 0
var _close := CLOSE


func setup(owner) -> void:
	game = owner
	ways = Footways.new(game.roads)
	var mesh := body()
	var material := ShaderMaterial.new()
	material.shader = preload("res://world/person.gdshader")
	mesh.surface_set_material(0, material)
	_many.multimesh = MultiMesh.new()
	_many.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	_many.multimesh.use_custom_data = true
	_many.multimesh.mesh = mesh
	_many.multimesh.instance_count = MOST
	_many.multimesh.visible_instance_count = 0
	# The crowd moves with the player, so its bounds never need working out.
	_many.custom_aabb = AABB(Vector3(-GONE, -60, -GONE), Vector3(GONE, 120, GONE) * 2.0)
	add_child(_many)
	_buffer.resize(MOST * 16)
	for i in MOST:
		var person := Walker.new()
		person.seed_value = _random.randf()
		walkers.append(person)
	game.traffic.people = self


func reset_drive() -> void:
	_center = Vector2.INF
	for person in walkers:
		person.pos = Vector3.INF
	_populate()
	_draw()


func settings_changed(settings: Dictionary) -> void:
	_close = 30.0 if Platform.mobile() else CLOSE
	if settings.pedestrians == _setting: return
	_setting = settings.pedestrians
	reset_drive()


## The horn: people on the road run for the kerb, the others start and look round.
func action(what: String) -> bool:
	if what == "horn":
		var here: Vector2 = game.player.pos
		var ahead := Vector2.UP.rotated(-game.player.yaw)
		for person in walkers:
			if not person.pos.is_finite(): continue
			var gap := Vector2(person.pos.x, person.pos.z) - here
			if gap.length_squared() > 32.0 * 32.0 or gap.dot(ahead) < -4.0: continue
			person.hurry = 2.5
			if not person.leg.crossing:
				person.startle = 0.45
				person.yaw = atan2(gap.x, gap.y)
	return false # vehicles/lights.gd sounds it


func state_changed(state: String) -> void:
	_many.visible = state != "garage"


## How many people are out in a district, 0..1.
static func bustle(style: int, night: float, rain: float) -> float:
	var busy := 0.0
	match style:
		Plan.CITY: busy = 1.0
		Plan.MARKET: busy = 0.95
		Plan.BEACH: busy = 0.85
		Plan.SUBURB: busy = 0.42
		Plan.PORT, Plan.AIRPORT: busy = 0.25
	var late := 0.4 if style in [Plan.CITY, Plan.MARKET, Plan.BEACH] else 0.15
	return busy * lerpf(1.0, late, night) * (1.0 - 0.6 * rain)


func _populate() -> void:
	var here: Vector2 = game.player.pos
	var fresh := not _center.is_finite() or here.distance_squared_to(_center) > 150.0 * 150.0
	_center = here
	_near.clear()
	for id in ways.near(here, FAR):
		if not ways.legs[id].crossing:
			_near.append(ways.legs[id])
	var rain: float = game.climate.rain
	var share: float = [0.0, 0.4, 0.75, 1.0][game.profile.settings.pedestrians]
	_wanted = mini(roundi(MOST * share * bustle(Plan.style(here), game.climate.night, rain)), _near.size() * 5)
	var out := 0
	for person in walkers:
		if person.pos.is_finite():
			if Vector2(person.pos.x, person.pos.z).distance_squared_to(here) > GONE * GONE:
				person.pos = Vector3.INF
			else:
				out += 1
	for person in walkers:
		if out >= _wanted or _near.is_empty():
			break
		if not person.pos.is_finite() and _enter(person, here, fresh):
			out += 1
	_used_places = 0
	for k in walkers.size():
		_place(k, walkers[k])
		if walkers[k].pos.is_finite(): _used_places = k + 1


## Put somebody on a pavement, out of the player's sight unless the drive just began.
func _enter(person: Walker, here: Vector2, fresh: bool) -> bool:
	for attempt in 5:
		var leg := _near[_random.randi_range(0, _near.size() - 1)]
		var i := _random.randi_range(1, leg.line.size() - 1)
		var at := leg.line[i - 1].lerp(leg.line[i], _random.randf())
		var away := Vector2(at.x, at.z).distance_to(here)
		if away > FAR or away < (12.0 if fresh else NEAR):
			continue
		person.leg = leg
		person.forth = _random.randf() < 0.5
		person.i = i if person.forth else i - 1
		person.pos = at
		person.drift = _random.randf_range(-DRIFT, DRIFT)
		person.pace = WALKING * _random.randf_range(0.8, 1.25)
		person.aside = Vector2.ZERO
		person.fright = 0.0
		person.missed = 0
		person.phase = _random.randf() * TAU
		person.pause = _random.randf_range(5.0, 40.0) if _random.randf() < 0.16 else 0.0
		var way := (leg.line[i] - leg.line[i - 1]) * (1.0 if person.forth else -1.0)
		person.heading = Vector2(way.x, way.z).normalized()
		person.yaw = atan2(-person.heading.x, -person.heading.y)
		if person.pause > 0.0:
			person.yaw += PI * 0.5 * (1.0 if _random.randf() < 0.5 else -1.0)
		return true
	return false


func drive_step(dt: float) -> void:
	_wait -= dt
	if _wait <= 0.0 or game.player.pos.distance_squared_to(_center) > 60.0 * 60.0:
		_wait = 0.7
		_populate()
	_tick += 1
	_watch()
	crossing.clear()
	var here: Vector2 = game.player.pos
	var close := _close * _close
	for k in walkers.size():
		var person := walkers[k]
		if not person.pos.is_finite():
			continue
		var away := Vector2(person.pos.x, person.pos.z).distance_squared_to(here)
		var turns := 1 if away < close or person.fright > 0.0 else (3 if away < MIDDLE * MIDDLE else 6)
		person.missed += 1
		if turns == 1 or (k + _tick) % turns == 0:
			_step(person, dt * mini(person.missed, 6))
			person.missed = 0
			_place(k, person)
		if person.leg.crossing:
			crossing.append(Vector2(person.pos.x, person.pos.z) + person.aside)
	_draw()


func _watch() -> void:
	_used = 0
	_cars.clear()
	_all.clear()
	var player = game.player
	_see(player.pos, player.velocity, player.position.y, Vector2.UP.rotated(-player.yaw), 6.0, 1.5, 3.2)
	for unit in game.traffic.police.bodies:
		if unit.pos.is_finite() and unit.pos.distance_squared_to(player.pos) < GONE * GONE:
			_see(unit.pos, unit.heading * unit.speed, 0.0, unit.heading, 6.0, 1.5, 3.2)
	_cars.append_array(_all)
	if crossing.is_empty(): return
	for car in game.traffic.civilians():
		if car.pos.is_finite(): _see(car.pos, car.heading * car.speed, car.height, car.heading, 3.5 + car.extra, 0.3, 2.9 + car.extra)


func _see(pos: Vector2, velocity: Vector2, height: float, heading: Vector2, reach: float, per_pace: float, half: float) -> void:
	if _used == _pool.size(): _pool.append(Danger.new())
	var car := _pool[_used]
	_used += 1
	car.pos = pos
	car.velocity = velocity
	car.pace = velocity.length()
	car.heading = heading
	car.way = velocity / car.pace if car.pace > 1.0 else heading
	car.height = height
	car.reach = (reach + car.pace * per_pace) * (reach + car.pace * per_pace)
	car.half = half
	_all.append(car)


func _step(person: Walker, dt: float) -> void:
	var speed := 0.0
	var at := Vector2(person.pos.x, person.pos.z)
	person.fright = maxf(0.0, person.fright - dt)
	person.hurry = maxf(0.0, person.hurry - dt)
	if person.startle > 0.0:
		person.startle -= dt
		person.stride = move_toward(person.stride, 0.0, dt * 6.0)
		_dodge(person, at, dt)
		return
	if person.pause > 0.0:
		person.pause -= dt
		if person.pause <= 0.0 and person.leg.crossing == false and _at_kerb(person) and _pending(person) != null:
			_take(person, _pending(person), true)
	else:
		var goal := person.leg.line[person.i]
		var flat := Vector2(goal.x, goal.z) - at
		var left := flat.length()
		speed = person.pace * (1.5 if person.leg.crossing else 1.0) if person.fright <= 0.0 else 0.0
		if person.hurry > 0.0 and person.leg.crossing: speed *= 1.9
		if left <= speed * dt + 0.05:
			person.pos = goal
			_next(person)
		else:
			person.heading = flat / left
			person.pos += (goal - person.pos) * (speed * dt / left)
		at = Vector2(person.pos.x, person.pos.z)
	speed = maxf(speed, _dodge(person, at, dt))
	var facing := person.heading if person.fright <= 0.0 else person.aside.normalized()
	if person.pause <= 0.0 and facing != Vector2.ZERO:
		person.yaw = lerp_angle(person.yaw, atan2(-facing.x, -facing.y), minf(1.0, dt * 9.0))
	person.phase = fmod(person.phase + speed * dt * 4.2, TAU)
	person.stride = move_toward(person.stride, minf(1.5, speed / 1.5), dt * 6.0)


## Jump clear of cars. Returns the speed of the feet.
func _dodge(person: Walker, at: Vector2, dt: float) -> float:
	var moved := 0.0
	var danger := false
	var own := at + _across(person)
	var cars := _all if person.leg.crossing else _cars
	for car in cars:
		var gap := own + person.aside - car.pos
		if gap.length_squared() > car.reach or absf(car.height - person.pos.y) > 4.0:
			continue
		var pace := car.pace
		var way := car.way
		var along := way.dot(gap)
		var side := way.cross(gap)
		if along < -car.half - 0.2 or absf(side) > 3.0:
			continue
		# Vector2(-y, x) is to the right of a heading, where cross() is positive.
		var right := Vector2(-way.y, way.x)
		var out := right if side >= 0.0 else -right
		if not person.leg.crossing:
			# Away from the road, never into it.
			var wall := _outward(person)
			if absf(wall.dot(out)) > 0.3:
				out *= signf(wall.dot(out))
			elif wall.dot(out) < 0.0:
				out = (out - wall * wall.dot(out)).normalized()
		if pace > 2.5:
			if person.fright <= 0.0:
				dodged += 1
			danger = true
			person.fright = 0.8
			person.hurry = 3.0
			own += _shove(person, out * RUNNING * dt)
			moved = RUNNING
		# Whatever happens, no car touches anybody.
		gap = own + person.aside - car.pos
		side = way.cross(gap)
		along = way.dot(gap)
		if along > -car.half and along < car.half + pace * dt and absf(side) < MARGIN:
			own += _shove(person, (right if side >= 0.0 else -right) * (MARGIN - absf(side)))
			moved = maxf(moved, 2.0)
	if not danger and person.fright <= 0.0 and person.aside != Vector2.ZERO:
		var back := person.aside.move_toward(Vector2.ZERO, 1.6 * dt)
		var clear := true
		for car in cars:
			var gap := own + back - car.pos
			if absf(car.heading.dot(gap)) < car.half and absf(car.heading.cross(gap)) < MARGIN + 0.1:
				clear = false
		if clear:
			person.aside = back
			moved = maxf(moved, 1.6)
	if person.aside != Vector2.ZERO and not person.leg.crossing:
		# A sidestep, or a turn of the path under it, must not end in the gutter.
		var stand := own + person.aside
		var gap: float = game.roads.clearance(stand)
		if gap < KERB_GAP and absf(game.roads.altitude(stand) - person.pos.y) < 3.0:
			person.aside += game.roads.closest(stand).direction_to(stand) * (KERB_GAP - gap)
	return moved


## Move somebody aside. On a crossing they run along it, so that they end up on a
## pavement. Returns how far that carried them along their path.
func _shove(person: Walker, by: Vector2) -> Vector2:
	if person.leg.crossing:
		var from := person.leg.line[0]
		var run := person.leg.line[-1] - from
		var way := Vector2(run.x, run.z).normalized()
		if absf(way.dot(by)) > 0.6 * by.length():
			var s := way.dot(Vector2(person.pos.x - from.x, person.pos.z - from.z))
			var to := clampf(s + by.length() * signf(way.dot(by)), -1.8, person.leg.length + 1.8)
			person.pos += Vector3(way.x, 0, way.y) * (to - s)
			return way * (to - s)
	person.aside += by
	return Vector2.ZERO


## The person's own strip of the pavement, sideways from its middle.
func _across(person: Walker) -> Vector2:
	return Vector2(-person.heading.y, person.heading.x) * person.drift * (1.0 if person.forth else -1.0)


## From the road towards the houses.
func _outward(person: Walker) -> Vector2:
	var at := Vector2(person.pos.x, person.pos.z)
	var road: Vector2 = game.roads.closest(at)
	return road.direction_to(at)


func _at_kerb(person: Walker) -> bool:
	var spot := ways.spots[person.leg.b if person.forth else person.leg.a]
	return person.pos.distance_squared_to(spot) < 0.1


func _pending(person: Walker) -> Footways.Leg:
	for id in ways.at_spot[person.leg.b if person.forth else person.leg.a]:
		if ways.legs[id].crossing and _may_cross(ways.legs[id]):
			return ways.legs[id]
	return null


func _may_cross(leg: Footways.Leg) -> bool:
	if game.activity != null:
		return false # the course belongs to the racers
	var middle := (leg.line[0] + leg.line[-1]) * 0.5
	var at := Vector2(middle.x, middle.z)
	if leg.axis >= 0 and game.traffic.signal_axis() == leg.axis:
		return false
	for car in _cars:
		if at.distance_to(car.pos + car.velocity * 1.5) < 18.0 + car.pace:
			return false
	var half := leg.length * 0.5 + 1.0
	for car in game.traffic.civilians():
		var gap: Vector2 = at - car.pos
		if gap.length_squared() > 45.0 * 45.0 or leg.axis >= 0 and car.speed < 2.0:
			continue
		var along: float = car.heading.dot(gap)
		if along > -4.0 and along < 9.0 + car.extra + car.speed * 2.2 and absf(car.heading.cross(gap)) < half:
			return false
	return true


func _next(person: Walker) -> void:
	person.i += 1 if person.forth else -1
	if person.i >= 0 and person.i < person.leg.line.size():
		return
	var spot := person.leg.b if person.forth else person.leg.a
	var choices := ways.at_spot[spot]
	var options: Array[Footways.Leg] = []
	var over: Footways.Leg = null
	for id in choices:
		var leg := ways.legs[id]
		if leg == person.leg:
			continue
		if leg.crossing: over = leg
		else: options.append(leg)
	if over and (options.is_empty() or _random.randf() < 0.3):
		if _may_cross(over):
			_take(person, over)
			return
		if game.activity == null:
			# Wait for a gap, facing the road.
			person.i = person.leg.line.size() - 1 if person.forth else 0
			person.pause = _random.randf_range(1.0, 3.0)
			var way := over.line[-1] - over.line[0]
			if over.a != spot: way = -way
			person.yaw = atan2(-way.x, -way.z)
			return
	if options.is_empty():
		_take(person, person.leg) # turn round
	else:
		_take(person, options[_random.randi_range(0, options.size() - 1)])


func _take(person: Walker, leg: Footways.Leg, waited := false) -> void:
	var spot := person.leg.b if person.forth else person.leg.a
	if waited:
		person.pause = 0.0
	var forth := leg.a == spot
	person.leg = leg
	person.forth = forth
	person.i = 1 if forth else leg.line.size() - 2


## Everybody keeps one instance; those who are away have no size.
func _place(k: int, person: Walker) -> void:
	var at := k * 16
	if not person.pos.is_finite():
		_buffer[at] = 0.0
		_buffer[at + 2] = 0.0
		_buffer[at + 5] = 0.0
		_buffer[at + 8] = 0.0
		_buffer[at + 10] = 0.0
		return
	var off := person.aside + _across(person)
	var c := cos(person.yaw)
	var s := sin(person.yaw)
	_buffer[at] = c
	_buffer[at + 2] = s
	_buffer[at + 3] = person.pos.x + off.x
	_buffer[at + 5] = 1.0
	_buffer[at + 7] = person.pos.y - (_drop(person) if person.leg.crossing else 0.0)
	_buffer[at + 8] = -s
	_buffer[at + 10] = c
	_buffer[at + 11] = person.pos.z + off.y
	_buffer[at + 12] = person.phase
	_buffer[at + 13] = person.stride
	_buffer[at + 14] = clampf(maxf(person.fright, person.startle) * 3.0, 0.0, 1.0)
	_buffer[at + 15] = person.seed_value


func _draw() -> void:
	_many.custom_aabb = AABB(Vector3(game.player.pos.x - GONE, game.player.position.y - 60.0, game.player.pos.y - GONE), Vector3(GONE, 60, GONE) * 2.0)
	# Places are filled from the front, so a small crowd is also a small drawing.
	_many.multimesh.visible_instance_count = _used_places
	if _used_places > 0:
		_many.multimesh.buffer = _buffer


## The step down from the kerb.
func _drop(person: Walker) -> float:
	var ends := minf(person.pos.distance_to(person.leg.line[0]), person.pos.distance_to(person.leg.line[-1]))
	return Footways.KERB * smoothstep(1.3, 1.9, ends)


## About 1.75 m tall, facing -Z.
static func body() -> ArrayMesh:
	var kit := Kit.new()
	var parts := PackedVector2Array()
	var swings := PackedVector2Array()
	var mark := func(part: float, swing := 0.0, pivot := 0.0, sleeve := 0.0) -> void:
		while parts.size() < kit.size():
			parts.append(Vector2(part, swing))
			swings.append(Vector2(pivot, sleeve))
	# Trunk, neck and head
	kit.at = Transform3D(Basis.from_scale(Vector3(1.0, 1.0, 0.62)), Vector3.ZERO)
	kit.drum(Vector3(0, 0.84, 0), 0.17, 0.32, Color.WHITE, 0.0, 0.185, 8, false)
	kit.drum(Vector3(0, 1.16, 0), 0.185, 0.24, Color.WHITE, 0.0, 0.2, 8, false)
	kit.drum(Vector3(0, 1.4, 0), 0.2, 0.06, Color.WHITE, 0.0, 0.07, 8)
	mark.call(1.0)
	kit.drum(Vector3(0, 0.74, 0), 0.165, 0.14, Color.WHITE, 0.0, 0.172, 8)
	mark.call(2.0)
	kit.at = Transform3D.IDENTITY
	kit.drum(Vector3(0, 1.44, -0.005), 0.052, 0.1, Color.WHITE, 0.0, -1.0, 6, false)
	Props._crown(kit, Vector3(0, 1.615, -0.012), 0.092, 0.13, Color.WHITE, 8)
	mark.call(0.0)
	Props._crown(kit, Vector3(0, 1.655, 0.022), 0.101, 0.115, Color.WHITE, 8)
	mark.call(3.0)
	for s: float in [-1.0, 1.0]:
		# Arms swing against the legs.
		kit.beam(Vector3(s * 0.225, 1.4, 0), Vector3(s * 0.25, 1.13, 0.01), 0.092, Color.WHITE)
		mark.call(1.0, s, 1.38)
		kit.beam(Vector3(s * 0.25, 1.14, 0.01), Vector3(s * 0.245, 0.84, -0.05), 0.076, Color.WHITE)
		mark.call(1.0, s, 1.38, 1.0)
		kit.box(Vector3(s * 0.245, 0.79, -0.055), Vector3(0.06, 0.12, 0.08), Color.WHITE)
		mark.call(1.0, s, 1.38, 1.0)
		kit.beam(Vector3(s * 0.09, 0.82, 0), Vector3(s * 0.095, 0.44, -0.01), 0.142, Color.WHITE)
		kit.beam(Vector3(s * 0.095, 0.46, -0.01), Vector3(s * 0.095, 0.08, 0.02), 0.112, Color.WHITE)
		mark.call(2.0, -s, 0.82)
		kit.box(Vector3(s * 0.095, 0.045, -0.035), Vector3(0.1, 0.09, 0.27), Color.WHITE, 0.0, true)
		mark.call(4.0, -s, 0.82)
	var data := kit.take()
	data[Mesh.ARRAY_TEX_UV] = parts
	data[Mesh.ARRAY_TEX_UV2] = swings
	data[Mesh.ARRAY_COLOR] = null
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, data)
	return mesh
