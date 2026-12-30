extends RefCounted
## Garage selection, customisation, workshop, favourites and test drives,
## including the effects of damaged or edited saves.

const Profile = preload("res://profile.gd")
const Catalog = preload("res://vehicles/catalog.gd")
const Dress = preload("res://vehicles/customization.gd")
const Tuning = preload("res://vehicles/tuning.gd")
const Dealer = preload("res://vehicles/dealership.gd")
const Ratings = preload("res://vehicles/performance.gd")
const JUNK := [null, true, "x", "zzzzzz", -5, 1e30, NAN, INF, [], {}, [1, 2], {"a": 1}, "ffffffffffffffffffffffff"]

var t
var game
var ui


func run(harness) -> void:
	t = harness
	_clear()
	_sanitise()
	_looks()
	_workshop()
	_effects()
	_collection()
	_bodies()
	_on_the_car()
	game = await t.launch()
	if not game: return
	ui = game.interface
	await _pages()
	await _engine_preview()
	_customize_page()
	_workshop_page()
	_dealer_page()
	_garage_page()
	_signals()
	await _test_drive()
	await t.close(game)
	_clear()


func _clear() -> void:
	for name in DirAccess.get_files_at("user://"):
		if name.begins_with("driver"): DirAccess.remove_absolute("user://" + name)


func _sanitise() -> void:
	t._check(Dress.plate_text("  ab-12\n<b>;drop") == "AB-12BDR" and Dress.plate_text("---") == "" and Dress.plate_text("ÄÖ é") == "", "plates keep only letters, digits and dashes")
	t._check(Dress.plate_text("a".repeat(5000)).length() == Dress.PLATE_LENGTH, "plates have a length limit")
	var clean := true
	for id in [0, 5, 14, 17]:
		var stock := Dress.clean(id, {})
		for key: String in Dress.OPTIONS:
			for value in JUNK:
				var out := Dress.clean(id, {key: value})
				match Dress.OPTIONS[key][2]:
					"list": clean = clean and out[key] is int and out[key] >= 0 and out[key] < Dress.list_of(key).size()
					"colour": clean = clean and out[key] is String and (out[key].is_empty() or out[key].length() == 6 and out[key].is_valid_html_color())
					"number": clean = clean and out[key] is int and out[key] >= -1 and out[key] <= 99
					"text": clean = clean and out[key] is String and out[key].length() <= Dress.PLATE_LENGTH
				clean = clean and out.size() == stock.size()
		for raw in JUNK: clean = clean and Dress.clean(id, raw).size() == Dress.OPTIONS.size() and Tuning.clean(raw).size() == Tuning.clean({}).size()
	t._check(clean, "corrupted looks become valid ones")
	var safe := true
	for key in Tuning.clean({}):
		for value in JUNK:
			var out: Variant = Tuning.clean({key: value}, Catalog.spec(3))[key]
			safe = safe and (out is int or out is float) and is_finite(out)
			if Tuning.SLIDERS.has(key): safe = safe and out >= Tuning.SLIDERS[key][1] - 0.0001 and out <= Tuning.SLIDERS[key][2] + 0.0001
	t._check(safe, "corrupted set-ups stay within their limits")
	t._check(Dress.clean(11, {"exhaust": 2}).exhaust == 0 and Dress.clean(14, {"roof": 1}).roof == 0, "parts a car cannot carry are dropped")
	t._check(Tuning.clean({"swap": 3}, Catalog.spec(11)).swap == 0 and Tuning.apply(Catalog.spec(0), {}) == Catalog.spec(0), "electric cars keep their motor, stock cars their own description")


