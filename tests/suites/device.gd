extends RefCounted
## The game as a phone app: first settings, budgets, frame rate, battery, background
## and back button. Also that a desktop notices none of it.

const Platform = preload("res://mobile/platform.gd")
const Device = preload("res://mobile/device.gd")
const Budget = preload("res://mobile/budget.gd")
const Blackbox = preload("res://mobile/blackbox.gd")
const Quality = preload("res://rendering/quality.gd")
const Core = preload("res://core/settings.gd")

var t
var game


func run(harness) -> void:
	t = harness
	_classes()
	Platform.forced = 0
	game = await t.launch()
	if game: await _desktop()
	if game: await t.close(game)
	for suffix in ["", ".bak"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path("user://driver.json" + suffix))
	Platform.forced = 1
	game = await t.launch()
	if game:
		_defaults()
		_budgets()
		await _rates()
		_resolution()
		await _battery()
		await _background()
		await _back()
		await _online()
		await _restart()
		await _loops()
		await _crash()
		await t.close(game)
	game = null
	Platform.forced = -1
	Budget.forced_charge = -2
	Quality.saver = false
	Engine.max_fps = 0
	AudioServer.set_bus_mute(0, false)


## Godot plays the sample at loop_end too. Behind the data, that ends the app on Android.
func _loops() -> void:
	game.start_mode("free")
	await t.create_timer(1.5).timeout
	var count := 0
	var good := true
	for kind in ["AudioStreamPlayer", "AudioStreamPlayer3D"]:
		for player in game.get_tree().root.find_children("*", kind, true, false):
			var sound: Variant = player.stream
			if sound is AudioStreamWAV and sound.loop_mode != AudioStreamWAV.LOOP_DISABLED:
				count += 1
				var width := 4 if sound.stereo else 2
				if sound.loop_end >= sound.data.size() / width or sound.data.slice(-width) != sound.data.slice(0, width):
					good = false
					print("loop past its end: ", player.get_path())
	t._check(good and count > 5, "%d repeating sounds stay inside their data" % count)
	var own := []
	_find_loops("res://", own)
	t._check(own == ["res://audio/synth.gd"], "loops are made in one place: %s" % [own])


func _find_loops(folder: String, found: Array) -> void:
	for file in DirAccess.get_files_at(folder):
		if file.ends_with(".gd") and FileAccess.get_file_as_string(folder.path_join(file)).contains("loop_mode = "): found.append(folder.path_join(file))
	for inner in DirAccess.get_directories_at(folder):
		if not inner.begins_with(".") and inner != "tests": _find_loops(folder.path_join(inner), found)


## A game that vanished while driving tells where, once, and comes back with light graphics.
func _crash() -> void:
	game.start_mode("free")
	await t.create_timer(0.3).timeout
	t._check(FileAccess.get_file_as_string(Blackbox.FILE).contains("drive: "), "the crash record follows the drive")
	_tell(Node.NOTIFICATION_APPLICATION_PAUSED)
	t._check(not FileAccess.file_exists(Blackbox.FILE), "an app that Android ends in the background has not crashed")
	_tell(Node.NOTIFICATION_APPLICATION_RESUMED)
	t._check(FileAccess.file_exists(Blackbox.FILE), "recording goes on after coming back")
	Blackbox.mark("drive: picture 3")
	var left := FileAccess.get_file_as_string(Blackbox.FILE)
	game.profile.settings.graphics = 2
	game.profile.settings.shadows = 3
	await t.close(game)
	t._check(not FileAccess.file_exists(Blackbox.FILE), "leaving properly removes the record")
	FileAccess.open(Blackbox.FILE, FileAccess.WRITE).store_string(left)
	game = await t.launch()
	t._check(Blackbox.last == "drive: picture 3" and game.interface.dialog_open(), "the next start says where the game stopped")
	t._check(game.profile.settings.graphics == 0 and game.profile.settings.shadows == 0, "and uses light graphics")
	game.interface.close_dialog()


