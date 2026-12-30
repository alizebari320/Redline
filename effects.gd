extends Node3D
## Effects are stepped by the game, including during camera and weather changes.

const Motor = preload("res://fx_audio.gd")
const TRACK_PAIRS := 192
const TRACK_LIFE := 5.5
const REAR_AXLE := 1.32
const HALF_TRACK := 0.83

var _driver
var _camera: Camera3D
var _sound := Motor.new()
var _smoke: CPUParticles3D
var _rain: CPUParticles3D
var _jets: CPUParticles3D
var _sparks: CPUParticles3D
var _streaks: CPUParticles3D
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
	for emitter in [_smoke, _rain, _jets, _sparks, _streaks]:
		emitter.restart()
		emitter.emitting = false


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
		for emitter in [_smoke, _rain, _jets, _sparks, _streaks]:
			emitter.emitting = false
		_clear_tracks()


## Particle budget from the graphics preset, 0..1.
func set_quality(amount: float) -> void:
	set_particles(amount > 0.0)
	if is_equal_approx(amount, _budget) or amount <= 0.0:
		return
	_budget = amount
	for emitter: CPUParticles3D in _amounts:
		emitter.amount = maxi(4, roundi(_amounts[emitter] * amount))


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
		_update_particles(_driver.drawn(), speed, slip, wet, boost)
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
	_sparks.global_position = body * contact
	_sparks.restart()


func _emitter(count: int, life: float, shape: PrimitiveMesh, additive: bool = false,
		soft: bool = false) -> CPUParticles3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.vertex_color_use_as_albedo = true
	if additive:
		material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	if soft:
		var falloff := GradientTexture2D.new()
		falloff.width = 32
		falloff.height = 32
		falloff.fill = GradientTexture2D.FILL_RADIAL
		falloff.fill_from = Vector2(0.5, 0.5)
		falloff.fill_to = Vector2(1.0, 0.5)
		falloff.gradient = Gradient.new()
		falloff.gradient.colors = PackedColorArray([Color.WHITE, Color.TRANSPARENT])
		falloff.gradient.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CUBIC
		material.albedo_texture = falloff
		material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		material.billboard_keep_scale = true
	shape.material = material
	var emitter := CPUParticles3D.new()
	emitter.emitting = false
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
	return emitter


