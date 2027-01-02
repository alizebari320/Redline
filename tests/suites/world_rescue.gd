extends RefCounted
## Ambulances and fire engines on a call, and drivers who make way for a siren.

const Lanes = preload("res://traffic_lanes.gd")
const Bodies = preload("res://world/bodies.gd")
const Rescue = preload("res://world/rescue.gd")
const Plan = preload("res://world/plan.gd")
const DT := 1.0 / 20.0
## As much of a police car as world/rescue.gd looks at.
class Crew:
	var lights := true
	var pos: Vector2
	var heading: Vector2
	var velocity: Vector2
	var ai := {"sim": {"_ground": 0.0}}

var t
var player
var traffic


func run(harness) -> void:
	t = harness
	player = t._player()
	traffic = t._add("traffic")
	traffic._random.seed = 31
	traffic.setup(t.roads, player)
	traffic.set_enforcement(false)
	_pass("a street", func(lane): return lane.kind == Plan.STREET and lane.left < 0 and lane.right < 0 and lane.link >= 0 and lane.length > 260.0)
	_pass("the motorway", func(lane): return lane.kind == Plan.HIGHWAY and lane.inner and lane.length > 260.0)
	_pass("a city avenue", func(lane): return lane.link < 0 and lane.outer and lane.length > 100.0 and lane.destination.y > -400.0)
	_parked()
	_junction()
	_police()
	_fleet()
	_signs()
	traffic.free()
	player.free()


## An empty world with "count" cars out of the way.
func _clear(count: int, near: Vector2, side := Vector2(0.6, 0.8)) -> Array:
	traffic.set_density(0.0)
	player.teleport(t.roads.closest(near), 0.0)
	player.sim.pos = near + side * 150.0 # looking on from afar
	traffic._last_pos = player.pos
	traffic.set_density(count / 32.0)
	var cars: Array = traffic.civilians()
	for car in cars: car.pos = Vector2.INF
	return cars


func _put(car, lane: Lanes.Lane, at: float, kind: int, siren := false) -> void:
	traffic._plan(car, lane)
	traffic._dress(car)
	car.kind = kind
	car.siren = siren
	car.arm = Bodies.SIZE[kind][2]
	car.extra = Bodies.SIZE[kind][0] - 2.25
	car.mood = 1.35 if siren else 0.8
	car.cruise = lane.limit * car.mood
	car.distance = at
	car.pos = lane.path.sample_baked(at)
	car.heading = lane.path.sample_baked(maxf(0.0, at - 1.0)).direction_to(lane.path.sample_baked(at + 1.0))
	car.speed = lane.limit * 0.7
	car.offset = 0.0
	car.shift = 0.0
	car.stagger = 0.0
	car.slide = 0.0
	car.slide_target = 0.0
	car.waited = 0.0


func _pass(place: String, fits: Callable) -> void:
	var lane: Lanes.Lane = traffic._network.lanes.filter(fits)[0]
	for siren: bool in [true, false]:
		var cars := _clear(3, lane.path.sample_baked(100.0), lane.entry.orthogonal())
		_put(cars[0], lane, 5.0, Bodies.AMBULANCE, siren)
		_put(cars[1], lane, 36.0, Bodies.CAR)
		_put(cars[2], lane, 58.0, Bodies.TRUCK)
		cars[0].mood = 1.35 # as fast either way
		var closest := INF
		var aside := 0.0
		var off := -INF
		var passed := false
		var time := 0.0
		while time < 40.0 and not passed:
			traffic.step(DT, 0.0)
			time += DT
			for i in [1, 2]:
				var gap: Vector2 = cars[i].pos - cars[0].pos
				if absf(cars[0].heading.dot(gap)) < cars[0].arm + cars[i].arm + 1.2: closest = minf(closest, absf(cars[0].heading.cross(gap)))
				aside = maxf(aside, absf(cars[i].offset))
				if cars[i].road.link >= 0 and cars[i].distance < cars[i].road.length: off = maxf(off, t.roads.net.clearance(cars[i].pos))
			passed = cars.slice(1).all(func(car): return cars[0].heading.dot(cars[0].pos - car.pos) > 6.0)
			if cars.any(func(car): return not car.pos.is_finite()): break
		if siren:
			t._check(passed and aside > 1.3, "on %s traffic moves %.1f m aside and an ambulance passes in %.0f s" % [place, aside, time])
			t._check(closest > 2.35 and off < -0.7, "without touching (%.1f m between centres) or leaving the road (%.1f)" % [closest, off])
		else:
			t._check(aside < 0.1, "on %s nobody moves for an ambulance without a siren" % place)


## The player's car stands in the way, and nobody is at the wheel.
func _parked() -> void:
	var lane: Lanes.Lane = traffic._network.lanes.filter(func(l): return l.kind == Plan.COUNTRY and l.length > 400.0)[0]
	for kind: int in [Bodies.AMBULANCE, Bodies.FIRE]:
		var cars := _clear(1, lane.path.sample_baked(100.0), lane.entry.orthogonal())
		_put(cars[0], lane, 60.0, kind, true)
		var spot := lane.path.sample_baked(100.0)
		player.sim.pos = spot
		player.position.y = lane.level[16]
		traffic._last_pos = spot
		var time := 0.0
		while cars[0].distance < 125.0 and time < 20.0:
			traffic.step(DT, 0.0)
			time += DT
		t._check(time < 20.0 and player.pos.distance_to(spot) < 0.5, "a siren finds its way round a parked car (%.0f s)" % time)


