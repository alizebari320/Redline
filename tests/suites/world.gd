extends RefCounted
## The enlarged map: road network, terrain, streaming, traffic and people.

const Plan = preload("res://world/plan.gd")
const Network = preload("res://world/network.gd")
const Sim = preload("res://vehicles/vehicle_sim.gd")
const Catalog = preload("res://vehicles/catalog.gd")
const Terrain = preload("res://world/terrain.gd")
const Lots = preload("res://world/lots.gd")
const Chunk = preload("res://world/chunk.gd")
const DT := 1.0 / 60.0

var t
var roads
var net


func run(harness) -> void:
	t = harness
	roads = t.roads
	net = roads.net
	_original()
	_shape()
	_crossings()
	_levels()
	_routes()
	_drive()
	_mouths()
	_paved()
	await _stream()


## The first city and the ridge answer every query as they always did.
func _original() -> void:
	var rows: Array = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/original_roads.json"))
	var wrong := 0
	for row: Array in rows:
		var p := Vector2(row[0], row[1])
		var q := Vector2(row[8], row[9])
		var path: PackedVector2Array = roads.route(p, q)
		var length := 0.0
		for i in range(1, path.size()):
			length += path[i - 1].distance_to(path[i])
		var same: bool = roads.closest(p).distance_to(Vector2(row[2], row[3])) < 0.002
		same = same and roads.confine(p).distance_to(Vector2(row[4], row[5])) < 0.002
		same = same and absf(roads.altitude(p) - row[6]) < 0.002 and roads.district(p) == row[7]
		same = same and path.size() == int(row[10]) and absf(length - row[11]) < 0.05
		var way: Vector2 = roads.recovery_direction(roads.closest(p), Vector2.from_angle(rows.find(row)))
		same = same and way.distance_to(Vector2(row[12], row[13])) < 0.002
		if not same:
			wrong += 1
			if wrong < 4: print("NOTE differs at ", p, " -> ", q)
	t._check(rows.size() > 400 and wrong == 0, "%d of %d queries changed on the original streets" % [wrong, rows.size()])


func _shape() -> void:
	var steep := ""
	var gap := ""
	var total := 0.0
	for link in net.links:
		var limit := 0.10 if link.kind == Plan.HIGHWAY else 0.145
		if link.kind != Plan.HIGHWAY or link.side_path == 0:
			total += link.length
		for i in range(link.first, link.first + link.count - 1):
			var slope: float = absf(net.heights[i + 1] - net.heights[i]) / maxf(net.lens[i], 0.5)
			if slope > limit:
				steep = "%s %.2f at %s" % [link.name, slope, net.points[i]]
			if net.points[i].distance_to(net.points[i + 1]) > 40.0:
				gap = "%s at %s" % [link.name, net.points[i]]
			if i > link.first and link.kind != Plan.LOT:
				var turn: float = absf(net.dirs[i - 1].angle_to(net.dirs[i]))
				var bend: float = turn / maxf(0.1, minf(net.lens[i - 1], net.lens[i]))
				if bend > 1.0 / link.half and turn > 0.05:
					gap = "%s folds at %s" % [link.name, net.points[i]]
		for end in 2:
			var joint = net.joints[link.b if end else link.a]
			var p: Vector2 = net.points[link.first + (link.count - 1 if end else 0)]
			var h: float = net.heights[link.first + (link.count - 1 if end else 0)]
			if joint.kind != Network.MERGE and (p.distance_to(joint.pos) > 0.1 or absf(h - joint.height) > 0.05):
				gap = "%s misses its junction at %s" % [link.name, p]
			if joint.kind == Network.MERGE and (p.distance_to(joint.pos) > 5.0 or absf(h - joint.height) > 0.3):
				gap = "%s misses the carriageway at %s by %.2f, %.2f" % [link.name, p, p.distance_to(joint.pos), h - joint.height]
	t._check(steep.is_empty(), "road too steep: " + steep)
	t._check(gap.is_empty(), "road shape: " + gap)
	t._check(total > 60000.0, "more than 60 km of new road (%d m)" % total)


