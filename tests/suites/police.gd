extends RefCounted
## Pursuits: fairness, physics, closures, offences, searches, and clean starts and stops.

const Units = preload("res://police/units.gd")
const Roadblock = preload("res://police/roadblock.gd")
const Driver = preload("res://vehicles/ai_driver.gd")
const Catalog = preload("res://vehicles/catalog.gd")
const Job = preload("res://police/unit.gd").Job
const DT := 1.0 / 60.0
const STREET := Vector2(3.5, 400)

var player
var traffic
var force
var log: Array[String] = []


func run(t) -> void:
	_data(t)
	_plans(t)
	_stage(t)
	_levels(t)
	_stops(t)
	_closures(t)
	_spikes(t)
	_offences(t)
	_hiding(t)
	_repeatable(t)
	_country(t)
	_drivers(t)
	traffic.free()
	player.free()
	await _game(t)


func _stage(t) -> void:
	player = t._player()
	traffic = t._add("traffic")
	traffic.setup(t.roads, player)
	force = traffic.police
	force.reported.connect(func(kind, _detail): log.append(kind))


func _restart(at: Vector2 = STREET, yaw: float = 0.0, density: float = 0.0) -> void:
	log.clear()
	player.sim.damage_mode = 1
	player.sim.repair()
	player.teleport(at, yaw)
	traffic._random.seed = 5
	force.random.seed = 5
	force.strictness = 2
	force.murk = 0.0
	traffic.set_enforcement(true)
	traffic.set_density(density)
	traffic.reset()


func _tick(seconds: float, controls: Dictionary = {}) -> void:
	for i in int(seconds * 60.0):
		player.step(DT, controls)
		traffic.step(DT, 0.0)


# --- Data and pure functions ------------------------------------------------

func _data(t) -> void:
	t._check(Units.HEAT.size() == 6, "five heat levels")
	var fair := true
	var known := true
	for i in range(1, 6):
		var level: Dictionary = Units.HEAT[i]
		for type: String in level.units:
			known = known and Units.TYPES.has(type)
		if i > 1:
			var below: Dictionary = Units.HEAT[i - 1]
			fair = fair and level.fine > below.fine and level.bounty > below.bounty and level.skill > below.skill and level.search > below.search
	t._check(known, "every heat level uses known units")
	t._check(fair, "fines, rewards and difficulty grow with heat")
	var kinds := {}
	var fastest := 0.0
	for type: String in Units.TYPES:
		if type != "helicopter":
			kinds[Units.spec(type).mass] = true
			fastest = maxf(fastest, Units.TYPES[type].spec.top)
	t._check(kinds.size() == 4 and fastest < Catalog.DATA[4].top, "four different cars, none faster than the quickest player car")


func _plans(t) -> void:
	var random := RandomNumberGenerator.new()
	var bad := 0
	for i in 400:
		random.seed = i
		for spikes in [false, true]:
			for count in [2, 3]:
				var plan: Dictionary = Roadblock.plan(count, spikes, random)
				if plan.open.is_empty() or plan.cars.is_empty(): bad += 1
				for lane in plan.open:
					if lane in plan.cars or is_equal_approx(lane, plan.strip): bad += 1
				if (plan.strip != INF) != spikes or plan.strip in plan.cars: bad += 1
	t._check(bad == 0, "every closure leaves a whole lane open")


# --- Pursuits ---------------------------------------------------------------

