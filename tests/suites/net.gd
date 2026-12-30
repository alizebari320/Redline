extends RefCounted
## Multiplayer over a simulated network: prediction, races, limits, hostile packets.
## tests/suites/enet.gd repeats the essentials over real sockets.

const P = preload("res://net/protocol.gd")
const Room = preload("res://net/room.gd")
const Client = preload("res://net/client.gd")
const Course = preload("res://net/course.gd")
const Loop = preload("res://tests/net_loop.gd")
const Sim = preload("res://vehicles/vehicle_sim.gd")
const DT := 1.0 / 60.0

var roads
var net: Loop
var room: Room
var clients: Array[Client] = []
## Per client: Callable(client) -> controls, or null for a parked car.
var drivers := {}


func setup(seed_value: int = 1) -> void:
	net = Loop.new(seed_value)
	room = Room.new()
	room.setup(roads, net.server())
	clients.clear()
	drivers.clear()


func join(name: String, look: Dictionary = P.default_look(), password: String = "", key := PackedByteArray(), address := "127.0.0.1") -> Client:
	var client := Client.new(roads, net.client(address))
	client.open("test", P.PORT, name, look, password, false, key)
	clients.append(client)
	drivers[client] = follow
	return client


func run_for(seconds: float) -> void:
	for i in roundi(seconds / DT):
		net.now += DT
		room.step(DT)
		for client in clients:
			client.poll(DT)
			var driver: Callable = drivers[client]
			if driver.is_valid():
				client.drive(driver.call(client))


## Steers along the course, or straight up the road in free roam. Brakes for corners.
func follow(client: Client) -> Dictionary:
	if client.sim == null:
		return {}
	var course := client.course
	if course == null:
		return {"gas": 0.5, "steer": 0.0}
	var s := course.project(client.sim.pos, 0.0, course.length)
	# On a loop, prefer the part of the lap the server says we are on.
	for entry in client.standings:
		if entry.id == client.id:
			var gate: int = entry.next % course.gates.size()
			s = course.project(client.sim.pos, course.gates[gate - 1] - 60.0 if gate > 0 else 0.0, course.gates[gate])
	var aim := course.at(minf(s + 9.0 + client.sim.speed * 0.13, course.length + 40.0))
	var wanted := (aim - client.sim.pos).angle_to(client.sim.forward())
	var bend := absf(course.forward(s + 4.0).angle_to(course.forward(minf(s + 26.0 + client.sim.speed * 0.36, course.length + 30.0))))
	var top := 175.0 if bend < 0.2 else 58.0
	return {"gas": 1.0 if client.sim.speed < top else 0.0, "brake": 0.8 if client.sim.speed > top + 12.0 else 0.0, "steer": clampf(-wanted * 2.2, -1.0, 1.0)}


func run(t) -> void:
	roads = t.roads
	for part in [_wire, _course, _prediction, _contact, _racing, _reconnect, _permissions, _hostile, _soak]:
		var began := Time.get_ticks_msec()
		part.call(t)
		if OS.has_environment("NET_TIMES"): print("NOTE net %s %d ms" % [part.get_method(), Time.get_ticks_msec() - began])


