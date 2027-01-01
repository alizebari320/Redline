extends RefCounted
## Repeatable measurements of vehicles/vehicle_sim.gd on a plain of any grip and slope.
## Everything is deterministic: the same build always prints the same numbers.
## tests/handling.gd prints them as tables, tests/suites/physics.gd asserts on them.

const Sim = preload("res://vehicles/vehicle_sim.gd")
const Catalog = preload("res://vehicles/catalog.gd")
const STEP := Sim.STEP
const DIRT := Vector2(0.74, 0.5) # grip and rolling resistance of a dirt road in world/plan.gd

## Endless plane climbing towards -Z, with a wall at x = +-wall.
class Plain:
	var grade := 0.0
	var wall := INF
	var ground := Vector2(1.0, 0.16)
	func confine(p: Vector2) -> Vector2: return Vector2(clampf(p.x, -wall, wall), p.y)
	func altitude(p: Vector2) -> float: return -p.y * grade
	func surface_at(_p: Vector2) -> Vector2: return ground


static func car(id: int, kmh: float = 0.0, set_up: Dictionary = {}) -> Sim:
	var road := Plain.new()
	road.grade = set_up.get("grade", 0.0)
	road.wall = set_up.get("wall", INF)
	road.ground = set_up.get("ground", road.ground)
	var sim := Sim.new()
	sim.setup(road, Catalog.spec(id))
	sim.damage_mode = Sim.Damage.OFF
	sim.place(Vector2.ZERO, 0.0)
	if not set_up.get("aids", true):
		sim.abs_on = false
		sim.traction_control = false
		sim.stability_control = false
		sim.steering_assist = false
	for key: String in ["abs_on", "traction_control", "stability_control", "steering_assist"]:
		if set_up.has(key): sim.set(key, set_up[key])
	push(sim, kmh)
	return sim


## Already rolling straight ahead, in a sensible gear.
static func push(sim: Sim, kmh: float) -> void:
	sim.velocity = sim.forward() * kmh / 3.6
	sim.speed = kmh
	for gear in range(1, sim._ratios.size() + 1):
		sim.gear = gear
		if sim.spec.gear_speed(gear) * 0.8 > kmh / 3.6: break


static func along(sim: Sim) -> float:
	return sim.velocity.dot(sim.forward())


## Angle between nose and travel, in degrees.
static func sideslip(sim: Sim) -> float:
	return rad_to_deg(absf(sim.forward().angle_to(sim.velocity))) if sim.speed > 3.0 else 0.0


static func with_wet(controls: Dictionary, set_up: Dictionary) -> Dictionary:
	controls.wet = set_up.get("wet", 0.0)
	return controls


## One step with the speed held, so that only the balance of the car shows.
static func pinned(sim: Sim, kmh: float, controls: Dictionary) -> void:
	sim.advance(STEP, controls)
	sim.velocity = sim.velocity.normalized() * kmh / 3.6


static func launch(id: int, set_up: Dictionary = {}) -> Dictionary:
	var sim := car(id, 0.0, set_up)
	var out := {"to_100": INF, "to_200": INF, "quarter": INF, "spin": 0.0, "spinning": 0.0}
	var last := 0.0
	var time := 0.0
	var go := with_wet({"gas": 1.0}, set_up)
	while time < 90.0:
		sim.advance(STEP, go)
		time += STEP
		if sim.speed >= 100.0: out.to_100 = minf(out.to_100, time)
		if sim.speed >= 200.0: out.to_200 = minf(out.to_200, time)
		if sim.pos.length() >= 402.3: out.quarter = minf(out.quarter, time)
		out.spin = maxf(out.spin, sim.wheelspin)
		if sim.wheelspin > 0.12: out.spinning += STEP
		if fmod(time, 2.0) < STEP:
			if time > 6.0 and sim.speed - last < 0.1: break
			last = sim.speed
	out.top = sim.speed
	return out


