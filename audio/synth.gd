extends RefCounted
## Sample synthesis for engines, ambience and weather. Every function is pure and
## uses its own random generator, so it can run on a worker thread.

const RATE := 24000
const PERIOD := 7680 # 0.32 s; whole four-stroke cycles at each band speed close the loop
const BANDS := [1500.0, 3750.0, 7500.0, 5625.0, 5625.0] # idle, mid, high, open throttle, overrun
const LOUDNESS := 0.27


## Scale to an even loudness without letting a peak clip.
static func pack(samples: PackedFloat32Array, rate := RATE, loop := true, loudness := LOUDNESS) -> AudioStreamWAV:
	var peak := 0.0001
	var energy := 0.0
	for s in samples:
		peak = maxf(peak, absf(s))
		energy += s * s
	var gain := minf(0.94 / peak, loudness / maxf(0.0001, sqrt(energy / samples.size())))
	var data := PackedByteArray()
	data.resize(samples.size() * 2)
	for i in samples.size():
		data.encode_s16(i * 2, int(32000.0 * samples[i] * gain))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.data = data
	return endless(wav) if loop else wav


## Make a 16-bit sound repeat. The only place that may set a loop: Godot plays the sample
## at loop_end as well, which would lie behind the data and ends the app on Android, where
## memory is guarded. So the first sample is stored once more at the end; the loop then
## continues with the second one, without a click.
static func endless(wav: AudioStreamWAV) -> AudioStreamWAV:
	var data := wav.data
	var width := 4 if wav.stereo else 2
	wav.loop_end = data.size() / width
	data.append_array(data.slice(0, width))
	wav.data = data
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	return wav


