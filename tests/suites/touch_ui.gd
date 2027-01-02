extends RefCounted
## Everything in the menus with fingers only: real touch events go through the engine,
## which turns the first finger into a mouse, as on a phone.

const Pages = preload("res://ui/pages.gd")
const Platform = preload("res://mobile/platform.gd")
const HUD_INSETS := Vector4(90, 0, 40, 24)
const SHAPES := [Vector2(1280, 720), Vector2(1560, 720), Vector2(1680, 720), Vector2(1280, 960)]

var t
var game
var ui


func run(harness) -> void:
	t = harness
	Platform.forced = 1
	Platform.forced_insets = Vector4(80, 0, 30, 20)
	game = await t.launch()
	if game:
		ui = game.interface
		await _pages()
		await _lists()
		await _garage()
		await _drive_last_car()
		await _map()
		await _settings()
		await _typing()
		await _others()
		await _viewers()
		await _wording()
		await t.close(game)
		await _hud()
	Platform.forced = -1
	Platform.forced_insets = Vector4(-1, -1, -1, -1)


# --- Fingers -----------------------------------------------------------------

func screen(at: Vector2) -> Vector2:
	return t.root.get_final_transform() * (ui.inset + at * ui.unit)


func finger(at: Vector2, down: bool, index := 0, canceled := false) -> void:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.position = screen(at)
	event.pressed = down
	event.canceled = canceled
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func slide(from: Vector2, to: Vector2, index := 0) -> void:
	var event := InputEventScreenDrag.new()
	event.index = index
	event.position = screen(to)
	event.relative = screen(to) - screen(from)
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func tap(at: Vector2) -> void:
	finger(at, true)
	finger(at, false)
	await t.process_frame
	await t.process_frame


func drag(from: Vector2, to: Vector2, steps := 8) -> void:
	finger(from, true)
	for i in steps:
		slide(from.lerp(to, float(i) / steps), from.lerp(to, (i + 1.0) / steps))
		await t.process_frame
	finger(to, false)
	await t.process_frame


## A drag that comes to rest before the finger lifts, so that nothing is thrown.
func carry(from: Vector2, to: Vector2) -> void:
	finger(from, true)
	for i in 8:
		slide(from.lerp(to, i / 8.0), from.lerp(to, (i + 1.0) / 8.0))
		await t.process_frame
	for i in 10: await t.process_frame
	finger(to, false)
	await t.process_frame


## Tap a row by its key, dragging the list until it is there. side: -1, 1 for the arrows.
func row(key: String, side := 0) -> bool:
	for tries in 40:
		for item: Dictionary in ui.panel:
			if item.key != key: continue
			var area: Rect2 = ui.row_rect(item)
			if not ui.row_shown(item):
				var middle: float = (ui._list.x + ui._list.y) * 0.5
				await drag(Vector2(200, middle), Vector2(200, middle + (-90 if area.end.y > ui._list.y else 90)))
				ui._fling = 0.0
				break
			var x: float = area.position.x + 40
			if side: x = area.end.x - 25 if side > 0 else ui._stepper(item).x + 20
			await tap(Vector2(x, area.get_center().y))
			return true
	t._check(false, "row %s can be reached on %s" % [key, ui.page])
	return false


## Tap a button in the footer or a story.
func button(key: String) -> bool:
	ui.queue_redraw()
	await t.process_frame
	await t.process_frame
	for hint: Array in ui._hints:
		if hint[1] == key:
			await tap(hint[0].get_center())
			return true
	t._check(false, "%s has a button for %s" % [ui.page, key])
	return false


func answer(yes: bool) -> void:
	await tap(ui._dialog_rects()[int(yes)].get_center())


## Texts and rows inside the page, nothing on top of anything else, and a way back.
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
		if area.position.x < 44.0 or area.end.x > 1236.0 or area.position.y < 14.0 or area.end.y > 716.0: problems += "outside: %s   " % texts[i][0]
		for k in i:
			if texts[k][1].grow(-1.0).intersects(area.grow(-1.0)): problems += "overlap: %s | %s   " % [texts[k][0], texts[i][0]]
	for item: Dictionary in ui.panel:
		if item.rect.size.y < 44.0: problems += "small: %s   " % item.key
		if not item.list and item.rect.end.y > 657.0: problems += "low: %s   " % item.key
	var safe := Platform.safe_rect(ui.size).grow(0.5)
	if not safe.encloses(Rect2(ui.inset, Vector2(1280, 720) * ui.unit)): problems += "beyond the safe area"
	t._check(texts.size() > 1 and problems.is_empty(), "%s layout by touch %s" % [name, problems.left(500)])


