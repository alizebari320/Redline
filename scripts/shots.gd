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
func shot_pages() -> void:
	setting("graphics", 0)
	game.profile.credits = 184500
	game.profile.xp = 9400
	for page in ["menu", "events", "career", "garage", "map", "controls", "page:driver"]:
		if page != "menu": game.command(page)
		await frames(14)
		await snap("page-" + page.replace("page:", ""))
		if page in ["events", "career", "page:driver"]:
			for i in 5 if page == "page:driver" else 3:
				game.interface._tab(1)
				await frames(2)
				await snap("page-%s-%d" % [page.replace("page:", ""), i + 1])
		if page != "menu": game.command("back")

func shot_flow() -> void:
	setting("graphics", 0)
	game.command("career")
	await frames(4)
	key(KEY_X, true)
	await frames(200)
	await snap("flow-story")
	key(KEY_ESCAPE, true)
	await frames(2)
	game.command("back")
	key(KEY_UP, true)
	key(KEY_ENTER, true)
	await frames(2)
	await snap("flow-confirm")
	key(KEY_ESCAPE, true)
	game.start_mode("circuit")
	await frames(6)
	await snap("flow-countdown")
	game.pause_drive()
	await frames(14)
	await snap("flow-pause")
	game.command("map")
	await frames(14)
	await snap("flow-map")
	game.command("back")
	game.command("resume")
	var career = game.module("career")
	career.launch("coast1")
	game.events.clock = 18.4
	game.events._end(true, "Won by 1.2 seconds")
	game._finish(true, 1400, "Won by 1.2 seconds", 18.4)
	await frames(14)
	await snap("flow-result")

func shot_portraits() -> void:
	setting("graphics", 0)
	game.command("career")
	await frames(14)
	var art = load("res://ui/portrait.gd")
	var sheet := Control.new()
	sheet.set_anchors_preset(Control.PRESET_FULL_RECT)
	game.interface.add_child(sheet)
	sheet.draw.connect(func():
		var i := 0
		for id: String in art.LOOKS:
			art.draw(sheet, id, Rect2(20 + (i % 5) * 250, 60 + i / 5 * 290, 236, 270))
			i += 1)
	sheet.queue_redraw()
	await frames(2)
	await snap("portraits")
	sheet.queue_free()

## Pictures of catalog cars alone, from the showroom camera.
func cars_only(ids: Array, views: Dictionary, looks: Array = [], time: int = 1) -> void:
	setting("graphics", 2)
	setting("time", time)
	setting("weather", 0)
	game.command("page:dealership")
	game.interface.hide()
	var room = game.module("showroom")
	room.aside = 0.0
	for i in ids.size():
		if looks.is_empty(): room.show_car(ids[i])
		else:
			game.profile.cars[ids[i]].custom = looks[i][0]
			game.profile.cars[ids[i]].tuning = looks[i][1] if looks[i].size() > 1 else {}
			room.show_car(ids[i])
		for view in views:
			room.turn = views[view][0]
			room.lift = views[view][1]
			room.reach = views[view][2]
			room._aim = Vector3(room.turn, room.lift, room.reach)
			await frames(3)
			await snap("fleet-%02d-%02d-%s" % [i if not looks.is_empty() else 0, ids[i], view])

const AROUND := {"front": [2.55, 0.17, 6.4], "rear": [0.55, 0.20, 6.4], "side": [PI / 2.0, 0.06, 7.4]}

func shot_fleet1() -> void: await cars_only(range(5, 11), AROUND)
func shot_fleet2() -> void: await cars_only(range(11, 18), AROUND)

const EXAMPLES := [
	[0, {"paint": "1b4fd6", "vinyl": 1, "vinyl_paint": "f4f4ee", "front": 2, "skirts": 1, "wide": 1, "spoiler": 3, "number": 27, "wheel": 12, "wheel_paint": "d5a020"}],
	[1, {"paint": "e8e8e2", "finish": 1, "vinyl": 3, "vinyl_paint": "d02020", "front": 3, "roof": 4, "bonnet": 2, "wide": 2, "tyre": 3, "wheel": 8, "number": 7}],
	[2, {"paint": "2d1650", "finish": 2, "pearl": "20d0c0", "bonnet": 3, "front": 1, "skirts": 2, "tint": 3, "glow": "a040ff"}, {"ride": -0.08, "camber": -5.0}],
	[3, {"paint": "f2a0c0", "finish": 3, "vinyl": 6, "vinyl_paint": "402060", "bonnet": 4, "wide": 1, "wheel": 4, "wheel_paint": "f0f0f0"}],
	[4, {"paint": "d0d4d8", "finish": 5, "spoiler": 4, "tint": 4}],
	[7, {"paint": "101216", "finish": 4, "vinyl": 2, "vinyl_paint": "c02020", "paint2": "c02020"}],
	[8, {"paint": "e9ecef", "vinyl": 8, "vinyl_paint": "1450c8", "paint2": "e02020", "number": 42}],
	[9, {"paint": "9a8f6a", "finish": 4, "vinyl": 7, "vinyl_paint": "4a4a30", "roof": 4, "lamp": 4}],
	[10, {"paint": "6b1a1a", "finish": 1, "vinyl": 4, "vinyl_paint": "e8e0d0", "plate": "HAY-1"}, {"ride": 0.12}],
	[11, {"paint": "101820", "finish": 2, "pearl": "c040ff", "glow": "40c0ff", "lamp": 3}],
	[15, {"paint": "302018", "finish": 6, "spoiler": 4, "tint": 5}],
	[17, {"paint": "d8d8dc", "vinyl": 10, "vinyl_paint": "2050c0", "front": 2}],
]