## What tells one engine from another. Voices are found by cylinder count and pitch, so a
## new car picks the nearest character without any extra data.
##   hit     strength of each cylinder's pulse at the tailpipe, in firing order
##   uneven  how late every second cylinder fires, as a share of the firing interval
##   width   length of a pulse in milliseconds: short is sharp, long is dull
##   pipes   [resonance in hertz, gain, sharpness] of header, pipe and silencer
##   open    0 is a closed silencer, 0.9 an open pipe that lets the bass go
##   grit    how far the pipe is driven into distortion
##   hiss    gas noise in every pulse
##   beat    slow crank orders: [order, strength]
##   intake  note of the air box at full throttle
static func character(cylinders: int, pitch: float) -> Dictionary:
	match cylinders:
		3: # thrums at one and a half beats per turn
			return {"hit": [1.0, 0.72, 0.88], "uneven": 0.0, "width": 0.62, "pipes": [[205, 0.9, 2.4], [760, 1.9, 4.0], [1980, 0.9, 5.0]],
				"open": 0.80, "grit": 0.35, "hiss": 0.16, "beat": [[0.5, 0.30], [1.0, 0.12]], "intake": 620.0}
		4:
			if pitch < 0.8: # a diesel van: knock on top of a dull pipe
				return {"hit": [1.0, 0.93, 0.97, 0.9], "uneven": 0.0, "width": 1.25, "pipes": [[118, 1.5, 2.0], [330, 0.8, 3.0], [2450, 2.4, 3.0]],
					"open": 0.48, "grit": 0.5, "hiss": 0.85, "beat": [[1.0, 0.16]], "intake": 300.0}
			if pitch < 0.84: # a big four behind the seats: an early turbocharger takes the edge off, the pipe booms
				return {"hit": [1.0, 0.84, 0.97, 0.80], "uneven": 0.03, "width": 0.48, "pipes": [[165, 2.3, 2.6], [1350, 2.6, 3.2], [3000, 1.3, 3.0]],
					"open": 0.52, "grit": 0.60, "hiss": 0.46, "beat": [[1.0, 0.18]], "intake": 860.0}
			if _boxer(pitch): # unequal headers
				return {"hit": [1.0, 0.58, 0.92, 0.52], "uneven": 0.20, "width": 0.8, "pipes": [[225, 1.3, 2.2], [800, 2.2, 3.5], [2100, 1.1, 4.0]],
					"open": 0.50, "grit": 0.45, "hiss": 0.20, "beat": [[1.0, 0.52], [0.5, 0.12]], "intake": 430.0}
			if pitch < 0.97: # rally turbo: muffled by the turbine, rough and breathy
				return {"hit": [1.0, 0.80, 0.94, 0.74], "uneven": 0.05, "width": 0.95, "pipes": [[240, 1.6, 2.2], [610, 1.5, 3.2], [3300, 0.5, 2.0]],
					"open": 0.42, "grit": 0.85, "hiss": 0.55, "beat": [[1.0, 0.24]], "intake": 540.0}
			if pitch > 1.15: # track car: four open throttles
				return {"hit": [1.0, 0.95, 0.98, 0.92], "uneven": 0.0, "width": 0.34, "pipes": [[330, 0.9, 3.0], [1080, 2.3, 4.5], [2500, 1.4, 5.0]],
					"open": 0.86, "grit": 0.55, "hiss": 0.20, "beat": [], "intake": 1020.0}
			if pitch > 1.06: # a small old four: neighbours share a port, one carburettor sucks for all
				return {"hit": [1.0, 0.66, 0.70, 0.97], "uneven": 0.05, "width": 0.74, "pipes": [[440, 2.8, 3.4], [700, 0.9, 3.0], [1600, 2.6, 4.0]],
					"open": 0.60, "grit": 0.30, "hiss": 0.34, "beat": [[0.5, 0.20], [1.0, 0.30]], "intake": 500.0}
			return {"hit": [1.0, 0.87, 0.96, 0.82], "uneven": 0.0, "width": 0.58, "pipes": [[150, 1.9, 2.5], [890, 1.7, 4.0], [1700, 0.7, 5.0]],
				"open": 0.60, "grit": 0.45, "hiss": 0.15, "beat": [[1.0, 0.10]], "intake": 760.0}
		5: # the warble between two and two and a half beats per turn
			return {"hit": [1.0, 0.58, 0.95, 0.66, 0.82], "uneven": 0.0, "width": 0.56, "pipes": [[310, 1.4, 2.5], [980, 1.8, 3.6], [2200, 0.7, 4.0]],
				"open": 0.66, "grit": 0.70, "hiss": 0.26, "beat": [[0.5, 0.22], [1.0, 0.16]], "intake": 700.0}
		6:
			if pitch < 0.8: # an old 90-degree V6 for hauling, firing in pairs
				return {"hit": [1.0, 0.78, 0.96, 0.74, 0.92, 0.80], "uneven": 0.24, "width": 1.1, "pipes": [[135, 1.2, 2.0], [390, 1.7, 3.0], [1500, 0.7, 3.0]],
					"open": 0.55, "grit": 0.5, "hiss": 0.34, "beat": [[1.5, 0.34], [0.5, 0.14]], "intake": 380.0}
			if pitch > 0.97 and pitch < 1.03: # two turbos on a straight six: even, deep, a rasp at the end of the pipe
				return {"hit": [1.0, 0.93, 0.98, 0.90, 0.99, 0.92], "uneven": 0.02, "width": 0.60, "pipes": [[130, 2.0, 2.4], [1000, 2.5, 3.2], [3000, 1.6, 2.5]],
					"open": 0.58, "grit": 0.85, "hiss": 0.38, "beat": [[1.5, 0.24], [0.5, 0.10]], "intake": 640.0}
			if pitch < 1.03: # a classic straight six on carburettors: smooth, hollow, breathing hard
				return {"hit": [1.0, 0.95, 0.98, 0.92, 0.99, 0.94], "uneven": 0.0, "width": 0.85, "pipes": [[225, 1.5, 2.6], [520, 2.0, 5.0], [1150, 0.35, 4.0]],
					"open": 0.45, "grit": 0.20, "hiss": 0.42, "beat": [[1.5, 0.16]], "intake": 470.0}
			return {"hit": [1.0, 0.90, 0.97, 0.86, 0.99, 0.88], "uneven": 0.04, "width": 0.38, "pipes": [[360, 0.8, 3.0], [1420, 2.5, 5.0], [2900, 1.2, 5.0]],
				"open": 0.80, "grit": 0.60, "hiss": 0.14, "beat": [[1.5, 0.10]], "intake": 880.0}
		8:
			if pitch < 0.6: # a tired van: small block, long thin pipe, a rattle in the box behind
				return {"hit": [1.0, 0.82, 0.90, 0.97, 0.76, 0.94, 0.85, 0.92], "uneven": 0.06, "width": 1.15, "pipes": [[140, 2.2, 3.0], [365, 0.6, 2.5], [1900, 1.3, 3.0]],
					"open": 0.34, "grit": 0.55, "hiss": 0.60, "beat": [[0.5, 0.26], [1.0, 0.18]], "intake": 350.0}
			if pitch < 0.64: # a pickup through one large silencer
				return {"hit": [1.0, 0.70, 0.96, 0.90, 0.62, 0.98, 0.74, 0.88], "uneven": 0.10, "width": 1.45, "pipes": [[92, 1.7, 2.0], [245, 1.0, 2.5], [820, 0.3, 3.0]],
					"open": 0.20, "grit": 0.30, "hiss": 0.22, "beat": [[1.0, 0.42], [1.5, 0.30]], "intake": 290.0}
			if pitch < 0.74: # big block: a lumpy cam and open side pipes
				return {"hit": [1.0, 0.34, 0.95, 0.86, 0.30, 1.0, 0.44, 0.90], "uneven": 0.16, "width": 0.95, "pipes": [[150, 1.5, 2.2], [430, 2.1, 2.8], [1650, 1.3, 3.0]],
					"open": 0.66, "grit": 1.00, "hiss": 0.50, "beat": [[0.5, 0.42], [1.0, 0.46], [1.5, 0.34]], "intake": 410.0}
			if pitch < 0.9: # cross-plane muscle
				return {"hit": [1.0, 0.50, 0.94, 0.88, 0.46, 1.0, 0.58, 0.90], "uneven": 0.10, "width": 0.66, "pipes": [[190, 1.3, 2.4], [680, 1.9, 3.4], [1380, 0.6, 4.0]],
					"open": 0.64, "grit": 0.65, "hiss": 0.22, "beat": [[1.0, 0.42], [1.5, 0.30]], "intake": 560.0}
			if pitch < 0.97: # twin turbos between the banks: even, soft and breathy
				return {"hit": [1.0, 0.94, 0.98, 0.92, 1.0, 0.95, 0.97, 0.93], "uneven": 0.03, "width": 0.90, "pipes": [[255, 2.0, 2.4], [560, 1.0, 3.0], [3600, 0.4, 2.0]],
					"open": 0.36, "grit": 0.35, "hiss": 0.48, "beat": [[1.0, 0.16]], "intake": 500.0}
			return {"hit": [1.0, 0.9, 0.97, 0.88, 1.0, 0.91, 0.96, 0.89], "uneven": 0.0, "width": 0.36, "pipes": [[480, 1.1, 3.0], [1450, 1.8, 4.5], [2800, 1.0, 5.0]],
				"open": 0.82, "grit": 0.70, "hiss": 0.14, "beat": [[1.0, 0.08]], "intake": 900.0}
		10: # a V10 that fires in pairs: a hard edge over two and a half beats per turn
			return {"hit": [1.0, 0.76, 0.95, 0.80, 0.98, 0.74, 0.96, 0.82, 0.99, 0.78], "uneven": 0.17, "width": 0.34, "pipes": [[590, 2.4, 3.0], [1750, 1.5, 4.5], [3300, 1.2, 5.0]],
				"open": 0.84, "grit": 0.95, "hiss": 0.18, "beat": [[2.5, 0.22]], "intake": 960.0}
		12:
			if pitch < 0.95: # a saloon that whispers
				return {"hit": [1.0, 0.98, 0.99, 0.97, 1.0, 0.98, 0.99, 0.98, 1.0, 0.97, 0.99, 0.98], "uneven": 0.0, "width": 1.0, "pipes": [[300, 1.6, 2.4], [640, 0.7, 3.0], [1400, 0.15, 3.0]],
					"open": 0.28, "grit": 0.10, "hiss": 0.16, "beat": [[1.0, 0.10]], "intake": 420.0}
			if pitch < 1.06: # two straight sixes a little out of step
				return {"hit": [1.0, 0.70, 0.96, 0.74, 0.98, 0.68, 0.97, 0.72, 1.0, 0.71, 0.95, 0.73], "uneven": 0.14, "width": 0.50, "pipes": [[430, 1.4, 2.6], [860, 2.1, 3.6], [2050, 1.3, 4.0]],
					"open": 0.70, "grit": 1.00, "hiss": 0.24, "beat": [[3.0, 0.24], [1.5, 0.10]], "intake": 720.0}
			return {"hit": [1.0, 0.95, 0.98, 0.94, 0.99, 0.95, 0.98, 0.96, 1.0, 0.94, 0.97, 0.95], "uneven": 0.0, "width": 0.24, "pipes": [[700, 0.8, 3.0], [1950, 2.2, 4.5], [3900, 1.4, 5.0]],
				"open": 0.90, "grit": 0.75, "hiss": 0.12, "beat": [], "intake": 1250.0}
		16: # four groups of four, each through its own collector and turbo
			return {"hit": [1.0, 0.68, 0.81, 0.57, 0.91, 0.65, 0.83, 0.61, 0.98, 0.69, 0.87, 0.56, 0.93, 0.63, 0.79, 0.60], "uneven": 0.10, "width": 0.80,
				"pipes": [[128, 1.5, 2.2], [360, 1.4, 2.8], [1100, 0.8, 3.0]], "open": 0.42, "grit": 0.55, "hiss": 0.40, "beat": [[2.0, 0.95], [1.0, 0.30]], "intake": 480.0}
	var hit := []
	for i in maxi(2, cylinders): hit.append(0.94 + 0.06 * cos(i * 2.1))
	return {"hit": hit, "uneven": 0.0, "width": 0.6, "pipes": [[300, 1.2, 2.5], [900, 1.4, 4.0], [1900, 0.6, 4.0]], "open": 0.6, "grit": 0.5, "hiss": 0.2, "beat": [[1.0, 0.15]], "intake": 700.0}


