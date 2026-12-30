extends "res://core/module.gd"
## The stage behind the dealership, customisation and workshop pages: a camera the
## player can turn, lighting moods, an engine sound preview and test drives.

const Catalog = preload("res://vehicles/catalog.gd")
const Dress = preload("res://vehicles/customization.gd")
const Tuning = preload("res://vehicles/tuning.gd")
const Rating = preload("res://vehicles/performance.gd")
const DamageMesh = preload("res://vehicles/damage_mesh.gd")
const TestDrive = preload("res://vehicles/test_drive.gd")
const Trade = preload("res://vehicles/dealership.gd")
const PAGES := ["customize", "dealership", "tuning"]
## Lamps around the car: colour, energy, and position in car space.
const MOODS := [
	["Street", []],
	["Studio", [[Color("ffffff"), 3.0, Vector3(-3.2, 3.6, -3.0)], [Color("e8f1ff"), 2.5, Vector3(3.6, 3.0, -1.0)], [Color("fff4e6"), 2.5, Vector3(0.0, 3.4, 4.2)]]],
	["Neon", [[Color("ff2f9c"), 6.6, Vector3(-3.0, 1.4, -2.2)], [Color("18d8ff"), 6.6, Vector3(3.2, 1.6, -1.4)], [Color("7a3cff"), 5.8, Vector3(0.0, 2.6, 4.0)]]],
	["Golden hour", [[Color("ffab57"), 6.6, Vector3(-4.0, 1.7, 0.5)], [Color("ff7d3c"), 5.0, Vector3(1.0, 2.0, 4.4)], [Color("7fa6ff"), 3.3, Vector3(3.8, 3.2, -2.0)]]],
]
const REV_TIME := 3.6

var mood := 0
var turn := 2.6 # angle of the camera around the car
var lift := 0.16
var reach := 8.0
var aside := 1.0 # 0 puts the car in the middle of the picture
var test := TestDrive.new()

var _open := false
var _aim := Vector3(2.6, 0.16, 8.0)
var _lamps: Array[OmniLight3D] = []
var _rev := -1.0
var _bare := false


func setup(owner) -> void:
	super(owner)
	process_priority = 10 # after the menu, which sweeps the camera on other pages
	for i in 3:
		var lamp := OmniLight3D.new()
		lamp.omni_range = 9.0
		lamp.visible = false
		add_child(lamp)
		_lamps.append(lamp)


func state_changed(state: String) -> void:
	silence()
	var on := state in PAGES
	if on and not _open:
		# Leave the city's own showroom sweep where it was standing.
		turn = 2.6
		lift = 0.16
		reach = 8.0
		_aim = Vector3(turn, lift, reach)
	if _open and not on:
		if state == "garage": refresh()
		elif state not in ["drive", "countdown"]:
			game.garage_id = game.profile.active
			show_car(game.garage_id)
	_open = on
	_light()
	if state == "pause" and testing(): game._screen.call_deferred("testdrive")


## Put a car on the stage as its owner has it.
func show_car(id: int) -> void:
	silence()
	game.garage_id = id
	game._prepare_car(id)
	_bare = Dress.clean(id, game.profile.cars[id].custom).spoiler > 0


func refresh() -> void:
	show_car(game.garage_id)


## Show choices that have not been paid for. Only a factory spoiler that has to
## go or come back needs another body; everything else changes in place.
func preview(draft: Dictionary) -> void:
	var id: int = game.garage_id
	var car: Dictionary = game.profile.cars[id].duplicate()
	car.custom = draft
	var look := Dress.clean(id, draft)
	if (look.spoiler > 0) != _bare:
		_bare = look.spoiler > 0
		game.body.hide()
		game.body.queue_free()
		game.body = Dress.build(id, car, game.profile.paint(id), game.profile.settings.graphics)
		game.player.add_child(game.body)
		game.camera.car_body = game.body
	else:
		var swatch := Color(game.profile.SWATCHES[game.profile.cars[id].paint])
		Dress.restyle(game.body, id, car, look, swatch)
	game.headlights.light_color = Dress.lamp_light(id, car)


## Measured figures of a car with its parts, without what does not affect them.
func figures(id: int, car: Dictionary) -> Dictionary:
	var parts := {"tuning": Tuning.clean(car.tuning, Catalog.spec(id))}
	for part: String in game.profile.PARTS: parts[part] = car[part]
	if Rating._cache.size() > 300: Rating._cache.clear()
	return Rating.rating(id, parts)


# --- Camera, light and sound

## Swing round to the part of the car that a menu row is about.
func look(angle: float, height: float, distance: float) -> void:
	turn += wrapf(angle - turn, -PI, PI)
	lift = height
	reach = distance


func orbit(by: Vector2) -> void:
	turn -= by.x
	lift = clampf(lift + by.y, -0.02, 1.25)


func zoom(by: float) -> void:
	reach = clampf(reach + by, 4.6, 11.0)


func next_mood() -> String:
	mood = (mood + 1) % MOODS.size()
	_light()
	return MOODS[mood][0]


func _light() -> void:
	var rows: Array = MOODS[mood][1]
	for i in _lamps.size():
		_lamps[i].visible = _open and i < rows.size()
		if _lamps[i].visible:
			_lamps[i].light_color = rows[i][0]
			_lamps[i].light_energy = rows[i][1]


