extends RefCounted
## One connection to a server. Predicts the local car with the same simulation the
## server runs, corrects itself from snapshots, and smooths everybody else.
##
## Call poll(dt) every fixed step, always. Call drive(controls) after it, while driving.
## The predicted tick runs ahead of the server just far enough for inputs to arrive in
## time, so every driver sees the race start at the same moment whatever their ping.

const P = preload("res://net/protocol.gd")
const Course = preload("res://net/course.gd")
const Sim = preload("res://vehicles/vehicle_sim.gd")

enum { OFF, CONNECTING, JOINING, ONLINE, RECONNECTING }
const RING := 256
const CONNECT_SECONDS := 6.0
const SILENCE_SECONDS := 6.0
const RECONNECT_SECONDS := 50.0
const LEAD := 4.0 # spare ticks an input should arrive early
const CHAT_LINES := 60

signal changed # roster, rules or phase
signal said(name: String, text: String)
signal noticed(text: String)
signal raced(results: Array)
signal closed(reason: String)

class Remote:
	var id := 0
	var ticks := PackedInt32Array()
	var cars: Array[P.Car] = []
	var near := 0.0 # 0 smooth and slightly late, 1 where the car is right now
	# What to draw
	var pos := Vector2.INF
	var yaw := 0.0
	var steer := 0.0
	var roll := 0.0
	var speed := 0.0 # m/s
	var flags := 0
	var now_pos := Vector2.INF
	var velocity := Vector2.ZERO

var state := OFF
var transport
var reason := ""
var server_name := ""
var address := ""
var port := 0
var my_name := ""
var look := {}
var password := ""
var spectator := false
var token := PackedByteArray()
var id := -1

var rules := P.default_rules()
var phase := P.Phase.LOBBY
var go_tick := 0
var phase_end := 0
var auto_start := false
var players: Array[Dictionary] = [] # id, name, flags, ping, points, look
var standings: Array[Dictionary] = [] # id, next, finish, score in current order
var results: Array[Dictionary] = []
var chat: Array[String] = []
var typed: Array[bool] = [] # for each line of the chat: a player wrote it
var course: Course

## The predicted car, or null while watching or in the lobby.
var sim: Sim
var tick := 0
## Correction still to be smoothed out of the drawn position.
var offset := Vector2.ZERO
var offset_yaw := 0.0
var remotes := {} # id: Remote
var rtt := 0.1 # seconds
var stats := {"corrections": 0, "snapshots": 0, "late": 0, "worst": 0.0, "resyncs": 0, "reconnects": 0}

var _roads
var _now := 0.0
var _since := 0.0
var _heard := 0.0
var _lost := 0.0
var _retry := 0.0
var _ping := 0.0
var _hello := 0.0
var _rate := 20
var _snapshot := 0
var _clock := 0.0 # smoothed server tick
var _jitter := 0.0
var _margin := LEAD
var _adjust := 0
var _driven := -1.0
var _dirty := true
var _wet := 0.0
var _controls := {"gas": 0.0, "brake": 0.0, "steer": 0.0, "clutch": 0.0, "handbrake": false, "boost": false, "shift": 0, "response": 1.0, "wet": 0.0}
var _inputs := PackedInt64Array()
var _stamps := PackedInt32Array()
var _pos := PackedVector2Array()
var _velocity := PackedVector2Array()
var _yaw := PackedFloat32Array()
var _nitro := PackedFloat32Array()
var _damage := PackedFloat32Array()
var _gear := PackedInt32Array()
var _proxy: Sim


func _init(roads, net) -> void:
	_roads = roads
	transport = net
	for list in [_inputs, _stamps, _pos, _velocity, _yaw, _nitro, _damage, _gear]:
		list.resize(RING)
	_stamps.fill(-1)


