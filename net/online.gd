extends "res://core/module.gd"
## Multiplayer inside the game: hosting, joining, the other cars and when to show which
## screen. Nothing here runs, and no socket is opened, until the player asks for it.
## Menu entry point: game.command("page:multiplayer").

const Badini = preload("res://core/badini.gd")
const P = preload("res://net/protocol.gd")
const Room = preload("res://net/room.gd")
const Client = preload("res://net/client.gd")
const Server = preload("res://net/enet_server.gd")
const Link = preload("res://net/enet_client.gd")
const Discovery = preload("res://net/discovery.gd")
const Preview = preload("res://replay/preview.gd")
const Cars = preload("res://cars.gd")
const Dress = preload("res://vehicles/customization.gd")
const Glide = preload("res://vehicles/glide.gd")
const ID := "online"

class Other:
	var node: Node3D
	var label: Label3D
	var look := {}
	var spin := 0.0

var client: Client
var room: Room
var server: Server
var scanner: Discovery.Scanner
var chat_field = null

var _beacon: Discovery.Beacon
var _others := {} # id: Other
var _preview: Preview
var _entered := -1
var _on_road := false
var _moving := false # this module is changing screens itself
var _scan_until := 0.0
var _name_font: Font


func setup(owner) -> void:
	super(owner)
	_preview = Preview.new(game)


## Remembered choices. Results stay out of the career on purpose.
func memory() -> Dictionary:
	var m: Dictionary = game.profile.record("online")
	for key: String in ["name", "address", "room"]:
		if not m.get(key) is String:
			m[key] = {"name": "Driver", "address": "", "room": "Port Azure"}[key]
	return m


func connected() -> bool:
	return client != null and client.state != Client.OFF


func hosting() -> bool:
	return room != null


# --- Host, join, leave ------------------------------------------------------------

## Returns "" or a message. "open" lets the local network in, otherwise only this computer.
func host(title: String, password: String, players: int, open: bool, port: int = P.PORT) -> String:
	leave()
	server = Server.new()
	if server.listen("*" if open else "127.0.0.1", port, P.MAX_PLAYERS + 8, P.CHANNELS) != OK:
		server = null
		return "Port %d is in use. Choose another." % port
	room = Room.new()
	room.name = P.clean(title, 24) if P.clean(title, 24) else "Port Azure"
	room.password = password
	room.rules.max_players = clampi(players, 2, P.MAX_PLAYERS)
	var saved: Variant = memory().get("bans")
	if saved is Array:
		for address: Variant in saved:
			if address is String and room.bans.size() < Room.BAN_LIMIT:
				room.bans.append(address)
	room.on_bans = func(bans: Array) -> void: memory().bans = bans.duplicate()
	room.setup(game.roads, server)
	if open:
		_beacon = Discovery.Beacon.new()
		_beacon.start()
	return join("127.0.0.1", server.port, password, room.owner_key)


func join(address: String, port: int, password: String, key := PackedByteArray()) -> String:
	if key.is_empty():
		leave()
	client = Client.new(game.roads, Link.new())
	client.closed.connect(_closed)
	client.noticed.connect(func(text: String) -> void: game.toast(text))
	client.said.connect(func(who: String, text: String) -> void: game.toast(Badini.raw("%s: %s" % [who, text]), 5.0))
	client.raced.connect(_raced)
	var problem := client.open(address, port, memory().name, P.look_from(game.profile), password, false, key)
	if problem:
		leave()
	return problem


## "host", "host:port" or "[v6]:port". Returns [address, port] or [] when it makes no sense.
static func parse_address(text: String) -> Array:
	text = text.strip_edges()
	var port := P.PORT
	if text.begins_with("["):
		var end := text.find("]")
		if end < 0:
			return []
		if text.substr(end + 1).begins_with(":"):
			port = text.substr(end + 2).to_int()
		text = text.substr(1, end - 1)
	elif text.count(":") == 1:
		port = text.get_slice(":", 1).to_int()
		text = text.get_slice(":", 0)
	if text.is_empty() or text.contains(" ") or port < 1 or port > 65535:
		return []
	return [text, port]


func leave() -> void:
	if client:
		client.close()
		client = null
	if room:
		room.close()
		room = null
		server = null
	if _beacon:
		_beacon.stop()
		_beacon = null
	_entered = -1
	_on_road = false
	_clear_world()


func _closed(text: String) -> void:
	game.toast(text, 6.0)
	var driving: bool = game.activity != null and game.mode == ID
	leave.call_deferred()
	if driving or game.game_state == "lobby":
		_show.call_deferred("multiplayer")


## The app is about to stop running, without another frame. Menus change when it returns.
func background() -> void:
	if not connected():
		return
	var driving: bool = game.activity != null and game.mode == ID
	client.close()
	if driving or game.game_state == "lobby":
		_closed("The online game ended while the app was in the background")
	else:
		leave()
		game.toast("The online game ended while the app was in the background", 6.0)


func _raced(results: Array) -> void:
	var m := memory()
	for i in results.size():
		if results[i].id == client.id and results.size() > 1:
			m.races = int(m.get("races", 0)) + 1
			m.wins = int(m.get("wins", 0)) + int(i == 0 and (results[i].time > 0.0 or results[i].score > 0))


# --- Finding local games ------------------------------------------------------------

func scan() -> void:
	if scanner == null:
		scanner = Discovery.Scanner.new()
	if scanner.start(["255.255.255.255", "127.0.0.1"], P.DISCOVERY_PORT, P.fingerprint(game.roads)):
		_scan_until = 2.0
	else:
		game.toast("Cannot search this network")


# --- Every step, in every screen ------------------------------------------------------

