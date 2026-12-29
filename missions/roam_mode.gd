extends "res://missions/mode.gd"
## Base for jobs and challenges without a fixed course: random but reachable
## places, a GPS route to the current one, stop detection and safe recovery.

const Props = preload("res://missions/props.gd")

var _player
var _roads
var _props
var _random := RandomNumberGenerator.new()
var _guide_time := 0.0
var _hold := 0.0 # seconds stopped at the target
var _last_damage := 0.0
var _hits := 0
var _bounds := Rect2()


func setup(owner) -> void:
	super(owner)
	_player = game.player
	_roads = game.roads
	_props = Props.new()
	add_child(_props)
	_props.setup(_roads)
	for node: Vector2 in _roads.nodes:
		_bounds = _bounds.expand(node) if _bounds.has_area() else Rect2(node, Vector2.ONE)


func cancel() -> void:
	super()
	_guide_time = 0.0
	_hold = 0.0
	_last_damage = 0.0
	_hits = 0
	if _props:
		_props.clear()


func finish(success: bool, text: String, payout: int = 0) -> void:
	super(success, text, payout)
	_props.clear()


func start(id: String) -> void:
	cancel()
	mode = id
	_take_options(id)
	_random.seed = options.get("seed", int(Time.get_unix_time_from_system()) + game.profile.wins)
	medals = options.get("medals", []).duplicate()
	_begin()
	_last_damage = _player.damage
	if info.is_empty():
		_drive(0.0)


## Stand the player on a street near p, in the right-hand lane.
func _stand(p: Vector2) -> void:
	var center: Vector2 = _roads.closest(p)
	var forward: Vector2 = _roads.recovery_direction(center, Vector2.UP)
	_player.teleport(center + Vector2(-forward.y, forward.x) * 3.5, atan2(-forward.x, -forward.y))


## A street place whose driving distance from "from" lies between two limits.
func _somewhere(from: Vector2, near: float, far: float) -> Vector2:
	var best := Vector2.INF
	var error := INF
	for attempt in 24:
		var angle := _random.randf() * TAU
		var p: Vector2 = from + Vector2.from_angle(angle) * _random.randf_range(near, far) * 0.75
		p = _roads.closest(p.clamp(_bounds.position, _bounds.end))
		# Junctions are poor places to stop a car.
		if _near_junction(p) or _roads.altitude(p) > 6.0:
			continue
		var driven := route_length(_roads.route(from, p))
		var off := maxf(near - driven, driven - far)
		if off <= 0.0:
			return p
		if off < error:
			error = off
			best = p
	return best if best.is_finite() else _roads.closest(from + Vector2(near, 0.0))


func _near_junction(p: Vector2) -> bool:
	var along: Vector2 = _roads.recovery_direction(p, Vector2.UP)
	var side := Vector2(-along.y, along.x)
	# Asphalt well to the side of the street means a crossing road.
	for offset: float in [-24.0, 0.0, 24.0]:
		for s: float in [-26.0, 26.0]:
			var probe := p + along * offset + side * s
			if _roads.closest(probe).distance_to(probe) < 8.0:
				return true
	return false


static func route_length(path: PackedVector2Array) -> float:
	var out := 0.0
	for i in range(1, path.size()):
		out += path[i - 1].distance_to(path[i])
	return out


func _go(p: Vector2, tint: String) -> void:
	target = p
	_guide_time = 0.0
	_hold = 0.0
	if p.is_finite():
		_props.ring(p, tint)
	else:
		_props.hide_ring()
		route = PackedVector2Array()


## True once the player has stood in the ring for a moment.
func _stopped_at_target(dt: float, seconds := 1.2) -> bool:
	var here: bool = target.is_finite() and _player.pos.distance_to(target) < 13.0 and _player.speed < 6.0
	_hold = _hold + dt if here else 0.0
	return _hold >= seconds


## Damage taken since the last call; each separate knock counts once.
func _new_damage() -> float:
	var grown := maxf(0.0, _player.damage - _last_damage)
	_last_damage = _player.damage
	if grown > 0.012:
		_hits += 1
		return grown
	return 0.0


func step(dt: float, _night: float) -> void:
	if mode.is_empty() or finished or dt <= 0.0:
		return
	clock += dt
	_drive(dt)
	if finished:
		return
	_guide_time -= dt
	if _guide_time <= 0.0 and target.is_finite():
		_guide_time = 0.35
		route = _roads.route(_player.pos, target)


func recover() -> bool:
	if mode.is_empty() or finished:
		return false
	if not game._recover_free_drive():
		return false
	_last_damage = _player.damage
	_guide_time = 0.0
	return true


func _begin() -> void: pass

func _drive(_dt: float) -> void: pass
