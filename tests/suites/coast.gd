extends RefCounted
## Badinan Coast: the older map is untouched, its own roads, land and buildings fit
## together, its signs read right to left, and its events can be driven to the end.

const DT := 1.0 / 60.0
const Plan = preload("res://world/plan.gd")
const Network = preload("res://world/network.gd")
const Terrain = preload("res://world/terrain.gd")
const Land = preload("res://world/coast_land.gd")
const Coast = preload("res://world/coast.gd")
const Lots = preload("res://world/lots.gd")
const Buildings = preload("res://world/buildings.gd")
const Chunk = preload("res://world/chunk.gd")
const Props = preload("res://world/props.gd")
const Signs = preload("res://world/signs.gd")
const Metrics = preload("res://world/sign_metrics.gd")
const Stops = preload("res://vehicles/service_stops.gd")
const Places = preload("res://world/places.gd")
const Registry = preload("res://missions/registry.gd")
const Estate = preload("res://missions/estate.gd")
const Driver = preload("res://vehicles/ai_driver.gd")
const Catalog = preload("res://vehicles/catalog.gd")
const Routes = preload("res://missions/routes.gd")
const Font_ = preload("res://fonts/badini/NotoSansArabic-Bold.ttf")
const EVENTS := ["bazaar_circuit", "shore_sprint", "hill_climb", "bread_round", "coast_tour", "gara_run"]
## Measured on the release before the coast grew (without the three plots along its
## approach road, which belongs to the coast): plots, and a weighted sum of their
## positions, levels and seeds; the same for road points and for the height of the land.
const OLDER_LOTS := 1648
const OLDER_LOT_SUM := 176359200.4415
const OLDER_POINTS := 4017
const OLDER_POINT_SUM := 296512996.8539
const OLDER_LAND_SUM := 42587.9049

var t
var roads
var net
var world := {}
var game


func run(harness) -> void:
	t = harness
	roads = t.roads
	net = roads.net
	world = {"net": net, "terrain": Terrain.new(), "lots": Lots.new()}
	world.terrain.build(roads)
	Buildings.prepare()
	world.lots.build(net, world.terrain)
	_older()
	_network()
	_bridges()
	_buildings()
	_signs()
	_kerbs()
	_line()
	await _budget()
	game = await t.launch()
	if not game: return
	await _arrive()
	_navigation()
	await _life()
	game.set_physics_process(false)
	_events()
	game.set_physics_process(true)
	await t.close(game)


static func _far(p: Vector2) -> bool:
	return p.x > 2560.0 and p.y > 1170.0


## The map as it was: same plots in the same order, same roads, same hills.
func _older() -> void:
	var sum := 0.0
	var count := 0
	for lot: Lots.Lot in world.lots.lots:
		if _far(lot.pos): continue
		count += 1
		sum += (count % 97 + 1) * (lot.pos.x + 2.0 * lot.pos.y + 3.0 * lot.height + 5.0 * lot.yaw + lot.half.x) + lot.kind.length()
	# Plots of the coast's own rows stand behind all the others.
	t._check(count == OLDER_LOTS and absf(sum - OLDER_LOT_SUM) < 2.0, "the older map keeps its %d plots (%d, %.2f)" % [OLDER_LOTS, count, sum])
	sum = 0.0
	count = 0
	for i in net.points.size():
		if _far(net.points[i]): continue
		count += 1
		sum += (count % 97 + 1) * (net.points[i].x + 2.0 * net.points[i].y + 3.0 * net.heights[i])
	t._check(count == OLDER_POINTS and absf(sum - OLDER_POINT_SUM) < 2.0, "and its %d road points (%d, %.2f)" % [OLDER_POINTS, count, sum])
	sum = 0.0
	for x in range(-2900, 2560, 210):
		for z in range(-3900, 3900, 210): sum += world.terrain.height(Vector2(x, z))
	t._check(absf(sum - OLDER_LAND_SUM) < 2.0, "and its hills (%.2f)" % sum)