func _looks() -> void:
	var p := Profile.new()
	p.credits = 0
	var draft := Dress.clean(0, {})
	draft.merge({"paint": "123456", "front": 2, "wheel": 3, "plate": "RED 1", "number": 0}, true)
	var list := Dress.changes(0, p.cars[0], draft)
	t._check(list.size() == 5 and p.cars[0].custom.is_empty(), "a draft leaves the saved car alone")
	t._check(Dress.fit(p, 0, draft).is_empty() and Dress.clean(0, p.cars[0].custom) == draft, "all options fit together, including number zero")
	t._check(not Dress.fit(p, 0, draft).is_empty(), "fitting the same draft again changes nothing")
	t._check(p.paint(0).to_html(false) == "123456", "the rest of the game sees the paint")
	draft.front = 0
	t._check(Dress.fit(p, 0, draft).is_empty() and not p.cars[0].custom.has("front"), "the factory part clears its override")
	draft.front = 2
	t._check(Dress.fit(p, 0, draft).is_empty() and Dress.fit(p, 6, draft).is_empty() and p.credits == 0 and p.active == 0, "the same look can be fitted to a parked car for free")
	t._check(not Dress.fit(p, -1, draft).is_empty() and not Dress.fit(p, Catalog.size(), draft).is_empty(), "invalid car IDs are refused")
	var again = Profile.new()
	again.restore()
	t._check(Dress.clean(0, again.cars[0].custom) == draft and Dress.clean(6, again.cars[6].custom) == draft, "both cars keep their looks after loading")
	var edited := Dress.clean(0, {"paint": 7, "front": "2", "wheel": 3, "shelf": [1, null, "front99", "front2"], "plate": ["a"]})
	t._check(edited.front == 0 and edited.wheel == 3 and edited.paint.is_empty() and edited.plate.is_empty(), "an edited legacy look keeps only valid options")
	_clear()


func _workshop() -> void:
	var p := Profile.new()
	p.credits = 0
	for stage in range(1, 4):
		t._check(Tuning.fit(p, 0, "gearbox").is_empty() and p.cars[0].tuning.gearbox == stage, "transmission stage %d" % stage)
	t._check(not Tuning.fit(p, 0, "gearbox").is_empty() and p.cars[0].tuning.gearbox == 3, "the transmission stops at the last stage")
	for index in [1, 0, 1]:
		t._check(Tuning.fit(p, 0, "swap", index).is_empty() and p.cars[0].tuning.swap == index, "engines can be swapped and restored")
	t._check(not Tuning.fit(p, 0, "swap", 9).is_empty() and not Tuning.fit(p, 0, "nonsense", 1).is_empty() and not Tuning.fit(p, -1, "diff").is_empty(), "unknown parts and cars are refused")
	t._check(not Tuning.fit(p, 11, "swap", 3).is_empty() and not Tuning.fit(p, 11, "induction", 1).is_empty() and p.cars[11].tuning.is_empty(), "electric cars reject incompatible parts")
	t._check(Tuning.fit(p, 7, "diff").is_empty() and not Tuning.fit(p, 7, "diff").is_empty() and Tuning.adjust(p.cars[7], "diff", 1), "a parked car can fit one differential and adjust it")
	t._check(not Tuning.adjust(p.cars[0], "diff", 1) and Tuning.adjust(p.cars[0], "spread", 1) and not Tuning.adjust(p.cars[0], "nonsense", 1), "a slider needs its part")
	for i in 60: Tuning.adjust(p.cars[0], "camber", -1)
	t._check(is_equal_approx(p.cars[0].tuning.camber, -5.0), "sliders stop at their limits")
	Tuning.preset(p.cars[0], "drift")
	t._check(is_equal_approx(p.cars[0].tuning.steer_lock, 1.35) and not p.cars[0].tuning.has("diff"), "a preset leaves missing parts alone")
	Tuning.reset(p.cars[0])
	t._check(p.cars[0].tuning.gearbox == 3 and not p.cars[0].tuning.has("camber"), "reset keeps the parts")
	t._check(Tuning.fit(p, 7, "compound", 2).is_empty() and p.credits == 0 and p.active == 0, "workshop changes are free and independent of the active car")
	var again := Profile.new()
	again.restore()
	for id in [0, 7]:
		t._check(Tuning.clean(again.cars[id].tuning) == Tuning.clean(p.cars[id].tuning), "workshop parts and sliders survive loading car %d" % id)
	_clear()