func shot_looks1() -> void: await examples(0, 6, 1)
func shot_looks2() -> void: await examples(6, 12, 1)
func shot_looks3() -> void: await examples(0, 12, 2)

func examples(from: int, to: int, time: int) -> void:
	var part := EXAMPLES.slice(from, to)
	await cars_only(part.map(func(e): return e[0]), {"front": AROUND.front}, part.map(func(e): return e.slice(1)), time)

## The dealership, workshop and customisation pages, and a test drive.
func shot_showroom() -> void:
	setting("graphics", 2)
	setting("time", 1)
	game.profile.credits = 90000
	game.command("page:dealership")
	var page = game.interface.custom()
	await frames(4)
	await snap("dealer-first")
	page.activate("filter", 1)
	page.activate("filter", 1)
	while page.filter != "muscle": page.activate("filter", 1)
	page.activate("car", 1)
	game.interface._refresh_page()
	game.module("showroom").next_mood()
	await frames(30)
	await snap("dealer-muscle")
	page._pay(game.garage_id)
	game.command("page:customize")
	page = game.interface.custom()
	await frames(6)
	await snap("custom-stock")
	for step in [["finish", 1], ["vinyl", 1], ["vinyl_paint", 4]]: page._step(step[0], step[1])
	page.draft.paint = "17307a"
	page._show()
	game.interface._refresh_page()
	await frames(30)
	await snap("custom-paint")
	page.section = "Body"
	for key in ["front", "skirts", "bonnet", "spoiler", "wide"]: page._step(key, 2)
	game.interface._refresh_page()
	game.interface.focus = 5
	await frames(40)
	await snap("custom-body")
	page.section = "Paint"
	page._begin_mix("paint")
	await frames(10)
	await snap("custom-mixer")
	page.activate("keep", 1)
	page._fit()
	game.command("page:tuning")
	page = game.interface.custom()
	game.interface.focus = 0
	await frames(20)
	await snap("tuning-parts")
	page.sheet_open = true
	page.preset = 0
	page.activate("preset", 1)
	game.interface._refresh_page()
	game.module("showroom").next_mood()
	await frames(20)
	await snap("tuning-setup")
	game.module("showroom").begin_test(16)
	await frames(200)
	key(KEY_W, true)
	await frames(120)
	await snap("test-drive")
	key(KEY_W, false)
	game.pause_drive()
	await frames(3)
	await snap("test-pause")
	game.interface.custom().activate("return", 1)
	await frames(30)
	await snap("test-return")

func shot_presets() -> void:
	for level in 4:
		await roam(0, 1, level)
		await still(Vector2(3.5, 200), 0)
		await snap("preset-%d-rain" % level)
		await roam(1, 0, level)
		await still(Vector2(-476.5, 265), 0)
		await snap("preset-%d-day" % level)

func shot_wetnight() -> void:
	await roam(2, 7)
	await still(Vector2(3.5, 200), 0)
	await snap("wetnight-town")
	await still(Vector2(-476.5, 265), 0)
	await snap("wetnight-coast")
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
		for pair in [["throttle", "gas"], ["brake", "brake"]]:
			Input.action_press(pair[0], driver.controls[pair[1]])
		Input.action_press("steer_right" if driver.controls.steer > 0 else "steer_left", absf(driver.controls.steer))
		Input.action_release("steer_left" if driver.controls.steer > 0 else "steer_right")
		await process_frame
		if game.traffic.heat == 0: break
		if i % 300 == 299: await snap("%s-%d" % [label, i / 60 + 1])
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

## Joins between areas built by different systems.
func shot_joins() -> void:
	await roam(1)
	for stop in [["east-gate", Vector2(470, -320), -PI / 2], ["east-road", Vector2(620, -320), -PI / 2]]:
		place(stop[1], stop[2])
		await frames(4)
		await snap("join-" + stop[0])

## Look along a road of the wider map from the driver's seat.
func road(label: String, p: Vector2, yaw: float, wait := 6) -> void:
	place(p, yaw)
	var world = game.module("streamer")
	for i in 600:
		await process_frame
		if world.settled(): break
	await frames(wait)
	await snap(label)

## The same spot from high above.
func above(label: String, p: Vector2, height: float, tilt := 0.0) -> void:
	place(p, 0.0)
	var world = game.module("streamer")
	for i in 600:
		await process_frame
		if world.settled(): break
	var eye := Camera3D.new()
	game.add_child(eye)
	eye.far = 6000
	eye.fov = 60
	eye.look_at_from_position(Vector3(p.x, height, p.y + height * tilt + 0.1), Vector3(p.x, 0, p.y))
	eye.current = true
	game.climate.atmosphere.fog_enabled = false
	await frames(2)
	await snap(label)
	game.climate.atmosphere.fog_enabled = true
	game.camera.current = true
	eye.free()

func shot_ring() -> void:
	await roam(1)
	await road("ring-east-gate", Vector2(470, 3.5), -PI / 2)
	await road("ring-under", Vector2(700, 3.5), -PI / 2)
	await road("ring-road", Vector2(810.8, 330), 0)
	await road("ring-tunnel", Vector2(-160, -1409), -PI / 2)
	await road("ring-inside", Vector2(100, -1409), -PI / 2)
	await road("ring-bay", Vector2(-989, 300), 0)
	await above("ring-interchange", Vector2(800, 0), 420, 0.6)
