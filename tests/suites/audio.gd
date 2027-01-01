extends RefCounted
## Synthesised sound: engine characters, ambience, cues, radio and mixing levels.

const Synth = preload("res://audio/synth.gd")
const Soundscape = preload("res://audio/soundscape.gd")
const Catalog = preload("res://vehicles/catalog.gd")
const Buses = preload("res://core/audio_buses.gd")

var game
var t


func run(harness) -> void:
	t = harness
	_engines()
	_characters()
	_ambience()
	_places()
	game = await t.launch()
	if not game:
		return
	_routing()
	_passing()
	await _car_voice()
	_pedals()
	_drive_mix()
	_surfaces()
	await _manners()
	_horns()
	_echo()
	await _radio()
	await _master()
	await t.close(game)


## Peak, loudness and the step across the loop point, relative to full scale.
func measure(wav: AudioStreamWAV) -> Dictionary:
	var data := wav.data
	var count := data.size() / 2
	var peak := 0.0
	var energy := 0.0
	var stride := maxi(1, count / 60000)
	if stride % 2 == 0: stride += 1
	for i in range(0, count, stride):
		var s := data.decode_s16(i * 2) / 32768.0
		peak = maxf(peak, absf(s))
		energy += s * s
	var channels := 2 if wav.stereo else 1
	# Exclude the duplicated first frame when measuring the actual wrap.
	var last := data.size() - channels * (4 if wav.loop_mode == AudioStreamWAV.LOOP_FORWARD else 2)
	return {"peak": peak, "rms": sqrt(energy * stride / count), "seam": absf(data.decode_s16(0) - data.decode_s16(last)) / 32768.0}


## Share of the energy at a multiple of the loop's own frequency.
func tone(wav: AudioStreamWAV, cycles: int) -> float:
	var data := wav.data
	var count := wav.loop_end
	var a := 0.0
	var b := 0.0
	for i in range(0, count, 2):
		var s := data.decode_s16(i * 2) / 32768.0
		a += s * cos(TAU * cycles * i / count)
		b += s * sin(TAU * cycles * i / count)
	return sqrt(a * a + b * b) * 4.0 / count


func _engines() -> void:
	var kinds := {}
	for spec in Catalog.all():
		kinds["%d %.2f" % [spec.cylinders, spec.voice_pitch]] = [spec.cylinders, spec.voice_pitch]
	# The private trial pack is optional, so exercise these voices in every build.
	kinds["4 0.86"] = [4, 0.86]
	kinds["12 1.10"] = [12, 1.10]
	kinds["16 0.78"] = [16, 0.78]
	t._check(kinds.size() >= 6, "cars have %d different engines" % kinds.size())
	var levels := []
	var bad := ""
	for key: String in kinds:
		for band in Synth.BANDS.size():
			var wav := Synth.engine(kinds[key][0], kinds[key][1], band)
			var m := measure(wav)
			levels.append(m.rms)
			if wav.loop_mode != AudioStreamWAV.LOOP_FORWARD or wav.loop_end != Synth.PERIOD or wav.data.size() != 2 * (Synth.PERIOD + 1) or wav.data.decode_s16(0) != wav.data.decode_s16(Synth.PERIOD * 2):
				bad += "%s/%d unsafe loop endpoint  " % [key, band]
			if m.peak > 0.95 or m.seam > 0.35: bad += "%s/%d peak %.2f seam %.2f  " % [key, band, m.peak, m.seam]
	t._check(bad.is_empty(), "engine loops close and never clip " + bad)
	t._check(levels.max() / levels.min() < 1.9, "engines are equally loud (%.2f to %.2f)" % [levels.min(), levels.max()])
	# A loop holds 20 crank turns at 3,750 rpm: firing order sets the main tone.
	var four := Synth.engine(4, 1.0, 1)
	var twelve := Synth.engine(12, 1.0, 1)
	t._check(tone(four, 40) > tone(four, 120) * 1.5 and tone(twelve, 120) > tone(twelve, 40) * 3.0, "cylinder count sets the note (%.2f %.2f %.2f %.2f)" % [tone(four, 40), tone(twelve, 40), tone(twelve, 120), tone(four, 120)])
	var burble := Synth.engine(8, 0.7, 1)
	var flat := Synth.engine(8, 1.0, 1)
	t._check(tone(burble, 10) + tone(burble, 20) + tone(burble, 30) > 1.4 * (tone(flat, 10) + tone(flat, 20) + tone(flat, 30)), "a big V8 burbles below its firing order")
	var boxer := Synth.engine(4, 0.86, 1)
	t._check(tone(boxer, 20) > 2.0 * tone(four, 20), "the boxer has a stronger once-per-turn beat than the inline four")
	# At 7,500 rpm the loop holds 40 turns. Listen for the W16's collectors
	# at order two and the V12's upper harmonics at orders twelve and eighteen.
	var w16 := Synth.engine(16, 0.78, 2)
	var v12 := Synth.engine(12, 1.10, 2)
	t._check(tone(w16, 80) > 0.15 and tone(w16, 80) > 3.0 * tone(v12, 80), "the W16 keeps its bass at high revs")
	var upper := tone(v12, 480) + tone(v12, 720)
	t._check(upper > 0.18, "the V12 has a bright top end (firing %.3f, second %.3f, third %.3f)" % [tone(v12, 240), tone(v12, 480), tone(v12, 720)])
	var motor := Synth.engine(0, 1.3, 3)
	t._check(tone(motor, 360) > 0.2 and tone(motor, 60) < 0.01, "the loaded EV adds an inverter tone")


