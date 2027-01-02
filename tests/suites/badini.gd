extends RefCounted

const Lang = preload("res://core/badini.gd")
const Settings = preload("res://core/settings.gd")
const Options = preload("res://ui/pages/settings.gd")
const Plan = preload("res://world/plan.gd")
const Platform = preload("res://mobile/platform.gd")
const Words = preload("res://core/badini_text.gd")
const Audit = preload("res://tests/badini_audit.gd")
const Pages = preload("res://ui/pages.gd")
const Registry = preload("res://missions/registry.gd")
const Drivers = preload("res://missions/drivers.gd")
const Career = preload("res://missions/career_data.gd")
const PHONE := Vector2i(1600, 720) # twice 800 x 360, the smallest common phone held sideways
const DESKTOP := Vector2i(1280, 720)
## Names that are also words of the game: nobody may find theirs translated.
const NAMES := ["Ready", "Free drive", "Nova", "GOLD", "3 laps", "Nova joined", "Ready: Start", "BMW M4 Competition equipped", "شوفێر", "Ali 7"]

var t
var game
var ui
var shown := {} # every text drawn in Badini during the walk: what it became


func run(harness) -> void:
	t = harness
	_rules()
	_source()
	_font()
	_mixed()
	await _first()
	await _walk()
	await _instruments()
	Platform.forced = -1
	Lang.enabled = false


## In English the coast keeps its Kurdish names; the figures after one stay in order.
func _mixed() -> void:
	Lang.enabled = false
	var line := TextLine.new()
	line.direction = TextServer.DIRECTION_LTR
	var text := Lang.localize("بازاڕێ نزارکێ   +60 XP")
	line.add_string(text, Lang.FACE, 16)
	var left := {}
	for glyph: Dictionary in TextServerManager.get_primary_interface().shaped_text_get_glyphs(line.get_rid()):
		left[glyph.start] = left.size()
	var at := text.find("+60 XP")
	t._check(left[text.find("ن")] < left[at] and left[at] < left[at + 1] and left[at + 1] < left[at + 2] and left[at + 2] < left[at + 4], "figures after a Kurdish name keep their order")
	t._check(Lang.localize("Port Azure   +60 XP") == "Port Azure   +60 XP" and Lang.localize("نزارکێ") == "نزارکێ", "other texts stay as they are")


func _first() -> void:
	Platform.forced = 1
	game = await t.launch()
	if not game: return
	game.interface._activate("locale")
	t._check(Lang.enabled and Lang.localize("FREE DRIVE") == "لێخوڕینا ئازاد", "live switch")
	for key in Settings.TABLE:
		t._check(Lang.rtl(Lang.localize(Settings.label(key))), "setting " + key)
		t._check(Lang.rtl(Lang.localize(Options.ABOUT[key])), "description " + key)
	for event in preload("res://missions/registry.gd").TABLE.values():
		for field in ["title", "about", "win", "lose"]:
			t._check(Lang.rtl(Lang.localize(event[field])), "event " + event.title + " " + field)
	for chapter in preload("res://missions/career_data.gd").CHAPTERS:
		t._check(Lang.rtl(Lang.localize(chapter.title)), "chapter " + chapter.title)
		for line in chapter.intro:
			t._check(Lang.rtl(Lang.localize(line[1])), "intro " + line[1])
		for event in chapter.events:
			for field in ["title", "brief"]:
				t._check(Lang.rtl(Lang.localize(event[field])), field + " " + event.title)
			for line in event.get("talk", []) + event.get("after", []):
				t._check(Lang.rtl(Lang.localize(line[1])), "story " + line[1])
	for c in "ڤڕێڵچپۆژگکەی": t._check(Lang.FACE.has_char(c.unicode_at(0)), "font covers " + c)
	var restored = game.Profile.new()
	restored.restore()
	t._check(restored.settings.language == 1, "saved choice")
	game.profile.settings.graphics = 0
	game._apply_settings()
	game.interface._activate("badinan")
	var world = game.module("streamer")
	t._check(game.game_state == "drive" and game.player.pos.distance_to(Plan.START) < 1.0, "coast shortcut")
	t._check(game.roads.route(Plan.START, game.SPAWN).size() > 2, "route to original world")
	t._check(world._signs.any(func(node): return node.visible and Lang.rtl(node.text)), "visible Badini shop signs")
	t._check(world._signs.size() <= 16, "mobile sign budget")
	var small: int = world._squares.size()
	world._far = world.FAR
	world._near = world.NEAR
	world._plan(Plan.START, Vector2.ZERO)
	print("NOTE low mobile %d squares versus %d full range" % [small, world._squares.size()])
	t._check(small * 2 < world._squares.size(), "low mobile streaming budget")
	game.change_setting("language", -1)
	t._check(Lang.localize("Free drive") == "Free drive", "English restored")
	await t.close(game)


