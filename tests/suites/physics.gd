extends RefCounted
## Behaviour of vehicles/vehicle_sim.gd: repeatable, stable and believable.

const Sim = preload("res://vehicles/vehicle_sim.gd")
const Catalog = preload("res://vehicles/catalog.gd")
const Ratings = preload("res://vehicles/performance.gd")
const Rig = preload("res://tests/handling_rig.gd")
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
	_any_rate(t)
	_old_snapshot(t)
	_pedals(t)
	_parking(t)
	_slopes(t)
	_surfaces(t)
	_brakes(t)
	_drivetrains(t)
	_characters(t)
	_lane_change(t)
	_slides(t)
	_automatic(t)
	_recovery(t)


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
	for i in manual._ratios.size() - 2:
		manual.advance(DT, {"gas": 1.0, "shift": 1})
		hold(manual, 3.0, {"gas": 1.0})
	t._check(manual.gear == 8 and manual.speed > 200.0, "a manual reaches high speed: %.0f km/h" % manual.speed)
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


# --- Handling, measured with tests/handling_rig.gd on every car -------------------

## Every drivetrain, with and without aids, on tarmac, in the rain, on dirt and on a hill.
func _any_rate(t) -> void:
	for id: int in [2, 1, 5]:
		for plan: Dictionary in [{}, {"aids": false, "ground": Rig.DIRT, "grade": 0.08}]:
			var ends := []
			for rate: int in [30, 60, 144]:
				var sim := Rig.car(id, 0.0, plan)
				for i in 18 * rate:
					var time := float(i) / rate
					var beat := int(time * 6.0 + 0.0001)
					# Includes stopping, backing up and setting off again.
					var controls := script_at(time) if time < 12.0 else {"brake": 1.0 if time < 16.0 else 0.0, "gas": 1.0 if time >= 16.5 else 0.0, "steer": 0.5 if beat % 5 < 3 else -0.5}
					sim.advance(1.0 / rate, controls)
				var state := sim.snapshot()
				state.erase("_carry")
				ends.append(state)
			t._check(ends[0] == ends[1] and ends[0] == ends[2], "%s drives the same at 30, 60 and 144 updates a second, %s" % [Catalog.spec(id).title, plan])


## tests/fixtures/sim_snapshot_v1.txt was written by version 2.1, in the middle of braking.
func _old_snapshot(t) -> void:
	var old: Dictionary = str_to_var(FileAccess.get_file_as_string("res://tests/fixtures/sim_snapshot_v1.txt"))
	t._check(Sim.STATE.slice(0, old.size()).all(func(key): return old.has(key)) and Sim.STATE.slice(old.size()) == ["brake_input", "_eager"], "new snapshot entries follow those of older versions")
	var ends := []
	for before: float in [0.0, 1.0]: # whatever the car did before must not leak in
		var sim := Rig.car(1)
		hold(sim, 1.0, {"gas": before})
		sim.restore(old)
		t._check(sim.brake_input == 1.0 and sim.pos == old.pos and sim.tires == old.tires, "an old snapshot restores with the brakes on")
		hold(sim, 2.0, {"brake": 1.0})
		ends.append(sim.snapshot())
		t._check(healthy(sim) and sim.speed < 1.0, "and drives on")
	t._check(ends[0] == ends[1], "an old snapshot always continues the same way")
	# In the middle of everything new: pedals on their way, aids off, a remembered pace.
	var sim := Rig.car(5, 70.0, {"aids": false})
	hold(sim, 0.5, {"gas": 1.0, "steer": 0.5}, Sim.STEP)
	hold(sim, 0.05, {"brake": 1.0, "steer": 0.5}, Sim.STEP)
	t._check(sim.brake_input > 0.1 and sim.brake_input < 1.0 and sim._eager > 0.5, "the state holds pedals in between")
	var other := Rig.car(5, 0.0, {"aids": false})
	other.restore(sim.snapshot())
	for car in [sim, other]: hold(car, 2.0, {"gas": 0.7, "steer": -0.3}, Sim.STEP)
	t._check(sim.snapshot() == other.snapshot(), "a snapshot holds the complete new state")


