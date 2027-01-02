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
	drawing(false) # nobody looks at the loading screen
	for i in 600:
		if game.world_ready: break
		await process_frame
	if not game.world_ready:
		print("RENDER: the game did not load")
		quit(1)
		return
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


## Joins between areas built by different systems.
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

func shot_cockpits() -> void:
	await roam(1)
	setting("camera", 1)
	var first := int(OS.get_environment("SHOT_FROM"))
	for id in range(first, mini(first + 5, game.profile.cars.size())): # a few at a time: each takes seconds to draw
		game.profile.active = id
		game.start_mode("free")
		place(Vector2(3.5, 200), 0)
		key(KEY_W, true)
		await frames(45)
		await snap("cockpit-%d-day" % id)
		key(KEY_W, false)

## Chase and cockpit of each car, as a phone draws them, for the contact sheet (scripts/contact-sheet.py).
## SHOT_CARS picks catalog numbers, SHOT_LEVEL the graphics preset, SHOT_TIME and SHOT_SPOT the scene.
func shot_fpp() -> void:
	var level := int(OS.get_environment("SHOT_LEVEL"))
	var spots := {"city": [Vector2(3.5, 200), 0.0], "bazaar": [Vector2(2860, 2130), PI * 0.5]}
	var spot: Array = spots.get(OS.get_environment("SHOT_SPOT"), spots.city)
	_phone(true)
	await roam(maxi(1, int(OS.get_environment("SHOT_TIME"))), 0, level)
	var ids := OS.get_environment("SHOT_CARS").split(",", false)
	if ids.is_empty(): ids = PackedStringArray(range(game.profile.cars.size()).map(func(i): return str(i)))
	for id in ids:
		game.profile.active = int(id)
		for view in range(6 if OS.has_environment("SHOT_ALL") else 2):
			setting("camera", view)
			game.start_mode("free")
			place(spot[0], spot[1])
			key(KEY_W, true)
			await frames(40)
			if view == 1 and OS.has_environment("SHOT_STEER"):
				key(KEY_D, true)
				await frames(20)
			await snap("fpp-%02d-%s" % [int(id), ["chase", "cockpit", "view2", "view3", "view4", "view5"][view]])
			key(KEY_D, false)
			key(KEY_W, false)
	_phone(false)

## Every cockpit in rain by day and by night, in a tunnel, uphill and downhill (SHOT_CARS=0,7,12).
func shot_cockpit_places() -> void:
	setting("graphics", 1)
	setting("camera", 1)
	var ids := OS.get_environment("SHOT_CARS").split(",", false)
	if ids.is_empty(): ids = PackedStringArray(range(game.profile.cars.size()).map(func(i): return str(i)))
	var only := OS.get_environment("SHOT_ONLY").split(",", false)
	setting("language", int(OS.get_environment("SHOT_BADINI")))
	for spot: Array in [["rain", 1, 1, Vector2(3.5, 200), 0.0], ["wetnight", 2, 1, Vector2(3.5, 200), 0.0], ["tunnel", 1, 0, Vector2(200, -1420), PI * 0.5],
			["uphill", 1, 0, Vector2(-160, 720), 2.77], ["downhill", 0, 0, Vector2(4765, 2360), PI]]:
		if not only.is_empty() and spot[0] not in only: continue
		setting("time", spot[1])
		setting("weather", spot[2])
		for id in ids:
			game.profile.active = int(id)
			game.start_mode("free")
			if spot[2]: game.climate.wet = 1.0
			place(spot[3], spot[4])
			key(KEY_W, true)
			await frames(45)
			await snap("place-%02d-%s" % [int(id), spot[0]])
			key(KEY_W, false)

func shot_cockpit_detail() -> void:
	await roam(2, 1)
	setting("camera", 1)
	game.profile.active = 0
	game.start_mode("free")
	place(Vector2(3.5, 200), 0)
	key(KEY_W, true)
	await frames(80)
	await snap("cockpit-night-rain")
	key(KEY_D, true)
	await frames(25)
	await snap("cockpit-turn")
	key(KEY_D, false)
	key(KEY_W, false)

func shot_cockpit_look() -> void:
	await roam(1)
	setting("camera", 1)
	place(Vector2(3.5, 200), 0)
	for look in [["left", KEY_KP_4], ["right", KEY_KP_6], ["down", KEY_KP_2], ["up", KEY_KP_8]]:
		key(look[1], true)
		await frames(50)
		await snap("cockpit-look-" + look[0])
		key(look[1], false)
		await frames(20)

func shot_cameras() -> void:
	await roam(1)
	for view in [2, 3, 4, 5, 6]:
		setting("camera", view)
		place(Vector2(3.5, 200), 0)
		key(KEY_W, true)
		await frames(60)
		await snap("camera-%d" % view)
		if view == 6:
			for shot in [1, 2]:
				game.camera._shot_left = 0.0001
				await frames(40)
				await snap("camera-6-%d" % shot)
		key(KEY_W, false)

func shot_cockpit_damage() -> void:
	await roam(2)
	setting("camera", 1)
	setting("damage", 2)
	game.profile.active = 2
	game.start_mode("free")
	place(Vector2(3.5, 200), 0)
	game.player.sim.zones[0] = 0.9
	game.player.sim.tires[0] = 0.0
	game.player.sim.engine_wear = 0.7
	await frames(170)
	await snap("cockpit-damage-dome")
	key(KEY_KP_4, true)
	await frames(40)
	await snap("cockpit-look-left")
	key(KEY_KP_4, false)
	key(KEY_KP_6, true)
	await frames(50)
	await snap("cockpit-look-right")
	key(KEY_KP_6, false)

## A fixed view with the instruments hidden, for comparing light and weather.
func still(p: Vector2, yaw: float, view: int = 0) -> void:
	place(p, yaw)
	game.hud_enabled = false
	game.hud.hide()
	game.message_time = 0.0
	game.camera.drive(0.0, view, false, false)
	await frames(2)

## The eastern loop of Badinan Coast, as a phone draws it. SHOT_LEVEL is the graphics preset.
func shot_east() -> void:
	_phone(true)
	await roam(1, 0, int(OS.get_environment("SHOT_LEVEL")))
	for spot: Array in [["avenue", "kn_w", "kn_1"], ["centre", "kn_c", "kn_2"], ["seaside", "kn_sc", "kn_s2"], ["corner", "kn_n1", "kn_1"], ["malta", "kq_s", "kq_m"], ["garden", "kq_w", "kq_m"], ["gara", "kq_n", "kg_v"], ["old", "bz_w", "bz_e"]]:
		var plan = load("res://world/plan.gd").NODES
		if not plan.has(spot[1]) or not plan.has(spot[2]): continue
		var line: PackedVector2Array = game.roads.route(Vector2(plan[spot[1]].x, plan[spot[1]].z), Vector2(plan[spot[2]].x, plan[spot[2]].z))
		var i := clampi(line.size() / 3, 1, line.size() - 2)
		var way := line[i].direction_to(line[i + 1])
		place(line[i] + Vector2(-way.y, way.x) * 3.0, atan2(-way.x, -way.y))
		await frames(60)
		await snap("east-" + spot[0])
	_phone(false)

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
	for hour in [13.0, 23.0]:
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
	game.profile.xp = 9400
	for page in ["menu", "events", "career", "garage", "map", "controls", "settings", "page:driver"]:
		if page != "menu": game.command(page)
		await frames(14)
		await snap("page-" + page.replace("page:", ""))
		if page in ["events", "career", "settings", "page:driver"]:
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
	game.events.finish(true, "Won by 1.2 seconds")
	game._finish(true, game.activity.result_text if game.activity and game.activity.result_text else "Time up", 18.4)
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

