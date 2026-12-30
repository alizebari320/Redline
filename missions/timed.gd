extends "res://missions/course_mode.gd"
## Runs against the clock or a speed gun: checkpoint sprint, speed traps,
## average-speed zone and ghost racing.

const SAMPLE := 0.2 # seconds between ghost samples

var _bank := 0.0
var _limit := 0.0
var _speeds: Array[float] = []
var _zone_clock := -1.0
var _average := 0.0
var _tape := PackedFloat32Array() # x, z, yaw per sample
var _ghost := PackedFloat32Array()
var _ghost_time := 0.0
var _ghost_car: Node3D
var _ghost_paint: StandardMaterial3D
var _ghost_pos := Vector2.INF


func cancel() -> void:
	super()
	_bank = 0.0
	_limit = 0.0
	_speeds.clear()
	_zone_clock = -1.0
	_average = 0.0
	_tape = PackedFloat32Array()
	_ghost = PackedFloat32Array()
	_ghost_time = 0.0
	_ghost_pos = Vector2.INF
	if is_instance_valid(_ghost_car):
		_ghost_car.free()
	_ghost_car = null


func _begin() -> void:
	_set_course(Routes.build(_roads, options.route), int(options.get("laps", 1)))
	medals = options.get("medals", []).duplicate()
	match mode:
		"sprint":
			_bank = options.get("start_time", 9.0)
			var allowance := _bank
			for i in gate_total():
				allowance += _gate_time(i)
			medals = [allowance * 0.74, allowance * 0.86, allowance]
		"speedtrap":
			_amber = true
			_traps()
			_limit = options.get("limit", distance_total() / 20.0)
		"average":
			_amber = true
			_limit = distance_total() / (medals[2] / 3.6 * 0.72)
		"ghost":
			_load_ghost()


func _prepared() -> void:
	if mode == "ghost" and not racers.is_empty():
		_ghost_look(racers[0].car)
	_drive(0.0)


## Seconds a gate adds: its distance at the event's pace, and a corner allowance.
func _gate_time(index: int) -> float:
	var from := gate_distance(index - 1) if index > 0 else 10.0
	var side: int = _gates[index % _gates.size()][1]
	return (gate_distance(index) - from) / options.get("pace", 40.0) + (1.6 if side != 0 else 0.0)


## Traps stand where cars are fastest: late on the longest straights.
func _traps() -> void:
	var ends: Array = []
	var last := 0.0
	for corner: Array in course.corners + [[finish_line + 30.0, 0]]:
		ends.append([corner[0] - last, minf(corner[0] - 45.0, finish_line)])
		last = corner[0]
	ends.sort_custom(func(a, b): return a[0] > b[0])
	ends = ends.slice(0, int(options.get("traps", 5)))
	var stations: Array = ends.map(func(e): return e[1])
	stations.sort()
	_gates = stations.map(func(s): return [s, 0])
	finish_line = stations[-1]


func _passed(index: int, when: float) -> void:
	super(index, when)
	match mode:
		"sprint":
			var extra := _gate_time(index)
			_bank += extra
			game.effects.cue("cash")
			_split_text = "+%.1f s" % extra
			_split_good = true
			_split_until = clock + 1.6
		"speedtrap":
			_speeds.append(_player.speed)
			game.effects.cue("go")
			_split_text = "%d KM/H" % roundi(_player.speed)
			_split_good = _player.speed >= medals[2] / _gates.size()
			_split_until = clock + 2.4
		"average":
			if index == 0:
				_zone_clock = when


func _drive(dt: float) -> void:
	match mode:
		"sprint":
			_bank -= dt
			info = "GATE %d/%d   /   EVERY GATE ADDS TIME" % [_next + 1, gate_total()]
			if _bank <= 0.0:
				_bank = 0.0
				finish(false, "OUT OF TIME   /   %d OF %d GATES" % [_next, gate_total()])
		"speedtrap":
			info = "TRAP %d/%d   /   TOTAL %d KM/H" % [_next + 1, gate_total(), roundi(_sum())]
			if clock > _limit:
				finish(false, "TIME UP   /   %d OF %d TRAPS" % [_next, gate_total()])
		"average":
			var since := clock - _zone_clock if _zone_clock >= 0.0 else 0.0
			_average = (travel - gate_distance(0)) / since * 3.6 if since > 0.5 else 0.0
			info = "HOLD %d KM/H ON AVERAGE" % roundi(medals[2]) if _zone_clock >= 0.0 else "THE ZONE STARTS AT THE FIRST GATE"
			if clock > _limit:
				finish(false, "TOO SLOW   /   THE ZONE CLOSED")
		"ghost":
			info = "BEAT YOUR GHOST   %.2f s" % _ghost_time if _ghost_time > 0.0 else "BEAT %s" % (racers[0].name.to_upper() if not racers.is_empty() else "THE GHOST")
			_run_ghost()
			if int(clock / SAMPLE) * 3 >= _tape.size() and _tape.size() < 30000:
				_tape.append_array(PackedFloat32Array([_player.pos.x, _player.pos.y, _player.yaw]))
			if clock > 60.0 + distance_total() / 14.0:
				finish(false, "TIME UP")


