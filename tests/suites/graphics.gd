extends RefCounted
## Sky, weather, quality presets and effects: every combination applies, nothing
## moves while the game is paused, and settings return to what they were.

const Climate = preload("res://climate.gd")
const Quality = preload("res://rendering/quality.gd")
const Renderer = preload("res://rendering/renderer.gd")
const Core = preload("res://core/settings.gd")
const DT := 1.0 / 30.0

var t
var game
var climate
var graphics


func run(harness) -> void:
	t = harness
	game = await t.launch()
	if game == null: return
	climate = game.climate
	graphics = game.module("graphics")
	game.start_mode("free")
	_skies()
	_wetness()
	_changes()
	_storm()
	_paused()
	_presets()
	_renderer()
	await _lamps()
	await _effects()
	var before := Performance.get_monitor(Performance.OBJECT_NODE_COUNT)
	for level in [0, 3, 0, 3]:
		_choose("graphics", level)
		game.start_mode("free")
	await t.process_frame
	await t.process_frame
	var after := Performance.get_monitor(Performance.OBJECT_NODE_COUNT)
	t._check(absf(after - before) < 60.0, "switching presets keeps the node count (%d, %d)" % [before, after])
	await t.close(game)
	game = null
	climate = null
	graphics = null


func _choose(key: String, value: int) -> void:
	game.change_setting(key, value - game.profile.settings[key])


func _run(seconds: float) -> void:
	for i in int(seconds / DT): climate.step(DT)


func _skies() -> void:
	var times: Array = Core.TABLE.time[3]
	var kinds: Array = Core.TABLE.weather[3]
	t._check(times.size() == Climate.HOURS.size() and kinds.size() == Climate.WEATHER.size() + 1, "every time and weather on the page has data")
	var bad := ""
	for time in times.size():
		for kind in kinds.size():
			climate.apply({"time": time, "weather": kind})
			_run(0.3)
			var energy: float = climate.key.light_energy
			var fine: bool = is_finite(energy) and energy >= 0.0 and energy < 5.0 and climate.key.position.y > 1.0
			fine = fine and climate.atmosphere.tonemap_exposure > 0.3 and climate.atmosphere.fog_density < 0.03
			fine = fine and climate.wet >= 0.0 and climate.wet <= 1.0 and climate.rain >= 0.0 and climate.rain <= 1.0
			if not fine: bad += " %s/%s" % [times[time], kinds[kind]]
	t._check(bad == "", "every weather works at every hour" + bad)
	climate.apply({"time": 2, "weather": 0})
	t._check(climate.night > 0.9 and climate.lamps > 0.99, "street lights burn at midnight")
	climate.apply({"time": 1, "weather": 0})
	t._check(climate.night < 0.05 and climate.lamps < 0.01 and climate.wet == 0.0, "noon is bright, dry and unlit")
	# A whole day: light must move without jumps.
	climate.apply({"time": Climate.CYCLE, "weather": 0, "day_length": 0})
	var jump := 0.0
	var last: float = climate.night
	var dark := false
	var light := false
	climate.hour = 12.0
	for i in 960:
		climate.hour = fposmod(12.0 + i / 40.0, 24.0)
		climate._refresh(false)
		if i > 0: jump = maxf(jump, absf(climate.night - last))
		last = climate.night
		dark = dark or last > 0.95
		light = light or last < 0.02
	t._check(dark and light and jump < 0.05, "day turns to night gradually (largest step %.3f)" % jump)
	var from: float = climate.hour
	_run(10.0)
	t._check(is_equal_approx(fposmod(climate.hour - from, 24.0), 24.0 * 10.0 / (12.0 * 60.0)), "a short day lasts twelve minutes")


func _wetness() -> void:
	climate.apply({"time": 1, "weather": 0})
	climate.change_weather(6, 5.0)
	_run(1.0)
	t._check(climate.wet < 0.15, "roads do not get soaked at once")
	var before: float = climate.wet
	_run(8.0)
	t._check(climate.wet > before + 0.05 and climate.puddles < climate.wet, "rain wets the road before puddles fill")
	_run(90.0)
	t._check(climate.wet > 0.98 and climate.puddles > 0.95, "a downpour soaks it")
	climate.change_weather(0, 5.0)
	_run(20.0)
	t._check(climate.rain == 0.0 and climate.wet > 0.4 and climate.wet < 0.98, "the road dries slowly after the rain (%.2f)" % climate.wet)
	_run(200.0)
	t._check(climate.wet == 0.0 and climate.puddles == 0.0, "and is dry in the end")
	climate.set_weather(5)
	var drizzle: float = climate.puddles
	climate.set_weather(6)
	t._check(drizzle < 0.1 and climate.puddles > 0.9, "light rain leaves no deep puddles")


func _changes() -> void:
	climate.apply({"time": 1, "weather": Climate.AUTOMATIC})
	var seen := {}
	climate.weather_changed.connect(func(index): seen[index] = true)
	climate._rng.seed = 11
	for i in 40:
		climate._spell = 0.0
		climate.step(DT)
	t._check(seen.size() > 3, "the weather changes by itself (%d kinds)" % seen.size())
	for connection in climate.weather_changed.get_connections(): climate.weather_changed.disconnect(connection.callable)


