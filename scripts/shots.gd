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
	page.sure = "deal"
	game.interface._refresh_page()
	game.module("showroom").next_mood()
	await frames(30)
	await snap("dealer-muscle")
	page.activate("deal", 1)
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
	game.interface.focus = 6
	await frames(40)
	await snap("custom-body")
	page.section = "Paint"
	page._begin_mix("paint")
	await frames(10)
	await snap("custom-mixer")
	page.activate("keep", 1)
	page.activate("pay", 1)
	page.activate("pay", 1)
	game.command("page:tuning")
	page = game.interface.custom()
	game.interface.focus = 1
	await frames(20)
	await snap("tuning-parts")
	page.tab = "Set-up"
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
