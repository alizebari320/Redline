extends Node3D

const Profile = preload("res://profile.gd")
const Settings = preload("res://core/settings.gd")
const Camera = preload("res://camera_rig.gd")
const Climate = preload("res://climate.gd")
const Navigator = preload("res://navigation.gd")
const Actions = preload("res://core/input_actions.gd")
const Buses = preload("res://core/audio_buses.gd")
const Modules = preload("res://core/modules.gd")
const Dress = preload("res://vehicles/customization.gd")
const Registry = preload("res://missions/registry.gd")
const Renderer = preload("res://rendering/renderer.gd")
const Cockpit = preload("res://vehicles/cockpit.gd")
const Warmup = preload("res://rendering/warmup.gd")
const Platform = preload("res://mobile/platform.gd")
const Budget = preload("res://mobile/budget.gd")
const Blackbox = preload("res://mobile/blackbox.gd")
const SPAWN = Vector2(-476.5,265)
const ROUTE_EVENTS = ["race", "drift", "drag", "time"]
var profile = Profile.new()
var camera = Camera.new()
var climate = Climate.new()
var nav = Navigator.new()
var navigation:
	get: return nav
var game_state = "loading"
var mode = "free"
var _hud_wait := 0.0
var career_mode = false
var garage_id = 0
var last_page = "menu"
var resumed_state = "drive"
var message = ""
var message_time = 0.0
var countdown = 0.0
var elapsed = 0.0
var result: Dictionary = {}
var save_in = 8.0
var free_restore = false
var hud_enabled = true
var photo_info = true
var photo_origin = "drive"
var saving_photo = false
var lights_override = -1
var stats = {}
var world_ready = false
var quitting = false
var roads
var city
var cars
var player
var body
var events
## The running mode: events, a missions/ script, or null in free drive and pursuit.
var activity
var traffic
var hud
var effects
var interface
var headlights = SpotLight3D.new()
var brake_light = OmniLight3D.new()
var device = -1
var using_pad = false
var _pointer_time := 0.0
var last_warning = 0.0
var modules: Dictionary = {}
var _modes: Dictionary = {}
var _shift = 0
var _opened_from: Array[String] = []

func _stage(amount: float, description: String) -> void:
	interface.progress = amount
	interface.stage = description
	Blackbox.mark("loading %d%% %s" % [roundi(amount*100),description])
	interface.queue_redraw()
	if DisplayServer.get_name() != "headless": await get_tree().process_frame

