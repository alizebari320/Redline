extends Node
## All samples are created once. AudioServer handles looping, resampling and mixing.

const RATE := 24000
const PERIOD := 7680 # 0.32 s; an even number of crank turns closes a four-stroke cycle.
const BASE_RPM := [1500.0, 3750.0, 7500.0]
const CUES := {
	"select": 0.088, "tick": 0.054, "go": 0.26, "cash": 0.32,
	"win": 0.66, "lose": 0.48, "crash": 0.56, "shift": 0.17, "vent": 0.26,
}

var _loops: Array[AudioStreamPlayer] = []
var _voices: Array[AudioStreamPlayer] = []
var _samples: Dictionary = {}
var _voice_index := 0
var _rng := RandomNumberGenerator.new()
var _master := 0.8
var _revs := 900.0
var _load := 0.0
var _cut := 0.0
var _spool := 0.0
var _slip := 0.0
var _running := false


func setup() -> void:
	_rng.seed = 4181
	for band in 3:
		_add_loop(_engine(band), "Engine")
	for layer in ["wind", "rubber", "turbo", "rain", "siren"]:
		_add_loop(_texture(layer), {"turbo": "Engine", "rubber": "Effects"}.get(layer, "Ambient"))
	for kind in CUES:
		_samples[kind] = _transient(kind, CUES[kind])
	for i in 6:
		var voice := AudioStreamPlayer.new()
		add_child(voice)
		_voices.append(voice)


func _add_loop(sample: AudioStreamWAV, bus: String) -> void:
	var player := AudioStreamPlayer.new()
	player.bus = bus
	player.stream = sample
	player.volume_db = -80.0
	add_child(player)
	_loops.append(player)


func set_volume(value: float) -> void:
	if value == _master:
		return
	_master = clampf(value, 0.0, 1.0)
	if is_zero_approx(_master):
		stop_drive()
		for voice in _voices:
			voice.stop()


func stop_drive() -> void:
	if not _running:
		return
	_running = false
	for layer in _loops:
		layer.stop()
	for voice in _voices:
		if voice.stream == _samples.shift or voice.stream == _samples.vent:
			voice.stop()


func cue(kind: String, gain: float = 1.0) -> void:
	if _master <= 0.0 or not _samples.has(kind):
		return
	var voice := _voices[_voice_index]
	_voice_index = (_voice_index + 1) % _voices.size()
	voice.stream = _samples[kind]
	voice.bus = {"crash": "Effects", "shift": "Engine", "vent": "Engine"}.get(kind, "UI")
	voice.volume_linear = _master * gain
	voice.pitch_scale = _rng.randf_range(0.94, 1.06) if kind in ["crash", "shift", "select"] else 1.0
	voice.play()


func _mix(index: int, gain: float, pitch: float) -> void:
	var layer := _loops[index]
	layer.pitch_scale = clampf(pitch, 0.5, 2.0)
	layer.volume_linear = _master * maxf(0.0001, gain)


func drive(dt: float, rpm: float, kph: float, load_hint: float, slip: float,
		boost: bool, wet: float, shifted: bool, patrol: float = 0.0) -> void:
	if _master <= 0.0:
		return
	if not _running:
		_revs = rpm
		_load = load_hint
		_cut = 0.0
		_spool = 0.0
		_slip = slip
	elif shifted:
		_cut = 1.0
		cue("shift", 0.52)
	elif (_spool > 0.78 and not boost) or (_load > 0.84 and load_hint < 0.12 and rpm > 4200.0):
		cue("vent", 0.18 + _spool * 0.32)
		_spool = minf(0.7, _spool)
		_load = 0.75
	_cut = move_toward(_cut, 0.0, dt * 6.5)
	_revs = lerpf(_revs, rpm, 1.0 - exp(-dt * (30.0 if _cut > 0.0 else 17.0)))
	_load = lerpf(_load, load_hint, 1.0 - exp(-dt * 10.0))
	_spool = move_toward(_spool, 1.0 if boost else 0.0, dt * 5.5)
	_slip = move_toward(_slip, slip, dt * 6.0)
	var rev := _revs * (1.0 - _cut * 0.075)
	var mid := smoothstep(1910.0, 2830.0, rev)
	var high := smoothstep(4320.0, 6360.0, rev)
	var running := smoothstep(900.0, 3750.0, rev)
	var speed := clampf(kph / 245.0, 0.0, 1.0)
	var power := (0.28 + 0.09 * running + 0.29 * _load) * (1.0 - _cut * 0.57)
	# Equal-power crossfades keep the exhaust present between RPM bands.
	_mix(0, power * sqrt(1.0 - mid), rev / BASE_RPM[0])
	_mix(1, power * sqrt(mid - high), rev / BASE_RPM[1])
	_mix(2, power * sqrt(high), rev / BASE_RPM[2])
	_mix(3, speed * (0.25 + 0.17 * (1.0 - _load)), 0.62 + 0.78 * speed)
	_mix(4, _slip * (0.47 - 0.12 * wet), 0.77 + 0.26 * speed + 0.12 * _slip)
	_mix(5, _spool * 0.46, 0.78 + _spool * 0.28 + speed * 0.36)
	_mix(6, wet * (0.13 + 0.18 * speed), 0.84 + 0.42 * speed)
	_mix(7, patrol * 0.22, 1.0)
	if not _running:
		for layer in _loops:
			layer.play()
		_running = true


