extends "res://core/module.gd"
## State of the player's car over time: dents, broken lamps, smoke, heat, tyres
## and fuel; the stations and shops that fix it; and what is remembered per car.
##
## Damage setting: Off shows and stores nothing. Arcade shows dents that a new
## start clears. Full adds wear that stays with the car until it is repaired.

const DamageMesh = preload("res://vehicles/damage_mesh.gd")
const Stops = preload("res://vehicles/service_stops.gd")
const Sim = preload("res://vehicles/vehicle_sim.gd")
const PUMP_RATE := 0.14 # share of the tank per second
const LOW_FUEL := 0.15
const HOT := 112.0
const TIRE_NAMES := ["Front left", "Front right", "Rear left", "Rear right"]

var stages := PackedInt32Array([0, 0, 0, 0]) # front, rear, left, right as shown
var stop: Dictionary = {} # the place the car is standing at
var pumping := false

var _stops := Stops.new()
var _car := -1 # catalog index while a drive is running, else -1
var _body: Node3D
var _clean: Mesh # undamaged coachwork of _body
var _job: DamageMesh
var _shown := PackedInt32Array([0, 0, 0, 0])
var _flat_shown := PackedFloat32Array([1, 1, 1, 1])
var _wheel_rest: Array[Transform3D] = []
var _smoke: CPUParticles3D
var _smoke_look := -1
var _said := {}
var _odometer := 0.0
var _last := Vector2.INF
var _exact: PackedFloat32Array # last pressures seen, to announce a puncture once


func setup(owner) -> void:
	super(owner)
	add_child(_stops)
	_stops.setup(game.roads)
	_build_smoke()


# --- Remembered per car -----------------------------------------------------

func reset_drive() -> void:
	_car = game.player.car_id
	var sim = game.player.sim
	var car: Dictionary = game.profile.cars[_car]
	if not _borrowed():
		sim.fuel = float(car.fuel)
	if sim.damage_mode == Sim.Damage.FULL:
		_load_wear(sim, car.wear)
	if game.activity:
		# Organisers do not start a car that cannot finish.
		if not _borrowed():
			sim.fuel = maxf(sim.fuel, 0.35)
		sim.tires.fill(1.0)
		sim.engine_temp = 70.0
	_exact = sim.tires.duplicate()
	_said.clear()
	pumping = false
	stop = {}
	_last = sim.pos
	_clear_smoke()


## An endurance race fills the tank itself; that fuel is not the driver's.
func _borrowed() -> bool:
	return game.activity != null and "supplies_fuel" in game.activity and game.activity.supplies_fuel


static func _load_wear(sim, wear: Dictionary) -> void:
	# Saves are edited by hand and by accident: take only sensible numbers.
	sim.engine_wear = _share(wear.get("engine"))
	sim.damage = _share(wear.get("damage"))
	for key: String in ["zones", "tires"]:
		var values: Variant = wear.get(key)
		if values is Array and values.size() == 4:
			for i in 4:
				sim.get(key)[i] = _share(values[i], 1.0 if key == "tires" else 0.0)


static func _share(value: Variant, fallback: float = 0.0) -> float:
	return clampf(value, 0.0, 1.0) if (value is float or value is int) and is_finite(value) else fallback


## Copy the car's present state into the profile; the game writes it to disk.
func remember() -> void:
	if _car < 0 or _car != game.player.car_id:
		return
	var sim = game.player.sim
	var car: Dictionary = game.profile.cars[_car]
	if sim.fuel_on and not _borrowed():
		car.fuel = snappedf(sim.fuel, 0.0001)
	if sim.damage_mode == Sim.Damage.FULL:
		car.wear = {"engine": snappedf(sim.engine_wear, 0.0001), "damage": snappedf(sim.damage, 0.0001),
			"zones": Array(sim.zones), "tires": Array(sim.tires)}
	car.km = float(car.km) + _odometer / 1000.0
	_odometer = 0.0


func before_save() -> void:
	remember()


func state_changed(state: String) -> void:
	if state in ["menu", "garage"]:
		_car = -1 # the car was rebuilt for display
	elif state not in ["drive", "countdown"]:
		remember()
	_smoke.speed_scale = 1.0 if state == "drive" else 0.0
	if state != "drive":
		pumping = false


