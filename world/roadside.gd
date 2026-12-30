extends "res://core/module.gd"
## What happens beside the road in free drive: speed cameras, roadworks, breakdowns
## and minor crashes. Hands the slow zones to traffic and keeps the standing
## vehicles solid. Listed after ui/guide.gd, so a temporary limit replaces its sign.

const Cameras = preload("res://world/speed_cameras.gd")
const Works = preload("res://world/roadworks.gd")
const Incidents = preload("res://world/incidents.gd")
const MARKS := 420.0 # metres shown on the round map

var cameras := Cameras.new()
var works := Works.new()
var incidents := Incidents.new()

var _open := false
var _drives := 0
var _bodies: Array = []
var _marks: Array = []
var _look := 0.0
var _clock := 0.0


func setup(owner) -> void:
	game = owner
	for part: Node3D in [cameras, works, incidents]:
		add_child(part)
	cameras.setup(game)
	works.setup(game)
	incidents.setup(game, works.beacon)
	_share()


## An event of any kind has the roads to itself.
func reset_drive() -> void:
	_drives += 1
	_open = game.activity == null and game.mode == "free"
	cameras.clear()
	works.open(_open)
	incidents.restart(7100 + _drives)
	_look = 0.0
	_marks.clear()
	_share()


func _share() -> void:
	var zones: Array = []
	_bodies.clear()
	if _open:
		for site in works.sites:
			zones.append(site.zone)
			_bodies.append_array(site.plant)
		if incidents.kind != "":
			zones.append(incidents.zone)
			_bodies.append_array(incidents.bodies)
	game.traffic.parked = _bodies
	game.traffic.set_zones(zones)


func drive_step(dt: float) -> void:
	if not _open:
		return
	_clock += dt
	cameras.step(dt)
	works.step(dt)
	if incidents.step(dt, game.traffic.heat > 0):
		_share()
	for body in _bodies:
		_contact(body, dt)
	_look -= dt
	if _look <= 0.0:
		_look = 0.7
		_marks.clear()
		for place: Dictionary in places():
			if place.road.distance_squared_to(game.player.pos) < MARKS * MARKS:
				_marks.append(place)


## A standing vehicle gives way for nobody.
func _contact(body, dt: float) -> void:
	body.cooldown = maxf(0.0, body.cooldown - dt)
	var player = game.player
	if body.pos.distance_squared_to(player.pos) > 100.0 or absf(player.position.y - body.height) > 3.0:
		return
	var separation: Vector2 = player.sim.overlap(body.pos, body.heading, body.arm)
	if separation.is_zero_approx():
		return
	var normal := separation.normalized()
	var closing: float = -player.velocity.dot(normal)
	if closing > 0.5 and body.cooldown <= 0.0:
		body.cooldown = 0.7
		player.impact(normal, minf(42.0, closing * 0.9))
	player.separate(separation, Vector2.ZERO)


func frame(_dt: float) -> void:
	if not _open:
		return
	works.beacon.emission_energy_multiplier = 7.0 if fmod(_clock, 0.8) < 0.4 else 0.05
	incidents.show_lights(game.climate.night)


func hud(state: Dictionary) -> void:
	if not _open:
		return
	state.places = state.get("places", []) + _marks
	if not state.has("limit"):
		return
	for zone in game.traffic.zones:
		var limit: float = zone.posted(game.player.pos, game.player.velocity, game.player.position.y) * 3.6
		# Only the works carry a sign; a breakdown just makes people careful.
		if zone != incidents.zone and limit < INF:
			state.limit = roundi(limit / 1.609 / 5.0) * 5 if state.mph else roundi(limit)
			state.speeding = game.player.speed > limit * 1.08


## Markers for the map page, the satnav and the round map.
func places() -> Array:
	return cameras.places() + (works.places() if _open else [])
