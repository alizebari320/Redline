extends SceneTree
## Launch via benchmark.py to keep profiles, imports and graphics caches isolated.

const PRESETS = ["Low", "Medium", "High"]
const WARMUP_US = 1500000
const SAMPLE_US = 4000000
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
	var calls := 0.0
	var primitives := 0.0
	var start := Time.get_ticks_usec()
	var last := start
	while last - start < SAMPLE_US:
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		intervals.append(now - last)
		last = now
		calls += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		primitives += Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
	var seconds := (last - start) / 1000000.0
	var frames := intervals.size()
	intervals.sort()
	print("BENCH %s %d frames / %.3f s = %.1f FPS; p50/p95/p99 %.2f/%.2f/%.2f ms; %.0f draws, %.0f primitives; scale %.2f, MSAA %s; end %.0f km/h, %.1f m from spawn" % [
		label, frames, seconds, frames / seconds, intervals[ceili(frames * .5) - 1] / 1000.0,
		intervals[ceili(frames * .95) - 1] / 1000.0, intervals[ceili(frames * .99) - 1] / 1000.0,
		calls / frames, primitives / frames, root.scaling_3d_scale, ["off", "2x", "4x", "8x"][root.msaa_3d],
		game.player.speed, game.player.pos.distance_to(game.SPAWN)])


func _run() -> void:
	game = load("res://main.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	while not game.world_ready:
		await process_frame
	await RenderingServer.frame_post_draw
	var startup := Time.get_unix_time_from_system() - OS.get_environment("REDLINE_BENCH_START").to_float()
	var cache := OS.get_cmdline_user_args()[0]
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
	for preset in [1, 0, 2]:
		await process_frame
		if game.profile.settings.graphics != preset:
			game.change_setting("graphics", preset - game.profile.settings.graphics)
		game.traffic._random.seed = 12345
		game.command("restart") # Free Drive restart clears the saved position.
		throttle(true)
		await sample("Free Drive (%s)" % PRESETS[preset])
		throttle(false)
		if game.game_state != "drive" or game.player.pos.distance_to(game.SPAWN) < 20.0:
			push_error("Free Drive did not advance.")
			quit(1)
			return
