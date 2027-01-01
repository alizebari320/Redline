extends SceneTree
## Run through tests/run.sh. All simulation steps are deterministic and bounded.

const SUITES = ["profile", "roads", "cars", "drive", "traffic", "events", "hud", "main"]
const EVENTS = ["race", "drift", "drag", "time"]
const SPAWN = Vector2(-476.5, 265)
const DT = 1.0 / 60.0

var failures: Array[String] = []
var checks = 0
var suite = ""
var roads


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	# Refuse accidental direct invocation against a real profile.
	var sandbox = ProjectSettings.globalize_path("res://").trim_suffix("/").get_base_dir()
	if not sandbox.get_file().begins_with("redline-check.") or not OS.get_user_data_dir().begins_with(sandbox.path_join("suite-")):
		printerr("Use tests/run.sh to isolate the game and its save data.")
		quit(2)
		return
	var selected = Array(OS.get_cmdline_user_args())
	if selected.is_empty():
		selected = SUITES
	for name in selected:
		if name not in SUITES and not ResourceLoader.exists("res://tests/suites/%s.gd" % name):
			printerr("Unknown suite '%s'. Built in: %s" % [name, ", ".join(SUITES)])
			quit(2)
			return
	for name in selected:
		suite = name
		var before = checks
		seed(1349)
		print("Running ", suite)
		if suite == "main" and is_instance_valid(roads):
			roads.free()
			roads = null
		if suite not in ["profile", "cars", "main"] and roads == null:
			roads = _add("roads")
			if roads == null:
				break
			roads.setup()
		match suite:
			"profile": _test_profile()
			"roads": _test_roads()
			"cars": _test_cars()
			"drive": _test_drive()
			"traffic": _test_traffic()
			"events": _test_events()
			"hud": await _test_hud()
			"main": await _test_main()
			_:
				# Suites in tests/suites/ extend RefCounted and define run(t), where t is this harness.
				var extra = load("res://tests/suites/%s.gd" % suite)
				if extra and extra.can_instantiate(): await extra.new().run(self)
				else: _check(false, "suite does not compile")
		if checks == before:
			_check(false, "suite exited without checking anything")
	if is_instance_valid(roads):
		roads.free()
	await process_frame
	if failures.is_empty():
		print("Completed %d checks across %d suites" % [checks, selected.size()])
	else:
		printerr("FAIL: %d of %d checks failed" % [failures.size(), checks])
	quit(0 if failures.is_empty() else 1)


## Start the whole game for a suite. Returns null after recording a failure.
func launch():
	var game = load("res://main.tscn").instantiate()
	root.add_child(game)
	for i in 600:
		if game.world_ready: break
		await process_frame
	_check(game.world_ready, "the game loads")
	if game.world_ready: return game
	game.free()
	return null


func close(game) -> void:
	game.back_to_menu()
	game.effects.set_volume(0.0)
	game.free()
	# The mixer retires stopped playbacks on real time, not on fixed frames.
	for i in 5:
		OS.delay_msec(40)
		await process_frame


func _check(ok: bool, description: String) -> void:
	checks += 1
	if not ok:
		var error = "%s: %s" % [suite, description]
		failures.append(error)
		printerr("FAIL: ", error)


func _add(module: String, parent: Node = root):
	var script = load("res://%s.gd" % module)
	if not script or not script.can_instantiate():
		_check(false, "could not load %s.gd" % module)
		return null
	var node = script.new()
	parent.add_child(node)
	return node


