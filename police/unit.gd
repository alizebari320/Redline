extends RefCounted
## One police car: a driver on real tyres, a body and what its crew can see.

const Glide = preload("res://vehicles/glide.gd")
const Driver = preload("res://vehicles/ai_driver.gd")
const Units = preload("res://police/units.gd")
const Models = preload("res://police/models.gd")

enum Job { CRUISE, CHASE, CUT, BOX, SEARCH, BLOCK, LEAVE, WRECK }

var type := ""
var data: Dictionary
var ai := Driver.new()
var model: Node3D
var number := 0 # call sign, also staggers the crews' thinking
var job := Job.CRUISE
var health := 1.0
var sees := false
var lights := false
var goal := Vector2.INF
var look := 0.0 # time to the next glance at the player
var scan := 0.0 # time to the next check of the traffic around
var idle := 0.0 # seconds without progress
var lost := 0.0 # seconds far from the action
var near: Array = [] # vehicles to drive around
var bend := 0
var bump := 0.0
var stagger := 0.0
# The best way found so far while the force looks for somewhere to send it
var tries := 0
var errand := PackedVector2Array()
var fit := -INF

## Plain ground-plane state, as the rest of the game reads it. Speed in m/s.
var pos: Vector2:
	get: return ai.sim.pos
	set(v): ai.sim.pos = v
var velocity: Vector2:
	get: return ai.sim.velocity
var heading: Vector2:
	get: return ai.sim.forward()
	set(v):
		var pace := speed
		ai.sim.yaw = atan2(-v.x, -v.y)
		speed = pace
var speed: float:
	get: return ai.sim.velocity.dot(ai.sim.forward())
	set(v):
		ai.sim.velocity = ai.sim.forward() * v
		ai.sim.speed = absf(v) * 3.6


func _init(kind: String) -> void:
	type = kind
	data = Units.TYPES[kind]
	model = Models.build(kind)
	Glide.start(model)
	model.visible = false


func deploy(roads, at: Vector2, yaw: float, skill: float, engine: int) -> void:
	ai.setup(roads, Units.spec(type), {"engine": engine, "tires": engine}, clampf(skill + data.nerve, 0.0, 1.0))
	ai.nitro = false
	ai.pace = 1.0
	ai.gap = data.gap
	ai.lane = 0.0
	ai.swing = 0.0
	ai.speed_limit = INF
	ai.place(at, yaw)
	health = data.toughness
	sees = false
	lights = false
	goal = Vector2.INF
	look = (number % 5) * 0.05
	scan = (number % 6) * 0.04
	idle = 0.0
	lost = 0.0
	bump = 0.0
	bend = 0
	near.clear()
	job = Job.CRUISE


## Place the body in the world. Units beyond the view distance are not drawn.
func show(roads, eye: Vector2, clock: float, night: float) -> void:
	var sim := ai.sim
	model.visible = sim.pos.distance_squared_to(eye) < 270.0 * 270.0
	if not model.visible:
		return
	var way := sim.forward()
	var height: float = roads.altitude(sim.pos, sim.segment)
	var lean := 0.0
	if height != 0.0:
		lean = atan2(roads.altitude(sim.pos + way * 1.4, sim.segment) - roads.altitude(sim.pos - way * 1.4, sim.segment), 2.8)
	Glide.move(model, Vector3(sim.pos.x, height, sim.pos.y), Vector3(lean + sim.pitch, sim.yaw, sim.roll))
	Models.animate(model, sim.braking, night > 0.35 or lights, clock + number * 0.13 if lights else -1.0)
