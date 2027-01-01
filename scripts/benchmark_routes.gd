extends SceneTree
## Fixed drives for comparing two versions of the game. Start it with benchmark-routes.py.
##
## The car is put on a rail: every 1/60 s it is set to the next point of a route before the
## game takes its step, so each run asks for the same work whatever the car's handling.
## Without a picture ("cpu") the script times the main thread. With one ("draw") it stops
## every few metres, lets loading finish and counts what the renderer is given.

const Meter = preload("res://scripts/meter.gd")
const Platform = preload("res://mobile/platform.gd")
const Budget = preload("res://mobile/budget.gd")
const Plan = preload("res://world/plan.gd")
const Terrain = preload("res://world/terrain.gd")
const DT := 1.0 / 60.0
const CHAIN := ["old_city", "bazaar", "coast", "race", "chase", "night_rain", "top_speed", "cockpit", "map", "loop"]

## Points to pass (or junction names of world/plan.gd), metres per second, seconds,
## time of day, weather and what else is special.
const ROUTES := {
	"old_city": {"via": [Vector2(-476, 300), Vector2(-320, 160), Vector2(0, 160), Vector2(0, -160), Vector2(320, -160), Vector2(320, 320), Vector2(-160, 320), Vector2(-160, -320)],
		"pace": 15.0, "seconds": 30.0, "busy": true},
	"bazaar": {"via": ["bz_w", "bz_c", "bz_n", "bz_c", "bz_e", "bz_se", "bz_s", "bz_c"], "pace": 13.0, "seconds": 30.0, "busy": true},
	"coast": {"via": ["bz_sw", Vector2(3140, 2560), Vector2(3650, 2540), Vector2(4020, 2300), Vector2(3980, 1920), Vector2(3690, 2220), "bz_se"], "pace": 33.0, "seconds": 30.0},
	"race": {"mode": "race", "pace": 38.0, "seconds": 25.0},
	"chase": {"via": [Vector2(0, 320), Vector2(0, -160), Vector2(320, -160), Vector2(320, 160), Vector2(-160, 160), Vector2(-160, -320)], "pace": 27.0, "seconds": 30.0, "wanted": 5},
	"night_rain": {"via": [Vector2(3, 200), Vector2(0, 760), Vector2(-320, 760), Vector2(-320, 1000)], "pace": 22.0, "seconds": 30.0, "time": 2, "weather": 6},
	"top_speed": {"via": [Vector2(810.8, 1100), Vector2(810.8, 0), Vector2(810.8, -1200), Vector2(0, -1431), Vector2(-900, -1431), Vector2(-1011, 0), Vector2(-1011, 900)], "pace": 95.0, "seconds": 45.0},
	"cockpit": {"via": [Vector2(-476, 300), Vector2(-320, 160), Vector2(0, 160), Vector2(0, -160), Vector2(320, -160)], "pace": 20.0, "seconds": 15.0, "camera": 1},
	"map": {"via": [Vector2(3, 200), Vector2(3, -400)], "pace": 15.0, "seconds": 15.0, "toggle": 40},
	"loop": {"via": [Vector2(480, 0), Vector2(1400, 0), Vector2(1400, 320), Vector2(1120, 320), Vector2(640, 320), Vector2(480, 320), Vector2(0, 320), Vector2(0, 760), Vector2(320, 760), Vector2(640, 320), Vector2(480, 320), Vector2(480, 0)],
		"pace": 70.0, "laps": 6},
}

var game
var drawing := OS.get_environment("REDLINE_BENCH_KIND") == "draw"
var ticks := clampi(roundi(60.0 / maxf(1.0, OS.get_environment("REDLINE_BENCH_FPS").to_float())), 1, 4) # steps per picture
var stretch := maxf(0.05, OS.get_environment("REDLINE_BENCH_STRETCH").to_float())
var results := {"routes": {}}
var line := PackedVector2Array()
var stations := PackedFloat32Array()
var station := 0.0
var pace := 0.0
var leg := 1
var on_rail := false
var measuring := false
var tail := Node.new()
var frames: Array[Dictionary] = []
var _began := 0
var _slept := 0
var _due := 0
var _physics := 0


