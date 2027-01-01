extends "res://ui/page.gd"
## Everyone in the game, the rules, ready states, chat and the last results.

const P = preload("res://net/protocol.gd")
const Course = preload("res://net/course.gd")
const Field = preload("res://net/text_field.gd")
const Settings = preload("res://core/settings.gd")

var chat := Field.new("", P.MAX_CHAT)
var chosen := 0
var _doomed := -1 # who the next press removes
var _stamp := ""


func _init() -> void:
	title = "LOBBY"
	scenic = false


func _client():
	return game.module("online").client


func opened() -> void:
	chat.text = ""
	chat.active = false
	game.module("online").refresh_look()


func closed() -> void:
	chat.active = false


func build() -> void:
	var client = _client()
	footer = "TYPE your message, then ENTER to send          /          ESC    Cancel" if chat.active else ""
	if client == null or not client.online():
		ui._add("leave", "Cancel", 200, 40, 430)
		return
	_stamp = _signature()
	title = ui.Badini.raw(client.server_name.to_upper().left(22))
	var rows: Array = [["mode", "Mode"]]
	var mode: String = client.mode()
	if mode != "roam":
		rows.append(["track", "Course"])
		if mode in ["race", "time"] and Course.TRACKS[client.rules.track].loop:
			rows.append(["laps", "Laps"])
		if mode == "drift":
			rows.append(["minutes", "Minutes"])
	rows.append_array([["weather", "Weather"], ["time", "Time of day"], ["contact", "Contact"], ["upgrades", "Upgrades"]])
	var y := 142
	for row: Array in rows:
		ui._add(row[0], row[1], y, 31, 430, client.manages())
		y += 34
	y += 8
	if client.phase == P.Phase.LOBBY:
		if not client.spectator:
			ui._add("ready", "Ready", y, 36, 430)
			y += 40
		if client.manages():
			ui._add("start", "Start now", y, 36, 430)
			y += 40
	elif game.mode == "online" or client.phase == P.Phase.RUNNING:
		ui._add("drive", "Back to the road", y, 36, 430)
		y += 40
		if client.manages() and mode != "roam":
			ui._add("stop", "End the race", y, 36, 430)
			y += 40
	ui._add("watch", "Just watch", y, 32, 430)
	ui._add("chat", "Chat", y + 35, 32, 430)
	y += 70
	if client.manages() and client.players.size() > 1:
		ui._add("player", "Player", y, 31, 430, true)
		ui._add("kick", "Remove", y + 33, 31, 212)
		ui._add("ban", "Ban", y + 33, 31, 212)
		ui.panel[-1].rect.position.x += 218
		y += 68
	ui._add("leave", "Close the game" if game.module("online").hosting() else "Leave", y, 34, 430)


func _others() -> Array:
	return _client().players.filter(func(p): return p.id != _client().id)


func value(key: String) -> String:
	var client = _client()
	if client == null or not client.online():
		return ""
	var rules: Dictionary = client.rules
	match key:
		"mode": return P.MODE_TITLES[client.mode()]
		"track": return Course.TRACKS[rules.track].title
		"laps", "minutes": return str(rules[key])
		"weather", "time": return Settings.text(key, rules[key])
		"contact": return "On" if rules.contact else "Off"
		"upgrades": return "Allowed" if rules.upgrades else "Stock cars"
		"ready": return "YES" if client.me().get("flags", 0) & P.IS_READY else "No"
		"watch": return "Yes" if client.spectator else "No"
		"chat": return ui.Badini.raw(chat.shown()) if chat.active else ""
		"player":
			var others := _others()
			return ui.Badini.raw(others[posmod(chosen, others.size())].name) if not others.is_empty() else ""
	return ""


func activate(key: String, direction: int) -> bool:
	var client = _client()
	if key == "back":
		# Leaving this page keeps the connection.
		return false
	if client == null:
		return false
	if key in P.RULES:
		if not client.manages():
			game.toast("The host chooses the rules")
			return true
		var rules: Dictionary = client.rules.duplicate()
		if key == "track":
			var tracks := Course.tracks(client.mode())
			rules.track = tracks[posmod(tracks.find(rules.track) + direction, tracks.size())]
		else:
			var most: int = Settings.limit(key) if key in ["weather", "time"] else P.RULES[key][1]
			rules[key] = wrapi(rules[key] + direction, P.RULES[key][0], mini(most, P.RULES[key][1]) + 1)
		if key == "mode" and P.MODES[rules.mode] != "roam":
			var tracks := Course.tracks(P.MODES[rules.mode])
			if rules.track not in tracks:
				rules.track = tracks[0]
		client.change_rules(rules)
		return true
	match key:
		"ready": client.set_ready(client.me().get("flags", 0) & P.IS_READY == 0)
		"start": client.start()
		"stop": client.stop()
		"watch": client.watch(not client.spectator)
		"chat":
			chat.begin()
			ui.type_into("Chat", "", chat.limit, chat.shown, func(): return chat.active)
		"drive":
			if game.activity != null and game.mode == "online": game._screen("drive")
			else: game.module("online").enter()
		"player":
			chosen += direction
			_doomed = -1
		"kick", "ban":
			var others := _others()
			if others.is_empty():
				return true
			var target: Dictionary = others[posmod(chosen, others.size())]
			if _doomed == target.id:
				client.kick(target.id, key == "ban")
				_doomed = -1
			else:
				_doomed = target.id
				game.toast("%s again to %s %s" % ["Tap" if ui.touch else "Press", "remove" if key == "kick" else "ban", ui.Badini.raw(target.name)])
		"leave":
			game.module("online").leave()
			game.back_to_menu()
			game.command("page:multiplayer")
		_: return false
	return true

