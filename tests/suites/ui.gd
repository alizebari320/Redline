extends RefCounted
## Menu pages: layout, navigation with every device, dialogs, story lines,
## scrolling and driver slots.

const Pages = preload("res://ui/pages.gd")
const Data = preload("res://missions/career_data.gd")
const Registry = preload("res://missions/registry.gd")

var game
var ui
var t
var cut: Array = []


func run(harness) -> void:
	t = harness
	game = await t.launch()
	if not game:
		return
	ui = game.interface
	game.profile.xp = 90000
	game.profile.max_speed = 401.0
	game.profile.distance = 1234567.0
	await _layout()
	await _palettes()
	_navigation()
	_gamepad()
	_mouse()
	_dialogs()
	_story()
	await _text()
	await _result_page()
	_garage()
	await _map()
	_slots()
	_coach()
	await t.close(game)
	await _hud()


func _coach() -> void:
	var coach = game.module("coach")
	game.profile.record("tips").clear()
	game.start_mode("free")
	for i in 240: coach.drive_step(1.0 / 60.0)
	var state := {}
	coach.hud(state)
	t._check(state.get("tip", "").contains("W accelerates"), "the first drive explains the pedals with the bound keys")
	game.start_mode("free")
	for i in 600: coach.drive_step(1.0 / 60.0)
	t._check(coach._tip != "drive", "a tip is shown once")
	game.profile.record("tips").clear()
	game.change_setting("hints", -1)
	game.start_mode("free")
	for i in 300: coach.drive_step(1.0 / 60.0)
	t._check(coach._tip.is_empty(), "tips can be turned off")
	game.change_setting("hints", 1)
	for id: String in coach.TIPS:
		t._check(not coach.text(id).contains("{"), "tip names its keys: " + id)
	game.back_to_menu()