func _wire(t) -> void:
	var c := {}
	P.unpack_input(P.pack_input({"gas": 1.0, "steer": -0.5, "handbrake": true, "shift": -1}), c)
	t._check(c.gas == 1.0 and absf(c.steer + 0.5) < 0.01 and c.handbrake and not c.boost and c.shift == -1 and c.brake == 0.0, "inputs pack into five bytes")
	P.unpack_input(P.NEUTRAL, c)
	t._check(c.steer == 0.0 and c.gas == 0.0 and not c.handbrake, "neutral input is neutral")
	var sim := Sim.new()
	P.prepare(sim, P.default_look(), true, roads)
	sim.place(Vector2(-476.5, 265), 0.0)
	for i in 90: sim.advance(DT, {"gas": 1.0, "steer": 0.3, "boost": i > 40})
	var w := P.Writer.new(P.SNAPSHOT)
	P.write_state(w, sim)
	var bytes := w.done()
	var r := P.Reader.new(bytes)
	var back := P.read_state(r, sim)
	var copy := Sim.new()
	P.prepare(copy, P.default_look(), true, roads)
	copy.restore(back)
	t._check(r.ok() and back.size() == Sim.STATE.size(), "a complete car state is %d bytes" % bytes.size())
	for i in 60:
		sim.advance(DT, {"gas": 1.0})
		copy.advance(DT, {"gas": 1.0})
	t._check(copy.pos.distance_to(sim.pos) < 0.001 and absf(copy.yaw - sim.yaw) < 0.0001, "a restored car continues the same drive")
	for text: String in ["héllo wörld", "駐車場", "🏁 go"]:
		var writer := P.Writer.new(P.CHAT)
		writer.text(text)
		t._check(P.Reader.new(writer.done()).text(40) == text, "text survives: " + text)
	t._check(P.clean("a\n\u202eb\u200b\tc  ", 20) == "abc", "control and direction characters are removed")
	for raw: Array in [[0xc3], [0xff], [0xc0, 0x80], [0xed, 0xa0, 0x80], [0xf4, 0x90, 0x80, 0x80], [0x41, 0x00]]:
		t._check(not P.Text.valid_utf8(PackedByteArray(raw)), "invalid UTF-8 refused %s" % [raw])
	t._check(P.same(P.proof("a", bytes), P.proof("a", bytes)) and not P.same(P.proof("a", bytes), P.proof("b", bytes)), "password proof")
	t._check(P.fingerprint(roads) == P.fingerprint(roads), "the version fingerprint is stable")


func _course(t) -> void:
	for mode: String in P.MODES:
		if mode != "roam": t._check(not Course.tracks(mode).is_empty(), "there is a track for " + mode)
	for index in Course.TRACKS.size():
		var course := Course.new(roads, index)
		var label: String = Course.TRACKS[index].title
		var on_road := true
		for i in ceili(course.length / 5.0):
			var p := course.at(i * 5.0)
			on_road = on_road and p.distance_to(roads.closest(p)) < 1.0
		t._check(on_road, "the whole course is on the road: " + label)
		var good := true
		for s: float in course.gates:
			for i in range(1, course.points.size() - 1):
				var angle := (course.points[i] - course.points[i - 1]).angle_to(course.points[i + 1] - course.points[i])
				good = good and (absf(angle) < 0.5 or absf(course.meters[i] - s) > 15.0)
		t._check(good, "no gate stands in a junction: " + label)
		var used := {}
		for slot in P.MAX_PLAYERS:
			var place := course.grid(slot)
			var p := Vector2(place.x, place.y)
			good = good and roads.confine(p).distance_to(p) < 0.1
			for other: Vector2 in used: good = good and p.distance_to(other) > 6.0
			used[p] = true
			good = good and course.crossing(0, p, p) == INF
		t._check(good, "sixteen cars fit on the grid: " + label)