# --- Words --------------------------------------------------------------------

func bare(text: String) -> String:
	for mark in [Lang.MARK, Lang.FROM, Lang.TO, Lang.ALIEN]: text = text.replace(mark, "")
	return text


func _rules() -> void:
	Lang.enabled = true
	for case: Array in [["FREE DRIVE", "لێخوڕینا ئازاد"], ["3 LAPS", "3 خول"], ["12.5 KM", "12.5 کم"], ["LAP 2/3   /   FUEL 80%", "خولا 2/3   /   سۆتەمەنی 80%"],
			["BMW M4 Competition equipped", "BMW M4 Competition هاتە هەلبژارتن"], ["Pass 3 cars closely above 90 km/h", "ب لەزا پتر ژ 90 km/h ژ نێزیکی 3 ترۆمبێلان دەرباز ببە"],
			["Turn left in 200 m onto Harbour Way.", "پشتی 200 م بزڤڕە چەپێ، بۆ ڕێکا بەندەرگەهێ."], ["BMW M4 Competition", "BMW M4 Competition"], ["+40 XP", "+40 XP"], ["", ""]]:
		t._check(bare(Lang.localize(case[0])) == case[1], "%s is %s, not %s" % [case[0], case[1], bare(Lang.localize(case[0]))])
	for text in ["3 LAPS", "BMW M4 Competition equipped", "FUEL 80%"]:
		t._check(Lang.localize(Lang.localize(text)) == Lang.localize(text) and Lang.rtl(Lang.localize(text)), "a finished text stays as it is: " + text)
	for name: String in NAMES:
		t._check(Lang.localize(Lang.raw(name)) == Lang.raw(name), "a typed name is not translated: " + name)
		for text in ["Watching %s", "Press again to remove %s", "%s  (host)", "2   %s"]:
			var out := Lang.localize(text % Lang.raw(name))
			t._check(out.contains(Lang.raw(name)) and Audit.left(out).is_empty(), "%s keeps the name %s" % [text, name])
	for text in ["%s left", "%s joined", "%s is back", "%s lost the connection"]:
		t._check(Lang.localize(text % "Free drive").contains("Free drive"), "the server's news keeps the name: " + text)
	t._check(Lang.key("W / Up") == Lang.raw("W") + " / " + Lang.localize("Up") and Lang.key("Start") == Lang.raw("Start"), "keys keep what is printed on them")
	for key: String in Words.TEXT:
		var value: String = Words.TEXT[key]
		if value.count("#") != key.count("#") and not value.contains("#1") or value.count("{") != key.count("{"): t._check(false, "the same places for figures and names in: " + key)
		if key.strip_edges() != key or value.strip_edges() != value or value.is_empty(): t._check(false, "no spaces around: " + key)
		if RegEx.create_from_string("[\\x{0660}-\\x{0669}\\x{06F0}-\\x{06F9}كيىةھ]").search(value): t._check(false, "Kurdish letters and digits 0 to 9 only: " + value)
	Lang.enabled = false
	t._check(Lang.localize("Free drive") == "Free drive" and Lang.raw("Ann") == "Ann" and Lang.key("Up") == "Up", "English is left alone")


## A list of English texts that the player would see, with the line to add.
func _report(found: PackedStringArray, all: int, what: String) -> void:
	print("NOTE Badini: %d of %d %s translated" % [all - found.size(), all, what])
	for line in found: printerr("UNTRANSLATED ", line)
	t._check(found.is_empty(), "%d %s still in English; add them to core/badini_text.gd" % [found.size(), what])


