extends RefCounted
## The authoritative server: lobby, cars, races, scores. Runs inside the host's game or
## in server/server.gd, has no nodes and only learns about time through step(). Clients
## send driver inputs and requests; positions, places, times and scores are computed here.

const P = preload("res://net/protocol.gd")
const Course = preload("res://net/course.gd")
const Bucket = preload("res://net/bucket.gd")
const Sim = preload("res://vehicles/vehicle_sim.gd")

const RING := 128
const MAX_PENDING := 24
const HANDSHAKE_SECONDS := 6.0
const HOLD_SECONDS := 60.0 # a lost driver's place is kept this long
const SILENCE_SECONDS := 12.0
const COUNTDOWN_SECONDS := 4.0
const RESULT_SECONDS := 12.0
const CATCH_UP_SECONDS := 45.0 # for the others once the winner is home
const LONGEST_RACE := 900.0
const NEAR := 350.0
const FAR_EVERY := 5
const MAX_STRIKES := 40.0
const POINTS := [10, 8, 6, 5, 4, 3, 2, 1]
const SPAWN := Vector2(-476.5, 265.0)
const BAN_LIMIT := 500

class Player:
	var id := 0
	var peer := 0 # 0 while disconnected
	var name := ""
	var look := {}
	var token := PackedByteArray()
	var address := ""
	var admin := false
	var spectator := false
	var ready := false
	var since := 0.0
	var lost_at := 0.0
	var heard := 0.0
	var nonce := PackedByteArray()
	var points := 0
	# Driving
	var sim: Sim
	var stamps := PackedInt32Array()
	var inputs := PackedInt64Array()
	var newest := 0
	var held := P.NEUTRAL
	var missed := 0
	var margin := 127
	var solid_at := 0 # tick from which the car collides again after a respawn
	var respawn_at := 0.0
	# Race
	var next := 0
	var progress := 0.0
	var finish := 0.0
	var last := Vector2.ZERO
	var score := 0.0
	var chain := 0.0
	var slid := -10.0
	# Limits
	var bytes := Bucket.new(12000.0, 24000.0)
	var packets := Bucket.new(90.0, 180.0)
	var requests := Bucket.new(4.0, 12.0)
	var chats := Bucket.new(0.7, 4.0)
	var strikes := 0.0

class Pending:
	var since := 0.0
	var nonce := PackedByteArray()
	var greeted := false
	var address := ""

var name := "Port Azure"
var password := ""
var admin_password := ""
var rules := P.default_rules()
## Start as soon as everyone is ready; a dedicated server has nobody to press start.
var auto_start := false
var min_players := 1
## The longest-serving player may change rules and start races.
var leader_control := true
## Refuse peers from outside private networks.
var private_only := true
## Snapshots a second. The simulation always runs at 60.
var rate := 20
## Joining with this instead of a reconnect token makes the host an administrator.
var owner_key := PackedByteArray()
var bans: Array[String] = []
var on_log := Callable()
var on_bans := Callable()

var players: Array[Player] = []
var tick := 0
var phase := P.Phase.LOBBY
var go_tick := 0
var phase_end := 0
var course: Course
var results: Array[Dictionary] = []
## Totals for tests and the server log.
var stats := {"malformed": 0, "limited": 0, "refused": 0, "races": 0}

var _roads
var _net
var _crypto := Crypto.new()
var _fingerprint := 0
var _pending := {} # peer: Pending
var _by_peer := {} # peer: Player
var _tries := {} # address: Bucket
var _carry := 0.0
var _controls := {"gas": 0.0, "brake": 0.0, "steer": 0.0, "clutch": 0.0, "handbrake": false, "boost": false, "shift": 0, "response": 1.0, "wet": 0.0}
var _wet := 0.0
var _roster_dirty := false
var _snapshots := 0


