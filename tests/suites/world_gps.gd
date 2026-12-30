extends RefCounted
## The satnav on the whole network: quickest and shortest ways, one-way roads,
## following and leaving a route, and the list of turns.

const Gps = preload("res://world/gps.gd")
const Navigator = preload("res://navigation.gd")
const Places = preload("res://world/places.gd")

var t


func run(harness) -> void:
	t = harness
	_planning()
	_following()
	_places()


func _planning() -> void:
	var roads = t.roads
	var gps := Gps.new(roads)
	var stops := [Vector2(3.5, 200), Vector2(1180, -157), Vector2(-655, 990), Vector2(-545, 2190), Vector2(2390, -50), Vector2(1860, -1900), Vector2(1110, 1720), Vector2(0, -760), Vector2(4040, -480)]
	var broken := ""
	var slower := 0
	var longer := 0
	var differ := 0
	var spent := 0
	var trips := 0
	for a: Vector2 in stops:
		for b: Vector2 in stops:
			if a == b: continue
			var from: Vector2 = roads.closest(a)
			var to: Vector2 = roads.closest(b)
			var began := Time.get_ticks_usec()
			var quick := gps.plan(from, to, Gps.FASTEST)
			var short := gps.plan(from, to, Gps.SHORTEST)
			spent += Time.get_ticks_usec() - began
			trips += 1
			for trip in [quick, short]:
				if trip.points.size() < 2 or not trip.points[-1].is_equal_approx(to) or not trip.points[0].is_equal_approx(from):
					broken = "%s to %s does not arrive" % [a, b]
					continue
				var wrong := _wrong_way(trip.points)
				if wrong != "": broken = "%s to %s: %s" % [a, b, wrong]
				if trip.turns[-1].kind != "arrive" or absf(trip.turns[-1].station - trip.length) > 0.1: broken = "no arrival"
				for i in range(1, trip.turns.size()):
					if trip.turns[i].station < trip.turns[i - 1].station: broken = "turns out of order"
			slower += int(quick.time > short.time + 0.5)
			longer += int(short.length > quick.length + 0.5)
			differ += int(quick.length > short.length + 50.0)
	t._check(broken == "", "routes join every district and obey one-way roads " + broken)
	t._check(slower == 0 and longer == 0, "the fastest way is never slower (%d) and the shortest never longer (%d)" % [slower, longer])
	t._check(differ > 5, "the two choices differ where a highway helps (%d of %d trips)" % [differ, trips])
	# Inside the original city the shortest way matches the one courses are built with.
	var same := true
	for pair in [[Vector2(3, 100), Vector2(320, -90)], [Vector2(-480, 265), Vector2(160, 250)], [Vector2(480, 0), Vector2(0, -760)]]:
		var course := 0.0
		var line: PackedVector2Array = roads.route(pair[0], pair[1])
		for i in range(1, line.size()): course += line[i].distance_to(line[i - 1])
		same = same and absf(gps.plan(pair[0], pair[1], Gps.SHORTEST).length - course) < 1.0
	t._check(same, "shortest routes in the city keep their length")
	# A car facing away from the direct way drives round the block when that is short.
	var turned := gps.plan(Vector2(3, 80), Vector2(3, -400), Gps.SHORTEST, -1, -1, Vector2.UP)
	t._check(turned.points[1].y < 80.0, "the route starts the way the car faces")
	# Instructions at every sort of junction.
	var kinds := {}
	for pair in [[Vector2(3.5, 200), Vector2(-545, 2190)], [Vector2(1180, -157), Vector2(-655, 990)], [Vector2(-655, 990), Vector2(1110, 1720)], [Vector2(-900, 2190), Vector2(200, 2190)]]:
		for turn: Dictionary in gps.plan(roads.closest(pair[0]), roads.closest(pair[1])).turns:
			kinds[turn.kind] = kinds.get(turn.kind, 0) + 1
			if turn.kind != "arrive" and turn.road == "": kinds["nameless"] = 1
			if turn.kind == "roundabout" and (turn.exit < 1 or turn.exit > 5): kinds["odd exit"] = turn.exit
	t._check(kinds.has("turn") and kinds.has("merge") and kinds.has("roundabout") and (kinds.has("exit")) and not kinds.has("nameless") and not kinds.has("odd exit"), "turns, slip roads and roundabouts are announced %s" % [kinds])
	print("NOTE %.1f ms for a route" % (spent / 2000.0 / trips))


