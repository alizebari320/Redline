extends "res://missions/mode.gd"
## Drives the local car from net/client.gd and shows the race the server is running.
## The server decides when a race ends and reports the final standings.

const Badini = preload("res://core/badini.gd")
const P = preload("res://net/protocol.gd")
const Markers = preload("res://event_markers.gd")
const Sim = preload("res://vehicles/vehicle_sim.gd")

var online # net/online.gd
var watching := -1

var _markers: Markers
var _gate := -1
var _damage := 0.0
var _repair_pending := false
var _guide := 0.0
var _model := {}


func setup(owner) -> void:
	super(owner)
	_markers = Markers.new()
	add_child(_markers)
	_markers.setup(game.roads)


func start(id: String) -> void:
	cancel()
	super(id)
	online = game.module("online")
	if not online.connected():
		_nowhere.call_deferred()
		return
	online.sky()
	dress()
	_mirror()


func _nowhere() -> void:
	if mode:
		game.back_to_menu()
		game.command("page:multiplayer")


func cancel() -> void:
	super()
	watching = -1
	_gate = -1
	_damage = 0.0
	_repair_pending = false
	_guide = 0.0
	_model = {}
	if _markers:
		_markers.clear()


## The local car uses what the server allows, which may differ from the garage.
func dress(again: bool = false) -> void:
	var look: Dictionary = online.client.me().get("look", online.client.look)
	if look == _model and not again:
		return
	_model = look
	P.prepare(game.player.sim, look, online.client.rules.upgrades == 0, game.roads)


## Repair the predicted car immediately and send the same action to the server.
func repair_car() -> void:
	var client = online.client if online else null
	if not client or not client.sim:
		return
	client.sim.repair()
	_damage = 0.0
	_repair_pending = true
	_mirror()
	game.toast("Good as new")


func step(dt: float, night: float) -> void:
	var client = online.client if online else null
	if client == null or mode.is_empty():
		return
	dress()
	if client.sim:
		var shift := int(Input.is_action_just_pressed("shift_up")) - int(Input.is_action_just_pressed("shift_down"))
		var controls: Dictionary = game._controls()
		controls.shift = shift
		controls.repair = _repair_pending
		var before: int = client.tick
		client.drive(controls)
		# The client may skip a tick to stay in sync. Keep the press until it advances.
		if client.tick != before: _repair_pending = false
	elif client.online():
		_watch(client)
	# main.gd has already announced a crash into a wall; a hit by another car only shows here.
	var known: float = game.player.damage
	_mirror()
	if client.sim and client.sim.damage > maxf(known, _damage) + 0.015:
		game.camera.shake = minf(0.38, (client.sim.damage - _damage) * 2.0)
		game.effects.cue("crash")
	_damage = client.sim.damage if client.sim else 0.0
	online.show_others(dt, night)
	_race(client, dt)


## Show the predicted car, with corrections smoothed over a few frames.
func _mirror() -> void:
	var client = online.client
	var sim = game.player.sim
	if client.sim:
		sim.restore(client.sim.snapshot())
		sim.pos += client.offset
		sim.yaw += client.offset_yaw
	game.player._update_pose()


## Spectators ride behind another car; steering left or right changes the car.
func _watch(client) -> void:
	var ids: Array = client.remotes.keys()
	if ids.is_empty():
		return
	ids.sort()
	var turn := int(Input.is_action_just_pressed("steer_right")) - int(Input.is_action_just_pressed("steer_left"))
	if watching not in ids or turn:
		watching = ids[posmod(maxi(0, ids.find(watching)) + turn, ids.size())]
		game.camera.snap()
	var remote = client.remotes[watching]
	if not remote.pos.is_finite():
		return
	var sim = game.player.sim
	sim.pos = remote.pos
	sim.yaw = remote.yaw
	sim.velocity = Vector2.ZERO
	sim.speed = remote.speed * 3.6
	sim.damage = 0.0


func spectating() -> bool:
	return online != null and online.client != null and online.client.sim == null


func _process(_dt: float) -> void:
	# The camera shows our own car again every frame; hide it while watching somebody.
	if not mode.is_empty() and online and is_instance_valid(game.body) and spectating():
		game.body.hide()


func recover() -> bool:
	if online and online.client:
		online.client.respawn()
	return true


func _race(client, dt: float) -> void:
	rivals.clear()
	for remote in client.remotes.values():
		if remote.pos.is_finite():
			rivals.append(remote.pos)
	clock = client.race_clock()
	var course = client.course
	total = maxi(1, client.standings.size())
	rank = 1
	var mine := {}
	for i in client.standings.size():
		if client.standings[i].id == (client.id if client.sim else watching):
			rank = i + 1
			mine = client.standings[i]
	if course == null:
		target = Vector2.INF
		if not route.is_empty():
			route = PackedVector2Array()
		info = _roaming(client)
		return
	if client.mode() == "drift":
		var left := maxf(0.0, (client.phase_end - client.tick) * P.TICK)
		info = "%d PTS   %d s LEFT" % [mine.get("score", 0), ceili(left)]
	elif mine.get("finish", 0.0) > 0.0:
		info = "FINISHED   %.2f s" % mine.finish
	else:
		var gates: int = course.gates.size()
		var next: int = mine.get("next", 0)
		var laps: int = client.rules.laps if course.loop else 1
		info = ("LAP %d/%d   " % [mini(next / gates + 1, laps), laps] if laps > 1 else "") + "GATE %d/%d" % [next % gates + 1, gates]
		_show_gate(course, next, gates * laps)
	if client.recovering():
		info = "RECONNECTING"
	elif spectating() and watching >= 0:
		info = "WATCHING %s   " % Badini.raw(client.find(watching).get("name", "")) + info
	_guide -= dt
	if _guide <= 0.0:
		_guide = 0.15
		_show_way(course)


func _roaming(client) -> String:
	if client.recovering():
		return "RECONNECTING"
	if spectating() and watching >= 0:
		return "WATCHING %s" % Badini.raw(client.find(watching).get("name", ""))
	var count: int = client.players.filter(func(p): return p.flags & P.IS_OFFLINE == 0).size()
	return "%d DRIVER%s ONLINE" % [count, "" if count == 1 else "S"]


func _show_gate(course, next: int, all: int) -> void:
	if next == _gate:
		return
	if _gate >= 0 and next > _gate:
		game.effects.cue("tick")
	_gate = next
	var s: float = course.gates[next % course.gates.size()]
	target = course.at(s)
	_markers.gate(target, course.forward(s), 0, next == all - 1, false)


func _show_way(course) -> void:
	var gate: int = maxi(0, _gate) % course.gates.size()
	var from: float = course.gates[gate - 1] if gate > 0 else 0.0
	var s: float = course.project(game.player.pos, from, course.gates[gate])
	var path := PackedVector2Array([game.player.pos])
	for i in course.points.size():
		if course.meters[i] > s:
			path.append(course.points[i])
	route = path
	var arrows := PackedVector2Array()
	var at := ceilf((s + 5.0) / 18.0) * 18.0
	while arrows.size() < 2 * Markers.ARROW_COUNT and (course.loop or at < course.length - 3.0):
		arrows.append(course.at(at))
		arrows.append(course.forward(at))
		at += 18.0
	_markers.arrows(arrows)


func hud(state: Dictionary) -> void:
	var client = online.client if online else null
	if client == null:
		return
	state.mode = client.mode() if client.mode() != "roam" else "online"
	state.countdown = client.countdown()
	state.clock = clock