func setup(roads, transport) -> void:
	_roads = roads
	_net = transport
	_fingerprint = P.fingerprint(roads)
	owner_key = _crypto.generate_random_bytes(16)
	_enter_mode()


func now() -> float:
	return tick * P.TICK


func note(text: String) -> void:
	if on_log.is_valid():
		on_log.call(text)


func close() -> void:
	for player in players:
		if player.peer:
			_refuse(player.peer, "The server is closing.")
	_net.close()
	players.clear()
	_by_peer.clear()
	_pending.clear()


## Advance by real or simulated seconds. A long stall is dropped, not replayed.
func step(dt: float) -> void:
	for event: Array in _net.poll():
		match event[0]:
			0: _joined(event[1])
			1: _left(event[1], event[2] == 1)
			2: _packet(event[1], event[2])
	_carry = minf(_carry + dt, 0.25)
	while _carry >= P.TICK - 1e-6:
		_carry -= P.TICK
		_tick()


# --- Connections --------------------------------------------------------------

## Loopback, link-local and private ranges of IPv4 and IPv6.
static func is_private(address: String) -> bool:
	var a := address.to_lower()
	if a.begins_with("::ffff:"):
		a = a.substr(7)
	if a in ["::1", "0:0:0:0:0:0:0:1", "localhost"] or a.begins_with("fe80:") or a.begins_with("fc") or a.begins_with("fd"):
		return true
	var parts := a.split(".")
	if parts.size() != 4:
		return false
	var first := parts[0].to_int()
	var second := parts[1].to_int()
	return first in [10, 127] or (first == 192 and second == 168) or (first == 172 and second in range(16, 32)) or (first == 169 and second == 254)


func _joined(peer: int) -> void:
	var address: String = _net.address(peer)
	if address in bans:
		_refuse(peer, "You are banned from this server.")
	elif private_only and not is_private(address):
		_refuse(peer, "This server only accepts players from its own network.")
	elif _pending.size() >= MAX_PENDING:
		_refuse(peer, "The server is busy. Try again.")
	else:
		var pending := Pending.new()
		pending.since = now()
		pending.address = address
		_pending[peer] = pending


func _refuse(peer: int, reason: String) -> void:
	var w := P.Writer.new(P.REFUSED)
	w.text(reason)
	_net.send(peer, P.CONTROL, w.done(), true)
	_net.drop(peer)
	stats.refused += 1


func _left(peer: int, on_purpose: bool) -> void:
	_pending.erase(peer)
	var player: Player = _by_peer.get(peer)
	if player and on_purpose:
		player.peer = 0
		_by_peer.erase(peer)
		remove(player)
	elif player:
		_lose(player)


## The connection is gone. Keep the car and the place in the race for a while.
func _lose(player: Player) -> void:
	_by_peer.erase(player.peer)
	player.peer = 0
	player.lost_at = now()
	player.ready = false
	player.held = P.PARKED
	_roster_dirty = true
	note("%s lost the connection" % player.name)
	_say_all("%s lost the connection" % player.name)


func remove(player: Player, reason: String = "") -> void:
	if player.peer:
		_by_peer.erase(player.peer)
		if reason.is_empty():
			_net.drop(player.peer)
		else:
			_refuse(player.peer, reason)
	players.erase(player)
	_roster_dirty = true
	note("%s left%s" % [player.name, ": " + reason if reason else ""])
	_say_all("%s left" % player.name)


func kick(player: Player, ban: bool = false) -> void:
	if ban and player.address not in bans:
		if bans.size() >= BAN_LIMIT:
			bans.pop_front()
		bans.append(player.address)
		if on_bans.is_valid():
			on_bans.call(bans)
	remove(player, "You were banned from this server." if ban else "You were removed by the host.")


func find(id: int) -> Player:
	for player in players:
		if player.id == id:
			return player
	return null


func leader() -> Player:
	var best: Player = null
	for player in players:
		if player.peer and (best == null or player.since < best.since):
			best = player
	return best


