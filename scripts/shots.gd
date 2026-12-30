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

func shot_replay() -> void:
	setting("traffic", 3)
	await roam(1)
	place(Vector2(3.5, 300), 0)
	key(KEY_W, true)
	await frames(260)
	key(KEY_A, true)
	await frames(30)
	key(KEY_A, false)
	key(KEY_W, false)
	game.pause_drive()
	game.command("page:replays")
	await frames(2)
	await snap("replay-list")
	game.interface._activate("last")
	var viewer = game.module("replay").viewer
	viewer.playing = false
	for view in viewer.VIEWS.size():
		viewer.seek(1.2 + view * 0.5)
		if viewer.VIEWS[view] == "Cinematic": viewer.seek(0.8)
		await frames(3)
		await snap("replay-" + viewer.VIEWS[view].to_lower())
		viewer.change_view(1)
	viewer.show_ui = false
	viewer.change_view(1)
	viewer.seek(1.7)
	await frames(3)
	await snap("replay-clean")
## Damage stages on each car, from the outside.
func shot_damage() -> void:
	setting("damage", 2)
	await roam(1)
	var condition = game.module("condition")
	for id in 5:
		game.profile.active = id
		game._prepare_car(id)
		place(Vector2(3.5, 200), 0)
		condition.reset_drive()
		for stage in [1, 2, 3]:
			var level = [0.0, 0.2, 0.5, 0.9][stage]
			game.player.sim.zones = PackedFloat32Array([level, level, level, level])
			game.player.sim.engine_wear = 0.8 if stage == 3 else 0.0
			game.player.sim.tires[0] = 0.0 if stage == 3 else 1.0
			await frames(50)
			game.command("photo")
			game.photo_info = false
			game.camera.orbit = 2.6 if stage != 2 else 3.6
			game.camera.elevation = 0.24
			game.camera.zoom = 5.0
			await frames(3)
			await snap("damage-%d-%d" % [id, stage])
			game.command("back")

func shot_stops() -> void:
	setting("damage", 2)
	setting("fuel", 1)
	for time in [1, 2]:
		await roam(time)
		for i in [0, 5, 1, 7]:
			var stop = game.module("condition").Stops.PLACES[i]
			var side: Vector2 = stop.side
			var way = Vector2(-side.y, side.x)
			game.player.sim.fuel = 0.4
			game.player.sim.zones[0] = 0.5
			place(stop.road + side * 6.0 - way * (22.0 if time == 2 else 0.0), atan2(-way.x, -way.y) + (0.5 if way.cross(side) > 0 else -0.5) * (-1.0 if time == 2 else 0.0))
			await frames(12)
			if time == 1:
				game.camera.orbit = 0.0
				game.camera.look_at_from_position(Vector3(stop.road.x - side.x * 9 + way.x * 9, 3.2, stop.road.y - side.y * 9 + way.y * 9), Vector3(stop.road.x + side.x * 16, 1.9, stop.road.y + side.y * 16))
				game.set_process(false)
			await snap("stop-%d-%d" % [time, i])
			game.set_process(true)

func shot_lamps() -> void:
	await roam(2)
	var lights = game.module("lights")
	for id in [0, 1, 2, 3, 4]:
		game.profile.active = id
		game.start_mode("free")
		game.lights_override = 1
		place(Vector2(3.5, 200), 0)
		lights.signals = 2
		lights.high = id % 2 == 0
		lights._phase = 0.0
		key(KEY_S, true)
		await frames(50)
		lights._phase = 0.0
		await frames(3)
		game.command("photo")
		game.photo_info = false
		for side in [2.7, 0.35]:
			game.camera.orbit = side
			game.camera.elevation = 0.2
			game.camera.zoom = 5.0
			await frames(2)
			await snap("lamps-%d-%s" % [id, "front" if side > 1 else "rear"])
		key(KEY_S, false)
		game.command("back")
## A fixed view with the instruments hidden, for comparing light and weather.
func still(p: Vector2, yaw: float, view: int = 0) -> void:
	place(p, yaw)
	game.hud_enabled = false
	game.hud.hide()
	game.message_time = 0.0
	game.camera.drive(0.0, view, false, false)
	await frames(2)

