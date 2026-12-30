extends RefCounted
## A bad network between real sockets on this machine: forwards UDP datagrams between
## clients and one server with latency, jitter, loss, duplication and reordering.
## Single-threaded: call pump() often. Only ever talks to 127.0.0.1.

var latency := 0.0 # one way, seconds
var jitter := 0.0
var loss := 0.0
var duplicate := 0.0
var port := 0

var _listen := UDPServer.new()
var _target := 0
var _pairs: Array = [] # [client peer, server socket]
var _queue: Array = [] # [due, socket, packet]
var _random := RandomNumberGenerator.new()


func start(server_port: int) -> bool:
	_target = server_port
	_random.seed = 5
	if _listen.listen(0, "127.0.0.1") != OK:
		return false
	port = _listen.get_local_port()
	return true


func pump() -> void:
	_listen.poll()
	while _listen.is_connection_available():
		var out := PacketPeerUDP.new()
		out.connect_to_host("127.0.0.1", _target)
		_pairs.append([_listen.take_connection(), out])
	var now := Time.get_ticks_usec() / 1e6
	for pair in _pairs:
		for way in 2:
			var from: PacketPeerUDP = pair[way]
			while from.get_available_packet_count() > 0:
				var packet := from.get_packet()
				if _random.randf() < loss: continue
				for copy in 2 if _random.randf() < duplicate else 1:
					_queue.append([now + latency + _random.randf() * jitter, pair[1 - way], packet])
	var rest := []
	for item in _queue:
		if item[0] <= now: item[1].put_packet(item[2])
		else: rest.append(item)
	_queue = rest


func stop() -> void:
	_listen.stop()
	for pair in _pairs: pair[1].close()
	_pairs.clear()
