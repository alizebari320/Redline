extends Node
## The car's own voice and short cues. Samples are created once per engine type;
## AudioServer handles looping, resampling and mixing.

const Synth = preload("res://audio/synth.gd")
const RATE := 24000
const BASE_RPM := Synth.BANDS
const CUES := {
	"select": 0.088, "tick": 0.054, "go": 0.26,
	"win": 0.66, "lose": 0.48, "crash": 0.56, "shift": 0.17, "vent": 0.26,
	"bump": 0.30, "crackle": 0.34, "notice": 0.42, "left": 0.5, "right": 0.5,
}
const ENGINE_LAYERS := [0, 1, 2, 8, 11] # three speed bands, open throttle and overrun
const QUIET := 0.0015 # a layer below this rests, so the mixer does not resample it

var _loops: Array[AudioStreamPlayer] = []
var _voices: Array[AudioStreamPlayer] = []
var _samples: Dictionary = {}
var _voice_index := 0
var _rng := RandomNumberGenerator.new()
var _master := 0.8
var _revs := 900.0
var _load := 0.0
var _cut := 0.0
var _blip := 0.0
var _hot := false # one lift-off per sustained pull, even with a smoothed pedal
var _clock := 0.0
var _spool := 0.0
var _slip := 0.0
var _running := false
var _cylinders := 4
var _pitch := 1.0
var _redline := 8000.0
var _shift_time := 0.13
var _limiter := 11.0 # fuel cuts per second at the redline
var _stage := 0
var _turbo := 0 # induction stages, including factory boost
var _supercharged := false
var _whistle := 0.0
var _kits := {} # "cylinders pitch": loops
var _kit := ""
var _task := -1
var _made: Array = []
## Loose ground under the tires, 0..1.
var rough := 0.0
## Rain falling on the car, 0..1. Wet roads alone only throw spray.
var rain := 0.0
## Somebody speaks or the navigation calls: the car steps back.
var talking := false
var _duck := 1.0
var _hit := 0.0 # a crash covers the engine for a moment


func setup() -> void:
	_rng.seed = 4181
	_kit = "6 1.00" # of the first car
	_kits[_kit] = _engine_kit(6, 1.0)
	for band in 3:
		_add_loop(_kits[_kit][band], "Engine")
	for layer in ["wind", "rubber", "turbo", "rain", "siren"]:
		_add_loop(_texture(layer), {"turbo": "Engine", "rubber": "Effects"}.get(layer, "Ambient"))
	_add_loop(_kits[_kit][3], "Engine")
	_add_loop(_texture("road"), "Effects")
	_add_loop(_texture("gravel"), "Effects")
	_add_loop(_kits[_kit][4], "Engine")
	_add_loop(_texture("spray"), "Effects")
	for kind in CUES:
		_samples[kind] = _transient(kind, CUES[kind])
	for i in 6:
		var voice := AudioStreamPlayer.new()
		voice.bus = "UI"
		add_child(voice)
		_voices.append(voice)


static func _engine_kit(cylinders: int, pitch: float) -> Array:
	return range(ENGINE_LAYERS.size()).map(func(band): return Synth.engine(cylinders, pitch, band))


## A new selection owns the mixer immediately. Never play the outgoing samples
## with the new car's revs while the worker renders a missing kit.
func set_car(spec, upgrades: Dictionary = {}) -> void:
	stop_drive()
	_cylinders = spec.cylinders
	_pitch = spec.voice_pitch
	_redline = spec.redline
	_shift_time = clampf(spec.shift_time + 0.025, 0.07, 0.22)
	_limiter = clampf(0.0019 * _redline, 8.0, 17.0) # quick engines stutter, big ones thump
	_stage = clampi(int(upgrades.get("engine", 0)), 0, 3)
	_turbo = clampi(int(upgrades.get("turbo", 0)), 0, 3) if _cylinders > 0 else 0
	var tuning: Variant = upgrades.get("tuning")
	_supercharged = _turbo > 0 and tuning is Dictionary and tuning.get("induction") == 1
	if _cylinders == 16: _turbo += 2 # the W16's four turbos are present even in stock trim
	_kit = "%d %.2f" % [_cylinders, _pitch]
	if engine_ready():
		_fit()
	elif _task < 0:
		_render()


func engine_ready() -> bool:
	return _kits.has(_kit)


func _render() -> void:
	var made := _made
	var key := _kit
	var cylinders := _cylinders
	var pitch := _pitch
	_task = WorkerThreadPool.add_task(func(): made.append([key, _engine_kit(cylinders, pitch)]), true, "engine")


