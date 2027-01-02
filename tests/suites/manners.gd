extends RefCounted
## How ordinary drivers treat the player, and each other at junctions. Measured with the
## same tools as tests/drivers.gd, over fewer places.

const Rig = preload("res://tests/drivers_rig.gd")


func run(t) -> void:
	var rig := Rig.new()
	rig.roads = t.roads
	var park := rig.meet("park", 40.0, 1)
	t._check(park.passed >= 8 and park.jams == 0, "a car left in the lane is passed (%d in %d places, longest wait %.0f s)" % [park.passed, park.places, park.longest])
	t._check(park.hits == 0, "and nobody drives into it (%d hits, %.1f m/s)" % [park.hits, park.hardest])
	var junction := rig.meet("junction", 40.0, 1)
	t._check(junction.passed >= 15 and junction.jams == 0 and junction.hardest < 6.0, "traffic gets past a car in the middle of a junction (%d, longest wait %.0f s, hit at %.1f m/s)" % [junction.passed, junction.longest, junction.hardest])
	var against := rig.meet("against", 40.0, 1)
	t._check(against.passed >= 15 and against.hits <= 1, "drivers make way for somebody on the wrong side (%d passed, %d hits, %.1f m/s)" % [against.passed, against.hits, against.hardest])
	var crashes := 0
	var jams := 0
	for name in ["Port Azure", "Castle hill", "Nizarke"]:
		var seen: Dictionary = rig.district(name, 90.0)
		crashes += seen.crashes
		jams += seen.jams
	t._check(crashes <= 1 and jams == 0, "left alone they keep clear of one another and keep moving (%d collisions, %d jams)" % [crashes, jams])
	t._check(_trip(rig) == _trip(rig), "the same seed gives the same traffic")


## Where everybody is after half a minute.
func _trip(rig) -> Array:
	var pair: Array = rig.town(9)
	pair[1].teleport(rig.roads.closest(rig.DISTRICTS["Linden Park"]), 0.0)
	for i in 30 * 60: pair[0].step(1.0 / 60.0, 0.0)
	var out: Array = pair[0].civilians().map(func(car): return car.pos)
	rig.close(pair)
	return out
