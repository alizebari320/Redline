extends Node3D
## Runs every police unit: patrols on their beat, pursuits, search parties,
## closures and the helicopter. Created by traffic.gd and stepped with it, so it
## needs only the roads and the player. Presentation (radio, sirens, HUD,
## records) lives in police/police.gd and listens to "reported".

signal reported(kind: String, detail: Dictionary)

const Units = preload("res://police/units.gd")
const Unit = preload("res://police/unit.gd")
const Streets = preload("res://police/streets.gd")
const Offences = preload("res://police/offences.gd")
const Roadblock = preload("res://police/roadblock.gd")
const Helicopter = preload("res://police/helicopter.gd")
const Hideouts = preload("res://police/hideouts.gd")
const Job = Unit.Job
const START := Vector2(-476.5, 265.0)
const LOSE_CONTACT := 1.6 # seconds without any crew seeing the player before the search begins
const FAR := 270.0 # beyond this nothing is drawn, so units may appear in plain view
const COVERED_SIGHT := 15.0
const ERRANDS := 8 # destinations compared for a unit that has nowhere to go

var heat := 0
var busted := false
var escaped := false
var escape_progress := 0.0
var capture_progress: float:
	get: return clampf(_pinned / (4.0 - heat * 0.2), 0.0, 1.0)
var state := "idle" # idle, chase, search, cooldown
var units: Array[Unit] = [] # taking part in the pursuit
var patrols: Array[Unit] = [] # on their beat
var bodies: Array[Unit] = [] # everything with wheels, for avoidance and contact
var positions := PackedVector2Array()
var kinds := PackedInt32Array() # index into Units.ORDER, same order as positions
var search_center := Vector2.INF
var search_radius := 0.0
var player_seen := false
var hidden := false
var last_known := Vector2.INF
var pursuit_time := 0.0
var helicopter := Helicopter.new()
var blocks: Array[Roadblock] = []
var hideouts := Hideouts.new()
var offences := Offences.new()
var streets: Streets
var random := RandomNumberGenerator.new()
# Set by the owner or by police/police.gd.
var enforcement := true
var strictness := 2
var wet := 0.0
var murk := 0.0 # rain and fog, 0..1: how much of the view is lost

var _traffic
var _roads
var _player
var _leaving: Array[Unit] = []
var _errands: Array[Unit] = [] # waiting for somewhere to go
var _pool := {}
var _serial := 0 # call signs of this drive
var _clock := 0.0
var _night := 0.0
var _unseen := 0.0
var _way := Vector2.UP
var _pace := 0.0
var _believed := Vector2.INF
var _pinned := 0.0
var _pressure := 0.0
var _reply := 0.0
var _think := 0.0
var _block_wait := 0.0
var _air_wait := 0.0
var _beat_wait := 0.0
var _grace := 0.0 # after a ticket or an arrest nobody looks for trouble
var _alert := 0.0 # after an escape the next offence is taken seriously
var _asked := false # heat 1: told to pull over
var _fleeing := 0.0
var _halted := 0.0
var _shredded := 0.0
var _last_player := Vector2.INF
var _last_sweep := 0.0
var _searched := {}


func setup(traffic, roads, player) -> void:
	_traffic = traffic
	_roads = roads
	_player = player
	streets = Streets.new(roads)
	random.seed = 90210
	add_child(hideouts)
	hideouts.setup(roads, START)
	add_child(helicopter)
	helicopter.setup(roads)
	for i in 2:
		var block := Roadblock.new()
		add_child(block)
		block.setup()
		blocks.append(block)


# --- Life cycle -------------------------------------------------------------

## Everything back to the station at once. For new drives, not for the open road.
func reset() -> void:
	for unit in bodies:
		_retire(unit)
	bodies.clear()
	units.clear()
	patrols.clear()
	_leaving.clear()
	_errands.clear()
	helicopter.retire()
	for block in blocks:
		block.remove()
	_calm()
	offences.clear()
	escaped = false
	busted = false
	_grace = 0.0
	_alert = 0.0
	_beat_wait = 4.0
	_serial = 0
	_last_player = _player.pos
	_publish()


## End a pursuit. After an escape the units drive off instead of vanishing.
func clear() -> void:
	if not escaped:
		reset()
		return
	escaped = false
	_stand_down()
	_alert = 22.0
	state = "cooldown"
	_publish()


func set_enforcement(on: bool) -> void:
	enforcement = on
	if not on:
		reset()


func _calm() -> void:
	heat = 0
	state = "idle"
	escape_progress = 0.0
	pursuit_time = 0.0
	search_center = Vector2.INF
	search_radius = 0.0
	player_seen = false
	hidden = false
	last_known = Vector2.INF
	_believed = Vector2.INF
	_pinned = 0.0
	_pressure = 0.0
	_unseen = 0.0
	_fleeing = 0.0
	_halted = 0.0
	_asked = false
	_shredded = 0.0
	_think = 0.0
	_last_sweep = 0.0
	_searched.clear()


