extends RefCounted
## Turns bad driving into attention. A patrol has to see most of it; attention
## fades again, so one mistake never starts a pursuit on its own unless a
## police car was hit.

const SPEEDING := 135.0 # km/h, tolerated anywhere; faster roads allow more
const PUBLIC_SPEEDING := 200.0 # reported by telephone when no patrol is near
const WRONG_WAY := 65.0

var notice := 0.0
var latest := "" # speeding, wrong way, red light, collision, ramming
var severe := false

var _wrong := 0.0
var _junction := -1


func clear() -> void:
	notice = 0.0
	latest = ""
	severe = false
	_wrong = 0.0
	_junction = -1


## rate and public come from the strictness setting. Returns true when a pursuit should start.
func step(dt: float, player, roads, streets, signal_axis: int, witnessed: bool, rate: float, public: bool) -> bool:
	if rate <= 0.0:
		clear()
		return false
	if notice >= 1.0:
		return true
	var kph: float = player.speed
	var gain := 0.0
	var segment: int = player.sim.segment
	var spare := maxf(0.0, roads.speed_limit(segment) - 80.0) if segment >= 0 else 0.0
	if witnessed and kph > SPEEDING + spare:
		gain += 0.10 + clampf((kph - SPEEDING - spare) / 75.0, 0.0, 1.0) * 0.62
		latest = "speeding"
	elif public and kph > PUBLIC_SPEEDING + spare:
		# About nine seconds at 230 km/h.
		gain += clampf((kph - PUBLIC_SPEEDING - spare) / 255.0, 0.0, 0.16)
		latest = "speeding"
	if kph > 30.0:
		gain += _position(dt, player, roads, streets, signal_axis, witnessed, rate)
	else:
		_wrong = 0.0
	notice += gain * rate * dt
	if gain == 0.0:
		notice = maxf(0.0, notice - dt * (0.035 if witnessed else 0.06))
	return notice >= 1.0


## Lane discipline and signals. Instant offences are added directly.
func _position(dt: float, player, roads, streets, signal_axis: int, witnessed: bool, rate: float) -> float:
	var p: Vector2 = player.pos
	var motion: Vector2 = player.velocity
	var junction := -1
	for i: int in streets.signals:
		if p.distance_squared_to(streets.nodes[i]) < 19.0 * 19.0:
			junction = i
			break
	if junction >= 0:
		_wrong = 0.0
		if junction != _junction and witnessed and player.speed > 45.0 and signal_axis >= 0:
			var axis := 1 if absf(motion.x) > absf(motion.y) else 0
			if axis != signal_axis:
				latest = "red light"
				notice += 0.45 * rate
		_junction = junction
		return 0.0
	_junction = -1
	var segment: int = player.sim.segment
	var center: Vector2 = roads.closest(p, segment)
	var out := p - center
	# Positive when the car is on the right-hand side for its direction of travel.
	var side := motion.normalized().cross(out)
	var astray: bool = out.length() > 2.2 and side < -2.0 and absf(motion.normalized().dot(out)) < 1.5
	if segment >= 0 and roads.is_one_way(segment):
		astray = motion.normalized().dot(roads.direction_of(segment)) < -0.6
	_wrong = _wrong + dt if astray and player.speed > WRONG_WAY else 0.0
	if witnessed and _wrong > 0.9:
		latest = "wrong way"
		return 0.42
	return 0.0


## An at-fault crash with another road user.
func crash(closing: float, witnessed: bool, rate: float, public: bool) -> void:
	if rate <= 0.0 or not (witnessed or public):
		return
	latest = "collision"
	notice += clampf(closing / 65.0, 0.28, 0.58) * rate * (1.35 if witnessed else 1.0)


## A photograph from the roadside. Several in a short time add up, but it takes a
## patrol or another offence to start a pursuit.
func camera(kph: float, limit: float, rate: float) -> void:
	if rate <= 0.0:
		return
	latest = "speed camera"
	notice = maxf(notice, minf(0.9, notice + clampf((kph - limit) / limit * 0.5, 0.12, 0.45) * rate))


## Hitting a police car settles it.
func ram(closing: float) -> void:
	latest = "ramming"
	severe = severe or closing > 14.0
	notice = maxf(notice, 1.0) if closing > 7.0 else notice + 0.4
