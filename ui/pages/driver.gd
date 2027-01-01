extends "res://ui/page.gd"
## The driver's own hub: statistics, achievements, rotating challenges,
## profile slots and game credits.

const Goals = preload("res://missions/goals.gd")
const Data = preload("res://missions/career_data.gd")
const Registry = preload("res://missions/registry.gd")
const Settings = preload("res://core/settings.gd")
const Extra = preload("res://vehicles/extra.gd")
const TABS := ["Statistics", "Achievements", "Challenges", "Profiles", "Credits"]
const CREDITS := [
	["REDLINE: MIDNIGHT RUSH", ["An original open-city driving game for Linux and Android.", "The city, most cars, characters and audio are original and built by the game."]],
	["VEHICLE MODELS", ["BMW M4: SRT Performance. BMW M3 E30: Martin Trafas. Tesla Model 3: Ameer Studio.",
		"Car Concept by Eric Chadwick, (c) 2024 Darmstadt Graphics Group GmbH. Based on work by Unity Fan (CC0).",
		"Solstice R, Auriga Nocturne, Terrax Bastion: Collect Cars by drcollect, github.com/drcollect/collect-cars.",
		"CC BY 4.0, creativecommons.org/licenses/by/4.0. Reshaped, simplified and repainted for this game."]],
	["ENGINE", ["Built with Godot Engine, MIT license. See godotengine.org/license."]],
	["TYPE", ["Barlow and Barlow Condensed by Jeremy Tribby, SIL Open Font License 1.1."]],
	["THANKS", ["To everybody who still takes the long way home."]],
]

var _tab := 0
var _slots: Array = []


func _init() -> void:
	title = "DRIVER"


func opened() -> void:
	_read_slots()


func build() -> void:
	ui.tabs(TABS, _tab, 146, 1132)
	hints = [["Q / E", "LB RB", "Section", ""], ["ESC", "B", "Back", "back"]]
	match _tab:
		1:
			ui.begin_list(196, 646)
			var i := 0
			for id: String in Goals.ACHIEVEMENTS:
				var row: Dictionary = ui._add(id, Goals.ACHIEVEMENTS[id][0], 196 + i * 57, 51, 560, false, Goals.ACHIEVEMENTS[id][1])
				row.medal = 3 if game.profile.record("achievements").has(id) else 0
				i += 1
			ui.end_list()
		3:
			hints = [["ENTER", "A", "Load", "choose"], ["X", "X", "Delete", "delete"], ["Q / E", "LB RB", "Section", ""], ["ESC", "B", "Back", "back"]]
			for i in _slots.size():
				var slot: Dictionary = _slots[i]
				var row: Dictionary = ui._add("slot%d" % i, "Driver %d" % (i + 1), 200 + i * 78, 70, 560, false, slot.text)
				if i == game.profile.slot: row.badge = "DRIVING"
				elif slot.empty: row.badge = "NEW"


func tab(step: int) -> bool:
	_tab = posmod(_tab + step, TABS.size())
	if _tab == 3: _read_slots()
	return true


func draw() -> void:
	match _tab:
		0: _statistics()
		1: _achievements()
		2: _challenges()
		3: _profiles()
		4: _credits()


func _statistics() -> void:
	var p = game.profile
	var career = game.module("career")
	var s: Dictionary = career.stats()
	var mph: bool = p.settings.units == 1
	var hours := float(s.get("seconds", 0.0)) / 3600.0
	var events := int(s.get("events", 0))
	var groups := [
		["ON THE ROAD", [["Distance", "%.1f %s" % [p.distance / 1000.0 * (0.6214 if mph else 1.0), "mi" if mph else "km"]],
			["Time driving", "%d h %02d min" % [int(hours), int(hours * 60.0) % 60]], ["Top speed", "%d %s" % [roundi(p.max_speed * (0.6214 if mph else 1.0)), "mph" if mph else "km/h"]],
			["Drift points", _group(s.get("drift", 0))], ["Police chases", _group(s.get("chases", 0))], ["Escapes", _group(s.get("escapes", 0))]]],
		["EVENTS", [["Finished", str(events)], ["Won", "%d   (%d%%)" % [int(s.get("won", 0)), roundi(100.0 * int(s.get("won", 0)) / maxi(1, events))]],
			["Without a knock", str(int(s.get("clean_wins", 0)))], ["Modes won", "%d of %d" % [career.counter("modes_won"), Registry.TABLE.size()]],
			["Career events", "%d of %d" % [career.total_done(), Data.count()]], ["Chapters", "%d of %d" % [career.chapters_done(), Data.CHAPTERS.size()]]]],
		["GARAGE AND PROGRESS", [["Cars owned", "%d of %d" % [career.counter("cars"), ui.P.Catalog.collection_size()]], ["Upgrade stages", str(int(career.counter("upgrades")))],
			["Total XP", _group(p.xp)], ["Achievements", "%d of %d" % [p.record("achievements").size(), Goals.ACHIEVEMENTS.size()]], ["Reputation", str(p.reputation)], ["Challenges done", str(int(s.get("dailies", 0)))]]],
	]
	for g in groups.size():
		var x := 70.0 + g * 384.0
		ui._card(Rect2(x, 200, 364, 272))
		ui._text(ui.bold, groups[g][0], x + 20, 232, 16, ui.tone("ice"))
		for i in groups[g][1].size():
			var line: Array = groups[g][1][i]
			var y: float = 266.0 + i * 35.0
			ui._text(ui.body, line[0], x + 20, y, 18, ui.MUTE, HORIZONTAL_ALIGNMENT_LEFT, 170)
			ui._right(ui.bold, line[1], x + 344, y, 18, ui.WHITE, 170)
	ui._card(Rect2(70, 492, 748, 154), "gold")
	ui._text(ui.bold, "MEDALS", 90, 524, 16, ui.tone("gold"))
	for i in 3:
		ui._medal(Vector2(116 + i * 240, 584), 28, 3 - i)
		ui._text(ui.display, str(int(s.get(["gold", "silver", "bronze"][i], 0))), 160 + i * 240, 594, 32, ui.WHITE, HORIZONTAL_ALIGNMENT_LEFT, 130)
	var level: int = p.level()
	var base := 250.0 * level * (level - 1)
	ui._card(Rect2(838, 492, 364, 154), "red")
	ui._text(ui.bold, "DRIVER LEVEL", 858, 524, 16, ui.MUTE)
	ui._text(ui.display, str(level), 857, 582, 52, ui.WHITE)
	ui._meter(858, 604, 316, 10, (p.xp - base) / (500.0 * level), ui.tone("ice"))
	ui._right(ui.bold, "%d XP TO LEVEL %d" % [ceili(base + 500.0 * level - p.xp), level + 1], 1182, 582, 15, ui.MUTE, 220)


