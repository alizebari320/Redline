extends RefCounted
## Writes and renders original music for the car radio. A song is chosen by a
## station and a seed: harmony, bass line, melody and arrangement follow rules of
## the style, instruments are synthesised here. Runs on a worker thread.

const RATE := 22050
const STATIONS := [
	{"name": "Neon Tide", "bpm": 104, "bars": 24, "keys": [45, 43, 48, 40], "words": [["Afterglow", "Chrome", "Violet", "Overpass", "Palm", "Skyline"], ["Hour", "Horizon", "Motel", "Signal", "Runner", "Avenue"]]},
	{"name": "Harbor Dub", "bpm": 76, "bars": 18, "keys": [40, 45, 43, 38], "words": [["Low", "Container", "Salt", "Crane", "Rope", "Ferry"], ["Tide Version", "Echo", "Moorings", "Dockside", "Lantern", "Ballast"]]},
	{"name": "Redline Radio", "bpm": 172, "bars": 40, "keys": [41, 43, 38, 45], "words": [["Apex", "Torque", "Limiter", "Slipstream", "Hairpin", "Overrun"], ["Theory", "Pressure", "Circuit", "Static", "Breaker", "Fever"]]},
	{"name": "Late Glass", "bpm": 82, "bars": 20, "keys": [48, 46, 43, 50], "words": [["Rain on", "Last", "Quiet", "Window", "Paper", "Two AM"], ["Tiles", "Tram", "Coffee", "Seat", "Umbrella", "Streetlight"]]},
]
const MINOR := [0, 2, 3, 5, 7, 8, 10]
const MAJOR := [0, 2, 4, 5, 7, 9, 11]
## Chord roots as scale steps, four per phrase.
const TURNS := [
	[[0, 5, 2, 6], [0, 3, 5, 6], [5, 6, 0, 0], [0, 2, 5, 4]],
	[[0, 0, 3, 0], [0, 3, 0, 4], [0, 6, 5, 6]],
	[[0, 0, 5, 6], [0, 5, 3, 4], [0, 0, 2, 6]],
	[[1, 4, 0, 5], [3, 2, 1, 4], [0, 5, 1, 4]],
]

var cancelled := false
var station := 0
var title := ""
var _random := RandomNumberGenerator.new()
var _mix := PackedFloat32Array() # left, right, left ...
var _notes := {}
var _beat := 0.0 # samples per beat
var _bars := 0
var _scale: Array = MINOR
var _key := 45
var _turn: Array = []


## Returns null when cancelled.
func render(which: int, song_seed: int) -> AudioStreamWAV:
	station = which
	var style: Dictionary = STATIONS[which]
	_random.seed = song_seed * 97 + which
	title = "%s %s" % [_pick(style.words[0]), _pick(style.words[1])]
	_beat = RATE * 60.0 / (style.bpm + _random.randi_range(-3, 3))
	_bars = style.bars
	_key = _pick(style.keys)
	_scale = MAJOR if which == 3 else MINOR
	_turn = _pick(TURNS[which])
	_mix.resize(int(_bars * 4 * _beat) * 2)
	_mix.fill(0.0)
	var play: Callable = [_neon, _dub, _redline, _glass][which]
	var motif := _motif([3, 2, 4, 2][which], 16)
	var answer := _motif([3, 2, 4, 2][which], 16)
	for bar in _bars:
		if cancelled: return null
		play.call(bar, motif if bar % 4 < 2 else answer)
	return _finish()


func _pick(list: Array) -> Variant:
	return list[_random.randi() % list.size()]


static func _hz(note: float) -> float:
	return 440.0 * pow(2.0, (note - 69.0) / 12.0)


func _step(step: int, octave := 0) -> int:
	return _key + _scale[posmod(step, 7)] + 12 * (floori(step / 7.0) + octave)


func _chord(bar: int) -> int:
	return _turn[bar % 4]


## A short melody of [sixteenth, scale step, length]: a rhythm and a walk that likes small moves.
func _motif(density: int, length: int) -> Array:
	var out: Array = []
	var at := _random.randi_range(0, 2) * 2
	var step := 0
	while at < length:
		var hold := _random.randi_range(1, 6 - density) * 2 if _random.randf() < 0.7 else _random.randi_range(1, 3)
		out.append([at, step, mini(hold, length - at)])
		step = clampi(step + [-2, -1, -1, 1, 1, 2, 3][_random.randi() % 7], -3, 7)
		at += hold
	return out


# --- Instruments ------------------------------------------------------------

## A rendered note, kept for the rest of the song.
func _note(kind: String, note: float, seconds: float) -> PackedFloat32Array:
	var key := "%s %.1f %.3f" % [kind, note, seconds]
	if not _notes.has(key):
		_notes[key] = _voice(kind, _hz(note), seconds)
	return _notes[key]