func _stand_down() -> void:
	for unit in units:
		unit.lights = false
		unit.sees = false
		if unit.job != Job.WRECK:
			unit.job = Job.LEAVE
			_send_off(unit)
		_leaving.append(unit)
	units.clear()
	helicopter.leaving = true
	for block in blocks:
		if block.active:
			block.remove()
	_calm()


## Start at once with units at the scene. For events and scripted starts.
func start(level: int) -> void:
	reset()
	if not enforcement:
		return
	_open(level)
	var crew: Array = Units.HEAT[heat].units
	for i in mini(2, crew.size()):
		var back := streets.ahead(_player.pos, -_forward(), 53.0 + 37.0 * i, 0, _player.sim.segment)
		var toward: Vector2 = -back[1]
		var at: Vector2 = streets.lane_at(back[0], toward)
		for attempt in 4:
			if _room(at, 7.0):
				break
			at = _roads.confine(at - toward * 9.0)
		_join(_deploy(crew[i], at, toward))
	for i in range(2, crew.size()):
		_reinforce()
	_sighted(_player.pos)
	_publish()


func _open(level: int) -> void:
	_calm()
	heat = clampi(level, 1, 5)
	busted = false
	escaped = false
	state = "chase"
	_reply = Units.HEAT[heat].reply
	_block_wait = 6.0
	_air_wait = Units.HEAT[heat].air[0] if not Units.HEAT[heat].air.is_empty() else INF
	_asked = heat == 1
	_way = _forward()
	reported.emit("start", {"heat": heat, "offence": offences.latest})


## A pursuit that grows out of an offence. Witnesses take part; others are on their way.
func _respond(level: int) -> void:
	_open(level)
	var seen_by := false
	for unit in patrols.duplicate():
		if unit.sees or unit.pos.distance_squared_to(_player.pos) < 90.0 * 90.0:
			patrols.erase(unit)
			_join(unit)
			unit.ai.lane = 0.0
			seen_by = true
	_sighted(_player.pos)
	if not seen_by:
		_reinforce()
	_reply = 2.5
	offences.clear()


# --- Fixed step -------------------------------------------------------------

func step(dt: float, night: float) -> void:
	_clock += dt
	_night = night
	if _last_player.distance_squared_to(_player.pos) > 60.0 * 60.0:
		_last_player = _player.pos # moved by the game, not by driving
	if enforcement and not busted and not escaped:
		if heat > 0:
			_pursuit(dt)
		else:
			_routine(dt)
	if not _errands.is_empty():
		_find_errand()
	if not busted:
		_drive(dt)
		_contacts()
	_last_player = _player.pos
	_publish()


func _forward() -> Vector2:
	return Vector2.UP.rotated(-_player.yaw)


## Nobody is wanted: patrols cruise and keep their eyes open.
func _routine(dt: float) -> void:
	_grace = maxf(0.0, _grace - dt)
	_alert = maxf(0.0, _alert - dt)
	state = "cooldown" if _alert > 0.0 else "idle"
	var rules: Dictionary = Units.STRICTNESS[strictness]
	player_seen = false
	for unit in patrols:
		unit.look -= dt
		if unit.look <= 0.0:
			unit.look = 0.2
			unit.sees = _can_see(unit)
		player_seen = player_seen or unit.sees
	_beat(dt, rules.patrols)
	if _grace > 0.0:
		offences.clear()
	elif offences.step(dt, _player, _roads, streets, _traffic.signal_axis(), player_seen, rules.rate, rules.public):
		_respond(2 if _alert > 0.0 or offences.severe else 1)


func _beat(dt: float, wanted: int) -> void:
	for i in range(patrols.size() - 1, -1, -1):
		var unit := patrols[i]
		var gap := unit.pos.distance_squared_to(_player.pos)
		if unit.job == Job.WRECK or gap > 430.0 * 430.0 or (patrols.size() > wanted and _unnoticed(unit.pos)):
			if _unnoticed(unit.pos):
				patrols.remove_at(i)
				_dismiss(unit)
		elif unit.ai.finished or unit.idle > 6.0:
			unit.idle = 0.0
			_send_off(unit)
	_beat_wait -= dt
	if _beat_wait > 0.0 or patrols.size() >= wanted:
		return
	_beat_wait = 3.0
	var at := _arrival(150.0, 320.0)
	if not at.is_finite():
		return
	var way := streets.along(at, _player.pos)
	var unit := _deploy("patrol", at, way)
	unit.job = Job.CRUISE
	_send_off(unit)
	patrols.append(unit)


