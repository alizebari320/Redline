extends Node3D
## Effects are stepped by the game, including during camera and weather changes.

const Motor = preload("res://fx_audio.gd")
const TRACK_PAIRS := 320
const TRACK_LIFE := 26.0
const TRACK_FADE := 9.0 # seconds at the end of its life
const REAR_AXLE := 1.32
const HALF_TRACK := 0.83

var _driver
var _camera: Camera3D
var _sound := Motor.new()
var _smoke: CPUParticles3D
var _spray: CPUParticles3D
var _rain: CPUParticles3D
var _splashes: CPUParticles3D
var _sparks: CPUParticles3D
var _debris: CPUParticles3D
var _streaks: CPUParticles3D
var _flames: Array[MeshInstance3D] = []
var _flame := ShaderMaterial.new()
var _boost_heat := 0.0
var _pop := 0.0
var _downpour := 0.0
var _wind := 0.0
var _idle: Dictionary[CPUParticles3D, float] = {} # seconds since each emitter stopped
var _particles_on := true
var _budget := 1.0
var _amounts: Dictionary[CPUParticles3D, int] = {}
var _paused := false

var _previous_position := Vector3.ZERO
var _previous_velocity := Vector2.ZERO
var _previous_speed := 0.0
var _previous_damage := 0.0
var _previous_gear := 0
var _impact_cooldown := 0.0

var _tracks := MultiMesh.new()
var _birth := PackedFloat32Array()
var _opacity := PackedFloat32Array()
var _pair := 0
var _clock := 0.0
var _fade_time := 0.0
var _last_stamp := -1.0
var _rear := Vector3.ZERO
var _offset := Vector3.ZERO


func setup(player, camera: Camera3D) -> void:
	_driver = player
	_camera = camera
	add_child(_sound)
	_sound.setup()
	_build_particles()
	_build_tracks()


func reset_drive() -> void:
	_clear_tracks()
	_previous_gear = 0
	_impact_cooldown = 0.0
	_boost_heat = 0.0
	_pop = 0.0
	for emitter in _amounts:
		emitter.restart()
		emitter.emitting = false
		emitter.visible = false


func pause_effects(paused: bool) -> void:
	if _paused == paused:
		return
	_paused = paused
	visible = _particles_on and not paused
	if paused:
		_sound.stop_drive()
		_previous_gear = 0
		_last_stamp = -1.0
		_impact_cooldown = 0.0


func set_particles(on: bool) -> void:
	if on == _particles_on:
		return
	_particles_on = on
	visible = on and not _paused
	if not on:
		for emitter in _amounts: emitter.emitting = false
		_clear_tracks()


## Particle budget from the graphics preset, 0..1.
func set_quality(amount: float) -> void:
	set_particles(amount > 0.0)
	if is_equal_approx(amount, _budget) or amount <= 0.0:
		return
	_budget = amount
	for emitter: CPUParticles3D in _amounts:
		emitter.amount = maxi(4, roundi(_amounts[emitter] * amount))


## Falling rain and wind, 0..1. Both are apart from the wetness of the road, which
## outlasts a shower, and there is none in a tunnel.
func sky(rain: float, wind: float) -> void:
	_downpour = rain
	_wind = wind


func set_volume(volume: float) -> void:
	_sound.set_volume(volume)


func cue(kind: String) -> void:
	if kind == "crash":
		_impact(1.0)
	else:
		_sound.cue(kind)


func step(dt: float, wet: float, volume: float, patrol: float = 0.0) -> void:
	set_volume(volume)
	if _paused or dt <= 0.0:
		return
	wet = clampf(wet, 0.0, 1.0)
	var body: Transform3D = _driver.global_transform
	var travel := body.origin - _previous_position
	var speed: float = _driver.speed
	var gear: int = _driver.gear
	var boost: bool = _driver.boosting
	var damage: float = _driver.damage
	var slip: float = _driver.drift
	var reset := _previous_gear == 0 or travel.length() > 4.0 + 110.0 * dt
	var accel := 0.0 if reset else (speed - _previous_speed) / (3.6 * dt)
	var shifted := not reset and gear > 0 and _previous_gear > 0 and gear != _previous_gear
	_impact_cooldown = maxf(0.0, _impact_cooldown - dt)
	if reset:
		_last_stamp = -1.0
		travel = Vector3.ZERO
	elif damage > _previous_damage + 0.002 or (damage >= 1.0 and accel < -55.0):
		_impact(clampf(0.35 + (damage - _previous_damage) * 4.0, 0.35, 1.0))
	if _driver.braking:
		slip = maxf(slip, 0.36 * smoothstep(36.0, 112.0, speed))
	# Estimate throttle from acceleration, allowing for drag at high speed.
	var load_hint := smoothstep(-0.6, 6.5, accel + minf(speed * 0.018, 4.6))
	if _driver.braking:
		load_hint = 0.0
	elif boost:
		load_hint = 1.0
	_sound.drive(dt, _driver.rpm * _driver.sim.spec.voice_pitch, speed, load_hint, slip, boost, wet, shifted, patrol)
	if _particles_on:
		if shifted and gear > _previous_gear and load_hint > 0.5 and _driver.rpm > 4200.0: _pop = 0.13
		_update_particles(dt, _driver.drawn(), speed, slip, wet, boost)
		_update_tracks(dt, body.origin, travel, slip * (1.0 - 0.47 * wet))
	_previous_position = body.origin
	_previous_velocity = _driver.velocity
	_previous_speed = speed
	_previous_gear = gear
	_previous_damage = damage


