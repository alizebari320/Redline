extends RefCounted
## Deterministic car simulation without any scene access. The player, rivals,
## police, ghosts, replays and the multiplayer server all advance this class.
##
## World X/Z in metres, local -Z forward, positive yaw turns left. Time moves
## only in STEP slices, so results do not depend on the rendering frame rate.
## Model: single-track car with separate front and rear axles, saturating tyres,
## load transfer, a friction ellipse per axle, engine torque through real gears.

const Spec = preload("res://vehicles/vehicle_spec.gd")
const Tuning = preload("res://vehicles/tuning.gd")
const STEP := 1.0 / 120.0
const MAX_STEPS := 30
const G := 9.81
## Lateral tyre friction of the reference tyre. Well above a real one: city
## corners are taken at arcade speed.
const TIRE := 2.55
## Share of it available to put power down. Lower, so launches can spin a tyre.
const TRACTION := 0.60
const PEAK_FRONT := 0.125 # slip angle at maximum grip, radians
const PEAK_REAR := 0.115
## Engine force that leaves a tyre no grip to corner, as a share of its grip: with traction
## control holding the best slip, and without.
const POWER_GRIP := 0.90
const POWER_GRIP_RAW := 0.80
## Grip left far beyond the peak. The front lets go of more than the rear, so a car that slides
## as a whole points itself back along its path, gently, whatever the driver does.
const SLIDING_FRONT := 0.72
const SLIDING_REAR := 0.86
const CORNER_TRIM := 0.35 # power traction control holds back at full lock
const SPLIT_TRIM := 0.20 # and more with four driven wheels, which put down twice as much
const SPLIT_GRIP := 0.25 # four tyres share the work, so each keeps more grip to corner
const TAIL_TRIM := 0.20 # power traction control leaves rear drive, to steer with the throttle
const TAIL_GRIP := 0.14 # grip to corner that driven rear wheels lose sooner
const LOOSE_PEAK := 0.40 # how much later a road tyre peaks on gravel
const LOOSE_BRAKE := 0.12 # grip brakes cannot use there
const OFF_ROAD_GRIP := 0.07 # grip a car built for loose ground finds there instead
const BRAKE_RESERVE := 1.85 # force of a full pedal without ABS, against the brakes' rating
const LOCKED := 0.57 # grip left to a wheel that no longer turns
const CORNER_BRAKE := 0.45 # rear grip ABS keeps from the brakes at full lock
const DRIFT_FADE := 0.40 # how fast a slide under power ends, per second, with rear drive
const DRIFT_SHALLOW := 0.16 # angles of a held slide in radians: steering against it, and into it
const DRIFT_DEEP := 0.66
const TAIL_FREE := 0.45 # how far stability control lets power move the tail
const LOAD_LOSS := 0.40 # sideways grip coefficient lost per doubling of an axle's load
const SPIN_LOSS := 0.35 # sideways grip lost by fully spinning front wheels
const SPIN_LOSS_REAR := 0.75 # and by rear ones, which is what swings the tail
## A tail that swings out finds its grip again, more of it the further it goes: breakaway is a
## slope, not a cliff. Share of the grip lost to power and brakes that comes back.
const TAIL_CATCH := 0.30
const CASTER := 0.90 # how far free front wheels turn into a big slide
const SPIN_FROM := 0.35 # angle in radians from which a slide slows its own turning
const BODY_ARM := 1.25
const CONTACT_WIDTH := 2.02
const REVERSE_LIMIT := 12.0
const REVERSE_POWER := 0.8 # share of the engine used to back up
const REVERSE_GRIP := 0.72 # and of the grip, so that backing out is brisk but never a leap
const STOP_PAUSE := 0.7 # seconds at rest before the pedal that stopped the car reverses it
const AMBIENT := 25.0
const FAST_CONTACT := 25.0 # closing speed in m/s from which contacts are traced back

enum Gearbox { AUTO, MANUAL, CLUTCH }
enum Damage { OFF, ARCADE, FULL }

## Everything needed to resume a car exactly: replays, prediction, ghosts.
const STATE := ["pos", "yaw", "velocity", "yaw_rate", "gear", "rpm", "nitro", "damage", "fuel", "engine_temp",
	"engine_wear", "zones", "tires", "gas_input", "steer_input", "slide", "wheelspin", "drift", "boosting", "braking",
	"spin", "clutch", "pitch", "roll", "heave", "speed", "steer_angle", "_ax", "_pitch_v", "_roll_v", "_heave_v",
	"_shift_time", "_shift_hold", "_reverse_wait", "_refill_wait", "_empty", "_impact_time", "_repair_wait", "_carry", "_ground", "_brake_lock", "segment",
	"brake_input", "_eager"]

var spec: Spec
var roads

# Driver aids and rules. Set by settings; identical inputs and rules reproduce a run.
var gearbox := Gearbox.AUTO
var damage_mode := Damage.ARCADE
var fuel_on := false
var abs_on := true
var traction_control := true
var stability_control := true
var steering_assist := true

# Motion
var pos := Vector2.ZERO
var yaw := 0.0
var velocity := Vector2.ZERO
var yaw_rate := 0.0
## Road segment below the car. Keeps it on its own level where roads cross;
## set it before place() to choose between a bridge and the road beneath.
var segment := -1
var speed := 0.0 # km/h
# Powertrain
var gear := 1 # -1 reverse, 0 neutral
var rpm := 900.0
var clutch := 0.0 # 1 = pedal down
var boosting := false
var braking := false
var limiter := false
var _improved := false # carries power, weight or gearbox parts
var _slick := false # the ground here holds clearly less than dry tarmac
var wheelspin := 0.0
var fuel := 1.0 # share of the tank
var engine_temp := 70.0
# Tyres and body
var drift := 0.0
var slide := 0.0 # rear grip released by the handbrake
var steer_input := 0.0
## Pedals as the car feels them: they build up and let go over a few hundredths of a second.
var gas_input := 0.0
var brake_input := 0.0
var steer_angle := 0.0 # positive to the left, like yaw
var spin := 0.0
var damage := 0.0
var engine_wear := 0.0
var zones := PackedFloat32Array([0.0, 0.0, 0.0, 0.0]) # front, rear, left, right
var tires := PackedFloat32Array([1.0, 1.0, 1.0, 1.0]) # FL, FR, RL, RR pressure
# Body on springs: radians and metres
var pitch := 0.0
var roll := 0.0
var heave := 0.0
var surface := 1.0 # grip of the ground below
var lateral_g := 0.0
var longitudinal_g := 0.0
## Raised by impact() for effects; the game clears it after reading.
var hit_strength := 0.0
var hit_normal := Vector2.ZERO