func settings_changed(settings: Dictionary) -> void:
	if settings.damage == Sim.Damage.OFF:
		_said.clear()


# --- Repairs and fuel -------------------------------------------------------

static func _damaged(sim: Sim) -> bool:
	return (sim.damage > 0.0 or sim.engine_wear > 0.0 or sim.engine_temp > HOT
		or sim.zones.count(0.0) < 4 or sim.tires.count(1.0) < 4)


## The result page can open before the last drive has been saved.
func needs_repair(id: int) -> bool:
	if id < 0 or id >= game.profile.cars.size() or not game.profile.cars[id].owned:
		return false
	if id == _car and id == game.player.car_id and game.player.sim.damage_mode == Sim.Damage.FULL:
		return _damaged(game.player.sim)
	var wear: Dictionary = game.profile.cars[id].wear
	if wear.is_empty(): return false
	# Interpret partial and older saves exactly as a new drive would.
	var parked := Sim.new()
	_load_wear(parked, wear)
	return _damaged(parked)


func repair_owned(id: int) -> bool:
	if not needs_repair(id):
		return false
	_repair(id)
	game.profile.save()
	return true


func _repair(id: int) -> void:
	game.profile.cars[id].wear = {}
	if id != _car or id != game.player.car_id:
		return
	# A later save must not copy the old damage back from the active car.
	var sim = game.player.sim
	sim.repair()
	_exact = sim.tires.duplicate()
	_said.erase("hot")
	_said.erase("worn")
	_clear_smoke()
	game.cars.suspend(game.body, sim.pitch, sim.roll, sim.heave) # undo the lean from a flat tyre
	frame(0.0)


func _repair_here() -> void:
	if game.activity and game.activity.has_method("repair_car"):
		game.activity.repair_car()
		return
	if not _damaged(game.player.sim) and not needs_repair(_car):
		game.toast("No repairs needed")
		return
	_repair(_car)
	game.toast("Good as new")
	game._save()


func _stranded() -> bool:
	var sim = game.player.sim
	if sim.fuel_on and sim.fuel <= 0.0:
		return true
	return sim.damage_mode == Sim.Damage.FULL and (sim.engine_wear > 0.85 or sim.tires.count(1.0) < 4)


## A mobile mechanic: enough fuel, air and engine to go on.
func _roadside() -> void:
	var sim = game.player.sim
	if sim.fuel_on:
		sim.fuel = maxf(sim.fuel, 0.25)
	sim.tires.fill(1.0)
	sim.engine_wear = minf(sim.engine_wear, 0.5)
	sim.engine_temp = minf(sim.engine_temp, 80.0)
	_exact = sim.tires.duplicate()
	_said.clear()
	game.toast("Roadside assistance   /   Free", 3.0)
	remember()


func _wants() -> String:
	if game.game_state != "drive" or game.activity or game.traffic.heat > 0 or game.player.speed > 9.0:
		return ""
	var sim = game.player.sim
	if stop.get("kind") == "fuel" and sim.fuel_on and sim.fuel < 0.995:
		return "fuel"
	if stop.get("kind") == "repair" and sim.damage_mode != Sim.Damage.OFF and _damaged(sim):
		return "repair"
	return "roadside" if _stranded() else ""


func action(name: String) -> bool:
	if name == "repair" and game.game_state in ["drive", "countdown"]:
		_repair_here()
		return true
	if name != "interact":
		return false
	match _wants():
		"fuel": pumping = not pumping
		"repair": _repair_here()
		"roadside": _roadside()
		_: return false
	return true


func _pump(dt: float) -> void:
	var sim = game.player.sim
	if _wants() != "fuel":
		pumping = false
		return
	sim.fuel += PUMP_RATE * dt
	if sim.fuel >= 0.995:
		sim.fuel = 1.0
		pumping = false
		game.toast("Tank full", 2.0)
		remember()


# --- While driving ----------------------------------------------------------

func drive_step(dt: float) -> void:
	var sim = game.player.sim
	game.events.wet = game.climate.wet
	var moved: float = sim.pos.distance_to(_last)
	if moved < 5.0:
		_odometer += moved
	_last = sim.pos
	stop = Stops.at(sim.pos) if sim.speed < 60.0 else {}
	if pumping:
		_pump(dt)
	_warn(sim)


