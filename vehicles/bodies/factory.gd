extends RefCounted
## Builds the catalog cars that use vehicles/bodies/. Same result as cars.gd:
## a Vehicle node with shared meshes, animated wheels and its own paint.

const Cars = preload("res://cars.gd")
const Designs = preload("res://vehicles/bodies/designs.gd")
const Fleet = preload("res://vehicles/bodies/fleet.gd")
const Trim = preload("res://car_trim.gd")

static var _bodies := {}
static var _wheels := {}


static func build(index: int, paint: Color, wheel: int, wing: bool, detail: bool) -> Node3D:
	index = clampi(index, 0, Designs.DATA.size() - 1)
	var design: Dictionary = Designs.DATA[index]
	var car := Cars.Vehicle.new()
	car.name = design.id
	car.finish = Cars._material(paint)
	var key := Vector3i(index, int(wing), int(detail))
	if not _bodies.has(key): _bodies[key] = Fleet.new(index, detail).construct(wing)
	var body := Cars._part(car, "Coachwork", _bodies[key], null)
	body.set_surface_override_material(0, car.finish)
	car.shell = body
	if not detail: return car
	if body.mesh.get_surface_count() > 1: body.set_surface_override_material(1, Cars._glazing())
	var size: Array = design.size
	Cars._contact(car, size[1], size[0])
	wheel = posmod(wheel, 4)
	if not _wheels.has(wheel): _wheels[wheel] = Trim.new().wheel(wheel)
	for axle: float in [size[2], size[3]]:
		for side in [-1.0, 1.0]:
			var rim := Cars._part(car, "Wheel%d" % car.wheels.size(), _wheels[wheel], car.finish)
			rim.position = Vector3(side * (size[1] - 0.143), size[4], axle)
			rim.rotation.y = PI if side < 0.0 else 0.0
			rim.scale = Vector3(1.0, size[4], size[4])
			car.wheels.append(rim)
	return car