func _voice(kind: String, hz: float, seconds: float) -> PackedFloat32Array:
	var size := int(seconds * RATE)
	var out := PackedFloat32Array()
	out.resize(size)
	var p := hz / RATE
	var low := 0.0
	var low2 := 0.0
	var noise := 0.0
	for i in size:
		var t := float(i) / RATE
		var u := float(i) / size
		var s := 0.0
		var ends := minf(1.0, i / 60.0) * minf(1.0, (size - i) / 400.0)
		match kind:
			"pad": # detuned saws through a soft filter, pumping with the beat
				s = fmod(i * p, 1.0) + fmod(i * p * 1.006 + 0.3, 1.0) + fmod(i * p * 0.4985 + 0.6, 1.0) - 1.5
				low = lerpf(low, s, 0.10 + 0.07 * sin(PI * u))
				low2 = lerpf(low2, low, 0.22)
				s = low2 * 0.5 * (0.35 + 0.65 * minf(1.0, fmod(i, _beat) / (_beat * 0.55))) * minf(1.0, i / 900.0)
			"saw_bass":
				s = fmod(i * p, 1.0) * 2.0 - 1.0 + 0.7 * sin(TAU * i * p * 0.5)
				low = lerpf(low, s, 0.06 + 0.20 * exp(-t * 11.0))
				s = low * 0.95 * exp(-t * 2.4)
			"deep_bass":
				s = sin(TAU * i * p) + 0.22 * sin(TAU * i * p * 2.0) * exp(-t * 6.0) + 0.08 * sin(TAU * i * p * 3.0)
				s *= 0.9 * exp(-t * 0.8)
			"reese":
				s = fmod(i * p, 1.0) + fmod(i * p * 1.011 + 0.4, 1.0) + fmod(i * p * 0.992 + 0.7, 1.0) - 1.5
				low = lerpf(low, s, 0.09 + 0.06 * sin(TAU * t * 1.3))
				s = low * 0.62 + 0.5 * sin(TAU * i * p * 0.5)
			"pluck":
				s = (fmod(i * p, 1.0) - 0.5) + 0.6 * signf(fmod(i * p * 1.004, 1.0) - 0.5)
				low = lerpf(low, s, 0.05 + 0.45 * exp(-t * 16.0))
				s = low * exp(-t * 7.0)
			"lead":
				var bend := p * (1.0 + 0.004 * sin(TAU * 5.3 * t) * minf(1.0, t * 3.0))
				noise += bend
				s = fmod(noise, 1.0) - 0.5 + 0.5 * signf(fmod(noise * 1.0, 1.0) - 0.35)
				low = lerpf(low, s, 0.24)
				s = low * 0.8 * (0.4 + 0.6 * exp(-t * 2.0))
			"organ":
				s = sin(TAU * i * p) + 0.6 * sin(TAU * i * p * 2.0) + 0.35 * sin(TAU * i * p * 3.0) + 0.2 * sin(TAU * i * p * 4.0)
				s *= 0.4 * exp(-t * 9.0)
			"reed":
				s = sin(TAU * i * p + 1.6 * sin(TAU * i * p) + 0.3 * sin(TAU * 5.0 * t))
				s *= 0.55 * minf(1.0, t * 12.0) * (0.7 + 0.3 * exp(-t * 3.0))
			"keys": # electric piano: a bell-like attack over a round tone
				s = sin(TAU * i * p + 0.9 * exp(-t * 5.0) * sin(TAU * i * p)) + 0.28 * exp(-t * 14.0) * sin(TAU * i * p * 7.01)
				s *= 0.5 * exp(-t * 1.5) * (1.0 + 0.12 * sin(TAU * 4.6 * t))
			"bell":
				s = sin(TAU * i * p) * exp(-t * 3.2) + 0.4 * sin(TAU * i * p * 2.76) * exp(-t * 7.0)
				s *= 0.5
			"kick":
				s = sin(TAU * (47.0 * t + 4.2 * (1.0 - exp(-t * 38.0)))) * exp(-t * 7.5) + 0.25 * exp(-t * 300.0)
			"soft_kick":
				s = sin(TAU * (50.0 * t + 1.6 * (1.0 - exp(-t * 26.0)))) * exp(-t * 9.0)
			"snare", "gate":
				noise = _random.randf_range(-1.0, 1.0)
				low = lerpf(low, noise, 0.5)
				s = 0.55 * sin(TAU * 188.0 * t) * exp(-t * 22.0) + low * 0.85 * (exp(-t * 15.0) if kind == "snare" else (0.8 if t < 0.16 else exp(-(t - 0.16) * 60.0)))
			"rim":
				s = (sin(TAU * 810.0 * t) + 0.5 * sin(TAU * 1720.0 * t)) * exp(-t * 60.0)
			"hat", "open":
				noise = _random.randf_range(-1.0, 1.0)
				low = lerpf(low, noise, 0.42)
				s = (noise - low) * 0.6 * exp(-t * (62.0 if kind == "hat" else 13.0))
			"crackle": # dust on the record
				s = _random.randf_range(-1.0, 1.0) if _random.randf() < 0.0006 else 0.0
				low = lerpf(low, _random.randf_range(-1.0, 1.0), 0.3)
				s = s * 0.5 + low * 0.022
		out[i] = s * ends
	return out


