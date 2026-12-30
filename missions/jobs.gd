extends "res://missions/roam_mode.gd"
## Taxi and delivery work. Taxi: one fare after another, paid by speed and by
## comfort. Delivery: a full van of parcels, dropped in any order you like.

const PASSENGERS := [
	["Mrs. Abara", "No rush, dear. But also, do hurry."],
	["Leo", "Movie starts in four minutes. I have the snacks."],
	["Dr. Winslow", "Smoothly, please. I am carrying a very old vase."],
	["Pip and Pop", "Can you do the thing with the handbrake? No? Aww."],
	["Constance", "Take the coast. I want to see the lights."],
	["Hugo", "If anyone asks, you never saw me. I am late for work."],
	["Anneli", "I will tip well if the coffee stays in the cup."],
	["Old Barto", "I drove these streets when they were gravel."],
]
const CARGO := ["Glass lanterns", "Wedding cake", "Record collection", "Aquarium pump", "Ceramic tiles", "Theatre masks"]

## Every trip has the same price. Priced by distance, a shift of three short trips
## could not reach gold however well it was driven.
const FARE := 440.0

var _earned := 0.0
var _comfort := 1.0
var _aboard := false
var _person: Array = []
var _served := 0
var _fares := 3
var _patience := 0.0
var _distance := 0.0
var _drops := PackedVector2Array()
var _limit := 0.0
var _cargo := ""
var _speed_before := 0.0
var _order: Array = []


func cancel() -> void:
	super()
	_earned = 0.0
	_comfort = 1.0
	_aboard = false
	_person = []
	_served = 0
	_patience = 0.0
	_distance = 0.0
	_drops = PackedVector2Array()
	_limit = 0.0
	_cargo = ""
	_speed_before = 0.0
	_order = []


func _begin() -> void:
	_stand(options.get("from", game.SPAWN))
	if mode == "taxi":
		_fares = int(options.get("fares", 3))
		_order = range(PASSENGERS.size())
		for i in range(_order.size() - 1, 0, -1): # shuffled by our own generator, so a seed repeats
			var j := _random.randi_range(0, i)
			var held: int = _order[i]
			_order[i] = _order[j]
			_order[j] = held
		_next_fare()
	else:
		_cargo = CARGO[_random.randi_range(0, CARGO.size() - 1)]
		var from: Vector2 = _player.pos
		var trip := 0.0
		for i in int(options.get("drops", 4)):
			var p := from
			for attempt in 8: # keep the addresses apart
				p = _somewhere(from, 260.0, 620.0)
				var apart := true
				for other in _drops:
					apart = apart and p.distance_to(other) > 140.0
				if apart:
					break
			trip += route_length(_roads.route(from, p))
			_drops.append(p)
			from = p
		_limit = options.get("limit", trip / 17.0 + _drops.size() * 6.0)
		medals = [_limit * 0.62, _limit * 0.8, _limit]
		options.unit = "time"
		_nearest_drop()
	_drive(0.0)


func _next_fare() -> void:
	_aboard = false
	_person = PASSENGERS[_order[_served % _order.size()]]
	var p := _somewhere(_player.pos, 150.0, 420.0)
	_go(p, "gold")
	_patience = route_length(_roads.route(_player.pos, p)) / 11.0 + 16.0


func _drive(dt: float) -> void:
	# Hard braking and knocks are what passengers and porcelain both dislike.
	var knock := _new_damage()
	var jolt := absf(_player.speed - _speed_before) / 3.6 / maxf(dt, 0.001) if dt > 0.0 else 0.0
	_speed_before = _player.speed
	if mode == "taxi":
		_taxi(dt, knock, jolt)
	else:
		_delivery(dt, knock)