func _process(_dt: float) -> void:
	if _task >= 0 and WorkerThreadPool.is_task_completed(_task):
		_collect()


func _collect() -> void:
	WorkerThreadPool.wait_for_task_completion(_task)
	_task = -1
	for item: Array in _made:
		_kits[item[0]] = item[1]
	_made.clear()
	if engine_ready(): _fit()
	else: _render() # a newer selection arrived while this kit was rendering


func _exit_tree() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


func _fit() -> void:
	for i in ENGINE_LAYERS.size():
		var layer := _loops[ENGINE_LAYERS[i]]
		if layer.stream != _kits[_kit][i]:
			layer.stream = _kits[_kit][i]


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
	_whistle = 0.0
	_spool = 0.0
	_hot = false
	_cut = 0.0
	_blip = 0.0
	for layer in _loops:
		layer.stop()
	for voice in _voices:
		if voice.stream in [_samples.shift, _samples.vent, _samples.crackle]:
			voice.stop()


func cue(kind: String, gain: float = 1.0) -> void:
	if _master <= 0.0 or not _samples.has(kind):
		return
	var voice := _voices[_voice_index]
	_voice_index = (_voice_index + 1) % _voices.size()
	voice.stream = _samples[kind]
	voice.bus = {"crash": "Effects", "bump": "Effects", "shift": "Engine", "vent": "Engine", "crackle": "Engine", "left": "Voice", "right": "Voice"}.get(kind, "UI")
	voice.volume_linear = _master * gain
	voice.pitch_scale = _rng.randf_range(0.94, 1.06) if kind in ["crash", "bump", "crackle", "shift", "select"] else 1.0
	if kind == "crackle": voice.pitch_scale *= _pitch
	elif kind == "shift": voice.pitch_scale *= clampf(0.13 / _shift_time, 0.78, 1.3) # a slow box is a heavy one
	elif kind == "crash": _hit = clampf(gain, 0.0, 1.0)
	voice.play()


func _mix(index: int, gain: float, pitch: float) -> void:
	var layer := _loops[index]
	layer.pitch_scale = clampf(pitch, 0.24, 2.05)
	layer.volume_linear = _master * _duck * maxf(0.0001, gain)
	if index not in ENGINE_LAYERS: # those stay in step with each other
		var rests := gain < QUIET
		if layer.stream_paused != rests: layer.stream_paused = rests


