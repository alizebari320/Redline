extends Node3D

# World X/Z in metres. Local -Z is forward, so positive yaw steers left.
const CARS = [
	{"top": 232, "accel": 10.4, "grip": 83}, # Kairo S1
	{"top": 218, "accel": 11.4, "grip": 93}, # Tempest RS
	{"top": 259, "accel": 12.1, "grip": 74}, # Vanta GT
	{"top": 246, "accel": 11.1, "grip": 89}, # Mistral X
	{"top": 296, "accel": 13.4, "grip": 94}, # Solstice R
]
const WHEELBASE = 2.64
const WHEEL_RADIUS = 0.34
# A capsule approximates the body between the bumpers. The road already
# reserves the radius on both sides of the lane.
const BODY_ARM = 1.25
const CONTACT_WIDTH = 2.02
const REVERSE_LIMIT = 12.0
const SHIFT_POINTS = [0.0, 0.25, 0.405, 0.565, 0.723, 0.868, 1.055]

var pos: Vector2 = Vector2.ZERO
var yaw: float = 0.0
var velocity: Vector2 = Vector2.ZERO
var speed: float = 0.0
var gear: int = 1
var rpm: float = 900.0
var nitro: float = 1.0
var drift: float = 0.0
var damage: float = 0.0
var steer_angle: float = 0.0
var spin: float = 0.0
var boosting: bool = false
var braking: bool = false

var _roads
var _top: float
var _accel: float
var _grip: float
var _wet_loss: float
var _tank_seconds: float
var _boost_power: float
var _steer: float = 0.0
var _slide: float = 0.0
var _pitch: float = 0.0
var _roll: float = 0.0
var _shift_time: float = 0.0
var _reverse_wait: float = 0.0
var _refill_wait: float = 0.0
var _empty: bool = false
var _impact_time: float = 0.0
var _repair_wait: float = 0.0


static func specs(id: int) -> Dictionary:
	return CARS[clampi(id, 0, CARS.size() - 1)].duplicate()


func setup(roads, car_id: int, upgrades: Dictionary) -> void:
	_roads = roads
	var base = specs(car_id)
	var engine = clampi(upgrades.get("engine", 0), 0, 3)
	var tires = clampi(upgrades.get("tires", 0), 0, 3)
	var tank = clampi(upgrades.get("nitro", 0), 0, 3)
	_top = base.top / 3.6 * (1.0 + 0.025 * engine)
	_accel = base.accel * (1.0 + 0.065 * engine)
	_grip = 1.0 + (base.grip - 83) * 0.009 + 0.05 * tires
	_wet_loss = 0.23 - 0.03 * tires
	_tank_seconds = 3.2 + 0.55 * tank
	_boost_power = 8.5 + 1.2 * tank
	nitro = 1.0
	damage = 0.0
	_refill_wait = 0.0
	_repair_wait = 0.0
	teleport(pos, yaw)


func teleport(p: Vector2, heading: float) -> void:
	yaw = heading
	pos = _confine_body(_roads.confine(p), Vector2.UP.rotated(-yaw))
	velocity = Vector2.ZERO
	speed = 0.0
	gear = 1
	rpm = 900.0
	drift = 0.0
	steer_angle = 0.0
	spin = 0.0
	boosting = false
	braking = false
	_steer = 0.0
	_slide = 0.0
	_pitch = 0.0
	_roll = 0.0
	_shift_time = 0.0
	_reverse_wait = 0.0
	_impact_time = 0.0
	_empty = nitro <= 0.0
	_update_pose()


func step(dt: float, controls: Dictionary) -> void:
	if dt <= 0.0:
		return
	var gas = clampf(controls.get("gas", 0.0), 0.0, 1.0)
	var brake = clampf(controls.get("brake", 0.0), 0.0, 1.0)
	var steer = clampf(controls.get("steer", 0.0), -1.0, 1.0)
	var handbrake: bool = controls.get("handbrake", false)
	var boost: bool = controls.get("boost", false)
	var wet = clampf(controls.get("wet", 0.0), 0.0, 1.0)
	var traction = 1.0 - wet * _wet_loss
	# Bound travel per collision check, even when the renderer drops frames.
	var elapsed = minf(dt, 0.25)
	var slices = ceili(elapsed * 120.0)
	var h = elapsed / slices
	var response = clampf(controls.get("response", 1.0), 0.7, 1.3)
	for i in slices:
		_integrate(h, gas, brake, steer, handbrake, boost, traction, response)
	_update_pose()


