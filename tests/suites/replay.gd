extends RefCounted
## Recording, playback, files, ghosts and photo mode.

const Clip = preload("res://replay/clip.gd")
const Ghost = preload("res://replay/ghost.gd")
const Replay = preload("res://replay/replay.gd")


func key(code: Key) -> InputEventKey:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.pressed = true
	return event


func run(t) -> void:
	_clip(t)
	_files(t)
	_ghost(t)
	await _game(t)


func _drive(clip: Clip, count: int, slot: int = 0) -> void:
	var s := Clip.Sample.new()
	for i in count:
		clip.begin_frame()
		s.pos = Vector3(i * 1.5, 2.0, -300.0 + i)
		s.yaw = -0.2 + i * 0.01
		s.speed = 100.0
		s.gear = 3
		s.flags = Clip.BRAKE
		clip.write(slot, s)


func _clip(t) -> void:
	var clip := Clip.new(100)
	clip.enter(0, 2, Color.RED, 1, true, true)
	var size := clip._data.size()
	_drive(clip, 60)
	var out := Clip.Sample.new()
	clip.read(0, 1.025, out)
	t._check(out.present and out.pos.distance_to(Vector3(20.5 * 1.5, 2, -279.5)) < 0.02, "samples interpolate between frames")
	t._check(absf(angle_difference(out.yaw, 0.005)) < 0.001 and out.gear == 3 and out.flags & Clip.BRAKE, "heading and flags survive packing")
	t._check(clip.actor(0, 1.0) == 0 and clip.actor(3, 1.0) == -1, "slots know their vehicle")
	clip.leave(0)
	clip.enter(0, 4, Color.BLUE, 0, false)
	_drive(clip, 200)
	t._check(clip.frames == 100 and clip._data.size() == size and is_equal_approx(clip.length(), 4.95), "a long drive keeps only the last part")
	t._check(clip.cast.size() == 1 and clip.cast[clip.actor(0, 0.0)].id == 4, "forgotten vehicles leave the cast")
	clip.read(0, 0.0, out)
	t._check(is_equal_approx(out.pos.x, 150.0), "the ring starts at the oldest kept frame")
	var s := Clip.Sample.new()
	s.pos = Vector3(900, 0, 900)
	s.flags = Clip.CUT
	clip.begin_frame()
	clip.write(0, s)
	clip.read(0, clip.length() - 0.03, out)
	t._check(out.pos.x < 400.0, "a respawn is a cut, not a slide across the map")
	clip.read(0, INF, out)
	t._check(out.pos.x == 900.0, "reading past the end stays on the last frame")


func _files(t) -> void:
	var clip := Clip.new(50)
	clip.enter(0, 1, Color("123456"), 3, true, true)
	_drive(clip, 80)
	clip.meta = {"mode": "race", "hour": 18.5}
	var data := clip.to_bytes()
	var back := Clip.new(2)
	t._check(back.from_bytes(data) == "" and back.frames == 50 and back.meta.mode == "race" and back.cast[0].paint == "123456", "a replay file round-trips")
	var dress := {"finish": 3, "number": 7, "plate": "RL 7"}
	clip.enter(1, 2, Color.WHITE, 0, false, false, 2, Clip.Dress.clean(2, dress))
	_drive(clip, 10, 1)
	t._check(back.from_bytes(clip.to_bytes()) == "" and back.cast[1].car == 2 and back.cast[1].custom == Clip.Dress.clean(2, dress), "a customised car keeps its look in the file")
	t._check(back.from_bytes(data) == "", "loading replaces the previous replay")
	var a := Clip.Sample.new()
	var b := Clip.Sample.new()
	clip = Clip.new(2)
	clip.from_bytes(data)
	clip.read(0, 1.5, a)
	back.read(0, 1.5, b)
	t._check(a.pos == b.pos and a.yaw == b.yaw, "a loaded replay is identical")
	var refused := true
	for size in [0, 3, 13, Clip.PREFIX - 1, Clip.PREFIX + 5, data.size() - 1]:
		refused = refused and back.from_bytes(data.slice(0, size)) != ""
	t._check(refused and back.frames == 0, "truncated replays are refused")
	refused = true
	var random := RandomNumberGenerator.new()
	random.seed = 7
	for i in 200:
		var bad := data.duplicate()
		var at := random.randi() % bad.size()
		bad[at] = (bad[at] + 1 + random.randi() % 255) & 255
		refused = refused and back.from_bytes(bad) != ""
	t._check(refused, "a replay with any changed byte is refused")
	var newer := data.duplicate()
	newer.encode_u16(4, Clip.VERSION + 1)
	t._check("version" in back.from_bytes(newer), "a replay from another format version is explained")
	# A forged header with a valid checksum must not allocate more than the format allows.
	for forged: String in ["{\"rate\":20,\"slots\":12,\"frames\":1e9,\"cast\":[],\"meta\":{}}", "[]", "{\"rate\":20,\"slots\":12,\"frames\":50,\"cast\":[7],\"meta\":{}}"]:
		var rest := forged.to_utf8_buffer() + PackedByteArray([1, 2, 3])
		var head := data.slice(0, 14)
		head.encode_u32(6, forged.length())
		head.encode_u32(10, 0xffffffff)
		t._check(back.from_bytes(head + Clip._digest(rest) + rest) != "", "forged header refused: " + forged.left(30))


