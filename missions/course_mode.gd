extends "res://missions/mode.gd"
## Shared machinery for everything driven along a course: ordered gates, laps,
## opponents, positions, recovery, the guide line and medals. Subclasses decide
## what winning means by overriding the hooks at the bottom.

const Glide = preload("res://vehicles/glide.gd")
const Course = preload("res://missions/course.gd")
const Routes = preload("res://missions/routes.gd")
const Drivers = preload("res://missions/drivers.gd")
const Markers = preload("res://event_markers.gd")
const Cars = preload("res://cars.gd")
const Catalog = preload("res://vehicles/catalog.gd")
const AI_DRIVER := "res://vehicles/ai_driver.gd"
## Metres left after the last gate of a point to point course, to brake in.
const RUN_OUT := 60.0
const LEAD := 26.0
const GRID := [-3.5, 10.5, -10.5, 3.5]
const SKILL := [0.15, 0.38, 0.66, 0.92] # by the difficulty setting
const PARTS := ["engine", "tires", "nitro", "brakes", "suspension", "weight", "turbo"]


class Racer:
	var id := ""
	var name := ""
	var ai
	var car: Node3D
	var travel := 0.0
	var finish := INF
	var out := false
	var contact := 0.0
	var pace := 1.0


var course
var laps := 1
var racers: Array[Racer] = []
var travel := 0.0
var finish_line := 0.0

var _player
var _roads
var _markers
var _gates: Array = [] # [distance, side] of one lap
var _next := 0 # counts on through all laps
var _last_pos := Vector2.ZERO
var _guide_time := 0.0
var _lap_began := 0.0
var _lap_times: Array[float] = []
var _split_text := ""
var _split_good := true
var _split_until := 0.0
var _splits: Array = []
var _best_splits: Array = []
var _wrong := 0.0
var _said := {}
var _sims: Array = []
## Amber gates measure something; blue ones only mark the way.
var _amber := false
var _field_pace := 1.0


func setup(owner) -> void:
	super(owner)
	_player = game.player
	_roads = game.roads
	_markers = Markers.new()
	add_child(_markers)
	_markers.setup(_roads)


func cancel() -> void:
	super()
	for racer in racers:
		racer.car.free()
	racers.clear()
	_sims.clear()
	course = null
	_gates = []
	_next = 0
	travel = 0.0
	_guide_time = 0.0
	_lap_began = 0.0
	_lap_times.clear()
	_split_text = ""
	_split_until = 0.0
	_splits = []
	_best_splits = []
	_wrong = 0.0
	_said = {}
	_amber = false
	if _markers:
		_markers.clear()


func finish(success: bool, text: String) -> void:
	super(success, text)
	_markers.clear()


func start(id: String) -> void:
	cancel()
	mode = id
	_take_options(id)
	_begin()
	if course:
		_place_player()
		_field(options.get("rivals", []))
		_best_splits = _records().get("splits:" + record_key(), [])
		_show_gate()
		_guide()
	_prepared()


## Records of all modes share one save section; the course is part of the key.
func record_key() -> String:
	return "%s:%s" % [mode, options.get("route", "")]


func _records() -> Dictionary:
	return game.profile.record("records")


func _set_course(built, count: int, spacing := 230.0) -> void:
	course = built
	laps = maxi(1, count)
	finish_line = course.length if course.loop else course.length - RUN_OUT
	_gates = course.checkpoints(spacing, finish_line, LEAD)


## The whole distance to drive.
func distance_total() -> float:
	return finish_line + (laps - 1) * course.length


func _place_player() -> void:
	travel = 10.0
	var forward: Vector2 = course.forward(travel)
	_player.teleport(course.at(travel) + course.right(travel) * 3.5, atan2(-forward.x, -forward.y))
	_last_pos = _player.pos