## Metres to stop with the pedal stamped down.
static func stop(id: int, kmh: float = 100.0, set_up: Dictionary = {}) -> float:
	var sim := car(id, kmh, set_up)
	var pedal := with_wet({"brake": set_up.get("pedal", 1.0)}, set_up)
	for i in 120 * 40:
		sim.advance(STEP, pedal)
		if sim.speed < 1.0 or sim.gear < 0: break
	return sim.pos.length()


## Steady cornering at one speed: lateral g and sideslip with the wheel at "steer".
static func corner(id: int, kmh: float, set_up: Dictionary = {}) -> Dictionary:
	var sim := car(id, kmh, set_up)
	var turn := with_wet({"steer": set_up.get("steer", 1.0), "gas": 0.25}, set_up)
	var g := 0.0
	var slip := 0.0
	for i in 360:
		pinned(sim, kmh, turn)
		if i >= 240:
			g += absf(sim.yaw_rate) * sim.velocity.length() / Sim.G / 120.0
			slip += sideslip(sim) / 120.0
	return {"g": g, "slip": slip}


## Half lock from straight ahead: time to 90 % of the settled turning rate, and overshoot.
static func response(id: int, kmh: float = 100.0, set_up: Dictionary = {}) -> Dictionary:
	var sim := car(id, kmh, set_up)
	var rates := PackedFloat32Array()
	for i in 300:
		pinned(sim, kmh, with_wet({"steer": 0.5, "gas": 0.25}, set_up))
		rates.append(absf(sim.yaw_rate))
	var steady := 0.0
	for i in range(240, 300): steady += rates[i] / 60.0
	var out := {"ms": INF, "overshoot": 0.0}
	for i in 240:
		if rates[i] >= steady * 0.9 and out.ms == INF: out.ms = (i + 1) * STEP * 1000.0
		out.overshoot = maxf(out.overshoot, (rates[i] / steady - 1.0) * 100.0)
	return out


## Path of the car's middle at walking pace and full lock, in metres across.
static func circle(id: int) -> float:
	var sim := car(id)
	var total := 0.0
	for i in 600:
		sim.advance(STEP, {"steer": 1.0, "gas": 0.35 if sim.speed < 8.0 else 0.0})
		if i >= 480: total += 2.0 * sim.velocity.length() / maxf(0.001, absf(sim.yaw_rate)) / 120.0
	return total


## What the pedals do to a car in a corner at constant speed, as a change of turning rate in
## per cent and of sideslip in degrees. Positive turns in further, negative runs wide.
## "power": full throttle from almost none. "lift": off the throttle from "lift_from".
static func balance(id: int, kmh: float = 80.0, set_up: Dictionary = {}) -> Dictionary:
	var out := {}
	for pedal: String in ["power", "lift"]:
		var sim := car(id, kmh, set_up)
		var hold := with_wet({"steer": set_up.get("steer", 0.75), "gas": 0.15 if pedal == "power" else set_up.get("lift_from", 1.0)}, set_up)
		for i in 240: pinned(sim, kmh, hold)
		var rate := absf(sim.yaw_rate)
		var slip := sideslip(sim)
		hold.gas = 1.0 if pedal == "power" else 0.0
		var most := 0.0
		var turned := 0.0
		for i in 120:
			pinned(sim, kmh, hold)
			turned += absf(sim.yaw_rate) / 120.0
			most = maxf(most, sideslip(sim))
		out[pedal] = (turned / rate - 1.0) * 100.0
		out[pedal + "_slip"] = most - slip
	return out


## Largest sideslip when the brakes go on half way round a 120 km/h corner.
static func trail_brake(id: int, pedal: float, set_up: Dictionary = {}) -> float:
	var sim := car(id, 120.0, set_up)
	var most := 0.0
	for i in 60: sim.advance(STEP, with_wet({"steer": 0.7, "gas": 0.5}, set_up))
	for i in 240:
		sim.advance(STEP, with_wet({"steer": 0.7, "brake": pedal}, set_up))
		if sim.speed > 25.0: most = maxf(most, sideslip(sim))
	return most