func _ready() -> void:
	# Only cars are drawn between physics steps, see vehicles/glide.gd.
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	if Renderer.guard(get_tree()): return
	get_tree().auto_accept_quit = false
	if Platform.mobile(): Blackbox.open()
	get_viewport().disable_3d = true # nothing to see until _reveal()
	profile.select_slot(profile.last_slot())
	if Platform.mobile() and not FileAccess.file_exists(profile.file) and not FileAccess.file_exists(profile.file+".bak"):
		profile.settings.merge(Budget.first_settings(Budget.device_class()),true)
	profile.restore()
	preload("res://core/badini.gd").enabled = profile.settings.language == 1
	if Blackbox.failed_driving(): profile.settings.merge(Budget.gentle_settings(),true)
	Buses.install()
	_bind_controls()
	if not Platform.mobile():
		DisplayServer.window_set_title("Alpha Go")
		DisplayServer.window_set_min_size(Vector2i(800,450))
	var layer = CanvasLayer.new()
	add_child(layer)
	interface = load("res://interface.gd").new()
	layer.add_child(interface)
	interface.setup(self)
	if profile.settings.fullscreen: _fullscreen(profile.settings.fullscreen)
	await _stage(.08,"Opening Port Azure")
	device = Input.get_connected_joypads()[0] if not Input.get_connected_joypads().is_empty() else -1
	using_pad = device >= 0
	Input.joy_connection_changed.connect(_controller_changed)
	roads = load("res://roads.gd").new()
	add_child(roads)
	roads.setup()
	await _stage(.32,"Mapping the coast")
	city = load("res://city.gd").new()
	add_child(city)
	city.setup()
	await _stage(.58,"Lighting the skyline")
	add_child(climate)
	climate.setup(roads,city)
	add_child(nav)
	nav.setup(roads)
	cars = load("res://cars.gd")
	player = load("res://drive.gd").new()
	add_child(player)
	add_child(camera)
	camera.setup(player,roads)
	headlights.position = Vector3(0,.7,-2.1)
	headlights.rotation.x = -.12
	headlights.spot_range = 72.0
	headlights.spot_angle = 40
	headlights.spot_angle_attenuation = .5
	headlights.spot_attenuation = .75
	headlights.light_color = Color("ffefda")
	headlights.shadow_enabled = false
	player.add_child(headlights)
	brake_light.position = Vector3(0,.6,2.24)
	brake_light.light_color = Color("ff3020")
	brake_light.omni_range = 3.6
	brake_light.light_cull_mask = 0xFFFFF & ~Cockpit.CABIN_LAYER # or it turns the cabin red at night
	player.add_child(brake_light)
	garage_id = profile.active
	_prepare_car(garage_id)
	await _stage(.72,"Preparing your garage")
	traffic = load("res://traffic.gd").new()
	add_child(traffic)
	traffic.setup(roads,player)
	events = load("res://events.gd").new()
	add_child(events)
	events.setup(roads,player)
	await _stage(.87,"Starting race control")
	effects = load("res://effects.gd").new()
	add_child(effects)
	effects.setup(player,camera)
	hud = load("res://hud.gd").new()
	layer.add_child(hud)
	layer.move_child(interface,-1)
	hud.setup(roads)
	hud.hide()
	await _stage(.9,"Starting race control")
	for path in Modules.LIST:
		var module = load(path).new()
		module.name = path.get_file().get_basename()
		add_child(module)
		modules[path.get_file().get_basename()] = module
	for module in modules.values(): module.setup(self)
	_apply_settings()
	interface.prepare()
	await _reveal()
	await _stage(1.0,"Ready to drive")
	world_ready = true
	back_to_menu()
	if not profile.warning.is_empty(): toast(profile.warning,5.0)
	if Blackbox.failed_driving():
		interface.confirm("The game closed itself","It stopped while driving. Graphics are now on Low to be safe. Report: "+Blackbox.report(),"OK",func(): pass)

## Draw the city step by step behind the loading screen, with its final settings and lights.
func _reveal() -> void:
	if DisplayServer.get_name() == "headless":
		get_viewport().disable_3d = false
		return
	traffic.visible = false
	brake_light.visible = Platform.mobile()
	camera.showroom(0)
	var groups = Warmup.groups(self)
	for group in groups:
		for item in group: item.visible = false
	get_viewport().disable_3d = false
	# With headlights as in the menu and, on a phone, without them as by day.
	var passes = [false,true] if Platform.mobile() else [true]
	var step = 0.0
	for lit in passes:
		headlights.visible = lit
		for group in groups:
			await _stage(.92+.07*step/(groups.size()*passes.size()),"Turning on the lights")
			step += 1.0
			for item in group:
				if is_instance_valid(item): item.visible = true
		await _stage(.99,"Turning on the lights")
		if lit != passes[-1]:
			for group in groups:
				for item in group:
					if is_instance_valid(item): item.visible = false
	# The driver's seat has materials of its own. Without this the first change to the
	# cockpit would stop the drive while they are prepared.
	if camera.dashboard:
		camera.dashboard.visible = true
		await _stage(.99,"Turning on the lights")
		camera.dashboard.visible = false
	await _stage(.99,"Turning on the lights")

func module(key: String):
	return modules.get(key)

func _bind_controls() -> void:
	Actions.install(profile.record("bindings"), profile.settings.deadzone)

func _controller_changed(_device: int, _connected: bool) -> void:
	interface.stick_neutral.fill(true)
	device = Input.get_connected_joypads()[0] if not Input.get_connected_joypads().is_empty() else -1
	if device < 0: using_pad = false

