extends SceneTree
## Measures the computer drivers: rivals in a crowd, skill, traffic by itself and around
## a player in the way, and what all of it costs. Headless, the same numbers every time
## (apart from "cost"); reads and writes no profile. Each part takes about a minute.
##
##   godot --headless --path . --script res://tests/drivers.gd -- drift ridge hands
##   godot --headless --path . --script res://tests/drivers.gd -- districts
##   godot --headless --path . --script res://tests/drivers.gd -- meet jumps
##   godot --headless --path . --script res://tests/drivers.gd -- cost
##   add --runs 20 for fewer races, --minutes 2 for shorter watches, --out file.json
##
## drift, ridge  six cars and a stopped one on two courses, 41 different starts each
## hands         one car driven alone by five skills
## districts     minutes of traffic in every district: waits, jams, cars inside each other
## meet          a player parked in a lane, standing in a junction, driving the wrong way
## jumps         long jumps across the map, as after streaming
## cost          processor time of a step at 60 per second

const Rig = preload("res://tests/drivers_rig.gd")


func _initialize() -> void:
	_run.call_deferred()


func _value(words: Array, key: String, default: float) -> float:
	return float(words[words.find(key) + 1]) if key in words else default


func _run() -> void:
	var words := OS.get_cmdline_user_args()
	var rig := Rig.new()
	rig.roads = load("res://roads.gd").new()
	root.add_child(rig.roads)
	rig.roads.setup()
	var out := {}
	var runs := int(_value(words, "--runs", 41))
	for name: String in ["drift", "ridge"]:
		if not name in words: continue
		var row := rig.crowds("time" if name == "ridge" else name, runs, int(_value(words, "--first", 1)))
		out[name] = row
		print("%s, %d races of six: %d with a hard hit, worst %.1f m/s, median %.1f, %d dents, %d overtakes, %.1f s lost to others, %d times stuck (%.1f s at most), %d not finished, order by skill %.2f" % [
			name, row.runs, row.hard, row.worst, row.median, row.dents, row.passes, row.lost, row.stuck, row.still, row.late, row.order])
		for line: String in row.list: print("    ", line)
	if "hands" in words:
		for name: String in ["race", "time"]:
			out["hands_" + name] = rig.hands(name, 2)
			for row: Dictionary in out["hands_" + name]:
				print("%s, skill %.2f: %.1f s, brakes for %.0f m down to %.1f m/s, line %.2f m beside the ideal, wandering %.2f m, %d touches" % [
					name, row.skill, row.time, row.brake, row.apex, row.off, row.wander, row.touches])
	if "districts" in words:
		var seconds := 60.0 * _value(words, "--minutes", 4.0)
		var sum := {"jams": 0, "crashes": 0, "vanished": 0}
		for name: String in rig.DISTRICTS:
			var row := rig.district(name, seconds, int(_value(words, "--seed", 4)))
			out[name] = row
			print("%-18s %4.1f cars, %4.1f m/s, standing %4.1f %%, longest %3.0f s, %2d jams, %2d run into another (%.1f m), %d vanished  %s" % [
				name, row.cars, row.pace, row.stand, row.longest, row.jams, row.crashes, row.deepest, row.vanished, row.where if row.longest > rig.JAM else ""])
			for key: String in sum: sum[key] += row[key]
		print("All districts: %s" % sum)
	if "meet" in words:
		for how: String in ["park", "junction", "against"]:
			var row := rig.meet(how, 60.0 * _value(words, "--minutes", 1.0))
			out[how] = row
			print("%-9s %d places: %d cars got by, longest wait %.0f s, %d jams, %d hits on the player (%.1f m/s), %d cars run into another" % [
				how, row.places, row.passed, row.longest, row.jams, row.hits, row.hardest, row.crashes])
			for line: String in row.list: print("    ", line)
	if "jumps" in words:
		out.jumps = rig.jumps()
		print("jumps: ", out.jumps)
	if "cost" in words:
		for name: String in ["Port Azure", "Linden Park", "Coast Ring", "Nizarke"]:
			out["cost " + name] = rig.cost_traffic(name)
			print("traffic step, %s: %.0f us" % [name, out["cost " + name]])
		for name: String in ["drift", "time"]:
			var pair := rig.cost_race(name)
			out["cost " + name] = pair
			print("six racers, %s: %.0f us, of which the cars %.0f us" % [name, pair[0], pair[1]])
	if "--out" in words:
		FileAccess.open(words[words.find("--out") + 1], FileAccess.WRITE).store_string(JSON.stringify(out, "\t"))
	rig.roads.free()
	quit()