## The spectrum of a voice in 21 third-octaves from 63 to 6,350 Hz, in decibels. Narrow
## enough to see the firing order as well as the colour of the pipes.
func colour(wav: AudioStreamWAV) -> Array:
	var samples := PackedFloat32Array()
	for i in wav.loop_end: samples.append(wav.data.decode_s16(i * 2) / 32768.0)
	var out := []
	for k in 21:
		var ring := PackedFloat32Array()
		ring.resize(samples.size())
		Synth._ring(samples, ring, 63.0 * pow(2.0, k / 3.0), 1.0, 4.3)
		var energy := 0.0
		for s in ring: energy += s * s
		out.append(10.0 * log(energy / ring.size() + 1e-6) / log(10.0))
	return out


## Nobody has to listen for this: two cars of the catalog never share a sound, not even
## with the same number of cylinders.
func _characters() -> void:
	for band in [1, 2]:
		var voices := {}
		for spec in Catalog.all():
			voices[spec.id] = colour(Synth.engine(spec.cylinders, spec.voice_pitch, band))
		var closest := 1000.0
		var pair := ""
		var names := voices.keys()
		for i in names.size():
			for j in i:
				var sum := 0.0
				for k in 21: sum += pow(voices[names[i]][k] - voices[names[j]][k], 2.0)
				var apart := sqrt(sum / 21.0)
				if apart < closest:
					closest = apart
					pair = "%s and %s" % [names[i], names[j]]
		t._check(closest > 3.0, "every engine sounds different in band %d: %s are closest, %.1f dB apart" % [band, pair, closest])


func _ambience() -> void:
	for kind: String in Soundscape.LAYERS:
		var m := measure(Synth.ambience(kind, 2.0))
		t._check(m.peak < 0.96 and m.rms > 0.015 and m.seam < 0.2, "%s ambience (peak %.2f, level %.2f)" % [kind, m.peak, m.rms])
	for near in [true, false]:
		var m := measure(Synth.thunder(near))
		t._check(m.peak < 0.96 and m.rms > 0.03 and m.seam < 0.02, "thunder ends quietly (peak %.2f, level %.2f, end %.2f)" % [m.peak, m.rms, m.seam])


func _places() -> void:
	var beach := Soundscape.levels("Sunset Bay", 0.0, 10.0, 0.0, 0.0, 0.0)
	var center := Soundscape.levels("Port Azure", 0.0, 500.0, 0.0, 0.0, 0.0)
	var ridge := Soundscape.levels("Azure Ridge", 40.0, 500.0, 1.0, 0.0, 0.0)
	t._check(beach.sea > 0.8 and center.sea == 0.0, "the sea is heard at the coast only")
	t._check(center.city > beach.city and ridge.city == 0.0, "the city hums downtown")
	t._check(ridge.wind > center.wind * 3.0 and ridge.night > 0.8 and center.night == 0.0, "the ridge has wind, and crickets at night")
	t._check(Soundscape.levels("Azure Ridge", 40.0, 500.0, 1.0, 1.0, 0.0).night == 0.0, "crickets stop in the rain")