func can_manage(player: Player) -> bool:
	return player.admin or (leader_control and player == leader())


# --- Messages -------------------------------------------------------------------

func _packet(peer: int, data: PackedByteArray) -> void:
	var player: Player = _by_peer.get(peer)
	if data.is_empty() or data.size() > P.MAX_FROM_CLIENT:
		_malformed(peer, player)
		return
	var r := P.Reader.new(data)
	if player == null:
		var pending: Pending = _pending.get(peer)
		if pending:
			_greet(peer, pending, data[0], r)
		return
	player.heard = now()
	if not player.bytes.take(now(), data.size()) or not player.packets.take(now()):
		_limited(player)
		return
	var type := data[0]
	if type == P.INPUT:
		_input(player, r)
		return
	if type == P.PING:
		var stamp := r.u32()
		if r.ok():
			var w := P.Writer.new(P.PONG, 9)
			w.u32(stamp)
			w.u32(tick)
			_net.send(peer, P.STREAM, w.done(), false)
		else:
			_malformed(peer, player)
		return
	if not (player.chats if type == P.CHAT else player.requests).take(now()):
		_limited(player)
		return
	if not _request(player, type, r):
		_malformed(peer, player)


func _malformed(peer: int, player: Player) -> void:
	stats.malformed += 1
	if player:
		player.strikes += 5.0
		if player.strikes >= MAX_STRIKES:
			remove(player, "Too many invalid messages.")
	elif _pending.has(peer):
		_pending.erase(peer)
		_refuse(peer, "Invalid message.")


func _limited(player: Player) -> void:
	stats.limited += 1
	player.strikes += 0.5
	if player.strikes >= MAX_STRIKES:
		remove(player, "Too many messages.")


func _greet(peer: int, pending: Pending, type: int, r: P.Reader) -> void:
	if type == P.HELLO and not pending.greeted:
		var magic := r.u32()
		var version := r.u16()
		var print_ := r.u32()
		if not r.ok() or magic != P.MAGIC:
			_malformed(peer, null)
			return
		if version != P.VERSION or print_ != _fingerprint:
			_pending.erase(peer)
			_refuse(peer, "The server runs another version of the game.")
			return
		pending.greeted = true
		pending.nonce = _crypto.generate_random_bytes(16)
		var w := P.Writer.new(P.CHALLENGE)
		w.bytes(pending.nonce)
		w.u8(int(not password.is_empty()))
		w.text(name)
		_net.send(peer, P.CONTROL, w.done(), true)
		return
	if type != P.JOIN or not pending.greeted:
		_malformed(peer, null)
		return
	var evidence := r.bytes(32)
	var token := r.bytes(16)
	var wanted := r.text(P.MAX_NAME)
	var spectator := r.u8() == 1
	var look := P.read_look(r)
	if not r.ok():
		_malformed(peer, null)
		return
	_pending.erase(peer)
	if _tries.size() > 256:
		_tries.clear()
	if not _tries.has(pending.address):
		_tries[pending.address] = Bucket.new(0.5, 24.0)
	if not _tries[pending.address].take(now()):
		_refuse(peer, "Too many attempts. Wait a minute.")
		return
	var owner := P.same(token, owner_key)
	if not password.is_empty() and not owner and not P.same(evidence, P.proof(password, pending.nonce)):
		# A wrong guess costs as much as eight normal joins.
		_tries[pending.address].level -= 7.0 # into debt, so guessing slows to four a minute
		_refuse(peer, "Wrong password.")
		return
	_admit(peer, pending, token, wanted, spectator, look, owner)


