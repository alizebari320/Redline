extends Node3D
## Fuel stations and repair shops beside the road. A driver uses one by stopping
## in the lane next to it, so no road or building has to make way.

const Panels = preload("res://car_mesh.gd")
const REACH := 13.0 # metres from the kerb point in which a car is served
const INK = Panels.INK
const X = Vector3.RIGHT
const Y = Vector3.UP
const Z = Vector3.BACK

## kind, point on the road's centre line, direction from there to the kerb
const PLACES := [
	{"kind": "fuel", "title": "Harbor Fuel", "road": Vector2(0, -60), "side": Vector2(1, 0)},
	{"kind": "fuel", "title": "Sunset Fuel", "road": Vector2(-480, 100), "side": Vector2(1, 0)},
	{"kind": "fuel", "title": "Eastside Fuel", "road": Vector2(480, -60), "side": Vector2(-1, 0)},
	{"kind": "fuel", "title": "Ridge Fuel", "road": Vector2(-380, -480), "side": Vector2(0, 1)},
	{"kind": "fuel", "title": "Quay Fuel", "road": Vector2(100, 480), "side": Vector2(0, -1)},
	{"kind": "repair", "title": "Center Garage", "road": Vector2(-60, 0), "side": Vector2(0, 1)},
	{"kind": "repair", "title": "Eastside Garage", "road": Vector2(480, -220), "side": Vector2(-1, 0)},
	{"kind": "repair", "title": "Quay Garage", "road": Vector2(-60, 320), "side": Vector2(0, 1)},
	# Outside the original city. "kerb" is the half width of a narrower road.
	{"kind": "fuel", "title": "Linden Fuel", "road": Vector2(1250, 0), "side": Vector2(0, 1)},
	{"kind": "fuel", "title": "Market Fuel", "road": Vector2(0, 860), "side": Vector2(1, 0)},
	{"kind": "fuel", "title": "Airport Fuel", "road": Vector2(300, 1580), "side": Vector2(0, 1)},
	{"kind": "fuel", "title": "Sands Fuel", "road": Vector2(-700, 2200), "side": Vector2(0, 1), "kerb": 7.0},
	{"kind": "repair", "title": "Northgate Garage", "road": Vector2(990, -320), "side": Vector2(0, -1)},
	{"kind": "repair", "title": "Airport Garage", "road": Vector2(620, 1580), "side": Vector2(0, 1)},
	{"kind": "repair", "title": "Sands Garage", "road": Vector2(-540, 2262), "side": Vector2(1, 0), "kerb": 7.0},
	# Badinan Coast: the boards come from world/shorefront.gd.
	{"kind": "fuel", "title": "Bazaar Fuel", "road": Vector2(3350, 2020), "side": Vector2(0, 1), "coast": true},
	{"kind": "fuel", "title": "Shore Fuel", "road": Vector2(3370, 2551), "side": Vector2(0, 1), "kerb": 6.5, "coast": true},
	{"kind": "repair", "title": "Newroz Garage", "road": Vector2(2800, 2200), "side": Vector2(-1, 0), "kerb": 7.0, "coast": true},
	{"kind": "repair", "title": "Hillside Garage", "road": Vector2(3260, 1745), "side": Vector2(0, 1), "kerb": 7.0, "coast": true},
]

var _lettered := true
var _glow: StandardMaterial3D
var _solid: StandardMaterial3D


func setup(roads) -> void:
	_solid = StandardMaterial3D.new()
	_solid.vertex_color_use_as_albedo = true
	_solid.vertex_color_is_srgb = true
	_solid.roughness = 0.8
	_glow = _solid.duplicate()
	_glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var meshes := {"fuel": _build(_fuel), "repair": _build(_repair)}
	_lettered = false
	var plain := {"fuel": _build(_fuel), "repair": _build(_repair)}
	for place: Dictionary in PLACES:
		var at := MeshInstance3D.new()
		at.mesh = (plain if place.has("coast") else meshes)[place.kind]
		at.name = place.title.validate_node_name()
		var kerb := kerb_of(place)
		# Local -Z looks from the building to the road.
		at.position = Vector3(kerb.x, roads.altitude(place.road), kerb.y)
		at.rotation.y = atan2(place.side.x, place.side.y)
		at.visibility_range_end = 420.0
		at.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(at)


static func kerb_of(place: Dictionary) -> Vector2:
	return place.road + place.side * place.get("kerb", 14.0)