## Where two corridors overlap they share a junction or keep a safe height.
func _crossings() -> void:
	var clash := ""
	var over := 0
	for i in net.points.size():
		if net.lens[i] <= 0.0: continue
		var link = net.links[net.owner[i]]
		for j in net.near((net.points[i] + net.points[i + 1]) * 0.5):
			if j <= i or net.owner[j] == net.owner[i]: continue
			var other = net.links[net.owner[j]]
			var pair := Geometry2D.get_closest_points_between_segments(net.points[i], net.points[i + 1], net.points[j], net.points[j + 1])
			if pair[0].distance_to(pair[1]) > net.halves[i] + net.halves[j]: continue
			var step: float = absf(net.height_at(i, pair[0]) - net.height_at(j, pair[1]))
			if step > 5.0:
				over += 1
				continue
			var shared: bool = link.a in [other.a, other.b] or link.b in [other.a, other.b]
			# A slip road overlaps the carriageway on both sides of its merge,
			# and short links may reach past one junction to the next.
			for id in [link.a, link.b]:
				shared = shared or net.joints[id].pos.distance_to(pair[0]) < 75.0
			if not shared or step > 0.9:
				clash = "%s and %s at %s, %.1f m apart" % [link.name, other.name, pair[0], step]
	t._check(clash.is_empty(), "roads clash: " + clash)
	t._check(over > 20, "bridges cross above other roads (%d)" % over)
	var original := ""
	for i in net.points.size():
		if net.lens[i] <= 0.0: continue
		var p: Vector2 = (net.points[i] + net.points[i + 1]) * 0.5
		var gate: float = INF
		for joint in net.joints:
			if joint.kind == Network.GATE: gate = minf(gate, joint.pos.distance_to(p))
		if gate > 40.0 and p.distance_to(roads._project(p, roads.edges[roads._edge(p)])) < 14.0 + net.halves[i]:
			original = str(p)
	t._check(original.is_empty(), "new road runs into the original streets at " + original)


## Drive along both roads of every crossing and stay on the right one.
func _levels() -> void:
	var lost := 0
	var checked := 0
	for link in net.links:
		var id := -1
		for s in range(1, int(link.length), 3):
			var at: Array = net.along(link, s)
			var p := Vector2(at[0].x, at[0].z)
			var offset: Vector2 = at[1].orthogonal() * (link.half - 1.5) * (1.0 if s % 2 else -1.0)
			if id < 0: id = roads._legacy + int(at[2])
			var before: float = at[0].y
			id = roads.segment_at(p + offset, id)
			checked += 1
			var limit := 2.5 if link.kind in [Plan.LOT, Plan.RAMP] else 1.8
			if absf(roads.altitude(p + offset, id) - before) > limit:
				lost += 1
				if lost < 4: print("NOTE level lost on %s at %s: %.1f, road %.1f" % [link.name, p, roads.altitude(p + offset, id), before])
				id = roads._legacy + int(at[2])
	t._check(lost == 0 and checked > 20000, "a car keeps its level (%d of %d)" % [lost, checked])
	# The same spot, above and below.
	var spot := Vector2(810.8, 0.0)
	var below: int = roads.segment_at(Vector2(700, 0))
	for x in range(700, 812, 2): below = roads.segment_at(Vector2(x, 0), below)
	var above: int = roads.segment_at(Vector2(810.8, 200))
	for z in range(200, -1, -2): above = roads.segment_at(Vector2(810.8, z), above)
	t._check(roads.road_name(below) == "Azure Parkway" and roads.altitude(spot, below) < 0.5, "under the highway bridge")
	t._check(roads.road_class(above) == "bridge" and roads.altitude(spot, above) > 7.0, "on the highway bridge")
	t._check(roads.confine(spot + Vector2(30, 0), above).distance_to(spot) < 8.6, "the bridge has edges")
	t._check(roads.confine(spot + Vector2(30, 0), below).x > 840.0, "the street below continues")