func _network() -> void:
	var metres := 0.0
	var steep := ""
	var gaps := ""
	var names := {}
	var climb := 0.0
	for link: Network.Link in net.links:
		if not _far(net.points[link.first + link.count / 2]): continue
		metres += link.length
		names[link.name] = true
		for i in range(link.first, link.first + link.count - 1):
			climb = maxf(climb, net.heights[i])
			if absf(net.heights[i + 1] - net.heights[i]) > maxf(0.1, net.lens[i] * 0.1451): steep += "%s at %s; " % [link.name, net.points[i]] # all of them
			if net.lens[i] > 40.0: gaps += "%s at %s; " % [link.name, net.points[i]]
	var east := {}
	for row: Array in Plan.EAST_ROADS: east[row[1]] = true
	var added := 0.0
	var crossings := {}
	for link: Network.Link in net.links:
		if not east.has(link.name): continue
		added += link.length
		for end: int in [link.a, link.b]:
			if net.joints[end].arms.size() > 2: crossings[end] = true
	t._check(added > 4000.0 and crossings.size() >= 12, "the eastern loop has %.1f km of road and %d junctions" % [added / 1000.0, crossings.size()])
	print("NOTE the eastern loop has %.2f km of road and %d junctions; the coast %.1f km" % [added / 1000.0, crossings.size(), metres / 1000.0])
	t._check(metres > 17000.0 and names.size() >= 24 and climb > 130.0, "%.1f km of road, %d names, up to %d m" % [metres / 1000.0, names.size(), climb])
	t._check(steep == "" and gaps == "", "no step or gap in them " + steep + gaps)
	# One network: every link of the coast can be reached from the first city by its joints.
	var joined := {}
	for link: Network.Link in net.links:
		for end: int in [link.a, link.b]:
			if not joined.has(end): joined[end] = []
			joined[end].append(link.b if end == link.a else link.a)
	var seen := {}
	var queue := []
	for link: Network.Link in net.links:
		if not _far(net.points[link.first]) and link.kind != Plan.LOT:
			queue.append(link.a)
			break
	while not queue.is_empty():
		var at: int = queue.pop_back()
		if seen.has(at): continue
		seen[at] = true
		queue.append_array(joined[at])
	var lost := ""
	for link: Network.Link in net.links:
		if link.coast and not (seen.has(link.a) and seen.has(link.b)): lost = link.name
	t._check(lost == "", "every road joins the rest " + lost)


func _bridges() -> void:
	var wet := ""
	var decks := 0
	for i in net.points.size():
		if net.lens[i] <= 0.0 or not _far(net.points[i]): continue
		for k in 4:
			var p: Vector2 = net.points[i].lerp(net.points[i + 1], k / 4.0)
			var level: float = net.height_at(i, p)
			if Land.river_gap(p) < 0.0:
				decks += 1
				if net.decks[i] == Network.GROUND or level < 3.0: wet = "%s at %s" % [net.links[net.owner[i]].name, p]
			elif net.decks[i] == Network.GROUND and world.terrain.height(p) > level - 0.03: wet = "ground over %s at %s" % [net.links[net.owner[i]].name, p]
	t._check(wet == "" and decks > 4, "bridges carry the roads over the river " + wet)


func _buildings() -> void:
	var blocked := ""
	var unknown := {}
	var homes := 0
	var kinds := {}
	var crowd := ""
	for lot: Lots.Lot in world.lots.lots:
		if not _far(lot.pos): continue
		if not Buildings.known(lot.kind): unknown[lot.kind] = true
		kinds[lot.kind] = true
		if lot.kind not in ["thicket", "terraces", "road_sign", "street_plate", "orchard", "bales", "beach", "reservoir", "intake"]: homes += 1
		for p in Lots.outline(lot.pos, lot.half, lot.yaw):
			if net.clearance(p) < 2.9:
				blocked += "%s at %s (%.1f), " % [lot.kind, lot.pos, net.clearance(p)]
				break
		# The middle of no plot lies inside another.
		for other: Lots.Lot in world.lots._cells.get(Vector2i((lot.pos / Lots.CELL).floor()), []):
			if other == lot: continue
			var q := (lot.pos - other.pos).rotated(other.yaw)
			if absf(q.x) < other.half.x and absf(q.y) < other.half.y: crowd += "%s in %s at %s, " % [lot.kind, other.kind, lot.pos]
	t._check(blocked == "", "no building stands on a road " + blocked)
	t._check(crowd == "", "nor in another " + crowd)
	t._check(unknown.is_empty(), "every kind of plot has a builder %s" % [unknown.keys()])
	t._check(homes > 350 and kinds.size() > 40, "%d buildings of %d kinds" % [homes, kinds.size()])
	for place: Array in Coast.PLACES: t._check(kinds.has(place[0]), place[0] + " stands")


