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
	_ambience()
	_places()
	game = await t.launch()
	if not game:
		return
	_routing()
	await _car_voice()
	_drive_mix()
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
	return {"peak": peak, "rms": sqrt(energy * stride / count), "seam": absf(data.decode_s16(0) - data.decode_s16(data.size() - 2 * channels)) / 32768.0}


## Share of the energy at a multiple of the loop's own frequency.
func tone(wav: AudioStreamWAV, cycles: int) -> float:
	var data := wav.data
	var count := data.size() / 2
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
	kinds["0 1.30"] = [0, 1.3]
	kinds["12 0.84"] = [12, 0.84]
	t._check(kinds.size() >= 6, "cars have %d different engines" % kinds.size())
	var levels := []
	var bad := ""
	for key: String in kinds:
		for band in 4:
			var m := measure(Synth.engine(kinds[key][0], kinds[key][1], band))
			levels.append(m.rms)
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


func _routing() -> void:
	var astray := ""
	for player in game.find_children("*", "AudioStreamPlayer", true, false):
		if not Buses.BUSES.has(player.bus): astray += "%s on %s  " % [player.get_path(), player.bus]
	t._check(astray.is_empty(), "every sound has a volume setting " + astray)
	var sound = game.effects._sound
	for kind: String in sound.CUES:
		var m := measure(sound._samples[kind])
		t._check(m.peak < 0.96 and m.rms > 0.01, "cue %s (peak %.2f)" % [kind, m.peak])


func _car_voice() -> void:
	var sound = game.effects._sound
	var first: AudioStream = sound._loops[1].stream
	game.profile.cars[2].owned = true
	game.profile.active = 2
	game.start_mode("free")
	for i in 900:
		if sound._task < 0: break
		await t.process_frame
	t._check(sound._loops[1].stream != first and sound._kit.begins_with("8 "), "the next car brings its own engine")
	game.profile.active = 0
	game.start_mode("free")
	for i in 900:
		if sound._task < 0: break
		await t.process_frame
	t._check(sound._loops[1].stream == first, "and the first car sounds as before")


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
	sound._turbo = 2
	for i in 60: sound.drive(1.0 / 60.0, 7000.0, 180.0, 1.0, 0.0, false, 0.0, false, 0.0)
	t._check(sound._whistle > 0.1, "a fitted turbo whistles under load")
	sound.drive(1.0 / 60.0, 7000.0, 180.0, 0.0, 0.0, false, 0.0, false, 0.0)
	for voice in sound._voices:
		if voice.stream == sound._samples.crackle: heard.append("crackle")
		if voice.stream == sound._samples.vent: heard.append("vent")
	t._check(heard.has("crackle") and heard.has("vent"), "lifting off vents the turbo and crackles")
	sound._cylinders = 0
	sound._turbo = 0
	for i in 120: sound.drive(1.0 / 60.0, 900.0, 0.0, 0.0, 0.0, false, 0.0, false, 0.0)
	t._check(sound._loops[0].volume_linear < 0.01, "an electric car is silent at rest")
	sound._cylinders = 4
	sound.stop_drive()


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