## Give a unit somewhere to go at an easy pace, starting more or less straight on.
## Searching the map takes long, so each step looks at one destination for one unit.
func _send_off(unit: Unit) -> void:
	if unit not in _errands:
		unit.tries = 0
		unit.errand.clear()
		unit.fit = -INF
		_errands.append(unit)


func _find_errand() -> void:
	var unit := _errands[0]
	if unit.job != Job.CRUISE and unit.job != Job.LEAVE:
		_errands.remove_at(0) # called to something else meanwhile
		return
	var from: Vector2 = unit.pos
	var choices := streets.around(_player.pos if unit.job == Job.CRUISE else from, 90.0, 330.0)
	if not choices.is_empty():
		var path: PackedVector2Array = _roads.route(from, streets.nodes[choices[random.randi_range(0, choices.size() - 1)]], unit.ai.sim.segment)
		if path.size() > 1:
			var fit: float = unit.heading.dot(path[0].direction_to(path[1])) + minf(path.size(), 5) * 0.1
			if fit > unit.fit:
				unit.fit = fit
				unit.errand = path
	unit.tries += 1
	if unit.tries < ERRANDS and unit.fit < 1.2 and not choices.is_empty():
		return
	_errands.remove_at(0)
	if unit.errand.is_empty():
		return
	# Smoothing a long way takes long as well, and the next errand continues it.
	var best := PackedVector2Array([unit.errand[0]])
	var total := 0.0
	for i in range(1, unit.errand.size()):
		if total > 260.0:
			break
		total += best[-1].distance_to(unit.errand[i])
		best.append(unit.errand[i])
	unit.ai.lane = streets.lane_offset(unit.ai.sim.segment)
	unit.ai.pace = 1.0
	unit.ai.speed_limit = 13.0
	unit.ai.follow(best)


# --- Pursuit ----------------------------------------------------------------

func _pursuit(dt: float) -> void:
	var level: Dictionary = Units.HEAT[heat]
	pursuit_time += dt
	_observe(dt)
	if _asked and _pull_over(dt):
		return
	_think -= dt
	if _think <= 0.0:
		_think = 0.25
		_plan(level)
	_close_roads(dt, level)
	_air(dt, level)
	_spikes(dt)
	_reply -= dt
	if _reply <= 0.0:
		_reply = level.reply
		_reinforce()
	_weed()
	# Capture: standing still next to a crew that sees you.
	var nearest := INF
	for unit in units:
		if unit.job != Job.WRECK and unit.job != Job.BLOCK:
			var level_gap := absf(unit.ai.sim._ground - _player.sim._ground)
			# Nobody is arrested through the floor of a car park.
			nearest = minf(nearest, maxf(unit.pos.distance_to(_player.pos), 10.0 if level_gap > 3.5 else 0.0))
	var pinned: bool = nearest < 8.5 and _player.speed < 15.0 and not _asked and not hidden
	_pinned = maxf(0.0, _pinned + dt * (1.0 if pinned else -2.0))
	if capture_progress >= 1.0:
		busted = true
		reported.emit("busted", {"heat": heat, "time": pursuit_time})
		return
	# Escape: out of everyone's sight for long enough. Leaving the search zone or
	# sitting in a covered bay is quicker than circling the block.
	if state == "search":
		var pace := 1.0 if _player.pos.distance_to(search_center) > search_radius else 0.62
		if hidden:
			pace = 1.5
		escape_progress = minf(1.0, escape_progress + dt * pace / level.search)
	elif player_seen:
		escape_progress = maxf(0.0, escape_progress - dt / 3.0)
	if escape_progress >= 1.0:
		escaped = true
		reported.emit("escaped", {"heat": heat, "time": pursuit_time, "hidden": hidden})
		return
	if player_seen and nearest < 85.0:
		_pressure += dt
	if _pressure >= level.escalate and heat < Units.STRICTNESS[strictness].cap:
		_escalate()


func _escalate() -> void:
	_pressure = 0.0
	heat += 1
	_asked = false
	_reply = minf(_reply, 2.0)
	if not Units.HEAT[heat].air.is_empty():
		_air_wait = minf(_air_wait, Units.HEAT[heat].air[0])
	for unit in units:
		unit.ai.skill = clampf(Units.HEAT[heat].skill + unit.data.nerve, 0.0, 1.0)
	reported.emit("heat", {"heat": heat})


