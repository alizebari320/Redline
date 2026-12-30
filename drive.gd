extends Node3D
## The player's car: places vehicles/vehicle_sim.gd in the scene and exposes its
## state. World X/Z in metres. Local -Z is forward, so positive yaw steers left.

const Glide = preload("res://vehicles/glide.gd")
const Catalog = preload("res://vehicles/catalog.gd")
const Sim = preload("res://vehicles/vehicle_sim.gd")
const BODY_ARM = Sim.BODY_ARM
const CONTACT_WIDTH = Sim.CONTACT_WIDTH

var sim := Sim.new()
var car_id := 0

var pos: Vector2:
	get: return sim.pos
	set(v): sim.pos = v
var yaw: float:
	get: return sim.yaw
	set(v): sim.yaw = v
var velocity: Vector2:
	get: return sim.velocity
	set(v): sim.velocity = v
var speed: float:
	get: return sim.speed
	set(v): sim.speed = v
var gear: int:
	get: return sim.gear
var rpm: float:
	get: return sim.rpm
var nitro: float:
	get: return sim.nitro
	set(v): sim.nitro = v
var drift: float:
	get: return sim.drift
	set(v): sim.drift = v
var damage: float:
	get: return sim.damage
	set(v): sim.damage = v
var steer_angle: float:
	get: return sim.steer_angle
var spin: float:
	get: return sim.spin
var boosting: bool:
	get: return sim.boosting
var braking: bool:
	get: return sim.braking

var _roads
var _before := Transform3D.IDENTITY
var _tick := -1


## Showroom figures. Acceleration and grip are measured, see vehicles/performance.gd.
static func specs(id: int) -> Dictionary:
	return load("res://vehicles/performance.gd").rating(id)


func _ready() -> void:
	Glide.start(self)
	child_entered_tree.connect(func(part: Node): part.physics_interpolation_mode = PHYSICS_INTERPOLATION_MODE_OFF)


func setup(roads, id: int, upgrades: Dictionary) -> void:
	_roads = roads
	car_id = id
	sim.setup(roads, Catalog.spec(id), upgrades)
	teleport(pos, yaw)


func teleport(p: Vector2, heading: float) -> void:
	sim.place(p, heading)
	_update_pose()
	_before = transform
	if is_inside_tree():
		reset_physics_interpolation()


func step(dt: float, controls: Dictionary) -> void:
	sim.advance(dt, controls)
	_update_pose()


func overlap(other: Vector2, heading: Vector2) -> Vector2:
	return sim.overlap(other, heading)


func separate(correction: Vector2, other_velocity: Vector2) -> void:
	sim.separate(correction, other_velocity)
	_update_pose()


func impact(normal: Vector2, strength: float) -> void:
	sim.impact(normal, strength)


func refresh() -> void:
	_update_pose()


func _update_pose() -> void:
	var tick := Engine.get_physics_frames()
	if tick != _tick:
		_tick = tick
		_before = transform
	pose(self, sim, _roads)
	if _before.origin.distance_squared_to(position) > 25.0:
		_before = transform


## Where the car is drawn in this frame, between its last two steps. The engine's own
## get_global_transform_interpolated() still answers with the old place after a jump.
func drawn() -> Transform3D:
	if Engine.get_physics_frames() - _tick > 1:
		return transform # standing still, or paused
	return _before.interpolate_with(transform, Engine.get_physics_interpolation_fraction())


## Stand any car node on the road where its simulation says it is.
static func pose(node: Node3D, car: Sim, roads) -> void:
	var half := car.forward() * (0.5 * car.spec.wheelbase)
	var front: float = car.ground_at(car.pos + half)
	var rear: float = car.ground_at(car.pos - half)
	var ground: float = car.ground_at(car.pos)
	Glide.move(node, Vector3(car.pos.x, maxf(ground, (front + rear) * 0.5), car.pos.y), Vector3(atan2(front - rear, car.spec.wheelbase), car.yaw, 0.0))
