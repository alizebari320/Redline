extends RefCounted
## Repeatable measurements of the computer drivers for tests/drivers.gd and the suites:
## crowded races, skill alone on the road, traffic left to itself in every district, and
## traffic that meets a player doing something silly. Everything runs from fixed seeds.

const Driver = preload("res://vehicles/ai_driver.gd")
const Catalog = preload("res://vehicles/catalog.gd")
const Traffic = preload("res://traffic.gd")
const DT := 1.0 / 60.0
const TICK := 0.05 # of traffic left to itself, one look of every driver
const DENT := 3.5 # closing speed in m/s that leaves a mark on a car ...
const HARD := 9.0 # ... and that counts as a crash
const JAM := 35.0 # seconds: two turns of the lights and a slow queue explain less
## Three sets of six cars with their drivers.
const ROSTERS := [
	[[1, 0.15], [2, 0.30], [3, 0.45], [0, 0.60], [4, 0.75], [5, 0.90]],
	[[3, 0.90], [3, 0.75], [1, 0.60], [1, 0.45], [2, 0.30], [2, 0.15]],
	[[6, 0.55], [8, 0.70], [0, 0.20], [10, 0.85], [4, 0.40], [7, 0.95]],
]
const DISTRICTS := {
	"Port Azure": Vector2(3, 80), "City gate": Vector2(470, 5), "Azure Ridge": Vector2(0, -700),
	"Linden Park": Vector2(1390, 3.5), "Market Quarter": Vector2(10, 750), "Harbour Works": Vector2(-655, 990),
	"Coral Sands": Vector2(-545, 2190), "Airfield": Vector2(706, 1591), "Coast Ring": Vector2(810.8, 500),
	"South interchange": Vector2(12, 1000), "Greenfield Vale": Vector2(2390, -50), "Mount Corvus": Vector2(1480, -1378),
	"Northwood": Vector2(-560, -1420), "Redrock Canyon": Vector2(3908, -100), "Bahdinan bazaar": Vector2(3110, 2020),
	"Castle hill": Vector2(3854, 2135), "Nizarke": Vector2(4765, 2530), "Malta": Vector2(4765, 2200), "Mount Gara": Vector2(4500, 1655),
}

var roads
var _alone := {} # times of cars that had the road to themselves


## Nanoseconds the main thread has run: unlike the clock it does not count the waiting
## on a busy machine.
static func cpu() -> int:
	var file := FileAccess.open("/proc/self/schedstat", FileAccess.READ)
	return file.get_line().get_slice(" ", 0).to_int() if file else Time.get_ticks_usec() * 1000


# --- Races ------------------------------------------------------------------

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


func driver(path: PackedVector2Array, loop: bool, who: Array, ahead: float, side: float) -> Driver:
	var ai := Driver.new()
	ai.setup(roads, Catalog.spec(who[0]), {}, who[1])
	var way := path[0].direction_to(path[1])
	ai.place(path[0] + way * ahead + Vector2(-way.y, way.x) * side, atan2(-way.x, -way.y))
	ai.follow(path, loop)
	return ai


## Seconds a car takes alone over the same distance from the same place on the grid.
func alone(path: PackedVector2Array, loop: bool, who: Array, far: float) -> float:
	var key := hash([path, loop, who, far])
	if not _alone.has(key):
		var ai := driver(path, loop, who, 0.0, 3.5)
		var time := 0.0
		while ai.progress < far and time < 200.0:
			ai.step(DT)
			time += DT
		_alone[key] = time
	return _alone[key]


