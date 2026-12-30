extends "res://scripts/render-proof.gd"
## Named, independent scenes for visual review: check-render.py DEST --shots NAME ...
## Each public method below named shot_<name> is one scene.

func _run() -> void:
	var wanted = OS.get_cmdline_user_args()[1]
	if wanted == "list" or not has_method("shot_" + wanted):
		for method in get_method_list():
			if method.name.begins_with("shot_"): print("SHOT ", method.name.substr(5))
		print("RENDER_PASS" if wanted == "list" else "RENDER: unknown scene " + wanted)
		quit(0 if wanted == "list" else 1)
		return
	game = load("res://main.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	for i in 600:
		if game.world_ready: break
		await process_frame
	if not game.world_ready:
		print("RENDER: the game did not load")
		quit(1)
		return
	drawing(false)
	await call("shot_" + wanted)
	drawing(true)
	game.back_to_menu()
	await frames(3)
	print("RENDER_PASS ", captures)
	game.command("quit")

func setting(key: String, value: int) -> void:
	game.change_setting(key, value - game.profile.settings[key])

func place(p: Vector2, yaw: float) -> void:
	game.player.teleport(p, yaw)
	game.camera.snap()

func roam(time: int = 0, weather: int = 0, graphics: int = 2) -> void:
	setting("graphics", graphics)
	setting("time", time)
	setting("weather", weather)
	game.start_mode("free")
	await frames(2)

func shot_day() -> void:
	await roam(1)
	key(KEY_W, true)
	await frames(150)
	await snap("day-coast")
	place(Vector2(3.5, 200), 0)
	await frames(120)
	await snap("day-downtown")
	key(KEY_W, false)

func shot_night() -> void:
	await roam(2)
	place(Vector2(3.5, 200), 0)
	key(KEY_W, true)
	await frames(150)
	await snap("night-downtown")
	key(KEY_W, false)

func shot_rain() -> void:
	await roam(0, 1)
	place(Vector2(3.5, 200), 0)
	key(KEY_W, true)
	await frames(150)
	await snap("rain-downtown")
	key(KEY_W, false)

func shot_cars() -> void:
	setting("time", 1)
	setting("graphics", 2)
	game.command("garage")
	for i in game.Profile.NAMES.size():
		await frames(3)
		await snap("car-%02d" % game.garage_id)
		game.garage_action("car", 1)

func shot_menus() -> void:
	setting("graphics", 2)
	for page in ["menu", "settings", "controls", "page:bindings"]:
		if page != "menu": game.command(page)
		await frames(3)
		await snap("ui-" + page.replace("page:", ""))
		if page == "settings": game.command("back")

func shot_views() -> void:
	await roam(1)
	key(KEY_W, true)
	key(KEY_A, true)
	await frames(90)
	for view in game.Camera.VIEWS.size():
		await frames(4)
		await snap("view-%d" % view)
		game.change_setting("camera", 1)
	key(KEY_W, false)
	key(KEY_A, false)

## A police pursuit at one heat level. The player drives itself so units get close.
func _pursuit(level: int, time: int, seconds: float) -> void:
	await roam(time)
	game.traffic.police.random.seed = 40 + level
	place(Vector2(3.5, 400), 0)
	game.traffic.start_pursuit(level)
	var driver = load("res://vehicles/ai_driver.gd").new()
	driver.setup(game.roads, game.player.sim.spec, {}, 0.5)
	driver.sim = game.player.sim
	driver.swing = 2.0
	driver.speed_limit = 34.0
	driver.follow(PackedVector2Array([Vector2(0, 400), Vector2(0, -320), Vector2(320, -320), Vector2(320, 320), Vector2(-320, 320)]))
	var label = "police%d-%s" % [level, "night" if time == 2 else "day"]
	for i in int(seconds * 60.0):
		driver.controls = driver._drive(1.0 / 60.0, game.traffic.civilians())
		driver._find(false)
		for pair in [["throttle", "gas"], ["brake", "brake"]]:
			Input.action_press(pair[0], driver.controls[pair[1]])
		Input.action_press("steer_right" if driver.controls.steer > 0 else "steer_left", absf(driver.controls.steer))
		Input.action_release("steer_left" if driver.controls.steer > 0 else "steer_right")
		await process_frame
		if game.traffic.heat == 0: break
		var wall = game.traffic.police.blocks[0]
		if wall.active and not wall.passed and not has_meta(label) and game.player.pos.distance_to(wall.center) < 62.0:
			set_meta(label, true)
			await snap(label + "-roadblock")
		if i % 300 == 299:
			Input.action_press("look_back")
			await snap("%s-%d" % [label, i / 60 + 1])
			Input.action_release("look_back")
	for action in ["throttle", "brake", "steer_left", "steer_right"]: Input.action_release(action)

func shot_police1() -> void:
	await _pursuit(1, 1, 5.0)
	await _pursuit(1, 2, 5.0)

func shot_police2() -> void:
	await _pursuit(2, 1, 10.0)
	await _pursuit(2, 2, 10.0)

func shot_police3() -> void:
	await _pursuit(3, 1, 15.0)
	await _pursuit(3, 2, 15.0)

func shot_police4() -> void:
	await _pursuit(4, 1, 15.0)
	await _pursuit(4, 2, 15.0)

func shot_police5() -> void:
	await _pursuit(5, 1, 15.0)
	await _pursuit(5, 2, 15.0)

## The fleet and its equipment, parked in front of the camera.
func shot_fleet() -> void:
	const Units = preload("res://police/units.gd")
	const Models = preload("res://police/models.gd")
	for time in [1, 2]:
		await roam(time)
		place(Vector2(3.5, 100), 0)
		game.traffic.set_density(0.0)
		game.player.visible = false
		var force = game.traffic.police
		var parts: Array[Node3D] = []
		for i in 4:
			var model = Models.build(Units.ORDER[i])
			root.add_child(model)
			model.position = Vector3(-7.5 + i * 3.6, 0, 88.0 - i * 0.8)
			model.rotation.y = 2.5
			Models.animate(model, false, time == 2, 0.01)
			parts.append(model)
		force.helicopter.launch(Vector2(-3, 62), 60.0)
		force.helicopter._altitude = 9.0
		force.helicopter.aim = Vector2(5, 78)
		force.helicopter._yaw = -1.0
		force.helicopter.show_state(1.0, 1.0 if time == 2 else 0.0)
		force.blocks[0].place(Vector2(0, 80), Vector2.UP, {"open": [10.5], "cars": [], "strip": 3.5}, game.roads)
		force.blocks[0]._spikes.position = Vector3(6.0, 0.03, 90.5)
		game.set_physics_process(false)
		await snap("fleet-" + ("night" if time == 2 else "day"))
		game.set_physics_process(true)
		force.helicopter.retire()
		force.blocks[0].remove()
		for part in parts: part.free()
		# A covered bay.
		var bay: Vector2 = force.hideouts.places[0]
		var way: Vector2 = force.hideouts.ways[0]
		place(bay - way * 22.0 + Vector2(-way.y, way.x) * -6.0, atan2(-way.x, -way.y))
		game.player.visible = true
		await frames(3)
		await snap("cover-" + ("night" if time == 2 else "day"))