func _pedals(t) -> void:
	for id in Catalog.size():
		var title: String = Catalog.spec(id).title
		var sim := Rig.car(id, 100.0)
		sim.advance(Sim.STEP, {"brake": 1.0})
		var first := -sim.longitudinal_g
		hold(sim, 0.15, {"brake": 1.0}, Sim.STEP)
		t._check(first < 0.7 and -sim.longitudinal_g > 1.2, "%s builds up its brakes: %.2f g at once, %.2f g after 0.15 s" % [title, first, -sim.longitudinal_g])
		sim.advance(Sim.STEP, {})
		hold(sim, 0.1, {}, Sim.STEP)
		t._check(-sim.longitudinal_g < 0.45, title + " lets go of them quickly")


func _parking(t) -> void:
	for id in Catalog.size():
		var title: String = Catalog.spec(id).title
		var forward := Rig.tap(id, "gas")
		var back := Rig.tap(id, "brake")
		t._check(forward > 0.8 and forward < 8.5 and back > 0.8 and back < 6.0, "%s creeps on short taps: %.1f km/h, %.1f km/h back" % [title, forward, back])
		var across := Rig.circle(id)
		t._check(across > 6.0 and across < 11.5, "%s turns round in %.1f m" % [title, across])
		var gears := Rig.reverse(id)
		t._check(gears.held > 0.6 and gears.held < 1.2, "%s does not back up by accident: %.2f s at rest first" % [title, gears.held])
		t._check(gears.fresh < 0.35, "%s backs up at once when asked: %.2f s" % [title, gears.fresh])
	# Into a bay: 13 m back and 2.6 m across, then stop in it, straight.
	for id: int in [0, 5, 10]:
		var sim := Rig.car(id)
		var time := 0.0
		while time < 12.0 and (sim.pos.y < 13.0 or sim.speed > 0.5):
			var wanted := clampf((2.6 - sim.pos.x) * 0.25, -0.5, 0.5)
			var controls := {"steer": clampf((wanted - sim.yaw) * 4.0, -1.0, 1.0)}
			if sim.pos.y > 13.0: controls.gas = 1.0 if Rig.along(sim) < -0.3 else 0.0
			elif sim.speed < 9.0: controls.brake = 0.5
			sim.advance(DT, controls)
			time += DT
		t._check(time < 12.0 and absf(sim.pos.x - 2.6) < 0.6 and absf(sim.yaw) < 0.12 and sim.pos.y < 14.5,
			"%s backs into a bay in %.1f s, %.2f m off and %.1f degrees askew" % [Catalog.spec(id).title, time, sim.pos.x - 2.6, rad_to_deg(sim.yaw)])


func _slopes(t) -> void:
	for id in Catalog.size():
		var title: String = Catalog.spec(id).title
		var climb := Rig.hill(id, 0.2)
		t._check(climb.rollback < 0.05 and climb.start < 2.6, "%s starts on a 20 %% hill: %.2f s to 30 km/h, %.2f m back" % [title, climb.start, climb.rollback])
		t._check(climb.hold < 0.1, title + " waits on a hill without the brakes")
		t._check(climb.coast < 55.0, "%s holds its speed downhill in gear: %.0f km/h" % [title, climb.coast])
		t._check(Rig.hill(id, 0.3, {"wet": 1.0}).start < 9.0, title + " gets up a steep wet hill")
		# Rolling back down in a forward gear, the brake is a brake.
		var sim := Rig.car(id, 0.0, {"grade": 0.15})
		sim.velocity = sim.forward() * -4.0
		var farthest := 0.0
		for i in 45:
			sim.advance(DT, {"brake": 1.0})
			farthest = maxf(farthest, sim.speed)
		t._check(farthest < 14.6 and sim.speed < 0.1 and sim.pos.y < 1.6, "%s stops rolling back within %.1f m, %.1f km/h" % [title, sim.pos.y, sim.speed])


