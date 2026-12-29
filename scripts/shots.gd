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
