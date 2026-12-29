extends Node3D
## The player's car: places vehicles/vehicle_sim.gd in the scene and exposes its
## state. World X/Z in metres. Local -Z is forward, so positive yaw steers left.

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


## Showroom figures. Acceleration and grip are measured, see vehicles/performance.gd.
static func specs(id: int) -> Dictionary:
	return load("res://vehicles/performance.gd").rating(id)


func setup(roads, id: int, upgrades: Dictionary) -> void:
	_roads = roads
	car_id = id
	sim.setup(roads, Catalog.spec(id), upgrades)
	teleport(pos, yaw)


func teleport(p: Vector2, heading: float) -> void:
	sim.place(p, heading)
	_update_pose()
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


func _update_pose() -> void:
	var half := Vector2(-sin(yaw), -cos(yaw)) * (0.5 * sim.spec.wheelbase)
	var front: float = _roads.altitude(pos + half)
	var rear: float = _roads.altitude(pos - half)
	var ground: float = _roads.altitude(pos)
	position = Vector3(pos.x, maxf(ground, (front + rear) * 0.5), pos.y)
	rotation = Vector3(atan2(front - rear, sim.spec.wheelbase), yaw, 0.0)
