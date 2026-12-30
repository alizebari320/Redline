extends "res://missions/roam_mode.gd"
## Precision parking: three marked bays, scored for position, angle and time.
## Cones guard each bay and every one knocked over costs points.

const SETTLE := 0.9
const BAY := Vector2(3.1, 6.2)

var _stage := 0
var _stages: Array = [] # [center, forward, title, size]
var _points := 0.0
var _stage_clock := 0.0
var _cones := 0
var _still := 0.0
var _offset := INF
var _angle := INF
var _limit := 0.0
var _flash := ""
var _flash_until := 0.0


func cancel() -> void:
	super()
	_stage = 0
	_stages = []
	_points = 0.0
	_stage_clock = 0.0
	_cones = 0
	_still = 0.0
	_offset = INF
	_angle = INF
	_flash = ""
	_flash_until = 0.0


func _begin() -> void:
	_limit = options.get("limit", 40.0)
	_stand(options.get("from", Vector2(-160, 80)))
	var center: Vector2 = _roads.closest(_player.pos)
	var kinds: Array = options.get("bays", ["forward", "parallel", "reverse"])
	for i in kinds.size():
		if i > 0:
			center = _somewhere(center, 90.0, 300.0)
		else:
			center = _roads.closest(center + Vector2.UP.rotated(-_player.yaw) * 45.0)
		var forward: Vector2 = _roads.recovery_direction(center, Vector2.UP)
		var right := Vector2(-forward.y, forward.x)
		match kinds[i]:
			"parallel": _stages.append([center + right * 11.0, forward, "PARALLEL PARK AT THE KERB", Vector2(3.0, 7.0)])
			"reverse": _stages.append([center + right * 9.4, -right, "REVERSE IN, NOSE TO THE STREET", BAY])
			_: _stages.append([center + right * 9.4, right, "PARK NOSE FIRST", BAY])
	_set_stage()
	_drive(0.0)


func _set_stage() -> void:
	var bay: Array = _stages[_stage]
	target = bay[0]
	_guide_time = 0.0
	_stage_clock = 0.0
	_still = 0.0
	_props.bay(bay[0], bay[1], bay[3], "gold")
	var forward: Vector2 = bay[1]
	var right := Vector2(-forward.y, forward.x)
	var half: Vector2 = bay[3] * 0.5
	var cones := PackedVector2Array()
	for side: float in [-1.0, 1.0]:
		for row: float in [-0.8, 0.0, 0.8] if bay[2].begins_with("PARALLEL") == false else [-1.15, 1.15]:
			var x := side * (half.x + 0.45) if absf(row) <= 1.0 else side * half.x * 0.6
			cones.append(bay[0] + right * x + forward * row * half.y)
	_props.place_cones(cones)


func _drive(dt: float) -> void:
	_stage_clock += dt
	var bay: Array = _stages[_stage]
	var heading := Vector2.UP.rotated(-_player.yaw)
	var gap: Vector2 = _player.pos - bay[0]
	_offset = gap.length()
	# The painted arrow shows which way round the car belongs.
	_angle = absf(rad_to_deg(bay[1].angle_to(heading)))
	var half: Vector2 = Vector2(_player.sim.spec.half_width, _player.sim.spec.half_length)
	var fallen: int = _props.hit_cones(_player.pos, heading, half)
	if fallen > 0:
		_cones += fallen
		_points = maxf(0.0, _points - 60.0 * fallen)
		game.effects.cue("bump")
		_note("CONE   -%d" % (60 * fallen))
	var room: Vector2 = (bay[3] * 0.5) - half
	var right := Vector2(-bay[1].y, bay[1].x)
	var inside := absf(gap.dot(right)) < room.x + 0.35 and absf(gap.dot(bay[1])) < room.y + 0.55 and _angle < 14.0
	_props.tint_bay("green" if inside else "gold")
	info = "%s   /   %s" % [bay[2], "HOLD STILL" if inside else "BAY %d OF %d" % [_stage + 1, _stages.size()]]
	_still = _still + dt if inside and _player.speed < 1.5 else 0.0
	if _still >= SETTLE:
		var gain := 500.0 * clampf(1.0 - _offset / 1.4, 0.0, 1.0) + 300.0 * clampf(1.0 - _angle / 14.0, 0.0, 1.0)
		gain += 200.0 * clampf(1.0 - _stage_clock / _limit, 0.0, 1.0)
		_points += gain
		game.effects.cue("tick")
		_note("%s   +%d" % ["PERFECT" if gain > 820.0 else "PARKED", roundi(gain)])
		_stage += 1
		if _stage >= _stages.size():
			judge(_points, "%d PTS   /   %d CONES DOWN" % [roundi(_points), _cones])
		else:
			_set_stage()
	elif _stage_clock > _limit:
		finish(false, "TOO SLOW   /   %d OF %d BAYS" % [_stage, _stages.size()])


func _note(text: String) -> void:
	_flash = text
	_flash_until = clock + 1.8


func hud(state: Dictionary) -> void:
	state.timer = {"label": "TIME LEFT", "value": maxf(0.0, _limit - _stage_clock), "warn": _limit - _stage_clock < 8.0}
	state.big = {"label": "SCORE", "text": str(roundi(_points))}
	if _offset < 12.0:
		state.meters = [{"label": "POSITION", "value": clampf(1.0 - _offset / 3.0, 0.0, 1.0), "tint": "ice"},
			{"label": "ANGLE", "value": clampf(1.0 - _angle / 45.0, 0.0, 1.0), "tint": "gold"}]
	state.medals = medals
	state.medal_unit = "score"
	state.medal_value = _points
	if _still > 0.0:
		state.hold = clampf(_still / SETTLE, 0.0, 1.0)
	if clock < _flash_until:
		state.split = _flash
		state.split_good = not _flash.begins_with("CONE")