## Rebuild the garage atlas with check-render.py DEST --shots thumbnails.
## Render each car once, isolated from the city and from player customisation.
func shot_thumbnails() -> void:
	const Dress = preload("res://vehicles/customization.gd")
	const Profile = preload("res://profile.gd")
	var stock := Profile.new()
	var view := SubViewport.new()
	view.size = Vector2i(768, 384)
	view.own_world_3d = true
	view.transparent_bg = true
	view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	root.add_child(view)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.environment = Environment.new()
	cam.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	cam.environment.ambient_light_color = Color("e0eeff")
	cam.environment.ambient_light_energy = 0.85
	view.add_child(cam)
	for light in [[Vector3(5, 7, -3), 1.65, "fff4e6"], [Vector3(-3, 4, 5), 2.1, "c0e0ff"]]:
		var sun := DirectionalLight3D.new()
		view.add_child(sun)
		sun.look_at_from_position(light[0], Vector3.ZERO)
		sun.light_energy = light[1]
		sun.light_color = Color(light[2])
	setting("time", 1)
	await frames(5)
	var atlas := Image.create_empty(6 * 256, ceili(stock.cars.size() / 6.0) * 128, false, Image.FORMAT_RGBA8)
	for id in stock.cars.size():
		var car := Dress.build(id, stock.cars[id], stock.paint(id))
		view.add_child(car)
		var dims := Dress.dimensions(id)
		var target := Vector3.UP * dims.w * 0.49
		cam.look_at_from_position(target + Vector3(5.6, 1.85, -4.1), target)
		cam.size = maxf(dims.y * 0.85 + dims.x * 0.65, dims.w + 1.05) * 1.07
		await process_frame # or the first picture is taken from where the camera was made
		view.render_target_update_mode = SubViewport.UPDATE_ONCE
		drawing(true)
		await RenderingServer.frame_post_draw
		var picture := view.get_texture().get_image()
		picture.convert(Image.FORMAT_RGBA8)
		picture.resize(256, 128, Image.INTERPOLATE_LANCZOS)
		picture.fix_alpha_edges()
		atlas.blit_rect(picture, Rect2i(0, 0, 256, 128), Vector2i(id % 6 * 256, id / 6 * 128))
		car.free()
	view.free()
	assert(atlas.save_webp(dest + "/cars.webp", true, 0.94) == OK)
	print("SHOT cars.webp ", stock.cars.size(), " vehicles ", atlas.get_size())
	captures += 1


## Project actual vertices into the menu's design space, including the wheels.
func _check_car_view(report := true) -> void:
	var bounds := Rect2()
	var first := true
	var ui = game.interface
	for part: MeshInstance3D in [game.body.shell] + game.body.wheels:
		for surface in part.mesh.get_surface_count():
			var points: PackedVector3Array = part.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]
			for point in points:
				var at: Vector2 = (game.camera.unproject_position(part.to_global(point)) - ui.inset) / ui.unit
				bounds = Rect2(at, Vector2.ZERO) if first else bounds.expand(at)
				first = false
	var info := "%s %s bounds %s to %s" % [ui.page, ui.P.NAMES[game.garage_id], bounds.position.round(), bounds.end.round()]
	if report: print("NOTE ", info)
	assert(ui.custom().CAR_VIEW.grow(2.0).encloses(bounds), "Car overlaps menu controls: " + info)
	assert(bounds.size.y >= 110.0 and bounds.size.x >= 130.0, "Car preview is too small: " + info)


func shot_framing() -> void:
	const Platform = preload("res://mobile/platform.gd")
	Platform.forced = 1
	Platform.forced_insets = Vector4(54, 0, 14, 20)
	var ui = game.interface
	ui.touch = true
	ui._layout()
	for page in ["garage", "page:dealership"]:
		game.command(page)
		for id in game.profile.cars.size():
			game.module("showroom").show_car(id)
			ui._refresh_page()
			for turn in [2.48, 0.0, PI * 0.5]:
				if ui.page == "garage": game.camera.cinema = (turn - 2.48) / 0.185
				else:
					game.module("showroom").turn = turn
					game.module("showroom")._aim.x = turn
				await frames(2)
				_check_car_view(false)
		await snap("framing-" + ui.page)
		game.back_to_menu()
	Platform.forced_insets = Vector4(-1, -1, -1, -1)
	Platform.forced = -1
	print("ASSERT ", game.profile.cars.size(), " cars, two menus, three views and asymmetric safe area")