func _storm() -> void:
	climate.apply({"time": 2, "weather": 7, "flashes": 1})
	var strikes: Array[float] = []
	var heard := func(delay): strikes.append(delay)
	climate.lightning.connect(heard)
	var peak := 0.0
	for i in 40 * 30:
		climate.step(DT)
		peak = maxf(peak, climate.flash)
	t._check(strikes.size() >= 2 and strikes[0] > 0.5 and strikes[0] < 6.0 and peak > 0.4, "lightning strikes and thunder follows (%d)" % strikes.size())
	climate.apply({"time": 2, "weather": 7, "flashes": 0})
	climate.calm()
	peak = 0.0
	climate.strike()
	for i in 20:
		climate.step(DT)
		peak = maxf(peak, climate.flash)
	t._check(peak > 0.0 and peak < 0.2, "flashes can be reduced")
	climate.calm()
	t._check(climate.flash == 0.0 and not climate.bolt.visible and not climate._streak.visible, "a new drive starts without a hanging bolt")
	climate.lightning.disconnect(heard)


func _paused() -> void:
	game.start_mode("free")
	climate.apply({"time": Climate.CYCLE, "weather": 7})
	climate.change_weather(0, 20.0)
	climate.strike()
	climate.step(DT)
	game.pause_drive()
	var held := [climate.hour, climate.wet, climate.flash, climate.rain, climate.elapsed]
	for i in 60:
		game._physics_process(DT)
		game._process(DT)
	t._check(held == [climate.hour, climate.wet, climate.flash, climate.rain, climate.elapsed], "time, rain and lightning stand still in the pause menu")
	t._check(not game.effects.visible and not graphics._glass.visible, "nor do particles show")
	game.command("resume")
	game._physics_process(DT)
	t._check(climate.elapsed > held[4], "and go on afterwards")


func _presets() -> void:
	var levels: Array[Dictionary] = []
	for level in 4:
		_choose("graphics", level)
		levels.append(graphics.quality.duplicate())
	var rising := true
	for key: String in Quality.PRESETS:
		for level in 3:
			rising = rising and levels[level + 1][key] >= levels[level][key]
	t._check(rising and levels[0] != levels[1] and levels[1] != levels[2] and levels[2] != levels[3], "each preset costs more than the one below")
	t._check(climate.key.shadow_enabled and game.effects.visible, "ultra has shadows and particles")
	_choose("graphics", 0)
	t._check(not climate.atmosphere.ssao_enabled and not climate.atmosphere.glow_enabled and not climate.atmosphere.adjustment_enabled, "low draws no full-screen passes")
	_choose("shadows", 4)
	t._check(graphics.quality.shadows == 3 and climate.key.directional_shadow_max_distance > 100.0, "an override wins over the preset")
	_choose("shadows", 0)
	t._check(graphics.quality == levels[0], "and Preset restores it")
	for key: String in Core.TABLE:
		if Core.TABLE[key][0] not in ["graphics", "display"] or key == "renderer" or Core.TABLE[key][3] is int: continue
		var kept: int = game.profile.settings[key]
		for value in Core.TABLE[key][3].size(): _choose(key, value)
		_choose(key, kept)
	t._check(graphics.quality == levels[0], "every graphics option can be cycled and put back")
	_choose("graphics", 2)


func _renderer() -> void:
	var before := Renderer.chosen()
	Renderer.choose(1)
	t._check(Renderer.chosen() == 1 and FileAccess.file_exists(Renderer.OVERRIDE), "the compatibility renderer can be chosen for the next start")
	Renderer.choose(0)
	t._check(Renderer.chosen() == 0, "and Forward+ again")
	Renderer.choose(before)


func _lamps() -> void:
	var lamps = graphics._lamps
	for place in [Vector2(3.5, 300), Vector2(1260, -320)]:
		game.player.teleport(place, 0.0)
		for i in 40:
			game.module("streamer").frame(DT)
			graphics.frame(DT)
			await t.process_frame
		var inside := Rect2(lamps._origin, Vector2.ONE * lamps.TEXELS * lamps.METRES).grow(-300.0)
		t._check(inside.has_point(place) and lamps._spots.size() / 12 > 20, "street lamps light the road at %s (%d)" % [place, lamps._spots.size() / 12])
		var brightest := 0
		for x in range(-20, 21, 2):
			for y in range(-20, 21, 2):
				var at := Vector2i(((place + Vector2(x, y)) - lamps._origin) / lamps.METRES)
				brightest = maxi(brightest, lamps._pixels[(at.y * lamps.TEXELS + at.x) * 2])
		t._check(brightest > 60, "and it reaches the asphalt (%d)" % brightest)


func _effects() -> void:
	var fx = game.effects
	game.start_mode("free")
	climate.set_weather(6)
	game.player.teleport(Vector2(3.5, 300), 0.0)
	game.player.sim.velocity = Vector2(0, -30)
	for i in 20:
		game._physics_process(DT)
		game._process(DT)
	t._check(fx._rain.emitting and fx._rain.visible and fx._spray.emitting, "rain falls and the wheels throw spray")
	game.player.teleport(Vector2(100, -1409), -PI / 2)
	for i in 30:
		game._physics_process(DT)
		game._process(DT)
	t._check(graphics._covered and not fx._rain.emitting, "no rain inside the tunnel")
	climate.apply({"time": 1, "weather": 0})
	t._check(climate.covered > 0.9 and climate.atmosphere.tonemap_exposure > climate._exposure * 1.5 and game.headlights.visible, "eyes adapt and the headlights come on")
	climate.set_weather(0)
	game.start_mode("free")
	game.player.teleport(Vector2(3.5, 300), 0.0)
	for i in 60:
		game._physics_process(DT)
		game._process(DT)
	var busy := 0
	for emitter: CPUParticles3D in fx._amounts: busy += int(emitter.visible)
	t._check(climate.covered == 0.0 and is_equal_approx(climate.atmosphere.tonemap_exposure, climate._exposure), "and return to normal outside")
	t._check(busy == 0 and not fx._flames[0].visible, "nothing is drawn when nothing flies")
	fx.cue("crash")
	t._check(fx._sparks.visible and fx._debris.visible, "a crash throws sparks and debris")
	await t.process_frame