func _once(key: String, active: bool, text: String) -> void:
	if active and not _said.has(key):
		_said[key] = true
		game.toast(text, 3.0)
	elif not active:
		_said.erase(key)


func _warn(sim) -> void:
	if sim.fuel_on:
		if sim.fuel < LOW_FUEL and not _said.has("low"):
			var place := Stops.nearest(sim.pos, "fuel")
			_once("low", true, "Low fuel   /   %s in %d m" % [place.title, roundi(Stops.kerb_of(place).distance_to(sim.pos) / 10.0) * 10])
		elif sim.fuel > LOW_FUEL + 0.02:
			_said.erase("low")
		_once("empty", sim.fuel <= 0.0, "Out of fuel   /   stop for roadside assistance")
	if sim.damage_mode != Sim.Damage.FULL:
		return
	for i in 4:
		if sim.tires[i] < 0.5 and _exact[i] >= 0.5:
			game.toast(TIRE_NAMES[i] + " tire punctured", 3.0)
	_exact = sim.tires
	if sim.engine_temp > HOT: _once("hot", true, "Engine overheating   /   ease off")
	elif sim.engine_temp < HOT - 8.0: _said.erase("hot")
	_once("worn", sim.engine_wear > 0.6, "Engine damaged   /   use Repair car")


func hud(state: Dictionary) -> void:
	var sim = game.player.sim
	var full: bool = sim.damage_mode == Sim.Damage.FULL
	state.engine_temp = clampf((sim.engine_temp - 50.0) / 80.0, 0.0, 1.0) if full else -1.0
	state.tires = sim.tires if full else PackedFloat32Array([1, 1, 1, 1])
	state.low_fuel = sim.fuel_on and sim.fuel < LOW_FUEL
	state.prompt = prompt()
	if game.nav.target.is_finite() or game.activity:
		return
	state.places = Stops.PLACES # kind, title, road and side, for the map


func prompt() -> String:
	var wish := _wants()
	if wish.is_empty():
		return ""
	var button: String = game.interface.action_name("interact")
	var sim = game.player.sim
	match wish:
		"fuel":
			if pumping: return "Filling up   %d%%" % roundi(sim.fuel * 100.0)
			return "%s   Refuel   /   Free" % button
		"repair": return "%s   Repair   /   Free" % button
	return "%s   Roadside assistance   /   Free" % button


# --- What it looks like -----------------------------------------------------

func frame(_dt: float) -> void:
	if game.body != _body:
		_adopt(game.body)
	if not is_instance_valid(_body) or _clean == null:
		return
	var sim = game.player.sim
	for i in 4:
		var level := DamageMesh.stage(sim.zones[i])
		if sim.damage_mode == Sim.Damage.OFF: level = 0
		elif sim.damage_mode == Sim.Damage.ARCADE: level = mini(level, 2)
		stages[i] = level
	if stages != _shown:
		if stages.count(0) == 4:
			_job = null # a repair supersedes any partially built dent mesh
			_shown.fill(0)
			_show(_clean)
		elif _job == null:
			_shown = stages.duplicate()
			_job = DamageMesh.new()
			_job.begin(_clean, _shown, sim.spec.half_length, sim.spec.half_width, game.player.car_id + 5)
	if _job:
		_job.step()
		if _job.done:
			_show(_job.mesh)
			_job = null
	_wheels(sim)
	_smoke_from(sim)


func _adopt(body: Node3D) -> void:
	_body = body
	_job = null
	_clean = body.shell.mesh if is_instance_valid(body) and body.get("shell") else null
	_shown.fill(0)
	_flat_shown.fill(1.0)
	_wheel_rest.clear()
	if _clean and body.get("wheels"):
		for wheel: Node3D in body.wheels: _wheel_rest.append(wheel.transform)


func _show(mesh: Mesh) -> void:
	var shell: MeshInstance3D = _body.shell
	var materials: Array = []
	for i in shell.get_surface_override_material_count(): materials.append(shell.get_surface_override_material(i))
	shell.mesh = mesh
	for i in mini(materials.size(), mesh.get_surface_count()): shell.set_surface_override_material(i, materials[i])
	for module in game.modules.values():
		if module.has_method("body_changed"): module.body_changed()


