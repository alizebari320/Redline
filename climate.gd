extends Node3D
## Sky, sun, moon and weather on one continuous clock. step() is the only thing that
## advances them, so pausing the game freezes transitions, lightning and the day.
## "wet" is the 0..1 road wetness that the vehicle simulation reads.

const Textures = preload("res://rendering/textures.gd")

signal lightning(delay: float) ## A strike; thunder should follow after "delay" seconds.
signal weather_changed(index: int)

## Hours for core/settings.gd "time"; index 4 is the running day cycle.
const HOURS := [18.1, 13.0, 23.0, 6.6, 17.8, 9.2, 15.6, 17.35, 18.95]
const CYCLE := 4
const DAY_MINUTES := [12.0, 24.0, 48.0, 96.0]
## Indices match core/settings.gd "weather": cloud cover, overcast, fog density, rain, wind, storm.
const WEATHER := [
	[0.24, 0.00, 0.0009, 0.00, 0.22, 0.0], # Clear
	[0.95, 0.80, 0.0030, 0.60, 0.50, 0.0], # Rain
	[0.70, 0.72, 0.0105, 0.00, 0.06, 0.0], # Fog
	[0.55, 0.10, 0.0010, 0.00, 0.35, 0.0], # Partly cloudy
	[1.00, 0.78, 0.0018, 0.00, 0.38, 0.0], # Overcast
	[0.90, 0.62, 0.0022, 0.28, 0.40, 0.0], # Light rain
	[1.00, 0.93, 0.0052, 1.00, 0.80, 0.0], # Heavy rain
	[1.00, 1.00, 0.0042, 0.95, 1.00, 1.0], # Thunderstorm
]
const AUTOMATIC := 8
## What may follow each kind of weather when it changes on its own.
const NEXT := [[3, 3, 4, 2], [6, 5, 4], [0, 3], [0, 4, 5], [5, 1, 3], [1, 4, 3], [7, 1, 5], [6, 1, 4]]
const COVER := 0
const OVERCAST := 1
const FOG := 2
const RAIN := 3
const WIND := 4
const STORM := 5

## Look of the sky by the sine of the sun's height: zenith, horizon, glow around the
## sun, key light, key energy, ambient energy, exposure.
const LOOKS := [
	[-1.00, "050a1d", "182a4e", "000000", "a9c6ff", 0.42, 1.00, 1.18],
	[-0.42, "060c22", "1c3056", "000000", "a9c6ff", 0.40, 1.00, 1.18],
	[-0.21, "11225c", "5b6ca8", "8a4a4c", "a9b8ff", 0.02, 1.10, 1.14],
	[-0.03, "2c4a92", "e08c70", "f58a4a", "ffab7a", 1.70, 0.80, 1.02],
	[0.16, "3a74b8", "eec39a", "dc9a5a", "ffc78e", 2.35, 0.62, 0.90],
	[0.42, "1f62b8", "9cc6e6", "6c645a", "fff0de", 2.75, 0.52, 0.78],
	[1.01, "1656ac", "9ccbea", "5c5c58", "fff6ec", 2.90, 0.48, 0.70],
]

var night = 0.15
var wet = 0.0
var puddles = 0.0
var rain = 0.0
var wind = 0.2
var flash = 0.0
var lamps = 0.0 # street lighting, 0..1
var hour = 18.1
var atmosphere = Environment.new()
var sky_material = ShaderMaterial.new()
var dome_material = ShaderMaterial.new()
var key = DirectionalLight3D.new()
var fill = DirectionalLight3D.new()
var bolt = DirectionalLight3D.new()
var elapsed = 0.0
var clock_mode = -1
var weather_mode = -1
## Current weather index. Differs from weather_mode while the weather changes on its own.
var weather = 0
var brightness = 1.0
var flashes = true
var roads
var city

var covered := 0.0 # 0 under the sky .. 1 in a tunnel, eased by shelter()
var mist := 0.0 # extra haze of high ground, from set_altitude()
var _now := PackedFloat32Array([0.2, 0.0, 0.0009, 0.0, 0.2, 0.0])
var _rate := PackedFloat32Array([0.0, 0.0, 0.0, 0.0, 0.0, 0.0])
var _hours_per_second := 1.0 / 60.0
var _spell := 0.0
var _drift := Vector2.ZERO
var _light_in := 0.0
var _sky_in := 0.0
var _moving := false
var _strike_in := 6.0
var _flash_age := 9.0
var _rng := RandomNumberGenerator.new()
var _streak := MeshInstance3D.new()
var _looks: Array[Array] = []
var _volumetric := false
var _exposure := 1.0
var _sun := 0.0


