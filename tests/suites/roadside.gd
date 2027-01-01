extends RefCounted
## Speed cameras, roadworks and roadside incidents: placed fairly, passed safely by
## traffic, and gone while an event is running.

const Cameras = preload("res://world/speed_cameras.gd")
const DT := 1.0 / 60.0

var game
var side
var traffic
var player


func run(t) -> void:
	game = await t.launch()
	if game == null:
		return
	game.profile.settings.police = 2
	game.set_physics_process(false)
	game.start_mode("free")
	side = game.module("roadside")
	traffic = game.traffic
	player = game.player
	_cameras(t)
	_works(t)
	_cones(t)
	_flow(t)
	_incidents(t)
	_events(t)
	await t.close(game)


func _drive(seconds: float) -> void:
	for i in int(seconds * 60.0):
		traffic.step(DT, 0.0)
		side.drive_step(DT)


# --- Cameras ----------------------------------------------------------------

func _pass(id: String, kph: float) -> void:
	var spot: Dictionary = side.cameras.spots[id]
	player.teleport(spot.pos - spot.way * 12.0, atan2(-spot.way.x, -spot.way.y))
	side.cameras.clear()
	player.velocity = spot.way * kph / 3.6
	for i in 90:
		player.sim.speed = kph
		player.pos += spot.way * kph / 3.6 * DT
		side.cameras.step(DT)
		if (player.pos - spot.pos).dot(spot.way) > 12.0: break


func _cameras(t) -> void:
	var roads = game.roads
	var fair := true
	for id: String in side.cameras.spots:
		var spot: Dictionary = side.cameras.spots[id]
		fair = fair and roads.road_class(spot.segment) not in ["bridge", "tunnel", "dirt", "circuit"]
		fair = fair and roads.clearance(Vector2(spot.stand.x, spot.stand.z)) > 0.6 and spot.pos.distance_to(Cameras.LIST[id][1]) < 90.0
		for site in side.works.sites:
			fair = fair and site.zone.pos.distance_to(spot.pos) > 200.0
	t._check(side.cameras.spots.size() >= 8 and fair, "cameras stand beside open roads, clear of the asphalt and the works")
	var record: Dictionary = game.profile.record("cameras")
	record.clear()
	var limit: float = side.cameras.spots.downtown.limit
	traffic.police.reset()
	_pass("downtown", limit)
	t._check(record.get("downtown") == roundi(limit) and side.cameras.flashes == 0 and traffic.police.offences.notice == 0.0, "at the limit a camera only measures")
	_pass("downtown", limit * 2.2)
	var notice: float = traffic.police.offences.notice
	t._check(side.cameras.flashes == 1 and record.downtown == roundi(limit * 2.2) and "Crown Street" in game.message, "too fast: a flash, a record and a message")
	t._check(notice > 0.1 and notice < 0.95 and traffic.heat == 0, "a photograph is an offence but starts no pursuit")
	_pass("downtown", limit * 1.5)
	t._check(record.downtown == roundi(limit * 2.2), "the best speed stays")
	for i in 6: _pass("downtown", limit * 3.0)
	t._check(traffic.police.offences.notice <= 0.9, "photographs alone never start a pursuit")
	traffic.police.reset()
	traffic.police.strictness = 0
	_pass("market", 200.0)
	t._check(traffic.police.offences.notice == 0.0 and record.market == 200, "with the police off only the speed counts")
	traffic.police.strictness = 2
	var before: int = side.cameras.flashes
	var spot: Dictionary = side.cameras.spots.quay
	side.cameras.clear()
	player.teleport(spot.pos - spot.way * 60.0, 0.0)
	side.cameras.step(DT)
	player.teleport(spot.pos + spot.way * 5.0, 0.0)
	player.sim.speed = 200.0
	side.cameras.step(DT)
	t._check(side.cameras.flashes == before, "being moved across the line is not measured")
	var listed: Array = side.places().filter(func(place): return place.kind == "camera")
	t._check(listed.size() == side.cameras.spots.size() and "km/h" in listed[5].title, "the map shows every camera with its record")
	record.clear()
	traffic.police.reset()


# --- Roadworks --------------------------------------------------------------

