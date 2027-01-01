extends RefCounted
## Damage you can see, wear and fuel that are remembered, stations and repairs.

const DamageMesh = preload("res://vehicles/damage_mesh.gd")
const Stops = preload("res://vehicles/service_stops.gd")
const Cars = preload("res://cars.gd")
const Catalog = preload("res://vehicles/catalog.gd")
const Sim = preload("res://vehicles/vehicle_sim.gd")
const DT := 1.0 / 60.0


func run(t) -> void:
	_meshes(t)
	await _game(t)


func _meshes(t) -> void:
	for id in Catalog.size():
		var spec = Catalog.spec(id)
		var car = Cars.build(spec.model, Color.RED, 0, false, true)
		var clean: Mesh = car.shell.mesh
		var box := clean.get_aabb()
		var last := 0.0
		for level in [1, 2, 3]:
			var job := DamageMesh.new()
			job.begin(clean, PackedInt32Array([level, level, level, level]), spec.half_length, spec.half_width)
			var mesh := job.finish()
			var points: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
			var before: PackedVector3Array = clean.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
			var worst := 0.0
			var sound := mesh.get_surface_count() == clean.get_surface_count()
			for i in before.size():
				var d := points[i].distance_to(before[i])
				worst = maxf(worst, d)
				sound = sound and points[i].is_finite()
			t._check(sound and worst > last and worst < 0.5, "%s damage stage %d bends panels by %.2f m" % [spec.title, level, worst])
			t._check(box.grow(0.12).encloses(mesh.get_aabb()), "%s keeps its size at stage %d" % [spec.title, level])
			last = worst
		var lamps := func(mesh: Mesh) -> int:
			var count := 0
			for tag in mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV]: count += int(roundi(tag.x) in [4, 6])
			return count
		var one := DamageMesh.new()
		one.begin(clean, PackedInt32Array([2, 0, 0, 0]), spec.half_length, spec.half_width)
		var all := DamageMesh.new()
		all.begin(clean, PackedInt32Array([3, 3, 0, 0]), spec.half_length, spec.half_width)
		var counts := [lamps.call(clean), lamps.call(one.finish()), lamps.call(all.finish())]
		t._check(counts[0] > counts[1] and counts[1] > counts[2], "%s loses lamps one side at a time %s" % [spec.title, counts])
		car.free()


func press(game, action: String) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	game._input(event)


func stand(game, place: Dictionary) -> void:
	game.player.teleport(place.road + place.side * 9.0, 0.0)
	game.traffic.set_density(0.0)


func steps(game, count: int) -> void:
	for i in count:
		if game.game_state != "drive": return
		game._physics_process(DT)


func _parked(t, game) -> void:
	var module = game.module("condition")
	var profile = game.profile
	var fuel: float = profile.cars[0].fuel
	profile.credits = 0
	profile.cars[0].wear = {"zones": [0, 0, 0.4, 0]}
	t._check(module.needs_repair(0) and module.repair_owned(0), "a saved dent alone can be repaired without credits")
	t._check(not module.needs_repair(0) and not module.repair_owned(0) and profile.cars[0].fuel == fuel, "a parked repair leaves the tank alone and only runs once")
	profile.cars[0].wear = {"tires": [1, 1, 1, 0]}
	t._check(module.repair_owned(0) and profile.credits == 0, "a saved puncture alone can be repaired")
	var again = load("res://profile.gd").new()
	again.restore()
	t._check(again.cars[0].wear.is_empty(), "the parked repair survives a reload")
	t._check(not module.needs_repair(-1) and not module.repair_owned(profile.cars.size()), "invalid car ids are ignored")