# --- Pages -------------------------------------------------------------------

func _pages() -> void:
	t._check(ui.phone and ui.touch and Input.emulate_mouse_from_touch, "a phone starts with touch")
	for shape: Vector2 in SHAPES:
		t.root.size = Vector2i(shape)
		await t.process_frame
		ui._layout()
		ui._build()
		await inspect("menu %s" % shape)
		for page: String in Pages.TABLE:
			if page in ["menu", "pause", "result", "replay", "testdrive"]: continue
			game.command(page if page in ["events", "career", "garage", "settings", "controls", "map"] else "page:" + page)
			await t.process_frame
			var count: int = ui._tabs[0].size() if not ui._tabs.is_empty() else 1
			for i in count:
				if i: await tap(ui._tab_rects()[i].get_center())
				if page != "touch_layout": await inspect("%s %d %s" % [page, i, shape])
			if page == "touch_layout": await row("done")
			else: await button("back")
			t._check(game.game_state == "menu", "%s is left by touch" % page)
			if game.game_state != "menu": game.back_to_menu()
	t.root.size = Vector2i(1560, 720)
	await t.process_frame
	await row("events")
	t._check(game.game_state == "events", "a tap opens a page")
	await tap(ui.row_rect(ui.panel[1]).get_center())
	t._check(ui.focus == 1 and game.game_state == "events", "the first tap shows the briefing")
	await button("choose")
	t._check(game.game_state in ["countdown", "drive"], "the button starts the event")
	game.pause_drive()
	await inspect("pause")
	await row("menu")
	t._check(ui.dialog_open(), "leaving asks")
	await answer(false)
	t._check(not ui.dialog_open() and game.game_state == "pause", "cancel by touch")
	await row("menu")
	await answer(true)
	t._check(game.game_state == "menu", "leaving by touch")
	await row("career")
	await tap(ui.custom()._lamp(0) + Vector2(0, 40))
	t._check(ui.custom()._chapter == 0, "chapters answer taps")
	await button("story")
	t._check(ui.story_open(), "the story opens")
	await button("story_skip")
	t._check(not ui.story_open(), "and is skipped")
	await button("back")
	game.start_mode("circuit")
	game._finish(true, "Won", 60.0)
	await inspect("result")
	await button("back")
	t._check(game.game_state == "menu", "the result is left by touch")


func _lists() -> void:
	game.command("page:driver")
	await t.process_frame
	await tap(ui._tab_rects()[1].get_center())
	var focus: int = ui.focus
	await drag(Vector2(300, 560), Vector2(300, 300))
	t._check(ui._scroll > 150.0 and ui.focus == focus, "a list follows the finger and presses nothing")
	var at: float = ui._scroll
	for i in 150: await t.process_frame
	t._check(ui._scroll >= at and ui._fling == 0.0, "a flick runs out")
	await button("back")