func _group(value: Variant) -> String:
	var text := str(int(value))
	for i in range(text.length() - 3, 0, -3):
		text = text.insert(i, ",")
	return text


func _achievements() -> void:
	var career = game.module("career")
	var earned: Dictionary = game.profile.record("achievements")
	var id: String = ui.panel[ui.focus].key
	var goal: Array = Goals.ACHIEVEMENTS[id]
	ui._card(Rect2(690, 196, 512, 250), "gold" if earned.has(id) else "ice")
	ui._medal(Vector2(738, 250), 28, 3 if earned.has(id) else 0)
	ui._text(ui.condensed, goal[0].to_upper(), 784, 246, 30, ui.WHITE, HORIZONTAL_ALIGNMENT_LEFT, 396)
	ui._text(ui.bold, "EARNED" if earned.has(id) else "IN PROGRESS", 785, 270, 14, ui.tone("gold") if earned.has(id) else ui.MUTE)
	ui._para(ui.body, goal[1], 712, 322, 19, ui.WHITE, 464, 2)
	var now := minf(career.counter(goal[2]), goal[3])
	ui._meter(712, 366, 460, 10, now / goal[3], ui.tone("gold"))
	ui._text(ui.bold, "%s / %s" % [_group(now), _group(goal[3])], 712, 412, 17, ui.MUTE)
	ui._card(Rect2(690, 466, 512, 86))
	ui._text(ui.bold, "COLLECTION", 712, 496, 14, ui.MUTE)
	ui._right(ui.display, "%d / %d" % [earned.size(), Goals.ACHIEVEMENTS.size()], 1180, 500, 24, ui.WHITE, 200)
	ui._meter(712, 520, 460, 10, float(earned.size()) / Goals.ACHIEVEMENTS.size(), ui.tone("ice"))


func _challenges() -> void:
	var tasks: Array = game.module("career").tasks()
	var left := 86400 - int(Time.get_unix_time_from_system()) % 86400
	ui._text(ui.bold, "NEW CHALLENGES IN %d H %02d MIN" % [left / 3600, left / 60 % 60], 70, 212, 16, ui.MUTE)
	for i in tasks.size():
		var task: Dictionary = tasks[i]
		var weekly: bool = task.span == "weekly"
		var area := Rect2(70 + (i % 2) * 576, 232 + (i / 2) * 196, 556, 176)
		ui._card(area, "gold" if weekly else "ice")
		var x := area.position.x + 22
		var y := area.position.y
		ui._text(ui.bold, task.span.to_upper(), x, y + 32, 15, ui.tone("gold") if weekly else ui.tone("ice"))
		ui._text(ui.condensed, task.text.to_upper(), x, y + 72, 30, ui.WHITE, HORIZONTAL_ALIGNMENT_LEFT, 500)
		ui._meter(x, y + 96, 506, 11, float(task.progress) / task.goal, ui.tone("gold") if weekly else ui.tone("ice"))
		ui._text(ui.bold, "COMPLETE" if task.claimed else "%s / %s" % [_group(task.progress), _group(task.goal)], x, y + 146, 17, ui.tone("ice") if task.claimed else ui.MUTE)
		ui._right(ui.display, "+%d XP" % task.xp, area.end.x - 22, y + 148, 22, ui.WHITE, 220)