## Eyes of every crew, shared by radio.
func _observe(dt: float) -> void:
	hidden = _player.speed < 25.0 and hideouts.covers(_player.pos) and (hidden or not player_seen)
	player_seen = false
	for unit in units:
		unit.look -= dt
		if unit.look <= 0.0:
			unit.look = 0.2
			unit.sees = unit.job != Job.WRECK and _can_see(unit)
		player_seen = player_seen or unit.sees
	if helicopter.active:
		var reach := Helicopter.REACH if state == "chase" else 38.0
		helicopter.sees = not hideouts.covers(_player.pos) and not _roads.in_tunnel(_player.sim.segment) and helicopter.spots(_player.pos) \
			and (state == "chase" or helicopter.aim.distance_to(_player.pos) < reach)
		player_seen = player_seen or helicopter.sees
	if player_seen:
		if state == "search":
			state = "chase"
			reported.emit("found", {"pos": _player.pos})
		_sighted(_player.pos)
		return
	_unseen += dt
	if _unseen < LOSE_CONTACT:
		# Crews assume the car keeps going the way it went.
		return
	if state != "search":
		state = "search"
		_searched.clear()
		search_center = _believed if _believed.is_finite() else last_known
		search_radius = Units.HEAT[heat].radius
		reported.emit("lost", {"pos": last_known})
	search_radius = minf(search_radius + Units.HEAT[heat].spread * dt, Units.HEAT[heat].radius * 1.7)


func _sighted(at: Vector2) -> void:
	_unseen = 0.0
	last_known = at
	_believed = at
	var v: Vector2 = _player.velocity
	_pace = v.length()
	if _pace > 3.0:
		_way = v / _pace
	search_center = Vector2.INF
	search_radius = 0.0


func _can_see(unit: Unit) -> bool:
	var eye := unit.pos
	var gap: Vector2 = _player.pos - eye
	var d := gap.length()
	if absf(unit.ai.sim._ground - _player.sim._ground) > 7.0 and d < 120.0:
		return false # on another level of a crossing
	if d < 9.0:
		return true
	if d > 25.0 and _roads.in_tunnel(unit.ai.sim.segment) != _roads.in_tunnel(_player.sim.segment):
		return false
	var reach: float = unit.data.sight * (1.0 - 0.15 * _night) * (1.0 - 0.35 * murk)
	if hidden:
		reach = COVERED_SIGHT
	elif absf(eye.x) > 500.0 or absf(eye.y) > 500.0:
		reach *= 1.3 # open country
	if unit.job == Job.CRUISE and gap.dot(unit.heading) < 0.0:
		reach *= 0.45 # mirrors
	return d < reach and streets.visible(eye, _player.pos)


## Heat 1 begins as a traffic stop: pull over for a warning or risk a pursuit.
func _pull_over(dt: float) -> bool:
	var closest := INF
	for unit in units:
		closest = minf(closest, unit.pos.distance_to(_player.pos))
	if _player.speed < 6.0 and closest < 26.0:
		_halted += dt
		if _halted > 2.4:
			_stand_down()
			_grace = 14.0
			reported.emit("ticket", {})
			return true
	else:
		_halted = 0.0
		if closest < 60.0 and _player.speed > 45.0:
			_fleeing += dt
		if _fleeing > 7.0 or _unseen > LOSE_CONTACT:
			_asked = false
			reported.emit("fleeing", {"pos": _player.pos})
	return false


## Hand out roles: one follows, some cut off the way ahead, the rest box in.
func _plan(level: Dictionary) -> void:
	if not player_seen and state == "chase":
		_believed = streets.ahead(last_known, _way, _pace * minf(_unseen, LOSE_CONTACT), 0, _player.sim.segment)[0]
	var crews: Array[Unit] = []
	for unit in units:
		if unit.job in [Job.CHASE, Job.CUT, Job.BOX, Job.SEARCH]:
			crews.append(unit)
	if state == "search":
		_plan_search(crews)
		return
	crews.sort_custom(func(a, b): return a.pos.distance_squared_to(_believed) < b.pos.distance_squared_to(_believed))
	var close := 0
	for unit in crews:
		if unit.pos.distance_squared_to(_believed) < 42.0 * 42.0:
			close += 1
	var cuts: int = level.cut
	var boxed := 0
	for i in crews.size():
		var unit := crews[i]
		var d := unit.pos.distance_to(_believed)
		if i > 0 and cuts > 0 and d > 75.0 and _pace > 9.0:
			unit.job = Job.CUT
			# The first waits on the way ahead, the others at the side turnings.
			unit.bend = [0, 1, -1][(level.cut - cuts) % 3]
			unit.goal = streets.ahead(_believed, _way, clampf(_pace * 4.6, 90.0, 260.0), unit.bend, _player.sim.segment)[0]
			cuts -= 1
		elif level.box > 0 and close >= level.box and d < 42.0 and _pace < 46.0 and boxed < 4:
			unit.job = Job.BOX
			unit.bend = boxed
			boxed += 1
		else:
			unit.job = Job.CHASE