func _taxi(dt: float, knock: float, jolt: float) -> void:
	_patience -= dt
	if not _aboard:
		info = "PICK UP %s   /   STOP IN THE RING" % str(_person[0]).to_upper()
		if _stopped_at_target(dt):
			_aboard = true
			_comfort = 1.0
			chatter = {"who": _person[0], "text": _person[1]}
			var from: Vector2 = _player.pos
			var p := _somewhere(from, 380.0, 950.0)
			_distance = route_length(_roads.route(from, p))
			_patience = _distance / 15.0 + 14.0
			_go(p, "ice")
			game.effects.cue("select")
		elif _patience <= 0.0:
			_lost("%s TOOK ANOTHER CAB" % str(_person[0]).to_upper())
		return
	info = "TAKE %s HOME   /   DRIVE SMOOTHLY" % str(_person[0]).to_upper()
	if jolt > 13.0:
		_comfort -= dt * minf(0.5, (jolt - 13.0) * 0.03)
	_comfort = maxf(0.0, _comfort - knock * 2.2 - (0.06 if knock > 0.0 else 0.0) - _player.drift * dt * 0.10)
	if _comfort <= 0.0:
		_lost("%s WALKED THE REST" % str(_person[0]).to_upper())
		return
	if _stopped_at_target(dt):
		var haste := clampf(_patience / (_distance / 15.0 + 14.0), 0.0, 1.0)
		var pay := FARE * (0.45 + 0.55 * _comfort) + FARE * haste * 0.8
		_earned += pay
		_served += 1
		game.effects.cue("cash")
		game.toast("Fare   +%d   /   comfort %d%%" % [roundi(pay), roundi(_comfort * 100.0)])
		_advance()
	elif _patience <= -25.0:
		_lost("TOO LATE FOR %s" % str(_person[0]).to_upper())


func _lost(reason: String) -> void:
	game.toast(reason.capitalize())
	game.effects.cue("lose")
	_served += 1
	_advance()


func _advance() -> void:
	if _served < _fares:
		_next_fare()
		return
	judge(_earned, "%d CR IN FARES" % roundi(_earned))
	if won:
		reward = roundi((options.payout * 0.4 + _earned) / 10.0) * 10


func _delivery(dt: float, knock: float) -> void:
	_comfort = maxf(0.0, _comfort - knock * 1.6 - (0.05 if knock > 0.0 else 0.0))
	info = "%s   /   %d TO DELIVER" % [_cargo.to_upper(), _drops.size()]
	if _comfort <= 0.0:
		finish(false, "THE CARGO IS IN PIECES")
		return
	if clock > _limit:
		finish(false, "TOO LATE   /   %d PARCELS LEFT" % _drops.size())
		return
	_guide_time = minf(_guide_time, 0.35)
	if _guide_time <= dt:
		_nearest_drop()
	if _stopped_at_target(dt, 0.8):
		_drops.remove_at(_drops.find(target))
		_served += 1
		game.effects.cue("cash")
		if _drops.is_empty():
			judge(clock, "%.1f s   /   CARGO %d%% INTACT" % [clock, roundi(_comfort * 100.0)])
			reward = roundi(reward * (0.5 + 0.5 * _comfort) / 10.0) * 10
		else:
			_nearest_drop()


## The guide follows whichever address the player is closest to.
func _nearest_drop() -> void:
	var best := INF
	var pick := Vector2.INF
	for i in _drops.size():
		_props.ring(_drops[i], "ice", i)
		var gap: float = _player.pos.distance_squared_to(_drops[i])
		if gap < best:
			best = gap
			pick = _drops[i]
	for i in range(_drops.size(), _drops.size() + _served):
		_props.hide_ring(i)
	if pick != target:
		target = pick
		_hold = 0.0


func hud(state: Dictionary) -> void:
	state.meters = [{"label": "COMFORT" if mode == "taxi" else "CARGO", "value": _comfort, "tint": "ice" if _comfort > 0.5 else "red"}]
	if mode == "taxi":
		if not _aboard:
			state.meters = []
		state.timer = {"label": "PATIENCE", "value": maxf(0.0, _patience), "warn": _patience < 8.0}
		state.big = {"label": "FARE %d OF %d" % [mini(_served + 1, _fares), _fares], "text": "%d CR" % roundi(_earned)}
		state.medal_unit = "score"
		state.medal_value = _earned
	else:
		state.timer = {"label": "TIME LEFT", "value": maxf(0.0, _limit - clock), "warn": _limit - clock < 12.0}
		state.medal_unit = "time"
		state.medal_value = clock
		state.places = _drops
	state.medals = medals
	if _hold > 0.0:
		state.hold = clampf(_hold / (1.2 if mode == "taxi" else 0.8), 0.0, 1.0)