func _moving(t, game) -> void:
	var module = game.module("condition")
	var sim = game.player.sim
	sim.velocity = sim.forward() * 22.0
	sim.speed = sim.velocity.length() * 3.6
	sim.gear = 3
	sim.boosting = true
	sim.gas_input = 0.8
	sim.fuel = 0.37
	sim.engine_temp = 126.0
	sim.zones[1] = 0.0
	for i in 40: module.frame(DT)
	t._check(module._smoke.emitting and game.body.shell.mesh != module._clean, "the damaged car is smoking and dented")
	sim.zones[1] = 1.0
	module.frame(DT)
	t._check(module._job != null, "a second dent is still being built")
	var before: Dictionary = sim.snapshot()
	game.profile.credits = 0
	press(game, "repair")
	t._check(game.game_state == "drive" and game.profile.credits == 0, "instant repair works at speed without credits")
	for key in ["pos", "velocity", "yaw", "speed", "gear", "rpm", "boosting", "gas_input", "fuel"]:
		t._check(sim.get(key) == before[key], "repair preserves %s" % key)
	t._check(sim.engine_temp == 70.0 and sim.engine_wear == 0.0 and sim.damage == 0.0 and sim.zones.count(0.0) == 4 and sim.tires.count(1.0) == 4, "one press clears all wear and heat")
	t._check(module._job == null and module.stages.count(0) == 4 and game.body.shell.mesh == module._clean, "the clean shell returns immediately")
	t._check(not module._smoke.emitting and is_equal_approx(game.body.wheels[1].position.y, game.body.wheels[0].position.y), "smoke and the flat tyre disappear immediately")
	t._check(game.body.shell.rotation.is_equal_approx(Vector3(sim.pitch, 0.0, sim.roll)), "the repaired car sits on its suspension again")
	for i in 40: module.frame(DT)
	t._check(game.body.shell.mesh == module._clean, "unfinished dents cannot reappear after repair")
	game.profile._settle() # written on another thread
	var again = load("res://profile.gd").new()
	again.restore()
	var restored := Sim.new()
	module._load_wear(restored, again.cars[0].wear)
	t._check(not module._damaged(restored) and is_equal_approx(again.cars[0].fuel, sim.fuel), "the moving repair and remaining fuel survive a reload")