## Drive in a circuit while the heat rises to the top, watching every unit.
func _levels(t) -> void:
	_restart(STREET, 0.0, 0.6)
	traffic.start_pursuit(1)
	t._check(traffic.heat == 1 and force.units.size() == 1 and force._asked, "heat 1 begins with one patrol asking to pull over")
	var driver := Driver.new()
	driver.setup(t.roads, player.sim.spec, {}, 0.6)
	driver.sim = player.sim
	driver.speed_limit = 26.0 # slow enough to stay in contact
	driver.follow(PackedVector2Array([Vector2(0, 400), Vector2(0, -320), Vector2(320, -320), Vector2(320, 320), Vector2(0, 320), Vector2(0, -320), Vector2(-320, -320)]))
	var last := {}
	var jump := 0.0
	var fastest := 0.0
	var appeared := 0
	var off_road := 0.0
	var seen := {}
	var types := {}
	var most := 0
	for i in int(50.0 / DT):
		if i % 480 == 479 and traffic.heat < 5 and traffic.heat > 0:
			force._escalate()
			t._check(traffic.heat == 1 + (i + 1) / 480, "pursuit reaches heat %d" % traffic.heat)
		driver.step(DT, traffic.civilians())
		traffic.step(DT, 0.0)
		force._pinned = 0.0 # this test is about units, not about arrests
		force.escape_progress = 0.0
		most = maxi(most, force.bodies.size())
		for unit in force.bodies:
			types[unit.type] = true
			seen[traffic.heat] = true
			var p: Vector2 = unit.pos
			var d: float = p.distance_to(player.pos)
			fastest = maxf(fastest, unit.velocity.length())
			off_road = maxf(off_road, p.distance_to(t.roads.closest(p)))
			if last.has(unit):
				jump = maxf(jump, p.distance_to(last[unit]))
			elif i > 0 and d < 260.0 and force.streets.visible(p, player.pos):
				appeared += 1
		last.clear()
		for unit in force.bodies: last[unit] = unit.pos
	t._check(seen.size() == 5 and types.size() == 4, "every heat level fields units and every type appears")
	t._check(appeared == 0, "units never appear in view")
	t._check(jump < 2.6, "units move continuously (%.2f m)" % jump)
	t._check(fastest < 82.0 and off_road < 14.0, "units keep to believable speeds and to the road")
	t._check(most <= 14, "the number of units is bounded (%d)" % most)
	t._check(log.has("air") and log.has("block"), "the top levels bring air support and closures " + ",".join(log))


func _stops(t) -> void:
	# Stopping for a patrol at heat 1 is a ticket, not an arrest.
	_restart()
	traffic.start_pursuit(1)
	for i in 900:
		_tick(DT)
		if traffic.heat == 0: break
	t._check(log.has("ticket") and not traffic.busted and force.fine > 0 and force.fine < Units.HEAT[1].fine, "pulling over at heat 1 costs a small ticket")
	t._check(traffic.cop_positions.is_empty(), "the patrol leaves after a ticket")
	var level := 3
	for heat in [3, 5]:
		_restart()
		traffic.start_pursuit(heat)
		var warned := false
		for i in 1200:
			_tick(DT)
			warned = warned or (traffic.capture_progress > 0.1 and not traffic.busted)
			if traffic.busted: break
		t._check(traffic.busted and warned and force.fine == Units.HEAT[force.heat].fine, "standing still at heat %d ends in an arrest" % heat)
		level = heat
	traffic.clear_pursuit()
	t._check(level == 5 and traffic.heat == 0 and force.bodies.is_empty() and not force.helicopter.active, "an arrest sends everyone home")


func _closures(t) -> void:
	var spots := [[STREET, 0.0], [Vector2(-476.5, 400), 0.0], [Vector2(400, -156.5), PI / 2]]
	# Halfway up the ridge as well, where the road bends all the time.
	var up: Array = force.streets.ahead(Vector2(-480, -520), Vector2.UP, 200.0)
	spots.append([up[0], atan2(-up[1].x, -up[1].y)])
	var placed := 0
	var wrong := ""
	for spot in spots:
		for heat in [3, 4, 5]:
			_restart(spot[0], spot[1])
			traffic.start_pursuit(heat)
			player.velocity = player.sim.forward() * 45.0
			player.sim.speed = 162.0
			force._sighted(player.pos)
			var block = force.blocks[0]
			if not force._set_block(block, Units.HEAT[heat]):
				continue
			placed += 1
			if block.center.distance_to(player.pos) < 130.0 or block.center.distance_to(t.roads.closest(block.center)) > 0.5: wrong += "position "
			if not force._unnoticed(block.center): wrong += "in view "
			var right := Vector2(-block.way.y, block.way.x)
			for unit in block.units:
				if unit.pos.distance_to(t.roads.closest(unit.pos)) > 13.0: wrong += "off the road "
				for lane in block.open:
					if absf((unit.pos - block.center).dot(right) - lane) < 5.0: wrong += "open lane "
	t._check(placed >= 9 and wrong.is_empty(), "closures stand on the road, far ahead and out of view (%d) %s" % [placed, wrong])
	# A parked unit joins the chase once the player is through.
	_restart()
	traffic.start_pursuit(3)
	player.velocity = Vector2.UP * 45.0
	force._sighted(player.pos)
	var wall = force.blocks[0]
	t._check(force._set_block(wall, Units.HEAT[3]), "places a closure on a clear street")
	var crew = wall.units[0]
	player.teleport(wall.center + wall.way * 8.0 + Vector2(-wall.way.y, wall.way.x) * wall.open[0], 0.0)
	_tick(0.1)
	t._check(crew.job != Job.BLOCK and log.has("block_passed"), "crews give chase after the closure is passed")


