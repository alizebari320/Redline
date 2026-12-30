extends RefCounted
## Behaviour of vehicles/vehicle_sim.gd: repeatable, stable and believable.

const Sim = preload("res://vehicles/vehicle_sim.gd")
const Catalog = preload("res://vehicles/catalog.gd")
const Ratings = preload("res://vehicles/performance.gd")
const DT := 1.0 / 60.0

## Endless plane, optionally sloping up towards -Z, walled at a distance, slippery.
class Flat:
	var grade := 0.0
	var wall := INF
	var grip := 1.0
	func confine(p: Vector2) -> Vector2: return Vector2(clampf(p.x, -wall, wall), p.y)
	func altitude(p: Vector2) -> float: return -p.y * grade
	func surface_at(_p: Vector2) -> Vector2: return Vector2(grip, 0.16)


func car(road, id: int = 0, kmh: float = 0.0) -> Sim:
	var sim := Sim.new()
	sim.setup(road, Catalog.spec(id))
	sim.damage_mode = Sim.Damage.OFF
	sim.place(Vector2.ZERO, 0.0)
	push(sim, kmh)
	return sim


func push(sim: Sim, kmh: float) -> void:
	sim.velocity = sim.forward() * kmh / 3.6
	sim.speed = kmh
	# Start in a sensible gear instead of above the redline in first.
	for gear in range(1, sim._ratios.size() + 1):
		sim.gear = gear
		if sim.spec.gear_speed(gear) * 0.8 > kmh / 3.6: break


func hold(sim: Sim, seconds: float, controls: Dictionary, dt: float = DT) -> void:
	for i in roundi(seconds / dt): sim.advance(dt, controls)


func healthy(sim: Sim) -> bool:
	return sim.pos.is_finite() and sim.velocity.is_finite() and is_finite(sim.yaw) and is_finite(sim.yaw_rate) and is_finite(sim.rpm) \
		and sim.velocity.length() < 130.0 and absf(sim.roll) < 0.4 and absf(sim.pitch) < 0.4


func run(t) -> void:
	_steps(t)
	_replay(t)
	_figures(t)
	_hills(t)
	_weather(t)
	_drift(t)
	_walls(t)
	_contacts(t)
	_aids(t)
	_gearbox(t)
	_nitro(t)
	_tires(t)
	_fuel(t)


## A drive with every kind of input. Changes fall on 1/6 s, common to all rates.
func script_at(time: float) -> Dictionary:
	var beat := int(time * 6.0 + 0.0001)
	return {"gas": 1.0 if beat % 17 < 12 else 0.0, "brake": 0.8 if beat % 17 == 13 else 0.0,
		"steer": sin(beat * 0.7) * 0.8, "handbrake": beat % 29 in [20, 21], "boost": beat % 23 < 5, "wet": 0.4}


func _steps(t) -> void:
	var ends := []
	for rate: int in [30, 60, 144]:
		var sim := car(t.roads)
		sim.damage_mode = Sim.Damage.FULL
		sim.fuel_on = true
		sim.place(Vector2(-476.5, 265), 0.0)
		for i in 20 * rate: sim.advance(1.0 / rate, script_at(float(i) / rate))
		var state := sim.snapshot()
		state.erase("_carry") # time not simulated yet, always below one slice
		ends.append(state)
	for i in [1, 2]:
		var same: bool = ends[0].keys().all(func(key): return ends[0][key] == ends[i][key])
		t._check(same, "20 s of driving is identical at 30 and %d updates per second" % [60, 144][i - 1])
	t._check(ends[0].pos.distance_to(Vector2(-476.5, 265)) > 60.0, "the scripted drive goes somewhere")
	var stalled := car(Flat.new())
	stalled.advance(5.0, {"gas": 1.0})
	t._check(stalled.pos.length() < 1.0, "a long pause does not launch the car")


