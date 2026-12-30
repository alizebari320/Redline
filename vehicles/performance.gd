extends RefCounted
## Truthful showroom figures: each number is measured by driving the real
## simulation on an endless flat road, never typed in by hand.

const Catalog = preload("res://vehicles/catalog.gd")
const Sim = preload("res://vehicles/vehicle_sim.gd")
const Spec = preload("res://vehicles/vehicle_spec.gd")

class FlatRoad:
	func confine(p: Vector2) -> Vector2: return p
	func altitude(_p: Vector2) -> float: return 0.0

static var _cache := {}


## top km/h, accel m/s^2 (average to 60 km/h), grip 0..100, plus measured times.
static func rating(id: int, upgrades: Dictionary = {}) -> Dictionary:
	var key := "%d %s" % [id, JSON.stringify(upgrades, "", true)]
	if not _cache.has(key):
		_cache[key] = measure(Catalog.spec(id), upgrades)
	return _cache[key].duplicate()


static func measure(spec: Spec, upgrades: Dictionary = {}) -> Dictionary:
	var road := FlatRoad.new()
	var car := Sim.new()
	car.damage_mode = Sim.Damage.OFF
	car.setup(road, spec, upgrades)
	var out := {"power": car.spec.peak_power_kw() * car._torque, "mass": car._mass}
	# Standing start until speed stops rising. Coarse 40 ms calls keep this quick;
	# the physics inside still advances in its fixed slices.
	car.place(Vector2.ZERO, 0.0)
	var time := 0.0
	var last := 0.0
	for i in 1600:
		car.advance(0.05, {"gas": 1.0})
		time += 0.05
		if not out.has("to_60") and car.speed >= 60.0: out.to_60 = time
		if not out.has("to_100") and car.speed >= 100.0: out.to_100 = time
		if not out.has("to_200") and car.speed >= 200.0: out.to_200 = time
		if not out.has("quarter") and -car.pos.y >= 402.3: out.quarter = time
		if i % 40 == 39:
			if car.speed - last < 0.15: break
			last = car.speed
	out.top = car.speed
	out.accel = 60.0 / 3.6 / out.get("to_60", 99.0)
	# Emergency stop from 100 km/h.
	car.place(Vector2.ZERO, 0.0)
	car.velocity = Vector2.UP * 100.0 / 3.6
	for i in 400:
		car.advance(Sim.STEP, {"gas": 0.0, "brake": 1.0})
		if car.speed < 1.0 or car.gear < 0: break
	out.braking = -car.pos.y
	# Steady circle at 90 km/h under full lock.
	car.place(Vector2.ZERO, 0.0)
	car.velocity = Vector2.UP * 25.0
	var total := 0.0
	for i in 240:
		car.advance(Sim.STEP, {"gas": 1.0 if car.speed < 90.0 else 0.2, "steer": 1.0})
		if i >= 120: total += absf(car.yaw_rate) * car.velocity.length()
	out.lateral_g = total / 120.0 / Sim.G
	out.grip = clampf(out.lateral_g / 2.9 * 100.0, 0.0, 100.0)
	return out
