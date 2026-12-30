extends "res://missions/roam_mode.gd"
## Highway traffic challenge: thread through traffic at speed. Close passes
## build a combo, contact breaks it. Faster passes score more on any street.

const FAST := 95.0 # km/h needed for a pass to count
const CLOSE := 4.6 # metres between centres, side to side
const REACH := 5.0

var _points := 0.0
var _combo := 0.0
var _quiet := 0.0
var _flash := ""
var _flash_until := 0.0
var _limit := 75.0
var _passed := {} # traffic index -> clock until it may score again
var _dense := 0.0


func cancel() -> void:
	super()
	_points = 0.0
	_combo = 0.0
	_quiet = 0.0
	_flash = ""
	_flash_until = 0.0
	_passed.clear()
	_dense = 0.0


func _begin() -> void:
	_limit = options.get("limit", 75.0)
	_stand(options.get("from", Vector2(-480, 380)))


func _drive(dt: float) -> void:
	_dense -= dt
	if _dense <= 0.0:
		# The challenge needs cars even when the player prefers empty streets.
		_dense = 2.0
		game.traffic.set_density(options.get("density", 1.0))
	if _new_damage() > 0.0:
		if _combo > 0.0:
			_say("COMBO LOST")
		_combo = 0.0
		_points = maxf(0.0, _points - 150.0)
	_quiet += dt
	if _quiet > 5.0:
		_combo = 0.0
	var speed: float = _player.speed
	if speed > FAST:
		_points += (speed - FAST) * 0.22 * dt * (1.0 + _combo * 0.1)
	var forward: Vector2 = Vector2.UP.rotated(-_player.yaw)
	var cars: PackedVector2Array = game.traffic.traffic_positions
	for i in cars.size():
		var gap: Vector2 = cars[i] - _player.pos
		if gap.length_squared() > 64.0 or speed < FAST or _passed.get(i, 0.0) > clock:
			continue
		var side := absf(gap.cross(forward))
		if absf(gap.dot(forward)) < REACH and side < CLOSE and side > 1.6:
			_passed[i] = clock + 3.0
			_combo = minf(_combo + 1.0, 15.0)
			_quiet = 0.0
			var gain := (120.0 + (speed - FAST) * 1.4) * (1.0 + _combo * 0.15) * (1.35 if side < 2.7 else 1.0)
			_points += gain
			_say("%s   +%d" % ["RAZOR CLOSE" if side < 2.7 else "CLOSE PASS", roundi(gain)])
			game.effects.cue("tick")
	info = "PASS TRAFFIC CLOSELY ABOVE %d KM/H" % int(FAST)
	if clock >= _limit:
		clock = _limit
		judge(_points, "%d PTS   /   %d KNOCKS" % [roundi(_points), _hits])
	elif _points >= medals[0]:
		judge(_points, "%d PTS   /   %.1f s LEFT" % [roundi(_points), _limit - clock])


func _say(text: String) -> void:
	_flash = text
	_flash_until = clock + 1.5


func hud(state: Dictionary) -> void:
	state.big = {"label": "SCORE", "text": str(roundi(_points)), "note": "x%.1f" % (1.0 + _combo * 0.15) if _combo > 0.0 else ""}
	state.timer = {"label": "TIME LEFT", "value": maxf(0.0, _limit - clock), "warn": _limit - clock < 10.0}
	state.medals = medals
	state.medal_unit = "score"
	state.medal_value = _points
	if clock < _flash_until:
		state.split = _flash
		state.split_good = _flash != "COMBO LOST"