func _admit(peer: int, pending: Pending, token: PackedByteArray, wanted: String, spectator: bool, look: Dictionary, owner: bool) -> void:
	var player: Player = null
	for other in players:
		if P.same(other.token, token):
			player = other
	var returning := player != null
	if returning:
		if player.peer:
			# The old connection has not timed out yet; the token proves who this is.
			_by_peer.erase(player.peer)
			_net.drop(player.peer)
	else:
		if players.size() >= rules.max_players:
			for other in players:
				if other.peer == 0 and (player == null or other.lost_at < player.lost_at):
					player = other
			if player == null:
				_refuse(peer, "The server is full.")
				return
			players.erase(player)
		player = Player.new()
		var used := players.map(func(p): return p.id)
		while player.id in used:
			player.id += 1
		player.token = _crypto.generate_random_bytes(16)
		player.since = now()
		player.look = look
		player.spectator = spectator
		player.name = _unique(wanted if wanted else "Driver")
		player.stamps.resize(RING)
		player.stamps.fill(-1)
		player.inputs.resize(RING)
		players.append(player)
	player.peer = peer
	player.address = pending.address
	player.nonce = pending.nonce
	player.admin = player.admin or owner
	player.heard = now()
	player.strikes = 0.0
	player.missed = 0
	player.held = P.NEUTRAL
	_by_peer[peer] = player
	var w := P.Writer.new(P.WELCOME)
	w.u8(player.id)
	w.bytes(player.token)
	w.u32(tick)
	w.u8(rate)
	w.u8(int(returning))
	_send(player, w)
	_send_room(player)
	_roster_dirty = true
	note("%s %s (%s)" % [player.name, "is back" if returning else "joined", player.address])
	_say_all("%s %s" % [player.name, "is back" if returning else "joined"])
	if phase == P.Phase.RUNNING and mode() == "roam" and not player.spectator and player.sim == null:
		_spawn_roaming(player)


func _unique(wanted: String) -> String:
	var taken := players.map(func(p): return p.name.to_lower())
	var out := wanted
	var n := 2
	while out.to_lower() in taken:
		out = "%s %d" % [wanted.left(P.MAX_NAME - 3), n]
		n += 1
	return out


## Everything a player may ask for. False means the message was malformed.
func _request(player: Player, type: int, r: P.Reader) -> bool:
	match type:
		P.CHAT:
			var text := r.text(P.MAX_CHAT)
			if not r.ok():
				return false
			if text:
				var w := P.Writer.new(P.SAID)
				w.u8(player.id)
				w.text(text)
				_send_all(w)
		P.READY:
			var on := r.u8()
			if not r.ok() or on > 1:
				return false
			player.ready = on == 1 and phase == P.Phase.LOBBY and not player.spectator
			_roster_dirty = true
		P.LOOK:
			var look := P.read_look(r)
			if not r.ok():
				return false
			player.look = look
			_roster_dirty = true
			if mode() == "roam" and player.sim:
				_spawn(player, Vector3(player.sim.pos.x, player.sim.pos.y, player.sim.yaw))
		P.SPECTATE:
			var on := r.u8()
			if not r.ok() or on > 1:
				return false
			if player.spectator != (on == 1):
				player.spectator = on == 1
				player.ready = false
				_roster_dirty = true
				if player.spectator:
					player.sim = null
				elif phase == P.Phase.RUNNING and mode() == "roam":
					_spawn_roaming(player)
		P.RESPAWN:
			if not r.ok():
				return false
			_respawn(player)
		P.CONFIG:
			var wanted := P.read_rules(r)
			if not r.ok():
				return false
			if not can_manage(player):
				_tell(player, "Only the host can change the rules.")
			elif phase != P.Phase.LOBBY and mode() != "roam":
				_tell(player, "Wait until the race is over.")
			else:
				change_rules(wanted)
		P.START, P.STOP:
			if not r.ok():
				return false
			if not can_manage(player):
				_tell(player, "Only the host can do that.")
			elif type == P.START:
				var problem := start()
				if problem:
					_tell(player, problem)
			elif phase != P.Phase.LOBBY:
				_to_lobby()
		P.KICK, P.BAN:
			var target := find(r.u8())
			if not r.ok():
				return false
			if not player.admin:
				_tell(player, "Only an administrator can do that.")
			elif target == null or target.admin:
				_tell(player, "That player cannot be removed.")
			else:
				kick(target, type == P.BAN)
		P.AUTH:
			var evidence := r.bytes(32)
			if not r.ok():
				return false
			player.requests.take(now(), 4.0)
			if admin_password.is_empty() or not P.same(evidence, P.proof("admin:" + admin_password, player.nonce)):
				_tell(player, "Wrong administrator password.")
				note("%s failed to become an administrator" % player.name)
			else:
				player.admin = true
				_roster_dirty = true
				_tell(player, "You are now an administrator.")
				note("%s is now an administrator" % player.name)
		_:
			return false
	return true