## Every instrument at once, at every shape of screen and instrument size.
func _hud() -> void:
	var view := SubViewport.new()
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	t.root.add_child(view)
	var roads = load("res://roads.gd").new()
	view.add_child(roads)
	roads.setup()
	var hud = load("res://hud.gd").new()
	view.add_child(hud)
	hud.setup(roads)
	var empty := {"pos": Vector2(-480, 265), "yaw": 0.0, "speed": 187.0, "gear": 4, "rpm": 7600.0, "nitro": 0.4, "district": "Harbor industrial park",
		"mode": "free", "keys": true, "fuel": -1.0, "engine_temp": -1.0}
	var race := empty.duplicate()
	race.merge({"mode": "endurance", "event_title": "Final: The Long Goodbye   3/3", "rank": 3, "total": 6, "lap": 2, "laps": 4, "clock": 512.3,
		"info": "FUEL LOW   /   STOP IN THE BLUE PIT BOX", "need": "FINISH UNDER 3:20.00", "need_failed": true, "medals": [100.0, 200.0, 300.0],
		"medal_unit": "time", "medal_value": 150.0, "standings": [["Nova", 9.0, false, 1.2], ["Ines", 8.0, false, 0.4], ["YOU", 7.0, true, 0.0],
		["Tomas", 6.0, false, -3.1], ["Bruno", 5.0, false, -12.0], ["Orson", 4.0, false, -41.0]], "target": Vector2(-480, -100),
		"timer": {"label": "TIME LEFT", "value": 71.0, "warn": true}, "big": {"label": "AVERAGE", "text": "146.2 KM/H", "note": "x2.4"},
		"split": "+0.42", "split_good": false, "wrong_way": true, "message": "Back on the road", "detail": 2, "heat": 4, "police_state": "search",
		"search_center": Vector2(-400, 200), "search_radius": 160.0, "escape_progress": 0.4, "fps": 144, "drift": 0.6, "limiter": true, "gearbox": 2, "clutch": 0.5,
		"fuel": 0.1, "low_fuel": true, "engine_temp": 0.9, "tires": PackedFloat32Array([1, 0.2, 0.7, 1]), "signals": 2, "signal_lit": true, "damage": 0.4,
		"meters": [{"label": "COMFORT", "value": 0.4, "tint": "red"}, {"label": "PROGRESS", "value": 0.8, "tint": "ice"}],
		"notice": {"title": "ACHIEVEMENT", "text": "Fixture of the Night", "tint": "gold"}, "notice_time": 2.0, "prompt": "F   Roadside assistance   /   Free",
		"subtitle": {"who": "tomas", "text": "You brake where I accelerate. Keep doing that, it is very relaxing to watch from here."},
		"tip": "Patrols noticed you. Get out of sight and stay there until the bar fills.", "redline": 12500.0, "high_beam": true,
		"places": [Vector2(-470, 200), {"kind": "fuel", "title": "x", "road": Vector2(-480, 100), "side": Vector2(1, 0)}],
		"roadblocks": PackedVector2Array([Vector2(-480, 180)]), "hideouts": PackedVector2Array([Vector2(-440, 260)]), "helicopter": Vector2(-300, 0)}, true)
	for size: Vector2i in [Vector2i(1280, 720), Vector2i(1920, 1080), Vector2i(2560, 1440), Vector2i(3440, 1440), Vector2i(1280, 960)]:
		view.size = size
		for step: float in [0.9, 1.0, 1.15, 1.3]:
			for look: Dictionary in [empty, race]:
				var state := look.duplicate()
				state.scale = step
				state.gamepad = step == 1.0
				hud.audit = []
				hud.update_hud(state)
				await t.process_frame
				await t.process_frame
				var problems := ""
				hud.audit = hud.audit.filter(func(item): return item[1].size.x > 3.0)
				for i in hud.audit.size():
					var area: Rect2 = hud.audit[i][1]
					if area.size.x <= 3.0: continue
					if not Rect2(Vector2(4, 4), hud._view - Vector2(8, 8)).encloses(area): problems += "outside: %s   " % hud.audit[i][0]
					for k in i:
						if hud.audit[k][1].grow(-1.0).intersects(area.grow(-1.0)):
							problems += "overlap: %s | %s   " % [hud.audit[k][0], hud.audit[i][0]]
				t._check(hud.audit.size() > 8 and problems.is_empty(), "HUD %s at %d%% %s" % [size, roundi(step * 100), problems.left(400)])
	view.free()


func key(code: int) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = true
	game._input(event)


func pad(button: int) -> void:
	for down: bool in [true, false]:
		var event := InputEventJoypadButton.new()
		event.button_index = button
		event.pressed = down
		game._input(event)


func click(at: Vector2, button := MOUSE_BUTTON_LEFT) -> void:
	for down: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = ui.inset + at * ui.unit
		event.button_index = button
		event.pressed = down
		game._input(event)


## Draw the page once and report text that leaves the page, collides with other
## text or had to be cut off.
func inspect(name: String) -> void:
	ui._age = 10.0
	ui.audit = []
	ui.queue_redraw()
	await t.process_frame
	await t.process_frame
	var texts: Array = ui.audit.filter(func(item): return item[1].size.x > 3.0)
	ui.audit = null
	var problems := ""
	for i in texts.size():
		var area: Rect2 = texts[i][1]
		if area.size.x <= 0.0: continue
		if area.position.x < 48.0 or area.end.x > 1236.0 or area.position.y < 20.0 or area.end.y > 712.0:
			problems += "outside: %s   " % texts[i][0]
		if texts[i][0].ends_with("…") and texts[i][0] != "…":
			problems += "cut: %s   " % texts[i][0]
		for k in i:
			var other: Rect2 = texts[k][1]
			if other.grow(-1.0).intersects(area.grow(-1.0)):
				problems += "overlap: %s | %s   " % [texts[k][0], texts[i][0]]
	t._check(texts.size() > 2 and problems.is_empty(), "%s layout (%d texts) %s" % [name, texts.size(), problems.left(500)])


