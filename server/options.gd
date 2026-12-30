extends RefCounted
## Settings of the dedicated server, from a file of "name = value" lines and then from the
## command line, which wins. Everything is checked; the first mistake is reported and the
## server does not start.

const P = preload("res://net/protocol.gd")
const Course = preload("res://net/course.gd")
const Settings = preload("res://core/settings.gd")
const MAX_FILE := 65536

## name: [default, kind, extra, help]. Kinds: int [min, max], bool, text max length, pick words, path.
const TABLE := {
	"bind": ["127.0.0.1", "text", 64, "Address to listen on. 127.0.0.1 this computer only, * every interface"],
	"port": [P.PORT, "int", [1024, 65535], "UDP port"],
	"public": [false, "bool", 0, "Also accept players from outside private networks"],
	"discovery": [false, "bool", 0, "Answer searches from the local network (UDP 27461 to 27463)"],
	"name": ["Redline server", "text", 24, "Name shown to players"],
	"password": ["", "text", 32, "Needed to join; better in a file than on the command line"],
	"admin_password": ["", "text", 32, "Lets a player manage the game with /admin PASSWORD in the chat"],
	"max_players": [8, "int", [2, 16], "Players and spectators"],
	"mode": ["roam", "pick", P.MODES, "What to play"],
	"track": [0, "int", [0, 15], "Course number, see --list"],
	"laps": [2, "int", [1, 9], "Laps on circuits"],
	"minutes": [3, "int", [1, 30], "Length of a drift battle"],
	"weather": [0, "setting", "weather", "Weather, by name or number"],
	"time": [0, "setting", "time", "Time of day, by name or number"],
	"contact": [true, "bool", 0, "Cars can touch each other"],
	"upgrades": [false, "bool", 0, "Allow tuned cars. Upgrades are claimed by the players and cannot be verified"],
	"min_players": [2, "int", [1, 16], "Ready players needed before a race starts by itself"],
	"player_control": [true, "bool", 0, "The longest-connected player may change the rules and start races"],
	"tick_rate": [20, "int", [10, 60], "Updates sent to each player every second. The simulation always runs at 60"],
	"log": ["", "path", 0, "Also write the log to this file, rotated at 1 MB, three files at most"],
	"bans": ["", "path", 0, "File with one banned address per line; new bans are added"],
}

var values := {}
var error := ""
var check_only := false
var show := "" # "help", "list" or "version"
## Appearing file that asks for a clean shutdown; the launcher uses it for signals.
var stop_file := ""


func _init() -> void:
	for key: String in TABLE:
		values[key] = TABLE[key][0]


func parse(arguments: PackedStringArray) -> bool:
	var given := []
	var i := 0
	while i < arguments.size():
		var word := arguments[i]
		i += 1
		if not word.begins_with("--"):
			return _fail("Unexpected '%s'." % word)
		var key := word.substr(2)
		var value := ""
		var has_value := key.contains("=")
		if has_value:
			value = key.substr(key.find("=") + 1)
			key = key.get_slice("=", 0)
		key = key.replace("-", "_")
		if key in ["help", "list", "version"]:
			show = key
			continue
		if key == "check":
			check_only = true
			continue
		if not has_value:
			# A switch may stand alone: --public
			if TABLE.has(key) and TABLE[key][1] == "bool" and (i >= arguments.size() or arguments[i].begins_with("--")):
				value = "yes"
			elif i < arguments.size():
				value = arguments[i]
				i += 1
			else:
				return _fail("--%s needs a value." % key.replace("_", "-"))
		if key == "config":
			if not read_file(value):
				return false
		elif key == "stop_file":
			stop_file = value # always absolute
		else:
			given.append([key, value])
	for pair: Array in given:
		if not put(pair[0], pair[1]):
			return false
	return _agree()


## The engine changes its working folder; the launcher passes on the original one.
static func _place(path: String) -> String:
	var folder := OS.get_environment("REDLINE_CWD")
	return folder.path_join(path) if path and folder and path.is_relative_path() else path


