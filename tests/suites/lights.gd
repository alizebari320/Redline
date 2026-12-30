extends RefCounted
## Stalk controls: signals, beams, reversing lamps, horn, wipers.

const DT := 1.0 / 60.0


func press(game, action: String) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	game._input(event)


func steps(game, count: int) -> void:
	for i in count: game._physics_process(DT)
	game.module("lights").frame(DT)


func run(t) -> void:
	var game = await t.launch()
	if not game: return
	var lights = game.module("lights")
	for id in game.Profile.NAMES.size():
		game._model(id)
		lights.frame(DT)
		var filled: Array = lights._lamps.keys().filter(func(key): return lights._lamps[key].mesh != null)
		t._check(filled.size() == 4, "car %d has working lamps on every corner: %s" % [id, filled])
	game.start_mode("free")
	game.traffic.set_density(0.0)
	press(game, "signal_left")
	steps(game, 5)
	t._check(lights.signals == -1 and lights._lamps.left.visible and not lights._lamps.right.visible, "left signal")
	var lit := 0
	for i in 60 * 3:
		steps(game, 1)
		lit += int(lights._lamps.left.visible)
	t._check(lit > 60 and lit < 120, "the signal blinks: %d of 180" % lit)
	press(game, "signal_left")
	t._check(lights.signals == 0, "a second press ends it")
	press(game, "hazards")
	steps(game, 3)
	t._check(lights._lamps.left.visible and lights._lamps.right.visible, "hazards use both sides")
	press(game, "signal_right")
	game.player.sim.steer_input = 0.8
	lights.drive_step(DT)
	game.player.sim.steer_input = 0.0
	lights.drive_step(DT)
	t._check(lights.signals == 0, "the signal cancels after the turn")
	game.lights_override = 1
	game._process(DT)
	var low: float = game.headlights.spot_range
	t._check(game.headlights.position.z < -game.player.sim.spec.half_length, "the beam starts ahead of the bodywork that casts its shadow")
	press(game, "high_beam")
	game._process(DT)
	t._check(lights.high and game.headlights.spot_range > low * 1.5, "high beams reach further")
	press(game, "horn")
	steps(game, 2)
	t._check(lights.honking and lights._horn.playing and lights._horn.bus == "Effects", "horn sounds on the effects bus")
	steps(game, 20)
	t._check(not lights.honking and not lights._horn.playing, "and stops")
	steps(game, 5)
	t._check(not lights.wiping and lights.wiper == 0.0, "wipers rest in the dry")
	game.climate.wet = 1.0
	var far := 0.0
	for i in 90:
		steps(game, 1)
		far = maxf(far, lights.wiper)
	t._check(lights.wiping and far > 0.95, "wipers start by themselves in rain")
	press(game, "wipers")
	steps(game, 90)
	t._check(not lights.wiping and lights.wiper < 0.02, "and park when switched off")
	game.climate.wet = 0.0
	game.player.sim.gear = -1
	game.player.sim.velocity = -game.player.sim.forward() * 3.0
	lights.frame(DT)
	t._check(lights._lamps.reverse.visible and lights._reverse_light.visible, "reversing lamps")
	game.player.sim.zones[0] = 1.0
	game.player.sim.damage_mode = 2
	game.player.sim.gear = 1
	for i in 60:
		game.module("condition").frame(DT)
		lights.frame(DT)
	t._check(lights.lamps_left < 0.1 and game.headlights.light_energy < lights.LOW_BEAM * 0.5, "a smashed front has weak light")
	press(game, "horn")
	steps(game, 1)
	game.pause_drive()
	t._check(not lights._horn.playing, "pausing silences the horn")
	var state := {}
	lights.hud(state)
	t._check(state.signals == 0 and state.has("high_beam"), "instruments get the lamp state")
	game.start_mode("race")
	t._check(lights.signals == 0 and not lights.high, "a new start resets the stalks")
	await t.close(game)