func _test_profile() -> void:
	var profile = load("res://profile.gd")
	var p = profile.new()
	_check(p.active == 0 and p.cars.all(func(car): return car.owned), "all cars available on a new profile")
	for id in p.cars.size():
		_check(p.select_car(id) and p.active == id and p.credits == 0, "select car %d with an empty balance" % id)
	_check(p.tune(1, "tires") and p.select_car(1) and p.credits == 0, "fit a part before equipping the car")
	_check(not p.select_car(-1) and not p.select_car(p.cars.size()) and p.active == 1, "invalid selections leave the active car alone")
	_check(not p.tune(-1, "engine") and not p.tune(1, "unknown"), "invalid upgrades are refused")
	p.settings.sound = 3
	p.cars[1].wheel = 3
	p.saved_pos = SPAWN
	p.saved_yaw = -0.3
	p.waypoint = Vector2(160, -320)
	var mode = profile.TOURS[0]
	_check(not p.award(mode, false, 30.0, true) and p.career == 0, "a loss does not advance the tour")
	_check(p.award(mode, true, 21.5, true) and p.credits == 0 and p.career == 1, "contract win advances the tour without a payout")
	var restored = profile.new()
	restored.restore()
	_check(restored.credits == p.credits and restored.active == 1 and restored.cars[1].tires == 1, "garage round trip")
	_check(restored.cars[1].wheel == 3, "silver wheel finish survives reload")
	_check(restored.settings.sound == 3 and restored.wins == 1 and restored.best.get(mode) == 21.5, "settings and record round trip")
	_check(restored.saved_pos == SPAWN and restored.waypoint == p.waypoint and is_equal_approx(restored.saved_yaw, p.saved_yaw), "position round trip")

	# The next save should keep a complete previous generation in the backup.
	p.wins += 1
	_check(p.save(), "second save")
	_write_invalid_profile(profile.FILE)
	var recovered = profile.new()
	recovered.restore()
	_check(recovered.wins == restored.wins and not recovered.warning.is_empty() and recovered.save(), "recover previous save")
	_write_invalid_profile(profile.FILE)
	_write_invalid_profile(profile.FILE + ".bak")
	var damaged = profile.new()
	damaged.restore()
	_check(not damaged.save() and FileAccess.get_file_as_string(profile.FILE) == "{}", "two damaged generations are preserved")
	for path in [profile.FILE, profile.FILE + ".bak"]:
		DirAccess.remove_absolute(path)


func _write_invalid_profile(path: String) -> void:
	var file = FileAccess.open(path, FileAccess.WRITE)
	file.store_string("{}")
	file.close()


func _test_roads() -> void:
	var graph = {}
	for i in roads.nodes.size():
		graph[i] = []
	for edge in roads.edges:
		if edge.x == edge.y or not graph.has(edge.x) or not graph.has(edge.y):
			_check(false, "invalid graph edge %s" % edge)
			continue
		graph[edge.x].append(edge.y)
		graph[edge.y].append(edge.x)
	var reachable = {}
	var pending = [0]
	while not pending.is_empty():
		var index = pending.pop_back()
		if not reachable.has(index):
			reachable[index] = true
			pending.append_array(graph.get(index, []))
	for x in range(-480, 481, 160):
		for z in range(-480, 481, 160):
			var p = Vector2(x, z)
			_check(reachable.has(roads.nodes.find(p)), "unreachable intersection %s" % p)
			_check(is_zero_approx(roads.altitude(p)), "grid height at %s" % p)
			for offset in [Vector2(80, 0), Vector2(0, 80)]:
				var midpoint = p + offset
				if midpoint.x <= 480 and midpoint.y <= 480:
					_check(roads.closest(midpoint).distance_to(midpoint) < 0.1, "missing street at %s" % midpoint)
	_check(roads.confine(SPAWN).is_equal_approx(SPAWN), "spawn must stay in its lane")
	for p in [Vector2(-400, -400), Vector2(52, 90), Vector2(625, 0), Vector2(-600, 310)]:
		var corrected = roads.confine(p)
		_check(corrected.is_finite() and corrected.distance_to(roads.closest(corrected)) <= 13.2, "off-road recovery at %s" % p)
	_check(not roads.district(SPAWN).is_empty(), "spawn district")
	var mountain: PackedVector2Array = roads.mountain
	_check(mountain.size() > 2, "mountain road exists")
	if mountain.size() > 2:
		_check(mountain[0] == Vector2(-480, -480) and mountain[-1] == Vector2(480, -480), "mountain endpoints")
		var peak = mountain[0]
		for point in mountain:
			if point.y < peak.y:
				peak = point
		_check(peak.y < -660 and is_finite(roads.altitude(peak)), "mountain extent and altitude")
		_check_route(peak, Vector2(480, -310))
	_check_route(SPAWN, Vector2(415, -316.5))
	_check_route(Vector2(38, 3.5), Vector2(125, -3.5))
	roads.set_night(1.0)
	roads.set_night(0.0)