## One lane to the left and straight on, with the throttle where it was.
static func lane_change(id: int, kmh: float, set_up: Dictionary = {}) -> Dictionary:
	var sim := car(id, kmh, set_up)
	var reach: float = set_up.get("steer", 0.7)
	var most := 0.0
	var wide := 0.0
	for i in 144:
		sim.advance(STEP, with_wet({"gas": 0.5, "steer": -reach * sin(i / 144.0 * TAU)}, set_up))
		most = maxf(most, sideslip(sim))
	var settled := 0.0
	for i in 240:
		sim.advance(STEP, with_wet({"gas": 0.5}, set_up))
		most = maxf(most, sideslip(sim))
		wide = maxf(wide, -sim.pos.x)
		if sideslip(sim) > 1.0 or absf(sim.yaw_rate) > 0.05: settled = (i + 1) * STEP
	return {"offset": -sim.pos.x, "slip": most, "settle": settled, "heading": rad_to_deg(absf(sim.yaw))}


## Speed in km/h after one short stab at a pedal from rest.
static func tap(id: int, pedal: String, seconds: float = 0.15) -> float:
	var sim := car(id)
	var most := 0.0
	for i in 120:
		sim.advance(STEP, {pedal: 1.0} if i < seconds * 120.0 else {})
		most = maxf(most, sim.speed)
	return most


## Brake from 60 km/h. "held": seconds the car stands before the same press reverses it;
## "fresh": seconds from a new press until it rolls backwards at 3 km/h.
static func reverse(id: int) -> Dictionary:
	var out := {"held": 5.0, "fresh": 5.0}
	var sim := car(id, 60.0)
	while along(sim) > 0.25: sim.advance(STEP, {"brake": 1.0})
	for i in 600:
		sim.advance(STEP, {"brake": 1.0})
		if along(sim) < -0.3:
			out.held = (i + 1) * STEP
			break
	sim = car(id, 60.0)
	while along(sim) > 0.05: sim.advance(STEP, {"brake": 1.0})
	for i in 12: sim.advance(STEP, {})
	for i in 600:
		sim.advance(STEP, {"brake": 1.0})
		if along(sim) < -3.0 / 3.6:
			out.fresh = (i + 1) * STEP
			break
	return out


static func hill(id: int, grade: float, set_up: Dictionary = {}) -> Dictionary:
	var road := set_up.duplicate()
	road.grade = grade
	var out := {"start": 20.0, "rollback": 0.0, "hold": 0.0, "coast": 0.0}
	var sim := car(id, 0.0, road)
	for i in 120 * 20:
		sim.advance(STEP, with_wet({"gas": 1.0}, set_up))
		out.rollback = maxf(out.rollback, sim.pos.y)
		if sim.speed > 30.0 and along(sim) > 0.0:
			out.start = (i + 1) * STEP
			break
	sim = car(id, 0.0, road)
	for i in 600: sim.advance(STEP, {})
	out.hold = sim.pos.length()
	# The same hill downwards, feet off the pedals and then on the brake.
	road.grade = -grade
	sim = car(id, 30.0, road)
	for i in 600: sim.advance(STEP, {})
	out.coast = sim.speed
	return out


## Handbrake entry at 95 km/h, held on the throttle, then let go.
static func drift(id: int, set_up: Dictionary = {}) -> Dictionary:
	var sim := car(id, 95.0, set_up)
	for i in 54: sim.advance(STEP, with_wet({"gas": 0.6, "steer": 1.0, "handbrake": true}, set_up))
	var out := {"entry": sideslip(sim), "peak": 0.0, "angle": 0.0, "speed": 0.0, "recovery": 6.0}
	for i in 180:
		sim.advance(STEP, with_wet({"gas": 1.0, "steer": 0.6}, set_up))
		out.peak = maxf(out.peak, sideslip(sim))
		out.angle += sideslip(sim) / 180.0
	out.speed = sim.speed
	for i in 720:
		sim.advance(STEP, with_wet({"gas": 0.3}, set_up))
		if sideslip(sim) < 4.0 and absf(sim.yaw_rate) < 0.15:
			out.recovery = (i + 1) * STEP
			break
	return out