func _works(t) -> void:
	var works = side.works
	t._check(works.sites.size() == works.SITES.size(), "every site finds its lane")
	var fits := true
	var clear := true
	for site in works.sites:
		fits = fits and site.begin > works.APPROACH + 10.0 and site.lane.length - site.begin - works.TAPER - works.LENGTH > 60.0
		fits = fits and site.zone.lanes().size() == game.roads.net.links[site.lane.link].lanes
		# The open lane keeps more than a lorry's width.
		var beside = traffic.network.lanes[site.lane.left]
		for pose: Transform3D in site.home:
			var p := Vector2(pose.origin.x, pose.origin.z)
			clear = clear and p.distance_to(beside.path.get_closest_point(p)) > 1.7
			clear = clear and game.roads.clearance(p, site.segment) < 0.0
	t._check(fits, "closures leave room to merge before and after")
	t._check(clear, "cones stand on the road and off the open lane")
	var site = works.sites[2]
	player.teleport(site.zone.pos, atan2(-site.zone.way.x, -site.zone.way.y))
	player.velocity = site.zone.way * 10.0
	var state := {"limit": 70, "mph": false, "speeding": false}
	side.hud(state)
	t._check(state.limit == 40, "the sign shows the lower limit")


func _cones(t) -> void:
	var works = side.works
	var site = works.sites[2]
	var home: Vector3 = site.home[14].origin
	var way: Vector2 = site.zone.way
	player.teleport(Vector2(home.x, home.z) - way * 4.0, atan2(-way.x, -way.y))
	player.velocity = way * 20.0
	for i in 200:
		if i < 30: player.pos += way * 20.0 * DT
		player.sim.speed = 72.0
		works.step(DT)
	var now: Vector3 = site.pose[14].origin
	t._check(now.distance_to(home) > 3.0 and absf(now.y - home.y) < 0.4 and site.moving.is_empty(), "a cone flies when hit and comes to rest on the road")
	t._check(player.speed > 60.0, "cones hardly slow the car")
	works.open(true)
	t._check(site.pose[14].origin.is_equal_approx(home), "the gang puts the cones back")
	# The roller does not give way.
	var plant = site.plant[1]
	player.teleport(plant.pos - way * 9.0, atan2(-way.x, -way.y))
	var least := INF
	player.velocity = way * 15.0
	for i in 90:
		player.step(DT, {"gas": 0.3, "brake": 0.0, "steer": 0.0, "handbrake": false, "boost": false, "wet": 0.0})
		side.drive_step(DT)
		least = minf(least, player.pos.distance_to(plant.pos))
	t._check(least > 2.4 and (player.pos - plant.pos).dot(way) < 0.0, "plant is solid")
	player.sim.repair()


## Busy traffic past every site.
func _flow(t) -> void:
	var works = side.works
	var total := 0
	for site in works.sites:
		var zone = site.zone
		var stuck := 0.0
		player.teleport(zone.pos - zone.way * 150.0 + Vector2(zone.way.y, -zone.way.x) * 26.0, 0.0)
		traffic._random.seed = 3
		traffic.set_density(1.0)
		traffic.reset()
		side.reset_drive()
		side.incidents._wait = INF
		var inside := 0
		var fast := 0
		var passed := {}
		var touched := 0
		# At least 70 seconds, and longer on a quiet street until three cars came by. The same
		# cars circle there for minutes, so every 100 seconds others take their place.
		for i in 60 * 600:
			if i >= 60 * 70 and passed.size() >= 3: break
			if i > 0 and i % (60 * 100) == 0:
				traffic._random.seed = 3 + i
				traffic.reset()
			traffic.step(DT, 0.0)
			for car in traffic._traffic:
				if not car.pos.is_finite():
					continue
				if zone.shuts(car.road, car.distance): inside += 1
				if car.road == site.lane: stuck = maxf(stuck, car.stopped)
				if car.road.link == site.lane.link and car.heading.dot(zone.way) > 0.9:
					var along: float = (car.pos - zone.pos).dot(zone.way)
					if absf(along) < 30.0:
						passed[car] = true
						if car.speed > zone.limit * 1.15:
							fast += 1
						for plant in site.plant:
							if absf((plant.pos - car.pos).cross(zone.way)) < 2.1 and absf((plant.pos - car.pos).dot(zone.way)) < 4.0: touched += 1
		total += passed.size()
		print("NOTE %s: %d passed, longest wait %.1f s, %d inside, %d fast, %d touched" % [site.title, passed.size(), stuck, inside, fast, touched])
		t._check(passed.size() >= 3 and stuck < 11.0 and inside == 0 and fast == 0 and touched == 0, "traffic slows down and merges past %s" % site.title)
	t._check(total >= 15, "enough cars came by to tell")