func _routes() -> void:
	var stops := {"city": Vector2(0, 0), "ridge": Vector2(0, roads.bridge_z)}
	for key in ["s2", "h6", "b12", "a4", "c3", "sum", "f2", "mk2", "cape", "grid", "l3", "w2"]:
		var at: Vector3 = Plan.NODES[key]
		stops[key] = Vector2(at.x, at.z)
	var bad := ""
	var worst := 0.0
	for from: String in stops:
		for to: String in stops:
			if from == to: continue
			var path: PackedVector2Array = roads.route(stops[from], stops[to])
			var length := 0.0
			for i in range(1, path.size()):
				length += path[i - 1].distance_to(path[i])
				if path[i - 1].distance_to(path[i]) > 165.0: bad = "jump %s to %s" % [from, to]
			if path.size() < 2 or path[-1].distance_to(stops[to]) > 40.0: bad = "%s to %s" % [from, to]
			worst = maxf(worst, length / (stops[from].distance_to(stops[to]) + 600.0))
	t._check(bad.is_empty(), "route " + bad)
	t._check(worst < 4.0, "routes are direct enough (%.1f)" % worst)


## The real car over the ring bridge above a street, then through the tunnel.
func _drive() -> void:
	for case: Array in [[Vector2(810.8, 300), Vector2(810.8, -330), 7.0], [Vector2(420, 0), Vector2(1050, 0), -1.0],
			[Vector2(-250, -1409.2), Vector2(650, -1409.2), 18.0]]:
		var car := Sim.new()
		car.setup(roads, Catalog.spec(0))
		var way: Vector2 = case[0].direction_to(case[1])
		car.place(case[0], atan2(-way.x, -way.y))
		var low := INF
		var high := -INF
		var step := 0.0
		var last: float = car.ground_at(car.pos)
		for frame in 60 * 25:
			var ahead: Vector2 = car.pos + way * 25.0
			var aim: Vector2 = roads.closest(ahead, car.segment)
			var error: float = car.forward().angle_to(aim - car.pos)
			car.advance(DT, {"gas": 1.0 if car.speed < 170.0 else 0.0, "steer": clampf(error * 2.0, -1.0, 1.0)})
			var h: float = car.ground_at(car.pos)
			step = maxf(step, absf(h - last))
			last = h
			low = minf(low, h)
			high = maxf(high, h)
			if (car.pos - case[1]).dot(way) > 0.0: break
		t._check((car.pos - case[1]).dot(way) > 0.0 and step < 0.25, "drives from %s to %s (step %.2f)" % [case[0], case[1], step])
		t._check(low > 6.5 if case[2] > 0.0 else high < 1.5, "keeps its level from %s (%.1f..%.1f)" % [case[0], low, high])
		if case[2] > 0.0:
			var copy := Sim.new()
			copy.setup(roads, Catalog.spec(0))
			copy.restore(car.snapshot())
			t._check(copy.segment == car.segment and copy.ground_at(copy.pos) == car.ground_at(car.pos), "a snapshot keeps the road level")


## A car on a city street passes the mouth of a new road without being caught
## by it, at speed, both ways, also when it drifts into the mouth.
func _mouths() -> void:
	var tried := 0
	var caught := ""
	for joint in net.joints:
		if joint.kind != Network.GATE: continue
		var out: Vector2 = net.bearing(joint.arms[0])
		for side: float in [-1.0, 1.0]:
			var way := Vector2(-out.y, out.x) * side
			var from: Vector2 = joint.pos - way * 70.0
			var to: Vector2 = joint.pos + way * 70.0
			if roads.closest(from).distance_to(from) > 1.0 or roads.closest(to).distance_to(to) > 1.0:
				continue # a corner of the city: the street does not run past
			for drift: float in [0.0, 5.0, 11.0]:
				for speed: float in [20.0, 45.0, 75.0]:
					var car := Sim.new()
					car.setup(roads, Catalog.spec(0))
					car.place(from + out * drift, atan2(-way.x, -way.y))
					car.velocity = way * speed
					for frame in 60 * 8:
						car.advance(DT, {"gas": 0.6, "steer": 0.0})
						if (car.pos - to).dot(way) > 0.0: break
					tried += 1
					if (car.pos - to).dot(way) < 0.0 or absf((car.pos - to).dot(out)) > 15.0:
						caught = "%s at %.0f m/s, %.0f m off centre: ends at %s" % [joint.key, speed, drift, car.pos]
	t._check(tried >= 60 and caught == "", "cars pass every gate mouth freely (%d runs) %s" % [tried, caught])