func _impact(strength: float) -> void:
	# Both the game and damage detection may report the same collision.
	if _impact_cooldown > 0.0:
		return
	_impact_cooldown = 0.28
	_sound.cue("crash", strength)
	if not _particles_on or _paused:
		return
	var loss: Vector2 = _previous_velocity - _driver.velocity
	var body: Transform3D = _driver.global_transform
	var contact := body.basis.inverse() * Vector3(loss.x, 0.0, loss.y)
	if contact.length_squared() < 0.5:
		contact = Vector3.FORWARD
	contact /= maxf(absf(contact.x) / 0.96, absf(contact.z) / 2.1)
	contact.y = 0.38
	for burst: CPUParticles3D in [_sparks, _debris]:
		if burst == _debris and strength < 0.45: continue
		burst.global_position = body * contact
		burst.initial_velocity_max = lerpf(4.0, 11.0, strength)
		burst.visible = true
		_idle[burst] = 0.0
		burst.restart()


func _emitter(count: int, life: float, shape: PrimitiveMesh, shader: Shader) -> CPUParticles3D:
	var material := ShaderMaterial.new()
	material.shader = shader
	shape.material = material
	var emitter := CPUParticles3D.new()
	emitter.emitting = false
	emitter.visible = false
	emitter.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	emitter.amount = count
	emitter.lifetime = life
	emitter.mesh = shape
	emitter.gravity = Vector3.ZERO
	emitter.local_coords = false
	emitter.color_ramp = Gradient.new()
	emitter.color_ramp.colors = PackedColorArray([Color.WHITE, Color(1.0, 1.0, 1.0, 0.0)])
	add_child(emitter)
	_amounts[emitter] = count
	_idle[emitter] = 99.0
	return emitter


## An emitter is drawn only while it has particles in the air.
func _run(emitter: CPUParticles3D, on: bool, dt: float) -> void:
	emitter.emitting = on
	_idle[emitter] = 0.0 if on else _idle[emitter] + dt
	emitter.visible = _idle[emitter] < emitter.lifetime * 1.1


func _ribbon(length: float) -> QuadMesh:
	var mesh := QuadMesh.new()
	mesh.size = Vector2(1.0, length)
	return mesh


func _look(emitter: CPUParticles3D, values: Dictionary) -> void:
	for key: String in values: emitter.mesh.material.set_shader_parameter(key, values[key])


func _grow(emitter: CPUParticles3D, points: Array[Vector2]) -> void:
	emitter.scale_amount_curve = Curve.new()
	for point in points: emitter.scale_amount_curve.add_point(point)