func shot_trial() -> void:
	const Catalog = preload("res://vehicles/catalog.gd")
	const Dress = preload("res://vehicles/customization.gd")
	const Cars = preload("res://cars.gd")
	const Platform = preload("res://mobile/platform.gd")
	assert(Catalog.Extra.DATA.size() == 3)
	assert(game.profile.collection() == range(Catalog.collection_size()))
	assert(game.module("career").counter("cars") == Catalog.collection_size())
	print("ASSERT Preview cars are excluded from the release collection")
	Platform.forced = 1
	game.interface.touch = true
	game.interface._layout()
	for entry: Dictionary in Catalog.Extra.DATA:
		var id := Catalog.index_of(entry.id)
		assert(id >= 18 and game.profile.cars[id].owned)
		assert(id not in game.profile.collection())
		var stock: Dictionary = game.profile.cars[id]
		var paint: Color = game.profile.paint(id)
		var looks := Dress.clean(id, {"number": 13, "plate": "PREVIEW", "roof": 1, "wheel_paint": "ffcc11"})
		assert(looks.number == -1 and looks.plate == "" and looks.roof == 0)
		assert(Dress.keys_in("Body", id).is_empty() and Dress.offered(id, "wheel_paint"))
		var levels := []
		for level in 4:
			var car = Dress.build(id, stock, paint, level)
			assert(car.wheels.size() == 4 and car.shell.mesh.get_surface_count() == 1)
			assert(car.shell.get_surface_override_material(0) == car.finish)
			levels.append(car.shell.mesh.surface_get_array_index_len(0))
			var triangles: int = car.shell.mesh.surface_get_array_index_len(0) / 3
			for wheel in car.wheels:
				triangles += wheel.mesh.surface_get_array_index_len(0) / 3
				assert(absf(wheel.position.y - entry.wheel_radius) < 0.035)
				assert(absf((wheel.transform * wheel.mesh.get_aabb()).position.y) < 0.055)
			assert(triangles <= [7000, 16000, 27000, 39000][level])
			assert(absf(car.wheels[2].position.z - car.wheels[0].position.z - entry.wheelbase) < 0.08)
			var arrays: Array = car.shell.mesh.surface_get_arrays(0)
			var lamps := {}
			for k in arrays[Mesh.ARRAY_VERTEX].size():
				var p: Vector3 = arrays[Mesh.ARRAY_VERTEX][k]
				var tag := roundi(arrays[Mesh.ARRAY_TEX_UV][k].x)
				if tag == 4 and p.z > 0 or tag == 6 and p.z < 0: lamps[Vector2i(tag, signi(roundi(p.x * 100)))] = true
			for tag in [4, 6]:
				for side in [-1, 1]: assert(lamps.has(Vector2i(tag, side)), entry.id + " missing lamps")
			var original: Array = car.wheels.map(func(w): return w.mesh)
			Dress.restyle(car, id, stock, looks, paint)
			for i in 4: assert(car.wheels[i].mesh == original[i])
			Dress.restyle(car, id, stock, Dress.clean(id, {"wheel": 1}), paint)
			for i in 4: assert(car.wheels[i].mesh != original[i])
			Dress.restyle(car, id, stock, Dress.clean(id, {}), paint)
			for i in 4: assert(car.wheels[i].mesh == original[i])
			Cars.animate(car, 1.25, .25, true, true, -1.0, false)
			assert(absf(car.wheels[0].rotation.x) > 1.0 and absf(car.wheels[1].rotation.y) > .1)
			print("ASSERT ", entry.title, " graphics ", level, ": ", triangles, " triangles, four wheels, lamps")
			car.free()
		setting("graphics", 1)
		game.command("garage")
		game.garage_action("car", id - game.garage_id)
		game.interface._refresh_page()
		game.interface.audit = []
		await frames(20)
		await snap("garage-" + entry.id)
		_check_car_view()
		var ui = game.interface
		var track: Rect2 = ui.custom().strip.TRACK
		var labels: Array = ui.audit.filter(func(item): return track.encloses(item[1])).map(func(item): return item[0])
		assert(labels.size() == 6 and entry.title in labels, "Missing Garage caption: " + str(labels))
		assert(ui._hints.any(func(hint): return hint[1] == "extra_V"))
		var sound = game.effects._sound
		ui._activate("extra_V")
		for i in 900:
			if sound._running: break
			await process_frame
		assert(sound._running and sound._cylinders == entry.cylinders and is_equal_approx(sound._pitch, entry.voice_pitch))
		assert((sound._turbo > 0) == (entry.cylinders == 16))
		print("ASSERT ", entry.title, ": Garage engine ", sound._kit, ", turbo stage ", sound._turbo)
		game.command("page:dealership")
		assert(not sound._running and game.module("showroom")._rev < 0.0)
		ui._activate("extra_V")
		await frames(30)
		assert(sound._running and sound._cylinders == entry.cylinders)
		await snap("dealer-" + entry.id)
		_check_car_view()
		assert(ui.audit.any(func(item): return item[0] == entry.title.to_upper()), "Missing Dealership title: " + entry.title)
		ui.audit = null
		game.command("back")
		game.garage_action("equip", 1)
		assert(game.profile.active == id)
		var saved = game.Profile.new()
		saved.restore()
		assert(saved.active == id and saved.cars[id].owned and saved.paint(id) == paint)
		game.back_to_menu()
		game.start_mode("free")
		place(Vector2(3.5, 200.0), 0)
		Input.action_press("throttle")
		await frames(110)
		Input.action_release("throttle")
		assert(game.player.speed > 10 and game.player.car_id == id)
		await snap("drive-" + entry.id)
		setting("camera", 1)
		await frames(4)
		assert(game.camera.dashboard.visible and game.camera.dashboard._nose.get_surface_override_material(0) == game.body.finish)
		await snap("cockpit-" + entry.id)
		game.pause_drive()
		game.command("settings")
		var pos: Vector2 = game.player.pos
		for level in [3, 0, 2, 1]:
			setting("graphics", level)
			assert(game.body.shell.mesh.surface_get_array_index_len(0) == levels[level])
			assert(game.player.pos == pos and game.player.car_id == id)
		game.command("back")
		game.command("resume")
		await frames(3)
		assert(game.camera.dashboard.visible and game.camera.dashboard._nose.get_surface_override_material(0) == game.body.finish)
		setting("camera", 0)
		print("ASSERT ", entry.title, ": original rims, save, drive, cockpit and paused graphic changes")
		game.back_to_menu()
	Platform.forced = -1


func shot_picker() -> void:
	const Platform = preload("res://mobile/platform.gd")
	Platform.forced = 1
	var ui = game.interface
	ui.touch = true
	ui._layout()
	setting("graphics", 1)
	for page in ["garage", "page:dealership", "settings"]:
		game.command(page)
		await frames(22)
		await snap("picker-" + ui.page)
		if page != "settings": _check_car_view()
		if page == "settings":
			ui._tab(ui.custom().shown().find("audio"))
			ui._move(1)
			await frames(3)
			await snap("picker-audio")
		game.back_to_menu()
	Platform.forced = -1


## The game as a phone shows it. Use --size 1600x720, 1280x720 or 1280x960.
func _phone(on: bool) -> void:
	const Platform = preload("res://mobile/platform.gd")
	Platform.forced = int(on) if on else -1
	Platform.forced_insets = Vector4(48, 0, 20, 14) if on else Vector4(-1, -1, -1, -1)
	game.interface.touch = on
	game.interface._layout()
	game.module("touch").refresh()


func finger(index: int, on: String, pressed := true) -> void:
	var touch = game.module("touch")
	var event := InputEventScreenTouch.new()
	event.index = index
	event.position = touch._targets()[on].get_center() if pressed else Vector2.ZERO
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func shot_thumbs() -> void:
	_phone(true)
	for look: Array in [["day", 1, 0], ["night", 2, 1], ["sunset", 0, 0]]:
		await roam(look[1], look[2], 1)
		place(Vector2(-476.5, 265) if look[0] != "night" else Vector2(3.5, 200), 0)
		await frames(40)
		await snap("touch-%s-rest" % look[0])
		finger(0, "steer_left")
		finger(1, "gas")
		await frames(70)
		await snap("touch-%s-held" % look[0])
		finger(1, "gas", false)
		finger(0, "steer_left", false)
		finger(1, "brake")
		await frames(20)
		await snap("touch-%s-brake" % look[0])
		finger(1, "brake", false)
		if look[0] == "day":
			finger(2, "more")
			finger(2, "more", false)
			await frames(4)
			await snap("touch-more")
			setting("gearbox", 2)
			setting("camera", 1)
			game.start_mode("free")
			finger(1, "gas")
			await frames(60)
			await snap("touch-manual-cockpit")
			finger(1, "gas", false)
			setting("gearbox", 0)
			setting("camera", 0)
			game.start_mode("circuit")
			for i in 400:
				await process_frame
				if game.game_state == "drive": break
			finger(1, "gas")
			await frames(90)
			await snap("touch-race")
			finger(1, "gas", false)
	_phone(false)