class Passer:
	var pos: Vector2
	var velocity: Vector2
	var speed := 15.0
	var height := 0.0
	var extra := 0.0


	func _init(at: Vector2, going: Vector2) -> void:
		pos = at
		velocity = going


## One voice for the nearest car in traffic, higher in pitch as it comes than as it goes.
func _passing() -> void:
	var passing = game.traffic.passing
	var me := Passer.new(Vector2.ZERO, Vector2.ZERO)
	var near := Passer.new(Vector2(12, 0), Vector2(-15, 0))
	var other := Passer.new(Vector2(30, 0), Vector2(0, 15))
	passing.follow([], me, 1.0)
	t._check(not passing._voice.playing, "no traffic, no sound")
	for i in 3: passing.follow([other, near], me, 0.5)
	var coming: float = passing._voice.pitch_scale
	t._check(passing._who == near and passing._voice.playing, "the nearest car is heard")
	near.velocity = Vector2(15, 0)
	passing.follow([other, near], me, 0.1)
	t._check(passing._voice.pitch_scale < coming, "and falls in pitch as it drives away")
	near.pos = Vector2(34, 0)
	passing.follow([other, near], me, 0.1)
	t._check(passing._who == near, "and keeps the voice until another is clearly nearer")
	near.pos = Vector2.INF
	for i in 3: passing.follow([other, near], me, 0.5)
	t._check(passing._who == other, "the voice moves on when its car is gone")
	passing.follow([], me, 1.0)
	t._check(not passing._voice.playing and measure(passing._voice.stream).seam < 0.2, "and stops without a click in its loop")


func _routing() -> void:
	var astray := ""
	for player in game.find_children("*", "AudioStreamPlayer", true, false):
		if not Buses.BUSES.has(player.bus): astray += "%s on %s  " % [player.get_path(), player.bus]
	t._check(astray.is_empty(), "every sound has a volume setting " + astray)
	var sound = game.effects._sound
	for kind: String in sound.CUES:
		var m := measure(sound._samples[kind])
		t._check(m.peak < 0.96 and m.rms > 0.01, "cue %s (peak %.2f)" % [kind, m.peak])


func _wait_for_kit() -> void:
	for i in 900:
		if game.effects._sound._task < 0: return
		await t.process_frame
	t._check(false, "engine worker completed")


func _car_voice() -> void:
	var sound = game.effects._sound
	var first: AudioStream = sound._loops[1].stream
	game.profile.cars[2].owned = true
	game.profile.active = 2
	game.start_mode("free")
	await _wait_for_kit()
	t._check(sound._loops[1].stream != first and sound._kit.begins_with("8 "), "the next car brings its own engine")
	var eight: AudioStream = sound._loops[1].stream
	var sixteen := Catalog.make({"cylinders": 16, "voice_pitch": 0.78, "redline": 6800.0})
	sound.set_car(sixteen)
	sound.drive(0.02, 5500.0, 120.0, 1.0, 0.0, false, 0.0, false)
	t._check(not sound._running and not sound._loops[1].playing, "a missing kit never plays the last car's samples")
	sound.set_car(Catalog.spec(2))
	await _wait_for_kit()
	t._check(sound._loops[1].stream == eight, "a late worker cannot replace a reselected cached voice")
	sound.set_car(sixteen)
	for i in 60: sound.drive(1.0 / 60.0, 5500.0, 120.0, 1.0, 0.0, false, 0.0, false)
	t._check(sound._loops[5].playing and sound._whistle > 0.15, "the stock W16 spools without any upgrades or nitrous")
	sound.set_car(Catalog.spec(11), {"turbo": 3})
	await _wait_for_kit()
	var before: int = sound._voice_index
	for i in 60: sound.drive(1.0 / 60.0, 6500.0, 120.0, 1.0, 0.0, true, 0.0, i == 30)
	for i in 60: sound.drive(1.0 / 60.0, 0.0, 0.0, 0.0, 0.0, false, 0.0, false)
	t._check(sound._loops[0].volume_linear < 0.01 and sound._whistle == 0.0 and before == sound._voice_index, "EV stops silently without shifts, turbo or exhaust pops")
	game.profile.active = 0
	game.start_mode("free")
	await _wait_for_kit()
	t._check(sound._loops[1].stream == first, "and the first car sounds as before")