## Every part and slider must change a measured figure or the way a car reacts.
func _effects() -> void:
	var stock := Ratings.rating(0)
	var gains := {"engine": "to_100", "turbo": "quarter", "tires": "lateral_g", "brakes": "braking", "suspension": "lateral_g", "weight": "to_100"}
	for part: String in gains:
		var now := Ratings.rating(0, {part: 3})
		var key: String = gains[part]
		var better: bool = now[key] > stock[key] if key == "lateral_g" else now[key] < stock[key]
		t._check(better, "%s improves %s: %.2f to %.2f" % [part, key, stock[key], now[key]])
	var sim = load("res://vehicles/vehicle_sim.gd")
	var previous := 0.0
	for stage in 4:
		var car = sim.new()
		car.setup(Ratings.FlatRoad.new(), Catalog.spec(0), {"nitro": stage})
		car.place(Vector2.ZERO, 0.0)
		for i in 60: car.advance(1.0 / 60.0, {"gas": 1.0, "boost": true})
		t._check(car.speed > previous, "nitro stage %d increases acceleration" % stage)
		previous = car.speed
		for i in 360: car.advance(1.0 / 60.0, {"gas": 1.0, "boost": true})
		t._check(car.boosting, "nitro stage %d keeps boosting while held" % stage)
	var spec = Catalog.spec(0)
	var parts := {"gearbox": 1, "diff_kit": 1}
	for key: String in Tuning.SLIDERS:
		var row: Array = Tuning.SLIDERS[key]
		var low = Tuning.apply(spec, {"tuning": parts.merged({key: row[1]})})
		var high = Tuning.apply(spec, {"tuning": parts.merged({key: row[2]})})
		var differs := key == "final_drive" # read by the simulation itself
		for field in ["gears", "brake_bias", "suspension", "cg_height", "tire_grip", "downforce", "stability", "traction", "steer_lock", "drag", "nitro_power"]:
			differs = differs or low.get(field) != high.get(field)
		t._check(differs, key + " changes the car")
	t._check(Ratings.rating(0, {"tuning": {"final_drive": 1.25}}).top < Ratings.rating(0, {"tuning": {"final_drive": 0.95}}).top, "short gearing costs top speed")
	t._check(Ratings.rating(0, {"tuning": {"compound": 2}}).braking < stock.braking and Ratings.rating(0, {"tuning": {"swap": 3}}).quarter < stock.quarter, "soft tyres stop and engines pull")
	t._check(Ratings.rating(0, {"turbo": 3, "tuning": {"induction": 1}}).to_60 <= Ratings.rating(0, {"turbo": 3}).to_60, "a supercharger is no slower off the line than a turbo")
	var low_revs := []
	for induction in [0, 1]: low_revs.append(Tuning.apply(spec, {"turbo": 3, "tuning": {"induction": induction}}).torque_at(1800.0))
	t._check(low_revs[1] > low_revs[0] * 1.05, "and pulls harder at low revs: %.0f to %.0f Nm" % low_revs)
	t._check(Ratings.rating(0, {"tuning": {"gearbox": 3}}).to_200 < stock.to_200 and Tuning.apply(spec, {"tuning": {"diff_kit": 1}}).traction > spec.traction, "transmission and differential put power down")
	t._check(Tuning.apply(spec, {"tuning": {"compound": 3}}).tire_grip < spec.tire_grip and Tuning.apply(spec, {"tuning": {"downforce": 2.0}}).downforce > spec.downforce, "compounds and wing change grip")
	# The wildest legal set-ups still drive.
	for side in [1, 2]:
		var tuning := {"gearbox": 3, "diff_kit": 1, "swap": 3, "compound": 3 if side == 2 else 2, "induction": side - 1}
		for key: String in Tuning.SLIDERS: tuning[key] = Tuning.SLIDERS[key][side]
		for id in [0, 5, 14, 15]:
			var car = sim.new()
			car.setup(Ratings.FlatRoad.new(), Catalog.spec(id), {"tuning": tuning, "engine": 3, "turbo": 3, "weight": 3})
			car.place(Vector2.ZERO, 0.0)
			for i in 300: car.advance(1.0 / 60.0, {"gas": 1.0, "steer": sin(i * 0.02)}) # sliding about
			for i in 480: car.advance(1.0 / 60.0, {"gas": 1.0}) # then straight ahead
			t._check(car.pos.is_finite() and car.speed > 90.0 and car.speed < 500.0, "extreme set-up %d drives on car %d (%.0f km/h)" % [side, id, car.speed])


