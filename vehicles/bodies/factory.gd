extends RefCounted
## Builds the catalog cars that use vehicles/bodies/. Same result as cars.gd:
## a Vehicle node with shared meshes, animated wheels and its own paint.

const Cars = preload("res://cars.gd")
const Designs = preload("res://vehicles/bodies/designs.gd")
const Fleet = preload("res://vehicles/bodies/fleet.gd")
const Wheels = preload("res://vehicles/bodies/wheels.gd")
const Cabin = preload("res://vehicles/bodies/cabin.gd")

static var _bodies := {}
static var _wheels := {}
static var _cabins := {}


static func build(index: int, paint: Color, wheel: int, wing: bool, detail: bool, bare: bool = false) -> Node3D:
	index = clampi(index, 0, Designs.DATA.size() - 1)
	var design: Dictionary = Designs.DATA[index]
	var car := Cars.Vehicle.new()
	car.name = design.id
	car.finish = Cars._material(paint)
	# Body fittings read the second colour from the shader; white keeps the modelled one.
	var key := Vector4i(index, int(wing), int(detail), int(bare))
	if not _bodies.has(key): _bodies[key] = Fleet.new(index, detail).construct(wing, bare)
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


## Dashboard for the driver's view; see Cars.cockpit().
static func cockpit(index: int) -> Node3D:
	index = clampi(index, 0, Designs.DATA.size() - 1)
	var root := Node3D.new()
	root.name = "Cockpit"
	if not _cabins.has(index): _cabins[index] = Cabin.new().dashboard(Designs.DATA[index].id)
	var dash := Cars._part(root, "Instruments", _cabins[index], Cars._material(Color.WHITE))
	dash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return root