## Returns "" or why the attempt cannot even begin. "key" is the host's owner key.
func open(host: String, host_port: int, player_name: String, car_look: Dictionary, secret: String = "", watch: bool = false, key: PackedByteArray = PackedByteArray()) -> String:
	close()
	address = host.strip_edges()
	port = host_port
	my_name = P.clean(player_name, P.MAX_NAME)
	look = car_look
	password = secret
	spectator = watch
	token = key if key.size() == 16 else PackedByteArray()
	if token.is_empty():
		token.resize(16)
	reason = ""
	chat.clear()
	results.clear()
	return _connect(CONNECTING)


func _connect(next: int) -> String:
	if transport.connect_to(address, port, P.CHANNELS) != OK:
		if next == CONNECTING:
			reason = "Cannot reach %s." % address
			return reason
	state = next
	_since = _now
	return ""


func online() -> bool:
	return state == ONLINE


## Between losing the server and getting back in.
func recovering() -> bool:
	return _lost > 0.0 and state != OFF


func close(say_goodbye: bool = true) -> void:
	transport.close(say_goodbye and state == ONLINE)
	state = OFF
	_lost = 0.0
	id = -1
	players.clear()
	standings.clear()
	_forget_world()


func _forget_world() -> void:
	sim = null
	remotes.clear()
	course = null
	offset = Vector2.ZERO
	offset_yaw = 0.0
	_snapshot = 0
	_dirty = true


func _fail(text: String) -> void:
	close(false)
	reason = text
	closed.emit(text)


# --- Time ---------------------------------------------------------------------

func poll(dt: float) -> void:
	_now += dt
	if state == OFF:
		return
	for event: Array in transport.poll():
		match event[0]:
			0: _greet()
			1: _broken()
			2: _packet(event[1])
		if state == OFF:
			return
	match state:
		CONNECTING, JOINING:
			if _now - _since > CONNECT_SECONDS:
				if _lost > 0.0:
					state = RECONNECTING
					_retry = _now + 1.0
				else:
					_fail("No answer from %s." % address)
		ONLINE:
			if _now - _heard > SILENCE_SECONDS:
				_broken()
			elif _now >= _ping:
				_ping = _now + 1.0
				var w := P.Writer.new(P.PING, 5)
				w.u32(int(_now * 1000.0))
				transport.send(P.STREAM, w.done(), false)
		RECONNECTING:
			if _now - _lost > RECONNECT_SECONDS:
				_fail("The connection was lost.")
			elif _now >= _retry:
				_retry = _now + 3.0
				stats.reconnects += 1
				_connect(CONNECTING)
	_clock += dt / P.TICK
	_smooth(dt)


func _broken() -> void:
	transport.close()
	if state == JOINING and _lost == 0.0:
		_fail("The server closed the connection.")
		return
	if _lost == 0.0:
		_lost = _now
		noticed.emit("Connection lost. Reconnecting...")
	state = RECONNECTING
	_retry = _now + 1.0
	_forget_world()
	changed.emit()


func _greet() -> void:
	state = JOINING
	_since = _now
	_hello = _now
	var w := P.Writer.new(P.HELLO)
	w.u32(P.MAGIC)
	w.u16(P.VERSION)
	w.u32(P.fingerprint(_roads))
	transport.send(P.CONTROL, w.done(), true)


# --- Requests ---------------------------------------------------------------------

func _request(w: P.Writer) -> void:
	transport.send(P.CONTROL, w.done(), true)


func say(text: String) -> void:
	text = P.clean(text, P.MAX_CHAT)
	if text and state == ONLINE:
		var w := P.Writer.new(P.CHAT)
		w.text(text)
		_request(w)


func set_ready(on: bool) -> void: _flag(P.READY, on)
func watch(on: bool) -> void:
	spectator = on
	_flag(P.SPECTATE, on)
func start() -> void: _request(P.Writer.new(P.START, 1))
func stop() -> void: _request(P.Writer.new(P.STOP, 1))
func respawn() -> void: _request(P.Writer.new(P.RESPAWN, 1))