func _garage() -> void:
	await row("garage")
	var before: int = game.garage_id
	var strip = ui.custom().strip
	var body = game.body
	var active: int = game.profile.active
	finger(Vector2(385, 580), true)
	finger(Vector2(385, 580), false, 0, true)
	t._check(game.garage_id == before and game.body == body, "a canceled touch never loads a preview")
	finger(Vector2(385, 580), true)
	ui.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	finger(Vector2(385, 580), false)
	t._check(game.garage_id == before and game.body == body, "a release after focus loss never selects a car")
	var room = game.module("showroom")
	var sound = game.effects._sound
	await button("extra_V")
	t._check(room._rev > 0.0 and sound._running and not room._open, "the Garage Engine button starts a preview with the automatic camera")
	await carry(Vector2(1050, 580), Vector2(370, 580))
	t._check(strip.offset == 680 and strip.shown == 680 and game.body == body and game.garage_id == before and game.profile.active == active and ui._scroll == 0.0, "swipe moves only the horizontal strip")
	t._check(room._rev > 0.1 and sound._running, "swiping past other cars keeps the selected engine playing")
	await tap(Vector2(385, 580))
	t._check(game.garage_id == 5 and game.profile.active == 5 and game.player.car_id == 5 and not ui.dialog_open(), "one tap on the sixth picture equips the car")
	var saved = ui.P.new()
	saved.restore()
	t._check(saved.active == 5, "the Garage saves the tapped car before leaving the page")
	t._check(room._rev < 0.0 and not sound._running, "tapping another picture stops the first car's engine")
	await button("extra_V")
	t._check(sound._cylinders == 4 and room._rev >= 0.0 and game.profile.active == 5, "the equipped hatchback can be heard")
	await carry(Vector2(370, 580), Vector2(1050, 580))
	t._check(strip.offset == 0.0 and game.garage_id == 5 and game.profile.active == 5, "swiping back does not select")
	finger(Vector2(1050, 580), true)
	slide(Vector2(1050, 580), Vector2(850, 580))
	ui._activate("car", 1)
	finger(Vector2(850, 580), false)
	t._check(strip.offset == strip.STEP and game.garage_id == 6 and game.profile.active == 5, "changing car mid-swipe leaves six whole tiles and ignores the old release")
	t._check(room._rev < 0.0 and not sound._running, "changing car with the arrows also cancels pending audio")
	await tap(Vector2(1065, 580))
	t._check(game.profile.active == 6, "tapping the already highlighted preview equips it")
	await tap(Vector2(100, 580))
	await tap(Vector2(215, 580))
	t._check(game.garage_id == before and game.profile.active == active, "return to the first picture")
	body = game.body
	ui.audit = []
	for i in range(0, strip.ids.size(), 5): await tap(Vector2(1180, 580))
	for i in 40: await t.process_frame # the pictures glide to their place
	var labels: Array = ui.audit.filter(func(item): return strip.TRACK.encloses(item[1])).map(func(item): return item[0])
	ui.audit = null
	t._check(labels == ui.P.NAMES.slice(-6) and game.body == body, "paging stops at six complete captions without loading another car")
	# A flick runs on past the finger, rests on whole pictures and can be caught.
	strip.offset = 0.0
	strip.shown = 0.0
	await drag(Vector2(700, 580), Vector2(500, 580), 4)
	var thrown: float = strip.offset
	var moving: float = strip.shown
	var steps: Array[float] = []
	for i in 90:
		var was: float = strip.shown
		await t.process_frame
		steps.append(strip.shown - was)
	t._check(thrown >= 3.0 * strip.STEP and fmod(thrown, strip.STEP) == 0.0 and moving < thrown - strip.STEP, "a flick runs on for several pictures (%.0f)" % thrown)
	t._check(strip.shown == thrown and steps.min() >= 0.0 and steps.max() < strip.STEP * 0.5, "and glides there without a jump (%.0f at most)" % steps.max())
	await drag(Vector2(500, 580), Vector2(700, 580), 4)
	for i in 3: await t.process_frame
	await tap(Vector2(720, 580))
	t._check(game.garage_id == before and game.profile.active == active and absf(strip.offset - strip.shown) < strip.STEP, "a touch catches the moving strip without choosing a car")
	strip.offset = 0.0
	strip.shown = 0.0
	await button("extra_V")
	game.command("page:dealership")
	t._check(room._rev < 0.0 and not sound._running, "leaving the Garage stops the preview even on another vehicle page")
	var dealer = ui.custom()
	var turn_before: float = game.module("showroom").turn
	var reach: float = game.module("showroom").reach
	body = game.body
	finger(Vector2(800, 580), true)
	finger(Vector2(950, 580), true, 1)
	slide(Vector2(950, 580), Vector2(1050, 580), 1)
	finger(Vector2(1050, 580), false, 1)
	finger(Vector2(800, 580), false)
	t._check(game.module("showroom").reach == reach and game.body == body, "a second finger on the strip cancels the tap without zooming the showroom")
	await carry(Vector2(1050, 580), Vector2(370, 580))
	t._check(game.body == body and game.garage_id == before and game.profile.active == active, "dealer swipes leave the loaded and equipped cars alone")
	var slot: int = roundi(dealer.strip.offset / dealer.strip.STEP) + 1
	await tap(Vector2(385, 580))
	t._check(game.garage_id == dealer.shown()[slot] and game.profile.active == active and game.module("showroom").turn == turn_before, "dealer pictures preview in showroom order without equipping or rotating")
	await row("filter", 1)
	t._check(dealer.strip.ids == dealer.shown() and dealer.strip.offset == 0.0, "changing the filter resets the strip")
	await button("back")
	await tap(Vector2(215, 580))
	await row("car", 1)
	t._check(game.garage_id == before + 1, "the right arrow shows the next car")
	await row("car", -1)
	t._check(game.garage_id == before, "the left arrow goes back")
	await row("car", 1)
	await row("equip")
	t._check(game.profile.active == game.garage_id and not ui.dialog_open(), "a car is equipped in one tap")
	await row("brakes")
	if game.profile.cars[game.garage_id].brakes == 0: await button("choose")
	t._check(game.profile.cars[game.garage_id].brakes == 1, "a part is fitted by touch")
	await row("page:customize")
	var page = ui.custom()
	await tap(ui._tab_rects()[0].get_center())
	await row("look_paint", 1)
	var paint: String = page.draft.paint
	await row("look_paint")
	if page.mixing.is_empty(): await button("choose")
	t._check(page.mixing == "paint", "the name opens the colour mixer")
	await inspect("mixer")
	await tap(page._mix_bar(0).position + Vector2(300, 20))
	t._check(page.draft.paint != paint, "the bar sets the hue")
	await row("keep")
	await tap(Vector2(1000, 400))
	var turn: float = game.module("showroom")._aim.x
	await drag(Vector2(700, 300), Vector2(900, 300))
	t._check(game.module("showroom")._aim.x != turn, "dragging turns the car")
	await row("fit")
	t._check(game.profile.cars[game.garage_id].custom.get("paint", "") == page.draft.paint and not ui.dialog_open() and game.profile.credits == 0, "one tap applies the paint for free")
	await button("back")
	await row("page:tuning")
	page = ui.custom()
	await tap(ui._tab_rects()[1].get_center())
	t._check(page.sheet_open, "the set-up opens")
	await row("preset", 1)
	t._check(page.preset == 1, "and changes by touch")
	await button("back")
	await button("back")