## The low sports four sits between the van and the higher-pitched inlines.
static func _boxer(pitch: float) -> bool:
	return pitch >= 0.84 and pitch < 0.9


## One engine loop. Three speed bands share an open-throttle intake layer (3) and a layer
## for the closed throttle (4). Each shot of gas is a pressure pulse that rings the pipes;
## filters run twice around the loop, so that their tails already meet the beginning.
static func engine(cylinders: int, pitch: float, band: int, seed_value := 71) -> AudioStreamWAV:
	var turns := roundi(BANDS[band] * PERIOD / (RATE * 60.0))
	if cylinders <= 0:
		return pack(_motor(turns, band))
	var nature := character(cylinders, pitch)
	var random := RandomNumberGenerator.new()
	random.seed = seed_value + cylinders * 13 + band + roundi(pitch * 100.0)
	var intake := band == 3
	var overrun := band == 4
	var hit: Array = nature.hit
	# Pressure pulses. At high revs they are shorter; a closed throttle leaves them weak,
	# and now and then unburnt fuel goes off in the pipe.
	var width: float = maxf(2.0, nature.width * 0.001 * RATE * [1.3, 1.0, 0.72, 0.8, 1.25][band])
	var length := mini(int(width * 8.0), 420)
	var pulse := PackedFloat32Array()
	pulse.resize(length + 1)
	for i in length:
		var u := i / width
		pulse[i] = (u * exp(1.0 - u) - 0.22 * u * exp(1.0 - 0.4 * u)) * minf(1.0, (length - i) / 20.0)
	var gas: float = nature.hiss * (1.6 if intake else 1.0)
	var gas_fall := 1.0 / (width * 2.2)
	var out := PackedFloat32Array()
	out.resize(PERIOD)
	var shots := hit.size()
	var spacing := PERIOD / (turns * 0.5 * shots)
	var scatter := 0.030 if band == 0 else 0.008
	var wander := 0.10 if band == 0 else 0.05
	for shot in int(turns * 0.5) * shots:
		var n := shot % shots
		var gain: float = hit[n] * random.randf_range(1.0 - wander, 1.0 + wander)
		if overrun: gain *= random.randf_range(0.9, 1.5) if random.randf() < 0.22 else random.randf_range(0.18, 0.42)
		var late: float = nature.uneven if n % 2 == 1 else 0.0
		# The loop begins in the quiet moment before a shot.
		var from := (shot + 0.03 + late + random.randf_range(-scatter, scatter)) * spacing + PERIOD
		var at := floori(from)
		var part := from - at
		var fall := gas * gain
		for i in range(1, length):
			out[(at + i) % PERIOD] += gain * (pulse[i] + (pulse[i - 1] - pulse[i]) * part) + fall * random.randf_range(-0.5, 0.5)
			fall -= fall * gas_fall
	_level(out)
	# The pipes ring beside the direct sound. With the throttle open the air box sings too.
	var dry := out.duplicate()
	for i in PERIOD: out[i] *= [0.75, 0.62, 0.5, 0.30, 0.55][band]
	var pipes: Array = nature.pipes.duplicate()
	if intake: pipes = [[nature.intake, 2.6, 3.0], [nature.intake * 2.1, 1.2, 4.0], pipes[2]]
	elif overrun: pipes = [[pipes[0][0] * 0.9, pipes[0][1] * 0.6, 2.0], [pipes[1][0] * 0.8, pipes[1][1] * 1.6, 3.0], [pipes[2][0] * 0.8, pipes[2][1] * 1.2, 2.5]]
	for k in pipes.size():
		_ring(dry, out, pipes[k][0], pipes[k][1] * (1.0 + 0.16 * (band - 1) * k if band < 3 else 1.0), pipes[k][2])
	# An open pipe end radiates the edges and not the bass.
	var open: float = nature.open * (0.8 if overrun else 1.0)
	var last := out[PERIOD - 1]
	for i in PERIOD:
		var now := out[i]
		out[i] = now - open * last
		last = now
	# Lift what lies above about 700 Hz. A phone's speaker plays hardly anything below
	# 300 Hz, so an engine that is all bass would vanish there.
	var presence := 0.7 + 1.5 * open
	var bassline := 0.0
	for i in range(PERIOD - 400, PERIOD): bassline += (out[i] - bassline) * 0.17
	for i in PERIOD:
		bassline += (out[i] - bassline) * 0.17
		out[i] += presence * (out[i] - bassline)
	_level(out)
	var drive: float = nature.grit * (1.25 if intake else 1.0)
	var beats: Array = nature.beat
	var bass := 0.35 if intake else 1.0
	for i in PERIOD:
		var s := out[i]
		var crank := TAU * turns * i / PERIOD
		for beat: Array in beats: s += bass * beat[1] * 1.6 * sin(crank * beat[0] + beat[0])
		out[i] = s / (1.0 + drive * absf(s))
	_level(out)
	return pack(out)