func _check_route(a: Vector2, b: Vector2) -> void:
	var path: PackedVector2Array = roads.route(a, b)
	_check(path.size() >= 2, "route from %s to %s" % [a, b])
	if path.size() < 2:
		return
	_check(path[0].distance_to(roads.closest(a)) < 0.5 and path[-1].distance_to(roads.closest(b)) < 0.5, "snapped route endpoints %s -> %s" % [a, b])
	# Connected waypoints alone don't rule out shortcuts through a block.
	for i in range(1, path.size()):
		var steps = ceili(path[i - 1].distance_to(path[i]) / 6.0)
		for step in steps:
			var point = path[i - 1].lerp(path[i], float(step) / steps)
			if point.distance_to(roads.closest(point)) > 13.2:
				_check(false, "route leaves the road at %s" % point)
				return


func _test_cars() -> void:
	var cars = load("res://cars.gd")
	for id in 6:
		for detail in [true, false]:
			var label = "car %d detail=%s" % [id, detail]
			var car: Node3D = cars.build(id, Color("ef382e"), id % 3, detail and id == 2, detail)
			root.add_child(car)
			var bounds = AABB()
			var parts = [car] + car.find_children("*", "Node3D", true, false)
			for part in parts:
				if (part is MeshInstance3D or part is MultiMeshInstance3D) and part.is_visible_in_tree():
					var box: AABB = part.global_transform * part.get_aabb()
					bounds = box if not bounds.has_surface() else bounds.merge(box)
			_check(bounds.size.x > 1.3 and bounds.size.x < 3.5 and bounds.size.z > 2.8 and bounds.size.z < 6.5, label + " footprint: " + str(bounds))
			_check(bounds.size.y > 0.65 and absf(bounds.position.y) < 0.4, label + " ground contact")
			var rest = parts.map(func(part): return part.transform)
			cars.animate(car, 3.4, -0.3, true, true, 0.15 if id == 5 else -1.0, true)
			if detail:
				var moving = 0
				for i in parts.size():
					if parts[i].transform != rest[i]:
						moving += 1
				_check(moving >= 4, label + " animated wheels")
			cars.animate(car, 6.2, 0.1, false, false, -1.0, false)
			_check(parts.all(func(part): return part.transform.is_finite()), label + " transforms after animation")
			car.free()


func _player():
	var player = _add("drive")
	player.setup(roads, 0, {"engine": 0, "tires": 0, "nitro": 0})
	player.teleport(SPAWN, 0.0)
	return player


func _drive(player, frames: int, gas: float, brake: float, steer: float = 0.0, boost: bool = false) -> void:
	var controls = {"gas": gas, "brake": brake, "steer": steer, "handbrake": false, "boost": boost, "wet": 0.0}
	for frame in frames:
		player.step(DT, controls)