func _drive_last_car() -> void:
	await row("garage")
	var strip = ui.custom().strip
	var last: int = strip.ids.back()
	for i in range(0, strip.ids.size(), strip.VISIBLE - 1): await tap(Vector2(1180, 580))
	await tap(Vector2(strip.TRACK.end.x - strip.STEP * 0.5, 580))
	await button("back")
	await row("free")
	t._check(game.game_state == "drive" and game.player.car_id == last and game.profile.active == last, "Free drive uses the last Garage picture tapped without a separate Equip step")
	game.back_to_menu()


func _map() -> void:
	game.start_mode("free")
	game.pause_drive()
	await row("map")
	var map = ui.custom()
	await tap(map.to_map(Vector2(480, 0)))
	t._check(game.nav.target.distance_to(Vector2(480, 0)) < 60.0, "a tap sets the destination")
	var center: Vector2 = map.AREA.get_center()
	finger(center - Vector2(50, 0), true)
	finger(center + Vector2(50, 0), true, 1)
	for i in 6:
		slide(center + Vector2(50 + i * 20, 0), center + Vector2(70 + i * 20, 0), 1)
	finger(center + Vector2(170, 0), false, 1)
	finger(center - Vector2(50, 0), false)
	t._check(map._zoom > 1.5, "two fingers zoom the map")
	t._check(game.nav.target.distance_to(Vector2(480, 0)) < 60.0, "without moving the destination")
	await row("clear")
	t._check(not game.nav.target.is_finite(), "the destination is cleared by touch")
	await tap(map.CLOSE.get_center())
	t._check(game.game_state == "pause", "tapping X returns to the pause menu")
	game.back_to_menu()