func read_file(path: String) -> bool:
	path = _place(path)
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return _fail("Cannot read %s: %s." % [path, error_string(FileAccess.get_open_error())])
	if file.get_length() > MAX_FILE:
		return _fail("%s is too large for a configuration." % path)
	var number := 0
	for raw: String in file.get_as_text().split("\n"):
		number += 1
		var line := raw.strip_edges()
		if line.is_empty() or line.begins_with("#") or line.begins_with(";") or line.begins_with("["):
			continue
		var at := line.find("=")
		if at < 1:
			return _fail("%s line %d: expected name = value." % [path.get_file(), number])
		if not put(line.left(at).strip_edges(), line.substr(at + 1).strip_edges()):
			return _fail("%s line %d: %s" % [path.get_file(), number, error])
	return true


func put(key: String, text: String) -> bool:
	key = key.to_lower().replace("-", "_")
	if not TABLE.has(key):
		return _fail("Unknown option '%s'." % key.left(40))
	var kind: String = TABLE[key][1]
	var extra: Variant = TABLE[key][2]
	if text.length() >= 2 and text[0] in ["\"", "'"] and text[-1] == text[0]:
		text = text.substr(1, text.length() - 2)
	match kind:
		"int":
			if not text.is_valid_int() or text.to_int() < extra[0] or text.to_int() > extra[1]:
				return _fail("%s must be a number from %d to %d." % [key, extra[0], extra[1]])
			values[key] = text.to_int()
		"bool":
			if text.to_lower() not in ["yes", "no", "true", "false", "on", "off", "1", "0"]:
				return _fail("%s must be yes or no." % key)
			values[key] = text.to_lower() in ["yes", "true", "on", "1"]
		"text":
			if text.length() > extra or text != P.clean(text, extra):
				return _fail("%s may have up to %d plain characters." % [key, extra])
			values[key] = text
		"pick":
			if text.to_lower() not in extra:
				return _fail("%s must be one of: %s." % [key, ", ".join(extra)])
			values[key] = text.to_lower()
		"setting":
			var names := _names(extra)
			var found := names.find_custom(func(n: String) -> bool: return n.to_lower() == text.to_lower())
			if found < 0 and text.is_valid_int() and text.to_int() in range(names.size()):
				found = text.to_int()
			if found < 0:
				return _fail("%s must be one of: %s." % [key, ", ".join(names)])
			values[key] = found
		"path":
			values[key] = _place(text)
	return true


static func _names(setting: String) -> Array:
	var names := []
	for i in P.RULES[setting][1] + 1:
		names.append(Settings.text(setting, i))
	return names


func _agree() -> bool:
	if show:
		return true
	var tracks := Course.tracks(values.mode)
	if not tracks.is_empty() and values.track not in tracks:
		if values.track != 0:
			return _fail("Course %d cannot be used for %s. See --list." % [values.track, values.mode])
		values.track = tracks[0]
	if values.bind != "*" and not values.bind.is_valid_ip_address():
		return _fail("bind must be an IP address or *.")
	if values.min_players > values.max_players:
		return _fail("min_players is larger than max_players.")
	return true


func rules() -> Dictionary:
	var out := P.default_rules()
	for key: String in out:
		out[key] = P.MODES.find(values.mode) if key == "mode" else int(values[key])
	return out


func _fail(text: String) -> bool:
	error = text
	return false


static func help() -> String:
	var out := "REDLINE: Midnight Rush dedicated server\n\nUsage: redline-server [--config FILE] [--option value ...]\n\n"
	for key: String in TABLE:
		var row: Array = TABLE[key]
		var normal := str(row[0])
		if row[1] == "bool": normal = "yes" if row[0] else "no"
		elif row[1] == "setting": normal = _names(row[2])[row[0]]
		out += "  --%s %s (%s)\n" % [key.replace("_", "-").rpad(16), row[3], normal if normal else "none"]
	out += "  --%s %s\n" % ["config FILE".rpad(16), "Read options from a file with lines like: port = 27460"]
	out += "  --%s %s\n" % ["check".rpad(16), "Check the options and stop"]
	return out + "  --%s %s\n" % ["list, --version".rpad(16), "Show the courses, or the version"]


static func list() -> String:
	var out := "Modes: %s\nWeather: %s\nTime of day: %s\nCourses:\n" % [", ".join(P.MODES), ", ".join(_names("weather")), ", ".join(_names("time"))]
	for i in Course.TRACKS.size():
		out += "  %2d  %s  (%s)\n" % [i, Course.TRACKS[i].title, ", ".join(Course.TRACKS[i].modes)]
	return out
