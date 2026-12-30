extends "res://missions/course_mode.gd"
## Races decided by position: circuit, elimination, downhill, endurance and duel.

const BREAK_AWAY := 180.0
const PIT_FROM := 45.0
const PIT_TO := 105.0
const Props = preload("res://missions/props.gd")

var _props
var _interval := 0.0
var _until := 0.0
var _pitted := false
var _hold := 0.0
var _dry := 0.0
var _own_fuel := -1.0
## True while the race, not the driver's own car, provides what is in the tank.
var supplies_fuel: bool:
	get: return _own_fuel >= 0.0


func setup(owner) -> void:
	super(owner)
	_props = Props.new()
	add_child(_props)
	_props.setup(_roads)


func cancel() -> void:
	super()
	_interval = 0.0
	_until = 0.0
	_pitted = false
	_hold = 0.0
	_dry = 0.0
	if _own_fuel >= 0.0: # give the driver's own tank back
		_player.sim.fuel = _own_fuel
	_own_fuel = -1.0
	if _props:
		_props.clear()


func finish(success: bool, text: String, payout: int = 0) -> void:
	super(success, text, payout)
	_props.clear()


func _begin() -> void:
	if mode == "elimination":
		laps = 30
	_set_course(Routes.build(_roads, options.route), int(options.get("laps", 30 if mode == "elimination" else 1)))
	options.unit = "place"
	if mode == "duel" and options.get("rivals", []).is_empty():
		var names: Array = Drivers.REGULARS
		options.rivals = [names[game.profile.wins % names.size()]]
	if mode == "elimination":
		_interval = options.get("interval", 20.0)
		_until = _interval + 8.0
	if mode == "endurance":
		var pit: float = (PIT_FROM + PIT_TO) * 0.5
		_props.bay(course.at(pit) + course.right(pit) * 10.5, course.forward(pit), Vector2(6.0, PIT_TO - PIT_FROM), "ice")


func _prepared() -> void:
	if mode == "endurance":
		# A light tank makes one stop worthwhile. Restored when the next mode sets up the car.
		_own_fuel = _player.sim.fuel
		_player.sim.fuel_on = true
		_player.sim.fuel = options.get("fuel", 0.45)
	if not racers.is_empty():
		say(racers[0].id, "start")
	_drive(0.0)


func _drive(dt: float) -> void:
	match mode:
		"elimination":
			_until -= dt
			info = "LAST CAR OUT IN %d s" % ceili(maxf(0.0, _until))
			if _until <= 0.0:
				_eliminate()
				return
		"duel":
			var gap := travel - racers[0].travel
			info = "%s %d m   /   BREAK AWAY AT %d m" % ["AHEAD BY" if gap >= 0 else "BEHIND BY", absi(roundi(gap)), int(BREAK_AWAY)]
			if travel > 250.0 and absf(gap) > BREAK_AWAY:
				say(racers[0].id, "lose" if gap > 0 else "win")
				_place(1 if gap > 0 else 2, "BROKE AWAY AFTER %.1f s" % clock if gap > 0 else "LEFT BEHIND")
				return
		"endurance":
			_pit(dt)
			if finished:
				return
		_:
			info = _direction()
	if not racers.is_empty() and clock > 6.0:
		var near := _nearest_rival()
		if near:
			say(near.id, "behind" if travel > near.travel else "ahead")
	if options.has("limit") and clock > options.limit:
		_place(rank, "TIME UP")
		medal = 0
		won = false
		reward = 0


func _nearest_rival() -> Racer:
	for racer in racers:
		if not racer.out and absf(racer.travel - travel) < 14.0:
			return racer
	return null


func _direction() -> String:
	if _next == gate_total() - 1:
		return "FINAL GATE   /   FINISH AHEAD"
	var side: int = _gates[_next % _gates.size()][1]
	return "GATE %d/%d   %s" % [_next + 1, gate_total(), "RIGHT" if side > 0 else ("LEFT" if side < 0 else "AHEAD")]


func _eliminate() -> void:
	_until = _interval
	if rank == total:
		var place := total
		if rank == 1:
			_place(1, "LAST CAR RUNNING")
		else:
			_place(place, "ELIMINATED WITH %d CARS LEFT" % total)
		return
	var last: Racer
	for racer in racers:
		if not racer.out and (last == null or racer.travel < last.travel):
			last = racer
	last.out = true
	last.car.visible = false
	rivals[racers.find(last)] = Vector2(1e6, 1e6)
	_sims.erase(last.ai.sim)
	game.effects.cue("tick")
	chatter = {"who": "Race control", "text": "%s is out." % last.name}
	_rank()
	if total == 1:
		_place(1, "LAST CAR RUNNING")


func _pit(dt: float) -> void:
	var sim = _player.sim
	var s := fposmod(travel, course.length)
	var lateral: float = (_player.pos - course.at(travel)).dot(course.right(travel))
	var inside := s > PIT_FROM - 3.0 and s < PIT_TO + 3.0 and lateral > 6.0
	var low: bool = sim.fuel < 0.12
	if inside and _player.speed < 30.0:
		sim.fuel = minf(1.0, sim.fuel + dt * 0.12)
		_hold += dt
		if _hold > 1.5 and not _pitted:
			_pitted = true
			sim.repair()
		info = "PIT STOP   FUEL %d%%   /   DRIVE ON WHEN READY" % roundi(sim.fuel * 100.0)
	else:
		_hold = 0.0
		_pitted = false
		info = "FUEL LOW   /   STOP IN THE BLUE PIT BOX" if low else "LAP %d/%d   /   FUEL %d%%" % [current_lap(), laps, roundi(sim.fuel * 100.0)]
	_dry = _dry + dt if sim.fuel <= 0.0 and _player.speed < 4.0 else 0.0
	if _dry > 12.0:
		_place(total, "OUT OF FUEL")


func _recovered() -> void:
	# A tow brings a splash of fuel, and costs time.
	if mode == "endurance" and _player.sim.fuel < 0.05:
		_player.sim.fuel = 0.08
		clock += 8.0
		game.toast("Towed   /   +8 s")


func _racer_finished(racer: Racer) -> void:
	if racer.id == racers[0].id:
		say(racer.id, "win")


func _completed() -> void:
	if rank == 1 and not racers.is_empty():
		say(racers[0].id, "lose")
	_place(rank, "%.2f s" % clock)


func _place(place: int, detail: String) -> void:
	var field := racers.size() + 1
	finish(place == 1, "%d / %d   /   %s" % [place, field, detail], options.payout)
	rank = place
	total = field
	medal = maxi(0, 4 - place) if field > 2 else (3 if place == 1 else 0)
	score = clock if place == 1 and mode != "elimination" and mode != "duel" else -1.0
	if score > 0.0:
		_keep_splits()
	# The podium pays a share, so a close race is never a wasted evening.
	if field > 2 and place in [2, 3]:
		reward = roundi(options.payout * (0.4 if place == 2 else 0.2) / 10.0) * 10


func hud(state: Dictionary) -> void:
	super(state)
	if mode == "elimination":
		state.timer = {"label": "NEXT OUT", "value": _until, "warn": rank == total}
	if mode == "endurance":
		state.fuel = _player.sim.fuel