func _prepare_car(id: int) -> void:
	player.setup(roads,id,profile.cars[id].duplicate())
	player.teleport(SPAWN,0.0)
	_drive_rules()
	stats = player.specs(id)
	_model(id)

## Driver aids and simulation depth from the settings menu.
func _drive_rules() -> void:
	var s = profile.settings
	var sim = player.sim
	sim.gearbox = s.gearbox
	sim.damage_mode = s.damage
	sim.fuel_on = s.fuel == 1
	sim.abs_on = s.abs == 1
	sim.traction_control = s.traction == 1
	sim.stability_control = s.stability == 1
	sim.steering_assist = s.countersteer == 1
	if s.damage == 0: sim.repair()

func _model(id: int) -> void:
	if is_instance_valid(body):
		body.hide()
		body.queue_free()
	var custom = profile.cars[id]
	body = Dress.build(id,custom,profile.paint(id),profile.settings.graphics)
	player.add_child(body)
	camera.set_model(body,Dress.cockpit(id,custom))
	headlights.light_color = Dress.lamp_light(id,custom)

func _fullscreen(mode_index: int) -> void:
	if DisplayServer.get_name() == "headless" or Platform.mobile(): return
	DisplayServer.window_set_mode([DisplayServer.WINDOW_MODE_WINDOWED,DisplayServer.WINDOW_MODE_FULLSCREEN,DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN][mode_index])

func _apply_settings() -> void:
	var s = profile.settings
	preload("res://core/badini.gd").enabled = s.language == 1
	climate.apply(s)
	Buses.apply(s)
	_drive_rules()
	effects.set_volume(1.0 if s.sound else 0.0)
	traffic.steady = s.get("flashes", 1) == 0
	_density()
	for module in modules.values(): module.settings_changed(s)

func _density() -> void:
	var density: float = [0.0,0.34,.70,1.0][profile.settings.traffic]
	if activity and not Registry.TABLE[mode].traffic: density = 0.0
	traffic.set_density(density)

func _screen(state: String, focus: int = 0) -> void:
	game_state = state
	var driving = state in ["drive","countdown"]
	hud.visible = driving and (hud_enabled or state=="countdown")
	interface.visible = not driving
	interface.show_screen(state,focus)
	effects.pause_effects(not driving)
	Blackbox.mark("drive: started" if driving else state)
	_pointer_time = 0.0
	if not Platform.mobile(): Input.mouse_mode = Input.MOUSE_MODE_HIDDEN if driving else Input.MOUSE_MODE_VISIBLE
	for module in modules.values(): module.state_changed(state)
	if OS.is_stdout_verbose(): print("REDLINE state: ",state)

## While driving the file is written beside the game. Before a pause, which may be the last
## the app hears, "surely" waits until it is on disk.
func _save(surely: bool = false) -> void:
	if not world_ready: return
	if free_restore and mode == "free" and player.pos.is_finite():
		profile.saved_pos = player.pos
		profile.saved_yaw = player.yaw
	for module in modules.values(): module.before_save()
	if not (profile.save_soon() if game_state == "drive" and not surely else profile.save()): toast(profile.warning,5)
	save_in = 8.0

func _quit_game() -> void:
	if quitting: return
	quitting = true
	_save(true)
	Blackbox.close()
	if world_ready:
		world_ready = false
		effects.pause_effects(true)
		effects.set_volume(0.0)
		# The audio mixer runs in real time, even with a fixed simulation FPS.
		# Allow it to retire the stopped voices before releasing their samples.
		var deadline = Time.get_ticks_msec() + 150
		while Time.get_ticks_msec() < deadline:
			if DisplayServer.get_name() == "headless":
				OS.delay_msec(5)
			await get_tree().process_frame
	get_tree().quit()

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST: _quit_game()
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and world_ready and game_state in ["drive","countdown"]:
		pause_drive()

func back_to_menu() -> void:
	if not world_ready: return
	if free_restore: _save()
	free_restore = false
	_end_activity()
	traffic.clear_pursuit()
	traffic.visible = false
	nav.navigate(Vector2.INF)
	mode = "free"
	career_mode = false
	garage_id = profile.active
	_prepare_car(garage_id)
	last_page = "menu"
	camera.showroom(0)
	_screen("menu")