func _integrate(dt: float, gas: float, brake: float, steer: float, handbrake: bool,
		boost: bool, traction: float, response: float) -> void:
	_impact_time = maxf(0.0, _impact_time - dt)
	_repair_wait = maxf(0.0, _repair_wait - dt)
	if _repair_wait == 0.0:
		damage = maxf(0.0, damage - dt * 0.042)
	var forward = Vector2(-sin(yaw), -cos(yaw))
	var along = velocity.dot(forward)
	var pace = absf(along)
	var grip = _grip * traction
	var turn_speed = lerpf(10.5, 6.0, smoothstep(15.0, 70.0, pace))
	if steer * _steer <= 0.0:
		turn_speed = 16.0
	_steer = lerpf(_steer, steer, 1.0 - exp(-turn_speed * response * dt))
	# Bicycle steering: full-lock radius grows with speed squared. Reverse
	# flips the yaw response naturally through the signed axle speed below.
	var radius = 5.1 + pace * pace / (52.0 * grip)
	steer_angle = -_steer * atan(WHEELBASE / radius)
	var slide_target = smoothstep(4.0, 12.0, pace) if handbrake else 0.0
	var release = 1.25 if gas > 0.1 and steer * _steer > 0.15 else 3.6
	_slide = move_toward(_slide, slide_target, dt * (6.5 if handbrake else release))
	var yaw_rate = along * tan(steer_angle) / WHEELBASE * (1.0 + 0.43 * _slide)
	_update_boost(dt, boost, gas > 0.1 and brake < 0.05 and not handbrake and gear > 0)
	var driven = _drive_axle(dt, along, gas, brake, handbrake, traction)
	velocity += forward * (driven - along)
	yaw = wrapf(yaw + yaw_rate * dt, -PI, PI)
	forward = Vector2(-sin(yaw), -cos(yaw))
	var right = Vector2(-forward.y, forward.x)
	# Relax lateral slip in the new wheel frame. Transfer part of the lost
	# energy into rolling motion so corners scrub speed without stalling.
	var side = velocity.dot(right)
	var stiffness = 14.0 * grip / (1.0 + 4.65 * _slide)
	var lateral = side * exp(-stiffness * dt)
	var longitudinal = velocity.dot(forward)
	var rolling = longitudinal * longitudinal + 0.57 * (side * side - lateral * lateral)
	longitudinal = signf(longitudinal) * sqrt(maxf(0.0, rolling))
	velocity = forward * longitudinal + right * lateral
	_move_on_road(dt, forward)
	var mps = velocity.length()
	speed = mps * 3.6
	var slip = absf(velocity.dot(right)) / maxf(1.0, mps)
	var sliding = smoothstep(0.13, 0.52, slip) * smoothstep(5.0, 15.0, mps)
	drift = lerpf(drift, sliding, 1.0 - exp(-12.0 * dt))
	spin = fmod(spin + velocity.dot(forward) * dt / WHEEL_RADIUS, TAU)
	_update_gearbox(dt, absf(velocity.dot(forward)), gas)
	var transfer = 1.0 - exp(-8.5 * dt)
	_pitch = lerpf(_pitch, clampf((driven - along) / dt * 0.0019, -0.045, 0.033), transfer)
	_roll = lerpf(_roll, clampf(-yaw_rate * along * 0.00125, -0.056, 0.056), transfer)


func _drive_axle(dt: float, along: float, gas: float, brake: float,
		handbrake: bool, traction: float) -> float:
	var stopping = 22.0 * traction * _grip * dt
	braking = handbrake or (brake > 0.05 and gear > 0) or (gas > 0.05 and gear < 0)
	if brake > 0.05:
		# Hold briefly at zero between braking and engaging reverse.
		if along > 0.25 or gas > 0.05 or handbrake:
			_reverse_wait = 0.18
			along = move_toward(along, 0.0, stopping * brake)
		elif _reverse_wait > 0.0:
			_reverse_wait -= dt
			along = 0.0
		else:
			gear = -1
			along = move_toward(along, -REVERSE_LIMIT * brake, dt * 7.8 * traction)
	else:
		_reverse_wait = 0.0
		if gear < 0 and along >= -0.1:
			gear = 1
		if gas > 0.05 and along < -0.1:
			along = move_toward(along, 0.0, stopping * gas)
		else:
			var limit = _top * (1.0 - 0.08 * damage)
			var ratio = absf(along) / limit
			var thrust = _accel * gas * maxf(0.075, 1.0 - ratio * ratio)
			thrust *= (1.0 - 0.18 * damage) * lerpf(traction, 1.0, minf(ratio, 1.0))
			if _shift_time > 0.0:
				thrust *= 0.58
			if boosting:
				thrust += _boost_power
				limit *= 1.16
			var drag = 1.85 + 0.0014 * along * along
			if along > limit:
				along = move_toward(along, limit, drag * dt)
			else:
				along = move_toward(along, 0.0, drag * (1.0 - gas) * dt)
				along = minf(limit, along + thrust * dt)
	if handbrake:
		along = move_toward(along, 0.0, (12.0 + 6.0 * gas) * dt)
	return along


func _update_boost(dt: float, requested: bool, allowed: bool) -> void:
	if not requested and nitro > 0.03:
		_empty = false
	boosting = requested and allowed and not _empty and nitro > 0.0
	if boosting:
		nitro = maxf(0.0, nitro - dt / _tank_seconds)
		_empty = nitro <= 0.0
		_refill_wait = 1.0
	elif _refill_wait > 0.0:
		_refill_wait -= dt
	else:
		nitro = minf(1.0, nitro + (0.052 + drift * 0.12) * dt)


