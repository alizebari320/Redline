extends RefCounted
## Multiplayer inside the whole game: menu pages, the road, screens and leaving no trace.
## A second driver joins the hosted game over 127.0.0.1.

const P = preload("res://net/protocol.gd")
const Client = preload("res://net/client.gd")
const Link = preload("res://net/enet_client.gd")
const Field = preload("res://net/text_field.gd")

var t
var game
var online
var guest: Client
var gas := 1.0


func key(code: Key, letter: int = 0) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.unicode = letter
	event.pressed = true
	game.get_viewport().push_input(event)


func until(ready: Callable, frames: int = 400) -> bool:
	for i in frames:
		await t.physics_frame
		if guest:
			guest.poll(P.TICK)
			guest.drive({"gas": gas})
		if ready.is_valid() and ready.call(): return true
		if i % 4 == 0: OS.delay_msec(1) # sockets live in real time
	return not ready.is_valid()


## Everything but the streamed scenery, which depends on where the car has been.
func nodes() -> int:
	return game.find_children("*", "", true, false).size() - game.module("streamer").find_children("*", "", true, false).size()


func run(harness) -> void:
	t = harness
	_text()
	game = await t.launch()
	if game == null: return
	online = game.module("online")
	# Streets and patrols appear with the first drive; count after that.
	game.command("free")
	await until(Callable(), 10)
	game.back_to_menu()
	await until(Callable(), 3)
	var children: int = nodes()
	await _pages()
	await _roam()
	await _race()
	await _leaving(children)
	await t.close(game)


func _text() -> void:
	var online_script = load("res://net/online.gd")
	for case: Array in [["192.168.1.4", ["192.168.1.4", P.PORT]], ["pc.lan:3000", ["pc.lan", 3000]], ["[fe80::1]:99", ["fe80::1", 99]], ["::1", ["::1", P.PORT]],
			["", []], ["a b", []], ["host:99999", []], ["host:x", []], ["[::1", []]]:
		t._check(online_script.parse_address(case[0]) == case[1], "address '%s'" % case[0])
	var field := Field.new("ab", 4)
	field.begin()
	for letter in "cdef":
		var event := InputEventKey.new()
		event.pressed = true
		event.unicode = letter.unicode_at(0)
		field.input(event)
	t._check(field.text == "abcd", "typing stops at the limit")
	var escape := InputEventKey.new()
	escape.pressed = true
	escape.keycode = KEY_ESCAPE
	t._check(field.input(escape) == "cancelled" and field.text == "ab", "escape restores the text")


func _pages() -> void:
	t._check(not online.connected() and online.server == null and online.scanner == null, "nothing is opened before the player asks")
	game.command("page:multiplayer")
	await until(Callable(), 2)
	t._check(game.game_state == "multiplayer", "the online page opens")
	game.interface._activate("name")
	for i in 20: key(KEY_BACKSPACE)
	for letter in "Zoé": key(KEY_NONE, letter.unicode_at(0))
	key(KEY_ENTER)
	t._check(online.memory().name == "Zoé" and game.game_state == "multiplayer", "typing a name does not trigger the menu")
	game.interface._activate("page:online_host")
	await until(Callable(), 2)
	game.interface._activate("open") # this computer only
	game.interface._activate("port")
	for i in 5: key(KEY_BACKSPACE)
	var finder := UDPServer.new()
	finder.listen(0, "127.0.0.1")
	var port := finder.get_local_port()
	finder.stop()
	for letter in str(port): key(KEY_NONE, letter.unicode_at(0))
	key(KEY_ENTER)
	game.interface._activate("host")
	t._check(online.hosting() and online.server.port == port, "hosting from the menu")


## Above 60 frames a second the other cars have to be drawn between their steps as well.
func _glides() -> void:
	var other = online._build({"look": P.default_look(), "name": "Mover"})
	var node: Node3D = other.node
	var remote := Client.Remote.new()
	remote.pos = game.player.pos
	online._pose(other, remote, P.TICK, 0.0)
	await t.process_frame
	t._check(node.get_global_transform_interpolated().origin.distance_to(node.position) < 0.01, "a new car appears in its place, not on the way there")
	t._check(node.is_physics_interpolated() and not node.get_child(0).is_physics_interpolated(), "its moving parts are not smoothed twice")
	var rate := Engine.physics_ticks_per_second
	Engine.physics_ticks_per_second = 10 # many frames for every step
	var between := 0
	var frame := Engine.get_physics_frames()
	var last := node.position
	for i in 40:
		await t.process_frame
		if Engine.get_physics_frames() != frame:
			frame = Engine.get_physics_frames()
			last = node.position
			remote.pos += Vector2(0, -1.0)
			online._pose(other, remote, P.TICK, 0.0)
		var seen := node.get_global_transform_interpolated().origin
		between += int(seen.distance_to(last) > 0.05 and seen.distance_to(node.position) > 0.05)
	Engine.physics_ticks_per_second = rate
	t._check(between > 10, "other cars are drawn between steps (%d of 40 frames)" % between)
	node.free()