func _spikes(t) -> void:
	_restart()
	var block = force.blocks[0]
	var layout := {"open": [-10.5], "cars": [-3.5, 10.5], "strip": 3.5}
	block.place(Vector2(0, 200), Vector2.UP, layout, t.roads)
	var line := 200.0 + Roadblock.STRIP_AHEAD
	t._check(block.bite(Vector2(3.5, line + 0.4), Vector2(3.5, line - 0.4)) == 3, "driving across the strip hits all wheels")
	t._check(block.bite(Vector2(-10.5, line + 0.4), Vector2(-10.5, line - 0.4)) == 0 and block.bite(Vector2(3.5, line + 5), Vector2(3.5, line + 4)) == 0, "the open lane is safe")
	t._check(block.bite(Vector2(7.0, line + 0.4), Vector2(7.0, line - 0.4)) == 1, "clipping the end catches one side")
	for mode in 3:
		player.sim.damage_mode = mode
		player.sim.repair()
		force._shredded = 0.0
		force._puncture(1)
		match mode:
			0: t._check(player.sim.tires == PackedFloat32Array([1, 1, 1, 1]) and force._shredded == 0.0, "no damage: spikes are harmless")
			1: t._check(player.sim.tires[0] == 1.0 and force._shredded > 0.0, "arcade damage: spikes slow the car for a moment")
			2: t._check(player.sim.tires[0] == 0.0 and player.sim.tires[2] == 0.0 and player.sim.tires[1] == 1.0, "full damage: spikes puncture the tyres on that side")
	player.sim.damage_mode = 1
	player.sim.repair()
	force.reset()
	t._check(not block.active and not block.visible, "closures are cleared")


# --- Offences ---------------------------------------------------------------

## Put a patrol beside the road and drive past it.
func _pass_by(way: Vector2, speed: float, lane: float, seconds: float, with_patrol: bool = true) -> void:
	_restart(Vector2(lane, 300), atan2(-way.x, -way.y))
	force._beat_wait = 99.0
	if with_patrol:
		var unit = force._deploy("patrol", Vector2(3.5, 262), Vector2.UP)
		unit.job = Job.CRUISE
		force.patrols.append(unit)
	for i in int(seconds / DT):
		player.velocity = way * speed / 3.6
		player.sim.speed = speed
		player.pos = Vector2(lane, player.pos.y + way.y * speed / 3.6 * DT)
		traffic.step(DT, 0.0)
		if traffic.heat > 0: return


func _offences(t) -> void:
	_pass_by(Vector2.UP, 100.0, 10.5, 5.0)
	t._check(traffic.heat == 0 and force.offences.notice < 0.5, "driving past a patrol at 100 km/h is fine")
	_pass_by(Vector2.UP, 205.0, 10.5, 3.0)
	t._check(traffic.heat == 1 and log.has("start"), "speeding past a patrol starts a pursuit")
	t._check(force.units.size() == 1 and force.patrols.is_empty(), "the witness gives chase itself")
	_pass_by(Vector2.UP, 190.0, 10.5, 3.0, false)
	t._check(traffic.heat == 0 and force.offences.notice == 0.0, "nobody reports the same speed on an empty road")
	_pass_by(Vector2.UP, 90.0, -10.5, 2.4)
	t._check(force.offences.latest == "wrong way" and force.offences.notice > 0.3, "the wrong side of the road is noticed")
	force.offences.notice = 0.4
	for i in 60 * 4: force.offences.step(DT, player, t.roads, force.streets, 0, false, 0.0 + 1.0, false)
	player.sim.speed = 0.0
	for i in 60 * 5: force.offences.step(DT, player, t.roads, force.streets, 0, false, 1.0, false)
	t._check(force.offences.notice < 0.2, "attention fades")
	# Crossing a red light under a patrol's nose.
	force.offences.clear()
	player.teleport(Vector2(3.5, 150), 0.0)
	player.velocity = Vector2.UP * 20.0
	player.sim.speed = 72.0
	force.offences.step(DT, player, t.roads, force.streets, 1, true, 1.0, true)
	player.pos = Vector2(3.5, 172)
	force.offences.step(DT, player, t.roads, force.streets, 1, true, 1.0, true)
	t._check(force.offences.latest == "red light" and force.offences.notice > 0.3, "running a red light is noticed")
	force.offences.clear()
	force.offences._junction = -1
	force.offences.step(DT, player, t.roads, force.streets, 0, true, 1.0, true)
	t._check(force.offences.notice == 0.0, "a green light is not an offence")
	# Contact with a patrol.
	_restart(Vector2(3.5, 300))
	force._beat_wait = 99.0
	var unit = force._deploy("patrol", Vector2(3.5, 294), Vector2.UP)
	force.patrols.append(unit)
	player.velocity = Vector2.UP * 28.0
	player.sim.speed = 100.0
	for i in 20: _tick(DT, {"gas": 1.0})
	t._check(traffic.heat > 0 and log.has("rammed") and unit.velocity.length() > 3.0, "ramming a patrol starts a pursuit and shoves the car")
	# Nothing may happen while the police are off duty.
	for off in ["enforcement", "setting"]:
		_restart(Vector2(10.5, 300))
		if off == "enforcement": traffic.set_enforcement(false)
		else: force.strictness = 0
		for i in 60 * 14:
			player.velocity = Vector2.UP * 70.0
			player.sim.speed = 252.0
			traffic.police.crash(30.0, true)
			traffic.step(DT, 0.0)
		t._check(traffic.heat == 0 and traffic.cop_positions.is_empty(), "no police with " + off + " off")
	traffic.set_enforcement(false)
	traffic.start_pursuit(3)
	t._check(traffic.heat == 0, "no pursuit in modes without police")