## Text direction can be proved without a renderer: in a text of two words the gap lies
## where the second word, which stands on the left, ends.
func _signs() -> void:
	t._check(Metrics.STAMP == Signs.stamp() and Metrics.WIDE.size() == Signs.TABLE.size(), "the picture of the signs matches their table")
	var atlas: Image = load("res://world/signs.res")
	t._check(atlas.get_size() == Vector2i(2048, 2048) and atlas.has_mipmaps() and Signs.TABLE.size() <= Signs.COLUMNS * Signs.ROWS, "with room for %d texts" % Signs.TABLE.size())
	var faults := ""
	var tested := 0
	var mirrored := 0
	var index := 0
	var server := TextServerManager.get_primary_interface()
	for key: String in Signs.TABLE:
		var entry: Array = Signs.TABLE[key]
		if entry.size() < 2 or entry[1].is_empty(): faults += key + " has no meaning, "
		for letter: String in entry[0]:
			if letter != " " and (letter.unicode_at(0) < 0x600 or not Font_.has_char(letter.unicode_at(0))): faults += "%s cannot show %s, " % [key, letter]
		var words: PackedStringArray = entry[0].split(" ")
		if words.size() == 2:
			var left := _wide(words[1])
			var ratio := left / _wide(entry[0])
			var cell := Vector2i(index % Signs.COLUMNS, index / Signs.COLUMNS) * Vector2i(512, 64)
			var gap := _gap(atlas, cell)
			if absf(ratio - 0.5) > 0.06 and gap > 0.0:
				tested += 1
				if absf(gap - ratio) > absf(1.0 - gap - ratio): mirrored += 1
		index += 1
	t._check(faults == "", "every sign is written in Arabic script and explained " + faults)
	t._check(tested > 25 and mirrored == 0, "signs run from right to left (%d of %d do not)" % [mirrored, tested])
	t._check(server.has_feature(TextServer.FEATURE_SHAPING), "letters are joined")
	# On the quad the left edge of the picture is at the left for someone in front of it.
	var quad: Array = Signs.model().surface_get_arrays(0)
	for k in 4: t._check(signf(quad[Mesh.ARRAY_VERTEX][k].x) == signf(quad[Mesh.ARRAY_TEX_UV][k].x - 0.5) and signf(quad[Mesh.ARRAY_VERTEX][k].y) == -signf(quad[Mesh.ARRAY_TEX_UV][k].y - 0.5), "corner %d of a sign is where it belongs" % k)
	for board: Array in Coast.SIGNS:
		for row: Array in board[2]: t._check(Signs.TABLE.has(row[0]), "the board at %s has a text" % board[0])
	var boards := 0
	var plates := 0
	for lot: Lots.Lot in world.lots.lots:
		boards += int(lot.kind == "road_sign")
		plates += int(lot.kind == "street_plate")
		if lot.kind in ["road_sign", "street_plate"]: t._check(not Coast.board_at(lot.pos).is_empty(), "%s at %s is lettered" % [lot.kind, lot.pos])
	t._check(boards == Coast.SIGNS.size() and plates >= 16, "%d of %d boards and %d street names stand" % [boards, Coast.SIGNS.size(), plates])


static func _wide(text: String) -> float:
	return Font_.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 64).x


## Middle of the widest empty column of a cell, from 0 at its left to 1.
static func _gap(atlas: Image, cell: Vector2i) -> float:
	var best := 0
	var at := -1.0
	var run := 0
	for x in range(6, 506):
		var empty := true
		for y in range(3, 61, 2):
			if atlas.get_pixel(cell.x + x, cell.y + y).r > 0.15:
				empty = false
				break
		run = run + 1 if empty else 0
		if run > best:
			best = run
			at = (x - run * 0.5) / 512.0
	return at


## A car pushed sideways stays on the road, on bridges and mountain bends as well.
func _kerbs() -> void:
	var loose := ""
	for link: Network.Link in net.links:
		if not link.coast: continue
		for share: float in [0.2, 0.5, 0.8]:
			var place: Array = net.along(link, link.length * share)
			var side: Vector2 = net.sides[place[2]].normalized()
			for s: float in [-1.0, 1.0]:
				var p: Vector2 = roads.confine(Vector2(place[0].x, place[0].z) + side * s * (link.half + 6.0))
				if roads.clearance(p) > 0.3: loose = "%s at %s" % [link.name, p]
	t._check(loose == "", "nobody leaves the road " + loose)
	for stop: Dictionary in Stops.PLACES:
		if stop.has("coast"): t._check(roads.closest(stop.road).distance_to(stop.road) < 0.1 and Stops.at(stop.road + stop.side * (stop.get("kerb", 14.0) - 5.0)) == stop, stop.title + " serves its lane")
	for place: Dictionary in Places.LIST.filter(func(spot): return _far(spot.road)): t._check(roads.closest(place.road).distance_to(place.road) < 40.0, place.title + " is by a road")