func _surfaces(t) -> void:
	for id in Catalog.size():
		var title: String = Catalog.spec(id).title
		var stops := [Rig.stop(id), Rig.stop(id, 100.0, {"wet": 1.0}), Rig.stop(id, 100.0, {"ground": Rig.DIRT})]
		t._check(stops[1] > stops[0] * 1.005 and stops[2] > stops[1] * 1.03, "%s stops in %.1f m dry, %.1f m wet, %.1f m on dirt" % ([title] + stops))
		var turns := [Rig.corner(id, 120.0).g, Rig.corner(id, 120.0, {"wet": 1.0}).g, Rig.corner(id, 120.0, {"ground": Rig.DIRT}).g]
		t._check(turns[1] < turns[0] * 0.95 and turns[2] < turns[1], "%s corners at %.2f g dry, %.2f g wet, %.2f g on dirt" % ([title] + turns))
	# An open tread is worth more there than on tarmac.
	var rally := Catalog.index_of("nordvik_skar")
	var track := Catalog.index_of("fennick_splinter")
	var loss := []
	for id: int in [rally, track]: loss.append(1.0 - Rig.corner(id, 80.0, {"ground": Rig.DIRT}).g / Rig.corner(id, 80.0).g)
	t._check(loss[0] < loss[1] - 0.05, "a rally car loses %.0f %% of its grip on dirt, a track car %.0f %%" % [loss[0] * 100.0, loss[1] * 100.0])
	# Cars built for gravel keep more of their grip and answer the wheel more sharply there.
	var kept := {true: [], false: []}
	var late := {true: [], false: []}
	for id in Catalog.size():
		var made: float = Catalog.spec(id).off_road
		if made > 0.0 and made < 1.0: continue
		kept[made == 1.0].append(Rig.corner(id, 80.0, {"ground": Rig.DIRT}).g / Rig.corner(id, 80.0).g)
		late[made == 1.0].append(Rig.corner(id, 80.0, {"ground": Rig.DIRT}).slip - Rig.corner(id, 80.0).slip)
	t._check(kept[true].size() == 3 and kept[true].min() > kept[false].max() + 0.04, "off-road cars keep %.0f %% of their grip on dirt, road cars at most %.0f %%" % [kept[true].min() * 100.0, kept[false].max() * 100.0])
	t._check(late[true].max() < late[false].min(), "and need less slip for it: %.1f against %.1f degrees more than on tarmac" % [late[true].max(), late[false].min()])


func _brakes(t) -> void:
	for id in Catalog.size():
		var title: String = Catalog.spec(id).title
		for wet: float in [0.0, 1.0]:
			var anti := Rig.stop(id, 100.0, {"wet": wet})
			var locked := Rig.stop(id, 100.0, {"wet": wet, "abs_on": false})
			t._check(locked > anti * 1.02, "%s without ABS: %.1f m against %.1f m, wet %d" % [title, locked, anti, wet])
		var squeezed := INF
		for pedal: float in [0.4, 0.5, 0.6, 0.7, 0.8]: squeezed = minf(squeezed, Rig.stop(id, 100.0, {"abs_on": false, "pedal": pedal}))
		t._check(squeezed < Rig.stop(id, 100.0, {"abs_on": false}) * 0.95, "%s rewards a careful foot without ABS: %.1f m" % [title, squeezed])
		var slip := maxf(Rig.trail_brake(id, 1.0), Rig.trail_brake(id, 1.0, {"wet": 1.0}))
		t._check(slip < 28.0, "%s does not spin when braked hard in a corner: %.0f degrees" % [title, slip])


func _drivetrains(t) -> void:
	var front := []
	var rear := []
	var all := []
	for id in Catalog.size():
		var spec = Catalog.spec(id)
		(front if spec.front_drive == 1.0 else (rear if spec.front_drive == 0.0 else all)).append(id)
	var mean := func(ids: Array, value: Callable) -> float: return ids.reduce(func(sum, id): return sum + value.call(id), 0.0) / ids.size()
	var wide := func(id: int) -> float: return Rig.balance(id, 80.0, {"aids": false}).power
	var tail := func(id: int) -> float: return Rig.power_slide(id, {"aids": false})
	var figures := [mean.call(front, wide), mean.call(all, wide), mean.call(rear, wide)]
	t._check(figures[0] < -15.0 and figures[2] > figures[0] + 10.0, "power pushes front drive wide: turning rate %.0f %%, all-wheel %.0f %%, rear %.0f %%" % figures)
	figures = [mean.call(front, tail), mean.call(all, tail), mean.call(rear, tail)]
	t._check(figures[0] < 12.0 and figures[1] < 12.0 and figures[2] > 20.0, "power swings the tail of rear drive only: %.0f, %.0f and %.0f degrees" % figures)
	for id: int in front:
		var lift := Rig.balance(id)
		t._check(lift.lift > 8.0 and lift.lift_slip < 6.0, "%s tucks in when lifting: %.0f %% and %.1f degrees" % [Catalog.spec(id).title, lift.lift, lift.lift_slip])
	# Traction: all-wheel drive hardly notices the rain on a launch.
	var loss := func(id: int) -> float: return Rig.launch(id, {"wet": 1.0}).to_100 / Rig.launch(id).to_100
	figures = [mean.call(front, loss), mean.call(all, loss), mean.call(rear, loss)]
	t._check(figures[1] < figures[0] - 0.02 and figures[1] < figures[2] - 0.1, "0-100 km/h in the rain takes %.2f times as long with front, %.2f with all-wheel, %.2f with rear drive" % figures)
	for id: int in rear:
		var aided := Rig.power_slide(id)
		t._check(aided < 20.0, "%s stays catchable under power with the aids on: %.0f degrees" % [Catalog.spec(id).title, aided])


