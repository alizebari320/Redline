extends RefCounted
## People on the pavements: where they may walk, when they cross, how many are out,
## and that no car can ever touch one.

const People = preload("res://world/people.gd")
const Plan = preload("res://world/plan.gd")
const DT := 1.0 / 60.0
var t
var game
var people


func run(harness) -> void:
	t = harness
	game = await t.launch()
	if not game: return
	game.change_setting("pedestrians", 3 - game.profile.settings.pedestrians)
	game.start_mode("free")
	people = game.module("people")
	# The same crowd, traffic and patrols every time.
	people._random.seed = 21
	game.traffic._random.seed = 22
	game.traffic.police.random.seed = 23
	_ways()
	_numbers()
	_streets()
	_danger()
	await _leaks()


func _ways() -> void:
	var ways = people.ways
	var wet := ""
	var walked := 0.0
	var over := 0
	for leg in ways.legs:
		over += int(leg.crossing)
		if not leg.crossing: walked += leg.length
		for k in range(1, leg.line.size()):
			for step in 5:
				var p: Vector3 = leg.line[k - 1].lerp(leg.line[k], step / 4.0)
				var flat := Vector2(p.x, p.z)
				var gap: float = game.roads.clearance(flat)
				var level: float = game.roads.altitude(flat)
				if not leg.crossing and gap < 0.5 and absf(level - p.y) < 4.0: wet = "a pavement on the road at %s (%.1f)" % [flat, gap]
				elif absf(level - p.y) > 1.6 and gap < 4.0 and game.roads.net.clearance(flat, -1, p.y) > 4.0: wet = "%s is %.1f m off its road" % [flat, p.y - level]
	t._check(wet == "", "pavements stay beside their roads " + wet)
	t._check(walked > 30000.0 and over > 150, "%.0f km of pavement and %d crossings" % [walked / 1000.0, over])
	var ends := 0
	for leg in ways.legs:
		if not leg.crossing: ends += int(ways.at_spot[leg.a].size() < 2) + int(ways.at_spot[leg.b].size() < 2)
	t._check(ends < 40, "pavements join up (%d dead ends)" % ends)


func _out() -> int:
	var n := 0
	for person in people.walkers: n += int(person.pos.is_finite())
	return n


func _numbers() -> void:
	game.player.teleport(Vector2(3.5, 200), 0.0)
	game.climate.night = 0.0
	people.reset_drive()
	var day := _out()
	game.climate.night = 1.0
	people.reset_drive()
	var night := _out()
	game.climate.night = 0.0
	var dry: float = game.climate.rain
	game.climate.rain = 1.0
	people.reset_drive()
	var rain := _out()
	game.climate.rain = dry
	t._check(day > 80 and night < day * 0.6 and night > 10 and rain < day * 0.6 and rain > 10, "by day %d people, at night %d, in rain %d" % [day, night, rain])
	var counts := []
	for level in 4:
		game.change_setting("pedestrians", level - game.profile.settings.pedestrians)
		counts.append(_out())
	t._check(counts[0] == 0 and counts[1] < counts[2] and counts[2] < counts[3], "the setting changes the crowd %s" % [counts])
	game.player.teleport(t.roads.closest(Vector2(2390, 200)), 0.0)
	people.reset_drive()
	t._check(_out() == 0, "nobody walks along country roads (%d)" % _out())