func _input(player: Player, r: P.Reader) -> void:
	var newest := r.u32()
	var count := r.u8()
	if count < 1 or count > P.INPUTS or r.data.size() != 6 + count * 5:
		_malformed(player.peer, player)
		return
	player.margin = mini(player.margin, clampi(newest - tick, -126, 126))
	# One input is used per server tick, so sending more or future ones gains nothing.
	if newest > tick + RING - 8:
		return
	for i in count:
		var stamp := newest - i
		var value := r.u32() | r.u8() << 32
		if stamp > tick and player.stamps[stamp % RING] != stamp:
			player.stamps[stamp % RING] = stamp
			player.inputs[stamp % RING] = value


# --- Sending ----------------------------------------------------------------------

func _send(player: Player, w: P.Writer) -> void:
	if player.peer:
		_net.send(player.peer, P.CONTROL, w.done(), true)


func _send_all(w: P.Writer) -> void:
	var packet := w.done()
	for player in players:
		if player.peer:
			_net.send(player.peer, P.CONTROL, packet, true)


func _tell(player: Player, text: String) -> void:
	var w := P.Writer.new(P.NOTICE)
	w.text(text)
	_send(player, w)


func _say_all(text: String) -> void:
	var w := P.Writer.new(P.NOTICE)
	w.text(text)
	_send_all(w)


func _send_room(only: Player = null) -> void:
	var w := P.Writer.new(P.ROOM)
	P.write_rules(w, rules)
	w.u8(phase)
	w.u32(go_tick)
	w.u32(phase_end)
	w.u8(int(auto_start))
	w.text(name)
	if only:
		_send(only, w)
	else:
		_send_all(w)


func _send_roster() -> void:
	_roster_dirty = false
	var boss := leader()
	var w := P.Writer.new(P.ROSTER, 512)
	w.u8(players.size())
	for player in players:
		w.u8(player.id)
		w.u8((P.IS_READY if player.ready else 0) | (P.IS_SPECTATOR if player.spectator else 0) | (P.IS_OFFLINE if player.peer == 0 else 0)
			| (P.IS_ADMIN if player.admin or (leader_control and player == boss) else 0) | (P.IS_DRIVING if player.sim else 0))
		w.u16(_net.rtt(player.peer) if player.peer else 0)
		w.u16(player.points)
		w.text(player.name)
		P.write_look(w, player.look)
	_send_all(w)


func _send_snapshots() -> void:
	_snapshots += 1
	for player in players:
		if player.peer == 0:
			continue
		var w := P.Writer.new(P.SNAPSHOT, 560)
		w.u32(tick)
		w.s8(player.margin if player.margin < 127 else -127)
		player.margin = 127
		w.u8(int(player.sim != null))
		if player.sim:
			P.write_state(w, player.sim)
		var count_at := w.at
		w.u8(0)
		var count := 0
		for other in players:
			if other.sim == null or other == player:
				continue
			# Interest: distant cars need fewer updates. Spectators may watch anyone.
			if player.sim and player.sim.pos.distance_squared_to(other.sim.pos) > NEAR * NEAR and (_snapshots + other.id) % FAR_EVERY != 0:
				continue
			P.write_car(w, other.id, 0 if _solid(other) else P.GHOST, other.sim)
			count += 1
		w.data[count_at] = count
		_net.send(player.peer, P.STREAM, w.done(), false)


