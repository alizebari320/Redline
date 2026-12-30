extends "res://missions/roam_mode.gd"
## Random open-world challenges: three tasks drawn from a deck, started wherever
## the player last drove. The same seed always deals the same hand.

const DECK := ["reach", "drift", "passes", "hold", "clean", "brake", "climb"]

var _tasks: Array = []
var _index := 0
var _done := 0
var _progress := 0.0
var _goal := 1.0
var _limit := 0.0
var _began := 0.0
var _pause := 0.0
var _flash := ""
var _seen := {}
var _fast := false
var _start_hits := 0


func cancel() -> void:
	super()
	_tasks = []
	_index = 0
	_done = 0
	_progress = 0.0
	_pause = 0.0
	_flash = ""
	_seen.clear()


func _begin() -> void:
	var from: Vector2 = game.profile.saved_pos
	_stand(from if from.is_finite() and not options.has("from") else options.get("from", game.SPAWN))
	var deck := DECK.duplicate()
	for i in int(options.get("tasks", 3)):
		_tasks.append(deck.pop_at(_random.randi_range(0, deck.size() - 1)))
	if options.has("deck"):
		_tasks = options.deck.duplicate()
	medals = [_tasks.size(), _tasks.size() - 1, maxi(1, _tasks.size() - 2)]
	options.unit = "score"
	_deal()


func _deal() -> void:
	_progress = 0.0
	_began = clock
	_seen.clear()
	_fast = false
	_start_hits = _hits
	_go(Vector2.INF, "ice")
	match _tasks[_index]:
		"reach":
			var p := _somewhere(_player.pos, 450.0, 800.0)
			_goal = 1.0
			_limit = route_length(_roads.route(_player.pos, p)) / 21.0 + 6.0
			_go(p, "ice")
		"clean":
			var p := _somewhere(_player.pos, 500.0, 900.0)
			_goal = 1.0
			_limit = route_length(_roads.route(_player.pos, p)) / 15.0 + 8.0
			_go(p, "green")
		"drift":
			_goal = 1200.0
			_limit = 45.0
		"passes":
			_goal = 5.0
			_limit = 50.0
		"hold":
			_goal = 8.0
			_limit = 45.0
		"brake":
			_goal = 1.0
			_limit = 40.0
		"climb":
			_goal = 180.0
			_limit = 40.0
	game.effects.cue("go")


func _describe(task: String) -> String:
	match task:
		"reach": return "REACH THE RING BEFORE THE TIMER"
		"clean": return "REACH THE RING WITHOUT A SCRATCH"
		"drift": return "SCORE %d DRIFT POINTS" % int(_goal)
		"passes": return "PASS %d CARS CLOSELY ABOVE 80 KM/H" % int(_goal)
		"hold": return "STAY ABOVE 130 KM/H FOR %d SECONDS" % int(_goal)
		"brake": return "HIT 140 KM/H, THEN STOP COMPLETELY"
		"climb": return "HIT %d KM/H" % int(_goal)
	return ""


func _drive(dt: float) -> void:
	if _pause > 0.0:
		_pause -= dt
		info = _flash
		if _pause <= 0.0:
			_index += 1
			if _index >= _tasks.size():
				judge(_done, "%d OF %d CHALLENGES" % [_done, _tasks.size()])
			else:
				_deal()
		return
	_new_damage()
	var task: String = _tasks[_index]
	info = "%d/%d   %s" % [_index + 1, _tasks.size(), _describe(task)]
	var speed: float = _player.speed
	match task:
		"reach", "clean":
			if _player.pos.distance_to(target) < 12.0:
				_progress = 1.0
			if task == "clean" and _hits > _start_hits:
				_close(false)
				return
		"drift":
			if speed > 28.0 and _player.drift > 0.12:
				_progress += (speed - 12.0) * (1.5 + 4.5 * _player.drift) * dt
		"passes":
			_dense_traffic(dt)
			var forward := Vector2.UP.rotated(-_player.yaw)
			var cars: PackedVector2Array = game.traffic.traffic_positions
			for i in cars.size():
				var gap: Vector2 = cars[i] - _player.pos
				if speed > 80.0 and gap.length_squared() < 49.0 and absf(gap.cross(forward)) > 1.6 and _seen.get(i, 0.0) < clock:
					_seen[i] = clock + 4.0
					_progress += 1.0
					game.effects.cue("tick")
		"hold":
			_progress = _progress + dt if speed > 130.0 else maxf(0.0, _progress - dt * 0.5)
		"brake":
			_fast = _fast or speed > 140.0
			_progress = 1.0 if _fast and speed < 2.0 else (0.5 if _fast else speed / 280.0)
		"climb":
			_progress = maxf(_progress, speed)
	if _progress >= _goal:
		_close(true)
	elif clock - _began > _limit:
		_close(false)


func _dense_traffic(dt: float) -> void:
	_guide_time -= dt
	if _guide_time <= 0.0:
		_guide_time = 2.0
		game.traffic.set_density(1.0)


func _close(success: bool) -> void:
	_done += int(success)
	_flash = "CHALLENGE COMPLETE" if success else "CHALLENGE FAILED"
	_pause = 2.0
	_go(Vector2.INF, "ice")
	game.effects.cue("cash" if success else "lose")


func hud(state: Dictionary) -> void:
	state.big = {"label": "COMPLETED", "text": "%d / %d" % [_done, _tasks.size()]}
	state.medals = medals
	state.medal_unit = "count"
	state.medal_value = _done
	if _pause > 0.0:
		return
	state.timer = {"label": "TIME LEFT", "value": maxf(0.0, _limit - clock + _began), "warn": _limit - clock + _began < 8.0}
	state.meters = [{"label": "PROGRESS", "value": clampf(_progress / _goal, 0.0, 1.0), "tint": "ice"}]