# --- Incidents --------------------------------------------------------------

func _incidents(t) -> void:
	var roadside = side.incidents
	var kinds := {}
	var wrong := 0
	var found := 0
	var seen := 0
	for start: Vector2 in [Vector2(3.5, 100), Vector2(880, -330), Vector2(815, 700), Vector2(2430, 260), Vector2(300, 1590)]:
		player.teleport(start, 0.0)
		traffic.reset()
		side.reset_drive()
		for i in 12:
			var spot: Dictionary = roadside.find()
			if spot.is_empty(): continue
			found += 1
			if not roadside.unseen(spot.pos) or spot.pos.distance_to(player.pos) < 225.0: seen += 1
			roadside.place(spot, "crash" if i % 2 else "breakdown")
			kinds[roadside.kind] = true
			for body in roadside.bodies:
				if game.roads.clearance(body.pos, spot.segment) > 0.0: wrong += 1
				# Every lane keeps its full width, lorries included.
				for lane in roadside.zone.lanes():
					if lane.path.get_closest_point(body.pos).distance_to(body.pos) < 2.2:
						wrong += 1
	t._check(found > 25 and seen == 0, "incidents are set up out of sight")
	t._check(wrong == 0 and kinds.size() == 2, "they stand on the shoulder and block no lane")
	# The same seed, the same event.
	var runs: Array = []
	for i in 2:
		player.teleport(Vector2(3.5, 100), 0.0)
		traffic.reset()
		side.reset_drive()
		roadside.restart(5)
		for k in 60 * 60:
			if roadside.step(DT, false): break
		runs.append([roadside.kind, roadside.zone.pos, roadside._wait])
	t._check(runs[0] == runs[1] and runs[0][0] != "", "seeded: the same drive has the same event")
	side._share()
	var held: int = traffic.parked.size()
	_drive(12.0)
	t._check(roadside.kind != "" and traffic.zones.size() == side.works.sites.size() + 1, "an event stays while the driver is near")
	player.teleport(Vector2(3.5, 100) + (Vector2(3.5, 100) - roadside.zone.pos).normalized() * 500.0, 0.0)
	_drive(0.1)
	t._check(roadside.kind == "" and traffic.parked.size() < held, "and is cleared away behind them")
	# Not on the way to a destination, and none during a pursuit.
	player.teleport(Vector2(3.5, 300), 0.0)
	game.nav.target = Vector2(0, -400)
	game.nav.route = PackedVector2Array([Vector2(0, 300), Vector2(0, -400)])
	var near := 0
	for i in 60:
		var spot: Dictionary = roadside.find()
		if not spot.is_empty() and absf(spot.pos.x) < 20.0: near += 1
	t._check(near == 0, "nothing happens on the way to the destination")
	game.nav.target = Vector2.INF
	game.nav.route = PackedVector2Array()
	roadside.restart(5)
	for k in 60 * 60: roadside.step(DT, true)
	t._check(roadside.kind == "", "no new event during a pursuit")


func _events(t) -> void:
	var nodes: int = side.get_child_count() + side.incidents.get_child_count() + side.works.get_child_count()
	for mode in ["sprint", "free", "pursuit", "free"]:
		game.start_mode(mode)
		var free: bool = mode == "free"
		t._check(side.works.sites[0].root.visible == free and traffic.zones.is_empty() != free and traffic.parked.is_empty() != free and side.incidents.kind == "", "%s: the roadside is %s" % [mode, "open" if free else "cleared"])
	t._check(nodes == side.get_child_count() + side.incidents.get_child_count() + side.works.get_child_count(), "restarting adds nothing")
