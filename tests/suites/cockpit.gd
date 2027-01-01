extends RefCounted
## Cabins for every catalog car, their instruments, and all camera views.

const Cars = preload("res://cars.gd")
const Catalog = preload("res://vehicles/catalog.gd")
const Camera = preload("res://camera_rig.gd")
const Settings = preload("res://core/settings.gd")
const DT := 1.0 / 60.0


func run(t) -> void:
	_cabins(t)
	_own_cabins(t)
	await _views(t)


func _cabins(t) -> void:
	var spent := 0
	for id in Catalog.size():
		var spec = Catalog.spec(id)
		var before := Time.get_ticks_msec()
		var cabin = Cars.cockpit(Catalog.DATA[id].model)
		spent = maxi(spent, Time.get_ticks_msec() - before)
		var box: AABB = cabin.get_node("Cabin").mesh.get_aabb()
		box.position.y += cabin.position.y
		var fits: bool = box.end.x <= spec.half_width + 0.06 and box.end.y < cabin.roof_height() and -box.position.z < spec.half_length and box.end.z < spec.half_length
		t._check(fits, "%s: the cabin fits inside the car %s" % [spec.title, box])
		var wheel: Vector3 = cabin.get_node("SteeringWheel").position
		var cluster: Vector3 = cabin.get_node("Cluster").position
		var eye: Vector3 = cabin.eye - cabin.position
		# Production road cars here have the driver on the left. The wheel is ahead of the driver.
		var seated: bool = eye.x < 0.0 and absf(wheel.x - eye.x) < 0.01
		t._check(seated and eye.y < cabin.roof_height() - 0.1 and wheel.z < eye.z - 0.3 and cluster.z < wheel.z, "%s: seat, wheel and instruments are in order" % spec.title)
		var down := atan2(eye.y - cluster.y, eye.z - cluster.z)
		t._check(down > 0.15 and down < 0.60, "%s: the instruments are in view (%.0f degrees down)" % [spec.title, rad_to_deg(down)])
		cabin.free()
	t._check(spent < 400, "a cabin builds without a long wait: %d ms" % spent)


