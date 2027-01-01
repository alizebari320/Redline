extends RefCounted
## Cabins for every catalog car, their instruments, and all camera views.

const Cars = preload("res://cars.gd")
const Catalog = preload("res://vehicles/catalog.gd")
const Camera = preload("res://camera_rig.gd")
const Settings = preload("res://core/settings.gd")
const DT := 1.0 / 60.0


func run(t) -> void:
	_cabins(t)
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
		# One car has its seat in the middle; in all of them the wheel is straight ahead of the driver.
		var seated: bool = (eye.x == 0.0 if spec.id == "kairo_s1" else eye.x < 0.0) and absf(wheel.x - eye.x) < 0.01
		t._check(seated and eye.y < cabin.roof_height() - 0.1 and wheel.z < eye.z - 0.3 and cluster.z < wheel.z, "%s: seat, wheel and instruments are in order" % spec.title)
		var down := atan2(eye.y - cluster.y, eye.z - cluster.z)
		t._check(down > 0.15 and down < 0.60, "%s: the instruments are in view (%.0f degrees down)" % [spec.title, rad_to_deg(down)])
		cabin.free()
	t._check(spent < 400, "a cabin builds without a long wait: %d ms" % spent)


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