func _collection() -> void:
	var p := Profile.new()
	p.credits = 0
	t._check(p.cars.size() == Catalog.size() and p.cars.all(func(car): return car.owned), "every car is available on a new profile")
	for id in Catalog.size():
		t._check(p.select_car(id) and p.active == id and p.credits == 0, "select car %d immediately" % id)
	var last := Catalog.size() - 1
	t._check(not p.select_car(-1) and not p.select_car(Catalog.size()) and p.active == last, "invalid selections keep the active car")
	for part: String in Profile.PARTS:
		for stage in 3:
			t._check(p.tune(15, part) and p.cars[15][part] == stage + 1, "fit %s stage %d on another car" % [part, stage + 1])
		t._check(not p.tune(15, part) and p.cars[15][part] == 3 and p.credits == 0, "%s stops at stage three" % part)
	p.record("collection").favourites = [1, null, "kairo_s1", "no_such_car"]
	t._check(Dealer.favourites(p) == ["kairo_s1"], "damaged favourites are ignored")
	Dealer.toggle_favourite(p, 0)
	t._check(Dealer.favourites(p).is_empty(), "favourites can be removed")
	Dealer.toggle_favourite(p, 15)
	var again := Profile.new()
	again.restore()
	t._check(again.active == last and again.cars[15].engine == 3 and again.cars[last].engine == 0, "selection and upgrades stay separate after reload")
	t._check(Dealer.favourites(again) == [Catalog.DATA[15].id], "favourites survive saving and loading")
	_clear()


## Every option on a classic, a lofted, an open and a tall car.
func _bodies() -> void:
	var before := int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	for id in [0, 5, 14, 13]:
		var stock: Node3D = Dress.build(id, Profile._new_car(id), Color.RED)
		var plain: AABB = stock.shell.get_aabb()
		var body: Node3D = Dress.build(id, Profile._new_car(id), Color.RED)
		var good := true
		for key: String in Dress.OPTIONS:
			if Dress.OPTIONS[key][2] != "list" or not Dress.offered(id, key): continue
			for index in Dress.list_of(key).size():
				var look := Dress.clean(id, {key: index})
				Dress.restyle(body, id, Profile._new_car(id), look, Color.RED)
				var kit: MeshInstance3D = body.shell.get_node_or_null("Kit")
				if index > 0 and key in Dress.KIT_KEYS: good = good and kit and kit.mesh and kit.mesh.get_faces().size() > 9
				# Exhausts carry their folded nitro flame, 0.7 m behind the pipe.
				if kit and kit.mesh: good = good and plain.grow(0.80 if key == "exhaust" else 0.62).encloses(kit.mesh.get_aabb())
		t._check(good, "every part fits car %d" % id)
		# Everything back to stock leaves nothing behind.
		Dress.restyle(body, id, Profile._new_car(id), Dress.clean(id, {}), Color.RED)
		var kit: MeshInstance3D = body.shell.get_node_or_null("Kit")
		t._check((kit == null or kit.mesh == null) and body.wheels[0].mesh.get_faces().size() == stock.wheels[0].mesh.get_faces().size(), "car %d returns to stock" % id)
		stock.free()
		body.free()
	t._check(int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)) == before and Dress._kits.size() <= 32, "no nodes left over, caches bounded")