func _prediction(t) -> void:
	for case: Array in [[0.0, 0.0, 0.0], [0.025, 0.01, 0.01], [0.05, 0.02, 0.05], [0.1, 0.03, 0.1]]:
		setup(3)
		net.latency = case[0]
		net.jitter = case[1]
		net.loss = case[2]
		net.duplicate = 0.05
		var label := "%d ms, %d ms jitter, %d%% loss" % [case[0] * 2000, case[1] * 1000, case[2] * 100]
		var a := join("Ana")
		var b := join("Ben")
		run_for(3.0)
		t._check(a.online() and b.online() and a.sim != null, "joins at " + label)
		drivers[a] = func(c): return {"gas": 1.0, "steer": sin(c.tick * 0.06) * 0.12, "boost": c.tick % 200 > 150}
		var before: Vector2 = a.sim.pos if a.sim else Vector2.ZERO
		var worst := 0.0
		for i in 60:
			run_for(0.1)
			# Compare what Ben sees with where the server has Ana.
			if b.remotes.has(a.id):
				var truth := room.find(a.id).sim
				worst = maxf(worst, b.remotes[a.id].pos.distance_to(truth.pos) / maxf(5.0, truth.velocity.length()))
		t._check(a.sim.pos.distance_to(before) > 100.0, "the car drives at %s (%.0f m)" % [label, a.sim.pos.distance_to(before)])
		t._check(a.stats.corrections <= 3 and a.stats.worst < 1.0, "prediction holds at %s: %d corrections, worst %.2f m, %d resyncs" % [label, a.stats.corrections, a.stats.worst, a.stats.resyncs])
		var lead := a.tick - room.tick
		t._check(lead >= roundi(case[0] / DT) and lead < 50, "inputs arrive in time: %d ticks ahead" % lead)
		t._check(worst < 0.45, "others are shown %.2f s late at most at %s" % [worst, label])
		var down: float = a.transport.bytes_in / 9.0
		t._check(down < 9000 and a.transport.bytes_out / 9.0 < 3500, "traffic: %.1f kB/s down, %.1f kB/s up" % [down / 1000.0, a.transport.bytes_out / 9000.0])


func _contact(t) -> void:
	setup(4)
	net.latency = 0.05
	var a := join("Ana")
	var b := join("Ben")
	drivers[a] = Callable()
	drivers[b] = Callable()
	run_for(1.0)
	var target := room.find(b.id).sim
	var ram := room.find(a.id).sim
	target.place(Vector2(-476.5, 100), 0.0)
	ram.place(Vector2(-476.5, 160), 0.0)
	run_for(0.5)
	drivers[a] = func(_c): return {"gas": 1.0}
	run_for(4.5)
	t._check(target.pos.y < 98.0 and target.damage > 0.0 and ram.damage > 0.0, "cars collide on the server")
	t._check(ram.overlap(target.pos, target.forward()).length() < 0.3, "cars do not overlap")
	t._check(a.stats.worst < 1.2, "a collision is predicted within %.2f m, %d corrections" % [a.stats.worst, a.stats.corrections])
	t._check(b._pos[room.tick % 256].distance_to(target.pos) < 0.6, "the car that was hit agrees after the contact")
	var rules := P.default_rules()
	rules.contact = 0
	room.change_rules(rules)
	target.place(Vector2(-476.5, 0), 0.0)
	ram.place(Vector2(-476.5, 60), 0.0)
	ram.velocity = Vector2(0, -25)
	run_for(3.0)
	t._check(ram.pos.y < target.pos.y - 10.0, "contact can be turned off")