func _game(t) -> void:
	var game = await t.launch()
	if not game: return
	var module = game.module("condition")
	var profile = game.profile
	for place in Stops.PLACES:
		var out: float = place.get("kerb", 14.0) - 5.0 # in the lane at the kerb
		var lane: Vector2 = place.road + place.side * out
		t._check(game.roads.closest(place.road).distance_to(place.road) < 0.1 and game.roads.confine(lane).distance_to(lane) < 0.1, "%s is beside a lane" % place.title)
		t._check(Stops.at(lane) == place and Stops.at(place.road - place.side * out).is_empty(), "%s serves its own side only" % place.title)

	# Defaults: arcade damage, no fuel. Nothing sticks to the car.
	game.start_mode("free")
	game.player.impact(Vector2(0, 1), 30.0)
	for i in 30: module.frame(DT)
	t._check(module.stages[0] > 0 and game.body.shell.mesh != module._clean, "a crash leaves a visible dent")
	game._save()
	t._check(profile.cars[0].wear.is_empty() and profile.cars[0].fuel == 1.0, "arcade damage is not remembered")
	press(game, "repair")
	t._check(game.player.damage == 0.0 and game.body.shell.mesh == module._clean, "instant repair clears arcade dents too")
	stand(game, Stops.PLACES[0])
	steps(game, 3)
	t._check(module.prompt() == "", "no fuel prompt while fuel use is off")
	game.start_mode("free")
	for i in 30: module.frame(DT)
	t._check(module.stages.count(0) == 4 and game.body.shell.mesh == module._clean, "a new start has a clean car")

	# Fuel.
	game.back_to_menu()
	game.change_setting("fuel", 1)
	profile.cars[0].fuel = 0.5
	game.start_mode("free")
	t._check(is_equal_approx(game.player.sim.fuel, 0.5), "the tank is as it was left")
	stand(game, Stops.PLACES[0])
	for credits in [10000, 0]:
		profile.credits = credits
		game.player.sim.fuel = 0.5
		steps(game, 2)
		t._check(module.prompt().contains("Refuel") and module.prompt().contains("Free"), "a station offers free fuel: " + module.prompt())
		press(game, "interact")
		steps(game, 60 * 6)
		t._check(game.player.sim.fuel > 0.99 and profile.credits == credits and not module.pumping, "a full tank is free at %d credits" % credits)
	game.player.sim.fuel = 0.1
	steps(game, 1)
	var state := {}
	module.hud(state)
	t._check(state.low_fuel and game.message.contains("Low fuel"), "low fuel is announced")
	game.player.teleport(Vector2(-160, 80), 0.0)
	for credits in [10000, 0]:
		profile.credits = credits
		game.player.sim.fuel = 0.0
		steps(game, 2)
		t._check(module.prompt().contains("Roadside") and module.prompt().contains("Free"), "a stranded driver is offered free help")
		press(game, "interact")
		t._check(game.player.sim.fuel >= 0.25 and profile.credits == credits, "roadside help is free at %d credits" % credits)
	game.pause_drive()
	t._check(is_equal_approx(profile.cars[0].fuel, snappedf(game.player.sim.fuel, 0.0001)), "fuel is saved with the car")
	game.back_to_menu()
	profile.cars[0].fuel = 0.02
	game.start_mode("drag")
	t._check(game.player.sim.fuel >= 0.35, "an event never starts on an empty tank")
	game.player.damage = 0.5
	var countdown: float = game.countdown
	press(game, "repair")
	t._check(game.game_state == "countdown" and game.countdown == countdown and game.player.damage == 0.0, "repair works without interrupting an event countdown")
	game.back_to_menu()
	_parked(t, game)

	# Full damage: remembered, limited to the car that has it, and repairable.
	game.change_setting("damage", 1)
	game.start_mode("free")
	game.traffic.set_density(0.0)
	var sim = game.player.sim
	for i in 4:
		sim.impact(Vector2(0, 1), 30.0)
		steps(game, 25)
	sim.tires[0] = 1.0
	sim.puncture(1)
	sim.engine_wear = 0.7
	steps(game, 1)
	t._check(module.smoke_level(sim) >= 1 and sim.tires[1] == 0.0, "full damage reaches engine and tyres")
	state.clear()
	module.hud(state)
	t._check(state.tires[1] == 0.0 and state.engine_temp >= 0.0, "the instruments know")
	for i in 40: module.frame(DT)
	t._check(game.body.wheels[1].position.y < game.body.wheels[0].position.y, "the flat tyre sits lower")
	game.pause_drive()
	t._check(profile.cars[0].wear.get("engine", 0.0) > 0.6, "wear is written to the profile")
	t._check(not module.action("repair") and module.needs_repair(0), "the driving shortcut is inactive while paused")
	var again = load("res://profile.gd").new()
	again.restore()
	t._check(again.cars[0].wear.get("tires", []).size() == 4 and again.cars[0].wear.tires[1] == 0.0, "wear survives a save")
	game.back_to_menu()
	game.garage_id = 0
	game.start_mode("free")
	t._check(is_equal_approx(game.player.sim.engine_wear, profile.cars[0].wear.engine) and game.player.sim.tires[1] == 0.0, "the damaged car comes back damaged")
	t._check(profile.cars[1].wear.is_empty(), "other cars are untouched")
	_moving(t, game)
	profile.credits = 10000
	stand(game, Stops.PLACES[5])
	sim.engine_wear = 1.0
	steps(game, 2)
	t._check(module.needs_repair(0) and module.prompt().contains("Repair") and module.prompt().contains("Free"), "a garage offers free repairs: " + module.prompt())
	press(game, "interact")
	t._check(profile.credits == 10000 and not module.needs_repair(0) and sim.engine_wear == 0.0, "the garage makes a full repair for free")

	# Heat: a broken engine boils under load and recovers when treated gently.
	sim = game.player.sim
	sim.repair()
	sim.engine_wear = 0.95
	sim.zones[0] = 1.0
	sim.rpm = 7500.0
	for i in 60 * 60: sim._engine(DT, 45.0, 1.0, 0.0)
	var hot: float = sim.engine_temp
	for i in 60 * 60: sim._engine(DT, 20.0, 0.0, 0.0)
	t._check(hot > 118.0 and sim.engine_temp < hot, "a damaged engine overheats: %.0f to %.0f" % [hot, sim.engine_temp])
	profile.cars[0].wear = {"engine": "bad", "zones": [1, 2], "tires": null, "damage": -INF}
	module._load_wear(sim, profile.cars[0].wear)
	profile.cars[0].wear = {}
	t._check(sim.engine_wear == 0.0 and sim.damage == 0.0, "damaged save data is ignored")
	game.change_setting("damage", -2)
	t._check(game.player.sim.damage_mode == Sim.Damage.OFF and module.smoke_level(sim) == 0, "damage off shows nothing")
	await t.close(game)
