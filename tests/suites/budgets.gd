extends RefCounted
## What keeps the work of a picture small: bounded pieces for the main thread, road ahead
## at top speed with a phone's short reach, nothing that grows from lap to lap, fewer
## looks at what is far away, and a steady lower rate when the full one cannot be held.

const Platform = preload("res://mobile/platform.gd")
const Budget = preload("res://mobile/budget.gd")
const Governor = preload("res://mobile/governor.gd")
const Chunk = preload("res://world/chunk.gd")
const Quality = preload("res://rendering/quality.gd")
const DT := 1.0 / 60.0

var t
var game


func run(harness) -> void:
	t = harness
	_split()
	_governor()
	Platform.forced = 1
	game = await t.launch()
	if game:
		_choose("graphics", 0)
		_rate()
		_lookups()
		await _laps()
		_crowd()
		_errands()
		await t.close(game)
	Platform.forced = -1
	Budget.forced_heat = -2
	Budget.forced_charge = -2
	Quality.saver = false
	Engine.max_fps = 0


func _choose(key: String, value: int) -> void:
	game.change_setting(key, value - game.profile.settings[key])


## Large surfaces arrive in pieces that hold the same triangles.
func _split() -> void:
	var points := PackedVector3Array()
	var codes := PackedVector2Array()
	var indices := PackedInt32Array()
	for i in 900:
		for k in 4:
			points.append(Vector3(i, k, 0))
			codes.append(Vector2(i, k))
		for k: int in [0, 1, 2, 0, 2, 3]: indices.append(i * 4 + k)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_TEX_UV] = codes
	arrays[Mesh.ARRAY_INDEX] = indices
	var pieces := Chunk.split(arrays, 1000)
	var largest := 0
	var same := true
	var k := 0
	for piece: Array in pieces:
		largest = maxi(largest, piece[Mesh.ARRAY_VERTEX].size())
		for i: int in piece[Mesh.ARRAY_INDEX]:
			same = same and piece[Mesh.ARRAY_VERTEX][i] == points[indices[k]] and piece[Mesh.ARRAY_TEX_UV][i] == codes[indices[k]]
			k += 1
	t._check(largest <= 1000 and pieces.size() == 4, "3600 points come in %d pieces of at most %d" % [pieces.size(), largest])
	t._check(same and k == indices.size(), "with every triangle unchanged")
	t._check(Chunk.split(arrays, 4000)[0] == arrays, "a small surface stays as it is")


func _feed(governor: Governor, seconds: float, dt: float, rate := 60) -> bool:
	var settled := false
	for i in int(seconds / dt): settled = governor.watch(dt, rate) or settled
	return settled


func _governor() -> void:
	var governor := Governor.new()
	t._check(not _feed(governor, 60.0, 1.0 / 60.0) and not governor.steady, "60 held is 60 kept")
	t._check(not _feed(governor, 60.0, 1.0 / 55.0), "a few late pictures are no reason")
	for i in 30:
		_feed(governor, 1.5, 1.0 / 60.0)
		governor.watch(0.4, 60)
	t._check(not governor.steady, "nor are single stalls")
	t._check(not _feed(governor, 5.0, 1.0 / 40.0) and _feed(governor, 6.0, 1.0 / 40.0) and governor.steady, "40 for a while becomes a steady 30")
	governor.new_drive()
	t._check(not governor.steady, "the next drive tries again")
	_feed(governor, 12.0, 1.0 / 40.0)
	governor.new_drive()
	t._check(governor.steady, "two failures are enough")
	governor.forget()
	t._check(not governor.steady, "a new choice by the player starts afresh")
	t._check(not _feed(governor, 30.0, 1.0 / 70.0, 90), "70 on a 90 Hz display is fine")
	t._check(not _feed(governor, 30.0, 1.0 / 20.0, 30), "below 30 there is nothing to fall back to")


func _rate() -> void:
	var device = game.module("device")
	Budget.forced_charge = 90
	Budget.forced_heat = 0
	_choose("frame_limit", 2)
	_choose("dynamic", 1)
	_choose("battery", 2)
	game.start_mode("free")
	device.frame(60.0)
	t._check(Engine.max_fps == 60, "a cool phone drives at 60")
	for i in 500: device.frame(1.0 / 40.0)
	t._check(Engine.max_fps == 30 and game.profile.settings.frame_limit == 2, "one that cannot hold it gets a steady 30, and the saved choice stays")
	_choose("frame_limit", 1)
	_choose("frame_limit", 2)
	t._check(Engine.max_fps == 60, "choosing the rate again tries again")
	_choose("dynamic", 0)
	for i in 500: device.frame(1.0 / 40.0)
	t._check(Engine.max_fps == 60, "without dynamic resolution nothing is changed")
	_choose("dynamic", 1)
	Budget.forced_heat = Budget.SEVERE
	device.frame(60.0)
	t._check(device.saving and Engine.max_fps == 30, "a hot phone gets lighter work")
	Budget.forced_heat = Budget.SEVERE - 1
	device.frame(60.0)
	t._check(device.saving, "until it has cooled down")
	Budget.forced_heat = 1
	device.frame(60.0)
	t._check(not device.saving and Engine.max_fps == 60, "and then the full rate")
	Budget.forced_heat = Budget.SEVERE
	_choose("battery", 0)
	device.frame(60.0)
	t._check(not device.saving, "Off means off")
	_choose("battery", 2)
	Budget.forced_heat = 0
	device.frame(60.0)


