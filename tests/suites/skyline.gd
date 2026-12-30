extends RefCounted
## Moving scenery: the train, boats and airliners keep to their places and never jump.

const Skyline = preload("res://world/skyline.gd")

var t


func run(harness) -> void:
	t = harness
	_railway()
	_airfield()
	await _world()


func _railway() -> void:
	var fastest := 0.0
	var low := INF
	var high := -INF
	var last := Skyline.train(0.0)
	for i in 4000:
		var z := Skyline.train(i * 0.1)
		fastest = maxf(fastest, absf(z - last) / 0.1)
		low = minf(low, z)
		high = maxf(high, z)
		last = z
	t._check(absf(low - Skyline.HALT_NORTH) < 0.1 and absf(high - Skyline.HALT_SOUTH) < 0.1, "the train reaches both stations (%.1f, %.1f)" % [low, high])
	t._check(fastest > 30.0 and fastest < 34.0, "at a steady speed (%.1f m/s)" % fastest)


func _airfield() -> void:
	var jump := 0.0
	var landed := false
	var flew := false
	var crossed := INF
	var last := Skyline.flight(0.0)
	for i in range(1, int(Skyline.FLIGHT / 0.1)):
		var now := i * 0.1
		var pose := Skyline.flight(now)
		if pose.origin.y > -50.0 and last.origin.y > -50.0:
			jump = maxf(jump, pose.origin.distance_to(last.origin))
		if pose.origin.y > -50.0: landed = landed or pose.origin.y < 3.2
		flew = flew or (landed and pose.origin.y > 60.0)
		t._check(pose.origin.y > 3.0 or pose.origin.y < -50.0, "an airliner is below the runway") if pose.origin.y <= 3.0 and pose.origin.y >= -50.0 else null
		var other := Skyline.flight(now + Skyline.APART)
		if pose.origin.y > -50.0 and other.origin.y > -50.0: crossed = minf(crossed, pose.origin.distance_to(other.origin))
		last = pose
	t._check(landed and flew, "each airliner lands and takes off again")
	t._check(jump < 14.0, "without jumping (%.1f m in a tenth of a second)" % jump)
	t._check(crossed > 60.0, "and never meets the other one (%.0f m)" % crossed)


func _world() -> void:
	var game = await t.launch()
	if not game: return
	var sky = game.module("skyline")
	game.module("streamer").ready_now()
	var net = game.roads.net
	var land = game.module("streamer").terrain
	var tight := INF
	for z in range(int(Skyline.NORTH), int(Skyline.SOUTH)):
		tight = minf(tight, net.clearance(Vector2(Skyline.TRACK_X, z)))
	t._check(tight > 8.0, "the railway keeps clear of the roads (%.1f m)" % tight)
	var aground := ""
	var buried := ""
	for i in 700:
		sky.clock = i * 1.0
		sky._pose()
		for boat: Array in sky._boats:
			var p := Vector2(boat[0].position.x, boat[0].position.z)
			if land.shore(p) > -8.0 and maxf(absf(p.x), absf(p.y)) > 520.0: aground = "%s" % p
		for jet: Node3D in sky._planes:
			var p := Vector2(jet.position.x, jet.position.z)
			if jet.position.y > -50.0 and land.height(p) > jet.position.y: buried = "%s" % jet.position
	t._check(aground.is_empty(), "boats stay at sea " + aground)
	t._check(buried.is_empty(), "airliners clear the hills " + buried)
	game.game_state = "pause"
	var before: float = sky.clock
	sky.frame(0.5)
	t._check(sky.clock == before, "everything stands still while paused")
	await t.close(game)