## Every kind of choice has to arrive at the car that is drawn.
func _on_the_car() -> void:
	var body: Node3D = Dress.build(0, Profile._new_car(0), Color.RED)
	var finish: ShaderMaterial = body.finish
	var car := Profile._new_car(0)
	var look := Dress.clean(0, {"paint": "102030", "finish": 2, "pearl": "00ff80", "paint2": "f0e010", "wheel_paint": "aa5500", "caliper_paint": "00aa00", "vinyl": 3, "vinyl_paint": "ffffff", "tint": 3, "glow": "a040ff", "lamp": 2, "trim": 2, "plate": "R-1"})
	var stock_height: float = body.shell.position.y
	car.tuning = {"ride": 0.12, "camber": -5.0}
	Dress.restyle(body, 0, car, look, Color.RED)
	var zones: Array = finish.get_shader_parameter("zone_tint")
	var pearl: Color = finish.get_shader_parameter("pearl")
	t._check(finish.get_shader_parameter("finish") == Dress.Paint.PEARL and pearl.a > 0.0 and pearl.g > 0.5, "pearl paint shifts to its own colour")
	t._check(Color(zones[1]).is_equal_approx(Color("f0e010")) and Color(zones[3]).is_equal_approx(Color("aa5500")) and Color(zones[4]).is_equal_approx(Color("00aa00")), "two-tone, wheel and caliper colours")
	t._check(finish.get_shader_parameter("vinyl") == 3 and Color(zones[2]).a > 0.0 and Color(zones[5]).a > 0.0, "wraps, interior trim and headlamp colour")
	var film: Color = body.shell.get_surface_override_material(1).get_shader_parameter("film")
	t._check(film.a > 0.5 and Dress.Cars._glazing().get_shader_parameter("film") == null, "window tint darkens this car's glass only")
	t._check(body.shell.position.y > stock_height + 0.1 and body.find_child("Underglow", true, false) != null, "suspension height lifts the body and underglow shines")
	body.free()


# --- Pages

func _pages() -> void:
	game.profile.credits = 0
	for page in ["dealership", "customize", "tuning"]:
		game.command("page:" + page)
		for step in (4 if page == "customize" else 2 if page == "tuning" else Catalog.CLASSES.size() + 1):
			for i in ui.panel.size():
				var area: Rect2 = ui.panel[i].rect
				t._check(area.end.y <= 656.0 and area.position.y > 130.0, "%s row %s on the page" % [page, ui.panel[i].key])
				ui._move(i)
			await _inspect("%s %d" % [page, step])
			ui._tab(1)
		game.command("back")
	t._check(game.game_state == "menu" and game.garage_id == game.profile.active, "return to the menu with the active car")


func _inspect(name: String) -> void:
	ui._age = 10.0
	ui.audit = []
	for i in 10:
		ui.audit = []
		ui.queue_redraw()
		await t.process_frame
	var problems := ""
	for i in ui.audit.size():
		var area: Rect2 = ui.audit[i][1]
		if area.size.x <= 0.0: continue
		if area.position.x < 48.0 or area.end.x > 1236.0 or area.end.y > 712.0: problems += "outside: %s  " % ui.audit[i][0]
		if ui.audit[i][0].ends_with("…"): problems += "cut: %s  " % ui.audit[i][0]
		for k in i:
			if ui.audit[k][1].size.x > 0.0 and ui.audit[k][1].grow(-1.0).intersects(area.grow(-1.0)): problems += "overlap: %s | %s  " % [ui.audit[k][0], ui.audit[i][0]]
	ui.audit = null
	t._check(problems.is_empty(), name + " layout " + problems.left(400))


func _key(code: int, unicode: int = 0) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.unicode = unicode
	event.pressed = true
	game._input(event)


func _focus(key: String) -> void:
	for i in ui.panel.size():
		if ui.panel[i].key == key: ui.focus = i