## Take out the constant part and bring the loudness to one.
static func _level(samples: PackedFloat32Array) -> void:
	var middle := 0.0
	for s in samples: middle += s
	middle /= samples.size()
	var energy := 0.0
	for s in samples: energy += (s - middle) * (s - middle)
	var gain := 1.0 / maxf(0.00001, sqrt(energy / samples.size()))
	for i in samples.size(): samples[i] = (samples[i] - middle) * gain


## Add one resonance of "from" to "into". The first round only fills the filter.
static func _ring(from: PackedFloat32Array, into: PackedFloat32Array, hz: float, gain: float, sharp: float) -> void:
	var w := TAU * hz / RATE
	var alpha := sin(w) / (2.0 * sharp)
	var b := alpha / (1.0 + alpha) * gain
	var a1 := -2.0 * cos(w) / (1.0 + alpha)
	var a2 := (1.0 - alpha) / (1.0 + alpha)
	var size := from.size()
	var x1 := 0.0
	var x2 := 0.0
	var y1 := 0.0
	var y2 := 0.0
	for i in range(maxi(0, size - 2400), size * 2):
		var x := from[i % size]
		var y := b * (x - x2) - a1 * y1 - a2 * y2
		x2 = x1
		x1 = x
		y2 = y1
		y1 = y
		if i >= size: into[i - size] += y


