extends RefCounted
## Computer drivers on the real road network, using only pedals and steering.

const AiDriver = preload("res://vehicles/ai_driver.gd")
const Catalog = preload("res://vehicles/catalog.gd")
const DT := 1.0 / 60.0

var roads


func run(t) -> void:
	roads = t.roads
	_courses(t)
	_field(t)
	_chase(t)
	_recovery(t)
	_balance(t)


func course(name: String) -> PackedVector2Array:
	var events = load("res://events.gd").new()
	var player = load("res://drive.gd").new()
	player.setup(roads, 0, {})
	events.setup(roads, player)
	events.start(name)
	var path: PackedVector2Array = events._course.duplicate()
	events.cancel()
	events.free()
	player.free()
	return path


## Drive one course alone and report how it went.
func lap(path: PackedVector2Array, id: int, skill: float, wet: float = 0.0, loop: bool = false, seconds: float = 160.0) -> Dictionary:
	var ai := AiDriver.new()
	ai.setup(roads, Catalog.spec(id), {}, skill)
	ai.wet = wet
	var way := path[0].direction_to(path[1])
	ai.place(path[0] + Vector2(-way.y, way.x) * 3.5, atan2(-way.x, -way.y))
	ai.follow(path, loop)
	var out := {"time": 0.0, "touches": 0, "scrape": 0, "top": 0.0, "slowest": INF, "ai": ai}
	while out.time < seconds and not ai.finished:
		ai.step(DT, [])
		out.time += DT
		out.top = maxf(out.top, ai.sim.speed)
		if out.time > 4.0: out.slowest = minf(out.slowest, ai.sim.speed)
		if ai.sim.hit_strength > 0.0:
			out.touches += 1
			ai.sim.hit_strength = 0.0
		var nose: Vector2 = ai.sim.pos + ai.sim.forward() * 1.25
		if nose.distance_to(roads.closest(nose)) > 12.86: out.scrape += 1
		if loop and ai.progress > ai.length * 2.0: break
	return out


func _courses(t) -> void:
	for name in ["race", "time", "drag", "drift"]:
		var path := course(name)
		var loop: bool = name == "drift"
		for id in ({"race": [2, 4], "time": [0], "drag": [1], "drift": [3]}[name]):
			var slow := lap(path, id, 0.0, 0.0, loop)
			var quick := lap(path, id, 1.0, 0.0, loop)
			var label := "%s car %d" % [name, id]
			t._check((slow.ai.finished and quick.ai.finished) or loop and quick.ai.progress > quick.ai.length * 2.0, label + " completes the course")
			t._check(slow.touches + quick.touches == 0 and slow.scrape + quick.scrape == 0, label + " keeps off the walls")
			t._check(quick.time < slow.time and slow.time < quick.time * 1.35, "%s skill sets the pace: %.1f s, %.1f s" % [label, quick.time, slow.time])
	var wet := lap(course("time"), 0, 0.8, 1.0)
	t._check(wet.ai.finished and wet.touches == 0, "crosses the ridge in the rain")


## Four cars start together, with a stopped car in the way.
func _field(t) -> void:
	var path := course("race")
	var field: Array = []
	for i in 4:
		var ai := AiDriver.new()
		ai.setup(roads, Catalog.spec([1, 2, 3, 0][i]), {}, 0.4 + 0.15 * i)
		ai.place(path[0] + Vector2([-3.5, 3.5, -3.5, 3.5][i], [0, 0, 8, 8][i]), 0.0)
		ai.follow(path)
		field.append(ai)
	var sims: Array = field.map(func(ai): return ai.sim)
	var parked := AiDriver.Sim.new()
	parked.setup(roads, Catalog.spec(0))
	parked.place(path[0] + Vector2(-3.0, -220), 0.0)
	var others: Array = sims + [parked]
	var hard := 0.0
	var time := 0.0
	while time < 100.0 and not field.all(func(ai): return ai.finished):
		time += DT
		for ai in field: ai.step(DT, others)
		for i in others.size():
			for j in range(i + 1, others.size()):
				hard = maxf(hard, others[i].collide(others[j]))
	t._check(field.all(func(ai): return ai.finished), "a full field finishes in %.1f s" % time)
	t._check(hard < 9.0, "a field races without big crashes: %.1f m/s" % hard)


