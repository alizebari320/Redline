extends RefCounted
## The same room and clients over real UDP sockets on 127.0.0.1, in real time.

const P = preload("res://net/protocol.gd")
const Room = preload("res://net/room.gd")
const Client = preload("res://net/client.gd")
const Server = preload("res://net/enet_server.gd")
const Link = preload("res://net/enet_client.gd")
const Discovery = preload("res://net/discovery.gd")
const Proxy = preload("res://tests/udp_proxy.gd")

var room: Room
var server: Server
var proxy: Proxy
var clients: Array[Client] = []


## Real time, because ENet has its own clock.
func pump(seconds: float, until := Callable()) -> bool:
	var last := Time.get_ticks_usec()
	var end := last + int(seconds * 1e6)
	var carry := 0.0
	while last < end:
		OS.delay_msec(2)
		if proxy: proxy.pump()
		var now := Time.get_ticks_usec()
		carry = minf(carry + (now - last) / 1e6, 0.2)
		last = now
		while carry >= P.TICK:
			carry -= P.TICK
			if room: room.step(P.TICK)
			for client in clients:
				client.poll(P.TICK)
				client.drive({"gas": 0.7})
		if until.is_valid() and until.call(): return true
	return not until.is_valid()


func host(roads, port: int = 0) -> bool:
	server = Server.new()
	if server.listen("127.0.0.1", port, 20, P.CHANNELS) != OK: return false
	room = Room.new()
	room.setup(roads, server)
	return true


func join(roads, name: String, port: int) -> Client:
	var client := Client.new(roads, Link.new())
	client.open("127.0.0.1", port, name, P.default_look())
	clients.append(client)
	return client


func run(t) -> void:
	t._check(host(t.roads), "listens on a free port of 127.0.0.1")
	proxy = Proxy.new()
	t._check(proxy.start(server.port), "test network starts")
	proxy.latency = 0.04
	proxy.jitter = 0.02
	proxy.loss = 0.05
	proxy.duplicate = 0.02
	var a := join(t.roads, "Ana", proxy.port)
	var b := join(t.roads, "Ben", server.port)
	t._check(pump(5.0, func(): return a.sim != null and b.sim != null), "two clients join over UDP, one through a bad network")
	pump(1.6)
	t._check(a.remotes.has(b.id) and b.remotes.has(a.id) and room.find(a.id).sim.speed > 15.0, "both drive and see each other")
	# A stall of a busy machine shows up in the smoothed estimate; it has to settle again.
	pump(4.0, func(): return a.rtt > 0.07 and a.rtt < 0.4)
	t._check(a.stats.corrections <= 2 and a.rtt > 0.07 and a.rtt < 0.4, "prediction holds over UDP (%d corrections, %d ms)" % [a.stats.corrections, a.rtt * 1000.0])
	# Datagrams that are not even ENet, and an ENet stranger with an oversized packet.
	var raw := PacketPeerUDP.new()
	raw.connect_to_host("127.0.0.1", server.port)
	for i in 50:
		var junk := PackedByteArray()
		junk.resize(1 + i * 23)
		junk.fill(i * 5 & 255)
		raw.put_packet(junk)
	raw.close()
	var stranger := Link.new()
	stranger.connect_to("127.0.0.1", server.port, P.CHANNELS)
	var closed := {"yes": false}
	pump(2.0, func():
		for event in stranger.poll():
			if event[0] == 0:
				var big := PackedByteArray()
				big.resize(60000)
				stranger.send(0, big, true)
			elif event[0] == 1: closed.yes = true
		return closed.yes)
	stranger.close()
	t._check(closed.yes and a.online() and b.online() and room.stats.malformed == 1, "junk datagrams are ignored, an oversized packet ends the connection")
	# Discovery answers only on this machine here.
	var beacon := Discovery.Beacon.new()
	var scanner := Discovery.Scanner.new()
	t._check(beacon.start("127.0.0.1", 0), "discovery beacon starts")
	scanner.start(["127.0.0.1"], beacon.port)
	pump(1.0, func():
		beacon.poll(room, server.port)
		scanner.poll()
		return not scanner.found.is_empty())
	t._check(scanner.found.size() == 1 and scanner.found.values()[0].players == 2 and scanner.found.values()[0].port == server.port, "a local server is found")
	scanner.stop()
	beacon.stop()
	# Restart on the same port: clients come back by themselves.
	var port := server.port
	room.close()
	t._check(pump(1.0, func(): return b.state == Client.OFF), "clients hear that the server closes")
	t._check(host(t.roads, port), "the port is free again")
	b.open("127.0.0.1", port, "Ben", P.default_look())
	t._check(pump(4.0, func(): return b.sim != null), "a restarted server accepts players")
	for client in clients: client.close()
	pump(0.2)
	t._check(room.players.is_empty(), "leaving empties the room")
	room.close()
	proxy.stop()
	clients.clear()
	room = null