## Add a note at a sixteenth of a bar. pan runs from -1 to 1.
func _put(bar: int, sixteenth: float, samples: PackedFloat32Array, gain: float, pan := 0.0) -> void:
	var at := int((bar * 4.0 + sixteenth * 0.25) * _beat) * 2
	var left := gain * sqrt(0.5 - 0.5 * pan)
	var right := gain * sqrt(0.5 + 0.5 * pan)
	var count := mini(samples.size(), (_mix.size() - at) >> 1)
	for i in count:
		var s := samples[i]
		_mix[at] += s * left
		_mix[at + 1] += s * right
		at += 2


func _echo(bar: int, sixteenth: float, samples: PackedFloat32Array, gain: float, step: float, times: int, feedback: float) -> void:
	for i in times:
		_put(bar, sixteenth + i * step, samples, gain * pow(feedback, i), 0.55 * (1 if i % 2 else -1) if i else 0.0)


# --- Styles -----------------------------------------------------------------

func _neon(bar: int, motif: Array) -> void:
	var root := _chord(bar)
	var beat := _beat / RATE
	for voice in 3:
		_put(bar, 0, _note("pad", _step(root + voice * 2, 1), beat * 4.0), 0.30, voice * 0.7 - 0.7)
	if bar >= 2:
		for i in 8:
			_put(bar, i * 2, _note("saw_bass", _step(root, -1) + (12 if i % 4 == 3 else 0), beat * 0.48), 0.62)
	if bar >= 4 and bar % 12 != 11:
		for i in 4: _put(bar, i * 4, _note("kick", 0, 0.34), 0.95)
		for i in 2: _put(bar, 4 + i * 8, _note("gate", 0, 0.24), 0.50)
		for i in 8: _put(bar, i * 2 + (0 if i % 2 else 0), _note("hat", 0, 0.07), 0.24 if i % 2 else 0.13, 0.25)
	if bar % 8 >= 4 or bar < 4:
		var shape := [0, 2, 4, 7, 4, 2, 4, 7]
		for i in 16:
			_put(bar, i, _note("pluck", _step(root + shape[i % 8], 2), 0.26), 0.24, 0.6 * sin(i * 0.9))
	if bar >= 8 and bar % 8 < 6:
		for note: Array in motif:
			_echo(bar, note[0], _note("lead", _step(root + note[1], 2), note[2] * beat * 0.25), 0.30, 3.0, 3, 0.36)


func _dub(bar: int, motif: Array) -> void:
	var root := _chord(bar)
	var beat := _beat / RATE
	var line: Array = [[0, 0, 3], [3, 0, 2], [6, 2, 2], [8, 4, 3], [12, 2, 2], [14, -1, 2]] if bar % 2 == 0 else [[0, 0, 4], [6, -3, 2], [8, 0, 3], [11, 2, 2]]
	if bar >= 1:
		for note: Array in line:
			_put(bar, note[0], _note("deep_bass", _step(root + note[1], -1), note[2] * beat * 0.27), 0.80)
	# The chop: organ on the offbeat, thrown into an echo now and then.
	for i in 4:
		for voice in 3:
			var stab := _note("organ", _step(root + voice * 2, 1), 0.16)
			if i == 3 and bar % 3 == 2: _echo(bar, 2 + i * 4, stab, 0.30, 3.0, 5, 0.62)
			else: _put(bar, 2 + i * 4, stab, 0.30, 0.3)
	if bar >= 2 and bar % 9 != 8:
		_put(bar, 8, _note("kick", 0, 0.36), 0.9)
		if bar % 2: _put(bar, 14, _note("kick", 0, 0.36), 0.45)
		_put(bar, 8, _note("rim", 0, 0.08), 0.6)
		if bar % 4 == 3: _echo(bar, 12, _note("snare", 0, 0.2), 0.36, 3.0, 5, 0.6)
		for i in 8: _put(bar, i * 2 + (0.35 if i % 2 else 0.0), _note("hat", 0, 0.07), 0.24 if i % 2 else 0.12, -0.3)
	if bar % 6 >= 3:
		for note: Array in motif.slice(0, 4):
			_echo(bar, note[0], _note("reed", _step(root + note[1], 1), note[2] * beat * 0.24), 0.28, 6.0, 3, 0.45)


