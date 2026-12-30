extends Node3D
## Breakdowns and minor crashes on the shoulder. One at a time, set up out of sight
## and cleared away out of sight. No lane is ever shut, and nothing happens on the
## way to the driver's destination or while an event is running.

const Props = preload("res://world/roadside_props.gd")
const Zone = preload("res://world/road_zone.gd")
const Works = preload("res://world/roadworks.gd")
const Plan = preload("res://world/plan.gd")
const Network = preload("res://world/network.gd")
const Cars = preload("res://cars.gd")
const Police = preload("res://police/models.gd")
const NEAR := 230.0
const FAR := 430.0
const PLAIN_SIGHT := 400.0 # beyond this a parked car is not noticed
const GONE := 480.0
const PATIENCE := 100.0 # seconds before it may be cleared away behind the driver
const PAINT := [0x7c2f2bff, 0xd8d9d4ff, 0x35506bff, 0x51604aff, 0xd89630ff, 0x797d89ff]
const ROADS := [Plan.STREET, Plan.AVENUE, Plan.HIGHWAY, Plan.COUNTRY, Plan.MOUNTAIN, Plan.SERVICE]

var kind := "" # "breakdown", "crash" or empty
var zone := Zone.new()
var bodies: Array = [] # Works.Still, for contact and for others to drive around
var random := RandomNumberGenerator.new()
var segment := -1

var _game
var _wait := 20.0
var _age := 0.0
var _clock := 0.0
var _models: Array[Node3D] = []
var _patrol: Node3D
var _strobe := OmniLight3D.new()
var _triangles: Array[MeshInstance3D] = []
var _blinkers: Array[MeshInstance3D] = []
var _pool: Array = [] # Works.Still


func setup(game, beacon: Material) -> void:
	_game = game
	for id in [1, 2, 3, 0]:
		var car: Node3D = Cars.build(id, Color.WHITE, 0, false, true)
		_models.append(car)
		add_child(car)
	_patrol = Police.build("patrol")
	add_child(_patrol)
	_strobe.omni_range = 16.0
	add_child(_strobe)
	for i in 2:
		var triangle := Props.node("triangle", false)
		add_child(triangle)
		_triangles.append(triangle)
	for i in 4:
		var lamp := Props.node("beacon", false)
		lamp.material_override = beacon
		lamp.scale = Vector3(1.1, 0.8, 0.5)
		add_child(lamp)
		_blinkers.append(lamp)
	for i in 3:
		_pool.append(Works.Still.new())
	clear()


func clear() -> void:
	kind = ""
	bodies.clear()
	_age = 0.0
	for group: Array in [_models, [_patrol, _strobe], _triangles, _blinkers]:
		for node: Node3D in group:
			node.visible = false


## Start a drive. The same seed brings the same events to the same drive.
func restart(seed_value: int) -> void:
	clear()
	random.seed = seed_value
	_wait = random.randf_range(15.0, 35.0)


## True when the set of zones changed.
func step(dt: float, busy: bool) -> bool:
	_clock += dt
	if kind != "":
		_age += dt
		var d: float = zone.pos.distance_to(_game.player.pos)
		if d > GONE or _age > PATIENCE and d > NEAR and unseen(zone.pos):
			clear()
			_wait = random.randf_range(25.0, 60.0)
			return true
		return false
	_wait -= dt
	if _wait > 0.0 or busy:
		return false
	_wait = 1.5
	var spot := find()
	if spot.is_empty():
		return false
	place(spot, "crash" if random.randf() < 0.4 else "breakdown")
	return true


func unseen(p: Vector2) -> bool:
	var player = _game.player
	return p.distance_to(player.pos) > PLAIN_SIGHT or not _game.traffic.police.streets.visible(p, player.pos)


## A piece of straight shoulder nobody can see yet, or an empty dictionary.
func find() -> Dictionary:
	var sites: Array = _game.traffic.network.sites_near(_game.player.pos, FAR)
	if sites.is_empty():
		return {}
	for attempt in 6:
		var site = sites[random.randi_range(0, sites.size() - 1)]
		if site.pos.distance_squared_to(_game.player.pos) < NEAR * NEAR:
			continue
		var spot := shoulder(site.lane, site.distance)
		if not spot.is_empty() and unseen(spot.pos):
			return spot
	return {}


