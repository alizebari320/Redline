extends RefCounted
## Visual vehicle factory. The local origin is the contact plane at the centre
## of the vehicle, forward is -Z. Meshes are immutable across paints and cars.

const Body = preload("res://car_body.gd")
const Trim = preload("res://car_trim.gd")
const Cockpit = preload("res://vehicles/cockpit.gd")
const Extra = preload("res://vehicles/extra.gd")
const IMPORTED = "res://vehicles/bodies/imported.gd" # loaded late: it uses this file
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
static var _glass: ShaderMaterial
static var _shadow: PlaneMesh

# Shaders live in rendering/. car.gdshader takes "paint", "finish" (rendering/paint.gd),
# "pearl", "dirt" and "vehicle_state".
const SURFACE = preload("res://rendering/car.gdshader")
const GLAZING = preload("res://rendering/glass.gdshader")
const CONTACT = preload("res://rendering/contact.gdshader")

static func _material(paint: Color) -> ShaderMaterial:
	var result = ShaderMaterial.new()
	result.shader = SURFACE
	result.set_shader_parameter("paint", paint)
	return result

static func _glazing() -> ShaderMaterial:
	if _glass == null:
		_glass = ShaderMaterial.new()
		_glass.shader = GLAZING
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
		var mat = ShaderMaterial.new()
		mat.shader = CONTACT
		_shadow.material = mat
	var shadow = _part(car, "Contact", _shadow, _shadow.material)
	shadow.position.y = 0.018
	shadow.scale = Vector3(width*1.33, 1.0, length*1.10)
	shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

## Body of a catalog vehicle. Model 5 is the patrol car, so ids and models differ.
static func model(id: int) -> int:
	var list: Array = load("res://vehicles/catalog.gd").DATA
	return list[clampi(id, 0, list.size() - 1)].model


static func build(id: int, paint: Color, wheel: int = 0, wing: bool = false, detail: bool = true, bare: bool = false, level := 1) -> Node3D:
	if Extra.MODELS.has(id):
		var path := "%s-%d.scn" % [Extra.MODELS[id], clampi(level, 0, 3) if detail else 0]
		return _from_scene(path, paint)
	if load(IMPORTED).has(id): return load(IMPORTED).build(id, paint, wheel, wing, detail, bare, level)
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
		var mesh := trim_wheel(wheel)
		for axle in [shape.front, shape.rear]:
			for side in [-1.0, 1.0]:
				var rim = _part(car, "Wheel%d" % car.wheels.size(), mesh, car.finish)
				rim.position = Vector3(side*(shape.width-0.143), shape.radius, axle)
				rim.rotation.y = PI if side < 0.0 else 0.0
				rim.scale = Vector3(1.0, shape.radius, shape.radius)
				car.wheels.append(rim)
	return car


## One of the four original wheels.
static func trim_wheel(index: int) -> Mesh:
	index = posmod(index, 4)
	if not _wheels.has(index): _wheels[index] = Trim.new().wheel(index)
	return _wheels[index]


## Only the selected model is loaded. Packed meshes are shared, paint is local.
static func _from_scene(path: String, paint: Color) -> Vehicle:
	var source: Node3D = load(path).instantiate()
	var car := Vehicle.new()
	car.name = source.name
	car.finish = _material(paint)
	for part: MeshInstance3D in source.get_children():
		part.owner = null
		part.reparent(car, false)
		if part.name == &"Coachwork":
			# As on the other cars, the cockpit copies the finish from surface 0.
			part.set_surface_override_material(0, car.finish)
			car.shell = part
		else:
			part.material_override = car.finish
			car.wheels.append(part)
	source.free()
	var size := car.shell.mesh.get_aabb().size
	_contact(car, size.x * 0.5, size.z * 0.5)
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

## The cabin around the driver's eyes, for a catalog entry's "model". Add it to the
## car, not to the camera.
static func cockpit(model: int) -> Node3D:
	var cabin := Cockpit.new()
	cabin.build(model, _material(Color.WHITE))
	return cabin
