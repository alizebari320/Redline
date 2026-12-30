extends RefCounted
## What stands along the roads of the enlarged map, and loading it while driving.

const Plan = preload("res://world/plan.gd")
const Network = preload("res://world/network.gd")
const Terrain = preload("res://world/terrain.gd")
const Lots = preload("res://world/lots.gd")
const Buildings = preload("res://world/buildings.gd")
const Chunk = preload("res://world/chunk.gd")
const OVER_ROADS := ["pylon", "gantry", "start_gantry", "rock_arch"] # stand astride a road

var t
var roads
var net


func run(harness) -> void:
	t = harness
	roads = t.roads
	net = roads.net
	_paved()
	await _stream()


## Every road has a surface to drive on and ground under it, and no hill,
## wall or building stands on it.
func _paved() -> void:
	var world := {"net": net, "terrain": Terrain.new(), "lots": Lots.new()}
	world.terrain.build(roads)
	Buildings.prepare()
	var began := Time.get_ticks_msec()
	world.lots.build(net, world.terrain)
	print("NOTE %d plots planned in %d ms" % [world.lots.lots.size(), Time.get_ticks_msec() - began])
	_plots(world.lots)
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


## Buildings keep off the roads and off each other.
func _plots(lots) -> void:
	var blocked := ""
	var unknown := {}
	for lot: Lots.Lot in lots.lots:
		if not Buildings.known(lot.kind): unknown[lot.kind] = true
		if lot.kind in OVER_ROADS: continue
		for p in Lots.outline(lot.pos, lot.half, lot.yaw):
			if net.clearance(p) < 2.9 or roads.clearance(p) < 2.9: blocked += "%s at %s, " % [lot.kind, lot.pos]
			else: continue
			break
	t._check(blocked == "", "no building stands on a road " + blocked)
	t._check(unknown.is_empty(), "every kind of plot has a builder %s" % [unknown.keys()])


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
	t._check(world != null, "the map loader runs")
	world.arrive()
	t._check(world.counts().x > 0, "the map around the menu car is loaded")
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
