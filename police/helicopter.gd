extends Node3D
## Air unit. Flies with its own momentum above the streets, sweeps with a
## searchlight and runs short of fuel, so it can always be waited out.

const Models = preload("res://police/models.gd")
const Cars = preload("res://cars.gd")
const HEIGHT := 27.0
const TOP := 58.0 # m/s: slower than a fast car on a clear road
const THRUST := 15.0
const REACH := 95.0

var pos := Vector2.INF
var velocity := Vector2.ZERO
var active := false
var leaving := false
var fuel := 0.0
var aim := Vector2.ZERO # where the light points
var sees := false

var _roads
var _yaw := 0.0
var _route := PackedVector2Array()
var _replan := 0.0
var _finish: ShaderMaterial
var _hull: Node3D
var _rotor: MeshInstance3D
var _tail: MeshInstance3D
var _lamp: SpotLight3D
var _beam: MeshInstance3D
var _altitude := 0.0


func setup(roads) -> void:
	_roads = roads
	name = "AirUnit"
	visible = false
	_hull = Node3D.new()
	add_child(_hull)
	_finish = Cars._material(Color("1b2b49"))
	Models._attach(_hull, "Fuselage", Models._mesh("fuselage"), _finish)
	_rotor = Models._attach(_hull, "Rotor", Models._mesh("rotor"), _finish)
	_rotor.position = Vector3(0, 1.62, 0.1)
	_tail = Models._attach(_hull, "TailRotor", Models._mesh("tail_rotor"), _finish)
	_tail.position = Vector3(0.16, 1.05, 5.75)
	_lamp = SpotLight3D.new()
	_lamp.spot_range = 62.0
	_lamp.spot_angle = 13.0
	_lamp.spot_attenuation = 0.5
	_lamp.light_color = Color("e4efff")
	_lamp.light_energy = 9.0
	add_child(_lamp)
	var cone := CylinderMesh.new()
	cone.top_radius = 0.16
	cone.bottom_radius = 5.4
	cone.height = 1.0
	cone.radial_segments = 20
	cone.rings = 0
	cone.cap_top = false
	cone.cap_bottom = false
	var shader := Shader.new()
	shader.code = """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
uniform float strength = 0.1;
varying float along;
void vertex() { along = VERTEX.y + 0.5; }
void fragment() {
    float rim = pow(abs(dot(normalize(NORMAL), normalize(VIEW))), 1.5);
    ALBEDO = vec3(0.72, 0.84, 1.0);
    ALPHA = strength * rim * (0.25 + 0.75 * along * along);
}
"""
	var haze := ShaderMaterial.new()
	haze.shader = shader
	_beam = MeshInstance3D.new()
	_beam.mesh = cone
	_beam.material_override = haze
	_beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_beam)


func launch(at: Vector2, seconds: float) -> void:
	pos = at
	velocity = Vector2.ZERO
	fuel = seconds
	active = true
	leaving = false
	sees = false
	aim = at
	_replan = 0.0
	_altitude = _roads.altitude(at) + HEIGHT + 25.0
	visible = true


func retire() -> void:
	active = false
	leaving = false
	sees = false
	visible = false
	pos = Vector2.INF


## goal: where to hover. watch: what to light up; tracks slowly enough to be dodged.
func step(dt: float, goal: Vector2, watch: Vector2) -> void:
	if not active:
		return
	fuel -= dt
	if fuel <= 0.0:
		leaving = true
	# Follow the avenues: towers are taller than the flight level.
	_replan -= dt
	if _replan <= 0.0:
		_replan = 0.5
		_route = _roads.route(pos, goal)
	var heading := goal
	if pos.distance_squared_to(goal) > 50.0 * 50.0:
		for i in range(1, _route.size()):
			if pos.distance_squared_to(_route[i]) > 20.0 * 20.0:
				heading = _route[i]
				break
	var gap := heading - pos
	var desired := gap.limit_length(TOP) if gap.length() > TOP else gap * 0.95
	velocity = velocity.move_toward(desired, THRUST * dt)
	pos = _roads.confine(pos + velocity * dt)
	aim = aim.move_toward(watch, maxf(20.0, aim.distance_to(watch) * 3.2) * dt)
	var floor_height: float = _roads.altitude(pos)
	_altitude = lerpf(_altitude, floor_height + HEIGHT + (30.0 if leaving else 0.0), 1.0 - exp(-0.7 * dt))
	var look := aim - pos
	if look.length() > 6.0:
		_yaw = rotate_toward(_yaw, atan2(-look.x, -look.y), 1.6 * dt)


func spots(target: Vector2) -> bool:
	return active and not leaving and pos.distance_squared_to(target) < REACH * REACH


func show_state(clock: float, night: float) -> void:
	if not active:
		return
	position = Vector3(pos.x, _altitude + sin(clock * 0.9) * 0.4, pos.y)
	var fwd := Vector2(-sin(_yaw), -cos(_yaw))
	var side := Vector2(-fwd.y, fwd.x)
	_hull.rotation = Vector3(clampf(-velocity.dot(fwd) * 0.006, -0.3, 0.3), _yaw, clampf(-velocity.dot(side) * 0.007, -0.3, 0.3))
	_rotor.rotation.y = clock * 31.0
	_tail.rotation.x = clock * 43.0
	var frame := int(clock * 9.0) % 6
	_finish.set_shader_parameter("vehicle_state", Vector4(0, 1, 1.0 if frame == 0 else (-1.0 if frame == 3 else 0.0), 0))
	var lit := not leaving
	_lamp.visible = lit
	_beam.visible = lit
	if not lit:
		return
	var nose := Vector3(fwd.x, 0, fwd.y) * 1.25 + Vector3.DOWN * 1.1
	var spot := Vector3(aim.x, _roads.altitude(aim), aim.y) - position
	var ray := spot - nose
	var length := maxf(1.0, ray.length())
	var up := -ray / length
	var right := up.cross(Vector3.FORWARD if absf(up.z) < 0.9 else Vector3.RIGHT).normalized()
	_lamp.position = nose
	_lamp.basis = Basis(right, right.cross(-up), up).orthonormalized()
	_lamp.light_energy = lerpf(4.0, 90.0, night) # asphalt is dark, as for headlights
	_beam.transform = Transform3D(Basis(right, up * length, right.cross(up)), nose + ray * 0.5)
	_beam.material_override.set_shader_parameter("strength", lerpf(0.05, 0.16, night))