func _wav(data: PackedByteArray, loop: bool = false) -> AudioStreamWAV:
	var sound := AudioStreamWAV.new()
	sound.format = AudioStreamWAV.FORMAT_16_BITS
	sound.mix_rate = RATE
	sound.data = data
	if loop:
		sound.loop_end = data.size() >> 1
		sound.loop_mode = AudioStreamWAV.LOOP_FORWARD
	return sound


func _engine(band: int) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(PERIOD * 2)
	var turns: float = BASE_RPM[band] * PERIOD / (RATE * 60.0)
	var grit := 0.0
	for i in PERIOD:
		var phase := TAU * i / PERIOD
		var crank := turns * phase + (0.085 - 0.026 * band) * sin(phase * 3.0)
		# Two pulses per revolution, with slightly unequal firing and an intake rasp.
		var fire := 2.0 * crank + 0.15 * sin(crank * 0.5) + 0.09 * sin(phase)
		var body := 0.16 * sin(crank) + 0.34 * sin(fire) + 0.15 * sin(fire * 2.0 + 0.6)
		var edge := 0.11 * sin(fire * 3.0) + 0.08 * sin(fire * 5.0 + 1.2) + 0.04 * sin(fire * 9.0)
		grit = lerpf(grit, _rng.randf_range(-1.0, 1.0), 0.24)
		var exhaust := (body + edge * (0.63 + 0.28 * band)) * (0.91 + 0.09 * cos(crank * 0.5))
		exhaust += grit * (0.15 + 0.095 * band) * (1.0 + sin(fire))
		data.encode_s16(2 * i, int(30000.0 * clampf(exhaust, -1.0, 1.0)))
	return _wav(data, true)


func _texture(kind: String) -> AudioStreamWAV:
	var data := PackedByteArray()
	var length := RATE * 2 if kind == "siren" else RATE >> 1
	data.resize(length * 2)
	var low := 0.0
	var mid := 0.0
	for i in length:
		var noise := _rng.randf_range(-1.0, 1.0)
		low = lerpf(low, noise, 0.055)
		mid = lerpf(mid, noise, 0.38)
		var phase := TAU * i / length
		var sample := 0.0
		match kind:
			"wind":
				sample = low * 1.55 + mid * 0.25
			"rubber":
				var squeal := 437.0 * phase + 1.8 * sin(phase * 7.0) + 1.1 * sin(29.0 * phase)
				sample = 0.22 * sin(squeal) + 0.13 * sin(613.0 * phase + 1.2 * sin(31.0 * phase))
				sample += 0.51 * (mid - low) + 0.08 * sin(2.0 * squeal)
			"turbo":
				sample = 0.65 * mid + 0.57 * low + 0.105 * sin(573.0 * phase + 0.35 * sin(phase * 9.0))
			"rain":
				sample = 0.34 * (noise - low) + 0.21 * mid
			"siren":
				# A seamless two-second wail sweeping between 560 and 1,160 Hz.
				var wail := 1720.0 * phase - 600.0 * sin(phase)
				sample = 0.48 * sin(wail) + 0.09 * sin(2.0 * wail)
		data.encode_s16(i * 2, int(31000.0 * clampf(sample, -1.0, 1.0)))
	return _wav(data, true)


func _transient(kind: String, duration: float) -> AudioStreamWAV:
	var data := PackedByteArray()
	var length := int(duration * RATE)
	data.resize(length * 2)
	var filtered := 0.0
	for i in length:
		var t := float(i) / RATE
		var u := t / duration
		var noise := _rng.randf_range(-1.0, 1.0)
		filtered = lerpf(filtered, noise, 0.19)
		var sample := 0.0
		match kind:
			"tick", "select":
				var hz := 1210.0 if kind == "tick" else 740.0
				sample = (0.37 * sin(TAU * t * (hz + 190.0 * u)) + 0.25 * noise) * exp(-6.0 * u)
			"go":
				sample = (0.25 * sin(TAU * t * 655.0) + 0.1 * sin(TAU * t * 1310.0)) * (1.0 - u)
			"cash":
				sample = (0.3 * sin(1541.0 * TAU * t) + 0.18 * sin(2378.0 * TAU * t) + noise * 0.11) * exp(-5.5 * u)
			"win":
				sample = sin(PI * u) * (0.54 * filtered + 0.13 * sin(TAU * t * (260.0 + 510.0 * u)))
			"lose":
				sample = (1.0 - u) * (0.19 * sin(TAU * t * (238.0 - 97.0 * u)) + 0.34 * filtered)
			"crash", "shift":
				var hit := sin(TAU * (51.0 * t + 2.7 * (1.0 - exp(-44.0 * t))))
				sample = (0.48 * hit + filtered * 1.1 + 0.38 * noise) * exp(-5.7 * u)
				if kind == "crash":
					sample += (0.33 * noise + 0.12 * sin(1770.0 * TAU * t)) * exp(-3.8 * u) * absf(sin(t * 74.0))
			"vent":
				sample = (noise * 0.29 + filtered * 0.85) * exp(-3.2 * u)
		var envelope := minf(1.0, t * 700.0) * minf(1.0, (duration - t) * 80.0)
		data.encode_s16(2 * i, int(31000.0 * envelope * clampf(sample, -1.0, 1.0)))
	return _wav(data)