func each_row(name: String) -> void:
	for i in ui.panel.size():
		ui._move(i)
		await inspect("%s row %d" % [name, i])
		t._check(ui.row_shown(ui.panel[i]), "%s row %d is visible when selected" % [name, i])


func _layout() -> void:
	for page: String in Pages.TABLE:
		if page in ["result", "pause", "menu", "events", "career", "garage", "settings"] or not Pages.TABLE[page].begins_with("res://ui/pages/"):
			continue
		game.command(page if page in ["controls", "map"] else "page:" + page)
		await inspect(page)
		game.command("back")
		t._check(game.game_state == "menu", page + " returns to the menu")
	await inspect("menu")
	game.command("events")
	for i in Registry.CATEGORIES.size():
		await each_row("events %d" % i)
		key(KEY_E)
	game.command("back")
	game.command("career")
	for i in Data.CHAPTERS.size():
		await each_row("career %d" % i)
		key(KEY_E)
	# The same pages when everything is open and won.
	for chapter: Dictionary in Data.CHAPTERS:
		for event: Dictionary in chapter.events:
			game.module("career").done()[event.id] = 3
	game.profile.career = 5
	for i in Data.CHAPTERS.size():
		await each_row("open career %d" % i)
		key(KEY_E)
	game.command("back")
	game.command("settings")
	var about: Dictionary = ui.custom().ABOUT
	for setting: String in ui.Settings.TABLE:
		t._check(about.has(setting), "the settings page explains " + setting)
	for i in ui.Settings.PAGES.size():
		await each_row("settings %d" % i)
		key(KEY_E)
	game.command("back")
	game.command("garage")
	await each_row("garage")
	game.command("back")
	game.command("page:driver")
	for i in 5:
		await inspect("driver %d" % i)
		if i == 1: await each_row("achievements")
		key(KEY_E)
	game.command("back")
	for mode in ["circuit", "race", "taxi"]:
		game.start_mode(mode)
		game.pause_drive()
		await inspect("pause " + mode)
		game.command("map")
		await inspect("map " + mode)
		game.back_to_menu()


func _palettes() -> void:
	for palette in 3:
		game.profile.settings.colors = palette
		game.profile.settings.contrast = 1
		game.command("events")
		await inspect("palette %d" % palette)
		game.command("back")
	t._check(ui.tone("red") != ui.PALETTES.red[0], "the palette changes the accents")
	game.profile.settings.colors = 0
	game.profile.settings.contrast = 0


func _navigation() -> void:
	game.command("events")
	t._check(ui.panel[0].key == "race" and ui.focus == 0, "the street race stays first")
	key(KEY_UP)
	t._check(ui.focus == ui.panel.size() - 1, "up wraps to the last row")
	key(KEY_DOWN)
	t._check(ui.focus == 0, "down wraps to the first")
	key(KEY_E)
	t._check(ui.focus == 0 and ui.panel[0].key == "time", "E opens the next category")
	key(KEY_Q)
	key(KEY_Q)
	t._check(ui.panel.any(func(row): return row.key == "bazaar_circuit"), "Q wraps to the last category")
	key(KEY_ESCAPE)
	t._check(game.game_state == "menu", "escape goes back")
	var reachable := {}
	for i in ui.panel.size():
		reachable[ui.panel[ui.focus].key] = true
		key(KEY_DOWN)
	t._check(reachable.has("page:driver") and reachable.has("career") and reachable.size() == ui.panel.size(), "every menu entry is reachable")