func _physics_process(dt: float) -> void:
	if room:
		room.step(dt)
		if _beacon:
			_beacon.poll(room, server.port)
	if _scan_until > 0.0:
		_scan_until -= dt
		scanner.poll()
		if _scan_until <= 0.0:
			scanner.stop()
	if client:
		client.poll(dt)
	if client:
		_follow_phase()


## Bring up the road or the lobby when the server changes phase.
func _follow_phase() -> void:
	if not client.online() or _moving:
		return
	var racing: bool = client.phase in [P.Phase.COUNTDOWN, P.Phase.RUNNING]
	var driving: bool = game.activity != null and game.mode == ID
	if racing and _entered != client.go_tick and (client.sim != null or client.spectator or not client.remotes.is_empty()):
		_entered = client.go_tick
		enter()
	elif not racing and driving:
		_show("lobby")


## Go to the road. The server's countdown replaces the game's own.
func enter() -> void:
	_moving = true
	game.start_mode(ID)
	game.countdown = 0.0
	game._screen("drive")
	_moving = false
	_on_road = true


## Leave the road for a menu page while staying connected.
func _show(page: String) -> void:
	_moving = true
	_on_road = false
	if game.game_state != "menu":
		game.back_to_menu()
	_clear_world()
	game.command("page:" + page)
	_moving = false


func state_changed(state: String) -> void:
	# "Save and exit to menu" while driving ends the session; the lobby alone does not.
	if state == "menu" and not _moving and _on_road and connected():
		_on_road = false
		leave()
		game.toast("You left the online game")
	# "Restart" from the pause menu: there is no private countdown online.
	if state == "countdown" and game.mode == ID and not _moving and connected():
		enter.call_deferred()
	if state != "drive" and state != "pause":
		for other: Other in _others.values():
			other.node.visible = state in ["photo", "lobby"] and game.mode == ID


func reset_drive() -> void:
	if game.mode != ID:
		_clear_world()


func settings_changed(_settings: Dictionary) -> void:
	if _preview.active:
		sky()
	# The server's rules apply to the car, not the driver's own damage and fuel settings.
	if game.activity and game.mode == ID:
		game.activity.dress(true)


# --- The world as the server describes it ------------------------------------------------

func sky() -> void:
	_preview.show(client.rules.time, client.rules.weather)


func _clear_world() -> void:
	if _preview:
		_preview.restore()
	for id: int in _others.keys():
		_drop(id)


func _drop(id: int) -> void:
	_others[id].node.queue_free()
	_others.erase(id)


func replay_cars() -> Array:
	return _others.values().map(func(other: Other) -> Node3D: return other.node)


## Place every other car. Called once per step while the road is visible.
func show_others(dt: float, night: float) -> void:
	for id: int in _others.keys():
		if not client.remotes.has(id):
			_drop(id)
	for remote: Client.Remote in client.remotes.values():
		var entry := client.find(remote.id)
		if entry.is_empty() or not remote.pos.is_finite():
			continue
		var other: Other = _others.get(remote.id)
		if other == null or other.look != entry.look:
			if other:
				_drop(remote.id)
			other = _build(entry)
			_others[remote.id] = other
		_pose(other, remote, dt, night)
		other.label.modulate.a = 0.4 if entry.flags & P.IS_OFFLINE else 1.0


func _build(entry: Dictionary) -> Other:
	var other := Other.new()
	other.look = entry.look
	var look: Dictionary = entry.look
	other.node = Dress.build(look.car, look, look.paint)
	other.node.set_meta("look", {"car": look.car, "paint": look.paint, "wheel": look.wheel, "wing": look.wing, "custom": look.custom}) # for replays
	add_child(other.node)
	other.label = Label3D.new()
	other.label.text = entry.name
	other.label.font = game.interface.bold
	other.label.font_size = 40
	other.label.outline_size = 12
	other.label.pixel_size = 0.0011
	other.label.fixed_size = true
	other.label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	other.label.position.y = 2.1
	other.label.visibility_range_end = 160.0
	other.node.add_child(other.label)
	Glide.start(other.node)
	return other


func _pose(other: Other, remote: Client.Remote, dt: float, night: float) -> void:
	var roads = game.roads
	var half := Vector2(-sin(remote.yaw), -cos(remote.yaw)) * 1.32
	var front: float = roads.altitude(remote.pos + half)
	var rear: float = roads.altitude(remote.pos - half)
	var hidden := not other.node.visible
	other.node.visible = true
	Glide.move(other.node, Vector3(remote.pos.x, maxf(roads.altitude(remote.pos), (front + rear) * 0.5), remote.pos.y), Vector3(atan2(front - rear, 2.64), remote.yaw, 0.0))
	if hidden: other.node.reset_physics_interpolation()
	other.spin = fmod(other.spin + remote.speed * dt / 0.335 * (-1.0 if remote.flags & P.REVERSING else 1.0), TAU)
	Cars.suspend(other.node, 0.0, remote.roll, 0.0)
	Cars.animate(other.node, other.spin, remote.steer, remote.flags & P.BRAKING != 0, night > 0.05 or game.climate.wet > 0.0, -1.0, remote.flags & P.BOOSTING != 0)


# --- Chat while driving -----------------------------------------------------------------

func _input(event: InputEvent) -> void:
	if client and game.game_state == "drive" and game.mode == ID and event is InputEventKey and event.pressed and not event.echo \
			and event.keycode in [KEY_ENTER, KEY_KP_ENTER]:
		get_viewport().set_input_as_handled()
		game.command("page:lobby")


func before_save() -> void:
	if client and client.online() and client.phase == P.Phase.LOBBY:
		refresh_look()


## The garage was visited: tell the server what we drive now.
func refresh_look() -> void:
	var look := P.look_from(game.profile)
	if client and client.online() and look != client.look:
		client.change_look(look)
