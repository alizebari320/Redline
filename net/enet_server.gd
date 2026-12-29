extends RefCounted
## Server side of the ENet transport. Any object with these methods can stand in for
## it (see tests/net_loop.gd): poll, send, drop, address, rtt, close.

enum { JOINED, LEFT, DATA }
const MAX_EVENTS := 1024

var port := 0
var bytes_in := 0
var bytes_out := 0

var _host: ENetConnection
var _peers := {} # id: ENetPacketPeer
var _next := 1
var _events: Array = []


## Returns OK or an error. "*" listens on every interface.
func listen(address: String, wanted_port: int, max_peers: int, channels: int) -> Error:
	_host = ENetConnection.new()
	var error := _host.create_host_bound(address, wanted_port, max_peers, channels)
	if error != OK:
		_host = null
		return error
	port = _host.get_local_port()
	return OK


## Events since the last call: [kind, peer id, packet].
func poll() -> Array:
	_events.clear()
	if _host == null:
		return _events
	for i in MAX_EVENTS:
		var event := _host.service()
		if event[0] == ENetConnection.EVENT_NONE or event[0] == ENetConnection.EVENT_ERROR:
			break
		var peer: ENetPacketPeer = event[1]
		match event[0]:
			ENetConnection.EVENT_CONNECT:
				var id := _next
				_next += 1
				peer.set_meta("id", id)
				# Give up on a silent peer after 4 to 8 seconds.
				peer.set_timeout(32, 4000, 8000)
				_peers[id] = peer
				_events.append([JOINED, id, null])
			ENetConnection.EVENT_DISCONNECT:
				var id: int = peer.get_meta("id", 0)
				if _peers.erase(id):
					_events.append([LEFT, id, event[2]]) # 1 means on purpose
			ENetConnection.EVENT_RECEIVE:
				var packet := peer.get_packet()
				bytes_in += packet.size()
				if _peers.has(peer.get_meta("id", 0)):
					_events.append([DATA, peer.get_meta("id"), packet])
	return _events


func send(id: int, channel: int, packet: PackedByteArray, reliable: bool) -> void:
	var peer: ENetPacketPeer = _peers.get(id)
	if peer and peer.get_state() == ENetPacketPeer.STATE_CONNECTED:
		peer.send(channel, packet, ENetPacketPeer.FLAG_RELIABLE if reliable else 0)
		bytes_out += packet.size()


## Close one connection after the packets already queued for it.
func drop(id: int) -> void:
	var peer: ENetPacketPeer = _peers.get(id)
	if peer:
		_peers.erase(id)
		if peer.is_active():
			peer.peer_disconnect_later()


func address(id: int) -> String:
	var peer: ENetPacketPeer = _peers.get(id)
	return peer.get_remote_address() if peer else ""


## Round trip in milliseconds.
func rtt(id: int) -> int:
	var peer: ENetPacketPeer = _peers.get(id)
	return int(peer.get_statistic(ENetPacketPeer.PEER_ROUND_TRIP_TIME)) if peer else 0


func close() -> void:
	if _host == null:
		return
	for peer: ENetPacketPeer in _peers.values():
		if peer.is_active():
			peer.peer_disconnect_now()
	_host.flush()
	_peers.clear()
	_host.destroy()
	_host = null