func _initialize() -> void:
	if not OS.has_environment("REDLINE_BENCH_OUT"):
		printerr("Run scripts/benchmark-routes.py to isolate user data.")
		quit(1)
		return
	Meter.open()
	_run.call_deferred()


func setting(key: String, value: int) -> void:
	if game.profile.settings[key] != value: game.change_setting(key, value - game.profile.settings[key])


# --- The rail -------------------------------------------------------------------------

func lay(points: Array) -> void:
	line = PackedVector2Array()
	var stops: Array[Vector2] = []
	for p: Variant in points:
		if p is String: stops.append(Vector2(Plan.NODES[p].x, Plan.NODES[p].z))
		else: stops.append(p)
	for i in range(1, stops.size()):
		for p in game.roads.route(stops[i - 1], stops[i]):
			if line.is_empty() or p.distance_to(line[-1]) > 1.0: line.append(p)
	_measure_line()


func _measure_line() -> void:
	# Round the corners off, so that the car turns instead of jumping.
	for pass_number in 3:
		var soft := PackedVector2Array([line[0]])
		for i in range(1, line.size()):
			var cut := minf(0.25, 9.0 / line[i - 1].distance_to(line[i]))
			soft.append(line[i - 1].lerp(line[i], cut))
			soft.append(line[i - 1].lerp(line[i], 1.0 - cut))
		soft.append(line[-1])
		line = soft
	stations = PackedFloat32Array([0.0])
	for i in range(1, line.size()): stations.append(stations[-1] + line[i - 1].distance_to(line[i]))


func spot(s: float) -> Vector2:
	while leg < stations.size() - 1 and stations[leg] < s: leg += 1
	while leg > 1 and stations[leg - 1] > s: leg -= 1
	return line[leg - 1].lerp(line[leg], clampf((s - stations[leg - 1]) / maxf(0.001, stations[leg] - stations[leg - 1]), 0.0, 1.0))


func ride(jump := false) -> void:
	var here := spot(station)
	var way := spot(station - 4.0).direction_to(spot(station + 4.0))
	# In the right-hand lane where there is one.
	var id: int = game.roads.segment_at(here, game.player.sim.segment)
	var aside := 0.0 if game.roads.is_one_way(id) else minf(3.5, game.roads.half_width(id) * 0.45)
	here += Vector2(-way.y, way.x) * aside
	var sim = game.player.sim
	if jump: game.player.teleport(here, atan2(-way.x, -way.y))
	sim.pos = here
	sim.yaw = atan2(-way.x, -way.y)
	sim.velocity = way * pace
	sim.speed = pace * 3.6


# --- Timing ---------------------------------------------------------------------------

func _step_begins() -> void:
	if on_rail and game.game_state == "drive":
		station += pace * DT
		ride()
	if measuring and _slept != 0:
		Meter.end_exact("engine", _slept)
		_slept = 0
	_began = Meter.begin_exact()


func _step_ends() -> void:
	if measuring: Meter.end_exact("physics", _began)


func _picture_begins() -> void:
	_began = Meter.begin_exact()


func _picture_ends() -> void:
	if measuring:
		Meter.end_exact("process", _began)
		frames.append(Meter.sums)
	Meter.sums = {}
	# Keep real time, because the loader's threads need it. A late picture is not caught up.
	var now := Time.get_ticks_usec()
	var gap := int(ticks * DT * 1000000.0)
	if _due > now and measuring and not Meter.allocations: OS.delay_usec(_due - now)
	_due = maxi(_due, now - gap) + gap
	_slept = Meter.begin_exact()