func _racing(t) -> void:
	setup(5)
	net.latency = 0.04
	net.jitter = 0.01
	net.loss = 0.02
	var host := join("Host", P.default_look(), "", room.owner_key)
	net.latency = 0.1 # the others are farther away
	var fast := P.default_look()
	fast.car = 4
	for i in 3: join("Rival %d" % (i + 1), fast if i == 0 else P.default_look())
	run_for(1.0)
	t._check(room.players.size() == 4 and host.manages(), "four drivers in the room")
	var rules := P.default_rules()
	rules.mode = P.MODES.find("race")
	rules.track = 1
	rules.laps = 1
	clients[1].change_rules(rules)
	run_for(0.5)
	t._check(room.mode() == "roam", "only the host changes the rules")
	host.change_rules(rules)
	run_for(0.5)
	t._check(room.phase == P.Phase.LOBBY and clients[3].mode() == "race" and clients[3].sim == null, "the lobby opens for everyone")
	for client in clients: client.set_ready(true)
	run_for(0.5)
	t._check(clients[2].players.filter(func(p): return p.flags & P.IS_READY).size() == 4, "ready state is shared")
	host.start()
	run_for(1.5)
	t._check(room.phase == P.Phase.COUNTDOWN and clients[3].countdown() > 0.5 and clients[3].course != null, "everybody sees the countdown")
	var held: Vector2 = clients[3].sim.pos
	run_for(0.5)
	t._check(clients[3].sim.pos == held and room.find(clients[3].id).sim.pos == held, "cars are held until the start")
	var moved := {}
	for i in 240:
		run_for(DT)
		for client in clients:
			if not moved.has(client) and client.sim and client.sim.velocity.length() > 0.0: moved[client] = client.tick
	t._check(moved.size() == 4 and moved.values().max() == moved.values().min(), "all start on the same tick whatever their ping")
	var guard := 0
	while room.phase == P.Phase.RUNNING and guard < 90:
		run_for(1.0)
		guard += 1
	run_for(1.0)
	t._check(room.phase == P.Phase.RESULTS and room.results.size() == 4, "the race ends (%d s)" % guard)
	var ordered := true
	for i in range(1, room.results.size()):
		ordered = ordered and room.results[i].time >= room.results[i - 1].time
	t._check(ordered and room.results.all(func(r): return r.time > 20.0), "everyone finished, in order of the server's clock")
	t._check(host.results.size() == 4 and host.results[0].id == room.results[0].id and host.results[0].points == 10, "results reach the players")
	run_for(Room.RESULT_SECONDS)
	t._check(room.phase == P.Phase.LOBBY and host.sim == null and host.phase == P.Phase.LOBBY, "back to the lobby")
	# A drift battle is scored by the server.
	rules.mode = P.MODES.find("drift")
	rules.minutes = 1
	host.change_rules(rules)
	run_for(0.3)
	drivers[host] = func(c):
		var controls := follow(c)
		controls.handbrake = absf(controls.get("steer", 0.0)) > 0.35 and c.sim.speed > 40.0
		return controls
	for i in range(1, 4): drivers[clients[i]] = Callable()
	host.start()
	run_for(1.0)
	room.phase_end = room.go_tick + 20 * 60 # the shortest battle is a minute
	run_for(25.0)
	t._check(host.results.size() == 4 and host.results[0].id == host.id and host.results[0].score > 100 and host.results[1].score < 5, "drift points come from the server (%d)" % host.results[0].score)


func _reconnect(t) -> void:
	setup(8)
	net.latency = 0.03
	var a := join("Ana")
	var b := join("Ben")
	run_for(4.0)
	var id := a.id
	var token := a.token
	drivers[a] = Callable()
	drivers[b] = Callable()
	net.up = false
	run_for(9.0)
	t._check(a.recovering(), "a dead line is noticed")
	net.up = true
	run_for(8.0)
	t._check(a.online() and a.id == id and a.token == token and room.players.size() == 2, "the driver gets the same place back")
	t._check(a.sim != null and a.sim.pos.distance_to(room.find(id).sim.pos) < 0.5, "and the same car")
	# Someone else's token must not work.
	var thief := Client.new(roads, net.client())
	thief.open("test", P.PORT, "Thief", P.default_look(), "", false, room._crypto.generate_random_bytes(16))
	clients.append(thief)
	drivers[thief] = Callable()
	run_for(1.0)
	t._check(thief.online() and thief.id != id, "a wrong token is just a new player")
	thief.close()
	run_for(0.5)
	t._check(room.players.size() == 2, "leaving frees the place at once")
	# The server restarts: a new room without any memory of the players.
	room = Room.new()
	room.setup(roads, net.server())
	net.links.clear()
	run_for(16.0)
	t._check(a.online() and b.online() and room.players.size() == 2 and a.token != token, "players return to a restarted server")
	room.close()
	run_for(1.0)
	t._check(a.state == Client.OFF and "closing" in a.reason, "a clean shutdown is announced")
	setup(9)
	a = join("Ana")
	net.up = false
	run_for(8.0)
	t._check(a.state == Client.OFF and "No answer" in a.reason, "an unreachable server gives a clear message")