func _build_particles() -> void:
	const Puff := preload("res://rendering/puff.gdshader")
	const Streak := preload("res://rendering/streak.gdshader")
	var wheels := PackedVector3Array([Vector3(-HALF_TRACK, 0.16, REAR_AXLE), Vector3(HALF_TRACK, 0.16, REAR_AXLE)])
	# Tyre smoke hangs in the air and spreads; dust on loose ground uses it too.
	_smoke = _emitter(110, 1.7, QuadMesh.new(), Puff)
	_smoke.emission_shape = CPUParticles3D.EMISSION_SHAPE_POINTS
	_smoke.emission_points = wheels
	_smoke.direction = Vector3(0.0, 0.45, 1.0)
	_look(_smoke, {"ragged": 0.38})
	_smoke.spread = 24.0
	_smoke.initial_velocity_min = 0.6
	_smoke.initial_velocity_max = 2.4
	_smoke.damping_min = 0.8
	_smoke.damping_max = 1.4
	_smoke.gravity = Vector3(0.0, 0.75, 0.0)
	_smoke.scale_amount_min = 2.6
	_smoke.scale_amount_max = 4.6
	_grow(_smoke, [Vector2(0.0, 0.24), Vector2(0.4, 0.70), Vector2.ONE])
	_smoke.color_ramp.offsets = PackedFloat32Array([0.0, 0.04, 0.45, 1.0])
	_smoke.color_ramp.colors = PackedColorArray([Color(1, 1, 1, 0.0), Color.WHITE, Color(1, 1, 1, 0.6), Color(1, 1, 1, 0.0)])

	# Water thrown up by the wheels: finer, lower and gone sooner than smoke.
	_spray = _emitter(90, 0.7, QuadMesh.new(), Puff)
	_look(_spray, {"ragged": 0.7})
	_spray.emission_shape = CPUParticles3D.EMISSION_SHAPE_POINTS
	_spray.emission_points = wheels
	_spray.direction = Vector3(0.0, 0.55, 1.0)
	_spray.spread = 24.0
	_spray.gravity = Vector3(0.0, -2.2, 0.0)
	_spray.scale_amount_min = 1.7
	_spray.scale_amount_max = 3.2
	_grow(_spray, [Vector2(0.0, 0.22), Vector2(0.5, 0.8), Vector2.ONE])

	_rain = _emitter(680, 0.54, _ribbon(1.0), Streak)
	_look(_rain, {"width": 0.011})
	_rain.local_coords = true
	_rain.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_rain.emission_box_extents = Vector3(10.0, 0.4, 10.5)
	_rain.preprocess = 0.43
	_rain.particle_flag_align_y = true
	_rain.spread = 2.0
	_rain.scale_amount_min = 0.45
	_rain.scale_amount_max = 0.85
	_rain.color_ramp = null

	# Drops bursting on the road around the car.
	_splashes = _emitter(90, 0.17, QuadMesh.new(), Puff)
	_look(_splashes, {"ragged": 1.2})
	_splashes.local_coords = true
	_splashes.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_splashes.emission_box_extents = Vector3(9.0, 0.0, 11.0)
	_splashes.direction = Vector3.UP
	_splashes.spread = 12.0
	_splashes.initial_velocity_min = 0.3
	_splashes.initial_velocity_max = 0.9
	_splashes.scale_amount_min = 0.10
	_splashes.scale_amount_max = 0.24
	_grow(_splashes, [Vector2(0.0, 0.35), Vector2.ONE])

	_flame.shader = preload("res://rendering/flame.gdshader")
	var tongue := QuadMesh.new()
	tongue.material = _flame
	for x in [-0.62, 0.62]:
		var flame := MeshInstance3D.new()
		flame.mesh = tongue
		flame.set_meta("x", x)
		flame.custom_aabb = AABB(Vector3.ONE * -1.6, Vector3.ONE * 3.2)
		flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		flame.visible = false
		add_child(flame)
		_flames.append(flame)

	_sparks = _emitter(56, 0.55, _ribbon(0.30), Streak)
	_look(_sparks, {"width": 0.014, "glow": 1.0, "gain": 3.0})
	_sparks.one_shot = true
	_sparks.explosiveness = 0.92
	_sparks.particle_flag_align_y = true
	_sparks.direction = Vector3.UP
	_sparks.spread = 80.0
	_sparks.initial_velocity_min = 2.0
	_sparks.initial_velocity_max = 9.0
	_sparks.gravity = Vector3(0.0, -15.0, 0.0)
	_sparks.color_ramp.colors = PackedColorArray([Color(1.0, 0.72, 0.32), Color(1.0, 0.30, 0.04, 0.0)])

	var shard := BoxMesh.new()
	shard.size = Vector3(0.09, 0.02, 0.06)
	_debris = _emitter(16, 1.1, shard, null)
	var plastic := StandardMaterial3D.new()
	plastic.albedo_color = Color("20242b")
	plastic.roughness = 0.5
	shard.material = plastic
	_debris.one_shot = true
	_debris.explosiveness = 1.0
	_debris.particle_flag_align_y = true # tumbles as it falls
	_debris.direction = Vector3.UP
	_debris.spread = 65.0
	_debris.initial_velocity_min = 1.5
	_debris.initial_velocity_max = 7.0
	_debris.gravity = Vector3(0.0, -9.8, 0.0)
	_debris.scale_amount_min = 0.5
	_debris.scale_amount_max = 1.8
	_debris.color_ramp = null

	_streaks = _emitter(30, 0.24, _ribbon(1.5), Streak)
	_look(_streaks, {"width": 0.007, "glow": 1.0})
	_streaks.local_coords = true
	_streaks.particle_flag_align_y = true
	_streaks.emission_shape = CPUParticles3D.EMISSION_SHAPE_POINTS
	var ring := PackedVector3Array()
	for i in 64:
		var angle := TAU * i / 64.0
		ring.append(Vector3(5.5 * cos(angle), 3.1 * sin(angle), -7.5))
	_streaks.emission_points = ring
	_streaks.direction = Vector3.BACK
	_streaks.spread = 0.5
	_streaks.initial_velocity_min = 15.0
	_streaks.initial_velocity_max = 25.0