## Every road has a surface to drive on and ground under it, and no hill,
## wall or building stands on it.
func _paved() -> void:
	var world := {"net": net, "terrain": Terrain.new(), "lots": Lots.new()}
	world.terrain.build(roads)
	world.lots.build(net, world.terrain)
	var poking := 0
	var hollow := ""
	for i in net.points.size():
		if net.lens[i] == 0.0 or net.decks[i] != Network.GROUND: continue
		var mid: Vector2 = net.points[i].lerp(net.points[i + 1], 0.5)
		var h: float = (net.heights[i] + net.heights[i + 1]) * 0.5
		for offset: float in [-1.0, 0.0, 1.0]:
			var ground: float = world.terrain.height(mid + net.sides[i] * net.halves[i] * offset)
			if ground > h - 0.05: poking += 1
			if ground < h - 1.0: hollow = "%s %.1f" % [mid, ground - h]
	t._check(poking == 0 and hollow == "", "the land meets every road (%d poke through) %s" % [poking, hollow])
	var keys := {}
	for i in net.points.size():
		if net.lens[i] > 0.0: keys[Lots._chunk((net.points[i] + net.points[i + 1]) * 0.5)] = true
	var builders: Array[Chunk] = []
	var tasks := PackedInt64Array()
	for key: Vector2i in keys:
		builders.append(Chunk.new(key, true, world))
		tasks.append(WorkerThreadPool.add_task(builders[-1].run))
	for task in tasks: WorkerThreadPool.wait_for_task_completion(task)
	var cells := {}
	var slowest := 0
	var most := 0
	for builder in builders:
		slowest = maxi(slowest, builder.cost)
		for part: Array in builder.surfaces:
			var points: PackedVector3Array = part[0][Mesh.ARRAY_VERTEX]
			most = maxi(most, points.size())
			if part[1] != "asphalt": continue
			var order: PackedInt32Array = part[0][Mesh.ARRAY_INDEX] if part[0][Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(points.size()))
			for k in range(0, order.size(), 3):
				var tri := [points[order[k]], points[order[k + 1]], points[order[k + 2]]]
				var low := Vector2i((Vector2(minf(tri[0].x, minf(tri[1].x, tri[2].x)), minf(tri[0].z, minf(tri[1].z, tri[2].z))) / 16.0).floor())
				var high := Vector2i((Vector2(maxf(tri[0].x, maxf(tri[1].x, tri[2].x)), maxf(tri[0].z, maxf(tri[1].z, tri[2].z))) / 16.0).floor())
				for x in range(low.x, high.x + 1):
					for y in range(low.y, high.y + 1):
						var cell := Vector2i(x, y)
						if not cells.has(cell): cells[cell] = []
						cells[cell].append(tri)
	var bare := 0
	var tested := 0
	for i in range(0, net.points.size()):
		if net.lens[i] == 0.0: continue
		for offset: float in [-0.7, 0.07, 0.7]:
			var p: Vector2 = net.points[i].lerp(net.points[i + 1], 0.47) + net.sides[i] * net.halves[i] * offset
			if roads.half_width(roads.segment_at(p, i)) == 0.0: continue
			var h: float = net.height_at(i, p)
			tested += 1
			if not _over(cells.get(Vector2i((p / 16.0).floor()), []), p, h):
				if maxf(absf(p.x), absf(p.y)) < 494.5: continue # laid by the original city
				bare += 1
				if bare < 6: print("NOTE no surface at ", p, " h ", snappedf(h, 0.1), " ", net.links[net.owner[i]].name, " ", Plan.CLASS_NAMES[net.links[net.owner[i]].kind])
	t._check(tested > 9000 and bare == 0, "all roads are paved (%d of %d points bare)" % [bare, tested])
	print("NOTE %d squares, slowest %d ms, largest surface %d vertices" % [builders.size(), slowest / 1000, most])