func _replay(t) -> void:
	var sim := car(t.roads)
	sim.damage_mode = Sim.Damage.FULL
	sim.fuel_on = true
	sim.place(Vector2(-476.5, 265), 0.0)
	for i in 240: sim.advance(DT, script_at(i * DT))
	var saved := sim.snapshot()
	var first := []
	for i in 300:
		sim.advance(DT, script_at(4.0 + i * DT))
		if i % 60 == 59: first.append(sim.snapshot())
	var other := car(t.roads)
	other.damage_mode = Sim.Damage.FULL
	other.fuel_on = true
	other.restore(saved)
	var second := []
	for i in 300:
		other.advance(DT, script_at(4.0 + i * DT))
		if i % 60 == 59: second.append(other.snapshot())
	t._check(first == second, "a restored snapshot replays exactly")
	saved.tires[0] = 0.5
	t._check(sim.tires[0] != 0.5 or first[-1].tires[0] == 0.5, "snapshots do not share arrays")


func _figures(t) -> void:
	for id in 5:
		var spec = Catalog.spec(id)
		var r := Ratings.rating(id)
		var design: float = Catalog.DATA[id].top
		var text := "%s: %.0f km/h, 100 in %.1f s, stops in %.0f m, %.2f g" % [spec.title, r.top, r.to_100, r.braking, r.lateral_g]
		t._check(absf(r.top - design) < design * 0.06, "top speed " + text)
		t._check(r.to_100 > 1.8 and r.to_100 < 6.5 and r.to_60 < r.to_100, "acceleration " + text)
		t._check(r.braking > 12.0 and r.braking < 45.0, "braking " + text)
		t._check(r.lateral_g > 1.0 and r.lateral_g < 3.2, "cornering " + text)
	var tuned := Ratings.rating(0, {"engine": 3, "tires": 3, "brakes": 3})
	var stock := Ratings.rating(0)
	t._check(tuned.top > stock.top and tuned.to_100 < stock.to_100 and tuned.lateral_g > stock.lateral_g and tuned.braking < stock.braking, "upgrades can be measured")


func _hills(t) -> void:
	var speeds := []
	for grade: float in [0.12, 0.0, -0.12]:
		var road := Flat.new()
		road.grade = grade
		var sim := car(road, 0, 60.0)
		hold(sim, 6.0, {"gas": 1.0})
		speeds.append(sim.speed)
	t._check(speeds[0] < speeds[1] - 8.0 and speeds[2] > speeds[1] + 8.0, "hills slow and help: %.0f, %.0f, %.0f km/h" % speeds)
	var hill := Flat.new()
	hill.grade = -0.15
	var rolling := car(hill, 0, 10.0)
	hold(rolling, 5.0, {})
	t._check(rolling.speed > 12.0, "gravity pulls a rolling car downhill")
	hill.grade = 0.15
	var parked := car(hill)
	hold(parked, 5.0, {})
	t._check(parked.pos.length() < 0.3, "a car left on a hill stays there")


func _stop_from(sim: Sim, controls: Dictionary) -> float:
	for i in 900:
		sim.advance(DT, controls)
		if sim.speed < 3.0: break
	return sim.pos.length()


func _weather(t) -> void:
	var road := Flat.new()
	var dry := _stop_from(car(road, 0, 140.0), {"brake": 1.0})
	var wet := _stop_from(car(road, 0, 140.0), {"brake": 1.0, "wet": 1.0})
	t._check(wet > dry * 1.05, "rain lengthens braking: %.0f m to %.0f m" % [dry, wet])
	var turned := []
	for rain: float in [0.0, 1.0]:
		var sim := car(road, 0, 110.0)
		hold(sim, 1.2, {"gas": 0.5, "steer": 1.0, "wet": rain})
		turned.append(absf(sim.yaw))
	t._check(turned[1] < turned[0] * 0.95, "rain widens corners")
	road.grip = 0.6
	var loose := _stop_from(car(road, 0, 140.0), {"brake": 1.0})
	t._check(loose > dry * 1.2, "a loose surface lengthens braking: %.0f m" % loose)


func _drift(t) -> void:
	var road := Flat.new()
	for id in 5:
		var sim := car(road, id, 95.0)
		hold(sim, 0.45, {"gas": 0.6, "steer": 1.0, "handbrake": true})
		var peak := 0.0
		for i in 60:
			sim.advance(DT, {"gas": 1.0, "steer": 0.6})
			peak = maxf(peak, sim.drift)
		var angle := absf(sim.forward().angle_to(sim.velocity))
		t._check(peak > 0.35 and angle < 1.4, "%s drifts on the handbrake without spinning: %.2f" % [Catalog.spec(id).title, peak])
		hold(sim, 2.5, {"gas": 0.3})
		t._check(sim.drift < 0.1 and absf(sim.yaw_rate) < 0.15 and sim.speed > 30.0, "%s recovers from the slide" % Catalog.spec(id).title)