func _update_particles(dt: float, body: Transform3D, speed: float, slip: float, wet: float, boost: bool) -> void:
	var sim = _driver.sim
	var ahead: Vector3 = -body.basis.z * speed / 3.6
	# Loose ground gives dust instead of tyre smoke; water allows neither.
	var loose: float = 1.0 - smoothstep(0.80, 0.93, sim.surface)
	var burn := maxf(slip, sim.wheelspin * 0.9) * (1.0 - 0.85 * wet)
	var dust := loose * smoothstep(12.0, 90.0, speed) * (1.0 - wet)
	var haze := maxf(burn, dust)
	_smoke.global_transform = body
	_run(_smoke, haze > 0.09, dt)
	if _smoke.emitting:
		var tint := Color(0.88, 0.90, 0.94).lerp(Color(0.80, 0.68, 0.50), loose)
		tint.a = 0.16 + haze * 0.56
		_smoke.color = tint
		_fling(_smoke, body, lerpf(0.34, 0.68, loose), Vector3(0.0, 0.7, 1.3))
		_smoke.gravity = Vector3(_wind * 1.6, 0.75 - 0.55 * loose, _wind * 0.7)
	var thrown := wet * smoothstep(22.0, 130.0, speed)
	_spray.global_transform = body
	_run(_spray, thrown > 0.04, dt)
	if _spray.emitting:
		_spray.color = Color(0.86, 0.92, 1.0, 0.10 + thrown * 0.42)
		_fling(_spray, body, 0.45, Vector3(0.0, 1.6, 0.8))
	var view := _camera.global_transform
	_run(_rain, _downpour > 0.02, dt)
	if _rain.emitting:
		var slant := minf(speed * 0.0036, 1.2)
		var rain_frame := Basis(Vector3.UP, view.basis.get_euler().y)
		var center := view.origin + rain_frame * Vector3(-_wind * 1.2, 6.8, -8.4 - 6.8 * slant)
		_rain.global_transform = Transform3D(rain_frame, center)
		_rain.direction = Vector3(0.03 + 0.16 * _wind, -1.0, slant).normalized()
		_rain.initial_velocity_min = 26.0 * sqrt(1.0 + slant * slant)
		_rain.initial_velocity_max = _rain.initial_velocity_min * 1.09
		_rain.color = Color(0.86, 0.93, 1.0, 0.45 + 0.40 * _downpour)
	_run(_splashes, _downpour > 0.2 and speed < 150.0, dt)
	if _splashes.emitting:
		_splashes.global_transform = Transform3D(body.basis, body.origin + ahead * 0.10 - body.basis.z * 3.0 + body.basis.y * 0.05)
		_splashes.color = Color(0.92, 0.96, 1.0, 0.8 * _downpour)
	_boost_heat = move_toward(_boost_heat, 1.0 if boost else 0.0, dt * (9.0 if boost else 6.0))
	_pop = maxf(0.0, _pop - dt)
	var heat := maxf(_boost_heat, _pop * 6.0)
	if (heat > 0.01) != _flames[0].visible:
		for flame in _flames: flame.visible = heat > 0.01
	if heat > 0.01:
		var backfire := _pop > 0.0 and _boost_heat < 0.05
		_flame.set_shader_parameter("power", minf(heat, 1.0) * (0.45 if backfire else 1.0))
		_flame.set_shader_parameter("core", Color(1.0, 0.86, 0.52) if backfire else Color(0.75, 0.92, 1.0))
		_flame.set_shader_parameter("rim", Color(1.0, 0.25, 0.03) if backfire else Color(0.05, 0.30, 1.0))
		for flame in _flames:
			flame.global_transform = body.translated_local(Vector3(flame.get_meta("x", 0.62), 0.31, sim.spec.half_length - 0.02))
	var rush := 1.0 if boost else smoothstep(175.0, 295.0, speed) * 0.5
	_run(_streaks, rush > 0.01, dt)
	if _streaks.emitting:
		_streaks.global_transform = view
		_streaks.color = Color(0.72, 0.90, 1.0, rush * 0.30)


