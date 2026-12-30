extends "res://tests/suites/police.gd"
## Whole pursuits: whether an average driver gets away. Apart from the other police checks because they take longer.


func run(t) -> void:
	_stage(t)
	_drivers(t)
	traffic.free()
	player.free()


## An average driver in the starter car: no nitro, no plan beyond taking turnings
## the police are not in. The later levels need a better driver and car.
func _drivers(t) -> void:
	for level in [1, 2, 3]:
		var free := false
		var longest := 0.0
		for attempt in 6:
			var seconds := _flee(t, level, attempt, 0.5, 0, 75.0)
			longest = maxf(longest, absf(seconds))
			if seconds > 0.0:
				free = true
				break
		t._check(free, "an average driver can escape heat %d" % level)
		t._check(longest > 15.0, "but not at once (%.0f s)" % longest)
	var held := 0.0
	for attempt in 2:
		held += absf(_flee(t, 5, attempt, 0.8, 4, 40.0))
	t._check(held > 40.0, "a good driver in a fast car survives heat 5 for a while (%.0f s)" % held)
