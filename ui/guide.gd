extends "res://core/module.gd"
## Route guidance in free drive: a line with the next street, the distance left and
## the time, plus two notes before each turn (rising for right, falling for left).

const Badini = preload("res://core/badini.gd")
const SOON := 7.0 # seconds before a corner

var turn := 0 # -1 left, 0 straight on, 1 right, 2 turn around
var distance := 0.0
var street := ""
var eta := 0.0
var _said := 0
var _last := INF
var _pace := 14.0 # m/s, smoothed
var _wait := 0.0


func reset_drive() -> void:
	_said = 0
	_last = INF
	_pace = 14.0
	_wait = 0.0
	turn = 0


func active() -> bool:
	return game.activity == null and game.nav.target.is_finite() and game.nav.route.size() > 1


func drive_step(dt: float) -> void:
	_pace = lerpf(_pace, clampf(game.player.speed / 3.6, 8.0, 60.0), 1.0 - exp(-dt * 0.12))
	_wait -= dt
	if not active():
		_said = 0
		_last = INF
		return
	if _wait > 0.0:
		return
	_wait = 0.15
	look(game.player.pos, game.player.yaw, game.nav.route)
	eta = game.nav.distance / _pace
	var mode: int = game.profile.settings.guidance
	if distance > _last + 30.0 or turn == 0:
		_said = 0
	_last = distance
	if mode == 0 or turn == 0 or turn == 2 or _said > 0 or distance > maxf(45.0, game.player.speed / 3.6 * SOON) or distance < 6.0:
		return
	_said = 1
	game.effects.cue("right" if turn > 0 else "left")
	if mode == 2:
		game.module("career").speak("gps", instruction())


## Find the next real corner on a route.
func look(pos: Vector2, yaw: float, route: PackedVector2Array) -> void:
	turn = 0
	street = ""
	distance = 0.0
	var way := Vector2.UP.rotated(-yaw)
	var from := pos
	var heading := Vector2.ZERO
	for i in range(1, route.size()):
		var leg := route[i] - from
		if leg.length() < 1.0:
			continue
		if heading == Vector2.ZERO:
			if absf(way.angle_to(leg)) > 2.2:
				turn = 2
				return
		elif absf(heading.angle_to(leg)) > 0.70:
			turn = 1 if heading.angle_to(leg) > 0.0 else -1
			street = game.roads.road_name(game.roads.segment_at(from + leg.limit_length(30.0)))
			return
		heading = leg
		distance += leg.length()
		from = route[i]


func far(metres: float) -> String:
	if game.profile.settings.units == 1:
		return "%.1f mi" % (metres / 1609.0) if metres > 320.0 else "%d ft" % (roundi(metres * 3.281 / 50.0) * 50)
	return "%.1f km" % (metres / 1000.0) if metres >= 1000.0 else "%d m" % (roundi(metres / 10.0) * 10)


func instruction() -> String:
	if Badini.enabled:
		return "پشتی %s بزڤڕە %s%s" % [far(distance), "ڕاستێ" if turn > 0 else "چەپێ", " • " + street if street else ""]
	return "Turn %s in %s%s." % ["right" if turn > 0 else "left", far(distance), " onto " + street if street else ""]


func hud(state: Dictionary) -> void:
	var segment: int = game.player.sim.segment
	if segment >= 0 and game.activity == null and game.roads.road_class(segment) != "circuit":
		var limit: float = game.roads.speed_limit(segment)
		state.limit = roundi(limit / 1.609 / 5.0) * 5 if state.mph else roundi(limit)
		state.speeding = game.player.speed > limit * 1.08
	if active():
		var ahead := "Turn around" if turn == 2 else "Straight on"
		if turn in [-1, 1]:
			ahead = street if street else ["Left turn", "", "Right turn"][turn + 1]
		state.guide = ("%s   /   %s   /   %d خولەک" if Badini.enabled else "%s   /   %s   /   %d min") % [Badini.localize(ahead), far(game.nav.distance), maxi(1, roundi(eta / 60.0))]
		state.info = ""