## The speedometer with everything on, by camera, gearbox and text size.
func shot_dial() -> void:
	_phone(true)
	setting("damage", 2)
	setting("fuel", 1)
	for look: Array in [["plain", 0, 0, 1, 1], ["full", 0, 2, 2, 1], ["manual", 0, 2, 1, 0], ["large", 0, 0, 2, 3], ["inside", 1, 2, 2, 1], ["van", 0, 0, 1, 1]]:
		game.profile.active = 13 if look[0] == "van" else 0
		for pair: Array in [["camera", look[1]], ["gearbox", look[2]], ["hud_detail", look[3]], ["hud_scale", look[4]]]: setting(pair[0], pair[1])
		await roam(1, 0, 0)
		place(Vector2(3.5, 200), 0)
		game.player.sim.tires[1] = 0.2 if look[3] == 2 else 1.0
		game.module("lights").signals = 2
		game.module("career").speak("tomas", "You brake where I accelerate. Keep doing that.")
		finger(1, "gas")
		await frames(40)
		await snap("dial-" + look[0])
		finger(1, "gas", false)
	_phone(false)


func shot_phone_pages() -> void:
	_phone(true)
	setting("graphics", 1)
	for page in ["menu", "garage", "page:dealership", "settings", "pause", "page:touch_layout", "controls"]:
		if page == "pause":
			game.start_mode("free")
			await frames(10)
			game.pause_drive()
		elif page != "menu": game.command(page)
		await frames(22)
		await snap("phone-" + game.interface.page)
		if page == "settings":
			for i in game.interface.custom().shown().size() - 1:
				game.interface._tab(1)
				await frames(2)
				await snap("phone-settings-%d" % (i + 1))
		if page != "menu": game.back_to_menu()
	_phone(false)


func shot_desk() -> void:
	setting("weather", 0)
	await roam(1, 0, 1)
	key(KEY_W, true)
	await frames(130)
	await snap("desk-free")
	setting("camera", 1)
	await frames(30)
	await snap("desk-cockpit")
	setting("camera", 0)
	setting("hud_detail", 2)
	setting("fuel", 1)
	game.start_mode("circuit")
	for i in 400:
		await process_frame
		if game.game_state == "drive": break
	await frames(150)
	await snap("desk-race")
	key(KEY_W, false)
	game.back_to_menu()
	game.command("settings")
	for i in game.interface.custom().shown().size():
		await frames(3 if i else 20)
		await snap("desk-settings-%d" % i)
		game.interface._tab(1)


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
func shot_dealer() -> void:
	var page = _shop("dealership")
	while page.filter != "muscle": page.activate("filter", 1)
	game.interface._refresh_page()
	await _settled("dealer")
	game.profile.cars[6].custom = {"paint": "17307a", "vinyl": 1}
	page.activate("deal", 1)
	game.interface._refresh_page()
	game.module("showroom").mood = 2
	game.module("showroom")._light()
	await _settled("dealer-owned")


## The lighting moods, on a pale car at night.
func shot_moods() -> void:
	_shop("dealership")
	setting("time", 2)
	game.interface.hide()
	var room = game.module("showroom")
	room.show_car(11)
	setting("graphics", 0)
	for i in 3:
		room.next_mood()
		await _settled("mood-%d" % room.mood)


func shot_customize() -> void:
	var page = _shop("customize")
	page.draft.merge({"paint": "17307a", "vinyl": 1, "vinyl_paint": "ff7a1a", "front": 2, "skirts": 1, "spoiler": 3, "wide": 1}, true)
	page._show()
	game.interface._refresh_page()
	await _settled("custom-paint")
	page.section = "Body"
	game.interface._refresh_page()
	game.interface.focus = 5
	await _settled("custom-body")
	page.section = "Paint"
	page._begin_mix("paint")
	await _settled("custom-mixer")


func shot_workshop() -> void:
	var page = _shop("tuning")
	await _settled("workshop-parts")
	game.interface._tab(1)
	page.activate("preset", 1)
	game.interface._refresh_page()
	await _settled("workshop-setup")


func _shop(name: String):
	setting("graphics", 1)
	setting("time", 1)
	game.command("page:" + name)
	return game.interface.custom()


## The camera glides to its place without drawing every step.
func _settled(name: String) -> void:
	for i in 60: game.module("showroom")._process(1.0 / 30.0)
	if game.interface.visible: await frames(12) # the workshop measures once the selection rests
	await snap(name)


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
## Police pursuits, each staged with the units of its heat level already close, then
## left to run. Heat 3 and up also show a closure as it comes into view.
func _pursuits(levels: Array, time: int) -> void:
	await roam(time, 0, int(OS.get_environment("SHOT_GRAPHICS")) if OS.has_environment("SHOT_GRAPHICS") else 2)
	var driver = load("res://vehicles/ai_driver.gd").new()
	driver.setup(game.roads, game.player.sim.spec, {}, 0.5)
	driver.sim = game.player.sim
	driver.speed_limit = 27.0
	var force = game.traffic.police
	for level: int in levels:
		var label := "police%d-%s" % [level, "night" if time == 2 else "day"]
		game.traffic.reset()
		force.random.seed = 40 + level
		place(Vector2(3.5, 130), 0)
		driver.follow(PackedVector2Array([Vector2(0, 130), Vector2(0, -320)]))
		game.player.velocity = Vector2.UP * 25.0
		force.start(level)
		for i in force.units.size():
			var sim = force.units[i].ai.sim
			sim.place(Vector2(-3.5 + 7.0 * (i % 3), 143.0 + 9.0 * i), 0.0)
			sim.velocity = Vector2.UP * 26.0
		if level == 5:
			force.helicopter.launch(Vector2(-6, 185), 60.0)
			force.helicopter._altitude = 24.0
			force._sighted(game.player.pos)
		if level > 2: force._set_block(force.blocks[0], preload("res://police/units.gd").HEAT[level])
		for i in 130:
			driver.controls = driver._drive(1.0 / 60.0, [])
			Input.action_press("throttle", driver.controls.gas)
			Input.action_press("steer_right" if driver.controls.steer > 0 else "steer_left", absf(driver.controls.steer))
			Input.action_release("steer_left" if driver.controls.steer > 0 else "steer_right")
			if i == 100: Input.action_press("look_back")
			await process_frame
		await snap(label)
		for action in ["throttle", "steer_left", "steer_right", "look_back"]: Input.action_release(action)
		var wall = force.blocks[0]
		if wall.active:
			place(wall.center + wall.way * -30.0, atan2(-wall.way.x, -wall.way.y))
			await frames(4)
			await snap(label + "-roadblock")

func shot_police1() -> void: await _pursuits([1], 1)
func shot_police1n() -> void: await _pursuits([1], 2)
func shot_police2() -> void: await _pursuits([2], 1)
func shot_police2n() -> void: await _pursuits([2], 2)
func shot_police3() -> void: await _pursuits([3], 1)
func shot_police3n() -> void: await _pursuits([3], 2)
func shot_police4() -> void: await _pursuits([4], 1)
func shot_police4n() -> void: await _pursuits([4], 2)
func shot_police5() -> void: await _pursuits([5], 1)
func shot_police5n() -> void: await _pursuits([5], 2)

## The fleet and its equipment, parked in front of the camera.
func shot_fleet() -> void: await _fleet(1)
func shot_fleetn() -> void: await _fleet(2)

func _fleet(time: int) -> void:
	const Units = preload("res://police/units.gd")
	const Models = preload("res://police/models.gd")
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
## Look along a road of the wider map from the driver's seat.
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