var _torque := 1.0
var _grip := 1.0
var _wet_loss := 0.23
var _boost_power := 8.5
var _brakes := 22.0
var _mass := 1300.0
var _inertia := 1.0
var _ratios := PackedFloat32Array()
var _shift_time := 0.0
var _shift_hold := 0.0
var _reverse_wait := 0.0
var _impact_time := 0.0
var _repair_wait := 0.0
var _ax := 0.0
var _pitch_v := 0.0
var _roll_v := 0.0
var _heave_v := 0.0
var _ground := 0.0
var _carry := 0.0
var _brake_lock := 0.0
var _eager := 0.0 # how briskly the automatic has been driven lately
## On loose ground: grip, and how much later it peaks, with this car's tyres and springs.
var _loose_grip := 0.94
var _loose_peak := LOOSE_PEAK
var _margin := 1.0 # sideways grip of the rear axle over the front
var _trim := CORNER_TRIM
var _worth := 0.0 # added to POWER_GRIP
## Character of the chassis, worked out once: soft and tall cars answer the wheel later, move
## their weight more slowly and lean further.
var _reply := 1.0
var _shift_rate := 11.0
var _sway := 1.0
var _stiff := 95.0
var _damp := 13.5
var _feed := 16.0 # how quickly the engine follows the pedal, and from rest
var _feed_slow := 8.0
var _arm_front := 1.3 # centre of gravity to each axle
var _arm_rear := 1.3
var _gentle := 0.7 # share of the power under a light foot at walking pace: less, the more first gear has
var _levels := false # the network knows about segments; test tracks do not
var _surfaces := false

# Keep the wire types and order in STATE. Old snapshots cannot deplete unlimited nitro.
var nitro: float:
	get: return 1.0
var _refill_wait: float:
	get: return 0.0
var _empty: bool:
	get: return false


## Upgrade stages 0..3 for engine, tires, nitro, brakes, gearbox, weight and
## suspension; unknown parts are ignored. "tuning" adjusts gear lengths.
func setup(network, vehicle: Spec, upgrades: Dictionary = {}) -> void:
	roads = network
	_levels = roads.has_method("segment_at")
	_surfaces = roads.has_method("surface_at")
	spec = Tuning.apply(vehicle, upgrades)
	var engine := _stage(upgrades, "engine")
	var tire := _stage(upgrades, "tires")
	_torque = 1.0 + 0.065 * engine + 0.05 * _stage(upgrades, "turbo")
	_grip = spec.tire_grip * (1.0 + 0.05 * tire + 0.012 * _stage(upgrades, "suspension"))
	_wet_loss = maxf(0.05, spec.wet_loss - 0.03 * tire)
	_boost_power = spec.nitro_power + 1.2 * _stage(upgrades, "nitro")
	_brakes = spec.brakes * (1.0 + 0.05 * _stage(upgrades, "brakes"))
	_mass = spec.mass * (1.0 - 0.03 * _stage(upgrades, "weight"))
	_loose_grip = lerpf(1.0 - 0.47 * maxf(0.0, _wet_loss - 0.09), 1.0 + OFF_ROAD_GRIP, spec.off_road)
	_loose_peak = LOOSE_PEAK * (1.0 - 0.9 * spec.off_road)
	_margin = 1.02 + 0.08 * spec.stability + 0.50 * (spec.front_weight - 0.5)
	_inertia = _mass * 0.25 * spec.wheelbase * spec.wheelbase * 1.05
	var split := 4.0 * spec.front_drive * (1.0 - spec.front_drive) # 1 with the power halved
	var tail := pow(1.0 - spec.front_drive, 3.0) # 1 with rear drive
	_trim = CORNER_TRIM + SPLIT_TRIM * split - TAIL_TRIM * tail + 0.6 * maxf(0.0, spec.traction - 1.0) + 1.5 * maxf(0.0, 0.5 - spec.front_weight) * tail
	_worth = SPLIT_GRIP * split - TAIL_GRIP * tail
	var tall := spec.cg_height / 0.46
	_reply = clampf(pow(spec.suspension / tall, 0.25), 0.75, 1.25)
	_shift_rate = clampf(11.0 * spec.suspension, 6.0, 16.0)
	_sway = clampf(tall / sqrt(spec.suspension), 0.5, 1.6)
	_stiff = 95.0 * spec.suspension
	_damp = 13.5 * sqrt(spec.suspension)
	_feed = spec.throttle_rate
	_feed_slow = 5.5 + 0.15 * _feed
	_arm_front = spec.wheelbase * (1.0 - spec.front_weight)
	_arm_rear = spec.wheelbase - _arm_front
	var tuning: Dictionary = upgrades.get("tuning", {})
	_improved = engine + _stage(upgrades, "turbo") + _stage(upgrades, "weight") > 0 or spec.torque > vehicle.torque or spec.shift_time < vehicle.shift_time
	var length := Tuning.number(tuning.get("final_drive"), 0.8, 1.25, 1.0)
	_ratios.resize(spec.gears.size())
	for i in _ratios.size():
		_ratios[i] = spec.gears[i] * spec.final_drive * length
	var most := spec.torque * _torque * _ratios[0] * 0.92 / spec.wheel_radius / _mass
	var driven := spec.front_drive * spec.front_weight + (1.0 - spec.front_drive) * (1.0 - spec.front_weight) if split == 0.0 else 1.0
	_gentle = clampf(TIRE * _grip * TRACTION * G * driven / most, 0.35, 0.85)
	repair()


func _stage(upgrades: Dictionary, part: String) -> int:
	return clampi(int(upgrades.get(part, 0)), 0, 3)