## Electric drive: motor orders and an inverter tone instead of explosions.
static func _motor(turns: int, band: int) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(PERIOD)
	for i in PERIOD:
		var phase := TAU * turns * i / PERIOD
		var slow := TAU * i / PERIOD
		if band == 3:
			# Under torque the inverter adds a rising pair of close sidebands.
			out[i] = 0.42 * sin(phase * 12.0 + 0.6 * sin(slow * 3.0)) + 0.23 * sin(phase * 18.0 + 0.5 * sin(slow * 5.0))
		else:
			out[i] = 0.5 * sin(phase * 2.0) + 0.34 * sin(phase * 6.0 + 0.4 * sin(slow)) + 0.20 * sin(phase * 9.0 + 0.3 * sin(slow * 2.0))
			if band > 0: out[i] += 0.10 * sin(phase * 12.0 + sin(slow * 3.0))
	return out


## Ambience loops. The last half second fades into the first, so none of them clicks.
static func ambience(kind: String, seconds: float) -> AudioStreamWAV:
	var random := RandomNumberGenerator.new()
	random.seed = hash(kind)
	var size := int(seconds * RATE)
	var fade := RATE / 2
	var raw := PackedFloat32Array()
	raw.resize(size + fade)
	var a := 0.0
	var b := 0.0
	var c := 0.0
	# Birds, crickets and distant cars are scheduled ahead of time.
	var calls: Array = []
	match kind:
		"birds":
			for i in int(seconds * 1.6): calls.append([random.randi_range(0, size - 9000), random.randf_range(2300.0, 4600.0), random.randi_range(2, 5), random.randf_range(0.10, 0.34)])
		"gulls":
			for i in int(seconds * 0.7): calls.append([random.randi_range(0, size - 9000), random.randf_range(1150.0, 1500.0), random.randi_range(2, 4), random.randf_range(0.10, 0.26)])
		"rain":
			for i in int(seconds * 260.0): calls.append([random.randi_range(0, size - 400), random.randf_range(900.0, 4200.0), 1, random.randf_range(0.05, 0.5)])
		"city":
			for i in 5: calls.append([random.randi_range(0, size), random.randf_range(90.0, 150.0), random.randf_range(0.7, 1.5), random.randf_range(0.2, 0.5)])
	for i in raw.size():
		var t := float(i) / RATE
		var noise := random.randf_range(-1.0, 1.0)
		var s := 0.0
		match kind:
			"sea": # two swells of different length, foam on the crest
				a = lerpf(a, noise, 0.02)
				b = lerpf(b, noise, 0.25)
				var swell := pow(0.5 + 0.5 * sin(TAU * t / (seconds * 0.5)), 2.0)
				var second := pow(0.5 + 0.5 * sin(TAU * t / seconds + 2.0), 3.0)
				s = a * (1.2 + 2.6 * swell) + (b - a) * (0.05 + 0.42 * swell * swell + 0.24 * second)
			"city":
				a = lerpf(a, noise, 0.012)
				b = lerpf(b, noise, 0.07)
				s = a * 3.2 + b * 0.28 + 0.05 * sin(TAU * 100.0 * t)
				for car: Array in calls: # a car passing far away
					var u: float = (t - float(car[0]) / RATE) / car[2]
					if absf(u) < 2.0: s += b * car[3] * exp(-u * u * 3.0) * 2.0
			"wind":
				a = lerpf(a, noise, 0.03 + 0.02 * sin(TAU * t / seconds))
				b = lerpf(b, a, 0.2)
				s = b * (2.2 + 1.3 * sin(TAU * t * 2.0 / seconds) + 0.6 * sin(TAU * t * 5.0 / seconds))
			"night": # two crickets a little out of step
				var one := maxf(0.0, sin(TAU * t * 14.0)) * float(fmod(t, 0.9) < 0.42)
				var two := maxf(0.0, sin(TAU * t * 17.0)) * float(fmod(t + 0.37, 1.3) < 0.5)
				a = lerpf(a, noise, 0.05)
				s = 0.30 * one * sin(TAU * 4210.0 * t) + 0.18 * two * sin(TAU * 4760.0 * t) + a * 0.22
			"birds":
				a = lerpf(a, noise, 0.06)
				s = a * 0.30
			"gulls": # halyards against a mast and water under a quay
				a = lerpf(a, noise, 0.03)
				b = lerpf(b, noise, 0.16)
				var lap := pow(0.5 + 0.5 * sin(TAU * t * 4.0 / seconds), 4.0)
				var ring := fmod(t + 0.3 * sin(TAU * t / seconds), 1.75)
				s = a * 0.5 + (b - a) * 0.30 * lap + 0.05 * exp(-ring * 16.0) * sin(TAU * 1830.0 * ring)
			"hills": # gusts move through the trees; the rocks answer with a faint whistle
				a = lerpf(a, noise, 0.10)
				b = lerpf(b, noise, 0.28)
				c = lerpf(c, noise, 0.012)
				var gust := 0.5 + 0.3 * sin(TAU * t / seconds) + 0.2 * sin(TAU * t * 3.0 / seconds + 1.0)
				s = (b - a) * (0.2 + 1.3 * gust * gust) + c * 2.2 * gust
				s += 0.035 * gust * gust * sin(TAU * 611.0 * t + 5.0 * sin(TAU * t * 2.0 / seconds))
			"rain":
				a = lerpf(a, noise, 0.10)
				b = lerpf(b, noise, 0.55)
				s = (b - a) * 0.34 + a * 0.18
		raw[i] = s
	if kind == "birds":
		for call: Array in calls:
			for note: int in call[2]:
				var start: int = call[0] + note * 2300
				for i in 1500:
					if start + i >= raw.size(): break
					var u := i / 1500.0
					raw[start + i] += call[3] * sin(PI * u) * sin(TAU * i * (call[1] * (1.0 + 0.18 * sin(PI * u * 2.0 + note))) / RATE)
	elif kind == "gulls":
		for call: Array in calls: # a falling, slightly hoarse cry
			for note: int in call[2]:
				var start: int = call[0] + note * 7600
				var phase := 0.0
				for i in 5200:
					if start + i >= raw.size(): break
					var u := i / 5200.0
					phase += TAU * call[1] * (1.0 + 0.35 * sin(PI * minf(1.0, u * 1.6)) - 0.25 * u) / RATE
					raw[start + i] += call[3] * sin(PI * u) * (sin(phase) + 0.5 * sin(2.0 * phase) + 0.3 * sin(3.0 * phase)) * (1.0 + 0.3 * sin(TAU * i * 62.0 / RATE)) * 0.6
	elif kind == "rain":
		for call: Array in calls: # single drops
			for i in 220:
				raw[call[0] + i] += call[3] * exp(-i / 34.0) * sin(TAU * i * call[1] / RATE) * minf(1.0, i / 6.0)
	var out := raw.slice(0, size)
	for i in fade:
		var k := float(i) / fade
		out[i] = raw[i] * sqrt(k) + raw[size + i] * sqrt(1.0 - k)
	return pack(out, RATE, true, 0.16)


## A strike: the crack when near, then a long uneven roll.
static func thunder(near: bool) -> AudioStreamWAV:
	var random := RandomNumberGenerator.new()
	random.seed = 90 if near else 91
	var seconds := 3.6 if near else 4.8
	var out := PackedFloat32Array()
	out.resize(int(seconds * RATE))
	var a := 0.0
	var b := 0.0
	var c := 0.0
	var gust := 1.0
	for i in out.size():
		var t := float(i) / RATE
		var noise := random.randf_range(-1.0, 1.0)
		if i % 2400 == 0: gust = random.randf_range(0.35, 1.0)
		c = lerpf(c, gust, 0.0009)
		a = lerpf(a, noise, 0.014)
		b = lerpf(b, noise, 0.12)
		out[i] = a * 7.0 * c * minf(1.0, t * (30.0 if near else 1.6)) * exp(-t * 0.8)
		if near: out[i] += (noise * 0.35 + b * 1.4) * exp(-t * 9.0)
		out[i] *= minf(1.0, (seconds - t) * 2.0) * minf(1.0, i / 60.0)
	return pack(out, RATE, false, 0.22)