## The loader's threads prepare the road lookups with the same answers as before.
func _lookups() -> void:
	var roads = game.roads
	var world = game.module("streamer")
	world.arrive()
	var home := Vector2i((game.player.pos / roads.CELL).floor())
	var ready := true
	for x in range(-1, 2):
		for y in range(-1, 2): ready = ready and roads.prepared(home + Vector2i(x, y))
	t._check(ready, "lookups around the player are ready before they are needed")
	var wrong := 0
	for key: Vector2i in roads._cells.keys().slice(0, 200):
		var found: Array = roads.look(key)
		if found[0] != roads._cells[key] or found[1] != roads._stacked[key]: wrong += 1
	t._check(wrong == 0, "and what the threads found is what the main thread finds")


## 342 km/h with the short reach of the lightest preset, round after round.
func _laps() -> void:
	var world = game.module("streamer")
	var line := PackedVector2Array()
	for p: Vector2 in game.roads.route(Vector2(810.8, 1100), Vector2(810.8, -1200)): line.append(p)
	game.start_mode("free")
	_choose("police", 0)
	var nodes := []
	var memory := []
	var most := 0
	var holes := 0
	var pieces := 0
	world.late = 0
	for lap in 4:
		game.player.teleport(line[0], 0.0)
		world.arrive()
		var s := 0.0
		for i in range(1, line.size()):
			var way := line[i - 1].direction_to(line[i])
			var length := line[i - 1].distance_to(line[i])
			while s < length:
				s += 95.0 * DT
				var p := line[i - 1] + way * minf(s, length)
				game.player.pos = p
				game.player.sim.velocity = way * 95.0
				await t.process_frame # the game's own loop loads the map
				OS.delay_msec(6) # and its threads work in real time
				for ahead: float in [0.0, 90.0]:
					var square = world._squares.get(Vector2i(((p + way * ahead) / world.SIZE).floor()))
					if square == null or square.shown == 0: holes += 1
				most = maxi(most, world._squares.size())
			s -= length
		var wait := Time.get_ticks_msec()
		while not world.settled() and Time.get_ticks_msec() - wait < 20000: await t.process_frame
		for i in 5: await t.process_frame
		nodes.append(world.find_children("*", "", true, false).size())
		memory.append(Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0)
	for square in world._squares.values():
		if square.node == null: continue
		for part in square.node.get_children():
			if part is MeshInstance3D and part.mesh is ArrayMesh and part.name != "signals":
				pieces = maxi(pieces, part.mesh.surface_get_array_len(0))
	t._check(holes == 0, "no road is missing ahead at 342 km/h (%d)" % holes)
	t._check(most < 110, "at most %d squares are kept" % most)
	t._check(pieces <= Chunk.MOST_VERTICES, "the largest piece handed over has %d points" % pieces)
	t._check(absi(nodes[3] - nodes[1]) <= nodes[1] * 0.05, "the map does not grow from lap to lap %s" % [nodes])
	t._check(memory[3] - memory[1] < 3.0, "nor does the memory (%.1f MB, %.1f MB)" % [memory[1], memory[3]])
	print("NOTE late %d times, %d squares, memory %s" % [world.late, most, memory])


func _crowd() -> void:
	var people = game.module("people")
	_choose("pedestrians", 3)
	game.climate.night = 0.0
	game.player.teleport(Vector2(3.5, 200), 0.0)
	game.player.velocity = Vector2.ZERO
	people.reset_drive()
	var overdue := 0
	for i in 60:
		people.drive_step(DT)
		for person in people.walkers:
			if person.pos.is_finite() and person.missed > 5: overdue += 1
	t._check(overdue == 0, "nobody waits longer than a tenth of a second for the next step")
	var last := 0
	for k in people.walkers.size():
		if people.walkers[k].pos.is_finite(): last = k + 1
	t._check(last > 0 and people._many.multimesh.visible_instance_count == last, "only people who are out are drawn (%d)" % last)


## One destination for one unit in each step, however many units want to leave.
func _errands() -> void:
	var force = game.traffic.police
	_choose("police", 2)
	game.traffic.start_pursuit(5)
	for i in 30: game.traffic.step(DT, 0.0)
	force._stand_down()
	var waiting: int = force._errands.size()
	t._check(waiting > 0, "%d units wait for somewhere to go" % waiting)
	var steps := 0
	while not force._errands.is_empty() and steps < 1000:
		var first = force._errands[0]
		var tried: int = first.tries
		force._find_errand()
		if first.tries > tried + 1: steps = 1000
		steps += 1
	t._check(steps <= waiting * force.ERRANDS, "all are on their way after %d steps" % steps)