func _sum() -> float:
	var out := 0.0
	for speed in _speeds:
		out += speed
	return out


func _completed() -> void:
	match mode:
		"sprint":
			judge(clock, "%.2f s   /   %.1f s LEFT" % [clock, _bank])
			medal = maxi(1, medal)
			_keep_splits()
		"speedtrap":
			judge(_sum(), "%d KM/H OVER %d TRAPS" % [roundi(_sum()), _speeds.size()])
		"average":
			_average = (gate_distance(gate_total() - 1) - gate_distance(0)) / maxf(0.1, clock - _zone_clock) * 3.6
			judge(_average, "%.1f KM/H AVERAGE" % _average)
		"ghost":
			_judge_ghost()


# --- Ghosts -----------------------------------------------------------------

func _saved_ghosts() -> Dictionary:
	return game.profile.record("ghosts")


func _load_ghost() -> void:
	var saved: Variant = _saved_ghosts().get(record_key())
	# Career events bring their own opponent; free runs chase the saved one.
	if saved is Dictionary and saved.get("data") is String and not options.get("house", false):
		var bytes := Marshalls.base64_to_raw(saved.data)
		if bytes.size() >= 24 and bytes.size() % 12 == 0:
			_ghost = bytes.to_float32_array()
			_ghost_time = float(saved.get("time", 0.0))
			var id := maxi(0, Catalog.index_of(str(saved.get("car", ""))))
			_ghost_car = Cars.build(Cars.model(id), Color("72f7fa"), 0, false, false)
			add_child(_ghost_car)
			_ghost_look(_ghost_car)
			options.rivals = []
			options.field = 0
	if _ghost_time <= 0.0 and options.get("rivals", []).is_empty():
		options.rivals = ["ghost"]


## One flat translucent material reads as a ghost in every renderer.
func _ghost_look(car: Node3D) -> void:
	if _ghost_paint == null:
		_ghost_paint = StandardMaterial3D.new()
		_ghost_paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_ghost_paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_ghost_paint.albedo_color = Color(0.36, 0.9, 1.0, 0.26)
	for mesh: Node in car.find_children("*", "GeometryInstance3D", true, false):
		mesh.material_override = _ghost_paint
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## A ghost never touches anyone.
func _touch(racer: Racer, dt: float) -> void:
	if mode != "ghost":
		super(racer, dt)


func _run_ghost() -> void:
	if _ghost.is_empty():
		return
	var count := _ghost.size() / 3
	var at := minf(clock / SAMPLE, count - 1.001)
	var i := int(at)
	var a := _sample(i)
	var b := _sample(i + 1)
	_ghost_pos = a.cubic_interpolate(b, _sample(i - 1), _sample(i + 2), at - i)
	_ghost_car.position = Vector3(_ghost_pos.x, _roads.altitude(_ghost_pos), _ghost_pos.y)
	_ghost_car.rotation.y = lerp_angle(_ghost[i * 3 + 2], _ghost[mini(i + 1, count - 1) * 3 + 2], at - i)
	rivals = PackedVector2Array([_ghost_pos])


func _sample(i: int) -> Vector2:
	i = clampi(i, 0, _ghost.size() / 3 - 1) * 3
	return Vector2(_ghost[i], _ghost[i + 1])


func _judge_ghost() -> void:
	var mark := _ghost_time
	if mark <= 0.0 and not racers.is_empty():
		var other := racers[0]
		# Still on the road: it would need this much longer.
		mark = other.finish if other.finish < INF else clock + (distance_total() - other.travel) / maxf(15.0, other.ai.sim.velocity.length())
	medals = [mark - 1.0, mark, mark * 1.04]
	judge(clock, "%.2f s   /   GHOST %.2f s" % [clock, mark])
	# Bronze is a good chase, but only beating the ghost counts as a win.
	if medal == 1:
		var share := reward / 2
		finish(false, result_text)
		reward = share
	total = 2
	rank = 1 if won else 2
	var kept: Variant = _saved_ghosts().get(record_key())
	if not kept is Dictionary or clock < float(kept.get("time", INF)):
		_saved_ghosts()[record_key()] = {"time": snappedf(clock, 0.001), "car": Catalog.DATA[_player.car_id].id,
			"data": Marshalls.raw_to_base64(_tape.to_byte_array())}
	_keep_splits()


func hud(state: Dictionary) -> void:
	super(state)
	state.erase("standings")
	match mode:
		"sprint":
			state.timer = {"label": "TIME LEFT", "value": _bank, "warn": _bank < 6.0}
		"speedtrap":
			state.timer = {"label": "TIME LEFT", "value": maxf(0.0, _limit - clock), "warn": _limit - clock < 10.0}
			state.big = {"label": "TRAP TOTAL", "text": "%d KM/H" % roundi(_sum())}
		"average":
			state.big = {"label": "AVERAGE", "text": "%.1f KM/H" % _average if _average > 0.0 else "--"}
	if mode in ["speedtrap", "average"]:
		state.rank = 0
		state.total = 0


func _medal_value() -> float:
	match mode:
		"speedtrap": return _sum()
		"average": return _average
	return clock
