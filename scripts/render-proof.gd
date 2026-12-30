extends SceneTree

var game
var dest: String
var captures = 0

func _initialize() -> void:
	if not isolated():
		printerr("Run scripts/check-render.py to isolate profile and photo writes.")
		quit(2)
		return
	dest = OS.get_cmdline_user_args()[0]
	_run.call_deferred()

static func isolated() -> bool:
	var data = OS.get_user_data_dir().get_base_dir()
	return data.get_file() == "XDG_DATA_HOME" and data.get_base_dir().get_file().begins_with("redline-render-")

func frames(count: int) -> void:
	for i in count: await process_frame

func key(code: int, down: bool) -> void:
	var press = InputEventKey.new()
	press.physical_keycode = code
	press.keycode = code
	press.pressed = down
	Input.parse_input_event(press)
	Input.flush_buffered_events()

func tap(code: int) -> void:
	key(code,true)
	key(code,false)

# Skip drawing frames nobody saves; software rendering is slow. This relies on --fixed-fps to keep
# game time correct, and must go if the game gains GPU particles. Leave Vulkan alone: its temporal
# effects need consecutive drawn frames.
func drawing(on: bool) -> void:
	RenderingServer.render_loop_enabled = on or RenderingServer.get_current_rendering_method() != "gl_compatibility"

func snap(label: String) -> void:
	drawing(true)
	await frames(2)
	await RenderingServer.frame_post_draw
	var image = root.get_texture().get_image()
	assert(image.get_width()>0)
	assert(image.save_png(dest+"/"+label+".png")==OK)
	print("SHOT ",label," ",image.get_size()," / ",game.game_state," / ",game.mode," / ",roundi(game.player.speed)," km/h; draws ",int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))," primitives ", int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)))
	captures += 1
	drawing(false)

func _run() -> void:
	var capture = AudioEffectCapture.new()
	capture.buffer_length = 0.5
	AudioServer.add_bus_effect(0,capture)
	game = load("res://main.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	for i in 120:
		if game.world_ready: break
		await process_frame
	assert(game.game_state=="menu")
	await frames(16)
	await snap("title")
	tap(KEY_ENTER)
	assert(game.game_state=="drive")
	capture.clear_buffer()
	key(KEY_W,true)
	await frames(98)
	assert(game.player.speed>10)
	await snap("harbor")
	key(KEY_SHIFT,true)
	await frames(40)
	await snap("boost")
	var samples = capture.get_buffer(capture.get_frames_available())
	var peak = 0.0
	for sample in samples:
		peak = maxf(peak, absf(sample.x))
	print("Engine mix: ",samples.size()," stereo frames, peak ",peak)
	assert(samples.size() > 1000 and peak > .01 and peak < 1.0)
	AudioServer.remove_bus_effect(0,0)
	key(KEY_SHIFT,false)
	key(KEY_W,false)
	tap(KEY_C)
	await snap("cockpit")
	tap(KEY_C)
	await snap("hood")
	tap(KEY_C)
	await snap("bumper")
	tap(KEY_C)
	tap(KEY_M)
	assert(game.game_state=="map")
	tap(KEY_DOWN)
	tap(KEY_DOWN)
	tap(KEY_ENTER)
	assert(game.nav.route.size()>1)
	await snap("gps")
	tap(KEY_M)
	tap(KEY_ESCAPE)
	game.command("menu")
	game.command("garage")
	game.command("engine")
	game.interface.focus = 5
	await snap("upgrades")
	tap(KEY_E)
	game.interface.focus = 0
	await snap("garage")
	game.command("back")
	game.command("settings")
	await snap("settings")
	game.command("back")
	game.command("career")
	await snap("career")
	game.command("back")
	game.command("events")
	await snap("events")
	tap(KEY_ENTER)
	assert(game.mode=="race")
	await snap("grid")
	key(KEY_W,true)
	await frames(252)
	assert(game.game_state=="drive" and game.events.rivals.size()==3)
	await snap("race")
	key(KEY_W,false)
	game.pause_drive()
	game.command("settings")
	game.command("time",2)
	game.command("weather",1)
	game.command("back")
	game.command("resume")
	await frames(40)
	await snap("midnight")
	game.start_mode("pursuit")
	assert(game.traffic.heat>0)
	await snap("pursuit")
	game.back_to_menu()
	game.command("settings")
	game.command("weather",-1)
	game.command("time",-1)
	game.command("back")
	game.start_mode("free")
	game.set_destination(Vector2.INF)
	game.player.teleport(Vector2(-138,game.roads.bridge_z+3.5),-PI/2)
	game.camera.snap()
	key(KEY_W,true)
	await frames(100)
	await snap("bridge")
	key(KEY_W,false)
	tap(KEY_P)
	await snap("photo")
	drawing(true)
	tap(KEY_ENTER)
	await frames(4)
	var files = DirAccess.get_files_at("user://photos")
	assert(files.size() == 1 and files[0].ends_with(".png"))
	var photo = Image.load_from_file("user://photos/"+files[0])
	assert(photo != null and photo.get_size() == root.size)
	print("Saved clean photo: ",photo.get_size())
	tap(KEY_P)
	game.back_to_menu()
	await frames(10)
	print("RENDER_PASS ",captures)
	game.command("quit")