## Spread over the junctions of the search zone, nearest unvisited first.
func _plan_search(crews: Array[Unit]) -> void:
	for unit in crews:
		if unit.job == Job.SEARCH and unit.goal.is_finite() and unit.pos.distance_squared_to(unit.goal) > 24.0 * 24.0 and unit.idle < 5.0:
			continue
		unit.job = Job.SEARCH
		unit.idle = 0.0
		var best := -1
		var score := INF
		var options := streets.around(search_center, 0.0, search_radius + 60.0)
		for i in options:
			var p := streets.nodes[i]
			var cost: float = p.distance_to(unit.pos) + float(_searched.get(i, 0)) * 140.0
			for other in crews:
				if other != unit and other.job == Job.SEARCH and other.goal.is_finite():
					cost += maxf(0.0, 130.0 - other.goal.distance_to(p))
			if unit.pos.distance_squared_to(p) < 26.0 * 26.0:
				cost += 400.0
			if cost < score:
				score = cost
				best = i
		if best >= 0:
			unit.goal = streets.nodes[best]
			_searched[best] = int(_searched.get(best, 0)) + 1
		else:
			unit.goal = search_center


# --- Units ------------------------------------------------------------------

## Bring in the next unit the current heat level calls for, out of sight.
func _reinforce() -> void:
	var missing: Array = Units.HEAT[heat].units.duplicate()
	var active := 0
	for unit in units:
		if unit.job != Job.WRECK and unit.job != Job.BLOCK:
			active += 1
			missing.erase(unit.type)
	if missing.is_empty() or active >= Units.HEAT[heat].units.size():
		return
	# During a search help comes to the search zone; dispatch does not know better.
	var at := _arrival(120.0, 300.0, search_center if state == "search" else _player.pos)
	if at.is_finite():
		_join(_deploy(missing[0], at, streets.along(at, _believed if _believed.is_finite() else _player.pos)))


## A junction where a car can appear without the player seeing it happen.
func _arrival(near: float, far: float, center: Vector2 = _player.pos) -> Vector2:
	var options := streets.around(center, near, far)
	var way: Vector2 = _player.velocity.normalized() if _player.speed > 20.0 else Vector2.ZERO
	var places := []
	for attempt in mini(10, options.size()):
		var node := streets.nodes[options[random.randi_range(0, options.size() - 1)]]
		# Ahead of the player rather than behind, and not too far.
		places.append([_player.pos.direction_to(node).dot(way) * 60.0 - node.distance_to(center) * 0.4 + random.randf() * 40.0, node])
	# Looking whether the player would see it is the slow part: begin with the best place.
	places.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	for place: Array in places:
		var p: Vector2 = streets.lane_at(place[1], streets.along(place[1], _player.pos))
		if p.distance_squared_to(START) >= 30.0 * 30.0 and _room(p, 12.0) and _unnoticed(p):
			return p
	return Vector2.INF


func _unnoticed(p: Vector2) -> bool:
	var d: float = p.distance_to(_player.pos)
	return d > FAR or (d > 60.0 and not streets.visible(p, _player.pos))


func _room(p: Vector2, clear: float) -> bool:
	if p.distance_squared_to(_player.pos) < 30.0 * 30.0:
		return false
	for unit in bodies:
		if unit.pos.distance_squared_to(p) < clear * clear:
			return false
	for car in _traffic.civilians():
		if car.pos.distance_squared_to(p) < clear * clear:
			return false
	return true


func _deploy(type: String, at: Vector2, way: Vector2) -> Unit:
	var spare: Array = _pool.get(type, [])
	var unit: Unit
	if spare.is_empty():
		unit = Unit.new(type)
		add_child(unit.model)
	else:
		unit = spare.pop_back()
	_serial += 1
	unit.number = _serial
	var level: Dictionary = Units.HEAT[maxi(1, heat)]
	unit.deploy(_roads, at, atan2(-way.x, -way.y), level.skill, level.engine)
	bodies.append(unit)
	unit.show(_roads, _player.pos, _clock, _night)
	unit.model.reset_physics_interpolation()
	return unit


func _join(unit: Unit) -> void:
	unit.job = Job.CHASE
	unit.lights = true
	unit.idle = 0.0
	unit.ai.speed_limit = INF
	unit.ai.skill = clampf(Units.HEAT[heat].skill + unit.data.nerve, 0.0, 1.0)
	unit.ai.chase(_player.pos, _player.velocity)
	units.append(unit)


func _dismiss(unit: Unit) -> void:
	bodies.erase(unit)
	_retire(unit)


func _retire(unit: Unit) -> void:
	_errands.erase(unit)
	unit.model.visible = false
	unit.lights = false
	if not _pool.has(unit.type):
		_pool[unit.type] = []
	_pool[unit.type].append(unit)


