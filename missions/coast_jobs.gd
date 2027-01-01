extends "res://missions/jobs.gd"
## Work with fixed addresses on Badinan Coast: a round of fresh bread, and a tour of the
## landmarks. Stops may be taken in any order, as for parcels.

const TOUR_REACH := 16.0 # a drive-by is enough on the tour


func _begin() -> void:
	_stand(options.from)
	_cargo = "Fresh bread"
	var from: Vector2 = _player.pos
	var trip := 0.0
	for stop: Vector2 in options.stops:
		var p: Vector2 = _roads.closest(stop)
		trip += route_length(_roads.route(from, p))
		_drops.append(p)
		from = p
	_limit = options.get("limit", trip / float(options.get("pace", 17.0)) + _drops.size() * 6.0)
	medals = [_limit * 0.62, _limit * 0.8, _limit]
	options.unit = "time"
	_nearest_drop()
	_drive(0.0)


func _drive(dt: float) -> void:
	if mode != "coast_tour":
		super(dt)
		return
	info = "%d LANDMARKS TO SEE" % _drops.size()
	if clock > _limit:
		finish(false, "TIME UP   /   %d LANDMARKS LEFT" % _drops.size())
		return
	_guide_time = minf(_guide_time, 0.35)
	if _guide_time <= dt:
		_nearest_drop()
	for p in _drops:
		if _player.pos.distance_to(p) < TOUR_REACH:
			_drops.remove_at(_drops.find(p))
			_served += 1
			game.effects.cue("tick")
			if _drops.is_empty():
				judge(clock, "%.1f s   /   EVERY LANDMARK SEEN" % clock)
			else:
				_nearest_drop()
			return


func hud(state: Dictionary) -> void:
	super(state)
	if mode == "coast_tour":
		state.meters = []
		state.big = {"label": "LANDMARKS", "text": "%d / %d" % [_served, _served + _drops.size()]}
