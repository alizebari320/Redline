extends "res://tests/net_rig.gd"
## Multiplayer over a simulated network: wire format, prediction, reconnecting, limits,
## hostile packets. tests/suites/enet.gd repeats the essentials over real sockets.


func run(t) -> void:
	roads = t.roads
	_wire(t)
	_course(t)
	_prediction(t)
	_contact(t)
	_reconnect(t)
	_permissions(t)
	_hostile(t)


func _wire(t) -> void:
	var c := {}
	P.unpack_input(P.pack_input({"gas": 1.0, "steer": -0.5, "handbrake": true, "shift": -1}), c)
	t._check(c.gas == 1.0 and absf(c.steer + 0.5) < 0.01 and c.handbrake and not c.boost and c.shift == -1 and c.brake == 0.0, "inputs pack into five bytes")
	P.unpack_input(P.NEUTRAL, c)
	t._check(c.steer == 0.0 and c.gas == 0.0 and not c.handbrake, "neutral input is neutral")
	var pressed := P.pack_input({"repair": true, "boost": true, "shift": 1})
	P.unpack_input(pressed, c)
	t._check(c.repair and c.boost and c.shift == 1, "repair fits alongside boost and shift")
	P.unpack_input(pressed & P.HELD_INPUTS, c)
	t._check(not c.repair and c.boost and c.shift == 0, "a repeated input only holds boost")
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
	var look := P.default_look()
	look.car = 2
	look.custom = P.Dress.clean(2, {"finish": 3, "vinyl": 4, "vinyl_paint": "12ab9f", "number": 71, "plate": "RED 1", "glow": "00ffcc", "spoiler": 2})
	w = P.Writer.new(P.LOOK)
	P.write_look(w, look)
	r = P.Reader.new(w.done())
	t._check(P.read_look(r) == look and r.ok() and look.custom.vinyl == 4, "paint, parts, number and plate travel with the car (%d bytes)" % w.done().size())
	for text: String in ["héllo wörld", "駐車場", "🏁 go"]:
		var writer := P.Writer.new(P.CHAT)
		writer.text(text)
		t._check(P.Reader.new(writer.done()).text(40) == text, "text survives: " + text)
	t._check(P.clean("a\n\u202eb\u200b\tc  ", 20) == "abc", "control and direction characters are removed")
	for raw: Array in [[0xc3], [0xff], [0xc0, 0x80], [0xed, 0xa0, 0x80], [0xf4, 0x90, 0x80, 0x80], [0x41, 0x00]]:
		t._check(not P.Text.valid_utf8(PackedByteArray(raw)), "invalid UTF-8 refused %s" % [raw])
	t._check(P.same(P.proof("a", bytes), P.proof("a", bytes)) and not P.same(P.proof("a", bytes), P.proof("b", bytes)), "password proof")
	var climate = load("res://climate.gd")
	t._check(P.RULES.weather[1] + 1 == climate.WEATHER.size() and range(climate.WEATHER.size()).all(func(i): return absf(P.wetness(i) - clampf(climate.WEATHER[i][climate.RAIN] * 1.9, 0.0, 1.0)) < 0.001), "server and sky agree on wet roads")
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
	# Guessing passwords slows down for one address, not for everybody.
	var refused := 0
	for i in 12:
		var guesser := join("Guess", P.default_look(), "word%d" % i, PackedByteArray(), "10.0.0.66")
		run_for(0.3)
		refused += int("Too many" in guesser.reason)
		clients.erase(guesser)
	t._check(refused >= 8 and room.players.size() == 1, "password guessing is slowed down (%d of 12 turned away unheard)" % refused)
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
	# 3 is release 3.0.0, whose cars handle differently. Even the right fingerprint does not help.
	for version: int in [3, P.VERSION + 1]:
		var w := P.Writer.new(P.HELLO)
		w.u32(P.MAGIC)
		w.u16(version)
		w.u32(room._fingerprint)
		var raw := net.client()
		raw.connect_to("", 0, 2)
		raw.send(0, w.done(), true)
		run_for(0.3)
		var said := ""
		for event in raw.poll():
			if event[0] == 2 and event[1][0] == P.REFUSED: said = P.Reader.new(event[1]).text(120)
		t._check("version" in said, "version %d is turned away" % version)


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
