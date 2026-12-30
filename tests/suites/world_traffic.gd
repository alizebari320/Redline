extends RefCounted
## Ordinary traffic on the whole road network: lanes, right of way, overtaking,
## vehicle types and coming and going out of sight.

const Lanes = preload("res://traffic_lanes.gd")
const Traffic = preload("res://traffic.gd")
const Bodies = preload("res://world/bodies.gd")
const Plan = preload("res://world/plan.gd")
const PLACES := {
	"Linden Park": Vector2(1390, 3.5), "Market Quarter": Vector2(10, 750), "Harbour Works": Vector2(-655, 990),
	"Coral Sands": Vector2(-545, 2190), "Coast Ring": Vector2(810.8, 500), "South interchange": Vector2(12, 1000),
	"Greenfield Vale": Vector2(2390, -50), "Mount Corvus": Vector2(1480, -1378), "Redrock Canyon": Vector2(3908, -100), "City gate": Vector2(470, 5),
}

var t


func run(harness) -> void:
	t = harness
	_lanes()
	_stop_signs()
	await _districts()


func _lanes() -> void:
	var began := Time.get_ticks_msec()
	var web := Lanes.new(t.roads)
	var built := Time.get_ticks_msec() - began
	var net = t.roads.net
	var stranded := 0
	var off := ""
	var blind := 0
	for lane in web.lanes:
		if web.choose_exit(lane, RandomNumberGenerator.new()) == null: stranded += 1
		if lane.link < 0: continue
		for i in int(lane.length / 9.0) + 1:
			var p := lane.path.sample_baked(i * 9.0)
			if net.clearance(p) > -0.9: off = "%s near %s" % [net.links[lane.link].name, p]
		for id in lane.ways:
			var next := web.lanes[id]
			var gap := lane.path.sample_baked(lane.length).distance_to(next.path.sample_baked(0.0))
			if gap > 75.0 or gap < 0.3: off = "%s jumps %.1f m to %s" % [net.links[lane.link].name, gap, next.origin]
		if lane.control in [Lanes.YIELD, Lanes.MERGE] and lane.rivals.is_empty(): blind += 1
	t._check(web.lanes.size() > 650, "lanes cover the whole network (%d, %d places to appear)" % [web.lanes.size(), web.sites.size()])
	t._check(stranded == 0, "every lane leads on (%d dead)" % stranded)
	t._check(off == "", "lanes stay on their roads " + off)
	t._check(blind == 0, "give-way lines know whom to let pass (%d do not)" % blind)
	# From one city lane nearly everything can be reached, and the city again from the far end.
	for start: Vector2 in [Vector2(3.5, 100), Vector2(2790, -10)]:
		var first := web.sites_near(start, 90.0)[0].lane.id
		var seen := {first: true}
		var queue := [first]
		while not queue.is_empty():
			var lane := web.lanes[queue.pop_back()]
			var ways := lane.ways if not lane.ways.is_empty() else PackedInt32Array([lane.straight, lane.turn])
			for id in ways:
				if id >= 0 and not seen.has(id):
					seen[id] = true
					queue.append(id)
		t._check(seen.size() > web.lanes.size() * 0.9, "traffic from %s can reach %d of %d lanes" % [start, seen.size(), web.lanes.size()])
	print("NOTE %d lanes in %d ms" % [web.lanes.size(), built])


