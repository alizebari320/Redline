extends RefCounted
## Every mode is started, won, lost, recovered and restarted without rendering.
## Time is skipped by moving the player along the route from gate to gate.

const DT := 1.0 / 60.0
const Registry = preload("res://missions/registry.gd")
const Routes = preload("res://missions/routes.gd")
const Course = preload("res://missions/course.gd")

var game
var t


func run(harness) -> void:
	t = harness
	_courses()
	game = await t.launch()
	if not game:
		return
	game.set_physics_process(false) # the suite owns the clock
	for id: String in Registry.TABLE:
		var entry: Dictionary = Registry.TABLE[id]
		if entry.get("hidden", false):
			continue # online needs a server; tests/suites/online.gd covers it
		t._check(entry.category in Registry.CATEGORIES and not entry.about.is_empty() and not entry.win.is_empty() and not entry.lose.is_empty(), id + " explains itself")
		if not entry.script.is_empty():
			_lifecycle(id)
	_racing()
	_timed()
	_highway()
	_taxi()
	_delivery()
	_parking()
	_challenges()
	game.set_physics_process(true)
	await t.close(game)


func _courses() -> void:
	for id: String in Routes.TABLE:
		var course = Routes.build(t.roads, id)
		var stray := 0.0
		var s := 0.0
		while s < course.length:
			var p: Vector2 = course.at(s)
			# The nearest road is not always the one followed: where a narrow lane meets a wide
			# street, the street counts as nearer. Any road of the place will do.
			var off: float = p.distance_to(t.roads.closest(p))
			if off > 0.1:
				for piece: int in t.roads.look(Vector2i((p / t.roads.CELL).floor()))[0]:
					if piece >= 0: off = minf(off, p.distance_to(t.roads._snap(p, t.roads._legacy + piece)))
			stray = maxf(stray, off)
			s += 25.0
		t._check(course.length > 700.0 and stray < 0.1, "%s stays on the road (%d m)" % [id, course.length])
		t._check(not course.loop or course.points[0].distance_to(course.points[-1]) < 0.1, id + " closes its loop")
		var probe: float = course.length * 0.6
		t._check(absf(course.project(course.at(probe) + course.right(probe) * 5.0, probe - 60.0, probe + 60.0) - probe) < 1.0, id + " measures progress")
	var loop = Routes.build(t.roads, "downtown")
	t._check(absf(loop.project(loop.at(loop.length + 12.0), loop.length - 30.0, loop.length + 60.0) - loop.length - 12.0) < 0.5, "progress continues over the lap line")


func start(id: String, options := {}):
	var original: Dictionary = Registry.TABLE[id]
	game.start_mode(id)
	var mode = game.activity
	for key: String in options:
		mode.options[key] = options[key]
	game.countdown = 0.0
	game._screen("drive")
	return mode


func step(mode, seconds := DT) -> void:
	for i in maxi(1, roundi(seconds / DT)):
		if mode.finished:
			return
		mode.step(DT, 0.0)


## Drive through every gate in order without simulating the metres between.
func follow(mode, pause := 0.05) -> void:
	for guard in 400:
		if mode.finished or not mode.target.is_finite():
			return
		var s: float = mode.gate_distance(mode._next)
		game.player.teleport(mode.course.at(s - 1.0), 0.0)
		mode._last_pos = game.player.pos
		step(mode)
		if mode.finished:
			return
		game.player.teleport(mode.course.at(s + 1.0), 0.0)
		step(mode, pause)


func _lifecycle(id: String) -> void:
	var mode = start(id)
	t._check(mode.mode == id and not mode.finished and not mode.info.is_empty(), id + " starts with an objective")
	var p: Vector2 = game.player.pos
	t._check(p.distance_to(game.roads.closest(p)) < 14.0, id + " starts on the road")
	var state := {}
	mode.hud(state)
	t._check(not state.is_empty(), id + " reports to the HUD")
	step(mode, 0.5)
	var nodes: int = mode.get_child_count()
	game.player.teleport(p + Vector2(13, 0), 1.0)
	t._check(mode.recover(), id + " recovers the player")
	var q: Vector2 = game.player.pos
	t._check(q.distance_to(game.roads.closest(q)) < 13.0, id + " recovers to the road")
	for i in 3:
		game.start_mode(id)
	t._check(mode.get_child_count() == nodes and not mode.finished and mode.clock == 0.0, id + " restarts without leaking nodes")
	game.back_to_menu()
	t._check(mode.mode.is_empty() and mode.rivals.is_empty() and mode.route.is_empty() and game.activity == null, id + " cleans up")