func _junction() -> void:
	# The signal is red for this lane during the first seconds of the clock.
	var lane: Lanes.Lane = traffic._network.lanes.filter(func(l): return l.link < 0 and l.axis == 1 and l.outer and l.destination.length() < 260.0)[0]
	var cars := _clear(1, lane.destination)
	_put(cars[0], lane, lane.length - 60.0, Bodies.FIRE, true)
	traffic._clock = 0.0
	var time := 0.0
	while cars[0].road == lane and cars[0].distance < lane.length and time < 7.0:
		traffic.step(DT, 0.0)
		time += DT
	t._check(time < 6.6, "a fire engine passes a red light at an empty crossing (%.1f s)" % time)
	_put(cars[0], lane, lane.length - 60.0, Bodies.FIRE, false)
	traffic._clock = 0.0
	for i in 130: traffic.step(DT, 0.0)
	t._check(cars[0].road == lane and cars[0].distance < lane.length, "without its siren it waits like everybody else")
	# Cross traffic has a green light and lets the siren through.
	var other: Lanes.Lane = traffic._network.lanes.filter(func(l): return l.link < 0 and l.axis == 0 and l.outer and l.destination == lane.destination)[0]
	cars = _clear(2, lane.destination)
	_put(cars[0], lane, lane.length - 52.0, Bodies.AMBULANCE, true)
	_put(cars[1], other, other.length - 34.0, Bodies.CAR)
	traffic._clock = 0.0
	var first := ""
	var least := INF
	for i in 20 * 22:
		traffic.step(DT, 0.0)
		least = minf(least, cars[0].pos.distance_to(cars[1].pos))
		for k in 2:
			if first.is_empty() and (cars[k].road.destination != lane.destination or cars[k].distance > cars[k].road.length): first = ["siren", "car"][k]
	t._check(first == "siren" and least > 4.0, "cross traffic waits for a siren (%s first, %.1f m apart)" % [first, least])
	t._check(cars[1].road != other or cars[1].distance > other.length, "and goes on afterwards") # with the next green at the latest


func _police() -> void:
	var lane: Lanes.Lane = traffic._network.lanes.filter(func(l): return l.link < 0 and l.outer and l.length > 100.0 and l.destination.length() < 260.0)[0]
	var cars := _clear(1, lane.path.sample_baked(40.0))
	_put(cars[0], lane, 40.0, Bodies.CAR)
	var unit := Crew.new()
	unit.heading = cars[0].heading
	unit.velocity = unit.heading * 25.0
	unit.pos = cars[0].pos - unit.heading * 40.0
	traffic.rescue.refresh([], [unit])
	t._check(traffic.rescue.duty(cars[0]) == 2, "drivers make way for police with their lights on")
	unit.lights = false
	traffic.rescue.refresh([], [unit])
	t._check(traffic.rescue.duty(cars[0]) == 0, "but not for a quiet patrol")
	unit.lights = true
	unit.pos = cars[0].pos + cars[0].heading * 25.0
	traffic.rescue.refresh([], [unit])
	t._check(traffic.rescue.duty(cars[0]) == 0, "nor once it has passed")


func _fleet() -> void:
	traffic.set_density(0.0)
	player.teleport(Vector2(3.5, 100), 0.0)
	traffic.set_density(1.0)
	var most := 0
	var met := 0
	var calls := 0
	for round in 60:
		traffic.reset()
		var here := 0
		for car in traffic.civilians():
			if car.pos.is_finite() and car.kind >= Bodies.AMBULANCE:
				here += 1
				calls += int(car.siren)
		most = maxi(most, here)
		met += int(here > 0)
	t._check(most == 1 and met > 5 and met < 50, "they are occasional: in %d of 60 streets, never two" % met)
	t._check(calls > 0 and calls < met, "some are on a call (%d), some on the way home" % calls)


func _signs() -> void:
	var lane: Lanes.Lane = traffic._network.lanes.filter(func(l): return l.link < 0 and l.outer and l.length > 100.0 and l.destination.length() < 260.0)[0]
	for steady: bool in [false, true]:
		var cars := _clear(1, lane.path.sample_baked(60.0))
		_put(cars[0], lane, 60.0, Bodies.AMBULANCE, true)
		for i in 5: cars[0].lamps[i].mesh = Bodies.lamp(Bodies.AMBULANCE, i)
		traffic.steady = steady
		var lit := [0, 0]
		var both := 0
		for i in 40:
			traffic.step(DT, 0.0)
			lit[0] += int(cars[0].lamps[3].visible)
			lit[1] += int(cars[0].lamps[4].visible)
			both += int(cars[0].lamps[3].visible and cars[0].lamps[4].visible)
		if steady: t._check(both == 40, "with reduced flashing the beacons are lit and steady")
		else: t._check(lit[0] > 4 and lit[1] > 4 and both == 0 and lit[0] < 25, "the beacons flash in turn %s" % [lit])
		t._check(traffic.rescue._voice.playing, "the siren sounds")
		traffic.rescue._process(0.5)
		t._check(not traffic.rescue._voice.playing, "and stops when the game stops")
	traffic.steady = false
