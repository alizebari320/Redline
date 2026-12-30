extends Node3D
## Plays a Clip in the real world: builds stand-in cars, hides the live ones and
## directs the game camera. Everything is a function of the time shown, so
## seeking, slow motion and pausing need no special cases. Freed when done.

const Clip = preload("res://replay/clip.gd")
const Cars = preload("res://cars.gd")
const Dress = preload("res://vehicles/customization.gd")
const Preview = preload("res://replay/preview.gd")
const Fingers = preload("res://ui/fingers.gd")
const VIEWS := ["Chase", "Trackside", "Cinematic", "Orbit", "Onboard", "Free"]
const SPEEDS := [0.1, 0.25, 0.5, 1.0, 2.0, 4.0]
const SHOT := 4.0 # seconds between automatic cuts
const FREE_RANGE := 220.0

var owner_module
var game
var clip: Clip
var time := 0.0
var playing := true
var speed := 3
var view := 0
var show_ui := true
## Slot the camera follows.
var focus := 0
var saved := false

var _overlay
var _layer: CanvasLayer
var _cars: Array[Node3D] = []
var _who := PackedInt32Array()
var _spin := PackedFloat32Array()
var _hidden: Array[Node3D] = []
var _preview: Preview
var _s := Clip.Sample.new()
var _at := Clip.Sample.new()
var _ahead := Clip.Sample.new()
var _orbit := 0.7
var _elevation := 0.22
var _zoom := 7.5
var _free := Vector3.ZERO
var _look := Vector2.ZERO # yaw, pitch
var _free_fov := 55.0
var _spot_shot := -1
var _spot := Vector3.ZERO
var _held := 0.0
var _fingers := Fingers.new()
var _dragged := 0.0 # how far the finger on the screen has moved, -1 on a button


func open(module, recording: Clip) -> void:
	owner_module = module
	game = module.game
	clip = recording
	_cars.resize(Clip.SLOTS)
	_who.resize(Clip.SLOTS)
	_who.fill(-1)
	_spin.resize(Clip.SLOTS)
	for node: Node3D in [game.player, game.traffic, game.events, game.activity, game.modules.get("online")]:
		if node and node.visible and node not in _hidden:
			node.visible = false
			_hidden.append(node)
	if game.camera.dashboard:
		game.camera.dashboard.visible = false
	_preview = Preview.new(game)
	if clip.meta.has("hour"):
		_preview.show(int(clip.meta.get("time", -1)), int(clip.meta.get("weather", -1)), clamp(clip.meta.hour, 0.0, 24.0))
	_layer = CanvasLayer.new()
	add_child(_layer)
	_overlay = load("res://replay/overlay.gd").new()
	_layer.add_child(_overlay)
	_overlay.setup(self, game.interface)
	advance(0.0)


func close() -> void:
	_preview.restore()
	for node in _hidden:
		if is_instance_valid(node):
			node.visible = true
	_hidden.clear()
	game.camera.snap()


func length() -> float:
	return clip.length()


func seek(to: float) -> void:
	time = clampf(to, 0.0, length())
	_spot_shot = -1


func toggle() -> void:
	if not playing and time >= length() - 0.01:
		seek(0.0)
	playing = not playing


func change_view(step: int) -> void:
	view = posmod(view + step, VIEWS.size())
	_spot_shot = -1
	if VIEWS[view] == "Free":
		var from: Transform3D = game.camera.global_transform
		_free = from.origin
		var direction := -from.basis.z
		_look = Vector2(atan2(-direction.x, -direction.z), asin(clampf(direction.y, -1.0, 1.0)))
		_free_fov = game.camera.fov


## Follow the next car that is in the picture right now.
func change_focus() -> void:
	for i in range(1, Clip.SLOTS + 1):
		var slot := (focus + i) % Clip.SLOTS
		if clip.actor(slot, time) >= 0:
			focus = slot
			_spot_shot = -1
			return


func save() -> void:
	if saved or not owner_module.watching_name.is_empty():
		game.toast("This replay is already saved")
		return
	var problem: String = owner_module.save(clip)
	saved = problem.is_empty()
	game.toast("Replay saved" if saved else problem)


# --- Every frame ------------------------------------------------------------

