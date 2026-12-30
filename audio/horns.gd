extends "res://core/module.gd"
## Other drivers use their horn: when they brake hard for the player, and when the
## player stands in their way for a while.

const Lights = preload("res://vehicles/lights.gd")
const PATIENCE := 3.5 # seconds behind a standing player
const PAUSE := 5.0 # least time between two horns anywhere

var honks := 0
var _horn := AudioStreamPlayer3D.new()
var _wait := 0.0
var _rest := 0.0
var _left := 0.0


func setup(owner) -> void:
	super(owner)
	_horn.stream = Lights._horn_sound()
	_horn.bus = "Effects"
	_horn.unit_size = 9.0
	_horn.max_distance = 90.0
	_horn.volume_db = -5.0
	add_child(_horn)


func reset_drive() -> void:
	_wait = 0.0
	_rest = 0.0
	_quiet()


func state_changed(state: String) -> void:
	if state != "drive": _quiet()


func drive_step(dt: float) -> void:
	_rest = maxf(0.0, _rest - dt)
	if _left > 0.0:
		_left -= dt
		if _left <= 0.0: _quiet()
	var angry = _behind()
	_wait = _wait + dt if angry and game.player.speed < 6.0 else 0.0
	if angry == null or _rest > 0.0:
		return
	if _wait > PATIENCE * angry.mood:
		_honk(angry, 0.75)
	elif angry.braking and angry.speed > 7.0 and angry.speed * 3.6 > game.player.speed + 22.0:
		_honk(angry, 0.35)


## The civilian who has the player right in front of the bonnet, if any.
func _behind():
	for car in game.traffic.civilians():
		var gap: Vector2 = game.player.pos - car.pos
		if gap.length_squared() < 15.0 * 15.0 and car.heading.dot(gap) > 0.0 and absf(car.heading.cross(gap)) < 1.7:
			return car
	return null


func _honk(car, seconds: float) -> void:
	honks += 1
	_rest = PAUSE
	_wait = 0.0
	_left = seconds
	_horn.global_position = Vector3(car.pos.x, car.height + 0.8, car.pos.y)
	_horn.pitch_scale = clampf(0.55 + 0.45 * car.mood, 0.8, 1.15)
	_horn.play()


func _quiet() -> void:
	_left = 0.0
	_horn.stop()