static func _tris(mesh: Mesh) -> int:
	var out := 0
	for k in mesh.get_surface_count(): out += _count(mesh.surface_get_arrays(k))
	return out


static func _count(data: Array) -> int:
	return (data[Mesh.ARRAY_INDEX].size() if data[Mesh.ARRAY_INDEX] != null else data[Mesh.ARRAY_VERTEX].size()) / 3


func _budget() -> void:
	var city = load("res://city.gd").new()
	t.root.add_child(city)
	city.setup()
	var models: Dictionary = Props.models(city)
	var most := [0, 0, 0, 0]
	var pieces := 0
	var unknown := ""
	for x in range(10, 20):
		for y in range(4, 13):
			for near: bool in [true, false]:
				var chunk := Chunk.new(Vector2i(x, y), near, world)
				chunk.run()
				var sum := 0
				for part: Array in chunk.surfaces: sum += _count(part[0])
				for kind: String in chunk.instances:
					if not models.has(kind): unknown += kind + " "
					else: sum += _tris(models[kind]) * chunk.instances[kind].size() / 12
				var k := 0 if near else 2
				most[k] = maxi(most[k], sum)
				# Large surfaces come in pieces (Chunk.MOST_VERTICES), so that no frame waits for them.
				var materials := {}
				for part: Array in chunk.surfaces: materials[part[1]] = true
				pieces = maxi(pieces, chunk.surfaces.size() - materials.size())
				most[k + 1] = maxi(most[k + 1], materials.size() + chunk.instances.size() + int(not chunk.lenses.is_empty()))
	city.free()
	await t.process_frame
	print("NOTE coast squares: at most %d triangles and %d draws near, %d and %d far" % most)
	t._check(unknown == "", "squares only use shared models " + unknown)
	t._check(most[0] <= 27000 and most[1] <= 14 and most[2] <= 3600 and most[3] <= 6 and pieces <= 3, "squares stay within their budget %s, %d extra pieces" % [most, pieces])