func _end_activity() -> void:
	events.cancel()
	if activity and activity != events: activity.cancel()
	activity = null

## The object that runs a mode; missions/ scripts are created on first use.
func _runner(id: String):
	if id in ROUTE_EVENTS: return events
	var path: String = Registry.TABLE.get(id,{}).get("script","")
	if path.is_empty(): return null
	if not _modes.has(path):
		_modes[path] = load(path).new()
		add_child(_modes[path])
		_modes[path].setup(self)
	return _modes[path]

func start_mode(next: String, contract: bool = false, spawn := Vector2.INF) -> void:
	if not world_ready or (next != "free" and not Registry.TABLE.has(next)): return
	if free_restore: _save()
	free_restore = false
	_end_activity()
	traffic.clear_pursuit()
	nav.navigate(Vector2.INF)
	mode = next
	career_mode = contract
	Blackbox.mark("drive: car, "+next)
	message_time = 0
	elapsed = 0
	last_warning = 0
	_prepare_car(profile.active)
	player.damage = 0
	activity = _runner(mode)
	if activity:
		activity.start(mode)
	elif mode == "free":
		if spawn.is_finite():
			player.teleport(spawn, -PI * 0.5)
			profile.waypoint = Vector2.INF
		elif profile.saved_pos.is_finite(): player.teleport(roads.confine(profile.saved_pos),profile.saved_yaw)
		nav.navigate(profile.waypoint)
		nav.refresh(player.pos)
		free_restore = true
	else:
		player.teleport(Vector2(3.5,400),0.0)
	Blackbox.mark("drive: traffic")
	_density()
	traffic.reset()
	traffic.visible = not activity or Registry.TABLE[mode].traffic
	traffic.set_enforcement(not activity or Registry.TABLE[mode].police)
	if mode == "pursuit": traffic.start_pursuit(2)
	camera.snap()
	camera.drive(0.0,profile.settings.camera,false,false)
	Blackbox.mark("drive: effects")
	effects.reset_drive()
	for key in modules:
		Blackbox.mark("drive: ready "+key)
		modules[key].reset_drive()
	hud_enabled = true
	_hud_wait = 0.0
	countdown = 0.0 if mode == "free" else 3.0
	_screen("drive" if mode=="free" else "countdown")
	if mode == "free" and not Actions.touch:
		toast("RT / LT  •  Drive     A  •  Drift     X  •  Nitro" if using_pad else "WASD  •  Drive     SPACE  •  Drift     SHIFT  •  Nitro",4.2)
	elif mode != "free": effects.cue("tick")
	_update_hud()

func pause_drive() -> void:
	if game_state not in ["drive","countdown"]: return
	resumed_state = game_state
	_save(true)
	_screen("pause")

func toast(text: String, seconds: float = 2.1) -> void:
	message = text
	message_time = seconds

func _finish(won: bool, detail: String, seconds: float) -> void:
	var record = won and seconds > 0 and seconds < profile.best.get(mode, INF)
	var advanced = profile.award(mode,won,seconds,career_mode)
	result = {"won":won,"advanced":advanced,"detail":detail,"time":seconds,"record":record}
	message_time = 0.0
	_screen("result")
	if not profile.warning.is_empty(): toast(profile.warning, 5)
	effects.cue("win" if won else "lose")

func change_setting(key: String, delta: int) -> void:
	var s = profile.settings
	s[key] = posmod(s[key]+delta,Settings.limit(key)+1)
	if key == "graphics" and Profile.Catalog.Extra.MODELS.has(player.sim.spec.model): _model(player.car_id)
	if key=="fullscreen": _fullscreen(s.fullscreen)
	if key == "deadzone": _bind_controls()
	elif key == "sound" or key in Buses.BUSES.values():
		Buses.apply(s)
		effects.set_volume(1.0 if s.sound else 0.0)
	elif key not in ["camera","shake","fps","fullscreen","steering"]: _apply_settings()
	if key == "camera" and last_page == "pause": camera.drive(0,s.camera,false,false)
	if key == "sound": effects.cue("tick")
	_save()