func _gamepad() -> void:
	pad(JOY_BUTTON_DPAD_DOWN)
	pad(JOY_BUTTON_A)
	t._check(game.game_state == "events" and game.using_pad, "the gamepad opens a page")
	pad(JOY_BUTTON_RIGHT_SHOULDER)
	t._check(ui.panel[0].key == "race", "RB wraps to the first category")
	pad(JOY_BUTTON_B)
	t._check(game.game_state == "menu", "B goes back")
	# Holding a direction repeats; releasing it stops.
	game.command("page:driver")
	pad(JOY_BUTTON_RIGHT_SHOULDER)
	var event := InputEventJoypadButton.new()
	event.button_index = JOY_BUTTON_DPAD_DOWN
	event.pressed = true
	game._input(event)
	t._check(ui.focus == 1, "one step at once")
	for i in 40: ui._process(0.05)
	t._check(ui.focus > 8, "holding the pad scrolls a long list")
	event.pressed = false
	game._input(event)
	var at: int = ui.focus
	for i in 20: ui._process(0.05)
	t._check(ui.focus == at, "releasing it stops")
	t._check(ui._scroll > 0.0 and ui.row_shown(ui.panel[ui.focus]), "the list follows the selection")
	pad(JOY_BUTTON_B)
	key(KEY_F1)


func _mouse() -> void:
	ui.show_screen("menu", 0)
	click(ui.panel[1].rect.get_center())
	t._check(game.game_state == "events", "a click opens a page")
	click(ui._tab_rects()[2].get_center())
	t._check(ui.panel[0].key == "drift", "tabs answer clicks")
	click(Vector2(400, 300), MOUSE_BUTTON_RIGHT)
	t._check(game.game_state == "menu", "the right button goes back")
	game.command("page:driver")
	click(ui._tab_rects()[1].get_center())
	var first: int = ui.focus
	for i in 12: click(Vector2(300, 400), MOUSE_BUTTON_WHEEL_DOWN)
	t._check(ui.focus == first + 12 and ui._scroll > 0.0, "the wheel scrolls")
	var hidden: Dictionary = ui.panel[0]
	t._check(not ui.row_shown(hidden), "rows outside the list are hidden")
	click(hidden.rect.get_center() - Vector2(0, ui._scroll))
	t._check(ui.focus == first + 12, "and do not take clicks")
	game.command("back")
	game.command("career")
	click(ui.custom()._lamp(3))
	t._check(ui.custom()._chapter == 3, "chapter lamps answer clicks")
	game.command("back")


func _dialogs() -> void:
	ui._activate("quit")
	t._check(ui.dialog_open() and not game.quitting, "quitting asks first")
	key(KEY_ENTER)
	t._check(not ui.dialog_open() and not game.quitting, "the safe answer is preselected")
	ui._activate("quit")
	key(KEY_ESCAPE)
	t._check(not ui.dialog_open() and game.game_state == "menu", "escape closes only the dialog")
	var asked := [false]
	ui.confirm("Test", "Text", "Yes", func(): asked[0] = true)
	key(KEY_RIGHT)
	key(KEY_ENTER)
	t._check(asked[0], "the other answer runs the action")
	ui.confirm("Test", "Text", "Yes", func(): asked[0] = false)
	click(ui._dialog_rects()[1].get_center())
	t._check(not asked[0], "dialogs answer clicks")
	game.start_mode("circuit")
	game.pause_drive()
	ui._activate("menu")
	t._check(ui.dialog_open() and game.activity != null, "leaving an event asks first")
	key(KEY_RIGHT)
	key(KEY_ENTER)
	t._check(game.game_state == "menu" and game.activity == null, "and then leaves")


func _story() -> void:
	var told := [0]
	ui.story([["nova", "One."], ["dez", "Two."]], func(): told[0] += 1)
	game.profile.settings.reduced_motion = 1
	key(KEY_DOWN)
	t._check(ui.story_open(), "other keys do nothing during a story")
	key(KEY_ENTER)
	t._check(ui.story_open() and ui._story.index == 1, "enter continues")
	key(KEY_ENTER)
	t._check(not ui.story_open() and told[0] == 1, "the last line ends it")
	ui.story([["nova", "One."], ["dez", "Two."]], func(): told[0] += 1)
	key(KEY_ESCAPE)
	t._check(not ui.story_open() and told[0] == 2 and game.game_state == "menu", "escape skips it")
	game.profile.settings.reduced_motion = 0
	game.profile.record("career").clear()
	game.profile.career = 0
	game.command("career")
	ui._activate("coast1")
	t._check(ui.story_open(), "the first event of a chapter is introduced")
	key(KEY_ESCAPE)
	t._check(game.mode == "drag" and game.career_mode, "and then starts")
	game.back_to_menu()