func _chase(t) -> void:
	var hare := AiDriver.new()
	hare.setup(roads, Catalog.spec(0), {}, 0.3)
	hare.place(Vector2(3.5, 100), 0.0)
	hare.follow(PackedVector2Array([Vector2(0, 100), Vector2(0, 0), Vector2(160, 0), Vector2(160, 160), Vector2(320, 160), Vector2(320, -160)]))
	hare.speed_limit = 24.0
	var hound := AiDriver.new()
	hound.setup(roads, Catalog.spec(3), {}, 0.8)
	hound.place(Vector2(-160, 160), PI)
	hound.gap = 8.0
	var caught := false
	var touches := 0
	for i in 60 * 60:
		hare.step(DT)
		hound.chase(hare.sim.pos, hare.sim.velocity)
		hound.step(DT, [])
		if hound.sim.hit_strength > 6.0: touches += 1
		hound.sim.hit_strength = 0.0
		if hound.sim.pos.distance_to(hare.sim.pos) < 14.0: caught = true
		if caught or hare.finished: break
	t._check(caught and touches == 0, "a chaser runs down a moving car through the streets")


func _recovery(t) -> void:
	# Nose against the barrier, then facing the wrong way on the course.
	for yaw: float in [-PI / 2.0, PI / 2.0, PI]:
		var ai := AiDriver.new()
		ai.setup(roads, Catalog.spec(2), {}, 0.5)
		ai.place(Vector2(11, 100), yaw)
		ai.follow(PackedVector2Array([Vector2(0, 100), Vector2(0, -160)]))
		var time := 0.0
		while time < 30.0 and not ai.finished:
			ai.step(DT)
			time += DT
		t._check(ai.finished and time < 25.0, "gets going again from yaw %.1f: %.1f s" % [yaw, time])
	var idle := AiDriver.new()
	idle.setup(roads, Catalog.spec(0))
	idle.place(Vector2(3.5, 100), 0.0)
	for i in 120: idle.step(DT)
	t._check(idle.sim.speed < 0.1 and idle.sim.pos.is_finite(), "a driver without a course stays put")


## The scripted starter car from the regression suite must have a real race.
func _balance(t) -> void:
	var player = load("res://drive.gd").new()
	t.root.add_child(player)
	player.setup(roads, 0, {})
	var events = load("res://events.gd").new()
	t.root.add_child(events)
	events.setup(roads, player)
	for mode in ["race", "drag"]:
		events.start(mode)
		var moved := 0.0
		var last: Array = events._opponents.map(func(r): return r.sim.pos)
		for frame in 60 * 150:
			if events.finished: break
			var s: float = events._progress
			var u: float = player.speed / 3.6
			var aim: Vector2 = events._at(minf(s + clampf(u * 0.51, 10, 22), events._length))
			var error := Vector2.UP.rotated(-player.yaw).angle_to(aim - player.pos)
			var ideal := 55.0
			var corner: int = events._near_turn(s)
			if corner > 0 and mode == "race":
				ideal = minf(ideal, sqrt(196.0 + 26.0 * maxf(0, events._meters[corner] - s - 18)))
			player.step(DT, {"gas": float(u < ideal), "brake": float(u > ideal + 1.0), "steer": clampf(2.0 * error, -1, 1) if mode == "race" else 0.0, "boost": mode == "drag"})
			events.step(DT, 0.0)
			for i in 3:
				var sim = events._opponents[i].sim
				moved = maxf(moved, last[i].distance_to(sim.pos) - sim.speed / 3.6 * DT)
				last[i] = sim.pos
		var label: String = "%s: %s" % [mode, events.result_text]
		t._check(events.won and events.rank == 1, "beatable by a modest driver, " + label)
		t._check(moved < 0.6, "rivals never teleport or slide on rails, " + label)
		t._check(events._opponents.all(func(r): return r.distance > events._length * 0.84), "rivals stay in contention, " + label)
		events.cancel()
	events.free()
	player.free()
