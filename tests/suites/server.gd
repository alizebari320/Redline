extends RefCounted
## Dedicated server: options, configuration file, log limits, and one whole life over
## 127.0.0.1. scripts/check-server.py starts it as a separate process.

const P = preload("res://net/protocol.gd")
const Options = preload("res://server/options.gd")
const Log = preload("res://server/log.gd")
const Server = preload("res://server/server.gd")
const Client = preload("res://net/client.gd")
const Link = preload("res://net/enet_client.gd")
const FOLDER := "user://server-test"


func run(t) -> void:
	DirAccess.make_dir_recursive_absolute(FOLDER)
	_options(t)
	_log(t)
	await _life(t)


func write(name: String, text: String) -> String:
	var path := ProjectSettings.globalize_path(FOLDER.path_join(name))
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	return path


func _options(t) -> void:
	var o := Options.new()
	t._check(o.parse([]) and o.values.bind == "127.0.0.1" and not o.values.public and not o.values.discovery, "the defaults stay on this computer")
	var path := write("a.cfg", "# comment\n[section]\nport = 30000\nname = \"My = server\"\nmode=race\r\nweather = heavy rain\npublic = yes\n")
	o = Options.new()
	t._check(o.parse(["--config", path, "--port=30001", "--max-players", "12", "--discovery", "--laps", "3"]), "file and command line parse " + o.error)
	t._check(o.values.port == 30001 and o.values.name == "My = server" and o.values.max_players == 12 and o.values.discovery and o.values.public, "the command line wins over the file")
	var rules := o.rules()
	t._check(P.MODES[rules.mode] == "race" and rules.laps == 3 and rules.weather == 6 and rules.max_players == 12, "rules follow the options")
	for bad: Array in [["--port", "80"], ["--port", "1e4"], ["--port"], ["--nothing", "1"], ["word"], ["--mode", "chess"], ["--public", "maybe"], ["--name", "x".repeat(30)],
			["--name", "a\nb"], ["--weather", "9"], ["--mode", "drag", "--track", "1"], ["--bind", "example"], ["--min-players", "9"], ["--config", "/nowhere"], ["--config", write("b.cfg", "port 5\n")], ["--config", write("c.cfg", "port = 27460\ntick_rate = 500\n")]]:
		o = Options.new()
		t._check(not o.parse(PackedStringArray(bad)) and not o.error.is_empty(), "refused: %s" % " ".join(bad).left(40).c_escape())
	t._check("line 2" in o.error, "mistakes name the line")
	o = Options.new()
	t._check(o.parse(["--config", "res://server/server.cfg"]), "the sample configuration is valid " + o.error)
	var sample := FileAccess.get_file_as_string("res://server/server.cfg")
	t._check(Options.TABLE.keys().all(func(key): return key + " =" in sample), "and lists every option")
	o = Options.new()
	t._check(o.parse(["--mode", "drag"]) and o.values.track == 4, "a mode picks a course that suits it")


func _log(t) -> void:
	var log_ := Log.new()
	log_.quiet = true
	t._check(log_.open(ProjectSettings.globalize_path(FOLDER + "/a.log")), "log opens")
	for i in 500: log_.say("line %d" % i)
	t._check(FileAccess.get_file_as_string(FOLDER + "/a.log").count("\n") < 80, "repeated messages are limited")
	for i in 14000: log_.say("x".repeat(400), true)
	var names := Array(DirAccess.get_files_at(FOLDER)).filter(func(n): return n.begins_with("a.log"))
	var total := 0
	for name in names: total += FileAccess.open(FOLDER.path_join(name), FileAccess.READ).get_length()
	t._check(names.size() == 3 and total < 3 * Log.MAX_SIZE + 2000, "the log rotates and stays below 3 MB")
	t._check(not Log.new().open("/nowhere/a.log"), "an impossible log path is noticed")


func _life(t) -> void:
	var finder := UDPServer.new()
	finder.listen(0, "127.0.0.1")
	var port := finder.get_local_port()
	finder.stop()
	var bans := ProjectSettings.globalize_path(FOLDER + "/bans.txt")
	var arguments := ["--port", str(port), "--password", "pw", "--admin-password", "boss", "--bans", bans, "--name", "Test", "--mode", "race", "--min-players", "1"]
	var server := Server.new()
	server.log_.quiet = true
	t._check(server.begin(arguments) == 0 and server.room != null, "the server starts")
	var client := Client.new(t.roads, Link.new())
	client.open("127.0.0.1", port, "Ana", P.default_look(), "pw")
	var pump := func(ready: Callable) -> bool:
		for i in 400:
			OS.delay_msec(3)
			server._process(P.TICK)
			client.poll(P.TICK)
			if ready.call(): return true
		return false
	t._check(pump.call(func(): return client.online()), "a player joins with the password")
	client.set_ready(true)
	t._check(pump.call(func(): return client.phase == P.Phase.COUNTDOWN), "the race starts without anyone pressing start")
	client.become_admin("boss")
	t._check(pump.call(func(): return client.manages()), "the administrator password works")
	server.room.kick(server.room.players[0], true)
	t._check(pump.call(func(): return client.state == Client.OFF) and FileAccess.get_file_as_string(bans).contains("127.0.0.1"), "a ban is saved")
	server.stop()
	server.free()
	server = Server.new()
	server.log_.quiet = true
	t._check(server.begin(arguments) == 0 and server.room.bans == ["127.0.0.1"], "and loaded after a restart on the same port")
	server.stop()
	server.free()
	await t.process_frame