## The shoulder beside a lane, if this is a fair place to stand.
func shoulder(lane, s: float) -> Dictionary:
	if lane.right >= 0 or lane.link < 0 and not lane.outer or s < 48.0 or lane.length - s < 32.0:
		return {}
	var roads = _game.roads
	if lane.link >= 0 and roads.net.links[lane.link].kind not in ROADS:
		return {}
	var p: Vector2 = lane.path.sample_baked(s)
	var id: int = roads.segment_at(p)
	if id >= roads.edges.size():
		var i: int = id - roads.edges.size()
		if roads.net.owner[i] != lane.link or roads.net.decks[i] != Network.GROUND:
			return {}
	elif lane.link >= 0 or roads.road_class(id) == "bridge":
		return {}
	var way: Vector2 = lane.path.sample_baked(s - 2.0).direction_to(lane.path.sample_baked(s + 2.0))
	for k in 7:
		# Straight enough for the triangle to be seen, and for the cars to line up.
		var there: float = s - 42.0 + k * 10.0
		if lane.path.sample_baked(there).direction_to(lane.path.sample_baked(there + 2.0)).dot(way) < 0.985:
			return {}
	var right := Vector2(-way.y, way.x)
	var center: Vector2 = roads.closest(p, id)
	var pos: Vector2 = center + right * (roads.half_width(id) - 0.9)
	if right.dot(pos - p) < 2.3 or pos.distance_squared_to(_game.SPAWN) < 90.0 * 90.0:
		return {} # the lane is too close to the edge to leave room
	for zone_near in _game.traffic.zones:
		if zone_near != zone and zone_near.pos.distance_to(pos) < zone_near.reach + 90.0:
			return {}
	for block in _game.traffic.police.blocks:
		if block.active and block.center.distance_to(pos) < 130.0:
			return {}
	if _on_the_way(pos):
		return {}
	return {"pos": pos, "way": way, "lane": lane, "distance": s, "segment": id, "center": p}


func _on_the_way(p: Vector2) -> bool:
	var target: Vector2 = _game.nav.target
	if not target.is_finite():
		return false
	if target.distance_squared_to(p) < 90.0 * 90.0:
		return true
	var route: PackedVector2Array = _game.nav.route
	for i in range(1, route.size()):
		if Geometry2D.get_closest_point_to_segment(p, route[i - 1], route[i]).distance_squared_to(p) < 24.0 * 24.0:
			return true
	return false


func place(spot: Dictionary, what: String) -> void:
	clear()
	kind = what
	segment = spot.segment
	var roads = _game.roads
	var way: Vector2 = spot.way
	zone.cover(_game.traffic.network, spot.center, way, spot.lane.link, 38.0, 14.0)
	zone.height = roads.height_on(spot.pos, segment)
	zone.limit = roads.speed_limit(segment) / 3.6 * 0.6
	var first := random.randi_range(0, _models.size() - 1)
	_park(_models[first], 0, spot, 0.0, 0.0 if what == "breakdown" else -0.07)
	if what == "crash":
		_park(_models[(first + 1 + random.randi_range(0, 2)) % 4], 1, spot, -5.4, 0.1)
		_park(_patrol, 2, spot, -14.0, 0.0)
		_strobe.position = _patrol.position + Vector3.UP * 2.2
	var back := -30.0 if what == "breakdown" else -36.0
	_stand(_triangles[0], spot, back, 0.1)
	if what == "crash":
		_stand(_triangles[1], spot, back + 7.0, 0.3)


## Follows the road, so nothing ends up on the grass where the shoulder bends.
func _stand(node: Node3D, spot: Dictionary, along: float, side: float) -> Vector2:
	var path: Curve2D = spot.lane.path
	var s: float = spot.distance + along
	var way := path.sample_baked(s - 1.0).direction_to(path.sample_baked(s + 1.0))
	var p: Vector2 = path.sample_baked(s) + Vector2(-way.y, way.x) * (spot.center.distance_to(spot.pos) + side)
	node.position = Vector3(p.x, _game.roads.height_on(p, segment) + 0.02, p.y)
	node.rotation = Vector3(0.0, atan2(-way.x, -way.y), 0.0)
	node.visible = true
	return p


func _park(car: Node3D, index: int, spot: Dictionary, along: float, twist: float) -> void:
	var p := _stand(car, spot, along, 0.0)
	var roads = _game.roads
	var way := Vector2.UP.rotated(-car.rotation.y - twist)
	var climb: float = roads.height_on(p + way * 1.4, segment) - roads.height_on(p - way * 1.4, segment)
	car.rotation = Vector3(atan2(climb, 2.8), atan2(-way.x, -way.y), 0.0)
	var still: Works.Still = _pool[index]
	still.pos = p
	still.heading = way
	still.height = car.position.y
	bodies.append(still)
	if car == _patrol:
		return
	car.finish.set_shader_parameter("paint", Color.hex(PAINT[random.randi_range(0, PAINT.size() - 1)]))
	Cars.animate(car, 0.0, 0.0, false, false, -1.0, false)
	if index < 2:
		for i in 2:
			var lamp := _blinkers[index * 2 + i]
			lamp.transform = car.transform * Transform3D(Basis.from_scale(Vector3(1.0, 0.7, 0.4)), Vector3(-0.78 + 1.56 * i, 0.72, 2.2))
			lamp.visible = true


func show_lights(night: float) -> void:
	if not _patrol.visible:
		return
	Police.animate(_patrol, false, true, _clock)
	var beat := fmod(_clock * 1.75, 1.0)
	_strobe.visible = night > 0.05
	_strobe.light_color = Color("ff3020") if beat < 0.5 else Color("2f62ff")
	_strobe.light_energy = night * 5.0 * absf(sin(beat * TAU))