func repair() -> void:
	damage = 0.0
	engine_wear = 0.0
	engine_temp = 70.0
	zones.fill(0.0)
	tires.fill(1.0)
	_repair_wait = 0.0


func place(p: Vector2, heading: float) -> void:
	yaw = heading
	if _levels:
		segment = roads.segment_at(p, segment)
	pos = confine_body(_confine(p), forward())
	velocity = Vector2.ZERO
	yaw_rate = 0.0
	speed = 0.0
	gear = 1
	rpm = spec.idle_rpm
	drift = 0.0
	slide = 0.0
	wheelspin = 0.0
	steer_input = 0.0
	steer_angle = 0.0
	gas_input = 0.0
	brake_input = 0.0
	_eager = 0.0
	spin = 0.0
	boosting = false
	braking = false
	limiter = false
	pitch = 0.0
	roll = 0.0
	heave = 0.0
	_ax = 0.0
	_pitch_v = 0.0
	_roll_v = 0.0
	_heave_v = 0.0
	_shift_time = 0.0
	_shift_hold = 0.0
	_reverse_wait = 0.0
	_impact_time = 0.0
	_brake_lock = 0.0
	_carry = 0.0
	hit_strength = 0.0
	_ground = ground_at(pos)


func _confine(p: Vector2) -> Vector2:
	return roads.confine(p, segment) if _levels else roads.confine(p)


## Height of the road surface near the car, on the car's level.
func ground_at(p: Vector2) -> float:
	return roads.altitude(p, segment) if _levels else roads.altitude(p)


func forward() -> Vector2:
	return Vector2(-sin(yaw), -cos(yaw))


func snapshot() -> Dictionary:
	var state := {}
	for key: String in STATE:
		var value: Variant = get(key)
		state[key] = value.duplicate() if value is PackedFloat32Array else value
	return state


## Snapshots from older versions lack the newest entries: start those from what is known.
func restore(state: Dictionary) -> void:
	brake_input = float(state.get("braking", false))
	_eager = state.get("gas_input", 0.0)
	for key: String in STATE:
		if state.has(key):
			var value: Variant = state[key]
			set(key, value.duplicate() if value is PackedFloat32Array else value)


## Advance by whole slices; the remainder carries over to the next call.
func advance(dt: float, controls: Dictionary) -> void:
	if dt <= 0.0:
		return
	_carry = minf(_carry + dt, STEP * MAX_STEPS)
	if controls.get("repair", false): repair()
	var shift := int(controls.get("shift", 0))
	if shift != 0:
		_request_shift(shift)
	while _carry >= STEP - 1e-6:
		_carry -= STEP
		_integrate(STEP, controls)


