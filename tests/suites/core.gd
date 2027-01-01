extends RefCounted
## Input actions, mixer buses, the settings registry, menu pages and module hooks.

const Actions = preload("res://core/input_actions.gd")
const Buses = preload("res://core/audio_buses.gd")
const Settings = preload("res://core/settings.gd")
const Registry = preload("res://missions/registry.gd")


class Probe extends "res://core/module.gd":
	var calls: Dictionary = {}
	func note(what: String) -> void: calls[what] = calls.get(what, 0) + 1
	func reset_drive() -> void: note("reset")
	func drive_step(_dt: float) -> void: note("step")
	func frame(_dt: float) -> void: note("frame")
	func state_changed(_state: String) -> void: note("state")
	func hud(state: Dictionary) -> void: state.probe = true
	func before_save() -> void: note("save")
	func action(key: String) -> bool:
		note(key)
		return key == "horn"


func press(code: Key, down: bool = true) -> InputEventKey:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.pressed = down
	return event


func run(t) -> void:
	_bindings(t)
	_registry(t)
	await _game(t)


func _bindings(t) -> void:
	var custom := {}
	Actions.install(custom)
	t._check(Actions.TABLE.keys().all(func(a): return InputMap.has_action(a)), "every action is installed")
	var used := {}
	var clash := ""
	for action: String in Actions.TABLE:
		for code in Actions.keys(action, custom):
			if used.has("k%d" % code): clash += action + " "
			used["k%d" % code] = true
		var pad := Actions.pad(action, custom)
		if pad >= 0 and used.has("p%d" % pad): clash += action + " "
		used["p%d" % pad] = true
	t._check(clash.is_empty(), "default controls do not clash " + clash)
	t._check(Actions.pressed(press(KEY_C)) == "camera" and Actions.pressed(press(KEY_C, false)) == "", "press maps to an action")
	t._check(Actions.rebind("camera", press(KEY_T), custom) == "" and Actions.keys("camera", custom) == [KEY_T], "rebinds a key")
	Actions.install(custom)
	t._check(Actions.pressed(press(KEY_T)) == "camera" and Actions.pressed(press(KEY_C)) == "", "old key is released")
	Actions.rebind("map", press(KEY_T), custom)
	t._check(Actions.keys("map", custom) == [KEY_T] and Actions.keys("camera", custom) == [KEY_M], "taking a used key swaps the two")
	t._check(Actions.rebind("horn", press(KEY_ENTER), custom) != "", "menu keys are reserved")
	var stick := InputEventJoypadMotion.new()
	stick.axis = JOY_AXIS_RIGHT_X
	stick.axis_value = -0.9
	t._check(Actions.rebind("steer_left", stick, custom) == "" and Actions.pad_name("steer_left", custom) == "R stick left", "rebinds a stick direction")
	# JSON turns the numbers into floats; they must still work.
	var loaded: Dictionary = JSON.parse_string(JSON.stringify(custom))
	Actions.install(loaded)
	t._check(Actions.pressed(press(KEY_T)) == "map", "bindings survive a save")
	var legacy := {"map": {"key": float(KEY_G)}, "horn": {"key": float(KEY_T)}}
	Actions.install(legacy)
	t._check(Actions.pressed(press(KEY_G)) == "map" and Actions.pressed(press(KEY_T)) == "horn", "old controls keep their keys when G was taken")
	t._check(Actions.pressed(press(Actions.keys("repair", legacy)[0])) == "repair", "Repair gets a free key on an old profile")
	Actions.rebind("repair", press(KEY_G), legacy)
	Actions.install(legacy)
	t._check(Actions.pressed(press(KEY_G)) == "repair" and Actions.pressed(press(Actions.keys("map", legacy)[0])) == "map", "Repair can swap keys normally")
	# The cockpit key came later as well.
	var older := {"horn": {"key": float(KEY_I)}}
	Actions.install(older)
	t._check(Actions.pressed(press(KEY_I)) == "horn" and Actions.pressed(press(Actions.keys("cockpit", older)[0])) == "cockpit", "the cockpit view finds a free key on an old profile")
	Actions.install()