## Three minutes on a city street: on the pavement or a crossing, moving, never popping up in view.
func _streets() -> void:
	game.player.teleport(Vector2(3.5, 240), 0.0)
	game.player.velocity = Vector2.ZERO
	game.traffic.reset()
	people.reset_drive()
	var popped := 0
	var strays := ""
	var on_red := 0
	var crossed := 0
	var touched := 0
	var spent := 0
	var seen := {}
	var legs := {}
	for frame in 60 * 90:
		game.traffic.step(DT, 0.0)
		var began := Time.get_ticks_usec()
		people.drive_step(DT)
		spent += Time.get_ticks_usec() - began
		if frame % 6: continue
		for person in people.walkers:
			if not person.pos.is_finite():
				seen.erase(person)
				continue
			var at := Vector2(person.pos.x, person.pos.z)
			if not seen.has(person) or seen[person].distance_to(at) > 4.0:
				if frame > 6 and at.distance_to(game.player.pos) < 90.0: popped += 1
			seen[person] = at
			if legs.get(person) != person.leg:
				legs[person] = person.leg
				if person.leg.crossing:
					crossed += 1
					if person.leg.axis >= 0 and person.leg.axis == game.traffic.signal_axis(): on_red += 1
			var gap: float = game.roads.clearance(at + person.aside + people._across(person))
			if not person.leg.crossing and gap < 0.15: strays = "%s %.2f" % [at, gap]
			if person.leg.crossing:
				for car in game.traffic.civilians():
					var off: Vector2 = at + person.aside + people._across(person) - car.pos
					if absf(car.heading.dot(off)) < 2.2 + car.extra and absf(car.heading.cross(off)) < 0.95: touched += 1
	t._check(popped == 0, "nobody appears in view (%d)" % popped)
	t._check(strays == "", "walkers keep to the pavement " + strays)
	t._check(crossed > 15 and on_red <= 1, "%d crossed the road, %d against the lights" % [crossed, on_red])
	t._check(touched == 0, "traffic stops for people on a crossing (%d)" % touched)
	print("NOTE crowd step %.0f us" % (spent / (60.0 * 90.0)))


## Drive at people in every way there is. The body of the car must never reach one.
func _danger() -> void:
	var player = game.player
	var closest := INF
	var before: int = people.dodged
	var random := RandomNumberGenerator.new()
	random.seed = 9
	var tried := 0
	for round in 40:
		player.teleport(Vector2(3.5, 240 - round * 3), 0.0)
		people.reset_drive()
		var victim = null
		for person in people.walkers:
			if person.pos.is_finite() and (victim == null or person.pos.distance_to(player.position) < victim.pos.distance_to(player.position)): victim = person
		if victim == null: continue
		tried += 1
		if round % 2:
			# In the middle of a crossing.
			for id in people.ways.near(player.pos, 80.0):
				if people.ways.legs[id].crossing:
					victim.leg = people.ways.legs[id]
					victim.forth = true
					victim.i = 1
					victim.pos = victim.leg.line[0].lerp(victim.leg.line[1], 0.5)
					break
		var at := Vector2(victim.pos.x, victim.pos.z)
		var way := Vector2.UP.rotated(random.randf() * TAU)
		var pace: float = [6.0, 18.0, 40.0, 85.0][round % 4]
		var from := at - way * (pace * 1.2 + 5.0)
		for frame in ceili((2.6 * pace + 10.0) / (pace * DT)):
			player.pos = from + way * pace * DT * frame
			player.sim.velocity = way * pace
			player.sim.yaw = atan2(-way.x, -way.y)
			player.position = Vector3(player.pos.x, victim.pos.y, player.pos.y)
			people.drive_step(DT)
			for person in people.walkers:
				if not person.pos.is_finite(): continue
				var off: Vector2 = Vector2(person.pos.x, person.pos.z) + person.aside + people._across(person) - player.pos
				if absf(way.dot(off)) < 2.3: closest = minf(closest, absf(way.cross(off)))
	t._check(tried > 30 and people.dodged > before + 20, "people jump out of the way (%d times)" % (people.dodged - before))
	t._check(closest > 1.2, "no car comes closer than %.2f m to anybody's middle" % closest)
	# The horn clears a crossing.
	var walker = null
	player.teleport(Vector2(3.5, 240), 0.0)
	people.reset_drive()
	for person in people.walkers:
		if person.pos.is_finite(): walker = person
	walker.pos = Vector3(3.5, 0.0, 225.0)
	people.action("horn")
	t._check(walker.hurry > 0.0, "people hear the horn")


func _leaks() -> void:
	var nodes: int = people.get_child_count()
	for k in 6:
		game.player.teleport([Vector2(3.5, 200), t.roads.closest(Vector2(-545, 2190)), t.roads.closest(Vector2(1180, -157))][k % 3], 0.0)
		people.reset_drive()
		people.drive_step(DT)
	t._check(people.get_child_count() == nodes and people.walkers.size() == People.MOST, "the crowd is a fixed pool")
	var hidden := true
	var box: AABB = people._many.custom_aabb
	for person in people.walkers:
		if person.pos.is_finite() and not box.has_point(person.pos): hidden = false
	t._check(hidden, "the crowd is inside its drawing bounds")
	game.back_to_menu()
	await t.process_frame