func setup(road_network, downtown) -> void:
	roads = road_network
	city = downtown
	_rng.randomize()
	for look: Array in LOOKS:
		var row: Array = [look[0]]
		for i in range(1, 5): row.append(Color(look[i]).srgb_to_linear())
		row.append_array(look.slice(5))
		_looks.append(row)
	Textures.install()
	sky_material.shader = preload("res://rendering/sky.gdshader")
	var sky := Sky.new()
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	sky.process_mode = Sky.PROCESS_MODE_QUALITY
	sky.sky_material = sky_material
	atmosphere.sky = sky
	atmosphere.background_mode = Environment.BG_SKY
	atmosphere.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	atmosphere.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	atmosphere.fog_enabled = true
	atmosphere.fog_sky_affect = 0.0
	atmosphere.fog_sun_scatter = 0.05
	atmosphere.tonemap_mode = Environment.TONE_MAPPER_AGX
	atmosphere.tonemap_agx_contrast = 1.45
	atmosphere.adjustment_saturation = 1.25
	atmosphere.adjustment_contrast = 1.04
	var env := WorldEnvironment.new()
	env.environment = atmosphere
	add_child(env)
	dome_material.shader = preload("res://rendering/dome.gdshader")
	dome_material.render_priority = 100 # last of the opaque, so only visible sky is shaded
	var dome := MeshInstance3D.new()
	dome.name = "Dome"
	var ball := SphereMesh.new()
	ball.radius = 1.0
	ball.height = 2.0
	ball.radial_segments = 24
	ball.rings = 12
	dome.mesh = ball
	dome.material_override = dome_material
	dome.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	dome.custom_aabb = AABB(Vector3.ONE * -9000.0, Vector3.ONE * 18000.0)
	add_child(dome)
	key.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	key.directional_shadow_blend_splits = true
	key.shadow_bias = 0.05
	key.shadow_normal_bias = 1.7
	add_child(key)
	# Light bounced off the sunlit side of the street. It must not add a second glint.
	fill.light_specular = 0.0
	add_child(fill)
	bolt.light_color = Color(0.74, 0.83, 1.0)
	bolt.light_energy = 0.0
	bolt.visible = false
	bolt.look_at_from_position(Vector3(40, 70, -110), Vector3.ZERO)
	add_child(bolt)
	var arc := StandardMaterial3D.new()
	arc.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	arc.albedo_color = Color(4.0, 4.6, 6.0)
	arc.cull_mode = BaseMaterial3D.CULL_DISABLED
	arc.disable_fog = true
	_streak.material_override = arc
	_streak.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_streak.visible = false
	add_child(_streak)


## Settings are chosen in a menu, where nothing moves, so they show at once.
## Use change_weather() for a gradual change while driving.
func apply(settings: Dictionary) -> void:
	if clock_mode != settings.time:
		clock_mode = settings.time
		hour = HOURS[clock_mode]
	# Missions pass only a time and a kind of weather; display choices then stay.
	if settings.has("day_length"): _hours_per_second = 24.0 / (60.0 * DAY_MINUTES[settings.day_length])
	if settings.has("brightness"): brightness = [0.8, 0.9, 1.0, 1.12, 1.25][settings.brightness]
	if settings.has("flashes"): flashes = settings.flashes == 1
	if weather_mode != settings.weather:
		weather_mode = settings.weather
		_spell = 45.0
		set_weather(3 if weather_mode == AUTOMATIC else weather_mode)
	else:
		_refresh(true)


## Jump to a kind of weather, with the roads as wet as it would leave them.
func set_weather(index: int) -> void:
	change_weather(index, 0.0)
	for i in _now.size(): _now[i] = WEATHER[index][i]
	wet = _soaked()
	puddles = wet * smoothstep(0.2, 0.7, _now[RAIN])
	_moving = false
	_refresh(true)


## Blend to another kind of weather over some seconds of driving.
func change_weather(index: int, seconds: float = 30.0) -> void:
	weather = index
	for i in _now.size():
		_rate[i] = absf(WEATHER[index][i] - _now[i]) / maxf(seconds, 0.01)
	_moving = true
	weather_changed.emit(index)


## How wet the current rain leaves the road in the end.
func _soaked() -> float:
	return clampf(_now[RAIN] * 1.9, 0.0, 1.0)


