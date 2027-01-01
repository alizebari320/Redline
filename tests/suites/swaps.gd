extends RefCounted
## A save written by 2.3.0 in this game: progress is kept, every car drives with the parts it had,
## and changing cars and cameras again and again leaves nothing behind.

const Profile = preload("res://profile.gd")
const Catalog := preload("res://vehicles/catalog.gd")
const OLD := "res://tests/fixtures/profile_2_3_0.json"

var game


func key(code: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.pressed = pressed
	Input.parse_input_event(event)


func run(t) -> void:
	var text := FileAccess.get_file_as_string(OLD)
	var old: Dictionary = JSON.parse_string(text)
	var file := FileAccess.open(Profile.FILE, FileAccess.WRITE)
	file.store_string(text)
	file.close()
	game = await t.launch()
	if not game: return
	var p = game.profile
	t._check(not p.read_only and p.warning.is_empty(), "a save of 2.3.0 loads cleanly")
	t._check(p.credits == old.credits and p.xp == old.xp and p.reputation == old.reputation and p.wins == old.wins and p.career == old.career and p.best == old.best, "progress is kept")
	t._check(p.settings.language == old.settings.language and p.settings.graphics == old.settings.graphics and p.settings.has("seat"), "settings are kept and new ones added")
	var lost := ""
	for id: String in old.cars:
		var car: Dictionary = p.cars[Catalog.DATA.find_custom(func(d): return d.id == id)]
		for field in ["engine", "paint", "fuel", "km", "wing"]:
			if car[field] != old.cars[id][field]: lost += " %s.%s" % [id, field]
		for option: String in old.cars[id].custom:
			if car.custom.get(option) != old.cars[id].custom[option]: lost += " %s.%s" % [id, option]
	t._check(lost == "", "upgrades, paint, fuel and parts are kept" + lost)
	game.start_mode("free")
	for round in 2: # the second round must not need more than the first
		for id in Catalog.size():
			p.active = id
			p.settings.camera = 1
			game.start_mode("free")
			game.player.teleport(Vector2(3.5, 200), 0.0) # the old place may face a wall
			key(KEY_W, true)
			await _frames(t, 30)
			t._check(game.game_state == "drive" and game.player.sim.speed > 0.5, "%s drives away, %.1f km/h" % [Catalog.DATA[id].id, game.player.sim.speed])
			key(KEY_W, false)
			key(KEY_S, true)
			key([KEY_A, KEY_D][id % 2], true)
			await _frames(t, 12)
			key(KEY_S, false)
			key([KEY_A, KEY_D][id % 2], false)
		if round == 0: await _count(t)
	var before := _last
	await _count(t)
	t._check(_last[0] <= before[0] + 60 and _last[1] <= 0, "nothing stays behind after changing cars: %s, then %s" % [before, _last])
	p.active = 0
	game.start_mode("free")
	await _frames(t, 20)
	await _count(t)
	before = _last
	for i in 50:
		game.change_setting("camera", 1)
		await _frames(t, 3)
		t._check(is_finite(game.camera.global_position.length()) and game.camera.global_position.distance_to(Vector3(game.player.sim.pos.x, game.camera.global_position.y, game.player.sim.pos.y)) < 60.0, "camera %d is at the car" % i)
	while p.settings.camera != 1: game.change_setting("camera", 1)
	await _frames(t, 5)
	await _count(t)
	t._check(_last[0] <= before[0] + 60, "nothing stays behind after changing cameras: %s, then %s" % [before, _last])
	t._check(p.save(), "the progress is saved")
	p._settle()
	var now: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(p.file))
	t._check(now.cars.size() == Catalog.size() and now.xp >= old.xp and now.cars.has("kairo_s1"), "and holds every car under its old name")
	await t.close(game)


var _last := [0, 0]

func _count(t) -> void:
	await _frames(t, 30)
	_last = [int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)), int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))]


func _frames(t, n: int) -> void:
	for i in n: await t.process_frame
