extends Node3D

const Gps = preload("res://world/gps.gd")
const OFF_ROUTE := 24.0 # metres from the route before a new one is planned
const WRONG_WAY := 45.0 # metres driven back along the route
const REPLAN := 0.35 # seconds until the driver's place on a new route is looked up
const FOLLOW := 0.1

var route = PackedVector2Array()
var target = Vector2.INF
var distance = 0.0
var remaining = 0.0
var eta = 0.0 # seconds at an ordinary pace
var mode = 0 # Gps.FASTEST or Gps.SHORTEST
var next_turn = {} # {kind: turn, roundabout, exit, ramp, merge or arrive; side: -1 left, 1 right; road; exit; distance}
var recalculations = 0 # since the destination was set
var _planner
var _trip
var _leg = 1
var _far = 0.0 # metres of the route covered
var roads
var player # optional: its road segment keeps routes on the right level
var sign = Node3D.new()
var time = 0.0

func setup(network) -> void:
	roads = network
	add_child(sign)
	var material = StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = Color("6dfff5")
	for i in 3:
		var mesh = MeshInstance3D.new()
		if i == 0:
			var ring = TorusMesh.new()
			ring.inner_radius = 4.65
			ring.outer_radius = 5.0
			mesh.mesh = ring
			mesh.position.y = .25
		else:
			var bar = BoxMesh.new()
			bar.size = Vector3(2.3, .48, .48)
			mesh.mesh = bar
			mesh.position = Vector3(-.85 if i == 1 else .85, 4, 0)
			mesh.rotation.z = -.6 if i == 1 else .6
		mesh.material_override = material
		sign.add_child(mesh)
	sign.visible = false

func navigate(p: Vector2) -> void:
	target = roads.closest(p) if p.is_finite() else Vector2.INF
	sign.visible = target.is_finite()
	remaining = 0.0
	distance = 0.0
	eta = 0.0
	next_turn = {}
	recalculations = 0
	_trip = null
	route = PackedVector2Array()
	if sign.visible: position = Vector3(target.x, roads.altitude(target), target.y)

## Plan again from here.
func refresh(pos: Vector2) -> void:
	distance = 0.0
	if not target.is_finite(): return
	remaining = REPLAN
	if _planner == null: _planner = Gps.new(roads)
	var heading := Vector2.ZERO
	if player: heading = Vector2.UP.rotated(-player.yaw)
	_trip = _planner.plan(pos, target, mode, player.sim.segment if player else -1, -1, heading)
	_leg = 1
	_far = 0.0
	_advance(pos)

## Move along the planned route; false once the driver has left it.
func _advance(pos: Vector2) -> bool:
	var points: PackedVector2Array = _trip.points
	if points.size() < 2:
		route = points
		distance = 0.0
		eta = 0.0
		next_turn = _trip.turns[0].duplicate()
		next_turn.distance = 0.0
		return true
	# Look a little way ahead only, so that a road crossing over ours is not taken for it.
	var best := INF
	var at := Vector2.ZERO
	var leg: int = _leg
	var reach: float = _trip.stations[_leg] + 90.0
	for i in range(_leg, points.size()):
		var p := Geometry2D.get_closest_point_to_segment(pos, points[i - 1], points[i])
		var away := p.distance_squared_to(pos)
		if away < best:
			best = away
			at = p
			leg = i
		if _trip.stations[i] > reach: break
	if best > OFF_ROUTE * OFF_ROUTE: return false
	_leg = leg
	var done: float = _trip.stations[leg - 1] + points[leg - 1].distance_to(at)
	# Driving the wrong way along the route also counts as leaving it.
	_far = maxf(_far, done)
	if done < _far - WRONG_WAY: return false
	route = points.slice(leg - 1)
	route[0] = at
	distance = _trip.length - done
	var share: float = (done - _trip.stations[leg - 1]) / maxf(0.01, _trip.stations[leg] - _trip.stations[leg - 1])
	eta = _trip.time - lerpf(_trip.seconds[leg - 1], _trip.seconds[leg], share)
	for turn: Dictionary in _trip.turns:
		if turn.station >= done - 1.0:
			next_turn = turn.duplicate()
			next_turn.distance = maxf(0.0, turn.station - done)
			break
	return true

## 0 for the quickest way, 1 for the shortest.
func set_mode(wanted: int, pos: Vector2) -> void:
	if wanted == mode: return
	mode = wanted
	refresh(pos)

## The next turn in words, without its distance.
func instruction() -> String:
	if next_turn.is_empty(): return ""
	var way: String = ["left", "", "right"][next_turn.side + 1]
	match next_turn.kind:
		"turn": return "Turn %s onto %s" % [way, next_turn.road]
		"roundabout": return "At the roundabout take exit %d onto %s" % [next_turn.exit, next_turn.road]
		"exit": return "Take the exit"
		"ramp": return "Take the slip road"
		"merge": return "Join %s" % next_turn.road
	return "Arrive at your destination"

func step(dt: float, pos: Vector2) -> bool:
	if not target.is_finite(): return false
	time += dt
	sign.rotation.y = atan2(pos.x-target.x,pos.y-target.y)
	sign.position.y = .15+.14*sin(time*3.5)
	if pos.distance_to(target) < 15:
		navigate(Vector2.INF)
		return true
	remaining -= dt
	if remaining <= 0.0:
		remaining = FOLLOW
		if _trip == null: refresh(pos)
		elif not _advance(pos):
			recalculations += 1
			refresh(pos)
	return false