func _racing() -> void:
	for id in ["circuit", "downhill", "endurance", "duel"]:
		var mode = start(id)
		follow(mode)
		t._check(mode.finished and mode.won and mode.medal == 3 and mode.rank == 1 and not mode.result_text.is_empty(), id + " can be won")
		if id == "duel":
			continue # leaving the rival behind ends a duel early, see below
		mode = start(id)
		# Everyone else is already home when the player arrives.
		for racer in mode.racers:
			racer.finish = 1.0
		follow(mode)
		t._check(mode.finished and not mode.won, id + " can be lost")
	for place in [2, 3]:
		var podium = start("circuit")
		for i in range(place - 1):
			podium.racers[i].finish = 1.0
		follow(podium)
		t._check(podium.finished and not podium.won and podium.rank == place and podium.medal == 4 - place, "place %d keeps its podium medal" % place)
	var mode = start("duel")
	mode.racers[0].travel = 700.0
	mode.racers[0].ai.place(mode.course.at(700.0), 0.0)
	game.player.teleport(mode.course.at(300.0), 0.0)
	mode._next = 1
	mode._last_pos = game.player.pos
	step(mode, 0.1)
	t._check(mode.finished and not mode.won, "a duel ends when the rival breaks away")
	mode = start("elimination")
	mode.travel = 0.0
	game.player.teleport(mode.course.at(8.0), 0.0)
	mode._until = 0.01
	step(mode, 0.1)
	t._check(mode.finished and not mode.won, "the last car is eliminated")
	mode = start("elimination")
	for bell in 5:
		mode._next = 3
		var s: float = mode.gate_distance(3) - 5.0
		game.player.teleport(mode.course.at(s), 0.0)
		mode._last_pos = game.player.pos
		mode._until = 0.01
		step(mode, 0.05)
	t._check(mode.finished and mode.won and mode.rivals.size() == 5, "outlasting everyone wins the elimination")
	mode = start("endurance")
	var fuel: float = game.player.sim.fuel
	t._check(game.player.sim.fuel_on and fuel < 0.5, "endurance starts on a light tank")
	game.player.teleport(mode.course.at(70.0) + mode.course.right(70.0) * 10.5, 0.0)
	step(mode, 3.0)
	t._check(game.player.sim.fuel > fuel + 0.2, "the pit box refuels a stopped car")
	game.start_mode("free")
	t._check(not game.player.sim.fuel_on, "fuel use follows the settings again after an endurance race")
	# Rivals complete real laps on their own tires.
	mode = start("circuit")
	game.player.teleport(mode.course.at(12.0) + mode.course.right(12.0) * 12.0, 0.0)
	for i in 60 * 45:
		mode._step_racers(DT, 0.0)
		mode.clock += DT
	var least := INF
	for racer in mode.racers:
		least = minf(least, racer.travel)
	t._check(least > mode.course.length * 0.7, "rivals keep moving along the circuit (%d m)" % least)


func _timed() -> void:
	var mode = start("sprint")
	var bank: float = mode._bank
	follow(mode)
	t._check(mode.finished and mode.won and mode.medal == 3 and mode._bank > bank, "sprint gates add time")
	mode = start("sprint")
	step(mode, 20.0)
	t._check(mode.finished and not mode.won and mode._bank == 0.0 and mode.medal == 0, "sprint ends when the clock is empty")
	for wanted in [240.0, 40.0]:
		mode = start("speedtrap")
		for guard in 20:
			if mode.finished:
				break
			var s: float = mode.gate_distance(mode._next)
			game.player.teleport(mode.course.at(s - 0.5), 0.0)
			mode._last_pos = game.player.pos
			game.player.teleport(mode.course.at(s + 0.5), 0.0)
			game.player.speed = wanted
			step(mode)
		t._check(mode.finished and mode.won == (wanted > 200.0) and mode.score == roundf(wanted) * 5.0, "speed traps judge the sum at %d" % wanted)
	mode = start("average")
	follow(mode)
	t._check(mode.won and mode.score > 125.0 and mode.medal == 3, "a quick zone earns gold")
	mode = start("average")
	mode.clock = mode._limit
	step(mode, 0.1)
	t._check(mode.finished and not mode.won, "a slow zone is lost")
	# Ghosts: the first run races the house, the second races the first.
	game.profile.records.erase("ghosts")
	mode = start("ghost")
	t._check(mode.racers.size() == 1 and mode._ghost.is_empty(), "the house ghost stands in for a missing record")
	follow(mode, 0.5)
	var first: float = mode.clock
	t._check(mode.won and game.profile.record("ghosts").size() == 1, "a finished run is kept as the ghost")
	game.profile.records = JSON.parse_string(JSON.stringify(game.profile.records))
	mode = start("ghost")
	t._check(mode.racers.is_empty() and absf(mode._ghost_time - first) < 0.01 and mode._ghost.size() > 30, "the ghost survives a save")
	step(mode, 1.0)
	t._check(mode.rivals.size() == 1 and mode.rivals[0].distance_to(game.roads.closest(mode.rivals[0])) < 14.0, "the ghost replays the run on the road")
	follow(mode, 0.9)
	t._check(mode.finished and not mode.won and absf(mode._saved_ghosts().values()[0].time - first) < 0.01, "a slower run loses and leaves the ghost alone")
	mode = start("ghost")
	mode.clock = mode._ghost_time * 1.02
	mode._judge_ghost()
	t._check(mode.finished and not mode.won and mode.rank == 2 and mode.medal == 1 and mode.score == mode.clock, "a close ghost loss keeps bronze and the finish time")