func _permissions(t) -> void:
	setup(11)
	room.password = "secret"
	room.private_only = true
	var a := join("Ana", P.default_look(), "secret")
	var b := join("Bad", P.default_look(), "guess")
	var c := join("Far", P.default_look(), "secret", PackedByteArray(), "203.0.113.9")
	run_for(1.0)
	t._check(a.online() and "password" in b.reason and "own network" in c.reason, "password and private-network checks")
	for address in ["127.0.0.1", "10.1.2.3", "192.168.0.7", "172.20.1.1", "169.254.3.3", "fe80::1", "fd12::4", "::1", "::ffff:192.168.1.2"]:
		t._check(Room.is_private(address), "private: " + address)
	for address in ["8.8.8.8", "172.32.0.1", "192.169.1.1", "2001:db8::1", "::ffff:8.8.8.8", "", "10.evil"]:
		t._check(not Room.is_private(address), "public: '%s'" % address)
	var twin := join("Ana", P.default_look(), "secret")
	run_for(0.5)
	t._check(twin.me().get("name") == "Ana 2", "names are unique")
	room.admin_password = "root"
	twin.kick(a.id)
	run_for(0.3)
	t._check(a.online(), "a player cannot kick")
	twin.become_admin("wrong")
	run_for(0.3)
	twin.kick(a.id)
	run_for(0.3)
	t._check(a.online() and "administrator" in twin.chat[-1], "a wrong administrator password changes nothing")
	run_for(3.0)
	twin.become_admin("root")
	run_for(0.3)
	twin.kick(a.id, true)
	run_for(0.5)
	t._check(a.state == Client.OFF and "banned" in a.reason and room.bans == ["127.0.0.1"], "an administrator can ban")
	var again := join("Ana", P.default_look(), "secret")
	run_for(0.5)
	t._check("banned" in again.reason, "a ban lasts")
	setup(12)
	room.rules.max_players = 8
	for i in 9: join("P%d" % i)
	run_for(1.0)
	t._check(room.players.size() == 8 and "full" in clients[8].reason, "the player limit holds")
	var talker := clients[0]
	var lines := {"n": 0}
	clients[1].said.connect(func(_n, _t): lines.n += 1)
	for i in 40: talker.say("spam %d" % i)
	run_for(1.0)
	t._check(lines.n >= 3 and lines.n <= 6 and talker.online(), "chat is rate limited (%d of 40)" % lines.n)
	run_for(8.0)
	talker.say("x".repeat(1000))
	run_for(0.3)
	t._check(clients[1].chat[-1].length() <= P.MAX_CHAT + 24, "chat lines are short")
	# Versions
	var old := join("Old")
	old.transport.poll()
	var w := P.Writer.new(P.HELLO)
	w.u32(P.MAGIC)
	w.u16(P.VERSION + 1)
	w.u32(1)
	var raw := net.client()
	raw.connect_to("", 0, 2)
	raw.send(0, w.done(), true)
	run_for(0.3)
	var said := ""
	for event in raw.poll():
		if event[0] == 2 and event[1][0] == P.REFUSED: said = P.Reader.new(event[1]).text(120)
	t._check("version" in said, "other versions are turned away")