## A flat tyre: the rim sits lower and the car leans onto it.
func _wheels(sim) -> void:
	if _wheel_rest.size() != 4:
		return
	if sim.tires != _flat_shown:
		_flat_shown = sim.tires.duplicate()
		for i in 4:
			var flat := 1.0 - _flat_shown[i]
			var rest := _wheel_rest[i]
			_body.wheels[i].position = rest.origin - Vector3.UP * (rest.origin.y * 0.16 * flat)
			_body.wheels[i].scale = rest.basis.get_scale() * Vector3(1.0 + 0.10 * flat, 1.0 - 0.16 * flat, 1.0 - 0.16 * flat)
	var lean := Vector2(_flat_shown[0] + _flat_shown[2] - _flat_shown[1] - _flat_shown[3], _flat_shown[0] + _flat_shown[1] - _flat_shown[2] - _flat_shown[3])
	if lean != Vector2.ZERO and _body.shell:
		_body.shell.rotation += Vector3(lean.y * 0.011, 0.0, -lean.x * 0.016)


func _build_smoke() -> void:
	_smoke = CPUParticles3D.new()
	var puff := QuadMesh.new()
	var look := StandardMaterial3D.new()
	look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	look.vertex_color_use_as_albedo = true
	look.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	look.billboard_keep_scale = true
	var soft := GradientTexture2D.new()
	soft.width = 32
	soft.height = 32
	soft.fill = GradientTexture2D.FILL_RADIAL
	soft.fill_from = Vector2(0.5, 0.5)
	soft.fill_to = Vector2(1.0, 0.5)
	soft.gradient = Gradient.new()
	soft.gradient.colors = PackedColorArray([Color.WHITE, Color.TRANSPARENT])
	look.albedo_texture = soft
	puff.material = look
	_smoke.mesh = puff
	_smoke.amount = 40
	_smoke.lifetime = 1.5
	_smoke.local_coords = false
	_smoke.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_smoke.emission_box_extents = Vector3(0.5, 0.05, 0.25)
	_smoke.direction = Vector3(0, 1, 0.2)
	_smoke.spread = 16.0
	_smoke.gravity = Vector3(0, 1.1, 0)
	_smoke.initial_velocity_min = 0.8
	_smoke.initial_velocity_max = 1.9
	_smoke.scale_amount_min = 0.7
	_smoke.scale_amount_max = 1.5
	_smoke.scale_amount_curve = Curve.new()
	_smoke.scale_amount_curve.add_point(Vector2(0, 0.3))
	_smoke.scale_amount_curve.add_point(Vector2(1, 1))
	_smoke.color_ramp = Gradient.new()
	_smoke.color_ramp.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0)])
	_smoke.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_smoke.emitting = false
	add_child(_smoke)


func _clear_smoke() -> void:
	_smoke_look = 0
	_smoke.emitting = false
	_smoke.restart()
	_smoke.emitting = false


## 0 none, 1 thin haze, 2 white steam, 3 dark smoke
func smoke_level(sim) -> int:
	if sim.damage_mode == Sim.Damage.OFF:
		return 0
	if sim.damage_mode == Sim.Damage.ARCADE:
		return 1 if sim.damage > 0.72 else 0
	if sim.engine_wear > 0.75: return 3
	if sim.engine_temp > HOT: return 2
	return 1 if sim.engine_wear > 0.45 else 0


func _smoke_from(sim) -> void:
	var level := smoke_level(sim) if game.game_state in ["drive", "pause", "photo", "countdown"] else 0
	if level != _smoke_look:
		_smoke_look = level
		_smoke.emitting = level > 0
		if level > 0:
			_smoke.color = [Color.WHITE, Color(0.8, 0.82, 0.86, 0.20), Color(0.95, 0.97, 1.0, 0.48), Color(0.13, 0.13, 0.15, 0.62)][level]
	if level > 0:
		var hood: Vector3 = game.player.drawn() * Vector3(0, 0.82, -sim.spec.half_length * 0.62)
		_smoke.global_position = hood