class Tail extends Node:
	var bench

	func _ready() -> void:
		process_priority = 1000000
		process_physics_priority = 1000000

	func _physics_process(_dt: float) -> void: bench._step_ends()
	func _process(_dt: float) -> void: bench._picture_ends.call_deferred()


static func spread(values: PackedFloat64Array) -> Dictionary:
	var sorted := values.duplicate()
	sorted.sort()
	var n := sorted.size()
	if n == 0: return {}
	var sum := 0.0
	for v in sorted: sum += v
	var worst := 0.0
	var few := maxi(1, roundi(n * 0.01))
	for i in range(n - few, n): worst += sorted[i]
	return {"mean": sum / n, "p50": sorted[ceili(n * 0.5) - 1], "p95": sorted[ceili(n * 0.95) - 1], "p99": sorted[ceili(n * 0.99) - 1], "max": sorted[-1], "worst1": worst / few}


## The five pictures that took longest and what took the time in them.
func slowest(total: PackedFloat64Array) -> Array:
	var order := range(total.size())
	order.sort_custom(func(a: int, b: int) -> bool: return total[a] > total[b])
	var out := []
	for i: int in order.slice(0, 5):
		var labels: Array = frames[i].keys()
		labels.sort_custom(func(a: String, b: String) -> bool: return frames[i][a] > frames[i][b])
		var parts := {}
		for label: String in labels.slice(0, 8): parts[label] = frames[i][label]
		out.append({"picture": i, "total": total[i], "parts": parts})
	return out


# --- A route --------------------------------------------------------------------------

func begin(name: String) -> Dictionary:
	var route: Dictionary = ROUTES[name]
	on_rail = false
	if game.game_state != "menu": game.back_to_menu()
	setting("time", route.get("time", 1))
	setting("weather", route.get("weather", 0))
	setting("camera", route.get("camera", 0))
	setting("traffic", 3 if route.get("busy", false) else results.start.traffic)
	setting("pedestrians", 3 if route.get("busy", false) else results.start.pedestrians)
	seed(7)
	game.traffic._random.seed = 11
	game.traffic.police.random.seed = 12
	if game.module("people"): game.module("people")._random.seed = 13
	game.profile.saved_pos = Vector2.INF
	game.start_mode(route.get("mode", "free"))
	game.countdown = minf(game.countdown, 0.001)
	pace = route.pace
	if route.has("via"):
		lay(route.via)
	else:
		line = game.activity._course.duplicate()
		_measure_line()
	station = 6.0
	leg = 1
	ride(true)
	game.nav.navigate(line[-1] if route.has("via") else Vector2.INF)
	game.nav.refresh(game.player.pos)
	game.traffic.reset()
	for module in [game.module("people"), game.module("streamer")]: module.reset_drive()
	game.camera.snap()
	if route.has("wanted"): game.traffic.start_pursuit(route.wanted)
	Input.action_press("throttle", 0.6)
	on_rail = true
	return route


func settle() -> void:
	var world = game.module("streamer")
	var wait := Time.get_ticks_msec()
	while not world.settled() and Time.get_ticks_msec() - wait < 20000:
		await process_frame
		OS.delay_msec(1)


## Metres of road ahead whose squares are there in full, and whether any square near is missing.
func prepared(world) -> Vector2:
	var full := 0.0
	var any := 0.0
	var s := station
	while s < minf(station + 700.0, stations[-1]):
		var key := Vector2i((spot(s) / 256.0).floor())
		var square = world._squares.get(key)
		if square == null or square.shown == 0: break
		any = s - station
		if square.shown == 2 and full >= any - 33.0: full = any
		s += 32.0
	if s >= stations[-1] and any > 0.0: return Vector2(700.0 if full >= any - 33.0 else full, 700.0)
	return Vector2(full, any)


func memory() -> Dictionary:
	return {"memory_mb": Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0,
		"objects": Performance.get_monitor(Performance.OBJECT_COUNT), "nodes": Performance.get_monitor(Performance.OBJECT_NODE_COUNT),
		"resources": Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT), "orphans": Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT),
		"video_mb": Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0,
		"texture_mb": Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1048576.0,
		"buffer_mb": Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED) / 1048576.0}