func step(dt: float) -> void:
	drift(dt)
	if clock_mode == CYCLE:
		hour = fposmod(hour + dt * _hours_per_second, 24.0)
	if weather_mode == AUTOMATIC:
		_spell -= dt
		if _spell <= 0.0:
			_spell = _rng.randf_range(80.0, 170.0)
			var choices: Array = NEXT[weather]
			change_weather(choices[_rng.randi() % choices.size()], 35.0)
	if _moving:
		_moving = false
		for i in _now.size():
			_now[i] = move_toward(_now[i], WEATHER[weather][i], _rate[i] * dt)
			if _now[i] != WEATHER[weather][i]: _moving = true
	_soak(dt)
	_storm(dt)
	if clock_mode == CYCLE or _moving:
		_light_in -= dt
		_sky_in -= dt
		if _light_in <= 0.0:
			_light_in = 0.1
			_refresh(_sky_in <= 0.0)
			if _sky_in <= 0.0: _sky_in = 2.0


## Clouds and rain ripples. Also called by the menus, where the day stands still.
func drift(dt: float) -> void:
	elapsed += dt
	_drift += Vector2(0.55, 0.23) * dt * (0.006 + 0.03 * _now[WIND])
	dome_material.set_shader_parameter("drift", _drift)
	RenderingServer.global_shader_parameter_set("world_clock", fposmod(elapsed, 3600.0))


func _soak(dt: float) -> void:
	var target := _soaked()
	var before: float = wet + puddles
	if wet < target:
		wet = minf(target, wet + dt * (0.25 + _now[RAIN]) / 26.0)
	else:
		# Sun and wind dry the road; at night it takes half as long again.
		wet = maxf(target, wet - dt * (0.65 + 0.5 * _now[WIND] + 0.5 * (1.0 - night) * (1.0 - _now[OVERCAST])) / 75.0)
	var depth := target * smoothstep(0.2, 0.7, _now[RAIN])
	puddles = minf(depth, puddles + dt / 60.0) if puddles < depth else maxf(depth, puddles - dt / 110.0)
	if wet + puddles != before: _publish_wet()


func _publish_wet() -> void:
	roads.set_wet(wet)
	RenderingServer.global_shader_parameter_set("world_puddles", puddles)


func _storm(dt: float) -> void:
	if _flash_age < 1.0:
		_flash_age += dt
		# Three quick pulses, each weaker than the last.
		var pulse := exp(-_flash_age * 16.0) + 0.7 * exp(-absf(_flash_age - 0.16) * 30.0) + 0.4 * exp(-absf(_flash_age - 0.34) * 22.0)
		_set_flash(0.0 if _flash_age >= 1.0 else pulse * (1.0 if flashes else 0.12))
		_streak.visible = _flash_age < 0.24
	if _now[STORM] < 0.5:
		return
	_strike_in -= dt
	if _strike_in <= 0.0:
		_strike_in = _rng.randf_range(5.0, 17.0)
		strike()


## A flash with a visible bolt somewhere over the bay or the ridge.
func strike() -> void:
	_flash_age = 0.0
	var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
	var from: Vector3 = camera.global_position if camera else Vector3.ZERO
	var heading: float = camera.global_rotation.y if camera else 0.0
	var bearing := heading + _rng.randf_range(-1.1, 1.1)
	var distance := _rng.randf_range(420.0, 1150.0)
	var foot := from + Vector3(-sin(bearing), 0.0, -cos(bearing)) * distance
	foot.y = -5.0
	_streak.mesh = _bolt_mesh(foot, distance)
	bolt.look_at_from_position(foot + Vector3.UP * 420.0, from)
	lightning.emit(distance / 340.0)


func _bolt_mesh(foot: Vector3, distance: float) -> ArrayMesh:
	var points := PackedVector3Array()
	var side := Vector3.UP.cross(foot - global_position).normalized()
	var at := foot + Vector3.UP * 430.0 + side * _rng.randf_range(-90.0, 90.0)
	var forks := 14
	for i in forks:
		var next := at.lerp(foot, 1.0 / (forks - i)) + side * _rng.randf_range(-24.0, 24.0) * (1.0 if i < forks - 1 else 0.0)
		_segment(points, at, next, side, distance * 0.0021)
		if i in [4, 7, 9]:
			var twig := at
			for j in 4:
				var tip := twig + Vector3.DOWN * _rng.randf_range(12.0, 30.0) + side * _rng.randf_range(4.0, 26.0) * (1.0 if i != 7 else -1.0)
				_segment(points, twig, tip, side, distance * 0.0009)
				twig = tip
		at = next
	var data := []
	data.resize(Mesh.ARRAY_MAX)
	data[Mesh.ARRAY_VERTEX] = points
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, data)
	return mesh