func _settings() -> void:
	await row("settings")
	var page = ui.custom()
	await tap(ui._tab_rects()[0].get_center())
	t._check(page.shown()[0] == "quick" and ["language", "graphics", "frame_limit", "touch_size", "page:touch_layout", "sound"].all(func(key): return ui.panel.any(func(item): return item.key == key)), "the essentials come first")
	await row("frame_limit")
	for choice in [1, 2]:
		await tap(page._button(choice).get_center())
		t._check(game.profile.settings.frame_limit == choice and page.Settings.text("frame_limit", choice) == ["", "30", "60"][choice], "one tap sets the frame rate")
	await inspect("essentials")
	await tap(ui._tab_rects()[page.shown().find("graphics")].get_center())
	await row("graphics")
	# Low-end phones can start below the registry default. A canceled press
	# must preserve the actual preset, while Reset uses the registry default.
	var before_press: int = game.profile.settings.graphics
	finger(page._button(2).get_center(), true)
	finger(page._button(2).get_center(), false, 0, true)
	t._check(game.profile.settings.graphics == before_press, "a canceled press leaves the graphics preset alone")
	await tap(page._button(2).get_center())
	t._check(game.profile.settings.graphics == 2, "choose a graphics preset directly")
	await tap(page.RESET.get_center())
	t._check(game.profile.settings.graphics == page.Settings.TABLE.graphics[2], "reset only this setting")
	await tap(ui._tab_rects()[page.shown().find("audio")].get_center())
	await inspect("audio mixer")
	for size in [1, 2]:
		game.profile.settings.text_size = size
		for i in page.shown().size():
			page._page = i
			ui._build()
			await inspect("text size %d, settings %d" % [size, i])
	game.profile.settings.text_size = 0
	await tap(ui._tab_rects()[page.shown().find("audio")].get_center())
	var saved: Dictionary = game.profile.settings.duplicate()
	await drag(Vector2(300, 530), Vector2(300, 380))
	await tap(Vector2(730, page._slider(0).get_center().y))
	t._check(ui.row_shown(ui.panel[0]) and game.profile.settings == saved, "tapping a mixer label reveals its row without adjusting the level")
	var y: float = page._slider(1).get_center().y
	await drag(Vector2(1100, y), Vector2(page.TRACK_X + page.TRACK_WIDTH * 0.2, y))
	var expected := saved.duplicate()
	expected.engine_volume = 2
	t._check(game.profile.settings == expected, "the engine slider leaves all other levels alone")
	await tap(page.RESET.get_center())
	t._check(game.profile.settings == saved, "reset the engine only")
	finger(Vector2(page.TRACK_X, y), true)
	var index := AudioServer.get_bus_index("Engine")
	t._check(AudioServer.is_bus_mute(index) and game.profile.settings == saved, "listen to the proposed level before saving")
	finger(Vector2(1100, y), true, 1)
	finger(Vector2(1100, y), false, 1)
	finger(Vector2(page.TRACK_X, y), false)
	t._check(not AudioServer.is_bus_mute(index) and game.profile.settings == saved, "interrupted drags restore the mixer")
	finger(Vector2(page.TRACK_X, y), true)
	finger(Vector2(page.TRACK_X, y), false, 0, true)
	t._check(not AudioServer.is_bus_mute(index) and game.profile.settings == saved, "canceling the touch restores the preview without saving")
	finger(Vector2(page.TRACK_X, y), true)
	ui.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	t._check(not AudioServer.is_bus_mute(index), "backgrounding restores the engine mix even without a release")
	finger(Vector2(page.TRACK_X, y), false)
	t._check(game.profile.settings == saved, "the delayed release cannot save the interrupted adjustment")
	await drag(Vector2(page.TRACK_X, y), Vector2(1100, page._slider(4).get_center().y))
	t._check(game.profile.settings == saved and not AudioServer.is_bus_mute(index), "swiping across the mixer rows cancels the adjustment")
	for key: String in page.DESKTOP_ONLY:
		for i in page.shown().size():
			page._page = i
			ui._build()
			t._check(not ui.panel.any(func(item): return item.key == key), "%s is hidden on a phone" % key)
	await tap(ui._tab_rects()[page.shown().find("touch")].get_center())
	var size: int = game.profile.settings.touch_size
	await row("touch_size", 1)
	t._check(game.profile.settings.touch_size == size + 1, "the arrow changes a setting")
	await row("touch_size", -1)
	await row("touch_size")
	t._check(game.profile.settings.touch_size == size, "its name changes nothing")
	if Pages.TABLE.has("touch_layout"):
		await row("page:touch_layout")
		t._check(game.game_state == "touch_layout", "the button editor opens")
		ui.audit = []
		ui.queue_redraw()
		await t.process_frame
		await t.process_frame
		var covered := ""
		var buttons: Dictionary = game.module("touch").rects
		for item: Array in ui.audit:
			var place := Rect2(ui.point_of(item[1].position), item[1].size * ui.unit)
			for key: String in buttons:
				if place.intersects(buttons[key]): covered += "%s: %s   " % [key, item[0]]
		t._check(ui.audit.size() > 8 and covered.is_empty(), "no text of the editor lies under a button %s" % covered)
		ui.audit = null
		await row("done")
		t._check(game.game_state == "settings", "and returns")
	if game.game_state != "menu": await button("back")