func _test_drive() -> void:
	var drive = load("res://drive.gd")
	for id in 5:
		var stats: Dictionary = drive.specs(id)
		_check(stats.top > 0 and stats.accel > 0 and stats.grip >= 0 and stats.grip <= 100, "car %d stats" % id)
	var player = _player()
	_drive(player, 120, 1.0, 0.0)
	_check(player.pos.y < SPAWN.y - 5 and absf(player.pos.x - SPAWN.x) < 0.5 and player.gear > 0, "northbound acceleration")
	_check(absf(player.velocity.length() * 3.6 - player.speed) < 1.0 and player.rpm >= 900 and player.rpm <= 9000, "speed and tachometer units")
	_drive(player, 15, 1.0, 0.0, 0.0, true)
	_check(player.boosting and player.nitro == 1.0, "boost leaves the nitro gauge full")
	_drive(player, 12, 1.0, 0.0, 1.0)
	_check(wrapf(player.yaw, -PI, PI) < 0.0 and player.pos.x > SPAWN.x, "right steering sign")
	var speed = player.speed
	_drive(player, 30, 0.0, 1.0)
	_check(player.braking and player.speed < speed, "brakes decelerate")
	player.impact(Vector2.DOWN, 15.0)
	_check(player.damage > 0 and player.damage <= 1 and player.velocity.is_finite(), "impact response")
	player.teleport(Vector2(220, -3.5), PI / 2.0)
	_check(player.velocity.is_zero_approx() and is_zero_approx(player.speed), "teleport stops the car")
	_drive(player, 120, 0.0, 1.0)
	_check(player.gear == -1 and player.pos.x > 220, "reverse facing west")
	_check(Vector2(player.position.x, player.position.z).distance_to(player.pos) < 0.01 and absf(angle_difference(player.rotation.y, player.yaw)) < 0.01, "simulation and visible pose match")
	# Hit a barrier with the nose and then the tail. Steering must still free us.
	for direction in [1.0, -1.0]:
		player.teleport(Vector2(0, 80), -PI / 2)
		_drive(player, 180, maxf(direction, 0), maxf(-direction, 0))
		_check(absf(player.pos.x) + 2.3 < 14.0, "both bumpers stay clear of the barrier")
		_drive(player, 180, 1.0, 0.0, direction)
		_check(player.pos.distance_to(Vector2(direction * 11.65, 80)) > 5.0, "steer away from a wall")
	var previous = 0.0
	for response in [0.7, 0.85, 1.0, 1.15, 1.3]:
		player.teleport(SPAWN, 0.0)
		player.step(DT, {"steer":1.0, "response":response})
		_check(absf(player.steer_angle) > previous, "distinct keyboard response at %s" % response)
		previous = absf(player.steer_angle)
	player.free()


func _test_traffic() -> void:
	var player = _player()
	var traffic = _add("traffic")
	traffic.setup(roads, player)
	traffic.set_density(1.0)
	traffic.reset()
	traffic.step(DT, 0.0)
	var initial: PackedVector2Array = traffic.traffic_positions.duplicate()
	_check(not initial.is_empty(), "traffic spawned")
	for pos in initial:
		_check(pos.distance_to(player.pos) >= 24.5, "unsafe traffic spawn at %s" % pos)
	for frame in 60:
		traffic.step(DT, 0.5)
	_check(traffic.traffic_positions != initial, "traffic moves")
	traffic.start_pursuit(2)
	for frame in 30:
		traffic.step(DT, 1.0)
	_check(traffic.heat > 0 and traffic.heat <= 5 and not traffic.cop_positions.is_empty(), "police deployed")
	_check(traffic.escape_progress >= 0 and traffic.escape_progress <= 1, "pursuit progress")
	var warned = false
	for frame in 900:
		traffic.step(DT, 1.0)
		if traffic.capture_progress > 0.0 and not traffic.busted: warned = true
		if traffic.busted: break
	_check(warned and traffic.busted and traffic.capture_progress == 1.0, "capture warns before a stopped driver is caught")
	traffic.clear_pursuit()
	_check(traffic.capture_progress == 0.0, "capture warning is cleared")
	traffic.step(DT, 0.0)
	_check(traffic.heat == 0 and traffic.cop_positions.is_empty() and not traffic.escaped and not traffic.busted, "pursuit cleanup")
	traffic.set_density(0.0)
	_check(traffic.traffic_positions.is_empty(), "traffic disabled")
	# Head-on at 180 km/h. The patrol must remain in front during hit cooldown.
	player.teleport(SPAWN, 0.0)
	player.velocity = Vector2.UP * 50.0
	traffic.start_pursuit()
	var unit = traffic._police[0]
	unit.pos = SPAWN + Vector2.UP * 7.0
	unit.heading = Vector2.DOWN
	unit.speed = 32.0
	var closest = INF
	for i in 24:
		_drive(player, 1, 1.0, 0.0)
		traffic.step(DT, 0.0)
		closest = minf(closest, player.pos.y - unit.pos.y)
	_check(closest > 4.3 and player.damage > 0, "solid patrol collision throughout cooldown")
	_check(player.position.is_equal_approx(Vector3(player.pos.x, 0, player.pos.y)), "collision updates the visual car immediately")
	traffic.free()
	player.free()


