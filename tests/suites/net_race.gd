extends "res://tests/net_rig.gd"
## Whole races and sixteen drivers over a simulated network. SOAK=1 drives ten minutes.


func run(t) -> void:
	roads = t.roads
	_racing(t)
	_soak(t)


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