func _text() -> void:
	ui.draw.connect(_long_text, CONNECT_ONE_SHOT)
	ui.audit = []
	ui.queue_redraw()
	await t.process_frame
	await t.process_frame
	t._check(cut[0][1].size.x <= 121.0 and cut[0][0].ends_with("…"), "long text ends in dots inside its width")
	t._check(cut[1][0] == "Slightly long" and cut[1][1].size.x <= 111.0, "slightly long text only shrinks")
	ui.audit = null


func _long_text() -> void:
	ui.audit.clear()
	ui._text(ui.bold, "A very long sentence that cannot possibly fit", 100, 100, 20, Color.WHITE, HORIZONTAL_ALIGNMENT_LEFT, 120)
	ui._text(ui.bold, "Slightly long", 100, 100, 20, Color.WHITE, HORIZONTAL_ALIGNMENT_LEFT, 110)
	cut = ui.audit.duplicate()


func _result_page() -> void:
	var career = game.module("career")
	career.launch("coast1")
	game.events.clock = 20.0
	game.events.finish(true, "Won by 1.2 seconds")
	game._finish(true, "Won by 1.2 seconds", 20.0)
	t._check(ui.panel[0].key == "next_event" and ui.focus == 0, "a won career event offers the next one")
	await inspect("result")
	ui._activate("next_event")
	key(KEY_ESCAPE)
	t._check(career.active.get("id") == "coast2" or ui.story_open(), "and starts it")
	for id: String in ["coast2", "coast3", "coast4", "coast5", "harbor1", "harbor2", "harbor3", "harbor4", "harbor5", "harbor6"]:
		career.done()[id] = 1
	game.profile.career = 5
	var cup := ""
	for chapter: Dictionary in Data.CHAPTERS:
		for event: Dictionary in chapter.events:
			if event.mode == "cup" and cup.is_empty(): cup = event.id
	for chapter: Dictionary in Data.CHAPTERS:
		for event: Dictionary in chapter.events:
			if event.id == cup: break
			career.done()[event.id] = 3
	game.profile.reputation = 9999
	t._check(career.launch(cup), "a cup starts")
	game.activity.clock = 90.0
	game.activity.finish(true, "First of five by 2.1 seconds")
	game._finish(true, game.activity.result_text, 90.0)
	t._check(ui.panel[0].key == "next_round", "a cup offers its next round")
	await inspect("cup result")
	game.back_to_menu()


func _garage() -> void:
	game.command("garage")
	var before: int = game.garage_id
	key(KEY_E)
	t._check(game.garage_id != before, "E shows the next car")
	t._check(game.profile.active == before and game.profile.cars[game.garage_id].owned, "preview keeps the equipped car")
	ui._activate("equip")
	t._check(not ui.dialog_open() and game.profile.active == game.garage_id, "one action equips the preview")
	for part: String in game.profile.PARTS:
		t._check(ui.panel.any(func(row): return row.key == part), part + " can be upgraded")
	ui._activate("brakes")
	t._check(game.profile.cars[game.garage_id].brakes == 1 and game.profile.credits == 0, "free upgrades from the list")
	for row in ui.panel:
		t._check(not row.key.begins_with("page:") or Pages.TABLE.has(row.key.trim_prefix("page:")), "garage links only to pages that exist")
	game.command("back")


