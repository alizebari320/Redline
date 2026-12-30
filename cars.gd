extends RefCounted
## Visual vehicle factory. The local origin is the contact plane at the centre
## of the vehicle, forward is -Z. Meshes are immutable across paints and cars.

const Body = preload("res://car_body.gd")
const Trim = preload("res://car_trim.gd")
const NAMES = ["Kairo S1", "Tempest RS", "Vanta GT", "Mistral X", "Solstice R", "Patrol"]

class Vehicle extends Node3D:
	var finish: ShaderMaterial
	var wheels: Array[Node3D] = []
	var state := Vector4.ZERO
	var police := false
	var shell: MeshInstance3D
	var ride := 0.0 # suspension height, see vehicles/customization.gd

static var _bodies := {}
static var _wheels := {}
static var _cabins := {}
static var _shader: Shader
static var _glass: ShaderMaterial
static var _shadow: PlaneMesh

# The reflections use the view direction in world space. This supplies a
# horizon, sky tint and highlight bands even without an environment probe.
const SURFACE = """
shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
uniform vec4 paint : source_color = vec4(1.0);
uniform vec4 vehicle_state = vec4(0.0);
#include "res://vehicles/bodies/livery.gdshaderinc"

void vertex() {
    livery_at = VERTEX;
    if (UV.x > 9.5) {
        if (vehicle_state.w < 0.5) {
            VERTEX = vec3(0.0, 0.25, 0.0);
        } else {
            VERTEX.z += max(0.0, VERTEX.z - 2.4) * 0.14 * sin(TIME * 58.0);
        }
    }
}

void fragment() {
    vec3 base = livery_zone(COLOR.rgb, UV);
    float finish = UV.x;
    ROUGHNESS = 0.69;
    SPECULAR = 0.32;
    ALBEDO = base;
    if (finish > 0.5 && finish < 3.5) {
        vec3 r = (INV_VIEW_MATRIX * vec4(reflect(-VIEW, NORMAL), 0.0)).xyz;
        float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
        float horizon = 1.0 - smoothstep(0.01, 0.20, abs(r.y - 0.10));
        float sweep = abs(r.y + 0.27*r.x + 0.12*r.z - 0.52);
        float ribbon = 1.0 - smoothstep(0.05, 0.085, sweep);
        vec3 sky = mix(vec3(0.075, 0.11, 0.16), vec3(0.26, 0.44, 0.66), smoothstep(0.1, 0.95, r.y));
        sky += horizon * vec3(0.44, 0.35, 0.30) + ribbon * vec3(0.14, 0.16, 0.20);
        if (finish < 1.5) {
            ALBEDO = livery_coat(paint.rgb, base, UV.y, dot(NORMAL, VIEW)) * 0.96;
            METALLIC = coat.x;
            ROUGHNESS = coat.y;
            EMISSION = ALBEDO * 0.15 + sky * (0.085 + edge * 0.34) * coat.z;
        } else if (finish < 2.5) {
            ALBEDO = base * 0.23;
            METALLIC = 0.38;
            ROUGHNESS = 0.16;
            EMISSION = sky * (0.44 + 0.36*edge) * base;
        } else {
            METALLIC = 0.70;
            ROUGHNESS = 0.28;
            EMISSION = base * (0.15 + sky * 0.44);
        }
    } else if (finish > 3.5) {
        float intensity = 1.0;
        if (finish < 4.5) {
            intensity = 0.96 + 0.98*vehicle_state.x + 0.14*vehicle_state.y;
        } else if (finish < 5.5) {
            intensity = 0.20 + 1.9*vehicle_state.x;
        } else if (finish < 6.5) {
            intensity = 0.50 + 1.25*vehicle_state.y;
        } else if (finish < 8.5) {
            float side = finish < 7.5 ? 1.0 : -1.0;
            intensity = 0.16 + 2.4 * max(side*vehicle_state.z, 0.0);
        } else if (finish > 9.5) {
            intensity = 1.75;
        }
        ROUGHNESS = 0.32;
        ALBEDO = base * 0.11;
        EMISSION = base * intensity;
    }
}
"""

static func _material(paint: Color) -> ShaderMaterial:
	if _shader == null:
		_shader = Shader.new()
		_shader.code = SURFACE
	var result = ShaderMaterial.new()
	result.shader = _shader
	result.set_shader_parameter("paint", paint)
	return result

static func _glazing() -> ShaderMaterial:
	if _glass == null:
		var shader = Shader.new()
		shader.code = """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_back;
uniform vec4 film : source_color = vec4(1.0, 1.0, 1.0, 0.0); // window tint and its density
void fragment() {
    vec3 r = (INV_VIEW_MATRIX * vec4(reflect(-VIEW, NORMAL), 0.0)).xyz;
    float fresnel = pow(1.0 - clamp(dot(VIEW, NORMAL),0.0,1.0), 3.0);
    float horizon = 1.0 - smoothstep(0.02,0.24,abs(r.y-0.12));
    float band = 1.0 - smoothstep(0.05,0.084,abs(r.y+0.31*r.x+0.12*r.z-0.56));
    vec3 sky = mix(vec3(0.12,0.15,0.22),vec3(0.27,0.42,0.61),smoothstep(0.06,0.91,r.y));
    sky += vec3(0.47,0.43,0.41)*horizon + vec3(0.13,0.16,0.22)*band;
    ALBEDO = sky * COLOR.rgb * film.rgb * (0.60 + 0.52*fresnel) * (1.0 - 0.45*film.a);
    ALPHA = mix(0.77 + 0.20*fresnel, 1.0, film.a);
}
"""
		_glass = ShaderMaterial.new()
		_glass.shader = shader
	return _glass