## Puffs keep a share of the car's speed, so they trail behind it instead of staying put.
func _fling(emitter: CPUParticles3D, body: Transform3D, share: float, own: Vector3) -> void:
	var push: Vector3 = body.basis.inverse() * Vector3(_driver.velocity.x, 0.0, _driver.velocity.y) * share + own
	emitter.direction = push.normalized()
	emitter.initial_velocity_min = push.length() * 0.75
	emitter.initial_velocity_max = push.length() * 1.15


func _build_tracks() -> void:
	var asphalt := ShaderMaterial.new()
	asphalt.shader = preload("res://rendering/skid.gdshader")
	var rubber := PlaneMesh.new()
	rubber.size = Vector2.ONE
	rubber.material = asphalt
	_tracks.transform_format = MultiMesh.TRANSFORM_3D
	_tracks.use_colors = true
	_tracks.mesh = rubber
	_tracks.instance_count = TRACK_PAIRS * 2
	_birth.resize(TRACK_PAIRS)
	_opacity.resize(TRACK_PAIRS)
	_clear_tracks()
	var strip := MultiMeshInstance3D.new()
	strip.multimesh = _tracks
	strip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(strip)


func _clear_tracks() -> void:
	_tracks.visible_instance_count = 0
	_pair = 0
	_last_stamp = -1.0


func _tint_pair(pair: int, alpha: float) -> void:
	var tint := Color(1.0, 1.0, 1.0, alpha)
	_tracks.set_instance_color(pair * 2, tint)
	_tracks.set_instance_color(pair * 2 + 1, tint)


func _update_tracks(dt: float, center: Vector3, travel: Vector3, slip: float) -> void:
	_clock += dt
	# A fixed ring of paired, slope-following quads; fade only the old segments.
	if _clock >= _fade_time and _tracks.visible_instance_count > 0:
		_fade_time = _clock + 0.25
		var alive := false
		for i in (_tracks.visible_instance_count >> 1):
			if _opacity[i] <= 0.0:
				continue
			var age := _clock - _birth[i]
			if age >= TRACK_LIFE:
				_opacity[i] = 0.0
				_tint_pair(i, 0.0)
			else:
				alive = true
				if age > TRACK_LIFE - TRACK_FADE:
					_tint_pair(i, _opacity[i] * (1.0 - smoothstep(TRACK_LIFE - TRACK_FADE, TRACK_LIFE, age)))
		if not alive:
			_clear_tracks()
	if slip < 0.14:
		_last_stamp = -1.0
		return
	if _clock - _last_stamp < 0.027:
		return
	var flat := Basis(Vector3.UP, _driver.yaw)
	var axle := flat.z * REAR_AXLE
	var across := flat.x * HALF_TRACK
	# Derive grade from travel so suspension roll doesn't lift a track off the road.
	var slope := travel.y / maxf(0.001, travel.x * travel.x + travel.z * travel.z)
	axle.y = axle.dot(travel) * slope + 0.035
	across.y = across.dot(travel) * slope
	var rear := center + axle
	if _last_stamp >= 0.0:
		var distance := rear.distance_to(_rear)
		if distance < 0.32:
			return
		if distance < 6.0:
			_stamp(_pair * 2, _rear - _offset, rear - across)
			_stamp(_pair * 2 + 1, _rear + _offset, rear + across)
			_birth[_pair] = _clock
			_opacity[_pair] = 0.26 + 0.56 * slip
			_tint_pair(_pair, _opacity[_pair])
			_tracks.visible_instance_count = maxi(_tracks.visible_instance_count, _pair * 2 + 2)
			_pair = (_pair + 1) % TRACK_PAIRS
	_rear = rear
	_offset = across
	_last_stamp = _clock


func _stamp(index: int, a: Vector3, b: Vector3) -> void:
	var along := b - a
	var right := Vector3.UP.cross(along).normalized()
	var normal := along.cross(right).normalized()
	var shape := Basis(right * 0.25, normal, along + along.normalized() * 0.025)
	_tracks.set_instance_transform(index, Transform3D(shape, to_local((a + b) * 0.5)))
