extends RefCounted
## The multi-storey car park: floors and ramps lie above one another, and a car
## must never change storey except by driving up or down a ramp.

const Net = preload("res://world/network.gd")
const Plan = preload("res://world/plan.gd")
const Sim = preload("res://vehicles/vehicle_sim.gd")
const Catalog = preload("res://vehicles/catalog.gd")
const DT := 1.0 / 60.0
var t
var roads
var net


func run(harness) -> void:
	t = harness
	roads = t.roads
	net = roads.net
	for data: Dictionary in Plan.GARAGES:
		_stack(data)
		_climb(data)
		_bumps(data)
		_reset(data)
		_hunted(data)


func _parts(data: Dictionary) -> Array:
	return net.links.filter(func(link): return link.garage >= 0 and link.name == data.name)


func _stack(data: Dictionary) -> void:
	var parts := _parts(data)
	var floors := parts.filter(func(link): return link.kind == Plan.LOT)
	t._check(floors.size() == data.levels and data.levels >= 3, "%s has %d storeys" % [data.name, floors.size()])
	# Wherever two of its roads overlap they are a storey apart, or meet at the same height.
	var least := INF
	var touching := 0.0
	for a in parts:
		for i in range(a.first, a.first + a.count - 1):
			for t0: float in [0.0, 0.5]:
				var p: Vector2 = net.points[i].lerp(net.points[i + 1], t0)
				var h: float = net.height_at(i, p)
				for b in parts:
					if b.id == a.id: continue
					for k in range(b.first, b.first + b.count - 1):
						var q := Geometry2D.get_closest_point_to_segment(p, net.points[k], net.points[k + 1])
						if q.distance_to(p) > b.half: continue
						var gap := absf(net.height_at(k, p) - h)
						if gap < 2.0: touching = maxf(touching, gap)
						else: least = minf(least, gap)
	t._check(least > roads.LEVEL + 1.0 and touching < 0.25, "roads of the building are %.1f m apart, or join level (%.2f)" % [least, touching])
	var steep := 0.0
	for part in parts:
		for i in range(part.first, part.first + part.count - 1):
			steep = maxf(steep, absf(net.heights[i + 1] - net.heights[i]) / maxf(1.0, net.lens[i]))
	t._check(steep < 0.12, "ramps climb at %.0f%% at most" % (steep * 100.0))
	t._check(roads.in_tunnel(roads._legacy + floors[0].first) and not roads.in_tunnel(roads._legacy + floors[-1].first), "the lower storeys are roofed, the top one is open")


## The way from the street to the roof, in order.
func _way_up(data: Dictionary) -> PackedVector3Array:
	var line := PackedVector3Array([Vector3(net.joint_named(data.from).pos.x, 0, net.joint_named(data.from).pos.y)])
	for part in _parts(data):
		for i in range(part.first, part.first + part.count):
			line.append(Vector3(net.points[i].x, net.heights[i], net.points[i].y))
	return line


func _climb(data: Dictionary) -> void:
	var up := _way_up(data)
	var down := up.duplicate()
	down.reverse()
	var car := Sim.new()
	car.setup(roads, Catalog.spec(0))
	car.place(Vector2(up[0].x, up[0].z), atan2(-data.way.x, -data.way.y))
	for trip: Array in [["up", up], ["down", down]]:
		var line: PackedVector3Array = trip[1]
		var goal := 1
		var jump := 0.0
		var off := 0.0
		var last: float = car.ground_at(car.pos)
		var frames := 0
		while goal < line.size() and frames < 60 * 240:
			frames += 1
			var aim := Vector2(line[goal].x, line[goal].z)
			if car.pos.distance_to(aim) < 5.0:
				goal += 1
				continue
			var want: float = car.forward().angle_to(aim - car.pos)
			var pace := 5.0 if absf(want) > 0.3 else 9.0
			car.advance(DT, {"steer": clampf(want * 3.0, -1.0, 1.0), "gas": 1.0 if car.velocity.length() < pace else 0.0, "brake": 1.0 if car.velocity.length() > pace + 2.0 else 0.0, "handbrake": false, "boost": false})
			var h: float = car.ground_at(car.pos)
			jump = maxf(jump, absf(h - last))
			off = maxf(off, maxf(h - maxf(line[goal - 1].y, line[goal].y), minf(line[goal - 1].y, line[goal].y) - h))
			last = h
		t._check(goal == line.size(), "a car drives %s in %.0f s (%d of %d)" % [trip[0], frames / 60.0, goal, line.size()])
		t._check(jump < 0.15 and off < 2.0, "without leaving its storey: steps of %.3f m, %.1f m from the plan" % [jump, off])


