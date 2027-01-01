extends SceneTree
## Cars on a plain floor, without the city: quick before and after pictures.
##   xvfb-run -a godot --path . --audio-driver Dummy --script res://scripts/car-studio.gd -- DEST CARS VIEWS [LEVEL] [night]
## CARS is a list of catalog indices ("0,4") or "all" ("police" is the patrol car);
## VIEWS a list of front, side, rear, top, face, tail, near, far, seat, left, right, wheel.
## Prints triangles and surfaces per car. Each car becomes one sheet.

const SIZE := Vector2i(960, 540)

var catalog
var dress
var cars


func _initialize() -> void:
	catalog = load("res://vehicles/catalog.gd")
	dress = load("res://vehicles/customization.gd")
	cars = load("res://cars.gd")
	_run.call_deferred()


func _light(night: bool) -> void:
	var g := RenderingServer
	var day := {"sky_zenith": Vector3(0.05, 0.16, 0.42), "sky_horizon": Vector3(0.42, 0.56, 0.72), "sky_glow": Vector3(0.10, 0.09, 0.07), "sky_sun": Vector3(0.5, 0.62, -0.6).normalized(),
		"sky_light": Vector3(1.0, 0.95, 0.86) * 1.6, "sky_overcast": 0.15, "lamp_power": 0.0, "world_night": 0.0}
	var dark := {"sky_zenith": Vector3(0.006, 0.010, 0.030), "sky_horizon": Vector3(0.03, 0.045, 0.09), "sky_glow": Vector3.ZERO, "sky_sun": Vector3(0.5, -0.6, -0.6).normalized(),
		"sky_light": Vector3(0.10, 0.13, 0.20), "sky_overcast": 0.1, "lamp_power": 2.0, "world_night": 1.0}
	var now: Dictionary = dark if night else day
	for key: String in now: g.global_shader_parameter_set(key, now[key])
	var air := Environment.new()
	air.background_mode = Environment.BG_COLOR
	air.background_color = Color("07090d") if night else Color("7d8a98")
	air.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	air.ambient_light_color = Color("5068a8") if night else Color("dfe9f6")
	air.ambient_light_energy = 0.12 if night else 0.55
	air.tonemap_mode = Environment.TONE_MAPPER_AGX
	air.tonemap_exposure = 1.0
	var world := WorldEnvironment.new()
	world.environment = air
	root.add_child(world)
	for row in ([[Vector3(5, 6, -4), 1.5, Color("fff1de"), true], [Vector3(-5, 3, 4), 0.35, Color("bcd6ff"), false]] if not night else [[Vector3(3, 6, 2), 0.12, Color("a9c2ff"), false]]):
		var sun := DirectionalLight3D.new()
		root.add_child(sun)
		sun.look_at_from_position(row[0], Vector3.ZERO)
		sun.light_energy = row[1]
		sun.light_color = row[2]
		sun.shadow_enabled = row[3]
		sun.directional_shadow_max_distance = 30.0
	var floor_mesh := PlaneMesh.new()
	floor_mesh.size = Vector2(60, 60)
	var tarmac := StandardMaterial3D.new()
	tarmac.albedo_color = Color("3b4046")
	tarmac.roughness = 0.9
	var ground := MeshInstance3D.new()
	ground.mesh = floor_mesh
	ground.material_override = tarmac
	root.add_child(ground)
	# Something to look at from the driver's seat.
	var road := Node3D.new()
	road.name = "Road"
	root.add_child(road)
	for i in 14:
		var dash := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(0.14, 0.01, 3.0)
		dash.mesh = box
		var white := StandardMaterial3D.new()
		white.albedo_color = Color("e7e9ea")
		dash.material_override = white
		dash.position = Vector3(1.6, 0.01, -6.0 - i * 7.0)
		road.add_child(dash)
		for s in [-6.5, 7.5]:
			var wall := MeshInstance3D.new()
			var block := BoxMesh.new()
			block.size = Vector3(5.0, 4.0 + (i * 5 % 7), 6.0)
			wall.mesh = block
			var tint := StandardMaterial3D.new()
			tint.albedo_color = Color.from_hsv(0.08 + 0.03 * (i % 5), 0.22, 0.55)
			wall.material_override = tint
			wall.position = Vector3(s * 1.6, block.size.y * 0.5, -6.0 - i * 7.0)
			road.add_child(wall)


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var dest: String = args[0]
	var ids := []
	if args[1] == "all": ids = range(catalog.size())
	else: for text in args[1].split(","): ids.append(-1 if text == "police" else int(text))
	var views := args[2].split(",")
	var level := int(args[3]) if args.size() > 3 and args[3].is_valid_int() else 1
	var night := "night" in args
	_light(night)
	var stage := SubViewport.new()
	stage.size = SIZE
	stage.msaa_3d = Viewport.MSAA_4X
	stage.own_world_3d = false
	stage.world_3d = root.world_3d
	stage.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(stage)
	var cam := Camera3D.new()
	stage.add_child(cam)
	cam.make_current()
	for id: int in ids:
		var name: String = "patrol" if id < 0 else catalog.DATA[id].id
		var clock := Time.get_ticks_usec()
		var paint := Color("e6192d") if id < 0 else Color([Color("d8232f"), Color("1f6fe0"), Color("22262e"), Color("18b9a0"), Color("e0a021"), Color("e8ecef")][id % 6])
		var car: Node3D
		if id < 0: car = cars.build(5, paint, 0, false, true, false)
		elif level < 0: car = cars.build(cars.model(id), paint, 0, false, false)
		else: car = dress.build(id, {"wheel": 0, "custom": {}}, paint, level)
		clock = Time.get_ticks_usec() - clock
		root.add_child(car)
		var triangles := 0
		var draws := 0
		for part: MeshInstance3D in car.find_children("*", "MeshInstance3D", true, false):
			if part.mesh is PlaneMesh: continue
			for s in part.mesh.get_surface_count():
				draws += 1
				var index: Variant = part.mesh.surface_get_arrays(s)[Mesh.ARRAY_INDEX]
				triangles += index.size() / 3
		print("CAR %s level %d: %d triangles, %d surfaces, %.1f ms" % [name, level, triangles, draws, clock / 1000.0])
		cars.animate(car, 0.4, 0.0, night, night, -1.0, false)
		var size: Vector4 = Vector4(0.99, 2.34, 0.86, 1.43) if id < 0 else dress.dimensions(id)
		var cabin: Node3D = null
		var across := 2 if views.size() > 1 else 1
		var sheet := Image.create_empty(SIZE.x * across, SIZE.y * ceili(views.size() / float(across)), false, Image.FORMAT_RGBA8)
		for i in views.size():
			var view := views[i]
			var mid := Vector3(0, size.w * 0.46, 0)
			cam.fov = 32.0
			cam.near = 0.05
			var l := size.y
			var inner := view in ["seat", "left", "right", "down"]
			if inner and cabin == null:
				cabin = dress.cockpit(id, {"custom": {}})
				car.add_child(cabin)
				_wake(cabin, id, car)
			car.visible = true
			for child in car.get_children(): if child is Node3D and child != cabin: child.visible = not inner
			if cabin: cabin.visible = inner
			root.get_node("Road").visible = inner
			match view:
				"front": cam.look_at_from_position(mid + Vector3(-l * 1.5, 0.95, -l * 2.3), mid + Vector3(0, -0.02, 0))
				"side": cam.look_at_from_position(mid + Vector3(-l * 2.9, 0.3, 0.0), mid)
				"rear": cam.look_at_from_position(mid + Vector3(l * 1.5, 1.05, l * 2.3), mid)
				"top": cam.look_at_from_position(mid + Vector3(-l * 0.9, l * 1.9, -l * 0.9), mid)
				"face": cam.look_at_from_position(mid + Vector3(0.0, 0.2, -l * 2.6), mid)
				"tail": cam.look_at_from_position(mid + Vector3(0.0, 0.3, l * 2.6), mid)
				"near": cam.look_at_from_position(mid + Vector3(-1.9, 0.25, -l - 0.9), mid + Vector3(-0.35, -0.05, -l * 0.62))
				"far": cam.look_at_from_position(mid + Vector3(-9, 4, -20), mid)
				"wheel": cam.look_at_from_position(Vector3(-size.x - 1.5, 0.55, -l * 0.25), Vector3(-size.x, 0.36, -l * 0.62))
				_:
					cam.fov = 66.0
					cam.near = 0.052
					var eye: Vector3 = cabin.eye
					var aim: Vector3 = {"seat": Vector3(0, -0.10, -1), "left": Vector3(-1, -0.12, -0.55), "right": Vector3(1, -0.14, -0.55), "down": Vector3(0, -0.65, -1)}[view]
					cam.look_at_from_position(eye, eye + aim)
			for k in 3: await process_frame
			await RenderingServer.frame_post_draw
			var picture := stage.get_texture().get_image()
			picture.convert(Image.FORMAT_RGBA8)
			sheet.blit_rect(picture, Rect2i(Vector2i.ZERO, SIZE), Vector2i(i % across * SIZE.x, i / across * SIZE.y))
		sheet.save_png("%s/%s%s.png" % [dest, name, "-night" if night else ""])
		car.free()
	quit()


class NoRoads:
	var edges := []
	var nodes := []


## What vehicles/cabin.gd does every frame, for a car that stands still.
func _wake(cabin: Node3D, id: int, car: Node3D) -> void:
	var spec = catalog.spec(maxi(id, 0))
	cabin._gauges.setup(cabin.look, NoRoads.new())
	if not cabin._modelled.is_empty() and car.get_meta("level") > "1": cabin.get_node("Cabin").mesh = load("res://vehicles/bodies/imported.gd").mesh(cabin._model, "cabin-fine")
	cabin._cut_nose(car.shell)
	cabin._gauges.show_state({"speed": 128.0, "unit": "km/h", "dial": 320.0, "rpm": spec.redline * 0.68, "redline": spec.redline, "gear": 4, "fuel": 0.7, "temp": 0.5,
		"boosting": false, "g": 0.2, "signals": 0, "lit": false, "high": false, "lamps": true, "handbrake": false, "engine_warning": false, "flat": false, "low_fuel": false,
		"abs_off": false, "tc_off": false, "pos": Vector2.ZERO, "yaw": 0.0, "route": [], "clock": "18:30", "note": "", "place": "Port Azure"})
	cabin._screens.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	cabin._set_mirrors(0)
