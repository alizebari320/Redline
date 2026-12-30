extends SceneTree
## Launch via benchmark.py to keep profiles, imports and graphics caches isolated.

const Settings = preload("res://core/settings.gd")
const WARMUP_US = 1500000
## 0.1 % lows need thousands of frames: use --seconds 30 or more on a real graphics card.
var sample_us := int(maxf(1.0, OS.get_environment("REDLINE_BENCH_SECONDS").to_float()) * 1000000.0)
var game


func _initialize() -> void:
	if not OS.has_environment("REDLINE_BENCH_START") or not OS.get_user_data_dir().begins_with(OS.get_environment("XDG_DATA_HOME") + "/"):
		push_error("Run scripts/benchmark.py to isolate user data.")
		quit(1)
		return
	_run.call_deferred()


func throttle(down: bool) -> void:
	var key := InputEventKey.new()
	key.physical_keycode = KEY_W
	key.keycode = KEY_W
	key.pressed = down
	Input.parse_input_event(key)
	Input.flush_buffered_events()


func sample(label: String) -> void:
	var warmup := Time.get_ticks_usec()
	while Time.get_ticks_usec() - warmup < WARMUP_US or (game.game_state == "drive" and game.elapsed < 1.5):
		await RenderingServer.frame_post_draw
	print("BENCH %s warm-up %.3f s" % [label, (Time.get_ticks_usec() - warmup) / 1000000.0])
	var intervals := PackedInt64Array()
	var sums := {"script": 0.0, "physics": 0.0, "render_cpu": 0.0, "gpu": 0.0, "draws": 0.0, "primitives": 0.0, "objects": 0.0}
	var vram := 0.0
	var view := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(view, true)
	var start := Time.get_ticks_usec()
	var last := start
	while last - start < sample_us:
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		intervals.append(now - last)
		last = now
		sums.script += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
		sums.physics += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
		sums.render_cpu += RenderingServer.viewport_get_measured_render_time_cpu(view) + RenderingServer.get_frame_setup_time_cpu()
		sums.gpu += RenderingServer.viewport_get_measured_render_time_gpu(view)
		sums.draws += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		sums.primitives += Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
		sums.objects += Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)
		vram = maxf(vram, Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED))
	RenderingServer.viewport_set_measure_render_time(view, false)
	var seconds := (last - start) / 1000000.0
	var frames := intervals.size()
	for key: String in sums: sums[key] /= frames
	intervals.sort()
	print("BENCH %s %d frames / %.3f s = %.1f FPS, 1%% low %.1f, 0.1%% low %.1f; p50/p95/p99/max %.2f/%.2f/%.2f/%.2f ms; %.0f draws, %.0f primitives; scale %.2f, MSAA %s; end %.0f km/h, %.1f m from spawn" % [
		label, frames, seconds, frames / seconds, low(intervals, 0.01), low(intervals, 0.001), at(intervals, .5), at(intervals, .95), at(intervals, .99), intervals[-1] / 1000.0,
		sums.draws, sums.primitives, root.scaling_3d_scale, ["off", "2x", "4x", "8x"][root.msaa_3d],
		game.player.speed, game.player.pos.distance_to(game.SPAWN)])
	# One line per scene for a spreadsheet; benchmark.py writes the header.
	print("CSV,%s,%s,%dx%d,%.2f,%d,%.1f,%.1f,%.1f,%.3f,%.3f,%.3f,%.3f,%.3f,%.3f,%.3f,%s,%.0f,%.0f,%.0f,%.1f,%.1f,%d,%d" % [label.replace(",", " "), RenderingServer.get_current_rendering_method(),
		root.size.x, root.size.y, root.scaling_3d_scale, frames, frames / seconds, low(intervals, 0.01), low(intervals, 0.001),
		seconds * 1000.0 / frames, at(intervals, .5), at(intervals, .99), intervals[-1] / 1000.0, sums.script, sums.physics, sums.render_cpu,
		"%.3f" % sums.gpu if sums.gpu > 0.0 else "", # some drivers cannot measure it
		sums.draws, sums.primitives, sums.objects, vram / 1048576.0, Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0,
		Performance.get_monitor(Performance.OBJECT_COUNT), Performance.get_monitor(Performance.OBJECT_NODE_COUNT)])


## Milliseconds at a share of the sorted frame times.
func at(sorted: PackedInt64Array, share: float) -> float:
	return sorted[ceili(sorted.size() * share) - 1] / 1000.0


## Average frame rate over the slowest share of frames, at least one frame.
func low(sorted: PackedInt64Array, share: float) -> float:
	var count := maxi(1, roundi(sorted.size() * share))
	var total := 0
	for i in range(sorted.size() - count, sorted.size()): total += sorted[i]
	return count * 1000000.0 / total


func _run() -> void:
	game = load("res://main.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	while not game.world_ready:
		await process_frame
	await RenderingServer.frame_post_draw
	var startup := Time.get_unix_time_from_system() - OS.get_environment("REDLINE_BENCH_START").to_float()
	var cache := OS.get_cmdline_user_args()[0]
	print("BENCH adapter %s, %s; driver %s; processor %s, %d threads" % [RenderingServer.get_video_adapter_vendor(), RenderingServer.get_video_adapter_name(),
		RenderingServer.get_video_adapter_api_version(), OS.get_processor_name(), OS.get_processor_count()])
	print("BENCH %s launch to menu %.3f s; %s %s; vsync=%d, max_fps=%d" % [cache, startup, DisplayServer.get_name(), root.size, DisplayServer.window_get_vsync_mode(), Engine.max_fps])
	if game.game_state != "menu" or game.profile.settings.graphics != 1 or "%dx%d" % [root.size.x, root.size.y] != OS.get_environment("REDLINE_BENCH_SIZE") or DisplayServer.window_get_vsync_mode() != DisplayServer.VSYNC_DISABLED or Engine.max_fps != 0:
		push_error("Expected a fresh Medium menu at the requested size with vsync and FPS cap disabled.")
		quit(1)
		return
	if cache == "warm":
		await measure_driving()
		await process_frame
		game.pause_drive()
		# Let the audio mixer release stopped driving loops before engine shutdown.
		await create_timer(0.25).timeout
	await process_frame
	game.free()
	await process_frame
	print("BENCH_PASS")
	quit()


func measure_driving() -> void:
	await sample("Menu (Medium)")
	for preset in Array(OS.get_environment("REDLINE_BENCH_PRESETS").split(",")).map(func(n): return n.to_int()):
		await process_frame
		if game.profile.settings.graphics != preset:
			game.change_setting("graphics", preset - game.profile.settings.graphics)
		game.traffic._random.seed = 12345
		game.command("restart") # Free Drive restart clears the saved position.
		throttle(true)
		await sample("Free Drive (%s)" % Settings.text("graphics", preset))
		throttle(false)
		if game.game_state != "drive" or game.player.pos.distance_to(game.SPAWN) < 20.0:
			push_error("Free Drive did not advance.")
			quit(1)
			return
