extends RefCounted
## An in-memory network with latency, jitter, loss, duplication and reordering, driven by
## the caller's clock, so minutes of multiplayer run in seconds and always the same way.

class Link:
	var id := 0
	var client # ClientEnd
	var alive := true

class ServerEnd:
	var net
	var bytes_in := 0
	var bytes_out := 0
	func poll() -> Array: return net._due(net._up)
	func send(id: int, channel: int, packet: PackedByteArray, reliable: bool) -> void:
		bytes_out += packet.size()
		net._send(net._down, id, [2, packet], reliable)
	func drop(id: int) -> void:
		net._send(net._down, id, [1, null], true)
		net._cut.append(id)
	func address(id: int) -> String: return net.addresses.get(id, "127.0.0.1")
	func rtt(_id: int) -> int: return int(net.latency * 2000.0)
	func close() -> void: pass

class ClientEnd:
	var net
	var id := 0
	var bytes_in := 0
	var bytes_out := 0
	var address := "127.0.0.1"
	func connect_to(_address: String, _port: int, _channels: int) -> Error:
		close()
		id = net._next
		net._next += 1
		net.links[id] = self
		net.addresses[id] = address
		if net.up:
			net._send(net._up, id, [0, id, null], true)
			net._send(net._down, id, [0, null], true)
		return OK
	func poll() -> Array:
		var out: Array = net._due(net._down, id)
		for event in out:
			if event[0] == 2: bytes_in += event[1].size()
		return out
	func send(_channel: int, packet: PackedByteArray, reliable: bool) -> void:
		if id:
			bytes_out += packet.size()
			net._send(net._up, id, [2, id, packet], reliable)
	func close() -> void:
		if id:
			net._send(net._up, id, [1, id, null], true)
			net._forget(id)
		id = 0

var latency := 0.0 # one way, seconds
var jitter := 0.0
var loss := 0.0
var duplicate := 0.0
## False: the cable is unplugged. Nothing arrives and nobody is told.
var up := true
var now := 0.0
var links := {}
var addresses := {}
var random := RandomNumberGenerator.new()

var _next := 1
var _up: Array = [] # [due, id, event]
var _down: Array = []
var _cut: Array[int] = []
var _ordered := {}


func _init(seed_value: int = 1) -> void:
	random.seed = seed_value


func server() -> ServerEnd:
	var end := ServerEnd.new()
	end.net = self
	return end


func client(address: String = "127.0.0.1") -> ClientEnd:
	var end := ClientEnd.new()
	end.net = self
	end.address = address
	return end


func _send(queue: Array, id: int, event: Array, reliable: bool) -> void:
	if not up:
		return
	var due := now + latency + random.randf() * jitter
	if reliable:
		# Lost reliable packets arrive one round trip later, still in order.
		if random.randf() < loss: due += latency * 2.0 + 0.05
		var key := "%d %d" % [id, int(queue == _up)]
		due = maxf(due, _ordered.get(key, 0.0))
		_ordered[key] = due
	elif random.randf() < loss:
		return
	elif random.randf() < duplicate:
		queue.append([due + random.randf() * 0.05, id, event])
	queue.append([due, id, event])


func _due(queue: Array, id: int = 0) -> Array:
	var out := []
	var rest := []
	for item in queue:
		if item[0] <= now + 1e-6 and (id == 0 or item[1] == id): out.append(item)
		else: rest.append(item)
	if out.is_empty(): return out
	queue.assign(rest)
	# Stable for equal times: reliable messages share their queue position.
	for i in out.size(): out[i].append(i)
	out.sort_custom(func(a, b): return a[0] < b[0] or (a[0] == b[0] and a[3] < b[3]))
	return out.map(func(item): return item[2])


func _forget(id: int) -> void:
	links.erase(id)
	_down.assign(_down.filter(func(item): return item[1] != id))