func _source() -> void:
	Lang.enabled = true
	Lang.localize("?a") # reads the table
	t._check(Audit.entry("Tow %s in 7.5 km   /   F11") == "\"tow {0} in # km   /   f11\": \"\",", "a missing text is listed as the line to add: " + Audit.entry("Tow %s in 7.5 km   /   F11"))
	var texts: Dictionary = Audit.scan()
	var found := PackedStringArray()
	for text: String in texts:
		if Audit.left(Lang.localize(text)): found.append("%s   %s" % [texts[text], Audit.entry(text)])
	t._check(texts.size() > 1900, "the scripts were read")
	_report(found, texts.size(), "texts in scripts")
	# Nothing may be drawn past the translation.
	for path in ["res://interface.gd", "res://hud.gd", "res://replay/overlay.gd", "res://replay/photo_panel.gd", "res://vehicles/gauges.gd", "res://mobile/touch.gd"]:
		t._check(FileAccess.get_file_as_string(path).contains("Badini.localize("), path + " translates what it draws")
	for path in Audit._files("res://ui"): t._check(not FileAccess.get_file_as_string(path).contains("draw_string("), path + " draws text through interface.gd")
	Lang.enabled = false


## Every letter in every font of the game, joined, with a picture, and the marks without width.
func _font() -> void:
	Lang.enabled = true
	var server := TextServerManager.get_primary_interface()
	var lost := {}
	var letters := {}
	for path in ["barlow/Barlow-BlackItalic", "barlowcondensed/BarlowCondensed-ExtraBoldItalic", "barlow/Barlow-Bold", "barlow/Barlow-Medium"]:
		var font := Lang.support(load("res://fonts/%s.ttf" % path))
		for key: String in Words.TEXT:
			var text := Lang.localize(key)
			for i in text.length(): letters[text[i]] = true
			var line := TextLine.new()
			line.add_string(text, font, 20)
			for glyph: Dictionary in server.shaped_text_get_glyphs(line.get_rid()):
				if glyph.index == 0 and glyph.advance > 0.0 or not glyph.font_rid.is_valid() and not glyph.flags & TextServer.GRAPHEME_IS_VIRTUAL and glyph.advance > 0.0: lost[text.substr(glyph.start, glyph.end - glyph.start)] = key
		for text in ["Ready", "شوفێر"]:
			t._check(is_equal_approx(font.get_string_size(Lang.raw(text)).x, font.get_string_size(text).x), "marks take no room in " + path)
		# Joined letters are narrower than the same letters apart.
		t._check(font.get_string_size("بەندەرگەهـ").x < font.get_string_size("ب ە ن د ە ر گ ە ه ـ".replace(" ", "\u200c")).x + 0.01 and \
			font.get_string_size("ببب").x < font.get_string_size("ب").x * 3.0, "letters are joined in " + path)
	print("NOTE Badini: %d different characters drawn" % letters.size())
	t._check(lost.is_empty(), "every character has a glyph: %s" % lost)
	Lang.enabled = false


# --- The running game -----------------------------------------------------------

## Draw the page and look at it: text outside, cut off or on top of other text.
func look(name: String, over := "") -> void:
	ui._age = 10.0
	ui.audit = []
	ui.queue_redraw()
	await t.process_frame
	await t.process_frame
	var texts: Array = ui.audit.filter(func(item): return item[1].size.x > 3.0)
	ui.audit = null
	if over: # a question or a story covers the page
		var first := texts.find_custom(func(item): return item[0] == Lang.localize(over))
		t._check(first >= 0, name + " shows " + over)
		texts = texts.slice(maxi(0, first))
	var problems := ""
	for i in texts.size():
		var area: Rect2 = texts[i][1]
		if area.position.x < 40.0 or area.end.x > 1240.0 or area.position.y < 12.0 or area.end.y > 716.0: problems += "outside: %s   " % texts[i][0]
		if texts[i][0].ends_with("…"): problems += "cut: %s   " % texts[i][0]
		for k in i:
			if texts[k][1].grow(-1.5).intersects(area.grow(-1.5)): problems += "overlap: %s | %s   " % [texts[k][0], texts[i][0]]
		# A title has letters that reach below the line, and tabs follow close to it.
		if i == 1 and not over and ui.page != "menu" and ui._tabs.size() > 0 and area.size.y > 30.0 and area.end.y + area.size.y * 0.42 > ui._tab_rects()[0].position.y: problems += "title on the tabs   "
	t._check(texts.size() > 0 and problems.is_empty(), "%s in Badini: %s" % [name, problems.left(900)])


func _open(page: String) -> void:
	game.command(page if page in ["events", "career", "garage", "settings", "controls", "map"] else "page:" + page)
	await t.process_frame