func advance(dt: float) -> void:
	_scrub(dt)
	var step := 0.0
	if playing:
		step = dt * SPEEDS[speed]
		time += step
		if time >= length():
			time = length()
			playing = false
	if clip.actor(focus, time) < 0:
		focus = 0
	for slot in Clip.SLOTS:
		_pose(slot, step)
	_camera(dt)
	_overlay.visible = show_ui
	if show_ui:
		_overlay.queue_redraw()


func _pose(slot: int, step: float) -> void:
	var who := clip.actor(slot, time)
	if who != _who[slot]:
		_who[slot] = who
		if _cars[slot]:
			_cars[slot].free()
			_cars[slot] = null
		if who >= 0:
			var c: Dictionary = clip.cast[who]
			_cars[slot] = Dress.build(c.car, c, Color(c.paint)) if c.car >= 0 else Cars.build(c.id, Color(c.paint), c.wheel, c.wing, true)
			add_child(_cars[slot])
	var car := _cars[slot]
	if car == null:
		return
	clip.read(slot, time, _s)
	car.visible = _s.present
	car.position = _s.pos
	car.rotation = Vector3(_s.pitch, _s.yaw, 0.0)
	_spin[slot] = fmod(_spin[slot] + _s.speed / 3.6 * step / 0.335 * (-1.0 if _s.gear < 0 else 1.0), TAU)
	Cars.suspend(car, 0.0, _s.roll, 0.0)
	Cars.animate(car, _spin[slot], _s.steer, _s.flags & Clip.BRAKE != 0, _s.flags & Clip.LIGHTS != 0,
		time if _s.flags & Clip.SIREN else -1.0, _s.flags & Clip.BOOST != 0)


func _ground(p: Vector2) -> float:
	return game.roads.altitude(p)


func _aim(eye: Vector3, target: Vector3, fov: float) -> void:
	game.camera.fov = fov
	if eye.distance_squared_to(target) > 0.01:
		game.camera.look_at_from_position(eye, target)


func _camera(dt: float) -> void:
	clip.read(focus, time, _at)
	var target := _at.pos + Vector3.UP * 0.9
	match VIEWS[view]:
		"Chase":
			clip.read(focus, maxf(0.0, time - 0.22), _ahead)
			_chase(target, _ahead.yaw if _ahead.present else _at.yaw)
		"Trackside":
			_trackside(target, int(time / SHOT))
		"Cinematic":
			_cinematic(target)
		"Orbit":
			var ray := Vector3(sin(_at.yaw + _orbit) * cos(_elevation), sin(_elevation), cos(_at.yaw + _orbit) * cos(_elevation))
			_aim(_clear(target, target + ray * _zoom), target, 45.0)
		"Onboard":
			var fwd := Vector3(-sin(_at.yaw), 0.0, -cos(_at.yaw))
			var tilt := tan(_at.pitch)
			var eye := _at.pos + fwd * 0.55 + Vector3.UP * (1.42 + tilt * 0.55)
			_aim(eye, eye + fwd * 20.0 + Vector3.UP * (tilt * 20.0 - 1.6), 72.0)
		"Free":
			_fly(dt)


func _clear(origin: Vector3, eye: Vector3) -> Vector3:
	eye = game.camera._clear_eye(origin, eye)
	eye.y = maxf(eye.y, _ground(Vector2(eye.x, eye.z)) + 0.35)
	return eye


func _chase(target: Vector3, yaw: float) -> void:
	var fwd := Vector3(-sin(yaw), 0.0, -cos(yaw))
	var tilt := tan(_at.pitch)
	var eye := _clear(target, target - fwd * 6.6 + Vector3.UP * (1.9 - tilt * 6.6))
	_aim(eye, target + fwd * 5.0 + Vector3.UP * tilt * 5.0, 57.0 + clampf(_at.speed / 240.0, 0.0, 1.0) * 8.0)