func _ghost(t) -> void:
	var sim = load("res://vehicles/vehicle_sim.gd").new()
	sim.setup(load("res://vehicles/performance.gd").FlatRoad.new(), load("res://vehicles/catalog.gd").spec(1))
	sim.place(Vector2.ZERO, 0.0)
	var ghost := Ghost.new()
	ghost.start(1, Color.GREEN, 2, true)
	var truth: Array[Vector2] = []
	for i in 600:
		truth.append(sim.pos)
		ghost.record(1.0 / 60.0, sim, 0.0)
		sim.advance(1.0 / 60.0, {"gas": 1.0, "steer": 0.2})
	ghost.finish(10.0)
	t._check(absi(ghost.count - 200) <= 1, "ghosts record twenty samples a second")
	var worst := 0.0
	for i in range(0, 580):
		var p := ghost.sample(i / 60.0).pos
		worst = maxf(worst, Vector2(p.x, p.z).distance_to(truth[i]))
	t._check(worst < 0.25, "a ghost follows the drive (%.2f m)" % worst)
	t._check(ghost.store("Test lap/1"), "a ghost is stored")
	var again = Ghost.fetch("Test lap/1")
	t._check(again != null and again.time == 10.0 and again.car_id == 1 and again.sample(5.0).pos == ghost.sample(5.0).pos, "a stored ghost is the same")
	t._check(Ghost.fetch("missing") == null and Ghost.new().from_bytes(ghost.to_bytes().slice(0, 90)) != "", "missing and damaged ghosts are refused")
	t._check(not Ghost.new().sample(1.0).present, "an empty ghost is absent")
	var car: Node3D = again.body()
	again.pose(car, 5.0)
	t._check(car.visible and car.position == again.sample(5.0).pos, "a ghost has a body")
	car.free()


func _game(t) -> void:
	var game = await t.launch()
	if not game:
		return
	var replay: Replay = game.module("replay")
	game.command("page:replays")
	game.interface._activate("last")
	t._check(game.game_state == "replays", "nothing to watch before driving")
	game.command("back")
	game.change_setting("traffic", 3 - game.profile.settings.traffic)
	game.profile.cars[0].custom.finish = 4
	game.start_mode("free")
	Input.action_press("throttle")
	for i in 240: await t.physics_frame
	Input.action_release("throttle")
	t._check(absf(replay.clip.length() - 4.0) < 0.2, "driving is recorded")
	t._check(replay.clip.cast.size() > 1, "nearby cars are recorded (%d)" % (replay.clip.cast.size() - 1))
	t._check(replay.clip.cast[0].custom.finish == 4, "the player's paint and parts are recorded")
	game.traffic.police.start(2)
	for i in 60: await t.physics_frame
	var patrol: Node3D = null
	for unit in game.traffic.police.bodies:
		unit.model.show()
		patrol = unit.model
	replay._find()
	t._check(patrol in replay._nodes and Replay.describe(patrol).id == 5, "patrol cars are recorded as patrol cars")
	game.traffic.clear_pursuit()
	game.start_mode("free")
	Input.action_press("throttle")
	for i in 240: await t.physics_frame
	Input.action_release("throttle")
	game.pause_drive()
	var before: Vector2 = game.player.pos
	var hour: float = game.climate.hour
	var frames: int = replay.clip.frames
	game.command("page:replays")
	game.interface._activate("last")
	t._check(game.game_state == "replay" and replay.viewer != null and not game.interface.visible and not game.player.visible, "the viewer replaces the live scene")
	var viewer = replay.viewer
	for i in 30: await t.process_frame
	t._check(viewer.time > 0.3 and viewer._cars[0].visible, "the replay plays")
	viewer._handle(key(KEY_SPACE))
	var at: float = viewer.time
	for i in 10: await t.process_frame
	t._check(viewer.time == at, "pause holds the time")
	viewer._handle(key(KEY_HOME))
	var start: Vector3 = Vector3.ZERO
	viewer.advance(0.0)
	start = viewer._cars[0].position
	viewer._handle(key(KEY_END))
	viewer.advance(0.0)
	t._check(viewer._cars[0].position.distance_to(start) > 10.0 and viewer._cars[0].position.distance_to(game.player.position) < 1.5, "seeking moves the car")
	viewer._handle(key(KEY_HOME))
	viewer.playing = true
	viewer._handle(key(KEY_DOWN))
	viewer.advance(0.4)
	t._check(is_equal_approx(viewer.time, 0.2), "slow motion runs at half speed")
	var good := true
	for view in viewer.VIEWS.size():
		for moment in [0.1, 2.0, 3.9]:
			viewer.seek(moment)
			viewer.advance(0.0)
			var eye: Vector3 = game.camera.global_position
			good = good and eye.is_finite() and eye.distance_to(viewer._cars[0].position) < 260.0 and eye.y > game.roads.altitude(Vector2(eye.x, eye.z)) - 0.01
		viewer._handle(key(KEY_C))
	t._check(good, "every replay camera stays above ground and near the car")
	viewer._handle(key(KEY_TAB))
	t._check(viewer.focus > 0, "the camera can follow another car")
	viewer._handle(key(KEY_H))
	viewer.advance(0.0)
	t._check(not viewer._overlay.visible, "playback can hide every overlay")
	viewer._handle(key(KEY_ENTER))
	t._check(viewer.saved and replay.saved().size() == 1, "a replay is saved")
	viewer._handle(key(KEY_ESCAPE))
	await t.process_frame
	t._check(game.game_state == "replays" and replay.viewer == null and game.player.visible and game.traffic.visible, "leaving restores the scene")
	t._check(game.player.pos == before and replay.clip.frames == frames and is_equal_approx(game.climate.hour, hour), "watching does not change the drive")
	game.interface._activate("file0")
	t._check(game.game_state == "replay" and absf(replay.viewer.length() - 4.0) < 0.2, "a saved replay opens")
	game.command("back")
	var file := FileAccess.open(Replay.DIR + "/broken.replay", FileAccess.WRITE)
	file.store_string("RLRP not really a replay but long enough to have a header of its own")
	file.close()
	t._check(replay.saved().size() == 2 and replay.fetch("broken.replay") is String and replay.fetch("../driver.json") is String, "bad files are listed but not opened")
	replay.remove("broken.replay")
	game.command("page:replays")
	game.interface.focus = 1
	game._input(key(KEY_DELETE))
	t._check(replay.saved().size() == 1, "deleting asks first")
	game._input(key(KEY_DELETE))
	t._check(replay.saved().is_empty(), "a saved replay can be deleted")
	game.command("back")
	game.command("back")
	t._check(game.game_state == "pause", "back leads to where the list was opened")
	await _photo(t, game)
	await t.close(game)