func drive(name: String) -> void:
	var route := begin(name)
	var world = game.module("streamer")
	await settle()
	for i in 90: await process_frame # the first pictures of a drive are not the drive
	var out := {"start": memory()}
	world.late = 0
	world.longest_upload = 0
	var full := PackedFloat64Array()
	var any := PackedFloat64Array()
	var squares := 0
	var most := 0
	var lost := 0
	frames = []
	await process_frame # reading the memory took long
	_slept = 0
	_due = 0
	measuring = true
	var count := roundi(route.seconds * stretch / DT / ticks)
	for i in count:
		if route.has("toggle") and i % int(route.toggle) == int(route.toggle) - 1:
			game.command("map" if game.game_state == "drive" else "back")
		if route.has("wanted") and game.traffic.heat == 0:
			game.traffic.start_pursuit(route.wanted)
			lost += 1
		if i % 6 == 0 and not Meter.allocations:
			var own := Meter.begin_exact()
			var ahead := prepared(world)
			full.append(ahead.x)
			any.append(ahead.y)
			most = maxi(most, world.get_child_count())
			_began += Meter.begin_exact() - own # not the game's work
		await process_frame
	measuring = false
	squares = world.counts().x + world.counts().y
	var rows := {}
	var total := PackedFloat64Array()
	for frame in frames:
		total.append(frame.get("physics", 0) + frame.get("process", 0) + frame.get("engine", 0))
		for label: String in frame:
			if not rows.has(label): rows[label] = PackedFloat64Array()
	for label: String in rows:
		for frame in frames: rows[label].append(frame.get(label, 0))
	out.frames = frames.size()
	out.total = spread(total)
	out.low1_fps = 1000000.0 / maxf(1.0, out.total.worst1)
	out.systems = {}
	for label: String in rows: out.systems[label] = spread(rows[label])
	out.end = memory()
	out.metres = station
	out.slowest = slowest(total)
	out.squares = squares
	out.most_squares = most
	out.late = world.late
	out.longest_upload = world.longest_upload
	out.restarted = lost
	if not full.is_empty():
		full.sort()
		any.sort()
		out.full_ahead = {"least": full[0], "p5": full[int(full.size() * 0.05)], "median": full[full.size() / 2]}
		out.any_ahead = {"least": any[0], "p5": any[int(any.size() * 0.05)], "median": any[any.size() / 2]}
	results.routes[name] = out
	print("ROUTE %-10s %4d frames  total p50 %6.0f p95 %6.0f p99 %6.0f max %6.0f us  physics %5.0f  process %5.0f  late %d  full ahead %d m" % [name, out.frames,
		out.total.p50, out.total.p95, out.total.p99, out.total.max, out.systems.physics.mean, out.systems.process.mean, out.late, out.full_ahead.least if out.has("full_ahead") else -1])


## The same lap again and again; memory is read at the same place each time.
func lap(name: String) -> void:
	var route := begin(name)
	var rows := []
	for i in maxi(3, roundi(route.laps * stretch)):
		station = 6.0
		ride(true)
		game.module("streamer").arrive()
		while station < stations[-1] - 20.0: await process_frame
		on_rail = false
		pace = 0.0
		ride()
		await settle()
		for k in 60: await process_frame
		rows.append(memory())
		pace = route.pace
		on_rail = true
		print("LAP %d  %.0f m  memory %.2f MB  objects %d  nodes %d  resources %d" % [i + 1, stations[-1], rows[-1].memory_mb, rows[-1].objects, rows[-1].nodes, rows[-1].resources])
	results.laps = rows


