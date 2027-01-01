extends "res://ui/page.gd"
## Find, join or host a multiplayer game. Works without any account or outside service.

const P = preload("res://net/protocol.gd")
const Field = preload("res://net/text_field.gd")
const FOUND := 4

var fields := {}
var editing := ""


func _init() -> void:
	title = "ONLINE"
	touch_bottom = 584


func opened() -> void:
	var m: Dictionary = game.module("online").memory()
	fields = {"name": Field.new(m.name, P.MAX_NAME), "address": Field.new(m.address, 64), "password": Field.new("", 32, true)}
	editing = ""


func closed() -> void:
	_store()


func _store() -> void:
	var m: Dictionary = game.module("online").memory()
	var name: String = P.clean(fields.name.text, P.MAX_NAME)
	m.name = name if name else "Driver"
	m.address = fields.address.text.strip_edges()


func _games() -> Array:
	var scanner = game.module("online").scanner
	return scanner.found.values().slice(0, FOUND) if scanner else []


func build() -> void:
	var online = game.module("online")
	footer = "TYPE, then ENTER to accept          /          CTRL + V    Paste          /          ESC    Cancel" if editing else ""
	ui._add("name", "Driver name", 146, 38, 560)
	ui._add("address", "Server address", 190, 38, 560)
	ui._add("password", "Password", 234, 38, 560)
	ui._add("join", "Join this address", 278, 38, 560)
	ui._add("scan", "Search the local network", 334, 38, 560)
	var games := _games()
	for i in games.size():
		ui._add("game%d" % i, "%s   %s" % [ui.Badini.raw(games[i].name), "(password)" if games[i].locked else ""], 378 + i * 40, 36, 560)
	ui._add("page:lobby" if online.connected() else "page:online_host", "Return to the lobby" if online.connected() else "Host a game", 543, 38, 270)
	ui._add("back", "Back", 543, 38, 270)
	ui.panel[-1].rect.position.x = 360


func value(key: String) -> String:
	if fields.has(key):
		return ui.Badini.raw(fields[key].shown())
	if key.begins_with("game"):
		var entry: Dictionary = _games()[int(key.substr(4))]
		return "%s  %d/%d" % [P.MODE_TITLES[P.MODES[entry.mode]], entry.players, entry.max_players] if entry.compatible else "Other version"
	return ""


func draw() -> void:
	var client = game.module("online").client
	var lines := ["Drive with 2 to 16 players on your network, or over a direct connection.", "Nothing is sent anywhere until you search, join or host."]
	if client and client.state != client.OFF and not client.online():
		lines = ["Connecting to %s ..." % client.address]
	for i in lines.size():
		ui._text(ui.body, lines[i], 72, 608 + i * 24, 17, ui.MUTE)
	# Search results arrive while the page is open.
	if ui.panel.filter(func(row): return row.key.begins_with("game")).size() != _games().size():
		ui._refresh_page.call_deferred()


func activate(key: String, _direction: int) -> bool:
	var online = game.module("online")
	if fields.has(key):
		editing = key
		fields[key].begin()
		ui.type_into({"name": "Driver name", "address": "Server address", "password": "Password"}[key], fields[key].text, fields[key].limit, fields[key].shown,
			func(): return fields[key].active, DisplayServer.KEYBOARD_TYPE_PASSWORD if key == "password" else DisplayServer.KEYBOARD_TYPE_URL if key == "address" else DisplayServer.KEYBOARD_TYPE_DEFAULT)
		return true
	match key:
		"scan": online.scan()
		"join": _join(fields.address.text)
		_:
			if not key.begins_with("game"):
				return false
			var entry: Dictionary = _games()[int(key.substr(4))]
			_join(("[%s]:%d" if entry.address.contains(":") else "%s:%d") % [entry.address, entry.port])
	return true


func _join(text: String) -> void:
	var online = game.module("online")
	_store()
	var target: Array = online.parse_address(text)
	if target.is_empty():
		game.toast("Enter an address like 192.168.1.20 or 192.168.1.20:%d" % P.PORT)
		return
	var problem: String = online.join(target[0], target[1], fields.password.text)
	if problem:
		game.toast(problem)
	else:
		game.command("page:lobby")


func input(event: InputEvent) -> bool:
	if not editing:
		return false
	var what: String = fields[editing].input(event)
	if what in ["done", "cancelled"]:
		_store()
		editing = ""
		ui._refresh_page()
	return not what.is_empty()