## One fixed place at the kerb per shot, near where the car will be halfway through it.
func _trackside(target: Vector3, shot: int) -> void:
	if shot != _spot_shot:
		_spot_shot = shot
		clip.read(focus, minf(length(), (shot + 0.62) * SHOT), _ahead)
		var road: Vector2 = game.roads.closest(Vector2(_ahead.pos.x, _ahead.pos.z))
		var side := Vector2(cos(_ahead.yaw), -sin(_ahead.yaw)) * (1.0 if shot % 2 == 0 else -1.0)
		var point := road + side * 12.6
		_spot = Vector3(point.x, _ground(point) + (1.2 if shot % 3 == 0 else 2.6), point.y)
	var away := _spot.distance_to(target)
	_aim(_spot, target, clampf(rad_to_deg(2.0 * atan(5.5 / maxf(3.0, away))), 9.0, 70.0))


## An endless edit of short moving shots around the car.
func _cinematic(target: Vector3) -> void:
	var shot := int(time / SHOT)
	var t := fmod(time, SHOT) / SHOT
	if shot % 4 == 1:
		_trackside(target, shot)
		return
	_spot_shot = -1
	var angle := 0.0
	var high := 1.0
	var distance := 6.0
	var fov := 40.0
	match shot % 4:
		0: # sweeping past the front corner
			angle = PI - 0.9 + t * 0.7
			high = 0.35
			distance = 6.4
		2: # low beside the rear wheel
			angle = 0.75 - t * 0.35
			high = -0.35
			distance = 3.6
			fov = 58.0
		3: # rising crane
			angle = -0.5 - t * 0.4
			high = 1.5 + t * 3.5
			distance = 9.0
			fov = 46.0
	var ray := Vector3(sin(_at.yaw + angle), 0.0, cos(_at.yaw + angle))
	_aim(_clear(target, target + ray * distance + Vector3.UP * high), target, fov)


func _fly(dt: float) -> void:
	var move := Vector3(_held_key(KEY_D) - _held_key(KEY_A), _held_key(KEY_E) - _held_key(KEY_Q), _held_key(KEY_S) - _held_key(KEY_W))
	move.x += game._controller_axis(JOY_AXIS_LEFT_X)
	move.z += game._controller_axis(JOY_AXIS_LEFT_Y)
	move.y += game._controller_axis(JOY_AXIS_TRIGGER_RIGHT) - game._controller_axis(JOY_AXIS_TRIGGER_LEFT)
	_look.x -= game._controller_axis(JOY_AXIS_RIGHT_X) * dt * 1.8
	_look.y = clampf(_look.y - game._controller_axis(JOY_AXIS_RIGHT_Y) * dt * 1.4, -1.4, 1.4)
	var basis := Basis.from_euler(Vector3(_look.y, _look.x, 0.0))
	_free += basis * move.limit_length(1.0) * dt * (45.0 if Input.is_physical_key_pressed(KEY_SHIFT) else 14.0)
	_free = _at.pos + (_free - _at.pos).limit_length(FREE_RANGE)
	_free.y = maxf(_free.y, _ground(Vector2(_free.x, _free.z)) + 0.35)
	game.camera.fov = _free_fov
	game.camera.global_transform = Transform3D(basis, _free)


func _held_key(code: Key) -> float:
	return 1.0 if Input.is_physical_key_pressed(code) else 0.0


## Holding left or right scrubs, faster the longer it is held.
func _scrub(dt: float) -> void:
	var direction := _held_key(KEY_RIGHT) - _held_key(KEY_LEFT)
	if game.using_pad and game.device >= 0:
		direction = float(Input.is_joy_button_pressed(game.device, JOY_BUTTON_DPAD_RIGHT)) - float(Input.is_joy_button_pressed(game.device, JOY_BUTTON_DPAD_LEFT))
	_held = _held + dt if direction != 0.0 else 0.0
	if _held > 0.3:
		seek(time + direction * dt * minf(4.0 + _held * 4.0, 20.0))


# --- Input: seen before the menu ---------------------------------------------

func _input(event: InputEvent) -> void:
	game.interface.note(event)
	if event is InputEventJoypadButton and event.pressed:
		game.device = event.device
		game.using_pad = true
	elif event is InputEventKey:
		game.using_pad = false
	if _handle(event):
		get_viewport().set_input_as_handled()