func _registry(t) -> void:
	Buses.install()
	Buses.install()
	t._check(AudioServer.bus_count == Buses.BUSES.size() + 1, "mixer buses are created once")
	var settings := Settings.defaults()
	settings.music_volume = 0
	Buses.apply(settings)
	t._check(AudioServer.is_bus_mute(AudioServer.get_bus_index("Music")) and not AudioServer.is_bus_mute(AudioServer.get_bus_index("Engine")), "each volume has its own bus")
	t._check(is_zero_approx(AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Engine"))), "default engine volume is unity gain")
	var bad := ""
	for key: String in Settings.TABLE:
		if Settings.TABLE[key][0] not in Settings.PAGES or settings[key] < 0 or settings[key] > Settings.limit(key): bad += key + " "
	t._check(bad.is_empty(), "settings have a page and a valid default " + bad)
	for page: String in Settings.PAGES:
		t._check(Settings.on_page(page).size() in range(1, 10), "settings page fits the screen: " + page)
	for id: String in Registry.TABLE:
		var script: String = Registry.TABLE[id].script
		t._check(script.is_empty() or ResourceLoader.exists(script), "mode script exists: " + id)


func _game(t) -> void:
	var game = await t.launch()
	if not game:
		return
	var probe := Probe.new()
	game.add_child(probe)
	game.modules.probe = probe
	probe.setup(game)
	game.command("settings")
	t._check(not game.interface.custom().shown().has("touch"), "no touch settings on a desktop without touch")
	game.profile.settings.touch_controls = 1 # shows the page about touch as well
	game.interface._refresh_page()
	var seen := {}
	for i in game.interface.custom().shown().size():
		for row in game.interface.panel:
			seen[row.key] = true
			t._check(row.rect.end.y <= 650, "settings row fits: " + row.key)
		game.interface._activate("category", 1)
	t._check(Settings.TABLE.keys().all(func(key): return seen.has(key)), "every setting is reachable")
	game.profile.settings.touch_controls = 0
	game.command("back")
	game.command("controls")
	game.interface._activate("page:bindings")
	t._check(game.game_state == "bindings", "opens the bindings page")
	game.interface._activate("horn")
	game._input(press(KEY_Y))
	t._check(Actions.keys("horn", game.profile.record("bindings")) == [KEY_Y], "bindings page captures a key")
	game.interface._activate("reset_bindings")
	t._check(game.profile.record("bindings").is_empty() and Actions.pressed(press(KEY_B)) == "horn", "restores default controls")
	game._input(press(KEY_ESCAPE))
	t._check(game.game_state == "controls", "returns to where it was opened")
	game.command("back")
	game.start_mode("free")
	for i in 10: await t.physics_frame
	game._update_hud()
	t._check(probe.calls.get("reset", 0) == 1 and probe.calls.get("step", 0) > 5 and probe.calls.get("frame", 0) > 0 and probe.calls.has("state"), "modules get their hooks")
	t._check(game.hud._state.get("probe") == true, "modules add HUD data")
	game.player.sim.damage = 0.65
	game.player.sim.tires[0] = 0.0
	var here: Vector2 = game.player.pos
	game._input(press(KEY_G))
	t._check(game.game_state == "drive" and game.player.pos == here and game.player.damage == 0 and game.player.sim.tires[0] == 1.0, "G repairs in place without interrupting the drive")
	game._input(press(KEY_B))
	t._check(probe.calls.get("horn") == 1, "unhandled actions reach modules")
	game.change_setting("units", 1)
	game._update_hud()
	t._check(game.hud._state.mph, "speed units reach the HUD")
	game.change_setting("gearbox", 1)
	t._check(game.player.sim.gearbox == 1, "transmission setting reaches the car")
	game.player.teleport(Vector2(3.5, 200), 0)
	var gear: int = game.player.sim.gear
	game._input(press(KEY_E))
	for i in 20: await t.physics_frame
	t._check(game.player.sim.gear == gear + 1, "manual shift up")
	game.change_setting("damage", -game.profile.settings.damage)
	game.player.impact(Vector2(0, 1), 30)
	t._check(game.player.damage == 0.0, "damage can be turned off")
	game._save()
	t._check(probe.calls.has("save"), "modules are asked before saving")
	await t.close(game)