## Opponents that suit the player's car, unless the event names them.
func _field(names: Array) -> void:
	if names.is_empty() and int(options.get("field", 0)) > 0:
		names = Drivers.REGULARS.slice(0, int(options.field))
	var difficulty: float = SKILL[clampi(game.profile.settings.get("difficulty", 1), 0, 3)] + options.get("skill", 0.0)
	for i in names.size():
		var person: Dictionary = Drivers.TABLE[names[i]]
		var id: int = Catalog.index_of(person.car)
		var upgrades := {}
		if options.get("matched", true):
			id = _similar_car(i)
			upgrades = _player_parts()
		else:
			for part: String in PARTS:
				upgrades[part] = int(options.get("tuned", 0))
		var racer := Racer.new()
		racer.id = names[i]
		racer.name = person.name
		racer.ai = load(AI_DRIVER).new()
		racer.ai.setup(_roads, Catalog.spec(id), upgrades, clampf(difficulty + person.pace, 0.0, 1.0))
		if options.get("matched", true):
			# A borrowed supercar must not simply drive away on the straights.
			racer.ai.speed_limit = Catalog.DATA[_player.car_id].top / 3.6 * 1.02
			racer.pace = clampf(_class(_player.car_id) / _class(id), 0.90, 1.04)
		racer.car = Cars.build(Cars.model(id), Color(person.paint), i % 4, i % 2 == 0, true)
		Glide.start(racer.car)
		add_child(racer.car)
		var s := travel + 3.5 + 3.0 * (i % 3) + 10.0 * (i / 3)
		var forward: Vector2 = course.forward(s)
		racer.ai.place(course.at(s) + course.right(s) * GRID[i % 4], atan2(-forward.x, -forward.y))
		racer.ai.follow(course.points, course.loop)
		racer.travel = s
		racers.append(racer)
		rivals.append(racer.ai.sim.pos)
		_show(racer, 0.0)
	total = racers.size() + 1
	rank = total
	_field_pace = options.get("field_pace", 1.0)
	_sims = [_player.sim]
	for racer in racers:
		_sims.append(racer.ai.sim)


## Rotate through the three cars closest to the player's stock performance.
func _similar_car(offset: int) -> int:
	var order: Array = range(Catalog.DATA.size())
	var ratings := order.map(_class)
	var mine: float = ratings[_player.car_id]
	order.sort_custom(func(a, b): return absf(ratings[a] - mine) < absf(ratings[b] - mine))
	return order[(offset + 1) % mini(3, order.size())]


## Rough cornering and acceleration index of a stock car. Lap times of the whole fleet follow
## it within 3 %. It uses power: the torque of an electric motor says little about its pace.
func _class(id: int) -> float:
	var spec = Catalog.spec(id)
	return sqrt(spec.tire_grip) * pow(spec.peak_power_kw() / spec.mass, 0.2)


func _player_parts() -> Dictionary:
	var out := {}
	for part: String in PARTS:
		out[part] = game.profile.cars[_player.car_id].get(part, 0)
	return out


func _show(racer: Racer, night: float) -> void:
	var sim = racer.ai.sim
	var half: Vector2 = sim.forward() * 1.3
	var front: float = _roads.altitude(sim.pos + half)
	var rear: float = _roads.altitude(sim.pos - half)
	Glide.move(racer.car, Vector3(sim.pos.x, (front + rear) * 0.5, sim.pos.y), Vector3(atan2(front - rear, 2.6), sim.yaw, 0.0))
	Cars.animate(racer.car, sim.spin, sim.steer_angle, sim.braking, night > 0.28, -1.0, sim.boosting)


func gate_distance(index: int) -> float:
	return index / _gates.size() * course.length + _gates[index % _gates.size()][0]


func gate_total() -> int:
	return _gates.size() * laps


func _show_gate() -> void:
	var s := gate_distance(_next)
	var side: int = _gates[_next % _gates.size()][1]
	target = course.at(s)
	var forward: Vector2 = course.forward(s)
	_markers.gate(target, forward, side, _next == gate_total() - 1, _amber)
	if side != 0:
		_markers.turn_board(course.at(s + LEAD), forward, side)
	_guide_time = 0.0