## Every car has a character of its own, and none of them snaps into a spin.
func _characters(t) -> void:
	var lean := PackedFloat32Array()
	var prompt := PackedFloat32Array()
	var wildest := 0.0
	for id in Catalog.size():
		var sim := Rig.car(id, 100.0)
		for i in 180: Rig.pinned(sim, 100.0, {"steer": 1.0})
		lean.append(absf(sim.roll))
		# Share of the full pull that is there a tenth of a second after the pedal goes down.
		sim = Rig.car(id, 60.0)
		for i in 12: sim.advance(Rig.STEP, {"gas": 1.0})
		prompt.append(sim.gas_input)
		var loose := Rig.car(id, 120.0, {"aids": false})
		for i in 60: loose.advance(Rig.STEP, {"steer": 0.7, "gas": 0.5})
		for i in 240:
			loose.advance(Rig.STEP, {"steer": 0.7, "brake": 0.4})
			if loose.speed > 25.0: wildest = maxf(wildest, Rig.sideslip(loose))
	var van := Catalog.index_of("dobbin_haul")
	var truck := Catalog.index_of("harrow_packhorse")
	var roadster := Catalog.index_of("fennick_splinter")
	t._check(minf(lean[van], lean[truck]) > 1.6 * lean[roadster], "the van and the truck lean further than the roadster: %.1f, %.1f and %.1f degrees" % [rad_to_deg(lean[van]), rad_to_deg(lean[truck]), rad_to_deg(lean[roadster])])
	var electric := Catalog.index_of("lumen_arc")
	var others := Array(prompt)
	others.remove_at(electric)
	t._check(prompt[electric] > others.max() + 0.05, "the electric motor answers before any engine: %.2f and %.2f" % [prompt[electric], others.max()])
	t._check(wildest < 90.0, "braking into a corner without aids slides but does not spin: %.0f degrees" % wildest)


func _lane_change(t) -> void:
	var calm := 0.0
	var wild := 0.0
	for id in Catalog.size():
		var title: String = Catalog.spec(id).title
		for kmh: float in [150.0, 200.0]:
			if Catalog.DATA[id].top < kmh + 10.0: continue
			for wet: float in [0.0, 1.0]:
				var move := Rig.lane_change(id, kmh, {"wet": wet})
				t._check(move.offset > 2.0 and move.slip < 10.0 and move.settle < 0.9 and move.heading < 4.0,
					"%s changes lane at %.0f km/h, wet %d: %.1f m over, %.1f degrees, calm after %.2f s" % [title, kmh, wet, move.offset, move.slip, move.settle])
		calm += Rig.lane_change(id, 150.0).slip / Catalog.size()
		wild += Rig.lane_change(id, 150.0, {"aids": false}).slip / Catalog.size()
	t._check(wild > calm * 1.8, "the same move asks more without aids: %.1f against %.1f degrees" % [wild, calm])
	# Half lock must settle into a corner instead of weaving, aids or not.
	for id in Catalog.size():
		for aids: bool in [true, false]:
			var turn := Rig.response(id, 100.0, {"aids": aids})
			t._check(turn.overshoot < 25.0 and turn.ms < 340.0, "%s answers the wheel in %.0f ms with %.0f %% overshoot, aids %s" % [Catalog.spec(id).title, turn.ms, turn.overshoot, aids])