func _build_particles() -> void:
	var cloud := QuadMesh.new()
	cloud.size = Vector2.ONE
	_smoke = _emitter(72, 0.72, cloud, false, true)
	_smoke.emission_shape = CPUParticles3D.EMISSION_SHAPE_POINTS
	_smoke.emission_points = PackedVector3Array([
		Vector3(-HALF_TRACK, 0.16, REAR_AXLE), Vector3(HALF_TRACK, 0.16, REAR_AXLE)])
	_smoke.direction = Vector3(0.0, 0.6, 1.0)
	_smoke.spread = 44.0
	_smoke.initial_velocity_min = 0.7
	_smoke.initial_velocity_max = 2.3
	_smoke.gravity = Vector3(0.0, 1.5, 0.0)
	_smoke.scale_amount_curve = Curve.new()
	_smoke.scale_amount_curve.add_point(Vector2(0.0, 0.22))
	_smoke.scale_amount_curve.add_point(Vector2(0.53, 0.86))
	_smoke.scale_amount_curve.add_point(Vector2.ONE)
	_smoke.scale_amount_min = 1.2
	_smoke.scale_amount_max = 2.1

	var drop := BoxMesh.new()
	drop.size = Vector3(0.014, 0.4, 0.014)
	_rain = _emitter(288, 0.54, drop)
	_rain.local_coords = true
	_rain.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_rain.emission_box_extents = Vector3(10.0, 0.4, 9.0)
	_rain.preprocess = 0.43
	_rain.particle_flag_align_y = true
	_rain.spread = 2.0
	_rain.color_ramp = null

	var flame := QuadMesh.new()
	flame.size = Vector2(0.43, 0.36)
	_jets = _emitter(34, 0.145, flame, true, true)
	_jets.local_coords = true
	_jets.emission_shape = CPUParticles3D.EMISSION_SHAPE_POINTS
	_jets.emission_points = PackedVector3Array([Vector3(-0.64, 0.31, 2.1), Vector3(0.64, 0.31, 2.1)])
	_jets.direction = Vector3.BACK
	_jets.spread = 5.0
	_jets.initial_velocity_min = 6.2
	_jets.initial_velocity_max = 12.0
	_jets.color_ramp.offsets = PackedFloat32Array([0.0, 0.4, 1.0])
	_jets.color_ramp.colors = PackedColorArray([Color(0.85, 1.0, 1.0), Color(0.06, 0.72, 1.0, 0.85), Color(0.04, 0.2, 1.0, 0.0)])

	var spark := BoxMesh.new()
	spark.size = Vector3(0.018, 0.16, 0.018)
	_sparks = _emitter(42, 0.42, spark, true)
	_sparks.one_shot = true
	_sparks.explosiveness = 0.96
	_sparks.particle_flag_align_y = true
	_sparks.direction = Vector3.UP
	_sparks.spread = 80.0
	_sparks.initial_velocity_min = 2.0
	_sparks.initial_velocity_max = 9.0
	_sparks.gravity = Vector3(0.0, -17.0, 0.0)
	_sparks.color_ramp.colors = PackedColorArray([Color(1.0, 0.93, 0.57), Color(1.0, 0.26, 0.03, 0.0)])

	var streak := BoxMesh.new()
	streak.size = Vector3(0.014, 0.014, 1.35)
	_streaks = _emitter(36, 0.22, streak, true)
	_streaks.local_coords = true
	_streaks.emission_shape = CPUParticles3D.EMISSION_SHAPE_POINTS
	var ring := PackedVector3Array()
	for i in 64:
		var angle := TAU * i / 64.0
		ring.append(Vector3(5.5 * cos(angle), 3.1 * sin(angle), -6.5))
	_streaks.emission_points = ring
	_streaks.direction = Vector3.BACK
	_streaks.spread = 0.5
	_streaks.initial_velocity_min = 15.0
	_streaks.initial_velocity_max = 25.0


func _update_particles(body: Transform3D, speed: float, slip: float, wet: float, boost: bool) -> void:
	var spray := wet * smoothstep(24.0, 128.0, speed)
	var haze := maxf(slip, 0.48 * spray)
	_smoke.global_transform = body
	_smoke.emitting = haze > 0.09
	if _smoke.emitting:
		_smoke.color = Color(0.82, 0.87, 0.94, 0.14 + haze * 0.61)
	_jets.global_transform = body
	_jets.emitting = boost
	var view := _camera.global_transform
	_rain.emitting = wet > 0.01
	if _rain.emitting:
		var slant := minf(speed * 0.0036, 1.2)
		var rain_frame := Basis(Vector3.UP, view.basis.get_euler().y)
		var center := view.origin + rain_frame * Vector3(0.0, 6.8, -9.8 - 6.8 * slant)
		_rain.global_transform = Transform3D(rain_frame, center)
		_rain.direction = Vector3(0.085, -1.0, slant).normalized()
		_rain.initial_velocity_min = 26.0 * sqrt(1.0 + slant * slant)
		_rain.initial_velocity_max = _rain.initial_velocity_min * 1.09
		_rain.color = Color(0.7, 0.85, 1.0, 0.43 * wet)
	var rush := 1.0 if boost else smoothstep(175.0, 295.0, speed) * 0.5
	_streaks.emitting = rush > 0.01
	if _streaks.emitting:
		_streaks.global_transform = view
		_streaks.color = Color(0.62, 0.88, 1.0, rush * 0.46)


func _build_tracks() -> void:
	var asphalt := StandardMaterial3D.new()
	asphalt.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	asphalt.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	asphalt.vertex_color_use_as_albedo = true
	asphalt.albedo_color = Color("15151d")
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
		_fade_time = _clock + 0.07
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
				if age > 3.4:
					_tint_pair(i, _opacity[i] * (1.0 - smoothstep(3.4, TRACK_LIFE, age)))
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
			_opacity[_pair] = 0.23 + 0.51 * slip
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
