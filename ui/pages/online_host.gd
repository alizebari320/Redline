extends "res://ui/page.gd"
## Open a game on this computer. The rules of the race are chosen in the lobby.

const P = preload("res://net/protocol.gd")
const Field = preload("res://net/text_field.gd")

var fields := {}
var editing := ""
var players := 8
var open := true


func _init() -> void:
	title = "HOST A GAME"
	touch_bottom = 548


func opened() -> void:
	fields = {"room": Field.new(game.module("online").memory().room, 24), "password": Field.new("", 32, true), "port": Field.new(str(P.PORT), 5)}
	editing = ""


func build() -> void:
	footer = "TYPE, then ENTER to accept          /          ESC    Cancel" if editing else ""
	ui._add("room", "Name of the game", 158, 42, 560)
	ui._add("password", "Password (optional)", 206, 42, 560)
	ui._add("players", "Players", 254, 42, 560, true)
	ui._add("open", "Who can join", 302, 42, 560, true)
	ui._add("port", "Port (UDP)", 350, 42, 560)
	ui._add("host", "Open the lobby", 422, 46, 560)
	ui._add("back", "Back", 476, 42, 560)


func value(key: String) -> String:
	if fields.has(key):
		return ui.Badini.raw(fields[key].shown())
	return {"players": str(players), "open": "Local network" if open else "This phone" if ui.phone else "This computer"}.get(key, "")


func draw() -> void:
	ui._text(ui.body, "Players outside your network are refused." if ui.phone else "Players outside your network are refused. See MULTIPLAYER.md for a dedicated server.", 72, 566, 17, ui.MUTE)
	if open and ui.phone:
		ui._text(ui.body, "Others on the same Wi-Fi find the game with a search. Keep the game open while you host.", 72, 592, 17, ui.MUTE)
	elif open:
		ui._text(ui.body, "Others need UDP port %s open in this computer's firewall." % fields.port.text, 72, 592, 17, ui.MUTE)


func activate(key: String, direction: int) -> bool:
	if fields.has(key):
		editing = key
		fields[key].begin()
		ui.type_into({"room": "Name of the game", "password": "Password", "port": "Port"}[key], fields[key].text, fields[key].limit, fields[key].shown,
			func(): return fields[key].active, DisplayServer.KEYBOARD_TYPE_PASSWORD if key == "password" else DisplayServer.KEYBOARD_TYPE_NUMBER if key == "port" else DisplayServer.KEYBOARD_TYPE_DEFAULT)
		return true
	match key:
		"players": players = wrapi(players + direction, 2, P.MAX_PLAYERS + 1)
		"open": open = not open
		"host":
			var online = game.module("online")
			online.memory().room = P.clean(fields.room.text, 24)
			var port: int = fields.port.text.to_int()
			if port < 1024 or port > 65535:
				game.toast("Choose a port from 1024 to 65535")
				return true
			var problem: String = online.host(fields.room.text, fields.password.text, players, open, port)
			if problem:
				game.toast(problem)
			else:
				game.command("page:lobby")
		_: return false
	return true


func input(event: InputEvent) -> bool:
	if not editing:
		return false
	var what: String = fields[editing].input(event)
	if what in ["done", "cancelled"]:
		editing = ""
		ui._refresh_page()
	return not what.is_empty()