func _engine_preview() -> void:
	var room = game.module("showroom")
	var sound = game.effects._sound
	game.command("garage")
	var camera: Transform3D = game.camera.global_transform
	_key(KEY_V)
	room._process(0.1)
	t._check(room._rev > 0.0 and sound._running and game.camera.global_transform == camera, "V revs in the Garage without moving the camera")
	room._process(room.REV_TIME)
	t._check(room._rev < 0.0 and not sound._running, "the Garage preview stops at the end of the rev sequence")
	var stick := InputEventJoypadButton.new()
	stick.button_index = JOY_BUTTON_RIGHT_STICK
	stick.pressed = true
	game._input(stick)
	t._check(room._rev == 0.0 and sound._running, "R3 starts the same Garage preview")
	room.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	t._check(room._rev < 0.0 and not sound._running, "losing focus stops a preview")
	_key(KEY_V)
	_key(KEY_ESCAPE)
	t._check(game.game_state == "menu" and room._rev < 0.0 and not sound._running, "the Garage leaves no audio on the main menu")
	game.command("page:dealership")
	room.show_car(0)
	_key(KEY_V)
	t._check(sound._loops[0].playing and sound._loops[0].volume_linear > 0.1, "a cached preview starts at idle immediately")
	room.show_car(15)
	t._check(room._rev < 0.0 and not sound._running, "changing the displayed car stops the old preview")
	room.rev_engine()
	room._run_engine(0.05)
	t._check(room._rev == 0.0 and not sound._loops[0].playing, "the preview waits in silence for the requested kit")
	# Supersede the uncached V12 with another uncached engine before it finishes.
	var original: Dictionary = game.profile.cars[0].duplicate()
	game.profile.cars[0].tuning = {"swap": 2}
	game.profile.cars[0].turbo = 2
	game.profile.cars[0].engine = 3
	room.show_car(0)
	room.rev_engine()
	await _pull(room, sound)
	var fitted: bool = sound._kit == "8 0.78" and sound.engine_ready()
	for i in sound.ENGINE_LAYERS.size():
		var layer: AudioStreamPlayer = sound._loops[sound.ENGINE_LAYERS[i]]
		fitted = fitted and layer.playing and layer.stream == sound._kits[sound._kit][i]
	t._check(fitted and sound._stage == 3 and sound._loops[8].volume_linear > 0.2, "the swapped engine plays all four selected layers under load")
	t._check(sound._turbo == 2 and sound._loops[5].playing and sound._whistle > 0.06 and not sound._loops[3].playing, "the fitted turbo spools without wind noise")
	game.profile.cars[0] = original
	room.show_car(11)
	room.rev_engine()
	await _pull(room, sound)
	t._check(sound._cylinders == 0 and sound._loops[2].playing and sound._loops[2].volume_linear > 0.1 and not sound._loops[5].playing, "the electric motor is audible on the stand without the previous turbo")
	game.command("back")
	t._check(room._rev < 0.0 and not sound._loops.any(func(layer): return layer.playing), "leaving the page stops all preview loops")


func _pull(room, sound) -> void:
	for i in 900:
		if sound.engine_ready(): break
		await t.process_frame
	for i in 45: room._run_engine(0.05)