func input(event: InputEvent) -> bool:
	if not chat.active:
		return false
	var what := chat.input(event)
	if what == "done" and event is InputEventKey:
		var client = _client()
		if client:
			if chat.text.begins_with("/admin "):
				client.become_admin(chat.text.substr(7))
			else:
				client.say(chat.text)
		chat.text = ""
	if what in ["done", "cancelled"]:
		ui._refresh_page()
	return not what.is_empty()


## Rebuild the rows only when something they depend on has changed.
func _signature() -> String:
	var client = _client()
	return "%s %s %s %s %s" % [client.rules, client.phase, client.manages(), client.players.size(), client.spectator] if client and client.online() else ""


func draw() -> void:
	var client = _client()
	if client == null or not client.online():
		ui._text(ui.body, "Connecting to %s ..." % client.address if client else "Not connected.", 72, 172, 20, ui.MUTE)
		if client and _stamp: _refresh()
		return
	if _signature() != _stamp:
		_refresh()
	ui._text(ui.bold, "DRIVERS   %d / %d" % [client.players.size(), client.rules.max_players], 560, 158, 17, ui.tone("ice"))
	var y := 186
	var two: bool = client.players.size() > 8
	for i in client.players.size():
		var p: Dictionary = client.players[i]
		var x: int = 560 + (i % 2) * 330 if two else 560
		var width := 310 if two else 640
		var line: int = y + (i / 2 if two else i) * 26
		var tint: Color = ui.WHITE if p.id == client.id else Color("cfdcea")
		if p.flags & P.IS_OFFLINE: tint = Color("6c7b8f")
		ui.draw_circle(Vector2(x + 6, line - 6), 6, p.look.paint)
		ui._text(ui.bold, ui.Badini.raw(p.name) + ("  (host)" if p.flags & P.IS_ADMIN else ""), x + 22, line, 18, tint, HORIZONTAL_ALIGNMENT_LEFT, width - 150)
		var state := "LOST" if p.flags & P.IS_OFFLINE else ("WATCHING" if p.flags & P.IS_SPECTATOR else ("READY" if p.flags & P.IS_READY else ("DRIVING" if p.flags & P.IS_DRIVING else "")))
		ui._right(ui.bold, state if two else "%s    %d PTS    %d ms" % [state, p.points, p.ping], x + width, line, 16, ui.tone("ice") if state == "READY" else ui.MUTE, 260)
	y += (ceili(client.players.size() / 2.0) if two else client.players.size()) * 26 + 16
	if not client.results.is_empty() and client.phase in [P.Phase.RESULTS, P.Phase.LOBBY]:
		ui._text(ui.bold, "LAST RESULT", 560, y, 17, ui.tone("ice"))
		for i in mini(client.results.size(), 6):
			var r: Dictionary = client.results[i]
			var score := "%.2f s" % r.time if r.time > 0.0 else ("%d pts" % r.score if r.score else "Did not finish")
			ui._text(ui.bold, "%d   %s" % [i + 1, ui.Badini.raw(r.name)], 560, y + 25 + i * 23, 17, ui.WHITE, HORIZONTAL_ALIGNMENT_LEFT, 380)
			ui._right(ui.bold, score, 1200, y + 25 + i * 23, 17, ui.MUTE)
		y += 40 + mini(client.results.size(), 6) * 23
	var lines := clampi((640 - y) / 22, 0, 10)
	for i in mini(lines, client.chat.size()):
		var k: int = client.chat.size() - mini(lines, client.chat.size()) + i
		ui._text(ui.body, ui.Badini.raw(client.chat[k]) if client.typed[k] else client.chat[k], 560, y + i * 22 + 10, 16, ui.MUTE, HORIZONTAL_ALIGNMENT_LEFT, 640)


func _refresh() -> void:
	_stamp = _signature()
	ui._refresh_page.call_deferred()