func _hostile(t) -> void:
	setup(21)
	var good := join("Good")
	run_for(1.0)
	var random := RandomNumberGenerator.new()
	random.seed = 99
	var before := OS.get_static_memory_usage()
	# Strangers who never complete the handshake.
	for round_ in 40:
		var raw := net.client()
		raw.connect_to("", 0, 2)
		for i in 5:
			var junk := PackedByteArray()
			junk.resize(random.randi() % 700)
			for k in junk.size(): junk[k] = random.randi() & 255
			raw.send(random.randi() % 2, junk, true)
		run_for(0.05)
	t._check(good.online() and room.players.size() == 1, "junk from strangers is ignored")
	run_for(8.0)
	t._check(room._pending.is_empty(), "half-open connections are dropped")
	# A joined player sending every message type with random and truncated bodies.
	var villains := 0
	for round_ in 12:
		var villain := join("Villain")
		drivers[villain] = Callable()
		run_for(0.4)
		villains += int(villain.online())
		for i in 60:
			var junk := PackedByteArray()
			junk.resize(1 + random.randi() % 80)
			for k in junk.size(): junk[k] = random.randi() & 255
			junk[0] = random.randi() % 32
			villain.transport.send(random.randi() % 2, junk, true)
		run_for(0.3)
		villain.close()
		clients.erase(villain)
	run_for(1.0)
	t._check(villains >= 4 and room.players.size() == 1 and good.online(), "malformed requests remove the sender only (%d refused)" % room.stats.malformed)
	t._check(OS.get_static_memory_usage() - before < 8000000, "hostile traffic does not grow memory")
	# Claiming a place, position or score: the only levers are the inputs, one per tick.
	var cheat := join("Cheat")
	drivers[cheat] = Callable()
	run_for(1.0)
	var start := room.find(cheat.id).sim.pos
	for i in 60:
		for burst in 3:
			var w := P.Writer.new(P.INPUT)
			w.u32(room.tick + 10 + burst * 12)
			w.u8(P.INPUTS)
			for k in P.INPUTS:
				w.u32(P.pack_input({"gas": 1.0}))
				w.u8(255)
			cheat.transport.send(P.STREAM, w.done(), false)
		run_for(DT)
	var car := room.find(cheat.id)
	t._check(car == null or car.sim.pos.distance_to(start) < 40.0, "flooding inputs does not make a car faster")
	var liar := P.default_look()
	liar.car = 200
	var w := P.Writer.new(P.LOOK)
	P.write_look(w, liar)
	good.transport.send(0, w.done(), true)
	run_for(0.2)
	t._check(room.find(good.id).look.car == 0, "an unknown car is refused")
	var tuned := P.default_look()
	tuned.stages = 0x3fff
	good.change_look(tuned)
	run_for(0.3)
	t._check(is_equal_approx(room.find(good.id).sim._torque, 1.0), "claimed upgrades do nothing in a stock room")
	# The client survives a hostile server too.
	for i in 300:
		var junk := PackedByteArray()
		junk.resize(1 + random.randi() % 300)
		for k in junk.size(): junk[k] = random.randi() & 255
		junk[0] = [P.ROSTER, P.ROOM, P.SNAPSHOT, P.SAID, P.NOTICE, P.STANDINGS, P.RESULTS, P.PONG, P.WELCOME, P.CHALLENGE][i % 10]
		good._packet(junk)
	run_for(3.0)
	t._check(good.online() and good.sim != null and good.sim.pos.is_finite() and good.remotes.size() <= P.MAX_PLAYERS, "the client survives junk from a server")


func _soak(t) -> void:
	setup(31)
	net.latency = 0.05
	net.jitter = 0.02
	net.loss = 0.03
	room.rules.max_players = 16
	var began := Time.get_ticks_usec()
	for i in 16: join("Driver %d" % i)
	run_for(2.0)
	t._check(room.players.size() == 16 and clients.all(func(c): return c.online()), "sixteen drivers at once")
	var objects := Performance.get_monitor(Performance.OBJECT_COUNT)
	var seconds := 600 if OS.has_environment("SOAK") else 6
	for i in seconds:
		run_for(1.0)
		clients[i % 16].respawn()
	t._check(Performance.get_monitor(Performance.OBJECT_COUNT) < objects + 600, "object count stays level")
	var sane := true
	for player in room.players: sane = sane and player.sim.pos.is_finite() and roads.confine(player.sim.pos).distance_to(player.sim.pos) < 0.2
	t._check(sane, "every car is on the road")
	var server_rate: float = room._net.bytes_out / (2.0 + seconds)
	t._check(server_rate < 300000, "server upload %.0f kB/s for 16 players" % (server_rate / 1000.0))
	print("NOTE net: 16 clients and the server, %d s of driving in %.1f s" % [seconds + 2, (Time.get_ticks_usec() - began) / 1e6])