func _walk() -> void:
	shown = {}
	Platform.forced = 1
	game = await t.launch()
	if not game: return
	ui = game.interface
	game.profile.settings.language = 1
	game.profile.settings.graphics = 0
	game._apply_settings()
	Lang.heard = shown
	Lang._done.clear()
	t._check(Lang.enabled, "the walk is in Badini")
	game.profile.xp = 90000
	game.profile.distance = 1234567.0
	for desktop: bool in [false, true]:
		Platform.forced = 0 if desktop else 1
		t.root.size = DESKTOP if desktop else PHONE
		ui.touch = not desktop
		await t.process_frame
		ui._layout()
		ui._build()
		var label := "%s by %s" % ["%s", "mouse" if desktop else "touch"]
		await look(label % "menu")
		for page: String in Pages.TABLE:
			if page in ["menu", "pause", "result", "replay", "testdrive", "lobby"]: continue
			await _open(page)
			var tabs: int = ui._tabs[0].size() if not ui._tabs.is_empty() else 1
			for tab in tabs:
				if tab: ui._tab(1)
				await look((label % page) + " %d" % tab)
				var rows: int = ui.panel.size()
				for i in rows if page not in ["garage", "bindings"] else 0: # what each row says about itself
					ui._move(i)
					ui.queue_redraw()
					await t.process_frame
					if page in ["events", "settings", "tuning"]: await look((label % page) + " %d %s" % [tab, ui.panel[i].key])
			ui.end_typing()
			game.back_to_menu()
		game.change_setting("text_size", 2)
		for page in ["settings", "garage", "career", "events", "driver"]:
			await _open(page)
			for tab in ui._tabs[0].size() if not ui._tabs.is_empty() else 1:
				if tab: ui._tab(1)
				await look((label % page) + " %d in the largest text" % tab)
			game.back_to_menu()
		game.change_setting("text_size", -2)
		await _career_pages(label)
		await _questions(label)
	await _drives()
	await _online_pages()
	var found := PackedStringArray()
	for text: String in shown:
		if Audit.left(shown[text]): found.append("%s   (shown: %s)" % [Audit.entry(text), bare(shown[text])])
	_report(found, shown.size(), "texts shown by the running game")
	t._check(shown.size() > 900, "the walk saw the game (%d texts)" % shown.size())
	Lang.heard = null
	t.root.size = DESKTOP
	await t.close(game)


func _career_pages(label: String) -> void:
	await _open("career")
	for chapter: Dictionary in Career.CHAPTERS:
		ui.story(chapter.intro, func(): pass)
		for i in chapter.intro.size():
			ui._story.index = i
			await look((label % "story") + " %s %d" % [chapter.title, i], Drivers.TABLE.get(chapter.intro[i][0], {}).get("name", chapter.intro[i][0]).to_upper())
		ui._story = {}
	game.back_to_menu()


func _questions(label: String) -> void:
	for case: Array in [["Quit the game?", "Free drive is saved. An event in progress is lost.", "Quit"], ["Start a new career?", "Driver 2 begins from zero. The current driver stays in slot 1.", "Start"],
			["The game closed itself", "It stopped while driving. Graphics are now on Low to be safe. Report: /storage/emulated/0/Android/data/redline/files/crash-1.txt", "OK"]]:
		ui.confirm(case[0], case[1], case[2], func(): pass)
		await look(label % ("question " + case[0]), case[0].to_upper())
		ui.close_dialog()


