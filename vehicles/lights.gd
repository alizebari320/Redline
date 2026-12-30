extends "res://core/module.gd"
## Everything on the stalks: high beams, turn signals, hazards, reversing lamps,
## horn, wipers and the cabin light. Lamps are cut from the car's own lens panels,
## so every body made with car_mesh.gd works without extra data.

## Asphalt reflects only a tenth of the light, so beams are strong.
const Panels = preload("res://car_mesh.gd")
const BLINK := 0.36 # seconds on, and seconds off
const RATE := 24000
const LOW_BEAM := 15.0
const HIGH_BEAM := 27.0
const WIPER_MODES := ["auto", "off", "on"]
const AMBER := Color(1.7, 0.72, 0.10)

## -1 left, 1 right, 2 hazards
var signals := 0
var blinking := false # the lamps are lit in this phase
var high := false
var honking := false
var wiper_mode := 0
var wiper := 0.0 # position of the blades, 0 parked .. 1 far end
var wiping := false
var dome := 0.0 # cabin light
var lamps_left := 1.0 # share of the head lamps that still work

var _body: Node3D
var _lamps := {} # left, right, reverse, high: MeshInstance3D
var _materials := {}
var _lens_count := 0
var _reverse_light := OmniLight3D.new()
var _horn := AudioStreamPlayer.new()
var _tick := AudioStreamPlayer.new()
var _horn_hold := 0.0
var _phase := 0.0
var _turned := false
var _flash := 0.0
var _wipe := 0.0
var _rest := 0.0


func setup(owner) -> void:
	super(owner)
	for key: String in ["left", "right", "reverse", "high"]:
		var look := StandardMaterial3D.new()
		look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		look.cull_mode = BaseMaterial3D.CULL_DISABLED
		look.albedo_color = {"reverse": Color(1.35, 1.4, 1.45), "high": Color(1.7, 1.8, 1.95)}.get(key, AMBER)
		_materials[key] = look
	_reverse_light.light_color = Color("f2f6ff")
	_reverse_light.omni_range = 5.0
	_reverse_light.light_energy = 0.9
	_reverse_light.shadow_enabled = false
	_reverse_light.visible = false
	game.player.add_child(_reverse_light)
	_horn.stream = _horn_sound()
	_horn.bus = "Effects"
	add_child(_horn)
	_tick.stream = _tick_sound()
	_tick.bus = "Effects"
	_tick.volume_db = -15.0
	add_child(_tick)


func reset_drive() -> void:
	signals = 0
	high = false
	blinking = false
	_phase = 0.0
	_flash = 0.0
	_wipe = 0.0
	wiper = 0.0
	wiping = false
	_silence()


func state_changed(state: String) -> void:
	if state != "drive":
		_silence()


func _silence() -> void:
	honking = false
	_horn_hold = 0.0
	_horn.stop()


func action(name: String) -> bool:
	match name:
		"signal_left": _signal(-1)
		"signal_right": _signal(1)
		"hazards": _signal(2)
		"high_beam":
			if game.headlights.visible:
				high = not high
				game.toast("High beams on" if high else "Low beams")
			else:
				_flash = 0.35
		"horn":
			_horn_hold = 0.16
			return false # everyone may hear it
		"wipers":
			wiper_mode = (wiper_mode + 1) % 3
			game.toast("Wipers: " + WIPER_MODES[wiper_mode])
		_: return false
	return true


func _signal(which: int) -> void:
	signals = 0 if signals == which else which
	_phase = 0.0
	_turned = false