func _customize_page() -> void:
	game.command("page:customize")
	var page = ui.custom()
	_focus("look_finish")
	_key(KEY_RIGHT)
	t._check(page.draft.finish == 1 and game.body.finish.get_shader_parameter("finish") == Dress.Paint.GLOSS and game.profile.cars[0].custom.is_empty(), "a finish is previewed without saving it")
	page.extra("X")
	t._check(page.compare and game.body.finish.get_shader_parameter("finish") == Dress.Paint.METALLIC, "before")
	page.extra("X")
	t._check(not page.compare and game.body.finish.get_shader_parameter("finish") == Dress.Paint.GLOSS, "and after")
	var room = game.module("showroom")
	var lit := []
	for i in room.MOODS.size():
		room.next_mood()
		lit.append(room._lamps.filter(func(l): return l.visible).size())
	t._check(room.mood == 0 and lit.count(0) == 1, "every lighting mood but the street has lamps")
	room.rev_engine()
	for i in 30: room._process(1.0 / 60.0)
	var revving: bool = room._rev > 0.0
	for i in 400: room._process(1.0 / 60.0)
	t._check(revving and room._rev < 0.0, "the engine preview plays and stops")
	ui._activate("undo")
	t._check(page.list().is_empty(), "undo clears the draft")
	_focus("look_paint")
	_key(KEY_ENTER)
	t._check(page.mixing == "paint", "ENTER opens the mixer")
	_key(KEY_RIGHT)
	_key(KEY_ESCAPE)
	t._check(page.mixing.is_empty() and page.draft.paint.is_empty() and game.game_state == "customize", "ESC cancels the mix, not the page")
	page.section = "Details"
	ui._build()
	_focus("look_plate")
	_key(KEY_ENTER)
	for ch in "ok! 7": _key(ch.to_upper().unicode_at(0), ch.unicode_at(0))
	_key(KEY_ENTER)
	t._check(page.draft.plate == "OK 7", "a plate is typed: " + page.draft.plate)
	page.section = "Body"
	ui._build()
	for value in 4: ui._activate("look_spoiler")
	t._check(page.draft.spoiler == 4 and game.body.shell.has_node("Kit"), "a wing appears")
	_focus("fit")
	_key(KEY_ENTER)
	t._check(not ui.dialog_open() and game.profile.credits == 0 and page.list().is_empty() and game.profile.cars[0].custom.spoiler == 4 and game.profile.cars[0].custom.plate == "OK 7", "Fit applies the draft immediately")
	ui._activate("store")
	ui._activate("stock")
	ui._activate("slot")
	for i in 3: ui._activate("slot")
	t._check(page.draft.spoiler == 4, "a saved look comes back")
	game.command("back")


func _workshop_page() -> void:
	game.command("page:tuning")
	ui._activate("kit_gearbox")
	t._check(not ui.dialog_open() and game.player.sim.spec.shift_time < Catalog.spec(0).shift_time, "the car on show gets the transmission at once")
	ui._activate("nitro")
	t._check(game.profile.cars[0].nitro == 1 and Tuning.unlocked("valve", game.profile.cars[0]), "the first nitro stage enables the valve")
	_focus("compound")
	_key(KEY_RIGHT)
	t._check(ui.custom().pick.compound == 1 and ui.custom().sheet().compound == 0, "arrows preview a different compound")
	_key(KEY_ENTER)
	t._check(not ui.dialog_open() and ui.custom().sheet().compound == 1 and game.profile.credits == 0, "Enter fits the compound immediately")
	ui._tab(1)
	_focus("set_final_drive")
	_key(KEY_RIGHT)
	t._check(is_equal_approx(game.profile.cars[0].tuning.final_drive, 1.05), "a slider moves")
	ui._activate("undo")
	t._check(not game.profile.cars[0].tuning.has("final_drive"), "and is undone")
	game.command("back")


func _dealer_page() -> void:
	game.command("page:dealership")
	var page = ui.custom()
	var ids: Array = page.shown()
	ids.sort()
	t._check(ids == range(Catalog.size()), "the showroom lists every car once")
	for i in Catalog.CLASSES.size() + 1:
		if page.filter == "track": break
		ui._tab(1)
	var id: int = game.garage_id
	t._check(Catalog.class_of(id) == "track" and game.profile.active != id, "browsing by class leaves the active car unchanged")
	ui._activate("favourite")
	ui._activate("deal")
	t._check(not ui.dialog_open() and game.profile.active == id and game.profile.credits == 0, "Drive this car selects it immediately")
	ui._activate("compare")
	t._check(page.other() == 0 and game.profile.active == id, "comparison leaves the active car alone")
	ui._activate("compare", -1)
	for i in Catalog.CLASSES.size() + 2:
		if page.filter == "favourites": break
		ui._tab(1)
	t._check(page.filter == "favourites" and page.shown() == [id] and game.garage_id == id, "filter by the saved favourite")
	ui._activate("favourite")
	t._check(page.filter == "all" and Dealer.favourites(game.profile).is_empty(), "removing the last favourite restores all cars")
	game.command("back")