## Every kind of event for a moment, then its result, both ways.
func _drives() -> void:
	Platform.forced = 0
	var hud = game.hud
	for mode: String in Registry.TABLE:
		if mode == "online": continue
		game.start_mode(mode)
		for i in 12: await t.physics_frame
		game.countdown = 0.0
		for i in 40: await t.physics_frame
		for won: bool in [true, false]:
			if game.activity: game.activity.won = won
			hud.queue_redraw()
			await t.process_frame
		game.pause_drive()
		ui.touch = false
		await look("pause in " + mode)
		game._finish(mode.length() % 2 == 0, "Time up", 61.5)
		await look("result of " + mode)
		game.back_to_menu()
	# The driver's messages.
	game.start_mode("free")
	for i in 20: await t.physics_frame
	for id: String in game.module("coach").TIPS: Lang.localize(game.module("coach").text(id))
	for spot in [[3.0, 200.0], [1010.0, 3.5]]:
		game.nav.navigate(Vector2(spot[0], spot[1]))
		game.module("guide").distance = 120.0
		for i in 30: await t.physics_frame
		Lang.localize(game.nav.instruction())
		Lang.localize(game.module("guide").instruction())
	game.pause_drive()
	game.command("map")
	await look("map while driving")
	game.command("back")
	game.command("photo")
	await t.process_frame
	var studio = game.module("photo")
	studio.open = true
	for touch: bool in [false, true]:
		ui.touch = touch
		for row in studio.ROWS.size():
			for i in 6: studio.adjust(studio.ROWS[row][0], 1)
			studio._panel.queue_redraw()
			await t.process_frame
	for item: Array in studio._panel.BUTTONS: _fits(item)
	# The list is mirrored: the left arrow goes on, a name at the right does nothing.
	var at := func(x: float) -> Vector2: return ui.inset + Vector2(studio._panel.LEFT + x, 100) * ui.unit
	t._check(studio._panel.direction_at(at.call(30.0)) == 1 and studio._panel.direction_at(at.call(240.0)) == -1 and studio._panel.direction_at(at.call(400.0)) == 0, "the photo list is mirrored for fingers")
	ui.touch = false
	game.command("back")
	await t.process_frame
	var replay = game.module("replay")
	t._check(replay.can_watch() and replay.watch(), "there is a replay to look at")
	for touch: bool in [false, true]:
		ui.touch = touch
		for view in replay.viewer.VIEWS.size():
			replay.viewer.change_view(1)
			for i in 2: await t.process_frame
	for item: Array in replay.viewer._overlay.buttons(): _fits(item)
	ui.touch = false
	game.back_to_menu()


## The words of a button in the photo studio or the replay can be read.
func _fits(item: Array) -> void:
	var words := Lang.localize(item[0])
	var px := Lang.fit(ui.bold, words, 18, item[1] - 10.0)
	t._check(px >= 13 and ui.bold.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x <= item[1] - 8.0, "button %s is %d px" % [item[0], px])


## The lobby with two drivers whose names are words of the game.
func _online_pages() -> void:
	var online = game.module("online")
	online.host("Free drive", "", 8, false, 0)
	var guest = load("res://net/client.gd").new(game.roads, load("res://net/enet_client.gd").new())
	guest.open("127.0.0.1", online.server.port, "Ready", preload("res://net/protocol.gd").default_look())
	var wait := func(frames: int) -> void:
		for i in frames:
			await t.physics_frame
			guest.poll(1.0 / 60.0)
			if i % 4 == 0: OS.delay_msec(1)
	await wait.call(120)
	guest.say("Ready")
	await wait.call(40)
	for touch: bool in [false, true]:
		Platform.forced = int(touch)
		t.root.size = PHONE if touch else DESKTOP
		ui.touch = touch
		await t.process_frame
		ui._layout()
		game.command("page:lobby")
		await wait.call(4)
		await look("lobby on the road")
		if not touch: ui._activate("mode")
		for i in 5:
			await wait.call(30)
			if game.game_state != "lobby": game.command("page:lobby") # free roam starts at once
			await wait.call(2)
			await look("lobby %d" % i)
			if i < 4 and not touch: ui._activate("mode")
	t._check(shown.keys().any(func(text): return text.begins_with(Lang.raw("Ready"))), "the guest is in the list")
	for text: String in shown:
		if text.contains("Ready") and not text.contains(Lang.ALIEN): t._check(shown[text].contains("Ready") or text in ["Ready", "Ready to drive"], "a name was translated: " + text)
	guest.close()
	online.leave()
	game.back_to_menu()


