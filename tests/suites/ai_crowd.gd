extends RefCounted
## Six computer drivers of very different skill and speed with a stopped car on the
## course, from grids that used to end in a crash, and what sets the drivers apart.
## tests/drivers.gd measures the same over many more starts.

const Rig = preload("res://tests/drivers_rig.gd")
const STARTS := {"drift": [5, 11, 21, 25, 30], "ridge": [6, 15, 62]}


func run(t) -> void:
	var rig := Rig.new()
	rig.roads = t.roads
	for name: String in STARTS:
		var path: PackedVector2Array = rig.course("drift" if name == "drift" else "time")
		var worst := 0.0
		var late := 0
		var passes := 0
		var still := 0.0
		for number: int in STARTS[name]:
			var race := rig.crowd(path, name == "drift", number)
			worst = maxf(worst, race.worst)
			late += race.late
			passes += race.passes
			still = maxf(still, race.still)
		t._check(worst < Rig.HARD, "%s: no hard hit among six cars and a stopped one (%.1f m/s)" % [name, worst])
		t._check(late == 0 and still < 6.0, "%s: everybody gets round (%d did not, stood for %.1f s)" % [name, late, still])
		t._check(passes >= STARTS[name].size(), "%s: and they overtake (%d times)" % [name, passes])
	_people(t, rig)


## Mistakes come with less skill, differ from corner to corner and repeat exactly.
func _people(t, rig) -> void:
	var path: PackedVector2Array = rig.course("drift")
	var once := _lap(rig, path, 0.3, 3.5)
	t._check(once == _lap(rig, path, 0.3, 3.5), "the same start gives the same lap")
	var other := _lap(rig, path, 0.3, -3.5)
	t._check(once.habits != other.habits, "two drivers of the same skill make different mistakes")
	t._check(once.habits.size() > 3, "and no two corners are alike (%d ways)" % once.habits.size())
	var best := _lap(rig, path, 1.0, 3.5)
	t._check(best.worst < 0.001 and once.worst > 0.1, "a perfect driver makes none (%.2f s late at most, %.2f with little skill)" % [best.worst, once.worst])
	t._check(best.time < once.time - 2.0 and once.hits == 0, "skill is worth seconds, and nobody leaves the road (%.1f and %.1f s)" % [best.time, once.time])


func _lap(rig, path: PackedVector2Array, skill: float, side: float) -> Dictionary:
	var ai = rig.driver(path, true, [3, skill], 0.0, side)
	var out := {"time": 0.0, "hits": 0, "habits": [], "worst": 0.0, "end": Vector2.ZERO}
	while ai.progress < ai.length * 2.0 and out.time < 120.0:
		ai.step(Rig.DT)
		out.time += Rig.DT
		var habit := Vector3(ai._haste, ai._bold, ai._miss)
		if out.habits.is_empty() or out.habits[-1] != habit: out.habits.append(habit)
		out.worst = maxf(out.worst, absf(ai._haste))
		if ai.sim.hit_strength > 2.0: out.hits += 1
	out.end = ai.sim.pos
	return out
