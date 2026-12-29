extends Node3D
## What the police sound like: short dispatch lines as subtitles, and one
## synthesised siren per unit type that fades with distance. Only the nearest
## few units are audible, so the mix stays clear at any heat.

const RATE := 16000
const VOICES := 3
const QUIET := 5.5 # seconds between two radio lines
## name: [seconds, volume in dB]
const SOUNDS := {"wail": [2.0, -5.0], "yelp": [0.5, -6.0], "horn": [1.0, -4.0], "chirp": [0.5, -8.0], "rotor": [0.5, -2.0]}
const LINES := {
	"start": ["Dispatch, {offence} at {place}. Pull the car over.", "All units, {offence} reported near {place}."],
	"ask": ["Pull over at the kerb and stop."],
	"fleeing": ["Driver is not stopping, heading {way}.", "Driver is running. In pursuit, {way}bound."],
	"heat2": ["Dispatch, send another car to {place}."],
	"heat3": ["Fast units responding. Set up a roadblock at {place}."],
	"heat4": ["Heavy units authorised. Spikes are going down."],
	"heat5": ["All units, all units. Air support is on the way."],
	"lost": ["Lost visual. Last seen {way}bound in {place}.", "No contact. Start a search around {place}."],
	"found": ["Visual again, {place}, {way}bound.", "There! {place}, moving {way}."],
	"block": ["Roadblock in place, {way} of the suspect."],
	"spikes": ["Spike strip in position. Keep clear of the marked lane."],
	"block_passed": ["Suspect is through the roadblock."],
	"spiked": ["Tyres hit. Suspect is slowing down."],
	"air": ["Air unit overhead, following with the light."],
	"wrecked": ["Unit down, {place}. We are out of the pursuit."],
	"rammed": ["We have been rammed!"],
}

var _voices: Array[AudioStreamPlayer3D] = []
var _names: Array[String] = []
var _samples := {}
var _squelch: AudioStreamPlayer
var _quiet := 0.0
var _random := RandomNumberGenerator.new()
var _running := false


func setup() -> void:
	_random.seed = 6007
	for key: String in SOUNDS:
		_samples[key] = _synth(key, SOUNDS[key][0])
	for i in VOICES + 1:
		var voice := AudioStreamPlayer3D.new()
		voice.bus = "Effects"
		voice.unit_size = 13.0
		voice.max_distance = 240.0
		voice.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		voice.attenuation_filter_cutoff_hz = 6000.0
		add_child(voice)
		_voices.append(voice)
		_names.append("")
	_squelch = AudioStreamPlayer.new()
	_squelch.bus = "Voice"
	_squelch.volume_db = -11.0
	_squelch.stream = _synth("squelch", 0.16)
	add_child(_squelch)


## A dispatch line, or "" while the channel is busy. Important lines may cut in.
func line(kind: String, facts: Dictionary, urgent: bool = false) -> String:
	if not LINES.has(kind) or (_quiet > 0.0 and not urgent):
		return ""
	_quiet = QUIET
	var options: Array = LINES[kind]
	_squelch.play()
	return str(options[_random.randi_range(0, options.size() - 1)]).format(facts)


func tick(dt: float) -> void:
	_quiet = maxf(0.0, _quiet - dt)


## Give the nearest units a voice. sources: units with lights, helicopter last or null.
func mix(units: Array, helicopter, height: float, eye: Vector2) -> void:
	_running = true
	var chosen: Array = []
	for unit in units:
		if not unit.lights or unit.job >= 5: # parked, leaving or wrecked cars are silent
			continue
		var d: float = unit.pos.distance_squared_to(eye)
		if d > 230.0 * 230.0:
			continue
		var at := chosen.size()
		while at > 0 and chosen[at - 1].pos.distance_squared_to(eye) > d:
			at -= 1
		if at < VOICES:
			chosen.insert(at, unit)
			if chosen.size() > VOICES:
				chosen.pop_back()
	for i in VOICES:
		if i < chosen.size():
			_play(i, chosen[i].data.siren, Vector3(chosen[i].pos.x, height + 1.0, chosen[i].pos.y), 1.0 + 0.021 * (chosen[i].number % 4 - 1))
		else:
			_silence(i)
	if helicopter != null:
		_play(VOICES, "rotor", helicopter.position, 1.0)
	else:
		_silence(VOICES)


