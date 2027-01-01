extends "res://core/module.gd"
## The world around the car: sea, city, wind, birds, crickets and thunder, chosen by
## place, height, time and weather. Also tells the engine sound which car it is.

const Buses = preload("res://core/audio_buses.gd")
const Synth = preload("res://audio/synth.gd")
## Loop: [seconds, gain]
const LAYERS := {"sea": [8.0, 0.85], "city": [7.0, 0.62], "wind": [6.0, 0.8], "night": [5.0, 0.30], "birds": [7.0, 0.42],
	"hills": [8.0, 0.62], "gulls": [9.0, 0.45], "rain": [5.0, 0.60]}
const Plan = preload("res://world/plan.gd")
## How built up each look of the land sounds, in the order of world/plan.gd.
const BUILT := [1.0, 0.75, 0.45, 0.9, 0.5, 0.5, 0.08, 0.0, 0.05, 0.05]

var _players := {}
var _levels := {}
var _thunder: AudioStreamPlayer
var _strikes: Array = [] # [seconds left, near]
var _claps := {}
var _task := -1
var _ready_streams := {}
var _echo := 0.0
var _cabin := 0.0
var _here := {} # what the map says about this spot, looked up four times a second
var _look_in := 0.0


func setup(owner) -> void:
	super(owner)
	for kind: String in LAYERS:
		var player := AudioStreamPlayer.new()
		player.bus = "Ambient"
		player.volume_linear = 0.0
		add_child(player)
		_players[kind] = player
		_levels[kind] = 0.0
	_thunder = AudioStreamPlayer.new()
	_thunder.bus = "Ambient"
	add_child(_thunder)
	if game.climate.has_signal("lightning"):
		game.climate.lightning.connect(strike)
	if AudioServer.get_driver_name() != "Dummy":
		start()


## Render the loops in the background; each fades in when it is ready.
func start() -> void:
	if _task >= 0 or not _ready_streams.is_empty():
		return
	var out := _ready_streams
	_task = WorkerThreadPool.add_task(func():
		var made := {}
		for kind: String in LAYERS: made[kind] = Synth.ambience(kind, LAYERS[kind][0])
		made.near = Synth.thunder(true)
		made.far = Synth.thunder(false)
		out.merge(made), false, "ambience")


func _exit_tree() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


func reset_drive() -> void:
	game.effects._sound.set_car(game.player.sim.spec, game.profile.cars[game.player.car_id])
	_strikes.clear()


func strike(delay: float) -> void:
	_strikes.append([delay, delay < 1.6])


## How present each layer should be at a point, 0..1.
static func levels(place: String, height: float, coast: float, night: float, wet: float, speed: float, look := -1, rain := 0.0) -> Dictionary:
	var high := clampf(height / 30.0, 0.0, 1.0)
	var built := 1.0 if place in ["Port Azure", "Eastside", "North Heights"] else 0.45
	if look >= 0 and built < 1.0: built = BUILT[look]
	var wild := 1.0 if look in [Plan.ALPINE, Plan.FOREST] else (0.5 if look == Plan.DESERT else 0.0)
	var calm := 1.0 - 0.6 * clampf(speed / 160.0, 0.0, 1.0)
	return {
		"sea": clampf(1.0 - coast / 190.0, 0.0, 1.0) * (1.0 - high) * calm,
		"city": built * (1.0 - high) * (1.0 - 0.35 * night) * calm,
		"wind": (0.12 + 0.88 * high + 0.25 * wet) * 0.8,
		"night": night * (1.0 - wet) * (0.45 + 0.55 * high) * (1.0 if built < 1.0 or high > 0.2 else 0.3) * calm,
		"birds": (1.0 - night) * (1.0 - wet) * (0.35 + 0.65 * maxf(high, 1.0 - built)) * calm,
		"hills": wild * (0.45 + 0.55 * high) * calm,
		"gulls": clampf(1.0 - coast / 140.0, 0.0, 1.0) * (1.0 - high) * (1.0 - 0.9 * night) * (1.0 - rain) * (1.0 if look in [Plan.PORT, Plan.BEACH] else 0.6) * calm,
		"rain": sqrt(rain) * (1.0 - 0.3 * clampf(speed / 160.0, 0.0, 1.0)),
	}


func frame(dt: float) -> void:
	if _task >= 0 and WorkerThreadPool.is_task_completed(_task):
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
		for kind: String in LAYERS:
			_players[kind].stream = _ready_streams[kind]
	var inside: bool = game.game_state in ["drive", "countdown"] and game.player.sim.segment >= 0 and game.roads.in_tunnel(game.player.sim.segment)
	var echo := move_toward(_echo, float(inside), dt * 3.0)
	if echo != _echo:
		_echo = echo
		Buses.echo(echo)
	var grip: Variant = game.player.sim.get("surface")
	var sound = game.effects._sound
	sound.rough = clampf((0.94 - grip) * 3.5, 0.0, 1.0) if grip is float else 0.0
	sound.rain = 0.0 if inside else float(game.climate.rain)
	# A voice or a navigation tone is heard over the engine.
	var voice := AudioServer.get_bus_index("Voice")
	sound.talking = AudioServer.get_bus_peak_volume_left_db(voice, 0) > -42.0 and not AudioServer.is_bus_mute(voice)
	var seat := move_toward(_cabin, float(game.game_state in ["drive", "countdown"] and game.camera.last_view == 1 and not game.camera.last_rear), dt * 6.0)
	if seat != _cabin:
		_cabin = seat
		Buses.cabin(seat)
	if _task >= 0 or _ready_streams.is_empty():
		return
	var pos: Vector2 = game.player.pos
	var state: String = game.game_state
	var share := 0.0 if state in ["pause", "replay"] else (1.0 if state in ["drive", "countdown", "photo"] else 0.55)
	_look_in -= dt
	if _look_in <= 0.0:
		_look_in = 0.25
		_here = {"place": game.roads.district(pos), "height": game.roads.altitude(pos), "coast": _coast(pos), "look": Plan.style(pos)}
	var wanted := levels(_here.place, _here.height, _here.coast, game.climate.night, game.climate.wet, game.player.speed, _here.look, sound.rain)
	for kind: String in LAYERS:
		var player: AudioStreamPlayer = _players[kind]
		_levels[kind] = move_toward(_levels[kind], wanted[kind] * share, dt * (2.5 if share == 0.0 else 0.5))
		var level: float = _levels[kind] * LAYERS[kind][1]
		player.volume_linear = level
		if level > 0.004 and not player.playing: player.play(randf() * 3.0)
		elif level <= 0.0 and player.playing: player.stop()
	if share == 0.0:
		return
	for bolt: Array in _strikes.duplicate():
		bolt[0] -= dt
		if bolt[0] <= 0.0:
			_strikes.erase(bolt)
			_thunder.stream = _ready_streams["near" if bolt[1] else "far"]
			_thunder.volume_linear = 0.9 if bolt[1] else 0.6
			_thunder.pitch_scale = randf_range(0.88, 1.08)
			_thunder.play()


## Metres from the nearest shore.
static func _coast(p: Vector2) -> float:
	var nearest := 1000.0
	var n := Plan.COAST.size()
	for i in n:
		nearest = minf(nearest, p.distance_to(Geometry2D.get_closest_point_to_segment(p, Plan.COAST[i], Plan.COAST[(i + 1) % n])))
	return nearest