func _flag(type: int, on: bool) -> void:
	var w := P.Writer.new(type, 2)
	w.u8(int(on))
	_request(w)


func change_look(next: Dictionary) -> void:
	look = next
	var w := P.Writer.new(P.LOOK)
	P.write_look(w, next)
	_request(w)


func change_rules(next: Dictionary) -> void:
	var w := P.Writer.new(P.CONFIG)
	P.write_rules(w, next)
	_request(w)


func kick(player: int, ban: bool = false) -> void:
	var w := P.Writer.new(P.BAN if ban else P.KICK)
	w.u8(player)
	_request(w)


func become_admin(secret: String) -> void:
	var w := P.Writer.new(P.AUTH)
	w.bytes(P.proof("admin:" + secret, _nonce))
	_request(w)

var _nonce := PackedByteArray()


# --- Messages -----------------------------------------------------------------------

func me() -> Dictionary:
	return find(id)


func find(player: int) -> Dictionary:
	for entry in players:
		if entry.id == player:
			return entry
	return {}


func manages() -> bool:
	return me().get("flags", 0) & P.IS_ADMIN != 0


func mode() -> String:
	return P.MODES[rules.mode]


## Seconds until the start, 0 once it is over.
func countdown() -> float:
	var now := float(tick) if sim else _clock
	return maxf(0.0, (go_tick - now) * P.TICK) if phase in [P.Phase.COUNTDOWN, P.Phase.RUNNING] else 0.0


func race_clock() -> float:
	return maxf(0.0, ((tick if sim else int(_clock)) - go_tick) * P.TICK)


func _packet(data: PackedByteArray) -> void:
	if data.is_empty() or data.size() > P.MAX_FROM_SERVER:
		return
	_heard = _now
	var r := P.Reader.new(data)
	match data[0]:
		P.CHALLENGE:
			if state != JOINING:
				return
			_nonce = r.bytes(16)
			var locked := r.u8() == 1
			server_name = r.text(P.MAX_NAME * 2)
			if r.bad:
				return
			rtt = clampf(_now - _hello, 0.0, 1.0)
			var w := P.Writer.new(P.JOIN)
			w.bytes(P.proof(password, _nonce) if locked else PackedByteArray(_zeros(32)))
			w.bytes(token)
			w.text(my_name)
			w.u8(int(spectator))
			P.write_look(w, look)
			_request(w)
		P.WELCOME:
			var next := r.u8()
			var key := r.bytes(16)
			var server_tick := r.u32()
			_rate = clampi(r.u8(), 5, 60)
			r.u8()
			if not r.ok() or state != JOINING:
				return
			id = next
			token = key
			state = ONLINE
			_lost = 0.0
			_ping = _now
			_forget_world()
			_clock = server_tick
			changed.emit()
		P.REFUSED:
			var text := r.text(120)
			_fail(text if text else "The server refused the connection.")
		P.PONG:
			var stamp := r.u32()
			r.u32()
			if r.ok():
				var sample := clampf(_now - stamp / 1000.0, 0.0, 2.0)
				rtt = sample if absf(sample - rtt) > 0.5 else lerpf(rtt, sample, 0.3)
		P.ROSTER: _read_roster(r)
		P.ROOM: _read_room(r)
		P.SNAPSHOT: _read_snapshot(r)
		P.SAID:
			var who: String = find(r.u8()).get("name", "?")
			var text := r.text(P.MAX_CHAT)
			if r.ok():
				_line("%s: %s" % [who, text], true)
				said.emit(who, text)
		P.NOTICE:
			var text := r.text(P.MAX_CHAT)
			if r.ok():
				_line(text)
				noticed.emit(text)
		P.STANDINGS:
			var out: Array[Dictionary] = []
			for i in mini(r.u8(), P.MAX_PLAYERS):
				out.append({"id": r.u8(), "next": r.u16(), "finish": r.f32(), "score": r.u32()})
			if r.ok():
				standings = out
		P.RESULTS:
			r.u8()
			r.u8()
			var out: Array[Dictionary] = []
			for i in mini(r.u8(), P.MAX_PLAYERS):
				out.append({"id": r.u8(), "name": r.text(P.MAX_NAME), "time": r.f32(), "score": r.u32(), "points": r.u8()})
			if r.ok():
				results = out
				raced.emit(out)