## Sub-frame fraction of this step at which the player crossed a gate forwards, or INF.
func _crossing(s: float, p: Vector2) -> float:
	var center: Vector2 = course.at(s)
	var forward: Vector2 = course.forward(s)
	var before := (_last_pos - center).dot(forward)
	var after := (p - center).dot(forward)
	if before >= 0.0 or after < 0.0:
		return INF
	var fraction := before / (before - after)
	return fraction if absf((_last_pos.lerp(p, fraction) - center).cross(forward)) <= 15.5 else INF


func step(dt: float, night: float) -> void:
	if mode.is_empty() or finished or dt <= 0.0:
		return
	clock += dt
	var p: Vector2 = _player.pos
	if course == null:
		_drive(dt)
		return
	_step_racers(dt, night)
	var limit := gate_total()
	while _next < limit:
		var s := gate_distance(_next)
		var fraction := _crossing(s, p)
		if fraction == INF:
			break
		travel = s
		_next += 1
		var when := clock - dt * (1.0 - fraction)
		_passed(_next - 1, when)
		if finished:
			return
		if _next == limit:
			clock = when
			travel = distance_total()
			_rank()
			_completed()
			return
		_show_gate()
	travel = course.project(p, gate_distance(_next - 1) if _next > 0 else 0.0, gate_distance(_next))
	_last_pos = p
	_rank()
	_wrong = _wrong + dt if _player.velocity.dot(course.forward(travel)) < -4.0 and _player.gear > 0 else 0.0
	_drive(dt)
	if finished:
		return
	_guide_time -= dt
	if _guide_time <= 0.0:
		_guide()


func _step_racers(dt: float, night: float) -> void:
	for i in racers.size():
		var racer := racers[i]
		if racer.out:
			continue
		var ai = racer.ai
		ai.set("wet", game.climate.wet)
		# A gentle nudge only: a field that follows its own tires, not the player.
		ai.set("pace", racer.pace * _field_pace * clampf(1.0 + (travel - racer.travel) * 0.00012, 0.96, 1.03))
		ai.step(dt, _sims)
		_touch(racer, dt)
		var ahead := racer.travel + 90.0
		racer.travel = course.project(ai.sim.pos, maxf(0.0, racer.travel - 25.0), ahead)
		if racer.finish == INF and racer.travel >= distance_total():
			racer.finish = clock
			_racer_finished(racer)
		rivals[i] = ai.sim.pos
		_show(racer, night)


func _touch(racer: Racer, dt: float) -> void:
	racer.contact = maxf(0.0, racer.contact - dt)
	var sim = racer.ai.sim
	if sim.pos.distance_squared_to(_player.pos) > 49.0:
		return
	if _player.sim.collide(sim) > 1.0 and racer.contact == 0.0:
		racer.contact = 0.5
		game.effects.cue("bump")


func _rank() -> void:
	rank = 1
	total = 1
	for racer in racers:
		if racer.out:
			continue
		total += 1
		if racer.finish < INF or racer.travel > travel:
			rank += 1


## Names in race order with their distance to the player in seconds.
func standings() -> Array:
	var rows: Array = [["YOU", travel, true, 0.0]]
	var pace := maxf(12.0, _player.velocity.length())
	for racer in racers:
		if not racer.out:
			rows.append([racer.name, racer.travel, false, (racer.travel - travel) / pace])
	rows.sort_custom(func(a, b): return a[1] > b[1])
	return rows


## Driver ids from first to last, the player as "you".
func finish_order() -> Array:
	var others := racers.duplicate()
	others.sort_custom(func(a, b): return a.finish < b.finish if a.finish != b.finish else a.travel > b.travel)
	var out: Array = others.map(func(racer): return racer.id)
	out.insert(clampi(rank - 1, 0, out.size()), "you")
	return out


func recover() -> bool:
	if mode.is_empty() or finished or course == null:
		return false
	var s := minf(travel, gate_distance(_next) - 14.0)
	var lap_start: float = floorf(s / course.length) * course.length if course.loop else 0.0
	for corner: Array in course.corners:
		# Off the apex, where the direction changes at once.
		if absf(s - lap_start - corner[0]) < 11.0:
			s = lap_start + corner[0] - 11.0
	s = maxf(3.0, s)
	var place := free_place(course.at(s), course.forward(s))
	if not place.is_finite():
		return false
	var forward: Vector2 = course.forward(s)
	_player.teleport(place, atan2(-forward.x, -forward.y))
	_last_pos = _player.pos
	travel = s
	_wrong = 0.0
	_recovered()
	_guide()
	return true