## Six cars from a grid of two columns with a stopped car somewhere on the course.
func crowd(path: PackedVector2Array, loop: bool, number: int, laps := 2) -> Dictionary:
	var random := RandomNumberGenerator.new()
	random.seed = 104729 * (number + 1)
	var people: Array = ROSTERS[number % ROSTERS.size()].duplicate()
	for i in range(5, 0, -1):
		var j := random.randi_range(0, i)
		var who: Array = people[i]
		people[i] = people[j]
		people[j] = who
	var drivers: Array[Driver] = []
	for i in 6:
		drivers.append(driver(path, loop, people[i], 8.0 * (2 - i / 2) + random.randf_range(-0.5, 0.5), -3.5 if i % 2 == 0 else 3.5))
	var length := drivers[0].length
	var far := length * laps if loop else length
	var others: Array = drivers.map(func(ai): return ai.sim)
	var parked := Driver.Sim.new()
	parked.setup(roads, Catalog.spec(0))
	var at: int = drivers[0]._line.size() * random.randf_range(0.12, 0.85)
	var way: Vector2 = drivers[0]._way[at]
	parked.place(roads.closest(drivers[0]._line[at]) + Vector2(-way.y, way.x) * random.randf_range(-8.0, 8.0), atan2(-way.x, -way.y))
	others.append(parked)
	var out := {"worst": 0.0, "dents": 0, "pair": "", "when": 0.0, "passes": 0, "stuck": 0, "still": 0.0, "late": 0, "lost": 0.0, "times": [], "skills": people.map(func(who): return who[1])}
	var times := [INF, INF, INF, INF, INF, INF]
	var order := {}
	var rest := {}
	var still := [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
	var backing := [false, false, false, false, false, false]
	var time := 0.0
	var limit := 150.0 if loop else 200.0
	while time < limit and times.max() == INF:
		time += DT
		parked.advance(DT, {"gas": 0.0, "brake": 0.0, "steer": 0.0, "handbrake": true, "boost": false, "wet": 0.0, "response": 1.0})
		for i in 6:
			drivers[i].step(DT, others)
			if times[i] == INF and drivers[i].progress >= far: times[i] = time
			var now := drivers[i]._reverse > 0.0
			if now and not backing[i]: out.stuck += 1
			backing[i] = now
			if time > 4.0 and times[i] == INF and drivers[i].sim.velocity.length() < 1.0:
				still[i] += DT
				out.still = maxf(out.still, still[i])
			else: still[i] = 0.0
		for i in others.size():
			for j in range(i + 1, others.size()):
				var hit: float = others[i].collide(others[j])
				var key := i * 8 + j
				if hit > DENT:
					if time > rest.get(key, -1.0): out.dents += 1
					rest[key] = time + 0.5
					if hit > out.worst:
						out.worst = hit
						out.when = time
						out.pair = "%d+%d" % [i, j]
				if j < 6 and times[i] == INF and times[j] == INF:
					var lead := drivers[i].progress - drivers[j].progress
					if absf(lead) > 6.0:
						var first := lead > 0.0
						if order.has(key) and order[key] != first: out.passes += 1
						order[key] = first
	for i in 6:
		if times[i] == INF: out.late += 1
		else: out.lost += times[i] - alone(path, loop, people[i], far)
	out.lost /= maxf(1.0, 6 - out.late)
	out.times = times
	return out


func crowds(name: String, runs: int, first := 1) -> Dictionary:
	var path := course(name)
	var loop := name == "drift"
	var out := {"runs": runs, "hard": 0, "worst": 0.0, "median": 0.0, "dents": 0, "passes": 0, "stuck": 0, "still": 0.0, "late": 0, "lost": 0.0, "order": 0.0, "list": []}
	var hits: Array[float] = []
	for number in range(first, first + runs):
		var run := crowd(path, loop, number)
		hits.append(run.worst)
		if run.worst >= HARD:
			out.hard += 1
			out.list.append("run %d: %.1f m/s, %s after %.1f s" % [number, run.worst, run.pair, run.when])
		for key: String in ["dents", "passes", "stuck", "late"]: out[key] += run[key]
		out.still = maxf(out.still, run.still)
		out.lost += run.lost / runs
		# How well the order at the end follows skill: 1 is perfectly.
		var right := 0
		for i in 6:
			for j in range(i + 1, 6):
				right += 1 if (run.times[i] < run.times[j]) == (run.skills[i] > run.skills[j]) else -1
		out.order += right / 15.0 / runs
	hits.sort()
	out.worst = hits[-1]
	out.median = hits[hits.size() / 2]
	return out


## The same car in five pairs of hands, alone: pace, where they brake, how they steer.
func hands(name: String, id: int) -> Array:
	var path := course(name)
	var rows := []
	for skill: float in [0.0, 0.25, 0.5, 0.75, 1.0]:
		var ai := driver(path, false, [id, skill], 0.0, 3.5)
		var row := {"skill": skill, "time": 0.0, "touches": 0, "brake": 0.0, "apex": 0.0, "off": 0.0, "wander": 0.0}
		var away := PackedFloat32Array()
		var from := INF # where the present braking began
		var points := PackedFloat32Array()
		var slow := PackedFloat32Array()
		var least := INF
		while not ai.finished and row.time < 200.0:
			ai.step(DT)
			row.time += DT
			if ai.sim.hit_strength > 0.0: row.touches += 1
			ai.sim.hit_strength = 0.0
			var v := ai.sim.velocity.length()
			if ai.controls.brake > 0.15 and from == INF:
				from = ai.progress
				least = v
			if from < INF:
				least = minf(least, v)
				if v > least + 1.0: # on the gas again
					if ai.progress - from > 12.0:
						points.append(ai.progress - from)
						slow.append(least)
					from = INF
			var side: Vector2 = ai._way[ai._index].orthogonal()
			away.append(-(ai.sim.pos - ai._line[ai._index]).dot(side))
		for v in points: row.brake += v / points.size()
		for v in slow: row.apex += v / slow.size()
		for v in away: row.off += v / away.size()
		for v in away: row.wander += (v - row.off) * (v - row.off) / away.size()
		row.wander = sqrt(row.wander)
		rows.append(row)
	return rows


# --- Traffic ----------------------------------------------------------------

func town(number: int) -> Array:
	var player = load("res://drive.gd").new()
	(Engine.get_main_loop() as SceneTree).root.add_child(player)
	player.setup(roads, 0, {})
	player.teleport(Vector2(-476.5, 265), 0.0)
	var traffic = Traffic.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(traffic)
	traffic._random.seed = number
	traffic.setup(roads, player)
	traffic.set_density(1.0)
	traffic.set_enforcement(false)
	return [traffic, player]


func close(pair: Array) -> void:
	pair[0].free()
	pair[1].free()


## Watches a town: waits, jams, collisions, cars that come and go in sight.
class Watch:
	var traffic
	var at: Vector2
	var out := {"cars": 0.0, "pace": 0.0, "stand": 0.0, "longest": 0.0, "jams": 0, "where": "", "crashes": 0, "deepest": 0.0, "vanished": 0}
	var still := {}
	var touching := {}
	var seen := {}
	var _steps := 0
	var _moved := 0.0
	var _stood := 0.0
	var _count := 0

	func _init(t) -> void:
		traffic = t
		at = t._player.pos

	func look(dt: float) -> void:
		_steps += 1
		var cars: Array = traffic.civilians()
		for i in cars.size():
			var car = cars[i]
			var before: Vector2 = seen.get(car, Vector2.INF)
			seen[car] = car.pos
			if not car.pos.is_finite() or before.is_finite() and before.distance_to(car.pos) > 9.0:
				if before.is_finite() and before.distance_to(at) < traffic._draw - 25.0 and not behind(before): out.vanished += 1
				still[car] = 0.0
				if not car.pos.is_finite(): continue
			_count += 1
			_moved += car.speed
			if car.speed < 0.3:
				_stood += 1
				var time: float = still.get(car, 0.0) + dt
				if time > JAM and time - dt <= JAM: out.jams += 1
				if time > out.longest:
					out.longest = time
					out.where = "%s lane %d kind %d" % [car.pos.round(), car.road.id, car.kind]
				still[car] = time
			elif car.speed > 1.5: still[car] = 0.0
			if _steps % 2 == 0: continue
			for j in range(i + 1, cars.size()):
				var other = cars[j]
				if car.pos.distance_squared_to(other.pos) > 90.0: continue
				var key := i * 64 + j
				var deep := depth(car, other)
				if deep > 0.25:
					if not touching.has(key): out.crashes += 1
					touching[key] = true
					out.deepest = maxf(out.deepest, deep)
				elif deep == 0.0: touching.erase(key)

	## Penetration of two bodies in metres, 0 when they are clear of each other.
	static func depth(a, b) -> float:
		var reach: float = a.arm + b.arm + 1.9
		if a.pos.distance_squared_to(b.pos) > reach * reach or absf(a.height - b.height) > 3.0:
			return 0.0
		var pair := Geometry2D.get_closest_points_between_segments(a.pos - a.heading * a.arm, a.pos + a.heading * a.arm, b.pos - b.heading * b.arm, b.pos + b.heading * b.arm)
		return maxf(0.0, 1.9 - pair[0].distance_to(pair[1]))

	func behind(p: Vector2) -> bool:
		return Vector2.UP.rotated(-traffic._player.yaw).dot(p - at) < -30.0

	func result() -> Dictionary:
		out.cars = _count / maxf(1.0, _steps)
		out.pace = _moved / maxf(1.0, _count)
		out.stand = 100.0 * _stood / maxf(1.0, _count)
		return out


func district(name: String, seconds: float, number := 4) -> Dictionary:
	var pair := town(number)
	var traffic = pair[0]
	pair[1].teleport(roads.closest(DISTRICTS[name]), 0.0)
	pair[1].position.y += 50.0 # on a balloon: here nobody has to drive round the watcher
	traffic.step(TICK, 0.0)
	var watch := Watch.new(traffic)
	for i in int(seconds / TICK):
		traffic.step(TICK, 0.0)
		watch.look(TICK)
	var out := watch.result()
	close(pair)
	return out


## Lanes near a place on which to meet traffic: busy ones, each of another road.
func stretches(traffic, near: Vector2, count: int) -> Array:
	var found := []
	var used := {}
	var sites: Array = traffic.network.sites_near(near, 420.0)
	sites.sort_custom(func(a, b): return a.pos.distance_squared_to(near) < b.pos.distance_squared_to(near))
	for site in sites:
		var lane = site.lane
		var road := hash([lane.origin + lane.destination, lane.outer])
		if lane.length < 70.0 or used.has(road) or lane.kind in [load("res://world/plan.gd").RAMP, load("res://world/plan.gd").DIRT]: continue
		used[road] = true
		found.append(lane)
		if found.size() == count: break
	return found


const MEETINGS := ["Port Azure", "Linden Park", "Market Quarter", "Coral Sands", "Greenfield Vale", "Bahdinan bazaar", "Nizarke"]


## A player who leaves the car in the lane ("park"), stands in a junction ("junction"),
## or comes the wrong way down the lane at 47 km/h ("against"). For each: cars that got
## by, the longest wait, and contacts.
func meet(how: String, seconds: float, each := 2) -> Dictionary:
	var out := {"places": 0, "passed": 0, "blocked": 0, "longest": 0.0, "hits": 0, "hardest": 0.0, "crashes": 0, "jams": 0, "list": []}
	for name: String in MEETINGS:
		var pair := town(7)
		var traffic = pair[0]
		var player = pair[1]
		player.teleport(roads.closest(DISTRICTS[name]), 0.0)
		traffic.step(TICK, 0.0)
		for lane in stretches(traffic, player.pos, each):
			out.places += 1
			var s: float = lane.length * 0.55
			var p: Vector2 = lane.path.sample_baked(s)
			var way: Vector2 = lane.path.sample_baked(s - 2.0).direction_to(lane.path.sample_baked(s + 2.0))
			if how == "junction":
				p = lane.destination
				way = lane.exit
			elif how == "against":
				s = lane.length
				p = lane.path.sample_baked(s)
				way = -lane.exit
			if how == "park": # nobody parks in the very middle of a lane
				p += Vector2(-way.y, way.x) * [0.0, 0.5, -0.5, 1.0, -1.0][out.places % 5]
			player.teleport(p, atan2(-way.x, -way.y))
			traffic.reset()
			var watch := Watch.new(traffic)
			var side := {}
			var hits := 0
			var hard := 0.0
			for i in int(seconds / TICK):
				if how == "against":
					s -= 13.0 * TICK
					if s < 2.0:
						s = lane.length
						p = lane.path.sample_baked(s)
						for car in traffic.civilians(): # never out of thin air in front of somebody
							if car.pos.distance_to(p) < 45.0: s = 0.0
						if s == 0.0:
							player.sim.pos = lane.path.sample_baked(0.0) + lane.entry.orthogonal() * 60.0
							player.sim.velocity = Vector2.ZERO
							player.refresh()
							traffic.step(TICK, 0.0)
							continue
					p = lane.path.sample_baked(s)
					way = lane.path.sample_baked(s + 1.0).direction_to(lane.path.sample_baked(s - 1.0))
					if s == lane.length: player.teleport(p, atan2(-way.x, -way.y))
					player.sim.pos = p
					player.sim.yaw = atan2(-way.x, -way.y)
					player.sim.velocity = way * 13.0
				else:
					player.sim.pos = p
					player.sim.velocity = Vector2.ZERO
				player.refresh()
				player.sim.hit_strength = 0.0
				traffic.step(TICK, 0.0)
				if player.sim.hit_strength > 0.0:
					hits += 1
					hard = maxf(hard, player.sim.hit_strength)
				watch.look(TICK)
				for car in traffic.civilians():
					if not car.pos.is_finite():
						side.erase(car)
						continue
					var gap: Vector2 = car.pos - p
					var along: float = gap.dot(car.heading)
					if absf(gap.cross(car.heading)) > 4.5 or absf(along) > 40.0:
						if absf(along) > 40.0: side.erase(car)
						continue
					if along < -5.0: side[car] = true
					elif along > 5.0 and side.has(car):
						out.passed += 1
						side.erase(car)
			var seen := watch.result()
			out.hits += hits
			out.hardest = maxf(out.hardest, hard)
			out.crashes += seen.crashes
			out.jams += seen.jams
			out.longest = maxf(out.longest, seen.longest)
			if seen.jams > 0 or hits > 0: out.list.append("%s %s: %d hits (%.1f), %d jams, %.0f s %s" % [name, p.round(), hits, hard, seen.jams, seen.longest, seen.where])
		close(pair)
	return out


## Long jumps across the map, as streaming brings them: is there traffic at once, is it
## moving, and does anything stand inside something else?
func jumps() -> Dictionary:
	var pair := town(11)
	var traffic = pair[0]
	var player = pair[1]
	var out := {"jumps": 0, "cars": 0.0, "pace": 0.0, "crashes": 0, "close": 0, "longest": 0.0}
	var names := DISTRICTS.keys()
	for i in names.size():
		var at: Vector2 = roads.closest(DISTRICTS[names[(i * 7) % names.size()]])
		player.teleport(at, 0.0)
		player.position.y += 50.0
		traffic.step(TICK, 0.0)
		out.jumps += 1
		for car in traffic.civilians():
			if car.pos.is_finite() and car.pos.distance_to(player.pos) < 24.0: out.close += 1
		var watch := Watch.new(traffic)
		for frame in int(20.0 / TICK):
			traffic.step(TICK, 0.0)
			watch.look(TICK)
		var seen := watch.result()
		out.cars += seen.cars / names.size()
		out.pace += seen.pace / names.size()
		out.crashes += seen.crashes
		out.longest = maxf(out.longest, seen.longest)
	close(pair)
	return out


# --- Cost -------------------------------------------------------------------

## Microseconds of processor time for a step at 60 per second, the best of some rounds.
func cost_traffic(name: String, rounds := 6) -> float:
	var pair := town(4)
	pair[1].teleport(roads.closest(DISTRICTS[name]), 0.0)
	for i in 300: pair[0].step(DT, 0.0)
	var best := INF
	for round_index in rounds:
		var from := cpu()
		for i in 300: pair[0].step(DT, 0.0)
		best = minf(best, (cpu() - from) / 300000.0)
	close(pair)
	return best


## Six cars close together over the same stretch: [with their drivers, the cars alone].
func cost_race(name: String, rounds := 3) -> Array:
	var path := course(name)
	var best := INF
	var bare := INF
	for round_index in rounds:
		var drivers: Array[Driver] = []
		for i in 6: drivers.append(driver(path, name == "drift", ROSTERS[0][i], 8.0 * (2 - i / 2), -3.5 if i % 2 == 0 else 3.5))
		var others: Array = drivers.map(func(ai): return ai.sim)
		for i in 120:
			for ai in drivers: ai.step(DT, others)
		var spent := 0
		var controls := {"gas": 0.5, "brake": 0.0, "steer": 0.0, "handbrake": false, "boost": false, "wet": 0.0, "response": 1.15}
		for i in 1500:
			if i % 50 == 0: spent -= cpu()
			for ai in drivers: ai.step(DT, others)
			if i % 50 == 49: spent += cpu()
			for a in 6:
				for b in range(a + 1, 6): others[a].collide(others[b])
		best = minf(best, spent / 1500000.0)
		var from := cpu()
		for i in 600:
			for ai in drivers: ai.sim.advance(DT, controls)
		bare = minf(bare, (cpu() - from) / 600000.0)
	return [best, bare]