func _highway() -> void:
	var mode = start("highway")
	step(mode, 76.0)
	t._check(mode.finished and not mode.won, "a slow highway run is lost")
	mode = start("highway")
	game.player.teleport(Vector2(-476.5, 0), 0.0)
	for i in 60:
		game.player.speed = 190.0
		game.traffic.traffic_positions = PackedVector2Array([game.player.pos + Vector2(2.4, -1.0)])
		mode._passed.clear()
		step(mode)
	t._check(mode.finished and mode.won and mode.medal == 3, "close passes score")
	mode = start("highway")
	mode._combo = 4.0
	game.player.damage = 0.3
	step(mode)
	t._check(mode._combo == 0.0, "contact breaks the combo")


func _taxi() -> void:
	# Whoever calls and wherever they go, a perfect shift is worth gold.
	var mode
	for shift in 6:
		mode = start("taxi")
		mode._random.seed = 100 + shift
		mode._next_fare()
		for leg in 6:
			game.player.teleport(mode.target, 0.0)
			mode._speed_before = 0.0
			step(mode, 1.4)
		var state := {}
		mode.hud(state)
		var points := "%d PTS" % roundi(mode.score)
		t._check(mode.finished and mode.won and mode.medal == 3 and mode.score >= mode.medals[0], "three quick trips win gold (shift %d, %s)" % [shift, points])
		t._check(state.medal_value == mode.score and state.big.text == points and mode.result_text == points, "taxi HUD and results show the same points")
	mode = start("taxi")
	for fare in 3:
		step(mode, mode._patience + 0.1)
	t._check(mode.finished and not mode.won and mode.score == 0.0, "ignored passengers leave without scoring")
	mode = start("taxi")
	game.player.teleport(mode.target, 0.0)
	step(mode, 1.4)
	game.player.damage = 0.6
	step(mode)
	t._check(not mode._aboard and mode._served == 1, "a crash ends the fare")


func _delivery() -> void:
	var mode = start("delivery")
	var addresses: PackedVector2Array = mode._drops
	t._check(addresses.size() == 4, "four addresses")
	var third := addresses[2]
	game.player.teleport(third, 0.0)
	step(mode, 0.5)
	t._check(mode.target == third, "addresses can be served in any order")
	for drop in 4:
		game.player.teleport(mode.target, 0.0)
		step(mode, 1.2)
	t._check(mode.finished and mode.won and mode._comfort == 1.0 and mode.medal == 3 and mode.score == mode.clock, "a full round wins gold and records the delivery time")
	mode = start("delivery")
	step(mode, mode._limit + 0.5)
	t._check(mode.finished and not mode.won, "closing time ends the round")
	mode = start("delivery")
	for i in 4:
		mode._last_damage = 0.0
		game.player.damage = 0.4
		step(mode)
	t._check(mode.finished and not mode.won, "broken cargo fails the round")


func _parking() -> void:
	var mode = start("parking")
	for bay in 3:
		var place: Array = mode._stages[bay]
		game.player.teleport(place[0], atan2(-place[1].x, -place[1].y))
		t._check(game.player.pos.distance_to(place[0]) < 0.6, "bay %d is reachable" % (bay + 1))
		step(mode, 1.0)
	t._check(mode.finished and mode.won and mode.medal == 3 and mode._cones == 0, "three clean bays earn gold (%d)" % mode._points)
	mode = start("parking")
	var place: Array = mode._stages[0]
	game.player.teleport(place[0], atan2(place[1].x, place[1].y))
	step(mode, 1.5)
	t._check(mode._stage == 0, "facing the wrong way does not count")
	step(mode, 41.0)
	t._check(mode.finished and not mode.won, "dawdling fails")
	mode = start("parking")
	game.player.teleport(mode._props.cones[0], 0.0)
	step(mode)
	t._check(mode._cones >= 1, "cones fall")


func _challenges() -> void:
	var mode = start("challenges")
	t._check(mode._tasks.size() == 3, "three tasks are dealt")
	step(mode, 200.0)
	t._check(mode.finished and not mode.won, "ignored challenges fail")
	var dealt := {}
	for seed_value in 12:
		mode = start("challenges")
		mode._random.seed = seed_value
		mode._tasks.clear()
		mode._begin()
		for task in mode._tasks:
			dealt[task] = true
	t._check(dealt.size() == mode.DECK.size(), "every task turns up")
	for task: String in mode.DECK:
		mode = start("challenges")
		mode._tasks = [task]
		mode.medals = [1, 1, 1]
		mode._deal()
		for i in 60 * 12:
			if mode._done:
				break
			game.player.speed = 185.0 if task != "brake" or i < 30 else 0.0
			game.player.drift = 0.7
			if mode.target.is_finite():
				game.player.teleport(mode.target, 0.0)
			game.traffic.traffic_positions = PackedVector2Array([game.player.pos + Vector2(2.6, 0)])
			if i % 70 == 0:
				mode._seen.clear()
			step(mode)
		t._check(mode._done == 1, "challenge can be completed: " + task)
	game.start_mode("free")