func _walls(t) -> void:
	for id in 5:
		for degrees: float in [15.0, 45.0, 90.0]:
			var road := Flat.new()
			road.wall = 6.0
			var sim := car(road, id)
			sim.damage_mode = Sim.Damage.FULL
			sim.yaw = -deg_to_rad(degrees)
			push(sim, 300.0)
			var before := sim.velocity.length()
			var farthest := 0.0
			var ok := true
			for i in 90:
				sim.advance(DT, {"gas": 1.0})
				farthest = maxf(farthest, absf(sim.pos.x))
				ok = ok and healthy(sim) and sim.velocity.length() <= before + 17.0 * DT
				before = sim.velocity.length()
			t._check(ok and farthest <= 6.01, "%s meets a wall at 300 km/h and %d degrees" % [Catalog.spec(id).title, degrees])
			t._check(sim.damage > 0.0 and sim.damage <= 1.0, "the blow leaves a mark")


func _contacts(t) -> void:
	var road := Flat.new()
	# Head-on at 500 km/h combined; the update moves over 2 m per call.
	for rate: float in [30.0, 60.0]:
		var a := car(road, 0)
		var b := car(road, 2)
		a.place(Vector2(0.3, 40), 0.0)
		b.place(Vector2(-0.3, -40), PI)
		push(a, 250.0)
		push(b, 250.0)
		var closest := INF
		var ok := true
		for i in int(rate * 2.0):
			a.advance(1.0 / rate, {})
			b.advance(1.0 / rate, {})
			var momentum := a.velocity * a._mass + b.velocity * b._mass
			var energy := a.velocity.length_squared() * a._mass + b.velocity.length_squared() * b._mass
			if a.collide(b) > 0.0:
				ok = ok and momentum.distance_to(a.velocity * a._mass + b.velocity * b._mass) < 1.0
				ok = ok and a.velocity.length_squared() * a._mass + b.velocity.length_squared() * b._mass <= energy + 1.0
			if absf(a.pos.x - b.pos.x) < 1.9: closest = minf(closest, a.pos.y - b.pos.y)
		t._check(ok and healthy(a) and healthy(b), "a head-on crash keeps momentum and loses energy at %d Hz" % rate)
		t._check(closest > 0.0 and a.overlap(b.pos, b.forward()).length() < 0.05, "cars never pass through each other at %d Hz" % rate)
	var hitter := car(road, 2)
	var target := car(road, 0)
	hitter.place(Vector2(0, 30), 0.0)
	push(hitter, 90.0)
	for i in 120:
		hitter.advance(DT, {})
		target.advance(DT, {})
		if hitter.collide(target) > 0.0: break
	t._check(target.velocity.y < -11.0 and hitter.velocity.y < target.velocity.y + 25.0 and hitter.speed < 60.0, "a rear shunt passes speed to the struck car")
	var side := car(road, 0)
	side.place(Vector2.ZERO, PI / 2.0)
	var ram := car(road, 2)
	ram.place(Vector2(-1.4, 20), 0.0)
	push(ram, 80.0)
	var twist := 0.0
	for i in 60:
		ram.advance(DT, {})
		side.advance(DT, {})
		ram.collide(side)
		twist = maxf(twist, absf(side.yaw_rate))
	t._check(twist > 0.1 and healthy(side), "an off-centre hit turns the struck car")