func drive_step(dt: float) -> void:
	var sim = game.player.sim
	# Horn: sounds for as long as it is held.
	_horn_hold = maxf(0.0, _horn_hold - dt)
	var press := Input.is_action_pressed("horn") or _horn_hold > 0.0
	if press != honking:
		honking = press
		if press:
			_horn.pitch_scale = clampf(sim.spec.voice_pitch, 0.7, 1.3)
			_horn.play()
			if game.traffic.has_method("honk"): game.traffic.honk(sim.pos)
		else:
			_horn.stop()
	# Signals cancel themselves once the wheel comes back from the turn.
	if signals == -1 or signals == 1:
		var turn: float = -sim.steer_input * signals
		if turn < -0.35: _turned = true
		elif _turned and turn > -0.06:
			signals = 0
	if signals != 0:
		var before := fmod(_phase, BLINK * 2.0) < BLINK
		_phase += dt
		var now := fmod(_phase, BLINK * 2.0) < BLINK
		blinking = now
		if before != now and game.profile.settings.camera == 1:
			_tick.pitch_scale = 1.0 if now else 0.86
			_tick.play()
	else:
		blinking = false
	_flash = maxf(0.0, _flash - dt)
	# Wipers.
	var rain: float = game.climate.wet
	wiping = wiper_mode == 2 or (wiper_mode == 0 and rain > 0.05)
	if wiping or _wipe > 0.0:
		_rest = maxf(0.0, _rest - dt)
		if _rest == 0.0:
			_wipe += dt * (1.05 if rain > 0.5 or wiper_mode == 2 else 0.8)
			if _wipe >= 1.0:
				_wipe = 0.0
				_rest = 0.0 if rain > 0.5 else 1.4
		wiper = 0.5 - 0.5 * cos(_wipe * TAU)
	var parked: bool = sim.speed < 1.0 and game.climate.night > 0.25
	dome = move_toward(dome, 1.0 if parked else 0.0, dt * (0.5 if parked else 1.6))


func frame(_dt: float) -> void:
	if game.body != _body:
		_body = game.body
		_lens_count = 0
		_rebuild()
	var sim = game.player.sim
	var beam: SpotLight3D = game.headlights
	var lit: bool = beam.visible
	var bright := (high and lit) or _flash > 0.0
	if _flash > 0.0:
		beam.visible = true
	beam.position.z = -sim.spec.half_length + 0.1
	beam.spot_range = (112.0 if bright else 72.0) * lerpf(0.45, 1.0, lamps_left)
	# The lamp has to win against street lighting, and less so against the sun.
	beam.light_energy = (HIGH_BEAM if bright else LOW_BEAM) * lerpf(0.4, 1.0, game.climate.night) * lerpf(0.25, 1.0, lamps_left)
	beam.spot_attenuation = 0.75
	beam.rotation.x = -0.045 if bright else -0.075
	_reverse_light.position = Vector3(0, 0.7, sim.spec.half_length + 0.25)
	_reverse_light.visible = sim.gear < 0 and game.game_state in ["drive", "pause", "photo"]
	if _lamps.is_empty():
		return
	_lamps.left.visible = blinking and signals in [-1, 2]
	_lamps.right.visible = blinking and signals in [1, 2]
	_lamps.reverse.visible = _reverse_light.visible
	_lamps.high.visible = bright


func hud(state: Dictionary) -> void:
	state.signals = signals
	state.signal_lit = blinking
	state.high_beam = high and game.headlights.visible


## Called by the condition module after dents change the coachwork.
func body_changed() -> void:
	_rebuild()


