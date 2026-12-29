extends RefCounted
## Client side of the ENet transport: connect_to, poll, send, close.

enum { JOINED, LEFT, DATA }
const MAX_EVENTS := 512

var bytes_in := 0
var bytes_out := 0

var _host: ENetConnection
var _peer: ENetPacketPeer
var _events: Array = []


func connect_to(address: String, port: int, channels: int) -> Error:
	close()
	_host = ENetConnection.new()
	var error := _host.create_host(1, channels)
	if error == OK:
		_peer = _host.connect_to_host(address, port, channels)
		if _peer == null:
			error = ERR_CANT_CONNECT
	if error != OK:
		close()
	return error


func poll() -> Array:
	_events.clear()
	if _host == null:
		return _events
	for i in MAX_EVENTS:
		var event := _host.service()
		if event[0] == ENetConnection.EVENT_NONE or event[0] == ENetConnection.EVENT_ERROR:
			break
		match event[0]:
			ENetConnection.EVENT_CONNECT:
				_peer.set_timeout(32, 4000, 8000)
				_events.append([JOINED, null])
			ENetConnection.EVENT_DISCONNECT: _events.append([LEFT, null])
			ENetConnection.EVENT_RECEIVE:
				var packet := _peer.get_packet()
				bytes_in += packet.size()
				_events.append([DATA, packet])
	return _events


func send(channel: int, packet: PackedByteArray, reliable: bool) -> void:
	if _peer and _peer.get_state() == ENetPacketPeer.STATE_CONNECTED:
		_peer.send(channel, packet, ENetPacketPeer.FLAG_RELIABLE if reliable else 0)
		bytes_out += packet.size()


## With "goodbye" the server frees our place at once instead of holding it.
func close(goodbye: bool = false) -> void:
	if _host == null:
		return
	if _peer:
		if _peer.is_active():
			_peer.peer_disconnect_now(int(goodbye))
		_peer = null
	_host.flush()
	_host.destroy()
	_host = null