## Both the showroom and the road feed physical RPM and throttle into this mix.
## Motion gates the EV motor, which can spin up on the stand without road noise.
func _engine(dt: float, rpm: float, throttle: float, shift: int, boost: bool, motion: float) -> void:
	_clock += dt
	_hit = move_toward(_hit, 0.0, dt * 2.2)
	var level := (0.62 if talking else 1.0) * (1.0 - 0.35 * _hit)
	_duck = move_toward(_duck, level, dt * (7.0 if level < _duck else 1.4))
	_cut = move_toward(_cut, 0.0, dt / _shift_time)
	_blip = move_toward(_blip, 0.0, dt * 7.5)
	if not _running:
		_revs = rpm
		_load = throttle
	elif shift != 0 and _cylinders > 0:
		_cut = float(shift > 0)
		_blip = float(shift < 0)
		cue("shift", 0.24 + 0.32 * _load)
		if shift > 0 and _spool > 0.5 and not _supercharged: cue("vent", 0.23 * _spool)
	_revs = lerpf(_revs, rpm, 1.0 - exp(-dt * (32.0 if _cut + _blip > 0.0 else 19.0)))
	_load = lerpf(_load, throttle, 1.0 - exp(-dt * 19.0))
	var fraction := _revs / _redline
	if throttle < 0.28:
		if _hot:
			if _spool > 0.20 and not _supercharged: cue("vent", 0.16 + _spool * 0.42)
			if fraction > 0.42: cue("crackle", 0.13 + 0.015 * _cylinders + 0.04 * _turbo)
			_hot = false
	elif _cylinders > 0 and _load > 0.72 and fraction > 0.48:
		_hot = true
	# A soft wandering idle, an ignition cut on the upshift and repeated fuel
	# cuts at the limiter. The pitch factor never moves the real redline.
	var cut := _cut
	var rev := _revs * _pitch
	if _cylinders > 0:
		var idle := 1.0 - smoothstep(900.0, 1800.0, _revs)
		rev *= 1.0 + idle * (0.014 * sin(_clock * 9.0) + 0.008 * sin(_clock * 21.0))
		if fraction > 0.985 and _load > 0.7:
			cut = maxf(cut, 0.62 * smoothstep(-0.3, 0.7, sin(_clock * TAU * _limiter)))
		rev *= 1.0 + 0.085 * _blip - 0.046 * cut
	var mid := smoothstep(1910.0, 2830.0, rev)
	var high := smoothstep(4320.0, 6360.0, rev)
	var running := smoothstep(0.12, 0.68, fraction)
	var demand := maxf(_load, 0.85 * _blip)
	var power := (0.24 + 0.09 * running + 0.36 * demand) * (1.0 - cut * 0.68)
	var intake := demand * (0.38 + 0.38 * running + 0.05 * _stage) * smoothstep(1050.0, 2300.0, rev)
	if _cylinders == 0:
		power *= 0.68 * motion
		intake *= 0.45
	# Off the throttle the exhaust gurgles and pops instead.
	var coast := (1.0 - smoothstep(0.04, 0.30, demand)) * smoothstep(1500.0, 2900.0, rev)
	var gurgle := (0.16 + 0.24 * running) * coast * (1.0 - cut)
	if _cylinders == 0: gurgle *= 0.55 * motion # recuperation hums
	power *= 1.0 - 0.55 * coast
	_mix(11, gurgle, rev / BASE_RPM[4])
	# Equal-power crossfades keep the exhaust present between RPM bands.
	_mix(0, power * sqrt(1.0 - mid), rev / BASE_RPM[0])
	_mix(1, power * sqrt(mid - high), rev / BASE_RPM[1])
	_mix(2, power * sqrt(high), rev / BASE_RPM[2])
	_mix(8, power * intake * (1.0 - cut), rev / BASE_RPM[3])
	# Turbo pressure lags the pedal; a belt-driven blower follows the crank.
	# Nitrous adds air rush independently and never opens the wastegate.
	var target := _load * smoothstep(0.18, 0.66, fraction) if _turbo > 0 else 0.0
	_spool = lerpf(_spool, target, 1.0 - exp(-dt * (4.5 if target > _spool else 9.0)))
	if _supercharged: _spool = demand * fraction
	_whistle = _spool * (0.105 + 0.056 * _turbo)
	var rush := 0.40 if boost and _cylinders > 0 else 0.0
	_mix(5, maxf(rush, _whistle), 0.63 + 0.38 * fraction + 0.53 * _spool)


func preview(dt: float, rpm: float, throttle: float) -> void:
	if _master <= 0.0 or not engine_ready(): return
	_engine(dt, rpm, throttle, 0, false, smoothstep(0.0, 1800.0, rpm))
	if not _running:
		for i in ENGINE_LAYERS: _loops[i].play()
		if _turbo > 0: _loops[5].play()
		_duck = 1.0
		_running = true


func drive(dt: float, rpm: float, kph: float, load_hint: float, slip: float,
		boost: bool, wet: float, shifted: bool, patrol: float = 0.0, downshift := false) -> void:
	if _master <= 0.0 or not engine_ready(): return
	var shift := (-1 if downshift else 1) if shifted else 0
	_engine(dt, rpm, load_hint, shift, boost, smoothstep(0.0, 40.0, kph))
	_slip = move_toward(_slip, slip, dt * 6.0) if _running else slip
	var speed := clampf(kph / 245.0, 0.0, 1.0)
	_mix(3, speed * (0.25 + 0.17 * (1.0 - _load)), 0.62 + 0.78 * speed)
	# Dry rubber squeals, wet rubber hisses and loose ground does neither.
	_mix(4, _slip * (0.47 - 0.26 * wet) * (1.0 - 0.85 * rough), 0.77 + 0.26 * speed + 0.12 * _slip)
	_mix(6, rain * (0.16 + 0.18 * speed), 0.84 + 0.42 * speed)
	_mix(7, patrol * 0.22, 1.0)
	_mix(9, pow(speed, 1.3) * 0.20 * (1.0 - 0.5 * wet) * (1.0 - 0.7 * rough), 0.62 + 0.75 * speed)
	_mix(10, rough * (smoothstep(4.0, 70.0, kph) * 0.42 + 0.22 * _slip), 0.7 + 0.6 * speed)
	_mix(12, wet * (0.34 * smoothstep(12.0, 120.0, kph) + 0.20 * _slip) * (1.0 - rough), 0.72 + 0.62 * speed)
	if not _running:
		for layer in _loops:
			layer.play()
		_running = true