func _play(index: int, sound: String, at: Vector3, pitch: float) -> void:
	var voice := _voices[index]
	voice.position = at
	if _names[index] == sound:
		return
	_names[index] = sound
	voice.stream = _samples[sound]
	voice.volume_db = SOUNDS[sound][1]
	voice.pitch_scale = pitch
	voice.play()


func _silence(index: int) -> void:
	if not _names[index].is_empty():
		_names[index] = ""
		_voices[index].stop()


func stop() -> void:
	if not _running:
		return
	_running = false
	for i in _voices.size():
		_silence(i)
	_squelch.stop()


## Every loop holds whole cycles of its slowest component, so it closes without a click.
func _synth(kind: String, seconds: float) -> AudioStreamWAV:
	var count := int(RATE * seconds)
	var data := PackedByteArray()
	data.resize(count * 2)
	var low := 0.0
	for i in count:
		var t := float(i) / count
		var turn := TAU * t
		var s := 0.0
		match kind:
			"wail": # slow rise and fall, 640 to 1240 Hz
				var phase := 1880.0 * turn - 600.0 * sin(turn)
				s = 0.42 * sin(phase) + 0.15 * sin(phase * 2.0) + 0.07 * sin(phase * 3.0)
			"yelp": # twice a second, harder edge
				var phase := 520.0 * turn - 190.0 * sin(turn)
				s = clampf(1.7 * sin(phase), -0.6, 0.6) * 0.72 + 0.10 * sin(phase * 2.0)
			"horn": # two low tones, like a lorry in a hurry
				var second := t >= 0.5
				var f := 330.0 if not second else 246.0
				var u := t if not second else t - 0.5
				var edge := smoothstep(0.0, 0.02, u) * (1.0 - smoothstep(0.47, 0.5, u))
				s = (0.34 * sin(TAU * f * u) + 0.24 * sin(TAU * f * 2.0 * u) + 0.17 * sin(TAU * f * 3.0 * u) + 0.10 * sin(TAU * f * 5.0 * u)) * edge
			"chirp": # rapid falling sweeps, six in half a second
				var sweep := fposmod(t * 6.0, 1.0)
				var phase := TAU * (1500.0 * sweep - 420.0 * sweep * sweep) * seconds / 6.0
				s = 0.5 * sin(phase) * smoothstep(0.0, 0.06, sweep) * (1.0 - smoothstep(0.86, 1.0, sweep))
			"rotor": # six blade slaps over turbine hiss
				var slap := fposmod(t * 6.0, 1.0)
				low = lerpf(low, _random.randf_range(-1.0, 1.0), 0.16)
				s = exp(-slap * 9.0) * sin(TAU * 62.0 * slap / 6.0 * seconds) * smoothstep(0.0, 0.03, slap) * 0.95 + low * 0.16 * (1.0 - smoothstep(0.97, 1.0, t)) * smoothstep(0.0, 0.03, t)
			"squelch": # radio key-up
				s = _random.randf_range(-0.6, 0.6) * (1.0 - t) * smoothstep(0.0, 0.05, t)
		data.encode_s16(i * 2, int(30000.0 * clampf(s, -1.0, 1.0)))
	var sound := AudioStreamWAV.new()
	sound.format = AudioStreamWAV.FORMAT_16_BITS
	sound.mix_rate = RATE
	sound.data = data
	if kind != "squelch":
		sound.loop_end = count
		sound.loop_mode = AudioStreamWAV.LOOP_FORWARD
	return sound
