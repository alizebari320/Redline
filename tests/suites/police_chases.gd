extends "res://tests/suites/police.gd"
## Whole pursuits: every class of road outside the city, and whether an average
## driver gets away. Apart from the other police checks because they take longer.


func run(t) -> void:
	_stage(t)
	_country(t)
	_drivers(t)
	traffic.free()
	player.free()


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