func _choose(key: String, value: int) -> void:
	game.change_setting(key, value - game.profile.settings[key])


func _tell(what: int) -> void:
	game.propagate_notification(what)


func _classes() -> void:
	var gb := Budget.GB
	t._check(Budget.classify(int(3.7 * gb), 8, "Adreno (TM) 730") == 0, "little memory means Low")
	t._check(Budget.classify(int(7.4 * gb), 4, "") == 0, "few cores mean Low")
	for chip in ["Adreno (TM) 619", "Mali-G57 MC2", "Mali-G52", "Mali-T880", "PowerVR Rogue GE8320", "Mali-G310"]:
		t._check(Budget.classify(int(7.4 * gb), 8, chip) == 0, "%s is entry level" % chip)
	for chip in ["Adreno (TM) 740", "Mali-G78", "Mali-G715-Immortalis MC11", "Samsung Xclipse 920", "Unknown"]:
		t._check(Budget.classify(int(7.4 * gb), 8, chip) == 1, "%s can take Medium" % chip)
	for level in 2:
		var first := Budget.first_settings(level)
		for key: String in first:
			t._check(Core.TABLE.has(key) and first[key] >= 0 and first[key] <= Core.limit(key), "the first value of %s exists" % key)
	t._check(Core.text("frame_limit", Budget.first_settings(0).frame_limit) == "60", "phones start with a limit of 60")