func _pedals() -> void:
	var sound = game.effects._sound
	var sim = game.player.sim
	var saved: Dictionary = sim.snapshot()
	sim.gear = 2
	sim.rpm = 6500.0
	sim.gas_input = 1.0
	for i in 20: game.effects.step(1.0 / 60.0, 0.0, 1.0)
	var loud: float = sound._loops[8].volume_linear
	sim.gear = 3
	game.effects.step(1.0 / 60.0, 0.0, 1.0)
	t._check(loud > 0.35 and sound._loops[8].volume_linear < 0.01, "the pedal opens the intake even at fixed speed, and an upshift cuts it")
	for i in 20: game.effects.step(1.0 / 60.0, 0.0, 1.0)
	t._check(sound._loops[8].volume_linear > 0.95 * loud, "thrust returns after clutch engagement")
	var next: int = sound._voice_index
	for i in 30:
		sim.gas_input *= exp(-14.0 / 60.0)
		game.effects.step(1.0 / 60.0, 0.0, 1.0)
	t._check(sound._voice_index == (next + 1) % sound._voices.size() and sound._voices[next].stream == sound._samples.crackle, "a gradual lift pops once without venting a naturally aspirated engine")
	sim.gear = 2
	game.effects.step(1.0 / 60.0, 0.0, 1.0)
	t._check(sound._loops[8].volume_linear > 0.2, "a downshift blips the throttle")
	sim.restore(saved)
	sound.stop_drive()


func _drive_mix() -> void:
	var sound = game.effects._sound
	var worst := 0.0
	for rpm: float in [900.0, 3000.0, 6000.0, 9000.0]:
		for i in 60: sound.drive(1.0 / 60.0, rpm, 240.0, 1.0, 1.0, true, 1.0, false, 0.0)
		var engine := 0.0
		for i in [0, 1, 2, 5, 8]: engine += pow(sound._loops[i].volume_linear * 0.27, 2.0)
		worst = maxf(worst, sqrt(engine))
	t._check(worst > 0.08 and worst < 0.4, "engine loudness stays in range (%.2f)" % worst)
	var heard: Array = []
	sound.set_car(Catalog.spec(0), {"turbo": 2})
	for i in 60: sound.drive(1.0 / 60.0, 7000.0, 180.0, 1.0, 0.0, false, 0.0, false, 0.0)
	t._check(sound._whistle > 0.1, "a fitted turbo whistles under load")
	sound.drive(1.0 / 60.0, 7000.0, 180.0, 0.0, 0.0, false, 0.0, false, 0.0)
	for voice in sound._voices:
		if voice.stream == sound._samples.crackle: heard.append("crackle")
		if voice.stream == sound._samples.vent: heard.append("vent")
	t._check(heard.has("crackle") and heard.has("vent"), "lifting off vents the turbo and crackles")
	sound.stop_drive()