func _test_events() -> void:
	var player = _player()
	var events = _add("events")
	events.setup(roads, player)
	for mode in EVENTS:
		events.start(mode)
		events.step(DT, 0.0)
		_check(events.mode == mode and not events.finished and not events.info.is_empty(), mode + " starts")
		if mode in ["race", "drag"]:
			_check(not events.rivals.is_empty() and events.rank >= 1 and events.rank <= events.total, mode + " opponents and rank")
		_check(events.target.is_finite() and not events.route.is_empty(), mode + " navigation")
		match mode:
			"drag":
				# The stock car should be able to beat the AI under full throttle.
				for frame in 40 * 60:
					if events.finished:
						break
					_drive(player, 1, 1.0, 0.0, 0.0, true)
					events.step(DT, 0.5)
			"drift":
				for frame in 90 * 30:
					if events.finished:
						break
					events.step(1.0 / 30.0, 0.5)
				_check(events.finished and not events.won and not events.result_text.is_empty(), "idle drift times out with a loss")
				# Feed a sustained slide to the scoring system independently of steering.
				events.start(mode)
				player.speed = 95.0
				player.drift = 0.6
				for frame in 30 * 60:
					if events.finished:
						break
					events.step(DT, 0.5)
			_:
				# Reach the city and ridge gates in order using the public respawn API.
				for gate in 128:
					if events.finished or not events.target.is_finite():
						break
					var target = events.target
					player.teleport(target, player.yaw)
					events.step(DT, 1.0)
					if events.target == target:
						break
		_check(events.finished and events.won and not events.result_text.is_empty(), mode + " win and result")
		events.cancel()
		_check(events.rivals.is_empty() and events.route.is_empty(), mode + " cleanup")
	events.start("drag")
	var gate = events.target
	player.teleport(gate + Vector2.RIGHT, PI / 2)
	events.step(DT, 0.0)
	_check(events.target == gate, "stopping one metre short cannot score")
	events._last_pos = gate + Vector2.LEFT
	player.teleport(gate + Vector2.RIGHT, -PI / 2)
	events.step(DT, 0.0)
	_check(events.target == gate, "wrong-way crossing cannot score")
	player.teleport(gate + Vector2.LEFT * 6.0, -PI / 2)
	_check(events.recover(), "race recovery finds an open lane")
	events.step(DT, 0.0)
	_check(events.target == gate and player.pos.x >= gate.x + 11.9 and is_equal_approx(player.yaw, PI / 2), "reset leaves room for the next gate")
	player.teleport(gate + Vector2.LEFT, PI / 2)
	events.step(DT, 0.0)
	_check(events._next == 1, "correct crossing after reset advances once")
	events.start("drag")
	var rival = events._opponents[0]
	rival.speed = 45.0
	rival.reaction = 0.0
	player.teleport(events.rivals[0] + Vector2.LEFT * 5.0, PI / 2)
	var smallest_gap = INF
	for frame in 40:
		player.step(DT, {})
		events.step(DT, 0.0)
		smallest_gap = minf(smallest_gap, events.rivals[0].x - player.pos.x)
	_check(smallest_gap > 4.4 and player.speed < 20, "rear-ending rival yields instead of passing through or pushing indefinitely")
	events.start("drift")
	events.clock = events.DRIFT_SECONDS - DT * 0.5
	events._score = events.DRIFT_GOAL - 1.0
	player.speed = 100.0
	player.drift = 0.8
	events.step(DT, 0.0)
	_check(events.won and events.clock == events.DRIFT_SECONDS, "slide inside final partial frame counts")
	for mode in ["race", "time"]:
		_lap(events, player, mode)
	events.free()
	player.free()