func rev_engine() -> void:
	# _prepare_car already applied any engine swap to the simulation spec.
	var sound = game.effects._sound
	sound.set_car(game.player.sim.spec, game.profile.cars[game.garage_id])
	sound.set_volume(1.0 if game.profile.settings.sound else 0.0)
	_rev = 0.0
	_run_engine(0.0)


func silence() -> void:
	if _rev >= 0.0: game.effects._sound.stop_drive()
	_rev = -1.0


func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED]: silence()


func _process(dt: float) -> void:
	if not game.world_ready: return
	# The Garage can rev the car while its own camera keeps moving.
	if _rev >= 0.0: _run_engine(dt)
	if not _open: return
	if game.device >= 0:
		var stick := Vector2(Input.get_joy_axis(game.device, JOY_AXIS_RIGHT_X), Input.get_joy_axis(game.device, JOY_AXIS_RIGHT_Y))
		if stick.length() > 0.2: orbit(stick * Vector2(-1, 1) * dt * 2.2)
	_aim = _aim.lerp(Vector3(turn, lift, reach), 1.0 - exp(-dt * 7.0))
	stand()


func stand() -> void:
	var player: Node3D = game.player
	var camera: Camera3D = game.camera
	if camera.dashboard: camera.dashboard.visible = false
	game.body.visible = true
	var angle: float = player.yaw + _aim.x
	if game.game_state == "dealership" and aside == 1.0:
		game.camera.frame_car(game.interface, angle, _aim.y - 0.06, _aim.z / 8.0)
	else:
		var out := Vector3(sin(angle) * cos(_aim.y), sin(_aim.y), cos(angle) * cos(_aim.y))
		var centre := player.global_position + Vector3.UP * 0.72
		var shift := (Vector3(out.z, 0, -out.x).normalized() * -0.225 - Vector3.UP * 0.095) * _aim.z * aside
		shift.y = maxf(shift.y, 0.22 - 0.72 - out.y * _aim.z)
		camera.fov = 39.0
		camera.look_at_from_position(centre + out * _aim.z + shift, centre + shift)
	for i in _lamps.size():
		if _lamps[i].visible: _lamps[i].global_position = player.global_transform * (MOODS[mood][1][i][2] as Vector3)


## Idle, two blips and a pull to the limiter through the game's own engine sound.
func _run_engine(dt: float) -> void:
	var sound = game.effects._sound
	if not sound.engine_ready(): return # don't spend the first blip rendering the kit
	_rev += dt
	if _rev >= REV_TIME:
		silence()
		return
	var spec = game.player.sim.spec
	var t := _rev
	var level := 0.0
	var throttle := 0.0
	if t < 1.1:
		var blip := t if t < 0.5 else t - 0.5
		var peak := 0.38 if t < 0.5 else 0.62
		level = peak * smoothstep(0.04, 0.22, blip) * (1.0 - smoothstep(0.22, 0.54, blip))
		if blip > 0.04 and blip < 0.22: throttle = peak * 1.5
	else:
		level = smoothstep(1.1, 2.55, t) * (1.0 - smoothstep(2.8, REV_TIME, t))
		if t < 2.8: throttle = 1.0
	sound.preview(minf(dt, 0.05), lerpf(spec.idle_rpm, spec.redline, level), throttle)


# --- Test drives

func testing() -> bool:
	return test.car >= 0


func begin_test(id: int) -> void:
	if testing(): test.finish()
	test.begin(game, id)


func drive_step(dt: float) -> void:
	if testing() and not test.step(dt): end_test.call_deferred()


## Back to the dealership with the same car on show.
func end_test() -> void:
	if not testing(): return
	var id := test.car
	# By way of the menu, so that every system closes its drive first.
	game.back_to_menu()
	test.finish()
	game._opened_from.assign(["menu"])
	show_car(id)
	game._screen("dealership")
	game._save()


func hud(state: Dictionary) -> void:
	if testing(): state.info = "Test drive    %d s left" % ceili(maxf(0.0, test.LIMIT - test.clock))


func before_save() -> void:
	if testing(): test.put_back()


## The condition module bent the coachwork: bend the bolt-on parts with it.
func body_changed() -> void:
	var kit: MeshInstance3D = game.body.shell.get_node_or_null("Kit") if is_instance_valid(game.body) and game.body.get("shell") else null
	if not kit: return
	if not kit.has_meta("clean"): kit.set_meta("clean", kit.mesh)
	var zones: PackedInt32Array = game.module("condition")._shown
	kit.mesh = kit.get_meta("clean")
	if zones == PackedInt32Array([0, 0, 0, 0]): return
	var bend := DamageMesh.new()
	var spec = game.player.sim.spec
	bend.begin(kit.mesh, zones, spec.half_length, spec.half_width, game.player.car_id + 5)
	kit.mesh = bend.finish()


## Cars the driver's garages hold, or -1 when properties are not part of the game.
func spaces() -> int:
	var estate = game.module("estate")
	return estate.capacity() if estate and estate.has_method("capacity") else -1


## Why the driver has no room for another car, or nothing.
func crowded() -> String:
	return Trade.full(game.profile, spaces())