func _update_gearbox(dt: float, pace: float, gas: float) -> void:
	_shift_time = maxf(0.0, _shift_time - dt)
	var fraction = pace / REVERSE_LIMIT
	if gear > 0:
		var ratio = pace / _top
		if gear < 6 and ratio >= SHIFT_POINTS[gear] and _shift_time == 0.0:
			gear += 1
			_shift_time = 0.105
		while gear > 1 and ratio < SHIFT_POINTS[gear - 1] * 0.83:
			gear -= 1
		fraction = ratio / SHIFT_POINTS[gear]
	var target = 900.0 + 7500.0 * fraction + drift * 1250.0
	target = clampf(maxf(target, 900.0 + gas * 1550.0), 900.0, 9000.0)
	rpm = lerpf(rpm, target, 1.0 - exp(-17.0 * dt))


func _confine_body(center: Vector2, forward: Vector2) -> Vector2:
	var result: Vector2 = _roads.confine(center)
	var arm = forward * BODY_ARM
	result += _roads.confine(result + arm) - (result + arm)
	result += _roads.confine(result - arm) - (result - arm)
	return result


# Return the minimum correction pointing away from the other vehicle.
func overlap(other: Vector2, heading: Vector2) -> Vector2:
	if pos.distance_squared_to(other) > 4.6 * 4.6:
		return Vector2.ZERO
	var nose = Vector2.UP.rotated(-yaw) * BODY_ARM
	var hood = heading * BODY_ARM
	var pair = Geometry2D.get_closest_points_between_segments(
		pos - nose, pos + nose, other - hood, other + hood)
	var gap = pair[0] - pair[1]
	var d = gap.length()
	if d >= CONTACT_WIDTH:
		return Vector2.ZERO
	if d < 0.001:
		var side = heading.orthogonal()
		return side * (CONTACT_WIDTH if side.dot(pos - other) >= 0 else -CONTACT_WIDTH)
	return gap * ((CONTACT_WIDTH - d) / d)


# A cooldown limits damage and sound only. Never disable solid contact.
func separate(correction: Vector2, other_velocity: Vector2) -> void:
	var n = correction.normalized()
	pos = _confine_body(pos + correction, Vector2.UP.rotated(-yaw))
	var closing = (other_velocity - velocity).dot(n)
	if closing > 0.0:
		velocity += n * closing
		speed = velocity.length() * 3.6
	_update_pose()


func _move_on_road(dt: float, forward: Vector2) -> void:
	var desired = pos + velocity * dt
	pos = _confine_body(desired, forward)
	var correction = pos - desired
	if correction.length_squared() < 0.00000001:
		return
	var normal = correction.normalized()
	var closing = -velocity.dot(normal)
	if closing <= 0.0:
		return
	impact(normal, closing)
	# Guide glancing hits along the wall. Steering still frees the nose at
	# a dead stop, where a bicycle model alone cannot turn the car.
	var tangent = forward.slide(normal)
	if tangent.length_squared() > 0.01:
		yaw = rotate_toward(yaw, atan2(-tangent.x, -tangent.y), 2.8 * dt)
	else:
		yaw += _steer * signf(forward.dot(normal)) * 1.8 * dt


# Normal points away from the obstacle; strength is closing speed in m/s.
func impact(normal: Vector2, strength: float) -> void:
	if strength <= 0.0 or normal.is_zero_approx():
		return
	var n = normal.normalized()
	var hit = minf(strength, 100.0)
	var inward = clampf(-velocity.dot(n), 0.0, hit)
	var bounce = 0.13 * smoothstep(2.0, 12.0, hit)
	# Resolve penetration on every contact, but transfer a moving vehicle's
	# momentum only once while the two cars overlap.
	var push = (hit - inward) * 0.4 if _impact_time == 0.0 else 0.0
	velocity += n * (inward * (1.0 + bounce) + push)
	if hit > 3.5 and _impact_time == 0.0:
		velocity -= velocity.slide(n) * minf(hit * 0.004, 0.2)
		damage = minf(1.0, damage + (hit - 3.5) * 0.0075)
		_repair_wait = 4.0
		_slide *= 0.4
	if hit > 3.5 or hit - inward > 0.01:
		_impact_time = 0.32
	speed = velocity.length() * 3.6


func _update_pose() -> void:
	var axle = Vector2(-sin(yaw), -cos(yaw)) * (0.5 * WHEELBASE)
	var front: float = _roads.altitude(pos + axle)
	var rear: float = _roads.altitude(pos - axle)
	var ground: float = _roads.altitude(pos)
	position = Vector3(pos.x, maxf(ground, (front + rear) * 0.5), pos.y)
	rotation = Vector3(atan2(front - rear, WHEELBASE) + _pitch, yaw, _roll)
