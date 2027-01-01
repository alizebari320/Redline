extends SceneTree
## Prints how every car handles. Headless and repeatable; touches no profile.
##
##   godot --headless --path . --script res://tests/handling.gd -- out.json
##   godot --headless --path . --script res://tests/handling.gd -- after.json --base before.json
##   add --laps to drive the event routes too (about a minute)

const Rig = preload("res://tests/handling_rig.gd")
const Catalog = preload("res://vehicles/catalog.gd")
const DIRT := {"ground": Rig.DIRT}
const WET := {"wet": 1.0}
const RAW := {"aids": false}

## Table title, then column heading, key and decimals.
const TABLES := [
	["Pace", [["0-100 s", "to_100", 2], ["0-200 s", "to_200", 2], ["1/4 mile s", "quarter", 2], ["Top km/h", "top", 0], ["100-0 m", "stop", 1], ["200-0 m", "stop_200", 0], ["g at 60", "g60", 2], ["g at 120", "g120", 2], ["g at 200", "g200", 2]]],
	["Surfaces", [["0-100 wet", "wet_100", 2], ["0-100 dirt", "dirt_100", 2], ["100-0 wet", "wet_stop", 1], ["100-0 dirt", "dirt_stop", 1], ["g120 wet", "wet_g", 2], ["g120 dirt", "dirt_g", 2], ["no ABS dry m", "lock_stop", 1], ["squeezed", "squeeze_stop", 1], ["no ABS wet m", "lock_wet", 1], ["slip at full lock dirt", "dirt_slip", 1]]],
	["Launch", [["Spin TC", "spin_tc", 2], ["Spin s TC", "spins_tc", 2], ["Spin raw", "spin_raw", 2], ["Spin s raw", "spins_raw", 2], ["0-100 raw", "raw_100", 2], ["Spin raw wet", "spin_raw_wet", 2], ["0-100 raw wet", "raw_wet_100", 2], ["Tap gas km/h", "tap_gas", 1], ["Tap reverse km/h", "tap_back", 1], ["Gear changes, tapped gas", "shifts", 0]]],
	["Aids off, hands still", [["Tug 0.6 s 60 km/h gas, deg", "tug_60", 0], ["s", "tug_60_s", 1], ["120", "tug_120", 0], ["s", "tug_120_s", 1], ["180", "tug_180", 0], ["s", "tug_180_s", 1], ["120 no gas", "tug_off", 0], ["s", "tug_off_s", 1], ["Stamped in a bend, deg", "stamp", 0], ["Steers again s", "stamp_s", 2]]],
	["Steering", [["90 % ms", "ms", 0], ["Overshoot %", "overshoot", 0], ["90 % ms raw", "ms_raw", 0], ["Overshoot raw", "overshoot_raw", 0], ["Circle m", "circle", 1], ["Lane 150 slip", "lane_slip", 1], ["Lane 150 settle", "lane_settle", 2], ["raw slip", "lane_slip_raw", 1], ["raw settle", "lane_settle_raw", 2], ["wet raw slip", "lane_slip_wet", 1]]],
	["Balance at 80 km/h (turning rate %, sideslip deg)", [["Power", "power", 1], ["Power slip", "power_slip", 1], ["Lift", "lift", 1], ["Lift slip", "lift_slip", 1], ["raw Power", "raw_power", 1], ["raw Power slip", "raw_power_slip", 1], ["raw Lift", "raw_lift", 1], ["raw Lift slip", "raw_lift_slip", 1], ["Slide", "slide", 1], ["Slide raw", "slide_raw", 1], ["Full brakes", "trail", 0], ["wet", "trail_wet", 0], ["Light brakes", "trail_light", 0], ["raw", "trail_raw", 0]]],
	["Drift", [["Entry deg", "entry", 1], ["Peak", "peak", 1], ["Held", "angle", 1], ["Exit km/h", "drift_speed", 0], ["Recovery s", "recovery", 2], ["raw Entry", "raw_entry", 1], ["raw Peak", "raw_peak", 1], ["raw Recovery", "raw_recovery", 2], ["dirt Peak", "dirt_peak", 1], ["dirt Recovery", "dirt_recovery", 2], ["Points/min", "points", 0], ["raw caught peak", "catch_peak", 0], ["raw caught s", "catch", 2], ["Nudge deg", "nudge_peak", 0], ["Nudge s", "nudge", 2], ["raw Nudge deg", "raw_nudge_peak", 0], ["raw Nudge s", "raw_nudge", 2]]],
	["Town and hills", [["Reverse held s", "held", 2], ["Reverse fresh s", "fresh", 2], ["Start 20 % s", "hill_start", 2], ["Rollback m", "rollback", 2], ["Hold m", "hill_hold", 2], ["Coast -20 %", "coast", 0], ["Start 30 % wet", "steep", 2], ["Wall 20 deg", "after_20", 0], ["Wall 45", "after_45", 0], ["Wall 90", "after_90", 0], ["Away s", "away", 1], ["Dive ms", "dive", 0], ["Lean ms", "lean", 0]]],
	["Laps", [["Race", "lap_race", 1], ["Race wet", "lap_wet", 1], ["Race raw", "lap_race_raw", 1], ["Race raw, corrects", "lap_corrected", 1], ["Race thumbs", "lap_thumbs", 1], ["hits", "lap_thumbs_hits", 0], ["Thumbs raw", "lap_raw", 1], ["hits", "lap_raw_hits", 0], ["Ridge", "lap_time", 1], ["Ridge thumbs", "lap_time_thumbs", 1], ["hits", "lap_time_thumbs_hits", 0], ["Dirt", "lap_dirt", 1], ["Dirt thumbs", "lap_dirt_thumbs", 1], ["hits", "lap_dirt_thumbs_hits", 0]]],
]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var words := OS.get_cmdline_user_args()
	var before := {}
	if "--base" in words: before = JSON.parse_string(FileAccess.get_file_as_string(words[words.find("--base") + 1]))
	var after := {}
	if "--read" in words: after = JSON.parse_string(FileAccess.get_file_as_string(words[0]))
	else: after = measure("--laps" in words)
	for table: Array in TABLES:
		_print(table, before, after)
	if not "--read" in words and not words.is_empty() and not words[0].begins_with("--"):
		var file := FileAccess.open(words[0], FileAccess.WRITE)
		file.store_string(JSON.stringify(after, "\t"))
	quit()