static func _zeros(n: int) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(n)
	return out


func _line(text: String, by_player := false) -> void:
	chat.append(text)
	typed.append(by_player)
	if chat.size() > CHAT_LINES:
		chat.pop_front()
		typed.pop_front()


func _read_roster(r: P.Reader) -> void:
	var out: Array[Dictionary] = []
	for i in mini(r.u8(), P.MAX_PLAYERS):
		var entry := {"id": r.u8(), "flags": r.u8(), "ping": r.u16(), "points": r.u16(), "name": r.text(P.MAX_NAME)}
		entry.look = P.read_look(r)
		out.append(entry)
	if not r.ok():
		return
	var before: Dictionary = me().get("look", {})
	players = out
	var after: Dictionary = me().get("look", {})
	if after and after != before:
		_dirty = true
	for other: int in remotes.keys():
		if find(other).is_empty():
			remotes.erase(other)
	changed.emit()


func _read_room(r: P.Reader) -> void:
	var next := P.read_rules(r)
	var next_phase := r.u8()
	var go := r.u32()
	var end := r.u32()
	var auto := r.u8() == 1
	var title := r.text(P.MAX_NAME * 2)
	if not r.ok() or next_phase > P.Phase.RESULTS:
		return
	if next.upgrades != rules.upgrades:
		_dirty = true
	rules = next
	server_name = title
	auto_start = auto
	go_tick = go
	phase_end = end
	_wet = P.wetness(rules.weather)
	if next_phase == P.Phase.LOBBY:
		sim = null
		remotes.clear()
		standings.clear()
		course = null
	elif mode() != "roam" and (course == null or course.track != rules.track):
		course = Course.new(_roads, rules.track)
	elif mode() == "roam":
		course = null
	if next_phase == P.Phase.COUNTDOWN and phase != P.Phase.COUNTDOWN:
		results.clear()
		standings.clear()
	phase = next_phase as P.Phase
	changed.emit()


# --- Snapshots and prediction -----------------------------------------------------------

func _read_snapshot(r: P.Reader) -> void:
	var at := r.u32()
	var margin := r.s8()
	var has_car := r.u8() == 1
	if r.bad or (_snapshot > 0 and at <= _snapshot):
		stats.late += 1
		return
	var own := {}
	if has_car:
		if _proxy == null:
			_proxy = Sim.new()
			P.prepare(_proxy, P.default_look(), true, _roads)
		own = P.read_state(r, _proxy)
	var cars: Array[P.Car] = []
	for i in mini(r.u8(), P.MAX_PLAYERS):
		var car := P.Car.new()
		P.read_car(r, car)
		cars.append(car)
	if not r.ok():
		return
	stats.snapshots += 1
	var early := at - _clock
	_clock = float(at) if _snapshot == 0 or absf(early) > 30.0 else _clock + early * 0.1
	_jitter = lerpf(_jitter, minf(absf(early), 20.0), 0.08)
	_snapshot = at
	for car in cars:
		if car.id != id:
			_remember(at, car)
	if own.is_empty():
		sim = null
		return
	if margin > -127:
		_margin = lerpf(_margin, margin, 0.12)
	if sim == null or _dirty:
		if sim == null:
			sim = Sim.new()
		P.prepare(sim, me().get("look", look), rules.upgrades == 0, _roads)
		if not players.is_empty():
			_dirty = false
		_resync(at, own)
	elif at > tick or tick - at > RING / 2 or _now - _driven > 0.25:
		_resync(at, own)
	else:
		_reconcile(at, own)


