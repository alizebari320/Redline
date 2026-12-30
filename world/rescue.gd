extends Node3D
## Everything with a siren: ambulances and fire engines on a call, and police with
## their lights on. Ordinary drivers ask here whether to move aside. traffic.gd
## refreshes the list once per tick and owns the vehicles.

const Bodies = preload("res://world/bodies.gd")
const Plan = preload("res://world/plan.gd")
const HEARD := 65.0 # metres at which drivers react to a siren
const RATE := 16000

class Siren:
	var who
	var pos: Vector2
	var heading: Vector2
	var speed: float
	var height: float

var sirens: Array[Siren] = []
var _pool: Array[Siren] = []
var _voice: AudioStreamPlayer3D
var _quiet := 0.0


func _ready() -> void:
	_voice = AudioStreamPlayer3D.new()
	_voice.bus = "Effects"
	_voice.stream = _synth()
	_voice.volume_db = -7.0
	_voice.unit_size = 12.0
	_voice.max_distance = 230.0
	_voice.attenuation_filter_cutoff_hz = 5000.0
	add_child(_voice)


## The simulation stops with the game, and the siren must stop with it.
func _process(dt: float) -> void:
	_quiet += dt
	if _quiet > 0.25 and _voice.playing:
		_voice.stop()


func refresh(traffic: Array, police: Array) -> void:
	sirens.clear()
	for car in traffic:
		if car.siren and car.pos.is_finite():
			_add(car, car.pos, car.heading, car.speed, car.height)
	for unit in police:
		if unit.lights:
			_add(unit, unit.pos, unit.heading, unit.velocity.length(), unit.ai.sim._ground)


func _add(who, pos: Vector2, heading: Vector2, speed: float, height: float) -> void:
	if sirens.size() == _pool.size():
		_pool.append(Siren.new())
	var siren := _pool[sirens.size()]
	siren.who = who
	siren.pos = pos
	siren.heading = heading
	siren.speed = speed
	siren.height = height
	sirens.append(siren)


## 0: nothing to do. 1: keep to the edge. 2: keep to the edge and slow down.
func duty(car) -> int:
	var result := 0
	for siren in sirens:
		if siren.who == car:
			return 0
		var gap: Vector2 = siren.pos - car.pos
		if gap.length_squared() > HEARD * HEARD or absf(siren.height - car.height) > 3.6 or absf(car.heading.cross(gap)) > 9.0:
			continue
		var along: float = car.heading.dot(gap)
		var same: float = car.heading.dot(siren.heading)
		if same > 0.7 and along < 12.0:
			result = maxi(result, 2 if siren.speed > 3.0 else 1)
		elif same < -0.7 and along > -5.0 and siren.speed > 3.0 and car.road.kind != Plan.HIGHWAY:
			result = maxi(result, 1)
	return result


## Which edge: 1 right, -1 left. On a road with several lanes the fast lane goes
## left and everybody else right, so a gap opens between them.
static func edge(car) -> float:
	return -1.0 if car.road.link >= 0 and car.road.left < 0 and car.road.right >= 0 else 1.0


## Somebody with a siren is about to cross the junction ahead of this car.
func crossing(car, joint: Vector2) -> bool:
	for siren in sirens:
		var gap: Vector2 = joint - siren.pos
		if siren.who == car or siren.speed < 3.0 or gap.length_squared() > 55.0 * 55.0 or absf(siren.height - car.height) > 3.6:
			continue
		if absf(siren.heading.dot(car.heading)) < 0.7 and siren.heading.dot(gap) > 0.8 * gap.length():
			return true
	return false


## An ambulance may pass a red light, but only through an empty junction.
static func blocked(car, traffic: Array, police: Array, player, joint: Vector2) -> bool:
	for other in traffic:
		if other != car and _crosses(car, other.pos, other.velocity, joint) and absf(other.height - car.height) < 3.6:
			return true
	for unit in police:
		if _crosses(car, unit.pos, unit.velocity, joint):
			return true
	return _crosses(car, player.pos, player.velocity, joint)


static func _crosses(car, pos: Vector2, velocity: Vector2, joint: Vector2) -> bool:
	var gap := joint - pos
	var pace := velocity.length()
	if pace < 2.0 or absf(velocity.dot(car.heading)) > 0.7 * pace:
		return false
	return gap.length_squared() < 15.0 * 15.0 or velocity.dot(gap) > 0.0 and gap.length() < 15.0 + pace * 0.9


## The nearest civilian siren gets a voice; police/radio.gd sounds its own.
func sound(eye: Vector2) -> void:
	_quiet = 0.0
	var best := 230.0 * 230.0
	var nearest: Siren = null
	for siren in sirens:
		if siren.who.get("siren") == true and siren.pos.distance_squared_to(eye) < best:
			best = siren.pos.distance_squared_to(eye)
			nearest = siren
	if nearest == null:
		if _voice.playing:
			_voice.stop()
		return
	_voice.position = Vector3(nearest.pos.x, nearest.height + 2.0, nearest.pos.y)
	if not _voice.playing:
		_voice.play()


## Two alternating tones, unlike any police siren. Both hold whole cycles.
static func _synth() -> AudioStreamWAV:
	var count := int(RATE * 1.2)
	var data := PackedByteArray()
	data.resize(count * 2)
	for i in count:
		var u := fposmod(float(i) / RATE, 0.6)
		var f := 435.0 if i * 2 < count else 580.0
		var fade := smoothstep(0.0, 0.015, u) * (1.0 - smoothstep(0.58, 0.6, u))
		var s := (0.36 * sin(TAU * f * u) + 0.2 * sin(TAU * f * 2.0 * u) + 0.1 * sin(TAU * f * 3.0 * u)) * fade
		data.encode_s16(i * 2, int(30000.0 * s))
	var sound_data := AudioStreamWAV.new()
	sound_data.format = AudioStreamWAV.FORMAT_16_BITS
	sound_data.mix_rate = RATE
	sound_data.data = data
	sound_data.loop_end = count
	sound_data.loop_mode = AudioStreamWAV.LOOP_FORWARD
	return sound_data
