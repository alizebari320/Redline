extends "res://core/module.gd"
## The car radio: four stations of original music. The next song is rendered on a
## worker thread while one plays. Stations keep running while you listen elsewhere.

const Composer = preload("res://audio/composer.gd")
const KEEP := 3 # songs held in memory besides the one being written

## Set by tests; without a sound device nothing is rendered.
var forced := false

var _player := AudioStreamPlayer.new()
var _songs := {} # station: {stream, title, started (seconds of listening time)}
var _next := {} # {station, stream, title}
var _order: Array[int] = [] # least recently heard first
var _job: Composer
var _song: Array = [null] # what the background job hands back
var _task := -1
var _job_station := -1
var _count := {}
var _clock := 0.0
var _station := -1
var _duck := 1.0
var _announce := false


func setup(owner) -> void:
	super(owner)
	_player.bus = "Music"
	_player.volume_linear = 0.0
	add_child(_player)
	_player.finished.connect(_song_over)
	settings_changed(game.profile.settings)


func _exit_tree() -> void:
	if _task >= 0:
		_job.cancelled = true
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


func audible() -> bool:
	return forced or AudioServer.get_driver_name() != "Dummy"


func settings_changed(settings: Dictionary) -> void:
	tune(int(settings.radio) - 1)


## -1 turns the radio off.
func tune(station: int) -> void:
	if station == _station:
		return
	_station = station
	_player.stop()
	if station < 0 or not audible():
		return
	if _songs.has(station):
		_play(station)
	elif _next.get("station") == station:
		_take_next()


func _play(station: int) -> void:
	var song: Dictionary = _songs[station]
	_order.erase(station)
	_order.append(station)
	var at: float = _clock - song.started
	if at >= song.stream.get_length() - 1.0:
		_songs.erase(station) # it ended while another station was on
		return
	_player.stream = song.stream
	_player.play(at)
	_player.stream_paused = false
	if _announce:
		_announce = false
		game.toast("%s   /   %s" % [Composer.STATIONS[station].name, song.title], 3.2)


func _take_next() -> void:
	_next.started = _clock
	_songs[_next.station] = _next
	_next = {}
	while _songs.size() > KEEP:
		_songs.erase(_order.pop_front())
	_play(_station)


func _song_over() -> void:
	_songs.erase(_station)
	_order.erase(_station)
	if _next.get("station") == _station and _station >= 0:
		_take_next()


func action(name: String) -> bool:
	if name != "radio":
		return false
	_announce = true
	game.change_setting("radio", 1)
	if _station < 0:
		_announce = false
		game.toast("Radio off")
	elif _announce:
		game.toast("%s   /   tuning in" % Composer.STATIONS[_station].name)
	return true


## What is playing, or "".
func now_playing() -> String:
	return "%s   /   %s" % [Composer.STATIONS[_station].name, _songs[_station].title] if _station >= 0 and _songs.has(_station) else ""


func _work() -> void:
	if _task >= 0:
		if not WorkerThreadPool.is_task_completed(_task):
			return
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
		var stream: Variant = _song[0]
		if stream != null and _job_station == _station:
			_next = {"station": _job_station, "stream": stream, "title": _job.title}
			if not _player.playing:
				_take_next()
		_job = null
	elif _station >= 0 and audible() and _next.get("station") != _station:
		_next = {}
		_count[_station] = int(_count.get(_station, randi() % 1000)) + 1
		_job = Composer.new()
		_job_station = _station
		var job := _job
		var station := _station
		var number: int = _count[_station]
		var song := [null] # stays null when the job is cancelled
		_song = song
		_task = WorkerThreadPool.add_task(func(): song[0] = job.render(station, number), false, "radio")


func frame(dt: float) -> void:
	_clock += dt
	if _task >= 0 and _job_station != _station:
		_job.cancelled = true
	_work()
	if not _player.playing:
		return
	# Quieter under speech and in menus, almost silent while paused.
	var level := 0.62
	match game.game_state:
		"drive", "countdown": level = 0.85
		"pause", "photo": level = 0.22
	var career = game.module("career")
	if career and career._subtitle_time > 0.0 and game.game_state == "drive":
		level *= 0.4
	if game.countdown > 0.0 and game.game_state == "countdown":
		level *= 0.6
	_duck = move_toward(_duck, level, dt * (3.0 if level < _duck else 0.9))
	_player.volume_linear = _duck
