extends RefCounted
## Sample synthesis for engines, ambience and weather. Every function is pure and
## uses its own random generator, so it can run on a worker thread.

const RATE := 24000
const PERIOD := 7680 # 0.32 s; whole four-stroke cycles at each band speed close the loop
const BANDS := [1500.0, 3750.0, 7500.0]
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


## How strongly each cylinder fires. Uneven engines beat at half their firing order.
static func firing(cylinders: int, pitch: float) -> PackedFloat32Array:
	match cylinders:
		3: return PackedFloat32Array([1.0, 0.86, 0.93])
		4: return PackedFloat32Array([1.0, 0.88, 0.96, 0.84])
		5: return PackedFloat32Array([1.0, 0.70, 0.92, 0.76, 0.86])
		6: return PackedFloat32Array([1.0, 0.94, 0.97, 0.91, 0.99, 0.93])
		8: # A slow cross-plane V8 burbles; a quick flat-plane one screams evenly.
			return PackedFloat32Array([1.0, 0.52, 0.94, 0.88, 0.48, 1.0, 0.60, 0.90]) if pitch < 0.9 else PackedFloat32Array([1.0, 0.9, 0.97, 0.88, 1.0, 0.91, 0.96, 0.89])
	var out := PackedFloat32Array()
	for i in maxi(2, cylinders): out.append(0.94 + 0.06 * cos(i * 2.1))
	return out


## One engine loop. band 0..2 is the speed range, 3 the harsh layer heard under load.
static func engine(cylinders: int, pitch: float, band: int, seed_value := 71) -> AudioStreamWAV:
	var speed: float = BANDS[mini(band, 2)] if band < 3 else BANDS[1]
	var turns := roundi(speed * PERIOD / (RATE * 60.0))
	if cylinders <= 0:
		return pack(_motor(turns, band))
	var random := RandomNumberGenerator.new()
	random.seed = seed_value + cylinders * 13 + band
	var power := firing(cylinders, pitch)
	var harsh := band == 3
	# One exhaust pulse: a low thump, a pipe resonance and a short crack.
	var low := TAU * (118.0 if cylinders == 8 and pitch < 0.9 else 90.0 + 15.0 * cylinders) * pitch / RATE
	var pipe := TAU * (310.0 + 14.0 * cylinders) * pitch / RATE
	var crack := TAU * 1230.0 * pitch / RATE
	var spacing := PERIOD / (turns * cylinders * 0.5)
	var length := clampi(int(spacing * 5.0), 220, 700)
	var pulse := PackedFloat32Array()
	pulse.resize(length)
	var smooth := 0.0
	for i in length:
		smooth = lerpf(smooth, random.randf_range(-1.0, 1.0), 0.45)
		var body := exp(-i / 230.0) * sin(low * i) + 0.62 * exp(-i / 120.0) * sin(pipe * i + 0.5)
		var edge := exp(-i / 46.0) * (0.5 * sin(crack * i) + smooth * 0.9)
		pulse[i] = (body * 0.35 + edge * 1.1 if harsh else body + edge * (0.16 + 0.10 * band)) * minf(1.0, i / 6.0) * minf(1.0, (length - i) / 40.0)
	var out := PackedFloat32Array()
	out.resize(PERIOD)
	for shot in turns * cylinders / 2:
		var gain := power[shot % cylinders] * random.randf_range(0.93, 1.07)
		var at := int(shot * spacing + random.randf_range(-0.02, 0.02) * spacing + PERIOD) % PERIOD
		for i in length:
			out[(at + i) % PERIOD] += pulse[i] * gain
	# Intake noise that breathes with the crank.
	smooth = 0.0
	for i in PERIOD:
		smooth = lerpf(smooth, random.randf_range(-1.0, 1.0), 0.3)
		out[i] += smooth * (0.05 if not harsh else 0.16) * (1.0 + 0.7 * sin(TAU * turns * i / PERIOD)) * minf(1.0, minf(i, PERIOD - i) / 50.0)
	return pack(out)


## Electric drive: motor orders and an inverter tone instead of explosions.
static func _motor(turns: int, band: int) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(PERIOD)
	for i in PERIOD:
		var phase := TAU * turns * i / PERIOD
		var slow := TAU * i / PERIOD
		out[i] = 0.5 * sin(phase * 2.0) + 0.34 * sin(phase * 6.0 + 0.4 * sin(slow)) + 0.20 * sin(phase * 9.0 + 0.3 * sin(slow * 2.0))
		if band != 0: out[i] += 0.13 * sin(phase * 12.0) + 0.07 * sin(phase * 18.0 + sin(slow * 3.0))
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
		raw[i] = s
	if kind == "birds":
		for call: Array in calls:
			for note: int in call[2]:
				var start: int = call[0] + note * 2300
				for i in 1500:
					if start + i >= raw.size(): break
					var u := i / 1500.0
					raw[start + i] += call[3] * sin(PI * u) * sin(TAU * i * (call[1] * (1.0 + 0.18 * sin(PI * u * 2.0 + note))) / RATE)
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