## Units that fell out of the pursuit go home once nobody is looking.
func _weed() -> void:
	for i in range(units.size() - 1, -1, -1):
		var unit := units[i]
		var d: float = unit.pos.distance_to(_player.pos)
		var gone := false
		match unit.job:
			Job.BLOCK: continue
			Job.WRECK: gone = unit.idle > 6.0 and d > 70.0
			_: gone = (d > 340.0 and (state == "chase" or unit.pos.distance_to(search_center) > 340.0)) or (unit.idle > 9.0 and d > 60.0) or (unit.lost > 6.0 and state == "chase")
		if gone and _unnoticed(unit.pos):
			units.remove_at(i)
			_dismiss(unit)


func _drive(dt: float) -> void:
	for unit in bodies:
		unit.bump = maxf(0.0, unit.bump - dt)
		unit.stagger = maxf(0.0, unit.stagger - dt)
		var sim := unit.ai.sim
		if unit.job == Job.WRECK or unit.job == Job.BLOCK:
			unit.idle += dt
			if sim.velocity.length_squared() > 0.01:
				sim.advance(dt, {"handbrake": true, "wet": wet})
			continue
		unit.scan -= dt
		if unit.scan <= 0.0:
			unit.scan = 0.25
			_look_around(unit)
		unit.ai.wet = wet
		match unit.job:
			Job.CRUISE: _wait_at_signal(unit)
			Job.LEAVE: pass
			_: _steer(unit, dt)
		unit.ai.step(dt, unit.near)
		if sim.velocity.length_squared() < 2.0 and unit.ai.speed_limit > 3.0:
			unit.idle += dt
		else:
			unit.idle = maxf(0.0, unit.idle - dt * 3.0)
	for i in range(_leaving.size() - 1, -1, -1):
		var unit := _leaving[i]
		var d: float = unit.pos.distance_to(_player.pos)
		if d > FAR or (d > 70.0 and _unnoticed(unit.pos)):
			_leaving.remove_at(i)
			_dismiss(unit)
		elif unit.job == Job.LEAVE and (unit.ai.finished or unit.idle > 6.0):
			unit.idle = 0.0
			_send_off(unit)
	if helicopter.active and helicopter.leaving:
		var away: Vector2 = _player.pos.direction_to(helicopter.pos) * 400.0
		helicopter.step(dt, helicopter.pos + (away if away.length() > 1.0 else Vector2(400, 0)), helicopter.pos)
		if helicopter.pos.distance_squared_to(_player.pos) > 260.0 * 260.0 or helicopter.fuel < -30.0:
			helicopter.retire()


func _look_around(unit: Unit) -> void:
	unit.near.clear()
	for car in _traffic.civilians():
		if car.pos.distance_squared_to(unit.pos) < 70.0 * 70.0 and absf(car.height - unit.ai.sim._ground) < 5.0:
			unit.near.append(car)
	for car in _traffic.parked:
		if car.pos.distance_squared_to(unit.pos) < 70.0 * 70.0 and absf(car.height - unit.ai.sim._ground) < 5.0:
			unit.near.append(car)
	for other in bodies:
		if other != unit and other.pos.distance_squared_to(unit.pos) < 45.0 * 45.0:
			unit.near.append(other)
	if unit.job == Job.CRUISE or unit.job == Job.LEAVE:
		unit.near.append(_player)
		unit.ai.lane = streets.lane_offset(unit.ai.sim.segment)


## Routine patrols obey the traffic lights.
func _wait_at_signal(unit: Unit) -> void:
	var limit := 13.0
	var axis := 1 if absf(unit.heading.x) > absf(unit.heading.y) else 0
	if _traffic.signal_axis() != axis:
		for i in streets.signals:
			var gap := streets.nodes[i] - unit.pos
			if gap.length_squared() < 60.0 * 60.0 and gap.normalized().dot(unit.heading) > 0.93:
				var room := gap.length() - 25.0
				if room > -2.0:
					limit = minf(limit, sqrt(maxf(0.0, room) * 9.0))
	unit.ai.speed_limit = limit


func _steer(unit: Unit, dt: float) -> void:
	var ai := unit.ai
	var level: Dictionary = Units.HEAT[heat]
	var target := _believed
	var motion: Vector2 = _player.velocity if player_seen else Vector2.ZERO
	var d := unit.pos.distance_to(target)
	unit.lost = unit.lost + dt if d > 230.0 else 0.0
	ai.speed_limit = INF
	# A small, bounded catch-up; every unit still obeys its own tyres and engine.
	ai.pace = 0.80 + 0.03 * heat + 0.05 * smoothstep(60.0, 180.0, d)
	ai.gap = unit.data.gap
	match unit.job:
		Job.SEARCH:
			ai.speed_limit = 17.0 + heat * 1.6
			target = unit.goal
			motion = Vector2.ZERO
		Job.CUT:
			target = unit.goal
			motion = Vector2.ZERO
			var left := unit.pos.distance_to(target)
			ai.speed_limit = maxf(5.0, left * 0.55) if left < 60.0 else INF
		Job.BOX:
			var side := Vector2(-_way.y, _way.x)
			match unit.bend:
				0: target += -_way * 5.6
				1: target += side * 2.9 + _way * 1.0
				2: target += -side * 2.9 + _way * 1.0
				3: target += _way * 6.4
			ai.gap = 0.0
		Job.CHASE:
			if _asked:
				ai.gap = 13.0
			elif heat < 4 and _pace > 9.0:
				# Below the top levels crews keep pressure on without ramming.
				ai.gap = 11.0 - heat
	if unit.job == Job.CHASE or unit.job == Job.BOX:
		var closing := unit.heading.dot(_forward())
		if d < 70.0 and closing < -0.35 and _pace > 8.0:
			# Head-on: slow down and turn in behind instead of ramming.
			ai.speed_limit = 9.0 + 2.0 * level.cut
		elif d < 14.0 and _player.speed < 22.0:
			ai.speed_limit = maxf(0.0, (d - 5.4) * 1.1)
	ai.chase(target, motion)