func _credits() -> void:
	ui._card(Rect2(70, 200, 1132, 446), "red")
	var y := 240.0
	if not Extra.CREDITS.is_empty():
		ui._text(ui.bold, "PRIVATE PREVIEW   /   VEHICLES SIMPLIFIED AND RE-RIGGED FOR REDLINE", 96, y, 18, ui.tone("ice"))
		for i in Extra.CREDITS.size():
			y += 37 if i % 3 == 0 else 26
			ui._text(ui.bold if i % 3 == 0 else ui.body, Extra.CREDITS[i], 96, y, 18, ui.WHITE if i % 3 == 0 else ui.MUTE, HORIZONTAL_ALIGNMENT_LEFT, 1080)
		for block: Array in CREDITS.slice(1, 3):
			y += 32
			ui._text(ui.body, block[1][0], 96, y, 17, ui.WHITE)
		return
	for block: Array in CREDITS:
		ui._text(ui.bold, block[0], 96, y, 16, ui.tone("ice"))
		y += 25
		for line: String in block[1]:
			ui._text(ui.body, line, 96, y, 18, ui.WHITE, HORIZONTAL_ALIGNMENT_LEFT, 1080)
			y += 24
		y += 13


# --- Profile slots ----------------------------------------------------------

func _read_slots() -> void:
	_slots.clear()
	for i in game.profile.SLOTS:
		var p = game.profile
		if i != game.profile.slot:
			p = game.Profile.new()
			p.select_slot(i)
			if not FileAccess.file_exists(p.file) and not FileAccess.file_exists(p.file + ".bak"):
				_slots.append({"empty": true, "text": "Empty. Start a new career here.", "profile": null})
				continue
			p.restore()
		_slots.append({"empty": false, "profile": p, "text": p.warning if p.read_only else "Level %d   /   %s XP   /   %.0f km" % [p.level(), _group(p.xp), p.distance / 1000.0]})


func _profiles() -> void:
	ui._card(Rect2(690, 200, 512, 304))
	var i: int = ui.focus
	if i >= _slots.size():
		return
	var slot: Dictionary = _slots[i]
	ui._text(ui.condensed, "DRIVER %d" % (i + 1), 712, 242, 34)
	if slot.empty:
		ui._para(ui.body, "A new driver starts with a BMW M4 Competition and nothing to prove. Your settings and controls come along.", 712, 278, 19, ui.MUTE, 464, 4)
		return
	var p = slot.profile
	var lines := [["Car", ui.P.NAMES[p.active]], ["Cars owned", "%d" % p.collection().size()], ["Wins", str(p.wins)],
		["Coastal Series", "%d of 5" % p.career], ["Reputation", str(p.reputation)], ["Top speed", "%d km/h" % roundi(p.max_speed)]]
	for k in lines.size():
		ui._text(ui.body, lines[k][0], 712, 284 + k * 34, 18, ui.MUTE)
		ui._right(ui.bold, lines[k][1], 1180, 284 + k * 34, 18, ui.WHITE, 280)


func extra(button: String) -> void:
	if button == "X" and _tab == 3:
		_delete(ui.focus)


func previews(key: String) -> bool: return key.begins_with("slot")


func activate(key: String, _direction: int) -> bool:
	if key == "delete":
		_delete(ui.focus)
		return true
	if key.begins_with("slot"):
		var i := key.trim_prefix("slot").to_int()
		if i == game.profile.slot:
			game.toast("Already driving with this profile")
		elif _slots[i].empty:
			ui.confirm("Start a new career?", "Driver %d begins from zero. The current driver stays in slot %d." % [i + 1, game.profile.slot + 1], "Start", func(): _switch(i))
		else:
			ui.confirm("Change driver?", "The current driver is saved first.", "Load", func(): _switch(i))
		return true
	return _tab == 1 and Goals.ACHIEVEMENTS.has(key)


func _switch(i: int) -> void:
	if ui.root_page == "pause":
		game.back_to_menu()
	game._save()
	var old = game.profile
	var fresh = game.Profile.new()
	fresh.select_slot(i)
	fresh.restore()
	if not FileAccess.file_exists(fresh.file) and not fresh.read_only:
		for key: String in Settings.TABLE:
			fresh.settings[key] = old.settings[key]
		fresh.record("bindings").merge(old.record("bindings"))
	fresh.remember_slot()
	game.profile = fresh
	game._bind_controls()
	game._apply_settings()
	game.back_to_menu()
	game._save()
	game.toast("Driver %d" % (i + 1) if fresh.warning.is_empty() else fresh.warning, 4.0)


func _delete(i: int) -> void:
	if i >= _slots.size() or _slots[i].empty:
		return
	if i == game.profile.slot:
		game.toast("Load another driver before deleting this one")
		return
	ui.confirm("Delete driver %d?" % (i + 1), "%s. This cannot be undone." % _slots[i].text, "Delete", func(): _erase(i))


func _erase(i: int) -> void:
	var p = game.Profile.new()
	p.select_slot(i)
	for suffix: String in ["", ".bak", ".new", ".backup-new"]:
		if FileAccess.file_exists(p.file + suffix):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p.file + suffix))
	_read_slots()
	ui._refresh_page()
	game.toast("Driver %d deleted" % (i + 1))