func _integrate(dt: float, controls: Dictionary) -> void:
	var gas := clampf(controls.get("gas", 0.0), 0.0, 1.0)
	var brake := clampf(controls.get("brake", 0.0), 0.0, 1.0)
	var steer := clampf(controls.get("steer", 0.0), -1.0, 1.0)
	var handbrake: bool = controls.get("handbrake", false)
	var response := clampf(controls.get("response", 1.0), 0.7, 1.3)
	var wet := clampf(controls.get("wet", 0.0), 0.0, 1.0)
	_impact_time = maxf(0.0, _impact_time - dt)
	_repair_wait = maxf(0.0, _repair_wait - dt)
	if damage_mode == Damage.ARCADE and _repair_wait == 0.0:
		damage = maxf(0.0, damage - dt * 0.042)

	var fwd := forward()
	var right := Vector2(-fwd.y, fwd.x)
	var u := velocity.dot(fwd)
	var w := velocity.dot(right)
	var pace := absf(u)

	# --- Pedals. In automatic mode the brake pedal engages reverse at a stop: at once with
	# a new press, later when the press that stopped the car is simply held on.
	var throttle := gas
	var pedal := brake
	if gearbox == Gearbox.AUTO:
		if gear < 0:
			throttle = brake
			pedal = gas
			if u >= -0.1 and brake <= 0.05:
				gear = 1
				throttle = gas
				pedal = 0.0
		elif gear == 0:
			gear = 1
		if gear > 0 and brake > 0.05 and not handbrake:
			if u > 1.5 or u < -0.6:
				_reverse_wait = STOP_PAUSE
			elif u > 0.25 or gas > 0.05:
				_reverse_wait = maxf(_reverse_wait, 0.18)
			elif _reverse_wait > 0.0:
				_reverse_wait -= dt
			else:
				gear = -1
				throttle = brake
				pedal = 0.0
		elif gear > 0:
			_reverse_wait = 0.18 if u > 0.25 else 0.0
	# A thumb or a key is either on or off; feed the engine and the brakes gently enough
	# to creep with short taps, quickly enough not to be noticed at speed.
	# Each engine has its own pace, and the power comes back smoothly after a gear change.
	var feed := lerpf(_feed_slow, _feed, smoothstep(0.5, 6.0, pace)) if throttle > gas_input else 20.0
	gas_input = lerpf(gas_input, throttle if _shift_time <= 0.0 else throttle * 0.5, 1.0 - exp(-feed * dt))
	brake_input = lerpf(brake_input, pedal, 1.0 - exp(-(24.0 if pedal > brake_input else 40.0) * dt))
	# The automatic remembers brisk driving for a moment: lifting for a corner or tapping
	# the pedal must not change gear up and straight back down.
	_eager = maxf(gas_input, _eager - 0.45 * dt)
	if absf(gas_input - throttle) < 0.002: gas_input = throttle
	if absf(brake_input - pedal) < 0.002: brake_input = pedal
	braking = handbrake or pedal > 0.05
	boosting = controls.get("boost", false) and gas > 0.1 and brake < 0.05 and not handbrake and gear > 0

	# --- Ground: surface, slope and tyre loads.
	surface = 1.0
	var rolling := 0.16
	if _surfaces:
		# x grip, y rolling resistance in m/s^2
		var ground: Vector2 = roads.surface_at(pos, segment) if _levels else roads.surface_at(pos)
		surface = ground.x
		rolling = ground.y
	var slope := (ground_at(pos + fwd * 1.5) - ground_at(pos - fwd * 1.5)) / 3.0
	slope = clampf(slope, -0.6, 0.6)
	var grade := slope / sqrt(1.0 + slope * slope)
	var press := G * sqrt(1.0 - grade * grade) + spec.downforce * u * u / _mass
	var transfer := clampf(_ax * spec.cg_height / spec.wheelbase, -press * 0.36, press * 0.36)
	var load_front := maxf(0.08 * press, press * spec.front_weight - transfer)
	var load_rear := maxf(0.08 * press, press * (1.0 - spec.front_weight) + transfer)
	# Gravel and dirt: a car built for them digs in, a road tyre skates; brakes do worse than
	# in the wet, and the best slip angle is larger, so the car slides sooner but gently.
	var loose := clampf((0.96 - surface) * 4.6, 0.0, 1.0)
	var mu := TIRE * _grip * surface * (1.0 - wet * _wet_loss) * lerpf(1.0, _loose_grip, loose)
	var peak := 1.0 + _loose_peak * loose
	_slick = mu < TIRE * _grip * 0.9
	# Pressure lost to punctures costs grip on that axle and drags to that side.
	var hold_front := mu * (0.55 + 0.225 * (tires[0] + tires[1]))
	var hold_rear := mu * (0.55 + 0.225 * (tires[2] + tires[3]))
	var limit_front := hold_front * load_front
	var limit_rear := hold_rear * load_rear
	# Sideways a tyre gains less from extra load than it loses without it, so weight moving
	# to one end shifts the balance without throwing the other end out. The rear keeps a
	# margin over the front: past the limit a car runs wide before it swings round.
	var give_front := 1.0 + LOAD_LOSS * (1.0 - load_front / (press * spec.front_weight))
	var give_rear := (1.0 + LOAD_LOSS * (1.0 - load_rear / (press * (1.0 - spec.front_weight)))) * _margin

	# --- Steering. Full lock asks for the front tyres' best slip angle, no more.
	var turn_speed := lerpf(13.0, 7.4, smoothstep(15.0, 70.0, pace))
	if steer * steer_input <= 0.0:
		turn_speed = 16.0
	steer_input = lerpf(steer_input, steer, 1.0 - exp(-turn_speed * _reply * response * dt))
	var tightest := mu * press / maxf(9.0, u * u) # curvature at the limit of grip
	var lock := minf(spec.steer_lock, atan(spec.wheelbase * tightest * 0.93) + PEAK_FRONT * peak * 1.05)
	var delta := steer_input * lock
	var body_slip := atan2(w, maxf(pace, 3.0)) if u > 0.0 else 0.0
	var moving := smoothstep(4.0, 11.0, u)
	var out := absf(body_slip)
	if moving > 0.0 and out > 0.05:
		# Point the wheels part of the way into a slide, as a driver would. Without this aid they
		# only trail into it by themselves, and only as far as nobody holds the wheel.
		var trail := 0.72 * smoothstep(0.05, 0.22, out) if steering_assist else CASTER * (1.0 - absf(steer_input)) * smoothstep(0.14, 0.50, out)
		delta += clampf(body_slip * trail, -0.62, 0.62) * moving
	delta = clampf(delta, -spec.steer_lock - 0.1, spec.steer_lock + 0.1)
	steer_angle = -delta

	# --- Handbrake slide. Holding the gas and the wheel sustains it: for as long as the
	# driver likes with driven rear wheels, briefly when the front ones pull it straight.
	var want_slide := smoothstep(4.0, 12.0, pace) if handbrake else 0.0
	var release := 3.4
	if absf(steer) > 0.15:
		release = lerpf(3.4, lerpf(DRIFT_FADE, 1.7, sqrt(spec.front_drive)), smoothstep(0.3, 0.7, gas))
	slide = move_toward(slide, want_slide, dt * (6.5 if handbrake else release))
	limit_rear *= 1.0 - 0.52 * slide

	# --- Longitudinal forces per unit mass.
	# The first half of the pedal is for creeping and parking, all of it is still full power.
	var press_down := gas_input if pace >= 8.0 else gas_input * lerpf(_gentle + (1.0 - _gentle) * gas_input, 1.0, smoothstep(2.0, 8.0, pace))
	var push := _engine(dt, u, press_down * (REVERSE_POWER if gear < 0 else 1.0), float(controls.get("clutch", 0.0)))
	if gear < 0: push *= 1.0 - smoothstep(REVERSE_LIMIT * 0.7, REVERSE_LIMIT, -u) # no wall at the top speed
	# Four-wheel drive sends power rearwards while cornering, so the front can steer.
	var share_front := spec.front_drive * (1.0 if spec.front_drive >= 1.0 else 1.0 - 0.40 * absf(steer_input))
	var push_front := push * share_front
	var push_rear := push - push_front
	var spun := 0.0
	# Traction control also holds power back in a corner, to keep grip for the turn.
	var allow := TRACTION * spec.traction * (1.0 - _trim * absf(steer_input) * smoothstep(4.0, 11.0, pace) * (1.0 - slide) if traction_control else 1.0)
	if gear < 0: allow *= REVERSE_GRIP
	var room_front := limit_front * allow
	var room_rear := maxf(limit_rear, hold_rear * load_rear * 0.6) * allow
	if absf(push_front) > room_front:
		spun = maxf(spun, absf(push_front) / room_front - 1.0)
		push_front = signf(push_front) * room_front * (1.0 if traction_control else 0.86)
	if absf(push_rear) > room_rear:
		spun = maxf(spun, absf(push_rear) / room_rear - 1.0)
		push_rear = signf(push_rear) * room_rear * (1.0 if traction_control else 0.86)
	if handbrake and throttle > 0.4 and pace < 3.0 and gear > 0:
		spun = maxf(spun, throttle) # burnout
	wheelspin = lerpf(wheelspin, clampf(spun * (0.25 if traction_control and not handbrake else 1.0), 0.0, 1.5), 1.0 - exp(-9.0 * dt))
	if boosting:
		push_rear += _boost_power

	# ABS trims the pedal to the road and moves some of what the light rear cannot use to
	# the front. Without it a full stamp locks the wheels on any surface, and the shortest
	# stop is found by squeezing to just below that.
	var stop := _brakes * brake_input * (1.0 - 0.12 * damage)
	# It also eases off over the last metre, so that the car does not stop with a jolt.
	stop *= minf(1.0, mu / (TIRE * 0.92)) * lerpf(0.55, 1.0, smoothstep(0.0, 4.0, pace)) if abs_on else BRAKE_RESERVE * _grip * press / G
	var stop_front := stop * spec.brake_bias
	var stop_rear := stop - stop_front
	_brake_lock = 0.0
	if not abs_on and brake_input > 0.05:
		if stop_front > limit_front * 0.92:
			_brake_lock = 1.0
			stop_front = limit_front * LOCKED
		# A valve keeps the rear below its limit: a locked rear axle overtakes the front.
		stop_rear = minf(stop_rear, limit_rear * 0.35)
	var hold_wheels := 0.94 - LOOSE_BRAKE * loose
	if abs_on:
		stop_front += maxf(0.0, stop_rear - limit_rear * hold_wheels) * 0.35
		# In a corner the rear is held back further, or the tail would overtake the nose.
		stop_rear = minf(stop_rear, limit_rear * (hold_wheels - CORNER_BRAKE * absf(steer_input)))
	stop_front = minf(stop_front, limit_front * hold_wheels)
	stop_rear = minf(stop_rear, limit_rear * hold_wheels)
	if handbrake:
		stop_rear = maxf(stop_rear, 5.2 + 2.0 * mu)
	# Friction ellipse: what is spent on driving or braking is lost sideways. Tyres give
	# less to power than to brakes (TRACTION), so full power takes most of what there is.
	var worth := (POWER_GRIP if traction_control else POWER_GRIP_RAW) + _worth
	var power_front := clampf(absf(push_front) / maxf(0.1, limit_front * worth), 0.0, 1.0)
	var power_rear := clampf(absf(push_rear if not boosting else push_rear - _boost_power) / maxf(0.1, limit_rear * worth), 0.0, 1.0)
	var used_front := clampf(power_front + stop_front / maxf(0.1, limit_front), 0.0, 0.95)
	var used_rear := clampf(power_rear + (stop_rear if not handbrake else 0.0) / maxf(0.1, limit_rear), 0.0, 0.84)
	var arm_front := _arm_front
	var arm_rear := _arm_rear
	var turn := -yaw_rate # clockwise, towards the right
	var alpha_rear := atan2(w - arm_rear * turn, maxf(pace, 5.0))
	used_rear *= 1.0 - TAIL_CATCH * smoothstep(0.12, 0.55, absf(alpha_rear))
	# A spinning tyre has little left to steer with, at whichever end is driven.
	var loose_front := 1.0 - SPIN_LOSS * minf(1.0, wheelspin * spec.front_drive)
	var loose_rear := 1.0 - SPIN_LOSS_REAR * minf(1.0, wheelspin * (1.0 - spec.front_drive))
	var side_front := limit_front * give_front * sqrt(1.0 - used_front * used_front) * loose_front * (0.12 if _brake_lock > 0.0 else 1.0)
	var side_rear := limit_rear * give_rear * sqrt(1.0 - used_rear * used_rear) * loose_rear

	# --- Lateral tyre forces from the slip angle at each axle.
	var cd := cos(delta)
	var sd := sin(delta)
	var across := w + arm_front * turn
	var front_side := across * cd - u * sd
	var front_roll := u * cd + across * sd
	var alpha_front := atan2(front_side, maxf(absf(front_roll), 5.0))
	var grab_front := -_tire(alpha_front / (PEAK_FRONT * peak), SLIDING_FRONT) * side_front
	var grab_rear := -_tire(alpha_rear / (PEAK_REAR * peak), SLIDING_REAR) * side_rear

	# --- Sum the forces in the body frame.
	var drive := push_front * cd + push_rear
	var force_u := drive - grab_front * sd
	var force_w := grab_front * cd + grab_rear + push_front * sd
	var drag := (spec.drag * u * absf(u)) / _mass
	force_u -= drag + G * grade
	# Part of the energy a slide would waste keeps the car rolling, so drifts carry speed.
	if u > 4.0:
		var wasted := -(grab_front * sin(alpha_front) + grab_rear * sin(alpha_rear))
		force_u += clampf(wasted, 0.0, 14.0) * lerpf(0.35, 0.72, slide if gas > 0.1 else 0.0)
	var resist := rolling + stop_front * cd + stop_rear
	if gas < 0.05 and brake < 0.05 and pace < 1.2:
		resist += 3.0 + G * absf(grade) # automatic hill hold
	if damage_mode == Damage.FULL:
		for t in 4:
			resist += (1.0 - tires[t]) * 0.9 * minf(1.0, pace / 6.0)
	var next_u := u + force_u * dt
	next_u = move_toward(next_u, 0.0, resist * dt)
	var before := velocity
	var next_w := w + force_w * dt
	velocity = fwd * next_u + right * next_w
	var spin_up := (grab_front * cd * arm_front - grab_rear * arm_rear + push_front * sd * arm_front) * _mass / _inertia
	if damage_mode == Damage.FULL:
		spin_up += ((1.0 - tires[1]) - (1.0 - tires[0])) * minf(pace, 20.0) * 0.06
	turn += spin_up * dt

	# --- Stability. Damp rotation the driver did not ask for; keep slides catchable.
	var geometric := u * tan(delta) / spec.wheelbase
	# Driven front wheels cannot turn in as far under power, and no aid changes that.
	var ceiling := mu * press / maxf(pace, 4.0) * (0.25 if _brake_lock > 0.0 else 1.0) * sqrt(1.0 - 0.9 * power_front * power_front)
	var wanted := clampf(geometric, -ceiling, ceiling)
	if stability_control and u > 5.0:
		# Leave driven rear wheels some room to push the tail round.
		var calm := (3.0 + 5.0 * spec.stability) * (1.0 - 0.95 * slide) * (1.0 - TAIL_FREE * power_rear * power_rear)
		# A tail already out further than power explains is brought back in.
		out = maxf(0.0, out - 0.07 - 0.07 * power_rear) * (1.0 - slide)
		turn = lerpf(turn, wanted + 4.0 * out * signf(body_slip), 1.0 - exp(-calm * dt))
	var angle := atan2(velocity.dot(right), maxf(absf(next_u), 0.5))
	if stability_control and slide > 0.05 and u > 5.0 and absf(angle) > 0.10:
		# Hold the slide at an angle the wheel chooses: more when steering into the corner,
		# less against it. Without this aid the driver has to balance it on the throttle.
		var into := -steer_input * signf(angle)
		var hold := lerpf(DRIFT_SHALLOW, DRIFT_DEEP, 0.5 + 0.5 * into) * (1.0 - 0.35 * spec.front_drive)
		var path := before.angle_to(velocity) / dt
		turn = lerpf(turn, path + 4.0 * (angle - signf(angle) * hold), 1.0 - exp(-7.0 * slide * dt))
	if u > 0.0 and before.length_squared() > 36.0 and absf(angle) > SPIN_FROM:
		# Past 20 degrees the tail gains on the nose more and more slowly.
		var over := (absf(angle) - SPIN_FROM) * signf(angle)
		if turn * over < 0.0:
			turn -= turn * minf(1.0, 19.0 * absf(over) * dt * (1.0 if steering_assist else 0.85))
	# Below walking pace the tyres roll without slip: follow the wheels exactly.
	var rolling_only := 1.0 - smoothstep(2.0, 7.0, velocity.length())
	if rolling_only > 0.0:
		var along := velocity.dot(fwd)
		turn = lerpf(turn, along * tan(delta) / spec.wheelbase, rolling_only)
		var follow := turn * arm_rear
		velocity += right * (follow - velocity.dot(right)) * rolling_only * (1.0 - exp(-30.0 * dt))
	yaw_rate = -clampf(turn, -4.5, 4.5)
	yaw = wrapf(yaw + yaw_rate * dt, -PI, PI)
	if velocity.length_squared() < 0.0009 and throttle < 0.05:
		velocity = Vector2.ZERO
	if gear < 0:
		var back := -velocity.dot(forward())
		if back > REVERSE_LIMIT:
			velocity += forward() * (back - REVERSE_LIMIT)

	_move_on_road(dt, steer)
	_finish(dt, before, wet, throttle)