func _print(table: Array, before: Dictionary, after: Dictionary) -> void:
	var head := "| Car |"
	var line := "|---|"
	for column: Array in table[1]:
		if not after.values()[0].has(column[1]): return
		head += " %s |" % column[0]
		line += "---|"
	print("\n### %s\n\n%s\n%s" % [table[0], head, line])
	var rows := after.keys()
	for id: String in rows:
		var row := "| %s |" % id
		for column: Array in table[1]:
			row += " %s |" % _cell(before.get(id, {}), after[id], column)
		print(row)
	var mean := "| **mean** |"
	for column: Array in table[1]:
		var was := 0.0
		var now := 0.0
		var count := 0
		for id: String in rows:
			if _big(after[id][column[1]]) or _big(before.get(id, {}).get(column[1], 0.0)): continue
			now += float(after[id][column[1]])
			was += float(before.get(id, {}).get(column[1], 0.0))
			count += 1
		mean += " %s |" % _cell({"x": was / maxi(1, count)} if before else {}, {"x": now / maxi(1, count)}, [column[0], "x", column[2]])
	print(mean)


func _big(v: Variant) -> bool:
	return v is String or not is_finite(float(v)) or float(v) > 1e6


func _cell(before: Dictionary, after: Dictionary, column: Array) -> String:
	var form := "%%.%df" % column[2]
	var now := "-" if _big(after[column[1]]) else form % float(after[column[1]])
	if not before.has(column[1]): return now
	var was := "-" if _big(before[column[1]]) else form % float(before[column[1]])
	return now if was == now else "%s > %s" % [was, now]


func measure(laps: bool) -> Dictionary:
	var out := {}
	for id in Catalog.size():
		var row := _one(id)
		for key: String in row: # JSON has no infinity
			if not is_finite(row[key]): row[key] = "never"
		out[Catalog.DATA[id].id] = row
	if laps:
		var roads = load("res://roads.gd").new()
		root.add_child(roads)
		roads.setup()
		var race := Rig.course(roads, "race")
		var ridge := Rig.course(roads, "time")
		var trail := Rig.trail(roads, "Loggers Trail")
		for id in Catalog.size():
			var row: Dictionary = out[Catalog.DATA[id].id]
			for plan: Array in [["lap_race", race, {}], ["lap_wet", race, WET], ["lap_race_raw", race, RAW], ["lap_corrected", race, {"aids": false, "corrects": true}], ["lap_thumbs", race, {"thumbs": true}], ["lap_raw", race, {"thumbs": true, "aids": false}],
					["lap_time", ridge, {}], ["lap_time_thumbs", ridge, {"thumbs": true}],
					["lap_dirt", trail, {}], ["lap_dirt_thumbs", trail, {"thumbs": true}]]:
				var lap := Rig.lap(roads, plan[1], id, plan[2])
				row[plan[0]] = lap.time
				row[plan[0] + "_hits"] = lap.hits
		roads.free()
	return out