func _send_standings() -> void:
	var order := standings()
	var w := P.Writer.new(P.STANDINGS, 256)
	w.u8(order.size())
	for player in order:
		w.u8(player.id)
		w.u16(player.next)
		w.f32(player.finish)
		w.u32(int(player.score))
	var packet := w.done()
	for player in players:
		if player.peer:
			_net.send(player.peer, P.STREAM, packet, false)


# --- Rules and phases ----------------------------------------------------------------

func mode() -> String:
	return P.MODES[rules.mode]


func change_rules(wanted: Dictionary) -> void:
	var before: int = rules.mode
	for key: String in P.RULES:
		if wanted.has(key):
			rules[key] = clampi(wanted[key], P.RULES[key][0], P.RULES[key][1])
	rules.max_players = maxi(rules.max_players, players.size())
	var allowed := Course.tracks(mode())
	if not allowed.is_empty() and rules.track not in allowed:
		rules.track = allowed[0]
	for player in players:
		player.ready = false
	if before != rules.mode or mode() == "roam":
		_enter_mode()
	_send_room()
	_roster_dirty = true


## Free roam is always open; every other mode begins in the lobby.
func _enter_mode() -> void:
	_wet = P.wetness(rules.weather)
	if mode() != "roam":
		_to_lobby()
		return
	course = null
	phase = P.Phase.RUNNING
	go_tick = tick
	phase_end = 0
	for player in players:
		if player.spectator:
			player.sim = null
		elif player.sim == null or player.finish > 0.0:
			_spawn_roaming(player)


func _to_lobby() -> void:
	phase = P.Phase.LOBBY
	course = null
	phase_end = 0
	for player in players:
		player.sim = null
		player.ready = false
	_send_room()
	_roster_dirty = true


## Returns "" or the reason the race cannot start.
func start() -> String:
	if mode() == "roam":
		return "Free roam is already open."
	if phase != P.Phase.LOBBY:
		return "The race has already started."
	var drivers := players.filter(func(p): return p.peer != 0 and not p.spectator)
	if drivers.size() < min_players:
		return "At least %d drivers are needed." % min_players if min_players > 1 else "Nobody is driving."
	_wet = P.wetness(rules.weather)
	course = Course.new(_roads, rules.track)
	phase = P.Phase.COUNTDOWN
	go_tick = tick + roundi(COUNTDOWN_SECONDS / P.TICK)
	phase_end = go_tick + roundi((rules.minutes * 60.0 if mode() == "drift" else LONGEST_RACE) / P.TICK)
	for i in drivers.size():
		_spawn(drivers[i], course.grid(i))
	stats.races += 1
	note("%s on %s started with %d drivers" % [P.MODE_TITLES[mode()], Course.TRACKS[rules.track].title, drivers.size()])
	_send_room()
	_roster_dirty = true
	return ""


func _spawn(player: Player, place: Vector3) -> void:
	if player.sim == null:
		player.sim = Sim.new()
	P.prepare(player.sim, player.look, rules.upgrades == 0, _roads)
	player.sim.place(Vector2(place.x, place.y), place.z)
	player.last = player.sim.pos
	player.next = 0
	player.progress = 0.0
	player.finish = 0.0
	player.score = 0.0
	player.chain = 0.0
	player.slid = -10.0
	player.solid_at = 0
	player.respawn_at = 0.0
	player.held = P.NEUTRAL if player.peer else P.PARKED


func _free_spot(p: Vector2, except: Player) -> bool:
	for other in players:
		if other != except and other.sim and other.sim.pos.distance_squared_to(p) < 49.0:
			return false
	return true