func _desktop() -> void:
	for key: String in Core.TABLE:
		t._check(game.profile.settings[key] == Core.TABLE[key][2], "a desktop keeps its default for %s" % key)
	t._check(Engine.max_fps == 0, "no frame limit on a desktop")
	game.start_mode("free")
	_tell(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	_tell(Node.NOTIFICATION_APPLICATION_PAUSED)
	t._check(game.game_state == "drive" and not AudioServer.is_bus_mute(0), "phone notifications mean nothing on a desktop")
	_tell(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	t._check(game.game_state == "pause" and not AudioServer.is_bus_mute(0), "a desktop still pauses without focus and keeps its sound")
	t._check(Engine.max_fps == 0, "nor in its menus")
	await t.process_frame


func _defaults() -> void:
	var s: Dictionary = game.profile.settings
	var first := Budget.first_settings(Budget.device_class())
	for key: String in Core.TABLE:
		t._check(s[key] == first.get(key, Core.TABLE[key][2]), "a new phone profile has the right %s" % key)
	t._check(Engine.max_fps == 30, "menus run at 30")


func _budgets() -> void:
	var s: Dictionary = game.profile.settings.duplicate()
	var screen := Vector2(3200, 1440)
	for level in 4:
		s.graphics = level
		var q := Quality.resolve(s)
		t._check(roundi(Quality.render_scale(q, screen) * 1440.0) == Quality.PHONE_LINES[level], "preset %d draws at most %d lines" % [level, Quality.PHONE_LINES[level]])
		t._check(level == 3 or q.reflections == 0 and q.occlusion == 0 and q.motion_blur == 0, "preset %d reads no picture back" % level)
		t._check(level > 1 or not q.rain_lens and q.bloom == 0, "preset %d has no lens or glow pass" % level)
	t._check(Quality.render_scale(Quality.resolve(s), Vector2(1280, 590)) == 1.0, "a small screen is drawn in full")
	s.scale = 2
	t._check(is_equal_approx(Quality.render_scale(Quality.resolve(s), screen), 0.67), "a chosen render scale counts")
	Platform.forced = 0
	for level in 4:
		s = Core.defaults()
		s.graphics = level
		var q := Quality.resolve(s)
		t._check(Quality.PRESETS.keys().all(func(key): return key == "particles" or q[key] == Quality.PRESETS[key][level]) and q.lines == 0, "desktop preset %d is unchanged" % level)
	Platform.forced = 1


func _rates() -> void:
	t._check(Device.drive_limit(240, 59.94) == 60 and Device.drive_limit(120, 90.0) == 90, "a saved high limit stops at the display rate")
	t._check(Device.drive_limit(75, 120.0) == 75 and Device.drive_limit(30, 120.0) == 30, "a lower explicit cap wins")
	t._check(Device.drive_limit(0, 120.0) == 60 and Device.drive_limit(240, -1.0) == 60, "unlimited and an unknown panel have safe defaults")
	game.start_mode("free")
	t._check(Engine.max_fps == 60, "driving runs at 60")
	_choose("frame_limit", 1)
	t._check(Engine.max_fps == 30, "or at 30")
	# Two physics steps for every picture, and the same distance.
	var ran := []
	for fps in [60, 30]:
		game.player.teleport(game.SPAWN, 0.0)
		var from: Vector2 = game.player.pos
		Input.action_press("throttle")
		for i in 120:
			game._physics_process(1.0 / 60.0)
			if fps == 60 or i % 2 == 1: game._process(1.0 / fps)
		Input.action_release("throttle")
		ran.append(from.distance_to(game.player.pos))
	t._check(ran[0] > 5.0 and absf(ran[0] - ran[1]) < ran[0] * 0.03, "the car drives the same at 30 (%.1f and %.1f m)" % ran)
	_choose("frame_limit", 0)
	t._check(Engine.max_fps == 60, "no limit still means 60 on a phone")
	game.pause_drive()
	t._check(Engine.max_fps == 30, "the pause menu saves power")
	var touch := InputEventScreenTouch.new()
	touch.pressed = true
	game.get_viewport().push_input(touch)
	await t.process_frame
	t._check(Engine.max_fps == 60, "a touch brings menus up to speed")
	for i in 100: await t.process_frame
	t._check(Engine.max_fps == 30, "and they rest again")
	_choose("frame_limit", 2)


## Feed simulated frame durations to the actual phone controller and viewport.
func _resolution() -> void:
	game.start_mode("free")
	var screen = game.module("screen")
	var view: Window = game.get_window()
	var size := view.size
	_choose("frame_limit", 8)
	_choose("scale", 3) # 80% of 1080 lines
	view.size = Vector2i(2400, 1080)
	var top := view.scaling_3d_scale
	t._check(Engine.max_fps == 60 and game.profile.settings.frame_limit == 8 and is_equal_approx(top, 0.8), "a resize respects the display cap and the saved settings")
	for i in 90: screen.frame(0.25 if i == 12 else 1.0 / 60.0)
	t._check(is_equal_approx(view.scaling_3d_scale, top), "one 250 ms stall leaves the picture sharp")
	# 60 FPS on a 90 Hz panel can alternate between one and two refreshes.
	for i in 120: screen.frame((1.0 if i % 2 else 2.0) / 90.0)
	t._check(is_equal_approx(view.scaling_3d_scale, top), "uneven cadence on budget retains the chosen scale")
	for i in 18:
		screen.frame((1.0 if i % 3 else 2.0) / 60.0)
		if view.scaling_3d_scale < top: break # start the recovery trace on a fresh window
	t._check(view.scaling_3d_scale < top, "repeated missed refreshes lower the scale")
	var reduced := view.scaling_3d_scale
	for i in 150: screen.frame(0.0175) # just outside the recovery margin
	for i in 60: screen.frame(1.0 / 60.0)
	t._check(is_equal_approx(view.scaling_3d_scale, reduced), "marginal frames do not count toward recovery")
	for i in 90: screen.frame(1.0 / 60.0)
	t._check(view.scaling_3d_scale > reduced, "two steady seconds earn a step back up")

	# A scene that misses every other refresh at 80% but holds 60 FPS at 76%.
	_choose("frame_limit", 2)
	var elapsed := 0.0
	var first_drop := 0.0
	var changes := 0
	for i in 1200:
		var before := view.scaling_3d_scale
		var dt := 1.0 / 30.0 if before > 0.77 else 1.0 / 60.0
		elapsed += dt
		screen.frame(dt)
		if not is_equal_approx(before, view.scaling_3d_scale):
			if changes == 0: first_drop = elapsed
			changes += 1
	var held := view.scaling_3d_scale
	t._check(first_drop >= 0.2 and first_drop <= 0.33, "sustained misses get a prompt response")
	t._check(changes <= 8 and is_equal_approx(held, 0.76), "failed steps back off and hold the last good scale")
	for i in 1080: screen.frame(1.0 / 60.0)
	t._check(is_equal_approx(view.scaling_3d_scale, top), "a lighter scene recovers to the selected scale")
	print("NOTE simulated phone: 250 ms spike kept %.2f; 33 ms frames triggered a drop at %.0f ms; %d changes over %.1f s, held %.2f, recovered %.2f" % [top, first_drop * 1000.0, changes, elapsed, held, view.scaling_3d_scale])
	for i in 120: screen.frame(1.0 / 30.0)
	t._check(roundi(view.scaling_3d_scale * 1080.0) == 480, "prolonged overload stops at 480 lines")
	game.pause_drive()
	screen.frame(1.0 / 30.0)
	t._check(is_equal_approx(view.scaling_3d_scale, top), "the pause menu restores the chosen picture")
	game.command("resume")
	_choose("frame_limit", 1)
	for i in 90: screen.frame(1.0 / 30.0)
	t._check(is_equal_approx(view.scaling_3d_scale, top), "30 FPS is steady at a 30 FPS cap")
	# Change only the effective cap mid-window, as on a panel switching rates.
	Engine.max_fps = 60
	for i in 16: screen.frame(1.0 / 60.0)
	t._check(is_equal_approx(view.scaling_3d_scale, top), "the new cap ignores samples from the previous refresh rate")
	_choose("frame_limit", 2)
	_choose("dynamic", 0)
	for i in 90: screen.frame(1.0 / 30.0)
	t._check(is_equal_approx(view.scaling_3d_scale, top), "turning off dynamic resolution locks the chosen scale")
	_choose("dynamic", 1)
	_choose("scale", 0)
	view.size = size


func _battery() -> void:
	var device = game.module("device")
	game.start_mode("free")
	var calm: Dictionary = game.module("graphics").quality
	Budget.forced_charge = 12
	device.frame(60.0)
	t._check(device.saving and Engine.max_fps == 30, "automatic saving starts below 20%")
	var lean: Dictionary = game.module("graphics").quality
	t._check(lean.shadows <= calm.shadows and lean.particles <= calm.particles and lean.bloom == 0, "and lowers effects")
	Budget.forced_charge = 22
	device.frame(60.0)
	t._check(device.saving, "it does not flicker around the limit")
	Budget.forced_charge = 60
	device.frame(60.0)
	t._check(not device.saving and Engine.max_fps == 60, "and stops when charged")
	Budget.forced_charge = -1
	device.frame(60.0)
	t._check(not device.saving, "an unknown charge saves nothing")
	_choose("scale", 5)
	_choose("battery", 1)
	t._check(device.saving and Engine.max_fps == 30, "On saves always")
	t._check(game.module("graphics").quality.lines == 720, "switching the saver on applies its graphics cap immediately")
	_choose("battery", 0)
	t._check(game.module("graphics").quality.lines == 0 and game.profile.settings.scale == 5, "switching it off immediately restores the manual scale")
	_choose("scale", 0)
	Budget.forced_charge = 5
	device.frame(60.0)
	t._check(not device.saving and Engine.max_fps == 60, "Off never does")
	_choose("battery", 2)
	Budget.forced_charge = 90
	device.frame(60.0)


func _background() -> void:
	game.start_mode("free")
	game.player.teleport(game.roads.confine(Vector2(-476.5, 120)), 0.0)
	var at: Vector2 = game.player.pos
	game.profile.credits += 77
	_tell(Node.NOTIFICATION_APPLICATION_PAUSED)
	# Not one more frame: this is where Android may end the process.
	var saved = game.Profile.new()
	saved.restore()
	t._check(saved.credits == game.profile.credits and saved.saved_pos.distance_to(at) < 0.5, "going to the background saves at once")
	t._check(game.game_state == "pause" and AudioServer.is_bus_mute(0), "pauses and is silent")
	var toast_left: float = game.message_time
	game.toast("still here", 3.0)
	_tell(Node.NOTIFICATION_APPLICATION_RESUMED)
	_tell(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	game._process(7200.0)
	t._check(game.game_state == "pause" and not AudioServer.is_bus_mute(0), "it comes back in the pause menu with sound")
	t._check(game.message_time > 2.5, "and time did not run on")
	game.command("resume")
	t._check(game.game_state == "drive" and game.player.pos.distance_to(at) < 0.5, "the drive goes on where it was")
	_tell(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	t._check(game.game_state == "pause" and AudioServer.is_bus_mute(0), "a phone call pauses too")
	_tell(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	t._check(not AudioServer.is_bus_mute(0), "the sound returns after it")
	_choose("sound", 0)
	_tell(Node.NOTIFICATION_APPLICATION_PAUSED)
	_tell(Node.NOTIFICATION_APPLICATION_RESUMED)
	t._check(AudioServer.is_bus_mute(0), "a muted game stays muted")
	_choose("sound", 7)
	game.back_to_menu()
	_tell(Node.NOTIFICATION_APPLICATION_PAUSED)
	_tell(Node.NOTIFICATION_APPLICATION_RESUMED)
	t._check(game.game_state == "menu", "menus stay where they are")
	await t.process_frame


func _press_back() -> void:
	_tell(Node.NOTIFICATION_WM_GO_BACK_REQUEST)


func _back() -> void:
	game.start_mode("free")
	_press_back()
	t._check(game.game_state == "pause", "back pauses the drive")
	_press_back()
	t._check(game.game_state == "drive", "back in the pause menu drives on")
	game.command("map")
	_press_back()
	t._check(game.game_state == "drive", "back closes the map")
	game.pause_drive()
	game.command("settings")
	_press_back()
	t._check(game.game_state == "pause", "back leaves the settings")
	game.back_to_menu()
	for page in ["garage", "events", "career", "page:multiplayer"]:
		game.command(page)
		t._check(game.game_state != "menu", "%s opens" % page)
		_press_back()
		t._check(game.game_state == "menu", "back leaves %s" % page)
	_press_back()
	t._check(game.interface.dialog_open() and not game.quitting, "back on the title screen asks first")
	_press_back()
	t._check(not game.interface.dialog_open() and not game.quitting and game.game_state == "menu", "back again closes the question")
	await t.process_frame


func _online() -> void:
	var online = game.module("online")
	t._check(online.host("Phone", "", 2, false, 47391) == "", "a phone can host")
	for i in 60: await t.process_frame
	t._check(online.connected(), "the phone is online")
	_tell(Node.NOTIFICATION_APPLICATION_PAUSED)
	t._check(not online.connected(), "the background ends the session cleanly")
	_tell(Node.NOTIFICATION_APPLICATION_RESUMED)
	await t.process_frame
	await t.process_frame
	t._check(not online.hosting() and game.message_time > 0.0 and "background" in game.message, "and says so")
	game.back_to_menu()


## A copy of a desktop save works, and the next start continues at the saved place.
func _restart() -> void:
	game.start_mode("free")
	game.player.teleport(game.roads.confine(Vector2(-476.5, 60)), 0.0)
	var at: Vector2 = game.player.pos
	game.profile.settings.renderer = 0
	game.profile.settings.fullscreen = 2
	game.profile.settings.graphics = 3
	game.profile.settings.frame_limit = 8
	_tell(Node.NOTIFICATION_APPLICATION_PAUSED)
	game.free() # killed: no goodbye
	for i in 6: await t.process_frame
	game = await t.launch()
	if game == null: return
	t._check(game.profile.settings.graphics == 3 and game.profile.settings.frame_limit == 8, "a desktop save keeps its choices")
	game.start_mode("free")
	t._check(game.player.pos.distance_to(at) < 0.5, "the drive continues after a kill")