func _arrive() -> void:
	game.interface._activate("badinan")
	await t.process_frame
	var p: Vector2 = game.player.pos
	t._check(game.game_state == "drive" and p.distance_to(Plan.START) < 1.0 and roads.clearance(p) < -2.0, "the menu starts a drive on the coast")
	var ahead: Vector2 = p + game.player.sim.forward() * 60.0
	t._check(roads.clearance(ahead) < -1.0 and not world.lots.covers(ahead), "with open road ahead")
	t._check(game.module("streamer")._signs.any(func(node): return node.visible), "and a word of welcome")
	# Tabs of the event page fit beside its briefing card.
	var wide := 0.0
	for title: String in Registry.CATEGORIES: wide += game.interface.bold.get_string_size(title.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x + 8.0
	t._check(wide < 560.0, "the event categories fit their row (%d px)" % wide)


func _navigation() -> void:
	var city: Vector2 = game.SPAWN
	var goals := []
	for place: Dictionary in Places.LIST:
		if _far(place.road): goals.append(place.road)
	for id: String in Estate.SIGHTS:
		if _far(Estate.SIGHTS[id][1]): goals.append(Estate.SIGHTS[id][1])
	t._check(goals.size() >= 19, "%d places and sights to visit" % goals.size())
	var failed := ""
	for goal: Vector2 in goals:
		for pair: Array in [[city, goal], [goal, city]]:
			var path: PackedVector2Array = roads.route(pair[0], pair[1])
			if path.size() < 3 or path[-1].distance_to(roads.closest(pair[1])) > 2.0:
				failed += "%s to %s, " % pair
				continue
			for i in range(1, path.size()):
				if roads.clearance(path[i].lerp(path[i - 1], 0.5)) > 1.0:
					failed += "off road near %s, " % path[i]
					break
	t._check(failed == "", "the satnav leads there and back " + failed)
	for i in range(36, Estate.TAGS.size()): t._check(_far(Estate.TAGS[i]) and roads.closest(Estate.TAGS[i]).distance_to(Estate.TAGS[i]) < 60.0, "tag %d hangs over a coast road" % i)


func _life() -> void:
	game.change_setting("pedestrians", 3 - game.profile.settings.pedestrians)
	game.start_mode("free")
	var people = game.module("people")
	for place: Array in [["the town", Vector2(3110, 1960), 12, 20], ["the shore", Vector2(3180, 2400), 6, 5], ["the old town", Vector2(3900, 2060), 1, 3]]:
		game.player.teleport(roads.closest(place[1]), 0.0)
		game.traffic.reset()
		people.reset_drive()
		for i in 240:
			game.traffic.step(DT, 0.0)
			if i % 4 == 0: people.drive_step(DT)
		var cars := 0
		for p: Vector2 in game.traffic.traffic_positions: cars += int(p.is_finite() and p.distance_to(game.player.pos) < 420.0)
		var walkers := 0
		for person in people.walkers: walkers += int(person.pos.is_finite())
		t._check(cars >= place[2] and walkers >= place[3], "%d cars and %d people around %s" % [cars, walkers, place[0]])
	# Lamps, lit windows and signs after dark.
	game.player.teleport(roads.closest(Vector2(3110, 1960)), 0.0)
	game.module("streamer").arrive()
	await t.process_frame
	var posts := 0
	for group in t.get_nodes_in_group("street_lamps"):
		if group.has_meta("posts"): 
			var data: PackedFloat32Array = group.get_meta("posts")
			for k in range(0, data.size(), 12): posts += int(Vector2(data[k + 3], data[k + 11]).distance_to(game.player.pos) < 200.0)
	t._check(posts > 15, "%d street lamps light the bazaar" % posts)


## Fast and slow drivers hold the narrow roads of the coast: none cuts a corner over the
## kerb and ends up on another road.
func _line() -> void:
	for route: String in ["shore", "bazaar", "zawa", "gara"]:
		var course = Routes.build(roads, route)
		for skill: float in [0.3, 0.8]:
			for id: int in [0, 4, 9]:
				var ai = Driver.new()
				ai.setup(roads, Catalog.spec(id), {}, skill)
				var way: Vector2 = course.forward(10.0)
				ai.place(course.at(10.0), atan2(-way.x, -way.y))
				ai.follow(course.points, course.loop)
				var off := 0.0
				var time := 0.0
				while time < 120.0 and not ai.finished and ai.progress < course.length * 1.2:
					ai.step(DT, [])
					time += DT
					var next: int = (ai._index + 1) % ai._line.size()
					off = maxf(off, ai.sim.pos.distance_to(Geometry2D.get_closest_point_to_segment(ai.sim.pos, ai._line[ai._index], ai._line[next])))
				t._check(time < 120.0 and off < 9.0, "car %d holds the %s course at skill %.1f (%.1f m off, %.0f s)" % [id, route, skill, off, time])


## Every event is driven to its end by the computer on its own tires. The player's car
## follows that car, so gates, laps, stops and judges see a real run.
func _events() -> void:
	t._check(Registry.in_category("Badinan Coast") == EVENTS, "six events of its own")
	for id: String in EVENTS:
		game.start_mode(id)
		game.countdown = 0.0
		game._screen("drive")
		var mode = game.activity
		t._check(mode.mode == id and roads.clearance(game.player.pos) < -1.0, id + " starts on the road")
		if "racers" in mode:
			for racer in mode.racers: t._check(roads.clearance(racer.ai.sim.pos) < -0.5, "%s has room for %s" % [id, racer.name])
		var ai = Driver.new()
		ai.setup(roads, Catalog.spec(game.player.car_id), {}, 0.8)
		ai.place(game.player.pos, game.player.yaw)
		var target := Vector2.INF
		var stand := 0.0
		var course = mode.course if "course" in mode else null
		if course: ai.follow(course.points, course.loop)
		for i in 60 * 420:
			if mode.finished: break
			if course == null and mode.target != target:
				target = mode.target
				if target.is_finite():
					var path: PackedVector2Array = roads.route(ai.sim.pos, target)
					# Racing drivers never start backwards and cannot turn around. Do it for
					# them, from a standstill, when the next stop lies behind.
					var way: Vector2 = path[0].direction_to(path[1])
					if way.dot(ai.sim.forward()) < -0.3: ai.place(ai.sim.pos, atan2(-way.x, -way.y))
					ai.follow(path)
			if course == null and ai.sim.pos.distance_to(target) < 9.0 and id == "bread_round":
				stand += DT # parked at the door
				ai.sim.velocity = Vector2.ZERO
			else:
				stand = 0.0
				ai.step(DT, [])
			game.player.teleport(ai.sim.pos, ai.sim.yaw)
			mode.step(DT, 0.0)
		print("NOTE %s: %s after %.1f s, medal %d, %s" % [id, mode.result_text, mode.clock, mode.medal, mode.medals])
		t._check(mode.finished and mode.clock > 30.0 and not mode.result_text.begins_with("TIME") and not mode.result_text.begins_with("TOO"), "%s is driven to its end (%s)" % [id, mode.result_text])
		if id in ["hill_climb", "bread_round", "coast_tour"]: t._check(mode.won and mode.medal >= 1, "%s can be won" % id)
		game.back_to_menu()