func _wav(data: PackedByteArray, loop: bool = false) -> AudioStreamWAV:
	var sound := AudioStreamWAV.new()
	sound.format = AudioStreamWAV.FORMAT_16_BITS
	sound.mix_rate = RATE
	sound.data = data
	return Synth.endless(sound) if loop else sound


## Half a second of noise with a tail that already knows its beginning: the filters run
## around the loop once before they are heard.
func _texture(kind: String) -> AudioStreamWAV:
	var data := PackedByteArray()
	var length := RATE * 2 if kind == "siren" else (RATE * 4 / 5 if kind in ["wind", "road", "spray"] else RATE >> 1)
	data.resize(length * 2)
	var hiss := PackedFloat32Array()
	hiss.resize(length)
	for i in length: hiss[i] = _rng.randf_range(-1.0, 1.0)
	var low := 0.0
	var mid := 0.0
	for i in range(-600, length):
		var noise := hiss[posmod(i, length)]
		low = lerpf(low, noise, 0.055)
		mid = lerpf(mid, noise, 0.38)
		if i < 0: continue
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
				sample = 0.66 * mid - 0.35 * low + 0.15 * sin(513.0 * phase + 0.42 * sin(phase * 9.0)) + 0.065 * sin(529.0 * phase)
			"road":
				sample = low * 1.9 + 0.12 * mid + 0.05 * sin(phase * 75.0) * (1.0 + sin(phase * 3.0))
			"gravel":
				sample = low * 1.2 + (noise * 0.8 if _rng.randf() < 0.045 else 0.0) + 0.3 * (mid - low)
			"spray": # water torn off the tread: bright hiss that comes in beats
				sample = (noise - mid) * 0.30 + (mid - low) * 0.55 * (1.0 + 0.22 * sin(phase * 14.0) + 0.14 * sin(phase * 23.0))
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
			"win":
				sample = sin(PI * u) * (0.54 * filtered + 0.13 * sin(TAU * t * (260.0 + 510.0 * u)))
			"lose":
				sample = (1.0 - u) * (0.19 * sin(TAU * t * (238.0 - 97.0 * u)) + 0.34 * filtered)
			"shift":
				# A short transmission clack over the deeper clutch engagement.
				var thud := sin(TAU * (78.0 * t + 1.3 * (1.0 - exp(-73.0 * t))))
				sample = (0.65 * thud + 0.42 * filtered) * exp(-5.2 * u) + 0.45 * noise * exp(-24.0 * u)
			"crash":
				var hit := sin(TAU * (51.0 * t + 2.7 * (1.0 - exp(-44.0 * t))))
				sample = (0.48 * hit + filtered * 1.1 + 0.38 * noise) * exp(-5.7 * u)
				sample += (0.33 * noise + 0.12 * sin(1770.0 * TAU * t)) * exp(-3.8 * u) * absf(sin(t * 74.0))
			"bump":
				sample = 0.75 * sin(TAU * (74.0 * t + 1.1 * (1.0 - exp(-t * 30.0)))) * exp(-9.0 * u) + filtered * 0.8 * exp(-14.0 * u)
			"crackle":
				# Four pops at uneven moments.
				for k in 4:
					var late: float = t - [0.0, 0.07, 0.115, 0.21][k]
					if late > 0.0:
						sample += (0.55 * noise + 0.6 * sin(TAU * 170.0 * late)) * exp(-late * 95.0) * [1.0, 0.6, 0.85, 0.5][k]
			"left", "right":
				var second: float = maxf(0.0, t - 0.17)
				var low_first := kind == "right"
				sample = 0.4 * sin(TAU * (523.0 if low_first else 784.0) * t) * exp(-t * 16.0)
				sample += 0.4 * sin(TAU * (784.0 if low_first else 523.0) * second) * exp(-second * 13.0)
			"notice":
				sample = 0.26 * sin(TAU * 784.0 * t) * exp(-6.0 * u) + (0.26 * sin(TAU * 1175.0 * (t - 0.09)) * exp(-5.0 * u) if t > 0.09 else 0.0)
			"vent":
				var flutter := 0.80 + 0.20 * sin(TAU * t * (33.0 - 12.0 * u))
				var turbine := sin(TAU * t * (1520.0 - 510.0 * u))
				sample = (noise * 0.36 + filtered * 0.54 + 0.15 * turbine) * flutter * exp(-3.2 * u)
		var envelope := minf(1.0, t * 700.0) * minf(1.0, (duration - t) * 80.0)
		data.encode_s16(2 * i, int(31000.0 * envelope * clampf(sample, -1.0, 1.0)))
	return _wav(data)