func _handle(event: InputEvent) -> bool:
	if event is InputEventMouseButton and event.pressed: _fingers.pressed()
	if _fingers.feed(event) and _fingers.busy: _pinch()
	if event is InputEventScreenTouch or event is InputEventScreenDrag or _fingers.busy and event is InputEventMouse: return true
	if event is InputEventMouse:
		return _mouse(event)
	var code := 0
	if event is InputEventKey and event.pressed and not event.echo:
		code = event.keycode if event.keycode else event.physical_keycode
	elif event is InputEventJoypadButton and event.pressed:
		code = {JOY_BUTTON_A: KEY_SPACE, JOY_BUTTON_B: KEY_ESCAPE, JOY_BUTTON_X: KEY_TAB, JOY_BUTTON_Y: KEY_C, JOY_BUTTON_BACK: KEY_H,
			JOY_BUTTON_START: KEY_ENTER, JOY_BUTTON_LEFT_SHOULDER: KEY_DOWN, JOY_BUTTON_RIGHT_SHOULDER: KEY_UP,
			JOY_BUTTON_DPAD_LEFT: KEY_LEFT, JOY_BUTTON_DPAD_RIGHT: KEY_RIGHT, JOY_BUTTON_DPAD_UP: KEY_UP, JOY_BUTTON_DPAD_DOWN: KEY_DOWN}.get(event.button_index, 0)
	return _press(code)


func _press(code: int) -> bool:
	match code:
		KEY_SPACE, KEY_K: toggle()
		KEY_LEFT: seek(time - 2.0)
		KEY_RIGHT: seek(time + 2.0)
		KEY_HOME: seek(0.0)
		KEY_END: seek(length())
		KEY_UP: speed = mini(speed + 1, SPEEDS.size() - 1)
		KEY_DOWN: speed = maxi(speed - 1, 0)
		KEY_C: change_view(1)
		KEY_TAB: change_focus()
		KEY_H: show_ui = not show_ui
		KEY_ENTER, KEY_KP_ENTER: save()
		KEY_COMMA, KEY_PERIOD:
			playing = false
			seek(time + (1.0 if code == KEY_PERIOD else -1.0) / Clip.RATE)
		KEY_ESCAPE, KEY_BACKSPACE:
			game.command.call_deferred("back") # frees this node
		KEY_F11: return false
	return true


## Two fingers zoom; with the free camera they fly: apart is forwards, together is
## backwards, and sliding moves sideways and up.
func _pinch() -> void:
	_zoom = clampf(_zoom / _fingers.pinch, 3.4, 16.0)
	if VIEWS[view] == "Free":
		var slide: Vector2 = _fingers.slide / game.interface.unit
		_free += Basis.from_euler(Vector3(_look.y, _look.x, 0.0)) * Vector3(-slide.x * 0.04, slide.y * 0.04, (1.0 - _fingers.pinch) * 24.0)


## A tap presses a button, or brings hidden controls back.
func _tap(event: InputEventMouse) -> bool:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		var code: int = _overlay.button_at(event.position) if show_ui else 0
		if event.pressed:
			_dragged = -1.0 if code else 0.0
			if code: _press(code)
			return code != 0
		if not show_ui and _dragged >= 0.0 and _dragged < 14.0: show_ui = true
	elif event is InputEventMouseMotion and _dragged >= 0.0: _dragged += event.relative.length() / game.interface.unit
	return event is InputEventMouseMotion and _dragged < 0.0


func _mouse(event: InputEventMouse) -> bool:
	if game.interface.touch and _tap(event): return true
	if event is InputEventMouseButton and event.pressed:
		if event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			var step := -1.0 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0
			_zoom = clampf(_zoom + step * 0.6, 3.4, 16.0)
			_free_fov = clampf(_free_fov + step * 3.0, 15.0, 95.0)
		elif event.button_index == MOUSE_BUTTON_LEFT and show_ui and _overlay.timeline_at(event.position) >= 0.0:
			seek(_overlay.timeline_at(event.position) * length())
	elif event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		var along: float = _overlay.timeline_at(event.position) if show_ui else -1.0
		if along >= 0.0:
			seek(along * length())
		else:
			_orbit -= event.relative.x * 0.006
			_elevation = clampf(_elevation + event.relative.y * 0.005, -0.05, 1.38)
			_look -= event.relative * 0.004
			_look.y = clampf(_look.y, -1.4, 1.4)
	return true