func _slides(t) -> void:
	for id in Catalog.size():
		var spec = Catalog.spec(id)
		var slide := Rig.drift(id)
		t._check(slide.entry > 15.0 and slide.peak < 50.0 and slide.recovery < 0.8, "%s enters a drift at %.0f, swings to %.0f and straightens in %.2f s" % [spec.title, slide.entry, slide.peak, slide.recovery])
		if spec.front_drive == 0.0: t._check(slide.angle > 24.0 and slide.speed > 65.0, "%s holds a drift on the throttle: %.0f degrees, %.0f km/h" % [spec.title, slide.angle, slide.speed])
		elif spec.front_drive == 1.0: t._check(slide.angle < 16.0, "%s is pulled straight by its front wheels: %.0f degrees" % [spec.title, slide.angle])
		var caught := Rig.catch_slide(id, {"aids": false})
		t._check(caught.peak < 100.0 and caught.time < 2.5, "%s can be caught on opposite lock without aids: %.0f degrees, %.1f s" % [spec.title, caught.peak, caught.time])
		# Aids off is harder, never a trap: with hands still a car straightens by itself,
		# and steers again at once when stamped brakes are let go.
		for kmh: float in [60.0, 120.0, 180.0]:
			for gas: float in [0.0, 1.0]:
				var tug := Rig.tug(id, kmh, 0.6, gas)
				t._check(tug.peak < 75.0 and tug.time < 4.0, "%s straightens after a tug at %d km/h, gas %d: %.0f degrees, %.1f s" % [spec.title, kmh, gas, tug.peak, tug.time])
		var stamp := Rig.stamp(id)
		t._check(stamp.again < 0.15 and stamp.peak < 45.0, "%s steers again %.2f s after stamped brakes: %.0f degrees" % [spec.title, stamp.again, stamp.peak])
	# The wheel sets the angle of a held slide.
	var angles := []
	for steer: float in [-0.5, 0.9]:
		var sim := Rig.car(2, 95.0)
		hold(sim, 0.45, {"gas": 0.6, "steer": 1.0, "handbrake": true}, Sim.STEP)
		hold(sim, 0.9, {"gas": 1.0, "steer": steer}, Sim.STEP)
		angles.append(Rig.sideslip(sim))
	t._check(angles[0] < angles[1] - 6.0, "steering against a slide makes it shallower: %.0f against %.0f degrees" % angles)


func _automatic(t) -> void:
	for id in Catalog.size():
		var title: String = Catalog.spec(id).title
		var changes := Rig.shifts(id)
		t._check(changes <= 6, "%s does not hunt for gears when the throttle is tapped: %d in 10 s" % [title, changes])
		for plan: Dictionary in [{"wet": 1.0, "traction_control": false}, {"ground": Rig.DIRT}]:
			var run := Rig.launch(id, plan)
			t._check(run.to_100 < 12.0, "%s does not get stuck on the limiter with spinning wheels: %.1f s, %s" % [title, run.to_100, plan])
	var relaxed := Rig.car(0, 80.0)
	relaxed.gear = 3
	hold(relaxed, 4.0, {"gas": 0.25})
	t._check(relaxed.gear >= 4, "gentle driving still changes up early: gear %d" % relaxed.gear)


func _recovery(t) -> void:
	for id in Catalog.size():
		var title: String = Catalog.spec(id).title
		var crash := Rig.crash(id)
		t._check(crash.after_20 > 70.0 and crash.after_45 > 50.0, "%s scrapes along a wall and drives on: %.0f and %.0f km/h" % [title, crash.after_20, crash.after_45])
		t._check(crash.away < 4.5, "%s backs off a wall and is away in %.1f s" % [title, crash.away])
		var nudge := Rig.nudge(id)
		t._check(nudge.peak < 15.0 and nudge.time < 0.6 and nudge.speed > 95.0, "%s shrugs off a blow to the tail: %.0f degrees, %.2f s" % [title, nudge.peak, nudge.time])
		var bare := Rig.nudge(id, {"aids": false})
		t._check(bare.peak > nudge.peak * 1.3 and bare.time < 4.0, "%s takes longer without aids: %.0f degrees, %.2f s" % [title, bare.peak, bare.time])