func _wrong_way(points: PackedVector2Array) -> String:
	for i in range(1, points.size()):
		if points[i].distance_to(points[i - 1]) < 4.0: continue
		var middle := (points[i] + points[i - 1]) * 0.5
		var way := points[i - 1].direction_to(points[i])
		var id: int = t.roads.segment_at(middle)
		if t.roads.is_one_way(id) and t.roads._snap(middle, id).distance_to(middle) < 0.5 and t.roads.direction_of(id).dot(way) < -0.7:
			return "against one-way traffic on %s at %s" % [t.roads.road_name(id), middle]
	return ""


func _following() -> void:
	var nav = Navigator.new()
	t.root.add_child(nav)
	nav.setup(t.roads)
	var start: Vector2 = t.roads.closest(Vector2(1180, -157))
	nav.navigate(Vector2(-545, 2190))
	nav.refresh(start)
	var full: float = nav.distance
	t._check(full > 2500.0 and nav.eta > 60.0 and nav.next_turn.has("distance"), "distance %.0f m, %.0f s, first %s" % [full, nav.eta, nav.instruction()])
	var line: PackedVector2Array = nav.route.duplicate()
	var smooth := true
	var said := {}
	var before: float = nav.distance
	var arrived := false
	for i in range(1, line.size()):
		var leg := line[i - 1].distance_to(line[i])
		var side := line[i - 1].direction_to(line[i]).orthogonal() * -3.5
		for k in ceili(leg / 4.0):
			arrived = nav.step(0.1, line[i - 1].lerp(line[i], k / ceilf(leg / 4.0)) + side)
			if arrived: break
			said[nav.instruction()] = true
			if nav.distance > before + 6.0 or nav.next_turn.distance > nav.distance + 1.0: smooth = false
			before = nav.distance
		if arrived: break
	t._check(arrived and not nav.target.is_finite(), "following the route arrives")
	t._check(smooth and nav.recalculations == 0, "the distance counts down without planning again (%d)" % nav.recalculations)
	t._check(said.size() >= 4, "instructions on the way: %s" % [said.keys()])
	# Leaving the route plans a new one from the new place.
	nav.navigate(Vector2(320, 300))
	nav.refresh(Vector2(3, 100))
	nav.step(0.1, Vector2(3, 100))
	var away: Vector2 = t.roads.closest(Vector2(-320, -100))
	for i in 5: nav.step(0.1, away)
	t._check(nav.recalculations == 1 and nav.route[0].distance_to(away) < 1.0, "a wrong turn is corrected once (%d)" % nav.recalculations)
	nav.navigate(Vector2.INF)
	t._check(nav.route.is_empty() and nav.next_turn.is_empty() and nav.eta == 0.0, "clearing the destination clears the guidance")
	# Changing the preference plans again.
	nav.navigate(Vector2(-545, 2190))
	nav.refresh(Vector2(480, -320))
	var quick: float = nav.distance
	nav.set_mode(Gps.SHORTEST, Vector2(480, -320))
	t._check(nav.distance <= quick, "the shortest way is no longer than the fastest")
	nav.free()


func _places() -> void:
	var far := ""
	for place: Dictionary in Places.LIST:
		var id: int = t.roads.segment_at(place.road)
		if t.roads._snap(place.road, id).distance_to(place.road) > 45.0: far += " %s %.0f" % [place.title, t.roads._snap(place.road, id).distance_to(place.road)]
	t._check(far == "", "every place on the map is beside a road" + far)