## The same corner at every setting of the clock, then in every kind of weather.
func shot_hours(hours := [18.1, 13.0, 23.0, 6.6, 9.2, 17.35, 18.95]) -> void:
	await roam(0)
	for hour in hours:
		game.climate.hour = hour
		game.climate.set_weather(0)
		await still(Vector2(-476.5, 265), 0)
		await snap("hour-%04.1f-coast" % hour)
		await still(Vector2(3.5, 200), 0)
		await snap("hour-%04.1f-town" % hour)

func shot_midnight() -> void: await shot_hours([23.0])
func shot_midday() -> void: await shot_hours([13.0])

func shot_weathers() -> void:
	await roam(0)
	for hour in [18.1, 13.0, 23.0]:
		for kind in game.Climate.WEATHER.size():
			game.climate.hour = hour
			game.climate.set_weather(kind)
			await still(Vector2(3.5, 200) if kind % 2 else Vector2(-476.5, 265), 0)
			await snap("weather-%02d-%d" % [hour, kind])

func shot_photo() -> void:
	setting("traffic", 3)
	await roam(1)
	place(Vector2(3.5, 300), 0)
	key(KEY_W, true)
	await frames(100)
	key(KEY_W, false)
	game.command("photo")
	var studio = game.module("photo")
	await frames(3)
	await snap("photo-plain")
	tap(KEY_TAB)
	studio.adjust("grid", 1)
	await frames(3)
	await snap("photo-panel")
	studio.adjust("grid", 1)
	game.photo_info = false
	studio.aperture = 7
	studio.adjust("filter", 0)
	await frames(3)
	await snap("photo-blur")
	studio.focus = 60.0
	studio.adjust("filter", 3)
	studio.adjust("exposure", 1)
	await frames(3)
	await snap("photo-sunset-far-focus")
	studio.adjust("filter", -1)
	studio.adjust("time", 3)
	studio.adjust("weather", 2)
	studio.adjust("car", 1)
	studio.adjust("camera", 1)
	await frames(3)
	await snap("photo-noir-rain-midnight")
	studio.adjust("reset", 1)
	studio.adjust("aperture", 6)
	studio.adjust("filter", 4)
	studio.adjust("size", 1)
	await frames(2)
	drawing(true)
	tap(KEY_ENTER)
	await frames(6)
	for name in DirAccess.get_files_at("user://photos"):
		var picture = Image.load_from_file("user://photos/" + name)
		print("SHOT large photo ", picture.get_size())
		picture.save_png(dest + "/photo-large.png")
	drawing(false)
	studio.adjust("reset", 1)
	game.command("back")
	await frames(3)
	await snap("photo-after")

## Two extra drivers join a game hosted by this process on 127.0.0.1.
func shot_online() -> void:
	const P = preload("res://net/protocol.gd")
	var guests := []
	var step := func(count: int) -> void:
		for i in count:
			await frames(1)
			for guest in guests:
				guest.poll(1.0 / 60.0)
				guest.drive({"gas": 0.6 if guest.sim and guest.sim.speed < 60.0 else 0.0})
	game.command("page:online")
	await frames(2)
	await snap("online-menu")
	game.command("page:online_host")
	await frames(2)
	await snap("online-host")
	var online = game.module("online")
	online.host("Harbor night", "", 8, false, 0)
	await step.call(40)
	for i in 2:
		var guest = load("res://net/client.gd").new(game.roads, load("res://net/enet_client.gd").new())
		var look: Dictionary = P.default_look()
		look.car = i + 1
		look.paint = [Color("e8b13a"), Color("2f7fd8")][i]
		guest.open("127.0.0.1", online.server.port, ["Mika", "Noor"][i], look)
		guests.append(guest)
	await step.call(60)
	key(KEY_W, true)
	await step.call(60)
	key(KEY_W, false)
	var ahead = online.room.find(online.client.id).sim
	for i in 2:
		var sim = online.room.find(guests[i].id).sim
		sim.place(ahead.pos + ahead.forward() * (14.0 + i * 12.0), ahead.yaw)
	await step.call(40)
	await snap("online-roam")
	guests[0].say("Race to the ridge?")
	game.command("page:lobby")
	await step.call(20)
	await snap("online-lobby-roam")
	game.interface._activate("mode")
	await step.call(30)
	guests[0].set_ready(true)
	await step.call(20)
	await snap("online-lobby")
	game.interface._activate("start")
	await step.call(70)
	await snap("online-countdown")
	key(KEY_W, true)
	await step.call(300)
	key(KEY_W, false)
	await snap("online-race")
	for guest in guests: guest.close()
	online.leave()
	await frames(3)