func _aids(t) -> void:
	var road := Flat.new()
	var with_abs := _stop_from(car(road, 0, 150.0), {"brake": 1.0, "wet": 1.0})
	var locked := car(road, 0, 150.0)
	locked.abs_on = false
	var without := _stop_from(locked, {"brake": 1.0, "wet": 1.0})
	t._check(without > with_abs * 1.04, "locked wheels need more road: %.0f m against %.0f m" % [without, with_abs])
	var turned := []
	for on: bool in [true, false]:
		var sim := car(road, 0, 130.0)
		sim.abs_on = on
		hold(sim, 0.8, {"brake": 1.0, "steer": 1.0, "wet": 1.0})
		turned.append(absf(sim.yaw))
	t._check(turned[1] < turned[0] * 0.8, "locked front wheels do not steer")
	var spins := []
	var pace := []
	for on: bool in [true, false]:
		var sim := car(road, 2)
		sim.traction_control = on
		var spin := 0.0
		for i in 90:
			sim.advance(DT, {"gas": 1.0, "wet": 1.0})
			spin = maxf(spin, sim.wheelspin)
		spins.append(spin)
		pace.append(sim.speed)
	t._check(spins[1] > spins[0] * 1.5 and pace[0] > pace[1], "traction control limits wheelspin: %.2f against %.2f" % spins)
	var loose := []
	for on: bool in [true, false]:
		var sim := car(road, 2, 120.0)
		sim.stability_control = on
		sim.steering_assist = on
		var most := 0.0
		for i in 120:
			sim.advance(DT, {"gas": 1.0, "steer": 1.0 if i < 50 else -1.0, "wet": 1.0})
			most = maxf(most, absf(sim.forward().angle_to(sim.velocity)))
		loose.append(most)
		t._check(healthy(sim), "stable numbers with aids " + str(on))
	t._check(loose[1] > loose[0], "stability control keeps the tail in: %.2f against %.2f rad" % loose)


func _gearbox(t) -> void:
	var road := Flat.new()
	var auto := car(road)
	var gears := {}
	for i in 60 * 12:
		auto.advance(DT, {"gas": 1.0})
		gears[auto.gear] = true
	t._check(gears.size() >= 5, "the automatic uses its gears")
	_stop_from(auto, {"brake": 1.0})
	t._check(auto.gear in [1, -1], "and comes back down when stopping")
	var manual := car(road)
	manual.gearbox = Sim.Gearbox.MANUAL
	hold(manual, 8.0, {"gas": 1.0})
	t._check(manual.gear == 1 and manual.limiter and manual.speed < manual.spec.gear_speed(1) * 3.6 * 1.06, "the limiter holds a manual in first")
	manual.advance(DT, {"gas": 1.0, "shift": 1})
	t._check(manual.gear == 2 and manual._engine(0.0001, 10.0, 1.0, 0.0) == 0.0, "changing up interrupts the drive")
	hold(manual, 6.0, {"gas": 1.0})
	for i in 4:
		manual.advance(DT, {"gas": 1.0, "shift": 1})
		hold(manual, 3.0, {"gas": 1.0})
	t._check(manual.gear == 6 and manual.speed > 180.0, "a manual reaches high speed: %.0f km/h" % manual.speed)
	for i in 5: manual.advance(DT, {"shift": -1})
	t._check(manual.gear > 1, "a change that would destroy the engine is refused")
	var coasting := []
	for gear in [2, 0]:
		var sim := car(road, 0, 80.0)
		sim.gearbox = Sim.Gearbox.MANUAL
		sim.gear = gear
		hold(sim, 2.0, {})
		coasting.append(sim.speed)
	t._check(coasting[0] < coasting[1] - 6.0, "engine braking in gear: %.0f against %.0f km/h" % coasting)
	var clutch := car(road)
	clutch.gearbox = Sim.Gearbox.CLUTCH
	hold(clutch, 2.0, {"gas": 1.0})
	clutch.advance(DT, {"shift": 1})
	t._check(clutch.gear == 1, "the lever is locked without the clutch")
	clutch.advance(DT, {"clutch": 1.0})
	clutch.advance(DT, {"clutch": 1.0, "shift": 1})
	t._check(clutch.gear == 2, "and moves with it")
	hold(clutch, 0.3, {"clutch": 1.0, "gas": 1.0})
	var speed := clutch.speed
	hold(clutch, 0.7, {"clutch": 1.0, "gas": 1.0})
	t._check(clutch.speed <= speed and clutch.rpm > clutch.spec.redline * 0.8, "a pressed clutch frees the engine")
	var back := car(road)
	hold(back, 3.0, {"brake": 1.0})
	t._check(back.gear == -1 and back.speed > 15.0 and back.speed < 45.0 and back.pos.y > 0.0, "reverse is slow and backwards")