func _hiding(t) -> void:
	var bay: Vector2 = force.hideouts.places[1]
	_restart(bay + force.hideouts.ways[1] * 60.0)
	traffic.start_pursuit(4)
	_tick(0.5)
	player.teleport(bay, atan2(-force.hideouts.ways[1].x, -force.hideouts.ways[1].y))
	for unit in force.units.duplicate():
		force.units.erase(unit)
		force._dismiss(unit)
	force._reply = 999.0
	force._air_wait = 0.0
	_tick(0.2)
	t._check(force.hidden and not force.player_seen and force.state != "idle", "a covered bay hides a stopped car")
	force._reply = 999.0
	force._air_wait = 999.0
	_tick(2.5)
	t._check(force.state == "search" and force.search_center.is_finite() and force.search_radius >= Units.HEAT[4].radius, "losing sight starts a search with a zone")
	var before: float = traffic.escape_progress
	force._reply = 0.0
	_tick(3.0)
	var goals := {}
	var searching := 0
	for unit in force.units:
		if unit.job == Job.SEARCH:
			searching += 1
			goals[unit.goal] = true
	t._check(searching > 0 and goals.size() == searching, "search parties spread over different junctions")
	t._check(traffic.escape_progress > before, "the search runs down")
	for i in 60 * 20:
		_tick(DT)
		force._reply = 999.0
		if traffic.escaped: break
	t._check(traffic.escaped and force.bounty >= Units.HEAT[4].bounty, "waiting it out under cover escapes heat 4")
	traffic.clear_pursuit()
	_tick(0.1)
	t._check(traffic.heat == 0 and force.units.is_empty() and force.state == "cooldown" and not traffic.escaped, "an escape ends in a cooldown")
	_tick(26.0)
	t._check(force._leaving.is_empty() and force.state == "idle", "units drive away and the cooldown ends")


func _repeatable(t) -> void:
	var runs: Array = []
	for i in 2:
		_restart()
		force._clock = 0.0
		traffic._clock = 0.0
		traffic.start_pursuit(4)
		_tick(9.0, {"gas": 0.7, "steer": 0.02})
		runs.append([player.pos, traffic.cop_positions.duplicate(), force.random.state])
	t._check(runs[0] == runs[1], "the same seed gives the same pursuit")
	if runs[0] != runs[1]: print("NOTE ", runs)


# --- The wider network ------------------------------------------------------