static func _part(parent: Node3D, label: String, geometry: Mesh, finish: Material) -> MeshInstance3D:
	var part = MeshInstance3D.new()
	part.name = label
	part.mesh = geometry
	part.material_override = finish
	parent.add_child(part)
	return part

static func _contact(car: Vehicle, width: float, length: float) -> void:
	if _shadow == null:
		_shadow = PlaneMesh.new()
		var shader = Shader.new()
		shader.code = """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, shadows_disabled;
void fragment() {
    vec2 d = abs(UV - 0.5) * 2.0;
    float fade = length(max(d - vec2(0.56, 0.68), vec2(0.0)) * vec2(2.28, 3.13));
    ALBEDO = vec3(0.008, 0.012, 0.021);
    ALPHA = 0.67 * (1.0 - smoothstep(0.0, 1.0, fade));
}
"""
		var mat = ShaderMaterial.new()
		mat.shader = shader
		_shadow.material = mat
	var shadow = _part(car, "Contact", _shadow, _shadow.material)
	shadow.position.y = 0.018
	shadow.scale = Vector3(width*1.33, 1.0, length*1.10)
	shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

## Body of a catalog vehicle. Model 5 is the patrol car, so ids and models differ.
static func model(id: int) -> int:
	var list: Array = load("res://vehicles/catalog.gd").DATA
	return list[clampi(id, 0, list.size() - 1)].model


static func build(id: int, paint: Color, wheel: int = 0, wing: bool = false, detail: bool = true, bare: bool = false) -> Node3D:
	if id > 5: return load("res://vehicles/bodies/factory.gd").build(id - 6, paint, wheel, wing, detail, bare)
	id = clampi(id, 0, 5)
	wheel = posmod(wheel, 4)
	var car = Vehicle.new()
	car.name = NAMES[id]
	car.police = id == 5
	car.finish = _material(Color("142037") if car.police else paint)
	var shape = Body.new(id, detail)
	var key = Vector3i(id, int(wing) + 2 * int(bare), int(detail))
	shape.bare = bare
	if not _bodies.has(key):
		_bodies[key] = shape.construct(wing)
	var body = _part(car, "Coachwork", _bodies[key], null)
	body.set_surface_override_material(0, car.finish)
	car.shell = body
	if detail:
		body.set_surface_override_material(1, _glazing())
		_contact(car, shape.width, shape.length)
		if not _wheels.has(wheel):
			_wheels[wheel] = Trim.new().wheel(wheel)
		for axle in [shape.front, shape.rear]:
			for side in [-1.0, 1.0]:
				var rim = _part(car, "Wheel%d" % car.wheels.size(), _wheels[wheel], car.finish)
				rim.position = Vector3(side*(shape.width-0.143), shape.radius, axle)
				rim.rotation.y = PI if side < 0.0 else 0.0
				rim.scale = Vector3(1.0, shape.radius, shape.radius)
				car.wheels.append(rim)
	return car

## Lean the coachwork on its springs while the wheels stay on the road.
static func suspend(car: Node3D, pitch: float, roll: float, heave: float) -> void:
	var rig = car as Vehicle
	if rig and rig.shell:
		rig.shell.transform = Transform3D(Basis.from_euler(Vector3(pitch, 0.0, roll)), Vector3(0.0, heave + rig.ride, 0.0))

static func animate(car: Node3D, spin: float, steer: float, braking: bool, headlights: bool, siren: float, boost: bool) -> void:
	var rig = car as Vehicle
	if rig == null:
		return
	var flash = 0.0
	if rig.police and siren >= 0.0:
		var frame = int(siren * 14.0) % 8
		flash = (1.0 if frame < 4 else -1.0) if frame % 2 == 0 else 0.0
	var lamps = Vector4(float(braking), float(headlights), flash, float(boost))
	if lamps != rig.state:
		rig.state = lamps
		rig.finish.set_shader_parameter("vehicle_state", lamps)
	for i in rig.wheels.size():
		var left = i % 2 == 0
		var turn = steer if i < 2 else 0.0
		rig.wheels[i].rotation = Vector3(spin if left else -spin, turn + (PI if left else 0.0), 0.0)

## Add as a direct Camera3D child at identity. At 75 degrees vertical FOV,
## the top of the steering wheel sits about 76% down the image.
static func cockpit(id: int) -> Node3D:
	if id > 5: return load("res://vehicles/bodies/factory.gd").cockpit(id - 6)
	id = maxi(0, id)
	var root = Node3D.new()
	root.name = "Cockpit"
	if not _cabins.has(id):
		_cabins[id] = Trim.new().cockpit(id)
	var dash = _part(root, "Instruments", _cabins[id], _material(Color.WHITE))
	dash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return root