## Look along a road of the wider map from the driver's seat.
func shot_ring() -> void:
	await roam(1)
	await road("ring-east-gate", Vector2(470, 3.5), -PI / 2)
	await road("ring-under", Vector2(700, 3.5), -PI / 2)
	await road("ring-road", Vector2(810.8, 330), 0)
	await road("ring-tunnel", Vector2(-160, -1409), -PI / 2)
	await road("ring-inside", Vector2(100, -1409), -PI / 2)
	await road("ring-bay", Vector2(-989, 300), 0)
	await above("ring-interchange", Vector2(800, 0), 420, 0.6)

## One look at the high-contrast overlay under pursuit.
func shot_contrast() -> void:
	setting("graphics", 0)
	setting("contrast", 1)
	setting("colors", 1)
	game.start_mode("free")
	game.traffic.start_pursuit(3)
	await frames(24)
	await snap("hud-contrast")

func shot_hud() -> void:
	setting("graphics", 0)
	setting("fuel", 1)
	setting("damage", 2)
	setting("hud_detail", 2)
	game.profile.record("tips")["drive"] = true
	game.start_mode("circuit")
	await frames(200)
	key(KEY_W, true)
	await frames(260)
	game.module("career").speak("tomas", "You brake where I accelerate. Keep doing that.")
	game.module("career").notify("ACHIEVEMENT", "Off the Line", "gold")
	await frames(30)
	await snap("hud-race")
	key(KEY_W, false)
	game.start_mode("highway")
	await frames(230)
	key(KEY_W, true)
	await frames(200)
	await snap("hud-highway")
	key(KEY_W, false)
	game.start_mode("free")
	game.player.sim.tires[1] = 0.2
	game.player.sim.fuel = 0.1
	game.player.sim.engine_temp = 121.0
	game.module("lights").signals = 2
	game.module("coach").reset_drive()
	game.module("coach")._rest = 0.0
	game.traffic.start_pursuit(3)
	await frames(24)
	await snap("hud-free")
	setting("colors", 1)
	setting("contrast", 1)
	game.start_mode("free")
	game.nav.navigate(game.player.pos + Vector2(260, -330))
	await frames(40)
	game.module("guide").distance = 120.0
	game.module("career").speak("gps", "Turn right in 120 m onto Harbor Tunnel.")
	await frames(6)
	await snap("hud-guide")
	setting("colors", 0)
	setting("contrast", 0)
	game.start_mode("parking")
	await frames(220)
	await snap("hud-parking")
	game.back_to_menu()
	game.command("settings")
	setting("fullscreen", 1)
	await frames(8)
	await snap("flow-keep-screen")

## Badini: every kind of page, by touch and by keyboard (scripts/check-render.py --shots badini,badinitouch).
func shot_badini() -> void: await _badini(false)
func shot_badinitouch() -> void:
	load("res://mobile/platform.gd").forced = 1
	await _badini(true)

## The tab with the essentials, also in the largest text, and the words on the dial.
func shot_badinidial() -> void:
	load("res://mobile/platform.gd").forced = 1
	var ui = game.interface
	setting("graphics", 0)
	setting("language", 1)
	game._apply_settings()
	for size in [0, 2]:
		setting("text_size", size)
		ui._layout()
		ui.touch = true
		game.command("settings")
		ui.touch = true
		await frames(14)
		await snap("badini-essentials-%d" % size)
		ui._move(ui.panel.size() - 1)
		await frames(14)
		await snap("badini-essentials-%d-end" % size)
		game.back_to_menu()
	setting("text_size", 0)
	game.start_mode("free")
	await frames(60)
	game.set_process(false)
	game.set_physics_process(false)
	for word: Array in [["shift", {"gearbox": 1}], ["limit", {"limiter": true}], ["drift", {"drift": 0.7, "rpm": 4600.0}]]:
		var state: Dictionary = game.hud._state.duplicate()
		state.merge({"gear": 3, "rpm": 7590.0, "redline": 7600.0, "speed": 128.0, "drift": 0.0, "limiter": false, "gearbox": 0}, true)
		state.merge(word[1], true)
		game.hud.update_hud(state)
		await frames(2)
		await snap("badini-dial-" + word[0])
	game.set_process(true)
	game.set_physics_process(true)

func _badini(touch: bool) -> void:
	var ui = game.interface
	var name := "badini-touch-" if touch else "badini-"
	setting("graphics", 0)
	setting("language", 1)
	game._apply_settings()
	game.profile.xp = 9400
	ui._layout()
	ui.touch = touch
	for page in ["menu", "events", "career", "garage", "settings", "controls", "map", "driver", "customize", "tuning", "dealership", "estate", "multiplayer", "online_host", "bindings", "touch_layout"]:
		if page == "touch_layout" and not touch: continue
		if page != "menu": game.command(page if page in ["events", "career", "garage", "settings", "controls", "map"] else "page:" + page)
		ui.touch = touch
		await frames(14)
		await snap(name + page)
		if page in ["settings", "driver", "customize", "tuning"]:
			ui._tab(1)
			await frames(2)
			await snap(name + page + "-2")
		game.back_to_menu()
	game.command("career")
	ui._activate("story")
	await frames(200)
	await snap(name + "story")
	game.back_to_menu()
	ui.confirm("Quit the game?", "Your progress is saved first.", "Quit", func(): pass)
	await frames(3)
	await snap(name + "question")
	ui.close_dialog()
	setting("fuel", 1)
	setting("damage", 2)
	setting("hud_detail", 2)
	game.profile.record("tips")["drive"] = true
	game.start_mode("circuit")
	await frames(200)
	key(KEY_W, true)
	await frames(200)
	key(KEY_W, false)
	game.module("career").speak("tomas", "You brake where the road tells you not to.")
	game.module("career").notify("ACHIEVEMENT", "Off the Line", "gold")
	await frames(20)
	await snap(name + "race")
	game.pause_drive()
	ui.touch = touch
	await frames(14)
	await snap(name + "pause")
	game._finish(true, game.activity.result_text if game.activity and game.activity.result_text else "Time up", 18.4)
	ui.touch = touch
	await frames(14)
	await snap(name + "result")
	game.start_mode("free")
	game.player.sim.fuel = 0.1
	game.player.sim.engine_temp = 121.0
	game.module("coach").reset_drive()
	game.module("coach")._rest = 0.0
	game.traffic.start_pursuit(3)
	await frames(30)
	await snap(name + "chase")
	game.start_mode("free")
	game.nav.navigate(game.player.pos + Vector2(260, -330))
	await frames(40)
	game.module("guide").distance = 120.0
	game.module("career").speak("gps", "Turn right in 120 m onto Harbour Way.")
	await frames(6)
	await snap(name + "guide")
	game.pause_drive()
	game.command("photo")
	game.module("photo").open = true
	ui.touch = touch
	await frames(4)
	await snap(name + "photo")
	game.command("back")
	game.module("replay").watch()
	ui.touch = touch
	await frames(4)
	await snap(name + "replay")