## Cars built from an artist's model of a real car show the cabin of that very model. Version 2.3
## gave the E30 a shared dashboard, and the M4 and the Tesla a cabin without pillars, roof or mirrors,
## while every check above passed.
func _own_cabins(t) -> void:
	var imported = load("res://vehicles/bodies/imported.gd")
	for model: int in imported.DATA:
		if not imported.DATA[model].get("real_wheel", false): continue
		var id: String = imported.DATA[model].id
		var info: Dictionary = imported.info(model)
		t._check(info.has("steering") and info.has("panes"), "%s: has measurements of its own cabin" % id)
		if not info.has("panes"): continue
		var cabin = Cars.cockpit(model)
		var mesh: Mesh = cabin.get_node("Cabin").mesh
		t._check(mesh == imported.mesh(model, "cabin"), "%s: the cabin is its own, not the shared dashboard" % id)
		var shell: TriangleMesh = mesh.generate_triangle_mesh()
		var nose: TriangleMesh = imported.mesh(model, "nose").generate_triangle_mesh()
		var hit := func(from: Vector3, way: Vector3) -> bool: return not shell.intersect_ray(from, way).is_empty()
		for rise: float in [-0.045, 0.0, 0.055]: # every seat height
			var eye: Vector3 = cabin.eye + Vector3.UP * rise
			var road := ""
			for x in range(-16, 37, 4):
				for y in [-5, -2, 1, 4]:
					var way := Vector3(tan(deg_to_rad(x)), tan(deg_to_rad(y)), -1.0).normalized()
					var mirror := Vector3(0, info.panes.mirror[0][1] - 0.02, info.panes.mirror[0][2]) - eye
					if absf(x - rad_to_deg(atan2(mirror.x, -mirror.z))) < 16.0 and y > 0: continue
					if hit.call(eye, way) or not nose.intersect_ray(eye, way).is_empty(): road += " %d/%d" % [x, y]
			t._check(road == "", "%s: the road is in clear view from seat height %.3f%s" % [id, rise, road])
			t._check(hit.call(eye, Vector3.UP), "%s: a roof over the driver" % id)
			t._check(hit.call(eye, Vector3.DOWN) and hit.call(eye, Vector3(-1, -0.45, -0.2).normalized()) and hit.call(eye, Vector3(1, -0.45, -0.2).normalized()), "%s: seat and both doors" % id)
			var pillars := 0
			for side: float in [-1.0, 1.0]:
				for x in range(18, 75, 2):
					if hit.call(eye, Vector3(side * tan(deg_to_rad(x)), 0.10, -1.0).normalized()):
						pillars += 1
						break
			t._check(pillars == 2, "%s: both windscreen pillars" % id)
		# One wheel: nothing of the cabin is left in the ring that the rim turns in.
		var axis := Vector3(info.steering.axis[0], info.steering.axis[1], info.steering.axis[2]).normalized()
		var hub := Vector3(info.steering.at[0], info.steering.at[1], info.steering.at[2])
		var left := 0
		for p: Vector3 in mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
			var along := (p - hub).dot(axis)
			var across := (p - hub - axis * along).length()
			if absf(along) < 0.025 and absf(across - info.steering.radius) < 0.02: left += 1
		t._check(left == 0, "%s: one steering wheel, no second one in the cabin (%d)" % [id, left])
		t._check(cabin.find_children("ShiftLever", "", true, false).is_empty() and cabin.find_children("Cluster", "", true, false).size() == 1, "%s: no shared parts between its own" % id)
		# Instruments and mirrors lie on the parts of the model, and the driver can see them.
		for key: String in info.panes:
			var seen := 0
			var q: Array = info.panes[key]
			var corner := func(i: int) -> Vector3: return Vector3(q[i][0], q[i][1], q[i][2])
			for u in 5:
				for v in 5:
					var spot: Vector3 = corner.call(0).lerp(corner.call(1), (u + 0.5) / 5.0).lerp(corner.call(3).lerp(corner.call(2), (u + 0.5) / 5.0), (v + 0.5) / 5.0)
					var found := shell.intersect_ray(cabin.eye, (spot - cabin.eye).normalized())
					if found.is_empty() or found.position.distance_to(cabin.eye) > spot.distance_to(cabin.eye) - 0.012: seen += 1
			t._check(seen >= 15, "%s: %s is in the open (%d of 25)" % [id, key, seen])
		cabin.free()