## The closest place of a kind ("" for any), or {}.
static func nearest(p: Vector2, kind: String = "") -> Dictionary:
	var best := INF
	var result := {}
	for place: Dictionary in PLACES:
		if kind.is_empty() or place.kind == kind:
			var d := p.distance_squared_to(kerb_of(place))
			if d < best:
				best = d
				result = place
	return result


## The place a car at this point is standing at, or {}.
static func at(p: Vector2) -> Dictionary:
	var place := nearest(p)
	var kerb := kerb_of(place)
	var along := absf((p - kerb).cross(place.side))
	var away := (kerb - p).dot(place.side)
	return place if along < 9.0 and away > -2.0 and away < minf(REACH, place.get("kerb", REACH)) else {}


func _build(shape: Callable) -> ArrayMesh:
	var solid := Panels.new()
	var glow := Panels.new()
	shape.call(solid, glow)
	var mesh := solid.mesh()
	glow.add_surface(mesh)
	mesh.surface_set_material(0, _solid)
	mesh.surface_set_material(1, _glow)
	return mesh


## Local frame: the kerb is at the origin, the road at -Z, the lot at +Z.
func _ground(s: Panels, g: Panels, accent: Color) -> void:
	s.box(Vector3(0, 0.09, 6.4), Vector3(19, 0.17, 4.8), Color("6d7484"))
	# Bay on the road: a painted frame that shows where to stop.
	var y := Y * 0.03
	for x: float in [-8.0, 8.0]:
		g.strip(Vector3(x, 0, -0.9) + y, Vector3(x, 0, -6.4) + y, 0.22, Y, accent)
	g.strip(Vector3(-8, 0, -0.9) + y, Vector3(8, 0, -0.9) + y, 0.22, Y, accent)
	for k in 8:
		var x := -7.0 + k * 2.0
		g.strip(Vector3(x, 0, -6.4) + y, Vector3(x + 1.0, 0, -6.4) + y, 0.22, Y, accent)


func _fuel(s: Panels, g: Panels) -> void:
	var accent := Color("35e0b8")
	_ground(s, g, accent)
	for x: float in [-6.6, 6.6]:
		s.box(Vector3(x, 2.35, 5.4), Vector3(0.34, 4.7, 0.34), Color("c6cdd6"))
	s.box(Vector3(0, 4.92, 3.9), Vector3(17.0, 0.62, 7.4), Color("e4e8ec"))
	s.box(Vector3(0, 5.27, 3.9), Vector3(16.6, 0.1, 7.0), Color("8b94a3"))
	g.box(Vector3(0, 4.92, 0.17), Vector3(17.04, 0.22, 0.06), accent)
	for x: float in [-8.53, 8.53]:
		g.box(Vector3(x, 4.92, 3.9), Vector3(0.05, 0.22, 7.44), accent)
	for x: float in [-4.6, 0.0, 4.6]:
		g.box(Vector3(x, 4.59, 3.7), Vector3(1.7, 0.05, 1.7), Color("fff3dc"))
	if _lettered: g.letters("FUEL", Vector3(0, 4.93, 0.12), -X, Y, 2.6, 0.42, Color("ffffff"), 0, 0.2)
	for x: float in [-3.4, 3.4]:
		var p := Vector3(x, 0, 3.0)
		s.box(p + Y * 0.24, Vector3(2.6, 0.16, 1.1), Color("c2b06a"))
		s.box(p + Y * 1.13, Vector3(0.92, 1.62, 0.52), Color("f0f3f5"))
		s.box(p + Y * 2.02, Vector3(1.0, 0.18, 0.6), Color("1b9c82"))
		s.box(p + Y * 0.62, Vector3(0.95, 0.42, 0.55), Color("1b9c82"))
		s.box(p + Vector3(0, 1.52, -0.265), Vector3(0.62, 0.4, 0.02), INK)
		g.box(p + Vector3(0, 1.57, -0.28), Vector3(0.5, 0.09, 0.01), Color("ffd87a"))
		g.box(p + Vector3(0, 1.43, -0.28), Vector3(0.34, 0.06, 0.01), accent)
		for side: float in [-1.0, 1.0]:
			var nozzle := p + Vector3(side * 0.5, 1.2, -0.1)
			s.box(nozzle, Vector3(0.09, 0.3, 0.16), INK)
			var last := nozzle - Y * 0.1
			for k in range(1, 7): # hose
				var next := nozzle + Vector3(side * 0.17 * sin(k * PI / 6.0), -0.1 - 0.62 * sin(k * PI / 6.0) * 0.9 - 0.04 * k, 0.0)
				s.strip(last, next, 0.045, -Z, INK)
				s.strip(last, next, 0.045, X * side, INK)
				last = next
	# Shop at the back and the price totem.
	s.box(Vector3(0, 1.72, 8.0), Vector3(9.6, 3.1, 1.6), Color("b9c1cd"))
	g.box(Vector3(-1.6, 1.62, 7.18), Vector3(5.2, 1.7, 0.03), Color("9fd8e6"))
	for x: float in [-4.2, -2.9, -1.6, -0.3, 1.0]:
		s.box(Vector3(x, 1.62, 7.15), Vector3(0.09, 1.8, 0.05), Color("39424f"))
	s.box(Vector3(2.6, 1.32, 7.17), Vector3(1.3, 2.3, 0.05), Color("39424f"))
	s.box(Vector3(-8.7, 2.9, 5.0), Vector3(0.36, 5.8, 1.5), Color("16202c"))
	for side: float in [-1.0, 1.0]:
		var face := Vector3(-8.7 + side * 0.19, 0, 5.0)
		g.box(face + Y * 5.1, Vector3(0.02, 0.9, 1.3), accent)
		g.letters("AZ", face + Y * 5.1 + X * side * 0.02, -Z * side, Y, 0.8, 0.5, Color("0a2a2a"), 0, 0.2)
		for k in 3:
			g.letters(["95-6", "98-7", "E-4"][k], face + Y * (4.0 - k * 0.7) + X * side * 0.01, -Z * side, Y, 1.0, 0.36, [Color("ffd87a"), Color("ff8f6b"), Color("7ad0ff")][k], 0, 0.18)