## Two extra drivers join a game hosted by this process on 127.0.0.1.
func shot_online() -> void:
	const P = preload("res://net/protocol.gd")
	var guests := []
	# Also while a picture is taken: a guest that falls silent loses its place.
	var drive := func() -> void:
		for guest in guests:
			guest.poll(1.0 / 60.0)
			guest.drive({"gas": 0.6 if guest.sim and guest.sim.speed < 60.0 else 0.0})
	var step := func(count: int) -> void: await frames(count)
	process_frame.connect(drive)
	game.command("page:multiplayer")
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
		look.custom = P.Dress.clean(look.car, [{"finish": 3, "vinyl": 1, "number": 7, "spoiler": 3}, {"finish": 5, "glow": "20c0ff"}][i])
		guest.open("127.0.0.1", online.server.port, ["Mika", "Noor"][i], look)
		guests.append(guest)
	await step.call(60)
	key(KEY_W, true)
	await step.call(60)
	key(KEY_W, false)
	var ahead = online.room.find(online.client.id).sim
	for i in 2:
		var sim = online.room.find(guests[i].id).sim
		sim.place(ahead.pos + ahead.forward() * (9.0 + i) + ahead.forward().orthogonal() * (i * 6.0 - 3.0), ahead.yaw)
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
	process_frame.disconnect(drive)
	for guest in guests: guest.close()
	online.leave()
	await frames(3)


## What each part of the map asks of the renderer; the figures are printed with each picture.
func shot_cost() -> void:
	await roam(1)
	game.traffic.set_density(0.0)
	for stop in [["city", Vector2(3.5, 200), 0.0], ["linden", Vector2(1010, 3.5), -PI / 2], ["harbour", Vector2(-655, 990), 0.0], ["sands", Vector2(-545, 2190), 0.0]]:
		await road("cost-" + stop[0], stop[1], stop[2])

## Every kind of ordinary vehicle, from the front and the back, and what a busy road looks like.
func shot_traffic() -> void:
	await roam(1)
	game.traffic.set_density(0.0)
	place(Vector2(3.5, 300), 0)
	var Bodies = preload("res://world/bodies.gd")
	for kind in range(1, 6):
		for side in 2:
			var body := MeshInstance3D.new()
			body.mesh = Bodies.shell(kind, side)
			game.add_child(body)
			body.position = Vector3(-7 + kind * 3.5, 0, 284 - side * 13)
			body.rotation.y = PI * side
			var lamp := MeshInstance3D.new()
			lamp.mesh = Bodies.lamp(kind, side * 2)
			body.add_child(lamp)
	var eye := Camera3D.new()
	game.add_child(eye)
	eye.look_at_from_position(Vector3(-8, 6, 296), Vector3(4, 0.5, 277))
	eye.fov = 55
	eye.current = true
	await frames(3)
	await snap("traffic-bodies")
	eye.free()
	game.camera.current = true
	game.traffic.set_density(1.0)
	await road("traffic-ring", Vector2(810.8, 500), 0)
	await frames(200)
	await snap("traffic-ring-later")

## Dealerships and service stops outside the original city, and the map page.
func shot_services() -> void:
	await roam(1)
	game.traffic.set_density(0.0)
	await road("services-dealer", Vector2(1128, 6), -PI / 2 + 0.6)
	await road("services-fuel", Vector2(1225, 3), -PI / 2 - 0.4)
	await road("services-sands", Vector2(-790, 2200), -PI / 2 - 0.35)
	game.set_destination(Vector2(-545, 2190))
	game.command("map")
	await frames(3)
	await snap("services-map")

## Property signs, a hidden tag and the property page.
func shot_estate() -> void:
	await roam(1)
	var estate = game.module("estate")
	for id: String in ["eastgate"]:
		var spot: Dictionary = estate._spots[id]
		var way: Vector2 = Vector2(spot.out.y, -spot.out.x)
		place(spot.road + spot.out * (spot.half - 4.0) - way * 13.0, atan2(-way.x, -way.y))
		await frames(40)
		await snap("estate-" + id)
	var at := Vector2(estate._tags[1].x, estate._tags[1].z)
	var way: Vector2 = game.roads.direction_of(game.roads.segment_at(at))
	place(at - way * 14.0, atan2(-way.x, -way.y))
	await frames(40)
	await snap("estate-tag")
	game.back_to_menu()
	game.command("page:estate")
	for i in 3:
		await frames(12)
		await snap("estate-page-%d" % i)
		game.interface.custom().tab(1)
		game.interface._build()
## People on the pavements and a crossing, by day and at night.
func shot_people() -> void:
	setting("pedestrians", 3)
	await roam(1)
	var people = game.module("people")
	await road("people-street", Vector2(3.5, 185), 0)
	var eye := Camera3D.new()
	game.add_child(eye)
	eye.look_at_from_position(Vector3(12, 1.9, 172), Vector3(17, 1.0, 150))
	eye.fov = 50
	eye.current = true
	# Bring a few of them into the picture.
	var leg = null
	for id in people.ways.near(Vector2(15.7, 150), 20.0):
		var l = people.ways.legs[id]
		if not l.crossing and absf(l.line[0].x - 15.7) < 0.2 and absf(l.line[-1].x - 15.7) < 0.2: leg = l
	for i in 7:
		var person = people.walkers[i]
		person.leg = leg
		person.forth = i % 2 == 0
		person.i = 1 if person.forth else 0
		person.pause = 0.0
		person.pos = Vector3(15.7, 0.16, 164.0 - i * 2.6)
		person.drift = -0.7 + i * 0.23
	await frames(8)
	await snap("people-close")
	eye.free()
	game.camera.current = true

## The multi-storey car park from the street, on a ramp, on a middle floor and on the roof.
func shot_garage() -> void:
	await roam(1)
	game.traffic.set_density(0.0)
	await road("garage-street", Vector2(-172, 757), deg_to_rad(-20))
	var net = game.roads.net
	for stop in [["floor", 1, 20.0], ["ramp", 1, 70.0], ["roof", 3, 15.0]]:
		for link in net.links:
			if link.garage == stop[1] and (link.kind == 8) == (stop[0] == "ramp"):
				var at: Array = net.along(link, stop[2])
				place(Vector2(at[0].x, at[0].z), atan2(-at[1].x, -at[1].y))
				game.player.sim.segment = game.roads._legacy + int(at[2])
				await frames(6)
				await snap("garage-" + stop[0])

## Junctions with stop signs, seen from the car that has to stop.
func shot_stop() -> void:
	await roam(1)
	game.traffic.set_density(0.0)
	var net = game.roads.net
	var shown := 0
	for joint in net.joints:
		for id in joint.halt:
			if shown == 2 or net.links[id].length < 60.0: continue
			var arm: Array = joint.arms.filter(func(a): return a[0] == id)[0]
			var d: Vector2 = net.bearing(arm)
			var link = net.links[id]
			await road("stop-%d" % shown, joint.pos + d * ((link.trim_b if arm[1] else link.trim_a) + 13.0) + d.orthogonal() * 3.4, atan2(d.x, d.y))
			print("STOP ", joint.pos, " ", link.name)
			shown += 1
			break

