extends RefCounted
## Computer drivers on the real road network, using only pedals and steering.

const AiDriver = preload("res://vehicles/ai_driver.gd")
const Catalog = preload("res://vehicles/catalog.gd")
const DT := 1.0 / 60.0

var roads


func run(t) -> void:
	roads = t.roads
	_courses(t, ["race", "drag"]) # the long ones run beside this in ai_routes.gd
	_steady(t)
	_field(t)
	_spread(t)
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


func _courses(t, names: Array) -> void:
	for name: String in names:
		var path := course(name)
		var loop: bool = name == "drift"
		for id in ([0, 2, 4] if name != "drag" else [1]):
			var slow := lap(path, id, 0.0, 0.0, loop)
			var quick := lap(path, id, 1.0, 0.0, loop)
			var label := "%s car %d" % [name, id]
			t._check((slow.ai.finished and quick.ai.finished) or loop and quick.ai.progress > quick.ai.length * 2.0, label + " completes the course")
			t._check(slow.touches + quick.touches == 0 and slow.scrape + quick.scrape == 0, label + " keeps off the walls")
			t._check(quick.time < slow.time and slow.time < quick.time * 1.35, "%s skill sets the pace: %.1f s, %.1f s" % [label, quick.time, slow.time])



## A lone car pushed sideways at speed must neither keep weaving nor spin when it
## brakes. Both used to throw cars into each other in a close field.
func _steady(t) -> void:
	for id in [0, 2, 3]:
		for stop in [false, true]:
			var ai := AiDriver.new()
			ai.setup(roads, Catalog.spec(id), {}, 1.0)
			ai.place(Vector2(460, 160), PI / 2.0)
			ai.follow(PackedVector2Array([Vector2(460, 160), Vector2(-460, 160)]))
			ai.nitro = false
			ai.speed_limit = 60.0
			ai.sim.velocity = Vector2(-60, 0)
			for i in 30: ai.step(DT)
			ai.sim.velocity.y += 5.0
			if stop: ai.speed_limit = 0.0
			var turned := 0.0
			var weave := 0.0
			for i in 180:
				ai.step(DT)
				if ai.sim.speed > 20.0: turned = maxf(turned, absf(wrapf(ai.sim.yaw - PI / 2.0, -PI, PI)))
				if i > 100: weave = maxf(weave, absf(ai.sim.pos.y - 160.0))
			if stop: t._check(turned < 0.3, "car %d brakes hard without spinning: %.2f rad" % [id, turned])
			else: t._check(weave < 0.4, "car %d does not weave at speed: %.2f m" % [id, weave])


## Four cars start together, with a stopped car in the way.
func _field(t) -> void:
	var out := field(entry(0))
	t._check(out.finished, "a full field finishes in %.1f s" % out.time)
	t._check(out.hard < 9.0, "a field races without big crashes: %.1f m/s" % out.hard)


## One line-up. Number 0 is the plain one; the others change it a little or a lot,
## the same way on every machine. A race is chaotic: differences in the last digit
## of a sine between two systems decide who meets whom, so one race proves nothing.
func entry(number: int) -> Dictionary:
	var out := {"cars": [1, 2, 3, 0], "skill": [0.4, 0.55, 0.7, 0.85], "move": [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO], "parked": Vector2(-3.0, -220)}
	if number == 0:
		return out
	var random := RandomNumberGenerator.new()
	random.seed = 7919 * (number + 1)
	match number % 4:
		1: # the same cars, tenths of a millimetre to a decimetre elsewhere
			var far := pow(10.0, -4.0 + number / 4 % 4)
			for i in 4: out.move[i] = Vector2(random.randf_range(-far, far), random.randf_range(-far, far))
		2: # another grid order, slightly other drivers
			for i in range(3, 0, -1):
				var j := random.randi_range(0, i)
				var car: int = out.cars[i]
				out.cars[i] = out.cars[j]
				out.cars[j] = car
			for i in 4: out.skill[i] += random.randf_range(-0.06, 0.06)
		3: # the stopped car somewhere else
			out.parked = Vector2(random.randf_range(-9, 9), random.randf_range(-330, -60))
		0: # any cars and drivers
			for i in 4:
				out.cars[i] = random.randi_range(0, 19)
				out.skill[i] = random.randf()
				out.move[i] = Vector2(random.randf_range(-1, 1), random.randf_range(-1, 1))
			out.parked = Vector2(random.randf_range(-9, 9), random.randf_range(-330, -60))
	return out


## Race a line-up over the street course and report the hardest contact.
func field(setup: Dictionary) -> Dictionary:
	var path := course("race")
	var drivers: Array = []
	for i in 4:
		var ai := AiDriver.new()
		ai.setup(roads, Catalog.spec(setup.cars[i]), {}, setup.skill[i])
		ai.place(path[0] + Vector2([-3.5, 3.5, -3.5, 3.5][i], [0, 0, 8, 8][i]) + setup.move[i], 0.0)
		ai.follow(path)
		drivers.append(ai)
	var others: Array = drivers.map(func(ai): return ai.sim)
	var parked := AiDriver.Sim.new()
	parked.setup(roads, Catalog.spec(0))
	parked.place(path[0] + setup.parked, 0.0)
	others.append(parked)
	var out := {"hard": 0.0, "when": 0.0, "pair": "", "time": 0.0, "finished": false}
	while out.time < 100.0 and not out.finished:
		out.time += DT
		for ai in drivers: ai.step(DT, others)
		for i in others.size():
			for j in range(i + 1, others.size()):
				var hit: float = others[i].collide(others[j])
				if hit > out.hard:
					out.hard = hit
					out.when = out.time
					out.pair = "%d and %d" % [i, j]
		out.finished = drivers.all(func(ai): return ai.finished)
	return out


## Set AI_SPREAD to a number of races for a wider search.
func _spread(t) -> void:
	var races := maxi(int(OS.get_environment("AI_SPREAD")), 12)
	var hits: Array[float] = []
	var late := 0
	for number in range(1, races + 1):
		var out := field(entry(number))
		hits.append(out.hard)
		if not out.finished: late += 1
		if out.hard >= 9.0 or not out.finished:
			print("  line-up %d: %.1f m/s between %s after %.1f s, finished: %s" % [number, out.hard, out.pair, out.when, out.finished])
	hits.sort()
	t._check(late == 0, "every line-up finishes (%d did not)" % late)
	t._check(hits[-1] < 9.0, "no big crash in %d line-ups: median %.1f m/s, worst %.1f m/s" % [races, hits[races / 2], hits[-1]])
	if races > 12: print("NOTE %d line-ups: median %.1f m/s, worst %.1f m/s" % [races, hits[races / 2], hits[-1]])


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
