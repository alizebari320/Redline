extends "res://core/module.gd"
## The performance test of Settings > Display: about a minute and a half on a rail through the old
## city (from behind and from the driver's seat) and the bazaar, with the settings of the
## player. It measures the time between pictures and writes a report that can be sent to us.
## Nothing is sent by the game, and nothing of the drive counts.

const Platform = preload("res://mobile/platform.gd")
const Budget = preload("res://mobile/budget.gd")
const TestDrive = preload("res://vehicles/test_drive.gd")
const Plan = preload("res://world/plan.gd")
const FILE := "alpha-go-performance.json"
const WARM := 3.0 # seconds of each part that are driven but not counted
## name, junctions or points to pass, metres per second, seconds, camera
const PARTS := [
	["old city, chase", [Vector2(-476, 300), Vector2(-320, 160), Vector2(0, 160), Vector2(0, -160), Vector2(320, -160), Vector2(320, 320)], 15.0, 35.0, 0],
	["old city, cockpit", [Vector2(-476, 300), Vector2(-320, 160), Vector2(0, 160), Vector2(0, -160), Vector2(320, -160)], 15.0, 25.0, 1],
	["bazaar, chase", ["bz_w", "bz_c", "bz_n", "bz_c", "bz_e", "bz_se"], 13.0, 25.0, 0],
]

var running := false
var part := -1
var report := {}

var _test := TestDrive.new()
var _camera := 0
var _line := PackedVector2Array()
var _marks := PackedFloat32Array()
var _leg := 1
var _along := 0.0
var _clock := 0.0
var _last := 0
var _gaps := PackedFloat32Array()
var _scripts := 0.0
var _steps := 0.0
var _gpu := 0.0


func begin() -> void:
	if running: return
	_camera = game.profile.settings.camera
	game._save(true)
	_test.begin(game, game.profile.active)
	running = true
	report = {"game": ProjectSettings.get_setting("application/config/version"), "model": OS.get_model_name(), "system": "%s %s" % [OS.get_name(), OS.get_version()],
		"processor": OS.get_processor_name(), "cores": OS.get_processor_count(), "graphics": RenderingServer.get_video_adapter_name(), "driver": RenderingServer.get_video_adapter_api_version(),
		"memory_mb": roundi(OS.get_memory_info().get("physical", -1) / 1048576.0), "debug": OS.is_debug_build(), "screen": [get_window().size.x, get_window().size.y],
		"refresh": snappedf(DisplayServer.screen_get_refresh_rate(), 0.1) if DisplayServer.get_name() != "headless" else 0.0,
		"settings": _settings(), "battery_start": Budget.charge(), "heat_start": Budget.heat(), "parts": []}
	part = -1
	_next()


func _settings() -> Dictionary:
	var out := {}
	for key in ["graphics", "frame_limit", "dynamic", "battery", "traffic", "pedestrians", "mirrors", "shadows", "scale", "distance", "detail", "language"]: out[key] = game.profile.settings[key]
	return out


func _next() -> void:
	part += 1
	if part >= PARTS.size():
		_finish.call_deferred()
		return
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	var row: Array = PARTS[part]
	var stops: Array[Vector2] = []
	for p: Variant in row[1]: stops.append(Vector2(Plan.NODES[p].x, Plan.NODES[p].z) if p is String else p)
	_line = PackedVector2Array()
	for i in range(1, stops.size()):
		for p in game.roads.route(stops[i - 1], stops[i]):
			if _line.is_empty() or p.distance_to(_line[-1]) > 1.0: _line.append(p)
	for i in 3: # round the corners off
		var soft := PackedVector2Array([_line[0]])
		for k in range(1, _line.size()):
			var cut := minf(0.25, 9.0 / _line[k - 1].distance_to(_line[k]))
			soft.append(_line[k - 1].lerp(_line[k], cut))
			soft.append(_line[k - 1].lerp(_line[k], 1.0 - cut))
		soft.append(_line[-1])
		_line = soft
	_marks = PackedFloat32Array([0.0])
	for i in range(1, _line.size()): _marks.append(_marks[-1] + _line[i - 1].distance_to(_line[i]))
	_along = 6.0
	_leg = 1
	_clock = 0.0
	_last = 0
	_gaps = PackedFloat32Array()
	_scripts = 0.0
	_steps = 0.0
	_gpu = 0.0
	game.profile.settings.camera = row[4]
	_ride(true)
	game.traffic.reset()
	game.module("streamer").arrive()
	game.camera.snap()


func _spot(s: float) -> Vector2:
	while _leg < _marks.size() - 1 and _marks[_leg] < s: _leg += 1
	while _leg > 1 and _marks[_leg - 1] > s: _leg -= 1
	return _line[_leg - 1].lerp(_line[_leg], clampf((s - _marks[_leg - 1]) / maxf(0.001, _marks[_leg] - _marks[_leg - 1]), 0.0, 1.0))