func garage_action(key: String, direction: int) -> void:
	var choice = profile.cars[garage_id]
	if key == "car":
		module("showroom").show_car(posmod(garage_id+direction,Profile.NAMES.size()))
		message_time = 0.0
		return
	if key == "equip":
		if not profile.select_car(garage_id): return
		toast(Profile.NAMES[garage_id]+" equipped")
		if not profile.warning.is_empty(): toast(profile.warning,5)
		return
	if key in ["paint","wheel"]: choice.custom.erase(key) # the swatch replaces a custom job
	match key:
		"paint": choice.paint = posmod(choice.paint+direction,Profile.SWATCHES.size())
		"wheel": choice.wheel = posmod(choice.wheel+direction,4)
		"wing": choice.wing = not choice.wing
		"engine", "tires", "nitro", "brakes", "suspension", "weight", "turbo":
			if profile.tune(garage_id,key):
				toast(key.capitalize()+" upgraded to stage "+str(choice[key]))
				if not profile.warning.is_empty(): toast(profile.warning,5)
			else: toast("Fully upgraded")
			return
	_model(garage_id)
	_save()

func set_destination(location: Vector2) -> void:
	nav.navigate(location)
	nav.refresh(player.pos)
	profile.waypoint = nav.target
	toast("GPS destination set" if nav.target.is_finite() else "Route cleared")
	_save()

func command(key: String, direction: int = 1) -> void:
	if not world_ready: return
	effects.cue("select")
	if game_state == "settings" and key in Settings.TABLE:
		change_setting(key,direction)
		return
	if key.begins_with("page:"):
		_opened_from.append(game_state)
		_screen(key.substr(5))
		return
	if game_state == "garage" and (key in ["car","equip","wheel","paint","wing"] or key in Profile.PARTS):
		garage_action(key,direction)
		return
	if key == "free" or Registry.TABLE.has(key):
		start_mode(key)
		return
	match key:
		"quit": _quit_game()
		"menu": back_to_menu()
		"restart":
			if mode == "free":
				free_restore = false
				profile.saved_pos = Vector2.INF
			start_mode(mode,career_mode)
			if mode == "free": _save()
		"contract":
			if profile.career < Profile.TOURS.size(): start_mode(Profile.TOURS[profile.career],true)
			else: _screen("events")
		"resume": _screen(resumed_state)
		"events","career": _screen(key)
		"garage":
			garage_id = profile.active
			camera.cinema = 0
			_screen("garage")
		"settings","controls":
			last_page = game_state
			_screen(key)
		"map":
			if game_state == "map": return
			if game_state in ["drive","countdown"]: resumed_state = game_state
			last_page = game_state
			_screen("map")
		"photo":
			photo_origin = game_state
			photo_info = true
			camera.orbit = 0.6
			camera.elevation = .2
			camera.zoom = 6.8
			_screen("photo")
		"back":
			match game_state:
				"pause": _screen(resumed_state)
				"photo":
					camera.snap()
					camera.drive(0.0,profile.settings.camera,false,false)
					_screen(photo_origin)
				"controls", "settings", "map": _screen(last_page)
				"garage", "result": back_to_menu()
				"career", "events": _screen("menu")
				"drive", "countdown": pause_drive()
				_:
					if interface.has_page(game_state):
						var home: String = _opened_from.pop_back() if not _opened_from.is_empty() else "menu"
						_screen(home)

func photograph() -> void:
	if DisplayServer.get_name() == "headless" or saving_photo: return
	saving_photo = true
	interface.queue_redraw()
	await RenderingServer.frame_post_draw
	saving_photo = false
	if game_state != "photo": return
	interface.queue_redraw()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://photos"))
	var name_part = Time.get_datetime_string_from_system().replace(":","-")
	var path = "user://photos/Port-Azure-"+name_part+"-"+str(Time.get_ticks_msec())+".png"
	var error = get_viewport().get_texture().get_image().save_png(path)
	if error == OK and OS.is_stdout_verbose(): print("REDLINE photo saved")
	if error == OK and Platform.share_photo(path): toast("Saved in Pictures/Alpha Go")
	else: toast("Saved in redline-midnight-rush/photos" if error==OK else "Unable to save photo")