func _rebuild() -> void:
	for lamp in _lamps.values():
		if is_instance_valid(lamp): lamp.queue_free()
	_lamps.clear()
	if not is_instance_valid(_body) or not _body.get("shell"):
		return
	var arrays: Array = _body.shell.mesh.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var tags: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var picks := {"head": PackedInt32Array(), "tail": PackedInt32Array(), "amber": PackedInt32Array()}
	var tail_near := INF
	var tail_far := 0.0
	var head_far := 0.0
	for i in range(0, indices.size(), 3):
		var k := indices[i]
		var tag := roundi(tags[k].x)
		if tag < Panels.TAIL:
			continue
		var x := absf(points[k].x + points[indices[i + 1]].x + points[indices[i + 2]].x) / 3.0
		if tag == Panels.HEAD and points[k].z < 0.0:
			picks.head.append(i)
			head_far = maxf(head_far, x)
		elif tag == Panels.TAIL and points[k].z > 0.0:
			picks.tail.append(i)
			tail_near = minf(tail_near, x)
			tail_far = maxf(tail_far, x)
		elif tag in [Panels.LED, Panels.HEAD] and points[k].z < 0.0 and colors[k].r > 0.8 and colors[k].b < 0.4:
			picks.amber.append(i)
	_lens_count = maxi(_lens_count, picks.head.size())
	lamps_left = float(picks.head.size()) / _lens_count if _lens_count > 0 else 1.0
	var parts := {"left": PackedVector3Array(), "right": PackedVector3Array(), "reverse": PackedVector3Array(), "high": PackedVector3Array()}
	var add := func(key: String, i: int) -> void:
		for j in 3:
			var k := indices[i + j]
			parts[key].append(points[k] + normals[k] * 0.006)
	for i in picks.head:
		add.call("high", i)
	var fronts: PackedInt32Array = picks.amber if not picks.amber.is_empty() else picks.head
	for i in fronts:
		var x: float = points[indices[i]].x
		if fronts == picks.amber or absf(x) > head_far * 0.8:
			add.call("right" if x > 0.0 else "left", i)
	for i in picks.tail:
		var x: float = (points[indices[i]].x + points[indices[i + 1]].x + points[indices[i + 2]].x) / 3.0
		var place := inverse_lerp(tail_near, maxf(tail_near + 0.01, tail_far), absf(x))
		if place > 0.68: add.call("right" if x > 0.0 else "left", i)
		elif place < 0.34: add.call("reverse", i)
	for key: String in parts:
		var lamp := MeshInstance3D.new()
		lamp.name = key.capitalize() + "Lamp"
		lamp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		lamp.visible = false
		if not parts[key].is_empty():
			var data := []
			data.resize(Mesh.ARRAY_MAX)
			data[Mesh.ARRAY_VERTEX] = parts[key]
			var mesh := ArrayMesh.new()
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, data)
			mesh.surface_set_material(0, _materials[key])
			lamp.mesh = mesh
		_body.shell.add_child(lamp)
		_lamps[key] = lamp


# --- Sounds -----------------------------------------------------------------

static func _wav(samples: PackedFloat32Array, loop: bool) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(samples.size() * 2)
	for i in samples.size():
		data.encode_s16(i * 2, int(30000.0 * clampf(samples[i], -1.0, 1.0)))
	var sound := AudioStreamWAV.new()
	sound.format = AudioStreamWAV.FORMAT_16_BITS
	sound.mix_rate = RATE
	sound.data = data
	if loop:
		sound.loop_mode = AudioStreamWAV.LOOP_FORWARD
		sound.loop_end = samples.size()
	return sound


## Two trumpets a third apart. Whole periods in the loop, so it repeats cleanly.
static func _horn_sound() -> AudioStreamWAV:
	var samples := PackedFloat32Array()
	samples.resize(RATE / 4)
	for i in samples.size():
		var t := float(i) / RATE
		var low := TAU * 396.0 * t
		var tall := TAU * 500.0 * t
		var tone := 0.0
		for k in range(1, 8):
			tone += (sin(low * k) + 0.85 * sin(tall * k)) * [0.0, 0.62, 0.55, 0.42, 0.24, 0.18, 0.10, 0.06][k]
		samples[i] = tanh(tone * 0.9) * 0.62
	return _wav(samples, true)


static func _tick_sound() -> AudioStreamWAV:
	var samples := PackedFloat32Array()
	samples.resize(RATE / 40)
	for i in samples.size():
		var t := float(i) / RATE
		samples[i] = sin(TAU * 1900.0 * t) * exp(-t * 420.0) + 0.5 * sin(TAU * 760.0 * t) * exp(-t * 240.0)
	return _wav(samples, false)
