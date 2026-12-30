extends Node3D
## A few places where a gang has shut the right-hand lane: signs, a lower limit, a
## taper of cones, an arrow board and plant. Packed away while an event is running.

const Props = preload("res://world/roadside_props.gd")
const Zone = preload("res://world/road_zone.gd")
## title, a point on the lane to shut, the way traffic goes there, limit km/h
const SITES := [
	["Azure Parkway", Vector2(785, -500), Vector2(0, 1), 70],
	["Coast Ring", Vector2(815, 923), Vector2(0, -1), 70],
	["Southgate Road", Vector2(895, 331), Vector2(1, 0), 40],
	["Airport Boulevard", Vector2(706, 1591), Vector2(1, 0), 40],
]
const TAPER := 36.0
const LENGTH := 64.0 # with the lane fully shut
const APPROACH := 110.0

class Site:
	var title: String
	var zone := Zone.new()
	var root := Node3D.new()
	var lane
	var begin: float # where the first cone stands along the lane
	var edge: float # offsets from the lane's middle: far edge of the road ...
	var line: float # ... and the line to the open lane
	var segment := -1
	var cones: MultiMeshInstance3D
	var home: Array[Transform3D] = []
	var pose: Array[Transform3D] = [] # where they are now
	var loose: Array[Vector3] = [] # velocity of a cone that was hit
	var moving := PackedInt32Array()
	var touched := false
	var plant: Array = []

## Vehicle-shaped things a car can run into; read like a driver by police and traffic.
class Still:
	var pos: Vector2
	var heading: Vector2
	var height := 0.0
	var arm := 1.3
	var speed := 0.0
	var cooldown := 0.0
	var stagger := 0.0
	var slide_target := 0.0
	var velocity := Vector2.ZERO

var sites: Array[Site] = []
var beacon: StandardMaterial3D

var _game


func setup(game) -> void:
	_game = game
	beacon = StandardMaterial3D.new()
	beacon.albedo_color = Props.AMBER
	beacon.emission_enabled = true
	beacon.emission = Props.AMBER
	for row: Array in SITES:
		var lane = _lane(row[1], row[2])
		if lane:
			_build(row, lane)


func _lane(at: Vector2, way: Vector2):
	for near in _game.traffic.network.sites_near(at, 40.0):
		var lane = near.lane
		if lane.link >= 0 and lane.left >= 0 and lane.right < 0:
			var s: float = lane.path.get_closest_offset(at)
			var along: Vector2 = lane.path.sample_baked(s).direction_to(lane.path.sample_baked(s + 2.0))
			if along.dot(way) > 0.9 and lane.path.sample_baked(s).distance_to(at) < 3.0:
				return lane
	return null


func _build(row: Array, lane) -> void:
	var web = _game.traffic.network
	var roads = _game.roads
	var link = roads.net.links[lane.link]
	var site := Site.new()
	site.title = row[0]
	site.lane = lane
	var middle: float = lane.path.get_closest_offset(row[1])
	site.begin = middle - (TAPER + LENGTH) * 0.5
	var beside = web.lanes[lane.left]
	var gap: float = lane.path.sample_baked(middle).distance_to(beside.path.get_closest_point(row[1]))
	# The lane's own segment: at a crossing another road may be just as near.
	site.segment = _segment(link, row[1])
	var center: Vector2 = roads.net.points[site.segment - roads.edges.size()]
	var out: float = absf((row[1] - center).cross(roads.direction_of(site.segment)))
	site.edge = link.half - out - 0.35
	site.line = 0.3 - gap * 0.5
	site.zone.cover(web, row[1], row[2], lane.link, APPROACH + (TAPER + LENGTH) * 0.5 - 40.0, (TAPER + LENGTH) * 0.5 + 12.0)
	site.zone.height = roads.height_on(row[1], site.segment)
	site.zone.limit = row[3] / 3.6
	site.zone.close(lane, site.begin, site.begin + TAPER + LENGTH + 12.0)
	add_child(site.root)
	_cones(site)
	_put(site, "works", -APPROACH, site.edge + 1.4)
	_put(site, "limit %d" % row[3], -APPROACH + 30.0, site.edge + 1.4)
	_put(site, "merge", -46.0, site.edge + 1.4)
	_put(site, "limit %d" % roundi(link.limit), TAPER + LENGTH + 24.0, site.edge + 1.4)
	_put(site, "board", TAPER + 2.0, 0.4)
	for i in 3:
		_put(site, "barrier", TAPER + 12.0 + i * 1.2, 0.5)
	_put(site, "patch", TAPER + 36.0, 0.2).scale = Vector3(1.0, 1.0, 26.0)
	_put(site, "roller", TAPER + 32.0, 0.3)
	_solid(site, TAPER + 2.0, 0.4, 0.5)
	_solid(site, TAPER + 32.0, 0.3, 1.5)
	for s: float in [TAPER + 2.0, TAPER + 32.0]:
		var lamp := _put(site, "beacon", s, 0.3, 3.15 if s < TAPER + 10.0 else 2.85)
		lamp.material_override = beacon
	sites.append(site)


func _segment(link, at: Vector2) -> int:
	var net = _game.roads.net
	var best := INF
	var found := -1
	for i in range(link.first, link.first + link.count - 1):
		var d: float = at.distance_squared_to(Geometry2D.get_closest_point_to_segment(at, net.points[i], net.points[i + 1]))
		if d < best:
			best = d
			found = i
	return _game.roads.edges.size() + found