## An ambulance and a fire engine on a call, passing cars that have moved aside.
func shot_rescue() -> void:
	await roam(1)
	const Bodies = preload("res://world/bodies.gd")
	var traffic = game.traffic
	traffic.set_density(0.0)
	place(Vector2(1300, 3.4), -PI * 0.5)
	traffic.set_density(4.0 / 32.0)
	var lane = traffic._network.sites_near(Vector2(1300, 3.4), 12.0).filter(func(site): return site.lane.entry.x > 0.9)[0].lane
	var warm := false
	for shot in [0, 0, 1]: # the first round only loads what the scene needs
		var k := 0
		for car in traffic.civilians():
			traffic._plan(car, lane)
			traffic._dress(car)
			car.kind = [Bodies.AMBULANCE + shot, Bodies.CAR, Bodies.TAXI, Bodies.VAN][k]
			car.siren = k == 0
			for i in 5: car.lamps[i].mesh = Bodies.lamp(car.kind, i) if i < 3 or k == 0 else null
			if car.kind != Bodies.CAR: car.shell.mesh = Bodies.shell(car.kind, 1)
			car.distance = lane.path.get_closest_offset(Vector2(1300, 3.4)) + [13.0 - shot * 2.0, 15.0, 32.0, 48.0][k]
			car.pos = lane.path.sample_baked(car.distance)
			car.heading = lane.entry
			car.offset = -1.8 if k == 0 else 1.8
			car.speed = 6.0
			k += 1
		traffic.steady = true
		await frames(4)
		if warm: await snap(["rescue-ambulance", "rescue-fire"][shot])
		warm = true

func shot_canyon() -> void:
	await roam(1)
	game.traffic.set_density(0.0)
	await road("canyon-arch", Vector2(3440, 8), deg_to_rad(-45))
	await road("canyon-walls", Vector2(3946, -580), deg_to_rad(-102))
	await road("canyon-south", Vector2(3881, 33), deg_to_rad(-157))
	await above("canyon-above", Vector2(3850, -100), 620, 0.7)

func shot_linden() -> void:
	await roam(1)
	await road("linden-avenue", Vector2(1010, 3.5), -PI / 2)
	await road("linden-street", Vector2(1180, -157.7), -PI / 2)
	await road("linden-lane", Vector2(1402.3, 250), 0)
	await road("eastgate-avenue", Vector2(520, 3.5), -PI / 2)
	await above("linden-above", Vector2(1330, 0), 330, 0.7)
	await above("eastgate-above", Vector2(600, 0), 330, 0.7)

func shot_harbour() -> void:
	await roam(1)

	await road("market-street", Vector2(80, 763.5), -PI / 2)
	await road("harbour-quay", Vector2(-1187.7, 1250), 0)
	await road("harbour-dock", Vector2(-720, 757.7), PI / 2)
	await road("harbour-foundry", Vector2(-640, 1002.3), -PI / 2)
	await above("harbour-above", Vector2(-900, 1050), 480, 0.7)
	await above("market-above", Vector2(80, 760), 400, 0.7)

func shot_sands() -> void:
	await roam(1)
	await road("sands-promenade", Vector2(-1002.3, 2150), PI)
	await road("sands-lane", Vector2(-542.3, 2060), PI)
	await road("sands-south", Vector2(-860, 2617.7), PI / 2 + 0.35)
	await above("sands-above", Vector2(-760, 2320), 480, 0.7)
	await road("airport-departures", Vector2(1000, 1725), -PI / 2 - 0.5)
	await road("airport-perimeter", Vector2(1800, 2550), -PI / 2 + 0.6)
	await above("airport-above", Vector2(1300, 1900), 560, 0.7)

func shot_country() -> void:
	await roam(1)
	await road("vale-road", Vector2(2150, -4), -PI / 2)
	await road("vale-track", Vector2(2400, 230), PI)
	await road("vale-circuit", Vector2(1560, 1000), 0)
	await above("vale-above", Vector2(2500, 300), 620, 0.7)
	await above("circuit-above", Vector2(1700, 1050), 420, 0.7)

func shot_corvus() -> void:
	await roam(1)
	await road("corvus-pass", Vector2(1440, -1210), -PI / 2 + 0.3)
	await road("corvus-lookout", Vector2(1862, -1930), PI / 2)
	await road("northwood-road", Vector2(150, -1963), PI / 2)
	await road("cape-lookout", Vector2(-780, -1172), PI / 2)
	await above("corvus-above", Vector2(1550, -1500), 760, 0.7)
	await above("northwood-above", Vector2(-300, -1600), 700, 0.7)
	await above("bay-above", Vector2(-1000, -150), 420, 0.9)


## The wider map in one light: suburb, market, forest, hills, farmland and coast.
func _regions(time: int, weather: int, label: String) -> void:
	await roam(time, weather)
	await road(label + "-suburb", Vector2(1260, -320), -PI / 2, 2)
	await road(label + "-market", Vector2(3.5, 900), PI, 2)
	await road(label + "-farm", Vector2(2700, 25), -PI / 2, 2)
	await road(label + "-hills", Vector2(1100, -960), -PI / 2, 2)
	await road(label + "-beach", Vector2(-660, 2200), PI / 2, 2)
	await road(label + "-highway", Vector2(810.8, 330), 0, 2)

func shot_regionsday() -> void: await _regions(1, 0, "day")
func shot_regionsnight() -> void: await _regions(2, 0, "night")

## Everything that flies: smoke, spray, rain, flames and sparks, by day and night.
func shot_effects() -> void:
	for time in [1, 2]:
		var hour := "day" if time == 1 else "night"
		await roam(time)
		place(Vector2(3.5, 300), 0)
		await frames(4)
		game.player.sim.velocity = Vector2(6, -16)
		key(KEY_W, true)
		key(KEY_SPACE, true)
		await frames(26)
		await snap("fx-smoke-" + hour)
		key(KEY_SPACE, false)
		place(Vector2(3.5, 300), 0)
		game.player.sim.velocity = Vector2(0, -40)
		key(KEY_SHIFT, true)
		await frames(40)
		await snap("fx-nitro-" + hour)
		game.effects.cue("crash")
		await frames(5)
		await snap("fx-sparks-" + hour)
		key(KEY_SHIFT, false)
		setting("weather", 6)
		place(Vector2(3.5, 300), 0)
		game.player.sim.velocity = Vector2(0, -36)
		await frames(50)
		await snap("fx-rain-" + hour)
		setting("camera", 1)
		await frames(40)
		await snap("fx-cockpit-" + hour)
		setting("camera", 0)
		key(KEY_W, false)

func shot_compare() -> void:
	for level in [0, 2]:
		await roam(1, 0, level)
		await still(Vector2(-476.5, 265), 0)
		await snap("compare-%d" % level)

func shot_joins() -> void:
	await roam(1)
	for stop in [["east-gate", Vector2(470, -320), -PI / 2], ["east-road", Vector2(620, -320), -PI / 2]]:
		place(stop[1], stop[2])
		await frames(4)
		await snap("join-" + stop[0])

func road(label: String, p: Vector2, yaw: float, wait := 6) -> void:
	# Halfway along the nearest road, facing the way asked for.
	place(game.roads.closest(p), yaw)
	var world = game.module("streamer")
	for i in 600:
		await process_frame
		if world.settled(): break
	await frames(wait)
	await snap(label)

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