## An unoccupied lane beside a point on the course, or Vector2.INF.
func free_place(center: Vector2, forward: Vector2) -> Vector2:
	var right := Vector2(-forward.y, forward.x)
	var cars := PackedVector2Array(rivals)
	cars.append_array(game.traffic.traffic_positions)
	cars.append_array(game.traffic.cop_positions)
	for lane: float in [3.5, -3.5, 10.5, -10.5]:
		var point := center + right * lane
		var free := true
		for other in cars:
			free = free and point.distance_squared_to(other) > 36.0
		if free:
			return point
	return Vector2.INF


func _guide() -> void:
	_guide_time = 0.14
	var p: Vector2 = _player.pos
	_markers.update_board(p)
	var lost: bool = p.distance_to(course.at(travel)) > 32.0
	if lost:
		route = _roads.route(p, target)
		_markers.arrows(PackedVector2Array())
		return
	var path := PackedVector2Array([p])
	path.append_array(course.slice(travel, minf(distance_total(), travel + 900.0)))
	route = path
	var arrows := PackedVector2Array()
	var s := ceilf((travel + 5.0) / 18.0) * 18.0
	while s < distance_total() and arrows.size() < 2 * Markers.ARROW_COUNT:
		arrows.append(course.at(s))
		arrows.append(course.forward(s))
		s += 18.0
	_markers.arrows(arrows)


func current_lap() -> int:
	return clampi(_next / maxi(1, _gates.size()) + 1, 1, laps)


func hud(state: Dictionary) -> void:
	if course == null:
		return
	if laps > 1:
		state.lap = current_lap()
		state.laps = laps
	state.gate = _next + 1
	state.gates = gate_total()
	state.wrong_way = _wrong > 1.2
	if clock < _split_until:
		state.split = _split_text
		state.split_good = _split_good
	if racers.size() > 0:
		state.standings = standings()
	if not medals.is_empty():
		state.medals = medals
		state.medal_unit = options.get("unit", "time")
		state.medal_value = _medal_value()


func _medal_value() -> float:
	return clock


## A rival speaks at most once per situation.
func say(id: String, moment: String) -> void:
	var key := id + moment
	if _said.has(key) or not Drivers.TABLE.has(id):
		return
	var line: String = Drivers.TABLE[id].get(moment, "")
	if line.is_empty():
		return
	_said[key] = true
	chatter = {"who": Drivers.TABLE[id].name, "text": line}


## Gate bookkeeping shared by every timed course: splits against the best run.
func _mark_split(index: int, when: float) -> void:
	_splits.append(snappedf(when, 0.01))
	if index < _best_splits.size():
		var delta: float = when - float(_best_splits[index])
		_split_good = delta <= 0.0
		_split_text = "%s%.2f" % ["-" if _split_good else "+", absf(delta)]
		_split_until = clock + 2.4
	if (index + 1) % _gates.size() == 0:
		_lap_times.append(when - _lap_began)
		_lap_began = when


## Remember the gate times of a run that beats the record on this course.
func _keep_splits() -> void:
	var record: Variant = _records().get(record_key())
	if not record is Dictionary or clock < float(record.get("value", INF)):
		_records()["splits:" + record_key()] = _splits.duplicate()


# --- Hooks ------------------------------------------------------------------

## Build the course and set limits and medals from "options".
func _begin() -> void: pass

func _prepared() -> void: pass

## A gate was crossed. "index" counts through all laps.
func _passed(index: int, when: float) -> void:
	_mark_split(index, when)

## Every frame while the event runs.
func _drive(_dt: float) -> void: pass

## The last gate was crossed.
func _completed() -> void: pass

func _recovered() -> void: pass

func _racer_finished(_racer: Racer) -> void: pass