func _districts() -> void:
	var player = t._player()
	var traffic = Traffic.new()
	t.root.add_child(traffic)
	traffic._random.seed = 4 # the same drivers every time
	traffic.setup(t.roads, player)
	traffic.set_density(1.0)
	traffic.set_enforcement(false)
	var kinds := {}
	var changes := 0
	var blinking := 0
	var spent := 0
	var steps := 0
	for place: String in PLACES:
		var at: Vector2 = t.roads.closest(PLACES[place])
		player.teleport(at + t.roads.net.sides[0] * 0.0, 0.0)
		traffic.step(0.05, 0.0)
		var overlaps := 0
		var vanished := 0
		var strays := ""
		var travelled := 0.0
		var stuck := {}
		var count := 0
		var before := {}
		for frame in 60 * 15:
			var from := Time.get_ticks_usec()
			traffic.step(1.0 / 15.0, 0.0)
			spent += Time.get_ticks_usec() - from
			steps += 1
			for car in traffic.civilians():
				if not car.pos.is_finite():
					if before.get(car, Vector2.INF).distance_to(at) < traffic._draw - 25.0: vanished += 1
					before.erase(car)
					continue
				var last: Vector2 = before.get(car, Vector2.INF)
				if last.is_finite():
					var step: float = last.distance_to(car.pos)
					if step > 9.0:
						if last.distance_to(at) < traffic._draw - 25.0 or car.pos.distance_to(at) < traffic._draw - 100.0: vanished += 1
					else: travelled += step
				before[car] = car.pos
				stuck[car] = stuck.get(car, 0) + 1 if car.speed < 0.3 else 0
				if frame % 15 == 0:
					count += 1
					kinds[car.kind] = kinds.get(car.kind, 0) + 1
					if car.indicator != 0: blinking += 1
					if car.shift != 0.0 and car.road.link >= 0: changes += 1
					var road: float = t.roads.net.clearance(car.pos) if car.road.link >= 0 else -1.0
					if road > 0.2 and car.distance < car.road.length: strays = "%s off the road by %.1f" % [car.pos, road]
					for other in traffic.civilians():
						if other == car or absf(other.height - car.height) > 3.0 or not other.pos.is_finite(): continue
						if car.pos.distance_to(other.pos) < 2.1: overlaps += 1
		var longest := 0
		for car in stuck: longest = maxi(longest, stuck[car])
		var mean := travelled / maxf(1.0, count)
		t._check(count > 60 * 3 and mean > 2.5, "%s: %.0f vehicles, %.1f m/s on average" % [place, count / 60.0, mean])
		t._check(vanished == 0, "%s: nobody appears or vanishes in view (%d)" % [place, vanished])
		t._check(strays == "", "%s: drivers keep to the road %s" % [place, strays])
		t._check(overlaps <= count * 0.004, "%s: vehicles do not drive through each other (%d of %d)" % [place, overlaps, count])
		t._check(longest < 15 * 45, "%s: nobody waits for ever (%.0f s)" % [place, longest / 15.0])
	t._check(kinds.size() == Bodies.SIZE.size(), "every kind of vehicle is on the road %s" % [kinds])
	t._check(changes > 5 and blinking > 40, "drivers change lanes (%d) and signal (%d)" % [changes, blinking])
	print("NOTE traffic step %.0f us" % (spent / float(steps)))
	# Night empties the countryside, and turning traffic off leaves nothing.
	traffic.set_density(0.0)
	t._check(traffic.traffic_positions.is_empty() and traffic.civilians().is_empty(), "traffic can be turned off")
	traffic.set_density(1.0)
	traffic.queue_free()
	player.queue_free()
	await t.process_frame
	await t.process_frame


## Drivers stand still at a stop sign even when nobody is coming; the road they join does not.
func _stop_signs() -> void:
	var player = t._player()
	var traffic = Traffic.new()
	t.root.add_child(traffic)
	traffic._random.seed = 9
	traffic.setup(t.roads, player)
	traffic.set_density(0.04) # one car
	traffic.set_enforcement(false)
	var halts: Array = traffic._network.lanes.filter(func(lane): return lane.halt)
	var signs := 0
	for joint in t.roads.net.joints: signs += int(not joint.halt.is_empty())
	t._check(signs >= 4 and signs <= 40 and halts.size() >= signs, "%d junctions have stop signs, for %d lanes" % [signs, halts.size()])
	var rolled := ""
	var slowest := 0.0
	for lane: Lanes.Lane in halts:
		player.teleport(t.roads.closest(lane.destination + lane.exit * 60.0), 0.0)
		traffic.reset()
		var car = traffic.civilians()[0]
		traffic._plan(car, lane)
		traffic._dress(car)
		car.siren = false # an ambulance on a call may pass
		car.distance = maxf(0.0, lane.length - 60.0)
		car.pos = lane.path.sample_baked(car.distance)
		car.speed = 9.0
		player.teleport(car.pos - lane.exit * 45.0, 0.0)
		player.sim.pos = car.pos - lane.exit * 45.0
		traffic._last_pos = player.pos
		var least := INF
		var time := 0.0
		while car.road == lane and car.distance < lane.length and time < 30.0:
			traffic.step(1.0 / 20.0, 0.0)
			time += 0.05
			least = minf(least, car.speed)
		slowest = maxf(slowest, time)
		if least > 0.3 or time >= 30.0: rolled = "%s at %.1f m/s, %.0f s" % [lane.destination, least, time]
	t._check(rolled == "", "every driver stops at a stop sign and goes on (%.0f s at most) %s" % [slowest, rolled])
	traffic.free()
	player.free()