static func _over(list: Array, p: Vector2, h: float) -> bool:
	for tri: Array in list:
		var a := Vector2(tri[0].x, tri[0].z)
		var b := Vector2(tri[1].x, tri[1].z)
		var c := Vector2(tri[2].x, tri[2].z)
		var area := (b - a).cross(c - a)
		if absf(area) < 0.0001: continue
		var u := (p - a).cross(c - a) / area
		var v := (b - a).cross(p - a) / area
		if u < -0.001 or v < -0.001 or u + v > 1.001: continue
		if absf(tri[0].y + (tri[1].y - tri[0].y) * u + (tri[2].y - tri[0].y) * v - h) < 0.35: return true
	return false


## Loading around the player: across the map at speed and after teleports.
func _stream() -> void:
	var game = await t.launch()
	var world = game.module("streamer")
	t._check(world != null and world.counts().x > 0, "the map around the menu car is loaded")
	game.start_mode("free")
	game.player.teleport(Vector2(810.8, 1100), 0.0)
	await t.process_frame
	await t.process_frame
	t._check(_complete(game, world), "detail is there right after a jump")
	# North along the ring at 95 m/s, moving the car directly.
	var holes := 0
	var peak := 0
	game.player.sim.velocity = Vector2(0, -95)
	for step in 60 * 14:
		var p: Vector2 = game.player.pos + Vector2(0, -95.0 / 60.0)
		game.player.teleport(p, 0.0)
		await t.process_frame
		if step % 10 == 0 and not _complete(game, world): holes += 1
		peak = maxi(peak, world.get_child_count())
	t._check(holes == 0, "no hole or coarse ground near a car at 342 km/h (%d of 84)" % holes)
	print("NOTE the loader was late %d times in 840 frames; longest upload %d us" % [world.late, world.longest_upload])
	holes = 0
	t._check(peak < 190, "squares behind are dropped (%d at most)" % peak)
	var stray := ""
	for turn in 3:
		for p: Vector2 in [Vector2(-600, 1300), Vector2(1800, -1500), Vector2(0, 0), Vector2(-990, 300), Vector2(1500, 1200)]:
			game.player.teleport(p, 0.0)
			await t.process_frame
			await t.process_frame
			if not _complete(game, world): holes += 1
		# A square that was being built when the car left is dropped by the next
		# plan, half a second later, so wait for one after loading has ended.
		var calm := 0
		for i in 4000:
			await t.process_frame
			calm = calm + 1 if world.settled() else 0
			if calm > 40: break
			OS.delay_msec(1) # the workers need real time, not frames
		stray += _strays(game, world)
	t._check(holes == 0, "teleports land on finished ground (%d of 15 did not)" % holes)
	t._check(world.settled(), "loading comes to rest")
	t._check(stray == "", "teleports leave nothing behind " + stray)
	await t.close(game)


## Nodes without a square, squares out of range and lights of dropped squares.
## The number of squares itself varies: a loaded one is kept a little longer.
static func _strays(game, world) -> String:
	var nodes := {}
	var lights := 0
	for key: Vector2i in world._squares:
		var square = world._squares[key]
		if square.node: nodes[square.node] = true
		if square.next: nodes[square.next] = true
		if square.lights: lights += 1
		if world._distance(key, game.player.pos) > world.FAR + world.KEEP: return "square %s is out of range; " % key
	for child in world.get_children():
		if not nodes.has(child): return "%s has no square; " % child.name
	if nodes.size() != world.get_child_count(): return "a square lost its node; "
	if game.roads._signals.size() != lights + 1: return "%d signal sets for %d squares; " % [game.roads._signals.size(), lights]
	return ""


static func _complete(game, world) -> bool:
	var p: Vector2 = game.player.pos
	for key: Vector2i in world._squares:
		if world._distance(key, p) < 90.0 and world._squares[key].shown != 2: return false
	return world._squares.has(Lots._chunk(p))