func _typing() -> void:
	game.command("page:multiplayer")
	await row("name")
	var page = ui.custom()
	t._check(page.editing == "name" and not ui._typing.is_empty(), "a tap starts typing")
	page.fields.name.text = ""
	for letter in "Ada":
		var event := InputEventKey.new()
		event.unicode = letter.unicode_at(0)
		event.pressed = true
		game._input(event)
	await tap(ui.typing_rects()[1].get_center())
	t._check(page.fields.name.text == "Ada" and page.editing.is_empty() and ui.touch, "Done keeps the text")
	await row("name")
	page.fields.name.text = "Other"
	await tap(ui.typing_rects()[0].get_center())
	t._check(page.fields.name.text == "Ada" and ui._typing.is_empty(), "Cancel brings the old one back")
	await button("back")


func _others() -> void:
	game.command("page:driver")
	await t.process_frame
	await tap(ui._tab_rects()[3].get_center())
	await row("slot1")
	await button("choose")
	t._check(ui.dialog_open(), "a profile is started by touch")
	await answer(false)
	await button("delete")
	t._check(not ui.dialog_open(), "an empty one cannot be deleted")
	await button("back")
	game.command("page:bindings")
	await row("throttle")
	t._check(ui.custom().waiting == "throttle", "waiting for a key")
	await button("back")
	t._check(ui.custom().waiting.is_empty() and game.game_state == "bindings", "Back stops waiting")
	await button("back")


func _viewers() -> void:
	game.start_mode("free")
	for i in 90: await t.physics_frame
	game.pause_drive()
	game.command("photo")
	await t.process_frame
	var studio = game.module("photo")
	await tap(Vector2(400, 687))
	t._check(studio.open, "the studio opens by touch")
	var fov: float = studio.fov
	await tap(Vector2(70 + 420, 78 + 44 * 1.5))
	t._check(studio.fov > fov, "its rows step by touch")
	await tap(Vector2(530, 687))
	t._check(not game.photo_info, "the buttons hide")
	await tap(Vector2(800, 300))
	t._check(game.photo_info, "and come back")
	await tap(Vector2(120, 687))
	t._check(game.game_state == "pause", "photo mode is left by touch")
	var replay = game.module("replay")
	if replay.can_watch() and replay.watch():
		await t.process_frame
		var viewer = replay.viewer
		await tap(Vector2(220, 675))
		t._check(not viewer.playing, "a replay pauses by touch")
		await tap(Vector2(640, 612))
		t._check(viewer.time > viewer.length() * 0.3, "its timeline answers")
		await tap(Vector2(120, 675))
		await t.process_frame
		t._check(game.game_state != "replay", "and it is left by touch")
	else:
		t._check(false, "a replay was recorded")
	game.back_to_menu()


func _wording() -> void:
	var coach = game.module("coach")
	t._check(coach.text("nitro").contains("NITRO") and coach.text("drive").contains("GAS"), "tips name the buttons on the screen")
	var event := InputEventKey.new()
	event.keycode = KEY_F1
	event.pressed = true
	ui._typed_at = -10.0
	game._input(event)
	t._check(not ui.touch and coach.text("drive").contains("W "), "and keys once a keyboard is used")
	await tap(Vector2(1000, 500))
	t._check(ui.touch, "a tap brings the buttons back")


# --- Drive overlay -------------------------------------------------------------

