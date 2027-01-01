extends RefCounted
## Builds the catalog cars that use vehicles/bodies/. Same result as cars.gd:
## a Vehicle node with shared meshes, animated wheels and its own paint.

const Cars = preload("res://cars.gd")
const Designs = preload("res://vehicles/bodies/designs.gd")
const Fleet = preload("res://vehicles/bodies/fleet.gd")
const Originals = preload("res://vehicles/bodies/originals.gd")
const PATROL := Color("142037")
const Wheels = preload("res://vehicles/bodies/wheels.gd")

static var _bodies := {}
static var _wheels := {}


## Curves of a model, see designs.gd and originals.gd.
static func curves(model: int) -> Dictionary:
	if Originals.DATA.has(model): return Originals.DATA[model]
	var index: int = model - Designs.FIRST
	return Designs.DATA[index] if index >= 0 and index < Designs.DATA.size() else {}


## The coachwork itself, ready to construct(). Grade 2 is drawn with more facets.
static func shape(model: int, detail: bool, grade := 1) -> Fleet:
	return Originals.new(curves(model), detail, grade) if Originals.DATA.has(model) else Fleet.new(curves(model), detail, grade)


static func build(model: int, paint: Color, wheel: int, wing: bool, detail: bool, bare: bool = false, level := 1) -> Node3D:
	var design := curves(model)
	if design.is_empty(): return build(Designs.FIRST + Designs.DATA.size() - 1, paint, wheel, wing, detail, bare, level)
	if model == 5: paint = PATROL
	var car := Cars.Vehicle.new()
	car.name = design.id
	car.police = model == 5
	car.finish = Cars._material(paint)
	# Body fittings read the second colour from the shader; white keeps the modelled one.
	var grade := (2 if level > 1 else 1) if detail else 0
	var key := Vector4i(model, int(wing), grade, int(bare))
	if not _bodies.has(key): _bodies[key] = shape(model, detail, grade).construct(wing, bare)
	var body := Cars._part(car, "Coachwork", _bodies[key], null)
	body.set_surface_override_material(0, car.finish)
	car.shell = body
	if not detail: return car
	if body.mesh.get_surface_count() > 1: body.set_surface_override_material(1, Cars._glazing())
	var size: Array = design.size
	Cars._contact(car, size[1], size[0])
	wheel = posmod(wheel, 4)
	var style := Vector3i(wheel if wheel > 0 else design.get("wheel", 0), design.get("size_step", 1), design.get("tyre", 0))
	if not _wheels.has(style): _wheels[style] = Wheels.new().wheel(style.x, style.y, style.z)
	for axle: float in [size[2], size[3]]:
		for side in [-1.0, 1.0]:
			var rim := Cars._part(car, "Wheel%d" % car.wheels.size(), _wheels[style], car.finish)
			rim.position = Vector3(side * (size[1] - 0.143), size[4], axle)
			rim.rotation.y = PI if side < 0.0 else 0.0
			rim.scale = Vector3(1.0, size[4], size[4])
			car.wheels.append(rim)
	return car
