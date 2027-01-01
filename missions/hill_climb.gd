extends "res://missions/course_mode.gd"
## Alone against the clock, up a mountain road.

var _limit := 0.0


func cancel() -> void:
	super()
	_limit = 0.0


func _begin() -> void:
	_set_course(Routes.build(_roads, options.route), 1, 260.0)
	medals = options.get("medals", []).duplicate()
	_limit = options.get("limit", medals[2] * 1.2)
	_drive(0.0)


func _drive(_dt: float) -> void:
	var climb: float = _roads.altitude(course.at(finish_line)) - _roads.altitude(_player.pos)
	info = "%d m TO CLIMB" % maxi(0, roundi(climb))
	if clock > _limit:
		finish(false, "TIME UP   /   %d OF %d GATES" % [_next, gate_total()])


func _completed() -> void:
	judge(clock, "%.2f s" % clock)
	_keep_splits()


func hud(state: Dictionary) -> void:
	super(state)
	state.timer = {"label": "TIME LEFT", "value": maxf(0.0, _limit - clock), "warn": _limit - clock < 10.0}