func _nitro(t) -> void:
	var road := Flat.new()
	var sim := car(road)
	var boost := {"gas": 1.0, "boost": true}
	var sustained := true
	for i in 60 * 12:
		sim.advance(DT, boost)
		sustained = sustained and sim.boosting and sim.nitro == 1.0
	t._check(sustained, "holding boost for 12 seconds never drains or interrupts nitro")

	# Compare one tick from the same speed, including a depleted snapshot from an older run.
	var saved := sim.snapshot()
	sim.advance(Sim.STEP, {"gas": 1.0})
	var speed := sim.speed
	t._check(not sim.boosting and sim.nitro == 1.0, "releasing boost stops it immediately")
	saved.nitro = 0.0
	saved._empty = true
	saved._refill_wait = 1.0
	for stage in 4:
		sim.setup(road, Catalog.spec(0), {"nitro": stage})
		sim.restore(saved)
		var restored := sim.snapshot()
		t._check(restored.nitro == 1.0 and not restored._empty and restored._refill_wait == 0.0, "old snapshots restore with full nitro")
		sim.advance(Sim.STEP, boost)
		t._check(sim.boosting and sim.speed > speed, "nitro stage %d adds more acceleration" % stage)
		speed = sim.speed

	for blocked: Dictionary in [{"boost": true, "gas": 0.1}, {"boost": true, "gas": 1.0, "brake": 0.05}, {"boost": true, "gas": 1.0, "handbrake": true}]:
		sim.advance(Sim.STEP, blocked)
		t._check(not sim.boosting, "pedals block boost: %s" % blocked)
		sim.advance(Sim.STEP, boost)
		t._check(sim.boosting, "held boost resumes as soon as the pedals allow it")
	sim.place(Vector2.ZERO, 0.0)
	sim.gearbox = Sim.Gearbox.MANUAL
	for gear in [0, -1]:
		sim.gear = gear
		sim.advance(Sim.STEP, boost)
		t._check(not sim.boosting, "boost is unavailable in gear %d" % gear)


func _tires(t) -> void:
	var road := Flat.new()
	var good := car(road, 0, 120.0)
	hold(good, 3.0, {"gas": 1.0, "steer": 0.0})
	var flat := car(road, 0, 120.0)
	flat.damage_mode = Sim.Damage.FULL
	flat.puncture(0)
	hold(flat, 3.0, {"gas": 1.0, "steer": 0.0})
	t._check(flat.pos.x < good.pos.x - 0.2 and flat.speed < good.speed, "a flat front left tyre pulls to the left and drags")
	hold(flat, 5.0, {"gas": 1.0, "steer": 0.15})
	t._check(healthy(flat) and flat.speed > 60.0, "a flat can still be driven home")
	flat.repair()
	t._check(flat.tires == PackedFloat32Array([1, 1, 1, 1]), "repair fits new tyres")
	var arcade := car(road)
	arcade.damage_mode = Sim.Damage.ARCADE
	arcade.puncture(0)
	t._check(arcade.tires[0] == 1.0, "punctures belong to full damage only")
	arcade.impact(Vector2(0, 1), 25.0)
	var hurt := arcade.damage
	hold(arcade, 12.0, {})
	t._check(hurt > 0.0 and arcade.damage < hurt, "arcade damage heals while driving")


func _fuel(t) -> void:
	var road := Flat.new()
	var used := []
	for gas: float in [0.3, 1.0]:
		var sim := car(road, 0)
		sim.fuel_on = true
		hold(sim, 20.0, {"gas": gas})
		used.append((1.0 - sim.fuel) * sim.spec.tank)
	t._check(used[1] > used[0] * 1.8 and used[0] > 0.0 and used[1] < 5.0, "hard driving burns more: %.2f against %.2f litres" % used)
	var dry := car(road)
	dry.fuel_on = true
	dry.fuel = 0.0
	hold(dry, 20.0, {"gas": 1.0})
	t._check(dry.speed > 15.0 and dry.speed < 60.0, "an empty tank still creeps to a station: %.0f km/h" % dry.speed)