## Drift points a minute, by the formula of events.gd: round and round under power with a
## short pull on the handbrake whenever the car has straightened.
static func drift_points(id: int, set_up: Dictionary = {}) -> float:
	var sim := car(id, 80.0, set_up)
	var points := 0.0
	var pull := 0.0
	for i in 120 * 60:
		pull = maxf(0.0, pull - STEP)
		if pull == 0.0 and sim.drift < 0.1 and sim.speed > 45.0: pull = 0.35
		sim.advance(STEP, with_wet({"gas": 1.0, "steer": 0.8, "handbrake": pull > 0.05}, set_up))
		if sim.speed > 28.0 and sim.drift > 0.12: points += (sim.speed - 12.0) * (1.5 + 4.5 * sim.drift) * STEP
	return points


## Can a driver without aids catch a slide? Handbrake entry, then opposite lock in
## proportion to the angle and half throttle: largest angle, and seconds until straight.
static func catch_slide(id: int, set_up: Dictionary = {}) -> Dictionary:
	var sim := car(id, 90.0, set_up)
	for i in 36: sim.advance(STEP, {"gas": 0.5, "steer": 1.0, "handbrake": true})
	var out := {"peak": 0.0, "time": 6.0}
	for i in 720:
		var angle := sim.forward().angle_to(sim.velocity)
		sim.advance(STEP, {"gas": 0.3, "steer": clampf(angle * 2.2, -1.0, 1.0)})
		out.peak = maxf(out.peak, sideslip(sim))
		if sideslip(sim) < 4.0 and absf(sim.yaw_rate) < 0.2:
			out.time = (i + 1) * STEP
			break
	return out


## A nudge on the rear corner at 110 km/h with the driver doing nothing but holding on:
## largest angle, seconds until straight, speed left.
static func nudge(id: int, set_up: Dictionary = {}) -> Dictionary:
	var sim := car(id, 110.0, set_up)
	for i in 30: sim.advance(STEP, {"gas": 0.5})
	sim.velocity += Vector2(4.0, 0.0)
	sim.yaw_rate += 1.4
	var out := {"peak": 0.0, "time": 8.0, "speed": 0.0}
	for i in 960:
		sim.advance(STEP, {"gas": 0.5})
		out.peak = maxf(out.peak, sideslip(sim))
		if sideslip(sim) < 3.0 and absf(sim.yaw_rate) < 0.1:
			out.time = (i + 1) * STEP
			break
	out.speed = sim.speed
	return out


## Aids off and nobody correcting: a tug at the wheel as quick as a thumb can give it, then
## hands still. Largest angle and seconds from letting go until the car runs straight.
static func tug(id: int, kmh: float, seconds: float, gas: float) -> Dictionary:
	var sim := car(id, kmh, {"aids": false})
	var out := {"peak": 0.0, "time": 9.9}
	var wheel := 0.0
	for i in 960:
		var time := i * STEP
		wheel = move_toward(wheel, 1.0, thumb(sim) * STEP) if time < seconds else move_toward(wheel, 0.0, 9.0 * STEP)
		sim.advance(STEP, {"gas": gas, "steer": wheel})
		out.peak = maxf(out.peak, sideslip(sim))
		if time > seconds and sideslip(sim) < 3.0 and absf(sim.yaw_rate) < 0.1:
			out.time = time - seconds
			break
	return out