func _repair(s: Panels, g: Panels) -> void:
	var accent := Color("ff9a3c")
	_ground(s, g, accent)
	var wall := Color("7d8796")
	s.box(Vector3(0, 2.6, 8.9), Vector3(17.6, 5.0, 0.3), Color("566072"))
	for x: float in [-8.7, 0.0, 8.7]:
		s.box(Vector3(x, 2.6, 6.6), Vector3(0.36, 5.0, 4.6), wall)
	s.box(Vector3(0, 5.2, 6.5), Vector3(18.0, 0.4, 5.2), Color("454e5e"))
	s.box(Vector3(0, 4.62, 4.3), Vector3(17.8, 0.86, 0.34), Color("1a2230"))
	g.box(Vector3(0, 4.13, 4.1), Vector3(17.8, 0.09, 0.05), accent)
	if _lettered: g.letters("REPAIR", Vector3(0, 4.64, 4.11), -X, Y, 5.4, 0.56, accent, 0, 0.2)
	# Left bay: open, with a lift, tool wall and light strips. Right bay: roller door.
	for z: float in [5.4, 7.4]:
		g.box(Vector3(4.4, 4.92, z), Vector3(5.6, 0.06, 0.16), Color("eaf4ff"))
	for x: float in [2.7, 6.1]:
		s.box(Vector3(x, 1.5, 6.6), Vector3(0.3, 2.7, 0.4), Color("d23b2e"))
		s.box(Vector3(x + (0.7 if x < 4.0 else -0.7), 0.95, 6.6), Vector3(1.2, 0.12, 0.24), Color("2a313d"))
	s.box(Vector3(4.4, 1.0, 8.4), Vector3(5.0, 0.12, 0.7), Color("a8794a"))
	s.box(Vector3(4.4, 0.55, 8.4), Vector3(4.6, 0.8, 0.6), Color("c43a2c"))
	for k in 5:
		s.box(Vector3(2.6 + k * 0.9, 2.3, 8.72), Vector3(0.12, 0.5 + 0.12 * (k % 3), 0.05), Color("cfd6dd"))
	for k in 12:
		s.box(Vector3(-4.4, 0.36 + k * 0.33, 4.62), Vector3(8.0, 0.29, 0.1 if k % 2 == 0 else 0.13), Color("a9b2bf"))
	for k in 4: # tyre stack
		s.ring(Vector3(8.0, 0.32 + k * 0.24, 3.4), X, Z, 0.17, 0.36, Y, INK, 0, 14)
		s.ring(Vector3(8.0, 0.32 + k * 0.24, 3.4), X, Z, 0.36, 0.36, Vector3.ZERO, Color("20242d"), 0, 14, -Y * 0.22)
	s.box(Vector3(-8.2, 0.7, 3.4), Vector3(0.7, 1.05, 0.5), Color("c43a2c"))
	for k in 3:
		s.box(Vector3(-8.2, 0.42 + k * 0.3, 3.14), Vector3(0.6, 0.03, 0.03), Color("e8e8e8"))