func _one(id: int) -> Dictionary:
	var row := Rig.launch(id)
	row.spin_tc = row.spin
	row.spins_tc = row.spinning
	var raw := Rig.launch(id, RAW)
	row.merge({"spin_raw": raw.spin, "spins_raw": raw.spinning, "raw_100": raw.to_100})
	raw = Rig.launch(id, {"aids": false, "wet": 1.0})
	row.merge({"spin_raw_wet": raw.spin, "raw_wet_100": raw.to_100})
	row.stop = Rig.stop(id)
	row.stop_200 = Rig.stop(id, 200.0)
	for kmh: int in [60, 120, 200]: row["g%d" % kmh] = Rig.corner(id, kmh).g
	row.wet_100 = Rig.launch(id, WET).to_100
	row.dirt_100 = Rig.launch(id, DIRT).to_100
	row.wet_stop = Rig.stop(id, 100.0, WET)
	row.dirt_stop = Rig.stop(id, 100.0, DIRT)
	row.wet_g = Rig.corner(id, 120.0, WET).g
	var dirt := Rig.corner(id, 120.0, DIRT)
	row.merge({"dirt_g": dirt.g, "dirt_slip": dirt.slip})
	row.lock_stop = Rig.stop(id, 100.0, {"abs_on": false})
	row.squeeze_stop = Rig.stop(id, 100.0, {"abs_on": false, "pedal": 0.7})
	row.lock_wet = Rig.stop(id, 100.0, {"abs_on": false, "wet": 1.0})
	row.tap_gas = Rig.tap(id, "gas")
	row.tap_back = Rig.tap(id, "brake")
	row.merge(Rig.response(id))
	var quick := Rig.response(id, 100.0, RAW)
	row.merge({"ms_raw": quick.ms, "overshoot_raw": quick.overshoot})
	row.circle = Rig.circle(id)
	var lane := Rig.lane_change(id, 150.0)
	row.merge({"lane_slip": lane.slip, "lane_settle": lane.settle, "lane_offset": lane.offset})
	lane = Rig.lane_change(id, 150.0, RAW)
	row.merge({"lane_slip_raw": lane.slip, "lane_settle_raw": lane.settle})
	row.lane_slip_wet = Rig.lane_change(id, 150.0, {"aids": false, "wet": 1.0}).slip
	row.merge(Rig.balance(id))
	var free := Rig.balance(id, 80.0, {"aids": false, "lift_from": 0.65})
	for key: String in free: row["raw_" + key] = free[key]
	row.slide = Rig.power_slide(id)
	row.slide_raw = Rig.power_slide(id, RAW)
	row.trail = Rig.trail_brake(id, 1.0)
	row.trail_wet = Rig.trail_brake(id, 1.0, WET)
	row.trail_light = Rig.trail_brake(id, 0.4)
	row.trail_raw = Rig.trail_brake(id, 0.4, RAW)
	var slide := Rig.drift(id)
	row.merge({"entry": slide.entry, "peak": slide.peak, "angle": slide.angle, "drift_speed": slide.speed, "recovery": slide.recovery})
	slide = Rig.drift(id, RAW)
	row.merge({"raw_entry": slide.entry, "raw_peak": slide.peak, "raw_recovery": slide.recovery})
	slide = Rig.drift(id, DIRT)
	row.merge({"dirt_peak": slide.peak, "dirt_recovery": slide.recovery})
	row.points = Rig.drift_points(id)
	var caught := Rig.catch_slide(id, RAW)
	row.merge({"catch_peak": caught.peak, "catch": caught.time})
	for plan: Array in [["", {}], ["raw_", RAW]]:
		var nudge := Rig.nudge(id, plan[1])
		row.merge({plan[0] + "nudge_peak": nudge.peak, plan[0] + "nudge": nudge.time})
	for kmh: int in [60, 120, 180]:
		var tug := Rig.tug(id, kmh, 0.6, 1.0)
		row.merge({"tug_%d" % kmh: tug.peak, "tug_%d_s" % kmh: tug.time})
	var off := Rig.tug(id, 120.0, 0.6, 0.0)
	var stamp := Rig.stamp(id)
	row.merge({"tug_off": off.peak, "tug_off_s": off.time, "stamp": stamp.peak, "stamp_s": stamp.again})
	row.shifts = Rig.shifts(id)
	var springs := Rig.springs(id)
	row.merge({"dive": springs.dive, "lean": springs.lean})
	row.merge(Rig.reverse(id))
	var hill := Rig.hill(id, 0.2)
	row.merge({"hill_start": hill.start, "rollback": hill.rollback, "hill_hold": hill.hold, "coast": hill.coast})
	row.steep = Rig.hill(id, 0.3, WET).start
	row.merge(Rig.crash(id))
	return row
