extends "res://tests/suites/ai.gd"
## The ridge and the city loop: the slower half of the computer driver checks.


func run(t) -> void:
	roads = t.roads
	_courses(t, ["time", "drift"])
	var wet := lap(course("time"), 0, 0.8, 1.0)
	t._check(wet.ai.finished and wet.touches == 0, "crosses the ridge in the rain")