func _photo(t, game) -> void:
	game.command("resume")
	game.command("photo")
	var studio = game.module("photo")
	var climate = game.climate
	var before := [game.player.pos, climate.hour, climate.wet, climate.weather_mode, climate.clock_mode, climate.night, game.profile.settings.duplicate()]
	await t.process_frame
	t._check(game.camera.fov == 42.0 and game.interface.visible and not studio.open, "photo mode opens as before")
	var orbit: float = game.camera.orbit
	t._check(studio.handle(key(KEY_TAB)) and studio.open, "Tab opens the studio")
	for i in studio.ROWS.size():
		for turn in 3:
			studio.handle(key(KEY_RIGHT))
		await t.process_frame
		var text: String = studio.value(studio.ROWS[studio.row][0])
		if studio.ROWS[i][0] == "size":
			t._check(climate.hour != before[1] and climate.weather_mode != before[3], "light and weather are previewed")
			t._check(game.camera.environment != null and studio._depth != null and studio.fov > 42.0 and not game.player.visible, "lens, filter and hidden car are applied " + text)
		studio.handle(key(KEY_DOWN))
	t._check(studio.row == 0 and game.camera.environment == null and game.camera.fov == 42.0, "reset undoes every option")
	t._check(is_equal_approx(game.camera.orbit, orbit), "choosing options does not turn the camera")
	studio.adjust("camera", 1)
	var good := true
	for p: Vector3 in [Vector3(1e5, 1e5, 1e5), Vector3(-900, -50, 20), Vector3.ZERO]:
		var q: Vector3 = studio.bound(p)
		var car: Vector3 = game.player.global_position
		good = good and Vector2(q.x - car.x, q.z - car.z).length() <= studio.FREE_RANGE + 0.1 and q.y > game.roads.altitude(Vector2(q.x, q.z)) and q.y <= car.y + studio.FREE_HEIGHT + 0.1
	t._check(good, "the free camera keeps its limits")
	for change in ["weather", "time", "filter", "aperture", "car"]:
		studio.adjust(change, 1)
	game.command("back")
	var after := [game.player.pos, climate.hour, climate.wet, climate.weather_mode, climate.clock_mode, climate.night, game.profile.settings.duplicate()]
	t._check(after == before, "leaving photo mode restores weather, time and settings")
	await t.process_frame
	t._check(game.game_state == "drive" and game.player.visible and game.camera.environment == null and studio._depth == null, "leaving photo mode restores the camera and car")