## Normalised lateral force: rises to 1 at the peak, then falls to what is left when sliding.
static func _tire(slip: float, rest: float) -> float:
	var s := absf(slip)
	var f := s * (2.0 - s) if s < 1.0 else rest + (1.0 - rest) * exp(-1.1 * (s - 1.0))
	return f if slip > 0.0 else -f


func ratio(index: int) -> float:
	if index > 0:
		return _ratios[index - 1]
	return -_ratios[0] * 0.95 if index < 0 else 0.0


## Returns the push of the engine in m/s^2, before traction limits.
func _engine(dt: float, u: float, throttle: float, pedal: float) -> float:
	_shift_time = maxf(0.0, _shift_time - dt)
	_shift_hold = maxf(0.0, _shift_hold - dt)
	clutch = clampf(pedal, 0.0, 1.0) if gearbox == Gearbox.CLUTCH else 0.0
	if gearbox == Gearbox.AUTO and gear > 0:
		_automatic(u, throttle)
	var idle := spec.idle_rpm
	var rolling := absf(u) * absf(ratio(gear)) / spec.wheel_radius * 60.0 / TAU
	var turning := rolling * (1.0 + 0.55 * wheelspin)
	var open := gear == 0 or clutch > 0.6 or _shift_time > 0.0
	var target := turning
	if gear == 0 or clutch > 0.6:
		target = idle + throttle * (spec.redline - idle)
	else:
		# The clutch slips at launch, holding the engine near its torque.
		target = maxf(turning, idle + throttle * 2300.0 * (1.0 - clampf(turning / 4200.0, 0.0, 1.0)))
	if handbrake_burnout(throttle, u):
		target = maxf(target, spec.redline * 0.82)
	limiter = target > spec.redline and throttle > 0.1
	rpm = lerpf(rpm, clampf(target, idle, minf(9000.0, spec.redline * 1.03)), 1.0 - exp(-(22.0 if not open else 9.0) * dt))
	if limiter:
		rpm = minf(rpm, spec.redline)
	# Heat: load warms the engine, road speed cools it. Damage weakens cooling.
	var work := throttle * rpm / spec.redline
	if damage_mode == Damage.FULL:
		var settle := 74.0 + 24.0 * work + 58.0 * engine_wear + 26.0 * zones[0] - 10.0 * minf(1.0, absf(u) / 40.0)
		engine_temp = lerpf(engine_temp, settle, 1.0 - exp(-0.05 * dt))
		if engine_temp > 122.0:
			engine_wear = minf(1.0, engine_wear + (engine_temp - 122.0) * 0.0006 * dt)
	if open:
		return 0.0
	var health := 1.0 - 0.18 * damage
	if damage_mode == Damage.FULL:
		health = (1.0 - 0.10 * damage) * (1.0 - 0.55 * engine_wear) * (1.0 - 0.35 * smoothstep(112.0, 130.0, engine_temp))
	if fuel_on:
		if fuel <= 0.0:
			# Limp home on the reserve: never strand the driver.
			health *= 0.22 if absf(u) < 11.0 else 0.0
		elif not spec.electric or throttle > 0.0:
			var kilowatts := spec.torque_at(rpm) * _torque * rpm * TAU / 60000.0 * maxf(0.035, throttle)
			fuel = maxf(0.0, fuel - kilowatts * 0.001 * spec.burn * (1.0 + 0.6 * float(boosting)) * dt / spec.tank)
	var torque := spec.torque_at(rpm) * _torque * throttle * health
	# The limiter holds freely spinning wheels at the redline, where they still push.
	if turning > spec.redline and (wheelspin < 0.4 or rolling > spec.redline):
		torque = 0.0
	var braking_torque := spec.torque * spec.engine_braking * clampf(rpm / spec.redline, 0.0, 1.1) * (1.0 - throttle)
	var mps := torque * ratio(gear) * 0.92 / spec.wheel_radius / _mass
	var slow := braking_torque * absf(ratio(gear)) / spec.wheel_radius / _mass
	if absf(u) > 0.5:
		mps -= signf(u) * slow * minf(1.0, absf(u) / 4.0) * (1.0 - clutch)
	return mps * (1.0 - clutch)