func _views(t) -> void:
	t._check(Camera.VIEWS == Settings.TABLE.camera[3] and Camera.VIEWS.slice(0, 4) == ["Chase", "Cockpit", "Hood", "Bumper"], "saved camera choices keep their meaning")
	var game = await t.launch()
	if not game: return
	game.start_mode("free")
	game.traffic.set_density(0.0)
	var camera = game.camera
	var player = game.player
	var tunnel := Vector2(200, -1420)
	t._check(game.roads.in_tunnel(game.roads.segment_at(tunnel)), "the test drives through a tunnel")
	# Narrow street, open bridge, a corner next to buildings, a tunnel; every heading.
	for view in Camera.VIEWS.size():
		var bad := ""
		for spot: Vector2 in [Vector2(3.5, 200), Vector2(12.5, 120), Vector2(0, game.roads.bridge_z), Vector2(-160, 80), tunnel]:
			for turn in 8:
				player.teleport(spot, turn * TAU / 8.0)
				camera.snap()
				for i in 30: camera.drive(0.05, view, false, false)
				var eye: Vector3 = camera.global_position
				var flat := Vector2(eye.x, eye.z)
				var id: int = game.roads.segment_at(flat, player.sim.segment)
				var ground: float = game.roads.altitude(flat, id)
				var inside: bool = game.roads.in_tunnel(id)
				if not eye.is_finite() or eye.y < ground + 0.25 or game.roads.clearance(flat, id) > (0.2 if inside else 3.6) or (inside and eye.y > ground + 4.1) or eye.distance_to(player.global_position) > 90.0:
					bad = "%s at %s facing %d" % [eye, spot, turn]
		t._check(bad == "", "%s camera stays above the road and out of buildings %s" % [Camera.VIEWS[view], bad])
	player.teleport(Vector2(3.5, 200), 0.0)
	camera.drive(DT, Camera.COCKPIT, false, false)
	t._check(camera.dashboard.visible and not game.body.visible, "cockpit view swaps the coachwork for the cabin")
	var ahead: Vector3 = -camera.global_basis.z
	for look: Array in [["look_left", Vector3.LEFT], ["look_right", Vector3.RIGHT], ["look_up", Vector3.UP], ["look_down", Vector3.DOWN]]:
		for view in [Camera.COCKPIT, Camera.CHASE, Camera.HOOD]:
			for i in 60: camera.drive(DT, view, false, false)
			var rest: Vector3 = -camera.global_basis.z
			Input.action_press(look[0])
			for i in 60: camera.drive(DT, view, false, false)
			Input.action_release(look[0])
			t._check((-camera.global_basis.z - rest).dot(look[1]) > 0.08, "%s turns the %s view" % [look[0], Camera.VIEWS[view]])
	for i in 90: camera.drive(DT, Camera.COCKPIT, false, false)
	t._check((-camera.global_basis.z).dot(ahead) > 0.999, "letting go looks ahead again")
	camera.drive(DT, Camera.COCKPIT, true, false)
	t._check((-camera.global_basis.z).dot(ahead) < -0.8 and game.body.visible, "look back shows what follows")

	# Between two chase views the camera travels instead of jumping.
	player.teleport(Vector2(3.5, 200), 0.0)
	camera.drive(DT, Camera.CHASE, false, false)
	var from: Vector3 = camera.global_position
	camera.drive(DT, Camera.FAR, false, false)
	var step := from.distance_to(camera.global_position)
	for i in 60: camera.drive(DT, Camera.FAR, false, false)
	t._check(step < 0.3 and from.distance_to(camera.global_position) > 2.0, "chase and far chase glide into each other")

	# The car and its camera also move in frames without a physics step.
	game.change_setting("camera", 0)
	player.sim.velocity = player.sim.forward() * 40.0
	await t.process_frame
	await t.process_frame
	var rate := Engine.physics_ticks_per_second
	Engine.physics_ticks_per_second = 8 # many frames for every step, however slow the machine
	for i in 3: await t.physics_frame
	var ticks := Engine.get_physics_frames()
	var moved := 0
	var apart := 0.0
	var last: Vector3 = camera.global_position
	while Engine.get_physics_frames() < ticks + 5:
		await t.process_frame
		moved += int(camera.global_position.distance_to(last) > 0.0001)
		last = camera.global_position
		apart = maxf(apart, player.drawn().origin.distance_to(player.get_global_transform_interpolated().origin))
	Engine.physics_ticks_per_second = rate
	t._check(moved > 8, "movement is drawn between physics steps (%d frames for 5 steps)" % moved)
	t._check(apart < 0.05, "the camera follows the place where the car is drawn (%.3f m apart)" % apart)
	t._check(game.body.physics_interpolation_mode == Node.PHYSICS_INTERPOLATION_MODE_OFF and not camera.is_physics_interpolated(), "what is animated per frame is not smoothed twice")

	# Instruments follow the car.
	game.change_setting("camera", 1)
	var cabin = camera.dashboard
	player.sim.steer_angle = 0.3
	camera.drive(DT, 1, false, false)
	for i in 4: game.module("cabin").frame(DT)
	t._check(cabin._wheel.get_child(0).rotation.z > 0.5, "the steering wheel turns with the front wheels")
	var reading: Dictionary = cabin._reading(game, player.sim, game.module("lights"))
	t._check(reading.gear == player.gear and reading.speed == player.speed and cabin._gauges.state.size() == reading.size(), "the instruments read the car")
	game.change_setting("mirrors", -1)
	cabin.refresh(DT, game)
	t._check(cabin._mirror_glass.albedo_texture == null, "mirrors can be switched off")
	game.change_setting("camera_distance", 1)
	game.change_setting("fov", 1)
	t._check(camera.distance_scale > 1.0 and camera.fov_offset > 0.0, "camera settings reach the camera")
	camera.drive(DT, 0, false, false)
	cabin._notification(Node3D.NOTIFICATION_VISIBILITY_CHANGED)
	t._check(cabin._mirror_view.render_target_update_mode == SubViewport.UPDATE_DISABLED, "a hidden cabin draws nothing")
	await t.close(game)