func _hud() -> void:
	Platform.forced_insets = HUD_INSETS
	var view := SubViewport.new()
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	t.root.add_child(view)
	var roads = load("res://roads.gd").new()
	view.add_child(roads)
	roads.setup()
	var hud = load("res://hud.gd").new()
	view.add_child(hud)
	hud.setup(roads)
	var free := {"pos": Vector2(-480, 265), "yaw": 0.0, "speed": 187.0, "gear": 4, "rpm": 7600.0, "nitro": 1.0, "district": "Harbor industrial park",
		"mode": "free", "keys": false, "fuel": 0.1, "engine_temp": 0.9, "limit": 80, "tip": "RESET puts the car back on the road.", "prompt": "USE   Refuel   /   Free",
		"heat": 3, "police_state": "chase", "message": "Back on the road", "target": Vector2(-480, -100), "guide": "Harbor Tunnel   /   120 m   /   3 min"}
	var race := free.duplicate()
	race.erase("limit")
	race.erase("guide")
	race.merge({"mode": "endurance", "event_title": "Final: The Long Goodbye   3/3", "rank": 3, "total": 6, "lap": 2, "laps": 4, "clock": 512.3, "heat": 0,
		"info": "FUEL LOW   /   STOP IN THE BLUE PIT BOX", "medals": [100.0, 200.0, 300.0], "medal_value": 150.0, "standings": [["Nova", 9.0, false, 1.2],
		["YOU", 7.0, true, 0.0], ["Tomas", 6.0, false, -3.1]], "timer": {"label": "TIME LEFT", "value": 71.0},
		"notice": {"title": "ACHIEVEMENT", "text": "Off the Line"}, "notice_time": 2.0,
		"subtitle": {"who": "tomas", "text": "You brake where I accelerate. Keep doing that, it is very relaxing to watch from here."}}, true)
	var Layout = load("res://mobile/layout.gd")
	for shape: Vector2 in SHAPES:
		view.size = Vector2i(shape)
		var mm: float = Layout.per_mm(shape)
		var buttons: Dictionary = Layout.arrange(Layout.keys(false, 1), Platform.safe_rect(shape), Layout.factor(mm), Layout.least(mm), {})
		for look: Dictionary in [free, race, free.merged({"text_size": 2}), race.merged({"text_size": 2})]:
			var state := look.duplicate()
			state.scale = 1.0
			var areas: Array[Rect2] = []
			for key: String in buttons: areas.append(buttons[key])
			state.occupied = areas
			hud.audit = []
			for i in 3: # heights settle after the first picture
				hud.update_hud(state)
				await t.process_frame
				await t.process_frame
			var problems := ""
			var texts: Array = hud.audit.filter(func(item): return item[1].size.x > 3.0)
			for i in texts.size():
				var area: Rect2 = texts[i][1]
				if not Rect2(Vector2(2, 2), hud._view - Vector2(4, 4)).encloses(area): problems += "outside: %s   " % texts[i][0]
				for button_area: Rect2 in areas:
					if Rect2((button_area.position - hud._base) / hud._scale, button_area.size / hud._scale).intersects(area): problems += "button over: %s   " % texts[i][0]
				for k in i:
					if texts[k][1].grow(-1.0).intersects(area.grow(-1.0)): problems += "overlap: %s | %s   " % [texts[k][0], texts[i][0]]
			t._check(texts.size() > 8 and problems.is_empty(), "HUD by touch %s %s %s" % [shape, look.mode, problems.left(600)])
			if shape.x / shape.y > 1.7:
				var car := Rect2(hud._view.x * 0.5 - hud.OWN_CAR, hud._view.y * 0.56, hud.OWN_CAR * 2.0, hud._view.y * 0.44)
				t._check(not Rect2(hud._dial_at - Vector2.ONE * hud.TOUCH_DIAL, Vector2.ONE * hud.TOUCH_DIAL * 2.0).intersects(car), "the speedometer is clear of the car %s %s" % [shape, look.mode])
	# The gaps in a race change in every picture; the words are not drawn again for each.
	hud.audit = null
	var moving: Dictionary = race.duplicate(true)
	moving.occupied = []
	moving.erase("subtitle")
	for i in 4:
		hud.update_hud(moving.duplicate(true))
		await t.process_frame
	var words: int = hud.words
	var began := Time.get_ticks_msec()
	for i in 90:
		moving.standings[0][3] += 0.13
		hud.update_hud(moving.duplicate(true))
		await t.process_frame
	t._check(hud.words - words <= 3 + (Time.get_ticks_msec() - began) / 400, "%d redraws in 90 pictures of a race" % (hud.words - words))
	words = hud.words
	var first: Array = moving.standings[0]
	moving.standings[0] = moving.standings[1]
	moving.standings[1] = first
	hud.update_hud(moving.duplicate(true))
	await t.process_frame
	await t.process_frame
	t._check(hud.words > words and hud._gaps[0][0] == "YOU", "a new order in the race is shown at once")
	view.free()