func handbrake_burnout(throttle: float, u: float) -> bool:
	return wheelspin > 0.5 and throttle > 0.4 and absf(u) < 3.0


func _automatic(u: float, throttle: float) -> void:
	if _shift_time > 0.0:
		return
	var pace := maxf(0.0, u) / spec.wheel_radius * 60.0 / TAU
	var top := _ratios.size()
	var eager := smoothstep(0.2, 0.85, _eager)
	var up := spec.redline * lerpf(0.60, 0.95, eager)
	# Slipping wheels reach the limiter before the road speed asks for the next gear.
	# Waiting there made power upgrades slower and held stock cars back in the wet and on
	# dirt, so those change up early (0.85 stays clear of the downshift). Stock cars, and
	# so all rivals, keep their shifts on dry tarmac.
	var revs := pace * _ratios[gear - 1]
	var due := revs >= up or (_improved or _slick) and limiter and revs >= up * 0.85
	if gear < top and _shift_hold == 0.0 and due and slide < 0.3:
		_change(gear + 1)
	elif gear > 1 and pace * _ratios[gear - 2] < up * 0.80:
		var to := gear - 1
		while to > 1 and pace * _ratios[to - 2] < up * 0.80:
			to -= 1
		_change(to)


func _change(to: int) -> void:
	_shift_hold = 0.32 if to > gear else 0.12
	_shift_time = spec.shift_time
	gear = to