## Drive wildly on every storey: into every wall, sideways, at speed.
func _bumps(data: Dictionary) -> void:
	var random := RandomNumberGenerator.new()
	random.seed = 77
	var car := Sim.new()
	car.setup(roads, Catalog.spec(0))
	var worst := 0.0
	var outside := 0.0
	var seen := {}
	for part in _parts(data):
		for round in 5:
			var i: int = part.first + random.randi_range(0, part.count - 2)
			car.place(net.points[i].lerp(net.points[i + 1], random.randf()), random.randf() * TAU)
			car.segment = roads._legacy + i
			car.velocity = Vector2.from_angle(random.randf() * TAU) * random.randf_range(5.0, 45.0)
			var last: float = car.ground_at(car.pos)
			var steer := 0.0
			for frame in 60 * 8:
				if frame % 40 == 0: steer = random.randf_range(-1.0, 1.0)
				car.advance(DT, {"steer": steer, "gas": 1.0 if frame % 200 < 150 else 0.0, "brake": 0.0 if frame % 200 < 150 else 1.0, "handbrake": frame % 90 > 80, "boost": frame % 300 < 60})
				var h: float = car.ground_at(car.pos)
				worst = maxf(worst, absf(h - last))
				last = h
				outside = maxf(outside, roads.clearance(car.pos, car.segment))
				seen[roundi(h / data.rise)] = true
	t._check(worst < 0.35, "no crash or slide moves a car to another storey (largest step %.2f m)" % worst)
	t._check(outside < 0.05, "nor through a wall (%.2f m)" % outside)
	t._check(seen.size() == data.levels, "every storey was tried %s" % [seen.keys()])


## Asking for help on an upper storey puts the car back on that storey.
func _reset(data: Dictionary) -> void:
	var car := Sim.new()
	car.setup(roads, Catalog.spec(0))
	var wrong := 0
	for part in _parts(data):
		for i in range(part.first, part.first + part.count - 1):
			var p: Vector2 = net.points[i].lerp(net.points[i + 1], 0.5)
			var h: float = net.height_at(i, p)
			car.segment = roads._legacy + i
			var room: float = roads.half_width(car.segment) - 1.5 # as main.gd does it
			for lane: float in [3.5, -3.5, 10.5, -10.5]:
				car.segment = roads._legacy + i
				var point: Vector2 = roads.closest(p, car.segment)
				var way: Vector2 = roads.recovery_direction(point, data.way, car.segment)
				car.place(point + way.orthogonal() * clampf(lane, -room, room), atan2(-way.x, -way.y))
				if absf(car.ground_at(car.pos) - h) > 2.0:
					wrong += 1
					if wrong < 4: print("NOTE %s storey %d lane %.1f: %.1f, not %.1f" % [Plan.CLASS_NAMES[part.kind], part.garage, lane, car.ground_at(car.pos), h])
	t._check(wrong == 0, "a reset keeps the storey (%d wrong)" % wrong)
	# A saved position has no height: the car starts on the ground floor.
	var fresh := Sim.new()
	fresh.setup(roads, Catalog.spec(0))
	fresh.place(Vector2(data.at.x, data.at.z) + data.way * float(data.long) * 0.5, 0.0)
	t._check(absf(fresh.ground_at(fresh.pos) - data.at.y) < 0.1, "a saved position lies on the ground floor")


## Police and a car on an upper storey: units keep their level, and one that
## stands on the floor below cannot make an arrest.
func _hunted(data: Dictionary) -> void:
	var player = t._player()
	var traffic = t._add("traffic")
	traffic.setup(roads, player)
	traffic._random.seed = 5
	traffic.police.random.seed = 5
	traffic.set_enforcement(true)
	traffic.set_density(0.0)
	traffic.reset()
	var decks := _parts(data).filter(func(link): return link.kind == Plan.LOT)
	var middle: Vector2 = Vector2(data.at.x, data.at.z) + data.way * float(data.long) * 0.5
	for storey: int in [1, 0]:
		player.sim.segment = roads._legacy + decks[storey].first
		player.teleport(middle, 0.0)
		traffic.reset()
		traffic.start_pursuit(3)
		var jump := 0.0
		var off := 0
		var before := {}
		var crew = null
		for frame in 60 * 12:
			player.step(DT, {})
			if crew == null and not traffic.police.units.is_empty():
				crew = traffic.police.units[0]
			if crew != null:
				# One crew parks beside the player on the ground floor.
				crew.ai.sim.segment = roads._legacy + decks[0].first
				crew.ai.sim.place(middle + data.way * 5.5, 0.0)
			traffic.step(DT, 0.0)
			for unit in traffic.police.units:
				if unit == crew: continue
				var h: float = unit.ai.sim.ground_at(unit.pos)
				off += int(roads.clearance(unit.pos, unit.ai.sim.segment) > 0.0)
				if before.has(unit) and before[unit][0] == unit.number: jump = maxf(jump, absf(before[unit][1] - h))
				before[unit] = [unit.number, h]
			if traffic.police.busted: break
		t._check(crew != null and off == 0 and jump < 0.6, "police drive safely around the building (%d off, step %.2f)" % [off, jump])
		t._check(traffic.police.busted == (storey == 0), "a crew on the ground floor %s" % ("arrests a car there" if storey == 0 else "cannot arrest a car above it"))
	traffic.free()
	player.free()
