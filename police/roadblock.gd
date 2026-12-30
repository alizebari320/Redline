extends Node3D
## One closure: cars across some lanes, sometimes spikes over another, and at
## least one whole lane left open. Placed ahead and out of view, never on the player.

const Models = preload("res://police/models.gd")
const LANES := [-10.5, -3.5, 3.5, 10.5]
const STRIP_AHEAD := 13.0 # the spikes lie before the cars
const FLARES_AHEAD := 42.0
const STRIP_HALF := 3.1

var active := false
var center := Vector2.ZERO
var way := Vector2.UP # travel direction of the player
var age := 0.0
var passed := false
var open: Array[float] = []
var cars: Array[float] = []
var strip := INF # lateral offset of the spikes, INF without
var units: Array = []
var spent := false # the spikes have been used

var _spikes: MeshInstance3D
var _flares: Array[MeshInstance3D] = []


func setup() -> void:
	name = "Roadblock"
	var finish: Material = Models.Cars._material(Color.WHITE)
	_spikes = Models._attach(self, "Spikes", Models._mesh("spikes"), finish)
	for i in 3:
		_flares.append(Models._attach(self, "Flares%d" % i, Models._mesh("flares"), finish))
	remove()


## Choose which lanes to close. Pure, so fairness can be tested for every seed.
static func plan(count: int, spikes: bool, random: RandomNumberGenerator) -> Dictionary:
	var lanes := LANES.duplicate()
	var free: Array[float] = []
	var shut: Array[float] = []
	var closed := mini(count + int(spikes), LANES.size() - 1)
	if closed <= 2:
		# Two neighbouring lanes stay open: a gap that suits any speed.
		var gap := random.randi_range(0, 2)
		free.assign([lanes[gap], lanes[gap + 1]])
		lanes.remove_at(gap + 1)
		lanes.remove_at(gap)
	else:
		var gap := random.randi_range(0, 3)
		free.append(lanes[gap])
		lanes.remove_at(gap)
	var at := INF
	if spikes:
		at = lanes.pop_at(random.randi_range(0, lanes.size() - 1))
	for i in mini(count, lanes.size()):
		shut.append(lanes[i])
	return {"open": free, "cars": shut, "strip": at}


func place(at: Vector2, course: Vector2, layout: Dictionary, roads) -> void:
	active = true
	center = at
	way = course
	age = 0.0
	passed = false
	spent = false
	open.assign(layout.open)
	cars.assign(layout.cars)
	strip = layout.strip
	units.clear()
	visible = true
	var right := Vector2(-way.y, way.x)
	_spikes.visible = strip != INF
	if strip != INF:
		_lay(_spikes, center - way * STRIP_AHEAD + right * strip, roads)
	for i in _flares.size():
		_flares[i].visible = i < cars.size()
		if i < cars.size():
			_lay(_flares[i], center - way * FLARES_AHEAD + right * cars[i], roads)


func _lay(part: Node3D, p: Vector2, roads) -> void:
	var slope: float = roads.altitude(p + way * 2.0) - roads.altitude(p - way * 2.0)
	part.position = Vector3(p.x, roads.altitude(p) + 0.03, p.y)
	part.basis = Basis.from_euler(Vector3(atan2(slope, 4.0), atan2(-way.x, -way.y), 0.0))


func remove() -> void:
	active = false
	visible = false
	units.clear()


## Which side of the car ran over the spikes between two positions:
## bit 1 left wheels, bit 2 right wheels, 0 for a miss.
func bite(before: Vector2, after: Vector2) -> int:
	if not active or spent or strip == INF:
		return 0
	var line := center - way * STRIP_AHEAD
	var a := (before - line).dot(way)
	var b := (after - line).dot(way)
	if a * b > 0.0 or absf(a - b) > 12.0 or is_equal_approx(a, b):
		return 0
	var hit := before.lerp(after, a / (a - b))
	var offset := (hit - line).dot(Vector2(-way.y, way.x)) - strip
	var left := absf(offset - 0.8) < STRIP_HALF
	var right := absf(offset + 0.8) < STRIP_HALF
	if (after - before).dot(way) < 0.0:
		var swap := left
		left = right
		right = swap
	return int(left) + 2 * int(right)