func _segment(points: PackedVector3Array, a: Vector3, b: Vector3, side: Vector3, width: float) -> void:
	var w := side * width * 0.5
	points.append_array(PackedVector3Array([a - w, a + w, b + w, a - w, b + w, b - w]))


func _set_flash(value: float) -> void:
	flash = value
	bolt.visible = value > 0.004
	bolt.light_energy = value * 1.5
	dome_material.set_shader_parameter("flash", value)


## Stop anything that would hang in the air when a drive begins or is left.
func calm() -> void:
	_flash_age = 9.0
	_strike_in = _rng.randf_range(4.0, 9.0)
	_streak.visible = false
	_set_flash(0.0)


## Rendering quality decides whether distance haze is a volume; see rendering/quality.gd.
func set_volumetric(on: bool) -> void:
	_volumetric = on
	atmosphere.volumetric_fog_enabled = on
	if weather_mode >= 0: _refresh(false)


## Eyes adapt inside a tunnel: by day the picture brightens there within a second.
func shelter(inside: bool, dt: float) -> void:
	var before := covered
	covered = move_toward(covered, 1.0 if inside else 0.0, dt * 1.4)
	if covered != before:
		atmosphere.tonemap_exposure = _exposure * _adapted()
		key.light_energy = _sunlight()


## Shadow maps are too coarse to keep the sun out of a tunnel, so it fades instead.
func _sunlight() -> float:
	return _sun * (1.0 - 0.94 * covered)


func _adapted() -> float:
	return 1.0 + 1.1 * covered * (1.0 - night)


## Hills gather mist: a trace in fine weather, thick cloud when it is overcast or early.
func set_altitude(height: float) -> void:
	var dawn := maxf(0.0, 1.0 - absf(hour - 6.6) / 2.6)
	var wanted := smoothstep(45.0, 190.0, height) * (0.0006 + 0.0062 * _now[OVERCAST] + 0.0030 * dawn)
	if absf(wanted - mist) < 0.00005: return
	mist = lerpf(mist, wanted, 0.12)
	atmosphere.fog_density = _haze()


func _haze() -> float:
	return (_now[FOG] + mist) * (0.35 if _volumetric else 1.0)


func sun_path(at_hour: float) -> Vector3:
	# A northern summer: up over the eastern ridge, high in the south at midday and
	# down into the bay north-west of town, in view of the coast road.
	var turn := (at_hour - 6.0) * PI / 12.0
	var lift := asin(clampf(0.13 + 0.80 * sin(turn), -0.99, 0.99))
	var bearing := lerpf(2.72, -2.72, (at_hour - 6.0) / 12.0) if at_hour > 0.0 else 0.0
	return Vector3(sin(bearing) * cos(lift), sin(lift), cos(bearing) * cos(lift))


func moon_path(at_hour: float) -> Vector3:
	var turn := (at_hour - 18.4) * PI / 12.0
	return Vector3(cos(turn) * 0.62, 0.02 + sin(turn) * 0.46, -1.0).normalized()