## [place, direction of travel] at a distance from the first cone.
func at(site: Site, s: float, offset: float) -> Array:
	var path: Curve2D = site.lane.path
	var way := path.sample_baked(site.begin + s - 1.0).direction_to(path.sample_baked(site.begin + s + 1.0))
	return [path.sample_baked(site.begin + s) + Vector2(-way.y, way.x) * offset, way]


func _put(site: Site, kind: String, s: float, offset: float, up := 0.0) -> MeshInstance3D:
	var spot := at(site, s, offset)
	var node := Props.node(kind, kind not in ["beacon", "patch"])
	var ground: float = _ground(site, spot[0])
	node.position = Vector3(spot[0].x, ground + (0.025 if kind == "patch" else up), spot[0].y)
	node.rotation.y = atan2(-spot[1].x, -spot[1].y)
	site.root.add_child(node)
	return node


func _ground(site: Site, p: Vector2) -> float:
	return _game.roads.height_on(p, _segment(_game.roads.net.links[site.lane.link], p))


func _solid(site: Site, s: float, offset: float, arm: float) -> void:
	var spot := at(site, s, offset)
	var still := Still.new()
	still.pos = spot[0]
	still.heading = spot[1]
	still.arm = arm
	still.height = _ground(site, spot[0])
	site.plant.append(still)


func _cones(site: Site) -> void:
	var line: Array[Vector2] = [] # distance, offset
	for i in 9:
		line.append(Vector2(TAPER * i / 9.0, lerpf(site.edge, site.line, i / 9.0)))
	for i in 12:
		line.append(Vector2(TAPER + LENGTH * i / 11.0, site.line))
	for i in 3:
		line.append(Vector2(TAPER + LENGTH + 4.0 * (i + 1), lerpf(site.line, site.edge, (i + 1) / 3.0)))
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = Props.mesh("cone")
	many.instance_count = line.size()
	for i in line.size():
		var spot := at(site, line[i].x, line[i].y)
		site.home.append(Transform3D(Basis(Vector3.UP, i * 1.3), Vector3(spot[0].x, _ground(site, spot[0]), spot[0].y)))
		site.pose.append(site.home[i])
		site.loose.append(Vector3.ZERO)
		many.set_instance_transform(i, site.home[i])
	site.cones = MultiMeshInstance3D.new()
	site.cones.multimesh = many
	site.cones.material_override = Props.finish()
	site.cones.visibility_range_end = 420.0
	site.root.add_child(site.cones)


## Put every cone back where it belongs.
func tidy(site: Site) -> void:
	if not site.touched:
		return
	site.touched = false
	site.moving.clear()
	for i in site.home.size():
		site.pose[i] = site.home[i]
		site.cones.multimesh.set_instance_transform(i, site.home[i])
		site.loose[i] = Vector3.ZERO


func open(on: bool) -> void:
	for site in sites:
		tidy(site)
		site.root.visible = on


func step(dt: float) -> void:
	var player = _game.player
	for site in sites:
		var away: float = site.zone.pos.distance_squared_to(player.pos)
		if away > 320.0 * 320.0:
			tidy(site)
			continue
		if away < 110.0 * 110.0 and player.speed > 3.0 and absf(player.position.y - site.zone.height) < 5.0:
			_knock(site, player)
		var many := site.cones.multimesh
		for k in range(site.moving.size() - 1, -1, -1):
			var i := site.moving[k]
			var pose := site.pose[i]
			site.loose[i].y -= 9.8 * dt
			pose.origin += site.loose[i] * dt
			var flat := Vector3(site.loose[i].z, 0.0, -site.loose[i].x)
			if flat.length_squared() > 0.01:
				pose.basis = Basis(flat.normalized(), minf(flat.length() * 1.6, 14.0) * dt) * pose.basis
			if pose.origin.y <= site.home[i].origin.y + 0.12 and site.loose[i].y < 0.0:
				site.loose[i] *= Vector3(0.55, -0.3, 0.55)
				pose.origin.y = site.home[i].origin.y + 0.12
				if site.loose[i].length_squared() < 0.6:
					# Lying on its side.
					var lie := Basis(Vector3.UP, i * 2.1) * Basis(Vector3.RIGHT, PI * 0.47)
					pose.basis = lie
					site.moving.remove_at(k)
			site.pose[i] = pose.orthonormalized()
			many.set_instance_transform(i, site.pose[i])


func _knock(site: Site, player) -> void:
	var nose := Vector2.UP.rotated(-player.yaw)
	for i in site.home.size():
		if site.loose[i] != Vector3.ZERO:
			continue
		var gap: Vector2 = Vector2(site.home[i].origin.x, site.home[i].origin.z) - player.pos
		if gap.length_squared() > 7.0 or absf(gap.dot(nose)) > 2.45 or absf(gap.cross(nose)) > 1.15:
			continue
		var push: Vector2 = player.velocity * 0.55 + gap.normalized() * 2.0
		site.loose[i] = Vector3(push.x, 1.6 + minf(4.0, player.speed * 0.02), push.y)
		site.moving.append(i)
		site.touched = true
		player.velocity *= 0.992


func places() -> Array:
	var list := []
	for site in sites:
		list.append({"title": "Roadworks  /  " + site.title, "kind": "works", "road": site.zone.pos, "side": Vector2.ZERO})
	return list