# Exercise the physics and checkpoint systems together, without teleporting.
func _lap(events, player, mode: String) -> void:
	player.setup(roads, 0, {})
	events.start(mode)
	for frame in range(60 * 150):
		if events.finished:
			break
		var s = events._progress
		var speed = player.speed / 3.6
		var aim = events._at(minf(s + clampf(speed * 0.51, 10, 22), events._length))
		var error = Vector2.UP.rotated(-player.yaw).angle_to(aim - player.pos)
		var ideal = 29.0 if mode == "time" else 55.0
		if mode == "race":
			var corner = events._near_turn(s)
			if corner > 0:
				ideal = minf(ideal, sqrt(196.0 + 26.0 * maxf(0, events._meters[corner] - s - 18)))
		player.step(DT, {"gas":float(speed < ideal), "brake":float(speed > ideal + 1.0),
			"steer":clampf(2.0 * error, -1, 1), "wet":float(mode == "time")})
		events.step(DT, 0.0)
	_check(events.finished and events.won and events._next == events._gates.size(), mode + " full lap under steering and throttle")


func _test_hud() -> void:
	var view = SubViewport.new()
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	var layer = CanvasLayer.new()
	view.add_child(layer)
	var hud = _add("hud", layer)
	hud.setup(roads)
	var point = Vector2(-480, -320)
	var markers = PackedVector2Array([point, Vector2(-480, 160)])
	var state = {
		"pos": SPAWN, "yaw": 0.2, "speed": 221.0, "gear": 5, "rpm": 8200.0,
		"nitro": 0.7, "damage": 0.15, "drift": 0.65, "boosting": true,
		"district": roads.district(SPAWN), "info": "Checkpoint 2/8", "clock": 65.4,
		"heat": 3, "escape_progress": 0.4, "cops": markers, "traffic": markers,
		"rivals": markers, "message": "Perfect start",
		"rank": 2, "total": 4, "fps": 60,
	}
	var drawn = {}
	hud.draw.connect(func(): drawn[state.mode] = true)
	for size in [Vector2i(1280, 720), Vector2i(1280, 800)]:
		view.size = size
		drawn.clear()
		for mode in ["free", "pursuit"] + EVENTS:
			state.mode = mode
			state.target = Vector2.INF if mode == "free" else point
			state.route = PackedVector2Array() if mode == "free" else markers
			state.countdown = 3.0 if mode == "race" else 0.0
			hud.update_hud(state)
			await process_frame
		_check(drawn.size() == 6, "all HUD modes drew at %s" % size)
		_check(hud.size.is_equal_approx(Vector2(size)), "HUD fills %s" % size)
	_check(hud.mouse_filter == Control.MOUSE_FILTER_IGNORE, "HUD passes through input")
	var nearby: Array[Vector2] = []
	var arrow = Vector2(0, 16)
	for delta in [Vector2(-7,-7), Vector2(7,-3.5), Vector2(-14,-10)]:
		var icon = hud._marker(arrow+delta*.37, arrow, nearby)
		_check(icon.distance_to(arrow) >= 19.99 and absf((icon-arrow).angle_to(delta)) < .001, "nearby rival bearing and visibility")
	_check(nearby[0].distance_to(nearby[2]) > 10, "nearby rivals stay distinct")
	view.free()


func _pad(game, button: int) -> void:
	var press = InputEventJoypadButton.new()
	press.button_index = button
	press.pressed = true
	game._input(press)