## A high-level pursuit on every class of road outside the city: units stay on
## the asphalt and their own level, and closures fit the road.
func _country(t) -> void:
	var seen := {}
	var placed := 0
	for link in t.roads.net.links:
		var middle: int = link.first + link.count / 2
		var id: int = t.roads._legacy + mini(middle, link.first + link.count - 2)
		var kind: String = t.roads.road_class(id)
		if link.length < 700.0 or seen.has(kind):
			continue
		seen[kind] = true
		var way: Vector2 = t.roads.direction_of(id)
		var start: Vector2 = t.roads.net.points[id - t.roads._legacy]
		_restart(force.streets.lane_at(start, way), atan2(-way.x, -way.y))
		player.sim.segment = id
		traffic.start_pursuit(4)
		var driver = Driver.new()
		driver.setup(t.roads, player.sim.spec, {}, 0.5)
		driver.sim = player.sim
		driver.speed_limit = 24.0
		var line: Array = [start]
		for i in range(1, 12): line.append(force.streets.ahead(start, way, 60.0 * i, 0, id)[0])
		driver.follow(PackedVector2Array(line))
		var off := 0
		var jump := 0.0
		var met := 0
		var closures := 0
		var bad := 0
		var before := {}
		for frame in 1200:
			player.step(DT, driver._drive(DT, []))
			traffic.step(DT, 0.0)
			met = maxi(met, force.units.size())
			for unit in force.units:
				var sim = unit.ai.sim
				if t.roads.clearance(sim.pos, sim.segment) > -0.5: off += 1
				if before.has(unit) and before[unit][1] == unit.number: jump = maxf(jump, before[unit][0].distance_to(sim.pos))
				before[unit] = [sim.pos, unit.number]
			for block in force.blocks:
				if block.active:
					closures += 1
					if t.roads.clearance(block.center) > -3.0 or absf(block.open[0]) > t.roads.half_width(t.roads.segment_at(block.center)): bad += 1
		t._check(met > 0 and off == 0 and jump < 1.5 and bad == 0, "a pursuit works on a %s" % kind)
		# A closure ahead of a fast car, when the road leaves room for a fair one.
		_restart(force.streets.lane_at(start, way), atan2(-way.x, -way.y))
		player.sim.segment = id
		traffic.start_pursuit(5)
		player.velocity = way * 40.0
		force._sighted(player.pos)
		var block = force.blocks[0]
		if force._set_block(block, Units.HEAT[5]):
			placed += 1
			var segment: int = t.roads.segment_at(block.center)
			var half: float = t.roads.half_width(segment)
			var fits: bool = absf(block.way.dot(t.roads.direction_of(segment))) > 0.9 and block.center.distance_to(player.pos) > 125.0
			for unit in block.units:
				var sim = unit.ai.sim
				fits = fits and t.roads.clearance(sim.pos, sim.segment) < -0.5
				for lane: float in block.open:
					var free: Vector2 = block.center + Vector2(-block.way.y, block.way.x) * lane
					fits = fits and sim.pos.distance_to(free) > 2.0 and absf(lane) < half - 1.0
			t._check(fits and block.open.size() > 0, "a closure on a %s fits the road and leaves a way through" % kind)
	t._check(placed >= 3, "closures are used outside the city")
	t._check(seen.size() >= 4, "pursuits tried on many classes of road")


## An average driver in the starter car: no nitro, no plan beyond taking turnings
## the police are not in. The later levels need a better driver and car.
func _drivers(t) -> void:
	for level in [1, 2, 3]:
		var free := false
		var longest := 0.0
		for attempt in 6:
			var seconds := _flee(t, level, attempt, 0.5, 0, 75.0)
			longest = maxf(longest, absf(seconds))
			if seconds > 0.0:
				free = true
				break
		t._check(free, "an average driver can escape heat %d" % level)
		t._check(longest > 15.0, "but not at once (%.0f s)" % longest)
	var held := 0.0
	for attempt in 2:
		held += absf(_flee(t, 5, attempt, 0.8, 4, 40.0))
	t._check(held > 40.0, "a good driver in a fast car survives heat 5 for a while (%.0f s)" % held)


## Returns the seconds until the escape, negative without one.
func _flee(t, level: int, seed_value: int, skill: float, car: int, limit: float) -> float:
	_restart(STREET, 0.0, 0.7)
	traffic._random.seed = seed_value
	force.random.seed = seed_value
	var random := RandomNumberGenerator.new()
	random.seed = seed_value * 77 + 5
	var driver := Driver.new()
	var spare = player.sim
	driver.setup(t.roads, Catalog.spec(car), {}, skill)
	driver.swing = 3.0
	driver.sim.damage_mode = 1
	player.sim = driver.sim
	player.teleport(STREET, 0.0)
	traffic.start_pursuit(level)
	var map = force.streets
	var before := -1
	var next: int = map.nodes.find(Vector2(0, 320))
	var after := -1
	var clock := 0.0
	while clock < limit and not traffic.busted and not traffic.escaped:
		clock += DT
		if after < 0 or player.pos.distance_squared_to(map.nodes[next]) < 900.0:
			if after >= 0:
				before = next
				next = after
			after = _turning(map, before, next, random)
			driver.follow(PackedVector2Array([player.pos, map.nodes[next], map.nodes[after]]))
		driver.step(DT, traffic.civilians())
		traffic.step(DT, 0.0)
	var won: bool = traffic.escaped
	traffic.reset()
	player.sim = spare
	return clock if won else -clock