## Aids off, brakes stamped for half a second in a 120 km/h bend and let go: turning rate
## with locked wheels, seconds until the car steers again, and the largest angle.
static func stamp(id: int) -> Dictionary:
	var sim := car(id, 120.0, {"aids": false})
	for i in 60: sim.advance(STEP, {"brake": 1.0, "steer": 0.5})
	var out := {"locked": absf(sim.yaw_rate), "again": 9.9, "peak": 0.0}
	for i in 240:
		sim.advance(STEP, {"steer": 0.5})
		out.peak = maxf(out.peak, sideslip(sim))
		if absf(sim.yaw_rate) > 0.5: out.again = minf(out.again, (i + 1) * STEP)
	return out


## Gear changes of the automatic in 10 s while the throttle is tapped on and off, as with
## a button that knows nothing in between.
static func shifts(id: int, kmh: float = 80.0) -> int:
	var sim := car(id, kmh)
	var count := 0
	var last := sim.gear
	for i in 1200:
		sim.advance(STEP, {"gas": 1.0 if (i / 48) % 2 == 0 else 0.0})
		if sim.gear != last: count += 1
		last = sim.gear
	return count


## Springs: milliseconds until the nose has dived 90 % of the way under full braking, and
## until the body has leaned 90 % of the way in a fast corner.
static func springs(id: int) -> Dictionary:
	var dive := PackedFloat32Array()
	var sim := car(id, 140.0)
	for i in 90:
		sim.advance(STEP, {"brake": 1.0})
		dive.append(absf(sim.pitch))
	var lean := PackedFloat32Array()
	sim = car(id, 100.0)
	for i in 120:
		pinned(sim, 100.0, {"steer": 1.0, "gas": 0.25})
		lean.append(absf(sim.roll))
	return {"dive": _rise(dive), "lean": _rise(lean)}


static func _rise(values: PackedFloat32Array) -> float:
	var end := values[-1]
	for i in values.size():
		if values[i] >= end * 0.9: return (i + 1) * STEP * 1000.0
	return 0.0


## Full throttle and full lock out of a 50 km/h corner: the largest sideslip in degrees.
static func power_slide(id: int, set_up: Dictionary = {}) -> float:
	var sim := car(id, 50.0, set_up)
	var most := 0.0
	for i in 240:
		sim.advance(STEP, with_wet({"gas": 1.0, "steer": 1.0}, set_up))
		most = maxf(most, sideslip(sim))
	return most


## Into a wall at 90 km/h, throttle held: speed left 2 s later. Then nose to the wall, back
## out with opposite lock and drive away: seconds until 30 km/h along the road.
static func crash(id: int) -> Dictionary:
	var out := {}
	for degrees: int in [20, 45, 90]:
		var sim := car(id, 0.0, {"wall": 6.0})
		sim.yaw = -deg_to_rad(degrees)
		push(sim, 90.0)
		for i in 240: sim.advance(STEP, {"gas": 1.0})
		out["after_%d" % degrees] = sim.speed
	var stuck := car(id, 0.0, {"wall": 6.0})
	stuck.yaw = -PI / 2.0
	push(stuck, 60.0)
	for i in 120: stuck.advance(STEP, {"gas": 1.0})
	out.away = 15.0
	for i in 120 * 15:
		var time := i * STEP
		stuck.advance(STEP, {"brake": 1.0, "steer": 1.0} if time < 1.3 else {"gas": 1.0, "steer": clampf(stuck.yaw * 2.0, -1.0, 1.0)})
		if time > 1.3 and stuck.velocity.y < -30.0 / 3.6:
			out.away = time
			break
	return out


# --- Whole laps on the real roads ------------------------------------------------

## The middle of one of the original event routes.
static func course(roads, name: String) -> PackedVector2Array:
	var events = load("res://events.gd").new()
	var player = load("res://drive.gd").new()
	player.setup(roads, 0, {})
	events.setup(roads, player)
	events.start(name)
	var path: PackedVector2Array = events._course.duplicate()
	events.cancel()
	events.free()
	player.free()
	return path