func _spawn_roaming(player: Player) -> void:
	var place := Vector3(SPAWN.x, SPAWN.y, 0.0)
	for i in 32:
		var p := SPAWN + Vector2([0.0, 7.0, -7.0, -14.0][i % 4], (i / 4) * -9.0)
		if _free_spot(p, player):
			place = Vector3(p.x, p.y, 0.0)
			break
	_spawn(player, place)
	_roster_dirty = true


func _respawn(player: Player) -> void:
	if player.sim == null or phase != P.Phase.RUNNING or now() < player.respawn_at:
		return
	player.respawn_at = now() + 2.0
	for i in 4:
		var place: Vector3
		if course and mode() != "drift":
			var s := player.progress - 6.0
			place = course.place(fposmod(s, course.length) if course.loop else clampf(s, 0.0, course.length), player.id + i)
		else:
			var point: Vector2 = _roads.closest(player.sim.pos)
			var direction: Vector2 = _roads.recovery_direction(point, player.sim.forward())
			point += Vector2(-direction.y, direction.x) * Course.LANES[i]
			place = Vector3(point.x, point.y, atan2(-direction.x, -direction.y))
		if _free_spot(Vector2(place.x, place.y), player) or i == 3:
			player.sim.place(Vector2(place.x, place.y), place.z)
			player.last = player.sim.pos
			player.chain = 0.0
			player.solid_at = tick + 90
			return


# --- One tick ----------------------------------------------------------------------------

func _tick() -> void:
	tick += 1
	if tick % 30 == 0:
		_upkeep()
	match phase:
		P.Phase.LOBBY:
			if auto_start and tick % 30 == 0 and _everyone_ready():
				start()
		P.Phase.COUNTDOWN:
			if tick >= go_tick:
				phase = P.Phase.RUNNING
				_send_room()
		P.Phase.RESULTS:
			if tick >= phase_end:
				_to_lobby()
	if phase == P.Phase.RUNNING or phase == P.Phase.RESULTS:
		_drive()
	if phase == P.Phase.RUNNING and mode() != "roam":
		_judge()
	if tick % maxi(1, 60 / clampi(rate, 5, 60)) == 0:
		_send_snapshots()
	if tick % 15 == 0 and course and phase == P.Phase.RUNNING:
		_send_standings()
	if (_roster_dirty and tick % 6 == 0) or tick % 180 == 0:
		_send_roster()


func _everyone_ready() -> bool:
	var count := 0
	for player in players:
		if player.peer and not player.spectator:
			if not player.ready:
				return false
			count += 1
	return count >= maxi(1, min_players)


func _upkeep() -> void:
	for peer: int in _pending.keys():
		if now() - _pending[peer].since > HANDSHAKE_SECONDS:
			_pending.erase(peer)
			_net.drop(peer)
	for player: Player in players.duplicate():
		player.strikes = maxf(0.0, player.strikes - 0.5)
		if player.peer and now() - player.heard > SILENCE_SECONDS:
			_net.drop(player.peer)
			_lose(player)
		elif player.peer == 0 and now() - player.lost_at > HOLD_SECONDS:
			remove(player)


func _solid(player: Player) -> bool:
	return player.peer != 0 and tick >= player.solid_at and player.finish == 0.0 and rules.contact == 1 and mode() != "time"


func _drive() -> void:
	_controls.wet = _wet
	for player in players:
		if player.sim == null:
			continue
		if tick > go_tick:
			var at := tick % RING
			if player.stamps[at] == tick:
				player.held = player.inputs[at]
				player.missed = 0
			else:
				# Late input: hold the wheel for a moment, then stop the car.
				player.missed += 1
				player.held = P.PARKED if player.missed > 30 or player.peer == 0 else player.held & P.HELD_INPUTS
			P.unpack_input(player.held, _controls)
			_controls.response = P.response(player.look)
			player.sim.advance(P.TICK, _controls)
			if not player.sim.pos.is_finite() or not player.sim.velocity.is_finite():
				note("%s: the simulation became invalid and was reset" % player.name)
				_spawn_roaming(player)
	for i in players.size():
		if players[i].sim == null or not _solid(players[i]):
			continue
		for k in range(i + 1, players.size()):
			var other := players[k]
			if other.sim and _solid(other) and other.sim.pos.distance_squared_to(players[i].sim.pos) < 36.0:
				players[i].sim.collide(other.sim)