# --- Closures ---------------------------------------------------------------

func _close_roads(dt: float, level: Dictionary) -> void:
	for block in blocks:
		if block.active:
			_run_block(block, dt)
	if level.block <= 0.0 or state != "chase" or not player_seen or _pace < 17.0:
		return
	_block_wait -= dt
	if _block_wait > 0.0:
		return
	var limit := 2 if heat >= 5 else 1
	for block in blocks:
		if block.active:
			limit -= 1
		elif limit > 0:
			_block_wait = level.block if _set_block(block, level) else 1.5
			return
	_block_wait = 2.0


func _set_block(block: Roadblock, level: Dictionary) -> bool:
	var lead := clampf(_pace * 5.2, 165.0, 270.0) - 24.0
	while lead < 350.0:
		lead += 24.0
		var spot := streets.ahead(_player.pos, _way, lead, 0, _player.sim.segment)
		var at: Vector2 = spot[0]
		var course: Vector2 = spot[1]
		if spot[2] < 34.0 or at.distance_to(_player.pos) < 130.0 or at.distance_squared_to(START) < 60.0 * 60.0 or not _unnoticed(at):
			continue
		# At the top level a closure is either more cars or spikes, never both.
		var spikes: bool = level.spikes and (level.cars < 3 or random.randf() < 0.5)
		var layout := Roadblock.plan(level.cars - int(spikes and level.cars > 2), spikes, random, _roads.half_width(spot[3]))
		var right := Vector2(-course.y, course.x)
		var free := true
		for zone in _traffic.zones:
			free = free and zone.pos.distance_to(at) > 130.0 # never two obstacles in a row
		for lane: float in layout.cars:
			free = free and _room(at + right * lane, 6.5)
		if not free:
			continue
		block.place(at, course, layout, _roads, spot[3])
		for i in layout.cars.size():
			var type := "heavy" if heat >= 4 and i == 0 else "patrol"
			var unit := _deploy(type, at + right * layout.cars[i], right.rotated(random.randf_range(-0.3, 0.3)))
			unit.ai.sim.segment = spot[3]
			unit.job = Job.BLOCK
			unit.lights = true
			units.append(unit)
			block.units.append(unit)
		reported.emit("block", {"pos": at, "spikes": layout.strip != INF})
		return true
	return false


func _run_block(block: Roadblock, dt: float) -> void:
	block.age += dt
	var bitten := block.bite(_last_player, _player.pos)
	if bitten > 0:
		block.spent = true
		_puncture(bitten)
	var beyond: float = (_player.pos - block.center).dot(block.way)
	var d: float = _player.pos.distance_to(block.center)
	if not block.passed and beyond > 4.0 and d < 40.0:
		block.passed = true
		reported.emit("block_passed", {})
		# The crews start their engines and follow.
		_release(block)
	elif (block.passed or block.age > 26.0) and _unnoticed(block.center) and d > 90.0:
		_release(block)
		block.remove()


func _release(block: Roadblock) -> void:
	for unit in block.units:
		if unit.job == Job.BLOCK:
			unit.job = Job.CHASE
			unit.idle = 0.0
	block.units.clear()


## Bits: 1 left wheels, 2 right wheels. What it costs follows the damage setting:
## full damage loses the tyres, arcade damage loses pace for a while, off costs nothing.
func _puncture(sides: int) -> void:
	var sim = _player.sim
	for wheel in 4:
		if sides & (1 if wheel % 2 == 0 else 2):
			sim.puncture(wheel)
	if sim.damage_mode == 1:
		_shredded = 2.4 if sides != 3 else 3.4
	reported.emit("spiked", {"harmless": sim.damage_mode == 0})


func _spikes(dt: float) -> void:
	if _shredded <= 0.0:
		return
	_shredded -= dt
	_player.sim.velocity *= exp(-0.42 * dt)


# --- Air support ------------------------------------------------------------