func _surfaces() -> void:
	var sound = game.effects._sound
	var level := func(index: int) -> float: return 0.0 if sound._loops[index].stream_paused else sound._loops[index].volume_linear
	var at := func(rough: float, wet: float, rain: float, slip: float) -> Array:
		sound.rough = rough
		sound.rain = rain
		for i in 30: sound.drive(1.0 / 60.0, 3500.0, 100.0, 0.5, slip, false, wet, false)
		return [level.call(4), level.call(6), level.call(9), level.call(10), level.call(12)]
	var dry: Array = at.call(0.0, 0.0, 0.0, 0.8)
	var wet: Array = at.call(0.0, 1.0, 0.0, 0.8)
	var storm: Array = at.call(0.0, 1.0, 1.0, 0.8)
	var track: Array = at.call(0.7, 0.0, 0.0, 0.8)
	sound.rough = 0.0
	sound.rain = 0.0
	t._check(dry[0] > 0.2 and dry[2] > 0.02 and dry[1] + dry[3] + dry[4] == 0.0, "dry asphalt rolls and squeals, and silent layers rest")
	t._check(wet[0] < dry[0] * 0.6 and wet[4] > 0.2 and wet[1] == 0.0 and storm[1] > 0.1, "a wet road hisses and only falling rain drums on the car")
	t._check(track[3] > 0.2 and track[0] < dry[0] * 0.5 and track[2] < dry[2], "loose ground crunches and does not squeal")
	# Lifting off swaps the pull for the overrun loop.
	for i in 40: sound.drive(1.0 / 60.0, 5500.0, 140.0, 1.0, 0.0, false, 0.0, false)
	var pull: float = sound._loops[2].volume_linear + sound._loops[1].volume_linear
	var burble: float = sound._loops[11].volume_linear
	for i in 40: sound.drive(1.0 / 60.0, 5500.0, 140.0, 0.0, 0.0, false, 0.0, false)
	t._check(burble < 0.01 and sound._loops[11].volume_linear > 0.2 and sound._loops[2].volume_linear + sound._loops[1].volume_linear < 0.35 * pull, "a closed throttle brings the overrun sound")
	sound.stop_drive()
	for p: Array in [[Vector2(-506, 0), 1.0], [Vector2(1500, 2700), 30.0], [Vector2(-1075, 2300), 1.0]]:
		t._check(Soundscape._coast(p[0]) < p[1], "the shore is near at %s" % p[0])
	t._check(Soundscape._coast(Vector2(1790, -1900)) > 900.0, "and far from the summit")
	var hills := Soundscape.levels("Mount Corvus", 20.0, 900.0, 0.0, 0.0, 0.0, 7)
	var fields := Soundscape.levels("Greenfield Vale", 5.0, 900.0, 0.0, 0.0, 0.0, 6)
	var quay := Soundscape.levels("Harbour Works", 0.0, 20.0, 0.0, 0.0, 0.0, 1, 0.8)
	t._check(hills.hills > 0.6 and fields.hills == 0.0 and hills.city == 0.0 and fields.city < 0.1, "mountains, fields and towns have their own beds")
	t._check(quay.rain > 0.8 and quay.gulls < 0.3 and quay.sea > 0.8 and hills.rain == 0.0, "rain falls on the harbour and the gulls hide")


## The engine steps back for voices and crashes, and softens behind glass.
func _manners() -> void:
	var sound = game.effects._sound
	var scape = game.module("soundscape")
	for i in 60: sound.drive(1.0 / 60.0, 5500.0, 140.0, 1.0, 0.0, false, 0.0, false)
	var loud: float = sound._loops[8].volume_linear
	sound.talking = true
	for i in 20: sound.drive(1.0 / 60.0, 5500.0, 140.0, 1.0, 0.0, false, 0.0, false)
	t._check(sound._loops[8].volume_linear < 0.7 * loud, "the engine makes room for a voice")
	sound.talking = false
	for i in 60: sound.drive(1.0 / 60.0, 5500.0, 140.0, 1.0, 0.0, false, 0.0, false)
	t._check(is_equal_approx(sound._loops[8].volume_linear, loud), "and comes back after it")
	sound.cue("crash", 1.0)
	for i in 6: sound.drive(1.0 / 60.0, 5500.0, 140.0, 1.0, 0.0, false, 0.0, false)
	t._check(sound._loops[8].volume_linear < 0.8 * loud, "a crash covers the engine for a moment")
	sound.stop_drive()
	var bus := AudioServer.get_bus_index("Engine")
	var view: int = game.camera.last_view
	game.game_state = "drive"
	game.camera.last_view = 1
	for i in 30: scape.frame(0.05)
	t._check(AudioServer.is_bus_effect_enabled(bus, 1) and AudioServer.get_bus_effect(bus, 1) is AudioEffectLowPassFilter and not AudioServer.is_bus_effect_enabled(bus, 0), "the cockpit muffles the engine without an echo")
	game.camera.last_view = view
	for i in 30: scape.frame(0.05)
	t._check(not AudioServer.is_bus_effect_enabled(bus, 1), "and the filter is off outside")
	await t.process_frame


