extends RefCounted
## Finding servers on the local network. A scanner broadcasts a small question; a beacon
## answers the asker only. Nothing is announced unasked and answers are never larger than
## the question, so a beacon cannot be used to amplify traffic.

const P = preload("res://net/protocol.gd")
const MAGIC := 0x46444c52 # "RLDF"
const QUESTION := 160 # bytes, padded
const PORTS := 3 # several servers on one machine use neighbouring ports


class Beacon:
	var port := 0
	var _socket := PacketPeerUDP.new()

	func start(address: String = "*", wanted: int = P.DISCOVERY_PORT) -> bool:
		for i in PORTS:
			if _socket.bind(wanted + i if wanted else 0, address) == OK:
				port = _socket.get_local_port()
				return true
		return false

	## Call every step or so. At most ten answers each time.
	func poll(room, game_port: int) -> void:
		for i in 10:
			if _socket.get_available_packet_count() == 0:
				return
			var packet := _socket.get_packet()
			var from := _socket.get_packet_ip()
			if packet.size() != QUESTION or packet.decode_u32(0) != MAGIC or (room.private_only and not room.is_private(from)):
				continue
			var w := P.Writer.new(1)
			w.u32(MAGIC)
			w.bytes(packet.slice(4, 8))
			w.u16(P.VERSION)
			w.u32(room._fingerprint)
			w.u16(game_port)
			w.u8(room.players.filter(func(p): return p.peer != 0).size())
			w.u8(room.rules.max_players)
			w.u8(room.rules.mode)
			w.u8(room.phase)
			w.u8(int(not room.password.is_empty()))
			w.text(room.name.left(24))
			_socket.set_dest_address(from, _socket.get_packet_port())
			_socket.put_packet(w.done())

	func stop() -> void:
		_socket.close()


class Scanner:
	## "address:port": {address, port, name, players, max_players, mode, phase, locked, compatible}
	var found := {}
	var _socket := PacketPeerUDP.new()
	var _key := PackedByteArray()
	var _print := 0

	## Broadcast by default; tests ask one address only.
	func start(addresses: Array = ["255.255.255.255"], port: int = P.DISCOVERY_PORT, fingerprint: int = 0) -> bool:
		stop()
		found.clear()
		_print = fingerprint
		_socket.set_broadcast_enabled(true)
		if _socket.bind(0) != OK:
			return false
		_key = Crypto.new().generate_random_bytes(4)
		var question := PackedByteArray()
		question.resize(QUESTION)
		question.encode_u32(0, MAGIC)
		for i in 4:
			question[4 + i] = _key[i]
		for address: String in addresses:
			for i in PORTS:
				_socket.set_dest_address(address, port + i)
				_socket.put_packet(question)
		return true

	func poll() -> void:
		for i in 32:
			if not _socket.is_bound() or _socket.get_available_packet_count() == 0:
				return
			var packet := _socket.get_packet()
			var address := _socket.get_packet_ip()
			if packet.size() > QUESTION or packet.is_empty() or found.size() >= 64:
				continue
			var r := P.Reader.new(packet)
			if r.u32() != MAGIC or r.bytes(4) != _key:
				continue
			var version := r.u16()
			var fingerprint := r.u32()
			var entry := {"address": address, "port": r.u16(), "players": r.u8(), "max_players": r.u8(), "mode": mini(r.u8(), P.MODES.size() - 1),
				"phase": r.u8(), "locked": r.u8() == 1, "name": r.text(24)}
			entry.compatible = version == P.VERSION and (_print == 0 or _print == fingerprint)
			if r.ok():
				found["%s:%d" % [address, entry.port]] = entry

	func stop() -> void:
		_socket.close()