func _resync(at: int, own: Dictionary) -> void:
	stats.resyncs += 1
	sim.restore(own)
	tick = at
	_margin = LEAD
	var ahead := clampi(ceili(rtt / P.TICK + LEAD), 1, RING / 2)
	var hold := P.NEUTRAL
	for i in ahead:
		tick += 1
		_inputs[tick % RING] = hold
		_simulate(tick)
		_record(tick)
	offset = Vector2.ZERO
	offset_yaw = 0.0


func _reconcile(at: int, own: Dictionary) -> void:
	var i := at % RING
	var known := _stamps[i] == at
	var error: float = _pos[i].distance_to(own.pos) if known else INF
	if known and error < 0.02 and _velocity[i].distance_to(own.velocity) < 0.05 and absf(angle_difference(_yaw[i], own.yaw)) < 0.002 \
			and absf(_nitro[i] - own.nitro) < 0.01 and absf(_damage[i] - own.damage) < 0.01 and _gear[i] == own.gear and stats.snapshots % 40 != 0:
		return
	if error > 0.02:
		stats.corrections += 1
		if known:
			stats.worst = maxf(stats.worst, error)
	var before := sim.pos
	var heading := sim.yaw
	sim.restore(own)
	for t in range(at + 1, tick + 1):
		_simulate(t)
		_record(t)
	offset += before - sim.pos
	offset_yaw = angle_difference(sim.yaw, heading + offset_yaw)
	if offset.length() > 5.0:
		offset = Vector2.ZERO
		offset_yaw = 0.0


func _simulate(t: int) -> void:
	if t <= go_tick and phase != P.Phase.LOBBY:
		return
	P.unpack_input(_inputs[t % RING], _controls)
	_controls.response = P.response(me().get("look", look))
	_controls.wet = _wet
	sim.advance(P.TICK, _controls)
	if rules.contact == 0 or mode() == "time":
		return
	# Touch the others where they should be at this tick, exactly as the server will.
	for remote: Remote in remotes.values():
		if remote.cars.is_empty() or remote.cars[-1].flags & P.GHOST:
			continue
		var car := remote.cars[-1]
		if car.pos.distance_squared_to(sim.pos) > 1600.0:
			continue
		_ahead(remote, (t - remote.ticks[-1]) * P.TICK)
		if _proxy.pos.distance_squared_to(sim.pos) < 36.0:
			sim.collide(_proxy)


## Puts the proxy where a car will be some time after its newest snapshot.
func _ahead(remote: Remote, seconds: float) -> void:
	var car := remote.cars[-1]
	seconds = clampf(seconds, 0.0, 0.3)
	_proxy.pos = car.pos + car.velocity.rotated(-car.spin * seconds * 0.5) * seconds
	_proxy.yaw = car.yaw + car.spin * seconds
	_proxy.velocity = car.velocity.rotated(-car.spin * seconds)
	_proxy.yaw_rate = car.spin


func _record(t: int) -> void:
	var i := t % RING
	_stamps[i] = t
	_pos[i] = sim.pos
	_velocity[i] = sim.velocity
	_yaw[i] = sim.yaw
	_nitro[i] = sim.nitro
	_damage[i] = sim.damage
	_gear[i] = sim.gear


## One fixed step of driving. Now and then two or no ticks, to stay the right distance ahead.
func drive(controls: Dictionary) -> void:
	_driven = _now
	if sim == null or state != ONLINE:
		return
	var steps := 1
	_adjust -= 1
	if _adjust <= 0:
		var wanted := LEAD + minf(_jitter * 1.5, 6.0)
		if _margin < wanted - 2.0:
			steps = 2
		elif _margin > wanted + 3.0:
			steps = 0
		if steps != 1:
			_adjust = 6
			_margin += steps - 1
	var packed := P.pack_input(controls)
	for i in steps:
		tick += 1
		_inputs[tick % RING] = packed
		packed &= P.HELD_INPUTS
		_simulate(tick)
		_record(tick)
		if tick % 2 == 0:
			_send_inputs()