func _redline(bar: int, motif: Array) -> void:
	var root := _chord(bar >> 1)
	var beat := _beat / RATE
	var full := bar >= 8 and bar % 16 < 14
	if bar % 2 == 0:
		for voice in 3:
			_put(bar, 0, _note("pad", _step(root + voice * 2, 1), beat * 8.0), 0.20 if full else 0.30, voice * 0.8 - 0.8)
	if full:
		var kicks: Array = [0, 10] if bar % 2 == 0 else [0, 7, 10]
		for at: int in kicks: _put(bar, at, _note("kick", 0, 0.24), 0.95)
		_put(bar, 4, _note("snare", 0, 0.18), 0.72)
		_put(bar, 12, _note("snare", 0, 0.18), 0.72)
		for at: int in ([7, 9, 15] if bar % 4 == 3 else [7]): _put(bar, at, _note("snare", 0, 0.18), 0.16, 0.2)
		var rhythm: Array = [[0, 0, 6], [6, 0, 4], [10, 3, 6]] if bar % 2 == 0 else [[0, 0, 10], [10, -1, 6]]
		for note: Array in rhythm:
			_put(bar, note[0], _note("reese", _step(root + note[1], -1), note[2] * beat * 0.24), 0.62)
	elif bar >= 4:
		for i in 4: _put(bar, i * 4, _note("kick", 0, 0.24), 0.6 + 0.08 * i)
	for i in 8: _put(bar, i * 2, _note("open" if i == 5 and full else "hat", 0, 0.12 if i == 5 else 0.06), 0.18 if i % 2 else 0.28, 0.3)
	if bar % 16 >= 4:
		for note: Array in motif:
			_echo(bar, note[0], _note("pluck", _step(root + note[1], 2), 0.24), 0.30, 3.0, 3, 0.4)
	if bar >= 24 and bar % 4 < 2:
		_put(bar, 0, _note("lead", _step(root + 4 + bar % 2, 2), beat * 3.6), 0.22)


func _glass(bar: int, motif: Array) -> void:
	var root := _chord(bar)
	var beat := _beat / RATE
	if bar % 4 == 0: _put(bar, 0, _note("crackle", 0, beat * 16.0), 0.5)
	# Seventh chords, rolled a little, with a late second hit.
	for voice in 4:
		var tone := _note("keys", _step(root + voice * 2, 1), beat * 3.4)
		_put(bar, voice * 0.13, tone, 0.27, voice * 0.4 - 0.6)
		if bar % 2: _put(bar, 10.6 + voice * 0.1, _note("keys", _step(root + voice * 2, 1), beat * 1.2), 0.17, 0.6 - voice * 0.4)
	if bar >= 2:
		for note: Array in [[0, 0, 6], [7, 4, 3], [10.6, 2, 5]]:
			_put(bar, note[0], _note("deep_bass", _step(root + note[1], -1), note[2] * beat * 0.25), 0.56)
	if bar >= 2 and bar % 10 != 9:
		_put(bar, 0, _note("soft_kick", 0, 0.3), 0.85)
		_put(bar, 10.6 if bar % 2 else 7, _note("soft_kick", 0, 0.3), 0.6)
		for at in [4, 12]: _put(bar, at + 0.12, _note("snare", 0, 0.16), 0.30)
		for i in 8: _put(bar, i * 2 + (0.66 if i % 2 else 0.0), _note("hat", 0, 0.06), 0.13 if i % 2 else 0.20, 0.35)
	if bar >= 4 and bar % 4 != 3:
		for note: Array in motif:
			_echo(bar, note[0], _note("bell", _step(note[1] + (root if note[0] == 0 else 0), 2), 0.9), 0.24, 4.0, 2, 0.35)


## Fade the ends, level the song and round off its peaks.
func _finish() -> AudioStreamWAV:
	var energy := 0.0
	for i in range(0, _mix.size(), 16): energy += _mix[i] * _mix[i]
	var gain := 0.23 / maxf(0.001, sqrt(energy * 16.0 / _mix.size()))
	var data := PackedByteArray()
	data.resize(_mix.size() * 2)
	var ends := RATE * 2
	for i in _mix.size():
		if i & 0x1ffff == 0 and cancelled: return null
		var s := tanh(_mix[i] * gain) * minf(1.0, minf(i, _mix.size() - i) / float(ends))
		data.encode_s16(i * 2, int(s * 31000.0))
	_mix.clear()
	_notes.clear()
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.stereo = true
	wav.mix_rate = RATE
	wav.data = data
	return wav