func _controller_axis(axis: int) -> float:
	if device < 0: return 0.0
	var v = Input.get_joy_axis(device,axis)
	return signf(v)*maxf(0.0,(absf(v)-.13)/.87)

func _key(code: int, alt: int = 0) -> float:
	return 1.0 if Input.is_physical_key_pressed(code) or (alt and Input.is_physical_key_pressed(alt)) else 0.0

func _button(code: int) -> bool:
	return device >= 0 and Input.is_joy_button_pressed(device,code)

func _controls() -> Dictionary:
	var shift = _shift
	_shift = 0
	return {"gas":Input.get_action_strength("throttle"), "brake":Input.get_action_strength("brake"),
		"steer":Input.get_axis("steer_left","steer_right"), "response":.7+profile.settings.steering*.15,
		"handbrake":Input.is_action_pressed("handbrake"), "boost":Input.is_action_pressed("nitro"),
		"clutch":Input.get_action_strength("clutch"), "shift":shift, "wet":climate.wet}

func _recover_free_drive() -> bool:
	var point: Vector2 = roads.closest(player.pos, player.sim.segment)
	var forward: Vector2 = roads.recovery_direction(point, Vector2.UP.rotated(-player.yaw), player.sim.segment)
	var right = Vector2(-forward.y, forward.x)
	var vehicles = traffic.traffic_positions + traffic.cop_positions
	# Beside a narrow road another one may pass at a different height.
	var room: float = roads.half_width(player.sim.segment) - 1.5 if player.sim.segment >= 0 else 12.5
	for lane in [3.5, 10.5, -3.5, -10.5]:
		var candidate = point + right * clampf(lane, -room, room)
		var safe = true
		for vehicle in vehicles:
			if candidate.distance_squared_to(vehicle) < 7.0 * 7.0:
				safe = false
				break
		if safe:
			player.teleport(candidate, atan2(-forward.x,-forward.y))
			nav.refresh(player.pos)
			return true
	return false

func _reset_position() -> void:
	var recovered = activity.recover() if activity else _recover_free_drive()
	if not recovered:
		toast("Road blocked. Try again in a moment.")
		return
	camera.snap()
	toast("Back on the road")

func _input(event: InputEvent) -> void:
	if not world_ready: return
	if event is InputEventJoypadMotion and event.axis in [JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y] and absf(event.axis_value) < .35:
		interface.stick_neutral[event.axis] = true
	if (event is InputEventJoypadButton and event.pressed) or (event is InputEventJoypadMotion and absf(event.axis_value) > .3):
		device = event.device
		using_pad = true
	elif event is InputEventKey or event is InputEventMouseButton:
		using_pad = false
	var code = 0
	if event is InputEventKey and event.pressed and not event.echo:
		code = event.keycode
	elif event is InputEventJoypadButton and event.pressed:
		code = {JOY_BUTTON_START:KEY_ESCAPE, JOY_BUTTON_BACK:KEY_M, JOY_BUTTON_Y:KEY_C,
			JOY_BUTTON_RIGHT_SHOULDER:KEY_R, JOY_BUTTON_B:KEY_ESCAPE}.get(event.button_index,0)
	if code == KEY_F11:
		change_setting("fullscreen",2 if profile.settings.fullscreen == 1 else 1)
		return
	if interface.page_input(event): return
	if game_state == "photo":
		if code in [KEY_ESCAPE,KEY_P]: command("back")
		elif code == KEY_H or (using_pad and code == KEY_C): photo_info = not photo_info
		elif code in [KEY_ENTER,KEY_F12] or (event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_A): photograph()
		elif event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
			camera.orbit -= event.relative.x*.006
			camera.elevation = clampf(camera.elevation+event.relative.y*.005,-.065,1.38)
		elif event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			camera.zoom = clampf(camera.zoom + (-.5 if event.button_index == MOUSE_BUTTON_WHEEL_UP else .5),3.4,13.5)
		return
	if game_state not in ["drive","countdown"]:
		interface.handle(event)
		return
	if event is InputEventMouse and event.device != InputEvent.DEVICE_ID_EMULATION:
		if event is InputEventMouseMotion and not Platform.mobile():
			if _pointer_time <= 0.0: Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			_pointer_time = 2.5
		elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
			# Godot supplies viewport coordinates; the HUD hit test uses window pixels.
			if hud.minimap_contains(get_viewport().get_final_transform() * event.position): command("map")
		return
	var action = Actions.pressed(event)
	# B has always paused as well as Start, unless the player gave it another job.
	if action.is_empty() and code == KEY_ESCAPE: action = "pause"
	match action:
		"": return
		"pause": pause_drive()
		"map": command("map")
		"repair": module("condition").action(action)
		"camera":
			change_setting("camera",1)
			toast(Camera.VIEWS[profile.settings.camera]+" camera")
		"lights":
			lights_override = posmod(lights_override+2,3)-1
			toast("Lights: "+["auto","off","on"][lights_override+1])
		_:
			if game_state != "drive": return
			match action:
				"reset": _reset_position()
				"photo": command("photo")
				"hud":
					hud_enabled = not hud_enabled
					hud.visible = hud_enabled
				"shift_up": _shift = 1
				"shift_down": _shift = -1
				_:
					for module in modules.values():
						if module.action(action): return