func _judge() -> void:
	var driving := 0
	var first := INF
	var total: int = course.gates.size() * (rules.laps if course.loop else 1)
	for player in players:
		if player.sim == null:
			continue
		if mode() == "drift":
			_score_slide(player)
			driving += int(player.peer != 0)
			continue
		if player.finish == 0.0:
			_check_gates(player, total)
		if player.finish > 0.0:
			first = minf(first, player.finish)
		elif player.peer:
			driving += 1
		player.last = player.sim.pos
	var elapsed := (tick - go_tick) * P.TICK
	if driving == 0 or tick >= phase_end or elapsed > first + CATCH_UP_SECONDS:
		_end_race()


func _check_gates(player: Player, total: int) -> void:
	var per_lap := course.gates.size()
	for i in 3:
		var t := course.crossing(player.next % per_lap, player.last, player.sim.pos)
		if t == INF:
			break
		player.next += 1
		if player.next == total:
			player.finish = maxf(P.TICK, (tick - 1 - go_tick + t) * P.TICK)
			player.progress = course.length * total / per_lap
			return
	var gate := player.next % per_lap
	var from := course.gates[gate - 1] if gate > 0 else 0.0
	player.progress = player.next / per_lap * course.length + course.project(player.sim.pos, from, course.gates[gate])


## Same formula as the offline drift challenge, from the server's own car.
func _score_slide(player: Player) -> void:
	var clock := (tick - go_tick) * P.TICK
	if clock - player.slid > 1.6:
		player.chain = 0.0
	var slip := clampf(player.sim.drift, 0.0, 1.0)
	var pace := clampf(player.sim.speed, 0.0, 160.0)
	if pace < 28.0 or slip < 0.12:
		return
	player.chain = minf(8.0, player.chain + P.TICK)
	player.slid = clock
	player.score += (pace - 12.0) * (1.5 + 4.5 * slip) * (1.0 + player.chain / 4.0) * P.TICK


## Drivers in their current order.
func standings() -> Array[Player]:
	var out: Array[Player] = []
	for player in players:
		if player.sim:
			out.append(player)
	var drift := mode() == "drift"
	out.sort_custom(func(a: Player, b: Player) -> bool:
		if drift:
			return a.score > b.score if a.score != b.score else a.id < b.id
		if a.finish > 0.0 or b.finish > 0.0:
			return a.finish > 0.0 and (b.finish == 0.0 or a.finish < b.finish)
		return a.progress > b.progress if a.progress != b.progress else a.id < b.id)
	return out


func _end_race() -> void:
	phase = P.Phase.RESULTS
	phase_end = tick + roundi(RESULT_SECONDS / P.TICK)
	results.clear()
	var order := standings()
	var w := P.Writer.new(P.RESULTS, 256)
	w.u8(rules.mode)
	w.u8(rules.track)
	w.u8(order.size())
	for i in order.size():
		var player := order[i]
		var classified := player.finish > 0.0 or (mode() == "drift" and player.score > 0.0)
		var points: int = POINTS[i] if classified and i < POINTS.size() and order.size() > 1 else 0
		player.points = mini(65535, player.points + points)
		results.append({"id": player.id, "name": player.name, "time": player.finish, "score": int(player.score), "points": points})
		w.u8(player.id)
		w.text(player.name)
		w.f32(player.finish)
		w.u32(int(player.score))
		w.u8(points)
	_send_all(w)
	_send_room()
	_roster_dirty = true
	if not results.is_empty():
		note("Race over. Winner: %s" % results[0].name)
