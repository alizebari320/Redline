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