func _air(dt: float, level: Dictionary) -> void:
	if level.air.is_empty():
		return
	if not helicopter.active:
		_air_wait -= dt
		if _air_wait <= 0.0:
			var from: Vector2 = streets.ahead(_believed, -_way, 250.0)[0]
			if from.distance_to(_player.pos) < 180.0:
				from = _arrival(200.0, 330.0)
			if from.is_finite():
				helicopter.launch(from, level.air[1])
				_air_wait = level.air[2]
				reported.emit("air", {"pos": from})
		return
	if helicopter.leaving:
		return
	if state == "search":
		# Sweep a slow spiral over the search zone.
		_last_sweep += dt
		var reach := minf(search_radius * 0.75, 20.0 + _last_sweep * 5.0)
		var spot := search_center + Vector2.from_angle(_last_sweep * 0.55) * reach
		helicopter.step(dt, spot, _roads.confine(spot + Vector2.from_angle(_last_sweep * 1.7) * 26.0))
	else:
		_last_sweep = 0.0
		helicopter.step(dt, _believed - _way * 13.0, _believed)


# --- Contact ----------------------------------------------------------------

func _contacts() -> void:
	for i in bodies.size():
		var unit := bodies[i]
		var sim := unit.ai.sim
		if sim.pos.distance_squared_to(_player.pos) < 7.0 * 7.0 and absf(sim._ground - _player.sim._ground) < 3.0:
			_hit_player(unit)
		for j in range(i + 1, bodies.size()):
			var other := bodies[j].ai.sim
			if sim.pos.distance_squared_to(other.pos) < 25.0 and absf(sim._ground - other._ground) < 3.0:
				sim.collide(other)
		for car in unit.near:
			if not (car is Unit) and car != _player and car.pos.distance_squared_to(sim.pos) < pow(4.0 + car.arm, 2.0):
				_brush(unit, car)


func _hit_player(unit: Unit) -> void:
	var sim := unit.ai.sim
	var before: Vector2 = _player.pos
	var n: Vector2 = sim.pos.direction_to(before)
	var pushed: float = sim.velocity.dot(n) # how much of the closing speed is ours
	var driven: float = -_player.velocity.dot(n)
	var closing: float = _player.sim.collide(sim)
	if closing > 0.0 or _player.pos != before:
		_player.separate(Vector2.ZERO, Vector2.ZERO) # refreshes the visual car
	if closing < 4.0 or unit.bump > 0.0:
		return
	unit.bump = 0.7
	unit.health -= maxf(0.0, closing - 6.0)
	if driven > pushed and _player.speed > 25.0:
		reported.emit("rammed", {"closing": closing, "type": unit.type})
		if heat > 0:
			_pressure += clampf(closing * 0.5, 2.0, 12.0)
			_asked = false
		elif enforcement and unit.job == Job.CRUISE:
			offences.ram(closing)
	if unit.health <= 0.0 and unit.job != Job.WRECK:
		unit.job = Job.WRECK
		unit.idle = 0.0
		reported.emit("wrecked", {"type": unit.type})


## Police against civilian cars, which ride on their lanes instead of a simulation.
func _brush(unit: Unit, car) -> void:
	var sim := unit.ai.sim
	var separation: Vector2 = sim.overlap(car.pos, car.heading, car.arm)
	if separation.is_zero_approx():
		return
	var normal := separation.normalized()
	var closing: float = (car.heading * car.speed - sim.velocity).dot(normal)
	sim.separate(separation, car.heading * car.speed)
	if closing > 3.0 and car.cooldown <= 0.0:
		car.cooldown = 0.7
		car.stagger = clampf(closing * 0.038, 0.18, 1.3)
		car.speed *= 0.5
		car.slide_target = (-1.0 if car.heading.cross(normal) > 0.0 else 1.0) * minf(2.7, closing * 0.12)


## The player hit a civilian; reported by traffic.gd.
func crash(closing: float, at_fault: bool) -> void:
	if not enforcement or busted or escaped or not at_fault:
		return
	if heat > 0:
		_pressure += 2.0
	elif _grace <= 0.0:
		var rules: Dictionary = Units.STRICTNESS[strictness]
		offences.crash(closing, player_seen, rules.rate, rules.public)


## A speed camera caught the player. It never starts a pursuit alone.
func flashed(kph: float, limit: float) -> void:
	if enforcement and heat == 0 and not busted and not escaped:
		offences.camera(kph, limit, Units.STRICTNESS[strictness].rate)


func _publish() -> void:
	positions.clear()
	kinds.clear()
	for group in [units, patrols]:
		for unit: Unit in group:
			positions.append(unit.pos)
			kinds.append(Units.index_of(unit.type))
	for unit in bodies:
		unit.show(_roads, _player.pos, _clock, _night)
	helicopter.show_state(_clock, _night)