func _radio() -> void:
	var radio = game.module("radio")
	radio.forced = true
	radio.tune(-1)
	radio.tune(3)
	for i in 6000:
		if radio._player.playing: break
		radio.frame(0.0)
		await t.create_timer(0.01).timeout
	t._check(radio._player.playing and radio.now_playing().begins_with("Late Glass"), "a station starts by itself (%s)" % radio.now_playing())
	game.back_to_menu()
	game.start_mode("free")
	for i in 200: radio.frame(0.05)
	var loud: float = radio._player.volume_linear
	game.module("career").speak("nova", "Keep it tidy.", 4.0)
	for i in 40: radio.frame(0.05)
	t._check(radio._player.volume_linear < loud * 0.5, "music ducks under speech")
	game.pause_drive()
	for i in 40: radio.frame(0.05)
	t._check(radio._player.volume_linear < 0.3, "and drops while paused")
	game.command("resume")
	var station: int = game.profile.settings.radio
	game.change_setting("radio", 4 - station)
	t._check(radio._station == 3 and radio._player.playing, "coming back to a station continues its song")
	t._check(radio.action("radio") and radio._station == -1 and not radio._player.playing, "the radio key steps through stations to off")
	radio.action("radio")
	t._check(radio._station == 0, "and back to the first")
	for i in 20:
		radio.tune(i % 4)
		radio.frame(0.01)
	t._check(radio._songs.size() <= radio.KEEP, "changing stations quickly keeps memory bounded")
	radio.tune(-1)
	radio.forced = false


## Record the real mix at its loudest and look at the peaks.
func _master() -> void:
	var capture := AudioEffectCapture.new()
	capture.buffer_length = 2.0
	AudioServer.add_bus_effect(0, capture)
	game.change_setting("sound", 10 - game.profile.settings.sound)
	var sound = game.effects._sound
	var peak := 0.0
	var heard := 0
	for i in 50:
		sound.drive(1.0 / 30.0, 6500.0, 230.0, 1.0, 1.0, true, 1.0, false, 1.0)
		if i % 6 == 0: sound.cue("crash", 1.0)
		await t.create_timer(0.02).timeout
		for frame: Vector2 in capture.get_buffer(capture.get_frames_available()):
			peak = maxf(peak, maxf(absf(frame.x), absf(frame.y)))
			heard += 1
	AudioServer.remove_bus_effect(0, AudioServer.get_bus_effect_count(0) - 1)
	t._check(heard > 1000 and peak > 0.05 and peak <= 0.92, "the limiter holds the loudest mix at %.2f (%d frames)" % [peak, heard])
	sound.stop_drive()


func _horns() -> void:
	game.start_mode("free")
	var horns = game.module("horns")
	var car = game.traffic.civilians()[0]
	car.heading = Vector2(0, -1)
	game.player.teleport(Vector2(0, 200), 0.0)
	car.pos = Vector2(0, 209)
	car.speed = 0.0
	car.braking = true
	horns.reset_drive()
	for i in 60: horns.drive_step(1.0 / 60.0)
	t._check(horns.honks == 0, "a driver waits a moment behind you")
	for i in 60 * 4: horns.drive_step(1.0 / 60.0)
	t._check(horns.honks == 1, "then uses the horn once")
	for i in 60 * 12: horns.drive_step(1.0 / 60.0)
	t._check(horns.honks in [2, 3], "and does not keep it pressed (%d)" % horns.honks)
	car.pos = Vector2(5, 209)
	for i in 60 * 10: horns.drive_step(1.0 / 60.0)
	var before: int = horns.honks
	for i in 60 * 10: horns.drive_step(1.0 / 60.0)
	t._check(horns.honks == before, "nobody honks from the next lane")


func _echo() -> void:
	var roads = game.roads
	var inside := -1
	for id in roads._legacy + roads.net.decks.size():
		if roads.in_tunnel(id): inside = id
	var scape = game.module("soundscape")
	var bus := AudioServer.get_bus_index("Engine")
	game.player.sim.segment = inside
	game.game_state = "drive"
	for i in 30: scape.frame(0.05)
	t._check(inside >= 0 and AudioServer.is_bus_effect_enabled(bus, 0), "the engine echoes in a tunnel")
	game.start_mode("free")
	for i in 30: scape.frame(0.05)
	t._check(not AudioServer.is_bus_effect_enabled(bus, 0), "and not outside")