func _garage_page() -> void:
	game.command("garage")
	var active: int = game.profile.active
	ui._tab(1)
	var id: int = game.garage_id
	var keys: Array = ui.panel.map(func(row): return row.key)
	t._check(id != active and "equip" in keys and "page:tuning" in keys and "page:customize" in keys, "every preview has selection, workshop and styling controls")
	ui._activate("engine")
	t._check(game.profile.active == active and game.profile.cars[id].engine == 1, "a garage upgrade leaves the active car alone")
	ui._activate("equip")
	t._check(not ui.dialog_open() and game.profile.active == id and game.profile.credits == 0, "Equip car selects the preview immediately")
	game.command("back")


## The lights module cuts signals, main beam and reversing lamps out of the lenses.
func _signals() -> void:
	var lights = game.module("lights")
	for id in Catalog.size():
		game._model(id)
		lights._body = game.body
		lights._rebuild()
		for lamp in ["left", "right", "reverse", "high"]:
			var part: MeshInstance3D = lights._lamps.get(lamp)
			var box: AABB = part.mesh.get_aabb() if part and part.mesh else AABB()
			var fits := box.has_surface()
			if lamp == "left": fits = fits and box.end.x < 0.05
			if lamp == "right": fits = fits and box.position.x > -0.05
			if lamp == "reverse": fits = fits and box.position.z > 0.5
			t._check(fits, "%s has its %s lamp %s" % [Catalog.DATA[id].id, lamp, box])
	game._model(game.profile.active)


func _test_drive() -> void:
	game.command("page:dealership")
	var room = game.module("showroom")
	room.show_car(16)
	var p = game.profile
	var active: int = p.active
	p.distance = 499.0
	for section in p.records.keys(): if p.records[section] == {}: p.records.erase(section)
	var before := JSON.stringify([p.credits, p.cars, p.distance, p.max_speed, p.xp, p.records, p.wins, p.saved_pos])
	ui._activate("test")
	t._check(game.game_state == "drive" and game.player.car_id == 16 and p.active == active and active != 16, "a test drive starts in the car on show without equipping it")
	Input.action_press("throttle")
	var fastest := 0.0 # traffic may stop the car at any moment, so keep the best
	for i in 400:
		game._physics_process(1.0 / 60.0)
		fastest = maxf(fastest, game.player.speed)
	Input.action_release("throttle")
	t._check(fastest > 60.0, "the test car reaches %.0f km/h" % fastest)
	p.record("probe").found = 3
	game.pause_drive()
	await t.process_frame
	t._check(game.game_state == "testdrive" and FileAccess.get_file_as_string(Profile.FILE).find("found") < 0, "pausing saves nothing of it")
	_key(KEY_ESCAPE)
	t._check(game.game_state == "drive", "resume")
	room.test.clock = room.test.LIMIT
	game._physics_process(1.0 / 60.0)
	await t.process_frame
	t._check(game.game_state == "dealership" and game.garage_id == 16 and game.mode == "free" and not room.testing(), "time up: back at the dealer with the same car")
	for section in p.records.keys(): if p.records[section] == {}: p.records.erase(section)
	var after := JSON.stringify([p.credits, p.cars, p.distance, p.max_speed, p.xp, p.records, p.wins, p.saved_pos])
	t._check(after == before, "nothing earned, worn or recorded " + _difference(before, after))
	game.command("back")
	t._check(game.game_state == "menu" and game.player.car_id == active and p.active == active, "the equipped car is back in the menu")


static func _difference(a: String, b: String) -> String:
	for i in mini(a.length(), b.length()):
		if a[i] != b[i]: return "%s | %s" % [a.substr(maxi(0, i - 60), 120), b.substr(maxi(0, i - 60), 120)]
	return ""