## The middle of a named road outside the old city, such as the dirt "Loggers Trail".
static func trail(roads, name: String) -> PackedVector2Array:
	var path := PackedVector2Array()
	for link in roads.net.links:
		if link.name != name: continue
		for i in link.count: path.append(roads.net.points[link.first + i])
		break
	return path


## How fast a thumb turns the wheel, per second, as in mobile/touch.gd.
static func thumb(sim: Sim) -> float:
	return 5.5 * lerpf(1.0, 0.58, smoothstep(45.0, 160.0, sim.speed))


## The rivals' driver relies on stability control: it brakes into corners and never catches
## a slide. This is what somebody who switched the aids off would do with its wishes.
static func _corrected(wish: Dictionary, sim: Sim, backing: bool) -> Dictionary:
	if backing or sim.speed < 15.0: return wish
	var tail := sim.forward().angle_to(sim.velocity)
	var calm := smoothstep(0.10, 0.25, absf(tail))
	wish.steer *= lerpf(1.0, 0.6, smoothstep(160.0, 230.0, sim.speed))
	wish.steer = clampf(lerpf(wish.steer, tail * 2.2, calm) + sim.yaw_rate * 0.25 * calm, -1.0, 1.0)
	wish.gas = minf(wish.gas, 1.0 - 0.6 * absf(wish.steer)) * (1.0 - 0.7 * calm)
	wish.brake = minf(wish.brake, 0.45) * (1.0 - absf(wish.steer))
	return wish


## Seconds over a course. "corrects" drives with more care, see above. "thumbs" replaces the computer's exact pedals and steering with
## what a phone can send: pedals fully on or off, steering that builds up like mobile/touch.gd.
static func lap(roads, path: PackedVector2Array, id: int, set_up: Dictionary = {}) -> Dictionary:
	var ai = load("res://vehicles/ai_driver.gd").new()
	ai.setup(roads, Catalog.spec(id), {}, set_up.get("skill", 0.8))
	ai.wet = set_up.get("wet", 0.0)
	ai.nitro = false
	var sim: Sim = ai.sim
	for key: String in ["abs_on", "traction_control", "stability_control", "steering_assist"]:
		sim.set(key, set_up.get("aids", true))
	var way := path[0].direction_to(path[1])
	ai.place(path[0] + Vector2(-way.y, way.x) * 3.5, atan2(-way.x, -way.y))
	ai.follow(path)
	var thumbs: bool = set_up.get("thumbs", false)
	var out := {"time": 0.0, "hits": 0, "slip": 0.0}
	var wheel := 0.0
	while out.time < 260.0 and not ai.finished:
		if thumbs:
			var wish: Dictionary = ai._drive(1.0 / 60.0, [])
			var goal := signf(wish.steer) if absf(wish.steer - wheel) > 0.10 and absf(wish.steer) > absf(wheel) else 0.0
			if goal * wheel < 0.0: wheel = 0.0
			var rate := 9.0 if absf(goal) < absf(wheel) else thumb(sim)
			if absf(wish.steer - wheel) > 0.10: wheel = move_toward(wheel, goal, rate / 60.0)
			sim.advance(1.0 / 60.0, {"gas": float(wish.gas > 0.45), "brake": float(wish.brake > 0.25), "steer": wheel, "wet": ai.wet})
			ai._find(false)
		elif set_up.get("corrects", false):
			sim.advance(1.0 / 60.0, _corrected(ai._drive(1.0 / 60.0, []), sim, ai._reverse > 0.0))
			ai._find(false)
		else:
			ai.step(1.0 / 60.0, [])
		out.time += 1.0 / 60.0
		out.slip = maxf(out.slip, sideslip(sim))
		if sim.hit_strength > 0.0:
			if sim.hit_strength > 3.5: out.hits += 1
			sim.hit_strength = 0.0
	return out
