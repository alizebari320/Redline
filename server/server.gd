extends Node
## Headless dedicated server. Start it with server/redline-server; see SERVER.md.
## It runs the same room as a game hosted from the menu and keeps no accounts.

const P = preload("res://net/protocol.gd")
const Room = preload("res://net/room.gd")
const Transport = preload("res://net/enet_server.gd")
const Discovery = preload("res://net/discovery.gd")
const Course = preload("res://net/course.gd")
const Options = preload("res://server/options.gd")
const Log = preload("res://server/log.gd")
const REPORT_SECONDS := 900.0

var options := Options.new()
var log_ := Log.new()
var room: Room
var transport: Transport
var beacon: Discovery.Beacon

var _roads
var _report := REPORT_SECONDS
var _look := 0.0
var _busy := 0.0 # seconds of work since the last report
var _worst := 0.0


func _ready() -> void:
	set_process(false)
	var code := begin(OS.get_cmdline_user_args())
	if code != 0 or room == null:
		get_tree().quit(code)


## Returns the exit code when the server does not start: 0 after --help and the like.
func begin(arguments: PackedStringArray) -> int:
	if not options.parse(arguments):
		printerr("redline-server: ", options.error)
		return 2
	match options.show:
		"help": print(Options.help())
		"list": print(Options.list())
		"version": print("%s, protocol %d" % [ProjectSettings.get_setting("application/config/version"), P.VERSION])
	if options.show:
		return 0
	if options.check_only:
		print("The configuration is valid.")
		return 0
	var v := options.values
	if not log_.open(v.log):
		printerr("redline-server: cannot write the log ", v.log)
		return 1
	_roads = load("res://roads.gd").new()
	add_child(_roads)
	_roads.setup()
	room = Room.new()
	room.name = v.name
	room.password = v.password
	room.admin_password = v.admin_password
	room.private_only = not v.public
	room.rules = options.rules()
	room.auto_start = true
	room.min_players = v.min_players
	room.leader_control = v.player_control
	room.rate = v.tick_rate
	room.on_log = log_.say
	room.on_bans = _save_bans
	if not _load_bans():
		printerr("redline-server: cannot use the ban list ", v.bans)
		room = null
		return 1
	transport = Transport.new()
	if transport.listen(v.bind, v.port, P.MAX_PLAYERS + 16, P.CHANNELS) != OK:
		printerr("redline-server: cannot listen on %s port %d. Is another server running?" % [v.bind, v.port])
		room = null
		return 1
	room.setup(_roads, transport)
	if v.discovery:
		beacon = Discovery.Beacon.new()
		if not beacon.start(v.bind):
			log_.say("Discovery is off: its ports are in use", true)
			beacon = null
	log_.say("Version %s, protocol %d. Listening on %s UDP %d as \"%s\"" % [ProjectSettings.get_setting("application/config/version"), P.VERSION, v.bind, transport.port, v.name], true)
	log_.say("%s, up to %d players, %s, %s" % [P.MODE_TITLES[v.mode] + ("" if v.mode == "roam" else " on " + Course.TRACKS[room.rules.track].title), v.max_players,
		"password needed" if v.password else "no password", "open to the internet" if v.public else "private networks only"], true)
	if v.public and not v.password:
		log_.say("Warning: anyone who can reach this port can join", true)
	set_process(true)
	return 0


func _process(dt: float) -> void:
	var began := Time.get_ticks_usec()
	room.step(dt)
	if beacon:
		beacon.poll(room, transport.port)
	var took := (Time.get_ticks_usec() - began) / 1e6
	_busy += took
	_worst = maxf(_worst, took)
	# Wake often enough for smooth 60 Hz input, and seldom while nobody is connected.
	Engine.max_fps = 240 if not room.players.is_empty() else 30
	_report -= dt
	if _report <= 0.0:
		report()
	_look -= dt
	if _look <= 0.0:
		_look = 0.25
		if options.stop_file and FileAccess.file_exists(options.stop_file):
			stop()


func report() -> void:
	var seconds := maxf(1.0, REPORT_SECONDS - _report)
	log_.say("%d players, %.1f kB/s in, %.1f kB/s out, %.1f %% of one core, longest step %.1f ms, %d MB" % [room.players.size(), transport.bytes_in / seconds / 1000.0,
		transport.bytes_out / seconds / 1000.0, _busy / seconds * 100.0, _worst * 1000.0, OS.get_static_memory_usage() / 1048576], true)
	transport.bytes_in = 0
	transport.bytes_out = 0
	_busy = 0.0
	_worst = 0.0
	_report = REPORT_SECONDS


## Tell the players, close the socket, finish the log.
func stop() -> void:
	if room == null:
		return
	set_process(false)
	report()
	room.close()
	room = null
	if beacon:
		beacon.stop()
	log_.say("Stopped", true)
	if is_inside_tree() and get_tree().current_scene == self:
		get_tree().quit(0)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		stop()


func _load_bans() -> bool:
	var path: String = options.values.bans
	if path.is_empty() or not FileAccess.file_exists(path):
		return true
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() > Options.MAX_FILE:
		return false
	for line: String in file.get_as_text().split("\n"):
		var address := line.get_slice("#", 0).strip_edges()
		if address.is_valid_ip_address() and room.bans.size() < Room.BAN_LIMIT:
			room.bans.append(address)
	return true


func _save_bans(bans: Array) -> void:
	if options.values.bans.is_empty():
		return
	var file := FileAccess.open(options.values.bans, FileAccess.WRITE)
	if file == null:
		log_.say("Cannot save the ban list", true)
		return
	file.store_string("# Banned addresses, one per line\n" + "\n".join(PackedStringArray(bans)) + "\n")