func _roam() -> void:
	t._check(await until(func(): return online.client.sim != null and game.game_state == "drive"), "free roam starts by itself")
	guest = Client.new(game.roads, Link.new())
	var look := P.default_look()
	look.car = 6
	look.custom = P.Dress.clean(6, {"finish": 2, "spoiler": 1, "number": 12})
	guest.open("127.0.0.1", online.server.port, "Guest", look)
	t._check(await until(func(): return guest.sim != null and online._others.size() == 1), "a guest appears on the road")
	t._check(online.client.manages() and not guest.manages(), "the host manages the game")
	Input.action_press("throttle")
	var from: Vector2 = game.player.pos
	await until(Callable(), 150)
	Input.action_release("throttle")
	var truth = online.room.find(online.client.id).sim
	t._check(game.player.pos.distance_to(from) > 15.0 and game.player.pos.distance_to(truth.pos) < 8.0, "the car drives where the server says (%.1f m apart)" % game.player.pos.distance_to(truth.pos))
	var other = online._others.values()[0]
	t._check(other.node.visible and Vector2(other.node.position.x, other.node.position.z).distance_to(online.room.find(guest.id).sim.pos) < 12.0, "the other car is drawn near its place")
	t._check(other.label.text == "Guest" and other.look.car == 6 and other.look.custom.number == 12, "with its name, body and parts")
	t._check(game.activity.rivals.size() == 1, "and on the minimap")
	truth.damage = 0.65
	truth.zones[0] = 0.8
	t._check(await until(func(): return game.player.damage > 0.5, 60), "server damage reaches the driver")
	key(KEY_G)
	t._check(game.player.damage == 0.0 and online.client.sim.damage == 0.0, "repair reaches the predicted car immediately")
	await until(Callable(), 30)
	t._check(truth.damage == 0.0 and truth.zones[0] == 0.0 and game.player.damage == 0.0, "server and driver keep the repair after synchronization")
	await _glides()
	guest.say("hello there")
	t._check(await until(func(): return "Guest: hello there" in online.client.chat), "chat arrives")
	key(KEY_ENTER)
	await until(Callable(), 2)
	t._check(game.game_state == "lobby", "Enter opens the lobby while driving")
	game.interface._activate("chat")
	for letter in "hi": key(KEY_NONE, letter.unicode_at(0))
	key(KEY_ENTER)
	t._check(await until(func(): return "Zoé: hi" in guest.chat), "chat is sent")
	game.interface._activate("drive")
	await until(Callable(), 3)
	t._check(game.game_state == "drive", "and back to the road")
	game.pause_drive()
	await until(Callable(), 60)
	t._check(online.client.online() and game.game_state == "pause", "pausing keeps the connection")
	game.command("restart")
	await until(Callable(), 3)
	t._check(game.game_state == "drive" and game.countdown == 0.0 and online.client.online(), "restart returns to the road at once")


func _race() -> void:
	var credits: int = game.profile.credits
	var stats := [game.profile.wins, game.profile.career]
	key(KEY_ENTER)
	game.interface._activate("mode")
	t._check(await until(func(): return online.client.mode() == "race" and online.client.phase == P.Phase.LOBBY), "the host changes the mode")
	await until(Callable(), 3)
	t._check(game.game_state == "lobby" and online._others.is_empty() and guest.sim == null, "everybody returns to the lobby")
	guest.set_ready(true)
	game.interface._activate("ready")
	t._check(await until(func(): return online.client.players.all(func(p): return p.flags & P.IS_READY)), "ready state is shown")
	await until(Callable(), 3)
	game.interface._activate("start")
	t._check(await until(func(): return online.client.phase == P.Phase.COUNTDOWN and game.game_state == "drive", 900), "the host starts the race")
	await until(Callable(), 5)
	t._check(online.client.countdown() > 1.0 and game.activity.target.is_finite(), "countdown and first gate are shown")
	var still: Vector2 = game.player.pos
	Input.action_press("throttle")
	await until(Callable(), 30)
	t._check(game.player.pos.distance_to(still) < 0.05, "no early start")
	t._check(await until(func(): return online.client.race_clock() > 1.5, 500), "the race runs")
	t._check(game.player.pos.distance_to(still) > 5.0, "the car starts")
	Input.action_release("throttle")
	var state := {}
	game.activity.hud(state)
	t._check(state.mode == "race" and game.activity.total == 2 and "GATE" in game.activity.info, "race HUD")
	for player in online.room.players:
		player.finish = 30.0 + player.id
	t._check(await until(func(): return game.game_state == "lobby" and online.client.results.size() == 2, 900), "results return to the lobby")
	t._check(game.profile.credits == credits and [game.profile.wins, game.profile.career] == stats, "online races do not touch the career")


func _leaving(children: int) -> void:
	guest.close()
	t._check(await until(func(): return online.room.players.size() == 1), "a guest can leave")
	guest = null
	game.interface._activate("leave")
	await until(Callable(), 5)
	t._check(not online.connected() and not online.hosting() and game.game_state == "multiplayer", "the host closes the game")
	game.back_to_menu()
	# Join something that is not there.
	online.join("127.0.0.1", 9, "")
	game.command("page:lobby")
	t._check(await until(func(): return not online.connected(), 600), "a missing server is reported")
	await until(Callable(), 3)
	t._check(game.game_state == "multiplayer" and online.client == null, "and the lobby closes")
	# Offline play is untouched, and hosting twice leaves nothing behind.
	for i in 2:
		online.host("Again", "", 4, false, 0)
		await until(func(): return game.game_state == "drive" and online.client.sim != null)
		game.pause_drive()
		game.command("menu")
		await until(Callable(), 3)
		t._check(not online.connected() and not online.hosting() and game.game_state == "menu", "leaving to the menu ends the session")
	game.command("free")
	await until(Callable(), 10)
	t._check(game.mode == "free" and game.game_state == "drive" and game.activity == null and not online._preview.active, "free drive works afterwards")
	game.back_to_menu()
	await until(Callable(), 3)
	t._check(nodes() < children + 60, "no nodes are left behind (%d, %d before)" % [nodes(), children])