## The instruments with everything on, in both shapes.
func _instruments() -> void:
	Lang.enabled = true
	var view := SubViewport.new()
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	t.root.add_child(view)
	var roads = load("res://roads.gd").new()
	view.add_child(roads)
	roads.setup()
	var hud = load("res://hud.gd").new()
	view.add_child(hud)
	hud.setup(roads)
	var free := {"pos": Vector2(-480, 265), "yaw": 0.0, "speed": 187.0, "gear": 4, "rpm": 7600.0, "nitro": 0.4, "district": "Azure airfield", "mode": "free", "keys": true,
		"fuel": 0.1, "low_fuel": true, "engine_temp": 0.9, "damage": 0.4, "heat": 3, "police_state": "search", "message": "Low fuel   /   Harbor Fuel in 120 m", "target": Vector2(-480, -100),
		"guide": "Northwood Road   /   120 m   /   3 min", "tip": "Patrols noticed you. Get out of sight and stay there until the bar fills.", "prompt": "F   Roadside assistance   /   Free"}
	var race := free.duplicate()
	race.erase("guide")
	race.merge({"mode": "endurance", "event_title": "The Commission   3/3", "rank": 3, "total": 6, "lap": 2, "laps": 4, "clock": 512.3, "heat": 0,
		"info": "FUEL LOW   /   STOP IN THE BLUE PIT BOX", "need": "FINISH UNDER 3:20.00", "need_failed": true, "medals": [100.0, 200.0, 300.0], "medal_unit": "time", "medal_value": 150.0,
		"standings": [["Nova", 9.0, false, 1.2], ["YOU", 7.0, true, 0.0], ["Tomas", 6.0, false, -3.1], [Lang.raw("Ready"), 5.0, false, -999.0]], "timer": {"label": "TIME LEFT", "value": 71.0, "warn": true},
		"big": {"label": "AVERAGE", "text": "146.2 KM/H", "note": "x2.4"}, "wrong_way": true, "split": "+0.42", "meters": [{"label": "COMFORT", "value": 0.4}, {"label": "PROGRESS", "value": 0.8}],
		"notice": {"title": "ACHIEVEMENT", "text": "Fixture of the Night", "tint": "gold"}, "notice_time": 2.0,
		"subtitle": {"who": "mika", "text": "Bring it by the shop. I will fix what is wrong. All of it."}}, true)
	var Layout = load("res://mobile/layout.gd")
	Platform.forced_insets = Vector4(60, 0, 30, 20)
	for touch: bool in [true, false]:
		Platform.forced = int(touch)
		view.size = PHONE if touch else DESKTOP
		for state: Dictionary in [free.duplicate(), race.duplicate()]:
			state.scale = 1.0
			var areas: Array[Rect2] = []
			if touch:
				state.keys = false
				var mm: float = Layout.per_mm(Vector2(PHONE))
				areas.assign(Layout.arrange(Layout.keys(false, 1), Platform.safe_rect(Vector2(PHONE)), Layout.factor(mm), Layout.least(mm), {}).values())
				state.occupied = areas
				for key in ["big", "wrong_way", "split", "meters", "need"]: state.erase(key)
			for i in 3:
				hud.audit = []
				hud.update_hud(state)
				await t.process_frame
				await t.process_frame
			var problems := ""
			var texts: Array = hud.audit.filter(func(item): return item[1].size.x > 3.0)
			for i in texts.size():
				var area: Rect2 = texts[i][1]
				if Audit.left(texts[i][0]): problems += "English: %s   " % texts[i][0]
				if not Rect2(Vector2(2, 2), hud._view - Vector2(4, 4)).encloses(area): problems += "outside: %s   " % texts[i][0]
				for k in i:
					if texts[k][1].grow(-1.0).intersects(area.grow(-1.0)): problems += "overlap: %s | %s   " % [texts[k][0], texts[i][0]]
			t._check(texts.size() > 8 and problems.is_empty(), "instruments in Badini, %s %s: %s" % ["touch" if touch else "keys", state.mode, problems.left(900)])
			# The words on the dial: large enough, inside the ring and clear of its numbers.
			for word: Array in [["SHIFT UP", {"gearbox": 1}], ["LIMIT", {"limiter": true}], ["DRIFT", {"drift": 0.7, "rpm": 4000.0}]]:
				var now: Dictionary = state.duplicate()
				now.merge({"rpm": 7590.0, "redline": 7600.0}, true)
				now.merge(word[1], true)
				hud.audit = []
				hud.update_hud(now)
				await t.process_frame
				await t.process_frame
				var at: int = hud.audit.find_custom(func(item): return item[0] == Lang.localize(word[0]))
				t._check(at >= 0 and Lang.rtl(hud.audit[at][0]), "the dial says %s in Badini" % word[0])
				if at < 0: continue
				var area: Rect2 = hud.audit[at][1]
				var center: Vector2 = hud._dial_at * hud._scale + hud._base
				var hit := ""
				for k in hud.audit.size():
					if k != at and hud.audit[k][1].size.x > 3.0 and hud.audit[k][1].grow(-1.0).intersects(area.grow(-1.0)): hit += hud.audit[k][0] + " "
				t._check(area.size.y >= 0.74 * 12.0 and hit.is_empty(), "%s on the dial by %s is %.1f high at %s of %s, over: %s" % [word[0], "touch" if touch else "keys", area.size.y, area, center, hit])
	Platform.forced_insets = Vector4(-1, -1, -1, -1)
	view.free()
	Lang.enabled = false