func shot_smoke() -> void:
	await roam(1)
	place(Vector2(3.5, 300), 0)
	await frames(4)
	game.player.sim.velocity = Vector2(0, -27)
	key(KEY_W, true)
	key(KEY_A, true)
	key(KEY_SPACE, true)
	await frames(48)
	await snap("smoke-slide")
	print("NOTE drift ", game.player.drift, " wheelspin ", game.player.sim.wheelspin)
	key(KEY_SPACE, false)
	key(KEY_A, false)
	for link in game.roads.net.links:
		if link.kind != load("res://world/plan.gd").DIRT: continue
		var i: int = link.first + link.count / 2 if "count" in link else link.first + 3
		var way: Vector2 = game.roads.net.dirs[i]
		await road("smoke-dirt-still", game.roads.net.points[i], atan2(-way.x, -way.y), 2)
		game.player.sim.velocity = way * 24.0
		await frames(40)
		await snap("smoke-dust")
		print("NOTE surface ", game.player.sim.surface, " speed ", game.player.speed)
		break
	key(KEY_W, false)


## The train on its bridge, an airliner on the runway, boats in the bay, the crane.
func shot_skyline() -> void:
	await roam(1)
	var sky = game.module("skyline")
	for view: Array in [["train", 60.0, Vector2(-1000, 100), Vector3(-1150, 34, 60), Vector3(-1075, 20, 180)],
			["station", 5.0, Vector2(-1000, 420), Vector3(-1130, 27, 415), Vector3(-1075, 15, 470)],
			["takeoff", 186.0, Vector2(1000, 1900), Vector3(960, 12, 2050), Vector3(700, 22, 2160)],
			["boats", 100.0, Vector2(-490, 0), Vector3(-560, 9, -60), Vector3(-760, 2, -40)],
			["crane", 30.0, Vector2(440, 640), Vector3(385, 14, 640), Vector3(438, 18, 704)]]:
		place(view[2], 0.0)
		game.module("streamer").arrive()
		await frames(6)
		sky.clock = view[1]
		sky._pose()
		game.set_process(false)
		game.camera.look_at_from_position(view[3], view[4])
		for node in game.find_children("*", "CanvasLayer", true, false): node.hide()
		await frames(3)
		await snap("skyline-" + view[0])
		game.set_process(true)

## Works from the driver's seat, a crash on the shoulder, and a camera going off.
func _roadside(time: int) -> void:
	await roam(time, 0, int(OS.get_environment("SHOT_GRAPHICS")) if OS.has_environment("SHOT_GRAPHICS") else 2)
	var label := "night" if time == 2 else "day"
	var side = game.module("roadside")
	var site = side.works.sites[2]
	var spot: Array = side.works.at(site, -26.0, -7.0)
	await road("works-" + label, spot[0], atan2(-spot[1].x, -spot[1].y), 40)
	spot = side.works.at(site, 18.0, -6.0)
	await road("plant-" + label, spot[0], atan2(-spot[1].x, -spot[1].y) - 0.12, 10)
	spot = side.works.at(site, -side.works.APPROACH - 9.0, 0.5)
	await road("signs-" + label, spot[0], atan2(-spot[1].x, -spot[1].y), 10)
	for near in game.traffic.network.sites_near(site.zone.pos, 400.0):
		var place: Dictionary = side.incidents.shoulder(near.lane, near.distance)
		if place.is_empty(): continue
		side.incidents.place(place, "crash")
		side._share()
		await road("crash-" + label, place.pos + place.way * -31.0 + Vector2(place.way.y, -place.way.x) * 3.5, atan2(-place.way.x, -place.way.y), 40)
		break
	var view: Dictionary = side.cameras.spots.northgate
	await road("camera-" + label, view.pos + view.way * 18.0 + Vector2(-view.way.y, view.way.x) * 7.0, atan2(view.way.x, view.way.y), 10)

func shot_roadside() -> void: await _roadside(1)
func shot_roadsiden() -> void: await _roadside(2)
## Short check of the features that differ most between the renderers.
func shot_renderer() -> void:
	await roam(2, 6, 3)
	place(Vector2(3.5, 300), 0)
	game.player.sim.velocity = Vector2(0, -36)
	key(KEY_W, true)
	await frames(20)
	key(KEY_SHIFT, true)
	await frames(20)
	await snap("renderer-ultra-rain")
	key(KEY_SHIFT, false)
	key(KEY_W, false)
	await roam(0, 2, 3)
	await still(Vector2(-476.5, 265), 0)
	await snap("renderer-ultra-fog")
	await roam(1, 0, 1)
	await road("renderer-medium-tunnel", Vector2(100, -1409), -PI / 2, 2)
	await road("renderer-medium-farm", Vector2(2700, 25), -PI / 2, 2)
	setting("time", 2)
	await road("renderer-medium-suburb", Vector2(1260, -320), -PI / 2, 2)

## Touch controls: driving, extra buttons, a manual gearbox, and the pages that arrange them.
func shot_touch() -> void:
	const Platform = preload("res://mobile/platform.gd")
	Platform.forced = 1
	Platform.forced_insets = Vector4(60, 0, 0, 0)
	var touch = game.module("touch")
	touch._pad = false
	await roam(1, 0, 1)
	place(Vector2(3.5, 200), 0)
	for spot: Array in [[0, "steer_left"], [1, "gas"], [2, "nitro"]]:
		var event := InputEventScreenTouch.new()
		event.index = spot[0]
		event.position = touch.view.get_viewport().get_final_transform() * (touch.rects[spot[1]] as Rect2).get_center()
		event.pressed = true
		Input.parse_input_event(event)
	await frames(60)
	await snap("touch-drive")
	touch.release_all()
	touch._popup(true)
	await snap("touch-more")
	touch._popup(false)
	setting("gearbox", 2)
	setting("touch_opacity", 4)
	await frames(40)
	await snap("touch-manual")
	setting("contrast", 1)
	setting("touch_size", 4)
	await snap("touch-large")
	setting("contrast", 0)
	setting("touch_size", 2)
	setting("touch_opacity", 2)
	setting("gearbox", 0)
	game.pause_drive()
	game.command("page:touch_layout")
	await snap("touch-layout")
	Input.set_gravity(Vector3(3.0, -8.0, -5.0))
	game.interface._activate("tilt")
	await frames(30)
	await snap("touch-tilt")
	Input.set_gravity(Vector3.ZERO)
	Platform.forced = -1
	Platform.forced_insets = Vector4(-1, -1, -1, -1)

## The phone version, with a camera cutout on the left: check-render.py --size 1280x590.
func shot_touchui() -> void:
	const Platform = preload("res://mobile/platform.gd")
	Platform.forced = 1
	Platform.forced_insets = Vector4(60, 0, 30, 20)
	var ui = game.interface
	ui.touch = true
	ui._layout()
	setting("graphics", 0)
	game.back_to_menu()
	await frames(6)
	await snap("touch-menu")
	for page: String in ["events", "settings", "garage", "map"]:
		game.command(page)
		await frames(12)
		await snap("touch-" + page)
		game.back_to_menu()
	game.command("garage")
	game.command("page:customize")
	await frames(20)
	await snap("touch-customize")
	game.back_to_menu()
	game.module("coach").reset_drive()
	game.start_mode("free")
	game.nav.navigate(game.player.pos + Vector2(260, -330))
	game.module("coach")._rest = 0.0
	await frames(40)
	await snap("touch-drive")
	game.command("photo")
	game.module("photo").open = true
	await frames(6)
	await snap("touch-photo")
	Platform.forced = -1
	Platform.forced_insets = Vector4(-1, -1, -1, -1)