func _map() -> void:
	game.start_mode("free")
	await t.process_frame
	await t.process_frame
	var radar: Vector2 = game.hud.minimap_center
	click((radar - ui.inset) / ui.unit, MOUSE_BUTTON_RIGHT)
	t._check(game.game_state == "drive", "right click on the minimap leaves the drive alone")
	click((radar - ui.inset) / ui.unit)
	t._check(game.game_state == "map", "left click on the minimap opens the map")
	if game.game_state != "map": return
	var map = ui.custom()
	var at: Vector2 = map.AREA.get_center() + Vector2(100, 40)
	var world: Vector2 = map.to_world(at)
	click(at, MOUSE_BUTTON_WHEEL_UP)
	t._check(map._zoom > 1.0 and map.to_world(at).distance_to(world) < 40.0, "the wheel zooms at the pointer")
	click(map.to_map(Vector2(480, 0)))
	t._check(game.nav.target.is_finite() and game.nav.target.distance_to(Vector2(480, 0)) < 30.0, "a click sets the destination")
	var marked := {}
	for place: Variant in map.places(): marked[place.kind] = marked.get(place.kind, 0) + 1
	t._check(marked.get("fuel", 0) > 5 and marked.get("repair", 0) > 3 and marked.get("dealer", 0) > 1 and marked.has("garage"), "stations, garages and dealers stay on the map with a destination set %s" % [marked])
	ui._activate("mode")
	t._check(game.profile.settings.gps_route == 1 and game.nav.mode == 1 and game.game_state == "map", "the map switches to the shortest route")
	ui._activate("mode")
	var center: Vector2 = map._center
	for step in 3:
		var event: InputEventMouse = InputEventMouseButton.new() if step != 1 else InputEventMouseMotion.new()
		event.position = ui.inset + (at + Vector2(60, 0) * mini(step, 1)) * ui.unit
		if step != 1:
			event.button_index = MOUSE_BUTTON_LEFT
			event.pressed = step == 0
		game._input(event)
	t._check(map._center.x < center.x, "dragging moves the map")
	t._check(game.nav.target.distance_to(Vector2(480, 0)) < 30.0, "without changing the destination")
	ui._activate("clear")
	t._check(not game.nav.target.is_finite(), "the destination can be cleared")
	click(map.CLOSE.get_center())
	t._check(game.game_state == "drive", "the map X resumes driving")
	game.start_mode("drag")
	key(KEY_M)
	t._check(game.game_state == "map", "M opens the map in countdown")
	click(map.CLOSE.get_center())
	t._check(game.game_state == "countdown", "closing the map restores the countdown")
	game.back_to_menu()


func _slots() -> void:
	game.profile.xp = 4321
	game.command("page:driver")
	click(ui._tab_rects()[3].get_center())
	t._check(ui.panel.size() == game.profile.SLOTS, "every slot is listed")
	key(KEY_X)
	t._check(not ui.dialog_open(), "the current driver cannot be deleted")
	key(KEY_DOWN)
	key(KEY_ENTER)
	t._check(ui.dialog_open(), "starting a new driver asks first")
	key(KEY_RIGHT)
	key(KEY_ENTER)
	t._check(game.profile.slot == 1 and game.profile.wins == 0 and game.profile.credits == 0 and game.game_state == "menu", "a new driver starts fresh")
	t._check(game.Profile.last_slot() == 1, "and is loaded next time")
	game.command("page:driver")
	ui.focus = 0
	key(KEY_ENTER)
	key(KEY_RIGHT)
	key(KEY_ENTER)
	t._check(game.profile.slot == 0 and game.profile.xp == 4321, "the first driver comes back")
	game.command("page:driver")
	key(KEY_DOWN)
	key(KEY_X)
	t._check(ui.dialog_open(), "deleting asks first")
	key(KEY_ENTER)
	t._check(not ui.custom()._slots[1].empty, "cancel keeps the driver")
	key(KEY_X)
	key(KEY_RIGHT)
	key(KEY_ENTER)
	t._check(ui.custom()._slots[1].empty and not ui.custom()._slots[0].empty, "delete removes only that driver")
	game.command("back")