## What the renderer is given at ten places of a route.
func look(name: String) -> void:
	var route := begin(name)
	var world = game.module("streamer")
	var places := 10
	var sums := {}
	var peaks := {}
	for k in places:
		RenderingServer.render_loop_enabled = false
		pace = route.pace
		var goal: float = 6.0 + route.pace * route.seconds * (k + 0.5) / places
		if goal > stations[-1]: goal = stations[-1] - 5.0
		while station < goal - route.pace: # the last second is driven, the rest skipped
			station = goal - route.pace
			ride(true)
			game.camera.snap()
			world.arrive()
		while station < goal: await process_frame
		if route.has("toggle") and k % 2 == 1: game.command("map")
		on_rail = false
		await settle()
		for i in 8: await process_frame
		RenderingServer.render_loop_enabled = true
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		var row := memory()
		row.draw_calls = Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		row.primitives = Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
		row.drawn = Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)
		for key: String in row:
			sums[key] = sums.get(key, 0.0) + row[key] / places
			peaks[key] = maxf(peaks.get(key, 0.0), row[key])
		if OS.has_environment("REDLINE_BENCH_SHOTS"):
			root.get_texture().get_image().save_png(OS.get_environment("REDLINE_BENCH_SHOTS").path_join("%s-%02d.png" % [name, k]))
		if route.has("toggle") and k % 2 == 1: game.command("back")
		on_rail = true
	results.routes[name] = {"mean": sums, "peak": peaks}
	print("ROUTE %-10s draw calls %5.0f (most %5.0f)  primitives %8.0f (most %8.0f)  objects %5.0f  video %.1f MB" % [name, sums.draw_calls, peaks.draw_calls, sums.primitives, peaks.primitives, sums.drawn, peaks.video_mb])


func _run() -> void:
	Platform.forced = int(OS.get_environment("REDLINE_BENCH_PHONE") != "0")
	physics_frame.connect(_step_begins)
	process_frame.connect(_picture_begins)
	var began := Time.get_ticks_usec()
	game = load("res://main.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	while not game.world_ready: await process_frame
	var ready := Time.get_ticks_usec()
	game.module("streamer").ready_now()
	var planned := Time.get_ticks_usec()
	tail = Tail.new()
	tail.bench = self
	root.add_child(tail)
	var preset := OS.get_environment("REDLINE_BENCH_PRESET").to_int()
	var first := Budget.first_settings(preset)
	if Platform.mobile():
		for key: String in first: setting(key, first[key])
	setting("graphics", preset)
	setting("damage", 0)
	setting("hints", 0)
	setting("police", 2)
	results.start = {"traffic": game.profile.settings.traffic, "pedestrians": game.profile.settings.pedestrians}
	var start := Time.get_ticks_usec()
	game.start_mode("free")
	var drive_ms := (Time.get_ticks_usec() - start) / 1000.0
	results.load = {"to_menu_ms": (ready - began) / 1000.0, "plan_left_ms": (planned - ready) / 1000.0, "first_drive_ms": drive_ms}
	results.load.merge(memory())
	print("LOAD menu after %.0f ms, map plan another %.0f ms, first drive %.0f ms, %.1f MB" % [results.load.to_menu_ms, results.load.plan_left_ms, drive_ms, results.load.memory_mb])
	var wanted := OS.get_environment("REDLINE_BENCH_ROUTES").split(",", false)
	for name: String in CHAIN:
		if not wanted.is_empty() and name not in wanted: continue
		if ROUTES[name].has("laps"):
			if not drawing: await lap(name)
		elif drawing: await look(name)
		else: await drive(name)
	on_rail = false
	measuring = false
	Input.action_release("throttle")
	var file := FileAccess.open(OS.get_environment("REDLINE_BENCH_OUT"), FileAccess.WRITE)
	file.store_string(JSON.stringify(results, "\t"))
	file.close()
	game.back_to_menu()
	game.effects.set_volume(0.0)
	game.free()
	for i in 5:
		OS.delay_msec(40)
		await process_frame
	print("BENCH_PASS")
	quit()