func _physics_process(dt: float) -> void:
	if not world_ready: return
	if game_state == "countdown":
		var previous = ceili(countdown)
		countdown = maxf(0.0,countdown-dt)
		if countdown <= .001:
			countdown = 0
			_screen("drive")
			effects.cue("go")
			toast("GO!",.76)
		elif ceili(countdown) < previous: effects.cue("tick")
		return
	if game_state != "drive": return
	elapsed += dt
	climate.step(dt)
	var old_pos: Vector2 = player.pos
	var damage_before: float = player.damage
	player.step(dt,_controls())
	var driven = old_pos.distance_to(player.pos)
	if not activity or Registry.TABLE[mode].traffic: traffic.step(dt,climate.night)
	if activity: activity.step(dt,climate.night)
	for module in modules.values(): module.drive_step(dt)
	if player.damage > damage_before + .015:
		camera.shake = minf(.38,(player.damage-damage_before)*2.0)
		if elapsed > last_warning:
			effects.cue("crash")
			last_warning = elapsed+.45
	profile.distance += minf(5.0,driven)
	profile.max_speed = maxf(profile.max_speed,player.speed)
	if activity:
		if activity.finished:
			_finish(activity.won,activity.result_text,activity.clock)
			return
	else:
		if nav.step(dt,player.pos):
			profile.waypoint = Vector2.INF
			toast("Destination reached")
			_save()
		if traffic.escaped or traffic.busted:
			var escaped: bool = traffic.escaped
			if mode == "pursuit":
				_finish(escaped,"Pursuit escaped" if escaped else "Caught by patrol",elapsed)
				return
			traffic.clear_pursuit()
			if escaped:
				toast("Escaped the patrol")
			else:
				player.teleport(SPAWN,0.0)
				traffic.reset()
				nav.refresh(player.pos)
				camera.snap()
				toast("Busted   /   Released at the harbor",3.2)
	save_in -= dt
	if save_in <= 0: _save()