func _send_inputs() -> void:
	var w := P.Writer.new(P.INPUT, 6 + P.INPUTS * 5)
	w.u32(tick)
	w.u8(P.INPUTS)
	for i in P.INPUTS:
		var value: int = _inputs[(tick - i) % RING] if tick - i >= 0 else P.NEUTRAL
		w.u32(value & 0xffffffff)
		w.u8(value >> 32)
	transport.send(P.STREAM, w.done(), false)


# --- Other cars ---------------------------------------------------------------------------

func _remember(at: int, car: P.Car) -> void:
	if not remotes.has(car.id):
		if remotes.size() >= P.MAX_PLAYERS:
			return
		remotes[car.id] = Remote.new()
		remotes[car.id].id = car.id
	var remote: Remote = remotes[car.id]
	remote.ticks.append(at)
	remote.cars.append(car)
	if remote.cars.size() > 16:
		remote.ticks.remove_at(0)
		remote.cars.remove_at(0)


func _smooth(dt: float) -> void:
	var fade := exp(-10.0 * dt)
	offset *= fade
	offset_yaw *= fade
	var view := _clock - (150.0 / _rate + minf(_jitter * 2.0, 8.0))
	var present := float(tick) if sim else _clock
	for remote: Remote in remotes.values():
		_interpolate(remote, view)
		if _proxy == null:
			continue
		# Beside us, drawing the past would show a contact metres away from where it happens.
		_ahead(remote, (present - remote.ticks[-1]) * P.TICK)
		var jump := remote.now_pos.distance_to(_proxy.pos) if remote.now_pos.is_finite() else INF
		if jump > 6.0:
			remote.now_pos = _proxy.pos
		else:
			remote.now_pos = (remote.now_pos + _proxy.velocity * dt).lerp(_proxy.pos, 1.0 - exp(-14.0 * dt))
		var gap := remote.pos.distance_to(sim.pos) if sim else INF
		remote.near = move_toward(remote.near, 1.0 - smoothstep(20.0, 48.0, gap), dt * 2.0)
		if remote.near > 0.0:
			remote.pos = remote.pos.lerp(remote.now_pos, remote.near)
			remote.yaw = lerp_angle(remote.yaw, _proxy.yaw, remote.near)


func _interpolate(remote: Remote, view: float) -> void:
	var i := remote.ticks.size() - 1
	while i > 0 and remote.ticks[i] > view:
		i -= 1
	var a := remote.cars[i]
	remote.flags = a.flags
	remote.steer = a.steer
	remote.roll = a.roll
	remote.velocity = a.velocity
	remote.speed = a.velocity.length()
	if i == remote.ticks.size() - 1:
		_proxy_free(remote, a, clampf((view - remote.ticks[i]) * P.TICK, 0.0, 0.3))
		return
	var b := remote.cars[i + 1]
	var span := (remote.ticks[i + 1] - remote.ticks[i]) * P.TICK
	var t := clampf((view - remote.ticks[i]) * P.TICK / span, 0.0, 1.0)
	if a.pos.distance_to(b.pos) > 8.0 + 100.0 * span:
		t = roundf(t) # a respawn
		remote.pos = a.pos if t == 0.0 else b.pos
	else:
		# A curve through both points with the right speed at each end.
		remote.pos = a.pos.cubic_interpolate(b.pos, b.pos - a.velocity * 2.0 * span, a.pos + b.velocity * 2.0 * span, t)
	remote.yaw = lerp_angle(a.yaw, b.yaw, t)
	remote.steer = lerpf(a.steer, b.steer, t)
	remote.roll = lerpf(a.roll, b.roll, t)
	remote.speed = lerpf(a.velocity.length(), b.velocity.length(), t)


func _proxy_free(remote: Remote, car: P.Car, seconds: float) -> void:
	remote.pos = car.pos + car.velocity.rotated(-car.spin * seconds * 0.5) * seconds
	remote.yaw = car.yaw + car.spin * seconds
