extends Node3D
## The nearest moving car gets a voice: tyres, air and a low engine note that falls in
## pitch as it goes by. One voice is enough, because the player's own car covers the
## rest; it fades out before it moves on to another car. traffic.gd calls follow().

const Synth = preload("res://audio/synth.gd")
const RATE := 16000
const REACH := 48.0 # metres
const SLOW := 4.0 # m/s below which a car is not heard
const SOUND := 343.0 # m/s

var _voice: AudioStreamPlayer3D
var _who = null
var _gain := 0.0
var _quiet := 0.0


func _ready() -> void:
	_voice = AudioStreamPlayer3D.new()
	_voice.bus = "Effects"
	_voice.stream = _synth()
	_voice.unit_size = 5.0
	_voice.max_distance = REACH + 12.0
	_voice.attenuation_filter_cutoff_hz = 5000.0
	add_child(_voice)


## The simulation stops with the game, and the sound must stop with it.
func _process(dt: float) -> void:
	_quiet += dt
	if _quiet > 0.25 and _voice.playing:
		_voice.stop()
		_gain = 0.0


func follow(traffic: Array, player, dt: float) -> void:
	_quiet = 0.0
	var nearest = null
	var best := REACH * REACH
	for car in traffic:
		if not car.pos.is_finite() or car.speed < SLOW:
			continue
		var away: float = car.pos.distance_squared_to(player.pos)
		if car == _who:
			away *= 0.5 # another one has to be clearly nearer
		if away < best:
			best = away
			nearest = car
	if nearest != null and nearest == _who:
		_gain = move_toward(_gain, 1.0, dt * 5.0)
	else:
		_gain = move_toward(_gain, 0.0, dt * 8.0)
		if _gain <= 0.0:
			_who = nearest
	if _gain <= 0.0 or _who == null:
		if _voice.playing:
			_voice.stop()
		return
	if _who.pos.is_finite():
		var gap: Vector2 = _who.pos - player.pos
		var closing: float = -gap.normalized().dot(_who.velocity - player.velocity)
		var pace: float = clampf(_who.speed / 30.0, 0.0, 1.0)
		_voice.position = Vector3(_who.pos.x, _who.height + 0.6, _who.pos.y)
		_voice.pitch_scale = lerpf(0.72, 1.2, pace) * (0.8 if _who.extra > 1.0 else 1.0) * clampf(SOUND / (SOUND - closing), 0.8, 1.25)
		_voice.volume_db = linear_to_db(maxf(0.001, _gain * lerpf(0.2, 0.8, pace)))
	if not _voice.playing:
		_voice.play()


## Rolling noise over a quiet engine. Every tone holds whole waves, so the loop closes.
static func _synth() -> AudioStreamWAV:
	var count := int(RATE * 0.8)
	var random := RandomNumberGenerator.new()
	random.seed = 907
	var hiss := PackedFloat32Array()
	hiss.resize(count)
	for i in count:
		hiss[i] = random.randf_range(-1.0, 1.0)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var low := 0.0
	var mid := 0.0
	for i in range(-400, count):
		var noise := hiss[posmod(i, count)]
		low = lerpf(low, noise, 0.08)
		mid = lerpf(mid, noise, 0.34)
		if i < 0:
			continue
		var phase := TAU * i / count
		samples[i] = low * 1.5 + (mid - low) * 0.5 + 0.11 * sin(phase * 64.0) + 0.07 * sin(phase * 128.0) + 0.03 * sin(phase * 191.0)
	return Synth.pack(samples, RATE)