func _test_main() -> void:
	var game = load("res://main.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	await process_frame
	_check(game.game_state == "menu", "boots to menu")
	if game.game_state != "menu":
		game.free()
		return
	var move = InputEventJoypadMotion.new()
	move.axis = JOY_AXIS_LEFT_Y
	move.axis_value = 0.9
	game._input(move)
	var neutral = InputEventJoypadMotion.new()
	neutral.axis = JOY_AXIS_LEFT_X
	neutral.axis_value = 0.1
	game._input(neutral)
	game._input(move)
	_check(game.interface.focus == 1, "orthogonal stick noise does not skip menu rows")
	move.axis_value = 0
	game._input(move)
	_pad(game, JOY_BUTTON_A)
	_check(game.game_state == "events" and game.using_pad, "gamepad selects Events")
	_pad(game, JOY_BUTTON_B)
	_pad(game, JOY_BUTTON_A)
	_check(game.game_state == "drive", "gamepad starts Free drive")
	_pad(game, JOY_BUTTON_BACK)
	_check(game.game_state == "map", "gamepad opens GPS")
	_pad(game, JOY_BUTTON_B)
	_pad(game, JOY_BUTTON_Y)
	_check(game.profile.settings.camera == 1, "gamepad cycles to cockpit")
	_pad(game, JOY_BUTTON_START)
	for i in 3: _pad(game, JOY_BUTTON_DPAD_DOWN)
	_pad(game, JOY_BUTTON_A)
	_pad(game, JOY_BUTTON_Y)
	_check(game.game_state == "photo" and not game.photo_info, "gamepad opens photo mode and hides overlay")
	_pad(game, JOY_BUTTON_B)
	_check(game.game_state == "pause", "photo mode returns to pause")
	game.back_to_menu()
	game._controller_changed(0, false)
	game.change_setting("camera", -1)
	var rough = game.roads._asphalt.roughness
	game.change_setting("weather", 1)
	_check(game.climate.wet == 1.0 and game.roads._asphalt.roughness < rough, "rain changes grip and road reflections")
	game.change_setting("weather", -1)
	_check(game.climate.wet == 0.0 and is_equal_approx(game.roads._asphalt.roughness, rough), "clear weather restores dry surface")
	game.change_setting("sound", -game.profile.settings.sound)
	game.effects.cue("tick")
	_check(AudioServer.is_bus_mute(0) and game.effects._sound._master == 0.0, "settings mute sound in menus")
	game.change_setting("sound", 7)
	_check(not AudioServer.is_bus_mute(0) and game.effects._sound._master > 0.0, "settings unmute without resuming the engine")
	for page in ["garage", "settings", "events"]:
		game.command(page)
		await process_frame
		_check(game.game_state == page, "opens " + page)
		game.command("back")
		_check(game.game_state == "menu", "back from " + page)
	# "time" is also a setting. Choosing the event must leave daylight alone.
	var daylight = game.profile.settings.time
	game.command("events")
	game.command("time")
	_check(game.game_state == "countdown" and game.events.mode == "time" and game.profile.settings.time == daylight, "Time Trial from Events menu")
	game.back_to_menu()
	for mode in ["free", "pursuit"] + EVENTS:
		game.start_mode(mode)
		if mode != "free":
			_check(game.game_state == "countdown", mode + " has a countdown")
		for frame in 210:
			await process_frame
			if game.game_state != "countdown":
				break
		_check(game.game_state == "drive", mode + " enters drive")
		_check(game.player.pos.is_finite() and game.player.pos.distance_to(game.roads.closest(game.player.pos)) < 14, mode + " starts on road")
		if mode in EVENTS:
			_check(game.events.mode == mode and not game.events.finished, mode + " active after countdown")
		elif mode == "pursuit":
			_check(game.traffic.heat > 0, "main starts pursuit")
		else:
			game.command("map")
			game.interface._activate("place2")
			_check(game.roads.district(game.nav.target) == "Skyline Bridge", "North pass reaches the bridge")
			game.set_destination(Vector2(320, -160))
			_check(game.nav.route.size() > 1 and game.nav.distance > 0, "map previews route immediately")
			await process_frame
			_check(game.game_state == "map" and game.nav.target.is_finite(), "map destination")
			game.command("back")
			await process_frame
			_check(game.game_state == "drive" and not game.nav.route.is_empty() and game.nav.distance > 0.0, "navigation on return to drive")
			game.pause_drive()
			var elapsed = game.elapsed
			await process_frame
			_check(game.game_state == "pause" and game.elapsed == elapsed, "pause stops simulation")
			game.command("resume")
			_check(game.game_state == "drive", "resume driving")
			game.back_to_menu()
			game.start_mode("free")
			_check(game.nav.route.size() > 1 and game.nav.distance > 0, "continue restores GPS before first driving frame")
			game.profile._settle()
			game.player.teleport(Vector2(320, -160), 0.0)
			game._physics_process(DT)
			game.profile._settle() # written on another thread
			var saved = load("res://profile.gd").new()
			saved.restore()
			_check(not saved.waypoint.is_finite(), "arrival clears saved GPS immediately")
			game.player.teleport(Vector2(3.5, 80), 0.0)
			game.traffic.traffic_positions = PackedVector2Array([game.player.pos])
			game._reset_position()
			_check(game.player.pos.distance_to(Vector2(3.5, 80)) >= 7, "reset avoids occupied lane")
			game.player.teleport(Vector2(11.5, 80), PI / 2)
			game.camera.orbit = 0
			game.camera.zoom = 13.5
			game.camera.photo()
			_check(game.camera.position.x <= 17.51 and game.camera.position.x > 16, "photo orbit stays in front of buildings")
			game.profile._settle()
			game.command("restart")
			game.profile._settle()
			saved.restore()
			_check(saved.saved_pos == SPAWN, "return to harbor persists immediately")
			game.set_destination(Vector2.INF)
			_check(game.nav.route.is_empty() and game.nav.distance == 0.0, "clearing GPS removes the remaining distance")
		if mode == "drag":
			var wins = game.profile.wins
			var xp = game.profile.xp
			for gate in 16:
				if game.game_state != "drive" or not game.events.target.is_finite():
					break
				game.player.teleport(game.events.target, game.player.yaw)
				await process_frame
			await process_frame
			_check(game.game_state == "result" and game.events.won, "drag result screen")
			_check(game.result.record and game.profile.best.get("drag") == game.result.time, "first winning time is a personal best")
			_check(game.profile.wins == wins + 1 and game.profile.credits == 0 and not game.result.has("payout"), "win counted exactly once without a payout")
			_check(game.profile.xp > xp and game.module("career").summary.xp == game.profile.xp - xp, "results show the XP earned")
		game.back_to_menu()
		await process_frame
		_check(game.game_state == "menu" and game.traffic.heat == 0 and game.events.mode.is_empty(), mode + " returns to menu and clears objectives")
	var progress = [game.profile.wins, game.profile.xp]
	var drag_time: float = game.profile.best.get("drag", 0.0)
	game.effects.set_volume(0.0)
	var channels = game.effects.find_children("*", "AudioStreamPlayer", true, false)
	_check(not channels.is_empty() and channels.all(func(channel): return not channel.playing), "mute stops engine and cues")
	current_scene = null
	game.free()
	await process_frame
	# A full restart tests the save boundary and lets the audio mixer retire
	# pending playbacks while the next menu is built.
	game = load("res://main.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	await process_frame
	_check(game.game_state == "menu" and [game.profile.wins, game.profile.xp] == progress, "wins and XP survive a restart")
	_check(drag_time > 0 and is_equal_approx(game.profile.best.get("drag", 0.0), drag_time), "best time survives JSON rounding on restart")
	current_scene = null
	game.free()