func _ride(jump := false) -> void:
	var here := _spot(_along)
	var way := _spot(_along - 4.0).direction_to(_spot(_along + 4.0))
	var id: int = game.roads.segment_at(here, game.player.sim.segment)
	var aside: float = 0.0 if game.roads.is_one_way(id) else minf(3.5, game.roads.half_width(id) * 0.45)
	here += Vector2(-way.y, way.x) * aside
	if jump: game.player.teleport(here, atan2(-way.x, -way.y))
	var sim = game.player.sim
	sim.pos = here
	sim.yaw = atan2(-way.x, -way.y)
	sim.velocity = way * float(PARTS[part][2])
	sim.speed = float(PARTS[part][2]) * 3.6


func drive_step(dt: float) -> void:
	if not running or part >= PARTS.size(): return
	_test.step(0.0)
	game.profile.settings.camera = PARTS[part][4] # a save puts the player's own back
	_along = minf(_along + float(PARTS[part][2]) * dt, _marks[-1] - 5.0)
	_ride()


func frame(_dt: float) -> void:
	if not running or part >= PARTS.size() or game.game_state != "drive": return
	# The engine's own step is smoothed and limited; the clock is not.
	var now := Time.get_ticks_usec()
	var gap := (now - _last) / 1000.0 if _last > 0 else 0.0
	_last = now
	_clock += gap / 1000.0
	if _clock > WARM and gap > 0.0:
		_gaps.append(gap)
		_scripts += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
		_steps += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
		_gpu += RenderingServer.viewport_get_measured_render_time_gpu(get_viewport().get_viewport_rid())
	if _clock < float(PARTS[part][3]) + WARM: return
	var row := spread(_gaps)
	row.name = PARTS[part][0]
	row.script_ms = snappedf(_scripts / maxi(1, _gaps.size()), 0.01)
	row.physics_ms = snappedf(_steps / maxi(1, _gaps.size()), 0.01)
	row.gpu_ms = snappedf(_gpu / maxi(1, _gaps.size()), 0.01) # 0: the driver does not say
	row.scale = snappedf(get_viewport().scaling_3d_scale, 0.01)
	row.limit = Engine.max_fps
	row.draw_calls = int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	row.triangles = int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	row.memory_mb = roundi(Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0)
	row.heat = Budget.heat()
	row.gaps_ms = Array(_gaps).map(func(value: float) -> float: return snappedf(value, 0.1))
	report.parts.append(row)
	_next()


## What matters about a list of times between pictures, in milliseconds.
static func spread(gaps: PackedFloat32Array) -> Dictionary:
	if gaps.is_empty(): return {"pictures": 0}
	var sorted := gaps.duplicate()
	sorted.sort()
	var n := sorted.size()
	var sum := 0.0
	var over := [0, 0, 0]
	for gap in gaps:
		sum += gap
		for i in 3: over[i] += int(gap > [36.0, 50.0, 100.0][i])
	return {"pictures": n, "fps": snappedf(1000.0 * n / sum, 0.1), "p50": snappedf(sorted[ceili(n * 0.5) - 1], 0.1), "p95": snappedf(sorted[ceili(n * 0.95) - 1], 0.1),
		"p99": snappedf(sorted[ceili(n * 0.99) - 1], 0.1), "worst": snappedf(sorted[-1], 0.1), "over_36": over[0], "over_50": over[1], "over_100": over[2]}


func state_changed(state: String) -> void:
	if not running or state in ["drive", "countdown"]: return
	_stop()
	# A paused test is over, and its place on the route is no free drive to go on with.
	if state != "menu": game.back_to_menu.call_deferred()


func hud(state: Dictionary) -> void:
	if running and part < PARTS.size(): state.info = "Performance test    %d/%d" % [part + 1, PARTS.size()]


func before_save() -> void:
	if running: _put_back()


func _put_back() -> void:
	_test.put_back()
	game.profile.settings.camera = _camera


func _stop() -> void:
	running = false
	if game.profile.settings.dynamic == 0: RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), false)
	_put_back()
	_test.finish()


func _finish() -> void:
	report.battery_end = Budget.charge()
	report.heat_end = Budget.heat()
	report.date = Time.get_datetime_string_from_system(true)
	game.back_to_menu() # every system closes its drive, and state_changed() puts everything back
	var place := save()
	DisplayServer.clipboard_set(summary())
	var lines := PackedStringArray()
	for row: Dictionary in report.parts: lines.append("%d FPS, %d ms" % [roundi(row.get("fps", 0)), roundi(row.get("p99", 0))])
	game.interface.confirm("Performance test", "     ".join(lines) + "     The report was copied. Paste it into a message.", "OK", func(): pass)
	print("PERFORMANCE ", place, " ", summary())


## Everything but the single pictures, short enough for a message.
func summary() -> String:
	var short := report.duplicate(true)
	for row: Dictionary in short.parts: row.erase("gaps_ms")
	return JSON.stringify(short)


## To the Downloads folder where the system allows it, and always to the game's own.
func save() -> String:
	var text := JSON.stringify(report, "\t")
	var folders := ["user://"]
	if OS.has_feature("android"): folders.append(OS.get_system_dir(OS.SYSTEM_DIR_DOWNLOADS))
	var found := ""
	for folder: String in folders:
		if folder.is_empty(): continue
		var file := FileAccess.open(folder.path_join(FILE), FileAccess.WRITE)
		if file == null: continue
		file.store_string(text)
		file.close()
		found = folder.path_join(FILE)
	return found
