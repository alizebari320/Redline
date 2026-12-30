extends RefCounted
## Token bucket: allows short bursts, then a steady rate.

var rate := 1.0
var burst := 1.0
var level := 1.0
var _last := 0.0


func _init(per_second: float, most: float) -> void:
	rate = per_second
	burst = most
	level = most


func take(now: float, cost: float = 1.0) -> bool:
	level = minf(burst, level + maxf(0.0, now - _last) * rate)
	_last = now
	if level < cost:
		return false
	level -= cost
	return true