## Manual shift by one position; returns to neutral and reverse only near a stop.
func _request_shift(direction: int) -> void:
	if gearbox == Gearbox.AUTO:
		return
	if gearbox == Gearbox.CLUTCH and clutch < 0.5 and absf(velocity.dot(forward())) > 1.0:
		return # the lever does not move without the clutch
	var to := clampi(gear + signi(direction), -1, _ratios.size())
	var u := velocity.dot(forward())
	if to == gear or (to < 0 and u > 2.0) or (to > 0 and u < -2.0):
		return
	# Refuse a downshift that would over-rev the engine.
	if to > 0 and to < gear and absf(u) * _ratios[to - 1] / spec.wheel_radius * 60.0 / TAU > spec.redline * 1.04:
		return
	_change(to)


func confine_body(center: Vector2, heading: Vector2) -> Vector2:
	var result: Vector2 = _confine(center)
	var arm := heading * BODY_ARM
	result += _confine(result + arm) - (result + arm)
	result += _confine(result - arm) - (result - arm)
	if _levels:
		segment = roads.segment_at(result, segment)
	return result


func _move_on_road(dt: float, steer: float) -> void:
	var heading := forward()
	var desired := pos + velocity * dt
	pos = confine_body(desired, heading)
	var correction := pos - desired
	if correction.length_squared() < 0.00000001:
		return
	var normal := correction.normalized()
	var closing := -velocity.dot(normal)
	if closing <= 0.0:
		return
	impact(normal, closing)
	# Guide glancing hits along the wall. Steering still frees the nose at a
	# dead stop, where the wheels alone cannot turn the car.
	var tangent := heading.slide(normal)
	if tangent.length_squared() > 0.01:
		yaw = rotate_toward(yaw, atan2(-tangent.x, -tangent.y), 2.8 * dt)
	else:
		yaw += steer * signf(heading.dot(normal)) * 1.8 * dt


## Normal points away from the obstacle; strength is closing speed in m/s.
func impact(normal: Vector2, strength: float) -> void:
	if strength <= 0.0 or normal.is_zero_approx():
		return
	var n := normal.normalized()
	var hit := minf(strength, 100.0)
	var inward := clampf(-velocity.dot(n), 0.0, hit)
	var bounce := 0.13 * smoothstep(2.0, 12.0, hit)
	# Resolve penetration on every contact, but transfer a moving vehicle's
	# momentum only once while the two cars overlap.
	var push := (hit - inward) * 0.4 if _impact_time == 0.0 else 0.0
	velocity += n * (inward * (1.0 + bounce) + push)
	if hit > 3.5 and _impact_time == 0.0:
		velocity -= velocity.slide(n) * minf(hit * 0.004, 0.2)
		_repair_wait = 4.0
		slide *= 0.4
		_hurt(n, hit)
		if hit > hit_strength:
			hit_strength = hit
			hit_normal = n
	if hit > 3.5 or hit - inward > 0.01:
		_impact_time = 0.32
	speed = velocity.length() * 3.6


func _hurt(n: Vector2, hit: float) -> void:
	if damage_mode == Damage.OFF:
		return
	var amount := (hit - 3.5) * 0.0075
	damage = minf(1.0, damage + amount)
	# The struck side faces away from the push.
	var fwd := forward()
	var from_front := -n.dot(fwd)
	var from_right := -n.dot(Vector2(-fwd.y, fwd.x))
	var zone := (0 if from_front > 0.0 else 1) if absf(from_front) > absf(from_right) else (3 if from_right > 0.0 else 2)
	zones[zone] = minf(1.0, zones[zone] + amount * 2.4)
	if damage_mode != Damage.FULL:
		return
	if zone == 0:
		engine_wear = minf(1.0, engine_wear + amount * 0.8)
	# A heavy blow to a corner that is already bent cuts the nearest tyre.
	if hit > 16.0 and zones[zone] > 0.45:
		puncture((0 if from_front >= 0.0 else 2) + (1 if from_right > 0.0 else 0))


func puncture(index: int) -> void:
	if damage_mode == Damage.FULL:
		tires[index] = 0.0