func _turning(map, before: int, next: int, random: RandomNumberGenerator) -> int:
	var best := before
	var score := -INF
	var node: Vector2 = map.nodes[next]
	var way: Vector2 = player.pos.direction_to(node)
	for option: int in map.links[next]:
		var to: Vector2 = node.direction_to(map.nodes[option])
		if option == before or to.dot(way) < -0.7: continue
		var merit := random.randf() * 0.8 + (0.6 if absf(to.dot(way)) < 0.7 else 0.0)
		for unit in force.units:
			var gap: Vector2 = unit.pos - node
			if gap.length() < 220.0 and gap.normalized().dot(to) > 0.75: merit -= 1.2
		if merit > score:
			score = merit
			best = option
	return best


# --- Whole game -------------------------------------------------------------

func _game(t) -> void:
	var game = await t.launch()
	if not game:
		return
	var police = game.module("police")
	force = game.traffic.police
	t._check(police != null and police.force == force, "the police module finds the force")
	game.start_mode("pursuit")
	for i in 230:
		await t.physics_frame
		if game.game_state == "drive": break
	for i in 20: await t.physics_frame
	game._update_hud()
	var state: Dictionary = game.hud._state
	t._check(state.police_state == "chase" and state.cops is PackedVector2Array and state.cops.size() == state.cop_types.size(), "the HUD gets the state and the unit types")
	t._check(state.has("search_center") and state.has("search_radius") and state.has("player_seen"), "the HUD gets the search zone")
	game.pause_drive()
	var places: PackedVector2Array = game.traffic.cop_positions.duplicate()
	var clock: float = force._clock
	for i in 5: await t.physics_frame
	t._check(force._clock == clock and places == game.traffic.cop_positions, "a pause stops the pursuit")
	t._check(police.radio._voices.all(func(voice): return not voice.playing), "a pause silences the sirens")
	game.command("resume")
	# Only modes that allow police may have any.
	for id in ["race", "drag", "pursuit", "free"]:
		game.start_mode(id)
		var allowed: bool = id == "free" or game.Registry.TABLE[id].police
		t._check(force.enforcement == allowed and (force.heat > 0) == (id == "pursuit"), "police follow the rules of " + id)
	# Rewards, fines and the record.
	var record: Dictionary = game.profile.record("police")
	var pursuits: int = record.pursuits
	game.traffic.start_pursuit(3)
	t._check(record.pursuits == pursuits + 1 and record.top_heat >= 3, "pursuits are counted")
	var credits: int = game.profile.credits
	force.escape_progress = 1.0
	await t.physics_frame
	await t.physics_frame
	t._check(game.traffic.heat == 0 and game.profile.credits >= credits + Units.HEAT[3].bounty and record.escapes >= 1, "an escape pays the bounty of its heat")
	game.traffic.start_pursuit(4)
	credits = game.profile.credits
	force._pinned = 99.0
	await t.physics_frame
	await t.physics_frame
	t._check(game.profile.credits == credits - Units.HEAT[4].fine and record.arrests >= 1 and force.bodies.is_empty(), "an arrest costs the fine of its heat")
	t._check(game.player.pos.distance_to(game.SPAWN) < 3.0, "and ends at the harbour")
	# Off duty by choice.
	game.traffic.start_pursuit(2)
	game.change_setting("police", -game.profile.settings.police)
	t._check(force.heat == 0 and force.strictness == 0, "the police setting ends a chase in free drive")
	game.change_setting("police", 2)
	# Starting and stopping again reuses cars instead of building new ones.
	for i in 2:
		game.traffic.start_pursuit(5)
		game.traffic.clear_pursuit()
	var nodes: int = game.traffic.police.get_child_count()
	for i in 6:
		game.traffic.start_pursuit(5)
		for j in 3: await t.physics_frame
		game.traffic.clear_pursuit()
	t._check(game.traffic.police.get_child_count() == nodes, "repeated pursuits reuse their cars")
	game._save()
	var saved = load("res://profile.gd").new()
	saved.restore()
	t._check(saved.record("police").get("pursuits", 0) == record.pursuits, "the police record is saved")
	await t.close(game)