func _update_hud() -> void:
	var racing = activity != null
	var info: String = activity.info if racing else ""
	if not racing and traffic.heat>0:
		info = "Accelerate to break free!" if traffic.capture_progress > 0 else ("Stay out of sight" if traffic.escape_progress > 0 else "Lose the patrol")
	elif not racing and nav.target.is_finite(): info = "GPS    %d m" % roundi(nav.distance)
	var state = {"pos":player.pos,"yaw":player.yaw,"speed":player.speed,"gear":player.gear,"rpm":player.rpm,
		"nitro":player.nitro,"damage":player.damage,"drift":player.drift,"boosting":player.boosting,
		"district":roads.district(player.pos),"mode":mode,"info":info,"clock":activity.clock if racing else elapsed,
		"heat":traffic.heat,"escape_progress":traffic.escape_progress,"capture_progress":traffic.capture_progress,"cops":traffic.cop_positions,
		"traffic":traffic.traffic_positions if not racing else PackedVector2Array(),"rivals":activity.rivals if racing else PackedVector2Array(),
		"route":activity.route if racing else nav.route,"target":activity.target if racing else nav.target,
		"countdown":countdown,"message":message if message_time>0 else "",
		"rank":activity.rank if racing else 0,"total":activity.total if racing else 0,
		"gamepad":using_pad,"fps":int(Engine.get_frames_per_second()) if profile.settings.fps else 0,
		"fuel":player.sim.fuel if player.sim.fuel_on else -1.0,"gearbox":player.sim.gearbox,"limiter":player.sim.limiter,
		"inside":camera.last_view == camera.COCKPIT,"scale":[.9,1.0,1.15,1.3][profile.settings.hud_scale],"mph":profile.settings.units==1}
	if racing and activity.has_method("hud"): activity.hud(state)
	for module in modules.values(): module.hud(state)
	hud.update_hud(state)

func _process(dt: float) -> void:
	if not world_ready: return
	if Platform.mobile(): dt = minf(dt,.25) # the clock ran on while a phone app was in the background
	message_time = maxf(0.0,message_time-dt)
	var lights = (climate.night>.05 or climate.wet>0 or climate.covered>.3 or game_state in ["menu","garage"]) if lights_override<0 else lights_override==1
	headlights.visible = lights
	brake_light.visible = player.braking or climate.night>.20
	brake_light.light_energy = 1.6 if player.braking else .6
	if Platform.mobile() and not brake_light.visible:
		# Without any point light the renderer wants other shaders, and a phone would
		# stop to compile them at the first touch of the brake.
		brake_light.light_energy = 0.0
		brake_light.visible = true
	cars.suspend(body,player.sim.pitch,player.sim.roll,player.sim.heave)
	cars.animate(body,player.spin,player.steer_angle,player.braking,lights,-1.0,player.boosting)
	if game_state in ["menu","garage","events","career"] or (game_state in ["settings","controls"] and last_page == "menu"):
		camera.showroom(dt,interface if game_state == "garage" else null)
	elif game_state in ["drive","countdown"]:
		if _pointer_time > 0.0:
			_pointer_time -= dt
			if _pointer_time <= 0.0: Input.mouse_mode = Input.MOUSE_MODE_HIDDEN
		camera.drive(dt,profile.settings.camera,Input.is_action_pressed("look_back"),profile.settings.shake > 0)
		if game_state == "drive":
			effects.step(minf(dt,.05),climate.wet,1.0 if profile.settings.sound else 0.0)
		# The minimap and captions need no more than 30 Hz on phones.
		# Preserve the full rate for physics, input, camera and countdown.
		_hud_wait -= dt
		if game_state == "countdown" or (hud_enabled and (not Platform.mobile() or _hud_wait <= 0.00001)):
			_update_hud()
			_hud_wait = maxf(0.0, _hud_wait + 1.0 / 30.0) if Platform.mobile() and game_state == "drive" else 0.0
	elif game_state == "photo":
		camera.zoom = clampf(camera.zoom + (_controller_axis(JOY_AXIS_TRIGGER_LEFT)-_controller_axis(JOY_AXIS_TRIGGER_RIGHT))*dt*6.0,3.4,13.5)
		camera.orbit += (_key(KEY_RIGHT)-_key(KEY_LEFT)+_controller_axis(JOY_AXIS_LEFT_X))*dt*1.5
		camera.elevation = clampf(camera.elevation + (_key(KEY_UP)-_key(KEY_DOWN)-_controller_axis(JOY_AXIS_LEFT_Y))*dt,-.065,1.38)
		camera.photo()
	for module in modules.values(): module.frame(dt)
	if interface.visible: interface.queue_redraw()