## Return the minimum correction pointing away from the other vehicle.
func overlap(other: Vector2, heading: Vector2, arm: float = BODY_ARM, width: float = CONTACT_WIDTH) -> Vector2:
	var reach := BODY_ARM + arm + width + 0.1
	if pos.distance_squared_to(other) > reach * reach:
		return Vector2.ZERO
	var nose := forward() * BODY_ARM
	var hood := heading * arm
	var pair := Geometry2D.get_closest_points_between_segments(pos - nose, pos + nose, other - hood, other + hood)
	var gap := pair[0] - pair[1]
	var d := gap.length()
	if d >= width:
		return Vector2.ZERO
	if d < 0.001:
		var side := heading.orthogonal()
		return side * (width if side.dot(pos - other) >= 0 else -width)
	return gap * ((width - d) / d)


## Solid contact. A cooldown elsewhere limits damage and sound only.
func separate(correction: Vector2, other_velocity: Vector2) -> void:
	var n := correction.normalized()
	pos = confine_body(pos + correction, forward())
	var closing := (other_velocity - velocity).dot(n)
	if closing > 0.0:
		velocity += n * closing
		speed = velocity.length() * 3.6


## Two simulated cars: exchange momentum by mass, with a twist from off-centre hits.
## Returns the closing speed, or 0 when they do not touch.
func collide(other) -> float:
	var correction: Vector2 = overlap(other.pos, other.forward())
	if correction.is_zero_approx():
		return 0.0
	var relative: Vector2 = velocity - other.velocity
	if relative.length_squared() > FAST_CONTACT * FAST_CONTACT:
		correction = _rewind(other, relative, correction)
	var n := correction.normalized()
	var total: float = _mass + other._mass
	var share: float = other._mass / total
	pos = confine_body(pos + correction * share, forward())
	other.pos = other.confine_body(other.pos - correction * (1.0 - share), other.forward())
	var closing: float = (other.velocity - velocity).dot(n)
	if closing <= 0.0:
		return 0.0
	var impulse := closing * (1.0 + 0.12 * smoothstep(2.0, 12.0, closing))
	velocity += n * impulse * share
	other.velocity -= n * impulse * (1.0 - share)
	if closing > 1.0:
		var touch: Vector2 = (pos + other.pos) * 0.5
		yaw_rate += _twist(touch - pos, n, impulse * share)
		other.yaw_rate += _twist(touch - other.pos, -n, impulse * (1.0 - share))
	for pair in [[self, n], [other, -n]]:
		var car = pair[0]
		if closing > 3.5 and car._impact_time == 0.0:
			car._impact_time = 0.32
			car._repair_wait = 4.0
			car._hurt(pair[1], closing)
			if closing > car.hit_strength:
				car.hit_strength = closing
				car.hit_normal = pair[1]
		car.speed = car.velocity.length() * 3.6
	return closing


## At high closing speed one update carries the cars deep into each other, where
## the shortest way out would be sideways or even through. Go back to first touch.
func _rewind(other, relative: Vector2, deep: Vector2) -> Vector2:
	var clear := minf(1.0 / 30.0, 5.0 / relative.length())
	var here := pos
	var there: Vector2 = other.pos
	pos = here - velocity * clear
	var heading: Vector2 = other.forward()
	if not overlap(there - other.velocity * clear, heading).is_zero_approx():
		pos = here # they were touching already
		return deep
	var touch := 0.0
	var result := deep
	for i in 7:
		var middle := (touch + clear) * 0.5
		pos = here - velocity * middle
		var found := overlap(there - other.velocity * middle, heading)
		if found.is_zero_approx():
			clear = middle
		else:
			touch = middle
			result = found
	pos = here - velocity * touch
	other.pos = there - other.velocity * touch
	return result


func _twist(arm: Vector2, n: Vector2, impulse: float) -> float:
	# Ground-plane axes are x right, z back, so a positive cross turns clockwise.
	return clampf(-arm.cross(n) * impulse * 0.22, -1.6, 1.6)


func _finish(dt: float, before: Vector2, wet: float, throttle: float) -> void:
	var fwd := forward()
	var right := Vector2(-fwd.y, fwd.x)
	var u := velocity.dot(fwd)
	var mps := velocity.length()
	speed = mps * 3.6
	var change := (velocity - before) / dt
	longitudinal_g = clampf(change.dot(fwd) / G, -4.0, 4.0)
	lateral_g = clampf(change.dot(right) / G, -4.0, 4.0)
	_ax = lerpf(_ax, clampf(change.dot(fwd), -26.0, 22.0), 1.0 - exp(-_shift_rate * dt))
	var slip := absf(velocity.dot(right)) / maxf(1.0, mps)
	var sliding := smoothstep(0.13, 0.52, slip) * smoothstep(5.0, 15.0, mps) if u > 0.0 else 0.0
	drift = lerpf(drift, sliding, 1.0 - exp(-12.0 * dt))
	var turning := u / spec.wheel_radius * (1.0 + wheelspin * 0.6)
	if throttle > 0.4 and mps < 3.0:
		turning += wheelspin * 40.0
	spin = fmod(spin + turning * dt, TAU)
	# Springs carry the body: squat, dive, lean and settle after bumps.
	_pitch_v += (clampf(_ax * 0.0030, -0.052, 0.040) * (0.5 + 0.5 * _sway) * _stiff - pitch * _stiff - _pitch_v * _damp) * dt
	pitch += _pitch_v * dt
	_roll_v += (clampf(lateral_g * 0.030, -0.066, 0.066) * _sway * _stiff - roll * _stiff - _roll_v * _damp) * dt
	roll += _roll_v * dt
	var ground: float = ground_at(pos)
	var climb := clampf((ground - _ground) / dt, -30.0, 30.0)
	_ground = ground
	var bump := 0.0
	if surface < 0.95:
		bump = sin(pos.x * 1.9 + pos.y * 1.3) * (1.0 - surface) * minf(1.0, mps * 0.05) * 3.2
	_heave_v += (-heave * _stiff * 1.3 - _heave_v * _damp * 1.15 + bump * 9.0) * dt - clampf(climb * 0.0008, -0.02, 0.02)
	heave = clampf(heave + _heave_v * dt, -0.075, 0.075)
	if wet > 0.0 and damage_mode == Damage.FULL:
		engine_temp = maxf(AMBIENT, engine_temp - 0.02 * wet * dt)