func _refresh(rebuild_sky: bool) -> void:
	var solar := sin((hour - 6.0) * PI / 12.0)
	night = 1.0 - smoothstep(-0.38, 0.06, solar)
	rain = _now[RAIN]
	wind = _now[WIND]
	var over := _now[OVERCAST]
	var i := 1
	while i < _looks.size() - 1 and _looks[i][0] < solar: i += 1
	var a: Array = _looks[i - 1]
	var b: Array = _looks[i]
	var t := clampf((solar - a[0]) / (b[0] - a[0]), 0.0, 1.0)
	var zenith: Color = a[1].lerp(b[1], t)
	var horizon: Color = a[2].lerp(b[2], t)
	var glow: Color = a[3].lerp(b[3], t)
	var light: Color = a[4].lerp(b[4], t)
	var energy: float = lerpf(a[5], b[5], t) * (1.0 - over * 0.93)
	var ambient: float = lerpf(a[6], b[6], t)
	var sun := sun_path(hour)
	var moon := moon_path(hour)
	var moonlit := solar < -0.21
	var globals := RenderingServer
	globals.global_shader_parameter_set("sky_zenith", _v(zenith))
	globals.global_shader_parameter_set("sky_horizon", _v(horizon))
	globals.global_shader_parameter_set("sky_glow", _v(glow))
	globals.global_shader_parameter_set("sky_sun", sun)
	globals.global_shader_parameter_set("sky_moon", moon)
	globals.global_shader_parameter_set("sky_light", _v(light) * energy)
	globals.global_shader_parameter_set("sky_overcast", over)
	globals.global_shader_parameter_set("world_rain", rain)
	globals.global_shader_parameter_set("world_wind", wind)
	# Street lights come on together at dusk, windows one by one in the city shader.
	lamps = smoothstep(0.05, 0.13, maxf(night, over * 0.10))
	globals.global_shader_parameter_set("lamp_power", 4.4 * lamps)
	dome_material.set_shader_parameter("cover", _now[COVER])
	dome_material.set_shader_parameter("density", 0.35 + 0.65 * over)
	var ground := horizon.lerp(Color(0.10, 0.10, 0.11) * maxf(0.06, energy * 0.8), 0.72) * 0.6
	if rebuild_sky:
		# Real shade is far less blue than the zenith: streets and haze add neutral light.
		sky_material.set_shader_parameter("zenith", _v(zenith.lerp(Color(1, 1, 1) * zenith.get_luminance() * 1.3, 0.45 * (1.0 - night))))
		sky_material.set_shader_parameter("horizon", _v(horizon))
		sky_material.set_shader_parameter("glow", _v(glow))
		sky_material.set_shader_parameter("sun_direction", sun)
		sky_material.set_shader_parameter("overcast", over)
		sky_material.set_shader_parameter("ground", _v(ground))
	# At night a little flat blue keeps unlit corners readable.
	atmosphere.ambient_light_color = Color(0.34, 0.45, 0.80)
	atmosphere.ambient_light_sky_contribution = 1.0 - 0.13 * night
	# Low cloud over a lit city throws its light back down.
	atmosphere.ambient_light_energy = ambient * (1.0 + 0.12 * over + 0.9 * over * night)
	_exposure = lerpf(a[7], b[7], t) * brightness * (1.0 + 0.16 * over * (1.0 - night))
	atmosphere.tonemap_exposure = _exposure * _adapted()
	var air := horizon.lerp(zenith, 0.30 + 0.25 * over)
	air = air.lerp(Color(1, 1, 1) * air.get_luminance(), 0.55 * over) * (1.0 - 0.18 * over)
	atmosphere.fog_light_color = air.linear_to_srgb()
	atmosphere.fog_light_energy = 1.0
	atmosphere.fog_density = _haze()
	atmosphere.fog_sun_scatter = 0.10 * (1.0 - over)
	if _volumetric:
		atmosphere.volumetric_fog_density = _now[FOG] * 1.1 + 0.0006
		atmosphere.volumetric_fog_albedo = air.linear_to_srgb()
		atmosphere.volumetric_fog_length = 180.0
		atmosphere.volumetric_fog_ambient_inject = 0.7
	key.light_color = light.linear_to_srgb()
	# Compatibility adds a light with shadows as a second pass on encoded colours, where
	# a sum comes out brighter and paler than in linear light. These factors undo that.
	var doubled: bool = key.shadow_enabled and RenderingServer.get_current_rendering_method() == "gl_compatibility"
	_sun = energy * (0.5 if doubled else 1.0)
	key.light_energy = _sunlight()
	if doubled: atmosphere.ambient_light_energy *= 0.88
	key.light_specular = 1.0 - over
	key.visible = energy > 0.012
	key.shadow_opacity = 1.0 - 0.7 * over
	var from := moon if moonlit else sun
	key.look_at_from_position(Vector3(from.x, maxf(from.y, 0.27), from.z) * 110.0, Vector3.ZERO)
	fill.light_color = air.lerp(Color(1, 1, 1) * air.get_luminance(), 0.3).linear_to_srgb()
	fill.light_energy = lerpf(0.42, 0.07, night) * (0.88 if doubled else 1.0)
	fill.look_at_from_position(Vector3(-from.x, 0.75, 0.9) * 90.0, Vector3.ZERO)
	_publish_wet()
	roads.set_night(night)
	city.set_night(night)


static func _v(c: Color) -> Vector3:
	return Vector3(c.r, c.g, c.b)
